// The taskbar's state that does not need Quickshell: which apps it shows and
// which window a click brings forward. Trimmed from Omarchy's dock
// (shell/plugins/dock/DockModel.js, https://github.com/basecamp/omarchy, MIT).

var DEFAULT_PINNED = ["folio", "omarchy-browser", "omarchy-terminal"]

function normalizeId(value) {
  var id = String(value || "").trim()
  if (id.slice(-8) === ".desktop") id = id.slice(0, -8)
  return id
}

function pinnedIds(source) {
  var list = Array.isArray(source) ? source : DEFAULT_PINNED
  var ids = []
  for (var i = 0; i < list.length; i++) {
    var id = normalizeId(list[i])
    if (id && ids.indexOf(id) === -1) ids.push(id)
  }
  return ids
}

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

// A pinned Terminal or Browser (Omarchy's launchers for the default ones)
// claims the windows of any app in its category, unless that app is pinned.
var STAND_INS = [
  { id: "omarchy-terminal", category: "TerminalEmulator" },
  { id: "omarchy-browser", category: "WebBrowser" }
]

function standInKey(key, categories, pinned) {
  var pins = pinned || []
  if (pins.indexOf(key) >= 0) return key
  for (var i = 0; i < STAND_INS.length; i++) {
    var standIn = STAND_INS[i]
    if (key !== standIn.id && pins.indexOf(standIn.id) >= 0 && (categories || []).indexOf(standIn.category) >= 0)
      return standIn.id
  }
  return key
}

// Pinned apps first, in pin order, whether or not they run; then running apps
// in the order their first window appeared. Each window is
// { key, hasEntry, workspaceId, minimized, ... }.
function buildItems(pinned, windows) {
  var items = []
  var byKey = {}

  function itemFor(key, isPinned) {
    if (!byKey[key]) {
      byKey[key] = { key: key, pinned: isPinned, windows: [] }
      items.push(byKey[key])
    }
    return byKey[key]
  }

  for (var i = 0; i < (pinned || []).length; i++) {
    if (pinned[i]) itemFor(pinned[i], true)
  }
  for (var j = 0; j < (windows || []).length; j++) {
    if (isTaskWindow(windows[j])) itemFor(windows[j].key, false).windows.push(windows[j])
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
