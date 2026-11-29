-- Exercise the actual saved wallet and profession scan without level, book or zone grants.
local name,guid="Smith","Player-1-AB"
local trained={}
function UnitFullName() return name,"Realm" end
function UnitGUID(unit) if unit=="player" then return guid end end
function UnitLevel() return 1 end
C_SkillInfo={GetSkillLineInfoByID=function(id)
    if trained[id] then return {skillID=id,rank=1,maxRank=trained[id]} end
end}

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

local function balance(expected,case)
    local actual=C.Balance()
    assert(actual==expected,("%s: expected %d, got %s"):format(case,expected,tostring(actual)))
end

local tiers={150,225,300}
local crafting={3,5,10}
local gathering={1,3,5}
local professions={
    -- Blacksmithing, leatherworking, alchemy, tailoring, engineering, enchanting.
    {164,crafting},{165,crafting},{171,crafting},{197,crafting},{202,crafting},{333,crafting},
    -- Cooking, fishing and first aid are secondary, including the gathering activity of fishing.
    {185,crafting},{356,crafting},{129,crafting},
    -- Herbalism, mining, skinning.
    {182,gathering},{186,gathering},{393,gathering},
}

boot()
local expected=0
for _,profession in ipairs(professions) do
    local id,schedule=profession[1],profession[2]
    trained={[id]=75}
    MockDispatchEvent("SKILL_LINES_CHANGED")
    balance(expected,"apprentice "..id)
    for i,cap in ipairs(tiers) do
        trained[id]=cap
        expected=expected+schedule[i]
        MockDispatchEvent("SKILL_LINES_CHANGED")
        MockDispatchEvent("SKILL_LINES_CHANGED")
        balance(expected,id.."/"..cap)
    end
end
boot()
balance(189,"all twelve professions across login")

-- Another character enters with receipts in the exact format written by 0.18.1
-- (one per tier) and 0.19.0 (one base and a four-ticket supplement per tier).
name,guid,trained="Veteran","Player-1-CD",{}
RiftWatchCollectionDB=nil
boot()
local starting=C.Balance()
local oldSkills={{164,5},{186,5},{356,1},{182,1}}
for _,old in ipairs(oldSkills) do
    for _,cap in ipairs(tiers) do
        local claim=old[1].."-"..cap
        assert(C.GrantCharacter("skill",claim,1,true))
        if old[2]==5 then assert(C.GrantCharacter("skill-supplement",claim,4,true)) end
    end
end
balance(starting+36,"historic receipts")
for _,old in ipairs(oldSkills) do trained[old[1]]=300 end
boot()
balance(starting+62,"top up deficient tiers independently, keep larger old grants")
MockDispatchEvent("SKILL_LINES_CHANGED")
boot()
balance(starting+62,"migrated grants settle once")

for _,old in ipairs(oldSkills) do trained[old[1]]=75 end
MockDispatchEvent("SKILL_LINES_CHANGED")
boot()
local added=0
for i,cap in ipairs(tiers) do
    for _,old in ipairs(oldSkills) do trained[old[1]]=cap end
    added=added+2*(crafting[i]+gathering[i])
    MockDispatchEvent("SKILL_LINES_CHANGED")
    boot()
    balance(starting+62+added,"retraining after migration, cap "..cap)
end
assert(added==54)
print("Twelve profession schedules, legacy grants, re-entry and retraining passed")
