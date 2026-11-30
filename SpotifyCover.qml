pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import qs.Commons

Rectangle {
  id: cover
  required property string url
  required property color ink
  property string dataUrl: ""
  implicitWidth: Style.space(36)
  implicitHeight: implicitWidth
  color: Qt.alpha(ink, 0.08)
  clip: true

  onUrlChanged: {
    dataUrl = ""
    if (loader.running) loader.running = false
    Qt.callLater(load)
  }

  Component.onCompleted: Qt.callLater(load)

  function load() {
    if (!url || loader.running) return
    loader.requestUrl = url
    loader.running = true
  }

  Process {
    id: loader
    property string requestUrl: ""
    command: ["python3", Qt.resolvedUrl("spotify.py").toString().replace(/^file:\/\//, ""), "artwork", requestUrl]
    stdout: StdioCollector { id: output }
    onExited: function(code) {
      if (requestUrl !== cover.url || code !== 0) return
      try { cover.dataUrl = JSON.parse(output.text).image ?? "" } catch (error) {}
    }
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
    source: cover.dataUrl
    sourceSize.width: width * 2
    sourceSize.height: height * 2
    fillMode: Image.PreserveAspectFit
    asynchronous: true
  }
}
