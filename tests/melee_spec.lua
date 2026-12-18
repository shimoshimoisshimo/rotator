#!/usr/bin/env luajit
-- Survival melee plan (wowsims forever melee.apl.siml, single target).
local here = (arg[0]:match("(.+)[/\\]") or ".")
local ns = dofile(here .. "/harness.lua")
local Priority = ns.Priority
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

local NOW = 100

local function meleeRange()
  return Priority.rangeAfterMove(S.WALK_IN)
end

local function atRange()
  return Priority.rangeAfterMove(S.BACK_OUT)
end

local function deadZone()
  local r = atRange()
  r.band = "dead"
  r.shoot = false
  for _, k in ipairs({ S.STING, S.ARCANE, S.AIMED, S.MULTI, S.AUTO_SHOT }) do r.inRange[k] = false end
  return r
end

-- In melee, Mark and Sting up, nothing on cooldown.
local function fresh()
  return {
    melee = true,
    targetGUID = "boss",
    hasHostileTarget = true,
    lastCast = {},
    lastShared = nil,
    gcdUntil = 0,
    castingUntil = 0,
    debuffs = { boss = { [S.MARK] = NOW + 100, [S.STING] = NOW + 10 } },
    hawks = {},
    timings = {},
    cdm = {},
    range = meleeRange(),
  }
end

local function key(state, now)
  local sug = Priority.evaluate(state, now or NOW)
  return sug and sug.key, sug
end

-- Data -----------------------------------------------------------------
assert_eq(Data.KeyFromSpellID(14262), S.RAPTOR, "Raptor Strike rank 4 resolves")
assert_eq(Data.KeyFromSpellID(14270), S.MONGOOSE, "Mongoose Bite rank 3 resolves")
assert_eq(Data.KeyFromSpellID(2974), S.WING_CLIP, "Wing Clip rank 1 resolves")
assert_eq(Data.KeyFromSpellID(1317257), S.STRIDER_KICK, "Strider Kick resolves")
assert_eq(Data.KeyFromSpellID(14303), S.IMMOLATION_TRAP, "Immolation Trap rank 3 resolves")
assert_eq(Data.KeyFromSpellID(1299446), S.ASPECT_BEAST, "Aspect of the Beast Forever rank resolves")
assert_eq(Data.KeyFromSpellID(1310726), S.EXPOSE_PREY, "Expose Prey buff resolves")

-- Melee priority -------------------------------------------------------
do
  local s = fresh()
  s.debuffs.boss[S.MARK] = nil
  assert_eq(key(s), S.MARK, "missing Mark first; Raptor Strike is not in the plan")
end

do
  local s = fresh()
  assert_eq(key(s), S.IMMOLATION_TRAP, "ready Raptor Strike never takes the main icon")
  local q = Priority.queue(s, NOW, 2)
  for i = 1, #q do
    assert_eq(q[i].key ~= S.RAPTOR, true, "queue slot " .. i .. " is not Raptor Strike")
  end
end

-- Aspect of the Beast ---------------------------------------------------
do
  local s = fresh()
  s.aspectBeastActive = false
  s.debuffs.boss[S.MARK] = nil
  assert_eq(key(s), S.ASPECT_BEAST, "Aspect of the Beast down: put it up first")
  local q = Priority.queue(s, NOW, 2)
  assert_eq(q[2] and q[2].key, S.MARK, "queue: Mark after the aspect, not the aspect again")
  s.range = atRange()
  assert_eq(key(s), S.ASPECT_BEAST, "Aspect of the Beast reminder at range too")
  s.hasAspectBeast = false
  assert_eq(key(s) ~= S.ASPECT_BEAST, true, "not known: no aspect reminder")
end

do
  local s = fresh()
  s.aspectBeastActive = nil
  assert_eq(key(s) ~= S.ASPECT_BEAST, true, "unknown aspect state: no reminder")
  s.aspectBeastActive = true
  assert_eq(key(s) ~= S.ASPECT_BEAST, true, "aspect up: no reminder")
end

-- Raptor Strike on the cooldown row ------------------------------------
local function rowFor(s, now)
  local row = Priority.cooldownRow(s, now or NOW)
  return row[1], row
end

do
  local s = fresh()
  local r, row = rowFor(s)
  assert_eq(r.key, S.RAPTOR, "row: Raptor Strike leads the cooldown row in melee mode")
  assert_eq(r.ready, true, "row: Raptor Strike ready")
  assert_eq(r.queued, false, "row: not queued")
  assert_eq(r.outOfRange, false, "row: in melee")
  assert_eq(row[2] and row[2].key, S.RAPID_FIRE, "row: Rapid Fire follows")
end

do
  local s = fresh()
  s.raptorQueued = true
  assert_eq(rowFor(s).queued, true, "row: queued for the next swing")
end

do
  local s = fresh()
  s.lastCast[S.RAPTOR] = NOW - 2
  local r = rowFor(s)
  assert_eq(r.ready, false, "row: on cooldown after the swing")
  assert_eq(math.abs(r.readyAt - (NOW + 4)) < 0.001, true, "row: ready 6 s after the swing")
end

do
  local s = fresh()
  s.range = atRange()
  assert_eq(rowFor(s).outOfRange, true, "row: out of melee range")
end

do
  local s = fresh()
  s.melee = false
  assert_eq(rowFor(s).key, S.RAPID_FIRE, "row: no Raptor Strike in the ranged plan")
end

do
  local s = fresh()
  s.lastCast[S.RAPTOR] = NOW - 1
  assert_eq(key(s), S.IMMOLATION_TRAP, "Immolation Trap first in melee")
end

do
  -- Hunter's Mark read off the target beats timers and bars.
  local s = fresh()
  s.debuffs[s.targetGUID] = s.debuffs[s.targetGUID] or {}
  s.debuffs[s.targetGUID][S.MARK] = NOW + 100
  s.cdm[S.MARK] = true
  s.markOnTarget = false
  assert_eq(key(s), S.MARK, "mark gone from the target: Mark despite a live timer")
  s.debuffs[s.targetGUID][S.MARK] = nil
  s.cdm[S.MARK] = nil
  s.markOnTarget = true
  assert_eq(key(s) ~= S.MARK, true, "mark seen on the target: no Mark without a timer")
end

do
  -- Another trap (Freezing, Explosive, ...) locks Immolation Trap too.
  local s = fresh()
  s.otherTrapUntil = NOW + 10
  assert_eq(key(s), S.STRIDER_KICK, "other trap on cooldown: no Immolation Trap")
  s.cdAlert = { [S.IMMOLATION_TRAP] = { at = NOW - 20, readyAt = NOW - 20 } }
  assert_eq(key(s), S.STRIDER_KICK, "a stale 'ready' alert does not beat another trap's cooldown")
  s.otherTrapUntil = NOW - 1
  assert_eq(key(s), S.IMMOLATION_TRAP, "every trap off cooldown: Immolation Trap again")
  assert_eq(Data.IsOtherTrapName("Freezing Trap"), true, "Freezing Trap is another trap")
  assert_eq(Data.IsOtherTrapName("Immolation Trap"), false, "Immolation Trap is not another trap")
end

do
  local s = fresh()
  s.lastCast[S.RAPTOR] = NOW - 1
  s.lastCast[S.IMMOLATION_TRAP] = NOW - 1
  assert_eq(key(s), S.STRIDER_KICK, "no bite window: Strider Kick")
  s.cdm[S.EXPOSE_PREY] = true
  assert_eq(key(s), S.MONGOOSE, "Expose Prey up: Mongoose Bite")
  s.cdm[S.EXPOSE_PREY] = nil
  s.cdm[S.DEFENSIVE_STATE] = true
  assert_eq(key(s), S.MONGOOSE, "Defensive State up: Mongoose Bite")
  s.cdm[S.DEFENSIVE_STATE] = nil
  s.mongooseUsable = true
  assert_eq(key(s), S.MONGOOSE, "client usable flag: Mongoose Bite")
end

do
  local s = fresh()
  s.lastCast[S.RAPTOR] = NOW - 1
  s.lastCast[S.IMMOLATION_TRAP] = NOW - 1
  s.lastCast[S.STRIDER_KICK] = NOW - 1
  assert_eq(key(s), S.HAWK, "Summon Hawk after Strider Kick")
  s.lastShared = NOW - 1
  assert_eq(key(s), S.WING_CLIP, "Wing Clip is the filler")
end

do
  local s = fresh()
  s.hasStriderKick = false
  s.lastCast[S.RAPTOR] = NOW - 1
  s.lastCast[S.IMMOLATION_TRAP] = NOW - 1
  assert_eq(key(s), S.HAWK, "Strider Kick skipped when not talented")
end

do
  -- Higher priority spell on cooldown never beats a lower one that is ready.
  local s = fresh()
  s.lastCast[S.RAPTOR] = NOW - 5.5
  s.lastCast[S.IMMOLATION_TRAP] = NOW - 29
  s.lastCast[S.STRIDER_KICK] = NOW - 1
  s.lastShared = NOW - 1
  local k, sug = key(s)
  assert_eq(k, S.WING_CLIP, "ready Wing Clip beats Immolation Trap one second away")
  assert_eq(sug.ready, true, "Wing Clip is press-now")
end

-- Strider Kick back-out for Serpent Sting ------------------------------
do
  local s = fresh()
  s.lastCast[S.RAPTOR] = NOW - 1
  s.debuffs.boss[S.STING] = nil
  assert_eq(key(s), S.IMMOLATION_TRAP, "Sting down without Strider Kick speed: stay in")
  s.cdm[S.STRIDER_KICK] = true
  local k, sug = key(s)
  assert_eq(k, S.BACK_OUT, "Strider Kick speed and Sting down: back out")
  assert_eq(sug.ready, true, "back out is press-now")
  s.oom = { [S.STING] = true }
  assert_eq(key(s), S.IMMOLATION_TRAP, "no mana for Sting: stay in")
end

do
  local s = fresh()
  s.lastCast[S.RAPTOR] = NOW - 1
  s.cdm[S.STRIDER_KICK] = true
  assert_eq(key(s), S.IMMOLATION_TRAP, "Strider Kick speed with Sting up: stay in")
end

do
  local s = fresh()
  s.lastCast[S.RAPTOR] = NOW - 1
  s.debuffs.boss[S.STING] = nil
  s.cdm[S.STRIDER_KICK] = true
  s.trackSting = false
  assert_eq(key(s), S.IMMOLATION_TRAP, "trackSting off: no BACK OUT FOR STING")
  s.range = { band = "ranged", shoot = true, melee = false, inRange = {
    [S.STING] = true, [S.ARCANE] = true, [S.MULTI] = true,
  } }
  assert_eq(key(s), S.ARCANE, "trackSting off: walk-in skips Sting")
end

-- Walk in ---------------------------------------------------------------
do
  local s = fresh()
  s.range = atRange()
  s.debuffs.boss[S.STING] = nil
  assert_eq(key(s), S.STING, "walking in: Serpent Sting when it is down")
  s.debuffs.boss[S.STING] = NOW + 10
  assert_eq(key(s), S.ARCANE, "walking in: Arcane Shot")
  s.lastShared = NOW - 1
  assert_eq(key(s), S.MULTI, "walking in: Multi-Shot")
  s.lastCast[S.MULTI] = NOW - 1
  local k, sug = key(s)
  assert_eq(k, S.WALK_IN, "walking in: nothing to shoot, walk in")
  assert_eq(sug.ready, true, "walk in is press-now")
end

do
  local s = fresh()
  s.range = atRange()
  s.gcdUntil = NOW + 1
  assert_eq(key(s), S.ARCANE, "walking in during the GCD: Arcane Shot at the GCD, not walk in")
end

do
  local s = fresh()
  s.range = deadZone()
  s.debuffs.boss[S.STING] = nil
  assert_eq(key(s), S.WALK_IN, "dead zone: walk in, no shots")
end

do
  local s = fresh()
  s.range = deadZone()
  s.debuffs.boss[S.MARK] = nil
  assert_eq(key(s), S.MARK, "dead zone: Mark still above walk in")
end

do
  local s = fresh()
  s.range = atRange()
  s.raptorQueued = false
  local k = key(s)
  assert_eq(k ~= S.RAPTOR and k ~= S.WING_CLIP, true, "at range: no melee spells")
end

-- Look-ahead ------------------------------------------------------------
do
  local s = fresh()
  s.range = deadZone()
  local q = Priority.queue(s, NOW, 2)
  assert_eq(q[1] and q[1].key, S.WALK_IN, "queue 1: walk in")
  assert_eq(q[2] and q[2].key, S.IMMOLATION_TRAP, "queue 2: Immolation Trap on arrival")
  assert_eq(q[3] and q[3].key, S.STRIDER_KICK, "queue 3: Strider Kick")
end

do
  local s = fresh()
  s.lastCast[S.RAPTOR] = NOW - 1
  s.lastCast[S.IMMOLATION_TRAP] = NOW - 1
  s.cdm[S.EXPOSE_PREY] = true
  local q = Priority.queue(s, NOW, 2)
  assert_eq(q[1] and q[1].key, S.MONGOOSE, "queue 1: Mongoose Bite")
  assert_eq(q[2] and q[2].key, S.STRIDER_KICK, "queue 2: bite window spent, Strider Kick")
end

-- Ranged plan untouched -------------------------------------------------
do
  local s = fresh()
  s.melee = false
  s.range = atRange()
  s.trueshotActive = true
  local k = key(s)
  assert_eq(k ~= S.RAPTOR and k ~= S.WALK_IN, true, "melee off: ranged plan")
end

-- Range.lua with a stubbed client -----------------------------------------
do
  local answers = {}
  local env = setmetatable({
    UnitExists = function() return true end,
    UnitIsDeadOrGhost = function() return false end,
    UnitCanAttack = function() return true end,
    CheckInteractDistance = function() return answers.near end,
    C_Spell = {
      IsSpellInRange = function(spell)
        if spell == 75 then return answers.shoot end
        if spell == "Raptor Strike" then return answers.melee end
        return nil
      end,
    },
  }, { __index = _G })
  local chunk = assert(loadfile(here .. "/../Rotator/Core/Range.lua"))
  setfenv(chunk, env)
  chunk("Rotator", ns)
  local Range = ns.Range

  answers.shoot, answers.near, answers.melee = false, true, true
  Range.Refresh()
  local snap = Range.Snapshot()
  assert_eq(snap.band, "melee", "range: Raptor in range is the melee band")
  assert_eq(snap.inRange[S.RAPTOR], true, "range: Raptor in range")
  assert_eq(snap.inRange[S.STING], false, "range: no Sting in melee")

  answers.shoot, answers.near, answers.melee = false, true, false
  Range.Refresh()
  snap = Range.Snapshot()
  assert_eq(snap.band, "dead", "range: 5-8 yd is the dead zone")
  assert_eq(snap.inRange[S.WING_CLIP], false, "range: no Wing Clip in the dead zone")

  answers.shoot, answers.near, answers.melee = true, true, false
  Range.Refresh()
  snap = Range.Snapshot()
  assert_eq(snap.band, "ranged", "range: Auto Shot window")
  assert_eq(snap.inRange[S.MULTI], true, "range: Multi-Shot in the Auto Shot window")
  assert_eq(snap.inRange[S.RAPTOR], false, "range: no Raptor at range")

  -- Big hitbox: Auto Shot and Raptor both true. Keep the shoot window so
  -- ranged shots are not washed red; melee spells still see range.melee.
  answers.shoot, answers.near, answers.melee = true, true, true
  Range.Refresh()
  snap = Range.Snapshot()
  assert_eq(snap.band, "ranged", "range: Auto Shot wins over melee on a big hitbox")
  assert_eq(snap.melee, true, "range: melee flag still set on a big hitbox")
  assert_eq(snap.inRange[S.ARCANE], true, "range: Arcane stays up when Auto Shot works")
  assert_eq(snap.inRange[S.SNIPER], true, "range: Sniper stays up when Auto Shot works")
  assert_eq(snap.inRange[S.RAPTOR], true, "range: Raptor still in range on a big hitbox")

  -- Too far: Raptor must not flip the band to MELEE (Forever can lie here).
  answers.shoot, answers.near, answers.melee = false, false, true
  Range.Refresh()
  snap = Range.Snapshot()
  assert_eq(snap.band, "far", "range: too far stays far even if Raptor lies")
  assert_eq(snap.melee, false, "range: ignore false-positive melee when too far")
  assert_eq(snap.inRange[S.RAPTOR], false, "range: no Raptor when too far")

  answers.shoot, answers.near, answers.melee = true, true, nil
  Range.Refresh()
  snap = Range.Snapshot()
  assert_eq(snap.inRange[S.RAPTOR], false, "range: unreadable melee check at range is still out of melee")
end

if failed > 0 then
  print(failed .. " melee test(s) failed")
  os.exit(1)
end
print("all melee tests passed")
