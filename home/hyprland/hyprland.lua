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
  },
})

-- The cursor theme os/hyprland.nix installs (GTK gets it from dconf, home/hyprland.nix).
hl.env("XCURSOR_THEME", "Bibata-Modern-Classic")

-- Omarchy's runtime toggles (gaps, animations...) and saved workspace layouts.
require("default.hypr.toggles")

-- Personal additions: ~/.config/hypr/local.lua (not managed by Nix), if present.
require("default.hypr.require_optional").module("hypr.local")
