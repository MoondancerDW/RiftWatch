local Books=RiftWatch.Books
local win,buttons,heading,section,pageText,clip,range,progress,prevList,nextList,prevPage,nextPage,up,down
local first,selected,page,offset=1,nil,1,0
local visible=9

local function paint(parent,r,g,b)
    local t=parent:CreateTexture(nil,"BACKGROUND")
    t:SetAllPoints(parent)
    t:SetColorTexture(r,g,b,.99)
end

local function text(parent,x,y,width,height,size)
    local line=parent:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    line:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    line:SetSize(width,height)
    local f=line:GetFont()
    if f then line:SetFont(f,size,"") end
    line:SetJustifyH("LEFT")
    line:SetJustifyV("TOP")
    return line
end

local function button(parent,x,y,w,h,label,callback)
    local b=CreateFrame("Button",nil,parent)
    b:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    b:SetSize(w,h)
    paint(b,.12,.20,.21)
    local glow=b:CreateTexture(nil,"HIGHLIGHT")
    glow:SetAllPoints(b)
    glow:SetColorTexture(.75,.63,.35,.23)
    b.label=text(b,6,0,w-12,h,13)
    b.label:SetJustifyV("MIDDLE")
    b.label:SetText(label)
    b:SetScript("OnClick",callback)
    return b
end

local function enable(b,on) if on then b:Enable() else b:Disable() end end

-- Game text may be HTML. Keep the original in the archive, render a plain
-- reading copy so graphics and hyperlinks cannot obscure or activate in the list.
local function printable(s)
    s=s:gsub("<([^>]+)>",function(tag)
        tag=tag:lower()
        if tag:match("^br[%s/]") or tag=="br" or tag=="/p" or tag:match("^/h%d$") then return "\n" end
        return ""
    end)
    return (s:gsub("&nbsp;"," "):gsub("&lt;","<"):gsub("&gt;",">"):gsub("&quot;",'"')
        :gsub("&apos;","'"):gsub("&amp;","&"):gsub("%$[Bb]","\n"):gsub("|T.-|t","")
        :gsub("|A.-|a",""):gsub("|H.-|h(.-)|h","%1"):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""))
end

local refresh
local function build(parent)
    win=CreateFrame("Frame","RiftWatchBooksWindow",parent)
    win:SetSize(740,450)
    win:SetPoint("CENTER",parent,"CENTER")
    win:SetFrameLevel(parent:GetFrameLevel()+90)
    win:EnableMouse(true)
    paint(win,.045,.076,.083)
    local title=text(win,18,15,460,28,21)
    title:SetTextColor(.9,.72,.45)
    title:SetText("Книги")
    button(win,646,12,78,26,"Закрыть",function() win:Hide() end)
    buttons={}
    for i=1,visible do
        local b=button(win,14,47+(i-1)*39,235,36,"",function(self)
            selected,page,offset=self.key,1,0
            refresh()
        end)
        buttons[i]=b
    end
    local function listStep(n)
        first=first+n
        refresh()
    end
    prevList=button(win,14,410,35,25,"<",function() listStep(-visible) end)
    nextList=button(win,214,410,35,25,">",function() listStep(visible) end)
    range=text(win,52,415,157,20,12)
    range:SetJustifyH("CENTER")
    local function wheelList(_,d) listStep(-d*3) end
    for _,b in ipairs(buttons) do b:EnableMouseWheel(true); b:SetScript("OnMouseWheel",wheelList) end

    heading=text(win,269,47,451,44,17)
    heading:SetTextColor(.94,.79,.54)
    section=text(win,269,92,450,21,12)
    section:SetTextColor(.62,.72,.70)
    clip=CreateFrame("Frame",nil,win)
    clip:SetSize(450,277)
    clip:SetPoint("TOPLEFT",win,"TOPLEFT",269,-119)
    clip:SetClipsChildren(true)
    clip:EnableMouseWheel(true)
    pageText=text(clip,0,0,445,0,15)
    pageText:SetWordWrap(true)
    local function scroll(d)
        offset=offset+d
        refresh()
    end
    clip:SetScript("OnMouseWheel",function(_,d) scroll(-d*52) end)
    local function turn(n)
        page,offset=page+n,0
        refresh()
    end
    prevPage=button(win,269,410,38,25,"<",function() turn(-1) end)
    nextPage=button(win,472,410,38,25,">",function() turn(1) end)
    progress=text(win,311,415,157,20,13)
    progress:SetJustifyH("CENTER")
    up=button(win,565,410,75,25,"Выше",function() scroll(-180) end)
    down=button(win,646,410,75,25,"Ниже",function() scroll(180) end)
    if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1]="RiftWatchBooksWindow" end
end

refresh=function()
    local rows=Books.Rows()
    if #rows==0 then selected=nil end
    first=math.max(1,math.min(first,math.max(1,#rows-visible+1)))
    local edition
    for _,row in ipairs(rows) do if row.key==selected then edition=row.edition; break end end
    if not edition and rows[1] then selected,edition=rows[1].key,rows[1].edition end
    for i,b in ipairs(buttons) do
        local row=rows[first+i-1]
        if row then
            b.key=row.key
            b.label:SetText(row.edition.title)
            if row.key==selected then b.label:SetTextColor(.96,.76,.42) else b.label:SetTextColor(.87,.9,.86) end
            b:Show()
        else b:Hide() end
    end
    range:SetText(#rows>0 and (first.."-"..math.min(first+visible-1,#rows).." / "..#rows) or "0")
    enable(prevList,first>1)
    enable(nextList,first+visible<=#rows)
    heading:SetText(edition and edition.title or "Здесь появятся найденные книги")
    local last=edition and (edition.last or #edition.pages) or 1
    page=math.max(1,math.min(page,last))
    section:SetText(edition and (edition.complete and "" or "Сохранена часть страниц") or "")
    local body=edition and edition.pages[page] or nil
    pageText:SetText(body and printable(body) or (edition and "Откройте книгу в мире ещё раз, чтобы сохранить эту страницу." or "Откройте книгу в мире, чтобы добавить её в библиотеку."))
    pageText:SetHeight(0)
    local height=math.max(1,pageText:GetStringHeight()+4)
    pageText:SetHeight(height)
    local maxOffset=math.max(0,height-clip:GetHeight())
    offset=math.max(0,math.min(offset,maxOffset))
    pageText:ClearAllPoints()
    pageText:SetPoint("TOPLEFT",clip,"TOPLEFT",0,offset)
    progress:SetText(edition and ("Страница "..page.." / "..(edition.last or "?")) or "")
    enable(prevPage,edition and page>1)
    enable(nextPage,edition and page<last)
    enable(up,offset>0)
    enable(down,offset<maxOffset)
end

function Books.Toggle(parent)
    if win and win:IsShown() then win:Hide(); return end
    if not win then build(parent or UIParent) end
    refresh()
    win:Show()
end

function Books.Hide()
    if win then win:Hide() end
end

function Books.Changed()
    if win and win:IsShown() then refresh() end
end
