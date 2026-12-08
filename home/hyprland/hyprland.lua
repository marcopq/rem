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
