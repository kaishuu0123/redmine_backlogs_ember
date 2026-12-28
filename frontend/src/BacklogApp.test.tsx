// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, expect, it, vi } from 'vitest';
import { BacklogApp } from './BacklogApp';

const data = {
  project: { id: 1, identifier: 'p', name: 'P' },
  backlogs: {
    sprints: [], releases: [],
    product: { kind: 'product', id: null, accepts_project_ids: [1], create_project_ids: [1], links: [], stories: [] },
  },
  projects: [{ id: 1, name: 'P', tracker_ids: [2] }],
  trackers: [{ id: 2, name: 'Story' }],
  statuses: [], story_points: [1, 2],
  can: { create_stories: true, update_stories: true, create_sprints: false, update_sprints: false },
  settings: { show_priority: false, show_project_name: false, autorefresh_wait: 0 },
  labels: { new_story: 'New Story', save: 'Save', subject: 'Subject' },
};

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

it('creates a story with the CSRF token', async () => {
  document.head.innerHTML = '<meta name="csrf-token" content="tok">';
  const fetch = vi.fn(async (_url: string, init?: RequestInit) =>
    new Response(JSON.stringify(init?.method ? { item: {} } : data), { headers: { 'content-type': 'application/json' } }),
  );
  vi.stubGlobal('fetch', fetch);
  render(<BacklogApp url="/rb/master_backlog/p" base="/rb" />);

  fireEvent.click(await screen.findByRole('button', { name: 'New Story' }));
  fireEvent.change(screen.getByLabelText('Subject'), { target: { value: 'hello' } });
  fireEvent.click(screen.getByRole('button', { name: 'Save' }));

  await waitFor(() => expect(fetch).toHaveBeenCalledTimes(3));
  const [url, init] = fetch.mock.calls[1];
  expect(url).toBe('/rb/story/create');
  expect((init!.headers as Record<string, string>)['X-CSRF-Token']).toBe('tok');
  expect(String(init!.body)).toContain('subject=hello');
});

const stub = (body: object) =>
  vi.stubGlobal('fetch', vi.fn(async () => Response.json(body)));

const story = (id: number, subject: string, points: number) => ({
  id, subject, tracker_id: 2, tracker: 'Story', tracker_color: '#999999', status_id: 1, status: 'New', closed: false,
  story_points: points, assignee: null, project: 'P', project_id: 1, editable: true, url: `/issues/${id}`,
});
const filled = {
  ...data,
  backlogs: { ...data.backlogs, product: { ...data.backlogs.product, stories: [story(1, 'Alpha', 3), story(2, 'Beta', 5)] } },
  labels: { ...data.labels, filter: 'Filter', multiline: 'Wrap', autorefresh: 'Auto', total_points: 'Total' },
};

it('totals the points and narrows stories by the filter text', async () => {
  window.localStorage.clear();
  stub(filled);
  const { container } = render(<BacklogApp url="/rb/master_backlog/p" base="/rb" />);
  await screen.findByText('Alpha');
  expect(container.querySelector('.rbx-menu-header')!.textContent).toBe('Total: 8');
  fireEvent.change(screen.getByLabelText('Filter'), { target: { value: 'bet' } });
  expect(screen.queryByText('Alpha')).toBeNull();
  expect(screen.getByText('Beta')).toBeTruthy();
});

it('keeps the toolbar switches on after reopening', async () => {
  window.localStorage.clear();
  stub(filled);
  const view = render(<BacklogApp url="/rb/master_backlog/p" base="/rb" />);
  for (const name of ['Auto', 'Wrap']) {
    const toggle = await screen.findByRole('switch', { name });
    expect(toggle.getAttribute('aria-checked')).toBe('false');
    fireEvent.click(toggle);
    expect(toggle.getAttribute('aria-checked')).toBe('true');
  }
  view.unmount();
  render(<BacklogApp url="/rb/master_backlog/p" base="/rb" />);
  for (const name of ['Auto', 'Wrap']) {
    expect((await screen.findByRole('switch', { name })).getAttribute('aria-checked')).toBe('true');
  }
});
