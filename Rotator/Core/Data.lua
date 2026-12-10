local ADDON_NAME, ns = ...

ns.Data = ns.Data or {}
local Data = ns.Data

-- Spell keys used throughout the addon.
Data.SPELLS = {
  MARK = "mark",
  STING = "sting",
  HAWK = "hawk",
  ARCANE = "arcane",
  AIMED = "aimed",
  BESTIAL_WRATH = "bestial_wrath",
  RAPID_FIRE = "rapid_fire",
  ASPECT_HAWK = "aspect_hawk",
  TRUESHOT = "trueshot",
  AUTO_SHOT = "auto_shot",
}

-- Max-rank IDs from the Forever hunter guide (icons / fallback matching).
Data.SPELL_IDS = {
  mark = 14325,
  sting = 25295,
  hawk = 1293241,
  arcane = 14287,
  aimed = 20904,
  bestial_wrath = 19574,
  rapid_fire = 3045,
  aspect_hawk = 25296,
  trueshot = 20906,
  auto_shot = 75,
}

-- All known Summon Hawk ranks in Forever.
Data.HAWK_IDS = {
  [1293241] = true,
  [1293525] = true,
  [1293526] = true,
  [1293527] = true,
}

-- Aspect of the Hawk ranks 1–7 (ForeverDB).
Data.ASPECT_HAWK_IDS = {
  [13165] = true,
  [14318] = true,
  [14319] = true,
  [14320] = true,
  [14321] = true,
  [14322] = true,
  [25296] = true,
}

-- Hunter's Mark / Serpent Sting ranks (Classic-compatible IDs used on Forever).
Data.MARK_IDS = {
  [1130] = true,
  [14323] = true,
  [14324] = true,
  [14325] = true,
}
Data.STING_IDS = {
  [1978] = true,
  [13549] = true,
  [13550] = true,
  [13551] = true,
  [13552] = true,
  [13553] = true,
  [13554] = true,
  [13555] = true,
  [25295] = true,
}

-- Other aspects replace Hawk; matched by name prefix "Aspect of the".
Data.ASPECT_NAME_PREFIX = "aspect of the"

-- Trueshot Aura ranks (Forever + classic IDs).
Data.TRUESHOT_IDS = {
  [1299346] = true, -- r1
  [1299348] = true, -- r2
  [19506] = true,   -- r3
  [20905] = true,   -- r4
  [20906] = true,   -- r5
}

Data.SPELL_NAMES = {
  mark = "Hunter's Mark",
  sting = "Serpent Sting",
  hawk = "Summon Hawk",
  arcane = "Arcane Shot",
  aimed = "Aimed Shot",
  bestial_wrath = "Bestial Wrath",
  rapid_fire = "Rapid Fire",
  aspect_hawk = "Aspect of the Hawk",
  trueshot = "Trueshot Aura",
  auto_shot = "Auto Shot",
}

-- Default timings until learned out of combat. Only Aimed cast is from the guide.
Data.DEFAULTS = {
  gcd = 1.5,
  aimed_cast = 2.0,    -- plus any GCD or Aimed cooldown still running; a later Sting or hawk press wins
  hawk_lifetime = 18.0,
  shared_cd = 6.0,      -- Summon Hawk / Arcane Shot
  aimed_cd = 6.0,
  sting_duration = 15.0,
  -- Suggest Serpent Sting this many seconds before the cast-timer expires (CDM is boolean-only).
  sting_refresh = 2.0,
  -- How long after a Serpent Sting cast a target UNIT_COMBAT result still belongs to it.
  sting_answer = 1.5,
  mark_duration = 120.0,
  bestial_wrath_cd = 120.0,
  rapid_fire_cd = 300.0,
  hawk_margin = 1.0,    -- press Summon Hawk once a hawk has this long or less
  hawk_refresh = 6.0,   -- show that hawk early, amber, until the press moment
  hawk_link_window = 5.0,
  hawk_retire_window = 6.0,
  hawk_arrival_timeout = 5.0,
}

Data.PRIORITY = {
  Data.SPELLS.MARK,
  Data.SPELLS.STING,
  Data.SPELLS.HAWK,   -- shared slot resolves to hawk or arcane
  Data.SPELLS.AIMED,
}

Data.COOLDOWN_ROW = {
  Data.SPELLS.BESTIAL_WRATH,
  Data.SPELLS.RAPID_FIRE,
}

-- Forever vanilla hunter rule: these shots have an 8 yd minimum (dead zone) as well as a max.
-- Mark, Summon Hawk, and Aspects do not — they work in melee / dead zone (within max range).
Data.HAS_DEADZONE = {
  [Data.SPELLS.STING] = true,
  [Data.SPELLS.ARCANE] = true,
  [Data.SPELLS.AIMED] = true,
  [Data.SPELLS.AUTO_SHOT] = true,
}

function Data.KeyFromSpellID(spellID)
  if not spellID then return nil end
  if Data.HAWK_IDS[spellID] then return Data.SPELLS.HAWK end
  if Data.ASPECT_HAWK_IDS[spellID] then return Data.SPELLS.ASPECT_HAWK end
  if Data.TRUESHOT_IDS and Data.TRUESHOT_IDS[spellID] then return Data.SPELLS.TRUESHOT end
  if Data.MARK_IDS[spellID] then return Data.SPELLS.MARK end
  if Data.STING_IDS[spellID] then return Data.SPELLS.STING end
  for key, id in pairs(Data.SPELL_IDS) do
    if id == spellID then return key end
  end
  return nil
end

function Data.NameMatches(spellName, key)
  if type(spellName) ~= "string" or spellName == "" then return false end
  local want = Data.SPELL_NAMES[key]
  if not want then return false end
  return spellName:lower() == want:lower()
end

function Data.IsAspectName(spellName)
  if type(spellName) ~= "string" then return false end
  return spellName:lower():sub(1, #Data.ASPECT_NAME_PREFIX) == Data.ASPECT_NAME_PREFIX
end

function Data.IsAspectHawkName(spellName)
  return Data.NameMatches(spellName, Data.SPELLS.ASPECT_HAWK)
end
