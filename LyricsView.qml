pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import qs.Commons

ListView {
  id: view

  required property color ink
  required property color highlightInk
  required property string family
  required property real elapsed
  required property bool timed
  required property bool seekable
  signal lineSelected(real start)
  property bool following: true

  readonly property var activeEntry: activeLine >= 0 ? model[activeLine] : null
  readonly property bool estimated: activeEntry?.estimated ?? false
  readonly property bool wordTimed: (activeEntry?.words?.length ?? 0) > 0 && !estimated
  readonly property int activeLine: {
    if (!timed) return -1
    let low = 0
    let high = model?.length ?? 0
    while (low < high) {
      const middle = (low + high) >>> 1
      if (model[middle].start <= elapsed) low = middle + 1
      else high = middle
    }
    return low - 1
  }

  currentIndex: following ? activeLine : -1
  clip: true
  boundsBehavior: Flickable.StopAtBounds
  spacing: Style.space(5)

  function centerLine() {
    if (following && currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Center)
  }

  onCurrentIndexChanged: Qt.callLater(centerLine)
  onModelChanged: {
    following = true
    Qt.callLater(centerLine)
  }
  onFollowingChanged: if (following) centerLine()
  onMovementStarted: if (timed) following = false

  Controls.ScrollBar.vertical: Controls.ScrollBar {}

  delegate: Rectangle {
    id: row
    required property int index
    required property var modelData
    readonly property bool active: view.activeLine === index && modelData.text !== ""
    readonly property var words: modelData.words ?? []
    readonly property bool clickable: view.timed && view.seekable && !!modelData.text

    function jump() {
      if (!clickable) return
      view.following = true
      view.lineSelected(modelData.start)
    }

    Accessible.role: clickable ? Accessible.Button : Accessible.StaticText
    Accessible.name: modelData.text
    Accessible.onPressAction: jump()

    HoverHandler {
      id: hover
      enabled: row.clickable
      cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
      enabled: row.clickable
      onTapped: row.jump()
    }
    width: view.width - Style.space(8)
    height: active && words.length ? wordFlow.implicitHeight + Style.space(16)
      : line.implicitHeight + Style.space(16)
    radius: Style.space(6)
    color: active ? Qt.alpha(view.highlightInk, 0.12)
      : hover.hovered ? Qt.alpha(view.ink, 0.09) : "transparent"

    Text {
      id: line
      width: parent.width - Style.space(20)
      x: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      visible: !row.active || !row.words.length
      text: row.modelData.text || " "
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      color: view.timed ? Qt.alpha(view.ink, 0.56) : view.ink
      font.family: view.family
      font.pixelSize: Style.font.title
      font.bold: true
    }

    Flow {
      id: wordFlow
      x: Style.space(10)
      y: Style.space(8)
      width: parent.width - Style.space(20)
      visible: row.active && row.words.length > 0

      Repeater {
        model: row.active ? row.words : []

        Text {
          id: word
          required property var modelData
          width: Math.min(wordFlow.width, metrics.advanceWidth + 0.5)
          text: modelData.text
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: modelData.start <= view.elapsed ? view.highlightInk : view.ink
          font.family: view.family
          font.pixelSize: Style.font.title
          font.bold: true

          TextMetrics {
            id: metrics
            font: word.font
            text: word.text
          }
        }
      }
    }
  }
}
