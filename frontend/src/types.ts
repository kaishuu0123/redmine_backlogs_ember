export interface Item {
  id: number;
  subject: string;
  description: string;
  tracker_id: number;
  tracker: string;
  tracker_color: string;
  status_id: number;
  status: string;
  closed: boolean;
  allowed_status_ids: number[];
  story_points: number | null;
  priority_id: number;
  priority: string | null;
  assigned_to_id: number | null;
  assignee: string | null;
  color: string | null;
  category: string | null;
  project_id: number;
  project: string;
  release_id: number | null;
  fixed_version_id: number | null;
  parent_id: number | null;
  remaining_hours: number | null;
  editable: boolean;
  url: string;
  custom_fields: { name: string; value: string }[];
  blocks?: string;
}

export interface Sprint {
  id: number;
  name: string;
  description: string;
  sprint_start_date: string | null;
  effective_date: string | null;
  status: string;
}

export interface Release {
  id: number;
  name: string;
  description: string;
  release_start_date: string | null;
  release_end_date: string | null;
  url: string;
}

export interface Link {
  /** 見出しに直接出すリンク */
  primary?: boolean;
  label: string;
  url: string;
}

export interface Backlog {
  kind: 'product' | 'sprint' | 'release';
  id: number | null;
  sprint?: Sprint;
  release?: Release;
  stories: Item[];
  accepts_project_ids: number[];
  create_project_ids: number[];
  editable?: boolean;
  links: Link[];
  can_close?: boolean;
  can_reset?: boolean;
}

export type Labels = Record<string, string>;

export interface Status {
  id: number;
  name: string;
  closed: boolean;
}

export interface BacklogData {
  project: { id: number; identifier: string; name: string };
  backlogs: { sprints: Backlog[]; releases: Backlog[]; product: Backlog };
  projects: { id: number; name: string; tracker_ids: number[] }[];
  trackers: { id: number; name: string }[];
  statuses: Status[];
  story_points: number[];
  new_story_position: 'top' | 'bottom';
  /** 新しいストーリーで最初に選んでおくトラッカー (未設定は 0) */
  default_tracker_id?: number;
  can: { create_stories: boolean; update_stories: boolean; create_sprints: boolean; update_sprints: boolean; close_completed: boolean };
  settings: { show_priority: boolean; show_project_name: boolean; autorefresh_wait: number };
  labels: Labels;
}

export interface User {
  id: number;
  name: string;
  color: string | null;
  me: boolean;
}

export type StoryRow = Item & { tasks: Item[]; can_add_task: boolean };

export interface TaskboardData {
  project: { id: number; identifier: string; name: string };
  sprint: Sprint;
  statuses: Status[];
  default_status_id: number;
  warnings: string[];
  stories: StoryRow[];
  user_id: number;
  user_name: string;
  users: User[];
  can: {
    create_tasks: boolean;
    update_tasks: boolean;
    update_remaining_hours: boolean;
    log_time: boolean;
    log_time_for_others: boolean;
  };
  settings: { show_priority: boolean; autorefresh_wait: number };
  links: Link[];
  labels: Labels;
}
