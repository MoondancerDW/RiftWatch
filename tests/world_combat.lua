-- Real account wallet, native Forever event payloads, two characters and UI reloads.
local secret={}
function issecretvalue(value) return value==secret end
local char="A"
local now,kind,map=1700000000,"none",0
local ids={pet="Pet-0-1",party1="Player-1-Friend"}
local ranks,byGUID,dead={},{},{}
function UnitIsDead(unit) return dead[unit] end
local function creature(id,spawn) return "Creature-0-1-48-2-"..id.."-"..spawn end
function UnitFullName(u) if u=="player" then return char,"Realm" end end
function UnitGUID(u) if u=="player" then return "Player-1-"..char end return ids[u] end
function UnitClassification(u) return ranks[u] end
function UnitTokenFromGUID(guid) return byGUID[guid] end
function GetInstanceInfo() return "zone",kind,nil,nil,nil,nil,nil,map end
function GetServerTime() return now end
function IsInRaid() return false end
function GetNumGroupMembers() return 2 end
local complete,winningTeam,myTeam,spectating=false,nil,1,false
C_PvP={IsMatchComplete=function() return complete end,GetActiveMatchWinner=function() return winningTeam end}
C_Commentator={IsSpectating=function() return spectating end}
function GetBattlefieldArenaFaction() return myTeam end
local function boot()
    dofile("tests/frame_mock.lua")
    dofile("RiftWatch/Core.lua")
    dofile("RiftWatch/Collection.lua")
    dofile("RiftWatch/WorldCombat.lua")
    AddonLoaded()
    MockDispatchEvent("PLAYER_ENTERING_WORLD")
    return RiftWatch.Collection
end
local C=boot()
local function balance(n) assert(C.Balance()==n,"wanted "..n.." got "..tostring(C.Balance())) end
-- A wipe, raid or open-world boss never counts. Two successful events for one boss do.
MockDispatchEvent("BOSS_KILL",3001)
kind,map="raid",100
MockDispatchEvent("BOSS_KILL",3002)
kind,map="party",48
MockDispatchEvent("ENCOUNTER_START",2710)
MockDispatchEvent("ENCOUNTER_END",2710,"boss",1,5,0)
balance(0)
MockDispatchEvent("ENCOUNTER_START",2710)
MockDispatchEvent("ENCOUNTER_END",secret,"boss",1,5,1)
MockDispatchEvent("BOSS_KILL",2913)
balance(1)
-- Some optional bosses report only party kill. The same credit reconciles with encounter IDs.
kind,map="party",2998
MockDispatchEvent("PARTY_KILL",ids.party1,creature(260808,1))
MockDispatchEvent("BOSS_KILL",3644)
balance(2)
local old=RiftWatchWorldCombatDB
char="B"; RiftWatchWorldCombatDB=nil
C=boot()
MockDispatchEvent("BOSS_KILL",3644)
balance(2)
MockDispatchEvent("ENCOUNTER_END",3003,"boss",1,5,secret)
balance(2)
MockDispatchEvent("BOSS_KILL",3003)
balance(3)

kind,map="none",0
local first,second=creature(79,12),creature(79,13)
MockDispatchEvent("PARTY_KILL","Player-9-Stranger",first)
MockDispatchEvent("UNIT_DIED",first)
MockDispatchEvent("PARTY_KILL",ids.party1,secret)
MockDispatchEvent("PARTY_KILL",ids.party1,"Player-2-Rare")
MockDispatchEvent("PARTY_KILL",ids.party1,creature(12345678,2))
balance(3)
MockDispatchEvent("PARTY_KILL",ids.party1,first)
MockDispatchEvent("PARTY_KILL",ids.party1,first)
C=boot()
MockDispatchEvent("PARTY_KILL",ids.party1,first)
balance(4)
MockDispatchEvent("PARTY_KILL",ids.pet,second)
balance(5)
now=now+120
ids.target,ranks.target,dead.target=first,"rare",true
MockDispatchEvent("PLAYER_TARGET_CHANGED")
MockDispatchEvent("PARTY_KILL",ids.party1,first)
balance(5) -- a delayed repeat or reload on the corpse, even after minutes
dead.target=false
MockDispatchEvent("PLAYER_TARGET_CHANGED")
dead.target=true
MockDispatchEvent("PARTY_KILL",ids.party1,first)
MockDispatchEvent("PARTY_KILL",ids.party1,first)
balance(6) -- positive respawn rearmed this same native GUID exactly once
-- A new rare not in the shipped catalogue, and an in-world normal variant of an old ID.
ids.nameplate7,ranks.nameplate7=creature(567890,1),"rareelite"
MockDispatchEvent("NAME_PLATE_UNIT_ADDED","nameplate7")
MockDispatchEvent("PARTY_KILL",ids.party1,ids.nameplate7)
balance(7)
local notRare=creature(79,55)
ids.target,ranks.target,byGUID[notRare]=notRare,"normal","target"
MockDispatchEvent("PARTY_KILL",ids.party1,notRare)
balance(7)
kind,map="arena",1
complete,winningTeam,myTeam=true,1,1
MockDispatchEvent("PVP_MATCH_COMPLETE",1,400)
balance(7)
kind,map="pvp",489
complete,winningTeam=false,nil
MockDispatchEvent("PLAYER_ENTERING_WORLD")
MockDispatchEvent("UPDATE_BATTLEFIELD_SCORE")
balance(7)
complete,winningTeam=true,1
MockDispatchEvent("PVP_MATCH_COMPLETE",1,800)
MockDispatchEvent("PVP_MATCH_COMPLETE",1,800)
MockDispatchEvent("UPDATE_BATTLEFIELD_SCORE")
C=boot()
balance(9)
kind,map="none",0
MockDispatchEvent("PLAYER_ENTERING_WORLD")
C=boot()
kind,map="pvp",489
MockDispatchEvent("PLAYER_ENTERING_WORLD")
MockDispatchEvent("PVP_MATCH_COMPLETE",1,800)
balance(9) -- temporary outside-map result during loading, same final board
-- New same-map game, drawing or losing earns nothing.
complete,winningTeam=false,nil
MockDispatchEvent("PVP_MATCH_ACTIVE")
complete,winningTeam=true,0
MockDispatchEvent("PVP_MATCH_COMPLETE",0,230)
balance(9)
complete,winningTeam=false,nil
MockDispatchEvent("PVP_MATCH_ACTIVE")
complete,winningTeam=true,255
MockDispatchEvent("PVP_MATCH_COMPLETE",255,230)
balance(9)
-- Use actual team, not the player's permanent faction. Recover end screen after reload.
complete,winningTeam=false,nil
MockDispatchEvent("PVP_MATCH_ACTIVE")
complete,winningTeam,myTeam=true,0,0
C=boot()
balance(11)
MockDispatchEvent("UPDATE_BATTLEFIELD_SCORE")
balance(11)
kind,map="none",0
MockDispatchEvent("PLAYER_ENTERING_WORLD")
kind,map="pvp",489
spectating=true
MockDispatchEvent("PVP_MATCH_COMPLETE",0,700)
balance(11)
char="A"; RiftWatchWorldCombatDB=old; kind,map="party",48
C=boot()
MockDispatchEvent("BOSS_KILL",2764)
balance(11)
-- Identity temporarily unavailable at credit time: retry before combat ends.
local originalGUID=UnitGUID
UnitGUID=function(unit) if unit~="player" then return originalGUID(unit) end end
MockDispatchEvent("PARTY_KILL",ids.party1,creature(79,444))
MockDispatchEvent("BOSS_KILL",4088)
local waiting=RiftWatchWorldCombatDB
local bossReceipt="dungeon|4088"
local rareReceipt="rare|"..creature(79,444)
assert(waiting.pending[bossReceipt] and waiting.pending[rareReceipt])
local seal=waiting.pending[bossReceipt]
-- Reload with identity still unavailable. Both verified records remain on disk.
C=boot()
assert(waiting.pending[bossReceipt]==seal and waiting.pending[rareReceipt])
UnitGUID=originalGUID
-- A separate character cannot settle these receipts.
char="B"; RiftWatchWorldCombatDB=nil
C=boot(); balance(11)
assert(waiting.pending[bossReceipt]==seal)
-- A copied personal pending file on the wrong character cannot pay either.
RiftWatchWorldCombatDB=waiting
C=boot(); balance(11)
char="A"; RiftWatchWorldCombatDB=waiting
waiting.pending[bossReceipt]="00000000"
C=boot(); balance(12) -- the valid rare paid; edited boss receipt retained
assert(waiting.pending[bossReceipt]=="00000000" and waiting.pending[rareReceipt]==nil)
waiting.pending[bossReceipt]=seal
MockDispatchEvent("PLAYER_REGEN_ENABLED")
MockDispatchEvent("PLAYER_REGEN_ENABLED")
balance(13)
assert(not next(waiting.pending))
-- Restoring the old outbox after its grant committed cannot duplicate that grant.
waiting.pending[bossReceipt]=seal
C=boot(); balance(13)
assert(not next(waiting.pending))
print("Account boss kills, classified rare kills, repeat battlegrounds and reloads passed")
