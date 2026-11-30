pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import qs.Commons
import qs.Ui as Ui

ColumnLayout {
  id: picker

  required property var controller
  required property string currentPreset

  signal picked(string preset)
  signal backRequested()

  readonly property string fontFamily: controller.bar?.fontFamily ?? Style.font.family

  spacing: Style.spacing.md
  Keys.onEscapePressed: picker.backRequested()

  RowLayout {
    Layout.fillWidth: true
    Layout.bottomMargin: Style.spacing.sm
    spacing: Style.spacing.lg

    Text {
      Layout.fillWidth: true
      text: picker.controller.tr("progress_style")
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      color: picker.controller.foreground
      font.family: picker.fontFamily
      font.pixelSize: Style.font.heading
      font.weight: Font.DemiBold
      Accessible.role: Accessible.Heading
      Accessible.name: text
    }

    Ui.Button {
      id: backButton

      text: picker.controller.tr("back")
      foreground: picker.controller.foreground
      accent: picker.controller.accent
      fontFamily: picker.fontFamily
      focusable: true
      Accessible.role: Accessible.Button
      Accessible.name: text
      Accessible.onPressAction: picker.backRequested()
      Keys.onDownPressed: options.itemAt(0)?.forceActiveFocus(Qt.TabFocusReason)
      onClicked: picker.backRequested()
    }
  }

  Repeater {
    id: options

    model: [
      { preset: "standard", label: "style_standard" },
      { preset: "luke", label: "style_luke" },
      { preset: "anakin", label: "style_anakin" },
      { preset: "mace", label: "style_mace" },
      { preset: "red", label: "style_red" }
    ]

    Controls.AbstractButton {
      id: option

      required property int index
      required property var modelData
      readonly property bool selected: picker.currentPreset === modelData.preset

      Layout.fillWidth: true
      implicitHeight: Math.max(Style.space(48), implicitContentHeight + topPadding + bottomPadding)
      horizontalPadding: Style.spacing.xxl
      verticalPadding: Style.spacing.sm
      hoverEnabled: true
      focusPolicy: Qt.StrongFocus
      text: picker.controller.tr(modelData.label)

      Accessible.role: Accessible.RadioButton
      Accessible.name: text
      Accessible.checkable: true
      Accessible.checked: selected
      Accessible.onPressAction: option.clicked()

      Keys.onUpPressed: (options.itemAt(index - 1) ?? backButton).forceActiveFocus(Qt.BacktabFocusReason)
      Keys.onDownPressed: options.itemAt(index + 1)?.forceActiveFocus(Qt.TabFocusReason)
      Keys.onReturnPressed: option.clicked()
      Keys.onEnterPressed: option.clicked()
      onClicked: picker.picked(modelData.preset)

      HoverHandler {
        cursorShape: Qt.PointingHandCursor
      }

      background: Rectangle {
        radius: Style.cornerRadius
        color: option.selected ? Qt.alpha(picker.controller.accent, option.hovered ? 0.18 : 0.11)
          : Qt.alpha(picker.controller.foreground, option.down ? 0.14 : option.hovered ? 0.10 : 0.045)
        border.width: option.visualFocus ? Math.max(1, Style.space(2)) : 1
        border.color: option.visualFocus ? picker.controller.accent
          : option.selected ? Qt.alpha(picker.controller.accent, 0.48) : "transparent"
      }

      contentItem: RowLayout {
        spacing: Style.spacing.xl

        Rectangle {
          implicitWidth: Style.space(14)
          implicitHeight: implicitWidth
          radius: width / 2
          color: "transparent"
          border.color: option.selected ? picker.controller.accent : Qt.alpha(picker.controller.foreground, 0.5)

          Rectangle {
            anchors.centerIn: parent
            width: parent.width / 2
            height: width
            radius: width / 2
            color: picker.controller.accent
            visible: option.selected
          }
        }

        Text {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: option.text
          textFormat: Text.PlainText
          elide: Text.ElideRight
          color: picker.controller.foreground
          font.family: picker.fontFamily
          font.pixelSize: Style.font.body
          font.weight: option.selected ? Font.DemiBold : Font.Normal
          Accessible.ignored: true
        }

        SpotifySeekRail {
          Layout.preferredWidth: option.availableWidth * 0.56
          Layout.preferredHeight: Style.space(36)
          bar: picker.controller.bar
          fillColor: picker.controller.foreground
          preset: option.modelData.preset
          value: 0.63
          preview: true
          enabled: false
          Accessible.ignored: true
        }
      }
    }
  }
}
