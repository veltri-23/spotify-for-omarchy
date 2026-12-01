import QtQuick

// Test stand-in for Omarchy's PopupCard: an item instead of its own window,
// with the same padded content holder.
Item {
  id: root
  property Item anchorItem
  property QtObject bar
  property bool open: false
  property int padding: 14
  property int contentWidth: 280
  property int contentHeight: 200
  property string triggerMode: "click"
  readonly property var anchorWindow: null
  function fittedContentWidth(width) { return width }
  function fittedContentHeight(height) { return height + padding * 2 }

  default property alias contentItem: holder.children
  width: contentWidth
  height: contentHeight

  Item {
    id: holder
    anchors.fill: parent
    anchors.margins: root.padding
  }
}
