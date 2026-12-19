import { defineStore } from 'pinia'
import { ref } from 'vue'

import { api } from '@/api/client'
import type { Project } from '@/api/types'

// The project the visitor is in (for the header's switcher and the
// Participate/Manage toggle) and the projects they take part in.
export const useProjectsStore = defineStore('projects', () => {
  const current = ref<Project | null>(null)
  // The last project visited: instance admin pages keep it in the header.
  const lastSlug = ref<string | null>(null)
  const mine = ref<Project[] | null>(null)

  async function enter(slug: string): Promise<void> {
    lastSlug.value = slug
    if (current.value?.slug === slug) return
    current.value = null
    try {
      const { project } = await api.get<{ project: Project }>(`/projects/${slug}`)
      if (lastSlug.value === slug) current.value = project
    } catch {
      // The page itself reports the error.
    }
  }

  /** Reloads the current project, e.g. after a board was added or removed. */
  async function refresh(): Promise<void> {
    const slug = lastSlug.value
    if (!slug) return
    try {
      const { project } = await api.get<{ project: Project }>(`/projects/${slug}`)
      if (lastSlug.value === slug) current.value = project
    } catch {
      // Keep what we have.
    }
  }

  /** Called by pages that change the project (rename, voting rules). */
  function update(project: Project): void {
    if (current.value?.slug === project.slug) current.value = project
    mine.value = mine.value?.map((p) => (p.slug === project.slug ? project : p)) ?? null
  }

  function forget(slug: string): void {
    if (lastSlug.value === slug) lastSlug.value = null
    if (current.value?.slug === slug) current.value = null
    mine.value = mine.value?.filter((p) => p.slug !== slug) ?? null
  }

  async function loadMine(force = false): Promise<Project[]> {
    if (mine.value && !force) return mine.value
    try {
      mine.value = (await api.get<{ projects: Project[] }>('/projects?mine=1')).projects
    } catch {
      mine.value = []
    }
    return mine.value
  }

  function reset(): void {
    current.value = null
    mine.value = null
  }

  return { current, lastSlug, mine, enter, refresh, update, forget, loadMine, reset }
})
