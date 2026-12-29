import { type FormEvent, type KeyboardEvent, useEffect, useRef, useState } from 'react';
import { type Params, withOriginal } from './api';
import type { Field } from './Dialog';
import type { Labels } from './types';

/** その場編集。Enter で保存、Esc で取り消し。複数行の欄では Enter は改行、Ctrl/⌘+Enter で保存。 */
export function InlineForm(props: {
  /** 入力中の値で選択肢が変わる場合は関数で渡す */
  fields: Field[] | ((values: Record<string, string>) => Field[]);
  focus?: string | null;
  labels: Labels;
  className: string;
  onSave: (changed: Params, values: Record<string, string>) => Promise<boolean>;
  onClose: () => void;
}) {
  const build = (values: Record<string, string>) => (typeof props.fields === 'function' ? props.fields(values) : props.fields);
  const [initial] = useState(() => Object.fromEntries(build({}).map((f) => [f.name, f.value])));
  const [values, setValues] = useState<Record<string, string>>(initial);
  const [busy, setBusy] = useState(false);
  const form = useRef<HTMLFormElement>(null);
  const fields = build(values);
  // 選択肢から外れた値は先頭の選択肢にする
  const valueOf = (f: Field) =>
    f.options && !f.options.some((o) => o.value === values[f.name]) ? f.options[0]?.value ?? '' : values[f.name] ?? f.value;

  useEffect(() => {
    const named = props.focus ? form.current?.querySelector<HTMLElement>(`[name="${props.focus}"]`) : null;
    (named ?? form.current?.querySelector<HTMLElement>('input[type="text"], input, select'))?.focus();
  }, [props.focus]);

  async function onSubmit(event: FormEvent) {
    event.preventDefault();
    if (busy) return;
    setBusy(true);
    const current = Object.fromEntries(fields.map((f) => [f.name, valueOf(f)]));
    const changed = Object.fromEntries(Object.entries(current).filter(([k, v]) => v !== initial[k]));
    const ok = await props.onSave(withOriginal(changed, initial), current);
    setBusy(false);
    // 失敗したときは入力内容を残す
    if (ok) props.onClose();
  }

  function onKeyDown(e: KeyboardEvent<HTMLFormElement>) {
    // 日本語入力の変換中の Enter / Esc は無視する
    if (e.nativeEvent.isComposing || e.keyCode === 229) {
      if (e.key === 'Enter') e.preventDefault();
      return;
    }
    if (e.key === 'Escape') props.onClose();
    else if (e.key === 'Enter' && !(e.target as HTMLElement).closest(e.ctrlKey || e.metaKey ? 'button' : 'button, textarea')) {
      e.preventDefault();
      form.current?.requestSubmit();
    }
  }

  return (
    <form ref={form} className={`rbx-inline ${props.className}`} onSubmit={onSubmit} onKeyDown={onKeyDown}>
      {fields.map((f) => {
        const common = {
          name: f.name,
          value: valueOf(f),
          required: f.required,
          'aria-label': f.label,
          title: f.label,
          onChange: (e: { target: { value: string } }) => setValues((v) => ({ ...v, [f.name]: e.target.value })),
        };
        return f.type === 'select' ? (
          <select key={f.name} {...common}>
            {f.options!.map((o) => (
              <option key={o.value} value={o.value}>
                {o.label}
              </option>
            ))}
          </select>
        ) : f.type === 'textarea' ? (
          <textarea key={f.name} rows={3} placeholder={f.label} className={`rbx-field-${f.name}`} {...common} />
        ) : (
          <input key={f.name} type={f.type} step={f.type === 'number' ? 'any' : undefined} className={`rbx-field-${f.name}`} {...common} />
        );
      })}
      {/* 元の画面と同じく、ボタンは 2 行目に置く */}
      <div className="rbx-inline-actions">
        {/* テーマは input の形のボタンを装飾することが多いので、本体のフォームに合わせる */}
        <input type="submit" value={props.labels.save} disabled={busy} />
        <input type="button" value={props.labels.cancel} onClick={props.onClose} />
      </div>
    </form>
  );
}
