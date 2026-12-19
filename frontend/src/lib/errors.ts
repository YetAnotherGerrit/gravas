import { ApiError } from '@/api/client'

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

/** Message for a failed project API call: a known code, the server's text, or generic. */
export function projectError(
  e: unknown,
  t: (key: string) => string,
  te: (key: string) => boolean,
): string {
  if (e instanceof ApiError && e.code && te(`projects.errors.${e.code}`))
    return t(`projects.errors.${e.code}`)
  if (e instanceof ApiError && e.serverMessage) return e.serverMessage
  return t('common.error')
}
