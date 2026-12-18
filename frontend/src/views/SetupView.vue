<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { ApiError, api, postForm } from '@/api/client'
import type { Forge } from '@/api/types'
import CopyField from '@/components/CopyField.vue'
import ForgeForm from '@/components/ForgeForm.vue'
import ForgeLoginButtons from '@/components/ForgeLoginButtons.vue'
import FormField from '@/components/FormField.vue'
import { errorKey } from '@/lib/errors'
import { useSessionStore } from '@/stores/session'

interface SetupInfo {
  required: boolean
  forge_configured: boolean
  admin_exists: boolean
  authorized: boolean
  callback_url: string
  forges: (Forge & { enabled: boolean })[]
}

const { t, te } = useI18n()
const route = useRoute()
const session = useSessionStore()

const info = ref<SetupInfo | null>(null)
const loadFailed = ref(false)
const code = ref('')
const codeError = ref<string[]>([])
const unlocking = ref(false)

const app = ref({ name: '', public: true, organization: '' })
const manifestError = ref<string | null>(null)

const routeError = computed(() => errorKey('setup', route.query.error, te))
const githubCreated = computed(() => route.query.github === 'created')
const githubConfigured = computed(
  () => info.value?.forges.some((f) => f.kind === 'github') ?? false,
)
const enabledForges = computed(() => info.value?.forges.filter((f) => f.enabled) ?? [])

async function load() {
  try {
    info.value = await api.get<SetupInfo>('/setup')
    loadFailed.value = false
  } catch {
    loadFailed.value = true
  }
}

async function unlock() {
  unlocking.value = true
  codeError.value = []
  try {
    await api.post('/setup/unlock', { code: code.value })
    await Promise.all([load(), session.load()])
  } catch (e) {
    codeError.value = [
      e instanceof ApiError && e.serverMessage ? e.serverMessage : t('common.error'),
    ]
  } finally {
    unlocking.value = false
  }
}

async function createGithubApp() {
  manifestError.value = null
  try {
    const response = await api.post<{ action_url: string; manifest: string; webhooks: boolean }>(
      '/setup/github_manifest',
      { name: app.value.name, public: app.value.public, organization: app.value.organization },
    )
    postForm(response.action_url, { manifest: response.manifest })
  } catch {
    manifestError.value = t('setup.errors.generic')
  }
}

async function forgeSaved() {
  await Promise.all([load(), session.load()])
}

const localhost = computed(() => /^(localhost|127\.|\[::1\])/.test(window.location.hostname))

onMounted(load)
</script>

<template>
  <h1>{{ t('setup.title') }}</h1>
  <p class="muted">{{ t('setup.intro') }}</p>

  <p v-if="routeError" role="alert" class="notice danger">{{ t(routeError) }}</p>
  <p v-if="githubCreated" role="status" class="notice success">{{ t('setup.githubCreated') }}</p>
  <p v-if="loadFailed" role="alert" class="notice danger">{{ t('common.error') }}</p>

  <template v-if="info">
    <!-- Complete: nothing left to do here except for admins re-configuring. -->
    <section v-if="!info.required && !info.authorized" class="card">
      <p>{{ t('setup.adminDone') }}</p>
      <RouterLink v-if="session.isAdmin" to="/admin" class="btn btn-primary">{{
        t('setup.toAdmin')
      }}</RouterLink>
    </section>

    <template v-else>
      <section class="card" aria-labelledby="step-unlock">
        <h2 id="step-unlock">
          {{ t('setup.stepUnlock') }}
          <span v-if="info.authorized" class="badge">{{ t('setup.done') }}</span>
        </h2>
        <form v-if="!info.authorized" @submit.prevent="unlock">
          <p>{{ t('setup.codeHelp') }}</p>
          <pre><code>docker compose exec web bin/rails gravas:setup_code</code></pre>
          <FormField
            v-model="code"
            :label="t('setup.codeLabel')"
            :errors="codeError"
            placeholder="XXXXX-XXXXX-XXXXX-XXXXX"
            required
          />
          <button type="submit" class="btn btn-primary" :disabled="unlocking || !code">
            {{ t('setup.unlock') }}
          </button>
        </form>
      </section>

      <template v-if="info.authorized">
        <section class="card" aria-labelledby="step-forge">
          <h2 id="step-forge">
            {{ t('setup.stepForge') }}
            <span v-if="info.forge_configured" class="badge">{{ t('setup.done') }}</span>
          </h2>

          <h3>{{ t('setup.forgesConfigured') }}</h3>
          <ul v-if="info.forges.length" data-testid="setup-forges">
            <li v-for="forge in info.forges" :key="forge.id">
              {{ forge.name }} <span class="muted">({{ forge.host }})</span>
            </li>
          </ul>
          <p v-else class="muted">{{ t('setup.noForgesYet') }}</p>

          <details :open="!githubConfigured">
            <summary>
              <h3>{{ t('setup.githubTitle') }}</h3>
            </summary>
            <p>{{ t('setup.githubIntro') }}</p>
            <p v-if="localhost" class="notice">{{ t('setup.noWebhooks') }}</p>
            <form @submit.prevent="createGithubApp">
              <FormField
                v-model="app.name"
                :label="t('setup.appName')"
                :help="t('setup.appNameHelp')"
              />
              <label class="checkbox">
                <input v-model="app.public" type="checkbox" />
                <span>
                  {{ t('setup.public') }}<br />
                  <span class="muted">{{ t('setup.publicHelp') }}</span>
                </span>
              </label>
              <FormField
                v-model="app.organization"
                :label="t('setup.organization')"
                :help="t('setup.organizationHelp')"
              />
              <p v-if="manifestError" role="alert" class="notice danger">{{ manifestError }}</p>
              <button type="submit" class="btn btn-primary">
                {{ t('setup.createGithubApp') }}
              </button>
            </form>
          </details>

          <details>
            <summary>
              <h3>{{ t('setup.gitlabTitle') }}</h3>
            </summary>
            <p>{{ t('setup.gitlabIntro') }}</p>
            <p>{{ t('setup.gitlabSteps') }}</p>
            <CopyField :label="t('admin.callbackUrl')" :value="info.callback_url" />
            <ForgeForm @saved="forgeSaved" />
          </details>
        </section>

        <section v-if="info.forge_configured" class="card" aria-labelledby="step-admin">
          <h2 id="step-admin">
            {{ t('setup.stepAdmin') }}
            <span v-if="info.admin_exists" class="badge">{{ t('setup.done') }}</span>
          </h2>
          <template v-if="!info.admin_exists && !session.isLoggedIn">
            <p>{{ t('setup.adminIntro') }}</p>
            <ForgeLoginButtons :forges="enabledForges" return-to="/setup" />
          </template>
          <template v-else-if="session.isAdmin">
            <p>{{ t('setup.adminDone') }}</p>
            <RouterLink to="/admin" class="btn btn-primary">{{ t('setup.toAdmin') }}</RouterLink>
          </template>
        </section>
      </template>
    </template>
  </template>
  <p v-else-if="!loadFailed" role="status">{{ t('common.loading') }}</p>
</template>

<style scoped>
details {
  border-top: 1px solid var(--color-border-subtle);
  padding: var(--space-3) 0;
}
summary {
  cursor: pointer;
}
summary h3 {
  display: inline;
  margin: 0;
}
.badge {
  margin-left: var(--space-2);
  padding: 0 var(--space-2);
  border-radius: var(--radius-sm);
  font-size: var(--font-size-sm);
  color: var(--color-success);
  border: 1px solid var(--color-success);
  vertical-align: middle;
}
</style>
