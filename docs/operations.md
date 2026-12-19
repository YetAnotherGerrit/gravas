# Operating Gravas

Self-hosting basics (installation, Compose, Swarm, first-run setup) are in
the [README](../README.md#self-hosting). This page covers running an
instance over time.

## Settings

All settings are environment variables; see `deploy/.env.example`.

| Variable | Default | |
| --- | --- | --- |
| `GRAVAS_METRICS_TOKEN` | empty (off) | Enables `GET /metrics` for Prometheus |
| `GRAVAS_TOMBSTONE_RETENTION_DAYS` | empty (forever) | How long deleted accounts' identity hashes are kept |
| `GRAVAS_AUDIT_IP_RETENTION_DAYS` | 90 | How long IP addresses stay in the audit log |
| `GRAVAS_RATE_LIMIT_SCALE` | 1 | Multiplies the app's rate limits; 0 turns them off |
| `TRAEFIK_RATE_AVERAGE`, `TRAEFIK_RATE_BURST`, `TRAEFIK_INFLIGHT_PER_IP` | 50, 100, 50 | Coarse per-IP limits at the proxy |

## Monitoring

`GET /up` answers 200 when the app has booted (used by the container health
checks and Traefik).

With `GRAVAS_METRICS_TOKEN` set, `GET /metrics` serves Prometheus metrics to
requests with `Authorization: Bearer <token>`:

- `gravas_http_requests_total{endpoint,method,status}` and
  `gravas_http_request_duration_seconds{endpoint}`: per web replica.
- Instance-wide figures, the same on every replica: `gravas_users`,
  `gravas_projects`, `gravas_boards`, `gravas_votes`,
  `gravas_votes_last_hour`, `gravas_voters_last_day`,
  `gravas_recompute_lag_seconds` (age of the oldest pending ranking update),
  `gravas_repositories_sync_errors`, `gravas_writeback_errors`,
  `gravas_jobs_ready`, `gravas_jobs_scheduled`, `gravas_jobs_failed`.

Scrape every replica (e.g. Prometheus Docker or Swarm service discovery on
the `web` service, port 8080) and aggregate the request metrics with `sum`.
Useful alerts: `gravas_recompute_lag_seconds > 120`, `gravas_jobs_failed`
growing, `gravas_repositories_sync_errors > 0`.

Logs are JSON on stdout (`docker compose logs web jobs`).

## Rate limits

Traefik limits requests per IP in front of the app. The app adds finer
limits (shared by all replicas through the database cache):

| What | Limit |
| --- | --- |
| Logins (`/auth/*`) | 30 per 5 minutes per IP |
| Votes and skips | 60 per minute per person |
| Matchups | 120 per minute per person |
| Webhooks | 600 per minute per IP |
| Other API calls | 600 per minute per IP, 300 per minute per person |

Over the limit, the app answers `429` with `Retry-After`.

## Security headers

The app shell is served with a strict Content Security Policy (only the
app's own scripts and styles, no inline code, no framing). Traefik adds
HSTS, `nosniff`, `X-Frame-Options: DENY`, a referrer policy and a
permissions policy.

## Privacy

- [Privacy notice template](privacy-notice.md) for your instance.
- Account deletion is self-service (Account page). Votes stay anonymously;
  each forge identity is replaced by an HMAC-SHA256 keyed with the
  `gravas_hmac_key` secret. **Keep that secret stable and backed up**: with a
  new key, returning users are no longer recognized.
- A daily job forgets identity hashes and audit-log IP addresses after their
  retention periods.

## Backups

Everything lives in PostgreSQL (application data, job queue, cache). Back up
the database, e.g.:

```sh
docker compose -f compose.yaml exec -T postgres pg_dump -U gravas -Fc gravas > gravas-$(date +%F).dump
```

and the files in `deploy/secrets/` (without `secret_key_base` and
`gravas_hmac_key`, encrypted tokens and identity hashes cannot be read or
matched). Restore with `pg_restore --clean -d gravas`.

## Load testing

See [loadtest/README.md](../loadtest/README.md).
