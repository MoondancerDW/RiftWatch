-- Load real addon files on alternate characters, including old parallel battle saves.
local name,realm,guid="Alice","Home","Player-A"
function UnitFullName(unit) if unit=="player" then return name,realm end end
function UnitGUID(unit) if unit=="player" then return guid end end
function UnitClass() return "Mage","MAGE" end
function GetRealmName() return realm end
local function boot()
    dofile("tests/frame_mock.lua")
    for l in io.lines("RiftWatch/RiftWatch.toc") do
        local file=l:match("^([%w_]+%.lua)")
        if file then dofile("RiftWatch/"..file) end
    end
    AddonLoaded()
    MockDispatchEvent("PLAYER_LOGIN")
    MockDispatchEvent("PLAYER_ENTERING_WORLD")
    return RiftWatch
end
local R=boot()
local saved={}
for i,map in ipairs({"defense","tide","battery"}) do saved[i]=assert(R.New(i,map)) end
saved[1].phase="player"
saved[2].phase="player"
saved[3].phase,saved[3].reputation="won",1
RiftWatchDB={version=6,mission=saved[1],owner="alice-home",
    characters={["bob-home"]=saved[2],["chloe-home"]=saved[3]}}
RiftWatchOnboardingDB={["alice-home"]=true}
name,guid="Bob","Player-B"
R=boot()
assert(R.state==saved[1] and RiftWatchDB.version==7 and #RiftWatchDB.legacyBattles==2)
local lines={}
DEFAULT_CHAT_FRAME.AddMessage=function(_,line) lines[#lines+1]=line end
SlashCmdList.RIFTWATCH("resume")
assert(lines[1]:find("bob-home",1,true) and lines[1]:find("chloe-home",1,true))
assert(not R.ResumeLegacyBattle(17) and R.state==saved[1])
SlashCmdList.RIFTWATCH("resume 1")
assert(R.state==saved[2] and RiftWatchDB.legacyBattles[1].mission==saved[1])
R=boot()
assert(R.state==saved[2] and #RiftWatchDB.legacyBattles==2)
SlashCmdList.RIFTWATCH("resume 2")
assert(R.state==saved[3] and RiftWatchDB.legacyBattles[2].mission==saved[2])
assert(RiftWatchDB.deferredResults["chloe-home"][1].victory)
assert(not RiftWatchDB.deferredResults["bob-home"])
R.RecordFinishedBattle(R.state)
assert(#RiftWatchDB.deferredResults["chloe-home"]==1)
-- The owner can receive an unreported legacy victory after the shared board has changed.
assert(R.ResumeLegacyBattle(2))
name,guid="Chloe","Player-C"
R=boot()
assert(not RiftWatchDB.deferredResults and R.state==saved[2])
assert(R.Leaders.HasVictory("battery"))
assert(#RiftWatchDB.legacyBattles==1 and RiftWatchDB.legacyBattles[1].mission==saved[1])
-- An earlier terminal Heroic battle can prove progression independently of its score.
local archived=assert(R.New(81,"tide","heroic",1))
archived.phase,archived.victoryRecorded,archived.leaderRecorded="won",true,true
assert(not R.Leaders.HasVictory("tide","heroic"))
R=boot()
assert(R.state==archived and R.Leaders.HasVictory("tide","heroic"))
name,guid="Alice","Player-A"
R=boot()
assert(R.Leaders.HasVictory("tide","heroic"))
print("Parallel saves migrated and resumable; pending score keeps character attribution.")
