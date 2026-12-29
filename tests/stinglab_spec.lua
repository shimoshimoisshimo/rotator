#!/usr/bin/env luajit
local ns = dofile((arg[0]:match("(.+)[/\\]") or ".") .. "/harness.lua")
local Lab = ns.StingLab

local failed = 0
local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    print("FAIL: " .. msg .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")")
  else
    print("ok: " .. msg)
  end
end

assert_eq(select(2, Lab.Find("namecast")), 2, "find by id")
assert_eq(Lab.Find("1").id, "control", "find by number")
assert_eq(Lab.Step(1, -1), #Lab.MODES, "wraps backwards")
assert_eq(Lab.Step(#Lab.MODES, 1), 1, "wraps forwards")

for _, m in ipairs(Lab.MODES) do
  local left, right = Lab.Actions(m.id, "nameplate1", { name = "Defias Thug" })
  assert_eq(left ~= nil and right ~= nil and left.type ~= nil and right.type ~= nil, true, m.id .. " has actions")
end
assert_eq(Lab.Actions("namecast", nil, { name = "a,b" }), nil, "comma name rejected")
assert_eq(select(2, Lab.Actions("namecast", nil, { name = "Wolf" })).macrotext, "/cast [@Wolf] Serpent Sting", "cast by name")
assert_eq(Lab.Pick({ { name = "Wolf" } }, { { name = "Bear" } })[1].name, "Wolf", "nearby names first")
assert_eq(Lab.Pick({}, { { name = "Bear" } }, { { name = "Boar" } })[1].name, "Bear", "last fight next")
assert_eq(Lab.Pick({}, nil, { { name = "Boar" } })[1].name, "Boar", "older names last")

assert_eq((Lab.Judge(false, true)), "worked", "judge worked")
assert_eq((Lab.Judge(false, false)), "failed", "judge failed")
assert_eq((Lab.Judge(true, true)), "check", "judge already there")
assert_eq((Lab.Judge(false, nil)), "check", "judge hidden")

assert_eq((Lab.JudgeCast({ sent = false })), "failed", "no cast")
assert_eq((Lab.JudgeCast({ sent = true, sentName = "Wolf", mobName = "Wolf", targetName = "Bear" })), "worked", "cast on mob")
assert_eq((Lab.JudgeCast({ sent = true, sentName = "Bear", mobName = "Wolf", targetName = "Bear" })), "failed", "cast elsewhere")
assert_eq((Lab.JudgeCast({ sent = true, sentName = "Wolf", mobName = "Wolf", targetName = "Wolf" })), "check", "same name")
assert_eq((Lab.JudgeCast({ sent = true })), "check", "hidden cast")

assert_eq(Lab.Capture("Defias Thug dies, you gain 40 experience.", "%s dies, you gain %d experience."), "Defias Thug", "xp name")
assert_eq(Lab.Objective("Defias Thug slain: 2/8"), "Defias Thug", "objective")
assert_eq(Lab.Objective("2/8 Defias Thug slain"), "Defias Thug", "leading objective")
assert_eq(Lab.Objective("Linen Cloth: 1/4"), nil, "not a kill objective")

local list = {}
assert_eq(Lab.Remember(list, "Wolf", "meter"), true, "new name")
Lab.Remember(list, "Bear", "xp")
assert_eq(Lab.Remember(list, "Wolf", "seen"), false, "known name")
assert_eq(list[1].name, "Wolf", "newest first")
assert_eq(#list, 2, "no duplicates")

local results = {}
Lab.Tally(results, "focus", "worked", "ok", true, "left")
assert_eq(Lab.Sides(results.focus), "left 1/0/0", "side tally")
assert_eq(results.focus.combatWorked, 1, "combat tally")
assert_eq(Lab.Summary(nil), "not tried", "empty summary")

if failed > 0 then os.exit(1) end
