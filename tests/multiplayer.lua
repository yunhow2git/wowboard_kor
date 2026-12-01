local M=...
local W,N,A,G=M.Wire,M.Multiplayer,M.App,M.Game
local F=love.filesystem.load('tests/fixtures.lua')(M)
local checks=0
local function check(v,m) checks=checks+1; assert(v,m) end
local function eq(a,b,m) check(a==b,(m or 'equal')..': '..tostring(a)..' ~= '..tostring(b)) end
local function same(a,b,m) eq(W.encode(a),W.encode(b),m) end

-- Safe codec, compact physical tile IDs, bounded fragments, and out-of-order reassembly.
local examples={{},{true,false,7,-4,1.5,'한글 이름',M.Tiles.newWall()[17]},{[2]=true,[4]=true,[31]=true,[32]=true},F.result().result}
for _,v in ipairs(examples) do same(assert(W.decode(W.encode(v))),v,'codec round trip') end
for _,bad in ipairs({'return os.execute("bad")','A999999:','T2:S1:aN1;S1:aN2;','P999:','S999:hi','Nnan;','A1:','A1:ZZ'}) do
    check(W.decode(bad)==nil,'reject malformed data')
end
local old={a=1,b={x=4,y=6},c={1,2,3}},new
new={a=2,b={y=6,z='새'},d=false}
same(W.patch(old,W.diff(old,new)),new,'patch handles added changed removed keys')
eq(old.b.x,4,'patch does not mutate baseline')
local sent,received={},nil
local writer=W.new(function(target,data,channel) sent[#sent+1]={target,data,channel}; return true end,function() end,function() return true end)
local reader=W.new(function() end,function(sender,p) received=p end,function(sender) return sender=='host' end)
local payload={message=string.rep('동',800)}
W.send(writer,'guest',payload); for _=1,100 do W.update(writer,.1) end
check(#sent>1,'large messages are fragmented')
for i=#sent,1,-1 do check(#sent[i][2]<=255,'addon frame byte limit'); W.receive(reader,'host',sent[i][2],'WHISPER') end
same(received,payload,'reverse-order fragments reassemble')
received=nil; W.receive(reader,'stranger',sent[1][2],'WHISPER'); eq(next(reader.parts),nil,'outsiders cannot allocate partial buffers')
W.receive(reader,'host',sent[1][2],'WHISPER'); W.update(reader,31); eq(next(reader.parts),nil,'incomplete messages expire')

local function tableFor(count,lossy)
    local apps,online,queue,traffic={},{},{},{}
    local transmitted=0
    for i=1,count do online['Player'..i..'-Realm']=true end
    for i=1,count do
        local name='Player'..i..'-Realm'
        local app=A.new(700+i); apps[i]=app
        app.audioCounts={}
        app.playSound=function(_,key) app.audioCounts[key]=(app.audioCounts[key] or 0)+1 end
        N.attach(app,{id=name,channel=function() return 'PARTY' end,member=function(target) return online[target] end,
            seed=function() return 700+i end,
            send=function(target,body,channel)
                if not online[name] then return true end
                transmitted=transmitted+1
                if lossy and transmitted%11==0 then return true end
                traffic[#traffic+1]={sender=name,target=target,body=body,channel=channel}
                for j,other in ipairs(apps) do
                    if j~=i and online[other.net.io.id] and (channel=='PARTY' or target==other.net.io.id) then
                        queue[#queue+1]={app=other,sender=name,body=body,channel=channel}
                    end
                end
                return true
            end})
    end
    local function pump(seconds)
        for _=1,math.ceil(seconds/.05) do
            for _,app in ipairs(apps) do if online[app.net.io.id] then A.update(app,.05); M.Audio.sync(app) end end
            local incoming=queue; queue={}
            for _,q in ipairs(incoming) do W.receive(q.app.net.wire,q.sender,q.body,q.channel) end
        end
    end
    return apps,pump,online,traffic
end
-- A cached room can outlive the host version that advertised it.
do
    local clients,step=tableFor(2)
    local host,guest=unpack(clients)
    local other=setmetatable({Multiplayer=false,Wire=setmetatable({VERSION=W.VERSION-1},{__index=W})},{__index=M})
    love.filesystem.load('WowBoard/Net/Multiplayer.lua')('WowBoard',other)
    other.Multiplayer.attach(guest,guest.net.io)
    local id=host.net.io.id
    A.action(host,'mp-host'); step(2)
    check(not guest.net.rooms[id],'incompatible room is not advertised as joinable')
    local session=host.net.room.session
    guest.net.rooms[id]={host=id,session=session,state='lobby',at=guest.net.clock}
    other.Multiplayer.control(guest,'mp-join:'..id)
    check(guest.net.joining,'cached room sends a join request')
    other.Multiplayer.receive(guest,id,{kind='error',session=session..'-old',version=W.VERSION},'WHISPER')
    check(guest.net.joining,'a late rejection for another room is ignored')
    step(2)
    check(not host.net.room.members[2].name and not host.net.peers[guest.net.io.id],'incompatible guest gets no seat or peer')
    check(not guest.net.room and not guest.net.joining and not guest.net.rooms[id],'rejection clears pending join and stale room')
    eq(guest.net.message,'애드온 버전이 다릅니다. 모두 같은 버전으로 업데이트하세요.','version rejection is visible before timeout')
end

-- Joining a room reserves the local session until joined or timed out.
do
    local clients,step=tableFor(2)
    local host,guest=unpack(clients)
    A.action(host,'mp-host'); A.action(guest,'mp-open'); step(4)
    A.action(guest,'mp-join:Player1-Realm')
    local attempt=assert(guest.net.joining)
    local hostButton
    for _,node in ipairs(M.Scene.build(guest)) do if node.action=='mp-host' then hostButton=node end end
    check(hostButton and hostButton.enabled==false,'host button disabled while joining')
    A.action(guest,'mp-host'); A.action(guest,'mp-join:Player1-Realm')
    check(guest.net.joining==attempt and not guest.net.room,'direct commands preserve the pending join')
    step(12); eq(guest.net.room.host,host.net.io.id,'guest joined the advertised room')
    A.action(guest,'mp-ready'); step(8); A.action(host,'mp-start'); step(10)
    eq(guest.net.room.status,'playing','original room can start')
end

-- A disconnected spectator keeps their seat without holding up a replacement AI.
do
    local clients,step,online=tableFor(3)
    local host,guest,watch=unpack(clients)
    A.action(host,'board-open:gomoku'); A.action(host,'mp-host'); step(3)
    A.action(guest,'mp-join:Player1-Realm'); step(8)
    A.action(watch,'mp-join:Player1-Realm'); step(10)
    A.action(guest,'mp-ready'); A.action(watch,'mp-ready'); step(10)
    A.action(host,'mp-start'); step(10)
    check(not watch.board.mySide,'third seat watches')
    online[watch.net.io.id]=false
    A.action(guest,'mp-leave'); step(35)
    check(host.paused and not host.net.room.members[3].online,'missing player still pauses the board')
    A.action(host,'mp-ai:2'); step(8)
    A.action(host,'board-cell:113'); step(8)
    eq(host.board.moves,2,'AI moves with spectator offline')
    online[watch.net.io.id]=true; A.action(watch,'mp-sync'); step(20)
    eq(watch.net.room.seat,3,'spectator reconnects to original seat')
    check(not watch.board.mySide and watch.board.moves==2,'reconnected spectator sees both moves')
    same(watch.board.cells,host.board.cells,'spectator receives the current board')
end

-- A guest whose banner ends before the host timer sees why a legal discard failed.
do
    local clients,step=tableFor(2)
    local host,guest=unpack(clients)
    A.action(host,'mp-host'); step(3); A.action(guest,'mp-join:Player1-Realm'); step(10)
    A.action(guest,'mp-ready'); step(8); A.action(host,'mp-start'); step(12)
    local function shows(app,reason)
        for _,node in ipairs(M.Scene.build(app)) do if node.text==reason then return true end end
        return false
    end
    local reason='안내가 끝난 뒤 다시 선택하세요.'
    local first='option:discard:'..assert(A.view(host).discardIds[1])
    host.net.room.hold=1
    A.action(host,first); check(shows(host,reason),'host also sees rejection at the table')
    step(2); A.action(host,first); step(10)
    check(not shows(host,reason),'accepted host action clears rejection')
    for _=1,8 do
        if host.game.phase~='response' then break end
        for _,client in ipairs(clients) do
            for _,opt in ipairs(A.view(client).options) do
                if opt.kind=='pass' then A.action(client,'option:'..opt.id); break end
            end
        end
        step(4)
    end
    eq(host.game.turn,2,'guest has a legal discard')
    local tile=assert(A.view(guest).discardIds[1])
    host.net.room.hold=1.8
    A.action(guest,'tile:'..tile); A.action(guest,'tile:'..tile); step(5)
    check(guest.page=='table' and shows(guest,reason),'rejected discard reason visible at guest table')
    eq(host.game.turn,2,'rejection leaves turn intact')
    A.action(guest,'option:discard:'..tile); step(10)
    eq(host.game.seats[2].discards[1].id,tile,'retry accepted')
    check(not shows(guest,reason),'acknowledged action clears guest rejection')
end

-- The join acknowledgement can arrive before the first lobby snapshot.
do
    local clients=tableFor(2)
    local guest=clients[2]
    guest.net.joining={host='Player1-Realm',session='joining'}
    N.receive(guest,'Player1-Realm',{kind='joined',session='joining',seat=2,version=W.VERSION},'WHISPER')
    check(guest.net.room and not guest.net.room.members[2],'waiting for first lobby snapshot')
    A.action(guest,'mp-ready')
    check(not guest.net.pendingReady,'ready waits for the seat assignment')
    local waiting=false
    for _,node in ipairs(M.Scene.build(guest)) do
        if node.text=='좌석 정보 수신 중' then waiting=true end
        check(node.action~='mp-ready' and node.action~='table','no premature lobby controls')
    end
    check(waiting,'show synchronization status')
end
local apps,pump,online,traffic=tableFor(4)
A.action(apps[1],'mp-host'); pump(1)
for i=2,4 do A.action(apps[i],'mp-open') end
pump(2)
for i=2,4 do
    check(apps[i].net.rooms['Player1-Realm'],'party discovers the host')
    A.action(apps[i],'mp-join:Player1-Realm')
end
pump(6)
for i=1,4 do
    local r=assert(apps[i].net.room,'room joined')
    eq(r.status,'lobby','joined lobby'); eq(r.seat,i,'assigned stable seat')
    eq(#r.members,4,'four lobby positions')
end
A.action(apps[1],'mp-start'); eq(apps[1].net.room.status,'lobby','cannot start before everyone is ready')
for i=2,4 do A.action(apps[i],'mp-ready') end
pump(5)
A.action(apps[1],'mp-start'); pump(8)
for i=1,4 do
    local app=apps[i]; local view=A.view(app)
    eq(app.net.room.status,'playing','all clients enter game')
    eq(view.viewer,1,'own seat rendered at bottom')
    eq(view.seats[1].name,'Player'..i..'-Realm','view rotated to correct owner')
    check(view.seats[1].hand,'own hand is present')
    for seat=2,4 do check(not view.seats[seat].hand,'other concealed hands are absent') end
    if i>1 then check(not app.game.wall and not app.game.seed and not app.net.room.game,'guest never receives authoritative game') end
    for _,node in ipairs(M.Scene.build(app)) do
        check(node.x>=0 and node.y>=0 and node.x+node.w<=M.Scene.viewportWidth(app)+.01 and node.y+node.h<=860.01,'multiplayer scene stays in bounds')
    end
end
local host=apps[1]; local g=host.net.room.game
local first=G.view(g,1).discardIds[1]
A.action(host,'tile:'..first); A.action(host,'tile:'..first); pump(6)
for i=2,4 do same(A.view(apps[i]).seats[1].hand,G.view(g,i).seats[i].hand,'guests keep exactly their own hand') end
-- Complete responses explicitly; the host never substitutes decisions for a human.
for _=1,8 do
    if g.phase~='response' then break end
    for i=2,4 do
        for _,o in ipairs(A.view(apps[i]).options) do if o.kind=='pass' then A.action(apps[i],'option:'..o.id) end end
    end
    pump(4)
end
eq(g.turn,2,'next human receives turn')
local revision=g.revision; pump(3); eq(g.revision,revision,'remote human turn waits for explicit input')
local view=A.view(apps[2]); local id=view.discardIds[1]
check(id,'remote human receives legal discard choices')
local expected=G.discardAdvice(g,2,id,false)
same(A.advice(apps[2],id,false),expected,'guest hints match host without hidden information')
A.action(apps[2],'tile:'..id); A.action(apps[2],'tile:'..id); pump(6)
check(g.revision>revision,'remote discard reaches host')
eq(g.lastDiscard.seat,2,'sender is bound to assigned seat')
eq(g.lastDiscard.tileId,id,'selected remote tile discarded')
local after=g.revision
N.receive(host,'Player2-Realm',{version=M.Wire.VERSION,kind='action',session=host.net.room.session,epoch=0,decision='old',command='discard:'..id,request=999},'WHISPER')
eq(g.revision,after,'stale hand actions cannot mutate host game')
N.receive(host,'Outsider-Realm',{version=M.Wire.VERSION,kind='action',session=host.net.room.session,epoch=host.net.room.epoch,decision=host.net.room.decision,command='tsumo',request=1},'WHISPER')
eq(g.revision,after,'outsider action ignored')

-- Host pause, disconnect freeze, and returning to the same seat.
A.action(host,'pause'); pump(4)
for _,app in ipairs(apps) do check(app.paused,'host pause synchronized') end
A.action(apps[2],'pause'); check(host.net.room.paused,'guest cannot resume host pause')
A.action(host,'pause'); pump(3)
online['Player3-Realm']=false; pump(22)
check(not host.net.room.members[3].online and host.paused,'disconnect pauses table without playing human hand')
local frozen=g.revision; pump(3); eq(g.revision,frozen,'disconnected seat cannot be auto-played')
online['Player3-Realm']=true; A.action(apps[3],'mp-sync'); pump(8)
eq(apps[3].net.room.seat,3,'reconnect preserves seat')
check(host.net.room.members[3].online,'reconnected seat is online')
check(not host.paused,'auto disconnect pause clears after return')
-- Explicit leave stays offline even while the character remains in the party.
A.action(apps[4],'mp-leave'); pump(5)
check(not host.net.room.members[4].online and host.paused,'leaving a live table pauses it')
pump(5); check(not host.net.room.members[4].online,'party roster cannot undo explicit leave')
A.action(apps[4],'mp-join:Player1-Realm'); pump(8)
check(host.net.room.members[4].online and apps[4].net.room.seat==4,'returning participant retains hand and seat')

-- Reassemble group state as an observer and check every concealed hand.
local observed={}
local auditor=W.new(function() end,function(sender,p,channel)
    if channel~='WHISPER' then
        check(p.kind=='advert' or p.kind=='discover' or p.kind=='pub','private packets must be whispered')
        if p.kind=='pub' then
            local state=W.patch(observed.group,p.patch)
            observed.group=state
            for _,seat in pairs(state.view and state.view.seats or {}) do check(not seat.hand,'concealed hand in group packet') end
            if state.view then check(not state.view.drawnId and not state.view.options and not state.view.discardIds,'private choices in group packet') end
        end
    end
    observed[p.kind]=true
end,function() return true end)
for _,frame in ipairs(traffic) do W.receive(auditor,frame.sender,frame.body,frame.channel) end
check(observed.pub and observed.priv,'public and private snapshots exercised')

-- Starting a new match is host-only and returns everyone to ready confirmation.
A.action(apps[2],'new'); check(not apps[2].confirmNewGame,'guest cannot reset match')
A.action(host,'new'); check(host.confirmNewGame,'host reset requires confirmation')
A.action(host,'cancel-new'); check(host.net.room.game==g,'cancel preserves multiplayer match')
A.action(host,'new'); A.action(host,'confirm-new'); pump(6)
for _,app in ipairs(apps) do eq(app.net.room.status,'lobby','new match returns all to lobby') end
for i=2,4 do check(not host.net.room.members[i].ready,'new match requires fresh guest readiness') end
A.action(apps[4],'mp-leave'); pump(3); check(not host.net.room.members[4].name,'leaving lobby frees seat for AI')
A.action(host,'mp-leave'); pump(3)
for i=2,3 do check(not apps[i].net.room,'host close notifies guests') end

local replacement,advance=tableFor(2)
A.action(replacement[1],'mp-host'); advance(2)
A.action(replacement[2],'mp-join:Player1-Realm'); advance(6)
A.action(replacement[2],'mp-ready'); advance(4)
A.action(replacement[1],'mp-length:east'); advance(4)
eq(replacement[2].net.room.matchLength,'east','host mode synchronized to guest')
check(not replacement[1].net.room.members[2].ready,'mode change resets readiness')
A.action(replacement[2],'mp-length:south'); advance(1)
eq(replacement[1].net.room.matchLength,'east','guest cannot change match length')
A.action(replacement[1],'mp-start')
eq(replacement[1].net.room.status,'lobby','mode change requires fresh readiness')
A.action(replacement[2],'mp-ready'); advance(4)
A.action(replacement[1],'mp-start'); advance(6)
eq(A.view(replacement[2]).matchLength,'east','started game uses selected mode')
A.action(replacement[1],'mp-length:south')
eq(replacement[1].net.room.matchLength,'east','cannot change mode mid-match')
local final=F.game({[1]='123456m23455p678s'})
final.matchLength='east'; final.handNumber=4; final.dealer=4
assert(G.act(final,1,assert(F.option(final,1,'tsumo')).id,final.revision))
replacement[1].net.room.game=final; replacement[1].game=final
A.action(replacement[1],'pause'); advance(6)
check(A.view(replacement[2]).result.matchEnded,'guest sees final match result')
same(A.view(replacement[2]).result.ranks,M.Perspective.view(G.view(final,2),2).result.ranks,'guest final ranks rotate correctly')
N.control(replacement[1],'next'); check(replacement[1].net.room.game==final,'host cannot advance ended multiplayer match')
A.action(replacement[1],'pause'); advance(2)
A.action(replacement[2],'mp-leave'); advance(4)
A.action(replacement[1],'mp-ai:2'); advance(4)
check(not replacement[1].net.room.members[2].name and replacement[1].net.room.game.seats[2].ai,'host explicitly replaces departed player with AI')
check(not replacement[1].paused,'AI replacement resumes table')

-- A remote player can declare nine terminals, and a fourth riichi finishes
-- through the same authoritative response/score/announcement pipeline.
local abortClients,abortStep=tableFor(2)
A.action(abortClients[1],'mp-host'); abortStep(2)
A.action(abortClients[2],'mp-join:Player1-Realm'); abortStep(6)
A.action(abortClients[2],'mp-ready'); abortStep(4)
A.action(abortClients[1],'mp-start'); abortStep(6)
local function syncFixture(game)
    local app=abortClients[1]
    app.net.room.game=game; app.game=game; app.net.room.hold=0
    app.net.room.epoch=app.net.room.epoch+1
    A.action(app,'pause'); abortStep(4); A.action(app,'pause'); abortStep(4)
end
local abortGame=F.game({[2]='19m19p19s123z234m55p'},{turn=2})
abortGame.anyCall=false; abortGame.seats[2].drawCount=1
syncFixture(abortGame)
A.action(abortClients[2],'option:kyuushu'); abortStep(6)
for i,client in ipairs(abortClients) do
    eq(A.view(client).result.reason,'구종구패','remote nine-terminals result synchronized')
    eq(client.audioCounts.special,1,'remote abort sound plays once per client')
    local shown=A.view(client).result.revealedHands
    check(shown[M.Perspective.seat(2,i)] and not shown[M.Perspective.seat(1,i)],'only declarer hand is revealed to each participant')
end
A.action(abortClients[1],'next'); abortStep(6)
eq(A.view(abortClients[2]).honba,1,'abort honba carried on remote next hand')
local core='123456m234p678s'
abortGame=F.game({[1]=core..'1z',[2]=core..'47z',[3]=core..'2z',[4]=core..'3z'},{turn=2})
for _,i in ipairs({1,3,4}) do abortGame.seats[i].riichi=true; abortGame.seats[i].score=24000 end
abortGame.riichiSticks=3
syncFixture(abortGame)
local discardId; for _,t in ipairs(A.view(abortClients[2]).seats[1].hand) do if t.kind==34 then discardId=t.id end end
A.action(abortClients[2],'option:riichi:'..assert(discardId)); abortStep(6)
for _,client in ipairs(abortClients) do
    eq(A.view(client).result.reason,'사가리치','four-riichi abort synchronized')
    eq(A.view(client).riichiSticks,4,'all participants see four accepted deposits')
end

-- A remote ron cancels another human's calls on every client without their pass.
local winClients,winStep=tableFor(4)
A.action(winClients[1],'mp-host'); winStep(2)
for i=2,4 do A.action(winClients[i],'mp-join:Player1-Realm'); winStep(3) end
for i=2,4 do A.action(winClients[i],'mp-ready') end
winStep(4); A.action(winClients[1],'mp-start'); winStep(6)
local winGame=F.game({[1]='123456789m12345p',[2]='111m456789p1235s',
    [3]='23m234678p789s77z',[4]='23m123p456s55566z'})
winGame.seats[3].riichi=true
local winHost=winClients[1]
winHost.net.room.game=winGame; winHost.game=winGame; winHost.net.room.hold=0
winHost.net.room.epoch=winHost.net.room.epoch+1
A.action(winHost,'pause'); winStep(4); A.action(winHost,'pause'); winStep(4)
A.action(winHost,'option:discard:'..winGame.seats[1].hand[1].id); winStep(4)
check(#A.view(winClients[2]).options>0,'remote nonwinner initially has calls')
A.action(winClients[2],'choose:pon')
local remoteRon
for _,o in ipairs(A.view(winClients[3]).options) do if o.kind=='ron' then remoteRon=o.id end end
A.action(winClients[3],'option:'..assert(remoteRon)); winStep(4)
eq(winGame.status,'playing','host waits only for additional ron decision')
eq(#A.view(winClients[2]).options,0,'remote nonwinner choices disappear')
eq(winClients[2].choiceKind,nil,'remote open picker cleared by snapshot')
for _,n in ipairs(M.Scene.build(winClients[2])) do
    check(n.role~='discard-response' and n.role~='meld-choice-panel','remote losing call UI removed')
end
local additional=A.view(winClients[4]).options
eq(#additional,2,'remote additional winner has only ron and pass')
for _,o in ipairs(additional) do check(o.kind=='ron' or o.kind=='pass','remote chi removed') end
A.action(winClients[4],'option:ron'); winStep(6)
for _,client in ipairs(winClients) do eq(client.audioCounts.win,1,'multi-ron sound plays once on every client') end
for _,client in ipairs(winClients) do
    local result=A.view(client)
    eq(result.status,'finished','remote multi-ron settles without nonwinner input')
    eq(#result.result.winners,2,'both remote winners retained')
    eq(#result.options,0,'all remote actions removed after settlement')
end

-- Play complete framed-message games with two, three, and four humans. The
-- test drives human choices via their own filtered views; unoccupied seats
-- are advanced only by the production host AI loop.
for humans=2,4 do
    local clients,step=tableFor(humans,humans==4)
    A.action(clients[1],'mp-host'); step(1)
    for i=2,humans do A.action(clients[i],'mp-open') end
    step(2)
    for i=2,humans do A.action(clients[i],'mp-join:Player1-Realm') end
    step(15)
    for i=1,humans do check(clients[i].net.room~=nil,'simulation participant joined') end
    for i=2,humans do A.action(clients[i],'mp-ready') end
    step(10); A.action(clients[1],'mp-start'); step(10)
    local authoritative=clients[1].net.room.game
    for _=1,5000 do
        if authoritative.status=='finished' then break end
        for _,client in ipairs(clients) do
            local v=A.view(client)
            if v.status=='playing' and not client.paused and not client.announcement and not client.net.pendingAction then
                local command=M.AI.chooseAction(v)
                if command then A.action(client,'option:'..command) end
            end
        end
        step(.25)
    end
    if authoritative.status~='finished' then
        local debug={phase=authoritative.phase,turn=authoritative.turn,revision=authoritative.revision,hold=clients[1].net.room.hold,clients={}}
        for i,client in ipairs(clients) do debug.clients[i]={viewRevision=A.view(client).revision,paused=client.paused,message=client.net.message,pending=client.net.pendingAction,announcement=client.announcement,queue=#client.net.wire.queue} end
        debug.peers={}; for name,peer in pairs(clients[1].net.peers) do debug.peers[name]={base=peer.baseSeq,pending=peer.pending and peer.pending.packet} end
        for i,client in ipairs(clients) do debug.clients[i].protocol=client.net.lastProtocolError; debug.clients[i].decode=client.net.wire.lastError end
        error('multiplayer stalled: '..W.encode(debug))
    end
    check(true,'framed multiplayer game completes with '..humans..' humans')
    step(30)
    for i,client in ipairs(clients) do
        local expected=M.Perspective.view(G.view(authoritative,i),i)
        same(A.view(client).result,expected.result,'all clients agree on rotated result')
        if expected.result.type=='win' then
            local state=A.resultReveal(client)
            eq(state.elapsed,state.duration,'network update advances score presentation to completion')
            for index,winner in ipairs(expected.result.winners) do
                local count,total,points=A.resultProgress(client,A.view(client).result,index)
                eq(count,#winner.score.yaku,'remote yaku all revealed')
                check(total and points,'remote total and payment revealed')
            end
        end
        for seat=1,4 do eq(A.view(client).seats[seat].score,expected.seats[seat].score,'score synchronization') end
        A.action(client,'result-detail:1'); M.Scene.build(client)
        A.action(client,'result-table'); check(client.resultTable,'each participant can review the table')
        local back=false
        for _,node in ipairs(M.Scene.build(client)) do
            if node.action=='result-show' then back=true end
            if node.action=='next' then eq(node.enabled,i==1,'only host can advance from table review') end
        end
        check(back,'remote review has return to result button')
    end
    -- Routine network updates must not reopen the results over the table.
    step(5)
    for _,client in ipairs(clients) do check(client.resultTable,'heartbeat preserves local review choice') end
    local scores={}; for seat,p in ipairs(authoritative.seats) do scores[seat]=p.score end
    A.action(clients[1],'next'); step(8)
    for i,client in ipairs(clients) do
        eq(client.net.room.epoch,2,'next hand epoch synchronized')
        check(not client.resultTable,'next hand resets result review preference')
        eq(A.view(client).seats[1].score,scores[i],'next hand carries scores')
    end
end
-- Difficulty is a host-owned lobby setting, synchronized and carried forward.
local difficultyApps,difficultyStep=tableFor(2)
local dh,dg=difficultyApps[1],difficultyApps[2]
A.action(dh,'mp-host'); difficultyStep(2)
A.action(dg,'mp-join:Player1-Realm'); difficultyStep(6)
A.action(dg,'mp-difficulty:hard'); difficultyStep(1)
eq(dh.net.room.aiDifficulty,'easy','guest cannot change AI difficulty')
A.action(dg,'mp-ready'); difficultyStep(3)
check(dh.net.room.members[2].ready,'guest initially ready')
A.action(dh,'mp-difficulty:hard'); difficultyStep(4)
eq(dg.net.room.aiDifficulty,'hard','host difficulty reaches guest')
check(not dh.net.room.members[2].ready and not dg.net.room.members[2].ready,'difficulty change resets readiness')
A.action(dh,'mp-start'); eq(dh.net.room.status,'lobby','difficulty change requires fresh ready')
A.action(dg,'mp-ready'); difficultyStep(3); A.action(dh,'mp-start'); difficultyStep(8)
eq(dh.game.aiDifficulty,'hard','host engine uses selected AI')
eq(A.view(dg).aiDifficulty,'hard','guest table displays the same difficulty')
A.action(dh,'mp-difficulty:easy'); eq(dh.net.room.aiDifficulty,'hard','difficulty locked during play')
A.action(dg,'mp-sync'); difficultyStep(8)
eq(dg.net.room.aiDifficulty,'hard','reconnect preserves difficulty')
local ended=F.result(); ended.aiDifficulty='hard'
dh.game=ended; dh.net.room.game=ended; dh.net.room.epoch=dh.net.room.epoch+1; dh.net.room.hold=0
N.control(dh,'modal-changed'); difficultyStep(4)
A.action(dh,'next'); difficultyStep(8)
eq(dh.game.aiDifficulty,'hard','next multiplayer hand keeps difficulty')
eq(A.view(dg).aiDifficulty,'hard','next hand difficulty synchronized')
A.action(dh,'new'); A.action(dh,'ai-difficulty:easy'); A.action(dh,'cancel-new'); difficultyStep(3)
eq(dh.net.room.aiDifficulty,'hard','cancel keeps multiplayer difficulty')
A.action(dh,'new'); A.action(dh,'ai-difficulty:easy'); A.action(dh,'confirm-new'); difficultyStep(4)
eq(dg.net.room.status,'lobby','new match returns to lobby')
eq(dg.net.room.aiDifficulty,'easy','new match applies changed difficulty')
return checks
