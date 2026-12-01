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

  moduleName: "veltri.spotify"
  ipcTarget: moduleName
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property string brand: "Spotify"
  readonly property var nativeApp: DesktopEntries.byId("spotify") ?? DesktopEntries.byId("com.spotify.Client")
  readonly property var player: {
    const players = Mpris.players.values
    for (let i = 0; i < players.length; i++) {
      const candidate = players[i]
      if (/^org\.mpris\.MediaPlayer2\.spotify(?:\.|$)/i.test(candidate.dbusName)
        || /^(spotify|com\.spotify\.Client)$/i.test(candidate.desktopEntry))
        return candidate
    }
    return null
  }
  // The bar asks the open menu to give way whenever another bar menu opens,
  // on any monitor. This one gives way only to a menu on its own monitor.
  function closeForPopoutSwitch() {
    if (!panel.yieldsToNewMenu()) return
    popoutSwitchClosing = true
    close()
    Qt.callLater(function() { popoutSwitchClosing = false })
  }
  readonly property bool playing: usingConnect ? !!connectState?.playing : !!player?.isPlaying

  function openSpotify(url = "") {
    if (!nativeApp) {
      catalogStatus = "native_required"
      return
    }
    close()
    const command = ["uwsm-app", "--", "gtk-launch", nativeApp.id + ".desktop"]
    // The Linux client can ignore colon-form URIs from its launcher.
    Quickshell.execDetached(url ? command.concat(url) : command)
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
    // The mini player takes the tooltip's place while something is playing.
    tooltipText: root.hasPlayer ? "" : root.brand
    onPressed: mouseButton => { if (mouseButton === Qt.LeftButton) root.toggle() }
  }

  readonly property color foreground: bar?.foreground ?? Commons.Color.foreground
  readonly property color surface: bar?.background ?? Commons.Color.background
  // Colors come from the cover: the accent is its most vivid hue made readable
  // on the panel, or the theme's accent when the cover has no clear color.
  property color accent: artPalette.accent
  Behavior on accent { ColorAnimation { duration: Style.duration(250); easing.type: Easing.OutCubic } }
  readonly property color onAccent: artPalette.onAccent
  readonly property color cardColor: Commons.Color.popups.background
  readonly property bool lightTheme: artPalette.luminance(cardColor) > 0.4
  // MPRIS has no explicit flag; the Web API's view of the same song does.
  readonly property bool currentExplicit: usingConnect ? !!remoteItem?.explicit
    : !!connectState?.current?.explicit && connectState.current.title === title
  readonly property real coverSize: Math.round(Math.max(Style.space(140),
    Math.min(Style.space(264), panel.availableCardHeight - Style.space(620))))
  ArtPalette {
    id: artPalette
    source: root.coverPath(root.artUrl)
    background: root.cardColor
    fallback: Commons.Color.accent
  }
  property var connectState: null
  property double connectClock: 0
  property double connectFetched: 0
  readonly property var remoteDevice: connectState?.device ?? null
  readonly property var remoteItem: connectState?.current ?? null
  // The desktop client usually reports the hostname as its device name; when it
  // doesn't, a computer playing the same song as this client is this client.
  readonly property bool remoteIsThisClient: !!remoteDevice && (remoteDevice.local
    || (String(remoteDevice.kind ?? "").toLowerCase() === "computer" && !!player?.isPlaying
      && !!connectState?.playing && !!remoteItem && player.trackTitle === remoteItem.title))
  readonly property bool usingConnect: !!remoteDevice && (!remoteIsThisClient || !player)
  readonly property bool remoteWritable: !!remoteDevice?.id && !remoteDevice.restricted
  readonly property bool remoteAd: usingConnect && connectState?.itemType === "ad"
  readonly property bool hasPlayer: usingConnect ? !!remoteItem || remoteAd : !!player
  readonly property string title: usingConnect ? (remoteAd ? strings.t("advertisement") : remoteItem?.title ?? "")
    : player?.trackTitle.slice(0, 160) ?? ""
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
  property string progressStyle: "standard"
  // Lets a listener keep their chosen style on the tracks that have artwork of their own.
  property bool easterEggs: true
  readonly property bool themedTrack: {
    const albumArtist = usingConnect ? connectState?.albumArtist ?? "" : player?.trackAlbumArtist ?? ""
    const credits = artist + ", " + albumArtist
    return /(?:^|[^a-z])snoop (?:doggy )?dogg(?:$|[^a-z])/i.test(artist)
      || (/^2001(?:$|\s*[([])/i.test(album.trim()) && /(?:^|[^a-z])dr\.?\s*dre(?:$|[^a-z])/i.test(credits))
  }
  property var coverFiles: ({})
  property var coverMisses: ({})
  property var pendingCovers: []
  property bool accountKnown: false
  property bool lyricsVisible: true
  property bool autoLyrics: false
  property bool preferencesDirty: false
  property var lyricLines: []
  property bool lyricsTimed: false
  readonly property bool hasLyrics: lyricLines.length > 0
  readonly property bool followTime: lyricsVisible && lyricsTimed && !usingConnect && !!player?.positionSupported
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
  readonly property var favorites: {
    const newest = pins.slice().reverse()
    const quick = newest.slice(0, 3)
    const episode = newest.find(item => item.kind === "episode")
    if (episode && !quick.some(item => item.kind === "episode")) quick[quick.length - 1] = episode
    return quick
  }
  property var detailStack: []
  readonly property var detail: detailStack.length ? detailStack[detailStack.length - 1] : null
  property string libraryKind: "playlist"
  property string searchKind: "track"
  property string searchQuery: ""
  property var searchCache: ({})
  property int nextOffset: 0
  property int catalogPageOffset: 0
  readonly property bool apiBusy: apiProcess.running
  readonly property string apiAction: apiProcess.action
  property bool shuffle: false
  property string repeatMode: "off"
  property bool playerSettingsKnown: false
  // Counts playback changes, so a state read that started before one can't undo it.
  property int playerEpoch: 0
  // The desktop client reports Shuffle and Repeat itself and signals changes;
  // remote devices are read from the Web API.
  readonly property bool localSettings: !usingConnect && !!player?.canControl
    && !!player?.shuffleSupported && !!player?.loopSupported
  readonly property bool settingsKnown: localSettings || playerSettingsKnown
  readonly property bool shuffleOn: localSettings ? !!player.shuffle : shuffle
  readonly property string repeatState: !localSettings ? repeatMode
    : player.loopState === MprisLoopState.Track ? "track"
    : player.loopState === MprisLoopState.Playlist ? "context" : "off"
  readonly property bool episode: usingConnect ? remoteItem?.kind === "episode" : String(player?.metadata["xesam:url"] ?? "").includes("/episode/")
    || String(player?.metadata["mpris:trackid"] ?? "").includes("/episode/")

  // Hover mini player. Built on first hover rather than at startup, once per
  // monitor, and never shown over another open popup (the bar would close it).
  property bool miniOpen: false
  property bool miniArmed: false
  // Moving from the bar into its own popup sends the bar no leave, so the
  // icon keeps reporting hover. Once the pointer has been in the card, only
  // the card's hover counts until the icon is entered afresh.
  property bool miniLeftIcon: false
  readonly property bool miniCardHovered: miniLoader.item?.pointerInside ?? false
  onMiniCardHoveredChanged: if (miniCardHovered) miniLeftIcon = true
  Connections {
    target: button
    function onTooltipHoveredChanged() { if (button.tooltipHovered) root.miniLeftIcon = false }
  }
  readonly property bool miniHovered: (button.tooltipHovered && !miniLeftIcon) || miniCardHovered
  onMiniHoveredChanged: {
    if (miniHovered) {
      miniHide.stop()
      if (!miniOpen) miniShow.restart()
    } else {
      miniShow.stop()
      if (miniOpen) miniHide.restart()
    }
  }
  onMiniOpenChanged: {
    if (!miniOpen) {
      miniLeftIcon = false
      return
    }
    // The panel loads the account on first open; the mini player may come first.
    if (!accountKnown) refreshAccount()
    requestCover(artUrl)
    player?.positionChanged()
    if (expanded) refreshConnect()
  }
  Timer {
    id: miniShow
    interval: 350
    onTriggered: {
      if (!root.hasPlayer || root.opened || !button.tooltipHovered || root.bar?.activePopout) return
      root.miniArmed = true
      root.miniOpen = true
    }
  }
  Timer {
    id: miniHide
    interval: 220
    onTriggered: if (!root.miniHovered) root.miniOpen = false
  }
  Loader {
    id: miniLoader
    active: root.miniArmed
    sourceComponent: MiniPlayer {
      anchorItem: button
      bar: root.bar
      controller: root
      open: root.miniOpen && !root.opened
    }
  }

  onOpenedChanged: {
    if (opened) {
      miniOpen = false
      // The position is read once a second; show the current one at once.
      player?.positionChanged()
      connectClock = Date.now()
      coverMisses = ({})
      requestCover(artUrl)
      refreshAccount()
      if (accountKnown && autoLyrics && lyricsVisible && !hasLyrics && !lyricsStatus) Qt.callLater(fetchLyrics)
    } else {
      // Reopen on a clean Now Playing: a leftover album or playlist would make
      // Escape go back through it instead of closing the panel.
      tab = "now"
      detailStack = []
      playlistEdit = false
      pendingRemove = null
      pendingPlaylistItem = null
      pendingCovers = []
    }
  }
  onArtUrlChanged: if (tab === "now") requestCover(artUrl)
  onTrackKeyChanged: {
    // Read the new song's details, such as its explicit flag, once Spotify has them.
    if ((opened || miniOpen) && expanded) settleTimer.restart()
    savedKnown = false
    savedTrack = false
    Qt.callLater(currentSaved)
    lyricLines = []
    lyricsTimed = false
    lyricsStatus = ""
    if (opened && tab === "now" && lyricsVisible && autoLyrics && !episode) Qt.callLater(fetchLyrics)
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

  function coverPath(url) { return coverFiles[url] ?? "" }

  // Matches valid_image() in spotify.py: covers, newer CDN covers, and playlist mosaics.
  readonly property var artworkUrl: /^https:\/\/(?:i\.scdn\.co\/image\/[0-9a-f]{40}|image-cdn-(?:ak|fa)\.spotifycdn\.com\/image\/[0-9a-f]{40}|mosaic\.scdn\.co\/(?:60|300|640)\/(?:[0-9a-f]{40}){1,4})$/

  function requestCover(url) {
    if (!(opened || miniOpen) || !artworkUrl.test(url)) return
    if (coverFiles[url] !== undefined || coverMisses[url] || pendingCovers.includes(url) || coverProcess.urls.includes(url)) return
    pendingCovers = pendingCovers.slice(-23).concat(url)
    if (!coverProcess.running && !coverTimer.running) coverTimer.start()
  }

  function fetchCovers() {
    if (!(opened || miniOpen) || !pendingCovers.length || coverProcess.running) return
    coverProcess.urls = pendingCovers.slice(0, 12)
    pendingCovers = pendingCovers.slice(12)
    invoke(coverProcess, ["cover_stream", ...coverProcess.urls])
  }

  function coverLoaded(url, path) {
    if (!coverProcess.urls.includes(url) || typeof path !== "string") return
    if (!path.startsWith("file:///")) {
      coverMisses[url] = true
      return
    }
    const cache = Object.assign({}, coverFiles)
    cache[url] = path
    const keys = Object.keys(cache)
    if (keys.length > 96) delete cache[keys[0]]
    coverFiles = cache
  }

  function updatePreferences() {
    preferencesDirty = true
    Qt.callLater(savePreferences)
  }

  function savePreferences() {
    if (preferencesProcess.running || !preferencesDirty) return
    preferencesDirty = false
    invoke(preferencesProcess, ["preferences", String(lyricsVisible), String(autoLyrics), progressStyle,
      String(easterEggs)])
  }

  function setEasterEggs(enabled) {
    easterEggs = enabled
    updatePreferences()
  }

  function chooseProgressStyle(style) {
    progressStyle = style
    updatePreferences()
  }

  function toggleLyrics() {
    lyricsVisible = !lyricsVisible
    updatePreferences()
    if (lyricsVisible && autoLyrics && !hasLyrics && !lyricsStatus) fetchLyrics()
  }

  function loadLyrics() {
    if (!autoLyrics) {
      autoLyrics = true
      updatePreferences()
    }
    fetchLyrics()
  }

  function refreshAccount() {
    if (!statusProcess.running && !apiBusy) invoke(statusProcess, ["status"])
  }

  function applyStatus(result, reloadView) {
    const first = !accountKnown
    accountKnown = true
    connected = result.connected
    expanded = result.expanded
    pins = result.pins ?? []
    saveAccess = result.saveAccess ?? false
    playlistAccess = result.playlistAccess ?? false
    historyAccess = result.historyAccess ?? false
    if (result.preferences && !preferencesProcess.running && !preferencesDirty) {
      lyricsVisible = result.preferences.lyricsVisible
      autoLyrics = result.preferences.autoLyrics
      progressStyle = result.preferences.progressStyle ?? "standard"
      easterEggs = result.preferences.easterEggs ?? true
    }
    if (!opened) {
      if (miniOpen && expanded) Qt.callLater(refreshConnect)
      return
    }
    Qt.callLater(currentSaved)
    if (tab === "now") {
      requestCover(artUrl)
      if (expanded) Qt.callLater(refreshConnect)
      if (autoLyrics && lyricsVisible && !hasLyrics && !lyricsStatus) Qt.callLater(fetchLyrics)
    } else if (first || reloadView) {
      Qt.callLater(loadView)
    }
  }

  function seekTo(seconds) {
    if (!canSeek || !Number.isFinite(seconds)) return
    const target = Math.max(0, Math.min(duration, seconds))
    if (!usingConnect) {
      player.position = target
    } else if (!apiProcess.running) {
      const ms = Math.min(Math.round(target * 1000), Math.floor(duration * 1000) - 1)
      // Move the bar now; the device's state follows a moment later.
      connectState = Object.assign({}, connectState, { position: ms })
      connectFetched = connectClock = Date.now()
      remoteCommand("seek", String(ms))
    }
  }

  function sessionExpired() {
    connected = false
    expanded = false
    connectState = null
    playerSettingsKnown = false
    if (opened && tab === "now") catalogStatus = "session_expired"
  }

  function timeLabel(seconds) {
    const whole = Math.max(0, Math.floor(seconds))
    const two = value => (value < 10 ? Commons.I18n.formatNumber(0) : "") + Commons.I18n.formatNumber(value)
    const hours = Math.floor(whole / 3600)
    const mins = Math.floor(whole / 60) % 60
    if (hours > 0)
      return strings.t("time_hours").arg(Commons.I18n.formatNumber(hours)).arg(two(mins)).arg(two(whole % 60))
    return strings.t("time").arg(Commons.I18n.formatNumber(mins)).arg(two(whole % 60))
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
    if ((opened || miniOpen) && expanded && !connectProcess.running && !apiBusy) {
      connectProcess.epoch = playerEpoch
      invoke(connectProcess, ["player_state"])
    }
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

  // Seconds Spotify asked to wait after rate limiting, when it said.
  property int retryAfter: 0

  function statusText(key) {
    if (!key) return ""
    if (key === "rate_limited" && retryAfter > 0) {
      const minutes = Math.ceil(retryAfter / 60)
      return retryAfter < 120 ? strings.t("rate_limited_seconds").arg(Commons.I18n.formatNumber(retryAfter))
        : strings.t("rate_limited_minutes").arg(Commons.I18n.formatNumber(minutes))
    }
    return strings.t(key)
  }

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
      requestCover(artUrl)
      if (autoLyrics && lyricsVisible && !hasLyrics && !lyricsStatus) fetchLyrics()
      if (expanded) refreshConnect()
    } else if (name === "styles") {
      return
    } else if (accountKnown) {
      loadView()
    } else {
      refreshAccount()
    }
  }

  function backInPanel() {
    if (apiBusy) return
    if (tab === "picker") selectTab(pickerReturn)
    else if (detail) goBack()
    else if (tab === "queue" || tab === "devices" || tab === "styles") selectTab("now")
  }

  function loadView(offset = 0) {
    if (!connected || apiBusy) return
    const page = String(offset)
    if (detail) api("browse", detail.kind, detail.id, page, playlistEdit ? "edit" : "")
    else if (tab === "picker" && playlistAccess) api("playlist_picker", page)
    else if (tab === "search" && searchQuery) loadSearch(offset)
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

  function loadSearch(offset) {
    const key = JSON.stringify([searchQuery, searchKind])
    const cached = searchCache[key]
    if (offset === 0 && cached && Date.now() - cached.at < 30000) {
      catalogRows = cached.rows
      nextOffset = cached.next
      catalogStatus = cached.rows.length ? "" : "no_results"
      return
    }
    api("search", searchQuery, searchKind, String(offset))
  }

  function rememberSearch(args, result) {
    const key = JSON.stringify(args.slice(0, 2))
    const cache = Object.assign({}, searchCache)
    delete cache[key]
    cache[key] = { at: Date.now(), rows: result.rows, next: result.next ?? 0 }
    const keys = Object.keys(cache)
    if (keys.length > 8) delete cache[keys[0]]
    searchCache = cache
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
    const resume = String(item.resume ?? 0)
    if (useContext && !context && tab === "library" && libraryKind === "track" && item.kind === "track") {
      api("play", item.kind, item.id, resume, "collection", "")
      return
    }
    // A playlist can list a track twice; its position starts the copy that was chosen.
    const position = context?.kind === "playlist" && Number.isInteger(item.position) ? String(item.position) : ""
    api("play", item.kind, item.id, resume, context?.kind ?? "", context?.id ?? "", position)
  }

  function isPinned(kind, id) { return pins.some(item => item.kind === kind && item.id === id) }

  function setPlayerSetting(kind, value) {
    if (!localSettings) {
      api("player_setting", kind, value)
    } else if (kind === "shuffle") {
      player.shuffle = value === "true"
    } else {
      player.loopState = value === "track" ? MprisLoopState.Track
        : value === "context" ? MprisLoopState.Playlist : MprisLoopState.None
    }
  }

  // Play the queued item at `position` (0 is next up) by skipping to it.
  function skipTo(position) {
    if (apiBusy || !Number.isInteger(position) || position < 0 || position >= 30) return
    api("skip_to", String(position + 1))
  }

  function cancelSignIn() {
    if (!apiProcess.running || (apiAction !== "connect" && apiAction !== "reconnect")) return
    // Stopping the helper closes its callback listener; nothing was saved yet.
    apiProcess.cancelled = true
    apiProcess.running = false
  }

  function api(action, ...args) {
    if (apiProcess.running) return
    apiProcess.action = action
    apiProcess.args = args
    apiProcess.view = tab
    if (["play", "remote_action", "player_setting", "transfer", "skip_to"].includes(action)) playerEpoch++
    catalogStatus = ""
    notice = ""
    // browse ends with its edit mode, so its page is the third argument.
    if (action === "browse") catalogPageOffset = Number(args[2])
    else if (action === "search" || action === "library" || action === "playlist_picker")
      catalogPageOffset = Number(args[args.length - 1])
    invoke(apiProcess, [action, ...args])
  }

  function applyLyrics(result) {
    lyricLines = result.lines ?? []
    lyricsTimed = result.timed ?? false
    lyricsStatus = result.error ?? ""
  }

  // Lyrics for recent tracks, so going back to a song shows them at once.
  // Only answers that won't change are kept: lyrics, or none for this track.
  property var lyricsCache: ({})

  function fetchLyrics() {
    if (!opened || tab !== "now" || !lyricsVisible || !title || !artist || usingConnect || episode || lyricsProcess.running) return
    const cached = lyricsCache[trackKey]
    if (cached) {
      applyLyrics(cached)
      return
    }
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

  Timer {
    id: coverTimer
    interval: 12
    onTriggered: root.fetchCovers()
  }

  Process {
    id: coverProcess
    property var urls: []
    stdout: SplitParser {
      onRead: function(line) {
        try {
          const result = JSON.parse(line)
          root.coverLoaded(result.url, result.path)
        } catch (error) {}
      }
    }
    onExited: {
      for (const url of urls) {
        if (root.coverFiles[url] === undefined) root.coverMisses[url] = true
      }
      urls = []
      Qt.callLater(root.fetchCovers)
    }
  }

  Request {
    id: statusProcess
    onCompleted: result => {
      if (!result.error && !root.apiBusy) root.applyStatus(result, false)
    }
  }

  Request {
    id: preferencesProcess
    onCompleted: result => {
      if (result.error && root.opened) root.catalogStatus = result.error
      if (root.preferencesDirty) Qt.callLater(root.savePreferences)
    }
  }

  Request {
    id: lyricsProcess
    onCompleted: result => {
      if (key !== root.trackKey) {
        if (root.opened && root.tab === "now" && root.lyricsVisible && root.autoLyrics) Qt.callLater(root.fetchLyrics)
        return
      }
      root.applyLyrics(result)
      if (!result.error || result.error === "no_lyrics") {
        const cache = Object.assign({}, root.lyricsCache)
        delete cache[key]
        cache[key] = result
        const keys = Object.keys(cache)
        if (keys.length > 24) delete cache[keys[0]]
        root.lyricsCache = cache
      }
    }
  }

  Request {
    id: savedProcess
    onCompleted: result => {
      if (key !== root.currentTrack?.id) {
        Qt.callLater(root.currentSaved)
        return
      }
      // The like button greys out while it can't tell. The used-up quota is
      // the one reason that lasts, so that one is said.
      if (!result.error) {
        root.savedKnown = true
        root.savedTrack = result.saved
        if (root.catalogStatus === "quota_exceeded") root.catalogStatus = ""
      } else if (result.error === "quota_exceeded" && root.opened && root.tab === "now") {
        root.catalogStatus = result.error
      }
    }
  }

  Request {
    id: connectProcess
    property int epoch: 0
    onCompleted: result => {
      if (epoch !== root.playerEpoch) {
        Qt.callLater(root.refreshConnect)
        return
      }
      if (result.error === "connect") root.sessionExpired()
      else if (root.connected && root.expanded && !root.apiBusy) root.applyConnect(result)
    }
  }

  Request {
    id: apiProcess
    property string action: ""
    property string view: ""
    property var args: []
    property bool cancelled: false

    onCompleted: result => {
      if (cancelled) {
        cancelled = false
        return
      }
      if (result.error) {
        if (result.error === "connect") {
          root.sessionExpired()
        } else if (view === root.tab || action === "connect" || action === "reconnect") {
          root.retryAfter = result.retryAfter ?? 0
          root.catalogStatus = result.error
        }
        return
      }
      switch (action) {
      case "connect":
      case "reconnect":
        root.searchCache = ({})
        root.applyStatus(result, true)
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
        root.searchCache = ({})
        root.clearPage()
        break
      case "remote_action":
        if (args[0] === "volume" && root.connectState?.device)
          root.connectState = Object.assign({}, root.connectState, {
            device: Object.assign({}, root.connectState.device, { volume: Number(args[2]) })
          })
        settleTimer.restart()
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
        if (root.tab === "now") Qt.callLater(root.refreshConnect)
        else Qt.callLater(() => root.selectTab("now"))
        break
      case "skip_to":
        if (root.tab === "queue") {
          root.clearPage()
          Qt.callLater(root.loadView)
        }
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
        if (action === "search" && !append) root.rememberSearch(args, result)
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

  component Action: SpotifyControl {
    ink: root.foreground
    highlightColor: root.accent
    onHighlight: root.onAccent
  }

  // Quickshell interpolates MPRIS time locally. Read it only while visible.
  Timer {
    interval: root.followTime && root.hasLyrics ? 80 : 1000
    repeat: true
    running: (root.opened && root.tab === "now" || root.miniOpen) && root.playing && (root.showPosition || root.followTime)
    onTriggered: {
      if (root.usingConnect) root.connectClock = Date.now()
      else root.player?.positionChanged()
    }
  }

  // Spotify reports a remote device's new state about a second after a command
  // succeeds; reading sooner put the old position or track back on screen.
  Timer {
    id: settleTimer
    interval: 1200
    onTriggered: root.refreshConnect()
  }

  Timer {
    interval: 7000
    repeat: true
    running: root.opened && root.tab === "now" && root.expanded
    onTriggered: root.refreshConnect()
  }

  SpotifyPanelWindow {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(492))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: Item {
      id: content
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      focus: true
      Keys.onEscapePressed: {
        if (root.tab === "picker" || root.tab === "queue" || root.tab === "devices" || root.tab === "styles" || root.detail)
          root.backInPanel()
        else root.close()
      }
      // A specific key handler runs before onPressed and claims the key, so
      // outside Now Playing hand Enter on to the list handling below.
      Keys.onReturnPressed: event => {
        if (root.tab === "now") root.togglePlayback()
        else event.accepted = false
      }
      Keys.onPressed: event => {
        if (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_F) {
          root.selectTab("search")
          catalog.focusSearch()
          event.accepted = true
          return
        }
        if (event.modifiers === (Qt.ControlModifier | Qt.ShiftModifier) && event.key === Qt.Key_S) {
          root.selectTab("styles")
          event.accepted = true
          return
        }
        // Arrow keys and Enter work in every list, not only beside the search field.
        if (root.tab !== "now" && root.tab !== "styles" && (event.modifiers & ~Qt.ShiftModifier) === 0) {
          const down = event.key === Qt.Key_Down
          if ((down || event.key === Qt.Key_Up) && event.modifiers === Qt.NoModifier) {
            if (catalog.moveResult(down ? 1 : -1)) {
              // Enter must reach the highlighted row, not a filter chip or
              // button that kept focus from an earlier click.
              content.forceActiveFocus()
              event.accepted = true
            }
            return
          }
          if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
              && catalog.activateHighlighted((event.modifiers & Qt.ShiftModifier) !== 0)) {
            event.accepted = true
            return
          }
        }
        if (event.modifiers !== Qt.AltModifier) return
        switch (event.key) {
        case Qt.Key_Up: root.changeVolume(root.volumeValue + 0.05); break
        case Qt.Key_Down: root.changeVolume(root.volumeValue - 0.05); break
        default: return
        }
        content.forceActiveFocus()
        event.accepted = true
      }
      Keys.onSpacePressed: if (root.tab === "now") root.togglePlayback()

      CoverGlow {
        // Behind the cover and title only; it fades out before the controls.
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: -panel.padding
        // Never taller than the card: short views (nothing playing, the style
        // picker) would otherwise show the glow's backing below the card.
        height: Math.min(root.coverSize + Style.space(300), parent.height + panel.padding * 2)
        visible: String(source) !== ""
        z: -1
        radius: Style.cornerRadius
        source: root.tab === "now" && root.hasPlayer ? root.coverPath(root.artUrl) : ""
        strength: root.lightTheme ? 0.28 : 0.55
        base: root.cardColor
      }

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
            visible: root.tab === "now" && !root.showPosition && root.hasPlayer
            iconText: "󰏘"
            tooltipText: strings.t("progress_style")
            enabled: !root.apiBusy
            onClicked: root.selectTab("styles")
          }
          Rectangle {
            radius: Style.space(9)
            implicitWidth: nav.implicitWidth + Style.space(6)
            implicitHeight: nav.implicitHeight + Style.space(6)
            color: Qt.alpha(root.foreground, 0.055)

            RowLayout {
              id: nav
              anchors.centerIn: parent
              spacing: Style.space(2)

              Action {
                text: strings.t("now")
                selected: ["now", "queue", "devices", "styles"].includes(root.tab)
                enabled: !root.apiBusy
                onClicked: root.selectTab("now")
              }
              Action {
                text: strings.t("library")
                selected: root.tab === "library"
                enabled: !root.apiBusy
                onClicked: root.selectTab("library")
              }
              Action {
                text: strings.t("search")
                selected: root.tab === "search"
                enabled: !root.apiBusy
                onClicked: {
                  root.selectTab("search")
                  catalog.focusSearch()
                }
              }
            }
          }
        }

        ColumnLayout {
          visible: root.tab === "now"
          Layout.fillWidth: true
          spacing: Style.space(14)

          ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.space(14)

            // Nothing playing: a friendly mark and one clear next step.
            Rectangle {
              visible: !root.hasPlayer
              Layout.alignment: Qt.AlignHCenter
              Layout.topMargin: Style.space(18)
              implicitWidth: Style.space(112)
              implicitHeight: implicitWidth
              radius: width / 2
              color: Qt.alpha(root.accent, 0.14)
              Copy {
                anchors.centerIn: parent
                text: "󰓇"
                color: root.accent
                font.pixelSize: Style.space(56)
              }
            }

            CoverArt {
              visible: root.hasPlayer
              Layout.alignment: Qt.AlignHCenter
              Layout.preferredWidth: root.coverSize
              Layout.preferredHeight: root.coverSize
              source: root.coverPath(root.artUrl)
              ink: root.foreground
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(4)

              Copy {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.usingConnect && root.remoteDevice?.title
                  ? strings.t(root.playing ? "playing_on_device" : "on_device").arg(root.remoteDevice.title)
                  : root.hasPlayer ? strings.t(root.playing ? "playing" : "paused") : ""
                visible: text !== ""
                color: root.playing ? root.accent : Qt.alpha(root.foreground, 0.74)
                font.pixelSize: Style.font.caption
                font.bold: true
                font.capitalization: Font.AllUppercase
                font.letterSpacing: Style.space(1)
              }
              Copy {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.hasPlayer ? root.title || strings.t("idle") : strings.t("idle")
                wrapMode: Text.Wrap
                maximumLineCount: 2
                font.pixelSize: Style.space(24)
                font.bold: true
              }
              Copy {
                visible: !root.hasPlayer
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                opacity: 0.75
                text: strings.t(root.nativeApp ? "closed" : "native_required")
              }
              Action {
                visible: !root.hasPlayer && !!root.nativeApp
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Style.space(10)
                tone: "primary"
                text: strings.t("open")
                onClicked: root.openSpotify()
              }
              // The badge sits right beside the centered artist name. Nothing in
              // the row fills, so the row stays as wide as its content.
              RowLayout {
                id: artistRow
                Layout.alignment: Qt.AlignHCenter
                spacing: Style.space(7)
                visible: root.artist !== ""

                ExplicitBadge {
                  id: nowBadge
                  visible: root.currentExplicit
                  ink: root.foreground
                  paper: root.cardColor
                  label: strings.t("explicit")
                  size: Style.space(16)
                }
                Copy {
                  Layout.preferredWidth: Math.min(implicitWidth, column.width
                    - (nowBadge.visible ? nowBadge.width + artistRow.spacing : 0))
                  text: root.artist
                  opacity: 0.88
                  font.pixelSize: Style.font.title
                }
              }
              Copy {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                visible: text !== ""
                text: root.album
                opacity: 0.6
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
            SpotifySeekRail {
              id: seekSlider
              property string dragTrack: ""

              Layout.fillWidth: true
              bar: root.bar
              fillColor: root.accent
              // Whole seconds: each change restarts the slider's slide animation and
              // repaints the illustrated rail, which kept the panel animating constantly.
              value: Math.floor(root.position)
              maximum: root.duration
              step: 5
              preset: root.progressStyle
              easterEgg: root.themedTrack && root.easterEggs
              playing: root.playing
              enabled: root.canSeek
              activeFocusOnTab: enabled
              Accessible.name: strings.t("seek")
              Accessible.description: strings.t("position_of").arg(root.timeLabel(liveValue)).arg(root.timeLabel(root.duration))
              Accessible.role: Accessible.Slider
              Keys.onLeftPressed: root.seekTo(root.position - step)
              Keys.onRightPressed: root.seekTo(root.position + step)
              onDraggingChanged: if (dragging) dragTrack = root.trackKey
              onReleased: seconds => {
                if (dragTrack === "" || dragTrack === root.trackKey) root.seekTo(seconds)
                dragTrack = ""
              }
              Rectangle {
                // Keyboard focus is otherwise invisible on the slider.
                anchors.fill: parent
                anchors.margins: -Style.space(3)
                radius: Style.space(7)
                color: "transparent"
                border.width: Math.max(1, Style.space(2))
                border.color: root.accent
                visible: seekSlider.activeFocus
              }
            }
            Copy {
              text: strings.t("remaining").arg(root.timeLabel(root.duration - seekSlider.liveValue))
              font.pixelSize: Style.font.caption
            }
            Action {
              iconText: "󰏘"
              tooltipText: strings.t("progress_style")
              horizontalPadding: Style.space(5)
              enabled: !root.apiBusy
              onClicked: root.selectTab("styles")
            }
          }

          RowLayout {
            visible: root.hasPlayer
            Layout.alignment: Qt.AlignHCenter
            spacing: Style.space(8)
            LayoutMirroring.enabled: false
            LayoutMirroring.childrenInherit: true

            Action {
              visible: root.settingsKnown && !root.episode
              iconText: "󰒝"
              tooltipText: strings.t("shuffle")
              toggle: true
              Accessible.checkable: true
              Accessible.checked: root.shuffleOn
              checked: root.shuffleOn
              enabled: root.localSettings || !root.apiBusy
              onClicked: root.setPlayerSetting("shuffle", root.shuffleOn ? "false" : "true")
            }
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
              tone: "primary"
              Layout.preferredWidth: Style.space(44)
              Layout.preferredHeight: Style.space(44)
              iconSize: Style.space(22)
              iconText: root.playing ? "󰏤" : "󰐊"
              tooltipText: strings.t(root.playing ? "pause" : "play")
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
            Action {
              visible: root.settingsKnown && !root.episode
              iconText: root.repeatState === "track" ? "󰑘" : "󰑖"
              tooltipText: strings.t("repeat_" + root.repeatState)
              toggle: true
              Accessible.checkable: true
              Accessible.checked: root.repeatState !== "off"
              checked: root.repeatState !== "off"
              enabled: root.localSettings || !root.apiBusy
              onClicked: root.setPlayerSetting("repeat", root.repeatState === "off" ? "context"
                : root.repeatState === "context" ? "track" : "off")
            }
          }

          RowLayout {
            // Up Next and Devices have nothing to show until something plays or
            // the account is connected.
            visible: root.hasPlayer || root.connected
            Layout.fillWidth: true
            spacing: Style.space(5)
            Action {
              tone: "soft"
              iconText: "󰝖"
              text: strings.t("up_next")
              enabled: !root.apiBusy
              onClicked: root.selectTab("queue")
            }
            Action {
              tone: "soft"
              iconText: "󰓃"
              text: strings.t("devices")
              tooltipText: strings.t("play_on")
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
              iconText: "󰲹"
              tooltipText: strings.t("add_to_playlist")
              Accessible.name: strings.t("add_to_playlist")
              enabled: !root.apiBusy
              onClicked: root.choosePlaylist(root.currentTrack)
            }
          }

          RowLayout {
            visible: root.connected && root.favorites.length > 0
            Layout.fillWidth: true
            spacing: Style.space(5)
            Copy {
              text: strings.t("favorites")
              font.pixelSize: Style.font.caption
            }
            Repeater {
              model: root.favorites
              Action {
                required property var modelData
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredWidth: 1
                tone: "soft"
                leftAlign: true
                iconText: modelData.kind === "episode" ? "󰦔" : "󰐊"
                text: modelData.title
                horizontalPadding: Style.space(5)
                fontSize: Style.font.caption
                enabled: !root.apiBusy
                onClicked: root.playFromCatalog(modelData, false)
              }
            }
          }

          ColumnLayout {
            visible: !!root.title && !!root.artist && !root.episode && !root.usingConnect
            Layout.fillWidth: true
            spacing: Style.space(6)

            Ui.PanelSeparator { Layout.fillWidth: true }

            RowLayout {
              Layout.fillWidth: true
              Copy {
                Layout.fillWidth: true
                text: strings.t("lyrics")
                font.bold: true
              }
              Action {
                // Retrying can't help a track LRCLIB has no lyrics for.
                visible: root.lyricsVisible && !root.hasLyrics && !lyricsProcess.running
                  && root.lyricsStatus !== "no_lyrics"
                text: strings.t(root.lyricsStatus ? "try_again" : "load_lyrics")
                enabled: !lyricsProcess.running
                onClicked: root.loadLyrics()
              }
              Action {
                text: strings.t(root.lyricsVisible ? "hide_lyrics" : "show_lyrics")
                Accessible.name: strings.t(root.lyricsVisible ? "hide_lyrics_name" : "show_lyrics_name")
                onClicked: root.toggleLyrics()
              }
            }
            Copy {
              Layout.fillWidth: true
              visible: root.lyricsVisible && !root.hasLyrics
              // Hold the lyrics' space while they load so the panel doesn't jump.
              Layout.preferredHeight: lyricsProcess.running ? lyricView.Layout.preferredHeight : implicitHeight
              verticalAlignment: Text.AlignTop
              wrapMode: Text.Wrap
              opacity: 0.72
              font.pixelSize: Style.font.caption
              text: lyricsProcess.running ? strings.t("loading")
                : root.lyricsStatus ? strings.t(root.lyricsStatus) : strings.t("lyrics_source")
            }
            LyricsView {
              id: lyricView
              visible: root.lyricsVisible && root.hasLyrics
              Layout.fillWidth: true
              Layout.preferredHeight: Math.max(Style.space(76),
                Math.min(Style.space(240), panel.availableCardHeight - root.coverSize
                  - Style.space((root.showPosition ? 474 : 431) + (root.favorites.length ? 40 : 0))))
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
            text: root.statusText(root.catalogStatus)
          }

          Copy {
            // Cast and private-session devices can't be controlled through the Web API.
            visible: root.usingConnect && root.hasPlayer && !root.remoteWritable
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            opacity: 0.72
            font.pixelSize: Style.font.caption
            text: strings.t("device_readonly")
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
              Accessible.description: strings.t("percent").arg(Commons.I18n.formatNumber(Math.round(liveValue * 100)))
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
              Rectangle {
                // Keyboard focus is otherwise invisible on the slider.
                anchors.fill: parent
                anchors.margins: -Style.space(3)
                radius: Style.space(7)
                color: "transparent"
                border.width: Math.max(1, Style.space(2))
                border.color: root.accent
                visible: volume.activeFocus
              }
            }
            Copy {
              Layout.minimumWidth: Style.space(38)
              horizontalAlignment: Text.AlignRight
              text: strings.t("percent").arg(Commons.I18n.formatNumber(Math.round(volume.liveValue * 100)))
              font.pixelSize: Style.font.bodySmall
            }
          }

        }

        ProgressStylePicker {
          visible: root.tab === "styles"
          Layout.fillWidth: true
          controller: root
          currentPreset: root.progressStyle
          easterEggs: root.easterEggs
          onPicked: style => root.chooseProgressStyle(style)
          onEasterEggsToggled: enabled => root.setEasterEggs(enabled)
          onBackRequested: root.selectTab("now")
        }

        CatalogView {
          id: catalog
          visible: root.tab !== "now" && root.tab !== "styles"
          Layout.fillWidth: true
          controller: root
          heightBudget: panel.availableCardHeight
        }
      }
    }
  }

  readonly property string redirect: "http://127.0.0.1:48153/callback"
}
