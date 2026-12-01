-- Run from the project root with lua5.1 tests/enemies.lua.
dofile("tests/frame_mock.lua")
for _, name in ipairs({"Core", "Machines", "Scenarios", "Mission", "Battle", "Encounter", "Objectives", "Replay"}) do
    dofile("RiftWatch/" .. name .. ".lua")
end
local R = RiftWatch

-- Put the defenders out of enemy range unless the fixture places them explicitly.
local function board(scenarioId)
    local s = {
        units = {}, terrain = {}, buildings = {}, mountains = {}, ice = {}, fire = {}, smoke = {},
        spawns = {}, queued = {}, log = {}, losses = 0, maxLosses = 3, gridDefense = 20,
        rng = 91024, seed = 1, blocked = 0, turn = 4, turns = 4, phase = "player",
        scenarioId = scenarioId or "defense",
        scenario = {props = {}, sites = {}, groups = {}, hazards = {}, progress = 0, shots = 0}
    }
    for p = 1, 64 do s.terrain[p] = "ground" end
    R.AddUnit(s, "combat", 55, "mech")
    R.AddUnit(s, "cannon", 56, "mech")
    R.AddUnit(s, "artillery", 63, "mech")
    return s
end

local function district(s, p, hp)
    s.terrain[p], s.buildings[p] = "building", hp
end

local function losses()
    local s = board()
    s.units[1].pos = 10
    district(s, 11, 2)
    local originalRoll, value, draws = R.Roll, 20, 0
    R.Roll = function(_, sides)
        assert(sides == 100)
        draws = draws + 1
        return value
    end
    local preview = assert(R.Preview(s, 1, 11))
    assert(preview:find("2/3", 1, true) and preview:find("20%", 1, true))
    assert(s.buildings[11] == 2 and s.losses == 0 and draws == 0 and not s.ruins)
    R.Hit(s, 11, 2)
    assert(s.losses == 0 and s.buildings[11] == 2 and draws == 1)
    value = 21
    R.Hit(s, 11, 3)
    assert(s.losses == 2 and not s.buildings[11] and s.ruins[11] and draws == 2)
    district(s, 12, 2)
    R.Hit(s, 12, 2)
    assert(s.phase == "lost" and s.losses == 3 and draws == 3)
    R.Roll = originalRoll
end

local function firefly()
    local s = board()
    local enemy = R.AddUnit(s, "firefly", 33, "enemy")
    enemy.move = 0
    district(s, 36, 2)
    R.BeginTurn(s)
    assert(enemy.intent and enemy.intent.range == 3 and R.Threats(s, enemy)[1] == 36)
    s.terrain[34], s.mountains[34] = "mountain", 2
    assert(R.Threats(s, enemy)[1] == 34 and R.ThreatDamage(s, enemy, 36) == 0)
    assert(R.ThreatDamage(s, enemy, 34) == 1)
    R.Push(s, 33, 3)
    assert(enemy.pos == 41 and R.Threats(s, enemy)[1] == 48)
    s.smoke[41] = true
    assert(#R.Threats(s, enemy) == 0)
    s.smoke[41] = nil
    enemy.pos = 48
    assert(#R.Threats(s, enemy) == 0, "A displaced shot cannot wrap around the board")
end

local function scorpion()
    local s = board()
    local enemy = R.AddUnit(s, "scorpion", 9, "enemy")
    enemy.move = 2
    s.terrain[1], s.terrain[10], s.mountains[10], s.terrain[17] = "chasm", "mountain", 2, "water"
    local reachable = R.Reachable(s, enemy)
    assert(not next(reachable))
    enemy.pos, enemy.move = 11, 0
    s.units[1].pos = 12
    R.BeginTurn(s)
    assert(enemy.pos == 11 and R.IsWebbed(s, s.units[1]) and not R.Move(s, 1, 13))
    assert(R.AttackTargets(s, s.units[1])[11], "Web must permit attacking")
    R.Push(s, 11, 3)
    assert(not R.IsWebbed(s, s.units[1]))
    R.Push(s, 19, 1)
    assert(not R.IsWebbed(s, s.units[1]), "Returning to the same tile must not reinstate a broken web")
    enemy.pos = 9
    R.Push(s, 9, 3)
    assert(enemy.hp == 0 and not R.UnitAt(s, 17))
end

local function flyingAura()
    local s = board()
    local enemy = R.AddUnit(s, "hornet", 28, "enemy")
    local psion = R.AddUnit(s, "psion", 38, "enemy")
    enemy.intent = {dir = 2, range = 1}
    s.terrain[36], s.terrain[44] = "water", "chasm"
    R.RefreshAura(s)
    assert(enemy.hp == 3 and enemy.maxHp == 3)
    R.Push(s, 28, 3)
    assert(enemy.pos == 36 and R.ThreatDamage(s, enemy, 37) == 1)
    R.Push(s, 36, 3)
    assert(enemy.pos == 44 and enemy.hp == 3)
    R.DamageUnit(s, enemy, 2)
    R.DamageUnit(s, psion, 2)
    assert(enemy.hp == 0 and #R.Threats(s, enemy) == 0)
end

local function landingAndCollision()
    local s = board("mines")
    local mech = s.units[1]
    mech.pos, mech.hp, s.units[2].pos = 9, 1, 10
    s.scenario.sites[17] = "mine"
    s.scenario.props[11] = {kind = "gun", hp = 2, maxHp = 2}
    assert(not R.Reachable(s, mech)[11] and R.ShotEnd(s, 10, 2) == 11)
    assert(R.Preview(s, 2, 11):find("1/2", 1, true) and s.scenario.props[11].hp == 2)
    assert(R.Attack(s, 2, 11) and not s.scenario.props[11] and s.scenario.props[12].hp == 1 and s.losses == 0)
    assert(R.Move(s, 1, 17) and mech.hp == 0 and not s.scenario.sites[17])
    assert(R.UndoMove(s, 1) and mech.hp == 1 and mech.pos == 9 and s.scenario.sites[17] == "mine")
    R.Push(s, 12, 4)
    assert(s.scenario.props[11].hp == 1)
    R.Push(s, 10, 2)
    assert(s.units[2].hp == 2 and s.units[2].pos == 10 and not s.scenario.props[11] and s.losses == 0)

    -- Striking an occupant's tile is not a new entry onto a floor effect.
    s.scenario.sites[10] = "mine"
    R.Hit(s, 10, 1)
    assert(s.units[2].hp == 1 and s.scenario.sites[10] == "mine")
end

local function scenarioPhases()
    local s = board("battery")
    local enemy = R.AddUnit(s, "firefly", 17, "enemy")
    enemy.move = 0
    s.scenario.props[20] = {kind = "gun", hp = 2, maxHp = 2}
    R.BeginTurn(s)
    assert(R.Threats(s, enemy)[1] == 20)
    assert(R.EndTurn(s) and s.scenario.props[20].hp == 1 and s.reputation == 1)

    -- Warning -> flooding -> enemy attack -> emergence -> scoring, on the final turn.
    s = board("tide")
    enemy = R.AddUnit(s, "firefly", 17, "enemy")
    enemy.move = 0
    s.scenario.groups[4] = {17}
    district(s, 20, 2)
    R.BeginTurn(s)
    assert(s.checkpoint.scenario.hazards[17] == "water" and R.Threats(s, enemy)[1] == 20)
    s.spawns, s.queued, s.scenario.sites[10] = {10}, {[10] = "scorpion"}, "mine"
    assert(R.EndTurn(s) and s.phase == "won" and enemy.hp == 0 and s.losses == 0)
    assert(s.buildings[20] == 2 and s.scenario.progress == 1 and s.reputation == 1)
    assert(s.units[5].kind == "scorpion" and s.units[5].hp == 0 and not s.scenario.sites[10])
end

local function sluicePreview()
    local s = board("sluice")
    s.units[1].pos = 10
    s.scenario.groups = {{11}, {28}, {19, 20}}
    for _, p in ipairs({11, 28}) do s.scenario.props[p] = {kind = "dam", hp = 1, maxHp = 1} end
    s.scenario.sites[19], s.scenario.sites[20] = "channel", "channel"
    local enemy = R.AddUnit(s, "scorpion", 19, "enemy")
    s.queued[20], s.spawns[1] = "scorpion", 20
    R.Hit(s, 28, 1)
    assert(s.scenario.progress == 1 and s.terrain[19] == "ground")
    local rng, logLength = s.rng, #s.log
    local preview = assert(R.Preview(s, 1, 11))
    assert(preview:find("Водовод открыт", 1, true))
    assert(s.scenario.props[11].hp == 1 and s.scenario.progress == 1 and s.scenario.sites[19] == "channel")
    assert(s.queued[20] == "scorpion" and s.spawns[1] == 20 and enemy.hp > 0 and s.terrain[19] == "ground")
    assert(#s.log == logLength and s.rng == rng)
    assert(R.Attack(s, 1, 11) and s.scenario.progress == 2)
    assert(enemy.hp == 0 and s.terrain[19] == "water" and not s.queued[20] and #s.spawns == 0)
end

local function enemyPlanning()
    local s=board()
    s.units[1].pos=28
    district(s,26,2)
    local bug=R.AddUnit(s,"scorpion",27,"enemy")
    bug.move=0
    local targets={}
    local rng=s.rng
    for seed=1,96 do
        s.seed=seed
        local order=R.ChooseEnemyAction(s,bug)
        assert(order.pos==27 and (order.target==26 or order.target==28))
        assert(R.ChooseEnemyAction(s,bug).target==order.target and s.rng==rng and bug.pos==27)
        targets[order.kind]=(targets[order.kind] or 0)+1
    end
    assert(math.abs(targets.house-targets.mech)<22,"houses and mechs must compete equally")
    bug.previousTarget=26
    local repeats=0
    for seed=1,96 do
        s.seed=seed
        if R.ChooseEnemyAction(s,bug).target==26 then repeats=repeats+1 end
    end
    assert(repeats>0 and repeats<36,"repetition should be less likely without forbidding it")

    s=board()
    s.units[1].pos=31
    district(s,25,1)
    bug=R.AddUnit(s,"firefly",28,"enemy")
    bug.move=0
    local blocker=R.AddUnit(s,"scorpion",29,"enemy")
    assert(R.ChooseEnemyAction(s,bug).target==25,"projectile must stop at the friendly blocker")
    blocker.pos=22
    s.buildings[25],s.terrain[25]=nil,"ground"
    assert(R.ChooseEnemyAction(s,bug).target==31)
    s.smoke[28]=true
    assert(not R.ChooseEnemyAction(s,bug).dir)

    s=board()
    s.units[1].pos=31
    bug=R.AddUnit(s,"firefly",20,"enemy")
    bug.move=1
    s.fire[28]=true
    assert(not R.ChooseEnemyAction(s,bug).dir,"decline an attack that needs new fire exposure")
    s.fire[28]=nil
    local earlier=R.AddUnit(s,"firefly",25,"enemy")
    earlier.intent={dir=2}
    local where=R.ChooseEnemyAction(s,bug)
    assert(where.pos~=28,"a candidate that intercepts an earlier shot is dangerous")
    earlier.intent=nil
    assert(R.ChooseEnemyAction(s,bug).target==31 and R.ChooseEnemyAction(s,bug).pos==28)
end

losses()
firefly()
scorpion()
flyingAura()
landingAndCollision()
scenarioPhases()
sluicePreview()
enemyPlanning()
print("Regional enemies, damage, map events, undo, and enemy planning passed.")
