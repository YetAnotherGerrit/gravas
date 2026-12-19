import { describe, expect, it } from 'vitest'

import { decayHint } from '../lib/decay'

describe('decayHint', () => {
  it('warns when votes fade but are never or only much later renewed', () => {
    expect(decayHint(null, null)).toBeNull()
    expect(decayHint(30, null)).toBe('never')
    expect(decayHint(30, 61)).toBe('later')
    expect(decayHint(30, 60)).toBeNull()
    expect(decayHint(30, 14)).toBeNull()
  })
})
