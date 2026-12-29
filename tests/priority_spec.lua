#!/usr/bin/env luajit
local ns = dofile((arg[0]:match("(.+)[/\\]") or ".") .. "/harness.lua")
local Priority = ns.Priority
local Data = ns.Data
local Hawks = ns.Hawks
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

local function assert_near(a, b, msg)
  if type(a) ~= "number" or math.abs(a - b) > 0.001 then
    failed = failed + 1
    print("FAIL: " .. msg .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")")
  else
    print("ok: " .. msg)
  end
end

local function fresh(guid)
  return {
    targetGUID = guid or "boss",
    lastCast = {},
    lastShared = nil,
    gcdUntil = 0,
    castingUntil = 0,
    debuffs = {},
    hawks = {},
    timings = {},
    trueshotActive = true, -- assume up unless a test is about Trueshot
    hasTrueshot = true,
  }
end

-- Simulate pressing the suggestion and advancing time.
local function press(state, now)
  local sug = Priority.evaluate(state, now)
  if not sug then return nil, now end
  local castAt = math.max(now, sug.readyAt)
  Priority.applyCast(state, sug.key, castAt, castAt)
  -- Sync hawks from applyCast already updates state.hawks
  local t = state.timings
  local nextTime
  if sug.key == S.AIMED or sug.key == S.SNIPER then
    local len = Priority.castLength(state, sug.key, castAt)
    nextTime = castAt + (len or (t.aimed_cast or Data.DEFAULTS.aimed_cast))
    state.castingKey = nil
    state.castingUntil = nextTime
  else
    nextTime = castAt + (t.gcd or Data.DEFAULTS.gcd)
  end
  return sug.key, nextTime
end

-- 1) Fresh pull opener (Mark already applied pre-pull, per the guide)
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, -1, -1)
  state.gcdUntil = 0
  state.castingUntil = 0
  local now = 0
  local order = {}
  for i = 1, 6 do
    local key
    key, now = press(state, now)
    order[#order + 1] = key
  end
  assert_eq(order[1], S.STING, "opener 1 sting")
  assert_eq(order[2], S.HAWK, "opener 2 hawk")
  assert_eq(order[3], S.AIMED, "opener 3 aimed")
  assert_eq(order[4], S.HAWK, "opener 4 hawk")
  assert_eq(order[5], S.AIMED, "opener 5 aimed")
  -- Aimed CD starts at land, so the second Aimed finishes as Sting enters refresh.
  assert_eq(order[6], S.STING, "opener 6 sting refresh before arcane")
end

-- 2) Shared slot rhythm for a minute, no flicker at 18s
do
  local state = fresh()
  -- Apply mark+sting first; keep sting from stealing the shared tick at t=15.
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.MARK, 1.5, 1.5)
  state.debuffs.boss.sting = 999
  local now = 3
  local shared = {}
  for i = 1, 20 do
    local sug = Priority.evaluate(state, now)
    if sug and (sug.key == S.HAWK or sug.key == S.ARCANE) then
      shared[#shared + 1] = sug.key
      Priority.applyCast(state, sug.key, now, now)
      now = now + 6
    elseif sug and sug.key == S.AIMED then
      Priority.applyCast(state, sug.key, now, now)
      now = now + 2
    elseif sug and sug.key == S.STING then
      Priority.applyCast(state, sug.key, now, now)
      now = now + 1.5
    else
      now = now + 0.5
    end
    if now > 60 then break end
  end
  -- First three shared presses: hawk, hawk, arcane (both hawks still have 5.4s or more)
  assert_eq(shared[1], S.HAWK, "rhythm hawk 1")
  assert_eq(shared[2], S.HAWK, "rhythm hawk 2")
  assert_eq(shared[3], S.ARCANE, "rhythm arcane")
end

-- 3) Early hawk death -> next shared is hawk
do
  local state = fresh()
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.HAWK, 2, 2)
  Priority.applyCast(state, S.HAWK, 8, 8)
  -- Both hawks up; remove one early
  state.hawks[1] = nil
  local now = 10
  -- Shared CD free
  state.lastShared = 4
  local sug = Priority.evaluate(state, now)
  assert_eq(sug.key, S.HAWK, "early death suggests hawk")
end

-- 4) Off-rhythm Arcane self-corrects
do
  local state = fresh()
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.MARK, 0, 0)
  -- Only one hawk, but player presses Arcane
  Priority.applyCast(state, S.HAWK, 2, 2)
  Priority.applyCast(state, S.ARCANE, 8, 8)
  local now = 14
  local sug = Priority.evaluate(state, now)
  -- Still only one hawk up (or none near expiry margin) -> hawk
  assert_eq(sug and (sug.key == S.HAWK or sug.key == S.AIMED or sug.key == S.STING) and true, true, "off-rhythm recovers")
  -- Prefer checking shared choice directly when CDs allow
  state.lastShared = nil
  state.gcdUntil = 0
  state.castingUntil = 0
  -- Re-sting may be needed at 14; clear sting to isolate
  state.debuffs.boss.sting = now + 100
  state.debuffs.boss.mark = now + 100
  sug = Priority.evaluate(state, now)
  assert_eq(sug.key, S.HAWK, "after off-rhythm arcane, hawk next")
end

-- 5) Sting: quiet mid-duration, proactive near expiry, required after drop
do
  local state = fresh()
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.HAWK, 2, 2)
  Priority.applyCast(state, S.HAWK, 8, 8)
  local now = 10
  state.lastShared = 8
  local sug = Priority.evaluate(state, now)
  assert_eq(sug.key ~= S.STING, true, "sting not suggested while up")
  -- Inside sting_refresh (2s): show before it falls off (park other CDs so sting stays main)
  now = 13.5 -- rem 1.5s, exp 15
  state.gcdUntil = 0
  state.castingUntil = 0
  state.lastShared = 99
  state.lastCast[S.AIMED] = 99
  sug = Priority.evaluate(state, now)
  assert_eq(sug.key, S.STING, "sting suggested inside refresh window")
  assert_eq(sug.expiring, true, "sting marked expiring while ticking")
  assert_eq(sug.ready, false, "expiring sting is not press-now")
  now = 16 -- sting expires at 15
  state.debuffs.boss.sting = 15
  state.lastShared = 99
  state.gcdUntil = 0
  state.lastCast[S.AIMED] = 99
  sug = Priority.evaluate(state, now)
  assert_eq(sug.key, S.STING, "sting suggested after expiry")
  assert_eq(sug.expiring, false, "fallen-off sting not expiring")
  assert_eq(sug.ready, true, "fallen-off sting is press-now")
end

-- 5b) CDM "up" must not hide a cast-timer that is about to expire
do
  local state = fresh()
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.MARK, 0, 0)
  state.cdm = { mark = true, sting = true }
  state.gcdUntil = 0
  state.lastShared = 99
  state.lastCast[S.AIMED] = 99
  local sug = Priority.evaluate(state, 13.5)
  assert_eq(sug.key, S.STING, "cast timer beats CDM boolean for refresh")
  assert_eq(sug.expiring, true, "CDM+timer still marks expiring")
end

-- 5b2) Expired sting stays the press while CDM still says the aura is up.
-- Live state keeps that stamp; deleting it is what let Aimed jump the reapply.
do
  local state = fresh()
  Priority.applyCast(state, S.STING, 0, 0) -- exp 15
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.HAWK, 0, 0)
  Priority.applyCast(state, S.HAWK, 6, 6)
  state.gcdUntil = 0
  state.castingUntil = 0
  state.lastShared = 12
  state.lastCast[S.AIMED] = nil
  state.cdm = { mark = true, sting = true }
  state.debuffs.boss.sting = 15
  local now = 15.2
  local sug = Priority.evaluate(state, now)
  assert_eq(sug.key, S.STING, "fallen-off sting beats aimed while CDM still says up")
  assert_eq(sug.expiring, false, "fallen-off sting is a press, not amber")
  assert_eq(sug.ready, true, "fallen-off sting is ready")
  local q = Priority.queue(state, now, 2)
  assert_eq(q[1] and q[1].key, S.STING, "queue reapplies sting before aimed")
end

-- 5c) Aimed starts while Serpent Sting is still ticking
do
  local state = fresh()
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.HAWK, 0, 0)
  state.gcdUntil = 0
  state.castingUntil = 0
  state.lastCast[S.AIMED] = nil
  state.lastShared = 10 -- hawk CD until 16
  -- rem 1.5s: sting is amber, Aimed is ready
  local sug = Priority.evaluate(state, 13.5)
  assert_eq(sug.key, S.AIMED, "aimed starts while sting is still ticking")
  assert_eq(sug.ready, true, "aimed is press-now while sting is amber")
  sug = Priority.evaluate(state, 13)
  assert_eq(sug.key, S.AIMED, "aimed starts while sting still has a cast left")
  assert_eq(sug.expiring, false, "aimed not expiring")
end

-- 5d) Missing Trueshot Aura is suggested out of combat, and ignored in combat
do
  local state = fresh()
  state.trueshotActive = false
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 0, 0)
  state.gcdUntil = 0
  local sug = Priority.evaluate(state, 1)
  assert_eq(sug.key, S.TRUESHOT, "missing trueshot first out of combat")
  state.inCombat = true
  sug = Priority.evaluate(state, 1)
  assert_eq(sug.key ~= S.TRUESHOT, true, "missing trueshot is ignored in combat")
  state.inCombat = false
  Priority.applyCast(state, S.TRUESHOT, 1, 1)
  assert_eq(state.trueshotActive, true, "applyCast sets trueshot")
  sug = Priority.evaluate(state, 3)
  assert_eq(sug.key ~= S.TRUESHOT, true, "trueshot not repeated while up")
end

-- 6) Target swap keeps first target's sting
do
  local state = fresh("mob1")
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.MARK, 0, 0)
  state.targetGUID = "mob2"
  local sug = Priority.evaluate(state, 3)
  assert_eq(sug.key, S.MARK, "new target wants mark")
  -- Sting also missing on mob2; mark is higher priority
  state.debuffs.mob2 = state.debuffs.mob2 or {}
  state.debuffs.mob2.mark = 100
  sug = Priority.evaluate(state, 3)
  assert_eq(sug.key, S.STING, "new target wants sting")
  -- Swap back
  state.targetGUID = "mob1"
  state.lastShared = nil
  state.hawks = {}
  sug = Priority.evaluate(state, 3)
  assert_eq(sug.key ~= S.STING and sug.key ~= S.MARK, true, "swap back keeps sting/mark")
end

-- 7) Nothing ready -> wait on soonest
do
  local state = fresh()
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.HAWK, 0, 0)
  Priority.applyCast(state, S.HAWK, 6, 6)
  Priority.applyCast(state, S.ARCANE, 12, 12)
  Priority.applyCast(state, S.AIMED, 12, 12)
  -- Keep sting out of the 2s refresh window; clear Aimed cast so we evaluate "now".
  state.debuffs.boss.sting = 999
  state.castingKey = nil
  state.castingUntil = 12
  local now = 12.5
  local sug = Priority.evaluate(state, now)
  assert_eq(sug ~= nil, true, "wait suggestion exists")
  assert_eq(sug.wait or not sug.ready, true, "suggestion is wait")
end

-- 8) CDM "down" must not make the look-ahead queue repeat Mark
do
  local state = fresh()
  state.cdm = { mark = false, sting = false }
  local q = Priority.queue(state, 0, 2)
  assert_eq(q[1] and q[1].key, S.MARK, "queue 1 mark")
  assert_eq(q[2] and q[2].key, S.STING, "queue 2 sting after mark")
  assert_eq(q[3] and q[3].key, S.HAWK, "queue 3 hawk after sting")
  assert_eq(q[2].key ~= S.MARK, true, "no triple mark")
end

-- 9) Dead zone: prefer Hawk (no min range) over Sting / Arcane / Aimed
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, 0, 0)
  state.gcdUntil = 0
  state.castingUntil = 0
  state.range = {
    band = "dead",
    inRange = {
      mark = true, sting = false, hawk = true, arcane = false, aimed = false,
    },
  }
  local sug = Priority.evaluate(state, 3)
  assert_eq(sug.key, S.HAWK, "deadzone prefers hawk over sting")
  assert_eq(sug.outOfRange, false, "hawk not marked OOR")
  assert_eq(sug.ready, true, "hawk ready in deadzone")
end

-- 10) Two hawks up in deadzone: shared slot stays Hawk, not Arcane
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.HAWK, 0, 0)
  Priority.applyCast(state, S.HAWK, 6, 6)
  state.gcdUntil = 0
  state.castingUntil = 0
  state.lastShared = 0
  state.range = {
    band = "dead",
    inRange = {
      mark = true, sting = false, hawk = true, arcane = false, aimed = false,
    },
  }
  local sug = Priority.evaluate(state, 20)
  assert_eq(sug.key, S.HAWK, "deadzone shared is hawk not arcane")
end

-- 11) Too far with only Mark in range
do
  local state = fresh()
  state.range = {
    band = "far",
    shoot = false,
    inRange = {
      mark = true, sting = false, hawk = false, arcane = false, aimed = false,
    },
  }
  local sug = Priority.evaluate(state, 0)
  assert_eq(sug.key, S.MARK, "far prefers mark when only mark reaches")
  assert_eq(sug.outOfRange, false, "mark in range at far band")
end

-- 12) Melee/deadzone must not suggest Sting even if inRange.sting was wrongly true
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, 0, 0)
  state.gcdUntil = 0
  state.castingUntil = 0
  state.range = {
    band = "dead",
    shoot = false,
    -- Simulate Forever lying about Serpent Sting / Aimed in melee.
    inRange = {
      mark = true, sting = true, hawk = true, arcane = true, aimed = true,
    },
  }
  local sug = Priority.evaluate(state, 3)
  assert_eq(sug.key, S.HAWK, "melee ignores false-positive sting range")
  assert_eq(sug.key ~= S.STING, true, "melee never suggests sting")
  assert_eq(sug.key ~= S.AIMED, true, "melee never suggests aimed when hawk ok")
end

-- 13) shoot=false alone is enough to block deadzone spells
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 0, 0)
  state.gcdUntil = 0
  state.range = {
    band = nil,
    shoot = false,
    inRange = { mark = true, sting = true, hawk = true, arcane = true, aimed = true },
  }
  local sug = Priority.evaluate(state, 5)
  assert_eq(sug.key, S.HAWK, "shoot=false blocks arcane/aimed")
end

-- 14) A hawk under 5.4s is shown so the refresh is not clipped.
-- The press waits until the last second. Arcane and Aimed wait with it.
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.HAWK, 0, 0)   -- exp 18
  Priority.applyCast(state, S.HAWK, 6, 6)   -- exp 24
  state.gcdUntil = 0
  state.castingUntil = 0
  state.lastShared = 6
  state.lastCast[S.AIMED] = 99
  state.debuffs.boss.sting = 999
  -- At t=12.5 older hawk has 5.5s left, still outside the 5.4s window.
  local sug = Priority.evaluate(state, 12.5)
  assert_eq(sug.key, S.ARCANE, "arcane is allowed while both hawks have 5.4s or more")
  assert_eq(sug.ready, true, "arcane is press-now outside the hawk window")
  -- At t=12.7 older hawk has 5.3s left → show hawk, press in 4.3s.
  sug = Priority.evaluate(state, 12.7)
  assert_eq(sug.key, S.HAWK, "hawk under 5.4s is shown")
  assert_eq(Priority.hawkExpiresIn(nil, 12.7), nil, "hawk countdown ignores a missing state")
  assert_eq(sug.expiring, true, "early hawk is amber")
  assert_eq(sug.ready, false, "amber hawk is not press-now")
  assert_eq(math.abs((sug.expiresIn or 0) - 4.3) < 0.05, true, "amber counts down to the press")
  -- Ready Aimed and Arcane do not replace that hawk.
  state.lastCast[S.AIMED] = nil
  sug = Priority.evaluate(state, 12.7)
  assert_eq(sug.key, S.HAWK, "hawk under 5.4s beats ready aimed and arcane")
  assert_eq(sug.expiring, true, "shown hawk stays amber until the press")
  -- At t=17.2 older hawk has 0.8s left → real press.
  state.lastCast[S.AIMED] = 99
  state.lastShared = 11
  sug = Priority.evaluate(state, 17.2)
  assert_eq(sug.key, S.HAWK, "hawk in the last second is the press")
  assert_eq(sug.expiring, false, "last second is not amber")
  assert_eq(sug.ready, true, "last second hawk is press-now")
  state.lastCast[S.AIMED] = nil
  sug = Priority.evaluate(state, 17.2)
  assert_eq(sug.key, S.HAWK, "due hawk beats ready aimed")
end

-- 15) Aimed starts while a missing hawk is still on the shared cooldown
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.HAWK, 0, 0) -- one hawk; shared CD until 6
  state.gcdUntil = 0
  state.castingUntil = 0
  state.lastCast[S.AIMED] = nil
  local sug = Priority.evaluate(state, 4.5)
  assert_eq(sug.key, S.AIMED, "aimed starts while the missing hawk is still cooling")
  assert_eq(sug.ready, true, "aimed is press-now before the hawk cooldown ends")
  sug = Priority.evaluate(state, 6)
  assert_eq(sug.key, S.HAWK, "hawk is the press once the shared cooldown ends")
  assert_eq(sug.ready, true, "missing hawk is press-now")
end

-- Hawk arrival delay variants in rhythm (0s and 1s) via Hawks tracker
do
  for _, delay in ipairs({ 0, 1 }) do
    local tracker = Hawks.new({ lifetime = 18 })
    local state = fresh()
    Priority.applyCast(state, S.STING, 0, 0)
    Priority.applyCast(state, S.MARK, 0, 0)
    state.debuffs.boss.sting = 999 -- don't let sting refresh steal the shared tick
    local now = 2
    Hawks.onCast(tracker, now, 18)
    Hawks.onTotemChanged(tracker, now + delay, 1, nil)
    state.hawks = Hawks.snapshot(tracker, now + delay)
    state.lastShared = now
    now = now + 6
    Hawks.onCast(tracker, now, 18)
    Hawks.onTotemChanged(tracker, now + delay, 2, nil)
    state.hawks = Hawks.snapshot(tracker, now + delay)
    state.lastShared = now
    now = now + 6
    state.gcdUntil = 0
    state.castingUntil = 0
    local sug = Priority.evaluate(state, now)
    assert_eq(sug.key, S.ARCANE, "with arrival delay " .. delay .. "s, third is arcane")
  end
end

-- 16) Immune combat text drops Serpent Sting for that target
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 10, 10)
  state.gcdUntil = 0
  state.castingUntil = 0
  state.lastShared = 99
  state.lastCast[S.AIMED] = 99
  Priority.noteStingCast(state, "boss", 10)
  local answer = Priority.holdStingAnswer(state, "IMMUNE", 8, 10.2)
  assert_eq(answer, "immune", "nature immune matches the sting cast")
  assert_eq(state.debuffs.boss.sting, nil, "immune clears the sting timer")
  local sug = Priority.evaluate(state, 12)
  assert_eq(sug.key, S.HAWK, "immune target skips sting")
  state.cdm = { mark = true, sting = false }
  sug = Priority.evaluate(state, 12)
  assert_eq(sug.key, S.HAWK, "cdm down does not revive an immune sting")
  local q = Priority.queue(state, 12, 2)
  assert_eq(q[1] and q[1].key, S.HAWK, "queue skips immune sting")
  state.targetGUID = "mob2"
  state.debuffs.mob2 = { mark = 200 }
  sug = Priority.evaluate(state, 12)
  assert_eq(sug.key, S.STING, "other target still wants sting")
end

-- 17) Resist clears the timer and does not blacklist
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 10, 10)
  state.gcdUntil = 0
  state.castingUntil = 0
  state.lastShared = 99
  state.lastCast[S.AIMED] = 99
  Priority.noteStingCast(state, "boss", 10)
  local answer = Priority.holdStingAnswer(state, "RESIST", nil, 10.4)
  assert_eq(answer, "resist", "unread school still counts as this cast")
  assert_eq(state.debuffs.boss.sting, nil, "resist clears the sting timer")
  assert_eq(state.stingImmune and state.stingImmune.boss, nil, "resist does not blacklist")
  local sug = Priority.evaluate(state, 12)
  assert_eq(sug.key, S.STING, "resist suggests sting again")
end

-- 18) Combat text just before the cast, and results that are not this sting
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.holdStingAnswer(state, "IMMUNE", 8, 9.9)
  Priority.applyCast(state, S.STING, 10, 10)
  local answer = Priority.noteStingCast(state, "boss", 10)
  assert_eq(answer, "immune", "immune just before the cast still matches")
  assert_eq(Priority.stingIsImmune(state), true, "early immune sticks")

  state = fresh()
  Priority.applyCast(state, S.STING, 10, 10)
  Priority.noteStingCast(state, "boss", 10)
  answer = Priority.holdStingAnswer(state, "IMMUNE", 1, 10.2)
  assert_eq(answer, nil, "physical immune is not serpent sting")
  assert_eq(state.debuffs.boss.sting ~= nil, true, "physical immune keeps the timer")
  answer = Priority.holdStingAnswer(state, "IMMUNE", 8, 12)
  assert_eq(answer, nil, "immune after the window is ignored")
  assert_eq(Priority.stingIsImmune(state), false, "late immune does not blacklist")
end

-- 19) Aimed starts on the GCD even if Serpent Sting ends during the cast
do
  local state = fresh()
  Priority.applyCast(state, S.STING, 0, 0) -- exp 15
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.HAWK, 0, 0)  -- exp 18
  Priority.applyCast(state, S.HAWK, 6, 6)  -- exp 24
  state.gcdUntil = 13.2
  state.castingUntil = 0
  state.lastShared = 10 -- arcane/hawk CD until 16
  state.lastCast[S.AIMED] = nil
  local sug = Priority.evaluate(state, 12.5)
  assert_eq(sug.key, S.AIMED, "aimed starts on the gcd while sting is still up")
  local q = Priority.queue(state, 12.5, 2)
  assert_eq(q[1] and q[1].key, S.AIMED, "queue starts with aimed while sting ticks")
end

-- 20) Aimed starts when it comes ready, even if a hawk press follows
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 0, 0)
  state.debuffs.boss.sting = 999
  Priority.applyCast(state, S.HAWK, 0, 0) -- exp 18, press at 17
  Priority.applyCast(state, S.HAWK, 6, 6) -- exp 24
  state.gcdUntil = 0
  state.castingUntil = 0
  state.lastShared = 12 -- shared CD until 18, after the hawk press
  state.lastCast[S.AIMED] = 8 -- ready at 14
  local sug = Priority.evaluate(state, 12)
  assert_eq(sug.key, S.AIMED, "aimed is next once its cooldown ends")
  state.lastCast[S.AIMED] = 10 -- ready at 16, still before the hawk press at 17
  sug = Priority.evaluate(state, 12)
  assert_eq(sug.key, S.AIMED, "aimed stays next when it comes ready before the hawk press")
  local q = Priority.queue(state, 12, 2)
  assert_eq(q[1] and q[1].key, S.AIMED, "queue starts with aimed, not the later hawk")
end

-- 21) The next two icons are still the suggestion after you press the first
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 0, 0)
  state.debuffs.boss.sting = 999
  Priority.applyCast(state, S.HAWK, 0, 0) -- exp 18, press at 17
  Priority.applyCast(state, S.HAWK, 6, 6) -- exp 24
  state.gcdUntil = 0
  state.castingUntil = 0
  state.lastShared = nil
  state.lastCast[S.AIMED] = nil
  local now = 10
  -- Hawks have 8s and 14s left. Arcane fits, then Aimed. After Aimed lands the older hawk is under 5.4s.
  local q = Priority.queue(state, now, 2)
  assert_eq(q[1] and q[1].key, S.ARCANE, "plan 1 arcane")
  assert_eq(q[2] and q[2].key, S.AIMED, "plan 2 aimed")
  assert_eq(q[3] and q[3].key, S.HAWK, "plan 3 hawk once a hawk is under 5.4s")
  local sim = Priority.copyTable(state)
  local t = now
  for i = 1, 2 do
    local castAt = math.max(t, q[i].readyAt)
    if q[i].expiring and q[i].expiresIn and q[i].expiresIn > 0 then
      castAt = math.max(castAt, t + q[i].expiresIn)
    end
    Priority.applyCast(sim, q[i].key, castAt, castAt)
    local tm = sim.timings
    if q[i].key == S.AIMED then
      t = castAt + (tm.aimed_cast or 2)
    else
      t = castAt + (tm.gcd or 1.5)
    end
    sim.castingKey = nil
    sim.castingUntil = t
    local live = Priority.evaluate(sim, t)
    assert_eq(live and live.key, q[i + 1] and q[i + 1].key, "after cast " .. i .. " the next icon is still next")
  end
end

-- 22) While Aimed is casting, the queue is the plan after it lands
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.HAWK, 0, 0)
  Priority.applyCast(state, S.HAWK, 6, 6)
  state.debuffs.boss.sting = 999
  state.lastCast[S.AIMED] = 10
  state.castingKey = S.AIMED
  state.castingUntil = 12
  state.gcdUntil = 11.5
  state.lastShared = 6
  local sug = Priority.evaluate(state, 10.5)
  local q = Priority.queue(state, 10.5, 2)
  assert_eq(q[1] and q[1].key, sug and sug.key, "queue follows the post-aimed icon")
end

-- 23) Talent points pick Marksmanship only when it is strictly ahead
do
  assert_eq(Priority.specFromPoints(5, 41, 5), "mm", "5/41/5 is marksmanship")
  assert_eq(Priority.specFromPoints(0, 31, 20), "mm", "most points in marksmanship")
  assert_eq(Priority.specFromPoints(31, 20, 0), "bm", "most points in beast mastery")
  assert_eq(Priority.specFromPoints(0, 0, 31), "bm", "survival keeps the bm rotation")
  assert_eq(Priority.specFromPoints(21, 21, 0), "bm", "tie stays on bm")
  assert_eq(Priority.specFromPoints(0, 0, 0), "bm", "no points stays on bm")
  assert_eq(Priority.specFromPoints(nil, 31, 0), nil, "unreadable trees stay unset")
end

local function marksman()
  local state = fresh()
  state.spec = "mm"
  state.hasSniper = true
  return state
end

-- 24) Marksmanship plan is Sting, Arcane, Aimed — no hawk
do
  local state = marksman()
  Priority.applyCast(state, S.MARK, -1, -1)
  state.gcdUntil = 0
  state.castingUntil = 0
  state.castingKey = nil
  local q = Priority.queue(state, 0, 2)
  assert_eq(q[1] and q[1].key, S.STING, "mm plan starts with sting")
  assert_eq(q[2] and q[2].key, S.ARCANE, "mm arcane comes before aimed")
  assert_eq(q[3] and q[3].key, S.AIMED, "mm aimed comes after arcane")
  assert_eq(q[1].key ~= S.HAWK and q[2].key ~= S.HAWK, true, "mm plan has no hawk")
end

-- 25) Aimed waits when Arcane comes back before the Aimed cast would finish.
-- If Arcane stays down for the whole cast, Aimed still starts.
do
  local state = marksman()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 0, 0)
  state.debuffs.boss.sting = 999
  state.gcdUntil = 0
  state.castingUntil = 0
  state.castingKey = nil
  state.lastCast[S.ARCANE] = 0 -- ready at 6
  state.hasSniper = false
  local sug = Priority.evaluate(state, 0)
  assert_eq(sug.key, S.AIMED, "mm aimed while arcane cd outlasts the cast")
  sug = Priority.evaluate(state, 4.5) -- arcane at 6, aimed would finish at 6.5
  assert_eq(sug.key, S.ARCANE, "mm aimed waits when arcane returns during the cast")
  assert_eq(sug.ready, false, "arcane is not press-now yet")
  state.lastCast[S.ARCANE] = 0
  sug = Priority.evaluate(state, 6)
  assert_eq(sug.key, S.ARCANE, "arcane is the press once it is ready")
  assert_eq(sug.ready, true, "arcane is press-now")
end

-- 25b) Beast Mastery also waits for a close Arcane Shot
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.HAWK, 0, 0)
  Priority.applyCast(state, S.HAWK, 6, 6)
  state.debuffs.boss.sting = 999
  state.gcdUntil = 0
  state.castingUntil = 0
  state.lastShared = 6 -- arcane ready at 12
  state.lastCast[S.AIMED] = nil
  -- t=11.5, hawks have 6.5s and 12.5s, outside the 5.4s window. Arcane in 0.5s.
  local sug = Priority.evaluate(state, 11.5)
  assert_eq(sug.key, S.ARCANE, "bm aimed waits when arcane returns during the cast")
  assert_eq(sug.ready, false, "bm arcane is not press-now yet")
  state.lastShared = 6
  sug = Priority.evaluate(state, 9) -- arcane in 3s, aimed cast ends at 11
  assert_eq(sug.key, S.AIMED, "bm aimed starts when arcane stays down for the cast")
  assert_eq(sug.ready, true, "bm aimed is press-now")
end

-- 26) Sniper starts as soon as it is ready when Mark, Sting, Arcane, and Aimed
-- cannot be pressed now. A higher shot that comes back during the cast does not
-- hold it.
do
  local state = marksman()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 0, 0)
  state.debuffs.boss.sting = 999
  state.gcdUntil = 0
  state.castingUntil = 0
  state.castingKey = nil
  state.lastCast[S.ARCANE] = 0 -- ready at 6
  state.lastCast[S.AIMED] = 0 -- ready at 6
  local sug = Priority.evaluate(state, 0)
  assert_eq(sug.key, S.SNIPER, "sniper starts while arcane and aimed cool")
  local q = Priority.queue(state, 0, 2)
  assert_eq(q[1] and q[1].key, S.SNIPER, "plan starts with sniper")
  assert_eq(q[2] and q[2].key, S.ARCANE, "arcane follows the sniper cast")
  sug = Priority.evaluate(state, 2.5) -- finishes at 6.5, after arcane at 6
  assert_eq(sug.key, S.SNIPER, "sniper does not wait for arcane to come back")
  assert_eq(sug.ready, true, "sniper is press-now while arcane is still cooling")
  sug = Priority.evaluate(state, 6)
  assert_eq(sug.key, S.ARCANE, "arcane beats sniper when arcane is ready")
  state.lastCast[S.AIMED] = nil
  sug = Priority.evaluate(state, 0)
  assert_eq(sug.key, S.AIMED, "aimed beats sniper when aimed is ready")
  state.hasSniper = false
  state.lastCast[S.AIMED] = 0
  sug = Priority.evaluate(state, 1)
  assert_eq(sug.key, S.ARCANE, "mm without sniper waits on arcane")
end

-- 27) Sniper starts while Sting is still ticking; a dropped Sting comes first
do
  local state = marksman()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 0, 0)
  state.debuffs.boss.sting = 13 -- 3s left at t=10
  state.gcdUntil = 0
  state.castingUntil = 0
  state.castingKey = nil
  state.lastCast[S.ARCANE] = 10
  state.lastCast[S.AIMED] = 10
  local sug = Priority.evaluate(state, 10)
  assert_eq(sug.key, S.SNIPER, "mm sniper starts while sting is still up")
  assert_eq(sug.ready, true, "mm sniper is press-now while sting ticks")
  state.debuffs.boss.sting = nil
  sug = Priority.evaluate(state, 10)
  assert_eq(sug.key, S.STING, "mm sting beats sniper once the dot is down")
  assert_eq(sug.ready, true, "mm sting is press-now when missing")
end

-- 28) The cooldown row is only Rapid Fire and Elune's Light
do
  local function keysOf(row)
    local out = {}
    for i = 1, #row do out[row[i].key] = true end
    return out
  end
  for _, state in ipairs({ fresh(), marksman() }) do
    local row = Priority.cooldownRow(state, 0)
    local keys = keysOf(row)
    assert_eq(row[1] and row[1].key, S.RAPID_FIRE, "cooldown row leads with rapid fire")
    assert_eq(row[2] and row[2].key, S.ELUNES_LIGHT, "elune's light sits beside rapid fire")
    assert_eq(row[3], nil, "cooldown row has nothing else")
    assert_eq(keys[S.AIMED], nil, "aimed is not on the cooldown row")
    assert_eq(keys[S.MULTI], nil, "multi is not on the cooldown row")
    assert_eq(keys[S.BESTIAL_WRATH], nil, "bestial wrath is not on the cooldown row")
  end
  local hidden = fresh()
  hidden.hasElunesLight = false
  local row = Priority.cooldownRow(hidden, 0)
  assert_eq(row[1] and row[1].key, S.RAPID_FIRE, "unknown elune leaves rapid fire")
  assert_eq(row[2], nil, "unknown elune is hidden")
end

-- 29) Essential alerts override the cast timer until a later press
do
  local state = fresh()
  state.lastCast[S.RAPID_FIRE] = 0
  state.cdAlert = { rapid_fire = { readyAt = 4.5, at = 0 } }
  local row = Priority.cooldownRow(state, 2)
  assert_eq(row[1].readyAt, 4.5, "essential alert sets the rapid fire cooldown")
  assert_eq(row[1].ready, false, "alerted rapid fire is still cooling")
  state.cdAlert = { rapid_fire = { readyAt = 4.5, at = 4.5 } }
  row = Priority.cooldownRow(state, 5)
  assert_eq(row[1].ready, true, "essential ready alert beats the cast timer")
  state.lastCast[S.RAPID_FIRE] = 5
  state.cdAlert = { rapid_fire = { readyAt = 4.5, at = 0 } }
  row = Priority.cooldownRow(state, 5)
  assert_eq(row[1].readyAt, 305, "a later rapid fire cast starts a new cooldown")
end

-- 30) Aimed Shot and Multi-Shot share a cooldown. Either press locks both.
do
  local state = marksman()
  state.lastCast[S.MULTI] = 0
  assert_eq(Priority.isReady(state, S.AIMED, 2), false, "multi press puts aimed on cooldown")
  assert_eq(Priority.isReady(state, S.MULTI, 2), false, "multi press puts multi on cooldown")
  assert_eq(Priority.isReady(state, S.AIMED, 9.9), false, "both still wait out multi's cooldown")
  assert_eq(Priority.isReady(state, S.MULTI, 10), true, "both ready when multi's cooldown ends")

  state.lastCast[S.MULTI] = nil
  state.lastCast[S.AIMED] = 0
  assert_eq(Priority.isReady(state, S.AIMED, 5.9), false, "aimed press locks aimed")
  assert_eq(Priority.isReady(state, S.MULTI, 5.9), false, "aimed press locks multi")
  assert_eq(Priority.isReady(state, S.MULTI, 6), true, "multi follows aimed's cooldown")
  state.cdAlert = { aimed = { readyAt = 4.5, at = 0 } }
  assert_eq(Priority.isReady(state, S.AIMED, 4.4), false, "aimed alert holds both")
  assert_eq(Priority.isReady(state, S.MULTI, 4.5), true, "aimed alert releases both")

  state.cdAlert = nil
  state.lastCast[S.MULTI] = 4
  assert_eq(Priority.isReady(state, S.AIMED, 13.9), false, "a later multi press extends both")
  assert_eq(Priority.isReady(state, S.MULTI, 14), true, "multi is ready after its own press")

  state.cdAlert = { aimed = { readyAt = 4.5, at = 0 } }
  assert_eq(Priority.isReady(state, S.AIMED, 13.9), false, "an older aimed alert does not clear the multi press")

  state.lastCast[S.AIMED] = 0
  state.lastCast[S.MULTI] = 2
  state.cdAlert = { multi = { readyAt = 4, at = 2 } }
  assert_eq(Priority.isReady(state, S.AIMED, 5.9), false, "a short multi alert cannot end aimed's lockout")
  assert_eq(Priority.isReady(state, S.MULTI, 6), true, "aimed's lockout still releases both")

  state = marksman()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 0, 0)
  state.gcdUntil = 0
  state.castingUntil = 0
  state.castingKey = nil
  state.lastCast[S.MULTI] = 0
  local sug = Priority.evaluate(state, 2)
  assert_eq(sug and sug.key == S.AIMED and sug.ready == true, false, "multi cooldown keeps aimed from being the press")
end

-- 21) A cast whose tracked bar stays down is immune for that target
do
  local state = fresh()
  state.hasHostileTarget = true
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 1.5, 1.5)
  state.cdm = { mark = false, sting = false }
  Priority.noteDebuffCast(state, S.MARK, "boss", 0)
  Priority.noteDebuffCast(state, S.STING, "boss", 1.5)
  state.gcdUntil = 0
  state.castingUntil = 0
  local sug = Priority.evaluate(state, 1.6)
  assert_eq(sug.key ~= S.MARK and sug.key ~= S.STING, true, "open bar watch does not ask again yet")
  assert_eq(Priority.resolveDebuffBars(state, 1.6), nil, "bar still has time to appear")
  assert_eq(Priority.resolveDebuffBars(state, 2), S.MARK, "mark bar never showed")
  assert_eq(Priority.resolveDebuffBars(state, 3.5), S.STING, "sting bar never showed")
  assert_eq(Priority.stingIsImmune(state), true, "sting stays off this target")
  assert_eq(Priority.markIsImmune(state), true, "mark stays off this target")
  sug = Priority.evaluate(state, 4)
  assert_eq(sug.key ~= S.MARK and sug.key ~= S.STING, true, "immune mark and sting are skipped")
  state.cdm.sting = true
  Priority.noteDebuffCast(state, S.STING, "mob2", 5)
  state.targetGUID = "mob2"
  state.debuffs.mob2 = {}
  assert_eq(Priority.resolveDebuffBars(state, 5.2), nil, "a bar that lights is not immune")
  assert_eq(Priority.stingIsImmune(state), false, "other target is not immune")
  state = fresh()
  state.cdm = { sting = false }
  Priority.noteDebuffCast(state, S.STING, "boss", 10)
  Priority.noteStingCast(state, "boss", 10)
  Priority.holdStingAnswer(state, "RESIST", nil, 10.2)
  assert_eq(state.debuffWatch and state.debuffWatch[S.STING], nil, "resist closes the bar watch")
  assert_eq(Priority.resolveDebuffBars(state, 13), nil, "a resist does not become immunity")
  assert_eq(Priority.stingIsImmune(state), false, "resist leaves sting available")
end

assert_eq(Data.KeyFromSpellID(2643), S.MULTI, "multi rank 1")
assert_eq(Data.KeyFromSpellID(25294), S.MULTI, "multi rank 5")
assert_eq(Data.NameMatches("Multi-Shot", S.MULTI), true, "multi name")
assert_eq(Data.CooldownSeconds(25294, {}), 10, "multi default cooldown")
assert_eq(Data.CooldownSeconds(25294, { multi_cd = 8 }), 8, "multi learned cooldown")

assert_eq(Data.CooldownFromTooltip("Instant\n6 sec cooldown\nAn instant shot."), 6, "arcane tooltip cooldown")
assert_eq(Data.CooldownFromTooltip("4.5 sec cooldown"), 4.5, "talent-reduced arcane cooldown")
assert_eq(Data.CooldownFromTooltip("1.5 sec global cooldown\n6 sec cooldown"), 6, "global cooldown line is ignored")
assert_eq(Data.CooldownFromTooltip("5 min cooldown"), 300, "rapid fire minute cooldown")
assert_eq(Data.CooldownFromTooltip("2 min cooldown"), 120, "bestial wrath minute cooldown")
assert_eq(Data.CooldownFromTooltip("Summons a hawk for 18 sec."), nil, "duration text is not a cooldown")
assert_eq(Data.CooldownSeconds(14287, { arcane_cd = 4.5 }), 4.5, "arcane uses the learned tooltip cooldown")
assert_eq(Data.CooldownSeconds(14287, {}), 6, "arcane falls back to the default")
assert_eq(Data.CooldownSeconds(3045, {}), 300, "rapid fire default is five minutes")

local TestMode = ns.TestMode
local entry = TestMode.Note(nil, "OnCooldown", 100, 4.5)
local left, mode = TestMode.Remaining(entry, 100)
assert_eq(left, 4.5, "alert starts the tooltip countdown")
assert_eq(mode, "cooling", "on cooldown is cooling")
assert_eq(TestMode.FormatRemaining(left), "4.5", "short cooldown shows tenths")
left, mode = TestMode.Remaining(entry, 104.5)
assert_eq(mode, "ready", "countdown finishes at the learned duration")
entry = TestMode.Note(entry, "Available", 102, 4.5)
_, mode = TestMode.Remaining(entry, 102)
assert_eq(mode, "ready", "available alert clears the countdown")
_, mode = TestMode.Remaining(nil, 0)
assert_eq(mode, "unknown", "no alert yet is unknown")
assert_eq(TestMode.FormatRemaining(125), "2:05", "long cooldown shows minutes")
assert_eq(TestMode.FormatRemaining(nil), "?", "missing remaining is a question mark")

-- Rapid Fire is 40% attack speed. Aimed and Sniper finish sooner while it is up.
do
  local haste = Data.DEFAULTS.rapid_fire_haste
  local aimed = Data.DEFAULTS.aimed_cast / (1 + haste)
  local sniper = Data.DEFAULTS.sniper_cast / (1 + haste)
  local up = { timings = Data.DEFAULTS, rapidFireUntil = 100 }
  assert_near(Priority.castLength(up, S.AIMED, 0), aimed, "rapid fire shortens aimed to 2 / 1.4")
  assert_near(Priority.castLength(up, S.SNIPER, 0), sniper, "rapid fire shortens sniper to 4 / 1.4")
  assert_eq(Priority.castLength(up, S.ARCANE, 0), nil, "instants stay instant under rapid fire")
  local down = { timings = Data.DEFAULTS, rapidFireUntil = 0 }
  assert_eq(Priority.castLength(down, S.AIMED, 0), Data.DEFAULTS.aimed_cast, "aimed is full length after rapid fire")

  local partial = { timings = Data.DEFAULTS, rapidFireUntil = 0.5 }
  local done = 0.5 * (1 + haste)
  local expect = 0.5 + (Data.DEFAULTS.aimed_cast - done)
  assert_near(Priority.castLength(partial, S.AIMED, 0), expect, "haste only covers the buff that is left")

  -- Same window as the GCD-vs-sting case. Aimed starts on the GCD while sting is still up.
  local state = fresh()
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.HAWK, 0, 0)
  Priority.applyCast(state, S.HAWK, 6, 6)
  state.gcdUntil = 13.2
  state.castingUntil = 0
  state.lastShared = 10
  state.lastCast[S.AIMED] = nil
  state.rapidFireUntil = 30
  local sug = Priority.evaluate(state, 12.5)
  assert_eq(sug.key, S.AIMED, "aimed starts while sting is still up under rapid fire")
end

-- Marksmanship: Sniper starts while Sting is still outside the refresh window.
do
  local state = marksman()
  Priority.applyCast(state, S.MARK, 0, 0)
  Priority.applyCast(state, S.STING, 0, 0)
  state.debuffs.boss.sting = 14.5
  state.gcdUntil = 0
  state.castingUntil = 0
  state.castingKey = nil
  state.lastCast[S.ARCANE] = 10
  state.lastCast[S.AIMED] = 10
  state.lastCast[S.SNIPER] = nil
  local sug = Priority.evaluate(state, 11)
  assert_eq(sug.key, S.SNIPER, "sniper starts while sting is still ticking")
end

-- Serpent Sting tracking toggle -----------------------------------------
do
  local state = fresh()
  Priority.applyCast(state, S.MARK, -1, -1)
  state.gcdUntil = 0
  state.castingUntil = 0
  state.trackSting = false
  local sug = Priority.evaluate(state, 0)
  assert_eq(sug and sug.key ~= S.STING, true, "trackSting off: opener skips sting")
  -- Sting down must not block Aimed either.
  Priority.applyCast(state, S.HAWK, 0, 0)
  Priority.applyCast(state, S.ARCANE, 0, 0)
  state.lastShared = 0
  state.gcdUntil = 1.5
  sug = Priority.evaluate(state, 1.5)
  assert_eq(sug and sug.key, S.AIMED, "trackSting off: Aimed is not sting-blocked")
  state.trackSting = true
  state.debuffs.boss.sting = nil
  state.lastCast[S.AIMED] = 1.5
  state.gcdUntil = 3
  sug = Priority.evaluate(state, 3)
  assert_eq(sug and sug.key, S.STING, "trackSting on: sting returns when missing")
end

-- Marksmanship with Serpent Sting toggled off still weaves Arcane / Aimed.
-- Stale Essential Cooldown alerts must not hide those shots and leave only Sniper.
do
  local state = marksman()
  Priority.applyCast(state, S.MARK, -1, -1)
  state.gcdUntil = 0
  state.castingUntil = 0
  state.castingKey = nil
  state.trackSting = false
  state.debuffs.boss.sting = nil
  state.range = {
    band = "ranged",
    shoot = true,
    inRange = {
      [S.MARK] = true, [S.STING] = true, [S.ARCANE] = true, [S.AIMED] = true, [S.SNIPER] = true,
    },
  }
  local sug = Priority.evaluate(state, 0)
  assert_eq(sug and sug.key, S.ARCANE, "mm trackSting off: Arcane before Sniper when ready")
  state.cdAlert = {
    [S.ARCANE] = { at = 0, readyAt = 9999 },
    [S.AIMED] = { at = 0, readyAt = 9999 },
  }
  sug = Priority.evaluate(state, 10)
  assert_eq(sug and sug.key, S.ARCANE, "mm trackSting off: stale alerts do not force Sniper")
  assert_eq(sug and sug.key ~= S.SNIPER, true, "mm trackSting off: Sniper is not the only press")
  -- Available left behind while cast clocks still cool must not block Sniper.
  state.cdAlert = {
    [S.ARCANE] = { at = 1, readyAt = 1 },
    [S.AIMED] = { at = 1, readyAt = 1 },
  }
  state.lastCast[S.ARCANE] = 0 -- ready at 6
  state.lastCast[S.AIMED] = 0  -- ready at 6
  state.gcdUntil = 0
  sug = Priority.evaluate(state, 1) -- Sniper finishes at 5, before 6
  assert_eq(sug and sug.key, S.SNIPER, "mm Available alert does not block Sniper filler")
  assert_eq(sug and sug.ready, true, "mm Sniper is press-now during that window")
  -- Aimed-only Available while both cast clocks cool still allows Sniper.
  state.cdAlert = { [S.AIMED] = { at = 1, readyAt = 1 } }
  sug = Priority.evaluate(state, 1)
  assert_eq(sug and sug.key, S.SNIPER, "mm Aimed Available alone does not beat Sniper filler")
  -- Clear cast stamps so later checks are about range, not leftover CDs.
  state.lastCast[S.ARCANE] = nil
  state.lastCast[S.AIMED] = nil
  -- True melee (Auto Shot false): Sniper must not pretend to be in range.
  state.cdAlert = nil
  state.range = {
    band = "melee",
    shoot = false,
    melee = true,
    inRange = {
      [S.MARK] = true, [S.STING] = false, [S.ARCANE] = false, [S.AIMED] = false, [S.SNIPER] = true,
    },
  }
  sug = Priority.evaluate(state, 0)
  assert_eq(sug and sug.key ~= S.SNIPER, true, "mm trackSting off: Sniper stays off in true melee")
  -- Big hitbox: Auto Shot still works while melee also reports true — no red wash.
  state.range = {
    band = "ranged",
    shoot = true,
    melee = true,
    inRange = {
      [S.MARK] = true, [S.STING] = true, [S.ARCANE] = true, [S.AIMED] = true, [S.SNIPER] = true,
    },
  }
  sug = Priority.evaluate(state, 0)
  assert_eq(sug and sug.key, S.ARCANE, "mm big hitbox: Arcane while Auto Shot works")
  assert_eq(sug and sug.outOfRange, false, "mm big hitbox: no red wash while Auto Shot works")
end

-- Past Auto Shot range: ready Arcane (OOR) beats Sniper still cooling in range.
-- Cast-time shot cooldowns start when the cast lands, not when it begins.
do
  local state = marksman()
  local start = 10
  local sniperLand = start + (Data.DEFAULTS.sniper_cast or 4)
  Priority.applyCast(state, S.SNIPER, start, start)
  assert_eq(state.lastCast[S.SNIPER], sniperLand, "sniper CD stamps at cast end")
  local sniperCd = Data.DEFAULTS.sniper_cd or 15
  assert_eq(Priority.spellCooldownReadyAt(state, S.SNIPER, sniperLand), sniperLand + sniperCd,
    "sniper readyAt is 15s after land")
  assert_eq(Priority.isReady(state, S.SNIPER, sniperLand + sniperCd - 1), false,
    "sniper still cooling one second before land+cd")
  assert_eq(Priority.isReady(state, S.SNIPER, sniperLand + sniperCd), true,
    "sniper ready at land+cd")

  state = marksman()
  local aimedLand = start + (Data.DEFAULTS.aimed_cast or 2)
  Priority.applyCast(state, S.AIMED, start, start)
  assert_eq(state.lastCast[S.AIMED], aimedLand, "aimed CD stamps at cast end")
  local aimedCd = Data.DEFAULTS.aimed_cd or 6
  assert_eq(Priority.spellCooldownReadyAt(state, S.AIMED, aimedLand), aimedLand + aimedCd,
    "aimed readyAt is cd after land")
  assert_eq(Priority.isReady(state, S.AIMED, aimedLand + aimedCd - 1), false,
    "aimed still cooling one second before land+cd")
  assert_eq(Priority.isReady(state, S.AIMED, aimedLand + aimedCd), true,
    "aimed ready at land+cd")
end

-- Mid-CD Available must not make Sniper look press-now either.
do
  local state = marksman()
  Priority.applyCast(state, S.MARK, -1, -1)
  state.debuffs.boss.sting = 999
  state.gcdUntil = 0
  state.castingUntil = 0
  state.castingKey = nil
  state.range = {
    band = "far",
    shoot = false,
    inRange = {
      [S.MARK] = false, [S.STING] = false, [S.ARCANE] = false, [S.AIMED] = false, [S.SNIPER] = true,
    },
  }
  state.lastCast[S.SNIPER] = 0 -- ready at 15
  local sug = Priority.evaluate(state, 5) -- 10s left on Sniper; Arcane ready but OOR
  assert_eq(sug and sug.key, S.ARCANE, "mm far: ready Arcane beats cooling Sniper")
  assert_eq(sug and sug.outOfRange, true, "mm far: Arcane is marked out of range")
  assert_eq(sug and sug.ready, false, "mm far: Arcane is not press-now while OOR")

  state.lastCast[S.SNIPER] = nil
  sug = Priority.evaluate(state, 0)
  assert_eq(sug and sug.key, S.SNIPER, "mm far: ready Sniper still wins in its window")
  assert_eq(sug and sug.ready, true, "mm far: Sniper is press-now when ready")
  assert_eq(sug and sug.outOfRange, false, "mm far: Sniper stays in range past Auto Shot")

  state.lastCast[S.SNIPER] = 0
  state.cdAlert = { [S.SNIPER] = { at = 2, readyAt = 2 } }
  assert_eq(Priority.isReady(state, S.SNIPER, 5), false, "mm Sniper Available mid-CD keeps the cast clock")
end

-- Sniper Shot's range buff: next 3 shots reach 45 yd for 10s. Past Auto Shot,
-- Arcane is usable only while that buff still covers the press.
do
  local state = marksman()
  Priority.applyCast(state, S.MARK, -1, -1)
  state.debuffs.boss.sting = 999
  state.gcdUntil = 0
  state.castingUntil = 0
  state.castingKey = nil
  state.range = {
    band = "far",
    shoot = false,
    inRange = {
      [S.MARK] = false, [S.STING] = false, [S.ARCANE] = false, [S.AIMED] = false, [S.SNIPER] = true,
    },
  }
  local sug = Priority.evaluate(state, 0)
  assert_eq(sug and sug.key, S.SNIPER, "mm far without buff: Sniper, not Arcane")

  state.sniperRangeUntil = 10
  state.sniperRangeCharges = 3
  sug = Priority.evaluate(state, 0)
  assert_eq(sug and sug.key, S.ARCANE, "mm far with buff: Arcane reaches 45 yd")
  assert_eq(sug and sug.outOfRange, false, "mm far with buff: Arcane is not washed")
  assert_eq(sug and sug.ready, true, "mm far with buff: Arcane is press-now")

  -- Instant Arcane: skip it if the buff dies before the GCD lets it go off.
  state.gcdUntil = 1.2
  state.sniperRangeUntil = 1.0
  sug = Priority.evaluate(state, 0)
  assert_eq(sug and sug.key ~= S.ARCANE, true, "mm far: no Arcane if the buff expires before the GCD")

  -- Aimed is a 2s cast; 1.5s left on the buff is not enough.
  state.gcdUntil = 0
  state.sniperRangeUntil = 1.5
  state.lastCast[S.ARCANE] = 0 -- Arcane on CD; Aimed would otherwise be next
  sug = Priority.evaluate(state, 0)
  assert_eq(sug and sug.key ~= S.AIMED, true, "mm far: no Aimed if the buff expires mid-cast")

  state.sniperRangeUntil = 10
  state.sniperRangeCharges = 0
  sug = Priority.evaluate(state, 0)
  assert_eq(sug and sug.key, S.SNIPER, "mm far: spent charges drop the 45 yd window")
end

-- Serpent Sting duration bar ---------------------------------------------
do
  local state = fresh()
  assert_eq(Priority.stingDurationBar(state, 0), nil, "duration bar hidden before sting is cast")

  Priority.applyCast(state, S.STING, 0, 0)
  local bar = Priority.stingDurationBar(state, 0)
  assert_eq(bar ~= nil, true, "duration bar shows after the sting cast")
  assert_near(bar.remaining, 15, "duration bar starts at the 15s sting duration")
  assert_near(bar.fraction, 1, "duration bar is full on apply")
  assert_eq(bar.expiring, false, "fresh sting is not in the refresh window")
  assert_eq(bar.unknown, false, "cast timer gives a known remaining time")

  bar = Priority.stingDurationBar(state, 10)
  assert_near(bar.remaining, 5, "duration bar counts down with the cast timer")
  assert_near(bar.fraction, 5 / 15, "duration bar fill follows remaining / duration")
  assert_eq(bar.expiring, false, "5s left is still outside the refresh window")

  bar = Priority.stingDurationBar(state, 13.5)
  assert_near(bar.remaining, 1.5, "duration bar keeps counting inside the refresh window")
  assert_eq(bar.expiring, true, "duration bar turns amber in the last ~2 seconds")

  assert_eq(Priority.stingDurationBar(state, 15), nil, "duration bar hides when the cast timer ends")
  assert_eq(Priority.stingDurationBar(state, 16), nil, "duration bar stays hidden after expiry")

  Priority.applyCast(state, S.STING, 20, 20)
  state.cdm = { sting = false }
  assert_eq(Priority.stingDurationBar(state, 21), nil, "tracked bar down hides the duration bar early")

  state.cdm = { sting = true }
  state.debuffs.boss.sting = nil
  bar = Priority.stingDurationBar(state, 21)
  assert_eq(bar ~= nil, true, "tracked bar up with no cast timer still shows a bar")
  assert_eq(bar.unknown, true, "no cast timer means remaining duration is unknown")
  assert_eq(bar.remaining, nil, "unknown duration has no countdown number")

  state.trackSting = false
  assert_eq(Priority.stingDurationBar(state, 21), nil, "sting tracking off hides the duration bar")
  state.trackSting = true

  state.fury = true
  assert_eq(Priority.stingDurationBar(state, 21), nil, "fury plan has no serpent sting duration bar")
  state.fury = false

  Priority.noteStingCast(state, "boss", 21)
  Priority.applyStingAnswer(state, "IMMUNE", 8, 21.2)
  assert_eq(Priority.stingDurationBar(state, 21.3), nil, "immune target hides the duration bar")
end

if failed > 0 then
  print(failed .. " failures")
  os.exit(1)
else
  print("all priority tests passed")
end
