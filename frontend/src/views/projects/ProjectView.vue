<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import type { Project, Repository, User } from '@/api/types'
import CopyField from '@/components/CopyField.vue'
import FormField from '@/components/FormField.vue'
import RepositoryPicker from '@/components/RepositoryPicker.vue'
import ProjectVotingSettings from '@/components/ProjectVotingSettings.vue'
import WeightsEditor from '@/components/WeightsEditor.vue'
import { formatDateTime } from '@/lib/format'

const props = defineProps<{ slug: string }>()
const { t, te } = useI18n()
const router = useRouter()

const project = ref<Project | null>(null)
const repositories = ref<Repository[]>([])
const admins = ref<User[]>([])
const failure = ref<string | null>(null)
const notice = ref<string | null>(null)
const picking = ref(false)
const handle = ref('')
const handleErrors = ref<string[]>([])

const canAdmin = computed(() => project.value?.can_admin ?? false)

function message(e: unknown): string {
  if (e instanceof ApiError && e.code && te(`projects.errors.${e.code}`))
    return t(`projects.errors.${e.code}`)
  if (e instanceof ApiError && e.serverMessage) return e.serverMessage
  return t('common.error')
}

async function load() {
  try {
    const base = `/projects/${props.slug}`
    const [p, r, a] = await Promise.all([
      api.get<{ project: Project }>(base),
      api.get<{ repositories: Repository[] }>(`${base}/repositories`),
      api.get<{ admins: User[] }>(`${base}/admins`),
    ])
    project.value = p.project
    repositories.value = r.repositories
    admins.value = a.admins
  } catch (e) {
    failure.value = message(e)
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
    failure.value = message(e)
  }
}

const base = () => `/projects/${props.slug}`

function removeRepository(repo: Repository) {
  if (!window.confirm(t('projects.removeConfirm', { name: repo.full_path }))) return
  return act(() => api.delete(`${base()}/repositories/${repo.id}`))
}
const syncRepository = (repo: Repository) =>
  act(() => api.post(`${base()}/repositories/${repo.id}/sync`), t('projects.syncQueued'))
const createWebhook = (repo: Repository) =>
  act(() => api.post(`${base()}/repositories/${repo.id}/webhook`), t('projects.webhookOk'))

async function addAdmin() {
  handleErrors.value = []
  try {
    admins.value = (
      await api.post<{ admins: User[] }>(`${base()}/admins`, { handle: handle.value })
    ).admins
    handle.value = ''
  } catch (e) {
    handleErrors.value = [message(e)]
  }
}
const removeAdmin = (user: User) => act(() => api.delete(`${base()}/admins/${user.id}`))

async function deleteProject() {
  if (!project.value || !window.confirm(t('projects.deleteConfirm', { name: project.value.name })))
    return
  await act(() => api.delete(base()))
  if (!failure.value) await router.push('/projects')
}

function added() {
  picking.value = false
  void load()
}

onMounted(load)
</script>

<template>
  <p>
    <RouterLink to="/projects">← {{ t('projects.back') }}</RouterLink>
  </p>
  <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>
  <p v-if="notice" role="status" class="notice success">{{ notice }}</p>

  <template v-if="project">
    <h1>{{ project.name }}</h1>
    <p v-if="project.description">{{ project.description }}</p>

    <section class="card" aria-labelledby="boards-heading">
      <h2 id="boards-heading">{{ t('projects.boards') }}</h2>
      <ul v-if="project.boards?.length" class="plain">
        <li v-for="board in project.boards" :key="board.id">
          <RouterLink :to="`/projects/${slug}/boards/${board.id}`">{{ board.name }}</RouterLink>
          <span class="muted"> · {{ t('projects.issues', { count: board.issues_count }) }}</span>
        </li>
      </ul>
      <p v-else class="muted">{{ t('projects.noBoards') }}</p>
      <RouterLink v-if="canAdmin" :to="`/projects/${slug}/boards/new`" class="btn btn-primary">
        {{ t('projects.newBoard') }}
      </RouterLink>
    </section>

    <section class="card" aria-labelledby="repos-heading">
      <h2 id="repos-heading">{{ t('projects.repositories') }}</h2>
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
          <div v-if="canAdmin" class="btn-row">
            <button type="button" class="btn btn-small" @click="syncRepository(repo)">
              {{ t('projects.syncNow') }}
            </button>
            <button type="button" class="btn btn-small btn-danger" @click="removeRepository(repo)">
              {{ t('projects.remove') }} <span class="visually-hidden">{{ repo.full_path }}</span>
            </button>
          </div>
        </li>
      </ul>
      <p v-else class="muted">{{ t('projects.noRepositories') }}</p>
      <template v-if="canAdmin">
        <button v-if="!picking" type="button" class="btn" @click="picking = true">
          {{ t('projects.addRepository') }}
        </button>
        <RepositoryPicker v-else :project-slug="slug" :existing="repositories" @added="added" />
      </template>
    </section>

    <section class="card" aria-labelledby="admins-heading">
      <h2 id="admins-heading">{{ t('projects.admins') }}</h2>
      <ul class="plain">
        <li v-for="admin in admins" :key="admin.id" class="admin">
          <span
            >{{ admin.name }}
            <span class="muted">{{
              admin.identities.map((i) => `${i.forge}:${i.login}`).join(', ')
            }}</span></span
          >
          <button
            v-if="canAdmin && admins.length > 1"
            type="button"
            class="btn btn-small"
            @click="removeAdmin(admin)"
          >
            {{ t('projects.removeAdmin') }} <span class="visually-hidden">{{ admin.name }}</span>
          </button>
        </li>
      </ul>
      <form v-if="canAdmin" class="add-admin" @submit.prevent="addAdmin">
        <p class="muted small">{{ t('projects.adminsIntro') }}</p>
        <FormField
          v-model="handle"
          :label="t('projects.handle')"
          :errors="handleErrors"
          placeholder="github.com:octocat"
        />
        <button type="submit" class="btn" :disabled="!handle.includes(':')">
          {{ t('projects.addAdmin') }}
        </button>
      </form>
    </section>

    <ProjectVotingSettings v-if="canAdmin" :project="project" @saved="project = $event" />
    <WeightsEditor v-if="canAdmin" :project-slug="slug" />

    <section v-if="canAdmin" class="card">
      <button type="button" class="btn btn-danger" @click="deleteProject">
        {{ t('projects.deleteProject') }}
      </button>
    </section>
  </template>
</template>

<style scoped>
.plain {
  list-style: none;
  padding: 0;
  margin: 0 0 var(--space-4);
}
.plain > li {
  padding: var(--space-2) 0;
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
.admin {
  display: flex;
  justify-content: space-between;
  gap: var(--space-3);
  align-items: center;
}
.add-admin {
  max-width: 28rem;
}
</style>
