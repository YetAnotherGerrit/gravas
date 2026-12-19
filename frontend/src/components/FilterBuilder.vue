<script setup lang="ts">
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'

import type { BoardFilter, Facets } from '@/api/types'
import FacetPicker from '@/components/FacetPicker.vue'

const props = defineProps<{ facets: Facets }>()
const filter = defineModel<BoardFilter>({ required: true })
const { t } = useI18n()

const repositoryOptions = computed(() =>
  props.facets.repositories.map((r) => ({ name: String(r.id), label: r.full_path })),
)
const selectedRepos = computed({
  get: () => filter.value.repository_ids.map(String),
  set: (ids: string[]) => (filter.value = { ...filter.value, repository_ids: ids.map(Number) }),
})

function list<K extends 'issue_types' | 'milestones' | 'assignees'>(key: K) {
  return computed({
    get: () => filter.value[key],
    set: (values: string[]) => (filter.value = { ...filter.value, [key]: values }),
  })
}
const issueTypes = list('issue_types')
const milestones = list('milestones')
const assignees = list('assignees')

function labels(key: 'include' | 'exclude') {
  return computed({
    get: () => filter.value.labels[key],
    set: (values: string[]) =>
      (filter.value = { ...filter.value, labels: { ...filter.value.labels, [key]: values } }),
  })
}
const includeLabels = labels('include')
const excludeLabels = labels('exclude')
const match = computed({
  get: () => filter.value.labels.match,
  set: (m: 'any' | 'all') =>
    (filter.value = { ...filter.value, labels: { ...filter.value.labels, match: m } }),
})

function toggleState(state: 'open' | 'closed', on: boolean) {
  const states = on
    ? [...new Set([...filter.value.states, state])]
    : filter.value.states.filter((s) => s !== state)
  filter.value = { ...filter.value, states }
}
</script>

<template>
  <div class="filter-builder">
    <fieldset v-if="repositoryOptions.length > 1" class="group">
      <legend>{{ t('board.filter.repositories') }}</legend>
      <p class="muted small">{{ t('board.filter.allRepositories') }}</p>
      <label v-for="repo in repositoryOptions" :key="repo.name" class="option">
        <input v-model="selectedRepos" type="checkbox" :value="repo.name" />
        {{ repo.label }}
      </label>
    </fieldset>

    <div class="columns">
      <div>
        <FacetPicker
          v-model="includeLabels"
          :legend="t('board.filter.labelsInclude')"
          :options="facets.labels"
          swatches
        />
        <fieldset class="group" :disabled="includeLabels.length < 2">
          <legend>{{ t('board.filter.match') }}</legend>
          <label class="option"
            ><input v-model="match" type="radio" value="any" />
            {{ t('board.filter.matchAny') }}</label
          >
          <label class="option"
            ><input v-model="match" type="radio" value="all" />
            {{ t('board.filter.matchAll') }}</label
          >
        </fieldset>
      </div>
      <FacetPicker
        v-model="excludeLabels"
        :legend="t('board.filter.labelsExclude')"
        :options="facets.labels"
        swatches
      />
      <FacetPicker
        v-model="issueTypes"
        :legend="t('board.filter.issueTypes')"
        :options="facets.issue_types"
        swatches
      />
      <FacetPicker
        v-model="milestones"
        :legend="t('board.filter.milestones')"
        :options="facets.milestones"
        :none-label="t('board.filter.noMilestone')"
      />
      <FacetPicker
        v-model="assignees"
        :legend="t('board.filter.assignees')"
        :options="facets.assignees"
        :none-label="t('board.filter.unassigned')"
      />
      <fieldset class="group">
        <legend>{{ t('board.filter.states') }}</legend>
        <label class="option">
          <input
            type="checkbox"
            :checked="filter.states.includes('open')"
            @change="toggleState('open', ($event.target as HTMLInputElement).checked)"
          />
          {{ t('board.filter.open') }}
        </label>
        <label class="option">
          <input
            type="checkbox"
            :checked="filter.states.includes('closed')"
            @change="toggleState('closed', ($event.target as HTMLInputElement).checked)"
          />
          {{ t('board.filter.closed') }}
        </label>
      </fieldset>
    </div>
  </div>
</template>

<style scoped>
.columns {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(16rem, 1fr));
  gap: 0 var(--space-4);
}
.group {
  border: 1px solid var(--color-border-subtle);
  border-radius: var(--radius-md);
  padding: var(--space-3);
  margin: 0 0 var(--space-4);
}
.group legend {
  font-weight: 600;
  padding: 0 var(--space-1);
}
.option {
  display: flex;
  gap: var(--space-2);
  align-items: center;
}
.small {
  font-size: var(--font-size-sm);
  margin: 0 0 var(--space-2);
}
</style>
