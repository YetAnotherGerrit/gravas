<script setup lang="ts">
import { useI18n } from 'vue-i18n'

// The issue's type (GitHub issue type, GitLab issue/incident/task), shown
// before the labels and styled apart from them.
defineProps<{ type: string }>()
const { t } = useI18n()
</script>

<template>
  <span class="issue-type"
    ><span class="visually-hidden">{{ t('issue.type') }}: </span>{{ type }}</span
  >
</template>

<style scoped>
.issue-type {
  display: inline-block;
  padding: 0 var(--space-2);
  border: 1px solid var(--color-text-muted);
  border-radius: var(--radius-sm);
  font-size: var(--font-size-sm);
  font-weight: 600;
  line-height: 1.6;
  white-space: nowrap;
}
</style>
