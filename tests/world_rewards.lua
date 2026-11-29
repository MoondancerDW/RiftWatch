-- Feed the actual account ledger native events from two distinct characters.
local character,ready="One",false
local level,ceiling,rank=14,150,55
local completed={[78124]=true,[79536]=true}
function UnitFullName(unit)
    if unit=="player" and ready then return character,"Realm" end
end
function UnitGUID(unit)
    if unit=="player" and ready then return character=="One" and "Player-1-AB" or "Player-1-CD" end
end
function UnitLevel(unit) assert(unit=="player"); return level end
C_SkillInfo={GetSkillLineInfoByID=function(id)
    if id==164 and ceiling then return {skillID=id,rank=rank,maxRank=ceiling,modifier=75} end
    if id==165 then return {skillID=id,rank=0,maxRank=300} end
end}
C_QuestLog={
    IsQuestFlaggedCompleted=function(id) return completed[id] end,
    IsQuestFlaggedCompletedOnAccount=function() error("Account quest flags cannot prove a character's achievement") end,
}

local C
local function boot()
    dofile("tests/frame_mock.lua")
    for line in io.lines("RiftWatch/RiftWatch.toc") do
        local file=line:match("^([%w_]+%.lua)")
        if file then dofile("RiftWatch/"..file) end
    end
    C=RiftWatch.Collection
    AddonLoaded()
    MockDispatchEvent("PLAYER_LOGIN")
    MockDispatchEvent("PLAYER_ENTERING_WORLD")
end
local function balance(expected)
    local got=C.Balance()
    assert(got==expected,("expected %d tickets, got %s"):format(expected,tostring(got)))
end

boot()
assert(not C.Ready())
ready=true
MockDispatchEvent("QUEST_LOG_UPDATE")
balance(4) -- 5, 10, cap 150 and the first book
MockDispatchEvent("PLAYER_ENTERING_WORLD")
completed[84402]=true
MockDispatchEvent("QUEST_LOG_UPDATE")
balance(5)
MockDispatchEvent("QUEST_TURNED_IN",81951)
MockDispatchEvent("QUEST_TURNED_IN",81951)
completed[81951]=true
MockDispatchEvent("QUEST_ACCEPTED",78150)
MockDispatchEvent("QUEST_TURNED_IN",78150)
MockDispatchEvent("QUEST_TURNED_IN",999999)
balance(6)

MockDispatchEvent("QUEST_ACCEPTED",81951)
MockDispatchEvent("QUEST_ACCEPTED",81951)
MockDispatchEvent("PLAYER_ENTERING_WORLD")
MockDispatchEvent("QUEST_LOG_UPDATE")
balance(6)
boot() -- reloading after accepting must preserve the arm without granting a ticket
balance(6)
MockDispatchEvent("QUEST_TURNED_IN",81951)
MockDispatchEvent("QUEST_TURNED_IN",81951)
balance(7)

rank,ceiling=140,225
MockDispatchEvent("SKILL_LINES_CHANGED")
balance(8)
-- Temporarily unavailable or uninitialized skill data cannot start a new course.
ceiling=nil
MockDispatchEvent("SKILL_LINES_CHANGED")
ceiling=0
MockDispatchEvent("SKILL_LINES_CHANGED")
ceiling=225
MockDispatchEvent("SKILL_LINES_CHANGED")
balance(8)
rank,ceiling=1,75
MockDispatchEvent("SKILL_LINES_CHANGED")
MockDispatchEvent("SKILL_LINES_CHANGED")
boot()
balance(8)
rank,ceiling=51,150
MockDispatchEvent("SKILL_LINES_CHANGED")
MockDispatchEvent("SKILL_LINES_CHANGED")
balance(9)
rank,ceiling=128,225
MockDispatchEvent("SKILL_LINES_CHANGED")
balance(10)
level=15
MockDispatchEvent("PLAYER_LEVEL_UP",15)
MockDispatchEvent("PLAYER_LEVEL_UP",15)
MockDispatchEvent("PLAYER_LEVEL_UP",16)
MockDispatchEvent("PLAYER_LEVEL_UP",nil)
balance(11)

-- A character on the same account gains the same milestones into one wallet.
character,level,ceiling,rank="Two",10,150,51
completed={[78124]=true}
RiftWatchCollectionDB=nil -- only old 0.18.0 per-character input changes on login
boot()
balance(15)
boot()
balance(15)
MockDispatchEvent("QUEST_TURNED_IN",78124)
balance(15)
MockDispatchEvent("QUEST_ACCEPTED",78124)
MockDispatchEvent("QUEST_TURNED_IN",78124)
balance(16)
character,level,ceiling,rank="One",15,225,128
completed={[78124]=true,[81951]=true,[84402]=true}
boot()
balance(16)
print("Account-wide world milestones and repeat completions passed")
