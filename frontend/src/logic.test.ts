import { describe, expect, it } from 'vitest';
import { encodeParams } from './api';
import { sprintPhase,
  backlogKey, canDropTask, cellKey, matches, moveItem, parseCellKey, positionParams, storyMoveParams, sumPoints,
  taskLists, taskMoveParams,
} from './logic';
import { changedIds, itemSignatures, showAll, storyVisible, storyFound, taskFound } from './logic';
import type { Backlog, Item, StoryRow } from './types';

const item = (id: number, extra: Partial<Item> = {}) =>
  ({ id, subject: `s${id}`, project: 'p', project_id: 1, assignee: null, story_points: 1, status_id: 1,
     allowed_status_ids: [1, 2], parent_id: 10, ...extra }) as Item;
const ids = (list: Item[]) => list.map((i) => i.id);
const backlog = (kind: Backlog['kind'], id: number | null) => ({ kind, id }) as Backlog;

describe('sprint phase', () => {
  const sprint = { status: 'open', sprint_start_date: '2026-01-05', effective_date: '2026-01-16' };
  it('follows the dates, including both ends', () => {
    expect(['2026-01-04', '2026-01-05', '2026-01-16', '2026-01-17'].map((d) => sprintPhase(sprint, d))).toEqual(['upcoming', 'current', 'current', 'overdue']);
    expect(sprintPhase({ ...sprint, status: 'closed' }, '2026-01-10')).toBe('closed');
    expect(sprintPhase({ ...sprint, sprint_start_date: null }, '2026-01-10')).toBeNull();
  });
});

describe('moveItem', () => {
  const lists = { a: [item(1), item(2), item(3)], b: [item(4)] };

  it('moves within a list in both directions', () => {
    expect(ids(moveItem(lists, 1, 'a', 3, true).a)).toEqual([2, 3, 1]);
    expect(ids(moveItem(lists, 3, 'a', 1, false).a)).toEqual([3, 1, 2]);
  });
  it('moves across lists, to a position or to the end', () => {
    const moved = moveItem(lists, 2, 'b', 4, false);
    expect([ids(moved.a), ids(moved.b)]).toEqual([[1, 3], [2, 4]]);
    expect(ids(moveItem(lists, 2, 'b', null, true).b)).toEqual([4, 2]);
  });
  it('ignores unknown targets and dropping on itself', () => {
    expect(moveItem(lists, 2, 'zz', null, true)).toBe(lists);
    expect(moveItem(lists, 2, 'a', 2, true)).toBe(lists);
  });
});

describe('story parameters', () => {
  const list = [item(1), item(2), item(3)];

  it('prefers next_id, falls back to prev_id', () => {
    expect(positionParams(list, 1)).toEqual({ next_id: 2 });
    expect(positionParams(list, 3)).toEqual({ prev_id: 2 });
    expect(positionParams([item(1)], 1)).toEqual({});
  });
  it('sets the version and release for the destination', () => {
    expect(storyMoveParams(backlog('sprint', 7), list, 1, true)).toEqual({ next_id: 2, fixed_version_id: 7 });
    expect(storyMoveParams(backlog('release', 5), list, 1, true)).toEqual({ next_id: 2, fixed_version_id: null, release_id: 5 });
    expect(storyMoveParams(backlog('product', null), list, 1, true)).toEqual({ next_id: 2, fixed_version_id: null, release_id: null });
    expect(storyMoveParams(backlog('sprint', 7), list, 1, false)).toEqual({ next_id: 2 });
  });
  it('encodes null as a blank value and skips undefined', () => {
    expect(encodeParams({ a: null, b: undefined, c: 0 }).toString()).toBe('a=&c=0');
  });
});

describe('taskboard', () => {
  const stories = [
    { ...item(10), tasks: [item(1), item(2, { status_id: 2 })] },
    { ...item(20), tasks: [] },
    { ...item(30, { project_id: 9 }), tasks: [] },
  ] as unknown as StoryRow[];

  it('groups tasks into cells', () => {
    const lists = taskLists(stories, [1, 2]);
    expect(ids(lists[cellKey(10, 1)])).toEqual([1]);
    expect(ids(lists[cellKey(10, 2)])).toEqual([2]);
    expect(parseCellKey(cellKey(10, 2))).toEqual({ storyId: 10, statusId: 2 });
    expect(parseCellKey('product')).toBeNull();
  });
  it('enforces workflow and project when dropping', () => {
    expect(canDropTask(item(1), cellKey(20, 2), stories)).toBe(true);
    expect(canDropTask(item(1), cellKey(20, 3), stories)).toBe(false);
    expect(canDropTask(item(1), cellKey(30, 1), stories)).toBe(false);
  });
  it('sends only what changed, plus the following sibling', () => {
    expect(taskMoveParams(item(1), cellKey(10, 2), [item(1), item(2)])).toEqual({ status_id: 2, parent_issue_id: undefined, next: 2 });
    expect(taskMoveParams(item(1), cellKey(20, 1), [item(1)])).toEqual({ status_id: undefined, parent_issue_id: 20, next: '' });
  });
});

describe('helpers', () => {
  it('sums points, builds keys and filters', () => {
    expect(sumPoints([item(1, { story_points: 0.5 }), item(2, { story_points: null }), item(3)])).toBe(1.5);
    expect(backlogKey({ kind: 'product', id: null })).toBe('product');
    expect(backlogKey({ kind: 'sprint', id: 3 })).toBe('sprint-3');
    expect(matches(item(12), '#12')).toBe(true);
    expect(matches(item(12), 'nothing')).toBe(false);
  });
});

it('filters taskboard rows by assignee, empty and closed stories', () => {
  const mine = { closed: false, tasks: [{ assigned_to_id: 1 }] };
  const theirs = { closed: false, tasks: [{ assigned_to_id: 2 }] };
  const empty = { closed: false, tasks: [] };
  const done = { closed: true, tasks: [{ assigned_to_id: null }] };
  const onlyMe = { hiddenUsers: [2], emptyStories: false, closedStories: false };
  expect([mine, theirs, empty, done].map((s) => storyVisible(s, onlyMe))).toEqual([true, false, false, false]);
  expect([mine, theirs, empty, done].map((s) => storyVisible(s, showAll))).toEqual([true, true, true, true]);
});

it('detects added and changed tickets', () => {
  const before = itemSignatures({ a: [{ id: 1, subject: 'x' }, { id: 2, subject: 'y' }] });
  const after = itemSignatures({ a: [{ id: 1, subject: 'x' }, { id: 2, subject: 'z' }, { id: 3, subject: 'n' }] });
  expect([...changedIds(before, after)]).toEqual([2, 3]);
});

describe('taskboard search', () => {
  const item = (id: number, subject: string) => ({ id, subject, assignee: null, project: 'p', assigned_to_id: null }) as unknown as Item;
  const story = { ...item(1, 'export'), closed: false, tasks: [item(2, 'design'), item(3, 'review')] } as unknown as StoryRow;

  it('keeps the lane and only the matching task when a task matches', () => {
    expect(storyFound(story, showAll, 'design')).toBe(true);
    expect(story.tasks.map((t) => taskFound(story, t, 'design'))).toEqual([true, false]);
  });

  it('keeps every task when the story itself matches, and hides the lane when nothing does', () => {
    expect(story.tasks.map((t) => taskFound(story, t, 'export'))).toEqual([true, true]);
    expect(storyFound(story, showAll, 'nothing')).toBe(false);
  });
});
