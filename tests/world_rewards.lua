dofile("tests/frame_mock.lua")
local grants,ready={},false
RiftWatch={Collection={Ready=function() return ready end}}
function RiftWatch.Collection.Grant(source,key,count)
    assert(count==1)
    local id=source.."/"..key
    assert(not grants[id],"Repeated write during one session")
    grants[id]=true
    return true
end
UnitLevel=function(unit) assert(unit=="player"); return 14 end
local levelCap,rank=150,55
C_SkillInfo={GetSkillLineInfoByID=function(id)
    if id==164 then return {skillID=id,rank=rank,maxRank=levelCap,modifier=75} end
    if id==165 then return {skillID=id,rank=0,maxRank=300} end
end}
local confirmed={[78124]=true,[79536]=true}
C_QuestLog={IsQuestFlaggedCompleted=function(id) return confirmed[id] end}
dofile("RiftWatch/WorldRewards.lua")
MockDispatchEvent("PLAYER_ENTERING_WORLD")
assert(not next(grants))
ready=true
MockDispatchEvent("QUEST_LOG_UPDATE")
assert(grants["level/5"] and grants["level/10"] and not grants["level/15"])
assert(grants["skill/164-150"] and not grants["skill/164-225"] and not grants["skill/165-150"])
assert(grants["library/78124"] and not grants["library/79536"])
MockDispatchEvent("PLAYER_ENTERING_WORLD")
confirmed[84402]=true
MockDispatchEvent("QUEST_LOG_UPDATE")
assert(grants["library/84402"])
MockDispatchEvent("QUEST_TURNED_IN",81951)
MockDispatchEvent("QUEST_TURNED_IN",81951)
MockDispatchEvent("QUEST_TURNED_IN",78150)
MockDispatchEvent("QUEST_TURNED_IN",999999)
assert(grants["library/81951"] and not grants["library/78150"] and not grants["library/999999"])
rank=140
MockDispatchEvent("SKILL_LINES_CHANGED")
assert(not grants["skill/164-225"])
levelCap=225
MockDispatchEvent("SKILL_LINES_CHANGED")
assert(grants["skill/164-225"] and not grants["skill/164-300"])
levelCap=75
MockDispatchEvent("SKILL_LINES_CHANGED")
levelCap=225
MockDispatchEvent("SKILL_LINES_CHANGED")
MockDispatchEvent("PLAYER_LEVEL_UP",15)
MockDispatchEvent("PLAYER_LEVEL_UP",15)
MockDispatchEvent("PLAYER_LEVEL_UP",16)
assert(grants["level/15"] and not grants["level/16"])
MockDispatchEvent("PLAYER_LEVEL_UP",nil)
local total=0; for _ in pairs(grants) do total=total+1 end
assert(total==8)
print("World milestones passed")
