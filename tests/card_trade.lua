-- Two independent addon environments communicate only through this packet queue.
local bus, peers, transcript = {}, {}, {}
local connected=true
local function copy(value)
    if type(value)~="table" then return value end
    local result={}
    for k,v in pairs(value) do result[k]=copy(v) end
    return result
end

local function client(name,other,saved)
    local frames={}
    local e=setmetatable({}, {__index=_G})
    e._G=e
    local function unitName(unit)
        if unit=="player" then return name,"TestRealm" end
        if connected and (unit=="party1" or unit=="target") then return other,"TestRealm" end
    end
    e.UnitFullName=unitName
    e.UnitGUID=function(unit) local n=unitName(unit); return n and "Player-99-"..({Amber="100",Berry="200",Alt="300"})[n] end
    e.GetRealmName=function() return "TestRealm" end
    e.IsInGroup=function() return connected end
    e.IsInRaid=function() return false end
    e.time=function() return 1900000000 end
    e.RiftWatchAccountCollectionDB=saved and copy(saved.account)
    e.RiftWatchCollectionDB=saved and copy(saved.collection)
    e.RiftWatchTradeDB=saved and copy(saved.trade)

    e.CreateFrame=function()
        local f={events={},scripts={}}
        function f:RegisterEvent(event) self.events[event]=true end
        function f:UnregisterEvent(event) self.events[event]=nil end
        function f:SetScript(k,fn) self.scripts[k]=fn end
        frames[#frames+1]=f
        return f
    end
    e.C_ChatInfo={
        RegisterAddonMessagePrefix=function(prefix) assert(prefix=="RWCardTrade"); return 0 end,
        SendAddonMessage=function(prefix,msg,channel,target)
            assert(connected and channel=="WHISPER" and target==other.."-TestRealm" and #msg<=240)
            local p={to=other,from=name.."-TestRealm",msg=msg,channel=channel,prefix=prefix}
            bus[#bus+1]=p
            transcript[#transcript+1]=p
            return 0
        end,
    }
    for _,file in ipairs({"Core","Collection","CardTrade"}) do
        setfenv(assert(loadfile("RiftWatch/"..file..".lua")),e)()
    end
    local function event(evt,...)
        for _,f in ipairs(frames) do
            if f.events[evt] then f.scripts.OnEvent(f,evt,...) end
        end
    end
    local C,T=e.RiftWatch.Collection,e.RiftWatch.CardTrade
    event("ADDON_LOADED","RiftWatch")
    event("PLAYER_LOGIN")
    assert(C.RegisterCard("p.amber","pilot",true))
    assert(C.RegisterCard("p.berry","pilot",true))
    assert(C.RegisterPool("p.amber",{{id="p.amber",weight=1}}))
    assert(C.RegisterPool("p.berry",{{id="p.berry",weight=1}}))
    local me={C=C,T=T,event=event}
    function me.save() return {account=copy(e.RiftWatchAccountCollectionDB),collection=copy(e.RiftWatchCollectionDB),trade=copy(e.RiftWatchTradeDB)} end
    function me.tick()
        for _,f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f,6) end end
    end
    function me.mint(key)
        assert(C.Grant("test",key,1))
        return assert(C.Draw("p."..name:lower(),"draw."..key)).uid
    end
    peers[name]=me
    return me
end
local function deliver(p)
    peers[p.to].event("CHAT_MSG_ADDON",p.prefix,p.msg,p.channel,p.from)
end
local function flush(drop)
    local count=0
    while #bus>0 do
        local p=table.remove(bus,1)
        count=count+1; assert(count<60,"packet feedback loop")
        if not drop or not drop(p) then deliver(p) end
    end
end
local function kind(p,k) return p.msg:match("^[^|]+|[^|]+|([^|]+)")==k end
local A=client("Amber","Berry")
local B=client("Berry","Amber")
local ax,bx=A.mint("one"),B.mint("one")
assert(#bus==0 and not A.T.View() and not A.T.Invite("player"))
local function open()
    local id=assert(A.T.Invite("target"))
    flush()
    assert(B.T.View().phase=="invitation")
    assert(B.T.Join(id)); flush()
    assert(A.T.View().phase=="open" and B.T.View().phase=="open")
    return id
end
local function confirm(client,id)
    local v=client.T.View()
    return client.T.Confirm(id,v.ownRev,v.peerRev)
end
local id=open()
assert(not confirm(A,id))
assert(not A.T.SetOffer(id,bx))
assert(A.T.SetOffer(id,ax) and B.T.SetOffer(id,bx));flush()
assert(confirm(B,id));flush()
assert(A.T.View().peerAccepted)
local stale=A.T.View()
assert(A.T.SetOffer(id,nil));flush()
assert(not B.T.View().accepted and not A.T.View().peerAccepted)
assert(not A.T.Confirm(id,stale.ownRev,stale.peerRev))
assert(A.T.SetOffer(id,ax));flush()
assert(confirm(A,id) and confirm(B,id))
local commit,ready
flush(function(p) if kind(p,"R") then ready=p;return true end end)
local hostPreparation,guestPreparation=A.save(),B.save()
-- A different character sees the shared pilot and its lock, but does not resume
-- or cancel Amber's deal, even when in the same party as its counterparty.
local alt=client("Alt","Berry",{account=hostPreparation.account})
assert(not alt.T.View() and not alt.T.Cancel(id))
assert(alt.C.Get(ax) and alt.C.TradeReserved(ax) and not alt.C.Equip(1,"pilot",ax))
alt.tick();assert(#bus==0)
deliver(assert(ready))
flush(function(p) if kind(p,"C") then commit=p;return true end end)
assert(commit and A.T.View().phase=="committed" and B.T.View().phase=="prepared")
assert(not A.T.Cancel(id) and not B.T.SetOffer(id,nil))
assert(B.C.TradeReserved(bx) and not A.C.Get(ax) and A.C.Get(bx))
local fake=copy(commit); fake.from="Stranger-TestRealm";deliver(fake)
fake=copy(commit);fake.channel="PARTY";deliver(fake)
fake=copy(commit);fake.msg=fake.msg:gsub("1|","2|",1);deliver(fake)
assert(B.T.View().phase=="prepared" and B.C.Get(bx) and not B.C.Get(ax))
-- Simulate logout/reload on both machines with the commit packet lost.
connected=false
A=client("Amber","Berry",A.save())
B=client("Berry","Amber",B.save())
A.tick();B.tick();assert(#bus==0)
connected=true
A.tick(); B.tick(); flush()
assert(not A.T.View() and not B.T.View() and A.C.Get(bx) and B.C.Get(ax))
assert(not A.C.Get(ax) and not B.C.Get(bx))
deliver(commit);deliver(commit);flush()
assert(B.C.Get(ax) and not B.C.Get(bx) and not B.T.View())

-- One client kept its last saved preparation, while its partner already acknowledged.
B=client("Berry","Amber",guestPreparation);B.tick();flush()
assert(not B.T.View() and B.C.Get(ax) and not B.C.Get(bx) and A.C.Get(bx))
A=client("Amber","Berry",hostPreparation);A.tick();flush()
assert(not A.T.View() and A.C.Get(bx) and not A.C.Get(ax) and B.C.Get(ax))

-- Cancellation after the receiver has prepared waits for the initiator's decision.
id=open()
assert(A.T.SetOffer(id,bx) and B.T.SetOffer(id,ax));flush()
assert(confirm(A,id) and confirm(B,id))
flush(function(p) return kind(p,"R") end)
assert(A.T.View().phase=="preparing" and B.T.View().phase=="prepared")
assert(B.T.Cancel(id) and B.C.TradeReserved(ax))
flush(function(p) return kind(p,"X") end)
assert(not A.T.View() and B.T.View().phase=="prepared")
B.tick();flush()
assert(not B.T.View() and not B.C.TradeReserved(ax) and A.C.Get(bx) and B.C.Get(ax))

-- A gift still needs two confirmations; delayed packets from previous trades do nothing.
id=open();assert(A.T.SetOffer(id,bx));flush()
assert(confirm(A,id));flush();assert(A.C.Get(bx) and not B.C.Get(bx))
for _,p in ipairs({commit}) do deliver(p) end
flush()
assert(confirm(B,id));flush()
assert(B.C.Get(bx) and B.C.Get(ax) and not A.C.Get(bx))
id=open();assert(B.T.Cancel(id));flush()
assert(not A.T.View() and not B.T.View())
assert(not B.T.Join(id) and A.T.Result(id)=="cancelled" and B.T.Result(id)=="cancelled")
-- Decline an unopened invitation. Duplicate invites and incompatible peers cannot reopen it.
id=assert(A.T.Invite("party1"))
local invite=bus[1]
flush();assert(B.T.Cancel(id));flush()
deliver(invite);flush()
assert(not B.T.View() and B.T.Result(id)=="cancelled")
id=assert(A.T.Invite("party1"))
invite=table.remove(bus,1)
invite.msg=invite.msg:gsub("^1|","2|")
deliver(invite);flush()
assert(not A.T.View() and not B.T.View() and A.T.Result(id)=="incompatible")
print("card_trade passed")
