-- Exercise the same camera, pointer and combat resolvers used by the live addon.
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file=line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/"..file) end
end
AddonLoaded()
local R,I=RiftWatch,RiftWatch.Iso
local s=R.New(110,"defense","heroic")
for i,p in ipairs({37,36,35}) do assert(R.Deploy(s,i,p)) end
assert(R.ConfirmDeployment(s))
SlashCmdList.RIFTWATCH("")
local function button(text)
    for _,f in ipairs(Frames) do
        if f.caption and f.caption.text==text and f.enabled then return f end
    end
    error("Missing button "..text)
end
local function hoverTile(p,dx,dy)
    local board=RiftWatchIsoInput
    local sx,sy,sw=MockBounds(I.scene,board)
    local x,y=I.Center(p)
    MockCursorAt(board,sx+(x+(dx or 0))*sw/640,sy+(y+(dy or 0))*sw/640)
end
local function roundTrip()
    for p=1,64 do
        local x,y=I.Center(p)
        assert(I.Pick(x,y)==p)
    end
end
button("Очерёдность ходов"):Click()
local enemy=s.units[6]
roundTrip()
-- An opaque part of the firefly above E4 lies on D3. Hover and click must agree.
assert(enemy.pos==29 and s.units[1].pos==37)
local ex,ey=I.Center(enemy.pos)
assert(I.Pick(ex+7,ey-42)==20)
button("Орудие"):Click()
hoverTile(enemy.pos,7,-42)
assert(I.hot==enemy.pos and I.cells[enemy.pos].focus:IsShown())
RiftWatchIsoInput:Click("LeftButton")
local aimed
for _,f in ipairs(Frames) do
    local text=f.caption and f.caption.text
    if text and text:find("Подтвердить удар",1,true) and text:find("E4",1,true) then aimed=true end
end
assert(aimed,"Click on the part over D3 should aim at E4")
button("Движение"):Click()
assert(I.PickVisible(ex-35,ey-42,I.Pick(ex-35,ey-42))~=enemy.pos)
hoverTile(enemy.pos)
assert(I.cells[enemy.pos].focus:IsShown())
button("Вид сверху"):Click()
assert(I.TopView() and not I.isoWorld:IsShown() and R.BoardView.frame:IsShown())
roundTrip()
local x,y=I.Center(1)
assert(not I.Pick(x-23,y) and not I.Pick(x,y-23))
hoverTile(enemy.pos)
assert(R.BoardView.cells[enemy.pos].focus:IsShown())
local row
for _,f in ipairs(Frames) do if f.entry and f.entry.id==enemy.id then row=f; break end end
assert(row and row.fill.rgba[1]==.28)
MockCursorAt(row,8,8)
assert(R.BoardView.cells[enemy.pos].focus:IsShown())
MockResetPointer()
assert(not R.BoardView.cells[enemy.pos].focus:IsShown())
button("Изометрия"):Click()
assert(not I.TopView() and I.isoWorld:IsShown())
roundTrip()
local hp=enemy.hp
hoverTile(enemy.pos,7,-42)
RiftWatchIsoInput:Click("LeftButton")
assert(s.units[1].acted and enemy.hp<hp,"Quick attack should hit the visible insect")
for _=1,50 do MockTick(.10) end

-- Hit against a house, direct shell, indirect artillery push and support splash.
for p=1,64 do s.terrain[p]="ground" end
s.buildings,s.mountains,s.scenario.props,s.smoke,s.fire={},{},{},{},{}
for _,u in ipairs(s.units) do u.pos=nil end
local house,unit=29,s.units[4]
s.terrain[house]="building"; s.buildings[house]=2
unit.pos,unit.hp=28,3
s.units[1].pos=27
s.units[1].acted=nil
local rng=s.rng
assert(R.PreviewBuildings(s,1,28)[house])
assert(s.buildings[house]==2 and s.losses==0 and s.rng==rng and unit.pos==28 and unit.hp==3)
unit.pos=nil
s.units[1].pos=nil
s.units[2].pos=25
assert(R.PreviewBuildings(s,2,26)[house])
unit.pos=28
s.units[3].pos=11
assert(R.PreviewBuildings(s,3,27)[house])
I.SetFocus(s,nil,{[house]=true})
assert(I.cells[house].focus:IsShown())
I.SetFocus(s,nil,nil)
assert(not I.cells[house].focus:IsShown())
s.scenarioId="battery"
s.scenario.props[26]={kind="gun",hp=2}
s.terrain[28],s.buildings[28]="building",2
local hits=R.PreviewSupportBuildings(s,26,28)
assert(hits and hits[house] and not s.scenario.lastSupport[26])
print("Projection, pointer, initiative linkage and building forecasts pass.")
