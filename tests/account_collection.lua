dofile("tests/frame_mock.lua")
dofile("RiftWatch/Core.lua")
local R=RiftWatch
local actor,suffix="Player-1-A","A"
function UnitFullName(unit) if unit=="player" then return "Alt"..suffix,"Realm" end end
function UnitGUID(unit) if unit=="player" then return actor end end

-- A small fixture writer for the shipped 0.18.0 format. It uses real v1
-- checksums and historical draw identities; no v2 API can produce this file.
local function digest(text)
    local n=5381
    for i=1,#text do n=(n*131+text:byte(i))%2147483647 end
    return ("%08x"):format(n)
end
local function vault(origin,player,rows)
    local owner=digest(player)
    local seal=digest("RiftWatch:1:"..owner..":"..origin)
    local events={}
    for i,row in ipairs(rows) do
        seal=digest(seal.."|"..i.."|"..row)
        events[i]=row.."#"..seal
    end
    return {version=1,origin=origin,owner=owner,events=events,seal=seal}
end
local function instance(origin,num,id)
    local base="c."..origin.."."..num
    return base.."."..digest(base..":"..id)
end
local function copy(value)
    if type(value)~="table" then return value end
    local out={}
    for k,v in pairs(value) do out[k]=copy(v) end
    return out
end
local C
local function boot(who,legacy)
    suffix=who; actor="Player-1-"..who
    RiftWatchCollectionDB=legacy
    dofile("RiftWatch/Collection.lua")
    C=R.Collection
    AddonLoaded()
    assert(C.RegisterCard("pilot.rare","pilot",true))
    assert(C.RegisterCard("artifact.clock","artifact",true))
    assert(C.RegisterPool("pilots",{{id="pilot.rare",weight=1}}))
end
local function battle(id)
    R.state={ratingVersion=5,phase="won",collectionBattleId=id}
    return R.state
end
R.CompletedContract=function(s) return s==R.state and s.phase=="won" end
local oa,ob="1020304010203040","5060708050607080"
local pilotA=instance(oa,1,"pilot.rare")
local artifactB=instance(ob,1,"artifact.clock")
local a=vault(oa,"Player-1-A",{
    "G|level|5|1","G|library|123|1","D|request|pilots|pilot.rare",
    "E|1|pilot|"..pilotA,"B","G|battle|"..oa..".1|1","B",
})
local b=vault(ob,"Player-1-B",{
    "G|level|5|1","G|skill|164-150|1","D|request|artifacts|artifact.clock",
    "L|legacy-lock|"..artifactB.."=artifact.clock|","B",
})
boot("A",a)
assert(C.Ready() and C.Balance()==2)
assert(C.Get(pilotA).id=="pilot.rare" and C.Loadout()[1].pilot==pilotA)
assert(C.Draw("pilots","request").uid==pilotA and C.Balance()==2)
assert(C.GrantCharacter("level","5",1,true) and C.Balance()==2)
assert(C.GrantBattle(battle(oa..".1")) and C.Balance()==2)
assert(C.GrantBattle(battle(oa..".2")) and C.Balance()==3)
local shared=RiftWatchAccountCollectionDB
local sa,sb=a.seal,b.seal
local before=#shared.events
assert(not C.GrantBattle(battle(ob..".1")) and #shared.events==before+1)
assert(not C.GrantBattle(battle(ob..".1")) and #shared.events==before+1)
boot("B",b)
assert(C.Ready() and C.Balance()==5) -- B's unspent ticket and his deferred battle.
assert(C.Get(artifactB) and C.Get(pilotA) and #C.List()==2 and C.Loadout()[1].pilot==pilotA)
assert(C.Draw("artifacts","request").uid==artifactB and C.Balance()==5)
boot("C",nil)
assert(not C.Draw("pilots","request") and C.Balance()==5)
boot("B",b)
assert(C.TradeReserved(artifactB) and C.TradeState("legacy-lock")=="locked")
assert(C.TradeCancel("legacy-lock") and C.Equip(1,"artifact",artifactB))
assert(C.GrantCharacter("level","5",1,true) and C.Balance()==5)
local bseal=RiftWatchAccountCollectionDB.seal
assert(C.GrantBattle(battle(ob..".1")) and C.Balance()==5 and RiftWatchAccountCollectionDB.seal==bseal)
assert(C.RearmCharacter("skill","164-150"))
local armed=RiftWatchAccountCollectionDB.seal
assert(C.RearmCharacter("skill","164-150") and RiftWatchAccountCollectionDB.seal==armed)
boot("A",a)
assert(C.Loadout()[1].artifact==artifactB and C.Balance()==5)
assert(C.GrantCharacter("skill","164-150",1,true) and C.Balance()==6)
assert(C.GrantCharacter("level","10",1) and C.Balance()==7)
boot("B",b)
assert(C.GrantCharacter("level","10",1) and C.Balance()==8)
assert(C.GrantCharacter("skill","164-150",1) and C.Balance()==8)
assert(C.GrantCharacter("skill","164-150",1,true) and C.Balance()==9)
assert(C.GrantCharacter("skill","164-150",1,true) and C.Balance()==9)
local card=assert(C.Draw("pilots","fresh"))
assert(C.Balance()==8)
assert(C.Equip(3,"pilot",card.uid))
local mission=battle(nil)
assert(C.PrepareBattle(mission) and mission.collectionLoadout[3].pilot.uid==card.uid)
boot("C",nil)
assert(C.Balance()==8 and C.Get(card.uid) and C.Loadout()[3].pilot==card.uid)
assert(C.Draw("pilots","fresh").uid==card.uid and C.Balance()==8)
assert(C.GrantBattle(mission) and C.Balance()==9)
assert(a.seal==sa and b.seal==sb)
local beforeFailure=RiftWatchAccountCollectionDB
local beforeSeal=beforeFailure.seal
boot("A",b)
local ok,err=C.Ready()
assert(not ok and err=="wrong-character" and RiftWatchAccountCollectionDB==beforeFailure)
local broken=vault("abcdef09abcdef09","Player-1-C",{"G|level|5|1"})
broken.events[1]=broken.events[1]:gsub("5","6",1)
boot("C",broken)
assert(not C.Ready() and RiftWatchAccountCollectionDB==beforeFailure and beforeFailure.seal==beforeSeal)
boot("C",nil)
assert(C.Ready() and C.Balance()==9)
local damaged=copy(beforeFailure)
damaged.imports[oa].events[1]=damaged.imports[oa].events[1]:gsub("5","6",1)
RiftWatchAccountCollectionDB=damaged
boot("A",a)
assert(not C.Ready() and not C.GrantCharacter("level","15",1) and RiftWatchAccountCollectionDB==damaged)
-- A unique request from a legacy character can be retried from any alt.
RiftWatchAccountCollectionDB=nil
boot("A",a)
assert(C.Ready())
boot("C",nil)
assert(C.Draw("pilots","request").uid==pilotA and C.Balance()==2)
-- A finished battle may already have been paid in an unseen old wallet.
RiftWatchAccountCollectionDB=nil
boot("B",nil)
assert(not C.GrantBattle(battle(oa..".1")))
assert(not C.GrantBattle(battle(oa..".99")))
boot("A",a)
assert(C.Balance()==2 and C.GrantBattle(battle(oa..".1")) and C.Balance()==2)
assert(not C.GrantBattle(battle(oa..".99")) and C.Balance()==2)
print("Account collection migration and settlement passed")
