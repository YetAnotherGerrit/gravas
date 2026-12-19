// Gravas voting load test: every virtual user is a logged-in voter who
// fetches a matchup, thinks a moment and votes, over and over.
//
//   k6 run -e BASE_URL=https://gravas.example.org -e SESSIONS=sessions.json loadtest/vote.js
//
// See loadtest/README.md for seeding the voters and the targets.
import http from 'k6/http'
import { check, sleep } from 'k6'
import { SharedArray } from 'k6/data'

const BASE = (__ENV.BASE_URL || 'http://localhost:8088').replace(/\/$/, '')
const seed = JSON.parse(open(__ENV.SESSIONS || './sessions.json'))
const sessions = new SharedArray('sessions', () => seed.sessions)
const boardUrl = `${BASE}/api/v1/projects/${seed.project}/boards/${seed.board}`

export const options = {
  noCookiesReset: true, // stay logged in across iterations
  scenarios: {
    voters: {
      executor: 'ramping-vus',
      startVUs: 0,
      stages: [
        { duration: __ENV.RAMP || '1m', target: Number(__ENV.VUS || 500) },
        { duration: __ENV.DURATION || '10m', target: Number(__ENV.VUS || 500) },
        { duration: '30s', target: 0 },
      ],
    },
  },
  thresholds: {
    'http_req_duration{name:vote}': ['p(95)<150'],
    'http_req_duration{name:matchup}': ['p(95)<200'],
    http_req_failed: ['rate<0.01'],
    checks: ['rate>0.99'],
  },
}

let csrf = null

function login() {
  const session = sessions[(__VU - 1) % sessions.length]
  http.cookieJar().set(BASE, seed.cookie_name, session.cookie)
  const response = http.get(`${BASE}/api/v1/session`, { tags: { name: 'session' } })
  check(response, { 'logged in': (r) => r.status === 200 && r.json('user') !== null })
  csrf = response.json('csrf_token')
}

export default function () {
  if (!csrf) login()

  let response = http.get(`${boardUrl}/matchup`, { tags: { name: 'matchup' } })
  check(response, { 'matchup 200': (r) => r.status === 200 })
  for (let i = 0; i < 20; i++) {
    const token = response.status < 300 ? response.json('matchup.token') : null
    if (!token) {
      sleep(10) // done with the board (or an error): wait, then ask again
      return
    }
    sleep(1 + Math.random() * 2) // reading the two issues
    const choice = ['left', 'right', 'tie'][Math.floor(Math.random() * 3)]
    response = http.post(`${boardUrl}/matchup/vote`, JSON.stringify({ token, choice }), {
      headers: { 'Content-Type': 'application/json', 'X-CSRF-Token': csrf },
      tags: { name: 'vote' },
    })
    check(response, { 'vote 201': (r) => r.status === 201 })
  }
}
