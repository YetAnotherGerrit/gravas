<script setup lang="ts">
import { onMounted } from 'vue'
import { RouterLink, RouterView } from 'vue-router'
import { useI18n } from 'vue-i18n'

import LanguageSwitcher from '@/components/LanguageSwitcher.vue'
import { useMetaStore } from '@/stores/meta'

const { t } = useI18n()
const metaStore = useMetaStore()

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
        <RouterLink to="/">{{ t('nav.home') }}</RouterLink>
      </nav>
      <LanguageSwitcher />
    </div>
  </header>

  <main id="main" tabindex="-1">
    <RouterView />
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

nav a.router-link-exact-active {
  font-weight: 600;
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
