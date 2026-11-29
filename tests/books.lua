dofile("tests/frame_mock.lua")
local available=true
RiftWatch={CharacterKey=function() return "Archivist-Realm" end}
local obj,title,pages,page,material,creator
local lang="ruRU"
function GetLocale() return lang end
function UnitGUID(unit)
    if unit=="player" then return "Player-1-007" end
    assert(unit=="npc")
    return obj
end
function ItemTextGetItem() return title end
function ItemTextGetCreator() return creator end
function ItemTextGetText() return pages and pages[page] end
function ItemTextGetPage() return page end
function ItemTextHasNextPage() return page<#pages end
function ItemTextGetMaterial() return material end
local moves=0
function ItemTextNextPage()
    assert(page<#pages)
    page=page+1
    moves=moves+1
end
function ItemTextPrevPage()
    assert(page>1)
    page=page-1
    moves=moves+1
end
function hooksecurefunc(name,after)
    local original=_G[name]
    _G[name]=function(...) original(...); after(...) end
end
local function reloadCollection()
    dofile("RiftWatch/Collection.lua")
    AddonLoaded()
    local realGrant=RiftWatch.Collection.GrantWorldBook
    RiftWatch.Collection.GrantWorldBook=function(...)
        if not available then return false end
        return realGrant(...)
    end
end
reloadCollection()
dofile("RiftWatch/Books.lua")
dofile("RiftWatch/BooksUI.lua")
local B=RiftWatch.Books
local function open(id,t,data,mat,author)
    obj=type(id)=="number" and ("GameObject-0-1-2-3-"..id.."-00000001") or id
    title,pages,page,material,creator=t,data,1,mat,author
    MockDispatchEvent("ITEM_TEXT_BEGIN")
    MockDispatchEvent("ITEM_TEXT_READY")
end
local function close()
    MockDispatchEvent("ITEM_TEXT_CLOSED")
    obj=nil
end
local function turn()
    MockTick(.02)
    MockDispatchEvent("ITEM_TEXT_READY")
end
local function cash() return RiftWatch.Collection.Balance() end
local function visibleText(s)
    for _,f in ipairs(Frames) do if f.text==s then return f end end
end

-- A known bound book is recognized even if the client chooses a different material.
open(21581,"Альманах",{"<HTML><BODY><P>Первая &amp; вторая</P></BODY></HTML>","Глава 2","Эпилог"},"Stone")
assert(cash()==1 and #B.Rows()==1 and not B.Rows()[1].edition.complete)
turn(); assert(page==2); turn(); assert(page==3)
turn(); assert(page==2); turn(); assert(page==1)
assert(moves==4 and B.Rows()[1].edition.last==3 and B.Rows()[1].edition.complete)
assert(B.Rows()[1].edition.pages[2]=="Глава 2")
close()
open(21581,title,pages)
turn(); assert(moves==4 and cash()==1)
close()
-- A client can expose the GameObject only at BEGIN, before the first page arrives.
obj="GameObject-0-1-2-3-21581-ABCD"; page=1
MockDispatchEvent("ITEM_TEXT_BEGIN")
obj=nil
MockDispatchEvent("ITEM_TEXT_READY")
assert(cash()==1)
close()
-- Character/locale change, same object template, independent localized text.
lang="enUS"
open(21581,"Almanac",{"An English edition."})
close()
assert(cash()==1 and #B.Rows()==1 and B.Rows()[1].edition.title=="Almanac")
lang="ruRU"; assert(B.Rows()[1].edition.pages[2]=="Глава 2")

for _,guid in ipairs({"Item-1-ABC","Player-1-X","Creature-0-1-2-3-21581-01",""}) do
    open(guid,"Альманах",{"Не книга мира"},"Parchment"); close()
end
open(25329,"Памятная доска",{"Герой"},"Parchment"); close()
open(800003,"Надпись",{"Камень"},"Marble"); close()
open(800003,"Письмо",{"Письмо"},"Parchment","Игрок"); close()
assert(cash()==1)
open(800001,"Дневник",{"Начало","Конец"})
MockDispatchEvent("ITEM_TEXT_READY") -- two notifications describe one current page
ItemTextNextPage() -- the reader turned it themselves: the archive must not turn it back
MockDispatchEvent("ITEM_TEXT_READY"); MockTick(.02)
assert(page==2 and cash()==2); close()
open(800002,"Дневник",{"Начало","Конец"}); close()
assert(cash()==2 and #B.Rows()==2)
open(800003,"Дневник",{"Записи другого автора"}); close()
assert(cash()==3 and #B.Rows()==3)
open(800004,"Путевые заметки",{"Дорога","Озеро","Лес"}); turn(); close()
local before=moves
open("Item-1-B","Предмет",{"1","2"}); MockTick(.02); close()
assert(moves==before and cash()==4)
open(800004,"Путевые заметки",{"Дорога","Озеро","Лес"}); turn(); turn(); turn(); turn(); close()
assert(cash()==4 and page==1)
available=false; open(800005,"Поэма",{"Глава первая"}); close()
assert(cash()==4)
available=true; MockDispatchEvent("PLAYER_ENTERING_WORLD")
assert(cash()==5 and #B.Rows()==5)
-- An archive alias is raw display data. Editing or even deleting the entire
-- archive cannot create a second ticket for a book or one of its proven copies.
RiftWatchBooksDB.objects[800001]="object-8888"
reloadCollection()
open(800001,"Дневник",{"Начало","Конец"}); close()
assert(cash()==5 and RiftWatchBooksDB.objects[800001]=="object-800001")
local stored=RiftWatchBooksDB
RiftWatchBooksDB=nil
reloadCollection()
open(800002,"Дневник",{"Начало","Конец"}); close()
assert(cash()==5 and RiftWatchBooksDB.objects[800002]=="object-800001")
RiftWatchBooksDB=stored
dofile("RiftWatch/Books.lua"); dofile("RiftWatch/BooksUI.lua")
B=RiftWatch.Books
assert(RiftWatchBooksDB==stored and #B.Rows()==5)
B.Toggle(UIParent)
assert(RiftWatchBooksWindow:GetFrameLevel()>UIParent:GetFrameLevel()+68)
assert(RiftWatchBooksWindow:IsShown() and visibleText("Альманах") and visibleText("Страница 1 / 3"))
assert(visibleText("Первая & вторая\n"))
local nextBtn
for _,f in ipairs(Frames) do
    if f.parent==RiftWatchBooksWindow and f.label and f.label.text==">" and f:IsEnabled() then nextBtn=f end
end
assert(nextBtn); nextBtn:Click()
assert(visibleText("Глава 2") and visibleText("Страница 2 / 3"))
B.Hide(); assert(not RiftWatchBooksWindow:IsShown())
-- Two actual Forever objects share the reader with signs, in opposite directions:
-- a Zephras Isle lore volume uses Silver; a memorial and quest note use parchment.
open(658838,"История Эльдре-Таласа",{"Первая часть"},"Silver"); close()
assert(cash()==6)
open(617704,"Окровавленная записка",{"Послание"},"Parchment"); close()
open(570207,"Верховный маг Кадгар",{"Памятная надпись"},"Parchment"); close()
assert(cash()==6)
print("Static world book archive, reward, page capture and reader tests passed.")
