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

export interface Project {
  slug: string
  name: string
  description: string | null
  repositories_count: number
  boards_count: number
  can_admin: boolean
  revote_after_days: number | null
  voter_policy: VoterPolicy
  created_at: string
  boards?: Board[]
}

export type VoterMode = 'logged_in' | 'members' | 'invited'
export type VoteBlockedReason =
  'login_required' | 'not_visible' | 'not_member' | 'not_invited' | 'account_too_new'

export interface VoterPolicy {
  mode: VoterMode
  min_account_age_days: number | null
}

export interface Invite {
  id: number
  handle: string
}

export interface BoardVersion {
  number: number
  config: Record<string, unknown>
  changed_keys: string[]
  reverted_from: number | null
  created_at: string
  created_by: string | null
}

export interface RankingChange {
  issue_id: number
  from: number | null
  to: number | null
  delta: number | null
  issue: Issue
}

export interface RankingPreview {
  current_count: number
  proposed_count: number
  moved_count: number
  added_count: number
  removed_count: number
  top10_kept: number
  changes: RankingChange[]
}

export interface Repository {
  id: number
  forge_instance_id: number
  forge: string
  kind: ForgeKind
  full_path: string
  html_url: string
  private: boolean
  sync_status: 'pending' | 'ok' | 'error'
  sync_error: string | null
  last_synced_at: string | null
  open_issues_count: number
  webhook?: { configured: boolean; url: string; secret: string | null }
}

export interface AvailableRepository {
  forge_repo_id: string
  full_path: string
  html_url: string
  private: boolean
  admin: boolean
  description: string | null
}

export interface BoardFilter {
  repository_ids: number[]
  labels: { include: string[]; match: 'any' | 'all'; exclude: string[] }
  issue_types: string[]
  milestones: string[]
  assignees: string[]
  states: ('open' | 'closed')[]
}

export interface Board {
  id: number
  name: string
  filter: BoardFilter
  algorithm: string
  coverage_k: number
  visibility: 'public' | 'voters' | 'admins'
  issues_count: number
  materialized_at: string | null
  exclusions_count: number
  updated_at: string
  decay_half_life_days: number | null
  algo_params: Record<string, number>
  ranking_public: boolean
  can_vote: boolean
  vote_blocked_reason: VoteBlockedReason | null
  can_view_ranking: boolean
  // Project admins only:
  writeback?: WritebackSettings
  writeback_ran_at?: string | null
  writeback_error?: string | null
}

export type WritebackCadence = 'hourly' | 'daily' | 'weekly'

export interface WritebackBucket {
  top: number | string
  name: string
}

export interface WritebackSettings {
  enabled: boolean
  cadence: WritebackCadence
  labels: WritebackBucket[]
  rank_field: string | null
  rating_field: string | null
}

export function emptyWriteback(): WritebackSettings {
  return { enabled: false, cadence: 'daily', labels: [], rank_field: null, rating_field: null }
}

export interface WritebackOptions {
  repositories: {
    full_path: string
    forge: string
    labels: boolean
    fields: boolean
    reason: string | null
    error: string | null
  }[]
  number_fields: { name: string; repositories: string[] }[]
}

export type Algorithm = 'elo' | 'glicko2' | 'bradley_terry' | 'weng_lin'

export interface RankingEntry {
  // null: on the board, but added after the ranking was last computed.
  rank: number | null
  score: number | null
  uncertainty: number | null
  matches: number
  issue: Issue
}

export interface RankingResponse {
  project: { slug: string; name: string }
  board: Board
  snapshot: {
    computed_at: string
    algorithm: Algorithm
    votes_count: number
    confidence: number
  } | null
  pending: boolean
  ranking: RankingEntry[]
  page: number
  per_page: number
  total: number
}

export type ForgeRole = 'none' | 'read' | 'triage' | 'write' | 'maintain' | 'admin'

export interface Voter {
  id: number
  name: string
  avatar_url: string | null
  logins: string[]
  role: ForgeRole
  votes: number
  override: number | null
  weight: number
  eligible: boolean
  blocked_reason: VoteBlockedReason | null
  votes_24h: number
  peak_hour: number
  unusual: boolean
  voided: number
  last_vote_at: string | null
}

export interface Weights {
  role_weights: Record<ForgeRole, number>
  voters: Voter[]
}

export interface VoteProgress {
  issues: number
  k: number
  covered: number
  target: number
  complete_issues: number
  votes: number
  percent: number
  confidence: number | null
}

export interface Matchup {
  token: string
  left: Issue
  right: Issue
}

export interface MatchupResponse {
  matchup: Matchup | null
  progress: VoteProgress
  next_eligible_at: string | null
}

export type BoardStatus = 'in_progress' | 'not_started' | 'done' | 'empty'

/** progress and status are missing in the logged-out (public) list. */
export interface HomeBoard extends Board {
  project: { slug: string; name: string }
  progress?: VoteProgress
  status?: BoardStatus
}

export type VoteChoice = 'left' | 'right' | 'tie'

export interface IssueLabel {
  name: string
  color: string | null
}

export interface Issue {
  id: number
  number: number
  title: string
  state: string
  html_url: string
  repository: string
  labels: IssueLabel[]
  issue_type: string | null
  issue_type_color?: string | null
  milestone: string | null
  assignees: string[]
  author: string | null
  reactions: number
  forge_updated_at: string | null
  body_html?: string | null
}

export interface Facet {
  name: string
  count: number
  color?: string | null
}

export interface Facets {
  labels: Facet[]
  milestones: Facet[]
  issue_types: Facet[]
  assignees: Facet[]
  repositories: { id: number; full_path: string }[]
}

export function emptyFilter(): BoardFilter {
  return {
    repository_ids: [],
    labels: { include: [], match: 'any', exclude: [] },
    issue_types: [],
    milestones: [],
    assignees: [],
    states: ['open'],
  }
}
