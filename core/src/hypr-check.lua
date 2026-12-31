-- Loads the person's own configuration with everything that acts on the session left out, so only mistakes come up.
local keep = {}
for n in ("animation bind config curve define_submap device dsp env gesture layer_rule layout monitor permission unbind version window_rule workspace_rule"):gmatch("%S+") do keep[n] = true end
local quiet
local same, none = function() return quiet end, function() return "" end
quiet = setmetatable({}, { __index = same, __call = same, __add = same, __sub = same, __mul = same, __div = same, __mod = same, __unm = same, __idiv = same,
  __lt = function() return false end, __le = function() return true end, __len = function() return 0 end, __concat = none, __tostring = none })
for k in pairs(hl) do
  if not keep[k] then pcall(function() hl[k] = k:match("^get_.*s$") and function() return {} end or quiet end) end
end
dofile(os.getenv("HOME") .. "/.config/hypr/hyprland.lua")
