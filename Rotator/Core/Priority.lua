local ADDON_NAME, ns = ...

ns.Priority = ns.Priority or {}
local Priority = ns.Priority
local Data = ns.Data

local SPELLS = Data.SPELLS

local function copyTable(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for k, v in pairs(t) do
    if type(v) == "table" then
      out[k] = copyTable(v)
    else
      out[k] = v
    end
  end
  return out
end

local function timings(state)
  local t = state and state.timings
  if not t or not t.gcd then
    return Data.DEFAULTS
  end
  return t
end

local function readyAt(state, key, now)
  local t = timings(state)

  -- Hawk and Arcane share one cooldown; check that even if this key was never cast.
  if key == SPELLS.HAWK or key == SPELLS.ARCANE then
    local shared = state.lastShared or 0
    if shared <= 0 then return now end
    return shared + t.shared_cd
  end

  local last = state.lastCast and state.lastCast[key]
  if not last then return now end

  if key == SPELLS.AIMED then
    return last + t.aimed_cd
  end
  if key == SPELLS.BESTIAL_WRATH then
    return last + t.bestial_wrath_cd
  end
  if key == SPELLS.RAPID_FIRE then
    return last + t.rapid_fire_cd
  end
  return last
end

local function isReady(state, key, now)
  return readyAt(state, key, now) <= now + 0.05
end

local function gcdReady(state, now)
  local t = timings(state)
  local gcdUntil = state.gcdUntil or 0
  local castingUntil = state.castingUntil or 0
  return math.max(gcdUntil, castingUntil) <= now + 0.05
end

local function nextGcdTime(state, now)
  local gcdUntil = state.gcdUntil or 0
  local castingUntil = state.castingUntil or 0
  return math.max(now, gcdUntil, castingUntil)
end

local function targetDebuffUp(state, key, now)
  -- Cooldown Manager Tracked Bars report a plain boolean when available.
  if state.cdm and state.cdm[key] ~= nil then
    return state.cdm[key] and true or false
  end
  local guid = state.targetGUID
  if not guid then return false end
  local bag = state.debuffs and state.debuffs[guid]
  if not bag then return false end
  local exp = bag[key]
  return exp and exp > now
end

local function hawksUp(state, now)
  local t = timings(state)
  local margin = t.hawk_margin or 3
  local n = 0
  local hawks = state.hawks or {}
  for i = 1, 2 do
    local h = hawks[i]
    if h and h.exp and h.exp - now > margin then
      n = n + 1
    end
  end
  return n
end

local function sharedChoice(state, now)
  if hawksUp(state, now) < 2 then
    return SPELLS.HAWK
  end
  return SPELLS.ARCANE
end

local function spellReadyTime(state, key, now)
  local free = nextGcdTime(state, now)
  local cd = readyAt(state, key, now)
  return math.max(free, cd)
end

--- Evaluate the next spell to press.
-- Returns { key, ready, readyAt, wait } where ready is true if pressable now.
function Priority.evaluate(state, now)
  now = now or 0
  state = state or {}

  -- During Aimed Shot cast, show what follows after it lands.
  if state.castingKey == SPELLS.AIMED and (state.castingUntil or 0) > now then
    local sim = copyTable(state)
    -- Cast already stamped on START; ensure state reflects completion at castingUntil.
    sim.castingKey = nil
    sim.castingUntil = state.castingUntil
    sim.gcdUntil = math.max(sim.gcdUntil or 0, state.castingUntil)
    local follow = Priority.evaluateAt(sim, state.castingUntil)
    if follow then
      follow.duringCast = SPELLS.AIMED
      return follow
    end
  end

  return Priority.evaluateAt(state, now)
end

function Priority.evaluateAt(state, now)
  local candidates = {}

  -- Mark
  if state.hasMark ~= false then -- spell known unless explicitly false
    if not targetDebuffUp(state, SPELLS.MARK, now) then
      local when = spellReadyTime(state, SPELLS.MARK, now)
      candidates[#candidates + 1] = { key = SPELLS.MARK, readyAt = when }
    end
  end

  -- Sting
  if state.hasSting ~= false then
    if not targetDebuffUp(state, SPELLS.STING, now) then
      local when = spellReadyTime(state, SPELLS.STING, now)
      candidates[#candidates + 1] = { key = SPELLS.STING, readyAt = when }
    end
  end

  -- Shared hawk / arcane
  local shared = sharedChoice(state, now)
  if (shared == SPELLS.HAWK and state.hasHawk ~= false) or (shared == SPELLS.ARCANE and state.hasArcane ~= false) then
    local when = spellReadyTime(state, shared, now)
    candidates[#candidates + 1] = { key = shared, readyAt = when }
  end

  -- Aimed
  if state.hasAimed ~= false then
    local when = spellReadyTime(state, SPELLS.AIMED, now)
    candidates[#candidates + 1] = { key = SPELLS.AIMED, readyAt = when }
  end

  if #candidates == 0 then
    return nil
  end

  table.sort(candidates, function(a, b)
    if a.readyAt == b.readyAt then
      -- Prefer earlier priority list order on ties.
      local order = { [SPELLS.MARK] = 1, [SPELLS.STING] = 2, [SPELLS.HAWK] = 3, [SPELLS.ARCANE] = 3, [SPELLS.AIMED] = 4 }
      return (order[a.key] or 99) < (order[b.key] or 99)
    end
    return a.readyAt < b.readyAt
  end)

  local best = candidates[1]
  local ready = best.readyAt <= now + 0.05 and gcdReady(state, now)
  -- Recheck: if best.readyAt is in the future, it's a wait.
  if best.readyAt > now + 0.05 then
    ready = false
  end

  return {
    key = best.key,
    ready = ready,
    readyAt = best.readyAt,
    wait = not ready,
  }
end

--- Apply a cast to a state copy (for look-ahead).
function Priority.applyCast(state, key, castTime, now)
  now = now or castTime
  local t = timings(state)
  state.lastCast = state.lastCast or {}
  state.lastCast[key] = castTime

  if key == SPELLS.HAWK or key == SPELLS.ARCANE then
    state.lastShared = castTime
  end

  if key == SPELLS.AIMED then
    state.castingKey = SPELLS.AIMED
    state.castingUntil = castTime + t.aimed_cast
    state.gcdUntil = castTime + t.gcd
  else
    state.castingKey = nil
    state.castingUntil = castTime
    state.gcdUntil = castTime + t.gcd
  end

  if key == SPELLS.MARK or key == SPELLS.STING then
    local guid = state.targetGUID or "target"
    state.debuffs = state.debuffs or {}
    state.debuffs[guid] = state.debuffs[guid] or {}
    local dur = (key == SPELLS.MARK) and t.mark_duration or t.sting_duration
    state.debuffs[guid][key] = castTime + dur
    -- Look-ahead must override live CDM "down" or every queue slot stays Mark/Sting.
    -- Only touch cdm when the table already exists (copied from live state); do not
    -- invent one that would mask timer expiry in pure-timer sims/tests.
    if state.cdm then
      state.cdm[key] = true
    end
  end

  if key == SPELLS.HAWK then
    state.hawks = state.hawks or {}
    -- Simple sim: add/replace hawk with expiry from cast.
    local slot = nil
    for i = 1, 2 do
      if not state.hawks[i] or not state.hawks[i].exp or state.hawks[i].exp <= castTime then
        slot = i
        break
      end
    end
    if not slot then
      -- Replace older
      local older, olderAt = 1, math.huge
      for i = 1, 2 do
        local h = state.hawks[i]
        if h and h.castAt and h.castAt < olderAt then
          older, olderAt = i, h.castAt
        end
      end
      slot = older
    end
    state.hawks[slot] = {
      castAt = castTime,
      exp = castTime + t.hawk_lifetime,
    }
  end

  return state
end

--- Look ahead: next spell plus up to `depth` following suggestions.
function Priority.queue(state, now, depth)
  depth = depth or 2
  now = now or 0
  local results = {}
  local sim = copyTable(state)
  local t = now

  for i = 1, depth + 1 do
    local sug = Priority.evaluateAt(sim, t)
    if not sug then break end
    results[#results + 1] = sug
    -- Advance to when this cast happens, apply it, then continue after GCD/cast.
    local castAt = math.max(t, sug.readyAt)
    Priority.applyCast(sim, sug.key, castAt, castAt)
    local tm = timings(sim)
    if sug.key == SPELLS.AIMED then
      t = castAt + tm.aimed_cast
    else
      t = castAt + tm.gcd
    end
  end

  return results
end

--- Cooldown-row readiness for Bestial Wrath / Rapid Fire.
function Priority.cooldownRow(state, now)
  now = now or 0
  local row = {}
  for _, key in ipairs(Data.COOLDOWN_ROW) do
    local when = readyAt(state, key, now)
    row[#row + 1] = {
      key = key,
      ready = when <= now + 0.05,
      readyAt = when,
    }
  end
  return row
end

Priority.copyTable = copyTable
Priority.hawksUp = hawksUp
Priority.sharedChoice = sharedChoice
Priority.isReady = isReady
