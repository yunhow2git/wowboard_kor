-- Declared wins must never wait for a losing call, while retaining multi-ron.
local M=...
local A,G=M.App,M.Game
local F=love.filesystem.load('tests/fixtures.lua')(M)
local checks=0
local function check(v,message) checks=checks+1; assert(v,message) end
local function act(g,seat,kind)
    local option=assert(F.option(g,seat,kind),kind..' fixture option missing')
    check(G.act(g,seat,option.id,g.revision),'accept '..kind)
end
local function noChoices(app)
    check(#A.view(app).options==0,'winning view has no actions')
    for _,n in ipairs(M.Scene.build(app)) do
        check(n.role~='discard-response' and n.role~='turn-action' and
            n.role~='meld-choice-panel' and n.role~='meld-choice-option',
            'winning declaration removes action buttons and meld picker')
    end
end

-- AI ron closes an already-open human pon picker without a human pass.
local g=F.game({[1]='11123m456p789s55z',[2]='23m123789p456s66z',
    [3]='2468m2468p13579s',[4]='123456789m12345p'},{turn=4})
g.seats[2].riichi=true
assert(G.discard(g,4,g.seats[4].hand[1].id,g.revision))
for _,kind in ipairs({'chi','pon','minkan','pass'}) do
    check(F.option(g,1,kind),'human initially has '..kind)
end
local stale=F.option(g,1,'minkan').id
local app=A.new(700); app.game=g
A.action(app,'choose:pon')
local picker=false
for _,n in ipairs(M.Scene.build(app)) do if n.role=='meld-choice-panel' then picker=true end end
check(picker,'human pon picker is open before AI wins')
check(A.update(app,.65),'AI declares ron')
check(g.status=='finished' and g.pending==nil,'single ron settles without waiting for calls')
check(app.announcement and app.announcement.kind=='ron','ron banner starts immediately')
check(app.choiceKind==nil,'obsolete picker selection cleared')
noChoices(app)
local revision=g.revision
check(not G.act(g,1,stale,revision),'late kan is rejected')
check(g.revision==revision and #g.seats[1].melds==0,'late kan has no side effects')

-- Remaining ron candidates keep only ron/pass, even if they could also chi.
for _,answer in ipairs({'ron','pass'}) do
    g=F.game({[1]='23m123p456s55566z',[2]='23m234678p789s77z',
        [3]='111m456789p1235s',[4]='123456789m12345p'},{turn=4})
    g.seats[2].riichi=true
    assert(G.discard(g,4,g.seats[4].hand[1].id,g.revision))
    local chi=assert(F.option(g,1,'chi')).id
    local kan=assert(F.option(g,3,'minkan')).id
    check(F.option(g,1,'ron'),'human can win with an honor triplet')
    act(g,2,'ron')
    check(g.status=='playing','second ron candidate retains decision')
    check(#G.options(g,1)==2 and F.option(g,1,'ron') and F.option(g,1,'pass'),
        'second winner sees only ron and pass')
    check(#G.options(g,3)==0 and g.pending.responses[3].kind=='pass','nonwinner no longer blocks settlement')
    check(not G.act(g,1,chi,g.revision),'stale chi rejected during multi-ron wait')
    check(not G.act(g,3,kan,g.revision),'stale kan rejected during multi-ron wait')
    act(g,1,answer)
    check(g.status=='finished','final ron decision settles immediately')
    check(#g.result.winners==(answer=='ron' and 2 or 1),'multi-ron result respects remaining answer')
    check(#g.seats[3].melds==0 and g.kanCount==0,'cancelled kan never executes')
end

-- Tsumo clears local selection and leaves no actions during its banner.
app=A.new(701); app.game=F.game({[1]='123456m23455p678s'})
A.action(app,'option:'..assert(F.option(app.game,1,'tsumo')).id)
check(app.announcement.kind=='tsumo','tsumo banner starts')
noChoices(app)
for seat=1,4 do check(#G.options(app.game,seat)==0,'tsumo ends every seat choice') end
return checks
