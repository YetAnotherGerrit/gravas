/** Translation key for an error code from a ?error= redirect, with a fallback. */
export function errorKey(
  scope: 'login' | 'setup',
  code: unknown,
  te: (key: string) => boolean,
): string | null {
  if (typeof code !== 'string' || code === '') return null
  const key = `${scope}.errors.${code}`
  return te(key) ? key : `${scope}.errors.generic`
}
