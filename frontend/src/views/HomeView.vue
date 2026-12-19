<script setup lang="ts">
import { useI18n } from 'vue-i18n'

import { RouterLink } from 'vue-router'

import HomeBoards from '@/components/HomeBoards.vue'
import { useMetaStore } from '@/stores/meta'
import { useSessionStore } from '@/stores/session'

const { t } = useI18n()
const metaStore = useMetaStore()
const session = useSessionStore()
</script>

<template>
  <HomeBoards v-if="session.isLoggedIn" />
  <section v-else>
    <h1>{{ t('home.title') }}</h1>
    <p class="lead">{{ t('app.tagline') }}</p>
    <p>{{ t('home.intro') }}</p>
    <p v-if="session.setup?.required && !session.isLoggedIn">
      <RouterLink to="/setup" class="btn btn-primary">{{ t('login.toSetup') }}</RouterLink>
    </p>
    <p v-else-if="session.loaded && !session.isLoggedIn">
      <RouterLink to="/login" class="btn btn-primary">{{ t('nav.login') }}</RouterLink>
    </p>
  </section>

  <!-- Instance status: for visitors (is it up?) and instance admins. -->
  <section
    v-if="!session.isLoggedIn || session.isAdmin"
    class="card"
    aria-labelledby="status-heading"
  >
    <h2 id="status-heading">{{ t('home.status') }}</h2>
    <p v-if="metaStore.loading" role="status">{{ t('home.loading') }}</p>
    <p v-else-if="metaStore.failed" role="alert" class="danger">{{ t('home.error') }}</p>
    <dl v-else-if="metaStore.meta">
      <dt>{{ t('home.version') }}</dt>
      <dd data-testid="version">{{ metaStore.meta.version }}</dd>
      <dt>{{ t('home.database') }}</dt>
      <dd data-testid="database" :class="metaStore.meta.database === 'ok' ? 'success' : 'danger'">
        {{ metaStore.meta.database === 'ok' ? t('home.ok') : t('home.unavailable') }}
      </dd>
    </dl>
  </section>
</template>

<style scoped>
.lead {
  font-size: var(--font-size-lg);
  color: var(--color-text-muted);
}

.card {
  margin-top: var(--space-8);
  padding: var(--space-6);
  background: var(--color-surface-raised);
  border: 1px solid var(--color-border-subtle);
  border-radius: var(--radius-lg);
  box-shadow: var(--shadow-raised);
}

dl {
  display: grid;
  grid-template-columns: max-content 1fr;
  gap: var(--space-2) var(--space-6);
  margin: 0;
}
dt {
  color: var(--color-text-muted);
}
dd {
  margin: 0;
  font-weight: 600;
}

.success {
  color: var(--color-success);
}
.danger {
  color: var(--color-danger);
}
</style>
