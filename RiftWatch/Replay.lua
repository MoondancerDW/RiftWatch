local R = RiftWatch
local Replay = {}
R.Replay = Replay

Replay.Timing = {shot = 0.12, melee = 0.42, collision = 0.34, boulder = 0.30, hook = 0.22, judo = 0.42}

function Replay.Movement(progress)
    return progress * progress * (3 - 2 * progress)
end

local viewFields = {
    "seed", "phase", "turn", "turns", "losses", "maxLosses", "gridDefense", "blocked", "reputation",
    "scenarioId", "scenario", "scenarioSuccess", "defeatReason", "balanceVersion", "ratingVersion",
    "resetUsed", "terrain", "buildings", "ruins", "mountains", "ice", "deploy", "units",
    "fire", "smoke", "spawns", "queued", "queuedElites", "difficulty", "pod", "undoMoves", "log", "scoreStats", "objectives",
    "trial", "trialAction", "chargedSlots", "workshopCrystal",
}

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = copy(item) end
    return result
end

local function snapshot(s)
    local view = {}
    for _, key in ipairs(viewFields) do view[key] = copy(s[key]) end
    return view
end

function Replay.Arrival(previous,s)
    local nextView=snapshot(s)
    return {{event={kind="arrival"},before=previous and snapshot(previous) or nextView,after=nextView}}
end

local recording
function Replay.Fast()
    return RiftWatchFastForward == true
end

function R.Record(s, event)
    if not recording or recording.state ~= s then return end
    local after = snapshot(s)
    local frames = recording.frames
    frames[#frames + 1] = {event = event, before = recording.last, after = after}
    recording.last = after
end

function Replay.Collect(s, action, ...)
    if Replay.Fast() then return action(s, ...) end
    local session = {state = s, last = snapshot(s), frames = {}}
    local previous = recording
    recording = session
    local called, ok, why = pcall(action, s, ...)
    recording = previous
    if not called then error(ok, 0) end
    return ok, why, #session.frames > 0 and session.frames or nil
end

local impactDurations = {push = 0.23, impact = 0.20, collision = 0.28, emerge = 0.83,
    intent = 0.36, web = 0.52, fissure = 0.60, train = 0.36,
    ignition = 0.75, exhaust = 0.42, liftoff = 0.72, rewind = 0.94, arrival = 0.94, repair = 0.32,
    damCrack = 0.36, damCollapse = 0.78, damFlood = 0.22, retreat = 0.65}
local strikeDurations = {melee = 0.34, sting = 0.34, cannon = 0.40, spit = 0.43, artillery = 0.60,
    boulder = 0.70, hook = 0.48, judo = 0.38}
local pushDurations = {hookPull=0.38, hookSelf=0.40, judoThrow=0.46}

function Replay.Duration(frame)
    local event = frame.event
    if event.kind=="crystalFall" then return 0.88 end
    if event.kind=="crystalTaken" then return 0.36 end
    if event.kind == "strike" then return strikeDurations[event.style] or 0.35 end
    if event.kind == "push" and pushDurations[event.style] then return pushDurations[event.style] end
    if event.kind == "move" or event.kind == "supportMove" then
        local steps = event.path and #event.path-1 or 1
        return math.max(1, steps) * 0.125 + 0.04
    end
    return impactDurations[event.kind] or 0.18
end

local current, driver

function Replay.Finish(natural)
    if not natural then R.Audio.StopAll() end
    if not current then return end
    local finish = current.finish
    current = nil
    driver:SetScript("OnUpdate", nil)
    driver:Hide()
    finish()
end

function Replay.SetFast(enabled)
    RiftWatchFastForward = not not enabled
    if enabled and current then Replay.Finish() end
end

local function drawFrame(session, progress)
    local frame = session.frames[session.index]
    local ok, problem = pcall(session.draw, frame, progress)
    if not ok then
        Replay.Finish()
        error(problem, 0)
    end
    R.Audio.Update(frame, session.previousProgress, progress)
    session.previousProgress = progress
end

local function advance(_, elapsed)
    local session = current
    if not session then return end
    -- Leave at least one visible draw at the start of each beat, even after a hitch.
    session.elapsed = session.elapsed + math.min(elapsed, 0.10)
    if session.elapsed < session.duration then
        drawFrame(session, session.elapsed / session.duration)
        return
    end
    drawFrame(session, 1)
    session.index = session.index + 1
    local frame = session.frames[session.index]
    if not frame then
        Replay.Finish(true)
        return
    end
    session.duration, session.elapsed, session.previousProgress = Replay.Duration(frame), 0, -1
    drawFrame(session, 0)
end

function Replay.Play(owner, frames, draw, finish)
    if current then Replay.Finish() end
    if Replay.Fast() or not frames or #frames == 0 then finish(); return end
    if not driver then driver = CreateFrame("Frame", nil, owner) end
    local session = {
        frames = frames, draw = draw, finish = finish, index = 1, elapsed = 0, previousProgress = -1,
        duration = Replay.Duration(frames[1]),
    }
    current = session
    driver:SetScript("OnUpdate", advance)
    driver:Show()
    drawFrame(session, 0)
end
