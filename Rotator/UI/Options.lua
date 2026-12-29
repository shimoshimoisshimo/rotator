local ADDON_NAME, ns = ...

ns.Options = ns.Options or {}
local Options = ns.Options

local category
local stingSetting
local registered = false

-- Pixel input row for Keybind size. The template is in OptionsRows.xml.
RotatorFontSizeInitializerMixin = {}

function RotatorFontSizeInitializerMixin:GetExtent()
  return 32
end

RotatorFontSizeRowMixin = {}

local function commitFontSize(row)
  if not row or not row.setting or not row.Box then return end
  local n = tonumber(row.Box:GetText())
  if n then
    row.setting:SetValue(n)
  end
  row.Box:SetText(tostring(row.setting:GetValue()))
end

-- Dropdowns and the keybind checkbox sit in one column. The number box
-- should start on that same left edge instead of the far right of the row.
local function alignFontSizeBox(row)
  if not row or not row.Box or not row.GetLeft then return end
  local rowLeft = row:GetLeft()
  local parent = row:GetParent()
  if not rowLeft or not parent or not parent.GetChildren then return end
  local column
  local function consider(frame)
    if not frame or frame == row or not frame.GetLeft or not frame.IsShown or not frame:IsShown() then return end
    local left = frame:GetLeft()
    if not left then return end
    local rel = left - rowLeft
    if rel > 120 and (not column or rel < column) then
      column = rel
    end
  end
  local function scan(frame, depth)
    if not frame or depth > 4 or not frame.GetChildren then return end
    for _, child in ipairs({ frame:GetChildren() }) do
      consider(child)
      scan(child, depth + 1)
    end
  end
  for _, sibling in ipairs({ parent:GetChildren() }) do
    if sibling ~= row then scan(sibling, 1) end
  end
  if column then
    row.Box:ClearAllPoints()
    row.Box:SetPoint("LEFT", row, "LEFT", column, 0)
  end
  if row.Suffix then
    row.Suffix:ClearAllPoints()
    row.Suffix:SetPoint("LEFT", row.Box, "RIGHT", 6, 0)
  end
end

function RotatorFontSizeRowMixin:Init(initializer)
  self.initializer = initializer
  local data = initializer.GetData and initializer:GetData() or {}
  self.setting = data.setting
  self.tooltip = data.tooltip
  if self.Text and self.setting and self.setting.GetName then
    self.Text:SetText(self.setting:GetName())
  end
  if self.Box then
    self.Box:SetAutoFocus(false)
    self.Box:SetNumeric(true)
    self.Box:SetMaxLetters(2)
    self.Box:SetText(self.setting and tostring(self.setting:GetValue()) or "")
    self.Box:SetScript("OnEnterPressed", function(box)
      commitFontSize(self)
      box:ClearFocus()
    end)
    self.Box:SetScript("OnEditFocusLost", function()
      commitFontSize(self)
    end)
    self.Box:SetScript("OnEscapePressed", function(box)
      box:SetText(self.setting and tostring(self.setting:GetValue()) or "")
      box:ClearFocus()
    end)
    if self.Suffix then
      self.Suffix:ClearAllPoints()
      self.Suffix:SetPoint("LEFT", self.Box, "RIGHT", 6, 0)
    end
  end
  self:SetScript("OnEnter", function(frame)
    if not frame.tooltip or not GameTooltip then return end
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    GameTooltip:SetText(frame.tooltip, nil, nil, nil, nil, true)
    GameTooltip:Show()
  end)
  self:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  alignFontSizeBox(self)
  if C_Timer and C_Timer.After then
    C_Timer.After(0, function()
      if self.initializer then alignFontSizeBox(self) end
    end)
  end
end

function RotatorFontSizeRowMixin:Release()
  if self.Box then
    self.Box:ClearFocus()
    self.Box:SetScript("OnEnterPressed", nil)
    self.Box:SetScript("OnEditFocusLost", nil)
    self.Box:SetScript("OnEscapePressed", nil)
  end
  self:SetScript("OnEnter", nil)
  self:SetScript("OnLeave", nil)
  self.initializer = nil
  self.setting = nil
  self.tooltip = nil
end

local function addFontSizeInput(layout, setting, tooltip)
  if not (layout and layout.AddInitializer and CreateFromMixins and SettingsListElementInitializer) then
    return false
  end
  local ok = pcall(function()
    local mixin = CreateFromMixins(SettingsListElementInitializer, RotatorFontSizeInitializerMixin)
    local initializer = mixin
    initializer:Init("RotatorFontSizeRowTemplate", { setting = setting, tooltip = tooltip })
    layout:AddInitializer(initializer)
  end)
  return ok
end

local function varTypeBool()
  return (Settings.VarType and Settings.VarType.Boolean) or "boolean"
end

local function varTypeNumber()
  return (Settings.VarType and Settings.VarType.Number) or "number"
end

local function varTypeString()
  return (Settings.VarType and Settings.VarType.String) or "string"
end

local function defaultTrue()
  if Settings.Default and Settings.Default.True ~= nil then return Settings.Default.True end
  return true
end

local function defaultFalse()
  if Settings.Default and Settings.Default.False ~= nil then return Settings.Default.False end
  return false
end

local function getTrackSting()
  if ns.State and ns.State.TrackSting then return ns.State.TrackSting() end
  return not RotatorDB or RotatorDB.sting ~= false
end

local function setTrackSting(value)
  value = value and true or false
  if ns.State and ns.State.SetTrackSting then
    ns.State.SetTrackSting(value)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.sting = value
  end
  if ns.HUD and ns.HUD.Refresh then pcall(ns.HUD.Refresh) end
end

local function getMode()
  local mode = RotatorDB and RotatorDB.mode
  if mode == "melee" or mode == "ranged" then return mode end
  return "auto"
end

local function setMode(value)
  if ns.State and ns.State.SetMode then
    ns.State.SetMode(value)
  else
    RotatorDB = RotatorDB or {}
    if value == "melee" or value == "ranged" then
      RotatorDB.mode = value
    else
      RotatorDB.mode = nil
    end
  end
  if ns.HUD and ns.HUD.Refresh then pcall(ns.HUD.Refresh) end
end

local function getHudLocked()
  local hud = RotatorDB and RotatorDB.hud
  if hud and hud.locked == false then return false end
  return true
end

local function setHudLocked(value)
  if ns.HUD and ns.HUD.SetLocked then
    ns.HUD.SetLocked(value and true or false)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    RotatorDB.hud.locked = value and true or false
  end
end

local function getHudScale()
  local hud = RotatorDB and RotatorDB.hud
  local scale = hud and hud.scale
  if type(scale) ~= "number" then return 1 end
  return scale
end

local function setHudScale(value)
  if ns.HUD and ns.HUD.SetScale then
    ns.HUD.SetScale(value)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    RotatorDB.hud.scale = value
  end
end

local function getNextScale()
  local hud = RotatorDB and RotatorDB.hud
  local scale = hud and hud.nextScale
  if type(scale) ~= "number" then
    scale = hud and hud.scale
  end
  if type(scale) ~= "number" then return 1 end
  return scale
end

local function setNextScale(value)
  if ns.HUD and ns.HUD.SetNextScale then
    ns.HUD.SetNextScale(value)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    RotatorDB.hud.nextScale = value
  end
end

local function getTrackScale()
  local hud = RotatorDB and RotatorDB.hud
  local scale = hud and hud.trackScale
  if type(scale) ~= "number" then
    scale = hud and hud.scale
  end
  if type(scale) ~= "number" then return 1 end
  return scale
end

local function setTrackScale(value)
  if ns.HUD and ns.HUD.SetTrackScale then
    ns.HUD.SetTrackScale(value)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    RotatorDB.hud.trackScale = value
  end
end

local function getShowTrack()
  if ns.HUD and ns.HUD.TrackShown then return ns.HUD.TrackShown() end
  local hud = RotatorDB and RotatorDB.hud
  if hud and hud.showTrack == false then return false end
  return true
end

local function setShowTrack(value)
  if ns.HUD and ns.HUD.SetShowTrack then
    ns.HUD.SetShowTrack(value and true or false)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    RotatorDB.hud.showTrack = value and true or false
  end
end

local function getTrackLocked()
  if ns.HUD and ns.HUD.TrackLocked then return ns.HUD.TrackLocked() end
  local hud = RotatorDB and RotatorDB.hud
  if hud and hud.trackLocked == false then return false end
  return true
end

local function setTrackLocked(value)
  if ns.HUD and ns.HUD.SetTrackLocked then
    ns.HUD.SetTrackLocked(value and true or false)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    RotatorDB.hud.trackLocked = value and true or false
  end
end

local DEFAULT_ICON_BORDER_HEX = "ffffffff"
local DEFAULT_CD_NUMBER_HEX = "fff2f0bf"

local function chromeKind(kind)
  if kind == "next" then return "next" end
  if kind == "track" then return "track" end
  return "hud"
end

local function choiceOptions(choices)
  local container = Settings.CreateControlTextContainer()
  for i = 1, #choices do
    container:Add(choices[i][1], choices[i][2])
  end
  return container:GetData()
end

local function skinOptions()
  return choiceOptions({
    { "classic", "Classic" },
    { "flat", "Flat" },
    { "dark", "Dark" },
    { "blizzard", "Blizzard" },
  })
end

local function barBorderOptions()
  return choiceOptions({
    { "normal", "Normal" },
    { "thin", "Thin" },
    { "none", "None" },
  })
end

local function fontOptions()
  return choiceOptions({
    { "game", "Game" },
    { "friz", "Friz" },
    { "skurri", "Skurri" },
    { "morpheus", "Morpheus" },
  })
end

local function outlineOptions()
  return choiceOptions({
    { "game", "Game" },
    { "none", "None" },
    { "thin", "Thin" },
    { "thick", "Thick" },
  })
end

local function cdAnimOptions()
  return choiceOptions({
    { "sweep", "Sweep" },
    { "swipe", "Swipe" },
  })
end

local function hotkeyPosOptions()
  return choiceOptions({
    { "topright", "Top right" },
    { "topleft", "Top left" },
    { "top", "Top" },
    { "bottomright", "Bottom right" },
    { "bottomleft", "Bottom left" },
    { "bottom", "Bottom" },
    { "center", "Center" },
  })
end

local function getChromeChoice(kind, field, fallback)
  if ns.HUD and ns.HUD.GetIconChrome then
    local value = ns.HUD.GetIconChrome(chromeKind(kind), field)
    if value ~= nil then return value end
  end
  return fallback
end

local function setChromeChoice(kind, field, value)
  if ns.HUD and ns.HUD.SetIconChrome then
    ns.HUD.SetIconChrome(chromeKind(kind), field, value)
  end
end

local function getIconBorderStyle(kind)
  if ns.HUD and ns.HUD.GetIconChrome then
    return ns.HUD.GetIconChrome(chromeKind(kind), "style") or "none"
  end
  local hud = RotatorDB and RotatorDB.hud
  local key = chromeKind(kind) == "next" and "nextBorderStyle" or "hudBorderStyle"
  local style = hud and hud[key]
  if type(style) == "string" and style ~= "" then return style end
  return "none"
end

local function setIconBorderStyle(kind, value)
  if ns.HUD and ns.HUD.SetIconChrome then
    ns.HUD.SetIconChrome(chromeKind(kind), "style", value)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    local key = chromeKind(kind) == "next" and "nextBorderStyle" or "hudBorderStyle"
    RotatorDB.hud[key] = value
  end
end

local function getIconBorder(kind)
  if ns.HUD and ns.HUD.GetIconChrome then
    return ns.HUD.GetIconChrome(chromeKind(kind), "border") and true or false
  end
  local hud = RotatorDB and RotatorDB.hud
  local key = chromeKind(kind) == "next" and "nextBorder" or "hudBorder"
  return hud and hud[key] == true
end

local function setIconBorder(kind, value)
  if ns.HUD and ns.HUD.SetIconChrome then
    ns.HUD.SetIconChrome(chromeKind(kind), "border", value and true or false)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    local key = chromeKind(kind) == "next" and "nextBorder" or "hudBorder"
    RotatorDB.hud[key] = value and true or false
  end
end

local function getIconBorderSize(kind)
  if ns.HUD and ns.HUD.GetIconChrome then
    return ns.HUD.GetIconChrome(chromeKind(kind), "size") or 2
  end
  local hud = RotatorDB and RotatorDB.hud
  local key = chromeKind(kind) == "next" and "nextBorderSize" or "hudBorderSize"
  local size = hud and hud[key]
  if type(size) ~= "number" then return 2 end
  return size
end

local function setIconBorderSize(kind, value)
  if ns.HUD and ns.HUD.SetIconChrome then
    ns.HUD.SetIconChrome(chromeKind(kind), "size", value)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    local key = chromeKind(kind) == "next" and "nextBorderSize" or "hudBorderSize"
    RotatorDB.hud[key] = value
  end
end

local function getHudPreview()
  if ns.HUD and ns.HUD.PreviewEnabled then return ns.HUD.PreviewEnabled() end
  local hud = RotatorDB and RotatorDB.hud
  return hud and hud.preview == true
end

local function setHudPreview(value)
  if ns.HUD and ns.HUD.SetPreview then
    ns.HUD.SetPreview(value and true or false)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    RotatorDB.hud.preview = value and true or false
  end
end

local function getShowStingBar()
  if ns.HUD and ns.HUD.StingBarShown then return ns.HUD.StingBarShown() end
  local hud = RotatorDB and RotatorDB.hud
  if hud and hud.showStingBar == false then return false end
  return true
end

local function setShowStingBar(value)
  if ns.HUD and ns.HUD.SetShowStingBar then
    ns.HUD.SetShowStingBar(value and true or false)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    RotatorDB.hud.showStingBar = value and true or false
  end
end

local function getShowHud()
  if ns.HUD and ns.HUD.HudShown then return ns.HUD.HudShown() end
  local hud = RotatorDB and RotatorDB.hud
  if hud and hud.showHud == false then return false end
  return true
end

local function setShowHud(value)
  if ns.HUD and ns.HUD.SetShowHud then
    ns.HUD.SetShowHud(value and true or false)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    RotatorDB.hud.showHud = value and true or false
  end
end

local function getShowNextIcon()
  local hud = RotatorDB and RotatorDB.hud
  return hud and hud.showNextIcon == true
end

local function setShowNextIcon(value)
  if ns.HUD and ns.HUD.SetShowNextIcon then
    ns.HUD.SetShowNextIcon(value and true or false)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    RotatorDB.hud.showNextIcon = value and true or false
  end
end

local function getNextCdNumber()
  if ns.HUD and ns.HUD.NextCdNumberShown then return ns.HUD.NextCdNumberShown() end
  local hud = RotatorDB and RotatorDB.hud
  if hud and hud.nextCdNumber == false then return false end
  return true
end

local function setNextCdNumber(value)
  if ns.HUD and ns.HUD.SetIconChrome then
    ns.HUD.SetIconChrome("next", "cdNumber", value and true or false)
  elseif ns.HUD and ns.HUD.SetNextCdNumber then
    ns.HUD.SetNextCdNumber(value and true or false)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    RotatorDB.hud.nextCdNumber = value and true or false
  end
end

local function getTestMode()
  if ns.TestMode and ns.TestMode.Enabled then return ns.TestMode.Enabled() end
  return RotatorDB and RotatorDB.testmode == true
end

local function setTestMode(value)
  if ns.TestMode and ns.TestMode.SetEnabled then
    ns.TestMode.SetEnabled(value and true or false)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.testmode = value and true or false
  end
end

local DEFAULT_PRESS_HEX = "ff40ff66"
local DEFAULT_NEXT_HEX = "fff2b326"

local function clampByte(n)
  n = math.floor((tonumber(n) or 0) * 255 + 0.5)
  if n < 0 then return 0 end
  if n > 255 then return 255 end
  return n
end

local function colorToHex(c, fallback)
  if type(c) ~= "table" then return fallback end
  return string.format(
    "%02x%02x%02x%02x",
    clampByte(c.a ~= nil and c.a or 1),
    clampByte(c.r),
    clampByte(c.g),
    clampByte(c.b)
  )
end

local function hexToRgba(hex, fallbackHex)
  hex = type(hex) == "string" and hex:gsub("^#", ""):lower() or ""
  if #hex ~= 6 and #hex ~= 8 then
    hex = fallbackHex
  end
  local a, r, g, b
  if #hex == 8 then
    a = tonumber(hex:sub(1, 2), 16)
    r = tonumber(hex:sub(3, 4), 16)
    g = tonumber(hex:sub(5, 6), 16)
    b = tonumber(hex:sub(7, 8), 16)
  else
    a = 255
    r = tonumber(hex:sub(1, 2), 16)
    g = tonumber(hex:sub(3, 4), 16)
    b = tonumber(hex:sub(5, 6), 16)
  end
  return (r or 255) / 255, (g or 255) / 255, (b or 255) / 255, (a or 255) / 255
end

local function getIconBorderHex(kind)
  if ns.HUD and ns.HUD.GetIconChrome then
    return colorToHex(ns.HUD.GetIconChrome(chromeKind(kind), "color"), DEFAULT_ICON_BORDER_HEX)
  end
  local hud = RotatorDB and RotatorDB.hud
  local key = chromeKind(kind) == "next" and "nextBorderColor" or "hudBorderColor"
  return colorToHex(hud and hud[key], DEFAULT_ICON_BORDER_HEX)
end

local function setIconBorderHex(kind, hex)
  local r, g, b, a = hexToRgba(hex, DEFAULT_ICON_BORDER_HEX)
  if ns.HUD and ns.HUD.SetIconChrome then
    ns.HUD.SetIconChrome(chromeKind(kind), "color", { r = r, g = g, b = b, a = a })
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    local key = chromeKind(kind) == "next" and "nextBorderColor" or "hudBorderColor"
    RotatorDB.hud[key] = { r = r, g = g, b = b, a = a }
  end
end

local function getBorderHex(which)
  local fallback = which == "next" and DEFAULT_NEXT_HEX or DEFAULT_PRESS_HEX
  if ns.HUD and ns.HUD.GetBorderColor then
    return colorToHex(ns.HUD.GetBorderColor(which), fallback)
  end
  local hud = RotatorDB and RotatorDB.hud
  local key = which == "next" and "nextColor" or "pressColor"
  return colorToHex(hud and hud[key], fallback)
end

local function setBorderHex(which, hex)
  local fallback = which == "next" and DEFAULT_NEXT_HEX or DEFAULT_PRESS_HEX
  local r, g, b, a = hexToRgba(hex, fallback)
  if ns.HUD and ns.HUD.SetBorderColor then
    ns.HUD.SetBorderColor(which, r, g, b, a)
  else
    RotatorDB = RotatorDB or {}
    RotatorDB.hud = RotatorDB.hud or {}
    local key = which == "next" and "nextColor" or "pressColor"
    RotatorDB.hud[key] = { r = r, g = g, b = b, a = a }
  end
end

local function openBorderColorPicker(which)
  local fallback = which == "next" and DEFAULT_NEXT_HEX or DEFAULT_PRESS_HEX
  local r, g, b, a = hexToRgba(getBorderHex(which), fallback)
  local function apply(nr, ng, nb, na)
    setBorderHex(which, colorToHex({ r = nr, g = ng, b = nb, a = na }, fallback))
    Options.Refresh()
  end
  if ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow then
    ColorPickerFrame:SetupColorPickerAndShow({
      r = r, g = g, b = b,
      hasOpacity = true,
      opacity = a,
      swatchFunc = function()
        local nr, ng, nb = ColorPickerFrame:GetColorRGB()
        local na = ColorPickerFrame.GetColorAlpha and ColorPickerFrame:GetColorAlpha() or a
        apply(nr, ng, nb, na)
      end,
      opacityFunc = function()
        local nr, ng, nb = ColorPickerFrame:GetColorRGB()
        local na = ColorPickerFrame.GetColorAlpha and ColorPickerFrame:GetColorAlpha() or a
        apply(nr, ng, nb, na)
      end,
      cancelFunc = function()
        local pr, pg, pb, pa = r, g, b, a
        if ColorPickerFrame.GetPreviousValues then
          pr, pg, pb, pa = ColorPickerFrame:GetPreviousValues()
        end
        apply(pr or r, pg or g, pb or b, pa or a)
      end,
    })
    return
  end
  if ColorPickerFrame and ColorPicker_Show then
    ColorPickerFrame.hasOpacity = true
    ColorPickerFrame.opacity = 1 - a
    ColorPickerFrame.func = function()
      local nr, ng, nb = ColorPickerFrame:GetColorRGB()
      local na = 1 - (OpacitySliderFrame and OpacitySliderFrame:GetValue() or 0)
      apply(nr, ng, nb, na)
    end
    ColorPickerFrame.opacityFunc = ColorPickerFrame.func
    ColorPickerFrame.cancelFunc = function()
      apply(r, g, b, a)
    end
    ColorPickerFrame:SetColorRGB(r, g, b)
    ColorPicker_Show(ColorPickerFrame)
  end
end

local function modeOptions()
  local container = Settings.CreateControlTextContainer()
  container:Add("auto", "Auto (Survival most points → melee)")
  container:Add("melee", "Force Survival Melee")
  container:Add("ranged", "Force ranged (BM / MM)")
  return container:GetData()
end

local stingListVariables = {}

local function addStingListOptions(cat, layout)
  local list = ns.StingList
  if not (list and list.Get) then return end
  local function setting(field, kind, label, default, get, set)
    local variable = "Rotator_StingList" .. field:sub(1, 1):upper() .. field:sub(2)
    stingListVariables[#stingListVariables + 1] = variable
    return Settings.RegisterProxySetting(cat, variable, kind, label, default,
      get or function() return list.Get(field) end,
      set or function(value) list.Set(field, value) end)
  end
  local function check(field, label, tooltip)
    Settings.CreateCheckbox(cat, setting(field, varTypeBool(), label, defaultTrue()), tooltip)
  end
  check("show", "Show Sting list", "Lists nearby enemies with the Serpent Sting time left on each. Enemy nameplates must be on.")
  check("locked", "Lock Sting list", "When unlocked, sample rows stay visible so you can drag the list. Lock it again when you are done.")
  if Settings.CreateSlider and Settings.CreateSliderOptions then
    local options = Settings.CreateSliderOptions(0.5, 2.0, 0.05)
    if options.SetLabelFormatter and MinimalSliderWithSteppersMixin and FormatPercentage then
      pcall(function()
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, FormatPercentage)
      end)
    end
    Settings.CreateSlider(cat, setting("scale", varTypeNumber(), "Sting list scale", 1), options, "Size of the Sting list.")
  end
  check("clickable", "Clickable rows",
    "Left-click targets the mob and right-click casts Serpent Sting on it, when the row could be prepared before combat. "
      .. "Rows use the mob's name, or focus or a boss unit. Rows that can't target highlight the mob's nameplate instead.")
  check("hoverKey", "Sting key on hovered row",
    "While hovering a clickable row, your Serpent Sting key casts on that row's mob. Change the key with /rotator stinglist key.")
  check("nearby", "Include nearby enemies",
    "Also list nearby enemies that aren't fighting yet, including out of combat. Those rows are prepared for clicks when combat starts.")
  check("learnNames", "Learn dungeon mob names",
    "In dungeons, target an unknown mob before combat and left-click its row to learn its name quietly. "
      .. "Right-click an unknown row to learn it with a ping instead. Similar mobs reuse the name. "
      .. "Clear them with /rotator stinglist forget.")
  check("badges", "Show nameplate badges", "Shows each row's number and Sting indicator above that mob's nameplate.")
  if Settings.CreateDropdown and Settings.CreateControlTextContainer then
    local function dropdown(field, label, default, options, tooltip)
      Settings.CreateDropdown(cat, setting(field, varTypeString(), label, default), options, tooltip)
    end
    dropdown("skin", "Skin", "flat", skinOptions, "Classic uses the tooltip frame and status-bar fill. Blizzard uses the cooldown-manager bar. Flat is the plain bar. Dark uses a dark backdrop and border.")
    dropdown("barBorder", "Border", "none", barBorderOptions, "Normal, thin, or no border around each row.")
    dropdown("font", "Font", "game", fontOptions, "Font for the Sting list text.")
    dropdown("outline", "Outline", "game", outlineOptions, "Outline on the Sting list text.")
  end
  local size = setting("fontSize", varTypeNumber(), "Font size", 12)
  local sizeTip = "Sting list text size in pixels."
  if not addFontSizeInput(layout, size, sizeTip) and Settings.CreateSlider and Settings.CreateSliderOptions then
    Settings.CreateSlider(cat, size, Settings.CreateSliderOptions(6, 32, 1), sizeTip)
  end
  if Settings.CreateColorSwatch then
    local function color(field, label, hex, tooltip)
      Settings.CreateColorSwatch(cat, setting(field, varTypeString(), label, hex,
        function() return colorToHex(list.Get(field), hex) end,
        function(value)
          local r, g, b, a = hexToRgba(value, hex)
          list.Set(field, { r = r, g = g, b = b, a = a })
        end), tooltip)
    end
    color("barColor", "Bar color", "f247b852", "Fill color while Serpent Sting is ticking.")
    color("refreshColor", "Refresh color", "f2f2b326", "Color for a missing Sting and for the last 2 seconds.")
    color("textColor", "Text color", "ffffffff", "Color of the names and remaining time.")
    color("bgColor", "Background color", "bf0d0d0d", "Color behind each row.")
  end
  check("showName", "Show name", "Shows the mob's name and number on each row.")
  check("showTime", "Show remaining time", "Shows the remaining seconds on each Sting bar.")
end

function Options.Refresh()
  if not registered then return end
  if Settings and Settings.NotifyUpdate then
    for _, variable in ipairs(stingListVariables) do pcall(Settings.NotifyUpdate, variable) end
    pcall(Settings.NotifyUpdate, "Rotator_TrackSting")
    pcall(Settings.NotifyUpdate, "Rotator_Mode")
    pcall(Settings.NotifyUpdate, "Rotator_HudLocked")
    pcall(Settings.NotifyUpdate, "Rotator_HudScale")
    pcall(Settings.NotifyUpdate, "Rotator_ShowHud")
    pcall(Settings.NotifyUpdate, "Rotator_ShowNextIcon")
    pcall(Settings.NotifyUpdate, "Rotator_NextCdNumber")
    pcall(Settings.NotifyUpdate, "Rotator_NextCdFont")
    pcall(Settings.NotifyUpdate, "Rotator_NextCdFontSize")
    pcall(Settings.NotifyUpdate, "Rotator_NextCdOutline")
    pcall(Settings.NotifyUpdate, "Rotator_NextCdColor")
    pcall(Settings.NotifyUpdate, "Rotator_HudPreview")
    pcall(Settings.NotifyUpdate, "Rotator_NextIconScale")
    pcall(Settings.NotifyUpdate, "Rotator_ShowTrack")
    pcall(Settings.NotifyUpdate, "Rotator_TrackLocked")
    pcall(Settings.NotifyUpdate, "Rotator_TrackScale")
    pcall(Settings.NotifyUpdate, "Rotator_TrackSkin")
    pcall(Settings.NotifyUpdate, "Rotator_HudSkin")
    pcall(Settings.NotifyUpdate, "Rotator_HudBarBorder")
    pcall(Settings.NotifyUpdate, "Rotator_HudFont")
    pcall(Settings.NotifyUpdate, "Rotator_HudFontSize")
    pcall(Settings.NotifyUpdate, "Rotator_HudOutline")
    pcall(Settings.NotifyUpdate, "Rotator_HudHotkey")
    pcall(Settings.NotifyUpdate, "Rotator_HudHotkeyPos")
    pcall(Settings.NotifyUpdate, "Rotator_HudCdAnim")
    pcall(Settings.NotifyUpdate, "Rotator_NextSkin")
    pcall(Settings.NotifyUpdate, "Rotator_NextBarBorder")
    pcall(Settings.NotifyUpdate, "Rotator_NextFont")
    pcall(Settings.NotifyUpdate, "Rotator_NextFontSize")
    pcall(Settings.NotifyUpdate, "Rotator_NextOutline")
    pcall(Settings.NotifyUpdate, "Rotator_NextHotkey")
    pcall(Settings.NotifyUpdate, "Rotator_NextHotkeyPos")
    pcall(Settings.NotifyUpdate, "Rotator_NextCdAnim")
    pcall(Settings.NotifyUpdate, "Rotator_TestMode")
    pcall(Settings.NotifyUpdate, "Rotator_ShowHighlights")
    pcall(Settings.NotifyUpdate, "Rotator_PressBorderColor")
    pcall(Settings.NotifyUpdate, "Rotator_NextBorderColor")
  end
  if stingSetting and stingSetting.SetValue and stingSetting.GetValue then
    local cur = getTrackSting()
    local ok, shown = pcall(function() return stingSetting:GetValue() end)
    if ok and shown ~= cur then
      pcall(function() stingSetting:SetValue(cur) end)
    end
  end
end

function Options.Open()
  if not registered then
    local ok, err = pcall(Options.Init)
    if not ok then
      print("|cff00ff00Rotator:|r options failed to register: " .. tostring(err))
      return false
    end
  end
  if not category then
    print("|cff00ff00Rotator:|r options not available. Use /rotator sting / mode / lock / scale.")
    return false
  end
  if Settings and Settings.OpenToCategory then
    local id = category.GetID and category:GetID() or category.ID
    if id ~= nil then
      local ok, err = pcall(Settings.OpenToCategory, id)
      if ok then return true end
      print("|cff00ff00Rotator:|r could not open options: " .. tostring(err))
      return false
    end
  end
  print("|cff00ff00Rotator:|r open Esc → Options → AddOns → Rotator")
  return false
end

--- Forever (Interface 16001) Settings vertical layout under Esc → Options → AddOns.
function Options.Init()
  if registered then return true end
  if not (Settings and Settings.RegisterVerticalLayoutCategory
      and Settings.RegisterAddOnCategory and Settings.RegisterProxySetting
      and Settings.CreateCheckbox) then
    return false
  end

  RotatorDB = RotatorDB or {}
  RotatorDB.hud = RotatorDB.hud or {}

  local cat, layout = Settings.RegisterVerticalLayoutCategory("Rotator")
  category = cat

  local function section(title)
    if layout and layout.AddInitializer and CreateSettingsListSectionHeaderInitializer then
      pcall(function()
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(title))
      end)
    end
  end

  section("Priority")
  stingSetting = Settings.RegisterProxySetting(
    cat, "Rotator_TrackSting", varTypeBool(), "Track Serpent Sting", defaultTrue(),
    getTrackSting, setTrackSting
  )
  Settings.CreateCheckbox(
    cat, stingSetting,
    "When off, Serpent Sting leaves the priority plan (and melee Back out for Sting). "
      .. "Also /rotator sting, or Key Bindings → Rotator."
  )

  section("Plan")
  if Settings.CreateDropdown and Settings.CreateControlTextContainer then
    local modeSetting = Settings.RegisterProxySetting(
      cat, "Rotator_Mode", varTypeString(), "Rotation plan", "auto",
      getMode, setMode
    )
    Settings.CreateDropdown(
      cat, modeSetting, modeOptions,
      "Auto uses Survival Melee when Survival has strictly the most talent points. Same as /rotator mode."
    )
  end

  section("HUD")
  local showHudSetting = Settings.RegisterProxySetting(
    cat, "Rotator_ShowHud", varTypeBool(), "Show HUD", defaultTrue(),
    getShowHud, setShowHud
  )
  Settings.CreateCheckbox(
    cat, showHudSetting,
    "Shows the plan HUD: main icon, queue, and cooldown row. The next action icon has its own checkbox."
  )

  local lockSetting = Settings.RegisterProxySetting(
    cat, "Rotator_HudLocked", varTypeBool(), "Lock HUD", defaultTrue(),
    getHudLocked, setHudLocked
  )
  Settings.CreateCheckbox(
    cat, lockSetting,
    "When unlocked, drag the plan HUD and next action icon. Same as /rotator lock | unlock. "
      .. "The tracking helper and the Serpent Sting duration bar have their own locks."
  )

  if Settings.CreateSlider and Settings.CreateSliderOptions then
    local scaleSetting = Settings.RegisterProxySetting(
      cat, "Rotator_HudScale", varTypeNumber(), "HUD scale", 1,
      getHudScale, setHudScale
    )
    local sliderOptions = Settings.CreateSliderOptions(0.5, 2.0, 0.05)
    if sliderOptions.SetLabelFormatter and MinimalSliderWithSteppersMixin and FormatPercentage then
      pcall(function()
        sliderOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, FormatPercentage)
      end)
    end
    Settings.CreateSlider(cat, scaleSetting, sliderOptions, "Same as /rotator scale 50-200.")
  end

  local nextIconSetting = Settings.RegisterProxySetting(
    cat, "Rotator_ShowNextIcon", varTypeBool(), "Next action icon", defaultFalse(),
    getShowNextIcon, setShowNextIcon
  )
  Settings.CreateCheckbox(
    cat, nextIconSetting,
    "Shows one large icon for the spell to press now, near your character. "
      .. "The plan HUD stays as it is. Appearance options are under Next action appearance."
  )

  local previewSetting = Settings.RegisterProxySetting(
    cat, "Rotator_HudPreview", varTypeBool(), "HUD preview", defaultFalse(),
    getHudPreview, setHudPreview
  )
  Settings.CreateCheckbox(
    cat, previewSetting,
    "Shows the plan HUD and the next action icon with no target, and walks the current rotation "
      .. "in priority order, including cooldown sweeps and Sting refreshes. Same as /rotator preview."
  )

  if layout and layout.AddInitializer and CreateSettingsButtonInitializer then
    pcall(function()
      layout:AddInitializer(CreateSettingsButtonInitializer(
        "HUD position",
        "Reset",
        function()
          if ns.HUD and ns.HUD.Reset then ns.HUD.Reset() end
          Options.Refresh()
          print("|cff00ff00Rotator:|r HUD reset")
        end,
        "Default position, scale, and lock. Same as /rotator reset.",
        true
      ))
    end)
  end

  local function addAppearance(kind, prefix, title)
    section(title)
    if kind == "next" and Settings.CreateSlider and Settings.CreateSliderOptions then
      local nextScaleSetting = Settings.RegisterProxySetting(
        cat, "Rotator_NextIconScale", varTypeNumber(), "Next action icon scale", 1,
        getNextScale, setNextScale
      )
      local nextSliderOptions = Settings.CreateSliderOptions(0.5, 2.0, 0.05)
      if nextSliderOptions.SetLabelFormatter and MinimalSliderWithSteppersMixin and FormatPercentage then
        pcall(function()
          nextSliderOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, FormatPercentage)
        end)
      end
      Settings.CreateSlider(
        cat, nextScaleSetting, nextSliderOptions,
        "Size of the next action icon. Independent of the plan HUD scale."
      )
    end
    if not (Settings.CreateDropdown and Settings.CreateControlTextContainer) then return end
    local function dropdown(variable, label, fallback, getterField, options, tooltip)
      local setting = Settings.RegisterProxySetting(
        cat, variable, varTypeString(), label, fallback,
        function() return getChromeChoice(kind, getterField, fallback) end,
        function(value) setChromeChoice(kind, getterField, value) end
      )
      Settings.CreateDropdown(cat, setting, options, tooltip)
    end
    dropdown(prefix .. "Skin", "Skin", "flat", "skin", skinOptions, "Classic and Blizzard use the action-button frame. Flat is the plain icon. Dark adds a dark slot.")
    dropdown(prefix .. "BarBorder", "Border", "none", "barBorder", barBorderOptions, "Normal, thin, or no border around the icons.")
    dropdown(prefix .. "CdAnim", "Cooldown animation", "sweep", "cdAnim", cdAnimOptions, "Sweep is the clockwise clock reveal. Swipe is a vertical shade that clears from the bottom up.")
    if kind == "next" or kind == "hud" then
      local cdNumberSetting = Settings.RegisterProxySetting(
        cat, kind == "next" and "Rotator_NextCdNumber" or "Rotator_HudCdNumber",
        varTypeBool(), "Cooldown number", defaultTrue(),
        function() return getChromeChoice(kind, "cdNumber", true) end,
        function(value) setChromeChoice(kind, "cdNumber", value and true or false) end
      )
      Settings.CreateCheckbox(
        cat, cdNumberSetting,
        "Large countdown in the middle of the icon while that spell is on cooldown. "
          .. "Swipe or sweep still draws underneath."
      )
    end
    if kind == "next" then
      dropdown(prefix .. "CdFont", "Cooldown font", "game", "cdFont", fontOptions, "Font for the cooldown countdown.")
      local cdSizeSetting = Settings.RegisterProxySetting(
        cat, prefix .. "CdFontSize", varTypeNumber(), "Cooldown size", 36,
        function() return getChromeChoice(kind, "cdFontSize", 36) end,
        function(value) setChromeChoice(kind, "cdFontSize", value) end
      )
      local cdSizeTip = "Cooldown countdown size in pixels."
      if not addFontSizeInput(layout, cdSizeSetting, cdSizeTip) and Settings.CreateSlider and Settings.CreateSliderOptions then
        Settings.CreateSlider(cat, cdSizeSetting, Settings.CreateSliderOptions(12, 64, 1), cdSizeTip)
      end
      dropdown(prefix .. "CdOutline", "Cooldown outline", "thick", "cdOutline", outlineOptions, "Outline on the cooldown countdown.")
      if Settings.CreateColorSwatch then
        local cdColorSetting = Settings.RegisterProxySetting(
          cat, prefix .. "CdColor", varTypeString(), "Cooldown color", DEFAULT_CD_NUMBER_HEX,
          function()
            return colorToHex(getChromeChoice(kind, "cdColor", nil), DEFAULT_CD_NUMBER_HEX)
          end,
          function(hex)
            local r, g, b, a = hexToRgba(hex, DEFAULT_CD_NUMBER_HEX)
            setChromeChoice(kind, "cdColor", { r = r, g = g, b = b, a = a })
          end
        )
        Settings.CreateColorSwatch(cat, cdColorSetting, "Color of the cooldown countdown.")
      end
    end
    dropdown(prefix .. "Font", "Keybind font", "game", "font", fontOptions, "Font for the keybind text on the icons.")
    local defaultPx = kind == "next" and 14 or 12
    local sizeSetting = Settings.RegisterProxySetting(
      cat, prefix .. "FontSize", varTypeNumber(), "Keybind size", defaultPx,
      function() return getChromeChoice(kind, "fontSize", defaultPx) end,
      function(value) setChromeChoice(kind, "fontSize", value) end
    )
    local sizeTip = "Keybind text size in pixels."
    if not addFontSizeInput(layout, sizeSetting, sizeTip) and Settings.CreateSlider and Settings.CreateSliderOptions then
      Settings.CreateSlider(cat, sizeSetting, Settings.CreateSliderOptions(6, 32, 1), sizeTip)
    end
    dropdown(prefix .. "Outline", "Keybind outline", "game", "outline", outlineOptions, "Outline on the keybind text.")
    local hotkeySetting = Settings.RegisterProxySetting(
      cat, prefix .. "Hotkey", varTypeBool(), "Show keybind", defaultTrue(),
      function() return getChromeChoice(kind, "hotkey", true) end,
      function(value) setChromeChoice(kind, "hotkey", value) end
    )
    Settings.CreateCheckbox(cat, hotkeySetting, "Shows the action-bar keybind on the icons.")
    dropdown(prefix .. "HotkeyPos", "Keybind position", "topright", "hotkeyPos", hotkeyPosOptions, "Where the keybind text sits on the icon.")
  end
  addAppearance("hud", "Rotator_Hud", "HUD appearance")
  addAppearance("next", "Rotator_Next", "Next action appearance")

  section("Serpent Sting duration bar")
  local stingBarSetting = Settings.RegisterProxySetting(
    cat, "Rotator_ShowStingBar", varTypeBool(), "Show duration bar", defaultTrue(),
    getShowStingBar, setShowStingBar
  )
  Settings.CreateCheckbox(
    cat, stingBarSetting,
    "Shows the Serpent Sting duration bar while Sting is on the current target. "
      .. "The bar drains over the remaining duration and uses the refresh color in the last ~2 seconds. "
      .. "HUD preview walks the same bar with no target. Independent of the plan HUD."
  )
  local function getStingLocked()
    if ns.HUD and ns.HUD.StingLocked then return ns.HUD.StingLocked() end
    local hud = RotatorDB and RotatorDB.hud
    if hud and hud.stingLocked == false then return false end
    return true
  end
  local function setStingLocked(value)
    if ns.HUD and ns.HUD.SetStingLocked then
      ns.HUD.SetStingLocked(value and true or false)
    else
      RotatorDB = RotatorDB or {}
      RotatorDB.hud = RotatorDB.hud or {}
      RotatorDB.hud.stingLocked = value and true or false
    end
  end
  local stingLockSetting = Settings.RegisterProxySetting(
    cat, "Rotator_StingLocked", varTypeBool(), "Lock duration bar", defaultTrue(),
    getStingLocked, setStingLocked
  )
  Settings.CreateCheckbox(
    cat, stingLockSetting,
    "When unlocked, a dim sample bar stays visible so you can drag it. Lock it again when you are done."
  )
  if Settings.CreateSlider and Settings.CreateSliderOptions then
    local stingScaleSetting = Settings.RegisterProxySetting(
      cat, "Rotator_StingScale", varTypeNumber(), "Duration bar scale", 1,
      function()
        local hud = RotatorDB and RotatorDB.hud
        local scale = hud and hud.stingScale
        if type(scale) ~= "number" then return 1 end
        return scale
      end,
      function(value)
        if ns.HUD and ns.HUD.SetStingScale then
          ns.HUD.SetStingScale(value)
        else
          RotatorDB = RotatorDB or {}
          RotatorDB.hud = RotatorDB.hud or {}
          RotatorDB.hud.stingScale = value
        end
      end
    )
    local stingSliderOptions = Settings.CreateSliderOptions(0.5, 2.0, 0.05)
    if stingSliderOptions.SetLabelFormatter and MinimalSliderWithSteppersMixin and FormatPercentage then
      pcall(function()
        stingSliderOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, FormatPercentage)
      end)
    end
    Settings.CreateSlider(
      cat, stingScaleSetting, stingSliderOptions,
      "Size of the Serpent Sting duration bar. Independent of the plan HUD."
    )
  end
  local function getStingChrome(field, fallback)
    if ns.HUD and ns.HUD.GetStingChrome then
      local value = ns.HUD.GetStingChrome(field)
      if value ~= nil then return value end
    end
    return fallback
  end
  local function setStingChrome(field, value)
    if ns.HUD and ns.HUD.SetStingChrome then
      ns.HUD.SetStingChrome(field, value)
    end
  end
  if Settings.CreateDropdown and Settings.CreateControlTextContainer then
    local function stingDropdown(variable, label, fallback, field, options, tooltip)
      local setting = Settings.RegisterProxySetting(
        cat, variable, varTypeString(), label, fallback,
        function() return getStingChrome(field, fallback) end,
        function(value) setStingChrome(field, value) end
      )
      Settings.CreateDropdown(cat, setting, options, tooltip)
    end
    stingDropdown("Rotator_StingSkin", "Skin", "flat", "skin", skinOptions, "Classic uses the tooltip frame and status-bar fill. Blizzard uses the cooldown-manager bar. Flat is the plain bar. Dark uses a dark backdrop and border.")
    stingDropdown("Rotator_StingBarBorder", "Border", "none", "barBorder", barBorderOptions, "Normal, thin, or no border around the duration bar.")
    stingDropdown("Rotator_StingFont", "Font", "game", "font", fontOptions, "Font for the name and remaining time on the duration bar.")
    stingDropdown("Rotator_StingOutline", "Outline", "game", "outline", outlineOptions, "Outline on the duration bar text.")
  end
  local stingSizeSetting = Settings.RegisterProxySetting(
    cat, "Rotator_StingFontSize", varTypeNumber(), "Font size", 12,
    function() return getStingChrome("fontSize", 12) end,
    function(value) setStingChrome("fontSize", value) end
  )
  local stingSizeTip = "Duration bar text size in pixels."
  if not addFontSizeInput(layout, stingSizeSetting, stingSizeTip) and Settings.CreateSlider and Settings.CreateSliderOptions then
    Settings.CreateSlider(cat, stingSizeSetting, Settings.CreateSliderOptions(6, 32, 1), stingSizeTip)
  end
  local function addStingColor(variable, label, field, defaultHex, tooltip)
    if not Settings.CreateColorSwatch then return end
    local setting = Settings.RegisterProxySetting(
      cat, variable, varTypeString(), label, defaultHex,
      function() return colorToHex(getStingChrome(field, nil), defaultHex) end,
      function(hex)
        local r, g, b, a = hexToRgba(hex, defaultHex)
        setStingChrome(field, { r = r, g = g, b = b, a = a })
      end
    )
    Settings.CreateColorSwatch(cat, setting, tooltip)
  end
  addStingColor("Rotator_StingBarColor", "Bar color", "barColor", "f247b852", "Fill color while Serpent Sting is ticking.")
  addStingColor("Rotator_StingRefreshColor", "Refresh color", "refreshColor", "f2f2b326", "Fill color in the last ~2 seconds, when Sting should be refreshed.")
  addStingColor("Rotator_StingTextColor", "Text color", "textColor", "ffffffff", "Color of the name and remaining time.")
  addStingColor("Rotator_StingBgColor", "Background color", "bgColor", "bf0d0d0d", "Color behind the duration bar fill.")
  local stingNameSetting = Settings.RegisterProxySetting(
    cat, "Rotator_StingShowName", varTypeBool(), "Show name", defaultTrue(),
    function() return getStingChrome("showName", true) end,
    function(value) setStingChrome("showName", value and true or false) end
  )
  Settings.CreateCheckbox(cat, stingNameSetting, "Shows Serpent Sting on the left of the duration bar.")
  local stingTimeSetting = Settings.RegisterProxySetting(
    cat, "Rotator_StingShowTime", varTypeBool(), "Show remaining time", defaultTrue(),
    function() return getStingChrome("showTime", true) end,
    function(value) setStingChrome("showTime", value and true or false) end
  )
  Settings.CreateCheckbox(cat, stingTimeSetting, "Shows the remaining seconds on the right of the duration bar.")

  section("Serpent Sting list")
  addStingListOptions(cat, layout)

  section("Tracking helper")
  local showTrackSetting = Settings.RegisterProxySetting(
    cat, "Rotator_ShowTrack", varTypeBool(), "Show tracking helper", defaultTrue(),
    getShowTrack, setShowTrack
  )
  Settings.CreateCheckbox(
    cat, showTrackSetting,
    "Shows the Improved Tracking cue when your tracking does not match the target."
  )
  local trackLockSetting = Settings.RegisterProxySetting(
    cat, "Rotator_TrackLocked", varTypeBool(), "Lock tracking helper", defaultTrue(),
    getTrackLocked, setTrackLocked
  )
  Settings.CreateCheckbox(
    cat, trackLockSetting,
    "When unlocked, a dim Track Beasts ghost stays visible so you can drag the helper. "
      .. "Lock it again when you are done."
  )
  if Settings.CreateSlider and Settings.CreateSliderOptions then
    local trackScaleSetting = Settings.RegisterProxySetting(
      cat, "Rotator_TrackScale", varTypeNumber(), "Tracking helper scale", 1,
      getTrackScale, setTrackScale
    )
    local trackSliderOptions = Settings.CreateSliderOptions(0.5, 2.0, 0.05)
    if trackSliderOptions.SetLabelFormatter and MinimalSliderWithSteppersMixin and FormatPercentage then
      pcall(function()
        trackSliderOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, FormatPercentage)
      end)
    end
    Settings.CreateSlider(
      cat, trackScaleSetting, trackSliderOptions,
      "Size of the tracking helper. Independent of the plan HUD."
    )
  end
  if Settings.CreateDropdown and Settings.CreateControlTextContainer then
    local trackSkinSetting = Settings.RegisterProxySetting(
      cat, "Rotator_TrackSkin", varTypeString(), "Skin", "flat",
      function() return getChromeChoice("track", "skin", "flat") end,
      function(value) setChromeChoice("track", "skin", value) end
    )
    Settings.CreateDropdown(
      cat, trackSkinSetting, skinOptions,
      "Classic and Blizzard use the action-button frame. Flat is the plain icon. Dark adds a dark slot."
    )
  end

  section("Highlights")
  local function getShowHighlights()
    if ns.HUD and ns.HUD.HighlightsShown then return ns.HUD.HighlightsShown() end
    local hud = RotatorDB and RotatorDB.hud
    if hud and hud.showHighlights == false then return false end
    return true
  end
  local function setShowHighlights(value)
    if ns.HUD and ns.HUD.SetShowHighlights then
      ns.HUD.SetShowHighlights(value and true or false)
    else
      RotatorDB = RotatorDB or {}
      RotatorDB.hud = RotatorDB.hud or {}
      RotatorDB.hud.showHighlights = value and true or false
    end
  end
  local showHighlightsSetting = Settings.RegisterProxySetting(
    cat, "Rotator_ShowHighlights", varTypeBool(), "Show highlights", defaultTrue(),
    getShowHighlights, setShowHighlights
  )
  Settings.CreateCheckbox(
    cat, showHighlightsSetting,
    "Draws current (green) and next (amber) borders on your action bars. "
      .. "Turn off to leave the bars unmarked."
  )
  local function addBorderColor(which, variable, label, tooltip, defaultHex)
    local getValue = function()
      return getBorderHex(which)
    end
    local setValue = function(value)
      setBorderHex(which, value)
    end
    if Settings.CreateColorSwatch then
      local setting = Settings.RegisterProxySetting(
        cat, variable, varTypeString(), label, defaultHex,
        getValue, setValue
      )
      Settings.CreateColorSwatch(cat, setting, tooltip)
      return
    end
    if layout and layout.AddInitializer and CreateSettingsButtonInitializer then
      pcall(function()
        layout:AddInitializer(CreateSettingsButtonInitializer(
          label,
          "Color",
          function()
            openBorderColorPicker(which)
          end,
          tooltip,
          true
        ))
      end)
    end
  end
  addBorderColor(
    "press",
    "Rotator_PressBorderColor",
    "Current action border",
    "Color of the action-bar border on the spell to press now. Default green.",
    DEFAULT_PRESS_HEX
  )
  addBorderColor(
    "next",
    "Rotator_NextBorderColor",
    "Next action border",
    "Color of the action-bar border on the following spell. Default amber.",
    DEFAULT_NEXT_HEX
  )
  if layout and layout.AddInitializer and CreateSettingsButtonInitializer then
    pcall(function()
      layout:AddInitializer(CreateSettingsButtonInitializer(
        "Border colors",
        "Defaults",
        function()
          setBorderHex("press", DEFAULT_PRESS_HEX)
          setBorderHex("next", DEFAULT_NEXT_HEX)
          Options.Refresh()
          print("|cff00ff00Rotator:|r border colors reset")
        end,
        "Restore the default green current border and amber next border.",
        true
      ))
    end)
  end

  section("Setup")
  local testSetting = Settings.RegisterProxySetting(
    cat, "Rotator_TestMode", varTypeBool(), "Essential Cooldowns test bar", false,
    getTestMode, setTestMode
  )
  Settings.CreateCheckbox(
    cat, testSetting,
    "Shows the Essential Cooldowns Rotator can see. Same as /rotator test."
  )

  Settings.RegisterAddOnCategory(cat)
  registered = true
  return true
end
