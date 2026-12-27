import { type FormEvent, useEffect, useRef, useState } from 'react';
import type { Params } from './api';
import type { Labels } from './types';

export interface Field {
  name: string;
  label: string;
  type: 'text' | 'textarea' | 'select' | 'date' | 'number' | 'static';
  value: string;
  options?: { value: string; label: string }[];
  required?: boolean;
  disabled?: boolean;
}

export interface DialogSpec {
  title: string;
  fields: Field[];
  link?: { url: string; label: string };
  action?: { label: string; onClick: () => void };
  /** 保存不可の場合は省略する */
  submit?: (changed: Params, values: Record<string, string>) => Promise<boolean>;
}

export function Dialog({ spec, labels, onClose }: { spec: DialogSpec; labels: Labels; onClose: () => void }) {
  const initial = Object.fromEntries(spec.fields.map((f) => [f.name, f.value]));
  const [values, setValues] = useState<Record<string, string>>(initial);
  const [busy, setBusy] = useState(false);
  const form = useRef<HTMLFormElement>(null);

  useEffect(() => {
    form.current?.querySelector<HTMLElement>('input, textarea, select')?.focus();
  }, []);

  async function onSubmit(event: FormEvent) {
    event.preventDefault();
    if (!spec.submit || busy) return;
    setBusy(true);
    const changed = Object.fromEntries(Object.entries(values).filter(([k, v]) => v !== initial[k]));
    await spec.submit(changed, values);
    setBusy(false);
    onClose();
  }

  return (
    <div className="rbx-backdrop" onKeyDown={(e) => e.key === 'Escape' && !e.nativeEvent.isComposing && onClose()}>
      <form ref={form} className="rbx-dialog" role="dialog" aria-modal="true" aria-label={spec.title} onSubmit={onSubmit}>
        <h3>{spec.title}</h3>
        {spec.link && (
          <p>
            <a href={spec.link.url} target="_blank" rel="noreferrer">
              {spec.link.label}
            </a>
          </p>
        )}
        {spec.fields.map((field) => {
          const common = {
            name: field.name,
            value: values[field.name],
            required: field.required,
            disabled: field.disabled || !spec.submit,
            onChange: (e: { target: { value: string } }) => setValues((v) => ({ ...v, [field.name]: e.target.value })),
          };
          return (
            <label key={field.name} className="rbx-field">
              <span>{field.label}</span>
              {field.type === 'textarea' ? (
                <textarea rows={6} {...common} />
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
        })}
        <p className="rbx-actions">
          {spec.submit && (
            <button type="submit" disabled={busy}>
              {labels.save}
            </button>
          )}
          {spec.action && (
            <button type="button" className="rbx-action" onClick={spec.action.onClick}>
              {spec.action.label}
            </button>
          )}
          <button type="button" onClick={onClose}>
            {spec.submit ? labels.cancel : labels.close}
          </button>
        </p>
      </form>
    </div>
  );
}
