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

> **Status:** early development. Milestones 1–8 are done: skeleton; login,
> forges, setup wizard and instance admin; projects, repository sync and boards
> with filters; voting; rankings with weights and visibility rules; admin tools
> (ranking preview and settings history, voter rules, audit and voiding votes);
> write-back of rankings to the forge; privacy and hardening (account deletion,
> rate limits, CSP, metrics, load tests).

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

### First-run setup

Open the instance in a browser. A fresh instance redirects to the setup wizard,
which is locked with a **setup code**. The code is printed in the web logs while
setup is incomplete. You can also show it with:

```sh
docker compose -f compose.yaml exec web bin/rails gravas:setup_code
```

The wizard then:

1. **Connects GitHub** by creating a GitHub App for your instance (GitHub's
   manifest flow: you confirm on GitHub and come back). Tick "allow installation
   on any account" if the repositories belong to several organizations.
   Webhooks are only configured when the instance is reachable from the internet.
2. **And/or connects GitLab** (gitlab.com or self-hosted, as many as you like):
   create an OAuth application in GitLab with the redirect URI the wizard shows
   (`https://<your host>/auth/callback`), mark it confidential, select the scopes
   `read_user` and `read_api`, and enter its ID and secret.
3. **Makes you instance admin**: the first login from the browser that unlocked
   the wizard becomes instance admin. Alternatively, list admins in
   `GRAVAS_INSTANCE_ADMINS` (e.g. `github.com:octocat,gitlab.com:alice`); then
   only those become admins.

Instance admins manage projects, users, forges and the audit log under **Admin**. Users
can link several forge accounts under **Account**; each forge account belongs to
exactly one Gravas user, so nobody can vote twice.

### Projects, repositories and boards

Instance admins create **projects** under **Admin → Projects**; the creator
becomes the project's first admin and can add others. Projects are kept
separate: each has its own landing page at `/projects/<address>`, meant to be
linked from the repository's README or community, and only instance admins see
a list of all projects. The landing page is the project's root and looks the
same for everyone: its description and the boards the visitor can see (without
login, those with a public ranking), with each voter's own progress.

The header shows the project's name, which always leads back to the landing
page, and a menu to switch between the projects you take part in. Voting and
managing are separate areas: project admins switch between them with the
**Participate / Manage** toggle in the header. **Manage** holds the project's
settings (general, repositories, admins, voting rules, voters and weights), its
boards' settings and, for instance admins, the instance settings. The address
of the instance itself (`/`) lists your projects. Logging out keeps you on pages
that work without login and otherwise returns you to the project's landing page.

Project admins add repositories they administer on the forge (GitHub: admin;
GitLab: Maintainer or Owner):

- **GitHub:** the Gravas GitHub App must be installed on the repository. The
  repository picker links to the installation page.
- **GitLab:** Gravas reads issues with the token of the admin who connected the
  repository. To let Gravas create the webhook itself, grant GitLab write access
  (`api` scope) from the picker; otherwise **Manage → Repositories** shows the webhook URL
  and secret token to add by hand.

Issues sync by webhook and, as a fallback, by polling every
`GRAVAS_POLL_INTERVAL_MINUTES` (default 10), with a full resync once a day.
Confidential GitLab issues and pull requests are never imported.

A **board** selects issues with a filter (labels with AND/OR and exclusions,
issue type, milestone, assignee, state, repositories) and shows a live preview
while you edit it. Issues can also be excluded from a board by hand.

### Voting

Voters compare two issues of a board at a time: pick one, call it a tie, or
skip the pair. The keyboard works too (`1`/`←`, `2`/`→`, `T`, `S`). Gravas
prefers the issues a voter has compared least. A voter is done with a board
once every issue on it has been compared "comparisons per issue" times
(default 3, set per board).

Voters always answer the same question, "Which of these should we tackle
first?", in their own language. All boards of a project share their votes and
skips: a comparison made or skipped on one board counts on every board of the
project that contains both issues. A decided or skipped pair is not shown to
the same voter again, unless the project sets "ask again after (days)"; once
that has passed, a new vote on the pair replaces the old one.

**Who can vote** is set per project: everyone who is logged in (default),
project members (Triage/Reporter access or higher on one of the project's
repositories), or invited people only (by forge handle, e.g.
`github.com:octocat`). A minimum forge account age can be added to any of
these. Project admins can always vote. Votes of people who stop meeting the
rules no longer count; they count again if the rules are relaxed.

### Rankings

Rankings are recomputed from the full vote log about 30 seconds after new
votes, and right away when a board's ranking settings or the vote weights
change, so every change applies retroactively. Each board picks an algorithm:

- **Elo**: simple and fast; recent votes move scores more than old ones.
- **Glicko-2**: Elo with per-issue uncertainty; votes are rated in periods.
- **Bradley-Terry**: fits all votes at once, independent of their order.
- **Weng-Lin** (OpenSkill-style): Bayesian updates with per-issue uncertainty.

All four report scores on the same Elo-like scale (1500 = average) with an
uncertainty, and the board's confidence (how settled the ranking is) is shown
to voters. An optional **half-life** makes older votes count less.

**Ranking preview and history:** before saving changes to a board's filter,
algorithm, parameters or half-life, admins can preview how the ranking would
change. Every saved change of a board's settings is kept as a version, and an
older version can be restored.

**Vote weights:** project admins set a weight per forge role (admin, maintain,
write, triage, read, no access) and can override it per voter (0 ignores a
voter). Gravas reads each user's permission on the project's repositories from
the forge after login, when a repository is added, and every 6 hours.

**Audit:** the voter list shows each voter's activity (votes in the last 24
hours, the busiest hour of the last 7 days) and flags unusually fast voting
(120 or more votes in an hour). Admins can void a voter's votes with a reason
and restore them later; both are recorded in the audit log.

**Visibility:** a board with issues from a private repository is only shown to
project admins and to users with at least read access to that repository on
the forge. Each board's ranking is visible to everyone (also without login),
to everyone who can vote on the board, or to project admins only. Rankings of
boards with private issues are never public.

### Write-back

Each board can write its ranking back to the forge (board settings →
**Write-back**). Gravas sends only changes, hourly, daily (default) or weekly,
or right away with **Write now**:

- **Rank-bucket labels:** a list such as "top 10 → `Bugs: top 10`, top 30 →
  `Bugs: top 30`". Each open issue gets the label of the best bucket its rank
  falls into. Label names are unique across a project's boards, since an issue
  can be on several boards. Missing labels are created. Works on GitHub and on
  GitLab (there it needs the `api` scope, granted from the repository picker).
- **Issue fields (GitHub):** number fields of the repository owner (Settings →
  Issue fields, for organizations and personal accounts) receive the issue's
  rank and/or its rating (the rounded score). Create one field per board; a
  field can be used by one board only.

When an issue leaves the board (closed, filtered out, excluded), when
write-back is turned off or when the board is deleted, Gravas removes its
labels and clears its field values. The GitHub App needs **Issues: write**,
which new apps request; problems (e.g. a missing field) are shown in the board
settings.

### Operations and privacy

Monitoring (Prometheus `/metrics`), rate limits, backups, retention settings
and account deletion are described in [docs/operations.md](docs/operations.md).
Instance operators can start their privacy notice from
[docs/privacy-notice.md](docs/privacy-notice.md). Load tests:
[loadtest/README.md](loadtest/README.md).

Users can delete their account on the Account page. Their votes stay
anonymously; a keyed hash of their forge accounts prevents voting twice by
signing up again.

### Configuration

All settings are environment variables. `deploy/.env.example` documents them.
Secrets are passed as Docker secrets (files). Every Rails process maps
`FOO_FILE=/run/secrets/foo` to `FOO` at boot, including one-off commands run
with `docker compose exec`.

| Secret            | Purpose |
|-------------------|---------|
| `db_password`     | PostgreSQL password |
| `secret_key_base` | Session cookies, and the encryption of stored OAuth tokens and forge credentials. **Changing it logs everyone out and makes stored forge credentials unreadable** (re-enter them under Admin → Forges). |
| `gravas_hmac_key` | Pseudonymizes the forge identities of deleted accounts, so they cannot vote twice. **If you lose it, deleted users can vote again under a new account.** |

### Health and logs

- `GET /up`: liveness check (used by the container healthcheck and Traefik).
- `GET /api/v1/meta`: version and database reachability (503 if the database is down).
- Rails, Thruster and Traefik log one JSON object per line to stdout.

## License

[AGPL-3.0](LICENSE). If you run a modified version, the AGPL requires you to
offer your users its source code. Set `GRAVAS_SOURCE_URL` to your fork. The
footer of the web interface links to it.
