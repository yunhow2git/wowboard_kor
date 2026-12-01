local _, M = ...
local B = M.BoardGames
local AI = {}
B.hardAI = AI
B.mythicAI = {}

local function copy(source)
    local result = {}
    for key,value in pairs(source) do result[key] = value end
    return result
end

function AI.position(g)
    local child = copy(g)
    child.cells,child.repeats,child.captured = copy(g.cells),copy(g.repeats),copy(g.captured)
    if g.castle then child.castle = copy(g.castle) end
    child.history,child.search = {},nil
    return child
end

-- Resume a private analysis board for a few milliseconds per frame.
local function now()
    if debugprofilestop then return debugprofilestop() end
    if love and love.timer then return love.timer.getTime()*1000 end
end

function B.updateHard(g)
    if not g.search then
        local root = AI.position(g)
        g.search = coroutine.create(function()
            local start,units = now(),0
            local function tick()
                units = units+1
                if units >= 128 or (start and now()-start >= 3) then
                    coroutine.yield()
                    start,units = now(),0
                end
            end
            local engines = root.difficulty=="mythic" and B.mythicAI or AI
            return engines[root.kind](root,tick)
        end)
    end
    local ok,move = coroutine.resume(g.search)
    if not ok then g.search=nil; error(move) end
    if coroutine.status(g.search) ~= "dead" then return false end
    g.search = nil
    if move and move.from then return B.movePiece(g,move.from,move.to,move.promotion or "Q")
    elseif move and move.to then return B.place(g,move.to)
    elseif g.kind == "go" then B.passGo(g)
    elseif g.kind == "janggi" then B.rest(g) end
    return true
end
