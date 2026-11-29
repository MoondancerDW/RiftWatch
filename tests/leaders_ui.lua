-- Leaderboard UI interactions using the actual scene and persisted record format.
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local name=line:match("^([%w_]+%.lua)")
    if name then dofile("RiftWatch/"..name) end
end
AddonLoaded()
local R=RiftWatch
local function visible(f)
    return f:IsShown() and (not f.parent or visible(f.parent))
end

local function find(caption)
    local result
    for _,f in ipairs(Frames) do
        if f.caption and f.caption:GetText()==caption and visible(f) and f:IsEnabled()
            and (not result or f:GetFrameLevel()>result:GetFrameLevel()) then
            result=f
        end
    end
    return assert(result,caption)
end

local function press(caption)
    local b=find(caption)
    MockCursorAt(b,b:GetWidth()/2,b:GetHeight()/2)
    b:Click()
end

function UnitFullName(unit)
    if unit=="player" then return "Торин","Хранитель" end
end
function UnitClass(unit)
    if unit=="player" then return "Воин","WARRIOR" end
end
RiftWatchOnboardingDB={[R.CharacterKey()]=true}
local status,syncs="solo",0
R.Leaders.Status=function() return status end
R.Leaders.Sync=function() syncs=syncs+1 end

SlashCmdList.RIFTWATCH("")
press("Лидеры")
local m=assert(RiftWatchLeadersWindow)
assert(visible(m) and visible(m.empty) and not visible(m.rows[1]))
assert(syncs==1 and m.status:GetText():find("Вне группы",1,true))
press("Закрыть")
assert(not visible(m) and find("Высадиться") and not R.state, "first-run picker was lost")
press("Отмена")

assert(R.Leaders.Record("convoy",1000,"S"))
assert(R.Leaders.Record("sluice",820,"A"))
for i=1,12 do
    RiftWatchAccountLeaderDB.tables[R.RatingVersion].peers["fixture"..i]={
        name=i<=2 and "Вейла" or "Игрок"..i,
        realm=i==1 and "Долина" or "Шторм",
        class=i==1 and "MAGE" or "HUNTER",
        best={convoy={score=928-i,grade="A"}},
        seen=1,
    }
end
SlashCmdList.RIFTWATCH("1")
for _=1,40 do MockTick(.05) end
local fast,leaders,sound=find(">>"),find("Лидеры"),find("Звук: вкл.")
assert(fast.anchor[4]+fast.w < leaders.anchor[4] and leaders.anchor[4]+leaders.w < sound.anchor[4])
assert(not fast.caption:IsShown(), "icon should replace the visible glyphs")
local pieces=0
for _,part in ipairs(Frames) do
    if part.parent==fast and part.kind=="Texture" and part.rgba and part.h==1 then pieces=pieces+1 end
end
assert(pieces>=24,"filled triangles were not built")
MockCursorAt(fast,15,15)
assert(GameTooltip:IsOwned(fast) and GameTooltip.lines[1][1]=="Мгновенный режим")
fast:Click()
assert(R.Replay.Fast())
fast:Click()
assert(not R.Replay.Fast())

status="group"
press("Лидеры")
assert(syncs==2 and m.map==nil and m.title:GetText()=="Лучшие результаты")
assert(m.rows[1].player:GetText()=="Торин")
assert(m.rows[1].points:GetText()=="1000" and m.rows[1].total:GetText()=="1820")
assert(m.rows[1].map:GetText()=="Рельсы Стальгорна" and m.rows[1].grade:GetText()=="S")
assert(m.rows[2].player:GetText()=="Вейла-Долина" and m.rows[3].player:GetText()=="Вейла-Шторм")
assert(m.rows[2].player.color[1]==R.Leaders.ClassColor("MAGE")[1])
assert(m.rows[1].grade.color[2]==R.ScoreGradeColor("S")[2])
press("Далее")
assert(m.page==2 and m.rows[1].rank:GetText()=="11" and not visible(m.rows[4]))
press("Назад")
press("Шлюзы старой штольни")
assert(m.map=="sluice" and m.title:GetText()=="Шлюзы старой штольни")
assert(m.description:GetText()==R.DisplayText(R.ScenarioById.sluice.brief))
assert(m.rows[1].points:GetText()=="820" and m.rows[1].grade:GetText()=="A")
assert(not m.rows[1].map:IsShown() and not m.mapHeader:IsShown())
assert(not visible(m.rows[2]) and not visible(m.following))

press("Сапёры Дун Морога")
assert(visible(m.empty) and not visible(m.rows[1]))
status="syncing"
assert(R.Leaders.Record("mines",775,"B"))
assert(not visible(m.empty) and m.rows[1].points:GetText()=="775" and m.map=="mines")
assert(m.status:GetText():find("обмен",1,true))
press("Обновить"); assert(syncs==3)
assert(R.Leaders.Record("mines",1210,"SSS","heroic"))
assert(m.rows[1].points:GetText()=="1210" and m.rows[1].grade:GetText()=="SSS")
assert(m.rows[1].badge.skull:IsShown() and m.rows[1].badge.art.uv[1]>.5 and m.rows[1].badge.art.uv[3]>.5)
press("Шлюзы старой штольни")
assert(not m.rows[1].badge.skull:IsShown() and m.rows[1].badge.art.uv[1]>.75 and m.rows[1].badge.art.uv[3]<.5)
assert(not visible(m.archive))
assert(R.Leaders.Record("sluice",950,"S","normal",1))
assert(visible(m.archive))
press("Архив")
assert(m.archived and m.map=="sluice" and not m.sync:IsEnabled())
assert(m.rows[1].points:GetText()=="950" and m.rows[1].grade:GetText()=="S")
assert(m.status:GetText():find("до обновления",1,true))
press("Текущие")
assert(not m.archived and m.map=="sluice" and m.rows[1].points:GetText()=="820")
assert(R.Leaders.Record("sluice",900,"A","normal",R.LegacyRatingVersion))
press("0.15")
assert(m.version==R.LegacyRatingVersion and m.map=="sluice" and m.sync:IsEnabled())
assert(m.rows[1].points:GetText()=="900" and m.status:GetText():find("0.15",1,true))
press("Как начисляются очки")
assert(not visible(m) and find("К лидерам"))
press("К лидерам")
assert(visible(m) and m.version==R.LegacyRatingVersion and m.map=="sluice")
assert(R.Leaders.Record("sluice",985,"S","normal",R.ObjectiveRatingVersion))
press("0.17.2")
assert(m.version==R.ObjectiveRatingVersion and m.map=="sluice" and m.sync:IsEnabled())
assert(m.rows[1].points:GetText()=="985" and m.status:GetText():find("0.17.2",1,true))
press("Как начисляются очки")
assert(not visible(m) and find("К лидерам"))
press("К лидерам")
assert(visible(m) and m.version==R.ObjectiveRatingVersion and m.map=="sluice")
press("Текущие")
assert(not m.version and m.rows[1].points:GetText()=="820")
assert(R.Leaders.Record("sluice",984,"S","normal",R.ProtectionRatingVersion))
press("0.17.3")
assert(m.version==R.ProtectionRatingVersion and m.rows[1].points:GetText()=="984")
press("Как начисляются очки"); press("К лидерам"); press("Текущие")
assert(not m.version and m.rows[1].points:GetText()=="820")
press("Закрыть"); assert(not visible(m) and RiftWatchWindow:IsShown())
print("Leaderboard UI: map picker, pagination, class and medal colors, legacy archive, live refresh and acceleration icon.")
