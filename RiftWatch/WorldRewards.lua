local R = RiftWatch
local rewards = {}
R.WorldRewards = rewards

-- Verified Forever donation quests, including the eight high-level hand-ins.
-- The librarian's milestone reward quests are separate and do not pay again.
local bookList = {
    78124,78127,78142,78143,78145,78146,78147,78148,78149,79091,
    79092,79093,79094,79095,79096,79097,79535,79947,79948,79949,
    79950,79951,79952,79953,81947,81949,81951,81952,81953,81954,
    81955,81956,84395,84396,84397,84398,84399,84400,84401,84402,
}
local donations = {}
for _, id in ipairs(bookList) do donations[id] = true end

-- Two primary slots plus the secondary professions use stable Classic skill IDs.
local professions = {164,165,171,182,185,186,197,202,333,356,393,129}
local trainedCaps = {150,225,300}
local paid = {level={},skill={},library={}}

local function grant(source, key)
    if paid[source][key] then return end
    if R.Collection.Grant(source,key,1) then paid[source][key]=true end
end

local function levels(level)
    if type(level)~="number" then return end
    for milestone=5,math.min(60,level),5 do grant("level",tostring(milestone)) end
end

local function skills()
    local infoByID = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID
    if not infoByID then return end
    for _,id in ipairs(professions) do
        local info = infoByID(id)
        if info and info.skillID==id and not info.isHeader and (info.rank or 0)>0 then
            for _,cap in ipairs(trainedCaps) do
                if (info.maxRank or 0)>=cap then grant("skill",id.."-"..cap) end
            end
        end
    end
end

local function books()
    local completed = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
    if not completed then return end
    for _,id in ipairs(bookList) do
        local key=tostring(id)
        if not paid.library[key] and completed(id) then grant("library",key) end
    end
end

function rewards.Reconcile()
    if not R.Collection.Ready() then return false end
    if UnitLevel then levels(UnitLevel("player")) end
    skills()
    books()
    return true
end

local frame=CreateFrame("Frame")
for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_LEVEL_UP","SKILL_LINES_CHANGED","QUEST_TURNED_IN"}) do
    frame:RegisterEvent(event)
end
frame:SetScript("OnEvent",function(self,event,value)
    if event=="PLAYER_ENTERING_WORLD" then
        rewards.Reconcile()
        self:RegisterEvent("QUEST_LOG_UPDATE")
    elseif event=="QUEST_LOG_UPDATE" then
        -- Quest completion flags can arrive after the character enters the world.
        if rewards.Reconcile() then self:UnregisterEvent(event) end
    elseif event=="QUEST_TURNED_IN" then
        if donations[value] and R.Collection.Ready() then grant("library",tostring(value)) end
    elseif event=="PLAYER_LEVEL_UP" then
        if R.Collection.Ready() then levels(value) end
    elseif event=="SKILL_LINES_CHANGED" and R.Collection.Ready() then
        skills()
    end
end)
