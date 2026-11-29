local R = RiftWatch
local Cards = R.Collection
local Trade = {Version=1}
R.CardTrade = Trade

-- V1 exchanges zero or one card on either side, using direct whispers to group members.
-- Account inventory owns escrow; the character that started a trade owns its wire identity.
-- Other characters may use the rest of the inventory while this character is logged out.
local prefix = "RWCardTrade"
local frame = CreateFrame("Frame")
local sendMessage, invitation
local retryAfter = 0
local phases = {invited=true, open=true, preparing=true, prepared=true, committing=true, committed=true}

local function revision(n)
    return type(n)=="number" and n==math.floor(n) and n>=0 and n<=2147483647
end

local function database()
    if RiftWatchTradeDB==nil then RiftWatchTradeDB={version=1, sequence=0, history={}} end
    local db=RiftWatchTradeDB
    if type(db)~="table" or db.version~=1 or not revision(db.sequence) or type(db.history)~="table" then return end
    local a=db.active
    if a and (type(a)~="table" or not phases[a.phase] or type(a.id)~="string" or type(a.peer)~="string"
        or type(a.host)~="boolean" or not revision(a.ownRev) or not revision(a.peerRev)) then return end
    return db
end

local function number(text)
    if type(text)=="string" and #text<=10 and text:match("^%d+$") then
        local n=tonumber(text)
        if n<=2147483647 and tostring(n)==text then return n end
    end
end

local function realmName()
    local realm=GetNormalizedRealmName and GetNormalizedRealmName()
    if realm and realm~="" then return realm end
    return (GetRealmName and GetRealmName()) or ""
end

local function nameKey(name)
    if type(name)~="string" or name=="" then return end
    local first,realm=name:match("^([^%-]+)%-(.+)$")
    return ((first or name).."-"..(realm or realmName()):gsub("%s+","")):lower()
end

local function member(key, guid)
    if not UnitGUID or not IsInGroup then return end
    local instance=LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
    if not instance and not IsInGroup() then return end
    local raid=IsInRaid and (instance and IsInRaid(LE_PARTY_CATEGORY_INSTANCE) or IsInRaid())
    for i=1,(raid and 40 or 4) do
        local unit=(raid and "raid" or "party")..i
        local id=UnitGUID(unit)
        if id and id~=UnitGUID("player") and (not guid or guid==id) then
            local name,realm
            if UnitFullName then name,realm=UnitFullName(unit) end
            if not name and UnitName then name,realm=UnitName(unit) end
            if name then
                local full=name.."-"..((realm and realm~="") and realm or realmName()):gsub("%s+","")
                if not key or nameKey(full)==key then return id,full end
            end
        end
    end
end

local function packet(s, kind, data)
    if not sendMessage then return end
    local _,to=member(nil,s.peer)
    if not to then return end
    local msg=Trade.Version.."|"..s.id.."|"..kind
    if data then msg=msg.."|"..data end
    if #msg>240 then return end
    local ok,result=pcall(sendMessage,prefix,msg,"WHISPER",to)
    return ok and (result==nil or result==true or result==0)
end

local function revisions(s)
    if s.host then return s.ownRev.."."..s.peerRev end
    return s.peerRev.."."..s.ownRev
end

local function manifest(card)
    return card and {{uid=card.uid,id=card.id}} or {}
end

local function lock(s)
    local tx=s.id.."."..revisions(s)
    if not Cards.TradeLock(tx,manifest(s.own),manifest(s.other)) then return false end
    s.tx=tx
    return true
end

local function unlock(s)
    if s.tx and not Cards.TradeCancel(s.tx) then return false end
    s.tx=nil
    return true
end

local function finish(db,s,decision)
    db.history[s.id]={peer=s.peer,decision=decision,host=s.host,acceptedRevision=revisions(s)}
    db.active=nil
    frame:SetScript("OnUpdate",nil)
end

local function abort(db,s)
    if not unlock(s) then return false end
    local decision=s.host and "X" or "B"
    finish(db,s,decision)
    packet(s,decision)
    return true
end

local function offerText(rev,card)
    return rev.."|"..(card and card.uid or "-").."|"..(card and card.id or "-")
end

local function sendState(s)
    if s.phase=="invited" then packet(s,"I")
    elseif s.phase=="open" then
        if not s.host then packet(s,"J") end
        packet(s,"O",offerText(s.ownRev,s.own))
        if s.accepted then packet(s,"A",revisions(s)) end
    elseif s.phase=="preparing" then packet(s,"P",revisions(s))
    elseif s.phase=="prepared" then
        if s.cancelRequested then packet(s,"B") else packet(s,"R",revisions(s)) end
    elseif s.phase=="committing" or s.phase=="committed" then
        if s.phase=="committing" then
            if not Cards.TradeCommit(s.tx) then return end
            s.phase="committed"
        end
        packet(s,"C",revisions(s))
    end
end

local function retry(_,elapsed)
    retryAfter=retryAfter+elapsed
    if retryAfter<5 then return end
    retryAfter=0
    local db=database()
    if db and db.active then
        if Cards.Ready() then sendState(db.active) end
    else frame:SetScript("OnUpdate",nil) end
end

local function start(s)
    local db=database()
    db.active=s
    retryAfter=0
    frame:SetScript("OnUpdate",retry)
    sendState(s)
end

local function tryPrepare(db,s)
    if s.host and s.phase=="open" and s.accepted and s.peerAccepted then
        if not lock(s) then return abort(db,s) end
        s.phase="preparing"
        packet(s,"P",revisions(s))
    end
end

local function session(id,peer,host,phase)
    return {id=id,peer=peer,host=host,phase=phase,ownRev=0,peerRev=0}
end

-- All public actions take the session id returned by View. Confirm additionally
-- takes both revisions shown to the player so a late click cannot approve a counteroffer.
function Trade.Invite(unit)
    local db=database()
    if not db or db.active or not Cards.Ready() or not sendMessage or type(unit)~="string" or not UnitGUID then return false end
    local peer=UnitGUID(unit)
    local owner=UnitGUID("player")
    if not owner or not owner:match("^[%w%-]+$") or #owner>48 or not peer or not member(nil,peer) then return false end
    if db.sequence>=2147483647 then return false end
    db.sequence=db.sequence+1
    local id=owner.."."..db.sequence
    invitation=nil
    start(session(id,peer,true,"invited"))
    return id
end

function Trade.Join(id)
    local db=database()
    local pending=invitation
    if not db or db.active or not Cards.Ready() or not pending or pending.id~=id or not member(nil,pending.peer) then return false end
    invitation=nil
    start(session(id,pending.peer,false,"open"))
    return true
end

function Trade.View()
    local db=database()
    if not db then return end
    local s=db.active or invitation
    if not s then return end
    local function copy(card) return card and {id=card.id,uid=card.uid} end
    local _,peerName=member(nil,s.peer)
    return {id=s.id,peer=s.peer,peerName=peerName,phase=s.phase,own=copy(s.own),other=copy(s.other),
        ownRev=s.ownRev,peerRev=s.peerRev,accepted=s.accepted or false,peerAccepted=s.peerAccepted or false}
end

function Trade.Result(id)
    local db=database()
    local receipt=db and db.history[id]
    if type(receipt)=="table" then
        if receipt.decision=="D" then return "complete" end
        if receipt.decision=="V" then return "incompatible" end
        return "cancelled"
    end
end

function Trade.SetOffer(id,uid)
    local db=database()
    local s=db and db.active
    if not s or s.id~=id or s.phase~="open" or s.ownRev>=2147483647 then return false end
    local card
    if uid~=nil then
        card=Cards.Get(uid)
        if not card or not Cards.TradeCard(uid,card.id) or Cards.IsEquipped(uid) or Cards.TradeReserved(uid) then return false end
        card={id=card.id,uid=uid}
    end
    s.own=card
    s.ownRev=s.ownRev+1
    s.accepted,s.peerAccepted=nil,nil
    packet(s,"O",offerText(s.ownRev,card))
    return true
end

function Trade.Confirm(id,ownRev,peerRev)
    local db=database()
    local s=db and db.active
    if not s or s.id~=id or s.phase~="open" or s.ownRev~=ownRev or s.peerRev~=peerRev or (not s.own and not s.other) then return false end
    s.accepted=true
    packet(s,"A",revisions(s))
    tryPrepare(db,s)
    return true
end

function Trade.Cancel(id)
    local db=database()
    if not db then return false end
    if invitation and invitation.id==id then
        local pending=invitation
        invitation=nil
        db.history[id]={peer=pending.peer,decision="B"}
        packet(pending,"B")
        return true
    end
    local s=db.active
    if not s or s.id~=id or s.phase=="committing" or s.phase=="committed" then return false end
    if s.phase=="prepared" then
        -- A decision may already be in transit. Only the coordinator can release escrow here.
        s.cancelRequested=true
        packet(s,"B")
        return true
    end
    return abort(db,s)
end

local function newOffer(db,s,fields)
    local rev=number(fields[4])
    if #fields~=6 or not rev or rev<=s.peerRev then return end
    if s.phase~="open" and s.phase~="preparing" then return end
    local uid,id=fields[5],fields[6]
    local card
    if uid~="-" or id~="-" then
        if not Cards.TradeCard(uid,id) then abort(db,s); return end
        card={uid=uid,id=id}
    end
    if not unlock(s) then return end
    s.phase,s.peerRev,s.other="open",rev,card
    s.accepted,s.peerAccepted=nil,nil
end

local function receive(tag,text,channel,sender)
    if tag~=prefix or channel~="WHISPER" or type(text)~="string" or #text>240 or not Cards.Ready() then return end
    local key=nameKey(sender)
    if not key then return end
    local peer=member(key)
    if not peer then return end
    local fields={}
    for word in (text.."|"):gmatch("([^|]*)|") do fields[#fields+1]=word end
    local version,id,kind=fields[1],fields[2],fields[3]
    if not kind or #fields>6 then return end
    local owner,seq=id:match("^([%w%-]+)%.(%d+)$")
    if not owner or #owner>48 or not number(seq) or seq=="0" then return end
    local address={peer=peer,id=id}
    if version~=tostring(Trade.Version) then
        if kind=="I" and owner==peer and #fields==3 then packet(address,"V") end
        if kind~="V" then return end
    end
    local db=database()
    if not db then return end
    local s=db.active
    if not s or s.peer~=peer or s.id~=id then
        local old=db.history[id]
        if type(old)=="table" then
            if old.peer~=peer then return end
            if old.decision=="D" then
                -- A peer can reload an earlier saved preparation after both sides
                -- finished. Repeat the matching decision, with its exact revisions.
                if old.host and (kind=="B" or kind=="R" and fields[4]==old.acceptedRevision) then
                    packet(address,"C",old.acceptedRevision)
                elseif not old.host and fields[4]==old.acceptedRevision then
                    if kind=="P" then packet(address,"R",old.acceptedRevision)
                    elseif kind=="C" then packet(address,"D") end
                end
            elseif kind~="D" and kind~="X" and kind~="V" then packet(address,old.decision) end
        elseif kind=="I" and #fields==3 and owner==peer then
            if s then packet(address,"B")
            else invitation={id=id,peer=peer,phase="invitation"} end
        elseif kind=="X" and invitation and invitation.peer==peer and invitation.id==id then invitation=nil end
        return
    end
    if kind=="O" then newOffer(db,s,fields); return end
    local agreed=fields[4]==revisions(s) and #fields==4 and (s.own or s.other)
    if kind=="J" and #fields==3 and s.host and s.phase=="invited" then
        s.phase="open"
        packet(s,"O",offerText(s.ownRev,s.own))
    elseif kind=="I" and #fields==3 and not s.host and s.phase=="open" then packet(s,"J")
    elseif kind=="V" and #fields==3 and s.host and s.phase=="invited" then finish(db,s,"V")
    elseif #fields==3 and ((kind=="X" and not s.host) or (kind=="B" and s.host)) then
        if s.host and (s.phase=="committing" or s.phase=="committed") then sendState(s)
        else abort(db,s) end
    elseif kind=="A" and agreed and s.phase=="open" then
        s.peerAccepted=true
        tryPrepare(db,s)
    elseif kind=="P" and agreed and not s.host and s.phase=="open" and s.accepted then
        if not lock(s) then abort(db,s); return end
        s.phase,s.peerAccepted="prepared",true
        sendState(s)
    elseif kind=="R" and agreed and s.host and s.phase=="preparing" then
        s.phase="committing"
        sendState(s)
    elseif kind=="C" and agreed and not s.host and s.phase=="prepared" then
        if not Cards.TradeCommit(s.tx) then return end
        finish(db,s,"D")
        packet(s,"D")
    elseif kind=="D" and #fields==3 and s.host and s.phase=="committed" then finish(db,s,"D") end
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent",function(_,event,...)
    if event=="CHAT_MSG_ADDON" then receive(...); return end
    local api=C_ChatInfo
    local register=api and api.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
    local send=api and api.SendAddonMessage or SendAddonMessage
    if not register or not send or (api and api.AreOutgoingAddonChatMessagesRestricted and api.AreOutgoingAddonChatMessagesRestricted()) then return end
    local ok,result=pcall(register,prefix)
    if ok and (result==nil or result==true or result==0 or result==1) then
        sendMessage=send
        local db=RiftWatchTradeDB and database()
        if db and db.active then frame:SetScript("OnUpdate",retry) end
    end
end)
