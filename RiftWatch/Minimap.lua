local function install()
    if not Minimap or RiftWatchMinimapButton then return end
    local button=CreateFrame("Button","RiftWatchMinimapButton",Minimap)
    button:SetSize(32,32)
    button:SetFrameLevel(Minimap:GetFrameLevel()+8)
    button:RegisterForClicks("LeftButtonUp")

    local angle=tonumber(RiftWatchMinimapAngle)
    if not angle or angle~=angle or math.abs(angle)==math.huge then angle=317 end
    angle=angle%360
    local function position()
        local radius=math.min(Minimap:GetWidth(),Minimap:GetHeight())/2+2
        local radians=math.rad(angle)
        button:ClearAllPoints()
        button:SetPoint("CENTER",Minimap,"CENTER",radius*math.cos(radians),radius*math.sin(radians))
    end
    position()
    -- This follows layouts that resize the minimap after login.
    local rim=CreateFrame("Frame",nil,Minimap)
    rim:SetAllPoints(Minimap)
    rim:SetScript("OnSizeChanged",position)

    local back=button:CreateTexture(nil,"BACKGROUND")
    back:SetPoint("CENTER"); back:SetSize(28,28)
    back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon=button:CreateTexture(nil,"ARTWORK")
    icon:SetPoint("CENTER"); icon:SetSize(25,25)
    icon:SetTexture("Interface\\AddOns\\RiftWatch\\Art\\Field","CLAMP","CLAMP","NEAREST")
    icon:SetTexCoord(224/256,1,32/128,64/128)
    if button.CreateMaskTexture then
        local mask=button:CreateMaskTexture()
        mask:SetAllPoints(icon)
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
        icon:AddMaskTexture(mask)
    end
    local ring=button:CreateTexture(nil,"OVERLAY")
    ring:SetSize(54,54); ring:SetPoint("TOPLEFT")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    local function clearHover()
        ring:SetVertexColor(1,1,1)
        if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    end

    local startX,startY,dragged
    local function pointer()
        local x,y=GetCursorPosition()
        local scale=Minimap:GetEffectiveScale()
        return x/scale,y/scale
    end
    local function move()
        local x,y=pointer()
        local dx,dy=x-startX,y-startY
        if not dragged and dx*dx+dy*dy<16 then return end
        dragged=true
        clearHover()
        local left,top=Minimap:GetLeft(),Minimap:GetTop()
        if not left or not top then return end
        dx=x-left-Minimap:GetWidth()/2
        dy=y-top+Minimap:GetHeight()/2
        if dx*dx+dy*dy<1 then return end
        angle=math.deg(math.atan2(dy,dx))%360
        RiftWatchMinimapAngle=angle
        position()
    end
    local function release()
        if startX then move() end
        startX,startY=nil,nil
        button:SetScript("OnUpdate",nil)
    end
    button:SetScript("OnMouseDown",function(self,which)
        if which~="LeftButton" then return end
        startX,startY=pointer()
        dragged=false
        self:SetScript("OnUpdate",function()
            if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then release()
            else move() end
        end)
    end)
    button:SetScript("OnMouseUp",function(_,which)
        if which=="LeftButton" then release() end
    end)
    button:SetScript("OnClick",function(_,which)
        if which and which~="LeftButton" then return end
        release()
        if dragged then dragged=false; return end
        SlashCmdList.RIFTWATCH("")
    end)
    button:SetScript("OnHide",function()
        startX,startY=nil,nil
        button:SetScript("OnUpdate",nil)
        clearHover()
    end)
    button:SetScript("OnEnter",function(self)
        if startX then return end
        -- Both textured layers stay visible when the pointer crosses the emblem.
        -- Anchor toward the screen interior even on a relocated or scaled minimap.
        ring:SetVertexColor(1,0.93,0.68)
        local left=(self:GetLeft() or 0) + self:GetWidth()/2
        local midpoint=(UIParent:GetLeft() or 0) + UIParent:GetWidth()/2
        local atLeft=left*self:GetEffectiveScale() < midpoint*UIParent:GetEffectiveScale()
        GameTooltip:SetOwner(self,atLeft and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("Дозор Разлома",1,0.85,0.48)
        GameTooltip:AddLine("Щелчок: открыть или закрыть игру.",1,1,1)
        GameTooltip:AddLine("Перетащите значок вдоль обода.",0.72,0.78,0.73)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave",clearHover)
end

local loader=CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent",function(self)
    install()
    self:UnregisterEvent("PLAYER_LOGIN")
end)
if IsLoggedIn and IsLoggedIn() then install() end
