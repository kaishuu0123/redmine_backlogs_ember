import type { CSSProperties } from 'react';
import { DndContext, type DragEndEvent, DragOverlay } from '@dnd-kit/core';
import { useEffect, useState } from 'react';
import { getJson, send } from './api';
import { CheckMenu } from './CheckMenu';
import type { Field } from './Dialog';
import { IdLink } from './IdLink';
import { Menu } from './Menu';
import { InlineForm } from './Inline';
import { DropList, SortableCard, collision, useDragPreview, useDragSensors } from './dnd';
import { readFlag, useBoard, writeFlag } from './hooks';
import { type Lists, backlogKey, findContainer, matches, storyMoveParams, sumPoints, trackerStyle } from './logic';
import { PhaseTag } from './PhaseTag';
import { Switch } from './Switch';
import { Toolbar } from './Toolbar';
import type { Backlog, BacklogData, Item } from './types';
import { Icon } from './Icon';

const CLOSED_STEP = 10;

const isoDate = (offset = 0) => {
  const d = new Date();
  d.setDate(d.getDate() + offset);
  return new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 10);
};

type Editing =
  | { type: 'story'; id: number; field: string | null }
  | { type: 'new-story'; key: string }
  | { type: 'header'; key: string; field: string | null }
  | { type: 'new-sprint' };

const readList = (key: string): string[] => {
  try {
    return JSON.parse(window.localStorage.getItem(key) ?? '[]') as string[];
  } catch {
    return [];
  }
};

export function BacklogApp({ url, base }: { url: string; base: string }) {
  const [editing, setEditing] = useState<Editing | null>(null);
  const [hidden, setHidden] = useState<string[] | null>(null);
  const drag = useDragPreview((story, key) => {
    const target = data && [...data.backlogs.sprints, ...data.backlogs.releases, data.backlogs.product, ...(closed ?? [])].find((x) => backlogKey(x) === key);
    return !!target && target.accepts_stories;
  });
  const dragging = drag.dragging;
  const [query, setQuery] = useState('');
  const [multiline, setMultiline] = useState(() => readFlag('rbx-multiline'));
  const [closed, setClosed] = useState<Backlog[] | null>(null);
  // 完了したスプリントは新しいものから少しずつ表示する
  const [closedLimit, setClosedLimit] = useState(CLOSED_STEP);
  const [closedMore, setClosedMore] = useState(false);
  const { data, setData, error, setError, reload, mutate, auto, toggleAuto, flashed } = useBoard<BacklogData>(
    `${url}/data`,
    editing !== null || dragging !== null,
  );
  const sensors = useDragSensors();
  const [allowed, setAllowed] = useState<{ id: number; ids: number[] } | null>(null);
  const editingStory = editing?.type === 'story' ? editing.id : null;
  const projectId = data?.project.id;
  // 選べるステータスは、編集を始めたストーリーの分だけ取得する
  useEffect(() => {
    setAllowed(null);
    if (editingStory === null) return;
    let current = true;
    getJson<{ allowed_status_ids: number[] }>(`${base}/story/statuses/${editingStory}?project_id=${projectId}`)
      .then((r) => current && setAllowed({ id: editingStory, ids: r.allowed_status_ids }))
      .catch((e: Error) => current && setError(e.message));
    return () => {
      current = false;
    };
  }, [base, editingStory, projectId, setError]);

  if (!data) return <p className={error ? 'rbx-error' : 'rbx-loading'}>{error ?? '...'}</p>;
  const { labels, can } = data;
  const open = [...data.backlogs.sprints, ...data.backlogs.releases, data.backlogs.product];
  const all = [...open, ...(closed ?? [])];
  const lists: Lists = Object.fromEntries(all.map((b) => [backlogKey(b), b.stories]));
  const byKey = new Map(all.map((b) => [backlogKey(b), b]));
  const items = all.flatMap((b) => b.stories);
  // 番号の列は、表示中でいちばん長い番号 (「#」を含む) の幅に揃える
  const idWidth = `calc(${Math.max(0, ...items.map((i) => String(i.id).length)) + 1}ch + 0.3em)`;
  const active = items.find((i) => i.id === dragging);

  // 非表示にしたバックログはプロジェクトごとにブラウザへ保存する
  const hiddenKey = `rbx-hidden-${data.project.id}`;
  const hiddenKeys = hidden ?? readList(hiddenKey);
  const shown = (b: Backlog) => !hiddenKeys.includes(backlogKey(b));
  function toggleShown(key: string) {
    const next = hiddenKeys.includes(key) ? hiddenKeys.filter((k) => k !== key) : [...hiddenKeys, key];
    try {
      window.localStorage.setItem(hiddenKey, JSON.stringify(next));
    } catch {
      /* 保存できなくても画面には反映する */
    }
    setHidden(next);
  }
  const nameOf = (b: Backlog) => b.sprint?.name ?? b.release?.name ?? labels.product_backlog;
  const close = () => setEditing(null);

  async function loadClosed(limit = closedLimit) {
    try {
      const result = await getJson<{ sprints: Backlog[]; more: boolean }>(`${url}/closed_sprints?limit=${limit}`);
      setClosed(result.sprints);
      setClosedMore(result.more);
      setClosedLimit(limit);
    } catch (e) {
      setError((e as Error).message);
    }
  }

  function onDragEnd(event: DragEndEvent) {
    const moving = drag.drop(event, lists);
    if (!moving || !data) return;
    const { id, next, from } = moving;

    const to = byKey.get(moving.to)!;
    const params = storyMoveParams(to, next[moving.to], id, from !== moving.to);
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

  function newStoryForm(backlog: Backlog) {
    const trackers = data!.trackers.filter((t) => data!.project.tracker_ids.includes(t.id));
    const fields = (): Field[] => [
      { name: 'tracker_id', label: labels.tracker, type: 'select', value: String((trackers.find((t) => t.id === data!.default_tracker_id) ?? trackers[0]).id), options: trackers.map((t) => ({ value: String(t.id), label: t.name })) },
      { name: 'subject', label: labels.subject, type: 'text', value: '', required: true },
      pointsField(null),
    ];
    return (
      <li key="new" className="rbx-story rbx-editing">
        <InlineForm
          className="rbx-inline-story"
          fields={fields}
          focus="subject"
          labels={labels}
          onClose={close}
          onSave={(_, values) =>
            mutate(() =>
              send('POST', `${base}/story/create`, {
                ...values,
                project_id: data!.project.id,
                fixed_version_id: backlog.kind === 'sprint' ? backlog.id : undefined,
                release_id: backlog.kind === 'release' ? backlog.id : undefined,
              }),
            )
          }
        />
      </li>
    );
  }

  // そのプロジェクトで使える種別。現在の種別は必ず含める
  function trackerOptions(story: Item) {
    const options = data!.trackers.filter((t) => data!.project.tracker_ids.includes(t.id)).map((t) => ({ value: String(t.id), label: t.name }));
    if (!options.some((o) => o.value === String(story.tracker_id))) options.unshift({ value: String(story.tracker_id), label: story.tracker });
    return options;
  }

  function storyForm(story: Item, field: string | null) {
    // 取得できるまでは、今のステータスだけを出す
    const ids = allowed?.id === story.id ? allowed.ids : [story.status_id];
    const statuses = data!.statuses.filter((s) => ids.includes(s.id));
    return (
      <li key={story.id} className="rbx-story rbx-editing" style={trackerStyle(story)} data-id={story.id}>
        <span className="rbx-id">#{story.id}</span>
        <InlineForm
          className="rbx-inline-story"
          focus={field ?? 'subject'}
          labels={labels}
          onClose={close}
          fields={[
            { name: 'tracker_id', label: labels.tracker, type: 'select', value: String(story.tracker_id), options: trackerOptions(story) },
            { name: 'subject', label: labels.subject, type: 'text', value: story.subject, required: true },
            { name: 'status_id', label: labels.status, type: 'select', value: String(story.status_id), options: statuses.map((s) => ({ value: String(s.id), label: s.name })) },
            pointsField(story.story_points),
          ]}
          onSave={(changed) => mutate(() => send('PUT', `${base}/story/update/${story.id}`, { ...changed, project_id: data!.project.id }))}
        />
      </li>
    );
  }

  function sprintFields(sprint?: Backlog['sprint']): Field[] {
    return [
      { name: 'name', label: labels.name, type: 'text', value: sprint?.name ?? '', required: true },
      { name: 'sprint_start_date', label: labels.start_date, type: 'date', value: sprint ? (sprint.sprint_start_date ?? '') : isoDate() },
      { name: 'effective_date', label: labels.end_date, type: 'date', value: sprint ? (sprint.effective_date ?? '') : isoDate(14) },
      { name: 'description', label: labels.description, type: 'textarea', value: sprint?.description ?? '' },
    ];
  }

  function headerForm(backlog: Backlog, field: string | null) {
    const { sprint, release } = backlog;
    const fields: Field[] = release
      ? [
          { name: 'name', label: labels.name, type: 'text', value: release.name, required: true },
          { name: 'release_start_date', label: labels.release_start_date, type: 'date', value: release.release_start_date ?? '', required: true },
          { name: 'release_end_date', label: labels.release_end_date, type: 'date', value: release.release_end_date ?? '', required: true },
        ]
      : sprintFields(sprint);
    const path = release ? `release/${release.id}` : `sprint/${backlog.id}`;
    return (
      <InlineForm
        className="rbx-inline-header"
        fields={fields}
        focus={field ?? 'name'}
        labels={labels}
        onClose={close}
        onSave={(changed) => mutate(() => send('PUT', `${base}/${path}/update`, changed))}
      />
    );
  }

  function closeSprint(backlog: Backlog) {
    void mutate(() => send('POST', `${base}/sprint/${backlog.id}/close`)).then(() => closed && loadClosed());
  }

  // 期日を過ぎて未完了のチケットがないバージョンを閉じる (Redmine 本体の「完了したバージョンを終了」と同じ)
  function closeCompleted() {
    if (!window.confirm(labels.confirm_close_completed)) return;
    void mutate(() => send('PUT', `${base}/sprints/${data!.project.identifier}/close_completed`)).then(() => closed && loadClosed());
  }

  function resetSprint(backlog: Backlog) {
    if (window.confirm(labels.confirm_reset)) void mutate(() => send('POST', `${base}/sprint/${backlog.id}/reset`));
  }

  function renderBacklog(backlog: Backlog) {
    const key = backlogKey(backlog);
    const name = nameOf(backlog);
    const canEditHeader = backlog.kind === 'sprint' ? can.update_sprints : backlog.kind === 'release' && !!backlog.editable;
    const editHeader = (field: string | null) => canEditHeader && setEditing({ type: 'header', key, field });
    const editingHeader = editing?.type === 'header' && editing.key === key ? editing : null;
    const newStoryHere = editing?.type === 'new-story' && editing.key === key;
    const dates = backlog.sprint
      ? [backlog.sprint.sprint_start_date, backlog.sprint.effective_date]
      : backlog.release
        ? [backlog.release.release_start_date, backlog.release.release_end_date]
        : null;
    const dragged = items.find((i) => i.id === dragging);
    const refused =
      !!dragged && findContainer(lists, dragged.id) !== key && !backlog.accepts_stories;
    return (
      <section key={key} className={`rbx-backlog rbx-${backlog.kind}`} data-backlog={key} aria-label={name}>
        <header className={editingHeader ? 'rbx-editing' : ''}>
          {editingHeader ? (
            headerForm(backlog, editingHeader.field)
          ) : (
            <>
              <h3>
                <span className="rbx-name">
                  {canEditHeader ? (
                    <button type="button" className="rbx-title" onClick={() => editHeader('name')}>
                      {name}
                    </button>
                  ) : (
                    name
                  )}
                </span>
                {backlog.release && <small className="rbx-kind">{labels.release}</small>}
                {backlog.sprint && <PhaseTag sprint={backlog.sprint} labels={labels} />}
              </h3>
              {dates && (
                <span className="rbx-dates">
                  <span onClick={() => editHeader(backlog.release ? 'release_start_date' : 'sprint_start_date')}>{dates[0] ?? ''}</span>
                  {' - '}
                  <span onClick={() => editHeader(backlog.release ? 'release_end_date' : 'effective_date')}>{dates[1] ?? ''}</span>
                </span>
              )}
            </>
          )}
          {!editingHeader &&
            backlog.links
              .filter((l) => l.primary)
              .map((l) => (
                <a key={l.url} className="rbx-primary-link" href={l.url}>
                  {l.label}
                </a>
              ))}
          {/* 危険な操作は区切って一番下に置く */}
          <Menu label={`${name} menu`} title={labels.menu}>
            <div className="rbx-menu-header">
              {labels.total_points}: <b>{sumPoints(backlog.stories)}</b>
            </div>
            {can.create_stories && backlog.can_add_story && data!.project.tracker_ids.length > 0 && (
              <button type="button" onClick={() => setEditing({ type: 'new-story', key })}>
                {labels.new_story}
              </button>
            )}
            {backlog.links
              .filter((l) => !l.primary)
              .map((l) => (
                <a key={l.url} href={l.url}>
                  {l.label}
                </a>
              ))}
            {backlog.can_close && (
              <button type="button" onClick={() => closeSprint(backlog)}>
                {labels.close}
              </button>
            )}
            {backlog.can_reset && (
              <button type="button" className="rbx-danger" onClick={() => resetSprint(backlog)}>
                {labels.reset}
              </button>
            )}
          </Menu>
        </header>
        <DropList id={key} ids={(drag.view(lists)[key] ?? backlog.stories).map((s) => s.id)} className="rbx-stories" disabled={refused}>
          {newStoryHere && data!.new_story_position === 'top' && newStoryForm(backlog)}
          {(drag.view(lists)[key] ?? backlog.stories)
            .filter((s) => matches(s, query))
            .map((story) =>
              editing?.type === 'story' && editing.id === story.id ? (
                storyForm(story, editing.field)
              ) : (
                <SortableCard
                  key={story.id}
                  id={story.id}
                  className={`rbx-story ${story.closed ? 'rbx-closed' : ''} ${flashed.has(story.id) ? 'rbx-flash' : ''}`}
                  style={trackerStyle(story)}
                  title={story.tracker}
                  disabled={!can.update_stories || !story.editable}
                  onOpen={(field) => can.update_stories && story.editable && setEditing({ type: 'story', id: story.id, field })}
                >
                  {storyBody(story)}
                </SortableCard>
              ),
            )}
          {newStoryHere && data!.new_story_position !== 'top' && newStoryForm(backlog)}
        </DropList>
      </section>
    );
  }

  function storyBody(story: Item) {
    return (
      <>
        <IdLink id={story.id} url={story.url} tooltipUrl={`${base}/story/tooltip/${story.id}?project_id=${data!.project.id}`} />
        <span className="rbx-subject" data-field="subject">
          {story.subject}
        </span>
        <span className="rbx-meta">
          {data!.settings.show_priority && <em>{story.priority}</em>}
          <em data-field="status_id">{story.status}</em>
          <b className="rbx-points" data-field="story_points">{story.story_points ?? '-'}</b>
        </span>
      </>
    );
  }

  const leftAll = [...data.backlogs.sprints, ...data.backlogs.releases];
  const left = leftAll.filter(shown);
  const newSprint = editing?.type === 'new-sprint';
  const showLeft = newSprint || left.length > 0 || leftAll.length === 0;
  const showRight = shown(data.backlogs.product);
  const option = (b: Backlog) => ({ key: backlogKey(b), label: nameOf(b), checked: shown(b) });

  return (
    <>
      {error && (
        <div className="flash error rbx-error" role="alert">
          {labels.error}: {error}
        </div>
      )}
      <Toolbar label={labels.menu}>
        {can.create_sprints && (
          <button type="button" onClick={() => setEditing({ type: 'new-sprint' })}>
            {labels.new_sprint}
          </button>
        )}
        {can.close_completed && (
          <button type="button" onClick={closeCompleted}>
            {labels.close_completed}
          </button>
        )}
        <input type="search" value={query} placeholder={labels.filter} aria-label={labels.filter} onChange={(e) => setQuery(e.target.value)} />
        <Switch label={labels.autorefresh} checked={auto} onChange={toggleAuto} />
        <button type="button" onClick={() => void reload(true)}>
          <Icon name="reload" size={14} /> {labels.refresh}
        </button>
        <Switch
          label={labels.multiline}
          checked={multiline}
          onChange={() => {
            writeFlag('rbx-multiline', !multiline);
            setMultiline(!multiline);
          }}
        />
        <CheckMenu
          label={labels.view_options}
          onToggle={toggleShown}
          groups={[
            { label: labels.sprints, items: data.backlogs.sprints.map(option) },
            { label: labels.backlogs, items: [...data.backlogs.releases, data.backlogs.product].map(option) },
          ]}
        />
      </Toolbar>
      <DndContext
        sensors={sensors}
        collisionDetection={collision}
        onDragStart={drag.onDragStart}
        onDragOver={(e) => drag.onDragOver(e, lists)}
        onDragCancel={drag.onDragCancel}
        onDragEnd={onDragEnd}
      >
        <div className={`rbx-columns ${multiline ? 'rbx-multiline' : ''} ${showLeft && showRight ? '' : 'rbx-single'}`} style={{ '--idw': idWidth } as CSSProperties}>
          {showLeft && (
            <div>
              {newSprint && (
                <section className="rbx-backlog">
                  <header className="rbx-editing">
                    <InlineForm
                      className="rbx-inline-header"
                      fields={sprintFields()}
                      labels={labels}
                      onClose={close}
                      onSave={(_, values) => mutate(() => send('POST', `${base}/sprint/create`, { ...values, project_id: data.project.identifier }))}
                    />
                  </header>
                </section>
              )}
              {left.map(renderBacklog)}
              {closed?.map(renderBacklog)}
              {!closed ? (
                <button type="button" onClick={() => void loadClosed()}>
                  {labels.show_closed_sprints}
                </button>
              ) : (
                closedMore && (
                  <button type="button" onClick={() => void loadClosed(closedLimit + CLOSED_STEP)}>
                    {labels.show_more_sprints}
                  </button>
                )
              )}
            </div>
          )}
          {showRight && <div>{renderBacklog(data.backlogs.product)}</div>}
        </div>
        <DragOverlay>{active && <div className="rbx-story rbx-overlay" style={trackerStyle(active)}>{storyBody(active)}</div>}</DragOverlay>
      </DndContext>
    </>
  );
}
