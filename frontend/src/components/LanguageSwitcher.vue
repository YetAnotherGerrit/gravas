<script setup lang="ts">
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'

import { SUPPORTED_LOCALES, setLocale, type Locale } from '@/i18n'

const { t, locale } = useI18n()

const selected = computed({
  get: () => locale.value as Locale,
  set: (value: Locale) => setLocale(value),
})
</script>

<template>
  <label class="language">
    <span class="visually-hidden">{{ t('language.label') }}</span>
    <select v-model="selected" data-testid="language-select">
      <option v-for="code in SUPPORTED_LOCALES" :key="code" :value="code" :lang="code">
        {{ t(`language.${code}`) }}
      </option>
    </select>
  </label>
</template>

<style scoped>
select {
  padding: var(--space-1) var(--space-2);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-sm);
  background: var(--color-surface-raised);
}
</style>
