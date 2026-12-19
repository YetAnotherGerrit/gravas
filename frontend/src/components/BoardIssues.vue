<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'

import { api } from '@/api/client'
import type { Board, Issue } from '@/api/types'
import IssueRow from '@/components/IssueRow.vue'

// A board's issues, searchable and paged. In the Manage area each issue can
// be excluded from the board.
const props = defineProps<{ url: string; excludable?: boolean }>()
const emit = defineEmits<{ excluded: [board: Board] }>()
const { t } = useI18n()

interface IssuesPage {
  issues: Issue[]
  page: number
  per_page: number
  total: number
}

const data = ref<IssuesPage | null>(null)
const page = ref(1)
const query = ref('')
const failure = ref(false)
const pages = computed(() =>
  data.value ? Math.max(1, Math.ceil(data.value.total / data.value.per_page)) : 1,
)

async function load() {
  const params = new URLSearchParams({ page: String(page.value) })
  if (query.value) params.set('q', query.value)
  try {
    data.value = await api.get<IssuesPage>(`${props.url}/issues?${params}`)
    failure.value = false
  } catch {
    failure.value = true
  }
}

async function exclude(issue: Issue) {
  const { board } = await api.post<{ board: Board }>(`${props.url}/exclusions`, {
    issue_id: issue.id,
  })
  emit('excluded', board)
  await load()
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

defineExpose({ reload: load })
</script>

<template>
  <div class="field search">
    <label for="issue-q">{{ t('board.searchIssues') }}</label>
    <input id="issue-q" v-model="query" type="search" />
  </div>
  <p v-if="failure" role="alert" class="notice danger">{{ t('common.error') }}</p>
  <template v-if="data">
    <div v-if="data.issues.length" data-testid="board-issues">
      <IssueRow v-for="issue in data.issues" :key="issue.id" :issue="issue">
        <button v-if="excludable" type="button" class="btn btn-small" @click="exclude(issue)">
          {{ t('board.exclude') }} <span class="visually-hidden">{{ issue.title }}</span>
        </button>
      </IssueRow>
    </div>
    <p v-else class="muted">{{ t('board.noIssues') }}</p>
    <nav v-if="pages > 1" class="btn-row pager" :aria-label="t('common.pagination')">
      <button type="button" class="btn btn-small" :disabled="page <= 1" @click="page--">
        {{ t('common.previous') }}
      </button>
      <span>{{ t('common.pageOf', { page, pages }) }}</span>
      <button type="button" class="btn btn-small" :disabled="page >= pages" @click="page++">
        {{ t('common.next') }}
      </button>
    </nav>
  </template>
</template>

<style scoped>
.search {
  max-width: 24rem;
}
.pager {
  margin-top: var(--space-4);
  align-items: center;
}
</style>
