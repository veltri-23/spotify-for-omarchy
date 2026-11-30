import QtQuick
import qs.Commons
import qs.Ui as Ui

Item {
  id: root

  property string preset: "standard"
  property bool easterEgg: false
  property bool playing: false
  property bool preview: false

  property alias bar: input.bar
  property alias value: input.value
  property alias minimum: input.minimum
  property alias maximum: input.maximum
  property alias step: input.step
  property alias integer: input.integer
  property alias fillColor: input.fillColor
  property alias liveValue: input.liveValue
  property alias dragging: input.dragging

  signal moved(real value)
  signal released(real value)
  signal rightClicked()

  readonly property bool hasBlade: !easterEgg && width >= Style.space(86)
    && ["luke", "anakin", "mace", "red"].includes(preset)
  readonly property bool illustrated: hasBlade || easterEgg
  readonly property color bladeColor: preset === "luke" ? "#54f889"
    : preset === "anakin" ? "#53b8ff" : preset === "mace" ? "#b77aff" : "#ff425e"
  readonly property real unit: Math.max(0.5, Math.min(Style.space(1), height / 36))
  readonly property real railStart: input.x + input.trackX(0)
  readonly property real railEnd: input.x + input.trackX(1)
  readonly property real tip: input.x + input.trackX(input.progress)

  // Time increases from left to right, including in a mirrored panel.
  LayoutMirroring.enabled: false
  LayoutMirroring.childrenInherit: true
  implicitWidth: input.implicitWidth
  implicitHeight: illustrated ? Math.max(input.implicitHeight, Style.space(36)) : input.implicitHeight

  Ui.PanelSlider {
    id: input
    x: root.hasBlade ? Style.space(38) : 0
    width: root.width - x
    height: root.height
    // Opacity leaves the native slider's hit area, drag logic and wheel intact.
    opacity: root.illustrated ? 0 : 1
    onMoved: value => root.moved(value)
    onReleased: value => root.released(value)
    onRightClicked: root.rightClicked()
  }

  Canvas {
    id: art
    anchors.fill: parent
    visible: root.illustrated
    opacity: root.enabled || root.preview ? 1 : 0.6

    function rounded(ctx, x, y, w, h, radius, paint) {
      if (w <= 0 || h <= 0) return
      const r = Math.min(radius, w / 2, h / 2)
      ctx.beginPath()
      ctx.moveTo(x + r, y)
      ctx.arcTo(x + w, y, x + w, y + h, r)
      ctx.arcTo(x + w, y + h, x, y + h, r)
      ctx.arcTo(x, y + h, x, y, r)
      ctx.arcTo(x, y, x + w, y, r)
      ctx.closePath()
      ctx.fillStyle = paint
      ctx.fill()
    }

    function ribbon(ctx, y, h, stops) {
      const gradient = ctx.createLinearGradient(0, y, 0, y + h)
      for (const stop of stops) gradient.addColorStop(stop[0], stop[1])
      return gradient
    }

    function bloom(ctx, x, y, radius, color, strength) {
      const gradient = ctx.createRadialGradient(x, y, 0, x, y, radius)
      gradient.addColorStop(0, Qt.alpha(color, strength))
      gradient.addColorStop(0.36, Qt.alpha(color, strength * 0.6))
      gradient.addColorStop(1, Qt.alpha(color, 0))
      ctx.fillStyle = gradient
      ctx.fillRect(x - radius, y - radius, radius * 2, radius * 2)
    }

    function metal(ctx, x, y, w, h, finish) {
      const palette = finish === "brass"
        ? ["#7d4f24", "#f4d791", "#b9884b", "#50301b"]
        : finish === "dark" ? ["#171c22", "#5b6469", "#252b34", "#111517"]
        : ["#51606b", "#e9eff2", "#a2aeb5", "#444951"]
      rounded(ctx, x, y, w, h, 1.1, ribbon(ctx, y, h, [
        [0, palette[0]], [0.23, palette[1]], [0.49, palette[2]], [1, palette[3]]
      ]))
    }

    function paintHilt(ctx, x, y, scale) {
      ctx.save()
      // Draw all hilts in a small coordinate system with the blade at x=43.
      ctx.translate(x - 43 * scale, y)
      ctx.scale(scale, scale)
      metal(ctx, 0, -5, 43, 10, "dark")

      switch (root.preset) {
      case "luke":
        metal(ctx, 0, -6, 7, 12, "silver")
        metal(ctx, 7, -6, 19, 12, "dark")
        for (let i = 9; i < 24; i += 3)
          rounded(ctx, i, -5.2, 1.3, 10.4, 0.4, "#151a1e")
        metal(ctx, 24, -6, 7, 12, "silver")
        metal(ctx, 26, -8.5, 5, 4.6, "brass")
        metal(ctx, 31, -3, 6, 6, "brass")
        metal(ctx, 37, -6.5, 6, 13, "silver")
        break
      case "anakin":
        metal(ctx, 0, -6, 43, 12, "silver")
        for (let i = 3; i < 20; i += 3)
          rounded(ctx, i, -4.5, 2.15, 9, 0.55, "#202832")
        metal(ctx, 19, -7, 5, 14, "dark")
        metal(ctx, 25, -5, 10, 10, "silver")
        ctx.fillStyle = "#dce8ee"
        ctx.beginPath()
        ctx.moveTo(32, -6)
        ctx.lineTo(40, -9)
        ctx.lineTo(43, -6)
        ctx.lineTo(43, -2.1)
        ctx.lineTo(32, -3.1)
        ctx.closePath()
        ctx.fill()
        rounded(ctx, 27, -5.5, 3.2, 2.6, 0.8, "#8d5f41")
        break
      case "mace":
        metal(ctx, 0, -6.2, 42, 12.4, "silver")
        metal(ctx, 0, -7, 4.5, 14, "brass")
        rounded(ctx, 6, -3.2, 18, 6.4, 1.7, "#24222a")
        for (const i of [9, 14, 19])
          rounded(ctx, i, -2.4, 1.5, 4.8, 0.4, "#58535b")
        metal(ctx, 24, -7, 4.3, 14, "brass")
        metal(ctx, 29, -5, 6, 10, "dark")
        metal(ctx, 35, -7.8, 8, 15.6, "brass")
        rounded(ctx, 36.5, -5.2, 5, 10.4, 1.4, "#393036")
        break
      default:
        metal(ctx, 0, -7, 6, 14, "silver")
        metal(ctx, 7, -5.6, 19, 11.2, "dark")
        for (let i = 9; i < 24; i += 3)
          rounded(ctx, i, -5, 1.8, 10, 0.4, "#15171b")
        metal(ctx, 25, -6, 8, 12, "silver")
        metal(ctx, 27, -8.5, 6, 4.5, "dark")
        rounded(ctx, 29, -7.7, 2, 1.8, 0.75, "#f4636c")
        metal(ctx, 33, -7, 10, 14, "dark")
        rounded(ctx, 39, -5.5, 4, 2.4, 0.5, "#636b71")
      }

      rounded(ctx, 42, -2.3, 1.8, 4.6, 0.8, root.bladeColor)
      ctx.restore()
    }

    function paintBlade(ctx, left, right, tip, y, u) {
      const color = root.bladeColor
      rounded(ctx, left, y - 0.8 * u, right - left, 1.6 * u, u, Qt.alpha(color, 0.20))

      const length = tip - left
      if (length > u) {
        // Light spills below the blade independently of its bright core.
        rounded(ctx, left, y - 7 * u, length + 5 * u, 21 * u, 6 * u, ribbon(ctx, y - 7 * u, 21 * u, [
          [0, Qt.alpha(color, 0)], [0.37, Qt.alpha(color, 0.18)], [0.65, Qt.alpha(color, 0.24)], [1, Qt.alpha(color, 0)]
        ]))
        rounded(ctx, left, y - 4.1 * u, length, 8.2 * u, 4 * u, Qt.alpha(color, 0.26))
        rounded(ctx, left, y - 2.7 * u, length, 5.4 * u, 2.7 * u, color)
        rounded(ctx, left, y - 1.2 * u, length, 2.4 * u, 1.2 * u, Qt.tint(color, "#d8ffffff"))
      }

      bloom(ctx, left, y, 10 * u, color, 0.64)
      paintHilt(ctx, left, y, u)
      bloom(ctx, tip, y, 6.5 * u, color, 0.40)
      rounded(ctx, tip - 0.9 * u, y - 2.4 * u, 1.8 * u, 4.8 * u, u, "#fffdfb")
    }

    function paintBlunt(ctx, left, right, tip, y, u) {
      const remaining = right - tip
      const fade = Math.min(1, Math.max(0, remaining / (13 * u)))
      rounded(ctx, left, y - 0.7 * u, right - left, 1.4 * u, u, Qt.alpha(root.fillColor, 0.20))
      rounded(ctx, left, y - 0.7 * u, tip - left, 1.4 * u, u, "#99664d")

      if (fade <= 0) return
      ctx.save()
      ctx.globalAlpha = fade
      const top = y - 3.9 * u
      const height = 7.8 * u
      rounded(ctx, tip, top, remaining, height, 3 * u, ribbon(ctx, top, height, [
        [0, "#81513a"], [0.28, "#cc9872"], [0.44, "#b67e56"], [0.82, "#79452c"], [1, "#52301f"]
      ]))

      const rollLength = Math.min(remaining, 18 * u)
      rounded(ctx, right - rollLength, top + u, rollLength, height - 2 * u, 2 * u, "#9b684b")
      rounded(ctx, right - 4 * u, top + 0.7 * u, 3 * u, height - 1.4 * u, 1.4 * u, "#523225")
      rounded(ctx, tip + Math.min(4 * u, remaining), y - 1.9 * u, Math.max(0, remaining - 11 * u),
        0.9 * u, 0.45 * u, "#d0a585")
      if (remaining > 24 * u) {
        ctx.beginPath()
        ctx.moveTo(tip + 7 * u, y + 1.8 * u)
        ctx.quadraticCurveTo(tip + remaining / 2, y + 2.6 * u, right - 10 * u, y - 1.7 * u)
        ctx.strokeStyle = "#82513a"
        ctx.lineWidth = 0.75 * u
        ctx.stroke()
      }

      const stripe = Math.min(5 * u, remaining)
      rounded(ctx, tip, top - 0.2 * u, stripe, height + 0.4 * u, 1.7 * u, "#574b47")
      rounded(ctx, tip + 1.6 * u, top + 0.25 * u, Math.max(0, stripe - 1.6 * u), height - 0.5 * u, 1.1 * u, "#a04b34")
      bloom(ctx, tip + 2.1 * u, y, 10 * u, "#ff6a38", 0.56)
      rounded(ctx, tip + 2.2 * u, y - 2.8 * u, 1.6 * u, 5.6 * u, 0.75 * u, "#ffb267")
      ctx.restore()
    }

    onPaint: {
      const ctx = getContext("2d")
      ctx.reset()
      ctx.clearRect(0, 0, width, height)
      if (!root.illustrated || root.railEnd <= root.railStart) return
      if (root.easterEgg) paintBlunt(ctx, root.railStart, root.railEnd, root.tip, height / 2, root.unit)
      else paintBlade(ctx, root.railStart, root.railEnd, root.tip, height / 2, root.unit)
    }
    onVisibleChanged: if (visible) requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
  }

  // The ember breathes while the record plays; stop updating when the panel
  // is hidden, paused, or reduced motion has been selected.
  Rectangle {
    id: ember
    visible: root.easterEgg && input.progress < 1
    x: root.tip + root.unit
    anchors.verticalCenter: parent.verticalCenter
    width: 2.1 * root.unit
    height: 3.3 * root.unit
    radius: width / 2
    color: "#fff0bc"
    property real flicker: 0.7
    opacity: flicker * Math.min(1, (1 - input.progress) * 16)

    SequentialAnimation {
      running: ember.visible && root.visible && root.playing && !Style.reduceMotion
      loops: Animation.Infinite
      onStopped: ember.flicker = 0.7
      NumberAnimation { target: ember; property: "flicker"; to: 0.25; duration: Style.duration(250); easing.type: Easing.InOutQuad }
      NumberAnimation { target: ember; property: "flicker"; to: 0.7; duration: Style.duration(210); easing.type: Easing.InOutQuad }
    }
  }

  onPresetChanged: if (art.visible) art.requestPaint()
  onTipChanged: if (art.visible) art.requestPaint()
  onRailStartChanged: if (art.visible) art.requestPaint()
  onRailEndChanged: if (art.visible) art.requestPaint()
  onEasterEggChanged: if (art.visible) art.requestPaint()
  onFillColorChanged: if (art.visible) art.requestPaint()
}
