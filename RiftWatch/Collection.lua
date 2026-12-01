-- Shared account collection with one-time imports of character journals. Catalogues/pools belong to content modules;
-- saved events store stable IDs, so a balance patch cannot reroll an old draw.
local R = RiftWatch
local C = { DataVersion = 2 }
R.Collection = C

local catalogue, pools = {}, {}
local starters = {"combat","cannon","artillery"}
local kinds = {machine=true, pilot=true, artifact=true}
local loaded, cachedDB, cachedState, cachedActor, cachedLegacy, cachedSeal, cachedSize
local limit = 2147483647

local function integer(n, minimum, maximum)
    return type(n)=="number" and n>=minimum and n<=maximum and n==math.floor(n)
end

local function id(value, size)
    return type(value)=="string" and #value>0 and #value<=size and value:match("^[a-z0-9_.%-]+$")~=nil
end

local function key(value, size)
    return type(value)=="string" and #value>0 and #value<=size and not value:find("[%c|]")
end

-- A small integrity check for hand edits and truncated writes, not a secret.
local function hash(s)
    local n=5381
    for i=1,#s do n=(n*131+s:byte(i))%limit end
    return n
end

local function digest(s) return ("%08x"):format(hash(s)) end
local function footer(origin,owner) return digest("RiftWatch:1:"..owner..":"..origin) end
local function envelope(previous, index, row)
    return digest(previous.."|"..index.."|"..row)
end

local function fields(text, delimiter)
    local result={}
    for value in (text..delimiter):gmatch("(.-)"..delimiter) do result[#result+1]=value end
    return result
end

local function instance(origin, serial, def)
    local stem="c."..origin.."."..serial
    return stem.."."..digest(stem..":"..def)
end

local function describe(uid, def)
    local spec=catalogue[def]
    return {uid=uid,id=def,kind=spec and spec.kind,tradable=spec and spec.tradable or false}
end

local function manifest(text)
    local result={}
    for entry in text:gmatch("[^,]+") do
        local uid,def=entry:match("^([^=]+)=(.+)$")
        assert(uid and def)
        result[#result+1]={uid=uid,id=def}
    end
    return result
end

-- This stream belongs only to draws. Displaying odds, reserving a card, granting
-- tickets and repeating an already processed request cannot advance it.
local function advanceDraw(rng) return (rng*48271)%limit end

local function newState(origin)
    return {rng=1+hash(origin..":draws")%(limit-1), tickets=0, draws=0, battles=0, grants={}, receipts={}, cards={}, slots={{},{},{}},
        trades={}, reserved={}, characterGrants={}, armed={}, imports={}, pending={},
        legacyReceipts={}, sharedReceipts={}, selected={{},{},{}}}
end

-- Replay uses the definitions captured by the event. It never consults today's
-- pool weights or revalidates an old card against today's published catalogue.
local recover

-- Replay a verified character journal at the time it joined this account. Keep
-- old card IDs and reservations intact, even when its catalogue is unavailable.
local function merge(s, db, origin, actor, seal)
    local old=db.imports[origin]
    assert(old and old.origin==origin and old.version==1 and old.owner==digest(actor) and old.seal==seal)
    assert(origin~=db.origin and not s.imports[origin])
    local previous=recover(old)
    local balance=s.tickets+previous.tickets
    for token,amount in pairs(previous.grants) do
        local source,claim=token:match("^([^|]+)|(.+)$")
        local map,entry=s.characterGrants,actor.."|"..token
        if source=="battle" then map,entry=s.grants,token end
        if map[entry] then
            assert(map[entry]==amount)
            balance=balance-amount
        else map[entry]=amount end
    end
    local receipts=s.legacyReceipts[actor] or {}
    s.legacyReceipts[actor]=receipts
    for request,card in pairs(previous.receipts) do
        assert(not receipts[request] or receipts[request].uid==card.uid)
        receipts[request]=card
        local shared=s.sharedReceipts[request]
        if shared==nil then s.sharedReceipts[request]=card
        elseif shared and shared.uid~=card.uid then s.sharedReceipts[request]=false end
    end
    for uid,def in pairs(previous.cards) do
        assert(not s.cards[uid] and not s.reserved[uid])
        s.cards[uid]=def
    end
    for tx,trade in pairs(previous.trades) do
        local prior=s.trades[tx]
        assert(not prior or (prior.phase~="locked" and prior.phase==trade.phase))
        s.trades[tx]=trade
    end
    for uid,tx in pairs(previous.reserved) do
        assert(not s.reserved[uid])
        s.reserved[uid]=tx
    end
    for i,slot in ipairs(previous.slots) do
        for kind,uid in pairs(slot) do
            if not s.selected[i][kind] and not s.slots[i][kind] then s.slots[i][kind]=uid end
        end
    end
    s.imports[origin]={actor=actor,seal=seal,battles=previous.battles}
    -- This alt may have finished a shared battle before its original character
    -- logged in. Its old grant, if any, has already been included above.
    for battle in pairs(s.pending) do
        local serial=battle:match("^"..origin.."%.([1-9]%d*)$")
        if serial then
            local token="battle|"..battle
            if tonumber(serial)<=previous.battles and not s.grants[token] then
                balance=balance+1
                s.grants[token]=1
            end
            s.pending[battle]=nil
        end
    end
    assert(integer(balance,0,limit))
    s.tickets=balance
end

local function apply(s, db, op, a)
    local origin=db.origin
    if op=="M" or op=="H" or op=="U" or op=="P" or op=="Q" then assert(db.version==2) end
    if op=="K" then
        assert(db.version==2)
        local object,signature=a[1],a[2]
        assert(id(object,40) and id(signature,64))
        local claims=s.worldBooks or {}
        s.worldBooks=claims
        local known=claims[object] or claims[signature]
        if not known then
            assert(s.tickets<limit)
            s.tickets=s.tickets+1
        end
        local canonical=known or object
        claims[object]=claims[object] or canonical
        claims[signature]=claims[signature] or canonical
    elseif op=="G" then
        local token=a[1].."|"..a[2]
        local amount=tonumber(a[3])
        assert(integer(amount,1,10000) and not s.grants[token] and s.tickets+amount<=limit)
        s.grants[token],s.tickets=amount,s.tickets+amount
    elseif op=="M" then
        merge(s,db,a[1],a[2],a[3])
    elseif op=="Q" then
        assert(not s.pending[a[1]])
        s.pending[a[1]]=true
    elseif op=="H" or op=="U" or op=="P" then
        local token=a[1].."|"..a[2].."|"..a[3]
        local amount=tonumber(a[4])
        if op=="U" then
            assert(s.characterGrants[token] and not s.armed[token])
            s.armed[token]=true
        else
            assert(integer(amount,1,10000) and s.tickets+amount<=limit)
            if op=="P" then assert(s.armed[token] and s.characterGrants[token]==amount)
            else assert(not s.characterGrants[token]) end
            s.characterGrants[token],s.armed[token],s.tickets=amount,nil,s.tickets+amount
        end
    elseif op=="B" then
        s.battles=s.battles+1
    elseif op=="D" then
        local request,pool,def=a[1],a[2],a[3]
        assert(not s.receipts[request] and s.tickets>0)
        s.rng=advanceDraw(s.rng)
        s.draws=s.draws+1
        local uid=instance(origin,s.draws,def)
        assert(not s.cards[uid])
        s.cards[uid],s.tickets=def,s.tickets-1
        s.receipts[request]={uid=uid,id=def,pool=pool}
    elseif op=="E" then
        local slot,kind,uid=tonumber(a[1]),a[2],a[3]
        assert(s.slots[slot] and kinds[kind] and (uid=="" or s.cards[uid]))
        s.slots[slot][kind]=uid~="" and uid or nil
        s.selected[slot][kind]=true
    elseif op=="L" then
        local tx=a[1]
        assert(not s.trades[tx])
        local give,take=manifest(a[2]),manifest(a[3])
        for _,card in ipairs(give) do assert(s.cards[card.uid]==card.id and not s.reserved[card.uid]); s.reserved[card.uid]=tx end
        for _,card in ipairs(take) do assert(not s.cards[card.uid] and not s.reserved[card.uid]); s.reserved[card.uid]=tx end
        s.trades[tx]={phase="locked",give=give,take=take,offer=a[2],want=a[3]}
    elseif op=="T" or op=="X" then
        local tx=s.trades[a[1]]
        assert(tx and tx.phase=="locked")
        for _,card in ipairs(tx.give) do
            s.reserved[card.uid]=nil
            if op=="T" then s.cards[card.uid]=nil end
        end
        for _,card in ipairs(tx.take) do
            s.reserved[card.uid]=nil
            if op=="T" then s.cards[card.uid]=card.id end
        end
        tx.phase=(op=="T") and "committed" or "cancelled"
        tx.give,tx.take=nil,nil
    else error("Unknown collection event") end
end

recover=function(db)
    assert(db.version==1 or db.version==2 and db.owner=="account" and type(db.imports)=="table")
    assert(type(db.origin)=="string" and #db.origin==16 and db.origin:match("^%x+$"))
    assert(type(db.events)=="table" and type(db.seal)=="string")
    local n=#db.events
    for index in pairs(db.events) do assert(integer(index,1,n)) end
    local previous=footer(db.origin,db.owner)
    local s=newState(db.origin)
    for i=1,n do
        local row,seal=db.events[i]:match("^(.*)#(%x%x%x%x%x%x%x%x)$")
        assert(row and envelope(previous,i,row)==seal)
        local columns=fields(row,"|")
        local op=table.remove(columns,1)
        apply(s,db,op,columns)
        previous=seal
    end
    assert(previous==db.seal)
    return s
end

local function state()
    if not loaded then return nil,"not-ready" end
    local who=R.CharacterKey()
    if not who or not who:match("%-.+$") then return nil,"not-ready" end
    local guid=UnitGUID and UnitGUID("player")
    if UnitGUID and (type(guid)~="string" or guid=="") then return nil,"not-ready" end
    local actor=guid or who
    if not key(actor,128) then return nil,"not-ready" end
    local db=RiftWatchAccountCollectionDB
    local old=RiftWatchCollectionDB
    if db==nil then
        local stamp="account:"..tostring(time and time() or 0)..":"..tostring(GetTime and GetTime() or 0)..":"..math.random(1,16777215)
        local origin=digest(who..":"..stamp)..digest(stamp..":"..who)
        db={version=C.DataVersion,origin=origin,owner="account",events={},imports={},seal=footer(origin,"account")}
    end
    if type(db)~="table" or db.version~=C.DataVersion then return nil,"unsupported-collection" end
    if cachedDB==db and cachedActor==actor and cachedLegacy==old and cachedSeal==db.seal
        and type(db.events)=="table" and cachedSize==#db.events then return cachedState end
    local ok,recovered=pcall(recover,db)
    if not ok then return nil,"damaged-collection" end
    if old~=nil then
        if type(old)~="table" or old.version~=1 then return nil,"unsupported-character-collection" end
        if old.owner~=digest(actor) then return nil,"wrong-character" end
        local prior=recovered.imports[old.origin]
        if prior then
            if prior.actor~=actor or prior.seal~=old.seal then return nil,"conflicting-character-collection" end
        else
            -- Build and replay in isolation. A collision or damaged source never
            -- partially changes the live account ledger or the old character file.
            local function imported()
                assert(type(old.origin)=="string" and type(old.seal)=="string" and type(old.events)=="table")
                local copy={version=1,origin=old.origin,owner=old.owner,seal=old.seal,events={}}
                for index,event in pairs(old.events) do copy.events[index]=event end
                local nextDB={version=db.version,origin=db.origin,owner=db.owner,imports={},events={}}
                for k,v in pairs(db.imports) do nextDB.imports[k]=v end
                for i,v in ipairs(db.events) do nextDB.events[i]=v end
                nextDB.imports[old.origin]=copy
                local row="M|"..old.origin.."|"..actor.."|"..old.seal
                local index=#nextDB.events+1
                nextDB.seal=envelope(db.seal,index,row)
                nextDB.events[index]=row.."#"..nextDB.seal
                return nextDB,recover(nextDB)
            end
            local success,nextDB,nextState=pcall(imported)
            if not success then return nil,"damaged-character-collection" end
            db,recovered=nextDB,nextState
        end
    end
    RiftWatchAccountCollectionDB=db
    cachedDB,cachedState,cachedActor,cachedLegacy,cachedSeal,cachedSize=db,recovered,actor,old,db.seal,#db.events
    return recovered
end

local function append(s, op, ...)
    local args={...}
    local row=op
    if #args>0 then row=row.."|"..table.concat(args,"|") end
    local n=cachedSize+1
    local seal=envelope(cachedSeal,n,row)
    apply(s,cachedDB,op,args)
    cachedDB.events[n],cachedDB.seal=row.."#"..seal,seal
    cachedSize,cachedSeal=n,seal
end

function C.Ready()
    local s,err=state()
    return s~=nil,err
end

function C.Balance()
    local s,err=state()
    return s and s.tickets,err
end

function C.Grant(source, claim, amount)
    if not id(source,40) or not key(claim,128) or not integer(amount,1,10000) then return false,"invalid-grant" end
    local s,err=state()
    if not s then return false,err end
    local previous=s.grants[source.."|"..claim]
    if previous then
        if previous~=amount then return false,"grant-conflict" end
        return true,"already"
    end
    if s.tickets+amount>limit then return false,"limit" end
    append(s,"G",source,claim,tostring(amount))
    return true
end

-- Milestones are earned by each character and deposited into the same wallet.
-- An actual repeat requires a fresh, journaled quest acceptance or skill cycle.
function C.GrantCharacter(source,claim,amount,actual)
    if not id(source,40) or not key(claim,128) or not integer(amount,1,10000) then return false,"invalid-grant" end
    local s,err=state()
    if not s then return false,err end
    local token=cachedActor.."|"..source.."|"..claim
    local previous=s.characterGrants[token]
    if previous and previous~=amount then return false,"grant-conflict" end
    if previous and not (actual==true and s.armed[token]) then return true,"already" end
    if s.tickets+amount>limit then return false,"limit" end
    append(s,previous and "P" or "H",cachedActor,source,claim,tostring(amount))
    return true
end

function C.RearmCharacter(source,claim)
    if not id(source,40) or not key(claim,128) then return false,"invalid-grant" end
    local s,err=state()
    if not s then return false,err end
    local token=cachedActor.."|"..source.."|"..claim
    if s.characterGrants[token] and not s.armed[token] then append(s,"U",cachedActor,source,claim) end
    return true
end

-- Legacy versions stored each trained tier as a base receipt and, in 0.19.0,
-- a supplement. An armed receipt belongs to a course that has already ended.
local oldSkillSources={"skill","skill-supplement"}

function C.ObserveProfessionTier(claim,amount,trained)
    if not key(claim,128) or not integer(amount,1,10000) or type(trained)~="boolean" then return false,"invalid-tier" end
    local s,err=state()
    if not s then return false,err end
    local actor=cachedActor.."|"
    if not s.characterGrants[actor.."skill-tier|"..claim] then
        local paid=0
        for _,source in ipairs(oldSkillSources) do
            local token=actor..source.."|"..claim
            if s.characterGrants[token] and not s.armed[token] then
                if trained then paid=paid+s.characterGrants[token]
                else C.RearmCharacter(source,claim) end
            end
        end
        if paid>=amount then return true,"already" end
        if paid>0 then return C.GrantCharacter("skill-adjustment",claim,amount-paid) end
    end
    if trained then return C.GrantCharacter("skill-tier",claim,amount,true) end
    return C.RearmCharacter("skill-tier",claim)
end

function C.PrepareBattle(mission)
    if type(mission)~="table" or (mission.ratingVersion or 0)<5 or mission~=R.state then return false,"ineligible" end
    local s,err=state()
    if not s then return false,err end
    if mission.collectionBattleId then
        local battle=mission.collectionBattleId
        if type(battle)~="string" then return false,"foreign-battle" end
        local origin,serial=battle:match("^(%x+)%.([1-9]%d*)$")
        if not origin or #origin~=16 or #serial>10 then return false,"foreign-battle" end
        local count=origin==cachedDB.origin and s.battles or s.imports[origin] and s.imports[origin].battles
        if not count then return false,"pending-origin" end
        if tonumber(serial)>count then return false,"foreign-battle" end
        return true
    end
    local snapshot={}
    for i,slot in ipairs(s.slots) do
        local equipment={machine={id="starter."..starters[i]}}
        for kind,uid in pairs(slot) do equipment[kind]={uid=uid,id=s.cards[uid]} end
        snapshot[i]=equipment
    end
    append(s,"B")
    mission.collectionBattleId=cachedDB.origin.."."..s.battles
    mission.collectionLoadout=snapshot
    -- Identity can become available after the battle's first checkpoint.
    if mission.checkpoint then
        mission.checkpoint.collectionBattleId=mission.collectionBattleId
        mission.checkpoint.collectionLoadout=snapshot
    end
    return true
end

local function grantLegacyBattle(mission)
    if not R.CompletedContract or not R.CompletedContract(mission) then return false,"ineligible" end
    local ok,err=C.PrepareBattle(mission)
    if not ok then
        if err=="pending-origin" and not cachedState.pending[mission.collectionBattleId] then
            append(cachedState,"Q",mission.collectionBattleId)
        end
        return false,err
    end
    return C.Grant("battle",mission.collectionBattleId,1)
end

function C.HasFirstVictory(map,difficulty)
    if not RiftWatchAccountCollectionDB or not R.ScenarioById[map]
        or (difficulty~="heroic" and difficulty~="normal") then return false end
    local s=state()
    return s~=nil and s.grants["first-win|"..map.."."..difficulty]==1
end

function C.GrantCrystal(mission)
    if not mission or mission.battleRewardVersion~=R.BattleRewardVersion or not mission.pod
        or mission.pod.status~="collected" or not mission.pod.collector then return false,"ineligible" end
    local ok,err=C.PrepareBattle(mission)
    if not ok then return false,err end
    return C.Grant("crystal",mission.collectionBattleId,1)
end

function C.GrantBattle(mission,score)
    if not mission or mission.phase~="won" then return false,"ineligible" end
    if not mission.battleRewardVersion then return grantLegacyBattle(mission) end
    if mission.battleRewardVersion~=R.BattleRewardVersion or not mission.scoreStats
        or mission.scoreStats.approximate then return false,"ineligible" end
    local ok,err=C.PrepareBattle(mission)
    if not ok then return false,err end

    local map,mode=mission.scenarioId,mission.difficulty
    local battle=mission.collectionBattleId
    ok,err=C.Grant("first-win",map.."."..mode,1)
    if not ok then return false,err end

    score=score or R.Score(mission)
    local rank=R.ScoreGradeOrder(score.grade)
    local rankTarget=map=="finale" and "A" or "S"
    if rank>=R.ScoreGradeOrder(rankTarget) then
        ok,err=C.Grant("rank-win",battle,1)
        if not ok then return false,err end
    end
    if (mode=="heroic" or rank>=R.ScoreGradeOrder("S")) and R.CompletedContract(mission) then
        return C.Grant("side-objectives",battle,1)
    end
    return true
end

-- Both keys come from the live reader. The editable text archive cannot
-- create a new entitlement by renaming its entry or changing an object alias.
function C.GrantWorldBook(object,title,text,locale)
    if not id(object,40) or not (object:match("^page%-%d+$") or object:match("^object%-%d+$"))
        or type(title)~="string" or type(text)~="string" or type(locale)~="string" then return false,"invalid-book" end
    local s,err=state()
    if not s then return false,err end
    local signature="text-"..digest(locale..":"..title).."-"..digest(text).."-"..#text
    local claims=s.worldBooks or {}
    if claims[object] and claims[signature] then return true,claims[object] end
    if not claims[object] and not claims[signature] and s.tickets>=limit then return false,"limit" end
    append(s,"K",object,signature)
    return true,s.worldBooks[object]
end

function C.RegisterCard(def, kind, tradable)
    if not id(def,48) or not kinds[kind] or type(tradable)~="boolean" or def:match("^starter%.") then return false,"invalid-card" end
    local prior=catalogue[def]
    if prior then return prior.kind==kind and prior.tradable==tradable end
    catalogue[def]={kind=kind,tradable=tradable}
    return true
end

local function array(t,max)
    if type(t)~="table" or #t>max then return false end
    local n=0
    for k in pairs(t) do
        if not integer(k,1,#t) then return false end
        n=n+1
    end
    return n==#t
end

function C.RegisterPool(name, entries)
    if not id(name,48) or pools[name] or not array(entries,1024) or #entries==0 then return false,"invalid-pool" end
    local pool,seen={total=0},{}
    for _,v in ipairs(entries) do
        if type(v)~="table" or not catalogue[v.id] or seen[v.id] or not integer(v.weight,1,1000000) then return false,"invalid-entry" end
        pool.total=pool.total+v.weight
        pool[#pool+1]={id=v.id,upper=pool.total}
        seen[v.id]=true
    end
    pools[name]=pool
    return true
end

function C.Draw(poolId, request)
    if not id(poolId,48) or not key(request,128) then return nil,"invalid-request" end
    local s,err=state()
    if not s then return nil,err end
    local old=s.legacyReceipts[cachedActor]
    local prior=(old and old[request]) or s.receipts[request] or s.sharedReceipts[request]
    -- Different old characters could legitimately use the same request. A third
    -- character must pick a fresh request instead of spending on an ambiguous retry.
    if prior==false then return nil,"request-conflict" end
    if prior then
        if prior.pool~=poolId then return nil,"request-conflict" end
        return describe(prior.uid,prior.id),"already"
    end
    local pool=pools[poolId]
    if not pool then return nil,"unknown-pool" end
    if s.tickets<1 then return nil,"no-tickets" end
    local roll=1+math.floor(advanceDraw(s.rng)/limit*pool.total)
    for _,entry in ipairs(pool) do
        if roll<=entry.upper then
            append(s,"D",request,poolId,entry.id)
            return describe(s.receipts[request].uid,entry.id)
        end
    end
end

function C.Get(uid)
    local s,err=state()
    if not s then return nil,err end
    if s.cards[uid] then return describe(uid,s.cards[uid]) end
end

function C.List()
    local s,err=state()
    if not s then return nil,err end
    local all={}
    for uid,def in pairs(s.cards) do all[#all+1]=describe(uid,def) end
    table.sort(all,function(a,b) return a.uid<b.uid end)
    return all
end

function C.Loadout()
    local s,err=state()
    if not s then return nil,err end
    local copy={}
    for i,slot in ipairs(s.slots) do
        copy[i]={machine=slot.machine or ("starter."..starters[i]),pilot=slot.pilot,artifact=slot.artifact}
    end
    return copy
end

local function equipped(s,uid)
    if not uid then return false end
    for _,slot in ipairs(s.slots) do
        for _,worn in pairs(slot) do if worn==uid then return true end end
    end
    return false
end

function C.IsEquipped(uid)
    local s=state()
    return s and equipped(s,uid) or false
end

function C.TradeReserved(uid)
    local s=state()
    return s and s.reserved[uid]~=nil or false
end

function C.Equip(slot,kind,uid)
    if not integer(slot,1,3) or not kinds[kind] or (uid~=nil and type(uid)~="string") then return false,"invalid-slot" end
    local s,err=state()
    if not s then return false,err end
    if uid and (not s.cards[uid] or not catalogue[s.cards[uid]] or catalogue[s.cards[uid]].kind~=kind) then return false,"invalid-card" end
    if s.slots[slot][kind]==uid then return true end
    if uid and (s.reserved[uid] or equipped(s,uid)) then return false,"unavailable" end
    append(s,"E",tostring(slot),kind,uid or "")
    return true
end

function C.TradeCard(uid,def)
    if not id(uid,96) or not id(def,48) or not catalogue[def] or not catalogue[def].tradable then return false end
    local origin,seq=uid:match("^c%.(%x+)%.([1-9]%d*)%.%x+$")
    return origin~=nil and #origin==16 and #seq<=10 and tonumber(seq)<=limit and uid==instance(origin,seq,def)
end

local function offer(s,list,outgoing,seen,tx)
    if not array(list,6) then return end
    local result={}
    for _,card in ipairs(list) do
        if type(card)~="table" or not C.TradeCard(card.uid,card.id) or seen[card.uid] then return end
        if s.reserved[card.uid] and s.reserved[card.uid]~=tx then return end
        if outgoing then
            if s.cards[card.uid]~=card.id or equipped(s,card.uid) then return end
        else
            if s.cards[card.uid] then return end
            -- A previously exported local card can return. A serial we have
            -- never minted would collide with a future draw after a stale restore.
            local origin,serial=card.uid:match("^c%.(%x+)%.(%d+)%.")
            if origin==cachedDB.origin and tonumber(serial)>s.draws then return end
        end
        seen[card.uid]=true
        result[#result+1]=card.uid.."="..card.id
    end
    table.sort(result)
    return table.concat(result,",")
end

function C.TradeLock(tx,give,take)
    if not key(tx,96) then return false,"invalid-trade" end
    local s,err=state()
    if not s then return false,err end
    local old=s.trades[tx]
    if old and old.phase~="locked" then return false,old.phase end
    local seen={}
    local outgoing=offer(s,give,true,seen,tx)
    local incoming=offer(s,take,false,seen,tx)
    if not outgoing or not incoming or outgoing=="" and incoming=="" then return false,"invalid-offer" end
    if old then return old.offer==outgoing and old.want==incoming end
    append(s,"L",tx,outgoing,incoming)
    return true
end

function C.TradeState(tx)
    local s,err=state()
    if not s then return nil,err end
    return s.trades[tx] and s.trades[tx].phase
end

local function finishTrade(tx,op,expected)
    local s,err=state()
    if not s then return false,err end
    local trade=s.trades[tx]
    if not trade then return false,"unknown-trade" end
    if trade.phase==expected then return true,"already" end
    if trade.phase~="locked" then return false,trade.phase end
    append(s,op,tx)
    return true
end

function C.TradeCommit(tx) return finishTrade(tx,"T","committed") end
function C.TradeCancel(tx) return finishTrade(tx,"X","cancelled") end

local frame=CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent",function(self,_,name)
    if name=="RiftWatch" then loaded=true; self:UnregisterEvent("ADDON_LOADED") end
end)
