<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { api } from '@/api/client'
import type { HomeBoard } from '@/api/types'

// The logged-in home page: every board the user can see, grouped by project,
// unfinished boards first (the server sorts them).
// publicOnly: the logged-out home page, listing boards with a public ranking.
defineProps<{ publicOnly?: boolean }>()
const { t } = useI18n()
const boards = ref<HomeBoard[] | null>(null)
const failure = ref(false)

const groups = computed(() => {
  const byProject = new Map<string, { name: string; slug: string; boards: HomeBoard[] }>()
  for (const board of boards.value ?? []) {
    const group = byProject.get(board.project.slug) ?? { ...board.project, boards: [] }
    group.boards.push(board)
    byProject.set(board.project.slug, group)
  }
  return [...byProject.values()]
})

function boardPath(board: HomeBoard) {
  return `/projects/${board.project.slug}/boards/${board.id}`
}

onMounted(async () => {
  try {
    boards.value = (await api.get<{ boards: HomeBoard[] }>('/boards')).boards
  } catch {
    failure.value = true
  }
})
</script>

<template>
  <section v-if="!publicOnly || boards?.length || failure" aria-labelledby="boards-heading">
    <component :is="publicOnly ? 'h2' : 'h1'" id="boards-heading">{{
      publicOnly ? t('home.publicTitle') : t('home.boardsTitle')
    }}</component>
    <p class="lead">{{ publicOnly ? t('home.publicIntro') : t('home.boardsIntro') }}</p>
    <p v-if="failure" role="alert" class="notice danger">{{ t('common.error') }}</p>
    <p v-else-if="!boards" role="status" class="muted">{{ t('home.loadingBoards') }}</p>
    <div v-else-if="!boards.length" class="card">
      <p>{{ t('home.noBoards') }}</p>
      <RouterLink to="/projects" class="btn">{{ t('home.createProject') }}</RouterLink>
    </div>

    <section
      v-for="group in groups"
      :key="group.slug"
      class="project"
      :aria-labelledby="`project-${group.slug}`"
    >
      <component :is="publicOnly ? 'h3' : 'h2'" :id="`project-${group.slug}`" class="project-name">
        <template v-if="publicOnly">{{ group.name }}</template>
        <RouterLink v-else :to="`/projects/${group.slug}`">{{ group.name }}</RouterLink>
      </component>
      <ul class="boards">
        <li
          v-for="board in group.boards"
          :key="board.id"
          class="card board"
          :data-testid="`home-board-${board.id}`"
        >
          <div class="info">
            <component :is="publicOnly ? 'h4' : 'h3'" class="board-name">
              <RouterLink :to="publicOnly ? `${boardPath(board)}/ranking` : boardPath(board)">{{
                board.name
              }}</RouterLink>
            </component>
            <p class="prompt">{{ board.prompt }}</p>
            <p class="muted small">
              {{ t('home.issues', { count: board.issues_count }) }}
              <template v-if="board.status && board.progress">
                ·
                <span :class="`status-${board.status}`">{{
                  t(`home.status.${board.status}`, { percent: board.progress.percent })
                }}</span>
              </template>
            </p>
            <progress
              v-if="board.status === 'in_progress' && board.progress"
              :value="board.progress.covered"
              :max="Math.max(board.progress.target, 1)"
              :aria-label="t(`home.status.${board.status}`, { percent: board.progress.percent })"
            />
          </div>
          <RouterLink
            v-if="
              board.can_vote && (board.status === 'in_progress' || board.status === 'not_started')
            "
            :to="`${boardPath(board)}/vote`"
            class="btn btn-primary"
            >{{ board.status === 'in_progress' ? t('home.continue') : t('home.vote') }}
            <span class="visually-hidden">{{ board.name }}</span></RouterLink
          >
          <RouterLink v-else-if="!publicOnly" :to="boardPath(board)" class="btn"
            >{{ t('home.view') }} <span class="visually-hidden">{{ board.name }}</span></RouterLink
          >
          <RouterLink v-if="board.can_view_ranking" :to="`${boardPath(board)}/ranking`" class="btn"
            >{{ t('ranking.title') }}
            <span class="visually-hidden">{{ board.name }}</span></RouterLink
          >
        </li>
      </ul>
    </section>
  </section>
</template>

<style scoped>
.lead {
  font-size: var(--font-size-lg);
  color: var(--color-text-muted);
}
.project {
  margin-top: var(--space-8);
}
.project-name {
  font-size: var(--font-size-lg);
}
.boards {
  list-style: none;
  padding: 0;
  margin: 0;
  display: grid;
  gap: var(--space-3);
}
.board {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: var(--space-4);
  flex-wrap: wrap;
  margin: 0;
}
.info {
  flex: 1 1 20rem;
  min-width: 0;
}
.board-name {
  margin: 0;
  font-size: var(--font-size-md);
}
.prompt {
  margin: var(--space-1) 0;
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
  max-width: 20rem;
  height: 0.4rem;
  margin-top: var(--space-2);
  accent-color: var(--color-accent);
}
</style>
