-- Authoritative local table. Responses are collected before a discard/kan resolves.
local _, M = ...
local T,R = M.Tiles,M.Rules
M.Game = {}
local G=M.Game
local function clone(v)
    if type(v)~="table" then return v end
    local b={}; for k,x in pairs(v) do b[k]=clone(x) end; return b
end
local function announce(g,kind,seats,finished)
    g.announcementSerial=(g.announcementSerial or 0)+1
    g.announcements=g.announcements or {}
    g.announcements[#g.announcements+1]={serial=g.announcementSerial,kind=kind,
        seats=clone(seats),finished=not not finished}
    -- Keep only recent events. The app consumes them after each game action.
    if #g.announcements>8 then table.remove(g.announcements,1) end
end
local function has(a,v) for _,x in ipairs(a or {}) do if x==v then return true end end; return false end
local function same(a,b) return table.concat(a,",")==table.concat(b,",") end
local function removeId(hand,id)
    for i,t in ipairs(hand) do if t.id==id then return table.remove(hand,i) end end
end
local function randomGenerator(seed)
    local state=math.floor(seed or 1)%2147483647
    if state<=0 then state=1 end
    return function(limit) state=(state*16807)%2147483647; return state%limit+1 end,
        function() return state end
end
function G.new(seed, carry)
    local wall=T.newWall()
    local random,streamState=randomGenerator(seed)
    for i=#wall,2,-1 do local j=random(i); wall[i],wall[j]=wall[j],wall[i] end
    local g={seats={},wall=wall,deadWall={},cursor=1,revision=0,status="playing",phase="discard",log={},mode="riichi",
        matchLength=carry and carry.matchLength=="east" and "east" or "south",
        aiDifficulty=carry and carry.aiDifficulty=="hard" and "hard" or "easy",
        roundWind=carry and carry.roundWind or 1,handNumber=carry and carry.handNumber or 1,
        dealer=carry and carry.dealer or 1,honba=carry and carry.honba or 0,riichiSticks=carry and carry.riichiSticks or 0,
        kanCount=0,anyCall=false,rinshanIndex=1,seed=seed,
        -- Park-Miller is linear: seeds s and s+1 give related shuffles. The
        -- next hand continues this stream instead of reseeding with seed+1.
        nextSeed=streamState()}
    for _=1,14 do g.deadWall[#g.deadWall+1]=table.remove(wall) end
    g.indicator=g.deadWall[5]
    for seat=1,4 do g.seats[seat]={hand={},melds={},discards={},discardKinds={},score=carry and carry.scores and carry.scores[seat] or 25000,
        ai=seat~=1,riichi=false,ippatsu=false,tempFuriten=false,riichiFuriten=false,drawCount=0,riichiSafe={}} end
    for _=1,13 do for seat=1,4 do
        local h=g.seats[seat].hand; h[#h+1]=wall[g.cursor]; g.cursor=g.cursor+1
    end end
    for _,p in ipairs(g.seats) do T.sort(p.hand) end
    g.turn=g.dealer
    local p=g.seats[g.turn]; local draw=wall[g.cursor]
    p.hand[#p.hand+1]=draw; p.drawCount=1; g.drawnId=draw.id; g.cursor=g.cursor+1
    return g
end
function G.remaining(g) return math.max(0,#g.wall-g.cursor+1) end
function G.indicators(g,ura)
    local out={}; for n=0,g.kanCount do out[#out+1]=T.copy(g.deadWall[(ura and 6 or 5)+n*2]) end
    return out
end
local function context(g,seat,tsumo,tile,chankan)
    local p=g.seats[seat]
    return {seatWind=(seat-g.dealer)%4+1,roundWind=g.roundWind,dealer=seat==g.dealer,
        tsumo=tsumo,winKind=tile.kind,riichi=p.riichi,doubleRiichi=p.doubleRiichi,ippatsu=p.ippatsu,
        rinshan=tsumo and g.rinshan, chankan=chankan,
        lastTile=G.remaining(g)==0,firstTurn=tsumo and not g.anyCall and p.drawCount==1 and #p.discards==0,
        indicators=G.indicators(g),uraIndicators=p.riichi and G.indicators(g,true) or {}}
end
function G.score(g,seat,tile,tsumo,chankan)
    local p=g.seats[seat]; local hand=clone(p.hand)
    if not tsumo then hand[#hand+1]=T.copy(tile) end
    return R.score(hand,p.melds,context(g,seat,tsumo,tile,chankan))
end
function G.furiten(g,seat)
    local p=g.seats[seat]
    if p.tempFuriten or p.riichiFuriten then return true end
    local hand=p.hand
    if g.turn==seat and g.drawnId then hand=clone(hand); removeId(hand,g.drawnId) end
    for _,k in ipairs(R.waits(hand,p.melds)) do if p.discardKinds[k] then return true end end
    return false
end
local function draw(g,seat,rinshan)
    g.turn=seat; g.phase="discard"; g.pending=nil; g.rinshan=rinshan or false
    local p=g.seats[seat]; local tile
    if rinshan then
        tile=g.deadWall[g.rinshanIndex]
        g.deadWall[g.rinshanIndex]=table.remove(g.wall)
        g.rinshanIndex=g.rinshanIndex+1
    else tile=g.wall[g.cursor]; g.cursor=g.cursor+1 end
    p.hand[#p.hand+1]=tile; g.drawnId=tile.id
    p.tempFuriten=false; p.drawCount=p.drawCount+1; p.forbidden=nil
end
local function snapshotScores(g) local a={}; for i,p in ipairs(g.seats) do a[i]=p.score end; return a end
function G.matchEnded(g)
    return g.status=="finished" and g.result and not g.result.dealerContinues
        and g.handNumber==4 and g.roundWind>=(g.matchLength=="east" and 1 or 2)
end
local function settle(g,result)
    result.before=snapshotScores(g)
    for i,p in ipairs(g.seats) do p.score=p.score+(result.deltas[i] or 0) end
    result.after=snapshotScores(g)
    g.result=result; g.status="finished"; g.phase="end"; g.pending=nil; g.drawnId=nil
    if G.matchEnded(g) then
        result.matchEnded=true
        local order={1,2,3,4}
        table.sort(order,function(a,b) return g.seats[a].score>g.seats[b].score or (g.seats[a].score==g.seats[b].score and a<b) end)
        result.ranks={}; for rank,seat in ipairs(order) do result.ranks[seat]=rank end
        if g.riichiSticks>0 then
            local seat,points=order[1],g.riichiSticks*1000
            result.finalSticksSeat=seat; result.finalSticksPoints=points
            g.seats[seat].score=g.seats[seat].score+points
            result.deltas[seat]=result.deltas[seat]+points; g.riichiSticks=0
            result.after=snapshotScores(g)
        end
    end
end
local function finishDraw(g,reason,declarer)
    local tenpai,revealedHands,n={},{},0
    for i,p in ipairs(g.seats) do
        local waits=R.waits(p.hand,p.melds)
        tenpai[i]=#waits>0; if tenpai[i] then n=n+1 end
        -- Exhaustive draws reveal all accepted tenpai hands. In an abortive
        -- draw this local table reveals only riichi hands for verification.
        if (not reason and tenpai[i]) or p.riichi or i==declarer then
            revealedHands[i]={hand=clone(p.hand),melds=clone(p.melds),waits=waits,
                reason=i==declarer and "구종구패 · 선언패" or (p.riichi and "리치 · 텐파이 확인" or "텐파이")}
        end
    end
    local deltas={0,0,0,0}
    if not reason and n>0 and n<4 then for i=1,4 do deltas[i]=tenpai[i] and 3000/n or -3000/(4-n) end end
    -- The result is sent to every client. An abortive draw publishes tenpai
    -- only for hands it reveals; other seats' tenpai state stays private.
    local publicTenpai=tenpai
    if reason then
        publicTenpai={}
        for i in pairs(revealedHands) do publicTenpai[i]=tenpai[i] end
    end
    settle(g,{type="draw",reason=reason or "패산 소진",tenpai=publicTenpai,revealedHands=revealedHands,deltas=deltas,
        dealerContinues=reason~=nil or tenpai[g.dealer],honba=g.honba,riichiSticks=g.riichiSticks,winners={}})
    announce(g,"draw",{},true)
end
local function win(g,winners,from,tile,chankan)
    local result={type="win",winners={},revealedHands={},deltas={0,0,0,0},from=from,honba=g.honba,riichiSticks=g.riichiSticks,indicators=G.indicators(g)}
    for _,seat in ipairs(winners) do
        local p=g.seats[seat]; local tsumo=from==nil
        local score=assert(G.score(g,seat,tile,tsumo,chankan))
        local hand=clone(p.hand); if not tsumo then hand[#hand+1]=T.copy(tile) end
        local deltas=R.payments(score,seat,g.dealer,from,g.honba,p.liability)
        for i=1,4 do result.deltas[i]=result.deltas[i]+deltas[i] end
        result.winners[#result.winners+1]={seat=seat,score=score,hand=hand,melds=clone(p.melds),winTile=T.copy(tile),
            tsumo=tsumo,uraIndicators=p.riichi and G.indicators(g,true) or {},payment=deltas[seat],liability=clone(p.liability)}
        result.revealedHands[seat]={hand=clone(hand),melds=clone(p.melds),winTile=T.copy(tile),
            reason=tsumo and "쯔모 화료" or (chankan and "창깡 · 론 화료" or "론 화료"),winnerIndex=#result.winners}
        if seat==g.dealer then result.dealerContinues=true end
    end
    result.deltas[winners[1]]=result.deltas[winners[1]]+g.riichiSticks*1000
    g.riichiSticks=0
    settle(g,result)
    announce(g,from and "ron" or "tsumo",winners,true)
end
local function cancelIppatsu(g)
    g.anyCall=true
    for _,p in ipairs(g.seats) do p.ippatsu=false end
end
local function acceptRiichi(g)
    if g.pendingRiichi then
        local p=g.seats[g.pendingRiichi]
        p.score=p.score-1000; g.riichiSticks=g.riichiSticks+1
        announce(g,"riichi",{g.pendingRiichi})
        g.pendingRiichi=nil
    end
end
local function idsOf(p,kind)
    local ids={}; for _,t in ipairs(p.hand) do if t.kind==kind then ids[#ids+1]=t.id end end; return ids
end
-- Calls are identical when they use the same tile kinds and red fives; the
-- physical ids do not matter to the player, so offer each combination once.
local function callSignature(p,kind,ids)
    local parts={}
    for _,id in ipairs(ids) do
        for _,t in ipairs(p.hand) do if t.id==id then parts[#parts+1]=t.kind..(t.red and "r" or "") end end
    end
    table.sort(parts)
    return kind..":"..table.concat(parts,",")
end
local function option(out,kind,ids,label,extra)
    local o={kind=kind,ids=ids or {},label=label}; o.id=kind
    if ids and #ids>0 then o.id=o.id..":"..table.concat(ids,",") end
    for k,v in pairs(extra or {}) do o[k]=v end
    out[#out+1]=o; return o
end
local function kanAllowed(g) return g.kanCount<4 and G.remaining(g)>0 end
local function fourKanAbort(g)
    if g.kanCount~=4 then return false end
    local owners=0
    for _,p in ipairs(g.seats) do for _,m in ipairs(p.melds) do
        if #m.tiles==4 then owners=owners+1; break end
    end end
    return owners>1
end
local function fourRiichiAbort(g)
    for _,p in ipairs(g.seats) do if not p.riichi then return false end end
    return true
end
local function fourWindsAbort(g)
    if g.anyCall then return false end
    local wind
    for _,p in ipairs(g.seats) do
        if #p.discards~=1 then return false end
        local k=p.discards[1].kind
        if k<28 or k>31 or (wind and wind~=k) then return false end
        wind=k
    end
    return true
end
local function nineTerminals(g,p)
    if g.anyCall or p.drawCount~=1 or #p.discards~=0 or #p.melds~=0 then return false end
    local seen,n={},0
    for _,t in ipairs(p.hand) do
        local k=t.kind
        if not seen[k] and (k>=28 or (k-1)%9==0 or (k-1)%9==8) then seen[k]=true; n=n+1 end
    end
    return n>=9
end
local function legalDiscards(g,seat)
    local p=g.seats[seat]; local out={}
    if g.phase~="discard" or g.turn~=seat or g.status~="playing" then return out end
    for _,t in ipairs(p.hand) do
        if (not p.riichi or t.id==g.drawnId) and not (p.forbidden and p.forbidden[t.kind]) then out[#out+1]=t.id end
    end
    return out
end
local function canAnkanRiichi(g,p,k,ids)
    if not p.riichi then return true end
    if not has(ids,g.drawnId) then return false end
    local before=clone(p.hand); removeId(before,g.drawnId)
    -- A riichi kan must preserve waits and cannot reinterpret a sequence/pair.
    for _,w in ipairs(p.riichiWaits or {}) do
        local h=clone(before); h[#h+1]={kind=w}
        for _,s in ipairs(R.shapes(h,p.melds)) do
            if s.special or s.pair==k then return false end
            local trip=false
            for _,group in ipairs(s.groups) do
                if group.type=="sequence" and k>=group.kind and k<=group.kind+2 then return false end
                if group.kind==k and group.type=="triplet" then trip=true end
            end
            if not trip then return false end
        end
    end
    local h=clone(p.hand); local tiles={}
    for _,id in ipairs(ids) do tiles[#tiles+1]=removeId(h,id) end
    local melds=clone(p.melds); melds[#melds+1]={type="ankan",open=false,tiles=tiles}
    return same(R.waits(h,melds),p.riichiWaits or {})
end
function G.options(g,seat)
    if g.status~="playing" then return {} end
    if g.phase=="response" then
        if g.pending.responses[seat] then return {} end
        return clone(g.pending.options[seat] or {})
    end
    if g.turn~=seat then return {} end
    local p=g.seats[seat]; local out={}
    local drawn
    for _,t in ipairs(p.hand) do if t.id==g.drawnId then drawn=t end end
    if drawn and G.score(g,seat,drawn,true) then option(out,"tsumo",nil,"쯔모") end
    if drawn and nineTerminals(g,p) then option(out,"kyuushu",nil,"구종구패") end
    if not p.riichi and R.closed(p.melds) and p.score>=1000 and G.remaining(g)>=4 and drawn then
        for _,id in ipairs(legalDiscards(g,seat)) do
            local h=clone(p.hand); removeId(h,id)
            local waits=R.waits(h,p.melds)
            if #waits>0 then option(out,"riichi",{id},"리치",{waits=waits}) end
        end
    end
    if drawn and kanAllowed(g) then
        local counts=R.counts(p.hand)
        for k=1,34 do if counts[k]==4 then
            local ids=idsOf(p,k)
            if canAnkanRiichi(g,p,k,ids) then option(out,"ankan",ids,"암깡 · "..T.label({kind=k}),{tileKind=k}) end
        end end
        if not p.riichi then for i,m in ipairs(p.melds) do if m.type=="pon" then
            for _,id in ipairs(idsOf(p,m.tiles[1].kind)) do option(out,"kakan",{id},"가깡 · "..T.label(m.tiles[1]),{meldIndex=i}) end
        end end end
    end
    return out
end
-- A read-only forecast of this discard, based only on the player's hand,
-- melds and discard history. Future situational yaku are deliberately omitted.
function G.unseenCounts(g,seat)
    local counts, seen = {}, {}
    for kind=1,34 do counts[kind]=4 end
    local function take(tile)
        if not tile or (tile.id and seen[tile.id]) then return end
        if tile.id then seen[tile.id]=true end
        counts[tile.kind]=math.max(0,counts[tile.kind]-1)
    end
    -- Include the proposed discard: it moves from our hand to the river and
    -- remains known. Never inspect opponents' hands, the wall, or ura dora.
    for _,tile in ipairs(g.seats[seat].hand) do take(tile) end
    for _,player in ipairs(g.seats) do
        for _,tile in ipairs(player.discards) do take(tile) end
        for _,meld in ipairs(player.melds) do
            for _,tile in ipairs(meld.tiles) do take(tile) end
        end
    end
    for _,tile in ipairs(G.indicators(g)) do take(tile) end
    if g.pending then take(g.pending.tile) end
    return counts
end

local function waitAdvice(g,seat,hand,discarded,declareRiichi)
    local p=g.seats[seat]
    local advice={legal=true,afterDiscard=discarded~=nil,waits=R.waits(hand,p.melds),
        ronWaits={},tsumoWaits={},noRonYakuWaits={},remainingCounts={},totalRemaining=0}
    advice.tenpai=#advice.waits>0
    advice.furiten=p.tempFuriten or p.riichiFuriten or false
    local remaining=advice.tenpai and G.unseenCounts(g,seat)
    for _,k in ipairs(advice.waits) do
        advice.remainingCounts[k]=remaining[k]
        advice.totalRemaining=advice.totalRemaining+remaining[k]
        if (discarded and k==discarded.kind) or p.discardKinds[k] then advice.furiten=true end
        local winHand=clone(hand); winHand[#winHand+1]={kind=k}
        local ctx={seatWind=(seat-g.dealer)%4+1,roundWind=g.roundWind,dealer=seat==g.dealer,
            winKind=k,riichi=p.riichi or declareRiichi or false,tsumo=false}
        if R.score(winHand,p.melds,ctx) then advice.ronWaits[#advice.ronWaits+1]=k
        else advice.noRonYakuWaits[#advice.noRonYakuWaits+1]=k end
        ctx.tsumo=true
        if R.score(winHand,p.melds,ctx) then advice.tsumoWaits[#advice.tsumoWaits+1]=k end
    end
    advice.noYaku=advice.tenpai and #advice.ronWaits==0 and #advice.tsumoWaits==0
    return advice
end

function G.waitAdvice(g,seat)
    if g.status~="playing" or (g.turn==seat and g.phase=="discard") then return nil end
    return waitAdvice(g,seat,g.seats[seat].hand)
end

function G.discardAdvice(g,seat,id,declareRiichi)
    local p=g.seats[seat]
    local advice={legal=false,waits={},ronWaits={},tsumoWaits={},noRonYakuWaits={}}
    if g.status~="playing" or g.phase~="discard" or g.turn~=seat then
        advice.reason="내 차례에 버릴 패를 확인할 수 있습니다."; return advice
    end
    if not has(legalDiscards(g,seat),id) then
        advice.reason=p.riichi and "리치 후에는 새로 뽑은 패만 버릴 수 있습니다."
            or "치·퐁 직후에는 같은 패/스지 교체 패를 버릴 수 없습니다. (쿠이카에)"
        return advice
    end
    local hand=clone(p.hand)
    local discarded=removeId(hand,id)
    if not discarded then advice.reason="손패에 없는 패입니다."; return advice end
    return waitAdvice(g,seat,hand,discarded,declareRiichi)
end

local function callOptions(g,seat,source,tile,kanType)
    local p=g.seats[seat]; local out={}
    if not G.furiten(g,seat) then
        local score=G.score(g,seat,tile,false,kanType=="kakan")
        if score and (kanType~="ankan" or (#p.melds==0 and score.yaku[1].name=="국사무쌍")) then option(out,"ron",nil,"론") end
    end
    if not kanType and not p.riichi and G.remaining(g)>0 and not fourKanAbort(g) then
        local matching=idsOf(p,tile.kind)
        local offered={}
        if #matching>=2 then
            for a=1,#matching-1 do for b=a+1,#matching do
                local ids={matching[a],matching[b]}; local signature=callSignature(p,"pon",ids)
                if not offered[signature] then offered[signature]=true; option(out,"pon",ids,"퐁") end
            end end
        end
        if #matching==3 and kanAllowed(g) then option(out,"minkan",matching,"대명깡") end
        if seat==source%4+1 and tile.kind<=27 then
            local r=(tile.kind-1)%9+1
            for start=math.max(1,r-2),math.min(7,r) do
                local needed={}
                for v=start,start+2 do if v~=r then needed[#needed+1]=tile.kind-r+v end end
                for _,a in ipairs(idsOf(p,needed[1])) do for _,b in ipairs(idsOf(p,needed[2])) do
                    local first=tile.kind-r+start
                    local forbidden={[tile.kind]=true}
                    if tile.kind==first and start+3<=9 then forbidden[first+3]=true end
                    if tile.kind==first+2 and start-1>=1 then forbidden[first-1]=true end
                    local possible=false
                    for _,t in ipairs(p.hand) do if t.id~=a and t.id~=b and not forbidden[t.kind] then possible=true end end
                    local signature=callSignature(p,"chi",{a,b})
                    if possible and not offered[signature] then offered[signature]=true; option(out,"chi",{a,b},"치",{forbidden=forbidden}) end
                end end
            end
        end
        -- Do not offer a pon that leaves no legal discard (kuikae).
        for i=#out,1,-1 do if out[i].kind=="pon" then
            local legal=false
            for _,t in ipairs(p.hand) do if not has(out[i].ids,t.id) and t.kind~=tile.kind then legal=true end end
            if not legal then table.remove(out,i) end
        end end
    end
    if #out>0 then option(out,"pass",nil,"패스") end
    return out
end
local resolve
local function openResponses(g,source,tile,kan)
    local pending={source=source,tile=T.copy(tile),kan=kan,options={},responses={},completes={}}
    g.pending=pending; g.phase="response"
    for seat=1,4 do
        pending.options[seat]=seat~=source and callOptions(g,seat,source,tile,kan and kan.kind) or {}
        if seat~=source then
            local h=clone(g.seats[seat].hand); h[#h+1]=T.copy(tile)
            for _,shape in ipairs(R.shapes(h,g.seats[seat].melds)) do
                if not kan or kan.kind~="ankan" or shape.special=="kokushi" then pending.completes[seat]=true end
            end
        end
        if #pending.options[seat]==0 then pending.responses[seat]={kind="pass"} end
    end
    resolve(g)
end
local function completeKan(g,seat,o)
    local p=g.seats[seat]
    if o.kind=="kakan" then
        local m=p.melds[o.meldIndex]; m.tiles[#m.tiles+1]=removeId(p.hand,o.ids[1]); m.type="kakan"; m.addedId=o.ids[1]
    else
        local tiles={}; for _,id in ipairs(o.ids) do tiles[#tiles+1]=removeId(p.hand,id) end
        p.melds[#p.melds+1]={type="ankan",tiles=tiles,open=false}
    end
    cancelIppatsu(g); g.kanCount=g.kanCount+1
    draw(g,seat,true)
end
resolve=function(g)
    local q=g.pending
    local ronDeclared=false
    for _,response in pairs(q.responses) do
        if response.kind=="ron" then ronDeclared=true; break end
    end
    if ronDeclared then
        -- A declared win cancels lower-priority calls immediately. Only other
        -- potential ron winners still need to answer under the multi-ron rule.
        for seat=1,4 do if not q.responses[seat] then
            local choices,canRon={},false
            for _,o in ipairs(q.options[seat]) do
                if o.kind=="ron" or o.kind=="pass" then choices[#choices+1]=o end
                if o.kind=="ron" then canRon=true end
            end
            q.options[seat]=canRon and choices or {}
            if not canRon then q.responses[seat]={kind="pass"} end
        end end
    end
    for seat=1,4 do if not q.responses[seat] then return end end
    -- Missing a complete shape is furiten even if no yaku made ron available.
    for seat=1,4 do if q.completes[seat] and q.responses[seat].kind~="ron" then
        local p=g.seats[seat]; p.tempFuriten=true
        if p.riichi then p.riichiFuriten=true end
    end end
    local winners={}
    for d=1,3 do local seat=(q.source+d-1)%4+1; if q.responses[seat].kind=="ron" then winners[#winners+1]=seat end end
    if #winners==0 then
        -- A riichi player who let this tile pass can never ron it this hand
        -- (furiten is permanent after riichi), so its kind is publicly safe.
        for seat,p in ipairs(g.seats) do
            if seat~=q.source and p.riichi and g.pendingRiichi~=seat then p.riichiSafe[q.tile.kind]=true end
        end
    end
    if #winners>0 then
        if g.pendingRiichi then g.seats[g.pendingRiichi].riichi=false; g.pendingRiichi=nil end
        -- A robbed kan tile remains in the source hand until scoring finishes.
        win(g,winners,q.source,q.tile,q.kan and q.kan.kind=="kakan"); return
    end
    acceptRiichi(g)
    if q.kan then completeKan(g,q.source,q.kan); return end
    -- Abort only after every ron response and the last riichi deposit resolve.
    if fourWindsAbort(g) then finishDraw(g,"사풍연타"); return end
    if fourRiichiAbort(g) then finishDraw(g,"사가리치"); return end
    local chosen,chosenSeat
    for d=1,3 do
        local seat=(q.source+d-1)%4+1; local o=q.responses[seat]
        if o.kind=="pon" or o.kind=="minkan" then chosen,chosenSeat=o,seat; break end
        if o.kind=="chi" then chosen,chosenSeat=o,seat end
    end
    if chosen then
        local p=g.seats[chosenSeat]; local tiles={}
        for _,id in ipairs(chosen.ids) do tiles[#tiles+1]=removeId(p.hand,id) end
        tiles[#tiles+1]=removeId(g.seats[q.source].discards,q.tile.id)
        T.sort(tiles)
        p.melds[#p.melds+1]={type=chosen.kind,tiles=tiles,open=true,from=q.source,calledId=q.tile.id}
        if chosen.kind~="chi" then
            local dragons,winds=0,0
            for _,m in ipairs(p.melds) do if m.type~="chi" then
                local k=m.tiles[1].kind
                if k>=32 then dragons=dragons+1 elseif k>=28 then winds=winds+1 end
            end end
            p.liability=p.liability or {}
            if dragons==3 and q.tile.kind>=32 then p.liability["대삼원"]=q.source end
            if winds==4 and q.tile.kind>=28 and q.tile.kind<=31 then p.liability["대사희"]=q.source end
        end
        if g.seats[q.source].riichiTileId==q.tile.id then g.seats[q.source].riichiTileId=nil end
        cancelIppatsu(g); p.tempFuriten=false
        announce(g,chosen.kind,{chosenSeat})
        g.pending=nil; g.turn=chosenSeat; g.phase="discard"; g.drawnId=nil; g.rinshan=false
        if chosen.kind=="minkan" then g.kanCount=g.kanCount+1; draw(g,chosenSeat,true)
        else p.forbidden=chosen.forbidden or {[q.tile.kind]=true} end
        return
    end
    g.pending=nil
    if fourKanAbort(g) then finishDraw(g,"사깡산료"); return end
    if G.remaining(g)==0 then finishDraw(g); return end
    draw(g,q.source%4+1,false)
end
function G.discard(g,seat,id,revision,declare)
    if g.status~="playing" then return false,"국이 종료되었습니다." end
    if revision~=g.revision then return false,"지난 차례의 요청입니다." end
    if not has(legalDiscards(g,seat),id) then return false,"지금 버릴 수 없는 패입니다." end
    local p=g.seats[seat]; local riichiOption
    if declare then
        for _,o in ipairs(G.options(g,seat)) do if o.kind=="riichi" and o.ids[1]==id then riichiOption=o end end
        if not riichiOption then return false,"리치를 선언할 수 없는 패입니다." end
    end
    if p.riichi then p.ippatsu=false end
    local tile=removeId(p.hand,id); p.discards[#p.discards+1]=tile; p.discardKinds[tile.kind]=true
    if p.riichi and not p.riichiTileId then p.riichiTileId=id end
    T.sort(p.hand); p.forbidden=nil
    if declare then
        p.riichi=true; p.doubleRiichi=not g.anyCall and #p.discards==1
        p.ippatsu=true; p.riichiWaits=riichiOption.waits; p.riichiTileId=id; g.pendingRiichi=seat
    end
    g.log[#g.log+1]={seat=seat,tile=T.copy(tile),riichi=declare}
    g.revision=g.revision+1; g.lastDiscard={seat=seat,tileId=id,riichi=declare and true or nil}; g.drawnId=nil
    openResponses(g,seat,tile)
    return true
end
function G.act(g,seat,action,revision)
    if g.status~="playing" or revision~=g.revision then return false,"지금은 처리할 수 없는 요청입니다." end
    local selected
    for _,o in ipairs(G.options(g,seat)) do if o.id==action then selected=o; break end end
    if not selected then return false,"현재 가능한 행동이 아닙니다." end
    if g.phase=="response" then
        local q=g.pending
        q.responses[seat]=selected; g.revision=g.revision+1; resolve(g); return true
    end
    if selected.kind=="riichi" then return G.discard(g,seat,selected.ids[1],revision,true) end
    g.revision=g.revision+1
    if selected.kind=="kyuushu" then finishDraw(g,"구종구패",seat); return true end
    if selected.kind=="tsumo" then
        local tile; for _,t in ipairs(g.seats[seat].hand) do if t.id==g.drawnId then tile=t end end
        win(g,{seat},nil,tile); return true
    end
    if selected.kind=="ankan" or selected.kind=="kakan" then
        local tile; for _,t in ipairs(g.seats[seat].hand) do if t.id==selected.ids[1] then tile=t end end
        cancelIppatsu(g)
        announce(g,selected.kind,{seat})
        openResponses(g,seat,tile,selected); return true
    end
    return false,"미지원 행동입니다."
end
function G.nextHand(g)
    if g.status~="finished" or G.matchEnded(g) then return nil end
    local carry={matchLength=g.matchLength,aiDifficulty=g.aiDifficulty,roundWind=g.roundWind,handNumber=g.handNumber,dealer=g.dealer,
        honba=g.honba,riichiSticks=g.riichiSticks,scores=snapshotScores(g)}
    if g.result.type=="draw" or g.result.dealerContinues then carry.honba=carry.honba+1 else carry.honba=0 end
    if not g.result.dealerContinues then
        carry.dealer=carry.dealer%4+1; carry.handNumber=carry.handNumber+1
        if carry.handNumber>4 then carry.handNumber=1; carry.roundWind=carry.roundWind%4+1 end
    end
    return G.new(g.nextSeed or (g.seed+1),carry)
end
-- Everything every client may see. The multiplayer host broadcasts this
-- once per change; G.privateView carries the few fields for one seat.
-- A set ({[kind]=true}) so a new safe kind diffs as one added key.
local function genbutsu(p)
    local kinds={}
    for k in pairs(p.discardKinds) do kinds[k]=true end
    for k in pairs(p.riichiSafe or {}) do kinds[k]=true end
    return kinds
end
function G.publicView(g)
    local view={seats={},turn=g.turn,revision=g.revision,remaining=G.remaining(g),status=g.status,phase=g.phase,
        matchLength=g.matchLength,aiDifficulty=g.aiDifficulty or "easy",indicator=T.copy(g.indicator),indicators=G.indicators(g),roundWind=g.roundWind,handNumber=g.handNumber,dealer=g.dealer,
        honba=g.honba,riichiSticks=g.riichiSticks,lastDiscard=clone(g.lastDiscard),result=clone(g.result)}
    for seat,p in ipairs(g.seats) do
        view.seats[seat]={count=#p.hand,discards=clone(p.discards),melds=clone(p.melds),score=p.score,ai=p.ai,
            wind=(seat-g.dealer)%4+1,isDealer=seat==g.dealer,riichi=p.riichi,riichiTileId=p.riichiTileId,genbutsu=genbutsu(p)}
    end
    -- Only the turn player can hold a drawn tile: one flag instead of a
    -- per-seat hasDrawn that flips on two seats every turn (see mergeView).
    view.turnDrawn=g.phase=="discard" and g.drawnId~=nil
    -- The old 6-entry log window was only read for "was the latest discard
    -- a riichi declaration"; lastDiscard.riichi now carries that bit.
    if g.pending then view.pending={source=g.pending.source,tile=clone(g.pending.tile),kan=g.pending.kan~=nil} end
    return view
end
function G.privateView(g,seat)
    local p=g.seats[seat]
    return {options=G.options(g,seat),discardIds=legalDiscards(g,seat),drawnId=g.turn==seat and g.drawnId or nil,
        responded=g.pending and g.pending.responses[seat]~=nil or nil,
        hand=clone(p.hand),tempFuriten=p.tempFuriten,riichiFuriten=p.riichiFuriten,discardKinds=clone(p.discardKinds),furiten=G.furiten(g,seat)}
end
-- Shallow merge: public tables are shared, only changed containers copied.
function G.mergeView(public,private,viewer)
    local view={}
    for k,v in pairs(public) do view[k]=v end
    view.viewer=viewer; view.options=private.options or {}; view.discardIds=private.discardIds or {}; view.drawnId=private.drawnId
    view.seats={}
    for seat,item in ipairs(public.seats) do
        local own={}; for k,v in pairs(item) do own[k]=v end
        own.hasDrawn=public.turnDrawn==true and public.turn==seat
        if seat==viewer then
            own.hand=private.hand; own.tempFuriten=private.tempFuriten; own.riichiFuriten=private.riichiFuriten
            own.discardKinds=private.discardKinds; own.furiten=private.furiten
        end
        view.seats[seat]=own
    end
    if public.pending then
        local pending={}; for k,v in pairs(public.pending) do pending[k]=v end
        pending.responded=private.responded==true; view.pending=pending
    end
    return view
end
function G.view(g,viewer)
    assert(viewer>=1 and viewer<=4,"invalid viewer")
    return G.mergeView(G.publicView(g),G.privateView(g,viewer),viewer)
end

-- One entry point for "discard:<id>" and option ids, used by local play,
-- the multiplayer host and AI seats.
function G.perform(g,seat,command)
    if type(command)~="string" then return false,"잘못된 행동입니다." end
    local id=tonumber(command:match("^discard:(%d+)$"))
    if id then return G.discard(g,seat,id,g.revision) end
    return G.act(g,seat,command,g.revision)
end
-- Never leave a half-applied table: an engine error restores the snapshot
-- in place (callers keep their reference) and reports instead of raising.
function G.tryPerform(g,seat,command)
    local backup=clone(g)
    local ok,result,err=pcall(G.perform,g,seat,command)
    if ok then return result,err end
    for k in pairs(g) do g[k]=nil end
    for k,v in pairs(backup) do g[k]=v end
    return false,"엔진 오류: "..tostring(result),true
end

-- Hints need only this viewer's private hand plus public discards/melds/dora.
-- Build that minimal context on guests without receiving a wall or seed.
function G.adviceFromView(view,id,declareRiichi)
    local seat=view.viewer
    local g={seats={},status=view.status,phase=view.phase,turn=view.turn,dealer=view.dealer,
        roundWind=view.roundWind,drawnId=view.drawnId,pending=view.pending,deadWall={},kanCount=#view.indicators-1}
    for i,t in ipairs(view.indicators) do g.deadWall[5+(i-1)*2]=t end
    for i,p in ipairs(view.seats) do
        g.seats[i]={hand=p.hand or {},melds=p.melds,discards=p.discards,discardKinds=p.discardKinds or {},
            riichi=p.riichi,tempFuriten=p.tempFuriten,riichiFuriten=p.riichiFuriten}
    end
    if not id then
        if view.status~="playing" or (view.turn==seat and view.phase=="discard") then return nil end
        return waitAdvice(g,seat,g.seats[seat].hand)
    end
    local allowed=false; for _,value in ipairs(view.discardIds) do if value==id then allowed=true end end
    if not allowed then return {legal=false,waits={},ronWaits={},tsumoWaits={},noRonYakuWaits={},
        reason=g.seats[seat].riichi and "리치 후에는 새로 뽑은 패만 버릴 수 있습니다." or "지금 버릴 수 없는 패입니다. (쿠이카에 포함)"} end
    local hand=clone(g.seats[seat].hand); local discarded=removeId(hand,id)
    return waitAdvice(g,seat,hand,discarded,declareRiichi)
end
