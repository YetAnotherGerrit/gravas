<script setup lang="ts">
import { computed, onMounted, watch } from 'vue'
import { RouterLink, RouterView, useRoute, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'

import LanguageSwitcher from '@/components/LanguageSwitcher.vue'
import ProjectSwitcher from '@/components/ProjectSwitcher.vue'
import { useMetaStore } from '@/stores/meta'
import { useProjectsStore } from '@/stores/projects'
import { useSessionStore } from '@/stores/session'

const { t } = useI18n()
const metaStore = useMetaStore()
const session = useSessionStore()
const projects = useProjectsStore()
const router = useRouter()
const route = useRoute()

const routeSlug = computed(() => (typeof route.params.slug === 'string' ? route.params.slug : null))
const boardId = computed(() =>
  typeof route.params.boardId === 'string' ? route.params.boardId : null,
)
// Voting and managing are separate areas; the header shows which one this is.
const manage = computed(() => route.matched.some((record) => record.meta.manage))
// Instance admin pages keep the last visited project in the header.
const slug = computed(() => routeSlug.value ?? (manage.value ? projects.lastSlug : null))
const canManage = computed(
  () => slug.value !== null && projects.current?.slug === slug.value && projects.current.can_admin,
)
// Outside a project (home, account, instance pages without a last project)
// the toggle is for instance admins and switches between home and the
// instance settings.
const showToggle = computed(() => (slug.value ? canManage.value : session.isAdmin))
const participateTo = computed(() => {
  if (!slug.value) return { name: 'home' }
  return boardId.value
    ? { name: 'board', params: { slug: slug.value, boardId: boardId.value } }
    : { name: 'project', params: { slug: slug.value } }
})
const manageTo = computed(() => {
  if (!slug.value) return { name: 'admin' }
  return boardId.value
    ? { name: 'manage-board', params: { slug: slug.value, boardId: boardId.value } }
    : { name: 'manage', params: { slug: slug.value } }
})
// A new project or board means a new page, also when only the address
// changes (e.g. switching projects from the header).
const viewKey = computed(
  () => `${session.user?.id ?? 'guest'}:${routeSlug.value ?? ''}:${boardId.value ?? ''}`,
)

watch(
  () => [routeSlug.value, session.user?.id] as const,
  ([newSlug, userId], previous) => {
    if (previous && previous[1] !== userId) projects.reset()
    if (newSlug) void projects.enter(newSlug)
  },
  { immediate: true },
)

// After logout: stay on pages that work without login; otherwise go to the
// current project's landing page, or home outside of projects.
async function logout() {
  await session.logout()
  if (!route.matched.some((record) => record.meta.requiresAuth)) return
  await router.push(routeSlug.value ? `/projects/${routeSlug.value}` : '/')
}

// The header's login comes back to the current page.
const loginTarget = computed(() =>
  route.name === 'home' || route.name === 'login' || route.name === 'not-found'
    ? { name: 'login' }
    : { name: 'login', query: { return_to: route.fullPath } },
)

onMounted(() => {
  void metaStore.load()
})
</script>

<template>
  <a class="skip-link" href="#main">{{ t('app.skipToContent') }}</a>
  <header class="site-header" :class="{ manage }">
    <div class="bar">
      <RouterLink to="/" class="brand">
        <svg width="22" height="22" viewBox="0 0 24 24" aria-hidden="true">
          <path
            d="M4 18V9M10 18V5M16 18v-7M22 18H2"
            fill="none"
            stroke="currentColor"
            stroke-width="2"
          />
        </svg>
        {{ t('app.name') }}
      </RouterLink>
      <template v-if="slug">
        <span class="sep" aria-hidden="true">/</span>
        <ProjectSwitcher :slug="slug" :manage="manage" />
      </template>
      <span class="spacer"></span>
      <nav v-if="showToggle" class="mode" :aria-label="t('nav.mode')">
        <RouterLink
          :to="participateTo"
          :aria-current="manage ? undefined : 'page'"
          :class="{ on: !manage }"
          data-testid="mode-participate"
          >{{ t('nav.participate') }}</RouterLink
        >
        <RouterLink
          :to="manageTo"
          :aria-current="manage ? 'page' : undefined"
          :class="{ on: manage }"
          data-testid="mode-manage"
          >{{ t('nav.manage') }}</RouterLink
        >
      </nav>
      <div class="user" data-testid="user-area">
        <template v-if="session.user">
          <RouterLink
            to="/account"
            class="me"
            :aria-label="t('nav.userMenu', { name: session.user.name })"
          >
            <img
              v-if="session.user.avatar_url"
              :src="session.user.avatar_url"
              alt=""
              class="avatar"
            />
            <span>{{ session.user.name }}</span>
          </RouterLink>
          <button type="button" class="btn btn-small" @click="logout">{{ t('nav.logout') }}</button>
        </template>
        <RouterLink v-else-if="session.loaded" :to="loginTarget" class="btn btn-small btn-primary">
          {{ t('nav.login') }}
        </RouterLink>
      </div>
      <LanguageSwitcher />
    </div>
  </header>

  <main id="main" tabindex="-1">
    <RouterView :key="viewKey" />
  </main>

  <footer class="site-footer">
    <div class="bar">
      <span>{{ t('footer.license') }}</span>
      <a v-if="metaStore.meta?.source_url" :href="metaStore.meta.source_url">{{
        t('footer.source')
      }}</a>
      <span v-if="metaStore.meta">v{{ metaStore.meta.version }}</span>
    </div>
  </footer>
</template>

<style scoped>
.skip-link {
  position: absolute;
  left: var(--space-2);
  top: -3rem;
  padding: var(--space-2) var(--space-4);
  background: var(--color-accent);
  color: var(--color-on-accent);
  border-radius: var(--radius-sm);
  z-index: 10;
}
.skip-link:focus {
  top: var(--space-2);
}

.bar {
  max-width: var(--content-width);
  margin: 0 auto;
  padding: var(--space-3) var(--space-4);
  display: flex;
  align-items: center;
  gap: var(--space-4);
  flex-wrap: wrap;
}

.site-header {
  --header-control-bg: var(--color-surface);
  --header-control-border: var(--color-border-subtle);
  border-bottom: 1px solid var(--color-border-subtle);
  background: var(--color-bg);
  color: var(--color-text);
}
/* The Manage area: a dark header, so it never looks like the voting pages. */
.site-header.manage {
  --header-control-bg: #3f3f46;
  --header-control-border: #52525b;
  background: #27272a;
  color: #fafafa; /* 14.3:1 on #27272a */
  border-bottom-color: #27272a;
}
.site-header.manage :focus-visible {
  outline-color: #fbbf24;
}

.brand {
  display: flex;
  align-items: center;
  gap: var(--space-2);
  font-weight: 700;
  font-size: var(--font-size-lg);
  color: inherit;
  text-decoration: none;
}
.brand svg {
  color: var(--color-accent);
}
.manage .brand svg {
  color: #6eb3ff; /* 6.8:1 on #27272a */
}
.sep {
  color: var(--color-border);
  margin: 0 calc(-1 * var(--space-3));
}
.spacer {
  flex: 1;
}

.mode {
  display: flex;
  padding: 3px;
  border-radius: var(--radius-md);
  background: var(--header-control-bg);
  border: 1px solid var(--header-control-border);
  font-size: var(--font-size-sm);
}
.mode a {
  padding: var(--space-1) var(--space-3);
  border-radius: calc(var(--radius-md) - 2px);
  color: inherit;
  text-decoration: none;
  min-height: 2rem;
  display: flex;
  align-items: center;
}
.mode a.on {
  background: var(--color-bg);
  color: var(--color-text);
  font-weight: 600;
  box-shadow: var(--shadow-raised);
}
.manage .mode a.on {
  background: #fbbf24;
  color: #1c1917; /* 10.5:1 on #fbbf24 */
}

.user {
  display: flex;
  align-items: center;
  gap: var(--space-3);
}
.me {
  display: flex;
  align-items: center;
  gap: var(--space-2);
  color: inherit;
  text-decoration: none;
}

main {
  max-width: var(--content-width);
  margin: 0 auto;
  padding: var(--space-8) var(--space-4);
}
main:focus {
  outline: none;
}

.site-footer {
  border-top: 1px solid var(--color-border-subtle);
  color: var(--color-text-muted);
  font-size: var(--font-size-sm);
}
</style>
