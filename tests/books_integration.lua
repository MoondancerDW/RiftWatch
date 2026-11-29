-- Player entry points and real account-wide journal; the second copy is read by an alt.
local name,object="One",nil
function UnitFullName(unit) if unit=="player" then return name,"Realm" end end
function UnitGUID(unit)
    if unit=="player" then return "Player-1-"..name end
    if unit=="npc" then return object end
end
function GetLocale() return "ruRU" end
function ItemTextGetPage() return 1 end
function ItemTextGetText() return "Запись исследователя." end
function ItemTextGetItem() return "Записки экспедиции" end
function ItemTextGetMaterial() return "Parchment" end
function ItemTextHasNextPage() return false end
local function boot()
    dofile("tests/frame_mock.lua")
    for line in io.lines("RiftWatch/RiftWatch.toc") do
        local file=line:match("^([%w_]+%.lua)")
        if file then dofile("RiftWatch/"..file) end
    end
    AddonLoaded()
    MockDispatchEvent("PLAYER_LOGIN")
    MockDispatchEvent("PLAYER_ENTERING_WORLD")
end
local function read(spawn)
    object="GameObject-0-1-2-3-175725-"..spawn
    MockDispatchEvent("ITEM_TEXT_BEGIN")
    MockDispatchEvent("ITEM_TEXT_READY")
    MockDispatchEvent("ITEM_TEXT_CLOSED")
    object=nil
end
local function booksButton(parent)
    for _,b in ipairs(Frames) do
        if b.parent==parent and b.caption and b.caption:GetText()=="Книги" then return b end
    end
end
boot()
assert(RiftWatch.Collection.Balance()==0)
read("00000001")
assert(RiftWatch.Collection.Balance()==1 and #RiftWatch.Books.Rows()==1)
SlashCmdList.RIFTWATCH("")
for i=1,45 do MockTick(.08) end
booksButton(RiftWatchWindow):Click()
assert(RiftWatchBooksWindow:IsShown())
RiftWatchWindow:Hide()
SlashCmdList.RIFTWATCH("books")
assert(RiftWatchWindow:IsShown() and RiftWatchBooksWindow:IsShown())
RiftWatch.Books.Hide()
SlashCmdList.RIFTWATCH("new")
local pickerButton
for _,b in ipairs(Frames) do
    if b.parent~=RiftWatchWindow and b.caption and b.caption:GetText()=="Книги" then pickerButton=b; break end
end
assert(pickerButton and pickerButton.parent:IsShown())
pickerButton:Click()
assert(RiftWatchBooksWindow:IsShown() and RiftWatchBooksWindow:GetFrameLevel()>pickerButton.parent:GetFrameLevel())
name="Two"
RiftWatchLeaderDB,RiftWatchTradeDB,RiftWatchWorldCombatDB,RiftWatchCollectionDB=nil,nil,nil,nil
boot()
read("00000002")
local rows=RiftWatch.Books.Rows()
assert(RiftWatch.Collection.Balance()==1 and #rows==1 and rows[1].edition.pages[1]=="Запись исследователя.")
print("Book entry points, account reward and reading on an alt passed")
