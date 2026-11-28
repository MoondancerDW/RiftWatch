local R = RiftWatch

local grades = {
    SSS = {0.87, 0.98, 1.00},
    SS = {1.00, 0.29, 0.34},
    S = {1.00, 0.63, 0.24},
    A = {0.79, 0.53, 0.99},
    B = {0.46, 0.73, 1.00},
    C = {0.48, 0.85, 0.52},
    D = {0.69, 0.72, 0.75},
}
local civilianPoints = {[0]=180, [1]=125, [2]=70, [3]=0}
local gradeOrder = {SSS=7, SS=6, S=5, A=4, B=3, C=2, D=1}

function R.ScoreGradeColor(grade)
    return grades[grade] or grades.D
end

function R.ScoreGradeOrder(grade)
    return gradeOrder[grade] or 0
end

local function commonGrade(total, heroicActive)
    if total>=795 then return "A" end
    if total>=(heroicActive and 540 or 665) then return "B" end
    if total>=420 then return "C" end
    return "D"
end

function R.ScoreRecordValid(total, grade, difficulty, balanceVersion)
    if difficulty~="normal" and difficulty~="heroic" then return false end
    local heroic=difficulty=="heroic"
    if type(total)~="number" or total~=total or total<0 or
        total>(heroic and 1360 or 1000) or total~=math.floor(total) then return false end
    if grade=="SSS" then return heroic and total==1360 end
    if balanceVersion~=1 then
        if grade=="SS" then return heroic and total>=1260 and total<1360 end
        if grade=="S" then return heroic and total>=1100 and total<1360 or not heroic and total>=960 end
        -- The same score can earn B or C on Heroic depending on participation.
        if heroic and total>=540 and total<665 then return grade=="B" or grade=="C" end
        if heroic and total==1360 then return false end
    else
        if grade=="SS" then return heroic and total>=1230 and total<1360 end
        if grade=="S" then return total>=945 and (not heroic or total<1230) end
    end
    return grade==commonGrade(total)
end

local function heroicParticipation(s)
    local jobs=s.objectives
    return jobs and ((jobs.divert or 0)>=1 or (jobs.squad or 0)>=2)
end

function R.Score(s)
    local stats = s.scoreStats
    local approximate = not stats or stats.approximate
    local damage = stats and stats.mechDamage or 0
    local survivors, killed, enemies = 0, 0, 0
    local protected = s.scenario and s.scenario.specimenId
    for _, unit in ipairs(s.units) do
        if unit.team=="mech" and unit.hp>0 and not unit.removed then
            survivors = survivors+1
        elseif unit.team=="enemy" and unit.id~=protected then
            enemies = enemies+1
            if unit.hp<=0 then killed = killed+1 end
        end
    end
    local won = s.phase=="won"
    local heroic = s.difficulty=="heroic"
    local current = s.balanceVersion==2
    local heroicActive = current and heroic and heroicParticipation(s)
    local losses = s.losses or 0
    local main, mainTotal = R.ScenarioObjectiveValue(s)
    local extras, extrasTotal = R.ObjectiveTally(s)
    local rows = {
        {label="Итог боя", points=won and 270 or 0, max=270, detail=won and "Победа" or "Поражение"},
        {label="Защита жителей", points=civilianPoints[losses] or 0, max=180, detail="Потери: "..losses},
        {label="Основное задание", points=math.floor(140*math.min(main,mainTotal)/mainTotal), max=140,
            detail="Цели: "..main.."/"..mainTotal},
        {label="Дополнительные задания", points=55*extras, max=110,
            detail=extrasTotal>0 and ("Выполнено: "..extras.."/"..extrasTotal) or "Не было в этой партии"},
        {label="Мехи в строю", points=40*survivors, max=120, detail="Сохранили боеспособность: "..survivors.."/3"},
        {label="Полученный урон", points=math.max(0,90-18*damage), max=90,
            detail=(approximate and "Урон по сохранению: " or "Всего по мехам: ")..damage},
        {label="Уничтожение роя", points=enemies>0 and math.floor(90*killed/enemies) or 0, max=90,
            detail="Уничтожено: "..killed.."/"..enemies},
    }
    local fullWipe=enemies>0 and killed==enemies
    if heroic then
        local function add(index,bonus,earned)
            local row=rows[index]
            row.max=row.max+bonus
            row.points=row.points+earned
            if earned>0 then row.detail=row.detail.."  (+"..earned..")" end
        end
        add(1,110,won and 110 or 0)
        if s.phase=="lost" and heroicActive and s.turns>1 then
            local rounds=math.max(0,math.min(s.turn,s.turns)-1)
            local defense=math.floor(200*rounds/(s.turns-1))
            if defense>0 then
                rows[1].points=defense
                rows[1].detail=rows[1].detail..". За оборону +"..defense
            end
        end
        add(2,60,losses==0 and 60 or 0)
        add(3,55,math.floor(55*math.min(main,mainTotal)/mainTotal))
        add(4,60,30*extras)
        add(7,75,won and fullWipe and 75 or 0)
    end
    local total = 0
    for _, row in ipairs(rows) do total = total+row.points end
    local grade=commonGrade(total,heroicActive)
    local complete=won and losses==0 and survivors==3 and main>=mainTotal and extras==2 and not approximate
    if heroic and complete and fullWipe and damage==0 then
        grade="SSS"
    elseif current then
        if heroic and complete and damage<=2 and total>=1260 then grade="SS"
        elseif heroic and won and losses<=1 and survivors==3 and main>=mainTotal and extras>=1
            and total>=1100 and not approximate then grade="S"
        elseif not heroic and complete and total>=960 then grade="S" end
    elseif heroic and complete and total>=1230 then grade="SS"
    elseif complete and total>=945 then grade="S" end
    return {total=total,maxTotal=heroic and 1360 or 1000, difficulty=heroic and "heroic" or "normal",
        grade=grade,color=R.ScoreGradeColor(grade),rows=rows,approximate=approximate}
end

function R.RecordFinishedBattle(s)
    if not R.Leaders or not s or (s.phase~="won" and s.phase~="lost") then return end
    local map=s.scenarioId or "defense"
    -- The current battle save is account-wide, but unlocks and records belong to the character.
    if s.phase=="won" and not s.victoryRecorded and not s.leaderRecorded then
        R.Leaders.RecordVictory(map)
        s.victoryRecorded=true
    end
    if s.leaderRecorded or not s.scoreStats or s.scoreStats.approximate then return end
    local score=R.Score(s)
    local changed=R.Leaders.Record(map,score.total,score.grade,score.difficulty,s.balanceVersion==2 and 2 or 1)
    s.leaderRecorded=true
    return changed
end
