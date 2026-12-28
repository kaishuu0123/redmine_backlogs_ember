import {
  type CollisionDetection,
  type DragEndEvent,
  type DragOverEvent,
  type DragStartEvent,
  KeyboardSensor,
  MouseSensor,
  TouchSensor,
  closestCenter,
  closestCorners,
  pointerWithin,
  useDroppable,
  useSensor,
  useSensors,
} from '@dnd-kit/core';
import { SortableContext, sortableKeyboardCoordinates, useSortable, rectSortingStrategy, verticalListSortingStrategy } from '@dnd-kit/sortable';
import { CSS } from '@dnd-kit/utilities';
import { type CSSProperties, type ReactNode, useRef, useState } from 'react';
import { type Lists, findContainer, moveItem } from './logic';
import type { Item } from './types';

export function useDragSensors() {
  return useSensors(
    // クリックで編集できるように、少し動かすまではドラッグ扱いにしない
    useSensor(MouseSensor, { activationConstraint: { distance: 5 } }),
    // 指では、スワイプをスクロールに使えるように、長押ししてからドラッグする
    useSensor(TouchSensor, { activationConstraint: { delay: 250, tolerance: 8 } }),
    useSensor(KeyboardSensor, {
      coordinateGetter: sortableKeyboardCoordinates,
      // Enter は編集に使うので、ドラッグの開始/終了は Space
      keyboardCodes: { start: ['Space'], cancel: ['Escape'], end: ['Space'] },
    }),
  );
}

/** ポインタが乗っているものを優先し、キーボード操作では近いものを選ぶ */
export const collision: CollisionDetection = (args) => {
  const hits = pointerWithin(args);
  if (hits.length === 0) return closestCorners(args);
  const items = hits.filter((h) => typeof h.id === 'number');
  if (items.length) return items;
  // カードの隙間や余白では、そのコンテナ内で一番近いカードを対象にする (先頭に置きやすくする)
  const inside = args.droppableContainers.filter((c) => c.data.current?.sortable?.containerId === hits[0].id);
  const p = args.pointerCoordinates;
  if (!p || inside.length === 0) return hits;
  const collisionRect = { top: p.y, bottom: p.y, left: p.x, right: p.x, width: 0, height: 0 };
  return closestCenter({ ...args, collisionRect, droppableContainers: inside });
};

/** ドロップ先のコンテナ、対象の項目、その後ろに入れるかを求める */
export function dropTarget(event: DragEndEvent | DragOverEvent, lists: Record<string, { id: number }[]>, grid = false) {
  const { active, over } = event;
  if (!over) return null;
  if (typeof over.id === 'string') return { to: over.id, overId: null, after: true };
  const overId = Number(over.id);
  const to = Object.keys(lists).find((key) => lists[key].some((i) => i.id === overId));
  if (!to) return null;
  const list = lists[to];
  const from = list.findIndex((i) => i.id === Number(active.id));
  if (from >= 0) return { to, overId, after: from < list.findIndex((i) => i.id === overId) };
  const rect = active.rect.current.translated;
  let after = false;
  if (rect) {
    // マウス操作ではポインタの位置、キーボード操作ではカードの中心で判定する
    const activator = event.activatorEvent as Partial<MouseEvent> & Partial<TouchEvent>;
    const start: { clientX?: number; clientY?: number } = activator.touches?.[0] ?? activator;
    const x = start.clientX === undefined ? rect.left + rect.width / 2 : start.clientX + event.delta.x;
    const y = start.clientY === undefined ? rect.top + rect.height / 2 : start.clientY + event.delta.y;
    // 横並びの場合は、同じ行にあれば左右で判定する
    after = grid
      ? y > over.rect.top + over.rect.height || (y >= over.rect.top && x > over.rect.left + over.rect.width / 2)
      : y > over.rect.top + over.rect.height / 2;
  }
  return { to, overId, after };
}

/**
 * ドラッグ中は移動先に仮置きして、どこに入るかを見せる。
 * 返り値の view を描画し、drop で確定後の並びを受け取る。
 */
export function useDragPreview(canDrop: (item: Item, key: string, from: string) => boolean, grid = false) {
  const [dragging, setDragging] = useState<number | null>(null);
  const [preview, setPreview] = useState<Lists | null>(null);
  // 仮置きで画面が組み変わると、ポインタが動かなくても対象が変わって往復することがある
  const movedAt = useRef('');

  function reset() {
    setDragging(null);
    setPreview(null);
    movedAt.current = '';
  }

  function move(event: DragEndEvent | DragOverEvent, lists: Lists) {
    const id = Number(event.active.id);
    const current = preview ?? lists;
    const at = findContainer(current, id);
    const from = findContainer(lists, id);
    const target = dropTarget(event, current, grid);
    if (!target || !at || !from) return null;
    const item = lists[from].find((i) => i.id === id)!;
    if (target.to !== from && !canDrop(item, target.to, from)) return null;
    return { id, current, at, from, target };
  }

  return {
    dragging,
    view: (lists: Lists) => preview ?? lists,
    onDragStart: (event: DragStartEvent) => setDragging(Number(event.active.id)),
    onDragCancel: reset,
    onDragOver(event: DragOverEvent, lists: Lists) {
      const pointer = `${event.delta.x},${event.delta.y}`;
      if (pointer === movedAt.current) return;
      const m = move(event, lists);
      // 同じコンテナ内の並びは dnd-kit が見せるので、コンテナが変わるときだけ仮置きする
      if (m && m.target.to === m.at) return;
      movedAt.current = pointer;
      setPreview(m && moveItem(m.current, m.id, m.target.to, m.target.overId, m.target.after));
    },
    drop(event: DragEndEvent, lists: Lists) {
      const m = move(event, lists);
      reset();
      if (!m) return null;
      // コンテナの余白で離した場合は、仮置きの位置のままにする
      const keep = m.target.to === m.at && m.target.overId === null;
      const next = keep ? m.current : moveItem(m.current, m.id, m.target.to, m.target.overId, m.target.after);
      const to = findContainer(next, m.id)!;
      if (to === m.from && next[to].every((item, i) => item.id === lists[to][i]?.id)) return null;
      return { id: m.id, next, from: m.from, to };
    },
  };
}

export function DropList(props: { id: string; ids: number[]; className: string; disabled?: boolean; grid?: boolean; children: ReactNode }) {
  const { setNodeRef, isOver } = useDroppable({ id: props.id, disabled: props.disabled });
  const classes = [props.className, isOver ? 'rbx-over' : '', props.disabled ? 'rbx-disabled' : ''].join(' ');
  return (
    <SortableContext id={props.id} items={props.ids} strategy={props.grid ? rectSortingStrategy : verticalListSortingStrategy}>
      <ul ref={setNodeRef} className={classes} data-list={props.id}>
        {props.children}
      </ul>
    </SortableContext>
  );
}

export function SortableCard(props: {
  id: number;
  disabled?: boolean;
  className: string;
  color?: string | null;
  style?: CSSProperties;
  title?: string;
  onOpen: (field: string | null) => void;
  children: ReactNode;
}) {
  const { attributes, listeners, setNodeRef, transform, transition, isDragging } = useSortable({
    id: props.id,
    disabled: { draggable: !!props.disabled, droppable: false },
  });
  return (
    <li
      ref={setNodeRef}
      className={`${props.className} ${isDragging ? 'rbx-dragging' : ''} ${props.disabled ? '' : 'rbx-draggable'}`}
      style={{
        transform: CSS.Translate.toString(transform),
        transition,
        ...props.style,
        ...(props.color ? ({ '--user': props.color } as CSSProperties) : {}),
      }}
      data-id={props.id}
      title={props.title}
      {...attributes}
      {...listeners}
      onClick={(e) => {
        const target = e.target as HTMLElement;
        if (!target.closest('a, .rbx-tooltip')) props.onOpen(target.closest<HTMLElement>('[data-field]')?.dataset.field ?? null);
      }}
      onKeyDown={(e) => {
        if (e.key === 'Enter' && e.target === e.currentTarget) props.onOpen(null);
        else listeners?.onKeyDown?.(e);
      }}
    >
      {props.children}
    </li>
  );
}
