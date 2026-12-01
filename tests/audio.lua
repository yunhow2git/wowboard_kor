local M=...
local A,G,S=M.App,M.Game,M.Audio
assert(S.files.total==S.files.yaku and S.files.points==S.files.yaku,'yaku, total and points share the same sound')
local F=love.filesystem.load('tests/fixtures.lua')(M)
local checks=0
local function check(v,m) checks=checks+1; assert(v,m) end
local function appFor(g)
    local app=A.new(701); app.game=g; app.heard={}
    app.playSound=function(path,key)
        check(love.filesystem.getInfo('WowMahjong/'..path)~=nil,'bundled sound exists: '..path)
        app.heard[#app.heard+1]=key
    end
    return app
end
local function heard(app,key,count)
    local n=0; for _,v in ipairs(app.heard) do if v==key then n=n+1 end end
    check(n==count,key..' count '..n..' expected '..count)
end
-- A real chi/pon opportunity; unrelated response revisions and theme redraws are silent.
local g=F.game({[1]='23m456789p12355s',[4]='123456789m12345p'},{turn=4})
assert(G.discard(g,4,g.seats[4].hand[1].id,g.revision))
local app=appFor(g)
local before=M.Wire.encode(g)
S.sync(app); S.sync(app); heard(app,'choice',1)
check(M.Wire.encode(g)==before,'audio never changes authoritative state')
for seat=2,3 do local pass=F.option(g,seat,'pass'); if pass then assert(G.act(g,seat,pass.id,g.revision)) end end
S.sync(app); A.action(app,'theme-toggle'); S.sync(app); heard(app,'choice',1)
A.action(app,'choose:chi'); S.sync(app); A.action(app,'cancel-choice'); S.sync(app)
heard(app,'choice',1)
A.action(app,'option:'..assert(F.option(g,1,'chi')).id); S.sync(app)
heard(app,'otherCall',0)
-- All kinds of opponent meld declarations use the chosen wood sound, once per serial.
for index,kind in ipairs({'chi','pon','minkan','ankan','kakan'}) do
    app.announcement={serial=index+20,kind=kind,seats={2}}
    S.sync(app); app.announcement=M.Wire.copy(app.announcement); S.sync(app)
    heard(app,'otherCall',index)
end
-- A remote player's own absolute seat maps to local seat one, not an opponent.
for viewer=1,4 do
    local remote=appFor(g)
    remote.net={room={session='test',epoch=1,seat=viewer,decision='one'}}
    remote.netView=M.Perspective.view(G.view(g,viewer),viewer)
    remote.announcement={serial=1,kind='pon',seats={M.Perspective.seat(viewer,viewer)}}
    S.sync(remote); heard(remote,'otherCall',0)
    remote.announcement={serial=2,kind='pon',seats={M.Perspective.seat(viewer%4+1,viewer)}}
    S.sync(remote); S.sync(remote); heard(remote,'otherCall',1)
    remote.net.room.epoch=2
    remote.announcement.serial=1; S.sync(remote); heard(remote,'otherCall',2)
end
-- Accepted AI riichi precedes a queued meld; redraws never repeat the cue.
g=F.game({[1]='11m456789s23455p',[4]='123456m23455p678s'},{turn=4})
local riichi
for _,o in ipairs(G.options(g,4)) do
    if o.kind=='riichi' and o.ids[1]==g.seats[4].hand[1].id then riichi=o end
end
app=appFor(g); S.sync(app)
assert(G.act(g,4,assert(riichi).id,g.revision))
S.sync(app); heard(app,'riichi',0); heard(app,'discard',0)
for seat=2,3 do local pass=F.option(g,seat,'pass'); if pass then assert(G.act(g,seat,pass.id,g.revision)) end end
A.action(app,'option:'..assert(F.option(g,1,'pon')).id)
check(app.announcement.kind=='riichi','riichi accepted before pon banner')
S.sync(app); app.announcement=M.Wire.copy(app.announcement); S.sync(app)
A.action(app,'theme-toggle'); S.sync(app); heard(app,'riichi',1)
A.update(app,1.5); S.sync(app); heard(app,'riichi',1); heard(app,'discard',0)
-- Human declarations sound on acceptance, but a ron on that tile cancels riichi.
for _,robbed in ipairs({false,true}) do
    g=F.game({[1]='123456m23455p678s',[2]='23m123789p456s55z',
        [3]='258m147p369s1234z',[4]='258m147p369s1234z'})
    g.seats[2].riichi=robbed
    app=appFor(g); S.sync(app)
    riichi=nil
    for _,o in ipairs(G.options(g,1)) do
        if o.kind=='riichi' and o.ids[1]==g.seats[1].hand[1].id then riichi=o end
    end
    A.action(app,'option:'..assert(riichi).id); S.sync(app)
    for _=1,8 do
        if app.announcement then break end
        A.update(app,.65); S.sync(app)
    end
    check(app.announcement~=nil,'riichi response resolved')
    check(app.announcement.kind==(robbed and 'ron' or 'riichi'),
        'accepted or cancelled riichi banner: '..tostring(robbed)..' / '..app.announcement.kind)
    S.sync(app); heard(app,'riichi',robbed and 0 or 1); heard(app,'discard',0)
end
-- All remote seats share the accepted declaration cue with serial deduplication.
for seat=1,4 do
    local remote=appFor(g)
    remote.net={room={session='riichi',epoch=1,seat=seat,decision='one'}}
    remote.netView=M.Perspective.view(G.view(g,seat),seat)
    remote.announcement={serial=1,kind='riichi',seats={seat}}
    S.sync(remote); remote.announcement=M.Wire.copy(remote.announcement); S.sync(remote)
    heard(remote,'riichi',1)
end
-- Real human and AI tsumo trigger at declaration, never again on score screen.
for seat=1,2 do
    app=appFor(F.game({[seat]='123456m23455p678s'},{turn=seat}))
    if seat==1 then A.action(app,'option:tsumo') else A.update(app,.65) end
    S.sync(app); S.sync(app); heard(app,'win',1)
    A.update(app,2); S.sync(app); heard(app,'win',1); heard(app,'yaku',0)
    A.update(app,.999); S.sync(app); heard(app,'yaku',0)
    A.update(app,.001); S.sync(app); heard(app,'yaku',1)
    A.action(app,'theme-toggle'); S.sync(app); heard(app,'yaku',1)
end
-- Existing sequential multi-ron timeline drives all yaku cues, including the second winner.
app=appFor(F.reveal('score-multi'))
app.announcement={serial=1,kind='ron',seats={2,3},remaining=2}; app.announcementQueue={}
S.sync(app); heard(app,'win',1)
A.update(app,2); S.sync(app)
local reveal=A.resultReveal(app)
local total=0; for _,winner in ipairs(app.game.result.winners) do total=total+#winner.score.yaku end
for _=1,math.ceil(reveal.duration*20) do A.update(app,.05); S.sync(app) end
heard(app,'win',1); heard(app,'yaku',total)
heard(app,'total',#app.game.result.winners); heard(app,'points',#app.game.result.winners)
A.action(app,'result-table'); S.sync(app); A.action(app,'result-show'); S.sync(app)
heard(app,'yaku',total)
heard(app,'total',#app.game.result.winners); heard(app,'points',#app.game.result.winners)
-- Nine terminals actually ends with the draw announcement shared by abortive draws.
g=F.game({[1]='19m19p19s12345677z'}); g.anyCall=false; g.seats[1].drawCount=1
app=appFor(g); A.action(app,'option:'..assert(F.option(g,1,'kyuushu')).id)
check(g.result.reason=='구종구패','nine terminals fixture')
S.sync(app); S.sync(app); heard(app,'special',1)
A.update(app,2); S.sync(app); heard(app,'special',1)
-- Modal/paused presentation does not emit a cue until it becomes visible.
app=appFor(F.game({[1]='1111m234p567s1122z'}))
app.paused=true; S.sync(app); heard(app,'choice',0)
app.paused=false; app.confirmNewGame=true; S.sync(app); heard(app,'choice',0)
app.confirmNewGame=nil; S.sync(app); heard(app,'choice',1)
app.game=F.game({[1]='1111m234p567s1122z'}); S.sync(app); heard(app,'choice',2)
-- Human/AI ordinary discards, including later riichi turns, keep their sound.
for seat=1,4 do
    local hands={}; for s=1,4 do hands[s]='258m147p369s1234z'..(s==seat and '7z' or '') end
    g=F.game(hands,{turn=seat}); g.seats[seat].riichi=true; app=appFor(g)
    S.sync(app); heard(app,'discard',0)
    assert(G.discard(g,seat,g.drawnId,g.revision))
    S.sync(app); S.sync(app); heard(app,'discard',1)
    F.pass(g); S.sync(app); heard(app,'discard',1)
    app.paused=true; S.sync(app); app.paused=false; S.sync(app); heard(app,'discard',1)
    local joined=appFor(g); S.sync(joined); heard(joined,'discard',0)
end
-- Public logs suppress pending normal/double riichi on every network perspective.
for _,double in ipairs({false,true}) do
    g=F.game({[1]='11m456789s23455p',[4]='123456m23455p678s'},{turn=4})
    g.anyCall=not double
    local clients={}
    for viewer=1,4 do
        local remote=appFor(g); clients[viewer]=remote
        remote.net={room={session='declaration',epoch=1,seat=viewer,decision='before'}}
        remote.netView=M.Perspective.view(G.view(g,viewer),viewer); S.sync(remote)
    end
    assert(G.discard(g,4,g.seats[4].hand[1].id,g.revision,true))
    check(g.seats[4].doubleRiichi==double,'normal/double riichi fixture')
    for viewer,remote in ipairs(clients) do
        remote.net.room.decision='pending'
        remote.netView=M.Perspective.view(G.view(g,viewer),viewer)
        S.sync(remote); S.sync(remote); heard(remote,'discard',0)
    end
    F.pass(g)
    for viewer,remote in ipairs(clients) do
        remote.netView=M.Perspective.view(G.view(g,viewer),viewer)
        remote.announcement={serial=1,kind='riichi',seats={M.Perspective.seat(4,viewer)}}
        S.sync(remote); heard(remote,'riichi',1); heard(remote,'discard',0)
        remote.announcement=nil; S.sync(remote); heard(remote,'discard',0)
    end
end
-- A batched discard and banner emits only the declaration, without delayed replay.
for _,kind in ipairs({'riichi','ron','tsumo','chi','pon','minkan','ankan','kakan','draw'}) do
    g=F.game({[1]='123456789m12345p'})
    app=appFor(g); S.sync(app)
    assert(G.discard(g,1,g.seats[1].hand[1].id,g.revision))
    app.announcement={serial=1,kind=kind,seats={2},finished=kind=='draw'}
    S.sync(app); S.sync(app); heard(app,'discard',0)
    local cue=kind=='riichi' and 'riichi' or (kind=='ron' or kind=='tsumo') and 'win'
        or kind=='draw' and 'special' or 'otherCall'
    heard(app,cue,1)
    app.announcement=nil; S.sync(app); heard(app,'discard',0)
end
-- A newly visible call choice also takes precedence over that discard sound.
g=F.game({[1]='23m456789p12355s',[4]='123456789m12345p'},{turn=4})
app=appFor(g); S.sync(app)
assert(G.discard(g,4,g.seats[4].hand[1].id,g.revision))
S.sync(app); heard(app,'choice',1); heard(app,'discard',0)
S.sync(app); heard(app,'discard',0)
-- Total and points each follow their own display threshold, one second apart.
app=appFor(F.result()); S.sync(app)
reveal=A.resultReveal(app)
reveal.elapsed=reveal.stages[1].total-.001; S.sync(app)
heard(app,'total',0); heard(app,'points',0)
A.update(app,.001); S.sync(app); heard(app,'total',1); heard(app,'points',0)
A.update(app,.999); S.sync(app); heard(app,'points',0)
A.update(app,.001); S.sync(app); heard(app,'points',1)
S.sync(app); heard(app,'total',1); heard(app,'points',1)
-- Use the same action and render paths for both human placements and AI replies.
for _,kind in ipairs(M.BoardGames.order) do
    local boardApp=appFor(g)
    local function action(command) A.action(boardApp,command); S.sync(boardApp) end
    action('board-open:'..kind)
    if kind=='chess' or kind=='janggi' then
        action('board-cell:'..(kind=='chess' and 53 or 55))
        heard(boardApp,'discard',0)
        action('board-cell:'..(kind=='chess' and 37 or 46))
    else action('board-cell:41') end
    heard(boardApp,'discard',1)
    A.update(boardApp,.5); S.sync(boardApp); S.sync(boardApp)
    heard(boardApp,'discard',2)
    action('board-mode:local')
    if kind=='go' or kind=='gomoku' then action('board-cell:41') end
    action('board-pass')
    action('board-mahjong'); action('board-open:'..kind)
    action('board-reset'); action('board-reset-yes')
    heard(boardApp,'discard',2)
end
app=appFor(g)
A.action(app,'board-open:chess'); S.sync(app)
app.board.cells={[61]='K',[5]='k',[9]='P'}
A.action(app,'board-cell:9'); A.action(app,'board-cell:1'); S.sync(app)
heard(app,'discard',1)
A.action(app,'board-promote:Q'); S.sync(app); heard(app,'discard',1)
-- The final cue and title follow the selected side, even when the game ends without a placement.
local function titleResult(boardApp)
    for _,node in ipairs(M.Scene.build(boardApp)) do
        if node.role=='board-result' then
            check(node.align=='right','result aligns with the right edge')
            return node.text
        end
    end
end
for _,case in ipairs({
    {'chess',1,'패배','boardLoss',{54,46,13,29,55,39,4,40}},
    {'gomoku',1,'승리','matchWin',{1,16,2,17,3,18,4,19,5}},
    {'janggi',2,'무승부','boardDraw',{'pass','pass'}},
    {'go',2,'승리','matchWin',{'pass','pass','score'}},
}) do
    local kind,side,label,cue,actions=unpack(case)
    local boardApp=appFor(g)
    local function action(command) A.action(boardApp,command); S.sync(boardApp) end
    action('board-open:'..kind); action('board-mode:local')
    action('board-reset'); action('board-side:'..side); action('board-reset-yes')
    for _,step in ipairs(actions) do
        check(titleResult(boardApp)==nil,'no result before the final action')
        action(type(step)=='number' and 'board-cell:'..step or 'board-'..step)
    end
    check(titleResult(boardApp)==label,kind..' final title for selected side')
    heard(boardApp,cue,1)
    action('theme-toggle'); action('board-open:'..(kind=='go' and 'chess' or 'go')); action('board-open:'..kind)
    check(titleResult(boardApp)==label,'returning to the board preserves the result')
    heard(boardApp,cue,1)
    action('board-reset'); action('board-reset-yes')
    check(titleResult(boardApp)==nil,'new game clears the title')
end
local final=F.reveal('final-win')
local champion=appFor(final)
champion.announcement={serial=1,kind='tsumo',seats={1}}
S.sync(champion); heard(champion,'win',1); heard(champion,'matchWin',0)
champion.announcement=nil; champion.resultTable=true
S.sync(champion); heard(champion,'matchWin',0)
champion.resultTable=false; champion.showCredits=true
S.sync(champion); heard(champion,'matchWin',0)
champion.showCredits=false; S.sync(champion); heard(champion,'matchWin',1)
A.action(champion,'result-table'); S.sync(champion)
A.action(champion,'result-show'); S.sync(champion); heard(champion,'matchWin',1)
champion.game=F.reveal('final-win'); S.sync(champion); heard(champion,'matchWin',2)
local ordinary=appFor(F.result()); S.sync(ordinary); heard(ordinary,'matchWin',0)
local secondSeatWins=F.reveal('final-rank')
for viewer=1,4 do
    local client=appFor(secondSeatWins)
    client.netView=M.Perspective.view(G.view(secondSeatWins,viewer),viewer)
    S.sync(client); S.sync(client); heard(client,'matchWin',1)
end
return checks
