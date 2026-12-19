import type { Algorithm } from '@/api/types'

export const ALGORITHMS: Algorithm[] = ['elo', 'glicko2', 'bradley_terry', 'weng_lin']

export interface ParamSpec {
  key: string
  default: number
}

/** Mirrors Ranking::ALGORITHMS on the server (defaults shown as placeholders). */
export const ALGORITHM_PARAMS: Record<Algorithm, ParamSpec[]> = {
  elo: [{ key: 'k', default: 32 }],
  glicko2: [
    { key: 'tau', default: 0.5 },
    { key: 'period_days', default: 1 },
  ],
  bradley_terry: [{ key: 'prior', default: 1 }],
  weng_lin: [{ key: 'beta', default: 4.1667 }],
}
