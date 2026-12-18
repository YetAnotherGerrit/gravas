<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import type { AdminForge } from '@/api/types'
import CopyField from '@/components/CopyField.vue'
import ForgeForm from '@/components/ForgeForm.vue'
import { useSessionStore } from '@/stores/session'

const { t } = useI18n()
const session = useSessionStore()

const forges = ref<AdminForge[]>([])
const callbackUrl = ref('')
const editing = ref<number | null>(null)
const adding = ref(false)
const failure = ref<string | null>(null)

async function load() {
  try {
    const response = await api.get<{ forge_instances: AdminForge[]; callback_url: string }>(
      '/admin/forge_instances',
    )
    forges.value = response.forge_instances
    callbackUrl.value = response.callback_url
  } catch {
    failure.value = t('common.error')
  }
}

async function refresh() {
  editing.value = null
  adding.value = false
  await Promise.all([load(), session.load()])
}

async function run(action: () => Promise<unknown>) {
  failure.value = null
  try {
    await action()
    await refresh()
  } catch (e) {
    failure.value = e instanceof ApiError && e.serverMessage ? e.serverMessage : t('common.error')
  }
}

function toggle(forge: AdminForge) {
  return run(() =>
    api.patch(`/admin/forge_instances/${forge.id}`, {
      forge_instance: { enabled: !forge.enabled },
    }),
  )
}

function remove(forge: AdminForge) {
  if (!window.confirm(t('admin.deleteConfirm', { name: forge.name }))) return
  return run(() => api.delete(`/admin/forge_instances/${forge.id}`))
}

onMounted(load)
</script>

<template>
  <p class="muted">{{ t('admin.forgesIntro') }}</p>
  <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>

  <ul class="forges">
    <li v-for="forge in forges" :key="forge.id" class="card">
      <template v-if="editing === forge.id">
        <ForgeForm :forge="forge" @saved="refresh" @cancel="editing = null" />
      </template>
      <template v-else>
        <h2>
          {{ forge.name }}
          <span class="muted host">{{ forge.base_url }}</span>
        </h2>
        <p class="muted">
          {{ t(`forge.${forge.kind}`) }} ·
          {{ forge.enabled ? t('common.enabled') : t('common.disabled') }} ·
          {{ t('forge.accounts', { count: forge.identities_count }) }}
          <template v-if="forge.app_slug">
            · {{ t('forge.app', { slug: forge.app_slug }) }}</template
          >
        </p>
        <div class="btn-row">
          <button type="button" class="btn btn-small" @click="editing = forge.id">
            {{ t('common.edit') }}
          </button>
          <button type="button" class="btn btn-small" @click="toggle(forge)">
            {{ forge.enabled ? t('admin.disable') : t('admin.enable') }}
          </button>
          <button
            type="button"
            class="btn btn-small btn-danger"
            :disabled="forge.identities_count > 0"
            @click="remove(forge)"
          >
            {{ t('common.delete') }}
          </button>
        </div>
      </template>
    </li>
  </ul>

  <section class="card">
    <CopyField :label="t('admin.callbackUrl')" :value="callbackUrl" />
    <div class="btn-row">
      <RouterLink to="/setup" class="btn">{{ t('admin.githubSetup') }}</RouterLink>
      <button v-if="!adding" type="button" class="btn" @click="adding = true">
        {{ t('setup.addGitlab') }}
      </button>
    </div>
    <div v-if="adding" class="add">
      <h2>{{ t('setup.gitlabTitle') }}</h2>
      <p class="muted">{{ t('setup.gitlabIntro') }} {{ t('setup.gitlabSteps') }}</p>
      <ForgeForm @saved="refresh" />
    </div>
  </section>
</template>

<style scoped>
.forges {
  list-style: none;
  padding: 0;
  margin: 0;
}
.host {
  font-size: var(--font-size-sm);
  font-weight: 400;
}
.add {
  margin-top: var(--space-6);
}
</style>
