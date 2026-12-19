import { flushPromises } from '@vue/test-utils'
import { afterEach, describe, expect, it, vi } from 'vitest'

import type { Issue, MatchupResponse } from '../api/types'
import { github, makeUser, meta, mockApi, mountApp, sessionResponse } from './helpers'

afterEach(() => {
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
  document.body.innerHTML = ''
})

const session = sessionResponse({ user: makeUser(), forges: [github] })
const board = {
  id: 4,
  name: 'Bugs',
  prompt: 'Which should we fix first?',
  can_vote: true,
  revote_after_days: null,
}

function issue(id: number): Issue {
  return {
    id,
    number: id,
    title: `Issue ${id}`,
    state: 'open',
    html_url: `https://github.com/acme/app/issues/${id}`,
    repository: 'acme/app',
    labels: [],
    issue_type: null,
    milestone: null,
    assignees: [],
    author: null,
    reactions: 0,
    forge_updated_at: null,
    body_html: `<p>Body ${id}</p>`,
  }
}

const progress = {
  issues: 3,
  k: 1,
  covered: 0,
  target: 3,
  complete_issues: 0,
  votes: 0,
  percent: 0,
  confidence: null,
}

function matchup(token: string, left: number, right: number): MatchupResponse {
  return {
    matchup: { token, left: issue(left), right: issue(right) },
    progress,
    next_eligible_at: null,
  }
}

const base = '/projects/core/boards/4'

describe('vote screen', () => {
  it('votes by click and keyboard, then shows the done state', async () => {
    const posts: unknown[] = []
    const answers: MatchupResponse[] = [
      matchup('t2', 2, 3),
      {
        matchup: null,
        progress: { ...progress, covered: 3, percent: 100, votes: 2 },
        next_eligible_at: null,
      },
    ]
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, session],
      [`GET ${base}`]: [200, { board }],
      [`GET ${base}/matchup`]: [200, matchup('t1', 1, 2)],
      [`POST ${base}/matchup/vote`]: (init) => {
        posts.push(JSON.parse(String(init?.body)))
        return [201, answers.shift()]
      },
    })
    const wrapper = await mountApp(`${base}/vote`)
    expect(wrapper.text()).toContain('Which should we fix first?')
    expect(wrapper.get('[data-testid=left]').text()).toContain('Issue 1')
    expect(wrapper.get('[data-testid=left]').html()).toContain('<p>Body 1</p>')

    await wrapper.get('[data-testid=right] button.choose').trigger('click')
    await flushPromises()
    expect(posts.at(-1)).toEqual({ token: 't1', choice: 'right' })
    expect(wrapper.get('[data-testid=left]').text()).toContain('Issue 2')

    window.dispatchEvent(new KeyboardEvent('keydown', { key: 't' }))
    await flushPromises()
    expect(posts.at(-1)).toEqual({ token: 't2', choice: 'tie' })
    expect(wrapper.find('[data-testid=vote-done]').exists()).toBe(true)
    expect(wrapper.text()).toContain('You compared 2 pairs')
  })

  it('continues with a fresh pair when a matchup expired', async () => {
    let gets = 0
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, session],
      [`GET ${base}`]: [200, { board }],
      [`GET ${base}/matchup`]: () => [200, gets++ ? matchup('t9', 5, 6) : matchup('t1', 1, 2)],
      [`POST ${base}/matchup/skip`]: [
        422,
        { error: { code: 'invalid_matchup', message: 'This matchup has expired.' } },
      ],
    })
    const wrapper = await mountApp(`${base}/vote`)
    window.dispatchEvent(new KeyboardEvent('keydown', { key: 's' }))
    await flushPromises()
    expect(wrapper.text()).toContain('This matchup has expired.')
    expect(wrapper.get('[data-testid=left]').text()).toContain('Issue 5')
  })
})
