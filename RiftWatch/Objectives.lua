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
        detail = "Держите исправный мех в двух клетках от паровоза, пока он проходит полный перегон.",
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
        detail = "Дважды оставьте зоны авианалёта свободными от мехов.",
        target = 2,
    },
    battery = {
        label = "Поправка на дальность",
        detail = "Заденьте силитида залпом опытной батареи.",
        target = 1,
    },
    mines = {
        label = "Шаг по разметке",
        detail = "Заманите силитида на руну и завершите бой без подрыва своего меха.",
        target = 1,
        measure = function(s, state)
            return s.scenario.progress, (state.mechMine or 0) > 0, true
        end,
    },
    sluice = {
        label = "Очистить водовод",
        detail = "Выведите мехи из отмеченного русла перед прорывом плотины.",
        target = 1,
    },
    tide = {
        label = "Дозор на сухом берегу",
        detail = "Дважды уведите все мехи с клеток, которые накроет прилив.",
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
        detail = "Двумя разными мехами повредите или сдвиньте хотя бы по одному силитиду.",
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

function R.ObjectiveSetup(s)
    local id = s.scenarioId or "defense"
    local pool = profiles[id] or profiles.defense
    local salt = 0
    for i = 1, #id do salt = salt * 7 + id:byte(i) end
    local random = {rng=1+(s.seed*8191+salt-1)%2147483646}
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
            status=status, done=done, failed=status=="failed"}
    end
    return report
end

function R.ObjectiveTally(s)
    local report, done = R.ObjectiveReport(s), 0
    for _,job in ipairs(report) do if job.done then done = done + 1 end end
    return done, #report
end

function R.ObjectiveRecord(s, key)
    local state = s.objectives
    if state then state[key] = (state[key] or 0) + 1 end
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
        if shifted then markDistinct(s,"shove",id) end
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
