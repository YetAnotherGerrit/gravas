<script setup lang="ts">
import { useI18n } from 'vue-i18n'

import { RouterLink } from 'vue-router'

import HomeBoards from '@/components/HomeBoards.vue'
import { useSessionStore } from '@/stores/session'

const { t } = useI18n()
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
  <HomeBoards v-if="session.loaded && !session.isLoggedIn" public-only class="public" />
</template>

<style scoped>
.public {
  margin-top: var(--space-8);
}
.lead {
  font-size: var(--font-size-lg);
  color: var(--color-text-muted);
}
</style>
