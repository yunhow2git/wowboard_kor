local M=...
local R,G=M.Rules,M.Game
local F=love.filesystem.load('tests/fixtures.lua')(M)
local checks=0
local function check(c,m) checks=checks+1; assert(c,m) end
local function eq(a,b,m) check(a==b,(m or 'equality')..': '..tostring(a)..' ~= '..tostring(b)) end
local function score(s,ctx,melds)
    ctx=ctx or {}; local h=F.tiles(s); ctx.winKind=ctx.winKind or h[#h].kind
    ctx.seatWind=ctx.seatWind or 2; ctx.roundWind=ctx.roundWind or 1
    local result,err=R.score(h,melds or {},ctx); assert(result,s..": "..tostring(err)); return result
end
local function yaku(s,name)
    for _,y in ipairs(s.yaku) do if y.name==name then return true end end; return false
end
local p=score('123456m23455p678s',{tsumo=true,winKind=24})
eq(p.han,2,'pinfu tsumo han'); eq(p.fu,20,'pinfu tsumo fu'); eq(p.value,1500,'pinfu tsumo payment')
p=score('123456m23455p678s',{winKind=24})
eq(p.han,1,'pinfu ron han'); eq(p.fu,30,'pinfu ron fu'); eq(p.value,1000,'pinfu ron payment')
p=score('1122m3344p5566s77z')
eq(p.han,2,'seven pairs han'); eq(p.fu,25,'seven pairs fu'); eq(p.value,1600,'seven pairs ron')
check(#R.shapes(F.tiles('111122m3344p5566s'),{})==0,'quad is not two chiitoi pairs')
p=score('19m19p19s12345677z'); check(yaku(p,'국사무쌍'),'kokushi'); eq(p.base,8000)
p=score('111222333m444p55s',{tsumo=true}); check(yaku(p,'사암각'),'suuankou')
p=score('111222333m444p55s',{winKind=13}); check(not yaku(p,'사암각') and yaku(p,'삼암각'),'ron triplet is open for sanankou')
p=score('111222333m444p55s',{winKind=23}); check(yaku(p,'사암각'),'suuankou tanki ron')
p=score('123m55p555666777z'); check(yaku(p,'대삼원'),'daisangen')
p=score('11123456789995m'); check(yaku(p,'구련보등'),'chuuren')
p=score('111m999p111s22233z',{winKind=1}); check(yaku(p,'혼노두') and yaku(p,'또이또이'),'honroutou')
p=score('123123m789p789s11z',{winKind=1}); check(yaku(p,'찬타') and yaku(p,'이페코'),'chanta iipeikou')
p=score('123123m789p789s11m',{winKind=1}); check(yaku(p,'준찬타'),'junchan')
p=score('123456789m23455p',{winKind=11}); check(yaku(p,'일기통관'),'ittsuu')
p=score('123m123p123789s55p',{winKind=27}); check(yaku(p,'삼색동순'),'sanshoku')
p=score('123123m456456p77s',{winKind=25}); check(yaku(p,'량페코') and not yaku(p,'이페코'),'ryanpeikou suppression')
p=score('123456m789p22211z',{winKind=28,seatWind=1,riichi=true}); eq(p.fu,50,'double wind pair/triplet fu case')
local open={{type='chi',open=true,tiles=F.tiles('123m')}}
local no,err=R.score(F.tiles('456p789s1122z'),open,{winKind=28,seatWind=2,roundWind=1,indicators=F.tiles('999m')})
check(not no,'incomplete hand not accepted')
no=R.score(F.tiles('456p789s234m55z'),open,{winKind=2,seatWind=2,roundWind=1,indicators=F.tiles('111m')})
check(not no,'dora cannot supply a yaku')
local value=R.basePoints(3,60); eq(value,1920,'no kiriage'); eq(R.basePoints(4,40),2000); eq(R.basePoints(6,30),3000)
eq(R.basePoints(8,30),4000); eq(R.basePoints(11,30),6000); eq(R.basePoints(13,30),8000)
local d=R.payments({base=240},2,1,3,2); eq(d[2],1600); eq(d[3],-1600)
d=R.payments({base=320},1,1,nil,1); eq(d[1],2400); eq(d[2],-800)
eq(R.doraKind(9),1); eq(R.doraKind(31),28); eq(R.doraKind(34),32)
eq(R.shanten(F.tiles('123456m23455p67s'),{}),0,'standard tenpai')
eq(R.shanten(F.tiles('1122m3344p5566s7z'),{}),0,'chiitoi tenpai')
eq(#R.waits(F.tiles('19m19p19s1234567z'),{}),13,'kokushi 13 waits')
-- Independent scoring-table expectations, including rounding and limits.
for _,case in ipairs({{1,30,1000,1500},{1,40,1300,2000},{2,70,4500,6800},{3,25,3200,4800},{4,30,7700,11600},{5,30,8000,12000},{6,30,12000,18000}}) do
    local base=R.basePoints(case[1],case[2])
    eq(R.payments({base=base},2,1,3,0)[2],case[3],'nondealer ron table')
    eq(R.payments({base=base},1,1,3,0)[1],case[4],'dealer ron table')
end
p=score('11223344556677m',{winKind=7}); check(yaku(p,'량페코') and yaku(p,'청일색'),'best ambiguous decomposition')
p=score('123456m23455p678s',{tsumo=true,winKind=24,riichi=true,indicators=F.tiles('44p'),uraIndicators=F.tiles('3p')})
eq(p.dora,4,'duplicate dora indicators'); eq(p.ura,1,'ura for riichi'); eq(p.han,8)
p=score('123456m23455p678s',{tsumo=true,winKind=24,uraIndicators=F.tiles('44p')}); eq(p.ura,0,'ura needs riichi')
local meld={{type='pon',open=true,tiles=F.tiles('555z')}}
p=score('123m456p789s22p',{winKind=27},meld); eq(p.han,1); eq(p.fu,30); check(yaku(p,'역패 · 백'))
p=score('234m456p678s22p',{winKind=24,tsumo=true},{{type='chi',open=true,tiles=F.tiles('345m')}})
check(yaku(p,'탕야오') and not yaku(p,'멘젠쯔모'),'open tanyao')
local function invariant(g)
    local seen,total,red={},0,0
    local function take(t)
        check(t and not seen[t.id],'duplicate physical tile'); seen[t.id]=true; total=total+1; red=red+(t.red and 1 or 0)
    end
    local scores=g.riichiSticks*1000
    for seat,p in ipairs(g.seats) do
        scores=scores+p.score
        for _,t in ipairs(p.hand) do take(t) end
        for _,m in ipairs(p.melds) do for _,t in ipairs(m.tiles) do take(t) end end
        for _,t in ipairs(p.discards) do take(t) end
        if g.status=='playing' then
            local extra=g.phase=='discard' and g.turn==seat or (g.phase=='response' and g.pending.kan and g.pending.source==seat)
            eq(#p.hand,13-3*#p.melds+(extra and 1 or 0),'concealed hand size')
        end
    end
    for i=g.cursor,#g.wall do take(g.wall[i]) end
    for _,t in ipairs(g.deadWall) do take(t) end
    eq(total,136,'tile conservation'); eq(red,3,'red conservation'); eq(#g.deadWall,14,'dead wall size')
    eq(scores,100000,'points plus riichi deposits conserved')
end
local function action(g,seat,kind)
    local o=assert(F.option(g,seat,kind),'missing option '..kind)
    local ok,err=G.act(g,seat,o.id,g.revision); check(ok,err); return o
end
local g=G.new(777); invariant(g); eq(G.remaining(g),69)
for viewer=1,4 do
    local v=G.view(g,viewer); check(not v.wall and not v.deadWall and not v.seed,'private wall leak')
    for seat=1,4 do eq(v.seats[seat].hand~=nil,viewer==seat,'opponent hand leak') end
end
local id=g.seats[1].hand[1].id
eq(G.discard(g,2,id,0),false,'out of turn'); eq(G.discard(g,1,999,0),false,'unowned'); eq(G.discard(g,1,id,9),false,'stale')
check(G.discard(g,1,id,0),'valid discard'); eq(G.discard(g,1,id,0),false,'duplicate')
-- Riichi requires a tenpai discard, deposits once, then locks the hand.
g=F.game({[1]='123456m23455p678s'})
local ri=assert(F.option(g,1,'riichi')); check(G.act(g,1,ri.id,g.revision)); F.pass(g)
eq(g.seats[1].score,24000); eq(g.riichiSticks,1); check(g.seats[1].riichi,'riichi state'); invariant(g)
g.turn=1; g.phase='discard'; g.pending=nil -- inspect lock without consuming another physical tile
local v=G.view(g,1); for _,allowed in ipairs(v.discardIds) do eq(allowed,g.drawnId,'riichi tsumogiri lock') end
-- Chi only from the previous seat; pon outranks chi regardless of response order.
g=F.game({[1]='123456789m12345p',[2]='23m456789p12355s',[3]='11m456789s23455p'})
local discard=g.seats[1].hand[1].id; check(G.discard(g,1,discard,g.revision))
check(F.option(g,2,'chi'),'chi offered downstream'); check(not F.option(g,3,'chi'),'chi offered from wrong seat')
action(g,2,'chi'); action(g,3,'pon'); F.pass(g); eq(g.turn,3,'pon priority'); eq(#g.seats[3].melds,1); invariant(g)
check(g.seats[1].discardKinds[1],'called discard remains furiten history')
-- Open kan takes a replacement tile, preserves 14 dead-wall tiles and adds dora.
g=F.game({[1]='123456789m12345p',[2]='111m456789p1235s'})
check(G.discard(g,1,g.seats[1].hand[1].id,g.revision)); local before=G.remaining(g)
action(g,2,'minkan'); F.pass(g); eq(g.kanCount,1); eq(#G.indicators(g),2); eq(G.remaining(g),before-1); check(g.rinshan,'rinshan flag'); invariant(g)
-- Concealed and added kans, including a robbing-kan response.
g=F.game({[1]='1111m234p567s1122z'}); before=G.remaining(g)
action(g,1,'ankan'); F.pass(g); eq(g.kanCount,1); check(not g.seats[1].melds[1].open); eq(G.remaining(g),before-1); invariant(g)
g=F.game({[1]='1m234p567s1122z',[2]='23m123789p456s55z'}, {melds={[1]={{'pon','111m'}}}})
action(g,1,'kakan'); check(F.option(g,2,'ron'),'chankan offered with yaku'); action(g,2,'ron'); F.pass(g)
eq(g.status,'finished'); check(yaku(g.result.winners[1].score,'창깡'),'chankan scoring'); eq(g.kanCount,0,'robbed kan not completed'); invariant(g)
check(g.result.revealedHands[2] and g.result.revealedHands[2].reason:find('창깡'),'chankan winner hand revealed')
eq(g.result.revealedHands[2].winTile.id,g.result.winners[1].winTile.id,'robbed tile included in reveal')
-- Passing ron creates temporary furiten; riichi makes it last the hand.
g=F.game({[1]='123456789m12345p',[2]='23m123789p456s55z'})
g.seats[2].riichi=true; g.seats[2].riichiWaits=R.waits(g.seats[2].hand,{})
check(G.discard(g,1,g.seats[1].hand[1].id,g.revision)); action(g,2,'pass'); F.pass(g)
check(g.seats[2].riichiFuriten,'riichi pass furiten')
-- A hand can win on the final discard before exhaustive draw is settled.
g=F.game({[1]='123456789m12345p',[2]='23m123789p456s55z'})
g.seats[2].riichi=true; g.cursor=#g.wall+1
check(G.discard(g,1,g.seats[1].hand[1].id,g.revision)); action(g,2,'ron'); F.pass(g)
eq(g.result.type,'win'); check(yaku(g.result.winners[1].score,'하저로어'),'last discard yaku')
-- Actual tsumo settles scores and next hand carries the result.
g=F.result(); eq(g.result.type,'win'); invariant(g)
local nextGame=assert(G.nextHand(g)); eq(nextGame.honba,1); eq(nextGame.dealer,1); eq(nextGame.seats[1].score,g.seats[1].score); invariant(nextGame)
-- Chi executes without drawing and forbids same-tile/suji swap discards.
g=F.game({[1]='2345m456789p123s',[4]='123456789m12345p'},{turn=4})
check(G.discard(g,4,g.seats[4].hand[1].id,g.revision)); action(g,1,'chi'); F.pass(g)
eq(g.turn,1); eq(g.drawnId,nil); eq(#g.seats[1].hand,11); invariant(g)
for _,id in ipairs(G.view(g,1).discardIds) do
    for _,t in ipairs(g.seats[1].hand) do if t.id==id then check(t.kind~=1 and t.kind~=4,'chi kuikae restriction') end end
end
check(not F.option(g,1,'riichi'),'open hand cannot riichi')
-- Added kan succeeds when all players pass.
g=F.game({[1]='1m234p567s1122z'},{melds={[1]={{'pon','111m'}}}})
action(g,1,'kakan'); F.pass(g); eq(g.seats[1].melds[1].type,'kakan'); eq(g.kanCount,1); invariant(g)
-- Closed kan may be robbed only for kokushi, not for an ordinary hand.
g=F.game({[1]='1111m234p567s1122z',[2]='9m19p19s12345677z'})
action(g,1,'ankan'); check(F.option(g,2,'ron'),'kokushi can rob ankan'); action(g,2,'ron'); F.pass(g)
check(yaku(g.result.winners[1].score,'국사무쌍')); eq(g.kanCount,0); invariant(g)
-- Multiple ron is resolved together; deposits go to the nearest winner.
g=F.game({[1]='123456789m12345p',[2]='23m123789p456s55z',[3]='23m234678p789s66z'})
g.seats[2].riichi=true; g.seats[3].riichi=true; g.riichiSticks=2; g.seats[2].score=24000; g.seats[3].score=24000
check(G.discard(g,1,g.seats[1].hand[1].id,g.revision)); action(g,3,'ron')
eq(g.status,'playing','do not settle before all answers'); action(g,2,'ron'); F.pass(g)
eq(#g.result.winners,2); eq(g.result.winners[1].seat,2); eq(g.riichiSticks,0); invariant(g)
-- Own discard history blocks ron even when the currently offered tile differs.
g=F.game({[1]='123456789m12345p',[2]='23m123789p456s55z'})
g.seats[2].riichi=true; g.seats[2].discardKinds[4]=true
check(G.discard(g,1,g.seats[1].hand[1].id,g.revision)); check(not F.option(g,2,'ron'),'whole-wait furiten')
-- Temporary furiten clears on the next draw; passing riichi ron does not.
g=F.game({[1]='123456789m12345p',[2]='23m123789p456s55s'})
check(G.discard(g,1,g.seats[1].hand[1].id,g.revision)); check(F.option(g,2,'ron'))
action(g,2,'pass'); F.pass(g); eq(g.turn,2); check(not g.seats[2].tempFuriten,'temporary furiten clears on draw')
-- Riichi on a winning discard is not charged if an opponent rons it.
local wanted
g=F.game({[1]='123456m23455p67s3m',[2]='12m123p123789s55z'})
for _,o in ipairs(G.options(g,1)) do if o.kind=='riichi' then
    for _,t in ipairs(g.seats[1].hand) do if t.id==o.ids[1] and t.kind==3 then wanted=o end end
end end
check(wanted,'riichi candidate fixture'); check(G.act(g,1,wanted.id,g.revision)); action(g,2,'ron'); F.pass(g)
eq(g.riichiSticks,0); check(not g.seats[1].riichi); invariant(g)
-- Exhaustive draws distribute exactly 3,000 and rotate a noten dealer.
g=F.game({[1]='147m258p369s12345z',[2]='23m123789p456s55z',[3]='147m258p369s1234z',[4]='147m258p369s1234z'})
g.cursor=#g.wall+1
check(G.discard(g,1,g.seats[1].hand[#g.seats[1].hand].id,g.revision)); F.pass(g)
eq(g.result.type,'draw'); eq(g.result.deltas[2],3000); eq(g.result.deltas[1],-1000)
nextGame=G.nextHand(g); eq(nextGame.dealer,2); eq(nextGame.handNumber,2); eq(nextGame.honba,1)
-- A yaku-less completed shape still creates temporary furiten.
g=F.game({[1]='123456789m12345p',[3]='23m123789p456s55z'})
check(G.discard(g,1,g.seats[1].hand[1].id,g.revision)); F.pass(g)
check(g.seats[3].tempFuriten,'no-yaku completion causes temporary furiten')
-- Riichi kan preserves both waits and the structure; sequence reinterpretation is forbidden.
g=F.game({[1]='111m234p567s99p23s1m'})
g.seats[1].riichi=true
local h={}; for i=1,#g.seats[1].hand-1 do h[i]=g.seats[1].hand[i] end
g.seats[1].riichiWaits=R.waits(h,{})
check(F.option(g,1,'ankan'),'legal post-riichi kan')
action(g,1,'ankan'); F.pass(g); eq(#g.seats[1].melds,1); invariant(g)
g=F.game({[1]='11123444m567p99s1m'})
g.seats[1].riichi=true; h={}; for i=1,#g.seats[1].hand-1 do h[i]=g.seats[1].hand[i] end
g.seats[1].riichiWaits=R.waits(h,{})
check(not F.option(g,1,'ankan'),'post-riichi structural change rejected')
-- Insufficient score / remaining wall cannot offer riichi or an exhausted-wall kan.
g=F.game({[1]='123456m23455p678s'}); g.seats[1].score=900
check(not F.option(g,1,'riichi'),'insufficient deposit')
g.seats[1].score=25000; g.cursor=#g.wall-2
check(not F.option(g,1,'riichi'),'fewer than four live tiles')
g=F.game({[1]='1111m234p567s1122z'}); g.cursor=#g.wall+1
check(not F.option(g,1,'ankan'),'kan cannot consume an empty live wall')
-- Liability payment affects only the yakuman supplied by the responsible seat.
local yak={base=8000,yakuman=1,yaku={{name='대삼원',yakuman=1}}}
d=R.payments(yak,1,1,nil,1,{['대삼원']=3}); eq(d[1],48300); eq(d[3],-48300); eq(d[2],0)
d=R.payments(yak,2,1,4,1,{['대삼원']=3}); eq(d[2],32300); eq(d[3],-16000); eq(d[4],-16300)
yak={base=16000,yakuman=2,yaku={{name='대삼원',yakuman=1},{name='자일색',yakuman=1}}}
d=R.payments(yak,2,1,nil,1,{['대삼원']=3}); eq(d[2],64300); eq(d[1],-16100); eq(d[3],-40100); eq(d[4],-8100)
g=F.game({[1]='77z123m45p',[4]='7z123456789m1234p'},{turn=4,melds={[1]={{'pon','555z'},{'pon','666z'}}}})
check(G.discard(g,4,g.seats[4].hand[1].id,g.revision)); action(g,1,'pon'); F.pass(g)
eq(g.seats[1].liability['대삼원'],4,'dragon liability assigned to third supplier'); invariant(g)
-- Fourth kan by multiple players aborts only after allowing the final ron.
g=F.game({[1]='7777z123456m1p',[2]='147m258p369s1z',[3]='147m258p369s1z',[4]='147m258p369s1234z'},
    {melds={[1]={{'ankan','5555z'}},[2]={{'ankan','1111s'}},[3]={{'ankan','9999p'}}}})
action(g,1,'ankan'); F.pass(g); eq(g.kanCount,4); invariant(g)
check(G.discard(g,1,G.view(g,1).discardIds[1],g.revision)); F.pass(g)
eq(g.result.reason,'사깡산료'); invariant(g)
-- All four kans owned by one player do not abort, and a fifth is impossible.
g=F.game({[1]='7777z1m'},{melds={[1]={{'ankan','1111p'},{'ankan','5555p'},{'ankan','9999p'}}}})
action(g,1,'ankan'); F.pass(g); eq(g.kanCount,4); invariant(g)
check(not F.option(g,1,'ankan')); check(G.discard(g,1,G.view(g,1).discardIds[1],g.revision)); F.pass(g)
eq(g.status,'playing','single-owner four kans continues'); invariant(g)
-- Seeded complete games exercise calls, riichi, kan, responses and settlement.
local stats={wins=0,draws=0,calls=0,riichi=0,kans=0}
for seed=1,100 do
    g=G.new(seed); local steps=0
    while g.status=='playing' do
        steps=steps+1; check(steps<500,'table deadlock'); invariant(g)
        local seat=g.turn
        if g.phase=='response' then for i=1,4 do if #G.options(g,i)>0 then seat=i; break end end end
        local a=assert(M.AI.chooseAction(G.view(g,seat)),'AI legal action')
        if a:match('^riichi:') then stats.riichi=stats.riichi+1 end
        if a:match('^pon:') or a:match('^chi:') then stats.calls=stats.calls+1 end
        if a:match('kan:') then stats.kans=stats.kans+1 end
        local tid=tonumber(a:match('^discard:(%d+)$')); local ok,err
        if tid then ok,err=G.discard(g,seat,tid,g.revision) else ok,err=G.act(g,seat,a,g.revision) end
        check(ok,err)
    end
    invariant(g)
    if g.result.type=='win' then stats.wins=stats.wins+1 else stats.draws=stats.draws+1 end
end
check(stats.wins>0 and stats.calls>0 and stats.riichi>0,'simulation must exercise winning, calls and riichi')
local app=M.App.new(99); M.App.action(app,'pause'); M.App.update(app,10); eq(app.game.revision,0,'pause')
M.App.action(app,'gallery'); local count=0
for _,n in ipairs(M.Scene.build(app)) do if n.type=='tile' then count=count+1 end end; eq(count,38,'gallery')
local function sceneBounds(a)
    for _,n in ipairs(M.Scene.build(a)) do
        check(n.x>=0 and n.y>=0 and n.x+n.w<=1280.01 and n.y+n.h<=860.01,'UI outside viewport: '..tostring(n.text))
    end
end
app=M.App.new(321)
app.game=F.game({[1]='23m456789p12355s',[2]='147m258p369s1234z',[3]='147m258p369s1234z',[4]='123456789m12345p'},{turn=4})
check(G.discard(app.game,4,app.game.seats[4].hand[1].id,app.game.revision)); sceneBounds(app)
for _=1,5 do M.App.update(app,1) end
eq(app.game.phase,'response','human response is not auto-passed')
M.App.action(app,'choose:chi'); sceneBounds(app)
local chi=assert(F.option(app.game,1,'chi')); M.App.action(app,'option:'..chi.id)
for _=1,5 do M.App.update(app,1) end
eq(app.game.turn,1); eq(app.game.phase,'discard'); eq(#app.game.seats[1].melds,1)
sceneBounds(app)
local tid=G.view(app.game,1).discardIds[1]
M.App.action(app,'tile:'..tid); eq(app.selected,tid,'first click selects')
M.App.action(app,'tile:'..tid); eq(app.selected,nil,'second click discards')
app.game=F.game({[1]='123456m23455p678s'}); M.App.action(app,'riichi')
check(app.riichiSelecting,'riichi selection mode'); sceneBounds(app)
local riichi=assert(F.option(app.game,1,'riichi')); tid=riichi.ids[1]
M.App.action(app,'tile:'..tid); M.App.action(app,'tile:'..tid)
check(app.game.seats[1].riichi and not app.riichiSelecting,'riichi selection submits')
app.game=F.result(); app.resultIndex=1; sceneBounds(app)
M.App.action(app,'next'); eq(app.game.status,'playing'); eq(app.game.honba,1); sceneBounds(app)
-- Hover advice is read-only and distinguishes a no-yaku hand from no tenpai.
local hintGame,hoverId=F.hint('blocked')
local hint=G.discardAdvice(hintGame,1,hoverId)
check(not hint.legal and hint.reason:find('쿠이카에'),'blocked tile reason')
app=M.App.new(1); app.game=hintGame
local blockedNode
for _,n in ipairs(M.Scene.build(app)) do if n.role=='own-hand' and n.tileId==hoverId then blockedNode=n end end
check(blockedNode and blockedNode.dimmed and not blockedNode.action,'kuikae tile is shaded and unclickable')
check(blockedNode.tooltip:find('쿠이카에'),'disabled tiles still have hover help')
hintGame=F.game({[1]='111m456789p1235s',[4]='123456789m12345p'},{turn=4})
check(G.discard(hintGame,4,hintGame.seats[4].hand[1].id,hintGame.revision))
action(hintGame,1,'pon'); F.pass(hintGame); app.game=hintGame
local ponBlocked=0
for _,n in ipairs(M.Scene.build(app)) do if n.role=='own-hand' and n.dimmed then
    ponBlocked=ponBlocked+1; check(not n.action and n.tooltip:find('쿠이카에'),'pon restriction uses the same shading/help')
end end
eq(ponBlocked,1,'one remaining same-kind tile cannot be discarded after pon')
hintGame,hoverId=F.hint('furiten'); local revision=hintGame.revision
local handIds={}; for i,t in ipairs(hintGame.seats[1].hand) do handIds[i]=t.id end
hint=G.discardAdvice(hintGame,1,hoverId)
check(hint.legal and hint.tenpai and hint.furiten,'discard creating/preserving furiten warning')
eq(hintGame.revision,revision,'hover does not advance state')
for i,t in ipairs(hintGame.seats[1].hand) do eq(t.id,handIds[i],'hover preserves hand') end
invariant(hintGame)
app.game=hintGame; local badge
for _,n in ipairs(M.Scene.build(app)) do if n.role=='furiten-status' then badge=n end end
check(badge and badge.x==220 and badge.y>=785,'furiten badge below left of hand')
hintGame,hoverId=F.hint('no-yaku'); hint=G.discardAdvice(hintGame,1,hoverId)
check(hint.tenpai and hint.noYaku and #hint.ronWaits==0 and #hint.tsumoWaits==0,'open no-yaku forecast')
check(M.Scene.discardTooltip({kind=2},hint):find('현재 역 없음'),'no-yaku hover warning')
hintGame=F.game({[1]='123456m789p55z23s9m'})
hoverId=hintGame.seats[1].hand[#hintGame.seats[1].hand].id
hint=G.discardAdvice(hintGame,1,hoverId)
check(hint.tenpai and not hint.noYaku and #hint.ronWaits==0 and #hint.tsumoWaits>0,'menzen tsumo is not confused with no yaku')
hint=G.discardAdvice(hintGame,1,hoverId,true)
check(#hint.ronWaits>0,'planned riichi provides a yaku')
hintGame=F.game({[1]='147m258p369s12345z'})
hint=G.discardAdvice(hintGame,1,hintGame.drawnId)
check(not hint.tenpai and not hint.noYaku,'noten must not claim no yaku')
eq(M.Scene.discardTooltip({kind=32},hint),nil,'ordinary noten hover is hidden')
app.game=hintGame
for _,n in ipairs(M.Scene.build(app)) do if n.role=='own-hand' then
    check(n.tooltip==nil and n.suppressTooltip,'ordinary hands suppress tooltip and WoW name fallback')
end end
app.game=F.game({[1]='23m456789p12355s',[2]='147m258p369s1234z',[3]='147m258p369s1234z',[4]='123456789m12345p'},{turn=4})
check(G.discard(app.game,4,app.game.seats[4].hand[1].id,app.game.revision))
local responseButtons=0
for _,n in ipairs(M.Scene.build(app)) do if n.role=='discard-response' then
    responseButtons=responseButtons+1
    check(n.y+n.h<=670 and n.x+n.w<=1043 and n.size==22,'response aligned above prompt')
end end
eq(responseButtons,3,'ron chi pass fixture'); sceneBounds(app)
-- Called tiles track the supplier relative to their owner, including red fives.
for owner=1,4 do for relative=1,3 do
    for _,kind in ipairs({'pon','minkan','kakan'}) do
        local tiles=F.tiles(kind=='pon' and '555p' or '5555p'); tiles[1].red=true
        local meld={type=kind,tiles=tiles,from=(owner+relative-1)%4+1,calledId=2,addedId=kind=='kakan' and 4 or nil}
        local entries,span=M.Scene.meldLayout(meld,owner,27)
        local called,added,standing,seen=nil,nil,{},{}
        for _,e in ipairs(entries) do
            check(not seen[e.item.id],'meld displays physical tile once'); seen[e.item.id]=true
            if e.called then called=e elseif e.added then added=e else standing[#standing+1]=e end
            check(e.x>=0 and e.x+e.w<=span+.001 and e.y+e.h<=.001,'meld local bounds')
        end
        eq(#entries,#tiles); check(called and called.item.id==2 and not called.item.red,'exact called tile, not same-kind red tile')
        eq(called.rotation,-math.pi/2)
        if relative==3 then eq(called.x,0,'left supplier at left')
        elseif relative==1 then eq(called.x+called.w,span,'right supplier at right')
        else check(called.x>0 and called.x+called.w<span,'across supplier in middle') end
        if kind=='kakan' then check(added and added.item.id==4 and added.x==called.x and added.y+added.h<called.y,'added tile stacked above original call') end
        eq(meld.tiles[1].id,1,'layout does not mutate game ordering')
    end
end end
local sequence={type='chi',tiles=F.tiles('123m'),calledId=2,from=4}
local chiEntries=M.Scene.meldLayout(sequence,1,27)
eq(chiEntries[1].item.kind,2,'called middle tile moves left in chi'); eq(chiEntries[2].item.kind,1); eq(chiEntries[3].item.kind,3)
local concealed={type='ankan',tiles=F.tiles('1111z')}
for _,reveal in ipairs({false,true}) do
    local entries=M.Scene.meldLayout(concealed,1,27,reveal)
    for i,e in ipairs(entries) do eq(e.rotation,0); eq(not not e.hidden,not reveal and (i==1 or i==4),'ankan outside backs only during play') end
end
g=F.game({[1]='1m234p567s1122z'},{melds={[1]={{'pon','111m'}}}})
local originalCalled,originalFrom=g.seats[1].melds[1].calledId,g.seats[1].melds[1].from
local addedId=g.seats[1].hand[1].id
action(g,1,'kakan'); F.pass(g)
eq(g.seats[1].melds[1].addedId,addedId); eq(g.seats[1].melds[1].calledId,originalCalled); eq(g.seats[1].melds[1].from,originalFrom)
app=M.App.new(1); app.game=F.melds(); invariant(app.game); sceneBounds(app)
local angles={0,-math.pi/2,math.pi,math.pi/2}; local counts={0,0,0,0}; local ownGroupX={}
for _,n in ipairs(M.Scene.build(app)) do if n.role=='meld' then
    counts[n.seat]=counts[n.seat]+1
    if n.called or n.added then eq(n.rotation,angles[n.seat]-math.pi/2,'meld rotates in its owner coordinates') end
    if n.seat==1 then ownGroupX[n.meldIndex]=math.min(ownGroupX[n.meldIndex] or n.x,n.x) end
end end
eq(counts[1],14); eq(counts[2],3); eq(counts[3],4); eq(counts[4],3)
check(ownGroupX[1]>ownGroupX[2] and ownGroupX[2]>ownGroupX[3] and ownGroupX[3]>ownGroupX[4],'oldest meld on right')
app.game=F.melds(true); app.resultDetails=true; sceneBounds(app)
local resultMeldCount=0
for _,n in ipairs(M.Scene.build(app)) do if n.role=='meld' then
    resultMeldCount=resultMeldCount+1; check(n.y>=280 and n.y+n.h<=344,'result melds fit between hand and yaku')
end end
eq(resultMeldCount,14)
app=M.App.new(1)
local hoverTile
for _,n in ipairs(M.Scene.build(app)) do if n.role=='own-hand' then hoverTile=n; break end end
local restY=hoverTile.y
M.Scene.setHandHover(hoverTile,true)
eq(hoverTile.y,restY-10,'hover lifts hand to selection height')
check(M.Scene.hitTest(hoverTile,hoverTile.x+10,restY+hoverTile.h-1),'original bottom remains clickable without hover flicker')
check(M.Scene.hitTest(hoverTile,hoverTile.x+10,hoverTile.y+1),'raised top remains clickable')
check(not M.Scene.hitTest(hoverTile,hoverTile.x+10,restY+hoverTile.h+1),'leaving original bounds ends hover')
M.Scene.setHandHover(hoverTile,false); eq(hoverTile.y,restY,'hover leave restores position')
app.selected=hoverTile.tileId
for _,n in ipairs(M.Scene.build(app)) do if n.role=='own-hand' and n.tileId==app.selected then
    M.Scene.setHandHover(n,true); eq(n.y,702,'selected hover does not double lift')
    M.Scene.setHandHover(n,false); eq(n.y,702,'selected tile remains raised after leave')
end end
-- Result snapshots reveal only the required hands and are isolated from state.
for _,mode in ipairs({'ai-win','multi','draw','abort'}) do
    g=F.reveal(mode); invariant(g)
    local expected=mode=='ai-win' and {[2]=true} or (mode=='abort' and {[4]=true} or {[2]=true,[3]=true})
    for seat=1,4 do eq(g.result.revealedHands[seat]~=nil,not not expected[seat],'reveal policy '..mode..' seat '..seat) end
    local public=G.view(g,1).result
    local seat=mode=='abort' and 4 or 2
    local oldId=g.result.revealedHands[seat].hand[1].id
    public.revealedHands[seat].hand[1].id=-1
    eq(g.result.revealedHands[seat].hand[1].id,oldId,'public reveal snapshot is cloned')
    app=M.App.new(1); app.game=g; sceneBounds(app)
    local shown,winning=0,0
    for _,n in ipairs(M.Scene.build(app)) do
        if n.role=='result-hand' then
            check(expected[n.seat] and n.asset~='Back' and n.tileId~=nil,'only revealed hands are displayed'); shown=shown+1
        elseif n.role=='result-winning-tile' then winning=winning+1 end
        if n.role=='meld' then check(expected[n.seat],'omit melds of unrevealed players in results') end
    end
    check(shown>0,'overview contains revealed hands')
    eq(winning,#g.result.winners,'each winner has separated winning tile')
    local finished=g; local revision=g.revision
    M.App.action(app,'result-table'); check(app.resultTable,'result can be hidden'); sceneBounds(app)
    local hand,river,back=0,0,false
    for _,node in ipairs(M.Scene.build(app)) do
        if node.role=='own-hand' then hand=hand+1; check(not node.action,'finished tiles cannot be discarded') end
        if node.role=='discard' then river=river+1 end
        if node.action=='result-show' then back=true end
        check(node.role~='result-hand','result overlay is hidden')
    end
    check(hand>0 and back,'finished table shows hand and return button')
    local discarded=0; for _,seat in ipairs(g.seats) do discarded=discarded+#seat.discards end
    eq(river,discarded,'finished table preserves every discard')
    M.App.update(app,3); eq(app.game,finished,'review does not start a new hand'); eq(g.revision,revision,'review does not mutate finished game')
    M.App.action(app,'result-show'); check(not app.resultTable,'can return to results'); sceneBounds(app)
    M.App.action(app,'table'); check(app.resultTable,'top table navigation also opens finished table')
    M.App.action(app,'result-show')
    if mode=='draw' then
        check(#g.result.revealedHands[2].waits>0 and #g.result.revealedHands[3].waits>0,'draw shows waits including open tenpai')
        eq(g.result.deltas[1],-1500); eq(g.result.deltas[2],1500)
    elseif mode=='abort' then
        eq(g.result.reason,'사깡산료'); for _,delta in ipairs(g.result.deltas) do eq(delta,0) end
    end
    if #g.result.winners>0 then
        for index,winner in ipairs(g.result.winners) do
            M.App.action(app,'result-detail:'..index); check(app.resultDetails); eq(app.resultIndex,index); sceneBounds(app)
            M.App.action(app,'result-hands'); check(not app.resultDetails); sceneBounds(app)
        end
    end
end
check(love.filesystem.load('WowMahjong/UI/WoW.lua')~=nil,'WoW adapter parses')
checks=checks+love.filesystem.load('tests/wow_adapter.lua')(M)
checks=checks+love.filesystem.load('tests/board_games.lua')(M)
checks=checks+love.filesystem.load('tests/riichi_auto.lua')(M)
checks=checks+love.filesystem.load('tests/wait_tooltip.lua')(M)
checks=checks+love.filesystem.load('tests/announcements.lua')(M)
checks=checks+love.filesystem.load('tests/audio.lua')(M)
checks=checks+love.filesystem.load('tests/result_summary.lua')(M)
checks=checks+love.filesystem.load('tests/themes.lua')(M)
checks=checks+love.filesystem.load('tests/ai_names.lua')(M)
checks=checks+love.filesystem.load('tests/win_priority.lua')(M)
checks=checks+love.filesystem.load('tests/riichi_discard.lua')(M)
checks=checks+love.filesystem.load('tests/new_game.lua')(M)
checks=checks+love.filesystem.load('tests/match_length.lua')(M)
checks=checks+love.filesystem.load('tests/abortive_draws.lua')(M)
checks=checks+love.filesystem.load('tests/multiplayer.lua')(M)
for _,kind in ipairs({'chess','go','gomoku','janggi'}) do
    local app=love.filesystem.load('tests/multiplayer_preview.lua')(M,'flow-'..kind)
    check(app.page=='board' and app.board.kind==kind,'full multiplayer flow returns to the original solo board')
end
checks=checks+love.filesystem.load('tests/wow_network.lua')(M)
checks=checks+love.filesystem.load('tests/wow_join.lua')(M)
checks=checks+love.filesystem.load('tests/ai.lua')(M)
return string.format('PASS: %d assertions; 100 seeded games (%d wins, %d draws, %d calls, %d riichi, %d kans); scoring, priority, privacy and conservation.\n',checks,stats.wins,stats.draws,stats.calls,stats.riichi,stats.kans)
