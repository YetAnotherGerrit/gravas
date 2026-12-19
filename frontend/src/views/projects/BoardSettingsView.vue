<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import { emptyFilter, type Board, type BoardFilter, type Facets, type Issue } from '@/api/types'
import FilterBuilder from '@/components/FilterBuilder.vue'
import FormField from '@/components/FormField.vue'
import IssueRow from '@/components/IssueRow.vue'

// Creates a board (no boardId) or edits one.
const props = defineProps<{ slug: string; boardId?: string }>()
const { t } = useI18n()
const router = useRouter()

const editing = computed(() => props.boardId !== undefined)
const base = computed(() => `/projects/${props.slug}/boards`)
const form = reactive({
  name: '',
  prompt: t('board.promptDefault'),
  criterion_key: '',
  coverage_k: '3',
  revote_after_days: '',
})
const filter = ref<BoardFilter>(emptyFilter())
const facets = ref<Facets | null>(null)
const preview = ref<{ count: number; sample: Issue[] } | null>(null)
const excluded = ref<Issue[]>([])
const errors = ref<Record<string, string[]>>({})
const failure = ref<string | null>(null)
const saving = ref(false)
const loaded = ref(false)

async function load() {
  try {
    facets.value = await api.get<Facets>(`/projects/${props.slug}/facets`)
    if (props.boardId) {
      const { board } = await api.get<{ board: Board }>(`${base.value}/${props.boardId}`)
      Object.assign(form, {
        name: board.name,
        prompt: board.prompt,
        criterion_key: board.criterion_key,
        coverage_k: String(board.coverage_k),
        revote_after_days: board.revote_after_days ? String(board.revote_after_days) : '',
      })
      filter.value = board.filter
      await loadExcluded()
    }
    loaded.value = true
  } catch {
    failure.value = t('common.error')
  }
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

async function save() {
  saving.value = true
  errors.value = {}
  failure.value = null
  const payload = { board: { ...form, filter: filter.value } }
  try {
    const { board } = editing.value
      ? await api.patch<{ board: Board }>(`${base.value}/${props.boardId}`, payload)
      : await api.post<{ board: Board }>(base.value, payload)
    await router.push(`/projects/${props.slug}/boards/${board.id}`)
  } catch (e) {
    if (e instanceof ApiError) {
      errors.value = e.fields
      failure.value = e.serverMessage ?? t('common.error')
    }
  } finally {
    saving.value = false
  }
}

async function include(issue: Issue) {
  await api.delete(`${base.value}/${props.boardId}/exclusions/${issue.id}`)
  await Promise.all([loadExcluded(), updatePreview()])
}

async function remove() {
  if (!window.confirm(t('board.deleteConfirm', { name: form.name }))) return
  await api.delete(`${base.value}/${props.boardId}`)
  await router.push(`/projects/${props.slug}`)
}

onMounted(async () => {
  await load()
  await updatePreview()
})
</script>

<template>
  <p>
    <RouterLink :to="boardId ? `/projects/${slug}/boards/${boardId}` : `/projects/${slug}`"
      >← {{ t('common.cancel') }}</RouterLink
    >
  </p>
  <h1>{{ editing ? t('board.settings') : t('board.newTitle') }}</h1>
  <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>

  <form v-if="loaded && facets" novalidate @submit.prevent="save">
    <section class="card">
      <FormField v-model="form.name" :label="t('board.name')" :errors="errors.name" required />
      <FormField
        v-model="form.prompt"
        :label="t('board.prompt')"
        :help="t('board.promptHelp')"
        :errors="errors.prompt"
        required
      />
      <FormField
        v-model="form.criterion_key"
        :label="t('board.criterion')"
        :help="t('board.criterionHelp')"
        :errors="errors.criterion_key"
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
      <FormField
        v-model="form.revote_after_days"
        type="number"
        :label="t('board.revoteAfter')"
        :help="t('board.revoteAfterHelp')"
        :errors="errors.revote_after_days"
      />
    </section>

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

    <div class="btn-row actions">
      <button type="submit" class="btn btn-primary" :disabled="saving">
        {{ editing ? t('board.save') : t('board.create') }}
      </button>
      <button v-if="editing" type="button" class="btn btn-danger" @click="remove">
        {{ t('board.delete') }}
      </button>
    </div>
  </form>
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
.actions {
  justify-content: space-between;
}
</style>
