local M = {}
local files = {
    "Core/Tiles.lua", "Core/Rules.lua", "Core/Game.lua", "Core/AI.lua", "Net/Wire.lua", "Net/Perspective.lua",
    "Core/BoardGames.lua", "Core/BoardPieces.lua", "Core/BoardStones.lua", "Core/BoardHardAI.lua",
    "Core/BoardPieceAI.lua", "Core/GarboChess.lua", "Core/BoardGoAI.lua", "Core/BoardGomokuAI.lua", "Core/BoardPlay.lua", "Core/BoardNet.lua",
    "App.lua", "Audio.lua", "Net/Multiplayer.lua", "UI/Boards.lua", "UI/Scene.lua",
}
for _, file in ipairs(files) do love.filesystem.load("WowMahjong/" .. file)("WowMahjong", M) end

local app, nodes, fonts, textures = nil, {}, {}, {}
local materials={}
local scale, offsetX, offsetY = 1, 0, 0
local capturePath, captureGallery, captureFrames, testMode = nil, false, 0, false
local captureResult, captureCall = false, false
local captureHint, captureHoverId
local captureMelds = false
local captureChoice = false
local captureReveal, captureDetails, captureResultTable
local captureAnnouncement
local captureNewConfirmation=false
local captureCredits=false
local captureMultiplayer
local captureAIDifficulty
local captureTheme
local previewBoard
local testSuite
local videoFrames,videoSeconds=nil,10
local videoFPS=20

local function font(size)
    if not fonts[size] then
        fonts[size] = love.graphics.newFont("WowMahjong/" .. M.Scene.fonts.body, size)
    end
    return fonts[size]
end

local function color(c, alpha)
    love.graphics.setColor(c[1], c[2], c[3], alpha or c[4] or 1)
end

local function rebuild()
    local view
    nodes,view = M.Scene.build(app)
    M.Audio.sync(app,view)
end

local function loadTile(name)
    if name == "Back" then
        local texture = love.graphics.newImage("WowMahjong/Media/Skin/Back.png", { mipmaps = true })
        texture:setFilter("linear", "linear"); texture:setMipmapFilter("linear", 0)
        return texture
    end
    -- Composite before filtering so transparent black pixels cannot darken
    -- the glyph edges when mipmaps and linear sampling shrink the artwork.
    local pixels = love.image.newImageData("assets/tiles/" .. name .. ".png")
    pixels:mapPixel(function(_, _, r, g, b, a)
        return r * a + 1 - a, g * a + 1 - a, b * a + 1 - a, 1
    end)
    local texture = love.graphics.newImage(pixels, { mipmaps = true })
    pixels:release()
    texture:setFilter("linear", "linear")
    texture:setMipmapFilter("linear", 0)
    return texture
end

function love.load(args)
    for i, value in ipairs(args) do
        if value == "--test" then testMode = true end
        if value == "--test-suite" then testSuite = args[i+1] end
        if value == "--capture" then capturePath = args[i + 1] end
        if value == "--video-frames" then videoFrames=args[i+1]; capturePath=videoFrames.."/frame.png" end
        if value == "--video-seconds" then videoSeconds=tonumber(args[i+1]) end
        if value == "--gallery" then captureGallery = true end
        if value == "--result" then captureResult = true end
        if value == "--call" then captureCall = true end
        if value == "--melds" then captureMelds = true end
        if value == "--choice" then captureChoice = true end
        if value == "--reveal" then captureReveal = args[i+1] end
        if value == "--details" then captureDetails = true end
        if value == "--result-table" then captureResultTable = true end
        if value == "--hint" then captureHint = args[i + 1] end
        if value == "--announce" then captureAnnouncement = args[i + 1] end
        if value == "--confirm-new" then captureNewConfirmation = true end
        if value == "--credits" then captureCredits = true end
        if value == "--multiplayer" then captureMultiplayer = args[i+1] end
        if value == "--ai-difficulty" then captureAIDifficulty = args[i+1] end
        if value == "--theme" then captureTheme=args[i+1] end
        if value == "--board" then previewBoard=args[i+1] end
    end
    if testMode then
        local suite=(testSuite=="ai" or testSuite=="ai_benchmark") and testSuite or "run"
        local ok, result = xpcall(function() return love.filesystem.load("tests/"..suite..".lua")(M) end,
            function(err) return debug.traceback(tostring(err), 2) end)
        if ok and type(result)=="number" then result="PASS: "..result.." assertions" end
        local out = assert(io.open("artifacts/test-results"..(suite=="run" and "" or "-"..suite)..".txt", "w"))
        out:write(ok and result or tostring(result)); out:close()
        print(ok and result or tostring(result))
        love.event.quit(ok and 0 or 1)
        return
    end
    for _, item in ipairs(M.Tiles.newWall()) do
        local name = M.Tiles.asset(item)
        if not textures[name] then textures[name] = loadTile(name) end
    end
    textures.Back = loadTile("Back")
    app = M.App.new(capturePath and 20260911 or os.time())
    if captureGallery then app.page = "gallery" end
    if previewBoard and M.BoardGames.games[previewBoard] then
        M.App.action(app,"board-open:"..previewBoard)
    elseif captureMultiplayer then
        app=love.filesystem.load("tests/multiplayer_preview.lua")(M,captureMultiplayer)
    elseif capturePath and not captureGallery then
        if captureResult or captureCall or captureHint or captureMelds or captureChoice or captureReveal or captureAnnouncement then
            local fixture=love.filesystem.load("tests/fixtures.lua")(M)
            if captureAnnouncement then
                if captureAnnouncement=="tsumo" then
                    app.game=fixture.game({[1]="123456m23455p678s"})
                    M.App.action(app,"option:tsumo")
                elseif captureAnnouncement=="ron" then
                    app.game=fixture.game({[1]="123456789m12345p",[2]="23m123789p456s55z",[3]="23m234678p789s66z"})
                    local g=app.game
                    g.seats[2].riichi=true; g.seats[3].riichi=true
                    assert(M.Game.discard(g,1,g.seats[1].hand[1].id,g.revision))
                    local pass=fixture.option(g,4,"pass")
                    if pass then assert(M.Game.act(g,4,pass.id,g.revision)) end
                    for _=1,4 do if g.status=="playing" then M.App.update(app,.65) end end
                elseif captureAnnouncement=="pon" then
                    app.game=fixture.game({[1]="11m456789s23455p",[4]="123456789m12345p"},{turn=4})
                    local g=app.game
                    assert(M.Game.discard(g,4,g.seats[4].hand[1].id,g.revision))
                    for seat=2,4 do
                        local pass=fixture.option(g,seat,"pass")
                        if pass then assert(M.Game.act(g,seat,pass.id,g.revision)) end
                    end
                    M.App.action(app,"option:"..assert(fixture.option(g,1,"pon")).id)
                else error("unknown announcement fixture: "..tostring(captureAnnouncement)) end
                assert(app.announcement,"capture must show an actual declaration")
            elseif captureReveal then app.game=fixture.reveal(captureReveal)
            elseif captureChoice then
                app.game=fixture.game({[1]="2345m456789p123s",[2]="147m258p369s1234z",[3]="147m258p369s1234z",[4]="123456789m12345p"},{turn=4})
                assert(M.Game.discard(app.game,4,app.game.seats[4].hand[3].id,app.game.revision))
                M.App.action(app,"choose:chi")
            elseif captureMelds then app.game=fixture.melds(captureResult)
            elseif captureHint then app.game,captureHoverId=fixture.hint(captureHint)
            elseif captureResult then app.game=fixture.result()
            else
                app.game=fixture.game({[1]="23m456789p12355s",[2]="147m258p369s1234z",[3]="147m258p369s1234z",[4]="123456789m12345p"},{turn=4})
                assert(M.Game.discard(app.game,4,app.game.seats[4].hand[1].id,app.game.revision))
            end
        else
            for _=1,24 do
                local g=app.game
                if g.status~="playing" then break end
                local seat=g.turn
                if g.phase=="response" then for i=1,4 do if #M.Game.options(g,i)>0 then seat=i; break end end end
                local action=assert(M.AI.chooseAction(M.Game.view(g,seat)))
                local id=tonumber(action:match("^discard:(%d+)$"))
                if id then assert(M.Game.discard(g,seat,id,g.revision)) else assert(M.Game.act(g,seat,action,g.revision)) end
            end
            app.selected=app.game.seats[1].hand[5] and app.game.seats[1].hand[5].id
            -- Prefer a visible river match for selection-highlight visual QA.
            local discardedKinds={}
            for _,seat in ipairs(app.game.seats) do
                for _,tile in ipairs(seat.discards) do discardedKinds[tile.kind]=true end
            end
            for _,tile in ipairs(app.game.seats[1].hand) do
                if discardedKinds[tile.kind] then app.selected=tile.id; break end
            end
        end
        app.message=""
        if captureDetails then app.resultDetails=true end
        if captureResultTable then M.App.action(app,"result-table") end
    end
    if capturePath and not captureMultiplayer then
        if app.page=="board" and M.BoardGames.difficultyNames[captureAIDifficulty] then app.board.difficulty=captureAIDifficulty
        elseif captureAIDifficulty=="hard" then app.game.aiDifficulty="hard" end
    end
    if captureNewConfirmation then M.App.action(app,app.page=="board" and "board-reset" or "new") end
    if captureCredits then M.App.action(app,"credits") end
    if captureMultiplayer then love.window.setMode(M.Scene.viewportWidth(app),M.Scene.height,{resizable=true}) end
    if captureTheme=="alliance" or captureTheme=="horde" then app.theme=captureTheme end
    app.measureText=function(value,size) return font(size):getWidth(value) end
    if capturePath and not videoFrames and app.game.result and not app.announcement then
        local state=M.App.resultReveal(app)
        if state then state.elapsed=state.duration end
    end
    local sounds={}
    app.playSound=function(path)
        if not love.audio or capturePath then return end
        if not sounds[path] then sounds[path]=love.audio.newSource("WowMahjong/"..path,"static") end
        sounds[path]:stop(); sounds[path]:play()
    end
    rebuild()
end

function love.update(dt)
    if testMode or not app then return end
    if not capturePath and M.App.update(app, dt) then rebuild() end
end

local function material(name,x,y,w,h,alpha,tint)
    local g=love.graphics
    if not materials[name] then
        local texture=g.newImage("WowMahjong/Media/Skin/"..name..".png",{mipmaps=true})
        texture:setFilter("linear","linear"); texture:setMipmapFilter("linear",0)
        materials[name]=texture
    end
    local texture=materials[name]
    if tint then g.setColor(tint[1],tint[2],tint[3],(alpha or 1)*(tint[4] or 1))
    else g.setColor(1,1,1,alpha or 1) end
    g.draw(texture,x,y,0,w/texture:getWidth(),h/texture:getHeight())
end
local function drawNode(n)
    if n.clientTexture then return end -- Only the WoW renderer has the client texture archive.
    local g, C = love.graphics, M.Scene.colorsFor(app)
    if n.type == "text" then
        local currentFont = font(n.size, n.role)
        g.setFont(currentFont); color(n.color)
        g.push()
        g.translate(n.x + n.w / 2, n.y + n.h / 2)
        g.rotate(n.rotation or 0)
        local top = n.valign == "middle" and -currentFont:getHeight() / 2 or -n.h / 2
        g.printf(n.text, -n.w / 2, top, n.w, n.align)
        g.pop()
    elseif n.type == "tile" then
        local depth=M.Scene.tileDepth(n)
        material("shadow",n.x-3,n.y+1,n.w+9,n.h+depth+9)
        material("tile-side",n.x,n.y+depth,n.w,n.h)
        material("tile-face",n.x,n.y,n.w,n.h)
        local tex = textures[n.asset]
        g.setColor(1, 1, 1)
        g.draw(tex, n.x + n.w / 2, n.y + n.h / 2, n.rotation or 0,
            (n.faceWidth - 4) / tex:getWidth(), (n.faceHeight - 5) / tex:getHeight(),
            tex:getWidth() / 2, tex:getHeight() / 2)
        if n.latestDiscard or n.matchingDiscard or n.selected or n.drawn then
            color(n.latestDiscard and C.latestDiscard or (n.matchingDiscard and C.matchingDiscard or (n.selected and C.gold or C.green)))
            g.setLineWidth((n.latestDiscard or n.matchingDiscard or n.selected) and 3 or 1)
            g.rectangle("line", n.x - 1, n.y - 1, n.w + 2, n.h + 2, 3)
        end
        if n.latestDiscard and n.matchingDiscard then
            color(C.matchingDiscard); g.setLineWidth(2)
            g.rectangle("line", n.x + 2, n.y + 2, n.w - 4, n.h - 4, 2)
        end
        if n.dimmed then
            g.setColor(.05, .09, .11, .52)
            g.rectangle("fill", n.x, n.y, n.w, n.h, 3)
        end
    else
        local alpha = n.enabled == false and .38 or 1
        local skin=M.Scene.skinFor(n)
        if n.shadow or n.type=="button" then material("shadow",n.x-4,n.y+2,n.w+10,n.h+10,alpha) end
        if skin then material(skin,n.x,n.y,n.w,n.h,alpha,n.skinTint)
        else color(n.color, alpha * (n.color[4] or 1)); g.rectangle("fill", n.x, n.y, n.w, n.h, n.radius or 6) end
        if n.stroke then
            color(n.stroke, alpha); g.setLineWidth(1)
            g.rectangle("line", n.x, n.y, n.w, n.h, n.radius or 6)
        end
        if n.boardOutline then
            local dpi = g.getDPIScale()
            color(n.boardOutline)
            M.BoardGames.drawOutline(n.w,scale*dpi,(offsetX+n.x*scale)*dpi,(offsetY+n.y*scale)*dpi,
                function(_,x,y,w,h) g.rectangle("fill",n.x+x,n.y+y,w,h) end)
        end
        if n.text then
            g.setFont(font(n.size)); color(n.labelColor or (n.type=="button" and (n.active and C.onAccent or C.buttonText) or C.text), alpha)
            g.printf(n.text, n.x, n.y + (n.h - font(n.size):getHeight()) / 2, n.w, "center")
        end
    end
end

local function updateHandHover()
    local mx,my=love.mouse.getPosition()
    mx,my=(mx-offsetX)/scale,(my-offsetY)/scale
    local hoveredDiscard
    for _,n in ipairs(nodes) do
        local over=capturePath and n.tileId==captureHoverId or (not capturePath and M.Scene.hitTest(n,mx,my))
        M.Scene.setHandHover(n,over)
        if over and n.role == "discard" then hoveredDiscard = n end
    end
    M.Scene.setDiscardHover(nodes, hoveredDiscard)
end

local function drawTooltip()
    if capturePath and not captureHoverId then return end
    local mx,my=love.mouse.getPosition()
    mx,my=(mx-offsetX)/scale,(my-offsetY)/scale
    local hovered
    for i=#nodes,1,-1 do
        local n=nodes[i]
        local over=captureHoverId and n.role=="own-hand" and n.tileId==captureHoverId
        if not captureHoverId then over=M.Scene.hitTest(n,mx,my) end
        if n.tooltip and over then hovered=n; break end
    end
    if not hovered then return end
    local waitNodes=M.Scene.waitTooltipScene(hovered)
    if waitNodes then
        for _,node in ipairs(waitNodes) do drawNode(node) end
        return
    end
    local g=love.graphics
    local f=font(15)
    local width=390
    local _,lines=f:getWrap(hovered.tooltip,width-28)
    local lineHeight=f:getHeight()*1.15
    local height=#lines*lineHeight+24
    local x=math.max(8,math.min(hovered.x,M.Scene.width-width-8))
    local y=math.max(8,hovered.y-height-14)
    g.setColor(.08,.17,.20,.98); g.rectangle("fill",x,y,width,height,8)
    g.setColor(1,1,1,1); g.setFont(f)
    for i,line in ipairs(lines) do g.print(line,x+14,y+12+(i-1)*lineHeight) end
end

function love.draw()
    if testMode or not app then return end
    local g = love.graphics
    local width=M.Scene.viewportWidth(app)
    scale = math.min(g.getWidth() / width, g.getHeight() / M.Scene.height)
    offsetX, offsetY = (g.getWidth() - width * scale) / 2, (g.getHeight() - M.Scene.height * scale) / 2
    updateHandHover()
    g.clear(M.Scene.colorsFor(app).background)
    g.push(); g.translate(offsetX, offsetY); g.scale(scale)
    for _, n in ipairs(nodes) do drawNode(n) end
    drawTooltip()
    g.pop()
    if capturePath then
        captureFrames = captureFrames + 1
        if videoFrames or captureFrames == 3 then
            g.captureScreenshot(function(data)
                local path=videoFrames and string.format("%s/frame-%04d.png",videoFrames,captureFrames) or capturePath
                local file = assert(io.open(path, "wb"))
                file:write(data:encode("png"):getString()); file:close()
                if videoFrames and captureFrames<math.ceil(videoSeconds*videoFPS) then
                    M.App.update(app,1/videoFPS); rebuild()
                else love.event.quit() end
            end)
        end
    end
end

function love.mousepressed(x, y, button)
    if button ~= 1 or not app then return end
    x, y = (x - offsetX) / scale, (y - offsetY) / scale
    for i = #nodes, 1, -1 do
        local n = nodes[i]
        if n.action and n.enabled ~= false and M.Scene.hitTest(n,x,y) then
            if n.action=="close" then love.event.quit(); return end
            M.App.action(app, n.action)
            rebuild(); return
        end
    end
end

function love.keypressed(key)
    if not app then return end
    if key == "return" then M.App.action(app, "discard") end
    if key == "escape" then M.App.action(app, app.confirmNewGame and "cancel-new" or (app.page == "gallery" and "table" or "pause")) end
    rebuild()
end
