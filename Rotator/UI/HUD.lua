local ADDON_NAME, ns = ...

ns.HUD = ns.HUD or {}
local HUD = ns.HUD
local Data = ns.Data
local State = ns.State
local Keybinds = ns.Keybinds

local root, mainBtn, queueBtns, cdBtns, rangeText, prepullText, stingOffText
-- One table: Lua 5.1 caps a chunk at 200 locals, and this file is already close.
local stingUI = {}
local trackBox, trackRuler, trackCells
local nextFrame, nextBtn, nextLabel
local unlocked = false
local trackUnlocked = false
local cdShown = -1
local CD_SIZE = 32
local CD_GAP = 8
local NEXT_SIZE = 88
local NEXT_DEFAULT_X = 0
local NEXT_DEFAULT_Y = 80
local TRACK_DEFAULT_X = -120
local TRACK_DEFAULT_Y = -180

local RANGE_LABEL = {
  dead = "DEADZONE",
  far = "TOO FAR",
  melee = "MELEE",
}

local DEFAULT_PRESS_COLOR = { r = 0.25, g = 1, b = 0.4, a = 1 }
local DEFAULT_NEXT_COLOR = { r = 0.95, g = 0.7, b = 0.15, a = 1 }
local DEFAULT_ICON_BORDER = { r = 1, g = 1, b = 1, a = 1 }
local DEFAULT_CD_COLOR = { r = 1, g = 0.95, b = 0.75, a = 1 }
local chromeButtons = {}
local migrateFontSize

local function copyColor(c, default)
  default = default or DEFAULT_PRESS_COLOR
  if type(c) ~= "table" then
    return { r = default.r, g = default.g, b = default.b, a = default.a }
  end
  return {
    r = type(c.r) == "number" and c.r or default.r,
    g = type(c.g) == "number" and c.g or default.g,
    b = type(c.b) == "number" and c.b or default.b,
    a = type(c.a) == "number" and c.a or default.a,
  }
end

local function db()
  RotatorDB = RotatorDB or {}
  RotatorDB.hud = RotatorDB.hud or {
    point = "CENTER",
    relativePoint = "CENTER",
    x = 0,
    y = -180,
    scale = 1,
    locked = true,
  }
  local hud = RotatorDB.hud
  if type(hud.pressColor) ~= "table" then
    hud.pressColor = copyColor(nil, DEFAULT_PRESS_COLOR)
  end
  if type(hud.nextColor) ~= "table" then
    hud.nextColor = copyColor(nil, DEFAULT_NEXT_COLOR)
  end
  if hud.showNextIcon == nil then
    hud.showNextIcon = false
  end
  if hud.nextCdNumber == nil then
    hud.nextCdNumber = true
  end
  if hud.hudCdNumber == nil then
    hud.hudCdNumber = true
  end
  if type(hud.nextCdFont) ~= "string" then hud.nextCdFont = "game" end
  if type(hud.nextCdOutline) ~= "string" then hud.nextCdOutline = "thick" end
  if type(hud.nextCdColor) ~= "table" then
    hud.nextCdColor = copyColor(nil, DEFAULT_CD_COLOR)
  end
  if hud.showHud == nil then
    hud.showHud = true
  end
  if hud.showStingBar == nil then
    hud.showStingBar = true
  end
  if hud.stingLocked == nil then hud.stingLocked = true end
  if type(hud.stingPoint) ~= "string" then hud.stingPoint = "CENTER" end
  if type(hud.stingRelativePoint) ~= "string" then hud.stingRelativePoint = "CENTER" end
  if type(hud.stingX) ~= "number" then hud.stingX = 0 end
  if type(hud.stingY) ~= "number" then hud.stingY = -250 end
  if type(hud.stingScale) ~= "number" then hud.stingScale = 1 end
  if type(hud.stingSkin) ~= "string" then hud.stingSkin = "flat" end
  if type(hud.stingBarBorder) ~= "string" then hud.stingBarBorder = "none" end
  if type(hud.stingFont) ~= "string" then hud.stingFont = "game" end
  if type(hud.stingOutline) ~= "string" then hud.stingOutline = "game" end
  do
    local n = tonumber(hud.stingFontSize) or 12
    n = math.floor(n + 0.5)
    if n < 6 then n = 6 end
    if n > 32 then n = 32 end
    hud.stingFontSize = n
  end
  if type(hud.stingBarColor) ~= "table" then
    hud.stingBarColor = { r = 0.28, g = 0.72, b = 0.32, a = 0.95 }
  end
  if type(hud.stingRefreshColor) ~= "table" then
    hud.stingRefreshColor = { r = 0.95, g = 0.7, b = 0.15, a = 0.95 }
  end
  if type(hud.stingTextColor) ~= "table" then
    hud.stingTextColor = { r = 1, g = 1, b = 1, a = 1 }
  end
  if type(hud.stingBgColor) ~= "table" then
    hud.stingBgColor = { r = 0.05, g = 0.05, b = 0.05, a = 0.75 }
  end
  if hud.stingShowName == nil then hud.stingShowName = true end
  if hud.stingShowTime == nil then hud.stingShowTime = true end
  if hud.showHighlights == nil then
    hud.showHighlights = true
  end
  if type(hud.nextPoint) ~= "string" then hud.nextPoint = "CENTER" end
  if type(hud.nextRelativePoint) ~= "string" then hud.nextRelativePoint = "CENTER" end
  if type(hud.nextX) ~= "number" then hud.nextX = NEXT_DEFAULT_X end
  if type(hud.nextY) ~= "number" then hud.nextY = NEXT_DEFAULT_Y end
  if type(hud.nextScale) ~= "number" then
    -- Keep the size people already have until they pick a next-icon scale.
    hud.nextScale = type(hud.scale) == "number" and hud.scale or 1
  end
  if type(hud.trackPoint) ~= "string" then hud.trackPoint = "CENTER" end
  if type(hud.trackRelativePoint) ~= "string" then hud.trackRelativePoint = "CENTER" end
  if type(hud.trackX) ~= "number" then hud.trackX = TRACK_DEFAULT_X end
  if type(hud.trackY) ~= "number" then hud.trackY = TRACK_DEFAULT_Y end
  if type(hud.trackScale) ~= "number" then
    -- Was a child of the plan HUD; inherit that scale until they set one.
    hud.trackScale = type(hud.scale) == "number" and hud.scale or 1
  end
  if hud.showTrack == nil then hud.showTrack = true end
  if hud.trackLocked == nil then hud.trackLocked = true end
  if type(hud.trackSkin) ~= "string" then
    hud.trackSkin = type(hud.hudSkin) == "string" and hud.hudSkin or "flat"
  end
  if type(hud.trackBarBorder) ~= "string" then hud.trackBarBorder = "none" end
  if hud.hudBorder == nil then hud.hudBorder = false end
  if type(hud.hudBorderStyle) ~= "string" then
    hud.hudBorderStyle = hud.hudBorder and "pixel" or "none"
  end
  if type(hud.hudBorderSize) ~= "number" then hud.hudBorderSize = 2 end
  if type(hud.hudBorderColor) ~= "table" then
    hud.hudBorderColor = copyColor(nil, DEFAULT_ICON_BORDER)
  end
  if hud.nextBorder == nil then hud.nextBorder = false end
  if type(hud.nextBorderStyle) ~= "string" then
    hud.nextBorderStyle = hud.nextBorder and "pixel" or "none"
  end
  if type(hud.nextBorderSize) ~= "number" then hud.nextBorderSize = 2 end
  if type(hud.nextBorderColor) ~= "table" then
    hud.nextBorderColor = copyColor(nil, DEFAULT_ICON_BORDER)
  end
  if type(hud.hudSkin) ~= "string" then hud.hudSkin = "flat" end
  if type(hud.hudBarBorder) ~= "string" then hud.hudBarBorder = "none" end
  if type(hud.hudFont) ~= "string" then hud.hudFont = "game" end
  if type(hud.hudOutline) ~= "string" then hud.hudOutline = "game" end
  if hud.hudHotkey == nil then hud.hudHotkey = true end
  if type(hud.hudHotkeyPos) ~= "string" then hud.hudHotkeyPos = "topright" end
  -- Old names had swipe=clock and sweep=vertical; flip saved picks once.
  if hud.cdAnimNamesFixed == nil then
    if hud.hudCdAnim == "swipe" then
      hud.hudCdAnim = "sweep"
    elseif hud.hudCdAnim == "sweep" then
      hud.hudCdAnim = "swipe"
    end
    if hud.nextCdAnim == "swipe" then
      hud.nextCdAnim = "sweep"
    elseif hud.nextCdAnim == "sweep" then
      hud.nextCdAnim = "swipe"
    end
    hud.cdAnimNamesFixed = true
  end
  if hud.hudCdAnim ~= "sweep" and hud.hudCdAnim ~= "swipe" then hud.hudCdAnim = "sweep" end
  if type(hud.nextSkin) ~= "string" then hud.nextSkin = "flat" end
  if type(hud.nextBarBorder) ~= "string" then hud.nextBarBorder = "none" end
  if type(hud.nextFont) ~= "string" then hud.nextFont = "game" end
  if type(hud.nextOutline) ~= "string" then hud.nextOutline = "game" end
  if hud.nextHotkey == nil then hud.nextHotkey = true end
  if type(hud.nextHotkeyPos) ~= "string" then hud.nextHotkeyPos = "topright" end
  if hud.nextCdAnim ~= "sweep" and hud.nextCdAnim ~= "swipe" then hud.nextCdAnim = "sweep" end
  -- Size used to be a percent. Values above the pixel max are that old scale.
  hud.hudFontSize = migrateFontSize(hud.hudFontSize, "hud")
  hud.nextFontSize = migrateFontSize(hud.nextFontSize, "next")
  if type(hud.nextCdFontSize) ~= "number" then hud.nextCdFontSize = 36 end
  if type(hud.nextOutline) ~= "string" then hud.nextOutline = "game" end
  if hud.preview == nil then hud.preview = false end
  return hud
end

local function previewEnabled()
  return db().preview == true
end

local function hudEnabled()
  return db().showHud ~= false
end

local function clampScale(scale)
  scale = tonumber(scale) or 1
  if scale < 0.5 then return 0.5 end
  if scale > 2.0 then return 2.0 end
  return scale
end

local function nextIconEnabled()
  return db().showNextIcon == true or previewEnabled()
end

local MOVE_LABEL = {
  walk_in = "WALK IN",
  back_out = "BACK OUT FOR STING",
}

local function iconTexture(key)
  if Data.MOVE_ICONS and Data.MOVE_ICONS[key] then
    return Data.MOVE_ICONS[key]
  end
  local id = Data.SPELL_IDS[key]
  if id and C_Spell and C_Spell.GetSpellTexture then
    local ok, tex = pcall(C_Spell.GetSpellTexture, id)
    if ok and tex then return tex end
  end
  return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function clampBorderSize(n)
  n = math.floor((tonumber(n) or 2) + 0.5)
  if n < 1 then return 1 end
  if n > 8 then return 8 end
  return n
end

local BORDER_STYLES = {
  none = true,
  pixel = true,
  quickslot = true,
  tooltip = true,
  dialog = true,
  dialoggold = true,
}

local BACKDROP_BORDERS = {
  tooltip = { edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 },
  dialog = { edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 16 },
  dialoggold = { edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 },
}

local function normalizeBorderStyle(style)
  if type(style) == "string" and BORDER_STYLES[style] then return style end
  return "none"
end

local SKINS = { classic = true, flat = true, dark = true, blizzard = true }
local BAR_BORDERS = { normal = true, thin = true, none = true }
local FONTS = { game = true, friz = true, skurri = true, morpheus = true }
local OUTLINES = { game = true, none = true, thin = true, thick = true }
local HOTKEY_POS = {
  topright = { "TOPRIGHT", -2, -2, "RIGHT" },
  topleft = { "TOPLEFT", 2, -2, "LEFT" },
  top = { "TOP", 0, -2, "CENTER" },
  bottomright = { "BOTTOMRIGHT", -2, 2, "RIGHT" },
  bottomleft = { "BOTTOMLEFT", 2, 2, "LEFT" },
  bottom = { "BOTTOM", 0, 2, "CENTER" },
  center = { "CENTER", 0, 0, "CENTER" },
}
local FONT_FILES = {
  friz = "Fonts\\FRIZQT__.TTF",
  skurri = "Fonts\\SKURRI.TTF",
  morpheus = "Fonts\\MORPHEUS.TTF",
}

local function pick(value, allowed, fallback)
  if type(value) == "string" and allowed[value] then return value end
  return fallback
end

local FONT_SIZE_MIN = 6
local FONT_SIZE_MAX = 32
local CD_FONT_SIZE_MIN = 12
local CD_FONT_SIZE_MAX = 64
local CD_FONT_SIZE_DEFAULT = 36

local function defaultFontSize(kind)
  return kind == "next" and 14 or 12
end

local function clampFontSize(n, fallback)
  n = tonumber(n) or fallback or 12
  n = math.floor(n + 0.5)
  if n < FONT_SIZE_MIN then return FONT_SIZE_MIN end
  if n > FONT_SIZE_MAX then return FONT_SIZE_MAX end
  return n
end

local function clampCdFontSize(n, fallback)
  n = tonumber(n) or fallback or CD_FONT_SIZE_DEFAULT
  n = math.floor(n + 0.5)
  if n < CD_FONT_SIZE_MIN then return CD_FONT_SIZE_MIN end
  if n > CD_FONT_SIZE_MAX then return CD_FONT_SIZE_MAX end
  return n
end

-- Saved sizes were a percent of the normal font (50-200). Convert those once.
migrateFontSize = function(n, kind)
  local base = defaultFontSize(kind)
  n = tonumber(n)
  if not n then return base end
  if n > FONT_SIZE_MAX then
    n = base * (n / 100)
  end
  return clampFontSize(n, base)
end

local function chromePrefix(kind)
  if kind == "next" then return "next" end
  if kind == "track" then return "track" end
  return "hud"
end

local function chromeStyle(kind)
  local hud = db()
  local prefix = chromePrefix(kind)
  local border = pick(hud[prefix .. "BarBorder"], BAR_BORDERS, "none")
  local size = 0
  if border == "thin" then size = 1 end
  if border == "normal" then size = 3 end
  local style = {
    skin = pick(hud[prefix .. "Skin"], SKINS, "flat"),
    barBorder = border,
    border = border ~= "none",
    size = size,
    color = copyColor(hud[prefix .. "BorderColor"], DEFAULT_ICON_BORDER),
    font = pick(hud[prefix .. "Font"], FONTS, "game"),
    fontSize = clampFontSize(hud[prefix .. "FontSize"], defaultFontSize(kind == "next" and "next" or "hud")),
    outline = pick(hud[prefix .. "Outline"], OUTLINES, "game"),
    showHotkey = hud[prefix .. "Hotkey"] ~= false,
    hotkeyPos = HOTKEY_POS[hud[prefix .. "HotkeyPos"]] and hud[prefix .. "HotkeyPos"] or "topright",
  }
  if kind == "next" then
    style.showCdNumber = hud.nextCdNumber ~= false
    style.cdFont = pick(hud.nextCdFont, FONTS, "game")
    style.cdFontSize = clampCdFontSize(hud.nextCdFontSize, CD_FONT_SIZE_DEFAULT)
    style.cdOutline = pick(hud.nextCdOutline, OUTLINES, "thick")
    style.cdColor = copyColor(hud.nextCdColor, DEFAULT_CD_COLOR)
  elseif kind == "hud" then
    style.showCdNumber = hud.hudCdNumber ~= false
    style.cdFont = "game"
    style.cdFontSize = 24
    style.cdOutline = "thick"
    style.cdColor = copyColor(nil, DEFAULT_CD_COLOR)
  end
  return style
end

local function ensureMask(btn, tex)
  if not tex or not tex.AddMaskTexture or not btn.CreateMaskTexture then return nil end
  btn._masks = btn._masks or {}
  btn._maskAttached = btn._maskAttached or {}
  local mask = btn._masks[tex]
  if not mask then
    local ok, created = pcall(btn.CreateMaskTexture, btn)
    if not ok or not created then return nil end
    mask = created
    btn._masks[tex] = mask
  end
  -- Flat and Dark remove the mask. Reuse has to attach it again.
  if not btn._maskAttached[tex] then
    if tex.RemoveMaskTexture then
      pcall(tex.RemoveMaskTexture, tex, mask)
    end
    local ok = pcall(tex.AddMaskTexture, tex, mask)
    if ok then btn._maskAttached[tex] = true end
  end
  return mask
end

local function clearTextureMask(btn, tex)
  if not tex or not btn._masks then return end
  local mask = btn._masks[tex]
  if mask and tex.RemoveMaskTexture then
    pcall(tex.RemoveMaskTexture, tex, mask)
  end
  if btn._maskAttached then btn._maskAttached[tex] = nil end
  if mask then
    mask:Hide()
    mask:ClearAllPoints()
  end
end

-- The action-button mask is larger than the icon. Stretching it onto the icon
-- shrinks the art, so keep the atlas size and scale it with the button.
local function setBlizzardMask(btn, tex)
  local mask = ensureMask(btn, tex)
  if not mask or not mask.SetAtlas then
    clearTextureMask(btn, tex)
    return
  end
  -- Measure the atlas once. Later passes reuse that size: SetAtlas does not
  -- always undo the previous SetSize, and scaling again crops the icon.
  mask:ClearAllPoints()
  local ok = pcall(mask.SetAtlas, mask, "UI-HUD-ActionBar-IconFrame-Mask", true)
  if not ok then
    clearTextureMask(btn, tex)
    return
  end
  local mw, mh = btn._blizzardMaskW, btn._blizzardMaskH
  if type(mw) ~= "number" or type(mh) ~= "number" then
    mw, mh = mask:GetSize()
    if type(mw) == "number" and type(mh) == "number" and mw >= 40 and mh >= 40 then
      btn._blizzardMaskW, btn._blizzardMaskH = mw, mh
    end
  end
  local icon = btn._iconSize or 36
  if type(mw) ~= "number" or type(mh) ~= "number" or mw < 40 or mh < 40 then
    clearTextureMask(btn, tex)
    return
  end
  local scale = icon / 45
  mask:ClearAllPoints()
  mask:SetPoint("CENTER", tex, "CENTER", 0, 0)
  mask:SetSize(mw * scale, mh * scale)
  mask:Show()
end

local function placeInset(btn, region, inset)
  if not region or not region.ClearAllPoints then return end
  region:ClearAllPoints()
  region:SetPoint("TOPLEFT", btn, "TOPLEFT", inset, -inset)
  region:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -inset, inset)
end

local function layoutEdges(btn, thickness, color)
  if not btn.edges then return end
  local top, bottom, left, right = btn.edges[1], btn.edges[2], btn.edges[3], btn.edges[4]
  for i = 1, 4 do
    btn.edges[i]:SetColorTexture(color.r, color.g, color.b, color.a)
    btn.edges[i]:ClearAllPoints()
  end
  top:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
  top:SetHeight(thickness)
  bottom:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
  bottom:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
  bottom:SetHeight(thickness)
  left:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
  left:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
  left:SetWidth(thickness)
  right:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
  right:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
  right:SetWidth(thickness)
end

local function hideBorderChrome(btn)
  if btn.plate then btn.plate:Hide() end
  if btn.edges then
    for i = 1, #btn.edges do btn.edges[i]:Hide() end
  end
  if btn.slotBorder then btn.slotBorder:Hide() end
  if btn.borderFrame then
    if btn.borderFrame.SetBackdrop then
      pcall(btn.borderFrame.SetBackdrop, btn.borderFrame, nil)
    end
    btn.borderFrame:Hide()
  end
end

local function applyBackdropBorder(btn, style)
  local spec = BACKDROP_BORDERS[style.style]
  local frame = btn.borderFrame
  if not spec or not frame or not frame.SetBackdrop then return false end
  local edgeSize = math.max(8, math.min(24, spec.edgeSize + (style.size - 2) * 2))
  local ok = pcall(frame.SetBackdrop, frame, {
    edgeFile = spec.edgeFile,
    edgeSize = edgeSize,
  })
  if not ok then return false end
  if frame.SetBackdropBorderColor then
    pcall(frame.SetBackdropBorderColor, frame, style.color.r, style.color.g, style.color.b, style.color.a)
  end
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", btn, "TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 4, -4)
  frame:Show()
  return true
end

local function showSlotSkin(btn, skin)
  if not btn.slotBorder then return end
  local w = btn._iconSize or 36
  local h = w
  btn.slotBorder:ClearAllPoints()
  btn.slotBorder:SetPoint("CENTER", btn, "CENTER", 0, 0)
  btn.slotBorder:SetVertexColor(1, 1, 1, 1)
  if skin == "blizzard" and btn.slotBorder.SetAtlas then
    -- Flat and Dark hide this texture with no file. Show it and clear the old
    -- art before SetAtlas, or the frame can stay blank after those skins.
    btn.slotBorder:Show()
    if btn.slotBorder.SetTexture then btn.slotBorder:SetTexture(nil) end
    local atlasOk = true
    if C_Texture and C_Texture.GetAtlasInfo then
      atlasOk = C_Texture.GetAtlasInfo("UI-HUD-ActionBar-IconFrame") ~= nil
    end
    local ok, applied = pcall(btn.slotBorder.SetAtlas, btn.slotBorder, "UI-HUD-ActionBar-IconFrame", false)
    if atlasOk and ok and applied ~= false then
      -- Game art is 46x45 on a 45x45 button. The icon fills that button.
      btn.slotBorder:SetSize(w * (46 / 45), h)
      btn.slotBorder:Show()
      return
    end
  end
  if skin == "classic" or skin == "blizzard" then
    btn.slotBorder:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    btn.slotBorder:SetSize(w * 1.7, h * 1.7)
    btn.slotBorder:Show()
  end
end

local function placeHotkey(btn)
  local fs = btn and btn.hotkey
  if not fs then return end
  local style = chromeStyle(btn._chromeKind)
  local pos = HOTKEY_POS[style.hotkeyPos] or HOTKEY_POS.topright
  fs:ClearAllPoints()
  fs:SetPoint(pos[1], btn, pos[1], pos[2], pos[3])
  if fs.SetJustifyH then fs:SetJustifyH(pos[4]) end
  if not style.showHotkey then
    fs:Hide()
  elseif fs:GetText() and fs:GetText() ~= "" then
    fs:Show()
  end
end

-- Next-action and the plan HUD icons (main + queue) use a large centered countdown.
-- Other HUD labels (Sting expiry, cooldown-row tenths) stay small at the bottom.
local function placeRem(btn)
  local fs = btn and btn.rem
  if not fs then return end
  fs:ClearAllPoints()
  local onQueue = queueBtns and (btn == queueBtns[1] or btn == queueBtns[2])
  local centered = btn._chromeKind == "next"
    or (db().hudCdNumber ~= false and (btn == mainBtn or onQueue))
  if centered then
    local kind = btn._chromeKind == "next" and "next" or "hud"
    local style = chromeStyle(kind)
    local color = style.cdColor or DEFAULT_CD_COLOR
    fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
    fs:SetTextColor(color.r, color.g, color.b, color.a)
    local path
    if NumberFontNormal and NumberFontNormal.GetFont then
      local ok, p = pcall(NumberFontNormal.GetFont, NumberFontNormal)
      if ok then path = p end
    end
    if style.cdFont ~= "game" and FONT_FILES[style.cdFont] then
      path = FONT_FILES[style.cdFont]
    end
    local fallback = kind == "next" and CD_FONT_SIZE_DEFAULT or 24
    local size = clampCdFontSize(style.cdFontSize, fallback)
    if kind == "hud" then
      local icon = btn._iconSize or 64
      size = math.max(16, math.floor(icon * 0.38 + 0.5))
    end
    local outline = ""
    if style.cdOutline == "none" then
      outline = ""
    elseif style.cdOutline == "thin" then
      outline = "OUTLINE"
    elseif style.cdOutline == "thick" then
      outline = "THICKOUTLINE"
    else
      outline = "OUTLINE"
    end
    if path and fs.SetFont then
      pcall(fs.SetFont, fs, path, size, outline)
    elseif fs.SetFontObject then
      pcall(fs.SetFontObject, fs, "NumberFontNormal")
    end
    if fs.SetShadowOffset then
      if outline == "" then
        fs:SetShadowOffset(1, -1)
      else
        fs:SetShadowOffset(0, 0)
      end
    end
  else
    fs:SetPoint("BOTTOM", btn, "BOTTOM", 0, 2)
    fs:SetTextColor(1, 0.85, 0.3)
    if fs.SetFontObject then
      pcall(fs.SetFontObject, fs, "NumberFontNormal")
    end
  end
end

local function applyHotkeyFont(btn)
  local fs = btn and btn.hotkey
  if not fs then return end
  local style = chromeStyle(btn._chromeKind)
  local object = btn._chromeKind == "next" and "NumberFontNormal" or "NumberFontNormalSmall"
  -- Reset to the font object first. Refresh reapplies chrome, so the size must
  -- come from this base and not from the already-scaled font.
  local reset = fs.SetFontObject and pcall(fs.SetFontObject, fs, object)
  if reset or not btn._hotkeyBaseSize then
    local ok, path, size, flags = pcall(fs.GetFont, fs)
    if ok and tonumber(size) and tonumber(size) > 0 and tonumber(size) <= 32 then
      btn._hotkeyBasePath = path
      btn._hotkeyBaseSize = tonumber(size)
      btn._hotkeyBaseFlags = flags
    end
  end
  local base = btn._hotkeyBaseSize or (btn._chromeKind == "next" and 14 or 12)
  local path = btn._hotkeyBasePath
  if style.font ~= "game" and FONT_FILES[style.font] then
    path = FONT_FILES[style.font]
  end
  local size = clampFontSize(style.fontSize, base)
  local outline = btn._hotkeyBaseFlags or ""
  if style.outline == "none" then
    outline = ""
  elseif style.outline == "thin" then
    outline = "OUTLINE"
  elseif style.outline == "thick" then
    outline = "THICKOUTLINE"
  end
  if path and fs.SetFont then
    pcall(fs.SetFont, fs, path, size, outline)
  end
  if fs.SetShadowOffset then
    if style.outline == "none" or style.outline == "thin" or style.outline == "thick" then
      fs:SetShadowOffset(0, 0)
    else
      fs:SetShadowOffset(1, -1)
    end
  end
end

local applyCdAnim

-- The clock swipe lives on a child Cooldown frame, which draws after the icon's
-- own regions. Keep the remaining-time label on a still higher child frame.
local function raiseCdNumber(btn)
  if not btn or not btn.cdText or not btn.cdText.SetFrameLevel then return end
  local base = 0
  if btn.GetFrameLevel then
    base = btn:GetFrameLevel() or 0
  end
  if btn.cd and btn.cd.GetFrameLevel then
    local level = btn.cd:GetFrameLevel()
    if type(level) == "number" and level > base then base = level end
  end
  if btn.borderFrame and btn.borderFrame.GetFrameLevel then
    local level = btn.borderFrame:GetFrameLevel()
    if type(level) == "number" and level > base then base = level end
  end
  pcall(btn.cdText.SetFrameLevel, btn.cdText, base + 2)
end

local function applyIconChrome(btn)
  if not btn then return end
  local style = chromeStyle(btn._chromeKind)
  -- Icon art fills the button. Slot frames sit on the edge; shrinking the
  -- art left a see-through gap between the icon and the frame.
  local inset = 0
  local borderColor = style.skin == "dark" and { r = 0.05, g = 0.05, b = 0.05, a = 1 } or style.color

  if btn.tex and btn.tex.SetTexCoord then
    btn.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  end
  placeInset(btn, btn.tex, inset)
  placeInset(btn, btn.dim, inset)
  placeInset(btn, btn.oor, inset)
  placeInset(btn, btn.oom, inset)
  placeInset(btn, btn.expiring, inset)
  placeInset(btn, btn.queuedWash, inset)
  placeInset(btn, btn.cd, inset)

  hideBorderChrome(btn)

  if style.skin == "dark" and btn.plate then
    btn.plate:SetColorTexture(0.02, 0.02, 0.02, 0.95)
    btn.plate:ClearAllPoints()
    btn.plate:SetAllPoints(btn)
    btn.plate:Show()
  end

  showSlotSkin(btn, style.skin)

  if btn.edges then
    local showEdges = style.border
    if showEdges then layoutEdges(btn, style.size, borderColor) end
    for i = 1, #btn.edges do
      if showEdges then btn.edges[i]:Show() else btn.edges[i]:Hide() end
    end
  end

  applyCdAnim(btn)
  applyHotkeyFont(btn)
  placeHotkey(btn)
  if btn.hotkey and btn.hotkey.SetDrawLayer then
    pcall(btn.hotkey.SetDrawLayer, btn.hotkey, "OVERLAY", 7)
  end
  if btn.rem and btn.rem.SetDrawLayer then
    pcall(btn.rem.SetDrawLayer, btn.rem, "OVERLAY", 7)
  end
  raiseCdNumber(btn)
  placeRem(btn)
  if btn.slotBorder and btn.slotBorder.SetDrawLayer then
    pcall(btn.slotBorder.SetDrawLayer, btn.slotBorder, "OVERLAY", 3)
  end

  local function maskRegion(region)
    if style.skin == "blizzard" then
      setBlizzardMask(btn, region)
    else
      clearTextureMask(btn, region)
    end
  end

  clearTextureMask(btn, btn.plate)
  maskRegion(btn.tex)
  maskRegion(btn.dim)
  maskRegion(btn.oor)
  maskRegion(btn.oom)
  maskRegion(btn.expiring)
  maskRegion(btn.queuedWash)
  maskRegion(btn.sweep)
  if btn.cd and btn.cd.GetRegions then
    local regions = { btn.cd:GetRegions() }
    for i = 1, #regions do
      local region = regions[i]
      if region and region.AddMaskTexture then
        maskRegion(region)
      end
    end
  end
end

local function prepareChrome(btn, kind)
  btn._chromeKind = kind or "hud"
  btn.plate = btn:CreateTexture(nil, "BACKGROUND")
  btn.plate:SetAllPoints()
  btn.plate:Hide()
  btn.edges = {}
  for i = 1, 4 do
    local edge = btn:CreateTexture(nil, "OVERLAY")
    edge:Hide()
    btn.edges[i] = edge
  end
  btn.slotBorder = btn:CreateTexture(nil, "OVERLAY")
  btn.slotBorder:Hide()
  local template = BackdropTemplateMixin and "BackdropTemplate" or nil
  local ok, borderFrame = pcall(CreateFrame, "Frame", nil, btn, template)
  if ok and borderFrame then
    btn.borderFrame = borderFrame
    borderFrame:SetAllPoints()
    borderFrame:EnableMouse(false)
    borderFrame:Hide()
  end
  chromeButtons[#chromeButtons + 1] = btn
  applyIconChrome(btn)
end

function HUD.ApplyChrome()
  for i = 1, #chromeButtons do
    pcall(applyIconChrome, chromeButtons[i])
  end
  if nextBtn then pcall(applyIconChrome, nextBtn) end
  if stingUI.apply then stingUI.apply() end
end

local function makeIcon(parent, size, chromeKind)
  local btn = CreateFrame("Frame", nil, parent)
  btn:SetSize(size, size)
  btn._iconSize = size

  btn.tex = btn:CreateTexture(nil, "ARTWORK")
  btn.tex:SetAllPoints()
  btn.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)

  btn.cd = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
  btn.cd:SetAllPoints()
  btn.cd:SetDrawEdge(false)
  if btn.cd.SetHideCountdownNumbers then
    btn.cd:SetHideCountdownNumbers(true)
  end

  btn.border = btn:CreateTexture(nil, "OVERLAY")
  btn.border:SetAllPoints()
  btn.border:SetColorTexture(0, 0, 0, 0.6)
  btn.border:SetDrawLayer("OVERLAY", 1)
  -- Use a thinner overlay via vertex alpha on a border frame instead:
  btn.border:Hide()

  btn.dim = btn:CreateTexture(nil, "OVERLAY")
  btn.dim:SetAllPoints()
  btn.dim:SetColorTexture(0, 0, 0, 0.55)
  btn.dim:Hide()

  -- Soft red wash when the suggested spell is out of range / in the dead zone.
  btn.oor = btn:CreateTexture(nil, "OVERLAY")
  btn.oor:SetAllPoints()
  btn.oor:SetColorTexture(0.85, 0.12, 0.12, 0.35)
  btn.oor:Hide()

  -- Soft blue wash when the spell is usable except for mana (Forever OOM flag).
  btn.oom = btn:CreateTexture(nil, "OVERLAY")
  btn.oom:SetAllPoints()
  btn.oom:SetColorTexture(0.2, 0.45, 0.95, 0.4)
  btn.oom:Hide()

  -- Amber wash: Sting still ticking but inside the early-show window — wait for last tick(s).
  btn.expiring = btn:CreateTexture(nil, "OVERLAY")
  btn.expiring:SetAllPoints()
  btn.expiring:SetColorTexture(0.95, 0.7, 0.15, 0.4)
  btn.expiring:Hide()

  btn.hotkey = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  btn.hotkey:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -2, -2)
  btn.hotkey:SetJustifyH("RIGHT")
  btn.hotkey:SetTextColor(1, 0.92, 0.7)
  if btn.hotkey.SetShadowOffset then
    btn.hotkey:SetShadowOffset(1, -1)
  end
  btn.hotkey:Hide()

  btn.cdText = CreateFrame("Frame", nil, btn)
  btn.cdText:SetAllPoints()
  btn.cdText:EnableMouse(false)

  btn.rem = btn.cdText:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  btn.rem:SetPoint("BOTTOM", btn, "BOTTOM", 0, 2)
  btn.rem:SetJustifyH("CENTER")
  btn.rem:SetTextColor(1, 0.85, 0.3)
  if btn.rem.SetShadowOffset then
    btn.rem:SetShadowOffset(1, -1)
  end
  btn.rem:Hide()

  prepareChrome(btn, chromeKind or "hud")
  btn:Hide()
  return btn
end

local function setHotkey(btn, key)
  if not btn.hotkey then return end
  local style = chromeStyle(btn._chromeKind)
  local text = key and Keybinds and Keybinds.Get and Keybinds.Get(key)
  if style.showHotkey and text and text ~= "" then
    btn.hotkey:SetText(text)
    btn.hotkey:Show()
  else
    btn.hotkey:SetText("")
    btn.hotkey:Hide()
  end
  placeHotkey(btn)
end

local function cdAnim(btn)
  local hud = db()
  local key = (btn and btn._chromeKind == "next") and "nextCdAnim" or "hudCdAnim"
  if hud[key] == "sweep" then return "sweep" end
  return "swipe"
end

local function hideSweep(btn)
  if btn and btn.sweep then btn.sweep:Hide() end
end

-- Vertical shade (swipe mode): remaining CD covers from the top; reveal is bottom-up.
local function updateSweep(btn, now)
  if not btn or cdAnim(btn) ~= "swipe" then
    hideSweep(btn)
    return
  end
  local readyAt = btn._cdReadyAt
  local duration = btn._cdDuration
  if not readyAt or not duration or duration <= 0 then
    hideSweep(btn)
    return
  end
  local left = readyAt - (now or GetTime())
  if left <= 0.05 then
    hideSweep(btn)
    return
  end
  if not btn.sweep then
    local shade = btn:CreateTexture(nil, "OVERLAY")
    shade:SetColorTexture(0, 0, 0, 0.62)
    shade:SetDrawLayer("OVERLAY", 2)
    btn.sweep = shade
    if chromeStyle(btn._chromeKind).skin == "blizzard" then
      setBlizzardMask(btn, shade)
    end
  end
  local anchor = btn.tex or btn
  local height = anchor.GetHeight and anchor:GetHeight() or 0
  if not height or height < 1 then height = btn._iconSize or 36 end
  local frac = left / duration
  if frac > 1 then frac = 1 end
  btn.sweep:ClearAllPoints()
  btn.sweep:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
  btn.sweep:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", 0, 0)
  btn.sweep:SetHeight(math.max(1, height * frac))
  btn.sweep:Show()
end

applyCdAnim = function(btn)
  if not btn or not btn.cd then return end
  -- Sweep = clockwise clock reveal. Swipe = vertical bottom-up shade.
  local clock = cdAnim(btn) == "sweep"
  if btn.cd.SetDrawSwipe then
    pcall(btn.cd.SetDrawSwipe, btn.cd, clock)
  end
  if clock then
    hideSweep(btn)
  else
    updateSweep(btn, GetTime())
  end
end

local function clearSwipe(btn)
  if btn._cdReadyAt or btn._cdKey then
    if btn.cd.Clear then btn.cd:Clear() else btn.cd:SetCooldown(0, 0) end
    btn._cdKey = nil
    btn._cdReadyAt = nil
    btn._cdDuration = nil
  end
  hideSweep(btn)
end

-- Only call SetCooldown when the end time changes; re-calling with GetTime() every tick resets the swipe.
local function setSwipe(btn, key, readyAt, now)
  readyAt = readyAt or now
  -- readyAt often equals `now` for available spells; that drifts every tick and
  -- would restart a tiny swipe forever. Only swipe for a real future wait.
  if readyAt <= now + 0.05 then
    clearSwipe(btn)
    return
  end
  if btn._cdKey == key and btn._cdReadyAt and math.abs(btn._cdReadyAt - readyAt) < 0.05 then
    updateSweep(btn, now)
    return
  end
  local left = readyAt - now
  applyCdAnim(btn)
  btn.cd:SetCooldown(now, left)
  btn._cdKey = key
  btn._cdReadyAt = readyAt
  btn._cdDuration = left
  updateSweep(btn, now)
end

local function formatCdLeft(seconds)
  if type(seconds) ~= "number" or seconds <= 0.05 then return "" end
  if seconds >= 60 then
    return string.format("%d:%02d", math.floor(seconds / 60), math.floor(seconds % 60))
  end
  local whole = math.ceil(seconds - 0.001)
  if whole < 1 then return "" end
  return tostring(whole)
end

local function nextCdNumberEnabled()
  return db().nextCdNumber ~= false
end

-- Spell's own cooldown end, ignoring GCD / cast lockout.
-- Peek only: never State.Get here — this runs every frame with the swipe tick.
local function spellCooldownReadyAt(key, now)
  if not key or not ns.Priority or not ns.Priority.spellCooldownReadyAt then return nil end
  local state = State and (State.Peek and State.Peek() or (State.Get and State.Get()))
  if not state then return nil end
  local ok, when = pcall(ns.Priority.spellCooldownReadyAt, state, key, now)
  if ok and type(when) == "number" then return when end
  return nil
end

-- Large centered countdown only while the press's spell is on cooldown.
-- Cast time and GCD waits still get swipe/sweep, but not this number.
local function updateIconCdNumber(btn, now)
  if not btn or not btn.rem then return end
  local onQueue = queueBtns and (btn == queueBtns[1] or btn == queueBtns[2])
  local cdNumberOn = (btn._chromeKind == "next" and nextCdNumberEnabled())
    or (db().hudCdNumber ~= false and (btn == mainBtn or onQueue))
  if not cdNumberOn then
    if btn._cdNumber then
      btn.rem:SetText("")
      btn.rem:Hide()
      btn._cdNumber = nil
      placeRem(btn)
    end
    return
  end
  now = now or GetTime()
  local key = btn._cdKey or btn._texKey
  local spellReady = spellCooldownReadyAt(key, now)
  if type(spellReady) ~= "number" or spellReady <= now + 0.05 then
    if btn._cdNumber then
      btn.rem:SetText("")
      btn.rem:Hide()
      btn._cdNumber = nil
      placeRem(btn)
    end
    return
  end
  local text = formatCdLeft(spellReady - now)
  if not text or text == "" then
    btn.rem:SetText("")
    btn.rem:Hide()
    btn._cdNumber = nil
    placeRem(btn)
    return
  end
  btn._cdNumber = true
  placeRem(btn)
  btn.rem:SetText(text)
  btn.rem:Show()
end

local function updateActiveSweeps(now)
  for i = 1, #chromeButtons do
    local btn = chromeButtons[i]
    if btn:IsShown() then
      if btn._cdReadyAt then
        updateSweep(btn, now)
      end
      if btn._chromeKind == "next" or btn == mainBtn
          or (queueBtns and (btn == queueBtns[1] or btn == queueBtns[2])) then
        updateIconCdNumber(btn, now)
      end
    end
  end
end

local function clearWashes(btn)
  if btn.oor then btn.oor:Hide() end
  if btn.oom then btn.oom:Hide() end
  if btn.expiring then btn.expiring:Hide() end
  if btn.rem then
    btn.rem:SetText("")
    btn.rem:Hide()
  end
  btn._cdNumber = nil
end

-- Cooldown wait: leave the icon in color. Swipe/sweep already darken the
-- unfinished part — desaturating or dimming greys the revealed wedge too.
local function setCdWaitLook(btn, key, readyAt, now)
  btn.dim:Hide()
  btn.tex:SetDesaturated(false)
  setSwipe(btn, key, readyAt, now)
  clearWashes(btn)
  updateIconCdNumber(btn, now)
end

local function setWashes(btn, outOfRange, oom, expiring, expiresIn)
  clearWashes(btn)
  -- Range > mana > expiring (still ticking).
  if outOfRange then
    if btn.oor then btn.oor:Show() end
  elseif oom then
    if btn.oom then btn.oom:Show() end
  elseif expiring then
    if btn.expiring then btn.expiring:Show() end
    if btn.rem and expiresIn and expiresIn > 0 then
      btn.rem:SetText(string.format("%.1f", expiresIn))
      btn.rem:Show()
    end
  end
end

local function spellIsOom(key)
  return key and State.IsOom and State.IsOom(key) or false
end

-- Derive Sting and amber Hawk from live state so the label counts down every tick.
local function liveExpiresIn(s, key, now, expiring, expiresIn)
  if not expiring then return expiresIn end
  -- Preview has no live target state; the snapshot already counted this down.
  if type(s) ~= "table" then return expiresIn end
  local Priority = ns.Priority
  if key == Data.SPELLS.HAWK and Priority and Priority.hawkExpiresIn then
    local rem = Priority.hawkExpiresIn(s, now)
    if rem and rem > 0 then return rem end
  end
  if key ~= Data.SPELLS.STING then return expiresIn end
  if Priority and Priority.debuffRemaining then
    local rem = Priority.debuffRemaining(s, key, now)
    if rem and rem > 0 then return rem end
  end
  local guid = s and s.targetGUID
  local exp = guid and s.debuffs and s.debuffs[guid] and s.debuffs[guid][key]
  if type(exp) == "number" and exp > now then
    return exp - now
  end
  return expiresIn
end

local function setIcon(btn, key, ready, readyAt, now, outOfRange, expiring, expiresIn, state)
  if not key then
    clearSwipe(btn)
    clearWashes(btn)
    setHotkey(btn, nil)
    btn:Hide()
    return
  end
  btn:Show()
  if btn._texKey ~= key then
    btn.tex:SetTexture(iconTexture(key))
    btn._texKey = key
  end
  setHotkey(btn, key)
  local oom = spellIsOom(key)
  local rem = liveExpiresIn(state, key, now, expiring, expiresIn)
  if outOfRange or oom then
    btn.dim:Hide()
    btn.tex:SetDesaturated(true)
    clearSwipe(btn)
    setWashes(btn, outOfRange, oom, false, nil)
  elseif readyAt and readyAt > now + 0.05 then
    -- Cooldown still owns the wait. Amber starts once the spell itself is ready.
    setCdWaitLook(btn, key, readyAt, now)
  elseif expiring then
    -- Amber: visible early, countdown running, not press-now.
    btn.dim:Hide()
    btn.tex:SetDesaturated(false)
    clearSwipe(btn)
    setWashes(btn, false, false, true, rem)
  elseif ready or (readyAt and readyAt <= now + 0.05) then
    btn.dim:Hide()
    btn.tex:SetDesaturated(false)
    clearSwipe(btn)
    clearWashes(btn)
  else
    setCdWaitLook(btn, key, readyAt, now)
  end
end

-- Queue icons are look-ahead only: light dim, never a cooldown swipe.
local function setQueueIcon(btn, key, outOfRange, expiring, expiresIn, state, now)
  if not key then
    clearSwipe(btn)
    clearWashes(btn)
    setHotkey(btn, nil)
    btn:Hide()
    return
  end
  btn:Show()
  if btn._texKey ~= key then
    btn.tex:SetTexture(iconTexture(key))
    btn._texKey = key
  end
  setHotkey(btn, key)
  clearSwipe(btn)
  local oom = spellIsOom(key)
  local rem = liveExpiresIn(state, key, now, expiring, expiresIn)
  btn.tex:SetDesaturated(not not (outOfRange or oom))
  btn.dim:Show()
  btn.dim:SetColorTexture(0, 0, 0, (outOfRange or oom) and 0.15 or 0.25)
  setWashes(btn, outOfRange, oom, expiring, rem)
  updateIconCdNumber(btn, now)
end

-- One cell wide. A secret creature-type id can be handed to the bar, which
-- slides that type's icon into the window. Lua never compares the secret.
local TRACK_SIZE = 40
local TRACK_SLOTS = 16

-- Drawn as a child of the spell button so it paints on top of that icon.
-- A separate UIParent line sat under the bar chrome and read as nothing.
local BAR_PREFIXES = {
  "ActionButton",
  "MultiBarBottomLeftButton",
  "MultiBarBottomRightButton",
  "MultiBarRightButton",
  "MultiBarLeftButton",
  "MultiBar5Button",
  "MultiBar6Button",
  "MultiBar7Button",
  "BonusActionButton",
  "OverrideActionBarButton",
  "DominosActionButton",
  "EABButton",
  "BT4Button",
  "ElvUI_Bar1Button",
  "ElvUI_Bar2Button",
  "ElvUI_Bar3Button",
  "ElvUI_Bar4Button",
  "ElvUI_Bar5Button",
  "ElvUI_Bar6Button",
  "ElvUI_Bar7Button",
  "ElvUI_Bar8Button",
  "ElvUI_Bar9Button",
  "ElvUI_Bar10Button",
  "GSEButton",
}
local BAR_SLOT_START = {
  MultiBarRightButton = 25,
  MultiBarLeftButton = 37,
  MultiBarBottomRightButton = 49,
  MultiBarBottomLeftButton = 61,
  MultiBar5Button = 145,
  MultiBar6Button = 157,
  MultiBar7Button = 169,
}
local VIEWER_NAMES = {
  "EssentialCooldownViewer",
  "UtilityCooldownViewer",
  "BuffIconCooldownViewer",
}
local trackBorders = {}
local trackBorderUsed = {}
local trackClips = {}
local trackClipUsed = {}
local cachedButtons = {}
local buttonsCachedAt = 0
local spellNameCache = {}
local highlightDebug = "bar idle"
-- Spell that is the press right now. The queue stays unmarked.
local pressKey
local pressBorders = {}
local pressBorderUsed = {}
local nextBorders = {}
local nextBorderUsed = {}
local nextKey = nil
local lastHighlightSig = nil
local lastTrackKey = nil
local lastTrackPollAt = 0
local TRACK_POLL_INTERVAL = 0.25

local function isSecret(v)
  if issecretvalue then
    local ok, secret = pcall(issecretvalue, v)
    if ok and secret then return true end
  end
  return false
end

local function plainNumber(v)
  if type(v) ~= "number" or isSecret(v) then return nil end
  return v
end

-- NAG SpellFlash lights the button with ActionBarButtonSpellActivationAlert,
-- or this same IconAlert ring when that template is not on the client.
-- The wash is a status bar, not a frame anchored to one: SetValue(0) leaves
-- the icon bare and SetValue(1) fills it, including when the value is secret.
local RING_COORD = { 0.0078125, 0.5078125, 0.27734375, 0.52734375 }

local function silence(bar)
  bar:EnableMouse(false)
  if bar.SetMouseClickEnabled then bar:SetMouseClickEnabled(false) end
  if bar.SetMouseMotionEnabled then bar:SetMouseMotionEnabled(false) end
end

local function makeTrackMark(parent)
  local function bar(texture)
    local frame = CreateFrame("StatusBar", nil, parent)
    silence(frame)
    frame:SetMinMaxValues(0, 1)
    frame:SetValue(0)
    frame:SetStatusBarTexture(texture)
    frame:Hide()
    return frame
  end
  local wash = bar("Interface\\Buttons\\WHITE8X8")
  wash:SetStatusBarColor(0.15, 1, 0.35, 0.7)
  local washTex = wash:GetStatusBarTexture()
  if washTex then washTex:SetBlendMode("ADD") end
  local ring = bar("Interface\\SpellActivationOverlay\\IconAlert")
  ring:SetStatusBarColor(0.2, 1, 0.4, 1)
  local ringTex = ring:GetStatusBarTexture()
  if ringTex then
    ringTex:SetTexCoord(RING_COORD[1], RING_COORD[2], RING_COORD[3], RING_COORD[4])
    ringTex:SetBlendMode("ADD")
  end
  return { wash = wash, ring = ring, floating = parent == UIParent }
end

local function buttonVisible(button)
  if not button or type(button.IsVisible) ~= "function" then return false end
  local ok, vis = pcall(button.IsVisible, button)
  return ok and vis and true or false
end

local function buttonAction(button)
  local ok, action = pcall(function()
    local a = button.action
    if type(a) == "number" and not isSecret(a) then return a end
    if type(button.GetAction) == "function" then
      a = button:GetAction()
      if type(a) == "number" and not isSecret(a) then return a end
    end
    if type(ActionButton_CalculateAction) == "function" then
      a = ActionButton_CalculateAction(button)
      if type(a) == "number" and not isSecret(a) then return a end
    end
    if type(button.CalculateAction) == "function" then
      a = button:CalculateAction()
      if type(a) == "number" and not isSecret(a) then return a end
    end
    if type(button.GetAttribute) == "function" then
      a = button:GetAttribute("action")
      if type(a) == "number" and not isSecret(a) then return a end
    end
    if type(button.GetName) ~= "function" then return nil end
    local name = button:GetName()
    if type(name) ~= "string" then return nil end
    local prefix, index = name:match("^(.-)(%d+)$")
    index = tonumber(index)
    local startSlot = prefix and BAR_SLOT_START[prefix]
    if startSlot and index then return startSlot + index - 1 end
    if (prefix == "ActionButton" or prefix == "BonusActionButton") and index then
      local page = 1
      if type(GetActionBarPage) == "function" then
        local p = GetActionBarPage()
        if type(p) == "number" and not isSecret(p) and p >= 1 then page = p end
      end
      return (page - 1) * 12 + index
    end
    return nil
  end)
  if ok then return plainNumber(action) end
  return nil
end

local function spellNames(key)
  local cached = spellNameCache[key]
  if cached then return cached end
  local names = {}
  local seen = {}
  local function add(name)
    if isSecret(name) or type(name) ~= "string" or name == "" then return end
    local lower = name:lower()
    if seen[lower] then return end
    seen[lower] = true
    names[#names + 1] = lower
  end
  local id = Data.SPELL_IDS[key]
  if id and C_Spell and C_Spell.GetSpellName then
    local ok, name = pcall(C_Spell.GetSpellName, id)
    if ok then add(name) end
  end
  if id and GetSpellInfo then
    local ok, name = pcall(GetSpellInfo, id)
    if ok then add(name) end
  end
  add(Data.SPELL_NAMES[key])
  spellNameCache[key] = names
  return names
end

local function textHasSpell(text, spellKey)
  if isSecret(text) or type(text) ~= "string" or text == "" then return false end
  local lower = text:lower()
  local names = spellNames(spellKey)
  for i = 1, #names do
    if lower:find(names[i], 1, true) then return true end
  end
  return false
end

local function keyFromSpellValue(value)
  if isSecret(value) then return nil end
  if type(value) == "number" then return Data.KeyFromSpellID(value) end
  if type(value) == "string" and ns.Tracking and ns.Tracking.KeyForSpellName then
    return ns.Tracking.KeyForSpellName(value)
  end
  return nil
end

local function macroBody(macroId)
  if type(GetMacroBody) == "function" then
    local ok, body = pcall(GetMacroBody, macroId)
    if ok and type(body) == "string" and not isSecret(body) then return body end
  end
  if type(GetMacroInfo) == "function" then
    local ok, _, _, body = pcall(GetMacroInfo, macroId)
    if ok and type(body) == "string" and not isSecret(body) then return body end
  end
  return nil
end

local function slotHasKey(slot, spellKey)
  if type(GetActionInfo) ~= "function" or not plainNumber(slot) then return false end
  local ok, actionType, id, _, spellID = pcall(GetActionInfo, slot)
  if not ok or isSecret(actionType) then return false end
  if actionType == "spell" then
    if keyFromSpellValue(id) == spellKey or keyFromSpellValue(spellID) == spellKey then
      return true
    end
    return false
  end
  if actionType ~= "macro" or not plainNumber(id) then return false end
  if type(GetMacroSpell) == "function" then
    local okMacro, a, b, c = pcall(GetMacroSpell, id)
    if okMacro and not isSecret(a) then
      if keyFromSpellValue(a) == spellKey or keyFromSpellValue(b) == spellKey or keyFromSpellValue(c) == spellKey then
        return true
      end
    end
  end
  return textHasSpell(macroBody(id), spellKey)
end

local function spellTexture(spellKey)
  local id = Data.SPELL_IDS[spellKey]
  if not id then return nil end
  if C_Spell and C_Spell.GetSpellTexture then
    local ok, tex = pcall(C_Spell.GetSpellTexture, id)
    if ok and tex and not isSecret(tex) then return tex end
  end
  if GetSpellTexture then
    local ok, tex = pcall(GetSpellTexture, id)
    if ok and tex and not isSecret(tex) then return tex end
  end
  return nil
end

local function buttonIcon(button)
  local ok, icon = pcall(function()
    return button.icon or button.Icon or button.IconTexture
  end)
  if ok and icon then return icon end
  if type(button.GetName) ~= "function" then return nil end
  local named, name = pcall(button.GetName, button)
  if not named or type(name) ~= "string" then return nil end
  return _G[name .. "Icon"] or _G[name .. "IconTexture"]
end

local function iconMatches(button, spellKey)
  local want = spellTexture(spellKey)
  local icon = want and buttonIcon(button)
  if not icon or type(icon.GetTexture) ~= "function" then return false end
  local ok, tex = pcall(icon.GetTexture, icon)
  if not ok or not tex or isSecret(tex) then return false end
  return tex == want
end

local function attributeMatches(button, spellKey)
  if type(button.GetAttribute) ~= "function" then return false end
  local ok, spell = pcall(button.GetAttribute, button, "spell")
  if ok and keyFromSpellValue(spell) == spellKey then return true end
  local okText, text = pcall(button.GetAttribute, button, "macrotext")
  if okText and textHasSpell(text, spellKey) then return true end
  -- GSE stores a macro by name on the "macro" attribute, not as macrotext.
  local okMacro, macro = pcall(button.GetAttribute, button, "macro")
  if okMacro and not isSecret(macro) then
    if type(macro) == "string" and macro ~= "" then
      if textHasSpell(macro, spellKey) then return true end
      if GetMacroIndexByName then
        local okIndex, index = pcall(GetMacroIndexByName, macro)
        if okIndex and textHasSpell(macroBody(index), spellKey) then return true end
      end
    elseif textHasSpell(macroBody(macro), spellKey) then
      return true
    end
  end
  return false
end

local function viewerSpellKey(item)
  local okId, cid = pcall(function() return item and item.cooldownID end)
  cid = okId and plainNumber(cid) or nil
  local infoFn = C_CooldownViewer and C_CooldownViewer.GetCooldownViewerCooldownInfo
  if not cid or type(infoFn) ~= "function" then return nil end
  local ok, info = pcall(infoFn, cid)
  if not ok or type(info) ~= "table" or isSecret(info) then return nil end
  return keyFromSpellValue(info.spellID) or keyFromSpellValue(info.overrideSpellID)
end

local function buttonSized(button)
  local ok, w, h = pcall(function()
    return button:GetWidth(), button:GetHeight()
  end)
  if not ok then return false end
  w, h = plainNumber(w), plainNumber(h)
  if not w or not h then return true end
  return w >= 12 and h >= 12 and w <= 220 and h <= 220
end

local function buttonMatches(button, spellKey)
  if not buttonVisible(button) or not buttonSized(button) then return false end
  if viewerSpellKey(button) == spellKey then return true end
  local action = buttonAction(button)
  if action and slotHasKey(action, spellKey) then return true end
  if iconMatches(button, spellKey) then return true end
  if attributeMatches(button, spellKey) then return true end
  return false
end

local function rememberButton(list, seen, button)
  if not button or seen[button] then return end
  seen[button] = true
  list[#list + 1] = button
end

local function eachViewerItem(viewer, fn)
  local pool = viewer.itemFramePool
  if pool and pool.EnumerateActive then
    local ok, iter, state, ctrl = pcall(pool.EnumerateActive, pool)
    if ok and type(iter) == "function" then
      for item in iter, state, ctrl do
        fn(item)
      end
      return
    end
  end
  if type(viewer.GetChildren) == "function" then
    local ok, children = pcall(function() return { viewer:GetChildren() } end)
    if ok and type(children) == "table" then
      for i = 1, #children do
        fn(children[i])
      end
    end
  end
end

local BUTTON_CACHE_TTL = 2
local ENUMERATE_EVERY = 15
local lastEnumerateAt = 0

local function actionButtons()
  local now = GetTime and GetTime() or 0
  if #cachedButtons > 0 and (now - buttonsCachedAt) < BUTTON_CACHE_TTL then
    return cachedButtons
  end
  local list = {}
  local seen = {}
  for i = 1, #BAR_PREFIXES do
    local prefix = BAR_PREFIXES[i]
    for n = 1, 180 do
      local button = _G[prefix .. n]
      if not button then break end
      rememberButton(list, seen, button)
    end
  end
  for i = 1, #VIEWER_NAMES do
    local viewer = _G[VIEWER_NAMES[i]]
    if viewer then
      eachViewerItem(viewer, function(item)
        rememberButton(list, seen, item)
      end)
    end
  end
  -- Full frame walk is expensive; only for odd bar addons, and rarely.
  if EnumerateFrames and (now - lastEnumerateAt) >= ENUMERATE_EVERY then
    lastEnumerateAt = now
    local frame = EnumerateFrames()
    local n = 0
    while frame and n < 8000 do
      n = n + 1
      local current = frame
      local ok, take = pcall(function()
        local action = current.action
        if type(action) == "number" or type(current.GetAction) == "function" then
          return true
        end
        return current.cooldownID ~= nil
      end)
      if ok and take then
        rememberButton(list, seen, current)
      end
      frame = EnumerateFrames(frame)
    end
  end
  cachedButtons = list
  buttonsCachedAt = now
  return cachedButtons
end

-- Overlay frames stay on UIParent. Parenting them (or calling the client's
-- spell-alert APIs) onto an action button taints it, and then Blizzard's
-- ActionButton_UpdateCooldown cannot SetCooldown with combat secret start/duration.
local function hideTrackMark(mark)
  if mark then
    if mark.wash then mark.wash:Hide() end
    if mark.ring then mark.ring:Hide() end
  end
end

-- amount is 1, or a secret 0/1 from the creature-type curve. The bars are the
-- highlight: a full value paints the icon, an empty value paints nothing.
local function placeTrackBorder(button, amount)
  if amount == nil then amount = 1 end
  local mark = trackBorders[button]
  if not mark then
    local ok, created = pcall(makeTrackMark, UIParent)
    if not ok or not created then return false end
    mark = created
    trackBorders[button] = mark
  end
  local placed = pcall(function()
    local icon = buttonIcon(button)
    local anchor = icon or button
    local w = plainNumber(anchor.GetWidth and anchor:GetWidth())
      or plainNumber(button.GetWidth and button:GetWidth())
      or 36
    local h = plainNumber(anchor.GetHeight and anchor:GetHeight()) or w
    local function place(bar, width, height)
      bar:ClearAllPoints()
      if bar:GetParent() ~= UIParent then bar:SetParent(UIParent) end
      bar:SetFrameStrata("MEDIUM")
      -- Center on the button frame. Anchoring to the icon texture, or to a
      -- status-bar fill, left the highlight with no size on this client.
      bar:SetPoint("CENTER", button, "CENTER", 0, 0)
      bar:SetSize(width, height)
      bar:SetValue(amount)
      bar:Show()
    end
    place(mark.wash, w, h)
    place(mark.ring, w * 1.45, h * 1.45)
    local ringTex = mark.ring:GetStatusBarTexture()
    if ringTex and ringTex.SetTexCoord then
      ringTex:SetTexCoord(RING_COORD[1], RING_COORD[2], RING_COORD[3], RING_COORD[4])
    end
  end)
  if not placed then return false end
  trackBorderUsed[button] = true
  return true
end

local function buttonLabel(button)
  if type(button.GetName) == "function" then
    local ok, name = pcall(button.GetName, button)
    if ok and not isSecret(name) and type(name) == "string" and name ~= "" then return name end
  end
  return "button"
end

local function borderColor(which)
  local hud = db()
  if which == "next" then
    return copyColor(hud.nextColor, DEFAULT_NEXT_COLOR)
  end
  return copyColor(hud.pressColor, DEFAULT_PRESS_COLOR)
end

local function tintBorder(mark, which)
  if not mark or not mark.edges then return end
  local c = borderColor(which)
  for i = 1, #mark.edges do
    mark.edges[i]:SetColorTexture(c.r, c.g, c.b, c.a)
  end
end

-- Thin edge only. A fill or spell-alert glow covers the icon, so bar marks
-- do not use those. which = "press" (current) or "next" (queue).
local function makeEdgeBorder(parent, which)
  local c = borderColor(which)
  local frame = CreateFrame("Frame", nil, parent)
  silence(frame)
  local edges = {}
  local function edge()
    local tex = frame:CreateTexture(nil, "OVERLAY")
    tex:SetColorTexture(c.r, c.g, c.b, c.a)
    edges[#edges + 1] = tex
    return tex
  end
  local thickness = 2
  local top = edge()
  top:SetPoint("TOPLEFT")
  top:SetPoint("TOPRIGHT")
  top:SetHeight(thickness)
  local bottom = edge()
  bottom:SetPoint("BOTTOMLEFT")
  bottom:SetPoint("BOTTOMRIGHT")
  bottom:SetHeight(thickness)
  local left = edge()
  left:SetPoint("TOPLEFT", 0, -thickness)
  left:SetPoint("BOTTOMLEFT", 0, thickness)
  left:SetWidth(thickness)
  local right = edge()
  right:SetPoint("TOPRIGHT", 0, -thickness)
  right:SetPoint("BOTTOMRIGHT", 0, thickness)
  right:SetWidth(thickness)
  return { frame = frame, floating = parent == UIParent, edges = edges, which = which }
end

local function placeEdgeBorder(store, used, button, which)
  local mark = store[button]
  if not mark then
    local ok, created = pcall(makeEdgeBorder, UIParent, which)
    if not ok or not created then return false end
    mark = created
    store[button] = mark
  else
    tintBorder(mark, which)
  end
  local placed = pcall(function()
    local w = plainNumber(button.GetWidth and button:GetWidth()) or 36
    local h = plainNumber(button.GetHeight and button:GetHeight()) or w
    local frame = mark.frame
    frame:ClearAllPoints()
    if frame:GetParent() ~= UIParent then frame:SetParent(UIParent) end
    frame:SetFrameStrata("MEDIUM")
    -- Next sits under press when both would claim the same button.
    frame:SetFrameLevel(which == "press" and 10 or 5)
    frame:SetPoint("CENTER", button, "CENTER", 0, 0)
    frame:SetSize(w, h)
    frame:Show()
  end)
  if not placed then return false end
  used[button] = true
  return true
end

local function paintPress(spellKey, labels)
  if not spellKey then return end
  local buttons = actionButtons()
  for i = 1, #buttons do
    local button = buttons[i]
    if buttonMatches(button, spellKey) and placeEdgeBorder(pressBorders, pressBorderUsed, button, "press") then
      if labels then labels[#labels + 1] = buttonLabel(button) end
    end
  end
end

local function paintNext(spellKey)
  if not spellKey or spellKey == pressKey then return end
  local buttons = actionButtons()
  for i = 1, #buttons do
    local button = buttons[i]
    -- Skip buttons that already show the current press.
    if buttonMatches(button, spellKey) and not pressBorderUsed[button] then
      placeEdgeBorder(nextBorders, nextBorderUsed, button, "next")
    end
  end
end

local function finishEdgeBorders(store, used)
  for button, mark in pairs(store) do
    if not used[button] and mark.frame then
      mark.frame:Hide()
    end
  end
end

local function finishPressBorders()
  finishEdgeBorders(pressBorders, pressBorderUsed)
end

local function finishNextBorders()
  finishEdgeBorders(nextBorders, nextBorderUsed)
end

local function clearNextBorderUsed()
  for button in pairs(nextBorderUsed) do
    nextBorderUsed[button] = nil
  end
end

local function highlightsEnabled()
  return db().showHighlights ~= false
end

function HUD.GetBorderColor(which)
  return borderColor(which == "next" and "next" or "press")
end

function HUD.SetBorderColor(which, r, g, b, a)
  local hud = db()
  local key = which == "next" and "nextColor" or "pressColor"
  local fallback = which == "next" and DEFAULT_NEXT_COLOR or DEFAULT_PRESS_COLOR
  hud[key] = copyColor({ r = r, g = g, b = b, a = a }, fallback)
  local store = which == "next" and nextBorders or pressBorders
  for _, mark in pairs(store) do
    tintBorder(mark, which == "next" and "next" or "press")
  end
  if HUD.Refresh then HUD.Refresh() end
end

local function updateTrackBorders(spellKey)
  for button in pairs(trackBorderUsed) do
    trackBorderUsed[button] = nil
  end
  for button in pairs(trackClipUsed) do
    trackClipUsed[button] = nil
  end
  for button in pairs(pressBorderUsed) do
    pressBorderUsed[button] = nil
  end
  clearNextBorderUsed()
  for _, mark in pairs(trackClips) do
    if mark.frame then mark.frame:Hide() end
  end
  local labels = {}
  if spellKey then
    local buttons = actionButtons()
    for i = 1, #buttons do
      local button = buttons[i]
      if buttonMatches(button, spellKey) and placeTrackBorder(button) then
        labels[#labels + 1] = buttonLabel(button)
      end
    end
  end
  if highlightsEnabled() then
    paintPress(pressKey, labels)
    paintNext(nextKey)
  end
  finishPressBorders()
  finishNextBorders()
  for button, mark in pairs(trackBorders) do
    if not trackBorderUsed[button] then
      hideTrackMark(mark)
    end
  end
  if not spellKey and not pressKey then
    highlightDebug = "bar idle"
  elseif spellKey and #labels == 0 then
    highlightDebug = "bar " .. spellKey .. " unmatched"
  elseif spellKey then
    highlightDebug = "bar " .. spellKey .. " on " .. table.concat(labels, ", ")
  else
    highlightDebug = "bar press " .. pressKey .. (#labels > 0 and (" on " .. table.concat(labels, ", ")) or " unmatched")
  end
end

function HUD.HighlightDebug()
  return highlightDebug
end

local function applyTrackMouse()
  if not trackBox then return end
  trackBox:EnableMouse(trackUnlocked)
  if trackUnlocked then
    trackBox:RegisterForDrag("LeftButton")
  end
end

local function buildTrackReminder()
  local d = db()
  trackUnlocked = d.trackLocked == false
  trackBox = CreateFrame("Frame", "RotatorTrackReminder", UIParent)
  trackBox:SetSize(TRACK_SIZE, TRACK_SIZE)
  trackBox:SetPoint(d.trackPoint, UIParent, d.trackRelativePoint, d.trackX, d.trackY)
  trackBox:SetScale(clampScale(d.trackScale))
  trackBox:SetClipsChildren(true)
  trackBox:SetMovable(true)
  trackBox:SetClampedToScreen(true)
  trackBox:SetFrameStrata("MEDIUM")
  trackBox:RegisterForDrag("LeftButton")
  trackBox:SetScript("OnDragStart", function(self)
    if trackUnlocked then self:StartMoving() end
  end)
  trackBox:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint(1)
    local hud = db()
    hud.trackPoint, hud.trackRelativePoint, hud.trackX, hud.trackY = point, rel, x, y
  end)
  trackBox:Hide()

  trackRuler = CreateFrame("StatusBar", nil, trackBox)
  trackRuler:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
  trackRuler:SetMinMaxValues(0, TRACK_SLOTS)
  trackRuler:SetReverseFill(true)
  trackRuler:SetAlpha(0)
  trackRuler:SetSize(TRACK_SLOTS * TRACK_SIZE, TRACK_SIZE)
  trackRuler:SetPoint("TOPRIGHT", trackBox, "TOPRIGHT")
  local fill = trackRuler:GetStatusBarTexture()
  if not fill then
    trackBox:Hide()
    trackBox = nil
    return
  end

  trackCells = {}
  for typeId = 1, 7 do
    local key = Data.CREATURE_TYPE_SPELL[typeId]
    local cell = CreateFrame("Frame", nil, trackBox)
    cell:SetSize(TRACK_SIZE, TRACK_SIZE)
    cell:SetPoint("TOPLEFT", fill, "TOPLEFT", (typeId - 1) * TRACK_SIZE, 0)
    cell.tex = cell:CreateTexture(nil, "ARTWORK")
    cell.tex:SetAllPoints()
    cell.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    cell.tex:SetTexture(iconTexture(key))
    cell._iconSize = TRACK_SIZE
    prepareChrome(cell, "track")
    cell.hotkey = cell:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    cell.hotkey:SetPoint("TOPRIGHT", cell, "TOPRIGHT", -2, -2)
    cell.hotkey:SetJustifyH("RIGHT")
    cell.hotkey:SetTextColor(1, 0.92, 0.7)
    if cell.hotkey.SetShadowOffset then
      cell.hotkey:SetShadowOffset(1, -1)
    end
    cell.key = key
    cell:SetAlpha(0)
    trackCells[typeId] = cell
  end
  applyTrackMouse()
end

local function cellShown(key)
  if type(key) ~= "string" or not trackCells then return false end
  local typeId = Data.TYPE_ID_BY_KEY[key]
  local cell = typeId and trackCells[typeId]
  if not cell or type(cell.GetAlpha) ~= "function" then return false end
  local ok, alpha = pcall(cell.GetAlpha, cell)
  return ok and type(alpha) == "number" and not isSecret(alpha) and alpha > 0
end

-- Spell key of the tracking icon actually in the window, if one is drawn.
-- A secret creature type never gets compared; the visible cell is found by
-- which icon sits inside the clip window, and only when those positions are plain.
local function shownTrackingKey(snap)
  if not snap or not snap.show or not trackCells then return nil end
  if cellShown(snap.key) then return snap.key end
  if type(snap.typeId) == "number" and not isSecret(snap.typeId) then
    local cell = trackCells[snap.typeId]
    if cellShown(cell and cell.key) then return cell.key end
    return nil
  end
  if not trackBox or type(trackBox.GetLeft) ~= "function" then return nil end
  local okBox, boxLeft, boxRight = pcall(function()
    return trackBox:GetLeft(), trackBox:GetRight()
  end)
  if not okBox then return nil end
  boxLeft, boxRight = plainNumber(boxLeft), plainNumber(boxRight)
  if not boxLeft or not boxRight then return nil end
  if (boxRight - boxLeft) < TRACK_SIZE * 0.5 then return nil end
  local mid = (boxLeft + boxRight) / 2
  local bestKey, bestDist
  for typeId = 1, 7 do
    local cell = trackCells[typeId]
    if cellShown(cell.key) and type(cell.GetLeft) == "function" then
      local okCell, left, right = pcall(function()
        return cell:GetLeft(), cell:GetRight()
      end)
      left, right = okCell and plainNumber(left), okCell and plainNumber(right)
      if left and right then
        local cellMid = (left + right) / 2
        if cellMid >= boxLeft and cellMid <= boxRight then
          local dist = math.abs(cellMid - mid)
          if not bestDist or dist < bestDist then
            bestKey, bestDist = cell.key, dist
          end
        end
      end
    end
  end
  return bestKey
end

-- Same reveal as the tracking icon. A clip the size of the button holds one
-- green cell per tracking spell on that button, spaced along a reverse-fill
-- bar. SetValue(secret type id) slides only the matching cell into the clip.
local function makeSecretClip(parent, ids)
  local frame = CreateFrame("Frame", nil, parent)
  silence(frame)
  frame:SetClipsChildren(true)
  local ruler = CreateFrame("StatusBar", nil, frame)
  silence(ruler)
  ruler:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
  ruler:SetMinMaxValues(0, TRACK_SLOTS)
  ruler:SetReverseFill(true)
  ruler:SetAlpha(0)
  local fill = ruler:GetStatusBarTexture()
  if not fill then return nil end
  local cells = {}
  for i = 1, #ids do
    local cell = CreateFrame("Frame", nil, frame)
    silence(cell)
    local function edge()
      local tex = cell:CreateTexture(nil, "OVERLAY")
      tex:SetColorTexture(0.25, 1, 0.4, 1)
      return tex
    end
    local thickness = 2
    local top = edge()
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetHeight(thickness)
    local bottom = edge()
    bottom:SetPoint("BOTTOMLEFT")
    bottom:SetPoint("BOTTOMRIGHT")
    bottom:SetHeight(thickness)
    local left = edge()
    left:SetPoint("TOPLEFT", 0, -thickness)
    left:SetPoint("BOTTOMLEFT", 0, thickness)
    left:SetWidth(thickness)
    local right = edge()
    right:SetPoint("TOPRIGHT", 0, -thickness)
    right:SetPoint("BOTTOMRIGHT", 0, thickness)
    right:SetWidth(thickness)
    cell.typeId = ids[i]
    cells[i] = cell
  end
  return {
    frame = frame,
    ruler = ruler,
    fill = fill,
    cells = cells,
    key = table.concat(ids, ","),
    floating = parent == UIParent,
  }
end

local function placeSecretClip(button, ids, typeId)
  local key = table.concat(ids, ",")
  local mark = trackClips[button]
  if not mark or mark.key ~= key then
    local ok, created = pcall(makeSecretClip, UIParent, ids)
    if not ok or not created then return false end
    if mark and mark.frame then mark.frame:Hide() end
    mark = created
    trackClips[button] = mark
  end
  local placed = pcall(function()
    local w = plainNumber(button.GetWidth and button:GetWidth()) or 36
    local h = plainNumber(button.GetHeight and button:GetHeight()) or w
    local frame = mark.frame
    frame:ClearAllPoints()
    if frame:GetParent() ~= UIParent then frame:SetParent(UIParent) end
    frame:SetFrameStrata("MEDIUM")
    frame:SetPoint("CENTER", button, "CENTER", 0, 0)
    frame:SetSize(w, h)
    mark.ruler:ClearAllPoints()
    mark.ruler:SetPoint("TOPRIGHT", frame, "TOPRIGHT")
    mark.ruler:SetSize(TRACK_SLOTS * w, h)
    mark.ruler:SetValue(typeId)
    for i = 1, #mark.cells do
      local cell = mark.cells[i]
      cell:ClearAllPoints()
      cell:SetSize(w, h)
      cell:SetPoint("TOPLEFT", mark.fill, "TOPLEFT", (cell.typeId - 1) * w, 0)
    end
    mark.ruler:Show()
    frame:Show()
  end)
  if not placed then return false end
  trackClipUsed[button] = true
  return true
end

local function applySecretMarks(snap)
  for button in pairs(trackBorderUsed) do
    trackBorderUsed[button] = nil
  end
  for button in pairs(trackClipUsed) do
    trackClipUsed[button] = nil
  end
  for button in pairs(pressBorderUsed) do
    pressBorderUsed[button] = nil
  end
  clearNextBorderUsed()
  local labels = {}
  local tried = 0
  if snap and snap.show and isSecret(snap.typeId) then
    local buttons = actionButtons()
    for i = 1, #buttons do
      local button = buttons[i]
      if buttonVisible(button) and buttonSized(button) then
        local ids = {}
        for typeId = 1, 7 do
          local key = Data.CREATURE_TYPE_SPELL[typeId]
          if cellShown(key) and buttonMatches(button, key) then
            ids[#ids + 1] = typeId
          end
        end
        if #ids > 0 then
          tried = tried + 1
          if placeSecretClip(button, ids, snap.typeId) then
            labels[#labels + 1] = buttonLabel(button)
          end
        end
      end
    end
  end
  if highlightsEnabled() then
    paintPress(pressKey)
    paintNext(nextKey)
  end
  finishPressBorders()
  finishNextBorders()
  for button, mark in pairs(trackBorders) do
    if not trackBorderUsed[button] then
      hideTrackMark(mark)
    end
  end
  for button, mark in pairs(trackClips) do
    if not trackClipUsed[button] and mark.frame then
      mark.frame:Hide()
    end
  end
  if not snap or not snap.show then
    highlightDebug = "bar idle"
  elseif not isSecret(snap.typeId) then
    highlightDebug = "bar unmatched"
  elseif #labels > 0 then
    highlightDebug = "bar secret on " .. table.concat(labels, ", ")
  elseif tried > 0 then
    highlightDebug = "bar secret clip failed"
  else
    highlightDebug = "bar secret unmatched"
  end
end

local function trackEnabled()
  return db().showTrack ~= false
end

local function hideTracking()
  if trackBox then
    if trackEnabled() and trackUnlocked then
      -- Ghost Track Beasts so the frame can be found and dragged while unlocked.
      for typeId = 1, 7 do
        local cell = trackCells and trackCells[typeId]
        if cell then
          local ghost = typeId == 1
          cell:SetAlpha(ghost and 0.45 or 0)
          if cell.hotkey then
            cell.hotkey:SetText("")
            cell.hotkey:Hide()
          end
        end
      end
      if trackRuler then
        trackRuler._plain = nil
        trackRuler:SetValue(1)
      end
      trackBox:Show()
    else
      trackBox:Hide()
    end
  end
  lastHighlightSig = nil
  updateTrackBorders(nil)
end

-- Updates the track reminder box. Returns the bar-highlight key (or nil) and
-- the secret snap when the creature type is restricted.
local function updateTracking(spec)
  if not trackEnabled() or not trackBox or not ns.Tracking or not ns.Tracking.Poll then
    if trackBox and not (trackEnabled() and trackUnlocked) then
      trackBox:Hide()
    elseif not trackEnabled() then
      hideTracking()
    end
    return nil, nil
  end
  local snap = ns.Tracking.Poll(spec)
  if not snap or not snap.show then
    if trackUnlocked then
      -- Keep ghost; clear bar marks via paintHighlights(nil).
      for typeId = 1, 7 do
        local cell = trackCells and trackCells[typeId]
        if cell then
          cell:SetAlpha(typeId == 1 and 0.45 or 0)
          if cell.hotkey then
            cell.hotkey:SetText("")
            cell.hotkey:Hide()
          end
        end
      end
      if trackBox then trackBox:Show() end
    elseif trackBox then
      trackBox:Hide()
    end
    return nil, nil
  end
  local active = snap.tracked
  for typeId = 1, 7 do
    local cell = trackCells[typeId]
    local known = ns.Tracking.SpellIsKnown(cell.key)
    local visible = known and not (active and active[typeId])
    cell:SetAlpha(visible and 1 or 0)
    local text = visible and Keybinds and Keybinds.Get and Keybinds.Get(cell.key)
    if chromeStyle("track").showHotkey and text and text ~= "" then
      cell.hotkey:SetText(text)
      cell.hotkey:Show()
    else
      cell.hotkey:SetText("")
      cell.hotkey:Hide()
    end
    placeHotkey(cell)
  end
  if snap.restricted then
    trackRuler._plain = nil
    trackRuler:SetValue(snap.typeId)
  elseif trackRuler._plain ~= snap.typeId then
    trackRuler:SetValue(snap.typeId)
    trackRuler._plain = snap.typeId
  end
  trackBox:Show()
  local key = shownTrackingKey(snap)
  if key then
    return key, nil
  end
  return nil, snap
end

local function spellOutOfRange(s, key)
  if not key or not s or not s.range or not s.range.inRange then return false end
  local v = s.range.inRange[key]
  if v == nil then return false end
  return not v
end

local function updateRangeLabel(s, sug)
  if not rangeText then return end
  local band = s.range and s.range.band
  local label = RANGE_LABEL[band]
  if not label and sug and sug.outOfRange then
    label = "OUT OF RANGE"
  end
  -- Past Auto Shot, Sniper (and boosted shots) can still be in range.
  if band == "far" and sug and sug.outOfRange == false then
    label = nil
  end
  if label then
    rangeText:SetText(label)
    if band == "dead" then
      rangeText:SetTextColor(0.95, 0.25, 0.2)
    elseif band == "far" then
      rangeText:SetTextColor(0.7, 0.7, 0.7)
    elseif band == "melee" then
      rangeText:SetTextColor(0.35, 0.65, 1)
    else
      rangeText:SetTextColor(0.95, 0.45, 0.2)
    end
    rangeText:Show()
  else
    rangeText:Hide()
  end
end

--- Quiet reminder under the HUD while Serpent Sting is toggled out of the plan.
local function updateStingOffHint(s)
  if not stingOffText then return end
  if s and s.trackSting == false then
    stingOffText:Show()
  else
    stingOffText:Hide()
  end
end

function stingUI.hide()
  if stingUI.bar then stingUI.bar:Hide() end
end

function stingUI.applyFont(fs)
  if not fs then return end
  local hud = db()
  local path
  if GameFontHighlightSmall and GameFontHighlightSmall.GetFont then
    local ok, p = pcall(GameFontHighlightSmall.GetFont, GameFontHighlightSmall)
    if ok then path = p end
  end
  if hud.stingFont ~= "game" and FONT_FILES[hud.stingFont] then
    path = FONT_FILES[hud.stingFont]
  end
  local size = clampFontSize(hud.stingFontSize, 12)
  local outline = ""
  if hud.stingOutline == "none" then
    outline = ""
  elseif hud.stingOutline == "thin" then
    outline = "OUTLINE"
  elseif hud.stingOutline == "thick" then
    outline = "THICKOUTLINE"
  else
    outline = "OUTLINE"
  end
  if path and fs.SetFont then
    pcall(fs.SetFont, fs, path, size, outline)
  elseif fs.SetFontObject then
    pcall(fs.SetFontObject, fs, "GameFontHighlightSmall")
  end
  if fs.SetShadowOffset then
    if hud.stingOutline == "none" or hud.stingOutline == "thin" or hud.stingOutline == "thick" then
      fs:SetShadowOffset(0, 0)
    else
      fs:SetShadowOffset(1, -1)
    end
  end
  local color = hud.stingTextColor
  if type(color) == "table" then
    fs:SetTextColor(color.r or 1, color.g or 1, color.b or 1, color.a or 1)
  end
end

function stingUI.placeBarArt(inset)
  local bar = stingUI.bar
  if not bar then return end
  inset = inset or 0
  if stingUI.bg then
    stingUI.bg:ClearAllPoints()
    stingUI.bg:SetPoint("TOPLEFT", bar, "TOPLEFT", inset, -inset)
    stingUI.bg:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -inset, inset)
  end
  if stingUI.fill then
    stingUI.fill:ClearAllPoints()
    stingUI.fill:SetPoint("TOPLEFT", bar, "TOPLEFT", inset, -inset)
    stingUI.fill:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -inset, inset)
  end
end

function stingUI.setFillTexture(skin)
  local fill = stingUI.fill
  if not fill then return end
  if skin == "blizzard" then
    local atlasOk = true
    if C_Texture and C_Texture.GetAtlasInfo then
      atlasOk = C_Texture.GetAtlasInfo("UI-HUD-CoolDownManager-Bar") ~= nil
    end
    if atlasOk then
      local ok, applied = pcall(fill.SetStatusBarTexture, fill, "UI-HUD-CoolDownManager-Bar", "ARTWORK")
      if ok and applied ~= false then return end
    end
  end
  if skin == "classic" or skin == "blizzard" then
    fill:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar", "ARTWORK")
  else
    fill:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8", "ARTWORK")
  end
end

function stingUI.applySkin(skin)
  if stingUI.skin == skin then return end
  stingUI.skin = skin
  local chrome = stingUI.chrome
  local inset = 0
  stingUI.setFillTexture(skin)
  if chrome then
    silence(chrome)
    if chrome.SetBackdrop then pcall(chrome.SetBackdrop, chrome, nil) end
    if stingUI.chromeBg then stingUI.chromeBg:Hide() end
    chrome:ClearAllPoints()
    chrome:SetAllPoints(stingUI.bar)
    chrome:Hide()
  end
  if skin == "classic" and chrome and chrome.SetBackdrop then
    local ok = pcall(chrome.SetBackdrop, chrome, {
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true,
      tileSize = 8,
      edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    if ok then
      if chrome.SetBackdropColor then
        pcall(chrome.SetBackdropColor, chrome, 0, 0, 0, 0.55)
      end
      if chrome.SetBackdropBorderColor then
        pcall(chrome.SetBackdropBorderColor, chrome, 1, 1, 1, 1)
      end
      chrome:ClearAllPoints()
      chrome:SetPoint("TOPLEFT", stingUI.bar, "TOPLEFT", -4, 4)
      chrome:SetPoint("BOTTOMRIGHT", stingUI.bar, "BOTTOMRIGHT", 4, -4)
      chrome:Show()
      inset = 3
    end
  elseif skin == "blizzard" and chrome then
    local bg = stingUI.chromeBg
    local atlasOk = bg and bg.SetAtlas
    if atlasOk and C_Texture and C_Texture.GetAtlasInfo then
      atlasOk = C_Texture.GetAtlasInfo("UI-HUD-CoolDownManager-Bar-BG") ~= nil
    end
    if atlasOk then
      local ok = pcall(bg.SetAtlas, bg, "UI-HUD-CoolDownManager-Bar-BG", false)
      if ok then
        bg:ClearAllPoints()
        bg:SetPoint("TOPLEFT", stingUI.bar, "TOPLEFT", -2, 2)
        bg:SetPoint("BOTTOMRIGHT", stingUI.bar, "BOTTOMRIGHT", 2, -2)
        bg:Show()
        chrome:Show()
        inset = 2
      else
        atlasOk = false
      end
    end
    if not atlasOk and chrome.SetBackdrop then
      local ok = pcall(chrome.SetBackdrop, chrome, {
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
      })
      if ok then
        chrome:ClearAllPoints()
        chrome:SetPoint("TOPLEFT", stingUI.bar, "TOPLEFT", -4, 4)
        chrome:SetPoint("BOTTOMRIGHT", stingUI.bar, "BOTTOMRIGHT", 4, -4)
        chrome:Show()
        inset = 3
      end
    end
  elseif skin == "dark" and chrome and chrome.SetBackdrop then
    local ok = pcall(chrome.SetBackdrop, chrome, {
      bgFile = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Buttons\\WHITE8X8",
      edgeSize = 1,
      insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    if ok then
      if chrome.SetBackdropColor then
        pcall(chrome.SetBackdropColor, chrome, 0.02, 0.02, 0.02, 0.95)
      end
      if chrome.SetBackdropBorderColor then
        pcall(chrome.SetBackdropBorderColor, chrome, 0.12, 0.12, 0.12, 1)
      end
      chrome:Show()
      inset = 1
    end
  end
  stingUI.placeBarArt(inset)
end

function stingUI.apply()
  if not stingUI.bar then return end
  local hud = db()
  local size = clampFontSize(hud.stingFontSize, 12)
  local height = math.max(18, size + 6)
  stingUI.bar:SetSize(180, height)
  stingUI.bar:SetScale(clampScale(hud.stingScale))
  local unlockedBar = hud.stingLocked == false
  -- Forever StatusBars keep click input unless both EnableMouse and
  -- SetMouseClickEnabled are cleared. The fill covers the whole bar.
  if stingUI.fill then silence(stingUI.fill) end
  if stingUI.chrome then silence(stingUI.chrome) end
  if stingUI.text then
    silence(stingUI.text)
    if stingUI.fill and stingUI.text.SetFrameLevel and stingUI.bar.GetFrameLevel then
      -- Skin backdrop behind the fill, text above both.
      local level = stingUI.bar:GetFrameLevel() or 0
      if stingUI.chrome then stingUI.chrome:SetFrameLevel(level + 1) end
      stingUI.fill:SetFrameLevel(level + 2)
      stingUI.text:SetFrameLevel(level + 3)
    end
  end
  stingUI.bar:EnableMouse(unlockedBar)
  if stingUI.bar.SetMouseClickEnabled then
    stingUI.bar:SetMouseClickEnabled(unlockedBar)
  end
  if stingUI.bar.SetMouseMotionEnabled then
    stingUI.bar:SetMouseMotionEnabled(unlockedBar)
  end
  if unlockedBar then
    stingUI.bar:RegisterForDrag("LeftButton")
  end
  local skin = pick(hud.stingSkin, SKINS, "flat")
  stingUI.applySkin(skin)
  local bg = hud.stingBgColor
  if stingUI.bg and type(bg) == "table" then
    local alpha = bg.a or 0.75
    if skin == "dark" then
      stingUI.bg:SetColorTexture(0.02, 0.02, 0.02, math.max(alpha, 0.9))
    else
      stingUI.bg:SetColorTexture(bg.r or 0.05, bg.g or 0.05, bg.b or 0.05, alpha)
    end
  end
  local border = pick(hud.stingBarBorder, BAR_BORDERS, "none")
  local edge = 0
  if border == "thin" then edge = 1 end
  if border == "normal" then edge = 2 end
  local edgeR, edgeG, edgeB, edgeA = 0.85, 0.85, 0.85, 0.9
  if skin == "dark" then
    edgeR, edgeG, edgeB, edgeA = 0.12, 0.12, 0.12, 1
  elseif skin == "classic" then
    edgeR, edgeG, edgeB, edgeA = 0.78, 0.68, 0.38, 1
  end
  if stingUI.edges then
    for i = 1, #stingUI.edges do
      local tex = stingUI.edges[i]
      tex:ClearAllPoints()
      if edge > 0 then
        tex:SetColorTexture(edgeR, edgeG, edgeB, edgeA)
        if i == 1 then
          tex:SetPoint("TOPLEFT", stingUI.bar, "TOPLEFT", -edge, edge)
          tex:SetPoint("TOPRIGHT", stingUI.bar, "TOPRIGHT", edge, edge)
          tex:SetHeight(edge)
        elseif i == 2 then
          tex:SetPoint("BOTTOMLEFT", stingUI.bar, "BOTTOMLEFT", -edge, -edge)
          tex:SetPoint("BOTTOMRIGHT", stingUI.bar, "BOTTOMRIGHT", edge, -edge)
          tex:SetHeight(edge)
        elseif i == 3 then
          tex:SetPoint("TOPLEFT", stingUI.bar, "TOPLEFT", -edge, edge)
          tex:SetPoint("BOTTOMLEFT", stingUI.bar, "BOTTOMLEFT", -edge, -edge)
          tex:SetWidth(edge)
        else
          tex:SetPoint("TOPRIGHT", stingUI.bar, "TOPRIGHT", edge, edge)
          tex:SetPoint("BOTTOMRIGHT", stingUI.bar, "BOTTOMRIGHT", edge, -edge)
          tex:SetWidth(edge)
        end
        tex:Show()
      else
        tex:Hide()
      end
    end
  end
  stingUI.applyFont(stingUI.name)
  stingUI.applyFont(stingUI.time)
  if stingUI.name then
    if hud.stingShowName == false then stingUI.name:Hide() else stingUI.name:Show() end
  end
  if stingUI.time then
    if hud.stingShowTime == false then stingUI.time:Hide() else stingUI.time:Show() end
  end
end

function stingUI.paint(info, ghost)
  if not stingUI.bar or not stingUI.fill then return end
  if db().showStingBar == false or not info then
    stingUI.hide()
    return
  end
  stingUI.apply()
  local frac = info.fraction
  if type(frac) ~= "number" then frac = 0 end
  if frac < 0 then frac = 0 end
  if frac > 1 then frac = 1 end
  stingUI.fill:SetMinMaxValues(0, 1)
  stingUI.fill:SetValue(frac)
  local hud = db()
  local color = info.expiring and hud.stingRefreshColor or hud.stingBarColor
  if type(color) ~= "table" then
    color = info.expiring and { r = 0.95, g = 0.7, b = 0.15, a = 0.95 } or { r = 0.28, g = 0.72, b = 0.32, a = 0.95 }
  end
  stingUI.fill:SetStatusBarColor(color.r or 1, color.g or 1, color.b or 1, color.a or 1)
  if stingUI.time and hud.stingShowTime ~= false then
    if info.unknown or type(info.remaining) ~= "number" then
      stingUI.time:SetText("up")
    else
      stingUI.time:SetText(string.format("%.1f", info.remaining))
    end
  end
  stingUI.bar:SetAlpha(ghost and 0.45 or 1)
  stingUI.bar:Show()
end

function stingUI.preview(now)
  local left = (stingUI.previewUntil or 0) - now
  if left <= 0 then return nil end
  local duration = stingUI.previewDuration or 15
  local frac = left / duration
  if frac > 1 then frac = 1 end
  return {
    remaining = left,
    duration = duration,
    fraction = frac,
    expiring = left <= (stingUI.previewRefresh or 2),
    unknown = false,
  }
end

function stingUI.refresh(now)
  if not stingUI.bar then return end
  if db().showStingBar == false then
    stingUI.hide()
    return
  end
  local s = State and State.Peek and State.Peek() or (State and State.Get and State.Get())
  if ns.isWarrior or (s and s.fury) then
    stingUI.hide()
    return
  end
  local info
  if previewEnabled() and s and not s.inCombat and not s.hasHostileTarget then
    info = stingUI.preview(now)
  else
    local Priority = ns.Priority
    if Priority and Priority.stingDurationBar then
      info = Priority.stingDurationBar(s, now)
    end
  end
  if info then
    stingUI.paint(info, false)
    return
  end
  -- Unlocked with nothing ticking: keep a dim sample so the bar can be dragged.
  if db().stingLocked == false then
    stingUI.paint({
      remaining = 15,
      duration = 15,
      fraction = 1,
      expiring = false,
      unknown = false,
    }, true)
    return
  end
  stingUI.hide()
end

local function hideNextAction()
  if nextFrame then nextFrame:Hide() end
end

--- Large single icon near the character: the spell to press now.
-- Separate from the plan HUD. Off until the options checkbox turns it on.
local function updateNextAction(key, ready, readyAt, now, outOfRange, expiring, expiresIn, state, label)
  if not nextFrame or not nextIconEnabled() then
    hideNextAction()
    return
  end
  if not key then
    if nextBtn then setIcon(nextBtn, nil) end
    if nextLabel then nextLabel:Hide() end
    if unlocked then
      nextFrame:Show()
    else
      nextFrame:Hide()
    end
    return
  end
  nextFrame:Show()
  setIcon(nextBtn, key, ready, readyAt, now, outOfRange, expiring, expiresIn, state)
  pcall(applyIconChrome, nextBtn)
  if nextLabel then
    local text = label or (Data.SPELL_NAMES and Data.SPELL_NAMES[key])
    if text and text ~= "" then
      nextLabel:SetText(text)
      nextLabel:Show()
    else
      nextLabel:Hide()
    end
  end
end

local function applyNextActionMouse()
  if not nextFrame then return end
  nextFrame:EnableMouse(unlocked)
  if unlocked then
    nextFrame:RegisterForDrag("LeftButton")
  end
end

local function layoutCooldownRow(n)
  if not root or not cdBtns then return end
  local step = CD_SIZE + CD_GAP
  local start = n > 0 and -((n - 1) * step) / 2 or 0
  for i = 1, #cdBtns do
    local btn = cdBtns[i]
    btn:ClearAllPoints()
    if i <= n then
      btn:SetPoint("BOTTOM", root, "TOP", start + (i - 1) * step, 4)
    end
  end
end

local function setCooldownIcon(btn, info, now)
  if not info or not info.key then
    clearSwipe(btn)
    clearWashes(btn)
    setHotkey(btn, nil)
    btn:Hide()
    return
  end
  btn:Show()
  if btn._texKey ~= info.key then
    btn.tex:SetTexture(iconTexture(info.key))
    btn._texKey = info.key
  end
  setHotkey(btn, info.key)
  -- Green wash: Raptor Strike is queued and goes off on the next swing.
  if not btn.queuedWash then
    btn.queuedWash = btn:CreateTexture(nil, "OVERLAY")
    btn.queuedWash:SetAllPoints()
    btn.queuedWash:SetColorTexture(0.2, 0.9, 0.3, 0.45)
    applyIconChrome(btn)
  end
  btn.queuedWash:Hide()
  local oom = spellIsOom(info.key)
  if info.outOfRange and info.ready then
    btn.dim:Hide()
    btn.tex:SetDesaturated(true)
    clearSwipe(btn)
    setWashes(btn, true, false)
  elseif info.queued then
    btn.dim:Hide()
    btn.tex:SetDesaturated(false)
    clearSwipe(btn)
    clearWashes(btn)
    btn.queuedWash:Show()
  elseif oom then
    btn.dim:Hide()
    btn.tex:SetDesaturated(true)
    clearSwipe(btn)
    setWashes(btn, false, true)
  elseif info.ready then
    btn.dim:Hide()
    btn.tex:SetDesaturated(false)
    clearSwipe(btn)
    clearWashes(btn)
  else
    setCdWaitLook(btn, info.key, info.readyAt, now)
    if btn.rem and info.readyAt and ns.TestMode and ns.TestMode.FormatRemaining then
      local text = ns.TestMode.FormatRemaining(info.readyAt - now)
      if text and text ~= "" then
        btn.rem:SetText(text)
        btn.rem:Show()
      end
    end
  end
end

local function classActive()
  return ns.isHunter or ns.isWarrior
end

local function hostileTargetUp()
  if not UnitExists or not UnitExists("target") then return false end
  if UnitIsDead and UnitIsDead("target") then return false end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("target") then return false end
  if UnitCanAttack then
    local ok, can = pcall(UnitCanAttack, "player", "target")
    if ok and can == false then return false end
  end
  return true
end

local function shouldShow()
  if not classActive() then return false end
  if previewEnabled() then return true end
  local s = State and State.Peek and State.Peek()
  if s and s.inCombat then return true end
  if s and s.hasHostileTarget then return true end
  return hostileTargetUp()
end

local previewEpoch

local function previewTimings()
  local s = State and State.Peek and State.Peek()
  local t = s and s.timings
  if t and t.gcd then return t end
  return Data.DEFAULTS
end

local function previewPlan()
  local s = State and State.Peek and State.Peek()
  if s and s.fury then return "fury" end
  if s and s.melee then return "melee" end
  if s and s.spec == "mm" then return "mm" end
  return "bm"
end

local function previewCooldown(key, plan, t)
  if key == "arcane" then
    if plan == "mm" then return t.arcane_cd or 6 end
    return t.shared_cd or 6
  end
  if key == "hawk" then return t.shared_cd or 6 end
  if key == "aimed" then return t.aimed_cd or 6 end
  if key == "multi" then return t.multi_cd or 10 end
  if key == "sniper" then return t.sniper_cd or 15 end
  if key == "mongoose" then return t.mongoose_cd or 5 end
  if key == "strider_kick" then return t.strider_kick_cd or 10 end
  if key == "immolation_trap" then return t.immolation_trap_cd or 30 end
  if key == "raptor" then return t.raptor_cd or 6 end
  if key == "rapid_fire" then return t.rapid_fire_cd or 300 end
  if key == "elunes_light" then return t.elunes_light_cd or 180 end
  if key == "bloodthirst" then return t.bloodthirst_cd or 6 end
  if key == "whirlwind" then return t.whirlwind_cd or 10 end
  if key == "death_wish" then return t.death_wish_cd or 180 end
  if key == "overpower" then return t.overpower_cd or 5 end
  if key == "spearing_strike" then return t.spearing_strike_cd or 15 end
  if key == "reckless_swings" then return t.reckless_swings_cd or 15 end
  if key == "bloodrage" then return t.bloodrage_cd or 60 end
  if key == "berserker_rage" then return t.berserker_rage_cd or 30 end
  return 0
end

local function previewCast(key, t, rapidUntil, at)
  local base
  if key == "aimed" then base = t.aimed_cast or 2 end
  if key == "sniper" then base = t.sniper_cast or 4 end
  if not base then return nil end
  if rapidUntil and rapidUntil > at then
    base = base / (1 + (t.rapid_fire_haste or 0.4))
  end
  return base
end

-- Replay the preview from its start so every tick sees the same ready times.
local function previewSnapshot(now)
  if not previewEpoch then previewEpoch = now end
  if now < previewEpoch then previewEpoch = now end
  local t = previewTimings()
  local plan = previewPlan()
  local gcd = t.gcd or 1.5
  local refresh = t.sting_refresh or 2
  local stingDur = t.sting_duration or 15
  local hawkLife = t.hawk_lifetime or 18
  local hawkMargin = t.hawk_margin or 1
  local hawkRefresh = t.hawk_refresh or 5.4

  local gcdUntil = previewEpoch
  local castUntil = previewEpoch
  local castingKey = nil
  local cdReady = {}
  local markUp = false
  local stingUntil = 0
  local hawkUntil = 0
  local inMelee = false
  local rapidUntil = 0
  local rapidReady = previewEpoch
  local rapidUsed = false
  local eluneReady = previewEpoch
  local eluneUsed = false
  local raptorReady = previewEpoch
  local raptorQueuedUntil = 0

  local function cdAt(key, at)
    return cdReady[key] or at
  end

  local function stingLeft(at)
    return stingUntil - at
  end

  local function pick(at, ignoreGcd)
    local free = ignoreGcd and at or math.max(at, gcdUntil, castUntil)
    if not ignoreGcd and free > at + 0.05 then return nil end
    if plan == "fury" then
      if not inMelee then return "walk_in" end
      if cdAt("sunder", at) <= at + 0.05 and (cdReady.sunderStacks or 0) < 5 then return "sunder" end
      if cdAt("death_wish", at) <= at + 0.05 then return "death_wish" end
      if cdAt("whirlwind", at) <= at + 0.05 then return "whirlwind" end
      if cdAt("bloodthirst", at) <= at + 0.05 then return "bloodthirst" end
      if cdAt("heroic_strike", at) <= at + 0.05 then return "heroic_strike" end
      if cdAt("reckless_swings", at) <= at + 0.05 then return "reckless_swings" end
      return "bloodrage"
    end
    if not markUp then return "mark" end
    local stingGone = stingUntil <= at + 0.05
    if plan == "melee" then
      if not inMelee then
        if stingGone and cdAt("sting", at) <= at + 0.05 then return "sting" end
        if cdAt("arcane", at) <= at + 0.05 then return "arcane" end
        if cdAt("multi", at) <= at + 0.05 then return "multi" end
        return "walk_in"
      end
      if stingGone then return "back_out" end
      if cdAt("immolation_trap", at) <= at + 0.05 then return "immolation_trap" end
      if cdAt("mongoose", at) <= at + 0.05 then return "mongoose" end
      if cdAt("strider_kick", at) <= at + 0.05 then return "strider_kick" end
      if hawkUntil <= at + hawkMargin and cdAt("hawk", at) <= at + 0.05 then return "hawk" end
      return "wing_clip"
    end
    if stingGone then return "sting" end
    if plan == "bm" then
      local hawkLeft = hawkUntil - at
      -- A hawk under 5.4s is shown, and shots wait, so the refresh is not clipped.
      if hawkUntil > at and hawkLeft < hawkRefresh then
        if hawkLeft <= hawkMargin and cdAt("hawk", at) <= at + 0.05 then return "hawk" end
        return nil
      end
      if hawkUntil <= at + hawkMargin and cdAt("hawk", at) <= at + 0.05 then return "hawk" end
      if cdAt("arcane", at) <= at + 0.05 then return "arcane" end
    else
      if cdAt("arcane", at) <= at + 0.05 then return "arcane" end
    end
    if cdAt("aimed", at) <= at + 0.05 then return "aimed" end
    if plan == "mm" and cdAt("sniper", at) <= at + 0.05 then return "sniper" end
    return nil
  end

  local function press(key, at)
    local cast = previewCast(key, t, rapidUntil, at)
    if cast then
      castingKey = key
      castUntil = at + cast
      gcdUntil = at + gcd
    else
      castingKey = nil
      castUntil = at
      gcdUntil = at + gcd
    end
    local cd = previewCooldown(key, plan, t)
    if key == "aimed" or key == "multi" then
      cdReady.aimed = at + (t.aimed_cd or 6)
      cdReady.multi = at + (t.multi_cd or 10)
    elseif key == "arcane" or (key == "hawk" and plan == "bm") then
      local shared = previewCooldown(key, plan, t)
      cdReady.arcane = at + shared
      if plan == "bm" then cdReady.hawk = at + shared end
    elseif cd > 0 then
      cdReady[key] = at + cd
    end
    if key == "mark" then markUp = true end
    if key == "sting" then stingUntil = at + stingDur end
    if key == "hawk" then hawkUntil = at + hawkLife end
    if key == "walk_in" then inMelee = true end
    if key == "back_out" then inMelee = false end
    if key == "sunder" then
      cdReady.sunderStacks = math.min(5, (cdReady.sunderStacks or 0) + 1)
      cdReady.sunder = at + 1.5
    end
    if key == "heroic_strike" then
      cdReady.heroic_strike = at + 1.5
    end
    if key == "bloodrage" or key == "berserker_rage" or key == "reckless_swings"
        or key == "death_wish" or key == "bloodthirst" or key == "whirlwind" then
      -- cooldown already stamped above when cd > 0
    end
  end

  local guard = 0
  while guard < 600 do
    guard = guard + 1
    local at = math.max(gcdUntil, castUntil)
    if at > now + 0.001 then break end
    if not rapidUsed and at >= previewEpoch + 4 then
      rapidUsed = true
      rapidUntil = at + (t.rapid_fire_duration or 15)
      rapidReady = at + previewCooldown("rapid_fire", plan, t)
    end
    if not eluneUsed and at >= previewEpoch + 9 then
      eluneUsed = true
      eluneReady = at + previewCooldown("elunes_light", plan, t)
    end
    if plan == "melee" and raptorReady <= at then
      raptorQueuedUntil = at + 0.8
      raptorReady = at + previewCooldown("raptor", plan, t)
    end
    local key = pick(at, false)
    if key then
      press(key, at)
    else
      local wake = now + 1
      local function consider(when)
        if when and when > at + 0.001 and when < wake then wake = when end
      end
      consider(cdReady.arcane)
      consider(cdReady.aimed)
      consider(cdReady.sniper)
      consider(cdReady.hawk)
      consider(cdReady.multi)
      consider(cdReady.mongoose)
      consider(cdReady.strider_kick)
      consider(cdReady.immolation_trap)
      if stingUntil > at then consider(stingUntil) end
      if hawkUntil > at then consider(hawkUntil - hawkMargin) end
      if wake > now then break end
      gcdUntil = wake
      castUntil = math.min(castUntil, wake)
    end
  end

  local freeAt = math.max(gcdUntil, castUntil)
  local evalAt = now
  if castingKey and castUntil > now then
    evalAt = castUntil
  end
  local key = pick(evalAt, castingKey ~= nil and castUntil > now)
  if not key then
    -- Nothing is ready: show the soonest shot, including its cooldown sweep.
    local best, bestAt = nil, nil
    local order
    if plan == "fury" then
      order = inMelee and { "sunder", "death_wish", "whirlwind", "bloodthirst", "heroic_strike", "reckless_swings", "bloodrage" }
        or { "walk_in" }
    elseif plan == "melee" then
      order = inMelee and { "immolation_trap", "mongoose", "strider_kick", "hawk", "wing_clip" }
        or { "sting", "arcane", "multi", "walk_in" }
    elseif plan == "mm" then
      order = { "sting", "arcane", "aimed", "sniper" }
    else
      order = { "sting", "hawk", "arcane", "aimed" }
    end
    for i = 1, #order do
      local cand = order[i]
      local when = math.max(freeAt, cdAt(cand, evalAt))
      if cand == "sting" and stingUntil > evalAt then when = math.max(when, stingUntil) end
      if cand == "hawk" and hawkUntil > evalAt + hawkMargin then
        when = math.max(when, hawkUntil - hawkMargin)
      end
      if plan == "bm" and (cand == "arcane" or cand == "aimed") and hawkUntil > evalAt and (hawkUntil - evalAt) < hawkRefresh then
        when = math.max(when, hawkUntil - hawkMargin)
      end
      if not bestAt or when < bestAt - 0.001 then
        best, bestAt = cand, when
      end
    end
    key = best
  end

  local readyAt = math.max(freeAt, cdAt(key, now))
  if key == "aimed" or key == "multi" then
    readyAt = math.max(freeAt, cdAt("aimed", now), cdAt("multi", now))
  end
  local expiring = false
  local expiresIn = nil
  local left = stingLeft(now)
  if key == "sting" and left > 0 and left <= refresh then
    expiring = true
    expiresIn = left
    readyAt = now
  elseif plan == "bm" then
    local hawkLeft = hawkUntil - now
    if key == "hawk" and hawkLeft > hawkMargin and hawkLeft < hawkRefresh then
      expiring = true
      expiresIn = hawkLeft - hawkMargin
      readyAt = now
    end
  end
  local ready = (not expiring) and readyAt <= now + 0.05 and not (castingKey and castUntil > now)
  if castingKey and castUntil > now and readyAt <= castUntil + 0.05 and not expiring then
    ready = true
    readyAt = now
  end

  local queue = {}
  local qGcd, qCast = gcdUntil, castUntil
  local qCd, qMark, qSting, qHawk, qMelee = {}, markUp, stingUntil, hawkUntil, inMelee
  for k, v in pairs(cdReady) do qCd[k] = v end
  for _ = 1, 2 do
    local at = math.max(qGcd, qCast, now)
    -- Use the same priority, advanced by the presses already chosen.
    local saved = { gcdUntil, castUntil, cdReady, markUp, stingUntil, hawkUntil, inMelee }
    gcdUntil, castUntil, cdReady = qGcd, qCast, qCd
    markUp, stingUntil, hawkUntil, inMelee = qMark, qSting, qHawk, qMelee
    local nextKey = pick(at, false) or pick(math.max(at, cdAt("aimed", at), cdAt("arcane", at)), true)
    if nextKey then
      queue[#queue + 1] = nextKey
      press(nextKey, at)
    end
    qGcd, qCast, qCd = gcdUntil, castUntil, cdReady
    qMark, qSting, qHawk, qMelee = markUp, stingUntil, hawkUntil, inMelee
    gcdUntil, castUntil, cdReady = saved[1], saved[2], saved[3]
    markUp, stingUntil, hawkUntil, inMelee = saved[4], saved[5], saved[6], saved[7]
  end

  local cds = {}
  if plan == "melee" then
    cds[#cds + 1] = {
      key = "raptor",
      ready = raptorReady <= now + 0.05,
      queued = raptorQueuedUntil > now,
      readyAt = raptorReady,
    }
  end
  cds[#cds + 1] = { key = "rapid_fire", ready = rapidReady <= now + 0.05, readyAt = rapidReady }
  cds[#cds + 1] = { key = "elunes_light", ready = eluneReady <= now + 0.05, readyAt = eluneReady }

  stingUI.previewUntil = stingUntil
  stingUI.previewDuration = stingDur
  stingUI.previewRefresh = refresh

  return {
    main = key or "aimed",
    ready = ready and true or false,
    readyAt = readyAt,
    expiring = expiring,
    expiresIn = expiresIn,
    queue = queue,
    cds = cds,
    label = MOVE_LABEL[key],
    stingLeft = stingLeft(now),
  }
end

local function previewPlaceholders(now)
  local beat = previewSnapshot(now)
  setIcon(mainBtn, beat.main, beat.ready, beat.readyAt, now, false, beat.expiring, beat.expiresIn, nil)
  for i = 1, 2 do
    setQueueIcon(queueBtns[i], beat.queue[i], false, false, nil, nil, now)
  end
  if prepullText then
    prepullText:SetText(beat.label or "PREVIEW")
    prepullText:Show()
  end
  local cds = beat.cds or {}
  if #cds ~= cdShown then
    layoutCooldownRow(#cds)
    cdShown = #cds
  end
  for i = 1, #cdBtns do
    setCooldownIcon(cdBtns[i], cds[i], now)
  end
  updateNextAction(beat.main, beat.ready, beat.readyAt, now, false, beat.expiring, beat.expiresIn, nil, beat.label or "Preview")
  if rangeText then rangeText:Hide() end
  if stingOffText then stingOffText:Hide() end
  stingUI.refresh(now)
end

local function auraNameOrIdMatches(aura, nameKey, idSet)
  if not aura then return false end
  local spellId = aura.spellId or aura.spellID
  if spellId and idSet and idSet[spellId] then return true end
  local name = aura.name
  if type(name) == "string" and Data.NameMatches(name, nameKey) then return true end
  return false
end

local function playerHasAspectHawk(s)
  -- State.Get() already refreshed from auras/casts; trust that flag.
  return not not s.aspectHawkActive
end

local function targetHasMark(s)
  -- Read straight off the target when possible (State.markOnTarget).
  if s.markOnTarget ~= nil then return s.markOnTarget end
  local guid = s.targetGUID
  if guid and s.debuffs[guid] and s.debuffs[guid][Data.SPELLS.MARK] then
    local exp = s.debuffs[guid][Data.SPELLS.MARK]
    if exp and exp > GetTime() then return true end
  end
  if not C_UnitAuras or not C_UnitAuras.GetDebuffDataByIndex then return false end
  for i = 1, 40 do
    local ok, aura = pcall(C_UnitAuras.GetDebuffDataByIndex, "target", i)
    if not ok or not aura then break end
    if auraNameOrIdMatches(aura, Data.SPELLS.MARK, { [Data.SPELL_IDS.mark] = true }) then
      return true
    end
  end
  return false
end

local function playerHasTrueshot(s)
  return not not s.trueshotActive
end

local function furyPrepullHint(s)
  -- wowsims Forever Fury pre-pull: Berserker Rage, Bloodrage, Battle Shout,
  -- Reckless Swings, then Charge (Battle) or Intercept (Berserker).
  local now = GetTime and GetTime() or 0
  local cdm = s.cdm or {}
  if s.hasBerserkerRage ~= false then
    local ready = true
    if s.lastCast and s.lastCast[Data.SPELLS.BERSERKER_RAGE] then
      local cd = (s.timings and s.timings.berserker_rage_cd) or 30
      ready = (s.lastCast[Data.SPELLS.BERSERKER_RAGE] + cd) <= now + 0.05
    end
    if ready and cdm[Data.SPELLS.BERSERKER_RAGE] ~= true then
      return Data.SPELLS.BERSERKER_RAGE
    end
  end
  if s.hasBloodrage ~= false then
    local ready = true
    if s.lastCast and s.lastCast[Data.SPELLS.BLOODRAGE] then
      local cd = (s.timings and s.timings.bloodrage_cd) or 60
      ready = (s.lastCast[Data.SPELLS.BLOODRAGE] + cd) <= now + 0.05
    end
    if ready then return Data.SPELLS.BLOODRAGE end
  end
  if s.hasBattleShout ~= false then
    local up = s.battleShoutActive == true or cdm[Data.SPELLS.BATTLE_SHOUT] == true
    if not up then return Data.SPELLS.BATTLE_SHOUT end
  end
  if s.hasRecklessSwings ~= false then
    local ready = true
    if s.lastCast and s.lastCast[Data.SPELLS.RECKLESS_SWINGS] then
      local cd = (s.timings and s.timings.reckless_swings_cd) or 15
      ready = (s.lastCast[Data.SPELLS.RECKLESS_SWINGS] + cd) <= now + 0.05
    end
    if ready then return Data.SPELLS.RECKLESS_SWINGS end
  end
  if s.stance == "battle" and s.hasCharge ~= false then
    return Data.SPELLS.CHARGE
  end
  if s.hasIntercept ~= false then
    return Data.SPELLS.INTERCEPT
  end
  if s.hasCharge ~= false then
    return Data.SPELLS.CHARGE
  end
  return nil
end

local function prepullHint(s)
  if not s or s.inCombat or not s.hasHostileTarget then return nil end
  if s.fury then
    return furyPrepullHint(s)
  end
  if s.melee then
    -- Survival melee pre-pull: Hunter's Mark, then Aspect of the Beast.
    if not targetHasMark(s) then
      return Data.SPELLS.MARK
    end
    if s.hasAspectBeast ~= false and s.aspectBeastActive == false then
      return Data.SPELLS.ASPECT_BEAST
    end
    return nil
  end
  if not playerHasAspectHawk(s) then
    return Data.SPELLS.ASPECT_HAWK
  end
  if s.hasTrueshot ~= false and not playerHasTrueshot(s) then
    return Data.SPELLS.TRUESHOT
  end
  if not targetHasMark(s) then
    return Data.SPELLS.MARK
  end
  return nil
end

local function paintHighlights(trackKey)
  local sig = tostring(pressKey) .. "\0" .. tostring(nextKey) .. "\0" .. tostring(trackKey)
  if sig == lastHighlightSig then return end
  lastHighlightSig = sig
  lastTrackKey = trackKey
  updateTrackBorders(trackKey)
end

function HUD.Refresh()
  if not root then return end
  if not shouldShow() then
    root:Hide()
    stingUI.refresh(GetTime())
    hideNextAction()
    pressKey = nil
    nextKey = nil
    lastHighlightSig = nil
    hideTracking()
    return
  end
  local showHud = hudEnabled()
  if showHud then
    root:Show()
  else
    root:Hide()
  end

  local now = GetTime()
  -- One sync for this tick (Evaluate). Avoid a second State.Get.
  local needQueue = showHud and 2 or (highlightsEnabled() and 1 or 0)
  local sug, queue, cds = State.Evaluate(now, needQueue)
  local s = State.Peek and State.Peek() or State.Get()
  local Priority = ns.Priority

  if previewEnabled() and not s.inCombat and not s.hasHostileTarget then
    pressKey = nil
    nextKey = nil
    lastHighlightSig = nil
    hideTracking()
    if showHud then
      previewPlaceholders(now)
    else
      previewSnapshot(now)
      stingUI.refresh(now)
      local beat = previewSnapshot(now)
      updateNextAction(beat.main, beat.ready, beat.readyAt, now, false, beat.expiring, beat.expiresIn, nil, beat.label or "Preview")
    end
    return
  end

  -- Pre-pull overrides main icon when out of combat.
  local pre = prepullHint(s)
  -- Action-bar rings: press (current) and next (queue). Waiting/amber HUD
  -- washes stay on the HUD icons; the spell shown during a cast is unmarked.
  pressKey = nil
  nextKey = nil
  if pre then
    if not spellOutOfRange(s, pre) then pressKey = pre end
  elseif sug and sug.ready and not sug.expiring and not sug.outOfRange and not sug.duringCast
      and not MOVE_LABEL[sug.key] then
    pressKey = sug.key
  end
  if pre then
    local preOor = spellOutOfRange(s, pre)
    setIcon(mainBtn, pre, not preOor, now, now, preOor)
    if prepullText then
      prepullText:SetText(Data.SPELL_NAMES[pre] or pre)
      prepullText:Show()
    end
    -- Queue should be what comes *after* the pre-pull press, not Mark three times.
    local sim = Priority.copyTable(s)
    if pre == Data.SPELLS.ASPECT_HAWK then
      sim.aspectHawkActive = true
    elseif pre == Data.SPELLS.ASPECT_BEAST then
      sim.aspectBeastActive = true
    elseif pre == Data.SPELLS.TRUESHOT then
      sim.trueshotActive = true
    else
      Priority.applyCast(sim, pre, now, now)
    end
    if needQueue > 0 then
      queue = Priority.queue(sim, now + (sim.timings and sim.timings.gcd or 1.5), needQueue)
    end
    nextKey = queue and queue[1] and queue[1].key
    if showHud then
      for i = 1, 2 do
        local q = queue and queue[i]
        setQueueIcon(queueBtns[i], q and q.key, q and q.outOfRange, q and q.expiring, q and q.expiresIn, s, now)
      end
      updateRangeLabel(s, { outOfRange = preOor })
    end
    updateNextAction(pre, not preOor, now, now, preOor, false, nil, s, Data.SPELL_NAMES[pre])
  else
    local moveLabel = sug and MOVE_LABEL[sug.key]
    if prepullText then
      if moveLabel then
        prepullText:SetText(moveLabel)
        prepullText:Show()
      else
        prepullText:Hide()
      end
    end
    if showHud then
      if sug then
        setIcon(mainBtn, sug.key, sug.ready, sug.readyAt, now, sug.outOfRange, sug.expiring, sug.expiresIn, s)
      else
        clearWashes(mainBtn)
        mainBtn:Hide()
      end
      nextKey = queue and queue[2] and queue[2].key
      for i = 1, 2 do
        local q = queue and queue[i + 1]
        setQueueIcon(queueBtns[i], q and q.key, q and q.outOfRange, q and q.expiring, q and q.expiresIn, s, now)
      end
      updateRangeLabel(s, sug)
    else
      nextKey = queue and queue[2] and queue[2].key
    end
    if sug then
      updateNextAction(sug.key, sug.ready, sug.readyAt, now, sug.outOfRange, sug.expiring, sug.expiresIn, s, moveLabel)
    else
      updateNextAction(nil)
    end
  end

  if showHud then
    local shown = cds and #cds or 0
    if shown ~= cdShown then
      layoutCooldownRow(shown)
      cdShown = shown
    end
    for i = 1, #cdBtns do
      setCooldownIcon(cdBtns[i], cds and cds[i], now)
    end
    updateStingOffHint(s)
  end
  stingUI.refresh(now)

  local trackKey, secretSnap = nil, nil
  if now - lastTrackPollAt >= TRACK_POLL_INTERVAL or lastHighlightSig == nil then
    lastTrackPollAt = now
    trackKey, secretSnap = updateTracking(s.spec)
    if secretSnap then
      -- Secret creature type needs a fresh bar scan; bypass highlight cache.
      lastHighlightSig = nil
      lastTrackKey = nil
      applySecretMarks(secretSnap)
    else
      paintHighlights(trackKey)
    end
  elseif highlightsEnabled() then
    -- Press/next may have changed between track polls; reuse last track key.
    paintHighlights(lastTrackKey)
  end
end

function HUD.SetLocked(lock)
  unlocked = not lock
  local d = db()
  d.locked = lock
  if root then
    root:EnableMouse(unlocked)
    if unlocked then
      root:RegisterForDrag("LeftButton")
    end
  end
  applyNextActionMouse()
  HUD.Refresh()
end

function HUD.SetTrackLocked(lock)
  trackUnlocked = not lock
  db().trackLocked = lock and true or false
  applyTrackMouse()
  HUD.Refresh()
end

function HUD.TrackLocked()
  return not trackUnlocked
end

function HUD.SetScale(scale)
  scale = clampScale(scale)
  db().scale = scale
  if root then root:SetScale(scale) end
end

function HUD.SetNextScale(scale)
  scale = clampScale(scale)
  db().nextScale = scale
  if nextFrame then nextFrame:SetScale(scale) end
end

function HUD.SetTrackScale(scale)
  scale = clampScale(scale)
  db().trackScale = scale
  if trackBox then trackBox:SetScale(scale) end
end

function HUD.SetShowTrack(on)
  db().showTrack = on and true or false
  HUD.Refresh()
end

function HUD.TrackShown()
  return trackEnabled()
end

function HUD.SetShowHighlights(on)
  db().showHighlights = on and true or false
  HUD.Refresh()
end

function HUD.HighlightsShown()
  return highlightsEnabled()
end

function HUD.SetShowNextIcon(on)
  db().showNextIcon = on and true or false
  HUD.Refresh()
end

function HUD.SetNextCdNumber(on)
  db().nextCdNumber = on and true or false
  if nextBtn then
    if on then
      updateIconCdNumber(nextBtn, GetTime())
    elseif nextBtn._cdNumber and nextBtn.rem then
      nextBtn.rem:SetText("")
      nextBtn.rem:Hide()
      nextBtn._cdNumber = nil
    end
  end
end

function HUD.NextCdNumberShown()
  return nextCdNumberEnabled()
end

function HUD.SetHudCdNumber(on)
  db().hudCdNumber = on and true or false
  local now = GetTime()
  local function refresh(btn)
    if not btn then return end
    if on then
      updateIconCdNumber(btn, now)
    elseif btn._cdNumber and btn.rem then
      btn.rem:SetText("")
      btn.rem:Hide()
      btn._cdNumber = nil
      placeRem(btn)
    end
  end
  refresh(mainBtn)
  if queueBtns then
    refresh(queueBtns[1])
    refresh(queueBtns[2])
  end
end

function HUD.HudCdNumberShown()
  return db().hudCdNumber ~= false
end

function HUD.SetShowHud(on)
  db().showHud = on and true or false
  HUD.Refresh()
end

function HUD.SetShowStingBar(on)
  db().showStingBar = on and true or false
  HUD.Refresh()
end

function HUD.StingBarShown()
  return db().showStingBar ~= false
end

function HUD.SetStingLocked(lock)
  db().stingLocked = lock and true or false
  if stingUI.apply then stingUI.apply() end
  HUD.Refresh()
end

function HUD.StingLocked()
  return db().stingLocked ~= false
end

function HUD.SetStingScale(scale)
  db().stingScale = clampScale(scale)
  if stingUI.bar then stingUI.bar:SetScale(db().stingScale) end
end

function HUD.GetStingChrome(field)
  local hud = db()
  if field == "skin" then return pick(hud.stingSkin, SKINS, "flat") end
  if field == "barBorder" then return pick(hud.stingBarBorder, BAR_BORDERS, "none") end
  if field == "font" then return pick(hud.stingFont, FONTS, "game") end
  if field == "fontSize" then return clampFontSize(hud.stingFontSize, 12) end
  if field == "outline" then return pick(hud.stingOutline, OUTLINES, "game") end
  if field == "barColor" then return copyColor(hud.stingBarColor, { r = 0.28, g = 0.72, b = 0.32, a = 0.95 }) end
  if field == "refreshColor" then return copyColor(hud.stingRefreshColor, { r = 0.95, g = 0.7, b = 0.15, a = 0.95 }) end
  if field == "textColor" then return copyColor(hud.stingTextColor, { r = 1, g = 1, b = 1, a = 1 }) end
  if field == "bgColor" then return copyColor(hud.stingBgColor, { r = 0.05, g = 0.05, b = 0.05, a = 0.75 }) end
  if field == "showName" then return hud.stingShowName ~= false end
  if field == "showTime" then return hud.stingShowTime ~= false end
  return nil
end

function HUD.SetStingChrome(field, value)
  local hud = db()
  if field == "skin" then
    hud.stingSkin = pick(value, SKINS, "flat")
  elseif field == "barBorder" then
    hud.stingBarBorder = pick(value, BAR_BORDERS, "none")
  elseif field == "font" then
    hud.stingFont = pick(value, FONTS, "game")
  elseif field == "fontSize" then
    hud.stingFontSize = clampFontSize(value, 12)
  elseif field == "outline" then
    hud.stingOutline = pick(value, OUTLINES, "game")
  elseif field == "barColor" and type(value) == "table" then
    hud.stingBarColor = copyColor(value, { r = 0.28, g = 0.72, b = 0.32, a = 0.95 })
  elseif field == "refreshColor" and type(value) == "table" then
    hud.stingRefreshColor = copyColor(value, { r = 0.95, g = 0.7, b = 0.15, a = 0.95 })
  elseif field == "textColor" and type(value) == "table" then
    hud.stingTextColor = copyColor(value, { r = 1, g = 1, b = 1, a = 1 })
  elseif field == "bgColor" and type(value) == "table" then
    hud.stingBgColor = copyColor(value, { r = 0.05, g = 0.05, b = 0.05, a = 0.75 })
  elseif field == "showName" then
    hud.stingShowName = value and true or false
  elseif field == "showTime" then
    hud.stingShowTime = value and true or false
  end
  if stingUI.apply then stingUI.apply() end
  HUD.Refresh()
end

function HUD.HudShown()
  return hudEnabled()
end

function HUD.SetPreview(on)
  db().preview = on and true or false
  previewEpoch = nil
  HUD.Refresh()
end

function HUD.PreviewEnabled()
  return previewEnabled()
end

function HUD.GetIconChrome(kind, field)
  local hud = db()
  local prefix = chromePrefix(kind)
  if field == "border" then
    return normalizeBorderStyle(hud[prefix .. "BorderStyle"]) ~= "none"
  end
  if field == "style" then
    return normalizeBorderStyle(hud[prefix .. "BorderStyle"])
  end
  if field == "skin" then
    return pick(hud[prefix .. "Skin"], SKINS, "flat")
  end
  if field == "barBorder" then
    return pick(hud[prefix .. "BarBorder"], BAR_BORDERS, "none")
  end
  if field == "font" then
    return pick(hud[prefix .. "Font"], FONTS, "game")
  end
  if field == "fontSize" then
    return clampFontSize(hud[prefix .. "FontSize"], defaultFontSize(kind == "next" and "next" or "hud"))
  end
  if field == "outline" then
    return pick(hud[prefix .. "Outline"], OUTLINES, "game")
  end
  if field == "hotkey" then
    return hud[prefix .. "Hotkey"] ~= false
  end
  if field == "hotkeyPos" then
    local pos = hud[prefix .. "HotkeyPos"]
    if type(pos) == "string" and HOTKEY_POS[pos] then return pos end
    return "topright"
  end
  if field == "cdAnim" then
    if hud[prefix .. "CdAnim"] == "sweep" then return "sweep" end
    return "swipe"
  end
  if field == "cdNumber" then
    if kind == "hud" then return hud.hudCdNumber ~= false end
    return hud.nextCdNumber ~= false
  end
  if field == "cdFont" then
    return pick(hud.nextCdFont, FONTS, "game")
  end
  if field == "cdFontSize" then
    return clampCdFontSize(hud.nextCdFontSize, CD_FONT_SIZE_DEFAULT)
  end
  if field == "cdOutline" then
    return pick(hud.nextCdOutline, OUTLINES, "thick")
  end
  if field == "cdColor" then
    return copyColor(hud.nextCdColor, DEFAULT_CD_COLOR)
  end
  if field == "size" then
    return clampBorderSize(hud[prefix .. "BorderSize"])
  end
  if field == "color" then
    return copyColor(hud[prefix .. "BorderColor"], DEFAULT_ICON_BORDER)
  end
  return nil
end

function HUD.SetIconChrome(kind, field, value)
  local hud = db()
  local prefix = chromePrefix(kind)
  if field == "border" then
    hud[prefix .. "Border"] = value and true or false
    hud[prefix .. "BorderStyle"] = value and "pixel" or "none"
  elseif field == "style" then
    local style = normalizeBorderStyle(value)
    hud[prefix .. "BorderStyle"] = style
    hud[prefix .. "Border"] = style ~= "none"
  elseif field == "skin" then
    hud[prefix .. "Skin"] = pick(value, SKINS, "flat")
  elseif field == "barBorder" then
    hud[prefix .. "BarBorder"] = pick(value, BAR_BORDERS, "none")
  elseif field == "font" then
    hud[prefix .. "Font"] = pick(value, FONTS, "game")
  elseif field == "fontSize" then
    hud[prefix .. "FontSize"] = clampFontSize(value, defaultFontSize(kind))
  elseif field == "outline" then
    hud[prefix .. "Outline"] = pick(value, OUTLINES, "game")
  elseif field == "hotkey" then
    hud[prefix .. "Hotkey"] = value and true or false
  elseif field == "hotkeyPos" then
    hud[prefix .. "HotkeyPos"] = (type(value) == "string" and HOTKEY_POS[value]) and value or "topright"
  elseif field == "cdAnim" then
    hud[prefix .. "CdAnim"] = value == "sweep" and "sweep" or "swipe"
  elseif field == "cdNumber" then
    if kind == "hud" then
      HUD.SetHudCdNumber(value and true or false)
    else
      hud.nextCdNumber = value and true or false
      if nextBtn then
        if value then
          updateIconCdNumber(nextBtn, GetTime())
        elseif nextBtn._cdNumber and nextBtn.rem then
          nextBtn.rem:SetText("")
          nextBtn.rem:Hide()
          nextBtn._cdNumber = nil
        end
      end
    end
  elseif field == "cdFont" then
    hud.nextCdFont = pick(value, FONTS, "game")
  elseif field == "cdFontSize" then
    hud.nextCdFontSize = clampCdFontSize(value, CD_FONT_SIZE_DEFAULT)
  elseif field == "cdOutline" then
    hud.nextCdOutline = pick(value, OUTLINES, "thick")
  elseif field == "cdColor" and type(value) == "table" then
    hud.nextCdColor = copyColor(value, DEFAULT_CD_COLOR)
  elseif field == "size" then
    hud[prefix .. "BorderSize"] = clampBorderSize(value)
  elseif field == "color" and type(value) == "table" then
    hud[prefix .. "BorderColor"] = copyColor(value, DEFAULT_ICON_BORDER)
  end
  HUD.ApplyChrome()
end

function HUD.Reset()
  local d = db()
  d.point, d.relativePoint, d.x, d.y = "CENTER", "CENTER", 0, -180
  d.nextPoint, d.nextRelativePoint = "CENTER", "CENTER"
  d.nextX, d.nextY = NEXT_DEFAULT_X, NEXT_DEFAULT_Y
  d.trackPoint, d.trackRelativePoint = "CENTER", "CENTER"
  d.trackX, d.trackY = TRACK_DEFAULT_X, TRACK_DEFAULT_Y
  d.scale = 1
  d.nextScale = 1
  d.trackScale = 1
  d.stingPoint, d.stingRelativePoint, d.stingX, d.stingY = "CENTER", "CENTER", 0, -250
  d.stingScale = 1
  d.showStingBar = true
  d.stingLocked = true
  d.stingSkin = "flat"
  d.stingBarBorder = "none"
  d.stingFont = "game"
  d.stingFontSize = 12
  d.stingOutline = "game"
  d.stingShowName = true
  d.stingShowTime = true
  d.stingBarColor = { r = 0.28, g = 0.72, b = 0.32, a = 0.95 }
  d.stingRefreshColor = { r = 0.95, g = 0.7, b = 0.15, a = 0.95 }
  d.stingTextColor = { r = 1, g = 1, b = 1, a = 1 }
  d.stingBgColor = { r = 0.05, g = 0.05, b = 0.05, a = 0.75 }
  d.showTrack = true
  d.trackSkin = "flat"
  d.trackLocked = true
  d.locked = true
  if root then
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
    root:SetScale(1)
  end
  if nextFrame then
    nextFrame:ClearAllPoints()
    nextFrame:SetPoint("CENTER", UIParent, "CENTER", NEXT_DEFAULT_X, NEXT_DEFAULT_Y)
    nextFrame:SetScale(1)
  end
  if trackBox then
    trackBox:ClearAllPoints()
    trackBox:SetPoint("CENTER", UIParent, "CENTER", TRACK_DEFAULT_X, TRACK_DEFAULT_Y)
    trackBox:SetScale(1)
  end
  if stingUI.bar then
    stingUI.bar:ClearAllPoints()
    stingUI.bar:SetPoint("CENTER", UIParent, "CENTER", 0, -250)
    stingUI.bar:SetScale(1)
  end
  HUD.SetLocked(true)
  HUD.SetTrackLocked(true)
  HUD.SetStingLocked(true)
  if ns.StingList and ns.StingList.Reset then ns.StingList.Reset() end
  HUD.ApplyChrome()
  HUD.Refresh()
end

function HUD.Init()
  local d = db()
  unlocked = not d.locked

  root = CreateFrame("Frame", "RotatorHUD", UIParent)
  root:SetSize(180, 120)
  root:SetPoint(d.point or "CENTER", UIParent, d.relativePoint or "CENTER", d.x or 0, d.y or -180)
  root:SetScale(d.scale or 1)
  root:SetMovable(true)
  root:EnableMouse(unlocked)
  root:SetClampedToScreen(true)
  root:SetFrameStrata("MEDIUM")
  root:RegisterForDrag("LeftButton")
  root:SetScript("OnDragStart", function(self)
    if unlocked then self:StartMoving() end
  end)
  root:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint(1)
    local hud = db()
    hud.point, hud.relativePoint, hud.x, hud.y = point, rel, x, y
  end)

  -- Cooldown row: Raptor Strike (Survival melee), Rapid Fire and Elune's Light.
  cdBtns = {}
  cdShown = -1
  for i = 1, 4 do
    cdBtns[i] = makeIcon(root, CD_SIZE)
  end

  mainBtn = makeIcon(root, 64)
  mainBtn:SetPoint("LEFT", root, "LEFT", 0, 0)

  -- Own frame: Improved Tracking cue, independent of the plan HUD.
  buildTrackReminder()

  queueBtns = {}
  for i = 1, 2 do
    queueBtns[i] = makeIcon(root, 40)
    if i == 1 then
      queueBtns[i]:SetPoint("LEFT", mainBtn, "RIGHT", 10, 0)
    else
      queueBtns[i]:SetPoint("LEFT", queueBtns[1], "RIGHT", 8, 0)
    end
  end

  prepullText = root:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  prepullText:SetPoint("TOP", mainBtn, "BOTTOM", 0, -2)
  prepullText:Hide()

  -- Muted status under the main/queue cluster; sits below pre-pull / move labels.
  stingOffText = root:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  stingOffText:SetPoint("TOP", prepullText, "BOTTOM", 32, -2)
  stingOffText:SetJustifyH("CENTER")
  stingOffText:SetText("STING OFF")
  stingOffText:SetTextColor(0.72, 0.58, 0.32)
  stingOffText:Hide()

  -- Own frame: Serpent Sting duration bar, independent of the plan HUD.
  stingUI.bar = CreateFrame("Frame", "RotatorStingBar", UIParent)
  stingUI.bar:SetSize(180, 18)
  stingUI.bar:SetPoint(d.stingPoint, UIParent, d.stingRelativePoint, d.stingX, d.stingY)
  stingUI.bar:SetScale(clampScale(d.stingScale))
  stingUI.bar:SetMovable(true)
  stingUI.bar:SetClampedToScreen(true)
  stingUI.bar:SetFrameStrata("MEDIUM")
  stingUI.bar:RegisterForDrag("LeftButton")
  stingUI.bar:SetScript("OnDragStart", function(self)
    if db().stingLocked == false then self:StartMoving() end
  end)
  stingUI.bar:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint(1)
    local hud = db()
    hud.stingPoint, hud.stingRelativePoint, hud.stingX, hud.stingY = point, rel, x, y
  end)
  stingUI.fill = CreateFrame("StatusBar", nil, stingUI.bar)
  stingUI.fill:SetAllPoints()
  stingUI.bg = stingUI.fill:CreateTexture(nil, "BACKGROUND")
  stingUI.bg:SetAllPoints()
  stingUI.bg:SetColorTexture(0.05, 0.05, 0.05, 0.75)
  stingUI.fill:SetMinMaxValues(0, 1)
  stingUI.fill:SetValue(1)
  stingUI.fill:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
  stingUI.fill:SetStatusBarColor(0.28, 0.72, 0.32, 0.95)
  silence(stingUI.fill)
  local chromeTemplate = BackdropTemplateMixin and "BackdropTemplate" or nil
  local chromeOk, chrome = pcall(CreateFrame, "Frame", nil, stingUI.bar, chromeTemplate)
  if chromeOk and chrome then
    stingUI.chrome = chrome
    chrome:SetAllPoints()
    silence(chrome)
    stingUI.chromeBg = chrome:CreateTexture(nil, "BACKGROUND")
    stingUI.chromeBg:SetAllPoints()
    stingUI.chromeBg:Hide()
    chrome:Hide()
  end
  -- Child frames draw above the parent, so the fill would cover text on the bar.
  stingUI.text = CreateFrame("Frame", nil, stingUI.bar)
  stingUI.text:SetAllPoints()
  silence(stingUI.text)
  if stingUI.text.SetFrameLevel and stingUI.fill.GetFrameLevel then
    stingUI.text:SetFrameLevel(stingUI.fill:GetFrameLevel() + 1)
  end
  stingUI.edges = {}
  for i = 1, 4 do
    stingUI.edges[i] = stingUI.text:CreateTexture(nil, "OVERLAY")
    stingUI.edges[i]:SetColorTexture(0.85, 0.85, 0.85, 0.9)
    stingUI.edges[i]:Hide()
  end
  stingUI.name = stingUI.text:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  stingUI.name:SetPoint("LEFT", stingUI.bar, "LEFT", 4, 0)
  stingUI.name:SetText("Serpent Sting")
  stingUI.time = stingUI.text:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  stingUI.time:SetPoint("RIGHT", stingUI.bar, "RIGHT", -4, 0)
  stingUI.time:SetText("")
  stingUI.bar:Hide()
  stingUI.apply()

  rangeText = root:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  rangeText:SetPoint("BOTTOM", mainBtn, "TOP", 32, 8)
  rangeText:SetJustifyH("CENTER")
  rangeText:SetTextColor(0.95, 0.25, 0.2)
  rangeText:Hide()

  nextFrame = CreateFrame("Frame", "RotatorNextAction", UIParent)
  nextFrame:SetSize(NEXT_SIZE + 36, NEXT_SIZE + 54)
  nextFrame:SetClipsChildren(false)
  nextFrame:SetPoint(d.nextPoint, UIParent, d.nextRelativePoint, d.nextX, d.nextY)
  nextFrame:SetScale(clampScale(d.nextScale))
  nextFrame:SetMovable(true)
  nextFrame:SetClampedToScreen(true)
  nextFrame:SetFrameStrata("MEDIUM")
  nextFrame:RegisterForDrag("LeftButton")
  nextFrame:SetScript("OnDragStart", function(self)
    if unlocked then self:StartMoving() end
  end)
  nextFrame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint(1)
    local hud = db()
    hud.nextPoint, hud.nextRelativePoint, hud.nextX, hud.nextY = point, rel, x, y
  end)
  nextBtn = makeIcon(nextFrame, NEXT_SIZE, "next")
  nextBtn:SetClipsChildren(false)
  nextBtn:SetPoint("TOP", nextFrame, "TOP", 0, -18)
  if nextBtn.hotkey and nextBtn.hotkey.SetFontObject then
    pcall(nextBtn.hotkey.SetFontObject, nextBtn.hotkey, "NumberFontNormal")
  end
  nextLabel = nextFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nextLabel:SetPoint("TOP", nextBtn, "BOTTOM", 0, -2)
  nextLabel:SetJustifyH("CENTER")
  nextLabel:Hide()
  nextFrame:Hide()
  applyNextActionMouse()

  -- Light tick: swipe / CD number only. Heavy tick: evaluate + paint.
  local ticker = CreateFrame("Frame", nil, UIParent)
  local elapsed = 0
  local REFRESH_INTERVAL = 0.2
  ticker:SetScript("OnUpdate", function(_, dt)
    local now = GetTime()
    updateActiveSweeps(now)
    stingUI.refresh(now)
    elapsed = elapsed + dt
    if elapsed >= REFRESH_INTERVAL then
      elapsed = 0
      if root:IsShown() or nextFrame and nextFrame:IsShown() or shouldShow() then
        HUD.Refresh()
      end
    end
  end)

  HUD.SetLocked(d.locked ~= false)
  HUD.ApplyChrome()
  root:Hide()
  HUD.Refresh()
end
