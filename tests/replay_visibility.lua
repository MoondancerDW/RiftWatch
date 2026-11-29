-- Live UI regression for units that would disappear or leave their HP behind.
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file=line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/"..file) end
end
AddonLoaded()

local R,I,B=RiftWatch,RiftWatch.Iso,RiftWatch.BoardView
local from,impact,dest=27,28,29
local observed
local animate=I.Animate
I.Animate=function(frame,t)
    animate(frame,t)
    if observed and t>.2 and t<.8 then observed(frame.event) end
end

local function click(caption)
    for _,button in ipairs(Frames) do
        local label=button.caption or button.title
        if label and label:GetText()==caption and button.enabled
            and button:IsShown() and button.scripts.OnClick then
            button:Click()
            return
        end
    end
    error("Missing button: "..caption)
end

local function tile(pos)
    local x,y=I.Center(pos)
    local left,top,width=MockBounds(I.scene,I.input)
    MockCursorAt(I.input,left+x*width/I.width,top+y*width/I.width)
    I.input:Click("LeftButton")
end

local function settle()
    for _=1,120 do
        if not I.ordersLocked then return end
        MockTick(.025)
    end
    error("Animation still holds the input")
end

local function start(top,water)
    local s=R.New(175,"defense","normal")
    s.phase,s.pod,s.units="player",nil,{}
    s.scenario.props,s.scenario.sites,s.scenario.hazards={},{},{}
    s.buildings,s.mountains,s.spawns,s.queued={},{},{},{}
    for p=1,64 do s.terrain[p]="ground" end
    for id,kind in ipairs({"combat","cannon","artillery"}) do
        R.AddUnit(s,kind,id==1 and from or 40+id,"mech")
    end
    local insect=R.AddUnit(s,"scorpion",impact,"enemy")
    if water then s.terrain[dest]="water" end
    s.units[1].hp=s.units[1].maxHp-1
    if RiftWatchWindow then RiftWatchWindow:Hide() end
    SlashCmdList.RIFTWATCH("")
    if I.TopView()~=top then click(top and "Вид сверху" or "Изометрия") end
    click(R.Names.combat)
    return s,insect
end

local function push()
    click("Орудие")
    tile(impact); tile(impact)
    settle()
end

do
    local s=start(false)
    local checked=false
    observed=function(e)
        if e.kind~="repair" then return end
        assert(I.cells[from].unit:IsShown(),"repair hid the machine")
        checked=true
    end
    click("Ремонт +1"); settle()
    assert(checked and s.units[1].hp==s.units[1].maxHp)
end

do
    local s,insect=start(true)
    local checked=false
    observed=function(e)
        if e.kind~="push" then return end
        local x,y=MockBounds(B.mover,B.frame)
        local lx,ly=MockBounds(B.moverLife,B.frame)
        assert(B.mover:IsShown() and B.moverLife:IsShown() and not B.cells[impact].life:IsShown())
        assert(math.abs(lx-x-2)<.01 and math.abs(ly-y-28)<.01)
        assert(B.moverLife:GetText()=="1/3")
        checked=true
    end
    push()
    assert(checked and insect.hp==1 and insect.pos==dest and R.UnitAt(s,dest)==insect)
    assert(B.cells[dest].art:IsShown() and B.cells[dest].life:GetText()=="1/3",
        "Surviving insect missing from destination: "..tostring(B.cells[dest].art:IsShown()).." / "..B.cells[dest].life:GetText())
    assert(not B.moverLife:IsShown(),"temporary HP remained after the push")
end

do
    local s,insect=start(true,true)
    local checked=false
    observed=function(e)
        if e.kind~="impact" or e.style~="drown" then return end
        local x,y=MockBounds(B.mover,B.frame)
        local dx,dy=B.Center(dest)
        assert(B.mover:IsShown() and B.mover.alpha>0 and B.mover.alpha<1)
        assert(math.abs(x+20-dx)<.01 and math.abs(y+20-dy)<.01)
        checked=true
    end
    push()
    assert(checked and insect.pos==dest and insect.hp==0 and not R.UnitAt(s,dest))
    assert(not B.mover:IsShown() and not B.moverLife:IsShown())
end

print("Repair visibility, moving HP and depiction of drowning pass through the real UI.")
