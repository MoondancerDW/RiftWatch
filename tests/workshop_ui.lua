-- Exercise the trial and the next deployment through the real UI entry points.
dofile("tests/frame_mock.lua")
function UnitFullName(unit)
    if unit=="player" then return "TrialTester","WorkshopMock" end
end
function UnitGUID(unit)
    if unit=="player" then return "Player-999-ABC" end
end
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file=line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/"..file) end
end
AddonLoaded()
local R=RiftWatch
local W=R.Workshop
R.Replay.SetFast(true)

local function shown(frame)
    return frame and frame:IsShown() and (not frame.parent or shown(frame.parent))
end
local function button(text)
    for _,frame in ipairs(Frames) do
        if frame.caption and frame.caption:GetText()==text and shown(frame) then return frame end
    end
end
local function click(text)
    local frame=assert(button(text),"missing button "..text)
    frame:Click()
end
local function chargeButtons()
    local buttons={}
    for _,frame in ipairs(Frames) do
        if frame.caption and frame.caption:GetText()=="+1 заряд" and shown(frame) then buttons[#buttons+1]=frame end
    end
    return buttons
end
local function place(s)
    local i=1
    for p=1,64 do
        if s.deploy[p] and not R.UnitAt(s,p) then
            assert(R.Deploy(s,i,p))
            i=i+1
            if i>3 then return end
        end
    end
    error("insufficient deployment tiles")
end

-- Seed the account with one real collected crystal in a separate regular battle.
local training=assert(R.New(341,"defense","normal",nil,nil,{workshop=true}))
place(training)
assert(R.ConfirmDeployment(training))
training.pod={status="field",pos=training.units[1].pos}
R.Land(training,training.units[1])
assert(W.Supply().items==1 and W.Supply().activeCharges==3)
local balance=R.Collection.Balance()

SlashCmdList.RIFTWATCH("new")
click("Шлюзы старой штольни")
assert(not button("Испытание"))
assert(R.Leaders.RecordVictory("sluice"))
click("Рельсы Стальгорна")
click("Шлюзы старой штольни")
click("Испытание")
click("Начать испытание")
local trial=R.state
assert(trial.trial=="sluice" and trial.phase=="player" and trial.seed==1428623)
assert(trial.units[1].pos==36 and trial.units[2].pos==44 and trial.units[3].pos==43)
assert(trial.units[3].kind=="boulder" and W.Team()[3]=="artillery" and not W.IsUnlocked("boulder"))
assert(not R.Deploy(trial,1,44))
assert(trial.phase=="player" and W.Supply().activeCharges==3 and trial.pod==nil)

-- A replay verified on the shipped fixed layout through the third turn.
local route={
    {"Move",3,19},{"Attack",3,3},{"Move",1,21},{"Attack",1,13},{"Move",2,47},{"EndTurn"},
    {"Attack",2,39},{"Move",3,26},{"Attack",3,31},{"Attack",1,22},{"EndTurn"},
    {"Move",1,6},{"Repair",1},{"Attack",2,23},{"Move",3,29},{"Attack",3,27},{"EndTurn"},
    {"Move",3,21},{"Attack",3,23},{"Attack",1,14},{"Repair",2},
}
for _,step in ipairs(route) do assert(R[step[1]](trial,unpack(step,2))) end
-- Reopen to redraw the board after issuing most of the replay via combat API.
SlashCmdList.RIFTWATCH("")
SlashCmdList.RIFTWATCH("")
click("Завершить ход")
assert(trial.phase=="won" and W.Status("sluice")=="completed" and W.Notice().machine=="boulder")
assert(R.Collection.Balance()==balance)
click("Настроить отряд")
assert(shown(RiftWatchWorkshop) and W.Notice()==nil)
assert(W.Supply().activeCharges==3)

-- Select the new machine and arm two slots. In-progress/finished squads remain snapshots.
local choice
for _,frame in ipairs(Frames) do
    if frame.kind=="Button" and frame.parent==RiftWatchWorkshop and type(frame.name)=="table"
        and frame.name:GetText()==R.Names.boulder then choice=frame; break end
end
assert(choice and choice:IsEnabled())
choice:Click()
assert(W.Team()[1]=="boulder" and trial.units[1].kind=="combat")
chargeButtons()[1]:Click()
chargeButtons()[1]:Click()
assert(W.Supply().slots[1] and W.Supply().slots[2] and W.Supply().activeCharges==3)
click("Готово")
assert(not shown(RiftWatchWorkshop) and not button("Настроить отряд"))
R.RecordFinishedBattle(trial)
assert(W.Notice()==nil)

SlashCmdList.RIFTWATCH("new")
click("Шлюзы старой штольни")
assert(not button("Испытание"))
click("Высадиться")
local nextBattle=R.state
assert(nextBattle~=trial and not nextBattle.trial and nextBattle.phase=="deploy")
assert(nextBattle.units[1].kind=="boulder" and nextBattle.units[2].kind=="cannon")
assert(nextBattle.chargedSlots[1] and nextBattle.chargedSlots[2] and not nextBattle.chargedSlots[3])
assert(W.Supply().activeCharges==3)
place(nextBattle)
assert(R.ConfirmDeployment(nextBattle))
assert(W.Supply().activeCharges==1 and not next(W.Supply().slots))
assert(trial.units[1].kind=="combat" and trial.units[3].kind=="boulder")

print("Workshop UI trial route, unlock modal, team snapshot and charge deployment passed")
