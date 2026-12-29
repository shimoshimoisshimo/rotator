local ADDON_NAME, ns = ...

ns.StingLab = ns.StingLab or {}
local Lab = ns.StingLab
local StingList = ns.StingList

-- Experimental ways to reach a mob from a fixed row. UI/StingLab.lua runs them.
Lab.ROWS = 8
Lab.MAX_NAMES = 24

Lab.ROUND = 3

-- Earlier tests. Their results stay viewable.
Lab.RETIRED = {
  { id = "focus", title = "Focus bridge" },
  { id = "attack", title = "Start attack bridge" },
  { id = "action", title = "Action bar cast" },
  { id = "chain", title = "Assist and chained tokens" },
  { id = "spelling", title = "Other token spellings" },
  { id = "pin", title = "Pin the nameplate" },
  { id = "nametoken", title = "Name as a unit token" },
  { id = "namecast", title = "Cast Sting by name" },
  { id = "namefocus", title = "Focus by name" },
  { id = "namepet", title = "Pet attack by name" },
  { id = "names", title = "Learned mob names" },
  { id = "cycle", title = "Name cycle button" },
  { id = "allies", title = "Ally and boss targets" },
  { id = "pet", title = "Pet attack bridge" },
  { id = "pending", title = "Pending spell target" },
}

Lab.MODES = {
  {
    id = "control", title = "Control: raid marker", kind = "plate",
    how = "Left-click a row to put a raid marker on that mob. Right-click clears it. This one is known to work.",
  },
  {
    id = "marker", title = "Name from a raid marker", kind = "plate",
    how = "Before combat, left-click a row to mark its mob. If the marker message names it, that row then targets (left) and casts Sting (right).",
  },
  {
    id = "ping", title = "Name from a ping or emote", kind = "plate",
    how = "Before combat, left-click a row to ping its mob or right-click to point at it. A revealed name then targets (left) and casts Sting (right).",
  },
  {
    id = "traits", title = "Match names by traits", kind = "plate",
    how = "Rows guess their name from level, type, and power. Left-click targets, right-click casts. A miss before combat moves that row to the next guess.",
  },
  {
    id = "present", title = "Learned mobs nearby", kind = "name",
    how = "Lists learned mobs the game says are nearby by creature ID. Left-click targets, right-click casts Sting.",
  },
  {
    id = "probe", title = "Identity probe", kind = "plate",
    how = "Left-click a row to print what the game reveals about that mob. Right-click tries to pass its hidden name into a button attribute.",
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

--- Secure actions for one row. ctx: spell, marker, name, ping, emote.
function Lab.Actions(id, unit, ctx)
  ctx = ctx or {}
  local spell = ctx.spell or "Serpent Sting"
  local name = StingList.SafeName(ctx.name)
  local left, right
  if id == "control" then
    left = { type = "raidtarget", action = "set", marker = ctx.marker or 1 }
    right = { type = "raidtarget", action = "clear", marker = ctx.marker or 1 }
  elseif id == "marker" or id == "ping" or id == "traits" then
    local binding = name and StingList.Binding(nil, name, false, spell)
    if binding then
      left, right = macro("/cleartarget\n/targetexact " .. name), macro(binding.cast)
    elseif id == "ping" then
      left = macro("/ping [@" .. unit .. "] " .. (ctx.ping or "1"))
      right = macro((ctx.emote or "/point") .. " " .. unit)
    else
      left = { type = "raidtarget", action = "set", marker = ctx.marker or 1 }
      right = { type = "raidtarget", action = "clear", marker = ctx.marker or 1 }
    end
  elseif id == "present" then
    local binding = StingList.Binding(nil, name, false, spell)
    if not binding then return nil end
    left, right = macro("/cleartarget\n/targetexact " .. name), macro(binding.cast)
  elseif id == "probe" then
    left, right = {}, {}
  else
    return nil
  end
  for _, a in ipairs({ left, right }) do
    if a.macrotext and #a.macrotext > StingList.MACRO_LIMIT then return nil end
  end
  return left, right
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
  for _, side in ipairs({ "left", "right", "marker", "ping", "emote" }) do
    local t = r.sides[side]
    if t then parts[#parts + 1] = string.format("%s %d/%d/%d", side, t.worked, t.failed, t.check) end
  end
  return table.concat(parts, ", ")
end

--- Strip color codes, textures, and links so a name inside chat text can be used.
function Lab.Plain(text)
  if type(text) ~= "string" then return nil end
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", "")
  text = text:gsub("|T.-|t", ""):gsub("|A.-|a", "")
  text = text:gsub("|H.-|h(.-)|h", "%1")
  return (text:match("^%s*(.-)%s*$"))
end

--- Capture every argument of a Blizzard format string, in argument order.
function Lab.Fields(text, fmt)
  if type(text) ~= "string" or type(fmt) ~= "string" then return nil end
  local order, out, i, n = {}, {}, 1, 0
  while i <= #fmt do
    local s, e, pos, kind = fmt:find("^%%(%d)%$([sd])", i)
    if not s then
      s, e, kind = fmt:find("^%%([sd])", i)
      pos = nil
    end
    if s then
      n = n + 1
      order[#order + 1] = tonumber(pos) or n
      out[#out + 1] = kind == "d" and "(%d+)" or "(.+)"
      i = e + 1
    else
      out[#out + 1] = (fmt:sub(i, i):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
      i = i + 1
    end
  end
  if n == 0 then return nil end
  local caps = { text:match("^" .. table.concat(out) .. "$") }
  if #caps == 0 then return nil end
  local fields = {}
  for k, v in ipairs(caps) do fields[order[k]] = v end
  return fields
end

--- Name and marker index from the chat line that announces a raid marker.
function Lab.MarkerMessage(text, fmt)
  fmt = fmt or "|Hplayer:%s|h[%s]|h sets |TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:0|t on %s."
  local f = Lab.Fields(text, fmt)
  if not f and type(text) == "string" then
    f = Lab.Fields((text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), fmt)
  end
  if not f then return nil end
  return StingList.SafeName(Lab.Plain(f[4])), tonumber(f[3])
end

--- Name from a ping chat line.
function Lab.PingMessage(text, formats)
  for _, fmt in ipairs(formats or {}) do
    local f = Lab.Fields(text, fmt)
    local name = f and StingList.SafeName(Lab.Plain(f[1]))
    if name then return name end
  end
end

--- Name from an emote line such as "You point at Defias Thug."
function Lab.EmoteMessage(text, target, sender)
  target = StingList.SafeName(Lab.Plain(target))
  if target and target ~= sender then return target end
  if type(text) ~= "string" then return nil end
  local name = text:match("^You point at (.+)%.$") or text:match("^You wave at (.+)%.$")
  return StingList.SafeName(Lab.Plain(name))
end

-- Traits -----------------------------------------------------------------------

local TRAITS = { "level", "kind", "power", "flags", "faction", "widget" }
local WEIGHT = { level = 3, kind = 2, power = 2, flags = 1, faction = 1, widget = 1 }

function Lab.Signature(t)
  local parts = {}
  for _, k in ipairs(TRAITS) do parts[#parts + 1] = tostring(t[k] or "") end
  parts[#parts + 1] = table.concat(t.buffs or {}, ",")
  return table.concat(parts, ":")
end

--- How alike two trait sets are. Higher is closer.
function Lab.Score(a, b)
  local score = 0
  for _, k in ipairs(TRAITS) do
    if a[k] ~= nil and b[k] ~= nil then
      score = score + (a[k] == b[k] and WEIGHT[k] or -WEIGHT[k])
    end
  end
  if a.buffs and b.buffs then
    local seen = {}
    for _, id in ipairs(a.buffs) do seen[id] = true end
    for _, id in ipairs(b.buffs) do
      if seen[id] then score = score + 3 end
    end
  end
  return score
end

function Lab.Mob(mobs, name)
  local m = mobs[name]
  if type(m) ~= "table" then
    m = {}
    mobs[name] = m
  end
  m.traits = type(m.traits) == "table" and m.traits or {}
  return m
end

function Lab.Pair(mobs, name, t)
  name = StingList.SafeName(name)
  if not name or not t then return false end
  local m = Lab.Mob(mobs, name)
  local sig = Lab.Signature(t)
  local entry = m.traits[sig]
  if not entry then
    local count, oldest = 0, nil
    for k, e in pairs(m.traits) do
      count = count + 1
      if not oldest or (e.n or 0) < (m.traits[oldest].n or 0) then oldest = k end
    end
    if count >= 8 and oldest then m.traits[oldest] = nil end
    entry = { t = t, n = 0 }
    m.traits[sig] = entry
  end
  entry.n = entry.n + 1
  if t.kind then m.kind = m.kind or t.kind end
  return true
end

--- Pair a finished fight's names with the traits seen on the mobs in it.
-- seen: list of trait tables. fought: list of { name, kind }.
function Lab.PairFight(mobs, seen, fought)
  local sigs, bySig = {}, {}
  for _, t in ipairs(seen or {}) do
    local sig = Lab.Signature(t)
    if not bySig[sig] then
      bySig[sig] = t
      sigs[#sigs + 1] = t
    end
  end
  local list, dup = {}, {}
  for _, f in ipairs(fought or {}) do
    if f.name and not dup[f.name] then
      dup[f.name] = true
      list[#list + 1] = f
    end
  end
  if #sigs == 0 or #list == 0 then return 0 end
  if #list == 1 then
    if #sigs > 2 then return 0 end
    local n = 0
    for _, t in ipairs(sigs) do
      if not list[1].kind or not t.kind or list[1].kind == t.kind then
        Lab.Pair(mobs, list[1].name, t)
        n = n + 1
      end
    end
    return n
  end
  local namesByKind, sigsByKind = {}, {}
  for _, f in ipairs(list) do
    local k = f.kind or "?"
    namesByKind[k] = namesByKind[k] or {}
    table.insert(namesByKind[k], f.name)
  end
  for _, t in ipairs(sigs) do
    local k = t.kind or "?"
    sigsByKind[k] = sigsByKind[k] or {}
    table.insert(sigsByKind[k], t)
  end
  local n = 0
  for k, group in pairs(namesByKind) do
    if k ~= "?" and #group == 1 and sigsByKind[k] and #sigsByKind[k] <= 2 then
      for _, t in ipairs(sigsByKind[k]) do
        Lab.Pair(mobs, group[1], t)
        n = n + 1
      end
    end
  end
  return n
end

--- Candidate names for a mob, best first.
-- opts.present: set of names known nearby, or nil when unknown.
-- opts.skip: set of names already ruled out for this mob.
function Lab.Candidates(mobs, list, t, opts)
  opts = opts or {}
  local out = {}
  for i, e in ipairs(list or {}) do
    local name = e.name
    local m = mobs[name] or {}
    local absent = opts.present and m.creatureID and not opts.present[name]
    if not absent and not (opts.skip and opts.skip[name]) then
      local best
      for _, entry in pairs(m.traits or {}) do
        local s = Lab.Score(t, entry.t) + math.min(entry.n or 0, 3) * 0.1
        if not best or s > best then best = s end
      end
      if not best then
        best = 0
        if m.kind and t.kind then best = m.kind == t.kind and 1 or -2 end
      end
      if opts.present then best = best + (opts.present[name] and 4 or -4) end
      out[#out + 1] = { name = name, score = best, order = i }
    end
  end
  table.sort(out, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return a.order < b.order
  end)
  return out
end

--- Whether the best candidate stands clearly ahead.
function Lab.Confident(cands)
  local a, b = cands[1], cands[2]
  if not a then return false end
  if a.score < 5 then return false end
  return not b or a.score - b.score >= 2
end
