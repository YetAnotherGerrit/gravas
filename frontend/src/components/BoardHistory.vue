<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'

import { api } from '@/api/client'
import type { BoardVersion } from '@/api/types'
import { formatDateTime } from '@/lib/format'

// Every saved change of a board's settings, newest first; an older version
// can be restored, which itself becomes a new version.
const props = defineProps<{ url: string }>()
const emit = defineEmits<{ reverted: [] }>()
const { t } = useI18n()

const versions = ref<BoardVersion[]>([])

async function load() {
  try {
    versions.value = (await api.get<{ versions: BoardVersion[] }>(`${props.url}/versions`)).versions
  } catch {
    versions.value = [] // the history is secondary to the settings form
  }
}

async function revert(version: BoardVersion) {
  if (!window.confirm(t('board.history.revertConfirm', { number: version.number }))) return
  await api.post(`${props.url}/versions/${version.number}/revert`)
  await load()
  emit('reverted')
}

onMounted(load)
defineExpose({ load })
</script>

<template>
  <section class="card" aria-labelledby="history-heading">
    <h2 id="history-heading">{{ t('board.history.title') }}</h2>
    <ol class="plain" data-testid="history">
      <li v-for="(version, index) in versions" :key="version.number" class="version">
        <div>
          <strong>{{ t('board.history.version', { number: version.number }) }}</strong>
          <span class="muted">
            · {{ formatDateTime(version.created_at) }}
            <template v-if="version.created_by"> · {{ version.created_by }}</template>
          </span>
          <br />
          <span class="small">
            <template v-if="version.reverted_from">
              {{ t('board.history.revertedFrom', { number: version.reverted_from }) }}
            </template>
            <template v-else-if="version.changed_keys.length">
              {{ version.changed_keys.map((key) => t(`board.history.keys.${key}`)).join(', ') }}
            </template>
            <template v-else>{{ t('board.history.created') }}</template>
          </span>
        </div>
        <span v-if="index === 0" class="muted small">{{ t('board.history.current') }}</span>
        <button v-else type="button" class="btn btn-small" @click="revert(version)">
          {{ t('board.history.revert') }}
          <span class="visually-hidden">{{
            t('board.history.version', { number: version.number })
          }}</span>
        </button>
      </li>
    </ol>
  </section>
</template>

<style scoped>
.plain {
  list-style: none;
  padding: 0;
  margin: 0;
}
.version {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: var(--space-3);
  padding: var(--space-2) 0;
  border-bottom: 1px solid var(--color-border-subtle);
}
.small {
  font-size: var(--font-size-sm);
}
</style>
