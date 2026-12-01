local R = RiftWatch
local getMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
local addonVersion = getMetadata and getMetadata("RiftWatch","Version") or "1.0.0"
local U = {}
local W, H = 1004, 636
local BOARD_X, BOARD_Y, SIDE = 23, 181, 692
local ART = "Interface\\AddOns\\RiftWatch\\Art\\Field"
local ink = {0.05, 0.09, 0.10}
local panel = {0.075, 0.13, 0.14}
local raised = {0.12, 0.20, 0.21}
local seam = {0.22, 0.29, 0.28}
local brass = {0.88, 0.70, 0.43}
local paper = {0.95, 0.92, 0.82}
local muted = {0.72, 0.78, 0.73}
local mint = {0.42, 0.88, 0.78}
local ember = {1, 0.63, 0.49}
local crystalBlue = {0.40, 0.83, 1}
local dim = {0.47, 0.55, 0.54}
local terrainName = {ground="Равнина", forest="Лес", mountain="Гора", water="Вода", building="Жилой квартал", sand="Песок", ice="Лёд", chasm="Пропасть"}
local descriptions = {
    combat="Силовой кулак наносит 2 урона соседней цели и толкает её на одну клетку.",
    cannon="Снаряд летит по прямой до первой преграды, наносит 1 урон и толкает цель.",
    artillery="Мортира бьёт по прямой через клетку или дальше. 1 урон в центре, толчок четырёх соседей.",
    boulder="Бросает валун. 2 урона в центре и толчки по бокам. В пустой клетке остаётся камень.",
    hook="Тянет цель к себе или себя к препятствию. Подтянутый силитид получает 1 урон.",
    judo="Перебрасывает соседнюю цель через себя. Для броска нужна свободная клетка позади.",
    boulderRock="Преграда с 1 прочностью. Может перекрыть разлом.",
    firefly="Плюёт по прямой до первой преграды. Другой силитид может принять удар.",
    hornet="Летает над водой и преградами. Жалит соседнюю клетку.",
    scorpion="Бьёт соседнюю клетку и удерживает машину паутиной. Толчок разрывает связь.",
    psion="Летает. Пока вестник жив, другие силитиды получают +1 к прочности.",
    boss="Поражает две клетки подряд по прямой. Можно оттолкнуть, чтобы отвести атаку от ратуши."
}
local weapons={
    combat="Силовой кулак · ближний бой\nУрон 2. Дальность 1 клетка по прямой. Отталкивает цель на одну клетку.",
    cannon="Танковая пушка · прямой выстрел\nУрон 1. Дальность до края поля. Поражает первую преграду по прямой и отталкивает бойца.",
    artillery="Мортира · навесной огонь\nУрон 1. Дальность 2–7 клеток по прямой, поверх преград. Отталкивает соседей от точки попадания."
}
local dirs = {"на север", "на восток", "на юг", "на запад"}
local machineKinds = {"combat","cannon","artillery","boulder","hook","judo"}
local chargedWeapons = {
    combat="Разворот · 1 урон. Выжившая цель поворачивает намеченную атаку на 180 градусов.",
    cannon="Двойной толчок · 1 урон. Выстрел сдвигает цель до двух клеток.",
    artillery="Безопасный центр · урон в центре 0. Соседи отлетают в четыре стороны.",
    boulder="Продольная волна · 2 урона в центре. Толчки идут вдоль линии выстрела.",
    hook="Обратная тяга · танк подтягивается к противнику. Противник остаётся на месте.",
    judo="Боковой бросок · выберите клетку слева или справа. Урон 0.",
}
local trialForKind = {boulder="sluice",hook="convoy",judo="mines"}
local openWorkshop, showTrial, showUnlock
local function attackText(s,u)
    if R.Machines.ChargedMode(s,u) then return chargedWeapons[u.kind] end
    return weapons[u.kind] or descriptions[u.kind]
end
local refresh, showCell, chooseUnit, clickCell, present, newMission, startGame, run, fire
local redrawOrderTab, updateFocus

local function posName(p)
    return string.char(65 + (p-1)%8) .. tostring(math.floor((p-1)/8)+1)
end

local function unitNamed(s, key, value)
    for _, u in ipairs(s.units) do
        if u[key] == value then return u end
    end
end

local function selected()
    local s=U.view or R.state
    return s and U.id and unitNamed(s, "id", U.id)
end

local function tint(tex, rgb, alpha)
    tex:SetColorTexture(rgb[1], rgb[2], rgb[3], alpha or 1)
end

local function rect(f, x, y, w, h, rgb, layer, alpha)
    local t = f:CreateTexture(nil, layer or "BACKGROUND")
    t:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
    t:SetSize(w, h)
    tint(t, rgb, alpha)
    return t
end

local function inscribe(f, x, y, w, h, size, color, justify)
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    local path = t:GetFont()
    if path then t:SetFont(path, size, "") end
    t:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
    t:SetSize(w, h)
    t:SetJustifyH(justify or "LEFT")
    t:SetJustifyV("MIDDLE")
    t:SetTextColor(color[1], color[2], color[3])
    return t
end

local function put(t, txt, color)
    t:SetText(R.DisplayText(txt or ""))
    if color then t:SetTextColor(color[1], color[2], color[3]) end
end

local function art(t, index)
    if type(index)~="number" then t:Hide(); return end
    local x, y = (index%8)*32, math.floor(index/8)*32
    t:SetTexCoord((x+.5)/256, (x+31.5)/256, (y+.5)/128, (y+31.5)/128)
    t:Show()
end

local function picture(f,x,y,w,h,layer,sub)
    local t = f:CreateTexture(nil,layer or "ARTWORK",nil,sub or 0)
    t:SetPoint("TOPLEFT",f,"TOPLEFT",x,-y)
    t:SetSize(w,h)
    t:SetTexture(ART)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
    return t
end

local function button(f,x,y,w,h,label,onClick)
    local b = CreateFrame("Button", nil, f)
    b:SetSize(w,h)
    b:SetPoint("TOPLEFT",f,"TOPLEFT",x,-y)
    b.fill = rect(b,0,0,w,h,raised)
    b.rule = rect(b,0,h-2,w,2,seam,"BORDER")
    local hover = b:CreateTexture(nil,"HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1,0.94,0.72,0.10)
    b.caption = inscribe(b,3,0,w-6,h,13,paper,"CENTER")
    b.caption:SetText(R.DisplayText(label))
    b:SetScript("OnClick",onClick)
    return b
end

local function styleButton(b, enabled, active)
    if enabled then b:Enable() else b:Disable() end
    tint(b.fill, enabled and (active and {0.12,0.34,0.33} or raised) or panel)
    tint(b.rule, enabled and (active and mint or seam) or raised)
    put(b.caption,b.caption:GetText(),enabled and (active and mint or paper) or dim)
end

local function toggle(t, condition)
    if condition then t:Show() else t:Hide() end
end

function R.BuildGradeBadge(parent,x,y,w,h,fontSize,skullX,compact)
    local insignia=parent:CreateTexture(nil,"ARTWORK")
    insignia:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    insignia:SetSize(w,h)
    insignia:SetTexture("Interface\\AddOns\\RiftWatch\\Art\\Medals")
    local labelX,labelW=x,w
    if compact then labelX,labelW=x+w-1,21 end
    local badge={
        art=insignia,
        label=inscribe(parent,labelX,y,labelW,h,fontSize,paper,"CENTER"),
        fontSize=fontSize,
        compact=compact,
    }
    if skullX then
        local skull=CreateFrame("Frame",nil,parent)
        local skullColor=R.Difficulty("heroic").color
        skull:SetSize(9,9)
        skull:SetPoint("TOPLEFT",parent,"TOPLEFT",skullX,-(y+(h-9)/2))
        for row,pixels in ipairs({"..#####..",".#######.","##.###.##","##.###.##","####.####",
            ".#######.","..#.#.#..","..#####.."}) do
            for col=1,#pixels do
                if pixels:sub(col,col)=="#" then
                    rect(skull,col-1,row-1,1,1,skullColor,"ARTWORK")
                end
            end
        end
        skull:Hide()
        badge.skull=skull
    end
    return badge
end

function R.UpdateGradeBadge(badge,grade,heroic)
    local color=R.ScoreGradeColor(grade)
    local index=math.max(0,R.ScoreGradeOrder(grade)-1)
    local x,y=(index%4)*128,math.floor(index/4)*128
    badge.art:SetTexCoord((x+.5)/512,(x+127.5)/512,(y+.5)/256,(y+127.5)/256)
    if badge.skull then toggle(badge.skull,heroic) end
    local path=badge.label:GetFont()
    local scale=badge.compact and 1 or (#grade==3 and 0.71 or #grade==2 and 0.87 or 1)
    if path then badge.label:SetFont(path,math.floor(badge.fontSize*scale),"OUTLINE") end
    put(badge.label,grade,color)
end

local function eligible(s,u)
    if not u or u.team ~= "mech" or u.hp <= 0 then return false end
    return s.phase == "deploy" and not u.pos or s.phase == "player" and u.pos and not u.acted
end

local function nextUnit(s)
    for i=1,3 do
        local u = s.units[i]
        if eligible(s,u) then return u end
    end
end

local function clearAim()
    U.aim, U.preview, U.landing, U.landingOptions = nil, nil, nil, nil
end

local function autoSelect()
    local u = nextUnit(R.state)
    U.supportFrom=nil
    U.id = u and u.id or nil
    U.mode = u and u.moved and "attack" or "move"
    clearAim()
end

local function tell(txt, bad)
    U.note, U.bad = txt, bad
    refresh()
end

local strikeVerb={melee="наносит удар по", sting="жалит цель на", cannon="стреляет по",
    spit="плюёт в", artillery="накрывает огнём", boulder="бросает валун в",
    hook="цепляет цель на", judo="перебрасывает цель с"}
local function describeBeat(frame)
    local e=frame.event
    if e.kind=="rewind" then return "Перемотка","Поле возвращается к началу хода." end
    if e.kind=="arrival" then return "Высадка","Выберите позиции отряда на новом поле." end
    if e.kind=="retreat" then return "Рой отступает","Уцелевшие силитиды покидают поле боя." end
    local actor=e.id and (unitNamed(frame.after,"id",e.id) or unitNamed(frame.before,"id",e.id))
    local name=actor and R.UnitName(actor) or "Цель"
    if not actor and e.kind=="strike" and e.from then
        local source=R.ScenarioMarker(frame.before,e.from)
        name=source and source:gsub(" %d+/%d+$","") or "Орудие поддержки"
    end
    local cell=posName(e.to or e.pos or e.from)
    if e.kind=="crystalFall" then
        return R.CrystalName,"Загадочный осколок с магией Шен'дорай падает на "..cell.."."
    elseif e.kind=="crystalTaken" then
        return "Кристалл взят!","Машина восстановила прочность. Строения теперь выдерживают удар с вероятностью "..frame.after.gridDefense.."%."
    elseif e.kind=="repair" then
        return "Полевой ремонт",name.." восстанавливает прочность."
    elseif e.kind=="strike" then
        local title=e.ordinal and ("Атака роя №"..e.ordinal) or "Атака отряда"
        return title,name.." "..(strikeVerb[e.style] or "атакует").." "..cell.."."
    elseif e.kind=="move" then
        return actor and actor.team=="enemy" and "Манёвр роя" or "Движение",name.." переходит с "..posName(e.from).." на "..cell.."."
    elseif e.kind=="intent" then
        if e.to then return "Приказ роя №"..e.ordinal,name.." готовит атаку на "..cell.."." end
        return "Манёвр роя",name..(e.role=="aura" and " усиливает рой на " or " занимает позицию на ")..cell.."."
    elseif e.kind=="web" then
        if e.building then return "Паутина","Тенетник обвил паутиной здание на "..cell.."." end
        local target=frame.after.units[e.victim]
        return "Паутина","Паутина на "..cell..". "..(target and R.Names[target.kind] or "Расчёт").." теряет возможность двигаться."
    elseif e.kind=="fissure" then
        return "Выход роя","На следующем ходу вылезет Силитид. Разлом открылся на "..cell.."."
    elseif e.kind=="train" then
        return "Движение состава","Локомотив переходит с "..posName(e.from).." на "..cell.."."
    elseif e.kind=="supportMove" then
        return e.pushed and "Толчок" or "Движение расчёта","Расчёт перемещается с "..posName(e.from).." на "..cell.."."
    elseif e.kind=="push" then
        return "Толчок",name.." смещается с "..posName(e.from).." на "..cell.."."
    elseif e.kind=="emerge" then
        return "Подкрепление роя",name.." выходит на поверхность в "..cell.."."
    elseif e.kind=="ignition" then
        return "Зажигание","На "..cell.." двигатель ракеты набирает тягу."
    elseif e.kind=="exhaust" then
        return "Выхлоп ракеты","Струи пламени накрывают соседние клетки."
    elseif e.kind=="liftoff" then
        return "Взлёт","Сигнальная ракета поднялась над "..cell.."."
    elseif e.kind=="damCrack" then
        return "Плотина треснула","Обе секции держатся на одной единице прочности."
    elseif e.kind=="damCollapse" then
        return "Прорыв плотины","Каменная заслонка рушится."
    elseif e.kind=="damFlood" then
        return "Затопление","Вода идёт по руслу."
    elseif e.kind=="collision" then
        return "Столкновение",name.." с "..posName(e.from).." врезается в преграду на "..cell.."."
    elseif e.kind=="impact" then
        if e.style=="drown" then return "Утопление",name.." тонет на "..cell.."." end
        if e.style=="fall" then return "Падение",name.." падает в пропасть на "..cell.."." end
        if e.style=="water" then return "Прилив","Вода накрывает клетку "..cell.."." end
        if e.style=="auraLost" then return "Аура рассеялась",name.." на "..cell.." погибает без усиления вестника." end
        if e.style=="fireTick" and actor then
            local alive=frame.after.units[e.id].hp>0
            return "Урон от огня",name.." на "..cell..(alive and " получает 1 урон." or " погибает от огня.")
        end
    end
    local before,after=frame.before,frame.after
    local last=after.log[#after.log]
    local detail=last and last~=before.log[#before.log] and last or ("Попадание по клетке "..cell..".")
    return "Попадание  ·  "..cell,detail
end

local function setReplayInput(locked)
    GameTooltip:Hide()
    R.Iso.LockOrders(locked)
    for _,b in ipairs(U.pauseButtons) do styleButton(b,not locked,false) end
    styleButton(U.hand,true,U.handActive)
    for _,row in ipairs(U.rows) do
        if locked then row:Disable() else row:Enable() end
    end
end

local function playbackPanel(replay)
    put(U.weaponHead,replay.title,paper); put(U.weapon,replay.detail,muted)
    put(U.hint,"Действие "..replay.step.." из "..replay.total,brass)
    put(U.action.caption,"Пропустить анимацию")
    styleButton(U.action,true,true)
    for _,b in ipairs(U.orderButtons) do styleButton(b,false,false) end
end

local function play(timeline,after,enemyPhase)
    local first=timeline[1].before
    local replay={total=#timeline,step=0,turn=first.turn,orders={}}
    if enemyPhase then
        local number=0
        for _,u in ipairs(first.units) do
            if u.team=="enemy" and u.hp>0 and u.pos and u.intent then
                number=number+1; replay.orders[u.id]=number
            end
        end
    end
    U.playing=replay
    setReplayInput(true)
    U.progress:Show()
    local function draw(frame,progress)
        if replay.frame~=frame then
            R.Iso.ClearAnimation()
            replay.step=replay.step+1
            replay.frame=frame
            replay.title,replay.detail=describeBeat(frame)
            local kind=frame.event.kind
            local view=(kind=="move" or kind=="push" or kind=="train" or kind=="supportMove" or kind=="fissure" or kind=="rewind" or kind=="arrival" or kind=="web" or kind=="machineMove") and frame.before or frame.after
            if U.view~=view then U.view=view; refresh()
            else playbackPanel(replay) end
        end
        if (frame.event.kind=="rewind" or frame.event.kind=="arrival") and progress>=0.47 and U.view~=frame.after then
            U.view=frame.after; refresh()
        end
        U.progress:SetWidth(math.max(1,276*(replay.step-1+progress)/replay.total))
        R.Iso.Animate(frame,progress)
    end
    local function finish()
        R.Iso.ClearAnimation()
        U.playing,U.view=nil,nil
        U.progress:Hide()
        setReplayInput(false)
        if after then after() end
        refresh()
    end
    R.Replay.Play(U.frame,timeline,draw,finish)
end

run = function(action, after, ...)
    if U.playing then return end
    local s=R.state
    local previousPhase=s.phase
    local wasOnField=s.pod and s.pod.status=="field"
    local ok, why, timeline = R.Replay.Collect(R.state,action,...)
    if not ok then tell(why or "Приказ недоступен.",true); return end
    if previousPhase~=s.phase and (s.phase=="won" or s.phase=="lost") then
        R.RecordFinishedBattle(s)
        local thenAction=after
        after=function()
            if thenAction then thenAction() end
            R.Audio.Result(s.phase)
        end
    end
    U.note, U.bad = nil, nil
    clearAim()
    if timeline and #timeline>0 then play(timeline,after,action==R.EndTurn); return end
    if action==R.ResetTurn then R.Iso.TimeFlash("Ход возвращён")
    elseif action==R.EndTurn and R.Replay.Fast() then
        R.Iso.TimeFlash(R.state.phase=="player" and ("Ход "..R.state.turn) or "Бой завершён")
    end
    if wasOnField and s.pod and s.pod.status=="collected" then R.Iso.CrystalNotice(s.pod.pos) end
    if after then after() end
    refresh()
end

chooseUnit = function(id)
    if U.playing then return end
    local s = R.state
    local u = unitNamed(s,"id",id)
    if not u then return end
    U.supportFrom=nil
    U.id, U.mode, U.note, U.bad = id, u.moved and "attack" or "move", nil, nil
    clearAim()
    refresh()
end

local function effects(s)
    U.enemies, U.threat, U.order, U.emerging = {}, {}, {}, {}
    for _, p in ipairs(s.spawns) do U.emerging[p] = true end
    for _, u in ipairs(s.units) do
        if u.team == "enemy" and u.hp > 0 and u.pos and u.intent then
            local index=#U.enemies+1
            local replay=U.playing
            local n=replay and replay.turn==s.turn and replay.orders[u.id] or index
            U.enemies[index], U.order[u.id] = u, n
            for _,p in ipairs(R.Threats(s,u)) do
                local a = U.threat[p] or {}
                a[#a+1] = n
                U.threat[p] = a
            end
        end
    end
end

local function activeGame(s)
    return s and (s.phase == "deploy" or s.phase == "player")
end

local function drawCell(s,p,u)
    local occupant=R.UnitAt(s,p)
    local available=not U.playing and (U.options[p] or (s.phase=="deploy" and not s.trial and s.deploy[p] and not occupant))
    local defeated=s.phase=="lost" and not U.playing
    local crew=U.mode=="support" and U.supportFrom
    local action=U.mode=="support" and (crew and U.supportOrder or "attack") or U.mode
    R.Iso.Draw(s,p,occupant,action,available,not defeated and not U.playing and (crew and crew==p or not crew and u and u.pos==p),U.aim==p or U.landing==p,
        not defeated and U.threat[p],not defeated and occupant and U.order[occupant.id],not defeated and U.emerging[p],defeated)
end

local function squadStatus(s,u)
    if u.hp<=0 then return "выведен из строя",dim end
    if s.phase=="deploy" then return u.pos and ("в строю  ·  "..posName(u.pos)) or "ждёт высадки",u.pos and muted or mint end
    if u.burning then return "горит",ember end
    if s.phase=="player" and R.IsWebbed(s,u) then return "в паутине",ember end
    if s.phase=="player" then
        if u.acted then return "приказ выполнен",muted end
        return u.moved and "может атаковать" or "готов к приказу",mint
    end
    return "в строю",muted
end

local function readyCount(s)
    local count=0
    for _,u in ipairs(s.units) do
        if eligible(s,u) then count=count+1 end
    end
    return count
end

local function redrawResult(s, visible)
    local panel=U.result
    toggle(panel,visible)
    if not visible then
        panel.state=nil
        panel.victory:Hide()
        return
    end
    local score=R.Score(s)
    R.UpdateGradeBadge(panel.badge,score.grade,score.difficulty=="heroic")
    put(panel.total,tostring(score.total).." / "..score.maxTotal,paper)
    panel:List(score.rows,R.ObjectiveReport(s),panel.state~=s)
    if s.phase=="won" then
        if panel.state~=s or not panel.victory:IsShown() then
            panel.victory:Reveal(score.color,U.missionName:GetText())
        end
    else
        panel.victory:Hide()
    end
    panel.state=s
    local first,second=R.Workshop.TrialResult(s)
    put(panel.note,s.trial and (s.phase=="won" and first and second and "Испытание пройдено" or "Испытание можно повторить")
        or string.format("Репутация +%d",s.reputation or 0),muted)
    put(panel.history,score.approximate and "Очки до обновления неполные." or "",brass)
    local rewards=s.skinUnlocks
    panel.skinUnlocks=rewards
    toggle(panel.skinReward,rewards~=nil)
    toggle(panel.note,rewards==nil)
    if rewards then
        put(panel.skinReward.caption,#rewards==1 and "Новый облик" or "Новые облики")
        styleButton(panel.skinReward,true,true)
    end
end

local function redrawSide(s,u)
    local deploy, player = s.phase=="deploy",s.phase=="player"
    local ended = not (deploy or player)
    local won = s.phase=="won"
    local title = deploy and "Высадка" or player and ("Ход "..s.turn.." / "..s.turns) or won and "Победа" or "Поражение"
    if U.playing then title="Ход "..U.playing.frame.after.turn.." / "..s.turns end
    put(U.phase,title,ended and (won and mint or ember) or paper)
    local losses="Потери   "..(s.losses or 0).." / "..(s.maxLosses or 3)
    local lossColor=(s.losses or 0)>=2 and ember or brass
    put(U.grid,losses,lossColor)
    local defense=s.gridDefense or R.BaseGridDefense
    put(U.gridDefense,"Прочность строений "..defense.."%",defense>R.BaseGridDefense and crystalBlue or muted)
    local defeated=s.phase=="lost" and not U.playing
    if defeated then put(U.defeat.losses,losses,lossColor) end
    if defeated~=U.defeat:IsShown() then
        toggle(U.defeat,defeated)
        toggle(U.objective,not defeated)
        U.cameraTools:ClearAllPoints()
        U.cameraTools:SetPoint("TOPLEFT",U.frame,"TOPLEFT",SIDE-305,defeated and -158 or -119)
    end
    put(U.seedTag.caption,"Код  "..s.seed)
    local difficulty=R.Difficulty(s)
    put(U.difficulty,s.trial and "Испытание" or difficulty.name,s.trial and brass or difficulty.color)
    local tasks=R.ObjectiveReport and R.ObjectiveReport(s) or {}
    local legacy=not R.UsesOriginalObjectives(s)
    toggle(U.bonus,legacy and #tasks==0 and not U.showOrders and not ended)
    if legacy then put(U.bonus,R.ScenarioLabel(s),muted) end
    put(U.missionName,R.ScenarioById[s.scenarioId] and R.ScenarioById[s.scenarioId].name or "Защита поселения",paper)
    if defeated then put(U.defeat.region,s.defeatReason or U.missionName:GetText()) end
    local result=ended and not U.playing and R.Score~=nil
    redrawResult(s,result)
    local planning=not ended and U.showOrders
    toggle(U.squadTab,not ended); toggle(U.initiativeTab,not ended)
    toggle(U.planList,planning)
    toggle(U.tasks,not ended and not planning and #tasks>0)
    toggle(U.squadHeading,not planning)
    local charged=player and not planning and not U.playing and U.mode~="support" and u and R.Machines.IsCharged(s,u.id)
    toggle(U.weaponHead,not planning and not charged); toggle(U.weapon,not planning)
    for modeKey,b in pairs(U.attackModes) do
        toggle(b,charged)
        if charged then styleButton(b,eligible(s,u),(u.attackMode or "normal")==modeKey) end
    end
    if not ended then
        styleButton(U.squadTab,true,not planning)
        styleButton(U.initiativeTab,true,planning)
    end
    if planning then redrawOrderTab(s) else U.hoverRow,U.hoverRowId=nil,nil end
    for i,row in ipairs(U.taskRows) do
        local task=tasks[i]
        row.task=task
        toggle(row,task~=nil)
        if task then
            local label=task.label..(task.position and (" · "..posName(task.position)) or "")
            local status=task.progress or ""
            if task.status=="complete" then status="Готово"
            elseif task.status=="failed" then status="Провал"
            elseif task.status=="partial" then status="Частично"
            elseif task.hold and task.value and task.target and task.value>=task.target then status="Удержать" end
            local color=task.status=="complete" and mint or task.status=="failed" and ember or muted
            put(row.label,label,paper)
            put(row.status,status,color)
        end
    end
    local hasSupport=s.scenarioId=="reservists" or s.scenarioId=="battery"
    toggle(U.support,hasSupport and not planning)
    if hasSupport then styleButton(U.support,not U.playing and R.ScenarioCanSupport(s),U.mode=="support") end
    for i,row in ipairs(U.rows) do
        local mech = s.units[i]
        toggle(row,not planning)
        if mech then
            for kind,icon in pairs(row.icons) do toggle(icon,kind==mech.kind) end
            R.Iso.SetMachineIcon(row.icons[mech.kind],mech.kind,mech.skin)
            local status,color = squadStatus(s,mech)
            local primed=R.Machines.IsCharged(s,mech.id)
            put(row.title,R.Names[mech.kind],mech.hp>0 and (primed and crystalBlue or paper) or muted)
            put(row.sub,status,color); put(row.hp,mech.hp.." / "..mech.maxHp,mech.hp>0 and mint or dim)
            tint(row.fill,u==mech and {0.13,0.27,0.27} or raised)
            tint(row.flag,u==mech and mint or seam)
        end
    end
    local recent=s.log and s.log[#s.log]
    put(U.feed,recent and R.JournalText(recent) or "Экипажи на связи.")
    for _,row in ipairs(U.rows) do
        if result or U.playing then row:Disable() else row:Enable() end
    end
    if U.playing then playbackPanel(U.playing); return end
    put(U.weaponHead,ended and (won and "Район удержан" or "Район потерян") or (u and R.Names[u.kind] or "Отряд"))
    local desc = ended and (won and ("Потери "..(s.losses or 0).." из "..(s.maxLosses or 3)..". Репутация +"..(s.reputation or 0)..".")
        or ((s.losses or 0)>=(s.maxLosses or 3) and "Потери среди жителей достигли предела." or "Рубеж обороны пал. Отряд покидает район."))
        or (u and (charged and attackText(s,u) or descriptions[u.kind]) or "Все доступные машины выполнили свои приказы.")
    if ended and s.pod then
        local status=s.pod.status
        if status=="collected" then desc=desc.." Кристалл взят."
        elseif s.workshopCrystal=="stored" then desc=desc.." Уцелевший кристалл в запасе."
        elseif status=="missed" or status=="secured" then desc=desc.." Кристалл остался на поле."
        elseif status=="destroyed" then desc=desc.." Кристалл разбит." end
    end
    put(U.weapon,desc)
    local active = player and eligible(s,u)
    local last = s.undoMoves and s.undoMoves[#s.undoMoves]
    local moveEnabled = active and next(R.Reachable(s,u))~=nil
    local fireEnabled = active and next(R.AttackTargets(s,u))~=nil
    local repairEnabled = active and not s.smoke[u.pos] and (u.hp<u.maxHp or u.burning or s.fire[u.pos])
    styleButton(U.move,moveEnabled,U.mode=="move")
    styleButton(U.fire,fireEnabled,U.mode=="attack")
    styleButton(U.undo,active and last and last.id==u.id,false)
    styleButton(U.repair,repairEnabled,false)
    local crew=not ended and U.mode=="support" and U.supportFrom and R.ScenarioSupportProp(s,U.supportFrom)
    if crew then
        local label=crew.kind=="guard" and "Резервный танк" or "Инженерная батарея"
        put(U.weaponHead,label.."  "..crew.hp.." / "..crew.maxHp)
        put(U.weapon,crew.kind=="guard" and "Ход 4. Прямой выстрел толкает первую цель без прямого урона."
            or "Ход 1. Навесной выстрел по прямой с дистанции 2–7. Урон 2 двум клеткам подряд.")
        styleButton(U.move,next(R.ScenarioSupportMoves(s,U.supportFrom))~=nil,U.supportOrder=="move")
        styleButton(U.fire,next(R.ScenarioSupportTargets(s,U.supportFrom))~=nil,U.supportOrder=="attack")
        styleButton(U.undo,last and last.supportTo==U.supportFrom,false)
        styleButton(U.repair,false,false)
    end
    if U.aim then
        put(U.action.caption,U.landingOptions and not U.landing and "Выберите клетку броска"
            or ("Подтвердить удар  ·  "..posName(U.landing or U.aim)))
    elseif deploy then
        local left=readyCount(s)
        put(U.action.caption,left==0 and "Начать бой" or ("Высадите отряд  ·  "..(3-left).." / 3"))
    elseif player then put(U.action.caption,"Завершить ход")
    else put(U.action.caption,"Новая игра") end
    styleButton(U.action,(not deploy or readyCount(s)==0) and (not U.landingOptions or U.landing~=nil),true)
    put(U.reset.caption,ended and "Повторить эту карту" or (s.resetUsed and "Перемотка использована" or "Вернуть начало хода"))
    styleButton(U.reset,ended or (player and not s.resetUsed),false)
    local hint
    if U.landingOptions then
        hint=U.landing and ("Бросок на "..posName(U.landing)..". Щёлкните ещё раз или подтвердите приказ.")
            or "Выберите одну из подсвеченных клеток для бокового броска."
    elseif U.aim then
        hint="Цель "..posName(U.aim)..". Повторный щелчок подтверждает удар. ПКМ отменяет прицел."
    elseif U.mode=="support" and not ended then
        if not crew then hint="Выберите расчёт или щёлкните по подсвеченному врагу, чтобы навести орудие."
        elseif U.supportOrder=="move" then hint="Выберите клетку для движения или нажмите «Орудие», чтобы стрелять с места."
        else hint="Выберите подсвеченную цель для выстрела. ПКМ снимает выбор." end
    elseif deploy then
        hint=s.trial and "Расстановка задана условиями испытания." or readyCount(s)==0 and "Проверьте позиции. Выберите машину для перестановки или нажмите «Начать бой»."
            or (u and u.pos and "Выберите свободную бирюзовую клетку, чтобы переставить машину." or "Щёлкните по клетке с бирюзовой меткой для высадки.")
    elseif ended then
        hint="Ход боя и результат сохранены в журнале миссии."
    elseif active then
        hint=U.mode=="attack" and "Выберите золотую клетку для прогноза удара." or "Щёлкните по свободной клетке для движения или по силитиду для атаки."
        if U.mode=="move" and not moveEnabled then hint="Движение недоступно. Проверьте орудие или ремонт." end
    else hint="Завершите ход или выберите другую машину." end
    put(U.hint,U.note or hint,U.bad and ember or muted)
end

refresh = function()
    local s = U.view or R.state
    if not s or not U.frame then return end
    effects(s)
    local u = selected()
    U.options = {}
    if U.landingOptions and not U.playing then
        U.options=U.landingOptions
    elseif not U.playing and s.phase=="player" and U.mode=="support" then
        U.options=U.supportFrom and U.supportOrder=="move" and R.ScenarioSupportMoves(s,U.supportFrom)
            or R.ScenarioSupportTargets(s,U.supportFrom)
    elseif not U.playing and s.phase=="player" and eligible(s,u) then
        U.options = (U.mode=="attack" and R.AttackTargets or R.Reachable)(s,u)
    end
    for p=1,64 do drawCell(s,p,u) end
    redrawSide(s,u)
    updateFocus(s)
    if not U.playing and not activeGame(s) and not U.scrim:IsShown() then showUnlock() end
    if not U.playing and U.hover and U.frame:IsShown() and not U.scrim:IsShown() then
        local hovered=R.UnitAt(s,U.hover)
        if not (U.showOrders and hovered and hovered.team=="enemy") then showCell(U.hover,R.Iso.input) end
    end
end

local function tipline(text,c)
    if text and text~="" then GameTooltip:AddLine(R.DisplayText(text),c[1],c[2],c[3],true) end
end

local function switchesSupportSelection(s,p,occupant)
    return occupant and occupant.team=="mech" or p~=U.supportFrom and R.ScenarioSupportReady(s,p)
end

showCell = function(p,c)
    local s = R.state
    if not s or U.playing or U.scrim:IsShown() then return end
    local u, occupant = selected(),R.UnitAt(s,p)
    local terrain=s.terrain[p]
    GameTooltip:SetOwner(c,"ANCHOR_CURSOR")
    GameTooltip:ClearLines()
    tipline(posName(p).."   "..(terrainName[terrain] or terrain),brass)
    if s.buildings[p] then
        tipline("Прочность здания "..s.buildings[p]..". Урон приносит неприемлемые потери.",paper)
        tipline("Шанс зданию устоять: "..(s.gridDefense or R.BaseGridDefense).."%.",brass)
    end
    local marker,detail=R.ScenarioMarker(s,p)
    if marker then tipline(marker,brass); tipline(detail,paper) end
    if R.ObjectiveReport then
        for _,entry in ipairs(R.ObjectiveReport(s)) do
            if entry.position==p then tipline(entry.label,brass); tipline(entry.detail,paper) end
        end
    end
    local crew=R.ScenarioSupportProp(s,p)
    if crew then
        if R.ScenarioSupportWebbed(s,p) then tipline("Удерживается паутиной.",ember) end
        if crew.burning then tipline("Горит.",ember) end
        if R.ScenarioSupportReady(s,p) and (U.mode=="move" or U.mode=="support") and U.supportFrom~=p then
            tipline("Щёлкните, чтобы управлять расчётом.",mint)
        end
    end
    if s.mountains[p] then tipline("Прочность горы: "..s.mountains[p]..". Блокирует движение и прямой огонь.",paper) end
    if terrain=="forest" then tipline("Прямое попадание поджигает лес.",muted)
    elseif terrain=="sand" then tipline("Прямое попадание поднимает дым.",muted)
    elseif terrain=="water" then tipline("Наземный силитид утонет. Погружённая машина теряет возможность стрелять.",muted)
    elseif terrain=="ice" then tipline(s.ice[p]==1 and "Лёд треснул. Следующий удар обернёт клетку в воду." or "Первый удар раскалывает лёд, второй проламывает его до воды.",muted)
    elseif terrain=="chasm" then tipline("Наземная единица, столкнутая сюда, упадёт в пропасть.",ember) end
    if occupant then
        tipline(R.UnitName(occupant).."  ·  "..occupant.hp.." / "..occupant.maxHp,occupant.team=="mech" and mint or ember)
        tipline(descriptions[occupant.kind],paper)
        if occupant.silkAnchor==true then
            tipline("Страховочная нить готова. Первый толчок в воду оставит Прядильщицу на берегу, нанесёт 2 урона и сорвёт атаку.",brass)
        elseif occupant.silkAnchor==false then
            tipline("Страховочная нить порвана. Следующий толчок в воду утопит Прядильщицу.",muted)
        end
        if occupant.elite then tipline("Элитный силитид. Урон атаки: "..R.EnemyDamage(occupant)..".",ember) end
        if occupant.boosted then tipline("Аура вестника роя: +1 к текущей и максимальной прочности.",brass) end
        if occupant.team=="mech" then tipline("Запас хода: "..occupant.move..".",muted) end
        if occupant.armor then tipline("Броня поглощает 1 урон от оружия и столкновений.",muted) end
        if occupant.pos and R.IsWebbed(s,occupant) then tipline("Удерживается паутиной.",ember) end
        if occupant.burning then tipline("Горит.",ember) end
        if occupant.intent and U.order[occupant.id] then
            tipline("Атака №"..U.order[occupant.id].." "..dirs[occupant.intent.dir]..".",ember)
        end
    end
    if U.threat[p] then
        local hits={}
        for _,order in ipairs(U.threat[p]) do
            local attacker=U.enemies[order]
            local damage=attacker and R.ThreatDamage and R.ThreatDamage(s,attacker,p)
            hits[#hits+1]="№"..order..(damage and (" ("..damage.." ур.)") or "")
        end
        tipline("Под ударом атак "..table.concat(hits,", ")..".",ember)
    end
    if U.emerging[p] then
        tipline("Выход роя. На следующем ходу вылезет Силитид. Займите клетку до выхода: блокирующий получит 1 урон.",ember)
        if s.scenarioId=="defense" and s.balanceVersion==R.BalanceVersion and s.difficulty=="normal" then
            tipline("Столкните силитида на разлом, чтобы перекрыть выход без урона по машинам.",paper)
        end
        if s.queuedElites and s.queuedElites[p] then tipline("Из этого разлома выходит элита.",ember) end
    end
    if s.pod and s.pod.status=="field" and s.pod.pos==p then
        tipline(R.CrystalName,crystalBlue)
        tipline("Загадочный осколок с магией Шен'дорай. При подборе машина восстановит всю прочность, а вероятность защиты строений вырастет на 15 п.п. Попадание разобьёт кристалл.",paper)
    end
    if s.phase=="lost" and (terrain=="building" or (s.ruins and s.ruins[p])) then
        tipline(terrain=="building" and "Жилой квартал в огне." or "На месте разрушенного квартала горят обломки.",ember)
    elseif s.fire[p] then tipline("Клетка горит.",ember) end
    if s.smoke[p] then tipline("Дым глушит оружие.",muted) end
    if s.phase=="deploy" and not s.trial and s.deploy[p] and not occupant then tipline("Зона высадки.",mint) end
    if U.mode=="support" and occupant and occupant.team=="mech" then
        tipline("Щёлкните, чтобы выбрать боевую машину.",mint)
    elseif U.mode=="support" and U.options[p] and not switchesSupportSelection(s,p,occupant) then
        local moving=U.supportFrom and U.supportOrder=="move"
        local hits=not moving and R.ScenarioSupportFootprint(s,p,U.supportFrom)
        if hits and hits[2] then
            local nextUnit=R.UnitAt(s,hits[2])
            tipline("Второй снаряд попадёт в "..posName(hits[2])..(nextUnit and (" · "..R.Names[nextUnit.kind]) or "")..".",brass)
        end
        tipline(moving and "Щёлкните для перемещения расчёта."
            or (U.aim==p and "Щёлкните ещё раз, чтобы атаковать." or "Щёлкните, чтобы навести орудие."),mint)
    elseif U.mode=="attack" and U.options[p] and u then
        local prediction = U.landingOptions and R.Preview(s,u.id,U.aim,p) or R.Preview(s,u.id,p)
        tipline("Прогноз",brass); tipline(prediction or "Выберите клетку приземления.",paper)
        tipline((U.aim==p or U.landing==p) and "Щёлкните ещё раз, чтобы атаковать."
            or U.landingOptions and "Щёлкните, чтобы выбрать клетку броска." or "Щёлкните, чтобы навести орудие.",mint)
    end
    GameTooltip:Show()
end

local function shortTip(frame,title,body)
    GameTooltip:SetOwner(frame,"ANCHOR_RIGHT")
    GameTooltip:ClearLines(); tipline(title,brass); tipline(body,paper); GameTooltip:Show()
end

local function addTip(b,title,body)
    b:SetScript("OnEnter",function(self)
        if U.playing and b~=U.action and b~=U.sound and b~=U.fire and b~=U.fast then return end
        local message=type(body)=="function" and body() or body
        if message then shortTip(self,title,message) end
    end)
    b:SetScript("OnLeave",function() GameTooltip:Hide() end)
end

local rules = [[Ты управляешь тремя боевыми машинами, защищающими город от гигантских насекомых. Выбери точки их размещения и победи всех силитидов, действуя по ходам.
Твоя задача - защитить здания, продержавшись 4 хода, но за убийство силитидов и дополнительные задания начисляются очки.
В начале хода враги перемещаются и показывают, куда будут атаковать. Также появляются разломы, из которых в следующем раунде вылезут новые жуки.
Ты можешь переместить машину, и атаковать ей согласно её возможностям, одно движение и одна атака каждому в ход. Атаки не только наносят урон, но и отталкивают врагов, а при упоре в препятствие те получают дополнительный урон.
После этого враги выполняют свои запланированные атаки, и начинается новый раунд. Враги снова смещаются и выбирают цели для атаки, а из разломов появляются новые силитиды.

Врагов необязательно убивать. Достаточно помешать им совершить задуманное. Силитиды не меняют запланированное направление атаки, даже если ты их передвинул.

-Убить врага до его атаки.
-Толкнуть врага, чтобы он ударил мимо.
-Заставить врага атаковать другого врага.
-Столкнуть врага в воду, чтобы утопить его.
-Перекрыть место появления нового врага, встав на него (машина или юнит при этом получит урон).
-Подставить свой машину под удар вместо здания.]]

local function hideDialog()
    U.input:ClearFocus()
    U.copyInput:ClearFocus()
    U.leadersPage:Hide()
    if U.workshop then U.workshop:Hide() end
    U.scrim:Hide()
end

local leadersPerPage = 10
local leaderRatingLabels = {[R.LegacyRatingVersion]="0.15",[R.ObjectiveRatingVersion]="0.17.2",[R.ProtectionRatingVersion]="0.17.3"}
local leaderStatuses = {
    solo="Вне группы. Доступны сохранённые рекорды.",
    syncing="Выполняется обмен рекордами с группой.",
    group="Сохранённые рекорды из группы.",
    unavailable="Обмен недоступен. Доступны сохранённые рекорды.",
}

local function redrawLeaders()
    local m=U.leadersPage
    local spec=m.map and R.ScenarioById[m.map]
    local leaders=R.Leaders
    local list=leaders and leaders.Rows(m.map,m.archived and true or m.version) or {}
    put(m.title,spec and spec.name or "Лучшие результаты")
    put(m.description,spec and spec.brief or
        "Лучший бой каждого игрока. Общий счёт складывается из его рекордов по всем картам.")
    for id,choice in pairs(m.maps) do styleButton(choice,true,(m.map or "all")==id) end

    local pages=math.max(1,math.ceil(#list/leadersPerPage))
    m.page=math.min(m.page,pages)
    local offset=(m.page-1)*leadersPerPage
    local repeated={}
    for _,entry in ipairs(list) do repeated[entry.name]=(repeated[entry.name] or 0)+1 end
    for i,row in ipairs(m.rows) do
        local entry=list[offset+i]
        row.entry=entry
        toggle(row,entry~=nil)
        if entry then
            local player=entry.name
            if repeated[player]>1 and entry.realm and entry.realm~="" then player=player.."-"..entry.realm end
            local map=R.ScenarioById[entry.mapId]
            put(row.rank,tostring(offset+i),offset+i==1 and brass or muted)
            put(row.player,player,leaders.ClassColor(entry.class))
            put(row.points,tostring(entry.score))
            put(row.map,map and map.name or "")
            toggle(row.map,not spec)
            put(row.total,tostring(entry.total))
            R.UpdateGradeBadge(row.badge,entry.grade,entry.difficulty=="heroic")
            tint(row.fill,entry.mine and {0.12,0.24,0.24} or i%2==1 and raised or panel)
        end
    end
    toggle(m.mapHeader,not spec)
    toggle(m.empty,#list==0)
    put(m.empty,spec and "Для этой карты пока нет результатов." or "Завершите бой, чтобы добавить первый результат.")
    local status=leaders and leaders.Status() or "unavailable"
    put(m.status,m.archived and "Рекорды до обновления баланса."
        or m.version and ("Рекорды по правилам "..leaderRatingLabels[m.version]..".") or leaderStatuses[status])
    toggle(m.previous,pages>1); toggle(m.following,pages>1); toggle(m.pageNumber,pages>1)
    put(m.pageNumber,("%d / %d"):format(m.page,pages),muted)
    styleButton(m.previous,m.page>1,false); styleButton(m.following,m.page<pages,false)
    styleButton(m.sync,not m.archived and (status=="group" or status=="syncing"),not m.archived and status=="syncing")
    toggle(m.archive,leaders and leaders.HasArchive())
    put(m.archive.caption,m.archived and "Текущие" or "Архив")
    for version,b in pairs(m.ratings) do
        local active=m.version==version
        put(b.caption,active and "Текущие" or leaderRatingLabels[version])
        styleButton(b,true,active)
    end
end

local function openBooks()
    R.Books.Toggle(U.frame)
end

local function openLeaders()
    if U.playing then return end
    local m=U.leadersPage
    m.fromPicker=U.scrim:IsShown() and U.picker:IsShown()
    m.map,m.page,m.archived,m.version=nil,1,false,nil
    R.Iso.Release(); GameTooltip:Hide()
    U.input:ClearFocus()
    U.picker:Hide(); U.general:Hide()
    if U.workshop then U.workshop:Hide() end
    tint(U.shade,ink,R.state and 0.93 or 1)
    U.scrim:Show(); m:Show()
    redrawLeaders()
    if R.Leaders then R.Leaders.Sync() end
end

local function closeLeaders()
    GameTooltip:Hide()
    if U.leadersPage.fromPicker then
        U.leadersPage:Hide()
        U.picker:Show()
    else hideDialog() end
end

local function modalButton(b,txt,fn)
    toggle(b,txt)
    if txt then
        put(b.caption,txt); b:SetScript("OnClick",fn)
    end
end

local function sizePrompt(height, width)
    local f=U.general
    f:SetSize(568,height)
    f.back:SetHeight(height)
    f.panel:SetHeight(height-2)
    U.dialogBody:SetSize(width or 516,height-124)
    for i,b in ipairs({U.dismiss,U.alt,U.confirm}) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT",f,"TOPLEFT",24+(i-1)*168,-(height-56))
    end
end

present = function(title,body)
    if U.playing then return end
    sizePrompt(438)
    for _,picture in pairs(U.unlockPictures) do picture:Hide() end
    R.Iso.Release(); GameTooltip:Hide()
    U.leadersPage:Hide(); U.scrim:Show(); U.picker:Hide(); U.general:Show()
    if U.workshop then U.workshop:Hide() end
    tint(U.shade,ink,R.state and 0.9 or 1)
    put(U.dialogTitle,title); put(U.dialogBody,body)
    U.dialogBody:Show()
    U.orderScroll:Hide()
    U.copyInput:ClearFocus(); U.copyPanel:Hide()
    U.input:ClearFocus()
    U.modalHint:SetText("")
    modalButton(U.dismiss,"Закрыть",R.state and hideDialog or function() newMission() end)
    modalButton(U.alt,nil,nil); modalButton(U.confirm,nil,nil)
end

local function copySeed()
    if not R.state or U.playing then return end
    present("Код поля","Код выделен. Нажмите Ctrl+C, чтобы скопировать его.")
    U.copyPanel:Show()
    U.copyInput:SetText(tostring(R.state.seed))
    U.copyInput:SetFocus()
    U.copyInput:HighlightText()
end

local function scrollOrders(delta)
    local to=math.max(0,math.min(U.orderMax,(U.orderOffset or 0)+delta))
    U.orderOffset=to
    U.orderText:ClearAllPoints()
    U.orderText:SetPoint("TOPLEFT",U.orderScroll,"TOPLEFT",0,to)
end

local function showScrollableText(title,body)
    present(title,"")
    U.dialogBody:Hide()
    U.orderScroll:Show()
    U.orderText:SetHeight(0)
    put(U.orderText,body)
    local textHeight=math.ceil(U.orderText:GetStringHeight())
    U.orderText:SetHeight(textHeight+2)
    U.orderOffset,U.orderMax=0,math.max(0,textHeight+4-U.orderScroll:GetHeight())
    scrollOrders(0)
    if U.orderMax>0 then
        modalButton(U.alt,"Вверх",function() scrollOrders(-126) end)
        modalButton(U.confirm,"Вниз",function() scrollOrders(126) end)
    end
end

local function openLog(page)
    local entries = R.state.log or {}
    local per=8
    local pages=math.max(1,math.ceil(#entries/per))
    page=math.max(1,math.min(page or pages,pages))
    local lines={}
    for i=(page-1)*per+1, math.min(page*per,#entries) do lines[#lines+1]=R.JournalText(entries[i]) end
    present("Журнал миссии  ·  "..page.." / "..pages,#lines>0 and table.concat(lines,"\n\n") or "Пока нет записей.")
    if page>1 then modalButton(U.alt,"Раньше",function() openLog(page-1) end) end
    if page<pages then modalButton(U.confirm,"Позже",function() openLog(page+1) end) end
end

local function orderTarget(s,p)
    local u=R.UnitAt(s,p)
    local prop=s.scenario.props[p]
    local name=u and R.UnitName(u) or (prop and R.ScenarioMarker(s,p)) or terrainName[s.terrain[p]]
    return name.." ("..posName(p)..")"
end

local function pendingOrders(s)
    if s.phase=="deploy" then return {{title="Высадка",detail="Приказы появятся в начале первого хода."}} end
    local lines,z={},s.scenario
    local function entry(title,detail,id)
        lines[#lines+1]={title=title,detail=detail,id=id}
    end
    for _,stage in ipairs(R.EndTurnStages) do
        if stage.key=="fire" then
            local cells={}
            for _,u in ipairs(s.units) do
                if u.pos and u.hp>0 and u.burning then cells[#cells+1]=posName(u.pos) end
            end
            for p=1,64 do
                local crew=R.ScenarioSupportProp(s,p)
                if crew and crew.burning then cells[#cells+1]=posName(p) end
            end
            if #cells>0 then entry("Огонь","1 урон горящим на "..table.concat(cells,", ")) end
        elseif stage.key=="environment" then
            if s.scenarioId=="tide" or s.scenarioId=="skyfire" then
                local cells={}
                for p=1,64 do
                    local _,_,mark=R.ScenarioMarker(s,p)
                    if mark=="water" or mark=="strike" then cells[#cells+1]=posName(p) end
                end
                if #cells>0 then
                    entry(s.scenarioId=="tide" and "Прилив" or "Авианалёт",table.concat(cells,", "))
                end
            elseif s.scenarioId=="convoy" and not z.trainDirection and not z.stopped and z.props[z.cart] then
                entry("Рудная вагонетка","Проходит следующий перегон.")
            end
        elseif stage.key=="enemies" then
            for _,u in ipairs(U.enemies) do
                local who="Атака "..U.order[u.id].." · "..R.UnitName(u)
                local targets={}
                for _,p in ipairs(R.Threats(s,u)) do targets[#targets+1]=orderTarget(s,p) end
                if #targets>0 then
                    entry(who,posName(u.pos).." > "..table.concat(targets,", ").." · "..R.EnemyDamage(u).." ур.",u.id)
                else entry(who,posName(u.pos).." · удар не достигнет цели",u.id) end
            end
            for _,u in ipairs(s.units) do
                if u.team=="enemy" and u.pos and u.hp>0 and not u.removed and not u.intent then
                    local role=u.kind=="psion" and "аура даёт обычным силитидам +1 к прочности" or "атака не запланирована"
                    entry(R.UnitName(u),posName(u.pos).." · "..role,u.id)
                end
            end
        elseif stage.key=="mission" then
            if s.scenarioId=="beacons" and (s.turn==2 or s.turn==4) then
                local p=z.groups[s.turn/2][1]
                if z.props[p] then entry("Пуск ракеты",posName(p).." · струи накроют четыре соседние клетки.") end
            elseif s.scenarioId=="convoy" then
                local path=R.ScenarioTrainPath(s)
                if path[1] then entry("Поезд",posName(path[1]).." > "..posName(path[2]).." · если путь свободен.") end
            end
        elseif stage.key=="emergence" and #s.spawns>0 then
            local cells={}
            for _,p in ipairs(s.spawns) do cells[#cells+1]=posName(p) end
            entry("Выход роя",table.concat(cells,", ").." · занятый разлом задержит жука.")
        end
    end
    if s.turn<s.turns then
        local movers={}
        for _,u in ipairs(s.units) do
            if u.team=="enemy" and u.hp>0 and u.pos and not u.removed then
                movers[#movers+1]=R.UnitName(u).." ("..posName(u.pos)..")"
            end
        end
        if #movers>0 then entry("Манёвры выживших",table.concat(movers,", ")) end
        if #s.spawns>0 then entry("Манёвры подкрепления","Вышедшие силитиды выберут позиции и цели.") end
        if s.turn+1<s.turns then entry("Разломы","Откроются при наличии подкреплений.") end
        entry("Ход отряда","Управление переходит игроку.")
    else entry("Конец боя","Уцелевшие силитиды отступят.") end
    return lines
end

local function orderRowTooltip(row)
    if row.entry and not row.entry.id and row:IsShown() then
        GameTooltip:SetOwner(row,"ANCHOR_LEFT"); GameTooltip:SetText(row.entry.title)
        tipline(row.entry.detail,paper); GameTooltip:Show()
    elseif GameTooltip:IsOwned(row) then GameTooltip:Hide() end
end

local function drawOrderRows()
    local entries=U.planEntries or {}
    local limit=math.max(0,#entries-#U.planRows)
    U.planStart=math.max(0,math.min(U.planStart or 0,limit))
    for i,row in ipairs(U.planRows) do
        row.entry=entries[i+U.planStart]
        toggle(row,row.entry~=nil)
        if row.entry then
            put(row.title,row.entry.title,paper)
            put(row.detail,row.entry.detail,muted)
        end
    end
    U.hoverRowId=U.hoverRow and U.hoverRow.entry and U.hoverRow.entry.id
    if U.hoverRow then orderRowTooltip(U.hoverRow) end
    styleButton(U.planBack,U.planStart>0,false)
    styleButton(U.planNext,U.planStart<limit,false)
    put(U.planRange,(U.planStart+1).."-"..math.min(U.planStart+#U.planRows,#entries).." / "..#entries,muted)
end

redrawOrderTab=function(s)
    U.planEntries=pendingOrders(s)
    if U.planTurn~=s.turn or U.planSeed~=s.seed then
        U.planStart,U.planTurn,U.planSeed=0,s.turn,s.seed
    end
    drawOrderRows()
end

updateFocus=function(s,follow)
    if not s then return end
    local focus,buildings
    if s.phase=="player" and not U.playing and not U.scrim:IsShown() then
        local hovered=U.hover and R.UnitAt(s,U.hover)
        local aimed=U.landingOptions and U.aim and R.UnitAt(s,U.aim)
        focus=U.hoverRowId or (aimed and aimed.team=="enemy" and aimed.id)
            or (hovered and hovered.team=="enemy" and hovered.hp>0 and hovered.id)
        local machine=selected()
        local aim=U.aim
        if U.hover and not U.hoverRowId and not U.landingOptions then
            if U.mode=="attack" and U.options[U.hover] then aim=U.hover
            elseif U.mode=="move" and hovered and hovered.team=="enemy" then aim=U.hover
            elseif U.mode=="support" then
                if switchesSupportSelection(s,U.hover,hovered) then aim=nil
                elseif U.supportOrder~="move" or not U.supportFrom or (hovered and hovered.team=="enemy") then aim=U.hover end
            end
        end
        if aim then
            if U.mode=="support" then buildings=R.PreviewSupportBuildings(s,U.supportFrom,aim)
            elseif machine then
                local landing=U.landingOptions and U.options[U.hover] and U.hover or U.landing
                buildings=R.PreviewBuildings(s,machine.id,aim,landing)
            end
        end
    end
    R.Iso.SetFocus(s,focus,buildings)
    if not U.showOrders or not U.planList:IsShown() then return end
    if follow and focus and U.hover and not U.hoverRowId then
        for i,e in ipairs(U.planEntries) do
            if e.id==focus then
                if i<=U.planStart then U.planStart=i-1; drawOrderRows()
                elseif i>U.planStart+#U.planRows then U.planStart=i-#U.planRows; drawOrderRows() end
                break
            end
        end
    end
    for _,row in ipairs(U.planRows) do
        local active=focus and row.entry and row.entry.id==focus
        tint(row.fill,active and {0.28,0.20,0.13} or panel)
        tint(row.edge,active and ember or seam)
        if row.entry then put(row.title,row.entry.title,active and ember or paper) end
    end
end

local function buildOrderTab(f)
    U.squadTab=button(f,SIDE+12,107,125,23,"Отряд и задания",function()
        U.showOrders,U.hoverRowId=false,nil
        refresh()
    end)
    U.initiativeTab=button(f,SIDE+141,107,147,23,"Очерёдность ходов",function()
        U.showOrders=true
        refresh()
    end)
    local list=CreateFrame("Frame","RiftWatchSideOrders",f)
    list:SetPoint("TOPLEFT",f,"TOPLEFT",SIDE+12,-134)
    list:SetSize(276,272); list:EnableMouseWheel(true)
    local function scroll(delta)
        U.planStart=U.planStart+delta
        U.hoverRowId=nil
        drawOrderRows()
        updateFocus(U.view or R.state)
    end
    local function wheel(_,delta) scroll(-delta) end
    list:SetScript("OnMouseWheel",wheel)
    U.planList,U.planRows,U.planStart=list,{},0
    for i=1,5 do
        local row=CreateFrame("Frame",nil,list)
        row:SetPoint("TOPLEFT",list,"TOPLEFT",0,-(i-1)*49); row:SetSize(276,48)
        row:EnableMouse(true); row:EnableMouseWheel(true); row:SetScript("OnMouseWheel",wheel)
        row.fill=rect(row,0,0,276,48,panel)
        row.edge=rect(row,0,47,276,1,seam)
        row.title=inscribe(row,5,1,267,18,13,paper)
        row.detail=inscribe(row,5,19,267,28,11,muted)
        row.detail:SetJustifyV("TOP")
        row:SetScript("OnEnter",function()
            U.hoverRow,U.hoverRowId=row,row.entry and row.entry.id
            updateFocus(U.view or R.state)
            orderRowTooltip(row)
        end)
        row:SetScript("OnLeave",function()
            U.hoverRow,U.hoverRowId=nil,nil
            if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
            updateFocus(U.view or R.state)
        end)
        U.planRows[i]=row
    end
    U.planBack=button(list,0,246,70,23,"Вверх",function() scroll(-1) end)
    U.planRange=inscribe(list,76,246,124,23,12,muted,"CENTER")
    U.planNext=button(list,206,246,70,23,"Вниз",function() scroll(1) end)
    list:Hide()
end

startGame = function(seed,id,difficulty,options)
    local previous=R.state
    local s,reason=R.New(seed,id,difficulty,nil,nil,options or {workshop=true})
    if not s then
        newMission(seed,id,difficulty)
        put(U.pickNote,reason or "Не удалось начать миссию.",ember)
        return
    end
    autoSelect()
    U.note=nil; U.bad=nil
    hideDialog()
    R.Iso.ResetCamera()
    if s.trial then
        run(R.ConfirmDeployment,autoSelect)
        return true
    end
    local usesArrival=R.UsesOriginalObjectives(s)
    if usesArrival and not R.Replay.Fast() then
        play(R.Replay.Arrival(previous,s))
    else
        if usesArrival then R.Iso.TimeFlash("Высадка") end
        refresh()
    end
    return true
end

local function clearOldTutorial(s)
    if not s then return end
    s.introPending,s.tutorialStep=nil,nil
    if s.checkpoint then
        s.checkpoint.introPending,s.checkpoint.tutorialStep=nil,nil
    end
end

local function firstOpen(key)
    if not key then return false end
    local seen=RiftWatchOnboardingDB
    if type(seen)~="table" then seen={}; RiftWatchOnboardingDB=seen end
    if seen.account then return false end
    -- Older installs stored one flag per character.
    if R.state or next(seen) then seen.account=true; return false end
    if startGame(nil,"defense","normal") then seen.account=true; return true end
    return false
end

local function chooseScenario(id)
    local spec=R.ScenarioById[id]
    local available=not R.CanStartScenario or R.CanStartScenario(id,U.nextDifficulty)
    U.scenarioId=spec and available and id or "random"
    if spec and not available then spec=nil end
    put(U.pickName,spec and spec.name or "Случайная карта")
    local introduction=spec and U.nextDifficulty=="normal" and spec.openingHint
    put(U.pickText,introduction or (spec and spec.summary) or "Одна из карт списка будет выбрана при высадке.")
    put(U.pickGoal,introduction and "Удержите поселение до конца четвёртого хода."
        or (spec and ("Задача: "..spec.objective) or "Код района позволяет повторить тот же выбор и начальную расстановку."))
    put(U.pickTurns,spec and (introduction and ("Вводная миссия  ·  "..spec.turns.." хода") or ("Ходов: "..spec.turns)) or "")
    local trial=R.Workshop.Status(U.scenarioId)
    toggle(U.trialButton,trial=="available")
    for key,b in pairs(U.mapButtons) do
        local enabled=key=="random" or not R.CanStartScenario or R.CanStartScenario(key,U.nextDifficulty)
        styleButton(b,enabled,key==U.scenarioId)
    end
end

local function chooseDifficulty(id)
    U.nextDifficulty=R.Difficulty(id).id
    for key,b in pairs(U.difficultyButtons) do styleButton(b,true,key==U.nextDifficulty) end
    chooseScenario(U.scenarioId)
end

newMission = function(prefill,id,difficulty)
    if U.playing then return end
    R.Iso.Release(); GameTooltip:Hide()
    U.leadersPage:Hide(); U.workshop:Hide(); U.scrim:Show(); U.general:Hide(); U.picker:Show(); tint(U.shade,ink,R.state and 0.93 or 1)
    U.copyInput:ClearFocus()
    U.input:ClearFocus(); U.input:SetText(prefill and tostring(prefill) or "")
    U.replaySeed=prefill and tostring(prefill) or nil
    local active=activeGame(R.state)
    put(U.pickNotice,active and "При подтверждении текущий бой будет заменён." or "Выберите район операции.")
    put(U.pickNote,"")
    put(U.launch.caption,active and "Заменить миссию" or "Высадиться")
    toggle(U.repeatCode,R.state)
    U.scenarioId=id or (R.state and "random" or "defense")
    chooseDifficulty(difficulty or R.Difficulty(R.state).id)
end

showTrial=function()
    local draft, why=R.Workshop.Start(U.scenarioId)
    if not draft then put(U.pickNote,why,ember); return end
    local spec=draft.trial
    local crew={}
    for i,kind in ipairs(spec.team) do crew[i]=R.Names[kind].." · "..posName(spec.deployment[i]) end
    local note=activeGame(R.state) and "\n\nТекущий бой будет заменён." or ""
    present(spec.title, spec.description.."\n\n"..spec.objective.."\n\n"..table.concat(crew,"\n")..note)
    sizePrompt(292)
    modalButton(U.dismiss,"К выбору карты",function() newMission(nil,draft.scenarioId,U.nextDifficulty) end)
    modalButton(U.confirm,"Начать испытание",function() startGame(draft.seed,draft.scenarioId,draft.difficulty,draft) end)
end

showUnlock=function()
    local spec=R.Workshop.Notice()
    if not spec then return end
    present("Доступна новая машина",R.Names[spec.machine].." теперь доступен для выбора.\n\n"..spec.description..
        "\n\nДобавьте машину в отряд перед следующей миссией.")
    sizePrompt(278,362)
    U.unlockPictures[spec.machine]:Show()
    modalButton(U.dismiss,"Закрыть",function()
        R.Workshop.DismissNotice(spec.id); hideDialog(); refresh()
    end)
    modalButton(U.confirm,"Настроить отряд",function()
        R.Workshop.DismissNotice(spec.id); openWorkshop()
    end)
end

local function launchMap()
    local value=(U.input:GetText() or ""):match("^%s*(.-)%s*$")
    if value~="" and value~=U.replaySeed then
        local redeemed,message=R.Workshop.RedeemCode(value)
        if redeemed~=nil then
            if redeemed then
                U.input:SetText("")
                U.input:ClearFocus()
                chooseScenario(U.scenarioId)
            end
            put(U.pickNote,message,redeemed and mint or ember)
            return
        end
    end
    local seed=tonumber(value)
    if value~="" and (not value:match("^%d+$") or not seed or seed<1 or seed>2147483646) then
        put(U.pickNote,"Код должен быть целым числом от 1 до 2147483646.",ember)
        return
    end
    startGame(seed,U.scenarioId,U.nextDifficulty)
end

local function endTurn()
    if U.playing then R.Replay.Finish(); R.Iso.TimeFlash("Перемотка"); return end
    local s=R.state
    if U.aim then fire(); return end
    if not activeGame(s) then newMission(); return end
    if s.phase=="deploy" then run(R.ConfirmDeployment,autoSelect); return end
    if s.phase~="player" then return end
    local count=readyCount(s)
    local function resolve() hideDialog(); run(R.EndTurn,autoSelect) end
    if count==0 then resolve(); return end
    present("Передать ход рою?","Машин, которые ещё могут действовать: "..count..". После передачи хода силитиды выполнят объявленные атаки.")
    modalButton(U.dismiss,"Продолжить бой",hideDialog)
    modalButton(U.confirm,"Завершить ход",resolve)
end

local function resetTurn()
    local s=R.state
    if not activeGame(s) then newMission(s.seed,s.scenarioId,s.difficulty); return end
    present("Вернуть начало хода?","Машины, рой и окружение вернутся к началу текущего хода. Перемотка доступна один раз за миссию.")
    modalButton(U.dismiss,"Отмена",hideDialog)
    modalButton(U.confirm,"Перемотать",function() hideDialog(); run(R.ResetTurn,autoSelect) end)
end

local function openHelp()
    if not U.playing then showScrollableText("Полевой устав",rules) end
end

local function buildPicker(scrim)
    local m=CreateFrame("Frame",nil,scrim)
    U.picker=m; m:SetSize(740,477); m:SetPoint("CENTER",scrim,"CENTER")
    rect(m,0,0,740,477,seam); rect(m,1,1,738,475,panel,"BORDER"); rect(m,1,1,738,3,brass,"ARTWORK")
    put(inscribe(m,20,14,421,29,23,paper),"Выбор карты")
    U.pickNotice=inscribe(m,21,43,694,21,13,muted)
    U.trialButton=button(m,447,17,125,31,"Испытание",showTrial)
    button(m,582,17,138,31,"Отряд",function() openWorkshop() end)
    U.mapButtons={}
    local function option(index,id,name)
        local x,y=20+(index%2)*201,77+math.floor(index/2)*53
        local b=button(m,x,y,194,46,name,function() chooseScenario(id) end)
        if id=="finale" then
            if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
            addTip(b,"Финальная миссия",function()
                local difficulty=U.nextDifficulty
                if R.CanStartScenario(id,difficulty) then return "Защитите ратушу и остановите предводителя роя." end
                local goal=difficulty=="heroic" and "Победите на героике на всех десяти других картах."
                    or "Победите на каждой из десяти других карт."
                return goal.." Победы: "..R.Leaders.VictoryCount(difficulty).." / 10."
            end)
        end
        U.mapButtons[id]=b
    end
    option(0,"random","Случайная")
    for i,spec in ipairs(R.Scenarios) do option(i,spec.id,spec.name) end
    rect(m,426,76,294,321,ink,"BORDER")
    U.pickName=inscribe(m,439,87,267,44,17,paper)
    U.pickText=inscribe(m,439,134,266,67,13,muted); U.pickText:SetJustifyV("TOP")
    U.pickGoal=inscribe(m,439,205,266,50,13,brass); U.pickGoal:SetJustifyV("TOP")
    U.pickTurns=inscribe(m,439,258,266,22,12,muted)
    U.difficultyButtons={}
    for index,key in ipairs({"normal","heroic"}) do
        local mode=R.Difficulty(key)
        local difficultyButton=button(m,439+(index-1)*135,288,128,31,mode.name,function() chooseDifficulty(key) end)
        local hint=key=="heroic" and "В рое встречаются усиленные силитиды. За победу, задачи и зачистку начисляются дополнительные очки."
            or "Начните с вводного боя в Лесоречье."
        addTip(difficultyButton,mode.name,hint.." Максимум "..R.ScoreMaximum(key).." очков.")
        U.difficultyButtons[key]=difficultyButton
    end
    put(inscribe(m,439,327,266,17,12,muted),"Код района (необязательно)")
    rect(m,439,350,132,32,raised,"ARTWORK")
    U.input=CreateFrame("EditBox",nil,m)
    U.input:SetSize(124,32); U.input:SetPoint("TOPLEFT",m,"TOPLEFT",444,-350)
    U.input:SetFontObject(GameFontHighlight); U.input:SetAutoFocus(false)
    U.input:SetMaxLetters(15); U.input:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    U.input:SetScript("OnEnterPressed",launchMap)
    U.input:SetScript("OnTextChanged",function(_,userInput)
        if userInput then
            U.replaySeed=nil
            put(U.pickNote,"")
        end
    end)
    U.repeatCode=button(m,580,350,124,32,"Тот же код",function()
        chooseDifficulty(R.state.difficulty); chooseScenario(R.state.scenarioId)
        U.input:SetText(tostring(R.state.seed)); U.input:ClearFocus()
        U.replaySeed=tostring(R.state.seed)
        put(U.pickNote,"")
    end)
    U.pickNote=inscribe(m,20,397,696,22,12,ember)
    button(m,20,426,134,33,"Отмена",function()
        hideDialog()
        if not R.state then U.frame:Hide() end
    end)
    button(m,164,426,134,33,"Лидеры",openLeaders)
    button(m,308,426,115,33,"Книги",openBooks)
    U.launch=button(m,514,426,206,33,"Высадиться",launchMap)
    styleButton(U.launch,true,true)
    m:Hide()
end

local function buildLeaders(scrim)
    local m=CreateFrame("Frame","RiftWatchLeadersWindow",scrim)
    U.leadersPage=m
    m:SetSize(868,520); m:SetPoint("CENTER",scrim,"CENTER")
    rect(m,0,0,868,520,seam); rect(m,1,1,866,518,panel,"BORDER"); rect(m,1,1,866,3,brass,"ARTWORK")
    put(inscribe(m,20,7,207,31,24,paper),"Лидеры")
    m.ratings={}
    local function ratingButton(x,version)
        m.ratings[version]=button(m,x,39,67,28,leaderRatingLabels[version],function()
            if m.version==version then m.version=nil else m.version=version end
            m.archived=false
            m.page=1
            redrawLeaders()
        end)
        addTip(m.ratings[version],"Рейтинг "..leaderRatingLabels[version],function()
            return m.version==version and "Вернуться к текущим рекордам." or "Открыть рекорды по этим правилам."
        end)
    end
    ratingButton(20,R.LegacyRatingVersion)
    ratingButton(90,R.ObjectiveRatingVersion)
    ratingButton(160,R.ProtectionRatingVersion)
    rect(m,244,22,1,440,seam,"ARTWORK"); rect(m,20,462,828,1,seam,"ARTWORK")
    m.maps={}; m.rows={}
    local function mapButton(id,name,y)
        m.maps[id]=button(m,20,y,207,30,name,function()
            GameTooltip:Hide()
            m.map=id~="all" and id or nil
            m.page=1
            redrawLeaders()
        end)
    end
    mapButton("all","Все карты",72)
    for i,spec in ipairs(R.Scenarios) do mapButton(spec.id,spec.name,72+i*32) end

    m.title=inscribe(m,261,16,390,32,22,paper)
    button(m,657,16,191,31,"Как начисляются очки",function()
        local version=m.archived and 1 or m.version or R.RatingVersion
        showScrollableText("Как начисляются очки",R.ScoreGuide(version))
        modalButton(U.dismiss,"К лидерам",function() U.general:Hide(); m:Show(); redrawLeaders() end)
    end)
    m.description=inscribe(m,262,53,580,52,13,muted); m.description:SetJustifyV("TOP")
    put(inscribe(m,264,100,26,25,12,muted,"CENTER"),"#")
    put(inscribe(m,305,100,160,25,12,muted),"Игрок")
    put(inscribe(m,465,100,79,25,12,muted,"RIGHT"),"Рекорд")
    m.mapHeader=inscribe(m,562,100,165,25,12,muted)
    put(m.mapHeader,"Карта")
    put(inscribe(m,722,100,84,25,12,muted,"RIGHT"),"Общий счёт")
    rect(m,260,125,587,1,seam,"ARTWORK")
    for i=1,leadersPerPage do
        local row=CreateFrame("Frame",nil,m)
        row:SetSize(587,31); row:SetPoint("TOPLEFT",m,"TOPLEFT",260,-(127+(i-1)*33))
        row:EnableMouse(true)
        row.fill=rect(row,0,0,587,31,panel)
        row.rank=inscribe(row,4,0,26,31,13,muted,"CENTER")
        row.player=inscribe(row,45,0,157,31,14,paper); row.player:SetWordWrap(false)
        row.points=inscribe(row,209,0,75,31,14,paper,"RIGHT")
        row.map=inscribe(row,302,0,154,31,12,muted)
        row.total=inscribe(row,465,0,71,31,13,paper,"RIGHT")
        row.badge=R.BuildGradeBadge(row,538,0,29,29,11,33,true)
        row.grade=row.badge.label
        addTip(row,"Рекорд",function()
            local entry=row.entry
            if not entry then return end
            local name=entry.name..(entry.realm and entry.realm~="" and ("-"..entry.realm) or "")
            local map=R.ScenarioById[entry.mapId]
            return name..(map and ("\n"..map.name) or "")
        end)
        m.rows[i]=row
    end
    m.empty=inscribe(m,266,177,574,72,16,muted,"CENTER")
    m.status=inscribe(m,20,476,283,26,12,muted)
    m.archive=button(m,315,475,88,32,"Архив",function()
        m.archived=not m.archived
        m.version=nil
        m.page=1
        redrawLeaders()
    end)
    m.previous=button(m,418,475,66,32,"Назад",function() m.page=m.page-1; redrawLeaders() end)
    m.pageNumber=inscribe(m,487,475,57,32,12,muted,"CENTER")
    m.following=button(m,548,475,66,32,"Далее",function() m.page=m.page+1; redrawLeaders() end)
    m.sync=button(m,632,475,103,32,"Обновить",function() R.Leaders.Sync(); redrawLeaders() end)
    m.close=button(m,743,475,104,32,"Закрыть",closeLeaders)
    m:Hide()
    if R.Leaders then
        R.Leaders.OnChange=function() if U.scrim:IsShown() and m:IsShown() then redrawLeaders() end end
    end
end

local function buildDialog(f)
    local scrim=CreateFrame("Frame",nil,f)
    U.scrim=scrim; scrim:SetAllPoints(); scrim:SetFrameLevel(f:GetFrameLevel()+65)
    scrim:EnableMouse(true)
    U.shade=rect(scrim,0,0,W,H,ink,"BACKGROUND",0.9)
    local m=CreateFrame("Frame",nil,scrim)
    U.general=m
    m:SetSize(568,438); m:SetPoint("CENTER",scrim,"CENTER")
    m.back=rect(m,0,0,568,438,seam)
    m.panel=rect(m,1,1,566,436,panel,"BORDER")
    rect(m,1,1,566,3,brass,"ARTWORK")
    U.unlockPictures={}
    for _,id in ipairs({"boulder","hook","judo"}) do
        local icon=R.Iso.Icon(m,398,80,142,125,id)
        U.unlockPictures[id]=icon; icon:Hide()
    end
    U.dialogTitle=inscribe(m,23,19,515,34,24,paper)
    U.dialogBody=inscribe(m,25,65,516,289,14,paper); U.dialogBody:SetJustifyV("TOP")
    U.orderScroll=CreateFrame("Frame","RiftWatchOrderScroll",m)
    U.orderScroll:SetPoint("TOPLEFT",m,"TOPLEFT",25,-65)
    U.orderScroll:SetSize(516,267); U.orderScroll:SetClipsChildren(true)
    U.orderScroll:EnableMouseWheel(true)
    U.orderScroll:SetScript("OnMouseWheel",function(_,delta) scrollOrders(-delta*42) end)
    U.orderText=inscribe(U.orderScroll,0,0,516,267,14,paper)
    U.orderText:SetJustifyV("TOP")
    U.orderScroll:Hide()
    U.copyPanel=CreateFrame("Frame",nil,m)
    U.copyPanel:SetPoint("TOPLEFT",m,"TOPLEFT",25,-113)
    U.copyPanel:SetSize(244,36)
    rect(U.copyPanel,0,0,244,36,raised)
    U.copyInput=CreateFrame("EditBox","RiftWatchSeedCopy",U.copyPanel)
    U.copyInput:SetPoint("TOPLEFT",U.copyPanel,"TOPLEFT",8,0)
    U.copyInput:SetSize(228,36)
    U.copyInput:SetFontObject(GameFontHighlight); U.copyInput:SetAutoFocus(false)
    U.copyInput:SetScript("OnEscapePressed",hideDialog)
    U.copyInput:SetScript("OnEnterPressed",hideDialog)
    U.copyPanel:Hide()
    U.modalHint=inscribe(m,25,341,516,37,13,muted)
    U.dismiss=button(m,24,382,152,35,"",nil)
    U.alt=button(m,192,382,152,35,"",nil)
    U.confirm=button(m,360,382,184,35,"",nil)
    styleButton(U.confirm,true,true)
    buildPicker(scrim)
    buildLeaders(scrim)
    R.BuildWorkshopDialog(scrim,{U=U, rect=rect, inscribe=inscribe, put=put, button=button, style=styleButton,
        toggle=toggle, addTip=addTip, hide=hideDialog, redraw=refresh, returnToPicker=newMission, colors={ink=ink,panel=panel,raised=raised,
        seam=seam,brass=brass,paper=paper,muted=muted,mint=mint,ember=ember,blue=crystalBlue,dim=dim},
        kinds=machineKinds, attacks=descriptions, charged=chargedWeapons, trialForKind=trialForKind})
    openWorkshop=U.workshop.Open
    scrim:Hide()
end

local function mode(name)
    if U.playing then return end
    clearAim(); U.supportFrom=nil; U.mode=name; U.note=nil; U.bad=nil; refresh()
end

local function selectCrew(p,order)
    U.mode,U.supportFrom,U.supportOrder="support",p,order
    clearAim(); U.note=nil; U.bad=nil; refresh()
end

local function makeRoster(f,i)
    local x,y,w,h=SIDE+12,227+(i-1)*39,277,36
    local b=CreateFrame("Button",nil,f)
    b:SetSize(w,h); b:SetPoint("TOPLEFT",f,"TOPLEFT",x,-y)
    b.fill=rect(b,0,0,w,h,raised); b.flag=rect(b,0,0,3,h,seam,"BORDER")
    b.icons={}
    for _,kind in ipairs(machineKinds) do
        local icon=R.Iso.Icon(b,6,1,40,36,kind)
        b.icons[kind]=icon; icon:Hide()
    end
    b.title=inscribe(b,49,2,174,18,14,paper)
    b.sub=inscribe(b,49,19,181,16,11,muted)
    b.hp=inscribe(b,226,8,42,20,13,mint,"RIGHT")
    local hi=b:CreateTexture(nil,"HIGHLIGHT"); hi:SetAllPoints(); hi:SetColorTexture(1,1,0.8,0.08)
    b:SetScript("OnClick",function()
        local u=R.state and R.state.units[i]
        if u then chooseUnit(u.id) end
    end)
    b:SetScript("OnEnter",function(self)
        local u=R.state and R.state.units[i]
        if u then shortTip(self,R.UnitName(u),attackText(R.state,u)) end
    end)
    b:SetScript("OnLeave",function() GameTooltip:Hide() end)
    return b
end

local function resizeWindow()
    local scale=math.min(1,(UIParent:GetWidth()-16)/W,(UIParent:GetHeight()-16)/H)
    U.frame:SetScale(math.max(0.35,scale))
end

local function syncSoundButton()
    local enabled=R.Audio.Enabled()
    put(U.sound.caption,enabled and "Звук: вкл." or "Звук: выкл.")
    styleButton(U.sound,true,enabled)
end

local function buildFastIcon(b)
    local pieces={rear={},front={},shine={}}
    local shadow={0.04,0.08,0.085}
    local function line(kind,x,y,w,level)
        local t=b:CreateTexture(nil,"ARTWORK",nil,level)
        t:SetPoint("TOPLEFT",b,"TOPLEFT",x,-y); t:SetSize(w,1)
        if kind=="shadow" then tint(t,shadow) else pieces[kind][#pieces[kind]+1]=t end
    end
    for dy=-6,6 do
        local w=14-2*math.abs(dy)
        line("shadow",8,15+dy,w,0)
        line("shadow",17,15+dy,w,3)
        if w>4 then
            line("rear",9,15+dy,w-3,1)
            line("front",18,15+dy,w-3,4)
            if dy<0 and w>6 then line("shine",18,15+dy,2,5) end
        end
    end
    b.caption:Hide()
    return pieces
end

local function syncFastButton()
    local active=R.Replay.Fast()
    styleButton(U.fast,true,active)
    local colors={rear=active and {0.31,0.68,0.63} or {0.63,0.59,0.46},
        front=active and mint or paper, shine=active and {0.74,1,0.93} or {1,0.98,0.87}}
    for kind,bars in pairs(U.fastIcon) do
        for _,bar in ipairs(bars) do tint(bar,colors[kind]) end
    end
end

local function buildVictoryBanner(f)
    local banner=CreateFrame("Frame","RiftWatchVictoryBanner",f)
    banner:SetSize(394,98)
    banner:SetFrameLevel(f:GetFrameLevel()+55)
    banner:EnableMouse(false)
    local frame=banner:CreateTexture(nil,"BACKGROUND")
    frame:SetAllPoints()
    frame:SetTexture("Interface\\AddOns\\RiftWatch\\Art\\VictoryFrame")
    banner.title=inscribe(banner,48,20,298,43,33,paper,"CENTER")
    banner.region=inscribe(banner,56,60,282,18,12,brass,"CENTER")
    put(banner.title,"Победа!")
    local function place(progress)
        banner:ClearAllPoints()
        banner:SetPoint("TOPLEFT",f,"TOPLEFT",(SIDE-394)/2,-(160+10*(1-progress)))
        banner:SetAlpha(progress)
    end
    function banner:Reveal(color,region)
        frame:SetVertexColor(color[1],color[2],color[3])
        put(self.region,region,color)
        self.elapsed=0
        place(0)
        self:Show()
        self:SetScript("OnUpdate",function(owner,dt)
            owner.elapsed=owner.elapsed+dt
            local t=math.max(0,math.min(1,(owner.elapsed-0.10)/0.45))
            place(1-(1-t)^3)
            if t==1 then owner:SetScript("OnUpdate",nil) end
        end)
    end
    banner:SetScript("OnHide",function(self) self:SetScript("OnUpdate",nil) end)
    banner:Hide()
    return banner
end

local function buildBattleReport(f)
    local report=CreateFrame("Frame","RiftWatchBattleReport",f)
    report:SetPoint("TOPLEFT",f,"TOPLEFT",SIDE+5,-155)
    report:SetSize(290,354)
    report:SetFrameLevel(f:GetFrameLevel()+12)
    report:EnableMouse(true)
    rect(report,0,0,290,354,panel,"BACKGROUND")
    report.badge=R.BuildGradeBadge(report,206,0,72,68,26,198)
    report.grade=report.badge.label
    put(inscribe(report,9,4,191,17,12,brass),"Общий счёт")
    report.total=inscribe(report,9,19,197,32,24,paper)
    rect(report,8,65,269,1,seam,"ARTWORK")
    local clip=CreateFrame("Frame",nil,report)
    clip:SetPoint("TOPLEFT",report,"TOPLEFT",8,-69)
    clip:SetSize(270,242)
    clip:SetClipsChildren(true)
    local content=CreateFrame("Frame",nil,clip)
    content:SetSize(264,242)
    local function makeRow(goal)
        local row=CreateFrame("Frame",nil,content)
        row:SetSize(262,35)
        row.divider=rect(row,0,34,262,1,seam,"ARTWORK",0.55)
        row.label=inscribe(row,goal and 12 or 1,2,goal and 248 or 174,17,goal and 12 or 13,paper)
        row.detail=inscribe(row,goal and 12 or 1,18,goal and 248 or 259,14,11,muted)
        if not goal then
            row.points=inscribe(row,173,1,88,19,13,mint,"RIGHT")
            row.label:SetWordWrap(false)
        end
        return row
    end
    report.rows,report.goals={},{}
    for i=1,7 do
        report.rows[i]=makeRow(false)
    end
    local track=rect(clip,267,0,3,242,seam,"BORDER",0.5)
    local thumb=rect(clip,267,0,3,242,brass,"ARTWORK")
    report.offset=0
    local function scroll(offset)
        local h=clip:GetHeight()
        local max=math.max(0,content:GetHeight()-h)
        report.offset=math.min(max,math.max(0,offset))
        content:ClearAllPoints()
        content:SetPoint("TOPLEFT",clip,"TOPLEFT",0,report.offset)
        toggle(track,max>0); toggle(thumb,max>0)
        if max>0 then
            local thumbH=math.max(16,h*h/content:GetHeight())
            thumb:SetHeight(thumbH); thumb:ClearAllPoints()
            thumb:SetPoint("TOPLEFT",clip,"TOPLEFT",267,-(h-thumbH)*report.offset/max)
        end
        styleButton(report.up,report.offset>0,false)
        styleButton(report.down,report.offset<max,false)
    end
    report.up=button(report,156,318,56,25,"Выше",function() scroll(report.offset-64) end)
    report.down=button(report,217,318,60,25,"Ниже",function() scroll(report.offset+64) end)
    report:EnableMouseWheel(true)
    report:SetScript("OnMouseWheel",function(_,delta) scroll(report.offset-32*delta) end)
    function report:List(scores,goals,reset)
        local y,used=0,0
        local function place(row,indent)
            if indent then row.label:SetHeight(0) end
            row.detail:SetHeight(0)
            local labelH=indent and math.max(16,math.ceil(row.label:GetStringHeight())) or 16
            local detailH=math.max(14,math.ceil(row.detail:GetStringHeight()))
            local height=labelH+detailH+5
            row.label:SetHeight(labelH)
            row.detail:SetHeight(detailH)
            row.detail:ClearAllPoints()
            row.detail:SetPoint("TOPLEFT",row,"TOPLEFT",indent and 12 or 1,-(labelH+2))
            row.divider:ClearAllPoints()
            row.divider:SetPoint("TOPLEFT",row,"TOPLEFT",0,1-height)
            row:SetHeight(height)
            row:ClearAllPoints(); row:SetPoint("TOPLEFT",content,"TOPLEFT",0,-y)
            y=y+height
            row:Show()
        end
        for i,entry in ipairs(scores) do
            local row=self.rows[i]
            put(row.label,entry.label,paper)
            put(row.detail,entry.detail,muted)
            put(row.points,entry.points.." / "..entry.max,entry.points>0 and mint or dim)
            if entry.max>0 then place(row,false) else row:Hide() end
            if i==3 or i==4 then
                for _,task in ipairs(goals) do
                    if (task.role=="scenario" and i==3) or (task.role~="scenario" and i==4) then
                        used=used+1
                        local goal=self.goals[used] or makeRow(true)
                        self.goals[used]=goal
                        put(goal.label,task.label,paper)
                        local status=task.done and "Выполнено" or task.status=="partial" and "Частично" or "Не выполнено"
                        put(goal.detail,status..(task.progress and ("   "..task.progress) or ""),task.done and mint or ember)
                        place(goal,true)
                    end
                end
            end
        end
        for i=used+1,#self.goals do self.goals[i]:Hide() end
        content:SetHeight(y)
        scroll(reset and 0 or self.offset)
    end
    report.note=inscribe(report,9,316,143,31,12,muted)
    report.skinReward=button(report,9,318,143,25,"Новый облик",function()
        openWorkshop(true,report.skinUnlocks[1].kind)
    end)
    addTip(report.skinReward,"Награды за героик",function()
        local text={}
        for i,reward in ipairs(report.skinUnlocks or {}) do
            text[i]=R.Names[reward.kind].." — "..R.Workshop.SkinNames[reward.skin]
        end
        return table.concat(text,"\n")
    end)
    report.skinReward:Hide()
    report.history=inscribe(report,9,52,206,12,10,brass)
    report.victory=buildVictoryBanner(f)
    report:Hide()
    return report
end

local function build()
    local f=CreateFrame("Frame","RiftWatchWindow",UIParent)
    U.frame=f; f:Hide(); f:SetSize(W,H); f:SetPoint("CENTER",UIParent,"CENTER")
    f:SetFrameStrata("DIALOG"); f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true)
    tinsert(UISpecialFrames,"RiftWatchWindow")
    rect(f,0,0,W,H,seam); rect(f,1,1,W-2,H-2,ink,"BORDER")
    rect(f,1,1,W-2,3,brass,"ARTWORK"); rect(f,1,4,W-2,60,panel,"ARTWORK")
    local drag=CreateFrame("Frame",nil,f)
    drag:SetSize(W-545,63); drag:SetPoint("TOPLEFT"); drag:EnableMouse(true); drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart",function() f:StartMoving() end)
    drag:SetScript("OnDragStop",function() f:StopMovingOrSizing() end)
    local crest=picture(f,13,9,43,43); art(crest,15)
    put(inscribe(f,64,8,248,28,23,paper),"Дозор Разлома")
    put(inscribe(f,65,36,515,18,12,brass),"Защитите людей от нападения силитидов.")
    U.difficulty=inscribe(f,318,16,137,31,14,R.Difficulty().color,"RIGHT")
    put(U.difficulty,R.Difficulty().name)
    U.fast=button(f,W-537,16,41,31,">>",function()
        local skipped=U.playing
        R.Replay.SetFast(not R.Replay.Fast())
        if skipped then R.Iso.TimeFlash("Перемотка") end
        syncFastButton()
    end)
    U.fastIcon=buildFastIcon(U.fast)
    addTip(U.fast,"Мгновенный режим",function()
        return R.Replay.Fast() and "Включён. Нажмите, чтобы снова показывать движение и атаки по очереди."
            or "Нажмите, чтобы сразу показать исход действия и пропускать следующие анимации."
    end)
    local leaders=button(f,W-488,16,81,31,"Лидеры",openLeaders)
    addTip(leaders,"Лидеры","Рекорды по всем картам и результаты, полученные от участников группы.")
    U.sound=button(f,W-399,16,108,31,"",function()
        R.Audio.SetEnabled(not R.Audio.Enabled())
        syncSoundButton()
    end)
    addTip(U.sound,"Боевые звуки","Переключает звуки машин, роя и попаданий. Работает и во время анимации.")
    U.pauseButtons={
        leaders,
        button(f,W-284,16,87,31,"Правила",openHelp),
        button(f,W-190,16,124,31,"Новая игра",function() newMission() end)
    }
    button(f,W-57,16,39,31,"X",function() f:Hide() end)

    U.phase=inscribe(f,24,74,164,28,21,paper)
    U.grid=inscribe(f,181,77,116,22,14,brass)
    U.gridDefense=inscribe(f,302,77,208,22,14,muted)
    U.seedTag=button(f,SIDE-153,76,126,23,"Код",copySeed)
    addTip(U.seedTag,"Код поля","Щёлкните, чтобы выделить код для копирования.")
    U.pauseButtons[#U.pauseButtons+1]=U.seedTag
    rect(f,16,110,SIDE-45,443,panel,"BORDER")
    rect(f,17,111,SIDE-47,441,{0.068,0.11,0.12},"ARTWORK")
    local viewport=CreateFrame("Frame",nil,f)
    viewport:SetPoint("TOPLEFT",f,"TOPLEFT",17,-111); viewport:SetSize(SIDE-47,441); viewport:SetClipsChildren(true)
    local cameraTools=CreateFrame("Frame",nil,f)
    U.cameraTools=cameraTools
    cameraTools:SetPoint("TOPLEFT",f,"TOPLEFT",SIDE-305,-119); cameraTools:SetSize(267,27)
    cameraTools:SetFrameLevel(f:GetFrameLevel()+56)
    local minus=button(cameraTools,56,0,27,25,"-",function() R.Iso.Zoom(-1) end)
    local plus=button(cameraTools,88,0,27,25,"+",function() R.Iso.Zoom(1) end)
    local reset=button(cameraTools,120,0,69,25,"Сброс",function() R.Iso.ResetCamera() end)
    local hand=button(cameraTools,194,0,66,25,"Сдвиг")
    U.hand=hand
    local ratio=inscribe(cameraTools,0,0,51,25,11,muted,"RIGHT")
    local cameraGuide="Колесо меняет масштаб под курсором. Тяните поле правой кнопкой мыши или используйте кнопку «Сдвиг». Камера работает и во время хода роя."
    addTip(minus,"Отдалить поле",cameraGuide)
    addTip(plus,"Приблизить поле",cameraGuide)
    addTip(reset,"Сбросить камеру","Вернуть исходный масштаб и положение поля.")
    addTip(hand,"Переместить поле","Зажмите эту кнопку левой кнопкой мыши и тяните. Чтобы тянуть саму карту левой кнопкой, щёлкните «Сдвиг». Повторный щелчок вернёт выбор клеток.")
    R.Iso.Build(viewport,BOARD_X-17,BOARD_Y-111,function(p,owner)
        if U.playing and p then return end
        U.hover=p
        local s=U.view or R.state
        updateFocus(s,true)
        local hovered=p and s and R.UnitAt(s,p)
        if p and not (U.showOrders and hovered and hovered.team=="enemy") then showCell(p,owner) else GameTooltip:Hide() end
    end,clickCell,function(zoom,canShrink,canGrow,handActive)
        put(ratio,math.floor(zoom*100+0.5).."%")
        styleButton(minus,canShrink,false); styleButton(plus,canGrow,false)
        U.handActive=handActive
        styleButton(hand,true,handActive)
    end,hand)
    local axes=CreateFrame("Frame",nil,R.Iso.isoWorld)
    axes:SetAllPoints(R.Iso.isoWorld)
    axes:SetFrameLevel(R.Iso.scene:GetFrameLevel()+48)
    axes:EnableMouse(false)
    for i=0,7 do
        local letterX,letterY=R.Iso.Center(57+i)
        local numberX,numberY=R.Iso.Center(8+i*8)
        put(inscribe(axes,letterX-37,letterY+22,21,16,12,muted,"CENTER"),string.char(65+i))
        put(inscribe(axes,numberX+16,numberY+22,21,16,12,muted,"CENTER"),tostring(i+1))
    end
    local compass=inscribe(f,30,125,155,20,12,muted)
    put(compass,"Север справа вверху")
    rect(f,25,579,8,4,mint,"ARTWORK"); put(inscribe(f,39,569,124,23,12,muted),"доступный ход")
    put(inscribe(f,181,569,14,23,14,ember),"!")
    put(inscribe(f,196,569,100,23,12,muted),"под ударом")
    R.Iso.Icon(f,325,574,26,14,"emergence")
    put(inscribe(f,355,569,106,23,12,muted),"выход роя")
    local switchView=button(f,SIDE-197,566,168,29,"Вид сверху",function(b)
        R.Iso.SetTopView(not R.Iso.TopView())
        local flat=R.Iso.TopView()
        put(b.caption,flat and "Изометрия" or "Вид сверху")
        put(compass,flat and "Север вверху" or "Север справа вверху")
        refresh()
    end)
    U.pauseButtons[#U.pauseButtons+1]=switchView
    addTip(switchView,"Вид поля","Переключить изометрию и вид сверху. Все приказы доступны в обоих видах.")

    rect(f,SIDE,76,300,511,panel,"BORDER")
    local objective=CreateFrame("Frame",nil,f)
    U.objective=objective
    objective:SetPoint("TOPLEFT",f,"TOPLEFT",SIDE+13,-80)
    objective:SetSize(275,25); objective:EnableMouse(true)
    U.missionName=inscribe(objective,0,0,275,26,16,paper)
    U.bonus=inscribe(objective,1,51,271,18,12,brass)
    local defeat=CreateFrame("Frame","RiftWatchDefeatBanner",f)
    U.defeat=defeat
    defeat:SetSize(W-32,89); defeat:SetPoint("TOPLEFT",f,"TOPLEFT",16,-65)
    defeat:SetFrameLevel(f:GetFrameLevel()+55); defeat:EnableMouse(false)
    rect(defeat,0,0,W-32,89,{0.22,0.10,0.09})
    rect(defeat,0,0,W-32,2,{0.76,0.39,0.22},"BORDER")
    rect(defeat,0,87,W-32,2,{0.48,0.23,0.16},"BORDER")
    defeat.title=inscribe(defeat,0,-10,W-32,97,80,{1,0.84,0.65},"CENTER")
    defeat.title:SetWordWrap(false); put(defeat.title,"Поражение")
    defeat.losses=inscribe(defeat,14,21,155,45,16,ember)
    defeat.region=inscribe(defeat,W-230,18,183,51,14,brass,"RIGHT")
    defeat:Hide()
    addTip(objective,"Цель миссии",function()
        local s=R.state
        local spec=s and R.ScenarioById[s.scenarioId]
        if spec then
            local intro=s.balanceVersion==R.BalanceVersion and s.difficulty=="normal" and spec.openingHint
            return spec.objective.."\n\n"..(intro or spec.summary)
        end
    end)
    local tasks=CreateFrame("Frame","RiftWatchAdditionalObjectives",f)
    tasks:SetPoint("TOPLEFT",f,"TOPLEFT",SIDE+13,-132)
    tasks:SetSize(275,69)
    U.tasks,U.taskRows=tasks,{}
    for i=1,3 do
        local row=CreateFrame("Frame",nil,tasks)
        row:SetPoint("TOPLEFT",tasks,"TOPLEFT",0,-(i-1)*23)
        row:SetSize(275,23)
        row:EnableMouse(true)
        row.label=inscribe(row,0,0,215,23,12,paper)
        row.status=inscribe(row,218,0,54,23,11,muted,"RIGHT")
        addTip(row,"Задание",function() return row.task and row.task.detail end)
        U.taskRows[i]=row
    end
    buildOrderTab(f)
    U.squadHeading=inscribe(f,SIDE+13,201,135,22,14,brass)
    put(U.squadHeading,"Отряд")
    U.support=button(f,SIDE+157,202,131,24,"Поддержка",function() mode(U.mode=="support" and "move" or "support") end)
    U.support:SetMotionScriptsWhileDisabled(true)
    addTip(U.support,"Поддержка",function()
        return R.state.scenarioId=="battery" and "Батарея движется на одну клетку и стреляет по прямой навесом через преграды. Оба снаряда наносят по 2 урона."
            or "С третьего хода каждый танк может пройти до 4 клеток и толкнуть первым же прямым попаданием."
    end)
    U.rows={}
    for i=1,3 do U.rows[i]=makeRoster(f,i) end
    U.weaponHead=inscribe(f,SIDE+13,344,274,21,15,paper)
    U.attackModes={}
    for i,key in ipairs({"normal","charged"}) do
        local b=button(f,SIDE+12+(i-1)*142,344,134,21,key=="normal" and "Обычная атака" or "Кристалл",function()
            local mech=selected()
            if not mech or U.playing then return end
            local ok,reason=R.Machines.SetAttackMode(R.state,mech.id,key)
            if ok then mode("attack") else tell(reason,true) end
        end)
        U.attackModes[key]=b; b:Hide()
    end
    U.weapon=inscribe(f,SIDE+13,366,272,43,13,muted); U.weapon:SetJustifyV("TOP")
    U.move=button(f,SIDE+12,411,134,29,"Движение",function()
        if U.mode=="support" and U.supportFrom then selectCrew(U.supportFrom,"move") else mode("move") end
    end)
    U.fire=button(f,SIDE+154,411,134,29,"Орудие",function()
        if U.mode=="support" and U.supportFrom then selectCrew(U.supportFrom,"attack") else mode("attack") end
    end)
    U.fire:SetMotionScriptsWhileDisabled(true)
    addTip(U.fire,"Орудие",function()
        if U.mode=="support" and U.supportFrom then
            local _,description=R.ScenarioMarker(R.state,U.supportFrom)
            return description
        end
        local mech=selected()
        return mech and attackText(R.state,mech) or "Выберите машину в отряде, чтобы посмотреть параметры её орудия."
    end)
    U.undo=button(f,SIDE+12,445,134,29,"Отменить шаг",function()
        if U.mode=="support" and U.supportFrom then
            local history=R.state.undoMoves
            local last=history and history[#history]
            if last and last.supportTo==U.supportFrom then
                run(R.ScenarioUndoSupport,function() selectCrew(last.supportFrom,"move") end)
            end
            return
        end
        local u=selected()
        if u then run(R.UndoMove,function() U.mode="move" end,u.id) end
    end)
    U.repair=button(f,SIDE+154,445,134,29,"Ремонт +1",function()
        local u=selected()
        if u then run(R.Repair,autoSelect,u.id) end
    end)
    U.hint=inscribe(f,SIDE+13,479,272,43,12,muted); U.hint:SetJustifyV("TOP")
    U.action=button(f,SIDE+12,525,276,33,"Завершить ход",endTurn)
    U.progress=rect(U.action,0,30,1,3,brass,"OVERLAY")
    U.progress:Hide()
    addTip(U.action,"Приказ",function()
        if U.playing then return "Сразу показать результат действия." end
        if U.aim then return U.preview end
        if R.state.phase=="deploy" then return "Утвердите позиции всех трёх машин для начала первого хода." end
        return activeGame(R.state) and "Передать ход рою." or "Сгенерировать следующий район."
    end)
    U.reset=button(f,SIDE+12,561,276,24,"Вернуть начало хода",resetTurn)
    U.orderButtons={U.move,U.fire,U.undo,U.repair,U.reset}
    rect(f,16,602,W-32,1,seam,"ARTWORK")
    U.feed=inscribe(f,20,607,W-316,20,12,muted)
    U.feed:SetWordWrap(false)
    U.pauseButtons[#U.pauseButtons+1]=button(f,W-274,605,66,24,"Отряд",function() openWorkshop() end)
    U.pauseButtons[#U.pauseButtons+1]=button(f,W-202,605,79,24,"Книги",openBooks)
    U.pauseButtons[#U.pauseButtons+1]=button(f,W-115,605,92,24,"Журнал",function() openLog() end)
    U.result=buildBattleReport(f)
    buildDialog(f)
    local version=CreateFrame("Frame",nil,f)
    version:SetSize(74,14)
    version:SetPoint("TOPRIGHT",f,"TOPRIGHT",-19,-48)
    version:SetFrameLevel(U.scrim:GetFrameLevel()+1)
    put(inscribe(version,0,0,74,14,10,muted,"RIGHT"),"v"..addonVersion)
    f:SetScript("OnHide",function()
        if R.Books and R.Books.Hide then R.Books.Hide() end
        if U.playing then R.Replay.Finish() end
        R.Audio.StopAll()
        R.Iso.Release(); GameTooltip:Hide(); hideDialog(); f:StopMovingOrSizing()
    end)
    f:SetScript("OnShow",function()
        resizeWindow()
        syncSoundButton()
        syncFastButton()
    end)
    f:RegisterEvent("DISPLAY_SIZE_CHANGED"); f:RegisterEvent("UI_SCALE_CHANGED")
    f:SetScript("OnEvent",function() if f:IsShown() then resizeWindow() end end)
end

SLASH_RIFTWATCH1="/rift"
SLASH_RIFTWATCH2="/riftwatch"
SlashCmdList.RIFTWATCH=function(msg)
    msg=(msg or ""):match("^%s*(.-)%s*$")
    if not U.frame then build() end
    if msg=="" and U.frame:IsShown() then U.frame:Hide(); return end
    if U.playing then return end
    local key=R.CharacterKey()
    if msg=="отряд" or msg=="squad" then
        U.frame:Show(); openWorkshop(); return
    end
    if msg=="books" or msg=="книги" then
        U.frame:Show()
        openBooks()
        return
    end
    if msg=="resume" or msg:match("^resume%s") then
        local slot=tonumber(msg:match("^resume%s+(%d+)$"))
        if slot and R.ResumeLegacyBattle(slot) then
            clearOldTutorial(R.state)
            R.RecordFinishedBattle(R.state)
            autoSelect()
            U.frame:Show()
            refresh()
        elseif DEFAULT_CHAT_FRAME then
            local slots=RiftWatchDB and RiftWatchDB.legacyBattles or {}
            local lines={#slots>0 and "Прежние бои. Команда: /rift resume номер" or "Прежних боёв нет."}
            for i,entry in ipairs(slots) do
                local scenario=R.ScenarioById[entry.mission.scenarioId or "defense"]
                lines[#lines+1]=i..". "..scenario.name.." ("..(entry.owner or "общий бой")..")"
            end
            DEFAULT_CHAT_FRAME:AddMessage(table.concat(lines,"\n"))
        end
        return
    end
    clearOldTutorial(R.state)
    local numeric=msg:match("^(%d+)$") or msg:match("^new%s+(%d+)$")
    U.frame:Show()
    if msg=="" and firstOpen(key) then return end
    if not R.state then
        local n=tonumber(numeric)
        if n and n>=1 and n<=2147483646 then startGame(n,"defense"); return end
        if msg=="?" or msg=="help" then openHelp(); return end
        newMission(numeric)
        return
    else
        if not U.id then autoSelect() end
        refresh()
    end
    if msg=="?" or msg=="help" then openHelp()
    elseif msg=="новая" or msg=="new" or numeric then newMission(numeric,numeric and R.state.scenarioId or nil)
    elseif msg=="log" then openLog()
    elseif msg~="" then tell("Команды: /rift, /rift new, /rift 12345, /rift books, /rift log, /rift help.",true) end
end

fire = function()
    if U.aim and U.mode=="support" then
        run(R.ScenarioSupport,autoSelect,U.aim,U.supportFrom)
        return
    end
    local u = selected()
    if u and U.aim then
        if U.landingOptions and not U.landing then tell("Выберите клетку броска.",true)
        else run(R.Attack,autoSelect,u.id,U.aim,U.landing) end
    end
end

local function aimAt(p,preview)
    if U.aim==p then fire(); return end
    U.aim,U.preview,U.note,U.bad=p,preview,nil,nil
    refresh()
end

local function chooseAttack(s,u,p,quick)
    local options=R.Machines.AttackOptions(s,u.id,p)
    if #options>0 then
        U.aim,U.mode,U.landingOptions=p,"attack",{}
        U.landing,U.preview,U.note,U.bad=nil,nil,nil,nil
        for _,q in ipairs(options) do U.landingOptions[q]=true end
        refresh()
    elseif quick then run(R.Attack,autoSelect,u.id,p)
    else aimAt(p,R.Preview(s,u.id,p)) end
end

clickCell = function(p,which)
    local s,u = R.state,selected()
    if not s or U.playing then return end
    if which=="RightButton" then
        mode("move"); return
    end
    if s.phase=="deploy" then
        local occupant=R.UnitAt(s,p)
        if occupant and occupant.team=="mech" then chooseUnit(occupant.id); return end
        if u then
            run(R.Deploy,function() if nextUnit(s) then autoSelect() end end,u.id,p)
        else tell("Выберите машину в списке отряда.",true) end
        return
    end
    if s.phase~="player" then return end
    local other=R.UnitAt(s,p)
    if U.landingOptions then
        if U.landing==p then fire()
        elseif U.landingOptions[p] then
            U.landing,U.preview,U.note,U.bad=p,R.Preview(s,u.id,U.aim,p),nil,nil
            refresh()
        elseif other and other.team=="mech" then chooseUnit(other.id)
        else tell("Выберите подсвеченную клетку броска.",true) end
        return
    end
    if U.mode=="support" and other and other.team=="mech" then chooseUnit(other.id); return end
    if other and other.team=="enemy" and other.hp>0 then
        if u and U.mode=="move" then
            chooseAttack(s,u,p,true); return
        elseif U.mode=="support" and U.supportFrom and U.supportOrder=="move" then
            run(R.ScenarioSupport,autoSelect,p,U.supportFrom); return
        end
    end
    if (U.mode=="move" or U.mode=="support") and R.ScenarioSupportReady(s,p) and p~=U.supportFrom then
        selectCrew(p,next(R.ScenarioSupportMoves(s,p)) and "move" or "attack"); return
    end
    if U.mode=="support" then
        if not U.options[p] then tell("Выберите подсвеченную клетку или другую машину.",true)
        elseif U.supportFrom and U.supportOrder=="move" then
            run(R.ScenarioMoveSupport,function() selectCrew(p,"attack") end,U.supportFrom,p)
        else aimAt(p,"Выстрел расчёта по "..posName(p)..".") end
        return
    end
    if u and U.mode=="attack" and U.options[p] then
        chooseAttack(s,u,p,false)
        return
    end
    if other and other.team=="mech" then chooseUnit(other.id); return end
    if u and U.mode=="move" and U.options[p] then
        run(R.Move,function() U.mode="attack" end,u.id,p)
    elseif u then tell(U.mode=="attack" and "Цель вне сектора обстрела." or "Клетка недоступна для движения.",true) end
end
