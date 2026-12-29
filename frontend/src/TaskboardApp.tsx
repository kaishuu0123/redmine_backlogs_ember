import type { CSSProperties } from 'react';
import { DndContext, type DragEndEvent, DragOverlay } from '@dnd-kit/core';
import { useRef, useState } from 'react';
import { getJson, send } from './api';
import { useViewportWidth } from './useViewportWidth';
import { CheckMenu } from './CheckMenu';
import { Dialog, type DialogSpec, type Field } from './Dialog';
import { IdLink } from './IdLink';
import { DropList, SortableCard, collision, useDragPreview, useDragSensors } from './dnd';
import { useBoard } from './hooks';
import { canDropTask, cellKey, parseCellKey, sumPoints, taskLists, taskMoveParams, trackerStyle, type TaskFilter, showAll, storyVisible, taskVisible, storyFound, taskFound, today } from './logic';
import { PhaseTag } from './PhaseTag';
import { Switch } from './Switch';
import { Toolbar } from './Toolbar';
import type { Item, StoryRow, TaskboardData } from './types';
import { Icon } from './Icon';

/** 列の幅は、ステータスの列に横に並べるカードの枚数で指定する */
const COL_WIDTHS = [1, 2, 3, 4];
const COL_WIDTH_KEY = 'rbx-colwidth';
const readColWidth = () => {
  try {
    const w = Number(window.localStorage.getItem(COL_WIDTH_KEY));
    return COL_WIDTHS.includes(w) ? w : 2;
  } catch {
    return 2;
  }
};

export function TaskboardApp({ url, base }: { url: string; base: string }) {
  const [colWidth, setColWidth] = useState(readColWidth);
  const toolbarRef = useViewportWidth();
  const changeColWidth = (w: number) => {
    setColWidth(w);
    try {
      window.localStorage.setItem(COL_WIDTH_KEY, String(w));
    } catch {
      /* 保存できなくても動作は続ける */
    }
  };
  const [dialog, setDialog] = useState<DialogSpec | null>(null);
  const [timeDialog, setTimeDialog] = useState<DialogSpec | null>(null);
  const opening = useRef(0);
  const drag = useDragPreview((task, key) => canDropTask(task, key, data?.stories ?? []), true);
  const dragging = drag.dragging;
  const [filter, setFilter] = useState<TaskFilter>(showAll);
  const [query, setQuery] = useState('');
  const { data, setData, error, setError, reload, mutate, auto, toggleAuto, flashed } = useBoard<TaskboardData>(`${url}/data`, dialog !== null || timeDialog !== null || dragging !== null);
  const sensors = useDragSensors();

  if (!data) return <p className={error ? 'rbx-error' : 'rbx-loading'}>{error ?? '...'}</p>;
  const { labels, can, statuses, stories } = data;
  const lists = taskLists(stories, statuses.map((s) => s.id));
  const tasks = stories.flatMap((s) => s.tasks);
  const active = tasks.find((t) => t.id === dragging);
  const shown = drag.view(lists);
  const me = data.users.find((u) => u.me);
  const tooltipUrl = (id: number) => `${base}/story/tooltip/${id}?project_id=${data.project.id}`;
  function toggleFilter(key: string) {
    if (key === 'empty') setFilter({ ...filter, emptyStories: !filter.emptyStories });
    else if (key === 'closed') setFilter({ ...filter, closedStories: !filter.closedStories });
    else {
      const id = Number(key);
      const hiddenUsers = filter.hiddenUsers.includes(id) ? filter.hiddenUsers.filter((u) => u !== id) : [...filter.hiddenUsers, id];
      setFilter({ ...filter, hiddenUsers });
    }
  }

  function onDragEnd(event: DragEndEvent) {
    const moving = drag.drop(event, lists);
    const task = tasks.find((t) => t.id === moving?.id);
    if (!moving || !task || !data) return;
    const { next, to } = moving;

    const params = taskMoveParams(task, to, next[to]);
    const cell = parseCellKey(to)!;
    const moved = { ...task, status_id: cell.statusId, parent_id: cell.storyId };
    setData({
      ...data,
      stories: stories.map((story) => ({
        ...story,
        tasks: statuses.flatMap((s) =>
          (next[cellKey(story.id, s.id)] ?? []).map((t) => (t.id === moved.id ? moved : t)),
        ),
      })),
    });
    void mutate(() => send('PUT', `${base}/task/${task.id}`, { ...params, project_id: data.project.id }));
  }

  function commonFields(item: Item | null): Field[] {
    return [
      { name: 'subject', label: labels.subject, type: 'text', value: item?.subject ?? '', required: true },
      { name: 'description', label: labels.description, type: 'textarea', value: item?.description ?? '' },
      {
        name: 'assigned_to_id',
        label: labels.assignee,
        type: 'select',
        value: String(item?.assigned_to_id ?? ''),
        options: [
          { value: '', label: '-' },
          ...(me ? [{ value: 'me', label: `<< ${labels.me} >>` }] : []),
          ...data!.users.map((u) => ({ value: String(u.id), label: u.name })),
        ],
        me: String(data!.user_id),
        side: true,
      },
      { name: 'remaining_hours', label: labels.remaining_hours, type: 'number', value: String(item?.remaining_hours ?? ''), side: true },
    ];
  }

  /** 作業時間はチケットとは別の記録なので、専用のダイアログにする */
  function logTime(task: Item) {
    const fields: Field[] = [
      { name: 'time_entry_hours', label: labels.time_entry_hours, type: 'number', value: '', required: true },
      { name: 'time_entry_comments', label: labels.time_entry_comments, type: 'text', value: '' },
      { name: 'time_entry_spent_on', label: labels.time_entry_spent_on, type: 'date', value: today() },
    ];
    if (can.log_time_for_others) {
      fields.push({
        name: 'time_entry_user_id',
        label: labels.time_entry_user,
        type: 'select',
        value: String(data!.user_id),
        // メンバーでない管理者なども、自分を選べるようにする
        options: [...(me ? [] : [{ id: data!.user_id, name: data!.user_name }]), ...data!.users].map((u) => ({ value: String(u.id), label: u.name })),
      });
    }
    setTimeDialog({
      title: `${labels.log_time}: #${task.id} ${task.subject}`,
      fields,
      submit: (_, values) =>
        mutate(() => send('PUT', `${base}/task/${task.id}`, { ...values, project_id: data!.project.id })),
    });
  }

  function newTask(story: StoryRow) {
    setDialog({
      title: `${labels.new_task}: ${story.subject}`,
      fields: commonFields(null),
      submit: (_, values) =>
        mutate(() => send('POST', `${base}/task`, { ...values, parent_issue_id: story.id, project_id: data!.project.id })),
    });
  }

  /** 画面が古いまま編集しないように、最新の内容を読み直してから開く */
  async function editTask(stale: Item) {
    const request = ++opening.current;
    let task: Item;
    try {
      task = (await getJson<{ item: Item }>(`${base}/story/item/${stale.id}?project_id=${data!.project.id}`)).item;
    } catch (e) {
      setError((e as Error).message);
      return;
    }
    // 読み込み中に別のものを開いた場合は、後のほうを優先する
    if (request !== opening.current) return;
    const full = can.update_tasks && task.editable;
    const fields = commonFields(task).map((f) =>
      !full && f.name !== 'remaining_hours' ? { ...f, disabled: true } : f,
    );
    setDialog({
      title: `${task.tracker} #${task.id}`,
      link: { url: task.url, label: labels.open_issue },
      action: can.log_time && (full || can.update_remaining_hours) ? { label: labels.log_time, onClick: () => logTime(task) } : undefined,
      fields: [{ name: 'status', label: labels.status, type: 'static', value: task.status, side: true }, ...fields],
      submit:
        full || can.update_remaining_hours
          ? (changed) => mutate(() => send('PUT', `${base}/task/${task.id}`, { ...changed, project_id: data!.project.id }))
          : undefined,
    });
  }

  const card = (task: Item) => (
    <>
      <span className="rbx-idbar">
        <IdLink id={task.id} url={task.url} tooltipUrl={tooltipUrl(task.id)} />
      </span>
      <span className="rbx-subject">{task.subject}</span>
      <span className="rbx-assignee" title={labels.assignee}>
        {task.assignee ?? '-'}
      </span>
      {data.settings.show_priority && <span className="rbx-priority">{task.priority}</span>}
      {task.remaining_hours !== null && (
        <b className="rbx-hours" title={labels.remaining_hours}>
          {task.remaining_hours}
        </b>
      )}
    </>
  );

  return (
    <>
      {error && !dialog && !timeDialog && (
        <div className="flash error rbx-error" role="alert">
          {labels.error}: {error}
        </div>
      )}
      {data.warnings.map((w) => (
        <div key={w} className="flash warning rbx-error" role="alert">
          {w}
        </div>
      ))}
      <Toolbar label={labels.menu} ref={toolbarRef}>
        <nav className="rbx-links">
          {data.links.map((l) => (
            <a key={l.url} href={l.url}>
              <Icon name="arrowLeft" size={14} /> {l.label}
            </a>
          ))}
        </nav>
        <span className="rbx-dates">
          {data.sprint.sprint_start_date ?? ''} - {data.sprint.effective_date ?? ''}
          <PhaseTag sprint={data.sprint} labels={labels} />
        </span>
        <input type="search" value={query} placeholder={labels.filter} aria-label={labels.filter} onChange={(e) => setQuery(e.target.value)} />
        <Switch label={labels.autorefresh} checked={auto} onChange={toggleAuto} />
        <button type="button" onClick={() => void reload(true)}>
          <Icon name="reload" size={14} /> {labels.refresh}
        </button>
        <label className="rbx-colwidth">
          {labels.column_width}
          <select value={colWidth} onChange={(e) => changeColWidth(Number(e.target.value))}>
            {COL_WIDTHS.map((w) => (
              <option key={w} value={w}>
                {w}
              </option>
            ))}
          </select>
        </label>
        <CheckMenu
          label={labels.view_options}
          onToggle={toggleFilter}
          groups={[
            {
              items: [
                { key: 'empty', label: labels.empty_stories, checked: filter.emptyStories },
                { key: 'closed', label: labels.closed_stories, checked: filter.closedStories },
              ],
            },
            { label: labels.users, items: data.users.map((u) => ({ key: String(u.id), label: u.name, checked: !filter.hiddenUsers.includes(u.id) })) },
          ]}
        >
          <p>
            <button type="button" onClick={() => setFilter(showAll)}>
              {labels.all_tasks}
            </button>
            <button
              type="button"
              onClick={() => setFilter({ hiddenUsers: data.users.filter((u) => u.id !== data.user_id).map((u) => u.id), emptyStories: false, closedStories: false })}
            >
              {labels.my_tasks}
            </button>
          </p>
        </CheckMenu>
      </Toolbar>

      {stories.length === 0 && <p className="nodata">{labels.no_data}</p>}

      <DndContext
        sensors={sensors}
        collisionDetection={collision}
        onDragStart={drag.onDragStart}
        onDragOver={(e) => drag.onDragOver(e, lists)}
        onDragCancel={drag.onDragCancel}
        onDragEnd={onDragEnd}
      >
        <div className="rbx-scroll">
          <table className="rbx-board" style={{ width: 221 + data.statuses.length * (colWidth * 118 + 7), '--cols': colWidth } as CSSProperties}>
            <thead>
              <tr>
                <th>{labels.story_points}: {sumPoints(stories)}</th>
                {statuses.map((s) => (
                  <th key={s.id}>{s.name}</th>
                ))}
              </tr>
            </thead>
            <tbody>
              {stories.filter((story) => storyVisible(story, filter) && storyFound(story, filter, query)).map((story) => (
                <tr key={story.id} data-story={story.id}>
                  <th className={`rbx-story-cell ${story.closed ? 'rbx-closed' : ''}`}>
                    <div className={`rbx-note ${flashed.has(story.id) ? 'rbx-flash' : ''}`} style={trackerStyle(story)} title={story.tracker}>
                      <span className="rbx-idbar">
                        <IdLink id={story.id} url={story.url} tooltipUrl={tooltipUrl(story.id)} />
                        {story.remaining_hours !== null && <span title={labels.remaining_hours}>({story.remaining_hours}h)</span>}
                      </span>
                      <span className="rbx-subject">{story.subject}</span>
                      {data.settings.show_priority && <span className="rbx-priority">{story.priority}</span>}
                      {can.create_tasks && story.can_add_task && (
                        <button type="button" className="rbx-add" title={labels.new_task} aria-label={labels.new_task} onClick={() => newTask(story)}>
                          <Icon name="plus" size={14} />
                        </button>
                      )}
                      {story.story_points !== null && <b className="rbx-badge">{story.story_points}</b>}
                    </div>
                  </th>
                  {statuses.map((status) => {
                    const key = cellKey(story.id, status.id);
                    return (
                      <td key={status.id}>
                        <DropList
                          id={key}
                          ids={shown[key].map((t) => t.id)}
                          className="rbx-cell"
                          grid
                          disabled={!!active && !canDropTask(active, key, stories)}
                        >
                          {shown[key].filter((task) => taskVisible(task, filter) && taskFound(story, task, query)).map((task) => (
                            <SortableCard
                              key={task.id}
                              id={task.id}
                              className={`rbx-task ${task.closed ? 'rbx-closed' : ''} ${flashed.has(task.id) ? 'rbx-flash' : ''}`}
                              color={task.color}
                              disabled={!can.update_tasks || !task.editable}
                              onOpen={() => editTask(task)}
                            >
                              {card(task)}
                            </SortableCard>
                          ))}
                        </DropList>
                      </td>
                    );
                  })}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <DragOverlay>{active && <div className="rbx-task rbx-overlay">{card(active)}</div>}</DragOverlay>
      </DndContext>
      {dialog && <Dialog spec={dialog} labels={labels} error={error} onClose={() => setDialog(null)} />}
      {/* 編集中の内容を残せるように、編集ダイアログの上に重ねる */}
      {timeDialog && <Dialog spec={timeDialog} labels={labels} error={error} onClose={() => setTimeDialog(null)} />}
    </>
  );
}
