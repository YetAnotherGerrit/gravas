import { defineStore } from 'pinia'
import { computed, ref } from 'vue'

import { api, getCsrfToken, postForm, setCsrfToken } from '@/api/client'
import type { Forge, SessionResponse, SetupState, User } from '@/api/types'

export const useSessionStore = defineStore('session', () => {
  const user = ref<User | null>(null)
  const forges = ref<Forge[]>([])
  const setup = ref<SetupState | null>(null)
  const loaded = ref(false)

  const isLoggedIn = computed(() => user.value !== null)
  const isAdmin = computed(() => user.value?.instance_admin ?? false)

  async function load(): Promise<void> {
    const session = await api.get<SessionResponse>('/session')
    user.value = session.user
    forges.value = session.forges
    setup.value = session.setup
    setCsrfToken(session.csrf_token)
    loaded.value = true
  }

  async function logout(): Promise<void> {
    await api.delete('/session')
    await load()
  }

  /** Leaves the SPA for the forge's login page; the server redirects back. */
  function startLogin(forgeId: number, options: { link?: boolean; returnTo?: string } = {}): void {
    const fields: Record<string, string> = { authenticity_token: getCsrfToken() ?? '' }
    if (options.link) fields.link = '1'
    if (options.returnTo) fields.return_to = options.returnTo
    postForm(`/auth/${forgeId}`, fields)
  }

  async function unlinkIdentity(identityId: number): Promise<void> {
    const response = await api.delete<{ user: User }>(`/identities/${identityId}`)
    user.value = response.user
  }

  return {
    user,
    forges,
    setup,
    loaded,
    isLoggedIn,
    isAdmin,
    load,
    logout,
    startLogin,
    unlinkIdentity,
  }
})
