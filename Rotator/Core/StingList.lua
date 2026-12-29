local ADDON_NAME, ns = ...

ns.StingList = ns.StingList or {}
local StingList = ns.StingList

-- Pure rules for the per-mob Serpent Sting list. UI/StingList.lua draws them.
StingList.MAX_ROWS = 8
-- Spare rows carry clicks for enemies that may join after combat starts.
StingList.MAX_SPARES = 3
StingList.MAX_SLOTS = StingList.MAX_ROWS + StingList.MAX_SPARES
StingList.REMEMBER = 60
StingList.MAX_PLATES = 40
StingList.MACRO_LIMIT = 255

--- Whether a nameplate unit belongs on the list.
-- info: exists, hostile, dead, tapped, fighting, target, inRange
function StingList.Eligible(info, includeNearby, playerFighting)
  if not info or not info.exists or not info.hostile or info.dead then return false end
  if info.target then return true end
  if info.tapped then return false end
  if info.fighting then return true end
  return includeNearby == true and playerFighting == true and info.inRange == true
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
    for i, slot in ipairs(slots) do slot.unit = i <= StingList.MAX_ROWS and order[i] or nil end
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
        local unbound = 0
        for _, slot in ipairs(slots) do
          if not slot.binding then
            unbound = unbound + 1
            if unbound > StingList.MAX_ROWS then break end
            if not slot.unit then
              pick = slot
              break
            end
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

--- Names to prepare spare rows for before combat.
-- bound: names already on a row. visible: other enemies in view, one per enemy.
-- recent: { [name] = lastSeen }.
function StingList.Spares(bound, visible, recent, now, limit)
  limit = limit or StingList.MAX_SPARES
  local out, taken = {}, {}
  for _, name in ipairs(bound or {}) do taken[name] = true end
  local function add(name)
    name = StingList.SafeName(name)
    if name and #out < limit then
      out[#out + 1] = name
      taken[name] = true
    end
  end
  for _, name in ipairs(visible or {}) do add(name) end
  local remembered = {}
  for name, seen in pairs(recent or {}) do
    if not taken[name] and now - seen <= StingList.REMEMBER then remembered[#remembered + 1] = name end
  end
  table.sort(remembered, function(a, b)
    if recent[a] ~= recent[b] then return recent[a] > recent[b] end
    return a < b
  end)
  for _, name in ipairs(remembered) do add(name) end
  return out
end

--- Short description of what a row's click does.
function StingList.Describe(binding)
  if not binding then
    return "Can't target this mob from the list. Click to highlight its nameplate."
  end
  if binding.kind == "ref" then
    return "Left-click targets " .. binding.ref .. ". Right-click casts Serpent Sting on it."
  end
  if binding.shared then
    return "Targets a mob named " .. binding.name .. " (several share this name). Right-click also casts Serpent Sting."
  end
  return "Left-click targets " .. binding.name .. ". Right-click also casts Serpent Sting."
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
