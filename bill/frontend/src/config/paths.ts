/** Vite base path, e.g. "/bill/" in production under sejal.intvice.com/bill */
export const APP_BASE = (import.meta.env.BASE_URL || "/").replace(/\/?$/, "/");

/** Join app base with a route that starts with "/" (router-style). */
export function appPath(path: string): string {
  const normalized = path.startsWith("/") ? path.slice(1) : path;
  return `${APP_BASE}${normalized}`;
}

/** Absolute URL for opening a new tab within this SPA. */
export function appAbsoluteUrl(path: string): string {
  const rel = appPath(path);
  return `${window.location.origin}${rel.startsWith("/") ? rel : `/${rel}`}`;
}
