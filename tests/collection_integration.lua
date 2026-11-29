-- Full TOC: native world events and settling a saved battle share one account ledger.
local player,realm,guid,level="Tester","Realm","Player-1-0001",10
function UnitFullName(unit) if unit=="player" then return player,realm end end
function GetNormalizedRealmName() return "" end
function GetRealmName() return realm end
function UnitGUID(unit) if unit=="player" then return guid end end
function UnitLevel(unit) if unit=="player" then return level end end
C_QuestLog={IsQuestFlaggedCompleted=function(id) return id==81951 end}
local function boot()
    dofile("tests/frame_mock.lua")
    for line in io.lines("RiftWatch/RiftWatch.toc") do
        local file=line:match("^([%w_]+%.lua)")
        if file then dofile("RiftWatch/"..file) end
    end
    AddonLoaded()
    return RiftWatch,RiftWatch.Collection
end
local R,C=boot()
MockDispatchEvent("PLAYER_LOGIN")
MockDispatchEvent("PLAYER_ENTERING_WORLD")
assert(C.Balance()==10)
local mission=assert(R.New(62,"battery","normal"))
assert(mission.collectionBattleId and mission.collectionLoadout[2].machine.id=="starter.cannon")
local receipt=mission.collectionBattleId
-- Terminal snapshot from just before the finished-battle callbacks.
mission.phase,mission.reputation="won",1
assert(R.CompletedContract(mission))
player,realm,guid=nil,nil,nil
R,C=boot()
assert(not R.CharacterKey() and not C.Ready() and not mission.leaderRecorded)
MockDispatchEvent("PLAYER_LOGIN")
assert(not C.Ready() and not mission.leaderRecorded)
player,realm,guid="Tester","Realm","Player-1-0001"
MockDispatchEvent("PLAYER_ENTERING_WORLD")
assert(C.Balance()==11 and mission.leaderRecorded and mission.collectionBattleId==receipt)
for i=1,2 do
    R,C=boot()
    MockDispatchEvent("PLAYER_LOGIN")
    MockDispatchEvent("PLAYER_ENTERING_WORLD")
    MockDispatchEvent("QUEST_TURNED_IN",81951)
    R.RecordFinishedBattle(R.state)
    assert(C.Balance()==11 and R.state.collectionBattleId==receipt)
end
local replay=assert(R.New(62,"battery","normal"))
assert(replay.collectionBattleId~=receipt)
replay.phase,replay.reputation="won",0
R.RecordFinishedBattle(replay)
assert(C.Balance()==11 and not R.CompletedContract(replay))
local legacy=assert(R.New(62,"battery","normal",nil,4))
legacy.phase,legacy.reputation="won",1
R.RecordFinishedBattle(legacy)
assert(C.Balance()==11 and not legacy.collectionBattleId)
print("Restored mission, world milestones and old rating settle correctly")

-- A new character earns the very same world milestones into the same wallet.
-- Start a repeat of the same map; switch characters mid-board and finish it.
local firstPersonal=RiftWatchLeaderDB
player,guid="Alt","Player-1-0002"
RiftWatchLeaderDB=nil
R,C=boot()
MockDispatchEvent("PLAYER_LOGIN")
MockDispatchEvent("PLAYER_ENTERING_WORLD")
assert(C.Balance()==21)
local repeatWin=assert(R.New(62,"battery","normal"))
local repeatId=repeatWin.collectionBattleId
assert(repeatId and repeatId~=receipt)
player,guid="Tester","Player-1-0001"
RiftWatchLeaderDB=firstPersonal
R,C=boot()
MockDispatchEvent("PLAYER_LOGIN")
MockDispatchEvent("PLAYER_ENTERING_WORLD")
assert(R.state==repeatWin and C.Balance()==21)
repeatWin.phase,repeatWin.reputation="won",1
for _,unit in ipairs(repeatWin.units) do if unit.team=="enemy" then unit.hp=0 end end
assert(R.Score(repeatWin).grade=="S")
R.RecordFinishedBattle(repeatWin)
assert(C.Balance()==23)
MockDispatchEvent("QUEST_TURNED_IN",81951)
R.RecordFinishedBattle(repeatWin)
assert(C.Balance()==23 and repeatWin.collectionBattleId==repeatId)
