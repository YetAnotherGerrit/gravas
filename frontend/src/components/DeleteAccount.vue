<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import { useSessionStore } from '@/stores/session'

// Deleting the account: personal data goes, votes stay anonymously. Blocked
// while the user is the only admin of a project or the last instance admin.
interface Deletion {
  blocked: boolean
  last_instance_admin: boolean
  sole_admin_projects: { slug: string; name: string }[]
  connected_repositories: string[]
}

const { t } = useI18n()
const router = useRouter()
const session = useSessionStore()
const deletion = ref<Deletion | null>(null)
const failure = ref<string | null>(null)
const busy = ref(false)

async function remove() {
  if (!window.confirm(t('account.deleteConfirm'))) return
  busy.value = true
  failure.value = null
  try {
    await api.delete('/account')
    await session.load()
    await router.push('/')
  } catch (e) {
    failure.value = e instanceof ApiError && e.serverMessage ? e.serverMessage : t('common.error')
  } finally {
    busy.value = false
  }
}

onMounted(async () => {
  try {
    deletion.value = (await api.get<{ deletion: Deletion }>('/account')).deletion
  } catch {
    failure.value = t('common.error')
  }
})
</script>

<template>
  <section class="card" aria-labelledby="delete-heading">
    <h2 id="delete-heading">{{ t('account.deleteTitle') }}</h2>
    <p>{{ t('account.deleteIntro') }}</p>
    <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>
    <template v-if="deletion">
      <div v-if="deletion.blocked" class="notice" data-testid="delete-blocked">
        <p>{{ t('account.deleteBlocked') }}</p>
        <ul>
          <li v-if="deletion.last_instance_admin">{{ t('account.lastInstanceAdmin') }}</li>
          <li v-for="project in deletion.sole_admin_projects" :key="project.slug">
            <RouterLink :to="`/projects/${project.slug}/settings`">{{ project.name }}</RouterLink>
            — {{ t('account.soleAdmin') }}
          </li>
        </ul>
      </div>
      <p v-if="deletion.connected_repositories.length" class="notice">
        {{
          t('account.connectedRepositories', {
            repositories: deletion.connected_repositories.join(', '),
          })
        }}
      </p>
      <button
        type="button"
        class="btn btn-danger"
        :disabled="deletion.blocked || busy"
        @click="remove"
      >
        {{ t('account.delete') }}
      </button>
    </template>
  </section>
</template>
