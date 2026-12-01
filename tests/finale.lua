-- Run from the project root with Lua 5.1.
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file=line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/"..file) end
end
AddonLoaded()
local R=RiftWatch

local locked, reason=R.New(1,"finale","heroic")
assert(not locked and reason and not R.CanStartScenario("finale"))
for seed=1,30 do assert(R.New(seed,"random").scenarioId~="finale") end
local count, required=R.Leaders.VictoryCount()
assert(count==0 and required==10)
for _,spec in ipairs(R.Scenarios) do
    if not spec.requiresVictories then
        assert(not R.CanStartScenario("finale"))
        assert(R.Leaders.RecordVictory(spec.id))
    end
end
assert(R.CanStartScenario("finale"))
assert(not R.CanStartScenario("finale","heroic"))
assert(not R.New(1,"finale","heroic"))
R.Leaders.UnlockFinale()
assert(not R.CanStartScenario("finale","heroic"))

-- Pick a code that selects the finale when the random pool contains all maps.
local finaleCode
for seed=1,1000 do
    local rng={rng=seed}
    R.Roll(rng,#R.Scenarios)
    if R.Roll(rng,#R.Scenarios)==#R.Scenarios then finaleCode=seed; break end
end
assert(finaleCode and R.New(finaleCode,"random","normal").scenarioId=="finale")
assert(R.New(finaleCode,"random","heroic").scenarioId~="finale")

-- The mere presence of a Heroic score, especially for a defeat, cannot open the finale.
assert(R.Leaders.Record("defense",760,"B","heroic"))
assert(not R.Leaders.HasVictory("defense","heroic"))
assert(R.Leaders.Record("defense",761,"B","heroic"))
assert(R.Leaders.HasVictory("defense","heroic"))
assert(R.Leaders.Record("specimen",1260,"SS","heroic",R.ObjectiveRatingVersion))
assert(R.Leaders.HasVictory("specimen","heroic") and R.Leaders.VictoryCount("heroic")==2)
for _,spec in ipairs(R.Scenarios) do
    if not spec.requiresVictories and not R.Leaders.HasVictory(spec.id,"heroic") then
        assert(not R.CanStartScenario("finale","heroic"))
        local result=assert(R.New(1,spec.id,"heroic"))
        result.phase="won"
        R.RecordFinishedBattle(result)
        assert(R.Leaders.HasVictory(spec.id,"heroic"))
    end
end
assert(R.Leaders.VictoryCount("heroic")==10 and R.CanStartScenario("finale","heroic"))
assert(R.New(finaleCode,"random","heroic").scenarioId=="finale")

local function deploySquad(s)
    local nextMachine=1
    for p=1,64 do
        if s.deploy[p] and not R.UnitAt(s,p) then
            assert(R.Deploy(s,nextMachine,p))
            nextMachine=nextMachine+1
            if nextMachine>3 then break end
        end
    end
    assert(R.ConfirmDeployment(s))
end

for _,mode in ipairs({"normal","heroic"}) do
    for seed=1,60 do
        local s=assert(R.New(seed,"finale",mode))
        local z=s.scenario
        local boss=s.units[z.bossId]
        local hall=z.props[z.hallPos]
        assert(s.layout=="rw_finale_"..(1+math.floor((seed-1)/2)%3))
        assert(hall.hp==4 and not s.deploy[z.hallPos] and s.terrain[z.hallPos]=="ground")
        assert(R.ScenarioTarget(s,z.hallPos) and R.ScenarioSolid(s,z.hallPos))
        assert(boss.kind=="boss" and not boss.elite and boss.pos==z.groups[2][1])
        assert(boss.hp==(mode=="heroic" and 11 or 9) and R.EnemyDamage(boss)==(mode=="heroic" and 2 or 1))
        assert(boss.silkAnchor==(mode=="heroic" and true or nil))
        assert(R.Iso.ObjectSprite(s,z.hallPos,"hall")==129)
        if seed%2==1 then
            local mirrored=assert(R.New(seed+1,"finale",mode)).scenario
            local function reflect(p) return p+7-2*((p-1)%8) end
            assert(reflect(z.hallPos)==mirrored.hallPos and reflect(boss.pos)==mirrored.groups[2][1])
        end
        deploySquad(s)
        local limited=mode=="heroic" and s.layout~="rw_finale_3"
        assert(#s.spawns==(limited and 1 or 2))
        for _,p in ipairs(s.spawns) do assert(s.queued[p]) end
    end
end

-- A deployment saved before the cap was introduced retains its original opening.
local resumed=assert(R.New(1,"finale","heroic"))
resumed.scenario.heroicFirstWave=nil
deploySquad(resumed)
assert(#resumed.spawns==2)
local oldOpening=assert(R.New(1,"finale","heroic",1))
deploySquad(oldOpening)
assert(#oldOpening.spawns==2)
local later=assert(R.New(1,"finale","heroic"))
deploySquad(later)
assert(R.EndTurn(later) and later.phase=="player" and later.turn==2)
assert(#later.spawns>1)

local function finalTurn(mode, balanceVersion)
    local s=assert(R.New(1,"finale",mode,balanceVersion))
    local z=s.scenario
    z.props[z.hallPos],z.hallPos=nil,14
    z.props[14]={kind="hall",hp=4,maxHp=4}
    s.phase,s.turn,s.gridDefense="player",s.turns,0
    s.units[1].pos,s.units[2].pos,s.units[3].pos=13,52,53
    for id=4,z.bossId-1 do s.units[id].hp,s.units[id].pos=0,nil end
    for _,p in ipairs({12,13,14,20,21,22,52,53}) do
        s.terrain[p],s.buildings[p],s.mountains[p]="ground",nil,nil
    end
    local boss=s.units[z.bossId]
    boss.pos,boss.intent=12,{dir=2,range=2}
    return s,boss
end

local field,boss=finalTurn("heroic")
assert(table.concat(R.Threats(field,boss),",")=="13,14")
assert(R.ThreatDamage(field,boss,13)==2 and R.ThreatDamage(field,boss,14)==2)
field.smoke[12]=true
assert(#R.Threats(field,boss)==0)
field.smoke[12]=nil
R.Push(field,12,3)
assert(table.concat(R.Threats(field,boss),",")=="21,22")
R.Push(field,20,1)
local ok,why,timeline=R.Replay.Collect(field,R.EndTurn)
assert(ok,why)
local hits={}
for _,frame in ipairs(timeline or {}) do
    local event=frame.event
    if event.kind=="strike" and event.id==boss.id then
        assert(event.ordinal==1)
        hits[#hits+1]=event.to
    end
end
assert(table.concat(hits,",")=="13,14" and field.units[1].hp==1)
assert(field.phase=="lost" and field.defeatReason:find("Прядильщица",1,true))
assert(field.scenario.props[14].hp==2 and field.losses==0)

local collapse=finalTurn("heroic")
collapse.scenario.props[14].hp=2
assert(R.EndTurn(collapse) and collapse.phase=="lost" and collapse.losses==0)
assert(collapse.ruins[14] and collapse.scenario.sites[14]=="hallRuins")
assert(collapse.defeatReason=="Ратуша разрушена.")

local breached,silenced=finalTurn("normal")
breached.scenario.props[14].hp=3
R.DamageUnit(breached,silenced,silenced.hp)
assert(R.EndTurn(breached) and breached.phase=="won")
local finalGoals=R.ObjectiveReport(breached)
assert(finalGoals[1].done and finalGoals[2].failed)
assert(breached.reputation==1 and not breached.scenarioSuccess)

local anchored,spider=finalTurn("heroic")
anchored.terrain[11],anchored.buildings[11],anchored.mountains[11]="water",nil,nil
R.Checkpoint(anchored)
local preview=assert(R.Preview(anchored,1,12))
assert(preview:find("Страховочная нить",1,true))
assert(spider.silkAnchor and spider.hp==11 and spider.intent and spider.pos==12)
assert(R.Attack(anchored,1,12))
assert(spider.silkAnchor==false and spider.hp==7 and spider.pos==12 and #R.Threats(anchored,spider)==0)
R.Push(anchored,12,4)
assert(spider.hp==0 and spider.pos==11)
assert(R.ResetTurn(anchored))
assert(anchored.units[anchored.scenario.bossId].silkAnchor)

local legacy,oldSpider=finalTurn("heroic",1)
legacy.terrain[11],legacy.buildings[11],legacy.mountains[11]="water",nil,nil
assert(oldSpider.hp==7 and oldSpider.silkAnchor==nil)
assert(R.Attack(legacy,1,12))
assert(oldSpider.hp==0 and oldSpider.pos==11)

local protected=finalTurn("normal")
local oldRoll,calls=R.Roll,0
R.Roll=function(_,sides) assert(sides==100); calls=calls+1; return 35 end
protected.gridDefense=35
assert(R.Preview(protected,1,14):find("35%",1,true) and calls==0)
assert(protected.scenario.props[14].hp==4)
R.Hit(protected,14,1)
assert(protected.scenario.props[14].hp==4 and calls==1)
R.Roll=oldRoll

local function replay(mode,id,seed,deploy,orders)
    local s=assert(R.New(seed,id,mode))
    for id,p in ipairs(deploy) do assert(R.Deploy(s,id,p)) end
    assert(R.ConfirmDeployment(s))
    for turn,order in ipairs(orders) do
        assert(s.turn==turn)
        for id=1,3 do
            local step,target=order[2*id-1],order[2*id]
            if step~=0 then assert(R.Move(s,id,step)) end
            if target~=0 then assert(R.Attack(s,id,target)) else R.Repair(s,id) end
        end
        assert(R.EndTurn(s))
    end
    assert(s.phase=="won")
    local hall=s.scenario.props[s.scenario.hallPos]
    local pristine=hall.hp==hall.maxHp
    assert(s.scenarioSuccess==pristine and s.reputation==(pristine and 2 or 1))
    return R.Score(s)
end

local tested={}
for _,route in ipairs(dofile("tests/finale_normal_routes.lua")) do
    local seed=route[2]
    replay("normal",unpack(route))
    tested[seed%6]=true
end
for variant=0,5 do assert(tested[variant]) end
local prismatic=replay("heroic","finale",116,{50,36,45},{{43,35,21,20,30,27},
    {35,27,15,12,31,27},{34,26,21,37,15,13},{35,27,14,12,5,3}})
assert(prismatic.grade=="SSS" and prismatic.total==1210 and prismatic.maxTotal==1210)
print("Finale passed: 120 boards, six Normal wins, Heroic SSS, silk anchor preview/rewind, and both defeat conditions.")
