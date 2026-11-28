-- Run from the project root with Lua 5.1.
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file=line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/"..file) end
end
AddonLoaded()
local R=RiftWatch
local function banner(s)
    return R.Difficulty(s).name
end
assert(banner({})=="Нормальная")
assert(not R.New(1,"defense","unfair"))

local function checkParty(s)
    local n=0
    for _,unit in ipairs(s.units) do
        if unit.team=="enemy" and unit.hp>0 and unit.elite then
            n=n+1
            assert(unit.kind~="psion")
            assert(R.EnemyDamage(unit)==2)
            assert(R.UnitName(unit):find("элита",1,true))
        end
    end
    for p in pairs(s.queuedElites or {}) do
        assert(s.queued[p])
        n=n+1
    end
    assert(n<=1,"A second elite cannot be living or queued")
    return n
end

local fields, eliteOpenings, eliteWaves=0,0,0
for _,spec in ipairs(R.Scenarios) do
    if not R.CanStartScenario or R.CanStartScenario(spec.id) then
        for _,seed in ipairs({1,2,8,17,23,54,1073741823,2147483645,2147483646}) do
            local ordinary=assert(R.New(seed,spec.id))
            local explicit=assert(R.New(seed,spec.id,"normal"))
            assert(ordinary.difficulty=="normal" and explicit.difficulty=="normal")
            assert(ordinary.layout==explicit.layout and table.concat(ordinary.terrain)==table.concat(explicit.terrain))
            for i,enemy in ipairs(ordinary.startingEnemies) do
                local expected=explicit.startingEnemies[i]
                assert(enemy.kind==expected.kind and enemy.pos==expected.pos and not enemy.elite and not expected.elite)
            end
            local field=assert(R.New(seed,spec.id,"heroic"))
            fields=fields+1
            assert(field.difficulty=="heroic" and banner(field)=="Героическая")
            assert(#field.startingEnemies==(spec.openingEnemies or 3))
            assert(field.layout==ordinary.layout and table.concat(field.terrain)==table.concat(ordinary.terrain))
            eliteOpenings=eliteOpenings+checkParty(field)
            if field.scenario.specimenId then assert(not field.units[field.scenario.specimenId].elite) end
            for id=1,3 do
                for p=1,64 do
                    if field.deploy[p] and field.terrain[p]~="water" and not R.UnitAt(field,p) then
                        assert(R.Deploy(field,id,p))
                        break
                    end
                end
            end
            local ok,why,timeline=R.Replay.Collect(field,R.ConfirmDeployment)
            assert(ok,why)
            assert(timeline and timeline[1].before.difficulty=="heroic" and timeline[1].after.difficulty=="heroic")
            checkParty(field)
            if field.phase=="player" then assert(R.ResetTurn(field) and field.difficulty=="heroic") end
            for _=1,field.turns do
                if field.phase~="player" then break end
                for p in pairs(field.queued) do
                    if field.queuedElites[p] then eliteWaves=eliteWaves+1 end
                end
                assert(R.EndTurn(field))
                checkParty(field)
            end
        end
    end
end
assert(fields>=90 and eliteOpenings>0 and eliteWaves>0)

local field=assert(R.New(7,"defense","heroic"))
field.units,field.spawns,field.queued,field.queuedElites={},{},{},{}
field.terrain[17],field.terrain[18],field.terrain[51],field.terrain[54]="ground","ground","ground","ground"
for i,kind in ipairs({"combat","cannon","artillery"}) do R.AddUnit(field,kind,({18,51,54})[i],"mech") end
local elite=R.AddUnit(field,"scorpion",17,"enemy",true)
elite.intent={dir=2,range=1}
assert(elite.hp==5 and R.ThreatDamage(field,elite,18)==2 and R.ThreatDamage(field,elite,25)==0)
field.phase,field.turn="player",field.turns
assert(R.EndTurn(field) and field.units[1].hp==1 and field.scoreStats.mechDamage==2)
print("Heroic difficulty passed: "..fields.." checks, "..eliteOpenings.." opening elites, "..eliteWaves.." elite warnings.")

local routes=dofile("tests/heroic_routes.lua")
local layouts={}
local flawless=0
assert(not R.CanStartScenario("finale"))
for _,route in ipairs(routes) do
    local id,seed,drops,turns=unpack(route)
    local battle=assert(R.New(seed,id,"heroic",1))
    for index,pos in ipairs(drops) do assert(R.Deploy(battle,index,pos)) end
    assert(R.ConfirmDeployment(battle))
    for turn,row in ipairs(turns) do
        assert(battle.phase=="player" and battle.turn==turn)
        for index=1,3 do
            local move,target=row[index*2-1],row[index*2]
            if battle.units[index].hp>0 then
                if move>0 then assert(R.Move(battle,index,move)) end
                if target>0 then assert(R.Attack(battle,index,target)) else R.Repair(battle,index) end
            else
                assert(move==0 and target==0)
            end
        end
        if row[7] then assert(R.ScenarioSupport(battle,row[7])) end
        assert(R.EndTurn(battle))
    end
    assert(battle.phase=="won",id.." / "..seed)
    R.RecordFinishedBattle(battle)
    local outcome=R.Score(battle)
    assert(R.ScoreRecordValid(outcome.total,outcome.grade,"heroic",1))
    if id=="sluice" then assert(battle.scenarioSuccess and R.ObjectiveTally(battle)==2) end
    if outcome.grade=="SSS" then
        assert(outcome.total==1360 and battle.losses==0 and battle.scoreStats.mechDamage==0)
        flawless=flawless+1
    end
    layouts[id]=layouts[id] or {}
    local layout=battle.layout..":"..(seed%2)
    if id=="defense" then
        local original=R.GenerateMission(seed,id,"heroic")
        local tiles={}
        for pos,terrain in ipairs(original.terrain) do tiles[pos]=terrain=="forest" and "ground" or terrain end
        layout=original.layout..table.concat(tiles,",")
    end
    layouts[id][layout]=true
end
for _,spec in ipairs(R.Scenarios) do
    local count=0
    for _ in pairs(layouts[spec.id] or {}) do count=count+1 end
    local expected=spec.id=="defense" and 12 or spec.layouts and 2*#spec.layouts or 2
    assert(count==expected, spec.id.." should cover "..expected.." layouts, including mirrors")
end
assert(flawless>0, "Prismatic must be reachable by legal player commands")
print("Heroic winning routes: "..#routes..", prismatic paths: "..flawless..".")
