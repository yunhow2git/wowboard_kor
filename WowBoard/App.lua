local _, M = ...
M.App = {displayName="WOWboard"}
local A=M.App
-- Use full character names; the scene fits them without abbreviating them.
A.aiNamePools={
    horde={
        "스랄","실바나스 윈드러너","볼진","가로쉬 헬스크림","케른 블러드후프",
        "바인 블러드후프","로르테마르 테론","리아드린","할두런 브라이트윙","롬매스",
        "아이트리그","바로크 사울팽","나즈그렐","드렉타르","렉사르",
        "로칸","그롬마쉬 헬스크림","듀로탄","드라카","오그림 둠해머",
        "가즈로","재스터 갤리윅스","레가르 어스퓨리","만크릭","아그라",
        "나타노스 블라이트콜러","릴리안 보스","탈란지","탈리스라","마일라 하이마운틴",
        "칼툰크","루잔","두오크나","고르넥","프랑",
        "시크리크","나르톡","흐라우그","하나주아","주리타 파게이즈",
        "르와그","크잔 손슬래시","노르즈쉬","갈가르","마이아",
        "젠샨","작업반장 타즈릴","카나가 어스콜러","켄자이","가르톡",
        "요리사 토르카","펄 스콘브라우","크룬","우아크","그룰 호크윈드",
        "족장 호크윈드","카우니 소프트브리즈","하루트 썬더혼","밀라 돈스트라이더","대모 호크윈드",
        "마르작 킨블레이드","예언자 그레이텅","용사 윈드페더","랑카 파샷","가트 미스트러너",
        "예언자 레이븐페더","안투르 팰로우","카가 와일드후프","요 샤프메인","아합 윗후프",
        "마우르 레인콜러","루울 이글탈론","마흐노트 러프운드","케나 호크스아이","여관주인 카우스",
        "잘만 투문","하큰 윈드토템","장의사 모르도","조슈아","벤야 말선드",
        "어둠의사제 사비스","수련사제 엘레스","이자벨라","케일라 스미스","맥시밀리언",
        "아키발드","다날 스턴","어둠 의사제 듀스텐","아라미스 해머핸드","죽음의경비병 살테인",
        "집행관 아렌","데이비드 트리아스","월터 메이슨","캘빈 몬테그","고르도",
        "보웬 브리스부아즈","죽음의경비병 바르솔로뮤","죽음의경비병 딜링거","엘리노어 섀클턴","연금술사 요한"
    },
    alliance={
        "안두인 린","바리안 린","제이나 프라우드무어","무라딘 브론즈비어드","마그니 브론즈비어드",
        "브란 브론즈비어드","모이라 타우릿산","티란데 위스퍼윈드","말퓨리온 스톰레이지","샨드리스 페더문",
        "마이에브 섀도송","겐 그레이메인","테스 그레이메인","벨렌","노분도",
        "겔빈 멕카토크","켈시 스틸스파크","알레리아 윈드러너","베리사 윈드러너","투랄리온",
        "카드가","다나스 트롤베인","쿠르드란 와일드해머","폴스타트 와일드해머","우서 라이트브링어",
        "티리온 폴드링","볼바르 폴드라곤","마티아스 쇼","레지널드 윈저","테일리아 폴드라곤",
        "하사관 윌렘","수사 다닐","레인 비셰어","치안대장 맥브라이드","이건 펠트스키너",
        "수사 팩스턴","고드릭 로스거","야노스 해머너클","드루실라 라 살르","켈덴 브레멘",
        "여사제 아네타","수사 사무엘","밀리 오스워스","요리크 케리던","수사 닐스",
        "팔크한 아이센스트라이더","대장장이 아르거스","코리나 스틸","앤드류 크라이튼","치안대장 더그한",
        "윌리엄 페슬","여관주인 팔레이","브로그 햄피스트","맥시밀리언 크로우","일사레인",
        "디라니아 실버샤인","멜리타 스태그헬름","케이나","알리시아","타린드렐라",
        "길스할란 윈드워커","마르단트 스트롱오크","아얀나 에버스트라이드","테나론 스톰그립","잔나 프라이트문",
        "샨다","포르타니우스","시랄 블레이드리프","아스리다스 베어맨틀","라우르나 모닝라이트",
        "알디아","탈론카이 스위프트루트","지나 피더보우","샬로몬","키라 윈드블레이드",
        "잔노크 브리즈송","여관주인 켈다미르","스텐 스타우트암","그룬델 하킨","스란 코르만",
        "알라마 그림","아들린 프라이드드리프트","그렐린 화이트비어드","탈린 킨아이","노리 프라이드드리프트",
        "두르난 퍼커터","토르가스 그림슨","브로모스 그럼너","마릭 너리빗","솔름 하르그린",
        "브란스토크 칼더","김리즈 섀도코그","대니 피즈위즐","라그나르 썬더브루","탄노크 프로스트해머",
        "산악경비대 돌프","막산 앤볼","마지스 스파크맨틀","아자르 스트롱해머","그리프 와일드하트"
    },
}
function A.aiName(app,seat,absoluteSeat,board)
    local theme=app.theme=="horde" and "horde" or "alliance"
    local room=app.net and app.net.room
    local identity=tostring(board and board.opponentSeed or (room and room.session) or app.aiNameSeed or app.seed or 1)
    local owner=board or app
    local key=theme..":"..identity
    owner.aiNameRosters=owner.aiNameRosters or {}
    if not owner.aiNameRosters[key] then
        -- Separate PRNG: cosmetic names must never consume game/wall randomness.
        local seed=1
        for i=1,#key do seed=(seed*31+key:byte(i))%2147483647 end
        if seed==0 then seed=1 end
        local names={}; for i,name in ipairs(A.aiNamePools[theme]) do names[i]=name end
        for i=#names,2,-1 do
            seed=seed*48271%2147483647
            local j=seed%i+1; names[i],names[j]=names[j],names[i]
        end
        owner.aiNameRosters[key]={names[1],names[2],names[3],names[4]}
    end
    if room and not absoluteSeat then seat=(seat+(room.seat or 1)-2)%4+1 end
    return owner.aiNameRosters[key][seat]
end
-- Presentation-only clock: settlement remains immediate and authoritative.
function A.resultReveal(app,result)
    result=result or (app.netView or app.game).result
    if not result or result.type~="win" then app.resultPresentation=nil; return nil end
    local revision=(app.netView or app.game).revision
    local state=app.resultPresentation
    if not state or state.game~=app.game or state.revision~=revision then
        state={game=app.game,revision=revision,elapsed=0,stages={},duration=1}
        for i,winner in ipairs(result.winners) do
            local last=state.duration+math.max(0,#winner.score.yaku-1)*.5
            state.stages[i]={start=state.duration,total=last+1,points=last+2}
            state.duration=last+3
        end
        app.resultPresentation=state
    end
    return state
end
function A.resultProgress(app,result,index)
    local state=A.resultReveal(app,result)
    local stage=state.stages[index]
    local t=state.elapsed+0.000001
    local count=t<stage.start and 0 or math.min(#result.winners[index].score.yaku,math.floor((t-stage.start)/.5)+1)
    return count,t>=stage.total,t>=stage.points
end
function A.updateResultReveal(app,dt)
    local state=A.resultReveal(app)
    if not state or app.announcement or app.confirmNewGame or app.paused or app.page~="table"
        or app.resultTable or app.resultDetails then return false end
    local previous=math.floor((state.elapsed+0.000001)*2)
    state.elapsed=math.min(state.duration,state.elapsed+dt)
    return math.floor((state.elapsed+0.000001)*2)~=previous
end
function A.announcementDuration(event)
    if event.kind=="ron" or event.kind=="tsumo" then return 2 end
    if event.kind=="riichi" then return 1.5 end
    return event.finished and 1.5 or 1
end
function A.view(app)
    return app.netView or M.Game.view(app.game,1)
end
function A.advice(app,id,declare)
    if app.netView then return M.Game.adviceFromView(app.netView,id,declare) end
    if id then return M.Game.discardAdvice(app.game,1,id,declare) end
    return M.Game.waitAdvice(app.game,1)
end
function A.new(seed)
    return {game=M.Game.new(seed),seed=seed,aiNameSeed=seed,page="table",selected=nil,elapsed=0,paused=false,theme="alliance",
        message="패를 선택한 뒤 한 번 더 누르면 버립니다.",riichiSelecting=false,choiceKind=nil,choicePage=1,resultIndex=1}
end
local function resetSelection(app)
    app.resultPresentation=nil
    app.selected=nil; app.elapsed=0; app.riichiSelecting=false; app.choiceKind=nil; app.choicePage=1; app.resultDetails=false; app.resultTable=false
end
local function clearAnnouncements(app)
    app.announcement=nil; app.announcementQueue=nil; app.announcementGame=nil
end
local function clearStaleAnnouncements(app)
    if app.announcementGame and app.announcementGame~=app.game then clearAnnouncements(app) end
end
local function collectAnnouncements(app,previousSerial)
    for _,event in ipairs(app.game.announcements or {}) do
        if event.serial>previousSerial then
            if event.finished then clearAnnouncements(app) end
            app.announcementGame=app.game
            app.announcementQueue=app.announcementQueue or {}
            local duration=A.announcementDuration(event)
            app.announcementQueue[#app.announcementQueue+1]={serial=event.serial,kind=event.kind,seats=event.seats,
                finished=event.finished,duration=duration,remaining=duration}
        end
    end
    if not app.announcement and app.announcementQueue then
        app.announcement=table.remove(app.announcementQueue,1)
    end
end
function A.action(app,action)
    if action=="mode-single" or action=="mp-open" then
        if app.confirmNewGame or (app.net and app.net.joining) then return end
        app.showCredits=false
        if action=="mp-open" then
            app.wantsSingle=nil
            M.Multiplayer.control(app,action)
        elseif app.net and app.net.room then
            app.wantsSingle=true
            app.page="multiplayer"
        elseif app.page=="multiplayer" then
            app.page=app.singlePage=="board" and app.board and "board" or "table"
        end
        return
    end
    if action=="credits" and not app.confirmNewGame then
        app.showCredits=not app.showCredits
        return
    end
    if app.showCredits then
        if action=="pause" then app.showCredits=false; return end
        local kind=action:match("^board%-open:(%a+)$")
        if action~="board-mahjong" and not M.BoardGames.games[kind] then return end
        if app.net and (app.net.room or app.net.joining) then
            if action=="board-mahjong" then app.showCredits=false end
            return
        end
        app.showCredits=false
    end
    if action=="theme-toggle" then
        app.theme=app.theme=="alliance" and "horde" or "alliance"
        if app.saveTheme then app.saveTheme(app.theme) end
        return
    end
    clearStaleAnnouncements(app)
    local roomBoard=app.net and app.net.room and app.board and app.board.room
    if roomBoard and app.page=="board" then
        -- Party board game: input becomes host commands (BoardNet.lua).
        if action:match("^board%-") then
            if not app.confirmNewGame and action~="board-mahjong" and not action:match("^board%-open:") then M.BoardGames.roomAction(app,action) end
            return
        end
        if action=="new" then M.BoardGames.roomAction(app,"board-reset"); return end
        if action=="pause" then return end
    end
    if action:match("^board%-") then
        if not app.confirmNewGame and not (app.net and (app.net.room or app.net.joining)) then
            M.BoardGames.action(app,action)
        end
        return
    end
    if app.page=="board" and action=="new" then M.BoardGames.action(app,"board-reset"); return end
    if app.page=="board" and action=="pause" then
        M.BoardGames.action(app,app.board.resetting and "board-reset-no" or "board-mahjong")
        return
    end
    if action:match("^mp%-") then
        if not app.confirmNewGame then M.Multiplayer.control(app,action) end
        return
    end
    local multiplayer=app.net and app.net.room
    if action=="new" then
        if multiplayer and not M.Multiplayer.isHost(app) then return end
        app.newMatchLength=(multiplayer and multiplayer.matchLength) or app.game.matchLength or "south"
        app.newAIDifficulty=(multiplayer and multiplayer.aiDifficulty) or app.game.aiDifficulty or "easy"
        app.confirmNewGame=true
        if multiplayer then M.Multiplayer.control(app,"modal-changed") end
        return
    end
    if action=="cancel-new" then
        app.confirmNewGame=nil
        if multiplayer then M.Multiplayer.control(app,"modal-changed") end
        return
    end
    if action=="confirm-new" then
        if not app.confirmNewGame then return end
        app.confirmNewGame=nil
        if multiplayer then M.Multiplayer.control(app,"confirm-new"); return end
        -- Continue the previous wall's RNG stream (see Game.new nextSeed).
        app.seed=app.game and app.game.nextSeed or app.seed+1
        app.game=M.Game.new(app.seed,{matchLength=app.newMatchLength,aiDifficulty=app.newAIDifficulty}); resetSelection(app)
        app.aiNameSeed=app.seed; app.aiNameRosters=nil
        clearAnnouncements(app)
        app.page="table"; app.paused=false; app.message="새 대국을 시작했습니다."; app.resultIndex=1; return
    end
    if app.confirmNewGame then
        local length=action:match("^match%-length:(.+)$")
        if length=="east" or length=="south" then app.newMatchLength=length end
        local difficulty=action:match("^ai%-difficulty:(.+)$")
        if difficulty=="easy" or difficulty=="hard" then app.newAIDifficulty=difficulty end
        return
    end
    if action=="gallery" then app.page="gallery"; return end
    if action=="table" then
        app.page=multiplayer and multiplayer.status=="lobby" and "multiplayer" or "table"
        if app.page=="table" and multiplayer and app.board and app.board.room then app.page="board"; return end
        if app.page=="table" and A.view(app).result then app.resultTable=true end
        return
    end
    if action=="pause" then
        if multiplayer then M.Multiplayer.control(app,action) else app.paused=not app.paused end
        return
    end
    if app.announcement then return end
    if action=="result-table" and A.view(app).result then app.resultTable=true; return end
    if action=="result-show" and A.view(app).result then app.resultTable=false; return end
    if action=="next" then
        if multiplayer then M.Multiplayer.control(app,action); return end
        local g=M.Game.nextHand(app.game)
        if g then app.game=g; app.seed=g.seed; resetSelection(app); clearAnnouncements(app); app.resultIndex=1; app.message="다음 국을 시작했습니다." end
        return
    end
    if action=="result-next" and app.game.result then
        app.resultIndex=app.resultIndex%math.max(1,#app.game.result.winners)+1; return
    end
    if action=="result-hands" and app.game.result then app.resultDetails=false; return end
    local winnerIndex=tonumber(action:match("^result%-detail:(%d+)$"))
    if winnerIndex and app.game.result and app.game.result.winners[winnerIndex] then
        app.resultIndex=winnerIndex; app.resultDetails=true; return
    end
    if app.page~="table" or app.paused or app.game.status~="playing" then return end
    if action=="cancel-choice" then resetSelection(app); return end
    if action=="choices-next" then app.choicePage=app.choicePage+1; return end
    local kind=action:match("^choose:(.+)$")
    if kind then app.choiceKind=kind; app.choicePage=1; return end
    local view=A.view(app)
    if action=="riichi" then
        for _,o in ipairs(view.options) do if o.kind=="riichi" then
            app.riichiSelecting=true; app.selected=nil; app.message="리치 후 버릴 패를 선택하세요."; return
        end end
        return
    end
    local command=action:match("^option:(.+)$")
    local id=tonumber(action:match("^tile:(%d+)$"))
    if id then
        local allowed=false; for _,v in ipairs(view.discardIds) do if v==id then allowed=true end end
        if app.riichiSelecting then
            allowed=false; for _,o in ipairs(view.options) do if o.kind=="riichi" and o.ids[1]==id then allowed=true end end
        end
        if not allowed then return end
        if app.selected~=id then app.selected=id; return end
        action="discard"
    end
    if action=="discard" and app.selected then
        command=(app.riichiSelecting and "riichi:" or "discard:")..app.selected
    end
    if command then
        if multiplayer then M.Multiplayer.command(app,command); return end
        local previousSerial=app.game.announcementSerial or 0
        local ok,err=M.Game.tryPerform(app.game,1,command)
        if ok then resetSelection(app); app.message=""; collectAnnouncements(app,previousSerial)
        else app.message=err end
    end
end
function A.update(app,dt,skipNetwork)
    if app.net and not skipNetwork then
        local changed,handled=M.Multiplayer.update(app,dt)
        if handled then return changed end
        if changed then return true end
    end
    clearStaleAnnouncements(app)
    if app.showCredits then return false end
    if app.page=="board" then return M.BoardGames.update(app.board,dt) end
    local g=app.game
    if app.confirmNewGame or app.paused or app.page~="table" then return false end
    if app.announcement then
        app.announcement.remaining=math.max(0,app.announcement.remaining-dt)
        if app.announcement.remaining>0.000001 then return false end
        app.announcement=table.remove(app.announcementQueue,1)
        app.elapsed=0
        if not app.announcement then clearAnnouncements(app) end
        return true
    end
    if g.status~="playing" then return A.updateResultReveal(app,dt) end
    local seat, autoDiscard
    if g.phase=="response" then
        -- Wait for meaningful human responses; a ron cancels lower-priority calls.
        for i=2,4 do if #M.Game.options(g,i)>0 then seat=i; break end end
    elseif g.turn~=1 then seat=g.turn
    elseif g.phase=="discard" and g.seats[1].riichi and g.drawnId then
        seat, autoDiscard=1, true
    end
    if not seat then app.elapsed=0; return false end
    app.elapsed=app.elapsed+dt
    if app.elapsed<.65 then return false end
    app.elapsed=0
    local action,aiError
    local view
    if autoDiscard then
        -- Never discard a winning draw or erase a legal concealed-kan choice.
        -- Response-phase ron remains subject to the existing human input wait.
        if #M.Game.options(g,1)>0 then return false end
        action="discard:"..g.drawnId
    else
        view=M.Game.view(g,seat)
        action,aiError=M.AI.safeAction(view)
    end
    local previousSerial=g.announcementSerial or 0
    local ok,err=M.Game.tryPerform(g,seat,action)
    if not ok and view then
        -- The policy's move was rejected: try the minimal legal move once.
        local fallback=M.AI.fallbackAction(view)
        if fallback and fallback~=action then ok,err=M.Game.tryPerform(g,seat,fallback) end
    end
    if not ok then
        -- Pause instead of raising a Lua error popup mid-hand.
        app.paused=true
        app.message="AI 처리 오류로 일시정지했습니다. 새 대국으로 다시 시작하세요. ("..tostring(err or aiError)..")"
        return true
    end
    if aiError then app.lastAIError=aiError end
    collectAnnouncements(app,previousSerial)
    if autoDiscard then resetSelection(app); app.message=""
    elseif g.status=="finished" then resetSelection(app) end
    return true
end
