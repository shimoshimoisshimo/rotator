local ADDON_NAME, ns = ...

ns.HUD = ns.HUD or {}
local HUD = ns.HUD
local Data = ns.Data
local State = ns.State
local Keybinds = ns.Keybinds

local root, mainBtn, queueBtns, cdBtns, rangeText, prepullText, stingOffText
local trackBox, trackRuler, trackCells
local nextFrame, nextBtn, nextLabel
local unlocked = false
local cdShown = -1
local CD_SIZE = 32
local CD_GAP = 8
local NEXT_SIZE = 88
local NEXT_DEFAULT_X = 0
local NEXT_DEFAULT_Y = 80

local RANGE_LABEL = {
  dead = "DEADZONE",
  far = "TOO FAR",
  melee = "MELEE",
}

local DEFAULT_PRESS_COLOR = { r = 0.25, g = 1, b = 0.4, a = 1 }
local DEFAULT_NEXT_COLOR = { r = 0.95, g = 0.7, b = 0.15, a = 1 }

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
  if type(hud.nextPoint) ~= "string" then hud.nextPoint = "CENTER" end
  if type(hud.nextRelativePoint) ~= "string" then hud.nextRelativePoint = "CENTER" end
  if type(hud.nextX) ~= "number" then hud.nextX = NEXT_DEFAULT_X end
  if type(hud.nextY) ~= "number" then hud.nextY = NEXT_DEFAULT_Y end
  return hud
end

local function nextIconEnabled()
  return db().showNextIcon == true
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

local function makeIcon(parent, size)
  local btn = CreateFrame("Frame", nil, parent)
  btn:SetSize(size, size)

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

  btn.rem = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  btn.rem:SetPoint("BOTTOM", btn, "BOTTOM", 0, 2)
  btn.rem:SetJustifyH("CENTER")
  btn.rem:SetTextColor(1, 0.85, 0.3)
  if btn.rem.SetShadowOffset then
    btn.rem:SetShadowOffset(1, -1)
  end
  btn.rem:Hide()

  btn:Hide()
  return btn
end

local function setHotkey(btn, key)
  if not btn.hotkey then return end
  local text = key and Keybinds and Keybinds.Get and Keybinds.Get(key)
  if text and text ~= "" then
    btn.hotkey:SetText(text)
    btn.hotkey:Show()
  else
    btn.hotkey:SetText("")
    btn.hotkey:Hide()
  end
end

local function clearSwipe(btn)
  if btn._cdReadyAt or btn._cdKey then
    if btn.cd.Clear then btn.cd:Clear() else btn.cd:SetCooldown(0, 0) end
    btn._cdKey = nil
    btn._cdReadyAt = nil
  end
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
    return
  end
  local left = readyAt - now
  btn.cd:SetCooldown(now, left)
  btn._cdKey = key
  btn._cdReadyAt = readyAt
end

local function clearWashes(btn)
  if btn.oor then btn.oor:Hide() end
  if btn.oom then btn.oom:Hide() end
  if btn.expiring then btn.expiring:Hide() end
  if btn.rem then
    btn.rem:SetText("")
    btn.rem:Hide()
  end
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
    btn.dim:Show()
    btn.tex:SetDesaturated(true)
    setSwipe(btn, key, readyAt, now)
    clearWashes(btn)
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
    btn.dim:Show()
    btn.tex:SetDesaturated(true)
    setSwipe(btn, key, readyAt, now)
    clearWashes(btn)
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

local function actionButtons()
  local now = GetTime and GetTime() or 0
  if #cachedButtons > 0 and (now - buttonsCachedAt) < 1 then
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
  if EnumerateFrames then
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
      bar:SetFrameStrata("HIGH")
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
    frame:SetFrameStrata("HIGH")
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
  paintPress(pressKey, labels)
  paintNext(nextKey)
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

local function buildTrackReminder(anchor)
  trackBox = CreateFrame("Frame", nil, root)
  trackBox:SetSize(TRACK_SIZE, TRACK_SIZE)
  trackBox:SetPoint("RIGHT", anchor, "LEFT", -12, 0)
  trackBox:SetClipsChildren(true)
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
    frame:SetFrameStrata("HIGH")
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
  paintPress(pressKey)
  paintNext(nextKey)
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

local function updateTracking(spec)
  if not trackBox or not ns.Tracking or not ns.Tracking.Poll then
    updateTrackBorders(nil)
    return
  end
  local snap = ns.Tracking.Poll(spec)
  if not snap.show then
    trackBox:Hide()
    updateTrackBorders(nil)
    return
  end
  local active = snap.tracked
  for typeId = 1, 7 do
    local cell = trackCells[typeId]
    local known = ns.Tracking.SpellIsKnown(cell.key)
    local visible = known and not (active and active[typeId])
    cell:SetAlpha(visible and 1 or 0)
    local text = visible and Keybinds and Keybinds.Get and Keybinds.Get(cell.key)
    if text and text ~= "" then
      cell.hotkey:SetText(text)
      cell.hotkey:Show()
    else
      cell.hotkey:Hide()
    end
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
    updateTrackBorders(key)
  else
    applySecretMarks(snap)
  end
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
    btn.dim:Show()
    btn.tex:SetDesaturated(true)
    setSwipe(btn, info.key, info.readyAt, now)
    clearWashes(btn)
    if btn.rem and info.readyAt and ns.TestMode and ns.TestMode.FormatRemaining then
      local text = ns.TestMode.FormatRemaining(info.readyAt - now)
      if text and text ~= "" then
        btn.rem:SetText(text)
        btn.rem:Show()
      end
    end
  end
end

local function shouldShow()
  if not ns.isHunter then return false end
  local s = State.Get()
  return s.inCombat or s.hasHostileTarget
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

local function prepullHint()
  local s = State.Get()
  if s.inCombat or not s.hasHostileTarget then return nil end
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

function HUD.Refresh()
  if not root then return end
  if not shouldShow() then
    root:Hide()
    hideNextAction()
    pressKey = nil
    nextKey = nil
    updateTrackBorders(nil)
    return
  end
  root:Show()

  local now = GetTime()
  local s = State.Get()
  local sug, queue, cds = State.Evaluate(now)
  local Priority = ns.Priority

  -- Pre-pull overrides main icon when out of combat.
  local pre = prepullHint()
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
    queue = Priority.queue(sim, now + (sim.timings and sim.timings.gcd or 1.5), 2)
    nextKey = queue and queue[1] and queue[1].key
    for i = 1, 2 do
      local q = queue and queue[i]
      setQueueIcon(queueBtns[i], q and q.key, q and q.outOfRange, q and q.expiring, q and q.expiresIn, s, now)
    end
    updateRangeLabel(s, { outOfRange = preOor })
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
    if sug then
      setIcon(mainBtn, sug.key, sug.ready, sug.readyAt, now, sug.outOfRange, sug.expiring, sug.expiresIn, s)
      updateNextAction(sug.key, sug.ready, sug.readyAt, now, sug.outOfRange, sug.expiring, sug.expiresIn, s, moveLabel)
    else
      clearWashes(mainBtn)
      mainBtn:Hide()
      updateNextAction(nil)
    end
    nextKey = queue and queue[2] and queue[2].key
    for i = 1, 2 do
      local q = queue and queue[i + 1]
      setQueueIcon(queueBtns[i], q and q.key, q and q.outOfRange, q and q.expiring, q and q.expiresIn, s, now)
    end
    updateRangeLabel(s, sug)
  end

  local shown = cds and #cds or 0
  if shown ~= cdShown then
    layoutCooldownRow(shown)
    cdShown = shown
  end
  for i = 1, #cdBtns do
    setCooldownIcon(cdBtns[i], cds and cds[i], now)
  end

  updateStingOffHint(s)
  updateTracking(s.spec)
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
end

function HUD.SetScale(scale)
  scale = math.max(0.5, math.min(2.0, scale))
  db().scale = scale
  if root then root:SetScale(scale) end
  if nextFrame then nextFrame:SetScale(scale) end
end

function HUD.SetShowNextIcon(on)
  db().showNextIcon = on and true or false
  HUD.Refresh()
end

function HUD.Reset()
  local d = db()
  d.point, d.relativePoint, d.x, d.y = "CENTER", "CENTER", 0, -180
  d.nextPoint, d.nextRelativePoint = "CENTER", "CENTER"
  d.nextX, d.nextY = NEXT_DEFAULT_X, NEXT_DEFAULT_Y
  d.scale = 1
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
  HUD.SetLocked(true)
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

  -- Sits left of the rotation so a mismatch doesn't look like the next press.
  buildTrackReminder(mainBtn)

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

  rangeText = root:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  rangeText:SetPoint("BOTTOM", mainBtn, "TOP", 32, 8)
  rangeText:SetJustifyH("CENTER")
  rangeText:SetTextColor(0.95, 0.25, 0.2)
  rangeText:Hide()

  nextFrame = CreateFrame("Frame", "RotatorNextAction", UIParent)
  nextFrame:SetSize(NEXT_SIZE, NEXT_SIZE + 18)
  nextFrame:SetPoint(d.nextPoint, UIParent, d.nextRelativePoint, d.nextX, d.nextY)
  nextFrame:SetScale(d.scale or 1)
  nextFrame:SetMovable(true)
  nextFrame:SetClampedToScreen(true)
  nextFrame:SetFrameStrata("HIGH")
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
  nextBtn = makeIcon(nextFrame, NEXT_SIZE)
  nextBtn:SetPoint("TOP", nextFrame, "TOP", 0, 0)
  if nextBtn.hotkey and nextBtn.hotkey.SetFontObject then
    pcall(nextBtn.hotkey.SetFontObject, nextBtn.hotkey, "NumberFontNormal")
  end
  nextLabel = nextFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nextLabel:SetPoint("TOP", nextBtn, "BOTTOM", 0, -2)
  nextLabel:SetJustifyH("CENTER")
  nextLabel:Hide()
  nextFrame:Hide()
  applyNextActionMouse()

  local ticker = CreateFrame("Frame", nil, root)
  local elapsed = 0
  ticker:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed >= 0.1 then
      elapsed = 0
      if root:IsShown() or shouldShow() then
        HUD.Refresh()
      end
    end
  end)

  HUD.SetLocked(d.locked ~= false)
  root:Hide()
  HUD.Refresh()
end
