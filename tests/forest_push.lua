-- Use the real action buttons, clock and two renderers. The observer samples
-- the textures the player actually sees after each animation update.
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local name=line:match("^([%w_]+%.lua)")
    if name then dofile("RiftWatch/"..name) end
end
AddonLoaded()
local R,I=RiftWatch,RiftWatch.Iso
local source,dest,control=28,29,3
local function clickButton(title)
    for _,b in ipairs(Frames) do
        local label=b.caption or b.title
        if label and label.text==title and b.enabled and b.scripts.OnClick then
            b:Click(); return
        end
    end
    error("Missing control "..title)
end
local function tile(p)
    local x,y=I.Center(p)
    local sx,sy,w=MockBounds(I.scene,I.input)
    MockCursorAt(I.input,sx+x*w/I.width,sy+y*w/I.width)
    I.input:Click("LeftButton")
end
local function sameUV(a,b)
    if not a or not a.uv then return false end
    for i=1,4 do if a.uv[i]~=b[i] then return false end end
    return true
end

local observe
local animate=I.Animate
I.Animate=function(frame,progress)
    animate(frame,progress)
    if observe then observe(frame,progress) end
end

local function tryAttack(top,id,hp,block,fast,winter,specimen)
    local s=R.New(175,specimen and "specimen" or winter and "mines" or "defense","normal")
    s.phase,s.pod,s.units="player",nil,{}
    s.scenario.props,s.scenario.sites,s.scenario.hazards={},{},{}
    s.buildings,s.mountains,s.spawns,s.queued={},{},{},{}
    for p=1,64 do s.terrain[p]="ground" end
    for i,kind in ipairs({"combat","cannon","artillery"}) do
        R.AddUnit(s,kind,i==id and ({27,25,11})[id] or 40+i,"mech")
    end
    s.terrain[source],s.terrain[control]="forest","forest"
    if block then s.terrain[dest],s.mountains[dest]="mountain",2 end
    local bug
    if hp then
        bug=R.AddUnit(s,"scorpion",source,"enemy")
        bug.hp=hp
        if specimen then s.scenario.specimenId=bug.id end
    end
    if RiftWatchWindow then RiftWatchWindow:Hide() end
    SlashCmdList.RIFTWATCH("")
    if top~=I.TopView() then clickButton(top and "Вид сверху" or "Изометрия") end
    clickButton(R.Names[s.units[id].kind])
    clickButton("Орудие")
    local expectedBug=top and bug and {unpack(R.BoardView.cells[source].art.uv)}
    local expectedForest=top and {unpack(R.BoardView.cells[control].art.uv)}
    local forestSlot=I.TerrainSprite(s,source)
    local beats={}
    observe=function(frame,t)
        if t<=0 or t>=1 then return end
        local kind=frame.event.kind
        beats[kind]=true
        if top and kind=="push" then
            local mover=R.BoardView.mover
            assert(mover:IsShown() and sameUV(mover,expectedBug),"push moved scenery instead of the insect")
            local c=R.BoardView.cells[source]
            local tree=(c.art:IsShown() and sameUV(c.art,expectedForest)) or
                (c.underlay and c.underlay:IsShown() and sameUV(c.underlay,expectedForest))
            assert(tree,"the forest disappeared behind the departing insect")
        elseif not top and (kind=="push" or kind=="impact" or kind=="collision") then
            local tree=I.cells[source].scenery
            local ox,oy=MockBounds(tree,I.scene)
            local deadSpecimen=specimen and kind=="impact" and frame.event.id==bug.id and not R.UnitAt(frame.before,source)
            local actorVisible=false
            for _,f in ipairs(Frames) do
                if f.riftSlot==forestSlot and f:IsShown() and f~=I.cells[control].scenery then
                    local x,y=MockBounds(f,I.scene)
                    assert(math.abs(x-ox)<0.01 and math.abs(y-oy)<0.01,"isometric forest moved off its anchor")
                end
                if deadSpecimen and f.riftSlot==21 and f:IsShown() then actorVisible=true end
            end
            if deadSpecimen then
                assert(actorVisible,"the lethal hit lost its insect after the intervening acid impacts")
                beats.specimen=true
            end
        end
    end
    R.Replay.SetFast(fast)
    local aim=id==3 and 27 or source
    tile(aim); tile(aim)
    for _=1,100 do if not I.ordersLocked then break end; MockTick(.035) end
    observe=nil
    assert(not I.ordersLocked and s.units[id].acted)
    if fast then assert(not next(beats))
    elseif bug then assert(beats[block and "collision" or "push"])
    else assert(beats.impact) end
    if specimen then assert(s.scenario.specimenDetonated and beats.specimen) end
    if bug then assert(bug.pos==(block and source or dest)) end
    if id==3 then assert(s.terrain[source]=="forest" and not s.fire[source])
    else assert(s.terrain[source]=="ground" and s.fire[source]) end
    assert(not s.fire[dest] and s.terrain[dest]==(block and "mountain" or "ground"))
    assert(s.terrain[control]=="forest" and not s.fire[control])
    R.Replay.SetFast(false)
end
for _,top in ipairs({true,false}) do
    tryAttack(top,1,2,false,false,false)  -- lethal punch in summer forest
    tryAttack(top,1,3,false,false,true)   -- surviving insect in winter forest
    tryAttack(top,2,1,false,false,true)   -- lethal shell
    tryAttack(top,2,3,false,false,false)  -- nonlethal shell
    tryAttack(top,3,1,false,false,false)  -- adjacent artillery push with no forest damage
    tryAttack(top,1,3,true,false,false)   -- mountain blocks the push
    tryAttack(top,1,nil,false,false,true) -- direct punch into an empty forest
    tryAttack(top,1,2,false,true,false)   -- instant result
end
tryAttack(false,1,2,false,false,false,true)
print("Forest anchors and live UI knockback pass in both projections.")
