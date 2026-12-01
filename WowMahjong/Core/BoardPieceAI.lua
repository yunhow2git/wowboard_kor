local _, M = ...
local B = M.BoardGames

-- Garbochess-JS piece-square evaluation, oriented for White. See BOARD-AI-LICENSES.txt.
local squareBonus = {
    P={
        0, 0, 0, 0, 0, 0, 0, 0,
        -25, 105, 135, 270, 270, 135, 105, -25,
        -80, 0, 30, 176, 176, 30, 0, -80,
        -85, -5, 25, 175, 175, 25, -5, -85,
        -90, -10, 20, 125, 125, 20, -10, -90,
        -95, -15, 15, 75, 75, 15, -15, -95,
        -100, -20, 10, 70, 70, 10, -20, -100,
        0, 0, 0, 0, 0, 0, 0, 0,
    },
    N={
        -200, -100, -50, -50, -50, -50, -100, -200,
        -100, 0, 0, 0, 0, 0, 0, -100,
        -50, 0, 60, 60, 60, 60, 0, -50,
        -50, 0, 30, 60, 60, 30, 0, -50,
        -50, 0, 30, 60, 60, 30, 0, -50,
        -50, 0, 30, 30, 30, 30, 0, -50,
        -100, 0, 0, 0, 0, 0, 0, -100,
        -200, -50, -25, -25, -25, -25, -50, -200,
    },
    B={
        -50, -50, -25, -10, -10, -25, -50, -50,
        -50, -25, -10, 0, 0, -10, -25, -50,
        -25, -10, 0, 25, 25, 0, -10, -25,
        -10, 0, 25, 40, 40, 25, 0, -10,
        -10, 0, 25, 40, 40, 25, 0, -10,
        -25, -10, 0, 25, 25, 0, -10, -25,
        -50, -25, -10, 0, 0, -10, -25, -50,
        -50, -50, -25, -10, -10, -25, -50, -50,
    },
    R={
        -60, -30, -10, 20, 20, -10, -30, -60,
        40, 70, 90, 120, 120, 90, 70, 40,
        -60, -30, -10, 20, 20, -10, -30, -60,
        -60, -30, -10, 20, 20, -10, -30, -60,
        -60, -30, -10, 20, 20, -10, -30, -60,
        -60, -30, -10, 20, 20, -10, -30, -60,
        -60, -30, -10, 20, 20, -10, -30, -60,
        -60, -30, -10, 20, 20, -10, -30, -60,
    },
    K={
        50, 150, -25, -125, -125, -25, 150, 50,
        50, 150, -25, -125, -125, -25, 150, 50,
        50, 150, -25, -125, -125, -25, 150, 50,
        50, 150, -25, -125, -125, -25, 150, 50,
        50, 150, -25, -125, -125, -25, 150, 50,
        50, 150, -25, -125, -125, -25, 150, 50,
        50, 150, -25, -125, -125, -25, 150, 50,
        150, 250, 75, -25, -25, 75, 250, 150,
    },
}

local AI = B.hardAI
local material = {
    chess={P=800,N=3350,B=3450,R=5000,Q=9750,K=600000},
    janggi={P=200,N=500,E=300,A=300,R=1300,C=700,K=600000},
}
local function positional(g,kind,side,to)
    local x,y = B.xy(g,to)
    if side == 2 then y = g.h+1-y end
    if g.kind == "chess" then
        local weights = squareBonus[kind]
        return weights and weights[(y-1)*8+x] or 0
    end
    if kind == "K" or kind == "A" then return -4*math.abs(5-x) end
    return (10-y)*(kind=="P" and 11 or 4) - 4*math.abs(5-x)
end

local function evaluate(g,depth)
    if g.result then
        if g.result == "무승부" then return 0 end
        return -1000000-depth
    end
    local score = 0
    for to,piece in pairs(g.cells) do
        local side,kind = B.side(piece),piece:upper()
        local value = material[g.kind][kind]+positional(g,kind,side,to)
        score = score+(side==g.turn and value or -value)
    end
    return score
end

local function candidates(g,tick,capturesOnly)
    local moves,values = {},material[g.kind]
    for from=1,g.w*g.h do
        local piece = g.cells[from]
        if B.side(piece)==g.turn then
            local kind = piece:upper()
            local old = positional(g,kind,g.turn,from)
            for to=1,g.w*g.h do
                if (not capturesOnly or g.cells[to] or (kind=="P" and g.ep==to)) and B.legalPiece(g,from,to) then
                    local victim = g.cells[to]
                    local priority = positional(g,kind,g.turn,to)-old
                    if victim then priority = priority+values[victim:upper()]*16-values[kind]/1000 end
                    if g.kind == "chess" and kind == "P" then
                        if g.ep == to then priority = priority+values.P*16 end
                        if to<=8 or to>56 then priority = priority+values.Q end
                    end
                    moves[#moves+1]={from=from,to=to,priority=priority}
                end
            end
            tick()
        end
    end
    table.sort(moves,function(a,b)
        if a.priority ~= b.priority then return a.priority>b.priority end
        if a.from ~= b.from then return a.from<b.from end
        return a.to<b.to
    end)
    if g.kind=="janggi" and not capturesOnly and not B.inCheck(g,g.turn) then
        local pass = {}
        if g.bikjang or g.passes>0 then table.insert(moves,1,pass) else moves[#moves+1]=pass end
    end
    return moves
end

-- Garbochess QSearch: at a tactical horizon compare standing pat with
-- captures, or consider legal evasions when the side to move is in check.
local function quiescence(g,alpha,beta,remaining,tick)
    local score=evaluate(g,0)
    if g.result or remaining==0 then return score end
    if g.check then score=-math.huge end
    if score>=beta then return score end
    alpha=math.max(alpha,score)
    local moves=candidates(g,tick,not g.check)
    for _,move in ipairs(moves) do
        local child=AI.position(g)
        B.movePiece(child,move.from,move.to,"Q")
        local value=-quiescence(child,-beta,-alpha,remaining-1,tick)
        score=math.max(score,value)
        alpha=math.max(alpha,score)
        tick()
        if alpha>=beta then break end
    end
    return score
end

-- easyAI's copy/move/switch/negate recurrence. B.movePiece also switches the
-- side and adjudicates checks, promotion, castling, repetition and draws.
local function negamax(g,depth,alpha,beta,tick)
    if g.result then return evaluate(g,depth) end
    if depth==0 then
        if g.kind=="chess" then return quiescence(g,alpha,beta,2,tick) end
        return evaluate(g,depth)
    end
    local moves = candidates(g,tick)
    local best,choice = -math.huge,nil
    local width = depth==3 and #moves or (depth==2 and 10 or 6)
    for i=1,math.min(width,#moves) do
        local move = moves[i]
        local child = AI.position(g)
        if move.from then B.movePiece(child,move.from,move.to,"Q") else B.rest(child) end
        local score = -negamax(child,depth-1,-beta,-alpha,tick)
        if score>best then best,choice=score,move end
        alpha = math.max(alpha,score)
        tick()
        if alpha>=beta or best>=1000000+depth-1 then break end
    end
    return best,choice
end

local function choosePiece(g,tick)
    local _,choice = negamax(g,3,-math.huge,math.huge,tick)
    return choice
end

AI.chess,AI.janggi = choosePiece,choosePiece

-- Reuse ordered legal moves across transpositions. Scores still follow the
-- actual path, including repetition, consecutive passes and bikjang.
function B.mythicAI.janggi(root,tick)
    local cache,visited,limit = {},0,2400
    local function search(g,depth,extra,alpha,beta,isRoot)
        visited=visited+1
        tick()
        if visited>limit then return nil end
        if g.result then return evaluate(g,depth+extra) end
        local extend=depth==0
        local best,choice=-math.huge,nil
        if extend then
            local static=evaluate(g,0)
            if extra==0 then return static end
            -- A checked general has to move or interpose. Otherwise only
            -- continue a material exchange, including captures over screens.
            if not g.check then
                best=static
                alpha=math.max(alpha,static)
                if alpha>=beta then return static end
            end
        end
        local capturesOnly=extend and not g.check
        local key=B.position(g)..g.turn..":"..g.passes..(capturesOnly and "c" or "a")
        local entry=cache[key]
        if not entry then
            entry={moves=candidates(g,tick,capturesOnly)}
            cache[key]=entry
        end
        local moves=entry.moves
        local width=(isRoot or g.check or extend) and #moves or math.min(10,#moves)
        local first,bestIndex=entry.preferred or 1,nil
        for i=1,width do
            local index=i==1 and first or (i==first and 1 or i)
            local move=moves[index]
            local child=AI.position(g)
            if move.from then B.movePiece(child,move.from,move.to) else B.rest(child) end
            local reply=search(child,math.max(0,depth-1),extend and extra-1 or extra,-beta,-alpha,false)
            if not reply then return nil end
            if -reply>best then best,choice,bestIndex=-reply,move,index end
            alpha=math.max(alpha,best)
            if alpha>=beta then break end
        end
        if bestIndex then entry.preferred=bestIndex end
        return best,choice
    end
    local best
    for depth=1,4 do
        local _,move=search(root,depth,3,-math.huge,math.huge,true)
        if not move then break end
        best=move
    end
    return best or choosePiece(root,tick)
end
