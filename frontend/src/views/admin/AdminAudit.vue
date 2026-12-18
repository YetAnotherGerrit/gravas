<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'

import { api } from '@/api/client'
import type { AuditEvent } from '@/api/types'
import { formatDateTime } from '@/lib/format'

const PAGE = 100
const { t } = useI18n()
const events = ref<AuditEvent[]>([])
const more = ref(false)
const failure = ref(false)

async function load(before?: number) {
  try {
    const query = before ? `?before=${before}` : ''
    const response = await api.get<{ audit_events: AuditEvent[] }>(`/admin/audit_events${query}`)
    events.value.push(...response.audit_events)
    more.value = response.audit_events.length === PAGE
  } catch {
    failure.value = true
  }
}

function details(event: AuditEvent): string {
  return Object.entries(event.data)
    .map(([k, v]) => `${k}: ${Array.isArray(v) ? v.join(', ') : String(v)}`)
    .join(' · ')
}

onMounted(() => load())
</script>

<template>
  <p class="muted">{{ t('admin.auditIntro') }}</p>
  <p v-if="failure" role="alert" class="notice danger">{{ t('common.error') }}</p>
  <div class="table-wrap">
    <table>
      <thead>
        <tr>
          <th scope="col">{{ t('admin.when') }}</th>
          <th scope="col">{{ t('admin.action') }}</th>
          <th scope="col">{{ t('admin.actor') }}</th>
          <th scope="col">{{ t('admin.details') }}</th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="event in events" :key="event.id">
          <td class="nowrap">{{ formatDateTime(event.created_at) }}</td>
          <td>
            <code>{{ event.action }}</code>
          </td>
          <td>{{ event.actor?.name ?? t('admin.system') }}</td>
          <td class="muted">
            {{ details(event) }}<template v-if="event.ip"> · {{ event.ip }}</template>
          </td>
        </tr>
      </tbody>
    </table>
  </div>
  <button v-if="more" type="button" class="btn" @click="load(events.at(-1)?.id)">
    {{ t('admin.loadMore') }}
  </button>
</template>

<style scoped>
.nowrap {
  white-space: nowrap;
}
</style>
