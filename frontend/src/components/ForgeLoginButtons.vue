<script setup lang="ts">
import { useI18n } from 'vue-i18n'

import type { Forge } from '@/api/types'
import { useSessionStore } from '@/stores/session'

const props = withDefaults(defineProps<{ forges: Forge[]; link?: boolean; returnTo?: string }>(), {
  link: false,
  returnTo: undefined,
})
const { t } = useI18n()
const session = useSessionStore()

function login(forge: Forge) {
  session.startLogin(forge.id, { link: props.link, returnTo: props.returnTo })
}
</script>

<template>
  <ul class="forge-buttons">
    <li v-for="forge in forges" :key="forge.id">
      <button type="button" class="btn btn-primary btn-wide" @click="login(forge)">
        {{
          link ? t('account.linkWith', { name: forge.name }) : t('login.with', { name: forge.name })
        }}
        <span class="host">{{ forge.host }}</span>
      </button>
    </li>
  </ul>
</template>

<style scoped>
.forge-buttons {
  list-style: none;
  padding: 0;
  margin: 0;
  display: grid;
  gap: var(--space-3);
  max-width: 24rem;
}
.host {
  display: block;
  font-size: var(--font-size-sm);
  font-weight: 400;
  opacity: 0.85;
}
</style>
