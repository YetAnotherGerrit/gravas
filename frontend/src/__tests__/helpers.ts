import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { vi } from 'vitest'

import App from '../App.vue'
import { createAppRouter } from '../router'
import { i18n } from '../i18n'
import type { SessionResponse, User } from '../api/types'

export type Handler = (init: RequestInit | undefined) => [number, unknown]
export type Routes = Record<string, [number, unknown] | Handler>

/** Stubs fetch; routes are keyed "METHOD /path" (path without /api/v1, query included). */
export function mockApi(routes: Routes) {
  const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
    const url = typeof input === 'string' ? input : input instanceof URL ? input.href : input.url
    const key = `${(init?.method ?? 'GET').toUpperCase()} ${url.replace(/^\/api\/v1/, '')}`
    const route = routes[key]
    if (!route)
      return new Response(JSON.stringify({ error: { code: 'not_found' } }), { status: 404 })
    const [status, body] = typeof route === 'function' ? route(init) : route
    return new Response(status === 204 ? null : JSON.stringify(body), {
      status,
      headers: { 'Content-Type': 'application/json' },
    })
  })
  vi.stubGlobal('fetch', fetchMock)
  return fetchMock
}

export const meta = {
  name: 'Gravas',
  version: '1.2.3',
  locale: 'en',
  available_locales: ['en', 'de'],
  database: 'ok',
  source_url: 'https://example.org/src',
}

export const github = {
  id: 1,
  kind: 'github',
  name: 'GitHub',
  base_url: 'https://github.com',
  host: 'github.com',
} as const
export const gitlab = {
  id: 2,
  kind: 'gitlab',
  name: 'GitLab',
  base_url: 'https://gitlab.example.org',
  host: 'gitlab.example.org',
} as const

export function makeUser(overrides: Partial<User> = {}): User {
  return {
    id: 10,
    name: 'Octo Cat',
    avatar_url: null,
    instance_admin: false,
    last_login_at: null,
    created_at: '2026-01-01T00:00:00Z',
    identities: [
      {
        id: 100,
        forge_instance_id: 1,
        forge: 'github.com',
        kind: 'github',
        login: 'octocat',
        name: 'Octo Cat',
        avatar_url: null,
        account_created_at: '2011-01-25T18:44:36Z',
      },
    ],
    ...overrides,
  }
}

export function sessionResponse(overrides: Partial<SessionResponse> = {}): SessionResponse {
  return {
    user: null,
    csrf_token: 'csrf-123',
    forges: [github],
    setup: { required: false, forge_configured: true, admin_exists: true, authorized: false },
    ...overrides,
  }
}

/** Mounts the whole app at `path` with a fresh store and router. */
export async function mountApp(path = '/') {
  const pinia = createPinia()
  setActivePinia(pinia)
  const router = createAppRouter()
  await router.push(path)
  await router.isReady()
  const wrapper = mount(App, {
    global: { plugins: [pinia, router, i18n] },
    attachTo: document.body,
  })
  await flushPromises()
  return Object.assign(wrapper, { router })
}
