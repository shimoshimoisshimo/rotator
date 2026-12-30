-- Offline loader for Rotator Core modules (Lua 5.1 / LuaJIT).
local root = (arg and arg[0] and arg[0]:match("(.+)[/\\]")) or "."
-- When dofile'd, arg[0] is the caller; when required from -e, fall back to cwd/tests.
if not root:find("tests") then
  root = "tests"
end
local repo = root .. "/.."
package.path = repo .. "/?.lua;" .. package.path

local ns = {}

local function loadAddonFile(rel)
  local path = repo .. "/" .. rel
  local chunk, err = loadfile(path)
  if not chunk then error("loadfile " .. path .. ": " .. tostring(err)) end
  -- WoW passes (addonName, ns) as varargs to each file.
  setfenv(chunk, setmetatable({}, { __index = _G }))
  chunk("Rotator", ns)
end

-- Minimal setfenv for Lua 5.2+ / LuaJIT if needed
if not setfenv then
  function setfenv(fn, env)
    local i = 1
    while true do
      local name = debug.getupvalue(fn, i)
      if name == "_ENV" then
        debug.setupvalue(fn, i, env)
        break
      elseif not name then
        break
      end
      i = i + 1
    end
    return fn
  end
end

loadAddonFile("Rotator/Core/Data.lua")
loadAddonFile("Rotator/Core/Tracking.lua")
loadAddonFile("Rotator/Core/Priority.lua")
loadAddonFile("Rotator/Core/Hawks.lua")
loadAddonFile("Rotator/Core/TestMode.lua")
loadAddonFile("Rotator/Core/StingList.lua")
loadAddonFile("Rotator/Core/StingNames.lua")
-- CDM.lua / Range.lua are game-only; Priority takes range via state.range offline.

return ns
