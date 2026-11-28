-- Authored positions for comparing planning behavior on the same board.
-- A whole terrain archetype belongs to one set, including its reflections.
local archetypes = {
    {id="open",       at=28, mechs={19,45,54}, houses={15,35,38,42}},
    {id="alley",      test=true, at=30, mechs={28,39,50}, houses={10,21,48,57}, mountains={5,13,20,29,38,45,53}},
    {id="shore",      test=true, at=26, mechs={19,38,52}, houses={12,30,44,61}, water={17,18,25,27,33,34,35,36}},
    {id="smoke",      at=35, mechs={15,38,53}, houses={28,33,51,59}, smoke={20,27,34,36,43,50}},
    {id="burning",    test=true, at=29, mechs={14,42,55}, houses={21,32,36,50}, fire={22,28,30,37,43}},
    {id="tunnel",     at=29, mechs={21,52,55}, houses={25,35,38,46}, queued={20,22,30,37,43}},
    {id="danger",     at=44, mechs={17,29,53}, houses={21,36,46,60}, hazards={35,37,43,45,52}},
    {id="crowd",      test=true, at=35, mechs={30,46,61}, houses={19,33,50,57}, allies={27,36,44}, targeted={26,43}},
    {id="crystal",    test=true, at=29, mechs={27,43,46}, houses={21,37,54,59}, pod={28}, mountains={20,22,38}},
    {id="stronghold", at=19, mechs={54,55,56}, houses={36,45,50}, mountains={11,12,18,20,21,26,27,28}},
    {id="repel",      test=true, at=27, mechs={19,43,55}, houses={13,29,33,60}, previousPos={26}, previousTarget={19}},
    {id="infrastructure",at=36, mechs={20,42,62}, houses={9,18,51}, props={29,53}, mountains={37,44}},
    {id="isolated",   at=1, mechs={62,63,64}, houses={54,55,56}, mountains={3,10,11,18,19,20}},
    {id="frozen",     at=36, mechs={19,37,57}, houses={14,29,48,51}, allies={35}, frozen={35}},
    {id="powerless",  at=43, mechs={20,41,59}, houses={19,34,49,53}, unpowered={19,34,49,53}},
    {id="hazardline", test=true, at=50, mechs={13,20,57}, houses={9,26,47,52}, hazards={42,43,44,45,51,58,59,60}},
}
local kinds={"scorpion","firefly","hornet","psion"}
local keys={"mechs","houses","water","mountains","fire","smoke","queued","targeted","hazards","pod",
    "allies","props","previousPos","previousTarget","frozen","unpowered"}
local boards={}
local function translate(p, transform)
    local x,y=(p-1)%8,math.floor((p-1)/8)
    if transform%2==0 then x=7-x end
    if transform>2 then y=7-y end
    return 1+x+8*y
end
for _,original in ipairs(archetypes) do
    for transform=1,4 do
        for _,kind in ipairs(kinds) do
            local board={id=original.id.."-"..transform.."-"..kind, kind=kind, start=translate(original.at,transform),
                set=original.test and "test" or "calibration"}
            for _,key in ipairs(keys) do
                board[key]={}
                for _,p in ipairs(original[key] or {}) do
                    board[key][#board[key]+1]=translate(p,transform)
                end
            end
            boards[#boards+1]=board
        end
    end
end
return boards
