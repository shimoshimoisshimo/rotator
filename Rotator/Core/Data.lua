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
  MULTI = "multi",
  SNIPER = "sniper",
  BESTIAL_WRATH = "bestial_wrath",
  RAPID_FIRE = "rapid_fire",
  ELUNES_LIGHT = "elunes_light",
  ASPECT_HAWK = "aspect_hawk",
  TRUESHOT = "trueshot",
  AUTO_SHOT = "auto_shot",
  TRACK_BEASTS = "track_beasts",
  TRACK_DEMONS = "track_demons",
  TRACK_DRAGONKIN = "track_dragonkin",
  TRACK_ELEMENTALS = "track_elementals",
  TRACK_GIANTS = "track_giants",
  TRACK_HUMANOIDS = "track_humanoids",
  TRACK_UNDEAD = "track_undead",
}

-- Max-rank IDs from the Forever hunter guide (icons / fallback matching).
Data.SPELL_IDS = {
  mark = 14325,
  sting = 25295,
  hawk = 1293241,
  arcane = 14287,
  aimed = 20904,
  multi = 25294, -- rank 5; lower ranks live in MULTI_IDS
  sniper = 1310786, -- rank 3; lower ranks live in SNIPER_IDS
  bestial_wrath = 19574,
  rapid_fire = 3045,
  elunes_light = 1259799, -- night elf racial
  aspect_hawk = 25296,
  trueshot = 20906,
  auto_shot = 75,
  track_beasts = 1494,
  track_demons = 19878,
  track_dragonkin = 19879,
  track_elementals = 19880,
  track_giants = 19882,
  track_humanoids = 19883,
  track_undead = 19884,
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
-- Multi-Shot ranks. It shares a cooldown with Aimed Shot: pressing either
-- locks both for the cooldown of the spell that was pressed.
Data.MULTI_IDS = {
  [2643] = true,  -- r1
  [14288] = true, -- r2
  [14289] = true, -- r3
  [14290] = true, -- r4
  [25294] = true, -- r5
}

-- Sniper Shot ranks (Forever Marksmanship 31-point talent).
Data.SNIPER_IDS = {
  [1310687] = true, -- r1
  [1310785] = true, -- r2
  [1310786] = true, -- r3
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
  multi = "Multi-Shot",
  sniper = "Sniper Shot",
  bestial_wrath = "Bestial Wrath",
  rapid_fire = "Rapid Fire",
  elunes_light = "Elune's Light",
  aspect_hawk = "Aspect of the Hawk",
  trueshot = "Trueshot Aura",
  auto_shot = "Auto Shot",
  track_beasts = "Track Beasts",
  track_demons = "Track Demons",
  track_dragonkin = "Track Dragonkin",
  track_elementals = "Track Elementals",
  track_giants = "Track Giants",
  track_humanoids = "Track Humanoids",
  track_undead = "Track Undead",
}

-- UnitCreatureType (English) -> tracking spell that Improved Tracking buffs.
-- Critters, mechanicals, and other types have no damage tracking spell.
Data.CREATURE_TRACKING = {
  beast = Data.SPELLS.TRACK_BEASTS,
  demon = Data.SPELLS.TRACK_DEMONS,
  dragonkin = Data.SPELLS.TRACK_DRAGONKIN,
  elemental = Data.SPELLS.TRACK_ELEMENTALS,
  giant = Data.SPELLS.TRACK_GIANTS,
  humanoid = Data.SPELLS.TRACK_HUMANOIDS,
  undead = Data.SPELLS.TRACK_UNDEAD,
}

-- Forever's UnitCreatureType second return. The order is the creature type id,
-- which is also the slot a secret value can slide into view.
Data.CREATURE_TYPE_SPELL = {
  [1] = Data.SPELLS.TRACK_BEASTS,
  [2] = Data.SPELLS.TRACK_DRAGONKIN,
  [3] = Data.SPELLS.TRACK_DEMONS,
  [4] = Data.SPELLS.TRACK_ELEMENTALS,
  [5] = Data.SPELLS.TRACK_GIANTS,
  [6] = Data.SPELLS.TRACK_UNDEAD,
  [7] = Data.SPELLS.TRACK_HUMANOIDS,
}
Data.TYPE_ID_BY_KEY = {}
Data.SPELL_CREATURE_TYPE = {}
for typeId, key in pairs(Data.CREATURE_TYPE_SPELL) do
  Data.TYPE_ID_BY_KEY[key] = typeId
  Data.SPELL_CREATURE_TYPE[Data.SPELL_IDS[key]] = typeId
end

-- Improved Tracking (Forever spell 24293, all trait ranks). Classic Monster
-- Slaying ranks share the same family and still answer IsPlayerSpell.
Data.IMPROVED_TRACKING_IDS = {
  [24293] = true,
  [24294] = true,
  [24295] = true,
}

-- Default timings until learned out of combat. Only Aimed cast is from the guide.
Data.DEFAULTS = {
  gcd = 1.5,
  aimed_cast = 2.0,    -- full cast with no Rapid Fire; 40% attack speed shortens it while that buff is up
  hawk_lifetime = 18.0,
  shared_cd = 6.0,      -- Summon Hawk / Arcane Shot (BM shared slot)
  arcane_cd = 6.0,      -- Arcane Shot on its own when Marksmanship is the spec
  aimed_cd = 6.0,
  multi_cd = 10.0,      -- Multi-Shot; a press locks Aimed for this long, and vice versa for aimed_cd
  sniper_cast = 4.0,
  sniper_cd = 15.0,
  sting_duration = 15.0,
  -- Suggest Serpent Sting this many seconds before the cast-timer expires (CDM is boolean-only).
  sting_refresh = 2.0,
  -- How long after a Serpent Sting cast a target UNIT_COMBAT result still belongs to it.
  sting_answer = 1.5,
  mark_duration = 120.0,
  bestial_wrath_cd = 120.0,
  rapid_fire_cd = 300.0,
  elunes_light_cd = 180.0,
  rapid_fire_duration = 15.0,
  rapid_fire_haste = 0.40, -- "attack speed by 40%": cast time is divided by 1.40. The GCD is not.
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
  Data.SPELLS.RAPID_FIRE,
  Data.SPELLS.ELUNES_LIGHT,
}

-- Tooltip-learned fields. Arcane Shot is its own key: Improved Arcane Shot
-- does not shorten the shared Summon Hawk cooldown.
Data.COOLDOWN_FIELDS = {
  arcane = "arcane_cd",
  aimed = "aimed_cd",
  multi = "multi_cd",
  sniper = "sniper_cd",
  bestial_wrath = "bestial_wrath_cd",
  rapid_fire = "rapid_fire_cd",
  elunes_light = "elunes_light_cd",
}

-- Forever vanilla hunter rule: these shots have an 8 yd minimum (dead zone) as well as a max.
-- Mark, Summon Hawk, and Aspects do not — they work in melee / dead zone (within max range).
Data.HAS_DEADZONE = {
  [Data.SPELLS.STING] = true,
  [Data.SPELLS.ARCANE] = true,
  [Data.SPELLS.AIMED] = true,
  [Data.SPELLS.AUTO_SHOT] = true,
}

--- Learned tooltip seconds, or the default for a known rotational cooldown.
function Data.CooldownSeconds(spellID, learned)
  learned = type(learned) == "table" and learned or {}
  local key = Data.KeyFromSpellID(spellID)
  local field = key and Data.COOLDOWN_FIELDS[key]
  if field then
    local n = learned[field]
    if type(n) == "number" and n > 1.6 then return n end
    return Data.DEFAULTS[field]
  end
  local extra = learned.spells
  local n = type(extra) == "table" and extra[spellID]
  if type(n) == "number" and n > 1.6 then return n end
  return nil
end

function Data.KeyFromSpellID(spellID)
  if not spellID then return nil end
  if Data.HAWK_IDS[spellID] then return Data.SPELLS.HAWK end
  if Data.ASPECT_HAWK_IDS[spellID] then return Data.SPELLS.ASPECT_HAWK end
  if Data.TRUESHOT_IDS and Data.TRUESHOT_IDS[spellID] then return Data.SPELLS.TRUESHOT end
  if Data.MARK_IDS[spellID] then return Data.SPELLS.MARK end
  if Data.STING_IDS[spellID] then return Data.SPELLS.STING end
  if Data.MULTI_IDS and Data.MULTI_IDS[spellID] then return Data.SPELLS.MULTI end
  if Data.SNIPER_IDS and Data.SNIPER_IDS[spellID] then return Data.SPELLS.SNIPER end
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

--- Seconds from a spell tooltip line such as "4.5 sec cooldown" or "5 min cooldown".
--- Ignores the global cooldown line and plain duration text ("for 18 sec").
function Data.CooldownFromTooltip(text)
  if type(text) ~= "string" or text == "" then return nil end
  local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
  local best
  local function take(seconds)
    if seconds and seconds > 1.6 and (not best or seconds > best) then
      best = seconds
    end
  end
  for n in plain:gmatch("([%d%.]+)%s*sec%.?s? cooldown") do
    take(tonumber(n))
  end
  for n in plain:gmatch("([%d%.]+)%s*min%.?s? cooldown") do
    local minutes = tonumber(n)
    if minutes then take(minutes * 60) end
  end
  return best
end

function Data.IsTrackingKey(key)
  if type(key) ~= "string" then return false end
  for _, spellKey in pairs(Data.CREATURE_TRACKING) do
    if spellKey == key then return true end
  end
  return false
end
