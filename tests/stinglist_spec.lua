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

if failed > 0 then
  print(failed .. " failures")
  os.exit(1)
else
  print("all sting list tests passed")
end
