-- WoW API contract checks, not a substitute for the client's texture/font renderer.
-- In particular, the fake records anchors and UVs; it does not invent glyph bounds.
local M = ...
local checks = 0
local function check(value, message)
    checks = checks + 1
    assert(value, message)
end
local function eq(actual, expected, message)
    check(actual == expected, message .. ': ' .. tostring(actual) .. ' ~= ' .. tostring(expected))
end
local function near(actual, expected, message)
    check(type(actual) == 'number' and math.abs(actual - expected) < .00001, message)
end
local function copy(source)
    local result = {}
    for key, value in pairs(source) do result[key] = value end
    return result
end

local methods, serial = {}, 0
local function record(self, name)
    serial = serial + 1
    self.lastCall[name] = serial
end
local function object(kind, parent)
    local result = setmetatable({kind=kind, parent=parent, children={}, points={}, scripts={},
        events={}, lastCall={}, shown=true, scale=1, frameLevel=1}, {__index=methods})
    if parent then parent.children[#parent.children + 1] = result end
    return result
end
function methods:CreateTexture() return object('Texture', self) end
function methods:CreateFontString() return object('FontString', self) end
function methods:ClearAllPoints() self.points = {}; record(self, 'ClearAllPoints') end
function methods:SetPoint(...) self.points[#self.points + 1] = {...}; record(self, 'SetPoint') end
function methods:SetAllPoints(...) self.points = {{'ALL', ...}}; record(self, 'SetAllPoints') end
function methods:SetSize(w, h) self.width, self.height = w, h; record(self, 'SetSize') end
function methods:SetWidth(w) self.width = w end
function methods:SetHeight(h) self.height = h end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
-- Board cells are anchored at scene coordinates relative to the window's top left.
function methods:GetLeft() return self.sceneNode.x end
function methods:GetTop() return -self.sceneNode.y end
function methods:SetScale(scale) self.scale = scale end
function methods:GetEffectiveScale() return self.scale * (self.parent and self.parent:GetEffectiveScale() or 1) end
function methods:SetFrameLevel(level) self.frameLevel = level end
function methods:SetParent(parent)
    if self.parent then
        for i,child in ipairs(self.parent.children) do
            if child==self then table.remove(self.parent.children,i); break end
        end
    end
    self.parent=parent
    if parent then parent.children[#parent.children+1]=self end
end
function methods:GetFrameLevel() return self.frameLevel end
function methods:SetScript(event, handler) self.scripts[event] = handler end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:UnregisterAllEvents() self.events = {} end
function methods:Hide() self.shown = false end
function methods:Show() self.shown = true end
function methods:SetShown(shown) self.shown = shown end
function methods:IsShown() return self.shown end
function methods:SetTexture(path) self.texture = path end
function methods:SetTexCoord(...) self.uv = {...}; record(self, 'SetTexCoord') end
function methods:SetRotation(angle)
    self.rotation = angle
    self.rotationCalls = (self.rotationCalls or 0) + 1
    record(self, 'SetRotation')
end
function methods:SetFont(path, size, flags)
    self.font, self.fontSize, self.fontFlags = path, size, flags
    record(self, 'SetFont')
end
function methods:SetText(text) self.text = text; record(self, 'SetText') end
function methods:GetText() return self.text or '' end
function methods:GetStringWidth()
    local width=0
    for char in self:GetText():gmatch('[%z\1-\127\194-\244][\128-\191]*') do
        width=width+(#char==1 and .55 or .88)*self.fontSize
    end
    return width
end
function methods:SetFocus() self.focused=true; if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end end
function methods:ClearFocus() self.focused=false; if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end end
function methods:GetStringHeight()
    -- Different glyph metrics exercise measured heights rather than font size.
    check(self.rotation == 0, 'measure the line before rotating it')
    local wind = self.text=='동' or self.text=='남' or self.text=='서' or self.text=='북'
    return self.fontSize + (wind and 3 or -3)
end
function methods:SetJustifyH(value) self.justifyH = value end
function methods:SetJustifyV(value) self.justifyV = value end
function methods:SetWordWrap(value) self.wordWrap = value end
function methods:SetColorTexture(...) self.color = {...} end
for _, name in ipairs({'SetVertexColor', 'SetTextColor', 'SetAlpha',
    'SetAutoFocus','SetMultiLine','SetMaxLetters','SetMaxBytes','SetTextInsets',
    'SetHitRectInsets', 'EnableMouse', 'SetFrameStrata', 'SetClampedToScreen', 'SetMovable',
    'RegisterForDrag', 'RegisterForClicks', 'SetHighlightTexture',
    'StartMoving', 'StopMovingOrSizing', 'SetOwner', 'AddLine'}) do
    methods[name] = function() end
end

local env = setmetatable({SlashCmdList={}, UISpecialFrames={}}, {__index=_G})
local audioCalls={}
env.PlaySoundFile=function(path,channel) audioCalls[#audioCalls+1]={path,channel}; return true end
env._G = env
env.UIParent = object('Frame')
env.UIParent:SetSize(1920, 1080)
env.Minimap = object('Frame', env.UIParent)
env.GameTooltip = object('Tooltip')
env.time = function() return 321 end
env.CreateFrame = function(kind, name, parent)
    local frame = object(kind, parent)
    if name then env[name] = frame end
    return frame
end
local adapterM, app, customScene = copy(M), nil, nil
local buildCalls = 0
adapterM.App, adapterM.Scene = copy(M.App), copy(M.Scene)
adapterM.App.new = function(seed) app = M.App.new(seed); return app end
adapterM.Scene.build = function(state)
    buildCalls = buildCalls + 1
    if customScene then return customScene end
    return M.Scene.build(state)
end
local load = love and love.filesystem and love.filesystem.load or loadfile
local F = assert(load('tests/fixtures.lua'))(M)
setfenv(assert(load('WowMahjong/UI/WoW.lua')), env)('WowMahjong', adapterM)
eq(env.SLASH_WOWMAHJONG1, '/mahjong', 'long slash command')
eq(env.SLASH_WOWMAHJONG2, '/wmj', 'short slash command')
local function fire(frame,event,name) frame.scripts.OnEvent(frame,event,name) end
local startup = env.WowMahjongLauncherEvents
fire(startup,'ADDON_LOADED','WowMahjong')
fire(startup,'PLAYER_LOGIN')
local launcher = assert(env.WowMahjongMinimapButton)
eq(launcher.parent, env.Minimap, 'fallback is discoverable by direct-child collectors')
check(launcher:IsShown() and #launcher.children>=3,'visible fallback meets the Leatrix button scan')
-- A client that loads Blizzard's minimap later must still get an icon, once.
local lateEnv = setmetatable({SlashCmdList={}, UISpecialFrames={}}, {__index=env})
lateEnv._G = lateEnv
lateEnv.Minimap = false
lateEnv.CreateFrame = function(kind, name, parent)
    local frame = object(kind, parent)
    if name then lateEnv[name] = frame end
    return frame
end
setfenv(assert(load('WowMahjong/UI/WoW.lua')), lateEnv)('WowMahjong', adapterM)
check(not rawget(lateEnv, 'WowMahjongMinimapButton'), 'waits for a delayed minimap')
local lateEvents = assert(lateEnv.WowMahjongLauncherEvents)
fire(lateEvents,'ADDON_LOADED','WowMahjong')
lateEvents.scripts.OnEvent(lateEvents, 'PLAYER_LOGIN')
check(not rawget(lateEnv, 'WowMahjongMinimapButton'), 'login without minimap remains safe')
lateEnv.Minimap = object('Frame', env.UIParent)
lateEvents.scripts.OnEvent(lateEvents, 'ADDON_LOADED', 'Blizzard_Minimap')
local lateLauncher = assert(rawget(lateEnv, 'WowMahjongMinimapButton'))
check(lateLauncher:IsShown(), 'creates launcher when the minimap arrives')
check(lateEvents.events.ADDON_LOADED, 'fallback can switch to a late icon library')
lateEvents.scripts.OnEvent(lateEvents, 'PLAYER_ENTERING_WORLD')
eq(rawget(lateEnv, 'WowMahjongMinimapButton'), lateLauncher, 'repeated events do not duplicate launcher')
local objects,buttons,libs = {},{},{}
libs['LibDataBroker-1.1']={NewDataObject=function(_,name,data)
    assert(not objects[name]); objects[name]=data; return data
end}
lateEnv.LibStub=function(name) return libs[name] end
fire(lateEvents,'ADDON_LOADED','BrokerProvider')
check(objects.WowMahjong and lateLauncher:IsShown(),'broker-only display and native fallback')
libs['LibDBIcon-1.0']={
    IsRegistered=function(_,name) return buttons[name]~=nil end,
    Register=function(_,name,data,db) assert(not buttons[name]); buttons[name]={data=data,db=db} end,
}
lateEnv.WowMahjongSettings={theme='horde',minimap={minimapPos=130}}
fire(lateEvents,'ADDON_LOADED','IconProvider')
local collected = assert(buttons.WowMahjong)
eq(collected.data.type,'launcher','collector identifies a launcher')
eq(collected.db,lateEnv.WowMahjongSettings.minimap,'collector uses saved icon settings')
eq(collected.db.minimapPos,130,'saved icon position retained')
check(not lateLauncher:IsShown() and not lateLauncher.parent,'old standalone icon removed from minimap')
check(next(lateEvents.events)==nil,'registration complete')
local toggles=0
lateEnv.SlashCmdList.WOWMAHJONG=function() toggles=toggles+1 end
collected.data.OnClick(nil,'RightButton'); collected.data.OnClick(nil,'LeftButton')
eq(toggles,1,'collector click opens game once')
collected.data.OnTooltipShow(env.GameTooltip)
eq(env.GameTooltip.text,'WOWboard','collector tooltip')
-- At a normal login with Leatrix already loaded there is only a registered icon.
local readyEnv=setmetatable({SlashCmdList={},UISpecialFrames={},LibStub=lateEnv.LibStub}, {__index=env})
readyEnv._G=readyEnv
readyEnv.CreateFrame=function(kind,name,parent)
    local frame=object(kind,parent)
    if name then readyEnv[name]=frame end
    return frame
end
objects,buttons={},{}
setfenv(assert(load('WowMahjong/UI/WoW.lua')),readyEnv)('WowMahjong',adapterM)
fire(readyEnv.WowMahjongLauncherEvents,'ADDON_LOADED','WowMahjong')
check(buttons.WowMahjong and not rawget(readyEnv,'WowMahjongMinimapButton'),'standard registration without a second button')
eq(buttons.WowMahjong.db.minimapPos,225,'new icon starts at lower left')
check(not env.WowMahjongWindow and not app, 'launcher does not start a game at login')
launcher.scripts.OnEnter(launcher)
check(env.GameTooltip:IsShown(), 'launcher shows tooltip before opening game')
eq(env.GameTooltip.text, 'WOWboard', 'launcher tooltip identifies addon')
launcher.scripts.OnLeave(launcher)
check(not env.GameTooltip:IsShown(), 'launcher hides tooltip on leave')
launcher.scripts.OnClick(launcher)
local root = assert(env.WowMahjongWindow)
check(root:IsShown(), 'launcher opens table without a command')
local firstApp, firstGame = app, app.game
launcher.scripts.OnClick(launcher)
check(not root:IsShown() and launcher:IsShown(), 'launcher remains available after closing table')
launcher.scripts.OnClick(launcher)
check(root:IsShown(), 'launcher reopens table')
eq(app, firstApp, 'launcher reuses app')
eq(app.game, firstGame, 'launcher preserves current game')
env.SlashCmdList.WOWMAHJONG('')
check(not root:IsShown(), 'command can close an icon-opened window')
env.SlashCmdList.WOWMAHJONG('')
eq(env.UISpecialFrames[1], 'WowMahjongWindow', 'escape closes the window')
check(root.events.UI_SCALE_CHANGED and root.events.DISPLAY_SIZE_CHANGED, 'resizing events registered')
local function frames()
    local result = {}
    for _, frame in ipairs(root.children) do
        if frame.sceneNode and frame:IsShown() then result[#result + 1] = frame end
    end
    return result
end
local function refresh() root.scripts.OnEvent(root, 'UI_SCALE_CHANGED') end

-- A visible table redraw also updates sound, using the same player view.
local viewCalls,originalView=0,M.Game.view
M.Game.view=function(...) viewCalls=viewCalls+1; return originalView(...) end
env.GameTooltip:Show()
refresh()
M.Game.view=originalView
eq(viewCalls,1,'one player view per table redraw')
check(env.GameTooltip:IsShown(),'redrawing the addon preserves the shared WoW tooltip')
env.GameTooltip:Hide()

-- SetTexCoord's eight values describe destination TL, BL, TR, BR, respectively.
-- These landmarks keep the upright crop while rotating its content clockwise.
local expectedUV = {
    [0]={.125,0, .125,1, .875,0, .875,1},
    [1]={.125,1, .875,1, .125,0, .875,0},
    [2]={.875,1, .875,0, .125,1, .125,0},
    [3]={.875,0, .125,0, .875,1, .125,1},
}
local function verifyTile(frame)
    local node, image = frame.sceneNode, frame.image
    check(frame.depth and frame.depth:IsShown(),'tile side is visible')
    check(frame.depth.texture:find('Skin\\tile-side.tga',1,true),'side uses shared material')
    check(frame.surface.texture:find('Skin\\tile-face.tga',1,true),'tile face uses shared beveled material')
    near(frame.depth.points[1][3],-M.Scene.tileDepth(node),'tile depth follows visual height')
    local quarter = math.floor((node.rotation or 0) / (math.pi / 2) + .5) % 4
    eq(image.rotationCalls or 0, 0, 'tile rotation must not rely on Texture:SetRotation')
    eq(#image.uv, 8, 'tile crop uses all four UV corners')
    for i, value in ipairs(expectedUV[quarter]) do near(image.uv[i], value, 'tile UV landmark '..i) end
    local w, h = node.faceWidth - 4, node.faceHeight - 5
    if quarter % 2 == 1 then w, h = h, w end
    near(image.width, w, 'rotated tile face width')
    near(image.height, h, 'rotated tile face height')
    check(image.width <= node.w and image.height <= node.h, 'tile image stays inside its surface')
    eq(#image.points, 1, 'tile image has one anchor')
    eq(image.points[1][1], 'CENTER', 'tile face remains centered')
    check(image.texture:find(node.asset .. '.tga', 1, true) ~= nil, 'tile asset preserved')
    return quarter
end
local function verifyLabels()
    local roles = {score={}, ['seat-wind']={}}
    for _, frame in ipairs(frames()) do
        local node, label = frame.sceneNode, frame.label
        if node.type~='tile' and frame.depth then check(not frame.depth:IsShown(),'pooled non-tile hides previous tile side') end
        if node.text and node.type ~= 'tile' then
            near(label.rotation, -(node.rotation or 0), 'font uses counterclockwise API angle')
            check(label.lastCall.SetRotation > label.lastCall.SetFont and
                label.lastCall.SetRotation > label.lastCall.SetText, 'rotation applied after font/text setup')
            if roles[node.role] then
                roles[node.role][node.seat] = true
                eq(label.width, 0, 'centered font releases fixed width')
                eq(label.height, 0, 'centered font releases fixed height')
                eq(#label.points, 1, 'centered font has exactly one anchor')
                eq(label.points[1][1], 'CENTER', 'font anchor')
                eq(label.points[1][2], frame, 'font centered on owning frame')
                eq(label.points[1][3], 'CENTER', 'font relative anchor')
                -- Measured 30px wind / 24px score lines: bottom unchanged,
                -- side labels move inward/down half a line, top down one line.
                local offsets = node.role == 'seat-wind' and
                    {{0,0},{-15,-15},{0,-30},{15,-15}} or
                    {{0,0},{-12,-12},{0,-24},{12,-12}}
                near(label.points[1][4], offsets[node.seat][1], 'rotated text horizontal correction')
                near(label.points[1][5], offsets[node.seat][2], 'rotated text vertical correction')
                eq(label.justifyH, 'CENTER', 'font horizontal alignment')
                eq(label.justifyV, 'MIDDLE', 'font vertical alignment')
                eq(label.fontSize, node.size, 'seat font keeps its intended size')
            end
        end
    end
    return roles
end
local function verifySeats()
    local roles = verifyLabels()
    for role, seats in pairs(roles) do
        for seat=1,4 do check(seats[seat], role .. ' rendered for seat ' .. seat) end
    end
end
verifySeats()
for _, frame in ipairs(frames()) do if frame.sceneNode.type == 'tile' then verifyTile(frame) end end

-- Use actual game/scene output for every seat, including called and added tiles.
app.game = F.melds()
refresh()
verifySeats()
local angles = {}
for _, frame in ipairs(frames()) do
    if frame.sceneNode.type == 'tile' then angles[verifyTile(frame)] = true end
end
for quarter=0,3 do check(angles[quarter], 'real table covers quarter-turn ' .. quarter) end

-- A page switch reuses the same widget pool, including previously rotated labels.
local previous = {}
for _, frame in ipairs(frames()) do previous[frame] = frame.sceneNode end
env.SlashCmdList.WOWMAHJONG('tiles')
eq(app.page, 'gallery', 'gallery command changes page')
local tiles, reusedLabels = 0, 0
for _, frame in ipairs(frames()) do
    local node = frame.sceneNode
    if node.type == 'tile' then verifyTile(frame); tiles = tiles + 1 end
    if node.type == 'text' and previous[frame] then
        reusedLabels = reusedLabels + 1
        eq(frame.label.rotation, 0, 'gallery clears previous label angle')
        eq(#frame.label.points, 1, 'gallery clears previous label anchors')
        eq(frame.label.points[1][1], 'ALL', 'ordinary gallery label fills its frame')
    end
end
eq(tiles, 38, 'all gallery tile faces')
check(reusedLabels > 0, 'gallery exercises label pool reuse')
verifyLabels()
local function clickAction(action)
    for _,frame in ipairs(frames()) do
        if frame.action==action then frame.scripts.OnClick(frame); return end
    end
    error("missing native action "..action)
end
for _,kind in ipairs(M.BoardGames.order) do
    clickAction("board-open:"..kind)
    eq(app.board.kind,kind,"native game selector")
    for _,frame in ipairs(frames()) do
        check(frame.action~="board-mode:local","no two-player button in the board view")
    end
    clickAction("board-mode:ai")
    if kind=="chess" then clickAction("board-cell:53"); clickAction("board-cell:37")
    elseif kind=="janggi" then clickAction("board-cell:55"); clickAction("board-cell:46")
    else clickAction("board-cell:41") end
    eq(app.board.moves,1,"native move dispatch")
    clickAction("board-reset")
    clickAction("board-side:2")
    clickAction("board-difficulty:mythic")
    clickAction("board-reset-yes")
    eq(app.board.difficulty,"mythic","native difficulty selection")
    eq(app.board.playerSide,2,"native side selection")
end
clickAction("board-mahjong")
eq(app.page, 'table', 'table action still restores table')
verifySeats()
env.SlashCmdList.WOWMAHJONG('new')
check(app.confirmNewGame,'new command asks for confirmation')
eq(app.seed,321,'request does not reset the current game')
local confirmNew
for _,frame in ipairs(frames()) do if frame.action=='confirm-new' then confirmNew=frame end end
check(confirmNew,'native confirmation button is clickable')
local expectedSeed=app.game.nextSeed
confirmNew.scripts.OnClick(confirmNew)
eq(app.seed, expectedSeed, 'new command starts another seeded game')
verifySeats()
app.game = F.game({[2]='123456789m12345p'}, {turn=2})
local revision = app.game.revision
root.scripts.OnUpdate(root, 1)
check(app.game.revision > revision, 'OnUpdate advances an AI turn')
verifySeats()

-- Deliberately asymmetric face and unequal dimensions make quarter-turn mistakes
-- visible in the API contract even when symmetric backs/dots would hide them.
customScene = {}
for quarter=0,3 do
    local side = quarter % 2 == 1
    customScene[#customScene + 1] = {type='tile',asset='Man2',text='2만',x=20+quarter*90,y=20,
        w=side and 64 or 48,h=side and 48 or 64,faceWidth=48,faceHeight=64,rotation=quarter*math.pi/2}
end
refresh()
local synthetic = frames()
eq(#synthetic, 4, 'surplus pooled frames hidden')
for _, frame in ipairs(synthetic) do verifyTile(frame) end
for _, node in ipairs(customScene) do node.rotation=0; node.w=48; node.h=64 end
refresh()
for _, frame in ipairs(frames()) do verifyTile(frame) end
-- Fractional screen coordinates previously made the bottom and left edges 3px wide.
customScene = {{type='rect',x=10,y=15,w=41,h=41,color={0,0,0,0},boardOutline={.7,.25,.08,1}}}
local marker = synthetic[1]
marker.GetLeft = function() return 20.35 end
marker.GetTop = function() return 80.72 end
for _,height in ipairs({900,1080,1440}) do
    env.GetPhysicalScreenSize = function() return 1920,height end
    refresh()
    local scale=marker:GetEffectiveScale()*height/768
    for i,edge in ipairs(marker.edges) do
        near((i<=2 and edge.height or edge.width)*scale,2,'board edge is two physical pixels')
        local point=edge.points[1]
        for _,pos in ipairs({(marker:GetLeft()+point[4])*scale,(marker:GetTop()+point[5])*scale}) do
            near(pos,math.floor(pos+.5),'board edge anchor is on screen pixel grid')
        end
    end
end
marker.GetLeft,marker.GetTop,env.GetPhysicalScreenSize=nil,nil,nil
customScene = nil
env.UIParent:SetSize(1440, 900)
refresh()
near(root.scale, math.min(1, 1440*.94/M.Scene.width, 900*.94/M.Scene.height), 'fit follows viewport changes')
verifySeats()
env.SlashCmdList.WOWMAHJONG('')
check(not root:IsShown(), 'slash toggles window closed')
env.SlashCmdList.WOWMAHJONG('')
check(root:IsShown(), 'slash toggles window open')

-- Real scene metadata and native hover callbacks: matches span every river,
-- including red fives, while the selected hand and latest-discard marks survive.
local hand = '123m123p123s1234z'
app.game = F.game({[1]=hand..'9m', [2]=hand, [3]=hand, [4]=hand})
local function riverTile(kind)
    for i, tile in ipairs(app.game.wall) do
        if tile.kind == kind then return table.remove(app.game.wall, i) end
    end
    error('missing river fixture tile')
end
for seat=1,4 do
    local tile = riverTile(seat == 4 and 9 or 14)
    app.game.seats[seat].discards = {tile}
    app.game.seats[seat].discardKinds[tile.kind] = true
end
for _, tile in ipairs(app.game.seats[1].hand) do if tile.kind == 9 then app.selected = tile.id end end
app.game.lastDiscard = {seat=3, tileId=app.game.seats[3].discards[1].id}
local function rivers()
    local result = {}
    for _, frame in ipairs(frames()) do
        if frame.sceneNode.role == 'discard' then result[frame.sceneNode.seat] = frame end
    end
    return result
end
refresh()
local river, beforeHoverBuilds = rivers(), buildCalls
local beforeHoverRevision = app.game.revision
eq(river[1].sceneNode.asset, 'Pin5-Dora', 'hover source is red five')
eq(river[2].sceneNode.asset, 'Pin5', 'matching target is ordinary five')
river[1].scripts.OnEnter(river[1])
check(not river[1].sceneNode.matchingDiscard, 'hover marks other tiles, not itself')
check(river[2].sceneNode.matchingDiscard and river[3].sceneNode.matchingDiscard, 'matching discards across seats')
check(river[4].sceneNode.matchingDiscard, 'independent selected-hand match retained')
check(river[2].edges[1]:IsShown(), 'matching tile outline shown')
near(river[2].edges[1].color[1], M.Scene.colors.matchingDiscard[1], 'match outline color')
near(river[3].edges[1].color[1], M.Scene.colors.latestDiscard[1], 'latest discard keeps orange outer edge')
check(river[3].matchEdges[1]:IsShown(), 'latest discard also shows matching inner edge')
eq(buildCalls, beforeHoverBuilds, 'hover updates outlines without rebuilding the game scene')
river[1].scripts.OnLeave(river[1])
check(not river[2].sceneNode.matchingDiscard and not river[2].edges[1]:IsShown(), 'leaving clears transient outlines')
check(not river[3].matchEdges[1]:IsShown() and river[3].edges[1]:IsShown(), 'leaving restores latest-discard edge')
check(river[4].sceneNode.matchingDiscard, 'leaving keeps selected-hand highlight')
river[4].scripts.OnEnter(river[4])
check(not river[1].sceneNode.matchingDiscard and not river[2].sceneNode.matchingDiscard, 'unique discard has no other matches')
river[4].scripts.OnLeave(river[4])
river[1].scripts.OnEnter(river[1])
refresh()
river = rivers()
check(river[2].sceneNode.matchingDiscard, 'hover survives redraw of same tile')
root.scripts.OnHide(root)
check(not river[2].sceneNode.matchingDiscard, 'closing window clears hover')
river[1].scripts.OnEnter(river[1])
env.SlashCmdList.WOWMAHJONG('tiles')
M.App.action(app,'table'); refresh()
river = rivers()
check(not river[2].sceneNode.matchingDiscard, 'page changes do not transfer hover to pooled widgets')
eq(app.game.revision, beforeHoverRevision, 'hover never changes game state')

-- Image/count tooltip uses a passive, reusable pool instead of allocating on
-- every mouse move. Exercise the real WoW adapter, not just the shared layout.
local hintId
app.game,hintId=F.hint('waits'); refresh()
local hintFrame
for _,frame in ipairs(frames()) do
    if frame.sceneNode.role=='own-hand' and frame.sceneNode.tileId==hintId then hintFrame=frame end
end
hintFrame.scripts.OnEnter(hintFrame)
local tip=assert(env.WowMahjongWaitTooltip)
check(tip:IsShown(),'tenpai hover shows image tooltip')
check(not env.GameTooltip:IsShown(),'image tooltip replaces plain text tooltip')
local tipCount=#tip.children
local pictures, countLabels=0,{}
for _,frame in ipairs(tip.children) do
    if frame.image:IsShown() then pictures=pictures+1 end
    if frame.label:IsShown() then countLabels[frame.label.text]=true end
end
eq(pictures,2,'native tooltip displays each wait image')
check(countLabels['2장'] and countLabels['3장'] and countLabels['남은 5장'],'native tooltip displays remaining counts and total')
hintFrame.scripts.OnLeave(hintFrame)
check(not tip:IsShown(),'leaving hides image tooltip')
for _=1,30 do hintFrame.scripts.OnEnter(hintFrame); hintFrame.scripts.OnLeave(hintFrame) end
eq(#tip.children,tipCount,'repeat hover reuses tooltip widgets')
app.game,hintId=F.hint('wide-waits'); refresh()
for _,frame in ipairs(frames()) do
    if frame.sceneNode.role=='own-hand' and frame.sceneNode.tileId==hintId then hintFrame=frame end
end
hintFrame.scripts.OnEnter(hintFrame)
local wideCount=#tip.children
check(wideCount<=32,'thirteen-sided tooltip has a bounded widget pool')
app.game,hintId=F.hint('waits'); refresh()
for _,frame in ipairs(frames()) do
    if frame.sceneNode.role=='own-hand' and frame.sceneNode.tileId==hintId then hintFrame=frame end
end
hintFrame.scripts.OnEnter(hintFrame)
eq(#tip.children,wideCount,'smaller tooltip reuses largest allocated pool')
local shown=0
for _,frame in ipairs(tip.children) do if frame:IsShown() then shown=shown+1 end end
eq(shown,tipCount,'smaller tooltip hides unused widgets')
hintFrame.scripts.OnEnter(hintFrame)
root.scripts.OnHide(root)
check(not tip:IsShown(),'closing window hides image tooltip')
env.SlashCmdList.WOWMAHJONG('tiles')
check(not tip:IsShown(),'page change hides image tooltip')

-- Actual native button -> banner -> timed result, using the existing widget pool.
M.App.action(app,'table'); app.game=F.game({[1]='123456m23455p678s'}); refresh()
local tsumoButton
for _,frame in ipairs(frames()) do if frame.action=='option:tsumo' then tsumoButton=frame end end
assert(tsumoButton).scripts.OnClick(tsumoButton)
local banner, panel
for _,frame in ipairs(frames()) do
    if frame.sceneNode.role=='announcement-text' then banner=frame end
    if frame.sceneNode.role=='announcement-panel' then panel=frame end
    if frame.sceneNode.y>=104 then check(not frame.action,'native game buttons disabled under banner') end
end
check(banner and panel,'native announcement widgets displayed')
eq(banner.label.text,'쯔모','native declaration label')
eq(banner.label.fontSize,40,'native win uses compact player-side font size')
eq(panel.sceneNode.seat,1,'native win panel follows human seat')
check(banner:GetFrameLevel()>panel:GetFrameLevel(),'text drawn above announcement panel')
check(not tip:IsShown(),'banner hides any lingering hand tooltip')
local bannerWidgets,bannerBuilds=#root.children,buildCalls
root.scripts.OnUpdate(root,.75)
eq(buildCalls,bannerBuilds,'timer does not rebuild a static banner each frame')
eq(#root.children,bannerWidgets,'timer allocates no widgets')
root.scripts.OnUpdate(root,.75)
check(app.announcement~=nil,'native win banner remains for the added half second')
root.scripts.OnUpdate(root,.5)
eq(app.announcement,nil,'native timer expires win banner')
local nextHand
for _,frame in ipairs(frames()) do
    check(frame.sceneNode.role~='announcement-text','expired native banner removed')
    if frame.action=='next' then nextHand=frame end
end
check(nextHand,'native results displayed when win timer expires')

app.game=F.hint('riichi-status'); refresh()
local sidewaysDiscard
for _,frame in ipairs(frames()) do
    if frame.sceneNode.role=='discard' and frame.sceneNode.riichiDiscard then sidewaysDiscard=frame end
end
check(sidewaysDiscard,'native adapter displays the riichi declaration discard')
eq(verifyTile(sidewaysDiscard),1,'native declaration uses 90-degree cropped texture coordinates')
-- Native EditBox stays independent of game input and survives room refreshes.
app.game=F.result(); app.resultDetails=false; app.resultTable=false; app.announcement=nil; refresh()
local function scoreFrames()
    local total,points
    for _,frame in ipairs(frames()) do
        if frame.sceneNode.role=='result-han' then total=frame end
        if frame.sceneNode.role=='result-points' then points=frame end
    end
    return total,points
end
local total,points=scoreFrames()
check(not total and not points,'native score starts before the reveal')
for _,frame in ipairs(frames()) do
    check(frame.sceneNode.role~='result-yaku','native first yaku waits one second')
end
root.scripts.OnUpdate(root,4)
total,points=scoreFrames()
check(total and not points,'native update reveals total before points')
eq(total.label.fontSize,48,'native total uses doubled font')
root.scripts.OnUpdate(root,1)
total,points=scoreFrames()
check(points,'native points appear one second after total')
eq(points.label.fontSize,48,'native points use doubled font')
M.Multiplayer.attach(app,{id='Host-Realm',seed=function() return 771 end,
    member=function() return true end,channel=function() return 'PARTY' end,send=function() return true end})
M.App.action(app,'mp-host'); refresh()
eq(root.width,1280,'room keeps solo window width')
check(not env.WowMahjongChatInput,'room does not create a chat input')
M.App.action(app,'mp-leave'); refresh()
eq(root.width,1280,'leaving room restores native window width')
app.game=F.game({[1]='123456789m12345p'})
M.App.action(app,'table'); refresh()
local originalTheme=app.theme
local originalGame=app.game
local themeButton
for _,frame in ipairs(frames()) do if frame.action=='theme-toggle' then themeButton=frame end end
check(themeButton,'native theme button is available')
themeButton.scripts.OnClick(themeButton)
eq(app.theme,originalTheme=='alliance' and 'horde' or 'alliance','native click toggles theme')
eq(env.WowMahjongSettings.theme,app.theme,'native theme choice persisted')
eq(app.game,originalGame,'theme preserves native game')
for _,frame in ipairs(frames()) do
    if frame.sceneNode.skin=='table' then
        local expected=app.theme=='alliance' and 'alliance-table.tga' or 'Skin\\table.tga'
        check(frame.surface.texture:find(expected,1,true),'native renderer switches the material')
    end
    if frame.action=='theme-toggle' then themeButton=frame end
end
themeButton.scripts.OnClick(themeButton)
eq(app.theme,originalTheme,'native toggle restores original theme')
local function verifyEmblem(path)
    for _,frame in ipairs(frames()) do
        if frame.sceneNode.role=='table-'..app.theme..'-emblem' then
            eq(frame.surface.texture,path,'WoW loads the built-in faction texture')
            return
        end
    end
    error('missing faction emblem on mahjong table')
end
local nativeLogos={alliance=[[Interface\Timer\Alliance-Logo]],horde=[[Interface\Timer\Horde-Logo]]}
verifyEmblem(nativeLogos[app.theme])
themeButton.scripts.OnClick(themeButton)
verifyEmblem(nativeLogos[app.theme])
themeButton.scripts.OnClick(themeButton)
local closeButton
for _,frame in ipairs(frames()) do
    if frame.action=='close' then closeButton=frame end
    check(not (frame.action=='table' and frame.sceneNode.y<104),'top table menu removed')
end
check(closeButton,'shared header has an X button')
local preservedGame=app.game
closeButton.scripts.OnClick(closeButton)
check(not root:IsShown(),'X hides addon window')
eq(app.game,preservedGame,'closing preserves current game')
env.SlashCmdList.WOWMAHJONG('')
check(root:IsShown(),'closed window can reopen')
eq(app.game,preservedGame,'reopening preserves current game')
-- Native playback uses bundled paths and respects the user's SFX volume channel.
app.game=F.game({[1]='123456m23455p678s'}); app.announcement=nil
app.confirmNewGame=nil; app.paused=false; app.page='table'; refresh()
audioCalls={}
M.App.action(app,'option:tsumo'); refresh(); refresh()
eq(#audioCalls,1,'native win sound is not repeated on redraw')
eq(audioCalls[1][1],'Interface\\AddOns\\WowMahjong\\Media\\Audio\\win.ogg','native sound path')
eq(audioCalls[1][2],'SFX','uses effects volume channel')
app.playSound('Media/Audio/'..M.Audio.files.matchWin,'matchWin')
eq(audioCalls[2][1],[[Interface\AddOns\WowMahjong\Media\Audio\board-win.ogg]],'board victory uses its own bundled sound')
eq(audioCalls[2][2],'SFX','board victory respects effects volume')
root:Hide(); app.announcement.serial=app.announcement.serial+1; refresh()
eq(#audioCalls,2,'hidden window does not play sounds')
return checks
