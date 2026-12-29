import { type FormEvent, useEffect, useRef, useState } from 'react';
import { type Params, withOriginal } from './api';
import type { Labels } from './types';
import { Icon } from './Icon';

export interface Field {
  name: string;
  label: string;
  type: 'text' | 'textarea' | 'select' | 'date' | 'number' | 'static';
  value: string;
  options?: { value: string; label: string }[];
  required?: boolean;
  disabled?: boolean;
  /** 右側の属性欄に並べる */
  side?: boolean;
  /** 値が "me" の選択肢 (<< 自分 >>) を選んだときに入れる値 */
  me?: string;
}

export interface DialogSpec {
  title: string;
  fields: Field[];
  link?: { url: string; label: string };
  action?: { label: string; onClick: () => void };
  /** 保存不可の場合は省略する */
  submit?: (changed: Params, values: Record<string, string>) => Promise<boolean>;
}

export function Dialog({ spec, labels, error, onClose }: { spec: DialogSpec; labels: Labels; error?: string | null; onClose: () => void }) {
  const initial = Object.fromEntries(spec.fields.map((f) => [f.name, f.value]));
  const [values, setValues] = useState<Record<string, string>>(initial);
  const [busy, setBusy] = useState(false);
  const [failed, setFailed] = useState(false);
  const form = useRef<HTMLFormElement>(null);

  useEffect(() => {
    form.current?.querySelector<HTMLElement>('input, textarea, select')?.focus();
  }, []);

  // 入力欄で文字を選択して外で指を離しても閉じないように、押し始めた場所を覚えておく
  const pressedOutside = useRef(false);

  /** うっかり閉じて入力を失わないように、変更があれば確認する (キャンセルボタンは確認しない) */
  function dismiss() {
    const dirty = Object.entries(values).some(([k, v]) => v !== initial[k]);
    if (!dirty || window.confirm(labels.confirm_discard)) onClose();
  }

  async function onSubmit(event: FormEvent) {
    event.preventDefault();
    if (!spec.submit || busy) return;
    setBusy(true);
    const changed = Object.fromEntries(Object.entries(values).filter(([k, v]) => v !== initial[k]));
    const ok = await spec.submit(withOriginal(changed, initial), values);
    setBusy(false);
    // 失敗したときは入力内容を残す
    setFailed(!ok);
    if (ok) onClose();
  }

  function renderField(field: Field) {
    const common = {
      name: field.name,
      value: values[field.name],
      required: field.required,
      disabled: field.disabled || !spec.submit,
      onChange: (e: { target: { value: string } }) => {
        const value = e.target.value === 'me' ? field.me! : e.target.value;
        setValues((v) => ({ ...v, [field.name]: value }));
      },
    };
    return (
      <label key={field.name} className={`rbx-field rbx-field-${field.name}`}>
        <span>{field.label}</span>
        {field.type === 'textarea' ? (
          <textarea rows={10} {...common} />
        ) : field.type === 'select' ? (
          <select {...common}>
            {field.options!.map((o) => (
              <option key={o.value} value={o.value}>
                {o.label}
              </option>
            ))}
          </select>
        ) : field.type === 'static' ? (
          <output>{field.value}</output>
        ) : (
          <input type={field.type} step={field.type === 'number' ? 'any' : undefined} {...common} />
        )}
      </label>
    );
  }

  const side = spec.fields.filter((f) => f.side);

  return (
    <div
      className="rbx-backdrop"
      onKeyDown={(e) => e.key === 'Escape' && !e.nativeEvent.isComposing && dismiss()}
      onMouseDown={(e) => {
        pressedOutside.current = e.target === e.currentTarget;
        // 確認で「戻る」を選んだ後も Esc が効くように、フォーカスをダイアログに残す
        if (pressedOutside.current) e.preventDefault();
      }}
      onClick={(e) => pressedOutside.current && e.target === e.currentTarget && dismiss()}
    >
      <form
        ref={form}
        className={`rbx-dialog ${side.length ? 'rbx-wide' : ''}`}
        role="dialog"
        aria-modal="true"
        aria-label={spec.title}
        onSubmit={onSubmit}
      >
        <header>
          <h3>{spec.title}</h3>
          {spec.link && (
            <a href={spec.link.url} target="_blank" rel="noreferrer">
              {spec.link.label} <Icon name="external" size={14} />
            </a>
          )}
          <button type="button" className="rbx-close" aria-label={labels.close} onClick={dismiss}>
            <Icon name="close" size={20} />
          </button>
        </header>
        {failed && error && (
          <p className="rbx-dialog-error" role="alert">
            {error}
          </p>
        )}
        <div className="rbx-dialog-body">
          <div>{spec.fields.filter((f) => !f.side).map(renderField)}</div>
          {side.length > 0 && <aside>{side.map(renderField)}</aside>}
        </div>
        <footer className="rbx-actions">
          {spec.action && (
            <button type="button" className="rbx-action" onClick={spec.action.onClick}>
              {spec.action.label}
            </button>
          )}
          <button type="button" onClick={onClose}>
            {spec.submit ? labels.cancel : labels.close}
          </button>
          {spec.submit && (
            <button type="submit" disabled={busy}>
              {labels.save}
            </button>
          )}
        </footer>
      </form>
    </div>
  );
}
