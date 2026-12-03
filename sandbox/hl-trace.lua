-- A prelude that logs every hl.* call the configuration makes, then hands
-- each to Hyprland: `sandbox-session verify --trace` puts it before the
-- installed hyprland.lua, in a copy, and runs --verify-config over that.
-- --verify-config says whether the Lua parsed; this says what it asked for --
-- a window rule's match and effects, a bind's keys -- which is how the
-- EasyEffects window's float and centre were read off a real Hyprland
-- (docs/SANDBOX.md, *What a check is driven with*).
local function dump(v, depth)
  depth = depth or 0
  if type(v) ~= "table" then
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
  end
  if depth > 4 then return "{...}" end
  local parts = {}
  for k, x in pairs(v) do parts[#parts + 1] = tostring(k) .. "=" .. dump(x, depth + 1) end
  table.sort(parts)
  return "{" .. table.concat(parts, ", ") .. "}"
end
local out = io.open(os.getenv("HL_TRACE") or "/tmp/hl-trace.txt", "w")
for _, name in ipairs({ "config", "workspace_rule", "window_rule", "layer_rule", "exec_cmd", "exec_once",
                        "monitor", "bind", "curve", "animation", "env", "gesture" }) do
  local orig = hl[name]
  if type(orig) == "function" then
    hl[name] = function(...)
      local args = { ... }
      local s = {}
      for i = 1, select("#", ...) do s[#s + 1] = dump(args[i]) end
      out:write("hl." .. name .. "(" .. table.concat(s, ", ") .. ")\n"); out:flush()
      return orig(...)
    end
  end
end
