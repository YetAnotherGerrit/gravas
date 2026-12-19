import { flushPromises, mount } from '@vue/test-utils'
import { afterEach, describe, expect, it, vi } from 'vitest'

import WeightsEditor from '../components/WeightsEditor.vue'
import { i18n } from '../i18n'
import { mockApi } from './helpers'

afterEach(() => {
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
})

const roleWeights = { admin: 1, maintain: 1, write: 1, triage: 1, read: 1, none: 1 }
const voter = {
  id: 5,
  name: 'Ada',
  avatar_url: null,
  logins: ['github.com:ada'],
  role: 'write',
  votes: 12,
  override: null,
  weight: 1,
  eligible: true,
  blocked_reason: null,
  votes_24h: 3,
  peak_hour: 2,
  unusual: false,
  voided: 0,
  last_vote_at: null,
}

describe('WeightsEditor', () => {
  it('saves role weights and a voter override', async () => {
    const sent: Array<[string, unknown]> = []
    mockApi({
      'GET /projects/core/weights': [200, { role_weights: roleWeights, voters: [voter] }],
      'PATCH /projects/core/weights': (init) => {
        sent.push(['patch', JSON.parse(String(init?.body))])
        return [200, { role_weights: { ...roleWeights, admin: 3 }, voters: [voter] }]
      },
      'PUT /projects/core/weights/voters/5': (init) => {
        sent.push(['put', JSON.parse(String(init?.body))])
        return [
          200,
          {
            role_weights: { ...roleWeights, admin: 3 },
            voters: [{ ...voter, override: 0, weight: 0 }],
          },
        ]
      },
    })
    const wrapper = mount(WeightsEditor, {
      props: { projectSlug: 'core' },
      global: { plugins: [i18n] },
    })
    await flushPromises()
    expect(wrapper.get('[data-testid=voter-5]').text()).toContain('Write / Developer')

    await wrapper.get('#weight-admin').setValue('3')
    await wrapper.get('form.roles').trigger('submit')
    await flushPromises()
    expect(sent[0]).toEqual([
      'patch',
      {
        role_weights: { admin: 3, maintain: '1', write: '1', triage: '1', read: '1', none: '1' },
      },
    ])

    await wrapper.get('#override-5').setValue('0')
    await wrapper.get('form.override').trigger('submit')
    await flushPromises()
    expect(sent[1]).toEqual(['put', { weight: 0 }])
    expect(wrapper.text()).toContain('Rankings are being recomputed')
  })

  it('flags fast voters and voids and restores their votes with a reason', async () => {
    const sent: unknown[] = []
    const fast = { ...voter, unusual: true, peak_hour: 300 }
    mockApi({
      'GET /projects/core/weights': [200, { role_weights: roleWeights, voters: [fast] }],
      'POST /projects/core/weights/voters/5/void': (init) => {
        sent.push(JSON.parse(String(init?.body)))
        return [200, { role_weights: roleWeights, voters: [{ ...fast, votes: 0, voided: 12 }] }]
      },
      'POST /projects/core/weights/voters/5/restore': () => {
        sent.push('restore')
        return [200, { role_weights: roleWeights, voters: [fast] }]
      },
    })
    vi.stubGlobal('prompt', () => 'bot')
    const wrapper = mount(WeightsEditor, {
      props: { projectSlug: 'core' },
      global: { plugins: [i18n] },
    })
    await flushPromises()
    const row = () => wrapper.get('[data-testid=voter-5]')
    expect(row().text()).toContain('unusually fast')

    await row()
      .findAll('button')
      .find((b) => b.text().startsWith('Void'))!
      .trigger('click')
    await flushPromises()
    expect(sent).toEqual([{ reason: 'bot' }])
    expect(row().text()).toContain('(12 voided)')

    await row()
      .findAll('button')
      .find((b) => b.text().startsWith('Restore'))!
      .trigger('click')
    await flushPromises()
    expect(sent[1]).toBe('restore')
  })

  it('shows a weight of 0 for voters the project rules exclude', async () => {
    mockApi({
      'GET /projects/core/weights': [
        200,
        {
          role_weights: roleWeights,
          voters: [{ ...voter, eligible: false, blocked_reason: 'not_invited' }],
        },
      ],
    })
    const wrapper = mount(WeightsEditor, {
      props: { projectSlug: 'core' },
      global: { plugins: [i18n] },
    })
    await flushPromises()
    expect(wrapper.get('[data-testid=voter-5]').text()).toContain('0 not invited')
  })
})
