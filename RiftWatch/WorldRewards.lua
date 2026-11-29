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
local function levels(level)
    if type(level)~="number" then return end
    -- Level one is the starting state. A character who reached 60 gets 80 for that level.
    for milestone=2,math.min(60,level) do
        R.Collection.GrantCharacter("level",tostring(milestone),1)
    end
    if level>=60 then R.Collection.GrantCharacter("level-cap","60",79) end
end

local function skills()
    local infoByID = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID
    if not infoByID then return end
    for _,id in ipairs(professions) do
        local info = infoByID(id)
        if info and info.skillID==id and not info.isHeader and (info.rank or 0)>0 and (info.maxRank or 0)>=75 then
            for _,cap in ipairs(trainedCaps) do
                local claim=id.."-"..cap
                if info.maxRank>=cap then
                    -- Old receipts are worth one. The supplement also pays the
                    -- difference to established characters without overwriting history.
                    R.Collection.GrantCharacter("skill",claim,1,true)
                    R.Collection.GrantCharacter("skill-supplement",claim,4,true)
                else
                    -- A lower, positively trained ceiling can start another course.
                    -- Empty skill data during loading or unlearning never rearms a tier.
                    R.Collection.RearmCharacter("skill",claim)
                    R.Collection.RearmCharacter("skill-supplement",claim)
                end
            end
        end
    end
end

local function books()
    local completed = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
    if not completed then return end
    for _,id in ipairs(bookList) do
        -- The character's completion flag proves the first hand-in only.
        if completed(id) then R.Collection.GrantCharacter("library",tostring(id),1) end
    end
end

-- Per-zone Forever Legacy achievements under Eastern Kingdoms (62353) and
-- Kalimdor (62355). Continent, account and flight-path awards are different.
local explorationIDs={
    627,728,736,750,760,761,765,766,768,769,770,771,772,773,774,775,776,
    777,778,779,780,781,782,802,841,842,844,845,846,847,848,849,850,851,
    852,853,854,855,856,857,62354,62356,63684,
}
local zoneAchievements={}
for _,id in ipairs(explorationIDs) do zoneAchievements[id]=true end

local function reconcileExploration()
    if not GetAchievementInfo then return end
    for _,id in ipairs(explorationIDs) do
        local infoID,_,_,complete,_,_,_,_,_,_,_,_,mine=GetAchievementInfo(id)
        if infoID==id and complete and mine then
            R.Collection.GrantCharacter("exploration",tostring(id),1)
        end
    end
end

function rewards.Reconcile()
    if not R.Collection.Ready() then return false end
    if UnitLevel then levels(UnitLevel("player")) end
    skills()
    books()
    reconcileExploration()
    return true
end

local frame=CreateFrame("Frame")
for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_LEVEL_UP","SKILL_LINES_CHANGED","QUEST_ACCEPTED","QUEST_TURNED_IN","ACHIEVEMENT_EARNED","RECEIVED_ACHIEVEMENT_LIST"}) do
    frame:RegisterEvent(event)
end
frame:SetScript("OnEvent",function(self,event,value)
    if event=="PLAYER_ENTERING_WORLD" then
        rewards.Reconcile()
        self:RegisterEvent("QUEST_LOG_UPDATE")
    elseif event=="QUEST_LOG_UPDATE" then
        -- Quest completion flags can arrive after the character enters the world.
        if rewards.Reconcile() then self:UnregisterEvent(event) end
    elseif event=="QUEST_ACCEPTED" and donations[value] and R.Collection.Ready() then
        -- A new server-issued offer is a distinct opportunity if this book was
        -- previously delivered. A second notification of the same acceptance is harmless.
        local key=tostring(value)
        local completed=C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
        if completed and completed(value) then R.Collection.GrantCharacter("library",key,1) end
        R.Collection.RearmCharacter("library",key)
    elseif event=="QUEST_TURNED_IN" and donations[value] and R.Collection.Ready() then
        R.Collection.GrantCharacter("library",tostring(value),1,true)
    elseif event=="ACHIEVEMENT_EARNED" and zoneAchievements[value] and R.Collection.Ready() then
        -- The earned event can arrive before GetAchievementInfo has fresh data.
        R.Collection.GrantCharacter("exploration",tostring(value),1)
    elseif event=="RECEIVED_ACHIEVEMENT_LIST" and R.Collection.Ready() then
        reconcileExploration()
    elseif event=="PLAYER_LEVEL_UP" and R.Collection.Ready() then
        levels(value)
    elseif event=="SKILL_LINES_CHANGED" and R.Collection.Ready() then
        skills()
    end
end)
