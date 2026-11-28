dofile("tests/frame_mock.lua")
local name,realm="Новичок","Первый мир"
function UnitFullName(unit)
    if unit=="player" then return name,realm end
end
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file=line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/"..file) end
end
AddonLoaded()
local R=RiftWatch
local function visible(f)
    return f.shown and (not f.parent or visible(f.parent))
end
local function click(text,optional)
    local candidate
    for _,f in ipairs(Frames) do
        if f.caption and f.caption:GetText()==text and f.enabled and visible(f)
            and (not candidate or f:GetFrameLevel()>candidate:GetFrameLevel()) then candidate=f end
    end
    if candidate then candidate:Click(); return true end
    assert(optional,text)
end
local function deployment()
    assert(R.state.phase=="deploy" and R.state.scenarioId=="defense" and R.state.difficulty=="normal")
    return R.state
end
local function tile(p)
    local input=R.Iso.input
    local x,y,w=MockBounds(R.Iso.scene,input)
    local sx,sy=R.Iso.Center(p)
    MockCursorAt(input,x+sx*w/640,y+sy*w/640)
    input:Click("LeftButton")
end
local function settle()
    for _=1,40 do MockTick(.06) end
end

SlashCmdList.RIFTWATCH("")
local first=deployment()
assert(R.Iso.ordersLocked and not click("Нет, играть",true))
settle()
assert(click("Нет, играть"))
assert(deployment()==first and not first.tutorialStep and RiftWatchOnboardingDB[R.CharacterKey()])
SlashCmdList.RIFTWATCH("")
SlashCmdList.RIFTWATCH("")
assert(R.state==first and not click("Пройти обучение",true))

SlashCmdList.RIFTWATCH("")
realm="Второй мир"
R.Replay.SetFast(true)
SlashCmdList.RIFTWATCH("")
local second=deployment()
assert(second~=first and click("Пройти обучение") and second.tutorialStep==1)
local positions={}
for p=1,64 do if second.deploy[p] then positions[#positions+1]=p end end
for i=1,3 do tile(positions[i]) end
assert(click("Начать бой") and second.phase=="player" and second.tutorialStep==2)
assert(click("Вернуть начало хода") and click("Перемотать") and second.tutorialStep==2)
second.gridDefense=100
assert(click("Завершить ход"))
assert(click("Завершить ход") and second.phase=="player" and second.turn==2 and second.tutorialStep==4)
assert(click("Завершить ход"))
assert(click("Завершить ход") and second.turn==3 and not second.tutorialStep)

SlashCmdList.RIFTWATCH("")
realm="Первый мир"
SlashCmdList.RIFTWATCH("")
assert(R.state==first and not click("Пройти обучение",true))
SlashCmdList.RIFTWATCH("")
realm="Второй мир"
SlashCmdList.RIFTWATCH("")
assert(R.state==second and not click("Пройти обучение",true))

name="Другой"
SlashCmdList.RIFTWATCH("")
SlashCmdList.RIFTWATCH("")
local third=deployment()
assert(third~=second and third.introPending)
SlashCmdList.RIFTWATCH("")
SlashCmdList.RIFTWATCH("")
assert(R.state==third and click("Нет, играть"))
print("Onboarding passed: first name/realm, accept, decline, resume prompt, arrival, reset and retained battles.")
