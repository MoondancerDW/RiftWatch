local R=RiftWatch

local skinStyles={"standard","winter","obsidian"}

local function buildLooks(panel,ui)
    local c,workshop=ui.colors,R.Workshop
    local rect,inscribe,put,button,style=ui.rect,ui.inscribe,ui.put,ui.button,ui.style
    local page=CreateFrame("Frame",nil,panel)
    page:SetSize(772,342)
    page:SetPoint("TOPLEFT",panel,"TOPLEFT",1,-76)
    page:SetFrameLevel(panel:GetFrameLevel()+6)
    page:EnableMouse(true)
    rect(page,0,0,772,342,c.panel)
    put(inscribe(page,20,3,200,25,15,c.brass),"Боевые машины")
    local heading=inscribe(page,244,3,472,25,17,c.paper)
    local progress=inscribe(page,244,304,495,30,13,c.brass)
    rect(page,244,235,504,1,c.seam,"ARTWORK")
    local sourceLines={}
    for i=1,2 do sourceLines[i]=inscribe(page,244,240+(i-1)*25,505,25,12,c.muted) end
    local choices,cards={},{}
    local machineGuide=inscribe(page,20,303,208,34,11,c.muted)
    put(machineGuide,"Облик появится на машине в следующем бою.")
    local statusOutput=inscribe(page,244,282,500,18,11,c.ember)

    for i,kind in ipairs(ui.kinds) do
        local choice=button(page,19,32+(i-1)*44,210,39,"",function()
            page.kind=kind
            put(statusOutput,"")
            page.Update()
        end)
        choice.icon=R.Iso.Icon(choice,4,0,37,37,kind)
        choice.name=inscribe(choice,46,0,158,39,13,c.paper)
        put(choice.name,R.Names[kind])
        choices[kind]=choice
    end
    for i,skin in ipairs(skinStyles) do
        local card=button(page,244+(i-1)*171,32,162,183,"",function()
            local ok,reason=workshop.SetSkin(page.kind,skin)
            put(statusOutput,ok and "" or reason)
            page.Update()
        end)
        card.icon=R.Iso.Icon(card,19,7,124,124,ui.kinds[1],skin)
        card.name=inscribe(card,3,133,156,22,14,c.paper,"CENTER")
        card.status=inscribe(card,3,155,156,19,11,c.muted,"CENTER")
        put(card.name,workshop.SkinNames[skin])
        cards[skin]=card
    end
    function page.Update()
        local kind=page.kind
        local name=R.Names[kind]
        local unlocked=workshop.IsUnlocked(kind)
        local equipped=workshop.EquippedSkin(kind) or "standard"
        put(heading,name..(unlocked and "" or "  ·  машина закрыта"))
        for id,choice in pairs(choices) do
            style(choice,true,id==kind)
            put(choice.name,R.Names[id],id==kind and c.mint or c.paper)
            R.Iso.SetMachinePreview(choice.icon,id,workshop.EquippedSkin(id))
        end
        for skin,card in pairs(cards) do
            local earned=workshop.HasSkin(kind,skin)
            style(card,earned and unlocked,equipped==skin and unlocked)
            R.Iso.SetMachinePreview(card.icon,kind,skin)
            card.icon:SetAlpha(earned and 1 or 0.75)
            local state=earned and (unlocked and (equipped==skin and "Установлен" or "Выбрать") or "Открыт") or "Закрыт"
            put(card.status,state,earned and (equipped==skin and unlocked and c.mint or c.paper) or c.muted)
        end
        for i,skin in ipairs({"winter","obsidian"}) do
            local source=workshop.SkinSource(kind,skin)
            local title=workshop.SkinNames[skin]
            local requirement=source=="all" and "героик со всеми задачами на каждой карте"
                or ("героик со всеми задачами · «"..R.ScenarioById[source].name.."»")
            put(sourceLines[i],title.." — "..requirement,
                workshop.HasSkin(kind,skin) and c.mint or c.muted)
        end
        local count,total=workshop.SkinProgress()
        put(progress,("Героик со всеми задачами  %d / %d карт"):format(count,total),count==total and c.mint or c.brass)
    end
    function page.Open(kind)
        page.kind=kind
        put(statusOutput,"")
        page.Update()
        page:Show()
    end
    page:Hide()
    return page
end

function R.BuildWorkshopDialog(scrim, ui)
    local U,c = ui.U,ui.colors
    local W,H = 774,466
    local panel=CreateFrame("Frame","RiftWatchWorkshop",scrim)
    U.workshop=panel
    panel:SetSize(W,H)
    panel:SetPoint("CENTER",scrim,"CENTER")
    panel:EnableMouse(true)
    local rect,inscribe,put,button=ui.rect,ui.inscribe,ui.put,ui.button
    local style,toggle=ui.style,ui.toggle
    rect(panel,0,0,W,H,c.seam)
    rect(panel,1,1,W-2,H-2,c.panel,"BORDER")
    rect(panel,1,1,W-2,3,c.brass,"ARTWORK")
    local title=inscribe(panel,20,14,500,35,25,c.paper)
    local subtitle=inscribe(panel,20,49,730,26,13,c.muted)
    local looks=buildLooks(panel,ui)
    local selectPage
    local tab=button(panel,624,16,126,31,"Облики",function()
        selectPage(not looks:IsShown())
    end)
    put(inscribe(panel,22,78,418,23,15,c.brass),"Места в отряде")
    put(inscribe(panel,456,78,284,23,15,c.brass),"Боевые машины")
    local active=1
    local slots,choices,vials={}, {}, {}
    local message=inscribe(panel,22,407,570,25,12,c.ember)
    for i=1,3 do
        local y=111+(i-1)*72
        local frame=CreateFrame("Frame",nil,panel)
        frame:SetSize(419,65)
        frame:SetPoint("TOPLEFT",panel,"TOPLEFT",21,-y)
        local entry=button(frame,0,0,419,65,"",function()
            active=i; put(message,""); panel.Update()
        end)
        local slot={entry=entry, portraits={}}
        put(inscribe(entry,10,5,21,24,16,c.brass), tostring(i))
        for _,id in ipairs(ui.kinds) do
            local icon=R.Iso.Icon(entry,35,3,65,57,id)
            icon:Hide()
            slot.portraits[id]=icon
        end
        slot.name=inscribe(entry,108,8,198,23,15,c.paper)
        slot.detail=inscribe(entry,108,30,198,29,12,c.muted)
        local charge=button(frame,312,17,96,31,"Заряд",function()
            local ok,reason=R.Workshop.ToggleCharge(i)
            put(message,ok and "" or reason,c.ember)
            panel.Update()
        end)
        ui.addTip(charge,"Заряд кристалла",function()
            local team=R.Workshop.Team()
            return ui.charged[team[i]]
        end)
        slot.charge=charge
        slots[i]=slot
    end

    for i,id in ipairs(ui.kinds) do
        local pick=button(panel,454,111+(i-1)*39,297,33,"",function()
            local ok, why=R.Workshop.SetMachine(active,id)
            put(message,ok and "" or why,c.ember)
            panel.Update()
        end)
        if pick.SetMotionScriptsWhileDisabled then pick:SetMotionScriptsWhileDisabled(true) end
        pick.icon=R.Iso.Icon(pick,4,0,44,32,id)
        pick.name=inscribe(pick,53,0,166,33,13,c.paper)
        pick.marker=inscribe(pick,223,0,67,33,11,c.dim,"RIGHT")
        ui.addTip(pick,R.Names[id],function()
            if R.Workshop.IsUnlocked(id) then return ui.attacks[id] end
            local spec=R.Workshop.GetTrial(ui.trialForKind[id])
            return "Откроется после испытания на карте «"..R.ScenarioById[spec.scenarioId].name.."»."
        end)
        choices[id]=pick
    end

    rect(panel,21,333,419,67,c.ink,"ARTWORK")
    local supply=inscribe(panel,33,337,278,24,14,c.paper)
    local stock=inscribe(panel,33,366,262,23,12,c.muted)
    for item=1,3 do
        local row={}
        for charge=1,3 do
            row[charge]=rect(panel,309+(item-1)*45+(charge-1)*10,353,7,17,c.seam,"ARTWORK")
        end
        vials[item]=row
    end
    rect(panel,454,349,297,50,c.ink,"ARTWORK")
    local note=inscribe(panel,464,354,277,40,12,c.muted)
    note:SetJustifyV("TOP")
    rect(panel,21,427,730,1,c.seam,"ARTWORK")
    button(panel,599,419,150,30,"Готово",function()
        if panel.fromPicker then
            panel:Hide()
            U.picker:Show()
        elseif not R.state and ui.returnToPicker then ui.returnToPicker()
        else ui.hide() end
        ui.redraw()
    end)

    selectPage=function(show,kind)
        GameTooltip:Hide()
        if show then looks.Open(kind or R.Workshop.Team()[active])
        else looks:Hide(); panel.Update() end
        put(title,show and "Облики машин" or "Настройка отряда")
        put(subtitle,show and "Победите в героическом бою и выполните основное и все дополнительные задания карты."
            or "Состав и заряды вступят в силу на следующей карте. Заряды спишутся при начале боя.")
        put(tab.caption,show and "Снаряжение" or "Облики")
        style(tab,true,show)
    end

    function panel.Update()
        local team=R.Workshop.Team()
        local current=R.Workshop.Supply()
        local used,index=0,{}
        for i,id in ipairs(team) do
            index[id]=i
            if current.slots[i] then used=used+1 end
        end
        put(supply,"Кристаллы  "..current.items.." / "..current.maxItems,current.items>0 and c.blue or c.muted)
        local description=current.items>0 and "Первый кристалл: "..current.activeCharges.."  |  Выбрано: "..used
            or "Кристаллы можно найти на поле боя."
        put(stock,description)
        for i, marks in ipairs(vials) do
            local item=current.rows[i]
            for j,mark in ipairs(marks) do
                local color=item and item.charges>=j and (i==1 and c.blue or c.mint) or c.seam
                mark:SetColorTexture(color[1],color[2],color[3],1)
            end
        end
        for i,id in ipairs(team) do
            local slot=slots[i]
            style(slot.entry,true,i==active)
            put(slot.name,R.Names[id],i==active and c.mint or c.paper)
            put(slot.detail,current.slots[i] and "Усиление подготовлено" or "Обычное орудие",
                current.slots[i] and c.blue or c.muted)
            for key,icon in pairs(slot.portraits) do toggle(icon,key==id) end
            R.Iso.SetMachineIcon(slot.portraits[id],id,R.Workshop.EquippedSkin(id))
            put(slot.charge.caption,current.slots[i] and "Снять заряд" or "+1 заряд")
            style(slot.charge,current.slots[i] or current.activeCharges>used,current.slots[i])
        end
        for _,id in ipairs(ui.kinds) do
            local b=choices[id]
            local unlocked=R.Workshop.IsUnlocked(id)
            style(b,unlocked,team[active]==id)
            put(b.name,R.Names[id],unlocked and c.paper or c.dim)
            R.Iso.SetMachineIcon(b.icon,id,R.Workshop.EquippedSkin(id))
            local marker=index[id] and ("Слот "..index[id]) or (not unlocked and "Закрыта" or "")
            put(b.marker,marker,team[active]==id and c.mint or c.dim)
        end
        put(note,current.slots[active] and ui.charged[team[active]] or ui.attacks[team[active]])
    end

    function panel.Open(showLooks,kind)
        if U.playing then return end
        panel.fromPicker=U.scrim:IsShown() and U.picker:IsShown()
        R.Iso.Release()
        GameTooltip:Hide()
        U.input:ClearFocus()
        U.picker:Hide()
        U.leadersPage:Hide()
        U.general:Hide()
        U.scrim:Show()
        panel:Show()
        active=1
        put(message,"")
        selectPage(showLooks,kind)
    end

    panel:Hide()
end
