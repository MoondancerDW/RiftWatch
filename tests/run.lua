-- From the project root: lua5.1 tests/run.lua
dofile("tests/frame_mock.lua")
local function loadAddon(ui)
    for line in io.lines("RiftWatch/RiftWatch.toc") do
        local path = line:match("^([%w_]+%.lua)")
        if path and (ui or path ~= "UI.lua") then dofile("RiftWatch/"..path) end
    end
    AddonLoaded()
    return RiftWatch
end
local R = loadAddon(false)
local function dump(v)
    if type(v) == "string" then return string.format("%q",v) end
    if type(v) ~= "table" then return tostring(v) end
    local a = {}
    for k,x in pairs(v) do a[#a+1] = "["..dump(k).."]="..dump(x) end
    table.sort(a)
    return "{"..table.concat(a,",").."}"
end

local function deploy(s)
    assert(not R.ConfirmDeployment(s))
    for id = 1, 3 do
        local candidates = {}
        for p = 1, 64 do
            if s.deploy[p] and not R.UnitAt(s,p) then candidates[#candidates+1]=p end
        end
        local p = candidates[math.max(1,math.floor(#candidates * (id/5)))]
        assert(R.Deploy(s,id,p))
    end
    assert(s.phase=="deploy" and R.ConfirmDeployment(s))
    assert(s.phase=="player")
end
local function verify(s)
    local taken={}
    for _,u in ipairs(s.units) do
        assert(u.hp >= 0 and u.hp <= u.maxHp)
        if u.pos and R.UnitAt(s,u.pos)==u then
            assert(not taken[u.pos])
            taken[u.pos]=true
        end
        if u.hp > 0 and u.pos and not u.removed then assert(R.UnitAt(s,u.pos)==u) end
    end
    for _,p in ipairs(s.spawns) do assert(s.queued[p]) end
    assert(s.losses>=0 and s.losses<=s.maxLosses)
    assert(s.turn >= 1 and s.turn <= s.turns)
end
local function world()
    local s=R.New(27,nil,nil,nil,2)
    for i=1,64 do s.terrain[i]="ground" end
    s.units,s.buildings,s.mountains,s.spawns,s.queued,s.fire,s.smoke,s.ice={},{},{},{},{},{},{},{}
    s.phase,s.gridDefense,s.pod="player",0,nil
    for i,kind in ipairs({"combat","cannon","artillery"}) do R.AddUnit(s,kind,40+i,"mech") end
    return s
end

-- Preview and turn reset include RNG, warnings, auras and unit intentions.
local s=R.New(4182)
assert(not R.Deploy(s,1,0))
deploy(s)
local start=dump(s)
for id=1,3 do
    for p in pairs(R.AttackTargets(s,s.units[id])) do assert(R.Preview(s,id,p)); assert(start==dump(s)) end
end
for p in pairs(R.Reachable(s,s.units[1])) do
    local initial=s.units[1].pos
    assert(R.Move(s,1,p)); assert(R.UndoMove(s,1)); assert(s.units[1].pos==initial); break
end
local initialRng=s.rng
assert(R.ResetTurn(s)); assert(s.rng==initialRng and not R.ResetTurn(s))
local saved=dump(RiftWatchDB)
RiftWatchDB=assert(loadstring("return "..saved))()
R=loadAddon(false)
assert(dump(R.state)==dump(s) and R.state==RiftWatchDB.mission)

-- Collision, first impact, artillery, terrain, repair, web and psionic feedback.
s=world()
s.units[1].pos=19
local bug=R.AddUnit(s,"scorpion",20,"enemy")
bug.intent,bug.webId={dir=4,range=1},1
assert(R.IsWebbed(s,s.units[1]))
assert(not R.Move(s,1,11))
assert(R.Attack(s,1,20))
assert(bug.hp==1 and bug.pos==21 and not R.IsWebbed(s,s.units[1]))

s=world(); s.units[2].pos=25
bug=R.AddUnit(s,"firefly",28,"enemy")
s.terrain[29]="mountain"; s.mountains[29]=2
assert(R.Attack(s,2,26)); assert(bug.hp==1 and bug.pos==28 and s.mountains[29]==1)
s=world(); s.units[3].pos=10
s.terrain[18]="mountain"; s.mountains[18]=2
s.terrain[26]="forest"; s.terrain[28]="water"
bug=R.AddUnit(s,"scorpion",27,"enemy")
assert(R.Attack(s,3,26)); assert(s.fire[26] and bug.hp==0 and s.mountains[18]==2)

s=world()
local psion=R.AddUnit(s,"psion",5,"enemy")
bug=R.AddUnit(s,"hornet",6,"enemy"); R.RefreshAura(s)
assert(bug.hp==3 and bug.maxHp==3); R.DamageUnit(s,bug,2); R.DamageUnit(s,psion,2)
assert(bug.hp==0 and not R.UnitAt(s,6))
s=world(); s.units[1].pos=20; s.units[1].hp=1; s.units[1].burning=true
assert(R.Repair(s,1)); assert(s.units[1].hp==2 and not s.units[1].burning and s.units[1].acted)

-- Blocking the same emergence twice causes damage twice. The last turn has no new breaches.
s=world(); s.units[1].pos=12; s.units[1].hp=3
s.spawns,s.queued={12},{[12]="firefly"}
assert(R.EndTurn(s)); assert(s.blocked==1 and s.units[1].hp==2 and s.queued[12]=="firefly")
assert(R.EndTurn(s)); assert(s.blocked>=2 and s.units[1].hp==1)
s=world(); s.turn=4; s.blocked=3; s.pod={pos=14,status="field",reward="weapon"}
assert(R.EndTurn(s)); assert(s.phase=="won" and s.reputation==1 and s.pod.status=="secured")
s=world(); s.losses=2; s.terrain[14]="building"; s.buildings[14]=2
R.Hit(s,14,1); assert(s.phase=="lost" and s.losses==3 and not R.EndTurn(s))
s=world(); for i=1,3 do s.units[i].hp=0 end
assert(R.EndTurn(s)); assert(s.phase=="lost" and s.losses<3)
s=world(); s.turn=4; for i=1,3 do s.units[i].hp=0 end
assert(R.EndTurn(s)); assert(s.phase=="won" and s.losses<3)
s=world(); s.units[3].pos=10; s.terrain[26]="ice"; s.ice[26]=1
s.spawns,s.queued={26},{[26]="hornet"}
assert(R.Preview(s,3,26) and s.queued[26] and s.ice[26]==1)
assert(R.Attack(s,3,26)); assert(not s.queued[26] and #s.spawns==0 and s.terrain[26]=="water")
s=world(); s.units[1].pos=19; s.pod={pos=20,status="field",reward="pilot"}
s.units[1].hp,s.losses=1,2
R.Checkpoint(s)
assert(R.Move(s,1,20) and s.pod.status=="collected" and s.pod.collector==1)
assert(s.maxLosses==3 and s.gridDefense==15 and s.losses==2 and s.units[1].hp==s.units[1].maxHp)
assert(R.UndoMove(s,1) and s.pod.status=="field" and s.gridDefense==0 and s.units[1].hp==1)
assert(R.Move(s,1,20))
s.terrain[14],s.buildings[14]="building",2
s.gridDefense=35
local originalRoll, protectionRoll=R.Roll,35
R.Roll=function(_,sides) assert(sides==100); return protectionRoll end
R.Hit(s,14,1); assert(s.losses==2 and s.buildings[14]==2)
protectionRoll=36
R.Hit(s,14,1); assert(s.losses==3 and s.phase=="lost")
R.Roll=originalRoll
s=world(); s.units[1].pos,s.units[1].hp=19,1; s.pod={pos=20,status="field"}
R.Checkpoint(s)
assert(R.Move(s,1,20) and R.ResetTurn(s))
assert(s.maxLosses==3 and s.gridDefense==0 and s.units[1].hp==1 and s.pod.status=="field" and not s.pod.collector)
assert(R.Preview(s,1,20)); assert(s.pod.status=="field")
assert(R.Attack(s,1,20)); assert(s.pod.status=="destroyed")
s=world(); s.units[1].pos=14; s.terrain[15]="chasm"
assert(not R.Reachable(s,s.units[1])[15]); R.Push(s,14,2)
assert(s.units[1].removed and not R.UnitAt(s,15) and s.units[1].hp==0)

-- Exercise every player phase on many layouts. The AI here is a test driver,
-- not part of the addon. Inputs stay within the public action API.
local won,lost,pods,attacks,moves,repairs,blocks,rewards=0,0,0,0,0,0,0,0
local layouts, typesSeen = {}, {}
local firstWin, firstLoss
for seed=1,256 do
    s=R.New(seed); deploy(s); verify(s)
    if s.pod then pods=pods+1 end
    layouts[s.layout]=true
    while s.phase=="player" do
        for _,u in ipairs(s.units) do typesSeen[u.kind]=true end
        for id=1,3 do
            local u=s.units[id]
            if u.hp>0 and s.phase=="player" and seed%5~=0 then
                local best,priority
                for p in pairs(R.Reachable(s,u)) do
                    local score=0
                    for _,enemy in ipairs(s.units) do
                        if enemy.team=="enemy" and enemy.hp>0 then
                            local dist=R.Distance(p,enemy.pos)
                            score=math.max(score,10-math.abs((id==3 and 3 or 1)-dist))
                        end
                    end
                    if s.queued[p] and u.hp>1 then score=score+6 end
                    if s.fire[p] then score=score-10 end
                    if not priority or score>priority or (score==priority and p<best) then best,priority=p,score end
                end
                if best then assert(R.Move(s,id,best)); moves=moves+1 end
                local hit
                for p in pairs(R.AttackTargets(s,u)) do
                    local target=R.UnitAt(s,p)
                    if target and target.hp>0 and target.team=="enemy" and (not hit or p<hit) then hit=p end
                end
                if hit then assert(R.Attack(s,id,hit)); attacks=attacks+1
                elseif R.Repair(s,id) then repairs=repairs+1 end
            end
        end
        if s.phase=="player" then assert(R.EndTurn(s)) end
        verify(s)
    end
    if s.phase=="won" then won=won+1; firstWin=firstWin or seed else lost=lost+1; firstLoss=firstLoss or seed end
    local bonuses=R.ObjectiveTally(s)
    blocks=blocks+s.blocked; rewards=rewards+s.reputation+bonuses
end
local nLayouts=0; for _ in pairs(layouts) do nLayouts=nLayouts+1 end
assert(lost>0 and won>0 and pods>0 and rewards>0 and attacks>0 and moves>0 and repairs>0)
for _,kind in ipairs({"combat","cannon","artillery","scorpion","hornet","firefly","psion"}) do assert(typesSeen[kind]) end
print(string.format("256 missions: %d won, %d lost, %d layouts, %d pods, %d attacks, %d moves, %d repairs, %d blocks, %d bonuses. Example win %d, loss %d.", won,lost,nLayouts,pods,attacks,moves,repairs,blocks,rewards,firstWin,firstLoss))
