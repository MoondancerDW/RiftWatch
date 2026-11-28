-- Headless frame tree. Capture UI properties and callbacks for Lua 5.1 tests.
-- All combat and mission logic comes from the files in the actual TOC.
local methods = {}
Frames, SlashCmdList, UISpecialFrames = {}, {}, {}
tinsert = table.insert
local function object(kind, name, parent, layer, sub)
    local o = setmetatable({kind=kind, name=name, parent=parent, layer=layer, sub=sub or 0,
        w=0, h=0, scripts={}, shown=true, enabled=true}, {__index=methods})
    Frames[#Frames+1] = o
    o.index = #Frames
    if name then _G[name] = o end
    return o
end
function CreateFrame(kind, name, parent) return object(kind,name,parent) end
function methods:CreateTexture(name,layer,_,sub) return object("Texture",name,self,layer,sub) end
function methods:CreateFontString(name,layer) return object("Text",name,self,layer) end
function methods:SetSize(w,h) self.w,self.h=w,h end
function methods:SetWidth(w) self.w=w end
function methods:SetHeight(h) self.h=h end
function methods:GetWidth()
    if self.fillTarget then return self.fillTarget:GetWidth()*self.fillTarget:GetEffectiveScale()/self:GetEffectiveScale() end
    return self.w
end
function methods:GetHeight()
    if self.fillTarget then return self.fillTarget:GetHeight()*self.fillTarget:GetEffectiveScale()/self:GetEffectiveScale() end
    return self.h
end
function methods:GetFont() return "WoW-Test-Font", self.font or 12 end
function methods:SetFont(_,size) self.font=size end
function methods:SetText(text) self.text=text end
function methods:GetText() return self.text or "" end
function methods:GetStringHeight()
    local size=self.font or 12
    local columns=math.max(1,math.floor(self:GetWidth()/(size*0.56)))
    local lines=0
    for paragraph in (self:GetText().."\n"):gmatch("(.-)\n") do
        lines=lines+1
        local used=0
        for word in paragraph:gmatch("%S+") do
            local _,letters=word:gsub("[^\128-\191]","")
            if self.wrap~=false and used>0 and used+1+letters>columns then
                lines,used=lines+1,0
            end
            used=used+letters+(used>0 and 1 or 0)
        end
    end
    return lines*(size+2)
end
function methods:SetTextColor(...) self.color={...} end
function methods:SetWordWrap(enabled) self.wrap=enabled end
function methods:SetJustifyH(h) self.align=h end
function methods:SetJustifyV(v) self.valign=v end
function methods:SetColorTexture(...) self.rgba={...} end
function methods:SetTexture(path) self.texture=path end
function methods:SetTexCoord(...) self.uv={...} end
function methods:SetVertexColor(...) self.vertex={...} end
function methods:SetAlpha(a) self.alpha=a end
function methods:SetAllPoints(other) self.fillTarget=other or self.parent end
function methods:SetPoint(anchor,other,relative,x,y)
    self.anchor={anchor,other,relative,x,y}
end
function methods:ClearAllPoints() self.anchor=nil end
function methods:SetScale(scale) self.scale=scale end
function methods:GetEffectiveScale()
    return (self.scale or 1)*(self.parent and self.parent:GetEffectiveScale() or 1)
end
local function pivot(point,w,h)
    return point:find("LEFT") and 0 or (point:find("RIGHT") and w or w/2),
           point:find("BOTTOM") and 0 or (point:find("TOP") and h or h/2)
end
-- WoW exposes a frame's edges in its own scaled UI units. Physical cursor
-- coordinates use display pixels, including the scale of every ancestor.
local function physicalRect(f)
    if f.fillTarget then return physicalRect(f.fillTarget) end
    local scale = f:GetEffectiveScale()
    local w,h = f.w*scale, f.h*scale
    if not f.parent then return 0,0,w,h end
    local a = f.anchor or {"CENTER"}
    local point = a[1]
    local x,y,rw,rh = physicalRect(a[2] or f.parent)
    local rx,ry = pivot(a[3] or point,rw,rh)
    local ox,oy = pivot(point,w,h)
    return x+rx-ox+(a[4] or 0)*scale, y+ry-oy+(a[5] or 0)*scale, w,h
end
function methods:GetLeft() return physicalRect(self)/self:GetEffectiveScale() end
function methods:GetTop()
    local _,bottom,_,h=physicalRect(self)
    return (bottom+h)/self:GetEffectiveScale()
end

local cursorX,cursorY,hovered=0,0,nil
function GetCursorPosition() return cursorX,cursorY end
function methods:IsMouseOver()
    local x,y,w,h=physicalRect(self)
    return cursorX>=x and cursorX<x+w and cursorY>=y and cursorY<y+h
end
-- x/y are relative to the frame's top-left. Setting dispatch=false models
-- a cursor position change between two UI frames, immediately before click.
function MockCursorAt(frame,x,y,dispatch)
    local left,bottom,_,h=physicalRect(frame)
    local scale=frame:GetEffectiveScale()
    cursorX,cursorY=left+x*scale,bottom+h-y*scale
    if dispatch==false then return end
    local target=type(dispatch)=="table" and dispatch or frame
    local nextHover=target:IsMouseOver() and target or nil
    if hovered~=nextHover then
        if hovered and hovered.scripts.OnLeave then hovered.scripts.OnLeave(hovered) end
        hovered=nextHover
        if hovered and hovered.scripts.OnEnter then hovered.scripts.OnEnter(hovered) end
    end
    if hovered and hovered.scripts.OnUpdate then hovered.scripts.OnUpdate(hovered,1/30) end
end

function MockResetPointer()
    if hovered and hovered.scripts.OnLeave then hovered.scripts.OnLeave(hovered) end
    hovered=nil
end

function MockBounds(frame, origin)
    local ox,oy,_,oh = physicalRect(origin)
    local x,y,w,h = physicalRect(frame)
    local scale = origin:GetEffectiveScale()
    return (x-ox)/scale, (oy+oh-y-h)/scale, w/scale, h/scale
end
local function visible(frame)
    return frame.shown and (not frame.parent or visible(frame.parent))
end
function MockTick(elapsed)
    for _, frame in ipairs(Frames) do
        if frame.scripts.OnUpdate and visible(frame) then
            frame.scripts.OnUpdate(frame,elapsed)
        end
    end
end
function methods:GetFrameLevel() return self.level or (self.parent and self.parent:GetFrameLevel()+1) or 1 end
function methods:SetFrameLevel(l) self.level=l end
function methods:SetScript(name,f) self.scripts[name]=f end
function methods:RegisterEvent(event)
    self.events=self.events or {}
    self.events[event]=true
    self.event=event
end
function methods:UnregisterEvent(event)
    if not self.events then return end
    self.events[event]=nil
    if self.event==event then self.event=next(self.events) end
end
function methods:Enable() self.enabled=true end
function methods:Disable() self.enabled=false end
function methods:IsEnabled() return self.enabled end
function methods:IsShown() return self.shown end
function methods:Show()
    if not self.shown then self.shown=true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
end
function methods:Hide()
    if self.shown then self.shown=false; if self.scripts.OnHide then self.scripts.OnHide(self) end end
end
function methods:Click(which)
    assert(self.enabled and self.scripts.OnClick, "inactive button")
    self.scripts.OnClick(self,which or "LeftButton")
end
function methods:AddLine(...) self.lines=self.lines or {}; self.lines[#self.lines+1]={...} end
function methods:ClearLines() self.lines={} end
function methods:SetFocus() self.focus=true end
function methods:ClearFocus() self.focus=false end
function methods:HasFocus() return self.focus end
function methods:EnableMouse(value) self.mouseEnabled=value end
function methods:SetClipsChildren(value) self.clipsChildren=value end
function methods:EnableMouseWheel(value) self.mouseWheel=value end
function methods:SetMotionScriptsWhileDisabled(value) self.motionWhileDisabled=value end
function methods:SetOwner(owner,anchor) self.owner,self.ownerAnchor=owner,anchor end
function methods:IsOwned(owner) return self.owner==owner end
function methods:RegisterForClicks(...) self.registeredClicks={...} end
for _, k in ipairs({"SetSnapToPixelGrid","SetTexelSnappingBias","SetFrameStrata",
    "SetMovable","SetClampedToScreen","RegisterForDrag","StartMoving","StopMovingOrSizing",
    "SetAutoFocus","SetNumeric","SetMaxLetters","SetFontObject","SetMultiLine","SetTextInsets","HighlightText",
    "SetMouseClickEnabled","SetMouseMotionEnabled","SetPropagateKeyboardInput","EnableKeyboard"}) do
    methods[k]=function() end
end
CreateFrame("Frame","UIParent"):SetSize(1280,900)
CreateFrame("Frame","GameTooltip")
DEFAULT_CHAT_FRAME={AddMessage=function() end}
function time() return 1000000 end
function MockDispatchEvent(event,...)
    for _, f in ipairs(Frames) do
        if f.events and f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f,event,...) end
    end
end
function AddonLoaded() MockDispatchEvent("ADDON_LOADED","RiftWatch") end
