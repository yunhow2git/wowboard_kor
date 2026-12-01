local _, M = ...
local B = M.BoardGames
local directions = {{1,0},{0,1},{1,1},{1,-1}}
local adjacent = {{1,0},{-1,0},{0,1},{0,-1}}

local function run(g,x,y,dx,dy,stone)
    local n = 0
    x,y = x+dx,y+dy
    while B.index(g,x,y) and g.cells[B.index(g,x,y)] == stone do
        n = n+1
        x,y = x+dx,y+dy
    end
    return n,B.index(g,x,y) and not g.cells[B.index(g,x,y)]
end

-- Also used to rank immediate threats for the practice opponent.
function B.lines(g,to,stone)
    local x,y = B.xy(g,to)
    local longest,value = 0,0
    for _,dir in ipairs(directions) do
        local a,openA = run(g,x,y,dir[1],dir[2],stone)
        local b,openB = run(g,x,y,-dir[1],-dir[2],stone)
        local length = a+b+1
        longest = math.max(longest,length)
        value = value+6^math.min(5,length)*((openA and 1 or 0)+(openB and 1 or 0))
    end
    return longest,value
end

-- Flood a connected string (or an empty region) and inspect its boundary.
local function group(g,cells,start,libertyPoints)
    local points,seen,liberties,border = {start},{[start]=true},0,{}
    local stone = cells[start]
    local cursor,lastLiberty = 1,nil
    while cursor <= #points do
        local x,y = B.xy(g,points[cursor])
        cursor = cursor+1
        for _,dir in ipairs(adjacent) do
            local at = B.index(g,x+dir[1],y+dir[2])
            if at and not seen[at] then
                seen[at] = true
                if cells[at] == stone then points[#points+1] = at
                elseif cells[at] then border[cells[at]] = true
                else
                    liberties,lastLiberty = liberties+1,at
                    if libertyPoints then libertyPoints[#libertyPoints+1]=at end
                end
            end
        end
    end
    return points,liberties,border,lastLiberty
end

B.stoneGroup = group

function B.tryGo(g,to)
    if g.cells[to] then return nil,"이미 돌이 있습니다." end
    local cells = {}
    for at,stone in pairs(g.cells) do cells[at] = stone end
    local stone = g.turn == 1 and "S" or "s"
    cells[to] = stone
    local x,y = B.xy(g,to)
    local captures,neighbors = 0,0
    for _,dir in ipairs(adjacent) do
        local at = B.index(g,x+dir[1],y+dir[2])
        if at and cells[at] then
            if cells[at] == stone then neighbors = neighbors+1
            else
                local stones,libs = group(g,cells,at)
                if libs == 0 then
                    for _,i in ipairs(stones) do cells[i] = nil end
                    captures = captures+#stones
                end
            end
        end
    end
    local _,libs = group(g,cells,to)
    if libs == 0 then return nil,"자충수는 둘 수 없습니다." end
    local key = B.position({w=g.w,h=g.h,cells=cells})
    if g.repeats[key] then return nil,"이미 나온 판 모양입니다. 다른 곳에 두세요." end
    return {cells=cells, key=key, captures=captures, liberties=libs, neighbors=neighbors}
end

function B.place(g,to)
    if g.result or g.scoring or to < 1 or to > g.w*g.h then return false end
    if g.cells[to] then g.message = "이미 돌이 있습니다."; return false end
    if g.kind == "go" then
        local move,err = B.tryGo(g,to)
        if not move then g.message = err; return false end
        g.cells,g.repeats[move.key] = move.cells,true
        g.captured[g.turn] = g.captured[g.turn]+move.captures
    else
        local stone = g.turn == 1 and "S" or "s"
        g.cells[to] = stone
        local longest = B.lines(g,to,stone)
        if longest >= 5 then B.win(g,g.turn,"다섯 돌 연결")
        elseif g.moves+1 == g.w*g.h then B.win(g,nil,"빈 교차점이 없습니다.") end
    end
    local reason = g.result and g.message
    B.advance(g,to)
    g.message,g.passes = reason,0
    return true
end

function B.passGo(g)
    if g.result or g.scoring then return end
    g.passes = g.passes+1
    B.advance(g)
    if g.passes == 2 then g.scoring,g.dead = true,{}
    else g.message = "한 수 쉬었습니다." end
end

function B.markDead(g,to)
    if not g.scoring or not g.cells[to] then return end
    local stones = group(g,g.cells,to)
    local mark = not g.dead[to]
    for _,i in ipairs(stones) do g.dead[i] = mark end
end

function B.scoreGo(g)
    if not g.scoring then return end
    for i,dead in pairs(g.dead) do if dead then g.cells[i] = nil end end
    local points,seen = {0,7.5},{}
    for i=1,g.w*g.h do
        local side = B.side(g.cells[i])
        if side then points[side] = points[side]+1
        elseif not seen[i] then
            local area,_,border = group(g,g.cells,i)
            for _,at in ipairs(area) do seen[at] = true end
            if border.S ~= border.s then
                side = border.S and 1 or 2
                points[side] = points[side]+#area
            end
        end
    end
    g.scoring,g.dead = nil,nil
    B.win(g,points[1] > points[2] and 1 or 2,"흑 "..points[1].."점  /  백 "..points[2].."점")
end
