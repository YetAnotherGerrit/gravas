<script setup lang="ts">
import { onMounted, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import type { Invite, Project, VoterMode } from '@/api/types'
import FormField from '@/components/FormField.vue'

// Project admins: rules for voting on all boards of the project — who may
// vote, when decided pairs come back — and the invite list.
const props = defineProps<{ project: Project }>()
const emit = defineEmits<{ saved: [project: Project] }>()
const { t } = useI18n()

const MODES: VoterMode[] = ['logged_in', 'members', 'invited']
const mode = ref<VoterMode>(props.project.voter_policy.mode)
const minAge = ref(
  props.project.voter_policy.min_account_age_days
    ? String(props.project.voter_policy.min_account_age_days)
    : '',
)
const revoteAfter = ref(
  props.project.revote_after_days ? String(props.project.revote_after_days) : '',
)
const errors = ref<Record<string, string[]>>({})
const failure = ref<string | null>(null)
const saved = ref(false)
const saving = ref(false)

const invites = ref<Invite[]>([])
const handle = ref('')
const inviteError = ref<string | null>(null)
const invitesUrl = `/projects/${props.project.slug}/invites`

async function save() {
  saving.value = true
  saved.value = false
  errors.value = {}
  failure.value = null
  try {
    const { project } = await api.patch<{ project: Project }>(`/projects/${props.project.slug}`, {
      project: {
        revote_after_days: revoteAfter.value,
        voter_policy: { mode: mode.value, min_account_age_days: minAge.value },
      },
    })
    saved.value = true
    emit('saved', project)
  } catch (e) {
    if (e instanceof ApiError) {
      errors.value = e.fields
      failure.value = e.serverMessage ?? t('common.error')
    }
  } finally {
    saving.value = false
  }
}

async function loadInvites() {
  invites.value = (await api.get<{ invites: Invite[] }>(invitesUrl)).invites
}

async function invite() {
  inviteError.value = null
  try {
    invites.value = (
      await api.post<{ invites: Invite[] }>(invitesUrl, { handle: handle.value })
    ).invites
    handle.value = ''
  } catch (e) {
    inviteError.value =
      e instanceof ApiError ? (e.serverMessage ?? t('common.error')) : t('common.error')
  }
}

async function uninvite(entry: Invite) {
  invites.value = (await api.delete<{ invites: Invite[] }>(`${invitesUrl}/${entry.id}`)).invites
}

watch(mode, (value) => {
  if (value === 'invited') void loadInvites()
})
onMounted(() => {
  if (mode.value === 'invited') void loadInvites()
})
</script>

<template>
  <section class="card" aria-labelledby="voting-settings-heading">
    <h2 id="voting-settings-heading">{{ t('projects.voting') }}</h2>
    <form novalidate @submit.prevent="save">
      <fieldset class="modes">
        <legend>{{ t('projects.whoCanVote') }}</legend>
        <label v-for="m in MODES" :key="m" class="radio">
          <input v-model="mode" type="radio" name="voter-mode" :value="m" />
          <span>
            {{ t(`projects.voterModes.${m}`) }}<br />
            <span class="muted small">{{ t(`projects.voterModes.${m}Help`) }}</span>
          </span>
        </label>
      </fieldset>
      <FormField
        v-model="minAge"
        type="number"
        :label="t('projects.minAccountAge')"
        :help="t('projects.minAccountAgeHelp')"
        :errors="errors.voter_policy"
      />
      <FormField
        v-model="revoteAfter"
        type="number"
        :label="t('projects.revoteAfter')"
        :help="t('projects.revoteAfterHelp')"
        :errors="errors.revote_after_days"
      />
      <p class="muted small">{{ t('projects.votingRulesNote') }}</p>
      <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>
      <p v-if="saved" role="status" class="notice success">{{ t('projects.votingSaved') }}</p>
      <button type="submit" class="btn" :disabled="saving">{{ t('common.save') }}</button>
    </form>

    <section v-if="mode === 'invited'" class="invites" aria-labelledby="invites-heading">
      <h3 id="invites-heading">{{ t('projects.invites') }}</h3>
      <p class="muted small">{{ t('projects.invitesIntro') }}</p>
      <ul v-if="invites.length" class="plain" data-testid="invites">
        <li v-for="entry in invites" :key="entry.id" class="invite">
          <span>{{ entry.handle }}</span>
          <button type="button" class="btn btn-small" @click="uninvite(entry)">
            {{ t('projects.uninvite') }} <span class="visually-hidden">{{ entry.handle }}</span>
          </button>
        </li>
      </ul>
      <p v-else class="muted">{{ t('projects.noInvites') }}</p>
      <form class="add-invite" @submit.prevent="invite">
        <FormField
          v-model="handle"
          :label="t('projects.handle')"
          :errors="inviteError ? [inviteError] : []"
          placeholder="github.com:octocat"
        />
        <button type="submit" class="btn" :disabled="!handle.includes(':')">
          {{ t('projects.invite') }}
        </button>
      </form>
    </section>
  </section>
</template>

<style scoped>
.modes {
  border: none;
  padding: 0;
  margin: 0 0 var(--space-4);
  display: grid;
  gap: var(--space-2);
}
.modes legend {
  font-weight: 600;
  margin-bottom: var(--space-2);
}
.radio {
  display: flex;
  gap: var(--space-2);
  align-items: flex-start;
}
.small {
  font-size: var(--font-size-sm);
}
.invites {
  margin-top: var(--space-6);
}
.plain {
  list-style: none;
  padding: 0;
}
.invite {
  display: flex;
  justify-content: space-between;
  align-items: center;
  padding: var(--space-2) 0;
  border-bottom: 1px solid var(--color-border-subtle);
}
.add-invite {
  display: flex;
  gap: var(--space-3);
  align-items: flex-end;
  flex-wrap: wrap;
}
</style>
