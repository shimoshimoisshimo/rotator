local ADDON_NAME, ns = ...

ns.StingLab = ns.StingLab or {}
local Lab = ns.StingLab
local StingList = ns.StingList

-- Experimental ways to reach a mob from a fixed row. UI/StingLab.lua runs them.
Lab.ROWS = 8
Lab.MAX_NAMES = 24

Lab.ALLIES = {
  "pettarget",
  "party1target", "party2target", "party3target", "party4target",
  "partypet1target", "partypet2target", "partypet3target", "partypet4target",
  "focus", "focustarget",
  "boss1", "boss2", "boss3", "boss4", "boss5",
}

Lab.ROUND = 2

-- First-round tests that failed in game. Their results stay viewable.
Lab.RETIRED = {
  { id = "focus", title = "Focus bridge" },
  { id = "attack", title = "Start attack bridge" },
  { id = "action", title = "Action bar cast" },
  { id = "chain", title = "Assist and chained tokens" },
  { id = "spelling", title = "Other token spellings" },
  { id = "pin", title = "Pin the nameplate" },
  { id = "nametoken", title = "Name as a unit token" },
}

Lab.MODES = {
  {
    id = "control", title = "Control: raid marker", kind = "plate",
    how = "Left-click a row to put a raid marker on that mob. Right-click clears it. This one is known to work.",
  },
  {
    id = "namecast", title = "Cast Sting by name", kind = "name",
    how = "Target a different mob, then right-click a row or press your Sting key over it to try /cast [@name] Sting. Left-click tries /startattack name.",
  },
  {
    id = "namefocus", title = "Focus by name", kind = "name",
    how = "Left-click tries /focus name. Right-click focuses that name and casts Sting on focus, leaving your target alone.",
  },
  {
    id = "namepet", title = "Pet attack by name", kind = "name",
    how = "Needs your pet out. Left-click tries /petattack name. Right-click tries /assist name.",
  },
  {
    id = "names", title = "Learned mob names", kind = "name",
    how = "Rows use nearby mob names, or names from your last fight where names are hidden. Left-click targets, right-click casts Sting.",
  },
  {
    id = "cycle", title = "Name cycle button", kind = "cycle",
    how = "One button steps through the same names. Left-click targets the next name, right-click also casts Sting.",
  },
  {
    id = "allies", title = "Ally and boss targets", kind = "ally",
    how = "Rows show your pet's, party's, focus, and boss targets. Left-click targets. Right-click or your Sting key casts Sting.",
  },
  {
    id = "pet", title = "Pet attack bridge", kind = "plate",
    how = "Needs your pet out. Left-click tries /petattack on the mob. Right-click tries the pet bar's Attack action.",
  },
  {
    id = "pending", title = "Pending spell target", kind = "plate",
    how = "Click Prime Sting so the cursor waits for a target, then click a row. If it does not wait, right-click Prime Sting.",
  },
}

function Lab.Find(key)
  if key == nil then return nil end
  local n = tonumber(key)
  if n and Lab.MODES[n] then return Lab.MODES[n], n end
  key = tostring(key):lower()
  for i, mode in ipairs(Lab.MODES) do
    if mode.id == key then return mode, i end
  end
end

function Lab.Step(index, delta)
  local count = #Lab.MODES
  return ((index - 1 + delta) % count) + 1
end

local function macro(text)
  return { type = "macro", macrotext = text }
end

--- Secure actions for one row. ctx: spell, petSlot, marker, name.
function Lab.Actions(id, unit, ctx)
  ctx = ctx or {}
  local spell = ctx.spell or "Serpent Sting"
  local name = StingList.SafeName(ctx.name)
  local left, right
  if id == "control" then
    left = { type = "raidtarget", action = "set", marker = ctx.marker or 1 }
    right = { type = "raidtarget", action = "clear", marker = ctx.marker or 1 }
  elseif id == "pet" then
    left = macro("/petattack [@" .. unit .. "]")
    right = { type = "pet", action = ctx.petSlot or 1 }
  elseif id == "pending" then
    left = { type = "target" }
    right = left
  elseif id == "allies" then
    left = { type = "target" }
    right = { type = "spell", spell = spell }
  elseif id == "names" or id == "cycle" then
    local binding = StingList.Binding(nil, name, false, spell)
    if not binding then return nil end
    left, right = macro(binding.target), macro(binding.cast)
  elseif id == "namecast" then
    if not name or name:find(",") then return nil end
    left = macro("/startattack " .. name)
    right = macro("/cast [@" .. name .. "] " .. spell)
  elseif id == "namefocus" then
    if not name then return nil end
    left = macro("/focus " .. name)
    right = macro("/clearfocus\n/focus " .. name .. "\n/cast [@focus,harm,nodead] " .. spell)
  elseif id == "namepet" then
    if not name then return nil end
    left = macro("/petattack " .. name)
    right = macro("/assist " .. name)
  else
    return nil
  end
  for _, a in ipairs({ left, right }) do
    if a.macrotext and #a.macrotext > StingList.MACRO_LIMIT then return nil end
  end
  return left, right
end

--- Names to put on rows: nearby mobs when their names are readable, else the last fight's.
function Lab.Pick(nearby, recent, learned)
  local out, seen = {}, {}
  local function add(list)
    for _, e in ipairs(list or {}) do
      local name = StingList.SafeName(e.name)
      if name and not seen[name] and #out < Lab.ROWS then
        seen[name] = true
        out[#out + 1] = { name = name, source = e.source }
      end
    end
  end
  add(nearby)
  if #out > 0 then return out end
  add(recent)
  if #out > 0 then return out end
  add(learned)
  return out
end

--- Judge a targeting-style attempt. before/after: whether the checked unit was the row's mob.
function Lab.Judge(before, after)
  if before then return "check", "It was already that mob. Clear it and try again." end
  if after == nil then return "check", "The game hid the answer here. Look at the screen." end
  if after then return "worked", "Reached that mob." end
  return "failed", "Nothing changed."
end

--- Judge a cast attempt.
-- c.sent: a cast went out. c.wasTarget: the mob was your target before.
-- c.nowTarget: the mob is your target after. c.sentName, c.mobName, c.targetName: readable names.
function Lab.JudgeCast(c)
  if not c.sent then return "failed", "No cast went out." end
  if c.wasTarget then return "check", "That mob was already your target. Pick another mob." end
  if c.nowTarget then return "worked", "Cast and targeted that mob." end
  if c.sentName and c.mobName then
    if c.sentName ~= c.mobName then return "failed", "Cast went to " .. c.sentName .. "." end
    if c.targetName == c.mobName then
      return "check", "Your target has the same name. Watch the Sting bar on the row."
    end
    return "worked", "Cast went to " .. c.mobName .. "."
  end
  return "check", "A cast went out. Watch whether the row's Sting bar fills."
end

--- Turn a Blizzard format string into a pattern that captures its first %s.
function Lab.Pattern(fmt)
  if type(fmt) ~= "string" or not fmt:find("%%s") then return nil end
  local p = fmt:gsub("%%%d%$([sd])", "%%%1")
  p = p:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
  local first = true
  p = p:gsub("%%([sd])", function(kind)
    if kind == "d" then return "%d+" end
    if first then first = false return "(.+)" end
    return ".+"
  end)
  if first then return nil end
  return "^" .. p
end

function Lab.Capture(text, fmt)
  local pattern = Lab.Pattern(fmt)
  if not pattern or type(text) ~= "string" then return nil end
  return StingList.SafeName(text:match(pattern))
end

--- Mob name from a kill objective such as "Defias Thug slain: 2/8" or "2/8 Defias Thug slain".
function Lab.Objective(text)
  if type(text) ~= "string" then return nil end
  local name = text:match("^(.-)%s+slain") or text:match("^%d+/%d+%s+(.-)%s+slain")
  if name then name = name:gsub("^%d+/%d+%s+", "") end
  return StingList.SafeName(name)
end

--- Remember a name, newest first.
function Lab.Remember(list, name, source)
  name = StingList.SafeName(name)
  if not name then return false end
  local known = false
  for i = #list, 1, -1 do
    if list[i].name == name then
      known = true
      source = source or list[i].source
      table.remove(list, i)
    end
  end
  table.insert(list, 1, { name = name, source = source or "seen" })
  while #list > Lab.MAX_NAMES do table.remove(list) end
  return not known
end

function Lab.Tally(results, id, verdict, detail, combat, side)
  local r = results[id] or { worked = 0, failed = 0, check = 0 }
  results[id] = r
  r[verdict] = (r[verdict] or 0) + 1
  if side then
    r.sides = r.sides or {}
    local t = r.sides[side] or { worked = 0, failed = 0, check = 0 }
    r.sides[side] = t
    t[verdict] = (t[verdict] or 0) + 1
  end
  r.last = verdict
  r.detail = detail
  r.combat = combat and true or false
  if combat and verdict == "worked" then r.combatWorked = (r.combatWorked or 0) + 1 end
  return r
end

function Lab.Summary(r)
  if not r then return "not tried" end
  local text = string.format("%d worked, %d failed, %d unclear", r.worked or 0, r.failed or 0, r.check or 0)
  if (r.combatWorked or 0) > 0 then text = text .. " (" .. r.combatWorked .. " in combat)" end
  return text
end

function Lab.Sides(r)
  if not r or not r.sides then return nil end
  local parts = {}
  for _, side in ipairs({ "left", "right" }) do
    local t = r.sides[side]
    if t then parts[#parts + 1] = string.format("%s %d/%d/%d", side, t.worked, t.failed, t.check) end
  end
  return table.concat(parts, ", ")
end
