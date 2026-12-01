local M=...
local G,A,AI,W=M.Game,M.App,M.AI,M.Wire
local F=love.filesystem.load('tests/fixtures.lua')(M)
local checks=0
local function check(v,m) checks=checks+1; assert(v,m) end
local function action(g,level,seat)
    local view=G.view(g,seat or g.turn); view.aiDifficulty=level
    local before=W.encode(view)
    local selected=AI.chooseAction(view)
    check(W.encode(view)==before,'AI must not mutate its public snapshot')
    return selected
end
local function kind(g,id)
    for _,t in ipairs(g.seats[g.turn].hand) do if t.id==id then return t.kind end end
end
local function publicDiscard(g,seat,k)
    for i=g.cursor,#g.wall do if g.wall[i].kind==k then
        local t=table.remove(g.wall,i); local p=g.seats[seat]
        p.discards[#p.discards+1]=t; p.discardKinds[k]=true; return
    end end
    for other=2,4 do for i,t in ipairs(g.seats[other].hand) do if t.kind==k then
        g.seats[other].hand[i]=table.remove(g.wall)
        local p=g.seats[seat]; p.discards[#p.discards+1]=t; p.discardKinds[k]=true; return
    end end end
    error('missing fixture tile '..k)
end
-- Optimized evaluator must agree with the existing exact evaluator, including
-- open hands, seven pairs, orphans and suit-heavy overlapping shapes.
for seed=1,80 do
    local g=G.new(seed)
    for seat=1,4 do
        local hand={}; for _,t in ipairs(g.seats[seat].hand) do hand[#hand+1]=t end
        for open=0,4 do
            local melds={}; for i=1,open do melds[i]={} end
            check(AI.shanten(hand,melds)==M.Rules.shanten(hand,melds),'optimized shanten agrees with original')
            for _=1,3 do table.remove(hand) end
        end
    end
end
for _,spec in ipairs({'11223344556677m','1122334455667m','19m19p19s1234567z','1112345678999m','11112222333344m'}) do
    local hand=F.tiles(spec)
    check(AI.shanten(hand,{})==M.Rules.shanten(hand,{}),'special and dense shapes agree')
end
-- Settings apply on confirmation and persist across hands, views and rotation.
local app=A.new(12); local original=app.game
check(original.aiDifficulty=='easy','default keeps existing easy AI')
A.action(app,'new'); A.action(app,'ai-difficulty:hard')
check(app.newAIDifficulty=='hard' and original.aiDifficulty=='easy','selection is pending')
A.action(app,'cancel-new'); check(app.game==original,'cancel preserves the current game')
A.action(app,'new'); check(app.newAIDifficulty=='easy','reopen uses active setting')
A.action(app,'ai-difficulty:hard'); A.action(app,'confirm-new')
check(app.game.aiDifficulty=='hard','confirmation applies difficulty')
A.action(app,'ai-difficulty:easy'); check(app.game.aiDifficulty=='hard','cannot change an active match')
local g=F.result(); g.aiDifficulty='hard'
check(G.nextHand(g).aiDifficulty=='hard','difficulty survives next hand')
check(M.Perspective.view(G.view(g,3),3).aiDifficulty=='hard','difficulty survives viewer rotation')
for _,level in ipairs({'easy','hard'}) do
    g=F.game({[1]='123456m23455p678s'})
    check(action(g,level)=='tsumo','both levels take a legal win')
end
-- A weak hand folds to genbutsu instead of throwing an isolated risky honor.
g=F.game({[1]='12478m258p369s123z'})
g.seats[2].riichi=true; publicDiscard(g,2,2)
local selected=action(g,'hard')
check(kind(g,tonumber(selected:match('discard:(%d+)')))==2,'hard folds with a safe tile when far from tenpai')
check(action(g,'easy')~=selected,'easy retains its offensive policy')
-- With two riichi opponents, a tile safe against both takes priority.
g.seats[3].riichi=true; publicDiscard(g,3,2)
check(action(g,'hard')==selected,'multi-opponent defense considers every threat')
-- Concealed data cannot influence a decision (it is absent from the view).
local before=action(g,'hard')
g.seats[2].hand,g.seats[3].hand=g.seats[3].hand,g.seats[2].hand
g.wall[1],g.wall[#g.wall]=g.wall[#g.wall],g.wall[1]; g.seed=1
check(action(g,'hard')==before,'changing hidden hands and wall cannot change AI choice')
-- Declining a kan under riichi still yields a legal discard.
g=F.game({[1]='1111m234p567s1122z'}); g.seats[2].riichi=true
check(action(g,'easy'):match('^ankan'),'easy takes the offered kan')
check(not action(g,'hard'):match('^ankan'),'hard declines kan under a threat')
-- A yaku-less chi is rejected; an open tanyao route can be accepted.
g=F.game({[1]='23m456789p12455s',[4]='123456789m12345p'},{turn=4})
check(G.discard(g,4,g.seats[4].hand[1].id,g.revision),'fixture discard')
check(action(g,'hard',1)=='pass','hard refuses an open hand without a supported yaku route')
g=F.game({[1]='34m345678p22267s',[4]='2m123456789p1234s'},{turn=4})
check(G.discard(g,4,g.seats[4].hand[1].id,g.revision),'tanyao fixture discard')
check(action(g,'hard',1):match('^chi:'),'hard opens when tanyao becomes faster')
check(action(g,'easy',1)=='pass','easy keeps its original closed-hand preference')
-- Same-shanten choices respond to actual public availability, not just shape.
g=F.game({[1]='123456m234p45678s'})
for _=1,3 do publicDiscard(g,2,23); publicDiscard(g,3,26) end
local hard=action(g,'hard'); local hardId=tonumber(hard:match(':(%d+)$'))
check(kind(g,hardId)==26,'hard keeps the live 4/7 wait instead of exhausted 5/8')
local easy=action(g,'easy'); local easyId=tonumber(easy:match(':(%d+)$'))
check(G.discardAdvice(g,1,hardId).totalRemaining>G.discardAdvice(g,1,easyId).totalRemaining,'hard improves live winning outs over easy')
g=F.game({[1]='123m456p789s11z23m9p'})
check(action(g,'hard'):match('^riichi:'),'hard declares riichi to obtain a ron yaku')
g=F.game({[1]='123456789m2345m1z'})
check(not action(g,'hard'):match('^riichi:'),'hard keeps a high-value dama hand concealed')
-- Legal discard constraints remain authoritative, even for attractive tiles.
g=G.new(442,{aiDifficulty='hard'})
local view=G.view(g,1); view.discardIds={view.discardIds[1]}; view.options={}
check(AI.chooseAction(view)=='discard:'..view.discardIds[1],'hard respects legal discard IDs')
-- Late cheap tenpai can stay flexible rather than spend a riichi deposit.
g=F.game({[1]='123456m23455p67s9m'}); g.cursor=#g.wall-5
check(not action(g,'hard'):match('^riichi:'),'hard avoids a last-moment riichi deposit')
for _,level in ipairs({'easy','hard'}) do
    app=A.new(1); app.newAIDifficulty=level; A.action(app,'new'); A.action(app,'ai-difficulty:'..level)
    local enabled={}
    for _,n in ipairs(M.Scene.build(app)) do
        check(n.x>=0 and n.y>=0 and n.x+n.w<=1280.01 and n.y+n.h<=860.01,'difficulty modal stays inside viewport')
        if n.action and n.enabled~=false then enabled[n.action]=true end
    end
    check(enabled['ai-difficulty:easy'] and enabled['ai-difficulty:hard'],'both difficulty choices are clickable')
end
-- Complete games where all four seats use hard AI exercise competing calls,
-- folding and riichi locks without granting the policy any concealed state.
for seed=1,6 do
    g=G.new(6100+seed,{aiDifficulty='hard'})
    for _=1,600 do
        if g.status=='finished' then break end
        local seat=g.turn
        if g.phase=='response' then
            seat=nil; for i=1,4 do if #G.options(g,i)>0 then seat=i; break end end
        end
        check(seat~=nil,'hard table always has a legal actor')
        local command=action(g,'hard',seat)
        local id=tonumber(command:match('^discard:(%d+)$'))
        local ok,err
        if id then ok,err=G.discard(g,seat,id,g.revision) else ok,err=G.act(g,seat,command,g.revision) end
        check(ok,err or 'hard AI action accepted')
        local total=g.riichiSticks*1000; for _,p in ipairs(g.seats) do total=total+p.score end
        check(total==100000,'hard-only table conserves points')
    end
    check(g.status=='finished','hard-only table reaches settlement')
end
return checks
