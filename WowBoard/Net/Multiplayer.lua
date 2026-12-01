-- One authoritative host. Guests receive viewer-filtered state only; the
-- host alone owns the seed/wall and invokes the game engine.
--
-- Bandwidth model: WoW grants each addon prefix 10 messages,
-- refilled at 1 per second, across every chat type and target. So:
--   * the public table state (rivers, melds, scores, result) is
--     broadcast ONCE per change to PARTY/RAID as a diff of the previous
--     broadcast ("pub"), instead of one whispered copy per guest;
--   * a seat's private fields (hand, options, legal discards, furiten)
--     are whispered ("priv"), and only when they actually changed;
--   * liveness rides on the group advert every HEARTBEAT seconds (one frame
--     for all guests); guests ping the host but the host no longer replies;
--   * a frame is retransmitted only after its previous copy has left the
--     local send queue and RETRY seconds passed without an ack.
local _,M=...
local N,W,G=M.Multiplayer or {},M.Wire,M.Game
M.Multiplayer=N
N.HEARTBEAT=8; N.TIMEOUT=30; N.RETRY=6
local CONTROL={prio=true}
local VERSION_MISMATCH="애드온 버전이 다릅니다. 모두 같은 버전으로 업데이트하세요."
local function integer(v,min,max) return type(v)=="number" and v%1==0 and v>=min and v<=max end
local function send(n,target,p,channel,reuseId,opts)
    p.version=W.VERSION
    return W.send(n.wire,target,p,channel,reuseId,opts)
end
local function control(n,target,p,key) return send(n,target,p,nil,nil,{prio=true,key=key}) end
-- Seconds since a frame fully left the queue; nil while still queued.
local function idleFor(n,frameId,since)
    local at=W.flushed(n.wire,frameId)
    if not at then return nil end
    return n.clock-math.max(at,since or 0)
end
local function member(n,name) return name==n.io.id or n.io.member(name) end
local function owner(n) return n.room and n.room.host==n.io.id end
local function seatFor(r,name)
    for i,p in ipairs(r.members) do if p.name==name then return i end end
end
-- Board games: the host plays boardSide, the lowest-seated human guest plays
-- the other side (an AI when there is none) and further members spectate.
local function boardOpponent(r)
    for seat=2,4 do if r.members[seat] and r.members[seat].name then return seat end end
end
N.boardOpponent=boardOpponent
local function boardSeats(r)
    local sides={[1]=r.boardSide or 1}
    local opponent=boardOpponent(r)
    if opponent then sides[opponent]=3-(r.boardSide or 1) end
    return sides
end
N.boardSeats=boardSeats
local function blocked(app)
    local r=app.net.room
    if r.paused or app.confirmNewGame then return true end
    for seat,p in ipairs(r.members) do
        -- A disconnected spectator never pauses a board game.
        local player=not r.board or (r.boardSides and r.boardSides[seat])
        if p.name and not p.online and player then return true end
    end
    return false
end
-- Identifies the decision point a guest command answers. It is broadcast,
-- so it must not contain the drawn tile id (ids encode the tile kind, which
-- leaked every player's draw before). A response window stays keyed by the
-- public discarded tile so other players' passes do not invalidate it; in a
-- discard phase only the turn player acts, so the public revision is stable.
-- Built from public view fields only, so guests derive it locally instead
-- of receiving it in every packet.
local function decisionOf(epoch,view,board)
    if board then return epoch..":B:"..tostring(board.rev) end
    if not view then return "lobby" end
    if view.pending then return epoch..":R:"..view.pending.source..":"..view.pending.tile.id..":"..tostring(view.pending.kan==true) end
    return epoch..":D:"..view.turn..":"..view.revision
end
local function decision(r)
    if r.board then return r.epoch..":B:"..tostring(r.boardRev) end
    local g=r.game
    if not g then return "lobby" end
    if g.pending then return r.epoch..":R:"..g.pending.source..":"..g.pending.tile.id..":"..tostring(g.pending.kan~=nil) end
    return r.epoch..":D:"..g.turn..":"..g.revision
end
local function resetUI(app)
    app.resultPresentation=nil
    app.selected=nil; app.elapsed=0; app.riichiSelecting=false; app.choiceKind=nil; app.choicePage=1
    app.resultDetails=false; app.resultTable=false; app.resultIndex=1; app.announcement=nil; app.announcementQueue=nil; app.announcementGame=nil
end
local function banner(app,dt)
    if app.confirmNewGame or app.paused or app.page~="table" or not app.announcement then return false end
    app.announcement.remaining=math.max(0,app.announcement.remaining-dt)
    if app.announcement.remaining>0.000001 then return false end
    app.announcement=table.remove(app.announcementQueue,1)
    if not app.announcement then app.announcementQueue=nil; app.announcementGame=nil end
    return true
end
local function apply(app,payload)
    local n,r=app.net,app.net.room
    local epochChanged=r.appliedEpoch~=payload.epoch
    local revision=app.netView and app.netView.revision
    if payload.board then revision=app.board and app.board.room and app.board.rev end
    r.status=payload.state; r.members=W.copy(payload.members); r.epoch=payload.epoch; r.matchLength=payload.matchLength
    r.aiDifficulty=payload.aiDifficulty=="hard" and "hard" or "easy"
    r.gameKind=(payload.gameKind=="mahjong" or M.BoardGames.games[payload.gameKind or ""]) and payload.gameKind or "mahjong"
    r.boardSide=payload.boardSide==2 and 2 or 1
    r.boardDifficulty=M.BoardGames.difficultyNames[payload.boardDifficulty or ""] and payload.boardDifficulty or "easy"
    if n.pendingReady and r.members[r.seat].ready==n.pendingReady.ready then n.pendingReady=nil end
    r.decision=payload.decision; r.seq=payload.seq; r.appliedEpoch=payload.epoch
    r.disconnected=false; app.paused=payload.paused
    -- The new state is the acknowledgement of an accepted action: the decision
    -- point moved on, or this seat's response is recorded.
    if epochChanged or (n.pendingAction and (n.pendingAction.packet.decision~=payload.decision or
        (payload.view and payload.view.pending and payload.view.pending.responded))) then
        n.pendingAction=nil
        r.actionError=nil
    end
    if epochChanged then resetUI(app); n.eventSerial=0; app.confirmNewGame=nil; n.pendingReady=nil end
    if payload.view then
        if app.board and app.board.room then app.board=n.localBoard end
        app.netView=M.Perspective.view(payload.view,r.seat)
        if not owner(n) then
            if epochChanged then app.game={} end
            app.game.status=payload.view.status; app.game.revision=payload.view.revision; app.game.result=payload.view.result
        end
        if revision~=payload.view.revision then app.selected=nil; app.riichiSelecting=false; app.choiceKind=nil end
        if epochChanged then app.page="table" end
        -- Announcements travel keyed by serial so the sliding window does not
        -- resend every shifted entry; replay them in serial order.
        local events={}
        for _,event in pairs(payload.announcements or {}) do events[#events+1]=event end
        table.sort(events,function(a,b) return a.serial<b.serial end)
        for _,event in ipairs(events) do if event.serial>(n.eventSerial or 0) then
            n.eventSerial=event.serial
            if event.finished then app.announcement=nil; app.announcementQueue=nil end
            app.announcementGame=app.game; app.announcementQueue=app.announcementQueue or {}
            local seats={}; for _,seat in ipairs(event.seats) do seats[#seats+1]=M.Perspective.seat(seat,r.seat) end
            local duration=M.App.announcementDuration(event)
            app.announcementQueue[#app.announcementQueue+1]={serial=event.serial,kind=event.kind,seats=seats,finished=event.finished,duration=duration,remaining=duration}
        end end
        if not app.announcement and app.announcementQueue then app.announcement=table.remove(app.announcementQueue,1) end
    elseif payload.board then
        app.netView=nil
        if owner(n) then app.board=r.board
        else
            local sides=payload.board.sides or {}
            r.boardSides=sides
            local previous=app.board and app.board.room and not epochChanged and app.board or nil
            app.board=M.BoardGames.fromSnapshot(payload.board,sides[r.seat],previous)
            app.board.sides=sides
        end
        if epochChanged then app.boardPromotion=nil; app.confirmResign=nil end
        if revision~=payload.board.rev then app.boardNotice=nil; app.confirmResign=nil end
        if epochChanged then app.page="board" end
    else app.netView=nil; app.page="multiplayer" end
    n.dirty=true
end

-- Host-side snapshots -------------------------------------------------------
local function announcementMap(g)
    local out={}
    for _,event in ipairs(g and g.announcements or {}) do out[event.serial]=W.copy(event) end
    return out
end
local function publicSnapshot(app)
    local r=app.net.room
    local view=r.game and G.publicView(r.game) or nil
    if view then for i,p in ipairs(view.seats) do p.name=r.members[i].name end end
    local board
    if r.board then
        board=M.BoardGames.snapshot(r.board); board.rev=r.boardRev; board.sides=W.copy(r.boardSides)
    end
    return {state=r.status,matchLength=r.matchLength,aiDifficulty=r.aiDifficulty,members=W.copy(r.members),
        gameKind=r.gameKind,boardSide=r.boardSide,boardDifficulty=r.boardDifficulty,board=board,
        epoch=r.epoch,seq=r.seq,paused=blocked(app),view=view,announcements=announcementMap(r.game),privSeq={}}
end
local function compose(public,private,seat)
    local payload={}
    for k,v in pairs(public) do payload[k]=v end
    payload.decision=decisionOf(public.epoch,public.view,public.board)
    if public.view then payload.view=G.mergeView(public.view,private or {},seat) end
    return payload
end
local function activePeers(n)
    local out={}
    for name,peer in pairs(n.peers) do if not peer.left then out[name]=peer end end
    return out
end
local function prunePublicHistory(n)
    local oldest=n.pubLast and n.pubLast.seq or 0
    for _,peer in pairs(activePeers(n)) do oldest=math.min(oldest,peer.pubAcked or 0) end
    local newest=n.pubLast and n.pubLast.seq or 0
    for seq in pairs(n.pubHistory) do
        if seq<oldest or newest-seq>40 then n.pubHistory[seq]=nil end
    end
end
-- Whisper a catch-up public diff (from what the guest acknowledged) or a
-- full snapshot when that baseline is no longer kept.
local function resyncPublic(n,peer)
    local current=n.pubLast; if not current then return end
    local base=peer.pubAcked and peer.pubAcked>0 and n.pubHistory[peer.pubAcked] or nil
    local packet={kind="pub",session=n.room.session,seq=current.seq,baseSeq=base and base.seq or 0,patch=W.diff(base,current)}
    peer.pubFrame=send(n,peer.name,packet); peer.pubRetryAt=n.clock
end
local function broadcastPublic(n,public)
    local base=n.pubLast
    n.pubLast=public; n.pubHistory[public.seq]=public
    local peers=activePeers(n)
    if next(peers)==nil then return end
    local packet={kind="pub",session=n.room.session,seq=public.seq,baseSeq=base and base.seq or 0,patch=W.diff(base,public)}
    -- Public state holds nothing room-private (room chat was removed in
    -- 0.11.3; members talk in /party), so every change is one broadcast.
    local channel=n.io.channel()
    if channel then
        local frame=send(n,nil,packet,channel)
        n.lastBroadcast=n.clock
        for _,peer in pairs(peers) do peer.pubFrame=frame end
    else
        -- No group channel (e.g. instance group): one whisper per guest.
        for _,peer in pairs(peers) do peer.pubFrame=send(n,peer.name,packet) end
    end
    prunePublicHistory(n)
end
local function transmitPrivate(n,peer)
    if peer.privPending or not peer.privDesired then return end
    local payload=peer.privDesired; peer.privDesired=nil
    local packet={kind="priv",session=n.room.session,seq=payload.seq,baseSeq=peer.privBaseSeq or 0,patch=W.diff(peer.privBase,payload)}
    peer.privPending={payload=payload,packet=packet,frameId=send(n,peer.name,packet)}
end
local function stagePrivate(n,r,peer,seat)
    if not r.game then return end
    local private=G.privateView(r.game,seat)
    local encoded=W.encode(private)
    if peer.privEpoch~=r.epoch or encoded~=peer.privEncoded then
        peer.privEpoch=r.epoch; peer.privEncoded=encoded; peer.privMark=r.seq
        private.seq=r.seq; peer.privDesired=private
    end
end
local function publish(app)
    local n,r=app.net,app.net.room
    r.seq=r.seq+1
    local public=publicSnapshot(app)
    for seat,p in ipairs(r.members) do if p.name and seat~=1 then
        local peer=n.peers[p.name]
        if peer and not peer.left then
            stagePrivate(n,r,peer,seat)
            public.privSeq[seat]=peer.privMark
            transmitPrivate(n,peer)
        end
    end end
    broadcastPublic(n,public)
    apply(app,compose(public,r.game and G.privateView(r.game,1),1))
end
local function synchronized(n)
    local current=n.pubLast and n.pubLast.seq or 0
    -- Offline players are handled by blocked(). Keep spectator reconnect state,
    -- but wait for acknowledgements only from seats that can still send one.
    for _,seat in ipairs(n.room.members) do
        local peer=seat.online and n.peers[seat.name]
        if peer and ((peer.pubAcked or 0)<current or peer.privPending or peer.privDesired) then return false end
    end
    return true
end
-- The guest reports what it holds (have/privHave), so a gap after a lost
-- frame is repaired with a diff from that point instead of a full snapshot
-- (a long Go game is several kilobytes, i.e. 20+ frames at 1 frame/s).
local function fullSync(n,r,peer,seat,have,privHave)
    peer.pubAcked=(integer(have,1,1e12) and n.pubHistory[have]) and have or 0
    if r.game then
        local pending=peer.privPending
        if pending and privHave==pending.payload.seq then peer.privBase=pending.payload; peer.privBaseSeq=privHave
        elseif privHave~=peer.privBaseSeq then peer.privBase=nil; peer.privBaseSeq=0 end
        peer.privPending=nil
        local private=G.privateView(r.game,seat)
        peer.privEncoded=W.encode(private); peer.privEpoch=r.epoch
        -- Every state change publishes, so the current private part is the
        -- one the latest public snapshot already references by this mark.
        private.seq=peer.privMark or r.seq; peer.privMark=private.seq
        if peer.privBaseSeq~=private.seq then peer.privDesired=private; transmitPrivate(n,peer) else peer.privDesired=nil end
    else peer.privPending=nil; peer.privDesired=nil end
    if peer.pubAcked<(n.pubLast and n.pubLast.seq or 0) then resyncPublic(n,peer) end
end

local function advert(n,target)
    local r=n.room
    local channel=target and "WHISPER" or n.io.channel()
    if channel then send(n,target,{kind="advert",host=n.io.id,session=r.session,state=r.status,game=r.gameKind},channel,nil,{prio=true,key="advert"}) end
    return channel~=nil
end
local function restore(app,message)
    local n=app.net
    n.room=nil; n.peers={}; n.joining=nil; n.pub=nil; n.priv=nil; n.composed=nil; n.pendingAction=nil; n.pendingReady=nil
    n.pubLast=nil; n.pubHistory={}
    app.netView=nil; app.game=n.localGame or app.game; n.localGame=nil
    if app.board and app.board.room then app.board=n.localBoard end
    n.localBoard=nil; app.boardPromotion=nil; app.boardNotice=nil; app.confirmResign=nil
    resetUI(app); app.confirmNewGame=nil; app.paused=n.localPaused or false; app.page="multiplayer"
    if app.wantsSingle then app.page=app.singlePage=="board" and app.board and "board" or "table" end
    app.wantsSingle=nil
    n.message=message or "방에서 나왔습니다."; n.dirty=true
end
local function holdFor(r,g,previous)
    for _,event in ipairs(g.announcements or {}) do if event.serial>previous then r.hold=r.hold+M.App.announcementDuration(event) end end
end
local function engineFault(app,err)
    local n,r=app.net,app.net.room
    r.paused=true
    n.message="대국 처리 오류로 방을 일시정지했습니다. 새 대국으로 다시 시작하세요. ("..tostring(err)..")"
end
local function acceptBoardCommand(app,seat,p)
    local r=app.net.room
    local side=r.boardSides and r.boardSides[seat]
    if not side then return false,"관전 중에는 둘 수 없습니다." end
    local ok,reason,fault=M.BoardGames.tryCommand(r.board,side,p.command,r.board.mode=="ai")
    if fault then engineFault(app,reason); publish(app); return false,reason end
    if not ok then return false,reason end
    r.boardRev=r.boardRev+1; r.board.rev=r.boardRev; r.elapsed=0
    publish(app); return true
end
local function acceptCommand(app,sender,p)
    local n,r=app.net,app.net.room
    local seat=seatFor(r,sender)
    if not seat or r.status~="playing" then return false,"대국 중이 아닙니다." end
    if p.epoch~=r.epoch then return false,"새 대국이 시작되었습니다." end
    if blocked(app) then return false,"대국이 일시정지 중입니다." end
    if r.hold>0 then return false,"안내가 끝난 뒤 다시 선택하세요." end
    if type(p.command)~="string" or #p.command>160 then return false,"잘못된 요청입니다." end
    if p.decision~=decision(r) then return false,"상태가 바뀌었습니다. 다시 선택하세요." end
    if r.board then return acceptBoardCommand(app,seat,p) end
    local g=r.game; local previous=g.announcementSerial or 0
    local ok,err,fault=G.tryPerform(g,seat,p.command)
    if fault then engineFault(app,err); publish(app); return false,err end
    if not ok then return false,err end
    holdFor(r,g,previous)
    r.elapsed=0; publish(app); return true
end
function N.attach(app,io)
    local n={io=io,clock=0,rooms={},peers={},request=0,dirty=false,pubHistory={},message="같은 파티의 방을 찾거나 방을 만드세요."}
    app.net=n
    n.wire=W.new(io.send,function(sender,p,channel)
        local ok,err=pcall(N.receive,app,sender,p,channel)
        if not ok then n.lastProtocolError=tostring(err) end
    end,function(sender) return member(n,sender) end)
    return n
end

-- Guest-side state assembly ---------------------------------------------------
local function sendAck(n)
    local r=n.room
    n.lastAck=n.clock; n.ackDue=nil
    control(n,r.host,{kind="ack",session=r.session,pub=n.pub and n.pub.seq or 0,priv=n.priv and n.priv.seq or 0},"ack")
end
-- Public and private parts of one change usually arrive together; a short
-- delay lets a single ack confirm both (the guest has the same 1/s budget).
local function ack(n) n.ackDue=n.ackDue or n.clock end
local function requestSync(n)
    if n.clock-(n.syncAt or -100)<4 then return end
    n.syncAt=n.clock
    control(n,n.room.host,{kind="sync",session=n.room.session,have=n.pub and n.pub.seq or 0,privHave=n.priv and n.priv.seq or 0},"sync")
end
local function validPublic(n,payload,seq)
    local r=n.room
    if type(payload)~="table" or payload.seq~=seq or not integer(payload.epoch,0,1e8) or
        (payload.state~="lobby" and payload.state~="playing") or type(payload.members)~="table" or #payload.members~=4 then return false end
    if not payload.members[r.seat] or payload.members[r.seat].name~=n.io.id then return false end
    if payload.state=="playing" then
        if type(payload.board)=="table" then
            if not M.BoardGames.games[payload.board.kind or ""] or type(payload.board.cells)~="table" then return false end
        elseif type(payload.view)~="table" or type(payload.view.seats)~="table" or #payload.view.seats~=4 then return false end
    end
    return true
end
local function render(app)
    local n,r=app.net,app.net.room
    local public=n.pub; if not public then return end
    local private
    if public.state=="playing" and public.view then
        -- Show a public snapshot only with the private part it references,
        -- so the hand and the rivers always come from the same revision.
        local mark=type(public.privSeq)=="table" and public.privSeq[r.seat] or nil
        if not n.priv or n.priv.seq~=mark then return end
        private=n.priv
    end
    local key=public.seq..":"..(private and private.seq or 0)
    if n.composed==key then return end
    local payload=compose(public,private,r.seat)
    if payload.view and (type(payload.view.options)~="table" or type(payload.view.discardIds)~="table") then return end
    local applied=pcall(apply,app,payload)
    if not applied then n.message="잘못된 동기화 데이터를 받았습니다."; n.dirty=true; return end
    n.composed=key
end
local function receivePublic(app,p)
    local n=app.net
    if not integer(p.seq,1,1e12) or not integer(p.baseSeq,0,1e12) then return end
    local have=n.pub and n.pub.seq or 0
    if p.seq<=have then ack(n); return end
    if p.baseSeq~=0 and p.baseSeq~=have then requestSync(n); return end
    local ok,payload=pcall(W.patch,p.baseSeq~=0 and n.pub or nil,p.patch)
    if not ok or not validPublic(n,payload,p.seq) then requestSync(n); return end
    n.pub=payload; render(app); ack(n)
end
local function receivePrivate(app,p)
    local n=app.net
    if not integer(p.seq,1,1e12) or not integer(p.baseSeq,0,1e12) then return end
    local have=n.priv and n.priv.seq or 0
    if p.seq<=have then ack(n); return end
    if p.baseSeq~=0 and p.baseSeq~=have then requestSync(n); return end
    local ok,payload=pcall(W.patch,p.baseSeq~=0 and n.priv or nil,p.patch)
    if not ok or type(payload)~="table" or payload.seq~=p.seq then requestSync(n); return end
    n.priv=payload; render(app); ack(n)
end

local function rejectAction(app,reason)
    local n=app.net
    n.message=reason or "현재 차례의 선택을 다시 확인하세요."
    if n.room.board or n.room.gameKind~="mahjong" then app.boardNotice=n.message
    else n.room.actionError=n.message end
    n.dirty=true
end

function N.receive(app,sender,p,channel)
    local n=app.net
    if not n or sender==n.io.id or not member(n,sender) or type(p.kind)~="string" then return end
    local r=n.room
    if p.version~=W.VERSION then
        if channel~="WHISPER" then return end
        if p.kind=="join" and owner(n) and p.session==r.session then
            control(n,sender,{kind="error",session=r.session,message=VERSION_MISMATCH})
        elseif p.kind=="error" and n.joining and sender==n.joining.host
                and (p.session==nil or p.session==n.joining.session) then
            -- Older hosts omitted the session on version errors.
            n.joining=nil; n.rooms[sender]=nil; n.message=VERSION_MISMATCH; n.dirty=true
        end
        return
    end
    if p.kind=="discover" then if owner(n) then advert(n,sender) end; return end
    if p.kind=="advert" then
        if p.host==sender and type(p.session)=="string" and #p.session<=96 and (p.state=="lobby" or p.state=="playing") then
            local game=(p.game=="mahjong" or M.BoardGames.games[p.game or ""]) and p.game or nil
            n.rooms[sender]={host=sender,session=p.session,state=p.state,gameKind=game,at=n.clock}; n.dirty=true
            -- The host's periodic group advert doubles as the room heartbeat.
            if r and not owner(n) and sender==r.host and p.session==r.session then n.lastHost=n.clock; r.disconnected=false end
        end
        return
    end
    -- The public state broadcast is the only room packet allowed on a group channel.
    if p.kind=="pub" and r and not owner(n) and sender==r.host and p.session==r.session then
        n.lastHost=n.clock; r.disconnected=false
        receivePublic(app,p); return
    end
    if channel~="WHISPER" then return end
    if p.kind=="error" then
        if (n.joining and sender==n.joining.host) or (r and sender==r.host) then
            n.message=type(p.message)=="string" and p.message:sub(1,240) or "연결 요청이 거절되었습니다."
            n.joining=nil; n.pendingAction=nil; n.dirty=true
        end
        return
    end
    if p.kind=="join" then
        if not owner(n) or p.session~=r.session then return end
        local seat=seatFor(r,sender)
        local returning=seat~=nil
        if not seat and r.status=="lobby" then for i=2,4 do if not r.members[i].name then seat=i; break end end end
        if not seat then control(n,sender,{kind="error",message=r.status=="lobby" and "방이 가득 찼습니다." or "대국 진행 중에는 새 참가자를 받을 수 없습니다."}); return end
        r.members[seat]={name=sender,online=true,ready=returning and r.members[seat].ready or false}
        n.peers[sender]={name=sender,lastSeen=n.clock,request=0,pubAcked=0}
        control(n,sender,{kind="joined",session=r.session,seat=seat})
        publish(app); return
    end
    if p.kind=="joined" then
        if not n.joining or n.joining.host~=sender or n.joining.session~=p.session or not integer(p.seat,2,4) then return end
        if not r then
            n.localGame=app.game; n.localPaused=app.paused; n.localBoard=app.board
            n.room={host=sender,session=p.session,seat=p.seat,members={},epoch=0,status="lobby",seq=0}
            resetUI(app); app.page="multiplayer"
        end
        n.joining=nil; n.pub=nil; n.priv=nil; n.composed=nil; n.lastHost=n.clock; n.message="방에 참가했습니다."; n.dirty=true
        n.syncAt=nil; requestSync(n); return
    end
    if not r or p.session~=r.session then return end
    if owner(n) then
        local seat=seatFor(r,sender); local peer=n.peers[sender]
        if not seat or not peer then return end
        if peer.left then return end
        peer.lastSeen=n.clock
        local cameBack=not r.members[seat].online; r.members[seat].online=true
        if p.kind=="ack" or p.kind=="action" then
            if integer(p.pub,0,1e12) and n.pubLast and p.pub<=n.pubLast.seq then peer.pubAcked=math.max(peer.pubAcked or 0,p.pub) end
            if integer(p.priv,0,1e12) and peer.privPending and p.priv==peer.privPending.payload.seq then
                peer.privBase=peer.privPending.payload; peer.privBaseSeq=p.priv; peer.privPending=nil; transmitPrivate(n,peer)
            end
        end
        if p.kind=="sync" then
            if n.clock-(peer.syncAt or -100)>=2 then peer.syncAt=n.clock; fullSync(n,r,peer,seat,p.have,p.privHave) end
        elseif p.kind=="ping" then -- liveness only; the group advert answers it
        elseif p.kind=="leave" then
            if r.status=="lobby" then r.members[seat]={online=true,ready=true}; n.peers[sender]=nil
            else r.members[seat].online=false; peer.left=true; peer.privPending=nil; peer.privDesired=nil end
            publish(app); return
        elseif p.kind=="readyState" and r.status=="lobby" and p.epoch==r.epoch and type(p.ready)=="boolean" then
            r.members[seat].ready=p.ready; publish(app); return
        elseif p.kind=="action" and integer(p.request,1,1e12) then
            if p.request>peer.request then
                peer.request=p.request
                peer.requestAccepted,peer.requestReason=acceptCommand(app,sender,p)
            end
            -- Accepted actions are acknowledged by the next state update;
            -- only a rejection needs a reply (keyed: one queued per guest).
            if not (p.request==peer.request and peer.requestAccepted) then
                control(n,sender,{kind="actionAck",session=r.session,request=p.request,accepted=false,
                    message=type(peer.requestReason)=="string" and peer.requestReason:sub(1,120) or nil},"actionAck")
            end
        end
        if cameBack then publish(app) end
    elseif sender==r.host then
        n.lastHost=n.clock; r.disconnected=false
        if p.kind=="close" then restore(app,"방장이 방을 닫았습니다."); return end
        if p.kind=="actionAck" then
            if n.pendingAction and n.pendingAction.packet.request==p.request then
                n.dirty=true
                -- An accepted action stays pending (no new input, no resend)
                -- until the resulting state arrives; apply() clears it when
                -- the decision changes. Acting on the stale view would only be
                -- rejected.
                if p.accepted then n.pendingAction.accepted=true
                else
                    n.pendingAction=nil
                    local reason=type(p.message)=="string" and p.message:sub(1,120) or "현재 차례의 선택을 다시 확인하세요."
                    rejectAction(app,reason)
                end
            end
            return
        end
        if p.kind=="pub" then receivePublic(app,p); return end
        if p.kind=="priv" then receivePrivate(app,p); return end
        -- "beat" (heartbeat without a group channel) needs no handling.
    end
end
local function newPeerState(n)
    n.pubLast=nil; n.pubHistory={}
end
function N.control(app,action)
    local n=app.net
    if (action=="mp-open" or action=="mp-host" or action:match("^mp%-join:")) and not (n and n.room) and app.page~="multiplayer" then
        app.singlePage=app.page=="board" and "board" or "table"
    end
    if action=="mp-open" then app.page="multiplayer" end
    if not n then app.message="멀티플레이는 와우에서 사용할 수 있습니다."; return end
    local r=n.room
    if action=="mp-open" then
        if r then return end
        action="mp-find"
    end
    if action=="mp-find" then
        local channel=n.io.channel()
        if not channel then n.message="일반 파티 또는 공격대가 필요합니다. 자동 매칭 파티는 지원하지 않습니다." else
            send(n,nil,{kind="discover"},channel,nil,{prio=true,key="discover"}); n.message="파티의 방을 찾고 있습니다."
        end
    elseif action=="mp-host" and not r and not n.joining then
        if not n.io.channel() then n.message="일반 파티 또는 공격대가 필요합니다. 자동 매칭 파티는 지원하지 않습니다."; n.dirty=true; return end
        n.localGame=app.game; n.localPaused=app.paused; n.localBoard=app.board; resetUI(app)
        n.request=n.request+1
        -- The session rides on every packet; the host is already identified
        -- by the sender, so a short random token is enough.
        n.room={host=n.io.id,session=string.format("%x.%x",n.io.seed(),n.request),seat=1,status="lobby",epoch=0,seq=0,hold=0,elapsed=0,
            matchLength=app.game.matchLength or "south",aiDifficulty=app.game.aiDifficulty or "easy",
            -- Opening a room from a board page offers that game first.
            gameKind=app.singlePage=="board" and app.board and app.board.kind or "mahjong",boardSide=1,boardDifficulty="hard",boardRev=0,
            members={{name=n.io.id,ready=true,online=true},{ready=true,online=true},{ready=true,online=true},{ready=true,online=true}}}
        n.message="참가자가 준비하면 대국을 시작하세요. 빈자리는 AI가 맡습니다."
        n.peers={}; newPeerState(n); app.page="multiplayer"; publish(app); advert(n); n.heartbeat=n.clock
    elseif action:match("^mp%-join:") and not n.joining then
        local host=action:sub(9); local found=n.rooms[host]
        if not found or not member(n,host) or (r and r.host~=host) then n.message="참가할 방을 다시 찾아주세요."
        else
            n.joining={host=host,session=found.session,at=n.clock}; n.message="방에 참가하는 중입니다."
            n.joining.frameId=control(n,host,{kind="join",session=found.session},"join")
        end
    elseif action=="mp-ready" and r and not owner(n) and r.status=="lobby" then
        if not r.members[r.seat] then return end
        n.pendingReady={kind="readyState",session=r.session,epoch=r.epoch,ready=not r.members[r.seat].ready}
        n.readyAt=n.clock; n.readyFrame=control(n,r.host,n.pendingReady,"ready")
    elseif action:match("^mp%-length:") and owner(n) and r.status=="lobby" then
        local length=action:sub(11)
        if (length=="east" or length=="south") and length~=r.matchLength then
            r.matchLength=length; r.epoch=r.epoch+1
            for seat,p in ipairs(r.members) do p.ready=seat==1 or not p.name end
            n.message="대국 방식이 변경되었습니다. 참가자는 다시 준비해주세요."; publish(app)
        end
    elseif action:match("^mp%-difficulty:") and owner(n) and r.status=="lobby" then
        local difficulty=action:match("^mp%-difficulty:(.+)$")
        if (difficulty=="easy" or difficulty=="hard") and difficulty~=r.aiDifficulty then
            r.aiDifficulty=difficulty; r.epoch=r.epoch+1
            for seat,p in ipairs(r.members) do p.ready=seat==1 or not p.name end
            n.message="AI 난이도가 변경되었습니다. 참가자는 다시 준비해주세요."; publish(app)
        end
    elseif action:match("^mp%-game:") and owner(n) and r.status=="lobby" then
        local kind=action:match("^mp%-game:(%a+)$")
        if (kind=="mahjong" or M.BoardGames.games[kind or ""]) and kind~=r.gameKind then
            r.gameKind=kind; r.epoch=r.epoch+1
            for seat,p in ipairs(r.members) do p.ready=seat==1 or not p.name end
            n.message="게임이 변경되었습니다. 참가자는 다시 준비해주세요."; publish(app)
        end
    elseif action:match("^mp%-side:") and owner(n) and r.status=="lobby" then
        local side=tonumber(action:match("(%d)$"))
        if (side==1 or side==2) and side~=r.boardSide then
            r.boardSide=side; r.epoch=r.epoch+1
            for seat,p in ipairs(r.members) do p.ready=seat==1 or not p.name end
            n.message="진영이 변경되었습니다. 참가자는 다시 준비해주세요."; publish(app)
        end
    elseif action:match("^mp%-board%-difficulty:") and owner(n) and r.status=="lobby" then
        local level=action:match(":(%a+)$")
        if M.BoardGames.difficultyNames[level or ""] and level~=r.boardDifficulty then
            r.boardDifficulty=level; publish(app)
        end
    elseif action=="mp-start" and owner(n) and r.status=="lobby" then
        for _,p in ipairs(r.members) do if p.name and (not p.ready or not p.online) then n.message="모든 참가자의 준비를 기다려주세요."; n.dirty=true; return end end
        r.status="playing"; r.epoch=r.epoch+1; r.hold=0; r.elapsed=0
        if r.gameKind and r.gameKind~="mahjong" then
            r.game=nil; r.boardSides=boardSeats(r)
            local opponent=boardOpponent(r)
            r.board=M.BoardGames.new(r.gameKind,opponent and "net" or "ai",r.boardSide or 1,r.boardDifficulty)
            r.board.room=true; r.board.mySide=r.boardSide or 1
            r.boardRev=1; r.board.rev=1
            app.boardPromotion=nil; app.boardNotice=nil
        else
            r.board=nil; r.boardSides=nil
            r.game=G.new(n.io.seed(),{matchLength=r.matchLength,aiDifficulty=r.aiDifficulty}); app.game=r.game
            for i,p in ipairs(r.members) do r.game.seats[i].ai=not p.name end
        end
        publish(app)
    elseif action=="mp-leave" and r then
        if owner(n) then for name in pairs(n.peers) do control(n,name,{kind="close",session=r.session}) end
        else control(n,r.host,{kind="leave",session=r.session}) end
        restore(app)
    elseif action=="mp-sync" and r and not owner(n) then
        n.joining={host=r.host,session=r.session,at=n.clock}
        n.joining.frameId=control(n,r.host,{kind="join",session=r.session},"join")
    elseif action:match("^mp%-ai:") and owner(n) then
        local seat=tonumber(action:match("(%d+)$")); local p=seat and r.members[seat]
        if seat and seat~=1 and p and p.name and not p.online then
            control(n,p.name,{kind="close",session=r.session}); n.peers[p.name]=nil; r.members[seat]={ready=true,online=true}
            if r.game then r.game.seats[seat].ai=true end
            if r.board and r.boardSides and r.boardSides[seat] then
                -- The disconnected player's side continues with the room's board AI.
                r.boardSides[seat]=nil; r.board.mode="ai"; r.board.search=nil; r.board.delay=0
                r.boardRev=r.boardRev+1; r.board.rev=r.boardRev
            end
            publish(app)
        end
    elseif action=="pause" and owner(n) then r.paused=not r.paused; publish(app)
    elseif (action=="confirm-new" or action=="board-lobby") and owner(n) then
        if action=="confirm-new" then
            r.matchLength=app.newMatchLength or r.matchLength
            r.aiDifficulty=app.newAIDifficulty or r.aiDifficulty
        end
        r.game=nil; r.board=nil; r.boardSides=nil; r.status="lobby"; r.epoch=r.epoch+1; r.hold=0; r.paused=false
        app.page="multiplayer"
        for seat,p in ipairs(r.members) do p.ready=seat==1 or not p.name end
        publish(app)
    elseif action=="next" and owner(n) and r.game and r.game.status=="finished" and not G.matchEnded(r.game) and r.hold<=0 then
        local nextGame=G.nextHand(r.game)
        if nextGame then
            r.game=nextGame; r.epoch=r.epoch+1; r.elapsed=0; app.game=r.game
            for i,p in ipairs(r.members) do r.game.seats[i].ai=not p.name end
            publish(app)
        end
    elseif action=="modal-changed" and owner(n) then publish(app)
    elseif action=="mp-menu" and r then app.page="multiplayer"
    end
    n.dirty=true
end
function N.command(app,command)
    local n,r=app.net,app.net.room
    if r.status~="playing" or r.disconnected or app.paused or n.pendingAction then return end
    local p={kind="action",session=r.session,epoch=r.epoch,decision=r.decision,command=command}
    if owner(n) then
        local ok,reason=acceptCommand(app,n.io.id,p)
        if ok then r.actionError=nil else rejectAction(app,reason) end
    else
        n.request=n.request+1; p.request=n.request
        -- The command doubles as an ack of everything received so far.
        p.pub=n.pub and n.pub.seq or 0; p.priv=n.priv and n.priv.seq or 0; n.ackDue=nil; n.lastAck=n.clock
        n.pendingAction={packet=p,at=n.clock,frameId=control(n,r.host,p)}
    end
end
-- Host AI turn: same safety net as local play (fallback move, then pause).
local function hostAIStep(app,g,seat,auto)
    local r=app.net.room
    local previous=g.announcementSerial or 0
    local command,view
    if auto then command="discard:"..g.drawnId
    else view=G.view(g,seat); command=M.AI.safeAction(view) end
    local ok,err,fault=G.tryPerform(g,seat,command)
    if not ok and view and not fault then
        local fallback=M.AI.fallbackAction(view)
        if fallback and fallback~=command then ok,err,fault=G.tryPerform(g,seat,fallback) end
    end
    if not ok then engineFault(app,err); publish(app); return end
    holdFor(r,g,previous)
    publish(app)
end
function N.update(app,dt)
    local n=app.net
    n.clock=n.clock+dt; W.update(n.wire,dt)
    for name,room in pairs(n.rooms) do if n.clock-room.at>30 or not member(n,name) then n.rooms[name]=nil; n.dirty=true end end
    if n.joining and n.clock-n.joining.at>20 then n.joining=nil; n.message="참가 응답이 없습니다. 방 찾기 후 다시 참가하세요."; n.dirty=true end
    if n.joining then
        local idle=idleFor(n,n.joining.frameId,n.joining.sentAt)
        if idle and idle>=4 then
            n.joining.sentAt=n.clock
            n.joining.frameId=control(n,n.joining.host,{kind="join",session=n.joining.session},"join")
        end
    end
    local r=n.room
    if r then
        if n.clock-(n.heartbeat or -100)>=N.HEARTBEAT then
            n.heartbeat=n.clock
            -- A broadcast or an ack sent within the interval already proves
            -- liveness; the lobby keeps advertising for the room list.
            if owner(n) then
                if r.status~="playing" or n.clock-(n.lastBroadcast or -100)>=N.HEARTBEAT then
                    if not advert(n) then
                        for name in pairs(activePeers(n)) do control(n,name,{kind="beat",session=r.session},"beat") end
                    end
                end
            elseif n.clock-(n.lastAck or -100)>=N.HEARTBEAT then control(n,r.host,{kind="ping",session=r.session},"ping") end
        end
        if owner(n) then
            local changed=false
            for name,peer in pairs(n.peers) do
                local seat=seatFor(r,name)
                local online=not peer.left and member(n,name) and n.clock-peer.lastSeen<N.TIMEOUT
                if seat and r.members[seat].online~=online then r.members[seat].online=online; changed=true end
                if online then
                    local pending=peer.privPending
                    if pending then
                        local idle=idleFor(n,pending.frameId,pending.retryAt)
                        if idle and idle>=N.RETRY then
                            pending.retryAt=n.clock
                            pending.frameId=send(n,name,pending.packet,nil,pending.frameId)
                        end
                    end
                    if n.pubLast and (peer.pubAcked or 0)<n.pubLast.seq then
                        local idle=idleFor(n,peer.pubFrame,peer.pubRetryAt)
                        if idle and idle>=N.RETRY then resyncPublic(n,peer) end
                    end
                end
            end
            if changed then publish(app) end
            if r.status=="playing" and r.board then
                -- The room's board AI thinks in small per-frame slices (see
                -- BoardHardAI) and moves only once every guest is in sync.
                if not blocked(app) and synchronized(n) and r.board.mode=="ai" then
                    local ok,moved=pcall(M.BoardGames.update,r.board,dt)
                    if not ok then engineFault(app,moved); publish(app)
                    elseif moved then r.boardRev=r.boardRev+1; r.board.rev=r.boardRev; publish(app) end
                end
            elseif r.status=="playing" and not blocked(app) then
                -- The banner hold is a presentation timer: it must run even
                -- while acks lag. Counting it only when synchronized let busy
                -- links (e.g. a lossy link) freeze it, so guests whose banners
                -- had ended were rejected and retried until the link jammed.
                if r.hold>0 then r.hold=math.max(0,r.hold-dt)
                elseif r.game.status=="playing" and synchronized(n) then
                    r.elapsed=r.elapsed+dt
                    if r.elapsed>=.65 then
                        local g,seat,auto=r.game,nil,false
                        if g.phase=="response" then
                            for i=1,4 do if not r.members[i].name and #G.options(g,i)>0 then seat=i; break end end
                        elseif not r.members[g.turn].name then seat=g.turn
                        elseif g.seats[g.turn].riichi and g.drawnId and #G.options(g,g.turn)==0 then seat=g.turn; auto=true end
                        if seat then hostAIStep(app,g,seat,auto) end
                        r.elapsed=0
                    end
                end
            end
        else
            -- Mahjong/AI rooms pace on acks, so confirm quickly. A two-player
            -- board game only needs acks for retransmission: wait longer so
            -- one ack (or the player's next move) covers several updates.
            local board=n.pub and n.pub.board
            local delay=(board and board.mode=="net") and 2.5 or 0.6
            if n.ackDue and n.clock-n.ackDue>=delay then sendAck(n) end
            local idle
            if n.pendingReady then
                idle=idleFor(n,n.readyFrame,n.readyAt)
                if idle and idle>=4 then n.readyAt=n.clock; n.readyFrame=control(n,r.host,n.pendingReady,"ready") end
            end
            if n.clock-(n.lastHost or n.clock)>N.TIMEOUT and not r.disconnected then
                r.disconnected=true; n.message="방장 연결이 끊겼습니다. 재연결하거나 방에서 나가세요."; n.dirty=true
            end
            if n.pendingAction and not n.pendingAction.accepted then
                idle=idleFor(n,n.pendingAction.frameId,n.pendingAction.at)
                if idle and idle>=N.RETRY then
                    n.pendingAction.at=n.clock
                    n.pendingAction.frameId=send(n,r.host,n.pendingAction.packet,nil,n.pendingAction.frameId,CONTROL)
                end
            end
        end
        local hadBanner=app.announcement~=nil
        if banner(app,dt) then n.dirty=true end
        if not hadBanner and M.App.updateResultReveal(app,dt) then n.dirty=true end
    end
    local changed=n.dirty; n.dirty=false
    return changed,r~=nil
end
function N.isHost(app) return app.net and owner(app.net) end
