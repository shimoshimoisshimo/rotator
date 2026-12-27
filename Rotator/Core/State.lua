local ADDON_NAME, ns = ...

ns.State = ns.State or {}
local State = ns.State
local Data = ns.Data
local Hawks = ns.Hawks
local Priority = ns.Priority
local CDM = ns.CDM
local Range = ns.Range

local SPELLS = Data.SPELLS

local tracker
local state = {
  inCombat = false,
  targetGUID = nil,
  hasHostileTarget = false,
  autoShot = false,
  lastCast = {},
  lastShared = nil,
  gcdUntil = 0,
  castingKey = nil,
  castingUntil = 0,
  debuffs = {},
  hawks = {},
  timings = {},
  -- known flags (false = not learned)
  hasMark = true,
  hasSting = true,
  trackSting = true, -- RotatorDB.sting; false skips Sting in every plan
  hasHawk = true,
  hasArcane = true,
  hasAimed = true,
  hasMulti = true,
  hasBestialWrath = true,
  hasSniper = false,
  spec = "bm", -- "mm" when Marksmanship has the most talent points
  melee = false, -- Survival melee plan (/rotator mode, or auto when Survival has the most points)
  fury = false, -- Fury warrior plan (class == WARRIOR)
  rage = nil, -- plain UnitPower rage, or nil when secret / unreadable
  rageReadable = false,
  stance = nil, -- "battle" | "berserker" | "defensive" | nil
  lastStance = nil,
  twoHand = false, -- main-hand is a two-hander
  executeUsable = nil,
  heroicQueued = false,
  overpowerUsable = nil,
  sunderStacks = 0,
  sunderGUID = nil,
  exposeArmor = nil,
  rendActive = nil,
  battleShoutActive = nil,
  battleShoutUntil = 0,
  windfuryUp = nil,
  creatureTypeId = nil,
  creatureType = nil,
  hasBloodthirst = true,
  hasWhirlwind = true,
  hasExecute = true,
  hasHeroicStrike = true,
  hasSunder = true,
  hasDeathWish = true,
  hasOverpower = true,
  hasSpearingStrike = false,
  hasRend = true,
  hasHamstring = true,
  hasRecklessSwings = false,
  hasBloodrage = true,
  hasBerserkerRage = true,
  hasImprovedBerserkerRage = false,
  hasBattleShout = true,
  hasBattleStance = true,
  hasBerserkerStance = true,
  hasCharge = true,
  hasIntercept = true,
  hasRaptor = true,
  hasMongoose = true,
  hasWingClip = true,
  hasStriderKick = true,
  hasImmolationTrap = true,
  hasAspectBeast = true,
  aspectBeastActive = nil, -- nil = buffs unreadable; only false prompts
  raptorQueued = false, -- Raptor Strike pressed, waiting for the next swing
  striderUntil = 0, -- Strider Kick speed buff from the cast, when the bar cannot be read
  mongooseUsable = nil, -- client's own usable flag for Mongoose Bite, when readable
  talentPoints = {}, -- bm / mm / sv, filled when the client can be read
  hasRapidFire = true,
  hasElunesLight = true, -- night elf racial; cleared if the spell is not known
  rapidFireUntil = 0, -- attack-speed buff; 0 means down. Cast stamp, else tracked bar.
  rapidFireHold = false, -- already opened a window; don't start another until the bar drops
  sniperRangeUntil = 0, -- Sniper Shot range buff; 0 means down
  sniperRangeCharges = 0, -- remaining shots that keep the +10 yd range
  sniperRangeHold = false, -- already opened a window from a CDM sighting
  hasAspectHawk = true,
  aspectHawkActive = false, -- tracked buff, else aura scan / cast
  trueshotActive = false,   -- tracked bar, else aura scan / cast
  hasTrueshot = true,       -- cleared if no rank is known
  cdm = {}, -- mark/sting booleans from Cooldown Manager Tracked Bars (nil = unknown)
  range = { band = nil, inRange = {} }, -- Forever Auto Shot / per-spell range
  oom = {}, -- per-spell insufficient mana from IsSpellUsable (mana itself is secret)
  stingImmune = {}, -- target GUID -> true when Sting is immune, until combat ends
  markImmune = {}, -- target GUID -> true when Mark is immune, until combat ends
  debuffWatch = nil, -- spell key -> cast waiting to appear on a tracked bar
  stingWatch = nil, -- { guid, at, untilAt } open after a sting cast
  stingPending = nil, -- combat text that beat the cast-success event
}

local function mergeTimings()
  local t = {}
  for k, v in pairs(Data.DEFAULTS) do
    t[k] = v
  end
  if RotatorDB and RotatorDB.learned then
    for k, v in pairs(RotatorDB.learned) do
      if type(v) == "number" and v > 0 then
        t[k] = v
      end
    end
  end
  state.timings = t
  return t
end

local function isSecret(v)
  if issecretvalue then
    local ok, secret = pcall(issecretvalue, v)
    if ok and secret then return true end
  end
  return false
end

local function plainNumber(v)
  return type(v) == "number" and not isSecret(v)
end

local function safeGUID(unit)
  local ok, guid = pcall(UnitGUID, unit)
  if not ok or not guid or isSecret(guid) then return nil end
  return guid
end

local function resolveSpellKey(spellID)
  if isSecret(spellID) then return nil end
  local key = Data.KeyFromSpellID(spellID)
  if key then return key end
  if C_Spell and C_Spell.GetSpellName then
    local ok, name = pcall(C_Spell.GetSpellName, spellID)
    if ok and type(name) == "string" and not isSecret(name) then
      for k, want in pairs(Data.SPELL_NAMES) do
        if name:lower() == want:lower() then return k end
      end
      if Data.IsAspectHawkName(name) then
        return SPELLS.ASPECT_HAWK
      end
      if Data.IsAspectName(name) then
        return "aspect_other"
      end
      if Data.IsOtherTrapName(name) then
        return "trap_other"
      end
      local lower = name:lower()
      if lower:find("summon hawk", 1, true) or (lower:find("hawk", 1, true) and not lower:find("aspect", 1, true)) then
        return SPELLS.HAWK
      end
    end
  end
  return nil
end

local function auraLooksLikeAspectHawk(aura)
  if not aura or isSecret(aura) then return false end
  local okId, spellId = pcall(function() return aura.spellId or aura.spellID end)
  if okId and spellId and not isSecret(spellId) and Data.ASPECT_HAWK_IDS[spellId] then
    return true
  end
  local okName, name = pcall(function() return aura.name end)
  if okName and type(name) == "string" and not isSecret(name) and Data.IsAspectHawkName(name) then
    return true
  end
  return false
end

--- Detect Aspect of the Hawk on the player. Prefer dedicated lookups, then a buff scan.
--- Returns true/false when readable, nil when auras are hidden (combat secrets).
local function scanAspectHawkAura()
  -- 1) Direct spell-ID lookup for every Hawk rank.
  if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
    local anyReadable = false
    for id in pairs(Data.ASPECT_HAWK_IDS) do
      local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
      if ok then
        anyReadable = true
        if aura and auraLooksLikeAspectHawk(aura) then return true end
        -- Some builds return unpacked values / truthy non-table when present.
        if aura and not isSecret(aura) then return true end
      end
    end
    -- If every call errored, fall through; if readable and none matched, keep scanning.
    if anyReadable then
      -- continue to name lookup / index scan for odd ranks
    end
  end

  -- 2) By localized spell name.
  local hawkName = Data.SPELL_NAMES.aspect_hawk
  if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
    local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", hawkName, "HELPFUL")
    if ok and aura and not isSecret(aura) then return true end
  end
  if AuraUtil and AuraUtil.FindAuraByName then
    local ok, a1 = pcall(AuraUtil.FindAuraByName, hawkName, "player", "HELPFUL")
    if ok and a1 and not isSecret(a1) then return true end
  end

  -- 3) Index scan. Skip secret entries; do not abort the whole scan on one secret.
  local sawReadable = false
  local getBuff = C_UnitAuras and (C_UnitAuras.GetBuffDataByIndex or C_UnitAuras.GetAuraDataByIndex)
  if getBuff then
    for i = 1, 40 do
      local ok, aura = pcall(getBuff, "player", i, "HELPFUL")
      if not ok then
        -- Access denied / secret while tainted: stop, keep cast-tracked state.
        return nil
      end
      if not aura then break end
      if isSecret(aura) then
        -- Skip this slot; try the next.
      else
        sawReadable = true
        if auraLooksLikeAspectHawk(aura) then return true end
      end
    end
    if sawReadable then return false end
  end

  return nil
end

-- Cooldown Manager's isActive is plain in combat. Trust it when the spell is
-- tracked. A cast from the last moment can beat a bar that has not flipped yet.
local function trackedAura(key)
  if not CDM or not CDM.IsTrackedAuraActive then return nil end
  local active = CDM.IsTrackedAuraActive(key)
  if active == true then return true end
  if active == false then
    local castAt = state.lastCast[key]
    local now = GetTime and GetTime() or 0
    if type(castAt) == "number" and (now - castAt) < 2 then return true end
    return false
  end
  return nil
end

local beastIcon

local function auraIsAspectBeast(name, icon, spellId)
  if type(spellId) == "number" and not isSecret(spellId) and Data.ASPECT_BEAST_IDS[spellId] then
    return true
  end
  if type(name) == "string" and not isSecret(name) then
    local lower = name:lower()
    if lower:find("aspect of the beast", 1, true) then return true end
  end
  if icon ~= nil and not isSecret(icon) then
    if beastIcon == nil and C_Spell and C_Spell.GetSpellTexture then
      local ok, tex = pcall(C_Spell.GetSpellTexture, Data.SPELL_NAMES.aspect_beast)
      if not ok or not tex or isSecret(tex) then
        ok, tex = pcall(C_Spell.GetSpellTexture, Data.SPELL_IDS.aspect_beast)
      end
      if ok and tex and not isSecret(tex) then beastIcon = tex end
    end
    if beastIcon ~= nil and icon == beastIcon then return true end
  end
  return false
end

--- Look at the player's buffs. true = Aspect of the Beast is on, false = the
--- buffs were readable and it is not there, nil = could not read them.
local function hasAspectBeastBuff()
  local readable = false
  local getBuff = C_UnitAuras and (C_UnitAuras.GetBuffDataByIndex or C_UnitAuras.GetAuraDataByIndex)
  if getBuff then
    for i = 1, 40 do
      local ok, aura = pcall(getBuff, "player", i, "HELPFUL")
      if ok then
        if not aura then break end
        if not isSecret(aura) then
          readable = true
          local okF, name, icon, id = pcall(function() return aura.name, aura.icon, aura.spellId or aura.spellID end)
          if okF and auraIsAspectBeast(name, icon, id) then return true end
        end
      end
    end
  end
  if UnitBuff then
    for i = 1, 40 do
      local ok, name, icon, _, _, _, _, _, _, id = pcall(UnitBuff, "player", i)
      if ok then
        if name == nil then break end
        if not isSecret(name) then
          readable = true
          if auraIsAspectBeast(name, icon, id) then return true end
        end
      end
    end
  end
  if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
    for id in pairs(Data.ASPECT_BEAST_IDS) do
      local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
      if ok and aura and not isSecret(aura) then return true end
    end
  end
  if readable then return false end
  return nil
end

--- Names of the player's readable buffs, for /rotator melee.
local function buffNames()
  local names = {}
  local getBuff = C_UnitAuras and (C_UnitAuras.GetBuffDataByIndex or C_UnitAuras.GetAuraDataByIndex)
  for i = 1, 40 do
    local name
    if getBuff then
      local ok, aura = pcall(getBuff, "player", i, "HELPFUL")
      if not ok or not aura then break end
      if isSecret(aura) then name = "?" else
        local okN, n, id = pcall(function() return aura.name, aura.spellId end)
        name = (okN and not isSecret(n) and tostring(n) or "?") .. (okN and id and not isSecret(id) and ("#" .. tostring(id)) or "")
      end
    elseif UnitBuff then
      local ok, n = pcall(UnitBuff, "player", i)
      if not ok or n == nil then break end
      name = isSecret(n) and "?" or tostring(n)
    else
      break
    end
    names[#names + 1] = name
  end
  return #names > 0 and table.concat(names, ", ") or "(none readable)"
end

local function refreshAspectBeast()
  -- Ask the buffs every time. Only a readable "not there" prompts the aspect;
  -- unreadable buffs (combat secrets) leave the last answer, never a prompt.
  local found = hasAspectBeastBuff()
  if found ~= nil then
    state.aspectBeastActive = found
  elseif trackedAura(SPELLS.ASPECT_BEAST) == true then
    state.aspectBeastActive = true
  elseif state.aspectBeastActive == false then
    state.aspectBeastActive = nil
  end
end

local function refreshAspectHawk()
  refreshAspectBeast()
  -- Aspect of the Hawk is a tracked buff.
  local tracked = trackedAura(SPELLS.ASPECT_HAWK)
  if tracked ~= nil then
    state.aspectHawkActive = tracked
    return
  end
  local scanned = scanAspectHawkAura()
  if scanned ~= nil then
    state.aspectHawkActive = scanned
  end
end

local function auraLooksLikeTrueshot(aura)
  if not aura or isSecret(aura) then return false end
  local okId, spellId = pcall(function() return aura.spellId or aura.spellID end)
  if okId and spellId and not isSecret(spellId) and Data.TRUESHOT_IDS and Data.TRUESHOT_IDS[spellId] then
    return true
  end
  local okName, name = pcall(function() return aura.name end)
  if okName and type(name) == "string" and not isSecret(name) and Data.NameMatches(name, SPELLS.TRUESHOT) then
    return true
  end
  return false
end

local function scanTrueshotAura()
  if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and Data.TRUESHOT_IDS then
    local anyReadable = false
    for id in pairs(Data.TRUESHOT_IDS) do
      local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
      if ok then
        anyReadable = true
        if aura and not isSecret(aura) then return true end
      end
    end
    if anyReadable then
      -- fall through to name / index
    end
  end

  local name = Data.SPELL_NAMES.trueshot
  if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
    local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
    if ok and aura and not isSecret(aura) then return true end
  end
  if AuraUtil and AuraUtil.FindAuraByName then
    local ok, a1 = pcall(AuraUtil.FindAuraByName, name, "player", "HELPFUL")
    if ok and a1 and not isSecret(a1) then return true end
  end

  local sawReadable = false
  local getBuff = C_UnitAuras and (C_UnitAuras.GetBuffDataByIndex or C_UnitAuras.GetAuraDataByIndex)
  if getBuff then
    for i = 1, 40 do
      local ok, aura = pcall(getBuff, "player", i, "HELPFUL")
      if not ok then return nil end
      if not aura then break end
      if not isSecret(aura) then
        sawReadable = true
        if auraLooksLikeTrueshot(aura) then return true end
      end
    end
    if sawReadable then return false end
  end
  return nil
end

--- true / false when a spell API answered, nil when every lookup was unreadable.
local function spellKnown(spellID)
  if not spellID then return nil end
  local saw = false
  local function one(fn)
    if type(fn) ~= "function" then return nil end
    local ok, known = pcall(fn, spellID)
    if not ok or known == nil or isSecret(known) then return nil end
    saw = true
    if known then return true end
    return false
  end
  if one(IsPlayerSpell) == true then return true end
  if C_SpellBook and one(C_SpellBook.IsSpellKnown) == true then return true end
  if one(IsSpellKnown) == true then return true end
  if saw then return false end
  return nil
end

local function playerKnowsAny(idMap)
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

local function tabKey(name, index)
  if type(name) == "string" and not isSecret(name) then
    local lower = name:lower()
    if lower:find("marksmanship", 1, true) then return "mm" end
    if lower:find("beast", 1, true) then return "bm" end
    if lower:find("survival", 1, true) then return "sv" end
  end
  if index == 1 then return "bm" end
  if index == 2 then return "mm" end
  if index == 3 then return "sv" end
  return nil
end

local function traitConfigID()
  if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
    local ok, id = pcall(C_ClassTalents.GetActiveConfigID)
    if ok and plainNumber(id) then return id end
  end
  if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup
      and C_SpecializationInfo.GetCombatConfigIDForSpecGroup then
    local okG, group = pcall(C_SpecializationInfo.GetActiveSpecGroup)
    if okG and plainNumber(group) then
      local okC, id = pcall(C_SpecializationInfo.GetCombatConfigIDForSpecGroup, group)
      if okC and plainNumber(id) then return id end
    end
  end
  return nil
end

--- Points per tree from Forever's trait talent config. Missing tabs count as 0.
local function traitPoints()
  if not (C_Traits and C_Traits.GetConfigInfo and C_Traits.GetGroupDisplayInfoByTreeID
      and C_Traits.GetGroupCurrencyInfo) then
    return nil
  end
  local configID = traitConfigID()
  if not configID then return nil end
  local okInfo, info = pcall(C_Traits.GetConfigInfo, configID)
  if not okInfo or isSecret(info) or type(info) ~= "table" or type(info.treeIDs) ~= "table" then
    return nil
  end
  local treeID = info.treeIDs[1]
  if not plainNumber(treeID) then return nil end
  local okGroups, groups = pcall(C_Traits.GetGroupDisplayInfoByTreeID, treeID)
  if not okGroups or isSecret(groups) or type(groups) ~= "table" then return nil end

  local tabs = {}
  for _, g in ipairs(groups) do
    if type(g) == "table" and not isSecret(g) and plainNumber(g.groupID) then
      local name = g.displayName or g.name
      if isSecret(name) then name = nil end
      tabs[#tabs + 1] = {
        groupID = g.groupID,
        name = type(name) == "string" and name or nil,
        order = plainNumber(g.orderIndex) and g.orderIndex or #tabs,
      }
    end
  end
  if #tabs == 0 then return nil end
  table.sort(tabs, function(a, b) return a.order < b.order end)

  local ids = {}
  for i = 1, #tabs do ids[i] = tabs[i].groupID end
  local okCur, currencies = pcall(C_Traits.GetGroupCurrencyInfo, configID, ids)
  if not okCur or isSecret(currencies) or type(currencies) ~= "table" then return nil end

  local spentByGroup = {}
  for _, row in ipairs(currencies) do
    if type(row) == "table" and not isSecret(row) and plainNumber(row.traitNodeGroupID) then
      local spent = 0
      if type(row.currencyInfos) == "table" then
        for _, c in ipairs(row.currencyInfos) do
          if type(c) == "table" and plainNumber(c.spent) then
            spent = spent + c.spent
          end
        end
      end
      spentByGroup[row.traitNodeGroupID] = spent
    end
  end

  local function spentFor(groupID)
    local spent = spentByGroup[groupID]
    if spent == nil then return 0 end
    return spent
  end

  local points = {}
  for _, tab in ipairs(tabs) do
    local key = tabKey(tab.name, nil)
    if key and points[key] == nil then
      points[key] = spentFor(tab.groupID)
    end
  end
  if points.bm == nil or points.mm == nil or points.sv == nil then
    if #tabs < 3 then return nil end
    points = {
      bm = spentFor(tabs[1].groupID),
      mm = spentFor(tabs[2].groupID),
      sv = spentFor(tabs[3].groupID),
    }
  end
  return points
end

local function classicPoints()
  if type(GetTalentTabInfo) ~= "function" then return nil end
  local points = {}
  for i = 1, 3 do
    local ok, a, b, c, d, e = pcall(GetTalentTabInfo, i)
    local pts, name = nil, nil
    if ok then
      if type(b) == "string" and not isSecret(b) and plainNumber(e) then
        pts, name = e, b
      elseif type(a) == "string" and not isSecret(a) and plainNumber(c) then
        pts, name = c, a
      end
    end
    local key = tabKey(name, i)
    if key and pts ~= nil then points[key] = pts end
  end
  if points.bm == nil or points.mm == nil or points.sv == nil then return nil end
  return points
end

local function refreshSpec()
  if state.fury then return end
  local points = traitPoints() or classicPoints()
  local sum = points and ((points.bm or 0) + (points.mm or 0) + (points.sv or 0)) or 0
  -- An all-zero tree on a character who already has a capstone is a bad read.
  local zerosLie = sum == 0 and (state.hasSniper == true or state.hasBestialWrath == true)
  if points and not zerosLie then
    state.talentPoints = points
    local spec = Priority.specFromPoints(points.bm, points.mm, points.sv)
    if spec then state.spec = spec end
    -- The 31-point Marksmanship talent is Sniper Shot. A failed spell-id
    -- lookup must not hide it once that many points are actually spent.
    if (points.mm or 0) >= 31 then
      state.hasSniper = true
    end
    return
  end
  -- GetTalentTabInfo is gone on Forever. The 31-point spells still answer.
  if state.hasSniper == true and state.hasBestialWrath == false then
    state.spec = "mm"
  elseif state.hasBestialWrath == true and state.hasSniper == false then
    state.spec = "bm"
  end
end

--- true when the spellbook resolves this name (any rank), else nil.
local function knownByName(name)
  if type(name) ~= "string" then return nil end
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, info = pcall(C_Spell.GetSpellInfo, name)
    if ok and type(info) == "table" and not isSecret(info) then
      local id = info.spellID
      if type(id) == "number" and not isSecret(id) and spellKnown(id) == true then return true end
    end
  end
  return nil
end

local function refreshKnownSpells()
  local sniper = playerKnowsAny(Data.SNIPER_IDS)
  if sniper ~= nil then state.hasSniper = sniper end
  local wrath = spellKnown(Data.SPELL_IDS.bestial_wrath)
  if wrath ~= nil then state.hasBestialWrath = wrath end
  local multi = playerKnowsAny(Data.MULTI_IDS)
  if multi ~= nil then state.hasMulti = multi end
  local trueshot = playerKnowsAny(Data.TRUESHOT_IDS)
  if trueshot ~= nil then state.hasTrueshot = trueshot end
  local elune = spellKnown(Data.SPELL_IDS.elunes_light)
  if elune ~= nil then state.hasElunesLight = elune end
  local melee = {
    hasRaptor = Data.RAPTOR_IDS,
    hasMongoose = Data.MONGOOSE_IDS,
    hasWingClip = Data.WING_CLIP_IDS,
    hasImmolationTrap = Data.IMMOLATION_TRAP_IDS,
    hasAspectBeast = Data.ASPECT_BEAST_IDS,
    hasStriderKick = { [Data.SPELL_IDS.strider_kick] = true },
  }
  local names = {
    hasRaptor = Data.SPELL_NAMES.raptor,
    hasMongoose = Data.SPELL_NAMES.mongoose,
    hasWingClip = Data.SPELL_NAMES.wing_clip,
    hasImmolationTrap = Data.SPELL_NAMES.immolation_trap,
    hasAspectBeast = Data.SPELL_NAMES.aspect_beast,
    hasStriderKick = Data.SPELL_NAMES.strider_kick,
  }
  for field, ids in pairs(melee) do
    local known = playerKnowsAny(ids)
    -- A rank id missing from the list must not hide the spell: ask by name too.
    if known ~= true and knownByName(names[field]) then known = true end
    if known ~= nil then state[field] = known end
  end

  if state.fury then
    local fury = {
      hasBloodthirst = Data.BLOODTHIRST_IDS,
      hasWhirlwind = { [Data.SPELL_IDS.whirlwind] = true },
      hasExecute = Data.EXECUTE_IDS,
      hasHeroicStrike = Data.HEROIC_STRIKE_IDS,
      hasSunder = Data.SUNDER_IDS,
      hasDeathWish = { [Data.SPELL_IDS.death_wish] = true },
      hasOverpower = Data.OVERPOWER_IDS,
      hasSpearingStrike = { [Data.SPELL_IDS.spearing_strike] = true },
      hasRend = Data.REND_IDS,
      hasHamstring = Data.HAMSTRING_IDS,
      hasRecklessSwings = { [Data.SPELL_IDS.reckless_swings] = true },
      hasBloodrage = { [Data.SPELL_IDS.bloodrage] = true },
      hasBerserkerRage = { [Data.SPELL_IDS.berserker_rage] = true },
      hasBattleShout = Data.BATTLE_SHOUT_IDS,
      hasBattleStance = { [Data.SPELL_IDS.battle_stance] = true },
      hasBerserkerStance = { [Data.SPELL_IDS.berserker_stance] = true },
      hasCharge = Data.CHARGE_IDS,
      hasIntercept = Data.INTERCEPT_IDS,
      hasImprovedBerserkerRage = { [20500] = true },
    }
    local furyNames = {
      hasBloodthirst = Data.SPELL_NAMES.bloodthirst,
      hasWhirlwind = Data.SPELL_NAMES.whirlwind,
      hasExecute = Data.SPELL_NAMES.execute,
      hasHeroicStrike = Data.SPELL_NAMES.heroic_strike,
      hasSunder = Data.SPELL_NAMES.sunder,
      hasDeathWish = Data.SPELL_NAMES.death_wish,
      hasOverpower = Data.SPELL_NAMES.overpower,
      hasSpearingStrike = Data.SPELL_NAMES.spearing_strike,
      hasRend = Data.SPELL_NAMES.rend,
      hasHamstring = Data.SPELL_NAMES.hamstring,
      hasRecklessSwings = Data.SPELL_NAMES.reckless_swings,
      hasBloodrage = Data.SPELL_NAMES.bloodrage,
      hasBerserkerRage = Data.SPELL_NAMES.berserker_rage,
      hasBattleShout = Data.SPELL_NAMES.battle_shout,
      hasBattleStance = Data.SPELL_NAMES.battle_stance,
      hasBerserkerStance = Data.SPELL_NAMES.berserker_stance,
      hasCharge = Data.SPELL_NAMES.charge,
      hasIntercept = Data.SPELL_NAMES.intercept,
    }
    for field, ids in pairs(fury) do
      local known = playerKnowsAny(ids)
      if known ~= true and furyNames[field] and knownByName(furyNames[field]) then known = true end
      if known ~= nil then state[field] = known end
    end
  end
end

--- "auto" (default), "melee" or "ranged". Auto picks melee when Survival has the most points.
local function modeSetting()
  local mode = RotatorDB and RotatorDB.mode
  if mode == "melee" or mode == "ranged" then return mode end
  return "auto"
end

local function refreshMode()
  if state.fury then
    state.melee = false
    return
  end
  local mode = modeSetting()
  if mode == "melee" then
    state.melee = true
  elseif mode == "ranged" then
    state.melee = false
  else
    local p = state.talentPoints or {}
    local sv, bm, mm = p.sv or 0, p.bm or 0, p.mm or 0
    state.melee = sv > bm and sv > mm
  end
end

--- Every input to the melee plan's Back out / Mongoose decisions.
function State.DebugMelee()
  local now = GetTime and GetTime() or 0
  local s = State.Get()
  local cdm = s.cdm or {}
  local range = s.range or {}
  local guid = s.targetGUID
  local stingExp = guid and s.debuffs[guid] and s.debuffs[guid][SPELLS.STING]
  local lines = {
    "melee plan=" .. tostring(s.melee) .. "  band=" .. tostring(range.band) .. "  meleeCheck=" .. tostring(range.melee),
    "Strider Kick buff: bar=" .. tostring(CDM and CDM.IsTrackedAuraActive and CDM.IsTrackedAuraActive(SPELLS.STRIDER_KICK))
      .. "  used=" .. tostring(cdm[SPELLS.STRIDER_KICK])
      .. "  castWindow=" .. string.format("%.1f", math.max(0, (s.striderUntil or 0) - now)) .. "s",
    "Serpent Sting: track=" .. tostring(s.trackSting)
      .. "  bar=" .. tostring(cdm[SPELLS.STING])
      .. "  timer=" .. (type(stingExp) == "number" and string.format("%.1f", stingExp - now) .. "s" or "none")
      .. "  noMana=" .. tostring(s.oom and s.oom[SPELLS.STING])
      .. "  immune=" .. tostring(Priority.stingIsImmune(s)),
    "Mongoose: exposePrey=" .. tostring(cdm[SPELLS.EXPOSE_PREY]) .. "  defensiveState=" .. tostring(cdm[SPELLS.DEFENSIVE_STATE])
      .. "  usable=" .. tostring(s.mongooseUsable),
    "Raptor queued=" .. tostring(s.raptorQueued),
    "Hunter's Mark on target: " .. tostring(s.markOnTarget) .. "  (nil = target debuffs unreadable)",
    "Traps: other traps cooling for "
      .. string.format("%.1f", math.max(0, (s.otherTrapUntil or 0) - now)) .. "s",
    "Aspect of the Beast: known=" .. tostring(s.hasAspectBeast) .. "  active=" .. tostring(s.aspectBeastActive)
      .. "  bar=" .. tostring(CDM and CDM.IsTrackedAuraActive and CDM.IsTrackedAuraActive(SPELLS.ASPECT_BEAST)),
    "Buff check: " .. tostring(hasAspectBeastBuff()) .. "  buffs: " .. buffNames(),
  }
  local sug = Priority.evaluate(s, now)
  lines[#lines + 1] = "now suggesting: " .. tostring(sug and sug.key)
  return lines
end

function State.SetMode(mode)
  RotatorDB = RotatorDB or {}
  if mode == "melee" or mode == "ranged" then
    RotatorDB.mode = mode
  else
    RotatorDB.mode = nil
  end
  refreshMode()
  return modeSetting(), state.melee
end

--- Serpent Sting in the priority plan. Nil/true in RotatorDB.sting means on.
function State.TrackSting()
  return not RotatorDB or RotatorDB.sting ~= false
end

function State.SetTrackSting(on)
  RotatorDB = RotatorDB or {}
  RotatorDB.sting = on and true or false
  state.trackSting = RotatorDB.sting
  return state.trackSting
end

function State.ToggleTrackSting()
  return State.SetTrackSting(not State.TrackSting())
end

local function refreshRapidFire(now)
  now = now or (GetTime and GetTime() or 0)
  local tracked = trackedAura(SPELLS.RAPID_FIRE)
  if tracked == false then
    state.rapidFireUntil = 0
    state.rapidFireHold = false
    return
  end
  -- Tracked bar says it is up, and we never saw the cast (reload, or it was
  -- already running). One 15s window from this sighting; the bar clears it.
  if tracked == true and not state.rapidFireHold and (state.rapidFireUntil or 0) <= now then
    local dur = (state.timings and state.timings.rapid_fire_duration) or Data.DEFAULTS.rapid_fire_duration or 15
    state.rapidFireUntil = now + dur
    state.rapidFireHold = true
  end
end

local function refreshSniperRange(now)
  now = now or (GetTime and GetTime() or 0)
  -- Do not use trackedAura(): that grace is keyed off lastCast, which for Sniper
  -- is the start of a 4s cast, before the range buff exists.
  local tracked = CDM and CDM.IsTrackedAuraActive and CDM.IsTrackedAuraActive(SPELLS.SNIPER)
  if tracked == false then
    -- Bar can lag the landing by a moment. Keep a window we just opened.
    local untilAt = state.sniperRangeUntil or 0
    local dur = (state.timings and state.timings.sniper_range_duration)
      or Data.DEFAULTS.sniper_range_duration or 10
    if untilAt > now and (untilAt - now) > (dur - 1.5) then
      return
    end
    state.sniperRangeUntil = 0
    state.sniperRangeCharges = 0
    state.sniperRangeHold = false
    return
  end
  -- Tracked bar says the range buff is up, and we never saw the cast.
  -- One 10s window from this sighting; the bar (or the shot count) clears it.
  if tracked == true and not state.sniperRangeHold and (state.sniperRangeUntil or 0) <= now then
    local dur = (state.timings and state.timings.sniper_range_duration)
      or Data.DEFAULTS.sniper_range_duration or 10
    state.sniperRangeUntil = now + dur
    if (state.sniperRangeCharges or 0) <= 0 then
      state.sniperRangeCharges = (state.timings and state.timings.sniper_range_charges)
        or Data.DEFAULTS.sniper_range_charges or 3
    end
    state.sniperRangeHold = true
  end
  if (state.sniperRangeUntil or 0) > 0 and state.sniperRangeUntil <= now then
    state.sniperRangeUntil = 0
    state.sniperRangeCharges = 0
  end
end

local function refreshTrueshot()
  -- Another hunter's Trueshot can show on the tracked bar. Read it only
  -- out of combat; in combat the last out-of-combat result is left alone
  -- and the priority ignores Trueshot.
  if state.inCombat then return end
  -- Trueshot Aura is a tracked bar.
  local tracked = trackedAura(SPELLS.TRUESHOT)
  if tracked ~= nil then
    state.trueshotActive = tracked
    return
  end
  local scanned = scanTrueshotAura()
  if scanned ~= nil then
    state.trueshotActive = scanned
  end
end

function State.DebugAspect()
  local lines = {}
  lines[#lines + 1] = "aspectHawkActive=" .. tostring(state.aspectHawkActive)
  lines[#lines + 1] = "inCombat=" .. tostring(state.inCombat)
  local scanned = scanAspectHawkAura()
  lines[#lines + 1] = "scan=" .. tostring(scanned)
  if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
    for id in pairs(Data.ASPECT_HAWK_IDS) do
      local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
      local detail = "err"
      if ok then
        if aura == nil then
          detail = "nil"
        elseif isSecret(aura) then
          detail = "SECRET"
        elseif type(aura) == "table" then
          local sid = aura.spellId or aura.spellID
          detail = string.format("table name=%s id=%s", tostring(aura.name), tostring(sid))
        else
          detail = type(aura) .. ":" .. tostring(aura)
        end
      end
      lines[#lines + 1] = string.format("GetPlayerAuraBySpellID(%d)=%s", id, detail)
    end
  else
    lines[#lines + 1] = "GetPlayerAuraBySpellID missing"
  end
  if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
    local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", Data.SPELL_NAMES.aspect_hawk, "HELPFUL")
    lines[#lines + 1] = "GetAuraDataBySpellName=" .. (ok and (aura and "hit" or "nil") or "err")
  end
  return lines
end

function State.DebugSpec()
  local pts = state.talentPoints or {}
  return {
    "spec=" .. tostring(state.spec),
    "mode=" .. modeSetting() .. " melee=" .. tostring(state.melee),
    "points bm=" .. tostring(pts.bm) .. " mm=" .. tostring(pts.mm) .. " sv=" .. tostring(pts.sv),
    "hasSniper=" .. tostring(state.hasSniper),
    "hasBestialWrath=" .. tostring(state.hasBestialWrath),
    "hasTrueshot=" .. tostring(state.hasTrueshot),
  }
end

local function learnCooldown(key, spellID)
  if state.inCombat then return end
  if not C_Spell or not C_Spell.GetSpellCooldown then return end
  local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
  if not ok or type(info) ~= "table" then return end
  local duration = info.duration
  if not plainNumber(duration) or duration <= 1.6 then return end -- ignore GCD
  RotatorDB = RotatorDB or {}
  RotatorDB.learned = RotatorDB.learned or {}
  if key == SPELLS.HAWK or key == SPELLS.ARCANE then
    RotatorDB.learned.shared_cd = duration
    if key == SPELLS.ARCANE then
      RotatorDB.learned.arcane_cd = duration
    end
  elseif key == SPELLS.AIMED then
    RotatorDB.learned.aimed_cd = duration
  elseif key == SPELLS.MULTI then
    RotatorDB.learned.multi_cd = duration
  elseif key == SPELLS.SNIPER then
    RotatorDB.learned.sniper_cd = duration
  elseif key == SPELLS.BESTIAL_WRATH then
    RotatorDB.learned.bestial_wrath_cd = duration
  elseif key == SPELLS.RAPID_FIRE then
    RotatorDB.learned.rapid_fire_cd = duration
  elseif key == SPELLS.ELUNES_LIGHT then
    RotatorDB.learned.elunes_light_cd = duration
  elseif Data.MELEE_RANGE[key] or key == SPELLS.IMMOLATION_TRAP then
    local field = Data.COOLDOWN_FIELDS[key]
    if field then RotatorDB.learned[field] = duration end
  end
  mergeTimings()
end

local tooltipCooldownDone = false
local tooltipCooldownAt = 0
local spellTip

local function tooltipSpellRows()
  local function sortedIds(set)
    local ids = {}
    for id in pairs(set or {}) do
      ids[#ids + 1] = id
    end
    table.sort(ids)
    return ids
  end
  return {
    { field = "arcane_cd", ids = { Data.SPELL_IDS.arcane } },
    { field = "aimed_cd", ids = { Data.SPELL_IDS.aimed } },
    { field = "multi_cd", ids = sortedIds(Data.MULTI_IDS) },
    { field = "sniper_cd", ids = sortedIds(Data.SNIPER_IDS) },
    { field = "bestial_wrath_cd", ids = { Data.SPELL_IDS.bestial_wrath } },
    { field = "rapid_fire_cd", ids = { Data.SPELL_IDS.rapid_fire } },
    { field = "elunes_light_cd", ids = { Data.SPELL_IDS.elunes_light } },
    { field = "raptor_cd", ids = sortedIds(Data.RAPTOR_IDS) },
    { field = "mongoose_cd", ids = sortedIds(Data.MONGOOSE_IDS) },
    { field = "strider_kick_cd", ids = { Data.SPELL_IDS.strider_kick } },
    { field = "immolation_trap_cd", ids = sortedIds(Data.IMMOLATION_TRAP_IDS) },
    { field = "bloodthirst_cd", ids = sortedIds(Data.BLOODTHIRST_IDS) },
    { field = "whirlwind_cd", ids = { Data.SPELL_IDS.whirlwind } },
    { field = "death_wish_cd", ids = { Data.SPELL_IDS.death_wish } },
    { field = "overpower_cd", ids = sortedIds(Data.OVERPOWER_IDS) },
    { field = "spearing_strike_cd", ids = { Data.SPELL_IDS.spearing_strike } },
    { field = "reckless_swings_cd", ids = { Data.SPELL_IDS.reckless_swings } },
    { field = "bloodrage_cd", ids = { Data.SPELL_IDS.bloodrage } },
    { field = "berserker_rage_cd", ids = { Data.SPELL_IDS.berserker_rage } },
    { field = "charge_cd", ids = sortedIds(Data.CHARGE_IDS) },
    { field = "intercept_cd", ids = sortedIds(Data.INTERCEPT_IDS) },
  }
end

local function addTooltipText(parts, text)
  -- isSecret first: comparing a secret tooltip line to "" throws while tainted.
  if isSecret(text) or type(text) ~= "string" or text == "" then return end
  parts[#parts + 1] = text
end

local function hiddenTooltipText(spellID)
  if not CreateFrame or not GameTooltipTemplate then return nil end
  if not spellTip then
    local parent = WorldFrame or UIParent
    if not parent then return nil end
    spellTip = CreateFrame("GameTooltip", "RotatorSpellTip", nil, "GameTooltipTemplate")
    spellTip:SetOwner(parent, "ANCHOR_NONE")
  end
  spellTip:ClearLines()
  if not spellTip.SetSpellByID then return nil end
  local ok = pcall(spellTip.SetSpellByID, spellTip, spellID)
  if not ok or not spellTip.NumLines then return nil end
  local parts = {}
  for i = 1, spellTip:NumLines() do
    local left = _G["RotatorSpellTipTextLeft" .. i]
    local right = _G["RotatorSpellTipTextRight" .. i]
    if left and left.GetText then addTooltipText(parts, left:GetText()) end
    if right and right.GetText then addTooltipText(parts, right:GetText()) end
  end
  spellTip:Hide()
  if #parts == 0 then return nil end
  return table.concat(parts, "\n")
end

local function cooldownFromSpell(spellID)
  local parts = {}
  if C_Spell and C_Spell.GetSpellDescription then
    local ok, desc = pcall(C_Spell.GetSpellDescription, spellID)
    if ok then addTooltipText(parts, desc) end
  end
  if C_TooltipInfo and C_TooltipInfo.GetSpellByID then
    local ok, tip = pcall(C_TooltipInfo.GetSpellByID, spellID)
    if ok and type(tip) == "table" and not isSecret(tip) and type(tip.lines) == "table" and not isSecret(tip.lines) then
      for i = 1, #tip.lines do
        local line = tip.lines[i]
        if type(line) == "table" and not isSecret(line) then
          addTooltipText(parts, line.leftText)
          addTooltipText(parts, line.rightText)
        end
      end
    end
  end
  local parsed = #parts > 0 and Data.CooldownFromTooltip(table.concat(parts, "\n"))
  if parsed then return parsed end
  local hidden = hiddenTooltipText(spellID)
  if hidden then return Data.CooldownFromTooltip(hidden) end
  return nil
end

function State.ReadSpellCooldown(spellID)
  if type(spellID) ~= "number" then return nil end
  return cooldownFromSpell(spellID)
end

local function learnTooltipCooldowns()
  if state.inCombat or tooltipCooldownDone then return end
  local now = GetTime and GetTime() or 0
  if now - tooltipCooldownAt < 2 then return end
  tooltipCooldownAt = now
  RotatorDB = RotatorDB or {}
  RotatorDB.learned = RotatorDB.learned or {}
  local pending = false
  local changed = false
  for _, row in ipairs(tooltipSpellRows()) do
    local found
    for i = #row.ids, 1, -1 do
      local cd = row.ids[i] and cooldownFromSpell(row.ids[i])
      if cd then
        found = cd
        break
      end
    end
    if found then
      if RotatorDB.learned[row.field] ~= found then
        RotatorDB.learned[row.field] = found
        changed = true
      end
    else
      pending = true
    end
  end
  if changed then mergeTimings() end
  if not pending then tooltipCooldownDone = true end
end

local function learnHawkLifetime(spellID)
  if not C_Spell or not C_Spell.GetSpellDescription then return end
  local ok, desc = pcall(C_Spell.GetSpellDescription, spellID)
  if not ok or type(desc) ~= "string" or isSecret(desc) then return end
  local n = tonumber(desc:match("for ([%d%.]+) sec"))
  if n and n > 0 and n < 300 then
    RotatorDB = RotatorDB or {}
    RotatorDB.learned = RotatorDB.learned or {}
    RotatorDB.learned.hawk_lifetime = n
    if tracker then tracker.lifetime = n end
    mergeTimings()
  end
end

-- Keep an expired Mark/Sting stamp. Priority uses it to reapply and to hold
-- Aimed Shot. Deleting it the frame it expires lets Cooldown Manager "up"
-- (that boolean lags the aura drop) treat the debuff as still active.
-- Other targets are forgotten once every stamp is this far past expiry.
local DEBUFF_RETAIN = 180

local function pruneDebuffs(now)
  local current = state.targetGUID
  for guid, bag in pairs(state.debuffs) do
    if guid ~= current then
      local keep = false
      for _, exp in pairs(bag) do
        if type(exp) == "number" and exp > now - DEBUFF_RETAIN then
          keep = true
          break
        end
      end
      if not keep then state.debuffs[guid] = nil end
    end
  end
end

local function syncHawks(now)
  if not tracker then return end
  state.hawks = Hawks.snapshot(tracker, now)
end

local function auraIsMark(name, spellId)
  if type(spellId) == "number" and not isSecret(spellId) and Data.MARK_IDS[spellId] then return true end
  return type(name) == "string" and not isSecret(name)
    and name:lower() == Data.SPELL_NAMES.mark:lower()
end

--- Hunter's Mark on the current target: true / false when its debuffs were
--- readable, nil when there is no target or they are hidden.
local function readTargetMark()
  if not UnitExists or not UnitExists("target") then return nil end
  local readable = false
  local getDebuff = C_UnitAuras and (C_UnitAuras.GetDebuffDataByIndex or C_UnitAuras.GetAuraDataByIndex)
  if getDebuff then
    for i = 1, 40 do
      local ok, aura = pcall(getDebuff, "target", i, "HARMFUL")
      if ok then
        -- An empty slot is an answer too: no more debuffs on the target.
        if not aura then readable = true; break end
        if not isSecret(aura) then
          local okF, name, id = pcall(function() return aura.name, aura.spellId or aura.spellID end)
          if okF then
            readable = true
            if auraIsMark(name, id) then return true end
          end
        end
      end
    end
  end
  if UnitDebuff then
    for i = 1, 40 do
      local ok, name, _, _, _, _, _, _, _, id = pcall(UnitDebuff, "target", i)
      if ok then
        if name == nil then readable = true; break end
        if not isSecret(name) then
          readable = true
          if auraIsMark(name, id) then return true end
        end
      end
    end
  end
  if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
    local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "target", Data.SPELL_NAMES.mark, "HARMFUL")
    if ok and aura and not isSecret(aura) then return true end
  end
  if readable then return false end
  return nil
end

local function syncCDM()
  if not CDM or not CDM.IsTrackedAuraActive then
    state.cdm = {}
    local mark = readTargetMark()
    state.markOnTarget = mark
    if mark ~= nil then state.cdm[SPELLS.MARK] = mark end
    return
  end
  state.cdm = {
    [SPELLS.MARK] = CDM.IsTrackedAuraActive(SPELLS.MARK),
    [SPELLS.STING] = CDM.IsTrackedAuraActive(SPELLS.STING),
    [SPELLS.SNIPER] = CDM.IsTrackedAuraActive(SPELLS.SNIPER),
  }
  -- The target's own debuffs beat the bar, which can show a mark on another mob.
  local mark = readTargetMark()
  state.markOnTarget = mark
  if mark ~= nil then
    state.cdm[SPELLS.MARK] = mark
    if mark and state.targetGUID and state.markImmune then
      state.markImmune[state.targetGUID] = nil
    end
  end
  if state.melee then
    state.cdm[SPELLS.EXPOSE_PREY] = CDM.IsTrackedAuraActive(SPELLS.EXPOSE_PREY)
    state.cdm[SPELLS.DEFENSIVE_STATE] = CDM.IsTrackedAuraActive(SPELLS.DEFENSIVE_STATE)
    -- Strider Kick's speed buff: the tracked bar (a fresh cast beats a bar that
    -- has not lit yet), else the cast plus the tooltip duration.
    local strider = trackedAura(SPELLS.STRIDER_KICK)
    if strider == nil and (state.striderUntil or 0) > 0 then
      strider = (GetTime and GetTime() or 0) < state.striderUntil
    end
    state.cdm[SPELLS.STRIDER_KICK] = strider
  end
  if state.fury then
    state.cdm[SPELLS.BATTLE_SHOUT] = CDM.IsTrackedAuraActive(SPELLS.BATTLE_SHOUT)
    state.cdm[SPELLS.OVERPOWER_WINDOW] = CDM.IsTrackedAuraActive(SPELLS.OVERPOWER_WINDOW)
    state.cdm[SPELLS.REND] = CDM.IsTrackedAuraActive(SPELLS.REND)
    state.cdm[SPELLS.WINDFURY_TOTEM] = CDM.IsTrackedAuraActive(SPELLS.WINDFURY_TOTEM)
    state.cdm[SPELLS.DEATH_WISH] = CDM.IsTrackedAuraActive(SPELLS.DEATH_WISH)
    state.cdm[SPELLS.EXPOSE_ARMOR] = CDM.IsTrackedAuraActive(SPELLS.EXPOSE_ARMOR)
    if state.cdm[SPELLS.BATTLE_SHOUT] == true then
      state.battleShoutActive = true
    elseif state.cdm[SPELLS.BATTLE_SHOUT] == false then
      state.battleShoutActive = false
      state.battleShoutUntil = 0
    end
    if state.cdm[SPELLS.REND] == true then
      state.rendActive = true
    elseif state.cdm[SPELLS.REND] == false then
      state.rendActive = false
    end
    if state.cdm[SPELLS.WINDFURY_TOTEM] ~= nil then
      state.windfuryUp = state.cdm[SPELLS.WINDFURY_TOTEM]
    end
    if state.cdm[SPELLS.EXPOSE_ARMOR] ~= nil then
      state.exposeArmor = state.cdm[SPELLS.EXPOSE_ARMOR]
    end
  end
end

--- Seconds of Strider Kick's speed buff, from the tooltip ("for 4 sec"), or nil.
local function striderBuffSeconds(spellID)
  RotatorDB = RotatorDB or {}
  RotatorDB.learned = RotatorDB.learned or {}
  if C_Spell and C_Spell.GetSpellDescription then
    local ok, desc = pcall(C_Spell.GetSpellDescription, spellID or Data.SPELL_IDS.strider_kick)
    if ok and type(desc) == "string" and not isSecret(desc) then
      local n = tonumber(desc:match("for ([%d%.]+) sec"))
      if n and n > 0 and n < 60 then
        RotatorDB.learned.strider_kick_buff = n
        return n
      end
    end
  end
  local saved = RotatorDB.learned.strider_kick_buff
  if type(saved) == "number" and saved > 0 then return saved end
  return nil
end

local function plainBool(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, v = pcall(fn, ...)
  if not ok or v == nil or isSecret(v) then return nil end
  return not not v
end

local function spellUsableByName(name)
  if type(name) ~= "string" then return nil end
  if C_Spell and C_Spell.IsSpellUsable then
    local ok, v = pcall(C_Spell.IsSpellUsable, name)
    if ok and v ~= nil and not isSecret(v) then return not not v end
  end
  if IsUsableSpell then
    local ok, v = pcall(IsUsableSpell, name)
    if ok and v ~= nil and not isSecret(v) then return not not v end
  end
  return nil
end

local function syncRage()
  state.rageReadable = false
  state.rage = nil
  if not UnitPower then return end
  local powerType = (Enum and Enum.PowerType and Enum.PowerType.Rage) or 1
  local ok, rage = pcall(UnitPower, "player", powerType)
  if ok and plainNumber(rage) then
    state.rage = rage
    state.rageReadable = true
  end
end

local function syncStance()
  if type(GetShapeshiftForm) == "function" then
    local ok, form = pcall(GetShapeshiftForm)
    if ok and plainNumber(form) then
      -- Forever / Classic: 1 Battle, 2 Defensive, 3 Berserker.
      if form == 1 then state.stance = "battle"; return end
      if form == 2 then state.stance = "defensive"; return end
      if form == 3 then state.stance = "berserker"; return end
      if form == 0 then state.stance = nil; return end
    end
  end
end

local function syncWeapon()
  if not GetInventoryItemLink then return end
  local ok, link = pcall(GetInventoryItemLink, "player", 16)
  if not ok or type(link) ~= "string" or isSecret(link) then return end
  local name, _, _, _, _, _, subType = GetItemInfo(link)
  if isSecret(subType) then return end
  if type(subType) == "string" then
    state.twoHand = Data.IsTwoHandWeapon(subType)
    return
  end
  -- Fallback: inspect the link subtype token when GetItemInfo is cold.
  local lower = link:lower()
  state.twoHand = lower:find("two%-handed", 1, false) ~= nil
    or lower:find("polearm", 1, true) ~= nil
end

local function readSunderStacks()
  local stacks = nil
  if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
    local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "target", Data.SPELL_NAMES.sunder, "HARMFUL")
    if ok and aura and not isSecret(aura) then
      local n = aura.applications or aura.stacks or aura.count
      if plainNumber(n) then stacks = n end
      if stacks == nil then stacks = 1 end
    end
  end
  if stacks == nil and UnitDebuff then
    for i = 1, 40 do
      local name, _, count = UnitDebuff("target", i)
      if not name then break end
      if isSecret(name) then break end
      if Data.NameMatches(name, SPELLS.SUNDER) then
        if plainNumber(count) then stacks = count else stacks = 1 end
        break
      end
    end
  end
  return stacks
end

--- Raptor Strike waiting for the swing, and Mongoose Bite's own usable flag.
local function syncMelee()
  if state.fury then
    state.raptorQueued = false
    state.mongooseUsable = nil
    local hsName = Data.SPELL_NAMES.heroic_strike
    local queued = C_Spell and plainBool(C_Spell.IsCurrentSpell, hsName)
    if queued == nil then queued = plainBool(IsCurrentSpell, hsName) end
    state.heroicQueued = queued == true
    state.executeUsable = spellUsableByName(Data.SPELL_NAMES.execute)
    state.overpowerUsable = spellUsableByName(Data.SPELL_NAMES.overpower)
    syncRage()
    syncStance()
    syncWeapon()
    local stacks = readSunderStacks()
    if stacks ~= nil then
      state.sunderStacks = stacks
    elseif state.sunderGUID ~= state.targetGUID then
      state.sunderStacks = 0
      state.sunderGUID = state.targetGUID
    end
    return
  end
  if not state.melee then
    state.raptorQueued = false
    state.mongooseUsable = nil
    return
  end
  local raptorName = Data.SPELL_NAMES.raptor
  local queued = C_Spell and plainBool(C_Spell.IsCurrentSpell, raptorName)
  if queued == nil then queued = plainBool(IsCurrentSpell, raptorName) end
  state.raptorQueued = queued == true

  state.mongooseUsable = spellUsableByName(Data.SPELL_NAMES.mongoose)
end

--- Every input to the Fury plan.
function State.DebugFury()
  local now = GetTime and GetTime() or 0
  local s = State.Get()
  local cdm = s.cdm or {}
  local lines = {
    "fury plan=" .. tostring(s.fury) .. "  twoHand=" .. tostring(s.twoHand)
      .. "  stance=" .. tostring(s.stance),
    "rage=" .. tostring(s.rage) .. "  readable=" .. tostring(s.rageReadable),
    "executeUsable=" .. tostring(s.executeUsable)
      .. "  heroicQueued=" .. tostring(s.heroicQueued)
      .. "  overpowerWindow=" .. tostring(cdm[SPELLS.OVERPOWER_WINDOW]),
    "sunderStacks=" .. tostring(s.sunderStacks)
      .. "  exposeArmor=" .. tostring(s.exposeArmor or cdm[SPELLS.EXPOSE_ARMOR]),
    "rend=" .. tostring(s.rendActive or cdm[SPELLS.REND])
      .. "  battleShout=" .. tostring(s.battleShoutActive or cdm[SPELLS.BATTLE_SHOUT])
      .. "  windfury=" .. tostring(s.windfuryUp or cdm[SPELLS.WINDFURY_TOTEM]),
    "creatureType=" .. tostring(s.creatureType) .. "  id=" .. tostring(s.creatureTypeId),
    "spearing=" .. tostring(s.hasSpearingStrike)
      .. "  recklessSwings=" .. tostring(s.hasRecklessSwings)
      .. "  improvedBR=" .. tostring(s.hasImprovedBerserkerRage),
  }
  local sug = Priority.evaluate(s, now)
  lines[#lines + 1] = "now suggesting: " .. tostring(sug and sug.key)
  return lines
end

local function syncRange()
  if not Range or not Range.Refresh then
    state.range = { band = nil, inRange = {} }
    return
  end
  Range.Refresh()
  state.range = Range.Snapshot()
  if Priority.applySniperRange then
    Priority.applySniperRange(state, GetTime and GetTime() or 0)
  end
end

--- Forever hides UnitPower mana; IsSpellUsable's second return is a plain OOM flag.
local function spellIsOom(spellID)
  if not spellID then return nil end
  if C_Spell and C_Spell.IsSpellUsable then
    local ok, usable, noPower = pcall(C_Spell.IsSpellUsable, spellID)
    if ok and not isSecret(noPower) and noPower ~= nil then
      return not not noPower
    end
  end
  if IsUsableSpell then
    local ok, usable, noPower = pcall(IsUsableSpell, spellID)
    if ok and not isSecret(noPower) and noPower ~= nil then
      return not not noPower
    end
  end
  return nil
end

local function syncOom()
  local oom = {}
  for key, id in pairs(Data.SPELL_IDS or {}) do
    if key ~= SPELLS.AUTO_SHOT and not Data.IsTrackingKey(key) then
      local v = spellIsOom(id)
      if v ~= nil then oom[key] = v end
    end
  end
  state.oom = oom
end

function State.IsOom(key)
  if not key then return false end
  if state.oom and state.oom[key] ~= nil then
    return state.oom[key] and true or false
  end
  local id = Data.SPELL_IDS and Data.SPELL_IDS[key]
  return spellIsOom(id) == true
end

local function targetIsDead()
  -- Corpses are still UnitCanAttack-true; never treat them as rotation targets.
  if UnitIsDeadOrGhost then
    local ok, dead = pcall(UnitIsDeadOrGhost, "target")
    if ok and not isSecret(dead) then return not not dead end
  end
  if UnitIsDead then
    local ok, dead = pcall(UnitIsDead, "target")
    if ok and not isSecret(dead) then return not not dead end
  end
  return false
end

local function readCreatureType()
  state.creatureType = nil
  state.creatureTypeId = nil
  if not UnitCreatureType then return end
  local ok, name, typeId = pcall(UnitCreatureType, "target")
  if not ok then return end
  if type(name) == "string" and not isSecret(name) then
    state.creatureType = name
  end
  if plainNumber(typeId) then
    state.creatureTypeId = typeId
  elseif type(name) == "string" and not isSecret(name) and Data.CREATURE_TRACKING then
    local lower = name:lower()
    for typeName, spellKey in pairs(Data.CREATURE_TRACKING) do
      if lower == typeName then
        state.creatureTypeId = Data.TYPE_ID_BY_KEY and Data.TYPE_ID_BY_KEY[spellKey]
        break
      end
    end
  end
end

local function updateTarget()
  local exists = UnitExists and UnitExists("target")
  local dead = exists and targetIsDead()
  local enemy = exists and not dead and UnitCanAttack and UnitCanAttack("player", "target")
  state.hasHostileTarget = not not enemy
  local guid = safeGUID("target")
  if not exists or dead or not enemy then
    -- Drop corpse / friendly GUID so Mark/Sting are not suggested on them.
    state.targetGUID = nil
    state.creatureType = nil
    state.creatureTypeId = nil
    return
  end
  local prev = state.targetGUID
  if guid then
    state.targetGUID = guid
  elseif not guid then
    -- GUID secret/unreadable: keep previous only while still on a live hostile.
    state.targetGUID = state.targetGUID or "current"
  end
  if state.fury and state.targetGUID ~= prev then
    state.sunderStacks = 0
    state.sunderGUID = state.targetGUID
  end
  if state.fury then
    readCreatureType()
  end
end

local function onCastSucceeded(spellID)
  local now = GetTime()
  local key = resolveSpellKey(spellID)
  if not key then return end

  -- Auto Shot is not on the GCD and Forever has no Auto Shot clipping; ignore it entirely.
  if key == SPELLS.AUTO_SHOT then return end

  -- Tracking is a separate indicator. Don't treat the cast as a rotational GCD.
  if Data.IsTrackingKey(key) then
    if ns.Tracking and ns.Tracking.NoteCast then ns.Tracking.NoteCast(spellID) end
    if ns.HUD then ns.HUD.Refresh() end
    return
  end

  -- Aspects: only one active; track Hawk from casts (works even when aura ID rank differs).
  if key == SPELLS.ASPECT_BEAST then
    state.aspectBeastActive = true
    state.aspectHawkActive = false
    state.lastCast[key] = now
    if ns.HUD then ns.HUD.Refresh() end
    if ns.Probe then ns.Probe.onCast(spellID, key) end
    return
  end
  if key == SPELLS.ASPECT_HAWK then
    state.aspectHawkActive = true
    state.aspectBeastActive = false
    state.lastCast[key] = now
    if ns.HUD then ns.HUD.Refresh() end
    if ns.Probe then ns.Probe.onCast(spellID, key) end
    return
  end
  if key == "aspect_other" then
    state.aspectHawkActive = false
    state.aspectBeastActive = false
    if ns.HUD then ns.HUD.Refresh() end
    if ns.Probe then ns.Probe.onCast(spellID, key) end
    return
  end
  if key == "trap_other" then
    -- Freezing / Frost / Explosive Trap: no Immolation Trap while any trap cools.
    local t = mergeTimings()
    state.gcdUntil = now + t.gcd
    state.castingKey = nil
    state.castingUntil = now
    RotatorDB = RotatorDB or {}
    RotatorDB.learned = RotatorDB.learned or {}
    local learned = RotatorDB.learned
    -- This trap's own cooldown: learned, else the tooltip, else the trap lockout.
    local dur = Data.CooldownSeconds(spellID, learned)
    if not dur then
      local ok, n = pcall(State.ReadSpellCooldown, spellID)
      if ok and plainNumber(n) and n > 1.6 then
        dur = n
        learned.spells = learned.spells or {}
        learned.spells[spellID] = n
      end
    end
    if not dur then
      dur = (t.trap_shared_cd and t.trap_shared_cd > 0) and t.trap_shared_cd or t.immolation_trap_cd or 30
    end
    state.otherTraps = state.otherTraps or {}
    state.otherTraps[spellID] = { at = now, readyAt = now + dur }
    state.lastOtherTrap = now
    if ns.HUD then ns.HUD.Refresh() end
    if ns.Probe then ns.Probe.onCast(spellID, key) end
    return
  end
  if key == SPELLS.TRUESHOT then
    state.trueshotActive = true
    state.hasTrueshot = true
    state.lastCast[key] = now
    state.gcdUntil = now + mergeTimings().gcd
    state.castingKey = nil
    state.castingUntil = now
    if ns.HUD then ns.HUD.Refresh() end
    if ns.Probe then ns.Probe.onCast(spellID, key) end
    return
  end

  local t = mergeTimings()
  if key == SPELLS.BATTLE_STANCE or key == SPELLS.BERSERKER_STANCE then
    state.lastCast[key] = now
    state.lastStance = now
    state.lastCast[SPELLS.BATTLE_STANCE] = now
    state.lastCast[SPELLS.BERSERKER_STANCE] = now
    state.stance = (key == SPELLS.BATTLE_STANCE) and "battle" or "berserker"
    if ns.HUD then ns.HUD.Refresh() end
    if ns.Probe then ns.Probe.onCast(spellID, key) end
    return
  end
  if key == SPELLS.HEROIC_STRIKE then
    state.lastCast[key] = now
    state.heroicQueued = true
    if ns.HUD then ns.HUD.Refresh() end
    if ns.Probe then ns.Probe.onCast(spellID, key) end
    return
  end
  if key == SPELLS.BLOODRAGE then
    state.lastCast[key] = now
    learnCooldown(key, spellID)
    if ns.HUD then ns.HUD.Refresh() end
    if ns.Probe then ns.Probe.onCast(spellID, key) end
    return
  end
  if Data.OFF_GCD[key] then
    -- Raptor Strike: stamp the cooldown only. It does not start a global cooldown.
    state.lastCast[key] = now
    state.raptorQueued = false
    learnCooldown(key, spellID)
    if ns.HUD then ns.HUD.Refresh() end
    if ns.Probe then ns.Probe.onCast(spellID, key) end
    return
  end
  if key == SPELLS.RAPID_FIRE then
    state.rapidFireUntil = now + (t.rapid_fire_duration or 15)
    state.rapidFireHold = true
  end
  -- Range buff starts when Sniper Shot lands. Shots that consume it are stamped here
  -- so the next range check sees the remaining charges.
  if Priority.noteSniperRangeCast then
    Priority.noteSniperRangeCast(state, key, now)
  end
  -- Cooldowns start when the cast completes (SUCCESS), not at START.
  state.lastCast[key] = now
  local castLen = (key == SPELLS.AIMED and t.aimed_cast) or (key == SPELLS.SNIPER and t.sniper_cast)

  if key == SPELLS.HAWK or key == SPELLS.ARCANE then
    state.lastShared = now
    state.gcdUntil = now + t.gcd
    state.castingKey = nil
    state.castingUntil = now
  elseif castLen then
    state.castingKey = nil
    state.castingUntil = now
    if (state.gcdUntil or 0) < now then
      state.gcdUntil = now
    end
  else
    state.gcdUntil = now + t.gcd
    state.castingKey = nil
    state.castingUntil = now
  end

  if key == SPELLS.MARK or key == SPELLS.STING then
    updateTarget()
    local guid = state.targetGUID or "current"
    local alreadyImmune = (key == SPELLS.STING and Priority.stingIsImmune(state))
      or (key == SPELLS.MARK and Priority.markIsImmune(state))
    if key == SPELLS.MARK then
      -- One Hunter's Mark at a time: marking this target took it off the others.
      for other, bag in pairs(state.debuffs) do
        if other ~= guid and type(bag) == "table" then bag[SPELLS.MARK] = nil end
      end
    end
    if not alreadyImmune then
      state.debuffs[guid] = state.debuffs[guid] or {}
      local dur = (key == SPELLS.MARK) and t.mark_duration or t.sting_duration
      state.debuffs[guid][key] = now + dur
      if key == SPELLS.STING then
        local answer = Priority.noteStingCast(state, guid, now)
        if answer and ns.Probe then ns.Probe.note("sting " .. answer) end
      end
      local landedImmune = (key == SPELLS.STING and Priority.stingIsImmune(state))
        or (key == SPELLS.MARK and Priority.markIsImmune(state))
      if not landedImmune then
        Priority.noteDebuffCast(state, key, guid, now)
      end
    end
  end

  if key == SPELLS.HAWK then
    learnHawkLifetime(spellID)
    local dur = (tracker and tracker.lifetime) or t.hawk_lifetime
    Hawks.onCast(tracker, now, dur)
    if ns.Probe then ns.Probe.noteHawk("cast", Hawks.snapshot(tracker, now)) end
  end

  if key == SPELLS.BESTIAL_WRATH or key == SPELLS.RAPID_FIRE or key == SPELLS.ELUNES_LIGHT
      or key == SPELLS.AIMED or key == SPELLS.MULTI or key == SPELLS.SNIPER
      or key == SPELLS.HAWK or key == SPELLS.ARCANE
      or key == SPELLS.MONGOOSE or key == SPELLS.STRIDER_KICK or key == SPELLS.IMMOLATION_TRAP
      or key == SPELLS.BLOODTHIRST or key == SPELLS.WHIRLWIND or key == SPELLS.DEATH_WISH
      or key == SPELLS.OVERPOWER or key == SPELLS.SPEARING_STRIKE or key == SPELLS.RECKLESS_SWINGS
      or key == SPELLS.BERSERKER_RAGE or key == SPELLS.CHARGE or key == SPELLS.INTERCEPT then
    learnCooldown(key, spellID)
  end
  if key == SPELLS.STRIDER_KICK then
    local dur = striderBuffSeconds(spellID)
    state.striderUntil = dur and (now + dur) or 0
  end
  if key == SPELLS.SUNDER and state.fury then
    if state.sunderGUID ~= state.targetGUID then
      state.sunderStacks = 0
      state.sunderGUID = state.targetGUID
    end
    state.sunderStacks = math.min(5, (state.sunderStacks or 0) + 1)
  end
  if key == SPELLS.REND and state.fury then
    local guid = state.targetGUID or "current"
    state.debuffs[guid] = state.debuffs[guid] or {}
    state.debuffs[guid][SPELLS.REND] = now + (t.rend_duration or 21)
    state.rendActive = true
  end
  if key == SPELLS.BATTLE_SHOUT then
    state.battleShoutActive = true
    state.battleShoutUntil = now + (t.battle_shout_duration or 180)
  end
  if key == SPELLS.OVERPOWER then
    state.overpowerUsable = false
  end
  if key == SPELLS.EXECUTE or key == SPELLS.BLOODTHIRST or key == SPELLS.WHIRLWIND then
    -- A swing ability landing clears a queued Heroic Strike that never fired.
    if state.heroicQueued and not plainBool(IsCurrentSpell, Data.SPELL_NAMES.heroic_strike) then
      -- leave queued flag to syncMelee; it reads IsCurrentSpell each tick
    end
  end

  if not state.fury then
    syncHawks(now)
  end
  if ns.HUD then ns.HUD.Refresh() end
  if ns.Probe then ns.Probe.onCast(spellID, key) end
end

local function onCastStart(spellID)
  local now = GetTime()
  local key = resolveSpellKey(spellID)
  local t = mergeTimings()
  local len = Priority.castLength(state, key, now)
  if not len then return end
  state.castingKey = key
  state.castingUntil = now + len
  state.gcdUntil = now + t.gcd
  -- Cooldown stamps on SUCCESS (cast complete), not here.
  if ns.HUD then ns.HUD.Refresh() end
end

local function readTotem(slot)
  if not GetTotemInfo then return nil end
  local ok, have, name, start, dur, icon = pcall(GetTotemInfo, slot)
  if not ok then return nil end
  if isSecret(have) or isSecret(name) then return nil end
  if not have or not name or name == "" then return false end
  -- Hawk detection: icon match or name contains hawk-like word.
  local isHawk = false
  if icon and not isSecret(icon) and C_Spell and C_Spell.GetSpellTexture then
    for id in pairs(Data.HAWK_IDS) do
      local ok2, tex = pcall(C_Spell.GetSpellTexture, id)
      if ok2 and tex and tex == icon then isHawk = true break end
    end
  end
  if not isHawk and type(name) == "string" then
    local lower = name:lower()
    if lower:find("hawk", 1, true) then isHawk = true end
  end
  if not isHawk then return false end
  local st = plainNumber(start) and start or nil
  local du = plainNumber(dur) and dur or nil
  return true, st, du
end

local function onTotemChanged(slot)
  if isSecret(slot) or type(slot) ~= "number" then return end
  local now = GetTime()
  local readable, start, dur = readTotem(slot)
  -- readable: true/false/nil
  Hawks.onTotemChanged(tracker, now, slot, readable, start, dur)
  syncHawks(now)
  if ns.Probe then
    ns.Probe.onTotem(slot, readable, start, dur, tracker.log[#tracker.log])
  end
  if ns.HUD then ns.HUD.Refresh() end
end

local function clearStingAnswers()
  state.stingImmune = {}
  state.markImmune = {}
  state.debuffWatch = nil
  state.stingWatch = nil
  state.stingPending = nil
end

local function onUnitCombat(unit, action, school)
  -- UNIT_COMBAT is the floating combat text. Spell id is not included.
  -- A secret action cannot be branched on; leave the cast timer for CDM.
  if isSecret(unit) or unit ~= "target" then return end
  if isSecret(action) or type(action) ~= "string" then return end
  local schoolNum = nil
  if type(school) == "number" and not isSecret(school) then schoolNum = school end
  local now = GetTime()
  local answer = Priority.holdStingAnswer(state, action, schoolNum, now)
  if not answer then return end
  if ns.Probe then ns.Probe.note("sting " .. answer) end
  if ns.HUD then ns.HUD.Refresh() end
end

local function onCombat(entering)
  state.inCombat = entering
  -- Immunity is per fight. A new pull learns it again from the next sting.
  clearStingAnswers()
  if not entering then
    pruneDebuffs(GetTime())
    -- Keep hawk timers; clear only ephemeral current-target key if used.
  else
    if ns.Probe then ns.Probe.onCombatStart() end
  end
  if ns.HUD then ns.HUD.Refresh() end
end

local function syncCdAlerts()
  if ns.TestMode and ns.TestMode.Snapshot then
    state.cdAlert = ns.TestMode.Snapshot()
  end
  -- Other traps: the latest of the cast timer and the Essential Cooldowns
  -- alert wins per trap. Immolation Trap waits for the last one to come off.
  local now = GetTime and GetTime() or 0
  local traps = state.otherTraps or {}
  state.otherTraps = traps
  local alerts = ns.TestMode and ns.TestMode.TrapSnapshot and ns.TestMode.TrapSnapshot() or {}
  for id, alert in pairs(alerts) do
    local cast = traps[id]
    if not cast or alert.at >= cast.at - 0.05 then
      traps[id] = { at = alert.at, readyAt = alert.readyAt }
    end
  end
  local untilAt = 0
  for id, entry in pairs(traps) do
    if entry.readyAt > now then
      if entry.readyAt > untilAt then untilAt = entry.readyAt end
    elseif now - entry.readyAt > 120 then
      traps[id] = nil
    end
  end
  state.otherTrapUntil = untilAt
end

--- Known spells, spec, and melee/ranged mode. Only after login, spellbook, or talent/spec events.
local function refreshBuild()
  refreshKnownSpells()
  refreshSpec()
  refreshMode()
end

--- Live state without syncing auras/range. Safe for cheap HUD reads (CD numbers).
function State.Peek()
  return state
end

--- Refresh combat inputs. One path shared by Get and Evaluate.
function State.Sync(now)
  now = now or (GetTime and GetTime() or 0)
  updateTarget() -- death does not always fire PLAYER_TARGET_CHANGED
  pruneDebuffs(now)
  if not state.fury then
    syncHawks(now)
    refreshAspectHawk()
    refreshTrueshot()
    refreshRapidFire(now)
    refreshSniperRange(now)
  end
  learnTooltipCooldowns()
  syncCDM()
  if not state.fury then
    local missed = Priority.resolveDebuffBars(state, now)
    if missed and ns.Probe then ns.Probe.note(missed .. " immune") end
  end
  syncCdAlerts()
  syncRange()
  syncOom()
  syncMelee()
  return state
end

function State.Get()
  return State.Sync()
end

--- Evaluate after one sync. `queueDepth` defaults to 2; pass 0 to skip look-ahead.
function State.Evaluate(now, queueDepth)
  now = now or (GetTime and GetTime() or 0)
  State.Sync(now)
  local sug = Priority.evaluate(state, now)
  local queue = nil
  if queueDepth == nil then queueDepth = 2 end
  if queueDepth > 0 then
    queue = Priority.queue(state, now, queueDepth)
  end
  return sug, queue, Priority.cooldownRow(state, now)
end

function State.Init()
  mergeTimings()
  state.trackSting = State.TrackSting()
  local class = select(2, UnitClass and UnitClass("player") or nil)
  state.fury = (class == "WARRIOR")
  if state.fury then
    state.melee = false
  end
  tracker = Hawks.new({
    lifetime = state.timings.hawk_lifetime,
    linkWindow = state.timings.hawk_link_window,
    retireWindow = state.timings.hawk_retire_window,
    arrivalTimeout = state.timings.hawk_arrival_timeout,
  })
  ns.hawkTracker = tracker
  refreshBuild()
  if state.fury then
    syncRage()
    syncStance()
    syncWeapon()
  end

  local frame = CreateFrame("Frame")
  frame:RegisterEvent("PLAYER_REGEN_DISABLED")
  frame:RegisterEvent("PLAYER_REGEN_ENABLED")
  frame:RegisterEvent("PLAYER_DEAD")
  frame:RegisterEvent("PLAYER_TARGET_CHANGED")
  frame:RegisterEvent("PLAYER_TOTEM_UPDATE")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:RegisterEvent("CHARACTER_POINTS_CHANGED")
  frame:RegisterEvent("PLAYER_TALENT_UPDATE")
  frame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
  frame:RegisterEvent("TRAIT_CONFIG_UPDATED")
  frame:RegisterEvent("TRAIT_TREE_CURRENCY_INFO_UPDATED")
  frame:RegisterEvent("SPELLS_CHANGED")
  frame:RegisterUnitEvent("UNIT_AURA", "player")
  frame:RegisterUnitEvent("UNIT_COMBAT", "target")

  frame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_REGEN_DISABLED" then
      onCombat(true)
    elseif event == "PLAYER_REGEN_ENABLED" then
      onCombat(false)
      refreshAspectHawk()
      refreshTrueshot()
      refreshRapidFire(GetTime())
      learnTooltipCooldowns()
      if ns.HUD then ns.HUD.Refresh() end
    elseif event == "PLAYER_DEAD" then
      Hawks.clear(tracker)
      state.debuffs = {}
      clearStingAnswers()
      state.aspectHawkActive = false
      state.aspectBeastActive = false
      state.trueshotActive = false
      state.rapidFireUntil = 0
      state.rapidFireHold = true
      syncHawks(GetTime())
      if ns.HUD then ns.HUD.Refresh() end
    elseif event == "PLAYER_TARGET_CHANGED" then
      updateTarget()
      if ns.HUD then ns.HUD.Refresh() end
    elseif event == "PLAYER_TOTEM_UPDATE" then
      onTotemChanged(...)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
      local _, _, spellID = ...
      onCastSucceeded(spellID)
    elseif event == "UNIT_SPELLCAST_START" then
      local _, _, spellID = ...
      onCastStart(spellID)
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
      if state.castingKey == SPELLS.AIMED or state.castingKey == SPELLS.SNIPER then
        state.castingKey = nil
        state.castingUntil = GetTime()
        if ns.HUD then ns.HUD.Refresh() end
      end
    elseif event == "CHARACTER_POINTS_CHANGED" or event == "PLAYER_TALENT_UPDATE"
        or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "TRAIT_CONFIG_UPDATED"
        or event == "TRAIT_TREE_CURRENCY_INFO_UPDATED" or event == "SPELLS_CHANGED" then
      tooltipCooldownDone = false
      refreshBuild()
      refreshTrueshot()
      if ns.HUD then ns.HUD.Refresh() end
    elseif event == "UNIT_COMBAT" then
      local unit, action, _, _, school = ...
      onUnitCombat(unit, action, school)
    elseif event == "UNIT_AURA" then
      if not state.inCombat then
        refreshAspectHawk()
        refreshTrueshot()
        refreshRapidFire(GetTime())
        if ns.HUD then ns.HUD.Refresh() end
      end
    elseif event == "PLAYER_ENTERING_WORLD" then
      updateTarget()
      mergeTimings()
      refreshBuild()
      refreshAspectHawk()
      refreshTrueshot()
      refreshRapidFire(GetTime())
      learnTooltipCooldowns()
      if ns.HUD then ns.HUD.Refresh() end
    end
  end)

  State._frame = frame
  learnTooltipCooldowns()
end

function State.ResetSession()
  state.lastCast = {}
  state.lastShared = nil
  state.gcdUntil = 0
  state.castingKey = nil
  state.castingUntil = 0
  state.rapidFireUntil = 0
  state.rapidFireHold = false
  state.debuffs = {}
  clearStingAnswers()
  if tracker then Hawks.clear(tracker) end
  syncHawks(GetTime and GetTime() or 0)
end
