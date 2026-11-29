local R = RiftWatch

local function coord(pos)
    return string.char(65 + (pos - 1) % 8) .. (math.floor((pos - 1) / 8) + 1)
end

local report = R.Log

local function shallowCopy(t)
    local clone = {}
    for key, value in pairs(t) do clone[key] = value end
    return clone
end

local function copyTree(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = copyTree(item) end
    return result
end

local function solid(s, pos)
    return s.terrain[pos] == "building" or s.terrain[pos] == "mountain"
        or (R.ScenarioSolid and R.ScenarioSolid(s, pos))
end

local function actor(s, id)
    if s.phase ~= "player" then return nil, "Сейчас нельзя отдать приказ." end
    for _, u in ipairs(s.units) do
        if u.id == id and u.team == "mech" then
            if not u.pos or u.hp <= 0 then return nil, "Машина выведена из строя." end
            if u.acted then return nil, "Машина уже действовала в этом ходу." end
            return u
        end
    end
    return nil, "Выберите машину."
end

-- Search counts orthogonal steps. A friendly unit can be crossed but never
-- occupied. Flyers may cross both terrain obstacles and opposing units.
function R.Reachable(s, u, parents)
    local result = {}
    if not u or not u.pos or u.hp <= 0 then return result end
    if u.team == "mech" and (s.phase ~= "player" or u.acted or u.moved or R.IsWebbed(s, u)) then
        return result
    end
    local queue, depth = {u.pos}, {[u.pos] = 0}
    local index = 1
    while index <= #queue do
        local pos = queue[index]
        index = index + 1
        if depth[pos] < u.move then
            for dir = 1, 4 do
                local nextPos = R.Step(pos, dir)
                if nextPos and depth[nextPos] == nil then
                    local occupant = R.UnitAt(s, nextPos)
                    local terrain = s.terrain[nextPos]
                    local terrainOK = not solid(s, nextPos) and (terrain ~= "chasm" or u.flying) and
                        (terrain ~= "water" or u.team == "mech" or u.flying)
                    local allied = not occupant or occupant.team==u.team or (u.team=="support" and occupant.team=="mech")
                    local alliedCrew = (u.team=="mech" or u.team=="support") and R.ScenarioSupportProp(s,nextPos)
                    if u.flying or (terrainOK and allied) or alliedCrew then
                        queue[#queue + 1] = nextPos
                        depth[nextPos] = depth[pos] + 1
                        if parents then parents[nextPos] = pos end
                        if terrainOK and not occupant then result[nextPos] = true end
                    end
                end
            end
        end
    end
    return result
end

-- Follow the same shortest-path search used to validate the destination.
-- The origin is never enqueued twice and therefore has no predecessor.
function R.RecordMove(s, u, start, parents)
    if not R.Record or start == u.pos then return end
    local path, pos = {}, u.pos
    while pos do
        table.insert(path, 1, pos)
        pos = parents[pos]
    end
    R.Record(s, {kind=u.team=="support" and "supportMove" or "move", id=u.id,
        crew=u.team=="support" and u.kind or nil, from=start, to=u.pos, path=path})
end

function R.DamageUnit(s, u, amount)
    if u.hp <= 0 or amount <= 0 then return end
    if u.team=="mech" and s.scoreStats and not s.previewLines then
        s.scoreStats.mechDamage=s.scoreStats.mechDamage+math.min(u.hp,amount)
    end
    u.hp = math.max(0, u.hp - amount)
    local status
    if u.hp == 0 then
        u.intent, u.burning, u.webId = nil, nil, nil
        if u.kind == "psion" then R.RefreshAura(s) end
        local ending = u.team == "mech" and " выведен из строя" or u.kind == "boss" and " повержена" or " уничтожен"
        status = R.Names[u.kind] .. ending
    else
        status = R.Names[u.kind] .. ", прочность " .. u.hp .. "/" .. u.maxHp
    end
    report(s, coord(u.pos) .. " — " .. status .. ".")
    if u.hp == 0 and R.ScenarioDeath then R.ScenarioDeath(s, u) end
end

local function applySurface(s, u)
    if u.hp <= 0 then return end
    local pos = u.pos
    if s.smoke[pos] or (s.terrain[pos] == "water" and not u.flying) then
        u.burning = nil
    elseif s.terrain[pos] == "forest" and u.burning then
        s.terrain[pos], s.fire[pos] = "ground", true
        report(s, coord(pos) .. " — загорелся лес.")
    elseif s.fire[pos] and not u.burning then
        u.burning = true
        report(s, coord(pos) .. " — цель загорелась.")
    end
end

function R.Land(s, u, entered, terrainAnimated)
    local terrain = s.terrain[u.pos]
    local fall = terrain == "chasm" and not u.flying
    local drown = terrain == "water" and u.team == "enemy" and not u.flying
    if fall or drown then
        if u.hp <= 0 then
            if fall then u.removed = true end
            return
        end
        report(s, coord(u.pos) .. (fall and " — падение в пропасть." or " — противник тонет."))
        R.DamageUnit(s, u, u.hp)
        if fall then u.removed = true end
        if R.Record and not s.previewLines and not terrainAnimated then
            R.Record(s, {kind="impact", id=u.id, pos=u.pos, style=fall and "fall" or "drown"})
        end
        return true
    end
    applySurface(s, u)
    local pod = s.pod
    if u.hp > 0 and pod and pod.status == "field" and pod.pos == u.pos then
        if u.team == "mech" then
            pod.status, pod.collector = "collected", u.id
            if R.Collection and s==R.state and not s.previewLines then R.Collection.GrantCrystal(s) end
            u.hp=u.maxHp
            s.gridDefense=math.min(100,(s.gridDefense or R.BaseGridDefense)+R.CrystalGridBonus)
            report(s, coord(u.pos) .. " - Кристалл взят! Прочность машины восстановлена. Прочность строений "..s.gridDefense.."%.")
            if R.Record and not s.previewLines then R.Record(s,{kind="crystalTaken",pos=u.pos,collector=u.id}) end
        else
            pod.status = "destroyed"
            report(s, coord(u.pos) .. " - силитид разбил кристалл.")
        end
    end
    if entered and u.hp > 0 and R.ScenarioLand then R.ScenarioLand(s, u) end
end

function R.Move(s, id, pos)
    local u, err = actor(s, id)
    if not u then return false, err end
    if u.moved then return false, "Машина уже перемещалась в этом ходу." end
    if R.IsWebbed(s, u) then return false, "Паутина удерживает машину." end
    local parents = R.Record and {}
    if not R.Reachable(s, u, parents)[pos] then return false, "Клетка вне досягаемости." end
    local start = u.pos
    s.undoMoves = s.undoMoves or {}
    local undo = {id = id, pos = u.pos, burning = u.burning,
        terrain = s.terrain[pos], fire = s.fire[pos], podStatus = s.pod and s.pod.status,
        log = shallowCopy(s.log), hp = u.hp, gridDefense = s.gridDefense,
        mechDamage=s.scoreStats and s.scoreStats.mechDamage,
        collector = s.pod and s.pod.collector}
    if s.scenario then
        -- A mine can disable the mover. A charged pad can heal it and expend
        -- a charge. Undo must restore the objective as well as the pilot.
        undo.scenario, undo.units = copyTree(s.scenario), copyTree(s.units)
    end
    s.undoMoves[#s.undoMoves + 1] = undo
    u.pos, u.moved = pos, true
    R.RecordMove(s, u, start, parents)
    R.Land(s, u, true)
    return true
end

function R.UndoMove(s, id)
    if s.phase ~= "player" then return false, "Сейчас нельзя отменить движение." end
    local history = s.undoMoves
    local last = history and history[#history]
    if not last then return false, "Нет движения для отмены." end
    if last.supportFrom then
        if id then return false,"Сначала отмените движение расчёта." end
        return R.ScenarioUndoSupport(s)
    end
    if id and last.id ~= id then return false, "Сначала отмените движение последней машины." end
    local u = s.units[last.id]
    if not u then return false, "Машина недоступна." end
    s.terrain[u.pos], s.fire[u.pos] = last.terrain, last.fire
    if s.pod and last.podStatus then s.pod.status,s.pod.collector = last.podStatus,last.collector end
    if last.gridDefense then s.gridDefense=last.gridDefense end
    if s.scoreStats and last.mechDamage then s.scoreStats.mechDamage=last.mechDamage end
    if last.hp then u.hp = last.hp end
    if last.log then s.log = last.log end
    if last.units then
        s.scenario = last.scenario
        for i, saved in ipairs(last.units) do
            local current = s.units[i]
            for key in pairs(current) do current[key] = nil end
            for key, value in pairs(saved) do current[key] = value end
        end
    else
        u.pos, u.burning, u.moved = last.pos, last.burning, nil
    end
    history[#history] = nil
    return true
end

local function hitStructure(s, pos, amount)
    if R.ScenarioHit then
        local handled,customReplay=R.ScenarioHit(s,pos,amount)
        if handled then return true,customReplay end
    end
    if s.terrain[pos] == "mountain" then
        local hp = (s.mountains[pos] or 2) - 1
        if hp == 0 then
            s.terrain[pos], s.mountains[pos] = "ground", nil
        else
            s.mountains[pos] = hp
        end
        report(s, coord(pos) .. (hp == 0 and " — гора разрушена." or " — гора треснула."))
        return true
    elseif s.terrain[pos] == "building" then
        local defense = s.gridDefense or 20
        local hp = s.buildings[pos] or 1
        local loss = math.min(hp, amount)
        if s.previewLines and defense>=100 then
            report(s,coord(pos).." — квартал гарантированно выдержит удар.")
            return true
        end
        if not s.previewLines and R.Roll(s, 100) <= defense then
            report(s, coord(pos) .. " — квартал выдержал удар.")
            return true
        end
        hp = hp - loss
        local limit = s.maxLosses or 3
        s.losses = math.min(limit, (s.losses or 0) + loss)
        if hp == 0 then
            s.terrain[pos], s.buildings[pos] = "ground", nil
            s.ruins = s.ruins or {}
            s.ruins[pos] = true
        else
            s.buildings[pos] = hp
        end
        if s.previewLines then
            report(s, coord(pos) .. " — квартал может потерять " .. loss .. " прочн. Потери: "
                .. s.losses .. "/" .. limit .. ". Шанс устоять: " .. defense .. "%.")
            if defense<=0 then R.CheckResult(s) end
        else
            report(s, coord(pos) .. " — квартал потерял " .. loss .. " прочн. Потери: " .. s.losses .. "/" .. limit .. ".")
            R.CheckResult(s)
        end
        return true
    end
end

local function hitTerrain(s, pos, amount)
    if s.pod and s.pod.status == "field" and s.pod.pos == pos then
        s.pod.status = "destroyed"
        report(s, coord(pos) .. " - попадание разбило кристалл.")
    end
    local handled,customReplay=hitStructure(s,pos,amount)
    if handled then return customReplay end
    if s.terrain[pos] == "forest" then
        s.terrain[pos], s.fire[pos], s.smoke[pos] = "ground", true, nil
        report(s, coord(pos) .. " — загорелся лес.")
    elseif s.terrain[pos] == "sand" then
        s.terrain[pos], s.smoke[pos], s.fire[pos] = "ground", true, nil
        report(s, coord(pos) .. " — поднялся дым.")
    elseif s.terrain[pos] == "ice" then
        s.ice = s.ice or {}
        if (s.ice[pos] or 2) == 2 then
            s.ice[pos] = 1
            report(s, coord(pos) .. " — лёд треснул.")
        else
            s.ice[pos], s.terrain[pos] = nil, "water"
            report(s, coord(pos) .. " — лёд проломился.")
            if s.queued and s.queued[pos] then
                s.queued[pos] = nil
                if s.queuedElites then s.queuedElites[pos]=nil end
                for i, p in ipairs(s.spawns) do
                    if p == pos then table.remove(s.spawns, i); break end
                end
                report(s, coord(pos) .. " — вода затопила выход роя.")
            end
        end
    end
end

function R.BumpDamage(s,pos)
    local u=R.UnitAt(s,pos)
    if u then R.DamageUnit(s,u,1) else hitStructure(s,pos,1) end
end

local function pushUnit(s, u, dir)
    local dest = R.Step(u.pos, dir)
    if not dest then return end
    local blocker = R.UnitAt(s, dest)
    if blocker or solid(s, dest) then
        report(s, coord(u.pos) .. " — столкновение с " .. coord(dest) .. ".")
        R.DamageUnit(s, u, 1)
        R.BumpDamage(s,dest)
        if R.Record and not s.previewLines then R.Record(s, {kind="collision", id=u.id, pos=dest, from=u.pos}) end
        return
    end
    if u.silkAnchor and R.TryBossSilkAnchor(s, u, dest) then return end
    report(s, coord(u.pos) .. " -> " .. coord(dest) .. ".")
    R.BreakWeb(s, u)
    local start = u.pos
    u.pos = dest
    if R.Record and not s.previewLines then R.Record(s, {kind="push", id=u.id, from=start, to=dest}) end
    R.Land(s, u, true)
end

function R.Push(s, pos, dir)
    if not pos then return end
    local u = R.UnitAt(s, pos)
    if u then pushUnit(s, u, dir) else R.ScenarioPushSupport(s,pos,dir) end
end

-- The tile reacts after knockback: a pushed target can leave a forest
-- before it ignites. A lethal blow can still cause a collision.
function R.Hit(s, pos, amount, pushDir, sharedImpact, impactStyle)
    if not pos or amount <= 0 then return end
    local u = R.UnitAt(s, pos)
    if u then
        R.DamageUnit(s, u, amount)
        if pushDir then
            if R.Record and not s.previewLines then R.Record(s, {kind="impact", id=u.id, pos=pos, style=impactStyle}) end
            pushUnit(s, u, pushDir)
        end
    end
    local customReplay=hitTerrain(s,pos,amount)
    local landedLethally=u and u.pos==pos and R.Land(s,u)
    if R.Record and not customReplay and not landedLethally and not sharedImpact and not s.previewLines and not (pushDir and u) then
        R.Record(s, {kind="impact", id=u and u.id, pos=pos, style=impactStyle})
    end
    if pushDir and not u then R.ScenarioPushSupport(s,pos,pushDir) end
end

function R.ShotEnd(s, pos, dir)
    local target = R.Step(pos, dir)
    while target do
        local following = R.Step(target, dir)
        if not following or solid(s, target) or R.UnitAt(s, target) then return target end
        target = following
    end
end

local function weaponBlocked(s, u)
    if s.smoke[u.pos] then return "Дым блокирует оружие." end
    if s.terrain[u.pos] == "water" and not u.flying then return "Под водой оружие не работает." end
end

function R.AttackTargets(s, u)
    local targets = {}
    if s.phase ~= "player" or not u or u.team ~= "mech" or not u.pos or
        u.hp <= 0 or u.acted or weaponBlocked(s, u) then return targets end
    for dir = 1, 4 do
        local target = R.Step(u.pos, dir)
        local distance = 1
        while target do
            if u.kind ~= "artillery" or distance >= 2 then targets[target] = true end
            if u.kind == "combat" or (u.kind == "cannon" and (solid(s, target) or R.UnitAt(s, target))) then
                break
            end
            target = R.Step(target, dir)
            distance = distance + 1
        end
    end
    return targets
end

local function validatedShot(s, id, pos)
    local u, reason = actor(s, id)
    if not u then return nil, reason end
    reason = weaponBlocked(s, u)
    if reason then return nil, reason end
    if not R.AttackTargets(s, u)[pos] then return nil, "Эту клетку нельзя выбрать целью." end
    return u
end

local function fireWeapon(s, u, pos)
    local dir = R.Direction(u.pos, pos)
    local target = u.kind == "cannon" and R.ShotEnd(s, u.pos, dir) or pos
    if R.Record and not s.previewLines then
        local style = u.kind == "combat" and "melee" or u.kind
        R.Record(s, {kind="strike", id=u.id, from=u.pos, to=target, style=style})
    end
    if u.kind == "artillery" then
        report(s, "Мортирный огонь по " .. coord(pos) .. ".")
        R.Hit(s, pos, 1)
        for outward = 1, 4 do R.Push(s, R.Step(pos, outward), outward) end
    else
        local damage = u.kind == "combat" and 2 or 1
        report(s, (u.kind == "combat" and "Удар по " or "Выстрел по ") .. coord(target) .. ".")
        R.Hit(s, target, damage, dir)
    end
end

local function commit(s, u)
    s.undoMoves = nil
    u.acted = true
end

function R.Attack(s, id, pos)
    local u, err = validatedShot(s, id, pos)
    if not u then return false, err end
    local before = R.ObjectiveSnapshot(s)
    commit(s, u)
    fireWeapon(s, u, pos)
    R.ObjectiveAction(s, before, u.id)
    return true
end

function R.Repair(s, id)
    local u, err = actor(s, id)
    if not u then return false, err end
    if s.smoke[u.pos] then return false, "Дым блокирует ремонт." end
    if u.hp == u.maxHp and not u.burning and not s.fire[u.pos] then
        return false, "Машина исправна."
    end
    u.hp = math.min(u.hp + 1, u.maxHp)
    u.burning, s.fire[u.pos] = nil, nil
    commit(s, u)
    report(s, coord(u.pos) .. " — ремонт. Прочность " .. u.hp .. "/" .. u.maxHp .. ".")
    if R.Record then R.Record(s, {kind="repair", id=u.id, pos=u.pos}) end
    return true
end

-- Run the actual weapon resolver on a disposable board. Grid resistance
-- remains uncertain in the preview and consumes no random numbers.
local function previewState(s)
    local preview = {units = {}, log = {}, previewLines = {}, losses = s.losses, maxLosses = s.maxLosses, gridDefense = s.gridDefense,
        queued = shallowCopy(s.queued or {}), spawns = shallowCopy(s.spawns or {}),
        scenarioId = s.scenarioId, scenario = copyTree(s.scenario), phase = s.phase, turn = s.turn, turns = s.turns}
    if s.pod then preview.pod = shallowCopy(s.pod) end
    for p,prop in pairs(preview.scenario and preview.scenario.props or {}) do prop.previewOrigin=p end
    for _, field in ipairs({"terrain", "mountains", "buildings", "fire", "smoke"}) do
        preview[field] = shallowCopy(s[field])
    end
    if s.ice then preview.ice = shallowCopy(s.ice) end
    for i, original in ipairs(s.units) do preview.units[i] = shallowCopy(original) end
    return preview
end

local function damagedStructures(s, preview)
    local hits = {}
    for p,hp in pairs(s.buildings) do
        if (preview.buildings[p] or 0)<hp then hits[p]=true end
    end
    local remaining={}
    for p,prop in pairs(preview.scenario and preview.scenario.props or {}) do
        -- A surviving crew may be pushed to a different tile.
        remaining[prop.previewOrigin or p]=prop.hp
    end
    for p,prop in pairs(s.scenario and s.scenario.props or {}) do
        if (remaining[p] or 0)<prop.hp then hits[p]=true end
    end
    return hits
end

local function previewShot(s,id,pos)
    local u=validatedShot(s,id,pos)
    if not u then return end
    local preview=previewState(s)
    fireWeapon(preview,preview.units[u.id],pos)
    return preview
end

function R.Preview(s,id,pos)
    local preview=previewShot(s,id,pos)
    if preview then return table.concat(preview.previewLines,"\n") end
end

function R.PreviewBuildings(s,id,pos)
    local preview=previewShot(s,id,pos)
    if preview then return damagedStructures(s,preview) end
end

function R.PreviewSupportBuildings(s,source,pos)
    local preview=previewState(s)
    if R.ScenarioSupport(preview,pos,source) then return damagedStructures(s,preview) end
end
