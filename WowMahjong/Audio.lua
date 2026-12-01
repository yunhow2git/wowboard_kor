-- Presentation-only audio. Observe visible UI transitions, never game RNG/state.
local _,M=...
M.Audio={}
local S=M.Audio
S.files={otherCall="other-call.ogg",choice="call-choice.ogg",win="win.ogg",
    matchWin="board-win.ogg",boardLoss="special.ogg",boardDraw="points.ogg",
    yaku="yaku.ogg",special="special.ogg",discard="discard.ogg",total="yaku.ogg",points="yaku.ogg",riichi="riichi.ogg"}
local calls={chi=true,pon=true,minkan=true,ankan=true,kakan=true}
local function play(app,key)
    app.playSound("Media/Audio/"..S.files[key],key)
end
function S.sync(app,view)
    if not app.playSound or app.showCredits then return end
    if app.page=="board" then
        local board=app.board
        -- The pawn reaches its square before the promotion choice completes the move.
        local move=board.moves+(board.promotion and 1 or 0)
        -- A guest's room board is rebuilt from every update, so identify it by
        -- room and game instead of by table.
        local room=board.room and app.net and app.net.room
        local identity=room and ("room:"..tostring(room.session)..":"..tostring(room.epoch)) or board
        local sameBoard=app.audioBoard==identity
        local placed=sameBoard and move>app.audioBoardMove and (board.promotion or board.last)
        local outcome=sameBoard and not app.audioBoardResult and M.BoardGames.outcome(board)
        -- Spectators hear a neutral end cue rather than "win"/"loss" for side 1.
        if outcome and board.room and not board.mySide then outcome="draw" end
        app.audioBoard,app.audioBoardMove,app.audioBoardResult=identity,move,board.result
        if outcome then
            play(app,outcome=="win" and "matchWin" or outcome=="loss" and "boardLoss" or "boardDraw")
        elseif placed then play(app,"discard") end
        return
    end
    local room=app.net and app.net.room
    local scope=room and (tostring(room.session)..":"..tostring(room.epoch)) or "local"
    local state=app.audioState
    if not state or state.game~=app.game or state.scope~=scope then
        state={game=app.game,scope=scope,serial=0,choices={}}
        app.audioState=state
    end
    if app.page~="table" or app.paused or app.confirmNewGame then return end
    view=view or M.App.view(app)
    local discard=view.lastDiscard
    local discardKey=discard and (tostring(discard.seat)..":"..tostring(discard.tileId))
    local newDiscard=state.observed and discardKey and discardKey~=state.discardKey
    -- Establish a baseline on opening/joining; never replay the old river.
    state.observed=true; state.discardKey=discardKey
    local cue
    local ann=app.announcement
    if ann then
        local fresh=ann.serial and ann.serial>state.serial or (not ann.serial and state.banner~=ann)
        if fresh then
            state.banner=ann; state.serial=ann.serial or state.serial
            if ann.kind=="ron" or ann.kind=="tsumo" then cue="win"
            elseif ann.kind=="riichi" then cue="riichi"
            elseif calls[ann.kind] then
                for _,seat in ipairs(ann.seats or {}) do
                    -- Network banners already use the local player's perspective.
                    if seat~=1 then cue="otherCall"; break end
                end
            elseif ann.finished then cue="special" end
        end
    elseif view.status=="playing" then
        local available=false
        for _,option in ipairs(view.options or {}) do if calls[option.kind] then available=true; break end end
        if available then
            local pending=view.pending
            -- Revision changes when another player passes; this opportunity does not.
            local key=room and room.decision or (view.phase..":"..tostring(view.turn)..":"..
                tostring(pending and pending.tile.id or view.drawnId or 0)..":"..
                tostring(view.lastDiscard and view.lastDiscard.tileId or 0))
            if not state.choices[key] then state.choices[key]=true; cue="choice" end
        end
    elseif view.result and view.result.type=="win" and not app.resultTable and not app.resultDetails then
        local reveal=M.App.resultReveal(app,view.result)
        if state.reveal~=reveal then state.reveal=reveal; state.yakuCount=0; state.totalCount=0; state.pointsCount=0 end
        local count,totals,points=0,0,0
        for i in ipairs(view.result.winners) do
            local yaku,total,score=M.App.resultProgress(app,view.result,i)
            count=count+yaku; totals=totals+(total and 1 or 0); points=points+(score and 1 or 0)
        end
        -- One cue per visible update: don't burst overlapping sounds after a stalled frame.
        if points>state.pointsCount then cue="points"
        elseif totals>state.totalCount then cue="total"
        elseif count>state.yakuCount then cue="yaku" end
        state.yakuCount=math.max(state.yakuCount,count)
        state.totalCount=math.max(state.totalCount,totals)
        state.pointsCount=math.max(state.pointsCount,points)
    end
    local result=view.result
    if result and result.matchEnded and not ann and not app.resultTable and not state.matchEndPlayed then
        state.matchEndPlayed=true
        cue="matchWin"
    end
    -- A declaration/prompt/result cue replaces the discard cue in this update.
    -- Consume suppressed tiles above so redraws cannot play them late.
    if cue then play(app,cue)
    elseif newDiscard and not ann then
        -- lastDiscard identifies riichi even before its announcement is accepted.
        if discard.riichi then return end
        play(app,"discard")
    end
end
