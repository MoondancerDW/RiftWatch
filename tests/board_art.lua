-- Run from the project root in a fresh Lua 5.1 VM.
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local name=line:match("^([%w_]+%.lua)")
    if name then dofile("RiftWatch/"..name) end
end
AddonLoaded()

local R,I=RiftWatch,RiftWatch.Iso
local viewport=CreateFrame("Frame",nil,UIParent)
viewport:SetSize(640,360)
local hand=CreateFrame("Button",nil,viewport)
I.Build(viewport,0,0,function() end,function() end,function() end,hand)
local function visible(region) return region and region:IsShown() end
local function draw(s,p,u,selected)
    I.Draw(s,p,u,nil,false,selected,nil,nil,nil)
    return I.cells[p]
end

local lock=R.New(64,"sluice","normal")
local channels=lock.scenario.groups[3]
local p
for _,tile in ipairs(channels) do
    if lock.terrain[tile]~="water" and lock.terrain[tile]~="building" then p=tile; break end
end
assert(p)
local c=draw(lock,p)
assert(visible(c.floodTint) and c.floodTint.parent==c.ground.parent)
assert(c.ground.riftSlot<64 and c.floodTint.parent:GetFrameLevel()<c.scenery.parent:GetFrameLevel())
for dir=1,4 do
    local other=R.Step(p,dir)
    local internal=other and lock.scenario.sites[other]=="channel"
        and lock.terrain[other]~="water" and lock.terrain[other]~="building"
    assert((not not visible(c.floodEdges[dir]))==(not internal))
end
lock.terrain[p]="building"
c=draw(lock,p)
assert(not visible(c.floodTint),"a protected house must not be forecast to flood")
for _,edge in pairs(c.floodEdges) do assert(not visible(edge)) end
lock.terrain[p]="water"
assert(not visible(draw(lock,p).floodTint),"actual water should have no preview hatch")
lock.terrain[p]="ground"
lock.scenario.sites[p]=nil
assert(not visible(draw(lock,p).floodTint),"ended forecast should clear its covering textures")

local rising=R.New(30,"tide","normal")
rising.phase="player"
R.ScenarioStartTurn(rising)
local hazards=0
for tile=1,64 do
    local _,_,mark=R.ScenarioMarker(rising,tile)
    local drawn=draw(rising,tile)
    if mark=="water" and rising.terrain[tile]~="water" and rising.terrain[tile]~="building" then
        assert(visible(drawn.floodTint) and not visible(drawn.hazard))
        assert(drawn.floodTint.alpha==1,"imminent tide must stand out from a conditional flood")
        hazards=hazards+1
    else
        assert(not visible(drawn.floodTint))
    end
end
assert(hazards>0)

local mech=rising.units[1]
mech.pos=35
c=draw(rising,35,mech,true)
assert(visible(c.unitOutline) and c.unitOutline.riftSlot==149)
assert(c.unitOutline.parent==c.unit.parent and c.unitOutline.sub<c.unit.sub)
assert(c.hover.parent:GetFrameLevel()<c.unitOutline.parent:GetFrameLevel())
assert(not visible(draw(rising,35,mech,false).unitOutline))
mech.hp=0
assert(not visible(draw(rising,35,mech,true).unitOutline))

local support=R.New(3,"battery","normal")
p=assert(next(support.scenario.props))
c=draw(support,p,nil,true)
assert(visible(c.crewOutline) and c.crewOutline.riftSlot==153)
assert(c.crewOutline.parent==c.objective.parent and c.crewOutline.sub<c.objective.sub)
assert(not visible(draw(support,p,nil,false).crewOutline))

for _,kind in ipairs({"rewind","arrival"}) do
    local frame={event={kind=kind},before=support,after=support}
    I.Animate(frame,0.52)
    assert(I.scene.alpha<0.5)
    local showed
    for _,region in ipairs(Frames) do
        if region.riftSlot==154 and visible(region) then showed=region end
    end
    assert(showed and showed.parent.parent==viewport,"the sweep must stay within the tactical viewport")
    I.ClearAnimation()
    assert(not visible(showed) and I.scene.alpha==1)
end
print("Board art passed: flood boundaries, depth, mech/support silhouettes, and both sweep transitions.")
