import { currentLocale } from '@/i18n'

export class ApiError extends Error {
  constructor(
    readonly status: number,
    readonly body: unknown,
  ) {
    super(`API request failed with status ${status}`)
  }
}

/** Same-origin JSON request against /api/v1. Sends the session cookie and the UI locale. */
export async function apiFetch<T>(path: string, init: RequestInit = {}): Promise<T> {
  const headers = new Headers(init.headers)
  headers.set('Accept', 'application/json')
  headers.set('Accept-Language', currentLocale())
  if (init.body && !headers.has('Content-Type')) headers.set('Content-Type', 'application/json')

  const response = await fetch(`/api/v1${path}`, { ...init, headers, credentials: 'same-origin' })
  const body: unknown = response.headers.get('Content-Type')?.includes('json')
    ? await response.json()
    : await response.text()
  if (!response.ok) throw new ApiError(response.status, body)
  return body as T
}
