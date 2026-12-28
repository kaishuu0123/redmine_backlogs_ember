import type { Params } from './api';
import type { Backlog, Item, StoryRow } from './types';

export type Lists = Record<string, Item[]>;

export function backlogKey(backlog: Pick<Backlog, 'kind' | 'id'>): string {
  return backlog.kind === 'product' ? 'product' : `${backlog.kind}-${backlog.id}`;
}

export function findContainer(lists: Lists, itemId: number): string | undefined {
  return Object.keys(lists).find((key) => lists[key].some((item) => item.id === itemId));
}

/**
 * itemId を to の overId の位置へ移動する。overId が null なら末尾。
 * after は overId の後ろに入れるかどうか。
 */
export function moveItem(lists: Lists, itemId: number, to: string, overId: number | null, after: boolean): Lists {
  const from = findContainer(lists, itemId);
  if (from === undefined || !(to in lists) || overId === itemId) return lists;
  const item = lists[from].find((i) => i.id === itemId)!;
  const source = lists[from].filter((i) => i.id !== itemId);
  const target = from === to ? source : [...lists[to]];
  let index = target.length;
  if (overId !== null) {
    const over = target.findIndex((i) => i.id === overId);
    if (over >= 0) index = after ? over + 1 : over;
  }
  target.splice(index, 0, item);
  return { ...lists, [from]: source, [to]: target };
}

/** 並び順の指定。直後の項目があればその前に、なければ直前の項目の後ろに置く。 */
export function positionParams(list: Item[], itemId: number): Params {
  const index = list.findIndex((i) => i.id === itemId);
  if (index < 0) return {};
  if (index + 1 < list.length) return { next_id: list[index + 1].id };
  if (index > 0) return { prev_id: list[index - 1].id };
  return {};
}

export function storyMoveParams(target: Backlog, list: Item[], itemId: number, changedContainer: boolean): Params {
  const params = positionParams(list, itemId);
  if (!changedContainer) return params;
  if (target.kind === 'sprint') return { ...params, fixed_version_id: target.id };
  if (target.kind === 'release') return { ...params, fixed_version_id: null, release_id: target.id };
  return { ...params, fixed_version_id: null, release_id: null };
}

export function sumPoints(items: Item[]): number {
  return Math.round(items.reduce((sum, i) => sum + (i.story_points ?? 0), 0) * 100) / 100;
}

export function matches(item: Item, query: string): boolean {
  const q = query.trim().toLowerCase();
  if (!q) return true;
  return [`#${item.id}`, item.subject, item.assignee ?? '', item.project].some((v) => v.toLowerCase().includes(q));
}

export const cellKey = (storyId: number, statusId: number) => `cell-${storyId}-${statusId}`;

export function parseCellKey(key: string): { storyId: number; statusId: number } | null {
  const m = /^cell-(\d+)-(\d+)$/.exec(key);
  return m ? { storyId: Number(m[1]), statusId: Number(m[2]) } : null;
}

export function taskLists(stories: StoryRow[], statusIds: number[]): Lists {
  const lists: Lists = {};
  for (const story of stories) {
    for (const statusId of statusIds) lists[cellKey(story.id, statusId)] = [];
    for (const task of story.tasks) lists[cellKey(story.id, task.status_id)]?.push(task);
  }
  return lists;
}

/** タスクをこのセルに置けるか (ワークフローと、ストーリーが同じプロジェクトであること) */
export function canDropTask(task: Item, key: string, stories: StoryRow[]): boolean {
  const cell = parseCellKey(key);
  if (!cell) return false;
  const story = stories.find((s) => s.id === cell.storyId);
  if (!story || story.project_id !== task.project_id) return false;
  return !!task.allowed_status_ids?.includes(cell.statusId);
}

export function taskMoveParams(task: Item, key: string, list: Item[]): Params {
  const cell = parseCellKey(key)!;
  const index = list.findIndex((i) => i.id === task.id);
  return {
    status_id: cell.statusId === task.status_id ? undefined : cell.statusId,
    parent_issue_id: cell.storyId === task.parent_id ? undefined : cell.storyId,
    // 空文字は「兄弟の末尾」
    next: list[index + 1]?.id ?? '',
  };
}

/** 種別の色を CSS 変数 --tracker として渡す */
export const trackerStyle = (item: { tracker_color: string }) => ({ '--tracker': item.tracker_color }) as Record<string, string>;

/** 画面データ内のチケットを id ごとの内容にする (変化の検出用) */
export function itemSignatures(data: unknown, found = new Map<number, string>()): Map<number, string> {
  if (Array.isArray(data)) data.forEach((v) => itemSignatures(v, found));
  else if (data && typeof data === 'object') {
    const o = data as Record<string, unknown>;
    if (typeof o.id === 'number' && typeof o.subject === 'string') {
      const { tasks, ...own } = o;
      found.set(o.id, JSON.stringify(own));
    }
    Object.values(o).forEach((v) => itemSignatures(v, found));
  }
  return found;
}

/** 追加されたか内容が変わったチケット */
export function changedIds(before: Map<number, string>, after: Map<number, string>): Set<number> {
  return new Set([...after].filter(([id, value]) => before.get(id) !== value).map(([id]) => id));
}

export interface TaskFilter {
  hiddenUsers: number[];
  emptyStories: boolean;
  closedStories: boolean;
}

export const showAll: TaskFilter = { hiddenUsers: [], emptyStories: true, closedStories: true };

/** 担当者のいないタスクは常に表示する */
export const taskVisible = (task: { assigned_to_id: number | null }, filter: TaskFilter) =>
  task.assigned_to_id === null || !filter.hiddenUsers.includes(task.assigned_to_id);

/** 表示するタスクがあるか、タスクがなく空のストーリーを表示する設定の行を残す */
export const storyVisible = (story: { closed: boolean; tasks: { assigned_to_id: number | null }[] }, filter: TaskFilter) =>
  (filter.closedStories || !story.closed) &&
  (story.tasks.some((t) => taskVisible(t, filter)) || (filter.emptyStories && story.tasks.length === 0));

/** 文字での絞り込み。ストーリーが当たればそのタスクはすべて、当たらなければ当たったタスクだけを出す */
export const taskFound = (story: Item, task: Item, query: string) => matches(story, query) || matches(task, query);

/** ストーリーの行は、ストーリー自身か表示中のタスクが当たれば出す */
export const storyFound = (story: StoryRow, filter: TaskFilter, query: string) =>
  matches(story, query) || story.tasks.some((t) => taskVisible(t, filter) && matches(t, query));

/** 今日の日付 (ブラウザの現地時刻) を yyyy-mm-dd で返す */
export function today(): string {
  const d = new Date();
  return new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 10);
}

export type Phase = 'upcoming' | 'current' | 'overdue' | 'closed';

/** スプリントが今どの時期か。日付が足りず判断できないときは null */
export function sprintPhase(sprint: { status: string; sprint_start_date: string | null; effective_date: string | null }, now = today()): Phase | null {
  if (sprint.status === 'closed') return 'closed';
  if (sprint.sprint_start_date && now < sprint.sprint_start_date) return 'upcoming';
  if (sprint.effective_date && now > sprint.effective_date) return 'overdue';
  return sprint.sprint_start_date && sprint.effective_date ? 'current' : null;
}
