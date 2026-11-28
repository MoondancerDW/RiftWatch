-- Compare the addon planner with the same test boards used by -EnemyPlanning.
local R=RiftWatch
local boards=dofile("tools/reference/ai_boards.lua")
local legacyPlan
if not R.ChooseEnemyAction then
    for i=1,40 do
        local name,value=debug.getupvalue(R.BeginTurn,i)
        if name=="planEnemy" then legacyPlan=value; break end
    end
    assert(legacyPlan,"Cannot find the planner in the 0.9 baseline")
end

local function build(spec,seed)
    local s={seed=seed,turn=2,rng=seed,phase="player",turns=4,scenarioId="defense",
        terrain={},buildings={},fire={},smoke={},queued={},spawns={},units={},losses=0,maxLosses=3,
        mountains={},ice={},ruins={},log={},scenario={props={},sites={},hazards={}}}
    for p=1,64 do s.terrain[p]="ground" end
    for _,p in ipairs(spec.houses) do s.terrain[p],s.buildings[p]="building",2 end
    for _,p in ipairs(spec.mountains) do s.terrain[p],s.mountains[p]="mountain",2 end
    for _,p in ipairs(spec.water) do s.terrain[p]="water" end
    for _,p in ipairs(spec.fire) do s.fire[p]=true end
    for _,p in ipairs(spec.smoke) do s.smoke[p]=true end
    for _,p in ipairs(spec.queued) do s.queued[p]="scorpion" end
    for _,p in ipairs(spec.hazards) do s.scenario.hazards[p]="strike" end
    for _,p in ipairs(spec.props) do s.scenario.props[p]={kind="guard",hp=1,maxHp=1} end
    if spec.pod[1] then s.pod={status="field",pos=spec.pod[1]} end
    for i,p in ipairs(spec.mechs) do R.AddUnit(s,({"combat","cannon","artillery"})[i],p,"mech") end
    local claims={}
    for _,p in ipairs(spec.allies) do
        local ally=R.AddUnit(s,"scorpion",p,"enemy")
        for _,q in ipairs(spec.targeted) do
            if R.Distance(p,q)==1 and R.Direction(p,q) then
                ally.intent={dir=R.Direction(p,q),range=1}; claims[q]=1; break
            end
        end
    end
    for _,p in ipairs(spec.targeted) do assert(claims[p],"No equivalent earlier intent on "..spec.id) end
    local u=R.AddUnit(s,spec.kind,spec.start,"enemy")
    u.previousTarget,u.previousPosition=spec.previousTarget[1],spec.previousPos[1]
    return s,u,claims
end

local out={}
for _,spec in ipairs(boards) do
    if #spec.frozen==0 and #spec.unpowered==0 then
        local sample={rng=1}
        for i=1,#spec.id do sample.rng=(sample.rng*131+spec.id:byte(i))%2147483647 end
        for trial=1,256 do
            local seed=R.Roll(sample,2147483646)
            local s,u,claims=build(spec,seed)
            local p,q
            if legacyPlan then
                legacyPlan(s,u,claims,1)
                p,q=u.pos,R.Threats(s,u)[1]
            else
                local order=R.ChooseEnemyAction(s,u)
                p,q=order.pos,order.target
            end
            local near=R.UnitAt(s,q)
            local kind=q and (s.buildings[q] and "house" or near and near.team=="mech" and "mech"
                or R.ScenarioTarget(s,q) and "objective" or "other") or "none"
            out[#out+1]=table.concat({spec.id,spec.set,spec.kind,p,q or 0,kind},"\t")
        end
    end
end
return table.concat(out,"\n")
