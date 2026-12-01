import QtQuick

// Test stand-in for Omarchy's Button: like the real one, a hover-enabled
// MouseArea takes the pointer while it is over the button.
Item {
  id: root
  signal clicked()
  property string text
  property string iconText
  property int iconSize: 16
  property string tooltipText
  property bool focusable
  property bool selected
  property color foreground
  property color accent
  property color background
  property color color
  property real radius
  property real fontSize
  property real horizontalPadding
  property real verticalPadding
  readonly property bool hot: mouseArea.containsMouse

  implicitWidth: 30
  implicitHeight: 30

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    onClicked: root.clicked()
  }
}
