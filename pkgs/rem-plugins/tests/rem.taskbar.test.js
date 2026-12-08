// Tests for rem.taskbar's TaskbarModel.js, run with node when the plugin is
// built (pkgs/rem-plugins/default.nix). PLUGIN is the plugin's folder.
const assert = require("assert")
const path = require("path")
const model = require(path.join(process.env.PLUGIN, "TaskbarModel.js"))

function test(description, body) {
  body()
  console.log(`ok - ${description}`)
}

function win(key, workspaceId, x, extra) {
  return Object.assign(
    { key, hasEntry: true, monitorName: "DP-2", workspaceId, minimized: false, x, y: 0, address: `0x${key}${workspaceId}${x}` },
    extra || {}
  )
}

function keys(items) {
  return items.map((item) => item.key)
}

test("apps follow their windows left to right", () => {
  const items = model.buildItems([win("c", 1, 900), win("a", 1, 10), win("b", 1, 400)], "DP-2")
  assert.deepStrictEqual(keys(items), ["a", "b", "c"])
})

test("a lower workspace comes first, wherever its windows are", () => {
  const items = model.buildItems([win("a", 2, 10), win("b", 1, 900)], "DP-2")
  assert.deepStrictEqual(keys(items), ["b", "a"])
})

test("an app sits where its main window is, the first of its windows", () => {
  // a has windows on workspaces 3 and 1; its main window is the one on 1.
  const items = model.buildItems([win("b", 2, 10), win("a", 3, 10), win("a", 1, 500)], "DP-2")
  assert.deepStrictEqual(keys(items), ["a", "b"])
})

test("an app's windows are in screen order", () => {
  const items = model.buildItems([win("a", 2, 10), win("a", 1, 700), win("a", 1, 30)], "DP-2")
  assert.deepStrictEqual(items[0].windows.map((w) => [w.workspaceId, w.x]), [[1, 30], [1, 700], [2, 10]])
})

test("minimized windows go after every workspace", () => {
  const items = model.buildItems(
    [win("m", -99, 0, { minimized: true }), win("a", 20, 900), win("b", 1, 10)],
    "DP-2"
  )
  assert.deepStrictEqual(keys(items), ["b", "a", "m"])
})

test("an app with a regular window is placed by it, not by a minimized one", () => {
  const items = model.buildItems([win("a", -99, 0, { minimized: true }), win("b", 1, 10), win("a", 2, 10)], "DP-2")
  assert.deepStrictEqual(keys(items), ["b", "a"])
  assert.strictEqual(items[1].windows[1].minimized, true)
})

test("stacked windows tie on x and go top to bottom, then by address", () => {
  const items = model.buildItems(
    [win("c", 1, 10, { y: 500 }), win("b", 1, 10, { y: 40, address: "0x2" }), win("a", 1, 10, { y: 40, address: "0x1" })],
    "DP-2"
  )
  assert.deepStrictEqual(keys(items), ["a", "b", "c"])
})

test("each bar lists only its own monitor's apps; no monitor lists all", () => {
  const windows = [win("a", 1, 10), win("b", 11, 10, { monitorName: "HDMI-A-1" })]
  assert.deepStrictEqual(keys(model.buildItems(windows, "DP-2")), ["a"])
  assert.deepStrictEqual(keys(model.buildItems(windows, "HDMI-A-1")), ["b"])
  assert.deepStrictEqual(keys(model.buildItems(windows, "")), ["a", "b"])
})

test("helpers and special workspaces stay out; minimized windows stay in", () => {
  const items = model.buildItems(
    [win("helper", 1, 10, { hasEntry: false }), win("scratch", -98, 10), win("m", -99, 0, { minimized: true, hasEntry: false })],
    "DP-2"
  )
  assert.deepStrictEqual(keys(items), ["m"])
})

test("an app whose windows all float goes after the tiled apps", () => {
  const items = model.buildItems([win("f", 1, 10, { floating: true }), win("a", 1, 400), win("b", 2, 10)], "DP-2")
  assert.deepStrictEqual(keys(items), ["a", "b", "f"])
  assert.deepStrictEqual(items.map((item) => item.group), ["tiled", "tiled", "floating"])
})

test("an app with a tiled window stays with the tiled apps, its floating dialog too", () => {
  const items = model.buildItems(
    [win("m", 1, 10, { floating: true }), win("a", 1, 400), win("m", 1, 900)],
    "DP-2"
  )
  assert.deepStrictEqual(keys(items), ["m", "a"])
  assert.strictEqual(items[0].group, "tiled")
})

test("floating apps follow their windows like the tiled ones", () => {
  const items = model.buildItems(
    [win("g", 2, 10, { floating: true }), win("f", 1, 900, { floating: true }), win("e", 1, 30, { floating: true })],
    "DP-2"
  )
  assert.deepStrictEqual(keys(items), ["e", "f", "g"])
})

test("minimized apps go last, after the floating ones", () => {
  const items = model.buildItems(
    [win("m", -99, 0, { minimized: true }), win("f", 1, 10, { floating: true }), win("a", 1, 400)],
    "DP-2"
  )
  assert.deepStrictEqual(keys(items), ["a", "f", "m"])
  assert.deepStrictEqual(items.map((item) => item.group), ["tiled", "floating", "minimized"])
})

test("the separator stands between tiled and floating apps, only when there are both", () => {
  const tiled = win("a", 1, 10)
  const floating = win("f", 1, 10, { floating: true })
  const minimized = win("m", -99, 0, { minimized: true })
  assert.strictEqual(model.separatorIndex(model.buildItems([tiled, floating, minimized], "DP-2")), 1)
  assert.strictEqual(model.separatorIndex(model.buildItems([floating, minimized], "DP-2")), -1)
  assert.strictEqual(model.separatorIndex(model.buildItems([tiled, minimized], "DP-2")), -1)
  assert.strictEqual(model.separatorIndex(model.buildItems([floating], "DP-2")), -1)
  assert.strictEqual(model.separatorIndex([]), -1)
})

test("a monitor's area is its size over its scale, turned by its transform", () => {
  assert.deepStrictEqual(
    model.monitorArea({ x: 0, y: 0, width: 2560, height: 1440, scale: 1.25, transform: 0 }),
    { x: 0, y: 0, width: 2048, height: 1152 }
  )
  assert.deepStrictEqual(
    model.monitorArea({ x: 2048, y: 0, width: 1920, height: 1080, scale: 1, transform: 1 }),
    { x: 2048, y: 0, width: 1080, height: 1920 }
  )
})

test("a window is on screen when it overlaps its monitor's active workspace, even in part", () => {
  const screen = { workspaceId: 1, x: 0, y: 0, width: 2048, height: 1152 }
  const window = (extra) => Object.assign({ workspaceId: 1, minimized: false, x: 12, y: 44, width: 1005, height: 1096 }, extra)
  assert.strictEqual(model.isOnScreen(window(), screen), true)
  // Half scrolled out on either side still shows.
  assert.strictEqual(model.isOnScreen(window({ x: 1541 }), screen), true)
  assert.strictEqual(model.isOnScreen(window({ x: -498 }), screen), true)
  // Scrolled out of view, just touching an edge or past it.
  assert.strictEqual(model.isOnScreen(window({ x: 2048 }), screen), false)
  assert.strictEqual(model.isOnScreen(window({ x: -1005 }), screen), false)
  assert.strictEqual(model.isOnScreen(window({ x: 3579 }), screen), false)
  // Another workspace of that monitor, or minimized.
  assert.strictEqual(model.isOnScreen(window({ workspaceId: 2 }), screen), false)
  assert.strictEqual(model.isOnScreen(window({ minimized: true }), screen), false)
})

test("a monitor right of another counts from its own left edge", () => {
  const screen = { workspaceId: 11, x: 2048, y: 0, width: 1920, height: 1080 }
  const window = { workspaceId: 11, minimized: false, x: 2506, y: 8, width: 800, height: 600 }
  assert.strictEqual(model.isOnScreen(window, screen), true)
  assert.strictEqual(model.isOnScreen(Object.assign({}, window, { x: 1200 }), screen), false)
})

test("a click picks the window in front, then cycles", () => {
  const windows = [
    { workspaceId: 2, minimized: false, activated: false },
    { workspaceId: 1, minimized: false, activated: false },
    { workspaceId: 1, minimized: false, activated: true }
  ]
  // Nothing of it focused: the one on the workspace in front.
  assert.strictEqual(model.pickWindow(windows.slice(0, 2), 1), 1)
  // The last one in front is focused: on to the one on another workspace.
  assert.strictEqual(model.pickWindow(windows, 1), 0)
})

test("a window address is safe to dispatch", () => {
  assert.strictEqual(model.windowAddress("5996c7bf5af0"), "0x5996c7bf5af0")
  assert.strictEqual(model.windowAddress('0x1" })'), "")
})
