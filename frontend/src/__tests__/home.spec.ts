import { afterEach, describe, expect, it, vi } from 'vitest'

import { github, makeUser, meta, mockApi, mountApp, sessionResponse } from './helpers'

afterEach(() => {
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
  document.body.innerHTML = ''
})

const progress = {
  issues: 4,
  k: 3,
  covered: 6,
  target: 12,
  complete_issues: 1,
  votes: 3,
  percent: 50,
}

function board(id: number, name: string, status: string, project = { slug: 'core', name: 'Core' }) {
  return {
    id,
    name,
    issues_count: 4,
    can_vote: true,
    status,
    progress,
    project,
  }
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
  it('lists boards by project with progress and the right action', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user: makeUser(), forges: [github] })],
      'GET /boards': [
        200,
        {
          boards: [
            board(1, 'Bugs', 'in_progress'),
            board(2, 'Ideas', 'not_started', { slug: 'web', name: 'Website' }),
            board(3, 'Docs', 'done'),
          ],
        },
      ],
    })
    const wrapper = await mountApp('/')

    expect(wrapper.findAll('h2').map((h) => h.text())).toEqual(['Core', 'Website'])
    const bugs = wrapper.get('[data-testid=home-board-1]')
    expect(bugs.text()).toContain('50% done')
    expect(bugs.get('a.btn-primary').attributes('href')).toBe('/projects/core/boards/1/vote')
    expect(bugs.get('a.btn-primary').text()).toContain('Continue voting')
    expect(wrapper.get('[data-testid=home-board-2] a.btn-primary').text()).toContain('Vote')
    const docs = wrapper.get('[data-testid=home-board-3]')
    expect(docs.find('a.btn-primary').exists()).toBe(false)
    expect(docs.text()).toContain('Done')
    // Instance status is for visitors and admins only.
    expect(wrapper.find('[data-testid=version]').exists()).toBe(false)
  })

  it('explains how to find a project when the user takes part in none', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user: makeUser(), forges: [github] })],
      'GET /boards': [200, { boards: [] }],
    })
    const wrapper = await mountApp('/')
    expect(wrapper.text()).toContain('You are not taking part in any project yet.')
    expect(wrapper.find('a[href="/admin/projects"]').exists()).toBe(false)
  })

  it('offers instance admins to create a project, and the header has no project list', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [
        200,
        sessionResponse({ user: makeUser({ instance_admin: true }), forges: [github] }),
      ],
      'GET /boards': [200, { boards: [] }],
    })
    const wrapper = await mountApp('/')
    expect(wrapper.find('a[href="/admin/projects"].btn').exists()).toBe(true)
    expect(wrapper.find('header a[href="/projects"]').exists()).toBe(false)
  })
})
