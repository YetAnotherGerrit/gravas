<script setup lang="ts">
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'

// The two sections of a board for voters: its issues (in ranked order where
// the voter may see the ranking) and voting. They replace "back" links: the
// project's landing page is in the header.
const props = defineProps<{
  slug: string
  boardId: string | number
  name: string
  canVote: boolean
  canViewRanking: boolean
}>()
const { t } = useI18n()
const base = `/projects/${props.slug}/boards/${props.boardId}`
</script>

<template>
  <nav class="board-tabs" :aria-label="t('board.sections', { board: name })">
    <span class="board-name">{{ name }}</span>
    <RouterLink :to="base" exact-active-class="on">{{
      canViewRanking ? t('ranking.title') : t('board.issues')
    }}</RouterLink>
    <RouterLink v-if="canVote" :to="`${base}/vote`" exact-active-class="on">{{
      t('vote.title')
    }}</RouterLink>
  </nav>
</template>

<style scoped>
.board-tabs {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: var(--space-1);
  border-bottom: 1px solid var(--color-border-subtle);
  margin-bottom: var(--space-6);
}
.board-name {
  font-weight: 700;
  margin-right: var(--space-4);
}
.board-tabs a {
  padding: var(--space-2) var(--space-3);
  min-height: 2.75rem;
  display: flex;
  align-items: center;
  color: var(--color-text-muted);
  text-decoration: none;
  border-bottom: 3px solid transparent;
  margin-bottom: -1px;
}
.board-tabs a:hover {
  color: var(--color-text);
}
.board-tabs a.on {
  color: var(--color-text);
  font-weight: 600;
  border-bottom-color: var(--color-accent);
}
</style>
