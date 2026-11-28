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
assert(R.ScoreRecordValid(1360,"SSS","heroic") and R.ScoreRecordValid(1230,"SS","heroic",1))
assert(not R.ScoreRecordValid(1359,"SSS","heroic") and not R.ScoreRecordValid(1360,"SSS","normal"))
assert(not R.ScoreRecordValid(1230,"S","heroic",1) and not R.ScoreRecordValid(1001,"A","normal"))
assert(R.ScoreRecordValid(1230,"S","heroic") and not R.ScoreRecordValid(1230,"SS","heroic"))
assert(R.ScoreRecordValid(1306,"S","heroic") and R.ScoreRecordValid(1306,"SS","heroic"))
assert(R.ScoreRecordValid(540,"B","heroic") and R.ScoreRecordValid(540,"C","heroic"))
assert(not R.ScoreRecordValid(539,"B","heroic") and not R.ScoreRecordValid(540,"B","normal"))
assert(not R.ScoreRecordValid(1360,"A","heroic"))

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

s.ratingVersion,s.phase,s.difficulty=R.RatingVersion,"won","normal"
s.losses,s.scoreStats.mechDamage=0,0
s.main,s.mainTotal,s.extras,s.extrasTotal=0,0,1,1
local bonusOnly=R.Score(s)
assert(bonusOnly.ratingVersion==R.RatingVersion and bonusOnly.total==1000 and bonusOnly.grade=="S")
assert(bonusOnly.rows[3].max==0 and bonusOnly.rows[4].max==250 and bonusOnly.rows[4].points==250)
s.extras=0
assert(R.Score(s).grade~="S" and R.Score(s).rows[4].points==0)
s.difficulty="heroic"
s.main,s.mainTotal,s.extrasTotal=2,2,0
local missionOnly=R.Score(s)
assert(missionOnly.total==1360 and missionOnly.grade=="SSS" and missionOnly.rows[3].points==365)
s.main=1
assert(R.Score(s).rows[3].points==182 and R.Score(s).grade=="A")
s.main,s.mainTotal=0,0
assert(R.Score(s).rows[3].points==365 and R.Score(s).grade=="SSS")
s.phase="lost"
assert(R.Score(s).rows[3].points==0)
assert(R.ScoreGuide():find("пропорционально",1,true) and R.ScoreGuide(R.LegacyRatingVersion):find("1360",1,true))

local victories=0
R.Leaders={RecordVictory=function(map) assert(map=="defense"); victories=victories+1 end}
R.RecordFinishedBattle({phase="won",leaderRecorded=true})
R.RecordFinishedBattle({phase="lost"})
assert(victories==0,"a previously recorded account-wide snapshot cannot grant a character a win")
local oldBattle={phase="won",scoreStats={approximate=true}}
R.RecordFinishedBattle(oldBattle)
R.RecordFinishedBattle(oldBattle)
assert(victories==1 and oldBattle.victoryRecorded,"the local mission unlocks even when its score is approximate")
print("Score passed: current and legacy ranks, Heroic defense bonus, protected specimen, partial goals and victory recording.")
