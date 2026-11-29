-- Actual leaderboard modules in independent WoW Lua environments, on one simulated group channel.
local clients,group,route,bus,wire={},{},{},{},{}
local now=0
local classes={Alice="MAGE",Bob="WARRIOR",Friend="HUNTER",Guest="ROGUE",Old="DRUID"}
local function copy(value)
    if type(value)~="table" then return value end
    local c={};for k,v in pairs(value) do c[k]=copy(v) end;return c
end
local function login(name,account,character,extended)
    local e=setmetatable({},{__index=_G});e._G=e
    local function load(path) setfenv(assert(loadfile(path)),e)() end
    load("tests/frame_mock.lua")
    e.GetRealmName=function() return "Home" end
    e.GetTime=function() return now end
    e.time=function() return math.floor(now)+10000 end
    local function unit(u)
        if u=="player" then return name end
        local index=tonumber(u:match("^party(%d+)$"))
        return index and route[name] and route[name][index]
    end
    e.UnitFullName=function(u) local n=unit(u);if n then return n,"Home" end end
    e.UnitClass=function(u) local n=unit(u);if n then return classes[n],classes[n] end end
    e.IsInGroup=function() return route[name] and #route[name]>0 end
    e.IsInRaid=function() return false end
    e.C_ChatInfo={
        RegisterAddonMessagePrefix=function(tag) assert(tag=="RiftWatchLB");return true end,
        SendAddonMessage=function(tag,body,scope)
            assert(tag=="RiftWatchLB" and scope=="PARTY" and #body<=240)
            wire[#wire+1]={name=name,body=body}
            for _,recipient in ipairs(route[name]) do bus[#bus+1]={recipient,name,body} end
            return true
        end
    }
    e.RiftWatchAccountLeaderDB=copy(account)
    e.RiftWatchLeaderDB=copy(character)
    for _,f in ipairs({"Core","Scenarios","Boss","Objectives","Score","Leaders"}) do load("RiftWatch/"..f..".lua") end
    if extended then load("RiftWatch/AccountLeaders.lua") end
    e.MockDispatchEvent("PLAYER_LOGIN")
    clients[name]=e
    return e,e.RiftWatch.Leaders
end
local function join(...)
    group={...};route={}
    for _,a in ipairs(group) do
        route[a]={}
        for _,b in ipairs(group) do if a~=b then table.insert(route[a],b) end end
    end
    for _,e in pairs(clients) do e.MockDispatchEvent("GROUP_ROSTER_UPDATE") end
end
local function step(time,drop)
    for i=1,time*10 do
        now=now+.1
        for _,n in ipairs(group) do clients[n].MockTick(.1) end
        local sent=bus;bus={}
        for _,p in ipairs(sent) do
            if not drop or not drop(p) then
                clients[p[1]].MockDispatchEvent("CHAT_MSG_ADDON","RiftWatchLB",p[3],"PARTY",p[2].."-Home")
            end
        end
    end
end
local function row(L,who,map,v)
    for _,r in ipairs(L.Rows(map,v)) do if r.name==who then return r end end
end
local alice,A=login("Alice",nil,nil,false)
local friend,F=login("Friend",nil,nil,true)
local guest,G=login("Guest",nil,nil,true)
assert(A.Record("defense",1010,"S","normal"))
assert(F.Record("defense",820,"A","normal"))
assert(G.Record("mines",965,"A","normal"))
join("Alice","Friend","Guest");step(18)
assert(row(F,"Alice").total==1010 and row(F,"Guest").total==965)
local accountA=copy(alice.RiftWatchAccountLeaderDB)
join("Friend","Guest")
clients.Alice=nil
local bob,B=login("Bob",accountA,nil,true)
local total=1010
for i,m in ipairs(bob.RiftWatch.Scenarios) do
    if m.id~="defense" then assert(B.Record(m.id,850+i,"A","normal"));total=total+850+i end
end
assert(B.Record("convoy",1360,"SSS","heroic",bob.RiftWatch.ObjectiveRatingVersion))
local old,O=login("Old",nil,nil,false)
join("Bob","Friend","Guest","Old");step(32)
assert(#F.Rows()==3 and row(F,"Alice").total==total and row(F,"Alice").class=="MAGE")
assert(row(F,"Bob","convoy").total==total and row(F,"Bob","convoy").class=="WARRIOR")
assert(row(B,"Alice").mine and row(B,"Alice").total==row(F,"Alice").total)
assert(row(F,"Bob","convoy",bob.RiftWatch.ObjectiveRatingVersion).grade=="SSS")
assert(row(O,"Bob").total==total-1010 and not row(O,"Alice"),"old receiver can only attribute Bob's personal results")
assert(not F.HasVictory("convoy"),"peer data must not grant local progression")
local accountId,fragments,hellos=nil,0,0
for _,p in ipairs(wire) do
    if p.name=="Bob" and p.body:sub(1,2)=="A1" then
        assert(not p.body:find("Guest",1,true) and not p.body:find("Friend",1,true))
        local id=p.body:match("^A1[HR]|([a-f0-9]+)")
        assert(id and #id==16 and (not accountId or accountId==id))
        accountId=id
        if p.body:match("^A1R|%x+|5|") then fragments=fragments+1 end
        if p.body:match("^A1H|") then hellos=hellos+1 end
    end
end
assert(accountId and fragments>=2 and hellos<=2)
-- Returning on Alice's updated client binds the same public account to another sender.
local savedFriend,personalFriend=copy(friend.RiftWatchAccountLeaderDB),copy(friend.RiftWatchLeaderDB)
join(); clients.Bob=nil
alice,A=login("Alice",bob.RiftWatchAccountLeaderDB,alice.RiftWatchLeaderDB,true)
friend,F=login("Friend",savedFriend,personalFriend,true)
assert(row(F,"Alice").total==total and #F.Rows()==3)
assert(A.Record("defense",1020,"S","normal"))
join("Alice","Friend");step(20)
assert(row(F,"Alice").score==1020 and row(F,"Alice").total==total+10 and #F.Rows()==3)
assert(row(F,"Bob","convoy").total==total+10 and alice.RiftWatchAccountLeaderDB.shareId==accountId)
local valid="A1R|"..accountId.."|5|defense,1210,SSS,h,Alice,Home,MAGE"
for _,bad in ipairs({{"Unknown-Home",valid,"PARTY"},{"Alice-Home",valid,"GUILD"},
    {"Alice-Home",valid..";bad","PARTY"},{"Alice-Home",valid:gsub("|5|","|99|"),"PARTY"},
    {"Alice-Home",valid:gsub("Alice,Home","Friend,Home"),"PARTY"},
    {"Alice-Home",valid:gsub("Alice,Home","Guest,Home"),"PARTY"}}) do
    friend.MockDispatchEvent("CHAT_MSG_ADDON","RiftWatchLB",bad[2],bad[3],bad[1])
end
assert(row(F,"Alice").score==1020 and row(F,"Alice").total==total+10)
print("shared leaderboard passed")
