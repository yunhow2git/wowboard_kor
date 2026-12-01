local _, M = ...
local B = M.BoardGames
local directions = {{1,0},{-1,0},{0,1},{0,-1}}

local function atari(g,tick)
    local seen,saves,captures = {},{},{}
    for at,stone in pairs(g.cells) do
        if not seen[at] then
            local group,liberties,_,liberty = B.stoneGroup(g,g.cells,at)
            for _,member in ipairs(group) do seen[member]=true end
            if liberties==1 then
                local targets = B.side(stone)==g.turn and saves or captures
                targets[liberty]=(targets[liberty] or 0)+#group
            end
            tick()
        end
    end
    return saves,captures
end

local function eye(g,x,y)
    local stone = g.turn==1 and "S" or "s"
    local edge = false
    for _,d in ipairs(directions) do
        local at=B.index(g,x+d[1],y+d[2])
        if not at then edge=true elseif g.cells[at]~=stone then return false end
    end
    local hostile=0
    for dx=-1,1,2 do
        for dy=-1,1,2 do
            local at=B.index(g,x+dx,y+dy)
            if at and g.cells[at] and g.cells[at]~=stone then hostile=hostile+1 end
        end
    end
    return hostile <= (edge and 0 or 1)
end

local function childPosition(g,move,to)
    -- Positions are private to this search. Ancestor keys provide superko
    -- without copying the entire game history at each simulation step.
    local repeats = setmetatable({[move.key]=true},{__index=g.repeats})
    return {cells=move.cells,repeats=repeats,turn=3-g.turn,last=to,w=g.w,h=g.h}
end

local function ladderReplies(g,target,stone)
    local liberties={}
    local chain,count=B.stoneGroup(g,g.cells,target,liberties)
    local defending=B.side(stone)==g.turn
    if count>2 or (defending and count>1) then return chain,nil end
    local replies={}
    for _,to in ipairs(liberties) do replies[to]=true end
    if defending then
        -- A defender may capture a neighbouring pursuer instead of extending.
        local seen={}
        for _,at in ipairs(chain) do
            local x,y=B.xy(g,at)
            for _,dir in ipairs(directions) do
                local n=B.index(g,x+dir[1],y+dir[2])
                if n and not seen[n] and g.cells[n] and g.cells[n]~=stone then
                    local adjacent,libs,_,capture=B.stoneGroup(g,g.cells,n)
                    for _,member in ipairs(adjacent) do seen[member]=true end
                    if libs==1 then replies[capture]=true end
                end
            end
        end
    end
    return chain,replies
end

-- True = forced capture, false = escape, nil = budget or depth exhausted.
local function caught(g,target,stone,left,budget,tick)
    if g.cells[target]~=stone then return true end
    if left==0 or budget.left==0 then return nil end
    budget.left=budget.left-1
    tick()
    local _,replies=ladderReplies(g,target,stone)
    if not replies then return false end
    local defending=B.side(stone)==g.turn
    local unknown=false
    for to in pairs(replies) do
        local move=B.tryGo(g,to)
        if move then
            local result=caught(childPosition(g,move,to),target,stone,left-1,budget,tick)
            if result==nil then unknown=true
            elseif result~=defending then return result end
        end
    end
    if not unknown then return defending end
end

local function readLadders(g,tick)
    local bonuses,doomed,seen={},{},{}
    local budget={left=1400}
    for target=1,g.w*g.h do
        local stone=g.cells[target]
        if stone and not seen[target] then
            local chain,replies=ladderReplies(g,target,stone)
            for _,at in ipairs(chain) do seen[at]=true end
            for to in pairs(replies or {}) do
                local move=B.tryGo(g,to)
                if move then
                    local result=caught(childPosition(g,move,to),target,stone,48,budget,tick)
                    local defending=B.side(stone)==g.turn
                    if result~=nil then
                        if result~=defending then bonuses[to]=math.max(bonuses[to] or 0,#chain)
                        elseif defending then doomed[to]=(doomed[to] or 0)+#chain end
                    end
                end
            end
            tick()
            if budget.left==0 then break end
        end
    end
    return bonuses,doomed
end

local function expand(g,root,random,tick)
    local saves,captures=atari(g,tick)
    local ladders,doomed
    if root and g.difficulty=="mythic" then ladders,doomed=readLadders(g,tick) end
    local points={}
    if root then
        for at=1,g.w*g.h do points[at]=true end
    else
        for at in pairs(saves) do points[at]=true end
        for at in pairs(captures) do points[at]=true end
        local x,y=B.xy(g,g.last)
        for dx=-2,2 do
            for dy=-2,2 do
                local at=B.index(g,x+dx,y+dy)
                if at then points[at]=true end
            end
        end
        for i=1,18 do points[random(g.w*g.h)]=true end
    end
    local moves={}
    for to in pairs(points) do
        local x,y=B.xy(g,to)
        if not g.cells[to] and not eye(g,x,y) then
            local move=B.tryGo(g,to)
            if move then
                local saved=move.liberties>=2 and (saves[to] or 0) or 0
                local ladder=ladders and ladders[to] or 0
                if doomed and doomed[to] then saved=math.max(0,saved-doomed[to]) end
                local edge=math.min(x,y,g.w+1-x,g.h+1-y)
                local prior=4+math.min(move.liberties,4)+(random(100)-1)/200
                if edge==3 or edge==4 then prior=prior+1.5 elseif edge<=2 then prior=prior-2 end
                if (x==4 or x==g.w-3) and (y==4 or y==g.h-3) then prior=prior+1 end
                if g.last then
                    local lx,ly=B.xy(g,g.last)
                    if math.abs(x-lx)+math.abs(y-ly)<=3 then prior=prior+1 end
                end
                if move.liberties==1 then prior=prior-6 end
                prior=prior+math.min(13,move.captures*5+saved*5)
                local tactical=math.max(move.captures+saved,ladder)
                if ladder>0 then prior=prior+math.min(10,4+2*ladder)
                elseif doomed and doomed[to] then prior=prior-8 end
                local virtualWins=tactical>1 and 30 or (tactical==1 and 15 or 0)
                local virtualLoss=move.liberties==1 and 10 or 0
                moves[#moves+1]={to=to,state=childPosition(g,move,to),rating=prior,
                    tactical=tactical,urgent=tactical>0 and move.liberties>=2,priorVisits=10+virtualWins+virtualLoss,
                    priorWins=math.max(1,math.min(9,prior/2))+virtualWins,
                    visits=0,wins=0,amaf=0,amafWins=0}
            end
        end
        tick()
    end
    table.sort(moves,function(a,b)
        if root and a.urgent~=b.urgent then return a.urgent end
        if g.passes==1 and a.tactical~=b.tactical then return a.tactical>b.tactical end
        if a.rating==b.rating then return a.to<b.to end
        return a.rating>b.rating
    end)
    for i=#moves,(root and 10 or 5)+1,-1 do moves[i]=nil end
    if root and moves[1] and moves[1].urgent then
        while not moves[#moves].urgent do moves[#moves]=nil end
    end
    return moves
end

-- Bounded simulations use stones and adjacent influence at the horizon.
-- Actual scoring stays with the game's area-scoring and dead-stone rules.
local function estimate(g)
    local influence,score = {},-7.5
    for at,stone in pairs(g.cells) do
        local sign=stone=="S" and 1 or -1
        score=score+sign
        local x,y=B.xy(g,at)
        for _,d in ipairs(directions) do
            local n=B.index(g,x+d[1],y+d[2])
            if n and not g.cells[n] then influence[n]=(influence[n] or 0)+sign end
        end
    end
    for _,v in pairs(influence) do score=score+math.max(-1,math.min(1,v)) end
    return score
end

-- Michi's prior-weighted RAVE urgency and most-visited final move.
local function urgency(node)
    local visits=node.visits+node.priorVisits
    local value=(node.wins+node.priorWins)/visits
    if node.amaf==0 then return value end
    local beta=node.amaf/(node.amaf+visits+visits*node.amaf/3500)
    return beta*node.amafWins/node.amaf+(1-beta)*value
end

function B.hardAI.go(g,tick)
    local seed=71+g.moves*127+(g.last or 0)
    local function random(n)
        seed=seed*16807%2147483647
        return seed%n+1
    end
    local options=expand(g,true,random,tick)
    if #options==0 then return end
    if g.passes==1 then
        for _,node in ipairs(options) do if node.tactical>0 then return node end end
        return
    end
    if #options==1 then return options[1] end
    local base=estimate(g)
    local iterations=g.difficulty=="mythic" and 128 or 48
    for i=1,iterations do
        local nodes,played={},{}
        local state,children=g,options
        for depth=1,5 do
            if #children==0 then break end
            local best,bestValue=nil,-math.huge
            for _,node in ipairs(children) do
                local value=urgency(node)
                if node.visits==0 then value=value+1 end
                if value>bestValue then best,bestValue=node,value end
            end
            nodes[#nodes+1]=best
            played[best.to]=played[best.to] or state.turn
            best.visits=best.visits+1
            state=best.state
            if depth>=5 then break end
            if not best.children then best.children=expand(state,false,random,tick) end
            children=best.children
        end
        local swing=estimate(state)-base
        local black=0.5+0.5*swing/(math.abs(swing)+4)
        children=options
        for _,node in ipairs(nodes) do
            local side=3-node.state.turn
            local result=side==1 and black or 1-black
            node.wins=node.wins+result
            for _,sibling in ipairs(children) do
                if played[sibling.to]==side then
                    sibling.amaf=sibling.amaf+1
                    sibling.amafWins=sibling.amafWins+result
                end
            end
            children=node.children
        end
    end
    local best=options[1]
    for _,node in ipairs(options) do if node.visits>best.visits then best=node end end
    return best
end

B.mythicAI.go=B.hardAI.go
