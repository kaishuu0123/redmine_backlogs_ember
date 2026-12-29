// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { TaskboardApp } from './TaskboardApp';

const item = (id: number, subject: string, more: object = {}) => ({
  id, subject, description: '', tracker_id: 3, tracker: 'Task', tracker_color: '#999999', status_id: 1, status: 'New',
  closed: false, allowed_status_ids: [1], story_points: null, priority: null, assigned_to_id: null, assignee: null,
  color: null, project_id: 1, project: 'P', parent_id: null, remaining_hours: null, editable: true, url: `/issues/${id}`,
  ...more,
});

const board = (more: object = {}) => ({
  project: { id: 1, identifier: 'p', name: 'P' },
  sprint: { id: 7 },
  statuses: [{ id: 1, name: 'New', closed: false }],
  default_status_id: 1,
  warnings: [],
  stories: [
    { ...item(10, 'Login'), can_add_task: true, tasks: [item(11, 'Design form', { assigned_to_id: 5, assignee: 'Me' })] },
    { ...item(20, 'Report'), can_add_task: true, tasks: [item(21, 'Export CSV', { assigned_to_id: 6, assignee: 'Other' })] },
  ],
  user_id: 5,
  user_name: 'Me',
  users: [{ id: 5, name: 'Me', color: null, me: true }, { id: 6, name: 'Other', color: null, me: false }],
  can: { create_tasks: true, update_tasks: true, update_remaining_hours: true, log_time: false, log_time_for_others: false },
  settings: { show_priority: false, autorefresh_wait: 0 },
  links: [],
  labels: {
    filter: 'Filter', column_width: 'Width', new_task: 'New task', my_tasks: 'My tasks', all_tasks: 'All tasks',
    subject: 'Subject', assignee: 'Assignee', me: 'me', save: 'Save', error: 'Error',
  },
  ...more,
});

/** GET には画面データか読み直す 1 件を、変更には write の応答を返す */
function serve(data: ReturnType<typeof board>, write: () => Response = () => Response.json({ item: {} }), latest: object = {}) {
  const fetch = vi.fn(async (url: string, init?: RequestInit) => {
    if (init?.method) return write();
    const id = Number(url.match(/story\/item\/(\d+)/)?.[1]);
    if (!id) return Response.json(data);
    const task = data.stories.flatMap((s) => s.tasks).find((t) => t.id === id);
    return Response.json({ item: { ...task, ...latest } });
  });
  vi.stubGlobal('fetch', fetch);
  return fetch;
}

const open = async () => {
  const view = render(<TaskboardApp url="/rb/taskboards/7" base="/rb" />);
  await screen.findByText('Design form');
  return view;
};

beforeEach(() => window.localStorage.clear());
afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

it('narrows the lanes and tasks by the filter text', async () => {
  serve(board());
  await open();
  fireEvent.change(screen.getByLabelText('Filter'), { target: { value: 'csv' } });
  expect(screen.queryByText('Login')).toBeNull();
  expect(screen.getByText('Export CSV')).toBeTruthy();
});

it('shows only my tasks, then everything again', async () => {
  serve(board());
  await open();
  fireEvent.click(screen.getByRole('button', { name: 'My tasks' }));
  expect(screen.queryByText('Export CSV')).toBeNull();
  fireEvent.click(screen.getByRole('button', { name: 'All tasks' }));
  expect(screen.getByText('Export CSV')).toBeTruthy();
});

it('remembers the column width', async () => {
  serve(board());
  const view = await open();
  fireEvent.change(screen.getByLabelText('Width'), { target: { value: '3' } });
  view.unmount();
  await open();
  expect((screen.getByLabelText('Width') as HTMLSelectElement).value).toBe('3');
});

it('creates a task under the story, assigned to me', async () => {
  const fetch = serve(board());
  await open();
  fireEvent.click(screen.getAllByRole('button', { name: 'New task' })[0]);
  fireEvent.change(screen.getByLabelText('Subject'), { target: { value: 'Write docs' } });
  fireEvent.change(screen.getByLabelText('Assignee'), { target: { value: 'me' } });
  fireEvent.click(screen.getByRole('button', { name: 'Save' }));

  await waitFor(() => expect(fetch.mock.calls.some(([, init]) => init?.method === 'POST')).toBe(true));
  const body = String(fetch.mock.calls.find(([, init]) => init?.method === 'POST')![1]!.body);
  expect(body).toContain('parent_issue_id=10');
  expect(body).toContain('assigned_to_id=5');
});

it('offers no add button without the permission', async () => {
  serve(board({ can: { create_tasks: false, update_tasks: false } }));
  await open();
  expect(screen.queryByRole('button', { name: 'New task' })).toBeNull();
});

it('shows the server message when saving fails', async () => {
  serve(board(), () => Response.json({ errors: ['Subject is too long'] }, { status: 422 }));
  await open();
  fireEvent.click(screen.getByText('Design form'));
  fireEvent.change(await screen.findByLabelText('Subject'), { target: { value: 'x' } });
  fireEvent.click(screen.getByRole('button', { name: 'Save' }));
  expect((await screen.findByRole('alert')).textContent).toContain('Subject is too long');
});

it('opens the editor with the latest content and sends what it started from', async () => {
  const fetch = serve(board(), undefined, { subject: 'Changed by others' });
  await open();
  fireEvent.click(screen.getByText('Design form'));
  const subject = (await screen.findByLabelText('Subject')) as HTMLInputElement;
  expect(subject.value).toBe('Changed by others');
  fireEvent.change(subject, { target: { value: 'Mine' } });
  fireEvent.click(screen.getByRole('button', { name: 'Save' }));

  await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
  const body = new URLSearchParams(String(fetch.mock.calls.find(([, init]) => init?.method === 'PUT')![1]!.body));
  expect(body.get('subject')).toBe('Mine');
  expect(body.get('original[subject]')).toBe('Changed by others');
});

it('keeps the input when the save is refused', async () => {
  serve(board(), () => Response.json({ errors: ['Not saved'] }, { status: 409 }));
  await open();
  fireEvent.click(screen.getByText('Design form'));
  fireEvent.change(await screen.findByLabelText('Subject'), { target: { value: 'Mine' } });
  fireEvent.click(screen.getByRole('button', { name: 'Save' }));

  await waitFor(() => expect(screen.getByRole('dialog').textContent).toContain('Not saved'));
  expect((screen.getByLabelText('Subject') as HTMLInputElement).value).toBe('Mine');
});

const backdrop = () => document.querySelector('.rbx-backdrop')!;
const press = (el: Element) => {
  fireEvent.mouseDown(el);
  fireEvent.click(el);
};

it('closes the dialog on an outside click when nothing was changed', async () => {
  serve(board());
  await open();
  const confirm = vi.spyOn(window, 'confirm');
  fireEvent.click(screen.getByText('Design form'));
  press(await screen.findByLabelText('Subject'));
  expect(screen.getByRole('dialog')).toBeTruthy();
  press(backdrop());
  expect(screen.queryByRole('dialog')).toBeNull();
  expect(confirm).not.toHaveBeenCalled();
});

it('asks before discarding changes', async () => {
  serve(board());
  await open();
  const confirm = vi.spyOn(window, 'confirm').mockReturnValue(false);
  fireEvent.click(screen.getByText('Design form'));
  fireEvent.change(await screen.findByLabelText('Subject'), { target: { value: 'edited' } });

  // 入力欄で押して外で離した場合は閉じようとしない
  fireEvent.mouseDown(screen.getByLabelText('Subject'));
  fireEvent.click(backdrop());
  expect(confirm).not.toHaveBeenCalled();

  press(backdrop());
  expect(screen.getByRole('dialog')).toBeTruthy();
  confirm.mockReturnValue(true);
  press(backdrop());
  expect(screen.queryByRole('dialog')).toBeNull();
});
