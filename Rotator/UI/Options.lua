local ADDON_NAME, ns = ...

ns.Options = ns.Options or {}
local Options = ns.Options

local panel
local stingCheck
local category -- modern Settings category, when available

local function syncStingCheck()
  if not stingCheck or not ns.State or not ns.State.TrackSting then return end
  stingCheck:SetChecked(ns.State.TrackSting())
end

function Options.Refresh()
  syncStingCheck()
end

local function setStingFromCheck(checked)
  if not ns.State or not ns.State.SetTrackSting then return end
  ns.State.SetTrackSting(checked and true or false)
  if ns.HUD and ns.HUD.Refresh then ns.HUD.Refresh() end
  if checked then
    print("|cff00ff00Rotator:|r Serpent Sting tracking on")
  else
    print("|cff00ff00Rotator:|r Serpent Sting tracking off")
  end
end

local function buildPanel()
  if panel then return panel end

  panel = CreateFrame("Frame", "RotatorOptionsPanel")
  panel.name = "Rotator"
  panel:Hide()

  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("Rotator")

  local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  sub:SetText("Hunter priority HUD — Forever")

  stingCheck = CreateFrame("CheckButton", "RotatorOptionsTrackSting", panel, "UICheckButtonTemplate")
  stingCheck:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", -2, -18)
  stingCheck:SetSize(26, 26)

  local stingLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  stingLabel:SetPoint("LEFT", stingCheck, "RIGHT", 4, 1)
  stingLabel:SetText("Track Serpent Sting")

  local stingHelp = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  stingHelp:SetPoint("TOPLEFT", stingCheck, "BOTTOMLEFT", 4, -4)
  stingHelp:SetWidth(420)
  stingHelp:SetJustifyH("LEFT")
  stingHelp:SetText(
    "When unchecked, Serpent Sting leaves the priority plan (and melee Back out for Sting). "
      .. "Toggle in combat with /rotator sting, or bind Key Bindings → Rotator → Toggle Serpent Sting tracking."
  )

  stingCheck:SetScript("OnClick", function(self)
    setStingFromCheck(self:GetChecked())
  end)

  panel:SetScript("OnShow", function()
    syncStingCheck()
  end)

  return panel
end

function Options.Open()
  buildPanel()
  if Settings and Settings.OpenToCategory and category then
    local id = category.GetID and category:GetID() or category
    Settings.OpenToCategory(id)
    return true
  end
  if InterfaceOptionsFrame_OpenToCategory then
    InterfaceOptionsFrame_OpenToCategory(panel)
    InterfaceOptionsFrame_OpenToCategory(panel)
    return true
  end
  print("|cff00ff00Rotator:|r open Esc → Options → AddOns → Rotator (or /rotator sting to toggle).")
  return false
end

function Options.Init()
  buildPanel()

  if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    category = Settings.RegisterCanvasLayoutCategory(panel, "Rotator")
    if category.ID then
      -- Some clients expose ID as a field instead of GetID().
    end
    Settings.RegisterAddOnCategory(category)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
  end
end
