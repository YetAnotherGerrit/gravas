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
      expect(wrapper.router.currentRoute.value.fullPath).toBe('/projects/core/boards/9'),
    )
  })
})

describe('project page', () => {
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

  it('saves the "ask again after" interval for all boards', async () => {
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
    const wrapper = await mountApp('/projects/core')
    const section = wrapper.get('[aria-labelledby=voting-settings-heading]')
    await section.get('input').setValue('30')
    await section.get('form').trigger('submit')
    await flushPromises()
    expect(patched).toEqual({ project: { revote_after_days: 30 } })
    expect(section.text()).toContain('Saved.')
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
    const wrapper = await mountApp('/projects/core')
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
    const wrapper = await mountApp('/projects/core')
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
