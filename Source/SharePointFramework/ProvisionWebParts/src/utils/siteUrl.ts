/**
 * Site addresses come from several places (the page context, list items), so the
 * same site can differ in casing and trailing slash.
 */
export const normalizeSiteUrl = (url: string): string =>
  (url || '').trim().replace(/\/+$/, '').toLowerCase()
