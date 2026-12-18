<script setup lang="ts">
import { computed } from 'vue'

import { labelTextColor } from '@/lib/labels'

const props = defineProps<{ name: string; color?: string | null }>()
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
  <span class="label-chip" :style="style">{{ name }}</span>
</template>

<style scoped>
.label-chip {
  display: inline-block;
  padding: 0 var(--space-2);
  border: 1px solid var(--color-border);
  border-radius: 999px;
  font-size: var(--font-size-sm);
  line-height: 1.6;
  white-space: nowrap;
}
</style>
