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

// Running apps in the order their first window appeared. Each window is
// { key, hasEntry, workspaceId, minimized, ... }.
function buildItems(windows) {
  var items = []
  var byKey = {}
  for (var i = 0; i < (windows || []).length; i++) {
    var window = windows[i]
    if (!isTaskWindow(window)) continue
    if (!byKey[window.key]) {
      byKey[window.key] = { key: window.key, windows: [] }
      items.push(byKey[window.key])
    }
    byKey[window.key].windows.push(window)
  }
  return items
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
