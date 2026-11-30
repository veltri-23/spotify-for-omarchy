pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui as Ui

// A small now-playing card shown while the pointer rests on the bar icon.
// It is a hover popup: moving into it keeps it open, so its buttons work.
Ui.PopupCard {
  id: mini

  required property var controller
  readonly property var ui: controller
  readonly property string family: ui.bar?.fontFamily ?? Style.font.family

  triggerMode: "hover"
  contentWidth: fittedContentWidth(Style.space(312))
  contentHeight: fittedContentHeight(layout.implicitHeight)

  ColumnLayout {
    id: layout
    anchors.fill: parent
    spacing: Style.space(10)

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(12)

      Rectangle {
        Layout.preferredWidth: Style.space(64)
        Layout.preferredHeight: Style.space(64)
        radius: Style.space(6)
        color: Qt.alpha(mini.ui.foreground, 0.08)
        clip: true

        Text {
          anchors.centerIn: parent
          visible: art.status !== Image.Ready
          text: "󰝚"
          color: Qt.alpha(mini.ui.foreground, 0.5)
          font.family: Style.font.family
          font.pixelSize: Style.font.iconLarge
        }
        Image {
          id: art
          anchors.fill: parent
          source: mini.ui.coverPath(mini.ui.artUrl)
          sourceSize.width: Style.space(128)
          sourceSize.height: Style.space(128)
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.space(3)

        Text {
          Layout.fillWidth: true
          text: mini.ui.usingConnect && mini.ui.remoteDevice?.title
            ? mini.ui.tr(mini.ui.playing ? "playing_on_device" : "on_device").arg(mini.ui.remoteDevice.title)
            : mini.ui.tr(mini.ui.playing ? "playing" : "paused")
          textFormat: Text.PlainText
          elide: Text.ElideRight
          color: mini.ui.playing ? mini.ui.accent : Qt.alpha(mini.ui.foreground, 0.7)
          font.family: mini.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }
        Text {
          Layout.fillWidth: true
          text: mini.ui.title || mini.ui.tr("idle")
          textFormat: Text.PlainText
          elide: Text.ElideRight
          color: mini.ui.foreground
          font.family: mini.family
          font.pixelSize: Style.font.title
          font.bold: true
        }
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(5)
          visible: mini.ui.artist !== ""

          ExplicitBadge {
            visible: mini.ui.currentExplicit
            ink: mini.ui.foreground
            paper: mini.ui.cardColor
            label: mini.ui.tr("explicit")
            size: Style.space(14)
          }
          Text {
            Layout.fillWidth: true
            text: mini.ui.artist
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Qt.alpha(mini.ui.foreground, 0.75)
            font.family: mini.family
            font.pixelSize: Style.font.body
          }
        }
      }
    }

    // A hairline of the song's progress; seeking stays in the panel.
    Rectangle {
      Layout.fillWidth: true
      visible: mini.ui.showPosition
      implicitHeight: Style.space(3)
      radius: height / 2
      color: Qt.alpha(mini.ui.foreground, 0.14)
      Accessible.role: Accessible.ProgressBar
      Accessible.name: mini.ui.tr("position_of").arg(mini.ui.timeLabel(mini.ui.position)).arg(mini.ui.timeLabel(mini.ui.duration))

      Rectangle {
        height: parent.height
        radius: parent.radius
        width: parent.width * Math.max(0, Math.min(1, mini.ui.duration > 0 ? mini.ui.position / mini.ui.duration : 0))
        color: mini.ui.accent
      }
    }

    RowLayout {
      Layout.alignment: Qt.AlignHCenter
      spacing: Style.space(10)
      LayoutMirroring.enabled: false
      LayoutMirroring.childrenInherit: true

      SpotifyControl {
        ink: mini.ui.foreground
        highlightColor: mini.ui.accent
        onHighlight: mini.ui.onAccent
        iconText: "󰒮"
        tooltipText: mini.ui.tr("previous")
        enabled: mini.ui.canPrevious && (!mini.ui.usingConnect || !mini.ui.apiBusy)
        onClicked: mini.ui.skip("previous")
      }
      SpotifyControl {
        ink: mini.ui.foreground
        highlightColor: mini.ui.accent
        onHighlight: mini.ui.onAccent
        tone: "primary"
        Layout.preferredWidth: Style.space(38)
        Layout.preferredHeight: Style.space(38)
        iconSize: Style.space(18)
        iconText: mini.ui.playing ? "󰏤" : "󰐊"
        tooltipText: mini.ui.tr(mini.ui.playing ? "pause" : "play")
        enabled: mini.ui.canToggle && (!mini.ui.usingConnect || !mini.ui.apiBusy)
        onClicked: mini.ui.togglePlayback()
      }
      SpotifyControl {
        ink: mini.ui.foreground
        highlightColor: mini.ui.accent
        onHighlight: mini.ui.onAccent
        iconText: "󰒭"
        tooltipText: mini.ui.tr("next")
        enabled: mini.ui.canNext && (!mini.ui.usingConnect || !mini.ui.apiBusy)
        onClicked: mini.ui.skip("next")
      }
    }
  }
}
