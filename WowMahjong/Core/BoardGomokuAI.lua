local _, M = ...
local B = M.BoardGames
local directions = {{1,0},{0,1},{1,1},{1,-1}}
local stones = {"S","s"}
local scores = {10,100,1000,10000}

-- lunatikek/Gomoku: count open ends, rank points within two intersections,
-- then search both replies with alpha-beta. Only changed lines need rescoring.
local function pattern(length,ends)
    if length>=5 then return 100000 end
    if length==0 or ends==0 then return 0 end
    return scores[length]*(ends==2 and 5 or 1)
end

local function ray(g,x,y,dx,dy,stone)
    local length = 0
    while true do
        x,y = x+dx,y+dy
        local at = B.index(g,x,y)
        if not at or g.cells[at]~=stone then return length,(at and not g.cells[at]) and 1 or 0 end
        length = length+1
    end
end

local function valueAt(g,x,y,stone)
    local gain,blocked,win = 0,0,false
    for _,dir in ipairs(directions) do
        local a,left = ray(g,x,y,dir[1],dir[2],stone)
        local b,right = ray(g,x,y,-dir[1],-dir[2],stone)
        local before = pattern(a,1+left)+pattern(b,1+right)
        gain = gain+pattern(1+a+b,left+right)-before
        blocked = blocked+before-pattern(a,left)-pattern(b,right)
        if a+b>=4 then win=true end
    end
    return gain,blocked,win
end

local function candidates(g,side,tick)
    local nearby,moves = {},{}
    for at in pairs(g.cells) do
        local x,y = B.xy(g,at)
        for ny=math.max(1,y-2),math.min(g.h,y+2) do
            for nx=math.max(1,x-2),math.min(g.w,x+2) do
                local to = (ny-1)*g.w+nx
                if not g.cells[to] then nearby[to]=true end
            end
        end
    end
    for to in pairs(nearby) do
        local x,y = B.xy(g,to)
        local own,ownBlock,win = valueAt(g,x,y,stones[side])
        local enemy,enemyBlock,threat = valueAt(g,x,y,stones[3-side])
        local gain = own+enemyBlock
        local priority = math.max(gain,enemy+ownBlock)
        if win then priority=2000000 elseif threat then priority=1000000 end
        moves[#moves+1]={to=to,priority=priority,gain=gain,win=win,threat=threat}
        if #moves%8==0 then tick() end
    end
    table.sort(moves,function(a,b)
        if a.priority==b.priority then return a.to<b.to end
        return a.priority>b.priority
    end)
    return moves
end

local function search(g,side,depth,alpha,beta,score,tick)
    if depth==0 then return score end
    local moves = candidates(g,side,tick)
    if #moves==0 then return 0 end
    if moves[1].win then return 10000000+depth,moves[1] end
    local best,choice = -math.huge,nil
    for i=1,math.min(depth==4 and 12 or 6,#moves) do
        local move = moves[i]
        if moves[1].threat and not move.threat then break end
        g.cells[move.to] = stones[side]
        local value = -search(g,3-side,depth-1,-beta,-alpha,-score-move.gain,tick)
        g.cells[move.to] = nil
        if value>best then best,choice=value,move end
        alpha=math.max(alpha,value)
        if alpha>=beta then break end
    end
    return best,choice
end

function B.hardAI.gomoku(g,tick)
    if not next(g.cells) then return {to=B.index(g,8,8)} end
    local _,choice = search(g,g.turn,4,-math.huge,math.huge,0,tick)
    return choice
end

-- Every five-cell window containing three friendly stones and two holes
-- supplies two potential forcing fours, including broken and crossing fours.
local linesBySize={}
local function windows(g)
    if linesBySize[g.w] then return linesBySize[g.w] end
    local lines={}
    for at=1,g.w*g.h do
        local x,y=B.xy(g,at)
        for _,dir in ipairs(directions) do
            local dx,dy=dir[1],dir[2]
            if B.index(g,x+4*dx,y+4*dy) then
                local step=dx+dy*g.w
                lines[#lines+1]={at,at+step,at+2*step,at+3*step,at+4*step}
            end
        end
    end
    linesBySize[g.w]=lines
    return lines
end

local function threats(g,side,tick)
    local wins,enemyWins,fours={},{},{}
    local function addFour(to,reply)
        if not fours[to] then fours[to]=reply
        elseif fours[to]~=reply then fours[to]=0 end -- two distinct winning points
    end
    for i,line in ipairs(windows(g)) do
        local own,enemy,a,b=0,0,nil,nil
        for j=1,5 do
            local at=line[j]
            local piece=g.cells[at]
            if piece==stones[side] then own=own+1
            elseif piece then enemy=enemy+1
            elseif not a then a=at else b=at end
        end
        if own==4 and enemy==0 then wins[a]=true
        elseif enemy==4 and own==0 then enemyWins[a]=true
        elseif own==3 and enemy==0 then addFour(a,b); addFour(b,a) end
        if i%48==0 then tick() end
    end
    return wins,enemyWins,fours
end

local function forcedFour(g,side,plies,budget,tick)
    if budget.left<=0 then return nil end
    budget.left=budget.left-1
    local wins,enemyWins,fours=threats(g,side,tick)
    local win=next(wins)
    if win then return win end
    if plies<3 then return nil end
    local block=next(enemyWins)
    if block and next(enemyWins,block) then return nil end
    for to,reply in pairs(fours) do
        if not block or to==block then
            if reply==0 then return to end
            g.cells[to],g.cells[reply]=stones[side],stones[3-side]
            local continuation=forcedFour(g,side,plies-2,budget,tick)
            g.cells[to],g.cells[reply]=nil,nil
            if continuation then return to end
        end
    end
end

function B.mythicAI.gomoku(g,tick)
    if not next(g.cells) then return {to=B.index(g,8,8)} end
    local to=forcedFour(g,g.turn,9,{left=180},tick)
    if to then return {to=to} end
    local threat=forcedFour(g,3-g.turn,9,{left=180},tick)
    if threat then
        local moves=candidates(g,g.turn,tick)
        -- Try both direct blocks and counter-threats in positional order.
        for i=1,math.min(#moves,12) do
            local at=moves[i].to
            g.cells[at]=stones[g.turn]
            local budget={left=60}
            local stillWins=forcedFour(g,3-g.turn,9,budget,tick)
            g.cells[at]=nil
            if not stillWins and budget.left>0 then return {to=at} end
        end
        return {to=threat}
    end
    return B.hardAI.gomoku(g,tick)
end
