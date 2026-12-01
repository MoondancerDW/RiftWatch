-- The square projection shares the input, battle state and replay stream with the isometric view.
local R,I=RiftWatch,RiftWatch.Iso
local B={cells={}}
R.BoardView=B
local ART="Interface\\AddOns\\RiftWatch\\Art\\Focus"
local size,left,top=44,144,32
local orange={.91,.34,.025}
local red={1,.12,.09}
local gold={1,.82,.44}
local mint={.48,.94,.76}
local white={.95,.97,.96}
local function slotMap(values)
    local map={}
    for i,n in ipairs(values) do map[n]=i-1 end
    return map
end
-- Atlas order matches art-source/pack_focus.py.
local outlines=slotMap({19,20,21,22,128,112,113,114,115,116,117,118,119,120,121,122,123,
    75,76,129,49,99,80,81,82,83,50,51,54,55,56,57})
local icons=slotMap({13,14,15,16,17,18,19,20,21,22,23,26,38,39,43,49,50,51,52,53,54,55,56,57,58,59,
    72,73,74,75,76,80,81,82,83,88,89,90,91,92,98,99,100,112,113,114,115,116,117,118,119,120,121,122,123,128,129,130,104,107,109,111})

local pickOrder={}
for depth=14,0,-1 do
    for p=64,1,-1 do
        if (p-1)%8+math.floor((p-1)/8)==depth then
            local x,y=I.Center(p)
            pickOrder[#pickOrder+1]={p=p,x=x,y=y}
        end
    end
end

local function onSilhouette(texture,x,y)
    local mask=R.PickMasks[texture.riftSlot]
    if not mask or not texture:IsShown() or x<mask[1] or y<mask[2] or x>=mask[3] or y>=mask[4] then return false end
    local col=x-mask[1]
    local index=(y-mask[2])*mask[5]+math.floor(col/4)+1
    local ch=mask[6]:byte(index)
    local nibble=ch>=97 and ch-87 or ch-48
    return math.floor(nibble/2^(col%4))%2==1
end

function I.PickVisible(x,y,ground)
    -- A small spot at every cell center always addresses that tile, even in a crowd.
    if ground then
        local cx,cy=I.Center(ground)
        if math.abs(x-cx)/9+math.abs(y-cy)/5<=1 then return ground end
    end
    for _,cell in ipairs(pickOrder) do
        local p=cell.p
        local u,v=math.floor((x-cell.x)*96/80+64),math.floor((y-cell.y)*96/80+90)
        if u>=0 and u<128 and v>=0 and v<128 then
            local c=I.cells[p]
            if onSilhouette(c.unit,u,v) then return c.canPickActor and p or ground end
            if onSilhouette(c.objective,u,v) then return c.canPickObjective and p or ground end
            if onSilhouette(c.scenery,u,v) then return c.canPickScenery and p or ground end
        end
    end
    return ground
end

function B.Center(p)
    return left+((p-1)%8+.5)*size,top+(math.floor((p-1)/8)+.5)*size
end

function B.Pick(x,y)
    local col,row=math.floor((x-left)/size),math.floor((y-top)/size)
    if col>=0 and col<8 and row>=0 and row<8 then return row*8+col+1 end
end

local function anchor(region,parent,x,y,w,h)
    region:ClearAllPoints()
    region:SetPoint("CENTER",parent,"TOPLEFT",x,-y)
    region:SetSize(w,h)
end

local function rect(parent,layer,sub,x,y,w,h,color)
    local t=parent:CreateTexture(nil,layer,nil,sub)
    anchor(t,parent,x,y,w,h)
    t:SetColorTexture(unpack(color)); return t
end

local function icon(parent,layer,sub,x,y,w)
    local t=parent:CreateTexture(nil,layer,nil,sub)
    t:SetTexture(ART,"CLAMP","CLAMP","NEAREST")
    anchor(t,parent,x,y,w,w); t:Hide()
    return t
end

local function sprite(t,n,tint,edge,mirrored,skin)
    if not I.ProjectMachine(t,n,edge,mirrored,skin) then
        local i=icons[n]
        if not i then t:Hide(); return end
        if t.riftSource then
            t:SetTexture(ART,"CLAMP","CLAMP","NEAREST")
            t.riftSource=nil
        end
        local x=i%8/16+(edge and .5 or 0)
        local y=.5+math.floor(i/8)/16
        t:SetTexCoord(x,x+1/16,y,y+1/16)
    end
    t:SetVertexColor(unpack(tint or white))
    t:Show()
end

local function label(parent,x,y,width,height,fontSize,color)
    local t=parent:CreateFontString(nil,"OVERLAY","GameFontNormal")
    local path=t:GetFont()
    if path then t:SetFont(path,fontSize,"OUTLINE") end
    t:SetWordWrap(false); t:SetJustifyH("CENTER")
    anchor(t,parent,x,y,width,height)
    t:SetTextColor(unpack(color))
    return t
end

local function ring(parent,x,y,w,border,color)
    local frame=CreateFrame("Frame",nil,parent)
    frame:SetFrameLevel(parent:GetFrameLevel())
    frame:SetAllPoints(parent);frame:EnableMouse(false)
    local d=(w-border)/2
    rect(frame,"BORDER",1,x,y-d,w,border,color)
    rect(frame,"BORDER",1,x,y+d,w,border,color)
    rect(frame,"BORDER",1,x-d,y,border,w,color)
    rect(frame,"BORDER",1,x+d,y,border,w,color)
    frame:Hide()
    return frame
end

function B.Build(scene)
    local frame=CreateFrame("Frame",nil,scene)
    frame:SetAllPoints(scene); frame:SetFrameLevel(scene:GetFrameLevel()+1); frame:EnableMouse(false)
    B.frame=frame
    for i=0,7 do
        local x,y=B.Center(1+i*9)
        label(frame,x,top-9,20,15,12,white):SetText(string.char(65+i))
        label(frame,left-10,y,17,20,12,white):SetText(i+1)
    end
    for p=1,64 do
        local x,y=B.Center(p)
        local c={}
        c.ground=rect(frame,"BACKGROUND",0,x,y,size-1,size-1,white)
        c.selection=ring(frame,x,y,size-1,2,gold)
        c.hover=ring(frame,x,y,size-6,1,white)
        c.reach=rect(frame,"BORDER",1,x,y,6,6,mint)
        c.underlay=icon(frame,"ARTWORK",0,x,y,40)
        c.underlay:SetAlpha(.40)
        c.focus=icon(frame,"ARTWORK",1,x,y,40)
        c.art=icon(frame,"ARTWORK",2,x,y,40)
        c.item=icon(frame,"ARTWORK",3,x-11,y+10,19)
        c.status=icon(frame,"ARTWORK",4,x+11,y+9,18)
        c.badge=rect(frame,"ARTWORK",5,x+14,y-14,14,13,{.10,.08,.05,.96})
        c.badge:Hide()
        c.tag=label(frame,x+14,y-14,16,14,11,gold)
        c.mark=label(frame,x-12,y-12,18,14,10,red)
        c.life=label(frame,x,y+14,36,12,9,mint)
        B.cells[p]=c
    end
    B.mover=icon(frame,"ARTWORK",6,0,0,40)
    B.moverLife=label(frame,0,0,36,12,9,mint)
    B.moverLife:Hide()
    B.flash=rect(frame,"OVERLAY",1,0,0,10,10,gold); B.flash:Hide()
    B.ammo=icon(frame,"ARTWORK",7,0,0,40)
    B.tether={}
    frame:Hide()
end

local colors={water={.14,.33,.42},chasm={.1,.11,.16},ice={.57,.73,.77},sand={.54,.46,.29},
    ground={.24,.31,.25},alternate={.265,.332,.26},snow={.47,.57,.58},
    reach={.19,.39,.32},attack={.44,.36,.20},danger={.42,.23,.19},flood={.22,.41,.44}}
local lingeringDeath={drown=true,fall=true,auraLost=true,fireTick=true}

function B.Draw(s,p,u,action,available,selected,aim,incoming,rank,emerging,defeated)
    local c=B.cells[p]
    local land=s.terrain[p]
    local _,_,marker=R.ScenarioMarker(s,p)
    local objective=I.ObjectSprite(s,p,marker)
    local scenery=I.TerrainSprite(s,p)
    local model=I.UnitModel(u)
    local pod=s.pod and s.pod.status=="field" and s.pod.pos==p
    local flood=marker=="water" or (s.scenario and s.scenario.sites[p]=="channel" and land~="building" and land~="water")
    local background=available and (action=="attack" and colors.attack or colors.reach) or
        (incoming and colors.danger) or (flood and colors.flood) or colors[land]
    if not background or land=="ground" and background==colors.ground then
        background=R.ScenarioById[s.scenarioId] and R.ScenarioById[s.scenarioId].winter and colors.snow or
            ((p+math.floor((p-1)/8))%2==0 and colors.ground or colors.alternate)
    end
    c.ground:SetColorTexture(unpack(background))
    c.slot=model or (pod and 13) or objective or scenery or (emerging and 26)
    sprite(c.underlay,land=="forest" and c.slot~=scenery and scenery)
    sprite(c.art,c.slot,nil,false,false,u and u.skin)
    c.art:SetAlpha(u and u.acted and .62 or 1)
    local detail=(model and (pod and 13 or objective)) or (emerging and 26)
    if detail==c.slot then detail=nil end
    sprite(c.item,detail)
    local fire=defeated and (land=="building" or s.ruins and s.ruins[p]) or s.fire[p] or u and u.burning
    sprite(c.status,fire and 14 or (s.smoke[p] and 15))
    c.mark:SetText(incoming and ("!"..(#incoming>1 and #incoming or "")) or (flood and "~" or ""))
    local web=R.WebAt(s,p,u)
    c.tag:SetText(rank and tostring(rank) or web and "П" or "")
    if rank then c.badge:Show() else c.badge:Hide() end
    c.life:SetText(u and (selected or u.hp<u.maxHp) and (u.hp.."/"..u.maxHp) or (web and rank and "П" or ""))
    if available and not c.slot then c.reach:Show() else c.reach:Hide() end
    if aim or selected then c.selection:Show() else c.selection:Hide() end
end

local isoEffects,planEffects={},{}
local function clearEffects(fx)
    for i=1,(fx.count or 0) do fx[i]:Hide() end
    fx.count=0
    for _,t in ipairs(fx.faded or {}) do t:SetAlpha(t.riftAlpha or 1) end
    fx.faded={}
end

local function dot(fx,layer,x,y,w,h,color)
    local n=fx.count+1
    local t=fx[n] or layer:CreateTexture(nil,"ARTWORK",nil,3)
    fx[n],fx.count=t,n
    anchor(t,layer,x,y,w,h)
    t:SetColorTexture(unpack(color)); t:Show()
end

local function isoEdge(c,p,slot,color)
    local index=outlines[slot]
    if not index then return end
    if not c.focus then
        local x,y=I.Center(p)
        c.focus=c.world:CreateTexture(nil,"ARTWORK",nil,6)
        c.focus:SetTexture(ART,"CLAMP","CLAMP","NEAREST")
        local scale=80/96
        c.focus:SetSize(128*scale,128*scale)
        c.focus:SetPoint("TOPLEFT",c.world,"TOPLEFT",x-64*scale,-y+90*scale)
    end
    local x,y=index%8/8,math.floor(index/8)/8
    c.focus:SetTexCoord(x,x+1/8,y,y+1/8)
    c.focus:SetVertexColor(unpack(color));c.focus:Show()
end

local function fade(fx,t,alpha)
    if t:IsShown() then
        fx.faded[#fx.faded+1]=t
        t:SetAlpha(alpha)
    end
end

-- Focus markers never intercept input. Source, actual impact and intervening cells use
-- the same projected centers and R.Threats results as the order list.
function I.SetFocus(s,enemyId,damaged)
    if not I.scene then return end
    local plan=I.TopView()
    local fx=plan and planEffects or isoEffects
    clearEffects(fx)
    local actor=s and enemyId and s.units[enemyId]
    if actor and (actor.hp<=0 or actor.removed or actor.team~="enemy") then actor=nil end
    local targets=actor and R.Threats(s,actor) or {}
    local affected=damaged or {}
    local visible={}
    if actor then
        visible[actor.pos]=true
        if not fx.layer then
            fx.layer=CreateFrame("Frame",nil,plan and B.frame or I.isoWorld)
            fx.layer:SetAllPoints(plan and B.frame or I.isoWorld)
            fx.layer:SetFrameLevel(I.scene:GetFrameLevel()+(plan and 2 or 16))
            fx.layer:EnableMouse(false)
        end
        for _,p in ipairs(targets) do
            local dir=R.Direction(actor.pos,p)
            local q=actor.pos
            while q~=p and dir do
                local nextPos=R.Step(q,dir)
                if not nextPos then break end
                local ax,ay=I.Center(q)
                local bx,by=I.Center(nextPos)
                for k=1,4 do
                    local f=k/5
                    dot(fx,fx.layer,ax+(bx-ax)*f,ay+(by-ay)*f,3.5,2.5,gold)
                end
                q=nextPos; visible[q]=true
            end
            local x,y=I.Center(p)
            dot(fx,fx.layer,x,y,7,3,gold); dot(fx,fx.layer,x,y,3,7,gold)
        end
    end
    local cells=plan and B.cells or I.cells
    for p,c in ipairs(cells) do
        if c.focus then c.focus:Hide() end
        if s and (affected[p] or actor and actor.pos==p) then
            local _,_,marker=R.ScenarioMarker(s,p)
            local n=affected[p] and (s.buildings[p] and I.TerrainSprite(s,p) or I.ObjectSprite(s,p,marker))
                or I.UnitModel(actor)
            if plan then sprite(c.focus,n,affected[p] and red or orange,true)
            else isoEdge(c,p,n,affected[p] and red or orange) end
        elseif actor and not plan and not visible[p] then
            local x,y=I.Center(p)
            fade(fx,c.arrow,.28)
            fade(fx,c.rank.bg,.32)
            fade(fx,c.rank.label,.45)
            fade(fx,c.hp.bg,.32)
            for _,segment in ipairs(c.hp.segments) do fade(fx,segment,.38) end
            for q in pairs(visible) do
                local tx,ty=I.Center(q)
                if y>ty and y-ty<=42 and math.abs(x-tx)<=42 then
                    fade(fx,c.scenery,.25)
                    fade(fx,c.unit,.38)
                    fade(fx,c.unitOutline,.18)
                    fade(fx,c.crewOutline,.18)
                    fade(fx,c.objective,.30)
                    break
                end
            end
        end
    end
end

function B.ClearAnimation()
    if not B.frame then return end
    if B.concealed then B.concealed:Show(); B.concealed=nil end
    if B.concealedLife then B.concealedLife:Show(); B.concealedLife=nil end
    B.mover:Hide(); B.mover:SetAlpha(1); B.moverLife:Hide(); B.flash:Hide(); B.ammo:Hide()
    for i=1,B.tether.count or 0 do B.tether[i]:Hide() end
    B.tether.count=0
    B.frame:SetAlpha(1)
    B.beat=nil
end

local function movingPiece(frame)
    local e,view=frame.event,frame.before
    if e.kind=="move" or e.kind=="push" then
        -- A lethal hit removes the insect from UnitAt before the recorded push.
        local u=view.units[e.id]
        if u and u.pos==e.from then return I.UnitModel(u), R.UnitAt(view,e.from)==u,u end
    elseif view.scenario and view.scenario.props[e.from] then
        local _,_,marker=R.ScenarioMarker(view,e.from)
        return I.ObjectSprite(view,e.from,marker), true
    end
end

local function tether(ax,ay,bx,by)
    local count=math.max(1,math.ceil(math.sqrt((bx-ax)^2+(by-ay)^2)/4))
    local color={.79,.83,.80,.97}
    for i=0,count do
        local f=i/count
        dot(B.tether,B.frame,ax+(bx-ax)*f,ay+(by-ay)*f,4,2,color)
    end
end

function B.Animate(frame,t)
    local e=frame.event
    if B.beat~=frame then
        B.ClearAnimation(); B.beat=frame
        if e.kind=="crystalTaken" then I.CrystalNotice(e.pos) end
    end
    local p=e.pos or e.to or e.from or e.left or e.targets and e.targets[1]
    if e.kind=="arrival" or e.kind=="rewind" then
        B.frame:SetAlpha(1-.65*math.sin(t*math.pi)); return
    end
    if not p then return end
    local x,y=B.Center(p)
    B.ammo:Hide()
    for i=1,B.tether.count or 0 do B.tether[i]:Hide() end
    B.tether.count=0
    if e.kind=="move" or e.kind=="push" or e.kind=="supportMove" or e.kind=="train" then
        local path=e.path or {e.from,e.to}
        if #path<2 then path={e.from,e.to} end
        local progress=R.Replay.Movement(t)*(#path-1)
        local i=math.min(#path-1,1+math.floor(progress))
        local ax,ay=B.Center(path[i])
        local bx,by=B.Center(path[i+1])
        local f=progress-i+1
        local model,drawn,unit=movingPiece(frame)
        if model then
            local source=B.cells[e.from]
            if drawn and source.slot==model then
                B.concealed=source.art;source.art:Hide()
            end
            local mx,my=ax+(bx-ax)*f,ay+(by-ay)*f
            local lift=e.style=="judoThrow" and 14*math.sin(math.pi*t) or 0
            anchor(B.mover,B.frame,mx,my-lift,40,40)
            sprite(B.mover,model,nil,false,false,unit and unit.skin)
            if e.style=="hookPull" or e.style=="hookSelf" then
                local source=e.sourceId and frame.before.units[e.sourceId]
                local origin=e.style=="hookSelf" and e.anchor or source and source.pos
                if origin then
                    local ox,oy=B.Center(origin)
                    tether(ox,oy,mx,my)
                end
            end
            if drawn and unit and unit.hp>0 and unit.hp<unit.maxHp then
                B.concealedLife=source.life;source.life:Hide()
                anchor(B.moverLife,B.frame,mx,my+14,36,12)
                B.moverLife:SetText(unit.hp.."/"..unit.maxHp)
                B.moverLife:Show()
            end
        end
        return
    elseif e.kind=="crystalFall" then
        B.concealed=B.cells[p].art
        B.concealed:Hide()
        anchor(B.mover,B.frame,x,y-65*(1-t)*(1-t),36,36)
        sprite(B.mover,t<.68 and 104 or t<.83 and 107 or t<.93 and 109 or 111)
        return
    elseif e.kind=="impact" and e.id and lingeringDeath[e.style] then
        local before,after=frame.before.units[e.id],frame.after.units[e.id]
        if before and before.team=="enemy" and before.pos==p and after and after.hp<=0 then
            anchor(B.mover,B.frame,x,y,40,40)
            sprite(B.mover,I.UnitModel(before))
            B.mover:SetAlpha(1-R.Replay.Movement(t))
        end
    elseif e.kind=="strike" and e.from and e.to then
        local ax,ay=B.Center(e.from)
        local unit=e.id and frame.before.units[e.id]
        local times=R.Replay.Timing
        local at=times[e.style] or times.shot
        if unit and unit.team=="mech" and not e.crew then
            local pose=I.AttackPose(unit.kind,t,at)
            if pose then
                B.concealed=B.cells[e.from].art
                B.concealed:Hide()
                anchor(B.mover,B.frame,ax,ay,40,40)
                I.AttackThumbnail(B.mover,unit.kind,pose,x>ax,unit.skin)
            end
        end
        local flight=math.max(0,math.min(1,(t-at)/(1-at)))
        x,y=ax+(x-ax)*flight,ay+(y-ay)*flight
        if e.style=="boulder" and flight>0 then
            local lift=26*4*flight*(1-flight)
            anchor(B.ammo,B.frame,x,y-lift-5,56,56)
            sprite(B.ammo,184)
            return
        elseif e.style=="hook" and flight>0 then
            tether(ax,ay,x,y)
            anchor(B.ammo,B.frame,x,y-10,52,52)
            sprite(B.ammo,191,nil,false,x<ax)
            return
        end
    end
    local w=5+8*math.sin(t*math.pi)
    anchor(B.flash,B.frame,x,y,w,w)
    B.flash:SetAlpha(.9*math.sin(t*math.pi));B.flash:Show()
end
