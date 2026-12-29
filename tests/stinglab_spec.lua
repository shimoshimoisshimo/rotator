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

assert_eq(select(2, Lab.Find("marker")), 2, "find by id")
assert_eq(Lab.Find("1").id, "control", "find by number")
assert_eq(Lab.Step(1, -1), #Lab.MODES, "wraps backwards")
assert_eq(Lab.Step(#Lab.MODES, 1), 1, "wraps forwards")

for _, m in ipairs(Lab.MODES) do
  local left, right = Lab.Actions(m.id, "nameplate1", { name = "Defias Thug" })
  assert_eq(left ~= nil and right ~= nil, true, m.id .. " has actions")
end
assert_eq(Lab.Actions("marker", "nameplate1", { marker = 3 }).marker, 3, "marker reveals first")
assert_eq(Lab.Actions("marker", "nameplate1", { name = "Wolf" }).macrotext, "/cleartarget\n/targetexact Wolf", "revealed name targets")
assert_eq(Lab.Actions("ping", "nameplate2", {}).macrotext, "/ping [@nameplate2] 1", "ping the plate")
assert_eq(select(2, Lab.Actions("ping", "nameplate2", {})).macrotext, "/point nameplate2", "emote at the plate")
assert_eq(Lab.Actions("present", nil, {}), nil, "present needs a name")

local fmt = "|Hplayer:%s|h[%s]|h sets |TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:0|t on %s."
local msg = "|Hplayer:Bob|h[Bob]|h sets |TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:0|t on Defias Thug."
local name, marker = Lab.MarkerMessage(msg, fmt)
assert_eq(name, "Defias Thug", "marker name")
assert_eq(marker, 8, "marker index")
assert_eq((Lab.MarkerMessage("nothing here", fmt)), nil, "other text")
assert_eq(Lab.Fields("b a", "%2$s %1$s")[1], "a", "positional fields")
assert_eq(Lab.PingMessage("|A:ping_chat_attack:0:0:0:0|aAttack: |cffff0000Kobold|r", { "|A:ping_chat_attack:0:0:0:0|aAttack: %s" }), "Kobold", "ping name")
assert_eq(Lab.EmoteMessage("You point at Kobold.", "", "Bob"), "Kobold", "emote text")
assert_eq(Lab.EmoteMessage("x", "Wolf", "Bob"), "Wolf", "emote target")

local mobs = {}
local wolf = { level = 20, kind = "elite", power = 1 }
local mage = { level = 21, kind = "elite", power = 0 }
assert_eq(Lab.PairFight(mobs, { wolf, wolf }, { { name = "Wolf", kind = "elite" } }), 1, "single-name fight pairs")
assert_eq(Lab.PairFight(mobs, { wolf, mage }, { { name = "Wolf", kind = "elite" }, { name = "Mage", kind = "elite" } }), 0, "ambiguous fight skipped")
Lab.Pair(mobs, "Mage", mage)
local list = { { name = "Wolf" }, { name = "Mage" }, { name = "Bear" } }
local c = Lab.Candidates(mobs, list, { level = 21, kind = "elite", power = 0 })
assert_eq(c[1].name, "Mage", "best traits first")
assert_eq(Lab.Confident(c), true, "clear match")
assert_eq(Lab.Candidates(mobs, list, mage, { skip = { Mage = true } })[1].name ~= "Mage", true, "skipped guess")
Lab.Mob(mobs, "Mage").creatureID = 5
Lab.Mob(mobs, "Wolf").creatureID = 6
assert_eq(Lab.Candidates(mobs, list, mage, { present = { Wolf = true } })[1].name, "Wolf", "absent mobs dropped")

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
