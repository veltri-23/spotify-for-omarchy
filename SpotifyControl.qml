import QtQuick
import qs.Commons
import qs.Ui as Ui

Ui.Button {
  id: control

  required property color ink
  required property color highlightColor
  property string tone: "plain"
  // Icon color on the filled primary button; dark or light to read on the accent.
  property color onHighlight: "#101b14"
  // An on/off setting such as Shuffle: on reads as a green icon with a dot,
  // so it stays distinct from the hover and focus tint.
  property bool toggle: false
  // A toggle's state. Kept apart from `selected`, which Ui.Button answers by
  // recoloring the icon with the theme's selected color.
  property bool checked: false
  // Focus from Tab, not from a click (clicking focuses the button under the pointer).
  property bool keyboardFocus: false

  focusable: true
  foreground: tone === "primary" ? onHighlight : toggle && checked ? highlightColor : ink
  accent: highlightColor
  background: tone === "soft" ? Qt.alpha(ink, 0.075) : "transparent"
  radius: tone === "primary" ? height / 2 : Style.space(tone === "chip" ? 14 : 7)
  opacity: enabled ? 1 : 0.42
  color: tone === "primary" ? (hot ? Qt.lighter(highlightColor, 1.13) : highlightColor)
    : selected ? Qt.alpha(ink, 0.15)
    : hot || activeFocus ? Qt.alpha(ink, 0.10) : background
  fontSize: Style.font.body
  horizontalPadding: Style.space(tone === "chip" ? 8 : 10)
  verticalPadding: Style.space(tone === "chip" ? 4 : 6)

  onActiveFocusChanged: keyboardFocus = activeFocus && !hot

  // Ui.Button focuses a button when it's clicked and then keeps its focus
  // ring lit until something else takes focus, so a clicked Next stayed
  // boxed until the panel closed. Hand focus back to whatever had it before
  // the pointer came over; Tab still lands here and shows the ring.
  property Item focusBeforePointer: null
  onHotChanged: if (hot && !activeFocus) focusBeforePointer = Window.activeFocusItem
  // Set while a pointer press is under way, so Enter or Space pressed with
  // the pointer resting on the button still counts as the keyboard.
  property bool pointerClick: false
  // Above the button's own mouse area, which would otherwise take the press
  // first; a point handler only watches, so the press still reaches it.
  Item {
    anchors.fill: parent
    z: 1
    PointHandler {
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onActiveChanged: if (active) control.pointerClick = true
        else Qt.callLater(() => control.pointerClick = false)
    }
  }
  Connections {
    target: control
    function onClicked() {
      if (!control.pointerClick || control.keyboardFocus || !control.activeFocus) return
      const back = control.focusBeforePointer
      if (back && back !== control && back.visible) back.forceActiveFocus()
      else control.focus = false
    }
  }

  Accessible.role: Accessible.Button
  Accessible.name: tooltipText || text
  Accessible.onPressAction: if (enabled) clicked()

  Rectangle {
    visible: control.toggle && control.checked
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Style.space(1)
    width: Style.space(4)
    height: width
    radius: width / 2
    color: control.highlightColor
  }

  // Selected tabs, an active toggle, and the green play button already carry
  // a fill, so focus needs an outline of its own to show.
  Rectangle {
    visible: control.activeFocus && control.keyboardFocus
    anchors.fill: parent
    anchors.margins: -Style.space(3)
    radius: control.radius + Style.space(3)
    color: "transparent"
    border.width: Math.max(1, Style.space(2))
    border.color: control.highlightColor
  }
}
