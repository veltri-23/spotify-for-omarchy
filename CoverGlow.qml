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
    gradient: Gradient {
      GradientStop { position: 0; color: "white" }
      GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.55) }
      GradientStop { position: 0.8; color: "transparent" }
    }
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
      // Without a spread the mask is all or nothing and the fade ends in a hard edge.
      maskThresholdMin: 0
      maskSpreadAtMin: 1
    }
  }
}
