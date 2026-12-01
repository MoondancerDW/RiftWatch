-- Run in a fresh Lua 5.1 process from the project root: lua5.1 tests/ui.lua
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local name = line:match("^([%w_]+%.lua)")
    if name then dofile("RiftWatch/"..name) end
end
AddonLoaded()

local R = RiftWatch
local function visible(f)
    while f do
        if not f.shown then return false end
        f = f.parent
    end
    return true
end

local function findButton(caption, prefix)
    local best
    for _, f in ipairs(Frames) do
        local text = f.caption and f.caption.text
        if text and (text == caption or (prefix and text:sub(1,#caption)==caption))
            and visible(f) and f.enabled and (not best or f:GetFrameLevel()>best:GetFrameLevel()) then
            best = f
        end
    end
    assert(best, "missing active button: "..caption)
    return best
end

local function click(caption,prefix)
    local button=findButton(caption,prefix)
    MockCursorAt(button,button:GetWidth()/2,button:GetHeight()/2)
    if button.scripts.OnMouseDown then button.scripts.OnMouseDown(button,"LeftButton") end
    if button.scripts.OnMouseUp then button.scripts.OnMouseUp(button,"LeftButton") end
    button:Click()
end
local function soundCaption(enabled)
    return enabled and "Звук: вкл." or "Звук: выкл."
end
local function toggleSound()
    local wasEnabled=R.Audio.Enabled()
    local caption=soundCaption(wasEnabled)
    local toggle=findButton(caption)
    click(caption)
    assert(R.Audio.Enabled()==(not wasEnabled))
    assert(findButton(soundCaption(not wasEnabled))==toggle)
    assert(GameTooltip:IsShown() and GameTooltip:IsOwned(toggle),"audio hint unavailable")
end
local function settleAnimation()
    for _=1,120 do MockTick(0.08) end
end
local function positions(s, id)
    local free = {}
    for p=1,64 do
        if s.deploy[p] and not R.UnitAt(s,p) and s.terrain[p]~="water" then free[#free+1] = p end
    end
    return free[math.ceil(#free*id/4)], free
end

-- The reference and authored layout pools can generate different positions for one
-- seed. Find a first turn with a field pod and a mech able to move and fire.
local seed, drops
for n=1,128 do
    local s, trial = R.New(n), {}
    for id=1,3 do
        trial[id] = positions(s,id)
        assert(R.Deploy(s,id,trial[id]))
    end
    assert(R.ConfirmDeployment(s))
    if s.pod and next(R.Reachable(s,s.units[1])) and next(R.AttackTargets(s,s.units[1])) then
        seed,drops=n,trial
        break
    end
end
assert(seed)
R.state=nil
-- The UI plans the shard roll from the account, independently of the map code.
R.Workshop.Supply()
RiftWatchWorkshopDB.rng=1
SlashCmdList.RIFTWATCH(tostring(seed))
assert(R.Iso.ordersLocked,"new battle should animate the arrival")
for _=1,25 do MockTick(.06) end
assert(not R.Iso.ordersLocked)
local board, cells = assert(RiftWatchIsoInput), R.Iso.cells
assert(#cells==64 and R.Iso.scene:GetWidth()==640 and R.Iso.scene:GetHeight()==320)
assert(R.Iso.viewport.clipsChildren and board.mouseWheel)
local function mapCursor(x,y,dispatch)
    local sx,sy,sw=MockBounds(R.Iso.scene,board)
    MockCursorAt(board,sx+x*sw/640,sy+y*sw/640,dispatch)
end
assert(board.scripts.OnClick and board.scripts.OnEnter and board.scripts.OnLeave)
assert(board.registeredClicks[1]=="LeftButtonUp" and board.registeredClicks[2]=="RightButtonUp")
local function center(p)
    local col,row = (p-1)%8, math.floor((p-1)/8)
    return 320+(col-row)*40, 20+(col+row)*20
end
-- Exact mathematical ties have a stable owner. Also test the four outer
-- vertices and points just beyond them independently of the screen bounds.
for _,v in ipairs({{320,0,1,0,-1},{640,160,8,1,0},{320,320,64,0,1},{0,160,57,-1,0}}) do
    assert(R.Iso.Pick(v[1],v[2])==v[3])
    assert(R.Iso.Pick(v[1]+v[4]*0.001,v[2]+v[5]*0.001)==nil)
end
local function hoverTile(p)
    local x,y=center(p)
    mapCursor(x,y)
end
local function clickTile(p,which)
    hoverTile(p)
    board.scripts.OnMouseDown(board,which or "LeftButton")
    board.scripts.OnMouseUp(board,which or "LeftButton")
    board:Click(which)
end
local function coord(p)
    return string.char(65+(p-1)%8)..(math.floor((p-1)/8)+1)
end
local function checkHover(p)
    assert(GameTooltip:IsShown(), "missing hover over "..coord(p))
    assert(cells[p].hover:IsShown() and board.scripts.OnUpdate, "pointer polling or highlight missing")
    local title=GameTooltip.lines[1][1]
    assert(title:sub(1,2)==coord(p), "hovered "..title.." at "..coord(p))
end

local s = R.state
-- Texture frame levels are the occlusion mechanism. The entire floor must
-- be below the units and terrain props, with both world axes ordered by depth.
-- Readouts and hover stay above even the frontmost prop, below the mouse input.
local topFloor,backWorld,frontWorld=-math.huge,math.huge,-math.huge
local hud=cells[1].rank.bg.parent
assert(not hud.mouseEnabled)
for p,c in ipairs(cells) do
    local floor=c.ground.parent
    local world=c.unit.parent
    assert(not floor.mouseEnabled and not world.mouseEnabled)
    assert(c.fill.parent==floor and c.range.parent==floor and c.emerge.parent==floor)
    assert(c.scenery.parent==world and c.pod.parent==world and c.status.parent==world)
    assert(c.scenery.sub<c.unit.sub and c.unit.sub<c.status.sub)
    assert(c.selection.parent==floor and c.threat.parent==floor and c.hover.parent==floor)
    assert(c.hazard.parent==floor and c.arrow.parent==hud)
    assert(c.selection.sub<c.threat.sub and c.threat.sub<c.hazard.sub and c.hazard.sub<c.hover.sub)
    for _,badge in ipairs({c.rank,c.incoming}) do
        assert(badge.bg.parent==hud and badge.label.parent==hud,"readout can be occluded by scenery")
        assert(badge.bg.layer=="ARTWORK" and badge.bg.sub>c.hover.sub and badge.label.layer=="OVERLAY",
            "readout must remain legible above the hover effect")
    end
    assert(c.hp.bg.parent==hud and c.hp.bg.layer=="ARTWORK" and not c.hp.label)
    assert(#c.hp.segments==4)
    for _,segment in ipairs(c.hp.segments) do
        assert(segment.parent==hud and segment.layer=="OVERLAY","HP lost its dedicated foreground band")
    end
    topFloor=math.max(topFloor,floor:GetFrameLevel())
    backWorld=math.min(backWorld,world:GetFrameLevel())
    frontWorld=math.max(frontWorld,world:GetFrameLevel())
    for _,nearer in ipairs({p%8~=0 and p+1 or false,p<=56 and p+8 or false}) do
        if nearer then
            assert(cells[nearer].unit.parent:GetFrameLevel()>world:GetFrameLevel())
            assert(cells[nearer].ground.parent:GetFrameLevel()>floor:GetFrameLevel())
        end
    end
end
assert(topFloor<backWorld and frontWorld<hud:GetFrameLevel() and hud:GetFrameLevel()<board:GetFrameLevel())
-- Trace the actual destination passed by the frame's click callback. A
-- rejected deployment keeps the board unchanged while checking every tile.
local deploy, picked = R.Deploy, nil
R.Deploy=function(_,_,p)
    picked=p
    return false,"Проверка координат."
end
local savedWindow,savedParent = RiftWatchWindow.scale or 1,UIParent.scale or 1
for _, scales in ipairs({{1,1},{0.75,0.8}}) do
    UIParent:SetScale(scales[1])
    RiftWatchWindow:SetScale(scales[2])
    for p=1,64 do
        local x,y=center(p)
        local actualX,actualY=R.Iso.Center(p)
        assert(actualX==x and actualY==y and R.Iso.Pick(x,y)==p)
        picked=nil
        clickTile(p)
        assert(picked==p, "clicked wrong tile at "..coord(p))
        checkHover(p)
        for _,other in ipairs({p%8~=0 and p+1 or false, p<=56 and p+8 or false}) do
            if other then
                local ox,oy=center(other)
                assert(R.Iso.Pick((x+ox)/2,(y+oy)/2)==other,"edge tie picked the rear tile")
                for _,t in ipairs({0.49,0.51}) do
                    mapCursor(x+(ox-x)*t,y+(oy-y)*t)
                    local expected=t<0.5 and p or other
                    checkHover(expected)
                    picked=nil
                    board:Click()
                    assert(picked==expected, "misrouted sloped-edge click")
                end
            end
        end
        local col,row=(p-1)%8,math.floor((p-1)/8)
        local outer={
            {col==0,-40,-20}, {col==7,40,20},
            {row==0,40,-20}, {row==7,-40,20},
        }
        for _,edge in ipairs(outer) do
            if edge[1] then
                mapCursor(x+edge[2]*0.49,y+edge[3]*0.49)
                checkHover(p)
                mapCursor(x+edge[2]*0.51,y+edge[3]*0.51)
                assert(not GameTooltip:IsShown(),"hover leaked across the perimeter at "..coord(p))
                picked=nil
                board:Click()
                assert(picked==nil,"perimeter click leaked into "..coord(p))
            end
        end
    end
    -- Input rectangles also contain four empty triangular regions. They
    -- must release a tile hover and never forward that click to the engine.
    for _,point in ipairs({{1,1},{639,1},{1,319},{639,319}}) do
        hoverTile(28)
        mapCursor(point[1],point[2])
        assert(not GameTooltip:IsShown() and R.Iso.Pick(point[1],point[2])==nil)
        picked=nil
        board:Click()
        assert(picked==nil,"corner outside the diamond issued a command")
    end
    hoverTile(11)
    local x,y=center(41)
    mapCursor(x,y,false)
    picked=nil
    board:Click()
    assert(picked==41,"click reused a stale hover")
    hoverTile(20)
    MockCursorAt(board,-4,60)
    assert(not GameTooltip:IsShown(),"tooltip remained when crossing the input frame edge")
    assert(not cells[20].hover:IsShown() and not board.scripts.OnUpdate)
end
UIParent:SetScale(savedParent)
RiftWatchWindow:SetScale(savedWindow)
-- A right-drag preserves the addressed cell and consumes its button-up click.
local function cameraSample()
    local x,y,w=MockBounds(R.Iso.scene,board)
    return x,y,w
end
local homeX,homeY,homeW=cameraSample()
local focus=36
local mx,my=center(focus)
local fx,fy=homeX+mx,homeY+my
MockCursorAt(board,fx,fy)
board.scripts.OnMouseWheel(board,1)
local zx,zy,zw=cameraSample()
assert(zw>homeW and math.abs(zx+mx*zw/homeW-fx)<0.001 and math.abs(zy+my*zw/homeW-fy)<0.001)
checkHover(focus)
board.scripts.OnMouseDown(board,"RightButton")
MockCursorAt(board,fx+36,fy-22)
board.scripts.OnMouseUp(board,"RightButton")
picked=nil; board:Click("RightButton"); assert(not picked)
local px,py,pw=cameraSample()
assert(math.abs(px-zx-36)<0.001 and math.abs(py-zy+22)<0.001 and pw==zw)
checkHover(focus)
picked=nil; board:Click(); assert(picked==focus)
MockCursorAt(board,-1,board:GetHeight()/2,false); picked=nil; board:Click(); assert(not picked)
click("-"); click("+"); click("Сброс")
local rx,ry,rw=cameraSample()
assert(math.abs(rx-homeX)<0.001 and math.abs(ry-homeY)<0.001 and rw==homeW)

-- The grab button also acts as a handle on its own. A release over a
-- playable cell must never send a move or placement to the game.
do
    local hand=findButton("Сдвиг")
    MockCursorAt(hand,8,8)
    hand.scripts.OnMouseDown(hand,"LeftButton")
    local hx,hy=MockBounds(hand,board)
    MockCursorAt(board,hx+8-27,hy+8+35)
    MockTick(.05)
    local x,y=cameraSample()
    assert(math.abs(x-homeX+27)<0.001 and math.abs(y-homeY-35)<0.001)
    hand.scripts.OnMouseUp(hand,"LeftButton")
    hoverTile(focus); picked=nil; board:Click()
    assert(not picked,"release from camera handle issued a game command")
    -- A short click enables grabbing anywhere on the board with the left
    -- button. A missed release outside is recovered by mouse-state polling.
    click("Сдвиг")
    hoverTile(focus); assert(not cells[focus].hover:IsShown())
    local old=IsMouseButtonDown
    local held=true
    IsMouseButtonDown=function(which) return which=="LeftButton" and held end
    board.scripts.OnMouseDown(board,"LeftButton")
    MockCursorAt(board,fx+63,fy+62)
    MockTick(.05)
    local movedX,movedY=cameraSample()
    assert(movedX~=x or movedY~=y)
    MockCursorAt(board,-1,fy)
    held=false; MockTick(.05)
    assert(not board.scripts.OnUpdate,"grab continued polling after release outside the board")
    IsMouseButtonDown=old
    picked=nil; clickTile(focus); assert(not picked)
    click("Сдвиг"); click("Сброс"); clickTile(focus)
    assert(picked==focus,"disabling hand mode did not return control to deployment")
end

-- A shoreline belongs to the water tile. Internal seams, drop-offs, and
-- the open boundary stay clear even as the same cell floods and dries.
do
    local terrain={}
    for i=1,64 do terrain[i]=s.terrain[i]; s.terrain[i]="ground" end
    s.terrain[1],s.terrain[2],s.terrain[9]="water","water","chasm"
    R.Iso.Draw(s,1); R.Iso.Draw(s,2)
    for dir=1,4 do
        local e=cells[1].shore[dir]
        assert(not e or not e:IsShown())
        e=cells[2].shore[dir]
        if dir==2 or dir==3 then
            assert(e and e:IsShown() and e.fillTarget==cells[2].ground and e.layer=="BORDER")
            assert(e.uv[1]==(dir-1)/4 and e.uv[2]==dir/4)
        else assert(not e or not e:IsShown()) end
    end
    s.terrain[2]="ground"; R.Iso.Draw(s,2)
    for _,e in pairs(cells[2].shore) do assert(not e:IsShown()) end
    for p=1,64 do s.terrain[p]=terrain[p] end
    R.Iso.Draw(s,1,R.UnitAt(s,1)); R.Iso.Draw(s,2,R.UnitAt(s,2))
end

-- A disabled weapon in deployment still reveals the selected mech's capabilities.
local fireButton
for _,f in ipairs(Frames) do if f.caption and f.caption.text=="Орудие" then fireButton=f end end
assert(fireButton and not fireButton:IsEnabled() and fireButton.motionWhileDisabled)
MockCursorAt(fireButton,4,4)
assert(GameTooltip:IsOwned(fireButton) and GameTooltip.lines[2][1]:find("Урон 2",1,true))
R.Deploy=deploy
for _, p in ipairs(drops) do clickTile(p) end
assert(s.phase=="deploy")
local free = positions(s,2)
clickTile(drops[1]); clickTile(free); assert(s.units[1].pos==free)
clickTile(drops[1]); assert(s.units[1].pos==drops[1])
click("Начать бой")
settleAnimation()
assert(s.phase=="player" and s.pod and cells[s.pod.pos].pod:IsShown())
toggleSound(); toggleSound()
local function checkHealth(bar,u)
    assert(bar.bg:IsShown()==(u~=nil),"HP background missing or displayed on empty terrain")
    for i,segment in ipairs(bar.segments) do
        assert(segment:IsShown()==(u~=nil and i<=u.maxHp),"incorrect number of HP segments")
        if u and i<=u.maxHp then
            local color=assert(segment.rgba)
            local red,green,blue=color[1],color[2],color[3]
            if i>u.hp then
                assert(math.max(red,green,blue)<0.4,"lost HP is displayed as healthy")
            elseif u.team=="enemy" then
                assert(red>green and red>blue and red>0.5,"enemy HP must be red")
            else
                assert(green>red and green>blue and green>0.5,"mech HP must be green")
            end
        end
    end
end
for p=1,64 do checkHealth(cells[p].hp,R.UnitAt(s,p)) end
for _,u in ipairs(s.units) do
    if u.pos and u.hp>0 then
        local c=cells[u.pos]
        assert(c.unit:IsShown())
        hoverTile(u.pos)
        local hpText=u.hp.." / "..u.maxHp
        local hasHP=false
        for _,line in ipairs(GameTooltip.lines) do
            if line[1]:find(hpText,1,true) then hasHP=true end
        end
        assert(hasHP,"tooltip missing precise HP for "..u.kind)
        if u.intent then
            assert(c.arrow:IsShown() and c.rank.label:IsShown() and tonumber(c.rank.label:GetText()))
        end
    end
end
-- Render partially damaged combatants through the same scene drawing entry
-- point. Include the fourth HP from a psion buff and a disabled mech wreck.
for _,sample in ipairs({
    {kind="firefly",team="enemy",maxHp=4,hp=3},
    {kind="combat",team="mech",maxHp=3,hp=1},
    {kind="combat",team="mech",maxHp=3,hp=0},
}) do
    R.Iso.Draw(s,1,sample)
    checkHealth(cells[1].hp,sample)
end
R.Iso.Draw(s,1,R.UnitAt(s,1))

click("Правила")
do
    local scroll=assert(RiftWatchOrderScroll)
    local body
    for _,f in ipairs(Frames) do
        if f.parent==scroll and f.text and f.text:find("Ты управляешь тремя",1,true)==1 then body=f end
    end
    assert(scroll:IsShown() and body and body.text:find("под удар вместо здания.",1,true))
    assert(body:GetStringHeight()>scroll:GetHeight())
    click("Вниз")
    assert(body.anchor[5]>0)
    scroll.scripts.OnMouseWheel(scroll,-100)
    assert(body.anchor[5]+scroll:GetHeight()>=body:GetStringHeight())
    click("Закрыть")
end
click("Очерёдность ходов"); assert(visible(RiftWatchSideOrders)); click("Отряд и задания")
click("Журнал"); click("Закрыть")
click("Новая игра"); click("Отмена"); assert(R.state==s)
local start = s.units[1].pos
local move = next(R.Reachable(s,s.units[1]))
clickTile(move); assert(s.units[1].pos==move)
assert(R.Iso.ordersLocked and board:IsEnabled() and board.mouseEnabled)
toggleSound(); toggleSound()
assert(R.Iso.ordersLocked and findButton("Пропустить анимацию"),"sound toggle ended playback")
SlashCmdList.RIFTWATCH("new 30")
assert(R.state==s and s.units[1].pos==move)
MockTick(0.05)
click(">>")
assert(RiftWatchFastForward and R.Replay.Fast())
assert(board:IsEnabled() and board.mouseEnabled and cells[move].unit:IsShown())
click("Отменить шаг"); assert(s.units[1].pos==start)
clickTile(move); assert(s.units[1].pos==move and board:IsEnabled(),"instant mode left an animation lock")
SlashCmdList.RIFTWATCH(""); SlashCmdList.RIFTWATCH("")
assert(R.Replay.Fast() and board:IsEnabled())
click(">>"); assert(not R.Replay.Fast())
click("Отменить шаг"); assert(s.units[1].pos==start)
settleAnimation()
click("Орудие")
local target = next(R.AttackTargets(s,s.units[1]))
hoverTile(target); checkHover(target); assert(#GameTooltip.lines>=3)
clickTile(target); assert(not s.units[1].acted)
clickTile(target,"RightButton"); assert(not s.units[1].acted)
hoverTile(target)
for _,line in ipairs(GameTooltip.lines) do assert(line[1]~="Прогноз","right-click left the weapon armed") end
click("Орудие"); clickTile(target)
click("Подтвердить удар",true); assert(s.units[1].acted)
assert(R.Iso.ordersLocked)
SlashCmdList.RIFTWATCH("")
assert(not RiftWatchWindow:IsShown() and board:IsEnabled())
SlashCmdList.RIFTWATCH("")
assert(RiftWatchWindow:IsShown() and R.state==s and s.units[1].acted)
click("Вернуть начало хода"); click("Перемотать")
assert(s.resetUsed and not s.units[1].acted)
assert(R.Iso.ordersLocked,"rewind should show the previous board before restoring the checkpoint")
settleAnimation()
local turns=0
while s.phase=="player" do
    local before=s.turn
    click("Завершить ход")
    if s.phase=="player" and s.turn==before then click("Завершить ход") end
    settleAnimation()
    turns=turns+1; assert(turns<=s.turns)
end
assert(s.phase=="won" or s.phase=="lost")
click("Повторить эту карту"); click("Высадиться")
assert(R.state.phase=="deploy" and R.state.seed==seed)
settleAnimation()
local stopAll,stops=R.Audio.StopAll,0
R.Audio.StopAll=function(...) stops=stops+1; return stopAll(...) end
SlashCmdList.RIFTWATCH(""); assert(not RiftWatchWindow:IsShown())
R.Audio.StopAll=stopAll
assert(stops>0,"closing an idle board left lingering encounter audio")
local previousSound=R.Audio.Enabled()
R.Audio.SetEnabled(not previousSound)
SlashCmdList.RIFTWATCH(""); assert(RiftWatchWindow:IsShown())
assert(findButton(soundCaption(not previousSound)),"sound state did not synchronise on show")
toggleSound(); assert(R.Audio.Enabled()==previousSound)
-- Launch every named mission through the selector rather than the rules API.
local supported=false
for _,spec in ipairs(R.Scenarios) do
    if not spec.requiresVictories then
    local before=R.state
    click("Новая игра"); click(spec.name)
    for _,f in ipairs(Frames) do
        if f.kind=="EditBox" and visible(f) then f:SetText(spec.id=="battery" and "3" or "30") end
    end
    assert(R.state==before,"selecting a card must wait for confirmation")
    click("Заменить миссию")
    settleAnimation()
    assert(R.state.scenarioId==spec.id)
    for p=1,64 do
        local label=R.ScenarioMarker(R.state,p)
        if label then
            local channel=R.state.scenario.sites[p]=="channel"
            if channel then
                assert(cells[p].floodTint and cells[p].floodTint:IsShown()
                    and not cells[p].objective:IsShown(),label)
            else
                assert(cells[p].objective:IsShown() or cells[p].unitMark:IsShown() or cells[p].hazard:IsShown()
                    or cells[p].floodTint and cells[p].floodTint:IsShown(),label)
            end
            hoverTile(p)
            local found=false
            for _,line in ipairs(GameTooltip.lines) do if line[1]==R.DisplayText(label) then found=true end end
            assert(found,"missing marker tooltip: "..label)
        end
    end
    if spec.id=="battery" then
        for id=1,3 do local p=positions(R.state,id); clickTile(p) end
        click("Начать бой"); settleAnimation()
        local field=R.state
        local from=next(field.scenario.props)
        local dest=assert(next(R.ScenarioSupportMoves(field,from)))
        local target=assert(next(R.ScenarioSupportTargets(field)))
        local function selectedTitle()
            for _,f in ipairs(Frames) do
                if f.parent==RiftWatchWindow and f.anchor and f.anchor[5]==-344 and visible(f) then
                    return f:GetText()
                end
            end
        end
        clickTile(from); clickTile(field.units[2].pos)
        assert(selectedTitle()==R.Names.cannon and not field.units[2].acted)
        clickTile(from); click("Орудие"); clickTile(field.units[2].pos)
        assert(selectedTitle()==R.Names.cannon and field.scenario.shots==0)
        clickTile(from); clickTile(dest); settleAnimation()
        assert(not field.scenario.props[from] and field.scenario.props[dest].movedTurn==field.turn)
        click("Отменить шаг"); settleAnimation()
        assert(field.scenario.props[from].hp==2 and not field.scenario.props[dest])
        clickTile(from,"RightButton")
        click("Поддержка"); clickTile(target); assert(field.scenario.shots==0)
        click("Подтвердить удар",true); settleAnimation()
        assert(field.scenario.shots==1 and not R.ScenarioCanSupport(field))
        supported=true
    end
    end
end
assert(supported,"battery support must be reachable through the UI")
click("Новая игра"); click("Случайная"); click("Заменить миссию")
settleAnimation()
assert(R.ScenarioById[R.state.scenarioId])
-- A real, final punch through the weapon UI destroys one house. All the
-- other homes and the ruin of this one catch visual fire after the replay.
do
    local banner=assert(RiftWatchDefeatBanner)
    local report=assert(RiftWatchBattleReport)
    local function verifyReport(state)
        local score=assert(R.Score(state))
        assert(report:IsShown() and report.grade:GetText()==score.grade)
        assert(report.grade.color[1]==score.color[1] and report.grade.color[2]==score.color[2]
            and report.grade.color[3]==score.color[3])
        assert(report.total:GetText()==score.total.." / "..score.maxTotal and #score.rows==#report.rows)
        for i,entry in ipairs(score.rows) do
            local row=report.rows[i]
            assert(visible(row)==(entry.max>0) and row.label:GetText()==R.DisplayText(entry.label))
            assert(row.detail:GetText()==R.DisplayText(entry.detail or ""))
            assert(row.points:GetText():match("^"..entry.points.." / "))
        end
        assert(findButton("Повторить эту карту"),"result panel hid replay")
    end
    assert(banner.title:GetText()=="Поражение" and banner.title.font>=70)
    assert(banner:GetWidth()>=RiftWatchWindow:GetWidth()*.95 and not banner.mouseEnabled)
    for _,skip in ipairs({false,true}) do
        local doomed=R.New(30,"defense")
        doomed.phase,doomed.losses,doomed.gridDefense="player",2,0
        doomed.units[1].pos,doomed.units[2].pos,doomed.units[3].pos=36,42,43
        for i=4,#doomed.units do doomed.units[i].pos=nil end
        for _,p in ipairs({10,36,37}) do
            doomed.mountains[p],doomed.ice[p]=nil,nil
            doomed.terrain[p],doomed.buildings[p]="building",1
        end
        doomed.terrain[36],doomed.buildings[36]="ground",nil
        SlashCmdList.RIFTWATCH(""); SlashCmdList.RIFTWATCH("")
        assert(not banner:IsShown())
        clickTile(36); click("Орудие"); clickTile(37); click("Подтвердить удар",true)
        assert(doomed.phase=="lost" and doomed.ruins[37] and R.Iso.ordersLocked)
        for i=1,120 do
            if not R.Iso.ordersLocked then break end
            assert(not banner:IsShown() and not report:IsShown())
            for p=1,64 do assert(not cells[p].blaze:IsShown()) end
            if skip then click("Пропустить анимацию") else MockTick(.06) end
        end
        assert(banner:IsShown() and not R.Iso.ordersLocked and findButton("Новая игра"))
        verifyReport(doomed)
        assert(banner.losses:GetText():match("^Потери%s+3 / 3$"))
        for p=1,64 do
            local district=doomed.terrain[p]=="building" or doomed.ruins[p]==true
            assert(cells[p].blaze:IsShown()==district and not doomed.fire[p])
            if district then assert(cells[p].blaze.riftSlot==14) end
        end
        SlashCmdList.RIFTWATCH(""); SlashCmdList.RIFTWATCH("")
        assert(banner:IsShown() and cells[37].blaze:IsShown())
        click("Новая игра"); click("Высадиться")
        settleAnimation()
        assert(R.state.phase=="deploy" and not banner:IsShown() and not report:IsShown() and not cells[10].blaze:IsShown())
        local tasks=assert(RiftWatchAdditionalObjectives)
        assert(visible(tasks),"objectives should be visible at deployment")
    end
    R.state.phase="won"; R.state.ruins[37]=true
    R.state.pod={status="collected"}  -- A second task makes the five-row battle report overflow.
    SlashCmdList.RIFTWATCH(""); SlashCmdList.RIFTWATCH("")
    assert(not banner:IsShown())
    verifyReport(R.state)
    local victory=assert(RiftWatchVictoryBanner)
    assert(victory:IsShown() and victory.title:GetText()=="Победа!" and victory.alpha==0)
    assert(victory.region.color[1]==R.Score(R.state).color[1])
    MockTick(.24); assert(victory.alpha>0 and victory.alpha<1)
    MockTick(.6); assert(victory.alpha==1 and not victory.scripts.OnUpdate)
    assert(not report.tasks and report.goals[1] and visible(report.goals[1]))
    assert(report.offset==0 and report.down:IsEnabled())
    report.scripts.OnMouseWheel(report,-1)
    assert(report.offset>0 and report.up:IsEnabled())
    report.up:Click(); assert(report.offset==0)
    for i=1,20 do if report.down:IsEnabled() then report.down:Click() end end
    assert(report.offset>0 and not report.down:IsEnabled())
    local nextWin=R.New(19,"beacons")
    nextWin.phase="won"
    SlashCmdList.RIFTWATCH(""); SlashCmdList.RIFTWATCH("")
    assert(report.offset==0 and victory.alpha==0 and report.goals[1]:IsShown())
    assert(report.goals[1].label:GetText()==R.DisplayText(R.ObjectiveReport(nextWin)[1].label))
    for p=1,64 do assert(not cells[p].blaze:IsShown()) end
end
-- Real chart, selection and orders for a scheduled rocket launch.
do
    local field=R.New(2,"beacons")
    field.phase,field.turn="player",2
    for p=1,64 do field.terrain[p],field.buildings[p]="ground",nil end
    for _,u in ipairs(field.units) do u.pos=nil end
    local mech,ally,bug,far=field.units[1],field.units[2],field.units[4],field.units[5]
    mech.pos,ally.pos,field.units[3].pos=35,43,48
    bug.kind,bug.pos,bug.hp,bug.maxHp,bug.intent="scorpion",36,3,3,{dir=4}
    far.pos,far.intent=10,nil
    field.spawns,field.queued={9},{[9]="hornet"}
    field.units[3].burning=true
    R.ScenarioStartTurn(field)
    SlashCmdList.RIFTWATCH(""); SlashCmdList.RIFTWATCH("")
    click("Очерёдность ходов")
    local list=assert(RiftWatchSideOrders)
    local function entries()
        local rows={}
        for _,f in ipairs(Frames) do if f.parent==list and visible(f) and f.entry then rows[#rows+1]=f end end
        return rows
    end
    local rows=entries()
    assert(visible(list) and list.mouseWheel and rows[1].title.text=="Огонь")
    assert(rows[2].entry.id==bug.id and rows[2].detail.text:find(R.Names.combat.." (C5)",1,true))
    assert(rows[3].entry.id==far.id and rows[3].detail.text:find("атака не запланирована",1,true))
    assert(rows[4].title.text=="Пуск ракеты" and rows[5].title.text=="Выход роя")
    rows[2].scripts.OnEnter(rows[2])
    assert(cells[bug.pos].focus:IsShown(),"pointing at the name must outline its silithid on the board")
    rows[2].scripts.OnLeave(rows[2])
    assert(not cells[bug.pos].focus:IsShown())
    list.scripts.OnMouseWheel(list,-20)
    local last=entries()
    assert(last[#last].title.text=="Ход отряда")
    local function scrollButton(label)
        for _,f in ipairs(Frames) do if f.parent==list and f.caption and f.caption.text==label then return f end end
    end
    assert(not scrollButton("Вниз"):IsEnabled() and scrollButton("Вверх"):IsEnabled())
    hoverTile(bug.pos)
    assert(entries()[1].entry.id==bug.id,"board hover must reveal its row after scrolling")
    list.scripts.OnMouseWheel(list,20)
    assert(entries()[1].title.text=="Огонь" and not scrollButton("Вверх"):IsEnabled())
    click("Отряд и задания")
    click("Код",true)
    local copy=assert(RiftWatchSeedCopy)
    assert(visible(copy) and copy:HasFocus() and copy:GetText()==tostring(field.seed))
    copy.scripts.OnEscapePressed(copy)
    assert(not visible(copy) and not copy:HasFocus())
    clickTile(mech.pos); clickTile(ally.pos)
    assert(ally.hp==ally.maxHp and not mech.acted,"clicking a mech in move mode did damage")
    clickTile(mech.pos); clickTile(far.pos)
    assert(not mech.acted and far.hp>0,"out-of-range click consumed an action")
    click("Очерёдность ходов")
    clickTile(bug.pos)
    assert(mech.acted and bug.hp==1 and bug.pos==37,"a reachable bug in move mode must be hit in one click")
    settleAnimation()
    local pushed=entries()[2]
    assert(pushed.entry.id==bug.id and pushed.detail.text:find("E5",1,true),"stale origin after push")
    -- Aim the tank down the same lane and finish the displaced attacker.
    ally.pos=38
    clickTile(ally.pos); click("Орудие"); clickTile(bug.pos)
    assert(not ally.acted and bug.hp==1 and findButton("Подтвердить удар",true))
    click("Подтвердить удар",true); settleAnimation()
    assert(bug.hp<=0)
    for _,row in ipairs(entries()) do assert(row.entry.id~=bug.id,"a dead attacker still has an order") end
    click("Отряд и задания")
end
do
    click("Новая игра")
    local finaleButton
    for _,f in ipairs(Frames) do
        if visible(f) and f.caption and f.caption:GetText()=="Последний рубеж" then finaleButton=f; break end
    end
    assert(finaleButton and not finaleButton.enabled)
    for _,spec in ipairs(R.Scenarios) do
        if not spec.requiresVictories then R.Leaders.RecordVictory(spec.id) end
    end
    click("Отмена"); click("Новая игра")
    assert(finaleButton.enabled)
    click("Героическая")
    assert(not finaleButton.enabled,"Normal victories must not open the Heroic finale")
    click("Нормальная")
    assert(finaleButton.enabled)
    for _,spec in ipairs(R.Scenarios) do
        if not spec.requiresVictories then R.Leaders.RecordVictory(spec.id,"heroic") end
    end
    click("Героическая")
    assert(finaleButton.enabled)
    click("Последний рубеж"); click("Заменить миссию")
    settleAnimation()
    assert(R.state.scenarioId=="finale" and R.state.difficulty=="heroic")
    local flag
    for _,f in ipairs(Frames) do
        if visible(f) and f.kind=="Text" and f:GetText()=="Героическая" then flag=f; break end
    end
    assert(flag and flag.color[1]==1 and flag.color[2]<0.4)
    click("Новая игра"); click("Тот же код"); click("Нормальная"); click("Заменить миссию")
    settleAnimation()
    assert(R.state.scenarioId=="finale" and R.state.difficulty=="normal")
end
-- A single click toggles the addon. Dragging from any point on the icon
-- moves it around the rim without opening or closing the current mission.
do
    RiftWatchMinimapAngle=90
    Minimap=CreateFrame("Frame","Minimap",UIParent)
    Minimap:SetSize(150,140); Minimap:SetScale(.72)
    for _,f in ipairs(Frames) do
        if f.event=="PLAYER_LOGIN" then f.scripts.OnEvent(f,"PLAYER_LOGIN") end
    end
    local b=assert(RiftWatchMinimapButton)
    local function point(x,y)
        assert(math.abs(b.anchor[4]-x)<.001 and math.abs(b.anchor[5]-y)<.001)
    end
    point(0,72)
    MockCursorAt(b,16,16); b.scripts.OnMouseDown(b,"LeftButton")
    MockCursorAt(Minimap,2,70,false); MockTick(.05)
    point(-72,0); assert(RiftWatchMinimapAngle==180)
    b.scripts.OnMouseUp(b,"LeftButton"); b:Click()
    assert(RiftWatchWindow:IsShown() and not b.scripts.OnUpdate)
    MockCursorAt(b,16,16); b.scripts.OnMouseDown(b,"LeftButton")
    MockCursorAt(b,17,16,false); b.scripts.OnMouseUp(b,"LeftButton"); b:Click()
    assert(not RiftWatchWindow:IsShown() and RiftWatchMinimapAngle==180)
    Minimap:SetSize(200,200)
    for _,f in ipairs(Frames) do
        if f.fillTarget==Minimap and f.scripts.OnSizeChanged then f.scripts.OnSizeChanged(f,200,200) end
    end
    point(-102,0)
end
print("Isometric UI passed: tile picking, mouse camera controls, coast edges, ten missions, combat, replay, sound, minimap drag and saved angle; seed "..seed)
