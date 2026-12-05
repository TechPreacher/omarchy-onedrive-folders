import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Lists the root folders of the OneDrive account and stages which ones sync
// locally. The onedrive-folders helper beside this file does the work.
Panel {
  id: root
  moduleName: "techpreacher.onedrive-folders"
  ipcTarget: "techpreacher.onedrive-folders"

  readonly property string helper: Qt.resolvedUrl("onedrive-folders").toString().replace(/^file:\/\//, "")
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  property var folders: []       // [{name, synced}] as the helper reports them
  property var staged: ({})      // name -> wanted state, only for rows that differ
  property bool loading: false
  property bool busy: false      // a sync or an apply is running
  property bool armed: false     // Apply was pressed once and deletes need a second press
  property string error: ""
  property int rowIndex: 0       // folders.length is the Apply button
  property bool cursorActive: false

  readonly property var toAdd: folders.filter(function(f) { return !f.synced && staged[f.name] === true }).map(function(f) { return f.name })
  readonly property var toRemove: folders.filter(function(f) { return f.synced && staged[f.name] === false }).map(function(f) { return f.name })
  readonly property bool dirty: toAdd.length + toRemove.length > 0
  readonly property int syncedCount: folders.filter(function(f) { return f.synced }).length
  // An empty sync_list would make the client download the whole account.
  readonly property bool wouldEmpty: syncedCount - toRemove.length + toAdd.length < 1
  readonly property bool locked: busy || applyProc.running

  function wanted(folder) { return staged[folder.name] === undefined ? folder.synced : staged[folder.name] }

  function toggleFolder(folder) {
    if (locked) return
    var next = Object.assign({}, staged)
    if (next[folder.name] === undefined) next[folder.name] = !folder.synced
    else delete next[folder.name]
    staged = next
    armed = false
  }

  function refresh() {
    if (listProc.running) return
    loading = true
    listProc.running = true
  }

  function apply() {
    if (!dirty || locked || wouldEmpty) return
    if (toRemove.length > 0 && !armed) { armed = true; return }
    var args = [helper, "apply"]
    toAdd.forEach(function(n) { args.push("--add", n) })
    toRemove.forEach(function(n) { args.push("--remove", n) })
    armed = false
    error = ""
    applyProc.command = args
    applyProc.running = true
  }

  function moveCursor(dy) {
    cursorActive = true
    rowIndex = Math.max(0, Math.min(folders.length - (dirty ? 0 : 1), rowIndex + dy))
    var flick = panel.loadedContent ? panel.loadedContent.flick : null
    var rows = panel.loadedContent ? panel.loadedContent.rows : null
    var item = rows && rowIndex < folders.length ? rows.children[rowIndex] : null
    if (!flick) return
    // Apply sits above the list, so its cursor stop scrolls back to the top.
    if (!item) { flick.contentY = 0; return }
    var top = rows.y + item.y
    if (top < flick.contentY) flick.contentY = top
    else if (top + item.height > flick.contentY + flick.height) flick.contentY = top + item.height - flick.height
  }

  function activateCursor() {
    if (rowIndex < folders.length) toggleFolder(folders[rowIndex])
    else apply()
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: if (opened) {
    cursorActive = false
    armed = false
    refresh()
    Qt.callLater(function() { if (panel.loadedContent) panel.loadedContent.forceActiveFocus() })
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: listProc
    command: [root.helper, "list"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var data = null
        try { data = JSON.parse(text) } catch (e) {}
        if (!data || !Array.isArray(data.folders)) return
        root.folders = data.folders.slice(0, 1000)
        root.busy = data.busy === true
        root.error = String(data.error || "")
        if (root.busy) root.staged = ({})
      }
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (String(text).trim() !== "") root.error = String(text).trim().slice(0, 500)
    }
    onExited: root.loading = false
  }

  Process {
    id: applyProc
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (String(text).trim() !== "") root.error = String(text).trim().slice(0, 500)
    }
    onExited: function(exitCode) {
      if (exitCode === 0) { root.busy = true; root.staged = ({}) }
      root.refresh()
    }
  }

  // Not a background refresh: it only runs while the panel is open and a sync is in flight.
  Timer {
    interval: 5000
    repeat: true
    running: root.opened && root.busy
    onTriggered: root.refresh()
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰅟"
    onPressed: root.toggle()
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(360))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(560))

    content: PanelKeyCatcher {
      property alias flick: flick
      property alias rows: rows
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onMoveRequested: function(dx, dy) { if (dy !== 0) root.moveCursor(root.cursorActive ? dy : 0) }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) { if (t === "r" || t === "R") root.refresh() }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: flick.width
          spacing: Style.space(12)

          PanelHero {
            width: parent.width
            title: strings.t("title")
            meta: root.folders.length === 0 && root.loading
              ? strings.t("loading")
              : strings.tn("synced", root.syncedCount).arg(Commons.I18n.formatNumber(root.syncedCount)).arg(Commons.I18n.formatNumber(root.folders.length))
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconComponent: Component {
              Text {
                textFormat: Text.PlainText
                text: "󰅟"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
              }
            }
            trailingControl: Component {
              PanelActionButton {
                iconText: "󰑐"
                tooltipText: strings.t("refresh")
                foreground: root.foreground
                fontFamily: root.fontFamily
                enabled: !root.loading
                onClicked: root.refresh()
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            visible: text !== ""
            width: parent.width
            text: root.error !== "" ? root.error : root.locked ? strings.t("syncing") : root.wouldEmpty ? strings.t("keepOne") : ""
            color: root.error !== "" ? root.urgent : root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          Button {
            visible: root.dirty
            width: parent.width
            text: root.armed ? strings.tn("confirm", root.toRemove.length).arg(Commons.I18n.formatNumber(root.toRemove.length)) : strings.t("apply")
            enabled: !root.locked && !root.wouldEmpty
            hasCursor: root.cursorActive && root.rowIndex === root.folders.length
            foreground: root.armed ? root.urgent : root.foreground
            fontFamily: root.fontFamily
            onClicked: root.apply()
          }

          Column {
            id: rows
            width: parent.width
            spacing: Style.space(2)

            Repeater {
              model: root.folders
              FolderRow {
                required property var modelData
                required property int index
                width: rows.width
                folder: modelData
                row: index
              }
            }
          }

        }
      }
    }
  }

  component FolderRow: CursorSurface {
    id: folderRow
    property var folder: null
    property int row: 0
    readonly property bool on: folder ? root.wanted(folder) : false
    readonly property bool changed: folder ? on !== folder.synced : false

    hasCursor: root.cursorActive && root.rowIndex === row
    foreground: root.foreground
    opacity: root.locked ? 0.6 : 1
    implicitHeight: rowLayout.implicitHeight + Style.spacing.rowPaddingX

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: root.locked ? Qt.ArrowCursor : Qt.PointingHandCursor
      onEntered: { root.cursorActive = true; root.rowIndex = folderRow.row }
      onClicked: root.toggleFolder(folderRow.folder)
    }

    RowLayout {
      id: rowLayout
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(8)

      Text {
        textFormat: Text.PlainText
        text: folderRow.on ? "󰄲" : "󰄱"
        color: folderRow.on ? root.foreground : root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
      }

      Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        text: folderRow.folder ? folderRow.folder.name : ""
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }

      Text {
        textFormat: Text.PlainText
        visible: folderRow.changed
        text: folderRow.on ? strings.t("willSync") : strings.t("willRemove")
        color: folderRow.on ? root.dim : root.urgent
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }
}
