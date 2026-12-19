<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import type { Project } from '@/api/types'
import { useSessionStore } from '@/stores/session'

// A project's own page, the same for everyone and also without login (to be
// linked from a README): description and the boards the visitor can see.
// Admins manage the project on ProjectSettingsView.
const props = defineProps<{ slug: string }>()
const { t } = useI18n()
const session = useSessionStore()

const project = ref<Project | null>(null)
const failure = ref<string | null>(null)

function boardPath(id: number) {
  const path = `/projects/${props.slug}/boards/${id}`
  return session.isLoggedIn ? path : `${path}/ranking`
}

onMounted(async () => {
  try {
    project.value = (await api.get<{ project: Project }>(`/projects/${props.slug}`)).project
  } catch (e) {
    failure.value =
      e instanceof ApiError && e.status === 404 ? t('projects.notFound') : t('common.error')
  }
})
</script>

<template>
  <p v-if="session.isAdmin">
    <RouterLink to="/admin/projects">← {{ t('projects.back') }}</RouterLink>
  </p>
  <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>

  <template v-if="project">
    <div class="head">
      <h1>{{ project.name }}</h1>
      <div v-if="project.can_admin" class="btn-row">
        <RouterLink :to="`/projects/${slug}/boards/new`" class="btn">{{
          t('projects.newBoard')
        }}</RouterLink>
        <RouterLink :to="`/projects/${slug}/settings`" class="btn">{{
          t('projects.settings')
        }}</RouterLink>
      </div>
    </div>
    <p v-if="project.description" class="lead">{{ project.description }}</p>
    <p v-if="!session.isLoggedIn" class="muted" data-testid="login-hint">
      {{ t('projects.loginToVote') }}
    </p>

    <section class="card" aria-labelledby="boards-heading">
      <h2 id="boards-heading">{{ t('projects.boards') }}</h2>
      <ul v-if="project.boards?.length" class="plain">
        <li v-for="board in project.boards" :key="board.id">
          <RouterLink :to="boardPath(board.id)">{{ board.name }}</RouterLink>
          <span class="muted"> · {{ t('projects.issues', { count: board.issues_count }) }}</span>
        </li>
      </ul>
      <p v-else class="muted">
        {{ session.isLoggedIn ? t('projects.noBoards') : t('projects.noPublicBoards') }}
      </p>
    </section>
  </template>
</template>

<style scoped>
.head {
  display: flex;
  flex-wrap: wrap;
  gap: var(--space-3);
  align-items: center;
  justify-content: space-between;
}
.lead {
  font-size: var(--font-size-lg);
  color: var(--color-text-muted);
}
.plain {
  list-style: none;
  padding: 0;
  margin: 0;
}
.plain > li {
  padding: var(--space-2) 0;
}
</style>
