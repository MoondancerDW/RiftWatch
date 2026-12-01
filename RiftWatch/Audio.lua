local R = RiftWatch
local Audio = {}
R.Audio = Audio

local soundPath = "Interface\\AddOns\\RiftWatch\\Sound\\"
local active = {}
-- The victory cue has the longest release (3.6 s). Keep its handle available
-- for mute/skip even if a new battle starts while it is still ringing.
local maxCueSeconds = 4

function Audio.Enabled()
    return RiftWatchSoundEnabled ~= false
end

function Audio.StopAll()
    for handle in pairs(active) do
        if StopSound then pcall(StopSound, handle, 0) end
        active[handle] = nil
    end
end

function Audio.SetEnabled(enabled)
    RiftWatchSoundEnabled = not not enabled
    if not enabled then Audio.StopAll() end
end

local function play(cue)
    if not PlaySoundFile then return end
    local now = GetTime()
    for handle, started in pairs(active) do
        if now - started > maxCueSeconds then active[handle] = nil end
    end
    local ok, _, handle = pcall(PlaySoundFile, soundPath .. cue .. ".ogg", "SFX")
    if ok and type(handle) == "number" then active[handle] = now end
end

local steps = {combat="metal_step", cannon="tank_step", artillery="light_step",
    boulder="light_step", hook="tank_step", judo="metal_step",
    guard="tank_step", gun="light_step", hornet="wing_step", psion="hover_step"}
local timing = R.Replay.Timing
local launch = {melee = timing.melee, sting = timing.melee,
    cannon = timing.shot, artillery = timing.shot, spit = timing.shot,
    boulder=timing.boulder, hook=timing.hook, judo=timing.judo}
local weaponCues = {boulder="mortar", hook="silk", judo="melee"}

local startingCue = {emerge="emerge", ignition="rocket_engine", exhaust="rocket_exhaust",
    liftoff="rocket_liftoff", rewind="rewind", train="rail_step", repair="repair",
    crystalTaken="crystal_collect", damCrack="masonry"}
local impactStyles = {water="water_rush", fireTick="fire_tick", blockedExit="breach_block",
    rune="rune_blast", acid="acid_burst", airstrike="aerial_blast", railStop="rail_stop", boulderRock="masonry"}

local function crossed(previous, progress, at)
    return previous < at and progress >= at
end

local function soundForImpact(frame)
    local event, before, after = frame.event, frame.before, frame.after
    if impactStyles[event.style] then return impactStyles[event.style] end
    local pos = event.pos
    if not pos or not before or not after then return "impact" end
    local pod = before.pod
    if pod and pod.pos==pos and pod.status=="field" and after.pod and after.pod.status=="destroyed" then
        return "crystal_break"
    end
    if before.buildings[pos] then
        return before.buildings[pos]==after.buildings[pos] and "ward" or "masonry"
    end
    local prop = before.scenario and before.scenario.props[pos]
    if prop and prop.kind=="hall" then
        local hall=after.scenario.props[pos]
        return hall and hall.hp==prop.hp and "ward" or "masonry"
    end
    if before.terrain[pos]=="mountain" then return "masonry" end
    if before.terrain[pos]=="ice" then return "ice_crack" end
    if not before.fire[pos] and after.fire[pos] then return "fire_ignite" end
    if not before.smoke[pos] and after.smoke[pos] then return "dust" end
    local u = event.id and after.units[event.id]
    if u then
        if u.team=="mech" then return u.hp==0 and "mech_down" or "armour_hit" end
        if u.team=="obstacle" then return "masonry" end
        return u.hp==0 and "chitin_break" or "chitin_hit"
    end
    return "impact"
end

local function landingCue(frame)
    local event, after = frame.event, frame.after
    local unit = event.id and after.units[event.id]
    if unit and unit.flying then return end
    local surface = after.terrain and after.terrain[event.to]
    if surface=="water" then play("splash")
    elseif surface=="chasm" then play("fall") end
end

function Audio.Result(phase)
    if not Audio.Enabled() or R.Replay.Fast() then return end
    if phase=="won" then play("victory")
    elseif phase=="lost" then play("defeat") end
end

function Audio.Update(frame, previous, progress)
    if not Audio.Enabled() or R.Replay.Fast() then return end
    local event = frame.event
    local kind = event.kind
    if startingCue[kind] then
        if crossed(previous,progress,0) then play(startingCue[kind]) end
        if kind=="train" and event.arrived and crossed(previous,progress,.75) then play("rail_stop") end
        return
    end
    if kind=="push" or (kind=="supportMove" and event.pushed) then
        if crossed(previous,progress,0) then play("push") end
        if crossed(previous,progress,1) then landingCue(frame) end
    elseif kind == "move" or kind == "supportMove" then
        local unit = event.id and frame.after.units[event.id]
        local walker = event.crew or (unit and unit.kind)
        if not walker then return end
        local count = event.path and #event.path - 1 or 1
        local oldStep = math.floor(R.Replay.Movement(math.max(previous, 0)) * count)
        local newStep = math.floor(R.Replay.Movement(progress) * count)
        -- A late UI update can cross two landings at once. Play the latest one.
        if newStep > oldStep then
            local p = event.path and event.path[newStep+1] or event.to
            local surface = frame.after.terrain and frame.after.terrain[p]
            if surface=="water" and not (unit and unit.flying) then play("splash")
            else play(steps[walker] or "insect_step") end
        end
    elseif kind=="strike" then
        local at=launch[event.style]
        if not at or not crossed(previous,progress,at) then return end
        local unit = event.id and frame.before and frame.before.units[event.id]
        local cue=event.style
        if event.crew=="guard" then cue="reserve_cannon"
        elseif event.crew=="gun" then cue="battery_fire"
        elseif cue=="artillery" then cue="mortar"
        elseif cue=="melee" and unit and unit.team=="enemy" then cue="claw" end
        play(weaponCues[cue] or cue)
    elseif kind=="damCollapse" then
        if crossed(previous,progress,0) then play("masonry") end
        if crossed(previous,progress,.44) then play("water_rush") end
    elseif kind=="impact" and crossed(previous,progress,0) then
        play(soundForImpact(frame))
    elseif kind=="collision" and crossed(previous,progress,timing.collision) then
        play("collision")
    elseif kind=="web" and crossed(previous,progress,.12) then
        play("silk")
    elseif kind=="fissure" and crossed(previous,progress,.18) then
        play("fissure")
    elseif kind=="intent" and event.role=="aura" and crossed(previous,progress,.18) then
        play("aura")
    elseif kind=="crystalFall" then
        if crossed(previous,progress,.08) then play("crystal_fall") end
        if crossed(previous,progress,.70) then play("crystal_contact") end
    end
end
