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

local function fresh(guid)
  return {
    targetGUID = guid or "boss",
    lastCast = {},
    lastShared = 0,
    gcdUntil = 0,
    castingUntil = 0,
    debuffs = {},
    hawks = {},
    timings = {},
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
  if sug.key == S.AIMED then
    nextTime = castAt + (t.aimed_cast or Data.DEFAULTS.aimed_cast)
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
  assert_eq(order[6], S.ARCANE, "opener 6 arcane")
end

-- 2) Shared slot rhythm for a minute, no flicker at 18s
do
  local state = fresh()
  -- Apply mark+sting first
  Priority.applyCast(state, S.STING, 0, 0)
  Priority.applyCast(state, S.MARK, 1.5, 1.5)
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
  -- First three shared presses: hawk, hawk, arcane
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
  state.lastShared = 0
  state.gcdUntil = 0
  state.castingUntil = 0
  -- Re-sting may be needed at 14; clear sting to isolate
  state.debuffs.boss.sting = now + 100
  state.debuffs.boss.mark = now + 100
  sug = Priority.evaluate(state, now)
  assert_eq(sug.key, S.HAWK, "after off-rhythm arcane, hawk next")
end

-- 5) Sting not re-suggested until timer ends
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
  now = 16 -- sting expires at 15
  state.debuffs.boss.sting = 15
  state.lastShared = 8
  state.gcdUntil = 0
  sug = Priority.evaluate(state, now)
  assert_eq(sug.key, S.STING, "sting suggested after expiry")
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
  state.lastShared = 0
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

-- Hawk arrival delay variants in rhythm (0s and 1s) via Hawks tracker
do
  for _, delay in ipairs({ 0, 1 }) do
    local tracker = Hawks.new({ lifetime = 18 })
    local state = fresh()
    Priority.applyCast(state, S.STING, 0, 0)
    Priority.applyCast(state, S.MARK, 0, 0)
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

if failed > 0 then
  print(failed .. " failures")
  os.exit(1)
else
  print("all priority tests passed")
end
