import { DndContext, type DragEndEvent, DragOverlay } from '@dnd-kit/core';
import { useState } from 'react';
import { type Params, getJson, send } from './api';
import { Dialog, type DialogSpec, type Field } from './Dialog';
import { DropList, SortableCard, collision, dropTarget, useDragSensors } from './dnd';
import { readFlag, useBoard, writeFlag } from './hooks';
import { type Lists, backlogKey, findContainer, matches, moveItem, storyMoveParams, sumPoints, trackerClass } from './logic';
import type { Backlog, BacklogData, Item } from './types';

const isoDate = (offset = 0) => {
  const d = new Date();
  d.setDate(d.getDate() + offset);
  return new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 10);
};

export function BacklogApp({ url, base }: { url: string; base: string }) {
  const [dialog, setDialog] = useState<DialogSpec | null>(null);
  const [dragging, setDragging] = useState<number | null>(null);
  const [query, setQuery] = useState('');
  const [multiline, setMultiline] = useState(() => readFlag('rbx-multiline'));
  const [closed, setClosed] = useState<Backlog[] | null>(null);
  const { data, setData, error, setError, reload, mutate, auto, toggleAuto } = useBoard<BacklogData>(
    `${url}/data`,
    dialog !== null || dragging !== null,
  );
  const sensors = useDragSensors();

  if (!data) return <p className={error ? 'rbx-error' : 'rbx-loading'}>{error ?? '...'}</p>;
  const { labels, can } = data;
  const open = [...data.backlogs.sprints, ...data.backlogs.releases, data.backlogs.product];
  const all = [...open, ...(closed ?? [])];
  const lists: Lists = Object.fromEntries(all.map((b) => [backlogKey(b), b.stories]));
  const byKey = new Map(all.map((b) => [backlogKey(b), b]));
  const items = all.flatMap((b) => b.stories);
  const active = items.find((i) => i.id === dragging);

  async function loadClosed() {
    try {
      setClosed(await getJson<Backlog[]>(`${url}/closed_sprints`));
    } catch (e) {
      setError((e as Error).message);
    }
  }

  function onDragEnd(event: DragEndEvent) {
    setDragging(null);
    const id = Number(event.active.id);
    const target = dropTarget(event, lists);
    const from = findContainer(lists, id);
    if (!target || !from || !data) return;
    const next = moveItem(lists, id, target.to, target.overId, target.after);
    if (next === lists) return;
    if (from === target.to && next[from].every((item, i) => item.id === lists[from][i]?.id)) return;

    const to = byKey.get(target.to)!;
    const params = storyMoveParams(to, next[target.to], id, from !== target.to);
    const apply = (b: Backlog) => ({ ...b, stories: next[backlogKey(b)] ?? b.stories });
    setData({
      ...data,
      backlogs: {
        sprints: data.backlogs.sprints.map(apply),
        releases: data.backlogs.releases.map(apply),
        product: apply(data.backlogs.product),
      },
    });
    setClosed((c) => c && c.map(apply));
    void mutate(() => send('PUT', `${base}/story/update/${id}`, { project_id: data.project.id, ...params })).then(
      () => closed && loadClosed(),
    );
  }

  const pointOptions = (current: number | null) => {
    const values = [...data.story_points];
    if (current !== null && !values.includes(current)) values.push(current);
    return [{ value: '', label: '-' }, ...values.map((v) => ({ value: String(v), label: String(v) }))];
  };

  const pointsField = (current: number | null): Field =>
    data.story_points.length
      ? { name: 'story_points', label: labels.story_points, type: 'select', value: current === null ? '' : String(current), options: pointOptions(current) }
      : { name: 'story_points', label: labels.story_points, type: 'number', value: current === null ? '' : String(current) };

  function newStory(backlog: Backlog) {
    const projects = data!.projects.filter((p) => backlog.create_project_ids.includes(p.id) && p.tracker_ids.length);
    if (!projects.length) return;
    const trackers = data!.trackers.filter((t) => projects[0].tracker_ids.includes(t.id));
    const fields: Field[] = [
      { name: 'subject', label: labels.subject, type: 'text', value: '', required: true },
      { name: 'tracker_id', label: labels.tracker, type: 'select', value: String(trackers[0].id), options: trackers.map((t) => ({ value: String(t.id), label: t.name })) },
      pointsField(null),
      { name: 'description', label: labels.description, type: 'textarea', value: '' },
    ];
    if (projects.length > 1) {
      fields.unshift({ name: 'story_project_id', label: labels.project, type: 'select', value: String(projects[0].id), options: projects.map((p) => ({ value: String(p.id), label: p.name })) });
    }
    setDialog({
      title: labels.new_story,
      fields,
      submit: (_, values) =>
        mutate(() =>
          send('POST', `${base}/story/create`, {
            story_project_id: projects[0].id,
            ...values,
            project_id: data!.project.id,
            fixed_version_id: backlog.kind === 'sprint' ? backlog.id : undefined,
            release_id: backlog.kind === 'release' ? backlog.id : undefined,
          }),
        ),
    });
  }

  // そのプロジェクトで使える種別。現在の種別は必ず含める
  function trackerOptions(story: Item) {
    const ids = data!.projects.find((p) => p.id === story.project_id)?.tracker_ids;
    const options = data!.trackers.filter((t) => !ids || ids.includes(t.id)).map((t) => ({ value: String(t.id), label: t.name }));
    if (!options.some((o) => o.value === String(story.tracker_id))) options.unshift({ value: String(story.tracker_id), label: story.tracker });
    return options;
  }

  function editStory(story: Item) {
    const editable = can.update_stories && story.editable;
    const statuses = data!.statuses.filter((s) => story.allowed_status_ids.includes(s.id));
    setDialog({
      title: `${story.tracker} #${story.id}`,
      link: { url: story.url, label: labels.open_issue },
      fields: [
        { name: 'subject', label: labels.subject, type: 'text', value: story.subject, required: true },
        { name: 'tracker_id', label: labels.tracker, type: 'select', value: String(story.tracker_id), options: trackerOptions(story) },
        { name: 'status_id', label: labels.status, type: 'select', value: String(story.status_id), options: statuses.map((s) => ({ value: String(s.id), label: s.name })) },
        pointsField(story.story_points),
        { name: 'description', label: labels.description, type: 'textarea', value: story.description },
        ...story.custom_fields.map((f, i): Field => ({ name: `custom_${i}`, label: f.name, type: 'static', value: f.value })),
      ],
      submit: editable
        ? (changed) => mutate(() => send('PUT', `${base}/story/update/${story.id}`, { ...changed, project_id: data!.project.id }))
        : undefined,
    });
  }

  function editSprint(backlog?: Backlog) {
    const sprint = backlog?.sprint;
    const fields: Field[] = [
      { name: 'name', label: labels.name, type: 'text', value: sprint?.name ?? '', required: true },
      { name: 'sprint_start_date', label: labels.start_date, type: 'date', value: sprint ? (sprint.sprint_start_date ?? '') : isoDate() },
      { name: 'effective_date', label: labels.end_date, type: 'date', value: sprint ? (sprint.effective_date ?? '') : isoDate(14) },
      { name: 'description', label: labels.description, type: 'textarea', value: sprint?.description ?? '' },
    ];
    setDialog({
      title: sprint ? sprint.name : labels.new_sprint,
      fields,
      submit: (changed, values) =>
        mutate(() =>
          sprint
            ? send('PUT', `${base}/sprint/${sprint.id}/update`, changed)
            : send('POST', `${base}/sprint/create`, { ...values, project_id: data!.project.identifier }),
        ),
    });
  }

  function editRelease(backlog: Backlog) {
    const release = backlog.release!;
    setDialog({
      title: release.name,
      link: { url: release.url, label: labels.release },
      fields: [
        { name: 'name', label: labels.name, type: 'text', value: release.name, required: true },
        { name: 'release_start_date', label: labels.release_start_date, type: 'date', value: release.release_start_date ?? '', required: true },
        { name: 'release_end_date', label: labels.release_end_date, type: 'date', value: release.release_end_date ?? '', required: true },
        { name: 'description', label: labels.description, type: 'textarea', value: release.description },
      ],
      submit: backlog.editable
        ? (changed: Params) => mutate(() => send('PUT', `${base}/release/${release.id}/update`, changed))
        : undefined,
    });
  }

  function closeSprint(backlog: Backlog) {
    void mutate(() => send('POST', `${base}/sprint/${backlog.id}/close`)).then(() => closed && loadClosed());
  }

  // 期日を過ぎて未完了のチケットがないバージョンを閉じる (Redmine 本体の「完了したバージョンを終了」と同じ)
  function closeCompleted() {
    void mutate(() => send('PUT', `${base}/sprints/${data!.project.identifier}/close_completed`)).then(() => closed && loadClosed());
  }

  function resetSprint(backlog: Backlog) {
    if (window.confirm(labels.confirm_reset)) void mutate(() => send('POST', `${base}/sprint/${backlog.id}/reset`));
  }

  function renderBacklog(backlog: Backlog) {
    const key = backlogKey(backlog);
    const name = backlog.sprint?.name ?? backlog.release?.name ?? labels.product_backlog;
    const dates = backlog.sprint
      ? [backlog.sprint.sprint_start_date, backlog.sprint.effective_date]
      : backlog.release
        ? [backlog.release.release_start_date, backlog.release.release_end_date]
        : null;
    const dragged = items.find((i) => i.id === dragging);
    const refused =
      !!dragged && findContainer(lists, dragged.id) !== key && !backlog.accepts_project_ids.includes(dragged.project_id);
    return (
      <section key={key} className={`rbx-backlog rbx-${backlog.kind}`} data-backlog={key} aria-label={name}>
        <header>
          <div className="rbx-menu">
            <button type="button" className="rbx-menu-toggle" aria-label={`${name} menu`} aria-haspopup="true">
              ≡
            </button>
            <nav className="rbx-menu-items">
              {can.create_stories && backlog.create_project_ids.length > 0 && (
                <button type="button" onClick={() => newStory(backlog)}>
                  {labels.new_story}
                </button>
              )}
              {backlog.links.map((l) => (
                <a key={l.url} href={l.url}>
                  {l.label}
                </a>
              ))}
              {backlog.kind === 'product' && can.close_completed && (
            <button type="button" onClick={closeCompleted}>
              {labels.close_completed}
            </button>
          )}
          {backlog.can_close && (
                <button type="button" onClick={() => closeSprint(backlog)}>
                  {labels.close}
                </button>
              )}
              {backlog.can_reset && (
                <button type="button" onClick={() => resetSprint(backlog)}>
                  {labels.reset}
                </button>
              )}
            </nav>
          </div>
          <h3>
            {backlog.kind === 'product' || !can.update_sprints && backlog.kind === 'sprint' ? (
              name
            ) : (
              <button type="button" className="rbx-title" onClick={() => (backlog.kind === 'sprint' ? editSprint(backlog) : editRelease(backlog))}>
                {name}
              </button>
            )}
          </h3>
          {dates && (
            <span className="rbx-dates">
              {dates[0] ?? ''} - {dates[1] ?? ''}
            </span>
          )}
          <span className="rbx-points" title={labels.story_points}>
            {sumPoints(backlog.stories)}
          </span>
        </header>
        <DropList id={key} ids={backlog.stories.map((s) => s.id)} className="rbx-stories" disabled={refused}>
          {backlog.stories
            .filter((s) => matches(s, query))
            .map((story) => (
              <SortableCard
                key={story.id}
                id={story.id}
                className={`rbx-story ${trackerClass(story)} ${story.closed ? 'rbx-closed' : ''}`}
                disabled={!can.update_stories || !story.editable}
                onOpen={() => editStory(story)}
              >
                {storyBody(story)}
              </SortableCard>
            ))}
        </DropList>
      </section>
    );
  }

  function storyBody(story: Item) {
    return (
      <>
        <a href={story.url} className="rbx-id">
          #{story.id}
        </a>
        <span className="rbx-tracker">{story.tracker}</span>
        <span className="rbx-subject">{story.subject}</span>
        <span className="rbx-assignee" title={labels.assignee}>
          {story.assignee ?? '-'}
        </span>
        <span className="rbx-meta">
          {data!.settings.show_project_name && <em>{story.project}</em>}
          {data!.settings.show_priority && <em>{story.priority}</em>}
          <em>{story.status}</em>
          <b>{story.story_points ?? '-'}</b>
        </span>
      </>
    );
  }

  return (
    <>
      <div className="rbx-toolbar">
        {can.create_sprints && (
          <button type="button" onClick={() => editSprint()}>
            {labels.new_sprint}
          </button>
        )}
        <input type="search" value={query} placeholder={labels.filter} aria-label={labels.filter} onChange={(e) => setQuery(e.target.value)} />
        {data.settings.autorefresh_wait > 0 && (
          <button type="button" onClick={toggleAuto}>
            {auto ? labels.disable_autorefresh : labels.enable_autorefresh}
          </button>
        )}
        <button type="button" onClick={() => void reload()}>
          {labels.refresh}
        </button>
        <button
          type="button"
          aria-pressed={multiline}
          onClick={() => {
            writeFlag('rbx-multiline', !multiline);
            setMultiline(!multiline);
          }}
        >
          {labels.multiline}
        </button>
        {data.velocity !== null && (
          <span className="rbx-velocity">
            {labels.velocity}: <b>{data.velocity}</b>
          </span>
        )}
      </div>
      {error && (
        <p className="rbx-error" role="alert">
          {labels.error}: {error}
        </p>
      )}
      <DndContext
        sensors={sensors}
        collisionDetection={collision}
        onDragStart={(e) => setDragging(Number(e.active.id))}
        onDragCancel={() => setDragging(null)}
        onDragEnd={onDragEnd}
      >
        <div className={`rbx-columns ${multiline ? 'rbx-multiline' : ''}`}>
          <div>
            {data.backlogs.sprints.map(renderBacklog)}
            {data.backlogs.releases.map(renderBacklog)}
            {closed ? (
              closed.map(renderBacklog)
            ) : (
              <button type="button" onClick={() => void loadClosed()}>
                {labels.show_closed_sprints}
              </button>
            )}
          </div>
          <div>{renderBacklog(data.backlogs.product)}</div>
        </div>
        <DragOverlay>{active && <div className={`rbx-story rbx-overlay ${trackerClass(active)}`}>{storyBody(active)}</div>}</DragOverlay>
      </DndContext>
      {dialog && <Dialog spec={dialog} labels={labels} onClose={() => setDialog(null)} />}
    </>
  );
}
