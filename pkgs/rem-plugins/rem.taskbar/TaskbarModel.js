// The taskbar's state that does not need Quickshell: which apps it shows and
// which window a click brings forward. Trimmed from Omarchy's dock
// (shell/plugins/dock/DockModel.js, https://github.com/basecamp/omarchy, MIT).

// Only app windows on regular workspaces belong in the taskbar. Helpers
// without a visible desktop entry and anything on a special workspace, such
// as the scratchpad, stay out of it. A minimized window always belongs, since
// with the dock hidden the taskbar is the way back to it.
function isTaskWindow(window) {
  if (!window || !window.key) return false
  if (window.minimized === true) return true
  return window.hasEntry === true && window.workspaceId >= 1
}

var MINIMIZED_WORKSPACE = "special:minimized"

function isMinimizedWorkspace(name) {
  return String(name || "") === MINIMIZED_WORKSPACE
}

// A terminal app's window carries the app id its launcher gave the terminal.
// The entry that passes that app id claims it, and so does a terminal entry
// for the command Omarchy's TUI launcher named it after (org.omarchy.nvim).
// Entries are { id, execString, command, runInTerminal }.
function claimingEntryId(appId, entries) {
  var id = String(appId || "")
  if (!id) return ""
  var list = entries || []
  var flag = "--app-id=" + id
  for (var i = 0; i < list.length; i++) {
    var words = String(list[i].execString || "").split(/\s+/)
    if (words.indexOf(flag) >= 0) return list[i].id
  }
  if (id.indexOf("org.omarchy.") !== 0) return ""
  var command = id.slice("org.omarchy.".length)
  for (var j = 0; j < list.length; j++) {
    var program = String((list[j].command || [])[0] || "")
    if (list[j].runInTerminal && program.slice(program.lastIndexOf("/") + 1) === command) return list[j].id
  }
  return ""
}

// A web app's other windows are claimed by the entry whose own window is on
// the same host. Entries are { id, startupClass }.
function webAppEntryId(appId, entries) {
  var id = String(appId || "")
  var end = id.indexOf("__")
  if (id.indexOf("chrome-") !== 0 || end <= "chrome-".length) return ""
  var host = id.slice(0, end + 2)
  var list = entries || []
  for (var i = 0; i < list.length; i++) {
    if (String(list[i].startupClass || "").indexOf(host) === 0) return list[i].id
  }
  return ""
}

// Icon names to try in order: the entry's icon, else the window's app id, and
// for Omarchy's own windows the suffix and then Omarchy's icon.
function iconCandidates(entryIcon, key) {
  var icon = String(entryIcon || "").trim()
  if (icon) return [icon]
  var id = String(key || "").trim()
  if (!id) return []
  var names = [id]
  if (id.indexOf("org.omarchy.") === 0) {
    var suffix = id.slice("org.omarchy.".length)
    if (suffix && suffix !== "omarchy") names.push(suffix)
    names.push("omarchy")
  }
  return names
}

// The order windows are shown in, as they sit on the screen: by workspace,
// then left to right and top to bottom, with minimized windows after all the
// others; the address settles a tie. Windows are
// { workspaceId, minimized, x, y, address }.
function compareWindows(a, b) {
  var am = a.minimized === true ? 1 : 0
  var bm = b.minimized === true ? 1 : 0
  if (am !== bm) return am - bm
  if (a.workspaceId !== b.workspaceId) return a.workspaceId - b.workspaceId
  var ax = Number(a.x) || 0, bx = Number(b.x) || 0
  if (ax !== bx) return ax - bx
  var ay = Number(a.y) || 0, by = Number(b.y) || 0
  if (ay !== by) return ay - by
  var aa = String(a.address || ""), ba = String(b.address || "")
  return aa < ba ? -1 : aa > ba ? 1 : 0
}

// Where an app goes in the taskbar: "minimized" when all its windows are
// minimized, else "floating" when all of them float (so an app whose dialog
// floats beside its tiled window stays with the tiled apps), else "tiled".
function appGroup(windows) {
  var list = windows || []
  var allMinimized = list.length > 0, allFloating = list.length > 0
  for (var i = 0; i < list.length; i++) {
    if (list[i].minimized !== true) allMinimized = false
    if (list[i].floating !== true) allFloating = false
  }
  return allMinimized ? "minimized" : allFloating ? "floating" : "tiled"
}

var GROUP_ORDER = { tiled: 0, floating: 1, minimized: 2 }

// The open apps on one monitor ("" for every monitor), one item per app with
// its windows in screen order: the tiled apps, then the floating ones, then
// the minimized ones. Within a group an app takes the place of its main
// window, the first of its windows in that order. Each window is
// { key, hasEntry, monitorName, workspaceId, minimized, floating, x, y,
// address, ... }; each item is { key, group, windows }.
function buildItems(windows, monitorName) {
  var monitor = String(monitorName || "")
  var shown = (windows || []).filter(function(window) {
    return isTaskWindow(window) && (!monitor || window.monitorName === monitor)
  })
  shown.sort(compareWindows)

  var items = []
  var byKey = {}
  for (var i = 0; i < shown.length; i++) {
    var window = shown[i]
    if (!byKey[window.key]) {
      byKey[window.key] = { key: window.key, group: "", windows: [] }
      items.push(byKey[window.key])
    }
    byKey[window.key].windows.push(window)
  }
  items.forEach(function(item, index) {
    item.group = appGroup(item.windows)
    item.order = index
  })
  // Stable: each group keeps the order of the apps' main windows.
  items.sort(function(a, b) { return GROUP_ORDER[a.group] - GROUP_ORDER[b.group] || a.order - b.order })
  items.forEach(function(item) { delete item.order })
  return items
}

// Where the line between the tiled and the floating apps goes: the index of
// the first floating item, only when the bar has apps of both kinds; else -1.
function separatorIndex(items) {
  var list = items || []
  var tiled = false
  for (var i = 0; i < list.length; i++) {
    if (list[i].group === "tiled") tiled = true
    else if (list[i].group === "floating") return tiled ? i : -1
  }
  return -1
}

// A monitor's area in Hyprland's layout coordinates, where window positions
// are given: its pixel size turned by its transform and divided by its scale.
// Monitors are { x, y, width, height, scale, transform }.
function monitorArea(monitor) {
  var scale = Number(monitor.scale) || 1
  var turned = (Number(monitor.transform) || 0) % 2 === 1
  var width = Number(turned ? monitor.height : monitor.width) || 0
  var height = Number(turned ? monitor.width : monitor.height) || 0
  return { x: Number(monitor.x) || 0, y: Number(monitor.y) || 0, width: width / scale, height: height / scale }
}

// Whether any of a window shows on its monitor now: it is on the monitor's
// active workspace, not minimized, and its rectangle overlaps the monitor's
// area, if only in part. A window scrolled out of view in the scrolling
// layout lies outside that area. Windows are { workspaceId, minimized, x, y,
// width, height }; screens are { workspaceId, x, y, width, height }.
function isOnScreen(window, screen) {
  if (!window || !screen || window.minimized === true) return false
  if (window.workspaceId !== screen.workspaceId) return false
  var x = Number(window.x) || 0, y = Number(window.y) || 0
  var width = Number(window.width) || 0, height = Number(window.height) || 0
  return x < screen.x + screen.width && x + width > screen.x
    && y < screen.y + screen.height && y + height > screen.y
}

// The window a click brings forward: those on the workspace in front of the
// user first, then minimized ones, then the rest. Clicking again while one of
// them is focused moves on to the next. Windows are
// { workspaceId, minimized, activated }; -1 when there are none.
function pickWindow(windows, workspaceId) {
  var list = windows || []
  if (list.length === 0) return -1

  function rank(window) {
    if (window.minimized) return 1
    return window.workspaceId === workspaceId ? 0 : 2
  }

  var order = list.map(function(window, index) { return index })
  order.sort(function(a, b) { return rank(list[a]) - rank(list[b]) || a - b })

  for (var i = 0; i < order.length; i++) {
    if (list[order[i]].activated) return order[(i + 1) % order.length]
  }
  return order[0]
}

// A Hyprland window address as "0x..." or "" when it isn't one, so it is safe
// to put in a dispatch.
function windowAddress(value) {
  var address = String(value || "").trim()
  if (address && address.indexOf("0x") !== 0) address = "0x" + address
  return /^0x[0-9a-f]+$/i.test(address) ? address : ""
}

// For the tests run with node at build time (pkgs/rem-plugins/tests); QML
// has no `module`.
if (typeof module !== "undefined") {
  module.exports = {
    isTaskWindow: isTaskWindow,
    isMinimizedWorkspace: isMinimizedWorkspace,
    claimingEntryId: claimingEntryId,
    webAppEntryId: webAppEntryId,
    iconCandidates: iconCandidates,
    compareWindows: compareWindows,
    appGroup: appGroup,
    buildItems: buildItems,
    separatorIndex: separatorIndex,
    monitorArea: monitorArea,
    isOnScreen: isOnScreen,
    pickWindow: pickWindow,
    windowAddress: windowAddress
  }
}
