-- Run compare_gog.ps1 with an extracted copy of Into the Breach 1.2.93.
-- Only Board, Game, coordinates and the effect queue are provided by this fixture.
local base=assert(os.getenv("RIFTWATCH_GOG_GAME"),"Missing extracted game path").."/scripts/"
local function source(name) dofile(base..name..".lua") end
local report={}
local function pass(what) report[#report+1]=what end
local pm={}
function Point(x,y) return setmetatable({x=x,y=y},pm) end
function pm.__add(a,b) return Point(a.x+b.x,a.y+b.y) end
function pm.__sub(a,b) return Point(a.x-b.x,a.y-b.y) end
function pm.__eq(a,b) return a.x==b.x and a.y==b.y end
function pm.__tostring(p) return p.x..","..p.y end
pm.__index={GetString=function(self) return "Point("..self.x..","..self.y..")" end}
function ScreenSizeX() return 800 end
function TipData() return {} end
function ScreenSizeY() return 600 end
DIR_START,DIR_END,DIR_UP,DIR_RIGHT,DIR_DOWN,DIR_LEFT,DIR_NONE=0,3,0,1,2,3,99
VEC_UP,VEC_RIGHT,VEC_DOWN,VEC_LEFT=Point(0,-1),Point(1,0),Point(0,1),Point(-1,0)
TEAM_PLAYER,TEAM_ENEMY,TEAM_ENEMY_MAJOR,TEAM_NONE=0,1,2,3
DIFF_EASY,DIFF_NORMAL,DIFF_UNFAIR=0,1,3
TERRAIN_ROAD,TERRAIN_WATER,TERRAIN_BUILDING,TERRAIN_MOUNTAIN,TERRAIN_SAND,TERRAIN_FOREST=0,1,2,3,4,5
DAMAGE_DEATH=999; PATH_GROUND=0; FULL_DELAY=0; NO_DELAY=0
function GetDifficulty() return DIFF_NORMAL end
function GetDirection(p)
    if p.x>0 then return DIR_RIGHT elseif p.x<0 then return DIR_LEFT elseif p.y<0 then return DIR_UP else return DIR_DOWN end
end
function random_int(n) return math.floor(n/2) end
source("global")
function LOG() end
function Objective(_,value,max)
    return {value=value,max=max or value,Failed=function(self) return {value=0,max=self.max} end}
end
function AddPawn() end
SelfTarget,LineArtillery,Env_Attack,Environment=Skill:new{},Skill:new{},Skill:new{},Skill:new{}
function SpaceDamage(pos,hp)
    if type(pos)=="number" then return {iDamage=pos} end
    return {loc=pos,iDamage=hp or 0}
end
function SoundEffect(p,sound) return {loc=p,iDamage=0,sSound=sound} end
function PointList()
    return {push_back=function(self,p) self[#self+1]=p end}
end
-- The engine copies mutable damage structs into the effect queue.
function SkillEffect()
    local e={ops={}}
    function e:record(kind,p,amount,land)
        self.ops[#self.ops+1]={kind=kind,p=p,amount=amount,land=land}
    end
    function e:AddDamage(a) self:record("damage",a.loc,a.iDamage,a.iTerrain) end
    function e:AddQueuedDamage(a)
        self:record("queued",a.loc,a.iDamage,a.iTerrain)
        local captured=self.ops[#self.ops]
        captured.animation,captured.sound,captured.delay,captured.script=a.sAnimation,a.sSound,a.fDelay,a.sScript
    end
    function e:AddQueuedCharge(path) self:record("charge",path[#path],#path-1) end
    function e:AddArtillery(a) self:record("art",a.loc,a.iDamage) end
    function e:AddQueuedMelee(p,a) self:record("melee",a.loc,a.iDamage) end
    function e:AddQueuedProjectile(a) self:record("shot",a.loc,a.iDamage) end
    function e:AddProjectile(a) self:record("projectile",a.loc,a.iDamage,a.iPush) end
    function e:AddGrapple(p,q) self:record("web",q) end
    e.AddVoice=function() end; e.AddDelay=e.AddVoice; e.AddSound=e.AddVoice
    e.AddAirstrike=e.AddVoice; e.AddBounce=e.AddVoice; e.AddBoardShake=e.AddVoice
    return e
end
local function filter(ops,kind,amount)
    local cells={}
    for _,v in ipairs(ops) do
        if v.kind==kind and (amount==nil or amount==v.amount) and v.p then
            cells[#cells+1]=tostring(v.p)
        end
    end
    return table.concat(cells,";")
end
local function setup()
    Board={terrain={},blocked={},units={},items={},count=3}
    function Board:GetTerrain(p) return self.terrain[tostring(p)] or TERRAIN_ROAD end
    function Board:IsBuilding(p) return self:GetTerrain(p)==TERRAIN_BUILDING end
    function Board:SetTerrain(p,value) self.terrain[tostring(p)]=value end
    function Board:SetItem(p,kind) self.items[tostring(p)]=kind end
    function Board:IsValid(p) return p.x>=0 and p.x<8 and p.y>=0 and p.y<8 end
    function Board:IsBlocked(p) return self.blocked[tostring(p)] or false end
    function Board:IsPawnAlive(id) return self.units[id] and self.units[id].alive or false end
    function Board:GetPawn(id) return self.units[id] end
    function Board:GetPawnCount() return self.count end
    function Board:GetEnemyCount() return self.count end
    function Board:AddEffect(effect) self.last=effect end
    function Board:IsPod(p) return false end
    function Board:BlockSpawn(p) self.blocked[tostring(p)]=true end
    Game={turn=0,team=TEAM_PLAYER,GetTurnCount=function(self)return self.turn end,
        GetTeamTurn=function(self)return self.team end,TriggerSound=function()end}
    for i=1,2 do
        Board.units[i]={id=i,alive=true,SetPowered=function(self,on) self.powered=on end,
            SetNeutral=function(self,on) self.neutral=on end,Retreat=function(self) self.retreated=true end}
    end
end
setup()
source("weapons_base")
Science_Pullmech=Skill:new{}
source("weapons_deploy")
source("missions/missions")
source("missions/mission_volatile")
source("missions/mission_train")
source("missions/mission_minebase")
for _,n in ipairs({"mission_mines","mission_airstrike","mission_satellites","mission_tanks","mission_artillery","mission_dam","mission_tides"}) do
    source("missions/grass/"..n)
end
source("items")
source("weapons_enemy")
local planningFixture = os.getenv("RIFTWATCH_GOG_AI")
if planningFixture then return dofile(planningFixture) end

-- 1. Generic Normal defence: native Lua decides the table, cap, low population and final turn.
local m=Mission_Survive:new{}
assert(m:GetSpawnCount()==2)
Game.turn=1; assert(m:GetSpawnCount()==3)
Game.turn=0; Board.count=2; assert(m:GetSpawnCount()==3)
Board.count=6; assert(m:GetSpawnCount()==0)
Game.turn=3; Board.count=3; assert(m:GetSpawnCount()==0)
pass("Defence: Normal 2,3 waves; low population +1; six-enemy cap; no final wave")

-- 2. Protected volatile: own Lua chooses the outcome, while Explodes is a native pawn attribute.
setup(); m=Mission_Volatile:new{Target=1}
m:UpdateMission(); assert(not m.TargetDied and m:GetCompletedObjectives().value==1)
Board.units[1].alive=false
m:UpdateMission(); assert(m.TargetDied and m:GetCompletedObjectives().value==0)
assert(GlowingScorpion.Explodes and GlowingScorpion.Health==4)
pass("Volatile: living target earns the objective, death fails; pawn has four HP and native Explodes flag")

-- 3. The normal train is a two-cell pawn. Test the second-block collision too.
setup(); local head=Point(4,6)
assert(Train_Pawn.ExtraSpaces[1]==Point(0,1))
for passNo=1,3 do
    Board.blocked={}
    if passNo==2 then Board.blocked["4,5"]=true elseif passNo==3 then Board.blocked["4,4"]=true end
    local ops=Train_Move:GetSkillEffect(head,head+VEC_UP).ops
    assert(ops[1].kind=="charge" and ops[1].amount==({2,0,1})[passNo])
    if passNo==1 then assert(#ops==1 and ops[1].p==Point(4,4)) else
        assert(ops[2].amount==DAMAGE_DEATH and ops[3].amount==1)
        assert(ops[2].p==Point(4,passNo==2 and 5 or 4) and ops[3].p==ops[2].p+VEC_DOWN)
    end
end
pass("Train: advances two cells; first/second obstruction causes zero/one step before lethal collision plus one damage to stopped engine")

-- 4. Rocket engines power up in their own team's phase.
setup(); m=Mission_Satellite:new{Satellites={1,2}}
Game.turn,Game.team=1,TEAM_PLAYER; m:NextTurn(); assert(not Board.units[1].powered)
Game.team=TEAM_ENEMY; m:NextTurn(); assert(Board.units[1].powered and not Board.units[2].powered)
Game.turn=3; m:NextTurn(); assert(Board.units[2].powered)
local p=Point(3,3)
local ops=Rocket_Launch:GetSkillEffect(p,p).ops
assert(filter(ops,"queued",DAMAGE_DEATH)=="3,2;4,3;3,4;2,3")
assert(ops[1].delay==0.75 and ops[1].sound=="/props/satellite_launch" and ops[1].script:find("StartShake",1,true))
for dir=0,3 do assert(ops[2+dir].animation=="exploout2_"..dir) end
assert(ops[6].script:find("missile_flying",1,true) and ops[6].script:find("FlyAway",1,true)
    and ops[6].script:find("square_missilesilo2.png",1,true))
pass("Rockets: zero-based enemy turns 1 and 3; 0.75 s ignition and rumble; four lethal directional explosions; flight and empty silo")

-- 5. Reserve teams have to survive until activated.
setup(); m=Mission_Tanks:new{Tanks={1,2},TriggerMissionEvent=function()end}
Game.turn=2; m:NextTurn(); assert(not Board.units[1].powered)
Board.units[2].alive=false; Game.turn=3; m:NextTurn()
assert(Board.units[1].powered and Board.units[1].neutral==false and not Board.units[2].powered)
assert(Archive_Tank.Health==1 and Archive_Tank.MoveSpeed==4)
assert(Archive_Tank.SkillList[1]=="Deploy_TankShot")
function GetProjectileEnd() return Point(4,1) end
ops=Deploy_TankShot:GetSkillEffect(Point(4,4),Point(4,3)).ops
assert(#ops==1 and ops[1].kind=="projectile" and ops[1].p==Point(4,1) and ops[1].amount==0 and ops[1].land==DIR_UP)
pass("Reserve tanks: powers up at Game:GetTurnCount() == 3 on the player team, one HP, four movement, zero damage and directional push")

-- 6. Airstrike: actual effect reports the five cells and their damage values.
setup(); p=Point(4,3)
ops=Env_Airstrike:GetAttackEffect(p).ops
assert(filter(ops,"damage",DAMAGE_DEATH)=="4,3;4,2;5,3;4,4;3,3")
Env_Airstrike:BlockSpawn(p); assert(Board.blocked["4,3"] and Board.blocked["5,3"])
pass("Airstrike: five-cell cross, lethal hit on every arm, temporarily blocks emergence there")

-- 7. Archive Artillery: two projectiles, including one behind the target.
ops=Archive_ArtShot:GetSkillEffect(Point(2,5),Point(2,2)).ops
assert(filter(ops,"art",2)=="2,2;2,1" and ArchiveArtillery.Health==2 and ArchiveArtillery.MoveSpeed==1)
pass("Artillery: two damage to aimed cell AND one beyond; emplacement itself can move one in the original")

-- 8. Mine item selection, count, damage and special wave pressure.
setup(); m=Mission_Mines:new{GetSpawner=function() return {BlockPawns=function()end} end}
m:StartMission(); local count=0; for _ in pairs(Board.items) do count=count+1 end
assert(count==8 and #m.MineLocations==8 and Item_Mine.Damage.iDamage==DAMAGE_DEATH)
assert(table.concat(m:GetSpawnsPerTurn(),",")=="3,3")
pass("Mines: eight distinct interior cells, lethal item and 3,3 base reinforcements")

-- 9. Dam flooding: a single two-cell pawn with two HP; two-column river on destruction.
setup(); m=Mission_Dam:new{Dam=1,DamPos=Point(3,0)}
m:UpdateMission(); assert(not Board.last and not m.Flooded)
Board.units[1].alive=false; m:UpdateMission()
assert(m.Flooded and #Board.last.ops==14 and Dam_Pawn.Health==2 and Dam_Pawn.ExtraSpaces[1]==Point(1,0))
for _,v in ipairs(Board.last.ops) do assert(v.land==TERRAIN_WATER and (v.p.x==3 or v.p.x==4) and v.p.y>=1 and v.p.y<=7) end
pass("Dam: two-cell two-HP object; all fourteen downriver cells receive water changes")

-- 10. Tides: a building screens a cell in its column, a mountain on the current strip is destroyed.
setup(); Board:SetTerrain(Point(2,1),TERRAIN_BUILDING); Board:SetTerrain(Point(4,2),TERRAIN_MOUNTAIN)
m=Env_Tides:new{Index=2,Planned=true}; m:ApplyEffect(); local flooded={}
for _,v in ipairs(Board.last.ops) do if v.land==TERRAIN_WATER then flooded[tostring(v.p)]=v.amount end end
assert(not flooded["2,2"] and flooded["4,2"]==DAMAGE_DEATH and flooded["3,2"]==0)
assert(table.concat(Mission_Tides:GetSpawnsPerTurn(),",")=="3,3")
pass("Tide: water advances in bands, building shields following cells, strip removes mountain, 3,3 base waves")

-- Basic enemy declarations and compiler/VM identity.
ops=ScorpionAtk1:GetSkillEffect(Point(2,3),Point(2,2)).ops
assert(filter(ops,"web")=="2,2" and filter(ops,"melee",1)=="2,2")
ops=HornetAtk1:GetSkillEffect(Point(2,3),Point(2,2)).ops; assert(filter(ops,"melee",1)=="2,2")
function GetProjectileEnd() return Point(2,1) end
ops=FireflyAtk1:GetSkillEffect(Point(2,5),Point(2,4)).ops;assert(filter(ops,"shot",1)=="2,1")
pass("Enemy skills: immediate scorpion grapple followed by 1 queued melee; hornet 1 melee; firefly 1 at the native projectile endpoint")
return _VERSION.." / "..table.concat(report,"\n")
