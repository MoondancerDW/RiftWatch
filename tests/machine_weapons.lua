dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file=line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/"..file) end
end
AddonLoaded()
local R=RiftWatch
local M=R.Machines

local function fresh(kind,from,charged)
    local s=assert(R.New(365,"defense","heroic"))
    assert(M.ApplyTeam(s,{kind,"cannon","artillery"}))
    for n=#s.units,4,-1 do s.units[n]=nil end
    s.units[1].pos=from
    s.phase,s.turn="player",2
    s.terrain,s.buildings,s.mountains,s.fire,s.smoke,s.ice,s.queued,s.spawns={},{},{},{},{},{},{},{}
    s.queuedElites,s.scenario.props,s.scenario.hazards,s.scenario.sites={},{},{},{}
    s.pod,s.trial=nil,nil
    s.chargedSlots=charged and {[1]=true} or nil
    if charged then assert(M.SetAttackMode(s,1,"charged")) end
    return s,s.units[1]
end

local function spawn(s,p,kind)
    local u=R.AddUnit(s,kind or "scorpion",p,"enemy")
    u.intent={dir=1}
    return u
end

local function block(s,p)
    s.terrain[p]="mountain"
    s.mountains[p]=2
end

local s,u=fresh("boulder",36)
local center,a,b=spawn(s,20),spawn(s,21),spawn(s,19)
assert(not R.AttackTargets(s,u)[28])
assert(R.Attack(s,1,20) and center.hp==1 and center.pos==20 and a.pos==22 and b.pos==18)

s,u=fresh("boulder",36,true)
center,a,b=spawn(s,20),spawn(s,28),spawn(s,12)
assert(R.Attack(s,1,20) and center.hp==1 and a.pos==28 and b.pos==4 and a.hp==2 and u.hp==1)

s,u=fresh("boulder",36)
s.queued[20],s.spawns[1],s.terrain[20]="scorpion",20,"ground"
local ok,_,frames=R.Replay.Collect(s,R.Attack,1,20)
local rock=R.UnitAt(s,20)
assert(ok and frames[1].event.style=="boulder" and rock.hp==1 and rock.kind=="boulderRock")
assert(frames[2].event.style=="boulderRock")
R.Push(s,20,1)
assert(rock.pos==20)
for _,stage in ipairs(R.EndTurnStages) do
    if stage.key=="emergence" then
        stage.run(s)
        assert(s.blocked==1 and rock.hp==0 and s.queued[20]=="scorpion")
        stage.run(s)
        assert(R.UnitAt(s,20).team=="enemy" and not s.queued[20])
    end
end

s,u=fresh("hook",28)
s.trial="convoy"
s.scenario.trainDirection=1
s.scenario.route={40,32,12,4}
local victim=spawn(s,4)
victim.webId=u.id
assert(not M.SetAttackMode(s,1,"charged") and not R.AttackTargets(s,u)[20])
assert(R.Preview(s,1,4) and victim.pos==4 and victim.hp==3 and not s.trialAction)
ok,_,frames=R.Replay.Collect(s,R.Attack,1,4)
assert(ok and victim.pos==20 and victim.hp==2 and not victim.webId and s.trialAction==true)
assert(frames[1].event.carryId==victim.id and frames[1].event.landing==20)
assert(frames[2].event.style=="hookPull" and frames[2].event.sourceId==1 and frames[2].event.anchor==4)

s,u=fresh("hook",28)
block(s,12)
assert(R.Attack(s,1,12) and u.pos==20 and u.hp==3)
s,u=fresh("hook",28,true)
victim=spawn(s,4)
assert(R.Attack(s,1,4) and u.pos==12 and victim.pos==4 and victim.hp==3)
assert(not M.SetAttackMode(s,1,"normal"))
R.Hit(s,u.pos,1,nil,nil,nil,true)
assert(u.hp==3)
R.Hit(s,u.pos,2,nil,nil,nil,true)
assert(u.hp==2)
R.DamageUnit(s,u,1)
assert(u.hp==1)

s,u=fresh("judo",28)
victim=spawn(s,20)
assert(R.Attack(s,1,20) and victim.pos==36 and victim.hp==2)
s,u=fresh("judo",28)
s.trial="mines"
s.scenario.sites[36]="mine"
victim=spawn(s,20)
assert(R.Preview(s,1,20) and not s.trialAction and victim.hp==3 and s.scenario.sites[36]=="mine")
assert(R.Attack(s,1,20) and victim.pos==36 and victim.hp==0 and s.trialAction==true)
s,u=fresh("judo",28,true)
victim=spawn(s,20)
local choices=M.AttackOptions(s,1,20)
assert(choices[1]==29 and choices[2]==27)
assert(not R.Attack(s,1,20) and not u.acted)
assert(not R.Attack(s,1,20,36) and not u.acted)
assert(R.Preview(s,1,20,27) and victim.pos==20)
assert(R.Attack(s,1,20,27) and victim.pos==27 and victim.hp==3)
s,u=fresh("judo",28,true)
victim=spawn(s,20)
block(s,29)
assert(R.Attack(s,1,20) and victim.pos==27)

s,u=fresh("combat",28,true)
victim=spawn(s,20)
victim.intent.dir=3
victim.webId=u.id
assert(R.Preview(s,1,20) and victim.intent.dir==3 and victim.webId==u.id and victim.hp==3)
assert(R.Attack(s,1,20) and victim.pos==20 and victim.hp==2 and victim.intent.dir==1 and not victim.webId)

s,u=fresh("artillery",36,true)
center,a=spawn(s,20),spawn(s,21)
assert(R.Attack(s,1,20) and center.hp==3 and a.pos==22)
s,u=fresh("artillery",36,true)
s.buildings[20],s.terrain[20]=2,"building"
assert(R.PreviewBuildings(s,1,20) and not R.PreviewBuildings(s,1,20)[20])
assert(R.Attack(s,1,20) and s.buildings[20]==2 and s.losses==0)

s,u=fresh("cannon",36,true)
victim=spawn(s,20)
assert(R.Attack(s,1,20) and victim.pos==4 and victim.hp==2)
s,u=fresh("cannon",36,true)
victim=spawn(s,20)
block(s,12)
assert(R.Attack(s,1,20) and victim.pos==20 and victim.hp==1 and s.mountains[12]==1)
s,u=fresh("cannon",36,true)
victim=spawn(s,20)
block(s,4)
assert(R.Attack(s,1,20) and victim.pos==12 and victim.hp==1 and s.mountains[4]==1)
s,u=fresh("cannon",36,true)
victim=spawn(s,20,"boss")
victim.silkAnchor,s.terrain[12],s.terrain[4]=true,"water","water"
assert(R.Attack(s,1,20) and victim.pos==20 and victim.hp==2 and not victim.silkAnchor)

print("Production machine modes, previews, trial triggers, armor, rock and replay payloads passed")
