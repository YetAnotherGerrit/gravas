<script setup lang="ts">
import { computed, onMounted } from 'vue'
import { RouterLink, RouterView, useRoute, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'

import LanguageSwitcher from '@/components/LanguageSwitcher.vue'
import { useMetaStore } from '@/stores/meta'
import { useSessionStore } from '@/stores/session'

const { t } = useI18n()
const metaStore = useMetaStore()
const session = useSessionStore()
const router = useRouter()
const route = useRoute()

// After logout: stay on pages that work without login; otherwise go to the
// current project's landing page, or home outside of projects.
async function logout() {
  await session.logout()
  if (!route.matched.some((record) => record.meta.requiresAuth)) return
  const slug = route.params.slug
  await router.push(typeof slug === 'string' ? `/projects/${slug}` : '/')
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
  <header class="site-header">
    <div class="bar">
      <RouterLink to="/" class="brand">{{ t('app.name') }}</RouterLink>
      <nav :aria-label="t('nav.main')">
        <RouterLink v-if="session.isAdmin" to="/admin">{{ t('nav.admin') }}</RouterLink>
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
    <RouterView :key="`${session.user?.id ?? 'guest'}`" />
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
  gap: var(--space-6);
  flex-wrap: wrap;
}

.site-header {
  border-bottom: 1px solid var(--color-border-subtle);
  background: var(--color-surface);
}

.brand {
  font-weight: 700;
  font-size: var(--font-size-lg);
  color: var(--color-text);
  text-decoration: none;
}

nav {
  flex: 1;
  display: flex;
  gap: var(--space-4);
}

nav a.router-link-exact-active,
nav a.router-link-active:not([href='/']) {
  font-weight: 600;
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
  color: var(--color-text);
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
