# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_20_100001) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "audit_events", force: :cascade do |t|
    t.bigint "actor_id"
    t.string "action", null: false
    t.string "subject_type"
    t.bigint "subject_id"
    t.jsonb "data", default: {}, null: false
    t.string "ip"
    t.datetime "created_at", null: false
    t.index ["action", "created_at"], name: "index_audit_events_on_action_and_created_at"
    t.index ["actor_id"], name: "index_audit_events_on_actor_id"
    t.index ["subject_type", "subject_id"], name: "index_audit_events_on_subject"
  end

  create_table "board_config_versions", force: :cascade do |t|
    t.bigint "board_id", null: false
    t.integer "number", null: false
    t.jsonb "config", null: false
    t.jsonb "changed_keys", default: [], null: false
    t.integer "reverted_from"
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.index ["board_id", "number"], name: "index_board_config_versions_on_board_id_and_number", unique: true
  end

  create_table "board_exclusions", force: :cascade do |t|
    t.bigint "board_id", null: false
    t.bigint "issue_id", null: false
    t.bigint "excluded_by_id"
    t.string "reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["board_id", "issue_id"], name: "index_board_exclusions_on_board_id_and_issue_id", unique: true
    t.index ["excluded_by_id"], name: "index_board_exclusions_on_excluded_by_id"
    t.index ["issue_id"], name: "index_board_exclusions_on_issue_id"
  end

  create_table "board_issues", force: :cascade do |t|
    t.bigint "board_id", null: false
    t.bigint "issue_id", null: false
    t.datetime "created_at", null: false
    t.index ["board_id", "issue_id"], name: "index_board_issues_on_board_id_and_issue_id", unique: true
    t.index ["issue_id"], name: "index_board_issues_on_issue_id"
  end

  create_table "boards", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.string "name", null: false
    t.jsonb "filter", default: {}, null: false
    t.string "algorithm", default: "elo", null: false
    t.jsonb "algo_params", default: {}, null: false
    t.integer "decay_half_life_days"
    t.integer "coverage_k", default: 3, null: false
    t.string "visibility", default: "voters", null: false
    t.jsonb "writeback", default: {}, null: false
    t.integer "issues_count", default: 0, null: false
    t.datetime "materialized_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "live_snapshot_id"
    t.datetime "recompute_requested_at"
    t.datetime "writeback_ran_at"
    t.text "writeback_error"
    t.index ["project_id"], name: "index_boards_on_project_id"
  end

  create_table "forge_instances", force: :cascade do |t|
    t.string "kind", null: false
    t.string "name", null: false
    t.string "base_url", null: false
    t.string "api_url", null: false
    t.boolean "enabled", default: true, null: false
    t.string "client_id", null: false
    t.text "client_secret"
    t.string "scopes"
    t.bigint "app_id"
    t.string "app_slug"
    t.text "private_key"
    t.text "webhook_secret"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["base_url"], name: "index_forge_instances_on_base_url", unique: true
  end

  create_table "identities", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "forge_instance_id", null: false
    t.string "forge_uid", null: false
    t.string "login", null: false
    t.string "name"
    t.string "avatar_url"
    t.datetime "account_created_at"
    t.text "access_token"
    t.text "refresh_token"
    t.datetime "token_expires_at"
    t.datetime "refresh_token_expires_at"
    t.datetime "last_login_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "scopes"
    t.index ["forge_instance_id", "forge_uid"], name: "index_identities_on_forge_instance_id_and_forge_uid", unique: true
    t.index ["forge_instance_id", "login"], name: "index_identities_on_forge_instance_id_and_login"
    t.index ["forge_instance_id"], name: "index_identities_on_forge_instance_id"
    t.index ["user_id"], name: "index_identities_on_user_id"
  end

  create_table "identity_tombstones", force: :cascade do |t|
    t.string "uid_hmac", null: false
    t.bigint "user_id", null: false
    t.datetime "expires_at"
    t.datetime "created_at", null: false
    t.index ["expires_at"], name: "index_identity_tombstones_on_expires_at", where: "(expires_at IS NOT NULL)"
    t.index ["uid_hmac"], name: "index_identity_tombstones_on_uid_hmac"
    t.index ["user_id"], name: "index_identity_tombstones_on_user_id"
  end

  create_table "issues", force: :cascade do |t|
    t.bigint "repository_id", null: false
    t.string "forge_issue_id", null: false
    t.integer "number", null: false
    t.string "title", null: false
    t.text "body_md"
    t.text "body_html"
    t.jsonb "labels", default: [], null: false
    t.jsonb "label_colors", default: {}, null: false
    t.string "issue_type"
    t.string "milestone"
    t.string "state", null: false
    t.jsonb "assignees", default: [], null: false
    t.string "author"
    t.integer "reactions", default: 0, null: false
    t.string "html_url", null: false
    t.datetime "forge_created_at"
    t.datetime "forge_updated_at"
    t.datetime "closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "issue_type_color"
    t.index ["assignees"], name: "index_issues_on_assignees", using: :gin
    t.index ["labels"], name: "index_issues_on_labels", using: :gin
    t.index ["repository_id", "forge_issue_id"], name: "index_issues_on_repository_id_and_forge_issue_id", unique: true
    t.index ["repository_id", "state"], name: "index_issues_on_repository_id_and_state"
    t.index ["repository_id"], name: "index_issues_on_repository_id"
  end

  create_table "project_invites", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "forge_instance_id", null: false
    t.string "login", null: false
    t.bigint "added_by_id"
    t.datetime "created_at", null: false
    t.index ["project_id", "forge_instance_id", "login"], name: "idx_on_project_id_forge_instance_id_login_708dbaa0d0", unique: true
  end

  create_table "project_memberships", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "user_id", null: false
    t.string "role", default: "admin", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["project_id", "user_id"], name: "index_project_memberships_on_project_id_and_user_id", unique: true
    t.index ["project_id"], name: "index_project_memberships_on_project_id"
    t.index ["user_id"], name: "index_project_memberships_on_user_id"
  end

  create_table "project_repositories", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "repository_id", null: false
    t.bigint "added_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["added_by_id"], name: "index_project_repositories_on_added_by_id"
    t.index ["project_id", "repository_id"], name: "index_project_repositories_on_project_id_and_repository_id", unique: true
    t.index ["project_id"], name: "index_project_repositories_on_project_id"
    t.index ["repository_id"], name: "index_project_repositories_on_repository_id"
  end

  create_table "projects", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.text "description"
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "role_weights", default: {}, null: false
    t.integer "revote_after_days"
    t.jsonb "voter_policy", default: {"mode" => "logged_in"}, null: false
    t.index ["created_by_id"], name: "index_projects_on_created_by_id"
    t.index ["slug"], name: "index_projects_on_slug", unique: true
  end

  create_table "rating_snapshots", force: :cascade do |t|
    t.bigint "board_id", null: false
    t.string "kind", default: "live", null: false
    t.string "algorithm", null: false
    t.jsonb "params", default: {}, null: false
    t.integer "votes_count", default: 0, null: false
    t.bigint "vote_watermark"
    t.float "confidence", default: 0.0, null: false
    t.integer "duration_ms"
    t.datetime "computed_at", null: false
    t.index ["board_id"], name: "index_rating_snapshots_on_board_id"
  end

  create_table "ratings", force: :cascade do |t|
    t.bigint "rating_snapshot_id", null: false
    t.bigint "issue_id", null: false
    t.float "score", null: false
    t.float "uncertainty", null: false
    t.integer "rank", null: false
    t.integer "matches", default: 0, null: false
    t.index ["rating_snapshot_id", "issue_id"], name: "index_ratings_on_rating_snapshot_id_and_issue_id", unique: true
    t.index ["rating_snapshot_id", "rank"], name: "index_ratings_on_rating_snapshot_id_and_rank"
  end

  create_table "repositories", force: :cascade do |t|
    t.bigint "forge_instance_id", null: false
    t.string "forge_repo_id", null: false
    t.string "full_path", null: false
    t.string "html_url", null: false
    t.boolean "private", default: false, null: false
    t.bigint "installation_id"
    t.bigint "connected_by_id"
    t.string "webhook_id"
    t.text "webhook_secret"
    t.datetime "synced_until"
    t.string "sync_etag"
    t.datetime "last_synced_at"
    t.datetime "last_full_sync_at"
    t.string "sync_status", default: "pending", null: false
    t.text "sync_error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["connected_by_id"], name: "index_repositories_on_connected_by_id"
    t.index ["forge_instance_id", "forge_repo_id"], name: "index_repositories_on_forge_instance_id_and_forge_repo_id", unique: true
    t.index ["forge_instance_id"], name: "index_repositories_on_forge_instance_id"
  end

  create_table "repository_permissions", force: :cascade do |t|
    t.bigint "repository_id", null: false
    t.bigint "user_id", null: false
    t.string "role", null: false
    t.datetime "synced_at", null: false
    t.index ["repository_id", "user_id"], name: "index_repository_permissions_on_repository_id_and_user_id", unique: true
    t.index ["user_id"], name: "index_repository_permissions_on_user_id"
  end

  create_table "skips", force: :cascade do |t|
    t.bigint "voter_id", null: false
    t.bigint "issue_low_id", null: false
    t.bigint "issue_high_id", null: false
    t.datetime "created_at", null: false
    t.bigint "project_id", null: false
    t.index ["project_id", "voter_id", "issue_low_id", "issue_high_id"], name: "index_skips_unique_pair", unique: true
  end

  create_table "solid_cable_messages", force: :cascade do |t|
    t.binary "channel", null: false
    t.binary "payload", null: false
    t.datetime "created_at", null: false
    t.bigint "channel_hash", null: false
    t.index ["channel_hash"], name: "index_solid_cable_messages_on_channel_hash"
    t.index ["created_at"], name: "index_solid_cable_messages_on_created_at"
  end

  create_table "solid_cache_entries", force: :cascade do |t|
    t.binary "key", null: false
    t.binary "value", null: false
    t.datetime "created_at", null: false
    t.bigint "key_hash", null: false
    t.integer "byte_size", null: false
    t.index ["byte_size"], name: "index_solid_cache_entries_on_byte_size"
    t.index ["key_hash", "byte_size"], name: "index_solid_cache_entries_on_key_hash_and_byte_size"
    t.index ["key_hash"], name: "index_solid_cache_entries_on_key_hash", unique: true
  end

  create_table "solid_queue_batch_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "batch_id", null: false
    t.datetime "created_at", null: false
    t.index ["batch_id"], name: "index_solid_queue_batch_executions_on_batch_id"
    t.index ["job_id"], name: "index_solid_queue_batch_executions_on_job_id", unique: true
  end

  create_table "solid_queue_batches", force: :cascade do |t|
    t.string "active_job_batch_id"
    t.string "description"
    t.text "on_finish"
    t.text "on_success"
    t.text "on_failure"
    t.text "metadata"
    t.integer "total_jobs", default: 0, null: false
    t.integer "completed_jobs", default: 0, null: false
    t.integer "failed_jobs", default: 0, null: false
    t.datetime "enqueued_at"
    t.datetime "finished_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active_job_batch_id"], name: "index_solid_queue_batches_on_active_job_batch_id", unique: true
    t.index ["finished_at"], name: "index_solid_queue_batches_on_finished_at"
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.string "concurrency_key", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "queue_name", null: false
    t.string "class_name", null: false
    t.text "arguments"
    t.integer "priority", default: 0, null: false
    t.string "active_job_id"
    t.datetime "scheduled_at"
    t.datetime "finished_at"
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "batch_id"
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["batch_id"], name: "index_solid_queue_jobs_on_batch_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.string "queue_name", null: false
    t.datetime "created_at", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.bigint "supervisor_id"
    t.integer "pid", null: false
    t.string "hostname"
    t.text "metadata"
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "task_key", null: false
    t.datetime "run_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.string "key", null: false
    t.string "schedule", null: false
    t.string "command", limit: 2048
    t.string "class_name"
    t.text "arguments"
    t.string "queue_name"
    t.integer "priority", default: 0
    t.boolean "static", default: true, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "scheduled_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.string "key", null: false
    t.integer "value", default: 1, null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.string "name"
    t.string "avatar_url"
    t.boolean "instance_admin", default: false, null: false
    t.datetime "last_login_at"
    t.datetime "anonymized_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "roles_synced_at"
    t.index ["instance_admin"], name: "index_users_on_instance_admin", where: "instance_admin"
  end

  create_table "votes", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "issue_low_id", null: false
    t.bigint "issue_high_id", null: false
    t.string "outcome", null: false
    t.bigint "voter_id", null: false
    t.bigint "origin_board_id"
    t.string "matchup_nonce", null: false
    t.datetime "created_at", null: false
    t.datetime "superseded_at"
    t.datetime "voided_at"
    t.string "void_reason"
    t.index ["issue_high_id"], name: "index_votes_on_issue_high_id"
    t.index ["issue_low_id"], name: "index_votes_on_issue_low_id"
    t.index ["matchup_nonce"], name: "index_votes_on_matchup_nonce", unique: true
    t.index ["project_id", "created_at"], name: "index_votes_active_by_project", where: "((superseded_at IS NULL) AND (voided_at IS NULL))"
    t.index ["project_id", "voter_id", "issue_low_id", "issue_high_id"], name: "index_votes_active_pair", unique: true, where: "((superseded_at IS NULL) AND (voided_at IS NULL))"
    t.index ["voter_id", "created_at"], name: "index_votes_on_voter_id_and_created_at"
    t.check_constraint "issue_low_id < issue_high_id", name: "votes_pair_ordered"
    t.check_constraint "outcome::text = ANY (ARRAY['low'::character varying::text, 'high'::character varying::text, 'tie'::character varying::text])", name: "votes_outcome_valid"
  end

  create_table "weight_overrides", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "user_id", null: false
    t.decimal "weight", precision: 6, scale: 3, null: false
    t.bigint "set_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["project_id", "user_id"], name: "index_weight_overrides_on_project_id_and_user_id", unique: true
    t.index ["user_id"], name: "index_weight_overrides_on_user_id"
  end

  create_table "writeback_states", force: :cascade do |t|
    t.bigint "board_id", null: false
    t.bigint "issue_id", null: false
    t.string "label"
    t.string "rank_field"
    t.integer "rank"
    t.string "rating_field"
    t.integer "rating"
    t.string "node_id"
    t.datetime "updated_at", null: false
    t.index ["board_id", "issue_id"], name: "index_writeback_states_on_board_id_and_issue_id", unique: true
    t.index ["issue_id"], name: "index_writeback_states_on_issue_id"
  end

  add_foreign_key "audit_events", "users", column: "actor_id"
  add_foreign_key "board_config_versions", "boards", on_delete: :cascade
  add_foreign_key "board_config_versions", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "board_exclusions", "boards", on_delete: :cascade
  add_foreign_key "board_exclusions", "issues", on_delete: :cascade
  add_foreign_key "board_exclusions", "users", column: "excluded_by_id", on_delete: :nullify
  add_foreign_key "board_issues", "boards", on_delete: :cascade
  add_foreign_key "board_issues", "issues", on_delete: :cascade
  add_foreign_key "boards", "projects", on_delete: :cascade
  add_foreign_key "boards", "rating_snapshots", column: "live_snapshot_id", on_delete: :nullify
  add_foreign_key "identities", "forge_instances"
  add_foreign_key "identities", "users"
  add_foreign_key "identity_tombstones", "users", on_delete: :cascade
  add_foreign_key "issues", "repositories", on_delete: :cascade
  add_foreign_key "project_invites", "forge_instances", on_delete: :cascade
  add_foreign_key "project_invites", "projects", on_delete: :cascade
  add_foreign_key "project_invites", "users", column: "added_by_id", on_delete: :nullify
  add_foreign_key "project_memberships", "projects", on_delete: :cascade
  add_foreign_key "project_memberships", "users", on_delete: :cascade
  add_foreign_key "project_repositories", "projects", on_delete: :cascade
  add_foreign_key "project_repositories", "repositories"
  add_foreign_key "project_repositories", "users", column: "added_by_id", on_delete: :nullify
  add_foreign_key "projects", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "rating_snapshots", "boards", on_delete: :cascade
  add_foreign_key "ratings", "rating_snapshots", on_delete: :cascade
  add_foreign_key "repositories", "forge_instances"
  add_foreign_key "repositories", "identities", column: "connected_by_id", on_delete: :nullify
  add_foreign_key "repository_permissions", "repositories", on_delete: :cascade
  add_foreign_key "repository_permissions", "users", on_delete: :cascade
  add_foreign_key "skips", "projects", on_delete: :cascade
  add_foreign_key "skips", "users", column: "voter_id", on_delete: :cascade
  add_foreign_key "solid_queue_batch_executions", "solid_queue_batches", column: "batch_id", on_delete: :cascade
  add_foreign_key "solid_queue_batch_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "votes", "boards", column: "origin_board_id", on_delete: :nullify
  add_foreign_key "votes", "issues", column: "issue_high_id", on_delete: :cascade
  add_foreign_key "votes", "issues", column: "issue_low_id", on_delete: :cascade
  add_foreign_key "votes", "projects", on_delete: :cascade
  add_foreign_key "votes", "users", column: "voter_id"
  add_foreign_key "weight_overrides", "projects", on_delete: :cascade
  add_foreign_key "weight_overrides", "users", column: "set_by_id", on_delete: :nullify
  add_foreign_key "weight_overrides", "users", on_delete: :cascade
  add_foreign_key "writeback_states", "boards", on_delete: :cascade
  add_foreign_key "writeback_states", "issues", on_delete: :cascade
end
