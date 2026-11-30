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
  readonly property bool playing: usingConnect ? !!connectState?.playing : !!player?.isPlaying

  function openSpotify(url = "") {
    close()
    const app = DesktopEntries.byId("spotify") ?? DesktopEntries.byId("com.spotify.Client")
    if (app) {
      const command = ["uwsm-app", "--", "gtk-launch", app.id + ".desktop"]
      // Pass the catalog URL to Spotify itself. Its Linux client can
      // ignore colon-form URIs when launched through the desktop entry.
      Quickshell.execDetached(url ? command.concat(url) : command)
    } else {
      Quickshell.execDetached(["omarchy-launch-webapp", url || "https://open.spotify.com/"])
    }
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
  property var connectState: null
  property double connectClock: 0
  property double connectFetched: 0
  readonly property var remoteDevice: connectState?.device ?? null
  readonly property bool usingConnect: !!remoteDevice && (!remoteDevice.local || !player)
  readonly property bool remoteWritable: !!remoteDevice?.id && !remoteDevice.restricted
  readonly property var remoteItem: connectState?.current ?? null
  readonly property bool hasPlayer: usingConnect ? !!remoteItem : !!player
  readonly property string title: usingConnect ? remoteItem?.title ?? "" : player?.trackTitle.slice(0, 160) ?? ""
  readonly property string artist: usingConnect ? remoteItem?.subtitle ?? "" : player?.trackArtist.slice(0, 160) ?? ""
  readonly property string album: usingConnect ? connectState?.album ?? "" : player?.trackAlbum.slice(0, 160) ?? ""
  readonly property string artUrl: usingConnect ? remoteItem?.image ?? "" : player?.trackArtUrl ?? ""
  readonly property var currentTrack: {
    if (usingConnect) return remoteItem?.kind === "track" ? remoteItem : null
    const meta = player?.metadata
    const source = String(meta?.["xesam:url"] ?? meta?.["mpris:trackid"] ?? "")
    const id = /(?:^|\/)track[/:]([A-Za-z0-9]{22})$/.exec(source)?.[1]
      ?? /^spotify:track:([A-Za-z0-9]{22})$/.exec(source)?.[1]
    return id ? { id: id, kind: "track", title: title } : null
  }
  readonly property string trackKey: JSON.stringify([usingConnect ? remoteDevice?.id : "", usingConnect ? remoteItem?.id : player?.metadata["mpris:trackid"],
    title, artist, album])
  readonly property real duration: usingConnect ? (connectState?.duration ?? 0) / 1000 : player?.length ?? 0
  readonly property real position: usingConnect
    ? Math.min(duration, ((connectState?.position ?? 0) + (playing ? Math.max(0, connectClock - connectFetched) : 0)) / 1000)
    : player?.position ?? 0
  readonly property bool showPosition: duration > 0 && (usingConnect || !!player?.positionSupported)
  readonly property bool canSeek: showPosition && (usingConnect
    ? remoteWritable && !connectState.disallows?.seeking : !!player?.canSeek)
  readonly property bool canToggle: usingConnect ? hasPlayer && remoteWritable
    && !(playing ? connectState.disallows?.pausing : connectState.disallows?.resuming)
    : (playing ? !!player?.canPause : !!player?.canPlay)
  readonly property bool canPrevious: usingConnect ? hasPlayer && remoteWritable
    && !connectState.disallows?.skipping_prev : !!player?.canGoPrevious
  readonly property bool canNext: usingConnect ? hasPlayer && remoteWritable
    && !connectState.disallows?.skipping_next : !!player?.canGoNext
  readonly property bool volumeSupported: usingConnect ? !!remoteDevice?.hasVolume && remoteWritable
    : !!player?.volumeSupported
  readonly property real volumeValue: usingConnect ? (remoteDevice?.volume ?? 0) / 100 : player?.volume ?? 0
  property string tab: "now"
  property string artwork: ""
  property var lyricLines: []
  property bool lyricsTimed: false
  property bool lyricsEnabled: false
  readonly property bool hasLyrics: lyricLines.length > 0
  readonly property bool followTime: lyricsTimed && !usingConnect && !!player?.positionSupported
  property string lyricsStatus: ""
  property string catalogStatus: ""
  property string notice: ""
  property bool connected: false
  property bool expanded: false
  property bool saveAccess: false
  property bool playlistAccess: false
  property bool historyAccess: false
  property bool savedKnown: false
  property bool savedTrack: false
  property var pendingPlaylistItem: null
  property string pickerReturn: "now"
  property var pendingRemove: null
  property bool playlistEdit: false
  property string playlistSnapshot: ""
  property int playlistTotal: 0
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
  readonly property bool episode: usingConnect ? remoteItem?.kind === "episode" : String(player?.metadata["xesam:url"] ?? "").includes("/episode/")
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
    savedKnown = false
    savedTrack = false
    Qt.callLater(currentSaved)
    lyricLines = []
    lyricsTimed = false
    lyricsStatus = ""
    if (opened && tab === "now" && lyricsEnabled && !episode) Qt.callLater(fetchLyrics)
    if (opened && tab === "queue" && expanded && !apiBusy) Qt.callLater(loadView)
  }

  function togglePlayback() {
    if (!canToggle) return
    if (usingConnect) remoteCommand(playing ? "pause" : "play")
    else if (playing && player.canPause) player.pause()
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
    if (!canSeek || !Number.isFinite(seconds)) return
    const target = Math.max(0, Math.min(duration, seconds))
    if (usingConnect) remoteCommand("seek", String(Math.min(Math.round(target * 1000), Math.floor(duration * 1000) - 1)))
    else player.position = target
  }

  function timeLabel(seconds) {
    const whole = Math.max(0, Math.floor(seconds))
    const mins = Commons.I18n.formatNumber(Math.floor(whole / 60))
    const secs = Commons.I18n.formatNumber(whole % 60)
    const padding = whole % 60 < 10 ? Commons.I18n.formatNumber(0) : ""
    return strings.t("time").arg(mins).arg(padding + secs)
  }

  function changeVolume(amount) {
    if (!volumeSupported) return
    const value = Math.max(0, Math.min(1, amount))
    if (usingConnect) remoteCommand("volume", String(Math.round(value * 100)))
    else player.volume = value
  }

  function currentSaved() {
    const id = currentTrack?.id
    if (opened && connected && id && !savedProcess.running) {
      savedProcess.key = id
      invoke(savedProcess, ["saved", id])
    }
  }

  function toggleSaved() {
    if (!saveAccess) {
      manageAccess("save")
      return
    }
    if (currentTrack && savedKnown)
      api("save_track", currentTrack.id, savedTrack ? "false" : "true")
  }

  function manageAccess(action) {
    selectTab(action === "history" || action === "playlist" ? "library" : "search")
  }

  function choosePlaylist(item) {
    if (!item || apiBusy) return
    if (!playlistAccess) {
      manageAccess("playlist")
      return
    }
    pickerReturn = tab
    selectTab("picker")
    pendingPlaylistItem = item
    if (!apiBusy) loadView()
  }

  function editPlaylist() {
    if (!playlistAccess || apiBusy || detail?.kind !== "playlist") return
    playlistEdit = !playlistEdit
    pendingRemove = null
    clearPage()
    loadView()
  }

  function removePlaylistTrack(item) {
    if (apiBusy || !playlistSnapshot || !detail) return
    api("playlist_remove", detail.id, item.kind, item.id, playlistSnapshot)
    pendingRemove = null
  }

  function movePlaylistTrack(item, direction) {
    if (apiBusy || !playlistSnapshot || !detail) return
    api("playlist_move", detail.id, String(item.playlistIndex), direction, playlistSnapshot)
  }

  function refreshConnect() {
    if (opened && expanded && !connectProcess.running && !apiBusy)
      invoke(connectProcess, ["player_state"])
  }

  function applyConnect(result) {
    if (result.error) return
    connectState = result.device ? result : null
    connectClock = Date.now()
    connectFetched = connectClock
    playerSettingsKnown = result.shuffle !== undefined
    shuffle = result.shuffle ?? false
    repeatMode = result.repeat ?? "off"
  }

  function remoteCommand(action, value = "") {
    if (!remoteWritable) return
    api("remote_action", action, remoteDevice.id, value)
  }

  function skip(direction) {
    if (usingConnect) remoteCommand(direction)
    else if (direction === "next") player?.next()
    else player?.previous()
  }

  function tr(key) { return strings.t(key) }

  function selectTab(name) {
    if (tab === name || apiBusy) return
    tab = name
    detailStack = []
    playlistEdit = false
    playlistSnapshot = ""
    pendingRemove = null
    if (name !== "picker") pendingPlaylistItem = null
    catalogRows = []
    queueCurrent = null
    nextOffset = 0
    catalogStatus = ""
    notice = ""
    if (name === "now") {
      if (lyricsEnabled && !hasLyrics && !lyricsStatus) fetchLyrics()
      if (expanded) refreshConnect()
    } else {
      api("status")
    }
  }

  function loadView(offset = 0) {
    if (!connected || apiBusy) return
    const page = String(offset)
    if (detail) api("browse", detail.kind, detail.id, page, playlistEdit ? "edit" : "")
    else if (tab === "picker" && playlistAccess) api("playlist_picker", page)
    else if (tab === "search" && searchQuery) api("search", searchQuery, searchKind, page)
    else if (!expanded) return
    else if (tab === "library") {
      if (libraryKind === "history") {
        if (historyAccess) api("history")
      } else if (libraryKind === "pinned") {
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
    playlistEdit = false
    detailStack = detailStack.slice(0, -1)
    loadView()
  }

  function openItem(item) {
    const url = item?.url ?? ""
    if (/^https:\/\/open\.spotify\.com\/(track|album|playlist|artist|show|episode)\/[A-Za-z0-9]{22}$/.test(url))
      openSpotify(url)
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
    if (action === "search" || action === "library" || action === "browse" || action === "playlist_picker")
      catalogPageOffset = Number(args[args.length - 1])
    invoke(apiProcess, [action, ...args])
  }

  function fetchLyrics() {
    if (!title || !artist || usingConnect || episode || lyricsProcess.running) return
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
    id: savedProcess
    onCompleted: result => {
      if (key !== root.currentTrack?.id) {
        Qt.callLater(root.currentSaved)
        return
      }
      if (!result.error) {
        root.savedKnown = true
        root.savedTrack = result.saved
      }
    }
  }

  Request {
    id: connectProcess
    onCompleted: result => {
      if (root.connected && root.expanded && !root.apiBusy) root.applyConnect(result)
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
        root.saveAccess = result.saveAccess ?? false
        root.playlistAccess = result.playlistAccess ?? false
        root.historyAccess = result.historyAccess ?? false
        Qt.callLater(root.currentSaved)
        if (root.opened) {
          if (root.tab === "now") {
            if (root.expanded) Qt.callLater(root.refreshConnect)
          } else Qt.callLater(root.loadView)
        }
        break
      case "disconnect":
        root.connected = false
        root.expanded = false
        root.playerSettingsKnown = false
        root.connectState = null
        root.saveAccess = false
        root.playlistAccess = false
        root.historyAccess = false
        root.savedKnown = false
        root.clearPage()
        break
      case "remote_action":
        if (args[0] === "volume" && root.connectState?.device)
          root.connectState = Object.assign({}, root.connectState, {
            device: Object.assign({}, root.connectState.device, { volume: Number(args[2]) })
          })
        Qt.callLater(root.refreshConnect)
        break
      case "save_track":
        if (result.id === root.currentTrack?.id) {
          root.savedKnown = true
          root.savedTrack = result.saved
        }
        break
      case "create_playlist":
        if (root.tab === "picker" && root.pendingPlaylistItem && result.playlist) {
          const item = root.pendingPlaylistItem
          Qt.callLater(() => root.api("playlist_add", result.playlist.id, item.kind, item.id))
        } else if (root.tab === "library") {
          if (result.playlist) {
            root.detailStack = [result.playlist]
            root.playlistEdit = true
          }
          root.clearPage()
          Qt.callLater(root.loadView)
        }
        break
      case "rename_playlist":
        if (root.detail) root.detailStack = root.detailStack.slice(0, -1).concat(Object.assign({}, root.detail, { title: result.title }))
        root.notice = "playlist_renamed"
        break
      case "playlist_add":
        root.notice = "playlist_added"
        break
      case "playlist_remove":
      case "playlist_move":
        root.clearPage()
        Qt.callLater(root.loadView)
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
        if (root.opened) {
          if (root.tab === "devices") Qt.callLater(root.loadView)
          else Qt.callLater(root.refreshConnect)
        }
        break
      case "queue":
      case "history":
      case "playlist_picker":
      case "devices":
      case "search":
      case "browse":
      case "library":
        if (view !== root.tab) break
        const append = ["browse", "library", "search", "playlist_picker"].includes(action) && root.catalogPageOffset > 0
        if (append && action === "browse" && root.playlistEdit && result.snapshot !== root.playlistSnapshot) {
          root.clearPage()
          Qt.callLater(root.loadView)
          break
        }
        root.catalogRows = append ? root.catalogRows.concat(result.rows) : result.rows
        root.nextOffset = result.next ?? 0
        if (action === "browse" && root.playlistEdit) {
          root.playlistSnapshot = result.snapshot ?? ""
          root.playlistTotal = result.total ?? 0
        }
        if (action === "queue") root.queueCurrent = result.current
        if (action === "library" && result.pins?.length) root.pins = result.pins
        if (!root.catalogRows.length)
          root.catalogStatus = action === "queue" ? "queue_empty" : action === "devices" ? "no_devices"
            : action === "playlist_picker" ? "no_editable_playlists" : "no_results"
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
    onTriggered: {
      if (root.usingConnect) root.connectClock = Date.now()
      else root.player?.positionChanged()
    }
  }

  Timer {
    interval: 7000
    repeat: true
    running: root.opened && root.tab === "now" && root.expanded
    onTriggered: root.refreshConnect()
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
                text: root.usingConnect && root.remoteDevice?.title
                  ? strings.t(root.playing ? "playing_on_device" : "on_device").arg(root.remoteDevice.title)
                  : strings.t(root.playing ? "playing" : "now")
                color: root.accent
                font.pixelSize: Style.font.caption
                font.bold: true
              }
              Copy {
                Layout.fillWidth: true
                text: root.hasPlayer ? root.title || strings.t("idle") : strings.t("closed")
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
            visible: root.hasPlayer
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
              enabled: root.canPrevious && (!root.usingConnect || !root.apiBusy)
              onClicked: root.skip("previous")
            }
            Action {
              iconText: root.playing ? "󰏤" : "󰐊"
              text: strings.t(root.playing ? "pause" : "play")
              accent: root.accent
              selected: true
              enabled: root.canToggle && (!root.usingConnect || !root.apiBusy)
              onClicked: root.togglePlayback()
            }
            Action {
              iconText: "󰒭"
              tooltipText: strings.t("next")
              enabled: root.canNext && (!root.usingConnect || !root.apiBusy)
              onClicked: root.skip("next")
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
              visible: !!root.currentTrack && root.connected
              iconText: root.savedTrack ? "󰋑" : "󰋕"
              tooltipText: strings.t(root.savedTrack ? "unlike" : "like")
              Accessible.name: strings.t(root.savedTrack ? "unlike" : "like")
              accent: root.accent
              selected: root.savedTrack
              enabled: !root.apiBusy && (!root.saveAccess || root.savedKnown)
              onClicked: root.toggleSaved()
            }
            Action {
              visible: !!root.currentTrack && root.connected
              iconText: "󰐕"
              tooltipText: strings.t("add_to_playlist")
              Accessible.name: strings.t("add_to_playlist")
              enabled: !root.apiBusy
              onClicked: root.choosePlaylist(root.currentTrack)
            }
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
            visible: !!root.title && !!root.artist && !root.episode && !root.usingConnect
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
              breakLabel: strings.t("instrumental_break")
              onLineSelected: start => root.seekTo(start / 1000)
              ink: root.foreground
              highlightInk: root.accent
              family: root.bar?.fontFamily ?? Style.font.family
            }

            Action {
              visible: root.hasLyrics && root.followTime && !lyricView.following
              Layout.alignment: Qt.AlignRight
              text: strings.t("follow_lyrics")
              onClicked: lyricView.following = true
            }
          }

          Copy {
            visible: root.catalogStatus !== ""
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: root.catalogStatus ? strings.t(root.catalogStatus) : ""
          }

          Ui.PanelSeparator { Layout.fillWidth: true; visible: root.volumeSupported }

          RowLayout {
            visible: root.volumeSupported
            Layout.fillWidth: true
            spacing: Style.space(8)
            Copy { text: strings.t("volume"); font.pixelSize: Style.font.bodySmall }
            Ui.PanelSlider {
              id: volume
              property string dragDevice: ""

              Layout.fillWidth: true
              bar: root.bar
              fillColor: root.accent
              value: Math.min(1, root.volumeValue)
              activeFocusOnTab: true
              Accessible.name: strings.t("volume")
              Accessible.role: Accessible.Slider
              Keys.onLeftPressed: root.changeVolume(value - step)
              Keys.onRightPressed: root.changeVolume(value + step)
              onMoved: amount => { if (!root.usingConnect) root.changeVolume(amount) }
              onDraggingChanged: if (dragging) dragDevice = root.remoteDevice?.id ?? ""
              onReleased: amount => {
                if (root.usingConnect && (dragDevice === "" || dragDevice === root.remoteDevice?.id))
                  root.changeVolume(amount)
                dragDevice = ""
              }
            }
            Copy {
              Layout.minimumWidth: Style.space(38)
              horizontalAlignment: Text.AlignRight
              text: strings.t("percent").arg(Commons.I18n.formatNumber(Math.round(volume.liveValue * 100)))
              font.pixelSize: Style.font.bodySmall
            }
          }

          Action {
            visible: !root.hasPlayer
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
