<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'

import { api } from '@/api/client'
import type { WritebackOptions, WritebackSettings } from '@/api/types'
import { formatDateTime } from '@/lib/format'

// Write-back of a board's ranking to the forge: rank-bucket labels and
// issue fields for rank and rating. Edited with the rest of the board form;
// "Write now" runs it right away.
const props = defineProps<{
  url: string
  boardName: string
  ranAt: string | null
  error: string | null
  errors?: string[]
}>()
const settings = defineModel<WritebackSettings>({ required: true })
const { t } = useI18n()

const options = ref<WritebackOptions | null>(null)
const optionsFailed = ref(false)
const started = ref(false)
const SUGGESTED_TOPS = [10, 25, 50, 100]

const fieldNames = computed(() => {
  const names = (options.value?.number_fields ?? []).map((field) => field.name)
  for (const current of [settings.value.rank_field, settings.value.rating_field])
    if (current && !names.includes(current)) names.push(current)
  return names
})
const blocked = computed(() =>
  (options.value?.repositories ?? []).filter((repo) => !repo.labels || repo.error),
)

function suggestedName(top: number | string) {
  return t('writeback.suggestedName', { board: props.boardName, top })
}

function addBucket() {
  const used = settings.value.labels.map((bucket) => Number(bucket.top))
  const top = SUGGESTED_TOPS.find((value) => !used.includes(value)) ?? Math.max(0, ...used) + 10
  settings.value.labels.push({ top, name: suggestedName(top) })
}

// Keeps a suggested name in step with its bucket size until it is edited.
function setTop(index: number, value: string) {
  const bucket = settings.value.labels[index]!
  const following = bucket.name === suggestedName(bucket.top)
  bucket.top = value
  if (following) bucket.name = suggestedName(value)
}

function removeBucket(index: number) {
  settings.value.labels.splice(index, 1)
}

function setField(key: 'rank_field' | 'rating_field', value: string) {
  settings.value[key] = value || null
}

async function writeNow() {
  await api.post(`${props.url}/writeback`)
  started.value = true
}

onMounted(async () => {
  try {
    options.value = await api.get<WritebackOptions>(`${props.url}/writeback_options`)
  } catch {
    optionsFailed.value = true
  }
})
</script>

<template>
  <section class="card" aria-labelledby="writeback-heading">
    <h2 id="writeback-heading">{{ t('writeback.title') }}</h2>
    <p class="muted small">{{ t('writeback.intro') }}</p>
    <p v-if="errors?.length" class="notice danger">{{ errors.join(', ') }}</p>

    <label class="check">
      <input v-model="settings.enabled" type="checkbox" />
      {{ t('writeback.enabled') }}
    </label>

    <div class="field">
      <label for="writeback-cadence">{{ t('writeback.cadence') }}</label>
      <select id="writeback-cadence" v-model="settings.cadence">
        <option v-for="c in ['hourly', 'daily', 'weekly']" :key="c" :value="c">
          {{ t(`writeback.cadences.${c}`) }}
        </option>
      </select>
      <p class="help">{{ t('writeback.cadenceHelp') }}</p>
    </div>

    <h3>{{ t('writeback.labels') }}</h3>
    <p class="muted small">{{ t('writeback.labelsHelp') }}</p>
    <table v-if="settings.labels.length" class="table buckets" data-testid="buckets">
      <thead>
        <tr>
          <th scope="col">{{ t('writeback.top') }}</th>
          <th scope="col">{{ t('writeback.labelName') }}</th>
          <th scope="col">
            <span class="visually-hidden">{{ t('writeback.remove') }}</span>
          </th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="(bucket, index) in settings.labels" :key="index">
          <td>
            <input
              :value="bucket.top"
              type="number"
              min="1"
              class="top"
              :aria-label="t('writeback.top')"
              @input="setTop(index, ($event.target as HTMLInputElement).value)"
            />
          </td>
          <td>
            <input
              v-model="bucket.name"
              type="text"
              maxlength="50"
              :aria-label="t('writeback.labelName')"
            />
          </td>
          <td>
            <button type="button" class="btn btn-small" @click="removeBucket(index)">
              {{ t('writeback.remove') }}
              <span class="visually-hidden">{{ bucket.name }}</span>
            </button>
          </td>
        </tr>
      </tbody>
    </table>
    <button type="button" class="btn btn-small" @click="addBucket">
      {{ t('writeback.addBucket') }}
    </button>

    <h3>{{ t('writeback.fields') }}</h3>
    <p class="muted small">{{ t('writeback.fieldsHelp') }}</p>
    <div class="fields">
      <div v-for="key in ['rank_field', 'rating_field'] as const" :key="key" class="field">
        <label :for="`writeback-${key}`">{{ t(`writeback.${key}`) }}</label>
        <select
          :id="`writeback-${key}`"
          :value="settings[key] ?? ''"
          @change="setField(key, ($event.target as HTMLSelectElement).value)"
        >
          <option value="">{{ t('writeback.noField') }}</option>
          <option v-for="name in fieldNames" :key="name" :value="name">{{ name }}</option>
        </select>
      </div>
    </div>
    <p v-if="options && !options.number_fields.length" class="muted small">
      {{ t('writeback.noFields') }}
    </p>
    <p v-if="optionsFailed" class="notice">{{ t('writeback.optionsFailed') }}</p>
    <ul v-if="blocked.length" class="notice small plain">
      <li v-for="repo in blocked" :key="repo.full_path">
        {{ repo.full_path }}:
        {{ repo.error ?? t(`writeback.reasons.${repo.reason ?? 'unsupported'}`) }}
      </li>
    </ul>

    <div class="status">
      <p class="muted small" data-testid="writeback-status">
        {{
          ranAt ? t('writeback.lastRun', { when: formatDateTime(ranAt) }) : t('writeback.neverRun')
        }}
      </p>
      <pre v-if="error" class="notice danger small problems">{{ error }}</pre>
      <button type="button" class="btn btn-small" :disabled="!settings.enabled" @click="writeNow">
        {{ t('writeback.writeNow') }}
      </button>
      <p v-if="started" role="status" class="muted small">{{ t('writeback.started') }}</p>
    </div>
  </section>
</template>

<style scoped>
.small {
  font-size: var(--font-size-sm);
}
.check {
  display: flex;
  gap: var(--space-2);
  align-items: center;
  margin-bottom: var(--space-4);
  font-weight: 600;
}
.buckets input.top {
  width: 6rem;
}
.buckets input {
  width: 100%;
}
.fields {
  display: flex;
  flex-wrap: wrap;
  gap: var(--space-4);
}
.plain {
  list-style: none;
  padding-left: var(--space-3);
}
.status {
  border-top: 1px solid var(--color-border-subtle);
  margin-top: var(--space-4);
  padding-top: var(--space-3);
}
.problems {
  white-space: pre-wrap;
  font-family: inherit;
}
</style>
