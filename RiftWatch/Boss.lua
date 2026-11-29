local R = RiftWatch

function R.BossSetup(s)
    local z = s.scenario
    local hallPos = z.groups[1][1]
    local boss = R.AddUnit(s,"boss",z.groups[2][1],"enemy")
    local heroic = s.difficulty=="heroic"
    local updated = s.balanceVersion == 2
    boss.hp = (heroic and 7 or 5) + (updated and 4 or 0)
    boss.maxHp,boss.attackDamage = boss.hp,heroic and 2 or 1
    if updated and heroic then
        boss.silkAnchor = true
        if s.layout=="rw_finale_1" or s.layout=="rw_finale_2" then
            z.heroicFirstWave = 1
        end
    end
    z.hallPos,z.bossId = hallPos,boss.id
    z.props[hallPos] = {kind="hall",hp=4,maxHp=4}
end

function R.TryBossSilkAnchor(s, boss, destination)
    if not boss.silkAnchor or boss.hp <= 0 or s.terrain[destination] ~= "water" then return false end
    boss.silkAnchor = false
    boss.intent = nil
    R.BreakWeb(s, boss)
    R.Log(s, "Страховочная нить удерживает Прядильщицу на берегу. Она получает 2 урона и пропускает удар.")
    R.DamageUnit(s, boss, 2)
    if R.Record and not s.previewLines then R.Record(s, {kind="impact", id=boss.id, pos=boss.pos}) end
    return true
end

function R.BossThreats(u,dir)
    local first = R.Step(u.pos,dir)
    if not first then return {} end
    return {first,R.Step(first,dir)}
end

function R.BossObjectives(s)
    local z = s.scenario
    local hall = z.props[z.hallPos]
    local boss = s.units[z.bossId]
    local dead = boss.hp==0
    local label = (hall and ("Ратуша "..hall.hp.."/"..hall.maxHp) or "Ратуша разрушена")
        .." / "..(dead and "Прядильщица повержена" or "Прядильщица "..boss.hp.."/"..boss.maxHp)
    return label,(hall and 1 or 0)+(dead and 1 or 0)
end

function R.BossHallHit(s,pos,prop,amount)
    local defense = s.gridDefense or R.BaseGridDefense
    if s.previewLines and defense>=100 then
        R.Log(s,"Ратуша гарантированно выдержит удар.")
        return true
    end
    if not s.previewLines and R.Roll(s,100)<=defense then
        R.Log(s,"Каменная ратуша выдержала удар.")
        return true
    end
    prop.hp=math.max(0,prop.hp-amount)
    if s.previewLines then
        local warning=(prop.hp>0 and "Ратуша может потерять прочность до "..prop.hp.."/"..prop.maxHp
            or "Ратуша может быть разрушена")
        R.Log(s,warning..". Шанс выдержать удар: "..defense.."%.")
        if defense<=0 and prop.hp==0 then s.phase="lost" end
        return true
    end
    if prop.hp>0 then
        R.Log(s,"Ратуша под ударом. Прочность "..prop.hp.."/"..prop.maxHp..".")
    else
        local z=s.scenario
        z.props[pos],z.sites[pos] = nil,"hallRuins"
        s.ruins=s.ruins or {}
        s.ruins[pos]=true
        R.Log(s,"Ратуша разрушена.")
        s.phase,s.reputation,s.scenarioSuccess = "lost",0,false
        s.defeatReason="Ратуша разрушена."
    end
    return true
end
