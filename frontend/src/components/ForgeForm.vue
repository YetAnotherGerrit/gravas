<script setup lang="ts">
import { reactive, ref } from 'vue'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import type { AdminForge } from '@/api/types'
import FormField from '@/components/FormField.vue'

// Creates a GitLab forge, or edits any forge (GitHub: name only; the GitHub
// App credentials come from the manifest flow).
const props = defineProps<{ forge?: AdminForge }>()
const emit = defineEmits<{ saved: [forge: AdminForge]; cancel: [] }>()
const { t } = useI18n()

const editing = props.forge !== undefined
const isGitlab = !editing || props.forge?.kind === 'gitlab'
const form = reactive({
  name: props.forge?.name ?? '',
  base_url: props.forge?.base_url ?? 'https://gitlab.com',
  client_id: props.forge?.client_id ?? '',
  client_secret: '',
  scopes: props.forge?.scopes ?? 'read_user read_api',
})
const errors = ref<Record<string, string[]>>({})
const failure = ref<string | null>(null)
const saving = ref(false)

async function submit() {
  saving.value = true
  errors.value = {}
  failure.value = null
  const payload: Record<string, string> = isGitlab ? { ...form } : { name: form.name }
  try {
    const response = editing
      ? await api.patch<{ forge_instance: AdminForge }>(
          `/admin/forge_instances/${props.forge!.id}`,
          {
            forge_instance: payload,
          },
        )
      : await api.post<{ forge_instance: AdminForge }>('/admin/forge_instances', {
          forge_instance: { kind: 'gitlab', ...payload },
        })
    emit('saved', response.forge_instance)
  } catch (e) {
    if (e instanceof ApiError) {
      errors.value = e.fields
      failure.value = e.serverMessage ?? t('common.error')
    } else {
      failure.value = t('common.error')
    }
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <form novalidate @submit.prevent="submit">
    <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>
    <FormField v-model="form.name" :label="t('forge.name')" :errors="errors.name" required />
    <template v-if="isGitlab">
      <FormField
        v-model="form.base_url"
        :label="t('forge.baseUrl')"
        :help="t('forge.baseUrlHelp')"
        :errors="errors.base_url"
        type="url"
        required
        :disabled="editing"
      />
      <FormField
        v-model="form.client_id"
        :label="t('forge.clientId')"
        :errors="errors.client_id"
        required
      />
      <FormField
        v-model="form.client_secret"
        :label="t('forge.clientSecret')"
        :help="editing ? t('forge.secretKeep') : undefined"
        :errors="errors.client_secret"
        type="password"
        autocomplete="new-password"
        :required="!editing"
      />
      <FormField v-model="form.scopes" :label="t('forge.scopes')" :errors="errors.scopes" />
    </template>
    <div class="btn-row">
      <button type="submit" class="btn btn-primary" :disabled="saving">
        {{ saving ? t('common.saving') : editing ? t('common.save') : t('setup.addGitlab') }}
      </button>
      <button v-if="editing" type="button" class="btn" @click="emit('cancel')">
        {{ t('common.cancel') }}
      </button>
    </div>
  </form>
</template>
