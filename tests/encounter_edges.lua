-- A closing fissure must not skip the next reinforcement. Surviving enemies
-- on the final turn should retreat visibly, without being counted as kills.
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local name=line:match("^([%w_]+%.lua)")
    if name then dofile("RiftWatch/"..name) end
end
AddonLoaded()
local R,I=RiftWatch,RiftWatch.Iso

local function fixture(map)
    local s=R.New(175,map,"normal")
    s.phase,s.pod,s.units="player",nil,{}
    s.scenario.props,s.scenario.sites,s.scenario.hazards={},{},{}
    s.buildings,s.mountains,s.spawns,s.queued,s.queuedElites,s.spawnPool={},{},{},{},{},{}
    for p=1,64 do s.terrain[p]="ground" end
    for i,kind in ipairs({"combat","cannon","artillery"}) do R.AddUnit(s,kind,55+i,"mech") end
    return s
end

local s=fixture("specimen")
local specimen=R.AddUnit(s,"firefly",28,"enemy")
specimen.hp,s.scenario.specimenId=1,specimen.id
s.terrain[29],s.ice[29]="ice",1
local rival=R.AddUnit(s,"hornet",30,"enemy")
s.spawns={29,28,47,46}
s.queued={[28]="scorpion",[29]="firefly",[47]="hornet",[46]="firefly"}
-- Fissure 29 was processed first and remains pending, then the dying specimen
-- closes it from 28. The pending fissure at 28 and both later ones must survive.
s.units[1].pos=29
local ok,_,frames=R.Replay.Collect(s,R.EndTurn)
assert(ok and specimen.hp==0 and rival.hp>0)
assert(s.terrain[29]=="water" and not s.queued[29] and s.queued[28]=="scorpion")
assert(#s.spawns==1 and s.spawns[1]==28 and s.turn==2)
local emerged={}
for _,frame in ipairs(frames) do
    if frame.event.kind=="emerge" then
        local p=frame.event.pos
        assert(not frame.after.queued[p])
        for _,position in ipairs(frame.after.spawns) do
            assert(position~=p,"consumed fissure visible in its emergence frame")
        end
        emerged[#emerged+1]=p
    end
end
assert(table.concat(emerged,",")=="47,46","closing a fissure skipped a different reinforcement")

s=fixture("specimen")
s.turn=s.turns
specimen=R.AddUnit(s,"scorpion",28,"enemy")
s.scenario.specimenId=specimen.id
assert(R.EndTurn(s) and s.phase=="won" and specimen.hp>0 and specimen.removed)
assert(R.ScenarioLabel(s)=="Носитель жив")
assert(s.reputation==1 and R.ScenarioObjectiveValue(s)==1,"retreat erased the reward for a living specimen")

local function button(title)
    for _,f in ipairs(Frames) do
        if f.caption and f.caption.text==title and f.enabled and f.scripts.OnClick then return f end
    end
    error("Missing control "..title)
end

local function checkRetreat(top,fast)
    if RiftWatchWindow then RiftWatchWindow:Hide() end
    local field=fixture("defense")
    field.turn=field.turns
    for _,u in ipairs(field.units) do u.acted=true end
    local at=22
    local insect=R.AddUnit(field,"scorpion",at,"enemy")
    insect.hp=1
    SlashCmdList.RIFTWATCH("")
    if top~=I.TopView() then button(top and "Вид сверху" or "Изометрия"):Click() end
    local texture=top and R.BoardView.cells[at].art or I.cells[at].unit
    R.Replay.SetFast(fast)
    button("Завершить ход"):Click()
    assert(field.phase=="won" and insect.removed and insect.hp==1 and not R.UnitAt(field,at))
    assert(R.Score(field).rows[7].points==60 and R.Score(field).rows[7].detail:find("здоровье: 1",1,true))
    if not fast then
        assert(I.ordersLocked and texture:IsShown())
        for _=1,5 do MockTick(.065) end
        assert(texture:IsShown() and texture.alpha>0 and texture.alpha<1,"retreat should fade the living insect")
        local message=false
        for _,region in ipairs(Frames) do
            if region.text=="Рой отступает" then message=true; break end
        end
        assert(message)
        for _=1,25 do MockTick(.065) end
    end
    assert(not I.ordersLocked and not texture:IsShown() and RiftWatchVictoryBanner:IsShown())
    R.Replay.SetFast(false)
end
for _,top in ipairs({false,true}) do
    checkRetreat(top,false)
    checkRetreat(top,true)
end
print("Reinforcement order and visible retreat in both views passed.")
