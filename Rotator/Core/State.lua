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
  hasHawk = true,
  hasArcane = true,
  hasAimed = true,
  hasBestialWrath = true,
  hasRapidFire = true,
  hasAspectHawk = true,
  aspectHawkActive = false, -- set from casts / out-of-combat aura scan
  trueshotActive = false,   -- Trueshot Aura from casts / aura scan
  hasTrueshot = true,       -- cleared if no rank is known
  cdm = {}, -- mark/sting booleans from Cooldown Manager Tracked Bars (nil = unknown)
  range = { band = nil, inRange = {} }, -- Forever Auto Shot / per-spell range
  oom = {}, -- per-spell insufficient mana from IsSpellUsable (mana itself is secret)
  stingImmune = {}, -- target GUID -> true after UNIT_COMBAT IMMUNE on our sting, until combat ends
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

local function refreshAspectHawk()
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

local function playerKnowsTrueshot()
  if not Data.TRUESHOT_IDS then return false end
  for id in pairs(Data.TRUESHOT_IDS) do
    if IsPlayerSpell then
      local ok, known = pcall(IsPlayerSpell, id)
      if ok and known and not isSecret(known) then return true end
    end
    if C_SpellBook and C_SpellBook.IsSpellKnown then
      local ok, known = pcall(C_SpellBook.IsSpellKnown, id)
      if ok and known and not isSecret(known) then return true end
    end
    if IsSpellKnown then
      local ok, known = pcall(IsSpellKnown, id)
      if ok and known and not isSecret(known) then return true end
    end
  end
  -- APIs missing / secret: keep previous hasTrueshot (default true).
  return nil
end

local function refreshTrueshot()
  local known = playerKnowsTrueshot()
  if known ~= nil then state.hasTrueshot = known end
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
  elseif key == SPELLS.AIMED then
    RotatorDB.learned.aimed_cd = duration
  elseif key == SPELLS.BESTIAL_WRATH then
    RotatorDB.learned.bestial_wrath_cd = duration
  elseif key == SPELLS.RAPID_FIRE then
    RotatorDB.learned.rapid_fire_cd = duration
  end
  mergeTimings()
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

local function syncCDM()
  if not CDM or not CDM.IsTrackedAuraActive then
    state.cdm = {}
    return
  end
  state.cdm = {
    [SPELLS.MARK] = CDM.IsTrackedAuraActive(SPELLS.MARK),
    [SPELLS.STING] = CDM.IsTrackedAuraActive(SPELLS.STING),
  }
end

local function syncRange()
  if not Range or not Range.Refresh then
    state.range = { band = nil, inRange = {} }
    return
  end
  Range.Refresh()
  state.range = Range.Snapshot()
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
    if key ~= SPELLS.AUTO_SHOT then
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

local function updateTarget()
  local exists = UnitExists and UnitExists("target")
  local dead = exists and targetIsDead()
  local enemy = exists and not dead and UnitCanAttack and UnitCanAttack("player", "target")
  state.hasHostileTarget = not not enemy
  local guid = safeGUID("target")
  if not exists or dead or not enemy then
    -- Drop corpse / friendly GUID so Mark/Sting are not suggested on them.
    state.targetGUID = nil
    return
  end
  if guid then
    state.targetGUID = guid
  elseif not guid then
    -- GUID secret/unreadable: keep previous only while still on a live hostile.
    state.targetGUID = state.targetGUID or "current"
  end
end

local function onCastSucceeded(spellID)
  local now = GetTime()
  local key = resolveSpellKey(spellID)
  if not key then return end

  -- Auto Shot is not on the GCD and Forever has no Auto Shot clipping; ignore it entirely.
  if key == SPELLS.AUTO_SHOT then return end

  -- Aspects: only one active; track Hawk from casts (works even when aura ID rank differs).
  if key == SPELLS.ASPECT_HAWK then
    state.aspectHawkActive = true
    state.lastCast[key] = now
    if ns.HUD then ns.HUD.Refresh() end
    if ns.Probe then ns.Probe.onCast(spellID, key) end
    return
  end
  if key == "aspect_other" then
    state.aspectHawkActive = false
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
  state.lastCast[key] = now

  if key == SPELLS.HAWK or key == SPELLS.ARCANE then
    state.lastShared = now
    state.gcdUntil = now + t.gcd
    state.castingKey = nil
    state.castingUntil = now
  elseif key == SPELLS.AIMED then
    -- Cast may already be tracked via START; ensure CD stamp.
    state.gcdUntil = math.max(state.gcdUntil or 0, now + t.gcd)
  else
    state.gcdUntil = now + t.gcd
    state.castingKey = nil
    state.castingUntil = now
  end

  if key == SPELLS.MARK or key == SPELLS.STING then
    updateTarget()
    local guid = state.targetGUID or "current"
    local alreadyImmune = key == SPELLS.STING and Priority.stingIsImmune(state)
    if not alreadyImmune then
      state.debuffs[guid] = state.debuffs[guid] or {}
      local dur = (key == SPELLS.MARK) and t.mark_duration or t.sting_duration
      state.debuffs[guid][key] = now + dur
    end
    if key == SPELLS.STING and not alreadyImmune then
      local answer = Priority.noteStingCast(state, guid, now)
      if answer and ns.Probe then ns.Probe.note("sting " .. answer) end
    end
  end

  if key == SPELLS.HAWK then
    learnHawkLifetime(spellID)
    local dur = (tracker and tracker.lifetime) or t.hawk_lifetime
    Hawks.onCast(tracker, now, dur)
    if ns.Probe then ns.Probe.noteHawk("cast", Hawks.snapshot(tracker, now)) end
  end

  if key == SPELLS.BESTIAL_WRATH or key == SPELLS.RAPID_FIRE
      or key == SPELLS.AIMED or key == SPELLS.HAWK or key == SPELLS.ARCANE then
    learnCooldown(key, spellID)
  end

  syncHawks(now)
  if ns.HUD then ns.HUD.Refresh() end
  if ns.Probe then ns.Probe.onCast(spellID, key) end
end

local function onCastStart(spellID)
  local now = GetTime()
  local key = resolveSpellKey(spellID)
  if key ~= SPELLS.AIMED then return end
  local t = mergeTimings()
  state.castingKey = SPELLS.AIMED
  state.castingUntil = now + t.aimed_cast
  state.gcdUntil = now + t.gcd
  state.lastCast[SPELLS.AIMED] = now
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

function State.Get()
  local now = GetTime and GetTime() or 0
  updateTarget() -- death does not always fire PLAYER_TARGET_CHANGED
  pruneDebuffs(now)
  syncHawks(now)
  refreshAspectHawk()
  refreshTrueshot()
  syncCDM()
  syncRange()
  syncOom()
  return state
end

function State.Evaluate(now)
  now = now or (GetTime and GetTime() or 0)
  updateTarget()
  pruneDebuffs(now)
  syncHawks(now)
  refreshTrueshot()
  syncCDM()
  syncRange()
  syncOom()
  return Priority.evaluate(state, now), Priority.queue(state, now, 2), Priority.cooldownRow(state, now)
end

function State.Init()
  mergeTimings()
  tracker = Hawks.new({
    lifetime = state.timings.hawk_lifetime,
    linkWindow = state.timings.hawk_link_window,
    retireWindow = state.timings.hawk_retire_window,
    arrivalTimeout = state.timings.hawk_arrival_timeout,
  })
  ns.hawkTracker = tracker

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
  frame:RegisterUnitEvent("UNIT_AURA", "player")
  frame:RegisterUnitEvent("UNIT_COMBAT", "target")

  frame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_REGEN_DISABLED" then
      onCombat(true)
    elseif event == "PLAYER_REGEN_ENABLED" then
      onCombat(false)
      refreshAspectHawk()
      refreshTrueshot()
      if ns.HUD then ns.HUD.Refresh() end
    elseif event == "PLAYER_DEAD" then
      Hawks.clear(tracker)
      state.debuffs = {}
      clearStingAnswers()
      state.aspectHawkActive = false
      state.trueshotActive = false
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
      if state.castingKey == SPELLS.AIMED then
        state.castingKey = nil
        state.castingUntil = GetTime()
        if ns.HUD then ns.HUD.Refresh() end
      end
    elseif event == "UNIT_COMBAT" then
      local unit, action, _, _, school = ...
      onUnitCombat(unit, action, school)
    elseif event == "UNIT_AURA" then
      if not state.inCombat then
        refreshAspectHawk()
        refreshTrueshot()
        if ns.HUD then ns.HUD.Refresh() end
      end
    elseif event == "PLAYER_ENTERING_WORLD" then
      updateTarget()
      mergeTimings()
      refreshAspectHawk()
      refreshTrueshot()
      if ns.HUD then ns.HUD.Refresh() end
    end
  end)

  State._frame = frame
end

function State.ResetSession()
  state.lastCast = {}
  state.lastShared = nil
  state.gcdUntil = 0
  state.castingKey = nil
  state.castingUntil = 0
  state.debuffs = {}
  clearStingAnswers()
  if tracker then Hawks.clear(tracker) end
  syncHawks(GetTime and GetTime() or 0)
end
