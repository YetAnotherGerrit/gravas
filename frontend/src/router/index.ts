import { createRouter, createWebHistory } from 'vue-router'

import { useSessionStore } from '@/stores/session'
import HomeView from '@/views/HomeView.vue'

declare module 'vue-router' {
  interface RouteMeta {
    requiresAuth?: boolean
    requiresAdmin?: boolean
    /** Part of the Manage area (dark header, side menu). */
    manage?: boolean
    /** i18n key of the Manage page's heading. */
    title?: string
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
      // The landing page is the project's root; voting and managing are two
      // separate areas below it.
      { path: '/projects', redirect: { name: 'admin-projects' } },
      {
        path: '/projects/:slug',
        name: 'project',
        component: () => import('@/views/projects/ProjectView.vue'),
        props: true,
      },
      {
        // No requiresAuth: public boards (their ranking) are readable without
        // login; the view asks for login when the API does.
        path: '/projects/:slug/boards/:boardId',
        name: 'board',
        component: () => import('@/views/projects/BoardView.vue'),
        props: true,
      },
      {
        // The ranking used to be a page of its own; links to it keep working.
        path: '/projects/:slug/boards/:boardId/ranking',
        redirect: (to) => ({ name: 'board', params: to.params }),
      },
      {
        path: '/projects/:slug/boards/:boardId/vote',
        name: 'board-vote',
        component: () => import('@/views/projects/VoteView.vue'),
        props: true,
        meta: { requiresAuth: true },
      },
      {
        path: '/projects/:slug/manage',
        component: () => import('@/views/manage/ManageLayout.vue'),
        props: true,
        meta: { requiresAuth: true, manage: true },
        children: [
          {
            path: '',
            name: 'manage',
            redirect: (to) => ({ name: 'manage-general', params: to.params }),
          },
          {
            path: 'general',
            name: 'manage-general',
            component: () => import('@/views/manage/ManageGeneral.vue'),
            props: true,
            meta: { title: 'manage.general' },
          },
          {
            path: 'repositories',
            name: 'manage-repositories',
            component: () => import('@/views/manage/ManageRepositories.vue'),
            props: true,
            meta: { title: 'projects.repositories' },
          },
          {
            path: 'admins',
            name: 'manage-admins',
            component: () => import('@/views/manage/ManageAdmins.vue'),
            props: true,
            meta: { title: 'projects.admins' },
          },
          {
            path: 'voting',
            name: 'manage-voting',
            component: () => import('@/views/manage/ManageVoting.vue'),
            props: true,
            meta: { title: 'manage.votingRules' },
          },
          {
            path: 'voters',
            name: 'manage-voters',
            component: () => import('@/views/manage/ManageVoters.vue'),
            props: true,
            meta: { title: 'manage.voters' },
          },
          {
            path: 'boards/new',
            name: 'manage-board-new',
            component: () => import('@/views/projects/BoardSettingsView.vue'),
            props: true,
          },
          {
            path: 'boards/:boardId',
            name: 'manage-board',
            component: () => import('@/views/projects/BoardSettingsView.vue'),
            props: true,
          },
        ],
      },
      // Earlier addresses of the settings pages.
      {
        path: '/projects/:slug/settings',
        redirect: (to) => ({ name: 'manage-general', params: to.params }),
      },
      {
        path: '/projects/:slug/boards/new',
        redirect: (to) => ({ name: 'manage-board-new', params: to.params }),
      },
      {
        path: '/projects/:slug/boards/:boardId/settings',
        redirect: (to) => ({ name: 'manage-board', params: to.params }),
      },
      {
        path: '/admin',
        component: () => import('@/views/manage/ManageLayout.vue'),
        meta: { requiresAuth: true, requiresAdmin: true, manage: true },
        children: [
          { path: '', name: 'admin', redirect: { name: 'admin-users' } },
          {
            path: 'projects',
            name: 'admin-projects',
            component: () => import('@/views/projects/ProjectsView.vue'),
            meta: { title: 'admin.projects' },
          },
          {
            path: 'users',
            name: 'admin-users',
            component: () => import('@/views/admin/AdminUsers.vue'),
            meta: { title: 'admin.users' },
          },
          {
            path: 'forges',
            name: 'admin-forges',
            component: () => import('@/views/admin/AdminForges.vue'),
            meta: { title: 'admin.forges' },
          },
          {
            path: 'audit',
            name: 'admin-audit',
            component: () => import('@/views/admin/AdminAudit.vue'),
            meta: { title: 'admin.audit' },
          },
          {
            path: 'status',
            name: 'admin-status',
            component: () => import('@/views/admin/AdminStatus.vue'),
            meta: { title: 'admin.status' },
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
