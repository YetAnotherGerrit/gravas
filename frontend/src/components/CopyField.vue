<script setup lang="ts">
import { ref, useId } from 'vue'
import { useI18n } from 'vue-i18n'

defineProps<{ label: string; value: string }>()
const { t } = useI18n()
const id = useId()
const copied = ref(false)

async function copy(value: string) {
  try {
    await navigator.clipboard.writeText(value)
    copied.value = true
    setTimeout(() => (copied.value = false), 2000)
  } catch {
    // Clipboard blocked (insecure context): the value stays selectable.
  }
}
</script>

<template>
  <div class="field">
    <label :for="id">{{ label }}</label>
    <div class="copy-row">
      <input
        :id="id"
        :value="value"
        readonly
        class="mono"
        @focus="($event.target as HTMLInputElement).select()"
      />
      <button type="button" class="btn" @click="copy(value)">
        {{ copied ? t('common.copied') : t('common.copy') }}
      </button>
    </div>
    <span class="visually-hidden" aria-live="polite">{{ copied ? t('common.copied') : '' }}</span>
  </div>
</template>

<style scoped>
.copy-row {
  display: flex;
  gap: var(--space-2);
}
.copy-row input {
  flex: 1;
}
</style>
