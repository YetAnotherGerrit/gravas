<script setup lang="ts">
import { ref } from 'vue'
import { useI18n } from 'vue-i18n'

import type { Issue } from '@/api/types'
import IssueTypeBadge from '@/components/IssueTypeBadge.vue'
import LabelChip from '@/components/LabelChip.vue'

defineProps<{ issue: Issue; chooseLabel: string; shortcut: string; disabled: boolean }>()
const emit = defineEmits<{ choose: [] }>()
const { t } = useI18n()
const expanded = ref(false)
</script>

<template>
  <article class="card matchup-card" :aria-label="issue.title">
    <p class="muted ref">{{ issue.repository }}#{{ issue.number }}</p>
    <h2 class="title">
      <a :href="issue.html_url" target="_blank" rel="noopener noreferrer">{{ issue.title }}</a>
    </h2>
    <div v-if="issue.issue_type || issue.labels.length" class="labels">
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
    </div>
    <!-- body_html is sanitized on the server (MarkdownRenderer). -->
    <!-- eslint-disable vue/no-v-html -->
    <div
      v-if="issue.body_html"
      class="body"
      :class="{ collapsed: !expanded }"
      v-html="issue.body_html"
    />
    <!-- eslint-enable vue/no-v-html -->
    <p v-else class="muted">{{ t('vote.noDescription') }}</p>
    <button
      v-if="issue.body_html"
      type="button"
      class="btn btn-small toggle"
      :aria-expanded="expanded"
      @click="expanded = !expanded"
    >
      {{ expanded ? t('vote.showLess') : t('vote.showMore') }}
    </button>
    <button
      type="button"
      class="btn btn-primary choose"
      :disabled="disabled"
      @click="emit('choose')"
    >
      {{ chooseLabel }} <kbd>{{ shortcut }}</kbd>
    </button>
  </article>
</template>

<style scoped>
.matchup-card {
  display: flex;
  flex-direction: column;
  gap: var(--space-2);
  margin: 0;
  min-width: 0;
}
.ref {
  margin: 0;
  font-size: var(--font-size-sm);
}
.title {
  margin: 0;
  font-size: var(--font-size-lg);
  overflow-wrap: anywhere;
}
.labels {
  display: flex;
  flex-wrap: wrap;
  gap: var(--space-1);
}
.body {
  overflow-wrap: anywhere;
}
.body :deep(img) {
  max-width: 100%;
}
.body :deep(pre) {
  overflow-x: auto;
}
.body.collapsed {
  max-height: 14rem;
  overflow: hidden;
  mask-image: linear-gradient(to bottom, black 70%, transparent);
}
.toggle {
  align-self: flex-start;
}
.choose {
  margin-top: auto;
  width: 100%;
}
kbd {
  font-family: var(--font-mono);
  font-size: var(--font-size-sm);
  opacity: 0.8;
}
</style>
