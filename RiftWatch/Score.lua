local R = RiftWatch

-- Change the rating only when the goals or scoring rules change.
R.LegacyRatingVersion = 2
R.ObjectiveRatingVersion = 3
R.ProtectionRatingVersion = 4
local protectionRatingVersion = R.ProtectionRatingVersion
local battleRatingVersion = 5
R.RatingVersion = battleRatingVersion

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
local previousProtection = {[0]=180, [1]=125, [2]=70}
local currentProtection = {[0]=200, [1]=50}
local heroicProtectionBonus = 60
local previousLimits = {normal=1000, heroic=1360}
local originalMedals = {normalS=945, heroicS=945, heroicSS=1230}
local previousMedals = {normalS=960, heroicS=1100, heroicSS=1260}
local currentMedals = {normalS=980, heroicS=1100, heroicSS=1220}
local gradeOrder = {SSS=7, SS=6, S=5, A=4, B=3, C=2, D=1}

function R.ScoreMaximum(difficulty, ratingVersion)
    if (ratingVersion or R.RatingVersion)==battleRatingVersion then
        if difficulty=="normal" then return 1020 end
        if difficulty=="heroic" then return 1210 end
        return nil
    end
    local maximum = previousLimits[difficulty]
    if not maximum or (ratingVersion or R.RatingVersion)<protectionRatingVersion then return maximum end
    return maximum+currentProtection[0]-previousProtection[0]-(difficulty=="heroic" and heroicProtectionBonus or 0)
end

local function medalThresholds(ratingVersion)
    if ratingVersion>=protectionRatingVersion then return currentMedals end
    if ratingVersion==1 then return originalMedals end
    return previousMedals
end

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

local function battleGrade(total)
    if total>=1200 then return "SSS" end
    if total>=1140 then return "SS" end
    if total>=1000 then return "S" end
    if total>=780 then return "A" end
    if total>=650 then return "B" end
    if total>=400 then return "C" end
    return "D"
end

function R.ScoreRecordValid(total, grade, difficulty, ratingVersion)
    if difficulty~="normal" and difficulty~="heroic" then return false end
    ratingVersion=ratingVersion or R.RatingVersion
    local heroic=difficulty=="heroic"
    local maximum=R.ScoreMaximum(difficulty,ratingVersion)
    local medals=medalThresholds(ratingVersion)
    if type(total)~="number" or total~=total or total<0 or
        total>maximum or total~=math.floor(total) then return false end
    if ratingVersion==battleRatingVersion then return grade==battleGrade(total) end
    if grade=="SSS" then return heroic and total==maximum end
    if grade=="SS" then return heroic and total>=medals.heroicSS and total<maximum end
    if grade=="S" then
        local heroicLimit=ratingVersion==1 and medals.heroicSS or maximum
        return heroic and total>=medals.heroicS and total<heroicLimit or not heroic and total>=medals.normalS
    end
    if ratingVersion~=1 then
        -- The same score can earn B or C on Heroic depending on participation.
        if heroic and total>=540 and total<665 then return grade=="B" or grade=="C" end
        if heroic and total==maximum then return false end
    end
    return grade==commonGrade(total)
end

local function activeDefense(s)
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
    ratingVersion=ratingVersion or R.RatingVersion
    if ratingVersion==battleRatingVersion then
        return table.concat({
            "Максимум на нормальной сложности — 1020 очков, на героической — 1210. Ранг определяется общим счётом на обеих сложностях.",
            "Победа даёт 500 очков на нормале и 650 на героике. При поражении активная оборона приносит до 150 или 200 очков пропорционально продержанным ходам. Для этого сорвите атаку на квартал или повредите либо сдвиньте врагов двумя разными машинами.",
            "За целый город начисляются 200 или 230 очков. При одной потере остаются 50 или 70. Две потери дают 0 очков за жителей.",
            "Каждая уцелевшая машина даёт 50 очков. Сохранность машин приносит ещё до 100. Первые две единицы полученного урона стоят по 10 очков, каждая следующая — по 20. Ремонт не стирает полученный урон.",
            "Состояние роя даёт до 70 очков на нормале и 80 на героике. Единственный уцелевший силитид с 1 здоровьем стоит 10 очков. В остальных случаях каждый выживший стоит 25, до нуля в этой строке. Защищаемый носитель и жуки в перекрытых разломах исключены из подсчёта.",
            "Дополнительные поручения на счёт не влияют. Обязательные условия карты определяют победу.",
            "C начинается с 400, B с 650, A с 780, S с 1000, SS с 1140 и SSS с 1200.",
        },"\n\n")
    end
    local updatedGoals=ratingVersion>=R.ObjectiveRatingVersion
    local newProtection=ratingVersion>=protectionRatingVersion
    local medals=medalThresholds(ratingVersion)
    local text={
        ("Предел — %d на нормале и %d на героике."):format(R.ScoreMaximum("normal",ratingVersion),R.ScoreMaximum("heroic",ratingVersion)),
        "Победа даёт 270 очков на нормале и 380 на героике. "..(newProtection
            and "За защиту жителей на обеих сложностях: 200 очков без потерь, 50 за одну потерю, 0 за две и больше."
            or "Без потерь жителей — 180 или 240. С одной потерей остаётся 125, с двумя 70, с тремя 0."),
        "Цели карты дают до 250 или 365 очков. Обычно это 140 / 195 за цель миссии и 110 / 170 за дополнительные цели. Очки распределяются по доле выполненного.",
        "Каждая уцелевшая машина даёт 40 очков. Целый отряд получает ещё до 90 за отсутствие урона. Каждый полученный HP снимает 18 очков из этих 90, даже после ремонта.",
        "Зачистка даёт до 90 по доле убитых из вышедших жуков. За полную зачистку при победе на героике дают ещё 75. Закрытый разлом и защищаемый жук в подсчёт не входят.",
        "На героике за активную оборону при поражении можно получить до 200 очков пропорционально продержанным ходам. Для этого сорвите атаку на квартал или повредите либо сдвиньте врагов двумя разными машинами. После таких действий порог B на героике снижается с 665 до 540.",
        ("C начинается с 420, B с 665, A с 795 очков. Для S на нормале нужно %d и выше, победа с тремя машинами, все задания карты и ноль потерь жителей."):format(medals.normalS),
        ("На героике для S нужно %d и выше, победа, три машины, цель миссии, хотя бы одно доступное дополнительное задание и максимум одна потеря жителей. Для SS нужно %d и выше, все цели, три машины, ноль потерь жителей и максимум 2 урона по машинам. Для SSS нужны %d, все враги убиты и машины целы."):format(medals.heroicS,medals.heroicSS,R.ScoreMaximum("heroic",ratingVersion)),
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

local function battleScore(s, survivors, alive, lastHp, damage, approximate)
    local heroic=s.difficulty=="heroic"
    local difficulty=heroic and "heroic" or "normal"
    local victoryMax=heroic and 650 or 500
    local victory=s.phase=="won" and victoryMax or 0
    local result=s.phase=="won" and "Победа" or "Поражение"
    if s.phase=="lost" and activeDefense(s) and s.turns>1 then
        local rounds=math.max(0,math.min(s.turn,s.turns)-1)
        victory=math.floor((heroic and 200 or 150)*rounds/(s.turns-1))
        if victory>0 then result=result..". За оборону +"..victory end
    end
    local losses=s.losses or 0
    local cityMax=heroic and 230 or 200
    local city=losses==0 and cityMax or losses==1 and (heroic and 70 or 50) or 0
    local swarmMax=heroic and 80 or 70
    local swarmCost=alive==1 and lastHp==1 and 10 or 25*alive
    local swarmDetail="Осталось силитидов: "..alive
    if alive==1 then swarmDetail=swarmDetail..", здоровье: "..lastHp end
    local harm=10*math.min(2,damage)+20*math.max(0,damage-2)
    local rows={
        {label="Итог боя",points=victory,max=victoryMax,detail=result},
        {label="Защита жителей",points=city,max=cityMax,detail="Потери: "..losses},
        -- The report inserts the individual scenario and bonus objectives at these two positions.
        {label="Цель миссии",points=0,max=0},
        {label="Дополнительные задания",points=0,max=0},
        {label="Машины в строю",points=50*survivors,max=150,detail="Сохранили боеспособность: "..survivors.."/3"},
        {label="Сохранность машин",points=math.max(0,100-harm),max=100,detail="Получено урона: "..damage},
        {label="Состояние роя",points=math.max(0,swarmMax-swarmCost),max=swarmMax,detail=swarmDetail},
    }
    local total=0
    for _,row in ipairs(rows) do total=total+row.points end
    local grade=battleGrade(total)
    return {total=total,maxTotal=R.ScoreMaximum(difficulty,battleRatingVersion),difficulty=difficulty,
        grade=grade,color=R.ScoreGradeColor(grade),rows=rows,approximate=approximate,ratingVersion=battleRatingVersion}
end

function R.Score(s)
    local stats = s.scoreStats
    local approximate = not stats or stats.approximate
    local damage = stats and stats.mechDamage or 0
    local survivors, killed, enemies = 0, 0, 0
    local lastHp
    local protected = s.scenario and s.scenario.specimenId
    for _, unit in ipairs(s.units) do
        if unit.team=="mech" and unit.hp>0 and not unit.removed then
            survivors = survivors+1
        elseif unit.team=="enemy" and unit.id~=protected then
            enemies = enemies+1
            if unit.hp<=0 then killed = killed+1 else lastHp=unit.hp end
        end
    end
    local won = s.phase=="won"
    local heroic = s.difficulty=="heroic"
    local ratingVersion = R.ScoreRatingVersion(s)
    if ratingVersion==battleRatingVersion then
        return battleScore(s,survivors,enemies-killed,lastHp,damage,approximate)
    end
    local current = ratingVersion>=R.LegacyRatingVersion
    local updatedGoals = ratingVersion>=R.ObjectiveRatingVersion
    local newProtection = ratingVersion>=protectionRatingVersion
    local protection = newProtection and currentProtection or previousProtection
    local medals = medalThresholds(ratingVersion)
    local heroicActive = current and heroic and activeDefense(s)
    local losses = s.losses or 0
    local main, mainTotal = R.ScenarioObjectiveValue(s)
    local extras, extrasTotal = R.ObjectiveTally(s)
    local mainRow,extraRow=goalRows(won,main,mainTotal,extras,extrasTotal,
        heroic and 195 or 140,heroic and 170 or 110,updatedGoals)
    local rows = {
        {label="Итог боя", points=won and 270 or 0, max=270, detail=won and "Победа" or "Поражение"},
        {label="Защита жителей", points=protection[losses] or 0, max=protection[0], detail="Потери: "..losses},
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
        if not newProtection then add(2,heroicProtectionBonus,losses==0 and heroicProtectionBonus or 0) end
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
        if heroic and complete and damage<=2 and total>=medals.heroicSS then grade="SS"
        elseif heroic and won and losses<=1 and survivors==3 and main>=mainTotal and
            (extras>=1 or updatedGoals and extrasTotal==0)
            and total>=medals.heroicS and not approximate then grade="S"
        elseif not heroic and complete and total>=medals.normalS then grade="S" end
    elseif heroic and complete and total>=medals.heroicSS then grade="SS"
    elseif complete and total>=medals.normalS then grade="S" end
    local difficulty=heroic and "heroic" or "normal"
    return {total=total,maxTotal=R.ScoreMaximum(difficulty,ratingVersion), difficulty=difficulty,
        grade=grade,color=R.ScoreGradeColor(grade),rows=rows,approximate=approximate,ratingVersion=ratingVersion}
end

function R.CompletedContract(s)
    if not s or s.phase~="won" or R.ScoreRatingVersion(s)<battleRatingVersion or not s.scoreStats or s.scoreStats.approximate then return false end
    local main,mainTotal=R.ScenarioObjectiveValue(s)
    local bonus,bonusTotal=R.ObjectiveTally(s)
    -- A surviving but damaged hall earns only half of the finale's two objectives.
    return mainTotal+bonusTotal>0 and main>=mainTotal and bonus>=bonusTotal
end

-- A v6 terminal save may be opened by an alt before its original owner logs in.
-- Keep the attribution until that character can publish their own result.
function R.FlushDeferredResults(key)
    local pending=RiftWatchDB and RiftWatchDB.deferredResults
    if not pending or not pending[key] then return end
    for _,result in ipairs(pending[key]) do
        if result.victory then R.Leaders.RecordVictory(result.map,result.difficulty) end
        if result.total then
            R.Leaders.Record(result.map,result.total,result.grade,result.difficulty,result.ratingVersion)
        end
    end
    pending[key]=nil
    if not next(pending) then RiftWatchDB.deferredResults=nil end
end

function R.RecordFinishedBattle(s)
    if not R.Leaders or not s or (s.phase~="won" and s.phase~="lost") then return end
    if R.Workshop then R.Workshop.Finish(s) end
    if s.trial then return end
    local who=R.CharacterKey and R.CharacterKey()
    if not who and (UnitFullName or UnitName) then return end
    local map=s.scenarioId or "defense"
    local settle=R.Collection and s.phase=="won" and R.ScoreRatingVersion(s)>=battleRatingVersion
    if s.leaderRecorded and not settle then return end
    local score=s.scoreStats and not s.scoreStats.approximate and R.Score(s)
    if settle then R.Collection.GrantBattle(s,score) end
    if s.leaderRecorded then return end
    local victory=s.phase=="won" and not s.victoryRecorded
    s.resultOwner=s.resultOwner or who
    if who and s.resultOwner~=who and RiftWatchDB then
        if not victory and not score then return end
        local pending=RiftWatchDB.deferredResults or {}
        RiftWatchDB.deferredResults=pending
        local records=pending[s.resultOwner] or {}
        pending[s.resultOwner]=records
        records[#records+1]={map=map,victory=victory,total=score and score.total,
            grade=score and score.grade,difficulty=s.difficulty,ratingVersion=score and score.ratingVersion}
        s.leaderRecorded=true
        return
    end
    if victory then R.Leaders.RecordVictory(map,s.difficulty); s.victoryRecorded=true end
    if not score then return end
    local changed=R.Leaders.Record(map,score.total,score.grade,score.difficulty,score.ratingVersion)
    s.leaderRecorded=true
    return changed
end
