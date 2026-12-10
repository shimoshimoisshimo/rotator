local ADDON_NAME, ns = ...

ns.Hawks = ns.Hawks or {}
local Hawks = ns.Hawks
local Data = ns.Data

local MAX = 2

local function defaults()
  return Data and Data.DEFAULTS or {
    hawk_lifetime = 18,
    hawk_link_window = 5,
    hawk_retire_window = 6,
    hawk_arrival_timeout = 5,
  }
end

--- Create a fresh tracker state.
function Hawks.new(opts)
  opts = opts or {}
  return {
    active = {},       -- [1]=hawk1, [2]=hawk2; each { castAt, exp, dur, totem, pending, tentative, linkAt }
    retired = {},      -- slot -> time vacated
    lifetime = opts.lifetime or defaults().hawk_lifetime,
    linkWindow = opts.linkWindow or defaults().hawk_link_window,
    retireWindow = opts.retireWindow or defaults().hawk_retire_window,
    arrivalTimeout = opts.arrivalTimeout or defaults().hawk_arrival_timeout,
    log = {},          -- decision log for probe / tests
  }
end

local function log(tracker, msg)
  tracker.log[#tracker.log + 1] = msg
end

local function countActive(tracker, now)
  local n = 0
  for i = 1, MAX do
    local h = tracker.active[i]
    if h then
      if h.pending then
        n = n + 1
      elseif h.exp and h.exp > now then
        n = n + 1
      end
    end
  end
  return n
end

local function pickSlot(tracker)
  for i = 1, MAX do
    if not tracker.active[i] then return i end
  end
  local oldest, oldestAt = 1, math.huge
  for i = 1, MAX do
    local h = tracker.active[i]
    if h and h.castAt and h.castAt < oldestAt then
      oldest, oldestAt = i, h.castAt
    end
  end
  return oldest
end

local function retire(tracker, h, now)
  if h and h.totem then
    tracker.retired[h.totem] = now
  end
end

local function startHawk(h, now)
  h.pending = nil
  h.exp = now + h.dur
end

--- Drop expired hawks; start pending ones after arrival timeout.
function Hawks.prune(tracker, now)
  for i = 1, MAX do
    local h = tracker.active[i]
    if h then
      if h.pending then
        if now - h.castAt >= tracker.arrivalTimeout then
          startHawk(h, now)
          h.exp = h.castAt + h.dur
          log(tracker, string.format("Hawk %d: no totem within %.0fs, timer from cast", i, tracker.arrivalTimeout))
        end
      elseif not h.exp or h.exp <= now then
        retire(tracker, h, now)
        tracker.active[i] = nil
        log(tracker, string.format("Hawk %d expired", i))
      end
    end
  end
end

--- Player cast Summon Hawk at `now`.
function Hawks.onCast(tracker, now, dur)
  dur = dur or tracker.lifetime
  Hawks.prune(tracker, now)
  local slot = pickSlot(tracker)
  local replaced = tracker.active[slot] ~= nil
  retire(tracker, tracker.active[slot], now)
  tracker.active[slot] = {
    pending = true,
    castAt = now,
    dur = dur,
    exp = now + dur, -- provisional until arrival
  }
  if replaced then
    log(tracker, string.format("cast -> Hawk %d (%.0fs), replaced oldest", slot, dur))
  else
    log(tracker, string.format("cast -> Hawk %d (%.0fs)", slot, dur))
  end
  return slot
end

local function linkHawk(tracker, i, slot, now, start, dur, tentative)
  local h = tracker.active[i]
  if not h then return end
  h.totem = slot
  h.linkAt = now
  h.tentative = tentative or nil
  h.pending = nil
  local d = (dur and dur > 0) and dur or h.dur
  h.dur = d
  if start and dur and dur > 0 and start + dur > now then
    h.exp = start + dur
  else
    h.exp = now + d
  end
end

local function findLinked(tracker, slot)
  for i = 1, MAX do
    local h = tracker.active[i]
    if h and h.totem == slot then return i, h end
  end
  return nil, nil
end

local function findCandidate(tracker, now)
  local cand, candAt
  for i = 1, MAX do
    local h = tracker.active[i]
    if h and not h.totem and now - h.castAt <= tracker.linkWindow then
      if not candAt or h.castAt > candAt then
        cand, candAt = i, h.castAt
      end
    end
  end
  return cand
end

local function findGuess(tracker, now, excludeSlot)
  for i = 1, MAX do
    local h = tracker.active[i]
    if h and h.tentative and h.totem ~= excludeSlot and now - (h.linkAt or 0) <= tracker.linkWindow then
      return i
    end
  end
  return nil
end

--- Totem slot `slot` changed at `now`.
-- readable: nil = hidden (combat), true = hawk present with optional start/dur, false = empty / not hawk
function Hawks.onTotemChanged(tracker, now, slot, readable, start, dur)
  if not slot then return end
  Hawks.prune(tracker, now)

  local wasRetired = tracker.retired[slot] and (now - tracker.retired[slot] <= tracker.retireWindow)
  if tracker.retired[slot] and not wasRetired then
    tracker.retired[slot] = nil
  end

  local linkedBar, linked = findLinked(tracker, slot)
  local linkedTentative = linked and linked.tentative and (now - (linked.linkAt or 0) <= tracker.linkWindow)
  local guessBar = findGuess(tracker, now, slot)
  local cand = findCandidate(tracker, now)

  -- Readable out of combat: trust the game.
  if readable == false then
    if linkedTentative then
      linked.totem, linked.tentative, linked.linkAt = nil, nil, nil
      log(tracker, string.format("slot %d was old hawk leaving", slot))
    elseif linkedBar then
      tracker.active[linkedBar] = nil
      log(tracker, string.format("Hawk %d gone (slot %d empty)", linkedBar, slot))
    end
    tracker.retired[slot] = nil
    return
  end

  if readable == true then
    tracker.retired[slot] = nil
    if linkedTentative then
      linkHawk(tracker, linkedBar, slot, now, start, dur, false)
      log(tracker, string.format("Hawk %d confirmed in slot %d", linkedBar, slot))
    elseif cand then
      if linkedBar then tracker.active[linkedBar] = nil end
      linkHawk(tracker, cand, slot, now, start, dur, false)
      log(tracker, string.format("Hawk %d arrived (slot %d)", cand, slot))
    end
    return
  end

  -- Hidden in combat: infer from slot change timing.
  if linkedTentative then
    linkHawk(tracker, linkedBar, slot, now, nil, nil, false)
    tracker.retired[slot] = nil
    log(tracker, string.format("Hawk %d arrived in slot %d (after old left)", linkedBar, slot))
    return
  end

  if linkedBar then
    tracker.active[linkedBar] = nil
    log(tracker, string.format("Hawk %d gone (slot %d changed)", linkedBar, slot))
    return
  end

  if wasRetired then
    if cand then
      linkHawk(tracker, cand, slot, now, nil, nil, true)
      log(tracker, string.format("Hawk %d tentatively in slot %d", cand, slot))
    end
    tracker.retired[slot] = nil
    return
  end

  if guessBar then
    linkHawk(tracker, guessBar, slot, now, nil, nil, false)
    log(tracker, string.format("Hawk %d moved to slot %d", guessBar, slot))
  elseif cand then
    linkHawk(tracker, cand, slot, now, nil, nil, false)
    log(tracker, string.format("Hawk %d arrived (slot %d)", cand, slot))
  end
end

--- Snapshot of hawk records for Priority (exp / castAt only).
function Hawks.snapshot(tracker, now)
  Hawks.prune(tracker, now)
  local out = {}
  for i = 1, MAX do
    local h = tracker.active[i]
    if h then
      out[i] = {
        castAt = h.castAt,
        exp = h.exp,
        pending = h.pending,
        totem = h.totem,
      }
    end
  end
  return out
end

function Hawks.countUp(tracker, now, margin)
  margin = margin or (Data and Data.DEFAULTS.hawk_margin) or 1
  Hawks.prune(tracker, now)
  local n = 0
  for i = 1, MAX do
    local h = tracker.active[i]
    if h and h.exp and (h.exp - now) >= margin then
      n = n + 1
    elseif h and h.pending then
      -- Pending hawk counts as up (about to arrive).
      n = n + 1
    end
  end
  return n
end

function Hawks.clear(tracker)
  tracker.active = {}
  tracker.retired = {}
  log(tracker, "cleared")
end

Hawks.countActive = countActive
