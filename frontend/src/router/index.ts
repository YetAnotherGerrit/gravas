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
      {
        path: '/admin',
        component: () => import('@/views/AdminView.vue'),
        meta: { requiresAuth: true, requiresAdmin: true },
        children: [
          { path: '', redirect: { name: 'admin-users' } },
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
