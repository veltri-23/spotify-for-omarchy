pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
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

  readonly property color foreground: bar?.foreground ?? Commons.Color.foreground
  readonly property color surface: bar?.background ?? Commons.Color.background
  readonly property color accent: "#1ed760"
  readonly property string title: player?.trackTitle.slice(0, 160) ?? ""
  readonly property string artist: player?.trackArtist.slice(0, 160) ?? ""
  readonly property string album: player?.trackAlbum.slice(0, 160) ?? ""
  readonly property string artUrl: player?.trackArtUrl ?? ""
  readonly property string trackKey: JSON.stringify([player?.metadata["mpris:trackid"] ?? "", title, artist, album])
  readonly property real duration: player?.length ?? 0
  readonly property real position: player?.position ?? 0
  readonly property bool showPosition: duration > 0 && !!player?.positionSupported
  readonly property bool canSeek: showPosition && !!player?.canSeek
  property string tab: "now"
  property string artwork: ""
  property var lyricLines: []
  property bool lyricsTimed: false
  property bool lyricsEnabled: false
  readonly property bool hasLyrics: lyricLines.length > 0
  readonly property bool followTime: lyricsTimed && !!player?.positionSupported
  property string lyricsStatus: ""
  property string catalogStatus: ""
  property string notice: ""
  property bool connected: false
  property bool expanded: false
  property var catalogRows: []
  property var queueCurrent: null
  property var pins: []
  property var detailStack: []
  readonly property var detail: detailStack.length ? detailStack[detailStack.length - 1] : null
  property string libraryKind: "playlist"
  property string searchKind: "track"
  property string searchQuery: ""
  property int nextOffset: 0
  property int catalogPageOffset: 0
  readonly property bool apiBusy: apiProcess.running
  readonly property string apiAction: apiProcess.action
  property bool shuffle: false
  property string repeatMode: "off"
  property bool playerSettingsKnown: false
  readonly property bool episode: String(player?.metadata["xesam:url"] ?? "").includes("/episode/")
    || String(player?.metadata["mpris:trackid"] ?? "").includes("/episode/")

  onOpenedChanged: {
    if (opened) {
      fetchArtwork()
      if (!apiBusy) api("status")
    }
    else {
      tab = "now"
      lyricsEnabled = false
    }
  }
  onArtUrlChanged: {
    artwork = ""
    fetchArtwork()
  }
  onTrackKeyChanged: {
    lyricLines = []
    lyricsTimed = false
    lyricsStatus = ""
    if (opened && tab === "now" && lyricsEnabled && !episode) Qt.callLater(fetchLyrics)
    if (opened && tab === "queue" && expanded && !apiBusy) Qt.callLater(loadView)
  }

  function togglePlayback() {
    if (playing && player.canPause) player.pause()
    else if (!playing && player?.canPlay) player.play()
  }

  function invoke(process, args) {
    if (process.running) return
    process.command = ["python3", Qt.resolvedUrl("spotify.py").toString().replace(/^file:\/\//, ""), ...args]
    process.running = true
  }

  function fetchArtwork() {
    if (opened && !artwork && /^https:\/\/i\.scdn\.co\/image\/[0-9a-f]{40}$/.test(artUrl) && !artProcess.running) {
      artProcess.key = artUrl
      invoke(artProcess, ["artwork", artUrl])
    }
  }

  function seekTo(seconds) {
    if (canSeek && Number.isFinite(seconds))
      player.position = Math.max(0, Math.min(duration, seconds))
  }

  function timeLabel(seconds) {
    const whole = Math.max(0, Math.floor(seconds))
    const mins = Commons.I18n.formatNumber(Math.floor(whole / 60))
    const secs = Commons.I18n.formatNumber(whole % 60)
    const padding = whole % 60 < 10 ? Commons.I18n.formatNumber(0) : ""
    return strings.t("time").arg(mins).arg(padding + secs)
  }

  function changeVolume(amount) {
    if (player?.volumeSupported) player.volume = Math.max(0, Math.min(1, amount))
  }

  function tr(key) { return strings.t(key) }

  function selectTab(name) {
    if (tab === name || apiBusy) return
    tab = name
    detailStack = []
    catalogRows = []
    queueCurrent = null
    nextOffset = 0
    catalogStatus = ""
    notice = ""
    if (name === "now") {
      if (lyricsEnabled && !hasLyrics && !lyricsStatus) fetchLyrics()
      if (expanded) api("player_state")
    } else {
      api("status")
    }
  }

  function loadView(offset = 0) {
    if (!connected || apiBusy) return
    const page = String(offset)
    if (detail) api("browse", detail.kind, detail.id, page)
    else if (tab === "search" && searchQuery) api("search", searchQuery, searchKind, page)
    else if (!expanded) return
    else if (tab === "library") {
      if (libraryKind === "pinned") {
        catalogRows = pins
        catalogStatus = pins.length ? "" : "no_pins"
      } else api("library", libraryKind, page)
    } else if (tab === "queue" || tab === "devices") api(tab)
  }

  function loadMore() { if (nextOffset > 0) loadView(nextOffset) }

  function clearPage() {
    catalogRows = []
    nextOffset = 0
    catalogStatus = ""
    notice = ""
  }

  function runSearch(query) {
    if (apiBusy || !query) return
    searchQuery = query
    clearPage()
    loadView()
  }

  function setFilter(kind, query) {
    if (apiBusy) return
    clearPage()
    if (tab === "library") libraryKind = kind
    else {
      searchKind = kind
      searchQuery = query
    }
    loadView()
  }

  function browseItem(item) {
    if (apiBusy) return
    clearPage()
    detailStack = detailStack.concat(item)
    loadView()
  }

  function goBack() {
    if (apiBusy) return
    clearPage()
    detailStack = detailStack.slice(0, -1)
    loadView()
  }

  function openItem(item) {
    if (item && /^https:\/\/open\.spotify\.com\/(track|album|playlist|artist|show|episode)\/[A-Za-z0-9]{22}$/.test(item.url))
      Quickshell.execDetached(["xdg-open", item.url])
  }

  function playFromCatalog(item, useContext) {
    const context = useContext ? detail : null
    api("play", item.kind, item.id, String(item.resume ?? 0), context?.kind ?? "", context?.id ?? "")
  }

  function isPinned(id) { return pins.some(item => item.id === id) }

  function setPlayerSetting(kind, value) {
    api("player_setting", kind, value)
  }

  function api(action, ...args) {
    if (apiProcess.running) return
    apiProcess.action = action
    apiProcess.args = args
    apiProcess.view = tab
    catalogStatus = ""
    notice = ""
    if (action === "search" || action === "library" || action === "browse")
      catalogPageOffset = Number(args[args.length - 1])
    invoke(apiProcess, [action, ...args])
  }

  function fetchLyrics() {
    if (!title || !artist || episode || lyricsProcess.running) return
    lyricsEnabled = true
    lyricsStatus = ""
    lyricsProcess.key = trackKey
    invoke(lyricsProcess, ["lyrics", title, player?.metadata["xesam:artist"]?.[0] || artist, album, String(Math.round(player?.length ?? 0))])
  }

  component Request: Process {
    property string key: ""
    signal completed(var result)
    stdout: StdioCollector { id: collector }
    onExited: function(code) {
      let result = { error: "request_failed" }
      if (code === 0) {
        try { result = JSON.parse(collector.text) } catch (error) {}
      }
      completed(result)
    }
  }

  Request {
    id: artProcess
    onCompleted: result => {
      if (key === root.artUrl) root.artwork = result.image ?? ""
      else Qt.callLater(root.fetchArtwork)
    }
  }

  Request {
    id: lyricsProcess
    onCompleted: result => {
      if (key !== root.trackKey) {
        if (root.opened && root.tab === "now" && root.lyricsEnabled) Qt.callLater(root.fetchLyrics)
        return
      }
      root.lyricLines = result.lines ?? []
      root.lyricsTimed = result.timed ?? false
      root.lyricsStatus = result.error ?? ""
    }
  }

  Request {
    id: apiProcess
    property string action: ""
    property string view: ""
    property var args: []

    onCompleted: result => {
      if (result.error) {
        if (result.error === "connect") {
          root.connected = false
          root.expanded = false
        } else if (view === root.tab || action === "connect" || action === "reconnect") {
          root.catalogStatus = result.error
        }
        return
      }
      switch (action) {
      case "status":
      case "connect":
      case "reconnect":
        root.connected = result.connected
        root.expanded = result.expanded
        root.pins = result.pins ?? []
        if (root.opened) {
          if (root.tab === "now") {
            if (root.expanded) Qt.callLater(() => root.api("player_state"))
          } else Qt.callLater(root.loadView)
        }
        break
      case "disconnect":
        root.connected = false
        root.expanded = false
        root.playerSettingsKnown = false
        root.clearPage()
        break
      case "player_state":
        root.playerSettingsKnown = result.shuffle !== undefined
        root.shuffle = result.shuffle ?? false
        root.repeatMode = result.repeat ?? "off"
        break
      case "player_setting":
        if (args[0] === "shuffle") root.shuffle = args[1] === "true"
        else root.repeatMode = args[1]
        break
      case "play":
        Qt.callLater(() => root.selectTab("now"))
        break
      case "enqueue":
        if (view === root.tab) root.notice = "queued"
        break
      case "pin":
        root.pins = result.pins
        if (root.tab === "library" && root.libraryKind === "pinned" && !root.detail) {
          root.catalogRows = root.pins
          root.catalogStatus = root.pins.length ? "" : "no_pins"
        }
        break
      case "transfer":
        if (root.opened && root.tab === "devices") Qt.callLater(root.loadView)
        break
      case "queue":
      case "devices":
      case "search":
      case "browse":
      case "library":
        if (view !== root.tab) break
        const append = action !== "queue" && action !== "devices" && root.catalogPageOffset > 0
        root.catalogRows = append ? root.catalogRows.concat(result.rows) : result.rows
        root.nextOffset = result.next ?? 0
        if (action === "queue") root.queueCurrent = result.current
        if (action === "library" && result.pins?.length) root.pins = result.pins
        if (!root.catalogRows.length)
          root.catalogStatus = action === "queue" ? "queue_empty" : action === "devices" ? "no_devices" : "no_results"
        break
      }
    }
  }

  component Copy: Text {
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: root.foreground
    font.family: root.bar?.fontFamily ?? Style.font.family
    font.pixelSize: Style.font.body
  }

  component Action: Ui.Button {
    focusable: true
  }

  // Quickshell interpolates MPRIS time locally. Read it only while visible.
  Timer {
    interval: root.followTime && root.hasLyrics ? 80 : 250
    repeat: true
    running: root.opened && root.tab === "now" && root.playing && (root.showPosition || root.followTime)
    onTriggered: root.player?.positionChanged()
  }

  Ui.KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(460))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: Item {
      id: content
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      focus: true
      Keys.onEscapePressed: root.close()
      Keys.onReturnPressed: {
        if (root.tab === "now") root.togglePlayback()
      }
      Keys.onPressed: event => {
        if (event.modifiers !== Qt.AltModifier) return
        switch (event.key) {
        case Qt.Key_Up: root.changeVolume((root.player?.volume ?? 0) + 0.05); break
        case Qt.Key_Down: root.changeVolume((root.player?.volume ?? 0) - 0.05); break
        default: return
        }
        content.forceActiveFocus()
        event.accepted = true
      }
      Keys.onSpacePressed: if (root.tab === "now") root.togglePlayback()

      ColumnLayout {
        id: column
        width: parent.width
        spacing: Style.space(14)

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(8)

          Copy {
            text: "󰓇"
            color: root.accent
            font.pixelSize: Style.font.iconLarge
          }
          Copy {
            text: root.brand
            font.bold: true
            Layout.fillWidth: true
          }
          Action {
            text: strings.t("now")
            accent: root.accent
            selected: root.tab === "now"
            enabled: !root.apiBusy
            onClicked: root.selectTab("now")
          }
          Action {
            text: strings.t("search")
            accent: root.accent
            selected: root.tab === "search"
            enabled: !root.apiBusy
            onClicked: root.selectTab("search")
          }
          Action {
            text: strings.t("library")
            accent: root.accent
            selected: root.tab === "library"
            enabled: !root.apiBusy
            onClicked: root.selectTab("library")
          }
        }

        ColumnLayout {
          visible: root.tab === "now"
          Layout.fillWidth: true
          spacing: Style.space(14)

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(16)

            Rectangle {
              Layout.preferredWidth: Style.space(102)
              Layout.preferredHeight: width
              color: Qt.alpha(root.foreground, 0.09)

              Copy {
                anchors.centerIn: parent
                visible: cover.status !== Image.Ready
                text: "󰝚"
                color: Qt.alpha(root.foreground, 0.5)
                font.pixelSize: Style.font.displayLarge
              }
              Image {
                id: cover
                anchors.fill: parent
                source: root.artwork
                sourceSize.width: Style.space(204)
                sourceSize.height: Style.space(204)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(5)

              Copy {
                Layout.fillWidth: true
                text: strings.t(root.playing ? "playing" : "now")
                color: root.accent
                font.pixelSize: Style.font.caption
                font.bold: true
              }
              Copy {
                Layout.fillWidth: true
                text: root.player ? root.title || strings.t("idle") : strings.t("closed")
                wrapMode: Text.Wrap
                maximumLineCount: 2
                font.pixelSize: Style.font.title
                font.bold: true
              }
              Copy {
                Layout.fillWidth: true
                visible: text !== ""
                text: root.artist
              }
              Copy {
                Layout.fillWidth: true
                visible: text !== ""
                text: root.album
                opacity: 0.68
                font.pixelSize: Style.font.caption
              }
            }
          }

          RowLayout {
            visible: root.showPosition
            Layout.fillWidth: true
            spacing: Style.space(8)
            LayoutMirroring.enabled: false
            LayoutMirroring.childrenInherit: true

            Copy {
              text: root.timeLabel(seekSlider.liveValue)
              font.pixelSize: Style.font.caption
            }
            Ui.PanelSlider {
              id: seekSlider
              property string dragTrack: ""

              Layout.fillWidth: true
              bar: root.bar
              fillColor: root.accent
              value: root.position
              maximum: root.duration
              step: 5
              enabled: root.canSeek
              activeFocusOnTab: enabled
              Accessible.name: strings.t("seek")
              Accessible.role: Accessible.Slider
              Keys.onLeftPressed: root.seekTo(root.position - step)
              Keys.onRightPressed: root.seekTo(root.position + step)
              onDraggingChanged: if (dragging) dragTrack = root.trackKey
              onReleased: seconds => {
                if (dragTrack === "" || dragTrack === root.trackKey) root.seekTo(seconds)
                dragTrack = ""
              }
            }
            Copy {
              text: strings.t("remaining").arg(root.timeLabel(root.duration - seekSlider.liveValue))
              font.pixelSize: Style.font.caption
            }
          }

          RowLayout {
            visible: !!root.player
            Layout.alignment: Qt.AlignHCenter
            spacing: Style.space(8)
            LayoutMirroring.enabled: false
            LayoutMirroring.childrenInherit: true

            Action {
              visible: root.episode && root.canSeek
              text: strings.t("rewind_15")
              onClicked: root.seekTo(root.position - 15)
            }
            Action {
              iconText: "󰒮"
              tooltipText: strings.t("previous")
              enabled: !!root.player?.canGoPrevious
              onClicked: root.player?.previous()
            }
            Action {
              iconText: root.playing ? "󰏤" : "󰐊"
              text: strings.t(root.playing ? "pause" : "play")
              accent: root.accent
              selected: true
              enabled: root.playing ? !!root.player?.canPause : !!root.player?.canPlay
              onClicked: root.togglePlayback()
            }
            Action {
              iconText: "󰒭"
              tooltipText: strings.t("next")
              enabled: !!root.player?.canGoNext
              onClicked: root.player?.next()
            }
            Action {
              visible: root.episode && root.canSeek
              text: strings.t("forward_15")
              onClicked: root.seekTo(root.position + 15)
            }
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(5)
            Action {
              text: strings.t("up_next")
              enabled: !root.apiBusy
              onClicked: root.selectTab("queue")
            }
            Action {
              text: strings.t("play_on")
              enabled: !root.apiBusy
              onClicked: root.selectTab("devices")
            }
            Item { Layout.fillWidth: true }
            Action {
              visible: root.playerSettingsKnown && !root.episode
              iconText: "󰒝"
              Accessible.name: strings.t("shuffle")
              selected: root.shuffle
              enabled: !root.apiBusy
              onClicked: root.setPlayerSetting("shuffle", root.shuffle ? "false" : "true")
            }
            Action {
              visible: root.playerSettingsKnown && !root.episode
              iconText: root.repeatMode === "track" ? "󰑘" : "󰑖"
              Accessible.name: strings.t("repeat_" + root.repeatMode)
              selected: root.repeatMode !== "off"
              enabled: !root.apiBusy
              onClicked: root.setPlayerSetting("repeat", root.repeatMode === "off" ? "context"
                : root.repeatMode === "context" ? "track" : "off")
            }
          }

          ColumnLayout {
            visible: !!root.title && !!root.artist && !root.episode
            Layout.fillWidth: true
            spacing: Style.space(8)

            RowLayout {
              Layout.fillWidth: true
              Copy {
                Layout.fillWidth: true
                text: strings.t("lyrics")
                font.bold: true
              }
              Action {
                visible: !root.hasLyrics
                text: strings.t("load_lyrics")
                enabled: !lyricsProcess.running
                onClicked: root.fetchLyrics()
              }
            }
            Copy {
              Layout.fillWidth: true
              visible: !root.hasLyrics
              wrapMode: Text.Wrap
              opacity: 0.72
              font.pixelSize: Style.font.caption
              text: lyricsProcess.running ? strings.t("loading")
                : root.lyricsStatus ? strings.t(root.lyricsStatus) : strings.t("lyrics_source")
            }
            LyricsView {
              id: lyricView
              visible: root.hasLyrics
              Layout.fillWidth: true
              Layout.preferredHeight: Math.max(Style.space(76),
                Math.min(Style.space(226), panel.availableCardHeight - Style.space(root.showPosition ? 462 : 420)))
              model: root.lyricLines
              timed: root.followTime
              elapsed: root.position * 1000
              seekable: root.canSeek
              onLineSelected: start => root.seekTo(start / 1000)
              ink: root.foreground
              highlightInk: root.accent
              family: root.bar?.fontFamily ?? Style.font.family
            }

            RowLayout {
              visible: root.hasLyrics
              Layout.fillWidth: true
              Copy {
                Layout.fillWidth: true
                font.pixelSize: Style.font.caption
                opacity: 0.7
                text: strings.t(!root.followTime ? "lyrics_plain" : lyricView.estimated ? "lyrics_estimated"
                  : lyricView.wordTimed ? "lyrics_word_sync" : "lyrics_synced")
              }
              Action {
                visible: root.followTime && !lyricView.following
                text: strings.t("follow_lyrics")
                onClicked: lyricView.following = true
              }
            }
          }

          Ui.PanelSeparator { Layout.fillWidth: true; visible: !!root.player?.volumeSupported }

          RowLayout {
            visible: !!root.player?.volumeSupported
            Layout.fillWidth: true
            spacing: Style.space(8)
            Copy { text: strings.t("volume"); font.pixelSize: Style.font.bodySmall }
            Ui.PanelSlider {
              id: volume
              Layout.fillWidth: true
              bar: root.bar
              fillColor: root.accent
              value: Math.min(1, root.player?.volume ?? 0)
              activeFocusOnTab: true
              Accessible.name: strings.t("volume")
              Accessible.role: Accessible.Slider
              Keys.onLeftPressed: root.changeVolume(value - step)
              Keys.onRightPressed: root.changeVolume(value + step)
              onMoved: amount => root.changeVolume(amount)
            }
            Copy {
              Layout.minimumWidth: Style.space(38)
              horizontalAlignment: Text.AlignRight
              text: strings.t("percent").arg(Commons.I18n.formatNumber(Math.round(volume.liveValue * 100)))
              font.pixelSize: Style.font.bodySmall
            }
          }

          Action {
            visible: !root.player
            Layout.alignment: Qt.AlignHCenter
            text: strings.t("open")
            onClicked: root.openSpotify()
          }
        }

        CatalogView {
          visible: root.tab !== "now"
          Layout.fillWidth: true
          controller: root
          heightBudget: panel.availableCardHeight
        }
      }
    }
  }

  readonly property string redirect: "http://127.0.0.1:48153/callback"
}
