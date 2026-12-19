<script setup lang="ts">
import { useI18n } from 'vue-i18n'

import type { Issue } from '@/api/types'
import IssueTypeBadge from '@/components/IssueTypeBadge.vue'
import LabelChip from '@/components/LabelChip.vue'

defineProps<{ issue: Issue }>()
const { t } = useI18n()
</script>

<template>
  <div class="issue-row">
    <div class="main">
      <a :href="issue.html_url" target="_blank" rel="noopener noreferrer" class="title">{{
        issue.title
      }}</a>
      <span class="muted ref">{{ issue.repository }}#{{ issue.number }}</span>
    </div>
    <div class="meta">
      <IssueTypeBadge
        v-if="issue.issue_type"
        :type="issue.issue_type"
        :color="issue.issue_type_color"
      />
      <LabelChip
        v-for="label in issue.labels"
        :key="label.name"
        :name="label.name"
        :color="label.color"
      />
      <span v-if="issue.milestone" class="muted">{{
        t('issue.milestone', { name: issue.milestone })
      }}</span>
      <span v-if="issue.assignees.length" class="muted">
        {{ t('issue.assignees', { names: issue.assignees.join(', ') }) }}
      </span>
    </div>
    <slot />
  </div>
</template>

<style scoped>
.issue-row {
  display: grid;
  grid-template-columns: 1fr auto;
  gap: var(--space-1) var(--space-4);
  padding: var(--space-3) 0;
  border-bottom: 1px solid var(--color-border-subtle);
}
.main {
  display: flex;
  flex-wrap: wrap;
  gap: var(--space-2);
  align-items: baseline;
}
.title {
  font-weight: 600;
}
.ref {
  font-size: var(--font-size-sm);
}
.meta {
  grid-column: 1;
  display: flex;
  flex-wrap: wrap;
  gap: var(--space-2);
  align-items: center;
  font-size: var(--font-size-sm);
}
.issue-row > :deep(:nth-child(3)) {
  grid-column: 2;
  grid-row: 1 / span 2;
  align-self: center;
}
</style>
