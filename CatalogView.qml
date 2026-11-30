pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Ui as Ui

ColumnLayout {
  id: view
  required property var controller
  required property real heightBudget
  readonly property var ui: controller
  readonly property bool showRows: visible && ui.connected && (ui.expanded || ui.tab === "search")

  spacing: Style.space(8)

  component Caption: Text {
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: view.ui.foreground
    font.family: view.ui.bar?.fontFamily ?? Style.font.family
    font.pixelSize: Style.font.caption
  }
  component Action: Ui.Button {
    focusable: true
  }
  component Entry: Controls.TextField {
    color: view.ui.foreground
    placeholderTextColor: Qt.alpha(view.ui.foreground, 0.65)
    font.family: view.ui.bar?.fontFamily ?? Style.font.family
    font.pixelSize: Style.font.body
    implicitHeight: Style.space(36)
    background: Rectangle {
      radius: Style.space(6)
      color: Qt.alpha(view.ui.foreground, 0.07)
      border.color: parent.activeFocus ? view.ui.accent : Qt.alpha(view.ui.foreground, 0.2)
    }
  }

  Caption {
    Layout.fillWidth: true
    visible: !view.ui.connected
    wrapMode: Text.Wrap
    text: view.ui.tr("search_setup")
  }
  RowLayout {
    Layout.fillWidth: true
    visible: !view.ui.connected
    Entry {
      id: client
      Layout.fillWidth: true
      placeholderText: view.ui.tr("client_id")
      maximumLength: 32
      onAccepted: if (text.length === 32) view.ui.api("connect", text.trim())
    }
    Action {
      text: view.ui.tr("sign_in")
      accent: view.ui.accent
      selected: true
      enabled: client.text.length === 32 && !view.ui.apiBusy
      onClicked: view.ui.api("connect", client.text.trim())
    }
  }
  RowLayout {
    visible: !view.ui.connected
    Layout.fillWidth: true
    Action {
      text: view.ui.tr("developer_dashboard")
      onClicked: Quickshell.execDetached(["xdg-open", "https://developer.spotify.com/dashboard"])
    }
    Caption {
      Layout.fillWidth: true
      text: view.ui.tr("callback").arg(view.ui.redirect)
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
    visible: view.showRows && view.ui.tab === "search" && !view.ui.detail
    Layout.fillWidth: true
    Entry {
      id: query
      Layout.fillWidth: true
      placeholderText: view.ui.tr("query")
      maximumLength: 160
      onAccepted: if (text.trim()) view.ui.runSearch(text.trim())
    }
    Action {
      text: view.ui.tr("search")
      selected: true
      accent: view.ui.accent
      enabled: !!query.text.trim() && !view.ui.apiBusy
      onClicked: view.ui.runSearch(query.text.trim())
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
        selected: (view.ui.tab === "library" ? view.ui.libraryKind : view.ui.searchKind) === modelData[0]
        enabled: !view.ui.apiBusy
        horizontalPadding: Style.space(7)
        onClicked: view.ui.setFilter(modelData[0], query.text.trim())
      }
    }
  }

  RowLayout {
    visible: view.showRows && (view.ui.detail || ["queue", "devices", "picker"].includes(view.ui.tab))
    Layout.fillWidth: true
    spacing: Style.space(6)
    Action {
      visible: !!view.ui.detail || view.ui.tab === "picker"
      text: view.ui.tr("back")
      enabled: !view.ui.apiBusy
      onClicked: {
        if (view.ui.tab === "picker") view.ui.selectTab(view.ui.pickerReturn)
        else view.ui.goBack()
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
      text: view.ui.tr("refresh")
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
      Caption { Layout.fillWidth: true; text: view.ui.queueCurrent?.subtitle ?? ""; opacity: 0.7 }
    }
    Action {
      text: "󰏌"
      Accessible.name: view.ui.tr("open_in_spotify")
      onClicked: view.ui.openItem(view.ui.queueCurrent)
    }
  }

  Caption {
    Layout.fillWidth: true
    visible: text !== ""
    wrapMode: Text.Wrap
    text: {
      if (view.ui.apiBusy) return view.ui.tr(view.ui.apiAction === "connect" || view.ui.apiAction === "reconnect"
        ? "finish_browser" : "loading")
      if (view.ui.catalogStatus) return view.ui.tr(view.ui.catalogStatus)
      return view.ui.notice ? view.ui.tr(view.ui.notice) : ""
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
    spacing: Style.space(4)
    model: view.ui.catalogRows
    Controls.ScrollBar.vertical: Controls.ScrollBar {}

    delegate: Rectangle {
      id: result
      required property var modelData
      readonly property var item: modelData
      readonly property bool device: view.ui.tab === "devices"
      readonly property bool queued: view.ui.tab === "queue"
      readonly property bool picker: view.ui.tab === "picker"
      readonly property bool editing: view.ui.playlistEdit
      readonly property bool normal: !queued && !picker && !editing
      readonly property bool browsable: ["playlist", "album", "artist", "show"].includes(item.kind)
      readonly property bool playable: ["playlist", "album", "track", "episode"].includes(item.kind) && item.playable
      readonly property bool canQueue: ["track", "episode"].includes(item.kind) && item.playable
      width: list.width - Style.space(8)
      height: Style.space(48)
      radius: Style.space(5)
      color: Qt.alpha(view.ui.foreground, 0.07)

      RowLayout {
        anchors.fill: parent
        anchors.margins: Style.space(5)
        spacing: Style.space(5)
        SpotifyCover {
          controller: view.ui
          visible: !result.device
          url: result.item.image ?? ""
          ink: view.ui.foreground
        }
        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.space(2)
          Caption { Layout.fillWidth: true; text: result.item.title; font.bold: true; font.pixelSize: Style.font.body }
          Caption { Layout.fillWidth: true; text: result.item.subtitle; visible: text !== ""; opacity: 0.7 }
        }
        Action {
          visible: result.device
          text: view.ui.tr(result.item.active ? "active" : "select_device")
          enabled: !result.item.restricted && !result.item.active && !view.ui.apiBusy
          onClicked: view.ui.api("transfer", result.item.id)
        }
        Action {
          visible: result.browsable && result.normal
          text: view.ui.tr("browse")
          enabled: !view.ui.apiBusy
          onClicked: view.ui.browseItem(result.item)
        }
        Action {
          visible: result.playable && result.normal
          text: view.ui.tr(result.item.resume ? "resume" : "play")
          enabled: !view.ui.apiBusy
          onClicked: view.ui.playFromCatalog(result.item, true)
        }
        Action {
          visible: result.canQueue && result.normal
          text: "+"
          Accessible.name: view.ui.tr("add_to_queue")
          enabled: !view.ui.apiBusy
          onClicked: view.ui.api("enqueue", result.item.kind, result.item.id)
        }
        Action {
          visible: ["playlist", "episode"].includes(result.item.kind) && view.ui.expanded && !result.picker && !result.editing
          iconText: view.ui.isPinned(result.item.kind, result.item.id) ? "󰐃" : "󰤱"
          tooltipText: view.ui.tr(view.ui.isPinned(result.item.kind, result.item.id) ? "unpin" : "pin")
          Accessible.name: view.ui.tr(view.ui.isPinned(result.item.kind, result.item.id) ? "unpin" : "pin")
          enabled: !view.ui.apiBusy
          onClicked: view.ui.api("pin", result.item.kind, result.item.id, result.item.title, result.item.image)
        }
        Action {
          visible: result.normal && result.canQueue
          iconText: "󰲹"
          tooltipText: view.ui.tr("add_to_playlist")
          Accessible.name: view.ui.tr("add_to_playlist")
          enabled: !view.ui.apiBusy
          onClicked: view.ui.choosePlaylist(result.item)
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
          visible: !!result.item.url && !result.picker
          text: "󰏌"
          Accessible.name: view.ui.tr("open_in_spotify")
          onClicked: view.ui.openItem(result.item)
        }
      }
    }
  }

  RowLayout {
    visible: view.showRows && (view.ui.nextOffset > 0 || view.ui.tab === "search")
    Layout.fillWidth: true
    Action {
      visible: view.ui.nextOffset > 0
      text: view.ui.tr("more")
      enabled: !view.ui.apiBusy
      onClicked: view.ui.loadMore()
    }
    Item { Layout.fillWidth: true }
    Action {
      visible: view.ui.tab === "search"
      text: view.ui.tr("disconnect")
      enabled: !view.ui.apiBusy
      onClicked: view.ui.api("disconnect")
    }
  }
}
