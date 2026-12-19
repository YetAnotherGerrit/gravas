<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'

import type { Project } from '@/api/types'
import { useProjectsStore } from '@/stores/projects'
import { useSessionStore } from '@/stores/session'

// Only reached by typing the instance's address: the projects the visitor
// takes part in. Projects are entered through their own landing pages.
const { t } = useI18n()
const session = useSessionStore()
const projectsStore = useProjectsStore()
const projects = ref<Project[] | null>(null)

function details(project: Project) {
  const boards = t('switcher.boards', project.boards_count)
  return project.can_admin ? `${boards} · ${t('home.youManage')}` : boards
}

onMounted(async () => {
  if (session.isLoggedIn) projects.value = await projectsStore.loadMine(true)
})
</script>

<template>
  <section class="home" aria-labelledby="home-heading">
    <template v-if="session.isLoggedIn">
      <h1 id="home-heading">{{ t('home.projectsTitle') }}</h1>
      <p v-if="!projects" role="status" class="muted">{{ t('common.loading') }}</p>
      <ul v-else-if="projects.length" class="projects" data-testid="home-projects">
        <li v-for="project in projects" :key="project.slug">
          <RouterLink :to="`/projects/${project.slug}`" class="card project">
            <span class="initial" aria-hidden="true">{{ project.name.slice(0, 1) }}</span>
            <span class="info">
              <span class="name">{{ project.name }}</span>
              <span class="muted small">{{ details(project) }}</span>
            </span>
          </RouterLink>
        </li>
      </ul>
      <div v-else class="empty">
        <p>{{ t('home.noProjects') }}</p>
        <RouterLink v-if="session.isAdmin" to="/admin/projects" class="btn">{{
          t('home.createProject')
        }}</RouterLink>
      </div>
    </template>
    <template v-else>
      <h1 id="home-heading">{{ t('home.title') }}</h1>
      <p class="lead">{{ t('app.tagline') }}</p>
      <p>{{ t('home.intro') }}</p>
      <p v-if="session.setup?.required">
        <RouterLink to="/setup" class="btn btn-primary">{{ t('login.toSetup') }}</RouterLink>
      </p>
    </template>
  </section>
</template>

<style scoped>
.home {
  max-width: 40rem;
  margin: 0 auto;
}
.lead {
  font-size: var(--font-size-lg);
  color: var(--color-text-muted);
}
.projects {
  list-style: none;
  padding: 0;
  margin: 0;
  display: grid;
  gap: var(--space-3);
}
.project {
  display: flex;
  align-items: center;
  gap: var(--space-4);
  margin: 0;
  color: var(--color-text);
  text-decoration: none;
}
.project:hover {
  border-color: var(--color-accent);
}
.initial {
  flex: none;
  width: 2.75rem;
  height: 2.75rem;
  border-radius: var(--radius-md);
  background: var(--color-accent-soft);
  color: var(--color-accent-strong);
  font-weight: 700;
  display: flex;
  align-items: center;
  justify-content: center;
  text-transform: uppercase;
}
.info {
  display: flex;
  flex-direction: column;
}
.name {
  font-weight: 600;
}
.small {
  font-size: var(--font-size-sm);
}
.empty {
  border: 1px dashed var(--color-border);
  border-radius: var(--radius-lg);
  padding: var(--space-6);
}
</style>
