import { createRouter, createWebHistory } from 'vue-router'

import { useSessionStore } from '@/stores/session'
import HomeView from '@/views/HomeView.vue'

declare module 'vue-router' {
  interface RouteMeta {
    requiresAuth?: boolean
    requiresAdmin?: boolean
    guestOnly?: boolean
  }
}

export function createAppRouter() {
  const router = createRouter({
    history: createWebHistory(import.meta.env.BASE_URL),
    routes: [
      { path: '/', name: 'home', component: HomeView },
      {
        path: '/login',
        name: 'login',
        component: () => import('@/views/LoginView.vue'),
        meta: { guestOnly: true },
      },
      { path: '/setup', name: 'setup', component: () => import('@/views/SetupView.vue') },
      {
        path: '/account',
        name: 'account',
        component: () => import('@/views/AccountView.vue'),
        meta: { requiresAuth: true },
      },
      // Projects are separate: each has its own landing page (also without
      // login, e.g. linked from a README); only instance admins list them all.
      { path: '/projects', redirect: { name: 'admin-projects' } },
      {
        path: '/projects/:slug',
        name: 'project',
        component: () => import('@/views/projects/ProjectView.vue'),
        props: true,
      },
      {
        path: '/projects/:slug/settings',
        name: 'project-settings',
        component: () => import('@/views/projects/ProjectSettingsView.vue'),
        props: true,
        meta: { requiresAuth: true },
      },
      {
        path: '/projects/:slug/boards/new',
        name: 'board-new',
        component: () => import('@/views/projects/BoardSettingsView.vue'),
        props: true,
        meta: { requiresAuth: true },
      },
      {
        path: '/projects/:slug/boards/:boardId',
        name: 'board',
        component: () => import('@/views/projects/BoardView.vue'),
        props: true,
        meta: { requiresAuth: true },
      },
      {
        // No requiresAuth: public rankings are readable without login; the
        // view sends visitors to the login page when the API asks for it.
        path: '/projects/:slug/boards/:boardId/ranking',
        name: 'board-ranking',
        component: () => import('@/views/projects/RankingView.vue'),
        props: true,
      },
      {
        path: '/projects/:slug/boards/:boardId/vote',
        name: 'board-vote',
        component: () => import('@/views/projects/VoteView.vue'),
        props: true,
        meta: { requiresAuth: true },
      },
      {
        path: '/projects/:slug/boards/:boardId/settings',
        name: 'board-settings',
        component: () => import('@/views/projects/BoardSettingsView.vue'),
        props: true,
        meta: { requiresAuth: true },
      },
      {
        path: '/admin',
        component: () => import('@/views/AdminView.vue'),
        meta: { requiresAuth: true, requiresAdmin: true },
        children: [
          { path: '', redirect: { name: 'admin-users' } },
          {
            path: 'projects',
            name: 'admin-projects',
            component: () => import('@/views/projects/ProjectsView.vue'),
          },
          {
            path: 'users',
            name: 'admin-users',
            component: () => import('@/views/admin/AdminUsers.vue'),
          },
          {
            path: 'forges',
            name: 'admin-forges',
            component: () => import('@/views/admin/AdminForges.vue'),
          },
          {
            path: 'audit',
            name: 'admin-audit',
            component: () => import('@/views/admin/AdminAudit.vue'),
          },
          {
            path: 'status',
            name: 'admin-status',
            component: () => import('@/views/admin/AdminStatus.vue'),
          },
        ],
      },
      {
        path: '/:pathMatch(.*)*',
        name: 'not-found',
        component: () => import('@/views/NotFoundView.vue'),
      },
    ],
  })

  router.beforeEach(async (to) => {
    const session = useSessionStore()
    if (!session.loaded) {
      try {
        await session.load()
      } catch {
        // Server unreachable: public pages still render and show the error.
      }
    }
    if (to.meta.requiresAuth && !session.isLoggedIn) {
      return { name: 'login', query: { return_to: to.fullPath } }
    }
    if (to.meta.requiresAdmin && !session.isAdmin) return { name: 'home' }
    if (to.meta.guestOnly && session.isLoggedIn) return { name: 'home' }
  })

  return router
}

export default createAppRouter()
