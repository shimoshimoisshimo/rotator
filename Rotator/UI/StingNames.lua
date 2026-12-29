local ADDON_NAME, ns = ...

local Names = ns.StingNames
local StingList = ns.StingList

local state = { known = {}, skip = {}, gen = {} }

local function isSecret(v)
  if issecretvalue then
    local ok, secret = pcall(issecretvalue, v)
    if ok and secret then return true end
  end
  return false
end

local function ask(fn, ...)
  if not fn then return nil end
  local ok, v = pcall(fn, ...)
  if not ok or v == nil or isSecret(v) then return nil end
  return v
end

local function yes(fn, ...)
  local v = ask(fn, ...)
  return v == true or v == 1
end

local function plain(v, kind)
  if v == nil or isSecret(v) or type(v) ~= kind then return nil end
  return v
end

local function readable(t)
  if t == nil or isSecret(t) or type(t) ~= "table" then return false end
  if canaccesstable and not yes(canaccesstable, t) then return false end
  return true
end

local function locked()
  return InCombatLockdown and InCombatLockdown() and true or false
end

local function after(delay, fn)
  if C_Timer and C_Timer.After then C_Timer.After(delay, fn) else fn() end
end

local function plateFor(unit)
  if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
  local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
  if not ok or not plate then return nil end
  if plate.IsForbidden and plate:IsForbidden() then return nil end
  return plate
end

local function isTarget(unit)
  if not yes(UnitExists, "target") then return false end
  local a, b = plateFor(unit), plateFor("target")
  if a and b then return a == b end
  return yes(UnitIsUnit, unit, "target")
end

local function enemy(unit)
  return yes(UnitExists, unit) and yes(UnitCanAttack, "player", unit) and not yes(UnitIsDead, unit)
    and not yes(UnitIsPlayer, unit) and not yes(UnitPlayerControlled, unit)
end

local function hidden(unit)
  local ok, name = pcall(UnitName, unit)
  return ok and name ~= nil and isSecret(name)
end

--- The dungeon this is, as a storage key and a display name.
function Names.Dungeon()
  if not GetInstanceInfo then return nil end
  local ok, name, kind, _, _, _, _, _, id = pcall(GetInstanceInfo)
  if not ok then return nil end
  name, kind = plain(name, "string"), plain(kind, "string")
  if not name or (kind ~= "party" and kind ~= "raid" and kind ~= "scenario") then return nil end
  id = plain(id, "number")
  return (id and id > 0) and tostring(id) or name, name
end

local function books()
  RotatorDB = RotatorDB or {}
  if type(RotatorDB.stingNames) ~= "table" then RotatorDB.stingNames = {} end
  return RotatorDB.stingNames
end

local function book(create)
  local key = Names.Dungeon()
  if not key then return nil end
  local all = books()
  if type(all[key]) ~= "table" then
    if not create then return {} end
    all[key] = {}
  end
  return all[key]
end

function Names.Active()
  return StingList.Get("learnNames") ~= false and Names.Dungeon() ~= nil
end

local function lookOf(unit)
  local flags = {}
  if yes(UnitIsBossMob, unit) then flags[#flags + 1] = "boss" end
  if yes(UnitIsLieutenant, unit) then flags[#flags + 1] = "lt" end
  if yes(UnitIsMinion, unit) then flags[#flags + 1] = "minion" end
  if yes(UnitIsQuestBoss, unit) then flags[#flags + 1] = "quest" end
  local widget, bar = ask(UnitWidgetSet, unit), ask(UnitPowerBarID, unit)
  return Names.Look({
    level = plain(ask(UnitLevel, unit), "number"),
    kind = plain(ask(UnitClassification, unit), "string"),
    power = plain(ask(UnitPowerType, unit), "number"),
    flags = table.concat(flags, ","),
    faction = plain(ask(UnitFactionGroup, unit), "string") or "",
    extra = tostring(plain(widget, "number") or 0) .. "/" .. tostring(plain(bar, "number") or 0),
  })
end

--- Whether this unit's name has to be learned.
function Names.Learnable(unit)
  return Names.Active() and enemy(unit) and hidden(unit)
end

--- The learned name for a unit, and whether it was reused from a similar mob.
function Names.For(unit)
  if not Names.Learnable(unit) then return nil end
  local k = state.known[unit]
  if k and k.gen == state.gen[unit] then return k.name, false end
  if state.skip[unit] then return nil end
  local name = Names.Find(book(), lookOf(unit))
  if name then return name, true end
end

function Names.Mixed(unit)
  local b = book()
  return b ~= nil and select(2, Names.Find(b, lookOf(unit))) > 1
end

function Names.SameLook(a, b)
  local look = lookOf(a)
  return look ~= nil and look == lookOf(b)
end

function Names.Skip(unit)
  state.skip[unit] = true
end

function Names.Confirm(unit, name)
  if Names.Learnable(unit) then state.known[unit] = { name = name, gen = state.gen[unit] } end
end

local function remember(unit, gen, name)
  if state.gen[unit] ~= gen or not Names.Learnable(unit) then return false end
  state.known[unit] = { name = name, gen = gen }
  state.skip[unit] = nil
  Names.Learn(book(true), lookOf(unit), name)
  return true
end

local function slash(key, fallback)
  local cmd = _G[key]
  return type(cmd) == "string" and cmd:match("^/%S+$") and cmd or fallback
end

local function me()
  local ok, first, last = pcall(UnitName, "player")
  if not ok then return nil end
  first, last = plain(first, "string"), plain(last, "string")
  if not first then return nil end
  return (last and last ~= "") and (first .. " " .. last) or first
end

--- Click action that teaches the list this unit's name.
function Names.Binding(unit)
  if not Names.Learnable(unit) then return nil end
  local whisper = isTarget(unit) and Names.WhisperText(me(), slash("SLASH_WHISPER1", "/cw")) or nil
  local ping = Names.PingText(unit, slash("SLASH_PING1", "/ping"))
  if C_Ping and C_Ping.IsPingSystemEnabled and ask(C_Ping.IsPingSystemEnabled) == false then ping = nil end
  return Names.LearnBinding(unit, whisper, ping)
end

local function finish(r, name)
  if r.done then return end
  r.done = true
  if name and remember(r.unit, r.gen, name) then
    if state.notify then state.notify("Learned " .. name .. ".") end
    StingList.Refresh()
  elseif state.notify then
    state.notify(r.via == "whisper" and "Couldn't learn that name. Right-click the row to ping it instead."
      or "The ping didn't return a name. Wait a moment and try again.")
  end
end

--- Called just before a learn click runs.
function Names.Begin(binding, button)
  local unit = binding.unit
  local via
  if button == "LeftButton" and binding.target then via = "whisper"
  elseif button == "RightButton" and binding.cast then via = "ping" end
  if not via then return end
  local now = GetTime()
  local r = { unit = unit, gen = state.gen[unit], via = via, at = now }
  local old = state[via]
  if old and not old.done and now - old.at < 1.5 then
    old.done = true
    if via == "ping" or old.unit ~= unit then
      r.done = true
      if state.notify then state.notify("Wait for each name before learning the next.") end
    end
  end
  if via == "whisper" and not isTarget(unit) then r.done = true end
  state[via] = r
  if not r.done then after(1.5, function() finish(r, nil) end) end
end

local function pingFormats()
  local out = {}
  for _, k in ipairs({ "ATTACK", "WARNING", "ON_MY_WAY", "ASSIST", "ALERT_THREAT", "ALERT_NOT_THREAT" }) do
    local fmt = _G["PING_SUBJECT_TYPE_" .. k .. "_UNIT"]
    if type(fmt) == "string" then out[#out + 1] = fmt end
  end
  if #out == 0 then out[1] = "|A:ping_chat_attack:0:0:0:0|aAttack: %s" end
  return out
end

local function killFormats()
  local out = {}
  for _, base in ipairs({ "FIRSTPERSON", "EXHAUSTION1", "EXHAUSTION2", "EXHAUSTION4", "EXHAUSTION5" }) do
    for _, suffix in ipairs({ "", "_GROUP", "_RAID" }) do
      local fmt = _G["COMBATLOG_XPGAIN_" .. base .. suffix]
      if type(fmt) == "string" then out[#out + 1] = fmt end
    end
  end
  if #out == 0 then out[1] = "%s dies, you gain %d experience." end
  return out
end

local function sample()
  local fight = state.fight
  if not fight then return end
  for n = 1, StingList.MAX_PLATES do
    local unit = "nameplate" .. n
    if enemy(unit) and yes(UnitAffectingCombat, unit) then
      fight.seen[lookOf(unit) or "?"] = true
    end
  end
end

local function meterNames(into)
  if not (C_DamageMeter and Enum and Enum.DamageMeterType and Enum.DamageMeterSessionType) then return end
  pcall(function()
    local s = C_DamageMeter.GetCombatSessionFromType(Enum.DamageMeterSessionType.Current, Enum.DamageMeterType.EnemyDamageTaken)
    if not readable(s) or not readable(s.combatSources) then return end
    for _, src in ipairs(s.combatSources) do
      local name = readable(src) and StingList.SafeName(plain(src.name, "string"))
      into[name or "?"] = true
    end
  end)
end

--- Forget the names learned in this dungeon, or everywhere.
function Names.Forget(all)
  local name
  if all then
    books()
    RotatorDB.stingNames = {}
  else
    local key
    key, name = Names.Dungeon()
    if not key then return false end
    books()[key] = nil
  end
  state.known, state.skip = {}, {}
  StingList.Refresh()
  return true, name
end

function Names.Init(notify)
  state.notify = notify
  if state.events then return end
  local events = CreateFrame("Frame")
  state.events = events
  for _, event in ipairs({
    "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_PING", "CHAT_MSG_COMBAT_XP_GAIN", "PLAYER_ENTERING_WORLD",
  }) do
    pcall(events.RegisterEvent, events, event)
  end
  events:SetScript("OnEvent", function(_, event, a)
    if event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
      if not isSecret(a) and a then
        if state.fight and enemy(a) and yes(UnitAffectingCombat, a) then
          state.fight.seen[lookOf(a) or "?"] = true
        end
        state.gen[a] = (state.gen[a] or 0) + 1
        state.known[a], state.skip[a] = nil, nil
      end
    elseif event == "CHAT_MSG_WHISPER_INFORM" then
      local r = state.whisper
      if not r or r.done or GetTime() - r.at > 1.5 or isSecret(a) or not Names.IsWhisper(a) then return end
      finish(r, Names.WhisperMessage(a))
    elseif event == "CHAT_MSG_PING" then
      local r = state.ping
      if not r or r.done or GetTime() - r.at > 1.5 or isSecret(a) then return end
      local name = Names.PingMessage(a, pingFormats())
      if name then finish(r, name) end
    elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
      if state.fight and not isSecret(a) then
        local name = Names.KillMessage(a, killFormats())
        if name then state.fight.names[name] = true end
      end
    elseif event == "PLAYER_REGEN_DISABLED" then
      state.fight = Names.Active() and StingList.Get("show") and { seen = {}, names = {}, key = Names.Dungeon() } or nil
      sample()
    elseif event == "PLAYER_REGEN_ENABLED" then
      local fight = state.fight
      if not fight then return end
      after(1, function()
        if state.fight ~= fight then return end
        state.fight = nil
        if locked() or Names.Dungeon() ~= fight.key then return end
        meterNames(fight.names)
        if next(fight.seen) and next(fight.names) and Names.LearnFight(book(true), fight.seen, fight.names) then
          StingList.Refresh()
        end
      end)
    elseif event == "PLAYER_ENTERING_WORLD" then
      state.known, state.skip, state.whisper, state.ping, state.fight = {}, {}, nil, nil, nil
    end
  end)
  local elapsed = 0
  events:SetScript("OnUpdate", function(_, dt)
    if not state.fight or not locked() then return end
    elapsed = elapsed + dt
    if elapsed >= 0.5 then
      elapsed = 0
      sample()
    end
  end)
  local add = ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter or ChatFrame_AddMessageEventFilter
  if add then
    local function hide(_, _, msg)
      return not isSecret(msg) and Names.IsWhisper(msg)
    end
    pcall(add, "CHAT_MSG_WHISPER", hide)
    pcall(add, "CHAT_MSG_WHISPER_INFORM", hide)
  end
end
