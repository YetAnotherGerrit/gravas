<script setup lang="ts">
import WeightsEditor from '@/components/WeightsEditor.vue'

// Vote weights per role and per voter, and the list of voters.
defineProps<{ slug: string }>()
</script>

<template>
  <WeightsEditor :project-slug="slug" />
</template>
