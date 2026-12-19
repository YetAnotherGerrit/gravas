<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'

import type { Project } from '@/api/types'
import { useProjectsStore } from '@/stores/projects'
import { useSessionStore } from '@/stores/session'

// The project name in the header: it leads to the project's landing page
// (the project's root); next to it, logged-in people open a list of their
// projects. In the Manage area the list leads to the projects' Manage pages
// where they may manage them.
const props = defineProps<{ slug: string; manage: boolean }>()
const { t } = useI18n()
const route = useRoute()
const session = useSessionStore()
const projects = useProjectsStore()

const open = ref(false)
const root = ref<HTMLElement | null>(null)
const toggleButton = ref<HTMLButtonElement | null>(null)

const name = computed(() =>
  projects.current?.slug === props.slug ? projects.current.name : props.slug,
)
const others = computed(() => projects.mine ?? [])

function target(project: Project) {
  return props.manage && project.can_admin
    ? { name: 'manage', params: { slug: project.slug } }
    : { name: 'project', params: { slug: project.slug } }
}

async function toggle() {
  open.value = !open.value
  if (open.value) await projects.loadMine()
}

function close(focus = false) {
  open.value = false
  if (focus) void nextTick(() => toggleButton.value?.focus())
}

function onDocumentClick(event: MouseEvent) {
  if (root.value && !root.value.contains(event.target as Node)) close()
}

watch(open, (isOpen) => {
  if (isOpen) document.addEventListener('click', onDocumentClick)
  else document.removeEventListener('click', onDocumentClick)
})
watch(
  () => route.fullPath,
  () => close(),
)
onBeforeUnmount(() => document.removeEventListener('click', onDocumentClick))
</script>

<template>
  <div ref="root" class="switcher" @keydown.esc="close(true)">
    <RouterLink
      :to="{ name: 'project', params: { slug } }"
      class="name"
      data-testid="project-root"
      >{{ name }}</RouterLink
    >
    <button
      v-if="session.isLoggedIn"
      ref="toggleButton"
      type="button"
      class="toggle"
      :aria-expanded="open"
      aria-controls="project-switcher-list"
      :aria-label="t('switcher.open')"
      data-testid="project-switcher"
      @click="toggle"
    >
      <svg width="14" height="14" viewBox="0 0 24 24" aria-hidden="true">
        <path d="m6 9 6 6 6-6" fill="none" stroke="currentColor" stroke-width="2.5" />
      </svg>
    </button>
    <div v-if="open" id="project-switcher-list" class="menu">
      <p class="menu-title">{{ t('switcher.title') }}</p>
      <p v-if="projects.mine === null" role="status" class="muted empty">
        {{ t('common.loading') }}
      </p>
      <p v-else-if="!others.length" class="muted empty">{{ t('switcher.none') }}</p>
      <ul v-else>
        <li v-for="project in others" :key="project.slug">
          <RouterLink
            :to="target(project)"
            :aria-current="project.slug === slug ? 'true' : undefined"
            :class="{ current: project.slug === slug }"
          >
            <span>{{ project.name }}</span>
            <span class="muted small">{{ t('switcher.boards', project.boards_count) }}</span>
          </RouterLink>
        </li>
      </ul>
    </div>
  </div>
</template>

<style scoped>
.switcher {
  position: relative;
  display: flex;
  align-items: center;
  border: 1px solid var(--header-control-border);
  border-radius: var(--radius-md);
  background: var(--header-control-bg);
}
.name {
  padding: var(--space-2) var(--space-3);
  font-weight: 600;
  color: inherit;
  text-decoration: none;
}
.toggle {
  display: flex;
  align-items: center;
  justify-content: center;
  min-width: 2.25rem;
  min-height: 2.25rem;
  border: 0;
  border-left: 1px solid var(--header-control-border);
  border-radius: 0 var(--radius-md) var(--radius-md) 0;
  background: transparent;
  color: inherit;
  cursor: pointer;
}
.menu {
  position: absolute;
  top: calc(100% + var(--space-2));
  left: 0;
  z-index: 20;
  width: 18rem;
  padding: var(--space-2);
  background: var(--color-surface-raised);
  color: var(--color-text);
  border: 1px solid var(--color-border-subtle);
  border-radius: var(--radius-lg);
  box-shadow: var(--shadow-menu);
}
.menu-title {
  margin: 0;
  padding: var(--space-1) var(--space-2);
  font-size: 0.75rem;
  font-weight: 700;
  color: var(--color-text-muted);
}
.menu ul {
  list-style: none;
  margin: 0;
  padding: 0;
}
.menu a {
  display: flex;
  justify-content: space-between;
  gap: var(--space-3);
  padding: var(--space-2);
  border-radius: var(--radius-md);
  color: var(--color-text);
  text-decoration: none;
}
.menu a:hover {
  background: var(--color-surface);
}
.menu a.current {
  background: var(--color-accent-soft);
  color: var(--color-accent-strong);
  font-weight: 600;
}
.empty {
  margin: 0;
  padding: var(--space-2);
}
.small {
  font-size: var(--font-size-sm);
  font-weight: 400;
}
</style>
