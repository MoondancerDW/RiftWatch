-- Resolve collateral using the normal weapons and verify which cells get red outlines.
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file=line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/"..file) end
end
AddonLoaded()
local R,I=RiftWatch,RiftWatch.Iso
local s=assert(R.New(540,"defense","normal"))
local placed=0
for p=1,64 do
    if placed<3 and s.deploy[p] and R.Deploy(s,placed+1,p) then placed=placed+1 end
end
assert(R.ConfirmDeployment(s))
SlashCmdList.RIFTWATCH("")
for _,u in ipairs(s.units) do u.pos=nil end
for p=1,64 do s.terrain[p]="ground" end
s.buildings,s.mountains,s.fire,s.smoke,s.scenario.props={},{},{},{},{}
s.units[2].pos=25
local function house(p)
    s.terrain[p],s.buildings[p]="building",2
end
local function cells(hits,...)
    local expected={}
    for _,p in ipairs({...}) do expected[p]=true end
    for p=1,64 do assert((hits[p] or false)==(expected[p] or false),"unexpected risk at "..p) end
end
local function prop(kind,hp) return {kind=kind,hp=hp,maxHp=hp} end
local z=s.scenario
house(29)
local rng=s.rng
for _,pct in ipairs({0,20,35}) do
    s.gridDefense=pct
    cells(R.PreviewBuildings(s,2,26),29)
    assert(s.rng==rng and s.buildings[29]==2 and not s.units[2].acted)
end
s.gridDefense=100
cells(R.PreviewBuildings(s,2,26))
s.gridDefense=20
local insect=s.units[4]
insect.kind,insect.hp,insect.pos,insect.intent="scorpion",2,28,{dir=2}
for _,top in ipairs({false,true}) do
    I.SetTopView(top)
    local view=top and R.BoardView.cells or I.cells
    I.SetFocus(s,insect.id,{})
    assert(view[28].focus:IsShown() and not (view[29].focus and view[29].focus:IsShown()))
    I.SetFocus(s,insect.id,{[29]=true})
    assert(view[29].focus:IsShown() and view[29].focus.vertex[1]==1)
end
insect.pos=nil
-- The second support shell is possible when the first can be resisted;
-- at the last loss it is unreachable when the first hit cannot be resisted.
s.scenarioId="battery"
z.props[26]=prop("gun",2)
house(28)
s.losses=s.maxLosses-1
for _,pct in ipairs({20,35}) do
    s.gridDefense=pct
    cells(R.PreviewSupportBuildings(s,26,28),28,29)
end
s.gridDefense=0
cells(R.PreviewSupportBuildings(s,26,28),28)
s.gridDefense=100
cells(R.PreviewSupportBuildings(s,26,28))
assert(s.phase=="player" and not z.lastSupport[26] and s.buildings[28]==2 and s.rng==rng)
-- The complete train takes damage as one unit. Both exposed halves warn.
s.losses,s.gridDefense=0,20
s.terrain[28],s.buildings[28],s.terrain[29],s.buildings[29]="ground",nil,"ground",nil
s.scenarioId,z.cart,z.wagon,z.stopped="convoy",28,29,nil
z.props={[28]=prop("engine",2),[29]=prop("wagon",2)}
cells(R.PreviewBuildings(s,2,26),28,29)
z.stopped,z.props[28].hp,z.props[29].hp=true,1,1
cells(R.PreviewBuildings(s,2,26),28,29)
assert(z.props[28].hp==1 and z.props[29].hp==1)
-- A pushed support gun only warns at its old tile if it actually loses HP.
s.scenarioId="battery"
z.props={[28]=prop("gun",2)}
s.units[3].pos=11
cells(R.PreviewBuildings(s,3,27))
house(29)
cells(R.PreviewBuildings(s,3,27),28,29)
assert(z.props[28].hp==2 and s.buildings[29]==2 and s.rng==rng)
s.terrain[29],s.buildings[29]="ground",nil
-- Flooding caused by the dam's destruction kills an explosive specimen, which hits the village.
s.scenarioId,z.damLeft,z.damRight,z.damHP="sluice",28,29,2
z.props={[28]=prop("dam",2),[29]=prop("dam",2)}
z.groups={{28},{29},{28,29,36,37,44,45}}
cells(R.PreviewBuildings(s,2,26),28,29)
z.damHP,z.props[28].hp,z.props[29].hp=1,1,1
insect.pos,z.specimenId=36,insect.id
house(35)
cells(R.PreviewBuildings(s,2,26),28,29,35)
assert(not z.specimenDetonated and s.terrain[36]=="ground" and insect.hp==2 and z.damHP==1)
-- A friendly under a support reticle is a selection click, so it must not
-- warn for the house behind it. An actual enemy in that cell does warn.
local field=assert(R.New(540,"battery","normal"))
placed=0
for p=1,64 do if placed<3 and field.deploy[p] and R.Deploy(field,placed+1,p) then placed=placed+1 end end
assert(R.ConfirmDeployment(field))
for _,u in ipairs(field.units) do u.pos=nil end
for p=1,64 do field.terrain[p]="ground" end
field.buildings,field.mountains,field.fire,field.smoke={[29]=2},{},{},{}
field.terrain[29]="building"
field.scenario.props={[26]=prop("gun",2)}
field.units[1].pos,field.units[2].pos,field.units[3].pos=28,33,35
if RiftWatchWindow:IsShown() then SlashCmdList.RIFTWATCH("") end
SlashCmdList.RIFTWATCH("")
local function hover(p)
    local x,y=I.Center(p)
    local sx,sy,w=MockBounds(I.scene,I.input)
    MockCursorAt(I.input,sx+x*w/640,sy+y*w/640)
end
hover(26); I.input:Click("LeftButton")
for _,f in ipairs(Frames) do
    if f.caption and f.caption.text=="Орудие" and f.enabled then f:Click(); break end
end
hover(28)
assert(not R.BoardView.cells[29].focus:IsShown() and field.scenario.shots==0)
field.units[1].pos,field.units[4].pos=43,28
hover(27); hover(28)
assert(R.BoardView.cells[29].focus:IsShown() and field.scenario.shots==0)
print("Collateral forecasts, mobile/linked structures and distinct enemy intent overlays pass.")
