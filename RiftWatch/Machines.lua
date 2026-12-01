local R=RiftWatch
local M={}
R.Machines=M

M.Specs={
    combat={name="Осадный голем",hp=3,move=3},
    cannon={name="Паровой танк",hp=3,move=3},
    artillery={name="Мортирный расчёт",hp=2,move=3},
    boulder={name="Камнемёт",hp=2,move=3},
    hook={name="Гарпунный танк",hp=3,move=3,armor=true},
    judo={name="Голем-борец",hp=3,move=4,armor=true},
}

for kind, spec in pairs(M.Specs) do R.Names[kind]=spec.name end
R.Names.boulderRock="Валун"

function M.ApplyTeam(s,team)
    if type(team)~="table" or #team~=3 then return false,"В отряде должно быть три машины." end
    for i=1,3 do
        if not M.Specs[team[i]] then return false,"Неизвестная машина." end
    end
    for i=1,3 do
        local u=s.units[i]
        local spec=M.Specs[team[i]]
        u.kind,u.hp,u.maxHp,u.move=team[i],spec.hp,spec.hp,spec.move
        u.armor,u.attackMode=spec.armor,nil
    end
    return true
end

function M.IsCharged(s,id)
    local u=s and s.units and s.units[id]
    return not not (u and u.team=="mech" and M.Specs[u.kind] and s.chargedSlots and s.chargedSlots[id])
end

function M.SetAttackMode(s,id,mode)
    local u=s and s.units and s.units[id]
    if not u or u.team~="mech" or u.hp<=0 or u.acted or s.phase~="player" then
        return false,"Сейчас нельзя изменить режим орудия."
    end
    if mode~="normal" and mode~="charged" then return false,"Неизвестный режим орудия." end
    if mode=="charged" and not M.IsCharged(s,id) then return false,"Для машины не выбран заряженный осколок." end
    u.attackMode=mode=="charged" and "charged" or nil
    return true
end

function M.ChargedMode(s,u)
    return u.attackMode=="charged" and M.IsCharged(s,u.id)
end

function M.Opposite(dir)
    return (dir+1)%4+1
end

function M.SideDirections(dir)
    return dir%4+1,(dir+2)%4+1
end

function M.ThrowLandings(s,u,target)
    local dir=R.Direction(u.pos,target)
    if not dir or R.Distance(u.pos,target)~=1 then return {} end
    local victim=R.UnitAt(s,target)
    if not victim or victim.hp<=0 or victim.immovable then return {} end
    local directions
    if M.ChargedMode(s,u) then directions={M.SideDirections(dir)}
    else directions={M.Opposite(dir)} end
    local landings={}
    for _,side in ipairs(directions) do
        local p=R.Step(u.pos,side)
        if p and not R.TileSolid(s,p) and not R.UnitAt(s,p) then landings[#landings+1]=p end
    end
    return landings
end

-- A second click is used only when a charged throw can land in two places.
function M.AttackOptions(s,id,target)
    local u=s and s.units and s.units[id]
    if not u or u.kind~="judo" or not M.ChargedMode(s,u) or not R.AttackTargets(s,u)[target] then return {} end
    return M.ThrowLandings(s,u,target)
end
