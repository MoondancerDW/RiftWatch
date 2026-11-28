-- Calls the original weapons and positioning callbacks on authored boards.
-- The C++ board and decision machinery are represented by explicit test adapters.
local path=assert(os.getenv("RIFTWATCH_GOG_AI"))
local boards=dofile((path:match("^(.*[/\\])") or "").."ai_boards.lua")
local function p(index)
    return Point((index-1)%8,math.floor((index-1)/8))
end
local function key(point)
    if point and point.x>=0 and point.x<8 and point.y>=0 and point.y<8 then
        return 1+point.x+8*point.y
    end
end
local function adjacent(i,direction)
    return key(p(i)+DIR_VECTORS[direction])
end
local function set(values)
    local result={}
    for _,value in ipairs(values) do result[value]=true end
    return result
end
local function nearest(point,locations)
    local distance=16
    for _,index in ipairs(locations) do
        local dest=p(index)
        distance=math.min(distance,math.abs(point.x-dest.x)+math.abs(point.y-dest.y))
    end
    return distance
end
local function vector()
    local vec={}
    function vec:empty() return #self==0 end
    function vec:size() return #self end
    function vec:index(i) return self[i] end
    return vec
end
function SpaceDamage(point,damage)
    return {loc=point,iDamage=damage or 0,sPawn="",IsMovement=function() return false end}
end
function SoundEffect(point)
    return SpaceDamage(point)
end
function SkillEffect()
    local e={effect=vector(),q_effect=vector()}
    function e:AddDamage(damage) self.effect[#self.effect+1]=damage end
    function e:AddGrapple() end
    function e:AddQueuedDamage(damage) self.q_effect[#self.q_effect+1]=damage end
    function e:AddQueuedMelee(_,damage) self:AddQueuedDamage(damage) end
    function e:AddQueuedProjectile(damage) self:AddQueuedDamage(damage) end
    return e
end
function GetProjectileEnd(start,aim)
    local dir=GetDirection(aim-start)
    local at=start
    while Board:IsValid(at+DIR_VECTORS[dir]) do
        at=at+DIR_VECTORS[dir]
        if Board:IsPawnSpace(at) or Board:IsBuilding(at) or Board:GetTerrain(at)==TERRAIN_MOUNTAIN then break end
    end
    return at
end
TERRAIN_HOLE=6
local speeds={scorpion=3,firefly=2,hornet=5,psion=2}
local skills={scorpion=ScorpionAtk1,firefly=FireflyAtk1,hornet=HornetAtk1}
local header={"id","set","kind","pos","aim","class","terrainScore","weaponScore","best"}
local output={table.concat(header,"\t")}

local function addBoard(fixture)
    local houses,mechs,props,mountains=set(fixture.houses),set(fixture.mechs),set(fixture.props),set(fixture.mountains)
    local water,allies,smoke,fire=set(fixture.water),set(fixture.allies),set(fixture.smoke),set(fixture.fire)
    local pod,queued,targeted,hazards=set(fixture.pod),set(fixture.queued),set(fixture.targeted),set(fixture.hazards)
    local frozen,unpowered=set(fixture.frozen),set(fixture.unpowered)
    local flying=fixture.kind=="hornet" or fixture.kind=="psion"
    local function unit(team,structure)
        return {GetTeam=function() return team end,IsNonGridStructure=function() return structure end,
            IsDead=function() return false end,IsTempUnit=function() return false end}
    end
    local occupants={}
    for index in pairs(mechs) do occupants[index]=unit(TEAM_PLAYER,false) end
    for index in pairs(props) do occupants[index]=unit(TEAM_NONE,true) end
    for index in pairs(allies) do occupants[index]=unit(TEAM_ENEMY,false) end
    local moving=fixture.start
    Pawn=unit(TEAM_ENEMY,false)
    function Pawn:GetSpace() return p(moving) end
    function Pawn:IsFlying() return flying end
    function Pawn:IsRanged() return fixture.kind=="firefly" or fixture.kind=="psion" end
    function Pawn:IsFire() return false end
    function Pawn:IsAvoidingMines() return false end
    function Pawn:GetDangerScore() return -10 end
    function Pawn:GetCustomPositionScore() return 0 end
    Board={}
    function Board:IsValid(point) return key(point)~=nil end
    function Board:IsBuilding(point) return houses[key(point)]~=nil end
    function Board:IsPowered(point) return not unpowered[key(point)] end
    function Board:IsFrozen(point) return frozen[key(point)]~=nil end
    function Board:GetPawn(point)
        local i=key(point)
        if i==moving then return Pawn end
        return occupants[i]
    end
    function Board:IsPawnSpace(point) return self:GetPawn(point)~=nil end
    function Board:GetPawnTeam(point)
        local pawn=self:GetPawn(point)
        return pawn and pawn:GetTeam() or TEAM_NONE
    end
    function Board:IsPawnTeam(point,team) return self:GetPawnTeam(point)==team end
    function Board:GetTerrain(point)
        local i=key(point)
        return water[i] and TERRAIN_WATER or mountains[i] and TERRAIN_MOUNTAIN or TERRAIN_ROAD
    end
    function Board:IsPod(point) return pod[key(point)]~=nil end
    function Board:IsSmoke(point) return smoke[key(point)]~=nil end
    function Board:IsFire(point) return fire[key(point)]~=nil end
    function Board:IsSpawning(point) return queued[key(point)]~=nil end
    function Board:IsTargeted(point) return targeted[key(point)]~=nil end
    function Board:IsDangerous(point) return hazards[key(point)]~=nil end
    function Board:IsDangerousItem() return false end
    function Board:GetDistanceToPawn(point) return nearest(point,fixture.mechs) end
    function Board:GetDistanceToBuilding(point) return nearest(point,fixture.houses) end

    local queue,distances,reachable={moving},{[moving]=0},{[moving]=true}
    local index=1
    while queue[index] do
        local at=queue[index]
        index=index+1
        if distances[at]<speeds[fixture.kind] then
            for dir=DIR_START,DIR_END do
                local nextCell=adjacent(at,dir)
                if nextCell and not distances[nextCell] then
                    local solid=houses[nextCell] or mountains[nextCell] or props[nextCell] or not flying and water[nextCell]
                    if flying or not solid and not mechs[nextCell] then
                        distances[nextCell]=distances[at]+1
                        queue[#queue+1]=nextCell
                        if not solid and not occupants[nextCell] then reachable[nextCell]=true end
                    end
                end
            end
        end
    end
    local choices,maxAim,maxPosition={},0,-math.huge
    local function record(pos,aim,target,position,attack)
        local class="none"
        if target then
            class=houses[target] and "house" or mechs[target] and "mech" or props[target] and "objective" or "other"
        end
        choices[#choices+1]={pos=pos,aim=aim or 0,target=target,class=class,position=position,attack=attack}
        maxPosition=math.max(maxPosition,position)
        if position>=0 then maxAim=math.max(maxAim,attack) end
    end
    for i=1,64 do
        if reachable[i] then
            moving=i
            local position=ScorePositioning(p(i),Pawn)
            record(i,nil,nil,position,0)
            if skills[fixture.kind] and not smoke[i] then
                for dir=DIR_START,DIR_END do
                    local aim=adjacent(i,dir)
                    if aim then
                        local skill=skills[fixture.kind]
                        local score=skill:GetTargetScore(p(i),p(aim))
                        local effect=skill:GetSkillEffect(p(i),p(aim))
                        local damage=effect.q_effect[1]
                        record(i,aim,damage and key(damage.loc),position,score)
                    end
                end
            end
        end
    end
    for _,choice in ipairs(choices) do
        local best=maxAim>0 and choice.position>=0 and choice.attack==maxAim
            or maxAim<=0 and not choice.target and choice.position==maxPosition
        output[#output+1]=table.concat({fixture.id,fixture.set,fixture.kind,choice.pos,
            choice.target or 0,choice.class,choice.position,choice.attack,best and 1 or 0},"\t")
    end
end
for _,board in ipairs(boards) do addBoard(board) end
return table.concat(output,"\n")
