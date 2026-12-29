local ADDON_NAME, ns = ...

ns.StingNames = ns.StingNames or {}
local Names = ns.StingNames
local StingList = ns.StingList

-- Rules for learning hidden dungeon mob names. UI/StingNames.lua runs them.
Names.TAG = "rotst:"

--- Strip color codes, textures, and links so a name inside chat text can be used.
function Names.Plain(text)
  if type(text) ~= "string" then return nil end
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", "")
  text = text:gsub("|T.-|t", ""):gsub("|A.-|a", "")
  text = text:gsub("|H.-|h(.-)|h", "%1")
  return (text:match("^%s*(.-)%s*$"))
end

--- Capture every argument of a Blizzard format string, in argument order.
function Names.Fields(text, fmt)
  if type(text) ~= "string" or type(fmt) ~= "string" then return nil end
  local order, out, i, n = {}, {}, 1, 0
  while i <= #fmt do
    local s, e, pos, kind = fmt:find("^%%(%d)%$([sd])", i)
    if not s then
      s, e, kind = fmt:find("^%%([sd])", i)
      pos = nil
    end
    if s then
      n = n + 1
      order[#order + 1] = tonumber(pos) or n
      out[#out + 1] = kind == "d" and "(%d+)" or "(.+)"
      i = e + 1
    else
      out[#out + 1] = (fmt:sub(i, i):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
      i = i + 1
    end
  end
  if n == 0 then return nil end
  local caps = { text:match("^" .. table.concat(out) .. "$") }
  if #caps == 0 then return nil end
  local fields = {}
  for k, v in ipairs(caps) do fields[order[k]] = v end
  return fields
end

--- Whisper yourself the name of your current target.
function Names.WhisperText(me, slash)
  if type(me) ~= "string" or me == "" or me:find("[%c%[%];|/]") then return nil end
  return (slash or "/cw") .. " " .. (me:gsub(" ", "-")) .. " " .. Names.TAG .. "%t"
end

function Names.IsWhisper(text)
  return type(text) == "string" and text:sub(1, #Names.TAG) == Names.TAG
end

--- The target name inside one of our whispers.
function Names.WhisperMessage(text)
  if not Names.IsWhisper(text) then return nil end
  local name = Names.Plain(text:sub(#Names.TAG + 1))
  if not name or name == "%t" or name:match("^<.*>$") then return nil end
  return StingList.SafeName(name)
end

function Names.PingText(unit, slash)
  return (slash or "/ping") .. " [@" .. unit .. "] 1"
end

function Names.PingMessage(text, formats)
  for _, fmt in ipairs(formats or {}) do
    local f = Names.Fields(text, fmt)
    local name = f and StingList.SafeName(Names.Plain(f[1]))
    if name then return name end
  end
end

function Names.KillMessage(text, formats)
  for _, fmt in ipairs(formats or {}) do
    local f = Names.Fields(text, fmt)
    local name = f and StingList.SafeName(Names.Plain(f[1]))
    if name then return name end
  end
end

--- What a mob looks like through the values the game leaves readable.
function Names.Look(t)
  if not t or type(t.level) ~= "number" or type(t.kind) ~= "string" then return nil end
  return table.concat({ t.level, t.kind, tostring(t.power or "-"), t.flags or "", t.faction or "", t.extra or "" }, "|")
end

--- Remember that a look belongs to a name. Returns true when something new was learned.
function Names.Learn(book, look, name)
  name = StingList.SafeName(name)
  if not look or not name then return false end
  local names = book[look]
  if type(names) ~= "table" then
    names = {}
    book[look] = names
  end
  if names[name] then return false end
  names[name] = true
  return true
end

--- The one name known for a look, or nil and how many names share it.
function Names.Find(book, look)
  local names = look and book[look]
  if type(names) ~= "table" then return nil, 0 end
  local found, count = nil, 0
  for name in pairs(names) do
    if StingList.SafeName(name) then found, count = name, count + 1 end
  end
  if count == 1 then return found, 1 end
  return nil, count
end

--- Pair a finished fight when it had one look and one name.
function Names.LearnFight(book, seen, names)
  local look, lookCount, name, nameCount = nil, 0, nil, 0
  for l in pairs(seen) do look, lookCount = l, lookCount + 1 end
  for n in pairs(names) do name, nameCount = n, nameCount + 1 end
  if lookCount ~= 1 or nameCount ~= 1 or look == "?" or name == "?" then return false end
  -- A fight only fills a gap. It never overrules a name already learned.
  if select(2, Names.Find(book, look)) > 0 then return false end
  return Names.Learn(book, look, name)
end

--- Click action for a row whose name is hidden and unknown.
function Names.LearnBinding(unit, whisper, ping)
  if whisper and #whisper > StingList.MACRO_LIMIT then whisper = nil end
  return { kind = "learn", unit = unit, target = whisper, cast = ping }
end
