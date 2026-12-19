<script setup lang="ts">
import { computed, ref } from 'vue'
import { useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { ApiError } from '@/api/client'
import type { Identity } from '@/api/types'
import DeleteAccount from '@/components/DeleteAccount.vue'
import ForgeLoginButtons from '@/components/ForgeLoginButtons.vue'
import { errorKey } from '@/lib/errors'
import { formatDate } from '@/lib/format'
import { useSessionStore } from '@/stores/session'

const { t, te } = useI18n()
const route = useRoute()
const session = useSessionStore()

const identities = computed(() => session.user?.identities ?? [])
const routeError = computed(() => errorKey('login', route.query.error, te))
const linked = computed(() => route.query.linked !== undefined)
const actionError = ref<string | null>(null)
const busy = ref<number | null>(null)

async function unlink(identity: Identity) {
  if (!window.confirm(t('account.unlinkConfirm', { login: identity.login, forge: identity.forge })))
    return
  busy.value = identity.id
  actionError.value = null
  try {
    await session.unlinkIdentity(identity.id)
  } catch (e) {
    actionError.value =
      e instanceof ApiError && e.serverMessage ? e.serverMessage : t('common.error')
  } finally {
    busy.value = null
  }
}
</script>

<template>
  <h1>{{ t('account.title') }}</h1>
  <p v-if="linked" role="status" class="notice success">{{ t('account.linked') }}</p>
  <p v-if="routeError" role="alert" class="notice danger">{{ t(routeError) }}</p>
  <p v-if="session.isAdmin" class="muted">{{ t('account.admin') }}</p>

  <section class="card" aria-labelledby="identities-heading">
    <h2 id="identities-heading">{{ t('account.identities') }}</h2>
    <p class="muted">{{ t('account.identitiesIntro') }}</p>
    <p v-if="actionError" role="alert" class="notice danger">{{ actionError }}</p>

    <ul class="identities" data-testid="identities">
      <li v-for="identity in identities" :key="identity.id">
        <img v-if="identity.avatar_url" :src="identity.avatar_url" alt="" class="avatar" />
        <div class="who">
          <strong>{{ identity.login }}</strong>
          <span class="muted">{{ identity.forge }}</span>
          <span v-if="identity.account_created_at" class="muted small">
            {{ t('account.since', { date: formatDate(identity.account_created_at) }) }}
          </span>
        </div>
        <button
          type="button"
          class="btn btn-small btn-danger"
          :disabled="identities.length <= 1 || busy === identity.id"
          :title="identities.length <= 1 ? t('account.onlyOne') : undefined"
          @click="unlink(identity)"
        >
          {{ t('account.unlink') }}
          <span class="visually-hidden">{{ identity.login }} ({{ identity.forge }})</span>
        </button>
      </li>
    </ul>
    <p v-if="identities.length <= 1" class="muted small">{{ t('account.onlyOne') }}</p>
  </section>

  <section class="card" aria-labelledby="link-heading">
    <h2 id="link-heading">{{ t('account.link') }}</h2>
    <ForgeLoginButtons :forges="session.forges" link />
  </section>

  <DeleteAccount />
</template>

<style scoped>
.identities {
  list-style: none;
  padding: 0;
  margin: 0 0 var(--space-4);
}
.identities li {
  display: flex;
  align-items: center;
  gap: var(--space-3);
  padding: var(--space-3) 0;
  border-bottom: 1px solid var(--color-border-subtle);
}
.who {
  flex: 1;
  display: flex;
  flex-direction: column;
}
.small {
  font-size: var(--font-size-sm);
}
</style>
