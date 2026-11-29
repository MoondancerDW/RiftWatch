local R = RiftWatch
local C = R.Collection
local frame = CreateFrame("Frame")
local observed = {}
local encounter

-- Creature ranks 2 and 4 from QuestieDB's Forever 1.1.6 catalogue (4377c981).
-- This ID-only fallback lets healers receive credit without ever targeting the NPC.
local rareIDs = {
    61,79,99,100,462,472,503,506,507,519,520,521,534,572,573,
    574,584,596,599,601,616,723,763,771,947,1037,1063,1106,1112,1119,
    1130,1132,1137,1140,1260,1398,1399,1424,1425,1531,1533,1552,1720,1837,1838,
    1839,1841,1843,1844,1847,1848,1849,1850,1851,1885,1910,1911,1920,1936,1944,
    1948,2090,2108,2172,2175,2184,2186,2191,2192,2258,2283,2447,2452,2453,2476,
    2541,2598,2600,2601,2602,2603,2604,2605,2606,2609,2744,2749,2751,2752,2753,
    2754,2779,2850,2931,3056,3068,3253,3270,3295,3398,3470,3535,3581,3586,3652,
    3672,3735,3736,3773,3792,3872,4015,4030,4066,4132,4339,4380,4425,4842,5343,
    5345,5346,5347,5348,5349,5350,5352,5354,5356,5367,5399,5400,5785,5786,5787,
    5789,5790,5793,5794,5795,5796,5797,5798,5799,5800,5807,5808,5809,5822,5823,
    5824,5826,5827,5828,5829,5830,5831,5832,5834,5835,5836,5837,5838,5841,5842,
    5847,5848,5849,5851,5859,5863,5864,5865,5912,5915,5916,5928,5930,5931,5932,
    5933,5934,5935,5937,6118,6228,6488,6489,6490,6581,6582,6583,6584,6585,6646,
    6647,6648,6649,6650,6651,6652,7015,7016,7017,7057,7104,7137,7846,7895,8199,
    8200,8201,8202,8203,8204,8205,8206,8207,8208,8210,8211,8212,8213,8214,8215,
    8216,8217,8218,8219,8277,8278,8279,8280,8281,8282,8283,8296,8297,8298,8299,
    8300,8301,8302,8303,8304,8503,8660,8923,8924,8976,8978,8979,8981,9046,9217,
    9218,9219,9417,9596,9602,9604,9718,9736,10077,10078,10080,10081,10082,10119,10196,
    10197,10198,10199,10200,10201,10202,10203,10236,10237,10238,10239,10263,10356,10357,10358,
    10359,10376,10393,10509,10558,10559,10584,10639,10640,10641,10642,10643,10644,10647,10808,
    10809,10817,10818,10819,10820,10821,10822,10823,10824,10825,10826,10827,10828,11383,11447,
    11497,11498,11580,11688,12037,12116,12237,12431,12432,12433,13896,13977,14016,14018,14019,
    14221,14222,14223,14224,14225,14226,14227,14228,14229,14230,14231,14232,14233,14234,14235,
    14236,14237,14266,14267,14268,14269,14270,14271,14272,14273,14275,14276,14277,14278,14279,
    14280,14281,14339,14340,14341,14342,14343,14344,14345,14424,14425,14426,14427,14428,14429,
    14430,14431,14432,14433,14445,14446,14447,14448,14454,14457,14461,14464,14471,14472,14473,
    14474,14475,14476,14477,14478,14479,14487,14488,14490,14491,14492,14697,16379,16380,17075,
    203079,204070,205382,208124,208812,208841,208842,208843,208844,208845,208846,208847,209742,209928,210107,
    211764,211765,211951,211965,214456,216670,217836,218273,221333,222243,222726,224965,228611,228673,228721,
    228728,228814,228969,228970,231661,232215,232216,232556,232557,240797,242577,242827,243046,243893,247032,
    247412,249226,249231,249232,249233,249238,249473,250034,250352,250355,250936,251494,255183,255699,255887,
    256028,256410,256492,256830,256892,257034,258032,259385,259388,259394,259398,259758,259801,260468,260823,
    261662,261993,262716,263141,263935,264172,264177,266901,269104,269111,269151,271080,274300,276061,276089,
    276099,276101,276105,276108,276109,276111,276180,276189,276194,276198,277981,
}
local rare = {}
for _,id in ipairs(rareIDs) do rare[id]=true end

-- Classic and Forever encounter identifiers for the same bosses.
local aliases = {
    [486]=3588,[487]=3587,[488]=3589,[490]=3586,[491]=3585,[492]=3583,[493]=3584,
    [2697]=2916,[2699]=2915,[2710]=2913,[2761]=2916,[2762]=2915,[2763]=2914,
    [2764]=2913,[2765]=2912,[2766]=2911,[2767]=2910,[2814]=3582,[2825]=2911,
    [2891]=2910,[2899]=2771,[2925]=2768,[2927]=2770,[2928]=2769,[2940]=2772,
    [2952]=3582,[2956]=3583,[2959]=3584,
}

-- These optional encounters sometimes send only the normal credit-for-kill event.
local optionalBoss = {
    [48]={[12902]=2913,[207356]=2913}, -- Blackfathom Deeps: Lorgus Jett
    [2959]={[246931]=3312},            -- City of Dalaran: Mana Wraith
    [2998]={[260808]=3644},            -- Excavation Site: Highland Horror
}

local function public(value)
    if not issecretvalue or not issecretvalue(value) then return value end
end

local function db()
    if RiftWatchWorldCombatDB==nil then RiftWatchWorldCombatDB={version=1,sequence=0} end
    local s=RiftWatchWorldCombatDB
    if type(s)~="table" or s.version~=1 or type(s.sequence)~="number" then return end
    local actor=UnitGUID and public(UnitGUID("player"))
    if actor then
        if s.owner and s.owner~=actor then return end
        s.owner=actor
    end
    if s.pending==nil and s.salt==nil then
        s.salt=("%x-%x"):format((GetServerTime or time)(),math.random(1,0xffffff))
        s.pending={}
    end
    if type(s.salt)=="string" and type(s.pending)=="table" then return s end
end

-- Only server observations enter the personal outbox. The receipt specifies the
-- source and event, not a writable quantity. Detect hand edits before settlement.
local function check(s,receipt)
    local text="RiftWatch-world-1/"..s.salt.."/"..receipt
    local hash=5381
    for i=1,#text do hash=(hash*131+text:byte(i))%2147483647 end
    return ("%08x"):format(hash)
end

local function settle(s,receipt)
    if UnitGUID and not public(UnitGUID("player")) then return end
    if type(receipt)~="string" or #receipt>150 or s.pending[receipt]~=check(s,receipt) then return end
    local source,key=receipt:match("^([a-z]+)|(.+)$")
    local ok
    if source=="dungeon" and key:match("^[1-9]%d*$") then
        ok=C.Grant(source,key,1)
    elseif source=="rare" and (key:match("^Creature%-[%w%-]+$") or key:match("^Vehicle%-[%w%-]+$")) then
        ok=C.GrantCharacter(source,key,1,true)
    elseif source=="battleground" and key:match("^%d+/%d+/%d+$") then
        ok=C.GrantCharacter(source,key,2)
    end
    if ok then s.pending[receipt]=nil; return true end
end

local function pay(source,key)
    local s=db()
    if not s then return end
    local receipt=source.."|"..key
    if s.pending[receipt]==nil then s.pending[receipt]=check(s,receipt) end
    return settle(s,receipt)
end

local function retry()
    local s=db()
    if s then
        for receipt in pairs(s.pending) do settle(s,receipt) end
    end
end

local function instance()
    if GetInstanceInfo then
        local _,kind,_,_,_,_,_,map=GetInstanceInfo()
        return public(kind),public(map)
    end
end

local function creature(guid)
    if type(guid)~="string" or not (guid:match("^Creature%-") or guid:match("^Vehicle%-")) then return end
    if C_CreatureInfo and C_CreatureInfo.GetCreatureID then
        local id=public(C_CreatureInfo.GetCreatureID(guid))
        if id then return id end
    end
    return tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
end

local function observe(unit,livingObservation)
    if not unit or not UnitGUID or not UnitClassification then return end
    local guid=public(UnitGUID(unit))
    local id=creature(guid)
    if not id then return end
    local rank=public(UnitClassification(unit))
    if rank then observed[id]=(rank=="rare" or rank=="rareelite") end
    local s=livingObservation and db()
    if s and (observed[id] or (observed[id]==nil and rare[id])) and UnitIsDead
        and public(UnitIsDead(unit))==false and not s.pending["rare|"..guid] and public(UnitGUID("player")) then
        -- Some creatures can respawn with the same GUID. Only a new living unit
        -- observation rearms that GUID. A corpse or a repeated death event cannot.
        C.RearmCharacter("rare",guid)
    end
end

-- PARTY_KILL is the client's party kill credit, unlike UNIT_DIED, which includes bystanders.
-- If the attacker is a visible player also confirm their group membership. Party pets and
-- guardians can supply a creature GUID or a restricted attacker identity.
local function partyCredit(attacker)
    if type(attacker)~="string" or not attacker:match("^Player%-") or not UnitGUID then return true end
    if attacker==public(UnitGUID("player")) then return true end
    local raid=IsInRaid and IsInRaid()
    local n=GetNumGroupMembers and GetNumGroupMembers() or 0
    for i=1,n do
        if attacker==public(UnitGUID((raid and "raid" or "party")..i)) then return true end
    end
    return false
end

local function kill(attacker,target)
    target=public(target)
    local id=creature(target)
    if not id or not partyCredit(public(attacker)) then return end
    local kind,map=instance()
    local group=kind=="party" and optionalBoss[map]
    if group and group[id] then pay("dungeon",tostring(group[id])) end
    local unit=UnitTokenFromGUID and public(UnitTokenFromGUID(target))
    if unit then observe(unit) end
    local rank=observed[id]
    if rank==false or not (rank or rare[id]) then return end
    pay("rare",target)
end

local function match(winner,activeEvent)
    local kind,map=instance()
    local s=db()
    if not s or not kind then return end
    -- Keep the last receipt outside PvP. Map data briefly reports "none" on
    -- loading screens, including a reload into an already-paid final scoreboard.
    if kind~="pvp" then return end
    if C_Commentator and C_Commentator.IsSpectating and public(C_Commentator.IsSpectating()) then return end
    if not map or not C_PvP then return end
    local complete=C_PvP.IsMatchComplete and public(C_PvP.IsMatchComplete())
    local m=s.active
    local engaged=(activeEvent or (C_PvP.GetActiveMatchState and
        public(C_PvP.GetActiveMatchState())==((Enum and Enum.PvPMatchState and Enum.PvPMatchState.Engaged) or 3)))
    if not m or m.map~=map or ((m.finished or m.awaiting) and engaged and complete==false) then
        s.sequence=s.sequence+1
        m={map=map,key=map.."/"..(GetServerTime or time)().."/"..s.sequence}
        s.active=m
    end
    if m.finished then return end
    if winner==nil and complete and C_PvP.GetActiveMatchWinner then winner=public(C_PvP.GetActiveMatchWinner()) end
    if type(winner)~="number" then return end
    -- The results screen in Forever uses the assigned team index, including mercenaries.
    local team=GetBattlefieldArenaFaction and public(GetBattlefieldArenaFaction())
    if team~=0 and team~=1 then return end
    if winner==team then
        m.awaiting=true
        if pay("battleground",m.key) then m.finished,m.awaiting=true,nil end
    else
        m.finished=true
    end
end

for _,event in ipairs({"PARTY_KILL","ENCOUNTER_START","ENCOUNTER_END","BOSS_KILL","PVP_MATCH_ACTIVE",
    "PVP_MATCH_COMPLETE","PVP_MATCH_STATE_CHANGED","PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED",
    "UPDATE_BATTLEFIELD_SCORE","NAME_PLATE_UNIT_ADDED","PLAYER_TARGET_CHANGED","UPDATE_MOUSEOVER_UNIT"}) do
    frame:RegisterEvent(event)
end

frame:SetScript("OnEvent",function(_,event,a,b,c,d,e)
    if event=="PARTY_KILL" then
        kill(a,b)
    elseif event=="NAME_PLATE_UNIT_ADDED" then
        observe(public(a),true)
    elseif event=="PLAYER_TARGET_CHANGED" then
        observe("target",true)
    elseif event=="UPDATE_MOUSEOVER_UNIT" then
        observe("mouseover",true)
    elseif event=="PLAYER_REGEN_ENABLED" then
        retry()
    elseif event=="PLAYER_ENTERING_WORLD" then
        encounter=nil
        retry()
        match()
    elseif event=="ENCOUNTER_START" then
        encounter=public(a)
    elseif event=="ENCOUNTER_END" or event=="BOSS_KILL" then
        local id=public(a) or encounter
        if instance()=="party" and type(id)=="number" and id>0 and
            (event=="BOSS_KILL" or public(e)==1 or public(e)==true) then
            pay("dungeon",tostring(aliases[id] or id))
        end
        if event=="ENCOUNTER_END" then encounter=nil end
    else
        match(event=="PVP_MATCH_COMPLETE" and public(a) or nil,event=="PVP_MATCH_ACTIVE")
    end
end)
