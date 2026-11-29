local R = RiftWatch
local Books = {}
R.Books = Books

-- Positive values identify the shared first page of known Classic book templates.
-- Zero marks known headstones, inscriptions and exhibit signs. New Forever books
-- are recognized through the active GameObject reader, independently of spawn GUID.
-- Source: cmangos/classic-db gameobject_template, ClassicDB_1_12_1_z2815.
local classic = {
    [37]=0,[1726]=0,[2082]=0,[17188]=0,[17189]=0,[19025]=0,[21004]=0,
    [21581]=627,[21582]=633,[21583]=637,[24777]=0,[25329]=0,[25330]=0,[25331]=0,
    [25332]=0,[25333]=0,[123463]=1011,[124374]=0,[164820]=0,[164821]=0,[164822]=0,
    [164823]=0,[164824]=0,[164825]=0,[174746]=0,[175658]=0,[175659]=0,[175679]=0,
    [175680]=0,[175681]=0,[175682]=0,[175683]=0,[175684]=0,[175685]=0,[175686]=0,
    [175687]=0,[175688]=0,[175689]=0,[175724]=1773,[175725]=1787,[175726]=1795,[175727]=1803,
    [175729]=1828,[175730]=1836,[175731]=1844,[175732]=1849,[175733]=1854,[175734]=1865,[175735]=1876,
    [175736]=1892,[175737]=1898,[175738]=1906,[175739]=1914,[175740]=1932,[175741]=1942,[175742]=1951,
    [175745]=1959,[175746]=1976,[175747]=1992,[175748]=2002,[175749]=2012,[175750]=2018,[175751]=2022,
    [175752]=2030,[175753]=2039,[175754]=2044,[175756]=2064,[175757]=2068,[175758]=2072,[175759]=2083,
    [175760]=2093,[175761]=2097,[175762]=2101,[175763]=2104,[175771]=0,[175772]=0,[175773]=0,
    [175774]=0,[175775]=0,[175776]=0,[175777]=0,[175778]=0,[175779]=0,[175780]=0,
    [175781]=0,[175854]=2191,[175855]=2198,[175856]=2203,[175933]=0,[177199]=0,[177200]=0,
    [177201]=0,[177202]=0,[177204]=2298,[177205]=2305,[177207]=2295,[177208]=2301,[177209]=2308,
    [177222]=0,[179706]=2654,[179707]=2661,[179735]=2676,[179741]=0,[179909]=0,[180367]=0,
    [180516]=0,[181062]=0,[181475]=0,[181573]=0,[181895]=2925,[182203]=2945,
}

-- On Zephras Isle some lore volumes use the Silver renderer. These world
-- template IDs distinguish them from genuine plaques using the same material.
-- Forever Guide object catalogue and Lorekeeper's Forever reader captures.
local foreverLore={
    [658836]=true,[658837]=true,[658838]=true,[658839]=true,[658840]=true,[658841]=true,
    [671478]=true,[671479]=true,
    [570207]=false,[617704]=false,[696295]=false,[696296]=false,[696297]=false,[696298]=false,
    [696299]=false,[696392]=false,[696503]=false,[696504]=false,[696505]=false,
}

local frame=CreateFrame("Frame")
local session, driving
local pending={}

local function db()
    if RiftWatchBooksDB==nil then RiftWatchBooksDB={version=1,books={},objects={}} end
    local saved=RiftWatchBooksDB
    if type(saved)=="table" and saved.version==1 and type(saved.books)=="table" and type(saved.objects)=="table" then return saved end
end

local function accessible(v)
    return not issecretvalue or not issecretvalue(v)
end

local function source()
    local guid=UnitGUID and UnitGUID("npc")
    if accessible(guid) and type(guid)=="string" then
        local id=guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
        return tonumber(id),guid
    end
end

local function locale() return GetLocale and GetLocale() or "enUS" end

local function register(s,title,text)
    local saved=db()
    if not saved then return end
    local lang=locale()
    local natural=classic[s.id] and ("page-"..classic[s.id]) or ("object-"..s.id)
    local ok,canonical=R.Collection.GrantWorldBook(natural,title,text,lang)
    if not ok then pending[natural]={title=title,text=text,locale=lang} end
    local key=ok and canonical or saved.objects[s.id] or natural
    if type(key)~="string" then key=natural end
    saved.objects[s.id]=key
    local book=saved.books[key]
    if not book then book={editions={}}; saved.books[key]=book end
    if type(book)~="table" or type(book.editions)~="table" then return end
    local version=book.editions[lang]
    if not version then version={title=title,pages={}}; book.editions[lang]=version end
    if type(version)~="table" or type(version.pages)~="table" then return end
    version.title=title
    s.key,s.edition=key,version
end

function Books.Rows()
    local saved=db()
    local rows={}
    if not saved then return rows end
    for key,book in pairs(saved.books) do
        local editions=type(book)=="table" and book.editions
        if type(editions)=="table" then
            local edition=editions[locale()] or editions.enUS or editions[next(editions)]
            if type(edition)=="table" and type(edition.title)=="string" and type(edition.pages)=="table" then
                rows[#rows+1]={key=key,edition=edition}
            end
        end
    end
    table.sort(rows,function(a,b)
        if a.edition.title==b.edition.title then return a.key<b.key end
        return a.edition.title<b.edition.title
    end)
    return rows
end

local function stop()
    if session then session.scan=nil end
    frame:SetScript("OnUpdate",nil)
end

local function pageNumber()
    local page=ItemTextGetPage and ItemTextGetPage()
    if accessible(page) and type(page)=="number" and page>=0 then return math.max(1,page) end
end

local function request(s,from,step)
    frame:SetScript("OnUpdate",function(self)
        self:SetScript("OnUpdate",nil)
        local id,guid=source()
        if session~=s or not s.scan or (guid and (id~=s.id or guid~=s.guid)) or pageNumber()~=from then return end
        s.expected=from+step
        local turn=step>0 and ItemTextNextPage or ItemTextPrevPage
        if turn then
            driving=true
            local ok=pcall(turn)
            driving=nil
            if not ok then stop() end
        end
    end)
end

local function ready()
    local s=session
    if not s then return end
    local id,guid=source()
    -- Some reader surfaces release the interaction unit after BEGIN. Only reuse
    -- the GUID captured for this still-open session; any new non-book GUID wins.
    if not guid then id,guid=s.id,s.guid end
    if not id or (s.guid and s.guid~=guid) or classic[id]==0 or foreverLore[id]==false then stop(); return end
    s.id,s.guid=id,guid
    local creator=ItemTextGetCreator and ItemTextGetCreator()
    if not accessible(creator) or (creator and creator~="") then stop(); return end
    local material=ItemTextGetMaterial and ItemTextGetMaterial()
    if not accessible(material) then stop(); return end
    if not classic[id] and not foreverLore[id] and (material=="Stone" or material=="Bronze" or material=="Marble" or material=="Silver") then stop(); return end
    local title=ItemTextGetItem and ItemTextGetItem()
    local text=ItemTextGetText and ItemTextGetText()
    local page=pageNumber()
    if not accessible(title) or not accessible(text) or type(title)~="string" or title==""
        or type(text)~="string" or text=="" or not page then return end
    if not s.edition then
        if page~=1 then return end
        register(s,title,text)
        if not s.edition then return end
        s.scan=not s.edition.complete and not s.interrupted and "forward" or nil
    end
    local edition=s.edition
    if title~=edition.title then stop(); return end
    local nextPage=ItemTextHasNextPage and ItemTextHasNextPage()
    edition.pages[page]=text
    if not nextPage then edition.last=page end
    if edition.last then
        edition.complete=true
        for i=1,edition.last do
            if not edition.pages[i] then edition.complete=nil; break end
        end
    end
    if Books.Changed then Books.Changed() end
    if not s.scan then return end
    if s.expected and page~=s.expected then return end
    s.expected=nil
    if s.scan=="forward" and nextPage then request(s,page,1)
    elseif page>1 then s.scan="back"; request(s,page,-1)
    else stop() end
end

-- Read through the native page API and return to page one. A user or another
-- reader navigating the same book always takes priority over the archive.
if hooksecurefunc then
    local function externalTurn()
        if session and not driving then session.interrupted=true; stop() end
    end
    if type(ItemTextNextPage)=="function" then hooksecurefunc("ItemTextNextPage",externalTurn) end
    if type(ItemTextPrevPage)=="function" then hooksecurefunc("ItemTextPrevPage",externalTurn) end
end

for _,event in ipairs({"ITEM_TEXT_BEGIN","ITEM_TEXT_READY","ITEM_TEXT_CLOSED","PLAYER_ENTERING_WORLD","PLAYER_LOGIN"}) do
    frame:RegisterEvent(event)
end
frame:SetScript("OnEvent",function(_,event)
    if event=="ITEM_TEXT_BEGIN" then
        stop()
        local id,guid=source()
        session={id=id,guid=guid}
    elseif event=="ITEM_TEXT_READY" then ready()
    elseif event=="ITEM_TEXT_CLOSED" then stop(); session=nil
    else
        for key,read in pairs(pending) do
            if R.Collection.GrantWorldBook(key,read.title,read.text,read.locale) then pending[key]=nil end
        end
    end
end)
