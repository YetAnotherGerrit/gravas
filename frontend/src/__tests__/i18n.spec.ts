import { describe, expect, it } from 'vitest'

import de from '../i18n/de.json'
import en from '../i18n/en.json'
import { detectLocale } from '../i18n'

function keys(obj: object, prefix = ''): string[] {
  return Object.entries(obj).flatMap(([k, v]) =>
    typeof v === 'object' && v !== null ? keys(v, `${prefix}${k}.`) : [`${prefix}${k}`],
  )
}

describe('detectLocale', () => {
  it('prefers a stored choice', () => {
    expect(detectLocale('de', ['en-US'])).toBe('de')
  })

  it('uses the first supported browser language', () => {
    expect(detectLocale(null, ['fr-FR', 'de-AT', 'en'])).toBe('de')
  })

  it('ignores unsupported stored values and falls back to English', () => {
    expect(detectLocale('xx', ['fr', 'es'])).toBe('en')
  })
})

describe('translations', () => {
  it('German has exactly the same keys as English', () => {
    expect(keys(de).sort()).toEqual(keys(en).sort())
  })
})
