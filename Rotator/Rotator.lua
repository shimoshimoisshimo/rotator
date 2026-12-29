local ADDON_NAME, ns = ...

RotatorDB = RotatorDB or {}

ns.Probe = ns.Probe or {}
local Probe = ns.Probe

local function isSecret(v)
  if issecretvalue then
    local ok, secret = pcall(issecretvalue, v)
    if ok and secret then return true end
  end
  return false
end

local function describe(v)
  if v == nil then return "nil" end
  if isSecret(v) then return "SECRET" end
  return tostring(v)
end

function Probe.ensure()
  RotatorDB = RotatorDB or {}
  RotatorDB.probe = RotatorDB.probe or { enabled = false, log = {} }
  return RotatorDB.probe
end

function Probe.note(msg)
  local p = Probe.ensure()
  if not p.enabled then return end
  p.log[#p.log + 1] = string.format("%.2f %s", GetTime(), msg)
end

function Probe.noteHawk(kind, snap)
  local p = Probe.ensure()
  if not p.enabled then return end
  local parts = {}
  for i = 1, 2 do
    local h = snap and snap[i]
    if h then
      parts[#parts + 1] = string.format("%d:exp=%.1f", i, h.exp or 0)
    end
  end
  Probe.note("hawk " .. kind .. " [" .. table.concat(parts, ",") .. "]")
end

function Probe.onCombatStart()
  local p = Probe.ensure()
  if not p.enabled then return end
  local guid = UnitGUID and UnitGUID("target")
  Probe.note("COMBAT_START targetGUID=" .. describe(guid))

  -- Sample cooldown API
  if C_Spell and C_Spell.GetSpellCooldown then
    local ok, info = pcall(C_Spell.GetSpellCooldown, ns.Data.SPELL_IDS.aimed)
    if ok and type(info) == "table" then
      Probe.note("GetSpellCooldown(aimed) start=" .. describe(info.startTime)
        .. " dur=" .. describe(info.duration)
        .. " isActive=" .. describe(info.isActive))
    else
      Probe.note("GetSpellCooldown(aimed) failed")
    end
  end

  if C_Spell and C_Spell.IsSpellUsable then
    local ok, usable = pcall(C_Spell.IsSpellUsable, ns.Data.SPELL_IDS.aimed)
    Probe.note("IsSpellUsable(aimed)=" .. (ok and describe(usable) or "err"))
  end

  -- Serpent Sting aura on target
  local found = "none"
  if UnitDebuff then
    for i = 1, 40 do
      local name = UnitDebuff("target", i)
      if not name then break end
      if isSecret(name) then found = "SECRET"; break end
      if ns.Data.NameMatches(name, ns.Data.SPELLS.STING) then found = "readable"; break end
    end
  end
  Probe.note("target Serpent Sting aura=" .. found)
end

function Probe.onCast(spellID, key)
  local p = Probe.ensure()
  if not p.enabled then return end
  Probe.note(string.format("CAST id=%s key=%s secretID=%s",
    describe(spellID), tostring(key), tostring(isSecret(spellID))))
end

function Probe.onTotem(slot, readable, start, dur, decision)
  local p = Probe.ensure()
  if not p.enabled then return end
  local r
  if readable == nil then r = "hidden"
  elseif readable == true then r = "hawk"
  else r = "empty" end
  Probe.note(string.format("TOTEM slot=%s readable=%s start=%s dur=%s decision=%s",
    describe(slot), r, describe(start), describe(dur), tostring(decision)))
end

function Probe.Enable()
  local p = Probe.ensure()
  p.enabled = true
  p.log = {}
  Probe.note("probe enabled")
  print("|cff00ff00Rotator:|r probe on — fight trash for a minute, then /reload and check SavedVariables.")
end

function Probe.Disable()
  local p = Probe.ensure()
  p.enabled = false
  print("|cff00ff00Rotator:|r probe off.")
end

local function printHelp()
  print("|cff00ff00Rotator|r priority HUD (Hunter / Fury Warrior)")
  print("  /rotator lock | unlock")
  print("  /rotator scale <50-200>  — plan HUD; next action icon scale is in options")
  print("  /rotator reset")
  print("  /rotator probe [on|off]")
  print("  /rotator aspect   — debug Aspect of the Hawk detection")
  print("  /rotator cdm      — debug Cooldown Manager Mark/Sting tracking")
  print("  /rotator range    — debug Auto Shot / deadzone / per-spell range")
  print("  /rotator binds    — debug action-bar keybinds for tracked spells")
  print("  /rotator spec     — debug talent points and Marksmanship vs BM")
  print("  /rotator melee    — debug Survival Melee inputs (Strider Kick, Sting, Mongoose)")
  print("  /rotator fury     — debug Fury Warrior inputs (rage, stance, Sunder, Execute)")
  print("  /rotator mode [auto|melee|ranged] — Survival melee plan; auto = Survival has the most points")
  print("  /rotator sting [on|off] — Serpent Sting in the plan (toggle; works in combat)")
  print("  /rotator stinglist [on|off|lock|unlock|key <key>|key auto|forget|forget all] — per-mob Serpent Sting list")
  print("  /rotator options  — open the Rotator options panel")
  print("  /rotator track    — debug tracking vs the target's creature type")
  print("  /rotator preview  — show the HUD and next action icon with no target")
  print("  /rotator test     — Essential Cooldowns countdown bar")
  print("  /rotator help")
end

local function applyStingTrack(on)
  if not ns.State or not ns.State.SetTrackSting then
    print("|cff00ff00Rotator:|r Serpent Sting toggle is not ready yet.")
    return nil
  end
  local ok, tracking = pcall(ns.State.SetTrackSting, on)
  if not ok then
    print("|cff00ff00Rotator:|r Serpent Sting toggle failed: " .. tostring(tracking))
    return nil
  end
  -- Print before HUD/options refresh so a UI error cannot swallow the feedback.
  if tracking then
    print("|cff00ff00Rotator:|r Serpent Sting tracking on")
  else
    print("|cff00ff00Rotator:|r Serpent Sting tracking off")
  end
  if ns.HUD and ns.HUD.Refresh then pcall(ns.HUD.Refresh) end
  if ns.Options and ns.Options.Refresh then pcall(ns.Options.Refresh) end
  return tracking
end

--- Key Bindings UI (Bindings.xml). Safe in combat — preference flip only.
function Rotator_ToggleSting()
  if not ns.State or not ns.State.ToggleTrackSting then
    print("|cff00ff00Rotator:|r Serpent Sting toggle is not ready yet.")
    return
  end
  applyStingTrack(not ns.State.TrackSting())
end

BINDING_HEADER_ROTATOR = "Rotator"
BINDING_NAME_ROTATORTOGGLESTING = "Toggle Serpent Sting tracking"

local function onSlash(msg)
  msg = (msg or ""):match("^%s*(.-)%s*$") or ""
  local cmd, rest = msg:match("^(%S+)%s*(.*)$")
  cmd = cmd and cmd:lower() or ""

  if cmd == "" or cmd == "help" then
    printHelp()
  elseif cmd == "lock" then
    ns.HUD.SetLocked(true)
    print("|cff00ff00Rotator:|r locked")
  elseif cmd == "unlock" then
    ns.HUD.SetLocked(false)
    print("|cff00ff00Rotator:|r unlocked — drag the HUD or next action icon")
  elseif cmd == "scale" then
    local n = tonumber(rest)
    if not n then
      print("|cff00ff00Rotator:|r usage: /rotator scale 50-200")
      return
    end
    ns.HUD.SetScale(n / 100)
    print(string.format("|cff00ff00Rotator:|r scale %d%%", n))
  elseif cmd == "reset" then
    ns.HUD.Reset()
    print("|cff00ff00Rotator:|r HUD reset")
  elseif cmd == "probe" then
    local arg = (rest or ""):lower()
    if arg == "off" then
      Probe.Disable()
    else
      Probe.Enable()
    end
  elseif cmd == "aspect" then
    if ns.State and ns.State.DebugAspect then
      print("|cff00ff00Rotator aspect debug:|r")
      for _, line in ipairs(ns.State.DebugAspect()) do
        print("  " .. line)
      end
      ns.HUD.Refresh()
    else
      print("|cff00ff00Rotator:|r State not ready")
    end
  elseif cmd == "melee" then
    if ns.State and ns.State.DebugMelee then
      if ns.CDM and ns.CDM.RefreshCache then ns.CDM.RefreshCache() end
      print("|cff00ff00Rotator melee debug:|r")
      for _, line in ipairs(ns.State.DebugMelee()) do
        print("  " .. line)
      end
    else
      print("|cff00ff00Rotator:|r State not ready")
    end
  elseif cmd == "fury" then
    if ns.State and ns.State.DebugFury then
      if ns.CDM and ns.CDM.RefreshCache then ns.CDM.RefreshCache() end
      print("|cff00ff00Rotator fury debug:|r")
      for _, line in ipairs(ns.State.DebugFury()) do
        print("  " .. line)
      end
    else
      print("|cff00ff00Rotator:|r State not ready")
    end
  elseif cmd == "cdm" then
    if ns.CDM and ns.CDM.Debug then
      ns.CDM.RefreshCache()
      print("|cff00ff00Rotator CDM debug:|r")
      for _, line in ipairs(ns.CDM.Debug()) do
        print("  " .. line)
      end
      if ns.HUD then ns.HUD.Refresh() end
    else
      print("|cff00ff00Rotator:|r CDM module not ready")
    end
  elseif cmd == "range" then
    if ns.Range and ns.Range.Debug then
      print("|cff00ff00Rotator range debug:|r")
      for _, line in ipairs(ns.Range.Debug()) do
        print("  " .. line)
      end
      if ns.HUD then ns.HUD.Refresh() end
    else
      print("|cff00ff00Rotator:|r Range module not ready")
    end
  elseif cmd == "mode" then
    local want = (rest or ""):lower()
    if ns.State and ns.State.SetMode then
      if want ~= "" and want ~= "auto" and want ~= "melee" and want ~= "ranged" then
        print("|cff00ff00Rotator:|r /rotator mode auto | melee | ranged")
      else
        if want == "" then want = (RotatorDB and RotatorDB.mode) or "auto" end
        local mode, melee = ns.State.SetMode(want)
        print("|cff00ff00Rotator:|r mode " .. mode .. " (" .. (melee and "melee" or "ranged") .. " plan)")
        if ns.HUD then ns.HUD.Refresh() end
      end
    else
      print("|cff00ff00Rotator:|r State not ready")
    end
  elseif cmd == "sting" then
    local arg = (rest or ""):lower()
    if arg == "on" then
      applyStingTrack(true)
    elseif arg == "off" then
      applyStingTrack(false)
    elseif arg == "" then
      if ns.State and ns.State.TrackSting then
        applyStingTrack(not ns.State.TrackSting())
      else
        print("|cff00ff00Rotator:|r Serpent Sting toggle is not ready yet.")
      end
    else
      print("|cff00ff00Rotator:|r /rotator sting [on|off]  (no arg = toggle)")
    end
  elseif cmd == "stinglist" then
    local list = ns.StingList
    if not (list and list.Set and ns.isHunter) then
      print("|cff00ff00Rotator:|r the Sting list is for hunters.")
      return
    end
    local arg, value = (rest or ""):match("^(%S*)%s*(.-)$")
    arg = arg:lower()
    local prefix = "|cff00ff00Rotator:|r "
    if arg == "" or arg == "on" or arg == "off" then
      local on = arg == "on" or (arg == "" and not list.Get("show"))
      list.Set("show", on)
      print(prefix .. "Sting list " .. (on and "on" or "off"))
    elseif arg == "lock" or arg == "unlock" then
      list.Set("locked", arg == "lock")
      print(prefix .. (arg == "lock" and "Sting list locked" or "Sting list unlocked — drag it"))
    elseif arg == "key" then
      if value:lower() == "auto" then
        list.SetHoverKey(nil)
      elseif value ~= "" and not list.SetHoverKey(value) then
        print(prefix .. "can't use that key. Try /rotator stinglist key F or SHIFT-F")
        return
      end
      local keys = list.HoverKeys()
      print(prefix .. "Sting list hover key: " .. (#keys > 0 and table.concat(keys, ", ") or "none"))
    elseif arg == "forget" then
      local all = value:lower() == "all"
      local ok, where = ns.StingNames.Forget(all)
      if all then
        print(prefix .. "forgot the Sting list names learned in every dungeon")
      elseif ok then
        print(prefix .. "forgot the Sting list names learned in " .. where)
      else
        print(prefix .. "use this inside a dungeon, or /rotator stinglist forget all")
      end
    else
      print(prefix .. "/rotator stinglist on | off | lock | unlock | key <key> | key auto | forget | forget all")
    end
    if ns.Options and ns.Options.Refresh then pcall(ns.Options.Refresh) end
  elseif cmd == "options" or cmd == "option" or cmd == "config" then
    if ns.Options and ns.Options.Open then
      ns.Options.Open()
    else
      print("|cff00ff00Rotator:|r options panel not ready — use /rotator sting")
    end
  elseif cmd == "spec" then
    if ns.State and ns.State.DebugSpec then
      print("|cff00ff00Rotator spec:|r")
      for _, line in ipairs(ns.State.DebugSpec()) do
        print("  " .. line)
      end
      if ns.HUD then ns.HUD.Refresh() end
    else
      print("|cff00ff00Rotator:|r State not ready")
    end
  elseif cmd == "track" or cmd == "tracking" then
    if ns.Tracking and ns.Tracking.Debug then
      local specState = ns.State and ns.State.Get and ns.State.Get()
      print("|cff00ff00Rotator tracking:|r")
      for _, line in ipairs(ns.Tracking.Debug(specState)) do
        print("  " .. line)
      end
      if ns.HUD and ns.HUD.Refresh then ns.HUD.Refresh() end
      if ns.HUD and ns.HUD.HighlightDebug then
        print("  " .. ns.HUD.HighlightDebug())
      end
    else
      print("|cff00ff00Rotator:|r Tracking module not ready")
    end
  elseif cmd == "preview" then
    if not ns.HUD or not ns.HUD.SetPreview then
      print("|cff00ff00Rotator:|r HUD preview is not ready")
    else
      local arg = (rest or ""):lower()
      local on = not ns.HUD.PreviewEnabled()
      if arg == "on" then on = true end
      if arg == "off" then on = false end
      ns.HUD.SetPreview(on)
      if ns.Options and ns.Options.Refresh then pcall(ns.Options.Refresh) end
      if on then
        print("|cff00ff00Rotator:|r HUD preview on")
      else
        print("|cff00ff00Rotator:|r HUD preview off")
      end
    end
  elseif cmd == "test" or cmd == "testmode" then
    if not ns.TestMode or not ns.TestMode.Toggle then
      print("|cff00ff00Rotator:|r test bar not ready")
    else
      local arg = (rest or ""):lower()
      local on
      if arg == "on" then
        on = ns.TestMode.SetEnabled(true)
      elseif arg == "off" then
        on = ns.TestMode.SetEnabled(false)
      else
        on = ns.TestMode.Toggle()
      end
      if on then
        print("|cff00ff00Rotator:|r test bar on. Drag it next to Essential Cooldowns.")
      else
        print("|cff00ff00Rotator:|r test bar off")
      end
    end
  elseif cmd == "binds" or cmd == "keybinds" then
    if ns.Keybinds and ns.Keybinds.Debug then
      print("|cff00ff00Rotator keybinds:|r")
      for _, line in ipairs(ns.Keybinds.Debug()) do
        print("  " .. line)
      end
      if ns.HUD then ns.HUD.Refresh() end
    else
      print("|cff00ff00Rotator:|r Keybinds module not ready")
    end
  else
    printHelp()
  end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == ADDON_NAME then
    RotatorDB = RotatorDB or {}
    RotatorDB.learned = RotatorDB.learned or {}
    RotatorDB.hud = RotatorDB.hud or nil
    Probe.ensure()
    -- Forever Settings categories must register once SavedVariables exist.
    if ns.Options and ns.Options.Init then
      local ok, err = pcall(ns.Options.Init)
      if not ok then
        print("|cff00ff00Rotator:|r options register failed: " .. tostring(err))
      end
    end
  elseif event == "PLAYER_LOGIN" then
    local class = select(2, UnitClass("player"))
    ns.isHunter = (class == "HUNTER")
    ns.isWarrior = (class == "WARRIOR")
    if not ns.isHunter and not ns.isWarrior then
      print("|cff00ff00Rotator:|r loaded (inactive — hunter or warrior only).")
      return
    end
    ns.State.Init()
    if ns.Keybinds and ns.Keybinds.Init then ns.Keybinds.Init() end
    ns.HUD.Init()
    if ns.StingList and ns.StingList.Init then ns.StingList.Init() end
    if ns.TestMode and ns.TestMode.Init then ns.TestMode.Init() end
    if ns.isWarrior then
      print("|cff00ff00Rotator:|r Fury Warrior priority HUD ready. /rotator help")
    else
      print("|cff00ff00Rotator:|r hunter priority HUD ready. /rotator help")
    end
  end
end)

SLASH_ROTATOR1 = "/rotator"
SLASH_ROTATOR2 = "/rot"
SlashCmdList.ROTATOR = onSlash
