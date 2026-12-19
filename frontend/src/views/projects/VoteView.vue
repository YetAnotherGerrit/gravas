<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'

import { ApiError, api } from '@/api/client'
import type { Board, MatchupResponse, VoteChoice } from '@/api/types'
import BoardTabs from '@/components/BoardTabs.vue'
import MatchupCard from '@/components/MatchupCard.vue'

const props = defineProps<{ slug: string; boardId: string }>()
const { t, locale } = useI18n()

const base = computed(() => `/projects/${props.slug}/boards/${props.boardId}`)
const board = ref<Board | null>(null)
const state = ref<MatchupResponse | null>(null)
const busy = ref(false)
const notice = ref<string | null>(null)
const failure = ref<string | null>(null)
const announcement = ref('')
const heading = ref<HTMLElement | null>(null)

const matchup = computed(() => state.value?.matchup ?? null)
const progress = computed(() => state.value?.progress ?? null)

async function show(response: MatchupResponse, announce: boolean) {
  state.value = response
  if (!announce) return
  announcement.value = response.matchup
    ? t('vote.next', { left: response.matchup.left.title, right: response.matchup.right.title })
    : t('vote.doneTitle')
  await nextTick()
  heading.value?.focus()
}

async function load() {
  try {
    const [b, m] = await Promise.all([
      api.get<{ board: Board }>(base.value),
      api.get<MatchupResponse>(`${base.value}/matchup`),
    ])
    board.value = b.board
    await show(m, false)
  } catch (e) {
    // 403: the project's voter rules exclude this person; say why.
    failure.value =
      e instanceof ApiError && e.status === 403
        ? (e.serverMessage ?? t('common.error'))
        : t('common.error')
  }
}

async function submit(path: 'vote' | 'skip', choice?: VoteChoice) {
  if (busy.value || !matchup.value) return
  busy.value = true
  notice.value = null
  try {
    const body = choice ? { token: matchup.value.token, choice } : { token: matchup.value.token }
    await show(await api.post<MatchupResponse>(`${base.value}/matchup/${path}`, body), true)
  } catch (e) {
    // Expired or already used matchup, or an issue left the board: explain
    // and continue with a fresh pair.
    if (e instanceof ApiError && e.status < 500 && e.code) {
      notice.value = e.serverMessage ?? t('common.error')
      await show(await api.get<MatchupResponse>(`${base.value}/matchup`), true)
    } else {
      failure.value = t('common.error')
    }
  } finally {
    busy.value = false
  }
}

const vote = (choice: VoteChoice) => submit('vote', choice)
const skip = () => submit('skip')

function onKey(event: KeyboardEvent) {
  if (event.altKey || event.ctrlKey || event.metaKey || event.repeat) return
  const target = event.target
  if (target instanceof Element && target.closest('input, textarea, select, [contenteditable]'))
    return
  const actions: Record<string, () => void> = {
    ArrowLeft: () => vote('left'),
    '1': () => vote('left'),
    ArrowRight: () => vote('right'),
    '2': () => vote('right'),
    t: () => vote('tie'),
    '=': () => vote('tie'),
    s: () => skip(),
  }
  const action = actions[event.key]
  if (!action || !matchup.value) return
  event.preventDefault()
  action()
}

onMounted(() => {
  window.addEventListener('keydown', onKey)
  void load()
})
onBeforeUnmount(() => window.removeEventListener('keydown', onKey))
</script>

<template>
  <BoardTabs
    v-if="board"
    :slug="slug"
    :board-id="boardId"
    :name="board.name"
    :can-vote="true"
    :can-view-ranking="board.can_view_ranking"
  />
  <p v-if="failure" role="alert" class="notice danger">{{ failure }}</p>
  <p class="visually-hidden" aria-live="polite">{{ announcement }}</p>

  <template v-if="board && state">
    <h1 ref="heading" tabindex="-1" class="prompt">{{ t('vote.question') }}</h1>

    <div v-if="progress" class="progress">
      <label for="vote-progress">
        {{ t('vote.progress', { percent: progress.percent, votes: progress.votes }) }}
        <template v-if="progress.confidence !== null">
          · {{ t('vote.confidence', { percent: Math.round(progress.confidence * 100) }) }}
        </template>
      </label>
      <progress id="vote-progress" :value="progress.covered" :max="Math.max(progress.target, 1)">
        {{ progress.percent }}%
      </progress>
    </div>

    <p v-if="notice" role="status" class="notice">{{ notice }}</p>

    <template v-if="matchup">
      <div class="pair" :aria-busy="busy">
        <MatchupCard
          :key="`l${matchup.left.id}`"
          :issue="matchup.left"
          :choose-label="t('vote.chooseLeft')"
          shortcut="1 / ←"
          :disabled="busy"
          data-testid="left"
          @choose="vote('left')"
        />
        <MatchupCard
          :key="`r${matchup.right.id}`"
          :issue="matchup.right"
          :choose-label="t('vote.chooseRight')"
          shortcut="2 / →"
          :disabled="busy"
          data-testid="right"
          @choose="vote('right')"
        />
      </div>
      <div class="btn-row actions">
        <button type="button" class="btn" :disabled="busy" @click="vote('tie')">
          {{ t('vote.tie') }} <kbd>T</kbd>
        </button>
        <button type="button" class="btn" :disabled="busy" @click="skip">
          {{ t('vote.skip') }} <kbd>S</kbd>
        </button>
      </div>
      <p class="muted small">{{ t('vote.help') }}</p>
    </template>

    <section v-else class="card done" data-testid="vote-done">
      <h2>{{ t('vote.doneTitle') }}</h2>
      <p v-if="progress && progress.issues < 2">{{ t('vote.tooFew') }}</p>
      <p v-else>{{ t('vote.doneText', { votes: progress?.votes ?? 0 }) }}</p>
      <p v-if="state.next_eligible_at">
        {{
          t('vote.nextEligible', {
            date: new Date(state.next_eligible_at).toLocaleDateString(locale, {
              dateStyle: 'medium',
            }),
          })
        }}
      </p>
      <RouterLink
        v-if="board.can_view_ranking"
        :to="`/projects/${slug}/boards/${boardId}`"
        class="btn"
        >{{ t('vote.seeRanking') }}</RouterLink
      >
    </section>
  </template>
</template>

<style scoped>
.prompt {
  font-size: var(--font-size-xl);
}
.prompt:focus {
  outline: none;
}
.progress {
  display: grid;
  gap: var(--space-1);
  margin-bottom: var(--space-4);
  font-size: var(--font-size-sm);
  color: var(--color-text-muted);
}
.progress progress {
  width: 100%;
  height: 0.5rem;
  accent-color: var(--color-accent);
}
.pair {
  display: grid;
  grid-template-columns: 1fr;
  gap: var(--space-4);
}
@media (min-width: 48rem) {
  .pair {
    grid-template-columns: 1fr 1fr;
  }
}
.pair[aria-busy='true'] {
  opacity: 0.6;
}
.actions {
  justify-content: center;
  margin-top: var(--space-4);
}
.small {
  font-size: var(--font-size-sm);
  text-align: center;
}
kbd {
  font-family: var(--font-mono);
  font-size: var(--font-size-sm);
  color: var(--color-text-muted);
}
</style>
