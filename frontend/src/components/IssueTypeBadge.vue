<script setup lang="ts">
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'

import { labelTextColor } from '@/lib/labels'

// The issue's type (GitHub issue type, GitLab issue/incident/task), shown
// before the labels and styled apart from them: square corners, bold. GitHub
// types have a color; GitLab types are shown outlined.
const props = defineProps<{ type: string; color?: string | null }>()
const { t } = useI18n()
const style = computed(() =>
  props.color
    ? {
        backgroundColor: props.color,
        color: labelTextColor(props.color),
        borderColor: 'transparent',
      }
    : {},
)
</script>

<template>
  <span class="issue-type" :style="style"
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
