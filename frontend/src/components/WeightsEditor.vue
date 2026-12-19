<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import type { ForgeRole, Voter, Weights } from '@/api/types'

// Project admins: vote weight per forge role and per-voter overrides.
// Applied retroactively; the server recomputes the rankings.
const props = defineProps<{ projectSlug: string }>()
const { t } = useI18n()

const ROLES: ForgeRole[] = ['admin', 'maintain', 'write', 'triage', 'read', 'none']
const weights = ref<Weights | null>(null)
const roleForm = reactive<Record<string, string>>({})
const overrideForm = reactive<Record<number, string>>({})
const failure = ref<string | null>(null)
const saved = ref(false)
const url = `/projects/${props.projectSlug}/weights`

function show(data: Weights) {
  weights.value = data
  for (const role of ROLES) roleForm[role] = String(data.role_weights[role])
  for (const voter of data.voters)
    overrideForm[voter.id] = voter.override === null ? '' : String(voter.override)
}

async function run(request: () => Promise<Weights>) {
  failure.value = null
  saved.value = false
  try {
    show(await request())
    saved.value = true
  } catch (e) {
    failure.value =
      e instanceof ApiError ? (e.serverMessage ?? t('common.error')) : t('common.error')
  }
}

const saveRoles = () => run(() => api.patch<Weights>(url, { role_weights: { ...roleForm } }))
async function voidVotes(voter: Voter) {
  const reason = window.prompt(t('weights.voidPrompt', { name: voter.name, count: voter.votes }))
  if (reason === null) return
  await run(() => api.post<Weights>(`${url}/voters/${voter.id}/void`, { reason }))
}

const restoreVotes = (voter: Voter) =>
  run(() => api.post<Weights>(`${url}/voters/${voter.id}/restore`))

const saveOverride = (voter: Voter) =>
  run(() => api.put<Weights>(`${url}/voters/${voter.id}`, { weight: overrideForm[voter.id] }))

onMounted(() => run(() => api.get<Weights>(url)).then(() => (saved.value = false)))
</script>

<template>
  <section class="card" aria-labelledby="weights-heading">
    <h2 id="weights-heading">{{ t('weights.title') }}</h2>
    <p class="muted small">{{ t('weights.intro') }}</p>
    <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>
    <p v-if="saved" role="status" class="notice success">{{ t('weights.saved') }}</p>

    <form v-if="weights" class="roles" @submit.prevent="saveRoles">
      <div v-for="role in ROLES" :key="role" class="field">
        <label :for="`weight-${role}`">{{ t(`weights.roles.${role}`) }}</label>
        <input
          :id="`weight-${role}`"
          v-model="roleForm[role]"
          type="number"
          min="0"
          max="100"
          step="0.1"
        />
      </div>
      <button type="submit" class="btn">{{ t('weights.saveRoles') }}</button>
    </form>

    <template v-if="weights">
      <h3>{{ t('weights.voters') }}</h3>
      <p v-if="!weights.voters.length" class="muted">{{ t('weights.noVoters') }}</p>
      <table v-else class="voters">
        <thead>
          <tr>
            <th scope="col">{{ t('weights.voter') }}</th>
            <th scope="col">{{ t('weights.role') }}</th>
            <th scope="col" class="num">{{ t('weights.votes') }}</th>
            <th scope="col">{{ t('weights.activity') }}</th>
            <th scope="col">{{ t('weights.override') }}</th>
            <th scope="col" class="num">{{ t('weights.effective') }}</th>
            <th scope="col">
              <span class="visually-hidden">{{ t('weights.actions') }}</span>
            </th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="voter in weights.voters" :key="voter.id" :data-testid="`voter-${voter.id}`">
            <td>
              {{ voter.name }}
              <span class="muted small">{{ voter.logins.join(', ') }}</span>
            </td>
            <td>{{ t(`weights.roles.${voter.role}`) }}</td>
            <td class="num">
              {{ voter.votes }}
              <span v-if="voter.voided" class="muted small">{{
                t('weights.voidedCount', { count: voter.voided })
              }}</span>
            </td>
            <td class="small">
              {{ t('weights.activityText', { day: voter.votes_24h, peak: voter.peak_hour }) }}
              <span v-if="voter.unusual" class="flag" :title="t('weights.unusualHelp')">{{
                t('weights.unusual')
              }}</span>
            </td>
            <td>
              <form class="override" @submit.prevent="saveOverride(voter)">
                <label :for="`override-${voter.id}`" class="visually-hidden">{{
                  t('weights.overrideFor', { name: voter.name })
                }}</label>
                <input
                  :id="`override-${voter.id}`"
                  v-model="overrideForm[voter.id]"
                  type="number"
                  min="0"
                  max="100"
                  step="0.1"
                  :placeholder="t('weights.noOverride')"
                />
                <button type="submit" class="btn btn-small">
                  {{ t('common.save') }}
                  <span class="visually-hidden">{{ voter.name }}</span>
                </button>
              </form>
            </td>
            <td class="num">
              {{ voter.eligible ? voter.weight : 0 }}
              <span v-if="!voter.eligible" class="muted small">{{
                t(`weights.blocked.${voter.blocked_reason ?? 'not_member'}`)
              }}</span>
            </td>
            <td>
              <button
                v-if="voter.votes"
                type="button"
                class="btn btn-small btn-danger"
                @click="voidVotes(voter)"
              >
                {{ t('weights.void') }} <span class="visually-hidden">{{ voter.name }}</span>
              </button>
              <button
                v-if="voter.voided"
                type="button"
                class="btn btn-small"
                @click="restoreVotes(voter)"
              >
                {{ t('weights.restore') }} <span class="visually-hidden">{{ voter.name }}</span>
              </button>
            </td>
          </tr>
        </tbody>
      </table>
    </template>
  </section>
</template>

<style scoped>
.small {
  font-size: var(--font-size-sm);
}
.roles {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(10rem, 1fr));
  gap: var(--space-3);
  align-items: end;
  margin-bottom: var(--space-6);
}
.roles input {
  width: 100%;
}
.voters {
  width: 100%;
  border-collapse: collapse;
}
.voters th,
.voters td {
  padding: var(--space-2);
  border-bottom: 1px solid var(--color-border-subtle);
  text-align: left;
}
.voters th {
  font-size: var(--font-size-sm);
  color: var(--color-text-muted);
}
.num {
  text-align: right !important;
}
.flag {
  display: inline-block;
  margin-left: var(--space-1);
  padding: 0 var(--space-2);
  border-radius: var(--radius-sm);
  background: var(--color-danger);
  color: var(--color-on-accent);
  font-weight: 600;
}
.override {
  display: flex;
  gap: var(--space-2);
}
.override input {
  width: 6rem;
}
</style>
