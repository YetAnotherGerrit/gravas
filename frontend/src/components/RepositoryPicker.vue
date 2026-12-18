<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { ApiError, api, getCsrfToken, postForm } from '@/api/client'
import type { AvailableRepository, Repository } from '@/api/types'
import FormField from '@/components/FormField.vue'
import { useSessionStore } from '@/stores/session'

interface Available {
  repositories: AvailableRepository[]
  install_url: string | null
  can_manage_webhooks: boolean
}

const props = defineProps<{ projectSlug: string; existing: Repository[] }>()
const emit = defineEmits<{ added: [repository: Repository] }>()
const { t, te } = useI18n()
const route = useRoute()
const session = useSessionStore()

// Forges the user has an identity on.
const forges = computed(() =>
  session.forges.filter((f) => session.user?.identities.some((i) => i.forge_instance_id === f.id)),
)
const forgeId = ref<number | null>(null)
const forge = computed(() => forges.value.find((f) => f.id === forgeId.value))
const query = ref('')
const available = ref<Available | null>(null)
const loading = ref(false)
const failure = ref<string | null>(null)
const adding = ref<string | null>(null)
const manualPath = ref('')

const existingPaths = computed(
  () =>
    new Set(
      props.existing.filter((r) => r.forge_instance_id === forgeId.value).map((r) => r.full_path),
    ),
)

function message(e: unknown): string {
  if (e instanceof ApiError && e.code && te(`projects.errors.${e.code}`))
    return t(`projects.errors.${e.code}`)
  return t('common.error')
}

async function load() {
  if (!forgeId.value) return
  loading.value = true
  failure.value = null
  try {
    const q = query.value.trim() ? `?q=${encodeURIComponent(query.value.trim())}` : ''
    available.value = await api.get<Available>(`/forge_instances/${forgeId.value}/repositories${q}`)
  } catch (e) {
    available.value = null
    failure.value = message(e)
  } finally {
    loading.value = false
  }
}

async function add(fullPath: string) {
  adding.value = fullPath
  failure.value = null
  try {
    const response = await api.post<{ repository: Repository }>(
      `/projects/${props.projectSlug}/repositories`,
      {
        forge_instance_id: forgeId.value,
        full_path: fullPath,
      },
    )
    manualPath.value = ''
    emit('added', response.repository)
  } catch (e) {
    failure.value = message(e)
  } finally {
    adding.value = null
  }
}

function grantApi() {
  if (!forgeId.value) return
  postForm(`/auth/${forgeId.value}`, {
    authenticity_token: getCsrfToken() ?? '',
    link: '1',
    scope: 'api',
    return_to: route.fullPath,
  })
}

let debounce: ReturnType<typeof setTimeout> | undefined
watch(query, () => {
  clearTimeout(debounce)
  debounce = setTimeout(load, 300)
})
watch(forgeId, () => {
  available.value = null
  void load()
})
onMounted(() => {
  forgeId.value = forges.value[0]?.id ?? null
})
</script>

<template>
  <div class="repo-picker">
    <div class="row">
      <div class="field">
        <label for="picker-forge">{{ t('picker.forge') }}</label>
        <select id="picker-forge" v-model="forgeId">
          <option v-for="f in forges" :key="f.id" :value="f.id">{{ f.name }} ({{ f.host }})</option>
        </select>
      </div>
      <div class="field grow">
        <label for="picker-q">{{ t('picker.search') }}</label>
        <input
          id="picker-q"
          v-model="query"
          type="search"
          :placeholder="t('picker.searchPlaceholder')"
        />
      </div>
    </div>

    <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>
    <p v-if="loading" role="status">{{ t('picker.loading') }}</p>

    <template v-if="available && !loading">
      <ul v-if="available.repositories.length" class="results">
        <li v-for="repo in available.repositories" :key="repo.forge_repo_id">
          <span class="path">
            {{ repo.full_path }}
            <span v-if="repo.private" class="muted">({{ t('projects.private') }})</span>
          </span>
          <span v-if="!repo.admin" class="muted small">{{ t('picker.notAdmin') }}</span>
          <button
            type="button"
            class="btn btn-small"
            :disabled="!repo.admin || existingPaths.has(repo.full_path) || adding !== null"
            @click="add(repo.full_path)"
          >
            {{ t('picker.add') }} <span class="visually-hidden">{{ repo.full_path }}</span>
          </button>
        </li>
      </ul>
      <p v-else class="muted">{{ t('picker.none') }}</p>

      <p v-if="available.install_url">
        <a :href="available.install_url" target="_blank" rel="noopener noreferrer">{{
          t('picker.installApp')
        }}</a>
      </p>
      <div v-if="forge?.kind === 'gitlab' && !available.can_manage_webhooks" class="notice">
        <p>{{ t('picker.grantApiHelp') }}</p>
        <button type="button" class="btn btn-small" @click="grantApi">
          {{ t('picker.grantApi') }}
        </button>
      </div>
    </template>

    <form class="row manual" @submit.prevent="add(manualPath)">
      <FormField
        v-model="manualPath"
        :label="t('picker.manual')"
        :placeholder="t('picker.searchPlaceholder')"
        class="grow"
      />
      <button type="submit" class="btn" :disabled="!manualPath.trim() || adding !== null">
        {{ t('picker.manualAdd') }}
      </button>
    </form>
  </div>
</template>

<style scoped>
.row {
  display: flex;
  gap: var(--space-3);
  flex-wrap: wrap;
  align-items: flex-end;
}
.grow {
  flex: 1;
  min-width: 12rem;
}
.results {
  list-style: none;
  padding: 0;
  margin: 0 0 var(--space-4);
  max-height: 20rem;
  overflow-y: auto;
}
.results li {
  display: flex;
  gap: var(--space-3);
  align-items: center;
  padding: var(--space-2) 0;
  border-bottom: 1px solid var(--color-border-subtle);
}
.path {
  flex: 1;
  overflow-wrap: anywhere;
}
.small {
  font-size: var(--font-size-sm);
}
.manual {
  margin-top: var(--space-4);
}
.manual .btn {
  margin-bottom: var(--space-4);
}
</style>
