local ADDON_NAME, ns = ...

local Names = ns.StingNames
local StingList = ns.StingList

local state = { known = {}, gen = {} }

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

--- Whether this is a dungeon, where mob names are hidden.
function Names.InDungeon()
  if not GetInstanceInfo then return false end
  local ok, _, kind = pcall(GetInstanceInfo)
  kind = ok and plain(kind, "string")
  return kind == "party" or kind == "raid" or kind == "scenario"
end

function Names.Active()
  return StingList.Get("learnNames") ~= false and Names.InDungeon()
end

--- Whether this unit's name has to be learned.
function Names.Learnable(unit)
  return Names.Active() and enemy(unit) and hidden(unit)
end

--- The name learned for this one mob. Names are never shared between mobs:
-- the traits the game leaves readable can't tell mob types apart.
function Names.For(unit)
  local k = state.known[unit]
  if k and k.gen == state.gen[unit] and Names.Learnable(unit) then return k.name end
end

local function remember(unit, gen, name)
  if state.gen[unit] ~= gen or not Names.Learnable(unit) then return false end
  state.known[unit] = { name = name, gen = gen }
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

function Names.Init(notify)
  state.notify = notify
  if state.events then return end
  -- Names saved by an earlier version were reused across mobs.
  if type(RotatorDB) == "table" then RotatorDB.stingNames = nil end
  local events = CreateFrame("Frame")
  state.events = events
  for _, event in ipairs({
    "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_PING", "PLAYER_ENTERING_WORLD",
  }) do
    pcall(events.RegisterEvent, events, event)
  end
  events:SetScript("OnEvent", function(_, event, a)
    if event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
      if not isSecret(a) and a then
        state.gen[a] = (state.gen[a] or 0) + 1
        state.known[a] = nil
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
    elseif event == "PLAYER_ENTERING_WORLD" then
      state.known, state.whisper, state.ping = {}, nil, nil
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
