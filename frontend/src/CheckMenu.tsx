import { type ReactNode, useEffect, useRef } from 'react';
import { Icon } from './Icon';

export interface CheckGroup {
  label?: string;
  items: { key: string; label: string; checked: boolean }[];
}

/** チェックボックスで表示対象を選ぶメニュー */
export function CheckMenu(props: { label: string; groups: CheckGroup[]; onToggle: (key: string) => void; children?: ReactNode }) {
  const ref = useRef<HTMLDetailsElement>(null);
  useEffect(() => {
    const close = (e: Event) => {
      if (ref.current?.open && !ref.current.contains(e.target as Node)) ref.current.open = false;
    };
    document.addEventListener('pointerdown', close);
    return () => document.removeEventListener('pointerdown', close);
  }, []);

  return (
    <details ref={ref} className="rbx-check-menu">
      <summary>
        {props.label} <Icon name="chevronDown" size={14} />
      </summary>
      <div>
        {props.children}
        {props.groups.map((group, i) => (
          <fieldset key={group.label ?? i}>
            {group.label && <legend>{group.label}</legend>}
            {group.items.map((item) => (
              <label key={item.key}>
                <input type="checkbox" checked={item.checked} onChange={() => props.onToggle(item.key)} />
                {item.label}
              </label>
            ))}
          </fieldset>
        ))}
      </div>
    </details>
  );
}
