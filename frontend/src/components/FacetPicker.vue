<script setup lang="ts">
import { computed, ref, useId } from 'vue'
import { useI18n } from 'vue-i18n'

import type { Facet } from '@/api/types'

// A filterable list of checkboxes. `noneLabel` adds an entry for "" (e.g.
// "No milestone"). Selected values that no longer occur stay visible.
const props = withDefaults(
  defineProps<{ legend: string; options: Facet[]; noneLabel?: string; swatches?: boolean }>(),
  { noneLabel: undefined, swatches: false },
)
const model = defineModel<string[]>({ required: true })
const { t } = useI18n()
const id = useId()
const query = ref('')

const all = computed<Facet[]>(() => {
  const known = new Set(props.options.map((o) => o.name))
  const missing = model.value
    .filter((v) => v !== '' && !known.has(v))
    .map((name) => ({ name, count: 0 }))
  return [...missing, ...props.options]
})
const visible = computed(() => {
  const q = query.value.trim().toLowerCase()
  const list = q ? all.value.filter((o) => o.name.toLowerCase().includes(q)) : all.value
  return list.slice(0, 200)
})

function toggle(value: string, checked: boolean) {
  model.value = checked ? [...model.value, value] : model.value.filter((v) => v !== value)
}
</script>

<template>
  <fieldset class="facet-picker">
    <legend>
      {{ legend }}
      <span v-if="model.length" class="muted count">{{
        t('board.filter.selected', { count: model.length })
      }}</span>
    </legend>
    <label v-if="all.length > 8" class="visually-hidden" :for="`${id}-q`">{{
      t('board.filter.filterValues')
    }}</label>
    <input
      v-if="all.length > 8"
      :id="`${id}-q`"
      v-model="query"
      type="search"
      class="filter-input"
      :placeholder="t('board.filter.filterValues')"
    />
    <div class="options">
      <label v-if="noneLabel" class="option">
        <input
          type="checkbox"
          :checked="model.includes('')"
          @change="toggle('', ($event.target as HTMLInputElement).checked)"
        />
        <em>{{ noneLabel }}</em>
      </label>
      <label v-for="option in visible" :key="option.name" class="option">
        <input
          type="checkbox"
          :checked="model.includes(option.name)"
          @change="toggle(option.name, ($event.target as HTMLInputElement).checked)"
        />
        <span
          v-if="swatches && option.color"
          class="swatch"
          :style="{ backgroundColor: option.color }"
          aria-hidden="true"
        />
        <span class="name">{{ option.name }}</span>
        <span class="muted">{{ option.count }}</span>
      </label>
      <p v-if="!all.length && !noneLabel" class="muted">{{ t('board.filter.noValues') }}</p>
    </div>
  </fieldset>
</template>

<style scoped>
.facet-picker {
  border: 1px solid var(--color-border-subtle);
  border-radius: var(--radius-md);
  padding: var(--space-3);
  margin: 0 0 var(--space-4);
  min-width: 0;
}
legend {
  font-weight: 600;
  padding: 0 var(--space-1);
}
.count {
  font-weight: 400;
  font-size: var(--font-size-sm);
}
.filter-input {
  width: 100%;
  margin-bottom: var(--space-2);
  padding: var(--space-1) var(--space-2);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-sm);
  background: var(--color-bg);
}
.options {
  max-height: 14rem;
  overflow-y: auto;
  display: grid;
  gap: var(--space-1);
}
.option {
  display: flex;
  align-items: center;
  gap: var(--space-2);
}
.name {
  flex: 1;
  overflow-wrap: anywhere;
}
.swatch {
  width: 0.8rem;
  height: 0.8rem;
  border-radius: 50%;
  flex: none;
  border: 1px solid var(--color-border-subtle);
}
</style>
