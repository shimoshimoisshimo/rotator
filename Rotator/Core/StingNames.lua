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

--- Click action for a row whose name is hidden and unknown.
function Names.LearnBinding(unit, whisper, ping)
  if whisper and #whisper > StingList.MACRO_LIMIT then whisper = nil end
  return { kind = "learn", unit = unit, target = whisper, cast = ping }
end
