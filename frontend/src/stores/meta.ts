import { defineStore } from 'pinia'
import { ref } from 'vue'

import { ApiError, apiFetch } from '@/api/client'

export interface InstanceMeta {
  name: string
  version: string
  locale: string
  available_locales: string[]
  database: 'ok' | 'unavailable'
  source_url: string
}

export const useMetaStore = defineStore('meta', () => {
  const meta = ref<InstanceMeta | null>(null)
  const loading = ref(false)
  const failed = ref(false)

  async function load(): Promise<void> {
    loading.value = true
    failed.value = false
    try {
      meta.value = await apiFetch<InstanceMeta>('/meta')
    } catch (error) {
      // A 503 still carries the meta payload (database unavailable).
      if (error instanceof ApiError && error.status === 503 && typeof error.body === 'object') {
        meta.value = error.body as InstanceMeta
      } else {
        meta.value = null
        failed.value = true
      }
    } finally {
      loading.value = false
    }
  }

  return { meta, loading, failed, load }
})
