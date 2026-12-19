<script setup lang="ts">
import { computed } from 'vue'
import { RouterLink, RouterView, useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { useProjectsStore } from '@/stores/projects'
import { useSessionStore } from '@/stores/session'

// The Manage area, separate from voting: the project's settings and boards,
// and for instance admins the instance's settings. Instance pages keep the
// last visited project in the menu.
const props = defineProps<{ slug?: string; boardId?: string }>()
const { t } = useI18n()
const route = useRoute()
const session = useSessionStore()
const projects = useProjectsStore()

const project = computed(() => {
  const slug = props.slug ?? projects.lastSlug
  return projects.current?.slug === slug ? projects.current : null
})
const canManage = computed(() => project.value?.can_admin ?? false)
// A project page whose project said "not yours".
const refused = computed(() => props.slug !== undefined && project.value && !canManage.value)
const loading = computed(() => props.slug !== undefined && !project.value)
const title = computed(() => route.meta.title)

const projectPages = [
  ['manage-general', 'manage.general'],
  ['manage-repositories', 'projects.repositories'],
  ['manage-admins', 'projects.admins'],
  ['manage-voting', 'manage.votingRules'],
  ['manage-voters', 'manage.voters'],
] as const
const instancePages = [
  ['admin-projects', 'admin.projects'],
  ['admin-users', 'admin.users'],
  ['admin-forges', 'admin.forges'],
  ['admin-audit', 'admin.audit'],
  ['admin-status', 'admin.status'],
] as const
</script>

<template>
  <div class="manage">
    <nav class="side" :aria-label="t('manage.menu')">
      <template v-if="project && canManage">
        <h2 class="group">{{ t('manage.project') }}</h2>
        <ul>
          <li v-for="[name, label] in projectPages" :key="name">
            <RouterLink :to="{ name, params: { slug: project.slug } }">{{ t(label) }}</RouterLink>
          </li>
        </ul>
        <h2 class="group">{{ t('projects.boards') }}</h2>
        <ul data-testid="manage-boards">
          <li v-for="board in project.boards ?? []" :key="board.id">
            <RouterLink
              :to="{ name: 'manage-board', params: { slug: project.slug, boardId: board.id } }"
              >{{ board.name }}</RouterLink
            >
          </li>
          <li>
            <RouterLink :to="{ name: 'manage-board-new', params: { slug: project.slug } }"
              >+ {{ t('projects.newBoard') }}</RouterLink
            >
          </li>
        </ul>
      </template>
      <template v-if="session.isAdmin">
        <h2 class="group">{{ t('manage.instance') }}</h2>
        <ul>
          <li v-for="[name, label] in instancePages" :key="name">
            <RouterLink :to="{ name }">{{ t(label) }}</RouterLink>
          </li>
        </ul>
      </template>
    </nav>

    <div class="content">
      <p v-if="refused" class="notice" data-testid="manage-refused">
        {{ t('projects.adminsOnly') }}
      </p>
      <p v-else-if="loading" role="status" class="muted">{{ t('common.loading') }}</p>
      <template v-else>
        <h1 v-if="title">{{ t(title) }}</h1>
        <RouterView :key="route.path" />
      </template>
    </div>
  </div>
</template>

<style scoped>
.manage {
  display: flex;
  flex-wrap: wrap;
  gap: var(--space-8);
  align-items: flex-start;
}
.side {
  flex: 1 1 12rem;
  max-width: 15rem;
  font-size: var(--font-size-sm);
}
.group {
  font-size: 0.75rem;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.06em;
  color: var(--color-text-muted);
  margin: var(--space-6) 0 var(--space-2);
  padding: 0 var(--space-3);
}
.group:first-child {
  margin-top: 0;
}
.side ul {
  list-style: none;
  margin: 0;
  padding: 0;
}
.side a {
  display: block;
  padding: var(--space-2) var(--space-3);
  border-radius: var(--radius-md);
  color: var(--color-text);
  text-decoration: none;
}
.side a:hover {
  background: var(--color-surface);
}
.side a.router-link-active {
  background: var(--color-accent-soft);
  color: var(--color-accent-strong);
  font-weight: 600;
}
.content {
  flex: 999 1 30rem;
  min-width: 0;
}
</style>
