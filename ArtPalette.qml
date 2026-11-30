import QtQuick

// Reads the current cover at 24×24 and picks colors from it: `accent`, the
// cover's most vivid hue made readable against `background`, and `glow`, its
// overall tone. Covers without a clear hue (greyscale, mostly black or white)
// fall back to `fallback`. Painting stays off screen: the canvas has no size
// on screen and is only asked to paint when the cover changes.
Item {
  id: palette

  property url source: ""
  property color background: "#101010"
  property color fallback: "#1ed760"

  readonly property color accent: _accent
  readonly property color glow: _glow
  readonly property bool fromArt: _fromArt
  // Dark or light text for something filled with the accent.
  readonly property color onAccent: luminance(_accent) > 0.4 ? "#101010" : "#ffffff"

  property color _accent: fallback
  property color _glow: background
  property bool _fromArt: false

  width: 0
  height: 0
  // The canvas is cropped away; it paints for its pixels, not to be seen.
  clip: true

  onSourceChanged: load()
  onFallbackChanged: if (!_fromArt) _accent = readable(fallback, false)
  onBackgroundChanged: if (_fromArt) canvas.requestPaint()
  Component.onCompleted: load()

  function load() {
    if (!source || String(source) === "") {
      _fromArt = false
      _accent = readable(fallback, false)
      _glow = background
      return
    }
    if (canvas.isImageLoaded(source)) canvas.requestPaint()
    else canvas.loadImage(source)
  }

  function luminance(c) {
    const channel = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
    return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
  }

  function contrast(a, b) {
    const la = luminance(a), lb = luminance(b)
    return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05)
  }

  // Lighten on dark backgrounds, darken on light ones, until the accent reads
  // at 3:1 (the large-text and UI-component threshold). Colors from art are
  // pushed into a vivid range first, since averaging pixels dulls them.
  function readable(c, vivid = true) {
    const dark = luminance(background) < 0.4
    let h = c.hslHue, s = c.hslSaturation, l = c.hslLightness
    if (vivid) {
      s = Math.max(0.55, Math.min(0.9, s * 1.3))
      l = Math.max(0.35, Math.min(0.65, l))
    }
    let out = Qt.hsla(h, s, l, 1)
    for (let i = 0; i < 20 && contrast(out, background) < 3; i++) {
      l = dark ? Math.min(0.92, l + 0.04) : Math.max(0.08, l - 0.04)
      out = Qt.hsla(h, s, l, 1)
    }
    return out
  }

  Canvas {
    id: canvas
    width: 24
    height: 24
    visible: true
    renderTarget: Canvas.Image
    renderStrategy: Canvas.Immediate

    onImageLoaded: requestPaint()

    onPaint: {
      const ctx = getContext("2d")
      if (!palette.source || !isImageLoaded(palette.source)) return
      ctx.clearRect(0, 0, width, height)
      ctx.drawImage(palette.source, 0, 0, width, height)
      const data = ctx.getImageData(0, 0, width, height).data

      // Weigh each pixel's hue by how vivid it is, in 24 hue buckets.
      const buckets = []
      for (let i = 0; i < 24; i++) buckets.push({ w: 0, r: 0, g: 0, b: 0 })
      let r = 0, g = 0, b = 0, n = 0
      for (let i = 0; i < data.length; i += 4) {
        const c = Qt.rgba(data[i] / 255, data[i + 1] / 255, data[i + 2] / 255, 1)
        r += c.r; g += c.g; b += c.b; n++
        const s = c.hsvSaturation, v = c.hsvValue
        if (s < 0.18 || v < 0.2) continue
        const weight = s * s * v
        const bucket = buckets[Math.min(23, Math.floor(Math.max(0, c.hsvHue) * 24))]
        bucket.w += weight; bucket.r += c.r * weight; bucket.g += c.g * weight; bucket.b += c.b * weight
      }
      // Pool each hue with its neighbours, so a cover spread across nearby
      // hues still has a clear color.
      let best = null, bestWeight = 0
      for (let i = 0; i < 24; i++) {
        const group = [buckets[(i + 23) % 24], buckets[i], buckets[(i + 1) % 24]]
        const weight = group.reduce((sum, item) => sum + item.w, 0)
        if (weight > bestWeight) {
          bestWeight = weight
          best = group.reduce((sum, item) => ({ w: sum.w + item.w, r: sum.r + item.r, g: sum.g + item.g, b: sum.b + item.b }),
                              { w: 0, r: 0, g: 0, b: 0 })
        }
      }
      palette._glow = n ? Qt.rgba(r / n, g / n, b / n, 1) : palette.background
      // A hue covering too little of the cover is noise, not its color.
      if (!best || best.w < n * 0.03) {
        palette._fromArt = false
        palette._accent = palette.readable(palette.fallback, false)
        return
      }
      palette._fromArt = true
      palette._accent = palette.readable(Qt.rgba(best.r / best.w, best.g / best.w, best.b / best.w, 1))
    }
  }
}
