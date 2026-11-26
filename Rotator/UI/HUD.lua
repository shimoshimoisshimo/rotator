local ADDON_NAME, ns = ...

ns.HUD = ns.HUD or {}
local HUD = ns.HUD
local Data = ns.Data
local State = ns.State

local root, mainBtn, queueBtns, cdBtns, autoWarn, prepullText
local unlocked = false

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
  btn.cd:SetHideCountdownNumbers(false)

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

  btn:Hide()
  return btn
end

local function setIcon(btn, key, ready, readyAt, now)
  if not key then
    btn:Hide()
    return
  end
  btn:Show()
  btn.tex:SetTexture(iconTexture(key))
  if ready then
    btn.dim:Hide()
    btn.tex:SetDesaturated(false)
    if btn.cd.Clear then btn.cd:Clear() else btn.cd:SetCooldown(0, 0) end
  else
    btn.dim:Show()
    btn.tex:SetDesaturated(true)
    local left = math.max(0.1, (readyAt or now) - now)
    btn.cd:SetCooldown(GetTime(), left)
  end
end

local function setCooldownIcon(btn, info, now)
  if not info or not info.key then
    btn:Hide()
    return
  end
  btn:Show()
  btn.tex:SetTexture(iconTexture(info.key))
  if info.ready then
    btn.dim:Hide()
    btn.tex:SetDesaturated(false)
    if btn.cd.Clear then btn.cd:Clear() else btn.cd:SetCooldown(0, 0) end
  else
    btn.dim:Show()
    btn.tex:SetDesaturated(true)
    local left = math.max(0.1, (info.readyAt or now) - now)
    btn.cd:SetCooldown(GetTime(), left)
  end
end

local function shouldShow()
  if not ns.isHunter then return false end
  local s = State.Get()
  return s.inCombat or s.hasHostileTarget
end

local function prepullHint()
  local s = State.Get()
  if s.inCombat or not s.hasHostileTarget then return nil end
  -- Out of combat auras are readable.
  local needAspect, needMark = false, false
  if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, Data.SPELL_IDS.aspect_hawk)
    if ok and not aura then
      -- Also try by name scan if API differs.
      needAspect = true
    elseif not ok then
      needAspect = true
    end
  else
    needAspect = true
  end
  -- Prefer UnitBuff scan for Aspect.
  if UnitBuff then
    needAspect = true
    for i = 1, 40 do
      local name = UnitBuff("player", i)
      if not name then break end
      if Data.NameMatches(name, Data.SPELLS.ASPECT_HAWK) then
        needAspect = false
        break
      end
    end
  end
  -- Mark on target
  needMark = true
  if UnitDebuff then
    for i = 1, 40 do
      local name = UnitDebuff("target", i)
      if not name then break end
      if Data.NameMatches(name, Data.SPELLS.MARK) then
        needMark = false
        break
      end
    end
  elseif C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    -- Fallback: assume needs mark unless cast-tracked.
    local guid = s.targetGUID
    if guid and s.debuffs[guid] and s.debuffs[guid][Data.SPELLS.MARK] then
      needMark = false
    end
  end
  if needAspect then return Data.SPELLS.ASPECT_HAWK end
  if needMark then return Data.SPELLS.MARK end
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

  -- Pre-pull overrides main icon when out of combat.
  local pre = prepullHint()
  if pre then
    setIcon(mainBtn, pre, true, now, now)
    if prepullText then
      prepullText:SetText(Data.SPELL_NAMES[pre] or pre)
      prepullText:Show()
    end
  else
    if prepullText then prepullText:Hide() end
    if sug then
      setIcon(mainBtn, sug.key, sug.ready, sug.readyAt, now)
    else
      mainBtn:Hide()
    end
  end

  -- Queue icons: skip first (main), show next two.
  for i = 1, 2 do
    local q = queue and queue[i + 1]
    if q then
      setIcon(queueBtns[i], q.key, false, q.readyAt, now)
      queueBtns[i].dim:Show()
      queueBtns[i].tex:SetDesaturated(false)
      queueBtns[i].dim:SetColorTexture(0, 0, 0, 0.25)
    else
      queueBtns[i]:Hide()
    end
  end

  for i = 1, 2 do
    setCooldownIcon(cdBtns[i], cds and cds[i], now)
  end

  if autoWarn then
    if s.inCombat and s.hasHostileTarget and not s.autoShot then
      autoWarn:SetText("Auto Shot")
      autoWarn:Show()
    else
      autoWarn:Hide()
    end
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

  autoWarn = root:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  autoWarn:SetPoint("BOTTOM", mainBtn, "TOP", 20, 40)
  autoWarn:SetTextColor(1, 0.85, 0.2)
  autoWarn:Hide()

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
