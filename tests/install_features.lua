-- Run from the project root with Lua 5.1.
dofile("tests/frame_mock.lua")

local function loadAddon()
    for line in io.lines("RiftWatch/RiftWatch.toc") do
        local file = line:match("^([%w_]+%.lua)")
        if file then dofile("RiftWatch/"..file) end
    end
    AddonLoaded()
end

loadAddon()
local R=RiftWatch
local old=R.New(30)
old.phase,old.grid,old.losses,old.maxLosses="player",3,nil,nil
R.Checkpoint(old)
RiftWatchDB={version=1,mission=old}
loadAddon()
R=RiftWatch
assert(RiftWatchDB.version==7 and R.state==old)
assert(old.phase=="player" and old.losses==2 and old.maxLosses==3 and old.gridDefense==20)
assert(old.grid==nil and old.checkpoint.losses==2)
assert(R.ResetTurn(old) and old.losses==2)

local v2=R.New(62,"battery")
R.AddUnit(v2,"scorpion",24,"enemy").kind="leaper"
local enemy=v2.units[#v2.units]
enemy.hp,enemy.maxHp,enemy.intent,enemy.webId=1,1,{dir=1},3
v2.spawns,v2.queued={22},{[22]="lobber"}
v2.enemyKinds={"leaper","psion"}
v2.terrain[20],v2.buildings[20],v2.ruins="ground",nil,nil
R.Log(v2,"D3 — квартал потерял 1 прочн. Потери: 1/3.")
R.Checkpoint(v2)
RiftWatchDB={version=2,mission=v2}
loadAddon()
R=RiftWatch
assert(RiftWatchDB.version==7 and R.state==v2 and v2.scenarioId=="battery")
assert(v2.queued[22]=="firefly" and v2.checkpoint.queued[22]=="firefly" and not v2.enemyKinds)
assert(enemy.kind=="scorpion" and enemy.hp==3 and not enemy.intent and not enemy.webId)
assert(v2.checkpoint.units[enemy.id].kind=="scorpion")
assert(v2.ruins[20] and v2.checkpoint.ruins[20])

local v3=R.New(62,"reservists")
v3.winter=nil
local depot=v3.scenario.groups[1][1]
v3.scenario.props[depot].hp,v3.scenario.props[depot].maxHp=1,2
R.Checkpoint(v3)
RiftWatchDB={version=3,mission=v3}
loadAddon()
R=RiftWatch
assert(RiftWatchDB.version==7 and v3.winter and v3.checkpoint.winter)
assert(v3.scenario.props[depot].hp==1 and v3.checkpoint.scenario.props[depot].maxHp==1)

local v4=R.New(79)
v4.phase,v4.pod="player",{status="field",pos=20,reward="weapon"}
R.Checkpoint(v4)
v4.pod.status,v4.undoMoves,v4.maxLosses="collected",{{podStatus="field",maxLosses=3}},4
RiftWatchDB={version=4,mission=v4}
loadAddon()
R=RiftWatch
assert(RiftWatchDB.version==7 and v4.maxLosses==3 and v4.gridDefense==35 and v4.undoMoves[1].gridDefense==20)
assert(v4.checkpoint.maxLosses==3 and v4.checkpoint.gridDefense==20 and v4.scoreStats.approximate)

RiftWatchLeaderDB=nil
local finished=R.New(51,"defense")
finished.phase,finished.losses,finished.reputation="won",0,1
local finishedScore=R.Score(finished)
loadAddon()
R=RiftWatch
local localRecord=assert(R.Leaders.Rows("defense")[1])
assert(localRecord.mine and localRecord.score==finishedScore.total and localRecord.grade==finishedScore.grade)
assert(not R.RecordFinishedBattle(R.state),"Reload must not record the same result twice")
assert(R.state.leaderRecorded)
local firstCharacterLadder=RiftWatchLeaderDB
RiftWatchLeaderDB=nil
loadAddon()
R=RiftWatch
assert(#R.Leaders.Rows()==0,"The second character must not import the same finished battle")
RiftWatchLeaderDB=firstCharacterLadder
local incomplete=R.New(52,"tide")
incomplete.phase,incomplete.scoreStats.approximate="lost",true
assert(not R.RecordFinishedBattle(incomplete) and #R.Leaders.Rows("tide")==0)

assert(R.DisplayText("2 · русло №1 «цель» 2–7 — 4")=='2 / русло #1 "цель" 2-7 - 4')
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local name=line:match("^([%w_]+%.lua)")
    if name then
        local file=assert(io.open("RiftWatch/"..name,"rb"))
        local displayed=R.DisplayText(file:read("*a"))
        file:close()
        local rest=displayed:gsub("[\208\209][\128-\191]","")
        assert(not rest:find("[\128-\255]"),"Unverified font character in "..name)
    end
end

for _,id in ipairs({"ironconvoy","wildfire","workshop","citadel"}) do
    local retired=R.New(62)
    retired.scenarioId=id
    RiftWatchDB={version=2,mission=retired}
    loadAddon()
    R=RiftWatch
    assert(not R.state and not RiftWatchDB)
    assert(not R.New(62,id))
end

local seen={}
for seed=1,256 do
    local pick=R.New(seed,"random")
    seen[pick.scenarioId]=true
    local repeatPick=R.New(seed,"random")
    assert(repeatPick.scenarioId==pick.scenarioId and repeatPick.layout==pick.layout)
end
for _,spec in ipairs(R.Scenarios) do
    if spec.requiresVictories then
        assert(not seen[spec.id] and not R.New(1,spec.id), "Locked scenario in random: "..spec.id)
    else
        assert(seen[spec.id], "Random omitted "..spec.id)
    end
end

Minimap=CreateFrame("Frame","Minimap",UIParent)
Minimap:SetSize(140,140)
for _,frame in ipairs(Frames) do
    if frame.event=="PLAYER_LOGIN" then frame.scripts.OnEvent(frame,"PLAYER_LOGIN") end
end
assert(RiftWatchMinimapButton and RiftWatchMinimapButton.parent==Minimap)
local icon=RiftWatchMinimapButton
Minimap:SetScale(.72)
for _,side in ipairs({"LEFT","RIGHT"}) do
    Minimap:SetPoint(side,UIParent,side,0,0)
    for i=1,2 do icon.scripts.OnEnter(icon) end
    assert(GameTooltip:IsShown() and GameTooltip:IsOwned(icon) and #GameTooltip.lines==3)
    assert(GameTooltip.ownerAnchor==(side=="LEFT" and "ANCHOR_RIGHT" or "ANCHOR_LEFT"))
    for _,region in ipairs(Frames) do
        if region.parent==icon and region.kind=="Texture" then
            assert(region:IsShown() and region.layer~="HIGHLIGHT")
        end
    end
    icon.scripts.OnLeave(icon)
    assert(not GameTooltip:IsShown())
end
RiftWatchMinimapButton:Click()
assert(RiftWatchWindow and RiftWatchWindow:IsShown())
RiftWatchMinimapButton:Click()
assert(not RiftWatchWindow:IsShown())
print("Migration and minimap passed: preserved loss counter and opened/closed the real addon window.")
