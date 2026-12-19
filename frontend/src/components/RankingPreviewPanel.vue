<script setup lang="ts">
import { ref } from 'vue'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import type { RankingPreview } from '@/api/types'

// Shows how the ranking would change with the settings in the form, before
// they are saved: the board's votes replayed with the proposed filter,
// algorithm, parameters and half-life.
const props = defineProps<{ url: string; proposal: () => Record<string, unknown> }>()
const { t } = useI18n()

const result = ref<RankingPreview | null>(null)
const failure = ref<string | null>(null)
const loading = ref(false)

async function run() {
  loading.value = true
  failure.value = null
  try {
    result.value = await api.post<RankingPreview>(props.url, { board: props.proposal() })
  } catch (e) {
    result.value = null
    failure.value =
      e instanceof ApiError ? (e.serverMessage ?? t('common.error')) : t('common.error')
  } finally {
    loading.value = false
  }
}

function rank(value: number | null) {
  return value === null ? '–' : `#${value}`
}
</script>

<template>
  <section class="card" aria-labelledby="ranking-preview-heading">
    <h2 id="ranking-preview-heading">{{ t('board.rankingPreview.title') }}</h2>
    <p class="muted small">{{ t('board.rankingPreview.intro') }}</p>
    <button type="button" class="btn" :disabled="loading" @click="run">
      {{ t('board.rankingPreview.run') }}
    </button>
    <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>
    <div v-if="result" aria-live="polite" data-testid="ranking-preview">
      <p>
        {{
          t('board.rankingPreview.summary', {
            moved: result.moved_count,
            added: result.added_count,
            removed: result.removed_count,
            kept: result.top10_kept,
          })
        }}
      </p>
      <table v-if="result.changes.length" class="table">
        <thead>
          <tr>
            <th scope="col">{{ t('board.rankingPreview.issue') }}</th>
            <th scope="col" class="num">{{ t('board.rankingPreview.now') }}</th>
            <th scope="col" class="num">{{ t('board.rankingPreview.then') }}</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="change in result.changes" :key="change.issue_id">
            <td>
              <a :href="change.issue.html_url" target="_blank" rel="noopener">{{
                change.issue.title
              }}</a>
            </td>
            <td class="num">{{ rank(change.from) }}</td>
            <td class="num">
              {{ rank(change.to) }}
              <span v-if="change.delta" :class="change.delta > 0 ? 'up' : 'down'">
                {{ change.delta > 0 ? `▲${change.delta}` : `▼${-change.delta}` }}
              </span>
            </td>
          </tr>
        </tbody>
      </table>
      <p v-else class="muted">{{ t('board.rankingPreview.unchanged') }}</p>
    </div>
  </section>
</template>

<style scoped>
.small {
  font-size: var(--font-size-sm);
}
.num {
  text-align: right;
  white-space: nowrap;
}
.up {
  color: var(--color-success);
}
.down {
  color: var(--color-danger);
}
</style>
