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

assert_eq(select(2, Lab.Find("twins")), 2, "find by id")
assert_eq(Lab.Find("1").id, "flow", "find by number")
assert_eq(Lab.Step(1, -1), #Lab.MODES, "wraps backwards")
assert_eq(Lab.Step(#Lab.MODES, 1), 1, "wraps forwards")

for _, id in ipairs({ "flow", "twins", "reuse" }) do
  local left, right = Lab.Actions(id, "nameplate2", {})
  assert_eq(left.macrotext, "/ping [@nameplate2] 1", id .. " pings first")
  assert_eq(right.macrotext, "/ping [@nameplate2] 1", id .. " right-click pings first")
end
assert_eq(Lab.Actions("reuse", "nameplate1", { name = "Wolf" }).macrotext, "/cleartarget\n/targetexact Wolf", "reuse targets")
assert_eq(Lab.Actions("quiet", "nameplate3", { quiet = Lab.QUIET[1] }).macrotext, "/uninvite nameplate3", "quiet command")
assert_eq(Lab.Actions("quiet", "nameplate3", {}).type, nil, "quiet can be off")
local whisper = Lab.WhisperText("Bob Smith")
assert_eq(whisper, "/cw Bob-Smith rotlab:%t", "self whisper")
assert_eq(Lab.Actions("whisper", "nameplate1", { whisper = whisper }).macrotext, whisper, "whisper row")
assert_eq(Lab.Actions("whisper", "nameplate1", {}).type, nil, "untargeted whisper row")
assert_eq(Lab.WhisperMessage("rotlab:Defias Thug"), "Defias Thug", "whisper name")
assert_eq(Lab.WhisperMessage("rotlab:%t"), nil, "unsubstituted whisper")
assert_eq(Lab.WhisperMessage("rotlab:<no target>"), nil, "no target whisper")
assert_eq(Lab.WhisperMessage("hello"), nil, "other whisper")
local replies = { "%s is not in your party.", "Cannot find player '%s'." }
assert_eq(Lab.QuietMessage("Wolf is not in your party.", replies, "nameplate1"), "Wolf", "quiet reply")
assert_eq(Lab.QuietMessage("Cannot find player 'nameplate1'.", replies, "nameplate1"), nil, "token echo ignored")
assert_eq(Lab.KillMessage("Wolf dies, you gain 40 experience."), "Wolf", "kill name")

local look = Lab.Look({ level = 20, kind = "elite", power = 1 })
assert_eq(Lab.Look({ kind = "elite" }), nil, "look needs a level")
local looks = {}
assert_eq(Lab.LearnLook(looks, look, "Wolf"), true, "learn look")
assert_eq((Lab.LookName(looks, look)), "Wolf", "reuse look")
Lab.LearnLook(looks, look, "Bear")
local none, count = Lab.LookName(looks, look)
assert_eq(none, nil, "mixed look not reused")
assert_eq(count, 2, "mixed count")
assert_eq(Lab.LearnFight(looks, { a = true }, { Mage = true }), true, "single fight pairs")
assert_eq(Lab.LearnFight(looks, { a = true, b = true }, { Mage = true }), false, "mixed fight skipped")
local left, right = Lab.Actions("flow", "nameplate1", { name = "Wolf", spell = "Serpent Sting" })
assert_eq(left.macrotext, "/cleartarget\n/targetexact Wolf", "flow targets")
assert_eq(right.macrotext, "/cleartarget\n/targetexact Wolf\n/cast [harm,nodead] Serpent Sting", "flow stings")
left, right = Lab.Actions("twins", "nameplate1", { name = "Wolf", spell = "Serpent Sting", copy = 2 })
assert_eq(left.macrotext, "/cleartarget [dead]\n/targetexact Wolf", "twins steps")
assert_eq(right.macrotext, "/cleartarget\n/targetexact Wolf\n/targetexact Wolf\n/cast [harm,nodead] Serpent Sting", "twins picks a copy")
assert_eq(Lab.Actions("twins", "nameplate1", { name = string.rep("a", 60), copy = 8 }), nil, "macro limit")
assert_eq(Lab.Actions("nope", "nameplate1", {}), nil, "unknown test")

assert_eq(Lab.Fields("b a", "%2$s %1$s")[1], "a", "positional fields")
assert_eq(Lab.PingMessage("|A:ping_chat_attack:0:0:0:0|aAttack: |cffff0000Kobold|r", { "|A:ping_chat_attack:0:0:0:0|aAttack: %s" }), "Kobold", "ping name")
assert_eq(Lab.PingMessage("nothing", { "Attack: %s" }), nil, "other text")

local rows = { { unit = "a", name = "Wolf" }, { unit = "b", name = "Bear" }, { unit = "c", name = "Wolf" }, { unit = "d" } }
local assign, copies = Lab.Assign(rows)
assert_eq(copies.a.total, 2, "shared name counted")
assert_eq(copies.b.total, 1, "unique name")
assert_eq(copies.d, nil, "unnamed row skipped")
assert_eq(assign.a, 1, "first copy")
assert_eq(assign.c, 2, "second copy")
assign = Lab.Assign(rows, { Wolf = { [1] = "c" } })
assert_eq(assign.c, 1, "learned copy kept")
assert_eq(assign.a, 2, "other row takes the rest")

assert_eq((Lab.Judge({ name = "Wolf", hit = true, any = true })), "worked", "hit")
assert_eq((Lab.Judge({ name = "Wolf", hit = true, cast = true, sent = false })), "failed", "no cast")
assert_eq((Lab.Judge({ name = "Wolf", hit = nil, any = true })), "check", "hidden")
local v, d = Lab.Judge({ name = "Wolf", hit = false, any = true, other = 3, twin = true })
assert_eq(v, "failed", "twin miss")
assert_eq(d, "Reached row 3, another Wolf.", "twin detail")

local results = {}
Lab.Tally(results, "flow", "worked", "ok", true, "left")
assert_eq(Lab.Sides(results.flow), "left 1/0/0", "side tally")
assert_eq(results.flow.combatWorked, 1, "combat tally")
for _ = 1, 10 do Lab.Tally(results, "flow", "failed", "no", false, "ping") end
assert_eq(#results.flow.log, 8, "log capped")
assert_eq(Lab.Summary(nil), "not tried", "empty summary")

if failed > 0 then os.exit(1) end
