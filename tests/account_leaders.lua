-- Two local character files open the same account scoreboard on different logins.
dofile("tests/frame_mock.lua")
local char,realm,class="Runa","Realm One","WARRIOR"
function UnitFullName(unit) if unit=="player" then return char,realm end end
function UnitClass(unit) if unit=="player" then return class,class end end
function GetRealmName() return realm end
for _,f in ipairs({"Core","Scenarios","Score","Leaders"}) do dofile("RiftWatch/"..f..".lua") end
local R,L=RiftWatch,RiftWatch.Leaders
local v=R.RatingVersion
local function rec(score,grade)
    return {score=score,grade=grade,difficulty="normal"}
end
local function legacy(wins,scores)
    return {version=3,wins=wins,best={},peers={},ratingTables={[v]={best=scores,peers={}}}}
end
local A=legacy({convoy=true},{convoy=rec(1010,"S"),sluice=rec(810,"A")})
A.archive={best={defense=rec(900,"A")},peers={}}
local stranger={name="Guest",realm="Outside",class="MAGE",seen=50,best={tide=rec(815,"A")}}
A.ratingTables[v].peers.guest=stranger
RiftWatchLeaderDB=A
MockDispatchEvent("PLAYER_LOGIN")
assert(L.HasVictory("convoy") and L.HasArchive())
assert(L.Rows("defense",1)[1].name=="Runa" and L.Rows("tide")[1].name=="Guest")
assert(L.Rows()[1].total==1820 and L.Rows()[1].name=="Runa")
L.UnlockFinale()
-- A previously cached score for B must disappear from peers after B logs in.
local cached={name="Grom",realm="RealmTwo",class="MAGE",seen=55,best={tide=rec(840,"A")}}
A.ratingTables[v].peers.grom=cached
dofile("RiftWatch/Leaders.lua");L=R.Leaders
assert(#L.Rows()==3)
local B=legacy({sluice=true},{convoy=rec(980,"A"),tide=rec(840,"A")})
char,realm,class="Grom","Realm Two","MAGE"
RiftWatchLeaderDB=B
MockDispatchEvent("PLAYER_LOGIN")
assert(L.HasVictory("convoy") and L.HasVictory("sluice") and R.CanStartScenario("finale"))
assert(L.VictoryCount()==2 and #L.Rows()==2 and L.HasArchive())
local all=L.Rows()[1]
assert(all.mine and all.name=="Runa" and all.realm=="RealmOne" and all.class=="WARRIOR" and all.total==2660)
local mine=L.Rows("tide")[1]
assert(mine.mine and mine.name=="Grom" and mine.class=="MAGE" and mine.total==all.total)
assert(L.Record("convoy",1010,"S","normal"))
assert(L.Rows("convoy")[1].name=="Runa","Equal winning record keeps its first author")
assert(L.Record("convoy",1020,"S","normal"))
assert(L.Rows("convoy")[1].name=="Grom" and L.Rows()[1].total==2670)
local saved=RiftWatchAccountLeaderDB
char,realm,class="Runa","Realm One","WARRIOR"
RiftWatchLeaderDB=A
dofile("RiftWatch/Leaders.lua"); L=R.Leaders
MockDispatchEvent("PLAYER_LOGIN")
assert(RiftWatchAccountLeaderDB==saved and L.Rows()[1].total==2670 and #L.Rows()==2)
assert(A.ratingTables[v].best.convoy.score==1010,"Group wire data retained Runa's actual record")
assert(L.Rows("defense",true)[1].score==900 and L.Rows("tide")[2].name=="Guest")
print("account leaderboard passed")
