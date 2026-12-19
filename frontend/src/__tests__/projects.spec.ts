import { flushPromises, mount } from '@vue/test-utils'
import { afterEach, describe, expect, it, vi } from 'vitest'

import FacetPicker from '../components/FacetPicker.vue'
import { i18n } from '../i18n'
import { labelTextColor } from '../lib/labels'
import { emptyFilter } from '../api/types'
import { github, makeUser, meta, mockApi, mountApp, sessionResponse } from './helpers'

afterEach(() => {
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
  document.body.innerHTML = ''
})

const admin = makeUser()
const session = sessionResponse({ user: admin, forges: [github] })
const project = {
  slug: 'core',
  name: 'Core',
  description: null,
  repositories_count: 1,
  boards_count: 0,
  can_admin: true,
  revote_after_days: null,
  voter_policy: { mode: 'logged_in', min_account_age_days: null },
  created_at: '',
  boards: [],
}
const facets = {
  labels: [
    { name: 'bug', color: '#d73a4a', count: 5 },
    { name: 'feature', color: '#a2eeef', count: 3 },
  ],
  milestones: [{ name: 'v1', count: 2 }],
  issue_types: [],
  assignees: [{ name: 'alice', count: 1 }],
  repositories: [{ id: 1, full_path: 'acme/app' }],
}

describe('labelTextColor', () => {
  it('picks dark text on light labels and white on dark ones', () => {
    expect(labelTextColor('#a2eeef')).toBe('#111111')
    expect(labelTextColor('#0b1a2e')).toBe('#ffffff')
    expect(labelTextColor(null)).toBe('inherit')
  })
})

describe('FacetPicker', () => {
  it('toggles values, including the "none" entry', async () => {
    const wrapper = mount(FacetPicker, {
      props: {
        legend: 'Milestones',
        options: facets.milestones,
        noneLabel: 'No milestone',
        modelValue: [],
      },
      global: { plugins: [i18n] },
    })
    const boxes = wrapper.findAll('input[type=checkbox]')
    await boxes[1]!.setValue(true)
    expect(wrapper.emitted('update:modelValue')!.at(-1)).toEqual([['v1']])
    await wrapper.setProps({ modelValue: ['v1'] })
    await boxes[0]!.setValue(true)
    expect(wrapper.emitted('update:modelValue')!.at(-1)).toEqual([['v1', '']])
  })

  it('keeps selected values that no longer occur', () => {
    const wrapper = mount(FacetPicker, {
      props: { legend: 'Labels', options: facets.labels, modelValue: ['gone'] },
      global: { plugins: [i18n] },
    })
    expect(wrapper.text()).toContain('gone')
  })
})

describe('board settings', () => {
  it('previews the filter live and creates the board', async () => {
    const previews: unknown[] = []
    let created: unknown
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, session],
      'GET /projects/core': [200, { project }],
      'GET /projects/core/facets': [200, facets],
      'POST /projects/core/boards/preview': (init) => {
        previews.push(JSON.parse(String(init?.body)).filter)
        return [200, { count: 5, sample: [] }]
      },
      'POST /projects/core/boards': (init) => {
        created = JSON.parse(String(init?.body))
        return [201, { board: { id: 9 } }]
      },
    })
    vi.useFakeTimers({ shouldAdvanceTime: true })
    const wrapper = await mountApp('/projects/core/boards/new')

    const bug = wrapper
      .findAll('fieldset')
      .find((f) => f.text().startsWith('With labels'))!
      .find('input[type=checkbox]')
    await bug.setValue(true)
    await vi.advanceTimersByTimeAsync(400)
    await flushPromises()

    expect(previews.at(-1)).toEqual({
      ...emptyFilter(),
      labels: { include: ['bug'], match: 'any', exclude: [] },
    })
    expect(wrapper.get('[data-testid=preview-count]').text()).toBe('5 issues match')

    await wrapper.get('input[required]').setValue('Bugs')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(created).toMatchObject({
      board: { name: 'Bugs', filter: { labels: { include: ['bug'] } } },
    })
    vi.useRealTimers()
    await vi.waitFor(() =>
      expect(wrapper.router.currentRoute.value.fullPath).toBe('/projects/core/manage/boards/9'),
    )
  })
})

describe('project landing page without login', () => {
  it('shows the project and its public boards; login is in the header and returns here', async () => {
    const fetchMock = mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ forges: [github] })],
      'GET /projects/core': [
        200,
        {
          project: {
            ...project,
            can_admin: false,
            description: 'Our backlog',
            boards: [{ id: 4, name: 'Roadmap', issues_count: 9 }],
          },
        },
      ],
    })
    const wrapper = await mountApp('/projects/core')
    expect(wrapper.get('h1').text()).toBe('Core')
    expect(wrapper.text()).toContain('Our backlog')
    expect(wrapper.get('a[href="/projects/core/boards/4"]').text()).toBe('Roadmap')
    expect(wrapper.get('[data-testid=login-hint]').find('a').exists()).toBe(false)
    expect(wrapper.get('[data-testid=user-area] a').attributes('href')).toBe(
      '/login?return_to=/projects/core',
    )
    expect(wrapper.find('[aria-labelledby=repos-heading]').exists()).toBe(false)
    expect(wrapper.find('a[href="/admin/projects"]').exists()).toBe(false)
    expect(fetchMock.mock.calls.map(([url]) => String(url))).not.toContain(
      '/api/v1/projects/core/repositories',
    )
  })
})

describe('project page when logged in', () => {
  it('looks the same for admins; managing is a separate area in the header', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, session],
      'GET /projects/core': [
        200,
        {
          project: {
            ...project,
            boards: [
              { id: 4, name: 'Roadmap', issues_count: 9, can_vote: true, can_view_ranking: true },
            ],
          },
        },
      ],
      'GET /boards': [
        200,
        {
          boards: [
            {
              id: 4,
              name: 'Roadmap',
              project: { slug: 'core', name: 'Core' },
              status: 'in_progress',
              progress: { covered: 6, target: 12, percent: 50 },
            },
          ],
        },
      ],
    })
    const wrapper = await mountApp('/projects/core')
    expect(wrapper.get('a[href="/projects/core/boards/4"]').text()).toBe('Roadmap')
    const card = wrapper.get('[data-testid=project-board-4]')
    expect(card.text()).toContain('50% done')
    expect(card.get('a.btn-primary').attributes('href')).toBe('/projects/core/boards/4/vote')
    expect(card.get('a.btn-primary').text()).toContain('Continue voting')
    expect(wrapper.find('main a[href*="/manage"]').exists()).toBe(false)
    expect(wrapper.get('[data-testid=mode-participate]').attributes('aria-current')).toBe('page')
    expect(wrapper.get('[data-testid=mode-manage]').attributes('href')).toBe(
      '/projects/core/manage',
    )
    expect(wrapper.get('[data-testid=project-root]').attributes('href')).toBe('/projects/core')
  })

  it("switches between the user's projects in the header", async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, session],
      'GET /projects/core': [200, { project }],
      'GET /projects/web': [
        200,
        { project: { ...project, slug: 'web', name: 'Website', can_admin: false } },
      ],
      'GET /projects?mine=1': [
        200,
        {
          projects: [
            { ...project, boards_count: 2 },
            { ...project, slug: 'web', name: 'Website', can_admin: false },
          ],
        },
      ],
    })
    const wrapper = await mountApp('/projects/core')
    const toggle = wrapper.get('[data-testid=project-switcher]')
    expect(toggle.attributes('aria-expanded')).toBe('false')
    await toggle.trigger('click')
    await flushPromises()
    const links = wrapper.findAll('#project-switcher-list a')
    expect(links.map((a) => a.attributes('href'))).toEqual(['/projects/core', '/projects/web'])
    expect(links[0]!.attributes('aria-current')).toBe('true')
    await wrapper.get('#project-switcher-list').trigger('keydown', { key: 'Escape' })
    expect(wrapper.find('#project-switcher-list').exists()).toBe(false)

    // Switching loads the other project's page right away.
    await toggle.trigger('click')
    await flushPromises()
    await wrapper.findAll('#project-switcher-list a')[1]!.trigger('click')
    await flushPromises()
    expect(wrapper.router.currentRoute.value.fullPath).toBe('/projects/web')
    expect(wrapper.get('h1').text()).toBe('Website')
    expect(wrapper.get('[data-testid=project-root]').text()).toBe('Website')
    expect(wrapper.find('[data-testid=mode-manage]').exists()).toBe(false)
  })

  it('keeps voters out of the Manage area', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, session],
      'GET /projects/core': [200, { project: { ...project, can_admin: false } }],
    })
    const wrapper = await mountApp('/projects/core/manage/repositories')
    expect(wrapper.find('[data-testid=manage-refused]').exists()).toBe(true)
    expect(wrapper.find('[data-testid=mode-manage]').exists()).toBe(false)
  })

  it('logging out on the settings page leads to the project page', async () => {
    let loggedIn = true
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': () => [200, loggedIn ? session : sessionResponse({ forges: [github] })],
      'DELETE /session': () => {
        loggedIn = false
        return [204, null]
      },
      'GET /projects/core': [200, { project: { ...project, can_admin: loggedIn } }],
      'GET /projects/core/repositories': [200, { repositories: [] }],
      'GET /projects/core/admins': [200, { admins: [admin] }],
      'GET /projects/core/weights': [200, { role_weights: {}, voters: [] }],
    })
    const wrapper = await mountApp('/projects/core/manage/repositories')
    expect(wrapper.find('[aria-labelledby=repos-heading]').exists()).toBe(true)
    await wrapper.get('[data-testid=user-area] button').trigger('click')
    await flushPromises()
    await vi.waitFor(() => expect(wrapper.find('[data-testid=login-hint]').exists()).toBe(true))
    expect(wrapper.find('[aria-labelledby=repos-heading]').exists()).toBe(false)
  })
})

describe('project settings page', () => {
  function projectRoutes(extra = {}) {
    return {
      'GET /meta': [200, meta] as [number, unknown],
      'GET /session': [200, session] as [number, unknown],
      'GET /projects/core': [200, { project }] as [number, unknown],
      'GET /projects/core/repositories': [200, { repositories: [] }] as [number, unknown],
      'GET /projects/core/admins': [200, { admins: [admin] }] as [number, unknown],
      'GET /forge_instances/1/repositories': [
        200,
        {
          repositories: [
            {
              forge_repo_id: '1',
              full_path: 'acme/app',
              html_url: '',
              private: false,
              admin: true,
              description: null,
            },
            {
              forge_repo_id: '2',
              full_path: 'acme/other',
              html_url: '',
              private: false,
              admin: false,
              description: null,
            },
          ],
          install_url: 'https://github.com/apps/gravas/installations/new',
          can_manage_webhooks: false,
        },
      ] as [number, unknown],
      ...extra,
    }
  }

  it('saves the voter rules and the "ask again after" interval', async () => {
    let patched: unknown
    mockApi(
      projectRoutes({
        'GET /projects/core/weights': [200, { role_weights: {}, voters: [] }] as [number, unknown],
        'PATCH /projects/core': (init: RequestInit | undefined) => {
          patched = JSON.parse(String(init?.body))
          return [200, { project: { ...project, revote_after_days: 30 } }]
        },
      }),
    )
    const wrapper = await mountApp('/projects/core/settings')
    expect(wrapper.router.currentRoute.value.fullPath).toBe('/projects/core/manage/general')
    await wrapper.router.push('/projects/core/manage/voting')
    await flushPromises()
    const section = wrapper.get('[aria-labelledby=voting-settings-heading]')
    const field = (label: string) => {
      const el = section.findAll('label').find((l) => l.text().startsWith(label))!
      return section.get(`#${el.attributes('for')}`)
    }
    await section.get('input[value=members]').setValue(true)
    await field('Minimum forge account age').setValue('90')
    await field('Ask again after').setValue('30')
    await section.get('form').trigger('submit')
    await flushPromises()
    expect(patched).toEqual({
      project: {
        revote_after_days: 30,
        voter_policy: { mode: 'members', min_account_age_days: 90 },
      },
    })
    expect(section.text()).toContain('Saved.')
  })

  it('manages the invite list when voting is by invitation', async () => {
    const invites = [{ id: 1, handle: 'github.com:ada' }]
    let posted: unknown
    mockApi(
      projectRoutes({
        'GET /projects/core': [
          200,
          {
            project: { ...project, voter_policy: { mode: 'invited', min_account_age_days: null } },
          },
        ] as [number, unknown],
        'GET /projects/core/weights': [200, { role_weights: {}, voters: [] }] as [number, unknown],
        'GET /projects/core/invites': [200, { invites }] as [number, unknown],
        'POST /projects/core/invites': (init: RequestInit | undefined) => {
          posted = JSON.parse(String(init?.body))
          return [201, { invites: [...invites, { id: 2, handle: 'github.com:grace' }] }]
        },
        'DELETE /projects/core/invites/1': () => [
          200,
          { invites: [{ id: 2, handle: 'github.com:grace' }] },
        ],
      }),
    )
    const wrapper = await mountApp('/projects/core/manage/voting')
    const list = () => wrapper.get('[data-testid=invites]')
    expect(list().text()).toContain('github.com:ada')
    const form = wrapper.get('form.add-invite')
    await form.get('input').setValue('github.com:grace')
    await form.trigger('submit')
    await flushPromises()
    expect(posted).toEqual({ handle: 'github.com:grace' })
    expect(list().text()).toContain('github.com:grace')
    await list().get('button').trigger('click')
    await flushPromises()
    expect(list().text()).not.toContain('github.com:ada')
  })

  it('adds a repository from the picker', async () => {
    let posted: unknown
    mockApi(
      projectRoutes({
        'POST /projects/core/repositories': (init: RequestInit | undefined) => {
          posted = JSON.parse(String(init?.body))
          return [201, { repository: {} }]
        },
      }),
    )
    const wrapper = await mountApp('/projects/core/manage/repositories')
    await wrapper
      .findAll('button')
      .find((b) => b.text() === 'Add repository')!
      .trigger('click')
    await flushPromises()

    const rows = wrapper.findAll('.results li')
    expect(rows).toHaveLength(2)
    expect(rows[1]!.get('button').attributes('disabled')).toBeDefined() // no admin rights
    expect(
      wrapper.find('a[href="https://github.com/apps/gravas/installations/new"]').exists(),
    ).toBe(true)

    await rows[0]!.get('button').trigger('click')
    await flushPromises()
    expect(posted).toEqual({ forge_instance_id: 1, full_path: 'acme/app' })
  })

  it('explains why a repository cannot be added', async () => {
    mockApi(
      projectRoutes({
        'POST /projects/core/repositories': [
          422,
          { error: { code: 'app_not_installed', message: 'x' } },
        ],
      }),
    )
    const wrapper = await mountApp('/projects/core/manage/repositories')
    await wrapper
      .findAll('button')
      .find((b) => b.text() === 'Add repository')!
      .trigger('click')
    await flushPromises()
    await wrapper.findAll('.results li')[0]!.get('button').trigger('click')
    await flushPromises()
    expect(wrapper.get('[role=alert]').text()).toBe(
      'The GitHub App is not installed on this repository yet.',
    )
  })
})
