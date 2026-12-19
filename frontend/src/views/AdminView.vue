<script setup lang="ts">
import { RouterLink, RouterView } from 'vue-router'
import { useI18n } from 'vue-i18n'

const { t } = useI18n()
</script>

<template>
  <h1>{{ t('admin.title') }}</h1>
  <nav class="tabs" :aria-label="t('admin.tabs')">
    <RouterLink :to="{ name: 'admin-projects' }">{{ t('admin.projects') }}</RouterLink>
    <RouterLink :to="{ name: 'admin-users' }">{{ t('admin.users') }}</RouterLink>
    <RouterLink :to="{ name: 'admin-forges' }">{{ t('admin.forges') }}</RouterLink>
    <RouterLink :to="{ name: 'admin-audit' }">{{ t('admin.audit') }}</RouterLink>
    <RouterLink :to="{ name: 'admin-status' }">{{ t('admin.status') }}</RouterLink>
  </nav>
  <RouterView />
</template>

<style scoped>
.tabs {
  display: flex;
  gap: var(--space-1);
  border-bottom: 1px solid var(--color-border-subtle);
  margin-bottom: var(--space-6);
}
.tabs a {
  padding: var(--space-2) var(--space-4);
  text-decoration: none;
  color: var(--color-text-muted);
  border-bottom: 3px solid transparent;
}
.tabs a.router-link-active {
  color: var(--color-text);
  font-weight: 600;
  border-bottom-color: var(--color-accent);
}
</style>
