local ADDON_NAME, ns = ...

-- Read Blizzard Cooldown Manager Tracked Buff/Bar viewers for aura up/down.
-- The viewers run untainted and expose a plain `item.isActive` boolean in combat.
-- Cast tracking remains the fallback when CDM is off, hidden, or the spell isn't tracked.

ns.CDM = ns.CDM or {}
local CDM = ns.CDM
local Data = ns.Data

local BUFF_VIEWERS = { "BuffBarCooldownViewer", "BuffIconCooldownViewer" }

-- Cache: spellKey -> { [cooldownID] = category } or empty table if unresolved.
local cooldownIDCache = {}
local cacheAt = {}
local RESCAN = 5
-- A found entry is rescanned less often. A spell on both Essential Cooldowns and
-- Tracked Bars (Strider Kick) can be found by its cooldown before its bar exists.
local RESCAN_FOUND = 30

local function isSecret(v)
  if issecretvalue then
    local ok, secret = pcall(issecretvalue, v)
    if ok and secret then return true end
  end
  return false
end

local function wantSpellIDs(key)
  if key == Data.SPELLS.MARK then
    return Data.MARK_IDS or { [Data.SPELL_IDS.mark] = true }
  end
  if key == Data.SPELLS.STING then
    return Data.STING_IDS or { [Data.SPELL_IDS.sting] = true }
  end
  if key == Data.SPELLS.TRUESHOT then
    return Data.TRUESHOT_IDS
  end
  if key == Data.SPELLS.ASPECT_HAWK then
    return Data.ASPECT_HAWK_IDS
  end
  if key == Data.SPELLS.RAPID_FIRE then
    return { [Data.SPELL_IDS.rapid_fire] = true }
  end
  if key == Data.SPELLS.OVERPOWER_WINDOW then
    return { [Data.SPELL_IDS.overpower_window] = true }
  end
  if key == Data.SPELLS.WINDFURY_TOTEM then
    return Data.WINDFURY_TOTEM_IDS
  end
  if key == Data.SPELLS.EXPOSE_ARMOR then
    return Data.EXPOSE_ARMOR_IDS
  end
  if key == Data.SPELLS.BATTLE_SHOUT then
    return Data.BATTLE_SHOUT_IDS
  end
  if key == Data.SPELLS.REND then
    return Data.REND_IDS
  end
  -- Survival melee: Aspect of the Beast ranks, and the single-id buffs
  -- (Expose Prey, Defensive State, Strider Kick's speed).
  if Data.RANK_IDS and Data.RANK_IDS[key] then
    return Data.RANK_IDS[key]
  end
  local id = Data.SPELL_IDS and Data.SPELL_IDS[key]
  if id then return { [id] = true } end
  return nil
end

local function infoMatches(info, idSet, nameKey)
  if type(info) ~= "table" or isSecret(info) then return false end
  local function hit(id)
    if isSecret(id) or type(id) ~= "number" then return false end
    return idSet[id] and true or false
  end
  if hit(info.spellID) or hit(info.overrideSpellID) or hit(info.overrideTooltipSpellID) then
    return true
  end
  local linked = info.linkedSpellIDs
  if type(linked) == "table" then
    for i = 1, #linked do
      if hit(linked[i]) then return true end
    end
  end
  -- Name fallback when ranks differ.
  if nameKey and C_Spell and C_Spell.GetSpellName and info.spellID and not isSecret(info.spellID) then
    local ok, name = pcall(C_Spell.GetSpellName, info.spellID)
    if ok and type(name) == "string" and Data.NameMatches(name, nameKey) then
      return true
    end
  end
  return false
end

local function isAuraCategory(cat)
  local C = Enum and Enum.CooldownViewerCategory
  if type(C) ~= "table" or type(cat) ~= "number" then
    -- TrackedBuff=2, TrackedBar=3 on classic CDM enum; still accept unknowns.
    return cat == 2 or cat == 3
  end
  local aura = {
    [C.TrackedBuff or -1] = true,
    [C.TrackedBar or -1] = true,
    [C.SpecAgnosticTracked or -1] = true,
    [C.EquipSlotTracked or -1] = true,
  }
  return aura[cat] == true
end

local function resolveCooldownIDs(key)
  local now = GetTime and GetTime() or 0
  if cooldownIDCache[key] and (now - (cacheAt[key] or 0)) < RESCAN then
    return cooldownIDCache[key]
  end
  -- Empty caches re-resolve every RESCAN; found ones every RESCAN_FOUND, so a
  -- bar added mid-session (or after the cooldown entry) is still picked up.
  if cooldownIDCache[key] and next(cooldownIDCache[key]) and (now - (cacheAt[key] or 0)) < RESCAN_FOUND then
    return cooldownIDCache[key]
  end

  local found = {}
  local CV = C_CooldownViewer
  local idSet = wantSpellIDs(key)
  if not (CV and CV.GetCooldownViewerCategorySet and CV.GetCooldownViewerCooldownInfo and idSet) then
    cooldownIDCache[key] = found
    cacheAt[key] = now
    return found
  end

  local maxCat = 8
  local catEnum = Enum and Enum.CooldownViewerCategory
  if type(catEnum) == "table" then
    for _, v in pairs(catEnum) do
      if type(v) == "number" and v > maxCat then maxCat = v end
    end
  end

  for cat = 0, maxCat do
    local okC, ids = pcall(CV.GetCooldownViewerCategorySet, cat, true)
    if okC and type(ids) == "table" then
      for j = 1, #ids do
        local cid = ids[j]
        local okN, info = pcall(CV.GetCooldownViewerCooldownInfo, cid)
        if okN and type(cid) == "number" and infoMatches(info, idSet, key) then
          found[cid] = cat
        end
      end
    end
  end

  cooldownIDCache[key] = found
  cacheAt[key] = now
  return found
end

--- Returns true/false when CDM reports the aura, or nil if unknown / unavailable.
function CDM.IsTrackedAuraActive(key)
  local want = resolveCooldownIDs(key)
  if not want or not next(want) then return nil end

  local sawFalse = false
  for _, viewerName in ipairs(BUFF_VIEWERS) do
    local viewer = _G[viewerName]
    local shown = viewer and viewer.IsShown and viewer:IsShown()
    local pool = shown and viewer.itemFramePool
    if pool and pool.EnumerateActive then
      local okE, iter, state, ctrl = pcall(pool.EnumerateActive, pool)
      if okE and iter then
        for item in iter, state, ctrl do
          local cid
          if type(item.GetCooldownID) == "function" then
            local okC, got = pcall(item.GetCooldownID, item)
            if okC then cid = got end
          end
          if (isSecret(cid) or type(cid) ~= "number") and not isSecret(item.cooldownID) then
            cid = item.cooldownID
          end
          if type(cid) == "number" and not isSecret(cid) and want[cid] and isAuraCategory(want[cid]) then
            local active = item.isActive
            if not isSecret(active) then
              if active == true then return true end
              if active == false then sawFalse = true end
            end
          end
        end
      end
    end
  end
  if sawFalse then return false end
  return nil
end

function CDM.RefreshCache()
  wipe(cooldownIDCache)
  wipe(cacheAt)
end

function CDM.Debug()
  local lines = {}
  for _, key in ipairs({
    Data.SPELLS.MARK,
    Data.SPELLS.STING,
    Data.SPELLS.TRUESHOT,
    Data.SPELLS.ASPECT_HAWK,
    Data.SPELLS.RAPID_FIRE,
    Data.SPELLS.SNIPER,
    Data.SPELLS.ASPECT_BEAST,
    Data.SPELLS.EXPOSE_PREY,
    Data.SPELLS.DEFENSIVE_STATE,
    Data.SPELLS.STRIDER_KICK,
  }) do
    local ids = resolveCooldownIDs(key)
    local n = 0
    for _ in pairs(ids) do n = n + 1 end
    local active = CDM.IsTrackedAuraActive(key)
    lines[#lines + 1] = string.format("%s: cooldownIDs=%d active=%s", key, n, tostring(active))
  end
  for _, viewerName in ipairs(BUFF_VIEWERS) do
    local viewer = _G[viewerName]
    local shown = viewer and viewer.IsShown and viewer:IsShown()
    lines[#lines + 1] = string.format("%s shown=%s", viewerName, tostring(shown))
  end
  return lines
end
