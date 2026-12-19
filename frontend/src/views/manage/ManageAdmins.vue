<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'

import { api } from '@/api/client'
import type { User } from '@/api/types'
import FormField from '@/components/FormField.vue'
import { projectError } from '@/lib/errors'

// The project's admins: added by forge handle, at least one stays.
const props = defineProps<{ slug: string }>()
const { t, te } = useI18n()

const admins = ref<User[] | null>(null)
const failure = ref<string | null>(null)
const handle = ref('')
const handleErrors = ref<string[]>([])

const base = () => `/projects/${props.slug}/admins`

async function load() {
  try {
    admins.value = (await api.get<{ admins: User[] }>(base())).admins
  } catch (e) {
    failure.value = projectError(e, t, te)
  }
}

async function add() {
  handleErrors.value = []
  try {
    admins.value = (await api.post<{ admins: User[] }>(base(), { handle: handle.value })).admins
    handle.value = ''
  } catch (e) {
    handleErrors.value = [projectError(e, t, te)]
  }
}

async function remove(user: User) {
  failure.value = null
  try {
    await api.delete(`${base()}/${user.id}`)
    await load()
  } catch (e) {
    failure.value = projectError(e, t, te)
  }
}

onMounted(load)
</script>

<template>
  <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>

  <section v-if="admins" class="card" aria-labelledby="admins-heading">
    <h2 id="admins-heading" class="visually-hidden">{{ t('projects.admins') }}</h2>
    <ul class="plain">
      <li v-for="admin in admins" :key="admin.id" class="admin">
        <span
          >{{ admin.name }}
          <span class="muted">{{
            admin.identities.map((i) => `${i.forge}:${i.login}`).join(', ')
          }}</span></span
        >
        <button v-if="admins.length > 1" type="button" class="btn btn-small" @click="remove(admin)">
          {{ t('projects.removeAdmin') }} <span class="visually-hidden">{{ admin.name }}</span>
        </button>
      </li>
    </ul>
    <form class="add-admin" @submit.prevent="add">
      <p class="muted small">{{ t('projects.adminsIntro') }}</p>
      <FormField
        v-model="handle"
        :label="t('projects.handle')"
        :errors="handleErrors"
        placeholder="github.com:octocat"
      />
      <button type="submit" class="btn" :disabled="!handle.includes(':')">
        {{ t('projects.addAdmin') }}
      </button>
    </form>
  </section>
</template>

<style scoped>
.plain {
  list-style: none;
  padding: 0;
  margin: 0 0 var(--space-4);
}
.plain > li {
  padding: var(--space-2) 0;
}
.admin {
  display: flex;
  justify-content: space-between;
  gap: var(--space-3);
  align-items: center;
}
.add-admin {
  max-width: 28rem;
}
.small {
  font-size: var(--font-size-sm);
}
</style>
