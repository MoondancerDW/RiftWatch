local R = RiftWatch
local I = {width=640, height=320, cells={}}
R.Iso = I

local HALF_W, HALF_H = 40, 20
local FILE = "Interface\\AddOns\\RiftWatch\\Art\\Iso"
local SCENARIO_ART = "Interface\\AddOns\\RiftWatch\\Art\\Scenarios"
local UNIT_ART = "Interface\\AddOns\\RiftWatch\\Art\\Units"
local MACHINE_ART = "Interface\\AddOns\\RiftWatch\\Art\\MachineMotion"
local SKIN_ART = {
    winter="Interface\\AddOns\\RiftWatch\\Art\\MachineWinter",
    obsidian="Interface\\AddOns\\RiftWatch\\Art\\MachineOnyx",
}
local FIELD_ART = "Interface\\AddOns\\RiftWatch\\Art\\Fieldwork"
local SNOW_ART = "Interface\\AddOns\\RiftWatch\\Art\\Winter"
local WOOD_ART = "Interface\\AddOns\\RiftWatch\\Art\\Woodland"
local EXPEDITION_ART = "Interface\\AddOns\\RiftWatch\\Art\\Expedition"
local HOMES_ART = "Interface\\AddOns\\RiftWatch\\Art\\SummerHomes"
local FINALE_ART = "Interface\\AddOns\\RiftWatch\\Art\\Finale"
local SHORE_ART = "Interface\\AddOns\\RiftWatch\\Art\\Shore"
local FX_FILE = "Interface\\AddOns\\RiftWatch\\Art\\ArenaFX"
local COMBAT_FX = "Interface\\AddOns\\RiftWatch\\Art\\CombatFX"
local BOARD_OVERLAYS = "Interface\\AddOns\\RiftWatch\\Art\\BoardOverlays"
local CELL_SCALE = 80/96
local mint, gold = {0.30, 0.98, 0.80}, {1, 0.81, 0.36}
local coral, white = {1, 0.47, 0.32}, {1, 0.99, 0.84}
local selectionColor = {0.98, 0.94, 0.79}
local floodColor = {0.48, 0.84, 1}
local dangerRed = {1, 0.23, 0.29}
-- MachineMotion is eight columns of 128-pixel cells; each attack uses four consecutive poses.
local motion = {combat=160, cannon=164, artillery=168, boulder=172, hook=176, judo=180}
local rockSlot, hookSlot = 184, 191
local sprite = {combat=16, cannon=17, artillery=18, firefly=19, hornet=20, scorpion=21, psion=22,
    boss=128, boulder=motion.boulder, hook=motion.hook, judo=motion.judo, boulderRock=rockSlot}
local outlines = {combat=149, cannon=150, artillery=151, guard=152, gun=153, boulder=185, hook=186, judo=187}
local machineIcons = {[172]=188,[176]=189,[180]=190}
local machineOutlines = {[172]=185,[176]=186,[180]=187}
local machineIndex = {[16]=0,[17]=1,[18]=2,[172]=3,[176]=4,[180]=5}
-- A fixed square crop for each four-pose set in the square projection.
local motionThumbs = {combat={3,0,122}, cannon={30,39,70}, artillery={34,49,58},
    boulder={21,17,86}, hook={27,38,77}, judo={9,0,110}}
-- Square regions enclosing the live idle sprites, including translucent edges.
local previewCrops = {combat={6,0,115}, cannon={31,40,65}, artillery={40,57,48},
    boulder={22,21,84}, hook={32,37,74}, judo={10,12,100}}
local scenarioArt={convoy=54,trainEast=54,trainWest=55,wagonEast=56,wagonWest=57,rail=58,
    beacon=49,silo=99,turret=50,guard=50,gun=51,mine=52,dam=53,water=38,strike=39,specimen=43,hall=129,hallRuins=130}
local function winter(s)
    local map=R.ScenarioById[s.scenarioId]
    return map and map.winter
end
local bases = {water=3, ice=4, chasm=6, sand=7}
local hoverChanged
local stage
local zooms={0.75,1,1.25,1.5,1.75,2,2.5}
local camera={index=2,zoom=1,x=6,y=70}
local function clamp(v,low,high) return math.max(low,math.min(high,v)) end

-- Coordinates are measured from the top-left of the board in WoW UI units.
-- At a shared edge the nearer tile wins. The outer diamond includes its rim.
function I.Center(p)
    if not p or p<1 or p>64 or p~=math.floor(p) then return end
    if I.isTop then return R.BoardView.Center(p) end
    local col, row = (p-1)%8, math.floor((p-1)/8)
    return 320+(col-row)*HALF_W, (col+row+1)*HALF_H
end

function I.Pick(x,y)
    if not x or not y then return end
    if I.isTop then return R.BoardView.Pick(x,y) end
    local difference, sum = (x-320)/HALF_W, y/HALF_H
    local col, row = (sum+difference)/2, (sum-difference)/2
    if col<0 or col>8 or row<0 or row>8 then return end
    return 1+math.min(7,math.floor(col))+8*math.min(7,math.floor(row))
end

local function cursor(b)
    local mouseX, mouseY = GetCursorPosition()
    local left, top, scale = b:GetLeft(), b:GetTop(), b:GetEffectiveScale()
    if left and top and scale>0 then return mouseX/scale-left,top-mouseY/scale end
end

local function tileUnderCursor(b)
    local x,y=cursor(b)
    if x and x>=0 and y>=0 and x<=b:GetWidth() and y<=b:GetHeight() then
        local boardX,boardY=(x-camera.x)/camera.zoom,(y-camera.y)/camera.zoom
        local p=I.Pick(boardX,boardY)
        if not I.isTop and I.actorPicking then return I.PickVisible(boardX,boardY,p) end
        return p
    end
end

local function changeHover(p)
    if I.ordersLocked then p=nil end
    if p==I.hot then return end
    local cells=I.isTop and R.BoardView.cells or I.cells
    if I.hot then cells[I.hot].hover:Hide() end
    I.hot=p
    if p then cells[p].hover:Show() end
    hoverChanged(p,I.input)
end

function I.Release()
    if I.input then
        camera.drag=nil
        I.input:SetScript("OnUpdate",nil)
        changeHover(nil)
    end
end

function I.LockOrders(locked)
    I.ordersLocked=locked
    if locked then changeHover(nil)
    elseif camera.overBoard and not camera.hand and not camera.drag then changeHover(tileUnderCursor(I.input)) end
end

local function placeCamera(x,y)
    local w,h=I.input:GetWidth(),I.input:GetHeight()
    local sw,sh=I.width*camera.zoom,I.height*camera.zoom
    local keepX,keepY=math.min(w,sw)*0.65,math.min(h,sh)*0.65
    camera.x,camera.y=clamp(x,keepX-sw,w-keepX),clamp(y,keepY-sh,h-keepY)
    I.scene:ClearAllPoints()
    I.scene:SetScale(camera.zoom)
    I.scene:SetPoint("TOPLEFT",I.viewport,"TOPLEFT",(camera.x+(camera.effectX or 0))/camera.zoom,-(camera.y+(camera.effectY or 0))/camera.zoom)
    if camera.changed then camera.changed(camera.zoom,camera.index>1,camera.index<#zooms,camera.hand) end
end

function I.Zoom(direction,x,y)
    local index=clamp(camera.index+direction,1,#zooms)
    if index==camera.index then return end
    x,y=x or I.input:GetWidth()/2,y or I.input:GetHeight()/2
    local ratio=zooms[index]/camera.zoom
    camera.index,camera.zoom=index,zooms[index]
    placeCamera(x-(x-camera.x)*ratio,y-(y-camera.y)*ratio)
    if camera.overBoard and not camera.drag and not camera.hand and I.input:IsEnabled() then changeHover(tileUnderCursor(I.input)) end
end

function I.ResetCamera()
    camera.index,camera.zoom=2,1
    camera.drag,camera.hand=nil,false
    placeCamera(camera.homeX,I.isTop and 16 or camera.homeY)
    if camera.overBoard and I.input:IsEnabled() then changeHover(tileUnderCursor(I.input)) end
end

local function dragCamera()
    local d=camera.drag
    local x,y=cursor(I.input)
    if not d or not x then return end
    local dx,dy=x-d.x,y-d.y
    if dx*dx+dy*dy<16 and not d.moved then return end
    if dx==d.dx and dy==d.dy then return end
    d.dx,d.dy=dx,dy
    d.moved=true
    d.owner.riftDragged=true
    camera.blockClick=d.which
    placeCamera(d.originX+dx,d.originY+dy)
end

local function finishDrag(owner,which)
    local d=camera.drag
    if not d or owner~=d.owner or which~=d.which then return end
    dragCamera()
    camera.drag=nil
    if not camera.overBoard or not I.input:IsMouseOver() or not I.input:IsEnabled() then I.Release()
    elseif not camera.hand then changeHover(tileUnderCursor(I.input)) end
end

local function updatePointer(b)
    local d=camera.drag
    if d then
        if IsMouseButtonDown and not IsMouseButtonDown(d.which) then
            finishDrag(d.owner,d.which)
        else dragCamera() end
    elseif not camera.hand and b:IsEnabled() then changeHover(tileUnderCursor(b)) end
end

local function startDrag(owner,which)
    if not I.input:IsEnabled() or camera.drag then return end
    local x,y=cursor(I.input)
    if not x then return end
    changeHover(nil)
    GameTooltip:Hide()
    owner.riftDragged=false
    camera.drag={owner=owner,which=which,x=x,y=y,originX=camera.x,originY=camera.y}
    I.input:SetScript("OnUpdate",updatePointer)
end

local function textureSlot(n)
    if n>=160 then return MACHINE_ART,n-160,8,4 end
    if n>=144 then return BOARD_OVERLAYS,n-144,4,4 end
    if n>=128 then return FINALE_ART,n-128,4,4 end
    if n==13 then return EXPEDITION_ART,0,4,4 end
    if n==14 then return EXPEDITION_ART,1,4,4 end
    if n>=112 then return HOMES_ART,n-112,4,4 end
    if n>=96 then return EXPEDITION_ART,n-96,4,4 end
    if n>=80 then return WOOD_ART,n-80,4,4 end
    if n>=64 then return SNOW_ART,n-64,4,4 end
    if n>=48 then return FIELD_ART,n-48,4,4 end
    if n>=32 then return SCENARIO_ART,n-32,4,4 end
    if n==26 then return FIELD_ART,0,4,4 end
    if n>=16 and n<=22 then return UNIT_ART,n-16,4,4 end
    return FILE,n,8,4
end

local function setArtSource(t,source)
    if t.riftSource~=source then
        t:SetTexture(source,"CLAMP","CLAMP","NEAREST")
        t.riftSource=source
    end
end

local function setArtCell(t,source,index,columns,rows,mirrored)
    setArtSource(t,source)
    local col,row=index%columns,math.floor(index/columns)
    local left,right=col/columns,(col+1)/columns
    if mirrored then left,right=right,left end
    t:SetTexCoord(left,right,row/rows,(row+1)/rows)
end

local function artSlot(n,skin)
    local art=SKIN_ART[skin]
    if art then
        local index=(n>=16 and n<=18 and 24+machineIndex[n]) or (n>=160 and n<184 and n-160)
        if index then return art,index,8,4 end
    end
    return textureSlot(n)
end

local function coords(t,n,mirrored,skin)
    local source,index,columns,rows=artSlot(n,skin)
    setArtCell(t,source,index,columns,rows,mirrored)
end

function I.UnitModel(unit)
    if not unit then return end
    if unit.team=="mech" and unit.hp<=0 then return 23 end
    if unit.team=="obstacle" and unit.hp<=0 then return end
    return sprite[unit.kind]
end

local function setArtCrop(t,source,index,columns,rows,box,mirrored)
    local x=(index%columns)*128+box[1]
    local y=math.floor(index/columns)*128+box[2]
    local w,h=columns*128,rows*128
    local left,right=x/w,(x+box[3])/w
    if mirrored then left,right=right,left end
    setArtSource(t,source)
    t:SetTexCoord(left,right,y/h,(y+box[3])/h)
end

local function motionThumbnail(t,source,kind,slot,mirrored)
    setArtCrop(t,source,slot-160,8,4,motionThumbs[kind],mirrored)
end

function I.SetMachinePreview(t,kind,skin)
    local box=previewCrops[kind]
    if not box then return false end
    local source,index,columns,rows=artSlot(sprite[kind],skin)
    setArtCrop(t,source,index,columns,rows,box)
    return true
end

-- Square-view regions also use the existing Focus atlas. Mark when a region
-- switches source so it can safely return to Focus on the next board draw.
function I.ProjectMachine(t,slot,edge,mirrored,skin)
    if not slot then return false end
    local art=SKIN_ART[skin]
    local index=not edge and art and machineIndex[slot]
    if index then
        -- Six 64-pixel square-board icons occupy the last two atlas cells.
        local x=12+math.floor(index/4)*2+index%2
        local y=6+math.floor((index%4)/2)
        setArtCell(t,art,y*16+x,16,8,mirrored)
        return true
    end
    if slot<160 then return false end
    local model=edge and machineOutlines[slot] or (not edge and machineIcons[slot])
    coords(t,model or slot,mirrored)
    return true
end

function I.AttackThumbnail(t,kind,slot,mirrored,skin)
    motionThumbnail(t,SKIN_ART[skin] or MACHINE_ART,kind,slot,mirrored)
    t:SetVertexColor(1,1,1)
    t:Show()
end

function I.AttackPose(kind,t,contact)
    local base=motion[kind]
    if not base then return end
    local pose=t<0.035 and 0 or t<contact and 1 or t<contact+0.20 and 2 or t<0.95 and 3 or 0
    return base+pose
end

function I.SetMachineIcon(t,kind,skin)
    if not motion[kind] then return false end
    local slot=sprite[kind]
    local art=SKIN_ART[skin]
    if art then
        if slot<160 then setArtCell(t,art,27+machineIndex[slot],8,4)
        else motionThumbnail(t,art,kind,slot) end
    elseif not I.ProjectMachine(t,slot) then
        setArtCell(t,UNIT_ART,slot-16+8,4,4)
    end
    return true
end

-- Crop the board art around its subject for the roster and map legend.
function I.Icon(parent,x,y,w,h,kind,skin)
    local t=parent:CreateTexture(nil,"ARTWORK")
    t:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y); t:SetSize(w,h)
    local unit=sprite[kind]
    if kind=="boss" then
        coords(t,131)
    elseif I.SetMachineIcon(t,kind,skin) or unit and I.ProjectMachine(t,unit) then
        return t
    elseif unit then
        setArtCell(t,UNIT_ART,unit-16+8,4,4)
    else
        t:SetTexture(FIELD_ART,"CLAMP","CLAMP","NEAREST")
        t:SetTexCoord(21/512,107/512,68/512,111/512)
    end
    return t
end

local function atlas(parent,x,y,layer,sub,scale)
    local t=parent:CreateTexture(nil,layer,nil,sub)
    scale = scale or CELL_SCALE
    t:SetSize(128*scale,128*scale)
    t:SetPoint("TOPLEFT",parent,"TOPLEFT",x-64*scale,-(y-90*scale))
    t:SetTexture(FILE,"CLAMP","CLAMP","NEAREST")
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
    return t
end

local function frameBand(scene, level)
    local f=CreateFrame("Frame",nil,scene)
    f:SetAllPoints(scene)
    f:SetFrameLevel(level)
    f:EnableMouse(false)
    return f
end

local function badge(f,x,y,w,color)
    local h=13
    local bg=f:CreateTexture(nil,"ARTWORK",nil,7)
    bg:SetPoint("TOPLEFT",f,"TOPLEFT",x,-y); bg:SetSize(w,h)
    bg:SetColorTexture(0.045,0.075,0.085,0.93)
    local text=f:CreateFontString(nil,"OVERLAY","GameFontNormal")
    local path=text:GetFont()
    if path then text:SetFont(path,10,"OUTLINE") end
    text:SetPoint("TOPLEFT",f,"TOPLEFT",x,-y)
    text:SetSize(w,h); text:SetJustifyH("CENTER"); text:SetJustifyV("MIDDLE")
    text:SetTextColor(color[1],color[2],color[3])
    return {bg=bg, label=text, parent=f}
end

local function setBadge(b,txt,color)
    if txt then
        b.bg:Show(); b.label:SetText(R.DisplayText(txt))
        if color then b.label:SetTextColor(color[1],color[2],color[3]) end
        b.label:Show()
    else b.bg:Hide(); b.label:Hide() end
end

local function extraSegment(bar)
    local region=bar.parent:CreateTexture(nil,"OVERLAY",nil,0)
    bar.segments[#bar.segments+1]=region
    return region
end

local function healthBar(f,x,y)
    local bg=f:CreateTexture(nil,"ARTWORK",nil,6)
    bg:SetPoint("TOP",f,"TOPLEFT",x,-y)
    bg:SetSize(21,6); bg:SetColorTexture(0.045,0.075,0.085,0.93)
    local bar={bg=bg, parent=f, segments={}}
    for i=1,4 do
        local segment=extraSegment(bar)
        segment:SetPoint("TOPLEFT",bg,"TOPLEFT",1+(i-1)*5,-1)
        segment:SetSize(4,4)
    end
    return bar
end

local emptyHealth={0.23,0.29,0.30}
local function setHealth(bar,u)
    local count=u and u.maxHp or 0
    if count>0 then
        while #bar.segments<count do extraSegment(bar) end
        local width=count<=4 and 4 or 2
        if count~=bar.capacity then
            bar.capacity=count
            for i=1,count do
                local part=bar.segments[i]
                part:SetSize(width,4); part:ClearAllPoints()
                part:SetPoint("TOPLEFT",bar.bg,"TOPLEFT",1+(i-1)*(width+1),-1)
            end
        end
        bar.bg:SetWidth((width+1)*count+1); bar.bg:Show()
    else bar.bg:Hide() end
    for i,segment in ipairs(bar.segments) do
        if i<=count then
            local color=i<=u.hp and (u.team=="mech" and mint or coral) or emptyHealth
            segment:SetColorTexture(color[1],color[2],color[3],1)
            segment:Show()
        else segment:Hide() end
    end
end

local function apply(t,n,rgb,alpha,mirrored,skin)
    if n==nil then t:Hide(); return end
    if t.riftSlot~=n or t.riftMirrored~=mirrored or t.riftSkin~=skin then
        coords(t,n,mirrored,skin)
        t.riftSlot,t.riftMirrored,t.riftSkin=n,mirrored,skin
    end
    if rgb then t:SetVertexColor(rgb[1],rgb[2],rgb[3]) else t:SetVertexColor(1,1,1) end
    t.riftAlpha=alpha or 1
    t:SetAlpha(t.riftAlpha); t:Show()
end

local function combatCell(texture,index)
    if texture.combatIndex==index then return end
    texture:SetTexture(COMBAT_FX,"CLAMP","CLAMP","NEAREST")
    local x,y=index%4/4,math.floor(index/4)/8
    texture:SetTexCoord(x,x+0.25,y,y+0.125)
    texture.combatIndex=index
end

local function newCell(p,base,world,hud)
    local x,y=I.Center(p)
    local c={floor=base,world=world,shore={},floodEdges={}}
    c.ground=atlas(base,x,y,"BACKGROUND",0)
    c.track=atlas(base,x,y,"BORDER",1)
    c.fill=atlas(base,x,y,"ARTWORK",0)
    c.emerge=atlas(base,x,y,"ARTWORK",1)
    c.range=atlas(base,x,y,"ARTWORK",2)
    c.selection=atlas(base,x,y,"ARTWORK",3)
    c.hazard=atlas(base,x,y,"ARTWORK",5)
    c.scenery=atlas(world,x,y,"ARTWORK",0)
    c.crewOutline=atlas(world,x,y,"ARTWORK",1)
    c.objective=atlas(world,x,y,"ARTWORK",2)
    c.unitMark=atlas(hud,x+17,y-22,"ARTWORK",2,CELL_SCALE*0.53)
    c.pod=atlas(world,x-7,y+3,"ARTWORK",2,CELL_SCALE*0.85)
    c.unitOutline=atlas(world,x,y,"ARTWORK",3)
    c.unit=atlas(world,x,y,"ARTWORK",4)
    c.status=atlas(world,x+6,y+1,"ARTWORK",5,CELL_SCALE*0.77)
    c.blaze=atlas(world,x+8,y-6,"ARTWORK",6,CELL_SCALE*0.94)
    c.blaze:Hide()
    c.web=world:CreateTexture(nil,"ARTWORK",nil,7)
    c.web:SetPoint("BOTTOM",world,"TOPLEFT",x,-(y+8))
    c.web:Hide()
    c.threat=atlas(base,x,y,"ARTWORK",4)
    c.arrow=atlas(hud,x,y,"ARTWORK",4)
    c.hover=atlas(base,x,y,"ARTWORK",6)
    apply(c.hover,25,white,0.97); c.hover:Hide()
    c.rank=badge(hud,x-30,y-29,16,coral)
    c.silk=badge(hud,x+18,y-29,31,{0.93,0.85,0.62})
    c.hp=healthBar(hud,x,y+10)
    c.incoming=badge(hud,x-28,y+4,20,coral)
    return c
end

local function animationStage(scene,level,viewport)
    local actorLayer=frameBand(scene,level+18)
    local trailerLayer=frameBand(scene,level+18)
    local front=frameBand(scene,level+50)
    local actor=atlas(actorLayer,0,0,"ARTWORK",2)
    local trailer=atlas(trailerLayer,0,0,"ARTWORK",2)
    local focus=atlas(front,0,0,"ARTWORK",0)
    local ammo=atlas(front,0,0,"ARTWORK",4)
    ammo:Hide()
    local transition=frameBand(viewport,level+50)
    local sweep=transition:CreateTexture(nil,"OVERLAY")
    sweep:Hide()
    local groundLayer=frameBand(scene,level+16)
    local ground=atlas(groundLayer,0,0,"ARTWORK",1)
    ground:Hide()
    local burning=atlas(actorLayer,0,0,"ARTWORK",3,CELL_SCALE*0.77)
    local bar=healthBar(front,0,0)
    local order=badge(front,0,0,16,coral)
    actor:Hide(); burning:Hide(); focus:Hide(); trailer:Hide()
    setHealth(bar,nil)
    setBadge(order,nil)
    local particles={}
    for i=1,10 do
        local t=front:CreateTexture(nil,"ARTWORK",nil,2)
        t:SetTexture(FX_FILE,"CLAMP","CLAMP","NEAREST")
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
        t:Hide()
        particles[i]=t
    end
    local jets={}
    for i=1,4 do jets[i]=front:CreateTexture(nil,"ARTWORK",nil,1); jets[i]:Hide() end
    return {jets=jets,ground=ground,groundLayer=groundLayer,actor=actor,burning=burning,actorLayer=actorLayer,trailer=trailer,trailerLayer=trailerLayer,
        focus=focus,ammo=ammo,bar=bar,order=order,front=front,level=level,particles=particles,used=0,previous=0,
        sweep=sweep,transition=transition,threads={},threadCount=0,oldThreadCount=0,hidden={}}
end

function I.Build(viewport,x,y,onHover,onClick,onCamera,handButton)
    I.viewport=viewport
    local scene=CreateFrame("Frame",nil,viewport)
    I.scene=scene
    scene:SetSize(I.width,I.height)
    scene:SetPoint("TOPLEFT",viewport,"TOPLEFT",x,-y)
    scene:EnableMouse(false)
    local level=scene:GetFrameLevel()
    local isoWorld=frameBand(scene,level)
    I.isoWorld=isoWorld
    local floorBands, worldBands={},{}
    -- Paint the entire floor first. Upright figures sort back-to-front across
    -- the board so the trees in front can properly overlap units behind them.
    for depth=0,14 do
        floorBands[depth]=frameBand(isoWorld,level+depth+1)
        worldBands[depth]=frameBand(isoWorld,level+depth*2+17)
    end
    local hud=frameBand(isoWorld,level+49)
    for p=1,64 do
        local d=(p-1)%8+math.floor((p-1)/8)
        I.cells[p]=newCell(p,floorBands[d],worldBands[d],hud)
    end
    stage=animationStage(isoWorld,level,viewport)
    local input=CreateFrame("Button","RiftWatchIsoInput",viewport)
    input:SetAllPoints(viewport); input:SetFrameLevel(level+51)
    input:RegisterForClicks("LeftButtonUp","RightButtonUp"); input:EnableMouse(true)
    hoverChanged=onHover
    I.input=input
    camera.homeX,camera.homeY,camera.changed=x,y,onCamera
    placeCamera(x,y)
    input:EnableMouseWheel(true)
    input:SetScript("OnMouseWheel",function(b,delta)
        if not b:IsEnabled() or delta==0 then return end
        I.Zoom(delta>0 and 1 or -1,cursor(b))
    end)
    input:SetScript("OnMouseDown",function(b,which)
        camera.blockClick=I.ordersLocked and which or nil
        if which=="RightButton" or (which=="LeftButton" and camera.hand) then startDrag(b,which) end
    end)
    input:SetScript("OnMouseUp",finishDrag)
    input:SetScript("OnEnter",function(b)
        camera.overBoard=true
        updatePointer(b)
        b:SetScript("OnUpdate",updatePointer)
    end)
    input:SetScript("OnLeave",function()
        camera.overBoard=false
        if not camera.drag then I.Release() end
    end)
    input:SetScript("OnClick",function(b,which)
        if which==camera.blockClick then camera.blockClick=nil; return end
        if I.ordersLocked or camera.drag or camera.hand or (which~="LeftButton" and which~="RightButton") then return end
        local p=tileUnderCursor(b)
        if p then onClick(p,which) end
    end)
    handButton:SetScript("OnMouseDown",function(b,which)
        if which=="LeftButton" then startDrag(b,which) end
    end)
    handButton:SetScript("OnMouseUp",finishDrag)
    handButton:SetScript("OnClick",function(b,which)
        if which and which~="LeftButton" then return end
        finishDrag(b,"LeftButton")
        if b.riftDragged then b.riftDragged=false; return end
        camera.hand=not camera.hand
        changeHover(nil)
        onCamera(camera.zoom,camera.index>1,camera.index<#zooms,camera.hand)
    end)
    return input
end

function I.TopView() return I.isTop==true end

function I.SetTopView(on)
    on=not not on
    if on==I.TopView() or not I.scene or I.ordersLocked then return end
    changeHover(nil)
    I.SetFocus(nil,nil,nil)
    if not R.BoardView.frame then R.BoardView.Build(I.scene) end
    local old=I.TopView() and "plan" or "iso"
    camera[old]={x=camera.x,y=camera.y,index=camera.index}
    camera.drag=nil
    I.isTop=on
    I.height=on and 400 or 320
    I.scene:SetHeight(I.height)
    if on then I.isoWorld:Hide(); R.BoardView.frame:Show()
    else R.BoardView.frame:Hide(); I.isoWorld:Show() end
    local saved=camera[on and "plan" or "iso"]
    camera.index=saved and saved.index or 2
    camera.zoom=zooms[camera.index]
    placeCamera(saved and saved.x or camera.homeX,saved and saved.y or (on and 16 or camera.homeY))
end

local spent = {0.62,0.67,0.66}

local function drawShore(c,s,p)
    local water=s.terrain[p]=="water"
    for dir=1,4 do
        local q=water and R.Step(p,dir)
        local edge=c.shore[dir]
        if q and s.terrain[q]~="water" and s.terrain[q]~="chasm" then
            if not edge then
                edge=c.floor:CreateTexture(nil,"BORDER")
                edge:SetAllPoints(c.ground)
                c.shore[dir]=edge
            end
            if winter(s) then
                if edge.riftSource~=FIELD_ART then coords(edge,59+dir) end
            elseif edge.riftSource~=SHORE_ART then
                edge:SetTexture(SHORE_ART,"CLAMP","CLAMP","NEAREST"); edge.riftSource=SHORE_ART
                edge:SetTexCoord((dir-1)/4,dir/4,0,1)
            end
            edge:Show()
        elseif edge then edge:Hide() end
    end
end

local function summerHouse(seed,p,district)
    -- Layout codes also seed the art, without changing the battle's RNG.
    local draw={rng=1+(seed*12553+p*33181+p*p*8191)%2147483646}
    local primary=R.Roll(draw,3)-1
    if not district then return 112+primary end
    local secondary=R.Roll(draw,3)-1
    return 115+primary*3+secondary
end

function I.TerrainSprite(s,p)
    local terrain=s.terrain[p]
    local slot
    if terrain=="forest" then slot=8
    elseif terrain=="mountain" then slot=s.mountains[p]==1 and 10 or 9
    elseif terrain=="building" then
        local district=s.buildings[p]~=1
        if not winter(s) then return summerHouse(s.seed,p,district) end
        slot=district and 12 or 11
    end
    return slot and slot+(winter(s) and 64 or 80)
end

function I.ObjectSprite(s,p,marker)
    if marker=="damLeft" or marker=="damRight" then
        local part=s.scenario.props[p]
        return 80+(marker=="damRight" and 1 or 0)+(part.hp==1 and 2 or 0)
    end
    if marker=="rail" and (s.phase=="deploy" or s.phase=="player") then
        local path=R.ScenarioTrainPath(s)
        if p==path[1] or p==path[2] then return 59 end
    end
    if marker=="turret" then
        local prop=s.scenario.props[p]
        return prop and prop.kind=="gun" and 51 or 50
    end
    return scenarioArt[marker]
end

local function floodType(s,p,marker)
    if not p or not s.scenario or s.terrain[p]=="water" or s.terrain[p]=="building"
        or (s.phase~="deploy" and s.phase~="player") then return end
    if s.scenarioId=="sluice" and s.scenario.sites[p]=="channel" then return "channel" end
    if s.scenarioId=="tide" then
        if not marker then marker=select(3,R.ScenarioMarker(s,p)) end
        if marker=="water" then return "tide" end
    end
end

local function drawFlood(c,s,p,marker)
    local warning=floodType(s,p,marker)
    if not warning and not c.floodTint then return end
    local x,y=I.Center(p)
    if warning and not c.floodTint then c.floodTint=atlas(c.floor,x,y,"BORDER",2) end
    if c.floodTint then apply(c.floodTint,warning and 144 or nil,floodColor,warning=="tide" and 1 or 0.68) end
    for dir=1,4 do
        local edge=c.floodEdges[dir]
        local boundary=warning and floodType(s,R.Step(p,dir))~=warning
        if boundary and not edge then
            edge=atlas(c.floor,x,y,"BORDER",3)
            c.floodEdges[dir]=edge
        end
        if edge then apply(edge,boundary and 144+dir or nil,floodColor,warning=="tide" and 1 or 0.88) end
    end
end

function I.Draw(s,p,u,action,available,selected,aim,incoming,rank,emerging,defeated)
    if I.isTop then
        return R.BoardView.Draw(s,p,u,action,available,selected,aim,incoming,rank,emerging,defeated)
    end
    local c=I.cells[p]
    I.actorPicking=s.phase=="player"
    c.canPickActor=u and u.hp>0
    c.canPickScenery=s.buildings[p]~=nil
    c.canPickObjective=s.scenario and s.scenario.props[p]
    local terrain=s.terrain[p]
    local base=bases[terrain] or ((p*7+math.floor((p-1)/8)+s.seed)%3)
    if terrain=="ice" and s.ice[p]==1 then base=5 end
    local floor=winter(s) and base+64 or base
    apply(c.ground,floor)
    drawShore(c,s,p)
    local prop=I.TerrainSprite(s,p)
    local pod=s.pod and s.pod.status=="field" and s.pod.pos==p
    apply(c.scenery,prop,nil,(prop and (u or pod)) and 0.40 or 1)
    local _,_,marker=R.ScenarioMarker(s,p)
    local onUnit=u and marker=="specimen"
    local onGround=marker=="strike" or marker=="water"
    local onTrack=s.scenario and s.scenario.sites and s.scenario.sites[p]=="rail"
    apply(c.track,onTrack and marker~="rail" and 58 or nil)
    apply(c.objective,(not onUnit and not onGround and I.ObjectSprite(s,p,marker)) or nil)
    apply(c.hazard,marker=="strike" and I.ObjectSprite(s,p,marker) or nil)
    drawFlood(c,s,p,marker)
    apply(c.unitMark,(onUnit and scenarioArt[marker]) or nil)
    apply(c.pod,pod and 13 or nil)
    apply(c.emerge,emerging and s.queued[p] and 26 or nil)
    local color=action=="attack" and gold or mint
    apply(c.fill,(available or incoming) and 24 or nil,available and color or dangerRed,available and 0.30 or 0.24)
    apply(c.range,available and 25 or nil,color,0.72)
    apply(c.selection,(selected or aim) and 25 or nil,aim and gold or selectionColor,1)
    local model=I.UnitModel(u)
    local crew=s.scenario and s.scenario.props[p]
    apply(c.crewOutline,selected and crew and outlines[crew.kind] or nil)
    apply(c.unitOutline,selected and u and u.hp>0 and outlines[u.kind] or nil)
    apply(c.unit,model,u and u.acted and spent or nil,nil,nil,u and u.skin)
    if R.WebAt(s,p,u) then
        local house=s.terrain[p]=="building"
        combatCell(c.web,house and 21 or 20)
        if u and (u.kind=="combat" or u.kind=="judo") then c.web:SetSize(81,63)
        elseif u then c.web:SetSize(40,36)
        else c.web:SetSize(house and 62 or 49,house and 55 or 46) end
        c.web:SetAlpha(1)
        c.web:Show()
    else c.web:Hide() end
    local burningQuarter=defeated and (terrain=="building" or (s.ruins and s.ruins[p]))
    apply(c.blaze,burningQuarter and 14 or nil)
    local burningUnit=(u and u.burning) or (crew and crew.burning)
    local effect=not burningQuarter and (burningUnit and 98 or (s.fire[p] and 14) or (s.smoke[p] and 15))
    apply(c.status,effect or nil)
    apply(c.threat,(incoming or aim) and 27 or nil,aim and gold or dangerRed,0.98)
    apply(c.arrow,rank and (27+u.intent.dir) or nil,coral)
    setBadge(c.rank,rank and tostring(rank))
    setBadge(c.silk,u and u.hp>0 and u.silkAnchor and "Нить" or nil)
    setHealth(c.hp,u and u.team~="obstacle" and u or nil)
    local targetLabel=incoming and #incoming>0 and (#incoming>1 and ("x"..#incoming) or ("!"..incoming[1]))
    if incoming then
        local x,y=I.Center(p)
        local offset=rank and u.intent.dir==3 and 9 or -28
        local b=c.incoming
        if b.offset~=offset then
            b.offset=offset
            b.bg:ClearAllPoints(); b.bg:SetPoint("TOPLEFT",b.parent,"TOPLEFT",x+offset,-(y+4))
            b.label:ClearAllPoints(); b.label:SetPoint("TOPLEFT",b.parent,"TOPLEFT",x+offset,-(y+4))
        end
    end
    setBadge(c.incoming,targetLabel)
end

-- Animation uses a dedicated moving sprite. The logical piece, its turn and
-- the board snapshots belong to the encounter. Only texture regions move here.
local function conceal(region)
    if region:IsShown() then
        stage.hidden[#stage.hidden+1]=region
        region:Hide()
    end
end

local function concealUnit(view,u)
    if not u or not u.pos then return end
    local cell=I.cells[u.pos]
    local drawn=R.UnitAt(view,u.pos)
    if not cell or not drawn or drawn.id~=u.id then return end
    conceal(cell.unit)
    conceal(cell.unitOutline)
    conceal(cell.hp.bg)
    for _,part in ipairs(cell.hp.segments) do conceal(part) end
    conceal(cell.arrow); conceal(cell.rank.bg); conceal(cell.rank.label)
    conceal(cell.silk.bg); conceal(cell.silk.label)
    if u.burning and not view.fire[u.pos] and not view.smoke[u.pos] then conceal(cell.status) end
end

local retreatTextures={}
function I.ClearAnimation()
    for texture,alpha in pairs(retreatTextures) do
        texture:SetAlpha(alpha)
        retreatTextures[texture]=nil
    end
    if I.isTop then R.BoardView.ClearAnimation() end
    if not stage or not stage.frame then return end
    if camera.effectX then
        camera.effectX,camera.effectY=nil,nil
        I.scene:ClearAllPoints(); I.scene:SetPoint("TOPLEFT",I.viewport,"TOPLEFT",camera.x/camera.zoom,-camera.y/camera.zoom)
        I.scene:SetAlpha(1)
    end
    for i=#stage.hidden,1,-1 do
        stage.hidden[i]:Show()
        stage.hidden[i]=nil
    end
    for i=1,stage.previous do stage.particles[i]:Hide() end
    for i=1,stage.oldThreadCount do stage.threads[i]:Hide() end
    stage.threadCount,stage.oldThreadCount=0,0
    if stage.web then stage.web:SetAlpha(1); stage.web=nil end
    stage.actor:Hide(); stage.burning:Hide(); stage.trailer:Hide(); stage.focus:Hide()
    stage.ground:Hide(); stage.sweep:Hide(); stage.ammo:Hide()
    for _,jet in ipairs(stage.jets) do jet:Hide() end
    stage.actor:SetSize(128*CELL_SCALE,128*CELL_SCALE)
    stage.actor.riftSlot=nil
    setHealth(stage.bar,nil)
    setBadge(stage.order,nil)
    stage.frame,stage.unit,stage.model,stage.path,stage.health=nil,nil,nil,nil,nil
    stage.used,stage.previous=0,0
end

local function impactModel(view,pos)
    if view.scenario and view.scenario.props[pos] then
        local _,_,marker=R.ScenarioMarker(view,pos)
        return I.ObjectSprite(view,pos,marker),I.cells[pos].objective
    end
    return I.TerrainSprite(view,pos),I.cells[pos].scenery
end

local function beginFrame(frame)
    I.ClearAnimation()
    stage.frame=frame
    local e,old,new=frame.event,frame.before,frame.after
    local u,display
    if e.kind=="crystalFall" then
        conceal(I.cells[e.pos].pod)
    elseif e.kind=="crystalTaken" then
        I.CrystalNotice(e.pos)
    elseif e.kind=="ignition" then
        stage.model=49
        conceal(I.cells[e.pos].objective)
    elseif e.kind=="liftoff" then
        stage.model=100
    elseif e.kind=="damCollapse" then
        stage.model=impactModel(old,e.left)
        stage.trailerSlot=impactModel(old,e.right)
    elseif e.kind=="train" then
        stage.model=impactModel(old,e.from)
        if e.trailerFrom then stage.trailerSlot=impactModel(old,e.trailerFrom) end
        conceal(I.cells[e.from].objective)
        if e.trailerFrom then conceal(I.cells[e.trailerFrom].objective) end
    elseif e.kind=="supportMove" or (e.kind=="collision" and e.crew) then
        stage.model=impactModel(old,e.from)
        if e.kind=="supportMove" or new.scenario.props[e.from] then conceal(I.cells[e.from].objective) end
    elseif e.kind=="impact" then
        if e.id then u=old.units[e.id] or new.units[e.id]
        else u=R.UnitAt(old,e.pos) or R.UnitAt(new,e.pos) end
        display=new
        if not u then
            local model,region=impactModel(old,e.pos)
            if model and (region~=I.cells[e.pos].scenery or old.terrain[e.pos]~="forest") then
                stage.model=model
                if model==impactModel(new,e.pos) then conceal(region) end
            end
        end
    elseif e.kind~="repair" then
        display=(e.kind=="move" or e.kind=="push") and old or new
        u=e.id and (display.units[e.id] or old.units[e.id] or new.units[e.id])
    end
    if e.kind=="emerge" then conceal(I.cells[e.pos].emerge) end
    if e.kind=="web" then stage.web=I.cells[e.to].web end
    if u then
        stage.unit=u
        stage.model=I.UnitModel(u)
        concealUnit(display,display.units[u.id])
        if u.team~="obstacle" then
            stage.health=(e.kind=="impact" or e.kind=="collision") and new.units[u.id] or u
        end
    end
    if e.kind=="move" or e.kind=="push" or e.kind=="supportMove" then
        local path={e.from}
        for _,p in ipairs(e.path or {}) do
            if p~=path[#path] then path[#path+1]=p end
        end
        if path[#path]~=e.to then path[#path+1]=e.to end
        stage.path=path
    end
end

local function projectActor(x,y,lift,alpha,tint,pose,mirrored)
    local model=pose or stage.model
    if not model or not x then return end
    -- Interleave the mover with the stationary depth bands. Its band follows
    -- its feet, even when it jumps above an obstacle or flies into a new row.
    local depth=math.max(0,math.min(14,math.floor(y/HALF_H-0.5)))
    local level=stage.level+18+depth*2
    if stage.actorLevel~=level then
        stage.actorLayer:SetFrameLevel(level)
        stage.actorLevel=level
    end
    local t=stage.actor
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT",stage.actorLayer,"TOPLEFT",x-64*CELL_SCALE,-(y-lift-90*CELL_SCALE))
    apply(t,model,tint,alpha,mirrored,stage.unit and stage.unit.skin)
    if stage.unit and stage.unit.burning then
        local flame=stage.burning
        local scale=CELL_SCALE*0.77
        flame:ClearAllPoints()
        flame:SetPoint("TOPLEFT",stage.actorLayer,"TOPLEFT",x+6-64*scale,-(y-lift+1-90*scale))
        apply(flame,98,nil,alpha)
    end
    local health=stage.health
    if health and health.hp>0 and alpha>=0.6 then
        local bg=stage.bar.bg
        bg:ClearAllPoints(); bg:SetPoint("TOP",stage.front,"TOPLEFT",x,-(y+10))
        setHealth(stage.bar,health)
    else setHealth(stage.bar,nil) end
    local ordinal=stage.frame.event.ordinal
    if ordinal then
        local b=stage.order
        b.bg:ClearAllPoints(); b.bg:SetPoint("TOPLEFT",stage.front,"TOPLEFT",x-30,-(y-lift-29))
        b.label:ClearAllPoints(); b.label:SetPoint("TOPLEFT",stage.front,"TOPLEFT",x-30,-(y-lift-29))
        setBadge(b,tostring(ordinal))
    end
end

local function particle(slot,x,y,size,alpha,tint)
    if alpha<=0 or size<1 then return end
    stage.used=stage.used+1
    local t=stage.particles[stage.used]
    if t.riftSlot~=slot then
        local left,top=(slot%4)/4,math.floor(slot/4)/2
        t:SetTexCoord(left,left+0.25,top,top+0.5); t.riftSlot=slot
    end
    t:ClearAllPoints(); t:SetPoint("CENTER",stage.front,"TOPLEFT",x,-y)
    t:SetSize(size,size)
    if tint then t:SetVertexColor(tint[1],tint[2],tint[3]) else t:SetVertexColor(1,1,1) end
    t:SetAlpha(math.min(1,alpha)); t:Show()
end

local function mix(a,b,t) return a+(b-a)*t end
local function clamp(t) return math.max(0,math.min(1,t)) end
local smooth = R.Replay.Movement
local timing = R.Replay.Timing
local pi=math.pi
local sickly={0.70,1,0.48}
local heat={1,0.71,0.36}
local whiteHot={1,0.91,0.66}
local wound={1,0.62,0.46}

-- The procedural cable is shared by the launch and the pull beats. Rock
-- projectiles and the loose grapple head are small slots in MachineMotion.
local fleck,drawMachineAmmo
local steelLight,steelDark={0.78,0.83,0.79},{0.23,0.28,0.32}
local crystalGlow={0.55,0.93,0.98}

local function tether(ax,ay,bx,by,slack)
    local distance=math.sqrt((bx-ax)^2+(by-ay)^2)
    local count=math.max(1,math.ceil(distance/5))
    for j=0,count do
        local f=j/count
        local x,y=mix(ax,bx,f),mix(ay,by,f)+4*slack*f*(1-f)
        fleck(x,y,6,3,steelDark,0.97)
        fleck(x,y-1,4,1,steelLight,0.97)
    end
end

local function track(t,pushed)
    local path=stage.path
    if not path or #path==0 then return end
    local event=stage.frame.event
    local style=event.style
    local grapple=style=="hookPull" or style=="hookSelf"
    local thrown=style=="judoThrow"
    local progress=pushed and not grapple and not thrown and (1-(1-t)^2) or smooth(t)
    local distance=progress*(#path-1)
    local i=math.min(#path-1,math.floor(distance))+1
    local x,y=I.Center(path[i])
    local nx,ny=I.Center(path[math.min(#path,i+1)])
    local f=distance-i+1
    x,y=mix(x,nx,f),mix(y,ny,f)
    local u=stage.unit
    local lift=thrown and 38*math.sin(pi*t) or
        (pushed and 4*math.sin(pi*t) or math.abs(math.sin(distance*pi))*(u and u.flying and 3 or 1.8))
    local pose,mirrored
    if style=="hookSelf" then
        pose=motion.hook+2
        local first,last=I.Center(path[1]),I.Center(path[#path])
        mirrored=last>first
    end
    local alpha=(u and u.team=="enemy" and u.hp<=0) and 0.65 or 1
    projectActor(x,y,lift,alpha,nil,pose,mirrored)
    if grapple then
        local source=event.sourceId and stage.frame.before.units[event.sourceId]
        local anchor=event.anchor and event.anchor or source and source.pos
        if style=="hookPull" and source then anchor=source.pos end
        local ax,ay=I.Center(anchor)
        if ax then
            local sx,sy,bx,by=ax,ay-18,x,y-18-lift
            if style=="hookSelf" then sx,sy,bx,by=x,y-18-lift,ax,ay-12 end
            tether(sx,sy,bx,by,2*(1-t))
            drawMachineAmmo(hookSlot,bx,by,0.75,bx<sx)
        end
    elseif thrown then
        particle(7,x,y-lift-8,20,0.72*math.sin(pi*t),whiteHot)
        if t>0.72 then
            particle(5,x,y+2,18+18*t,clamp((t-.72)*3.2))
        end
    end
    if pushed then
        particle(5,x,y+2,22+12*t,0.70*math.sin(pi*t))
    elseif u and not u.flying and #path>1 then
        particle(5,x,y+2,15,0.32*math.sin(pi*f))
    end
end

local function trajectory(style,ax,ay,bx,by,t)
    local arched=style=="artillery" or style=="boulder"
    local arc=arched and (32+0.15*math.abs(bx-ax)+0.12*math.abs(by-ay)) or 0
    return mix(ax,bx,t),mix(ay,by,t)-4*t*(1-t)*arc
end

local function strike(e,t)
    local x,y=I.Center(e.from)
    local tx,ty=I.Center(e.to)
    if not x or not tx then return end
    local style=e.style
    local dx,dy=tx-x,ty-y
    local unit=stage.unit
    local machine=unit and unit.team=="mech" and not e.crew and unit.kind
    local tint=e.mode=="charged" and crystalGlow or nil
    if style=="hook" then
        local flight=clamp((t-timing.hook)/0.70)
        local alpha=clamp((1-t)*4)
        local bounce=2*math.sin(pi*flight)
        local pose=I.AttackPose(machine,t,timing.hook)
        projectActor(x,y,0,1,nil,pose,dx>0)
        if t>=timing.hook then
            local length=math.max(1,math.sqrt(dx*dx+dy*dy))
            local ax,ay=x+11*dx/length,y-17
            local px,py=mix(ax,tx,flight),mix(ay,ty-18,flight)-bounce
            tether(ax,ay,px,py,3*(1-flight))
            drawMachineAmmo(hookSlot,px,py,0.9,dx<0)
            if flight>=0.84 then particle(3,px,py,14,alpha,tint or whiteHot) end
        end
        return
    elseif style=="melee" or style=="sting" or style=="judo" then
        local contact=style=="judo" and timing.judo or timing.melee
        local thrust=t<contact and smooth(t/contact) or 1-smooth((t-contact)/(1-contact))
        local fraction=style=="sting" and 0.60 or style=="judo" and 0.17 or 0.44
        projectActor(x+dx*fraction*thrust,y+dy*fraction*thrust,3*thrust,1,nil,I.AttackPose(machine,t,contact),dx>0 and machine~=false and machine~=nil)
        local swing=clamp(1-math.abs(t-0.46)/0.30)
        local sweep=style~="sting"
        particle(sweep and 6 or 7,tx-dx*0.18,ty-dy*0.18-16,
            (sweep and 48 or 32)*swing,swing,tint or (style=="sting" and sickly or whiteHot))
        return
    end
    local length=math.max(1,math.sqrt(dx*dx+dy*dy))
    local launch=style=="boulder" and timing.boulder or timing.shot
    local recoil=clamp(1-math.abs(t-launch-0.05)/0.17)
    projectActor(x-4*dx/length*recoil,y-4*dy/length*recoil,0,1,nil,I.AttackPose(machine,t,launch),dx>0 and machine~=false and machine~=nil)
    local flight=clamp((t-launch)/(1-launch))
    local height=style=="boulder" and 39 or style=="artillery" and 31 or 20
    local ax,ay=x+7*dx/length,y-height
    local by=ty-13
    local mist=tint or (style=="spit" and sickly or heat)
    if t>=launch then
        particle(style=="boulder" and 5 or 2,ax,ay,32,clamp(1-(t-launch)/0.16),mist)
        for trail=3,1,-1 do
            local past=math.max(0,flight-trail*0.043)
            local px,py=trajectory(style,ax,ay,tx,by,past)
            particle(style=="spit" and 1 or 7,px,py,13-trail,0.20+(3-trail)*0.13,mist)
        end
        local px,py=trajectory(style,ax,ay,tx,by,flight)
        if style=="boulder" then
            drawMachineAmmo(rockSlot,px,py+3,0.80)
        else
            particle(style=="spit" and 1 or 0,px,py,style=="artillery" and 29 or 21,1)
        end
    end
end

local function debris(x,y,t,radius)
    for i=1,5 do
        local angle=i*2.40
        local spread=radius*t
        local px=x+math.cos(angle)*spread
        local py=y+math.sin(angle)*spread*0.48-22*4*t*(1-t)
        particle(4,px,py,14-8*t,1-t)
    end
end

local function impact(frame,t)
    local e=frame.event
    local x,y=I.Center(e.pos)
    if not x then return end
    local shake=math.sin(t*pi*5)*(1-t)*4
    local alpha=1
    if e.kind=="collision" then
        local sx,sy=I.Center(e.from)
        if sx then
            local contact=timing.collision
            local approach=t<contact and smooth(t/contact) or 1-smooth((t-contact)/(1-contact))
            local bump=0.30*approach
            projectActor(mix(sx,x,bump),mix(sy,y,bump),0.8*math.abs(shake),1)
            x,y=mix(sx,x,0.57),mix(sy,y,0.57)
        end
        if t<timing.collision then return end
        t=(t-timing.collision)/(1-timing.collision)
    else
        if stage.unit then
            local u=frame.after.units[stage.unit.id]
            if not u or u.removed or u.hp<=0 then alpha=1-smooth(t) end
        elseif stage.model~=impactModel(frame.after,e.pos) then alpha=1-smooth(t) end
        projectActor(x+shake,y,1.5*math.abs(shake),alpha,t<0.28 and wound or nil)
    end
    particle(3,x,y-14,28+38*math.sin(pi*t),clamp((1-t)*2))
    debris(x,y-4,t,e.kind=="collision" and 23 or 30)
end

drawMachineAmmo=function(slot,x,y,scale,mirrored)
    local t=stage.ammo
    scale=CELL_SCALE*scale
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT",stage.front,"TOPLEFT",x-64*scale,-(y-90*scale))
    t:SetSize(128*scale,128*scale)
    apply(t,slot,nil,1,mirrored)
end

-- The projection anchor is the foot of the drawn shape (64,90 in its cell).
local function overlay(region,parent,slot,x,y,sx,sy,alpha,tint)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT",parent,"TOPLEFT",x-64*sx,-(y-90*sy))
    region:SetSize(128*sx,128*sy)
    apply(region,slot,tint,alpha)
end

local function emerge(e,t)
    local x,y=I.Center(e.pos)
    local rise=smooth(clamp((t-0.13)/0.72))
    local lip=1-smooth(clamp((t-0.67)/0.33))
    local rumble=math.sin(t*pi*11)*(1-rise)
    local size=CELL_SCALE*(1+0.12*math.sin(pi*t))
    overlay(stage.ground,I.scene,26,x+rumble,y,size,size*(0.50+0.50*lip),lip)
    local lift=-72*(1-rise)+3*math.sin(pi*rise)
    projectActor(x+rumble,y,lift,1)
    -- Clip the part still below the lip. A flying insect also emerges from
    -- below the tile before its wings clear the opening.
    if stage.model then
        local release=smooth(clamp((t-0.78)/0.22))
        local height=math.min(128,math.max(1,90+(lift+4)/CELL_SCALE+38*release))
        local col,row=(stage.model-16)%4,math.floor((stage.model-16)/4)
        stage.actor:SetTexCoord(col/4,(col+1)/4,row/4,(row+height/128)/4)
        stage.actor:SetSize(128*CELL_SCALE,height*CELL_SCALE)
        if rise<0.8 then setHealth(stage.bar,nil) end
    end
    particle(5,x,y+2,29+36*t,0.66*math.sin(pi*t))
    if t>0.08 and t<0.80 then debris(x,y,(t-0.08)/0.72,30) end
end

local function cameraEffect(dx,dy,alpha)
    camera.effectX,camera.effectY=dx,dy
    I.scene:ClearAllPoints()
    I.scene:SetPoint("TOPLEFT",I.viewport,"TOPLEFT",(camera.x+dx)/camera.zoom,-(camera.y+dy)/camera.zoom)
    I.scene:SetAlpha(alpha)
end

local function rocket(e,t)
    local x,y=I.Center(e.pos)
    if e.kind=="ignition" then
        local shake=math.sin(t*pi*16)*t
        cameraEffect(1.8*shake,0.8*shake,1)
        projectActor(x+shake,y,0,1)
        particle(2,x,y-12,12+13*t,0.65*t,heat)
        for side=-1,1,2 do
            particle(5,x+side*(6+10*t),y-3,13+27*t,0.62*t)
        end
    elseif e.kind=="exhaust" then
        local step=math.min(4,math.floor(t*5))
        for i,p in ipairs(e.targets) do
            local px,py=I.Center(p)
            local direction=R.Direction(e.pos,p)
            local jet=stage.jets[i]
            combatCell(jet,4*step+direction-1)
            local f=0.58+0.46*smooth(t)
            local size=56+19*math.sin(pi*t)
            jet:SetSize(size,size)
            jet:ClearAllPoints()
            jet:SetPoint("CENTER",stage.front,"TOPLEFT",mix(x,px,f),-(mix(y,py,f)-6))
            jet:SetAlpha(1-clamp((t-0.74)/0.26)); jet:Show()
        end
    else
        local rise=t*t*(146+42*t)
        local alpha=1-clamp((t-0.74)/0.26)
        projectActor(x,y,rise,alpha)
        particle(2,x,y-rise-13,23+11*math.sin(t*pi*12),alpha,whiteHot)
        for i=1,5 do
            local trail=math.max(0,t-i*0.055)
            particle(5,x+3*math.sin(i*2+t*5),y-trail*trail*(146+42*trail)-7,
                11+i*4,alpha*(0.72-0.065*i))
        end
    end
end

local function rewind(t)
    local out=t<0.47
    local f=out and t/0.47 or (1-t)/0.53
    f=smooth(clamp(f))
    cameraEffect(0,-27*f,1-0.85*f)
    if t<=0.21 or t>=0.84 then stage.sweep:Hide(); return end
    local travel=(t-0.21)/0.63
    local sweep=stage.sweep
    sweep:ClearAllPoints()
    sweep:SetPoint("TOPLEFT",stage.transition,"TOPLEFT",0,19-travel*(I.viewport:GetHeight()+38))
    sweep:SetSize(I.viewport:GetWidth(),38)
    apply(sweep,154,nil,0.33*math.sin(pi*travel))
end

-- Instant playback never locks the input. Give a skipped timeline or reset a
-- brief visible acknowledgement even on an otherwise identical board.
function I.TimeFlash(message)
    local f=I.timeFlash
    if not f then
        f=CreateFrame("Frame",nil,I.viewport)
        f:SetSize(172,25); f:SetPoint("TOP",I.viewport,"TOP",0,-8)
        f:SetFrameLevel(I.input:GetFrameLevel()+1); f:EnableMouse(false)
        local back=f:CreateTexture(nil,"BACKGROUND")
        back:SetAllPoints(f); back:SetColorTexture(0.08,0.19,0.25,0.91)
        local stripe=f:CreateTexture(nil,"ARTWORK")
        stripe:SetHeight(2); stripe:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT")
        stripe:SetColorTexture(0.44,0.91,1,0.90)
        local label=f:CreateFontString(nil,"OVERLAY","GameFontNormal")
        label:SetSize(166,22); label:SetPoint("CENTER",f,"CENTER"); label:SetTextColor(0.73,0.94,1)
        f.label,f.stripe=label,stripe
        I.timeFlash=f
    end
    f.label:SetText(message); f.stripe:SetWidth(172)
    f:SetAlpha(1); f:Show()
    local elapsed=0
    f:SetScript("OnUpdate",function(self,delta)
        elapsed=elapsed+delta
        local t=clamp(elapsed/0.48)
        self.stripe:SetWidth(math.max(1,172*(1-t)))
        self:SetAlpha(1-t*t)
        if t>=1 then self:Hide(); self:SetScript("OnUpdate",nil) end
    end)
end

local silk={0.93,0.89,0.79}
local crystalLight={0.46,0.88,1}

function I.CrystalNotice(pos)
    if not stage then return end
    local f=stage.crystalNotice
    if not f then
        f=CreateFrame("Frame",nil,I.scene)
        f:SetAllPoints(I.scene)
        f:SetFrameLevel(stage.front:GetFrameLevel()+1)
        f:EnableMouse(false)
        local label=f:CreateFontString(nil,"OVERLAY","GameFontNormal")
        local font=label:GetFont()
        if font then label:SetFont(font,15,"OUTLINE") end
        label:SetSize(164,23)
        label:SetJustifyH("CENTER")
        label:SetText("Кристалл взят!")
        label:SetTextColor(0.52,0.91,1)
        local backing=f:CreateTexture(nil,"BACKGROUND")
        backing:SetSize(130,21)
        backing:SetPoint("CENTER",label,"CENTER",0,0)
        backing:SetColorTexture(0.035,0.075,0.095,0.86)
        f.backing=backing
        f.label,stage.crystalNotice=label,f
    end
    local mission=R.state
    local x,y=I.Center(pos)
    local elapsed=0
    local function update(_,dt)
        elapsed=elapsed+dt
        if elapsed>=1.18 or R.state~=mission or not mission.pod or mission.pod.status~="collected" then
            f:Hide(); f:SetScript("OnUpdate",nil); return
        end
        f.label:ClearAllPoints()
        f.label:SetPoint("CENTER",f,"TOPLEFT",x,-y+47+14*elapsed)
        local alpha=math.min(1,(1.18-elapsed)*4)
        f.label:SetAlpha(alpha)
        f.backing:SetAlpha(alpha)
    end
    f:Show(); f:SetScript("OnUpdate",update); update(f,0)
end

local function crystalFall(e,t)
    local x,y=I.Center(e.pos)
    local flight=clamp(t/0.70)
    local height=155*(1-flight*flight)
    local drift=(e.drift or 1)*height*0.22
    local landing=clamp((t-0.70)/0.30)
    local scale=CELL_SCALE*0.85
    for i=1,3 do
        local trail=i*7*(0.4+flight)
        particle(1,x+drift+(e.drift or 1)*trail*0.2,y-height-13-trail,
            13-i*2,(1-landing)*flight*(0.84-i*0.12),crystalLight)
    end
    local slot=104+math.min(7,math.floor(smooth(landing)*7+0.5))
    overlay(stage.focus,stage.front,slot,x-7+drift,y+3-height,
        scale,scale,clamp(t*12))
    if landing>0 then
        particle(3,x-7,y+5,12+19*landing,(1-landing)*0.58,crystalLight)
    end
end
local pheromone={0.80,0.63,0.99}
fleck=function(x,y,width,height,color,alpha)
    if alpha<=0 then return end
    stage.threadCount=stage.threadCount+1
    local i=stage.threadCount
    local pixel=stage.threads[i]
    if not pixel then
        pixel=stage.front:CreateTexture(nil,"ARTWORK",nil,3)
        stage.threads[i]=pixel
    end
    pixel:SetColorTexture(color[1],color[2],color[3],alpha)
    pixel:SetSize(width,height)
    pixel:ClearAllPoints(); pixel:SetPoint("CENTER",stage.front,"TOPLEFT",x,-y)
    pixel:Show()
end

local function intention(e,t)
    local x,y=I.Center(e.from)
    local pulse=math.sin(pi*t)
    if e.to then
        local tx,ty=I.Center(e.to)
        local dx,dy=tx-x,ty-y
        local length=math.max(1,math.sqrt(dx*dx+dy*dy))
        -- A stationary attacker visibly turns and braces in its firing direction.
        projectActor(x+6*dx/length*pulse,y+6*dy/length*pulse,2*pulse,1)
        local count=math.max(4,math.ceil(length/12))
        for i=1,count do
            local f=i/(count+1)
            if f<=math.min(1,0.14+t*2) then
                fleck(mix(x,tx,f),mix(y-14,ty-4,f),5,2,coral,0.80)
            end
        end
        local scale=CELL_SCALE*(0.83+0.19*pulse)
        overlay(stage.ground,stage.groundLayer,27,tx,ty,scale,scale,0.60+0.40*pulse,dangerRed)
    else
        local color=e.role=="aura" and pheromone or coral
        projectActor(x,y,4*pulse,1)
        local scale=CELL_SCALE*(0.64+0.30*t)
        overlay(stage.ground,stage.groundLayer,25,x,y,scale,scale,0.70*pulse,color)
    end
end

local function web(e,t)
    local x,y=I.Center(e.from)
    local tx,ty=I.Center(e.to)
    local reach=clamp(t/0.43)
    local wrap=clamp((t-0.26)/0.60)
    local pressure=math.sin(pi*reach)
    projectActor(mix(x,tx,0.13*pressure),mix(y,ty,0.13*pressure),pressure,1)
    for i=0,16 do
        local f=i/16
        if f<=reach then
            local sag=3*math.sin(pi*f)
            fleck(mix(x,tx,f),mix(y-15,ty-18,f)+sag,3.3,1.6,silk,0.93)
            if i%2==0 then fleck(mix(x,tx,f),mix(y-14,ty-13,f)+sag,2.8,1.3,silk,0.66) end
        end
    end
    -- Two turns around the victim, from the feet up to the shoulders.
    if stage.web then stage.web:SetAlpha(smooth(wrap)) end
    for i=0,36 do
        local f=i/36
        if f<=wrap then
            local angle=f*4*pi
            fleck(tx+12*math.cos(angle),ty-4-23*f+3*math.sin(angle),4,1.8,silk,0.94*(1-wrap))
        end
    end
end

local function fissure(e,t)
    local x,y=I.Center(e.pos)
    local open=smooth(clamp((t-0.18)/0.51))
    local tremor=math.sin(t*pi*9)*(1-t)
    local sx=CELL_SCALE*(0.29+0.88*open-0.17*t)
    local sy=CELL_SCALE*(0.12+0.99*open-0.11*t)
    overlay(stage.focus,stage.front,26,x+2*tremor,y,sx,sy,0.40+0.60*open)
    particle(5,x,y+2,18+52*t,0.78*math.sin(pi*t))
    if t>0.17 then debris(x,y,(t-0.17)/0.83,31) end
end

local function train(e,t)
    local progress=smooth(t)
    local sx,sy=I.Center(e.from)
    local ex,ey=I.Center(e.to)
    local x,y=mix(sx,ex,progress),mix(sy,ey,progress)
    if e.trailerFrom and e.trailerTo then
        local ax,ay=I.Center(e.trailerFrom)
        local bx,by=I.Center(e.trailerTo)
        local px,py=mix(ax,bx,progress),mix(ay,by,progress)
        local depth=math.max(0,math.min(14,math.floor(py/HALF_H-0.5)))
        stage.trailerLayer:SetFrameLevel(stage.level+18+depth*2)
        overlay(stage.trailer,stage.trailerLayer,stage.trailerSlot,px,py,CELL_SCALE,CELL_SCALE,1)
    end
    projectActor(x,y,0.75*math.abs(math.sin(2*pi*t)),1)
    particle(5,x,y-31-8*t,12+12*t,0.43*math.sin(pi*t))
end

local waterSpray={0.65,0.90,1}
local waterFoam={0.82,0.96,1}

local function damCrack(e,t)
    local x,y=I.Center(e.pos)
    particle(3,x,y-12,28+15*t,0.65*(1-t),whiteHot)
    debris(x,y-10,t,22)
end

local function foam(pos,t,distance)
    local x,y=I.Center(pos)
    local strength=math.sin(pi*t)
    for i=1,9 do
        local across=(i-5)*5.5
        local spray=6+5*(i%3)
        local px=x+across-distance*t
        local py=y+across*0.5+distance*t*0.5-spray*strength
        fleck(px,py,5+i%3,2.3,waterFoam,strength*(0.56+0.10*(i%4)))
        fleck(px+1,py+6,3,2,waterSpray,strength*0.57)
    end
    particle(5,x-distance*t,y+3+distance*t*0.5,23+22*t,0.60*strength,waterSpray)
end

local function damCollapse(e,t)
    local fall=smooth(clamp((t-0.10)/0.64))
    local fade=1-smooth(clamp((t-0.34)/0.42))
    local squash=CELL_SCALE*(1-0.86*fall)
    local shake=1.3*math.sin(t*pi*15)*(1-fall)
    local lx,ly=I.Center(e.left)
    local rx,ry=I.Center(e.right)
    stage.actorLevel=stage.level+15+2*ly/HALF_H
    stage.actorLayer:SetFrameLevel(stage.actorLevel)
    stage.trailerLayer:SetFrameLevel(stage.level+15+2*ry/HALF_H)
    overlay(stage.actor,stage.actorLayer,stage.model,lx+shake,ly,CELL_SCALE,squash,fade)
    overlay(stage.trailer,stage.trailerLayer,stage.trailerSlot,rx-shake,ry,CELL_SCALE,squash,fade)
    local scatter=clamp(t/0.8)
    debris((lx+rx)/2,(ly+ry)/2-8,scatter,34)
    local splash=clamp((t-0.30)/0.70)
    if splash>0 then
        foam(e.left,splash,10)
        foam(e.right,splash,10)
    end
end

function I.Animate(frame,progress)
    if frame and frame.event and frame.event.kind=="retreat" then
        local cells=I.isTop and R.BoardView.cells or I.cells
        local opacity=1-smooth(clamp(progress))
        for _,id in ipairs(frame.event.units) do
            local u=frame.after.units[id]
            local cell=cells[u.pos]
            local texture=I.isTop and cell.art or cell.unit
            local alpha=I.isTop and (u.acted and .62 or 1) or (texture.riftAlpha or 1)
            retreatTextures[texture]=alpha
            texture:SetAlpha(alpha*opacity)
        end
        return
    end
    if I.isTop then return R.BoardView.Animate(frame,progress) end
    if not stage or not frame or not frame.event then return end
    if stage.frame~=frame then beginFrame(frame) end
    local e,t=frame.event,clamp(progress)
    stage.used,stage.threadCount=0,0
    stage.ammo:Hide()
    if e.kind=="crystalFall" then crystalFall(e,t)
    elseif e.kind=="move" or e.kind=="push" or e.kind=="supportMove" then track(t,e.kind=="push" or e.pushed)
    elseif e.kind=="strike" then strike(e,t)
    elseif e.kind=="impact" or e.kind=="collision" then impact(frame,t)
    elseif e.kind=="emerge" then emerge(e,t)
    elseif e.kind=="ignition" or e.kind=="exhaust" or e.kind=="liftoff" then rocket(e,t)
    elseif e.kind=="rewind" or e.kind=="arrival" then rewind(t)
    elseif e.kind=="intent" then intention(e,t)
    elseif e.kind=="web" then web(e,t)
    elseif e.kind=="fissure" then fissure(e,t)
    elseif e.kind=="damCrack" then damCrack(e,t)
    elseif e.kind=="damCollapse" then damCollapse(e,t)
    elseif e.kind=="damFlood" then
        for _,pos in ipairs(e.targets) do foam(pos,t,25) end
    elseif e.kind=="train" then train(e,t) end
    for i=stage.used+1,stage.previous do stage.particles[i]:Hide() end
    stage.previous=stage.used
    for i=stage.threadCount+1,stage.oldThreadCount do stage.threads[i]:Hide() end
    stage.oldThreadCount=stage.threadCount
end
