local _, M = ...
M.AI = {}
local AI,R=M.AI,M.Rules
local function utility(tile,counts)
    local k=tile.kind; local value=((counts[k] or 0)-1)*5+(tile.red and 2 or 0)
    if k<=27 then
        local rank=(k-1)%9+1
        for d=-2,2 do if d~=0 and rank+d>=1 and rank+d<=9 then value=value+(counts[k+d] or 0)*(3-math.abs(d)) end end
        if rank==1 or rank==9 then value=value-.5 end
    else value=value-1 end
    return value
end
-- Easy AI shares the cached suit-decomposition shanten with the hard AI;
-- the recursive R.shanten took up to ~75 ms per decision on busy hands.
local function easyShanten(hand,melds,cache) return AI.shanten(hand,melds,cache) end
local function easyDiscard(view)
    if view.turn~=view.viewer or view.status~="playing" or view.phase~="discard" then return nil end
    local p=view.seats[view.viewer]; local counts=R.counts(p.hand); local cache={}
    local allowed={}; for _,id in ipairs(view.discardIds) do allowed[id]=true end
    local bestId,bestShanten,bestValue=nil,99,math.huge
    local byKind={}
    for _,tile in ipairs(p.hand) do if allowed[tile.id] then
        local shanten=byKind[tile.kind]
        if not shanten then
            local h={}; for _,t in ipairs(p.hand) do if t.id~=tile.id then h[#h+1]=t end end
            shanten=easyShanten(h,p.melds,cache); byKind[tile.kind]=shanten
        end
        local value=utility(tile,counts)
        if shanten<bestShanten or (shanten==bestShanten and value<bestValue) then
            bestId,bestShanten,bestValue=tile.id,shanten,value
        end
    end end
    return bestId
end
local function easyAction(view)
    local options=view.options or {}; local p=view.seats[view.viewer]
    for _,o in ipairs(options) do if o.kind=="ron" or o.kind=="tsumo" then return o.id end end
    for _,o in ipairs(options) do if o.kind=="kyuushu" then return o.id end end
    if view.phase=="response" then
        local cache={}
        local best,baseline=nil,easyShanten(p.hand,p.melds,cache)
        for _,o in ipairs(options) do
            if o.kind=="pon" or o.kind=="chi" or o.kind=="minkan" then
                local k=view.pending.tile.kind
                local valuable=k>=32 or k==27+p.wind or k==27+view.roundWind
                if valuable or not R.closed(p.melds) then
                    local h,tiles={}, {view.pending.tile}; local used={}
                    for _,id in ipairs(o.ids) do used[id]=true end
                    for _,t in ipairs(p.hand) do if used[t.id] then tiles[#tiles+1]=t else h[#h+1]=t end end
                    local melds={}; for _,m in ipairs(p.melds) do melds[#melds+1]=m end
                    melds[#melds+1]={type=o.kind,open=true,tiles=tiles}
                    local sh=easyShanten(h,melds,cache)
                    if sh<baseline then best,baseline=o.id,sh end
                end
            end
        end
        if best then return best end
        for _,o in ipairs(options) do if o.kind=="pass" then return o.id end end
        return nil
    end
    for _,o in ipairs(options) do if o.kind=="ankan" or o.kind=="kakan" then return o.id end end
    local discard=easyDiscard(view)
    for _,o in ipairs(options) do if o.kind=="riichi" and o.ids[1]==discard then return o.id end end
    return discard and ("discard:"..discard) or nil
end

-- Hard policy uses only the same viewer-filtered snapshot as a human client.
-- No wall, seed, opponent hand or hidden indicator enters these calculations.
local function without(hand,ids)
    local used,out={},{}
    for _,id in ipairs(ids) do used[id]=true end
    for _,tile in ipairs(hand) do if not used[tile.id] then out[#out+1]=tile end end
    return out
end
local function simple(k) return k<=27 and (k-1)%9~=0 and (k-1)%9~=8 end
local function valueHonor(k,view)
    return k>=32 or k==27+view.roundWind or k==27+view.seats[view.viewer].wind
end
local function context(view)
    local c={view=view,p=view.seats[view.viewer],unseen={},threats={},cache={},dora={}}
    for k=1,34 do c.unseen[k]=4 end
    local seen={}
    local function take(t)
        if not t or (t.id and seen[t.id]) then return end
        if t.id then seen[t.id]=true end
        c.unseen[t.kind]=math.max(0,c.unseen[t.kind]-1)
    end
    for _,t in ipairs(c.p.hand) do take(t) end
    for seat,p in ipairs(view.seats) do
        for _,t in ipairs(p.discards) do take(t) end
        for _,m in ipairs(p.melds) do for _,t in ipairs(m.tiles) do take(t) end end
        if seat~=view.viewer and (p.riichi or #p.melds>=3) then
            -- Genbutsu: the threat's own discards (including called-away
            -- ones) and, after riichi, every tile it let pass.
            local discarded={}; for _,t in ipairs(p.discards) do discarded[t.kind]=true end
            for k in pairs(p.genbutsu or {}) do discarded[k]=true end
            c.threats[#c.threats+1]={discards=discarded,weight=p.riichi and 1 or .65}
        end
    end
    for _,t in ipairs(view.indicators or {}) do
        take(t); local k=R.doraKind(t.kind); c.dora[k]=(c.dora[k] or 0)+1
    end
    if view.pending then take(view.pending.tile) end
    local highest,second=-math.huge,-math.huge
    for _,p in ipairs(view.seats) do
        if p.score>highest then second,highest=highest,p.score elseif p.score>second then second=p.score end
    end
    local last=view.handNumber==4 and view.roundWind>=(view.matchLength=="east" and 1 or 2)
    c.protect=last and c.p.score==highest and highest-second>=4000
    c.chase=last and highest-c.p.score>=4000
    return c
end
-- Cache suit decompositions rather than walking the whole hand hundreds of
-- times per decision. A state stores the most partial blocks for each
-- (complete sets, head pair) combination; fewer partials are dominated.
function AI.shanten(hand,melds,cache)
    cache=cache or {}
    local function suit(counts,honors)
        local key=(honors and "H" or "S")..string.char(unpack(counts))
        if cache[key] then return cache[key] end
        local first
        for i,n in ipairs(counts) do if n>0 then first=i; break end end
        if not first then return {[0]=0} end
        local out={}
        local function branch(indices,sets,pair,partial)
            for _,i in ipairs(indices) do counts[i]=counts[i]-1 end
            for state,blocks in pairs(suit(counts,honors)) do
                local ns,np=math.floor(state/2)+sets,state%2+pair
                if ns<=4 and np<=1 then
                    local nextState=ns*2+np
                    out[nextState]=math.max(out[nextState] or -1,math.min(4,blocks+partial))
                end
            end
            for _,i in ipairs(indices) do counts[i]=counts[i]+1 end
        end
        local i=first
        branch({i},0,0,0)
        if counts[i]>=3 then branch({i,i,i},1,0,0) end
        if counts[i]>=2 then branch({i,i},0,1,0); branch({i,i},0,0,1) end
        if not honors then
            if i<=7 and counts[i+1]>0 and counts[i+2]>0 then branch({i,i+1,i+2},1,0,0) end
            for d=1,2 do if i+d<=9 and counts[i+d]>0 then branch({i,i+d},0,0,1) end end
        end
        cache[key]=out; return out
    end
    local counts=R.counts(hand); local states={[0]=0}; local open=#melds
    for section=0,3 do
        local values={}; for i=1,(section==3 and 7 or 9) do values[i]=counts[section*9+i] end
        local nextStates={}
        for a,pa in pairs(states) do for b,pb in pairs(suit(values,section==3)) do
            local sets,pair=math.floor(a/2)+math.floor(b/2),a%2+b%2
            if sets+open<=4 and pair<=1 then
                local key=sets*2+pair
                nextStates[key]=math.max(nextStates[key] or -1,math.min(4,pa+pb))
            end
        end end
        states=nextStates
    end
    local best=8
    for state,partial in pairs(states) do
        local sets,pair=math.floor(state/2)+open,state%2
        best=math.min(best,8-2*sets-math.min(partial,4-sets)-pair)
    end
    if open==0 then
        local pairs,unique,orphans,orphanPair=0,0,0,0
        for k,n in ipairs(counts) do
            if n>0 then unique=unique+1; if not simple(k) then orphans=orphans+1 end end
            if n>=2 then pairs=pairs+1; if not simple(k) then orphanPair=1 end end
        end
        best=math.min(best,6-pairs+math.max(0,7-unique),13-orphans-orphanPair)
    end
    return best
end
local function shanten(c,hand,melds)
    local key=#melds..":"..string.char(unpack(R.counts(hand)))
    if c.cache[key]==nil then
        c.suits=c.suits or {}
        c.cache[key]=AI.shanten(hand,melds,c.suits)
    end
    return c.cache[key]
end
local function bonus(c,hand,melds)
    local n=0
    local function add(t) n=n+(c.dora[t.kind] or 0)+(t.red and 1 or 0) end
    for _,t in ipairs(hand) do add(t) end
    for _,m in ipairs(melds) do for _,t in ipairs(m.tiles) do add(t) end end
    return n
end
local function danger(c,k)
    local total=0
    for _,threat in ipairs(c.threats) do
        if not threat.discards[k] then
            local risk
            if k>27 then risk=1+c.unseen[k]*1.5
            else
                local rank=(k-1)%9+1
                risk=(rank==1 or rank==9) and 4 or ((rank==2 or rank==8) and 6 or 8)
                -- Suji is only a discount: closed/edge/pair waits remain possible.
                if (rank>3 and threat.discards[k-3]) or (rank<7 and threat.discards[k+3]) then risk=risk*.7 end
                if (rank>1 and c.unseen[k-1]==0) or (rank<9 and c.unseen[k+1]==0) then risk=risk*.75 end
            end
            total=total+risk*threat.weight
        end
    end
    return total
end
local function openYaku(view,hand,melds)
    local allSimple,suit,oneSuit=true,nil,true
    local function inspect(t)
        if not simple(t.kind) then allSimple=false end
        if t.kind<=27 then
            local s=math.floor((t.kind-1)/9)
            if suit and suit~=s then oneSuit=false end
            suit=s
        end
    end
    for _,m in ipairs(melds) do
        if m.type~="chi" and valueHonor(m.tiles[1].kind,view) then return true end
        for _,t in ipairs(m.tiles) do inspect(t) end
    end
    for _,t in ipairs(hand) do inspect(t) end
    return allSimple or oneSuit
end
local function waitValue(c,hand,melds,discarded)
    local out={live=0,dama=0,riichi=0,ronLive=0,furiten=c.p.tempFuriten or c.p.riichiFuriten or false}
    local waits=R.waits(hand,melds)
    for _,k in ipairs(waits) do
        if (discarded and discarded.kind==k) or (c.p.discardKinds or {})[k] then out.furiten=true end
    end
    for _,k in ipairs(waits) do
        local n=c.unseen[k]
        if n>0 then
            out.live=out.live+n
            local h={}; for _,t in ipairs(hand) do h[#h+1]=t end; h[#h+1]={kind=k}
            local ctx={seatWind=c.p.wind,roundWind=c.view.roundWind,dealer=c.p.isDealer,
                winKind=k,tsumo=false,riichi=c.p.riichi,indicators=c.view.indicators}
            local sc=R.score(h,melds,ctx)
            if sc then out.dama=out.dama+sc.value*n; out.ronLive=out.ronLive+n end
            if R.closed(melds) then ctx.riichi=true; sc=R.score(h,melds,ctx) end
            if sc then out.riichi=out.riichi+sc.value*n end
        end
    end
    if out.live>0 then out.dama=out.dama/out.live; out.riichi=out.riichi/out.live end
    return out
end
local function effective(c,hand,melds,current)
    local counts=R.counts(hand); local total=0
    for k=1,34 do
        if c.unseen[k]>0 and counts[k]<4 then
            hand[#hand+1]={kind=k}
            if shanten(c,hand,melds)<current then total=total+c.unseen[k] end
            hand[#hand]=nil
        end
    end
    return total
end
local function chooseHard(c,hand,melds,allowed)
    local candidates,bestShanten={},99
    local counts=R.counts(hand); local byKind={}
    for _,t in ipairs(hand) do if allowed[t.id] then
        local item=byKind[t.kind]
        if not item then
            local h=without(hand,{t.id})
            item={hand=h,shanten=shanten(c,h,melds)}; byKind[t.kind]=item
        end
        local keep=utility(t,counts)+(c.dora[t.kind] or 0)*5
        if valueHonor(t.kind,c.view) then keep=keep+2 end
        candidates[#candidates+1]={tile=t,shape=item,keep=keep,risk=danger(c,t.kind)}
        bestShanten=math.min(bestShanten,item.shanten)
    end end
    local best,bestCost,attackValue,bestWaits=nil,math.huge,0,0
    for _,x in ipairs(candidates) do if x.shape.shanten==bestShanten then
        local shape=x.shape
        if not shape.effective then shape.effective=effective(c,shape.hand,melds,bestShanten) end
        if bestShanten==0 then
            -- Physical red/normal copies have different hand values.
            x.wait=waitValue(c,without(hand,{x.tile.id}),melds,x.tile)
            attackValue=math.max(attackValue,x.wait.riichi)
            bestWaits=math.max(bestWaits,x.wait.live)
        end
        local cost=-shape.effective*3+x.keep+x.risk*(c.protect and 5 or 1.5)
        if x.wait then
            cost=cost-(x.wait.riichi/2000)
            if x.wait.furiten then cost=cost+18 end
            if not R.closed(melds) and x.wait.ronLive==0 then cost=cost+100 end
        elseif not R.closed(melds) and not openYaku(c.view,shape.hand,melds) then cost=cost+80 end
        if cost<bestCost then best,bestCost=x,cost end
    end end
    local fold=#c.threats>0 and not c.p.riichi and
        (bestShanten>=2 or (bestShanten==1 and bonus(c,hand,melds)<2) or
        (bestShanten==0 and (bestWaits==0 or (attackValue<3900 and bestWaits<4))) or (c.protect and bestShanten>0))
    if c.chase and bestShanten<=1 and (bestShanten~=0 or bestWaits>0) then fold=false end
    if fold then
        bestCost=math.huge
        for _,x in ipairs(candidates) do
            local cost=x.risk*1000+x.shape.shanten*50+x.keep
            if cost<bestCost then best,bestCost=x,cost end
        end
    end
    return best,fold
end
local function hardDiscard(view)
    if view.turn~=view.viewer or view.status~="playing" or view.phase~="discard" then return nil end
    local c=context(view); local allowed={}; for _,id in ipairs(view.discardIds) do allowed[id]=true end
    local best,fold=chooseHard(c,c.p.hand,c.p.melds,allowed)
    return best and best.tile.id,best,fold,c
end
local function hardAction(view)
    local p,options=view.seats[view.viewer],view.options or {}
    for _,o in ipairs(options) do if o.kind=="ron" or o.kind=="tsumo" then return o.id end end
    local c=context(view)
    for _,o in ipairs(options) do if o.kind=="kyuushu" then
        local unique=0; local counts=R.counts(p.hand)
        for k=1,34 do if not simple(k) and counts[k]>0 then unique=unique+1 end end
        if unique<11 then return o.id end
    end end
    if view.phase=="response" then
        local baseline=shanten(c,p.hand,p.melds); local best,bestCost
        for _,o in ipairs(options) do if o.kind=="chi" or o.kind=="pon" or o.kind=="minkan" then
            local h=without(p.hand,o.ids); local used={}; for _,id in ipairs(o.ids) do used[id]=true end
            local tiles={view.pending.tile}; for _,t in ipairs(p.hand) do if used[t.id] then tiles[#tiles+1]=t end end
            local melds={}; for _,m in ipairs(p.melds) do melds[#melds+1]=m end
            melds[#melds+1]={type=o.kind,open=true,tiles=tiles}
            if openYaku(view,h,melds) and (o.kind~="minkan" or (#c.threats==0 and view.remaining>=12)) then
                local sh,outs,risk,fold
                if o.kind=="minkan" then
                    sh=shanten(c,h,melds); outs=effective(c,h,melds,sh); risk=0
                else
                    local allowed={}; local forbidden=o.forbidden or {[view.pending.tile.kind]=true}
                    for _,t in ipairs(h) do if not forbidden[t.kind] then allowed[t.id]=true end end
                    local choice; choice,fold=chooseHard(c,h,melds,allowed)
                    if choice then sh=choice.shape.shanten; outs=choice.shape.effective or 0; risk=choice.risk end
                end
                if sh and sh<baseline and not fold and (#c.threats==0 or (sh==0 and bonus(c,h,melds)>=2)) then
                    local cost=sh*100-outs*2+(risk or 0)*5
                    if not bestCost or cost<bestCost then best,bestCost=o.id,cost end
                end
            end
        end end
        if best then return best end
        for _,o in ipairs(options) do if o.kind=="pass" then return o.id end end
        return nil
    end
    local discard,choice,fold=hardDiscard(view)
    if not discard then return nil end
    -- Do not give an opponent extra dora/rob-kan chances under a threat,
    -- or break a useful shape merely because four identical tiles exist.
    if #c.threats==0 and not fold and view.remaining>=12 and not c.protect then
        for _,o in ipairs(options) do if o.kind=="ankan" or o.kind=="kakan" then
            local h=without(p.hand,o.ids); local melds={}
            for _,m in ipairs(p.melds) do melds[#melds+1]=m end
            if o.kind=="ankan" then
                local tiles={}; for _,t in ipairs(p.hand) do for _,id in ipairs(o.ids) do if t.id==id then tiles[#tiles+1]=t end end end
                melds[#melds+1]={type="ankan",open=false,tiles=tiles}
            end
            if shanten(c,h,melds)<=choice.shape.shanten then return o.id end
        end end
    end
    for _,o in ipairs(options) do if o.kind=="riichi" and o.ids[1]==discard and not fold then
        local w=choice.wait
        if w and w.live>0 and view.remaining>=8 then
            local dama=w.dama>0 and not w.furiten
            local enoughToPass=c.chase and w.dama>0
            if enoughToPass then
                for _,other in ipairs(view.seats) do if other.score>p.score+w.dama then enoughToPass=false end end
            end
            if (not dama or (w.live>=3 and w.dama<7700 and not c.protect and not enoughToPass)) then return o.id end
        end
    end end
    return "discard:"..discard
end
function AI.chooseAction(view)
    if view.aiDifficulty=="hard" then return hardAction(view) end
    return easyAction(view)
end
-- Last-resort legal move: pass a call window, otherwise discard the drawn
-- tile (or any legal tile). Used when a policy errors or returns nothing.
function AI.fallbackAction(view)
    local options=view.options or {}
    if view.phase=="response" then
        for _,o in ipairs(options) do if o.kind=="pass" then return o.id end end
        return options[1] and options[1].id
    end
    local ids=view.discardIds or {}
    for _,id in ipairs(ids) do if id==view.drawnId then return "discard:"..id end end
    if ids[1] then return "discard:"..ids[1] end
    return options[1] and options[1].id
end
function AI.safeAction(view)
    local ok,action=pcall(AI.chooseAction,view)
    if ok and action then return action end
    return AI.fallbackAction(view),not ok and tostring(action) or "AI가 행동을 고르지 못했습니다."
end
