RiftWatch = {}
local R = RiftWatch

R.Names = {
    combat = "Осадный голем", cannon = "Паровой танк", artillery = "Мортирный расчёт",
    scorpion = "Тенетник", firefly = "Огнеплюй", hornet = "Крылатый силитид",
    psion = "Вестник роя",
    boss = "Прядильщица разлома",
}

R.CrystalName = "Кристалл Небеснорождённых"
R.BaseGridDefense = 20
R.CrystalGridBonus = 15
R.Difficulties = {
    normal = {id="normal", name="Нормальная", color={0.77,0.62,0.31}},
    heroic = {id="heroic", name="Героическая", color={1,0.29,0.32}},
}

function R.Difficulty(mission)
    if type(mission)=="table" then mission=mission.difficulty end
    return R.Difficulties[mission] or R.Difficulties.normal
end

function R.UnitName(unit)
    local name = R.Names[unit.kind]
    return unit.elite and (name.." (элита)") or name
end
local punctuation = {["·"]="/", ["—"]="-", ["–"]="-", ["№"]="#", ["«"]='"', ["»"]='"',
    ["−"]="-", ["→"]="->", ["×"]="x", ["…"]="...", [" "]=" "}

-- The Forever RU font lacks some punctuation even when it draws Cyrillic.
-- Apply at the display boundary so old combat logs get the same treatment.
function R.DisplayText(value)
    if type(value) ~= "string" then return value end
    return (value:gsub("[\194-\244][\128-\191]+", punctuation))
end

function R.Step(pos, dir)
    if not pos then return end
    if dir == 1 and pos > 8 then return pos - 8 end
    if dir == 2 and pos % 8 ~= 0 then return pos + 1 end
    if dir == 3 and pos <= 56 then return pos + 8 end
    if dir == 4 and pos % 8 ~= 1 then return pos - 1 end
end

function R.Distance(a, b)
    return math.abs((a-1)%8 - (b-1)%8) + math.abs(math.floor((a-1)/8) - math.floor((b-1)/8))
end

function R.Direction(a, b)
    if not a or not b or a == b then return end
    if (a-b)%8 == 0 then return b < a and 1 or 3 end
    if math.floor((a-1)/8) == math.floor((b-1)/8) then return b > a and 2 or 4 end
end

function R.Roll(s, sides)
    s.rng = (s.rng * 48271) % 2147483647
    return 1 + math.floor(s.rng / 2147483647 * sides)
end

function R.Log(s, message)
    local lines = s.previewLines or s.log
    lines[#lines + 1] = message
    if #lines > 80 then table.remove(lines, 1) end
end

function R.JournalText(message)
    if message=="Разведчики забрали уцелевший кристалл после боя." then
        return "Кристалл остался на поле."
    end
    return (message:gsub("Прочность меха восстановлена","Прочность машины восстановлена"))
end

function R.UnitAt(s, p)
    if not p then return end
    for _, unit in ipairs(s.units) do
        if unit.pos == p and not unit.removed and (unit.hp > 0 or unit.team == "mech") then return unit end
    end
end

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for k, v in pairs(value) do result[k] = copy(v) end
    return result
end

function R.Checkpoint(s)
    s.checkpoint = nil
    s.checkpoint = copy(s)
end

function R.ResetTurn(s)
    if s.phase ~= "player" or s.resetUsed or not s.checkpoint then
        return false, "Вернуть ход можно один раз за миссию во время своего хода."
    end
    local original = s.checkpoint
    for k in pairs(s) do s[k] = nil end
    for k, v in pairs(original) do s[k] = v end
    s.difficulty = R.Difficulty(s).id
    s.resetUsed = true
    R.Log(s, "Ход возвращён к началу.")
    if R.Record then R.Record(s,{kind="rewind"}) end
    return true
end

local stats = {
    combat = {3,3}, cannon = {3,3}, artillery = {2,3}, scorpion = {3,3},
    firefly = {3,2}, hornet = {2,5,true}, psion = {2,2,true}, boss = {5,2},
}

function R.AddUnit(s, kind, pos, team, elite)
    local spec = stats[kind]
    local hp = spec[1] + (elite and 2 or 0)
    local u = {id = #s.units + 1, kind = kind, team = team, pos = pos,
        hp = hp, maxHp = hp, move = spec[2], flying = spec[3], elite = elite or nil}
    s.units[u.id] = u
    return u
end

function R.RefreshAura(s)
    local active = false
    for _, u in ipairs(s.units) do
        if u.kind == "psion" and u.hp > 0 and not u.removed then active = true end
    end
    for _, u in ipairs(s.units) do
        if u.hp > 0 and not u.removed and u.team == "enemy" and u.kind ~= "psion" and u.kind ~= "boss" and active ~= (u.boosted == true) then
            local change = active and 1 or -1
            u.boosted = active
            u.maxHp = u.maxHp + change
            u.hp = math.max(0, u.hp + change)
            if u.hp == 0 then
                u.intent, u.burning, u.webId, u.webPos = nil, nil, nil, nil
                local cell=u.pos and string.char(65+(u.pos-1)%8)..(math.floor((u.pos-1)/8)+1).." — " or ""
                R.Log(s, cell .. R.UnitName(u) .. " погибает без ауры вестника.")
                if u.pos and R.Record and not s.previewLines then
                    R.Record(s, {kind="impact", id=u.id, pos=u.pos, style="auraLost"})
                end
                if R.ScenarioDeath then R.ScenarioDeath(s, u) end
            end
        end
    end
end

function R.CheckResult(s)
    if s.phase == "player" and s.losses >= s.maxLosses then
        s.phase, s.reputation, s.scenarioSuccess = "lost", 0, false
        s.defeatReason = "Допустимый предел потерь исчерпан."
        R.Log(s, s.defeatReason)
    end
end

local dbVersion = 7
-- Reward changes are independent of combat scoring and do not re-settle old battles.
R.BattleRewardVersion = 2
function R.CharacterKey()
    local name, realm
    if UnitFullName then name, realm = UnitFullName("player") end
    if not name and UnitName then name, realm = UnitName("player") end
    if type(name)~="string" or name=="" or name==UNKNOWNOBJECT then return end
    if not realm or realm=="" then
        realm = GetNormalizedRealmName and GetNormalizedRealmName()
        if not realm or realm=="" then realm=GetRealmName and GetRealmName() end
    end
    if type(realm)~="string" or realm=="" then return end
    return (name.."-"..realm:gsub("%s+","")):lower()
end

local function bind(s)
    s.difficulty = R.Difficulty(s).id
    R.state = s
    local db=type(RiftWatchDB)=="table" and RiftWatchDB or {}
    db.version, db.mission = dbVersion, s
    RiftWatchDB=db
end

function R.New(seed, scenarioId, difficulty, balanceVersion, ratingVersion, options)
    local previous = R.state
    if seed == nil then
        seed = (time and time() or 1) + math.random(1, 999999)
    end
    seed = tonumber(seed)
    if not seed or seed ~= math.floor(seed) or seed < 1 or seed > 2147483646 then
        return false, "Номер карты должен быть целым числом от 1 до 2147483646."
    end
    if difficulty~=nil and not R.Difficulties[difficulty] then
        return false, "Выберите нормальную или героическую сложность."
    end
    scenarioId = scenarioId or "defense"
    if scenarioId == "random" then
        local available={}
        for _,scenario in ipairs(R.Scenarios) do
            if not R.CanStartScenario or R.CanStartScenario(scenario.id,difficulty) then
                available[#available+1]=scenario.id
            end
        end
        local choice = {rng=seed}
        R.Roll(choice, #available)
        scenarioId = available[R.Roll(choice,#available)]
    end
    if not R.ScenarioById[scenarioId] then return false, "Такого поля нет в списке." end
    if R.CanStartScenario and not R.CanStartScenario(scenarioId,difficulty) then
        if difficulty=="heroic" then return false, "Победите на остальных картах на героической сложности." end
        return false, "Ратуша откроется после побед на остальных картах."
    end
    local s = R.GenerateMission(seed, scenarioId, difficulty, balanceVersion)
    s.ratingVersion=ratingVersion or (s.balanceVersion==1 and 1 or R.RatingVersion)
    if s.ratingVersion>=5 then s.battleRewardVersion=R.BattleRewardVersion end
    s.units, s.spawns, s.queued, s.log = {}, {}, {}, {}
    s.ruins = {}
    s.mountains, s.fire, s.smoke, s.ice = {}, {}, {}, s.ice or {}
    s.rng, s.seed = seed, seed
    s.phase, s.turn = "deploy", 1
    s.losses, s.maxLosses, s.gridDefense = 0, 3, R.BaseGridDefense
    s.blocked, s.reputation = 0, 0
    s.scoreStats = {mechDamage=0}
    for p = 1, 64 do
        if s.terrain[p] == "mountain" then s.mountains[p] = 2 end
        if s.terrain[p] == "ice" then s.ice[p] = s.ice[p] or 2 end
    end
    for _, kind in ipairs({"combat", "cannon", "artillery"}) do R.AddUnit(s, kind, nil, "mech") end
    if s.difficulty=="heroic" then s.queuedElites={} end
    for _, entry in ipairs(s.startingEnemies) do R.AddUnit(s, entry.kind, entry.pos, "enemy", entry.elite) end
    R.ScenarioSetup(s)
    R.ObjectiveSetup(s)
    if R.Workshop then
        local prepared, reason = R.Workshop.Prepare(s, previous, options)
        if not prepared then return false, reason end
        if s.workshopTeam then
            R.Machines.ApplyTeam(s,s.workshopTeam)
            for i=1,3 do
                local u=s.units[i]
                u.skin=R.Workshop.EquippedSkin(u.kind)
            end
        end
        if s.workshopDeployment then
            for i, pos in ipairs(s.workshopDeployment) do
                if not s.deploy[pos] or R.UnitAt(s,pos) then return false, "Расстановка испытания недоступна." end
                s.units[i].pos = pos
            end
        end
    end
    R.PlanCrystal(s)
    R.RefreshAura(s)
    R.Log(s, s.trial and "Машины заняли исходные позиции испытания." or "Разместите три машины в зоне высадки.")
    bind(s)
    RiftWatchDB.activeSlotOwner=nil
    if R.Collection and not s.trial and s.ratingVersion>=5 then R.Collection.PrepareBattle(s) end
    return s
end

function R.Deploy(s, id, pos)
    if s.trial then return false, "В испытании позиции заданы заранее." end
    local u = s.units[id]
    if s.phase ~= "deploy" or not u or u.team ~= "mech" then return false, "Выберите машину для высадки." end
    if not s.deploy[pos] or R.UnitAt(s, pos) then return false, "Нужна свободная клетка зоны высадки." end
    u.pos = pos
    return true
end

function R.ConfirmDeployment(s)
    if s.phase ~= "deploy" then return false, "Высадка уже завершена." end
    for i = 1, 3 do
        if not s.units[i].pos then return false, "Сначала разместите все три машины." end
    end
    if R.Workshop then
        local committed, reason = R.Workshop.Commit(s)
        if not committed then return false, reason end
    end
    s.phase = "player"
    R.BeginTurn(s)
    return true
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
local function migrateLosses(s)
    if s.checkpoint then migrateLosses(s.checkpoint) end
    s.losses = math.min(3, math.max(0, 5 - (s.grid or 5)))
    s.maxLosses, s.gridDefense, s.scenarioId = 3, 20, "defense"
    s.grid, s.maxGrid = nil, nil
    R.ScenarioSetup(s)
    R.CheckResult(s)
end

local retiredEnemies = {leaper = "scorpion", lobber = "firefly", warden = "scorpion"}

local function updateEnemy(u)
    local kind = retiredEnemies[u.kind]
    if not kind then return end
    local spec = stats[kind]
    local damage = u.maxHp - u.hp
    u.kind, u.move, u.flying, u.massive = kind, spec[2], spec[3], nil
    u.maxHp = spec[1] + (u.boosted and 1 or 0)
    if u.hp > 0 then u.hp = math.max(1, u.maxHp - damage) end
    u.intent, u.webId, u.previousTarget = nil, nil, nil
end

local function migrateRoster(s)
    if s.checkpoint then migrateRoster(s.checkpoint) end
    for _, u in ipairs(s.units) do updateEnemy(u) end
    for _, entry in ipairs(s.startingEnemies or {}) do entry.kind = retiredEnemies[entry.kind] or entry.kind end
    for p, kind in pairs(s.queued or {}) do s.queued[p] = retiredEnemies[kind] or kind end
    for _, move in ipairs(s.undoMoves or {}) do
        for _, u in ipairs(move.units or {}) do updateEnemy(u) end
    end
    s.enemyKinds = nil
    if R.ScenarioMigrate then R.ScenarioMigrate(s) end
end

local function recoverRuins(s)
    if s.checkpoint then recoverRuins(s.checkpoint) end
    if s.ruins then return end
    s.ruins = {}
    for _, message in ipairs(s.log or {}) do
        local column, row = message:match("^([A-H])([1-8]) — квартал потерял ")
        if column then
            local pos = (tonumber(row)-1)*8 + column:byte()-64
            if not s.buildings[pos] then s.ruins[pos] = true end
        end
    end
end

local function updateFieldwork(s)
    if s.checkpoint then updateFieldwork(s.checkpoint) end
    s.winter = R.ScenarioById[s.scenarioId or "defense"].winter
    R.ScenarioNormalizeSupport(s)
end

local function migrateScore(s)
    if s.checkpoint then migrateScore(s.checkpoint) end
    if s.phase~="deploy" then
        local damage=0
        for _,unit in ipairs(s.units) do
            if unit.team=="mech" then damage=damage+unit.maxHp-unit.hp end
        end
        s.scoreStats={mechDamage=damage, approximate=true}
    else
        s.scoreStats={mechDamage=0}
        R.ObjectiveSetup(s)
    end
    -- A battle already underway at three losses could continue under 0.8.
    if s.maxLosses==4 and (s.losses<3 or (s.losses==3 and s.phase~="player")) then s.maxLosses=3 end
    if s.pod and s.pod.status=="collected" then
        s.gridDefense=math.min(100,(s.gridDefense or R.BaseGridDefense)+R.CrystalGridBonus)
    end
    for _,step in ipairs(s.undoMoves or {}) do
        if step.podStatus and s.gridDefense then
            step.gridDefense=step.podStatus=="collected" and s.gridDefense or
                (s.pod and s.pod.status=="collected" and math.max(0,s.gridDefense-R.CrystalGridBonus) or s.gridDefense)
        end
    end
end

local function restoreMission(s,version,formerOwner)
    if type(s)~="table" or type(s.terrain)~="table" or #s.terrain~=64 or type(s.units)~="table"
        or #s.units<3 or not s.phase or not R.ScenarioById[s.scenarioId or "defense"] then return end
    if version==1 then migrateLosses(s) end
    if version<3 then migrateRoster(s) end
    if version<4 then updateFieldwork(s) end
    if version<6 then migrateScore(s) end
    recoverRuins(s)
    if formerOwner and (s.phase=="won" or s.phase=="lost") then
        s.resultOwner=s.resultOwner or formerOwner
    end
    return s
end

local function loadBattles()
    local db=RiftWatchDB
    if type(db)~="table" or type(db.version)~="number" or db.version<1 or db.version>dbVersion
        or db.version~=math.floor(db.version) then return end
    local current=restoreMission(db.mission,db.version,db.owner)
    if db.owner then db.activeSlotOwner=db.owner end
    if db.version<7 then
        local owners={}
        for owner in pairs(db.characters or {}) do owners[#owners+1]=owner end
        table.sort(owners)
        local backups={}
        for _,owner in ipairs(owners) do
            local old=restoreMission(db.characters[owner],db.version,owner)
            if old then
                if not current then current,db.activeSlotOwner=old,owner
                else backups[#backups+1]={owner=owner,mission=old} end
            end
        end
        if #backups>0 then db.legacyBattles=backups end
        db.owner,db.characters=nil,nil
    end
    if current then bind(current)
    elseif not db.deferredResults then RiftWatchDB=nil end
end

-- Extra simultaneous saves predating the shared board are kept in numbered slots.
-- Swapping an unfinished board into a slot preserves it, even across a logout.
function R.ResumeLegacyBattle(index)
    local db=RiftWatchDB
    local slots=db and db.legacyBattles
    local entry=slots and slots[index]
    if not entry then return false end
    local current=R.state
    if current and current.phase~="won" and current.phase~="lost" then
        slots[index]={owner=db.activeSlotOwner,mission=current}
    else
        table.remove(slots,index)
    end
    db.activeSlotOwner=entry.owner
    bind(entry.mission)
    return true
end

local function restoreRewards(key)
    if not key and (UnitFullName or UnitName) then return false end
    if key and R.FlushDeferredResults then R.FlushDeferredResults(key) end
    local s=R.state
    if s and R.Workshop and s.pod and s.pod.status=="collected" then R.Workshop.ClaimCrystal(s) end
    if s and not s.trial and R.Collection and (s.ratingVersion or 0)>=5 then
        R.Collection.PrepareBattle(s)
        if s.pod and s.pod.status=="collected" then R.Collection.GrantCrystal(s) end
    end
    if s and s.phase=="won" and s.difficulty=="heroic" and not s.trial
        and (s.victoryRecorded or s.leaderRecorded) and R.Leaders then
        R.Leaders.RecordVictory(s.scenarioId or "defense","heroic")
    end
    if s and R.RecordFinishedBattle then R.RecordFinishedBattle(s) end
    if key and R.Collection then
        local _,reason=R.Collection.Ready()
        return reason~="not-ready"
    end
    return true
end

loader:SetScript("OnEvent", function(self, event, addon)
    if event=="PLAYER_LOGIN" or event=="PLAYER_ENTERING_WORLD" then
        if restoreRewards(R.CharacterKey()) then
            self:UnregisterEvent("PLAYER_LOGIN")
            self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        end
        return
    end
    if addon ~= "RiftWatch" then return end
    loadBattles()
    restoreRewards(R.CharacterKey())
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("PLAYER_LOGIN")
    self:UnregisterEvent("ADDON_LOADED")
end)
