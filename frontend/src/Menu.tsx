import { type ReactNode, useEffect, useRef, useState } from 'react';
import { Icon } from './Icon';

/** 見出しの操作メニュー。クリックで開き、項目の選択・外側のクリック・Esc で閉じる */
export function Menu({ label, title, children }: { label: string; title: string; children: ReactNode }) {
  const [open, setOpen] = useState(false);
  const root = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!open) return;
    const outside = (e: Event) => !root.current?.contains(e.target as Node) && setOpen(false);
    const escape = (e: KeyboardEvent) => e.key === 'Escape' && setOpen(false);
    document.addEventListener('pointerdown', outside);
    document.addEventListener('keydown', escape);
    return () => {
      document.removeEventListener('pointerdown', outside);
      document.removeEventListener('keydown', escape);
    };
  }, [open]);

  return (
    <div ref={root} className={`rbx-menu ${open ? 'rbx-open' : ''}`}>
      <button type="button" className="rbx-icon rbx-menu-toggle" aria-label={label} title={title} aria-haspopup="true" aria-expanded={open} onClick={() => setOpen(!open)}>
        <Icon name="dots" size={18} />
      </button>
      <nav className="rbx-menu-items" onClick={() => setOpen(false)}>
        {children}
      </nav>
    </div>
  );
}
