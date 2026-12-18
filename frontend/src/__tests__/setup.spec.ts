import { flushPromises } from '@vue/test-utils'
import { afterEach, describe, expect, it, vi } from 'vitest'

import { meta, mockApi, mountApp, sessionResponse } from './helpers'

afterEach(() => {
  vi.unstubAllGlobals()
  vi.restoreAllMocks()
  document.body.innerHTML = ''
})

const freshSession = sessionResponse({
  forges: [],
  setup: { required: true, forge_configured: false, admin_exists: false, authorized: false },
})

function setupInfo(authorized: boolean, forges: unknown[] = []) {
  return {
    required: true,
    forge_configured: forges.length > 0,
    admin_exists: false,
    authorized,
    callback_url: 'http://localhost:5173/auth/callback',
    forges,
  }
}

describe('setup wizard', () => {
  it('unlocks with the setup code', async () => {
    let unlocked = false
    let sentCode: unknown
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, freshSession],
      'GET /setup': () => [200, setupInfo(unlocked)],
      'POST /setup/unlock': (init) => {
        sentCode = JSON.parse(String(init?.body)).code
        unlocked = true
        return [200, { authorized: true }]
      },
    })
    const wrapper = await mountApp('/setup')

    await wrapper.get('input[placeholder^="XXXXX"]').setValue('ABCDE-FGHJK-LMNPQ-RSTUV')
    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(sentCode).toBe('ABCDE-FGHJK-LMNPQ-RSTUV')
    expect(wrapper.text()).toContain('2. Connect a forge')
    const callback = wrapper
      .findAll('input[readonly]')
      .map((i) => (i.element as HTMLInputElement).value)
    expect(callback).toContain('http://localhost:5173/auth/callback')
  })

  it('shows a wrong code next to the field', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, freshSession],
      'GET /setup': [200, setupInfo(false)],
      'POST /setup/unlock': [
        422,
        { error: { code: 'invalid_setup_code', message: 'This setup code is not valid.' } },
      ],
    })
    const wrapper = await mountApp('/setup')
    await wrapper.get('input[placeholder^="XXXXX"]').setValue('nope')
    await wrapper.get('form').trigger('submit')
    await flushPromises()

    const input = wrapper.get('input[placeholder^="XXXXX"]')
    expect(input.attributes('aria-invalid')).toBe('true')
    expect(wrapper.get(`#${input.attributes('aria-describedby')}`).text()).toBe(
      'This setup code is not valid.',
    )
  })

  it('posts the GitHub App manifest to GitHub', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, freshSession],
      'GET /setup': [200, setupInfo(true)],
      'POST /setup/github_manifest': [
        200,
        {
          action_url: 'https://github.com/settings/apps/new?state=s1',
          manifest: '{"name":"X"}',
          webhooks: false,
        },
      ],
    })
    const submitted: { action: string; manifest: FormDataEntryValue | null }[] = []
    vi.spyOn(HTMLFormElement.prototype, 'submit').mockImplementation(function (
      this: HTMLFormElement,
    ) {
      submitted.push({ action: this.action, manifest: new FormData(this).get('manifest') })
    })
    const wrapper = await mountApp('/setup')

    const createButton = wrapper
      .findAll('button')
      .find((b) => b.text() === 'Create GitHub App on GitHub')!
    createButton.element.closest('form')!.dispatchEvent(new Event('submit'))
    await flushPromises()

    expect(submitted.at(-1)).toEqual({
      action: 'https://github.com/settings/apps/new?state=s1',
      manifest: '{"name":"X"}',
    })
  })

  it('registers a GitLab instance and shows field errors', async () => {
    mockApi({
      'GET /meta': [200, meta],
      'GET /session': [200, freshSession],
      'GET /setup': [200, setupInfo(true)],
      'POST /admin/forge_instances': [
        422,
        {
          error: {
            code: 'validation_failed',
            message: 'Please check the highlighted fields.',
            fields: { client_id: ["can't be blank"] },
          },
        },
      ],
    })
    const wrapper = await mountApp('/setup')
    const gitlabForm = wrapper.findAll('form').at(-1)!
    await gitlabForm.trigger('submit')
    await flushPromises()

    expect(gitlabForm.text()).toContain('Please check the highlighted fields.')
    expect(gitlabForm.text()).toContain("can't be blank")
  })
})
