import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "TaskbarModel.js" as Model

// A taskbar for the bar, modelled on Omarchy's dock: pinned apps, then running
// apps, one button per app. Left click focuses the app's window (cycling
// through several) or launches it; middle click opens a new one. Settings
// (inline in its shell.json entry): `pinned`, a list of desktop ids.
BarWidget {
  id: root
  moduleName: "rem.taskbar"

  implicitWidth: row.implicitWidth
  implicitHeight: row.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property var pinned: Model.pinnedIds(root.setting("pinned", Model.DEFAULT_PINNED))
  // A square slot across the bar, and an icon that fills most of it.
  readonly property int slotSize: root.barSize
  readonly property int iconSize: Math.round(root.barSize * 0.625)
  readonly property color foreground: root.bar ? root.bar.barForeground : Commons.Color.foreground
  // The edge the running marks sit on: the one away from the screen edge.
  readonly property string position: root.bar ? root.bar.position : "top"

  // Entries that can claim a terminal app's or a web app's window.
  readonly property var terminalEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      if (entry.runInTerminal || String(entry.execString || "").indexOf("--app-id=") >= 0)
        out.push({ id: entry.id, execString: entry.execString, command: entry.command, runInTerminal: entry.runInTerminal })
    }
    return out
  }
  readonly property var webAppEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (var i = 0; i < values.length; i++) {
      if (String(values[i].startupClass || "").indexOf("chrome-") === 0)
        out.push({ id: values[i].id, startupClass: values[i].startupClass })
    }
    return out
  }

  function entryForAppId(appId) {
    var entry = DesktopEntries.heuristicLookup(appId)
    // A hidden entry named after the app id (a URL handler, as T3 Code
    // writes) yields to a visible one that names the window's class.
    if (entry && entry.noDisplay) {
      var values = DesktopEntries.applications.values
      for (var i = 0; i < values.length; i++) {
        if (!values[i].noDisplay && values[i].startupClass === appId) return values[i]
      }
    }
    if (entry) return entry
    var id = Model.claimingEntryId(appId, root.terminalEntries) || Model.webAppEntryId(appId, root.webAppEntries)
    return id ? DesktopEntries.byId(id) : null
  }

  // Pinned apps that are not installed are left out until they are.
  readonly property var items: {
    var appsRevision = DesktopEntries.applications.values.length
    var pinned = root.pinned.filter(function(id) { return !!DesktopEntries.byId(id) })

    var windows = []
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i].wayland
      if (!toplevel || !toplevel.appId) continue
      var workspace = toplevels[i].workspace
      var minimized = !!workspace && Model.isMinimizedWorkspace(workspace.name)
      // A dialog belongs to its parent's window.
      if (toplevel.parent && !minimized) continue
      var entry = root.entryForAppId(toplevel.appId)
      windows.push({
        key: entry ? Model.standInKey(entry.id, entry.categories, pinned) : toplevel.appId,
        hasEntry: !!entry && !entry.noDisplay,
        workspaceId: workspace ? workspace.id : -1,
        minimized: minimized,
        address: toplevels[i].address,
        toplevel: toplevel
      })
    }
    return Model.buildItems(pinned, windows)
  }

  function iconFor(item) {
    var entry = DesktopEntries.byId(item.key)
    var candidates = Model.iconCandidates(entry ? entry.icon : "", item.key)
    for (var i = 0; i < candidates.length; i++) {
      var themed = Quickshell.iconPath(candidates[i], true)
      if (themed.length > 0) return themed
    }
    return Quickshell.iconPath("application-x-executable", true)
  }

  function nameFor(item) {
    var entry = DesktopEntries.byId(item.key)
    return entry && entry.name ? entry.name : item.key
  }

  function launch(item) {
    var entry = DesktopEntries.byId(item.key)
    if (!entry) return
    // A terminal app goes through Omarchy's TUI launcher, as the dock does
    // (shell/services/AppLibrary.qml launch()).
    if (entry.runInTerminal) {
      var command = (entry.command || []).filter(function(word) { return !/^%[a-zA-Z]$/.test(String(word)) })
      if (command.length > 0) Util.execArgv(["omarchy-launch-tui"].concat(command))
      return
    }
    Util.execArgv(["uwsm-app", "--", "gtk-launch", "--", entry.id + ".desktop"])
  }

  function activate(item) {
    var monitor = Hyprland.focusedMonitor
    var workspaceId = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
    var index = Model.pickWindow(item.windows.map(function(window) {
      return { workspaceId: window.workspaceId, minimized: window.minimized, activated: window.toplevel.activated }
    }), workspaceId)
    if (index < 0) root.launch(item)
    else root.bringForward(item.windows[index], workspaceId)
  }

  // Focuses a window and raises it; a minimized one first comes back to the
  // workspace in front of the user.
  function bringForward(window, workspaceId) {
    var address = Model.windowAddress(window.address)
    if (!address) {
      window.toplevel.activate()
      return
    }
    var target = "window = \"address:" + address + "\""
    if (window.minimized && workspaceId >= 1)
      Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + workspaceId + "\", " + target + " })")
    Hyprland.dispatch("hl.dsp.focus({ " + target + " })")
    Hyprland.dispatch("hl.dsp.window.alter_zorder({ mode = \"top\", " + target + " })")
  }

  Grid {
    id: row
    anchors.centerIn: parent
    columns: root.vertical ? 1 : Math.max(1, root.items.length)

    Repeater {
      model: root.items

      // WidgetButton gives the bar's hover, tooltip and press feedback, and
      // registers the slot with the bar, which forwards the clicks it takes.
      delegate: WidgetButton {
        id: button
        required property var modelData
        readonly property bool running: modelData.windows.length > 0
        readonly property bool focused: modelData.windows.some(function(window) { return window.toplevel.activated })

        bar: root.bar
        hasVisualContent: true
        labelVisible: false
        fixedWidth: root.slotSize
        fixedHeight: root.slotSize
        tooltipText: modelData.windows.length > 1
          ? strings.tn("tooltip.windows", modelData.windows.length).arg(root.nameFor(modelData)).arg(Commons.I18n.formatNumber(modelData.windows.length))
          : root.nameFor(modelData)
        onPressed: function(mouseButton) {
          if (mouseButton === Qt.MiddleButton) root.launch(modelData)
          else if (mouseButton === Qt.LeftButton) root.activate(modelData)
        }

        IconImage {
          anchors.centerIn: parent
          implicitSize: root.iconSize
          source: root.iconFor(button.modelData)
          asynchronous: true
          scale: button.pressScale
          opacity: button.running ? 1 : 0.75
        }

        // The running mark: a dot, widened for the focused app.
        Rectangle {
          readonly property real length: button.focused ? root.iconSize * 0.6 : 4
          readonly property bool alongBar: !root.vertical
          visible: button.running
          width: alongBar ? length : 2
          height: alongBar ? 2 : length
          radius: 1
          color: button.focused ? Commons.Color.accent : root.foreground
          opacity: button.focused ? 1 : 0.6
          x: root.position === "left" ? parent.width - width - 1
            : root.position === "right" ? 1
            : (parent.width - width) / 2
          y: root.position === "top" ? parent.height - height - 1
            : root.position === "bottom" ? 1
            : (parent.height - height) / 2

          Behavior on width { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
          Behavior on height { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        }
      }
    }
  }
}
