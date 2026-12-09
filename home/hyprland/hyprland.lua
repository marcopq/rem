-- Hyprland (Lua config): Omarchy's own config from the package ($OMARCHY_PATH/default/hypr),
-- then this machine's overrides. Same structure as Omarchy's config/hypr/hyprland.lua.
-- Reference: https://wiki.hypr.land/Configuring/Start/

-- Omarchy's bootstrap: module path for its defaults, ~/.config and ~/.local/state.
dofile((os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/bootstrap.lua")

-- No bindings for the apps Omarchy preinstalls (Obsidian, Omacalc, web apps...): they are
-- not packaged here. The window-manager, shell and terminal/browser/files bindings stay.
omarchy_preinstalled_bindings = false

-- Omarchy defaults (keyboard layout from ~/.config/omarchy/keyboard-layouts).
require("default.hypr.omarchy")

-------------------
---- OVERRIDES ----
-------------------

hl.config({
  general = {
    -- Columns side by side that scroll horizontally (niri-like).
    layout = "scrolling",
    -- Side gaps equal to the inner ones (Omarchy: 10), so no sliver of an off-screen column
    -- shows at the screen edge.
    gaps_out = { top = 10, right = 5, bottom = 10, left = 5 },
  },
  scrolling = {
    -- New windows take half the screen (Omarchy's 0.49 lets the next one peek in).
    column_width = 0.5,
    -- The widths Super+R cycles through.
    explicit_column_widths = "0.25, 0.5, 0.75, 1.0",
    -- At the first or last column, moving the focus further keeps it where it is.
    wrap_focus = false,
    -- Same for moving a column (Hyprland's default sends the first column to the end).
    wrap_swapcol = false,
  },
})

-- Column widths. A full-width column stays side by side with the others, so Super+arrows
-- keeps reaching them (unlike Omarchy's maximize, Super+Alt+F, which covers them).

-- Resizes the focused column, then scrolls the tape so the columns on its left fill the space
-- a shrink leaves on its right (Hyprland keeps the column's left edge; the move stops at the
-- first column).
local function resize_column(command)
  hl.dispatch(hl.dsp.layout(command))
  local window, monitor = hl.get_active_window(), hl.get_active_monitor()
  if not window or not monitor then
    return
  end
  local margin = hl.get_config("general:gaps_out").right
    + hl.get_config("general:gaps_in").right
    + hl.get_config("general:border_size")
  local right = monitor.x + monitor.width / monitor.scale - margin
  local gap = math.floor(right - (window.at.x + window.size.x))
  if gap > 0 then
    hl.dispatch(hl.dsp.layout("move +" .. gap))
    -- Moving the tape focuses the column in the middle; give the focus back.
    hl.dispatch(hl.dsp.focus({ window = "address:" .. window.address }))
  end
  -- Hyprland sends no event for a resize within a workspace; rem's taskbar re-dims on request.
  hl.exec_cmd("omarchy-shell -q rem.taskbar refresh")
end

-- Super+Left/Right: in a scrolling workspace, move between its columns only, never onto the
-- other monitor (from there, getting back means stepping through all its columns);
-- Ctrl+Alt+Tab switches monitors. Other layouts keep Omarchy's directional focus.
local function focus_column(direction)
  local workspace = hl.get_active_workspace()
  if workspace and workspace.tiled_layout == "scrolling" then
    hl.dispatch(hl.dsp.layout("focus " .. direction))
  else
    hl.dispatch(hl.dsp.focus({ direction = direction }))
  end
end
o.rebind("SUPER + LEFT", "Focus on left window", function()
  focus_column("l")
end)
o.rebind("SUPER + RIGHT", "Focus on right window", function()
  focus_column("r")
end)

-- Super+Shift+Left/Right: in a scrolling workspace, move the whole column, keeping its width
-- (Omarchy's window swap leaves the widths behind: a full-width window moved next to a half one
-- becomes half and the other full). Like focus, it never crosses to the other monitor.
local function move_column(direction)
  local workspace = hl.get_active_workspace()
  if workspace and workspace.tiled_layout == "scrolling" then
    hl.dispatch(hl.dsp.layout("swapcol " .. direction))
  else
    hl.dispatch(hl.dsp.window.swap({ direction = direction }))
  end
  -- Hyprland sends no event for a move within a workspace; rem's taskbar reorders on request.
  hl.exec_cmd("omarchy-shell -q rem.taskbar refresh")
end
o.rebind("SUPER + SHIFT + LEFT", "Move column to the left", function()
  move_column("l")
end)
o.rebind("SUPER + SHIFT + RIGHT", "Move column to the right", function()
  move_column("r")
end)

-- Super+Up/Down and Super+Shift+Up/Down, as in Niri: in a scrolling workspace, within the
-- column first; past its end, the workspace above or below on this monitor. Workspaces stack
-- downwards in number order and both stay in this monitor's ten (Omarchy's per-monitor block,
-- default/hypr/monitor-workspaces.lua). Up stops at the first one; Down, past the last one, opens
-- a new empty one, unless that would only leave an empty workspace behind. Floating windows and
-- other layouts keep Omarchy's directional focus and swap.
local SLOTS = o.workspaces.slots

-- The next (step 1) or previous (step -1) workspace of this monitor's block, as a slot. Past the
-- last one, a new empty one when `can_open`.
local function neighbour_slot(monitor, workspace, step, can_open)
  if not workspace.id then
    return nil -- a named workspace has no place in the order
  end
  local base = o.workspaces.workspace_id(monitor, 1) - 1
  local slot = workspace.id - base
  if slot < 1 or slot > SLOTS then
    return nil -- a guest from an unplugged monitor, outside the block
  end
  local best
  for _, other in ipairs(hl.get_workspaces()) do
    local other_slot = other.id and other.id - base
    if other_slot and other_slot >= 1 and other_slot <= SLOTS and (other_slot - slot) * step > 0 then
      if not best or (other_slot - best) * step < 0 then
        best = other_slot
      end
    end
  end
  if not best and step > 0 and can_open and slot < SLOTS then
    best = slot + 1
  end
  return best
end

-- The scrolling workspace and the active window's place in its column, or nil in other layouts.
-- `inside` is whether the column has another window in that direction.
local function scrolling_place(direction)
  local workspace, monitor = hl.get_active_workspace(), hl.get_active_monitor()
  if not workspace or workspace.tiled_layout ~= "scrolling" or not monitor then
    return nil
  end
  local step = direction == "d" and 1 or -1
  local window = hl.get_active_window()
  local layout = window and window.layout
  local column = layout and layout.column
  -- index_in_column counts from 0.
  local index = column and layout.index_in_column + step
  local inside = index ~= nil and index >= 0 and index < #column.windows
  return { workspace = workspace, monitor = monitor, step = step, window = window, inside = inside }
end

-- Super+Up/Down: the window above or below, then the workspace (a new one only from a workspace
-- with windows).
local function focus_vertical(direction)
  local place = scrolling_place(direction)
  if not place then
    hl.dispatch(hl.dsp.focus({ direction = direction }))
  elseif place.inside then
    hl.dispatch(hl.dsp.layout("focus " .. direction))
  else
    local slot = neighbour_slot(place.monitor, place.workspace, place.step, place.workspace.windows > 0)
    if slot then
      o.workspaces.focus(slot)()
    end
  end
end
o.rebind("SUPER + UP", "Window or workspace above", function()
  focus_vertical("u")
end)
o.rebind("SUPER + DOWN", "Window or workspace below", function()
  focus_vertical("d")
end)

-- Super+Shift+Up/Down: swap with the window above or below, then move to the workspace and follow
-- the window (a new one only when other windows stay behind).
local function move_vertical(direction)
  local place = scrolling_place(direction)
  if not place or not place.window or place.window.floating or place.inside then
    hl.dispatch(hl.dsp.window.swap({ direction = direction }))
    -- Hyprland sends no event for a swap within a workspace; rem's taskbar reorders on request.
    hl.exec_cmd("omarchy-shell -q rem.taskbar refresh")
  else
    local slot = neighbour_slot(place.monitor, place.workspace, place.step, place.workspace.windows > 1)
    if slot then
      o.workspaces.move_window(slot)()
    end
  end
end
o.rebind("SUPER + SHIFT + UP", "Move window up or to the workspace above", function()
  move_vertical("u")
end)
o.rebind("SUPER + SHIFT + DOWN", "Move window down or to the workspace below", function()
  move_vertical("d")
end)

-- Workspaces slide vertically (Omarchy turns this animation off): a higher number comes from
-- below, the way Super+Down goes. Same curve and about the speed of Omarchy's window animations.
-- Before the toggles, so Omarchy's animations switch still turns it off.
hl.animation({
  leaf = "workspaces",
  enabled = true,
  speed = 3,
  bezier = "easeOutQuint",
  style = "slidevert",
})

-- Super+R: next width (1/4, 1/2, 3/4, full, back to 1/4).
o.bind("SUPER + R", "Cycle column width", function()
  resize_column("colresize +conf")
end)

-- Super+F: full screen width, or back to half if it already is. Replaces Omarchy's real
-- fullscreen on this key; Super+Ctrl+F (tiled fullscreen) stays.
o.rebind("SUPER + F", "Full-width column", function()
  local window, monitor = hl.get_active_window(), hl.get_active_monitor()
  if not window or not monitor then
    return
  end
  local full = window.size.x >= 0.9 * monitor.width / monitor.scale
  resize_column(full and "colresize 0.5" or "colresize 1")
end)

-- Proton games (steam_app_<id> from Steam, steam_proton from other launchers) each open alone on
-- the next empty workspace: Hyprland allows one fullscreen window per workspace, so any other
-- window focused there (Alt+Tab, Super+arrow, a second game) would take fullscreen from the game.
-- Matched by class: Omarchy's "game" tag (apps/games.lua) is set too late to pick the workspace.
o.window("^(steam_app_\\d+|steam_proton)$", { workspace = "emptyn" })

-- Calculator (omacalc, installed by os/hyprland.nix).
o.bind("SUPER + SHIFT + Q", "Calculator", "omacalc")
o.bind("XF86Calculator", "Calculator", "omacalc")

-- The cursor theme os/hyprland.nix installs (GTK gets it from dconf, home/rem-theme.nix).
hl.env("XCURSOR_THEME", "Bibata-Modern-Classic")

-- Omarchy's runtime toggles (gaps, animations...) and saved workspace layouts.
require("default.hypr.toggles")

-- Personal additions: ~/.config/hypr/local.lua (not managed by Nix), if present.
require("default.hypr.require_optional").module("hypr.local")
