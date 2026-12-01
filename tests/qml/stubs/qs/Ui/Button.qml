import QtQuick

// Test stand-in for Omarchy's Button: like the real one, a hover-enabled
// MouseArea takes the pointer while it is over the button, and a click
// focuses a focusable button, whose focus ring then shows.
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
  readonly property bool _showFocusRing: focusable && activeFocus
  activeFocusOnTab: focusable
  Keys.onReturnPressed: if (focusable) root.clicked()
  Keys.onEnterPressed: if (focusable) root.clicked()
  Keys.onSpacePressed: if (focusable) root.clicked()

  implicitWidth: 30
  implicitHeight: 30

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    onClicked: {
      if (root.focusable) root.forceActiveFocus()
      root.clicked()
    }
  }
}
