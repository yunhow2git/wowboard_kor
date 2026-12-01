local _, M = ...
local B = M.BoardGames
local abs = math.abs
local function sign(v) return v == 0 and 0 or (v > 0 and 1 or -1) end

local function palace(x,y)
    if x >= 4 and x <= 6 then
        if y <= 3 then return 2 elseif y >= 8 then return 1 end
    end
end

local function palaceLine(x,y,tx,ty)
    local p = palace(x,y)
    if not p or palace(tx,ty) ~= p or abs(x-tx) ~= abs(y-ty) then return false end
    local mid = p == 1 and 9 or 2
    return abs(x-5) == abs(y-mid) and abs(tx-5) == abs(ty-mid)
end

local function path(g,x,y,tx,ty)
    local dx,dy = sign(tx-x),sign(ty-y)
    local count,screen = 0,nil
    x,y = x+dx,y+dy
    while x ~= tx or y ~= ty do
        local piece = g.cells[B.index(g,x,y)]
        if piece then count,screen = count+1,piece:upper() end
        x,y = x+dx,y+dy
    end
    return count,screen
end

-- Tests a single piece's geometry. Self-check and castling are handled separately.
local function reaches(g,from,to,attack)
    if from == to then return false end
    local piece,target = g.cells[from],g.cells[to]
    local side,kind = B.side(piece),piece:upper()
    local x,y = B.xy(g,from)
    local tx,ty = B.xy(g,to)
    local dx,dy = tx-x,ty-y
    local ax,ay = abs(dx),abs(dy)
    local forward = side == 1 and -1 or 1
    local straight,diagonal = dx == 0 or dy == 0, ax == ay
    if g.kind == "chess" then
        if kind == "P" then
            if ax == 1 then return dy == forward and (attack or target or to == g.ep) end
            if attack or dx ~= 0 or target then return false end
            return dy == forward or (y == (side == 1 and 7 or 2) and dy == 2*forward
                and not g.cells[B.index(g,x,y+forward)])
        elseif kind == "K" then return math.max(ax,ay) == 1
        elseif kind == "N" then return ax*ay == 2
        elseif kind == "B" then return diagonal and path(g,x,y,tx,ty) == 0
        elseif kind == "R" then return straight and path(g,x,y,tx,ty) == 0
        else return (straight or diagonal) and path(g,x,y,tx,ty) == 0 end
    end
    local palaceDiagonal = palaceLine(x,y,tx,ty)
    if kind == "K" or kind == "A" then
        return palace(tx,ty) == side and math.max(ax,ay) == 1 and (straight or palaceDiagonal)
    elseif kind == "P" then
        return (ax == 1 and dy == 0) or (dy == forward and (dx == 0 or (ax == 1 and palaceDiagonal)))
    elseif kind == "N" or kind == "E" then
        local long = kind == "N" and 2 or 3
        if math.max(ax,ay) ~= long or math.min(ax,ay) ~= long-1 then return false end
        local legX = x + (ax > ay and sign(dx) or 0)
        local legY = y + (ay > ax and sign(dy) or 0)
        if g.cells[B.index(g,legX,legY)] then return false end
        return kind == "N" or not g.cells[B.index(g,legX+sign(dx),legY+sign(dy))]
    elseif straight or palaceDiagonal then
        local count,screen = path(g,x,y,tx,ty)
        if kind == "R" then return count == 0 end
        return count == 1 and screen ~= "C" and (not target or target:upper() ~= "C")
    end
    return false
end

local function king(g,side)
    local wanted = side == 1 and "K" or "k"
    for i,piece in pairs(g.cells) do if piece == wanted then return i end end
end

function B.inCheck(g,side)
    local square = king(g,side)
    for i,piece in pairs(g.cells) do
        if B.side(piece) ~= side and reaches(g,i,square,true) then return true end
    end
    return false
end

local function special(g,from,to)
    local piece = g.cells[from]:upper()
    if g.kind == "chess" then
        if piece == "P" and to == g.ep then return to+(g.turn == 1 and g.w or -g.w) end
        if piece == "K" and abs(to-from) == 2 then
            return nil,to > from and from+3 or from-4,(to+from)/2
        end
    end
end

local function safeAfter(g,from,to)
    local removed,rook,dest = special(g,from,to)
    local cells,source,target = g.cells,g.cells[from],g.cells[to]
    local taken = cells[removed]
    if removed then cells[removed] = nil end
    if rook then cells[dest],cells[rook] = cells[rook],nil end
    cells[to],cells[from] = source,nil
    local safe = not B.inCheck(g,g.turn)
    cells[from],cells[to] = source,target
    if removed then cells[removed] = taken end
    if rook then cells[rook],cells[dest] = cells[dest],nil end
    return safe
end

local function canCastle(g,from,to)
    if g.kind ~= "chess" or g.cells[from]:upper() ~= "K" or abs(to-from) ~= 2 then return false end
    local home = g.turn == 1 and 61 or 5
    if from ~= home then return false end
    local right = to > from and "K" or "Q"
    if not g.castle[g.turn == 1 and right or right:lower()] then return false end
    local step = sign(to-from)
    local rook = step == 1 and home+3 or home-4
    if g.cells[rook] ~= (g.turn == 1 and "R" or "r") then return false end
    for i=home+step,rook-step,step do if g.cells[i] then return false end end
    return not B.inCheck(g,g.turn) and safeAfter(g,home,home+step)
end

function B.legalPiece(g,from,to)
    local piece,target = g.cells[from],g.cells[to]
    if B.side(piece) ~= g.turn or B.side(target) == g.turn or (target and target:upper() == "K") then return false end
    return (reaches(g,from,to) or canCastle(g,from,to)) and safeAfter(g,from,to)
end

function B.targets(g,from)
    local moves = {}
    for to=1,g.w*g.h do if B.legalPiece(g,from,to) then moves[to] = true end end
    return moves
end

local function hasMove(g)
    for from=1,g.w*g.h do
        if B.side(g.cells[from]) == g.turn then
            for to=1,g.w*g.h do if B.legalPiece(g,from,to) then return true end end
        end
    end
    return false
end

function B.facing(g)
    local a,b = king(g,1),king(g,2)
    local x,y = B.xy(g,a)
    local tx,ty = B.xy(g,b)
    return x == tx and path(g,x,y,tx,ty) == 0
end

function B.recordPosition(g)
    local key = B.position(g)..g.turn
    if g.castle then
        for _,r in ipairs({"K","Q","k","q"}) do if g.castle[r] then key = key..r end end
        if g.ep then
            local behind = g.ep+(g.turn == 1 and g.w or -g.w)
            for _,from in ipairs({behind-1,behind+1}) do
                if g.cells[from] == (g.turn == 1 and "P" or "p") and B.legalPiece(g,from,g.ep) then
                    key = key..g.ep
                    break
                end
            end
        end
    end
    g.repeats[key] = (g.repeats[key] or 0)+1
    return g.repeats[key]
end

local function insufficient(g)
    local minor,bishopColor,knights = 0,nil,0
    for i,piece in pairs(g.cells) do
        local kind = piece:upper()
        if kind == "B" then
            local x,y = B.xy(g,i)
            local color = (x+y)%2
            if bishopColor and bishopColor ~= color then return false end
            bishopColor,minor = color,minor+1
        elseif kind == "N" then knights,minor = knights+1,minor+1
        elseif kind ~= "K" then return false end
    end
    return minor <= 1 or knights == 0
end

local function finishMove(g,to,from,promotion)
    B.advance(g,to,from,promotion)
    g.check = B.inCheck(g,g.turn)
    if g.check and not hasMove(g) then
        B.win(g,3-g.turn,g.kind == "chess" and "체크메이트" or "외통장군")
    elseif g.kind == "chess" and not g.check and not hasMove(g) then
        B.win(g,nil,"스테일메이트")
    elseif g.kind == "chess" and insufficient(g) then
        B.win(g,nil,"체크메이트할 기물이 없습니다.")
    elseif B.recordPosition(g) >= 3 then
        B.win(g,nil,"동일 국면 3회")
    elseif g.kind == "chess" and g.quiet >= 100 then
        B.win(g,nil,"50수 무승부")
    end
end

local corners = {[1]="q",[8]="k",[57]="Q",[64]="K"}
function B.movePiece(g,from,to,promotion)
    if g.result or g.promotion or not B.legalPiece(g,from,to) then return false end
    local cells,piece,captured = g.cells,g.cells[from],g.cells[to]
    local removed,rook,dest = special(g,from,to)
    if removed then cells[removed] = nil end
    if rook then cells[dest],cells[rook] = cells[rook],nil end
    cells[to],cells[from] = piece,nil
    if g.kind == "chess" then
        if corners[from] then g.castle[corners[from]] = nil end
        if corners[to] then g.castle[corners[to]] = nil end
        if piece:upper() == "K" then
            g.castle[g.turn == 1 and "K" or "k"] = nil
            g.castle[g.turn == 1 and "Q" or "q"] = nil
        end
        g.ep = piece:upper() == "P" and abs(to-from) == 16 and (to+from)/2 or nil
        g.quiet = (piece:upper() == "P" or captured) and 0 or (g.quiet or 0)+1
        if piece:upper() == "P" and (to <= 8 or to > 56) then
            g.promotion,g.promotionFrom,g.selected,g.targets = to,from,nil,nil
            if promotion then B.promote(g,promotion) end
            return true
        end
    else
        g.bikjang = B.facing(g)
    end
    g.passes = 0
    finishMove(g,to,from)
    return true
end

function B.promote(g,piece)
    local to = g.promotion
    if not to or not ({Q=true,R=true,B=true,N=true})[piece] then return end
    g.cells[to] = g.turn == 1 and piece or piece:lower()
    local from = g.promotionFrom
    g.promotion,g.promotionFrom = nil,nil
    finishMove(g,to,from,piece)
end

function B.rest(g)
    if g.result or B.inCheck(g,g.turn) then return end
    g.passes = g.passes+1
    B.advance(g)
    if g.bikjang then B.win(g,nil,"빅장 수락")
    elseif g.passes >= 2 then B.win(g,nil,"양측 한 수 쉼")
    elseif B.recordPosition(g) >= 3 then B.win(g,nil,"동일 국면 3회") end
end
