<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { api } from '@/api/client'
import type { Board, Issue, Project } from '@/api/types'
import IssueRow from '@/components/IssueRow.vue'

const props = defineProps<{ slug: string; boardId: string }>()
const { t } = useI18n()

interface IssuesPage {
  issues: Issue[]
  page: number
  per_page: number
  total: number
}

const project = ref<Project | null>(null)
const board = ref<Board | null>(null)
const data = ref<IssuesPage | null>(null)
const page = ref(1)
const query = ref('')
const failure = ref(false)
const pages = computed(() =>
  data.value ? Math.max(1, Math.ceil(data.value.total / data.value.per_page)) : 1,
)
const base = computed(() => `/projects/${props.slug}/boards/${props.boardId}`)

async function loadIssues() {
  const params = new URLSearchParams({ page: String(page.value) })
  if (query.value) params.set('q', query.value)
  data.value = await api.get<IssuesPage>(`${base.value}/issues?${params}`)
}

async function load() {
  try {
    const [p, b] = await Promise.all([
      api.get<{ project: Project }>(`/projects/${props.slug}`),
      api.get<{ board: Board }>(base.value),
    ])
    project.value = p.project
    board.value = b.board
    await loadIssues()
  } catch {
    failure.value = true
  }
}

async function exclude(issue: Issue) {
  board.value = (
    await api.post<{ board: Board }>(`${base.value}/exclusions`, { issue_id: issue.id })
  ).board
  await loadIssues()
}

let debounce: ReturnType<typeof setTimeout> | undefined
watch(query, () => {
  clearTimeout(debounce)
  debounce = setTimeout(() => {
    page.value = 1
    void loadIssues()
  }, 250)
})
watch(page, loadIssues)
onMounted(load)
</script>

<template>
  <p v-if="project">
    <RouterLink :to="`/projects/${slug}`">← {{ project.name }}</RouterLink>
  </p>
  <p v-if="failure" role="alert" class="notice danger">{{ t('common.error') }}</p>

  <template v-if="board">
    <div class="head">
      <h1>{{ board.name }}</h1>
      <div class="btn-row">
        <RouterLink v-if="board.can_vote" :to="`${$route.path}/vote`" class="btn btn-primary">{{
          t('vote.start')
        }}</RouterLink>
        <RouterLink v-if="board.can_view_ranking" :to="`${$route.path}/ranking`" class="btn">{{
          t('ranking.title')
        }}</RouterLink>
        <RouterLink v-if="project?.can_admin" :to="`${$route.path}/settings`" class="btn">{{
          t('board.settings')
        }}</RouterLink>
      </div>
    </div>
    <p class="lead">{{ t('vote.question') }}</p>
    <p
      v-if="!board.can_vote && board.vote_blocked_reason"
      class="notice"
      data-testid="vote-blocked"
    >
      {{ t(`vote.blocked.${board.vote_blocked_reason}`) }}
    </p>

    <section class="card" aria-labelledby="issues-heading">
      <h2 id="issues-heading">
        {{ t('board.issues') }} <span class="muted">({{ board.issues_count }})</span>
      </h2>
      <div class="field search">
        <label for="issue-q">{{ t('board.searchIssues') }}</label>
        <input id="issue-q" v-model="query" type="search" />
      </div>
      <template v-if="data">
        <div v-if="data.issues.length" data-testid="board-issues">
          <IssueRow v-for="issue in data.issues" :key="issue.id" :issue="issue">
            <button
              v-if="project?.can_admin"
              type="button"
              class="btn btn-small"
              @click="exclude(issue)"
            >
              {{ t('board.exclude') }} <span class="visually-hidden">{{ issue.title }}</span>
            </button>
          </IssueRow>
        </div>
        <p v-else class="muted">{{ t('board.noIssues') }}</p>
        <nav v-if="pages > 1" class="btn-row pager" aria-label="pagination">
          <button type="button" class="btn btn-small" :disabled="page <= 1" @click="page--">
            {{ t('common.previous') }}
          </button>
          <span>{{ t('common.pageOf', { page, pages }) }}</span>
          <button type="button" class="btn btn-small" :disabled="page >= pages" @click="page++">
            {{ t('common.next') }}
          </button>
        </nav>
      </template>
    </section>
  </template>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: var(--space-4);
  flex-wrap: wrap;
}
.lead {
  font-size: var(--font-size-lg);
  color: var(--color-text-muted);
}
.search {
  max-width: 24rem;
}
.pager {
  margin-top: var(--space-4);
  align-items: center;
}
</style>
