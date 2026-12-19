<script setup lang="ts">
import { computed, reactive, ref, watchEffect } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import type { Project } from '@/api/types'
import CopyField from '@/components/CopyField.vue'
import FormField from '@/components/FormField.vue'
import { projectError } from '@/lib/errors'
import { useProjectsStore } from '@/stores/projects'
import { useSessionStore } from '@/stores/session'

// The project's name and description, the address of its landing page, and
// deleting it.
const props = defineProps<{ slug: string }>()
const { t, te } = useI18n()
const router = useRouter()
const session = useSessionStore()
const projects = useProjectsStore()

const form = reactive({ name: '', description: '' })
const errors = ref<Record<string, string[]>>({})
const failure = ref<string | null>(null)
const notice = ref<string | null>(null)
const saving = ref(false)
const landingUrl = computed(() => `${window.location.origin}/projects/${props.slug}`)

watchEffect(() => {
  const project = projects.current
  if (project?.slug !== props.slug) return
  form.name = project.name
  form.description = project.description ?? ''
})

async function save() {
  saving.value = true
  errors.value = {}
  failure.value = null
  notice.value = null
  try {
    const { project } = await api.patch<{ project: Project }>(`/projects/${props.slug}`, {
      project: form,
    })
    projects.update(project)
    notice.value = t('manage.saved')
  } catch (e) {
    if (e instanceof ApiError) errors.value = e.fields
    failure.value = projectError(e, t, te)
  } finally {
    saving.value = false
  }
}

async function remove() {
  if (!window.confirm(t('projects.deleteConfirm', { name: form.name }))) return
  failure.value = null
  try {
    await api.delete(`/projects/${props.slug}`)
    projects.forget(props.slug)
    await router.push(session.isAdmin ? '/admin/projects' : '/')
  } catch (e) {
    failure.value = projectError(e, t, te)
  }
}
</script>

<template>
  <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>
  <p v-if="notice" role="status" class="notice success">{{ notice }}</p>

  <form class="card" aria-labelledby="general-heading" @submit.prevent="save">
    <h2 id="general-heading">{{ t('manage.details') }}</h2>
    <FormField v-model="form.name" :label="t('projects.name')" :errors="errors.name" required />
    <FormField
      v-model="form.description"
      :label="t('projects.description')"
      :help="t('manage.descriptionHelp')"
      :errors="errors.description"
    />
    <button type="submit" class="btn btn-primary" :disabled="saving">{{ t('manage.save') }}</button>
  </form>

  <section class="card" aria-labelledby="landing-heading">
    <h2 id="landing-heading">{{ t('manage.landing') }}</h2>
    <p class="muted">{{ t('manage.landingHelp') }}</p>
    <CopyField :label="t('manage.landingUrl')" :value="landingUrl" />
  </section>

  <section class="card" aria-labelledby="delete-heading">
    <h2 id="delete-heading">{{ t('manage.danger') }}</h2>
    <button type="button" class="btn btn-danger" @click="remove">
      {{ t('projects.deleteProject') }}
    </button>
  </section>
</template>
