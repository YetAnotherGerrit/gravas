import { afterEach, describe, expect, it, vi } from 'vitest'

import { github, makeUser, meta, mockApi, mountApp, sessionResponse } from './helpers'

afterEach(() => {
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
  document.body.innerHTML = ''
})

function project(slug: string, name: string, overrides: Record<string, unknown> = {}) {
  return { slug, name, description: null, boards_count: 2, can_admin: false, ...overrides }
}

describe('home page when logged out', () => {
  it('shows the intro without any project or board links', async () => {
    const fetchMock = mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ forges: [github] })],
    })
    const wrapper = await mountApp('/')
    expect(wrapper.find('h1').text()).toBe('Welcome to Gravas')
    expect(wrapper.findAll('a').some((a) => a.attributes('href')?.startsWith('/projects'))).toBe(
      false,
    )
    expect(fetchMock.mock.calls.some(([url]) => String(url).includes('/boards'))).toBe(false)
  })
})

describe('home page when logged in', () => {
  it('lists the projects the user takes part in', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user: makeUser(), forges: [github] })],
      'GET /projects?mine=1': [
        200,
        {
          projects: [
            project('core', 'Core'),
            project('web', 'Website', { boards_count: 1, can_admin: true }),
          ],
        },
      ],
    })
    const wrapper = await mountApp('/')

    expect(wrapper.find('h1').text()).toBe('Your projects')
    const links = wrapper.findAll('[data-testid=home-projects] a')
    expect(links.map((a) => a.attributes('href'))).toEqual(['/projects/core', '/projects/web'])
    expect(links[0]!.text()).toContain('2 boards')
    expect(links[1]!.text()).toContain('1 board · you manage it')
    // Instance status is for visitors and admins only.
    expect(wrapper.find('[data-testid=version]').exists()).toBe(false)
  })

  it('explains how to find a project when the user takes part in none', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user: makeUser(), forges: [github] })],
      'GET /projects?mine=1': [200, { projects: [] }],
    })
    const wrapper = await mountApp('/')
    expect(wrapper.text()).toContain('Nothing here yet.')
    expect(wrapper.find('a[href="/admin/projects"]').exists()).toBe(false)
  })

  it('offers instance admins to create a project; the header has no project switcher', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [
        200,
        sessionResponse({ user: makeUser({ instance_admin: true }), forges: [github] }),
      ],
      'GET /projects?mine=1': [200, { projects: [] }],
    })
    const wrapper = await mountApp('/')
    expect(wrapper.find('a[href="/admin/projects"].btn').exists()).toBe(true)
    expect(wrapper.find('[data-testid=project-switcher]').exists()).toBe(false)
  })
})
