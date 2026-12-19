#!/usr/bin/env luajit
-- Single-target Fury (wowsims Forever fury.apl / fury_2h.apl).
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

local function assert_true(v, msg)
  if not v then
    failed = failed + 1
    print("FAIL: " .. msg)
  else
    print("ok: " .. msg)
  end
end

local NOW = 100

local function meleeRange()
  return Priority.rangeAfterMove(S.WALK_IN)
end

local function fresh(extra)
  local timings = {}
  for k, v in pairs(Data.DEFAULTS) do
    timings[k] = v
  end
  local s = {
    fury = true,
    twoHand = false,
    stance = "berserker",
    rage = 50,
    rageReadable = true,
    hasHostileTarget = true,
    targetGUID = "mob1",
    range = meleeRange(),
    lastCast = {},
    timings = timings,
    cdm = {
      [S.OVERPOWER_WINDOW] = false,
      [S.REND] = true,
      [S.BATTLE_SHOUT] = true,
      [S.WINDFURY_TOTEM] = false,
      [S.EXPOSE_ARMOR] = false,
    },
    sunderStacks = 5,
    executeUsable = false,
    heroicQueued = false,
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
    hasRecklessSwings = true,
    hasBloodrage = true,
    hasBerserkerRage = true,
    hasImprovedBerserkerRage = false,
    hasBattleShout = true,
    hasBattleStance = true,
    hasBerserkerStance = true,
  }
  if extra then
    for k, v in pairs(extra) do
      s[k] = v
    end
  end
  return s
end

local function sug(state)
  return Priority.evaluate(state, NOW)
end

-- Walk in when out of melee.
do
  local s = fresh({ range = Priority.rangeAfterMove(S.BACK_OUT) })
  s.range.melee = false
  s.range.band = "far"
  local g = sug(s)
  assert_eq(g and g.key, S.WALK_IN, "out of melee suggests Walk in")
end

-- Sunder until 5 stacks.
do
  local s = fresh({ sunderStacks = 2, rage = 20 })
  s.lastCast[S.BLOODTHIRST] = NOW - 1
  s.lastCast[S.WHIRLWIND] = NOW - 1
  s.lastCast[S.DEATH_WISH] = NOW - 1
  local g = sug(s)
  assert_eq(g and g.key, S.SUNDER, "Sunder while under 5 stacks")
end

-- Sunder stops at 5.
do
  local s = fresh({ sunderStacks = 5, rage = 20 })
  s.lastCast[S.DEATH_WISH] = NOW - 200
  -- Put BT and WW on cooldown so Death Wish (or WW/BT) is next.
  s.lastCast[S.BLOODTHIRST] = NOW - 1
  s.lastCast[S.WHIRLWIND] = NOW - 1
  local g = sug(s)
  assert_true(g and g.key ~= S.SUNDER, "no Sunder at 5 stacks")
end

-- Skip Sunder under Expose Armor.
do
  local s = fresh({ sunderStacks = 0, rage = 20, exposeArmor = true })
  s.cdm[S.EXPOSE_ARMOR] = true
  s.lastCast[S.DEATH_WISH] = NOW - 200
  s.lastCast[S.BLOODTHIRST] = NOW - 1
  s.lastCast[S.WHIRLWIND] = NOW - 1
  local g = sug(s)
  assert_true(g and g.key ~= S.SUNDER, "skip Sunder under Expose Armor")
end

-- Death Wish when ready and Sunder done.
do
  local s = fresh({ rage = 20 })
  s.lastCast[S.BLOODTHIRST] = NOW - 1
  s.lastCast[S.WHIRLWIND] = NOW - 1
  local g = sug(s)
  assert_eq(g and g.key, S.DEATH_WISH, "Death Wish when ready")
end

local function coolMajors(s)
  -- Death Wish ready would always win; park majors so fillers can be asserted.
  s.lastCast[S.DEATH_WISH] = NOW - 1
  s.lastCast[S.BLOODTHIRST] = NOW - 1
  s.lastCast[S.WHIRLWIND] = NOW - 1
end

-- Overpower weave: Battle Stance first when window is open.
do
  local s = fresh({ rage = 30, stance = "berserker" })
  s.cdm[S.OVERPOWER_WINDOW] = true
  coolMajors(s)
  local g = sug(s)
  assert_eq(g and g.key, S.BATTLE_STANCE, "Overpower weave starts with Battle Stance")
end

-- Overpower when already in Battle Stance.
do
  local s = fresh({ rage = 30, stance = "battle" })
  s.cdm[S.OVERPOWER_WINDOW] = true
  coolMajors(s)
  local g = sug(s)
  assert_eq(g and g.key, S.OVERPOWER, "Overpower in Battle Stance")
end

-- Spearing Strike skipped on a one-hander.
do
  local s = fresh({
    twoHand = false,
    hasSpearingStrike = true,
    rage = 20,
    creatureTypeId = 2,
  })
  coolMajors(s)
  local g = sug(s)
  assert_true(g and g.key ~= S.SPEARING_STRIKE and g.key ~= S.BATTLE_STANCE,
    "Spearing Strike skipped on dual-wield")
end

-- Spearing Strike stance dance on 2H Dragonkin when BT/WW delayed.
do
  local s = fresh({
    twoHand = true,
    hasSpearingStrike = true,
    rage = 20,
    stance = "berserker",
    creatureTypeId = 2,
  })
  coolMajors(s) -- BT/WW ~5s from ready → Delay Check passes
  local g = sug(s)
  assert_eq(g and g.key, S.BATTLE_STANCE, "2H Spearing Strike stance dance on Dragonkin")
end

-- Spearing Strike when already in Battle Stance (2H).
do
  local s = fresh({
    twoHand = true,
    hasSpearingStrike = true,
    rage = 20,
    stance = "battle",
    creatureTypeId = 1,
  })
  coolMajors(s)
  local g = sug(s)
  assert_eq(g and g.key, S.SPEARING_STRIKE, "Spearing Strike in Battle Stance")
end

-- Execute before Bloodthirst.
do
  local s = fresh({ rage = 40, executeUsable = true })
  s.lastCast[S.DEATH_WISH] = NOW - 1
  s.lastCast[S.WHIRLWIND] = NOW - 1
  local g = sug(s)
  assert_eq(g and g.key, S.EXECUTE, "Execute before Bloodthirst")
end

-- Bloodthirst when WW is down and not execute.
do
  local s = fresh({ rage = 40 })
  s.lastCast[S.DEATH_WISH] = NOW - 1
  s.lastCast[S.WHIRLWIND] = NOW - 1
  local g = sug(s)
  assert_eq(g and g.key, S.BLOODTHIRST, "Bloodthirst when ready")
end

-- Dual-wield Heroic Strike at 40 rage outside execute.
do
  local s = fresh({ rage = 45, twoHand = false })
  coolMajors(s)
  local g = sug(s)
  assert_eq(g and g.key, S.HEROIC_STRIKE, "DW Heroic Strike at 40+ rage")
end

-- Two-hand needs 70 rage for the normal dump.
do
  local s = fresh({ rage = 45, twoHand = true })
  coolMajors(s)
  local g = sug(s)
  assert_true(g and g.key ~= S.HEROIC_STRIKE, "2H Heroic Strike held under 70 rage")
end

do
  local s = fresh({ rage = 75, twoHand = true })
  coolMajors(s)
  local g = sug(s)
  assert_eq(g and g.key, S.HEROIC_STRIKE, "2H Heroic Strike at 70+ rage")
end

-- Heroic Strike not suggested while queued.
do
  local s = fresh({ rage = 80, heroicQueued = true })
  coolMajors(s)
  local g = sug(s)
  assert_true(g and g.key ~= S.HEROIC_STRIKE, "no Heroic Strike while queued")
end

-- Rend weave: Battle Stance when Rend is missing and rage is low.
do
  local s = fresh({ rage = 25, stance = "berserker" })
  s.cdm[S.REND] = false
  s.rendActive = false
  coolMajors(s)
  local g = sug(s)
  assert_eq(g and g.key, S.BATTLE_STANCE, "Rend weave starts with Battle Stance")
end

-- Leave Battle Stance when neither Overpower nor Rend is wanted.
do
  local s = fresh({ rage = 20, stance = "battle" })
  coolMajors(s)
  s.lastCast[S.RECKLESS_SWINGS] = NOW - 1
  local g = sug(s)
  assert_eq(g and g.key, S.BERSERKER_STANCE, "return to Berserker Stance")
end

-- applyCast stamps Heroic Strike as queued for look-ahead.
do
  local s = fresh({ rage = 80 })
  Priority.applyCast(s, S.HEROIC_STRIKE, NOW, NOW)
  assert_true(s.heroicQueued == true, "applyCast queues Heroic Strike")
end

-- applyCast updates Battle Stance and shared stance CD.
do
  local s = fresh({ stance = "berserker" })
  Priority.applyCast(s, S.BATTLE_STANCE, NOW, NOW)
  assert_eq(s.stance, "battle", "applyCast sets Battle Stance")
  assert_eq(s.lastStance, NOW, "applyCast stamps lastStance")
end

-- Queue look-ahead after Walk in reaches melee.
do
  local s = fresh({ range = Priority.rangeAfterMove(S.BACK_OUT) })
  s.range.melee = false
  s.range.band = "far"
  s.lastCast[S.DEATH_WISH] = NOW - 200
  local q = Priority.queue(s, NOW, 1)
  assert_eq(q[1] and q[1].key, S.WALK_IN, "queue starts with Walk in")
  assert_true(q[2] ~= nil, "queue continues after Walk in")
end

if failed > 0 then
  print(failed .. " failure(s)")
  os.exit(1)
end
print("all fury tests passed")
