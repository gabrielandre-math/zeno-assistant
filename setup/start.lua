-- What Bosun adds to Hyprland: the glass behind its cards and three combinations. One marked line at the end of hyprland.lua loads this file.
local home = os.getenv("HOME")
local command = home .. "/.local/bin/bosun"
local f = io.open(command)
if not f then return end
f:close()

-- The cards run their own springs, so the layers have no animation.
for _, name in ipairs({ "bosun", "bosun-desk" }) do
  hl.layer_rule({ match = { namespace = "^" .. name .. "$" }, no_anim = true, animation = "none", blur = true, xray = false, ignore_alpha = 0.16 })
end

-- Combinations that the installer was told to leave as they are.
local kept = {}
local k = io.open(home .. "/.config/omarchy/bosun/keys-kept")
if k then for line in k:lines() do kept[line] = true end k:close() end
for _, b in ipairs({
  { "SUPER + U", "Talk to the assistant", "" },
  { "SUPER + SHIFT + U", "Ask about the selected text", " ask text" },
  { "SUPER + ALT + U", "Ask about a piece of the screen", " ask screen" },
}) do
  if not kept[b[1]] then o.rebind(b[1], b[2], "uwsm-app -- " .. command .. b[3]) end
end
