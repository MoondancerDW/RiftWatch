local R = RiftWatch

local function targetCell(s, u, dir)
    if u.kind == "firefly" then return R.ShotEnd(s, u.pos, dir) end
    return R.Step(u.pos, dir)
end

function R.Threats(s, u)
    if not u or not u.pos or u.removed or u.hp <= 0 or not u.intent or s.smoke[u.pos]
        or (s.terrain[u.pos] == "water" and not u.flying) then return {} end
    if u.kind=="boss" then return R.BossThreats(u,u.intent.dir) end
    local target = targetCell(s, u, u.intent.dir)
    return target and {target} or {}
end

function R.ThreatDamage(s, u, pos)
    for _,target in ipairs(R.Threats(s,u)) do
        if target==pos then return R.EnemyDamage(u) end
    end
    return 0
end

function R.EnemyDamage(u)
    return u.attackDamage or (u.elite and 2 or 1)
end

function R.IsWebbed(s, u)
    if not u or not u.pos then return false end
    for _, enemy in ipairs(s.units) do
        if enemy.hp > 0 and enemy.webId == u.id and R.Threats(s, enemy)[1] == u.pos then return true end
    end
    return false
end

-- Position-bound silk covers a structure. Silk on a mobile unit follows its
-- identity until either endpoint moves, dies or the attack is cancelled.
function R.WebAt(s,p,u)
    if not p then return end
    for _,enemy in ipairs(s.units) do
        if ((u and u.hp>0 and enemy.webId==u.id) or
            (enemy.webPos==p and (s.buildings[p] or R.ScenarioSupportProp(s,p)))) and
            R.Threats(s,enemy)[1]==p then return enemy end
    end
end

-- Displacing either end breaks this particular web, even if the unit is pushed back later.
function R.BreakWeb(s, unit)
    for _, enemy in ipairs(s.units) do
        if enemy == unit or enemy.webId == unit.id then enemy.webId,enemy.webPos = nil,nil end
    end
end

local function targetKind(s, p)
    if not p then return end
    local unit = R.UnitAt(s, p)
    if unit then
        if unit.hp <= 0 or unit.team=="obstacle" then return end
        return unit.team == "enemy" and "enemy" or "mech"
    end
    if s.buildings[p] then return "house" end
    if R.ScenarioTarget(s, p) then return "objective" end
end

local function locationRisk(s, u, p, earlier)
    if s.pod and s.pod.status == "field" and s.pod.pos == p then return 6 end
    local hazard = s.scenario and s.scenario.hazards[p]
    if hazard=="strike" or hazard=="exhaust" or
        (not u.flying and (hazard=="water" or s.terrain[p]=="water" or s.terrain[p]=="chasm"))
    then return 5 end
    for _,ally in ipairs(earlier) do
        -- A projectile can be intercepted by our candidate position.
        for _,target in ipairs(R.Threats(s,ally)) do
            if target==p then return 4 end
        end
    end
    if s.queued[p] or (s.fire[p] and not u.burning) then return 3 end
    local x, y = (p-1)%8, math.floor((p-1)/8)
    if s.smoke[p] or ((x==0 or x==7) and (y==0 or y==7)) then return 1 end
    return 0
end

local function advanceValue(u, p, targets, mechs)
    local x, y = (p-1)%8, math.floor((p-1)/8)
    local open = math.min(x,7-x,y,7-y)>0 and 6 or 0
    local focus = u.kind=="psion" and mechs or targets
    local distance = 15
    for _,q in ipairs(focus) do distance=math.min(distance,R.Distance(p,q)) end
    if u.kind=="psion" then return open+math.min(distance,6) end
    if u.kind=="firefly" then return open end
    return open+15-distance
end

local function bossAssault(s,u,dir)
    local aim, value, best = nil,0,0
    for _,p in ipairs(R.BossThreats(u,dir)) do
        local kind = targetKind(s,p)
        if kind=="enemy" then value=value-4
        elseif kind then
            local weight=p==s.scenario.hallPos and 5 or 3
            value=value+weight
            if weight>best then aim,best=p,weight end
        end
    end
    if value>0 then return aim,value end
end

-- Rank eligible attacks and approaches separately. An extra point for a
-- comfortable firing tile should never outweigh a real target.
local function conditions(s, u, reachable)
    local assaults, approaches = {}, {}
    local targets, mechs, earlier = {}, {}, {}
    for p=1,64 do
        local kind=targetKind(s,p)
        if kind and kind~="enemy" then targets[#targets+1]=p end
        if kind=="mech" then mechs[#mechs+1]=p end
    end
    for _,ally in ipairs(s.units) do
        if ally~=u and ally.team=="enemy" and ally.intent then earlier[#earlier+1]=ally end
    end
    local start = u.pos
    for p=1,64 do
        if reachable[p] then
            u.pos=p
            local risk=locationRisk(s,u,p,earlier)
            local repeatPosition=u.previousPosition==p and 1 or 0
            approaches[#approaches+1]={pos=p,risk=risk,value=advanceValue(u,p,targets,mechs)-repeatPosition}
            if u.kind~="psion" and not s.smoke[p] and (s.terrain[p]~="water" or u.flying) then
                for dir=1,4 do
                    local aim, bonus
                    if u.kind=="boss" then aim,bonus=bossAssault(s,u,dir)
                    else aim=targetCell(s,u,dir) end
                    local kind=targetKind(s,aim)
                    -- A blocked shot hits the blocker, so a dead chassis or
                    -- friendly cannot be treated as a target beyond it.
                    if kind and kind~="enemy" then
                        local repeatTarget=u.previousTarget==aim and 2 or 0
                        assaults[#assaults+1]={pos=p,dir=dir,target=aim,kind=kind,risk=risk,value=12+(bonus or 0)-repeatTarget-repeatPosition}
                    end
                end
            end
        end
    end
    u.pos=start
    return assaults,approaches
end

local function pickOrder(s, u, options, risk, useSecond)
    local best, nextBest = -math.huge,-math.huge
    local winners, alternates = {}, {}
    for _,option in ipairs(options) do
        if option.risk==risk then
            local score=option.value
            if score>best then
                nextBest,alternates=best,winners
                best,winners=score,{option}
            elseif score==best then
                winners[#winners+1]=option
            elseif score>nextBest then
                nextBest,alternates=score,{option}
            elseif score==nextBest then
                alternates[#alternates+1]=option
            end
        end
    end
    if #winners==0 then return end
    -- Enemy choices have their own stream. Varying the number of possible
    -- moves cannot also change grid-defense rolls or reinforcement draws.
    local draw={rng=1+((s.seed or s.rng or 1)*104729+(s.turn or 1)*14699+u.id*3571)%2147483646}
    if useSecond and #alternates>0 and R.Roll(draw,5)==1 then winners=alternates end
    return winners[R.Roll(draw,#winners)]
end

function R.ChooseEnemyAction(s, u, parents)
    local reachable=R.Reachable(s,u,parents)
    reachable[u.pos]=true
    local assaults, approaches=conditions(s,u,reachable)
    local risk=approaches[1].risk
    for _,option in ipairs(approaches) do risk=math.min(risk,option.risk) end
    return pickOrder(s,u,assaults,risk,true) or pickOrder(s,u,approaches,risk,false)
end

local function planEnemy(s, u, ordinal)
    local start = u.pos
    local parents = R.Record and {}
    local order=R.ChooseEnemyAction(s,u,parents)
    local bestPos,bestDir=order.pos,order.dir
    u.pos=bestPos
    R.RecordMove(s, u, start, parents)
    R.Land(s, u, start ~= bestPos)
    u.intent, u.webId, u.webPos, u.previousTarget = nil, nil, nil, nil
    u.previousPosition=bestPos
    if bestDir and u.hp > 0 then
        local target = u.kind=="boss" and order.target or targetCell(s,u,bestDir)
        u.intent = {dir = bestDir, range = R.Distance(bestPos, target)}
        u.previousTarget = target
        if R.Record then R.Record(s, {kind="intent", id=u.id, from=bestPos, to=target,
            dir=bestDir, ordinal=ordinal, role="attack"}) end
        local victim = R.UnitAt(s, target)
        if u.kind == "scorpion" and victim and victim.team == "mech" and victim.hp > 0 then
            u.webId = victim.id
            if R.Record then R.Record(s, {kind="web", id=u.id, from=bestPos, to=target, victim=victim.id}) end
        elseif u.kind=="scorpion" and (s.buildings[target] or R.ScenarioSupportProp(s,target)) then
            u.webPos=target
            if R.Record then R.Record(s,{kind="web",id=u.id,from=bestPos,to=target,building=s.buildings[target]~=nil}) end
        end
        return true
    elseif u.hp > 0 and R.Record then
        R.Record(s, {kind="intent", id=u.id, from=bestPos, role=u.kind=="psion" and "aura" or "guard"})
    end
end

local function canEmerge(s, p)
    local terrain = s.terrain[p]
    return (terrain == "ground" or terrain == "forest" or terrain == "ice" or terrain == "sand")
        and not (R.ScenarioSolid and R.ScenarioSolid(s, p))
end

local function placeWarnings(s)
    if s.turn >= s.turns then
        s.spawns, s.queued = {}, {}
        if s.queuedElites then s.queuedElites={} end
        return
    end
    local living, counts, hasElite = 0, {}, false
    for _, u in ipairs(s.units) do
        if u.team == "enemy" and u.hp > 0 then
            living = living + 1
            counts[u.kind] = (counts[u.kind] or 0) + 1
            hasElite = hasElite or u.elite
        end
    end
    for p, kind in pairs(s.queued) do
        counts[kind] = (counts[kind] or 0) + 1
        hasElite = hasElite or (s.queuedElites and s.queuedElites[p])
    end
    local rule = R.ScenarioById[s.scenarioId or "defense"]
    local waves = rule and rule.waves
    local quota = waves and waves[(s.turn-1)%#waves+1] or (s.turn%2 == 1 and 2 or 3)
    if living <= 2 then quota = 3 end
    if s.balanceVersion == 2 and rule then
        if s.difficulty == "normal" and rule.normalWaves then
            quota = rule.normalWaves[s.turn]
        elseif s.difficulty == "heroic" and s.turn == 1 then
            local limit = (s.scenario and s.scenario.heroicFirstWave) or rule.heroicFirstWave
            if limit then quota = math.min(quota, limit) end
        end
    end
    quota = math.min(quota, 6 - living - #s.spawns)
    local free = {}
    for _, p in ipairs(s.spawnPool) do
        local pod = s.pod
        if canEmerge(s,p) and not s.queued[p] and not R.UnitAt(s, p)
            and not (pod and pod.pos == p and pod.status == "field")
            and not (R.ScenarioBlocksSpawn and R.ScenarioBlocksSpawn(s, p)) then
            free[#free + 1] = p
        end
    end
    local function roll(n) return R.Roll(s, n) end
    for _ = 1, math.min(#free, quota) do
        local p = table.remove(free, roll(#free))
        local kind = R.DrawEnemy(s.enemyBag, counts, roll, s)
        s.spawns[#s.spawns + 1], s.queued[p] = p, kind
        counts[kind] = (counts[kind] or 0) + 1
        if s.queuedElites then
            local elite=R.DrawElite(s,kind,roll,hasElite)
            s.queuedElites[p]=elite
            hasElite=hasElite or elite
        end
        if R.Record then R.Record(s, {kind="fissure", pos=p}) end
    end
end

-- A standalone battle is the first of the four candidate missions on Archive.
-- Choose before deployment with a separate stream: moving pilots cannot reroll it.
function R.PlanCrystal(s)
    s.crystalPlanned = true
    local salt=0
    local id=s.scenarioId or "defense"
    if id~="defense" then
        for i=1,#id do salt=(salt*131+id:byte(i))%2147483647 end
    end
    local draw = {rng = 1+(s.seed*16807+salt-1)%2147483646}
    if s.crystalChance~=nil then
        if not s.crystalRoll or s.crystalRoll>s.crystalChance then return end
    elseif R.Roll(draw, 4) ~= 1 then return end
    local zones = {{}, {}, {}}
    for p=1,64 do
        local x,y=(p-1)%8+1,math.floor((p-1)/8)+1
        local middle=x>=2 and x<=7
        local terrain=s.terrain[p]
        local site=s.scenario.sites[p]
        if not (middle and y>=5 and y<=7) and not s.deploy[p] and
            (terrain=="ground" or terrain=="forest" or terrain=="sand") and
            not R.ScenarioSolid(s,p) and site~="rail" and site~="mine" and not R.UnitAt(s,p) then
            local group=middle and (y==3 or y==4) and 1 or (middle and y==2 and 2 or 3)
            table.insert(zones[group],p)
        end
    end
    for _,zone in ipairs(zones) do
        if #zone>0 then
            s.pod={status="incoming",pos=zone[R.Roll(draw,#zone)],drift=R.Roll(draw,2)==1 and -1 or 1}
            return
        end
    end
end

function R.BeginTurn(s)
    if s.turn==1 then
        if not s.crystalPlanned and not s.pod then R.PlanCrystal(s) end
        if s.pod and s.pod.status=="incoming" then
            s.pod.status="field"
            R.Log(s,R.CrystalName.." упал на поле.")
            if R.Record then R.Record(s,{kind="crystalFall",pos=s.pod.pos,drift=s.pod.drift}) end
        end
    end
    for _, u in ipairs(s.units) do
        u.moved, u.acted, u.webId, u.webPos, u.intent = nil, nil, nil, nil, nil
    end
    if R.ScenarioStartTurn then R.ScenarioStartTurn(s) end
    local ordinal = 1
    for _, u in ipairs(s.units) do
        if u.team == "enemy" and u.hp > 0 and u.pos and not u.removed and planEnemy(s, u, ordinal) then
            ordinal = ordinal + 1
        end
    end
    placeWarnings(s)
    s.undoMoves = nil
    R.Log(s, "Ход " .. s.turn .. " из " .. s.turns .. ". Приказы роя раскрыты.")
    if not s.resetUsed then R.Checkpoint(s) end
end

local function consumeWarning(s,p)
    local kind,elite=s.queued[p],s.queuedElites and s.queuedElites[p]
    s.queued[p]=nil
    if s.queuedElites then s.queuedElites[p]=nil end
    for i,position in ipairs(s.spawns) do
        if position==p then table.remove(s.spawns,i); break end
    end
    return kind,elite
end

local function emergeAt(s,p)
    local blocker = R.UnitAt(s,p)
    local crew = R.ScenarioSupportProp(s,p)
    if crew then
        s.blocked=s.blocked+1
        R.Log(s,"Расчёт удерживает выход роя.")
        R.ScenarioHit(s,p,1)
        if R.Record then R.Record(s,{kind="impact",pos=p,style="blockedExit"}) end
    elseif not canEmerge(s,p) then
        consumeWarning(s,p)
    elseif blocker then
        s.blocked=s.blocked+1
        R.Log(s,R.Names[blocker.kind].." блокирует выход роя.")
        R.DamageUnit(s,blocker,1)
        if R.Record then R.Record(s,{kind="impact",id=blocker.id,pos=p,style="blockedExit"}) end
    else
        local kind,elite=consumeWarning(s,p)
        local u=R.AddUnit(s,kind,p,"enemy",elite)
        R.RefreshAura(s)
        if R.Record then R.Record(s,{kind="emerge",id=u.id,pos=p}) end
        R.Land(s,u,true)
    end
end

local function emergence(s)
    -- An explosion can close a fissure while another fissure is resolving.
    -- Walk the promised order and check the live queue before each emergence.
    for _,p in ipairs({unpack(s.spawns)}) do
        if s.queued[p] then emergeAt(s,p) end
        if s.phase=="lost" then break end
    end
end

local attacks = {firefly="spit", hornet="sting"}

local function enemyStrike(s, enemy, ordinal)
    for _, target in ipairs(R.Threats(s,enemy)) do
        if R.Record then
            R.Record(s,{kind="strike",id=enemy.id,from=enemy.pos,to=target,
                style=attacks[enemy.kind] or "melee",ordinal=ordinal})
        end
        R.Hit(s,target,R.EnemyDamage(enemy),nil,nil,nil,true)
        if s.phase=="lost" then break end
    end
end

local function burningDamage(s)
    for _, u in ipairs(s.units) do
        if u.hp > 0 and u.burning then
            R.DamageUnit(s, u, 1)
            if R.Record then R.Record(s, {kind="impact", id=u.id, pos=u.pos, style="fireTick"}) end
        end
    end
    R.ScenarioSupportFire(s)
end

local function resolveIntents(s,ordinals)
    for _, enemy in ipairs(s.units) do
        enemyStrike(s, enemy, ordinals[enemy.id])
        enemy.intent, enemy.webId, enemy.webPos = nil, nil, nil
        if s.phase == "lost" then return true end
    end
end

local function resolveEmergence(s)
    emergence(s)
    if R.ScenarioAfterWaves then R.ScenarioAfterWaves(s) end
end

-- The order panel and the resolver read the same phase sequence.
R.EndTurnStages = {
    {key="fire",run=burningDamage},
    {key="environment",run=function(s) R.ScenarioBeforeStrikes(s) end},
    {key="enemies",run=resolveIntents},
    {key="mission",run=function(s) R.ScenarioAfterStrikes(s) end},
    {key="emergence",run=resolveEmergence},
}

function R.EndTurn(s)
    if s.phase ~= "player" then return false, "Сейчас нельзя завершить ход." end
    s.undoMoves = nil
    -- Casualties before a strike must not renumber the surviving attackers.
    local ordinals,count={},0
    for _,u in ipairs(s.units) do
        if u.team=="enemy" and u.hp>0 and u.pos and u.intent then
            count=count+1
            ordinals[u.id]=count
        end
    end
    for _,stage in ipairs(R.EndTurnStages) do
        stage.run(s,ordinals)
        if s.phase=="lost" then return true end
    end
    local mobile = false
    for i = 1, 3 do if s.units[i].hp > 0 then mobile = true end end
    if not mobile or s.turn == s.turns then
        local survived = s.turn == s.turns
        if survived and s.scenarioId=="finale" then
            local _,reward = R.BossObjectives(s)
            if reward<2 then
                survived=false
                s.defeatReason="Прядильщица пережила последний ход."
            end
        end
        local retreating={}
        if survived then
            for _,enemy in ipairs(s.units) do
                if enemy.team=="enemy" and enemy.hp>0 and enemy.pos and not enemy.removed then
                    retreating[#retreating+1]=enemy.id
                end
            end
            if #retreating>0 then
                if R.Record then R.Record(s,{kind="retreat",units=retreating}) end
            end
        end
        s.phase = survived and "won" or "lost"
        s.checkpoint, s.spawns, s.queued = nil, {}, {}
        if s.queuedElites then s.queuedElites={} end
        if R.ScenarioFinish then s.reputation = R.ScenarioFinish(s, survived)
        else s.reputation = (survived and s.blocked >= 3) and 1 or 0 end
        if not survived then
            R.Log(s,s.defeatReason or "Все три машины выведены из строя. Отряд эвакуирован.")
        else
            R.Log(s, "Рой отступил. Поселение удержано.")
            for _,id in ipairs(retreating) do s.units[id].removed=true end
            if s.reputation > 0 then R.Log(s, "Награда за цель: репутация +" .. s.reputation .. ".") end
            if s.pod and s.pod.status == "field" then
                if s.workshopBattleId and R.Workshop then
                    R.Workshop.Finish(s)
                    R.Log(s, s.workshopCrystal=="stored" and "Уцелевший кристалл отправлен в запас." or "Запас кристаллов полон.")
                end
                s.pod.status = "missed"
                if not s.workshopBattleId then R.Log(s, "Кристалл остался на поле.") end
            end
        end
        return true
    end
    s.turn = s.turn + 1
    R.BeginTurn(s)
    return true
end
