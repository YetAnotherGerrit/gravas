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
    prompt: `Question ${id}`,
    issues_count: 4,
    can_vote: true,
    status,
    progress,
    project,
  }
}

describe('home page when logged out', () => {
  it('lists boards with a public ranking, linking to the ranking only', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ forges: [github] })],
      'GET /boards': [
        200,
        {
          boards: [
            {
              ...board(7, 'Roadmap', 'done'),
              status: undefined,
              progress: undefined,
              can_vote: false,
              can_view_ranking: true,
            },
          ],
        },
      ],
    })
    const wrapper = await mountApp('/')
    expect(wrapper.find('h1').text()).toBe('Welcome to Gravas')
    expect(wrapper.text()).toContain('Public rankings')
    const card = wrapper.get('[data-testid=home-board-7]')
    expect(card.findAll('a').map((a) => a.attributes('href'))).toEqual([
      '/projects/core/boards/7/ranking',
      '/projects/core/boards/7/ranking',
    ])
    expect(card.text()).not.toContain('Done')
  })

  it('shows no board section when nothing is public', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ forges: [github] })],
      'GET /boards': [200, { boards: [] }],
    })
    const wrapper = await mountApp('/')
    expect(wrapper.text()).not.toContain('Public rankings')
    expect(wrapper.text()).not.toContain('There are no boards yet.')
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

  it('points to projects when there are no boards', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user: makeUser(), forges: [github] })],
      'GET /boards': [200, { boards: [] }],
    })
    const wrapper = await mountApp('/')
    expect(wrapper.text()).toContain('There are no boards yet.')
    expect(wrapper.find('a[href="/projects"].btn').exists()).toBe(true)
  })
})
