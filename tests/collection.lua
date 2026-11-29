dofile("tests/frame_mock.lua")
dofile("RiftWatch/Core.lua")
local who,realm,guid="First","Realm","Player-1-AAAA"
function UnitFullName() return who,realm end
function UnitGUID() return guid end
dofile("RiftWatch/Collection.lua")
local R,C=RiftWatch,RiftWatch.Collection
assert(not C.Ready() and RiftWatchAccountCollectionDB==nil)
guid=nil
AddonLoaded()
assert(not C.Ready() and RiftWatchAccountCollectionDB==nil)
guid="Player-1-AAAA"
assert(C.Ready() and C.Balance()==0 and #C.List()==0)
local defaults=C.Loadout()
assert(defaults[1].machine=="starter.combat" and defaults[2].machine=="starter.cannon" and defaults[3].machine=="starter.artillery")
assert(not C.TradeCard("starter.combat","starter.combat"))
assert(not C.RegisterCard("starter.combat","machine",true))
assert(not C.Draw("absent","1") and C.Balance()==0)
assert(not C.RegisterPool("empty",{}))
assert(C.Grant("library","shelf|1",1)==false)
assert(not C.Grant("level","10",-1))
local function register()
    assert(C.RegisterCard("pilot.red","pilot",true))
    assert(C.RegisterCard("pilot.blue","pilot",true))
    assert(C.RegisterCard("artifact.clock","artifact",false))
    assert(C.RegisterCard("machine.grav","machine",true))
    assert(C.RegisterPool("new.pilot",{{id="pilot.red",weight=1}}))
    assert(C.RegisterPool("new.artifact",{{id="artifact.clock",weight=1}}))
    assert(C.RegisterPool("new.machine",{{id="machine.grav",weight=1}}))
end
register()
assert(not C.RegisterPool("bad",{{id="unknown",weight=2}}))
assert(not C.RegisterPool("bad",{{id="pilot.red",weight=0}}))
assert(not C.RegisterPool("bad",{{id="pilot.red",weight=2},[5]={id="pilot.blue",weight=2}}))
assert(C.Grant("skill","mining:150",5))
local tip=RiftWatchAccountCollectionDB.seal
assert(C.Grant("skill","mining:150",5))
assert(not C.Grant("skill","mining:150",4))
assert(RiftWatchAccountCollectionDB.seal==tip and C.Balance()==5)
local pilot=assert(C.Draw("new.pilot","one"))
local art=assert(C.Draw("new.artifact","two"))
local mech=assert(C.Draw("new.machine","three"))
assert(pilot.kind=="pilot" and mech.kind=="machine" and not art.tradable)
assert(C.Balance()==2 and #C.List()==3)
assert(C.Draw("new.pilot","one").uid==pilot.uid and C.Balance()==2)
assert(not C.Draw("new.artifact","one") and C.Balance()==2)
assert(C.Equip(2,"pilot",pilot.uid) and C.Equip(2,"artifact",art.uid) and C.Equip(2,"machine",mech.uid))
assert(not C.Equip(1,"pilot",pilot.uid) and not C.Equip(1,"machine",art.uid))
assert(not C.Equip(4,"pilot",nil) and C.IsEquipped(pilot.uid))
local myOwner=R.CharacterKey()
RiftWatchDB={owner=myOwner}
local mission={phase="deploy",ratingVersion=5}
R.state=mission
R.CompletedContract=function(s) return s and s.phase=="won" and s.complete end
assert(C.PrepareBattle(mission))
local claim=mission.collectionBattleId
assert(claim and mission.collectionLoadout[2].pilot.id=="pilot.red" and mission.collectionLoadout[2].machine.uid==mech.uid)
assert(not C.GrantBattle(mission))
assert(C.Equip(2,"pilot",nil) and mission.collectionLoadout[2].pilot.uid==pilot.uid)
assert(C.PrepareBattle(mission) and mission.collectionBattleId==claim)
mission.phase="won"
assert(not C.GrantBattle(mission))
mission.complete=true
assert(C.GrantBattle(mission) and C.GrantBattle(mission) and C.Balance()==3)
local function clone(v)
    if type(v)~="table" then return v end
    local n={}
    for k,value in pairs(v) do n[k]=clone(value) end
    return n
end
local function reload(db)
    RiftWatchAccountCollectionDB=db
    dofile("RiftWatch/Collection.lua")
    C=R.Collection
    AddonLoaded()
end
local clean=clone(RiftWatchAccountCollectionDB)
reload(clone(clean))
assert(C.Balance()==3 and #C.List()==3)
-- History can be recovered before the catalogue is published; old draws do not reroll.
assert(C.Get(pilot.uid).id=="pilot.red" and not C.TradeCard(pilot.uid,pilot.id))
register()
assert(C.Draw("new.pilot","one").uid==pilot.uid and C.Balance()==3)
assert(C.Loadout()[2].artifact==art.uid and C.GrantBattle(mission) and C.Balance()==3)

local function damaged(fragment,replacement)
    local copy=clone(clean)
    local edited=false
    for i,row in ipairs(copy.events) do
        local a,b=row:find(fragment,1,true)
        if a then
            copy.events[i]=row:sub(1,a-1)..replacement..row:sub(b+1)
            edited=true; break
        end
    end
    assert(edited)
    reload(copy)
    local savedSeal=copy.seal
    local balance,err=C.Balance()
    assert(balance==nil and err=="damaged-collection")
    assert(not C.Grant("level","20",1) and not C.Draw("new.pilot","retry"))
    assert(RiftWatchAccountCollectionDB==copy and copy.seal==savedSeal)
end
-- Inflating earned currency and substituting a more valuable pilot are separate attacks.
damaged("G|skill|mining:150|5","G|skill|mining:150|500")
damaged("D|one|new.pilot|pilot.red","D|one|new.pilot|pilot.blue")
local truncated=clone(clean)
table.remove(truncated.events)
reload(truncated)
assert(not C.Ready() and RiftWatchAccountCollectionDB==truncated)
local future=clone(clean)
future.version=3
reload(future)
assert(not C.Ready() and RiftWatchAccountCollectionDB==future)
local fake=clone(clean)
fake.balance=1000000; fake.cards={fake="pilot.blue"}
reload(fake)
assert(C.Balance()==3 and not C.Get("fake"))
who,guid="Second","Player-1-BBBB"
assert(C.Ready() and C.Balance()==3 and C.Get(pilot.uid))
reload(nil)
register()
assert(C.Grant("level","5",1))
local theirs=assert(C.Draw("new.machine","roll"))
local vaultB=RiftWatchAccountCollectionDB
who,guid="First","Player-1-AAAA"
reload(clone(clean)); register()
local give={{uid=pilot.uid,id=pilot.id}}
local take={{uid=theirs.uid,id=theirs.id}}
assert(not C.TradeCard(pilot.uid,"pilot.blue") and not C.TradeCard(art.uid,art.id))
assert(not C.TradeLock("bad",{},{}))
assert(not C.TradeLock("bad",give,give))
assert(not C.TradeLock("bad",{{uid=mech.uid,id=mech.id}},{}))
assert(C.TradeLock("tx.1",give,take))
assert(C.TradeLock("tx.1",give,take) and not C.TradeLock("tx.1",give,{}))
assert(C.TradeReserved(pilot.uid) and not C.Equip(1,"pilot",pilot.uid))
assert(not C.TradeLock("tx.2",give,{}) and not C.TradeLock("tx.2",{},take))
local vaultA=clone(RiftWatchAccountCollectionDB)
reload(vaultA); register()
assert(C.TradeState("tx.1")=="locked" and C.TradeReserved(theirs.uid))
assert(C.TradeCommit("tx.1") and C.TradeCommit("tx.1") and not C.TradeCancel("tx.1"))
assert(not C.TradeReserved(theirs.uid) and not C.Get(pilot.uid) and C.Get(theirs.uid))
assert(C.Draw("new.pilot","one").uid==pilot.uid and not C.Get(pilot.uid) and C.Balance()==3)
who,guid="Second","Player-1-BBBB"
reload(vaultB); register()
assert(C.TradeLock("tx.0",take,give) and C.TradeCancel("tx.0") and C.TradeCancel("tx.0"))
assert(not C.TradeCommit("tx.0") and C.Get(theirs.uid) and not C.Get(pilot.uid))
assert(C.TradeLock("tx.1",take,give) and C.TradeCommit("tx.1"))
assert(C.Get(pilot.uid).kind=="pilot" and not C.Get(theirs.uid))
-- This separate peer account cannot collect an unknown-origin battle.
assert(not C.GrantBattle(mission) and C.Balance()==0)
print("collection PASS")

-- Reconstructing the same ledger resumes the stream, independent of the request name.
local function weights()
    assert(C.RegisterCard("test.common","pilot",true))
    assert(C.RegisterCard("test.rare","pilot",true))
    assert(C.RegisterPool("test.weighted",{{id="test.common",weight=95},{id="test.rare",weight=5}}))
end
math.randomseed(43)
time=function() return 123456 end
GetTime=function() return 1 end
reload(nil); weights()
assert(C.Grant("test","fund1",10000) and C.Grant("test","fund2",10000))
local baseline=clone(RiftWatchAccountCollectionDB)
local rare,pairsOfRare,last=0,0,false
local first={}
for i=1,20000 do
    local card=assert(C.Draw("test.weighted","test."..i))
    local isRare=card.id=="test.rare"
    if isRare then rare=rare+1; if last then pairsOfRare=pairsOfRare+1 end end
    if i<=10 then first[i]=card.id end
    last=isRare
end
assert(C.Balance()==0 and not C.Draw("test.weighted","exhausted"))
assert(rare>700 and rare<1350 and pairsOfRare>10 and pairsOfRare<110)
reload(baseline); weights()
for i=1,10 do
    local req="different."..i
    local card=C.Draw("test.weighted",req)
    assert(card.id==first[i] and C.Draw("test.weighted",req).uid==card.uid)
end
assert(C.Balance()==19990)

local beforeNextDraw=clone(RiftWatchAccountCollectionDB)
local later=assert(C.Draw("test.weighted","later"))
reload(beforeNextDraw); weights()
assert(not C.TradeLock("future",{},{{uid=later.uid,id=later.id}}))
assert(C.Draw("test.weighted","later").uid==later.uid)
assert(C.TradeLock("out",{{uid=later.uid,id=later.id}},{}))
assert(C.TradeCommit("out") and not C.Get(later.uid))
assert(C.TradeLock("back",{},{{uid=later.uid,id=later.id}}))
assert(C.TradeCommit("back") and C.Get(later.uid).id==later.id)
