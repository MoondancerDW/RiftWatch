-- Real rules and an account ledger; terminal snapshots cover rank boundaries.
local player="First"
function UnitFullName(unit) if unit=="player" then return player,"Realm" end end
function UnitGUID(unit) if unit=="player" then return "Player-1-"..player end end
local function boot()
    dofile("tests/frame_mock.lua")
    for line in io.lines("RiftWatch/RiftWatch.toc") do
        local f=line:match("^([%w_]+%.lua)")
        if f then dofile("RiftWatch/"..f) end
    end
    AddonLoaded()
    MockDispatchEvent("PLAYER_LOGIN")
    return RiftWatch,RiftWatch.Collection
end
local R,C=boot()
local expected=C.Balance()
local function paid(n)
    expected=expected+n
    assert(C.Balance()==expected,("expected %d, found %s"):format(expected,tostring(C.Balance())))
end
local function terminal(map,mode,losses,reputation,grade,tickets,configure)
    local s=assert(R.New(62,map,mode))
    assert(s.battleRewardVersion==2)
    s.phase,s.losses,s.reputation="won",losses,reputation
    for _,u in ipairs(s.units) do if u.team=="enemy" then u.hp=0 end end
    if configure then configure(s) end
    assert(R.Score(s).grade==grade,("wrong fixture grade for %s: %s"):format(map,R.Score(s).grade))
    R.RecordFinishedBattle(s)
    paid(tickets)
    R.RecordFinishedBattle(s)
    paid(0)
    return s
end

terminal("battery","normal",1,1,"A",1) -- first win only
assert(C.HasFirstVictory("battery","normal") and not C.HasFirstVictory("battery","heroic"))
-- An exact old Heroic result can be recovered even when a better Normal record exists.
assert(C.Grant("first-win","defense.heroic",1))
paid(1)
assert(C.HasFirstVictory("defense","heroic") and not C.HasFirstVictory("defense","normal"))
assert(R.Leaders.HasVictory("defense","heroic"))
terminal("battery","normal",1,1,"A",0)
terminal("battery","normal",0,1,"S",2) -- repeat, rank + complete tasks
terminal("battery","normal",0,0,"S",1)
terminal("battery","heroic",0,1,"SSS",3) -- independent first win
terminal("battery","heroic",2,1,"A",1)
terminal("battery","heroic",2,0,"A",0)
terminal("battery","heroic",1,0,"S",1)
-- The account's first normal win on this map earns all three eligible tickets.
terminal("convoy","normal",0,2,"S",3)
terminal("convoy","heroic",2,1,"A",1) -- damaged train is a partial objective
terminal("convoy","heroic",2,2,"A",1)
-- Dam and field task are both required; recovered crystal is independent.
terminal("sluice","heroic",0,1,"SSS",2,function(s)
    s.objectives.ids={"block"}; s.blocked=2
end)
terminal("sluice","heroic",0,1,"SSS",2,function(s)
    s.objectives.ids={"block"}; s.blocked=3; s.pod={status="missed"}
end)
R.Leaders.UnlockFinale()
R.Leaders.UnlockFinale("heroic")
terminal("finale","normal",1,2,"A",2) -- boss rank threshold is A; normal tasks still require S
terminal("finale","normal",1,2,"A",1)
terminal("finale","normal",0,2,"S",2)
terminal("finale","heroic",2,2,"A",3)
terminal("finale","heroic",2,1,"A",1) -- damaged hall
terminal("finale","heroic",2,2,"A",2)
local partial=terminal("finale","heroic",0,2,"SSS",2)
local firstId=partial.collectionBattleId
player="Second"
R,C=boot()
paid(0)
local again=terminal("finale","heroic",0,2,"SSS",2)
assert(firstId~=again.collectionBattleId)
-- A newly recorded loss pays no victory, rank or task bonus.
local s=assert(R.New(62,"defense","normal"))
s.phase="lost"
R.RecordFinishedBattle(s)
paid(0)
-- Old 0.18.1 rules remain attached to pre-update boards, also on reload.
local old=assert(R.New(62,"battery","normal"))
old.battleRewardVersion=nil
old.phase,old.reputation="won",1
R.RecordFinishedBattle(old)
paid(1)
R,C=boot()
paid(0)
-- Preview pushes an allied machine onto the crystal on a disposable copy.
local board=assert(R.New(62,"defense","normal"))
board.phase="player"
for _,u in ipairs(board.units) do
    if u.team=="enemy" then u.hp=0 end
end
for p=25,28 do
    board.terrain[p],board.buildings[p],board.mountains[p]="ground",nil,nil
    board.scenario.props[p],board.scenario.sites[p]=nil,nil
end
board.units[1].pos,board.units[2].pos,board.units[3].pos=27,26,25
board.pod={status="field",pos=28}
R.Checkpoint(board)
local peek=assert(R.Preview(board,2,27))
assert(peek:find("Кристалл взят",1,true) and board.pod.status=="field")
paid(0)
assert(R.Move(board,1,28)); paid(1)
assert(R.UndoMove(board,1) and board.pod.status=="field"); paid(0)
assert(R.Move(board,1,28)); paid(0)
assert(R.ResetTurn(board) and board.pod.status=="field")
assert(R.Move(board,1,28)); paid(0)
board.phase="lost"
R.RecordFinishedBattle(board)
paid(0)
R,C=boot()
paid(0)
-- The dropped crystal is a fourth, independent payment on a fully rewarded win.
local four=assert(R.New(62,"reservists","heroic"))
four.pod={status="collected",collector=1}
assert(C.GrantCrystal(four)); paid(1)
four.phase,four.reputation="won",2
for _,u in ipairs(four.units) do if u.team=="enemy" then u.hp=0 end end
R.RecordFinishedBattle(four); paid(3)
R,C=boot(); paid(0)
print("First wins, elite wins, all map contracts and crystal receipts verified")
