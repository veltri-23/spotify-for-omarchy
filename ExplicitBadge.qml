import QtQuick
import qs.Commons

// Spotify's explicit-content mark: a small rounded square with an E.
Rectangle {
  id: badge

  property color ink: "white"
  property color paper: "black"
  property string label: "Explicit"
  property real size: Style.space(15)

  implicitWidth: size
  implicitHeight: size
  radius: Style.space(3)
  color: Qt.alpha(ink, 0.62)

  Accessible.role: Accessible.StaticText
  Accessible.name: label

  Text {
    anchors.centerIn: parent
    text: "E"
    textFormat: Text.PlainText
    color: badge.paper
    font.family: Style.font.family
    font.pixelSize: Math.round(badge.size * 0.72)
    font.bold: true
    Accessible.ignored: true
  }
}
