#!/usr/bin/env luajit
local ns = dofile((arg[0]:match("(.+)[/\\]") or ".") .. "/harness.lua")
local Hawks = ns.Hawks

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
  assert_eq(not not v, true, msg)
end

-- Arrival links hawk and restarts timer from arrival
do
  local t = Hawks.new({ lifetime = 18 })
  Hawks.onCast(t, 0, 18)
  assert_true(t.active[1].pending, "pending after cast")
  Hawks.onTotemChanged(t, 1.2, 1, nil) -- hidden combat arrival
  assert_eq(t.active[1].pending, nil, "not pending after arrival")
  assert_eq(t.active[1].totem, 1, "linked to slot 1")
  -- Expiry roughly arrival + 18
  local exp = t.active[1].exp
  assert_true(exp and math.abs(exp - (1.2 + 18)) < 0.01, "exp from arrival")
end

-- No slot change within 5s -> timer from cast
do
  local t = Hawks.new({ lifetime = 18, arrivalTimeout = 5 })
  Hawks.onCast(t, 0, 18)
  Hawks.prune(t, 5)
  assert_eq(t.active[1].pending, nil, "started after timeout")
  assert_true(math.abs(t.active[1].exp - 18) < 0.01, "exp from cast")
end

-- Later change on linked slot removes hawk
do
  local t = Hawks.new({ lifetime = 18 })
  Hawks.onCast(t, 0, 18)
  Hawks.onTotemChanged(t, 0.5, 1, nil)
  assert_true(t.active[1], "hawk present")
  Hawks.onTotemChanged(t, 3, 1, nil) -- death
  assert_eq(t.active[1], nil, "hawk removed on death")
end

-- Third cast replaces oldest; new hawk can take vacated slot
do
  local t = Hawks.new({ lifetime = 18 })
  Hawks.onCast(t, 0, 18)
  Hawks.onTotemChanged(t, 0.3, 1, nil)
  Hawks.onCast(t, 6, 18)
  Hawks.onTotemChanged(t, 6.3, 2, nil)
  assert_true(t.active[1] and t.active[2], "two hawks")
  -- Third cast replaces hawk 1 (older)
  Hawks.onCast(t, 12, 18)
  assert_true(t.active[1].pending or t.active[1].castAt == 12, "slot 1 is new cast")
  -- Old hawk leaving slot 1 (retired), then new arriving on same slot
  Hawks.onTotemChanged(t, 12.1, 1, nil) -- tentative link (was retired)
  assert_true(t.active[1].tentative or t.active[1].totem == 1, "tentative or linked")
  Hawks.onTotemChanged(t, 12.2, 1, nil) -- confirm arrival after old left
  assert_eq(t.active[1].tentative, nil, "confirmed")
  assert_eq(t.active[1].totem, 1, "on slot 1")
end

-- Readable slot contents override inference
do
  local t = Hawks.new({ lifetime = 18 })
  Hawks.onCast(t, 0, 18)
  Hawks.onTotemChanged(t, 0.5, 1, true, 0.5, 18)
  assert_eq(t.active[1].totem, 1, "readable arrival")
  assert_true(math.abs(t.active[1].exp - 18.5) < 0.01, "exact game timer")
  Hawks.onTotemChanged(t, 5, 1, false) -- readable empty
  assert_eq(t.active[1], nil, "readable empty removes hawk")
end

-- Two hawks then count
do
  local t = Hawks.new({ lifetime = 18 })
  Hawks.onCast(t, 0, 18)
  Hawks.onTotemChanged(t, 0.2, 1, nil)
  Hawks.onCast(t, 6, 18)
  Hawks.onTotemChanged(t, 6.2, 2, nil)
  assert_eq(Hawks.countUp(t, 7, 3), 2, "two hawks up")
  assert_eq(Hawks.countUp(t, 16, 3), 1, "one hawk near expiry margin")
end

if failed > 0 then
  print(failed .. " failures")
  os.exit(1)
else
  print("all hawks tests passed")
end
