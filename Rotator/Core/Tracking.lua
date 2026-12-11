local ADDON_NAME, ns = ...

-- Improved Tracking (Survival): damage bonus while the active hunter tracking
-- spell matches the target's creature type. The HUD shows that spell only
-- when it doesn't match. Track Hidden is not a damage type.

ns.Tracking = ns.Tracking or {}
local Tracking = ns.Tracking
local Data = ns.Data

local spellNameCache = {}

local function isSecret(v)
  if issecretvalue then
    local ok, secret = pcall(issecretvalue, v)
    if ok and secret then return true end
  end
  return false
end

local function letters(s)
  return (s:lower():gsub("[^%a]", ""))
end

--- How well a creature-type string lines up with a tracking spell name.
--- Works for English plurals ("Elemental" / "Track Elementals") and for a
--- localized pair that shares a stem ("Untoter" / "Untote aufspüren").
function Tracking.MatchLength(creatureType, spellName)
  if type(creatureType) ~= "string" or type(spellName) ~= "string" then return nil end
  local c = letters(creatureType)
  local s = letters(spellName)
  if #c < 4 or #s < 4 then return nil end
  if s:find(c, 1, true) then return #c end
  local rest = s:gsub("^track", "")
  if #rest >= 4 and c:find(rest, 1, true) then return #rest end
  if #c > 4 then
    local stem = c:sub(1, #c - 1)
    if #stem >= 4 and s:find(stem, 1, true) then return #stem end
  end
  return nil
end

function Tracking.NamesMatch(creatureType, spellName)
  return Tracking.MatchLength(creatureType, spellName) ~= nil
end

local function localizedSpellName(spellID)
  local cached = spellNameCache[spellID]
  if cached then return cached end
  local name
  if C_Spell and C_Spell.GetSpellName then
    local ok, n = pcall(C_Spell.GetSpellName, spellID)
    if ok and type(n) == "string" and n ~= "" and not isSecret(n) then name = n end
  end
  if not name and GetSpellInfo then
    local ok, n = pcall(GetSpellInfo, spellID)
    if ok and type(n) == "string" and n ~= "" and not isSecret(n) then name = n end
  end
  if not name then
    local key = Data.KeyFromSpellID(spellID)
    name = key and Data.SPELL_NAMES[key] or nil
  end
  if name then spellNameCache[spellID] = name end
  return name
end

function Tracking.KeyForSpellName(name)
  if type(name) ~= "string" or name == "" then return nil end
  local lower = name:lower()
  for key, id in pairs(Data.SPELL_IDS) do
    if Data.IsTrackingKey(key) then
      local localName = localizedSpellName(id)
      if localName and localName:lower() == lower then return key end
    end
  end
  return nil
end

function Tracking.KeyForCreature(creatureType)
  if type(creatureType) ~= "string" then return nil end
  local lower = creatureType:lower():match("^%s*(.-)%s*$")
  if not lower or lower == "" then return nil end
  local mapped = Data.CREATURE_TRACKING[lower]
  if mapped then return mapped end
  local best, bestLen
  for key, id in pairs(Data.SPELL_IDS) do
    if Data.IsTrackingKey(key) then
      local len = Tracking.MatchLength(lower, localizedSpellName(id))
      if len and (not bestLen or len > bestLen) then
        best, bestLen = key, len
      end
    end
  end
  return best
end

--- Tracking spell to press, or nil when it already matches or no spell applies.
function Tracking.Suggest(creatureType, activeKey)
  local want = Tracking.KeyForCreature(creatureType)
  if not want then return nil end
  if activeKey == want then return nil end
  return want
end

--- true / false when a spell API answered, nil when every lookup was unreadable.
local function spellKnown(spellID)
  if not spellID then return nil end
  local saw = false
  local function one(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, known = pcall(fn, ...)
    if not ok or known == nil or isSecret(known) then return nil end
    saw = true
    if known then return true end
    return false
  end
  if one(IsPlayerSpell, spellID) == true then return true end
  if C_SpellBook and one(C_SpellBook.IsSpellKnown, spellID) == true then return true end
  if one(IsSpellKnown, spellID) == true then return true end
  if saw then return false end
  return nil
end

local function knowsAny(idMap)
  if type(idMap) ~= "table" then return nil end
  local sawFalse = false
  for id in pairs(idMap) do
    local known = spellKnown(id)
    if known == true then return true end
    if known == false then sawFalse = true end
  end
  if sawFalse then return false end
  return nil
end

function Tracking.TalentKnown()
  return knowsAny(Data.IMPROVED_TRACKING_IDS)
end

--- false only when a spell API said the tracking is not learned.
function Tracking.SpellIsKnown(key)
  local known = spellKnown(key and Data.SPELL_IDS[key])
  if known == false then return false end
  return true
end

--- Marksmanship always gets the hint. Other specs get it once Improved Tracking is known.
function Tracking.ShouldAdvise(spec)
  if spec == "mm" then return true end
  return Tracking.TalentKnown() == true
end

-- Last minimap scan that did not hit a secret. A failed scan keeps this.
local tracked = {}

--- Plain decision for tests. A secret type id cannot be compared, so the
--- reminder stays up and the status bar reveals only the unmatched cell.
function Tracking.WantsReminder(typeId, restricted, isTracked)
  if typeId == nil then return false end
  if restricted then return true end
  return not isTracked
end

function Tracking.NoteCast(spellID)
  if isSecret(spellID) or type(spellID) ~= "number" then return end
  local typeId = Data.SPELL_CREATURE_TYPE[spellID]
  if not typeId then return end
  tracked = { [typeId] = true }
end

function Tracking.ReadTracking()
  if not (C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo) then
    return
  end
  local ok, n = pcall(C_Minimap.GetNumTrackingTypes)
  if not ok or type(n) ~= "number" or isSecret(n) then return end
  local found = {}
  for i = 1, n do
    local okInfo, info = pcall(C_Minimap.GetTrackingInfo, i)
    if not okInfo then return end
    if type(info) == "table" then
      if isSecret(info) then return end
      if info.type == "spell" then
        if isSecret(info.spellID) or isSecret(info.spellId) or isSecret(info.active) then
          return
        end
        local spellID = info.spellID or info.spellId
        local typeId = spellID and Data.SPELL_CREATURE_TYPE[spellID]
        if typeId and info.active then found[typeId] = true end
      end
    end
  end
  tracked = found
end

local function ask(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn, ...)
  if not ok then return nil end
  return value
end

local function truthy(v)
  return v and not isSecret(v) and true or false
end

local function fightableTarget()
  if not truthy(ask(UnitExists, "target")) then return false end
  if not truthy(ask(UnitCanAttack, "player", "target")) then return false end
  local dead = ask(UnitIsDeadOrGhost, "target")
  if dead == nil then dead = ask(UnitIsDead, "target") end
  if isSecret(dead) or dead then return false end
  return true
end

--- typeId (number or secret), restricted, plain spell key.
--- A secret id is not compared. A readable creature name still yields a key.
local function readTypeId()
  if type(UnitCreatureType) ~= "function" then return nil, false, nil end
  local ok, name, id = pcall(UnitCreatureType, "target")
  if not ok then return nil, false, nil end
  local plainKey
  -- isSecret first: comparing a secret name to "" throws while tainted.
  if not isSecret(name) and type(name) == "string" and name ~= "" then
    plainKey = Tracking.KeyForCreature(name)
  end
  if isSecret(id) then return id, true, plainKey end
  if type(id) == "number" then
    if Data.CREATURE_TYPE_SPELL[id] then
      return id, false, Data.CREATURE_TYPE_SPELL[id]
    end
    return nil, false, nil
  end
  if not plainKey then return nil, false, nil end
  return Data.TYPE_ID_BY_KEY[plainKey], false, plainKey
end

function Tracking.Snapshot(spec)
  if not Tracking.ShouldAdvise(spec) then
    return { show = false, tracked = tracked }
  end
  if not fightableTarget() then
    return { show = false, tracked = tracked }
  end
  local typeId, restricted, plainKey = readTypeId()
  if typeId == nil then
    return { show = false, tracked = tracked, key = plainKey }
  end
  local isTracked = false
  if not restricted then
    isTracked = tracked[typeId] and true or false
    local key = plainKey or Data.CREATURE_TYPE_SPELL[typeId]
    if key and spellKnown(Data.SPELL_IDS[key]) == false then
      return { show = false, typeId = typeId, restricted = false, tracked = tracked, key = key }
    end
    plainKey = key
  end
  return {
    show = Tracking.WantsReminder(typeId, restricted, isTracked),
    typeId = typeId,
    restricted = restricted,
    tracked = tracked,
    key = plainKey,
  }
end

Tracking.MACRO_NAME = "RotTrack"

local MOD_ORDER = { "shift", "ctrl", "alt" }
local MOD_OK = { shift = true, ctrl = true, alt = true }
local DEFAULT_MODS = { shift = 7, ctrl = 6, alt = 3 }
local TYPE_WORDS = {
  beast = 1, beasts = 1,
  dragonkin = 2,
  demon = 3, demons = 3,
  elemental = 4, elementals = 4,
  giant = 5, giants = 5,
  undead = 6,
  humanoid = 7, humanoids = 7,
  none = 0, off = 0,
}

local function macroSettings()
  RotatorDB = RotatorDB or {}
  local saved = RotatorDB.tracking
  if type(saved) ~= "table" then
    saved = {}
    RotatorDB.tracking = saved
  end
  if type(saved.base) ~= "number" or not Data.CREATURE_TYPE_SPELL[saved.base] then
    saved.base = 1
  end
  if type(saved.mods) ~= "table" then saved.mods = {} end
  for i = 1, #MOD_ORDER do
    local mod = MOD_ORDER[i]
    local id = saved.mods[mod]
    if id ~= 0 and not Data.CREATURE_TYPE_SPELL[id] then
      saved.mods[mod] = DEFAULT_MODS[mod]
    end
  end
  return saved
end

--- Macro text. names[typeId] is the spell name, omitted when that tracking is unlearned.
function Tracking.MacroBody(baseId, mods, names)
  local parts = {}
  mods = mods or {}
  names = names or {}
  for i = 1, #MOD_ORDER do
    local mod = MOD_ORDER[i]
    local id = mods[mod]
    local spellName = id and id ~= 0 and names[id]
    if type(spellName) == "string" and spellName ~= "" then
      parts[#parts + 1] = "[mod:" .. mod .. "] " .. spellName
    end
  end
  local baseName = baseId and names[baseId]
  if type(baseName) == "string" and baseName ~= "" then
    parts[#parts + 1] = baseName
  end
  if #parts == 0 then return "#showtooltip" end
  return "#showtooltip\n/cast " .. table.concat(parts, "; ")
end

local function namesForMacro()
  local names = {}
  for typeId, key in pairs(Data.CREATURE_TYPE_SPELL) do
    if Tracking.SpellIsKnown(key) then
      names[typeId] = localizedSpellName(Data.SPELL_IDS[key])
    end
  end
  return names
end

--- Plain key follows a readable target. The macro text only changes out of combat.
function Tracking.RememberTarget()
  if not fightableTarget() then return end
  local typeId, restricted = readTypeId()
  if restricted or type(typeId) ~= "number" then return end
  local key = Data.CREATURE_TYPE_SPELL[typeId]
  if not key or not Tracking.SpellIsKnown(key) then return end
  macroSettings().base = typeId
end

local macroBodyWritten
local macroCreateFailed

function Tracking.SyncMacro()
  Tracking.RememberTarget()
  if type(InCombatLockdown) == "function" and InCombatLockdown() then return false end
  if type(GetMacroIndexByName) ~= "function" or type(CreateMacro) ~= "function" or type(EditMacro) ~= "function" then
    return false
  end
  local saved = macroSettings()
  local body = Tracking.MacroBody(saved.base, saved.mods, namesForMacro())
  local index = GetMacroIndexByName(Tracking.MACRO_NAME)
  if not index or index == 0 then
    local ok, made = pcall(CreateMacro, Tracking.MACRO_NAME, "Ability_Tracking", body, true)
    if not ok or type(made) ~= "number" or made == 0 then
      if not macroCreateFailed then
        macroCreateFailed = true
        print("|cff00ff00Rotator:|r could not create RotTrack. Free a character macro slot and /reload.")
      end
      return false
    end
    macroBodyWritten = body
    print("|cff00ff00Rotator:|r created macro RotTrack. /rotator macro puts it on your cursor.")
    return true
  end
  if body ~= macroBodyWritten then
    local current = GetMacroBody and GetMacroBody(index)
    if current ~= body then
      EditMacro(index, nil, nil, body)
    end
    macroBodyWritten = body
  end
  return true
end

function Tracking.PickupMacro()
  if type(InCombatLockdown) == "function" and InCombatLockdown() then
    print("|cff00ff00Rotator:|r RotTrack cannot be picked up in combat.")
    return
  end
  Tracking.SyncMacro()
  local index = GetMacroIndexByName and GetMacroIndexByName(Tracking.MACRO_NAME)
  if index and index ~= 0 and PickupMacro then
    PickupMacro(index)
    return
  end
  print("|cff00ff00Rotator:|r RotTrack is not available.")
end

function Tracking.SetMod(mod, word)
  if not MOD_OK[mod] then
    return "use shift, ctrl, or alt. example: /rotator macro shift humanoids"
  end
  local typeId = TYPE_WORDS[word]
  if typeId == nil then
    return "type is beasts, dragonkin, demons, elementals, giants, undead, humanoids, or none"
  end
  macroSettings().mods[mod] = typeId
  Tracking.SyncMacro()
  local label = mod:sub(1, 1):upper() .. mod:sub(2)
  if typeId == 0 then return label .. " no longer casts a tracking." end
  local key = Data.CREATURE_TYPE_SPELL[typeId]
  return label .. " casts " .. (Data.SPELL_NAMES[key] or word) .. "."
end

function Tracking.Poll(spec)
  Tracking.ReadTracking()
  local snap = Tracking.Snapshot(spec)
  Tracking.SyncMacro()
  return snap
end

function Tracking.Debug(state)
  state = state or {}
  local snap = Tracking.Poll(state.spec)
  local creature = "none"
  if snap.restricted then
    creature = "secret"
  elseif type(snap.typeId) == "number" then
    local key = Data.CREATURE_TYPE_SPELL[snap.typeId]
    creature = tostring(snap.typeId) .. " " .. tostring(key)
  end
  local active = {}
  for typeId in pairs(snap.tracked or {}) do
    active[#active + 1] = tostring(Data.CREATURE_TYPE_SPELL[typeId] or typeId)
  end
  table.sort(active)
  local listed = #active > 0 and table.concat(active, ", ") or "none"
  return {
    "spec=" .. tostring(state.spec),
    "talent=" .. tostring(Tracking.TalentKnown()),
    "advise=" .. tostring(Tracking.ShouldAdvise(state.spec)),
    "creature=" .. creature,
    "active=" .. listed,
    "show=" .. tostring(snap.show),
    "key=" .. tostring(snap.key),
  }
end
