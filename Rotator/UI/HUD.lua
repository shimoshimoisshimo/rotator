local ADDON_NAME, ns = ...

ns.HUD = ns.HUD or {}
local HUD = ns.HUD
local Data = ns.Data
local State = ns.State
local Keybinds = ns.Keybinds

local root, mainBtn, queueBtns, cdBtns, rangeText, prepullText
local unlocked = false

local RANGE_LABEL = {
  dead = "DEADZONE",
  far = "TOO FAR",
  melee = "MELEE",
}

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
  return RotatorDB.hud
end

local function iconTexture(key)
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
  local oom = spellIsOom(info.key)
  if oom then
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
    return
  end
  root:Show()

  local now = GetTime()
  local s = State.Get()
  local sug, queue, cds = State.Evaluate(now)
  local Priority = ns.Priority

  -- Pre-pull overrides main icon when out of combat.
  local pre = prepullHint()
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
    elseif pre == Data.SPELLS.TRUESHOT then
      sim.trueshotActive = true
    else
      Priority.applyCast(sim, pre, now, now)
    end
    queue = Priority.queue(sim, now + (sim.timings and sim.timings.gcd or 1.5), 2)
    for i = 1, 2 do
      local q = queue and queue[i]
      setQueueIcon(queueBtns[i], q and q.key, q and q.outOfRange, q and q.expiring, q and q.expiresIn, s, now)
    end
    updateRangeLabel(s, { outOfRange = preOor })
  else
    if prepullText then prepullText:Hide() end
    if sug then
      setIcon(mainBtn, sug.key, sug.ready, sug.readyAt, now, sug.outOfRange, sug.expiring, sug.expiresIn, s)
    else
      clearWashes(mainBtn)
      mainBtn:Hide()
    end
    for i = 1, 2 do
      local q = queue and queue[i + 1]
      setQueueIcon(queueBtns[i], q and q.key, q and q.outOfRange, q and q.expiring, q and q.expiresIn, s, now)
    end
    updateRangeLabel(s, sug)
  end

  for i = 1, 2 do
    setCooldownIcon(cdBtns[i], cds and cds[i], now)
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
end

function HUD.SetScale(scale)
  scale = math.max(0.5, math.min(2.0, scale))
  db().scale = scale
  if root then root:SetScale(scale) end
end

function HUD.Reset()
  local d = db()
  d.point, d.relativePoint, d.x, d.y = "CENTER", "CENTER", 0, -180
  d.scale = 1
  d.locked = true
  if root then
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
    root:SetScale(1)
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

  -- Cooldown row
  cdBtns = {}
  for i = 1, 2 do
    cdBtns[i] = makeIcon(root, 32)
    if i == 1 then
      cdBtns[i]:SetPoint("BOTTOM", root, "TOP", -20, 4)
    else
      cdBtns[i]:SetPoint("LEFT", cdBtns[1], "RIGHT", 8, 0)
    end
  end

  mainBtn = makeIcon(root, 64)
  mainBtn:SetPoint("LEFT", root, "LEFT", 0, 0)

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

  rangeText = root:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  rangeText:SetPoint("BOTTOM", mainBtn, "TOP", 32, 8)
  rangeText:SetJustifyH("CENTER")
  rangeText:SetTextColor(0.95, 0.25, 0.2)
  rangeText:Hide()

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
