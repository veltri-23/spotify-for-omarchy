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

  readonly property bool hasBlade: !easterEgg && width >= Style.space(112)
    && ["emerald", "azure", "amethyst", "crimson"].includes(preset)
  readonly property bool illustrated: hasBlade || easterEgg
  readonly property color bladeColor: preset === "emerald" ? "#54f889"
    : preset === "azure" ? "#53b8ff" : preset === "amethyst" ? "#b77aff" : "#ff425e"
  readonly property real hiltWidth: Math.min(Style.space(128), width * (preview ? 0.46 : 0.34), height * 4.8)
  readonly property real rollHeight: Math.min(height * 0.76, Math.max(Style.space(16), (railEnd - railStart) * 0.063))
  readonly property real unit: Math.max(0.5, Math.min(Style.space(1), height / 36))
  readonly property real railStart: input.x + input.trackX(0)
  readonly property real railEnd: input.x + input.trackX(1)
  readonly property real tip: input.x + input.trackX(input.progress)

  // Time increases from left to right, including in a mirrored panel.
  LayoutMirroring.enabled: false
  LayoutMirroring.childrenInherit: true
  implicitWidth: input.implicitWidth
  implicitHeight: illustrated ? Math.max(input.implicitHeight, Style.space(40)) : input.implicitHeight

  Ui.PanelSlider {
    id: input
    x: root.hasBlade ? root.hiltWidth - Style.space(3) : 0
    width: root.width - x
    height: root.height
    // Opacity leaves the native slider's hit area, drag logic and wheel intact.
    opacity: root.illustrated ? 0 : 1
    onMoved: value => root.moved(value)
    onReleased: value => root.released(value)
    onRightClicked: root.rightClicked()
  }

  Image {
    visible: root.hasBlade
    source: visible ? "art/" + root.preset + ".webp" : ""
    anchors.verticalCenter: parent.verticalCenter
    width: root.hiltWidth
    x: root.railStart - width + Style.space(3)
    height: implicitHeight * width / Math.max(1, implicitWidth)
    opacity: root.enabled || root.preview ? 1 : 0.6
    mipmap: true
  }

  // Keep the original wrap fixed and reveal less of it as the ember advances.
  Item {
    id: roll

    visible: root.easterEgg && width > 0
    clip: true
    x: root.tip
    width: Math.max(0, root.railEnd - x)
    height: root.height
    opacity: Math.min(1, width / Style.space(10)) * (root.enabled || root.preview ? 1 : 0.6)

    Image {
      anchors.verticalCenter: parent.verticalCenter
      x: root.railStart - roll.x
      width: root.railEnd - root.railStart
      height: root.rollHeight
      source: roll.visible ? "art/blunt.webp" : ""
      mipmap: true
    }

    Image {
      anchors.verticalCenter: parent.verticalCenter
      width: root.rollHeight * 0.72
      height: root.rollHeight
      source: roll.visible && roll.x > root.railStart + root.unit ? "art/blunt-tip.webp" : ""
      mipmap: true
    }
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

    function paintBlade(ctx, left, right, tip, y, u) {
      const color = root.bladeColor
      rounded(ctx, left, y - 0.8 * u, right - left, 1.6 * u, u, Qt.alpha(color, 0.20))

      const length = tip - left
      if (length > u) {
        // Light spills below the blade independently of its bright core.
        // A capsule ending at the tip; a squarer spill past it read as a box.
        rounded(ctx, left, y - 7 * u, length, 21 * u, 10.5 * u, ribbon(ctx, y - 7 * u, 21 * u, [
          [0, Qt.alpha(color, 0)], [0.37, Qt.alpha(color, 0.18)], [0.65, Qt.alpha(color, 0.24)], [1, Qt.alpha(color, 0)]
        ]))
        rounded(ctx, left, y - 4.1 * u, length, 8.2 * u, 4 * u, Qt.alpha(color, 0.26))
        rounded(ctx, left, y - 2.7 * u, length, 5.4 * u, 2.7 * u, color)
        rounded(ctx, left, y - 1.2 * u, length, 2.4 * u, 1.2 * u, Qt.tint(color, "#d8ffffff"))
      }

      bloom(ctx, left, y, 10 * u, color, 0.64)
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
      const height = root.rollHeight
      const coal = "#f76a32"
      bloom(ctx, tip + 2 * u, y, height * 0.63, coal, 0.64)
      for (const [offset, size, strength] of [[-0.23, 1.2, 0.9], [0.06, 1.6, 0.92], [0.27, 0.8, 0.74]]) {
        const center = y + height * offset
        bloom(ctx, tip + 3.5 * u, center, size * 2.8 * u, coal, strength)
        rounded(ctx, tip + 3 * u, center, size * u, size * u, u, Qt.alpha("#ffca78", strength))
      }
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
    x: root.tip + 3 * root.unit
    anchors.verticalCenter: parent.verticalCenter
    width: 1.5 * root.unit
    height: 1.5 * root.unit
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
