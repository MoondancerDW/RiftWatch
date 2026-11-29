-- From the project root: lua5.1 tests/leaders.lua
dofile("tests/frame_mock.lua")
dofile("RiftWatch/Core.lua")
dofile("RiftWatch/Scenarios.lua")
dofile("RiftWatch/Score.lua")

local now, nextResult, group = 0, nil, "solo"
local units, raidRows, packets, currentPackets = {}, {}, {}, {}
local registrations = 0
LE_PARTY_CATEGORY_INSTANCE = 2
RAID_CLASS_COLORS = {MAGE={r=0.2,g=0.7,b=1}}
function GetTime() return now end
function GetRealmName() return "Moonglade Forest" end
function UnitFullName(unit)
    local u=units[unit]
    if u then return u[1],u[2] end
end
function UnitClass(unit)
    local u=units[unit]
    if u then return "Localized class",u[3] end
end
function IsInGroup(category)
    if category==LE_PARTY_CATEGORY_INSTANCE then return group=="INSTANCE_CHAT" end
    return group=="PARTY" or group=="RAID"
end
function IsInRaid(category) return not category and group=="RAID" end
function GetNumGroupMembers() return #raidRows end
function GetRaidRosterInfo(index)
    local row=raidRows[index]
    if row then return row[1],0,1,1,"Localized class",row[2] end
end

C_ChatInfo = {
    RegisterAddonMessagePrefix=function(prefix)
        assert(prefix=="RiftWatchLB")
        registrations=registrations+1
        return 0
    end,
    SendAddonMessage=function(prefix,payload,distribution)
        assert(prefix=="RiftWatchLB" and #payload<=240 and distribution==group)
        if payload:sub(1,1)=="V" then
            currentPackets[#currentPackets+1]={payload,distribution,now}
            return
        end
        packets[#packets+1]={payload,distribution,now}
        local result=nextResult
        nextResult=nil
        return result
    end,
}

local function step(seconds)
    for _=1,math.ceil(seconds/0.1) do
        now=now+0.1
        MockTick(0.1)
    end
end
local function event(name,...)
    local frame=RiftWatchLeadersEvents
    frame.scripts.OnEvent(frame,name,...)
end
local function receive(name,payload,distribution,prefix)
    event("CHAT_MSG_ADDON",prefix or "RiftWatchLB",payload,distribution or group,name)
end

dofile("RiftWatch/Leaders.lua")
local L=RiftWatch.Leaders
local oldVersion=RiftWatch.LegacyRatingVersion
local objectiveVersion=RiftWatch.ObjectiveRatingVersion
local function legacyRows(map) return L.Rows(map,oldVersion) end
local function legacyRecord(map,score,grade,difficulty)
    return L.Record(map,score,grade,difficulty,oldVersion)
end
RiftWatchLeaderDB={version=1,peers={},best={
    defense={score=730,grade="B"}, convoy={score=731,grade="B"},
}}
assert(not L.HasVictory("defense") and L.HasVictory("convoy"))
assert(RiftWatchLeaderDB.version==3 and #L.Rows()==0 and L.HasArchive())
assert(L.Rows("defense",true)[1].score==730)
local boss=RiftWatch.ScenarioById.finale
if not boss then
    boss={id="finale",requiresVictories=true}
    RiftWatch.ScenarioById.finale=boss
    RiftWatch.Scenarios[#RiftWatch.Scenarios+1]=boss
end
assert(not RiftWatch.CanStartScenario("finale"))
for _,spec in ipairs(RiftWatch.Scenarios) do
    if not spec.requiresVictories then L.RecordVictory(spec.id) end
end
assert(L.VictoryCount()==10 and RiftWatch.CanStartScenario("finale"))
RiftWatchLeaderDB={version=2,best={convoy={score=950,grade="S",difficulty="normal"}},peers={
    old={name="Old",realm="Realm",class="ROGUE",seen=0,best={tide={score=850,grade="A",difficulty="heroic"}}},
},wins={defense=true},finaleUnlocked=true}
assert(L.HasVictory("defense") and RiftWatch.CanStartScenario("finale"))
assert(L.HasArchive() and #L.Rows()==0 and L.Rows("convoy",true)[1].score==950 and L.Rows("tide",true)[1].name=="Old")
assert(L.Record("defense",945,"S","normal",1) and L.Rows("defense",true)[1].score==945 and #L.Rows()==0)
assert(not L.Record("defense",945,"S","normal"))
RiftWatchLeaderDB=nil
assert(L.Status()=="solo" and not L.Sync() and #L.Rows()==0)
RiftWatchLeaderDB.ratingTables[objectiveVersion]={best={mines={score=1360,grade="SSS",difficulty="heroic"}},peers={}}
local previousRating=RiftWatchLeaderDB.ratingTables[objectiveVersion]
assert(L.Rows("mines",objectiveVersion)[1].score==1360 and #L.Rows()==0)
assert(legacyRecord("defense",900,"A"))
assert(legacyRecord("convoy",970,"A") and legacyRecord("convoy",970,"S"))
assert(not legacyRecord("convoy",917,"A") and not legacyRecord("convoy",970,"S"))
assert(not legacyRecord("convoy",1001,"S") and not legacyRecord("madeup",1000,"S"))
assert(not legacyRecord("defense",970,"B") and not legacyRecord("defense",944,"S"))
assert(not legacyRecord("defense",0/0,"D") and not legacyRecord("defense",900.5,"A"))
local mine=legacyRows()[1]
assert(mine.mine and mine.name=="Вы" and mine.mapId=="convoy" and mine.score==970 and mine.grade=="S" and mine.total==1870)

units.player={"Branna",nil,"WARRIOR"}
units.party1={"Liris","Other Realm","MAGE"}
units.party2={"Sivi",nil,"PRIEST"}
group="PARTY"
event("GROUP_ROSTER_UPDATE")
assert(L.Status()=="unavailable")
event("PLAYER_LOGIN")
assert(registrations==1 and L.Status()=="syncing")
receive("Liris-OtherRealm","3H:")  -- Both children come online in the same window.
receive("Sivi","3H:")
step(1)
assert(#packets==1 and packets[1][1]=="3H:defense,900,A,n;convoy,970,S,n")
step(4)
assert(#packets==1 and L.Status()=="group")

receive("Liris-OtherRealm","3R:defense,975,S,n;skyfire,700,B,n")
receive("Sivi-MoongladeForest","3R:convoy,970,S,n")
receive("Liris-OtherRealm","3R:defense,955,A,n;skyfire,755,B,n")
receive("Liris", "3R:convoy,1000,S,n")
receive("Sivi-OtherRealm", "3R:convoy,1000,S,n")
receive("NotInRoster-MoongladeForest","3R:convoy,1000,S,n")
receive("Sivi", "3R:convoy,1000,S,n","GUILD")
receive("Sivi", "3R:convoy,1000,S,n",group,"DifferentAddon")
receive("Branna", "3R:convoy,1000,S,n")
receive("Liris-OtherRealm","1R:defense,1000,S")
receive("Liris-OtherRealm","2R:defense,1000,S,n")
receive("Liris-OtherRealm","3R:defense,990,S,n;;skyfire,780,B,n")
receive("Liris-OtherRealm","3R:defense,990,S,n;defense,1000,S,n")
receive("Liris-OtherRealm","3R:;defense,990,S,n")
receive("Liris-OtherRealm","3R:defense,990,S,n;")
receive("Liris-OtherRealm","3R:defense,990,S")
receive("Liris-OtherRealm","3R:defense,990,S,n\n")
receive("Liris-OtherRealm","3R:defense,990,S,n;"..string.rep("x",241))
receive("Liris-OtherRealm","3R:defense,990,S,n;skyfire,780,S,n")
receive("Liris-OtherRealm","3R:defense,990,S,n;foo,800,A,n")
local rows=legacyRows()
assert(#rows==3 and rows[1].name=="Liris" and rows[1].realm=="OtherRealm" and rows[1].class=="MAGE")
assert(rows[1].score==975 and rows[1].total==1730 and rows[2].mine and rows[2].name=="Branna")
assert(rows[3].name=="Sivi" and rows[3].score==970)
assert(legacyRows("defense")[1].score==975 and #legacyRows("skyfire")==1 and legacyRows("none")[1]==nil)
assert(L.ClassColor("MAGE")[1]==0.2 and L.ClassColor("PRIEST")[1]==1 and L.ClassColor(nil)[1]>0)

step(2)
receive("Sivi","3H:")
receive("Sivi","3H:")
receive("Liris-OtherRealm","3H:")
step(1)
assert(#packets==2 and packets[2][1]=="3R:defense,900,A,n;convoy,970,S,n","one response per hello burst; no peer relaying")
step(1)
assert(#packets==2)

-- A record send is retried once after a temporary denial. Repeated sync clicks coalesce.
nextResult=3
assert(legacyRecord("tide",500,"C") and L.Sync() and L.Sync())
step(1)
assert(#packets==3 and packets[3][1]=="3H:defense,900,A,n;convoy,970,S,n;tide,500,C,n")
step(5)
assert(#packets==4 and packets[4][1]==packets[3][1])
step(2)
assert(#packets==4)

-- Switching group type replaces pending requests and rejects the old sender scope.
assert(legacyRecord("defense",946,"A"))
group="RAID"
raidRows={{"Branna-MoongladeForest","WARRIOR"},{"Nori-StarGrove","DRUID"}}
event("GROUP_ROSTER_UPDATE")
receive("Liris-OtherRealm","3R:defense,1000,S,n","PARTY")
receive("Nori-StarGrove","3R:specimen,420,C,n")
step(2)
assert(#packets==5 and packets[5][2]=="RAID" and legacyRows("specimen")[1].class=="DRUID")

group="INSTANCE_CHAT"
units.party1={"Kai","OtherRealm","PALADIN"}
units.party2=nil
event("GROUP_ROSTER_UPDATE")
event("UNIT_NAME_UPDATE","target")
receive("Kai-OtherRealm","3R:specimen,665,B,n")
step(2)
assert(#packets==6 and packets[6][2]=="INSTANCE_CHAT")
assert(legacyRows("specimen")[1].name=="Kai")

group="solo"
event("GROUP_ROSTER_UPDATE")
event("UNIT_NAME_UPDATE")
step(6)
assert(#packets==6 and not L.Sync() and L.Status()=="solo" and #legacyRows()==5)
local previous=RiftWatchLeaderDB
dofile("RiftWatch/Leaders.lua")
assert(RiftWatchLeaderDB==previous and #RiftWatch.Leaders.Rows(nil,oldVersion)==5)
assert(RiftWatch.Leaders.Rows("defense",oldVersion)[2].score==946)
L=RiftWatch.Leaders
assert(legacyRecord("defense",1360,"SSS","heroic"))
assert(not legacyRecord("defense",1360,"SSS","normal"))
assert(not legacyRecord("convoy",1359,"SSS","heroic"))
assert(not legacyRecord("convoy",1361,"SS","heroic"))
assert(not legacyRecord("convoy",1229,"SS","heroic"))
assert(legacyRows("defense")[1].difficulty=="heroic" and legacyRows()[1].grade=="SSS")
group="PARTY"
event("PLAYER_LOGIN")
units.party1={"Liris","Other Realm","MAGE"}
event("GROUP_ROSTER_UPDATE")
receive("Liris-OtherRealm","3R:convoy,1359,SS,h;defense,995,S,n;beacons,540,B,h")
assert(legacyRows("convoy")[1].difficulty=="heroic" and legacyRows("convoy")[1].score==1359)
assert(legacyRows("beacons")[1].grade=="B" and legacyRows("beacons")[1].score==540)
receive("Liris-OtherRealm","3R:beacons,550,B,n")
assert(legacyRows("beacons")[1].score==540,"The lower participation threshold applies only to Heroic")
receive("Liris-OtherRealm","3R:convoy,1360,SSS,n")
assert(legacyRows("convoy")[1].score==1359,"Normal record claimed a Heroic rank")
receive("Liris-OtherRealm","3R:convoy,1360,SSS,h")
assert(legacyRows("convoy")[1].grade=="SSS" and not L.HasVictory("convoy"),
    "remote record must not unlock local progression")
for _,spec in ipairs(RiftWatch.Scenarios) do
    assert(legacyRecord(spec.id,1360,"SSS","heroic") or spec.id=="defense")
end
step(5)
local _,mapCount=packets[#packets][1]:gsub(",", "")
assert(mapCount==3*#RiftWatch.Scenarios,"whole heroic leaderboard packet should fit")
assert(#L.Rows()==0,"0.15 wire packets must stay in the compatible leaderboard")
assert(L.Record("convoy",1000,"S","normal"))
assert(L.Rows("convoy")[1].score==1000 and legacyRows("convoy")[1].score==1360)
assert(RiftWatchLeaderDB.best.convoy.score==1360 and RiftWatchLeaderDB.ratingTables[RiftWatch.RatingVersion].best.convoy.score==1000)
local currentVersion="V"..RiftWatch.RatingVersion
local currentCount=#currentPackets
receive("Liris-OtherRealm",currentVersion.."H:beacons,880,A,n")
receive("Liris-OtherRealm","V896R:beacons,990,S,n")
assert(L.Rows("beacons")[1].score==880 and legacyRows("beacons")[2].score==540)
step(4)
assert(#currentPackets==currentCount+1 and currentPackets[#currentPackets][1]==currentVersion.."R:convoy,1000,S,n")

-- Clients from 0.17.2 still use V3 and their own score ranges.
assert(RiftWatchLeaderDB.ratingTables[objectiveVersion]==previousRating)
receive("Liris-OtherRealm","V3H:convoy,970,S,n;beacons,1360,SSS,h")
receive("Liris-OtherRealm",currentVersion.."R:beacons,1360,SSS,h")
receive("Liris-OtherRealm","V3R:defense,1020,S,n")
assert(L.Rows("convoy",objectiveVersion)[1].score==970 and L.Rows("convoy")[1].score==1000)
assert(L.Rows("beacons",objectiveVersion)[1].score==1360 and L.Rows("beacons")[1].score==880)
assert(#L.Rows("defense",objectiveVersion)==0 and #L.Rows("mines")==0)
step(4)
assert(currentPackets[#currentPackets][1]=="V3R:mines,1360,SSS,h")
assert(L.Record("mines",1210,"SSS","heroic") and L.Rows("mines")[1].score==1210)
assert(not L.Record("mines",1360,"SSS","heroic"))
assert(L.Rows("mines",objectiveVersion)[1].score==1360)
local fourth=RiftWatch.ProtectionRatingVersion
assert(L.Record("convoy",1320,"SSS","heroic",fourth))
receive("Liris-OtherRealm","V4H:mines,980,S,n")
assert(L.Rows("mines",fourth)[1].score==980 and L.Rows("mines")[1].score==1210)
receive("Liris-OtherRealm","V5R:sluice,990,S,n")
receive("Liris-OtherRealm","V5R:sluice,1200,SS,h")
assert(#L.Rows("sluice")==0)
receive("Liris-OtherRealm","V5R:sluice,1200,SSS,h")
assert(L.Rows("sluice")[1].score==1200 and #L.Rows("sluice",fourth)==0)
step(4)
assert(currentPackets[#currentPackets][1]=="V4R:convoy,1320,SSS,h")
print("Leader sharing passed: migration, victory gate, mixed modes, score bands, sort, class, scopes, retries, no relaying.")
