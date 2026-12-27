export class ApiError extends Error {}

export type Params = Record<string, string | number | null | undefined>;

function csrfToken(): string {
  return document.querySelector<HTMLMetaElement>('meta[name="csrf-token"]')?.content ?? '';
}

async function handle<T>(response: Response): Promise<T> {
  const type = response.headers.get('content-type') ?? '';
  const body = type.includes('json') ? await response.json() : null;
  if (!response.ok || body === null) {
    const message = body?.errors?.join(' / ');
    throw new ApiError(message || `HTTP ${response.status}`);
  }
  return body as T;
}

export async function getJson<T>(url: string): Promise<T> {
  const response = await fetch(url, {
    credentials: 'same-origin',
    headers: { Accept: 'application/json', 'X-Requested-With': 'XMLHttpRequest' },
  });
  return handle<T>(response);
}

/** undefined の項目は送らない。null は空文字 (値のクリア) として送る。 */
export function encodeParams(params: Params): URLSearchParams {
  const body = new URLSearchParams();
  for (const [key, value] of Object.entries(params)) {
    if (value !== undefined) body.append(key, value === null ? '' : String(value));
  }
  return body;
}

export async function send<T>(method: 'POST' | 'PUT', url: string, params: Params = {}): Promise<T> {
  const response = await fetch(url, {
    method,
    credentials: 'same-origin',
    headers: {
      Accept: 'application/json',
      'X-CSRF-Token': csrfToken(),
      'X-Requested-With': 'XMLHttpRequest',
    },
    body: encodeParams(params),
  });
  return handle<T>(response);
}
