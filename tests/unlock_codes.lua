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
local function submit()
    local box=input()
    box.scripts.OnEnterPressed(box)
end
local function starts(prefix)
    return find(function(f)
        return f.kind=="Text" and f:GetText():sub(1,#prefix)==prefix
    end)
end

SlashCmdList.RIFTWATCH("new")
assert(note("v1.0.0"))
button("Нормальная"):Click()
button("Случайная"):Click()
local finale=button("Последний рубеж")
local previous=R.state
assert(not finale.enabled)
edit("0451")
assert(not R.CanStartScenario("finale") and not finale.enabled and not starts("Жульничество разрешено!"))
submit()
assert(starts("Жульничество разрешено!") and finale.enabled)
assert(input():GetText()=="" and R.state==previous)
assert(R.CanStartScenario("finale","normal") and not R.CanStartScenario("finale","heroic"))

button("Героическая"):Click()
assert(not finale.enabled)
edit("0451")
submit()
assert(note("Этот код уже использован.") and not finale.enabled and R.state==previous)

button("Рельсы Стальгорна"):Click()
edit(" idDqD ")
local go=find(function(f)
    return f.caption and (f.caption:GetText()=="Высадиться" or f.caption:GetText()=="Заменить миссию")
end)
assert(go):Click()
assert(starts("Жульничество разрешено!") and R.state==previous and input():GetText()=="")
for _,id in ipairs({"boulder","hook","judo"}) do assert(R.Workshop.IsUnlocked(id)) end
assert(R.Workshop.Status("convoy")=="locked")
R.Leaders.RecordVictory("convoy","normal")
button("Случайная"):Click(); button("Рельсы Стальгорна"):Click()
assert(R.Workshop.Status("convoy")=="available" and button("Испытание").enabled)
edit("1488"); submit()
assert(finale.enabled and R.CanStartScenario("finale","heroic") and R.Leaders.VictoryCount("heroic")==0)

edit("13376"); submit()
assert(R.state.scenarioId=="convoy" and R.state.seed==13376 and R.state.difficulty=="heroic")
assert(R.Workshop.Supply().items==0)
SlashCmdList.RIFTWATCH("new")
button("Рельсы Стальгорна"):Click()
edit("01337"); submit()
assert(R.state.seed==1337 and R.Workshop.Supply().items==0)
SlashCmdList.RIFTWATCH("new")
button("Тот же код"):Click()
assert(input():GetText()=="1337")
submit()
assert(R.state.seed==1337 and R.Workshop.Supply().items==0)

SlashCmdList.RIFTWATCH("new")
edit("iddqd!"); submit()
assert(note("Код должен быть целым числом от 1 до 2147483646."))
edit("1337"); submit()
assert(starts("Жульничество разрешено!") and R.Workshop.Supply().items==1)
local saved=RiftWatchWorkshopDB
AddonLoaded()
SlashCmdList.RIFTWATCH("new")
edit("1337"); submit()
assert(note("Этот код уже использован.") and saved==RiftWatchWorkshopDB)
assert(R.Workshop.Supply().items==1)
print("One-use code progression, both finale gates, real seed confirmation and UI version passed")
