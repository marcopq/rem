-- Hyprland (0.57, Lua config) with Omarchy's Quickshell shell. A small standalone config,
-- modelled on Omarchy's default/hypr (MIT) but without its loader, toggles and Arch scripts.
-- API reference: https://wiki.hypr.land/configuring/ and the stubs in
-- <hyprland>/share/hypr/stubs/hl.meta.lua.

local home = os.getenv("HOME")
local terminal = "omarchy-launch-terminal" -- Konsole, or $TERMINAL

-- Dispatcher for a Hyprland global shortcut the Omarchy shell registers (the list is
-- $OMARCHY_PATH/default/omarchy/shortcuts): the key press reaches the shell directly.
local function shell(name)
  return hl.dsp.global("omarchy:" .. name)
end

local function bind(keys, dispatcher, opts)
  if type(dispatcher) == "string" then
    dispatcher = hl.dsp.exec_cmd(dispatcher)
  end
  hl.bind(keys, dispatcher, opts)
end

------------------
---- MONITORS ----
------------------

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

-------------------
---- AUTOSTART ----
-------------------

hl.on("hyprland.start", function()
  -- Bar, dock, notifications, OSD, launcher, lock screen, idle, polkit agent and wallpaper.
  hl.exec_cmd("omarchy-launch-shell")
end)

-----------------------
---- ENVIRONMENT ----
-----------------------

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "wayland")
-- Icon theme for the shell (dock, launcher, tray): Breeze comes with Plasma. Without it, apps
-- whose icons only Breeze has (Konsole, System Settings) show none.
hl.env("QS_ICON_THEME", "breeze-dark")

-----------------------
---- LOOK AND FEEL ----
-----------------------

hl.config({
  general = {
    gaps_in = 5,
    gaps_out = 10,
    border_size = 2,
    resize_on_border = true,
    allow_tearing = false,
    -- Columns side by side that scroll horizontally (niri-like).
    layout = "scrolling",
  },

  decoration = {
    rounding = 0,
    shadow = { enabled = false },
    blur = { enabled = false },
  },

  animations = { enabled = true },

  scrolling = {
    -- Two columns fill the screen.
    column_width = 0.49,
    fullscreen_on_one_column = false,
  },

  misc = {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    background_color = "rgb(000000)",
    focus_on_activate = true,
    -- Let a restarted shell take the session lock back if its lock client died.
    allow_session_lock_restore = true,
  },

  cursor = { hide_on_key_press = true },

  ecosystem = {
    no_update_news = true,
    no_donation_nag = true,
  },
})

hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.curve("linear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1.0 } } })
hl.animation({ leaf = "global", enabled = true, speed = 8, bezier = "default" })
hl.animation({ leaf = "windows", enabled = true, speed = 3.03, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 3.28, bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.19, bezier = "linear", style = "popin 87%" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.42, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces", enabled = false })

-- Border colours from the current Omarchy theme (home/hyprland.nix links it).
local theme_colors = home .. "/.local/state/omarchy/current/theme/hyprland.lua"
local ok, err = pcall(dofile, theme_colors)
if not ok then
  print("hyprland.lua: theme colours not loaded: " .. tostring(err))
end

-- The shell's own surfaces animate themselves.
hl.layer_rule({ match = { namespace = "omarchy-bar" }, no_anim = true, animation = "none" })
hl.layer_rule({
  match = { namespace = "^(omarchy-menu|omarchy-osd|omarchy-dock|omarchy-dock-preview|omarchy-dock-apps|omarchy-keyboard-panel)$" },
  no_anim = true,
  animation = "none",
})
hl.layer_rule({ match = { namespace = "^(omarchy-background|omarchy-shutdown|omarchy-restart-cover)$" }, no_anim = true, animation = "none" })

hl.window_rule({ name = "suppress-maximize", match = { class = ".*" }, suppress_event = "maximize" })

---------------
---- INPUT ----
---------------

hl.config({
  input = {
    kb_layout = "es",
    follow_mouse = 1,
    sensitivity = 0,
    touchpad = { natural_scroll = false },
  },
})

---------------------
---- KEYBINDINGS ----
---------------------

-- Apps and shell
bind("SUPER + RETURN", terminal)
bind("SUPER + SPACE", shell("ipc.omarchy.dock.apps")) -- app launcher (searchable grid)
bind("SUPER + ALT + SPACE", shell("menu.root")) -- Omarchy menu
bind("SUPER + ESCAPE", shell("menu.system")) -- lock, suspend, log out, reboot, shut down
bind("SUPER + K", shell("menu.learn.keybindings"))
bind("SUPER + CTRL + L", "omarchy-system-lock")
bind("SUPER + comma", shell("ipc.notifications.act"))
bind("SUPER + SHIFT + comma", shell("ipc.notifications.dismissAll"))
bind("PRINT", "omarchy-capture-screenshot")
bind("SHIFT + PRINT", "omarchy-capture-screenshot --full")

-- Windows
bind("SUPER + W", hl.dsp.window.close())
bind("SUPER + Q", hl.dsp.window.close())
bind("SUPER + T", hl.dsp.window.float({ action = "toggle" }))
bind("SUPER + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
bind("SUPER + ALT + F", hl.dsp.window.fullscreen({ mode = "maximized" }))

-- Focus and move in the scrolling layout (arrows, or vim keys)
for key, dir in pairs({ LEFT = "l", RIGHT = "r", UP = "u", DOWN = "d", H = "l", L = "r" }) do
  bind("SUPER + " .. key, hl.dsp.focus({ direction = dir }))
  bind("SUPER + SHIFT + " .. key, hl.dsp.window.swap({ direction = dir }))
end
-- Column width: SUPER + minus / equal (the keys left of Backspace), like Omarchy.
bind("SUPER + code:20", hl.dsp.layout("colresize -0.1"))
bind("SUPER + code:21", hl.dsp.layout("colresize +0.1"))
-- Center the focused column.
bind("SUPER + C", hl.dsp.layout("fit active"))

-- Workspaces 1-10 on the number row (keycodes, so it works with any layout)
for workspace = 1, 10 do
  local key = "code:" .. tostring(workspace + 9)
  bind("SUPER + " .. key, hl.dsp.focus({ workspace = workspace }))
  bind("SUPER + SHIFT + " .. key, hl.dsp.window.move({ workspace = workspace }))
end
bind("SUPER + TAB", hl.dsp.focus({ workspace = "m+1" }))
bind("SUPER + SHIFT + TAB", hl.dsp.focus({ workspace = "m-1" }))
bind("SUPER + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
bind("SUPER + mouse_up", hl.dsp.focus({ workspace = "e-1" }))
bind("SUPER + S", hl.dsp.workspace.toggle_special("scratchpad"))
bind("SUPER + ALT + S", hl.dsp.window.move({ workspace = "special:scratchpad", follow = false }))

-- Mouse
bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Volume and brightness keys, through the shell so its OSD shows
bind("XF86AudioRaiseVolume", shell("audio.raise"), { locked = true, repeating = true })
bind("XF86AudioLowerVolume", shell("audio.lower"), { locked = true, repeating = true })
bind("XF86AudioMute", shell("audio.mute-toggle"), { locked = true })
bind("XF86MonBrightnessUp", shell("brightness.raise"), { locked = true, repeating = true })
bind("XF86MonBrightnessDown", shell("brightness.lower"), { locked = true, repeating = true })

-- Personal additions: ~/.config/hypr/local.lua (not managed by Nix), if present.
local local_config = home .. "/.config/hypr/local.lua"
local f = io.open(local_config, "r")
if f then
  f:close()
  dofile(local_config)
end
