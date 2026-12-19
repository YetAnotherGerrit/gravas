import { afterEach, describe, expect, it, vi } from 'vitest'

import { setLocale } from '../i18n'
import { makeUser, meta, mockApi, mountApp, sessionResponse } from './helpers'

afterEach(() => {
  vi.unstubAllGlobals()
  setLocale('en')
  document.body.innerHTML = ''
})

describe('App', () => {
  it('renders the shell without instance status', async () => {
    const fetchMock = mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse()],
    })
    const wrapper = await mountApp('/')

    expect(wrapper.find('h1').text()).toBe('Welcome to Gravas')
    expect(wrapper.find('[data-testid=version]').exists()).toBe(false)
    expect(wrapper.get('footer a').attributes('href')).toBe('https://example.org/src')
    expect(fetchMock).toHaveBeenCalledWith('/api/v1/meta', expect.anything())
  })

  it('shows the instance status in the admin section', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user: makeUser({ instance_admin: true }) })],
    })
    const wrapper = await mountApp('/admin/status')
    expect(wrapper.get('[data-testid=version]').text()).toBe('1.2.3')
    expect(wrapper.get('[data-testid=database]').text()).toBe('OK')
  })

  it('shows a degraded database from a 503 response', async () => {
    mockApi({
      'GET /meta': [503, { ...meta, database: 'unavailable' }],
      'GET /session': [200, sessionResponse({ user: makeUser({ instance_admin: true }) })],
    })
    const wrapper = await mountApp('/admin/status')
    expect(wrapper.get('[data-testid=database]').text()).toBe('Unavailable')
  })

  it('switches the language and updates <html lang>', async () => {
    mockApi({ 'GET /meta': [200, meta], 'GET /session': [200, sessionResponse()] })
    const wrapper = await mountApp('/')

    await wrapper.get('[data-testid=language-select]').setValue('de')

    expect(wrapper.find('h1').text()).toBe('Willkommen bei Gravas')
    expect(document.documentElement.lang).toBe('de')
  })

  it('has a skip link to the main content', async () => {
    mockApi({ 'GET /meta': [200, meta], 'GET /session': [200, sessionResponse()] })
    const wrapper = await mountApp('/')
    expect(wrapper.get('a.skip-link').attributes('href')).toBe('#main')
  })

  it('offers login to visitors and the account + admin links to admins', async () => {
    mockApi({ 'GET /meta': [200, meta], 'GET /session': [200, sessionResponse()] })
    let wrapper = await mountApp('/')
    expect(wrapper.get('[data-testid=user-area]').text()).toContain('Log in')
    expect(wrapper.find('header a[href="/admin"]').exists()).toBe(false)
    wrapper.unmount()

    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user: makeUser({ instance_admin: true }) })],
    })
    wrapper = await mountApp('/')
    expect(wrapper.get('[data-testid=user-area]').text()).toContain('Octo Cat')
    expect(wrapper.get('[data-testid=mode-manage]').attributes('href')).toBe('/admin')
    expect(wrapper.get('[data-testid=mode-participate]').attributes('aria-current')).toBe('page')
  })

  it('logs out', async () => {
    let loggedIn = true
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': () => [200, sessionResponse({ user: loggedIn ? makeUser() : null })],
      'DELETE /session': () => {
        loggedIn = false
        return [204, null]
      },
    })
    const wrapper = await mountApp('/account')
    await wrapper.get('[data-testid=user-area] button').trigger('click')
    await vi.waitFor(() =>
      expect(wrapper.get('[data-testid=user-area]').text()).toContain('Log in'),
    )
  })
})
