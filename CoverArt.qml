import QtQuick
import QtQuick.Effects
import qs.Commons

// The hero cover: rounded, with a soft shadow, and a crossfade when the song
// changes so the art doesn't jump. The new cover fades in over the old one,
// which stays until it is covered, so the picture never dims in between.
Item {
  id: art

  property url source: ""
  property color ink: "white"
  property real radius: Style.space(14)
  readonly property Image front: frontIsFirst ? first : second
  readonly property Image back: frontIsFirst ? second : first
  readonly property bool ready: front.status === Image.Ready && String(front.source) !== ""

  property bool frontIsFirst: true

  // The new cover loads behind the shown one and comes forward once ready.
  // MPRIS briefly reports no art between tracks, so an empty source only
  // clears the cover if it stays empty.
  function update() {
    const target = String(source)
    if (target === "") {
      clearLater.restart()
      return
    }
    clearLater.stop()
    if (String(front.source) === target) return
    if (String(back.source) === target && back.status === Image.Ready) frontIsFirst = !frontIsFirst
    else back.source = target
  }

  function backLoaded(image) {
    if (image === back && image.status === Image.Ready && String(image.source) === String(source)) frontIsFirst = !frontIsFirst
  }

  onSourceChanged: update()
  Component.onCompleted: update()

  Timer {
    id: clearLater
    interval: 400
    onTriggered: if (String(art.source) === "") { art.front.source = ""; art.back.source = "" }
  }

  // Shadow: a blurred rounded block offset below the cover.
  Rectangle {
    id: shadowShape
    anchors.fill: parent
    radius: art.radius
    color: "black"
    visible: false
  }
  MultiEffect {
    source: shadowShape
    anchors.fill: parent
    anchors.topMargin: Style.space(10)
    visible: art.ready
    blurEnabled: true
    blur: 1
    blurMax: 48
    autoPaddingEnabled: true
    opacity: 0.45
  }

  Rectangle {
    anchors.fill: parent
    radius: art.radius
    color: Qt.alpha(art.ink, 0.08)
    visible: !art.ready

    Text {
      anchors.centerIn: parent
      text: "󰝚"
      color: Qt.alpha(art.ink, 0.45)
      font.family: Style.font.family
      font.pixelSize: Math.round(art.height * 0.28)
    }
  }

  Item {
    id: stack
    anchors.fill: parent
    visible: false
    layer.enabled: true

    Image {
      id: first
      anchors.fill: parent
      fillMode: Image.PreserveAspectCrop
      sourceSize.width: art.width * 2
      sourceSize.height: art.height * 2
      asynchronous: true
      z: art.frontIsFirst ? 1 : 0
      opacity: art.frontIsFirst ? 1 : 0
      onStatusChanged: art.backLoaded(first)
      Behavior on opacity {
        id: firstFade
        SequentialAnimation {
          // Leaving: wait under the incoming cover, then go.
          PauseAnimation { duration: firstFade.targetValue > 0 ? 0 : Style.duration(220) }
          NumberAnimation { duration: Style.duration(firstFade.targetValue > 0 ? 220 : 0); easing.type: Easing.OutCubic }
        }
      }
    }
    Image {
      id: second
      anchors.fill: parent
      fillMode: Image.PreserveAspectCrop
      sourceSize.width: art.width * 2
      sourceSize.height: art.height * 2
      asynchronous: true
      z: art.frontIsFirst ? 0 : 1
      opacity: art.frontIsFirst ? 0 : 1
      onStatusChanged: art.backLoaded(second)
      Behavior on opacity {
        id: secondFade
        SequentialAnimation {
          PauseAnimation { duration: secondFade.targetValue > 0 ? 0 : Style.duration(220) }
          NumberAnimation { duration: Style.duration(secondFade.targetValue > 0 ? 220 : 0); easing.type: Easing.OutCubic }
        }
      }
    }
  }

  Rectangle {
    id: roundMask
    anchors.fill: parent
    radius: art.radius
    visible: false
    layer.enabled: true
  }

  MultiEffect {
    anchors.fill: parent
    source: stack
    maskEnabled: true
    maskSource: roundMask
    // Follow the mask's alpha, so the rounded corners stay antialiased.
    maskThresholdMin: 0
    maskSpreadAtMin: 1
    visible: art.ready
  }
}
