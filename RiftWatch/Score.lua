local R = RiftWatch

-- Change the rating only when the goals or scoring rules change.
R.LegacyRatingVersion = 2
R.RatingVersion = 3

function R.ScoreRatingVersion(s)
    if not s then return R.RatingVersion end
    return s.ratingVersion or (s.balanceVersion==2 and R.LegacyRatingVersion or 1)
end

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

function R.ScoreRecordValid(total, grade, difficulty, ratingVersion)
    if difficulty~="normal" and difficulty~="heroic" then return false end
    local heroic=difficulty=="heroic"
    if type(total)~="number" or total~=total or total<0 or
        total>(heroic and 1360 or 1000) or total~=math.floor(total) then return false end
    if grade=="SSS" then return heroic and total==1360 end
    if ratingVersion~=1 then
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

local function missionPoints(done, total, maximum)
    if total<=0 then return 0 end
    return math.floor(maximum*math.min(done,total)/total)
end

local function goalRows(won, main, mainTotal, extras, extrasTotal, mainMax, extraMax, updatedGoals)
    if updatedGoals then
        if mainTotal<=0 and extrasTotal>0 then mainMax,extraMax=0,mainMax+extraMax
        elseif extrasTotal<=0 then mainMax,extraMax=mainMax+extraMax,0 end
    end
    local mainPoints=missionPoints(main,mainTotal,mainMax)
    local mainDetail="Цели: "..main.."/"..mainTotal
    if mainTotal==0 then
        if mainMax>0 then mainPoints,mainDetail=won and mainMax or 0,"Удержать поселение"
        else mainDetail="У боя только дополнительные задания" end
    end
    local extraPoints
    if updatedGoals then extraPoints=missionPoints(extras,extrasTotal,extraMax)
    else extraPoints=math.floor(extraMax*extras/2) end
    return
        {label="Цель миссии",points=mainPoints,max=mainMax,detail=mainDetail},
        {label="Дополнительные задания",points=extraPoints,max=extraMax,
            detail=extrasTotal>0 and (("Выполнено: %d/%d"):format(extras,extrasTotal)) or "На этой карте дополнительных заданий нет"}
end

function R.ScoreGuide(ratingVersion)
    local updatedGoals=not ratingVersion or ratingVersion>=3
    local text={
        "Предел — 1000 на нормале и 1360 на героике.",
        "Победа даёт 270 или 380 очков. Без потерь жителей — 180 или 240. С одной потерей остаётся 125, с двумя 70, с тремя 0.",
        "Цели карты дают до 250 или 365 очков. Обычно это 140 / 195 за цель миссии и 110 / 170 за дополнительные цели. Очки распределяются по доле выполненного.",
        "Каждая уцелевшая машина даёт 40 очков. Целый отряд получает ещё до 90 за отсутствие урона. Каждый полученный HP снимает 18 очков из этих 90, даже после ремонта.",
        "Зачистка даёт до 90 по доле убитых из вышедших жуков. За полную зачистку при победе на героике дают ещё 75. Закрытый разлом и защищаемый жук в подсчёт не входят.",
        "На героике за активную оборону при поражении можно получить до 200 очков пропорционально продержанным ходам. Для этого сорвите атаку на квартал или повредите либо сдвиньте врагов двумя разными машинами. После таких действий порог B на героике снижается с 665 до 540.",
        "C начинается с 420, B с 665, A с 795 очков. Для S на нормале нужно 960 и выше, победа с тремя машинами, все задания карты и ноль потерь жителей.",
        "На героике для S нужно 1100 и выше, победа, три машины, цель миссии, хотя бы одно доступное дополнительное задание и максимум одна потеря жителей. Для SS нужно 1260 и выше, все цели, три машины, ноль потерь жителей и максимум 2 урона по машинам. Для SSS нужны 1360, все враги убиты и машины целы.",
    }
    if updatedGoals then
        text[3]=text[3].." Если есть только один вид задач, весь запас очков идёт ему."
    elseif ratingVersion==1 then
        text[3]="Цели карты дают до 250 или 365 очков. За две дополнительные задачи дают по 55 или 85 очков."
        text[6]=""
        text[7]="C начинается с 420, B с 665, A с 795. Для S нужно от 945 очков, победа, цель миссии, оба дополнительных задания, три машины и целый город."
        text[8]="Те же условия дают SS от 1230 на героике. Для SSS нужны 1360, полная зачистка и ноль полученного урона."
    end
    local paragraphs={}
    for _,line in ipairs(text) do
        if line~="" then paragraphs[#paragraphs+1]=line end
    end
    return table.concat(paragraphs,"\n\n")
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
    local ratingVersion = R.ScoreRatingVersion(s)
    local current = ratingVersion>=R.LegacyRatingVersion
    local updatedGoals = ratingVersion>=3
    local heroicActive = current and heroic and heroicParticipation(s)
    local losses = s.losses or 0
    local main, mainTotal = R.ScenarioObjectiveValue(s)
    local extras, extrasTotal = R.ObjectiveTally(s)
    local mainRow,extraRow=goalRows(won,main,mainTotal,extras,extrasTotal,
        heroic and 195 or 140,heroic and 170 or 110,updatedGoals)
    local rows = {
        {label="Итог боя", points=won and 270 or 0, max=270, detail=won and "Победа" or "Поражение"},
        {label="Защита жителей", points=civilianPoints[losses] or 0, max=180, detail="Потери: "..losses},
        mainRow,extraRow,
        {label="Машины в строю", points=40*survivors, max=120, detail="Сохранили боеспособность: "..survivors.."/3"},
        {label="Полученный урон", points=math.max(0,90-18*damage), max=90,
            detail=(approximate and "Урон по сохранению: " or "Всего по машинам: ")..damage},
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
        if not updatedGoals then
            mainRow.points=missionPoints(main,mainTotal,140)+missionPoints(main,mainTotal,55)
        end
        add(7,75,won and fullWipe and 75 or 0)
    end
    local total = 0
    for _, row in ipairs(rows) do total = total+row.points end
    local grade=commonGrade(total,heroicActive)
    local extrasComplete=updatedGoals and extras>=extrasTotal or not updatedGoals and extras==2
    local complete=won and losses==0 and survivors==3 and main>=mainTotal and extrasComplete and not approximate
    if heroic and complete and fullWipe and damage==0 then
        grade="SSS"
    elseif current then
        if heroic and complete and damage<=2 and total>=1260 then grade="SS"
        elseif heroic and won and losses<=1 and survivors==3 and main>=mainTotal and
            (extras>=1 or updatedGoals and extrasTotal==0)
            and total>=1100 and not approximate then grade="S"
        elseif not heroic and complete and total>=960 then grade="S" end
    elseif heroic and complete and total>=1230 then grade="SS"
    elseif complete and total>=945 then grade="S" end
    return {total=total,maxTotal=heroic and 1360 or 1000, difficulty=heroic and "heroic" or "normal",
        grade=grade,color=R.ScoreGradeColor(grade),rows=rows,approximate=approximate,ratingVersion=ratingVersion}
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
    local changed=R.Leaders.Record(map,score.total,score.grade,score.difficulty,score.ratingVersion)
    s.leaderRecorded=true
    return changed
end
