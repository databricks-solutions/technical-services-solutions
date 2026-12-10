import { useCallback, useEffect, useRef, useState } from 'react';
import type { DataStateStatus } from './components/DataState';

export class ApiError extends Error {
  readonly status: number;
  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

export async function api<T>(path: string, body?: unknown): Promise<T> {
  const res = await fetch(path, {
    method: body === undefined ? 'GET' : 'POST',
    headers: body === undefined ? undefined : { 'Content-Type': 'application/json' },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const json = (await res.json().catch(() => null)) as { error?: string } | null;
  if (!res.ok) throw new ApiError(res.status, json?.error ?? `Request failed (${res.status})`);
  // A page that is not JSON, such as a sign-in page after the session ended.
  if (json === null) throw new ApiError(res.status, 'The app returned an unexpected response. Reload the page.');
  return json as T;
}

export function statusOf(err: unknown): DataStateStatus {
  return err instanceof ApiError && (err.status === 401 || err.status === 403) ? 'forbidden' : 'error';
}

/** Loads a resource and maps the result to the four required data states. */
/** Fired after a delete that does not change the URL, so the navigation tree refreshes. */
export const PROJECTS_CHANGED = 'gsb:projects-changed';
export const DRIFT_CHECKED = 'gsb:drift-checked';

/** Loads path as the user. A null path loads nothing, for a picker that waits on an earlier choice. */
export function useResource<T>(path: string | null) {
  const [state, setState] = useState<{ path: string | null; status: DataStateStatus; data?: T; error?: string }>({
    path,
    status: 'loading',
  });
  // Only the newest request may write, and only for the path now shown.
  const seq = useRef(0);
  const shown = useRef(path);
  useEffect(() => {
    shown.current = path;
  }, [path]);
  const fetchIt = useCallback(() => {
    if (path === null) return;
    const mine = ++seq.current;
    api<T>(path).then(
      (data) => {
        if (mine === seq.current) setState({ path, status: 'ready', data });
      },
      (err: unknown) => {
        if (mine !== seq.current) return;
        // A failed refresh keeps the data on the page: one bad poll must not blank it.
        setState((prev) =>
          prev.path === path && prev.data !== undefined
            ? prev
            : { path, status: statusOf(err), error: (err as Error).message }
        );
      }
    );
  }, [path]);
  useEffect(fetchIt, [fetchIt]);
  const current = state.path === path ? state : { path, status: 'loading' as const };
  return {
    ...current,
    reload: () => {
      setState({ path, status: 'loading' });
      fetchIt();
    },
    setData: (data: T) => {
      if (path === shown.current) setState({ path, status: 'ready', data });
    },
    /** Refetches without a loading state. Stable across renders. */
    refresh: fetchIt,
  };
}
