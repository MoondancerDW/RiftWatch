-- From the project root: lua5.1 tests/score.lua
RiftWatch = {
    ScenarioObjectiveValue=function(s) return s.main,s.mainTotal or 2 end,
    ObjectiveTally=function(s) return s.extras,s.extrasTotal or 2 end,
}
dofile("RiftWatch/Score.lua")
local R=RiftWatch
local function intactMech() return {team="mech",hp=3,maxHp=3} end
local s={phase="won", main=2, extras=2, losses=0, scoreStats={mechDamage=0}, scenario={specimenId=6},
    units={intactMech(),intactMech(),intactMech(),{team="enemy",id=4,hp=0},
        {team="enemy",id=5,hp=0},{team="enemy",id=6,hp=4,removed=true}}}
local normal=R.Score(s)
assert(normal.total==1000 and normal.maxTotal==1000 and normal.grade=="S" and normal.difficulty=="normal")
s.difficulty="heroic"
local pristine=R.Score(s)
assert(pristine.total==1360 and pristine.maxTotal==1360 and pristine.grade=="SSS" and pristine.difficulty=="heroic")
assert(pristine.rows[1].points==380 and pristine.rows[2].points==240)
assert(pristine.rows[3].points==195 and pristine.rows[4].points==170 and pristine.rows[7].points==165)
s.scoreStats.mechDamage=1
local repaired=R.Score(s)
assert(repaired.total==1342 and repaired.grade=="SS","repairs must not erase the damage log")
s.scoreStats.mechDamage=0
s.units[5].hp,s.units[5].removed=1,true
local living=R.Score(s)
assert(living.total==1240 and living.grade=="SS" and living.rows[7].points==45,
    "living retreating enemies must not count as kills")
s.units[5].hp=0
s.losses=1
local civilians=R.Score(s)
assert(civilians.total==1245 and civilians.grade=="A" and civilians.rows[2].points==125)
s.losses,s.main,s.extras=0,1,1
local partial=R.Score(s)
assert(partial.rows[3].points==97 and partial.rows[4].points==85)
s.phase="lost"
local loss=R.Score(s)
assert(loss.rows[1].points==0 and loss.rows[7].points==90 and loss.grade~="SSS")
assert(R.ScoreRecordValid(1230,"SS","heroic",1) and not R.ScoreRecordValid(1230,"S","heroic",1))
for _,version in ipairs({2,3}) do
    assert(R.ScoreRecordValid(1360,"SSS","heroic",version))
    assert(not R.ScoreRecordValid(1359,"SSS","heroic",version) and not R.ScoreRecordValid(1360,"SSS","normal",version))
    assert(not R.ScoreRecordValid(1001,"A","normal",version) and not R.ScoreRecordValid(1360,"A","heroic",version))
    assert(R.ScoreRecordValid(1230,"S","heroic",version) and not R.ScoreRecordValid(1230,"SS","heroic",version))
    assert(R.ScoreRecordValid(1306,"S","heroic",version) and R.ScoreRecordValid(1306,"SS","heroic",version))
end
assert(R.ScoreRecordValid(540,"B","heroic",4) and R.ScoreRecordValid(540,"C","heroic",4))
assert(not R.ScoreRecordValid(539,"B","heroic",4) and not R.ScoreRecordValid(540,"B","normal",4))
assert(R.ScoreRecordValid(980,"S","normal",4) and not R.ScoreRecordValid(979,"S","normal",4))
assert(R.ScoreRecordValid(1020,"S","normal",4) and not R.ScoreRecordValid(1021,"S","normal",4))
assert(R.ScoreRecordValid(1100,"S","heroic",4) and not R.ScoreRecordValid(1099,"S","heroic",4))
assert(R.ScoreRecordValid(1220,"SS","heroic",4) and not R.ScoreRecordValid(1219,"SS","heroic",4))
assert(R.ScoreRecordValid(1320,"SSS","heroic",4) and not R.ScoreRecordValid(1319,"SSS","heroic",4))
assert(not R.ScoreRecordValid(1320,"SS","heroic",4) and not R.ScoreRecordValid(1321,"SSS","heroic",4))
assert(not R.ScoreRecordValid(1360,"SSS","heroic",4) and not R.ScoreRecordValid(1320,"SSS","normal",4))

s.balanceVersion,s.difficulty,s.phase,s.main,s.extras=2,"normal","won",2,2
s.scoreStats.mechDamage=2
local normalS=R.Score(s)
assert(normalS.total==964 and normalS.grade=="S")
s.scoreStats.mechDamage=3
assert(R.Score(s).grade=="A")
assert(not R.ScoreRecordValid(959,"S","normal") and R.ScoreRecordValid(959,"S","normal",1))

s.difficulty="heroic"
local nearMiss=R.Score(s)
assert(nearMiss.total==1306 and nearMiss.grade=="S")
s.scoreStats.mechDamage=2
assert(R.Score(s).grade=="SS")
s.scoreStats.mechDamage=0
assert(R.Score(s).grade=="SSS")
s.losses,s.extras=1,1
assert(R.Score(s).grade=="S")

s.phase,s.losses,s.extras,s.main,s.turns="lost",3,1,1,4
s.objectives={}
local passive=R.Score(s)
assert(passive.total==482 and passive.grade=="C" and passive.rows[1].points==0)
for turn,points in ipairs({0,66,133,200}) do
    s.turn,s.objectives=turn,{divert=1}
    local defended=R.Score(s)
    assert(defended.rows[1].points==points and defended.total==passive.total+points)
    assert(defended.grade==(turn==1 and "C" or "B"))
end
s.turn,s.objectives=2,{squad=1}
assert(R.Score(s).rows[1].points==0)
s.objectives.squad=2
assert(R.Score(s).rows[1].points==66)
s.turn,s.turns=3,3
assert(R.Score(s).rows[1].points==200)
s.phase="won"
assert(R.Score(s).rows[1].points==380)
s.balanceVersion,s.phase=nil,"lost"
assert(R.Score(s).rows[1].points==0,"In-progress battles keep their previous scoring")

s.ratingVersion,s.phase,s.difficulty=R.ProtectionRatingVersion,"won","normal"
s.losses,s.scoreStats.mechDamage=0,0
s.main,s.mainTotal,s.extras,s.extrasTotal=0,0,1,1
local bonusOnly=R.Score(s)
assert(bonusOnly.ratingVersion==4 and bonusOnly.total==1020 and bonusOnly.grade=="S")
assert(bonusOnly.rows[3].max==0 and bonusOnly.rows[4].max==250 and bonusOnly.rows[4].points==250)
s.extras=0
assert(R.Score(s).grade~="S" and R.Score(s).rows[4].points==0)
s.difficulty="heroic"
s.main,s.mainTotal,s.extrasTotal=2,2,0
local missionOnly=R.Score(s)
assert(missionOnly.total==1320 and missionOnly.grade=="SSS" and missionOnly.rows[3].points==365)
s.main=1
assert(R.Score(s).rows[3].points==182 and R.Score(s).grade=="A")
s.main,s.mainTotal=0,0
assert(R.Score(s).rows[3].points==365 and R.Score(s).grade=="SSS")
s.phase="lost"
assert(R.Score(s).rows[3].points==0)
local guide=R.ScoreGuide(4)
assert(guide:find("пропорционально",1,true) and guide:find("1020",1,true) and guide:find("1320",1,true))
assert(guide:find("200",1,true) and guide:find("50",1,true))
for _,version in ipairs({1,2,3}) do
    local archive=R.ScoreGuide(version)
    assert(archive:find("1000",1,true) and archive:find("1360",1,true) and archive:find("125",1,true))
end

s.phase,s.main,s.mainTotal,s.extras,s.extrasTotal="won",2,2,2,2
s.objectives={}
local cityPoints={[0]=200,[1]=50,[2]=0,[3]=0}
for _,difficulty in ipairs({"normal","heroic"}) do
    s.difficulty=difficulty
    local heroic=difficulty=="heroic"
    local cap=heroic and 1320 or 1020
    local expectedGrades=heroic and {"SSS","S","A"} or {"S","A","A"}
    for losses=0,3 do
        s.losses,s.phase=losses,losses==3 and "lost" or "won"
        local result=R.Score(s)
        assert(result.rows[2].points==cityPoints[losses] and result.rows[2].max==200)
        assert(result.maxTotal==cap and R.ScoreRecordValid(result.total,result.grade,difficulty,result.ratingVersion))
        if losses<3 then
            assert(result.total==cap-200+cityPoints[losses])
            assert(result.grade==expectedGrades[losses+1])
        else
            assert(result.rows[1].points==0,"a third loss must not award victory points")
        end
    end
end
s.phase,s.losses,s.difficulty,s.scoreStats.mechDamage="won",0,"normal",2
assert(R.Score(s).total==984 and R.Score(s).grade=="S")
s.scoreStats.mechDamage=3
assert(R.Score(s).total==966 and R.Score(s).grade=="A")
s.difficulty,s.scoreStats.mechDamage="heroic",2
assert(R.Score(s).total==1284 and R.Score(s).grade=="SS")
s.scoreStats.mechDamage=3
assert(R.Score(s).total==1266 and R.Score(s).grade=="S")
s.ratingVersion,s.scoreStats.mechDamage=3,0
assert(R.Score(s).total==1360 and R.Score(s).grade=="SSS")
s.losses=2
assert(R.Score(s).rows[2].points==70 and R.Score(s).rows[2].max==240)

-- Shared v5 thresholds, damage tolerance, and independent optional contracts.
s.ratingVersion,s.phase,s.losses=5,"won",0
s.scoreStats,s.main,s.mainTotal,s.extras,s.extrasTotal={mechDamage=0},2,2,1,1
assert(R.RatingVersion==5 and R.CompletedContract(s))
assert(R.ScoreGuide():find("1210",1,true) and R.ScoreGuide():find("780",1,true))
for _,mode in ipairs({"normal","heroic"}) do
    local hard=mode=="heroic"
    s.difficulty=mode
    local cap=hard and 1210 or 1020
    for _,situation in ipairs({
        {0,0,0}, {0,1,10}, {1,0,10}, {1,1,20}, {2,1,30}, {3,0,40}, {0,2,25},
    }) do
        s.scoreStats.mechDamage,s.units[4].hp=situation[1],situation[2]
        s.units[4].removed=true   -- the last living insect retreated during settlement
        local result=R.Score(s)
        assert(result.total==cap-situation[3] and result.maxTotal==cap)
        assert(R.ScoreRecordValid(result.total,result.grade,mode))
    end
    s.scoreStats.mechDamage,s.units[4].hp,s.units[5].hp=0,1,1
    assert(R.Score(s).total==cap-50)
    s.units[4].hp,s.units[5].hp=0,0
    s.scoreStats.mechDamage=24
    assert(R.Score(s).rows[6].points==0)
    s.scoreStats.mechDamage=0
    s.main,s.extras=0,0
    assert(R.Score(s).total==cap and not R.CompletedContract(s))
    s.main,s.extras=2,1
    for lost=0,2 do
        s.losses=lost
        local wanted=(hard and {230,70,0} or {200,50,0})[lost+1]
        assert(R.Score(s).rows[2].points==wanted)
    end
    s.losses,s.phase,s.turns,s.objectives=0,"lost",4,{divert=1}
    for turn=1,4 do
        s.turn=turn
        assert(R.Score(s).rows[1].points==math.floor((hard and 200 or 150)*(turn-1)/3))
    end
    s.objectives={}
    assert(R.Score(s).rows[1].points==0 and not R.CompletedContract(s))
    s.phase="won"
end
for _,band in ipairs({{0,"D"},{400,"C"},{650,"B"},{780,"A"},{1000,"S"},{1140,"SS"},{1200,"SSS"}}) do
    assert(R.ScoreRecordValid(band[1],band[2],"heroic"))
    assert(not R.ScoreRecordValid(band[1]-1,band[2],"heroic"))
end
assert(R.ScoreRecordValid(1200,"SSS","heroic") and not R.ScoreRecordValid(1190,"SSS","heroic"))
assert(not R.ScoreRecordValid(1200,"SS","heroic") and not R.ScoreRecordValid(1000,"A","normal"))
assert(not R.ScoreRecordValid(1211,"SSS","heroic") and not R.ScoreRecordValid(1021,"S","normal"))
s.scenarioId="finale"
s.main,s.mainTotal,s.extras,s.extrasTotal=1,2,0,0
assert(not R.CompletedContract(s))
s.main=2
assert(R.CompletedContract(s))
s.main,s.mainTotal=0,0
assert(not R.CompletedContract(s))
s.extras,s.extrasTotal=1,1
assert(R.CompletedContract(s))
s.leaderRecorded=true
local grantCalls=0
R.Leaders={}
R.Collection={GrantBattle=function(state) assert(state==s);grantCalls=grantCalls+1 end}
R.RecordFinishedBattle(s)
assert(grantCalls==1,"a completed contract must retry pending settlement even after the score was recorded")
s.ratingVersion=4
R.RecordFinishedBattle(s)
assert(grantCalls==1,"archived battles cannot grant pulls")
R.Collection=nil

local victories=0
R.Leaders={RecordVictory=function(map) assert(map=="defense"); victories=victories+1 end}
R.RecordFinishedBattle({phase="won",leaderRecorded=true})
R.RecordFinishedBattle({phase="lost"})
assert(victories==0,"a previously recorded account-wide snapshot cannot grant a character a win")
local oldBattle={phase="won",scoreStats={approximate=true}}
R.RecordFinishedBattle(oldBattle)
R.RecordFinishedBattle(oldBattle)
assert(victories==1 and oldBattle.victoryRecorded,"the local mission unlocks even when its score is approximate")

-- Exercise the real loss handler rather than only assigning the phase above.
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file=line:match("^([%w_]+%.lua)")
    if file and file~="UI.lua" then dofile("RiftWatch/"..file) end
end
AddonLoaded()
local game=RiftWatch
local function battleAfterLosses(n,difficulty)
    local field=assert(game.New(175,"defense",difficulty))
    field.phase,field.turn,field.gridDefense="player",field.turns,0
    field.spawns,field.queued,field.queuedElites={},{},{}
    for i=#field.units,4,-1 do field.units[i]=nil end
    for i=1,3 do
        field.units[i].pos=56+i
        field.terrain[56+i]="ground"
        field.buildings[56+i]=nil
    end
    for p=1,n do
        field.terrain[p],field.buildings[p]="building",1
        game.Hit(field,p,1)
        assert(field.losses==p)
        assert(field.phase==(p<3 and "player" or "lost"))
        assert(game.Score(field).rows[2].points==(difficulty=="heroic" and p==1 and 70 or cityPoints[p]))
    end
    return field
end
for _,difficulty in ipairs({"normal","heroic"}) do
    local afterTwo=battleAfterLosses(2,difficulty)
    assert(game.EndTurn(afterTwo) and afterTwo.phase=="won" and game.Score(afterTwo).rows[2].points==0)
    local afterThree=battleAfterLosses(3,difficulty)
    assert(not game.EndTurn(afterThree) and afterThree.phase=="lost" and game.Score(afterThree).rows[2].points==0)
end
print("Score passed: current and legacy ranks, Heroic defense bonus, protected specimen, partial goals and victory recording.")
