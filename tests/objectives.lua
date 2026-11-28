-- Load exactly the files used by the game.
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file=line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/"..file) end
end
AddonLoaded()
local R=RiftWatch

for _,spec in ipairs(R.Scenarios) do
    if not spec.requiresVictories then
        local variants={}
        for seed=1,80 do
            local s=assert(R.New(seed,spec.id))
            local report=R.ObjectiveReport(s)
            assert(#report==2 and report[1].id~=report[2].id and report[1].status=="pending")
            variants[report[2].id]=true
            for _,job in ipairs(report) do
                assert(job.status=="pending" and #job.detail>0 and job.target>0)
                if job.position then assert(s.buildings[job.position]) end
            end
            local original=s.rng
            R.ObjectiveSetup(s)
            assert(s.rng==original and R.ObjectiveReport(s)[2].id==report[2].id)
        end
        local first=assert(next(variants))
        assert(next(variants,first),spec.id.." receives no variation in extra tasks")
    end
end

local function testField(id, seed)
    local s=R.New(seed or 5,id)
    s.phase="player"
    for i=1,3 do s.units[i].pos=nil end
    for i=#s.units,4,-1 do s.units[i]=nil end
    s.gridDefense=0
    return s
end

local function jobs(s,a,b)
    s.objectives.ids={a,b}
    return s.objectives
end

-- A genuine cannon impact moves the raider and takes its aim off the house.
local s=testField("defense")
for p=1,64 do s.terrain[p],s.buildings[p]="ground",nil end
s.buildings[20], s.terrain[20] = 2, "building"
s.units[2].pos=27
local enemy=R.AddUnit(s,"scorpion",19,"enemy")
enemy.intent={dir=2}
local state=jobs(s,"divert","shove")
R.Checkpoint(s)
assert(R.Preview(s,2,19) and not state.divert and not state.shove)
assert(R.Attack(s,2,19) and enemy.pos==11 and s.buildings[20]==2)
assert(state.divert==1 and state.shove==1 and R.ObjectiveTally(s)==1)
assert(R.ResetTurn(s) and R.ObjectiveTally(s)==0)

-- The same shove cannot pay the distinct-enemy bonus twice.
s=testField("defense")
s.units[2].pos=27
for p=1,64 do s.terrain[p],s.buildings[p]="ground",nil end
enemy=R.AddUnit(s,"scorpion",19,"enemy")
state=jobs(s,"shove","squad")
assert(R.Attack(s,2,19) and state.shove==1 and state.squad==1)
s.units[2].acted=nil
assert(R.Attack(s,2,11) and state.shove==1 and state.squad==1)
assert(R.ObjectiveTally(s)==0)

-- A hit moving the attack onto another friendly mech fails the cover task.
s=testField("defense")
for p=1,64 do s.terrain[p],s.buildings[p]="ground",nil end
s.buildings[20],s.terrain[20] = 2,"building"
s.units[2].pos,s.units[1].pos=27,12
enemy=R.AddUnit(s,"scorpion",19,"enemy")
enemy.intent={dir=2}
state=jobs(s,"divert","shove")
assert(R.Attack(s,2,19) and not state.divert)

for _,occupied in ipairs({false,true}) do
    s=testField("beacons")
    s.turn=2
    if occupied then
        local p=R.Step(s.scenario.groups[1][1],1)
        s.units[1].pos=p
    end
    R.ScenarioAfterStrikes(s)
    assert(s.scenario.progress==1 and (s.objectives.launch==1)==not occupied)
end

local function finishRoute(route)
    local scenario,seed,drops,turns=unpack(route)
    local field=R.New(seed,scenario,"normal",1)
    for id,p in ipairs(drops) do assert(R.Deploy(field,id,p)) end
    assert(R.ConfirmDeployment(field))
    for _,orders in ipairs(turns) do
        for id=1,3 do
            if field.units[id].hp>0 then
                local move,attack=orders[2*id-1],orders[2*id]
                if move>0 then assert(R.Move(field,id,move)) end
                if attack>0 then assert(R.Attack(field,id,attack)) else R.Repair(field,id) end
            end
        end
        if orders[7] then assert(R.ScenarioSupport(field,orders[7])) end
        assert(R.EndTurn(field))
    end
    assert(field.phase=="won" and field.scenarioSuccess)
    return field
end

local routes=dofile("tests/player_routes.lua")
local pairsCompleted = {}
for _,route in ipairs(routes) do
    local field=finishRoute(route)
    local complete,total=R.ObjectiveTally(field)
    assert(complete==2 and total==2, field.scenarioId.." seed "..field.seed)
    local score=R.Score(field)
    assert(score.rows[3].points==140 and score.rows[4].points==110)
    pairsCompleted[field.scenarioId]=true
    if field.scenarioId=="specimen" or field.scenarioId=="sluice" then
        assert(score.grade=="A" or score.grade=="S",field.scenarioId.." earned "..score.grade)
    end
end
for _,spec in ipairs(R.Scenarios) do
    if not spec.requiresVictories then
        assert(pairsCompleted[spec.id],spec.id.." is missing a proven win with both optional tasks")
    end
end
print("Objectives: 800 generated pairs, deterministic routes and preview, duplicate prevention, safe rocket launch, rewind.")
print("Both optional objectives completed in all "..#routes.." victories. Verified all ten missions.")
