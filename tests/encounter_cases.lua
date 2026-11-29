-- Run from the project root with Lua 5.1. Set RiftWatchCaseCount before
-- loading the file to expand the deterministic sample per map/difficulty.
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file=line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/"..file) end
end
AddonLoaded()

local R=RiftWatch
R.CanStartScenario=function() return true end
local stats,damage={},{}
local function count(key,n)
    stats[key]=(stats[key] or 0)+(n or 1)
end

-- Record the cause of HP changes even when several attacks and terrain effects
-- resolve within the same EndTurn. The resolver still runs its actual code.
local damageUnit=R.DamageUnit
R.DamageUnit=function(s,u,amount)
    if u.hp>0 and amount>0 and u.team=="enemy" then damage[u.id]=true end
    return damageUnit(s,u,amount)
end

local function checkBoard(s,stable)
    local occupied={}
    for i,u in ipairs(s.units) do
        assert(u.id==i,"unit ID no longer matches its index")
        assert(u.hp>=0 and u.hp<=u.maxHp,"health out of bounds for unit "..i)
        if u.hp>0 and u.team=="enemy" then
            assert(u.pos and u.pos>=1 and u.pos<=64,"living enemy lost its board position: "..i)
            if u.removed then assert(s.phase=="won","living enemy marked removed outside victory: "..i) end
        end
        if u.pos and not u.removed and (u.hp>0 or u.team=="mech") then
            assert(not occupied[u.pos],"two units occupy tile "..u.pos)
            occupied[u.pos]=u
            if stable and u.team=="enemy" and not u.flying then
                assert(s.terrain[u.pos]~="water" and s.terrain[u.pos]~="chasm","ground enemy did not resolve falling or drowning")
            end
        end
    end
    for p,u in pairs(occupied) do assert(R.UnitAt(s,p)==u,"unit hidden from lookup on tile "..p) end
    if not stable then return end
    local queued={}
    for _,p in ipairs(s.spawns) do
        assert(not queued[p] and s.queued[p],"duplicate or empty emergence at "..p)
        queued[p]=true
    end
    for p in pairs(s.queued) do assert(queued[p],"spawn queue lost its marker on tile "..p) end
    for p in pairs(s.queuedElites or {}) do assert(queued[p],"queued elite without a spawn marker") end
    assert(s.turn>=1 and s.turn<=s.turns and s.losses>=0 and s.losses<=s.maxLosses)
end

local function playCase(map,difficulty,seed,variant,trace)
    local s=assert(R.New(seed,map,difficulty))
    local random={rng=1+(seed*913+variant*619)%2147483646}
    local function step(name,action,...)
        local old={}
        for i,u in ipairs(s.units) do
            if u.team=="enemy" then old[i]={hp=u.hp,pos=u.pos,boosted=u.boosted,removed=u.removed} end
        end
        trace[#trace+1]=("T%d:%s"):format(s.turn,name)
        damage={}
        local ok,reason,frames=R.Replay.Collect(s,action,...)
        assert(ok,reason)
        checkBoard(s,true)
        count("actions")
        for i,prior in pairs(old) do
            local u=assert(s.units[i],"enemy disappeared from storage: "..i)
            if name~="rewind" and prior.hp>0 then
                if u.hp==0 then
                    if prior.boosted and not u.boosted then count("aura deaths") end
                    assert(damage[i] or prior.boosted and not u.boosted,"enemy lost its last HP without damage or aura loss: "..i)
                    count("deaths")
                elseif u.removed and not prior.removed then
                    assert(s.phase=="won","alive enemy vanished without retreat: "..i)
                    count("retreats")
                elseif u.hp>prior.hp then
                    assert(u.boosted and not prior.boosted and u.hp==prior.hp+1,"unexpected enemy healing: "..i)
                    count("aura gains")
                elseif u.hp<prior.hp then
                    count("surviving hits")
                end
            end
        end
        for _,frame in ipairs(frames or {}) do
            checkBoard(frame.after,false)
            local e=frame.event
            if e.kind=="push" or e.kind=="move" then
                assert(frame.before.units[e.id] and frame.after.units[e.id],"moving actor missing from replay")
                assert(frame.before.units[e.id].pos==e.from and frame.after.units[e.id].pos==e.to,
                    "movement origin or destination disagrees with replay: "..e.kind.." #"..e.id)
            end
            count("frames")
            count(e.kind)
        end
        return s.phase=="player"
    end

    local function choose(board,priority)
        local best,bestValue
        for p=1,64 do
            if board[p] then
                local value=priority(p)
                if not best or value>bestValue then best,bestValue=p,value end
            end
        end
        return best
    end

    local function movePriority(p)
        local value=R.Roll(random,20)
        if variant%4==0 then return value end
        if s.scenario.sites[p]=="mine" or s.scenario.hazards[p] then value=value-25 end
        if s.fire[p] or s.terrain[p]=="water" then value=value-15 end
        if s.queued[p] and variant%3==0 then value=value+25 end
        if s.pod and s.pod.status=="field" and s.pod.pos==p then value=value+30 end
        return value
    end

    for i=1,3 do
        local tile=choose(s.deploy,function(p) return (R.UnitAt(s,p) and -100 or 0)+R.Roll(random,30) end)
        assert(R.Deploy(s,i,tile))
        trace[#trace+1]="deploy "..i..">"..tile
    end
    step("start",R.ConfirmDeployment)
    while s.phase=="player" do
        local turn=s.turn
        for id=1,3 do
            local u=s.units[id]
            if s.phase~="player" then break end
            if u.hp>0 then
                local p=choose(R.Reachable(s,u),movePriority)
                if p and R.Roll(random,4)>1 then
                    local from=u.pos
                    step("move "..id..">"..p,R.Move,id,p)
                    if s.phase=="player" and R.Roll(random,9)==1 then
                        step("undo "..id,R.UndoMove,id)
                        assert(s.units[id].pos==from,"undo returned the wrong tile")
                    end
                end
                if s.phase=="player" and u.hp>0 then
                    local targets=R.AttackTargets(s,u)
                    local target=choose(targets,function(q)
                        local foe=R.UnitAt(s,q)
                        local value=R.Roll(random,8)
                        if foe and foe.team=="enemy" then value=value+20 end
                        if foe and foe.team=="mech" or s.buildings[q] then value=value-12 end
                        if variant%4==0 or s.scenarioId=="sluice" and R.ScenarioSolid(s,q) then value=value+4 end
                        return value
                    end)
                    local foe=target and R.UnitAt(s,target)
                    if target and ((foe and foe.team=="enemy") or variant%4==0 or R.Roll(random,4)==1) then
                        step("attack "..id..">"..target,R.Attack,id,target)
                    elseif not u.acted and not s.smoke[u.pos] and (u.hp<u.maxHp or u.burning or s.fire[u.pos]) then
                        step("repair "..id,R.Repair,id)
                    end
                end
            end
        end
        if s.phase=="player" and R.ScenarioCanSupport(s) then
            local source=choose(s.scenario.props,function(p) return R.ScenarioSupportReady(s,p) and 1 or 0 end)
            if source and R.ScenarioSupportReady(s,source) then
                local relocation=choose(R.ScenarioSupportMoves(s,source),movePriority)
                if relocation and R.Roll(random,2)==1 then
                    step("support move "..source..">"..relocation,R.ScenarioMoveSupport,source,relocation)
                    source=relocation
                end
                local target=choose(R.ScenarioSupportTargets(s,source),function(q)
                    local at=R.UnitAt(s,q)
                    return (at and at.team=="enemy" and 30 or 0)+R.Roll(random,15)
                end)
                if target then step("support hit "..source..">"..target,R.ScenarioSupport,target,source) end
            end
        end
        if s.phase=="player" and not s.resetUsed and (variant+turn)%7==0 then step("rewind",R.ResetTurn) end
        if s.phase=="player" then
            step("end turn",R.EndTurn)
            assert(s.phase~="player" or s.turn==turn+1,"end turn did not advance exactly once")
        end
    end
    assert(s.phase=="won" or s.phase=="lost","battle did not finish")
    if s.phase=="won" and map=="specimen" then
        local specimen=s.units[s.scenario.specimenId]
        assert(s.reputation==(specimen.hp>0 and 1 or 0),"retreat changed the specimen objective reward")
    end
    local result=R.Score(s)
    local total=0
    for _,row in ipairs(result.rows) do total=total+row.points end
    assert(total==result.total,"battle report rows do not add up")
    assert(R.ScoreRecordValid(result.total,result.grade,s.difficulty,result.ratingVersion),
        "score rejected by its own leaderboard: "..result.total.."/"..result.grade)
    count(s.phase)
    count("battles")
end

local issues={}
local n=RiftWatchCaseCount or 16
for _,map in ipairs(R.Scenarios) do
    for _,difficulty in ipairs({"normal","heroic"}) do
        for variant=1,n do
            local seed=variant<=2 and 2147483644+variant or variant+67
            local trace={}
            local ok,reason=pcall(playCase,map.id,difficulty,seed,variant,trace)
            if not ok then
                issues[#issues+1]=map.id.." "..difficulty.." seed="..seed.." / "..reason.."\n  "..table.concat(trace,"; ")
            end
        end
    end
end
local tallies={}
for key,value in pairs(stats) do tallies[#tallies+1]=key.."="..value end
table.sort(tallies)
print("Encounter stress test: "..table.concat(tallies,", "))
assert(#issues==0,("Found %d failing cases.\n%s"):format(#issues,table.concat(issues,"\n",1,math.min(#issues,12))))
assert(stats.battles==#R.Scenarios*2*n and stats["surviving hits"]>0 and stats.retreats>0)
