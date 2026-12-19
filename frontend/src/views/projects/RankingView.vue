<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { RouterLink, useRoute, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import type { RankingResponse } from '@/api/types'
import IssueTypeBadge from '@/components/IssueTypeBadge.vue'
import LabelChip from '@/components/LabelChip.vue'
import { formatDateTime } from '@/lib/format'
import { useSessionStore } from '@/stores/session'

const props = defineProps<{ slug: string; boardId: string }>()
const { t } = useI18n()
const route = useRoute()
const router = useRouter()
const session = useSessionStore()

const data = ref<RankingResponse | null>(null)
const page = ref(1)
const query = ref('')
const failure = ref<string | null>(null)
const base = computed(() => `/projects/${props.slug}/boards/${props.boardId}`)
const pages = computed(() =>
  data.value ? Math.max(1, Math.ceil(data.value.total / data.value.per_page)) : 1,
)

async function load() {
  const params = new URLSearchParams({ page: String(page.value) })
  if (query.value) params.set('q', query.value)
  try {
    data.value = await api.get<RankingResponse>(`${base.value}/ranking?${params}`)
    failure.value = null
  } catch (e) {
    if (e instanceof ApiError && e.status === 401) {
      await router.replace({ name: 'login', query: { return_to: route.fullPath } })
    } else if (e instanceof ApiError && e.status === 404) {
      failure.value = t('ranking.notFound')
    } else {
      failure.value = t('common.error')
    }
  }
}

let debounce: ReturnType<typeof setTimeout> | undefined
watch(query, () => {
  clearTimeout(debounce)
  debounce = setTimeout(() => {
    page.value = 1
    void load()
  }, 250)
})
watch(page, load)
onMounted(load)
</script>

<template>
  <p v-if="data && session.isLoggedIn">
    <RouterLink :to="`/projects/${slug}/boards/${boardId}`">← {{ data.board.name }}</RouterLink>
  </p>
  <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>

  <template v-if="data">
    <div class="head">
      <div>
        <p class="muted project">{{ data.project.name }}</p>
        <h1>{{ t('ranking.heading', { board: data.board.name }) }}</h1>
        <p class="lead">{{ t('vote.question') }}</p>
      </div>
      <RouterLink
        v-if="data.board.can_vote"
        :to="`/projects/${slug}/boards/${boardId}/vote`"
        class="btn btn-primary"
        >{{ t('vote.start') }}</RouterLink
      >
    </div>

    <p v-if="data.snapshot" class="muted meta" data-testid="ranking-meta">
      {{
        t('ranking.meta', {
          votes: data.snapshot.votes_count,
          confidence: Math.round(data.snapshot.confidence * 100),
          algorithm: t(`algorithms.${data.snapshot.algorithm}.name`),
          time: formatDateTime(data.snapshot.computed_at),
        })
      }}
      <span v-if="data.pending"> · {{ t('ranking.pending') }}</span>
    </p>

    <section class="card" aria-labelledby="ranking-heading">
      <h2 id="ranking-heading" class="visually-hidden">{{ t('ranking.title') }}</h2>
      <div class="field search">
        <label for="ranking-q">{{ t('board.searchIssues') }}</label>
        <input id="ranking-q" v-model="query" type="search" />
      </div>

      <p v-if="!data.snapshot" class="muted">{{ t('ranking.empty') }}</p>
      <table v-else-if="data.ranking.length" class="ranking" data-testid="ranking-table">
        <thead>
          <tr>
            <th scope="col" class="num">{{ t('ranking.rank') }}</th>
            <th scope="col">{{ t('ranking.issue') }}</th>
            <th scope="col" class="num">{{ t('ranking.score') }}</th>
            <th scope="col" class="num">{{ t('ranking.matches') }}</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="entry in data.ranking" :key="entry.issue.id">
            <td class="num rank">{{ entry.rank }}</td>
            <td>
              <a :href="entry.issue.html_url" target="_blank" rel="noopener noreferrer">{{
                entry.issue.title
              }}</a>
              <span class="muted ref">{{ entry.issue.repository }}#{{ entry.issue.number }}</span>
              <span v-if="entry.matches === 0" class="badge">{{ t('ranking.new') }}</span>
              <div v-if="entry.issue.issue_type || entry.issue.labels.length" class="labels">
                <IssueTypeBadge
                  v-if="entry.issue.issue_type"
                  :type="entry.issue.issue_type"
                  :color="entry.issue.issue_type_color"
                />
                <LabelChip
                  v-for="label in entry.issue.labels"
                  :key="label.name"
                  :name="label.name"
                  :color="label.color"
                />
              </div>
            </td>
            <td class="num">
              {{ Math.round(entry.score) }}
              <span class="muted small" :title="t('ranking.uncertaintyHelp')"
                >±{{ Math.round(entry.uncertainty) }}</span
              >
            </td>
            <td class="num">{{ entry.matches }}</td>
          </tr>
        </tbody>
      </table>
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
    </section>
  </template>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  gap: var(--space-4);
  flex-wrap: wrap;
}
.project {
  margin: 0;
}
.lead {
  font-size: var(--font-size-lg);
  color: var(--color-text-muted);
}
.meta {
  font-size: var(--font-size-sm);
}
.search {
  max-width: 24rem;
}
.ranking {
  width: 100%;
  border-collapse: collapse;
}
.ranking th,
.ranking td {
  padding: var(--space-2) var(--space-3);
  border-bottom: 1px solid var(--color-border-subtle);
  text-align: left;
  vertical-align: top;
}
.ranking th {
  font-size: var(--font-size-sm);
  color: var(--color-text-muted);
}
.num {
  text-align: right !important;
  white-space: nowrap;
}
.rank {
  font-weight: 700;
}
.ref,
.small {
  font-size: var(--font-size-sm);
  margin-left: var(--space-2);
}
.labels {
  display: flex;
  flex-wrap: wrap;
  gap: var(--space-1);
  margin-top: var(--space-1);
}
.pager {
  margin-top: var(--space-4);
  align-items: center;
}
</style>
