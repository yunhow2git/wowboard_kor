-- Visual fixtures use the real framed room protocol with three local clients.
local M,mode=...
local apps,queue={},{}
local names={'마작방장-아즈샤라','달빛기사-아즈샤라','초록용-아즈샤라'}
for i,name in ipairs(names) do
    local app=M.App.new(700+i); apps[i]=app
    M.Multiplayer.attach(app,{id=name,seed=function() return 700+i end,channel=function() return 'PARTY' end,
        member=function(target) for _,n in ipairs(names) do if target==n then return true end end return false end,
        send=function(target,body,channel)
            for j,other in ipairs(apps) do if j~=i and (channel=='PARTY' or target==names[j]) then
                queue[#queue+1]={app=other,sender=name,body=body,channel=channel}
            end end
            return true
        end})
end
local function pump(seconds)
    for _=1,math.ceil(seconds/.05) do
        for _,app in ipairs(apps) do M.App.update(app,.05) end
        local incoming=queue; queue={}
        for _,q in ipairs(incoming) do M.Wire.receive(q.app.net.wire,q.sender,q.body,q.channel) end
    end
end
if mode:match("^flow%-") then
    local start,guest,watch=unpack(apps)
    local function press(app,action)
        for _,node in ipairs(M.Scene.build(app)) do
            if node.action==action and node.enabled~=false then M.App.action(app,action); return end
        end
        error("unavailable control: "..action.." on "..app.page)
    end
    local stage=mode:sub(6)
    local game,capture=stage:match("^(%a+)%-(%a+)$")
    local kind=game or ({go="go",gomoku="gomoku",janggi="janggi"})[stage] or "chess"
    if game then
        assert((game=="mahjong" or M.BoardGames.games[game]) and (capture=="lobby" or capture=="play"))
        stage=capture
    end
    if kind~="mahjong" then press(start,"board-open:"..kind) end
    local original=start.board
    press(start,"credits"); press(start,"mp-open"); press(start,"mp-host")
    press(guest,"mp-open"); pump(5)
    assert(guest.net.rooms[names[1]].gameKind==kind,"selected game in room listing")
    if stage=="entry" then return guest end
    press(guest,"mp-join:"..names[1]); pump(10)
    press(watch,"mp-open"); pump(4); press(watch,"mp-join:"..names[1]); pump(15)
    press(guest,"mp-ready"); press(watch,"mp-ready"); pump(12)
    assert(start.net.room.members[2].ready and start.net.room.members[3].ready)
    assert(guest.page=="multiplayer" and guest.net.room.gameKind==kind)
    if stage=="lobby" then return guest end
    press(start,"mp-start"); pump(16)
    if kind=="mahjong" then
        local tile=assert(M.App.view(start).discardIds[1])
        M.App.action(start,"option:discard:"..tile); pump(10)
        local view=M.App.view(guest)
        assert(guest.page=="table" and view.lastDiscard and view.lastDiscard.tileId==tile)
        assert(view.seats[1].hand and not view.seats[2].hand)
        return guest
    end
    assert(start.board.mySide==1 and guest.board.mySide==2 and not watch.board.mySide)
    local sounds={}
    for i,app in ipairs(apps) do
        app.playSound=function(_,key) sounds[i]=key end
        M.Audio.sync(app)
    end
    local function move(player,from,to,number)
        if from then press(player,"board-cell:"..from) end
        press(player,"board-cell:"..to); pump(10)
        for _,app in ipairs(apps) do
            assert(not app.net.lastProtocolError)
            assert(app.board.moves==number and not app.net.pendingAction,"move "..number.." on "..kind)
            assert(M.Wire.encode(app.board.cells)==M.Wire.encode(start.board.cells))
            M.Audio.sync(app)
        end
    end
    if stage=="play" and (kind=="go" or kind=="gomoku") then
        local sequence=kind=="go" and {61,301,73,289,99,118,80} or {113,114,128,98,144,96,129}
        for i,cell in ipairs(sequence) do move(i%2==1 and start or guest,nil,cell,i) end
        return guest
    end
    if kind=="chess" then
        move(start,54,46,1); move(guest,13,29,2); move(start,55,39,3)
        if stage=="play" then return guest end
        move(guest,4,40,4)
        assert(sounds[1]=="boardLoss" and sounds[2]=="matchWin" and sounds[3]=="boardDraw")
    elseif kind=="gomoku" then
        for i=1,4 do move(start,nil,105+i,2*i-1); move(guest,nil,120+i,2*i) end
        move(start,nil,110,9)
    elseif kind=="go" then
        move(start,nil,180,1); move(guest,nil,181,2)
        press(start,"board-pass"); pump(8); press(guest,"board-pass"); pump(8)
        press(start,"board-score"); pump(8); assert(not start.board.result)
        press(guest,"board-score"); pump(12)
    else
        local from,to
        for i=1,start.board.w*start.board.h do
            if M.BoardGames.side(start.board.cells[i])==1 then
                to=next(M.BoardGames.targets(start.board,i)); if to then from=i; break end
            end
        end
        move(start,from,to,1)
        if stage=="play" then return guest end
        press(guest,"board-resign"); press(guest,"board-resign"); pump(10)
    end
    for _,app in ipairs(apps) do
        assert(app.board.result and app.board.result==start.board.result and app.board.winnerSide==start.board.winnerSide)
    end
    if stage=="result" then return guest end
    press(start,"mode-single"); assert(start.net.room)
    press(start,"mp-leave"); pump(10)
    assert(start.page=="board" and start.board==original and not guest.net.room and not watch.net.room)
    return start
end
M.App.action(apps[1],'mp-host'); pump(2)
for i=2,3 do M.App.action(apps[i],'mp-join:'..names[1]) end
pump(6)
for i=2,3 do M.App.action(apps[i],'mp-ready') end
pump(5)
if mode=='lobby' then return apps[1] end
M.App.action(apps[1],'mp-start'); pump(8)
-- A real host discard advances play and demonstrates guest-local orientation.
local tile=M.App.view(apps[1]).discardIds[1]
M.App.action(apps[1],'option:discard:'..tile); pump(5)
return apps[2]
