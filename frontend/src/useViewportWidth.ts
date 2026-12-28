import { useCallback } from 'react';

// 盤面が画面より広くても、要素は左右同じ余白で画面幅に収めて横スクロールに追従させる。
// 余白もスクロールバーの幅も Redmine のテーマや OS で違うので、実測する。
export function useViewportWidth() {
  return useCallback((el: HTMLElement | null) => {
    const parent = el?.parentElement;
    if (!el || !parent || !window.ResizeObserver) return;
    const fit = () => {
      const margin = parent.getBoundingClientRect().left + window.scrollX;
      el.style.left = `${margin}px`;
      el.style.maxWidth = `${document.documentElement.clientWidth - 2 * margin}px`;
    };
    const observer = new ResizeObserver(fit);
    observer.observe(document.documentElement);
    fit();
    return () => observer.disconnect();
  }, []);
}
