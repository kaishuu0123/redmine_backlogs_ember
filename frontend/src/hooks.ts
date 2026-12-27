import { useCallback, useEffect, useRef, useState } from 'react';
import { getJson } from './api';

/** 画面データの取得と再取得。paused の間は自動更新しない。 */
export function useBoard<T extends { settings: { autorefresh_wait: number } }>(url: string, paused: boolean) {
  const [data, setData] = useState<T | null>(null);
  const [error, setError] = useState<string | null>(null);
  const latest = useRef(0);

  const reload = useCallback(async () => {
    const request = ++latest.current;
    try {
      const next = await getJson<T>(url);
      // 後から出したリクエストがあれば古い応答は捨てる
      if (request === latest.current) setData(next);
    } catch (e) {
      if (request === latest.current) setError((e as Error).message);
    }
  }, [url]);

  useEffect(() => {
    void reload();
  }, [reload]);

  const wait = data?.settings.autorefresh_wait ?? 0;
  useEffect(() => {
    if (!wait || paused) return;
    // 設定値が小さすぎてもサーバーに負荷をかけないようにする
    const timer = window.setInterval(() => void reload(), Math.max(wait, 10000));
    return () => window.clearInterval(timer);
  }, [wait, paused, reload]);

  /** 変更操作を実行し、失敗したらエラーを表示して画面を取り直す */
  const mutate = useCallback(
    async (action: () => Promise<unknown>) => {
      latest.current++;
      setError(null);
      try {
        await action();
        return true;
      } catch (e) {
        setError((e as Error).message);
        return false;
      } finally {
        await reload();
      }
    },
    [reload],
  );

  return { data, setData, error, setError, reload, mutate };
}
