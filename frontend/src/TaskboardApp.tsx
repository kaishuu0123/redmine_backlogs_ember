import { DndContext, type DragEndEvent, DragOverlay } from '@dnd-kit/core';
import { useState } from 'react';
import { send } from './api';
import { Dialog, type DialogSpec, type Field } from './Dialog';
import { DropList, SortableCard, collision, dropTarget, useDragSensors } from './dnd';
import { useBoard } from './hooks';
import { canDropTask, cellKey, findContainer, moveItem, parseCellKey, sumPoints, taskLists, taskMoveParams } from './logic';
import type { Item, StoryRow, TaskboardData } from './types';

export function TaskboardApp({ url, base }: { url: string; base: string }) {
  const [dialog, setDialog] = useState<DialogSpec | null>(null);
  const [dragging, setDragging] = useState<number | null>(null);
  const [assignee, setAssignee] = useState('');
  const { data, setData, error, reload, mutate } = useBoard<TaskboardData>(`${url}/data`, dialog !== null || dragging !== null);
  const sensors = useDragSensors();

  if (!data) return <p className={error ? 'rbx-error' : 'rbx-loading'}>{error ?? '...'}</p>;
  const { labels, can, statuses, stories } = data;
  const lists = taskLists(stories, statuses.map((s) => s.id));
  const tasks = stories.flatMap((s) => s.tasks);
  const active = tasks.find((t) => t.id === dragging);
  const me = data.users.find((u) => u.me);
  const visible = (item: Item) => assignee === '' || String(item.assigned_to_id ?? '') === assignee;

  function onDragEnd(event: DragEndEvent) {
    setDragging(null);
    const task = tasks.find((t) => t.id === Number(event.active.id));
    const target = dropTarget(event, lists);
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

  function editImpediment(item: Item | null) {
    const allowed = item ? can.update_impediments : can.create_impediments;
    const statusField: Field[] = item
      ? [
          {
            name: 'status_id',
            label: labels.status,
            type: 'select',
            value: String(item.status_id),
            options: statuses.filter((s) => item.allowed_status_ids.includes(s.id)).map((s) => ({ value: String(s.id), label: s.name })),
          },
        ]
      : [];
    setDialog({
      title: item ? `${labels.impediments} #${item.id}` : labels.new_impediment,
      link: item ? { url: item.url, label: labels.open_issue } : undefined,
      fields: [
        { name: 'blocks', label: labels.blocks, type: 'text', value: item?.blocks ?? '', required: true },
        ...statusField,
        ...commonFields(item),
      ],
      submit: allowed
        ? (changed, values) =>
            mutate(() =>
              item
                ? send('PUT', `${base}/impediment/update/${item.id}`, { ...changed, project_id: data!.project.id })
                : send('POST', `${base}/impediment/create`, { ...values, fixed_version_id: data!.sprint.id, project_id: data!.project.id }),
            )
        : undefined,
    });
  }

  const card = (task: Item) => (
    <>
      <a href={task.url} className="rbx-id">
        #{task.id}
      </a>
      <span className="rbx-subject">{task.subject}</span>
      <span className="rbx-meta">
        <em>{task.assignee}</em>
        {data.settings.show_priority && <em>{task.priority}</em>}
        <b title={labels.remaining_hours}>{task.remaining_hours ?? ''}</b>
      </span>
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
        <label>
          {labels.assignee}{' '}
          <select value={assignee} onChange={(e) => setAssignee(e.target.value)}>
            <option value="">{labels.all}</option>
            {me && <option value={String(me.id)}>{labels.my_items}</option>}
            {data.users
              .filter((u) => !u.me)
              .map((u) => (
                <option key={u.id} value={String(u.id)}>
                  {u.name}
                </option>
              ))}
          </select>
        </label>
        <button type="button" onClick={() => void reload()}>
          {labels.refresh}
        </button>
      </div>
      {error && (
        <p className="rbx-error" role="alert">
          {labels.error}: {error}
        </p>
      )}

      <section className="rbx-impediments" aria-label={labels.impediments}>
        <h3>{labels.impediments}</h3>
        <ul>
          {data.impediments.filter(visible).map((i) => (
            <li key={i.id}>
              <button type="button" className={`rbx-task ${i.closed ? 'rbx-closed' : ''}`} onClick={() => editImpediment(i)}>
                #{i.id} {i.subject}
              </button>
            </li>
          ))}
          {can.create_impediments && (
            <li>
              <button type="button" onClick={() => editImpediment(null)}>
                {labels.new_impediment}
              </button>
            </li>
          )}
        </ul>
      </section>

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
              {stories.map((story) => (
                <tr key={story.id} data-story={story.id}>
                  <th className={`rbx-story-cell ${story.closed ? 'rbx-closed' : ''}`}>
                    <a href={story.url}>#{story.id}</a> {story.subject}
                    <span className="rbx-meta">
                      <em>{story.status}</em>
                      <b>{story.story_points ?? '-'}</b>
                    </span>
                    {can.create_tasks && story.can_add_task && (
                      <button type="button" onClick={() => newTask(story)}>
                        {labels.new_task}
                      </button>
                    )}
                  </th>
                  {statuses.map((status) => {
                    const key = cellKey(story.id, status.id);
                    return (
                      <td key={status.id}>
                        <DropList
                          id={key}
                          ids={lists[key].map((t) => t.id)}
                          className="rbx-cell"
                          disabled={!!active && !canDropTask(active, key, stories)}
                        >
                          {lists[key].filter(visible).map((task) => (
                            <SortableCard
                              key={task.id}
                              id={task.id}
                              className={`rbx-task ${task.closed ? 'rbx-closed' : ''}`}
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
