-- Optional A1 messages share this account's map records with updated group members.
-- Existing V2-V5 records remain character-attributed. A card/character GUID never goes on this wire.
local R=RiftWatch
R.Leaders.InstallAccountSharing(function(api)
    local S={}
    local enabled,queue,queued,hellos,capable,retry={},{},{},{},{},nil
    for _,v in ipairs(api.versions) do enabled[v]=true end

    local function identifier(db,who)
        if type(db.shareId)~="string" or #db.shareId~=16 or not db.shareId:match("^%x+$") then
            local seed=who.key.."|"..tostring(time and time() or 0).."|"..tostring(GetTime and GetTime() or 0)
            local a,b=math.random(1,1000000000),math.random(1,1000000000)
            for i=1,#seed do
                a=(131*a+seed:byte(i))%2147483647
                b=(257*b+seed:byte(#seed-i+1))%2147483647
            end
            db.shareId=("%08x%08x"):format(a,b)
        end
        return db.shareId
    end

    local function push(text)
        if queued[text] or #text>api.maxMessage then return end
        queue[#queue+1]=text
        queued[text]=true
        api.wake()
    end

    function S.Reset()
        queue,queued,hellos,capable,retry={},{},{},{},nil
    end
    function S.Pending() return #queue>0 or retry~=nil end
    local wasRetry
    function S.Next()
        if retry then
            local text=retry
            retry,wasRetry=nil,true
            return text
        end
        local text=table.remove(queue,1)
        if text then queued[text]=nil end
        wasRetry=false
        return text
    end
    function S.Retry(text)
        if not wasRetry then retry=text end
    end
    function S.Request()
        local db,who=api.account()
        if db then push("A1H|"..identifier(db,who)) end
    end

    -- Percent-escape punctuation only, keeping UTF-8 names compact.
    local function token(text)
        return (text:gsub("[%%|,;]",function(c) return ("%%%02X"):format(c:byte()) end))
    end
    local function raw(text)
        return (text:gsub("%%(%x%x)",function(hex) return string.char(tonumber(hex,16)) end))
    end
    local function publish(db,who,v)
        local board=db.tables[v]
        if not board then return end
        local head="A1R|"..identifier(db,who).."|"..v.."|"
        for i=#queue,1,-1 do
            if queue[i]:sub(1,#head)==head then queued[table.remove(queue,i)]=nil end
        end
        local msg=head
        for _,map in ipairs(R.Scenarios) do
            local rec=board.best[map.id]
            local a=rec and rec.author
            if a and db.characters[a.key] then
                local item=table.concat({map.id,rec.score,rec.grade,rec.difficulty=="heroic" and "h" or "n",
                    token(a.name),token(a.realm),a.class or ""},",")
                if #msg>#head and #msg+#item+1>api.maxMessage then push(msg); msg=head end
                if #head+#item<=api.maxMessage then msg=msg..(#msg>#head and ";" or "")..item end
            end
        end
        if #msg>#head then push(msg) end
    end
    function S.Changed(version)
        if not next(capable) then return end
        local db,who=api.account()
        if db then publish(db,who,version) end
    end

    local function trim(t,limit,stamp,keep)
        local count,oldest,age=0,nil,nil
        for key,v in pairs(t) do
            count=count+1
            local seen=stamp and v.seen or v
            if key~=keep and (not age or seen<age) then oldest,age=key,seen end
        end
        if count>limit then t[oldest]=nil end
    end
    local function bind(db,id,who)
        db.sharedPeers=db.sharedPeers or {}
        local peers=db.sharedPeers
        local peer=peers[id]
        if not peer then
            peer={tables={},aliases={}}
            peers[id]=peer
        end
        local changed=not peer.aliases[who.key]
        if changed then
            for otherId,other in pairs(peers) do
                if otherId~=id and other.aliases[who.key] then
                    other.aliases[who.key]=nil
                    if not next(other.aliases) then peers[otherId]=nil end
                end
            end
        end
        local now=time and time() or 0
        peer.seen,peer.aliases[who.key]=now,now
        trim(peer.aliases,40,false,who.key)
        trim(peers,api.maxPeers,true,id)
        return peer,changed
    end
    local function decode(db,data,v,id)
        if data=="" or data:sub(1,1)==";" or data:sub(-1)==";" or data:find(";;",1,true) then return end
        local result={}
        for item in data:gmatch("[^;]+") do
            local map,digits,grade,mode,name,realm,class=item:match("^([a-z]+),(%d+),([A-Z]+),([nh]),([^,]+),([^,]+),([A-Z]*)$")
            if not map or #digits>4 or #class>16 or result[map] then return end
            local difficulty=mode=="h" and "heroic" or "normal"
            local score=tonumber(digits)
            if not api.valid(map,score,grade,difficulty,v) then return end
            name,realm=raw(name),raw(realm)
            if realm=="" then return end
            local author=api.identity(name,realm,class~="" and class or nil)
            if not author or db.characters[author.key] then return end
            for peerId,peer in pairs(db.sharedPeers or {}) do
                if peerId~=id and peer.aliases[author.key] then return end
            end
            result[map]={score=score,grade=grade,difficulty=difficulty,author=author}
        end
        return result
    end

    function S.Receive(who,text)
        if #text>api.maxMessage then return end
        local cmd,id,tail=text:match("^A1([HR])|([0-9a-f]+)(.*)$")
        if not cmd or #id~=16 then return end
        local db,player=api.account()
        if not db or id==identifier(db,player) or db.characters[who.key] then return end
        if cmd=="H" then
            if tail~="" then return end
            local now=api.clock()
            if hellos[who.key] and now-hellos[who.key]<6 then return end
            hellos[who.key],capable[who.key]=now,true
            local _,changed=bind(db,id,who)
            if changed then api.notify() end
            publish(db,player,R.RatingVersion)
            for _,v in ipairs(api.versions) do if v~=R.RatingVersion then publish(db,player,v) end end
        else
            local version,data=tail:match("^|(%d+)|(.+)$")
            local v=tonumber(version)
            if not enabled[v] then return end
            local records=decode(db,data,v,id)
            if not records then return end
            local peer,changed=bind(db,id,who)
            capable[who.key]=true
            local best=peer.tables[v] or {}
            peer.tables[v]=best
            for map,record in pairs(records) do
                if api.better(record,best[map]) then best[map],changed=record,true end
            end
            if changed then api.notify() end
        end
    end

    function S.AppendRows(db,board,v,mapId,rows)
        if not db.sharedPeers then return end
        local authenticated,authors,groups,represented={},{},{},{}
        for id,peer in pairs(db.sharedPeers) do
            for key in pairs(peer.aliases) do authenticated[key]=id end
        end
        for id,peer in pairs(db.sharedPeers) do
            local best={}
            groups[id]=best
            for map,record in pairs(peer.tables[v] or {}) do
                local key=record.author.key
                if not authenticated[key] or authenticated[key]==id then
                    best[map]=record
                    if authors[key]==nil then authors[key]=id elseif authors[key]~=id then authors[key]=false end
                end
            end
        end
        for key,who in pairs(board.peers) do
            local id=authenticated[key]
            if not id and authors[key] then
                -- An older client may have already broadcast this author. Match a
                -- scored map before folding an unbound character into the account.
                local candidate=groups[authors[key]]
                for map,record in pairs(who.best) do
                    local other=candidate[map]
                    if other and other.author.key==key and not api.better(record,other) then id=authors[key]; break end
                end
            end
            if id and not db.characters[key] then
                represented[key]=true
                local best=groups[id]
                for map,record in pairs(who.best) do
                    if api.better(record,best[map]) then
                        best[map]={score=record.score,grade=record.grade,difficulty=record.difficulty,author=who}
                    end
                end
            end
        end
        for _,best in pairs(groups) do
            local row=api.makeRow({},best,mapId,false)
            if row then rows[#rows+1]=row end
        end
        return represented
    end
    return S
end)
