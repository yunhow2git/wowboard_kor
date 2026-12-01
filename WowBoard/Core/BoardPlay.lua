local _, M = ...
local B = M.BoardGames
local values = {P=2,N=5,B=5,E=3,A=3,R=12,C=7,Q=19,K=80}

local function practiceMove(g)
    if g.kind == "go" and g.passes == 1 then B.passGo(g); return end
    local best,source,destination = -math.huge,nil,nil
    for to=1,g.w*g.h do
        local x,y = B.xy(g,to)
        local center = math.abs(x-(g.w+1)/2)+math.abs(y-(g.h+1)/2)
        -- Rotate ties between turns without consuming the mahjong RNG.
        local bias = ((to*37+g.moves*13)%67)/100-center*.16
        if g.kind == "go" then
            if not g.cells[to] then
                local move = B.tryGo(g,to)
                if move and (move.neighbors < 3 or move.captures > 0) then
                    local value = move.captures*20 + math.min(move.liberties,4) + bias
                    if move.liberties == 1 then value = value-10 end
                    if value > best then best,destination = value,to end
                end
            end
        elseif g.kind == "gomoku" then
            if not g.cells[to] then
                local own,attack = B.lines(g,to,g.turn == 1 and "S" or "s")
                local opp,defend = B.lines(g,to,g.turn == 1 and "s" or "S")
                local value = math.max(attack,defend*.95)+bias
                if own >= 5 then value = 200000+bias
                elseif opp >= 5 then value = 100000+bias end
                if value > best then best,destination = value,to end
            end
        else
            for from=1,g.w*g.h do
                if B.side(g.cells[from]) == g.turn and B.legalPiece(g,from,to) then
                    local target = g.cells[to]
                    local value = (target and values[target:upper()]*10 or 0)+bias
                    local _,oldY = B.xy(g,from)
                    value = value+(y-oldY)*(g.turn == 1 and -.3 or .3)+((from*17+g.moves*7)%31)/100
                    if g.cells[from]:upper() == "P" then value = value+.2 end
                    if value > best then best,source,destination = value,from,to end
                end
            end
        end
    end
    if source then B.movePiece(g,source,destination,"Q")
    elseif destination then B.place(g,destination)
    elseif g.kind == "go" then B.passGo(g)
    elseif g.kind == "janggi" then B.rest(g) end
end

function B.update(g,dt)
    if g.mode ~= "ai" or g.turn == g.playerSide or g.result or g.scoring or g.resetting then return false end
    g.delay = (g.delay or 0)+dt
    if g.delay < .45 then return false end
    if g.promotion then B.promote(g,"Q")
    elseif g.difficulty == "hard" or g.difficulty == "mythic" then
        if not B.updateHard(g) then return false end
    else practiceMove(g) end
    g.delay = 0
    return true
end

local function newSoloBoard(app,kind,mode,side,difficulty)
    local board=B.new(kind,mode,side,difficulty)
    app.soloBoardCount=(app.soloBoardCount or 0)+1
    board.opponentSeed=tostring(app.seed)..":"..kind..":"..app.soloBoardCount
    return board
end

function B.action(app,action)
    if action == "board-mahjong" then
        if app.board then app.board.resetting = nil end
        app.page = "table"
        return
    end
    local kind = action:match("^board%-open:(%a+)$")
    if kind and B.games[kind] then
        if app.board then app.board.resetting = nil end
        app.boards = app.boards or {}
        app.boards[kind] = app.boards[kind] or newSoloBoard(app,kind)
        app.board,app.page = app.boards[kind],"board"
        return
    end
    if app.page ~= "board" then return end
    local g = app.board
    if g.resetting then
        if action == "board-reset-yes" then
            app.board = newSoloBoard(app,g.kind,g.mode,g.resetSide,g.resetDifficulty)
            app.boards[g.kind] = app.board
        elseif action == "board-reset-no" then g.resetting = nil end
        local side = action:match("^board%-side:([12])$")
        if side then g.resetSide = tonumber(side) end
        local level = action:match("^board%-difficulty:(%a+)$")
        if B.difficultyNames[level] then g.resetDifficulty = level end
        return
    end
    if action == "board-reset" then
        g.resetting,g.resetSide,g.resetDifficulty = true,g.playerSide,g.difficulty or "easy"
        return
    end
    if action == "board-history-prev" or action == "board-history-next" then
        local last = g.historyEnd or #g.history
        if action == "board-history-prev" and last>B.historyRows then
            g.historyEnd = last-B.historyRows
        elseif action == "board-history-next" then
            local following = last+B.historyRows
            g.historyEnd = following < #g.history and following or nil
        end
        return
    end
    local mode = action:match("^board%-mode:(%a+)$")
    if mode == "ai" or mode == "local" then
        g.mode,g.selected,g.targets,g.delay,g.search = mode,nil,nil,0,nil
        return
    end
    if g.result then return end
    local to = tonumber(action:match("^board%-cell:(%d+)$"))
    if to and (to < 1 or to > g.w*g.h) then return end
    if g.scoring then
        if to then B.markDead(g,to)
        elseif action == "board-score" then B.scoreGo(g)
        elseif action == "board-resume" then g.scoring,g.dead,g.passes = nil,nil,0 end
        return
    end
    if g.turn ~= g.playerSide and g.mode == "ai" then return end
    if g.promotion then
        B.promote(g,action:match("^board%-promote:([QRBN])$"))
    elseif action == "board-pass" then
        if g.kind == "go" then B.passGo(g)
        elseif g.kind == "janggi" then B.rest(g) end
    elseif to then
        if g.kind == "go" or g.kind == "gomoku" then B.place(g,to)
        elseif g.selected == to then g.selected,g.targets = nil,nil
        elseif B.side(g.cells[to]) == g.turn then g.selected,g.targets,g.message = to,B.targets(g,to),nil
        elseif g.selected and g.targets[to] then B.movePiece(g,g.selected,to)
        else g.message = g.selected and "표시된 칸으로 이동하세요." or "내 말을 먼저 선택하세요." end
    end
end
