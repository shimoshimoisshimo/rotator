local ADDON_NAME, ns = ...

ns.Priority = ns.Priority or {}
local Priority = ns.Priority
local Data = ns.Data

local SPELLS = Data.SPELLS

-- Defined later; Sniper range checks need the press/finish times.
local spellReadyTime, isCastTime, finishTime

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

-- Look-ahead only mutates a few bags. Share timings and scalar fields.
local function copySimState(state)
  if type(state) ~= "table" then return state end
  local out = {}
  for k, v in pairs(state) do
    out[k] = v
  end
  if type(state.lastCast) == "table" then out.lastCast = copyTable(state.lastCast) end
  if type(state.debuffs) == "table" then out.debuffs = copyTable(state.debuffs) end
  if type(state.hawks) == "table" then out.hawks = copyTable(state.hawks) end
  if type(state.cdm) == "table" then out.cdm = copyTable(state.cdm) end
  if type(state.range) == "table" then out.range = copyTable(state.range) end
  if type(state.oom) == "table" then out.oom = copyTable(state.oom) end
  if type(state.otherTraps) == "table" then out.otherTraps = copyTable(state.otherTraps) end
  if type(state.markImmune) == "table" then out.markImmune = copyTable(state.markImmune) end
  if type(state.stingImmune) == "table" then out.stingImmune = copyTable(state.stingImmune) end
  if type(state.stingAnswers) == "table" then out.stingAnswers = copyTable(state.stingAnswers) end
  return out
end

local function timings(state)
  local t = state and state.timings
  if not t or not t.gcd then
    return Data.DEFAULTS
  end
  return t
end

local function isSharedShot(key)
  return key == SPELLS.AIMED or key == SPELLS.MULTI
end

local function shotCastAt(state, key)
  local last = state.lastCast and state.lastCast[key]
  if type(last) == "number" then return last end
  return nil
end

--- Later of Aimed Shot and Multi-Shot. The cooldown length belongs to that press.
local function latestShotPress(state)
  local aimedAt = shotCastAt(state, SPELLS.AIMED)
  local multiAt = shotCastAt(state, SPELLS.MULTI)
  if aimedAt and multiAt then
    if multiAt > aimedAt then return multiAt, SPELLS.MULTI end
    return aimedAt, SPELLS.AIMED
  end
  if aimedAt then return aimedAt, SPELLS.AIMED end
  if multiAt then return multiAt, SPELLS.MULTI end
  return nil, nil
end

--- Both spells stay down until every press of either has finished its own cooldown.
local function shotSharedReady(state, now)
  local t = timings(state)
  local aimedAt = shotCastAt(state, SPELLS.AIMED)
  local multiAt = shotCastAt(state, SPELLS.MULTI)
  if not aimedAt and not multiAt then return now end
  local ready = now
  if aimedAt then
    local at = aimedAt + (t.aimed_cd or 6)
    if at > ready then ready = at end
  end
  if multiAt then
    local at = multiAt + (t.multi_cd or 10)
    if at > ready then ready = at end
  end
  return ready
end

local function validAlert(alert)
  return type(alert) == "table" and type(alert.readyAt) == "number" and type(alert.at) == "number"
end

--- Essential alerts. A shared shot uses the alert for the spell that was pressed,
-- so Multi-Shot's tooltip does not lengthen an Aimed Shot press.
local function alertFor(state, key)
  local alerts = state.cdAlert
  if not isSharedShot(key) then
    local alert = type(alerts) == "table" and alerts[key]
    if validAlert(alert) then return alert end
    return nil
  end
  if type(alerts) ~= "table" then return nil end
  local _, pressed = latestShotPress(state)
  if pressed then
    local alert = alerts[pressed]
    if validAlert(alert) then return alert end
    return nil
  end
  local aimed, multi = alerts[SPELLS.AIMED], alerts[SPELLS.MULTI]
  if validAlert(aimed) and validAlert(multi) then
    if multi.at > aimed.at then return multi end
    return aimed
  end
  if validAlert(aimed) then return aimed end
  if validAlert(multi) then return multi end
  return nil
end

local function fromCast(state, key, now)
  local t = timings(state)

  -- Marksmanship Arcane is its own cooldown. BM Arcane shares with Summon Hawk.
  if key == SPELLS.ARCANE and state.spec == "mm" then
    local last = state.lastCast and state.lastCast[key]
    if not last then return now end
    return last + (t.arcane_cd or t.shared_cd or 6)
  end

  -- Hawk and Arcane share one cooldown; check that even if this key was never cast.
  if key == SPELLS.HAWK or key == SPELLS.ARCANE then
    local shared = state.lastShared
    -- nil = never used (ready). 0 is a real cast time at pull and must count.
    if shared == nil then return now end
    return shared + t.shared_cd
  end

  -- Aimed Shot and Multi-Shot share one cooldown. Either press locks both.
  if isSharedShot(key) then
    return shotSharedReady(state, now)
  end

  -- Stance swaps share one category cooldown.
  if key == SPELLS.BATTLE_STANCE or key == SPELLS.BERSERKER_STANCE then
    local lastStance = state.lastStance
    if type(lastStance) ~= "number" then
      lastStance = state.lastCast and (state.lastCast[SPELLS.BATTLE_STANCE] or state.lastCast[SPELLS.BERSERKER_STANCE])
    end
    if type(lastStance) ~= "number" then return now end
    return lastStance + (t.stance_cd or 1)
  end

  local last = state.lastCast and state.lastCast[key]
  if not last then return now end

  if key == SPELLS.SNIPER then
    return last + (t.sniper_cd or 15)
  end
  if key == SPELLS.BESTIAL_WRATH then
    return last + t.bestial_wrath_cd
  end
  if key == SPELLS.RAPID_FIRE then
    return last + t.rapid_fire_cd
  end
  if key == SPELLS.ELUNES_LIGHT then
    return last + (t.elunes_light_cd or 180)
  end

  -- Survival melee / Fury warrior cooldowns.
  local field = Data.COOLDOWN_FIELDS[key]
  local cd = field and (t[field] or Data.DEFAULTS[field])
  if type(cd) == "number" then
    return last + cd
  end
  return last
end

-- Time of the cast that the fallback cooldown is counting from.
local function castStamp(state, key)
  if key == SPELLS.HAWK or (key == SPELLS.ARCANE and state.spec ~= "mm") then
    return state.lastShared
  end
  if isSharedShot(key) then
    return latestShotPress(state)
  end
  return state.lastCast and state.lastCast[key]
end

local ownReadyAt

--- Ready time from casts and Essential Cooldowns alerts. Immolation Trap also
-- waits for every other trap's cooldown, whichever source said so.
local function readyAt(state, key, now)
  local ready = ownReadyAt(state, key, now)
  if key == SPELLS.IMMOLATION_TRAP then
    local others = state.otherTrapUntil
    if type(others) == "number" and others > ready then ready = others end
  end
  return ready
end

--- True when an Essential Cooldowns alert should not hide a rotational spell.
-- Stale or reused viewer slots can leave a readyAt far beyond this spell's CD;
-- with Serpent Sting toggled off that made Marksmanship fall through to Sniper only.
local function alertLooksStale(state, key, castReady, alert, now, castAt)
  if type(alert.readyAt) ~= "number" then return true end
  if alert.readyAt <= now + 0.05 then return false end
  local field = Data.COOLDOWN_FIELDS and Data.COOLDOWN_FIELDS[key]
  local cd = field and (timings(state)[field] or (Data.DEFAULTS and Data.DEFAULTS[field]))
  if type(cd) ~= "number" then cd = 15 end
  -- Longer wait than this spell's cooldown allows (wrong slot / never cleared).
  if alert.readyAt > castReady + cd + 0.5 then return true end
  -- We pressed this spell and its cast CD is done; a lingering OnCooldown is wrong.
  -- (No cast stamp: trust a normal-length alert — reload mid-cooldown.)
  if type(castAt) == "number" and castReady <= now + 0.05 then return true end
  return false
end

ownReadyAt = function(state, key, now)
  local castReady = fromCast(state, key, now)
  local alert = alertFor(state, key)
  if not alert then
    return castReady
  end
  local castAt = castStamp(state, key)
  -- A later press, including one the queue only simulated, has not been alerted yet.
  if type(castAt) == "number" and castAt > alert.at + 0.05 then
    return castReady
  end
  -- The alert already said ready, and the cast landed on that same moment.
  if type(castAt) == "number" and alert.readyAt <= alert.at + 0.05 and castAt >= alert.at - 0.05 then
    return castReady
  end
  -- Available (readyAt ≈ at) that fires too soon after a press is stale: Essential
  -- Cooldowns can leave Available when OnCooldown never published. A later Available
  -- still beats the cast clock (talent-shortened CDs). Finished OnCooldown countdowns
  -- (readyAt well after at) are unchanged. Rotational shots need a stricter floor
  -- so Sniper's 15s CD is not cleared by Available a couple seconds after the cast;
  -- long utility CDs (Rapid Fire) still trust a later Available over a wrong cast clock.
  local function earlyAvailableIgnored()
    if alert.readyAt > alert.at + 0.05 then return false end
    if type(castAt) ~= "number" or castReady <= now + 0.05 then return false end
    local field = Data.COOLDOWN_FIELDS and Data.COOLDOWN_FIELDS[key]
    local cd = field and (timings(state)[field] or (Data.DEFAULTS and Data.DEFAULTS[field]))
    if type(cd) ~= "number" then cd = 6 end
    local rotational = key == SPELLS.ARCANE or key == SPELLS.AIMED or key == SPELLS.MULTI
      or key == SPELLS.SNIPER or key == SPELLS.HAWK
    local earliest = rotational and (castAt + math.max(1.6, cd * 0.5))
      or (castAt + math.min(1.6, cd * 0.4))
    return alert.at < earliest - 0.0001
  end

  if not isSharedShot(key) then
    if alertLooksStale(state, key, castReady, alert, now, castAt) then
      return castReady
    end
    if earlyAvailableIgnored() then
      return castReady
    end
    return alert.readyAt
  end
  -- The alert times the spell that was pressed. The other spell's lockout still holds both.
  local otherReady = now
  local _, pressed = latestShotPress(state)
  local t = timings(state)
  if pressed == SPELLS.MULTI then
    local aimedAt = shotCastAt(state, SPELLS.AIMED)
    if aimedAt then otherReady = aimedAt + (t.aimed_cd or 6) end
  elseif pressed == SPELLS.AIMED then
    local multiAt = shotCastAt(state, SPELLS.MULTI)
    if multiAt then otherReady = multiAt + (t.multi_cd or 10) end
  end
  local alertReady = alert.readyAt
  if alertLooksStale(state, key, castReady, alert, now, castAt) or earlyAvailableIgnored() then
    alertReady = castReady
  end
  if alertReady > otherReady then return alertReady end
  return otherReady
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

-- Combat text can arrive a little before UNIT_SPELLCAST_SUCCEEDED.
local STING_ANSWER_EARLY = 0.25

local function schoolAllowsSting(school)
  -- Nil school is unread (often secret): keep the match, timing still has to fit.
  -- A plain mask without the Nature bit (8) is some other spell.
  if type(school) ~= "number" then return true end
  return school % 16 >= 8
end

local function clearStingTimer(state, guid)
  local bag = state.debuffs and guid and state.debuffs[guid]
  if bag then bag[SPELLS.STING] = nil end
end

function Priority.stingIsImmune(state)
  local guid = state and state.targetGUID
  if not guid then return false end
  local bag = state.stingImmune
  return bag ~= nil and bag[guid] == true
end

function Priority.markIsImmune(state)
  local guid = state and state.targetGUID
  if not guid then return false end
  local bag = state.markImmune
  return bag ~= nil and bag[guid] == true
end

-- How long the tracked bar has to show Mark or Sting after the cast.
local BAR_SHOW_WAIT = 2

local function watchOpen(state, key, now)
  local watch = state.debuffWatch and state.debuffWatch[key]
  return watch ~= nil and (now or 0) < watch.untilAt
end

--- Remember a Mark or Sting cast so a tracked bar that never lights can blacklist it.
function Priority.noteDebuffCast(state, key, guid, now)
  if key ~= SPELLS.MARK and key ~= SPELLS.STING then return end
  now = now or 0
  state.debuffWatch = state.debuffWatch or {}
  state.debuffWatch[key] = {
    guid = guid or state.targetGUID or "current",
    at = now,
    untilAt = now + BAR_SHOW_WAIT,
  }
end

local function rememberImmune(state, key, guid)
  if not guid then return end
  local field = (key == SPELLS.STING) and "stingImmune" or "markImmune"
  state[field] = state[field] or {}
  state[field][guid] = true
  local bag = state.debuffs and state.debuffs[guid]
  if bag then bag[key] = nil end
end

--- Close watches whose bar appeared, and blacklist a cast whose bar stayed down.
-- Returns the spell key when a target was just marked immune.
function Priority.resolveDebuffBars(state, now)
  local watches = state.debuffWatch
  if not watches then return nil end
  now = now or 0
  local found
  for _, key in ipairs({ SPELLS.MARK, SPELLS.STING }) do
    local watch = watches[key]
    if watch then
      local guid = state.targetGUID
      if guid and watch.guid ~= guid and watch.guid ~= "current" then
        watches[key] = nil
      else
        local shown = state.cdm and state.cdm[key]
        if shown == true then
          watches[key] = nil
        elseif now >= watch.untilAt and shown == false then
          local id = (watch.guid ~= "current" and watch.guid) or guid
          rememberImmune(state, key, id)
          watches[key] = nil
          found = key
        elseif now >= watch.untilAt then
          watches[key] = nil
        end
      end
    end
  end
  return found
end

--- Apply one target combat-text result to an open Serpent Sting watch.
-- Returns "immune", "resist", or nil.
function Priority.applyStingAnswer(state, action, school, now)
  local watch = state.stingWatch
  if not watch then return nil end
  now = now or 0
  if now < watch.at - STING_ANSWER_EARLY or now > watch.untilAt then return nil end
  if action ~= "IMMUNE" and action ~= "RESIST" then return nil end
  if not schoolAllowsSting(school) then return nil end
  clearStingTimer(state, watch.guid)
  state.stingWatch = nil
  state.stingPending = nil
  if state.debuffWatch then state.debuffWatch[SPELLS.STING] = nil end
  if action == "IMMUNE" then
    state.stingImmune = state.stingImmune or {}
    state.stingImmune[watch.guid] = true
    return "immune"
  end
  return "resist"
end

--- Remember a result that arrived before the cast event, or apply one during the watch.
function Priority.holdStingAnswer(state, action, school, now)
  if action ~= "IMMUNE" and action ~= "RESIST" then return nil end
  now = now or 0
  if state.stingWatch then
    return Priority.applyStingAnswer(state, action, school, now)
  end
  state.stingPending = { action = action, school = school, at = now }
  return nil
end

--- Open the match window for a Serpent Sting cast. Consumes a result from just before it.
function Priority.noteStingCast(state, guid, now)
  now = now or 0
  local window = timings(state).sting_answer or Data.DEFAULTS.sting_answer or 1.5
  state.stingWatch = {
    guid = guid or "current",
    at = now,
    untilAt = now + window,
  }
  local pending = state.stingPending
  state.stingPending = nil
  if pending and pending.at and (now - pending.at) <= STING_ANSWER_EARLY and (now - pending.at) >= -0.05 then
    return Priority.applyStingAnswer(state, pending.action, pending.school, pending.at)
  end
  return nil
end

local function debuffExpiresAt(state, key)
  if type(state) ~= "table" then return nil end
  local guid = state.targetGUID
  if not guid then return nil end
  local bag = state.debuffs and state.debuffs[guid]
  local exp = bag and bag[key]
  if type(exp) == "number" then return exp end
  return nil
end

--- True while the debuff should still be treated as covering the target (no refresh yet).
local function targetDebuffUp(state, key, now)
  -- CDM "down" wins: resist / early drop.
  if state.cdm and state.cdm[key] == false then
    return false
  end
  local exp = debuffExpiresAt(state, key)
  if exp ~= nil then
    return exp > now
  end
  if state.cdm and state.cdm[key] == true then
    return true
  end
  return false
end

--- True when we should press Mark/Sting now (missing, or Sting inside refresh window).
local function debuffNeedsApply(state, key, now, refreshWithin)
  refreshWithin = refreshWithin or 0
  -- The cast just went out. Wait for the tracked bar before asking again.
  if watchOpen(state, key, now) then return false end
  -- Hunter's Mark read straight off the target wins over timers and bars.
  if key == SPELLS.MARK and state.markOnTarget ~= nil then
    return state.markOnTarget == false
  end
  -- CDM down → apply.
  if state.cdm and state.cdm[key] == false then
    return true
  end
  local exp = debuffExpiresAt(state, key)
  if exp ~= nil then
    -- Proactive: show Sting while rem <= refreshWithin so it doesn't snap in off a CD.
    return exp <= now + refreshWithin
  end
  -- No cast timer: CDM up means leave it (no remaining time to peek); else apply.
  if state.cdm and state.cdm[key] == true then
    return false
  end
  return true
end

--- Remaining seconds on cast-timer debuff, or nil.
local function debuffRemaining(state, key, now)
  local exp = debuffExpiresAt(state, key)
  if exp == nil then return nil end
  return exp - now
end

--- Still ticking (rem > 0) but inside the early-show window — don't press yet.
local function debuffExpiring(state, key, now, refreshWithin)
  local rem = debuffRemaining(state, key, now)
  if rem == nil then return false, nil end
  if rem > 0 and rem <= (refreshWithin or 0) then
    return true, rem
  end
  return false, rem
end

--- alive = hawks still past the press point; covered = hawks with at least hawk_refresh left.
-- soonest is seconds until the next press, for a hawk already inside the window.
local function hawkWindows(state, now)
  local t = timings(state)
  local margin = t.hawk_margin or 1
  local refresh = t.hawk_refresh or 5.4
  local alive, covered, soonest = 0, 0, nil
  if type(state) ~= "table" then return alive, covered, soonest end
  local hawks = state.hawks or {}
  for i = 1, 2 do
    local h = hawks[i]
    if h and h.exp then
      local rem = h.exp - now
      if rem >= margin then
        alive = alive + 1
        if rem >= refresh then
          covered = covered + 1
        else
          local untilPress = rem - margin
          if untilPress > 0 and (not soonest or untilPress < soonest) then
            soonest = untilPress
          end
        end
      end
    end
  end
  return alive, covered, soonest
end

local function hawksUp(state, now)
  local alive = hawkWindows(state, now)
  return alive
end

--- Seconds until an amber hawk becomes the press, or nil when it is not previewing.
function Priority.hawkExpiresIn(state, now)
  local alive, covered, soonest = hawkWindows(state, now or 0)
  if alive >= 2 and covered < 2 then return soonest end
  return nil
end

--- Sniper Shot's range buff: next 3 shots reach 45 yd for 10s after it lands.
local SNIPER_RANGE_SHOTS = {
  [SPELLS.STING] = true,
  [SPELLS.ARCANE] = true,
  [SPELLS.AIMED] = true,
  [SPELLS.MULTI] = true,
}

local function sniperRangeUntil(state)
  local untilAt = state and state.sniperRangeUntil
  if type(untilAt) == "number" then return untilAt end
  return 0
end

function Priority.sniperRangeActive(state, now)
  now = now or (state and state.evalNow) or 0
  if not state then return false end
  local charges = state.sniperRangeCharges
  if type(charges) == "number" and charges <= 0 then return false end
  if sniperRangeUntil(state) > now then return true end
  if state.cdm and state.cdm[SPELLS.SNIPER] == true then return true end
  return false
end

--- True when this shot can use the 45 yd window: buff up, and it would still
-- be up when the shot goes off (press for instants, end of cast for Aimed).
local function sniperRangeCovers(state, key, now)
  if not SNIPER_RANGE_SHOTS[key] then return false end
  now = now or (state and state.evalNow) or 0
  if not Priority.sniperRangeActive(state, now) then return false end
  local untilAt = sniperRangeUntil(state)
  if untilAt <= 0 then return true end -- CDM says up; remaining time unknown
  local when
  if isCastTime(key) then
    when = finishTime(state, key, now)
  else
    when = spellReadyTime(state, key, now)
  end
  return untilAt + 0.05 >= when
end

--- While the buff is up, past Auto Shot but still inside Sniper's 45 yd,
-- treat the boosted shots as in range for the HUD snapshot.
function Priority.applySniperRange(state, now)
  local range = state and state.range
  if not range or type(range.inRange) ~= "table" then return end
  now = now or 0
  if range.shoot == true or range.band ~= "far" then return end
  if range.inRange[SPELLS.SNIPER] ~= true then return end
  if not Priority.sniperRangeActive(state, now) then return end
  for key in pairs(SNIPER_RANGE_SHOTS) do
    range.inRange[key] = true
  end
end

--- Stamp the range buff when Sniper lands, and spend a charge on each boosted shot.
function Priority.noteSniperRangeCast(state, key, at)
  if not state or not key then return end
  at = at or 0
  local t = timings(state)
  if key == SPELLS.SNIPER then
    state.sniperRangeUntil = at + (t.sniper_range_duration or 10)
    state.sniperRangeCharges = t.sniper_range_charges or 3
    state.sniperRangeHold = true
    return
  end
  if not SNIPER_RANGE_SHOTS[key] then return end
  if not Priority.sniperRangeActive(state, at) then return end
  local charges = (state.sniperRangeCharges or 0) - 1
  state.sniperRangeCharges = charges
  if charges <= 0 then
    state.sniperRangeUntil = 0
    state.sniperRangeCharges = 0
  end
end

--- true if usable at current range. nil/missing range data = assume in range (offline tests).
local function spellInRange(state, key)
  local range = state.range
  if not range then return true end
  local now = state.evalNow or 0

  -- Auto Shot window includes deadzone shots even when a big hitbox also
  -- reports melee. Only suppress them when Auto Shot itself is false.
  if Data.HAS_DEADZONE and Data.HAS_DEADZONE[key] then
    if range.shoot == true then
      -- in the 8–35 yd window
    elseif range.shoot == false then
      -- Past 35 yd: only while Sniper's range buff still covers this shot.
      if range.band == "far" and range.inRange and range.inRange[SPELLS.SNIPER]
          and sniperRangeCovers(state, key, now) then
        return true
      end
      return false
    else
      local band = range.band
      if band == "dead" or band == "melee" then return false end
      if band == "far" then
        if range.inRange and range.inRange[SPELLS.SNIPER] and sniperRangeCovers(state, key, now) then
          return true
        end
        return false
      end
    end
  end

  -- Sniper shares the 8 yd minimum with Auto Shot, but can reach past 35 yd.
  if key == SPELLS.SNIPER then
    if range.shoot == true then
      -- same minimum as Auto Shot while that window is open
    elseif range.band == "dead" or range.band == "melee" then
      return false
    end
  end

  local r = range.inRange
  if not r then return true end
  local v = r[key]
  if v == nil then return true end
  return v and true or false
end

--- Shared slot, plus amber seconds when Hawk is only an early preview.
-- Preview is nil for a real Hawk press or for Arcane.
-- Any hawk under hawk_refresh shows Hawk so the refresh is not clipped.
local function sharedChoice(state, now)
  local alive, covered, soonest = hawkWindows(state, now)
  if alive < 2 then
    return SPELLS.HAWK, nil
  end
  -- Both still past the press point, but one has less than hawk_refresh left.
  if covered < 2 then
    return SPELLS.HAWK, soonest
  end
  -- Two hawks covered → Arcane, unless Arcane is deadzone/OOR (Hawk has no min range).
  if not spellInRange(state, SPELLS.ARCANE) and state.hasHawk ~= false then
    return SPELLS.HAWK, nil
  end
  return SPELLS.ARCANE, nil
end

local function isOffGcd(key)
  return Data.OFF_GCD and Data.OFF_GCD[key] == true
end

local function isMoveKey(key)
  return key == SPELLS.WALK_IN or key == SPELLS.BACK_OUT
end
Priority.isMoveKey = isMoveKey

spellReadyTime = function(state, key, now)
  -- Raptor Strike waits for its own cooldown only; it goes off on the next swing.
  if isOffGcd(key) then
    return math.max(now, readyAt(state, key, now))
  end
  if isMoveKey(key) then
    return nextGcdTime(state, now)
  end
  local free = nextGcdTime(state, now)
  local cd = readyAt(state, key, now)
  return math.max(free, cd)
end

-- Cast time of Aimed / Sniper at `at`, or nil for a GCD spell.
-- Rapid Fire is ranged attack speed: while it still covers the cast, that
-- portion runs at 1 + haste. Time after the buff falls off is full speed.
-- The global cooldown is not attack speed and stays at its normal length.
local function castLength(state, key, at)
  local tm = timings(state)
  local base
  if key == SPELLS.AIMED then base = tm.aimed_cast or 2
  elseif key == SPELLS.SNIPER then base = tm.sniper_cast or 4
  else return nil end
  local untilAt = state and state.rapidFireUntil
  local haste = tm.rapid_fire_haste or 0
  at = at or 0
  if type(untilAt) ~= "number" or haste <= 0 or untilAt <= at then
    return base
  end
  local speed = 1 + haste
  local window = untilAt - at
  local done = window * speed
  if done >= base - 0.0001 then
    return base / speed
  end
  return window + (base - done)
end

isCastTime = function(key)
  return key == SPELLS.AIMED or key == SPELLS.SNIPER
end

--- Aimed Shot's cast occupies the player, so starting it while Arcane Shot is
-- about to come up delays Arcane. Drop Aimed when Arcane can be cast before
-- that Aimed cast would finish.
local function holdAimedForArcane(state, now, candidates)
  if state.hasArcane == false or state.hasAimed == false then return end
  if not spellInRange(state, SPELLS.ARCANE) or not spellInRange(state, SPELLS.AIMED) then return end
  local arcaneListed = false
  for i = 1, #candidates do
    if candidates[i].key == SPELLS.ARCANE then arcaneListed = true end
  end
  if not arcaneListed then return end
  local aimedStart = spellReadyTime(state, SPELLS.AIMED, now)
  local arcaneStart = spellReadyTime(state, SPELLS.ARCANE, now)
  local cast = castLength(state, SPELLS.AIMED, aimedStart) or 2
  if arcaneStart >= aimedStart + cast - 0.0001 then return end
  for i = #candidates, 1, -1 do
    if candidates[i].key == SPELLS.AIMED then
      table.remove(candidates, i)
    end
  end
end

-- When this spell stops occupying the player if started at the earliest legal moment.
-- Includes the global cooldown and the spell's own cooldown, then the longer of
-- the cast and the GCD. A hasted Aimed Shot can end before the GCD does.
finishTime = function(state, key, now)
  local tm = timings(state)
  local start = spellReadyTime(state, key, now)
  local gcd = tm.gcd or 1.5
  local cast = castLength(state, key, start)
  local dur = cast or gcd
  if cast and cast < gcd then dur = gcd end
  return start + dur
end

--- "mm" when Marksmanship has strictly the most points, otherwise "bm".
-- Nil inputs mean the trees could not be read.
function Priority.specFromPoints(bm, mm, sv)
  if type(bm) ~= "number" or type(mm) ~= "number" or type(sv) ~= "number" then
    return nil
  end
  if mm > bm and mm > sv then return "mm" end
  return "bm"
end

--- Serpent Sting is in the plan: spell known and the player has not toggled it off.
local function stingTracked(state)
  return state.hasSting ~= false and state.trackSting ~= false
end

--- Absolute time Serpent Sting must be pressed, or nil when it is not tracked.
-- An expired cast stamp stays due now. CDM "up" must not hide it: that
-- boolean often stays true for a bit after the aura falls off.
local function stingDeadline(state, now)
  if not stingTracked(state) or Priority.stingIsImmune(state) then return nil end
  if state.hasHostileTarget == false or state.targetGUID == nil then return nil end
  if not spellInRange(state, SPELLS.STING) then return nil end
  if not watchOpen(state, SPELLS.STING, now) and state.cdm and state.cdm[SPELLS.STING] == false then
    return now
  end
  local exp = debuffExpiresAt(state, SPELLS.STING)
  if exp == nil then return nil end
  if exp <= now then return now end
  return exp
end

--- Absolute time the next Summon Hawk is due.
-- A missing hawk is due when the shared cooldown is up. Both up: margin before the older expiry.
local function hawkDeadline(state, now)
  if state.hasHawk == false then return nil end
  if not spellInRange(state, SPELLS.HAWK) then return nil end
  if hawksUp(state, now) < 2 then
    return readyAt(state, SPELLS.HAWK, now)
  end
  local margin = timings(state).hawk_margin or 1
  local soonest = nil
  local hawks = state.hawks or {}
  for i = 1, 2 do
    local h = hawks[i]
    if h and h.exp then
      local press = h.exp - margin
      if not soonest or press < soonest then soonest = press end
    end
  end
  if soonest and soonest < now then return now end
  return soonest
end

--- Evaluate the next spell to press.
-- Returns { key, ready, readyAt, wait } where ready is true if pressable now.
function Priority.evaluate(state, now)
  now = now or 0
  state = state or {}
  state.evalNow = now

  -- During Aimed or Sniper, show what follows after the cast lands.
  if isCastTime(state.castingKey) and (state.castingUntil or 0) > now then
    local sim = copySimState(state)
    -- Cast lockout ends at castingUntil; cooldown itself stamps on SUCCESS/land.
    sim.castingKey = nil
    sim.castingUntil = state.castingUntil
    sim.gcdUntil = math.max(sim.gcdUntil or 0, state.castingUntil)
    local follow = Priority.evaluateAt(sim, state.castingUntil)
    if follow then
      follow.duringCast = state.castingKey
      -- Expiry countdown must track wall clock, not the frozen cast-end sim time.
      if follow.key == SPELLS.STING then
        local refresh = (timings(state).sting_refresh or timings(state).gcd or 2)
        local expiring, rem = debuffExpiring(state, SPELLS.STING, now, refresh)
        follow.expiring = expiring
        follow.expiresIn = (rem and rem > 0) and rem or nil
        if expiring then follow.ready = false; follow.wait = true end
      elseif follow.key == SPELLS.HAWK then
        local rem = Priority.hawkExpiresIn(state, now)
        if rem then
          follow.expiring = true
          follow.expiresIn = rem
          follow.ready = false
          follow.wait = true
        end
      end
      return follow
    end
  end

  return Priority.evaluateAt(state, now)
end

--- Live seconds left on a cast-tracked target debuff (for HUD countdown).
function Priority.debuffRemaining(state, key, now)
  return debuffRemaining(state, key, now)
end

--- Snapshot for a Serpent Sting duration bar, or nil when the bar should hide.
-- remaining is seconds left on the cast timer. unknown is true when the tracked
-- bar says Sting is up but no cast was seen, so the bar cannot drain.
function Priority.stingDurationBar(state, now)
  if type(state) ~= "table" or state.fury then return nil end
  if not stingTracked(state) or Priority.stingIsImmune(state) then return nil end
  if state.targetGUID == nil then return nil end
  local t = timings(state)
  local duration = t.sting_duration or 15
  local refresh = t.sting_refresh or 2
  -- Tracked bar "down" wins over a leftover cast timer (resist / early drop).
  if state.cdm and state.cdm[SPELLS.STING] == false then
    return nil
  end
  local rem = debuffRemaining(state, SPELLS.STING, now)
  if rem ~= nil then
    if rem <= 0 then return nil end
    local frac = rem / duration
    if frac > 1 then frac = 1 end
    if frac < 0 then frac = 0 end
    return {
      remaining = rem,
      duration = duration,
      fraction = frac,
      expiring = rem <= refresh,
      unknown = false,
    }
  end
  -- No cast timer: Cooldown Manager only reports up/down, not remaining time.
  if state.cdm and state.cdm[SPELLS.STING] == true then
    return {
      remaining = nil,
      duration = duration,
      fraction = 1,
      expiring = false,
      unknown = true,
    }
  end
  return nil
end

local function presentSuggestion(state, now, candidates, order)
  if #candidates == 0 then return nil end

  -- Press-now in range first; then any press-now (walk into range) before an
  -- in-range wait — otherwise Sniper at 40 yd with 10s left beat ready Arcane
  -- that was only OOR. Waiting: prefer in-range, then soonest readyAt, then order.
  table.sort(candidates, function(a, b)
    local aPress = a.readyAt <= now + 0.05 and not a.expiring
    local bPress = b.readyAt <= now + 0.05 and not b.expiring
    local aGo = aPress and a.inRange
    local bGo = bPress and b.inRange
    if aGo ~= bGo then
      return aGo
    end
    if aPress ~= bPress then
      return aPress
    end
    if a.inRange ~= b.inRange then
      return a.inRange and not b.inRange
    end
    if a.readyAt ~= b.readyAt then
      return a.readyAt < b.readyAt
    end
    if a.expiring ~= b.expiring then
      return not a.expiring and b.expiring
    end
    return (order[a.key] or 99) < (order[b.key] or 99)
  end)

  local best = candidates[1]
  local ready = best.inRange and best.readyAt <= now + 0.05
    and (isOffGcd(best.key) or gcdReady(state, now))
  if best.readyAt > now + 0.05 or not best.inRange then
    ready = false
  end
  -- Still ticking: show as upcoming, not press-now (avoids clipping the last tick).
  if best.expiring then
    ready = false
  end

  return {
    key = best.key,
    ready = ready,
    readyAt = best.readyAt,
    wait = not ready,
    outOfRange = not best.inRange,
    rangeBand = state.range and state.range.band or nil,
    expiring = best.expiring and true or false,
    expiresIn = best.expiresIn,
  }
end

local function markDeadline(state, now)
  if state.hasMark == false or Priority.markIsImmune(state) then return nil end
  if state.hasHostileTarget == false or state.targetGUID == nil then return nil end
  if not spellInRange(state, SPELLS.MARK) then return nil end
  if debuffNeedsApply(state, SPELLS.MARK, now, 0) then return now end
  return nil
end

local function shotDeadline(state, key, now)
  if key == SPELLS.ARCANE and state.hasArcane == false then return nil end
  if key == SPELLS.AIMED and state.hasAimed == false then return nil end
  if not spellInRange(state, key) then return nil end
  return readyAt(state, key, now)
end

--- Marksmanship, matching the wowsims Turret in-combat order:
-- Mark, Sting, Arcane, Aimed, then Sniper as soon as it is ready when nothing
-- above can be pressed now. Upcoming cooldowns do not hold a ready shot.
local function evaluateMarksmanAt(state, now)
  local candidates = {}
  local canDebuff = state.hasHostileTarget ~= false and state.targetGUID ~= nil
  local order = {
    [SPELLS.MARK] = 1,
    [SPELLS.STING] = 2,
    [SPELLS.ARCANE] = 3,
    [SPELLS.AIMED] = 4,
    [SPELLS.SNIPER] = 5,
  }

  local function add(key, extra)
    local when = spellReadyTime(state, key, now)
    local row = {
      key = key,
      readyAt = when,
      inRange = spellInRange(state, key),
      expiring = false,
      expiresIn = nil,
    }
    if extra then
      for k, v in pairs(extra) do row[k] = v end
    end
    candidates[#candidates + 1] = row
  end

  local t = timings(state)

  if canDebuff and state.hasMark ~= false and not Priority.markIsImmune(state) then
    if debuffNeedsApply(state, SPELLS.MARK, now, 0) then
      add(SPELLS.MARK)
    end
  end

  if canDebuff and stingTracked(state) and not Priority.stingIsImmune(state) then
    local refresh = t.sting_refresh or t.gcd or 2
    if debuffNeedsApply(state, SPELLS.STING, now, refresh) then
      local expiring, rem = debuffExpiring(state, SPELLS.STING, now, refresh)
      add(SPELLS.STING, {
        expiring = expiring,
        expiresIn = (rem and rem > 0) and rem or nil,
      })
    end
  end

  if state.hasArcane ~= false then
    add(SPELLS.ARCANE)
  end
  if state.hasAimed ~= false then
    add(SPELLS.AIMED)
  end
  if state.hasSniper == true then
    add(SPELLS.SNIPER)
  end
  holdAimedForArcane(state, now, candidates)

  if #candidates == 0 then
    local options = {
      { SPELLS.MARK, markDeadline(state, now) },
      { SPELLS.STING, stingDeadline(state, now) },
      { SPELLS.ARCANE, shotDeadline(state, SPELLS.ARCANE, now) },
      { SPELLS.AIMED, shotDeadline(state, SPELLS.AIMED, now) },
    }
    local pick, at = nil, nil
    for i = 1, #options do
      local when = options[i][2]
      if when and (not at or when < at - 0.0001) then
        pick, at = options[i][1], when
      end
    end
    if pick then
      local wait = at - now
      local early = wait > 0.05
      add(pick, { expiring = early, expiresIn = early and wait or nil })
    end
  end

  return presentSuggestion(state, now, candidates, order)
end

--- Range table the look-ahead uses after a Walk in or Back out.
function Priority.rangeAfterMove(key)
  local inMelee = key == SPELLS.WALK_IN
  local r = {
    band = inMelee and "melee" or "ranged",
    shoot = not inMelee,
    melee = inMelee,
    inRange = {
      [SPELLS.MARK] = true,
      [SPELLS.HAWK] = true,
      [SPELLS.STING] = not inMelee,
      [SPELLS.ARCANE] = not inMelee,
      [SPELLS.AIMED] = not inMelee,
      [SPELLS.MULTI] = not inMelee,
      [SPELLS.AUTO_SHOT] = not inMelee,
      [SPELLS.BATTLE_SHOUT] = true,
      [SPELLS.BATTLE_STANCE] = true,
      [SPELLS.BERSERKER_STANCE] = true,
      [SPELLS.BLOODRAGE] = true,
      [SPELLS.BERSERKER_RAGE] = true,
      [SPELLS.RECKLESS_SWINGS] = true,
      [SPELLS.DEATH_WISH] = true,
    },
  }
  for k in pairs(Data.MELEE_RANGE) do r.inRange[k] = inMelee end
  return r
end

--- Mongoose Bite is usable: Expose Prey or Defensive State is up, or the client says so.
function Priority.biteOpen(state)
  local cdm = state.cdm or {}
  if cdm[SPELLS.EXPOSE_PREY] == true or cdm[SPELLS.DEFENSIVE_STATE] == true then
    return true
  end
  return state.mongooseUsable == true
end

--- true in melee, false outside, and true when range is unknown (offline tests).
local function inMeleeRange(state)
  local range = state.range
  if not range then return true end
  if range.band == "melee" or range.melee == true then return true end
  if range.band == nil and range.melee == nil then return true end
  return false
end

local MELEE_ORDER = {
  [SPELLS.ASPECT_BEAST] = 0,
  [SPELLS.RAPTOR] = 1,
  [SPELLS.MARK] = 2,
  [SPELLS.BACK_OUT] = 3,
  [SPELLS.STING] = 4,
  [SPELLS.ARCANE] = 5,
  [SPELLS.MULTI] = 6,
  [SPELLS.WALK_IN] = 7,
  [SPELLS.IMMOLATION_TRAP] = 8,
  [SPELLS.MONGOOSE] = 9,
  [SPELLS.STRIDER_KICK] = 10,
  [SPELLS.HAWK] = 11,
  [SPELLS.WING_CLIP] = 12,
}

--- Survival melee (wowsims forever melee.apl.siml, single target), without
-- Raptor Strike (cooldown row): Hunter's Mark, back out for Serpent Sting while Strider Kick's
-- speed is up, then outside melee Sting / Arcane / Multi-Shot and Walk in,
-- then Immolation Trap, Mongoose Bite, Strider Kick, Summon Hawk, Wing Clip.
function Priority.evaluateMeleeAt(state, now)
  local candidates = {}
  local canDebuff = state.hasHostileTarget ~= false and state.targetGUID ~= nil
  local inMelee = inMeleeRange(state)

  local function add(key)
    if not isMoveKey(key) and not spellInRange(state, key) then return end
    candidates[#candidates + 1] = {
      key = key,
      readyAt = spellReadyTime(state, key, now),
      inRange = true,
      expiring = false,
      expiresIn = nil,
    }
  end

  local stingNeeded = canDebuff and stingTracked(state) and not Priority.stingIsImmune(state)
    and debuffNeedsApply(state, SPELLS.STING, now, 0)
  local stingOom = state.oom and state.oom[SPELLS.STING] == true

  -- Raptor Strike is not in the plan: it is usually macroed onto every button.
  -- It sits on the cooldown row instead (Priority.cooldownRow).

  -- Aspect of the Beast dropped (another aspect, death): put it back first.
  -- Only on a definite false; unknown (nil) never prompts.
  if state.hasAspectBeast ~= false and state.aspectBeastActive == false then
    add(SPELLS.ASPECT_BEAST)
  end

  if canDebuff and state.hasMark ~= false and not Priority.markIsImmune(state)
      and debuffNeedsApply(state, SPELLS.MARK, now, 0) then
    add(SPELLS.MARK)
  end

  if inMelee then
    -- Strider Kick's speed is up and Sting is down: step out past the dead zone for it.
    if stingNeeded and not stingOom and state.cdm and state.cdm[SPELLS.STRIDER_KICK] == true then
      add(SPELLS.BACK_OUT)
    end
    if state.hasImmolationTrap ~= false then add(SPELLS.IMMOLATION_TRAP) end
    if state.hasMongoose ~= false and Priority.biteOpen(state) then add(SPELLS.MONGOOSE) end
    if state.hasStriderKick ~= false then add(SPELLS.STRIDER_KICK) end
    if state.hasHawk ~= false then add(SPELLS.HAWK) end
    if state.hasWingClip ~= false then add(SPELLS.WING_CLIP) end
  else
    -- Walk in: shots that land on the way, then close the distance.
    if stingNeeded then add(SPELLS.STING) end
    if state.hasArcane ~= false then add(SPELLS.ARCANE) end
    if state.hasMulti ~= false then add(SPELLS.MULTI) end
    add(SPELLS.WALK_IN)
  end

  return presentSuggestion(state, now, candidates, MELEE_ORDER)
end

local FURY_ORDER = {
  [SPELLS.WALK_IN] = 0,
  [SPELLS.SUNDER] = 1,
  [SPELLS.DEATH_WISH] = 2,
  [SPELLS.BATTLE_STANCE] = 3,
  [SPELLS.OVERPOWER] = 4,
  [SPELLS.SPEARING_STRIKE] = 5,
  [SPELLS.WHIRLWIND] = 6,
  [SPELLS.EXECUTE] = 7,
  [SPELLS.BLOODTHIRST] = 8,
  [SPELLS.HEROIC_STRIKE] = 9,
  [SPELLS.REND] = 10,
  [SPELLS.BERSERKER_STANCE] = 11,
  [SPELLS.HAMSTRING] = 12,
  [SPELLS.RECKLESS_SWINGS] = 13,
  [SPELLS.BLOODRAGE] = 14,
  [SPELLS.BERSERKER_RAGE] = 15,
  [SPELLS.BATTLE_SHOUT] = 16,
}

local function furyTwoHand(state)
  return state.twoHand == true
end

local function furyRage(state)
  local rage = state.rage
  if type(rage) == "number" then return rage end
  return nil
end

local function furyRageAtLeast(state, need)
  local rage = furyRage(state)
  if rage == nil then return true end -- unknown: allow and let usability gate
  return rage + 0.0001 >= need
end

local function furyRageAtMost(state, cap)
  local rage = furyRage(state)
  if rage == nil then return true end
  return rage <= cap + 0.0001
end

local function furyRageAbove(state, floor)
  local rage = furyRage(state)
  if rage == nil then return true end
  return rage > floor
end

--- Bloodthirst and Whirlwind are both at least one GCD from ready (APL Delay Check).
local function furyDelayCheck(state, now)
  local t = timings(state)
  local gcd = t.gcd or 1.5
  local btReady = readyAt(state, SPELLS.BLOODTHIRST, now)
  local wwReady = readyAt(state, SPELLS.WHIRLWIND, now)
  return (btReady - now) >= gcd - 0.05 and (wwReady - now) >= gcd - 0.05
end

local function furyInBattle(state)
  return state.stance == "battle"
end

local function furyInBerserker(state)
  return state.stance == "berserker" or state.stance == nil
end

local function furyExecute(state)
  return state.executeUsable == true
end

local function furyOverpowerOpen(state)
  local cdm = state.cdm or {}
  if cdm[SPELLS.OVERPOWER_WINDOW] == true then return true end
  return state.overpowerUsable == true
end

local function furySunderStacks(state)
  local n = state.sunderStacks
  if type(n) == "number" then return n end
  return 0
end

local function furyExposeArmor(state)
  local cdm = state.cdm or {}
  if cdm[SPELLS.EXPOSE_ARMOR] == true then return true end
  return state.exposeArmor == true
end

local function furyRendUp(state, now)
  local cdm = state.cdm or {}
  if cdm[SPELLS.REND] == true then return true end
  if cdm[SPELLS.REND] == false then return false end
  local guid = state.targetGUID
  local bag = guid and state.debuffs and state.debuffs[guid]
  local exp = bag and bag[SPELLS.REND]
  if type(exp) == "number" then return exp > now end
  return state.rendActive == true
end

local function furyBattleShoutNeeded(state, now)
  local t = timings(state)
  local refresh = t.battle_shout_refresh or 10
  local cdm = state.cdm or {}
  if cdm[SPELLS.BATTLE_SHOUT] == false then return true end
  local untilAt = state.battleShoutUntil
  if type(untilAt) == "number" then
    return untilAt <= now + refresh
  end
  if cdm[SPELLS.BATTLE_SHOUT] == true then return false end
  if state.battleShoutActive == false then return true end
  if state.battleShoutActive == true then return false end
  return true
end

local function furySpearingCreature(state)
  local typeId = state.creatureTypeId
  if type(typeId) == "number" and Data.SPEARING_CREATURE_TYPES and Data.SPEARING_CREATURE_TYPES[typeId] then
    return true
  end
  local name = state.creatureType
  if type(name) == "string" then
    local lower = name:lower()
    return lower == "dragonkin" or lower == "giant"
  end
  return false
end

local function furyStanceReady(state, now)
  return readyAt(state, SPELLS.BATTLE_STANCE, now) <= now + 0.05
end

--- Single-target Fury (wowsims Forever fury.apl / fury_2h.apl).
function Priority.evaluateFuryAt(state, now)
  local candidates = {}
  local canFight = state.hasHostileTarget ~= false and state.targetGUID ~= nil
  local twoHand = furyTwoHand(state)
  local t = timings(state)

  local function add(key)
    if not isMoveKey(key) and not spellInRange(state, key) then return end
    candidates[#candidates + 1] = {
      key = key,
      readyAt = spellReadyTime(state, key, now),
      inRange = true,
      expiring = false,
      expiresIn = nil,
    }
  end

  if not canFight then
    return presentSuggestion(state, now, candidates, FURY_ORDER)
  end

  if not inMeleeRange(state) then
    add(SPELLS.WALK_IN)
    return presentSuggestion(state, now, candidates, FURY_ORDER)
  end

  local inExecute = furyExecute(state)
  local delay = furyDelayCheck(state, now)
  local opCap = twoHand and (t.overpower_rage_cap_2h or 70) or (t.overpower_rage_cap_dw or 40)
  local rendCap = twoHand and (t.rend_rage_cap_2h or 30) or (t.rend_rage_cap_dw or 40)
  local hsFloor = twoHand and (t.hs_rage_2h or 70) or (t.hs_rage_dw or 40)
  local hsDelay = twoHand and (t.hs_rage_2h_delay or 70) or (t.hs_rage_dw_delay or 60)

  -- 1. Sunder Armor to 5 (Help). Skip under Expose Armor.
  if state.hasSunder ~= false and not furyExposeArmor(state) and furySunderStacks(state) < 5
      and furyRageAtLeast(state, t.sunder_rage or 15) then
    add(SPELLS.SUNDER)
  end

  -- 2. Death Wish.
  if state.hasDeathWish ~= false then
    add(SPELLS.DEATH_WISH)
  end

  -- 3. Overpower weave.
  local overpowerWanted = state.hasOverpower ~= false and furyOverpowerOpen(state)
      and furyRageAtLeast(state, t.overpower_rage or 5)
      and furyRageAtMost(state, opCap)
      and readyAt(state, SPELLS.OVERPOWER, now) <= now + 0.05
  if overpowerWanted then
    if not furyInBattle(state) and furyStanceReady(state, now) then
      add(SPELLS.BATTLE_STANCE)
    else
      add(SPELLS.OVERPOWER)
    end
  end

  -- 4. Spearing Strike (two-hander only).
  local spearingKnown = state.hasSpearingStrike == true
  local spearingReady = spearingKnown and readyAt(state, SPELLS.SPEARING_STRIKE, now) <= now + 0.05
  local spearingOk = spearingReady and twoHand and not inExecute and delay
  if spearingOk then
    if furyInBattle(state) then
      add(SPELLS.SPEARING_STRIKE)
    elseif furyStanceReady(state, now) and furySpearingCreature(state) then
      add(SPELLS.BATTLE_STANCE)
    end
  end

  -- 5. Whirlwind.
  if state.hasWhirlwind ~= false then
    add(SPELLS.WHIRLWIND)
  end

  -- 6. Execute.
  if state.hasExecute ~= false and inExecute and furyRageAtLeast(state, t.execute_rage or 15) then
    add(SPELLS.EXECUTE)
  end

  -- 7. Bloodthirst.
  if state.hasBloodthirst ~= false then
    add(SPELLS.BLOODTHIRST)
  end

  -- 8. Heroic Strike dump (next-swing; skip while already queued).
  if state.hasHeroicStrike ~= false and state.heroicQueued ~= true then
    local dump = (not inExecute and furyRageAtLeast(state, hsFloor))
      or (delay and furyRageAbove(state, hsDelay))
    if dump then
      add(SPELLS.HEROIC_STRIKE)
    end
  end

  -- 9. Rend weave.
  local rendWanted = state.hasRend ~= false and not inExecute and not furyRendUp(state, now)
      and furyRageAtLeast(state, t.rend_rage or 10)
      and furyRageAtMost(state, rendCap)
  if rendWanted then
    if not furyInBattle(state) and furyStanceReady(state, now) then
      add(SPELLS.BATTLE_STANCE)
    else
      add(SPELLS.REND)
    end
  end

  -- 10. Leave Battle Stance when neither Overpower nor Rend is wanted.
  if furyInBattle(state) and not overpowerWanted and not rendWanted
      and state.hasBerserkerStance ~= false and furyStanceReady(state, now) then
    -- Spearing Strike still wants Battle Stance while it is the press.
    local spearingHolds = spearingOk and (furyInBattle(state) or furySpearingCreature(state))
    if not spearingHolds then
      add(SPELLS.BERSERKER_STANCE)
    end
  end

  -- 11. Hamstring weave (Windfury Totem). Dual-wield also waits on Delay Check.
  local hamOk = state.hasHamstring ~= false and not inExecute
      and ((state.cdm and state.cdm[SPELLS.WINDFURY_TOTEM] == true) or state.windfuryUp == true)
  if hamOk and (twoHand or delay) then
    add(SPELLS.HAMSTRING)
  end

  -- 12. Reckless Swings.
  if state.hasRecklessSwings ~= false then
    add(SPELLS.RECKLESS_SWINGS)
  end

  -- 13. Bloodrage (rage rule; fight length unknown).
  if state.hasBloodrage ~= false then
    local want = furyRage(state) == nil or furyRage(state) < (t.bloodrage_rage_cap or 90)
    if inExecute and type(furyRage(state)) == "number" then
      local need = t.execute_rage or 15
      if furyRage(state) + 10 < need and state.executeUsable ~= true then
        want = true
      end
    end
    if want then add(SPELLS.BLOODRAGE) end
  end

  -- 14. Berserker Rage with Improved Berserker Rage, on Delay Check.
  if state.hasImprovedBerserkerRage == true and delay and state.hasBerserkerRage ~= false then
    add(SPELLS.BERSERKER_RAGE)
  end

  -- 15. Battle Shout.
  if state.hasBattleShout ~= false and furyBattleShoutNeeded(state, now) then
    add(SPELLS.BATTLE_SHOUT)
  end

  return presentSuggestion(state, now, candidates, FURY_ORDER)
end

function Priority.evaluateAt(state, now)
  now = now or 0
  state = state or {}
  state.evalNow = now
  if state.fury then
    return Priority.evaluateFuryAt(state, now)
  end
  if state.melee then
    return Priority.evaluateMeleeAt(state, now)
  end
  if state.spec == "mm" then
    return evaluateMarksmanAt(state, now)
  end
  local candidates = {}
  -- Mark/Sting need a live hostile; skip on corpses, friendlies, or no target.
  local canDebuff = state.hasHostileTarget ~= false and state.targetGUID ~= nil
  local order = {
    [SPELLS.TRUESHOT] = 0,
    [SPELLS.MARK] = 1,
    [SPELLS.STING] = 2,
    [SPELLS.HAWK] = 3,
    [SPELLS.ARCANE] = 3,
    [SPELLS.AIMED] = 4,
  }

  local function add(key, extra)
    local when = spellReadyTime(state, key, now)
    local row = {
      key = key,
      readyAt = when,
      inRange = spellInRange(state, key),
      expiring = false,
      expiresIn = nil,
    }
    if extra then
      for k, v in pairs(extra) do row[k] = v end
    end
    candidates[#candidates + 1] = row
  end

  local t = timings(state)

  -- Trueshot Aura is checked out of combat only. In combat the aura can be
  -- another hunter's, so a missing bar is ignored for the rest of the fight.
  if not state.inCombat and state.hasTrueshot ~= false and not state.trueshotActive then
    add(SPELLS.TRUESHOT)
  end

  -- Mark (only when missing; 120s, no early refresh)
  if canDebuff and state.hasMark ~= false and not Priority.markIsImmune(state) then
    if debuffNeedsApply(state, SPELLS.MARK, now, 0) then
      add(SPELLS.MARK)
    end
  end

  -- Sting: show inside sting_refresh before expiry; mark expiring so HUD warns not to clip ticks.
  -- An Immune result this fight removes it until combat ends.
  if canDebuff and stingTracked(state) and not Priority.stingIsImmune(state) then
    local refresh = t.sting_refresh or t.gcd or 2
    if debuffNeedsApply(state, SPELLS.STING, now, refresh) then
      local expiring, rem = debuffExpiring(state, SPELLS.STING, now, refresh)
      add(SPELLS.STING, {
        expiring = expiring,
        expiresIn = (rem and rem > 0) and rem or nil,
      })
    end
  end

  -- Shared hawk / arcane. A hawk under 5.4s is shown so the refresh is not clipped.
  -- The press itself waits until the last second. Aimed does not start in that window.
  local shared, preview = sharedChoice(state, now)
  if (shared == SPELLS.HAWK and state.hasHawk ~= false) or (shared == SPELLS.ARCANE and state.hasArcane ~= false) then
    if preview then
      add(shared, { expiring = true, expiresIn = preview })
    else
      add(shared)
    end
  end

  -- Aimed starts as soon as it is ready when no hawk refresh is being held.
  if state.hasAimed ~= false and not preview then
    add(SPELLS.AIMED)
  end
  if not preview then
    holdAimedForArcane(state, now, candidates)
  end

  -- No shot is in the list. Show the next sting or hawk refresh.
  if #candidates == 0 then
    local stingAt = canDebuff and stingDeadline(state, now) or nil
    local hawkAt = (state.hasHawk ~= false) and hawkDeadline(state, now) or nil
    local pick, at = nil, nil
    if stingAt then pick, at = SPELLS.STING, stingAt end
    if hawkAt and (not at or hawkAt < at) then
      pick, at = SPELLS.HAWK, hawkAt
    end
    if pick then
      local wait = at - now
      local early = wait > 0.05
      add(pick, { expiring = early, expiresIn = early and wait or nil })
    end
  end

  return presentSuggestion(state, now, candidates, order)
end

--- Apply a cast to a state copy (for look-ahead).
function Priority.applyCast(state, key, castTime, now)
  now = now or castTime
  local t = timings(state)
  state.lastCast = state.lastCast or {}
  local len = castLength(state, key, castTime)
  -- Cast-time spells stamp the cooldown when the cast lands; instants stamp at press.
  if len then
    state.lastCast[key] = castTime + len
  else
    state.lastCast[key] = castTime
  end

  if key == SPELLS.HAWK or key == SPELLS.ARCANE then
    state.lastShared = castTime
  end

  -- Warrior stance / next-swing / Bloodrage: no 1.5s GCD.
  if key == SPELLS.BATTLE_STANCE then
    state.stance = "battle"
    state.lastStance = castTime
    state.lastCast[SPELLS.BERSERKER_STANCE] = castTime
    return state
  end
  if key == SPELLS.BERSERKER_STANCE then
    state.stance = "berserker"
    state.lastStance = castTime
    state.lastCast[SPELLS.BATTLE_STANCE] = castTime
    return state
  end
  if key == SPELLS.HEROIC_STRIKE then
    state.heroicQueued = true
    return state
  end
  if key == SPELLS.BLOODRAGE then
    return state
  end

  if isOffGcd(key) then
    -- Next-swing attack: no global cooldown, no cast.
    if key == SPELLS.RAPTOR then state.raptorQueued = false end
    return state
  end
  if isMoveKey(key) then
    -- The queue assumes the move worked: in melee after Walk in, at range after Back out.
    state.range = Priority.rangeAfterMove(key)
  end
  if key == SPELLS.MONGOOSE then
    -- A bite spends both windows.
    state.cdm = state.cdm or {}
    state.cdm[SPELLS.EXPOSE_PREY] = false
    state.cdm[SPELLS.DEFENSIVE_STATE] = false
    state.mongooseUsable = false
  end
  if key == SPELLS.STRIDER_KICK then
    state.cdm = state.cdm or {}
    state.cdm[SPELLS.STRIDER_KICK] = true
  end
  if key == SPELLS.ASPECT_BEAST then
    state.aspectBeastActive = true
  end
  if len then
    state.castingKey = key
    state.castingUntil = castTime + len
    state.gcdUntil = castTime + t.gcd
  else
    state.castingKey = nil
    state.castingUntil = castTime
    state.gcdUntil = castTime + t.gcd
  end

  if key == SPELLS.TRUESHOT then
    state.trueshotActive = true
  end

  if key == SPELLS.RAPID_FIRE then
    state.rapidFireUntil = castTime + (t.rapid_fire_duration or 15)
  end

  -- Sniper's range buff starts when the shot lands; boosted shots spend a charge.
  if key == SPELLS.SNIPER then
    Priority.noteSniperRangeCast(state, key, castTime + (len or 0))
  else
    Priority.noteSniperRangeCast(state, key, castTime)
  end
  Priority.applySniperRange(state, castTime)

  if key == SPELLS.MARK or key == SPELLS.STING then
    local guid = state.targetGUID or "target"
    state.debuffs = state.debuffs or {}
    state.debuffs[guid] = state.debuffs[guid] or {}
    local dur = (key == SPELLS.MARK) and t.mark_duration or t.sting_duration
    state.debuffs[guid][key] = castTime + dur
    if key == SPELLS.MARK and state.markOnTarget ~= nil then state.markOnTarget = true end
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

  -- Fury warrior look-ahead side effects.
  if key == SPELLS.OVERPOWER then
    state.cdm = state.cdm or {}
    state.cdm[SPELLS.OVERPOWER_WINDOW] = false
    state.overpowerUsable = false
  end
  if key == SPELLS.SUNDER then
    state.sunderStacks = math.min(5, (state.sunderStacks or 0) + 1)
  end
  if key == SPELLS.REND then
    local guid = state.targetGUID or "target"
    state.debuffs = state.debuffs or {}
    state.debuffs[guid] = state.debuffs[guid] or {}
    state.debuffs[guid][SPELLS.REND] = castTime + (t.rend_duration or 21)
    state.rendActive = true
    if state.cdm then state.cdm[SPELLS.REND] = true end
  end
  if key == SPELLS.BATTLE_SHOUT then
    state.battleShoutActive = true
    state.battleShoutUntil = castTime + (t.battle_shout_duration or 180)
    if state.cdm then state.cdm[SPELLS.BATTLE_SHOUT] = true end
  end
  if key == SPELLS.SPEARING_STRIKE and type(state.rage) == "number" then
    state.rage = math.min(100, state.rage + (t.spearing_strike_rage_gain or 15))
  end
  if key == SPELLS.BLOODTHIRST or key == SPELLS.WHIRLWIND or key == SPELLS.EXECUTE
      or key == SPELLS.SUNDER or key == SPELLS.OVERPOWER or key == SPELLS.REND
      or key == SPELLS.HAMSTRING then
    local costField = key .. "_rage"
    local cost = t[costField]
    if type(cost) == "number" and type(state.rage) == "number" then
      state.rage = math.max(0, state.rage - cost)
    end
  end

  return state
end

--- Look ahead: next spell plus up to `depth` following suggestions.
function Priority.queue(state, now, depth)
  depth = depth or 2
  now = now or 0
  local results = {}
  local sim = copySimState(state)
  local t = now
  -- Already casting Aimed or Sniper: the queue is the plan after it lands.
  if isCastTime(sim.castingKey) and (sim.castingUntil or 0) > t then
    t = sim.castingUntil
    sim.castingKey = nil
    sim.castingUntil = t
    sim.gcdUntil = math.max(sim.gcdUntil or 0, t)
  end

  for i = 1, depth + 1 do
    local sug = Priority.evaluateAt(sim, t)
    if not sug then break end
    results[#results + 1] = sug
    -- Advance to when this cast happens, apply it, then continue after GCD/cast.
    local castAt = math.max(t, sug.readyAt)
    -- Amber Sting / Hawk is shown early. The simulated press waits until it clears.
    if sug.expiring and sug.expiresIn and sug.expiresIn > 0 then
      castAt = math.max(castAt, t + sug.expiresIn)
    end
    Priority.applyCast(sim, sug.key, castAt, castAt)
    local len = castLength(sim, sug.key, castAt)
    local tm = timings(sim)
    local gcd = tm.gcd or 1.5
    if isOffGcd(sug.key) then
      t = castAt
    elseif len and len > gcd then
      t = castAt + len
    else
      t = castAt + gcd
    end
  end

  return results
end

--- Cooldown-row readiness. Hunter: Rapid Fire and Elune's Light. Survival
-- melee adds Raptor Strike. Fury: Death Wish.
function Priority.cooldownRow(state, now)
  now = now or 0
  local keys = {}
  if state.fury then
    if state.hasDeathWish ~= false then
      keys[#keys + 1] = SPELLS.DEATH_WISH
    end
  else
    -- Survival melee: Raptor Strike leads the row. It is pressed through macros,
    -- so the row only says whether it is ready, queued for the swing, or out of reach.
    local raptor = state.melee and state.hasRaptor ~= false
    if raptor then keys[#keys + 1] = SPELLS.RAPTOR end
    for _, key in ipairs(Data.COOLDOWN_ROW) do
      if not (key == SPELLS.ELUNES_LIGHT and state.hasElunesLight == false) then
        keys[#keys + 1] = key
      end
    end
  end
  local row = {}
  for i = 1, #keys do
    local key = keys[i]
    local when = readyAt(state, key, now)
    local info = {
      key = key,
      ready = when <= now + 0.05,
      readyAt = when,
    }
    if key == SPELLS.RAPTOR then
      info.queued = state.raptorQueued == true
      info.outOfRange = not inMeleeRange(state)
    end
    row[#row + 1] = info
  end
  return row
end

Priority.copyTable = copySimState
Priority.castLength = castLength
Priority.hawksUp = hawksUp
Priority.sharedChoice = sharedChoice
Priority.isReady = isReady
-- Spell's own cooldown end time (casts + Essential Cooldowns). Does not include
-- GCD or cast lockout — HUD cooldown numbers use this so cast time is not shown.
Priority.spellCooldownReadyAt = readyAt
