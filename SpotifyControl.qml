import QtQuick
import qs.Commons
import qs.Ui as Ui

Ui.Button {
  id: control

  required property color ink
  required property color highlightColor
  property string tone: "plain"

  focusable: true
  foreground: tone === "primary" ? "#101b14" : ink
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

  Accessible.role: Accessible.Button
  Accessible.name: tooltipText || text
  Accessible.onPressAction: if (enabled) clicked()
}
