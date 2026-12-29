local ADDON_NAME, ns = ...

ns.StingList = ns.StingList or {}
local StingList = ns.StingList

-- Pure rules for the per-mob Serpent Sting list. UI/StingList.lua draws them.
StingList.MAX_ROWS = 8
StingList.MAX_PLATES = 40
StingList.MACRO_LIMIT = 255

--- Whether a nameplate unit belongs on the list.
-- info: exists, hostile, dead, tapped, fighting, target, inRange
-- includeNearby: also list idle enemies with a nameplate.
function StingList.Eligible(info, includeNearby)
  if not info or not info.exists or not info.hostile or info.dead then return false end
  if info.target then return true end
  if info.tapped then return false end
  if info.fighting then return true end
  return includeNearby == true
end

--- Trim an order to the row limit. Engaged units win, then idle units in range.
-- The kept units stay in their original order.
function StingList.Limit(order, infos, limit)
  limit = limit or StingList.MAX_ROWS
  if #order <= limit then return order end
  local function rank(unit)
    local info = infos[unit] or {}
    if info.target then return 1 end
    if info.fighting then return 2 end
    if info.inRange == false then return 4 end
    return 3
  end
  local keep, count = {}, 0
  for r = 1, 4 do
    for _, unit in ipairs(order) do
      if count < limit and rank(unit) == r then
        keep[unit] = true
        count = count + 1
      end
    end
  end
  local out = {}
  for _, unit in ipairs(order) do
    if keep[unit] then out[#out + 1] = unit end
  end
  return out
end

--- Keep the previous order and append newcomers. Engaged units go ahead of idle newcomers.
function StingList.Order(previous, current, isIdle)
  local present, seen, out = {}, {}, {}
  for _, unit in ipairs(current) do present[unit] = true end
  for _, unit in ipairs(previous or {}) do
    if present[unit] and not seen[unit] then
      seen[unit] = true
      out[#out + 1] = unit
    end
  end
  local idle = {}
  for _, unit in ipairs(current) do
    if not seen[unit] then
      seen[unit] = true
      if isIdle and isIdle(unit) then idle[#idle + 1] = unit else out[#out + 1] = unit end
    end
  end
  for _, unit in ipairs(idle) do out[#out + 1] = unit end
  return out
end

function StingList.SafeName(name)
  if type(name) ~= "string" then return nil end
  name = name:match("^%s*(.-)%s*$")
  if name == "" or name:find("[%c%[%];|/]") then return nil end
  return name
end

--- The click action a row can carry into combat.
-- ref: a stable unit token (focus, bossN, arenaN) that is this mob, or nil.
-- name: the mob's readable name, or nil.
-- shared: another nearby mob has the same name.
function StingList.Binding(ref, name, shared, spell)
  name = StingList.SafeName(name)
  spell = spell or "Serpent Sting"
  local binding
  if ref and (not name or shared or ref ~= "focus") then
    local cond = "[@" .. ref .. ",harm,nodead]"
    binding = {
      kind = "ref",
      ref = ref,
      target = "/target " .. cond,
      cast = "/target " .. cond .. "\n/cast " .. cond .. " " .. spell,
    }
  elseif name then
    binding = {
      kind = "name",
      name = name,
      shared = shared and true or false,
      target = "/cleartarget [dead]\n/targetexact " .. name,
      -- Clearing first keeps Sting off the previous target when the name is not found.
      cast = "/cleartarget\n/targetexact " .. name .. "\n/cast [harm,nodead] " .. spell,
    }
  end
  if binding and (#binding.target > StingList.MACRO_LIMIT or #binding.cast > StingList.MACRO_LIMIT) then
    return nil
  end
  return binding
end

--- Whether a prepared binding still fits the mob now sitting on that row.
function StingList.Fits(binding, name, refMatches)
  if not binding then return true end
  if binding.kind == "name" then return name ~= nil and name == binding.name end
  if binding.kind == "ref" then return refMatches == true end
  return false
end

--- Lay units out in rows. slots is an array of { unit, binding, armed }.
-- frozen: combat has locked the armed rows and their bindings.
-- fits(binding, unit) says whether unit may take a freed armed row.
function StingList.Assign(slots, order, frozen, fits)
  if not frozen then
    for i, slot in ipairs(slots) do slot.unit = order[i] end
    return slots
  end
  local wanted, placed = {}, {}
  for _, unit in ipairs(order) do wanted[unit] = true end
  for _, slot in ipairs(slots) do
    if slot.unit and wanted[slot.unit] and not placed[slot.unit] then
      placed[slot.unit] = true
    else
      slot.unit = nil
    end
  end
  for _, unit in ipairs(order) do
    if not placed[unit] then
      local pick
      for _, slot in ipairs(slots) do
        if not slot.unit and slot.armed and slot.binding and fits and fits(slot.binding, unit) then
          pick = slot
          break
        end
      end
      if not pick then
        for _, slot in ipairs(slots) do
          if not slot.unit and not slot.binding then
            pick = slot
            break
          end
        end
      end
      if pick then
        pick.unit = unit
        placed[unit] = true
      end
    end
  end
  return slots
end

--- Short description of what a row's click does.
function StingList.Describe(binding)
  if not binding then
    return "Can't target this mob from the list. Click to highlight its nameplate."
  end
  if binding.kind == "ref" then
    return "Left-click targets " .. binding.ref .. ". Right-click casts Serpent Sting on it."
  end
  if binding.kind == "learn" then
    local left = binding.target and "Left-click learns this mob's name quietly."
      or "Target this mob, then left-click its row to learn its name quietly."
    if binding.cast then
      return left .. " Right-click pings it to learn the name, which your group can see."
    end
    return left
  end
  if binding.shared then
    return "Left-click targets a mob named " .. binding.name .. " and steps to the next one on each click. "
      .. "Right-click casts Serpent Sting on one of them."
  end
  return "Left-click targets " .. binding.name .. ". Right-click also casts Serpent Sting."
end

--- Short label on the right of a row. copies is how many mobs share its name.
function StingList.Cue(binding, copies)
  if not binding then return "find" end
  if binding.kind == "ref" then return binding.ref end
  if binding.kind == "learn" then return binding.target and "learn" or "?" end
  if copies and copies > 1 then return "x" .. copies end
  if binding.shared and copies == nil then return "x2" end
  return "name"
end

--- Keys that are safe to borrow while hovering a row.
function StingList.HoverKey(key)
  if type(key) ~= "string" then return nil end
  key = key:upper():match("^%s*(.-)%s*$")
  if key == "" or key:find("[%s:\"']") then return nil end
  local base = key:match("([^%-]+)$") or key
  if base == "BUTTON1" or base == "BUTTON2" or base == "ESCAPE" then return nil end
  return key
end

-- Nameplate bar ---------------------------------------------------------------

local function secret(v)
  if issecretvalue then
    local ok, s = pcall(issecretvalue, v)
    return ok and s == true
  end
  return false
end

local function field(t, key)
  if t == nil or secret(t) or type(t) ~= "table" then return nil end
  local ok, v = pcall(rawget, t, key)
  if not ok or v == nil or secret(v) or type(v) ~= "table" then return nil end
  return v
end

local function call(f, method, ...)
  local ok, v = pcall(function(...) return f[method](f, ...) end, ...)
  if not ok or v == nil or secret(v) then return nil end
  return v
end

local function usable(f)
  if not f or type(f.GetParent) ~= "function" then return false end
  if f.IsForbidden and call(f, "IsForbidden") then return false end
  if f.CanBeAccessedInContext and call(f, "CanBeAccessedInContext") == false then return false end
  if f.IsAnchoringRestricted and call(f, "IsAnchoringRestricted") then return false end
  return true
end

--- Whether f sits under plate. With shown, every frame on the way must be visible.
local function under(f, plate, shown)
  for _ = 1, 12 do
    if f == nil or secret(f) then return false end
    if f == plate then return true end
    if shown then
      if call(f, "IsShown") == false then return false end
      local a = call(f, "GetAlpha")
      if type(a) == "number" and a <= 0 then return false end
      if call(f, "IsIgnoringParentAlpha") then
        local p = call(f, "GetParent")
        return p ~= nil and under(p, plate, false)
      end
    end
    f = call(f, "GetParent")
  end
  return false
end

local function visible(f, plate)
  return usable(f) and under(f, plate, true)
end

local BAR_KEYS = { "healthBar", "HealthBar", "health", "Health", "HealthBarsContainer", "healthbar" }

local function namedBar(owner, plate)
  if not owner then return nil end
  for _, key in ipairs(BAR_KEYS) do
    local bar = field(owner, key)
    if bar and visible(bar, plate) then
      local inner = field(bar, "healthBar")
      if inner and visible(inner, plate) then return inner end
      return bar
    end
  end
end

local function children(f)
  local ok, list = pcall(function() return { f:GetChildren() } end)
  return ok and list or {}
end

local function barSize(f)
  local w, h = call(f, "GetWidth"), call(f, "GetHeight")
  if type(w) ~= "number" or type(h) ~= "number" then return 1 end
  if w < 20 or h < 2 or w > 600 or h > 80 or w < h * 2 then return nil end
  return w * h
end

local function search(f, plate, depth, skip, best)
  if depth > 4 or f == nil or secret(f) or skip[f] or not usable(f) then return best end
  if call(f, "IsShown") == false then return best end
  local a = call(f, "GetAlpha")
  if type(a) == "number" and a <= 0 then return best end
  local kind = call(f, "GetObjectType")
  if kind == "AuraContainer" or kind == "AuraButton" then return best end
  local named = namedBar(f, plate)
  if named and not skip[named] then return { bar = named, size = math.huge } end
  if kind == "StatusBar" then
    local size = barSize(f)
    if size and (not best or size > best.size) then best = { bar = f, size = size } end
    return best
  end
  for _, child in ipairs(children(f)) do
    best = search(child, plate, depth + 1, skip, best)
    if best and best.size == math.huge then return best end
  end
  return best
end

--- The health bar a nameplate actually shows, including one drawn by a nameplate addon.
-- skip holds frames to ignore, such as Rotator's own badges.
function StingList.PlateBar(plate, skip)
  skip = skip or {}
  local custom = field(plate, "unitFrame")
  local bar = custom and namedBar(custom, plate)
  if bar then return bar end

  local game = field(plate, "UnitFrame")
  bar = game and namedBar(game, plate)
  if bar then return bar end

  -- Some addons expose their bar as a health-named field on the plate.
  local ok, found = pcall(function()
    for key, v in pairs(plate) do
      if type(key) == "string" and key:lower():find("health", 1, true) and not secret(v) and type(v) == "table"
        and visible(v, plate) then
        return v
      end
    end
  end)
  if ok and found then return found end

  local best
  for _, child in ipairs(children(plate)) do
    if not secret(child) and child ~= game then
      best = search(child, plate, 1, skip, best)
      if best and best.size == math.huge then break end
    end
  end
  if best then return best.bar end

  if custom and visible(custom, plate) then return custom end
  if game and usable(game) and under(game, plate, false) then
    local container = field(game, "HealthBarsContainer")
    if container and usable(container) and under(container, plate, false) then return container end
    return game
  end
  return plate
end
