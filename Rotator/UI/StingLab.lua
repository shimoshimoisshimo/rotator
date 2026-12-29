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

local ui = { plates = {}, allies = {}, statics = {}, badges = {}, gen = {}, fight = {} }

local function db()
  RotatorDB = RotatorDB or {}
  local cfg = RotatorDB.stingLab
  if type(cfg) ~= "table" then
    cfg = {}
    RotatorDB.stingLab = cfg
  end
  cfg.results = type(cfg.results) == "table" and cfg.results or {}
  if cfg.round ~= Lab.ROUND then
    if next(cfg.results) then cfg.previous = cfg.results end
    cfg.results, cfg.round = {}, Lab.ROUND
  end
  cfg.names = type(cfg.names) == "table" and cfg.names or {}
  cfg.recent = type(cfg.recent) == "table" and cfg.recent or {}
  cfg.mode = Lab.Find(cfg.mode) and cfg.mode or "control"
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

local function learnMeter()
  if locked() then return end
  local report = { found = 0, hidden = 0 }
  ui.meter = report
  if not (C_DamageMeter and Enum and Enum.DamageMeterType and Enum.DamageMeterSessionType) then
    report.missing = true
    return
  end
  local sessionType = Enum.DamageMeterSessionType.Current
  local function take(name)
    if isSecret(name) then report.hidden = report.hidden + 1
    elseif learn(name, "meter") then report.found = report.found + 1 end
  end
  pcall(function()
    local s = C_DamageMeter.GetCombatSessionFromType(sessionType, Enum.DamageMeterType.EnemyDamageTaken)
    if not readable(s) or not readable(s.combatSources) then report.blocked = true return end
    for _, src in ipairs(s.combatSources) do
      if readable(src) then take(src.name) end
    end
  end)
  pcall(function()
    local guid = UnitGUID("player")
    if isSecret(guid) then return end
    local s = C_DamageMeter.GetCombatSessionSourceFromType(sessionType, Enum.DamageMeterType.DamageTaken, guid)
    if not readable(s) or not readable(s.combatSpells) then return end
    for _, spell in ipairs(s.combatSpells) do
      local d = readable(spell) and spell.combatSpellDetails
      if readable(d) and not isSecret(d.isMob) and d.isMob then take(d.unitName) end
    end
  end)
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
  return Lab.Pick(nearbyNames(), db().recent[zone()], names())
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

local function petSlot()
  for i = 1, (NUM_PET_ACTION_SLOTS or 10) do
    local ok, name, _, isToken = pcall(GetPetActionInfo, i)
    if ok and not isSecret(name) and isToken and name == "PET_ACTION_ATTACK" then return i end
  end
  return 1
end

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

local CYCLE = [[
  local n = self:GetAttribute("cyclen")
  if not n or down then return end
  local i = (self:GetAttribute("cyclei") or 0) % n + 1
  self:SetAttribute("cyclei", i)
  self:SetAttribute("*macrotext1", self:GetAttribute("ct" .. i))
  self:SetAttribute("*macrotext2", self:GetAttribute("cc" .. i))
]]

local ATTRS = { "type", "macrotext", "action", "marker", "spell" }

local function clearActions(b)
  for _, attr in ipairs(ATTRS) do
    b:SetAttribute("*" .. attr .. "1", nil)
    b:SetAttribute("*" .. attr .. "2", nil)
  end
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
    id = id, unit = unit, right = button == "RightButton",
    name = row.name, gen = unit and ui.gen[unit],
    primed = yes(SpellIsTargeting),
    targetName = readableName("target"),
    focusName = readableName("focus"),
    petName = readableName("pettarget"),
    petOut = yes(UnitExists, "pet"),
    targetPlate = yes(UnitExists, "target") and plateFor("target") or nil,
  }
  if unit then
    s.plate = plateFor(unit)
    s.mobName = readableName(unit)
    s.target = compare(unit, "target")
    s.pet = compare(unit, "pettarget")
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

local function judge(s)
  local id, unit = s.id, s.unit
  local side = s.right and "right" or "left"
  local where = id == "allies" and unit or nil
  local function out(v, d)
    if v ~= "worked" then d = d .. uiError(s) end
    report(id, v, d, side, where)
  end
  local sent = ui.sent and ui.sent.at >= s.at and ui.sent or nil
  local function cast(mobName)
    out(Lab.JudgeCast({
      sent = sent ~= nil,
      wasTarget = s.target,
      nowTarget = unit and reached(s, "target"),
      sentName = sent and sent.name or nil,
      mobName = mobName or s.mobName,
      targetName = s.targetName,
    }))
  end
  local function byName(name, other, before)
    if before == name then return out("check", "It was already " .. name .. ". Clear it and try again.") end
    if not yes(UnitExists, other) then return out("failed", "Found no " .. name .. ".") end
    local now = readableName(other)
    if now == name then return out("worked", "Reached " .. name .. ".") end
    if now then return out("failed", other .. " is " .. now .. ".") end
    return out("check", "Check that " .. other .. " is " .. name .. ".")
  end
  if unit and s.gen ~= ui.gen[unit] then return out("check", "That mob's nameplate went away.") end

  if id == "control" then
    local ok, index = pcall(GetRaidTargetIndex, unit)
    local marked = ok and (isSecret(index) or index ~= nil)
    if s.right then return out(marked and "failed" or "worked", marked and "Marker stayed." or "Marker cleared.") end
    if s.marked then return out("check", "Already marked. Right-click to clear it.") end
    return out(marked and "worked" or "failed", marked and "Marker placed on that mob." or "No marker appeared.")
  elseif id == "pet" then
    if not s.petOut then return note("Summon your pet first.") end
    return out(Lab.Judge(s.pet, reached(s, "pettarget")))
  elseif id == "pending" then
    if not s.primed then return note("Click Prime Sting first, then click a row while the cursor waits.") end
    return cast()
  elseif id == "allies" then
    if s.right then return cast() end
    return out(Lab.Judge(s.target, reached(s, "target")))
  end

  local name = s.name
  if id == "cycle" then name = ui.cycleNames and ui.cycleNames[s.cycle or 0] end
  if not name then return end
  if id == "namecast" then
    if not s.right then return byName(name, "target", s.targetName) end
    if not sent then return out("failed", "No cast went out for " .. name .. ".") end
    if s.targetName == name then return out("check", "Your target was already " .. name .. ". Target another mob first.") end
    if sent.name == name then return out("worked", "Cast went to " .. name .. ".") end
    if sent.name then return out("failed", "Cast went to " .. sent.name .. ".") end
    return out("check", "A cast went out. Check that it hit " .. name .. ".")
  elseif id == "namefocus" then
    if not s.right then return byName(name, "focus", s.focusName) end
    if not yes(UnitExists, "focus") then return out("failed", "Could not focus " .. name .. ".") end
    if not sent then return out("failed", "Focused, but no cast went out.") end
    if sent.name and sent.name ~= name then return out("failed", "Cast went to " .. sent.name .. ".") end
    if sent.name then return out("worked", "Cast on " .. name .. " through focus.") end
    return out("check", "A cast went out. Check that it hit " .. name .. ".")
  elseif id == "namepet" then
    if not s.right then
      if not s.petOut then return note("Summon your pet first.") end
      return byName(name, "pettarget", s.petName)
    end
    if not yes(UnitExists, "target") then return out("failed", "Assist found no target.") end
    local plate = plateFor("target")
    if plate and plate == s.targetPlate then return out("failed", "Target did not change.") end
    return out("worked", "Assist changed your target.")
  elseif id == "names" or id == "cycle" then
    if not s.right then return byName(name, "target", s.targetName) end
    if not sent then return out("failed", "No cast went out for " .. name .. ".") end
    if sent.name then
      if sent.name == name then return out("worked", "Cast went to " .. name .. ".") end
      return out("failed", "Cast went to " .. sent.name .. ".")
    end
    return out("check", "A cast went out. Check that it hit " .. name .. ".")
  end
end

local function onPreClick(row, button, down)
  if down then return end
  local s = snapshot(row, button)
  s.at = GetTime()
  row.attempt = s
end

local function onPostClick(row, button, down)
  if down then return end
  local s = row.attempt
  row.attempt = nil
  if not s then return end
  if s.id == "cycle" then s.cycle = row.frame:GetAttribute("cyclei") end
  local delay = (s.id == "pet" or s.id == "namepet") and 0.6 or 0.25
  after(delay, function() judge(s) end)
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
  b:SetScript("OnEnter", function()
    row.hovered = true
    if row.unit and mode().id == "allies" then
      local u = row.unit
      after(0.15, function()
        if row.hovered and compare(u, "mouseover") then
          note("Hovering this row sets mouseover, so a [@mouseover] macro works here.")
        end
      end)
    end
  end)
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

local function arm(quiet)
  local m = mode()
  resetLive(ui.plateHeader, ui.plates)
  resetLive(ui.allyHeader, ui.allies)
  ui.staticHeader:Hide()
  ui.prime:Hide()
  for _, row in ipairs(ui.statics) do
    clearActions(row.frame)
    row.frame:SetAttribute("cyclen", nil)
    row.frame:Hide()
    row.name, row.unit = nil, nil
  end
  ui.keys = hoverKeys()
  local spell = H.stingName()
  local ctx = { spell = spell, petSlot = petSlot() }
  if not quiet then note("Try it on a row. Green means it worked, red means it failed.") end

  if m.kind == "plate" then
    for i, row in ipairs(ui.plates) do
      ctx.marker = (i - 1) % 8 + 1
      setActions(row.frame, Lab.Actions(m.id, row.unit, ctx))
    end
    startLive(ui.plateHeader, ui.plates)
    if m.id == "pending" then
      ui.prime:SetAttribute("*type1", "macro")
      ui.prime:SetAttribute("*macrotext1", "/cleartarget\n/cast " .. spell)
      ui.prime:SetAttribute("*type2", "macro")
      ui.prime:SetAttribute("*macrotext2", "/cleartarget\n/cast [@none] " .. spell)
      ui.prime:Show()
    end
  elseif m.kind == "ally" then
    for _, row in ipairs(ui.allies) do
      setActions(row.frame, Lab.Actions(m.id, row.unit, ctx))
    end
    startLive(ui.allyHeader, ui.allies)
  else
    learnQuests()
    local list = pickNames()
    ui.nameSig = nameSignature(list)
    ui.namesDirty = false
    if #list == 0 then
      note("No mob names here yet. Fight a pull, or add one with /rotator lab name <mob name>.")
      return
    end
    ui.staticHeader:Show()
    if m.kind == "cycle" then
      local row = ui.statics[1]
      local b = row.frame
      ui.cycleNames = {}
      for _, entry in ipairs(list) do
        local left, right = Lab.Actions("cycle", nil, { spell = spell, name = entry.name })
        if left then
          local i = #ui.cycleNames + 1
          ui.cycleNames[i] = entry.name
          b:SetAttribute("ct" .. i, left.macrotext)
          b:SetAttribute("cc" .. i, right.macrotext)
        end
      end
      if #ui.cycleNames == 0 then return end
      setActions(b, Lab.Actions("cycle", nil, { spell = spell, name = ui.cycleNames[1] }))
      b:SetAttribute("cyclen", #ui.cycleNames)
      b:SetAttribute("cyclei", 0)
      row.name = ui.cycleNames[1]
      b:Show()
      return
    end
    for i, entry in ipairs(list) do
      local row = ui.statics[i]
      local left, right = Lab.Actions(m.id, nil, { spell = spell, name = entry.name })
      if left then
        setActions(row.frame, left, right)
        row.name, row.source = entry.name, entry.source
        row.frame:Show()
      end
    end
    if m.id == "names" and ui.meter and not quiet then
      local r = ui.meter
      if r.missing then note("Damage meter is unavailable.")
      elseif r.blocked then note("Damage meter data was hidden.")
      else note(string.format("Damage meter after the last fight: %d names read, %d hidden.", r.found, r.hidden)) end
    end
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
  row.cue:SetText(unit)
  H.setGlow(row.glow, unit, "target")
  if not locked() then ensureAura(row) end
  if row.frame.aura then
    local gen = ui.gen[unit]
    H.bindAura(row.frame, unit, row.shownGen ~= gen)
    row.shownGen = gen
  end
  placeBadge(slot, unit, row.hovered)
end

local function refresh()
  if not ui.root or not ui.root:IsShown() then return end
  local m = mode()
  local shown = {}
  if m.kind == "plate" or m.kind == "ally" then
    local list = m.kind == "plate" and ui.plates or ui.allies
    local header = m.kind == "plate" and ui.plateHeader or ui.allyHeader
    if header:IsShown() and not locked() then SecureHandlerExecute(header, LAYOUT) end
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
      ui.empty:SetText(m.kind == "ally" and "No pet, party, focus, or boss targets right now."
        or "No enemy nameplates nearby. Turn on enemy nameplates.")
    else
      ui.empty:Hide()
    end
  else
    ui.empty:Hide()
    if not locked() then
      local now = GetTime()
      if not ui.namesAt or now - ui.namesAt > 1 then
        ui.namesAt = now
        if nameSignature(pickNames()) ~= ui.nameSig then arm(true) end
      end
    end
    for i, row in ipairs(ui.statics) do
      if row.frame:IsShown() and row.name then
        row.number:SetText(tostring(i))
        if m.kind == "cycle" then
          local n = #ui.cycleNames
          local nextI = (row.frame:GetAttribute("cyclei") or 0) % n + 1
          row.label:SetText("Next: " .. ui.cycleNames[nextI])
          row.cue:SetText(nextI .. "/" .. n)
        else
          row.label:SetText(row.name)
          row.cue:SetText(row.source or "")
        end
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
  ui.allyHeader = liveHeader("RotatorStingLabAlly", ui.allies, Lab.ALLIES)
  ui.staticHeader = newHeader("RotatorStingLabName")
  for i = 1, ROWS do
    local row = secureRow(ui.staticHeader, "RotatorStingLabName" .. i, nil)
    row.frame:SetPoint("TOPLEFT", ui.staticHeader, "TOPLEFT", 0, -(i - 1) * STEP)
    row.area:Hide()
    ui.statics[i] = row
  end
  SecureHandlerWrapScript(ui.statics[1].frame, "OnClick", ui.staticHeader, CYCLE)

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
  prime:SetText("Prime Sting")
  prime:RegisterForClicks("AnyUp")
  prime:SetAttribute("useOnKeyDown", false)
  prime:HookScript("PostClick", function(_, button)
    local at = GetTime()
    after(0.1, function()
      if yes(SpellIsTargeting) then note("Sting is waiting for a target. Click a row.")
      elseif button == "LeftButton" then note("Sting did not wait for a target. Try right-clicking Prime Sting." .. uiError({ at = at }))
      else note("Sting did not wait for a target." .. uiError({ at = at })) end
    end)
  end)
  prime:Hide()
  ui.prime = prime

  for i = 1, 12 do ensureAura(ui.plates[i]) end
  for i = 1, 5 do ensureAura(ui.allies[i]) end
  root:Hide()
end

local function shutdown()
  resetLive(ui.plateHeader, ui.plates)
  resetLive(ui.allyHeader, ui.allies)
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
  local results = db().previous or {}
  say("first round results")
  for _, m in ipairs(Lab.RETIRED) do
    print(string.format("  %s: %s", m.title, Lab.Summary(results[m.id])))
  end
  for _, m in ipairs(Lab.MODES) do
    if results[m.id] then print(string.format("  %s: %s", m.title, Lab.Summary(results[m.id]))) end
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
    say("Forgot the names learned in " .. zone() .. ".")
    if ui.root and ui.root:IsShown() and not locked() then apply(mode().id) end
  else
    Lab.Select(arg)
  end
end

function Lab.Init()
  if ui.events or not ns.isHunter then return end
  local events = CreateFrame("Frame")
  ui.events = events
  for _, event in ipairs({
    "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "UI_ERROR_MESSAGE", "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_EMOTE",
  }) do
    pcall(events.RegisterEvent, events, event)
  end
  pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SENT", "player")
  events:SetScript("OnEvent", function(_, event, a, b)
    if event == "UNIT_SPELLCAST_SENT" then
      ui.sent = { at = GetTime(), name = (not isSecret(b) and type(b) == "string" and b ~= "") and b or nil }
    elseif event == "UI_ERROR_MESSAGE" then
      ui.err = { at = GetTime(), text = (not isSecret(b) and type(b) == "string") and b or nil }
    elseif event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
      if a and not isSecret(a) then ui.gen[a] = (ui.gen[a] or 0) + 1 end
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
        local kind = mode().kind
        if (kind == "name" or kind == "cycle") and nameSignature(pickNames()) ~= ui.nameSig then arm(true) end
      end
      ui.fight, ui.collecting = {}, true
      learnSeen()
    elseif event == "PLAYER_REGEN_ENABLED" then
      learnMeter()
      local fight = ui.fight
      if #fight > 0 then db().recent[zone()] = fight end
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
        local kind = mode().kind
        if kind == "name" or kind == "cycle" then apply(mode().id) end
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
