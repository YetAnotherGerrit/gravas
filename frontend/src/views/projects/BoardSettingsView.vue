<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import { useProjectsStore } from '@/stores/projects'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import {
  emptyFilter,
  emptyWriteback,
  type WritebackSettings,
  type Algorithm,
  type Board,
  type BoardFilter,
  type Facets,
  type Issue,
  type Project,
} from '@/api/types'
import { ALGORITHMS, ALGORITHM_PARAMS } from '@/lib/algorithms'
import { decayHint } from '@/lib/decay'
import BoardHistory from '@/components/BoardHistory.vue'
import BoardIssues from '@/components/BoardIssues.vue'
import RankingPreviewPanel from '@/components/RankingPreviewPanel.vue'
import WritebackSettingsCard from '@/components/WritebackSettings.vue'
import FilterBuilder from '@/components/FilterBuilder.vue'
import FormField from '@/components/FormField.vue'
import IssueRow from '@/components/IssueRow.vue'

// Creates a board (no boardId) or edits one, in the Manage area. The
// settings are grouped in tabs; one save covers all of them.
const props = defineProps<{ slug: string; boardId?: string }>()
const { t } = useI18n()
const router = useRouter()
const projects = useProjectsStore()

type Tab = 'general' | 'issues' | 'ranking' | 'writeback' | 'history'
const tab = ref<Tab>('general')
const tabs = computed<Tab[]>(() =>
  editing.value
    ? ['general', 'issues', 'ranking', 'writeback', 'history']
    : ['general', 'issues', 'ranking'],
)
// Which tab holds each field, to point at errors after a failed save.
const fieldTabs: Record<string, Tab> = {
  name: 'general',
  coverage_k: 'general',
  visibility: 'general',
  filter: 'issues',
  algorithm: 'ranking',
  algo_params: 'ranking',
  decay_half_life_days: 'ranking',
  writeback: 'writeback',
}
const tabsWithErrors = computed(
  () => new Set(Object.keys(errors.value).map((field) => fieldTabs[field] ?? 'general')),
)
const saved = ref(false)

// Arrow keys move between tabs, as in other tab lists.
function onTabKey(event: KeyboardEvent) {
  const step = { ArrowRight: 1, ArrowLeft: -1 }[event.key]
  if (!step) return
  event.preventDefault()
  const list = tabs.value
  const next = list[(list.indexOf(tab.value) + step + list.length) % list.length]!
  tab.value = next
  document.getElementById(`board-tab-${next}`)?.focus()
}
const issuesList = ref<InstanceType<typeof BoardIssues> | null>(null)

const editing = computed(() => props.boardId !== undefined)
const base = computed(() => `/projects/${props.slug}/boards`)
const form = reactive({
  name: '',
  coverage_k: '3',
  algorithm: 'elo' as Algorithm,
  decay_half_life_days: '',
  visibility: 'voters' as Board['visibility'],
})
const algoParams = reactive<Record<string, string>>({})
const paramSpecs = computed(() => ALGORITHM_PARAMS[form.algorithm])
const filter = ref<BoardFilter>(emptyFilter())
const writeback = ref<WritebackSettings>(emptyWriteback())
const writebackRun = ref<{ ranAt: string | null; error: string | null }>({
  ranAt: null,
  error: null,
})
const facets = ref<Facets | null>(null)
const preview = ref<{ count: number; sample: Issue[] } | null>(null)
const excluded = ref<Issue[]>([])
const errors = ref<Record<string, string[]>>({})
const failure = ref<string | null>(null)
const saving = ref(false)
const loaded = ref(false)
// The project's "ask again after" interval, for the half-life hint.
const revoteAfterDays = ref<number | null>(null)
const halfLife = computed(() => Number(form.decay_half_life_days) || null)
const hint = computed(() => decayHint(halfLife.value, revoteAfterDays.value))

async function load() {
  try {
    facets.value = await api.get<Facets>(`/projects/${props.slug}/facets`)
    api
      .get<{ project: Project }>(`/projects/${props.slug}`)
      .then(({ project }) => (revoteAfterDays.value = project.revote_after_days))
      .catch(() => undefined) // the hint is optional
    if (props.boardId) {
      const { board } = await api.get<{ board: Board }>(`${base.value}/${props.boardId}`)
      Object.assign(form, {
        name: board.name,
        coverage_k: String(board.coverage_k),
        algorithm: board.algorithm as Algorithm,
        decay_half_life_days: board.decay_half_life_days ? String(board.decay_half_life_days) : '',
        visibility: board.visibility,
      })
      for (const [key, value] of Object.entries(board.algo_params)) algoParams[key] = String(value)
      filter.value = board.filter
      writeback.value = board.writeback ?? emptyWriteback()
      writebackRun.value = {
        ranAt: board.writeback_ran_at ?? null,
        error: board.writeback_error ?? null,
      }
      await loadExcluded()
    }
    loaded.value = true
  } catch {
    failure.value = t('common.error')
  }
}

async function reverted() {
  loaded.value = false
  for (const key of Object.keys(algoParams)) delete algoParams[key]
  await load()
}

async function loadExcluded() {
  excluded.value = (
    await api.get<{ issues: Issue[] }>(`${base.value}/${props.boardId}/issues?excluded=1`)
  ).issues
}

async function updatePreview() {
  try {
    preview.value = await api.post<{ count: number; sample: Issue[] }>(`${base.value}/preview`, {
      filter: filter.value,
    })
  } catch {
    preview.value = null
  }
}

let debounce: ReturnType<typeof setTimeout> | undefined
watch(
  filter,
  () => {
    clearTimeout(debounce)
    debounce = setTimeout(updatePreview, 300)
  },
  { deep: true },
)

function proposal() {
  const params = Object.fromEntries(
    paramSpecs.value.map((spec) => [spec.key, algoParams[spec.key] ?? '']),
  )
  const board = { ...form, algo_params: params, filter: filter.value }
  return editing.value ? { ...board, writeback: writeback.value } : board
}

async function save() {
  saving.value = true
  errors.value = {}
  failure.value = null
  saved.value = false
  const payload = { board: proposal() }
  try {
    const { board } = editing.value
      ? await api.patch<{ board: Board }>(`${base.value}/${props.boardId}`, payload)
      : await api.post<{ board: Board }>(base.value, payload)
    void projects.refresh()
    if (editing.value) saved.value = true
    else await router.push(`/projects/${props.slug}/manage/boards/${board.id}`)
  } catch (e) {
    if (e instanceof ApiError) {
      errors.value = e.fields
      failure.value = e.serverMessage ?? t('common.error')
      const first = tabs.value.find((name) => tabsWithErrors.value.has(name))
      if (first) tab.value = first
    }
  } finally {
    saving.value = false
  }
}

async function include(issue: Issue) {
  await api.delete(`${base.value}/${props.boardId}/exclusions/${issue.id}`)
  await Promise.all([loadExcluded(), updatePreview(), issuesList.value?.reload()])
}

async function onExcluded() {
  await Promise.all([loadExcluded(), updatePreview()])
}

async function remove() {
  if (!window.confirm(t('board.deleteConfirm', { name: form.name }))) return
  await api.delete(`${base.value}/${props.boardId}`)
  void projects.refresh()
  await router.push(`/projects/${props.slug}/manage`)
}

onMounted(async () => {
  await load()
  await updatePreview()
})
</script>

<template>
  <h1>{{ editing ? form.name || t('board.settings') : t('board.newTitle') }}</h1>
  <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>
  <p v-if="saved" role="status" class="notice success">{{ t('manage.saved') }}</p>

  <div class="tabs" role="tablist" :aria-label="t('board.settings')">
    <button
      v-for="name in tabs"
      :id="`board-tab-${name}`"
      :key="name"
      type="button"
      role="tab"
      :aria-selected="tab === name"
      :aria-controls="`board-panel-${name}`"
      :class="{ on: tab === name }"
      :tabindex="tab === name ? 0 : -1"
      :data-testid="`board-tab-${name}`"
      @click="tab = name"
      @keydown="onTabKey"
    >
      {{ t(`board.tabs.${name}`) }}
      <span v-if="tabsWithErrors.has(name)" class="error-mark">
        <span aria-hidden="true">!</span>
        <span class="visually-hidden">{{ t('board.tabs.hasErrors') }}</span>
      </span>
    </button>
  </div>

  <form v-if="loaded && facets" novalidate @submit.prevent="save">
    <div
      v-show="tab === 'general'"
      id="board-panel-general"
      role="tabpanel"
      aria-labelledby="board-tab-general"
    >
      <section class="card">
        <FormField
          v-model="form.name"
          :label="t('board.name')"
          :help="t('board.nameHelp')"
          :errors="errors.name"
          required
        />
      </section>

      <section class="card" aria-labelledby="voting-heading">
        <h2 id="voting-heading">{{ t('board.voting') }}</h2>
        <FormField
          v-model="form.coverage_k"
          type="number"
          :label="t('board.coverage')"
          :help="t('board.coverageHelp')"
          :errors="errors.coverage_k"
          required
        />

        <div class="field">
          <label for="board-visibility">{{ t('board.visibility') }}</label>
          <select
            id="board-visibility"
            v-model="form.visibility"
            aria-describedby="board-visibility-help"
          >
            <option v-for="v in ['public', 'voters', 'admins']" :key="v" :value="v">
              {{ t(`board.visibilities.${v}`) }}
            </option>
          </select>
          <p id="board-visibility-help" class="help">{{ t('board.visibilityHelp') }}</p>
        </div>
      </section>
    </div>

    <div
      v-show="tab === 'ranking'"
      id="board-panel-ranking"
      role="tabpanel"
      aria-labelledby="board-tab-ranking"
    >
      <section class="card" aria-labelledby="ranking-heading">
        <h2 id="ranking-heading">{{ t('board.rankingSettings') }}</h2>
        <div class="field">
          <label for="board-algorithm">{{ t('board.algorithm') }}</label>
          <select
            id="board-algorithm"
            v-model="form.algorithm"
            aria-describedby="board-algorithm-help"
          >
            <option v-for="algorithm in ALGORITHMS" :key="algorithm" :value="algorithm">
              {{ t(`algorithms.${algorithm}.name`) }}
            </option>
          </select>
          <p id="board-algorithm-help" class="help">{{ t(`algorithms.${form.algorithm}.help`) }}</p>
        </div>
        <FormField
          v-for="spec in paramSpecs"
          :key="`${form.algorithm}-${spec.key}`"
          v-model="algoParams[spec.key]"
          type="number"
          :label="t(`algorithms.params.${spec.key}`)"
          :help="t(`algorithms.params.${spec.key}Help`, { default: spec.default })"
          :placeholder="String(spec.default)"
          :errors="errors.algo_params"
        />
        <FormField
          v-model="form.decay_half_life_days"
          type="number"
          :label="t('board.decay')"
          :help="t('board.decayHelp')"
          :errors="errors.decay_half_life_days"
        />
        <p v-if="hint" class="notice" data-testid="decay-hint" aria-live="polite">
          {{
            hint === 'never'
              ? t('board.decayHintNever', { days: halfLife })
              : t('board.decayHintLater', { days: halfLife, revote: revoteAfterDays })
          }}
          <RouterLink :to="{ name: 'manage-voting', params: { slug } }">{{
            t('board.decayHintLink')
          }}</RouterLink>
        </p>
      </section>

      <RankingPreviewPanel
        v-if="editing"
        :url="`${base}/${boardId}/ranking_preview`"
        :proposal="proposal"
      />
    </div>

    <div
      v-show="tab === 'issues'"
      id="board-panel-issues"
      role="tabpanel"
      aria-labelledby="board-tab-issues"
    >
      <section class="card" aria-labelledby="filter-heading">
        <h2 id="filter-heading">{{ t('board.filter.title') }}</h2>
        <p v-if="errors.filter" class="notice danger">{{ errors.filter.join(', ') }}</p>
        <FilterBuilder v-model="filter" :facets="facets" />

        <div class="preview" aria-live="polite">
          <p v-if="preview" class="count" data-testid="preview-count">
            {{ t('board.matchCount', { count: preview.count }) }}
          </p>
          <p class="muted small">{{ t('board.previewHelp') }}</p>
          <template v-if="preview?.sample.length">
            <h3>{{ t('board.sample') }}</h3>
            <IssueRow v-for="issue in preview.sample" :key="issue.id" :issue="issue" />
          </template>
        </div>
      </section>

      <section v-if="editing" class="card" aria-labelledby="excluded-heading">
        <h2 id="excluded-heading">{{ t('board.excluded') }}</h2>
        <p class="muted small">{{ t('board.excludeHelp') }}</p>
        <IssueRow v-for="issue in excluded" :key="issue.id" :issue="issue">
          <button type="button" class="btn btn-small" @click="include(issue)">
            {{ t('board.include') }} <span class="visually-hidden">{{ issue.title }}</span>
          </button>
        </IssueRow>
        <p v-if="!excluded.length" class="muted">{{ t('board.noExcluded') }}</p>
      </section>

      <section v-if="editing" class="card" aria-labelledby="board-issues-heading">
        <h2 id="board-issues-heading">{{ t('board.issues') }}</h2>
        <p class="muted small">{{ t('board.issuesHelp') }}</p>
        <BoardIssues
          ref="issuesList"
          :url="`${base}/${boardId}`"
          excludable
          @excluded="onExcluded"
        />
      </section>
    </div>

    <div
      v-if="editing"
      v-show="tab === 'writeback'"
      id="board-panel-writeback"
      role="tabpanel"
      aria-labelledby="board-tab-writeback"
    >
      <WritebackSettingsCard
        v-if="editing"
        v-model="writeback"
        :url="`${base}/${boardId}`"
        :board-name="form.name"
        :ran-at="writebackRun.ranAt"
        :error="writebackRun.error"
        :errors="errors.writeback"
      />
    </div>

    <div v-show="tab !== 'history'" class="btn-row actions">
      <button type="submit" class="btn btn-primary" :disabled="saving">
        {{ editing ? t('board.save') : t('board.create') }}
      </button>
      <button v-if="editing" type="button" class="btn btn-danger" @click="remove">
        {{ t('board.delete') }}
      </button>
    </div>
  </form>
  <div
    v-if="editing && loaded"
    v-show="tab === 'history'"
    id="board-panel-history"
    role="tabpanel"
    aria-labelledby="board-tab-history"
  >
    <BoardHistory :url="`${base}/${boardId}`" @reverted="reverted" />
  </div>
</template>

<style scoped>
.preview {
  border-top: 1px solid var(--color-border-subtle);
  padding-top: var(--space-4);
}
.count {
  font-size: var(--font-size-lg);
  font-weight: 600;
  margin: 0;
}
.small {
  font-size: var(--font-size-sm);
}
.tabs {
  display: flex;
  flex-wrap: wrap;
  gap: var(--space-1);
  border-bottom: 1px solid var(--color-border-subtle);
  margin-bottom: var(--space-6);
}
.tabs button {
  min-height: 2.75rem;
  padding: var(--space-2) var(--space-3);
  border: 0;
  border-bottom: 3px solid transparent;
  margin-bottom: -1px;
  background: transparent;
  color: var(--color-text-muted);
  cursor: pointer;
}
.tabs button.on {
  color: var(--color-text);
  font-weight: 600;
  border-bottom-color: var(--color-accent);
}
.error-mark {
  color: var(--color-danger);
  font-weight: 700;
}
.actions {
  justify-content: space-between;
}
</style>
