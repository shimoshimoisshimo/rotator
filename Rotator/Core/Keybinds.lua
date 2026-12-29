local ADDON_NAME, ns = ...

ns.Keybinds = ns.Keybinds or {}
local Keybinds = ns.Keybinds
local Data = ns.Data

-- spell key -> abbreviated binding text (e.g. "1", "S-F", "C-3")
local cache = {}
local dirty = true

local function isSecret(v)
  if issecretvalue then
    local ok, secret = pcall(issecretvalue, v)
    if ok and secret then return true end
  end
  return false
end

local function ask(fn, ...)
  if not fn then return nil end
  local ok, a, b, c = pcall(fn, ...)
  if not ok then return nil end
  if isSecret(a) then return nil end
  return a, b, c
end

--- Map an action slot to the binding command name Blizzard uses for that button.
local function bindingCommandForSlot(slot)
  if type(slot) ~= "number" then return nil end
  local btn = ((slot - 1) % 12) + 1
  if slot >= 1 and slot <= 12 then
    return "ACTIONBUTTON" .. btn
  elseif slot >= 13 and slot <= 24 then
    -- Main bar page 2 (still ACTIONBUTTON1-12 when that page is shown)
    return "ACTIONBUTTON" .. btn
  elseif slot >= 25 and slot <= 36 then
    return "MULTIACTIONBAR3BUTTON" .. btn
  elseif slot >= 37 and slot <= 48 then
    return "MULTIACTIONBAR4BUTTON" .. btn
  elseif slot >= 49 and slot <= 60 then
    return "MULTIACTIONBAR2BUTTON" .. btn
  elseif slot >= 61 and slot <= 72 then
    return "MULTIACTIONBAR1BUTTON" .. btn
  elseif slot >= 73 and slot <= 120 then
    -- Bonus / extra pages share ACTIONBUTTON bindings for the visible page.
    return "ACTIONBUTTON" .. btn
  end
  return nil
end

local MOD_TOKENS = {
  { "CONTROL%-", "C" },
  { "CTRL%-", "C" },
  { "STRG%-", "C" },
  { "SHIFT%-", "S" },
  { "ALT%-", "A" },
}

local NUMPAD_SYMBOL = {
  NUMPADPLUS = "+",
  NUMPADMINUS = "-",
  NUMPADMULTIPLY = "*",
  NUMPADDIVIDE = "/",
  NUMPADDECIMAL = ".",
  NUMPADEQUALS = "=",
  NUMPADENTER = "E",
  ["NUMPAD+"] = "+",
  ["NUMPAD-"] = "-",
  ["NUMPAD*"] = "*",
  ["NUMPAD/"] = "/",
  ["NUMPAD."] = ".",
}

local function peelModifiers(text)
  local prefix = ""
  local rest = text
  local changed = true
  while changed do
    changed = false
    local upper = rest:upper()
    for i = 1, #MOD_TOKENS do
      local token, short = MOD_TOKENS[i][1], MOD_TOKENS[i][2]
      local plain = token:gsub("%%", "")
      if upper:sub(1, #plain) == plain then
        prefix = prefix .. short
        rest = rest:sub(#plain + 1)
        changed = true
        break
      end
    end
  end
  return prefix, rest
end

-- "Num Pad 1" is longer than the HUD allows, so the old cutoff showed "num p".
local function numpadLabel(rest)
  local compact = rest:upper():gsub("[%s%-]", "")
  local digit = compact:match("^NUMPAD(%d)$")
  if digit then return digit end
  return NUMPAD_SYMBOL[compact]
end

local function abbreviateKey(key)
  if not key or type(key) ~= "string" or key == "" then return nil end
  local text
  if GetBindingText then
    -- Newer clients: GetBindingText(key, abbreviate)
    local ok, t = pcall(GetBindingText, key, true)
    if ok and type(t) == "string" and t ~= "" and not isSecret(t) then
      text = t
    else
      ok, t = pcall(GetBindingText, key, "KEY_", true)
      if ok and type(t) == "string" and t ~= "" and not isSecret(t) then
        text = t
      end
    end
  end
  text = text or key
  local prefix, rest = peelModifiers(text)
  if prefix == "" then
    local letter, tail = rest:match("^([CAScas])%-(.+)$")
    if letter and numpadLabel(tail) then
      prefix, rest = letter:upper(), tail
    end
  end
  local pad = numpadLabel(rest)
  if pad then
    local shown = prefix .. "num " .. pad
    if #shown > 5 then shown = prefix .. "num" .. pad end
    if #shown > 5 then shown = shown:sub(1, 5) end
    return shown
  end
  -- Compact common forms: SHIFT-2 → S2, CTRL-ALT-Q → CAQ
  text = text:gsub("STRG%-", "C")
  text = text:gsub("CTRL%-", "C")
  text = text:gsub("ALT%-", "A")
  text = text:gsub("SHIFT%-", "S")
  text = text:gsub("MOUSEWHEELUP", "WU")
  text = text:gsub("MOUSEWHEELDOWN", "WD")
  text = text:gsub("BUTTON3", "M3")
  text = text:gsub("BUTTON4", "M4")
  text = text:gsub("BUTTON5", "M5")
  text = text:gsub("%-", "")
  if #text > 5 then
    text = text:sub(1, 5)
  end
  return text
end

local function keyForCommand(command)
  if not command or not GetBindingKey then return nil end
  local key = ask(GetBindingKey, command)
  if key then return abbreviateKey(key) end
  return nil
end

local function keyForSlot(slot)
  local cmd = bindingCommandForSlot(slot)
  if not cmd then return nil end
  local text = keyForCommand(cmd)
  if text then return text end
  -- Dominos / Bartender style click bindings on default button frames.
  local names = {
    "ActionButton" .. (((slot - 1) % 12) + 1),
    "MultiBarBottomLeftButton" .. (((slot - 1) % 12) + 1),
    "MultiBarBottomRightButton" .. (((slot - 1) % 12) + 1),
    "MultiBarRightButton" .. (((slot - 1) % 12) + 1),
    "MultiBarLeftButton" .. (((slot - 1) % 12) + 1),
  }
  for _, name in ipairs(names) do
    text = keyForCommand("CLICK " .. name .. ":LeftButton")
    if text then return text end
  end
  return nil
end

local function spellIdsForKey(key)
  local ids = {}
  local primary = Data.SPELL_IDS and Data.SPELL_IDS[key]
  if primary then ids[#ids + 1] = primary end
  local sets = {
    [Data.SPELLS.HAWK] = Data.HAWK_IDS,
    [Data.SPELLS.ASPECT_HAWK] = Data.ASPECT_HAWK_IDS,
    [Data.SPELLS.TRUESHOT] = Data.TRUESHOT_IDS,
    [Data.SPELLS.MARK] = Data.MARK_IDS,
    [Data.SPELLS.STING] = Data.STING_IDS,
    [Data.SPELLS.MULTI] = Data.MULTI_IDS,
    [Data.SPELLS.SNIPER] = Data.SNIPER_IDS,
  }
  local set = sets[key] or (Data.RANK_IDS and Data.RANK_IDS[key])
  if set then
    for id in pairs(set) do
      ids[#ids + 1] = id
    end
  end
  return ids
end

local function keyFromSpellID(spellID)
  if not spellID or isSecret(spellID) then return nil end
  return Data.KeyFromSpellID(spellID)
end

local function remember(spellKey, text)
  if not spellKey or not text then return end
  -- Keep the first (usually primary bar) binding found.
  if not cache[spellKey] then
    cache[spellKey] = text
  end
end

local function considerSlot(slot)
  if not GetActionInfo then return end
  local actionType, id = ask(GetActionInfo, slot)
  if not actionType or isSecret(id) then return end

  local spellID
  if actionType == "spell" then
    spellID = id
  elseif actionType == "macro" then
    spellID = ask(GetMacroSpell, id)
  end
  if not spellID or isSecret(spellID) then return end

  local spellKey = keyFromSpellID(spellID)
  if not spellKey then
    -- Name fallback for odd ranks.
    if C_Spell and C_Spell.GetSpellName then
      local name = ask(C_Spell.GetSpellName, spellID)
      if type(name) == "string" then
        for k, want in pairs(Data.SPELL_NAMES or {}) do
          if name:lower() == want:lower() then
            spellKey = k
            break
          end
        end
      end
    end
  end
  if not spellKey then return end

  local text = keyForSlot(slot)
  if text then remember(spellKey, text) end
end

function Keybinds.Invalidate()
  dirty = true
end

function Keybinds.Refresh()
  wipe(cache)
  dirty = false

  -- Prefer Blizzard's spell→slot index when present.
  if C_ActionBar and C_ActionBar.FindSpellActionButtons then
    for key in pairs(Data.SPELL_NAMES or {}) do
      for _, spellID in ipairs(spellIdsForKey(key)) do
        local ok, slots = pcall(C_ActionBar.FindSpellActionButtons, spellID)
        if ok and type(slots) == "table" and not isSecret(slots) then
          for _, slot in ipairs(slots) do
            if type(slot) == "number" and not isSecret(slot) then
              local text = keyForSlot(slot)
              if text then remember(key, text) end
            end
          end
        end
      end
    end
  end

  -- Full bar scan catches macros and pages FindSpell misses.
  for slot = 1, 120 do
    considerSlot(slot)
  end

  return cache
end

function Keybinds.Get(spellKey)
  if dirty then Keybinds.Refresh() end
  return cache[spellKey]
end

--- Unabbreviated binding keys for the action buttons holding spellKey.
function Keybinds.RawKeys(spellKey)
  local keys, seen = {}, {}
  local function add(command)
    if not command or not GetBindingKey then return end
    local a, b = ask(GetBindingKey, command)
    for _, key in ipairs({ a, b }) do
      if type(key) == "string" and key ~= "" and not isSecret(key) and not seen[key] then
        seen[key] = true
        keys[#keys + 1] = key
      end
    end
  end
  local page = C_ActionBar and ask(C_ActionBar.GetActionBarPage) or 1
  if type(page) ~= "number" then page = 1 end
  local want = Data.SPELL_NAMES and Data.SPELL_NAMES[spellKey]
  for slot = 1, 72 do
    local actionType, id = ask(GetActionInfo, slot)
    local spellID
    if actionType == "spell" then
      spellID = id
    elseif actionType == "macro" and id and not isSecret(id) then
      spellID = ask(GetMacroSpell, id)
    end
    if spellID and not isSecret(spellID) then
      local found = keyFromSpellID(spellID)
      if not found and want and C_Spell and C_Spell.GetSpellName then
        local name = ask(C_Spell.GetSpellName, spellID)
        if type(name) == "string" and name:lower() == want:lower() then found = spellKey end
      end
      -- Only the visible main-bar page answers ACTIONBUTTON keys.
      local visible = slot > 24 or math.floor((slot - 1) / 12) + 1 == page
      if found == spellKey and visible then add(bindingCommandForSlot(slot)) end
    end
  end
  if want then add("SPELL " .. want) end
  return keys
end

function Keybinds.Debug()
  Keybinds.Refresh()
  local lines = {}
  local keys = {}
  for k in pairs(cache) do keys[#keys + 1] = k end
  table.sort(keys)
  if #keys == 0 then
    lines[#lines + 1] = "(no tracked spells found on action bars)"
  else
    for _, k in ipairs(keys) do
      lines[#lines + 1] = k .. " = " .. tostring(cache[k])
    end
  end
  return lines
end

function Keybinds.Init()
  local frame = CreateFrame("Frame")
  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:RegisterEvent("UPDATE_BINDINGS")
  frame:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
  frame:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
  frame:RegisterEvent("UPDATE_MACROS")
  frame:RegisterEvent("PLAYER_REGEN_ENABLED")
  frame:SetScript("OnEvent", function()
    Keybinds.Invalidate()
  end)
  Keybinds.Invalidate()
end
