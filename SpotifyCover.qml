pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons

Rectangle {
  id: cover
  required property string url
  required property color ink
  required property var controller
  implicitWidth: Style.space(36)
  implicitHeight: implicitWidth
  color: Qt.alpha(ink, 0.08)
  clip: true

  onUrlChanged: Qt.callLater(load)
  onVisibleChanged: if (visible) Qt.callLater(load)
  Component.onCompleted: Qt.callLater(load)

  function load() {
    if (visible && url) controller.requestCover(url)
  }

  Text {
    visible: thumb.status !== Image.Ready
    anchors.centerIn: parent
    textFormat: Text.PlainText
    color: Qt.alpha(cover.ink, 0.55)
    text: "󰝚"
    font.family: Style.font.family
    font.pixelSize: Style.font.icon
  }

  Image {
    id: thumb
    anchors.fill: parent
    source: cover.controller.coverPath(cover.url)
    sourceSize.width: width * 2
    sourceSize.height: height * 2
    fillMode: Image.PreserveAspectFit
    asynchronous: true
  }
}
