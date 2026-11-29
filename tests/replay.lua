-- From the project root: lua5.1 tests/replay.lua
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file = line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/" .. file) end
end
AddonLoaded()

local R = RiftWatch
local replay = R.Replay

local function world()
    local s = R.New(175, "defense", "normal", 1)
    for p = 1, 64 do s.terrain[p] = "ground" end
    s.units, s.buildings, s.mountains, s.spawns, s.queued = {}, {}, {}, {}, {}
    s.phase, s.turn, s.gridDefense = "player", 4, 0
    for i, kind in ipairs({"combat", "cannon", "artillery"}) do
        R.AddUnit(s, kind, 41 + i, "mech")
    end
    return s
end

local function collect(s, action, ...)
    local ok, why, frames = replay.Collect(s, action, ...)
    assert(ok, why)
    return assert(frames, "expected at least one animated beat")
end

local s = world()
s.units[1].pos, s.units[1].move = 9, 4
s.terrain[10], s.mountains[10] = "mountain", 2
local frames = collect(s, R.Move, 1, 11)
local frame = frames[1]
assert(#frames == 1 and frame.event.kind == "move")
assert(table.concat(frame.event.path, ",") == "9,1,2,3,11")
assert(frame.before.units[1].pos == 9 and frame.after.units[1].pos == 11)
s.units[1].pos = 12
assert(frame.after.units[1].pos == 11, "animation views alias the live board")

s = world()
s.units[1].pos = 19
local foe = R.AddUnit(s, "scorpion", 20, "enemy")
frames = collect(s, R.Attack, 1, 20)
assert(#frames == 3 and frames[1].event.kind == "strike" and frames[1].event.style == "melee")
assert(frames[2].event.kind == "impact" and frames[2].after.units[foe.id].hp == 1)
assert(frames[3].event.kind == "push" and frames[3].event.from == 20 and frames[3].event.to == 21)
assert(foe.pos == 21 and foe.hp == 1)

s = world()
s.units[1].pos = 19
foe = R.AddUnit(s, "scorpion", 20, "enemy")
s.terrain[21], s.mountains[21] = "mountain", 2
frames = collect(s, R.Attack, 1, 20)
assert(frames[3].event.kind == "collision" and frames[3].event.pos == 21)
assert(foe.hp == 0 and s.mountains[21] == 1)

s = world()
local first = R.AddUnit(s, "hornet", 3, "enemy")
first.hp, first.burning, first.intent = 1, true, {dir=3, range=1}
local second = R.AddUnit(s, "firefly", 4, "enemy")
second.intent = {dir=3, range=4}
local third = R.AddUnit(s, "scorpion", 5, "enemy")
third.intent = {dir=3, range=1}
frames = collect(s, R.EndTurn)
local ordinals = {}
for _, f in ipairs(frames) do
    if f.event.kind == "strike" then ordinals[#ordinals+1] = f.event.ordinal end
end
assert(table.concat(ordinals, ",") == "2,3", "advertised attack numbers changed in replay")
assert(s.phase == "won")

local seen, finishCount = {}, 0
local parent = CreateFrame("Frame")
replay.Play(parent, frames, function(f, progress)
    assert(progress >= 0 and progress <= 1)
    if seen[#seen] ~= f then seen[#seen+1] = f end
end, function() finishCount = finishCount + 1 end)
assert(#seen == 1 and finishCount == 0, "the replay must return before the first impact resolves visually")
for _=1,150 do MockTick(0.05) end
assert(#seen == #frames and finishCount == 1)
for i, f in ipairs(seen) do assert(f == frames[i], "clock changed event order") end
replay.Play(parent, frames, function() end, function() finishCount = finishCount+1 end)
replay.Finish()
MockTick(0.05)
replay.Finish()
assert(finishCount == 2, "skip must clean up and finish exactly once")

-- Three stationary actors must announce independently, including a non-attacker.
-- Each individual web and each new fissure changes only its own snapshot.
local function formation()
    local field=world()
    field.pod,field.crystalPlanned=nil,true
    field.turn,field.turns=1,4
    field.units[1].pos,field.units[2].pos,field.units[3].pos=19,38,63
    for _,enemy in ipairs({{"scorpion",18},{"scorpion",37},{"psion",8}}) do
        R.AddUnit(field,enemy[1],enemy[2],"enemy").move=0
    end
    return field
end
local function prepare(field)
    R.BeginTurn(field)
    return true
end
local function sameState(a,b)
    if type(a)~="table" then return a==b end
    if type(b)~="table" then return false end
    for k,v in pairs(a) do if not sameState(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
s=formation()
frames=collect(s,prepare)
local kinds={}
for _,f in ipairs(frames) do
    local e=f.event
    kinds[#kinds+1]=e.kind
    if e.kind=="intent" then
        assert(f.before.units[e.id].pos==e.from and f.after.units[e.id].pos==e.from)
        if e.ordinal then assert(f.after.units[e.id].intent and not f.before.units[e.id].intent)
        else assert(e.role=="aura" and not e.to) end
    elseif e.kind=="web" then
        assert(not f.before.units[e.id].webId and f.after.units[e.id].webId==e.victim)
    elseif e.kind=="fissure" then
        assert(not f.before.queued[e.pos] and f.after.queued[e.pos])
        assert(#f.after.spawns==#f.before.spawns+1)
    end
end
assert(table.concat(kinds,",")=="intent,web,intent,web,intent,fissure,fissure")
assert(frames[1].event.ordinal==1 and frames[3].event.ordinal==2)
assert(frames[2].event.victim==1 and frames[4].event.victim==2)

-- Buildings, as well as machines, keep their silk after the cast animation.
local houseField=formation()
houseField.units[1].pos=59
houseField.terrain[19],houseField.buildings[19]="building",1
local houseFrames=collect(houseField,prepare)
assert(R.WebAt(houseField,19))
assert(R.WebAt(houseField,38,houseField.units[2]))
SlashCmdList.RIFTWATCH("")
R.Iso.Draw(houseField,19,nil)
assert(R.Iso.cells[19].web:IsShown())
R.BreakWeb(houseField,houseField.units[4])
R.Iso.Draw(houseField,19,nil)
assert(not R.Iso.cells[19].web:IsShown())
assert(not R.WebAt(houseFrames[1].before,19))

-- Render each effect through the actual UI and finish while it is active.
for _,f in ipairs(frames) do
    for _,fraction in ipairs({0,0.4,0.8,1}) do R.Iso.Animate(f,fraction) end
    if f.event.kind=="web" then
        -- The short-lived coils hand off to the permanent web on the target.
        R.Iso.Animate(f,0.8)
        local threads=0
        for _,region in ipairs(Frames) do
            if region.kind=="Texture" and region:IsShown() and region.rgba and region.rgba[1]==0.93
                and region.rgba[2]==0.89 and region.rgba[3]==0.79 then threads=threads+1 end
        end
        assert(threads>=48,"the strand and individual coils must reach the target")
    end
    R.Iso.ClearAnimation()
end
local drawn,finished=0,0
replay.Play(parent,frames,function() drawn=drawn+1 end,function() finished=finished+1 end)
replay.SetFast(true)
assert(replay.Fast() and RiftWatchFastForward and finished==1 and drawn==1)
replay.Play(parent,frames,function() drawn=drawn+1 end,function() finished=finished+1 end)
assert(finished==2 and drawn==1)
local fast=formation()
local ok,_,instantFrames=replay.Collect(fast,prepare)
assert(ok and not instantFrames and sameState(s,fast),"fast mode altered combat, planning or RNG")
replay.SetFast(false)
assert(not replay.Fast() and not RiftWatchFastForward)

for _,seed in ipairs({1,2}) do
    local field=R.New(seed,"convoy")
    field.phase,field.turn="player",field.turns
    for _,enemy in ipairs(field.units) do if enemy.team=="enemy" then enemy.hp=0 end end
    local bug=R.AddUnit(field,"hornet",1,"enemy")
    bug.intent={dir=2,range=1}
    field.terrain[2],field.terrain[60]="ground","ground"
    field.spawns,field.queued={60},{[60]="scorpion"}
    local events=collect(field,R.EndTurn)
    local order={}
    for _,f in ipairs(events) do
        local e=f.event
        if e.kind~="impact" then order[#order+1]=e.kind end
        if e.kind=="train" then
            assert(f.before.scenario.cart==e.from and f.after.scenario.cart==e.to)
            assert(f.before.scenario.wagon==e.trailerFrom and f.after.scenario.wagon==e.trailerTo)
            local src=R.Iso.cells[e.from]
            local tail=R.Iso.cells[e.trailerFrom]
            for _,p in ipairs({e.from,e.trailerFrom}) do R.Iso.Draw(f.before,p,nil) end
            assert(src.objective:IsShown() and tail.objective:IsShown())
            R.Iso.Animate(f,.5)
            assert(not src.objective:IsShown() and not tail.objective:IsShown())
            assert(src.track:IsShown() and tail.track:IsShown(),"rails vanished under the moving train")
            local engineSlot=e.direction==2 and 54 or 55
            local engine,wagon
            for _,r in ipairs(Frames) do
                if r:IsShown() and r.riftSlot==engineSlot then engine=r end
                if r:IsShown() and r.riftSlot==engineSlot+2 then wagon=r end
            end
            assert(engine and wagon and engine~=wagon,"two independent moving train sprites are required")
            R.Iso.ClearAnimation()
            assert(src.objective:IsShown() and tail.objective:IsShown() and not engine:IsShown() and not wagon:IsShown())
        end
    end
    assert(table.concat(order,",")=="strike,train,train,emerge,retreat","train must roll between strikes and reinforcements")
end
for _,id in ipairs({"beacons","battery"}) do
    local field=R.New(2,id)
    local pos=next(field.scenario.props)
    local events=collect(field,function(s) R.Hit(s,pos,1); return true end)
    local f=events[#events]
    local c=R.Iso.cells[pos]
    R.Iso.Draw(f.after,pos,nil)
    local expected=c.objective.riftSlot
    assert(expected and c.objective:IsShown())
    R.Iso.Animate(f,.5)
    assert(not c.objective:IsShown(),"impact must replace the stationary prop")
    local moving
    for _,r in ipairs(Frames) do
        if r:IsShown() and r.riftSlot==expected and r.parent~=c.objective.parent then moving=r end
    end
    assert(moving,"the hit must display the matching objective sprite")
    R.Iso.ClearAnimation()
    assert(c.objective:IsShown() and not moving:IsShown())
end
do
    local field=R.New(1,"beacons")
    field.phase,field.turn="player",2
    local pad=field.scenario.groups[1][1]
    local events=collect(field,function(state)
        R.ScenarioBeforeStrikes(state)
        assert(state.scenario.props[pad] and state.scenario.progress==0)
        R.ScenarioAfterStrikes(state)
        return true
    end)
    assert(events[1].event.kind=="ignition" and replay.Duration(events[1])==0.75)
    assert(events[2].event.kind=="exhaust" and #events[2].event.targets==4)
    assert(events[3].event.kind=="liftoff" and #events==3)
    assert(field.scenario.sites[pad]=="silo" and not field.scenario.props[pad])
    for _,f in ipairs(events) do
        R.Iso.Draw(f.after,pad)
        for _,t in ipairs({0,.4,.8,1}) do R.Iso.Animate(f,t) end
        R.Iso.ClearAnimation()
    end
    assert(R.Iso.cells[pad].objective.riftSlot==99)
end
local function crewField(kind,p)
    local field=world()
    local hp=kind=="guard" and 1 or 2
    field.scenarioId=kind=="guard" and "reservists" or "battery"
    field.scenario={props={[p]={kind=kind,hp=hp,maxHp=hp}},lastSupport={},shots=0,groups={{p}},sites={}}
    field.fire,field.smoke={},{}
    return field
end

do
    local field=R.New(6,"sluice","normal")
    local fastField=R.New(6,"sluice","normal")
    local z=field.scenario
    local left,right=z.damLeft,z.damRight
    local function hitDam(state,pos)
        R.Hit(state,pos,1)
        return true
    end
    local cracked=collect(field,hitDam,left)
    assert(#cracked==1 and cracked[1].event.kind=="damCrack")
    local crack=cracked[1]
    assert(crack.before.scenario.damHP==2 and crack.after.scenario.damHP==1)
    for _,p in ipairs({left,right}) do R.Iso.Draw(crack.after,p,nil) end
    R.Iso.Animate(crack,.3)
    assert(R.Iso.cells[left].objective.riftSlot==82 and R.Iso.cells[right].objective.riftSlot==83)
    R.Iso.ClearAnimation()

    local events=collect(field,hitDam,right)
    local collapse=events[1]
    assert(collapse.event.kind=="damCollapse" and collapse.event.left==left and collapse.event.right==right)
    assert(collapse.before.scenario.damHP==1 and collapse.after.scenario.damHP==0)
    assert(not collapse.after.scenario.props[left] and not collapse.after.scenario.props[right])
    for _,p in ipairs({left,right}) do R.Iso.Draw(collapse.after,p,nil) end
    R.Iso.Animate(collapse,.4)
    for _,p in ipairs({left,right}) do assert(not R.Iso.cells[p].objective:IsShown()) end
    local replicas={}
    for _,region in ipairs(Frames) do
        if region:IsShown() and (region.riftSlot==82 or region.riftSlot==83) then replicas[region.riftSlot]=region end
    end
    assert(replicas[82] and replicas[83], "both damaged halves must collapse together")
    R.Iso.ClearAnimation()
    assert(not replicas[82]:IsShown() and not replicas[83]:IsShown())

    local nextBeat=2
    for i=1,#z.groups[3],2 do
        local expected={}
        for j=i,math.min(i+1,#z.groups[3]) do
            local p=z.groups[3][j]
            local original=collapse.after.terrain[p]
            if original~="water" and original~="building" then expected[#expected+1]=p end
            assert(collapse.before.terrain[p]==original,"the dam must fall before water enters the channel")
        end
        if #expected>0 then
            local flood=events[nextBeat]
            assert(flood and flood.event.kind=="damFlood")
            assert(table.concat(flood.event.targets,",")==table.concat(expected,","))
            for _,p in ipairs(expected) do
                assert(flood.before.terrain[p]~="water" and flood.after.terrain[p]=="water")
            end
            R.Iso.Animate(flood,0.5)
            R.Iso.ClearAnimation()
            nextBeat=nextBeat+1
        end
    end
    assert(nextBeat==#events+1,"no generic hit should replay after the last wave")
    replay.SetFast(true)
    local ok,_,instant=replay.Collect(fastField,hitDam,left)
    assert(ok and not instant)
    ok,_,instant=replay.Collect(fastField,hitDam,right)
    assert(ok and not instant and sameState(field,fastField))
    replay.SetFast(false)
end

do
    local field=crewField("guard",18)
    field.turn=2
    assert(not R.ScenarioSupportReady(field,18))
    field.turn=3
    field.units[1].pos=19
    field.terrain[10],field.terrain[17]="water","chasm"
    local moves=R.ScenarioSupportMoves(field,18)
    assert(moves[22] and not moves[23] and not moves[19] and not moves[10] and not moves[17])
    field.fire[22]=true
    local beat=collect(field,R.ScenarioMoveSupport,18,22)[1]
    assert(beat.event.kind=="supportMove" and beat.event.crew=="guard")
    assert(table.concat(beat.event.path,",")=="18,19,20,21,22")
    assert(beat.before.scenario.props[18] and beat.after.scenario.props[22])
    R.Iso.Draw(beat.before,18,nil)
    assert(R.Iso.cells[18].objective:IsShown())
    R.Iso.Animate(beat,.5)
    assert(not R.Iso.cells[18].objective:IsShown())
    R.Iso.ClearAnimation()
    assert(R.Iso.cells[18].objective:IsShown())
    assert(field.scenario.props[22].burning and not R.ScenarioMoveSupport(field,22,23))
    assert(R.ScenarioUndoSupport(field) and not field.scenario.props[18].burning)
    local foe=R.AddUnit(field,"scorpion",21,"enemy")
    local hp=foe.hp
    field.units[1].pos=42
    assert(R.ScenarioMoveSupport(field,18,19))
    local shots=collect(field,R.ScenarioSupport,21,19)
    assert(shots[1].event.style=="cannon" and shots[2].event.kind=="push")
    assert(foe.hp==hp and foe.pos==22 and not R.ScenarioUndoSupport(field))
    assert(not R.ScenarioSupportReady(field,19))
    R.Hit(field,19,1)
    assert(not R.ScenarioSupportProp(field,19))
end
do
    local field=crewField("gun",19)
    assert(R.ScenarioSupportMoves(field,19)[20] and not R.ScenarioSupportMoves(field,19)[21])
    field.smoke[19]=true
    assert(not next(R.ScenarioSupportTargets(field,19)))
    assert(R.ScenarioMoveSupport(field,19,20))
    field.terrain[21],field.mountains[21]="mountain",2
    local first=R.AddUnit(field,"scorpion",22,"enemy")
    local second=R.AddUnit(field,"scorpion",23,"enemy")
    local targets=R.ScenarioSupportTargets(field,20)
    assert(targets[22] and not targets[21] and not targets[29] and R.ScenarioSupportTargets(field)[22])
    assert(table.concat(R.ScenarioSupportFootprint(field,22,20),",")=="22,23")
    local shots=collect(field,R.ScenarioSupport,22)
    assert(shots[1].event.style=="artillery" and shots[3].event.to==23)
    assert(first.hp==first.maxHp-2 and second.hp==second.maxHp-2 and field.mountains[21]==2)
    R.Hit(field,20,1)
    assert(field.scenario.props[20].hp==1)
    field.terrain[12]="water"
    R.Push(field,20,1)
    assert(not field.scenario.props[12] and not field.scenario.props[20])
end
print("Replay passed: actions, actors, webs, fissures, trains, floods, mobile support, clock order and instant mode.")
