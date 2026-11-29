-- Run from the project root. A desktop harness may provide a real mouse click
-- at the given logical position inside RiftWatchWindow.
local mouseClick=...
if not mouseClick then
    dofile("tests/frame_mock.lua")
    for line in io.lines("RiftWatch/RiftWatch.toc") do
        local name=line:match("^([%w_]+%.lua)")
        if name then dofile("RiftWatch/"..name) end
    end
    AddonLoaded()
end
local R=RiftWatch

local counts={}
for _,spec in ipairs(R.Scenarios) do
    if not spec.requiresVictories then
        local count=0
        for seed=1,1000 do
            local s=R.New(seed,spec.id)
            if s.pod then
                count=count+1
                local p=s.pod.pos
                assert(s.pod.status=="incoming" and p and not s.deploy[p] and not R.UnitAt(s,p))
                assert(not R.ScenarioSolid(s,p) and s.scenario.sites[p]~="mine" and s.scenario.sites[p]~="rail")
            end
        end
        assert(count>=220 and count<=280,spec.id.." crystal frequency "..count)
        counts[#counts+1]=spec.id.."="..count
    end
end
print("Crystal assignment, each over seeds 1..1000: "..table.concat(counts,", "))

local function visible(f)
    while f do if not f.shown then return false end; f=f.parent end
    return true
end
local function findRegion(predicate)
    for _,f in ipairs(Frames) do if visible(f) and predicate(f) then return f end end
end
local function clickRegion(f,x,y)
    if mouseClick then
        local left,top=MockBounds(f,RiftWatchWindow)
        mouseClick(left+x,top+y)
    else
        MockCursorAt(f,x,y)
        if f.scripts.OnMouseDown then f.scripts.OnMouseDown(f,"LeftButton") end
        if f.scripts.OnMouseUp then f.scripts.OnMouseUp(f,"LeftButton") end
        f:Click()
    end
end
local function button(title)
    local f=assert(findRegion(function(b)
        return b.caption and b.caption.text and b.caption.text:sub(1,#title)==title and b.enabled
    end),title)
    clickRegion(f,f.w/2,f.h/2)
end
local function tile(p)
    local scene,input=R.Iso.scene,R.Iso.input
    local x,y,w=MockBounds(scene,input)
    local cx,cy=R.Iso.Center(p)
    clickRegion(input,x+cx*w/640,y+cy*w/640)
end
local function settle()
    for _=1,450 do
        if not R.Iso.ordersLocked then return end
        MockTick(.05)
    end
    error("Crystal replay did not release input")
end
local function notice()
    return findRegion(function(f)
        return f.text=="Кристалл взят!" and f.parent and f.parent.label==f and f.w>0 and f.h>0
    end)
end
local function checkDefense(n)
    assert(findRegion(function(f) return f.text and f.text:match("^Потери%s+0 / 3$") end))
    local text=assert(findRegion(function(f) return f.text=="Прочность строений "..n.."%" end))
    local color=text.color
    if n==35 then assert(color[3]>color[1] and color[2]>color[1],"enhanced defense color") end
end

-- Natural layout B4 on seed 3, adjacent to the deployed mech on B5. Give
-- the mech a wound before the turn so pickup and rollback have visible HP.
R.state=nil
local new = R.New
R.New = function(seed,id,difficulty) return new(seed,id,difficulty,1) end
SlashCmdList.RIFTWATCH("3")
R.New = new
local s=R.state
assert(s.pod and s.pod.pos==26 and s.pod.status=="incoming" and not R.Iso.cells[26].pod.shown)
for _,p in ipairs({34,54,53}) do tile(p) end
s.units[1].hp=1
button("Начать бой")
local crystal=R.Iso.cells[26].pod
assert(R.Iso.ordersLocked and s.pod.status=="field" and not crystal.shown)
MockTick(.08)
local airborne=assert(findRegion(function(f)
    return f.kind=="Texture" and f.riftSlot==104 and f~=crystal
end),"animated crystal is not drawn")
local _,y0=MockBounds(airborne,R.Iso.scene)
local _,ground=MockBounds(crystal,R.Iso.scene)
for _=1,7 do MockTick(.07) end
local _,y1=MockBounds(airborne,R.Iso.scene)
assert(ground-y0>80 and y1-y0>30,"crystal did not descend from above the board")
local buriedFrames={}
for _=1,13 do
    MockTick(.021)
    if airborne.shown and airborne.riftSlot and airborne.riftSlot>104 and airborne.riftSlot<=111 then
        buriedFrames[airborne.riftSlot]=true
    end
end
local depthChanges=0
for _ in pairs(buriedFrames) do depthChanges=depthChanges+1 end
assert(depthChanges>=3,"crystal did not progressively enter the soil after impact")
settle()
assert(crystal.shown and crystal.riftSlot==13)
checkDefense(20)
for _,instant in ipairs({false,true}) do
    if instant then button(">>") end
    tile(34); tile(26)
    assert(s.pod.status=="collected" and s.pod.collector==1 and s.units[1].hp==s.units[1].maxHp)
    for i=1,60 do if notice() then break end; MockTick(.025) end
    local label=assert(notice(),"missing floating pickup text")
    local x,y,w,h=MockBounds(label,R.Iso.scene)
    local cx,cy=R.Iso.Center(26)
    assert(math.abs(x+w/2-cx)<2 and cy-y-h/2>38,"pickup text not above collector")
    settle()
    checkDefense(35)
    for i=1,32 do MockTick(.05) end
    assert(not notice(),"pickup text stayed on screen")
    if instant then
        button("Вернуть начало хода"); button("Перемотать")
    else button("Отменить шаг") end
    settle()
    assert(s.units[1].pos==34 and s.units[1].hp==1 and s.pod.status=="field" and not s.pod.collector)
    assert(crystal.shown and not notice())
    checkDefense(20)
end
tile(34); button("Орудие"); tile(26)
assert(s.pod.status=="field" and crystal.shown,"weapon preview destroyed the crystal")
button("Подтвердить удар")
assert(s.pod.status=="destroyed" and not crystal.shown and not notice())
checkDefense(20)
print("Crystal UI passed: falling trajectory, pickup popup, defense 20 to 35 percent, unchanged loss limit, undo, rewind, and destruction.")
