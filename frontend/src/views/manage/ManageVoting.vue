<script setup lang="ts">
import ProjectVotingSettings from '@/components/ProjectVotingSettings.vue'
import { useProjectsStore } from '@/stores/projects'

// Who may vote, and when voters are asked again.
const projects = useProjectsStore()
</script>

<template>
  <ProjectVotingSettings
    v-if="projects.current"
    :project="projects.current"
    @saved="projects.update($event)"
  />
</template>
