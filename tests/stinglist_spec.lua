#!/usr/bin/env luajit
local ns = dofile((arg[0]:match("(.+)[/\\]") or ".") .. "/harness.lua")
local L = ns.StingList

local failed = 0
local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    print("FAIL: " .. msg .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")")
  else
    print("ok: " .. msg)
  end
end

local function mob(t)
  local info = { exists = true, hostile = true }
  for k, v in pairs(t or {}) do info[k] = v end
  return info
end

assert_eq(L.Eligible(mob({ fighting = true })), true, "fighting enemy is listed")
assert_eq(L.Eligible(mob({ target = true })), true, "target is listed")
assert_eq(L.Eligible(mob({ fighting = true, dead = true })), false, "dead enemy is skipped")
assert_eq(L.Eligible(mob({ fighting = true, tapped = true })), false, "tapped enemy is skipped")
assert_eq(L.Eligible(mob({ hostile = false, fighting = true })), false, "friendly unit is skipped")
assert_eq(L.Eligible(mob({ inRange = true }), false), false, "idle enemy skipped by default rule")
assert_eq(L.Eligible(mob({ inRange = true }), true), true, "nearby enemy listed")
assert_eq(L.Eligible(mob({ inRange = false }), true), true, "nearby enemy outside Sting range listed")
assert_eq(L.Eligible(mob({ tapped = true }), true), false, "tapped nearby enemy skipped")

local limited = L.Limit({ "far", "near", "fight", "target" }, {
  far = mob({ inRange = false }), near = mob({ inRange = true }),
  fight = mob({ fighting = true }), target = mob({ target = true }),
}, 3)
assert_eq(table.concat(limited, ","), "near,fight,target", "row limit keeps engaged and in-range enemies in order")

local order = L.Order({ "b", "a" }, { "a", "c", "b", "d" }, function(u) return u == "c" end)
assert_eq(table.concat(order, ","), "b,a,d,c", "join order kept, idle newcomers last")

local named = L.Binding(nil, "Defias Thug", false, "Serpent Sting")
assert_eq(named.kind, "name", "name binding")
assert_eq(named.target, "/cleartarget [dead]\n/targetexact Defias Thug", "target macro")
assert_eq(named.cast, "/cleartarget\n/targetexact Defias Thug\n/cast [harm,nodead] Serpent Sting", "cast macro")
assert_eq(L.Binding("focus", "Defias Thug", false).kind, "name", "unique name beats focus")
assert_eq(L.Binding("focus", "Defias Thug", true).kind, "ref", "focus beats a shared name")
assert_eq(L.Binding("boss1", nil).target, "/target [@boss1,harm,nodead]", "boss binding")
assert_eq(L.Binding(nil, nil), nil, "hidden name has no binding")
assert_eq(L.Binding(nil, "Bad\n/cast x"), nil, "unsafe name rejected")
assert_eq(L.Binding(nil, string.rep("x", 250)), nil, "overlong macro rejected")

assert_eq(L.Fits(named, "Defias Thug"), true, "same name fits")
assert_eq(L.Fits(named, "Other"), false, "other name does not fit")

local slots = { {}, {}, {} }
L.Assign(slots, { "a", "b" }, false)
assert_eq(slots[2].unit, "b", "free layout")
slots[1].armed, slots[1].binding = true, named
slots[2].armed, slots[2].binding = true, L.Binding(nil, "Other")
L.Assign(slots, { "b", "c", "d" }, true, function(binding, unit)
  return L.Fits(binding, unit == "d" and "Defias Thug" or "New")
end)
assert_eq(slots[2].unit, "b", "frozen row stays put")
assert_eq(slots[3].unit, "c", "newcomer takes an unbound row")
assert_eq(slots[1].unit, "d", "matching name reuses a freed row")

assert_eq(L.HoverKey("shift-f"), "SHIFT-F", "hover key normalized")
assert_eq(L.HoverKey("BUTTON1"), nil, "left mouse button refused")
assert_eq(L.HoverKey("CTRL-BUTTON2"), nil, "modified right mouse button refused")

local shared = L.Binding(nil, "Enraged Apparition", true)
assert_eq(L.Cue(shared, 2), "x2", "shared name shows its count")
assert_eq(L.Cue(shared, 1), "name", "last copy drops the count")
assert_eq(L.Cue(nil), "", "unbound row has no cue")

local N = ns.StingNames
assert_eq(N.WhisperText("First Surname"), "/cw First-Surname rotst:%t", "whisper macro")
assert_eq(N.WhisperMessage("rotst:Tormented Soul"), "Tormented Soul", "whisper names the target")
assert_eq(N.WhisperMessage("rotst:<no target>"), nil, "no target is ignored")
assert_eq(N.WhisperMessage("rotst:%t"), nil, "unfilled token is ignored")
assert_eq(N.IsWhisper("hello"), false, "other whispers stay visible")
assert_eq(N.PingText("nameplate3"), "/ping [@nameplate3] 1", "ping macro")
local ping = "|A:ping_chat_attack:0:0:0:0|aAttack: %s"
assert_eq(N.PingMessage("|A:ping_chat_attack:0:0:0:0|aAttack: Tormented Soul", { ping }), "Tormented Soul", "ping names the mob")
assert_eq(N.KillMessage("Tormented Soul dies, you gain 120 experience. (+10 group bonus)",
  { "%s dies, you gain %d experience. (+%d group bonus)" }), "Tormented Soul", "kill message names the mob")

local learn = N.LearnBinding("nameplate1", N.WhisperText("First Surname"), N.PingText("nameplate1"))
assert_eq(L.Cue(learn), "learn", "targeted unknown row offers learning")
assert_eq(L.Cue(N.LearnBinding("nameplate2", nil, N.PingText("nameplate2"))), "?", "untargeted unknown row")
assert_eq(L.Fits(learn, "Tormented Soul"), false, "learn rows are never reused in combat")

local look = N.Look({ level = 20, kind = "elite", power = 0 })
local other = N.Look({ level = 21, kind = "elite", power = 0 })
local book = {}
assert_eq(N.Learn(book, look, "Enraged Apparition"), true, "learn a name")
assert_eq(N.Find(book, look), "Enraged Apparition", "same type reuses the name")
assert_eq(N.Find(book, other), nil, "other type stays unknown")
assert_eq(N.LearnFight(book, { [look] = true }, { Other = true }), false, "fight keeps a known name")
assert_eq(N.LearnFight(book, { [other] = true }, { A = true, B = true }), false, "mixed fight teaches nothing")
assert_eq(N.LearnFight(book, { [other] = true }, { ["Tormented Soul"] = true }), true, "single-type fight teaches a name")
N.Learn(book, look, "Tormented Soul")
local mixed, count = N.Find(book, look)
assert_eq(mixed, nil, "mixed type is not reused")
assert_eq(count, 2, "mixed type counts both names")

local function frame(parent, kind)
  local f = { parent = parent, kind = kind or "Frame", shown = true, alpha = 1, kids = {} }
  function f:GetParent() return self.parent end
  function f:IsShown() return self.shown end
  function f:GetAlpha() return self.alpha end
  function f:GetObjectType() return self.kind end
  function f:GetChildren() return unpack(self.kids) end
  function f:GetWidth() return 120 end
  function f:GetHeight() return 12 end
  function f:IsIgnoringParentAlpha() return false end
  if f.kind == "StatusBar" then function f:GetStatusBarTexture() return {} end end
  if parent then parent.kids[#parent.kids + 1] = f end
  return f
end
local plate = frame()
local box = frame(plate)
plate.UnitFrame = frame(box)
plate.UnitFrame.HealthBarsContainer = frame(plate.UnitFrame)
local gameBar = frame(plate.UnitFrame.HealthBarsContainer, "StatusBar")
plate.UnitFrame.healthBar = gameBar
frame(frame(plate), "StatusBar")
function gameBar:IsAnchoringRestricted() return true end
assert_eq(L.PlateBar(plate), gameBar, "bar follows a moved default bar")
plate.UnitFrame.alpha = 0
local custom = frame(plate)
custom.health = frame(frame(custom), "StatusBar")
assert_eq(L.PlateBar(plate), custom.health, "bar follows a nameplate addon's bar")
plate.unitFrame = frame(plate)
plate.unitFrame.Health = frame(plate.unitFrame, "StatusBar")
assert_eq(L.PlateBar(plate), plate.unitFrame.Health, "bar follows a replacement unit frame")
local tp = frame()
tp.UnitFrame = frame(tp)
tp.UnitFrame.healthBar = frame(tp.UnitFrame, "StatusBar")
tp.TPFrame = frame(tp)
tp.TPFrame.Active = true
tp.TPFrame.visual = frame(tp.TPFrame)
tp.TPFrame.visual.Healthbar = frame(tp.TPFrame.visual, "StatusBar")
assert_eq(L.PlateBar(tp), tp.TPFrame.visual.Healthbar, "bar follows Threat Plates")
local bare = frame()
assert_eq(L.PlateBar(bare), bare, "bar falls back to the plate")

if failed > 0 then
  print(failed .. " failures")
  os.exit(1)
else
  print("all sting list tests passed")
end
