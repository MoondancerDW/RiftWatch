-- Every enemy that leaves a cell during a shot must either occupy its destination
-- or have a recorded cause of death. Run with Lua 5.1 from the project root.
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file=line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/"..file) end
end
AddonLoaded()

local R=RiftWatch
local function field()
    local s=R.New(175,"defense","normal")
    s.phase,s.turn,s.pod="player",2,nil
    s.units,s.buildings,s.mountains,s.ice,s.fire,s.smoke={},{},{},{},{},{}
    s.scenario.props,s.scenario.sites,s.scenario.hazards={},{},{}
    for p=1,64 do s.terrain[p]="ground" end
    return s
end

local function shoot(s,shooter,target)
    local ok,why,replay=R.Replay.Collect(s,R.Attack,shooter.id,target)
    assert(ok,why)
    return assert(replay,"Shot produced no replay")
end

local function deathBeat(replay,u,style)
    for _,frame in ipairs(replay) do
        if frame.event.kind=="impact" and frame.event.id==u.id and frame.event.style==style then
            assert(frame.event.pos==u.pos,"Wrong death cell")
            assert(frame.before.units[u.id].hp>0 and frame.after.units[u.id].hp==0,"Missing health transition")
            return frame
        end
    end
    error("Missing replay of "..style.." for "..u.kind)
end

local target=28
for dir=1,4 do
    local start=R.Step(target,(dir+1)%4+1)
    local dest=R.Step(target,dir)
    for _,kind in ipairs({"scorpion","hornet"}) do
        for _,terrain in ipairs({"ground","forest","water","chasm","mountain","ice"}) do
            local s=field()
            local tank=R.AddUnit(s,"cannon",start,"mech")
            local enemy=R.AddUnit(s,kind,target,"enemy",true)
            local startingHP=enemy.hp
            s.terrain[dest]=terrain
            s.ice[dest]=terrain=="ice" and 1 or nil
            s.terrain[target]="forest"
            local replay=shoot(s,tank,target)
            assert(s.terrain[target]=="ground" and s.fire[target],"The hit must ignite the original tile")
            if terrain=="mountain" then
                assert(enemy.pos==target and enemy.hp==startingHP-2 and R.UnitAt(s,target)==enemy)
                assert(s.mountains[dest]==1 and enemy.burning)
            elseif not enemy.flying and (terrain=="water" or terrain=="chasm") then
                assert(enemy.pos==dest and enemy.hp==0 and not R.UnitAt(s,dest))
                local beat=deathBeat(replay,enemy,terrain=="water" and "drown" or "fall")
                assert(beat.before.units[enemy.id].hp==startingHP-1)
            else
                assert(enemy.pos==dest and enemy.hp==startingHP-1 and R.UnitAt(s,dest)==enemy)
                assert(not enemy.burning,"The origin fire may not travel with its pushed target")
            end
        end
    end
end

do
    local s=field()
    local mortar=R.AddUnit(s,"artillery",12,"mech")
    local enemy=R.AddUnit(s,"scorpion",28,"enemy")
    s.terrain[28],s.ice[28]="ice",1
    local replay=shoot(s,mortar,28)
    assert(s.terrain[28]=="water")
    deathBeat(replay,enemy,"drown")
end

do
    local s=field()
    local golem=R.AddUnit(s,"combat",19,"mech")
    local tank=R.AddUnit(s,"cannon",18,"mech")
    local first=R.AddUnit(s,"psion",20,"enemy")
    local last=R.AddUnit(s,"psion",26,"enemy")
    last.hp=1
    local fragile=R.AddUnit(s,"scorpion",51,"enemy")
    local survivor=R.AddUnit(s,"scorpion",52,"enemy")
    R.RefreshAura(s)
    fragile.hp,survivor.hp=1,2
    fragile.intent,fragile.burning={dir=4,range=1},true
    local firstReplay=shoot(s,golem,20)
    for _,frame in ipairs(firstReplay) do assert(frame.event.style~="auraLost") end
    assert(first.hp==0 and fragile.hp==1 and survivor.hp==2 and R.UnitAt(s,51)==fragile)
    local lastReplay=shoot(s,tank,26)
    deathBeat(lastReplay,fragile,"auraLost")
    assert(not R.UnitAt(s,51) and not fragile.intent and not fragile.burning)
    assert(survivor.hp==1 and survivor.maxHp==3 and R.UnitAt(s,52)==survivor)
end

print("50 combat cases: four push directions, six terrain types, flying and ground enemies, ice fracture, and aura loss.")
