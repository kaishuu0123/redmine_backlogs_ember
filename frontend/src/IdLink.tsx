import { useEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';

/** チケット番号。マウスを乗せると詳細を表示する。 */
export function IdLink({ id, url, tooltipUrl }: { id: number; url: string; tooltipUrl: string }) {
  const [tip, setTip] = useState<{ x: number; y: number; html: string } | null>(null);
  const timer = useRef(0);
  const request = useRef(0);

  const hide = () => {
    window.clearTimeout(timer.current);
    request.current++;
    setTip(null);
  };
  // 吹き出しの上にマウスを移せるように、少し待ってから消す
  const leave = () => {
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(hide, 250);
  };
  useEffect(() => () => window.clearTimeout(timer.current), []);

  function show(x: number, y: number) {
    window.clearTimeout(timer.current);
    if (tip) return;
    timer.current = window.setTimeout(async () => {
      const current = ++request.current;
      try {
        const response = await fetch(tooltipUrl, { credentials: 'same-origin', headers: { 'X-Requested-With': 'XMLHttpRequest' } });
        if (!response.ok) return;
        // サーバー (Redmine の整形処理) が生成した HTML
        const html = await response.text();
        if (current === request.current) setTip({ x, y, html });
      } catch {
        /* 詳細が取れなくても操作は続けられる */
      }
    }, 300);
  }

  // 画面の下側では上に開く
  const above = tip !== null && tip.y > window.innerHeight / 2;
  return (
    <>
      <a
        href={url}
        target="_blank"
        rel="noreferrer"
        title=""
        className="rbx-id"
        onMouseEnter={(e) => show(e.clientX, e.clientY)}
        onMouseLeave={leave}
        onPointerDown={hide}
      >
        #{id}
      </a>
      {tip &&
        createPortal(
          <div
            className="rbx rbx-tooltip"
            role="tooltip"
            style={{
              left: Math.max(8, Math.min(tip.x + 10, window.innerWidth - 470)),
              ...(above ? { bottom: window.innerHeight - tip.y + 10 } : { top: tip.y + 10 }),
              // 開く側の余白に収まる高さにする (上限は CSS の 70vh)
              maxHeight: `min(70vh, ${(above ? tip.y : window.innerHeight - tip.y) - 18}px)`,
            }}
            onMouseEnter={() => window.clearTimeout(timer.current)}
            onMouseLeave={leave}
            onClick={(e) => e.stopPropagation()}
            onPointerDown={(e) => e.stopPropagation()}
            dangerouslySetInnerHTML={{ __html: tip.html }}
          />,
          document.body,
        )}
    </>
  );
}
