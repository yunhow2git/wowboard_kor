local M=...
local F={}
function F.tiles(s)
    local out={}
    for digits,suit in s:gmatch("(%d+)([mpsz])") do
        local offset=({m=0,p=9,s=18,z=27})[suit]
        for d in digits:gmatch("%d") do out[#out+1]={kind=offset+tonumber(d),id=#out+1} end
    end
    return out
end
function F.game(hands,opts)
    opts=opts or {}
    local g=M.Game.new(opts.seed or 700)
    local pool=M.Tiles.newWall()
    local function take(kind)
        for i,t in ipairs(pool) do if not kind or t.kind==kind then return table.remove(pool,i) end end
        error("fixture exhausted kind "..tostring(kind))
    end
    for i,p in ipairs(g.seats) do p.hand={}; p.melds={}; p.discards={}; p.discardKinds={}; p.drawCount=2 end
    for seat,spec in pairs(hands or {}) do
        for _,t in ipairs(type(spec)=="string" and F.tiles(spec) or spec) do g.seats[seat].hand[#g.seats[seat].hand+1]=take(t.kind) end
    end
    for seat,p in ipairs(g.seats) do
        for _,spec in ipairs((opts.melds or {})[seat] or {}) do
            local tiles={}; for _,t in ipairs(F.tiles(spec[2])) do tiles[#tiles+1]=take(t.kind) end
            p.melds[#p.melds+1]={type=spec[1],open=spec[1]~="ankan",tiles=tiles,from=seat%4+1,calledId=tiles[1].id}
        end
    end
    for seat,p in ipairs(g.seats) do
        if not hands[seat] then for _=1,13-3*#p.melds do p.hand[#p.hand+1]=take() end end
    end
    g.deadWall={}; for _=1,14 do g.deadWall[#g.deadWall+1]=table.remove(pool) end
    g.wall=pool; g.cursor=1; g.turn=opts.turn or 1; g.phase="discard"; g.status="playing"
    g.anyCall=true; g.kanCount=0; g.rinshanIndex=1; g.indicator=g.deadWall[5]
    local h=g.seats[g.turn].hand; g.drawnId=h[#h].id
    for seat,p in ipairs(g.seats) do for _,m in ipairs(p.melds) do if #m.tiles==4 then g.kanCount=g.kanCount+1 end end end
    g.rinshanIndex=g.kanCount+1
    return g
end
function F.option(g,seat,kind)
    for _,o in ipairs(M.Game.options(g,seat)) do if o.kind==kind then return o end end
end
function F.pass(g)
    while g.phase=="response" do
        local advanced=false
        for seat=1,4 do
            local o=F.option(g,seat,"pass")
            if o then assert(M.Game.act(g,seat,o.id,g.revision)); advanced=true; break end
        end
        assert(advanced,"response deadlock")
    end
end
function F.result()
    local g=F.game({[1]="123456m23455p678s"})
    g.seats[1].riichi=true; g.seats[1].ippatsu=true; g.riichiSticks=2; g.seats[2].score=23000
    local o=assert(F.option(g,1,"tsumo")); assert(M.Game.act(g,1,o.id,g.revision))
    return g
end
function F.melds(result)
    local g=F.game({[1]="55z"},{melds={
        [1]={{"chi","123m"},{"pon","555p"},{"minkan","7777s"},{"kakan","1111z"}},
        [2]={{"pon","888p"}},[3]={{"kakan","9999s"}},[4]={{"chi","456m"}},
    }})
    local melds=g.seats[1].melds
    for i,from in ipairs({4,3,2,4}) do melds[i].from=from end
    melds[1].calledId=melds[1].tiles[2].id
    melds[2].calledId=melds[2].tiles[2].id
    melds[4].addedId=melds[4].tiles[4].id
    g.seats[2].melds[1].from=4
    g.seats[3].melds[1].from=4
    g.seats[3].melds[1].addedId=g.seats[3].melds[1].tiles[4].id
    g.seats[4].melds[1].from=3
    g.seats[4].melds[1].calledId=g.seats[4].melds[1].tiles[2].id
    if result then
        local o=assert(F.option(g,1,"tsumo")); assert(M.Game.act(g,1,o.id,g.revision))
    end
    return g
end
function F.reveal(mode)
    if mode=="final-rank" or mode=="final-win" then
        local seat=mode=="final-win" and 1 or 2
        local g=F.game({[seat]="123456m23455p678s"},{turn=seat})
        g.matchLength="south"; g.roundWind=2; g.handNumber=4; g.dealer=4
        assert(M.Game.act(g,seat,assert(F.option(g,seat,"tsumo")).id,g.revision)); return g
    end
    if mode=="four-riichi" then
        local core="123456m234p678s"
        local g=F.game({[1]=core.."1z",[2]=core.."2z",[3]=core.."3z",[4]=core.."47z"},{turn=4})
        for i=1,3 do g.seats[i].riichi=true; g.seats[i].score=24000 end
        g.riichiSticks=3
        local id; for _,t in ipairs(g.seats[4].hand) do if t.kind==34 then id=t.id end end
        assert(M.Game.discard(g,4,id,g.revision,true)); F.pass(g); return g
    end
    if mode=="ai-win" then
        local g=F.game({[2]="123456m23455p678s"},{turn=2})
        local o=assert(F.option(g,2,"tsumo")); assert(M.Game.act(g,2,o.id,g.revision)); return g
    elseif mode=="multi" or mode=="score-multi" then
        local g=F.game({[1]="123456789m12345p",[2]="23m123789p456s55z",[3]="23m234678p789s66z"})
        g.seats[2].riichi=true; g.seats[3].riichi=true
        if mode=="score-multi" then g.seats[2].ippatsu=true; g.seats[3].ippatsu=true end
        assert(M.Game.discard(g,1,g.seats[1].hand[1].id,g.revision))
        for _,seat in ipairs({2,3}) do local o=assert(F.option(g,seat,"ron")); assert(M.Game.act(g,seat,o.id,g.revision)) end
        F.pass(g); return g
    elseif mode=="draw" then
        local g=F.game({[1]="147m258p369s12347z",[2]="23m123789p456s55z",[3]="456p789s234m5z",[4]="147m258p369s1234z"},
            {melds={[3]={{"chi","123m"}}}})
        g.seats[2].riichi=true; g.seats[2].score=24000; g.riichiSticks=1
        -- Account for the live wall as prior discards, so conservation checks
        -- still apply to this deterministic end-of-wall fixture.
        for i=g.cursor,#g.wall do
            local p=g.seats[(i-g.cursor)%4+1]
            p.discards[#p.discards+1]=g.wall[i]; p.discardKinds[g.wall[i].kind]=true
        end
        g.cursor=#g.wall+1
        assert(M.Game.discard(g,1,g.seats[1].hand[#g.seats[1].hand].id,g.revision)); F.pass(g); return g
    elseif mode=="abort" then
        local g=F.game({[1]="7777z123456m1p",[2]="147m258p369s1z",[3]="147m258p369s1z",[4]="23m234678p456s22z"},
            {melds={[1]={{"ankan","6666z"}},[2]={{"ankan","1111s"}},[3]={{"ankan","9999p"}}}})
        g.seats[4].riichi=true; g.seats[4].score=24000; g.riichiSticks=1
        local o=assert(F.option(g,1,"ankan")); assert(M.Game.act(g,1,o.id,g.revision)); F.pass(g)
        assert(M.Game.discard(g,1,M.Game.view(g,1).discardIds[1],g.revision)); F.pass(g); return g
    end
    error("unknown reveal fixture: "..tostring(mode))
end
function F.hint(mode)
    if mode=="kyuushu" then
        local g=F.game({[1]="19m19p19s123z234m55p"})
        g.anyCall=false; g.seats[1].drawCount=1; return g
    end
    if mode=="turn-actions" then
        return F.game({[1]="111123m234p555s66z"})
    elseif mode=="riichi-actions" then
        local g=F.game({[1]="123456m23455p678s"})
        g.seats[1].riichi=true; g.seats[1].score=24000; g.riichiSticks=1
        local hand={}
        for _,tile in ipairs(g.seats[1].hand) do if tile.id~=g.drawnId then hand[#hand+1]=tile end end
        g.seats[1].riichiWaits=M.Rules.waits(hand,{})
        return g
    elseif mode=="riichi-ready" or mode=="riichi-status" then
        local g=F.game({[1]="123456m23455p67s9m",[2]="234m456p789s11z23s",
            [3]="678m123p234s22z78p",[4]="789m678p123s33z45m"})
        -- Keep the display fixture below four riichi, which now ends the hand.
        local lastRiichi=mode=="riichi-status" and 3 or 4
        for seat=2,lastRiichi do
            g.seats[seat].riichi=true; g.seats[seat].score=24000
            g.seats[seat].riichiWaits=M.Rules.waits(g.seats[seat].hand,{})
        end
        g.riichiSticks=lastRiichi-1
        if mode=="riichi-status" then
            assert(M.Game.act(g,1,"riichi:"..g.drawnId,g.revision)); F.pass(g)
        end
        return g
    elseif mode=="waits" or mode=="empty-waits" or mode=="wide-waits" then
        local g=F.game({[1]=mode=="wide-waits" and "19m19p19s1234567z2m" or "123456m23455p67s9m"})
        local function visible(kind,seat)
            for i,t in ipairs(g.wall) do if t.kind==kind then
                table.remove(g.wall,i)
                local p=g.seats[seat]
                p.discards[#p.discards+1]=t; p.discardKinds[kind]=true
                g.lastDiscard={seat=seat,tileId=t.id}; return
            end end
            error("missing visible fixture tile "..kind)
        end
        if mode~="wide-waits" then
            visible(23,2); visible(23,2); visible(26,3)
            if mode=="empty-waits" then visible(23,3); visible(23,4) end
        end
        return g,g.drawnId
    elseif mode=="blocked" then
        local g=F.game({[1]="2345m456789p123s",[2]="147m258p369s1234z",[3]="147m258p369s1234z",[4]="123456789m12345p"},{turn=4})
        assert(M.Game.discard(g,4,g.seats[4].hand[1].id,g.revision))
        local o=assert(F.option(g,1,"chi")); assert(M.Game.act(g,1,o.id,g.revision)); F.pass(g)
        for _,t in ipairs(g.seats[1].hand) do if g.seats[1].forbidden[t.kind] then return g,t.id end end
    elseif mode=="no-yaku" then
        local g=F.game({[1]="456p789s234m55z"},{melds={[1]={{"chi","123m"}}}})
        for _,t in ipairs(g.seats[1].hand) do if t.kind==2 then return g,t.id end end
    elseif mode=="furiten" then
        local g=F.game({[1]="123456m23455p678s"})
        for i,t in ipairs(g.wall) do if t.kind==26 then
            table.remove(g.wall,i); g.seats[1].discards[1]=t; g.seats[1].discardKinds[t.kind]=true
            g.lastDiscard={seat=1,tileId=t.id}; break
        end end
        return g,g.drawnId
    end
    error("unknown hint fixture: "..tostring(mode))
end
return F
