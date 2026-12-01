pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui

ColumnLayout {
  id: view
  required property var controller
  required property real heightBudget
  readonly property var ui: controller
  readonly property bool showRows: visible && ui.connected && (ui.expanded || ui.tab === "search")

  property int highlighted: -1
  property var contextItem: null
  property bool confirmDisconnect: false

  function openActions(item, anchor) {
    contextItem = item
    const point = anchor.mapToItem(view, 0, anchor.height + Style.space(3))
    actions.y = point.y
    actions.open()
  }
  readonly property bool searching: showRows && ui.tab === "search" && !ui.detail

  spacing: Style.space(10)

  function focusSearch() {
    Qt.callLater(function() {
      if (view.searching) query.forceActiveFocus()
    })
  }

  function moveResult(step) {
    if (!list.count || ui.apiBusy) return false
    highlighted = highlighted < 0 ? (step > 0 ? 0 : list.count - 1)
      : Math.max(0, Math.min(list.count - 1, highlighted + step))
    list.positionViewAtIndex(highlighted, ListView.Contain)
    return true
  }

  function activateHighlighted(enqueue) {
    if (highlighted < 0 || highlighted >= ui.catalogRows.length) return false
    if (ui.tab === "queue" && !enqueue) {
      ui.skipTo(highlighted)
      return true
    }
    activate(ui.catalogRows[highlighted], enqueue)
    return true
  }

  // A new list starts with nothing highlighted.
  Connections {
    target: view.ui
    function onTabChanged() { view.highlighted = -1 }
    function onDetailStackChanged() { view.highlighted = -1 }
    function onLibraryKindChanged() { view.highlighted = -1 }
  }

  function activate(item, enqueue) {
    if (!item || ui.apiBusy) return
    if (enqueue) {
      if (["track", "episode"].includes(item.kind) && item.playable)
        ui.api("enqueue", item.kind, item.id)
    } else if (ui.tab === "picker" && ui.pendingPlaylistItem) {
      const pending = ui.pendingPlaylistItem
      ui.api("playlist_add", item.id, pending.kind, pending.id)
    } else if (ui.tab === "devices") {
      if (!item.active && !item.restricted) ui.api("transfer", item.id)
    } else if (ui.tab !== "queue" && !ui.playlistEdit) {
      if (["album", "artist", "playlist", "show"].includes(item.kind)) ui.browseItem(item)
      else if (item.playable) ui.playFromCatalog(item, true)
    }
  }

  onVisibleChanged: if (!visible) actions.close()

  onSearchingChanged: {
    highlighted = -1
    confirmDisconnect = false
    if (searching) focusSearch()
  }

  component Caption: Text {
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: view.ui.foreground
    font.family: view.ui.bar?.fontFamily ?? Style.font.family
    font.pixelSize: Style.font.caption
  }
  component Action: SpotifyControl {
    ink: view.ui.foreground
    highlightColor: view.ui.accent
    onHighlight: view.ui.onAccent
  }
  component Entry: Controls.TextField {
    color: view.ui.foreground
    placeholderTextColor: Qt.alpha(view.ui.foreground, 0.65)
    font.family: view.ui.bar?.fontFamily ?? Style.font.family
    font.pixelSize: Style.font.body
    implicitHeight: Style.space(40)
    background: Rectangle {
      radius: Style.space(8)
      color: Qt.alpha(view.ui.foreground, 0.065)
      border.color: parent.activeFocus ? view.ui.accent : Qt.alpha(view.ui.foreground, 0.2)
    }
  }

  // First-run sign-in, as numbered steps, so nobody needs the README for it.
  property bool redirectCopied: false
  Timer {
    id: copiedReset
    interval: 2000
    onTriggered: view.redirectCopied = false
  }

  ColumnLayout {
    visible: !view.ui.connected
    Layout.fillWidth: true
    spacing: Style.space(12)

    Text {
      Layout.fillWidth: true
      text: view.ui.tr("connect_title")
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      color: view.ui.foreground
      font.family: view.ui.bar?.fontFamily ?? Style.font.family
      font.pixelSize: Style.font.title
      font.bold: true
    }
    Caption {
      Layout.fillWidth: true
      wrapMode: Text.Wrap
      opacity: 0.75
      font.pixelSize: Style.font.body
      text: view.ui.tr("connect_why")
    }

    Repeater {
      model: [
        { key: "connect_step_dashboard", extra: "dashboard" },
        { key: "connect_step_redirect", extra: "redirect" },
        { key: "connect_step_api", extra: "" },
        { key: "connect_step_users", extra: "" },
        { key: "connect_step_client", extra: "client" }
      ]

      RowLayout {
        id: step
        required property var modelData
        required property int index
        Layout.fillWidth: true
        spacing: Style.space(10)

        Rectangle {
          Layout.alignment: Qt.AlignTop
          implicitWidth: Style.space(24)
          implicitHeight: implicitWidth
          radius: width / 2
          color: Qt.alpha(view.ui.accent, 0.18)
          Text {
            anchors.centerIn: parent
            text: Commons.I18n.formatNumber(step.index + 1)
            textFormat: Text.PlainText
            color: view.ui.accent
            font.family: view.ui.bar?.fontFamily ?? Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.space(6)

          Caption {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            elide: Text.ElideNone
            font.pixelSize: Style.font.body
            text: view.ui.tr(step.modelData.key)
          }
          Action {
            visible: step.modelData.extra === "dashboard"
            text: view.ui.tr("open_dashboard")
            tone: "soft"
            onClicked: Quickshell.execDetached(["xdg-open", "https://developer.spotify.com/dashboard"])
          }
          RowLayout {
            visible: step.modelData.extra === "redirect"
            Layout.fillWidth: true
            spacing: Style.space(6)
            Rectangle {
              Layout.fillWidth: true
              implicitHeight: Style.space(36)
              radius: Style.space(8)
              color: Qt.alpha(view.ui.foreground, 0.065)
              border.color: Qt.alpha(view.ui.foreground, 0.2)
              Text {
                anchors.verticalCenter: parent.verticalCenter
                x: Style.space(10)
                width: parent.width - Style.space(20)
                text: view.ui.redirect
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: view.ui.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.body
              }
            }
            Action {
              text: view.ui.tr(view.redirectCopied ? "copied" : "copy")
              tone: "soft"
              onClicked: {
                Quickshell.execDetached(["wl-copy", view.ui.redirect])
                view.redirectCopied = true
                copiedReset.restart()
              }
            }
          }
          RowLayout {
            visible: step.modelData.extra === "client"
            Layout.fillWidth: true
            Entry {
              id: client
              Layout.fillWidth: true
              placeholderText: view.ui.tr("client_id")
              maximumLength: 32
              onAccepted: if (text.trim().length === 32) view.ui.api("connect", text.trim())
            }
            Action {
              text: view.ui.tr("sign_in")
              tone: "primary"
              enabled: client.text.trim().length === 32 && !view.ui.apiBusy
              onClicked: view.ui.api("connect", client.text.trim())
            }
          }
        }
      }
    }
  }
  RowLayout {
    Layout.fillWidth: true
    visible: view.ui.connected && (!view.ui.expanded
      || (view.ui.tab === "library" && (!view.ui.historyAccess || !view.ui.playlistAccess))
      || (view.ui.tab === "search" && !view.ui.saveAccess))
    Caption {
      Layout.fillWidth: true
      wrapMode: Text.Wrap
      text: view.ui.tr(view.ui.expanded ? "upgrade_edit_access" : "upgrade_access")
    }
    Action {
      text: view.ui.tr("reconnect")
      enabled: !view.ui.apiBusy
      onClicked: view.ui.api("reconnect")
    }
  }

  RowLayout {
    visible: view.searching
    Layout.fillWidth: true
    spacing: Style.space(6)
    Entry {
      id: query
      Layout.fillWidth: true
      placeholderText: view.ui.tr("query")
      Accessible.name: view.ui.tr("query")
      maximumLength: 160
      onTextChanged: view.highlighted = -1
      onAccepted: if (text.trim()) view.ui.runSearch(text.trim())

      Keys.onPressed: event => {
        if ((event.key === Qt.Key_Down || event.key === Qt.Key_Up) && text.trim() === view.ui.searchQuery) {
          event.accepted = view.moveResult(event.key === Qt.Key_Down ? 1 : -1)
        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && view.highlighted >= 0) {
          view.activate(view.ui.catalogRows[view.highlighted], (event.modifiers & Qt.ShiftModifier) !== 0)
          event.accepted = true
        }
      }
    }
    Action {
      tone: "soft"
      iconText: "󰍉"
      tooltipText: view.ui.tr("search")
      Layout.preferredWidth: Style.space(42)
      Layout.preferredHeight: Style.space(40)
      enabled: !!query.text.trim() && !view.ui.apiBusy
      onClicked: {
        view.highlighted = -1
        view.ui.runSearch(query.text.trim())
        view.focusSearch()
      }
    }
  }

  Flow {
    id: categories
    visible: view.showRows && !view.ui.detail && (view.ui.tab === "library" || view.ui.tab === "search")
    Layout.fillWidth: true
    spacing: Style.space(3)
    Repeater {
      model: view.ui.tab === "library"
        ? [["pinned", "pinned"], ["history", "recently_played"], ["playlist", "playlists"],
           ["track", "liked_songs"], ["album", "albums"],
           ["show", "podcasts"], ["episode", "saved_episodes"]]
        : [["track", "songs"], ["album", "albums"], ["artist", "artists"], ["playlist", "playlists"],
           ["show", "podcasts"], ["episode", "episodes"]]
      Action {
        id: filter
        required property var modelData
        text: view.ui.tr(modelData[1])
        tone: "chip"
        selected: (view.ui.tab === "library" ? view.ui.libraryKind : view.ui.searchKind) === modelData[0]
        enabled: !view.ui.apiBusy
        horizontalPadding: Style.space(7)
        onClicked: {
          view.highlighted = -1
          view.ui.setFilter(modelData[0], query.text.trim())
          if (view.searching) view.focusSearch()
        }
      }
    }
  }

  RowLayout {
    visible: view.showRows && (view.ui.detail || ["queue", "devices", "picker"].includes(view.ui.tab))
    Layout.fillWidth: true
    spacing: Style.space(6)
    Action {
      iconText: "󰁍"
      tooltipText: view.ui.tr("back")
      enabled: !view.ui.apiBusy
      onClicked: {
        view.ui.backInPanel()
      }
    }
    Caption {
      Layout.fillWidth: true
      font.pixelSize: Style.font.subtitle
      font.bold: true
      text: view.ui.detail?.title ?? view.ui.tr(view.ui.tab === "queue" ? "up_next"
        : view.ui.tab === "picker" ? "add_to_playlist" : "play_on")
    }
    Action {
      visible: !!view.ui.detail && (view.ui.detail.kind === "album" || view.ui.detail.kind === "playlist")
      text: view.ui.tr("play")
      enabled: !view.ui.apiBusy
      onClicked: view.ui.playFromCatalog(view.ui.detail, false)
    }
    Action {
      visible: view.ui.detail?.kind === "playlist" && view.ui.playlistAccess
      text: view.ui.tr(view.ui.playlistEdit ? "done" : "edit_playlist")
      enabled: !view.ui.apiBusy
      onClicked: view.ui.editPlaylist()
    }
    Action {
      visible: !view.ui.detail && view.ui.tab !== "picker"
      iconText: "󰑐"
      tooltipText: view.ui.tr("refresh")
      enabled: !view.ui.apiBusy
      onClicked: view.ui.loadView()
    }
  }

  Caption {
    visible: view.showRows && view.ui.tab === "picker" && !!view.ui.pendingPlaylistItem
    Layout.fillWidth: true
    text: view.ui.pendingPlaylistItem?.title ?? ""
  }
  RowLayout {
    visible: view.showRows && view.ui.playlistAccess && (
      view.ui.tab === "picker" || (view.ui.tab === "library" && !view.ui.detail && view.ui.libraryKind === "playlist"))
    Layout.fillWidth: true
    Entry {
      id: createName
      Layout.fillWidth: true
      placeholderText: view.ui.tr("new_playlist_name")
      maximumLength: 100
      onAccepted: if (text.trim() && !view.ui.apiBusy) createButton.clicked()
    }
    Action {
      id: createButton
      text: view.ui.tr(view.ui.tab === "picker" ? "create_and_add" : "create_private")
      enabled: !!createName.text.trim() && !view.ui.apiBusy
      onClicked: {
        view.ui.api("create_playlist", createName.text.trim())
        createName.clear()
      }
    }
  }
  RowLayout {
    visible: view.showRows && view.ui.playlistEdit && !!view.ui.detail
    Layout.fillWidth: true
    Entry {
      id: renameName
      Layout.fillWidth: true
      placeholderText: view.ui.detail?.title ?? ""
      maximumLength: 100
      onAccepted: if (text.trim() && !view.ui.apiBusy) renameButton.clicked()
    }
    Action {
      id: renameButton
      text: view.ui.tr("rename")
      enabled: !!renameName.text.trim() && !view.ui.apiBusy
      onClicked: {
        view.ui.api("rename_playlist", view.ui.detail.id, renameName.text.trim())
        renameName.clear()
      }
    }
  }
  RowLayout {
    visible: view.showRows && view.ui.playlistEdit && !!view.ui.pendingRemove
    Layout.fillWidth: true
    Caption {
      Layout.fillWidth: true
      wrapMode: Text.Wrap
      text: view.ui.tr("remove_playlist_copies").arg(view.ui.pendingRemove?.title ?? "")
    }
    Action {
      text: view.ui.tr("cancel")
      enabled: !view.ui.apiBusy
      onClicked: view.ui.pendingRemove = null
    }
    Action {
      text: view.ui.tr("remove")
      enabled: !view.ui.apiBusy
      onClicked: view.ui.removePlaylistTrack(view.ui.pendingRemove)
    }
  }

  RowLayout {
    visible: view.showRows && view.ui.tab === "queue" && !!view.ui.queueCurrent
    Layout.fillWidth: true
    SpotifyCover {
      controller: view.ui
      url: parent.visible ? view.ui.queueCurrent?.image ?? "" : ""
      ink: view.ui.foreground
    }
    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.space(2)
      Caption { text: view.ui.tr("now"); color: view.ui.accent }
      Caption { Layout.fillWidth: true; text: view.ui.queueCurrent?.title ?? ""; font.bold: true }
      RowLayout {
        Layout.fillWidth: true
        spacing: Style.space(5)
        ExplicitBadge {
          visible: !!view.ui.queueCurrent?.explicit
          ink: view.ui.foreground
          paper: view.ui.cardColor
          label: view.ui.tr("explicit")
          size: Style.space(14)
        }
        Caption { Layout.fillWidth: true; text: view.ui.queueCurrent?.subtitle ?? ""; opacity: 0.7 }
      }
    }
    Action {
      text: "󰏌"
      tooltipText: view.ui.tr("open_in_spotify")
      Accessible.name: view.ui.tr("open_in_spotify")
      onClicked: view.ui.openItem(view.ui.queueCurrent)
    }
  }


  ListView {
    id: list
    Layout.fillWidth: true
    Layout.preferredHeight: Math.min(Style.space(328), Math.max(Style.space(100), view.heightBudget - Style.space(170)),
      Math.max(0, count * (Style.space(48) + spacing) - spacing))
    visible: view.showRows && count > 0
    clip: true
    cacheBuffer: 0
    spacing: Style.space(3)
    currentIndex: view.highlighted
    model: view.ui.catalogRows
    onCountChanged: if (view.highlighted >= count) view.highlighted = -1
    Controls.ScrollBar.vertical: Controls.ScrollBar {}

    delegate: Rectangle {
      id: result
      required property var modelData
      required property int index
      readonly property var item: modelData
      readonly property bool device: view.ui.tab === "devices"
      readonly property bool queued: view.ui.tab === "queue"
      readonly property bool picker: view.ui.tab === "picker"
      readonly property bool editing: view.ui.playlistEdit
      readonly property bool normal: !queued && !picker && !editing
      readonly property bool browsable: ["playlist", "album", "artist", "show"].includes(item.kind)
      readonly property bool playable: ["playlist", "album", "track", "episode"].includes(item.kind) && item.playable
      readonly property bool canQueue: ["track", "episode"].includes(item.kind) && item.playable
      readonly property bool primary: (normal && (playable || browsable)) || (picker && !!view.ui.pendingPlaylistItem)
        || (queued && item.playable)
        || (device && !item.active && !item.restricted)
      width: list.width - Style.space(8)
      height: Style.space(48)
      radius: Style.space(5)
      color: view.highlighted === index ? Qt.alpha(view.ui.accent, 0.16)
        : rowHover.hovered ? Qt.alpha(view.ui.foreground, 0.10) : Qt.alpha(view.ui.foreground, 0.032)

      HoverHandler { id: rowHover }

      RowLayout {
        anchors.fill: parent
        anchors.margins: Style.space(5)
        spacing: Style.space(5)
        Item {
          Layout.fillWidth: true
          Layout.fillHeight: true
          Accessible.role: result.primary ? Accessible.Button : Accessible.StaticText
          Accessible.name: result.item.title
          Accessible.onPressAction: {
            if (!result.primary) return
            if (result.queued) view.ui.skipTo(result.index)
            else view.activate(result.item, false)
          }

          HoverHandler {
            enabled: result.primary
            cursorShape: Qt.PointingHandCursor
          }
          TapHandler {
            enabled: result.primary
            onTapped: result.queued ? view.ui.skipTo(result.index) : view.activate(result.item, false)
          }

          RowLayout {
            anchors.fill: parent
            spacing: Style.space(9)
            SpotifyCover {
              controller: view.ui
              visible: !result.device
              // Spotify lists an album's tracks without artwork; they share the album's.
              url: result.item.image || (view.ui.detail?.kind === "album" ? view.ui.detail.image ?? "" : "")
              ink: view.ui.foreground
            }
            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(2)
              Caption {
                Layout.fillWidth: true
                text: result.item.title
                font.bold: true
                font.pixelSize: Style.font.body
              }
              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(5)
                visible: subtitle.text !== "" || !!result.item.explicit || showAlbum

                ExplicitBadge {
                  visible: !!result.item.explicit
                  ink: view.ui.foreground
                  paper: view.ui.cardColor
                  label: view.ui.tr("explicit")
                  size: Style.space(14)
                }
                // Artists and album shorten separately, so a long artist list
                // can't hide the album that tells versions of a song apart.
                readonly property bool showAlbum: !!result.item.album && view.ui.detail?.kind !== "album"
                Caption {
                  id: subtitle
                  Layout.fillWidth: !parent.showAlbum
                  Layout.preferredWidth: parent.showAlbum ? Math.min(implicitWidth, parent.width * 0.55) : -1
                  text: result.item.subtitle
                  opacity: 0.68
                }
                Caption {
                  visible: parent.showAlbum
                  Layout.fillWidth: true
                  Layout.minimumWidth: parent.width * 0.4
                  text: view.ui.tr("album_after_credit").arg(result.item.album ?? "")
                  opacity: 0.5
                }
              }
            }
          }
        }

        Action {
          visible: result.device
          text: view.ui.tr(result.item.active ? "active" : "select_device")
          enabled: !result.item.restricted && !result.item.active && !view.ui.apiBusy
          onClicked: view.ui.api("transfer", result.item.id)
        }
        Action {
          visible: result.playable && result.normal
          iconText: "󰐊"
          tooltipText: view.ui.tr(result.item.resume ? "resume" : "play")
          enabled: !view.ui.apiBusy
          onClicked: view.ui.playFromCatalog(result.item, true)
        }
        Action {
          visible: result.normal && result.browsable && !result.playable
          iconText: "󰅂"
          tooltipText: view.ui.tr("browse")
          enabled: !view.ui.apiBusy
          onClicked: view.ui.browseItem(result.item)
        }
        Action {
          visible: result.canQueue && result.normal
          iconText: "󰝖"
          tooltipText: view.ui.tr("add_to_queue")
          enabled: !view.ui.apiBusy
          onClicked: view.ui.api("enqueue", result.item.kind, result.item.id)
        }
        Action {
          id: moreButton
          visible: result.normal && !!result.item.url
          iconText: "󰇙"
          tooltipText: actions.opened ? "" : view.ui.tr("track_actions")
          Accessible.name: view.ui.tr("track_actions")
          enabled: !view.ui.apiBusy
          onClicked: view.openActions(result.item, moreButton)
        }
        Action {
          visible: result.picker && !!view.ui.pendingPlaylistItem
          text: view.ui.tr("add")
          enabled: !view.ui.apiBusy
          onClicked: {
            const item = view.ui.pendingPlaylistItem
            view.ui.api("playlist_add", result.item.id, item.kind, item.id)
          }
        }
        Action {
          visible: result.editing && result.item.playlistIndex !== undefined
          iconText: "󰁝"
          tooltipText: view.ui.tr("move_up")
          Accessible.name: view.ui.tr("move_up")
          enabled: !view.ui.apiBusy && !!view.ui.playlistSnapshot && result.item.playlistIndex > 0
          onClicked: view.ui.movePlaylistTrack(result.item, "up")
        }
        Action {
          visible: result.editing && result.item.playlistIndex !== undefined
          iconText: "󰁅"
          tooltipText: view.ui.tr("move_down")
          Accessible.name: view.ui.tr("move_down")
          enabled: !view.ui.apiBusy && !!view.ui.playlistSnapshot && result.item.playlistIndex < view.ui.playlistTotal - 1
          onClicked: view.ui.movePlaylistTrack(result.item, "down")
        }
        Action {
          visible: result.editing && ["track", "episode"].includes(result.item.kind)
          iconText: "󰆴"
          tooltipText: view.ui.tr("remove")
          Accessible.name: view.ui.tr("remove")
          enabled: !view.ui.apiBusy && !!view.ui.playlistSnapshot
          onClicked: view.ui.pendingRemove = result.item
        }
        Action {
          visible: !!result.item.url && (result.queued || result.editing)
          text: "󰏌"
          tooltipText: view.ui.tr("open_in_spotify")
          Accessible.name: view.ui.tr("open_in_spotify")
          onClicked: view.ui.openItem(result.item)
        }
      }
    }
  }

  Controls.Popup {
    id: actions
    parent: view
    modal: false
    focus: true
    x: Math.max(0, view.width - width - Style.space(6))
    width: Style.space(178)
    padding: Style.space(5)
    margins: Style.space(7)
    closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
    readonly property var item: view.contextItem
    readonly property bool pinnable: ["playlist", "album", "episode"].includes(item?.kind) && view.ui.expanded
    background: Rectangle {
      radius: Style.space(8)
      color: Qt.tint(view.ui.surface, Qt.alpha(view.ui.foreground, 0.09))
      border.color: Qt.alpha(view.ui.foreground, 0.25)
    }
    contentItem: ColumnLayout {
      spacing: Style.space(2)
      Action {
        visible: ["album", "playlist"].includes(actions.item?.kind)
        Layout.fillWidth: true
        leftAlign: true
        text: view.ui.tr("browse")
        onClicked: { actions.close(); view.ui.browseItem(actions.item) }
      }
      Action {
        visible: ["track", "episode"].includes(actions.item?.kind) && !!actions.item?.playable
        Layout.fillWidth: true
        leftAlign: true
        text: view.ui.tr("add_to_playlist")
        onClicked: { actions.close(); view.ui.choosePlaylist(actions.item) }
      }
      Action {
        visible: actions.pinnable
        Layout.fillWidth: true
        leftAlign: true
        text: view.ui.tr(view.ui.isPinned(actions.item?.kind, actions.item?.id) ? "unpin" : "pin")
        onClicked: {
          const item = actions.item
          actions.close()
          view.ui.api("pin", item.kind, item.id, item.title, item.image)
        }
      }
      Action {
        Layout.fillWidth: true
        leftAlign: true
        text: view.ui.tr("open_in_spotify")
        onClicked: { actions.close(); view.ui.openItem(actions.item) }
      }
    }
  }

  Caption {
    Layout.fillWidth: true
    visible: text !== "" && (!view.ui.apiBusy || list.count === 0)
    wrapMode: Text.Wrap
    text: {
      if (view.ui.apiBusy) return view.ui.tr(view.ui.apiAction === "connect" || view.ui.apiAction === "reconnect"
        ? "finish_browser" : "loading")
      if (view.ui.catalogStatus) return view.ui.statusText(view.ui.catalogStatus)
      return view.ui.notice ? view.ui.tr(view.ui.notice) : ""
    }
  }
  Action {
    visible: view.ui.apiBusy && (view.ui.apiAction === "connect" || view.ui.apiAction === "reconnect")
    text: view.ui.tr("cancel")
    onClicked: view.ui.cancelSignIn()
  }

  RowLayout {
    visible: view.searching && view.confirmDisconnect
    Layout.fillWidth: true
    Caption {
      Layout.fillWidth: true
      wrapMode: Text.Wrap
      text: view.ui.tr("disconnect_confirm")
    }
    // Cancel sits at the right, under the pointer that clicked the small
    // Disconnect icon, so a double click can't confirm by accident.
    Action {
      text: view.ui.tr("disconnect")
      enabled: !view.ui.apiBusy
      onClicked: {
        view.confirmDisconnect = false
        view.ui.api("disconnect")
      }
    }
    Action {
      text: view.ui.tr("cancel")
      onClicked: view.confirmDisconnect = false
    }
  }


  RowLayout {
    visible: view.showRows && (view.ui.nextOffset > 0 || view.searching || list.count > 0)
    spacing: Style.space(4)
    Layout.fillWidth: true
    Action {
      visible: view.ui.nextOffset > 0
      text: view.ui.tr("more")
      enabled: !view.ui.apiBusy
      onClicked: view.ui.loadMore()
    }
    Item { Layout.fillWidth: true }
    Caption {
      visible: list.count > 0 && !["devices", "picker"].includes(view.ui.tab) && !view.ui.playlistEdit
      opacity: 0.58
      text: view.ui.tr("search_keys")
    }
    Action {
      visible: view.searching
      iconText: "󰍃"
      tooltipText: view.ui.tr("disconnect")
      enabled: !view.ui.apiBusy && !view.confirmDisconnect
      onClicked: view.confirmDisconnect = true
    }
  }
}
