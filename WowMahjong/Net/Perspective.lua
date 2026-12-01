local _,M=...
local P={}; M.Perspective=P
function P.seat(seat,viewer) return seat and (seat-viewer)%4+1 end
function P.view(source,viewer)
    local v=M.Wire.copy(source)
    local function seat(s) return P.seat(s,viewer) end
    local function reorder(a)
        if not a then return nil end
        local b={}; for i,value in pairs(a) do b[seat(i)]=value end; return b
    end
    local function melds(ms) for _,m in ipairs(ms or {}) do m.from=seat(m.from) end end
    local function liability(ls) for key,value in pairs(ls or {}) do ls[key]=seat(value) end end
    v.viewer=1; v.turn=seat(v.turn); v.dealer=seat(v.dealer); v.seats=reorder(v.seats)
    for _,p in ipairs(v.seats) do melds(p.melds) end
    if v.lastDiscard then v.lastDiscard.seat=seat(v.lastDiscard.seat) end
    if v.pending then v.pending.source=seat(v.pending.source) end
    local r=v.result
    if r then
        r.from=seat(r.from)
        r.finalSticksSeat=seat(r.finalSticksSeat)
        for _,key in ipairs({"before","after","deltas","tenpai","revealedHands","ranks"}) do r[key]=reorder(r[key]) end
        for _,winner in ipairs(r.winners or {}) do winner.seat=seat(winner.seat); melds(winner.melds); liability(winner.liability) end
        for _,hand in pairs(r.revealedHands or {}) do melds(hand.melds) end
    end
    return v
end
