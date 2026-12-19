<script setup lang="ts">
import { computed, useId } from 'vue'

const props = withDefaults(
  defineProps<{
    label: string
    type?: string
    help?: string
    errors?: string[]
    required?: boolean
    autocomplete?: string
    placeholder?: string
    multiline?: boolean
    disabled?: boolean
  }>(),
  { type: 'text', help: undefined, errors: () => [], autocomplete: 'off', placeholder: undefined },
)
const model = defineModel<string | number>({ default: '' })

const id = useId()
const helpId = `${id}-help`
const errorId = `${id}-error`
const describedBy = computed(
  () =>
    [props.help ? helpId : null, props.errors.length ? errorId : null].filter(Boolean).join(' ') ||
    undefined,
)
</script>

<template>
  <div class="field" :class="{ invalid: errors.length > 0 }">
    <label :for="id"> {{ label }}<span v-if="required" aria-hidden="true"> *</span> </label>
    <textarea
      v-if="multiline"
      :id="id"
      v-model="model"
      :required="required"
      :aria-invalid="errors.length > 0 || undefined"
      :aria-describedby="describedBy"
      rows="4"
    />
    <input
      v-else
      :id="id"
      v-model="model"
      :type="type"
      :required="required"
      :disabled="disabled"
      :autocomplete="autocomplete"
      :placeholder="placeholder"
      :aria-invalid="errors.length > 0 || undefined"
      :aria-describedby="describedBy"
    />
    <p v-if="help" :id="helpId" class="help">{{ help }}</p>
    <p v-if="errors.length" :id="errorId" class="error">{{ errors.join(', ') }}</p>
  </div>
</template>
