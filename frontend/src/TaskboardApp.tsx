import { DndContext, type DragEndEvent, DragOverlay } from '@dnd-kit/core';
import { useState } from 'react';
import { send } from './api';
import { CheckMenu } from './CheckMenu';
import { Dialog, type DialogSpec, type Field } from './Dialog';
import { IdLink } from './IdLink';
import { DropList, SortableCard, collision, dropTarget, useDragSensors } from './dnd';
import { useBoard } from './hooks';
import { canDropTask, cellKey, findContainer, moveItem, parseCellKey, sumPoints, taskLists, taskMoveParams, trackerStyle, type TaskFilter, showAll, storyVisible, taskVisible } from './logic';
import type { Item, StoryRow, TaskboardData } from './types';

export function TaskboardApp({ url, base }: { url: string; base: string }) {
  const [dialog, setDialog] = useState<DialogSpec | null>(null);
  const [dragging, setDragging] = useState<number | null>(null);
  const [filter, setFilter] = useState<TaskFilter>(showAll);
  const { data, setData, error, reload, mutate, auto, toggleAuto, flashed } = useBoard<TaskboardData>(`${url}/data`, dialog !== null || dragging !== null);
  const sensors = useDragSensors();

  if (!data) return <p className={error ? 'rbx-error' : 'rbx-loading'}>{error ?? '...'}</p>;
  const { labels, can, statuses, stories } = data;
  const lists = taskLists(stories, statuses.map((s) => s.id));
  const tasks = stories.flatMap((s) => s.tasks);
  const active = tasks.find((t) => t.id === dragging);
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
    setDragging(null);
    const task = tasks.find((t) => t.id === Number(event.active.id));
    const target = dropTarget(event, lists, true);
    if (!task || !target || !data || !canDropTask(task, target.to, stories)) return;
    const from = findContainer(lists, task.id)!;
    const next = moveItem(lists, task.id, target.to, target.overId, target.after);
    if (next === lists) return;
    if (from === target.to && next[from].every((item, i) => item.id === lists[from][i]?.id)) return;

    const params = taskMoveParams(task, target.to, next[target.to]);
    const cell = parseCellKey(target.to)!;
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
      {
        name: 'assigned_to_id',
        label: labels.assignee,
        type: 'select',
        value: String(item?.assigned_to_id ?? ''),
        options: [{ value: '', label: '-' }, ...data!.users.map((u) => ({ value: String(u.id), label: u.name }))],
      },
      { name: 'remaining_hours', label: labels.remaining_hours, type: 'number', value: String(item?.remaining_hours ?? '') },
      { name: 'description', label: labels.description, type: 'textarea', value: item?.description ?? '' },
    ];
  }

  function timeFields(): Field[] {
    if (!can.log_time) return [];
    const fields: Field[] = [
      { name: 'time_entry_hours', label: labels.time_entry_hours, type: 'number', value: '' },
      { name: 'time_entry_comments', label: labels.time_entry_comments, type: 'text', value: '' },
      { name: 'time_entry_spent_on', label: labels.time_entry_spent_on, type: 'date', value: '' },
    ];
    if (can.log_time_for_others) {
      fields.push({
        name: 'time_entry_user_id',
        label: labels.time_entry_user,
        type: 'select',
        value: String(me?.id ?? ''),
        options: data!.users.map((u) => ({ value: String(u.id), label: u.name })),
      });
    }
    return fields;
  }

  function newTask(story: StoryRow) {
    setDialog({
      title: `${labels.new_task}: ${story.subject}`,
      fields: commonFields(null),
      submit: (_, values) =>
        mutate(() => send('POST', `${base}/task`, { ...values, parent_issue_id: story.id, project_id: data!.project.id })),
    });
  }

  function editTask(task: Item) {
    const full = can.update_tasks && task.editable;
    const fields = [...commonFields(task), ...timeFields()].map((f) =>
      !full && f.name !== 'remaining_hours' ? { ...f, disabled: true } : f,
    );
    setDialog({
      title: `${task.tracker} #${task.id}`,
      link: { url: task.url, label: labels.open_issue },
      fields,
      submit:
        full || can.update_remaining_hours
          ? (changed, values) => {
              // 作業時間を記録する場合は関連項目をまとめて送る
              const time = values.time_entry_hours || values.time_entry_comments
                ? Object.fromEntries(Object.entries(values).filter(([k, v]) => k.startsWith('time_entry_') && v))
                : {};
              return mutate(() => send('PUT', `${base}/task/${task.id}`, { ...changed, ...time, project_id: data!.project.id }));
            }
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
      <div className="rbx-toolbar">
        <nav className="rbx-links">
          {data.links.map((l) => (
            <a key={l.url} href={l.url}>
              {l.label}
            </a>
          ))}
        </nav>
        <CheckMenu
          label={labels.filter_tasks}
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
        {data.settings.autorefresh_wait > 0 && (
          <button type="button" onClick={toggleAuto}>
            {auto ? labels.disable_autorefresh : labels.enable_autorefresh}
          </button>
        )}
        <button type="button" onClick={() => void reload(true)}>
          {labels.refresh}
        </button>
      </div>
      {error && (
        <p className="rbx-error" role="alert">
          {labels.error}: {error}
        </p>
      )}

      {stories.length === 0 && <p className="nodata">{labels.no_data}</p>}

      <DndContext
        sensors={sensors}
        collisionDetection={collision}
        onDragStart={(e) => setDragging(Number(e.active.id))}
        onDragCancel={() => setDragging(null)}
        onDragEnd={onDragEnd}
      >
        <div className="rbx-scroll">
          <table className="rbx-board">
            <thead>
              <tr>
                <th>{labels.story_points}: {sumPoints(stories)}</th>
                {statuses.map((s) => (
                  <th key={s.id}>{s.name}</th>
                ))}
              </tr>
            </thead>
            <tbody>
              {stories.filter((story) => storyVisible(story, filter)).map((story) => (
                <tr key={story.id} data-story={story.id}>
                  <th className={`rbx-story-cell ${story.closed ? 'rbx-closed' : ''}`}>
                    <div className={`rbx-note ${flashed.has(story.id) ? 'rbx-flash' : ''}`} style={trackerStyle(story)} title={story.tracker}>
                      <span className="rbx-idbar">
                        {story.remaining_hours !== null && <span title={labels.remaining_hours}>({story.remaining_hours}h)</span>}
                        <IdLink id={story.id} url={story.url} tooltipUrl={tooltipUrl(story.id)} />
                      </span>
                      <span className="rbx-subject">{story.subject}</span>
                      <span className="rbx-status">{story.status}</span>
                      {can.create_tasks && story.can_add_task && (
                        <button type="button" className="rbx-add" title={labels.new_task} aria-label={labels.new_task} onClick={() => newTask(story)}>
                          +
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
                          ids={lists[key].map((t) => t.id)}
                          className="rbx-cell"
                          grid
                          disabled={!!active && !canDropTask(active, key, stories)}
                        >
                          {lists[key].filter((task) => taskVisible(task, filter)).map((task) => (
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
      {dialog && <Dialog spec={dialog} labels={labels} onClose={() => setDialog(null)} />}
    </>
  );
}
