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
  required property string breakLabel
  signal lineSelected(real start)
  property bool following: true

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

  function centerLine(animate = true) {
    if (!following || currentIndex < 0 || pointer.hovered) return
    // Measure where the line belongs, then glide there from where we are.
    const from = contentY
    positionViewAtIndex(currentIndex, ListView.Center)
    const to = contentY
    scroller.stop()
    if (!animate || Math.abs(to - from) < 1) return
    contentY = from
    scroller.from = from
    scroller.to = to
    scroller.start()
  }

  NumberAnimation {
    id: scroller
    target: view
    property: "contentY"
    duration: Style.duration(260)
    easing.type: Easing.Bezier
    easing.bezierCurve: Style.easeOut
  }

  // Hold the lines still while the pointer is over them, so a click lands on
  // the line that was aimed at; catch up when it leaves.
  HoverHandler {
    id: pointer
    onHoveredChanged: if (!hovered) Qt.callLater(view.centerLine)
  }

  onCurrentIndexChanged: Qt.callLater(centerLine)
  onModelChanged: {
    following = true
    Qt.callLater(centerLine, false)
  }
  onFollowingChanged: if (following) centerLine()
  onMovementStarted: {
    scroller.stop()
    if (timed) following = false
  }

  Controls.ScrollBar.vertical: Controls.ScrollBar {}

  function escaped(text) {
    return String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
  }

  delegate: Item {
    id: row
    required property int index
    required property var modelData
    readonly property bool instrumental: modelData.instrumental ?? false
    readonly property bool active: view.activeLine === index
    readonly property var words: modelData.words ?? []
    readonly property bool clickable: view.timed && view.seekable && !!modelData.text
    // Karaoke: the sung line is full size and bright; the rest step down and
    // fade with distance. Scale, not font size, so the list never re-flows.
    readonly property int distance: view.timed && view.activeLine >= 0 ? Math.abs(index - view.activeLine) : 0

    function jump() {
      if (!clickable) return
      view.following = true
      view.lineSelected(modelData.start)
    }

    Accessible.role: clickable ? Accessible.Button : Accessible.StaticText
    Accessible.name: instrumental ? view.breakLabel : modelData.text
    Accessible.onPressAction: jump()

    width: view.width - Style.space(8)
    height: line.implicitHeight + Style.space(14)
    opacity: !view.timed || active ? 1 : Math.max(0.25, 0.75 - (distance - 1) * 0.16)
    scale: !view.timed || active ? 1 : 0.86
    Behavior on scale { NumberAnimation { duration: Style.duration(220); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
    Behavior on opacity { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }

    HoverHandler {
      id: hover
      enabled: row.clickable
      cursorShape: Qt.PointingHandCursor
    }
    TapHandler {
      enabled: row.clickable
      onTapped: row.jump()
    }

    Rectangle {
      anchors.fill: parent
      radius: Style.space(8)
      color: Qt.alpha(view.ink, 0.07)
      visible: hover.hovered && !row.active
    }

    Text {
      id: line
      width: parent.width - Style.space(20)
      x: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
      // The sung line colors each word as it is reached.
      textFormat: row.active && row.words.length ? Text.StyledText : Text.PlainText
      text: row.instrumental ? "♪  ·  ·  ·"
        : row.active && row.words.length
          ? row.words.map(word => "<font color=\"" + (word.start <= view.elapsed ? view.highlightInk : view.ink) + "\">"
              + view.escaped(word.text) + "</font>").join("")
          : row.modelData.text || " "
      color: row.active && row.instrumental ? view.highlightInk
        : row.active ? view.ink : view.timed ? Qt.alpha(view.ink, 0.9) : view.ink
      font.family: view.family
      font.pixelSize: Math.round(Style.font.title * 1.25)
      font.bold: true
    }
  }
}
