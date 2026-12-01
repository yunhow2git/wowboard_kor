local addonName, M = ...
local root, app, widgets, hoveredWidget

-- Cropped TGA corners in WoW's UL, LL, UR, LR order. Scene angles are
-- clockwise; combine cropping and quarter-turns in one UV transform.
-- SetTexCoord after Texture:SetRotation would overwrite the rotation.
local tileCoords = {
    [0] = { .125, 0, .125, 1, .875, 0, .875, 1 },
    [1] = { .125, 1, .875, 1, .125, 0, .875, 0 },
    [2] = { .875, 1, .875, 0, .125, 1, .125, 0 },
    [3] = { .875, 0, .125, 0, .875, 1, .125, 1 },
}

local function tileTexture(asset, pixelHeight)
    if asset == "Back" then return "Interface\\AddOns\\" .. addonName .. "\\Media\\Skin\\Back.tga" end
    local size = 32
    while size < pixelHeight and size < 512 do size = size * 2 end
    local level = size < 512 and (size .. "\\") or ""
    return "Interface\\AddOns\\" .. addonName .. "\\Media\\Tiles\\" .. level .. asset .. ".tga"
end
local function rgba(texture, c)
    texture:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
end
local function material(texture,name,tint,clientTexture)
    texture:SetTexture(clientTexture or ("Interface\\AddOns\\"..addonName.."\\Media\\Skin\\"..name..".tga"))
    texture:SetTexCoord(0,1,0,1)
    if tint then texture:SetVertexColor(unpack(tint)) else texture:SetVertexColor(1,1,1,1) end
    texture:Show()
end
local function tileMaterial(f,n)
    local depth=M.Scene.tileDepth(n)
    if not f.depth then f.depth=f:CreateTexture(nil,"BACKGROUND",nil,1) end
    f.shadow:ClearAllPoints(); f.shadow:SetPoint("TOPLEFT",-3,-1)
    f.shadow:SetSize(n.w+9,n.h+depth+9); material(f.shadow,"shadow")
    f.depth:ClearAllPoints(); f.depth:SetPoint("TOPLEFT",0,-depth)
    f.depth:SetSize(n.w,n.h); material(f.depth,"tile-side")
    f.surface:ClearAllPoints(); f.surface:SetAllPoints(); material(f.surface,"tile-face")
end

local function fit()
    local width=M.Scene.viewportWidth(app)
    root:SetSize(width,M.Scene.height)
    root:SetScale(math.min(1, UIParent:GetWidth() * .94 / width,
        UIParent:GetHeight() * .94 / M.Scene.height))
end

local render, refreshDiscardHighlights
local sceneNodes = {}
local waitTooltip, waitWidgets = nil, {}
local textTooltip
local function hideTooltip()
    if textTooltip then textTooltip:Hide() end
    if waitTooltip then waitTooltip:Hide() end
end
local function showWaitTooltip(node)
    local scene=M.Scene.waitTooltipScene(node)
    if not scene then return end
    if not waitTooltip then
        waitTooltip=CreateFrame("Frame", "WowMahjongWaitTooltip", root)
        waitTooltip:SetAllPoints(root); waitTooltip:SetFrameStrata("TOOLTIP")
        waitTooltip:EnableMouse(false)
    end
    -- A bounded pool shared by every hand tile; hovering never creates a new
    -- frame after the largest tooltip has been displayed once.
    for i,n in ipairs(scene) do
        local f=waitWidgets[i]
        if not f then
            f=CreateFrame("Frame", nil, waitTooltip)
            f:SetFrameLevel(waitTooltip:GetFrameLevel()+i); f:EnableMouse(false)
            f.shadow=f:CreateTexture(nil,"BACKGROUND")
            f.surface=f:CreateTexture(nil,"BORDER"); f.surface:SetAllPoints()
            f.image=f:CreateTexture(nil,"ARTWORK"); f.image:SetPoint("CENTER")
            f.label=f:CreateFontString(nil,"OVERLAY"); f.label:SetAllPoints(); f.label:SetWordWrap(false)
            waitWidgets[i]=f
        end
        f:ClearAllPoints(); f:SetPoint("TOPLEFT",root,"TOPLEFT",n.x,-n.y); f:SetSize(n.w,n.h)
        f:SetAlpha(n.dimmed and .4 or 1)
        f.surface:Hide(); f.image:Hide(); f.label:Hide(); f.shadow:Hide()
        if f.depth then f.depth:Hide() end
        if n.type=="rect" then
            rgba(f.surface,n.color); f.surface:Show()
        end
        if n.type=="tile" then
            tileMaterial(f,n)
            f.image:SetSize(n.faceWidth-4,n.faceHeight-5)
            f.image:SetTexture(tileTexture(n.asset,(n.faceHeight-5)*root:GetEffectiveScale()))
            f.image:SetTexCoord(.125,.875,0,1); f.image:Show()
        elseif n.type=="text" then
            local fontPath="Interface\\AddOns\\"..addonName.."\\"..M.Scene.fonts.body:gsub("/","\\")
            f.label:SetFont(fontPath,n.size,"")
            f.label:SetJustifyH(string.upper(n.align)); f.label:SetJustifyV("TOP")
            f.label:SetTextColor(unpack(n.color)); f.label:SetText(n.text); f.label:Show()
        end
        f:Show()
    end
    for i=#scene+1,#waitWidgets do waitWidgets[i]:Hide() end
    waitTooltip:Show()
end
local function setHandHover(f, hovered)
    local n=f.sceneNode
    if not n then return end
    M.Scene.setHandHover(n,hovered)
    f:ClearAllPoints(); f:SetPoint("TOPLEFT",root,"TOPLEFT",n.x,-n.y)
    f:SetHitRectInsets(0,0,0,-((n.restY or n.y)-n.y))
end
local function showTooltip(f)
    hideTooltip()
    if f.sceneNode and f.sceneNode.waitAdvice then showWaitTooltip(f.sceneNode); return end
    if not f.tooltip then return end
    if not textTooltip then
        textTooltip=CreateFrame("GameTooltip","WowMahjongTextTooltip",root,"GameTooltipTemplate")
    end
    textTooltip:SetOwner(f,"ANCHOR_TOP")
    local index=0
    for line in (f.tooltip.."\n"):gmatch("(.-)\n") do
        index=index+1
        if index==1 then textTooltip:SetText(line,1,1,1)
        else textTooltip:AddLine(line,.88,.94,.95,true) end
        local label=_G["WowMahjongTextTooltipTextLeft"..index]
        if label then
            label:SetFont("Interface\\AddOns\\"..addonName.."\\"..M.Scene.fonts.body:gsub("/","\\"),15,"")
        end
    end
    textTooltip:Show()
end
local function widgetAt(index)
    if widgets[index] then return widgets[index] end
    local f = CreateFrame("Button", nil, root)
    f:SetFrameLevel(root:GetFrameLevel() + index)
    f.shadow = f:CreateTexture(nil, "BACKGROUND")
    f.surface = f:CreateTexture(nil, "BORDER")
    f.image = f:CreateTexture(nil, "ARTWORK")
    f.label = f:CreateFontString(nil, "OVERLAY")
    f.label:SetWordWrap(false)
    f.disabledShade = f:CreateTexture(nil, "OVERLAY")
    f.edges = {}
    for i = 1, 4 do f.edges[i] = f:CreateTexture(nil, "OVERLAY") end
    f:SetScript("OnClick", function(self)
        if self.action=="close" then root:Hide(); return end
        if self.action then
            local action=self.action
            M.App.action(app, action); render()
        end
    end)
    f:SetScript("OnEnter", function(self)
        hoveredWidget=self
        setHandHover(self,true)
        refreshDiscardHighlights()
        showTooltip(self)
    end)
    f:SetScript("OnLeave", function(self)
        setHandHover(self,false)
        if hoveredWidget==self then
            hoveredWidget=nil; hideTooltip(); refreshDiscardHighlights()
        end
    end)
    widgets[index] = f
    return f
end

local function border(f, c, thickness, inset)
    local edge = f.edges
    if inset then
        if not f.matchEdges then
            f.matchEdges = {}
            for i = 1, 4 do f.matchEdges[i] = f:CreateTexture(nil, "OVERLAY") end
        end
        edge = f.matchEdges
    end
    inset = inset or 0
    for _, texture in ipairs(edge) do texture:ClearAllPoints(); rgba(texture, c); texture:Show() end
    edge[1]:SetPoint("TOPLEFT", inset, -inset); edge[1]:SetPoint("TOPRIGHT", -inset, -inset); edge[1]:SetHeight(thickness)
    edge[2]:SetPoint("BOTTOMLEFT", inset, inset); edge[2]:SetPoint("BOTTOMRIGHT", -inset, inset); edge[2]:SetHeight(thickness)
    edge[3]:SetPoint("TOPLEFT", inset, -inset); edge[3]:SetPoint("BOTTOMLEFT", inset, inset); edge[3]:SetWidth(thickness)
    edge[4]:SetPoint("TOPRIGHT", -inset, -inset); edge[4]:SetPoint("BOTTOMRIGHT", -inset, inset); edge[4]:SetWidth(thickness)
end

local function tileBorder(f, n)
    local C = M.Scene.colorsFor(app)
    for _, edge in ipairs(f.edges) do edge:Hide() end
    for _, edge in ipairs(f.matchEdges or {}) do edge:Hide() end
    if n.latestDiscard or n.matchingDiscard or n.selected or n.drawn then
        border(f, n.latestDiscard and C.latestDiscard or (n.matchingDiscard and C.matchingDiscard or (n.selected and C.gold or C.green)),
            (n.latestDiscard or n.matchingDiscard or n.selected) and 3 or 1)
    end
    if n.latestDiscard and n.matchingDiscard then border(f, C.matchingDiscard, 2, 4) end
end

local function boardOutline(f,n)
    local pixelsPerUnit = f:GetEffectiveScale()
    if GetPhysicalScreenSize then
        local _,height = GetPhysicalScreenSize()
        pixelsPerUnit = pixelsPerUnit*height/768
    end
    M.BoardGames.drawOutline(n.w,pixelsPerUnit,f:GetLeft()*pixelsPerUnit,-f:GetTop()*pixelsPerUnit,
        function(i,x,y,w,h)
            local edge = f.edges[i]
            edge:ClearAllPoints()
            edge:SetPoint("TOPLEFT",f,"TOPLEFT",x,-y)
            edge:SetSize(w,h)
            rgba(edge,n.boardOutline)
            edge:Show()
        end)
end

refreshDiscardHighlights = function()
    if not M.Scene.setDiscardHover(sceneNodes, hoveredWidget and hoveredWidget.sceneNode) then return end
    for i, n in ipairs(sceneNodes) do
        if n.role == "discard" then tileBorder(widgets[i], n) end
    end
end

render = function()
    fit()
    local scene, view = M.Scene.build(app)
    local C = M.Scene.colorsFor(app)
    if root:IsShown() then M.Audio.sync(app,view) end
    hideTooltip()
    for i, n in ipairs(scene) do
        local f = widgetAt(i)
        if hoveredWidget == f and (f.sceneNode.role ~= n.role or f.sceneNode.tileId ~= n.tileId) then
            hoveredWidget = nil
        end
        f.sceneNode=n
        setHandHover(f,hoveredWidget==f)
        f:SetSize(n.w, n.h); f:SetAlpha(n.type == "button" and n.enabled == false and .4 or 1)
        f.action = n.enabled ~= false and n.action or nil
        f.tooltip = not n.suppressTooltip and (n.tooltip or (n.type == "tile" and n.text)) or nil
        f:EnableMouse(f.action ~= nil or f.tooltip ~= nil or n.hoverY ~= nil)
        f.shadow:Hide(); f.surface:Hide(); f.image:Hide(); f.label:Hide(); f.disabledShade:Hide()
        if f.depth then f.depth:Hide() end
        for _, edge in ipairs(f.edges) do edge:Hide() end
        for _, edge in ipairs(f.matchEdges or {}) do edge:Hide() end
        if n.type == "tile" then
            tileMaterial(f,n)
            f.image:ClearAllPoints(); f.image:SetPoint("CENTER")
            local turns = math.floor((n.rotation or 0) / (math.pi / 2) + .5) % 4
            local imageWidth, imageHeight = n.faceWidth - 4, n.faceHeight - 5
            if turns % 2 == 1 then imageWidth, imageHeight = imageHeight, imageWidth end
            f.image:SetSize(imageWidth, imageHeight)
            f.image:SetTexture(tileTexture(n.asset, (n.faceHeight - 5) * root:GetEffectiveScale()))
            f.image:SetTexCoord(unpack(tileCoords[turns]))
            f.image:SetVertexColor(1, 1, 1, 1); f.image:Show()
            tileBorder(f, n)
            if n.dimmed then
                f.disabledShade:SetAllPoints(); f.disabledShade:SetColorTexture(.05,.09,.11,.52); f.disabledShade:Show()
            end
        elseif n.type ~= "text" then
            local skin=M.Scene.skinFor(n)
            if n.shadow or n.type=="button" then
                f.shadow:ClearAllPoints(); f.shadow:SetPoint("TOPLEFT",-4,-2)
                f.shadow:SetSize(n.w+10,n.h+10); material(f.shadow,"shadow")
            end
            f.surface:ClearAllPoints(); f.surface:SetAllPoints()
            if skin or n.clientTexture then material(f.surface,skin,n.skinTint,n.clientTexture) else
                f.surface:SetVertexColor(1,1,1,1); rgba(f.surface,n.color); f.surface:Show()
            end
            if n.stroke then border(f, n.stroke, 1) end
            if n.boardOutline then boardOutline(f,n) end
        end
        if n.text and n.type ~= "tile" then
            local c = n.labelColor or (n.type == "button" and (n.active and C.onAccent or C.buttonText) or n.color)
            f.label:SetRotation(0)
            f.label:ClearAllPoints()
            local fontPath = "Interface\\AddOns\\" .. addonName .. "\\" .. M.Scene.fonts.body:gsub("/", "\\")
            f.label:SetFont(fontPath, n.size, "")
            f.label:SetTextColor(c[1], c[2], c[3], c[4] or 1)
            f.label:SetJustifyH(n.type == "button" and "CENTER" or string.upper(n.align))
            f.label:SetJustifyV((n.type == "button" or n.valign == "middle") and "MIDDLE" or "TOP")
            f.label:SetText(n.text)
            if n.align == "center" and n.valign == "middle" then
                f.label:SetSize(0, 0)
                -- The in-client FontString rotation shifts a centered line by
                -- half its height at quarter-turns, and a full height at 180.
                -- Compensate in UI units using the unrotated line measurement;
                -- CENTER anchoring alone does not keep the glyphs on the plate.
                local angle = n.rotation or 0
                local halfHeight = f.label:GetStringHeight() / 2
                f.label:SetPoint("CENTER", f, "CENTER",
                    math.sin(angle) * halfHeight, (math.cos(angle) - 1) * halfHeight)
            else
                -- Widgets are pooled: a former score may now be a menu label.
                f.label:SetSize(n.w, n.h)
                f.label:SetAllPoints(f)
            end
            -- WoW uses counterclockwise radians; scene/LÖVE coordinates use clockwise.
            f.label:SetRotation(-(n.rotation or 0))
            f.label:Show()
        end
        f:Show()
    end
    for i = #scene + 1, #widgets do widgets[i]:Hide() end
    if hoveredWidget and not hoveredWidget:IsShown() then hoveredWidget = nil end
    sceneNodes = scene
    refreshDiscardHighlights()
    if hoveredWidget and hoveredWidget:IsShown() then showTooltip(hoveredWidget) end
end

local function create()
    root = CreateFrame("Frame", "WowMahjongWindow", UIParent)
    root:SetSize(M.Scene.width, M.Scene.height)
    root:SetPoint("CENTER"); root:SetFrameStrata("DIALOG")
    root:SetClampedToScreen(true); root:SetMovable(true); root:EnableMouse(true)
    root:RegisterForDrag("LeftButton")
    root:SetScript("OnDragStart", root.StartMoving)
    root:SetScript("OnDragStop", root.StopMovingOrSizing)
    root:SetScript("OnHide", function()
        if hoveredWidget then setHandHover(hoveredWidget, false) end
        hoveredWidget=nil; hideTooltip(); refreshDiscardHighlights()
    end)
    root:SetScript("OnUpdate", function(_, elapsed)
        if app.net and (app.net.room or app.page=="multiplayer") then return end
        if M.App.update(app, elapsed,app.net~=nil) then render() end
    end)
    root:SetScript("OnShow",function() render() end)
    root:RegisterEvent("DISPLAY_SIZE_CHANGED")
    root:RegisterEvent("UI_SCALE_CHANGED")
    root:SetScript("OnEvent", function() render() end)
    table.insert(UISpecialFrames, "WowMahjongWindow")
    widgets, app = {}, M.App.new(time())
    app.playSound=function(path)
        if root:IsShown() and PlaySoundFile then
            PlaySoundFile("Interface\\AddOns\\"..addonName.."\\"..path:gsub("/","\\"),"SFX")
        end
    end
    if type(WowMahjongSettings)~="table" then WowMahjongSettings={} end
    app.theme=WowMahjongSettings.theme=="horde" and "horde" or "alliance"
    app.saveTheme=function(theme) WowMahjongSettings.theme=theme end
    local textMeasure=root:CreateFontString(nil,"OVERLAY")
    textMeasure:Hide()
    local measuredWidths={}
    app.measureText=function(value,size)
        local key=size..":"..value
        if not measuredWidths[key] then
            textMeasure:SetFont("Interface\\AddOns\\"..addonName.."\\"..M.Scene.fonts.body:gsub("/","\\"),size,"")
            textMeasure:SetText(value)
            measuredWidths[key]=textMeasure:GetStringWidth()
        end
        return measuredWidths[key]
    end
    if M.WoWNetwork then M.WoWNetwork.attach(app,function() if root:IsShown() then render() end end) end
    render()
end

SLASH_WOWMAHJONG1, SLASH_WOWMAHJONG2 = "/mahjong", "/wmj"
SlashCmdList.WOWMAHJONG = function(message)
    local firstOpen = not root
    if firstOpen then create() end
    if message=="multi" or message=="host" or message=="find" or message=="ready" or message=="start" or message=="leave" then
        local actions={multi="mp-open",host="mp-host",find="mp-find",ready="mp-ready",start="mp-start",leave="mp-leave"}
        M.App.action(app,actions[message]); render(); root:Show()
    elseif message:match("^join%s+") then
        M.App.action(app,"mp-join:"..message:match("^join%s+(.+)$")); render(); root:Show()
    elseif message == "new" then M.App.action(app, "new"); render(); root:Show()
    elseif message == "tiles" then M.App.action(app, "gallery"); render(); root:Show()
    elseif not firstOpen then root:SetShown(not root:IsShown()) end
end

local function clickLauncher(_, button)
    if button and button ~= "LeftButton" then return end
    GameTooltip:Hide()
    SlashCmdList.WOWMAHJONG("")
end

local function launcherTooltip(tooltip)
    tooltip:SetText(M.App.displayName, 1, 1, 1)
    tooltip:AddLine("클릭: 게임 창 열기 / 닫기", .88, .94, .95)
end

local function createMinimapLauncher()
    local launcher = CreateFrame("Button", "WowMahjongMinimapButton", Minimap)
    launcher:SetSize(31, 31)
    launcher:SetPoint("CENTER", Minimap, "BOTTOMLEFT", 18, 18)
    launcher:SetFrameStrata("MEDIUM")
    launcher:SetFrameLevel(Minimap:GetFrameLevel() + 9)
    launcher:RegisterForClicks("LeftButtonUp")
    launcher:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local face = launcher:CreateTexture(nil, "BACKGROUND")
    -- Keep the tile's corners inside the tracking border's circular opening.
    -- Both layers share its centre; no upper-left offset from the old icon.
    face:SetSize(14, 18); face:SetPoint("CENTER", launcher, "CENTER", 0, 0)
    material(face, "tile-face")
    local icon = launcher:CreateTexture("WowMahjongMinimapButtonIcon", "ARTWORK")
    icon:SetSize(10.5, 14); icon:SetPoint("CENTER", launcher, "CENTER", 0, 0)
    icon:SetTexture(tileTexture("Chun", 64))
    icon:SetTexCoord(.125, .875, 0, 1)
    local rim = launcher:CreateTexture(nil, "OVERLAY")
    rim:SetSize(53, 53); rim:SetPoint("TOPLEFT")
    rim:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    launcher:SetScript("OnClick", clickLauncher)
    launcher:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        launcherTooltip(GameTooltip)
        GameTooltip:Show()
    end)
    launcher:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return launcher
end

local broker, fallback
local events = CreateFrame("Frame", "WowMahjongLauncherEvents")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
local loaded, loggedIn
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" and name == addonName then
        loaded = true
        loggedIn = IsLoggedIn and IsLoggedIn()
    elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        loggedIn = true
    end
    if not loaded then return end
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    if ldb and not broker then
        broker = ldb:NewDataObject(addonName, {
            type="launcher", label=M.App.displayName, icon=tileTexture("Chun",64),
            iconCoords={.125,.875,0,1}, OnClick=clickLauncher, OnTooltipShow=launcherTooltip,
        })
    end
    if not Minimap then return end
    local dbIcon = broker and LibStub("LibDBIcon-1.0", true)
    if dbIcon then
        if type(WowMahjongSettings) ~= "table" then WowMahjongSettings = {} end
        if type(WowMahjongSettings.minimap) ~= "table" then WowMahjongSettings.minimap = {minimapPos=225} end
        if fallback then fallback:Hide(); fallback:SetParent(nil) end
        if not dbIcon:IsRegistered(addonName) then dbIcon:Register(addonName, broker, WowMahjongSettings.minimap) end
        self:UnregisterAllEvents()
    elseif loggedIn and not fallback then
        -- All startup addons had a chance to supply LibDBIcon. A collector
        -- without it can still discover the named direct child of Minimap.
        fallback = createMinimapLauncher()
    end
end)
