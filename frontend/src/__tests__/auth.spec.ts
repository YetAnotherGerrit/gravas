import { flushPromises } from '@vue/test-utils'
import { afterEach, describe, expect, it, vi } from 'vitest'

import { github, gitlab, makeUser, meta, mockApi, mountApp, sessionResponse } from './helpers'

afterEach(() => {
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
  document.body.innerHTML = ''
})

/** Captures the hidden form postForm() submits instead of navigating. */
function captureFormSubmit() {
  const submitted: { action: string; fields: Record<string, string> }[] = []
  vi.spyOn(HTMLFormElement.prototype, 'submit').mockImplementation(function (
    this: HTMLFormElement,
  ) {
    submitted.push({
      action: this.getAttribute('action') ?? '',
      fields: Object.fromEntries(new FormData(this).entries()) as Record<string, string>,
    })
  })
  return submitted
}

describe('route guards', () => {
  it('sends anonymous visitors from protected pages to login, keeping the target', async () => {
    mockApi({ 'GET /meta': [200, meta], 'GET /session': [200, sessionResponse()] })
    const { router } = await mountApp('/account')
    expect(router.currentRoute.value.name).toBe('login')
    expect(router.currentRoute.value.query.return_to).toBe('/account')
  })

  it('keeps regular users out of the admin area', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user: makeUser() })],
    })
    const { router } = await mountApp('/admin/users')
    expect(router.currentRoute.value.name).toBe('home')
  })
})

describe('login page', () => {
  it('lists the forges and posts the login form with the CSRF token', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ forges: [github, gitlab] })],
    })
    const submitted = captureFormSubmit()
    const wrapper = await mountApp('/login?return_to=/account')

    const buttons = wrapper.findAll('.forge-buttons button')
    expect(buttons.map((b) => b.text())).toEqual([
      expect.stringContaining('Log in with GitHub'),
      expect.stringContaining('Log in with GitLab'),
    ])
    await buttons[1]!.trigger('click')

    expect(submitted).toEqual([
      { action: '/auth/2', fields: { authenticity_token: 'csrf-123', return_to: '/account' } },
    ])
  })

  it('explains login errors from the redirect', async () => {
    mockApi({ 'GET /meta': [200, meta], 'GET /session': [200, sessionResponse()] })
    const wrapper = await mountApp('/login?error=access_denied')
    expect(wrapper.get('[data-testid=login-error]').text()).toBe(
      'You cancelled the login on the forge.',
    )
  })

  it('falls back to a generic message for unknown error codes', async () => {
    mockApi({ 'GET /meta': [200, meta], 'GET /session': [200, sessionResponse()] })
    const wrapper = await mountApp('/login?error=weird')
    expect(wrapper.get('[data-testid=login-error]').text()).toBe('Login failed. Please try again.')
  })

  it('points to the setup wizard on a fresh instance', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [
        200,
        sessionResponse({
          forges: [],
          setup: {
            required: true,
            forge_configured: false,
            admin_exists: false,
            authorized: false,
          },
        }),
      ],
    })
    const wrapper = await mountApp('/login')
    expect(wrapper.text()).toContain('This Gravas instance has not been set up yet.')
    expect(wrapper.find('main a[href="/setup"]').exists()).toBe(true)
  })
})

describe('account page', () => {
  it('deletes the account and logs out', async () => {
    let deleted = false
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': () => [
        200,
        deleted
          ? sessionResponse({ forges: [github] })
          : sessionResponse({ user: makeUser(), forges: [github] }),
      ],
      'GET /account': [
        200,
        {
          deletion: {
            blocked: false,
            last_instance_admin: false,
            sole_admin_projects: [],
            connected_repositories: ['g/p'],
          },
        },
      ],
      'DELETE /account': () => {
        deleted = true
        return [204, null]
      },
    })
    vi.spyOn(window, 'confirm').mockReturnValue(true)
    const wrapper = await mountApp('/account')
    const section = wrapper.get('[aria-labelledby=delete-heading]')
    expect(section.text()).toContain('g/p')
    await section.get('button').trigger('click')
    await flushPromises()
    expect(deleted).toBe(true)
    await vi.waitFor(() => expect(wrapper.router.currentRoute.value.path).toBe('/'))
  })

  it('explains what blocks the deletion', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user: makeUser(), forges: [github] })],
      'GET /account': [
        200,
        {
          deletion: {
            blocked: true,
            last_instance_admin: true,
            sole_admin_projects: [{ slug: 'core', name: 'Core' }],
            connected_repositories: [],
          },
        },
      ],
    })
    const wrapper = await mountApp('/account')
    const blocked = wrapper.get('[data-testid=delete-blocked]')
    expect(blocked.text()).toContain('Make someone else an instance admin')
    expect(blocked.get('a').attributes('href')).toBe('/projects/core/settings')
    expect(
      wrapper.get('[aria-labelledby=delete-heading] button').attributes('disabled'),
    ).toBeDefined()
  })

  it('unlinks an identity with the CSRF header', async () => {
    const user = makeUser({
      identities: [
        ...makeUser().identities,
        {
          id: 101,
          forge_instance_id: 2,
          forge: 'gitlab.example.org',
          kind: 'gitlab',
          login: 'alice',
          name: null,
          avatar_url: null,
          account_created_at: null,
        },
      ],
    })
    let unlinkHeaders: Headers | undefined
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user, forges: [github, gitlab] })],
      'DELETE /identities/101': (init) => {
        unlinkHeaders = new Headers(init?.headers)
        return [200, { user: makeUser() }]
      },
    })
    vi.spyOn(window, 'confirm').mockReturnValue(true)
    const wrapper = await mountApp('/account')

    expect(wrapper.findAll('[data-testid=identities] li')).toHaveLength(2)
    await wrapper.findAll('[data-testid=identities] button')[1]!.trigger('click')
    await flushPromises()

    expect(unlinkHeaders?.get('X-CSRF-Token')).toBe('csrf-123')
    expect(wrapper.findAll('[data-testid=identities] li')).toHaveLength(1)
    expect(wrapper.get('[data-testid=identities] button').attributes('disabled')).toBeDefined()
  })

  it('starts the link flow', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, sessionResponse({ user: makeUser(), forges: [github, gitlab] })],
    })
    const submitted = captureFormSubmit()
    const wrapper = await mountApp('/account')
    const link = wrapper.findAll('.forge-buttons button').find((b) => b.text().includes('GitLab'))!
    await link.trigger('click')
    expect(submitted[0]).toEqual({
      action: '/auth/2',
      fields: { authenticity_token: 'csrf-123', link: '1' },
    })
  })
})
