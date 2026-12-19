import { flushPromises } from '@vue/test-utils'
import { afterEach, describe, expect, it, vi } from 'vitest'

import { emptyFilter } from '../api/types'
import { github, makeUser, meta, mockApi, mountApp, sessionResponse } from './helpers'

afterEach(() => {
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
  document.body.innerHTML = ''
})

const board = {
  id: 4,
  name: 'Bugs',
  algorithm: 'elo',
  algo_params: { k: 32 },
  visibility: 'public',
  coverage_k: 3,
  decay_half_life_days: null,
  filter: emptyFilter(),
  issues_count: 2,
  can_vote: false,
  can_view_ranking: true,
  ranking_public: true,
}

function issue(id: number) {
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
  }
}

const ranking = {
  project: { slug: 'core', name: 'Core' },
  board,
  snapshot: {
    computed_at: '2026-12-19T10:00:00Z',
    algorithm: 'elo',
    votes_count: 7,
    confidence: 0.42,
  },
  pending: true,
  ranking: [
    {
      rank: 1,
      score: 1532.4,
      uncertainty: 120.2,
      matches: 4,
      issue: {
        ...issue(2),
        issue_type: 'Bug',
        issue_type_color: '#d1242f',
        labels: [{ name: 'ui', color: '#a2eeef' }],
      },
    },
    { rank: 2, score: 1500, uncertainty: 350, matches: 0, issue: issue(1) },
    { rank: null, score: null, uncertainty: null, matches: 0, issue: issue(3) },
  ],
  page: 1,
  per_page: 50,
  total: 3,
}

describe('board page', () => {
  it('shows a public ranking without login, issues added since at the end', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse()],
      'GET /projects/core/boards/4/ranking?page=1': [200, ranking],
    })
    // The ranking's former address still works.
    const wrapper = await mountApp('/projects/core/boards/4/ranking')
    expect(wrapper.router.currentRoute.value.fullPath).toBe('/projects/core/boards/4')
    const rows = wrapper.findAll('[data-testid=ranking-table] tbody tr')
    expect(rows).toHaveLength(3)
    expect(rows[0]!.text()).toContain('Issue 2')
    expect(rows[0]!.text()).toContain('1532')
    expect(rows[0]!.get('.issue-type').text()).toBe('Type: Bug')
    expect(rows[0]!.get('.issue-type').attributes('style')).toContain('background-color')
    expect(rows[1]!.find('.issue-type').exists()).toBe(false)
    expect(rows[1]!.text()).toContain('new')
    expect(rows[2]!.text()).toContain('not ranked yet')
    expect(rows[2]!.get('.rank').text()).toBe('–')
    expect(wrapper.get('[data-testid=ranking-meta]').text()).toContain('7 votes · confidence 42%')
    expect(wrapper.get('[data-testid=ranking-meta]').text()).toContain('being counted')
  })

  it('explains when the ranking needs login; the header login comes back here', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ forges: [github] })],
      'GET /projects/core/boards/4/ranking?page=1': [401, { error: { code: 'unauthenticated' } }],
    })
    const wrapper = await mountApp('/projects/core/boards/4')
    await vi.waitFor(() =>
      expect(wrapper.text()).toContain('This ranking is only visible after login.'),
    )
    expect(wrapper.router.currentRoute.value.name).toBe('board')
    expect(wrapper.get('[data-testid=user-area] a').attributes('href')).toBe(
      '/login?return_to=/projects/core/boards/4',
    )
  })

  it('shows voters the plain issue list where the ranking is for admins only', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user: makeUser(), forges: [github] })],
      'GET /projects/core': [200, { project: { slug: 'core', name: 'Core', can_admin: false } }],
      'GET /projects/core/boards/4/ranking?page=1': [404, { error: { code: 'not_found' } }],
      'GET /projects/core/boards/4': [
        200,
        { board: { ...ranking.board, can_view_ranking: false, issues_count: 1 } },
      ],
      'GET /projects/core/boards/4/issues?page=1': [
        200,
        { issues: [issue(1)], page: 1, per_page: 50, total: 1 },
      ],
    })
    const wrapper = await mountApp('/projects/core/boards/4')
    await flushPromises()
    expect(wrapper.find('[data-testid=ranking-table]').exists()).toBe(false)
    expect(wrapper.get('[data-testid=ranking-private]').text()).toContain('Only the project')
    expect(wrapper.get('[data-testid=board-issues]').text()).toContain('Issue 1')
    expect(wrapper.get('.board-tabs').text()).toContain('Issues')
  })
})

describe('board settings: ranking', () => {
  it('saves algorithm, its parameters, decay and visibility', async () => {
    let patched: { board: Record<string, unknown> } | undefined
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user: makeUser(), forges: [github] })],
      'GET /projects/core/facets': [
        200,
        { labels: [], milestones: [], issue_types: [], assignees: [], repositories: [] },
      ],
      'GET /projects/core': [
        200,
        { project: { slug: 'core', name: 'Core', revote_after_days: null, can_admin: true } },
      ],
      'GET /projects/core/boards/4': [200, { board }],
      'GET /projects/core/boards/4/issues?excluded=1': [200, { issues: [] }],
      'POST /projects/core/boards/preview': [200, { count: 2, sample: [] }],
      'PATCH /projects/core/boards/4': (init) => {
        patched = JSON.parse(String(init?.body))
        return [200, { board }]
      },
    })
    const wrapper = await mountApp('/projects/core/boards/4/settings')
    await wrapper.get('#board-algorithm').setValue('glicko2')
    const tau = wrapper.findAll('label').find((l) => l.text().startsWith('Volatility'))!
    await wrapper.get(`#${tau.attributes('for')}`).setValue('0.8')
    const decay = wrapper.findAll('label').find((l) => l.text().startsWith('Vote half-life'))!
    await wrapper.get(`#${decay.attributes('for')}`).setValue('60')
    expect(wrapper.get('[data-testid=decay-hint]').text()).toContain('never asked to renew')
    await wrapper.get('#board-visibility').setValue('admins')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(patched?.board).toMatchObject({
      algorithm: 'glicko2',
      algo_params: { tau: 0.8, period_days: '' },
      decay_half_life_days: 60,
      visibility: 'admins',
    })
  })

  it('previews ranking changes and restores an earlier version', async () => {
    let previewed: { board: Record<string, unknown> } | undefined
    let reverted = false
    const versions = [
      {
        number: 2,
        config: {},
        changed_keys: ['algorithm'],
        reverted_from: null,
        created_at: '2026-12-01T10:00:00Z',
        created_by: 'Ada',
      },
      {
        number: 1,
        config: {},
        changed_keys: [],
        reverted_from: null,
        created_at: '2026-11-01T10:00:00Z',
        created_by: 'Ada',
      },
    ]
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user: makeUser(), forges: [github] })],
      'GET /projects/core/facets': [
        200,
        { labels: [], milestones: [], issue_types: [], assignees: [], repositories: [] },
      ],
      'GET /projects/core': [
        200,
        { project: { slug: 'core', name: 'Core', revote_after_days: null, can_admin: true } },
      ],
      'GET /projects/core/boards/4': [200, { board }],
      'GET /projects/core/boards/4/issues?excluded=1': [200, { issues: [] }],
      'GET /projects/core/boards/4/versions': [200, { versions }],
      'POST /projects/core/boards/4/versions/1/revert': () => {
        reverted = true
        return [200, { board }]
      },
      'POST /projects/core/boards/preview': [200, { count: 2, sample: [] }],
      'POST /projects/core/boards/4/ranking_preview': (init) => {
        previewed = JSON.parse(String(init?.body))
        return [
          200,
          {
            current_count: 2,
            proposed_count: 2,
            moved_count: 2,
            added_count: 0,
            removed_count: 0,
            top10_kept: 2,
            changes: [
              { issue_id: 1, from: 2, to: 1, delta: 1, issue: issue(1) },
              { issue_id: 2, from: 1, to: 2, delta: -1, issue: issue(2) },
            ],
          },
        ]
      },
    })
    vi.stubGlobal('confirm', () => true)
    const wrapper = await mountApp('/projects/core/boards/4/settings')
    await wrapper.get('#board-algorithm').setValue('bradley_terry')
    const panel = wrapper.get('[aria-labelledby=ranking-preview-heading]')
    await panel.get('button').trigger('click')
    await flushPromises()
    expect(previewed?.board.algorithm).toBe('bradley_terry')
    expect(panel.get('[data-testid=ranking-preview]').text()).toContain('2 issues move')
    expect(panel.text()).toContain('▲1')

    const history = wrapper.get('[data-testid=history]')
    expect(history.text()).toContain('algorithm')
    expect(history.text()).toContain('Board created')
    await history.get('button').trigger('click')
    await flushPromises()
    expect(reverted).toBe(true)
  })

  it('configures write-back with suggested label names and a field', async () => {
    let patched: { board: Record<string, unknown> } | undefined
    let wrote = false
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user: makeUser(), forges: [github] })],
      'GET /projects/core/facets': [
        200,
        { labels: [], milestones: [], issue_types: [], assignees: [], repositories: [] },
      ],
      'GET /projects/core': [
        200,
        { project: { slug: 'core', name: 'Core', revote_after_days: null, can_admin: true } },
      ],
      'GET /projects/core/boards/4': [
        200,
        {
          board: {
            ...board,
            writeback: {
              enabled: false,
              cadence: 'daily',
              labels: [],
              rank_field: null,
              rating_field: null,
            },
            writeback_ran_at: null,
            writeback_error: 'acme/app: no number field “Old”',
          },
        },
      ],
      'GET /projects/core/boards/4/issues?excluded=1': [200, { issues: [] }],
      'GET /projects/core/boards/4/versions': [200, { versions: [] }],
      'GET /projects/core/boards/4/writeback_options': [
        200,
        {
          repositories: [
            {
              full_path: 'acme/app',
              forge: 'github.com',
              labels: true,
              fields: true,
              reason: null,
              error: null,
            },
            {
              full_path: 'g/p',
              forge: 'gitlab.example.org',
              labels: false,
              fields: false,
              reason: 'api_scope_required',
              error: null,
            },
          ],
          number_fields: [{ name: 'Gravas', repositories: ['acme/app'] }],
        },
      ],
      'POST /projects/core/boards/preview': [200, { count: 2, sample: [] }],
      'POST /projects/core/boards/4/writeback': () => {
        wrote = true
        return [202, null]
      },
      'PATCH /projects/core/boards/4': (init) => {
        patched = JSON.parse(String(init?.body))
        return [200, { board }]
      },
    })
    const wrapper = await mountApp('/projects/core/boards/4/settings')
    const card = wrapper.get('[aria-labelledby=writeback-heading]')
    expect(card.text()).toContain('no number field “Old”')
    expect(card.text()).toContain('g/p: grant GitLab write access')

    await card.get('input[type=checkbox]').setValue(true)
    await card
      .findAll('button')
      .find((b) => b.text() === 'Add bucket')!
      .trigger('click')
    await card
      .findAll('button')
      .find((b) => b.text() === 'Add bucket')!
      .trigger('click')
    const tops = card.findAll('[data-testid=buckets] input[type=number]')
    await tops[1]!.setValue('30')
    expect(
      card
        .findAll('[data-testid=buckets] input[type=text]')
        .map((i) => (i.element as HTMLInputElement).value),
    ).toEqual(['Bugs: top 10', 'Bugs: top 30'])
    await card.get('#writeback-rating_field').setValue('Gravas')

    await card
      .findAll('button')
      .find((b) => b.text() === 'Write now')!
      .trigger('click')
    await flushPromises()
    expect(wrote).toBe(true)

    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(patched?.board.writeback).toEqual({
      enabled: true,
      cadence: 'daily',
      labels: [
        { top: 10, name: 'Bugs: top 10' },
        { top: '30', name: 'Bugs: top 30' },
      ],
      rank_field: null,
      rating_field: 'Gravas',
    })
  })
})
