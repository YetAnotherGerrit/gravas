/** Readable text color (near-black or white) for a label background, WCAG-style. */
export function labelTextColor(background: string | null | undefined): string {
  const hex = (background ?? '').replace('#', '')
  if (!/^[0-9a-f]{6}$/i.test(hex)) return 'inherit'
  const channel = (i: number) => {
    const c = parseInt(hex.slice(i, i + 2), 16) / 255
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4
  }
  const luminance = 0.2126 * channel(0) + 0.7152 * channel(2) + 0.0722 * channel(4)
  // Contrast against white vs. against #111: pick the larger.
  const onWhite = 1.05 / (luminance + 0.05)
  const onDark = (luminance + 0.05) / (0.0056 + 0.05)
  return onDark >= onWhite ? '#111111' : '#ffffff'
}
