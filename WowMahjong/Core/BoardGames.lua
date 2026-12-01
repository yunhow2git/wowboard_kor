local _, M = ...
local B = {}
M.BoardGames = B

B.order = {"chess", "go", "gomoku", "janggi"}
B.games = {
    chess = {name="체스", width=8, height=8, sides={"백", "흑"}},
    go = {name="바둑", width=19, height=19, sides={"흑", "백"}},
    gomoku = {name="오목", width=15, height=15, sides={"흑", "백"}},
    janggi = {name="장기", width=9, height=10, sides={"초", "한"}},
}

-- Uppercase pieces belong to the first player, lowercase to the second.
function B.side(piece)
    if piece then return piece == piece:upper() and 1 or 2 end
end

function B.index(g, x, y)
    if x >= 1 and x <= g.w and y >= 1 and y <= g.h then return (y-1)*g.w+x end
end

function B.xy(g, i)
    return (i-1)%g.w+1, math.floor((i-1)/g.w)+1
end

function B.position(g)
    local cells = {}
    for i=1,g.w*g.h do cells[i] = g.cells[i] or "." end
    return table.concat(cells)
end

function B.columns(g)
    return g.kind == "go" and "ABCDEFGHJKLMNOPQRST" or "ABCDEFGHIJKLMNO"
end

function B.coordinate(g, at)
    local x,y = B.xy(g,at)
    return B.columns(g):sub(x,x)..(g.h-y+1)
end

B.historyRows = 4
B.difficultyNames = {easy="일반",hard="영웅",mythic="신화"}
B.difficultyOrder = {"easy","hard","mythic"}

function B.new(kind, mode, playerSide, difficulty)
    local spec = assert(B.games[kind])
    local g = {kind=kind, mode=mode or "ai", difficulty=B.difficultyNames[difficulty] and difficulty or "easy", w=spec.width, h=spec.height,
        cells={}, turn=1, playerSide=playerSide or 1, moves=0, history={}, passes=0, repeats={}, captured={0,0}}
    local rows
    if kind == "chess" then
        rows = {"rnbqkbnr", "pppppppp", "", "", "", "", "PPPPPPPP", "RNBQKBNR"}
        g.castle = {K=true,Q=true,k=true,q=true}
    elseif kind == "janggi" then
        rows = {"rnea.aenr", "....k", ".c.....c", "p.p.p.p.p", "", "",
            "P.P.P.P.P", ".C.....C", "....K", "RNEA.AENR"}
    end
    for y,row in ipairs(rows or {}) do
        for x=1,#row do
            local piece = row:sub(x,x)
            if piece ~= "." then g.cells[B.index(g,x,y)] = piece end
        end
    end
    if kind == "chess" or kind == "janggi" then B.recordPosition(g) end
    if kind == "go" then g.repeats[B.position(g)] = true end
    return g
end

function B.advance(g, to, from, promotion)
    g.moves = g.moves+1
    g.history[g.moves] = {side=g.turn, from=from, to=to, promotion=promotion}
    g.last = to
    g.turn = 3-g.turn
    g.selected, g.targets, g.message = nil, nil, nil
end

function B.win(g, side, reason)
    g.winnerSide = side
    g.result = side and (B.games[g.kind].sides[side].." 승리") or "무승부"
    g.message = reason
end

function B.outcome(g)
    if not g.result then return nil end
    if not g.winnerSide then return "draw" end
    return g.winnerSide == g.playerSide and "win" or "loss"
end
