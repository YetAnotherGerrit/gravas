<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'

import { api } from '@/api/client'
import type { Repository } from '@/api/types'
import CopyField from '@/components/CopyField.vue'
import RepositoryPicker from '@/components/RepositoryPicker.vue'
import { projectError } from '@/lib/errors'
import { formatDateTime } from '@/lib/format'

// The project's repositories: sync state, webhooks, adding and removing.
const props = defineProps<{ slug: string }>()
const { t, te } = useI18n()

const repositories = ref<Repository[] | null>(null)
const failure = ref<string | null>(null)
const notice = ref<string | null>(null)
const picking = ref(false)

const base = () => `/projects/${props.slug}/repositories`

async function load() {
  try {
    repositories.value = (await api.get<{ repositories: Repository[] }>(base())).repositories
  } catch (e) {
    failure.value = projectError(e, t, te)
  }
}

async function act(action: () => Promise<unknown>, success?: string) {
  failure.value = null
  notice.value = null
  try {
    await action()
    if (success) notice.value = success
    await load()
  } catch (e) {
    failure.value = projectError(e, t, te)
  }
}

function remove(repo: Repository) {
  if (!window.confirm(t('projects.removeConfirm', { name: repo.full_path }))) return
  return act(() => api.delete(`${base()}/${repo.id}`))
}
const sync = (repo: Repository) =>
  act(() => api.post(`${base()}/${repo.id}/sync`), t('projects.syncQueued'))
const createWebhook = (repo: Repository) =>
  act(() => api.post(`${base()}/${repo.id}/webhook`), t('projects.webhookOk'))

function added() {
  picking.value = false
  void load()
}

onMounted(load)
</script>

<template>
  <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>
  <p v-if="notice" role="status" class="notice success">{{ notice }}</p>

  <section v-if="repositories" class="card" aria-labelledby="repos-heading">
    <h2 id="repos-heading" class="visually-hidden">{{ t('projects.repositories') }}</h2>
    <ul v-if="repositories.length" class="plain repos" data-testid="repositories">
      <li v-for="repo in repositories" :key="repo.id">
        <div class="repo-head">
          <a :href="repo.html_url" target="_blank" rel="noopener noreferrer"
            ><strong>{{ repo.full_path }}</strong></a
          >
          <span class="muted">{{ repo.forge }}</span>
          <span class="status" :class="repo.sync_status">{{
            t(`projects.status.${repo.sync_status}`)
          }}</span>
        </div>
        <p class="muted small">
          {{ t('projects.openIssues', { count: repo.open_issues_count }) }} ·
          {{
            repo.last_synced_at
              ? t('projects.lastSync', { when: formatDateTime(repo.last_synced_at) })
              : t('projects.neverSynced')
          }}
        </p>
        <p v-if="repo.sync_error" class="small danger-text">{{ repo.sync_error }}</p>
        <div v-if="repo.webhook && !repo.webhook.configured" class="notice small">
          <p>{{ t('projects.webhookMissing') }}</p>
          <CopyField :label="t('projects.webhookUrl')" :value="repo.webhook.url" />
          <CopyField
            v-if="repo.webhook.secret"
            :label="t('projects.webhookSecret')"
            :value="repo.webhook.secret"
          />
          <button type="button" class="btn btn-small" @click="createWebhook(repo)">
            {{ t('projects.createWebhook') }}
          </button>
        </div>
        <div class="btn-row">
          <button type="button" class="btn btn-small" @click="sync(repo)">
            {{ t('projects.syncNow') }}
          </button>
          <button type="button" class="btn btn-small btn-danger" @click="remove(repo)">
            {{ t('projects.remove') }} <span class="visually-hidden">{{ repo.full_path }}</span>
          </button>
        </div>
      </li>
    </ul>
    <p v-else class="muted">{{ t('projects.noRepositories') }}</p>
    <button v-if="!picking" type="button" class="btn" @click="picking = true">
      {{ t('projects.addRepository') }}
    </button>
    <RepositoryPicker v-else :project-slug="slug" :existing="repositories" @added="added" />
  </section>
</template>

<style scoped>
.plain {
  list-style: none;
  padding: 0;
  margin: 0 0 var(--space-4);
}
.repos > li {
  border-bottom: 1px solid var(--color-border-subtle);
  padding: var(--space-3) 0;
}
.repo-head {
  display: flex;
  flex-wrap: wrap;
  gap: var(--space-3);
  align-items: baseline;
}
.status {
  font-size: var(--font-size-sm);
}
.status.ok {
  color: var(--color-success);
}
.status.error,
.danger-text {
  color: var(--color-danger);
}
.small {
  font-size: var(--font-size-sm);
  margin: var(--space-1) 0;
}
</style>
