<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import type { Project } from '@/api/types'
import FormField from '@/components/FormField.vue'

const { t } = useI18n()
const router = useRouter()

const projects = ref<Project[] | null>(null)
const failure = ref(false)
const creating = ref(false)
const form = reactive({ name: '', slug: '', description: '' })
const errors = ref<Record<string, string[]>>({})
const saving = ref(false)

async function load() {
  try {
    projects.value = (await api.get<{ projects: Project[] }>('/projects')).projects
  } catch {
    failure.value = true
  }
}

async function create() {
  saving.value = true
  errors.value = {}
  try {
    const { project } = await api.post<{ project: Project }>('/projects', { project: form })
    await router.push(`/projects/${project.slug}/manage/repositories`)
  } catch (e) {
    errors.value = e instanceof ApiError ? e.fields : {}
  } finally {
    saving.value = false
  }
}

onMounted(load)
</script>

<template>
  <h2>{{ t('projects.title') }}</h2>
  <p class="muted">{{ t('projects.intro') }}</p>
  <p v-if="failure" role="alert" class="notice danger">{{ t('common.error') }}</p>

  <ul v-if="projects?.length" class="project-list">
    <li v-for="project in projects" :key="project.slug" class="card">
      <h3>
        <RouterLink :to="`/projects/${project.slug}`">{{ project.name }}</RouterLink>
      </h3>
      <p v-if="project.description">{{ project.description }}</p>
      <p class="muted">
        {{
          t('projects.counts', { repos: project.repositories_count, boards: project.boards_count })
        }}
      </p>
    </li>
  </ul>
  <p v-else-if="projects" class="muted">{{ t('projects.none') }}</p>

  <section class="card">
    <button v-if="!creating" type="button" class="btn btn-primary" @click="creating = true">
      {{ t('projects.create') }}
    </button>
    <form v-else novalidate @submit.prevent="create">
      <h3>{{ t('projects.create') }}</h3>
      <FormField v-model="form.name" :label="t('projects.name')" :errors="errors.name" required />
      <FormField
        v-model="form.slug"
        :label="t('projects.slug')"
        :help="t('projects.slugHelp')"
        :errors="errors.slug"
      />
      <FormField
        v-model="form.description"
        :label="t('projects.description')"
        :errors="errors.description"
        multiline
      />
      <div class="btn-row">
        <button type="submit" class="btn btn-primary" :disabled="saving">
          {{ t('projects.createSubmit') }}
        </button>
        <button type="button" class="btn" @click="creating = false">
          {{ t('common.cancel') }}
        </button>
      </div>
    </form>
  </section>
</template>

<style scoped>
.project-list {
  list-style: none;
  padding: 0;
  margin: 0;
}
.project-list h3 {
  margin-bottom: var(--space-2);
}
</style>
