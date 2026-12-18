<script setup lang="ts">
import { computed } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'

import ForgeLoginButtons from '@/components/ForgeLoginButtons.vue'
import { errorKey } from '@/lib/errors'
import { useSessionStore } from '@/stores/session'

const { t, te } = useI18n()
const route = useRoute()
const session = useSessionStore()

const error = computed(() => errorKey('login', route.query.error, te))
const returnTo = computed(() =>
  typeof route.query.return_to === 'string' ? route.query.return_to : undefined,
)
const firstAdmin = computed(() => session.setup?.authorized && !session.setup.admin_exists)
</script>

<template>
  <h1>{{ t('login.title') }}</h1>

  <p v-if="error" role="alert" class="notice danger" data-testid="login-error">{{ t(error) }}</p>

  <template v-if="session.forges.length">
    <p>{{ t('login.intro') }}</p>
    <p v-if="firstAdmin" class="notice">{{ t('login.firstAdmin') }}</p>
    <ForgeLoginButtons :forges="session.forges" :return-to="returnTo" />
  </template>
  <div v-else class="card">
    <p>{{ session.setup?.required ? t('login.notSetUp') : t('login.noForges') }}</p>
    <RouterLink v-if="session.setup?.required" to="/setup" class="btn btn-primary">
      {{ t('login.toSetup') }}
    </RouterLink>
  </div>
</template>
