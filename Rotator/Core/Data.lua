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
  -- Survival melee
  RAPTOR = "raptor",
  MONGOOSE = "mongoose",
  WING_CLIP = "wing_clip",
  STRIDER_KICK = "strider_kick",
  IMMOLATION_TRAP = "immolation_trap",
  ASPECT_BEAST = "aspect_beast",
  EXPOSE_PREY = "expose_prey",       -- player buff: Mongoose Bite window from the talent
  DEFENSIVE_STATE = "defensive_state", -- player buff: Mongoose Bite window after you dodge
  -- Not spells: movement prompts in the melee plan.
  WALK_IN = "walk_in",
  BACK_OUT = "back_out",
  TRACK_BEASTS = "track_beasts",
  TRACK_DEMONS = "track_demons",
  TRACK_DRAGONKIN = "track_dragonkin",
  TRACK_ELEMENTALS = "track_elementals",
  TRACK_GIANTS = "track_giants",
  TRACK_HUMANOIDS = "track_humanoids",
  TRACK_UNDEAD = "track_undead",
  -- Fury warrior (wowsims Forever fury.apl / fury_2h.apl)
  BLOODTHIRST = "bloodthirst",
  WHIRLWIND = "whirlwind",
  EXECUTE = "execute",
  HEROIC_STRIKE = "heroic_strike",
  SUNDER = "sunder",
  DEATH_WISH = "death_wish",
  OVERPOWER = "overpower",
  OVERPOWER_WINDOW = "overpower_window", -- Bloodthrill dodge window (1282733)
  SPEARING_STRIKE = "spearing_strike",
  REND = "rend",
  HAMSTRING = "hamstring",
  RECKLESS_SWINGS = "reckless_swings",
  BLOODRAGE = "bloodrage",
  BERSERKER_RAGE = "berserker_rage",
  BATTLE_SHOUT = "battle_shout",
  BATTLE_STANCE = "battle_stance",
  BERSERKER_STANCE = "berserker_stance",
  CHARGE = "charge",
  INTERCEPT = "intercept",
  EXPOSE_ARMOR = "expose_armor",
  WINDFURY_TOTEM = "windfury_totem",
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
  raptor = 14266,          -- rank 8
  mongoose = 14271,        -- rank 4
  wing_clip = 14268,       -- rank 3
  strider_kick = 1317257,  -- Survival talent; its speed buff on you has the same id
  immolation_trap = 14305, -- rank 5
  aspect_beast = 13161,
  expose_prey = 1310726,   -- the proc buff, not the talent (1310532)
  defensive_state = 5302,
  track_beasts = 1494,
  track_demons = 19878,
  track_dragonkin = 19879,
  track_elementals = 19880,
  track_giants = 19882,
  track_humanoids = 19883,
  track_undead = 19884,
  -- Fury warrior max ranks (forever-master spell_data_auto_gen)
  bloodthirst = 23894,       -- r4
  whirlwind = 1680,
  execute = 20662,           -- r5
  heroic_strike = 11567,     -- trainer r8; book r9 is 25286
  sunder = 11597,            -- r5
  death_wish = 12328,
  overpower = 11585,         -- r4
  overpower_window = 1282733,
  spearing_strike = 1310222,
  rend = 11574,              -- r7
  hamstring = 7373,          -- r3
  reckless_swings = 1329555,
  bloodrage = 2687,
  berserker_rage = 18499,
  battle_shout = 11551,      -- trainer r6; book r7 is 25289
  battle_stance = 2457,
  berserker_stance = 2458,
  charge = 11578,            -- r3
  intercept = 20617,         -- r3
  expose_armor = 11198,      -- r5
  windfury_totem = 10612,    -- r3 aura the APL checks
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

-- Survival melee ranks (wowsims forever spell_data_auto_gen.go, checked on Wowhead Forever).
Data.RAPTOR_IDS = {
  [2973] = true, [14260] = true, [14261] = true, [14262] = true,
  [14263] = true, [14264] = true, [14265] = true, [14266] = true,
}
Data.MONGOOSE_IDS = { [1495] = true, [14269] = true, [14270] = true, [14271] = true }
Data.WING_CLIP_IDS = { [2974] = true, [14267] = true, [14268] = true }
Data.IMMOLATION_TRAP_IDS = {
  [13795] = true, [14302] = true, [14303] = true, [14304] = true, [14305] = true,
}
Data.ASPECT_BEAST_IDS = { [13161] = true, [1299445] = true, [1299446] = true, [1299447] = true }

-- Fury warrior ranks (forever-master sim/warrior/spell_data_auto_gen.go).
Data.BLOODTHIRST_IDS = { [23881] = true, [23892] = true, [23893] = true, [23894] = true }
Data.EXECUTE_IDS = { [5308] = true, [20658] = true, [20660] = true, [20661] = true, [20662] = true }
Data.HEROIC_STRIKE_IDS = {
  [78] = true, [284] = true, [285] = true, [1608] = true,
  [11564] = true, [11565] = true, [11566] = true, [11567] = true, [25286] = true,
}
Data.SUNDER_IDS = { [7386] = true, [7405] = true, [8380] = true, [11596] = true, [11597] = true }
Data.OVERPOWER_IDS = { [7384] = true, [7887] = true, [11584] = true, [11585] = true }
Data.REND_IDS = {
  [772] = true, [6546] = true, [6547] = true, [6548] = true,
  [11572] = true, [11573] = true, [11574] = true,
}
Data.HAMSTRING_IDS = { [1715] = true, [7372] = true, [7373] = true }
Data.BATTLE_SHOUT_IDS = {
  [6673] = true, [5242] = true, [6192] = true,
  [11549] = true, [11550] = true, [11551] = true, [25289] = true,
}
Data.CHARGE_IDS = { [100] = true, [6178] = true, [11578] = true }
Data.INTERCEPT_IDS = { [20252] = true, [20616] = true, [20617] = true }
Data.EXPOSE_ARMOR_IDS = {
  [8647] = true, [8649] = true, [8650] = true, [11197] = true, [11198] = true,
}
Data.WINDFURY_TOTEM_IDS = {
  [8512] = true, [8515] = true, [10613] = true, [10609] = true,
  [10614] = true, [10612] = true,
}

-- Every multi-rank spell, by key. Used to resolve casts, keybinds and Cooldown Manager rows.
Data.RANK_IDS = {
  hawk = Data.HAWK_IDS,
  aspect_hawk = Data.ASPECT_HAWK_IDS,
  mark = Data.MARK_IDS,
  multi = Data.MULTI_IDS,
  sniper = Data.SNIPER_IDS,
  raptor = Data.RAPTOR_IDS,
  mongoose = Data.MONGOOSE_IDS,
  wing_clip = Data.WING_CLIP_IDS,
  immolation_trap = Data.IMMOLATION_TRAP_IDS,
  aspect_beast = Data.ASPECT_BEAST_IDS,
  bloodthirst = Data.BLOODTHIRST_IDS,
  execute = Data.EXECUTE_IDS,
  heroic_strike = Data.HEROIC_STRIKE_IDS,
  sunder = Data.SUNDER_IDS,
  overpower = Data.OVERPOWER_IDS,
  rend = Data.REND_IDS,
  hamstring = Data.HAMSTRING_IDS,
  battle_shout = Data.BATTLE_SHOUT_IDS,
  charge = Data.CHARGE_IDS,
  intercept = Data.INTERCEPT_IDS,
  expose_armor = Data.EXPOSE_ARMOR_IDS,
  windfury_totem = Data.WINDFURY_TOTEM_IDS,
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
  raptor = "Raptor Strike",
  mongoose = "Mongoose Bite",
  wing_clip = "Wing Clip",
  strider_kick = "Strider Kick",
  immolation_trap = "Immolation Trap",
  aspect_beast = "Aspect of the Beast",
  expose_prey = "Expose Prey",
  defensive_state = "Defensive State",
  walk_in = "Walk in",
  back_out = "Back out",
  track_beasts = "Track Beasts",
  track_demons = "Track Demons",
  track_dragonkin = "Track Dragonkin",
  track_elementals = "Track Elementals",
  track_giants = "Track Giants",
  track_humanoids = "Track Humanoids",
  track_undead = "Track Undead",
  bloodthirst = "Bloodthirst",
  whirlwind = "Whirlwind",
  execute = "Execute",
  heroic_strike = "Heroic Strike",
  sunder = "Sunder Armor",
  death_wish = "Death Wish",
  overpower = "Overpower",
  overpower_window = "Overpower",
  spearing_strike = "Spearing Strike",
  rend = "Rend",
  hamstring = "Hamstring",
  reckless_swings = "Reckless Swings",
  bloodrage = "Bloodrage",
  berserker_rage = "Berserker Rage",
  battle_shout = "Battle Shout",
  battle_stance = "Battle Stance",
  berserker_stance = "Berserker Stance",
  charge = "Charge",
  intercept = "Intercept",
  expose_armor = "Expose Armor",
  windfury_totem = "Windfury Totem",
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
  sniper_range_duration = 10.0, -- next 3 shots reach +10 yd (to 45) for this long
  sniper_range_charges = 3,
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
  hawk_refresh = 6.0,   -- unused; hawks refresh in the last second, without holding a ready shot
  hawk_link_window = 5.0,
  hawk_retire_window = 6.0,
  hawk_arrival_timeout = 5.0,
  -- Survival melee (cooldowns are replaced by tooltip values once learned)
  melee_range = 5.0,
  raptor_cd = 6.0,
  mongoose_cd = 5.0,
  strider_kick_cd = 10.0, -- not in the sim data; learned from the tooltip
  immolation_trap_cd = 30.0,
  -- Every trap locks the others. Learned from Immolation Trap's cooldown after
  -- another trap; until then Immolation Trap's own cooldown is used.
  trap_shared_cd = 0,
  -- Fury warrior (forever-master spell data; tooltip learning overrides)
  bloodthirst_cd = 6.0,
  whirlwind_cd = 10.0,
  death_wish_cd = 180.0,
  overpower_cd = 5.0,
  spearing_strike_cd = 15.0,
  reckless_swings_cd = 15.0,
  bloodrage_cd = 60.0,
  berserker_rage_cd = 30.0,
  stance_cd = 1.0,          -- shared stance category cooldown
  charge_cd = 15.0,
  intercept_cd = 30.0,
  battle_shout_duration = 180.0,
  battle_shout_refresh = 10.0,
  rend_duration = 21.0,
  sunder_duration = 30.0,
  overpower_window_duration = 5.0,
  -- Rage costs are full rage points (spell data stores tenths).
  bloodthirst_rage = 30,
  whirlwind_rage = 25,
  heroic_strike_rage = 15,
  sunder_rage = 15,
  execute_rage = 15,
  overpower_rage = 5,
  rend_rage = 10,
  hamstring_rage = 10,
  spearing_strike_rage_gain = 15,
  -- Dual-wield vs two-hand dump / weave caps from the Forever APLs.
  hs_rage_dw = 40,
  hs_rage_dw_delay = 60,
  hs_rage_2h = 70,
  hs_rage_2h_delay = 70,
  overpower_rage_cap_dw = 40,
  overpower_rage_cap_2h = 70,
  rend_rage_cap_dw = 40,
  rend_rage_cap_2h = 30,
  bloodrage_rage_cap = 90,
}

--- Any trap other than Immolation Trap (Freezing, Frost, Explosive, ...).
function Data.IsOtherTrapName(name)
  if type(name) ~= "string" then return false end
  local lower = name:lower()
  return lower:find(" trap", 1, true) ~= nil and lower ~= Data.SPELL_NAMES.immolation_trap:lower()
end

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

-- Warrior cooldown row when the Fury plan is active.
Data.FURY_COOLDOWN_ROW = {
  Data.SPELLS.DEATH_WISH,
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
  raptor = "raptor_cd",
  mongoose = "mongoose_cd",
  strider_kick = "strider_kick_cd",
  immolation_trap = "immolation_trap_cd",
  bloodthirst = "bloodthirst_cd",
  whirlwind = "whirlwind_cd",
  death_wish = "death_wish_cd",
  overpower = "overpower_cd",
  spearing_strike = "spearing_strike_cd",
  reckless_swings = "reckless_swings_cd",
  bloodrage = "bloodrage_cd",
  berserker_rage = "berserker_rage_cd",
  charge = "charge_cd",
  intercept = "intercept_cd",
  battle_stance = "stance_cd",
  berserker_stance = "stance_cd",
}

-- Need the target inside melee range (5 yd).
Data.MELEE_RANGE = {
  [Data.SPELLS.RAPTOR] = true,
  [Data.SPELLS.MONGOOSE] = true,
  [Data.SPELLS.WING_CLIP] = true,
  [Data.SPELLS.STRIDER_KICK] = true,
  [Data.SPELLS.BLOODTHIRST] = true,
  [Data.SPELLS.WHIRLWIND] = true,
  [Data.SPELLS.EXECUTE] = true,
  [Data.SPELLS.HEROIC_STRIKE] = true,
  [Data.SPELLS.SUNDER] = true,
  [Data.SPELLS.OVERPOWER] = true,
  [Data.SPELLS.SPEARING_STRIKE] = true,
  [Data.SPELLS.REND] = true,
  [Data.SPELLS.HAMSTRING] = true,
}

-- Not on the global cooldown. Raptor Strike / Heroic Strike go off on the next swing.
-- Stance swaps and Bloodrage also skip the 1.5s GCD.
Data.OFF_GCD = {
  [Data.SPELLS.RAPTOR] = true,
  [Data.SPELLS.HEROIC_STRIKE] = true,
  [Data.SPELLS.BLOODRAGE] = true,
  [Data.SPELLS.BATTLE_STANCE] = true,
  [Data.SPELLS.BERSERKER_STANCE] = true,
}

-- Self-cast with no target range (trap at your feet).
Data.NO_RANGE = {
  [Data.SPELLS.IMMOLATION_TRAP] = true,
  [Data.SPELLS.ASPECT_BEAST] = true,
  [Data.SPELLS.BATTLE_SHOUT] = true,
  [Data.SPELLS.BATTLE_STANCE] = true,
  [Data.SPELLS.BERSERKER_STANCE] = true,
  [Data.SPELLS.BLOODRAGE] = true,
  [Data.SPELLS.BERSERKER_RAGE] = true,
  [Data.SPELLS.RECKLESS_SWINGS] = true,
  [Data.SPELLS.DEATH_WISH] = true,
}

-- Creature type ids used for Spearing Strike on a two-hander (Forever UnitCreatureType).
Data.SPEARING_CREATURE_TYPES = {
  [2] = true, -- dragonkin
  [5] = true, -- giant
}

-- Movement prompts: no spell, icon only.
Data.MOVE_ICONS = {
  walk_in = "Interface\\Icons\\Ability_Rogue_Sprint",
  back_out = "Interface\\Icons\\Ability_Hunter_Pathfinding",
}

-- Forever vanilla hunter rule: these shots have an 8 yd minimum (dead zone) as well as a max.
-- Mark, Summon Hawk, and Aspects do not — they work in melee / dead zone (within max range).
Data.HAS_DEADZONE = {
  [Data.SPELLS.STING] = true,
  [Data.SPELLS.ARCANE] = true,
  [Data.SPELLS.AIMED] = true,
  [Data.SPELLS.MULTI] = true,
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
  -- Overpower's dodge window shares the Overpower name; keep it distinct.
  if spellID == Data.SPELL_IDS.overpower_window then return Data.SPELLS.OVERPOWER_WINDOW end
  for key, set in pairs(Data.RANK_IDS) do
    if set[spellID] then return key end
  end
  for key, id in pairs(Data.SPELL_IDS) do
    if id == spellID then return key end
  end
  return nil
end

--- true when the main-hand item subtype is a two-handed weapon.
function Data.IsTwoHandWeapon(itemSubType)
  if type(itemSubType) ~= "string" then return false end
  local lower = itemSubType:lower()
  return lower:find("two%-handed", 1, false) ~= nil
    or lower:find("two handed", 1, true) ~= nil
    or lower:find("polearm", 1, true) ~= nil
    or lower:find("staff", 1, true) ~= nil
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
