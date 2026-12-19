local ADDON_NAME, ns = ...

ns.Options = ns.Options or {}
local Options = ns.Options

local category
local stingSetting
local registered = false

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

function Options.Refresh()
  if not registered then return end
  if Settings and Settings.NotifyUpdate then
    pcall(Settings.NotifyUpdate, "Rotator_TrackSting")
    pcall(Settings.NotifyUpdate, "Rotator_Mode")
    pcall(Settings.NotifyUpdate, "Rotator_HudLocked")
    pcall(Settings.NotifyUpdate, "Rotator_HudScale")
    pcall(Settings.NotifyUpdate, "Rotator_ShowNextIcon")
    pcall(Settings.NotifyUpdate, "Rotator_TestMode")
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
  local lockSetting = Settings.RegisterProxySetting(
    cat, "Rotator_HudLocked", varTypeBool(), "Lock HUD", defaultTrue(),
    getHudLocked, setHudLocked
  )
  Settings.CreateCheckbox(cat, lockSetting, "When unlocked, drag the HUD. Same as /rotator lock | unlock.")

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
      .. "The plan HUD stays as it is. Unlock the HUD to drag the icon."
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

  section("Highlights")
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
