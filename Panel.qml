pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui

Ui.Panel {
  id: root

  moduleName: "omarchy.spotify"
  ipcTarget: moduleName
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property string brand: "Spotify"
  readonly property var player: {
    const players = Mpris.players.values
    let webPlayer = null
    for (let i = 0; i < players.length; i++) {
      const candidate = players[i]
      if (/^org\.mpris\.MediaPlayer2\.spotify(?:\.|$)/i.test(candidate.dbusName)
        || /^(spotify|com\.spotify\.Client)$/i.test(candidate.desktopEntry))
        return candidate
      if (!webPlayer && /^https:\/\/open\.spotify\.com\//i.test(String(candidate.metadata["xesam:url"] ?? "")))
        webPlayer = candidate
    }
    return webPlayer
  }
  readonly property bool playing: !!player?.isPlaying

  function openSpotify() {
    close()
    const app = DesktopEntries.byId("spotify") ?? DesktopEntries.byId("com.spotify.Client")
    if (app)
      Quickshell.execDetached(["uwsm-app", "--", "gtk-launch", app.id + ".desktop"])
    else
      Quickshell.execDetached(["omarchy-launch-webapp", "https://open.spotify.com/"])
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  Ui.BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰓇"
    tooltipText: root.brand
    onPressed: mouseButton => { if (mouseButton === Qt.LeftButton) root.toggle() }
  }

  Ui.KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(320))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: Ui.PanelKeyCatcher {
      id: keys
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      property int selection: 1
      readonly property var controls: [previousButton, playButton, nextButton]

      onMoveRequested: function(dx, dy) {
        const step = dx || dy
        for (let offset = 1; offset < controls.length; offset++) {
          const index = (selection + step * offset + controls.length) % controls.length
          if (controls[index].enabled) {
            selection = index
            return
          }
        }
      }
      onActivateRequested: {
        if (!root.player)
          root.openSpotify()
        else if (controls[selection].enabled)
          controls[selection].clicked()
      }
      onCloseRequested: root.close()
      onTabRequested: direction => root.switchPanel(direction)

      Column {
        id: column
        width: parent.width
        spacing: Style.space(10)

        component Label: Text {
          width: parent.width
          textFormat: Text.PlainText
          elide: Text.ElideRight
          color: root.bar.foreground
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.body
        }

        Label {
          text: root.brand
          font.bold: true
          font.pixelSize: Style.font.subtitle
        }

        Label {
          text: root.player ? root.player.trackTitle.slice(0, 512) || strings.t("idle") : strings.t("closed")
        }

        Label {
          text: root.player?.trackArtist.slice(0, 512) ?? ""
          visible: text !== ""
          opacity: 0.75
        }

        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: Style.space(6)
          visible: !!root.player
          LayoutMirroring.enabled: false
          LayoutMirroring.childrenInherit: true

          Ui.Button {
            id: previousButton
            iconText: "󰒮"
            tooltipText: strings.t("previous")
            enabled: !!root.player?.canGoPrevious
            hasCursor: enabled && keys.selection === 0
            onClicked: root.player?.previous()
          }

          Ui.Button {
            id: playButton
            iconText: root.playing ? "󰏤" : "󰐊"
            tooltipText: strings.t(root.playing ? "pause" : "play")
            enabled: root.playing ? !!root.player?.canPause : !!root.player?.canPlay
            hasCursor: enabled && keys.selection === 1
            onClicked: {
              if (root.playing)
                root.player?.pause()
              else
                root.player?.play()
            }
          }

          Ui.Button {
            id: nextButton
            iconText: "󰒭"
            tooltipText: strings.t("next")
            enabled: !!root.player?.canGoNext
            hasCursor: enabled && keys.selection === 2
            onClicked: root.player?.next()
          }
        }

        Ui.Button {
          visible: !root.player
          text: strings.t("open")
          hasCursor: true
          onClicked: root.openSpotify()
        }
      }
    }
  }
}
