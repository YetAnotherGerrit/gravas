# Gravas

*Kio gravas?* — "What matters?" (Esperanto)

Gravas is a self-hosted web app for ranking issue backlogs through **pairwise
matchups**. Maintainers connect GitHub and GitLab repositories and group them
into projects. The people they pick then answer one question per matchup:
*"Which should we tackle first: A or B?"* Rankings are computed with
interchangeable rating algorithms (Elo, Glicko-2, Bradley-Terry, Weng-Lin).
Each ranking is a deterministic replay of an immutable vote log, so you can
change the algorithm, vote weights or decay afterwards and every ranking
follows.

> **Status:** early development. Milestone 1 (skeleton) is done. Login, forges,
> voting and ranking come next.

## Repository layout

```
backend/    Rails 8.1 API (Ruby 3.4, PostgreSQL 17, Solid Queue/Cache/Cable, no Redis)
frontend/   Vue 3.5 + TypeScript + Vite + Pinia + Vue Router + vue-i18n (en, de)
deploy/     Production compose file (Traefik, web replicas, jobs, migrate, Postgres), Swarm-compatible
Dockerfile  One image for web, jobs and migrate (Vue build served from Rails public/ by Thruster)
compose.dev.yaml   Development environment (no Ruby or Node needed on the host)
```

## Development

You only need Docker. Ruby and Node run in containers.

```sh
docker compose -f compose.dev.yaml up
```

- http://localhost:5173: Vue dev server with hot reload. It proxies `/api` and `/up` to Rails.
- http://localhost:3000: Rails API.

Tests and checks:

```sh
# Backend
docker compose -f compose.dev.yaml run --rm backend bin/rspec
docker compose -f compose.dev.yaml run --rm backend bin/rubocop
docker compose -f compose.dev.yaml run --rm backend bin/brakeman

# Frontend
docker compose -f compose.dev.yaml run --rm --no-deps frontend npm test
docker compose -f compose.dev.yaml run --rm --no-deps frontend npm run type-check
docker compose -f compose.dev.yaml run --rm --no-deps frontend npm run check:lint
```

To try the production stack locally (it builds the image and serves plain HTTP
on http://localhost):

```sh
cd deploy
./generate-secrets.sh
printf 'COMPOSE_PROJECT_NAME=gravas\nGRAVAS_HOST=localhost\n' > .env
docker compose up -d --build        # also loads compose.override.yaml
```

## Self-hosting

Gravas runs as one image in three roles:

| Service   | What it does |
|-----------|--------------|
| `traefik` | TLS (Let's Encrypt), load balancing, per-IP rate limits, security headers |
| `web`     | Thruster + Puma serving the API and the SPA. Stateless and replicable (default 2) |
| `jobs`    | Solid Queue workers, dispatcher and recurring scheduler |
| `migrate` | One-shot `rails db:prepare`. `web` and `jobs` wait until the schema is current |
| `postgres`| PostgreSQL 17. Also stores the job queue, cache and cable tables |

Traefik reads the Docker API through a read-only
[socket proxy](https://github.com/Tecnativa/docker-socket-proxy). It never
mounts the raw Docker socket.

### Docker Compose (single host)

```sh
cd deploy
cp .env.example .env               # set GRAVAS_HOST and ACME_EMAIL
./generate-secrets.sh              # writes deploy/secrets/*. Back this folder up
docker compose -f compose.yaml up -d
docker compose -f compose.yaml up -d --scale web=4   # scale out
```

Always pass `-f compose.yaml` in production. Without it, Compose also loads
`compose.override.yaml`, which builds a local image and turns off HTTPS.

### Docker Swarm

```sh
cd deploy && ./generate-secrets.sh
set -a; . ./.env; set +a           # stack deploy does not read .env
TRAEFIK_PROVIDER=swarm docker stack deploy -c compose.yaml gravas
```

The same `compose.yaml` works in both modes. Compose prints warnings about
Swarm-only keys (`deploy.placement`, `deploy.labels`, …). You can ignore them.

### Configuration

All settings are environment variables. `deploy/.env.example` documents them.
Secrets are passed as Docker secrets (files). The entrypoint maps every
`FOO_FILE=/run/secrets/foo` variable to `FOO`.

| Secret            | Purpose |
|-------------------|---------|
| `db_password`     | PostgreSQL password |
| `secret_key_base` | Rails session/cookie encryption |
| `gravas_hmac_key` | Pseudonymizes the forge identities of deleted accounts, so they cannot vote twice. **If you lose it, deleted users can vote again under a new account.** |

### Health and logs

- `GET /up`: liveness check (used by the container healthcheck and Traefik).
- `GET /api/v1/meta`: version and database reachability (503 if the database is down).
- Rails, Thruster and Traefik log one JSON object per line to stdout.

## License

[AGPL-3.0](LICENSE). If you run a modified version, the AGPL requires you to
offer your users its source code. Set `GRAVAS_SOURCE_URL` to your fork. The
footer of the web interface links to it.
