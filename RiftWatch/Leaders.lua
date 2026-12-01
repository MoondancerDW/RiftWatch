local R = RiftWatch
local Leaders = {}
R.Leaders = Leaders

local prefix, maxMessage, maxPeers = "RiftWatchLB", 240, 160
local classColors = {
    WARRIOR={0.78,0.61,0.43}, PALADIN={0.96,0.55,0.73},
    HUNTER={0.67,0.83,0.45}, ROGUE={1,0.96,0.41},
    PRIEST={1,1,1}, SHAMAN={0,0.44,0.87}, MAGE={0.25,0.78,0.92},
    WARLOCK={0.53,0.53,0.93}, DRUID={1,0.49,0.04},
    DEATHKNIGHT={0.77,0.12,0.23}, MONK={0,1,0.6},
    DEMONHUNTER={0.64,0.19,0.79}, EVOKER={0.20,0.58,0.50},
}
local defaultColor = {0.89,0.91,0.94}
local frame = CreateFrame("Frame", "RiftWatchLeadersEvents")
local ratingVersions = {R.LegacyRatingVersion, R.RatingVersion, R.ObjectiveRatingVersion, R.ProtectionRatingVersion}
local function newProtocols()
    local states={}
    for _,version in ipairs(ratingVersions) do
        states[version]={lastSend=-math.huge,helloReceived={}}
    end
    return states
end
local roster, protocols = {}, newProtocols()
local channel, signature, transport
local waitingUntil
local nextSend, nextRequest = 0, 0
local elapsedTime = 0

local function clock()
    if GetTime then return GetTime() end
    return elapsedTime
end

local function notify()
    if Leaders.OnChange then Leaders.OnChange() end
end

local function validRecord(id, score, grade, difficulty, ratingVersion)
    return R.ScenarioById[id] and R.ScoreRecordValid(score,grade,difficulty,ratingVersion)
end

local function better(record, old)
    if not old then return true end
    if record.score~=old.score then return record.score>old.score end
    if record.grade~=old.grade then return R.ScoreGradeOrder(record.grade)>R.ScoreGradeOrder(old.grade) end
    return record.difficulty=="heroic" and old.difficulty~="heroic"
end

local function database()
    local db = RiftWatchLeaderDB
    if type(db)~="table" or (db.version~=1 and db.version~=2 and db.version~=3) or
        type(db.best)~="table" or type(db.peers)~="table" then
        db = {version=3, best={}, peers={}, wins={}}
        RiftWatchLeaderDB = db
    elseif db.version==1 then
        db.wins={}
        -- In 0.11 a defeat could earn at most 730, since only a win adds 270.
        for id,record in pairs(db.best) do
            if type(record)=="table" and validRecord(id,record.score,record.grade,"normal",1) and record.score>730 then
                db.wins[id]=true
            end
        end
        db.version=2
    end
    if db.version==2 then
        db.archive={best=db.best, peers=db.peers}
        db.best,db.peers,db.version={},{},3
    end
    if type(db.wins)~="table" then db.wins={} end
    if type(db.heroicWins)~="table" then db.heroicWins={} end
    return db
end

-- Keep the original best/peers slots readable by 0.15, including on rollback.
local function ratingTable(ratingVersion, create)
    local db=database()
    if ratingVersion==R.LegacyRatingVersion then return db end
    if ratingVersion==1 then
        if create and not db.archive then db.archive={best={},peers={}} end
        return db.archive
    end
    if type(db.ratingTables)~="table" then db.ratingTables={} end
    local tables=db.ratingTables
    if create and not tables[ratingVersion] then tables[ratingVersion]={best={},peers={}} end
    return tables[ratingVersion]
end

local function supportedRating(version)
    return version~=nil and protocols[version]~=nil
end

local function normalizeRealm(realm)
    return type(realm)=="string" and (realm:gsub("%s+", "")) or ""
end

local function ownRealm()
    local realm=GetNormalizedRealmName and GetNormalizedRealmName()
    if not realm or realm=="" then realm=GetRealmName and GetRealmName() end
    return normalizeRealm(realm)
end

local function identity(name, realm, class)
    if type(name)~="string" or #name==0 or #name>48 or name:find("[%c%s|%-]") or name==UNKNOWNOBJECT then return end
    realm = normalizeRealm(realm)
    if realm=="" then realm=ownRealm() end
    if #realm>96 or realm:find("[%c|]") then return end
    return {name=name, realm=realm, class=class, key=(name.."-"..realm):lower()}
end

local function rosterIdentity(unit, raidIndex)
    local name,realm
    if UnitFullName then name,realm=UnitFullName(unit) end
    if not name and UnitName then name,realm=UnitName(unit) end
    local class
    if UnitClass then class=select(2,UnitClass(unit)) end
    if raidIndex and GetRaidRosterInfo and (not name or not class) then
        local full,_,_,_,_,fileClass = GetRaidRosterInfo(raidIndex)
        if not name and full then name,realm=full:match("^([^%-]+)%-(.+)$"); name=name or full end
        class=class or fileClass
    end
    return identity(name,realm,class)
end

local function trimPeers(peers)
    local count, oldest, stamp = 0,nil,math.huge
    for key,peer in pairs(peers) do
        count=count+1
        local seen=type(peer)=="table" and tonumber(peer.seen) or 0
        if not roster[key] and seen<stamp then oldest,stamp=key,seen end
    end
    if count>maxPeers and oldest then peers[oldest]=nil end
end

-- Personal records stay attributable to their author in all existing wire formats.
-- The account view keeps one winning author for each map and rating, plus locally seen peers.
local lastPersonal,lastAccount,lastKey,lastClass
local function accountBoard(db, version)
    local board=db.tables[version]
    if not board then
        board={best={},peers={}}
        db.tables[version]=board
    end
    return board
end

local function addBest(target,id,record,author)
    local old=target[id]
    if not better(record,old) then
        if author and author.class and old.author and old.author.key==author.key then old.author.class=author.class end
        return false
    end
    target[id]={score=record.score,grade=record.grade,difficulty=record.difficulty or "normal",
        author=author}
    return true
end

local function addPeer(peers,who,records,stamp,version)
    local peer=peers[who.key]
    if not peer then
        peer={name=who.name,realm=who.realm,best={}}
        peers[who.key]=peer
    end
    local changed=who.class and peer.class~=who.class
    peer.class=who.class or peer.class
    peer.seen=math.max(tonumber(peer.seen) or 0,tonumber(stamp) or 0)
    for map,record in pairs(records) do
        if type(record)=="table" and validRecord(map,record.score,record.grade,record.difficulty or "normal",version)
            and addBest(peer.best,map,record) then changed=true end
    end
    trimPeers(peers)
    return changed
end

local function provesHeroicVictory(id,record,version)
    if type(record)~="table" or record.difficulty~="heroic"
        or not validRecord(id,record.score,record.grade,"heroic",version) then return false end
    -- Ratings 1–4 required a win for S or higher. In rating 5 even
    -- perfect remaining rows and the full participation bonus cap a loss at 760.
    if version==5 then return record.score>200+230+150+100+80 end
    return version>=1 and version<=4 and R.ScoreGradeOrder(record.grade)>=R.ScoreGradeOrder("S")
end

local function markHeroicVictory(db,id)
    db.wins[id],db.heroicWins[id]=true,true
end

local function account()
    local who=rosterIdentity("player")
    if not who or who.realm=="" then return end
    local localDB=database()
    local db=RiftWatchAccountLeaderDB
    if db==nil then
        db={version=1,characters={},wins={},tables={}}
        RiftWatchAccountLeaderDB=db
    end
    if type(db)~="table" or db.version~=1 or type(db.characters)~="table" or type(db.wins)~="table" or type(db.tables)~="table" then return end
    if type(db.heroicWins)~="table" then db.heroicWins={} end
    if lastPersonal==localDB and lastAccount==db and lastKey==who.key and lastClass==who.class then return db,who end
    db.characters[who.key]=true
    for id,won in pairs(localDB.wins) do
        if won and R.ScenarioById[id] then db.wins[id]=true end
    end
    for id,won in pairs(localDB.heroicWins) do
        if won and R.ScenarioById[id] then markHeroicVictory(db,id) end
    end
    if localDB.finaleUnlocked then db.finaleUnlocked=true end
    if localDB.heroicFinaleUnlocked then db.heroicFinaleUnlocked=true end
    -- Re-merge personal files on login, e.g. after temporarily using an older addon.
    -- Maxima, unlock flags and peer sets are idempotent.
    for version=1,R.RatingVersion do
        local stored=ratingTable(version)
        if stored and type(stored.best)=="table" and type(stored.peers)=="table" then
            local board=accountBoard(db,version)
            board.peers[who.key]=nil
            for id,record in pairs(stored.best) do
                if type(record)=="table" and validRecord(id,record.score,record.grade,record.difficulty or "normal",version) then
                    addBest(board.best,id,record,who)
                    if provesHeroicVictory(id,record,version) then markHeroicVictory(db,id) end
                end
            end
            for _,old in pairs(stored.peers) do
                if type(old)=="table" and type(old.best)=="table" then
                    local peer=identity(old.name,old.realm,old.class)
                    if peer and not db.characters[peer.key] then addPeer(board.peers,peer,old.best,old.seen,version) end
                end
            end
        end
    end
    lastPersonal,lastAccount,lastKey,lastClass=localDB,db,who.key,who.class
    return db,who
end

local function progressDatabase()
    return account() or database()
end

local function hasVictory(db,id,difficulty)
    if difficulty~="heroic" and db.wins[id]==true then return true end
    if db.heroicWins[id]==true then return true end

    local collection=R.Collection
    if collection and collection.HasFirstVictory and collection.HasFirstVictory(id,"heroic") then
        markHeroicVictory(db,id)
        return true
    end
    for version=1,R.RatingVersion do
        local board=db.tables and db.tables[version]
        if not db.tables then board=ratingTable(version) end
        local record=type(board)=="table" and type(board.best)=="table" and board.best[id]
        if provesHeroicVictory(id,record,version) then
            markHeroicVictory(db,id)
            return true
        end
    end
    return false
end

function Leaders.HasVictory(id,difficulty)
    return R.ScenarioById[id]~=nil and hasVictory(progressDatabase(),id,difficulty)
end

function Leaders.RecordVictory(id,difficulty)
    if not R.ScenarioById[id] then return false end
    local db=progressDatabase()
    if difficulty=="heroic" then
        if db.heroicWins[id] then return false end
        markHeroicVictory(db,id)
    else
        if db.wins[id] then return false end
        db.wins[id]=true
    end
    notify()
    return true
end

function Leaders.VictoryCount(difficulty)
    local count,required=0,0
    local db=progressDatabase()
    for _,spec in ipairs(R.Scenarios) do
        if not spec.requiresVictories then
            required=required+1
            if hasVictory(db,spec.id,difficulty) then count=count+1 end
        end
    end
    return count,required
end

local function finaleUnlockKey(difficulty)
    return difficulty=="heroic" and "heroicFinaleUnlocked" or "finaleUnlocked"
end

function Leaders.UnlockFinale(difficulty)
    progressDatabase()[finaleUnlockKey(difficulty)]=true
end

function R.CanStartScenario(id,difficulty)
    local spec=R.ScenarioById[id]
    if not spec then return false end
    if not spec.requiresVictories then return true end
    if id=="finale" and progressDatabase()[finaleUnlockKey(difficulty)] then return true end
    local count,required=Leaders.VictoryCount(difficulty)
    return count==required
end

function Leaders.ClassColor(class)
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color then return {color.r,color.g,color.b} end
    return classColors[class] or defaultColor
end

local function makeRow(who, records, id, mine)
    local map, best, total
    total = 0
    for _, spec in ipairs(R.Scenarios) do
        local record = records[spec.id]
        if record then
            total = total+record.score
            if (not id and better(record,best)) or id==spec.id then
                map,best=spec.id,record
            end
        end
    end
    if best then
        who=best.author or who
        return {name=who.name, realm=who.realm, class=who.class, mine=mine,
            mapId=map, score=best.score, grade=best.grade, total=total, difficulty=best.difficulty or "normal"}
    end
end

function Leaders.HasArchive()
    local db=account()
    local archive=db and db.tables[1] or database().archive
    return archive and (next(archive.best)~=nil or next(archive.peers)~=nil) or false
end

function Leaders.Rows(mapId, ratingVersion)
    local version=ratingVersion==true and 1 or ratingVersion or R.RatingVersion
    local shared=account()
    local db=shared and (shared.tables[version] or {best={},peers={}}) or ratingTable(version)
    if not db then return {} end
    local rows = {}
    local player = rosterIdentity("player") or {name="Вы",realm=""}
    rows[#rows+1] = makeRow(player,db.best,mapId,true)
    local represented=shared and Leaders.AccountSharing and Leaders.AccountSharing.AppendRows(shared,db,version,mapId,rows)
    for key,who in pairs(db.peers) do
        if key~=player.key and not (shared and shared.characters[key]) and not (represented and represented[key]) then
            rows[#rows+1]=makeRow(who,who.best,mapId,false)
        end
    end
    table.sort(rows,function(a,b)
        if a.score~=b.score then return a.score>b.score end
        if a.grade~=b.grade then return R.ScoreGradeOrder(a.grade)>R.ScoreGradeOrder(b.grade) end
        if a.difficulty~=b.difficulty then return a.difficulty=="heroic" end
        if a.total~=b.total then return a.total>b.total end
        if a.name~=b.name then return a.name<b.name end
        return a.realm<b.realm
    end)
    return rows
end

local function encode(kind,ratingVersion)
    local board=ratingTable(ratingVersion)
    local best=board and board.best or {}
    local fields = {}
    for _,spec in ipairs(R.Scenarios) do
        local record = best[spec.id]
        if record then
            local mode=record.difficulty=="heroic" and "h" or "n"
            fields[#fields+1]=spec.id..","..record.score..","..record.grade..","..mode
        end
    end
    local format=ratingVersion==R.LegacyRatingVersion and "3" or ("V"..ratingVersion)
    return format..kind..":"..table.concat(fields,";")
end

local function decode(text)
    if type(text)~="string" or #text>maxMessage then return end
    local kind,data = text:match("^3([HR]):(.*)$")
    local ratingVersion=R.LegacyRatingVersion
    if not kind then
        local version
        version,kind,data=text:match("^V([1-9]%d*)([HR]):(.*)$")
        ratingVersion=tonumber(version)
        if not supportedRating(ratingVersion) or ratingVersion==R.LegacyRatingVersion then return end
    end
    if not data or data:find("^;") or data:find(";;",1,true) or data:find(";$") then return end
    local records = {}
    for field in data:gmatch("[^;]+") do
        local id,digits,grade,mode=field:match("^([a-z]+),(%d+),([A-Z]+),([nh])$")
        local difficulty=mode=="h" and "heroic" or "normal"
        local score = tonumber(digits)
        if not id or #digits>4 or records[id] or not validRecord(id,score,grade,difficulty,ratingVersion) then return end
        records[id] = {score=score,grade=grade,difficulty=difficulty}
    end
    return kind,records,ratingVersion
end

local function merge(who, records, ratingVersion)
    if not next(records) then return end
    local db = ratingTable(ratingVersion,true)
    local stamp=time and time() or 0
    local changed=addPeer(db.peers,who,records,stamp,ratingVersion)
    local shared=account()
    if shared and not shared.characters[who.key] then
        changed=addPeer(accountBoard(shared,ratingVersion).peers,who,records,stamp,ratingVersion) or changed
    end
    if changed then notify() end
end

function Leaders.Status()
    if not channel then return "solo" end
    if not transport then return "unavailable" end
    return waitingUntil and "syncing" or "group"
end

local function tick(_, elapsed)
    elapsedTime=elapsedTime+elapsed
    local now = clock()
    local chosen, hasPending
    for _,ratingVersion in ipairs(ratingVersions) do
        local protocol=protocols[ratingVersion]
        if protocol.pending then
            hasPending=true
            if now>=protocol.sendAt and (not chosen or protocol.sendAt<protocols[chosen].sendAt) then
                chosen=ratingVersion
            end
        end
    end
    if chosen and now>=nextSend then
        local protocol=protocols[chosen]
        local packet = protocol.pending
        protocol.pending = nil
        local text = encode(packet.kind, chosen)
        if #text<=maxMessage then
            local ok,result = pcall(transport,prefix,text,channel)
            nextSend=now+1
            if ok and (result==nil or result==true or result==0) then
                protocol.lastSend=now
            elseif packet.retry then
                packet.retry=false
                protocol.pending,protocol.sendAt=packet,now+1.5
            end
        end
    end
    local sharing=Leaders.AccountSharing
    if sharing and sharing.Pending() then
        hasPending=true
        if now>=nextSend then
            local text=sharing.Next()
            if text then
                local ok,result=pcall(transport,prefix,text,channel)
                if not ok or not (result==nil or result==true or result==0) then sharing.Retry(text) end
                nextSend=now+1
            end
        end
    end
    if waitingUntil and now>=waitingUntil then waitingUntil=nil; notify() end
    if not hasPending and not waitingUntil and (GetTime or not channel) then frame:SetScript("OnUpdate",nil) end
end

local function schedule(kind, now, ratingVersion)
    local protocol=protocols[ratingVersion]
    if protocol.pending and (protocol.pending.kind=="H" or kind=="R") then return end
    local player = rosterIdentity("player")
    local hash = 0
    for i=1,#(player and player.key or "") do hash=(hash*33+player.key:byte(i))%29 end
    protocol.pending={kind=kind,retry=true}
    protocol.sendAt=now+0.12+hash/70
    frame:SetScript("OnUpdate",tick)
end

local function request(now)
    nextRequest=now+6
    if Leaders.AccountSharing then Leaders.AccountSharing.Request() end
    waitingUntil=now+#ratingVersions+0.5
    for _,ratingVersion in ipairs(ratingVersions) do schedule("H",now,ratingVersion) end
    notify()
end

local function refreshGroup()
    local player = rosterIdentity("player")
    local instance = LE_PARTY_CATEGORY_INSTANCE
    local inInstance = instance and IsInGroup and IsInGroup(instance)
    local grouped = inInstance or (IsInGroup and IsInGroup())
    local raid = IsInRaid and (inInstance and IsInRaid(instance) or not inInstance and IsInRaid())
    local route = grouped and (inInstance and "INSTANCE_CHAT" or raid and "RAID" or "PARTY") or nil
    local members, keys = {}, {}
    if route then
        local count = raid and math.min(40,GetNumGroupMembers and
            (inInstance and GetNumGroupMembers(instance) or GetNumGroupMembers()) or 0) or 4
        for i=1,count do
            local who = rosterIdentity((raid and "raid" or "party")..i,raid and i or nil)
            if who and (not player or who.key~=player.key) and not members[who.key] then
                members[who.key]=who
                keys[#keys+1]=who.key
            end
        end
    end
    table.sort(keys)
    local group = route and route..":"..table.concat(keys,",") or nil
    roster,channel=members,route
    if group~=signature then
        signature,protocols,waitingUntil=group,newProtocols(),nil
        if Leaders.AccountSharing then Leaders.AccountSharing.Reset() end
        if transport and route and #keys>0 then request(clock()) else notify() end
    end
end

function Leaders.Sync()
    refreshGroup()
    if not channel or not transport then return false end
    local now=clock()
    if now>=nextRequest then request(now) end
    return true
end

function Leaders.Record(mapId, score, grade, difficulty, ratingVersion)
    difficulty=difficulty or "normal"
    ratingVersion=ratingVersion or R.RatingVersion
    if (ratingVersion~=1 and not supportedRating(ratingVersion)) or
        not validRecord(mapId,score,grade,difficulty,ratingVersion) then return false end
    local best = ratingTable(ratingVersion,true).best
    local record={score=score,grade=grade,difficulty=difficulty}
    if not better(record,best[mapId]) then return false end
    best[mapId]=record
    local shared,who=account()
    if shared then addBest(accountBoard(shared,ratingVersion).best,mapId,record,who) end
    if supportedRating(ratingVersion) and channel and transport then
        schedule("R",clock(),ratingVersion)
        if Leaders.AccountSharing then Leaders.AccountSharing.Changed(ratingVersion) end
    end
    notify()
    return true
end

local function receive(tag, message, distribution, sender)
    if tag~=prefix or not transport or not channel or distribution~=channel or type(sender)~="string" then return end
    local name, realm = sender:match("^([^%-]+)%-(.+)$")
    local senderIdentity = identity(name or sender,realm)
    local who = senderIdentity and roster[senderIdentity.key]
    if not who then return end
    if Leaders.AccountSharing and type(message)=="string" and message:sub(1,2)=="A1" then
        Leaders.AccountSharing.Receive(who,message)
        return
    end
    local kind, records, ratingVersion = decode(message)
    if not kind then return end
    merge(who,records,ratingVersion)
    if kind=="H" then
        local now=clock()
        local protocol=protocols[ratingVersion]
        local lastHello=protocol.helloReceived[who.key]
        if not lastHello or now-lastHello>=5 then
            protocol.helloReceived[who.key]=now
            schedule("R",math.max(now,protocol.lastSend+2),ratingVersion)
        end
    end
end

local function registerTransport()
    local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    if not register or not send or not IsInGroup then return end
    if C_ChatInfo and C_ChatInfo.AreOutgoingAddonChatMessagesRestricted
        and C_ChatInfo.AreOutgoingAddonChatMessagesRestricted() then return end
    local ok, result=pcall(register,prefix)
    if ok and (result==true or result==nil or result==0 or result==1) then transport=send end
end

-- Account sync shares the roster verification, send budget, score validator and row layout.
function Leaders.InstallAccountSharing(create)
    Leaders.AccountSharing=create({account=account,identity=identity,valid=validRecord,better=better,makeRow=makeRow,
        versions=ratingVersions,maxMessage=maxMessage,maxPeers=maxPeers,clock=clock,notify=notify,
        wake=function() frame:SetScript("OnUpdate",tick) end})
end

frame:RegisterEvent("CHAT_MSG_ADDON")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("UNIT_NAME_UPDATE")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent",function(_,event,...)
    if event=="CHAT_MSG_ADDON" then receive(...)
    else
        if event=="UNIT_NAME_UPDATE" then
            local unit=...
            if type(unit)~="string" or (unit~="player" and not unit:match("^party%d+$") and not unit:match("^raid%d+$"))
                then return end
        elseif event=="PLAYER_LOGIN" then
            registerTransport()
            signature=nil
        end
        account()
        refreshGroup()
        if event=="PLAYER_LOGIN" and not channel then notify() end
    end
end)
