<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import type { Board, HomeBoard, Project } from '@/api/types'
import { useSessionStore } from '@/stores/session'

// A project's landing page and root, the same for everyone and also without
// login (to be linked from a README): the boards the visitor can see, with
// their own voting progress. Admins manage the project in the Manage area.
const props = defineProps<{ slug: string }>()
const { t } = useI18n()
const session = useSessionStore()

const project = ref<Project | null>(null)
const progress = ref<Map<number, HomeBoard>>(new Map())
const failure = ref<string | null>(null)

const boards = computed(() =>
  (project.value?.boards ?? []).map((board) => ({ board, mine: progress.value.get(board.id) })),
)

function boardPath(board: Board) {
  return `/projects/${props.slug}/boards/${board.id}`
}

async function loadProgress() {
  if (!session.isLoggedIn) return
  try {
    const { boards: mine } = await api.get<{ boards: HomeBoard[] }>('/boards')
    progress.value = new Map(
      mine.filter((b) => b.project.slug === props.slug).map((b) => [b.id, b]),
    )
  } catch {
    // Progress is a nicety; the boards still show.
  }
}

onMounted(async () => {
  try {
    project.value = (await api.get<{ project: Project }>(`/projects/${props.slug}`)).project
    await loadProgress()
  } catch (e) {
    failure.value =
      e instanceof ApiError && e.status === 404 ? t('projects.notFound') : t('common.error')
  }
})
</script>

<template>
  <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>

  <template v-if="project">
    <h1>{{ project.name }}</h1>
    <p class="lead">{{ project.description || t('projects.defaultIntro') }}</p>
    <p v-if="!session.isLoggedIn" class="muted" data-testid="login-hint">
      {{ t('projects.loginToVote') }}
    </p>

    <h2 class="visually-hidden">{{ t('projects.boards') }}</h2>
    <ul v-if="boards.length" class="boards">
      <li
        v-for="{ board, mine } in boards"
        :key="board.id"
        class="card board"
        :data-testid="`project-board-${board.id}`"
      >
        <h3 class="board-name">
          <RouterLink :to="boardPath(board)">{{ board.name }}</RouterLink>
        </h3>
        <p class="muted small">
          {{ t('projects.issues', { count: board.issues_count }) }}
          <template v-if="!board.can_view_ranking"> · {{ t('projects.rankingPrivate') }}</template>
          <template v-if="mine?.status && mine.progress">
            ·
            <span :class="`status-${mine.status}`">{{
              t(`home.status.${mine.status}`, { percent: mine.progress.percent })
            }}</span>
          </template>
        </p>
        <progress
          v-if="mine?.status === 'in_progress' && mine.progress"
          :value="mine.progress.covered"
          :max="Math.max(mine.progress.target, 1)"
          :aria-label="t('home.status.in_progress', { percent: mine.progress.percent })"
        />
        <p
          v-if="session.isLoggedIn && !board.can_vote && board.vote_blocked_reason"
          class="muted small"
        >
          {{ t(`vote.blocked.${board.vote_blocked_reason}`) }}
        </p>
        <div class="btn-row actions">
          <RouterLink
            v-if="session.isLoggedIn && board.can_vote"
            :to="`/projects/${slug}/boards/${board.id}/vote`"
            class="btn btn-primary"
            >{{ mine?.status === 'in_progress' ? t('home.continue') : t('home.vote') }}
            <span class="visually-hidden">{{ board.name }}</span></RouterLink
          >
          <RouterLink :to="`/projects/${slug}/boards/${board.id}`" class="btn"
            >{{ board.can_view_ranking ? t('ranking.title') : t('board.issues') }}
            <span class="visually-hidden">{{ board.name }}</span></RouterLink
          >
        </div>
      </li>
    </ul>
    <p v-else class="muted">
      {{ session.isLoggedIn ? t('projects.noBoards') : t('projects.noPublicBoards') }}
    </p>
  </template>
</template>

<style scoped>
.lead {
  font-size: var(--font-size-lg);
  color: var(--color-text-muted);
  max-width: 40rem;
}
.boards {
  list-style: none;
  padding: 0;
  margin: var(--space-8) 0 0;
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(100%, 20rem), 1fr));
  gap: var(--space-4);
}
.board {
  margin: 0;
  display: flex;
  flex-direction: column;
  gap: var(--space-2);
}
.board-name {
  margin: 0;
  font-size: var(--font-size-lg);
}
.small {
  margin: 0;
  font-size: var(--font-size-sm);
}
.status-done {
  color: var(--color-success);
}
progress {
  width: 100%;
  height: 0.4rem;
  accent-color: var(--color-accent);
}
.actions {
  margin-top: auto;
  padding-top: var(--space-2);
}
</style>
