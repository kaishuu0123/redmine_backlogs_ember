import { type ReactNode, type Ref, useState } from 'react';
import { Icon } from './Icon';

/** 画面上部の操作。狭い画面では絞り込みだけを出し、残りはボタンで開く (出し分けは CSS) */
export function Toolbar({ label, ref, children }: { label: string; ref?: Ref<HTMLDivElement>; children: ReactNode }) {
  const [open, setOpen] = useState(false);
  return (
    <div className={`rbx-toolbar ${open ? 'rbx-expanded' : ''}`} ref={ref}>
      {children}
      <button type="button" className="rbx-more" aria-label={label} title={label} aria-expanded={open} onClick={() => setOpen(!open)}>
        <Icon name="dots" size={18} />
      </button>
    </div>
  );
}
