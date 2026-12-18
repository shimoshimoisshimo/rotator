local ADDON_NAME, ns = ...

ns.Options = ns.Options or {}
local Options = ns.Options

local category
local stingSetting
local registered = false

--- Keep SavedVariables + live state in sync; HUD updates when State exists.
local function getTrackSting()
  if ns.State and ns.State.TrackSting then
    return ns.State.TrackSting()
  end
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
  if ns.HUD and ns.HUD.Refresh then
    pcall(ns.HUD.Refresh)
  end
end

function Options.Refresh()
  if not registered then return end
  if Settings and Settings.NotifyUpdate then
    pcall(Settings.NotifyUpdate, "Rotator_TrackSting")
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
    print("|cff00ff00Rotator:|r options not available. Use /rotator sting to toggle.")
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

--- Forever (Interface 16001) uses the modern Settings vertical layout.
-- Register on ADDON_LOADED once SavedVariables exist. Never throw into login.
function Options.Init()
  if registered then return true end
  if not (Settings and Settings.RegisterVerticalLayoutCategory
      and Settings.RegisterAddOnCategory and Settings.RegisterProxySetting
      and Settings.CreateCheckbox) then
    return false
  end

  RotatorDB = RotatorDB or {}

  local cat, layout = Settings.RegisterVerticalLayoutCategory("Rotator")
  category = cat

  if layout and layout.AddInitializer and CreateSettingsListSectionHeaderInitializer then
    pcall(function()
      layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Priority"))
    end)
  end

  local varType = (Settings.VarType and Settings.VarType.Boolean) or "boolean"
  local defaultOn = (Settings.Default and Settings.Default.True)
  if defaultOn == nil then defaultOn = true end

  stingSetting = Settings.RegisterProxySetting(
    cat,
    "Rotator_TrackSting",
    varType,
    "Track Serpent Sting",
    defaultOn,
    getTrackSting,
    setTrackSting
  )

  Settings.CreateCheckbox(
    cat,
    stingSetting,
    "When off, Serpent Sting leaves the priority plan (and melee Back out for Sting). "
      .. "Toggle in combat with /rotator sting, or Key Bindings → Rotator → Toggle Serpent Sting tracking."
  )

  Settings.RegisterAddOnCategory(cat)
  registered = true
  return true
end
