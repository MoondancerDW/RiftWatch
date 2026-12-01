local R = RiftWatch

local objectives = {
    district = {
        label = "Квартал под охраной",
        detail = "Сохраните всю прочность отмеченного квартала до конца боя.",
        target = 1,
        measure = function(s, state)
            local intact = s.buildings[state.district] == state.districtHp
            return intact and 1 or 0, not intact, true
        end,
    },
    specimens = {
        label = "Ценный экземпляр",
        detail = "Сохраните носителю феромона хотя бы 2 очка прочности до конца боя.",
        target = 2,
        measure = function(s)
            local carrier = s.units[s.scenario.specimenId]
            return carrier and carrier.hp or 0, not carrier or carrier.hp <= 0, true
        end,
    },
    escort = {
        label = "Путевой дозор",
        detail = "Держите исправную машину в двух клетках от паровоза, пока он проходит полный перегон.",
        target = 1,
    },
    launch = {
        label = "Чистый старт",
        detail = "При одном из пусков выведите весь отряд из четырёх клеток выхлопа.",
        target = 1,
    },
    reserves = {
        label = "Испытание резервистов",
        detail = "Толкните силитида или нанесите ему урон выстрелом резервного танка.",
        target = 1,
    },
    air = {
        label = "Разойтись перед налётом",
        detail = "Дважды оставьте зоны авианалёта свободными от машин.",
        target = 2,
    },
    battery = {
        label = "Поправка на дальность",
        detail = "Заденьте силитида залпом опытной батареи.",
        target = 1,
    },
    mines = {
        label = "Шаг по разметке",
        detail = "Заманите силитида на руну и завершите бой без подрыва своей машины.",
        target = 1,
        measure = function(s, state)
            return s.scenario.progress, (state.mechMine or 0) > 0, true
        end,
    },
    sluice = {
        label = "Очистить водовод",
        detail = "Выведите машины из отмеченного русла перед прорывом плотины.",
        target = 1,
    },
    tide = {
        label = "Дозор на сухом берегу",
        detail = "Дважды уведите все машины с клеток, которые накроет прилив.",
        target = 2,
    },
    hall = {
        label = "Цитадель в целости",
        detail = "Сохраните ратушу без повреждений до конца боя.",
        target = 1,
        measure = function(s)
            local hall=s.scenario.props[s.scenario.hallPos]
            local intact=hall and hall.hp==hall.maxHp
            return intact and 1 or 0,not intact,true
        end,
    },
    shove = {
        label = "Сломать строй",
        detail = "Сдвиньте двух разных силитидов атаками отряда или поддержки.",
        target = 2,
    },
    divert = {
        label = "Прикрыть улицу",
        detail = "Своей атакой сорвите удар по кварталу или отведите его от всех союзных целей.",
        target = 1,
    },
    squad = {
        label = "Слаженный расчёт",
        detail = "Двумя разными машинами повредите или сдвиньте хотя бы по одному силитиду.",
        target = 2,
    },
}

-- One objective belongs to the local scenario. The other rotates by field code.
local profiles = {
    defense =    {"district",   "divert",   "squad"},
    specimen =   {"specimens",  "shove",    "squad"},
    convoy =     {"escort",     "divert",   "district"},
    beacons =    {"launch",     "divert",   "squad"},
    reservists = {"reserves",   "district", "divert"},
    skyfire =    {"air",        "divert",   "shove"},
    battery =    {"battery",    "shove",    "district"},
    mines =      {"mines",      "shove",    "divert"},
    sluice =     {"sluice",     "divert",   "squad"},
    tide =       {"tide",       "district", "shove"},
    finale =     {"hall",       "shove",    "squad"},
}

local function districtName(p)
    return string.char(65+(p-1)%8)..(1+math.floor((p-1)/8))
end

-- The pre-expansion generic objectives in Archive's local incident pools.
local fieldBonusPools = {
    defense={"gridDamage","mechDamage","block","killVek"},
    mines={"gridDamage","mechDamage","block","killVek"},
    sluice={"gridDamage","mechDamage","block","killVek"},
    skyfire={"gridDamage","mechDamage","killVek"},
    tide={"gridDamage","mechDamage","killVek"},
}

local function reached(status, ended)
    return status and "complete" or ended and "failed" or "pending"
end

local function safety(damage, limit, ended)
    return damage>limit and "failed" or ended and "complete" or "pending"
end

local function job(id, role, label, detail, value, target, status, hold, position)
    return {id=id, role=role, label=label, detail=detail, value=value, target=target, status=status,
        progress=value.." / "..target, hold=hold, position=position,
        done=status=="complete", failed=status=="failed"}
end

local function holdStatus(value, target, ended)
    if value==0 then return "failed" end
    if not ended then return "pending" end
    return value>=target and "complete" or "partial"
end

local function scenarioJobs(s, report, ended)
    local id,z=s.scenarioId,s.scenario
    if not z then return end
    local value,target=R.ScenarioObjectiveValue(s)
    if id=="specimen" then
        local unit=s.units[z.specimenId]
        report[#report+1]=job("carrier","scenario","Сохраните носителя феромона",
            "Тенетник с феромонами должен пережить бой.",value,target,holdStatus(value,target,ended),true,unit and unit.pos)
    elseif id=="convoy" then
        report[#report+1]=job("train","scenario","Сохраните рудный поезд",
            "Неповреждённый состав приносит полную награду, остановленный и уцелевший — половину.",
            value,target,holdStatus(value,target,ended),true,z.cart)
    elseif id=="beacons" then
        for i=1,2 do
            local p=z.groups[i][1]
            local launched=z.sites[p]=="silo"
            local status=launched and "complete" or (not z.props[p] or ended) and "failed" or "pending"
            report[#report+1]=job("rocket"..i,"scenario","Дождитесь старта ракеты "..i,
                "Защитите пусковую шахту до конца хода "..(i*2)..".",launched and 1 or 0,1,status,false,p)
        end
    elseif id=="reservists" then
        report[#report+1]=job("tanks","scenario","Сохраните резервные танки",
            "За каждый из двух танков, уцелевших к концу боя, полагается половина награды.",
            value,target,holdStatus(value,target,ended),true)
    elseif id=="battery" then
        report[#report+1]=job("artillery","scenario","Сохраните опытную мортиру",
            "Расчёт со своей машиной должен пережить бой.",value,target,holdStatus(value,target,ended),true)
    elseif id=="sluice" then
        report[#report+1]=job("dam","scenario","Пробейте плотину",
            "Обе заслонки имеют общую прочность. Разрушение плотины затопит водовод.",
            value,target,reached(value>=target,ended),false,z.damLeft)
    elseif id=="finale" then
        local boss=s.units[z.bossId]
        local hall=z.props[z.hallPos]
        local intact=hall and hall.hp==hall.maxHp and 1 or 0
        report[#report+1]=job("killBoss","scenario","Победите Прядильщицу",
            "Прядильщица должна погибнуть до конца боя.",boss.hp==0 and 1 or 0,1,
            reached(boss.hp==0,ended),false,boss.pos)
        report[#report+1]=job("keepHall","scenario","Сберегите ратушу без урона",
            "Для полной награды ратуша должна пережить бой без урона.",
            intact,1,holdStatus(intact,1,ended),true,z.hallPos)
    end
end

local function genericJob(s, id, ended)
    if id=="gridDamage" then
        local value=s.losses or 0
        return job(id,"bonus","Удержите потери в пределах двух",
            "Потеряйте не больше двух отметок прочности кварталов.",value,2,safety(value,2,ended),true)
    elseif id=="mechDamage" then
        local value=s.scoreStats and s.scoreStats.mechDamage or 0
        return job(id,"bonus","Получите не больше 3 урона по машинам",
            "Суммарный урон по трём машинам. Ремонт не уменьшает этот счётчик.",
            value,3,safety(value,3,ended),true)
    elseif id=="block" then
        local value=s.blocked or 0
        return job(id,"bonus","Перекройте три выхода роя",
            "Счётчик растёт при каждой заблокированной попытке выхода силитида.",
            value,3,reached(value>=3,ended))
    elseif id=="killVek" then
        local value=0
        for _,u in ipairs(s.units) do
            if u.team=="enemy" and u.hp<=0 then value=value+1 end
        end
        -- The introductory opening has at most five enemies and uses the Easy quota.
        local target=s.scenarioId=="defense" and s.difficulty=="normal" and 5 or 7
        return job(id,"bonus","Уничтожьте "..target.." силитидов",
            "Засчитываются все погибшие силитиды, включая жертв окружения и огня роя.",
            value,target,reached(value>=target,ended))
    end
end

local function crystalJob(s, ended)
    local pod=s.pod
    if not pod or pod.status=="incoming" then return end
    local collected=pod.status=="collected" or (s.workshopCrystal=="stored" and s.phase=="won")
    local available=pod.status=="field" and not ended
    return job("crystal","pod","Подберите кристалл",
        s.workshopBattleId and "Подберите в бою или сохраните кристалл до победы." or
            "До конца боя займите клетку с кристаллом одной из боевых машин.",
        collected and 1 or 0,1,reached(collected,not available),false,available and pod.pos or nil)
end

function R.ObjectiveSetup(s)
    local id = s.scenarioId or "defense"
    local pool = profiles[id] or profiles.defense
    local salt = 0
    for i = 1, #id do salt = salt * 7 + id:byte(i) end
    local random = {rng=1+(s.seed*8191+salt-1)%2147483646}
    if R.UsesOriginalObjectives(s) then
        local bonusPool=fieldBonusPools[id]
        s.objectives={ids=bonusPool and {bonusPool[R.Roll(random,#bonusPool)]} or {}}
        return
    end
    local themed, rotating = pool[1], pool[R.Roll(random,2)+1]
    local state = {ids={themed, rotating}}
    if themed == "district" or rotating == "district" then
        local homes = {}
        for p = 1, 64 do
            if s.buildings[p] then homes[#homes+1] = p end
        end
        if #homes > 0 then
            state.district = homes[R.Roll(random,#homes)]
            state.districtHp = s.buildings[state.district]
        else
            -- A resumed old battle can have lost all eligible districts.
            state.ids[themed == "district" and 1 or 2] = rotating == "squad" and "shove" or "squad"
        end
    end
    s.objectives = state
end

function R.ObjectiveReport(s)
    local state = s.objectives
    local report = {}
    if not state then return report end
    local ended = s.phase == "lost" or s.phase == "won"
    if s.trial and R.Workshop then
        local first,second=R.Workshop.TrialResult(s)
        local labels={
            sluice={"Пробейте плотину", "Получите не больше 3 урона по машинам"},
            convoy={"Стяните силитида с перегона", "Доставьте целый поезд"},
            mines={"Бросьте силитида на руну", "Выиграйте бой"},
        }
        local list=labels[s.trial]
        for i,value in ipairs({first==true,second==true}) do
            local hold=i==2 and s.trial=="sluice"
            local status = hold and safety(s.scoreStats.mechDamage or 0,3,ended) or reached(value,ended)
            local number = hold and (s.scoreStats.mechDamage or 0) or (value and 1 or 0)
            report[#report+1]=job("trial"..i,"scenario",list[i],list[i]..".",number,hold and 3 or 1,status,hold)
        end
        return report
    end
    if R.UsesOriginalObjectives(s) then
        scenarioJobs(s,report,ended)
        for _,id in ipairs(state.ids) do
            local entry=genericJob(s,id,ended)
            if entry then report[#report+1]=entry end
        end
        report[#report+1]=crystalJob(s,ended)
        return report
    end
    for _,id in ipairs(state.ids) do
        local def = objectives[id]
        local value, failed, hold = state[id] or 0, false, false
        if def.measure then value, failed, hold = def.measure(s,state) end
        local done = not failed and value >= def.target and (ended or not hold)
        local text = def.detail
        local position = id == "district" and state.district or nil
        if position then text = "Клетка "..districtName(position)..". "..text end
        local status = done and "complete" or (failed or ended) and "failed" or "pending"
        report[#report+1] = {id=id, label=def.label, detail=text, position=position,
            progress=math.min(value,def.target).." / "..def.target, value=value, target=def.target,
            status=status, role="bonus", hold=hold, done=done, failed=status=="failed"}
    end
    return report
end

function R.ObjectiveTally(s)
    local report,done,total=R.ObjectiveReport(s),0,0
    for _,entry in ipairs(report) do
        if entry.role=="bonus" then
            total=total+1
            if entry.done then done=done+1 end
        end
    end
    return done,total
end

function R.ObjectiveRecord(s, key)
    local state = s.objectives
    if state and (not R.UsesOriginalObjectives(s) or key=="divert" or key=="squad") then
        state[key]=(state[key] or 0)+1
    end
end

function R.ObjectiveAreaClear(s, cells)
    for _,p in ipairs(cells) do
        local defender = R.UnitAt(s,p)
        if (defender and defender.team=="mech" and defender.hp>0) or R.ScenarioSupportProp(s,p) then return false end
    end
    return true
end

function R.ObjectiveSnapshot(s)
    if not s.objectives then return end
    local enemies = {}
    for _,unit in ipairs(s.units) do
        if unit.team=="enemy" and unit.hp>0 and unit.pos and not unit.removed then
            local target = R.Threats(s,unit)[1]
            enemies[unit.id] = {hp=unit.hp, pos=unit.pos, target=target, house=target and s.buildings[target]}
        end
    end
    return enemies
end

local function alliedTarget(s, p)
    if not p then return false end
    local unit = R.UnitAt(s,p)
    local prop = s.scenario and s.scenario.props[p]
    return s.buildings[p] or (unit and unit.hp>0 and unit.team=="mech") or (prop and prop.kind~="dam")
end

local function markDistinct(s, metric, id)
    local state = s.objectives
    state.observed = state.observed or {}
    local seen = state.observed[metric] or {}
    state.observed[metric] = seen
    if not seen[id] then
        seen[id] = true
        R.ObjectiveRecord(s,metric)
    end
end

function R.ObjectiveAction(s, before, actor, kind)
    if not before then return end
    local effective = false
    for id,previous in pairs(before) do
        local enemy = s.units[id]
        local shifted, hurt = enemy.pos~=previous.pos, enemy.hp<previous.hp
        if shifted and not R.UsesOriginalObjectives(s) then markDistinct(s,"shove",id) end
        if shifted or hurt then effective = true end
        if previous.house and s.buildings[previous.target]==previous.house then
            local target = R.Threats(s,enemy)[1]
            if not alliedTarget(s,target) then
                markDistinct(s,"divert",(s.turn-1)*64+id)
            end
        end
    end
    if not effective then return end
    if actor then
        markDistinct(s,"squad",actor)
    elseif kind=="guard" then
        R.ObjectiveRecord(s,"reserves")
    elseif kind=="gun" then
        R.ObjectiveRecord(s,"battery")
    end
end
