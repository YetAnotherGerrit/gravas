<script setup lang="ts">
import { onMounted } from 'vue'
import { useI18n } from 'vue-i18n'

import { useMetaStore } from '@/stores/meta'

const { t } = useI18n()
const metaStore = useMetaStore()

// Fresh numbers every time the tab is opened.
onMounted(() => void metaStore.load())
</script>

<template>
  <section class="card" aria-labelledby="status-heading">
    <h2 id="status-heading">{{ t('admin.statusTitle') }}</h2>
    <p v-if="metaStore.loading && !metaStore.meta" role="status">
      {{ t('admin.statusLoading') }}
    </p>
    <p v-else-if="metaStore.failed" role="alert" class="danger">{{ t('admin.statusError') }}</p>
    <dl v-else-if="metaStore.meta">
      <dt>{{ t('admin.version') }}</dt>
      <dd data-testid="version">{{ metaStore.meta.version }}</dd>
      <dt>{{ t('admin.database') }}</dt>
      <dd data-testid="database" :class="metaStore.meta.database === 'ok' ? 'success' : 'danger'">
        {{ metaStore.meta.database === 'ok' ? t('admin.ok') : t('admin.unavailable') }}
      </dd>
    </dl>
    <button
      type="button"
      class="btn btn-small"
      :disabled="metaStore.loading"
      @click="metaStore.load()"
    >
      {{ t('admin.refresh') }}
    </button>
  </section>
</template>

<style scoped>
dl {
  display: grid;
  grid-template-columns: max-content 1fr;
  gap: var(--space-2) var(--space-6);
  margin: 0 0 var(--space-4);
}
dt {
  color: var(--color-text-muted);
}
dd {
  margin: 0;
  font-weight: 600;
}
.success {
  color: var(--color-success);
}
.danger {
  color: var(--color-danger);
}
</style>
