local ADDON_NAME, ns = ...

local Lab = ns.StingLab
local StingList = ns.StingList
local H = StingList.Helpers
local Data = ns.Data

local isSecret, ask, yes = H.isSecret, H.ask, H.yes
local plateFor, readableName = H.plateFor, H.readableName

local WIDTH, ROW_H, STEP = 300, 30, 33
local ROWS = Lab.ROWS
local TOP = 118
local PREFIX = "|cff00ff00Rotator lab:|r "

local COLORS = {
  worked = { 0.3, 0.95, 0.4 },
  failed = { 1, 0.35, 0.3 },
  check = { 1, 0.8, 0.25 },
}
local LABELS = { worked = "WORKED", failed = "FAILED", check = "UNCLEAR" }

local ui = { plates = {}, statics = {}, badges = {}, gen = {}, fight = {}, known = {}, seen = {} }

local function db()
  RotatorDB = RotatorDB or {}
  local cfg = RotatorDB.stingLab
  if type(cfg) ~= "table" then
    cfg = {}
    RotatorDB.stingLab = cfg
  end
  cfg.results = type(cfg.results) == "table" and cfg.results or {}
  cfg.history = type(cfg.history) == "table" and cfg.history or {}
  if type(cfg.previous) == "table" then
    cfg.history[1] = cfg.history[1] or cfg.previous
    cfg.previous = nil
  end
  if cfg.round ~= Lab.ROUND then
    if next(cfg.results) then cfg.history[cfg.round or 1] = cfg.results end
    cfg.results, cfg.round = {}, Lab.ROUND
    cfg.mode = "marker"
  end
  cfg.names = type(cfg.names) == "table" and cfg.names or {}
  cfg.recent = type(cfg.recent) == "table" and cfg.recent or {}
  cfg.mobs = type(cfg.mobs) == "table" and cfg.mobs or {}
  cfg.mode = Lab.Find(cfg.mode) and cfg.mode or "marker"
  return cfg
end

local function locked()
  return InCombatLockdown and InCombatLockdown() and true or false
end

local function after(delay, fn)
  if C_Timer and C_Timer.After then C_Timer.After(delay, fn) else fn() end
end

local function say(text)
  print(PREFIX .. text)
end

local function mode()
  return (Lab.Find(ui.mode or db().mode))
end

local function compare(unit, other)
  if not yes(UnitExists, other) then return false end
  local a, b = plateFor(unit), plateFor(other)
  if a and b then return a == b end
  local ok, same = pcall(UnitIsUnit, unit, other)
  if not ok or isSecret(same) then return nil end
  return same and true or false
end

-- Learned names ----------------------------------------------------------------

local function zone()
  local ok, name, kind = pcall(GetInstanceInfo)
  if ok and not isSecret(name) and type(name) == "string" and kind ~= "none" then return name end
  local z = ask(GetRealZoneText) or ask(GetZoneText)
  return type(z) == "string" and z ~= "" and z or "world"
end

local function names()
  local cfg = db()
  local key = zone()
  cfg.names[key] = type(cfg.names[key]) == "table" and cfg.names[key] or {}
  return cfg.names[key]
end

local function learn(name, source)
  if isSecret(name) or type(name) ~= "string" then return false end
  if Lab.Remember(names(), name, source) then ui.namesDirty = true end
  if ui.collecting and source ~= "quest" then Lab.Remember(ui.fight, name, source) end
  return true
end

local function readable(t)
  if t == nil or isSecret(t) or type(t) ~= "table" then return false end
  if canaccesstable and not yes(canaccesstable, t) then return false end
  return true
end

local function mobs()
  local cfg = db()
  local key = zone()
  cfg.mobs[key] = type(cfg.mobs[key]) == "table" and cfg.mobs[key] or {}
  return cfg.mobs[key]
end

local function plain(v, kind)
  if v == nil or isSecret(v) then return nil end
  if kind and type(v) ~= kind then return nil end
  return v
end

-- Traits -----------------------------------------------------------------------

local function buffs(unit)
  if locked() or not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex and C_Secrets) then return nil end
  if ask(C_Secrets.ShouldAurasBeSecret) ~= false then return nil end
  local out = {}
  for i = 1, 8 do
    if ask(C_Secrets.ShouldUnitAuraIndexBeSecret, unit, i, "HELPFUL") ~= false then break end
    local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
    if not ok or not readable(aura) then break end
    local id = plain(aura.spellId, "number")
    if id then out[#out + 1] = id end
  end
  table.sort(out)
  return #out > 0 and out or nil
end

local function traits(unit)
  local flags = {}
  if yes(UnitIsBossMob, unit) then flags[#flags + 1] = "boss" end
  if yes(UnitIsLieutenant, unit) then flags[#flags + 1] = "lt" end
  if yes(UnitIsMinion, unit) then flags[#flags + 1] = "minion" end
  if yes(UnitIsQuestBoss, unit) then flags[#flags + 1] = "quest" end
  local ok, power = pcall(UnitPowerType or function() end, unit)
  local bar = ask(UnitPowerBarID, unit)
  local widget = ask(UnitWidgetSet, unit)
  local faction = ask(UnitFactionGroup, unit)
  return {
    level = plain(ask(UnitLevel, unit), "number"),
    kind = plain(ask(UnitClassification, unit), "string"),
    power = ok and plain(power, "number") or nil,
    flags = table.concat(flags, ","),
    faction = type(faction) == "string" and faction or "",
    widget = tostring(type(widget) == "number" and widget or 0) .. "/" .. tostring(type(bar) == "number" and bar or 0),
    buffs = buffs(unit),
  }
end

local function enemy(unit)
  return yes(UnitExists, unit) and yes(UnitCanAttack, "player", unit) and not yes(UnitIsDead, unit)
    and not yes(UnitIsPlayer, unit)
end

local function pair(unit, name)
  if Lab.Pair(mobs(), name, traits(unit)) then ui.bindDirty = true end
end

local function knownName(unit)
  local k = ui.known[unit]
  if k and k.gen == ui.gen[unit] then return k.name end
end

local function sampleFight()
  for n = 1, StingList.MAX_PLATES do
    local unit = "nameplate" .. n
    if enemy(unit) and yes(UnitAffectingCombat, unit) then
      local key = unit .. ":" .. (ui.gen[unit] or 0)
      if not ui.seen[key] then
        local t = ui.cache and ui.cache[key] or traits(unit)
        ui.seen[key] = t
      end
    end
  end
end

local function learnMeter()
  if locked() then return end
  local report = { found = 0, hidden = 0, ids = 0, fought = {} }
  ui.meter = report
  if not (C_DamageMeter and Enum and Enum.DamageMeterType and Enum.DamageMeterSessionType) then
    report.missing = true
    return
  end
  local sessionType = Enum.DamageMeterSessionType.Current
  local function take(name, kind, creatureID)
    if isSecret(name) then report.hidden = report.hidden + 1 return end
    if not learn(name, "meter") then return end
    report.found = report.found + 1
    name = StingList.SafeName(name)
    if not name then return end
    kind = plain(kind, "string")
    if kind == "" then kind = nil end
    creatureID = plain(creatureID, "number")
    local m = Lab.Mob(mobs(), name)
    if kind then m.kind = kind end
    if creatureID and creatureID > 0 then
      m.creatureID = creatureID
      report.ids = report.ids + 1
    end
    report.fought[#report.fought + 1] = { name = name, kind = kind }
  end
  pcall(function()
    local s = C_DamageMeter.GetCombatSessionFromType(sessionType, Enum.DamageMeterType.EnemyDamageTaken)
    if not readable(s) or not readable(s.combatSources) then report.blocked = true return end
    for _, src in ipairs(s.combatSources) do
      if readable(src) then take(src.name, src.classification, src.sourceCreatureID) end
    end
  end)
  pcall(function()
    local guid = UnitGUID("player")
    if isSecret(guid) then return end
    local s = C_DamageMeter.GetCombatSessionSourceFromType(sessionType, Enum.DamageMeterType.DamageTaken, guid)
    if not readable(s) or not readable(s.combatSpells) then return end
    for _, spell in ipairs(s.combatSpells) do
      local d = readable(spell) and spell.combatSpellDetails
      if readable(d) and not isSecret(d.isMob) and d.isMob then take(d.unitName, d.classification) end
    end
  end)
end

-- Presence ---------------------------------------------------------------------

local function nearbyID(id)
  if not ClosestUnitPosition then return nil end
  local ok, x = pcall(ClosestUnitPosition, id)
  if not ok then return nil end
  return x ~= nil
end

--- Learned names whose creature ID the game reports nearby.
local function presentNames()
  local info = { ids = 0, list = {}, set = {} }
  local all = mobs()
  for _, e in ipairs(names()) do
    local m = all[e.name]
    if m and m.creatureID then
      info.ids = info.ids + 1
      local here = nearbyID(m.creatureID)
      if here == nil then info.broken = true end
      if here then
        info.set[e.name] = true
        info.list[#info.list + 1] = { name = e.name, source = "nearby id" }
      end
    end
  end
  info.always = nearbyID(999999999) == true
  info.usable = info.ids > 0 and not info.broken and not info.always and #info.list > 0
  return info
end

local function learnQuests()
  if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries) then return end
  pcall(function()
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
      local info = C_QuestLog.GetInfo(i)
      if info and not info.isHeader and info.questID then
        for _, o in ipairs(C_QuestLog.GetQuestObjectives(info.questID) or {}) do
          if o.type == "monster" and not o.finished and not isSecret(o.text) then
            local name = Lab.Objective(o.text)
            if name then
              local seen = false
              for _, n in ipairs(names()) do if n.name == name then seen = true break end end
              if not seen and #names() < ROWS then
                table.insert(names(), { name = name, source = "quest" })
                ui.namesDirty = true
              end
            end
          end
        end
      end
    end
  end)
end

local function learnSeen()
  for n = 1, StingList.MAX_PLATES do
    local unit = "nameplate" .. n
    if yes(UnitExists, unit) and yes(UnitCanAttack, "player", unit) and not yes(UnitIsPlayer, unit)
      and yes(UnitAffectingCombat, unit) then
      local name = readableName(unit)
      if name then learn(name, "seen") end
    end
  end
end

local function nearbyNames()
  local out, seen = {}, {}
  for n = 1, StingList.MAX_PLATES do
    local unit = "nameplate" .. n
    if yes(UnitExists, unit) and yes(UnitCanAttack, "player", unit) and not yes(UnitIsDead, unit)
      and not yes(UnitIsPlayer, unit) then
      local name = readableName(unit)
      if name and not seen[name] then
        seen[name] = true
        out[#out + 1] = { name = name, source = "nearby", unit = unit }
      end
    end
  end
  return out
end

local function unitNamed(name)
  for _, e in ipairs(nearbyNames()) do
    if e.name == name then return e.unit end
  end
end

local function pickNames()
  local info = presentNames()
  ui.presence = info
  local out = {}
  if info.usable then
    for i = 1, math.min(#info.list, ROWS) do out[i] = info.list[i] end
  end
  return out
end

local function candidateList()
  local out, seen = {}, {}
  for _, list in ipairs({ db().recent[zone()] or {}, names() }) do
    for _, e in ipairs(list) do
      if e.name and not seen[e.name] then
        seen[e.name] = true
        out[#out + 1] = e
      end
    end
  end
  return out
end

-- Results ----------------------------------------------------------------------

local function paintTally()
  if not ui.tally then return end
  ui.tally:SetText("So far: " .. Lab.Summary(db().results[mode().id]))
end

local function report(id, verdict, detail, side, where)
  local combat = locked()
  Lab.Tally(db().results, id, verdict, detail, combat, side)
  local m = Lab.Find(id)
  local tag = side and (" [" .. side .. (where and (" " .. where) or "") .. "]") or ""
  local c = COLORS[verdict]
  local hex = string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
  say(m.title .. tag .. ": " .. hex .. LABELS[verdict] .. "|r " .. detail .. (combat and " (in combat)" or ""))
  if ui.result and mode().id == id then
    ui.result:SetTextColor(c[1], c[2], c[3])
    ui.result:SetText(LABELS[verdict] .. ": " .. detail)
    paintTally()
  end
end

local function note(text)
  if not ui.result then return end
  ui.result:SetTextColor(0.85, 0.85, 0.85)
  ui.result:SetText(text)
end

-- Spell and action lookups -----------------------------------------------------

local function hoverKeys()
  local keys = {}
  local custom = StingList.Get("customKey")
  if custom then
    keys[1] = StingList.HoverKey(custom)
    if keys[1] then return keys end
  end
  local raw = ns.Keybinds and ns.Keybinds.RawKeys and ns.Keybinds.RawKeys(Data.SPELLS.STING) or {}
  for _, key in ipairs(raw) do
    key = StingList.HoverKey(key)
    if key and #keys < 4 then keys[#keys + 1] = key end
  end
  return keys
end

-- Secure layout ----------------------------------------------------------------

local LAYOUT = [[
  local count = self:GetAttribute("count") or 0
  local rows = self:GetAttribute("rows") or 8
  local step = self:GetAttribute("step") or 33
  for s = 1, rows do
    local i = self:GetAttribute("slot" .. s)
    if i then
      local b = self:GetFrameRef("b" .. i)
      local u = b:GetAttribute("unit")
      if not (u and UnitExists(u) and not UnitIsDead(u) and PlayerCanAttack(u)) then
        self:SetAttribute("slot" .. s, nil)
        b:SetAttribute("slot", nil)
        b:Hide()
      end
    end
  end
  local s = 1
  for i = 1, count do
    local b = self:GetFrameRef("b" .. i)
    if not b:GetAttribute("slot") then
      local u = b:GetAttribute("unit")
      if u and UnitExists(u) and not UnitIsDead(u) and PlayerCanAttack(u) then
        while s <= rows and self:GetAttribute("slot" .. s) do s = s + 1 end
        if s > rows then break end
        self:SetAttribute("slot" .. s, i)
        b:SetAttribute("slot", s)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", "$parent", "TOPLEFT", 0, -(s - 1) * step)
        b:Show()
      end
    end
  end
]]

local WATCH = [[
  if name == "state-unitexists" and control:GetAttribute("live") then
    if not value and self:GetAttribute("bound") then
      self:SetAttribute("bound", nil)
      self:SetAttribute("*type1", nil)
      self:SetAttribute("*type2", nil)
    end
    control:RunAttribute("_layout")
  end
]]

local ENTER = [[
  self:ClearBindings()
  if not self:GetAttribute("*type2") then return end
  for i = 1, 4 do
    local key = self:GetAttribute("hoverkey" .. i)
    if key then self:SetBindingClick(true, key, self:GetName(), "RightButton") end
  end
]]
local LEAVE = [[ self:ClearBindings() ]]

local ATTRS = { "type", "macrotext", "action", "marker", "spell" }

local function clearActions(b)
  for _, attr in ipairs(ATTRS) do
    b:SetAttribute("*" .. attr .. "1", nil)
    b:SetAttribute("*" .. attr .. "2", nil)
  end
  b:SetAttribute("bound", nil)
  for k = 1, 4 do b:SetAttribute("hoverkey" .. k, nil) end
end

local function setActions(b, left, right)
  clearActions(b)
  for n, a in ipairs({ left, right }) do
    for attr, value in pairs(a) do b:SetAttribute("*" .. attr .. n, value) end
  end
  for k = 1, 4 do b:SetAttribute("hoverkey" .. k, ui.keys[k]) end
end

-- Attempts ---------------------------------------------------------------------

local function snapshot(row, button)
  local id = mode().id
  local unit = row.unit
  if not unit and row.name then unit = unitNamed(row.name) end
  local s = {
    id = id, unit = unit, right = button == "RightButton", row = row,
    name = row.name, gen = unit and ui.gen[unit], marker = row.marker,
    stale = row.unit and row.name and not row.frame:GetAttribute("bound"),
    targetName = readableName("target"),
  }
  if unit then
    s.plate = plateFor(unit)
    s.mobName = readableName(unit)
    s.target = compare(unit, "target")
    local ok, index = pcall(GetRaidTargetIndex, unit)
    s.marked = ok and (isSecret(index) or index ~= nil)
  end
  return s
end

local function reached(s, other)
  if s.plate then
    if not yes(UnitExists, other) then return false end
    local plate = plateFor(other)
    if plate then return plate == s.plate end
  end
  return compare(s.unit, other)
end

local function uiError(s)
  local e = ui.err
  if e and e.at >= s.at and e.text then return " Game said: " .. e.text end
  return ""
end

local function unitForPlate(plate)
  if not plate then return nil end
  for n = 1, StingList.MAX_PLATES do
    local unit = "nameplate" .. n
    if yes(UnitExists, unit) and plateFor(unit) == plate then return unit end
  end
end

-- Probe ------------------------------------------------------------------------

local function describe(fn, ...)
  if not fn then return "missing" end
  local r = { pcall(fn, ...) }
  if not r[1] then return "error" end
  local parts = {}
  for i = 2, math.min(#r, 4) do
    local v = r[i]
    if isSecret(v) then parts[#parts + 1] = "secret"
    elseif type(v) == "table" then parts[#parts + 1] = "table"
    else parts[#parts + 1] = tostring(v) end
  end
  return #parts > 0 and table.concat(parts, ", ") or "nothing"
end

local function probe(unit)
  local lines = {}
  local function add(label, value) lines[#lines + 1] = label .. "=" .. value end
  add("name", describe(UnitName, unit))
  add("level", describe(UnitLevel, unit))
  add("kind", describe(UnitClassification, unit))
  add("power", describe(UnitPowerType, unit))
  add("maxHealth", describe(UnitHealthMax, unit))
  add("class", describe(UnitClass, unit))
  add("creatureType", describe(UnitCreatureType, unit))
  add("sex", describe(UnitSex, unit))
  add("faction", describe(UnitFactionGroup, unit))
  add("reaction", describe(UnitReaction, unit, "player"))
  add("widget", describe(UnitWidgetSet, unit))
  add("powerBar", describe(UnitPowerBarID, unit))
  add("boss", describe(UnitIsBossMob, unit))
  add("lieutenant", describe(UnitIsLieutenant, unit))
  add("minion", describe(UnitIsMinion, unit))
  local ok, guid = pcall(UnitGUID, unit)
  if ok and guid ~= nil then
    add("classFromGUID", describe(UnitClassFromGUID, guid))
  end
  local found
  if C_TooltipInfo and C_TooltipInfo.GetUnit then
    local tok, data = pcall(C_TooltipInfo.GetUnit, unit)
    if tok and readable(data) then
      add("tooltipID", describe(function() return data.id end))
      add("tooltipGUID", describe(function() return data.guid end))
      local first = readable(data.lines) and data.lines[1]
      if readable(first) then
        add("tooltipName", describe(function() return first.leftText end))
        found = StingList.SafeName(plain(first.leftText, "string"))
      end
    else
      add("tooltip", tok and "hidden" or "error")
    end
  end
  local auraState = C_Secrets and describe(C_Secrets.ShouldAurasBeSecret) or "missing"
  add("aurasSecret", auraState)
  local b = buffs(unit)
  add("buffs", b and table.concat(b, ",") or "none read")
  local p = presentNames()
  add("creatureIDs", tostring(p.ids))
  add("nearbyIDs", p.broken and "error" or (p.always and "always answers" or tostring(#p.list)))
  local sample = names()[1]
  if sample then
    add("levelByName", describe(UnitLevel, sample.name))
    add("existsByName", describe(UnitExists, sample.name))
  end
  for i = 1, #lines, 6 do
    print("  " .. table.concat(lines, "  ", i, math.min(i + 5, #lines)))
  end
  if found and not readableName(unit) then return "worked", "Tooltip gave the name " .. found .. "." end
  if readableName(unit) then return "check", "Names are readable here. Run this in a dungeon." end
  return "check", "Printed what this mob reveals. No readable name found."
end

local function trySecret(unit)
  if locked() then return nil, "Try this out of combat." end
  local ok, name = pcall(UnitName, unit)
  if not ok or name == nil then return "check", "No name to pass." end
  if not isSecret(name) then return "check", "This name is readable. Run this in a dungeon." end
  ui.scratch = ui.scratch or CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
  ui.scratch:Hide()
  local passed = pcall(ui.scratch.SetAttribute, ui.scratch, "unit", name)
  local macroOk = false
  if C_StringUtil and C_StringUtil.WrapString then
    local wok, text = pcall(C_StringUtil.WrapString, name, "/targetexact ", "")
    if wok and text ~= nil then macroOk = pcall(ui.scratch.SetAttribute, ui.scratch, "macrotext", text) end
  end
  pcall(ui.scratch.SetAttribute, ui.scratch, "unit", nil)
  pcall(ui.scratch.SetAttribute, ui.scratch, "macrotext", nil)
  if passed or macroOk then
    return "worked", string.format("Accepted a hidden name (unit %s, macro %s).", tostring(passed), tostring(macroOk))
  end
  return "failed", "The game refused to store the hidden name in a button attribute."
end

local function judge(s)
  local id, unit = s.id, s.unit
  local side = s.reveal and s.reveal.via:lower() or (s.right and "right" or "left")
  local function out(v, d)
    if v ~= "worked" then d = d .. uiError(s) end
    report(id, v, d, side)
  end
  local sent = ui.sent and ui.sent.at >= s.at and ui.sent or nil
  if unit and s.gen ~= ui.gen[unit] then return out("check", "That mob's nameplate went away.") end

  if id == "control" then
    local ok, index = pcall(GetRaidTargetIndex, unit)
    local marked = ok and (isSecret(index) or index ~= nil)
    if s.right then return out(marked and "failed" or "worked", marked and "Marker stayed." or "Marker cleared.") end
    if s.marked then return out("check", "Already marked. Right-click to clear it.") end
    return out(marked and "worked" or "failed", marked and "Marker placed on that mob." or "No marker appeared.")
  elseif id == "probe" then
    local v, d
    if s.right then v, d = trySecret(unit) else v, d = probe(unit) end
    if not v then return note(d) end
    return out(v, d)
  elseif id == "present" then
    local name = s.name
    if not name then return end
    if not yes(UnitExists, "target") then return out("failed", "Found no " .. name .. ".") end
    local now = readableName("target")
    if now and now ~= name then return out("failed", "Target is " .. now .. ".") end
    if s.right and not sent then return out("failed", "No cast went out for " .. name .. ".") end
    local hit = unitForPlate(plateFor("target"))
    if hit then pair(hit, name) end
    return out("worked", (s.right and "Cast on " or "Targeted ") .. name .. ".")
  end

  if s.stale then return note("That row's mob changed during combat. It gets a new name after combat.") end

  if not s.name then
    local r = s.reveal
    if not r then return end
    if ui.reveal == r then ui.reveal = nil end
    if r.name then
      return out("worked", r.via .. " named this mob " .. r.name .. (locked() and ". Usable after combat." or ". Click again to use it."))
    end
    if r.hidden then return out("failed", r.via .. " message arrived, but its text was hidden.") end
    if r.raw then return out("check", r.via .. " message had no mob name: " .. r.raw) end
    if r.via == "Marker" then
      if s.marked then return note("Already marked. Right-click to clear it, then left-click again.") end
      local ok, index = pcall(GetRaidTargetIndex, unit)
      if not (ok and (isSecret(index) or index ~= nil)) then return out("failed", "No marker appeared.") end
      return out("failed", "Marker placed, but no marker message arrived.")
    end
    if r.via == "Ping" and C_Ping and C_Ping.IsPingSystemEnabled and ask(C_Ping.IsPingSystemEnabled) == false then
      return out("failed", "Pings are turned off here.")
    end
    return out("failed", "No " .. r.via:lower() .. " message arrived.")
  end

  local name = s.name
  local hit = reached(s, "target")
  if s.right and not sent then return out("failed", "No cast went out for " .. name .. ".") end
  if hit then
    pair(unit, name)
    ui.known[unit] = { name = name, gen = ui.gen[unit] }
    if s.target then return out("check", "That mob was already your target. Clear it and try again.") end
    return out("worked", (s.right and "Cast on " or "Targeted ") .. "this row's mob as " .. name .. ".")
  end
  if hit == nil then return out("check", "The game hid the answer here. Look at the screen.") end
  local other = yes(UnitExists, "target") and unitForPlate(plateFor("target")) or nil
  if other then
    pair(other, name)
    if Lab.Signature(traits(other)) == Lab.Signature(traits(unit)) then
      return out("check", name .. " reached another mob that looks the same.")
    end
  end
  if id == "traits" then
    local row = s.row
    row.skip = row.skip or {}
    row.skip[name] = true
    ui.bindDirty = true
    return out("failed", name .. (other and " reached a different mob." or " was not found.") .. (locked() and "" or " Next guess is ready."))
  end
  return out("failed", name .. (other and " reached a different mob." or " was not found."))
end

local function onPreClick(row, button, down)
  if down then return end
  local s = snapshot(row, button)
  s.at = GetTime()
  row.attempt = s
  if row.unit and not row.name and (s.id == "marker" or s.id == "ping" or s.id == "traits") then
    local via = s.id == "ping" and (s.right and "Emote" or "Ping") or (not s.right and "Marker" or nil)
    if via then
      s.reveal = { unit = row.unit, gen = s.gen, at = s.at, via = via, marker = row.marker }
      ui.reveal = s.reveal
    end
  end
end

local function onPostClick(row, button, down)
  if down then return end
  local s = row.attempt
  row.attempt = nil
  if not s then return end
  after(s.reveal and 1.2 or 0.25, function() judge(s) end)
end

local function revealed(via, text, name, marker)
  local r = ui.reveal
  if not r or r.via ~= via or r.name then return end
  if GetTime() - r.at > 1.5 then return end
  if isSecret(text) then r.hidden = true return end
  if via == "Marker" and marker and r.marker and marker ~= r.marker then return end
  if not name then
    r.raw = Lab.Plain(text)
    return
  end
  r.name = name
  learn(name, via:lower())
  if ui.gen[r.unit] == r.gen then
    ui.known[r.unit] = { name = name, gen = r.gen }
    pair(r.unit, name)
  end
  ui.bindDirty = true
end

-- Rows -------------------------------------------------------------------------

local function text(parent, template)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  fs:SetJustifyH("LEFT")
  return fs
end

local function decorate(row, frame)
  row.frame = frame
  frame:SetSize(WIDTH, ROW_H)
  row.bg = frame:CreateTexture(nil, "BACKGROUND")
  row.bg:SetAllPoints()
  row.bg:SetColorTexture(0.08, 0.08, 0.08, 0.9)
  row.number = text(frame, "GameFontNormal")
  row.number:SetPoint("LEFT", 6, 3)
  row.cue = text(frame)
  row.cue:SetJustifyH("RIGHT")
  row.cue:SetPoint("RIGHT", -6, 3)
  row.cue:SetTextColor(0.7, 0.7, 0.7)
  row.cue:SetWordWrap(false)
  row.label = text(frame)
  row.label:SetPoint("LEFT", 26, 3)
  row.label:SetPoint("RIGHT", row.cue, "LEFT", -6, 0)
  row.label:SetWordWrap(false)
  row.area = CreateFrame("Frame", nil, frame)
  H.silence(row.area)
  row.area:SetPoint("BOTTOMLEFT", 0, 0)
  row.area:SetPoint("BOTTOMRIGHT", 0, 0)
  row.area:SetHeight(5)
  local missing = row.area:CreateTexture(nil, "BACKGROUND")
  missing:SetAllPoints()
  missing:SetColorTexture(0.6, 0.4, 0.1, 0.8)
  row.glow = CreateFrame("Frame", nil, frame)
  H.silence(row.glow)
  row.glow:SetAllPoints()
  local g = row.glow:CreateTexture(nil, "ARTWORK")
  g:SetAllPoints()
  g:SetColorTexture(1, 0.85, 0.2, 0.25)
  row.glow:SetAlpha(0)
end

local function ensureAura(row)
  if row.auraBuilt then return end
  row.auraBuilt = true
  H.buildAura(row.frame, row.area, H.initBadgeAura)
end

local function secureRow(header, name, unit)
  local row = { unit = unit }
  local b = CreateFrame("Button", name, header, "SecureActionButtonTemplate")
  b:RegisterForClicks("AnyUp")
  b:SetAttribute("useOnKeyDown", false)
  b:SetAttribute("unit", unit)
  decorate(row, b)
  b:SetScript("PreClick", function(_, button, down) onPreClick(row, button, down) end)
  b:SetScript("PostClick", function(_, button, down) onPostClick(row, button, down) end)
  b:SetScript("OnEnter", function() row.hovered = true end)
  b:SetScript("OnLeave", function() row.hovered = false end)
  SecureHandlerWrapScript(b, "OnEnter", header, ENTER)
  SecureHandlerWrapScript(b, "OnLeave", header, LEAVE)
  SecureHandlerWrapScript(b, "OnHide", header, LEAVE)
  b:Hide()
  return row
end

local function newHeader(name)
  local h = CreateFrame("Frame", name, ui.root, "SecureHandlerBaseTemplate")
  h:SetPoint("TOPLEFT", ui.root, "TOPLEFT", 10, -TOP)
  h:SetSize(WIDTH, STEP * ROWS)
  H.silence(h)
  h:Hide()
  return h
end

local function liveHeader(name, list, units)
  local h = newHeader(name)
  h:SetAttribute("_layout", LAYOUT)
  h:SetAttribute("rows", ROWS)
  h:SetAttribute("step", STEP)
  h:SetAttribute("count", #units)
  for i, unit in ipairs(units) do
    local row = secureRow(h, name .. i, unit)
    row.index = i
    list[i] = row
    SecureHandlerSetFrameRef(h, "b" .. i, row.frame)
    SecureHandlerWrapScript(row.frame, "OnAttributeChanged", h, WATCH)
  end
  return h
end

local function resetLive(h, list)
  h:SetAttribute("live", nil)
  for s = 1, ROWS do h:SetAttribute("slot" .. s, nil) end
  for _, row in ipairs(list) do
    if UnitWatchRegistered(row.frame) then UnregisterUnitWatch(row.frame) end
    row.frame:SetAttribute("slot", nil)
    row.frame:Hide()
    clearActions(row.frame)
  end
  h:Hide()
end

local function startLive(h, list)
  h:Show()
  for _, row in ipairs(list) do RegisterUnitWatch(row.frame, true) end
  h:SetAttribute("live", true)
  SecureHandlerExecute(h, LAYOUT)
end

-- Mode switching ---------------------------------------------------------------

local function nameSignature(list)
  local parts = {}
  for _, e in ipairs(list) do parts[#parts + 1] = e.name end
  return table.concat(parts, "|")
end

local function emoteCommand()
  local cmd = EMOTE73_CMD1
  return type(cmd) == "string" and cmd:match("^/%S+$") and cmd or "/point"
end

local function bindRow(row, present)
  local m = mode()
  local unit = row.unit
  local gen = ui.gen[unit]
  if row.gen ~= gen then
    row.gen, row.skip = gen, nil
  end
  local name, how
  if m.id == "marker" or m.id == "ping" or m.id == "traits" then
    name = knownName(unit) or readableName(unit)
    if name then how = "known" end
    if not name and m.id == "traits" then
      local cands = Lab.Candidates(mobs(), candidateList(), traits(unit), { present = present, skip = row.skip })
      if cands[1] then
        name = cands[1].name
        how = Lab.Confident(cands) and "match" or "guess"
      end
    end
  end
  local key = table.concat({ m.id, tostring(gen), name or "", how or "" }, "|")
  if row.key == key then return end
  row.key = key
  row.name, row.how = name, how
  local left, right = Lab.Actions(m.id, unit, { spell = ui.spell, marker = row.marker, name = name, emote = emoteCommand() })
  if not left then
    row.name, row.how = nil, nil
    left, right = Lab.Actions(m.id, unit, { spell = ui.spell, marker = row.marker, emote = emoteCommand() })
  end
  setActions(row.frame, left, right)
  if row.name then row.frame:SetAttribute("bound", true) end
end

local function bindRows()
  local present
  if mode().id == "traits" then
    local info = presentNames()
    if info.usable then present = info.set end
  end
  for _, row in ipairs(ui.plates) do
    if not row.key or (yes(UnitExists, row.unit) and (row.frame:GetAttribute("slot") or row.gen ~= ui.gen[row.unit] or ui.bindDirty)) then
      bindRow(row, present)
    end
  end
  ui.bindDirty = false
  ui.bindAt = GetTime()
end

local function arm(quiet)
  local m = mode()
  resetLive(ui.plateHeader, ui.plates)
  ui.staticHeader:Hide()
  ui.prime:Hide()
  ui.reveal = nil
  for _, row in ipairs(ui.statics) do
    clearActions(row.frame)
    row.frame:Hide()
    row.name, row.unit = nil, nil
  end
  ui.keys = hoverKeys()
  ui.spell = H.stingName()
  if not quiet then note("Try it on a row. Green means it worked, red means it failed.") end

  if m.kind == "plate" then
    for i, row in ipairs(ui.plates) do
      row.marker = (i - 1) % 8 + 1
      row.key, row.skip, row.name, row.how = nil, nil, nil, nil
    end
    bindRows()
    startLive(ui.plateHeader, ui.plates)
    if m.id == "marker" or m.id == "traits" then
      ui.prime:SetAttribute("*type1", "raidtarget")
      ui.prime:SetAttribute("*action1", "clear-all")
      ui.prime:Show()
    end
    if m.id == "traits" and not quiet then
      local paired = 0
      for _, mob in pairs(mobs()) do
        if mob.traits and next(mob.traits) then paired = paired + 1 end
      end
      if #names() == 0 then note("No mob names here yet. Fight a pull, or mark a row to reveal its name.")
      else note(string.format("%d of %d learned names have traits. Misses teach the lab.", paired, #names())) end
    end
  else
    learnQuests()
    local list = pickNames()
    ui.nameSig = nameSignature(list)
    ui.namesDirty = false
    local info = ui.presence
    if #list == 0 then
      if info.ids == 0 then note("No creature IDs learned here yet. Fight a pull first.")
      elseif info.broken then note("The game refused the nearby-creature check.")
      elseif info.always then note("The nearby-creature check answers for every ID, so it can't be trusted.")
      else note(string.format("None of %d learned creature IDs is reported nearby.", info.ids)) end
      return
    end
    ui.staticHeader:Show()
    for i, entry in ipairs(list) do
      local row = ui.statics[i]
      local left, right = Lab.Actions(m.id, nil, { spell = ui.spell, name = entry.name })
      if left then
        setActions(row.frame, left, right)
        row.name, row.source = entry.name, entry.source
        row.frame:Show()
      end
    end
    if not quiet then note(string.format("%d of %d learned creature IDs are reported nearby.", #info.list, info.ids)) end
  end
end

local function showMode()
  local m, i = Lab.Find(ui.mode)
  ui.title:SetText(string.format("%d/%d  %s", i, #Lab.MODES, m.title))
  ui.how:SetText(m.how)
  paintTally()
  local key = ui.keys and ui.keys[1]
  ui.keyLine:SetText(key and ("Hover a row and press " .. key .. " for the right-click action.")
    or "Set a hover key with /rotator stinglist key F")
end

local function apply(id)
  ui.mode = id
  db().mode = id
  arm()
  showMode()
end

-- Painting ---------------------------------------------------------------------

local function badge(i)
  local b = ui.badges[i]
  if b then return b end
  b = CreateFrame("Frame", nil, UIParent)
  H.silence(b)
  b:SetSize(22, 18)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.1, 0.3, 0.7, 0.9)
  local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("CENTER")
  fs:SetText(tostring(i))
  b:Hide()
  ui.badges[i] = b
  return b
end

local function placeBadge(i, unit, lit)
  local b = badge(i)
  local plate = unit and plateFor(unit)
  if not plate then
    if b.plate then
      b:Hide()
      b:ClearAllPoints()
      b:SetParent(UIParent)
      b.plate = nil
    end
    return
  end
  if b.plate ~= plate then
    b:SetParent(plate)
    b:ClearAllPoints()
    local frame = rawget(plate, "UnitFrame")
    local bar = frame and rawget(frame, "HealthBarsContainer")
    if not (bar and pcall(b.SetPoint, b, "RIGHT", bar, "LEFT", -30, 0)) then
      b:SetPoint("RIGHT", plate, "LEFT", -4, 0)
    end
    b.plate = plate
  end
  b:SetScale(lit and 1.6 or 1)
  b:Show()
end

local function paintUnit(row, slot)
  local unit = row.unit
  row.number:SetText(tostring(slot))
  local ok, name = pcall(UnitName, unit)
  if ok then pcall(row.label.SetText, row.label, name) end
  local id = mode().id
  local cue = unit
  if id == "marker" or id == "ping" or id == "traits" then
    if row.name and row.frame:GetAttribute("bound") then
      cue = (row.how == "guess" and "? " or "") .. row.name
    elseif row.name then
      cue = "wait"
    else
      cue = id == "ping" and "ping" or "mark"
    end
  elseif id == "probe" then
    cue = "probe"
  end
  if #cue > 22 then cue = cue:sub(1, 20) .. ".." end
  row.cue:SetText(cue)
  H.setGlow(row.glow, unit, "target")
  if not locked() then ensureAura(row) end
  if row.frame.aura then
    local gen = ui.gen[unit]
    H.bindAura(row.frame, unit, row.shownGen ~= gen)
    row.shownGen = gen
  end
  placeBadge(slot, unit, row.hovered)
end

local function cacheTraits()
  ui.cache = {}
  for n = 1, StingList.MAX_PLATES do
    local unit = "nameplate" .. n
    if enemy(unit) then ui.cache[unit .. ":" .. (ui.gen[unit] or 0)] = traits(unit) end
  end
end

local function refresh()
  if not ui.root or not ui.root:IsShown() then return end
  local m = mode()
  local shown = {}
  local now = GetTime()
  if locked() then
    if not ui.sampleAt or now - ui.sampleAt > 1 then
      ui.sampleAt = now
      sampleFight()
    end
  elseif not ui.cacheAt or now - ui.cacheAt > 2 then
    ui.cacheAt = now
    cacheTraits()
  end
  if m.kind == "plate" then
    local list, header = ui.plates, ui.plateHeader
    if header:IsShown() and not locked() then
      SecureHandlerExecute(header, LAYOUT)
      if ui.bindDirty or not ui.bindAt or now - ui.bindAt > 1 then bindRows() end
    end
    for _, row in ipairs(list) do
      local slot = row.frame:GetAttribute("slot")
      if slot and row.frame:IsShown() then
        shown[slot] = true
        paintUnit(row, slot)
      elseif row.frame.auraUnit and row.frame.auraUnit ~= "none" then
        H.bindAura(row.frame, nil)
      end
    end
    if header:IsShown() then
      ui.empty:SetShown(next(shown) == nil)
      ui.empty:SetText("No enemy nameplates nearby. Turn on enemy nameplates.")
    else
      ui.empty:Hide()
    end
  else
    ui.empty:Hide()
    if not locked() then
      if not ui.namesAt or now - ui.namesAt > 1 then
        ui.namesAt = now
        if nameSignature(pickNames()) ~= ui.nameSig then arm(true) end
      end
    end
    for i, row in ipairs(ui.statics) do
      if row.frame:IsShown() and row.name then
        row.number:SetText(tostring(i))
        row.label:SetText(row.name)
        row.cue:SetText(row.source or "")
      end
    end
  end
  for i = 1, ROWS do
    if not shown[i] and ui.badges[i] then placeBadge(i, nil) end
  end
end

-- Panel ------------------------------------------------------------------------

local function button(parent, label, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  b:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end

local function build()
  local root = CreateFrame("Frame", "RotatorStingLab", UIParent)
  ui.root = root
  root:SetSize(WIDTH + 20, TOP + STEP * ROWS + 92)
  root:SetPoint("TOPRIGHT", UIParent, "CENTER", -300, 220)
  root:SetFrameStrata("MEDIUM")
  root:SetMovable(true)
  root:SetClampedToScreen(true)
  root:EnableMouse(false)
  local bg = root:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.7)

  local drag = CreateFrame("Frame", nil, root)
  drag:SetPoint("TOPLEFT")
  drag:SetPoint("TOPRIGHT")
  drag:SetHeight(30)
  drag:EnableMouse(true)
  drag:RegisterForDrag("LeftButton")
  drag:SetScript("OnDragStart", function() if not locked() then root:StartMoving() end end)
  drag:SetScript("OnDragStop", function() if not locked() then root:StopMovingOrSizing() end end)

  local prev = button(root, "<", 26, function() Lab.Shift(-1) end)
  prev:SetPoint("TOPLEFT", 8, -6)
  local nextB = button(root, ">", 26, function() Lab.Shift(1) end)
  nextB:SetPoint("LEFT", prev, "RIGHT", 2, 0)
  local close = button(root, "X", 26, function() Lab.Close() end)
  close:SetPoint("TOPRIGHT", -8, -6)
  prev:SetFrameLevel(drag:GetFrameLevel() + 2)
  nextB:SetFrameLevel(drag:GetFrameLevel() + 2)
  close:SetFrameLevel(drag:GetFrameLevel() + 2)

  ui.title = text(root, "GameFontNormal")
  ui.title:SetPoint("LEFT", nextB, "RIGHT", 6, 0)
  ui.title:SetPoint("RIGHT", close, "LEFT", -4, 0)
  ui.title:SetWordWrap(false)

  ui.how = text(root)
  ui.how:SetPoint("TOPLEFT", 10, -34)
  ui.how:SetWidth(WIDTH)
  ui.how:SetJustifyV("TOP")

  ui.keyLine = text(root)
  ui.keyLine:SetPoint("TOPLEFT", 10, -76)
  ui.keyLine:SetWidth(WIDTH)
  ui.keyLine:SetTextColor(0.6, 0.9, 0.6)

  ui.tally = text(root)
  ui.tally:SetPoint("TOPLEFT", 10, -96)
  ui.tally:SetTextColor(0.75, 0.75, 0.75)

  ui.empty = text(root)
  ui.empty:SetPoint("TOPLEFT", 10, -TOP - 6)
  ui.empty:SetWidth(WIDTH)
  ui.empty:Hide()

  local plates = {}
  for i = 1, StingList.MAX_PLATES do plates[i] = "nameplate" .. i end
  ui.plateHeader = liveHeader("RotatorStingLabPlate", ui.plates, plates)
  ui.staticHeader = newHeader("RotatorStingLabName")
  for i = 1, ROWS do
    local row = secureRow(ui.staticHeader, "RotatorStingLabName" .. i, nil)
    row.frame:SetPoint("TOPLEFT", ui.staticHeader, "TOPLEFT", 0, -(i - 1) * STEP)
    row.area:Hide()
    ui.statics[i] = row
  end

  ui.result = text(root, "GameFontNormal")
  ui.result:SetPoint("TOPLEFT", 10, -TOP - STEP * ROWS - 6)
  ui.result:SetWidth(WIDTH)
  ui.result:SetJustifyV("TOP")

  local results = button(root, "Results", 80, function() Lab.PrintResults() end)
  results:SetPoint("BOTTOMLEFT", 8, 8)
  local clear = button(root, "Clear", 70, function() Lab.ClearResults() end)
  clear:SetPoint("LEFT", results, "RIGHT", 4, 0)

  local prime = CreateFrame("Button", "RotatorStingLabPrime", root, "SecureActionButtonTemplate,UIPanelButtonTemplate")
  prime:SetSize(110, 22)
  prime:SetPoint("BOTTOMRIGHT", -8, 8)
  prime:SetText("Clear markers")
  prime:RegisterForClicks("AnyUp")
  prime:SetAttribute("useOnKeyDown", false)
  prime:Hide()
  ui.prime = prime

  for i = 1, 12 do ensureAura(ui.plates[i]) end
  root:Hide()
end

local function shutdown()
  resetLive(ui.plateHeader, ui.plates)
  ui.staticHeader:Hide()
  ui.prime:Hide()
  for i = 1, ROWS do if ui.badges[i] then placeBadge(i, nil) end end
  ui.root:Hide()
end

-- Public -----------------------------------------------------------------------

function Lab.Open(key)
  if locked() then
    say("Open the lab out of combat.")
    return
  end
  if not ui.root then build() end
  local m = key and Lab.Find(key) or Lab.Find(db().mode)
  ui.root:Show()
  apply(m.id)
end

function Lab.Close()
  if not ui.root then return end
  if locked() then
    ui.pendingClose = true
    note("The lab closes after combat.")
    return
  end
  shutdown()
end

function Lab.Select(key)
  local m = Lab.Find(key)
  if not m then
    say("Unknown test. /rotator lab list shows them.")
    return
  end
  if locked() then
    ui.pendingMode = m.id
    note("Switching to " .. m.title .. " after combat.")
    return
  end
  Lab.Open(m.id)
end

function Lab.Shift(delta)
  local _, i = Lab.Find(ui.pendingMode or ui.mode or db().mode)
  Lab.Select(Lab.Step(i, delta))
end

function Lab.PrintResults()
  local results = db().results
  say("results")
  for i, m in ipairs(Lab.MODES) do
    local r = results[m.id]
    local sides = Lab.Sides(r)
    print(string.format("  %d. %s (%s): %s%s", i, m.title, m.id, Lab.Summary(r), sides and (" [" .. sides .. "]") or ""))
  end
end

function Lab.PrintPrevious()
  local history = db().history
  for round = 1, Lab.ROUND - 1 do
    local results = history[round]
    if type(results) == "table" then
      say("round " .. round .. " results")
      for _, list in ipairs({ Lab.MODES, Lab.RETIRED }) do
        for _, m in ipairs(list) do
          if results[m.id] then print(string.format("  %s: %s", m.title, Lab.Summary(results[m.id]))) end
        end
      end
    end
  end
end

function Lab.ClearResults()
  db().results = {}
  paintTally()
  note("Results cleared.")
end

function Lab.Command(rest)
  local arg, value = (rest or ""):match("^(%S*)%s*(.-)$")
  arg = arg:lower()
  if arg == "" then
    if ui.root and ui.root:IsShown() then Lab.Close() else Lab.Open() end
  elseif arg == "on" then Lab.Open()
  elseif arg == "off" then Lab.Close()
  elseif arg == "next" then Lab.Shift(1)
  elseif arg == "prev" then Lab.Shift(-1)
  elseif arg == "results" or arg == "list" then Lab.PrintResults()
  elseif arg == "previous" then Lab.PrintPrevious()
  elseif arg == "clear" then Lab.ClearResults()
  elseif arg == "name" then
    local name = StingList.SafeName(value)
    if not name then say("Try /rotator lab name Defias Thug") return end
    learn(name, "typed")
    local recent = db().recent
    recent[zone()] = recent[zone()] or {}
    Lab.Remember(recent[zone()], name, "typed")
    say("Added " .. name .. " for " .. zone() .. ".")
    if ui.root and ui.root:IsShown() and not locked() then apply(mode().id) end
  elseif arg == "forget" then
    db().names[zone()] = {}
    db().recent[zone()] = nil
    db().mobs[zone()] = nil
    ui.known = {}
    say("Forgot the names learned in " .. zone() .. ".")
    if ui.root and ui.root:IsShown() and not locked() then apply(mode().id) end
  else
    Lab.Select(arg)
  end
end

local function pingFormats()
  local out = {}
  for _, k in ipairs({ "ATTACK", "WARNING", "ON_MY_WAY", "ASSIST", "ALERT_THREAT", "ALERT_NOT_THREAT" }) do
    local fmt = _G["PING_SUBJECT_TYPE_" .. k .. "_UNIT"]
    if type(fmt) == "string" then out[#out + 1] = fmt end
  end
  if #out == 0 then out[1] = "|A:ping_chat_attack:0:0:0:0|aAttack: %s" end
  return out
end

function Lab.Init()
  if ui.events or not ns.isHunter then return end
  local events = CreateFrame("Frame")
  ui.events = events
  for _, event in ipairs({
    "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "UI_ERROR_MESSAGE", "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_EMOTE",
    "CHAT_MSG_TARGETICONS", "CHAT_MSG_PING", "CHAT_MSG_TEXT_EMOTE",
  }) do
    pcall(events.RegisterEvent, events, event)
  end
  pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SENT", "player")
  events:SetScript("OnEvent", function(_, event, a, b, _, _, e)
    if event == "UNIT_SPELLCAST_SENT" then
      ui.sent = { at = GetTime(), name = (not isSecret(b) and type(b) == "string" and b ~= "") and b or nil }
    elseif event == "UI_ERROR_MESSAGE" then
      ui.err = { at = GetTime(), text = (not isSecret(b) and type(b) == "string") and b or nil }
    elseif event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
      if a and not isSecret(a) then
        ui.gen[a] = (ui.gen[a] or 0) + 1
        ui.known[a] = nil
        ui.bindDirty = true
      end
    elseif event == "CHAT_MSG_TARGETICONS" then
      if not ui.reveal then return end
      local name, marker
      if not isSecret(a) then name, marker = Lab.MarkerMessage(a, TARGET_ICON_SET) end
      if not name and not isSecret(a) then name, marker = Lab.MarkerMessage(a) end
      revealed("Marker", a, name, marker)
    elseif event == "CHAT_MSG_PING" then
      if not ui.reveal then return end
      revealed("Ping", a, not isSecret(a) and Lab.PingMessage(a, pingFormats()) or nil)
    elseif event == "CHAT_MSG_TEXT_EMOTE" then
      if not ui.reveal then return end
      local sender, me = plain(b, "string"), readableName("player")
      if sender and sender ~= "" and me and not sender:find(me:match("^%S+"), 1, true) then return end
      local name = not isSecret(a) and Lab.EmoteMessage(a, plain(e, "string"), plain(b, "string")) or nil
      revealed("Emote", a, name)
    elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
      if not isSecret(a) then
        local name = Lab.Capture(a, COMBATLOG_XPGAIN_FIRSTPERSON) or Lab.Capture(a, "%s dies, you gain %d experience.")
        if name then learn(name, "xp") end
      end
    elseif event:find("^CHAT_MSG_MONSTER") then
      if not isSecret(b) and type(b) == "string" and b ~= "" and yes(UnitAffectingCombat, "player") then
        learn(b, "chat")
      end
    elseif event == "PLAYER_REGEN_DISABLED" then
      if ui.root and ui.root:IsShown() and not locked() then
        if mode().kind == "name" then
          if nameSignature(pickNames()) ~= ui.nameSig then arm(true) end
        else
          bindRows()
        end
      end
      ui.fight, ui.collecting, ui.seen = {}, true, {}
      learnSeen()
    elseif event == "PLAYER_REGEN_ENABLED" then
      learnMeter()
      local fight = ui.fight
      if #fight > 0 then db().recent[zone()] = fight end
      local seen = {}
      for _, t in pairs(ui.seen) do seen[#seen + 1] = t end
      ui.seen = {}
      if ui.meter and ui.meter.fought then Lab.PairFight(mobs(), seen, ui.meter.fought) end
      ui.bindDirty = true
      after(2, function()
        if ui.fight ~= fight then return end
        ui.collecting = false
        if #fight > 0 then db().recent[zone()] = fight end
      end)
      if ui.pendingClose then
        ui.pendingClose, ui.pendingMode = nil, nil
        shutdown()
      elseif ui.pendingMode then
        local id = ui.pendingMode
        ui.pendingMode = nil
        Lab.Open(id)
      elseif ui.root and ui.root:IsShown() then
        if mode().kind == "name" then apply(mode().id) else bindRows() end
      end
    end
  end)
  local elapsed = 0
  events:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed >= 0.2 then
      elapsed = 0
      refresh()
    end
  end)
end
