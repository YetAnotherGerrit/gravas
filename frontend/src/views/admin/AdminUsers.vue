<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import type { User } from '@/api/types'
import { formatDateTime } from '@/lib/format'
import { useSessionStore } from '@/stores/session'

interface UsersPage {
  users: User[]
  page: number
  per_page: number
  total: number
}

const { t } = useI18n()
const session = useSessionStore()

const query = ref('')
const page = ref(1)
const data = ref<UsersPage | null>(null)
const failure = ref<string | null>(null)
const pages = computed(() =>
  data.value ? Math.max(1, Math.ceil(data.value.total / data.value.per_page)) : 1,
)

async function load() {
  failure.value = null
  try {
    const params = new URLSearchParams({ page: String(page.value) })
    if (query.value) params.set('q', query.value)
    data.value = await api.get<UsersPage>(`/admin/users?${params}`)
  } catch {
    failure.value = t('common.error')
  }
}

let debounce: ReturnType<typeof setTimeout> | undefined
watch(query, () => {
  clearTimeout(debounce)
  debounce = setTimeout(() => {
    page.value = 1
    void load()
  }, 250)
})
watch(page, load)

async function setAdmin(user: User, admin: boolean) {
  failure.value = null
  try {
    const response = await api.patch<{ user: User }>(`/admin/users/${user.id}`, {
      user: { instance_admin: admin },
    })
    Object.assign(user, response.user)
    if (user.id === session.user?.id) await session.load()
  } catch (e) {
    failure.value = e instanceof ApiError && e.serverMessage ? e.serverMessage : t('common.error')
  }
}

onMounted(load)
</script>

<template>
  <div class="field search">
    <label for="user-search">{{ t('admin.usersSearch') }}</label>
    <input id="user-search" v-model="query" type="search" autocomplete="off" />
  </div>
  <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>

  <div v-if="data" class="table-wrap">
    <table v-if="data.users.length">
      <thead>
        <tr>
          <th scope="col">{{ t('admin.users') }}</th>
          <th scope="col">{{ t('account.identities') }}</th>
          <th scope="col">{{ t('admin.lastLogin') }}</th>
          <th scope="col">{{ t('admin.isAdmin') }}</th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="user in data.users" :key="user.id">
          <td>
            {{ user.name }}
            <span v-if="user.id === session.user?.id" class="muted">{{ t('admin.you') }}</span>
          </td>
          <td>
            <span v-for="identity in user.identities" :key="identity.id" class="identity">
              {{ identity.login }} <span class="muted">@{{ identity.forge }}</span>
            </span>
          </td>
          <td>{{ user.last_login_at ? formatDateTime(user.last_login_at) : t('admin.never') }}</td>
          <td>
            <button
              type="button"
              class="btn btn-small"
              :class="{ 'btn-danger': user.instance_admin }"
              @click="setAdmin(user, !user.instance_admin)"
            >
              {{ user.instance_admin ? t('admin.removeAdmin') : t('admin.makeAdmin') }}
              <span class="visually-hidden">{{ user.name }}</span>
            </button>
          </td>
        </tr>
      </tbody>
    </table>
    <p v-else class="muted">{{ t('admin.noUsers') }}</p>

    <nav v-if="pages > 1" class="btn-row pager" aria-label="pagination">
      <button type="button" class="btn btn-small" :disabled="page <= 1" @click="page--">
        {{ t('common.previous') }}
      </button>
      <span>{{ t('common.pageOf', { page, pages }) }}</span>
      <button type="button" class="btn btn-small" :disabled="page >= pages" @click="page++">
        {{ t('common.next') }}
      </button>
    </nav>
  </div>
  <p v-else-if="!failure" role="status">{{ t('common.loading') }}</p>
</template>

<style scoped>
.search {
  max-width: 24rem;
}
.identity {
  display: block;
}
.pager {
  margin-top: var(--space-4);
  align-items: center;
}
</style>
