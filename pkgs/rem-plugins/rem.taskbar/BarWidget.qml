import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "TaskbarModel.js" as Model

// A taskbar for the bar, modelled on Omarchy's dock: the dock's apps button,
// then the open apps, one button per app. Left click focuses the app's window
// (cycling through several); middle click opens a new one. The focused app
// shows its name beside its icon. Apps whose windows all float come after the
// tiled ones, past a thin line, and minimized apps last. An app with no window
// on screen right now is dimmed, unless it is focused. Setting (inline in its
// shell.json entry): `maxLabelWidth`, the widest that name gets.
BarWidget {
  id: root
  moduleName: "rem.taskbar"

  implicitWidth: row.implicitWidth
  implicitHeight: row.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // A square slot across the bar, and an icon that fills most of it.
  readonly property int slotSize: root.barSize
  readonly property int iconSize: Math.round(root.barSize * 0.625)
  // The focused app's name, cut short past this width (setting `maxLabelWidth`).
  readonly property int maxLabelWidth: Number(root.setting("maxLabelWidth", Style.space(160)))
  readonly property real labelPadding: Style.space(8)
  // How much a hovered icon grows, as on the dock.
  readonly property real hoverScale: 1.15
  readonly property color foreground: root.bar ? root.bar.barForeground : Commons.Color.foreground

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

  // This bar's monitor, as omarchy.workspaces finds it; the look preview,
  // with no window, shows every monitor's apps.
  readonly property var monitor: {
    var window = root.QsWindow.window
    var screen = window ? window.screen : null
    return screen ? Hyprland.monitorFor(screen) : null
  }
  readonly property string monitorName: root.monitor ? root.monitor.name : ""

  // A monitor's active workspace and area, for Model.isOnScreen.
  function screenOf(monitor) {
    var area = Model.monitorArea({
      x: monitor.x, y: monitor.y, width: monitor.width, height: monitor.height,
      scale: monitor.scale, transform: (monitor.lastIpcObject || {}).transform
    })
    area.workspaceId = monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
    return area
  }

  // The apps on this bar (Model.buildItems), filled by rebuild(). Not a
  // binding of its own: one Hyprland.refreshToplevels() changes every
  // toplevel's lastIpcObject (focusHistoryID) one after another, which would
  // run the whole build again for each window.
  property var items: []

  // Reads every input of rebuild() and asks for one rebuild once the current
  // burst of changes is over (Qt.callLater runs a function once however often
  // it is asked before it runs).
  readonly property int inputs: {
    var values = DesktopEntries.applications.values
    var terminal = root.terminalEntries
    var webApps = root.webAppEntries
    var focused = Hyprland.focusedMonitor
    var name = root.monitorName
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var wayland = toplevels[i].wayland
      if (wayland) { wayland.appId; wayland.parent }
      var workspace = toplevels[i].workspace
      if (workspace) { workspace.id; workspace.name; workspace.monitor }
      toplevels[i].monitor
      toplevels[i].address
      toplevels[i].lastIpcObject
    }
    var monitors = Hyprland.monitors.values
    for (var j = 0; j < monitors.length; j++) {
      var m = monitors[j]
      m.name; m.x; m.y; m.width; m.height; m.scale; m.lastIpcObject; m.activeWorkspace
      if (m.activeWorkspace) m.activeWorkspace.id
    }
    Qt.callLater(root.rebuild)
    return toplevels.length
  }

  function rebuild() {
    var focusedMonitor = Hyprland.focusedMonitor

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
      // A window is on its workspace's monitor; a minimized one, on the
      // monitor Hyprland last had it on, else the focused one.
      var monitor = !minimized && workspace && workspace.monitor ? workspace.monitor
        : toplevels[i].monitor || focusedMonitor
      var ipc = toplevels[i].lastIpcObject || {}
      var at = ipc.at || []
      var size = ipc.size || []
      var window = {
        key: entry ? entry.id : toplevel.appId,
        hasEntry: !!entry && !entry.noDisplay,
        monitorName: monitor ? monitor.name : "",
        workspaceId: workspace ? workspace.id : -1,
        minimized: minimized,
        floating: ipc.floating === true,
        x: at[0] || 0,
        y: at[1] || 0,
        width: size[0] || 0,
        height: size[1] || 0,
        address: toplevels[i].address,
        toplevel: toplevel
      }
      window.onScreen = !minimized && !!monitor && Model.isOnScreen(window, root.screenOf(monitor))
      windows.push(window)
    }
    root.items = Model.buildItems(windows, root.monitorName)
  }

  // Window positions (lastIpcObject.at) are only read again when asked for.
  // Hyprland reports windows opening, closing, moving between workspaces,
  // floating and focus; a column moved within its workspace (layoutmsg
  // swapcol) sends no event at all, so rem's Super+Shift+Left/Right binding
  // calls `omarchy-shell -q rem.taskbar refresh` (home/hyprland/hyprland.lua).
  // A window dragged with the mouse inside its workspace is reordered on the
  // next of these events. Whether a window is on screen is read from the same
  // positions, and from each monitor's active workspace, which follows at once.
  // Known limit: scrolling the view of the scrolling layout without moving
  // focus (a mouse gesture, say) sends no event either, so an app scrolled in
  // or out that way keeps its dimming until the next event.
  readonly property var refreshEvents: ["openwindow", "closewindow", "movewindowv2", "changefloatingmode", "activewindowv2"]

  Timer {
    id: refreshTimer
    interval: 50
    onTriggered: Hyprland.refreshToplevels()
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event && root.refreshEvents.indexOf(String(event.name)) >= 0) refreshTimer.restart()
    }
  }

  // refreshToplevels updates every bar at once, so one call does.
  ShellIpc {
    target: "rem.taskbar"
    function refresh(): void { Hyprland.refreshToplevels() }
  }

  readonly property var itemsByKey: {
    var map = {}
    for (var i = 0; i < root.items.length; i++) map[root.items[i].key] = root.items[i]
    return map
  }

  // One row per app, kept in step with items in place, so a button lives as
  // long as its app: focus changes and new windows of an open app never
  // rebuild it, and a reordered one slides to its new place. As Omarchy's
  // dock does (shell/plugins/dock/Dock.qml, syncItemModel; MIT). The line
  // before the floating apps is a row of its own, so it slides with them.
  ListModel { id: itemModel }

  // No app id has a space, so this key is never an app's.
  readonly property string separatorKey: "rem.taskbar separator"

  onItemsChanged: syncItemModel()
  Component.onCompleted: syncItemModel()

  function syncItemModel() {
    var keys = root.items.map(function(item) { return item.key })
    var separator = Model.separatorIndex(root.items)
    if (separator >= 0) keys.splice(separator, 0, root.separatorKey)
    for (var i = 0; i < keys.length; i++) {
      if (i < itemModel.count && itemModel.get(i).key === keys[i]) continue
      var found = -1
      for (var j = i + 1; j < itemModel.count; j++) {
        if (itemModel.get(j).key === keys[i]) { found = j; break }
      }
      if (found >= 0) itemModel.move(found, i, 1)
      else itemModel.insert(i, { key: keys[i], kind: keys[i] === root.separatorKey ? "separator" : "app" })
    }
    if (itemModel.count > keys.length) itemModel.remove(keys.length, itemModel.count - keys.length)
  }

  function iconFor(key) {
    var entry = DesktopEntries.byId(key)
    var candidates = Model.iconCandidates(entry ? entry.icon : "", key)
    for (var i = 0; i < candidates.length; i++) {
      var themed = Quickshell.iconPath(candidates[i], true)
      if (themed.length > 0) return themed
    }
    return Quickshell.iconPath("application-x-executable", true)
  }

  function nameFor(key) {
    var entry = DesktopEntries.byId(key)
    return entry && entry.name ? entry.name : key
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

  // Picks a window on, or brings a minimized one to, the workspace in front
  // on this bar's monitor (the focused one in the look preview).
  function activate(item) {
    var monitor = root.monitor || Hyprland.focusedMonitor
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

  // One positioner for both bar orientations: a single row across a
  // horizontal bar, a single column down a vertical one. Anchored at the start
  // so the apps button holds still while apps come and go. A new or closed
  // app's button appears or goes at once and the rest slide, as on the dock.
  // No fade-in on add: a move that interrupts an add transition leaves the
  // button at whatever opacity it had reached (Qt's positioner transitions).
  Grid {
    id: row
    anchors.left: root.vertical ? undefined : parent.left
    anchors.verticalCenter: root.vertical ? undefined : parent.verticalCenter
    anchors.top: root.vertical ? parent.top : undefined
    anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
    rows: root.vertical ? -1 : 1
    columns: root.vertical ? 1 : -1
    flow: root.vertical ? Grid.TopToBottom : Grid.LeftToRight

    move: Transition {
      NumberAnimation { properties: "x,y"; duration: Style.duration(180); easing.type: Easing.OutCubic }
    }

    // Opens Omarchy's app grid, as the dock's first slot does.
    WidgetButton {
      id: appsButton
      bar: root.bar
      hasVisualContent: true
      labelVisible: false
      fixedWidth: root.slotSize
      fixedHeight: root.slotSize
      tooltipText: strings.t("apps.tooltip")
      onPressed: function(mouseButton) {
        if (mouseButton === Qt.LeftButton && root.bar) root.bar.run("omarchy-shell omarchy.dock apps")
      }

      // A grid of app squares reads as "all apps" in any icon theme. Copied
      // from Omarchy's dock (shell/plugins/dock/DockWindow.qml, AppsSlot; MIT),
      // tinted with the bar's foreground. Hovered, it grows like the icons.
      Item {
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        scale: appsButton.tooltipHovered ? root.hoverScale : 1

        Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

        Grid {
          // Snapped to device pixels, so a scaled display can use its half steps.
          readonly property real square: Math.round(root.iconSize * 0.185 * Screen.devicePixelRatio) / Screen.devicePixelRatio

          anchors.centerIn: parent
          columns: 3
          spacing: Math.round(root.iconSize * 0.09)
          scale: appsButton.pressScale

          Repeater {
            model: 9

            delegate: Rectangle {
              width: parent.square
              height: parent.square
              radius: Math.max(1, Math.round(parent.square * 0.2))
              color: root.foreground
            }
          }
        }
      }
    }

    Repeater {
      model: itemModel

      delegate: DelegateChooser {
        role: "kind"

        // A thin rule across the bar, one device pixel thick, tinted with the
        // bar's foreground as Omarchy's PanelSeparator is, a little stronger
        // so it still shows on a clear bar.
        DelegateChoice {
          roleValue: "separator"

          Item {
            readonly property real line: Math.round(Screen.devicePixelRatio) / Screen.devicePixelRatio
            readonly property real gap: Style.space(4)

            width: root.vertical ? root.slotSize : line + gap * 2
            height: root.vertical ? line + gap * 2 : root.slotSize

            Rectangle {
              x: root.vertical ? (parent.width - width) / 2 : parent.gap
              y: root.vertical ? parent.gap : (parent.height - height) / 2
              width: root.vertical ? root.iconSize : parent.line
              height: root.vertical ? parent.line : root.iconSize
              color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.3)
            }
          }
        }

        // WidgetButton gives the bar's hover, tooltip and press feedback, and
        // registers the slot with the bar, which forwards the clicks it takes.
        DelegateChoice {
          WidgetButton {
            id: button
            required property string key
            // Null for a moment while its row is being removed.
            readonly property var modelData: root.itemsByKey[key] || null
            readonly property int windowCount: modelData ? modelData.windows.length : 0
            readonly property bool focused: !!modelData && modelData.windows.some(function(window) { return window.toplevel.activated })
            // Only the focused app names itself, and only across a horizontal bar.
            readonly property bool named: focused && !root.vertical
            // Dimmed while none of its windows is on screen, unless focused,
            // as the bar dims its widgets (WidgetButton's `dimmed`, faded).
            readonly property bool onScreen: !!modelData && modelData.windows.some(function(window) { return window.onScreen })
            readonly property string appName: root.nameFor(key)

            bar: root.bar
            hasVisualContent: true
            labelVisible: false
            dimmed: !focused && !onScreen
            fixedWidth: root.slotSize + (named ? Math.min(root.maxLabelWidth, nameText.implicitWidth) + root.labelPadding : 0)
            fixedHeight: root.slotSize
            // The focused app's name is on the bar already; its tooltip only adds
            // what the bar can't show: the rest of a cut name, or its windows.
            tooltipText: !modelData ? ""
              : windowCount > 1
              ? strings.tn("tooltip.windows", windowCount).arg(appName).arg(Commons.I18n.formatNumber(windowCount))
              : named && !nameText.truncated ? ""
              : appName
            onPressed: function(mouseButton) {
              if (!button.modelData) return
              if (mouseButton === Qt.MiddleButton) root.launch(button.modelData)
              else if (mouseButton === Qt.LeftButton) root.activate(button.modelData)
            }

            // The name grows and shrinks rather than jumping, as Omarchy's
            // active-window widget does (shell/plugins/bar/widgets/ActiveWindow.qml).
            Behavior on fixedWidth {
              NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
            }

            // Hovered, only the icon grows, as on the dock; the press shrinks the
            // image inside it, so the two never pull on the same scale.
            Item {
              x: (root.slotSize - width) / 2
              anchors.verticalCenter: parent.verticalCenter
              width: root.iconSize
              height: root.iconSize
              scale: button.tooltipHovered ? root.hoverScale : 1

              Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

              // Drawn from twice its size and mipmapped, so it stays sharp on a
              // scaled screen and while it grows (DockWindow.qml, AppIcon).
              Image {
                anchors.fill: parent
                source: root.iconFor(button.key)
                sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
                mipmap: true
                scale: button.pressScale
              }
            }

            // Cut by the button's edge while it grows or shrinks.
            Item {
              x: root.slotSize
              width: Math.max(0, button.width - root.slotSize - root.labelPadding)
              height: parent.height
              clip: true
              visible: width > 0

              Text {
                id: nameText
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                // Center the figure height, not the line box (which keeps room
                // for descenders), as WidgetButton does for the clock's label.
                anchors.verticalCenterOffset: (nameMetrics.descent - nameMetrics.ascent + nameMetrics.tightBoundingRect("0").height) / 2
                width: Math.min(root.maxLabelWidth, implicitWidth)
                text: button.appName
                elide: Text.ElideRight
                color: root.foreground
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.body
                scale: button.pressScale

                FontMetrics {
                  id: nameMetrics
                  font: nameText.font
                }
              }
            }
          }
        }
      }
    }
  }
}
