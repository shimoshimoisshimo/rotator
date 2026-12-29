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
    return "Can't target this mob from the list."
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
  if not binding then return "" end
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

local function value(t, key)
  if t == nil or secret(t) or type(t) ~= "table" then return nil end
  local ok, v = pcall(function() return t[key] end)
  if not ok or v == nil or secret(v) then return nil end
  return v
end

local function field(t, key)
  local v = value(t, key)
  if type(v) == "table" then return v end
end

local function call(f, method)
  local ok, v = pcall(function() return f[method](f) end)
  if not ok or v == nil or secret(v) then return nil end
  return v
end

local function usable(f)
  if not f or type(value(f, "GetParent")) ~= "function" then return false end
  if call(f, "IsForbidden") then return false end
  if call(f, "CanBeAccessedInContext") == false then return false end
  return true
end

local function isBar(f)
  return usable(f) and type(value(f, "GetStatusBarTexture")) == "function"
end

--- Whether f is drawn. With plate, f must also sit under that plate.
local function drawn(f, plate)
  local shown = true
  for _ = 1, 12 do
    if f == nil then return plate == nil end
    if plate and f == plate then return true end
    if not plate and f == UIParent then return true end
    if shown then
      if call(f, "IsShown") == false then return false end
      local a = call(f, "GetAlpha")
      if type(a) == "number" and a <= 0 then return false end
      if call(f, "IsIgnoringParentAlpha") then
        if not plate then return true end
        shown = false
      end
    end
    f = call(f, "GetParent")
  end
  return false
end

local BAR_KEYS = { "healthBar", "HealthBar", "health", "Health", "healthbar", "Healthbar" }

local function namedBar(owner)
  if not owner then return nil end
  for _, key in ipairs(BAR_KEYS) do
    local bar = field(owner, key)
    if isBar(bar) then return bar end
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

local function search(f, depth, skip, best)
  if depth > 5 or f == nil or secret(f) or skip[f] or not usable(f) then return best end
  if call(f, "IsShown") == false then return best end
  local a = call(f, "GetAlpha")
  if type(a) == "number" and a <= 0 then return best end
  local kind = call(f, "GetObjectType")
  if kind == "AuraContainer" or kind == "AuraButton" then return best end
  local named = namedBar(f) or namedBar(field(f, "visual"))
  if named and not skip[named] and drawn(named) then return { bar = named, size = math.huge } end
  if isBar(f) then
    local size = barSize(f)
    if size and (not best or size > best.size) then best = { bar = f, size = size } end
    return best
  end
  for _, child in ipairs(children(f)) do
    best = search(child, depth + 1, skip, best)
    if best and best.size == math.huge then return best end
  end
  return best
end

--- Bars drawn by common nameplate addons.
local function addonBar(plate, unit)
  local tp = field(plate, "TPFrame")
  if tp and value(tp, "Active") == true then
    local bar = namedBar(field(tp, "visual"))
    if bar and drawn(bar) then return bar end
  end
  local bar = namedBar(field(plate, "unitFrame"))
  if bar and drawn(bar) then return bar end
  local own = unit and field(field(field(_G, "EllesmereNameplates_NS"), "plates"), unit)
  if own and field(own, "nameplate") == plate then
    bar = namedBar(own)
    if bar and drawn(bar) then return bar end
  end
  for _, child in ipairs(children(plate)) do
    local widgets = not secret(child) and field(child, "widgets")
    if widgets and call(child, "IsShown") ~= false then
      for _, widget in ipairs(widgets) do
        if value(field(widget, "details"), "kind") == "health" then
          bar = field(widget, "statusBar")
          if isBar(bar) and drawn(bar) then return bar end
        end
      end
    end
  end
  local ok, found = pcall(function()
    for key, v in pairs(plate) do
      if type(key) == "string" and key:lower():find("health", 1, true) and not secret(v) and type(v) == "table"
        and isBar(v) and drawn(v) then
        return v
      end
    end
  end)
  if ok then return found end
end

--- The health bar a nameplate actually shows, including one drawn by a nameplate addon.
-- skip holds frames to ignore, such as Rotator's own bars.
function StingList.PlateBar(plate, skip, unit)
  skip = skip or {}
  local bar = addonBar(plate, unit)
  if bar then return bar end

  local game = field(plate, "UnitFrame")
  local stock = namedBar(field(game, "HealthBarsContainer")) or namedBar(game)
  if stock and drawn(stock, plate) then return stock end

  local best
  for _, child in ipairs(children(plate)) do
    if not secret(child) and child ~= game then
      best = search(child, 1, skip, best)
      if best and best.size == math.huge then break end
    end
  end
  if best then return best.bar end
  if stock and call(stock, "IsShown") ~= false then
    -- Keep the bar's place even when something has only faded it.
    local p = call(stock, "GetParent")
    for _ = 1, 12 do
      if p == plate then return stock end
      p = p and call(p, "GetParent")
    end
  end
  if usable(game) and call(game, "GetParent") == plate then return game end
  return plate
end
