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

local ui = { plates = {}, byUnit = {}, badges = {}, gen = {}, known = {}, copy = {}, skip = {}, quiet = 1, fight = {}, killed = {} }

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
    cfg.mode = "flow"
  end
  cfg.looks = type(cfg.looks) == "table" and cfg.looks or {}
  cfg.mode = Lab.Find(cfg.mode) and cfg.mode or "flow"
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

local function knownName(unit)
  local k = ui.known[unit]
  if k and k.gen == ui.gen[unit] then return k.name end
end

local function unitForPlate(plate)
  if not plate then return nil end
  for n = 1, StingList.MAX_PLATES do
    local unit = "nameplate" .. n
    if yes(UnitExists, unit) and plateFor(unit) == plate then return unit end
  end
end

local function slotOf(unit)
  local row = unit and ui.byUnit[unit]
  return row and row.frame:GetAttribute("slot") or nil
end

-- Looks ------------------------------------------------------------------------

local function zone()
  local ok, name, kind = pcall(GetInstanceInfo)
  if ok and not isSecret(name) and type(name) == "string" and kind ~= "none" then return name end
  local z = ask(GetRealZoneText) or ask(GetZoneText)
  return type(z) == "string" and z ~= "" and z or "world"
end

local function looks()
  local cfg = db()
  local key = zone()
  cfg.looks[key] = type(cfg.looks[key]) == "table" and cfg.looks[key] or {}
  return cfg.looks[key]
end

local function plain(v, kind)
  if v == nil or isSecret(v) or type(v) ~= kind then return nil end
  return v
end

local function readable(t)
  if t == nil or isSecret(t) or type(t) ~= "table" then return false end
  if canaccesstable and not yes(canaccesstable, t) then return false end
  return true
end

local function enemy(unit)
  return yes(UnitExists, unit) and yes(UnitCanAttack, "player", unit) and not yes(UnitIsDead, unit)
    and not yes(UnitIsPlayer, unit)
end

local function lookOf(unit)
  local flags = {}
  if yes(UnitIsBossMob, unit) then flags[#flags + 1] = "boss" end
  if yes(UnitIsLieutenant, unit) then flags[#flags + 1] = "lt" end
  if yes(UnitIsMinion, unit) then flags[#flags + 1] = "minion" end
  if yes(UnitIsQuestBoss, unit) then flags[#flags + 1] = "quest" end
  local widget, bar = ask(UnitWidgetSet, unit), ask(UnitPowerBarID, unit)
  return Lab.Look({
    level = plain(ask(UnitLevel, unit), "number"),
    kind = plain(ask(UnitClassification, unit), "string"),
    power = plain(ask(UnitPowerType, unit), "number"),
    flags = table.concat(flags, ","),
    faction = plain(ask(UnitFactionGroup, unit), "string") or "",
    extra = tostring(plain(widget, "number") or 0) .. "/" .. tostring(plain(bar, "number") or 0),
  })
end

local function remember(unit, name, gen)
  gen = gen or ui.gen[unit]
  if ui.gen[unit] ~= gen or not enemy(unit) then return false end
  ui.known[unit] = { name = name, gen = gen }
  ui.skip[unit] = nil
  Lab.LearnLook(looks(), lookOf(unit), name)
  ui.dirty = true
  return true
end

local function reusedName(unit)
  if mode().id ~= "reuse" or ui.skip[unit] then return nil end
  return (Lab.LookName(looks(), lookOf(unit)))
end

local function sampleFight()
  for n = 1, StingList.MAX_PLATES do
    local unit = "nameplate" .. n
    if enemy(unit) and yes(UnitAffectingCombat, unit) then
      ui.fight[lookOf(unit) or "?"] = true
    end
  end
end

local function meterNames(into)
  if not (C_DamageMeter and Enum and Enum.DamageMeterType and Enum.DamageMeterSessionType) then return end
  pcall(function()
    local s = C_DamageMeter.GetCombatSessionFromType(Enum.DamageMeterSessionType.Current, Enum.DamageMeterType.EnemyDamageTaken)
    if not readable(s) or not readable(s.combatSources) then return end
    for _, src in ipairs(s.combatSources) do
      local name = readable(src) and StingList.SafeName(plain(src.name, "string"))
      if name then into[name] = true end
    end
  end)
end

-- Results ----------------------------------------------------------------------

local function paintTally()
  if not ui.tally then return end
  ui.tally:SetText("So far: " .. Lab.Summary(db().results[mode().id]))
end

local function report(id, verdict, detail, side)
  local combat = locked()
  Lab.Tally(db().results, id, verdict, detail, combat, side)
  local m = Lab.Find(id)
  local c = COLORS[verdict]
  local hex = string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
  say(m.title .. " [" .. side .. "]: " .. hex .. LABELS[verdict] .. "|r " .. detail .. (combat and " (in combat)" or ""))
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

-- Secure layout --------------------------------------------------------------------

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

local function clearActions(b)
  for _, attr in ipairs({ "type", "macrotext" }) do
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
end

-- Attempts ---------------------------------------------------------------------

local function uiError(s)
  local e = ui.err
  if e and e.at >= s.at and e.text then return " Game said: " .. e.text end
  return ""
end

local function pingCooldown()
  if not (C_Ping and C_Ping.GetCooldownInfo) then return false end
  local ok, info = pcall(C_Ping.GetCooldownInfo)
  if not ok or info == nil or isSecret(info) or type(info) ~= "table" then return false end
  local ok2, left = pcall(function()
    local stop = info.endTimeMs
    if stop == nil or isSecret(stop) then return false end
    return GetTime() * 1000 < stop
  end)
  return ok2 and left == true
end

local function judgePing(r)
  if ui.reveal == r then ui.reveal = nil end
  if r.overlap then
    return report(r.id, "check", "Two pings overlapped. Wait for each name before pinging the next row.", "ping")
  end
  if r.name then
    local where = r.hiddenName and "" or " (names are readable here)"
    local tail = locked() and ". It can be used after combat." or ". Now left-click to target or right-click to Sting."
    return report(r.id, "worked", "Ping named row " .. tostring(r.slot or "?") .. " " .. r.name .. where .. tail, "ping")
  end
  local why
  if C_Ping and C_Ping.IsPingSystemEnabled and ask(C_Ping.IsPingSystemEnabled) == false then
    why = "Pings are turned off here."
  elseif r.hidden then why = "The ping message arrived, but its text was hidden."
  elseif r.raw then why = "The ping message had no mob name: " .. r.raw
  elseif r.cooldown then why = "Pings were on cooldown. Wait a moment and try again."
  else why = "No ping message arrived." end
  report(r.id, r.raw and "check" or "failed", why .. uiError(r), "ping")
end

local function startPing(row)
  local unit = row.unit
  local last = ui.reveal
  local overlap = last and not last.name and GetTime() - last.at < 1.2
  if overlap then last.overlap = true end
  local r = {
    id = mode().id, unit = unit, gen = ui.gen[unit], at = GetTime(), slot = slotOf(unit),
    hiddenName = readableName(unit) == nil, cooldown = pingCooldown(), overlap = overlap,
  }
  ui.reveal = r
  return r
end

local function judge(s)
  local unit = s.unit
  local side = s.right and "right" or "left"
  if s.twin then side = side .. "-same" end
  if s.reused then side = "reuse-" .. side end
  local function out(v, d)
    if v ~= "worked" then d = d .. uiError(s) end
    report(s.id, v, d, side)
  end
  if s.gen ~= ui.gen[unit] then return out("check", "That mob's nameplate went away.") end
  if s.stale then return note("That row's mob changed during combat. Ping it again after combat.") end

  local any = yes(UnitExists, "target")
  local hit = compare(unit, "target")
  local other = any and not hit and unitForPlate(plateFor("target")) or nil
  local otherName = other and (knownName(other) or reusedName(other))
  local sent = ui.sent and ui.sent.at >= s.at

  if s.id == "twins" and not s.right then
    if not any then return out("failed", s.name .. " was not found.") end
    local now = unitForPlate(plateFor("target"))
    local where = "row " .. tostring(slotOf(now) or "?")
    if not s.before or knownName(s.before) ~= s.name then
      return note("Targeted " .. where .. ". Left-click again to step to the next " .. s.name .. ".")
    end
    if now and now ~= s.before then
      return out("worked", "Stepped from row " .. tostring(slotOf(s.before) or "?") .. " to " .. where .. ".")
    end
    return out("failed", "Stayed on " .. where .. ".")
  end

  local v, d = Lab.Judge({
    name = s.name, hit = hit, cast = s.right, sent = sent, any = any,
    other = slotOf(other), twin = otherName == s.name,
  })
  if s.id == "twins" then
    d = d .. " (copy " .. s.copy .. ")"
    local reached = hit and unit or (otherName == s.name and other or nil)
    if reached then
      ui.copy[s.name] = ui.copy[s.name] or {}
      local order = ui.copy[s.name]
      for k, u in pairs(order) do
        if u == reached then order[k] = nil end
      end
      order[s.copy] = reached
      ui.dirty = true
      if reached ~= unit and not locked() then d = d .. " Copies reassigned for the next try." end
    end
  end
  if s.reused and not (s.right and not sent) then
    if hit then
      remember(unit, s.name, s.gen)
    elseif other and lookOf(other) == lookOf(unit) then
      v, d = "check", "Reused " .. s.name .. " reached row " .. tostring(slotOf(other) or "?") .. ", which looks the same."
    elseif hit == false then
      ui.skip[unit] = true
      ui.dirty = true
      d = "Reused " .. d .. (locked() and "" or " Ping this row to correct it.")
    end
  end
  out(v, d)
end

local function slash(key, fallback)
  local cmd = _G[key]
  return type(cmd) == "string" and cmd:match("^/%S+$") and cmd or fallback
end

local function quietCommand()
  local c = Lab.QUIET[ui.quiet]
  return { id = c.id, command = slash(c.slash, c.fallback) }
end

--- True when a group member's name could be mistaken for the unit token.
local function groupClash(unit)
  local raid = yes(IsInRaid)
  local count = plain(ask(GetNumGroupMembers), "number") or 0
  for i = 1, count do
    local member = (raid and "raid" or "party") .. i
    if yes(UnitExists, member) then
      local name = readableName(member)
      if not name then return true end
      name = name:lower()
      local first = name:match("^%S+") or name
      if unit:sub(1, #first) == first or first:sub(1, #unit) == unit then return true end
    end
  end
  return false
end

local function quietFormats()
  local out = {}
  for _, r in ipairs(Lab.QUIET_REPLIES) do
    local fmt = _G[r[1]]
    out[#out + 1] = type(fmt) == "string" and fmt or r[2]
  end
  return out
end

local function whisperText()
  return Lab.WhisperText(readableName("player"), slash("SLASH_WHISPER1", "/cw"))
end

local function startProbe(unit, kind, side)
  local p = { id = mode().id, unit = unit, gen = ui.gen[unit], at = GetTime(), kind = kind, side = side, replies = {} }
  ui.probe = p
  return p
end

local function judgeProbe(p)
  if ui.probe == p then ui.probe = nil end
  local slot = tostring(slotOf(p.unit) or "?")
  if p.name then
    return report(p.id, "worked", p.side .. " named row " .. slot .. " " .. p.name .. ".", p.side)
  end
  if p.hidden then return report(p.id, "failed", p.side .. " replied, but the text was hidden.", p.side) end
  if #p.replies > 0 then
    return report(p.id, "failed", p.side .. " gave no name: " .. table.concat(p.replies, " / "), p.side)
  end
  report(p.id, "failed", p.side .. " gave no reply.", p.side)
end

local function onReply(text, direct)
  local p = ui.probe
  if not p or p.kind ~= "quiet" or p.name or GetTime() - p.at > 1.5 then return end
  if isSecret(text) then p.hidden = true return end
  if type(text) ~= "string" or text == "" then return end
  local name = direct and StingList.SafeName(Lab.Plain(text)) or Lab.QuietMessage(text, quietFormats(), p.unit)
  if name then
    p.name = name
    remember(p.unit, name, p.gen)
  elseif #p.replies < 3 then
    p.replies[#p.replies + 1] = Lab.Plain(text)
  end
end

local function onWhisper(text)
  local p = ui.probe
  if not p or p.kind ~= "whisper" or p.name or GetTime() - p.at > 2 then return end
  if isSecret(text) then p.hidden = true return end
  if type(text) ~= "string" or text:sub(1, #Lab.WHISPER_TAG) ~= Lab.WHISPER_TAG then return end
  local name = Lab.WhisperMessage(text)
  if not name then
    p.replies[#p.replies + 1] = text
    return
  end
  p.name = name
  remember(p.unit, name, p.gen)
end

local function onCastTarget(text)
  if not ui.root or not ui.root:IsShown() or mode().id ~= "whisper" then return end
  if not enemy("target") then return end
  if yes(UnitExists, "mouseover") and compare("mouseover", "target") ~= true then return end
  local unit = unitForPlate(plateFor("target"))
  if not unit then return end
  if isSecret(text) then
    if not ui.castHidden then
      ui.castHidden = true
      report("whisper", "failed", "The cast's target name was hidden.", "cast")
    end
    return
  end
  local name = StingList.SafeName(text)
  if not name or knownName(unit) == name then return end
  remember(unit, name)
  report("whisper", "worked", "The cast named row " .. tostring(slotOf(unit) or "?") .. " " .. name .. ".", "cast")
end

local function onPreClick(row, button, down)
  if down then return end
  local unit = row.unit
  local id = mode().id
  if id == "quiet" then
    if not enemy(unit) then return end
    if groupClash(unit) then
      note("Skipped: a group member's name could match " .. unit .. ".")
      return
    end
    if button == "RightButton" then
      local p = startProbe(unit, "quiet", "trade-inspect")
      row.attempt = { probe = p }
      if InitiateTrade then pcall(InitiateTrade, unit) end
      if NotifyInspect then pcall(NotifyInspect, unit) end
      return
    end
    if not row.quiet or not row.frame:GetAttribute("bound") then return end
    row.attempt = { probe = startProbe(unit, "quiet", row.quiet) }
    ui.quiet = ui.quiet % #Lab.QUIET + 1
    ui.dirty = true
    return
  end
  if not row.name then
    if knownName(unit) then
      note(knownName(unit) .. " can be used after combat.")
      return
    end
    if id == "whisper" then
      if not row.whisper or not row.frame:GetAttribute("bound") then
        note(locked() and "Whisper only works out of combat." or "Target this row's mob first, then click the row.")
        return
      end
      if compare(unit, "target") ~= true then
        note("Your target changed. Click again.")
        ui.dirty = true
        return
      end
      row.attempt = { probe = startProbe(unit, "whisper", "whisper") }
      return
    end
    row.attempt = { ping = startPing(row) }
    return
  end
  local c = ui.copies and ui.copies[unit]
  row.attempt = {
    id = mode().id, unit = unit, gen = ui.gen[unit], at = GetTime(),
    right = button == "RightButton", name = row.name, copy = row.copy or 1,
    twin = c and c.total > 1 or false,
    reused = row.reused,
    stale = not row.frame:GetAttribute("bound"),
    before = yes(UnitExists, "target") and unitForPlate(plateFor("target")) or nil,
  }
end

local function onPostClick(row, button, down)
  if down then return end
  local s = row.attempt
  row.attempt = nil
  if not s then return end
  if s.ping then
    after(1.2, function() judgePing(s.ping) end)
  elseif s.probe then
    after(s.probe.kind == "whisper" and 1.5 or 1.0, function() judgeProbe(s.probe) end)
  else
    after(0.25, function() judge(s) end)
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

local function onPing(text)
  local r = ui.reveal
  if not r or r.name or r.overlap or GetTime() - r.at > 1.5 then return end
  if isSecret(text) then r.hidden = true return end
  local name = Lab.PingMessage(text, pingFormats())
  if not name then
    r.raw = Lab.Plain(text)
    return
  end
  r.name = name
  remember(r.unit, name, r.gen)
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

-- Binding ----------------------------------------------------------------------

local function rowName(unit)
  local name = knownName(unit)
  if name then return name, false end
  if yes(UnitExists, unit) then
    name = reusedName(unit)
    if name then return name, true end
  end
end

local function shownRows()
  local list = {}
  for _, row in ipairs(ui.plates) do
    local slot = row.frame:GetAttribute("slot")
    if slot and yes(UnitExists, row.unit) then
      list[#list + 1] = { unit = row.unit, name = (rowName(row.unit)), slot = slot, row = row }
    end
  end
  table.sort(list, function(a, b) return a.slot < b.slot end)
  return list
end

local function bindRow(row, name, copy, reused)
  local m = mode()
  local unit = row.unit
  local quiet, whisper
  if m.id == "quiet" then
    name, reused = nil, false
    if not ui.entering and enemy(unit) and not groupClash(unit) then quiet = quietCommand() end
  elseif m.id == "whisper" and not name and not ui.entering and enemy(unit) and compare(unit, "target") == true then
    whisper = whisperText()
  end
  local key = table.concat({ m.id, tostring(ui.gen[unit]), name or "", tostring(copy or 1),
    reused and "r" or "", quiet and quiet.id or "", whisper or "" }, "|")
  if row.key == key and (not row.bound or row.frame:GetAttribute("bound")) then return end
  row.key = key
  local ctx = { spell = ui.spell, name = name, copy = copy, quiet = quiet, whisper = whisper }
  local left, right = Lab.Actions(m.id, unit, ctx)
  if not left and name then
    copy = 1
    left, right = Lab.Actions(m.id, unit, { spell = ui.spell, name = name, copy = 1 })
  end
  if not left then
    name, reused, whisper = nil, false, nil
    left, right = Lab.Actions(m.id, unit, { spell = ui.spell })
  end
  row.name, row.copy, row.reused = name, copy or 1, reused or false
  row.quiet, row.whisper = quiet and quiet.id or nil, whisper and true or nil
  setActions(row.frame, left, right)
  row.bound = (name or quiet or whisper) and true or false
  if row.bound then row.frame:SetAttribute("bound", true) end
  if name then
    for k = 1, 4 do row.frame:SetAttribute("hoverkey" .. k, ui.keys[k]) end
  end
end

local function bindRows()
  local id = mode().id
  local list = shownRows()
  local assign, copies = Lab.Assign(list, ui.copy)
  ui.copies = copies
  local nextUnit
  for _, e in ipairs(list) do
    if not nextUnit and not e.name then nextUnit = e.unit end
  end
  for _, row in ipairs(ui.plates) do
    local name, reused = rowName(row.unit)
    local copy = id == "twins" and (assign[row.unit] or 1) or 1
    bindRow(row, name, copy, reused)
  end
  local prime = ui.prime
  local text, label
  if id == "quiet" then
    nextUnit = nil
    label = "Next: " .. Lab.QUIET[ui.quiet].id
  elseif id == "whisper" then
    nextUnit = enemy("target") and unitForPlate(plateFor("target")) or nil
    text = nextUnit and not ui.entering and whisperText() or nil
    label = text and "Whisper" or "No target"
  elseif nextUnit then
    text, label = Lab.PingText(nextUnit), "Ping row " .. slotOf(nextUnit)
  else
    label = "All named"
  end
  ui.nextUnit = text and nextUnit or nil
  prime:SetAttribute("*type1", text and "macro" or nil)
  prime:SetAttribute("*macrotext1", text)
  prime:SetText(label)
  ui.dirty = false
  ui.bindAt = GetTime()
end

local function arm()
  resetLive(ui.plateHeader, ui.plates)
  ui.reveal, ui.probe, ui.castHidden = nil, nil, nil
  ui.keys = hoverKeys()
  ui.spell = H.stingName()
  for _, row in ipairs(ui.plates) do
    row.key, row.name = nil, nil
  end
  startLive(ui.plateHeader, ui.plates)
  bindRows()
  local id = mode().id
  if id == "quiet" then
    note("Left-click a row several times. Each click tries the next command.")
  elseif id == "whisper" then
    note("Target a mob, then click its row or Whisper.")
  elseif id == "reuse" then
    local n = 0
    for _ in pairs(looks()) do n = n + 1 end
    note(string.format("%d mob types learned in %s.", n, zone()))
  else
    note("Click a row to ping it. Green means it worked, red means it failed.")
  end
end

local function showMode()
  local m, i = Lab.Find(ui.mode)
  ui.title:SetText(string.format("%d/%d  %s", i, #Lab.MODES, m.title))
  ui.how:SetText(m.how)
  paintTally()
  local key = ui.keys and ui.keys[1]
  ui.keyLine:SetText(key and ("Hover a named row and press " .. key .. " to cast Sting.")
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
  local cue
  local id = mode().id
  if id == "quiet" then
    cue = row.quiet and row.frame:GetAttribute("bound") and row.quiet or "off"
  elseif row.name and row.frame:GetAttribute("bound") then
    local c = ui.copies and ui.copies[unit]
    local tag = ""
    if c and c.total > 1 then
      tag = mode().id == "twins" and (" #" .. row.copy) or (" x" .. c.total)
    end
    local pre = row.reused and "~" or ""
    cue = row.name
    if #cue + #tag + #pre > 22 then cue = cue:sub(1, 20 - #tag - #pre) .. ".." end
    cue = pre .. cue .. tag
  elseif row.name or knownName(unit) then
    cue = "after combat"
  elseif id == "whisper" then
    cue = row.whisper and row.frame:GetAttribute("bound") and "whisper" or "target it"
  elseif id == "reuse" and select(2, Lab.LookName(looks(), lookOf(unit))) > 1 then
    cue = "mixed, ping"
  else
    cue = "ping"
  end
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

local function refresh()
  if not ui.root or not ui.root:IsShown() then return end
  local shown = {}
  local now = GetTime()
  local header = ui.plateHeader
  if locked() and (not ui.sampleAt or now - ui.sampleAt > 1) then
    ui.sampleAt = now
    sampleFight()
  end
  if header:IsShown() and not locked() then
    SecureHandlerExecute(header, LAYOUT)
    if ui.dirty or not ui.bindAt or now - ui.bindAt > 1 then bindRows() end
  end
  for _, row in ipairs(ui.plates) do
    local slot = row.frame:GetAttribute("slot")
    if slot and row.frame:IsShown() then
      shown[slot] = true
      paintUnit(row, slot)
    elseif row.frame.auraUnit and row.frame.auraUnit ~= "none" then
      H.bindAura(row.frame, nil)
    end
  end
  ui.empty:SetShown(next(shown) == nil)
  ui.empty:SetText("No enemy nameplates nearby. Turn on enemy nameplates.")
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
  for _, row in ipairs(ui.plates) do ui.byUnit[row.unit] = row end

  ui.result = text(root, "GameFontNormal")
  ui.result:SetPoint("TOPLEFT", 10, -TOP - STEP * ROWS - 6)
  ui.result:SetWidth(WIDTH)
  ui.result:SetJustifyV("TOP")

  local results = button(root, "Results", 70, function() Lab.PrintResults() end)
  results:SetPoint("BOTTOMLEFT", 8, 8)
  local clear = button(root, "Clear", 60, function() Lab.ClearResults() end)
  clear:SetPoint("LEFT", results, "RIGHT", 4, 0)
  local reset = button(root, "Reset", 60, function() Lab.Reset() end)
  reset:SetPoint("LEFT", clear, "RIGHT", 4, 0)

  local prime = CreateFrame("Button", "RotatorStingLabPrime", root, "SecureActionButtonTemplate,UIPanelButtonTemplate")
  prime:SetSize(96, 22)
  prime:SetPoint("BOTTOMRIGHT", -8, 8)
  prime:SetText("Ping next")
  prime:RegisterForClicks("AnyUp")
  prime:SetAttribute("useOnKeyDown", false)
  prime:SetScript("PreClick", function(_, _, down)
    if down then return end
    local id = mode().id
    if id == "quiet" then
      if locked() then return end
      ui.quiet = ui.quiet % #Lab.QUIET + 1
      bindRows()
      note("Next command: " .. Lab.QUIET[ui.quiet].id .. ".")
      return
    end
    local unit = ui.nextUnit
    if id == "whisper" then
      if not unit or compare(unit, "target") ~= true then
        note("Target an enemy mob first.")
        ui.dirty = true
        return
      end
      ui.primed = startProbe(unit, "whisper", "whisper")
      return
    end
    local row = unit and ui.byUnit[unit]
    if not row or knownName(row.unit) then
      note(locked() and "Ping next moves on after combat." or "Every row already has a name.")
      return
    end
    ui.primed = startPing(row)
  end)
  prime:SetScript("PostClick", function(_, _, down)
    if down or not ui.primed then return end
    local r = ui.primed
    ui.primed = nil
    if r.kind then after(1.5, function() judgeProbe(r) end)
    else after(1.2, function() judgePing(r) end) end
  end)
  ui.prime = prime

  for i = 1, 12 do ensureAura(ui.plates[i]) end
  root:Hide()
end

local function shutdown()
  resetLive(ui.plateHeader, ui.plates)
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
    for _, line in ipairs(r and r.log or {}) do print("     " .. line) end
  end
end

function Lab.PrintPrevious()
  local history = db().history
  for round = 1, Lab.ROUND - 1 do
    local results = history[round]
    if type(results) == "table" then
      say("round " .. round .. " results")
      for _, m in ipairs(Lab.RETIRED) do
        local r = results[m.id]
        if r then
          local sides = Lab.Sides(r)
          print(string.format("  %s: %s%s", m.title, Lab.Summary(r), sides and (" [" .. sides .. "]") or ""))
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

function Lab.Reset()
  if locked() then
    note("Reset row names after combat.")
    return
  end
  ui.known, ui.copy, ui.skip, ui.reveal, ui.probe = {}, {}, {}, nil, nil
  if ui.root and ui.root:IsShown() then
    bindRows()
    note("Row names cleared. Ping the rows again.")
  end
end

function Lab.Command(rest)
  local arg = (rest or ""):match("^(%S*)"):lower()
  if arg == "" then
    if ui.root and ui.root:IsShown() then Lab.Close() else Lab.Open() end
  elseif arg == "on" then Lab.Open()
  elseif arg == "off" then Lab.Close()
  elseif arg == "next" then Lab.Shift(1)
  elseif arg == "prev" then Lab.Shift(-1)
  elseif arg == "results" or arg == "list" then Lab.PrintResults()
  elseif arg == "previous" then Lab.PrintPrevious()
  elseif arg == "clear" then Lab.ClearResults()
  elseif arg == "reset" then Lab.Reset()
  elseif arg == "forget" then
    db().looks[zone()] = {}
    say("Forgot the mob types learned in " .. zone() .. ".")
    ui.dirty = true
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
    "UI_ERROR_MESSAGE", "UI_INFO_MESSAGE", "CHAT_MSG_PING", "CHAT_MSG_SYSTEM", "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_COMBAT_XP_GAIN", "AUTOFOLLOW_BEGIN", "PLAYER_TARGET_CHANGED", "GROUP_ROSTER_UPDATE",
  }) do
    pcall(events.RegisterEvent, events, event)
  end
  pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SENT", "player")
  events:SetScript("OnEvent", function(_, event, a, b)
    if event == "UNIT_SPELLCAST_SENT" then
      ui.sent = { at = GetTime() }
      onCastTarget(b)
    elseif event == "UI_ERROR_MESSAGE" then
      ui.err = { at = GetTime(), text = (not isSecret(b) and type(b) == "string") and b or nil }
      onReply(b)
    elseif event == "UI_INFO_MESSAGE" then
      onReply(b)
    elseif event == "CHAT_MSG_SYSTEM" then
      onReply(a)
    elseif event == "AUTOFOLLOW_BEGIN" then
      onReply(a, true)
    elseif event == "CHAT_MSG_WHISPER_INFORM" then
      onWhisper(a)
    elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
      local name = not isSecret(a) and Lab.KillMessage(a)
      if name and ui.fighting then ui.killed[name] = true end
    elseif event == "PLAYER_TARGET_CHANGED" or event == "GROUP_ROSTER_UPDATE" then
      ui.dirty = true
    elseif event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
      if a and not isSecret(a) then
        ui.gen[a] = (ui.gen[a] or 0) + 1
        ui.known[a] = nil
        ui.skip[a] = nil
        for _, order in pairs(ui.copy) do
          for k, u in pairs(order) do
            if u == a then order[k] = nil end
          end
        end
        ui.dirty = true
      end
    elseif event == "CHAT_MSG_PING" then
      onPing(a)
    elseif event == "PLAYER_REGEN_DISABLED" then
      ui.fight, ui.killed, ui.fighting = {}, {}, true
      if ui.root and ui.root:IsShown() and not locked() then
        ui.entering = true
        bindRows()
        ui.entering = false
      end
    elseif event == "PLAYER_REGEN_ENABLED" then
      ui.dirty = true
      if ui.fighting and ui.root and ui.root:IsShown() then
        local seen, names = ui.fight, ui.killed
        after(1, function()
          if ui.fight ~= seen then return end
          ui.fighting = false
          if not locked() then meterNames(names) end
          if Lab.LearnFight(looks(), seen, names) then ui.dirty = true end
        end)
      else
        ui.fighting = false
      end
      if ui.pendingClose then
        ui.pendingClose, ui.pendingMode = nil, nil
        shutdown()
      elseif ui.pendingMode then
        local id = ui.pendingMode
        ui.pendingMode = nil
        Lab.Open(id)
      elseif ui.root and ui.root:IsShown() then
        bindRows()
      end
    end
  end)
  if ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter then
    local function hide(_, _, msg)
      return not isSecret(msg) and type(msg) == "string" and msg:sub(1, #Lab.WHISPER_TAG) == Lab.WHISPER_TAG
    end
    pcall(ChatFrameUtil.AddMessageEventFilter, "CHAT_MSG_WHISPER", hide)
    pcall(ChatFrameUtil.AddMessageEventFilter, "CHAT_MSG_WHISPER_INFORM", hide)
  end
  local elapsed = 0
  events:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed >= 0.2 then
      elapsed = 0
      refresh()
    end
  end)
end
