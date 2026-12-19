local ADDON_NAME, ns = ...

ns.Range = ns.Range or {}
local Range = ns.Range
local Data = ns.Data

local SPELLS = Data.SPELLS
local AUTO_SHOT = Data.SPELL_IDS.auto_shot or 75
-- CheckInteractDistance index 4 ≈ 28 yd "follow" — splits too-close from too-far when Auto Shot is false.
local INTERACT_FOLLOW = 4

local cache = {
  band = nil, -- "ranged" | "dead" | "melee" | "far" | nil
  inRange = {},
  shoot = nil,
  near28 = nil,
  melee = nil, -- Raptor Strike / Wing Clip in range (5 yd)
}

-- Melee spells checked by name first: the client resolves the name to the
-- highest rank you know. Ids are the fallback for a client that refuses names.
local HUNTER_MELEE_PROBES = { "raptor", "wing_clip", "mongoose" }
local WARRIOR_MELEE_PROBES = { "bloodthirst", "heroic_strike", "execute", "sunder" }

local function meleeProbes()
  local class = select(2, UnitClass and UnitClass("player") or nil)
  if class == "WARRIOR" then return WARRIOR_MELEE_PROBES end
  return HUNTER_MELEE_PROBES
end

local function isSecret(v)
  if issecretvalue then
    local ok, secret = pcall(issecretvalue, v)
    if ok and secret then return true end
  end
  return false
end

-- Plain boolean from a possibly-refused / secret call. nil = unknown.
local function ask(fn, ...)
  if not fn then return nil end
  local ok, v = pcall(fn, ...)
  if not ok or v == nil or isSecret(v) then return nil end
  if v == 1 then return true end
  if v == 0 then return false end
  return not not v
end

local function spellInRange(spellID)
  if not spellID then return nil end
  if C_Spell and C_Spell.IsSpellInRange then
    return ask(C_Spell.IsSpellInRange, spellID, "target")
  end
  if IsSpellInRange then
    return ask(IsSpellInRange, spellID, "target")
  end
  return nil
end

local function idFor(key)
  return Data.SPELL_IDS and Data.SPELL_IDS[key]
end

local function spellNameInRange(name)
  if type(name) ~= "string" then return nil end
  if C_Spell and C_Spell.IsSpellInRange then
    local v = ask(C_Spell.IsSpellInRange, name, "target")
    if v ~= nil then return v end
  end
  if IsSpellInRange then
    return ask(IsSpellInRange, name, "target")
  end
  return nil
end

--- true inside melee range, false outside, nil when no melee spell answered.
local function meleeInRange()
  for _, key in ipairs(meleeProbes()) do
    local v = spellNameInRange(Data.SPELL_NAMES[key])
    if v ~= nil then return v, key end
    local set = Data.RANK_IDS and Data.RANK_IDS[key]
    if set then
      for id in pairs(set) do
        v = spellInRange(id)
        if v ~= nil then return v, key end
      end
    end
    local id = Data.SPELL_IDS and Data.SPELL_IDS[key]
    if id then
      v = spellInRange(id)
      if v ~= nil then return v, key end
    end
  end
  return nil, nil
end

local function setMelee(v)
  for key in pairs(Data.MELEE_RANGE or {}) do
    cache.inRange[key] = v
  end
end

--- Refresh range cache for the current target. Safe in combat on Forever.
function Range.Refresh()
  cache.band = nil
  cache.shoot = nil
  cache.near28 = nil
  cache.melee = nil
  cache.inRange = {}

  if not UnitExists or not UnitExists("target") then
    return cache
  end
  if UnitIsDeadOrGhost and ask(UnitIsDeadOrGhost, "target") then
    return cache
  end
  if UnitIsDead and ask(UnitIsDead, "target") then
    return cache
  end
  if UnitCanAttack and ask(UnitCanAttack, "player", "target") == false then
    return cache
  end

  local class = select(2, UnitClass and UnitClass("player") or nil)
  if class == "WARRIOR" then
    -- Self-buffs and stance swaps have no target range.
    for key in pairs(Data.NO_RANGE or {}) do
      cache.inRange[key] = true
    end
    local melee = meleeInRange()
    cache.melee = melee
    setMelee(melee)
    if melee == true then
      cache.band = "melee"
    elseif melee == false then
      cache.band = "far"
    end
    return cache
  end

  -- Auto Shot is the authority for the 8–35 yd shoot window (plain bool on Forever).
  local shoot = spellInRange(AUTO_SHOT)
  cache.shoot = shoot
  cache.inRange[SPELLS.AUTO_SHOT] = shoot

  -- Mark / Hawk: no minimum range — use their own checks (still work in melee).
  cache.inRange[SPELLS.MARK] = spellInRange(idFor(SPELLS.MARK))
  cache.inRange[SPELLS.HAWK] = spellInRange(idFor(SPELLS.HAWK))

  if shoot == true then
    cache.band = "ranged"
    -- Anything that shares Auto Shot's window is in range.
    -- Sniper Shot's minimum is the same 8 yd; its max is 45, so this window includes it.
    cache.inRange[SPELLS.STING] = true
    cache.inRange[SPELLS.ARCANE] = true
    cache.inRange[SPELLS.AIMED] = true
    cache.inRange[SPELLS.SNIPER] = true
  elseif shoot == false then
    local near = ask(CheckInteractDistance, "target", INTERACT_FOLLOW)
    cache.near28 = near
    if near == true then
      -- Inside ~28 yd but Auto Shot false → melee or dead zone. Cannot sting/arcane/aimed.
      cache.band = "dead"
    elseif near == false then
      cache.band = "far"
    else
      -- Interact unknown: still cannot shoot.
      cache.band = "dead"
    end
    -- Critical: do NOT trust per-spell IsSpellInRange for deadzone shots here.
    -- Some ranks answer true in melee; Auto Shot false means they cannot land.
    cache.inRange[SPELLS.STING] = false
    cache.inRange[SPELLS.ARCANE] = false
    cache.inRange[SPELLS.AIMED] = false
    -- Sniper Shot still reaches 45 yd, past Auto Shot. Dead zone does not.
    if cache.band == "far" then
      cache.inRange[SPELLS.SNIPER] = spellInRange(idFor(SPELLS.SNIPER))
    else
      cache.inRange[SPELLS.SNIPER] = false
    end
    -- Mark/Hawk with nil check: assume usable when too close, not when too far.
    if cache.band == "far" then
      if cache.inRange[SPELLS.MARK] == nil then cache.inRange[SPELLS.MARK] = false end
      if cache.inRange[SPELLS.HAWK] == nil then cache.inRange[SPELLS.HAWK] = false end
    else
      if cache.inRange[SPELLS.MARK] == nil then cache.inRange[SPELLS.MARK] = true end
      if cache.inRange[SPELLS.HAWK] == nil then cache.inRange[SPELLS.HAWK] = true end
    end
  else
    -- Auto Shot unknown: fall back to per-spell checks only.
    for _, key in ipairs({ SPELLS.STING, SPELLS.ARCANE, SPELLS.AIMED, SPELLS.SNIPER }) do
      cache.inRange[key] = spellInRange(idFor(key))
    end
  end

  -- Melee window (0-5 yd). It sits inside the dead zone, so a true answer
  -- replaces "dead". Forever's melee spell checks can also answer true when
  -- you are too far — only trust them inside the Auto Shot gap, or alongside
  -- Auto Shot on a big hitbox (keep the ranged band in that case).
  local melee = meleeInRange()
  if melee == true and cache.shoot ~= true and cache.band == "far" then
    melee = false
  end
  cache.melee = melee
  setMelee(melee)
  if melee == true then
    if cache.shoot == true then
      -- Big hitbox: Auto Shot still works. Keep shoot-window spells so they
      -- are not washed red; Survival Melee still sees range.melee.
      if cache.inRange[SPELLS.MARK] == nil then cache.inRange[SPELLS.MARK] = true end
      if cache.inRange[SPELLS.HAWK] == nil then cache.inRange[SPELLS.HAWK] = true end
    else
      cache.band = "melee"
      cache.inRange[SPELLS.STING] = false
      cache.inRange[SPELLS.ARCANE] = false
      cache.inRange[SPELLS.AIMED] = false
      cache.inRange[SPELLS.MULTI] = false
      -- Sniper also has the 8 yd minimum.
      cache.inRange[SPELLS.SNIPER] = false
      if cache.inRange[SPELLS.MARK] == nil then cache.inRange[SPELLS.MARK] = true end
      if cache.inRange[SPELLS.HAWK] == nil then cache.inRange[SPELLS.HAWK] = true end
    end
  elseif melee == nil and cache.band ~= nil and cache.band ~= "dead" then
    -- Auto Shot range or too far: certainly not in melee.
    setMelee(false)
  end
  -- Multi-Shot shares the Auto Shot window.
  if cache.inRange[SPELLS.MULTI] == nil and cache.band then
    cache.inRange[SPELLS.MULTI] = cache.band == "ranged"
  end

  return cache
end

function Range.Get()
  return cache
end

function Range.GetBand()
  return cache.band
end

--- true / false / nil (unknown) for a spell key.
function Range.IsInRange(key)
  if key == SPELLS.ASPECT_HAWK or key == SPELLS.TRUESHOT
      or key == SPELLS.BESTIAL_WRATH or key == SPELLS.RAPID_FIRE
      or (Data.NO_RANGE and Data.NO_RANGE[key]) then
    return true
  end
  local v = cache.inRange[key]
  if v ~= nil then return v end
  if Data.MELEE_RANGE and Data.MELEE_RANGE[key] then
    if cache.band == "melee" then return true end
    if cache.band == "ranged" or cache.band == "far" then return false end
    return nil
  end
  -- Fall back to band for deadzone spells when per-spell failed.
  if Data.HAS_DEADZONE and Data.HAS_DEADZONE[key] then
    -- Auto Shot true means the 8–35 yd window, even if melee also reported true.
    if cache.shoot == true or cache.band == "ranged" then return true end
    if cache.band == "dead" or cache.band == "far" or cache.band == "melee" then return false end
  end
  -- Sniper: same 8 yd minimum as Auto Shot; may still reach when too far for Auto Shot.
  if key == SPELLS.SNIPER then
    if cache.shoot == true or cache.band == "ranged" then return true end
    if cache.band == "dead" or cache.band == "melee" then return false end
  end
  -- No-deadzone target spells: in range unless too far (and per-spell unknown).
  if cache.band == "far" then return false end
  if cache.band == "ranged" or cache.band == "dead" or cache.band == "melee" then return true end
  return nil
end

function Range.Snapshot()
  -- Resolve through IsInRange so Priority never sees nil as "assume yes" for shots.
  local function resolved(key)
    local v = Range.IsInRange(key)
    if v == nil then return nil end
    return v and true or false
  end
  local inRange = {
      [SPELLS.MARK] = resolved(SPELLS.MARK),
      [SPELLS.STING] = resolved(SPELLS.STING),
      [SPELLS.HAWK] = resolved(SPELLS.HAWK),
      [SPELLS.ARCANE] = resolved(SPELLS.ARCANE),
      [SPELLS.AIMED] = resolved(SPELLS.AIMED),
      [SPELLS.MULTI] = resolved(SPELLS.MULTI),
      [SPELLS.SNIPER] = resolved(SPELLS.SNIPER),
      [SPELLS.AUTO_SHOT] = resolved(SPELLS.AUTO_SHOT),
  }
  for key in pairs(Data.MELEE_RANGE or {}) do
    inRange[key] = resolved(key)
  end
  return {
    band = cache.band,
    shoot = cache.shoot,
    near28 = cache.near28,
    melee = cache.melee,
    inRange = inRange,
  }
end

function Range.Debug()
  Range.Refresh()
  local lines = {}
  lines[#lines + 1] = "band=" .. tostring(cache.band)
  local _, probe = meleeInRange()
  lines[#lines + 1] = "autoShot=" .. tostring(cache.shoot) .. " near28=" .. tostring(cache.near28)
    .. " melee=" .. tostring(cache.melee) .. " (via " .. tostring(probe) .. ")"
  for _, key in ipairs({
    SPELLS.MARK, SPELLS.STING, SPELLS.HAWK, SPELLS.ARCANE, SPELLS.AIMED, SPELLS.MULTI, SPELLS.SNIPER,
    SPELLS.AUTO_SHOT, SPELLS.RAPTOR, SPELLS.MONGOOSE, SPELLS.WING_CLIP, SPELLS.STRIDER_KICK,
  }) do
    lines[#lines + 1] = key .. "=" .. tostring(cache.inRange[key])
      .. (Data.HAS_DEADZONE[key] and " (deadzone)" or "")
  end
  return lines
end
