local R = RiftWatch
local Workshop = {}
R.Workshop = Workshop

local inventoryLimit, chargesPerCrystal = 3, 3
local starters = {"combat", "cannon", "artillery"}

local trials = {
    sluice = {
        id="sluice", scenarioId="sluice", difficulty="normal", machine="boulder",
        title="Испытание Камнемёта", seed=1428623,
        team={"combat","cannon","boulder"}, deployment={36,44,43},
        description="Камнемёт бьёт навесом. Вражеская цель получает урон, а соседей по бокам отбрасывает.",
        objective="Победите, разрушьте плотину и получите не больше 3 урона по машинам.",
    },
    convoy = {
        id="convoy", scenarioId="convoy", difficulty="normal", machine="hook",
        title="Испытание Гарпуна", seed=1428806,
        team={"combat","hook","artillery"}, deployment={35,37,52},
        description="Гарпун подтягивает подвижную цель к себе. За неподвижную преграду машина цепляется сама.",
        objective="Гарпуном уберите силитида с ближайшего перегона и доставьте поезд до станции.",
    },
    mines = {
        id="mines", scenarioId="mines", difficulty="normal", machine="judo",
        title="Испытание Голема-борца", seed=1428623,
        team={"judo","cannon","artillery"}, deployment={36,35,51},
        description="Голем-борец перебрасывает соседа через себя. Для броска нужна свободная клетка за спиной.",
        objective="Перебросьте силитида на взрывную руну и победите.",
    },
}

local trialMachines={}
for _,spec in pairs(trials) do trialMachines[spec.machine]=true end

local cheatCodes={
    ["0451"]=true, ["1337"]=true, ["1488"]=true,
    iseedeadpeople=true, iddqd=true, whosyourdaddy=true,
}
local cheatMessages={
    "Открыт «Последний рубеж» на нормальной сложности.",
    "Открыты Камнемёт, Гарпунный танк и Голем-борец.",
    "Открыт «Последний рубеж» на героической сложности.",
}

local skinRewards = {
    defense={kind="cannon",skin="obsidian"},
    specimen={kind="hook",skin="obsidian"},
    convoy={kind="hook",skin="winter"},
    beacons={kind="artillery",skin="winter"},
    reservists={kind="cannon",skin="winter"},
    skyfire={kind="combat",skin="winter"},
    battery={kind="artillery",skin="obsidian"},
    mines={kind="judo",skin="winter"},
    sluice={kind="boulder",skin="winter"},
    tide={kind="boulder",skin="obsidian"},
    finale={kind="judo",skin="obsidian"},
}
local collectionSkin={kind="combat",skin="obsidian"}
local skinSources={[collectionSkin.kind]={[collectionSkin.skin]="all"}}
local skinMapCount=0
for map,reward in pairs(skinRewards) do
    local sources=skinSources[reward.kind] or {}
    sources[reward.skin]=map
    skinSources[reward.kind]=sources
    skinMapCount=skinMapCount+1
end
Workshop.SkinNames={standard="Стандартный",winter="Зимний",obsidian="Чёрно-золотой"}

local function assignable(slot)
    return type(slot)=="number" and slot==math.floor(slot) and slot>=1 and slot<=3
end

local function shallow(source)
    local result={}
    for key,value in pairs(source) do result[key]=value end
    return result
end

local function trialCopy(spec)
    local result=shallow(spec)
    result.team=shallow(spec.team)
    result.deployment=shallow(spec.deployment)
    return result
end

local function db()
    if RiftWatchWorkshopDB==nil then
        local now=GetServerTime and GetServerTime() or time and time() or 0
        local seed=1+((now%2147483646+math.random(1,16777215))%2147483646)
        RiftWatchWorkshopDB={
            version=1, rng=seed, serial=0, origin=tostring(seed)..":"..tostring(now),
            unlocked={}, team=shallow(starters), armed={}, items={}, nextItem=0,
            grants={}, spent={}, notices={},
        }
    end
    return RiftWatchWorkshopDB
end

function Workshop.GetTrial(id)
    local spec=trials[id]
    return spec and trialCopy(spec)
end

function Workshop.Status(id)
    local spec=trials[id]
    if not spec then return end
    if db().unlocked[spec.machine] then return "completed" end
    if R.Leaders and R.Leaders.HasVictory(id) then return "available" end
    return "locked"
end

function Workshop.Start(id)
    if Workshop.Status(id)~="available" then return nil,"Испытание пока недоступно." end
    local spec=Workshop.GetTrial(id)
    return {workshop=true,trial=spec,scenarioId=id,seed=spec.seed,difficulty=spec.difficulty}
end

function Workshop.IsUnlocked(id)
    for _,machine in ipairs(starters) do if id==machine then return true end end
    local saved=db()
    return saved.unlocked[id]==true or (trialMachines[id]==true and (saved.cheatStage or 0)>=2)
end

function Workshop.SkinProgress()
    local clears=db().heroicClears or {}
    local count=0
    for map in pairs(skinRewards) do
        if clears[map] then count=count+1 end
    end
    return count,skinMapCount
end

function Workshop.SkinSource(kind,skin)
    local sources=skinSources[kind]
    return sources and sources[skin]
end

function Workshop.HasSkin(kind,skin)
    if skin=="standard" then return R.Machines.Specs[kind]~=nil end
    local source=Workshop.SkinSource(kind,skin)
    if source=="all" then
        local count,total=Workshop.SkinProgress()
        return count==total
    end
    local clears=db().heroicClears
    return source~=nil and clears~=nil and clears[source]==true
end

function Workshop.EquippedSkin(kind)
    local equipped=db().machineSkins
    local skin=equipped and equipped[kind]
    if skin and Workshop.HasSkin(kind,skin) then return skin end
end

function Workshop.SetSkin(kind,skin)
    if not R.Machines.Specs[kind] or not Workshop.IsUnlocked(kind) then
        return false,"Сначала откройте эту машину."
    end
    if not Workshop.HasSkin(kind,skin) then return false,"Этот облик ещё закрыт." end
    local saved=db()
    saved.machineSkins=saved.machineSkins or {}
    saved.machineSkins[kind]=skin~="standard" and skin or nil
    return true
end

local function recordSkinClear(s)
    local reward=skinRewards[s.scenarioId]
    if s.difficulty~="heroic" or not reward or not R.CompletedContract(s) then return end
    local saved=db()
    saved.heroicClears=saved.heroicClears or {}
    if saved.heroicClears[s.scenarioId] then return end
    saved.heroicClears[s.scenarioId]=true
    s.skinUnlocks={shallow(reward)}
    local count,total=Workshop.SkinProgress()
    if count==total then s.skinUnlocks[2]=shallow(collectionSkin) end
end

function Workshop.Team()
    return shallow(db().team)
end

function Workshop.SetMachine(slot,id)
    if not assignable(slot) or not Workshop.IsUnlocked(id) then return false,"Эта машина недоступна." end
    local saved=db()
    local team,armed=saved.team,saved.armed
    for other,machine in ipairs(team) do
        if id==machine then
            team[other],team[slot]=team[slot],id
            armed[other],armed[slot]=armed[slot],armed[other]
            return true
        end
    end
    team[slot]=id
    armed[slot]=nil
    return true
end

function Workshop.Supply()
    local saved=db()
    local rows, total={},0
    for index,item in ipairs(saved.items) do
        rows[index]=shallow(item)
        total=total+item.charges
    end
    return {
        items=#rows, charges=total, maxItems=inventoryLimit, chargesPerItem=chargesPerCrystal,
        activeCharges=rows[1] and rows[1].charges or 0, slots=shallow(saved.armed), rows=rows,
    }
end

local function selectedCount(slots)
    local count=0
    for slot=1,3 do if slots[slot] then count=count+1 end end
    return count
end

local function reserve(s,saved)
    local item=saved.items[1]
    s.chargedSlots={}
    s.workshopChargeItem=nil
    s.workshopChargeRevision=saved.chargeRevision or 0
    if not item then return end
    for slot=1,3 do
        if saved.armed[slot] and selectedCount(s.chargedSlots)<item.charges then
            s.chargedSlots[slot]=true
        end
    end
    if next(s.chargedSlots) then s.workshopChargeItem=item.id end
end

function Workshop.ToggleCharge(slot)
    if not assignable(slot) then return false,"Выберите машину в отряде." end
    local saved=db()
    if saved.armed[slot] then saved.armed[slot]=nil
    else
        local first=saved.items[1]
        if not first or selectedCount(saved.armed)>=first.charges then
            return false,"В первом кристалле нет свободных зарядов."
        end
        saved.armed[slot]=true
    end
    saved.chargeRevision=(saved.chargeRevision or 0)+1
    return true,saved.armed[slot]==true
end

local function active(s,saved)
    return s==R.state and not s.previewLines and s.workshopOrigin==saved.origin and s.workshopBattleId
end

function Workshop.Prepare(s,previous,options)
    if not options or not options.workshop then return true end
    if s.workshopOrigin or s.trial then return true end

    local raw=options.trial
    if raw then
        local id=type(raw)=="table" and raw.id or raw
        local spec=trials[id]
        if not spec or Workshop.Status(id)~="available" or s.scenarioId~=id
            or s.seed~=spec.seed or s.difficulty~=spec.difficulty then
            return false,"Это испытание сейчас недоступно."
        end
        s.trial=id
        s.workshopTeam=shallow(spec.team)
        s.workshopDeployment=shallow(spec.deployment)
        s.chargedSlots={}
        s.crystalChance=0
        return true
    end

    local saved=db()
    saved.serial=saved.serial+1
    s.workshopOrigin,s.workshopBattleId=saved.origin,saved.serial
    s.workshopTeam=shallow(saved.team)
    reserve(s,saved)
    local abandoned=previous and previous.phase~="won" and previous.phase~="lost"
    s.crystalChance=abandoned and 5 or 25
    local rng={rng=saved.rng}
    s.crystalRoll=R.Roll(rng,100)
    saved.rng=rng.rng
    return true
end

function Workshop.Commit(s)
    if s.trial or not s.workshopBattleId or s.workshopCommitted then return true end
    local saved=db()
    if not active(s,saved) then return false,"Эта высадка принадлежит другому сохранению." end
    local serial=s.workshopBattleId
    local spent=saved.spent[serial]
    if spent then
        s.chargedSlots=shallow(spent)
    else
        local first=saved.items[1]
        local count=selectedCount(s.chargedSlots or {})
        if count>0 then
            if not first or first.id~=s.workshopChargeItem or count>first.charges then
                return false,"Запас кристаллов изменился. Заново выберите заряды."
            end
            first.charges=first.charges-count
            if first.charges==0 then table.remove(saved.items,1) end
            if (saved.chargeRevision or 0)==s.workshopChargeRevision then
                saved.armed={}
            else
                local remaining=saved.items[1] and saved.items[1].charges or 0
                for slot=1,3 do
                    if saved.armed[slot] then
                        if remaining==0 then saved.armed[slot]=nil else remaining=remaining-1 end
                    end
                end
            end
        end
        saved.spent[serial]=shallow(s.chargedSlots or {})
    end
    s.workshopCommitted=true
    return true
end

local function addCrystal(saved)
    if #saved.items>=inventoryLimit then return false end
    saved.nextItem=saved.nextItem+1
    saved.items[#saved.items+1]={id=saved.nextItem,charges=chargesPerCrystal}
    return true
end

function Workshop.RedeemCode(value)
    if type(value)~="string" then return end
    local code=value:match("^%s*(.-)%s*$"):lower()
    if not cheatCodes[code] then return end

    local saved=db()
    local redeemed=saved.redeemedCodes or {}
    if redeemed[code] then return false,"Этот код уже использован." end
    local stage=(saved.cheatStage or 0)+1
    if stage==1 then R.Leaders.UnlockFinale("normal")
    elseif stage==3 then R.Leaders.UnlockFinale("heroic")
    elseif stage>3 and not addCrystal(saved) then return false,"нет места" end
    redeemed[code]=true
    saved.redeemedCodes,saved.cheatStage=redeemed,stage
    return true,"Жульничество разрешено! "..(cheatMessages[stage] or "Получен кристалл."),stage
end

local function receiveCrystal(s)
    local saved=db()
    if not active(s,saved) or not s.workshopCommitted then return false end
    local serial=s.workshopBattleId
    local prior=saved.grants[serial]
    if prior then s.workshopCrystal=prior; return false end

    local stored=addCrystal(saved)
    local state=stored and "stored" or "full"
    saved.grants[serial],s.workshopCrystal=state,state
    if not stored then return false,"full" end
    return true
end

function Workshop.ClaimCrystal(s)
    local pod=s and s.pod
    if not pod or pod.status~="collected" or not pod.collector then return false end
    return receiveCrystal(s)
end

function Workshop.TrialResult(s)
    if not s or not s.trial then return end
    local spec=trials[s.trial]
    if not spec or s.scenarioId~=s.trial then return end
    if s.trial=="sluice" then
        return s.scenario.damHP==0, (s.scoreStats.mechDamage or 0)<=3
    elseif s.trial=="convoy" then
        return s.trialAction==true, s.scenario.delivered==true
    end
    return s.trialAction==true, s.phase=="won"
end

function Workshop.Finish(s)
    if not s or s~=R.state or s.previewLines or s.phase~="won" then return false end
    if s.trial then
        local spec=trials[s.trial]
        local first,second=Workshop.TrialResult(s)
        if not spec or not first or not second then return false end
        local saved=db()
        if saved.unlocked[spec.machine] then return false end
        local alreadyAvailable=Workshop.IsUnlocked(spec.machine)
        saved.unlocked[spec.machine]=true
        if not alreadyAvailable then saved.notices[#saved.notices+1]=s.trial end
        return true,spec.machine
    end
    recordSkinClear(s)
    local pod=s.pod
    if not pod then return false end
    if pod.status=="collected" then return Workshop.ClaimCrystal(s) end
    -- The regular finish pipeline changes an unbroken field crystal to "missed".
    if pod.status=="field" or pod.status=="missed" then return receiveCrystal(s) end
    return false
end

function Workshop.Notice()
    local id=db().notices[1]
    return Workshop.GetTrial(id)
end

function Workshop.DismissNotice(id)
    local saved=db()
    local pending=saved.notices[1]
    if not pending or (id and pending~=id and trials[pending].machine~=id) then return false end
    table.remove(saved.notices,1)
    return true
end
