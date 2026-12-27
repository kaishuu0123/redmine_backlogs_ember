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
  statuses: [], story_points: [1, 2], velocity: 4.5,
  can: { create_stories: true, update_stories: true, create_sprints: false, update_sprints: false },
  settings: { show_priority: false, show_project_name: false, autorefresh_wait: 0 },
  labels: { new_story: 'New Story', save: 'Save', velocity: 'Velocity', subject: 'Subject' },
};

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

it('shows velocity and creates a story with the CSRF token', async () => {
  document.head.innerHTML = '<meta name="csrf-token" content="tok">';
  const fetch = vi.fn(async (_url: string, init?: RequestInit) =>
    new Response(JSON.stringify(init?.method ? { item: {} } : data), { headers: { 'content-type': 'application/json' } }),
  );
  vi.stubGlobal('fetch', fetch);
  render(<BacklogApp url="/rb/master_backlog/p" base="/rb" />);

  expect(await screen.findByText('4.5')).toBeTruthy();
  fireEvent.click(screen.getByRole('button', { name: 'New Story' }));
  fireEvent.change(screen.getByLabelText('Subject'), { target: { value: 'hello' } });
  fireEvent.click(screen.getByRole('button', { name: 'Save' }));

  await waitFor(() => expect(fetch).toHaveBeenCalledTimes(3));
  const [url, init] = fetch.mock.calls[1];
  expect(url).toBe('/rb/story/create');
  expect((init!.headers as Record<string, string>)['X-CSRF-Token']).toBe('tok');
  expect(String(init!.body)).toContain('subject=hello');
});
