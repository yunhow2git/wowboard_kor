-- Board games in a party room. The host owns the authoritative board and
-- applies "board:*" commands from both players; every client receives the
-- same public snapshot (board games have no hidden information).
local _, M = ...
local B = M.BoardGames

local function deep(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k,x in pairs(v) do out[k] = deep(x) end
    return out
end

-- Only rule state travels. UI fields (selected, targets, historyEnd), the
-- AI search coroutine and the repetition table stay on the host.
local shared = {"kind","w","h","cells","turn","moves","history","last","captured","check","bikjang","result",
    "winnerSide","message","scoring","dead","castle","ep","passes","mode","difficulty","scoreAgree"}
function B.snapshot(g)
    local out = {}
    for _,key in ipairs(shared) do out[key] = deep(g[key]) end
    return out
end

-- A guest's local copy: rules can compute move targets, never play moves.
function B.fromSnapshot(snapshot,mySide,previous)
    local g = deep(snapshot)
    g.repeats,g.room,g.mySide = {},true,mySide
    g.playerSide = mySide or 1
    g.cells = g.cells or {}; g.history = g.history or {}; g.captured = g.captured or {0,0}
    if previous and previous.kind == g.kind and previous.moves == g.moves and not previous.result then
        -- Keep the local selection while the position is unchanged.
        g.selected,g.targets = previous.selected,previous.targets
    end
    if previous and previous.kind == g.kind then g.historyEnd = previous.historyEnd end
    if g.historyEnd and g.historyEnd >= #g.history then g.historyEnd = nil end
    return g
end

local function promotionMove(g,from,to)
    local piece = g.cells[from]
    return g.kind == "chess" and piece and piece:upper() == "P" and (to <= 8 or to > 56)
end
B.promotionMove = promotionMove

-- Apply one player's command to the authoritative board. Returns ok, reason.
function B.command(g,side,command,opponentIsAI)
    if type(command) ~= "string" or (side ~= 1 and side ~= 2) then return false,"잘못된 요청입니다." end
    local kind,rest = command:match("^board:(%a+):?(.*)$")
    if not kind then return false,"잘못된 요청입니다." end
    local args = {}
    for value in rest:gmatch("[^:]+") do args[#args+1] = value end
    local a,b = tonumber(args[1]),tonumber(args[2])
    local size = g.w*g.h
    local function cell(v) return v and v%1 == 0 and v >= 1 and v <= size end
    if g.result then return false,"대국이 끝났습니다." end
    if kind == "resign" then
        B.win(g,3-side,B.games[g.kind].sides[side].." 기권")
        return true
    end
    if g.scoring then
        if kind == "mark" then
            if not cell(a) or not g.cells[a] then return false,"돌을 선택하세요." end
            B.markDead(g,a); g.scoreAgree = {}
            return true
        elseif kind == "score" then
            g.scoreAgree = g.scoreAgree or {}
            g.scoreAgree[side] = true
            -- Both players confirm the same dead-stone marks (an AI opponent agrees).
            if opponentIsAI or g.scoreAgree[3-side] then g.scoreAgree = nil; B.scoreGo(g) end
            return true
        elseif kind == "resume" then
            g.scoring,g.dead,g.passes,g.scoreAgree = nil,nil,0,nil
            return true
        end
        return false,"계가 중입니다."
    end
    if g.turn ~= side then return false,"상대 차례입니다." end
    if kind == "move" then
        if (g.kind ~= "chess" and g.kind ~= "janggi") or not cell(a) or not cell(b) then return false,"둘 수 없는 수입니다." end
        local piece = args[3]
        if promotionMove(g,a,b) then
            if not ({Q=true,R=true,B=true,N=true})[piece or ""] then return false,"승급할 말을 선택하세요." end
        else piece = nil end
        if not B.movePiece(g,a,b,piece) then return false,"둘 수 없는 수입니다." end
        return true
    elseif kind == "place" then
        if (g.kind ~= "go" and g.kind ~= "gomoku") or not cell(a) then return false,"둘 수 없는 곳입니다." end
        if not B.place(g,a) then return false,g.message or "둘 수 없는 곳입니다." end
        return true
    elseif kind == "pass" then
        if g.kind == "go" then B.passGo(g); return true end
        if g.kind == "janggi" then
            local before = g.moves
            B.rest(g)
            if g.moves == before then return false,"장군 상태에서는 쉴 수 없습니다." end
            return true
        end
    end
    return false,"알 수 없는 수입니다."
end

-- Never leave a half-applied board: errors and rejections restore it.
function B.tryCommand(g,side,command,opponentIsAI)
    local backup = {}
    for k,v in pairs(g) do backup[k] = (k == "search") and v or deep(v) end
    local ok,result,reason = pcall(B.command,g,side,command,opponentIsAI)
    if ok and result then return true end
    for k in pairs(g) do g[k] = nil end
    for k,v in pairs(backup) do g[k] = v end
    if not ok then return false,"보드 엔진 오류: "..tostring(result),true end
    return false,reason
end

local function historyPage(g,action)
    local last = g.historyEnd or #g.history
    if action == "board-history-prev" and last > B.historyRows then
        g.historyEnd = last-B.historyRows
    elseif action == "board-history-next" then
        local following = last+B.historyRows
        g.historyEnd = following < #g.history and following or nil
    end
end
B.historyPage = historyPage

-- Input on a room board. Selection and highlights are local; every rule
-- change is sent to the host as a command (the host's own input included).
function B.roomAction(app,action)
    local g,net = app.board,app.net
    local r = net and net.room
    if not g or not r then return end
    local function send(command)
        app.boardNotice = nil
        M.Multiplayer.command(app,"board:"..command)
    end
    if action == "board-history-prev" or action == "board-history-next" then historyPage(g,action); return end
    if action == "board-reset" then
        if M.Multiplayer.isHost(app) then M.Multiplayer.control(app,"board-lobby") end
        return
    end
    local side = g.mySide
    if not side or g.result then return end
    if action == "board-resign" then
        if app.confirmResign then app.confirmResign = nil; send("resign") else app.confirmResign = true end
        return
    end
    app.confirmResign = nil
    if net.pendingAction then return end
    local to = tonumber(action:match("^board%-cell:(%d+)$"))
    if to and (to < 1 or to > g.w*g.h) then return end
    if g.scoring then
        if to then send("mark:"..to)
        elseif action == "board-score" then send("score")
        elseif action == "board-resume" then send("resume") end
        return
    end
    if g.turn ~= side then return end
    if app.boardPromotion then
        local piece = action:match("^board%-promote:([QRBN])$")
        if piece then
            local p = app.boardPromotion
            app.boardPromotion,g.selected,g.targets = nil,nil,nil
            send("move:"..p.from..":"..p.to..":"..piece)
        elseif action == "board-promote-cancel" then app.boardPromotion = nil end
        return
    end
    if action == "board-pass" then send("pass"); return end
    if not to then return end
    if g.kind == "go" or g.kind == "gomoku" then
        if g.cells[to] then app.boardNotice = "이미 돌이 있습니다." else send("place:"..to) end
    elseif g.selected == to then g.selected,g.targets = nil,nil
    elseif B.side(g.cells[to]) == side then g.selected,g.targets,app.boardNotice = to,B.targets(g,to),nil
    elseif g.selected and g.targets and g.targets[to] then
        local from = g.selected
        if promotionMove(g,from,to) then app.boardPromotion = {from=from,to=to}
        else g.selected,g.targets = nil,nil; send("move:"..from..":"..to) end
    else app.boardNotice = g.selected and "표시된 칸으로 이동하세요." or "내 말을 먼저 선택하세요." end
end
