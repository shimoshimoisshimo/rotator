local ADDON_NAME, ns = ...

-- Test bar that rebuilds Essential Cooldowns from alerts plus tooltip durations.
-- The viewer only says "went on cooldown" or "became ready". The number on each
-- icon is the learned duration counted down from that moment.

ns.TestMode = ns.TestMode or {}
local TestMode = ns.TestMode
local Data = ns.Data

local ICON = 40
local GAP = 6
local MAX_ICONS = 12
local VIEWER = "EssentialCooldownViewer"

local alerts = {}
local byKey = {}
local slots = {}
local cache = {}
local hooked = {}
local viewerHooked = false
local bar
local icons
local emptyText
local alertNames

local function isSecret(v)
  if issecretvalue then
    local ok, secret = pcall(issecretvalue, v)
    if ok and secret then return true end
  end
  return false
end

local function plainNumber(v)
  if isSecret(v) or type(v) ~= "number" then return nil end
  return v
end

function TestMode.Note(entry, alertName, now, duration)
  entry = entry or {}
  entry.at = now
  if alertName == "OnCooldown" then
    entry.state = "cooling"
    entry.startedAt = now
    entry.duration = duration
    if type(duration) == "number" then
      entry.readyAt = now + duration
    else
      entry.readyAt = nil
    end
  elseif alertName == "Available" or alertName == "ChargeGained" then
    entry.state = "ready"
    entry.readyAt = now
    entry.startedAt = nil
  end
  return entry
end

function TestMode.Remaining(entry, now)
  if not entry or entry.state == nil then return nil, "unknown" end
  if entry.state == "ready" then return 0, "ready" end
  if entry.state ~= "cooling" then return nil, "unknown" end
  if type(entry.readyAt) ~= "number" then return nil, "noduration" end
  local left = entry.readyAt - now
  if left <= 0.05 then return 0, "ready" end
  return left, "cooling"
end

function TestMode.FormatRemaining(seconds)
  if type(seconds) ~= "number" then return "?" end
  if seconds <= 0.05 then return "" end
  if seconds >= 60 then
    local m = math.floor(seconds / 60)
    local s = math.floor(seconds % 60)
    return string.format("%d:%02d", m, s)
  end
  if seconds >= 10 then
    return tostring(math.floor(seconds + 0.5))
  end
  local tenths = math.ceil(seconds * 10 - 0.001) / 10
  if tenths <= 0 then return "" end
  if tenths >= 10 then return "10" end
  return string.format("%.1f", tenths)
end

local function alertNameOf(event)
  if type(event) == "string" then return event end
  local n = plainNumber(event)
  if not n then return nil end
  if not alertNames then
    alertNames = {}
    local enum = Enum and Enum.CooldownViewerAlertEventType
    if type(enum) == "table" then
      for name, value in pairs(enum) do
        if type(name) == "string" and type(value) == "number" then
          alertNames[value] = name
        end
      end
    end
  end
  return alertNames[n]
end

local function durationFor(spellID)
  if not spellID then return nil end
  RotatorDB = RotatorDB or {}
  RotatorDB.learned = RotatorDB.learned or {}
  local learned = RotatorDB.learned
  local key = Data.KeyFromSpellID(spellID)
  if key and Data.COOLDOWN_FIELDS[key] then
    return Data.CooldownSeconds(spellID, learned)
  end
  local known = Data.CooldownSeconds(spellID, learned)
  if known then return known end
  if InCombatLockdown and InCombatLockdown() then return nil end
  if not (ns.State and ns.State.ReadSpellCooldown) then return nil end
  local n = ns.State.ReadSpellCooldown(spellID)
  if type(n) == "number" and n > 1.6 then
    learned.spells = learned.spells or {}
    learned.spells[spellID] = n
    return n
  end
  return nil
end

local trapByID = {}

local function isOtherTrap(spellID)
  if not spellID or not C_Spell or not C_Spell.GetSpellName then return false end
  local ok, name = pcall(C_Spell.GetSpellName, spellID)
  return ok and not isSecret(name) and Data.IsOtherTrapName(name)
end

local function forgetCooldownSlot(cid, oldSpellID)
  if oldSpellID then
    local oldKey = Data.KeyFromSpellID(oldSpellID)
    if oldKey then byKey[oldKey] = nil end
  end
  alerts[cid] = nil
end

local function publish(cid, spellID)
  local entry = alerts[cid]
  local key = spellID and Data.KeyFromSpellID(spellID)
  -- Freezing / Frost / Explosive Trap on Essential Cooldowns: kept by spell id
  -- so Immolation Trap can wait for them.
  if not key and type(entry) == "table" and type(entry.at) == "number" and isOtherTrap(spellID) then
    local readyAt = entry.readyAt
    if type(readyAt) ~= "number" then
      local learned = RotatorDB and RotatorDB.learned or {}
      local shared = learned.trap_shared_cd
      readyAt = entry.at + ((type(shared) == "number" and shared > 1.6) and shared
        or learned.immolation_trap_cd or Data.DEFAULTS.immolation_trap_cd)
    end
    trapByID[spellID] = { readyAt = readyAt, at = entry.at }
    return
  end
  if not key or not Data.COOLDOWN_FIELDS[key] or type(entry) ~= "table" then return end
  -- OnCooldown without a duration must not leave a prior Available in byKey;
  -- that made rotational shots look ready and blocked Sniper filler.
  if type(entry.readyAt) ~= "number" or type(entry.at) ~= "number" then
    if entry.state == "cooling" then byKey[key] = nil end
    return
  end
  byKey[key] = { readyAt = entry.readyAt, at = entry.at }
end

--- Spell key -> { readyAt, at } for alerts the HUD can trust. Empty until the first one.
function TestMode.Snapshot()
  local live = {}
  for i = 1, #slots do
    local spellID = slots[i] and slots[i].spellID
    local key = spellID and Data.KeyFromSpellID(spellID)
    if key and byKey[key] then live[key] = true end
  end
  local out = {}
  for key, alert in pairs(byKey) do
    if live[key] or #slots == 0 then
      out[key] = { readyAt = alert.readyAt, at = alert.at }
    else
      byKey[key] = nil
    end
  end
  return out
end

--- Other traps' Essential Cooldowns alerts: spell id -> { readyAt, at }.
function TestMode.TrapSnapshot()
  local out = {}
  for id, alert in pairs(trapByID) do
    out[id] = { readyAt = alert.readyAt, at = alert.at }
  end
  return out
end

function TestMode.OnAlert(frame, event)
  local cid = plainNumber(frame and frame.cooldownID)
  local name = alertNameOf(event)
  if cid == nil or not name then return end
  if name ~= "OnCooldown" and name ~= "Available" and name ~= "ChargeGained" then return end
  local slot = cache[cid]
  local spellID = slot and slot.spellID
  local duration = name == "OnCooldown" and durationFor(spellID) or nil
  local now = GetTime and GetTime() or 0
  alerts[cid] = TestMode.Note(alerts[cid], name, now, duration)
  publish(cid, spellID)
end

local function eachItem(viewer, fn)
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
  if viewer.GetChildren then
    local ok, children = pcall(function() return { viewer:GetChildren() } end)
    if ok and type(children) == "table" then
      for i = 1, #children do
        fn(children[i])
      end
    end
  end
end

local function spellFromInfo(info)
  if type(info) ~= "table" or isSecret(info) then return nil end
  local best, fallback
  local function consider(id)
    id = plainNumber(id)
    if not id then return end
    fallback = fallback or id
    local key = Data.KeyFromSpellID(id)
    if key and Data.COOLDOWN_FIELDS[key] then best = id end
  end
  consider(info.spellID)
  consider(info.overrideSpellID)
  consider(info.overrideTooltipSpellID)
  local linked = info.linkedSpellIDs
  if type(linked) == "table" and not isSecret(linked) then
    for i = 1, #linked do
      consider(linked[i])
    end
  end
  return best or fallback
end

local function textureFor(spellID)
  if not spellID or not C_Spell or not C_Spell.GetSpellTexture then return nil end
  local ok, tex = pcall(C_Spell.GetSpellTexture, spellID)
  if ok and tex and not isSecret(tex) then return tex end
  return nil
end

local function hookItem(frame)
  if not frame or hooked[frame] or not hooksecurefunc then return end
  if type(frame.TriggerAlertEvent) ~= "function" then return end
  local ok = pcall(hooksecurefunc, frame, "TriggerAlertEvent", function(self, event)
    local ran, err = pcall(TestMode.OnAlert, self, event)
    if not ran and not TestMode._hookError then
      TestMode._hookError = true
      print("|cff00ff00Rotator:|r test bar alert failed: " .. tostring(err))
    end
  end)
  if ok then hooked[frame] = true end
end

local function rescan()
  local viewer = _G[VIEWER]
  if not viewer then return end
  if not viewerHooked and hooksecurefunc then
    viewerHooked = true
    if type(viewer.OnAcquireItemFrame) == "function" then
      pcall(hooksecurefunc, viewer, "OnAcquireItemFrame", function(_, frame)
        hookItem(frame)
      end)
    end
    if type(viewer.RefreshLayout) == "function" then
      pcall(hooksecurefunc, viewer, "RefreshLayout", function()
        if not (InCombatLockdown and InCombatLockdown()) then rescan() end
      end)
    end
  end

  local found = {}
  local CV = C_CooldownViewer
  eachItem(viewer, function(item)
    hookItem(item)
    local cid = plainNumber(item and item.cooldownID)
    if cid == nil then return end
    local prev = cache[cid]
    local spellID = prev and prev.spellID
    local tex = prev and prev.texture
    if CV and CV.GetCooldownViewerCooldownInfo then
      local ok, info = pcall(CV.GetCooldownViewerCooldownInfo, cid)
      if ok then
        local read = spellFromInfo(info)
        if read then spellID = read end
      end
    end
    local fresh = textureFor(spellID)
    if fresh then tex = fresh end
    local row = {
      cooldownID = cid,
      spellID = spellID,
      texture = tex,
      x = item.GetLeft and plainNumber(item:GetLeft()) or nil,
      y = item.GetTop and plainNumber(item:GetTop()) or nil,
      seq = #found + 1,
    }
    found[#found + 1] = row
    -- Viewer slots get reused. Drop the old key and forget the alert when the
    -- spell on this cooldownID changes, or a long Rapid Fire timer can stick to
    -- Arcane/Aimed and leave Marksmanship recommending only Sniper Shot.
    if prev and prev.spellID and spellID and prev.spellID ~= spellID then
      forgetCooldownSlot(cid, prev.spellID)
    end
    cache[cid] = row
    publish(cid, spellID)
  end)
  if #found == 0 then return end
  table.sort(found, function(a, b)
    local ay, by = a.y, b.y
    if ay and by and math.abs(ay - by) > 8 then return ay > by end
    local ax, bx = a.x, b.x
    if ax and bx and ax ~= bx then return ax < bx end
    return a.seq < b.seq
  end)
  slots = found
end

local function db()
  RotatorDB = RotatorDB or {}
  if type(RotatorDB.testbar) ~= "table" then
    RotatorDB.testbar = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 40 }
  end
  return RotatorDB.testbar
end

function TestMode.Enabled()
  return RotatorDB and RotatorDB.testmode == true
end

local function applyShown()
  if not bar then return end
  if TestMode.Enabled() then
    bar:Show()
    rescan()
  else
    bar:Hide()
  end
end

function TestMode.SetEnabled(on)
  RotatorDB = RotatorDB or {}
  RotatorDB.testmode = on and true or false
  applyShown()
  return RotatorDB.testmode
end

function TestMode.Toggle()
  return TestMode.SetEnabled(not TestMode.Enabled())
end

local function makeIcon(parent)
  local btn = CreateFrame("Frame", nil, parent)
  btn:SetSize(ICON, ICON)
  btn.bg = btn:CreateTexture(nil, "BACKGROUND")
  btn.bg:SetPoint("TOPLEFT", -1, 1)
  btn.bg:SetPoint("BOTTOMRIGHT", 1, -1)
  btn.bg:SetColorTexture(0, 0, 0, 0.9)
  btn.tex = btn:CreateTexture(nil, "ARTWORK")
  btn.tex:SetAllPoints()
  btn.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  btn.cd = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
  btn.cd:SetAllPoints()
  btn.cd:SetDrawEdge(false)
  if btn.cd.SetHideCountdownNumbers then btn.cd:SetHideCountdownNumbers(true) end
  btn.rem = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  btn.rem:SetPoint("CENTER", btn, "CENTER", 0, 0)
  btn.rem:SetJustifyH("CENTER")
  btn.rem:SetTextColor(1, 1, 1)
  if btn.rem.SetShadowOffset then btn.rem:SetShadowOffset(1, -1) end
  btn:Hide()
  return btn
end

local function paint()
  if not bar or not TestMode.Enabled() then return end
  local now = GetTime and GetTime() or 0
  local n = math.min(#slots, MAX_ICONS)
  local step = ICON + GAP
  local width = n > 0 and (n * ICON + (n - 1) * GAP) or 80
  bar:SetSize(width, ICON + 18)
  local start = n > 0 and -((n - 1) * step) / 2 or 0
  for i = 1, n do
    local slot = slots[i]
    local btn = icons[i]
    btn:ClearAllPoints()
    btn:SetPoint("BOTTOM", bar, "BOTTOM", start + (i - 1) * step, 0)
    local tex = slot.texture
    if tex and btn._tex ~= tex then
      btn.tex:SetTexture(tex)
      btn._tex = tex
    elseif not tex and btn._tex ~= "missing" then
      btn.tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
      btn._tex = "missing"
    end
    local left, mode = TestMode.Remaining(alerts[slot.cooldownID], now)
    local text
    if mode == "unknown" then
      text = "?"
    elseif mode == "noduration" then
      text = "??"
    else
      text = TestMode.FormatRemaining(left)
    end
    btn.rem:SetText(text or "")
    local cooling = mode == "cooling" or mode == "noduration" or mode == "unknown"
    btn.tex:SetDesaturated(cooling)
    local entry = alerts[slot.cooldownID]
    if mode == "cooling" and entry and entry.startedAt and entry.duration then
      if btn._start ~= entry.startedAt then
        btn.cd:SetCooldown(entry.startedAt, entry.duration)
        btn._start = entry.startedAt
      end
    elseif btn._start then
      if btn.cd.Clear then btn.cd:Clear() else btn.cd:SetCooldown(0, 0) end
      btn._start = nil
    end
    btn:Show()
  end
  for i = n + 1, #icons do
    icons[i]:Hide()
  end
  if emptyText then
    if n == 0 then
      emptyText:Show()
    else
      emptyText:Hide()
    end
  end
end

function TestMode.Init()
  if bar or not CreateFrame then return end
  local d = db()
  bar = CreateFrame("Frame", "RotatorTestBar", UIParent)
  bar:SetSize(80, ICON + 18)
  bar:SetPoint(d.point or "CENTER", UIParent, d.relativePoint or "CENTER", d.x or 0, d.y or 40)
  bar:SetMovable(true)
  bar:EnableMouse(true)
  bar:SetClampedToScreen(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function(self) self:StartMoving() end)
  bar:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint(1)
    local pos = db()
    pos.point, pos.relativePoint, pos.x, pos.y = point, rel, x, y
  end)

  local title = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  title:SetPoint("BOTTOM", bar, "TOP", 0, 2)
  title:SetText("test")
  title:SetTextColor(0.7, 0.9, 0.7)

  emptyText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  emptyText:SetPoint("CENTER")
  emptyText:SetText("waiting")
  emptyText:Hide()

  icons = {}
  for i = 1, MAX_ICONS do
    icons[i] = makeIcon(bar)
  end

  local ticker = CreateFrame("Frame")
  local paintAcc, scanAcc = 0, 0
  ticker:RegisterEvent("PLAYER_ENTERING_WORLD")
  ticker:RegisterEvent("PLAYER_REGEN_ENABLED")
  ticker:SetScript("OnEvent", function() rescan() end)
  ticker:SetScript("OnUpdate", function(_, dt)
    scanAcc = scanAcc + dt
    paintAcc = paintAcc + dt
    if scanAcc >= 1 then
      scanAcc = 0
      if not (InCombatLockdown and InCombatLockdown()) then rescan() end
    end
    if paintAcc >= 0.1 and TestMode.Enabled() then
      paintAcc = 0
      paint()
    end
  end)

  rescan()
  applyShown()
end
