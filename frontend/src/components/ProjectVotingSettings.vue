<script setup lang="ts">
import { ref } from 'vue'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import type { Project } from '@/api/types'
import FormField from '@/components/FormField.vue'

// Project admins: settings that apply to voting on all boards of the project.
const props = defineProps<{ project: Project }>()
const emit = defineEmits<{ saved: [project: Project] }>()
const { t } = useI18n()

const revoteAfter = ref(
  props.project.revote_after_days ? String(props.project.revote_after_days) : '',
)
const errors = ref<Record<string, string[]>>({})
const saved = ref(false)
const saving = ref(false)

async function save() {
  saving.value = true
  saved.value = false
  errors.value = {}
  try {
    const { project } = await api.patch<{ project: Project }>(`/projects/${props.project.slug}`, {
      project: { revote_after_days: revoteAfter.value },
    })
    saved.value = true
    emit('saved', project)
  } catch (e) {
    errors.value = e instanceof ApiError ? e.fields : {}
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <section class="card" aria-labelledby="voting-settings-heading">
    <h2 id="voting-settings-heading">{{ t('projects.voting') }}</h2>
    <form novalidate @submit.prevent="save">
      <FormField
        v-model="revoteAfter"
        type="number"
        :label="t('projects.revoteAfter')"
        :help="t('projects.revoteAfterHelp')"
        :errors="errors.revote_after_days"
      />
      <p v-if="saved" role="status" class="notice success">{{ t('projects.votingSaved') }}</p>
      <button type="submit" class="btn" :disabled="saving">{{ t('common.save') }}</button>
    </form>
  </section>
</template>
