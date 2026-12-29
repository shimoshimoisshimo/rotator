local ADDON_NAME, ns = ...

local Lab = ns.StingLab
local StingList = ns.StingList
local H = StingList.Helpers
local Data = ns.Data

local isSecret, ask, yes = H.isSecret, H.ask, H.yes
local plateFor, sameUnit, readableName = H.plateFor, H.sameUnit, H.readableName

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

local ui = { plates = {}, allies = {}, statics = {}, pins = {}, badges = {}, gen = {} }

local function db()
  RotatorDB = RotatorDB or {}
  local cfg = RotatorDB.stingLab
  if type(cfg) ~= "table" then
    cfg = {}
    RotatorDB.stingLab = cfg
  end
  cfg.results = type(cfg.results) == "table" and cfg.results or {}
  cfg.names = type(cfg.names) == "table" and cfg.names or {}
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
      if name then
        local known = false
        for _, n in ipairs(names()) do if n.name == name then known = true break end end
        if not known then learn(name, "seen") end
      end
    end
  end
end

-- Results ----------------------------------------------------------------------

local function paintTally()
  if not ui.tally then return end
  ui.tally:SetText("So far: " .. Lab.Summary(db().results[mode().id]))
end

local function report(id, verdict, detail)
  local combat = locked()
  Lab.Tally(db().results, id, verdict, detail, combat)
  local m = Lab.Find(id)
  local c = COLORS[verdict]
  local hex = string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
  say(m.title .. ": " .. hex .. LABELS[verdict] .. "|r " .. detail .. (combat and " (in combat)" or ""))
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

local function stingSlot()
  local want = H.stingName():lower()
  for slot = 1, 180 do
    local ok, kind, id = pcall(GetActionInfo, slot)
    if ok and kind == "spell" and id and not isSecret(id) then
      if Data.STING_IDS[id] then return slot end
      local name = C_Spell and ask(C_Spell.GetSpellName, id)
      if type(name) == "string" and name:lower() == want then return slot end
    end
  end
end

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

local ATTRS = { "type", "macrotext", "action", "marker" }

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
  local s = {
    id = id, unit = unit, right = button == "RightButton",
    name = row.name, gen = unit and ui.gen[unit],
    primed = yes(SpellIsTargeting),
    hadTarget = yes(UnitExists, "target"),
    targetName = readableName("target"),
    petOut = yes(UnitExists, "pet"),
  }
  if unit then
    s.mobName = readableName(unit)
    s.target = compare(unit, "target")
    s.focus = compare(unit, "focus")
    s.pet = compare(unit, "pettarget")
    s.victim = yes(UnitExists, unit .. "target")
    s.chain = yes(UnitExists, unit .. "targettarget")
    if id == "chain" then
      s.assistBefore = compare(unit .. "target", "target")
      s.chainBefore = compare(unit .. "targettarget", "target")
    end
    local ok, index = pcall(GetRaidTargetIndex, unit)
    s.marked = ok and (isSecret(index) or index ~= nil)
  end
  return s
end

local function judge(s)
  local id, unit = s.id, s.unit
  local function out(v, d) report(id, v, d) end
  local function cast()
    local sent = ui.sent
    local fresh = sent and sent.at >= s.at
    out(Lab.JudgeCast({
      sent = fresh and true or false,
      wasTarget = s.target,
      nowTarget = unit and compare(unit, "target"),
      sentName = fresh and sent.name or nil,
      mobName = s.mobName or s.name,
      targetName = s.targetName,
    }))
  end
  if unit and s.gen ~= ui.gen[unit] then return out("check", "That mob's nameplate went away.") end

  if id == "control" then
    local ok, index = pcall(GetRaidTargetIndex, unit)
    local marked = ok and (isSecret(index) or index ~= nil)
    if s.right then return out(marked and "failed" or "worked", marked and "Marker stayed." or "Marker cleared.") end
    if s.marked then return out("check", "Already marked. Right-click to clear it.") end
    return out(marked and "worked" or "failed", marked and "Marker placed on that mob." or "No marker appeared.")
  elseif id == "focus" then
    return out(Lab.Judge(s.focus, compare(unit, "focus")))
  elseif id == "pet" then
    if not s.petOut then return out("check", "Summon your pet first.") end
    return out(Lab.Judge(s.pet, compare(unit, "pettarget")))
  elseif id == "attack" or id == "spelling" then
    return out(Lab.Judge(s.target, compare(unit, "target")))
  elseif id == "action" then
    return cast()
  elseif id == "pending" then
    if not s.primed then return out("check", "Click Prime Sting first.") end
    return cast()
  elseif id == "chain" then
    if s.right then
      if not s.chain then return out("check", "That mob has no target's target right now.") end
      return out(Lab.Judge(s.chainBefore, compare(unit .. "targettarget", "target")))
    end
    if not s.victim then return out("check", "That mob is not attacking anyone.") end
    return out(Lab.Judge(s.assistBefore, compare(unit .. "target", "target")))
  elseif id == "allies" then
    if s.right then return cast() end
    return out(Lab.Judge(s.target, compare(unit, "target")))
  elseif id == "names" or id == "cycle" or id == "nametoken" then
    local name = s.name
    if id == "cycle" then name = ui.cycleNames and ui.cycleNames[s.cycle or 0] end
    if not name then return end
    if s.right then
      local sent = ui.sent
      if not (sent and sent.at >= s.at) then return out("failed", "No cast went out for " .. name .. ".") end
      if sent.name then
        if sent.name == name then return out("worked", "Cast went to " .. name .. ".") end
        return out("failed", "Cast went to " .. sent.name .. ".")
      end
      return out("check", "A cast went out. Check that it hit " .. name .. ".")
    end
    if not yes(UnitExists, "target") then return out("failed", "Found no " .. name .. ".") end
    local now = readableName("target")
    if now == name then return out("worked", "Targeted " .. name .. ".") end
    if now then return out("failed", "Target is " .. now .. ".") end
    return out("check", "Check that your target is " .. name .. ".")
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
  if s.unit and not yes(UnitExists, s.unit) then return end
  local delay = (s.id == "pet" and 0.6) or 0.25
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

-- Pinning ----------------------------------------------------------------------

local function unpin(row)
  local plate = row.pinned
  row.pinned, row.unit = nil, nil
  if plate then
    pcall(function()
      plate:ClearAllPoints()
      if row.parent and plate:GetParent() ~= row.parent then plate:SetParent(row.parent) end
    end)
  end
  row.parent = nil
end

local function pin(row, unit)
  local plate = plateFor(unit)
  if not plate then return false end
  row.unit = unit
  row.parent = plate:GetParent()
  local ok, err = pcall(function()
    plate:ClearAllPoints()
    plate:SetPoint("CENTER", row.frame, "CENTER", 0, 0)
  end)
  if not ok then
    ok, err = pcall(function()
      plate:SetParent(row.frame)
      plate:ClearAllPoints()
      plate:SetPoint("CENTER", row.frame, "CENTER", 0, 0)
    end)
  end
  row.pinned = plate
  if not ok then
    unpin(row)
    if not ui.pinError then
      ui.pinError = true
      report("pin", "failed", "The game refused to move the nameplate.")
    end
    return false
  end
  return true
end

-- Mode switching ---------------------------------------------------------------

local function arm()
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
  for _, row in ipairs(ui.pins) do
    unpin(row)
    row.frame:Hide()
  end
  ui.pinError = nil
  ui.keys = hoverKeys()
  local spell = H.stingName()
  local ctx = { spell = spell, slot = stingSlot(), petSlot = petSlot() }
  note("Try it on a row. Green means it worked, red means it failed.")

  if m.kind == "plate" then
    if m.id == "action" and not ctx.slot then
      note("Put Serpent Sting itself (not a macro) on an action bar, then pick this test again.")
      return
    end
    for i, row in ipairs(ui.plates) do
      ctx.marker = (i - 1) % 8 + 1
      setActions(row.frame, Lab.Actions(m.id, row.unit, ctx))
    end
    startLive(ui.plateHeader, ui.plates)
    if m.id == "pending" then
      ui.prime:SetAttribute("*type1", "macro")
      ui.prime:SetAttribute("*macrotext1", "/cleartarget\n/cast [@none] " .. spell)
      ui.prime:Show()
    end
  elseif m.kind == "ally" then
    for _, row in ipairs(ui.allies) do
      setActions(row.frame, Lab.Actions(m.id, row.unit, ctx))
    end
    startLive(ui.allyHeader, ui.allies)
  elseif m.kind == "pin" then
    note("Hover a row. If the mob lights up as your mouseover, it worked.")
  else
    learnMeter()
    learnQuests()
    local list = names()
    ui.namesDirty = false
    if #list == 0 then
      note("No names learned here yet. Fight a pull, or add one with /rotator lab name <mob name>.")
      return
    end
    ui.staticHeader:Show()
    if m.kind == "cycle" then
      local row = ui.statics[1]
      local b = row.frame
      ui.cycleNames = {}
      for _, entry in ipairs(list) do
        local left, right = Lab.Actions("cycle", nil, { spell = spell, name = entry.name })
        if left and #ui.cycleNames < ROWS then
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
    local usable = 0
    for i = 1, ROWS do
      local entry = list[i]
      if not entry then break end
      local row = ui.statics[i]
      local left, right = Lab.Actions(m.id, nil, { spell = spell, name = entry.name })
      if left then
        setActions(row.frame, left, right)
        row.name, row.source = entry.name, entry.source
        row.frame:Show()
        if m.kind == "nametoken" then
          local exists = yes(UnitExists, entry.name)
          local cond = ask(SecureCmdOptionParse, "[@" .. entry.name .. ",exists]yes;no")
          row.token = exists or cond == "yes"
          if row.token then usable = usable + 1 end
        end
      end
    end
    if m.kind == "nametoken" then
      if usable > 0 then report("nametoken", "worked", usable .. " names answered as unit tokens.")
      else report("nametoken", "failed", "No learned name answered as a unit token.") end
    elseif ui.meter then
      local r = ui.meter
      if r.missing then note("Damage meter is unavailable. Using other learned names.")
      elseif r.blocked then note("Damage meter data was hidden. Using other learned names.")
      else note(string.format("Damage meter: %d names read, %d hidden.", r.found, r.hidden)) end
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
    b:SetPoint("RIGHT", plate, "LEFT", -4, 0)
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

local function paintPins()
  local used = {}
  for _, row in ipairs(ui.pins) do
    if row.unit then
      if not yes(UnitExists, row.unit) or plateFor(row.unit) ~= row.pinned then
        unpin(row)
      else
        used[row.unit] = true
      end
    end
  end
  if not ui.pinError then
    local n = 1
    for _, row in ipairs(ui.pins) do
      if not row.unit then
        while n <= StingList.MAX_PLATES do
          local unit = "nameplate" .. n
          n = n + 1
          if not used[unit] and yes(UnitExists, unit) and yes(UnitCanAttack, "player", unit) and not yes(UnitIsDead, unit) then
            if pin(row, unit) then used[unit] = true end
            break
          end
        end
        if ui.pinError then break end
      end
    end
  end
  for i, row in ipairs(ui.pins) do
    if row.unit then
      row.frame:Show()
      row.number:SetText(tostring(i))
      local ok, name = pcall(UnitName, row.unit)
      if ok then pcall(row.label.SetText, row.label, name) end
      row.cue:SetText(row.unit)
      local over = row.frame:IsMouseOver()
      if over and not row.over then
        row.overAt = GetTime()
        row.judged = false
      end
      row.over = over
      if over and not row.judged and GetTime() - row.overAt > 0.4 then
        row.judged = true
        local hit = compare(row.unit, "mouseover")
        if hit then report("pin", "worked", "The pinned nameplate answered the mouse.")
        elseif hit == nil then report("pin", "check", "Look whether the mob is highlighted.")
        else report("pin", "failed", "Hovering the row did not reach the mob.") end
      end
    else
      row.frame:Hide()
    end
  end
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
  elseif m.kind == "pin" then
    ui.empty:Hide()
    paintPins()
  else
    ui.empty:Hide()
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
          if m.kind == "nametoken" then row.cue:SetText(row.token and "token ok" or "no token")
          else row.cue:SetText(row.source or "") end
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
    local p = {}
    local f = CreateFrame("Frame", nil, root)
    H.silence(f)
    decorate(p, f)
    p.area:Hide()
    f:SetPoint("TOPLEFT", root, "TOPLEFT", 10, -TOP - (i - 1) * STEP)
    f:Hide()
    ui.pins[i] = p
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
  prime:HookScript("PostClick", function()
    after(0.1, function()
      if yes(SpellIsTargeting) then note("Sting is waiting for a target. Click a row.")
      else report("pending", "check", "Sting did not wait for a target.") end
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
  for _, row in ipairs(ui.pins) do unpin(row) row.frame:Hide() end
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
    print(string.format("  %d. %s (%s): %s", i, m.title, m.id, Lab.Summary(r)))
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
  elseif arg == "clear" then Lab.ClearResults()
  elseif arg == "name" then
    local name = StingList.SafeName(value)
    if not name then say("Try /rotator lab name Defias Thug") return end
    learn(name, "typed")
    say("Added " .. name .. " for " .. zone() .. ".")
    if ui.root and ui.root:IsShown() and not locked() then apply(mode().id) end
  elseif arg == "forget" then
    db().names[zone()] = {}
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
    "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_EMOTE",
  }) do
    pcall(events.RegisterEvent, events, event)
  end
  pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SENT", "player")
  events:SetScript("OnEvent", function(_, event, a, b)
    if event == "UNIT_SPELLCAST_SENT" then
      ui.sent = { at = GetTime(), name = (not isSecret(b) and type(b) == "string" and b ~= "") and b or nil }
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
      learnSeen()
      if ui.root and ui.root:IsShown() and ui.namesDirty and not locked() then
        local kind = mode().kind
        if kind == "name" or kind == "cycle" or kind == "nametoken" then apply(mode().id) end
      end
    elseif event == "PLAYER_REGEN_ENABLED" then
      learnMeter()
      if ui.pendingClose then
        ui.pendingClose, ui.pendingMode = nil, nil
        shutdown()
      elseif ui.pendingMode then
        local id = ui.pendingMode
        ui.pendingMode = nil
        Lab.Open(id)
      elseif ui.root and ui.root:IsShown() then
        local kind = mode().kind
        if kind == "name" or kind == "cycle" or kind == "nametoken" then apply(mode().id) end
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
