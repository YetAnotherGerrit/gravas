export type ForgeKind = 'github' | 'gitlab'

export interface Forge {
  id: number
  kind: ForgeKind
  name: string
  base_url: string
  host: string
}

export interface Identity {
  id: number
  forge_instance_id: number
  forge: string
  kind: ForgeKind
  login: string
  name: string | null
  avatar_url: string | null
  account_created_at: string | null
}

export interface User {
  id: number
  name: string
  avatar_url: string | null
  instance_admin: boolean
  last_login_at: string | null
  created_at: string
  identities: Identity[]
}

export interface SetupState {
  required: boolean
  forge_configured: boolean
  admin_exists: boolean
  authorized: boolean
}

export interface SessionResponse {
  user: User | null
  csrf_token: string
  forges: Forge[]
  setup: SetupState
}

export interface AdminForge extends Forge {
  enabled: boolean
  api_url: string
  client_id: string
  scopes: string | null
  app_id: number | null
  app_slug: string | null
  client_secret_set: boolean
  private_key_set: boolean
  webhook_secret_set: boolean
  identities_count: number
  created_at: string
}

export interface AuditEvent {
  id: number
  action: string
  created_at: string
  ip: string | null
  data: Record<string, unknown>
  actor: { id: number; name: string } | null
  subject_type: string | null
  subject_id: number | null
}

export interface ApiErrorBody {
  error: {
    code: string
    message: string
    detail?: string
    fields?: Record<string, string[]>
  }
}
