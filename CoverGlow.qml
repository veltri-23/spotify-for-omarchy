import QtQuick
import QtQuick.Effects
import qs.Commons

// A blurred, faded copy of the cover behind Now Playing. It is rendered into
// a layer, so it is drawn again only when the cover changes, not every frame,
// and it fades out toward the bottom so the controls sit on the plain card.
Item {
  id: glow

  property url source: ""
  property real radius: Style.cornerRadius
  property real strength: 0.5
  // The card's color: the glow fades into it, so it ends without an edge.
  property color base: "black"

  Image {
    id: picture
    anchors.fill: parent
    source: glow.source
    // Small on purpose: it is blurred to a wash, so detail is wasted work.
    sourceSize.width: 64
    sourceSize.height: 64
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    visible: false
  }

  Rectangle {
    id: fade
    anchors.fill: parent
    radius: glow.radius
    visible: false
    layer.enabled: true
    // Only rounds the top corners to the card's; the fade is painted below.
    color: "white"
  }

  Item {
    anchors.fill: parent
    layer.enabled: true
    opacity: picture.status === Image.Ready ? glow.strength : 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(250); easing.type: Easing.OutCubic } }

    MultiEffect {
      anchors.fill: parent
      source: picture
      blurEnabled: true
      blur: 1
      blurMax: 64
      saturation: 0.25
      brightness: -0.15
      maskEnabled: true
      maskSource: fade
      maskThresholdMin: 0.5
      maskSpreadAtMin: 0.2
    }
  }

  // Fade into the card by painting its color over the lower part. A painted
  // gradient ends exactly on the card's color, where a fading mask left a
  // visible line.
  Rectangle {
    anchors.fill: parent
    radius: glow.radius
    gradient: Gradient {
      GradientStop { position: 0; color: Qt.alpha(glow.base, 0) }
      GradientStop { position: 0.4; color: Qt.alpha(glow.base, 0.25) }
      GradientStop { position: 0.75; color: Qt.alpha(glow.base, 0.8) }
      GradientStop { position: 1; color: glow.base }
    }
  }
}
