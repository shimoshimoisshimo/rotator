#!/usr/bin/env luajit
local ns = dofile((arg[0]:match("(.+)[/\\]") or ".") .. "/harness.lua")
local Tracking = ns.Tracking
local Data = ns.Data
local S = Data.SPELLS

local failed = 0
local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    print("FAIL: " .. msg .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")")
  else
    print("ok: " .. msg)
  end
end

assert_eq(Data.KeyFromSpellID(19880), S.TRACK_ELEMENTALS, "elementals spell id")
assert_eq(Data.KeyFromSpellID(1494), S.TRACK_BEASTS, "beasts spell id")
assert_eq(Data.IsTrackingKey(S.TRACK_HUMANOIDS), true, "humanoids is a tracking key")
assert_eq(Data.IsTrackingKey(S.AIMED), false, "aimed is not a tracking key")

local types = {
  Beast = S.TRACK_BEASTS,
  Demon = S.TRACK_DEMONS,
  Dragonkin = S.TRACK_DRAGONKIN,
  Elemental = S.TRACK_ELEMENTALS,
  Giant = S.TRACK_GIANTS,
  Humanoid = S.TRACK_HUMANOIDS,
  Undead = S.TRACK_UNDEAD,
}
for creature, key in pairs(types) do
  assert_eq(Tracking.KeyForCreature(creature), key, creature .. " maps to its tracking spell")
  assert_eq(Tracking.Suggest(creature, key), nil, creature .. " already tracked shows nothing")
  assert_eq(Tracking.Suggest(creature, S.TRACK_BEASTS == key and S.TRACK_UNDEAD or S.TRACK_BEASTS), key,
    creature .. " mismatch shows that tracking spell")
end

assert_eq(Tracking.KeyForCreature("  elemental "), S.TRACK_ELEMENTALS, "creature type is trimmed")
assert_eq(Tracking.KeyForCreature("Elementals"), S.TRACK_ELEMENTALS, "plural creature word still matches")
assert_eq(Tracking.Suggest("Elemental", nil), S.TRACK_ELEMENTALS, "no tracking active still suggests the spell")
assert_eq(Tracking.Suggest("Elemental", S.TRACK_ELEMENTALS), nil, "matching elementals stays hidden")

for _, creature in ipairs({ "Critter", "Mechanical", "Totem", "Not specified", "Gas Cloud", "Aberration", "" }) do
  assert_eq(Tracking.Suggest(creature, S.TRACK_BEASTS), nil, creature .. " has no damage tracking")
end
assert_eq(Tracking.Suggest(nil, S.TRACK_BEASTS), nil, "missing creature type stays hidden")

assert_eq(Tracking.NamesMatch("Elemental", "Track Elementals"), true, "english plural spell name")
assert_eq(Tracking.NamesMatch("Beast", "Track Beasts"), true, "english beast plural")
assert_eq(Tracking.NamesMatch("Untoter", "Untote aufspüren"), true, "localized stem still matches")
assert_eq(Tracking.NamesMatch("Mechanical", "Track Beasts"), false, "mechanical is not beasts")
assert_eq(Tracking.NamesMatch("Critter", "Track Beasts"), false, "critter is not beasts")

assert_eq(Data.CREATURE_TYPE_SPELL[1], S.TRACK_BEASTS, "type 1 is beasts")
assert_eq(Data.CREATURE_TYPE_SPELL[4], S.TRACK_ELEMENTALS, "type 4 is elementals")
assert_eq(Data.CREATURE_TYPE_SPELL[7], S.TRACK_HUMANOIDS, "type 7 is humanoids")
assert_eq(Data.SPELL_CREATURE_TYPE[19880], 4, "elementals spell is type 4")
assert_eq(Tracking.WantsReminder(1, false, false), true, "readable mismatch shows")
assert_eq(Tracking.WantsReminder(1, false, true), false, "readable match hides")
assert_eq(Tracking.WantsReminder(1, true, true), true, "secret type still drives the ruler")
assert_eq(Tracking.NoteCast(19880), nil, "noting a cast returns nothing")
local macroNames = {
  [1] = "Track Beasts",
  [3] = "Track Demons",
  [4] = "Track Elementals",
  [6] = "Track Undead",
  [7] = "Track Humanoids",
}
local macroMods = { shift = 7, ctrl = 6, alt = 3 }
assert_eq(
  Tracking.MacroBody(4, macroMods, macroNames),
  "#showtooltip\n/cast [mod:shift] Track Humanoids; [mod:ctrl] Track Undead; [mod:alt] Track Demons; Track Elementals",
  "macro plain press follows the target"
)
assert_eq(
  Tracking.MacroBody(1, { shift = 0, ctrl = 0, alt = 0 }, { [1] = "Track Beasts" }),
  "#showtooltip\n/cast Track Beasts",
  "macro with modifiers cleared"
)
assert_eq(
  Tracking.MacroBody(1, macroMods, { [1] = "Track Beasts" }),
  "#showtooltip\n/cast Track Beasts",
  "unlearned modifier spells are left out"
)
assert_eq(Tracking.MacroBody(nil, {}, {}), "#showtooltip", "empty macro")

assert_eq(Tracking.ShouldAdvise("mm"), true, "unreadable talent still advises marksmanship")
assert_eq(Tracking.ShouldAdvise("bm"), false, "unreadable talent stays quiet on beast mastery")
assert_eq(Tracking.Snapshot("mm").show, false, "no creature api hides the icon")
assert_eq(Tracking.Snapshot("bm").show, false, "beast mastery without the talent hides the icon")

do
  local secretName, secretId = {}, {}
  issecretvalue = function(v)
    return v == secretName or v == secretId
  end
  UnitExists = function() return true end
  UnitCanAttack = function() return true end
  UnitIsDeadOrGhost = function() return false end
  UnitCreatureType = function() return secretName, secretId end
  local snap = Tracking.Snapshot("mm")
  assert_eq(snap.show, true, "secret creature name does not throw")
  assert_eq(snap.restricted, true, "secret creature id stays restricted")
  assert_eq(snap.key, nil, "secret creature name is not used as a key")

  issecretvalue = function(v) return v == secretId end
  UnitCreatureType = function() return "Elemental", secretId end
  snap = Tracking.Snapshot("mm")
  assert_eq(snap.key, S.TRACK_ELEMENTALS, "readable name still selects the spell when the id is secret")
  assert_eq(snap.restricted, true, "secret id stays restricted beside a readable name")
end

if failed > 0 then
  print(failed .. " failures")
  os.exit(1)
else
  print("all tracking tests passed")
end
