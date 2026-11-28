dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file=line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/"..file) end
end
AddonLoaded()
local R=RiftWatch
R.Replay.SetFast(true)
local function visible(f)
    return f.shown and (not f.parent or visible(f.parent))
end
local function find(predicate)
    for _,f in ipairs(Frames) do
        if visible(f) and predicate(f) then return f end
    end
end
local function button(label)
    return assert(find(function(f) return f.caption and f.caption:GetText()==label end),label)
end
local function note(label)
    return find(function(f) return f.kind=="Text" and f:GetText()==label end)
end
local function input()
    return assert(find(function(f) return f.kind=="EditBox" end))
end
local function edit(text)
    local box=input()
    box:SetText(text)
    box.scripts.OnTextChanged(box,true)
end
local function freshPicker()
    RiftWatchLeaderDB=nil
    SlashCmdList.RIFTWATCH("new")
    assert(not R.CanStartScenario("finale") and not button("Последний рубеж").enabled)
    button("Случайная"):Click()
end
local success="Жульничество разрешено!"
for _,value in ipairs({"0451","1337","1488","iseedeadpeople","iddqd","WhosYourDaddy"}) do
    freshPicker()
    local previous=R.state
    for i=1,#value do edit(value:sub(1,i)) end
    assert(note(success) and button("Последний рубеж").enabled)
    assert(R.state==previous and R.CanStartScenario("finale") and R.Leaders.VictoryCount()==0)
    button("Последний рубеж"):Click()
    assert(input():GetText()=="")
    input().scripts.OnEnterPressed(input())
    assert(R.state.scenarioId=="finale" and R.state.phase=="deploy")
end

freshPicker()
edit("iddqd!")
input().scripts.OnEnterPressed(input())
assert(not R.CanStartScenario("finale") and note("Код должен быть целым числом от 1 до 2147483646."))
edit("IDDQD")
assert(note(success))
edit("IDDQ")
assert(not note(success) and R.CanStartScenario("finale"))
local saved=RiftWatchLeaderDB
AddonLoaded()
assert(RiftWatchLeaderDB==saved and R.CanStartScenario("finale") and R.Leaders.VictoryCount()==0)

freshPicker()
button("Рельсы Стальгорна"):Click()
edit("iddqd")
assert(R.CanStartScenario("finale") and note(success))
input().scripts.OnEnterPressed(input())
assert(R.state.scenarioId=="convoy" and R.CanStartScenario("finale"))
freshPicker()
button("Рельсы Стальгорна"):Click()
edit("0451")
assert(R.CanStartScenario("finale") and note(success))
input().scripts.OnEnterPressed(input())
assert(R.state.scenarioId=="convoy" and R.state.seed==451 and R.CanStartScenario("finale"))

for _,value in ipairs({"0451","IDDQD"}) do
    freshPicker()
    edit(value)
    input().scripts.OnEnterPressed(input())
    assert(R.state.phase=="deploy" and R.CanStartScenario("finale"))
    if tonumber(value) then assert(R.state.seed==tonumber(value)) end
end
freshPicker()
edit("451")
assert(not R.CanStartScenario("finale") and not note(success))
print("Unlock codes passed: all six, character-only persistence, random and named map launch, visible feedback and invalid input.")
