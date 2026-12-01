pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland
import qs.Commons
import qs.Ui as Ui

// A small now-playing card shown while the pointer rests on the bar icon.
// It is a hover popup: moving into it keeps it open, so its buttons work,
// until the pointer has been away for a moment or a click lands elsewhere.
Ui.PopupCard {
  id: mini

  required property var controller
  readonly property var ui: controller
  readonly property string family: ui.bar?.fontFamily ?? Style.font.family

  triggerMode: "hover"

  // How long the card stays after the pointer leaves it, so a slip past the
  // edge on the way to a button doesn't close it.
  property int leaveGrace: 2000

  // Leaving the popup onto an app window sends it no leave event, so its own
  // hover can stay set after the pointer has gone. Watch motion instead: the
  // pointer last seen at a side or bottom edge, or heading out past one, and
  // then still has left. A still pointer anywhere else is still in the card;
  // a click outside closes it.
  readonly property bool pointerPresent: motion.hovered && !pointerGone
  // What the bar icon reads: in the card, or left it less than leaveGrace ago.
  readonly property bool pointerInside: pointerPresent || lingering.running
  property bool pointerGone: false
  property bool entered: false
  property double lastMotion: 0
  property bool lastNearEdge: false
  property point lastPoint: Qt.point(-1, -1)

  onOpenChanged: {
    pointerGone = false
    entered = false
    lastPoint = Qt.point(-1, -1)
    lingering.stop()
  }
  onPointerPresentChanged: {
    if (pointerPresent) {
      entered = true
      lingering.stop()
    } else if (open && entered) {
      lingering.restart()
    }
  }

  contentWidth: fittedContentWidth(Style.space(312))
  contentHeight: fittedContentHeight(layout.implicitHeight)

  // Covers the whole card, padding included, to follow the pointer in it.
  // It sits above the content: the buttons take the pointer from anything
  // under them, and its handler passes the pointer on to them.
  Item {
    anchors.fill: parent
    anchors.margins: -mini.padding
    z: 1

    Timer {
      id: lingering
      interval: mini.leaveGrace
    }

    Timer {
      interval: 250
      repeat: true
      running: mini.open && motion.hovered && !mini.pointerGone
      onTriggered: if (mini.lastNearEdge && Date.now() - mini.lastMotion > 250) mini.pointerGone = true
    }

    HoverHandler {
      id: motion
      onPointChanged: {
        const edge = Style.space(14)
        const at = point.position
        const last = mini.lastPoint
        // Where the next motion would land at this speed: a quick flick out
        // can jump the edge strip between two motions.
        const next = last.x < 0 ? at : Qt.point(2 * at.x - last.x, 2 * at.y - last.y)
        const w = parent.width
        const h = parent.height
        mini.lastMotion = Date.now()
        mini.lastPoint = Qt.point(at.x, at.y)
        mini.pointerGone = false
        mini.lastNearEdge = at.x < edge || at.x > w - edge || at.y > h - edge
          || next.x < 0 || next.x > w || next.y > h
      }
    }

    // A click outside the card and the bar closes it. Taken only once the
    // pointer has been in the card, so passing over the bar icon never takes
    // keyboard focus from the app in use.
    HyprlandFocusGrab {
      objectName: "outsideClick"
      active: mini.open && mini.entered
      windows: mini.anchorWindow ? [mini, mini.anchorWindow] : [mini]
      onCleared: mini.ui.miniOpen = false
    }
  }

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
