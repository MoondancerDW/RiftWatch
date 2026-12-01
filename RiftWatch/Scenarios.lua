local R = RiftWatch
R.BalanceVersion = 2

function R.UsesOriginalObjectives(s)
    return (s.ratingVersion or 0) >= 3
end

-- All layouts are original. Digits anchor local objects and their routes.
local scenarios = {
    {id="defense", name="На подступах к Лесоречью", turns=4,
     normalOpening=1, normalLeadKinds={"firefly","hornet"}, normalWaves={1,1,2}, heroicFirstWave=1,
     openingHint="Начните с одного силитида. Чтобы спасти дом, попробуйте оттолкнуть жука и сбить линию его атаки.",
     brief="Защитите поселение. Передайте ход, когда свели к минимуму угрозы от роя.",
     summary="В Пороховом порту разгрузили судно из Танариса. В трюме нашли кладку силитидов, а у домов на берегу уже оседает земля.",
     objective="Удержать поселение до конца боя.", maxReward=1},
    {id="specimen", name="Феромоновый след", turns=4, normalWaves={1,2,2},
     brief="Удержите носителя феромона в живых до конца боя.",
     summary="В брюшке тенетника созрел пахучий секрет. Гномьи натуралисты просят живого носителя. При гибели железа лопнет и заденет соседей.",
     objective="Сохранить носителя феромона живым.", maxReward=2,
     startKinds={"scorpion","firefly","hornet"},
     map={"###..~..","..B..~..",".F...B.#",".1..1...","..B.1.B.",".F....B.","....B..#","~~..#..."}},
    {id="convoy", name="Рельсы Стальгорна", turns=3, winter=true,
     brief="Поезд проходит две клетки после атак роя. Первый удар останавливает состав, второй уничтожает груз.",
     summary="Паровоз везёт вагон руды через заснеженный перевал. После атак роя он проходит две клетки. Первый удар остановит состав, второй уничтожит груз.",
     objective="Сохранить поезд. Уцелевший состав со сломанной передачей даёт часть награды.", maxReward=2,
     map={"~..#...B","~..B....","..#..F..","12345678",".B.....B","..B~....","#..~..B.","##.~~..."}},
    {id="beacons", name="Огни над Гномреганом", turns=4, winter=true, normalWaves={1,1,2}, heroicFirstWave=1,
     brief="Ракеты стартуют на втором и четвёртом ходах. Выхлоп поражает четыре соседние клетки.",
     summary="Из шахт Гномрегана готовят к пуску две сигнальные ракеты. На снегу у стволов видны ожоги от сопел. На ходах 2 и 4 струя накроет четыре соседние клетки.",
     objective="Сохранить ракеты до запуска. За каждую запущенную ракету полагается награда.", maxReward=2,
     map={"..#..~~~","....B.~.","B....#..","..1.B...","..F...2.","B..#...B","....B...","~..##..."}},
    {id="reservists", name="Холодный резерв", turns=4, winter=true, normalWaves={1,1,1},
     brief="С третьего хода резервные танки выходят на связь. Сохраните их до конца боя.",
     summary="В заснеженном депо греют котлы двух паровых танков. С третьего хода каждый может пройти четыре клетки и оттолкнуть цель выстрелом.",
     objective="Сохранить оба резервных танка.", maxReward=2,
     map={"...##.B.","..B.....","~..#....","~.1.B.#.","....B.2.","..B.....",".#...B..","....~..~"}},
    {id="skyfire", name="Крылья над Лок Моданом", turns=4, normalWaves={1,1,2}, heroicFirstWave=1,
     brief="До атак роя гиролёты уничтожают цели в отмеченной зоне.",
     summary="Звено гиролётов огибает озеро Лок и заходит на цель со стороны Телсамара. Пилоты отметили крестом место залпа. Вытолкните туда силитида.",
     objective="Удержать поселение, учитывая зоны авианалёта.", maxReward=1,
     map={"....B..#",".~.....#",".~....B.","B.......","....B...","...B...#","..B..F..","##.....~"}},
    {id="battery", name="Опытная батарея", turns=4,
     brief="Батарея перемещается на одну клетку и поражает две клетки подряд навесным залпом.",
     summary="У выработки гномы испытывают бронзовую мортиру. Её можно передвинуть на одну клетку. Залп навесом поражает две клетки подряд.",
     objective="Сберечь опытную батарею до конца боя.", maxReward=2,
     map={"...B...#","...F....","...#..B.","..B....#","~...1...",".~.B..B.","..#..F..",".....#.."}},
    {id="mines", name="Сапёры Дун Морога", turns=4, winter=true, openingEnemies=4, waves={3,3},
     normalOpening=3, normalWaves={2,2,2},
     brief="Взрывные руны уничтожают остановившихся на них.",
     summary="У заснеженной штольни в Дун Мороге сапёры оставили восемь взрывных рун. Их медные зубцы видны над снегом. Руна уничтожает того, кто остановится на ней.",
     objective="Удержать поселение. Взрывные руны можно использовать против роя.", maxReward=1,
     map={"..~..B..","..~.....","B.......","...B....","....#.B.",".B......","...#..B.","..##...."}},
    {id="sluice", name="Шлюзы старой штольни", turns=4, normalWaves={1,1,2}, heroicFirstWave=1,
     brief="У обеих секций плотины общая прочность 2. Прорыв затапливает 14 клеток русла.",
     summary="Шахтёры отвели воду от выработок. Теперь под сухим водоводом роют силитиды. Пробейте плотину, и по двум отмеченным рядам хлынет вода.",
     objective="Разрушить плотину с общей прочностью 2. Попадание в любую секцию повреждает всё сооружение.", maxReward=1,
     map={"~~12#..B","~..#..B.",".B...F.#","#....B..","~B..#...","..F....B",".....B.#",".~..##.."}},
    {id="tide", name="Разбитая плотина", turns=3, waves={3,3},
     brief="Перед атаками роя вода затапливает очередную полосу. Кварталы прикрывают клетки за собой.",
     summary="Рой разбил дворфийскую плотину у лесопилки. Вода затапливает Болотину, захватывая за ход одну полосу. За каменными кварталами течение слабеет.",
     objective="Удержать поселение до конца прилива.", maxReward=1,
     map={"~~....#.","~..#..B.","~B......","~...B..#","~.#...B.","~.B.....","~....#B.","~~...###"}},
    {id="finale", name="Последний рубеж", turns=4, maxReward=2, requiresVictories=true,
     brief="Прядильщица бьёт по двум клеткам подряд. Удержите ратушу и уничтожьте босса до конца боя.",
     summary="Прядильщица разлома вышла из подкопа у ратуши. Под прикрытием роя она бьёт острыми лапами по двум клеткам подряд.",
     objective="Уничтожить Прядильщицу разлома и сохранить ратушу до конца боя.",
     openingEnemies=2, layouts={
        {"~~....#.","~..2...B","~..F..#.","....B...","..B...F.","....1.B.","...#....","##...~.."},
        {"..##..~.","B....2~.","..F..#..","...B..B.","....F...","..B1....","..~..B..",".~~...##"},
        {"~~~.....","~.2....#","....#..B","..B.F...","~....1B.","~.B...F.","....B..#","##..~..."},
     }},
}
R.Scenarios, R.ScenarioById = scenarios, {}
for _,spec in ipairs(scenarios) do R.ScenarioById[spec.id]=spec end

function R.ScenarioLayout(id,seed)
    local spec=R.ScenarioById[id or "defense"]
    if not spec then return end
    local variant = spec.layouts and 1+math.floor((seed-1)/2)%#spec.layouts
    local rows = variant and spec.layouts[variant] or spec.map
    if not rows then return end
    local reflected=seed%2==0
    local out={id="rw_"..id..(variant and ("_"..variant) or ""),rows={},reserved={},points={},startKinds=spec.startKinds}
    local mineChoices={}
    for y,row in ipairs(rows) do
        if reflected then row=row:reverse() end
        local cells={}
        for x=1,8 do
            local symbol=row:sub(x,x)
            local group=tonumber(symbol)
            local p=x+(y-1)*8
            if group then
                out.points[group]=out.points[group] or {}
                table.insert(out.points[group],p)
                out.reserved[p]=true
                symbol="."
            elseif id=="mines" and x>=2 and x<=7 and y>=2 and y<=7 and
                (symbol=="." or symbol=="F" or symbol=="S") then
                mineChoices[#mineChoices+1]=p
            end
            cells[x]=symbol
        end
        out.rows[y]=table.concat(cells)
    end
    if id=="mines" then
        local rng={rng=seed}
        out.points[1]={}
        for i=1,math.min(8,#mineChoices) do
            local p=table.remove(mineChoices,R.Roll(rng,#mineChoices))
            out.points[1][i],out.reserved[p]=p,true
        end
    end
    return out
end

local propNames={convoy="Рудная вагонетка",engine="Рудный паровоз",wagon="Гружёный вагон",beacon="Сигнальная ракета",guard="Резервный танк",
    gun="Опытная мортира",dam="Каменная заслонка",hall="Ратуша"}
local propIcons={convoy="convoy",beacon="beacon",guard="turret",gun="turret",dam="dam",hall="hall"}

local function object(z,pos,kind,hp)
    z.props[pos]={kind=kind,hp=hp,maxHp=hp}
end

function R.ScenarioSetup(s)
    local id=s.scenarioId or "defense"
    s.winter=R.ScenarioById[id].winter
    local layout=s.scenarioLayout or R.ScenarioLayout(id,s.seed)
    local z={props={},sites={},hazards={},groups=layout and layout.points or {},
        progress=0,shots=0,lastSupport={}}
    s.scenario=z
    s.scenarioLayout=nil
    local g=z.groups
    if id=="specimen" then
        z.specimenId=4
        local unit=s.units[z.specimenId]
        unit.hp,unit.maxHp=4,4
        if not R.UsesOriginalObjectives(s) then
            for _,p in ipairs(g[1]) do z.sites[p]="specimen" end
        end
    elseif id=="convoy" then
        z.route={}
        for i,group in ipairs(g) do
            z.route[i]=group[1]
            z.sites[group[1]]="rail"
        end
        z.wagon,z.cart=z.route[1],z.route[2]
        z.trainDirection=R.Direction(z.wagon,z.cart)
        object(z,z.cart,"engine",2)
        object(z,z.wagon,"wagon",2)
    elseif id=="sluice" then
        local a,b=g[1][1],g[2][1]
        z.damLeft,z.damRight=math.min(a,b),math.max(a,b)
        z.damHP=2
        for _,p in ipairs({z.damLeft,z.damRight}) do
            object(z,p,"dam",z.damHP)
            s.terrain[p]="water"
        end
        g[3]={}
        for row=1,7 do
            for _,p in ipairs({z.damLeft+row*8,z.damRight+row*8}) do
                if p<=64 then
                    g[3][#g[3]+1]=p
                    z.sites[p]="channel"
                end
            end
        end
    elseif id=="beacons" or id=="reservists" then
        local kind=id=="beacons" and "beacon" or "guard"
        for i=1,2 do object(z,g[i][1],kind,id=="beacons" and 2 or 1) end
    elseif id=="battery" then
        object(z,g[1][1],"gun",2)
    elseif id=="mines" then
        for _,p in ipairs(g[1]) do z.sites[p]="mine" end
    elseif id=="finale" then
        R.BossSetup(s)
    elseif id=="tide" then
        z.tideEast=s.seed%2==0
    end
end

function R.ScenarioSolid(s,p)
    return s.scenario and s.scenario.props[p]~=nil or false
end

function R.ScenarioTarget(s,p)
    local prop=s.scenario and s.scenario.props[p]
    return prop~=nil and prop.kind~="dam"
end

local function countProps(z)
    local count=0
    for _ in pairs(z.props) do count=count+1 end
    return count
end

local function flood(s,p)
    if s.terrain[p]=="water" or s.terrain[p]=="building" then return end
    s.terrain[p],s.fire[p],s.smoke[p],s.ice[p]="water",nil,nil,nil
    if s.mountains then s.mountains[p]=nil end
    if s.queued[p] then
        s.queued[p]=nil
        if s.queuedElites then s.queuedElites[p]=nil end
        for i=#s.spawns,1,-1 do if s.spawns[i]==p then table.remove(s.spawns,i) end end
    end
    if s.pod and s.pod.status=="field" and s.pod.pos==p then s.pod.status="destroyed" end
    local unit=R.UnitAt(s,p)
    if unit then R.Land(s,unit,nil,true) end
    return true
end

function R.ScenarioHit(s,p,amount)
    local z=s.scenario
    local prop=z and z.props[p]
    if not prop or amount<=0 then return false end
    if prop.kind=="hall" then return R.BossHallHit(s,p,prop,amount) end
    if prop.kind=="dam" and z.damHP then
        z.damHP=math.max(0,z.damHP-amount)
        z.progress=2-z.damHP
        if z.damHP>0 then
            z.props[z.damLeft].hp,z.props[z.damRight].hp=z.damHP,z.damHP
            R.Log(s,"Трещина прошла через обе секции плотины. Осталась 1 прочность.")
            if R.Record then R.Record(s,{kind="damCrack",pos=p}) end
        else
            z.props[z.damLeft],z.props[z.damRight]=nil,nil
            local channel=z.groups[3]
            if R.ObjectiveAreaClear(s,channel) then R.ObjectiveRecord(s,"sluice") end
            if R.Record then R.Record(s,{kind="damCollapse",pos=p,left=z.damLeft,right=z.damRight}) end
            for i=1,#channel,2 do
                local flooded={}
                for j=i,math.min(i+1,#channel) do
                    local q=channel[j]
                    z.sites[q]=nil
                    if flood(s,q) then flooded[#flooded+1]=q end
                end
                if #flooded>0 and R.Record then R.Record(s,{kind="damFlood",pos=flooded[1],targets=flooded}) end
            end
            R.Log(s,"Водовод открыт. Плотина рухнула, вода затопила русло.")
        end
        return true,true
    end
    if prop.kind=="engine" or prop.kind=="wagon" then
        if z.stopped then
            z.props[z.cart],z.props[z.wagon]=nil,nil
            R.Log(s,"Состав разрушен. Рудный груз потерян.")
        else
            z.stopped=true
            z.props[z.cart].hp,z.props[z.wagon].hp=1,1
            R.Log(s,"Передача паровоза разбита. Защищайте остановленный состав.")
        end
        return true
    end
    if prop.kind=="convoy" and not z.stopped and prop.hp>1 then
        z.stopped,prop.hp=true,1
        R.Log(s,"Ось вагонетки сломана. Защитите руду на месте.")
        return true
    end
    prop.hp=math.max(0,prop.hp-amount)
    if prop.hp>0 then
        R.Log(s,propNames[prop.kind].." под ударом. Прочность "..prop.hp.."/"..prop.maxHp..".")
    else
        z.props[p]=nil
        if prop.kind=="guard" or prop.kind=="gun" then
            if z.lastSupport then z.lastSupport[p]=nil end
            for _,enemy in ipairs(s.units) do if enemy.webPos==p then enemy.webPos=nil end end
        end
        R.Log(s,"Объект разрушен — "..propNames[prop.kind]..".")
        if prop.kind=="dam" then
            z.progress=z.progress+1
            if z.progress==2 then
                if R.ObjectiveAreaClear(s,z.groups[3]) then R.ObjectiveRecord(s,"sluice") end
                for _,valve in ipairs({z.groups[1][1],z.groups[2][1]}) do flood(s,valve) end
                for _,q in ipairs(z.groups[3]) do flood(s,q); z.sites[q]=nil end
                R.Log(s,"Водовод открыт. Русло затоплено.")
            end
        end
    end
    return true
end

function R.ScenarioLand(s,u)
    local z=s.scenario
    if not z or u.hp<=0 or u.removed then return end
    local site=z.sites[u.pos]
    if site=="mine" then
        z.sites[u.pos]=nil
        if u.team=="enemy" then z.progress=z.progress+1 end
        if u.team=="mech" then R.ObjectiveRecord(s,"mechMine") end
        R.Log(s,"Под опорой вспыхнула взрывная руна.")
        R.DamageUnit(s,u,u.hp)
        if R.Record then R.Record(s,{kind="impact",id=u.id,pos=u.pos,style="rune"}) end
    elseif site=="specimen" and u.id==z.specimenId and z.progress==0 then
        z.progress=1
        R.Log(s,"Натуралисты сняли пробу феромона с янтарной метки.")
    end
end

function R.ScenarioDeath(s,u)
    local z=s.scenario
    if not z or u.id~=z.specimenId or z.specimenDetonated or not u.pos then return end
    z.specimenDetonated=true
    R.Log(s,"Лопнула феромоновая железа. Кислота задела соседние клетки.")
    for direction=1,4 do
        local p=R.Step(u.pos,direction)
        if p then R.Hit(s,p,1,nil,nil,"acid") end
    end
end

local function planAirstrike(s)
    local options={}
    for y=2,7 do
        for x=2,7 do
            local center=(y-1)*8+x
            local cells={center}
            for direction=1,4 do cells[#cells+1]=R.Step(center,direction) end
            local clear=true
            for _,p in ipairs(cells) do
                if s.terrain[p]=="building" or (s.pod and s.pod.status=="field" and s.pod.pos==p) then
                    clear=false
                    break
                end
            end
            if clear then options[#options+1]=cells end
        end
    end
    if #options>0 then
        for _,p in ipairs(options[R.Roll(s,#options)]) do s.scenario.hazards[p]="strike" end
    end
end

local function tideThreatens(s,p)
    local east=s.scenario.tideEast
    local coast=east and 8 or 1
    local x=(p-1)%8+1
    if math.abs(x-coast)~=s.turn or s.terrain[p]=="water" then return false end
    local row=p-x
    for column=coast,x,east and -1 or 1 do
        if s.terrain[row+column]=="building" then return false end
    end
    return true
end

local function markTide(s)
    local z=s.scenario
    if z.tideEast==nil then
        -- A battle already on disk keeps its marked channels.
        for _,p in ipairs(z.groups[s.turn] or {}) do z.hazards[p]="water" end
        return
    end
    for p=1,64 do
        if tideThreatens(s,p) then z.hazards[p]="water" end
    end
end

local function rocketStatus(s,p)
    local z=s.scenario
    if z.launchBaffles and s.terrain[p]=="building" then return false end
    for i=1,2 do
        local launch=z.groups[i][1]
        if z.props[launch] and (i*2)==s.turn and R.Distance(launch,p)==1 then return true end
    end
    return false
end

function R.ScenarioStartTurn(s)
    local z,id=s.scenario,s.scenarioId
    if not z then return end
    z.hazards={}
    if id=="skyfire" then
        planAirstrike(s)
    elseif id=="tide" then
        markTide(s)
        z.tidePlanned=true
    elseif id=="beacons" then
        for p=1,64 do if rocketStatus(s,p) then z.hazards[p]="exhaust" end end
    elseif id=="reservists" and s.turn==3 then
        R.Log(s,"Котлы разогреты. Уцелевшие резервисты готовы стрелять.")
    end
end

function R.ScenarioMigrate(s)
    local id=s.scenarioId
    s.winter=R.ScenarioById[id or "defense"].winter
    local function adapt(z)
        if not z then return end
        if id=="convoy" then
            local cart=z.props[z.cart]
            if cart and cart.hp==1 then z.stopped=true end
        elseif id=="beacons" then
            -- The older launch site put a home beside one nozzle. A baffle
            -- shields that home, so resuming cannot force a civilian loss.
            z.launchBaffles=true
            if s.phase=="player" then
                for i=1,2 do
                    local launch=z.groups[i][1]
                    if i*2==s.turn and z.props[launch] then
                        for direction=1,4 do
                            local p=R.Step(launch,direction)
                            if p and s.terrain[p]~="building" then z.hazards[p]="exhaust" end
                        end
                    end
                end
            end
        end
    end
    adapt(s.scenario)
    for _,undo in ipairs(s.undoMoves or {}) do adapt(undo.scenario) end
end

function R.ScenarioBlocksSpawn(s,p)
    local z=s.scenario
    local hazard=z and z.hazards[p]
    return hazard=="strike" or hazard=="water"
end

-- Keep the short, single-car route in saved battles created by older releases.
local function hasEscort(s,p)
    for _,unit in ipairs(s.units) do
        if unit.team=="mech" and unit.hp>0 and unit.pos and not unit.removed and R.Distance(unit.pos,p)<=2 then
            return true
        end
    end
    return false
end

local function advanceLegacyCart(s)
    local z=s.scenario
    local cart=z.cart and z.props[z.cart]
    if not cart or z.stopped or cart.hp<=1 then return end
    local dest=z.route[z.progress+2]
    if not dest then return end
    local occupant=R.UnitAt(s,dest)
    if occupant then
        R.Log(s,"Столкновение на рельсах.")
        R.Hit(s,dest,math.max(1,occupant.hp))
        R.ScenarioHit(s,z.cart,1)
        return
    end
    if hasEscort(s,z.cart) then R.ObjectiveRecord(s,"escort") end
    z.props[z.cart]=nil
    z.cart=dest
    z.props[dest]=cart
    z.progress=z.progress+1
    local total=#z.route-1
    R.Log(s,"Вагонетка прошла перегон "..z.progress.." из "..total..".")
    if z.progress==total then
        z.props[dest]=nil
        R.Log(s,"Руда доставлена к подъёмнику Стальгорна.")
    end
end

function R.ScenarioTrainPath(s)
    local z=s.scenario
    if not z or not z.trainDirection or z.stopped or z.delivered then return {} end
    return {z.route[z.progress+3],z.route[z.progress+4]}
end

local function blast(s,p,sharedImpact,style)
    local unit=R.UnitAt(s,p)
    local prop=s.scenario.props[p]
    local amount=math.max(2,unit and unit.hp or 0,prop and prop.hp or 0)
    if s.terrain[p]=="mountain" then s.mountains[p]=1 end
    R.Hit(s,p,amount,nil,sharedImpact,style)
    return unit and unit.team=="enemy" and unit.hp<=0
end

local function launchRocket(s)
    local z=s.scenario
    if s.turn~=2 and s.turn~=4 then return end
    local pos=z.groups[s.turn/2][1]
    if not z.props[pos] then return end
    R.Log(s,"Двигатель сигнальной ракеты запущен.")
    if R.Record then R.Record(s,{kind="ignition",pos=pos}) end
    local targets={}
    for dir=1,4 do
        local p=R.Step(pos,dir)
        if p and not (z.launchBaffles and s.terrain[p]=="building") then
            targets[#targets+1]=p
        end
    end
    if R.ObjectiveAreaClear(s,targets) then R.ObjectiveRecord(s,"launch") end
    for _,p in ipairs(targets) do blast(s,p,true) end
    if R.Record then R.Record(s,{kind="exhaust",pos=pos,targets=targets}) end
    z.props[pos],z.sites[pos],z.hazards=nil,"silo",{}
    z.progress=z.progress+1
    R.Log(s,"Сигнальная ракета взлетела. Сопла обдали соседние клетки огнём.")
    if R.Record then R.Record(s,{kind="liftoff",pos=pos}) end
end

function R.ScenarioAfterStrikes(s)
    local z=s.scenario
    if s.scenarioId=="beacons" then launchRocket(s); return end
    local path=R.ScenarioTrainPath(s)
    local escorted=#path>0 and hasEscort(s,z.cart)
    for step,dest in ipairs(path) do
        local head,tail=z.cart,z.wagon
        local occupant=R.UnitAt(s,dest)
        if occupant then
            R.Log(s,"Столкновение на рельсах.")
            R.Hit(s,dest,math.max(1,occupant.hp))
            R.ScenarioHit(s,head,1)
            if R.Record then R.Record(s,{kind="impact",pos=head,style="railStop"}) end
            return
        end
        local engine,wagon=z.props[head],z.props[tail]
        z.props[tail],z.props[head],z.props[dest]=nil,wagon,engine
        z.cart,z.wagon=dest,head
        z.progress=z.progress+1
        if escorted and step==#path then R.ObjectiveRecord(s,"escort") end
        if s.pod and s.pod.status=="field" and s.pod.pos==dest then
            s.pod.status="destroyed"
            R.Log(s,"Колёса состава разбили кристалл.")
        end
        if dest==z.route[#z.route] then
            z.delivered=true
            R.Log(s,"Паровоз прибыл к перевалу. Вагон руды доставлен.")
        end
        if R.Record then
            R.Record(s,{kind="train",from=head,to=dest,trailerFrom=tail,trailerTo=head,
                direction=z.trainDirection,arrived=z.delivered})
        end
    end
end

function R.ScenarioBeforeStrikes(s)
    local z,id=s.scenario,s.scenarioId
    if not z then return end
    if id=="convoy" and not z.trainDirection then
        advanceLegacyCart(s)
    elseif id=="skyfire" or id=="tide" then
        z.tidePlanned=nil
        if id=="tide" and z.tideEast~=nil then
            z.hazards={}
            markTide(s)
        end
        local area={}
        for p in pairs(z.hazards) do area[#area+1]=p end
        if #area>0 and R.ObjectiveAreaClear(s,area) then
            R.ObjectiveRecord(s,id=="skyfire" and "air" or "tide")
        end
        for p=1,64 do
            local event=z.hazards[p]
            if event=="strike" then
                if blast(s,p,false,"airstrike") then z.progress=z.progress+1 end
            elseif event=="water" then
                flood(s,p)
                if R.Record then R.Record(s,{kind="impact",pos=p,style="water"}) end
            end
            if s.phase=="lost" then break end
        end
        z.hazards={}
    end
end

function R.ScenarioSupportProp(s,p)
    local prop=s.scenario and s.scenario.props and s.scenario.props[p]
    if prop and (prop.kind=="guard" or prop.kind=="gun") then return prop end
end

local function normalizeSupport(scenario)
    for _,prop in pairs(scenario and scenario.props or {}) do
        if prop.kind=="guard" or prop.kind=="gun" then
            local maxHp=prop.kind=="gun" and 2 or 1
            if prop.maxHp~=maxHp then
                local oldMax=prop.maxHp or maxHp
                prop.hp=math.max(1,math.min(maxHp,maxHp-oldMax+(prop.hp or oldMax)))
                prop.maxHp=maxHp
            end
        end
    end
end

function R.ScenarioNormalizeSupport(s)
    if not s then return end
    normalizeSupport(s.scenario)
    for _,entry in ipairs(s.undoMoves or {}) do normalizeSupport(entry.scenario) end
end

function R.ScenarioSupportReady(s,p)
    local prop=R.ScenarioSupportProp(s,p)
    return prop and s.phase=="player" and (not s.scenario.lastSupport or s.scenario.lastSupport[p]~=s.turn)
        and (prop.kind=="gun" or s.turn>=3)
end

function R.ScenarioSupportMoves(s,p,parents)
    if not R.ScenarioSupportReady(s,p) then return {} end
    local prop=s.scenario.props[p]
    if prop.movedTurn==s.turn or R.ScenarioSupportWebbed(s,p) then return {} end
    return R.Reachable(s,{team="support",pos=p,move=prop.kind=="gun" and 1 or 4,hp=prop.hp},parents)
end

function R.ScenarioSupportWebbed(s,p)
    for _,enemy in ipairs(s.units) do
        if enemy.hp>0 and enemy.webPos==p and R.Threats(s,enemy)[1]==p then return true end
    end
    return false
end

local function shiftSupport(s,p,to,prop)
    local z=s.scenario
    z.props[p],z.props[to]=nil,prop
    if z.lastSupport then z.lastSupport[to],z.lastSupport[p]=z.lastSupport[p],nil end
    for _,enemy in ipairs(s.units) do if enemy.webPos==p then enemy.webPos=nil end end
end

local function supportLand(s,p,prop)
    local land=s.terrain[p]
    if land=="water" or land=="chasm" then
        R.ScenarioHit(s,p,prop.hp)
    elseif s.smoke[p] then prop.burning=nil
    elseif prop.burning and land=="forest" then s.fire[p],s.terrain[p]=true,"ground"
    elseif s.fire[p] then prop.burning=true end
end

function R.ScenarioMoveSupport(s,from,to)
    local parents={}
    if not R.ScenarioSupportMoves(s,from,parents)[to] then return false,"Эта клетка недоступна расчёту." end
    local prop=s.scenario.props[from]
    s.undoMoves=s.undoMoves or {}
    s.undoMoves[#s.undoMoves+1]={supportFrom=from,supportTo=to,moved=prop.movedTurn,burning=prop.burning,
        terrain=s.terrain[to],fire=s.fire[to],log={unpack(s.log)}}
    shiftSupport(s,from,to,prop)
    prop.movedTurn=s.turn
    R.Log(s,propNames[prop.kind].." меняет позицию.")
    R.RecordMove(s,{team="support",kind=prop.kind,pos=to},from,parents)
    supportLand(s,to,prop)
    return true
end

function R.ScenarioUndoSupport(s)
    local history=s.undoMoves
    local last=history and history[#history]
    if s.phase~="player" or not last or not last.supportFrom then return false,"Нет хода расчёта для отмены." end
    local prop=R.ScenarioSupportProp(s,last.supportTo)
    if not prop then return false,"Расчёт уже недоступен." end
    shiftSupport(s,last.supportTo,last.supportFrom,prop)
    prop.movedTurn,prop.burning=last.moved,last.burning
    s.terrain[last.supportTo],s.fire[last.supportTo],s.log=last.terrain,last.fire,last.log
    history[#history]=nil
    return true
end

function R.ScenarioPushSupport(s,p,dir)
    local prop=R.ScenarioSupportProp(s,p)
    local dest=R.Step(p,dir)
    if not prop or not dest then return false end
    if R.UnitAt(s,dest) or R.ScenarioSolid(s,dest) or s.terrain[dest]=="building" or s.terrain[dest]=="mountain" then
        R.ScenarioHit(s,p,1)
        R.BumpDamage(s,dest)
        if R.Record and not s.previewLines then R.Record(s,{kind="collision",pos=dest,from=p,crew=prop.kind}) end
    else
        shiftSupport(s,p,dest,prop)
        if R.Record and not s.previewLines then R.Record(s,{kind="supportMove",from=p,to=dest,crew=prop.kind,pushed=true}) end
        supportLand(s,dest,prop)
    end
    return true
end

function R.ScenarioSupportFire(s)
    for p=1,64 do
        local prop=R.ScenarioSupportProp(s,p)
        if prop and prop.burning then
            R.ScenarioHit(s,p,1)
            if R.Record then R.Record(s,{kind="impact",pos=p,style="fireTick"}) end
        end
    end
end

local function canAim(s,from,p)
    if type(p)~="number" or p%1~=0 or p<1 or p>64 or not R.ScenarioSupportReady(s,from) or s.smoke[from] then return end
    local dir=R.Direction(from,p)
    if not dir then return end
    if s.scenario.props[from].kind=="gun" then
        if R.Distance(from,p)>=2 then return 2 end
    elseif R.ShotEnd(s,from,dir)==p then return 0 end
end

local function supportSource(s,p,source)
    if source then return source,canAim(s,source,p) end
    local unit=R.UnitAt(s,p)
    if not unit or unit.team~="enemy" or unit.hp<=0 then return end
    for q=1,64 do
        local damage=canAim(s,q,p)
        if damage then return q,damage end
    end
end

function R.ScenarioSupportFootprint(s,p,source)
    local from,damage=supportSource(s,p,source)
    if not damage then return {} end
    local targets={p}
    if damage==2 then targets[2]=R.Step(p,R.Direction(from,p)) end
    return targets
end

function R.ScenarioSupportTargets(s,source)
    local targets={}
    if s.scenarioId=="battery" or s.scenarioId=="reservists" then
        for p=1,64 do
            local _,damage=supportSource(s,p,source)
            if damage then targets[p]=true end
        end
    end
    return targets
end

function R.ScenarioCanSupport(s)
    for p in pairs(s.scenario and s.scenario.props or {}) do
        if R.ScenarioSupportReady(s,p) then return true end
    end
    return false
end

function R.ScenarioSupport(s,p,source)
    local q,damage=supportSource(s,p,source)
    if not damage then return false,"Выберите клетку в секторе огня расчёта." end
    local before,kind=R.ObjectiveSnapshot(s),s.scenario.props[q].kind
    local targets=R.ScenarioSupportFootprint(s,p,q)
    s.undoMoves=nil
    s.scenario.lastSupport=s.scenario.lastSupport or {}
    s.scenario.lastSupport[q]=s.turn
    s.scenario.shots=s.scenario.shots+1
    R.Log(s,propNames[s.scenario.props[q].kind].." открывает огонь.")
    for _,target in ipairs(targets) do
        if R.Record then R.Record(s,{kind="strike",from=q,to=target,style=damage==2 and "artillery" or "cannon",crew=kind}) end
        if damage==0 then R.Push(s,target,R.Direction(q,target)) else R.Hit(s,target,damage,nil,nil,nil,true) end
        if s.phase=="lost" then break end
    end
    R.ObjectiveAction(s,before,nil,kind)
    return true
end

local function alive(s,id)
    local u=id and s.units[id]
    return u and u.hp>0 and not u.removed
end

local function progress(s)
    local z,id=s.scenario,s.scenarioId
    local original=R.UsesOriginalObjectives(s)
    if not z or not id or id=="defense" then
        if original then return "",0 end
        return "Перекрытые выходы: "..(s.blocked or 0).." / 3",(s.blocked or 0)>=3 and 1 or 0
    elseif id=="specimen" then
        local living=alive(s,z.specimenId)
        if original then return living and "Носитель жив" or "Носитель погиб",living and 1 or 0 end
        local scan=z.progress>0
        return (living and "Носитель жив" or "Носитель погиб").." · проба "..(scan and "взята" or "не взята"),
            living and (scan and 2 or 1) or 0
    elseif id=="convoy" then
        local cart=z.props[z.cart]
        if z.trainDirection then
            local status=z.delivered and "груз доставлен" or (not cart and "груз потерян" or
                (z.stopped and "поезд остановлен" or "поезд в пути"))
            if original then return status,cart and (z.stopped and 1 or 2) or 0 end
            return "Путь: "..z.progress.." / 6 клеток · "..status,z.delivered and 2 or (cart and 1 or 0)
        end
        local total=#z.route-1
        local status=z.progress==total and "руда доставлена" or (cart and (cart.hp==1 and "ось сломана" or "в пути") or "груз потерян")
        return "Перегоны: "..z.progress.." / "..total.." · "..status,
            z.progress==total and 2 or (cart and 1 or 0)
    elseif id=="beacons" then
        local statuses={}
        for i=1,2 do
            local p=z.groups[i][1]
            if z.props[p] then
                local turns=i*2-s.turn
                statuses[#statuses+1]=i..(turns>0 and (" — осталось "..turns) or " — старт сейчас")
            end
        end
        local countdown=#statuses>0 and (" · "..table.concat(statuses,", ")) or ""
        return "Ракеты: "..z.progress.." / 2"..countdown,z.progress
    elseif id=="reservists" then
        local n=countProps(z)
        return "Уцелевшие танки: "..n.." / 2"..(s.turn<3 and " · котлы греются" or " · готовы к бою"),n
    elseif id=="skyfire" then
        if original then return "Гиролёты наносят удар до атак роя.",0 end
        return "Силитиды под авиазалпом: "..z.progress.." / 1",z.progress>=1 and 1 or 0
    elseif id=="battery" then
        local n=countProps(z)
        if original then return n>0 and "Мортира цела" or "Мортира разбита",n end
        return (n>0 and "Мортира цела" or "Мортира разбита").." · залпы "..z.shots.." / 2",
            n+(z.shots>=2 and 1 or 0)
    elseif id=="mines" then
        if original then return "Взрывные руны срабатывают один раз.",0 end
        return "Силитиды на рунах: "..z.progress.." / 2",z.progress>=2 and 1 or 0
    elseif id=="sluice" then
        if z.damHP then
            if z.damHP==0 then return "Плотина разрушена. Русло затоплено.",1 end
            return "Плотина "..z.damHP.."/2. Русло сухое.",0
        end
        return "Разбитые заслонки: "..z.progress.." / 2",z.progress
    elseif id=="finale" then
        if original then
            local hall=z.props[z.hallPos]
            local boss=s.units[z.bossId]
            local label=R.BossObjectives(s)
            return label,(hall and hall.hp==hall.maxHp and 1 or 0)+(boss.hp==0 and 1 or 0)
        end
        return R.BossObjectives(s)
    elseif id=="tide" then
        if original then return "Прилив затопляет отмеченную полосу до атак роя.",0 end
        return "Потери среди жителей: "..(s.losses or 0).." / 1",(s.losses or 0)<=1 and 1 or 0
    end
    return "",0
end

function R.ScenarioLabel(s)
    if (s.phase=="won" or s.phase=="lost") and s.scenario and s.scenario.finalLabel then
        return s.scenario.finalLabel
    end
    local label=progress(s)
    return label
end

local currentRewards = {
    defense=0, specimen=1, convoy=2, beacons=2, reservists=2, skyfire=0,
    battery=1, mines=0, sluice=1, tide=0, finale=2,
}

local function rewardLimit(s)
    local id=s.scenarioId or "defense"
    if R.UsesOriginalObjectives(s) then return currentRewards[id] end
    local maxReward=R.ScenarioById[id].maxReward
    if s.scenarioId=="sluice" and s.scenario and not s.scenario.damHP then maxReward=2 end
    return maxReward
end

function R.ScenarioObjectiveValue(s)
    local _,reward=progress(s)
    -- A victory settles the reward before surviving enemies leave the board.
    if s.phase=="won" and s.reputation then reward=s.reputation end
    return reward,rewardLimit(s)
end

function R.ScenarioFinish(s,survived)
    local label,reward=progress(s)
    if s.scenario then s.scenario.finalLabel=label end
    s.scenarioSuccess=survived and reward>=rewardLimit(s) or false
    return survived and reward or 0
end

local marks={
    silo={"Пустая пусковая шахта","Отсюда взлетела сигнальная ракета.","silo"},
    rail={"Узкоколейка","Паровоз таранит препятствие и останавливается. Рельсы продолжаются до станции на краю поля.","rail"},
    channel={"Сухой водовод","После прорыва плотины эта клетка станет водой. Наземный силитид утонет, а его подкоп исчезнет.","water"},
    mine={"Взрывная руна","Первый, кто остановится здесь, будет уничтожен. Руны расходуются по одной.","mine"},
    specimen={"Янтарная метка","Заведите сюда живого носителя и сохраните ему жизнь до конца боя.","specimen"},
    strike={"Зона авиазалпа","Гиролёты уничтожат машины и силитидов под отмеченным крестом перед атаками роя.","strike"},
    exhaust={"Струя из сопла","При запуске ракеты стоящая здесь машина или силитид погибнет.","strike"},
    water={"Фронт прилива","Перед атаками роя клетка уйдёт под воду. Тяжёлые и летающие переживут волну.","water"},
    hallRuins={"Руины ратуши","Без ратуши оборона пала.","hallRuins"},
}
local propInfo={
    convoy="Освободите путь. Одно попадание ломает ось, второе уничтожает груз.",
    guard="Прочность 1. С третьего хода проходит до 4 клеток. Прямой выстрел отталкивает первого бойца. Урон возникает при столкновении.",
    gun="Прочность 2. Ход 1. Стреляет по прямой навесом на 2–7 клеток. Наносит по 2 урона выбранной клетке и следующей за ней.",
    dam="Разбейте обе заслонки, чтобы затопить сухой водовод.",
    hall="Сохраните ратушу до конца боя. Удары могут быть отражены защитой зданий.",
}

function R.ScenarioMarker(s,p)
    local z=s.scenario
    if not z or not p then return end
    local prop=z.props[p]
    if prop then
        if prop.kind=="dam" and z.damHP then
            return "Плотина "..z.damHP.."/2","Две секции с общей прочностью. Пробой любой секции затопит отмеченный водовод.",
                p==z.damLeft and "damLeft" or "damRight"
        end
        if prop.kind=="engine" or prop.kind=="wagon" then
            local marker=(prop.kind=="engine" and "train" or "wagon")..(z.trainDirection==2 and "East" or "West")
            local info=z.stopped and "Передача сломана. Ещё одно попадание в любую часть уничтожит состав." or
                "Паровоз и вагон имеют общую прочность. После атак роя поезд пройдёт две клетки."
            return propNames[prop.kind].." "..prop.hp.."/"..prop.maxHp,info,marker
        end
        local info=propInfo[prop.kind]
        if prop.kind=="beacon" then
            local turn=p==z.groups[1][1] and 2 or 4
            info="Запуск в конце хода "..turn..". Отведите машины от четырёх соседних клеток."
        end
        return propNames[prop.kind].." "..prop.hp.."/"..prop.maxHp,info,propIcons[prop.kind]
    end
    if z.specimenId and alive(s,z.specimenId) and s.units[z.specimenId].pos==p then
        if R.UsesOriginalObjectives(s) then
            return "Носитель феромона","Сохраните его живым. При гибели кислота наносит 1 урон четырём соседям.","specimen"
        end
        return "Носитель феромона","Нужен живым. При гибели наносит 1 урон четырём соседям. За пробу на метке — дополнительная награда.","specimen"
    end
    if z.trainDirection and z.sites[p]=="rail" then
        for i,q in ipairs(R.ScenarioTrainPath(s)) do
            if p==q then
                local blocked=R.UnitAt(s,p) and " Путь занят: освободите рельсы до конца хода." or ""
                return "Путь поезда · "..i.." из 2","После атак роя поезд пройдёт через эту клетку."..blocked,"rail"
            end
        end
    end
    local hazard=z.hazards[p]
    if s.scenarioId=="tide" and z.tideEast~=nil and z.tidePlanned then
        hazard=tideThreatens(s,p) and "water" or nil
    elseif hazard=="exhaust" and not rocketStatus(s,p) then
        hazard=nil
    end
    local marker=hazard or z.sites[p]
    if (marker=="water" or marker=="channel") and (s.terrain[p]=="building" or s.terrain[p]=="water") then return end
    local m=marks[marker]
    if m then return m[1],m[2],m[3] end
end
