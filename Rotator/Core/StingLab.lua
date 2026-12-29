local ADDON_NAME, ns = ...

ns.StingLab = ns.StingLab or {}
local Lab = ns.StingLab
local StingList = ns.StingList

-- Experimental ways to reach a mob from a fixed row. UI/StingLab.lua runs them.
Lab.ROWS = 8
Lab.ROUND = 4

-- Earlier tests. Their results stay viewable.
Lab.RETIRED = {
  { id = "control", title = "Control: raid marker" },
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
  { id = "marker", title = "Name from a raid marker" },
  { id = "ping", title = "Name from a ping or emote" },
  { id = "traits", title = "Match names by traits" },
  { id = "present", title = "Learned mobs nearby" },
  { id = "probe", title = "Identity probe" },
}

Lab.MODES = {
  {
    id = "flow", title = "Ping, target, and Sting",
    how = "Before combat, click each row once to ping it. Then left-click targets that mob and right-click casts Sting on it. Try both before and during combat.",
  },
  {
    id = "twins", title = "Same-named mobs",
    how = "Ping two mobs with the same name. Left-click steps to the next copy of that name. Right-click tries to reach this row's copy and cast Sting.",
  },
  {
    id = "reuse", title = "Ping once per mob type",
    how = "Ping one mob of each type. Rows that look the same reuse that name in this dungeon. Left-click targets and right-click casts Sting.",
  },
  {
    id = "quiet", title = "Quiet feedback commands",
    how = "Left-click a row to try the next command on its mob and read the game's reply. Right-click tries trade and inspect. Only you see these replies.",
  },
  {
    id = "whisper", title = "Name of your target",
    how = "Target a mob, then left-click its row to whisper yourself its name. Casting on a mob also checks whether the cast reports its name.",
  },
}

-- Commands on a nameplate unit whose reply only reaches the player.
Lab.QUIET = {
  { id = "uninvite", slash = "SLASH_UNINVITE1", fallback = "/uninvite" },
  { id = "promote", slash = "SLASH_PROMOTE1", fallback = "/promote" },
  { id = "maintank", slash = "SLASH_MAINTANKON1", fallback = "/maintank" },
  { id = "follow", slash = "SLASH_FOLLOW1", fallback = "/follow" },
  { id = "duel", slash = "SLASH_DUEL1", fallback = "/duel" },
}

Lab.QUIET_REPLIES = {
  { "ERR_TARGET_NOT_IN_GROUP_S", "%s is not in your party." },
  { "ERR_TARGET_NOT_IN_INSTANCE_S", "%s is not in your instance." },
  { "ERR_BAD_PLAYER_NAME_S", "Cannot find player '%s'." },
  { "ERR_CHAT_PLAYER_NOT_FOUND_S", "No player named '%s' is currently playing." },
  { "ERR_INITIATE_TRADE_S", "You have requested to trade with %s." },
  { "ERR_ALREADY_IN_GROUP_S", "%s is already in a group." },
  { "ERR_PLAYER_BUSY_S", "%s is busy right now." },
  { "AUTOFOLLOWSTART", "Following %s." },
  { "AUTOFOLLOWSTOP", "You stop following %s." },
  { "AUTOFOLLOWSTOPCOMBAT", "You stop moving to attack %s" },
  { "ROLE_REMOVED_INFORM", "%s no longer has a selected role." },
}

Lab.WHISPER_TAG = "rotlab:"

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

function Lab.PingText(unit)
  return "/ping [@" .. unit .. "] 1"
end

--- Clear the target, then pick the name `copy` times.
function Lab.PickText(name, copy)
  local lines = { "/cleartarget" }
  for _ = 1, math.max(1, copy or 1) do lines[#lines + 1] = "/targetexact " .. name end
  return table.concat(lines, "\n")
end

function Lab.QuietText(cmd, unit)
  return (cmd.command or cmd.fallback) .. " " .. unit
end

--- Whisper yourself the name of your current target.
function Lab.WhisperText(me, slash)
  if type(me) ~= "string" or me == "" then return nil end
  return (slash or "/cw") .. " " .. (me:gsub(" ", "-")) .. " " .. Lab.WHISPER_TAG .. "%t"
end

--- Secure actions for one row. ctx: spell, name, copy, quiet, whisper.
function Lab.Actions(id, unit, ctx)
  ctx = ctx or {}
  local spell = ctx.spell or "Serpent Sting"
  local name = StingList.SafeName(ctx.name)
  local left, right
  if not Lab.Find(id) then return nil end
  if id == "quiet" then
    left = ctx.quiet and macro(Lab.QuietText(ctx.quiet, unit)) or {}
    right = {}
  elseif not name and id == "whisper" then
    left = ctx.whisper and macro(ctx.whisper) or {}
    right = left
  elseif not name then
    left = macro(Lab.PingText(unit))
    right = left
  elseif id ~= "twins" then
    local pick = Lab.PickText(name, 1)
    left, right = macro(pick), macro(pick .. "\n/cast [harm,nodead] " .. spell)
  else
    left = macro("/cleartarget [dead]\n/targetexact " .. name)
    right = macro(Lab.PickText(name, ctx.copy) .. "\n/cast [harm,nodead] " .. spell)
  end
  for _, a in ipairs({ left, right }) do
    if a.macrotext and #a.macrotext > StingList.MACRO_LIMIT then return nil end
  end
  return left, right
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

--- Name from a ping chat line.
function Lab.PingMessage(text, formats)
  for _, fmt in ipairs(formats or {}) do
    local f = Lab.Fields(text, fmt)
    local name = f and StingList.SafeName(Lab.Plain(f[1]))
    if name then return name end
  end
end

--- Name inside a local reply. The unit token itself doesn't count.
function Lab.QuietMessage(text, formats, unit)
  for _, fmt in ipairs(formats or {}) do
    local f = Lab.Fields(text, fmt)
    local name = f and StingList.SafeName(Lab.Plain(f[1]))
    if name and name:lower() ~= (unit or ""):lower() and not name:lower():match("^nameplate%d+$") then
      return name
    end
  end
end

function Lab.WhisperMessage(text)
  if type(text) ~= "string" then return nil end
  local tag = Lab.WHISPER_TAG
  if text:sub(1, #tag) ~= tag then return nil end
  local name = Lab.Plain(text:sub(#tag + 1))
  if not name or name == "%t" or name:match("^<.*>$") then return nil end
  return StingList.SafeName(name)
end

function Lab.KillMessage(text)
  if type(text) ~= "string" then return nil end
  return StingList.SafeName(Lab.Plain(text:match("^(.-) dies, you gain")))
end

--- What a mob looks like through the values the game leaves readable.
function Lab.Look(t)
  if not t or not t.level or not t.kind then return nil end
  return table.concat({ t.level, t.kind, tostring(t.power or "-"), t.flags or "", t.faction or "", t.extra or "" }, "|")
end

--- Remember that a look belongs to a name. Returns true when something new was learned.
function Lab.LearnLook(looks, look, name)
  name = StingList.SafeName(name)
  if not look or not name then return false end
  local names = looks[look]
  if type(names) ~= "table" then
    names = {}
    looks[look] = names
  end
  if names[name] then return false end
  names[name] = true
  return true
end

--- The one name known for a look, or nil and how many names share it.
function Lab.LookName(looks, look)
  local names = look and looks[look]
  if type(names) ~= "table" then return nil, 0 end
  local found, count = nil, 0
  for name in pairs(names) do
    found, count = name, count + 1
  end
  if count == 1 then return found, 1 end
  return nil, count
end

--- Pair a finished fight when it had one look and one name.
function Lab.LearnFight(looks, seen, names)
  local look, lookCount, name, nameCount = nil, 0, nil, 0
  for l in pairs(seen) do look, lookCount = l, lookCount + 1 end
  for n in pairs(names) do name, nameCount = n, nameCount + 1 end
  if lookCount ~= 1 or nameCount ~= 1 or look == "?" then return false end
  return Lab.LearnLook(looks, look, name)
end

--- Position of each row among rows sharing its name, and how many share it.
-- rows: list of { unit, name } in display order.
function Lab.Copies(rows)
  local count, out = {}, {}
  for _, r in ipairs(rows) do
    if r.name then
      count[r.name] = (count[r.name] or 0) + 1
      out[r.unit] = { index = count[r.name], name = r.name }
    end
  end
  for _, c in pairs(out) do c.total = count[c.name] end
  return out
end

--- Which copy each row should try. learned[name][copy] is the unit that copy reached.
function Lab.Assign(rows, learned)
  local copies = Lab.Copies(rows)
  local taken, out = {}, {}
  learned = learned or {}
  for _, r in ipairs(rows) do
    local c = copies[r.unit]
    local order = c and learned[c.name]
    if order then
      for k = 1, c.total do
        if order[k] == r.unit then
          out[r.unit] = k
          taken[c.name] = taken[c.name] or {}
          taken[c.name][k] = true
          break
        end
      end
    end
  end
  for _, r in ipairs(rows) do
    local c = copies[r.unit]
    if c and not out[r.unit] then
      taken[c.name] = taken[c.name] or {}
      for k = 1, c.total do
        if not taken[c.name][k] then
          out[r.unit], taken[c.name][k] = k, true
          break
        end
      end
    end
  end
  return out, copies
end

--- Judge a target or cast attempt on a named row.
-- a.hit: whether the target is now this row's mob (nil if hidden).
-- a.cast: whether this was a cast. a.sent: whether a cast went out.
-- a.other: the row number reached instead, if known. a.twin: that row has the same name.
function Lab.Judge(a)
  if a.cast and not a.sent then return "failed", "No cast went out for " .. a.name .. "." end
  if a.hit == nil then return "check", "The game hid which mob was targeted. Look at the screen." end
  if a.hit then
    return "worked", (a.cast and "Cast Sting on " or "Targeted ") .. "this row's mob as " .. a.name .. "."
  end
  if a.other then
    if a.twin then return "failed", "Reached row " .. a.other .. ", another " .. a.name .. "." end
    return "failed", a.name .. " reached row " .. a.other .. " instead."
  end
  if a.any then return "failed", a.name .. " reached a different mob." end
  return "failed", a.name .. " was not found."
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
  r.log = r.log or {}
  table.insert(r.log, 1, (side and (side .. " ") or "") .. verdict .. (combat and " (combat)" or "") .. ": " .. detail)
  while #r.log > 8 do table.remove(r.log) end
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
  local keys = {}
  for k in pairs(r.sides) do keys[#keys + 1] = k end
  table.sort(keys)
  local parts = {}
  for _, side in ipairs(keys) do
    local t = r.sides[side]
    parts[#parts + 1] = string.format("%s %d/%d/%d", side, t.worked, t.failed, t.check)
  end
  return table.concat(parts, ", ")
end
