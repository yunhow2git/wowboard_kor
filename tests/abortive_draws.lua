local M=...
local G,A=M.Game,M.App
local F=love.filesystem.load('tests/fixtures.lua')(M)
local checks=0
local function check(v,m) checks=checks+1; assert(v,m) end
local function tile(g,seat,kind)
    for _,t in ipairs(g.seats[seat].hand) do if t.kind==kind then return t.id end end
    error('missing fixture tile')
end
local function conserved(g)
    local seen,n={},0
    local function take(t) check(not seen[t.id],'physical tile appears once'); seen[t.id]=true; n=n+1 end
    for _,p in ipairs(g.seats) do
        for _,t in ipairs(p.hand) do take(t) end
        for _,t in ipairs(p.discards) do take(t) end
        for _,m in ipairs(p.melds) do for _,t in ipairs(m.tiles) do take(t) end end
    end
    for i=g.cursor,#g.wall do take(g.wall[i]) end
    for _,t in ipairs(g.deadWall) do take(t) end
    check(n==136,'all physical tiles conserved')
    local total=g.riichiSticks*1000; for _,p in ipairs(g.seats) do total=total+p.score end
    check(total==100000,'points including riichi deposits conserved')
end
local function fourRiichi(ron)
    local core='123456m234p678s'
    local g=F.game({[1]=core..(ron and '7z' or '1z'),[2]=core..'2z',[3]=core..'3z',[4]=core..'47z'},{turn=4})
    for i=1,3 do g.seats[i].riichi=true; g.seats[i].score=24000 end
    g.riichiSticks=3; return g
end
local g=fourRiichi()
g.matchLength='east'; g.handNumber=4; g.dealer=4
assert(G.discard(g,4,tile(g,4,34),g.revision,true)); F.pass(g)
check(g.status=='finished' and g.result.reason=='사가리치','four accepted riichi abort')
check(g.riichiSticks==4 and g.seats[4].score==24000,'fourth deposit accepted before abort')
check(not g.result.matchEnded and g.result.dealerContinues,'abort continues dealer even in final hand')
for i=1,4 do check(g.result.deltas[i]==0 and g.result.revealedHands[i],'no noten payment and all riichi hands revealed') end
conserved(g)
local nextGame=assert(G.nextHand(g))
check(nextGame.honba==1 and nextGame.riichiSticks==4 and nextGame.dealer==4 and nextGame.handNumber==4,'abort carries honba deposits and dealer')
g=fourRiichi(true)
assert(G.discard(g,4,tile(g,4,34),g.revision,true))
check(g.phase=='response' and g.status=='playing','fourth riichi waits for ron')
check(g.seats[4].score==25000 and g.riichiSticks==3,'fourth deposit remains pending')
assert(G.act(g,1,assert(F.option(g,1,'ron')).id,g.revision)); F.pass(g)
check(g.result.type=='win' and not g.seats[4].riichi,'ron takes priority and cancels fourth riichi')
check(g.result.riichiSticks==3,'only accepted deposits paid to winner'); conserved(g)
g=fourRiichi(true)
assert(G.discard(g,4,tile(g,4,34),g.revision,true)); F.pass(g)
check(g.result.reason=='사가리치','passing ron permits four-riichi abort'); conserved(g)
g=fourRiichi(); g.seats[1].riichi=false; g.seats[1].score=25000; g.riichiSticks=2
assert(G.discard(g,4,tile(g,4,34),g.revision,true)); F.pass(g)
check(g.status=='playing','three riichi do not abort'); conserved(g)

local function fourWinds()
    local hands={}; for i=1,4 do hands[i]='123456m234p678s12z' end
    local game=F.game(hands,{turn=4}); game.anyCall=false
    for i=1,4 do game.seats[i].drawCount=1 end
    for i=1,3 do
        local p=game.seats[i]
        for j,t in ipairs(p.hand) do if t.kind==28 then
            p.discards[1]=table.remove(p.hand,j); p.discardKinds[28]=true; break
        end end
    end
    return game
end
g=fourWinds(); assert(G.discard(g,4,tile(g,4,28),g.revision)); F.pass(g)
check(g.result and g.result.reason=='사풍연타','four identical first wind discards abort')
check(next(g.result.revealedHands)==nil,'four-winds abort does not expose concealed hands'); conserved(g)
g=fourWinds(); g.anyCall=true
assert(G.discard(g,4,tile(g,4,28),g.revision)); F.pass(g)
check(g.status=='playing','a prior call disables four winds'); conserved(g)
g=fourWinds()
local p=g.seats[1]; p.hand[#p.hand+1]=table.remove(p.discards,1); p.discardKinds={}
for j,t in ipairs(p.hand) do if t.kind==29 then p.discards[1]=table.remove(p.hand,j); p.discardKinds[29]=true; break end end
assert(G.discard(g,4,tile(g,4,28),g.revision)); F.pass(g)
check(g.status=='playing','mixed first wind discards do not abort'); conserved(g)

local function nine(spec,seat)
    seat=seat or 1
    local game=F.game({[seat]=spec or '19m19p19s123z234m55p'},{turn=seat})
    game.anyCall=false; game.seats[seat].drawCount=1; return game
end
for seat=1,4 do
    g=nine(nil,seat)
    local option=assert(F.option(g,seat,'kyuushu'))
    check(M.AI.chooseAction(G.view(g,seat))==option.id,'AI chooses available abort before discarding')
    assert(G.act(g,seat,option.id,g.revision))
    check(g.result.reason=='구종구패' and g.result.dealerContinues,'nine distinct terminals abort on own first draw')
    check(g.result.revealedHands[seat] and #g.result.revealedHands[seat].hand==14,'declarer reveals complete hand')
    for i=1,4 do if i~=seat then check(not g.result.revealedHands[i],'other concealed hands stay private') end end
    conserved(g)
end
g=nine('19m19p19s12z234m555p'); check(not F.option(g,1,'kyuushu'),'eight distinct kinds with duplicates do not qualify')
g=nine(); g.anyCall=true; check(not F.option(g,1,'kyuushu'),'prior chi pon or kan cancels nine-terminals option')
g=nine(); g.seats[1].drawCount=2; check(not F.option(g,1,'kyuushu'),'second draw cannot declare nine terminals')
g=nine(); local app=A.new(1); app.game=g
local shown=false
for _,n in ipairs(M.Scene.build(app)) do if n.action=='option:kyuushu' then
    shown=n.text=='구종구패' and n.role=='turn-action' and n.x>=763 and n.x+n.w<=1043
end end
check(shown,'nine-terminals button uses shared action area')
A.action(app,'option:kyuushu')
check(app.announcement and app.announcement.kind=='draw' and app.announcement.remaining==1.5,'abort uses 1.5 second finish announcement')
g=nine(); assert(G.discard(g,1,g.drawnId,g.revision)); F.pass(g)
check(g.status=='playing' and not F.option(g,1,'kyuushu'),'player may continue by discarding')
g=nine('119m19p19s1234567z')
check(F.option(g,1,'tsumo') and F.option(g,1,'kyuushu'),'winning first hand may choose tsumo or abort')
check(M.AI.chooseAction(G.view(g,1))==F.option(g,1,'tsumo').id,'AI prioritizes tsumo over abort')
-- Existing multi-owner four-kan draw remains enabled.
g=F.reveal('abort'); check(g.result.reason=='사깡산료','existing four-kan abort preserved'); conserved(g)
return checks
