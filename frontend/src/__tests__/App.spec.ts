import { afterEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import { createPinia } from 'pinia'

import App from '../App.vue'
import router from '../router'
import { i18n, setLocale } from '../i18n'

function mockFetch(status: number, body: unknown) {
  const fetchMock = vi.fn<typeof fetch>(
    async () =>
      new Response(JSON.stringify(body), {
        status,
        headers: { 'Content-Type': 'application/json' },
      }),
  )
  vi.stubGlobal('fetch', fetchMock)
  return fetchMock
}

async function mountApp() {
  await router.push('/')
  await router.isReady()
  const wrapper = mount(App, { global: { plugins: [createPinia(), router, i18n] } })
  await flushPromises()
  return wrapper
}

const meta = {
  name: 'Gravas',
  version: '1.2.3',
  locale: 'en',
  available_locales: ['en', 'de'],
  database: 'ok',
  source_url: 'https://example.org/src',
}

afterEach(() => {
  vi.unstubAllGlobals()
  setLocale('en')
})

describe('App', () => {
  it('renders the shell and instance status', async () => {
    const fetchMock = mockFetch(200, meta)
    const wrapper = await mountApp()

    expect(wrapper.find('h1').text()).toBe('Welcome to Gravas')
    expect(wrapper.get('[data-testid=version]').text()).toBe('1.2.3')
    expect(wrapper.get('[data-testid=database]').text()).toBe('OK')
    expect(wrapper.get('footer a').attributes('href')).toBe('https://example.org/src')
    expect(fetchMock).toHaveBeenCalledWith('/api/v1/meta', expect.anything())
  })

  it('shows a degraded database from a 503 response', async () => {
    mockFetch(503, { ...meta, database: 'unavailable' })
    const wrapper = await mountApp()
    expect(wrapper.get('[data-testid=database]').text()).toBe('Unavailable')
  })

  it('switches the language and updates <html lang>', async () => {
    mockFetch(200, meta)
    const wrapper = await mountApp()

    await wrapper.get('[data-testid=language-select]').setValue('de')

    expect(wrapper.find('h1').text()).toBe('Willkommen bei Gravas')
    expect(document.documentElement.lang).toBe('de')
  })

  it('has a skip link to the main content', async () => {
    mockFetch(200, meta)
    const wrapper = await mountApp()
    expect(wrapper.get('a.skip-link').attributes('href')).toBe('#main')
  })
})
