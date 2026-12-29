local ADDON_NAME, ns = ...

local StingList = ns.StingList
local Data = ns.Data
local Names = ns.StingNames

local WIDTH = 220
local PLATE_HEIGHT = 14
local PLATE_POOL = 20
local GAP = 4
local DEFAULT_X, DEFAULT_Y = 340, 120
local ROWS = StingList.MAX_ROWS
local DURATION = (Data.DEFAULTS and Data.DEFAULTS.sting_duration) or 15
local REFRESH = (Data.DEFAULTS and Data.DEFAULTS.sting_refresh) or 2

local SKINS = { classic = true, flat = true, dark = true, blizzard = true }
local BAR_BORDERS = { normal = true, thin = true, none = true }
local FONTS = { game = true, friz = true, skurri = true, morpheus = true }
local OUTLINES = { game = true, none = true, thin = true, thick = true }
local FONT_FILES = {
  friz = "Fonts\\FRIZQT__.TTF",
  skurri = "Fonts\\SKURRI.TTF",
  morpheus = "Fonts\\MORPHEUS.TTF",
}
local CHOICES = { skin = SKINS, barBorder = BAR_BORDERS, font = FONTS, outline = OUTLINES }

local DEFAULTS = {
  show = true,
  locked = true,
  point = "TOPLEFT",
  relativePoint = "CENTER",
  x = DEFAULT_X,
  y = DEFAULT_Y,
  scale = 1,
  skin = "flat",
  barBorder = "none",
  font = "game",
  outline = "game",
  fontSize = 12,
  barColor = { r = 0.28, g = 0.72, b = 0.32, a = 0.95 },
  refreshColor = { r = 0.95, g = 0.7, b = 0.15, a = 0.95 },
  textColor = { r = 1, g = 1, b = 1, a = 1 },
  bgColor = { r = 0.05, g = 0.05, b = 0.05, a = 0.75 },
  showName = true,
  showTime = true,
  plateBars = true,
  clickable = true,
  hoverKey = true,
  nearby = true,
  learnNames = true,
}

local ui = { rows = {}, order = {}, generation = {}, pending = false, own = {}, plates = {}, spare = {} }
local REFS = { "boss1", "boss2", "boss3", "boss4", "boss5", "arena1", "arena2", "arena3", "arena4", "arena5", "focus" }

local function copyColor(c, default)
  if type(c) ~= "table" then c = default end
  return {
    r = type(c.r) == "number" and c.r or default.r,
    g = type(c.g) == "number" and c.g or default.g,
    b = type(c.b) == "number" and c.b or default.b,
    a = type(c.a) == "number" and c.a or default.a,
  }
end

local function clampScale(v)
  v = tonumber(v) or 1
  return math.max(0.5, math.min(2.0, v))
end

local function clampFont(v)
  v = math.floor((tonumber(v) or 12) + 0.5)
  return math.max(6, math.min(32, v))
end

local function normalize(field, value)
  local default = DEFAULTS[field]
  if default == nil then return nil end
  if CHOICES[field] then return CHOICES[field][value] and value or default end
  if field == "scale" then return clampScale(value) end
  if field == "fontSize" then return clampFont(value) end
  if type(default) == "table" then return copyColor(value, default) end
  if type(default) == "boolean" then
    if value == nil then return default end
    return value and true or false
  end
  if type(value) ~= type(default) then return default end
  return value
end

local function db()
  RotatorDB = RotatorDB or {}
  RotatorDB.hud = RotatorDB.hud or {}
  local cfg = RotatorDB.hud.stingList
  if type(cfg) ~= "table" then
    cfg = {}
    RotatorDB.hud.stingList = cfg
  end
  if ui.cfg ~= cfg then
    for field in pairs(DEFAULTS) do cfg[field] = normalize(field, cfg[field]) end
    ui.cfg = cfg
  end
  return cfg
end

local function isSecret(v)
  if issecretvalue then
    local ok, secret = pcall(issecretvalue, v)
    if ok and secret then return true end
  end
  return false
end

local function ask(fn, ...)
  if not fn then return nil end
  local ok, v = pcall(fn, ...)
  if not ok or v == nil or isSecret(v) then return nil end
  return v
end

local function yes(fn, ...)
  local v = ask(fn, ...)
  return v == true or v == 1
end

local function inLockdown()
  return InCombatLockdown and InCombatLockdown() and true or false
end

local function silence(frame)
  frame:EnableMouse(false)
  if frame.SetMouseClickEnabled then frame:SetMouseClickEnabled(false) end
  if frame.SetMouseMotionEnabled then frame:SetMouseMotionEnabled(false) end
end

local function setMouse(frame, click, motion)
  frame:EnableMouse(click or motion)
  if frame.SetMouseClickEnabled then frame:SetMouseClickEnabled(click) end
  if frame.SetMouseMotionEnabled then frame:SetMouseMotionEnabled(motion) end
end

local function plateFor(unit)
  if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
  local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
  if not ok or not plate then return nil end
  if plate.IsForbidden and plate:IsForbidden() then return nil end
  return plate
end

local function sameUnit(unit, other)
  if not yes(UnitExists, other) then return false end
  local a, b = plateFor(unit), plateFor(other)
  if a and b then return a == b end
  return yes(UnitIsUnit, unit, other)
end

local function readableName(unit)
  local ok, first, last = pcall(UnitName, unit)
  if not ok or isSecret(first) or type(first) ~= "string" or first == "" then return nil end
  if yes(UnitIsPlayer, unit) then
    if isSecret(last) then return nil end
    if type(last) == "string" and last ~= "" then return first .. " " .. last end
  end
  return first
end

--- The name a row can use: the readable one, or one learned in this dungeon.
local function rowName(unit)
  local name = readableName(unit)
  if name then return name, false end
  if not Names then return nil end
  local cache = ui.names
  if cache and cache[unit] ~= nil then
    local c = cache[unit]
    if c then return c.name, c.reused end
    return nil
  end
  local learned, reused = Names.For(unit)
  if cache then cache[unit] = learned and { name = learned, reused = reused } or false end
  return learned, reused
end

local function countNames()
  local counts = {}
  for n = 1, StingList.MAX_PLATES do
    local unit = "nameplate" .. n
    if yes(UnitExists, unit) and yes(UnitCanAttack, "player", unit) and not yes(UnitIsDead, unit) then
      local name = rowName(unit)
      if name then counts[name] = (counts[name] or 0) + 1 end
    end
  end
  return counts
end

local function targetUnit()
  if not yes(UnitExists, "target") then return nil end
  local plate = plateFor("target")
  for n = 1, StingList.MAX_PLATES do
    local unit = "nameplate" .. n
    if yes(UnitExists, unit) then
      if plate then
        if plateFor(unit) == plate then return unit end
      elseif yes(UnitIsUnit, unit, "target") then
        return unit
      end
    end
  end
end

local function stingName()
  if ui.spell then return ui.spell end
  local name = C_Spell and ask(C_Spell.GetSpellName, 1978)
  if type(name) == "string" and name ~= "" then
    ui.spell = name
    return name
  end
  return (Data.SPELL_NAMES and Data.SPELL_NAMES.sting) or "Serpent Sting"
end

local function stingInRange(unit)
  if not (C_Spell and C_Spell.IsSpellInRange) then return nil end
  local v = ask(C_Spell.IsSpellInRange, stingName(), unit)
  if v == nil then v = ask(C_Spell.IsSpellInRange, 1978, unit) end
  if v == nil then return nil end
  return v == true or v == 1
end

local function applyFont(fs, scale)
  local cfg = db()
  local path
  if GameFontHighlightSmall and GameFontHighlightSmall.GetFont then
    path = ask(GameFontHighlightSmall.GetFont, GameFontHighlightSmall)
  end
  path = FONT_FILES[cfg.font] or path
  local outline = "OUTLINE"
  if cfg.outline == "none" then outline = "" elseif cfg.outline == "thick" then outline = "THICKOUTLINE" end
  local size = math.max(6, math.floor(cfg.fontSize * (scale or 1) + 0.5))
  if path then pcall(fs.SetFont, fs, path, size, outline) end
  if cfg.outline == "game" then fs:SetShadowOffset(1, -1) else fs:SetShadowOffset(0, 0) end
  local c = cfg.textColor
  fs:SetTextColor(c.r, c.g, c.b, c.a)
end

local function atlasExists(name)
  if C_Texture and C_Texture.GetAtlasInfo then return C_Texture.GetAtlasInfo(name) ~= nil end
  return true
end

local function setFill(bar, skin)
  if skin == "blizzard" and atlasExists("UI-HUD-CoolDownManager-Bar") then
    local ok, applied = pcall(bar.SetStatusBarTexture, bar, "UI-HUD-CoolDownManager-Bar", "ARTWORK")
    if ok and applied ~= false then return end
  end
  if skin == "classic" or skin == "blizzard" then
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar", "ARTWORK")
  else
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8", "ARTWORK")
  end
end

local function newBar(parent)
  local bar = CreateFrame("StatusBar", nil, parent)
  silence(bar)
  bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(1)
  return bar
end

local function newFrame(parent, template)
  local frame = CreateFrame("Frame", nil, parent, template)
  silence(frame)
  return frame
end

local function edges(parent, owner, size, r, g, b, a)
  parent.edges = parent.edges or {}
  for i = 1, 4 do
    local tex = parent.edges[i] or parent:CreateTexture(nil, "OVERLAY")
    parent.edges[i] = tex
    tex:ClearAllPoints()
    if size > 0 then
      tex:SetColorTexture(r, g, b, a)
      if i == 1 then
        tex:SetPoint("TOPLEFT", owner, "TOPLEFT", -size, size)
        tex:SetPoint("TOPRIGHT", owner, "TOPRIGHT", size, size)
        tex:SetHeight(size)
      elseif i == 2 then
        tex:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT", -size, -size)
        tex:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", size, -size)
        tex:SetHeight(size)
      elseif i == 3 then
        tex:SetPoint("TOPLEFT", owner, "TOPLEFT", -size, size)
        tex:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT", -size, -size)
        tex:SetWidth(size)
      else
        tex:SetPoint("TOPRIGHT", owner, "TOPRIGHT", size, size)
        tex:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", size, -size)
        tex:SetWidth(size)
      end
      tex:Show()
    else
      tex:Hide()
    end
  end
end

local function metrics()
  local cfg = db()
  local line = math.max(16, cfg.fontSize + 6)
  local inset = (cfg.skin == "classic" and 3) or (cfg.skin == "blizzard" and 2) or (cfg.skin == "dark" and 1) or 0
  local top = cfg.showName and line or 6
  local height = inset * 2 + top + 1 + line
  return { line = line, top = top, inset = inset, height = height, step = height + GAP + (cfg.skin == "classic" and 4 or 0) }
end

-- Aura display ---------------------------------------------------------------

local function auraAvailable()
  if ui.auraOk ~= nil then return ui.auraOk end
  if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.LoadAddOn and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
    pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
  end
  local ok, info = pcall(function() return C_XMLUtil.GetTemplateInfo("CustomAuraContainerTemplate") end)
  ui.auraOk = ok and info ~= nil
  return ui.auraOk
end

local function durationTextOptions()
  local cfg = db()
  local options = {}
  pcall(function()
    local formatter = C_StringUtil.CreateNumericRuleFormatter()
    formatter:SetBreakpoints({ { threshold = 0, format = "%.1f" } })
    options.textFormatter = formatter
  end)
  pcall(function()
    local curve = C_CurveUtil.CreateColorCurve()
    local warn, normal = cfg.refreshColor, cfg.textColor
    local low, high = CreateColor(warn.r, warn.g, warn.b, warn.a), CreateColor(normal.r, normal.g, normal.b, normal.a)
    curve:AddPoint(0, low)
    if curve.SetType then
      curve:SetType(Enum.LuaCurveType.Step)
    else
      curve:AddPoint(REFRESH - 0.01, low)
    end
    curve:AddPoint(REFRESH, high)
    options.textColor = { curve = curve, property = Enum.DurationTextBindingProperty.RemainingDuration }
  end)
  return options
end

local function retireAura(holder)
  local old = holder.aura
  if not old then return end
  pcall(old.SetEnabled, old, false)
  pcall(old.SetUnit, old, "none")
  pcall(old.Hide, old)
  holder.aura, holder.auraUnit = nil, nil
end

local function buildAura(holder, area, init)
  retireAura(holder)
  if not auraAvailable() then return end
  local ok, container = pcall(CreateFrame, "AuraContainer", nil, holder, "CustomAuraContainerTemplate")
  if not ok or not container then return end
  pcall(container.SetEditModePreviewEnabled, container, false)
  container:SetPoint("TOPLEFT", area, "TOPLEFT")
  container:SetSize(1, 1)
  container:SetFrameLevel(area:GetFrameLevel() + 2)
  local ids = {}
  for id in pairs(Data.STING_IDS) do ids[id] = true end
  local added = pcall(container.AddAuraSlot, container, "sting", "HARMFUL|PLAYER", {
    candidateFilters = { includeSpellIDs = ids },
    initializeFrame = function(button)
      button:ClearAllPoints()
      button:SetAllPoints(area)
      silence(button)
      init(button)
    end,
  })
  if not added then
    pcall(container.Hide, container)
    return
  end
  holder.aura = container
  pcall(container.SetUnit, container, "none")
end

local function bindAura(holder, unit, force)
  local aura = holder.aura
  if not aura then return end
  unit = unit or "none"
  if holder.auraUnit == unit and not force then return end
  holder.auraUnit = unit
  pcall(aura.SetUnit, aura, unit)
  pcall(aura.UpdateAllAuras, aura)
end

local function opaque(c)
  return c.r * 0.35, c.g * 0.35, c.b * 0.35
end

local function initRowAura(button)
  local cfg = db()
  local bg = cfg.bgColor
  local cover = button:CreateTexture(nil, "BACKGROUND")
  cover:SetAllPoints(button)
  cover:SetColorTexture(bg.r, bg.g, bg.b, 1)
  local bar = newBar(button)
  bar:SetAllPoints(button)
  setFill(bar, cfg.skin)
  local fill = cfg.barColor
  bar:SetStatusBarColor(fill.r, fill.g, fill.b, 1)
  -- Refresh zone revealed as the bar drains.
  local zone = bar:CreateTexture(nil, "BACKGROUND")
  local warn = cfg.refreshColor
  zone:SetColorTexture(warn.r, warn.g, warn.b, 0.45)
  zone:SetPoint("TOPLEFT", bar, "TOPLEFT")
  zone:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT")
  local m = metrics()
  zone:SetWidth((WIDTH - m.inset * 2) * REFRESH / DURATION)
  local direction = Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
  pcall(button.SetDurationBar, button, bar, { direction = direction })
  if cfg.showTime then
    local text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    applyFont(text)
    text:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    if not pcall(button.SetDurationText, button, text, durationTextOptions()) then
      pcall(button.SetDurationText, button, text, {})
    end
  end
end

local function plateFont(fs)
  applyFont(fs, 0.9)
  local path, size = fs:GetFont()
  if path and size then pcall(fs.SetFont, fs, path, math.min(size, PLATE_HEIGHT - 3), "OUTLINE") end
end

local function initPlateAura(button)
  local cfg = db()
  local cover = button:CreateTexture(nil, "BACKGROUND")
  cover:SetAllPoints(button)
  cover:SetColorTexture(0.05, 0.05, 0.05, 1)
  -- Refresh zone revealed as the bar drains.
  local warn = cfg.refreshColor
  local zone = newBar(button)
  zone:SetAllPoints(button)
  zone:SetMinMaxValues(0, DURATION)
  zone:SetValue(REFRESH)
  zone:SetStatusBarColor(warn.r, warn.g, warn.b, 0.6)
  local bar = newBar(button)
  bar:SetAllPoints(button)
  bar:SetFrameLevel(zone:GetFrameLevel() + 1)
  local c = cfg.barColor
  bar:SetStatusBarColor(c.r, c.g, c.b, 1)
  local direction = Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
  pcall(button.SetDurationBar, button, bar, { direction = direction })
  local text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  plateFont(text)
  text:SetPoint("CENTER", bar, "CENTER")
  if not pcall(button.SetDurationText, button, text, durationTextOptions()) then
    pcall(button.SetDurationText, button, text, {})
  end
end

-- Rows -----------------------------------------------------------------------

local function notify(text)
  if not ui.status then return end
  ui.status:SetText(text)
  ui.status:Show()
  ui.statusUntil = GetTime() + 3.5
end

local function hoverKeys()
  local cfg = db()
  if not cfg.hoverKey or not cfg.clickable then return {} end
  local keys = {}
  if cfg.customKey then
    local key = StingList.HoverKey(cfg.customKey)
    if key then keys[1] = key end
    return keys
  end
  local raw = ns.Keybinds and ns.Keybinds.RawKeys and ns.Keybinds.RawKeys(Data.SPELLS.STING) or {}
  for _, key in ipairs(raw) do
    key = StingList.HoverKey(key)
    if key and #keys < 4 then keys[#keys + 1] = key end
  end
  return keys
end

local function onEnter(row)
  if not row.unit then return end
  local cfg = db()
  if not GameTooltip or not cfg.clickable then return end
  GameTooltip:SetOwner(row.frame, "ANCHOR_RIGHT")
  GameTooltip:SetText("Sting list", 1, 1, 1)
  local binding = row.armed and row.binding or nil
  GameTooltip:AddLine(StingList.Describe(binding), 0.9, 0.9, 0.9, true)
  if binding and binding.kind == "learn" and Names and Names.Mixed(row.unit) then
    GameTooltip:AddLine("Different mobs look like this one, so each needs learning on its own.", 0.95, 0.7, 0.3, true)
  end
  if binding and binding.reused then
    GameTooltip:AddLine("Name reused from a similar mob in this dungeon.", 0.7, 0.7, 0.7, true)
  end
  local casts = binding and binding.kind ~= "learn"
  if casts and ui.keys and ui.keys[1] then
    GameTooltip:AddLine("Press " .. ui.keys[1] .. " while hovering to cast Serpent Sting on it.", 0.6, 0.9, 0.6, true)
  elseif not casts then
    GameTooltip:AddLine("Your Sting key still casts on your current target here.", 0.95, 0.7, 0.3, true)
  end
  GameTooltip:Show()
end

local function onLeave(row)
  if GameTooltip and GameTooltip:IsOwned(row.frame) then GameTooltip:Hide() end
end

local function afterClick(row, button)
  local unit = row.unit
  local binding = row.armed and row.binding or nil
  if not unit then
    if binding then notify("That mob is gone. Used the action prepared for this row.") end
    return
  end
  if not binding then
    notify("Can't target this mob from the list.")
    return
  end
  if binding.kind == "learn" then
    if button == "LeftButton" and not binding.target then
      notify("Target this mob, then click its row again to learn its name.")
    elseif button == "RightButton" and not binding.cast then
      notify("Pings are turned off here. Target this mob and left-click its row.")
    end
    return
  end
  local function check()
    if row.unit ~= unit then return end
    local learned = binding.kind == "name" and Names and not readableName(unit)
    if sameUnit(unit, "target") then
      if learned then Names.Confirm(unit, binding.name) end
      return
    end
    if binding.kind == "name" then
      local other = targetUnit()
      local otherName = other and rowName(other)
      local copy = otherName == binding.name
        or (learned and other and not otherName and Names.SameLook(unit, other))
        or (binding.shared and not other and yes(UnitExists, "target"))
      if copy then
        local step = button == "RightButton" and "Left-click to step." or "Click again to step."
        notify("Another " .. binding.name .. ". " .. step)
        return
      end
      if learned and select(2, rowName(unit)) then
        Names.Skip(unit)
        ui.names = nil
        notify(binding.name .. " didn't match this mob. "
          .. (inLockdown() and "Learn its name after combat." or "Learn its name on this row."))
        ui.dirty = true
        return
      end
    end
    notify("Couldn't target this mob from the list.")
  end
  if C_Timer and C_Timer.After then C_Timer.After(0.05, check) else check() end
end

local function buildRow(index)
  local row = { index = index }
  local frame = CreateFrame("Button", nil, ui.root)
  row.frame = frame
  frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  frame:SetScript("OnClick", function(_, button) afterClick(row, button) end)
  frame:SetScript("OnEnter", function() onEnter(row) end)
  frame:SetScript("OnLeave", function() onLeave(row) end)
  silence(frame)

  local template = BackdropTemplateMixin and "BackdropTemplate" or nil
  row.chrome = newFrame(frame, template)
  row.chromeBg = row.chrome:CreateTexture(nil, "BACKGROUND")
  row.chromeBg:SetAllPoints()
  row.bg = frame:CreateTexture(nil, "BACKGROUND")
  row.bg:SetAllPoints()

  row.health = newBar(frame)
  row.health:SetStatusBarColor(0.7, 0.18, 0.15, 0.8)

  row.area = newFrame(frame)
  row.missingBg = row.area:CreateTexture(nil, "BACKGROUND")
  row.missingBg:SetAllPoints()
  row.missing = row.area:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.missing:SetPoint("LEFT", 4, 0)

  row.sample = newBar(frame)
  row.sample:SetAllPoints(row.area)
  row.sampleBg = row.sample:CreateTexture(nil, "BACKGROUND")
  row.sampleBg:SetAllPoints()
  row.sampleTime = row.sample:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.sampleTime:SetPoint("RIGHT", -4, 0)
  row.sample:Hide()

  row.text = newFrame(frame)
  row.text:SetAllPoints()
  row.marker = row.text:CreateTexture(nil, "OVERLAY")
  row.marker:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
  row.marker:Hide()
  row.name = row.text:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
  row.cue = row.text:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.cue:SetJustifyH("RIGHT")

  row.targetGlow = newFrame(frame)
  row.targetGlow:SetAllPoints()
  edges(row.targetGlow, frame, 2, 1, 0.85, 0.2, 1)
  row.targetGlow:SetAlpha(0)
  row.focusGlow = newFrame(frame)
  row.focusGlow:SetAllPoints()
  edges(row.focusGlow, frame, 1, 0.4, 0.7, 1, 1)
  row.focusGlow:SetAlpha(0)

  frame:Hide()
  return row
end

local ENTER = [[
  self:ClearBindings()
  if not self:GetAttribute("*macrotext2") then return end
  for i = 1, 4 do
    local key = self:GetAttribute("hoverkey" .. i)
    if key then self:SetBindingClick(true, key, self:GetName(), "RightButton") end
  end
]]
local LEAVE = [[ self:ClearBindings() ]]

local function buildClick(row)
  local button = CreateFrame("Button", "RotatorStingListClick" .. row.index, ui.clicks, "SecureActionButtonTemplate")
  button:RegisterForClicks("AnyDown", "AnyUp")
  button:SetScript("OnEnter", function() onEnter(row) end)
  button:SetScript("OnLeave", function() onLeave(row) end)
  button:HookScript("PreClick", function(_, which, down)
    if down or not Names then return end
    local binding = row.armed and row.binding
    if binding and binding.kind == "learn" then Names.Begin(binding, which) end
  end)
  button:HookScript("PostClick", function(_, which, down)
    if down then return end
    afterClick(row, which)
  end)
  if SecureHandlerWrapScript then
    pcall(SecureHandlerWrapScript, button, "OnEnter", ui.clicks, ENTER)
    pcall(SecureHandlerWrapScript, button, "OnLeave", ui.clicks, LEAVE)
    pcall(SecureHandlerWrapScript, button, "OnHide", ui.clicks, LEAVE)
  end
  button:Hide()
  row.click = button
end

local function placeName(row, marked)
  if row.marked == marked then return end
  row.marked = marked
  row.name:ClearAllPoints()
  if marked then row.name:SetPoint("LEFT", row.marker, "RIGHT", 3, 0)
  else row.name:SetPoint("LEFT", row.health, "LEFT", 4, 0) end
  row.name:SetPoint("RIGHT", row.cue, "LEFT", -4, 0)
end

local function styleRow(row, m)
  local cfg = db()
  local frame = row.frame
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", ui.root, "TOPLEFT", 0, -(row.index - 1) * m.step)
  frame:SetSize(WIDTH, m.height)
  if row.click then
    row.click:ClearAllPoints()
    row.click:SetPoint("TOPLEFT", ui.clicks, "TOPLEFT", 0, -(row.index - 1) * m.step)
    row.click:SetSize(WIDTH, m.height)
  end

  local level = frame:GetFrameLevel()
  local chrome = row.chrome
  chrome:SetFrameLevel(level)
  if chrome.SetBackdrop then pcall(chrome.SetBackdrop, chrome, nil) end
  row.chromeBg:Hide()
  chrome:ClearAllPoints()
  chrome:SetAllPoints(frame)
  chrome:Hide()
  local skin = cfg.skin
  if skin == "classic" and chrome.SetBackdrop then
    pcall(chrome.SetBackdrop, chrome, {
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 8, edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    pcall(chrome.SetBackdropColor, chrome, 0, 0, 0, 0.55)
    pcall(chrome.SetBackdropBorderColor, chrome, 1, 1, 1, 1)
    chrome:ClearAllPoints()
    chrome:SetPoint("TOPLEFT", frame, "TOPLEFT", -4, 4)
    chrome:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 4, -4)
    chrome:Show()
  elseif skin == "blizzard" and atlasExists("UI-HUD-CoolDownManager-Bar-BG") then
    pcall(row.chromeBg.SetAtlas, row.chromeBg, "UI-HUD-CoolDownManager-Bar-BG", false)
    row.chromeBg:Show()
    chrome:ClearAllPoints()
    chrome:SetPoint("TOPLEFT", frame, "TOPLEFT", -2, 2)
    chrome:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 2, -2)
    chrome:Show()
  elseif skin == "dark" and chrome.SetBackdrop then
    pcall(chrome.SetBackdrop, chrome, {
      bgFile = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Buttons\\WHITE8X8",
      edgeSize = 1,
      insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    pcall(chrome.SetBackdropColor, chrome, 0.02, 0.02, 0.02, 0.95)
    pcall(chrome.SetBackdropBorderColor, chrome, 0.12, 0.12, 0.12, 1)
    chrome:Show()
  end
  local bg = cfg.bgColor
  if skin == "dark" then
    row.bg:SetColorTexture(0.02, 0.02, 0.02, math.max(bg.a, 0.9))
  else
    row.bg:SetColorTexture(bg.r, bg.g, bg.b, bg.a)
  end

  local i = m.inset
  row.health:ClearAllPoints()
  row.health:SetPoint("TOPLEFT", frame, "TOPLEFT", i, -i)
  row.health:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -i, -i)
  row.health:SetHeight(m.top)
  setFill(row.health, skin)
  row.health:SetFrameLevel(level + 1)

  row.area:ClearAllPoints()
  row.area:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", i, i)
  row.area:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -i, i)
  row.area:SetHeight(m.line)
  row.area:SetFrameLevel(level + 1)
  local warn = cfg.refreshColor
  row.missingBg:SetColorTexture(opaque(warn))
  applyFont(row.missing)
  row.missing:SetTextColor(warn.r, warn.g, warn.b, 1)

  row.sample:SetFrameLevel(level + 2)
  setFill(row.sample, skin)
  row.sampleBg:SetColorTexture(bg.r, bg.g, bg.b, 1)
  applyFont(row.sampleTime)
  row.sampleTime:SetShown(cfg.showTime)

  row.text:SetFrameLevel(level + 6)
  row.targetGlow:SetFrameLevel(level + 7)
  row.focusGlow:SetFrameLevel(level + 7)
  local size = cfg.barBorder == "thin" and 1 or cfg.barBorder == "normal" and 2 or 0
  local r, g, b, a = 0.85, 0.85, 0.85, 0.9
  if skin == "dark" then r, g, b, a = 0.12, 0.12, 0.12, 1
  elseif skin == "classic" then r, g, b, a = 0.78, 0.68, 0.38, 1 end
  edges(row.text, frame, size, r, g, b, a)

  applyFont(row.name)
  applyFont(row.cue, 0.85)
  row.marker:ClearAllPoints()
  row.marker:SetSize(m.top - 4, m.top - 4)
  row.marker:SetPoint("LEFT", row.health, "LEFT", 3, 0)
  row.cue:ClearAllPoints()
  row.cue:SetPoint("RIGHT", row.health, "RIGHT", -4, 0)
  row.marked = nil
  placeName(row, false)
  row.name:SetShown(cfg.showName)
  row.cue:SetShown(cfg.showName)

  buildAura(frame, row.area, initRowAura)
  row.missing:SetText(frame.aura and "Needs Sting" or "Sting display unavailable")

end

-- Click bindings -------------------------------------------------------------

local function refFor(unit)
  for _, ref in ipairs(REFS) do
    if sameUnit(unit, ref) then return ref end
  end
end

local function disarm(row)
  row.armed, row.binding = false, nil
  local b = row.click
  if not b or not row.signature then return end
  row.signature = nil
  b:SetAttribute("*type1", nil)
  b:SetAttribute("*macrotext1", nil)
  b:SetAttribute("*type2", nil)
  b:SetAttribute("*macrotext2", nil)
  b:SetAttribute("unit", nil)
  for k = 1, 4 do b:SetAttribute("hoverkey" .. k, nil) end
  b:Hide()
end

local function arm(row, binding)
  local b = row.click
  row.binding = binding
  row.armed = binding ~= nil
  if not binding then
    disarm(row)
    return
  end
  local learn = binding.kind == "learn"
  local keys = learn and {} or ui.keys
  local signature = binding.kind .. "|" .. (binding.target or "") .. "|" .. (binding.cast or "") .. "|" .. table.concat(keys, ",")
  if row.signature == signature then return end
  row.signature = signature
  -- Wildcards keep these working while Shift, Ctrl, or Alt is held.
  b:SetAttribute("*type1", binding.target and "macro" or nil)
  b:SetAttribute("*macrotext1", binding.target)
  b:SetAttribute("*type2", binding.cast and "macro" or nil)
  b:SetAttribute("*macrotext2", binding.cast)
  -- A stable token on the frame lets the game treat it as that unit's frame.
  b:SetAttribute("unit", binding.kind == "ref" and binding.ref or nil)
  for k = 1, 4 do b:SetAttribute("hoverkey" .. k, keys[k]) end
  b:Show()
end

local function prepareClicks(enabled, fighting)
  if inLockdown() or not ui.clicks then return end
  local now = GetTime()
  if not ui.keys or not ui.keysAt or now - ui.keysAt > 2 then
    ui.keys, ui.keysAt = hoverKeys(), now
  end
  local counts = enabled and ui.counts or {}
  for _, row in ipairs(ui.rows) do
    local binding
    if enabled and row.unit then
      local name, reused = rowName(row.unit)
      binding = StingList.Binding(refFor(row.unit), name, name and (counts[name] or 0) > 1, stingName())
      if binding and binding.kind == "name" then binding.reused = reused or nil end
      -- Learning is only offered before combat.
      if not binding and not fighting and Names then binding = Names.Binding(row.unit) end
    end
    arm(row, binding)
  end
end

local function fits(binding, unit)
  if binding.kind == "ref" then return StingList.Fits(binding, nil, sameUnit(unit, binding.ref)) end
  return StingList.Fits(binding, (rowName(unit)))
end

-- Painting -------------------------------------------------------------------

local function setGlow(frame, unit, other)
  if not unit or not yes(UnitExists, other) then
    frame:SetAlpha(0)
    return
  end
  local a, b = plateFor(unit), plateFor(other)
  if a and b then
    frame:SetAlpha(a == b and 1 or 0)
    return
  end
  local ok, same = pcall(UnitIsUnit, unit, other)
  if not ok then frame:SetAlpha(0) return end
  if isSecret(same) then
    if not pcall(frame.SetAlphaFromBoolean, frame, same, 255, 0) then frame:SetAlpha(0) end
  else
    frame:SetAlpha(same and 1 or 0)
  end
end

-- Nameplate Sting bars ---------------------------------------------------------

local function stylePlateBar(holder)
  local warn = db().refreshColor
  holder.missingBg:SetColorTexture(warn.r, warn.g, warn.b, 1)
  plateFont(holder.missing)
  holder.missing:SetTextColor(1, 1, 1, 1)
  buildAura(holder, holder.area, initPlateAura)
  holder.missing:SetText(holder.aura and "Needs Sting" or "Sting display unavailable")
end

local function newPlateBar()
  local holder = newFrame(UIParent)
  holder:SetHeight(PLATE_HEIGHT)
  holder.border = holder:CreateTexture(nil, "BACKGROUND")
  holder.border:SetPoint("TOPLEFT", -1, 1)
  holder.border:SetPoint("BOTTOMRIGHT", 1, -1)
  holder.border:SetColorTexture(0, 0, 0, 1)
  holder.area = newFrame(holder)
  holder.area:SetAllPoints()
  holder.missingBg = holder.area:CreateTexture(nil, "BACKGROUND")
  holder.missingBg:SetAllPoints()
  holder.missing = holder.area:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  holder.missing:SetPoint("CENTER")
  holder:Hide()
  ui.own[holder] = true
  stylePlateBar(holder)
  return holder
end

local function releasePlateBar(unit)
  local holder = ui.plates[unit]
  if not holder then return end
  ui.plates[unit] = nil
  holder.bar = nil
  bindAura(holder, nil)
  holder:Hide()
  holder:ClearAllPoints()
  holder:SetParent(UIParent)
  ui.spare[#ui.spare + 1] = holder
end

local function anchorPlateBar(holder, plate, bar)
  holder:ClearAllPoints()
  -- Below the health bar, clear of the name and debuffs above it.
  local ok = pcall(function()
    holder:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -2)
    holder:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -2)
  end)
  if not ok and bar ~= plate then anchorPlateBar(holder, plate, plate) end
  holder.bar = bar
end

local function plateEnemy(unit)
  return yes(UnitExists, unit) and yes(UnitCanAttack, "player", unit) and not yes(UnitIsDead, unit)
    and not yes(UnitIsTapDenied, unit)
end

local function paintPlates(now)
  local on = db().plateBars
  for n = 1, StingList.MAX_PLATES do
    local unit = "nameplate" .. n
    local plate = on and plateEnemy(unit) and plateFor(unit)
    if not plate then
      releasePlateBar(unit)
    else
      local holder = ui.plates[unit]
      local gen = ui.generation[unit]
      if holder and (holder.gen ~= gen or holder:GetParent() ~= plate) then
        releasePlateBar(unit)
        holder = nil
      end
      if not holder then
        holder = table.remove(ui.spare) or (not inLockdown() and newPlateBar()) or nil
        if holder then
          ui.plates[unit] = holder
          holder:SetParent(plate)
          holder:SetFrameStrata("HIGH")
          anchorPlateBar(holder, plate, StingList.PlateBar(plate, ui.own, unit))
          holder.gen, holder.checked = gen, now
          bindAura(holder, unit, true)
          holder:Show()
        end
      elseif now - holder.checked >= 1 then
        -- Nameplate addons may attach or swap their bar after the plate appears.
        holder.checked = now
        local bar = StingList.PlateBar(plate, ui.own, unit)
        if bar ~= holder.bar then anchorPlateBar(holder, plate, bar) end
      end
    end
  end
end

local function applyPlates()
  for unit in pairs(ui.plates) do releasePlateBar(unit) end
  for _, holder in ipairs(ui.spare) do stylePlateBar(holder) end
  if db().plateBars then
    while #ui.spare < PLATE_POOL do ui.spare[#ui.spare + 1] = newPlateBar() end
  end
end

local function clearRow(row)
  row.frame:Hide()
  bindAura(row.frame, nil)
end

local function paintRow(row, info)
  local cfg = db()
  local unit = row.unit
  local gen = ui.generation[unit]
  local fresh = row.shownUnit ~= unit or row.shownGen ~= gen
  if fresh then
    row.shownUnit, row.shownGen = unit, gen
  end
  row.sample:Hide()
  if row.frame.aura then row.frame.aura:Show() end
  bindAura(row.frame, unit, fresh)

  local ok, name = pcall(UnitName, unit)
  if ok then pcall(row.name.SetText, row.name, name) end
  pcall(function()
    row.health:SetMinMaxValues(0, UnitHealthMax(unit))
    row.health:SetValue(UnitHealth(unit))
  end)

  local marked = false
  if cfg.showName and GetRaidTargetIndex then
    local got, index = pcall(GetRaidTargetIndex, unit)
    if got and (isSecret(index) or index) then
      marked = pcall(row.marker.SetSpriteSheetCell, row.marker, index, 4, 4)
    end
  end
  row.marker:SetShown(marked)
  placeName(row, marked)

  setGlow(row.targetGlow, unit, "target")
  setGlow(row.focusGlow, unit, "focus")

  local cue = ""
  if cfg.clickable then
    local binding = row.armed and row.binding or nil
    local copies = binding and binding.name and ui.counts and ui.counts[binding.name] or nil
    cue = StingList.Cue(binding, copies)
  end
  row.cue:SetText(cue)

  local alpha = 1
  if info.inRange == false then alpha = 0.45
  elseif not info.fighting and not info.target then alpha = 0.7 end
  row.frame:SetAlpha(alpha)
  row.frame:Show()
  setMouse(row.frame, cfg.clickable and not row.armed, cfg.clickable and not row.armed)
end

local function paintEmpty(row)
  -- An armed row stays clickable until combat ends, so keep it visible.
  row.shownUnit = nil
  placeName(row, false)
  row.sample:Hide()
  bindAura(row.frame, nil)
  if row.frame.aura then row.frame.aura:Hide() end
  local binding = row.binding
  row.name:SetText((binding.name or binding.ref or "") .. " (gone)")
  row.cue:SetText("")
  row.marker:Hide()
  row.health:SetMinMaxValues(0, 1)
  row.health:SetValue(0)
  row.targetGlow:SetAlpha(0)
  row.focusGlow:SetAlpha(0)
  row.frame:SetAlpha(0.3)
  row.frame:Show()
  silence(row.frame)
end

local SAMPLES = {
  { name = "Defias Thug", left = 11.2, health = 0.8 },
  { name = "Defias Pillager", left = 1.6, health = 0.55 },
  { name = "Defias Bandit", left = 0, health = 1 },
}

local function paintSample(row, sample, ghost)
  local cfg = db()
  row.shownUnit = nil
  placeName(row, false)
  bindAura(row.frame, nil)
  if row.frame.aura then row.frame.aura:Hide() end
  row.name:SetText(sample.name)
  row.cue:SetText(cfg.clickable and "name" or "")
  row.marker:Hide()
  row.health:SetMinMaxValues(0, 1)
  row.health:SetValue(sample.health)
  row.targetGlow:SetAlpha(row.index == 1 and 1 or 0)
  row.focusGlow:SetAlpha(0)
  if sample.left > 0 then
    local c = cfg.barColor
    row.sample:SetMinMaxValues(0, DURATION)
    row.sample:SetValue(sample.left)
    row.sample:SetStatusBarColor(c.r, c.g, c.b, 1)
    local t = sample.left <= REFRESH and cfg.refreshColor or cfg.textColor
    row.sampleTime:SetTextColor(t.r, t.g, t.b, t.a)
    row.sampleTime:SetText(string.format("%.1f", sample.left))
    row.sample:Show()
  else
    row.sample:Hide()
  end
  row.frame:SetAlpha(ghost and 0.45 or 1)
  row.frame:Show()
  silence(row.frame)
end

local function scan()
  local cfg = db()
  local locked = inLockdown()
  local infos, current, listed = {}, {}, {}
  for _, unit in ipairs(ui.order) do listed[unit] = true end
  local targetPlate = yes(UnitExists, "target") and plateFor("target") or nil
  for n = 1, StingList.MAX_PLATES do
    local unit = "nameplate" .. n
    if yes(UnitExists, unit) then
      local info = {
        exists = true,
        hostile = yes(UnitCanAttack, "player", unit),
        dead = yes(UnitIsDead, unit),
        tapped = yes(UnitIsTapDenied, unit),
        fighting = yes(UnitAffectingCombat, unit),
      }
      if info.hostile and not info.dead then
        if targetPlate then info.target = plateFor(unit) == targetPlate
        else info.target = yes(UnitIsUnit, unit, "target") end
        info.inRange = stingInRange(unit)
        -- Idle enemies join before combat. Once combat locks the rows, keep the ones already listed.
        local nearby = cfg.nearby and (not locked or listed[unit] == true)
        if StingList.Eligible(info, nearby) then
          infos[unit] = info
          current[#current + 1] = unit
        end
      end
    end
  end
  local function idle(unit)
    local info = infos[unit]
    return not info.fighting and not info.target
  end
  local order = StingList.Order(ui.order, current, idle)
  -- In combat, Assign places newcomers into whatever rows are free.
  ui.order = locked and order or StingList.Limit(order, infos, ROWS)
  return infos
end

local function apply()
  if not ui.root then return end
  if inLockdown() then
    ui.pending = true
    return
  end
  ui.pending = false
  local cfg = db()
  local m = metrics()
  ui.metrics = m
  ui.root:SetScale(cfg.scale)
  ui.root:ClearAllPoints()
  ui.root:SetPoint(cfg.point, UIParent, cfg.relativePoint, cfg.x, cfg.y)
  ui.root:SetSize(WIDTH, m.height)
  ui.clicks:SetSize(WIDTH, m.step * ROWS)
  for _, row in ipairs(ui.rows) do
    styleRow(row, m)
    row.shownUnit = nil
  end
  ui.mover:SetSize(WIDTH, m.step * #SAMPLES)
  ui.mover:SetShown(cfg.show and not cfg.locked)
  applyFont(ui.status, 0.9)
  applyPlates()
end

local function refresh(entering)
  if not ui.root then return end
  local cfg = db()
  local now = GetTime()
  local locked = inLockdown()
  if ui.statusUntil and now > ui.statusUntil then
    ui.status:Hide()
    ui.statusUntil = nil
  end
  paintPlates(now)
  if not cfg.show then
    if not locked then ui.armedFight = false end
    for _, row in ipairs(ui.rows) do
      clearRow(row)
      if not locked then row.unit = nil; disarm(row) end
    end
    return
  end

  if entering then ui.enteringUntil = now + 1 end
  local fighting = locked or (ui.enteringUntil and now < ui.enteringUntil) or yes(UnitAffectingCombat, "player")
  local infos = scan()
  local preview = ns.HUD and ns.HUD.PreviewEnabled and ns.HUD.PreviewEnabled()
  local sample = not fighting and (not cfg.locked or (preview and #ui.order == 0))

  if sample then
    ui.armedFight = false
    for i, row in ipairs(ui.rows) do
      row.unit = nil
      disarm(row)
      if SAMPLES[i] then paintSample(row, SAMPLES[i], not cfg.locked and not preview)
      else clearRow(row) end
    end
    return
  end

  local frozen = locked and ui.armedFight
  if frozen then
    for _, row in ipairs(ui.rows) do
      if row.unit and row.gen ~= ui.generation[row.unit] then row.unit = nil end
    end
  end
  ui.names = {}
  ui.counts = cfg.clickable and countNames() or {}
  StingList.Assign(ui.rows, ui.order, frozen, fits)
  for _, row in ipairs(ui.rows) do row.gen = row.unit and ui.generation[row.unit] or nil end
  if not locked then
    ui.armedFight = cfg.clickable and cfg.locked
    prepareClicks(ui.armedFight, fighting)
  end

  local last = 0
  for i, row in ipairs(ui.rows) do
    if row.unit then
      paintRow(row, infos[row.unit])
      last = i
    elseif frozen and row.armed then
      paintEmpty(row)
      last = i
    else
      clearRow(row)
      row.shownUnit = nil
    end
  end
  local m = ui.metrics
  ui.status:ClearAllPoints()
  ui.status:SetPoint("TOPLEFT", ui.root, "TOPLEFT", 0, -last * m.step)
  ui.names = nil
end

-- Public ---------------------------------------------------------------------

function StingList.Get(field)
  local value = db()[field]
  if type(DEFAULTS[field]) == "table" then return copyColor(value, DEFAULTS[field]) end
  return value
end

function StingList.Set(field, value)
  if DEFAULTS[field] == nil then return end
  db()[field] = normalize(field, value)
  ui.keysAt = nil
  apply()
  if ui.pending then notify("Sting list changes apply after combat.") end
  refresh()
end

function StingList.SetHoverKey(key)
  local cfg = db()
  if key == nil then
    cfg.customKey = nil
  else
    key = StingList.HoverKey(key)
    if not key then return false end
    cfg.customKey = key
  end
  ui.keysAt = nil
  refresh()
  return true
end

function StingList.HoverKeys()
  return hoverKeys()
end

function StingList.Reset()
  local cfg = db()
  for field in pairs(DEFAULTS) do cfg[field] = normalize(field, nil) end
  cfg.customKey = nil
  apply()
  refresh()
end

function StingList.Refresh()
  refresh()
end

local function build()
  ui.root = CreateFrame("Frame", "RotatorStingList", UIParent)
  ui.root:SetMovable(true)
  ui.root:SetClampedToScreen(true)
  ui.root:SetFrameStrata("MEDIUM")
  silence(ui.root)

  ui.clicks = CreateFrame("Frame", "RotatorStingListClicks", ui.root, "SecureHandlerBaseTemplate")
  ui.clicks:SetPoint("TOPLEFT", ui.root, "TOPLEFT")
  ui.clicks:SetFrameLevel(ui.root:GetFrameLevel() + 20)
  silence(ui.clicks)

  for i = 1, ROWS do
    local row = buildRow(i)
    buildClick(row)
    ui.rows[i] = row
  end

  ui.mover = CreateFrame("Frame", nil, ui.root)
  ui.mover:SetPoint("TOPLEFT", ui.root, "TOPLEFT")
  ui.mover:SetFrameLevel(ui.root:GetFrameLevel() + 40)
  setMouse(ui.mover, true, true)
  ui.mover:RegisterForDrag("LeftButton")
  ui.mover:SetScript("OnDragStart", function()
    if not db().locked and not inLockdown() then ui.root:StartMoving() end
  end)
  ui.mover:SetScript("OnDragStop", function()
    if inLockdown() then return end
    ui.root:StopMovingOrSizing()
    local point, _, rel, x, y = ui.root:GetPoint(1)
    local cfg = db()
    cfg.point, cfg.relativePoint, cfg.x, cfg.y = point, rel, x, y
  end)
  ui.mover:Hide()

  ui.status = ui.root:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ui.status:SetWidth(WIDTH + 60)
  ui.status:SetJustifyH("LEFT")
  ui.status:Hide()
  apply()
  refresh()
end

function StingList.Init()
  if ui.events or not ns.isHunter then return end
  local events = CreateFrame("Frame")
  ui.events = events
  for _, event in ipairs({
    "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED",
    "RAID_TARGET_UPDATE", "PLAYER_ENTERING_WORLD",
  }) do
    pcall(events.RegisterEvent, events, event)
  end
  events:SetScript("OnEvent", function(_, event, unit)
    if event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
      if not isSecret(unit) and unit then
        ui.generation[unit] = (ui.generation[unit] or 0) + 1
        if event == "NAME_PLATE_UNIT_REMOVED" then
          releasePlateBar(unit)
          for i = #ui.order, 1, -1 do
            if ui.order[i] == unit then table.remove(ui.order, i) end
          end
          for _, row in ipairs(ui.rows) do
            if row.unit == unit then
              row.unit = nil
              clearRow(row)
              row.shownUnit = nil
            end
          end
        end
      end
      ui.dirty = true
      return
    end
    if event == "PLAYER_REGEN_ENABLED" then
      if not ui.root then build() end
      if ui.pending then apply() end
    end
    -- PLAYER_REGEN_DISABLED arrives just before lockdown: the last chance to bind rows.
    refresh(event == "PLAYER_REGEN_DISABLED")
  end)
  local elapsed = 0
  events:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if ui.dirty or elapsed >= 0.2 then
      elapsed, ui.dirty = 0, false
      refresh()
    end
  end)
  if Names then Names.Init(notify) end
  if not inLockdown() then build() end
end
