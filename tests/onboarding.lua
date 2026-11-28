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
local function click(text)
    local candidate
    for _,f in ipairs(Frames) do
        if f.caption and f.caption:GetText()==text and f.enabled and visible(f)
            and (not candidate or f:GetFrameLevel()>candidate:GetFrameLevel()) then candidate=f end
    end
    assert(candidate,text)
    candidate:Click()
end
local function checkNoLesson()
    for _,f in ipairs(Frames) do
        if visible(f) and type(f.text)=="string" then
            assert(not f.text:find("обучени",1,true),f.text)
            assert(not f.text:find("Подведите меха и оттолкните",1,true),f.text)
        end
    end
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
assert(R.Iso.ordersLocked)
settle()
checkNoLesson()
assert(deployment()==first and RiftWatchOnboardingDB[R.CharacterKey()])
SlashCmdList.RIFTWATCH("")
SlashCmdList.RIFTWATCH("")
assert(R.state==first)
checkNoLesson()

SlashCmdList.RIFTWATCH("")
realm="Второй мир"
R.Replay.SetFast(true)
SlashCmdList.RIFTWATCH("")
local second=deployment()
assert(second~=first and RiftWatchOnboardingDB[R.CharacterKey()])
checkNoLesson()
local positions={}
for p=1,64 do if second.deploy[p] then positions[#positions+1]=p end end
for i=1,3 do tile(positions[i]) end
click("Начать бой")
assert(second.phase=="player" and second.checkpoint)
second.tutorialStep,second.checkpoint.tutorialStep=2,1

SlashCmdList.RIFTWATCH("")
realm="Первый мир"
SlashCmdList.RIFTWATCH("")
assert(R.state==first)
SlashCmdList.RIFTWATCH("")
realm="Второй мир"
SlashCmdList.RIFTWATCH("")
assert(R.state==second and second.phase=="player")
checkNoLesson()
assert(not second.tutorialStep and not second.checkpoint.tutorialStep)
click("Вернуть начало хода")
click("Перемотать")
assert(second.resetUsed and not second.tutorialStep)

name="Другой"
SlashCmdList.RIFTWATCH("")
SlashCmdList.RIFTWATCH("")
local third=deployment()
assert(third~=second and not third.introPending)
RiftWatchOnboardingDB[R.CharacterKey()]=nil
third.introPending=true
SlashCmdList.RIFTWATCH("")
SlashCmdList.RIFTWATCH("")
assert(R.state==third and not third.introPending and RiftWatchOnboardingDB[R.CharacterKey()])
checkNoLesson()

name="Знакомый"
RiftWatchOnboardingDB[R.CharacterKey()]=true
SlashCmdList.RIFTWATCH("")
SlashCmdList.RIFTWATCH("")
assert(not R.state)
checkNoLesson()
print("First opening passed: immediate deployment, no lesson prompt, legacy cleanup, rewind and retained battles.")
