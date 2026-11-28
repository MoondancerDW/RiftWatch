-- Run from the project root with Lua 5.1: lua5.1 tests/scenarios.lua
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file = line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/" .. file) end
end
AddonLoaded()

local R = RiftWatch
local maps, moves, finished = 0, 0, 0
local baseKinds = {scorpion = true, hornet = true, firefly = true, psion = true}
local winterMaps = {convoy = true, beacons = true, mines = true, reservists = true}
local expected = {"defense", "specimen", "convoy", "beacons", "reservists", "skyfire", "battery", "mines", "sluice", "tide"}
assert(#R.Scenarios == #expected+(R.ScenarioById.finale and 1 or 0))
for _, id in ipairs(expected) do assert(R.ScenarioById[id]) end

local function setUpAndDeploy(spec, seed)
    local s = assert(R.New(seed, spec.id))
    local context = spec.id .. " seed " .. seed
    assert(s.scenarioId == spec.id and s.turns == spec.turns, context)
    assert(s.winter == winterMaps[spec.id] and spec.winter == s.winter, context)
    assert(#s.startingEnemies == (spec.id == "defense" and 1 or 3), context)
    if spec.id == "defense" then
        assert(s.startingEnemies[1].kind == (seed%2 == 0 and "firefly" or "hornet"), context)
    end
    assert(#s.terrain == 64 and (spec.id=="defense" or R.ScenarioLabel(s) ~= ""), context)
    local objectives=R.ObjectiveReport(s)
    local two=spec.id=="sluice" or spec.id=="beacons"
    assert(#objectives==(two and 2 or 1),context)
    if two then assert(objectives[1].id~=objectives[2].id,context) end
    local deployed = 0
    for p = 1, 64 do
        assert(s.terrain[p], context)
        local label, description, icon = R.ScenarioMarker(s, p)
        if label then assert(description and icon, context) end
        if s.deploy[p] then
            assert(not s.scenario.props[p] and not R.UnitAt(s, p), context)
            if deployed < 3 and s.terrain[p] ~= "water" then
                deployed = deployed + 1
                assert(R.Deploy(s, deployed, p), context)
            end
        end
    end
    assert(deployed == 3, context)
    for _, enemy in ipairs(s.startingEnemies) do assert(baseKinds[enemy.kind], context) end
    if spec.id == "specimen" then assert(s.units[s.scenario.specimenId].kind == "scorpion", context) end
    if spec.id == "convoy" then
        for _, p in ipairs(s.scenario.route) do
            assert(s.terrain[p] == "ground" and not s.deploy[p] and not R.UnitAt(s,p), context)
        end
        for _, p in ipairs(R.ScenarioTrainPath(s)) do
            local approach = R.Step(p, 3)
            assert(s.deploy[approach] and s.terrain[approach] ~= "water", context)
        end
    end
    return s
end

local function act(s, u)
    local available = R.Reachable(s, u)
    for p = 1, 64 do
        if available[p] then
            assert(R.Move(s, u.id, p))
            moves = moves + 1
            break
        end
    end
    if s.phase ~= "player" then return end
    local targets = R.AttackTargets(s, u)
    for p = 1, 64 do
        local unit = R.UnitAt(s, p)
        if targets[p] and unit and unit.team == "enemy" then
            assert(R.Attack(s, u.id, p))
            break
        end
    end
end

local function play(s)
    assert(R.ConfirmDeployment(s))
    for turn = 1, s.turns do
        if s.phase ~= "player" then break end
        assert(s.turn == turn)
        for i = 1, 3 do
            if s.phase ~= "player" then break end
            local u = s.units[i]
            if u.hp > 0 then act(s, u) end
        end
        local support = R.ScenarioSupportTargets(s)
        for p = 1, 64 do
            if support[p] then
                assert(R.ScenarioSupport(s, p))
                break
            end
        end
        if s.phase == "player" then assert(R.EndTurn(s)) end
    end
    for _, unit in ipairs(s.units) do
        if unit.team == "enemy" then assert(baseKinds[unit.kind]) end
    end
    assert(s.phase == "won" or s.phase == "lost", s.scenarioId)
    return s
end

for _, id in ipairs(expected) do
    local spec=R.ScenarioById[id]
    for seed = 1, 1000 do
        local s = setUpAndDeploy(spec, seed)
        maps = maps + 1
        if seed <= 10 then
            play(s)
            finished = finished + 1
        end
    end
    for _,seed in ipairs({1048576,1073741823,2147483645,2147483646}) do
        setUpAndDeploy(spec,seed)
        maps = maps+1
    end
end

local function fixture(id)
    local s = assert(R.New(7, id, nil, nil, 2))
    s.phase = "player"
    return s, s.scenario
end

local function reward(s, expected, full)
    local context = s.scenarioId .. " / " .. R.ScenarioLabel(s)
    assert(R.ScenarioFinish(s, true) == expected and s.scenarioSuccess == full, context)
    assert(R.ScenarioFinish(s, false) == 0 and not s.scenarioSuccess, context)
end

local s, z = fixture("defense")
s.blocked = 3
reward(s, 1, true)

s, z = fixture("specimen")
local unit = s.units[z.specimenId]
assert(unit.hp == 4)
reward(s, 1, false)
unit.pos = z.groups[1][1]
R.ScenarioLand(s, unit)
reward(s, 2, true)
local livingLabel = R.ScenarioLabel(s)
assert(R.ScenarioFinish(s, true) == 2)
s.phase, unit.removed = "won", true
assert(R.ScenarioLabel(s) == livingLabel, "The surviving specimen keeps its final status after retreat")
s.phase, unit.removed = "player", false
local adj = R.Step(unit.pos, 3)
s.units[1].pos = adj
R.DamageUnit(s, unit, 4)
assert(z.specimenDetonated and s.units[1].hp == 2)
R.ScenarioDeath(s, unit)
assert(s.units[1].hp == 2, "The specimen must only burst once")
reward(s, 0, false)

for seed = 1, 2 do
    s = R.New(seed, "convoy")
    z = s.scenario
    assert(s.turns == 3 and #z.route == 8)
    local direction = seed == 1 and 2 or 4
    local suffix = seed == 1 and "East" or "West"
    assert(z.trainDirection == direction and z.cart == z.route[2] and z.wagon == z.route[1])
    assert(select(3, R.ScenarioMarker(s, z.cart)) == "train" .. suffix)
    assert(select(3, R.ScenarioMarker(s, z.wagon)) == "wagon" .. suffix)
    for index, p in ipairs(z.route) do
        assert(s.terrain[p] == "ground" and z.sites[p] == "rail" and not s.deploy[p] and not R.UnitAt(s, p))
        if index > 1 then assert(R.Step(z.route[index-1], direction) == p) end
    end
    s.phase = "player"
    for _, u in ipairs(s.units) do u.pos = nil end
    for turn = 1, 3 do
        s.turn = turn
        local head = z.cart
        local path = R.ScenarioTrainPath(s)
        assert(#path == 2 and path[1] == R.Step(head, direction) and path[2] == R.Step(path[1], direction))
        R.ScenarioBeforeStrikes(s)
        assert(z.cart == head, "Train must yield to enemy attacks")
        local _, _, frames = R.Replay.Collect(s, function(state) R.ScenarioAfterStrikes(state); return true end)
        assert(#frames == 2)
        for i, frame in ipairs(frames) do
            local e = frame.event
            assert(e.kind == "train" and e.from == frame.before.scenario.cart and e.to == path[i])
            assert(e.trailerFrom == frame.before.scenario.wagon and e.trailerTo == e.from)
            assert(frame.after.scenario.wagon == e.from and frame.after.scenario.cart == e.to)
        end
        assert(z.progress == turn*2 and z.wagon == path[1] and z.cart == path[2])
    end
    assert(z.delivered and z.props[z.cart] and z.props[z.wagon] and #R.ScenarioTrainPath(s) == 0)
    reward(s, 2, true)
end

for obstruction = 1, 2 do
    s, z = fixture("convoy")
    local track = R.ScenarioTrainPath(s)
    local target = s.units[1]
    target.pos = track[obstruction]
    local _, tooltip = R.ScenarioMarker(s, target.pos)
    assert(tooltip:find("Путь занят", 1, true))
    R.ScenarioAfterStrikes(s)
    assert(z.progress == obstruction-1 and target.hp == 0 and z.stopped)
    assert(z.props[z.cart].hp == 1 and z.props[z.wagon].hp == 1)
    target.pos = nil
    R.ScenarioAfterStrikes(s)
    assert(z.progress == obstruction-1 and #R.ScenarioTrainPath(s) == 0)
    reward(s, 1, false)
    R.Hit(s, z.wagon, 1)
    assert(not z.props[z.cart] and not z.props[z.wagon])
    reward(s, 0, false)
end

s, z = fixture("beacons")
for turn = 1, 4 do
    s.turn = turn
    R.ScenarioStartTurn(s)
    if turn % 2 == 0 then
        local launch = z.groups[turn / 2][1]
        for dir = 1, 4 do
            local adjacent = R.Step(launch, dir)
            assert(z.hazards[adjacent] == "exhaust")
            assert(not s.buildings[adjacent], "Launch pads must leave homes outside the exhaust")
        end
        unit = s.units[turn / 2]
        unit.pos = R.Step(launch, 2)
        assert(R.ScenarioLabel(s):find("старт сейчас", 1, true))
    end
    R.ScenarioBeforeStrikes(s)
    assert(z.progress == math.floor((turn-1)/2), "Rockets must wait until after enemy attacks")
    R.ScenarioAfterStrikes(s)
    assert(z.progress == math.floor(turn / 2))
    if turn % 2 == 0 then assert(unit.hp == 0) end
end
reward(s, 2, true)

s, z = fixture("beacons")
s.turn = 2
R.ScenarioStartTurn(s)
local launch = z.groups[1][1]
local pos = R.Step(launch, 2)
s.units[1].pos = pos
R.Hit(s, launch, 2)
assert(not R.ScenarioMarker(s, pos), "Breaking a rocket removes its exhaust warning")
R.ScenarioAfterStrikes(s)
assert(s.units[1].hp == s.units[1].maxHp and z.progress == 0)

s, z = fixture("reservists")
reward(s, 2, true)
local guard = z.groups[1][1]
unit = s.units[4]
unit.pos = R.Step(guard, 2)
assert(not R.ScenarioSupport(s, unit.pos))
s.turn = 3
assert(R.ScenarioSupport(s, unit.pos) and not R.ScenarioSupport(s, unit.pos))
R.Hit(s, guard, 2)
reward(s, 1, false)

s, z = fixture("skyfire")
s.pod = {status = "field", pos = 29}
R.ScenarioStartTurn(s)
local cells, center = 0, nil
for p in pairs(z.hazards) do
    cells = cells + 1
    assert(not s.buildings[p] and p ~= s.pod.pos and R.ScenarioBlocksSpawn(s, p))
    local adjacent = 0
    for dir = 1, 4 do if z.hazards[R.Step(p, dir)] then adjacent = adjacent + 1 end end
    if adjacent == 4 then center = p end
end
assert(cells == 5 and center)
unit = s.units[4]
unit.pos, unit.hp, unit.maxHp = center, 6, 6
R.ScenarioBeforeStrikes(s)
assert(unit.hp == 0)
reward(s, 1, true)

s, z = fixture("beacons")
s.turn = 2
launch = z.groups[1][1]
local oldHome = R.Step(launch, 3)
s.terrain[oldHome], s.buildings[oldHome] = "building", 2
R.ScenarioMigrate(s)
assert(z.hazards[R.Step(launch, 2)] and not z.hazards[oldHome])
R.ScenarioAfterStrikes(s)
assert(z.progress == 1 and s.losses == 0 and s.buildings[oldHome] == 2)

s, z = fixture("convoy")
s.turns = 4
z.route, z.cart, z.props = {9, 10, 11, 19, 20}, 9, {[9] = {kind="convoy",hp=1,maxHp=2}}
z.trainDirection, z.wagon, z.delivered = nil, nil, nil
R.ScenarioMigrate(s)
assert(s.turns == 4 and #z.route == 5 and z.stopped)
R.ScenarioBeforeStrikes(s)
assert(z.progress == 0)
reward(s, 1, false)

s, z = fixture("battery")
pos = next(z.props)
unit = s.units[4]
for _, u in ipairs(s.units) do u.pos = nil end
local target = R.Step(R.Step(pos, 1), 1)
local beyond = R.Step(target, 1)
unit.pos, unit.hp, unit.maxHp = target, 4, 4
s.units[1].pos = beyond
assert(R.ScenarioCanSupport(s))
local footprint = R.ScenarioSupportFootprint(s, target)
assert(footprint[1] == target and footprint[2] == beyond and #footprint == 2)
assert(R.ScenarioSupport(s, target) and s.units[1].hp == 1)
assert(not R.ScenarioSupport(s, target))
s.turn = 2
assert(R.ScenarioSupport(s, target) and s.units[1].hp == 0)
reward(s, 2, true)

local variations = {}
for seed = 1, 20 do
    local minefield = R.ScenarioLayout("mines", seed)
    local positions = {}
    for _, p in ipairs(minefield.points[1]) do
        local x, y = (p - 1) % 8 + 1, math.floor((p - 1) / 8) + 1
        assert(x >= 2 and x <= 7 and y >= 2 and y <= 7)
        assert(minefield.reserved[p] and not positions[p])
        positions[p] = true
    end
    assert(#minefield.points[1] == 8)
    table.sort(minefield.points[1])
    local key = table.concat(minefield.points[1], ",")
    local repeatField = R.ScenarioLayout("mines", seed)
    table.sort(repeatField.points[1])
    assert(table.concat(repeatField.points[1], ",") == key)
    variations[key] = true
end
local count = 0
for _ in pairs(variations) do count = count + 1 end
assert(count >= 15)

s, z = fixture("mines")
for i = 1, 2 do
    local p = next(z.sites)
    unit = s.units[i + 3]
    unit.pos, unit.hp, unit.maxHp = p, 6, 6
    R.ScenarioLand(s, unit)
    assert(not z.sites[p] and unit.hp == 0)
end
reward(s, 1, true)

for seed = 1, 2 do
    s = R.New(seed, "sluice")
    s.phase = "player"
    z = s.scenario
    assert(z.damRight == R.Step(z.damLeft, 2) and #z.groups[3] == 14)
    assert(s.terrain[z.damLeft] == "water" and s.terrain[z.damRight] == "water")
    assert(select(3, R.ScenarioMarker(s, z.damLeft)) == "damLeft")
    assert(select(3, R.ScenarioMarker(s, z.damRight)) == "damRight")
    local mountain
    for i, p in ipairs(z.groups[3]) do
        local row = math.ceil(i / 2)
        local side = i % 2 == 1 and z.damLeft or z.damRight
        assert(p == side + 8 * row and z.sites[p] == "channel" and not s.buildings[p])
        if s.terrain[p] == "mountain" then mountain = p end
    end
    assert(mountain, "The authored channel includes a rock outcrop")
    for _, u in ipairs(s.units) do u.pos = nil end
    local bank, bed = z.groups[3][7], z.groups[3][8]
    local ground, flyer, mech = s.units[4], s.units[5], s.units[1]
    ground.flying, ground.massive, ground.pos = false, false, bed
    flyer.flying, flyer.pos = true, bank
    mech.pos = z.groups[3][11]
    local entrance = z.groups[3][6]
    s.spawns, s.queued[entrance] = {entrance}, "scorpion"
    s.pod = {pos = z.groups[3][12], status = "field"}
    s.fire[bed], s.smoke[bank] = true, true
    local firstHalf = seed == 1 and z.damLeft or z.damRight
    R.Hit(s, firstHalf, 1)
    assert(z.props[z.damLeft].hp == 1 and z.props[z.damRight].hp == 1 and z.damHP == 1)
    assert(s.terrain[bed] ~= "water" and s.queued[entrance] == "scorpion")
    reward(s, 0, false)
    -- Fire twice at the left half, or split the two hits across the structure.
    R.Hit(s, z.damLeft, 1)
    assert(not z.props[z.damLeft] and not z.props[z.damRight])
    for _, p in ipairs(z.groups[3]) do assert(s.terrain[p] == "water" and not z.sites[p]) end
    assert(not s.mountains[mountain] and not s.fire[bed] and not s.smoke[bank])
    assert(ground.hp == 0 and flyer.hp > 0 and mech.hp > 0 and s.losses == 0)
    assert(not s.queued[entrance] and #s.spawns == 0 and s.pod.status == "destroyed")
    reward(s, 1, true)
end

s, z = fixture("sluice")
s.units[1].pos = R.Step(z.damLeft, 3)
local preview = assert(R.Preview(s, 1, z.damLeft))
assert(preview:find("Водовод открыт", 1, true))
assert(z.damHP == 2 and z.props[z.damRight] and s.terrain[z.groups[3][5]] ~= "water")
assert(R.Attack(s, 1, z.damLeft))
assert(z.damHP == 0 and s.terrain[z.groups[3][5]] == "water", "A single two-damage hit breaches both halves")

s, z = fixture("tide")
assert(s.turns == 3)
local shelter, behind = 18, 19
assert(s.terrain[shelter] == "building" and s.terrain[behind] ~= "water")
for turn = 1, 2 do
    s.turn = turn
    R.ScenarioStartTurn(s)
    pos = next(z.hazards)
    assert(pos and R.ScenarioBlocksSpawn(s, pos))
    assert(not z.hazards[shelter] and not z.hazards[behind])
    R.ScenarioBeforeStrikes(s)
    assert(s.terrain[pos] == "water" and s.terrain[shelter] == "building" and s.terrain[behind] ~= "water")
end
s.losses = 1
reward(s, 1, true)
s.losses = 2
reward(s, 0, false)

local victories = dofile("tests/player_routes.lua")

local baseGeometry, scenarioOrientations, grades = {}, {}, {}
for _, battle in ipairs(victories) do
    local id, seed, drops, turns = unpack(battle)
    local state = assert(R.New(seed, id, "normal", 1))
    if id == "defense" then
        local mask = {}
        for i, terrain in ipairs(state.terrain) do
            mask[i] = terrain == "forest" and "ground" or terrain
        end
        local key = state.layout .. "/" .. table.concat(mask, ",")
        assert(not baseGeometry[key], "Duplicate defense geometry")
        baseGeometry[key] = true
    else
        local key = id .. "/" .. seed % 2
        assert(not scenarioOrientations[key], "Duplicate scenario orientation")
        scenarioOrientations[key] = true
    end
    for i, p in ipairs(drops) do assert(R.Deploy(state, i, p)) end
    assert(R.ConfirmDeployment(state))
    for turn, orders in ipairs(turns) do
        local context = id .. " seed " .. seed .. " turn " .. turn
        assert(state.phase == "player" and state.turn == turn, context)
        for i = 1, 3 do
            local move, target = orders[2*i-1], orders[2*i]
            if state.units[i].hp > 0 then
                if move > 0 then assert(R.Move(state, i, move), context) end
                if target > 0 then assert(R.Attack(state, i, target), context)
                else R.Repair(state, i) end
            else
                assert(move == 0 and target == 0, context)
            end
        end
        if orders[7] then assert(R.ScenarioSupport(state, orders[7]), context) end
        assert(R.EndTurn(state), context)
    end
    assert(state.phase == "won" and state.scenarioSuccess and state.reputation == R.ScenarioById[id].maxReward,
        "Full objective win expected for " .. id .. " seed " .. seed)
    local rank=R.Score(state)
    assert(rank.total<=1000 and rank.rows[3].points==140 and not rank.approximate)
    grades[rank.grade]=(grades[rank.grade] or 0)+1
end
local function keyCount(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end
assert(keyCount(baseGeometry) == 12 and keyCount(scenarioOrientations) == 18)

assert(grades.A and grades.S, "Expected strong victories and a playable platinum result")
assert(maps == 10040 and finished == 100)
local summary = string.format("OK: %d generated maps, %d complete trial fights, %d trial moves; 30 additional full-objective wins across all layouts and reflections.", maps, finished, moves)
print(summary)
return summary
