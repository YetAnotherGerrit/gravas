# Load test

`vote.js` is a [k6](https://k6.io) scenario: each virtual user is a
logged-in voter who fetches a matchup, takes 1–3 seconds and votes, again
and again. Targets: p95 vote < 150 ms, p95 matchup < 200 ms, under 1 %
failed requests.

Run it against a **dedicated test instance**, never production: it creates
users, a project and hundreds of thousands of votes.

## 1. Start a test instance without rate limits

```sh
cd deploy
GRAVAS_RATE_LIMIT_SCALE=0 TRAEFIK_RATE_AVERAGE=100000 TRAEFIK_RATE_BURST=100000 \
TRAEFIK_INFLIGHT_PER_IP=100000 docker compose up -d --build --wait --scale web=3
```

(Every virtual user comes from the same IP, so the per-IP limits would
otherwise stop the test.)

## 2. Seed voters

```sh
docker compose exec -T web env GRAVAS_LOADTEST=1 VOTERS=500 ISSUES=200 \
  OUT=/tmp/sessions.json bin/rails gravas:loadtest:seed
docker compose exec -T web cat /tmp/sessions.json > sessions.json
```

This creates a disabled fake forge, the project `loadtest` with one public
board of 200 issues and 500 synthetic voters, and writes a logged-in session
cookie per voter. With several web replicas, run the `cat` against the
replica that seeded (`--index N`).

## 3. Run

```sh
docker run --rm --network host -v "$PWD:/data:z" -v "$PWD/../loadtest:/scripts:z" \
  grafana/k6 run -e BASE_URL=http://localhost -e SESSIONS=/data/sessions.json \
  -e VUS=500 -e RAMP=1m -e DURATION=10m /scripts/vote.js
```

While it runs, watch `gravas_recompute_lag_seconds` on `/metrics` (should
stay under 60 s) and try `docker kill` on one web replica: Traefik's health
checks and retries should keep failed requests near zero.

## 4. Clean up

```sh
docker compose exec -T web bin/rails gravas:loadtest:clean
```

## Results (December 2026)

One 12-core machine running everything (k6, Traefik, 3 web replicas with 5
threads each, PostgreSQL, one job worker), 500 voters, 200 issues, Elo:

| Run | Requests | Failed | p95 matchup | p95 vote | Notes |
| --- | --- | --- | --- | --- | --- |
| 3 min steady | 62,752 | 0 | 75 ms | 84 ms | ~210 requests/s |
| 10 min, one replica killed for 1 min | 158,919 | 10 | 334 ms | 426 ms | 150k votes; recompute every 30 s, 0.9 s at 150k votes |
| 2 min, one replica killed for 30 s, Traefik dial timeout 2 s | 44,986 | 9 | 979 ms | 872 ms | slowest request 4 s instead of 44 s |

Failed requests are votes that were in flight on the killed replica (writes
are not retried). With a third of the capacity gone, the remaining replicas
on the same machine queue requests, hence the higher p95 during the outage.
