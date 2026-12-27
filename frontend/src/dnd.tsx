import {
  type CollisionDetection,
  type DragEndEvent,
  KeyboardSensor,
  PointerSensor,
  closestCorners,
  pointerWithin,
  useDroppable,
  useSensor,
  useSensors,
} from '@dnd-kit/core';
import { SortableContext, sortableKeyboardCoordinates, useSortable, rectSortingStrategy, verticalListSortingStrategy } from '@dnd-kit/sortable';
import { CSS } from '@dnd-kit/utilities';
import type { CSSProperties, ReactNode } from 'react';

export function useDragSensors() {
  return useSensors(
    // クリックで編集できるように、少し動かすまではドラッグ扱いにしない
    useSensor(PointerSensor, { activationConstraint: { distance: 5 } }),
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
  return items.length ? items : hits;
};

/** ドロップ先のコンテナ、対象の項目、その後ろに入れるかを求める */
export function dropTarget(event: DragEndEvent, lists: Record<string, { id: number }[]>, grid = false) {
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
    const x = rect.left + rect.width / 2;
    const y = rect.top + rect.height / 2;
    // 横並びの場合は、同じ行にあれば左右で判定する
    after = grid
      ? y > over.rect.top + over.rect.height || (y >= over.rect.top && x > over.rect.left + over.rect.width / 2)
      : y > over.rect.top + over.rect.height / 2;
  }
  return { to, overId, after };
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
