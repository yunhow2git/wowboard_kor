local M = ...
local A,B = M.App,M.BoardGames
local count = 0
local function check(value,msg)
    count = count+1
    assert(value,msg)
end
local app = A.new(101)
local mahjong = app.game
local function press(action) A.action(app,action) end
local function click(index) press("board-cell:"..index) end
for _,kind in ipairs(B.order) do
    press("board-open:"..kind)
    local g = app.board
    local cells = 0
    local faces = 0
    for _,n in ipairs(M.Scene.build(app)) do
        if n.action and n.action:match("^board%-cell:") then
            cells = cells+1
            local at = tonumber(n.action:match(":(%d+)$"))
            local piece = g.cells[at]
            if piece and (kind=="chess" or kind=="janggi") then
                local side=B.side(piece)==1 and "w" or "b"
                check(n.skin=="piece-"..kind.."-"..side..piece:lower() and not n.text,"correct piece artwork")
                faces=faces+1
            end
        end
        check(n.x >= 0 and n.y >= 0 and n.x+n.w <= M.Scene.width and n.y+n.h <= M.Scene.height,"board bounds")
    end
    check(cells == g.w*g.h,"every square clickable")
    if kind=="chess" or kind=="janggi" then check(faces==32,"complete opening artwork") end
    if kind == "chess" then click(53); click(37)
    elseif kind == "janggi" then click(55); click(46)
    else click(41) end
    check(g.moves == 1 and g.turn == 2,"first move "..kind)
    local expected = ({chess="백   E2 → E4",janggi="초   A4 → A5",go="흑   C17",gomoku="흑   K13"})[kind]
    local function renderedMove(value)
        for _,n in ipairs(M.Scene.build(app)) do
            if n.role=="board-history-entry" and n.text==value then return true end
        end
    end
    check(renderedMove("1.  "..expected),"first move notation "..kind)
    press("credits")
    local labels,tabs={},{}
    for _,n in ipairs(M.Scene.build(app)) do
        if n.text then labels[#labels+1]=n.text end
        if n.action and (n.action=="board-mahjong" or n.action:match("^board%-open:")) then
            tabs[n.action]=n.enabled~=false
        else
            check(not n.action or n.action=="mode-single" or n.action=="mp-open" or n.action=="credits" or n.action=="close","credits covers game controls")
        end
    end
    local content=table.concat(labels," ")
    check(tabs["board-mahjong"] and not content:find("돌아가기",1,true) and not content:find("마작패 원본과 효과음",1,true),"credits navigation replaces return button and notice")
    for _,target in ipairs(B.order) do check(tabs["board-open:"..target],"credits tab "..target) end
    for _,value in ipairs({"Cburnett","BSD 3-Clause","Kadagaden","CC BY 4.0","FluffyStuff","SFXMint","Kenney",
        "CC0 1.0 Universal","Gary Linscott","Garbochess-JS","Petr Baudis","Michi","lunatikek","Gomoku","easyAI","Zulko","MIT",
        "영웅 · 신화 AI","GarboChess Lua","Chessforeva","DeltaChess","제작 : 윤하우","AI 슬롭 제작 전문"}) do
        check(content:find(value,1,true),"visible credit "..value)
    end
    for _,detail in ipairs({"원본 패 38종","패·기물 놓기:","Wikimedia Commons의 체스 SVG","chess-pieces의 백색 장기말 SVG"}) do
        check(not content:find(detail,1,true),"removed card detail "..detail)
    end
    check(not A.update(app,1),"local AI waits while viewing credits")
    press("board-mahjong")
    check(not app.showCredits and app.page=="table" and app.game==mahjong,"mahjong tab resumes table")
    press("credits")
    press("board-open:"..kind)
    check(not app.showCredits and app.board==g and g.moves==1,"credits returns to the same match")
    click(42)
    check(g.moves == 1,"cannot play for AI")
    check(A.update(app,.5) and g.moves == 2 and g.turn == 1,"AI reply "..kind)
    press("board-reset")
    press("board-side:2")
    click(40)
    check(g.moves == 2 and g.resetting,"reset waits for confirmation")
    press("board-reset-no")
    check(g.playerSide==1 and #g.history==2,"cancel preserves side and both moves")
    press("board-mahjong")
    check(app.page == "table" and app.game == mahjong,"original mahjong session")
    press("board-open:"..kind)
    check(app.board == g and g.moves == 2,"resume other board")
    press("board-mode:local"); press("board-reset"); press("board-side:2"); press("board-reset-yes")
    check(app.board ~= g and app.board.mode == "local" and app.board.moves == 0,"restart only selected game")
    g=app.board
    check(g.playerSide==2 and g.turn==1 and #g.history==0 and not A.update(app,1),"local side selection")
    press("board-mode:ai")
    click(41)
    check(not g.selected and g.moves==0 and A.update(app,.5),"AI opens for second-side player")
    check(g.turn==2 and #g.history==1 and g.history[1].side==1 and not A.update(app,.5),"AI yields second turn")
    if kind=="go" or kind=="gomoku" then
        click(1)
        check(g.history[2].side==2 and g.cells[1]=="s","second-side human places white")
        for _,n in ipairs(M.Scene.build(app)) do
            if n.action=="board-cell:1" or n.skin=="board-ivory" then
                check(n.skin=="board-ivory" and n.x>600 and n.y>680,"white at reversed corner")
            end
        end
    end
end

local function move(g,from,to)
    check(B.movePiece(g,from,to),"legal move "..from.." to "..to)
end
local g = B.new("chess")
move(g,54,46); move(g,13,29); move(g,55,39); move(g,4,40)
check(g.result == "흑 승리" and g.message == "체크메이트","Fool's mate")
g = B.new("chess")
g.cells = {[61]="K",[64]="R",[5]="k",[6]="r"}
check(not B.legalPiece(g,61,63),"cannot castle through an attacked square")
g.cells[6] = nil
move(g,61,63)
check(g.cells[62] == "R" and g.cells[63] == "K" and not g.castle.K,"move king and rook")
g = B.new("chess")
move(g,53,37); move(g,9,17); move(g,37,29); move(g,12,28); move(g,29,20)
check(g.cells[20] == "P" and not g.cells[28],"en passant removes the passed pawn")
g = B.new("chess")
g.cells = {[61]="K",[5]="k",[9]="P"}
move(g,9,1)
check(g.promotion == 1 and g.turn == 1,"promotion waits for selection")
B.promote(g,"N")
check(g.cells[1] == "N" and g.result == "무승부","underpromotion and material draw")
check(#g.history==1 and g.history[1].from==9 and g.history[1].to==1 and g.history[1].promotion=="N","one promotion record")
g = B.new("chess")
g.cells = {[61]="K",[5]="r",[1]="k",[53]="R"}
check(not B.legalPiece(g,53,54),"pinned piece cannot expose king")

g = B.new("janggi")
g.cells = {[77]="K",[14]="k",[64]="C",[46]="P",[28]="p"}
check(B.legalPiece(g,64,28),"cannon captures over one screen")
g.cells[46] = "C"
check(not B.legalPiece(g,64,28),"cannon cannot use cannon screen")
g.cells[46],g.cells[28] = "P","c"
check(not B.legalPiece(g,64,28),"cannon cannot capture cannon")
g.cells = {[77]="K",[14]="k",[59]="N",[50]="P"}
check(not B.legalPiece(g,59,42),"horse leg blocked")
g.cells[50] = nil
check(B.legalPiece(g,59,42),"horse leg clear")
g.cells[59],g.cells[42] = "E","P"
check(not B.legalPiece(g,59,34),"elephant second point blocked")
g.cells[42] = nil
check(B.legalPiece(g,59,34),"elephant route clear")
g.cells = {[77]="K",[14]="k",[4]="R"}
check(B.legalPiece(g,4,14+9+1) == false,"palace rook blocked at center")
g.cells[14],g.cells[13] = nil,"k"
check(B.legalPiece(g,4,24),"palace diagonal rook")
g = B.new("janggi")
B.rest(g); B.rest(g)
check(g.result == "무승부","mutual pass")
check(#g.history==2 and g.history[2].side==2 and not g.history[2].to,"janggi pass recorded")

g = B.new("go")
check(g.w==19 and g.h==19 and B.place(g,361) and not B.place(g,362),"19-line board bounds")
g = B.new("go")
-- Black captures at (3,2). Immediate recapture at (2,2) repeats the original board.
local function at(x,y) return B.index(g,x,y) end
g.cells = {[at(2,1)]="S",[at(1,2)]="S",[at(2,3)]="S",[at(2,2)]="s",
    [at(3,1)]="s",[at(4,2)]="s",[at(3,3)]="s"}
g.repeats = {[B.position(g)]=true}
check(B.place(g,at(3,2)) and not g.cells[at(2,2)] and g.captured[1] == 1,"go capture")
local key = B.position(g)
check(not B.place(g,at(2,2)) and B.position(g) == key and g.turn == 2,"ko rejects without mutation")
check(#g.history==1,"illegal recapture leaves history intact")
g = B.new("go")
g.cells = {[at(2,1)]="s",[at(1,2)]="s"}
check(not B.place(g,1) and not g.cells[1] and g.moves == 0,"suicide")
B.passGo(g); B.passGo(g)
B.markDead(g,2); B.markDead(g,2)
check(not g.dead[2],"dead marking reversible")
B.scoreGo(g)
check(g.result == "백 승리" and g.message:find("368.5",1,true),"area scoring and komi")
g = B.new("go")
g.cells = {[1]="S",[3]="s"}
B.passGo(g); B.passGo(g); B.markDead(g,3); B.scoreGo(g)
check(not g.cells[3] and g.result == "흑 승리","confirmed dead stones removed")
g = B.new("gomoku")
for _,i in ipairs({1,2,17,3,33,4,49,5,65}) do check(B.place(g,i),"alternating stones") end
check(g.result == "흑 승리" and not B.place(g,80),"gomoku diagonal win locks board")
app.board=g
press("board-history-prev")
check(g.historyEnd==5,"older moves accessible after game ends")
press("board-history-next")
check(not g.historyEnd,"return to latest moves")
local function finishHard(game)
    local initial,moves = B.position(game),game.moves
    for _=1,1500 do
        if B.update(game,.5) then
            check(game.moves==moves+1 and #game.history==game.moves,"hard commits exactly one move")
            return
        end
        assert(B.position(game)==initial and game.moves==moves,"pending AI must not change the live board")
    end
    error("hard AI did not finish: "..game.kind)
end

for _,kind in ipairs(B.order) do
    press("board-open:"..kind)
    press("board-mode:ai")
    press("board-reset"); press("board-side:2"); press("board-difficulty:hard")
    press("board-reset-yes")
    local game=app.board
    check(game.difficulty=="hard" and game.playerSide==2,"new hard game "..kind)
    finishHard(game)
    local position=B.position(game)
    press("credits")
    check(not A.update(app,1) and B.position(game)==position,"view credits during hard game "..kind)
    press("board-open:"..kind)
    press("board-reset"); press("board-difficulty:easy"); press("board-reset-no")
    check(game.difficulty=="hard" and game.moves==1,"cancel keeps active difficulty "..kind)
    press("board-reset"); press("board-difficulty:easy"); press("board-reset-yes")
    check(app.board.difficulty=="easy" and B.update(app.board,.5),"return to original easy AI "..kind)
    press("board-reset"); press("board-side:1"); press("board-difficulty:hard"); press("board-reset-yes")
    game=app.board
    if kind=="chess" then click(53); click(37)
    elseif kind=="janggi" then click(55); click(46)
    else click(41) end
    check(game.moves==1 and game.turn==2,"human opens hard game "..kind)
    B.update(game,.5)
    press("board-reset")
    check(not B.update(game,1),"search pauses for reset "..kind)
    press("board-reset-no")
    if game.moves==1 then finishHard(game) end
    check(game.turn==1 and #game.history==2,"hard reply is recorded once "..kind)
end
g=B.new("gomoku","ai",2,"hard")
g.cells={[1]="S",[2]="S",[3]="S",[4]="S",[16]="s",[17]="s",[18]="s",[19]="s"}
finishHard(g)
check(g.last==5 and g.result=="흑 승리","gomoku wins before blocking")
g=B.new("gomoku","ai",2,"hard")
g.cells={[1]="s",[2]="s",[3]="s",[4]="s",[34]="S"}
finishHard(g)
check(g.last==5,"gomoku blocks the only immediate win")
g=B.new("go","ai",2,"hard")
g.cells={[1]="s",[2]="S"}
B.passGo(g); g.playerSide=1
-- White can escape at A18 even though Black passed.
finishHard(g)
check(g.last==20 and not g.scoring,"go saves a corner stone in atari")
g=B.new("go","ai",2,"hard")
g.cells={[1]="S",[2]="s"}
finishHard(g)
check(g.last==20,"go extends from atari during play")
g=B.new("go","ai",2,"hard")
g.cells={[21]="s",[22]="s",[2]="S",[3]="S",[20]="S",[23]="S",[40]="S"}
finishHard(g)
check(g.last==41 and g.captured[1]==2,"go captures a two-stone chain")
g=B.new("go","ai",1,"hard")
B.passGo(g); finishHard(g)
check(g.scoring,"quiet second pass enters scoring")
g=B.new("chess","ai",2,"hard")
g.cells={[3]="K",[10]="Q",[1]="k"}
finishHard(g)
check(g.result=="백 승리","chess finds mate in one")
g=B.new("janggi","ai",2,"hard")
g.cells={[77]="K",[14]="k",[55]="R",[28]="r",[50]="P"}
finishHard(g)
check(g.last==28 and g.cells[28]=="R","janggi takes an undefended chariot")

for _,kind in ipairs(B.order) do
    press("board-open:"..kind); press("board-reset")
    local labels={}
    for _,node in ipairs(M.Scene.build(app)) do
        if node.action then labels[node.action]=node.text end
    end
    for level,name in pairs({easy="일반",hard="영웅",mythic="신화"}) do
        check(labels["board-difficulty:"..level]==name,"new match label "..name)
    end
    press("board-difficulty:mythic"); press("board-side:2"); press("board-reset-yes")
    g=app.board
    check(g.difficulty=="mythic" and g.playerSide==2,"mythic starts as selected")
    finishHard(g)
    press("board-reset"); press("board-difficulty:easy"); press("board-reset-no")
    check(g.moves==1 and g.turn==2 and g.difficulty=="mythic","cancel keeps mythic game")
end

g=B.new("chess","ai",2,"mythic")
g.cells={[19]="K",[11]="Q",[1]="k"}; g.castle={}
finishHard(g)
check(g.result=="백 승리","GarboChess plays Qb7 mate")
g=B.new("chess","ai",2,"mythic")
g.cells={[17]="K",[10]="P",[19]="k",[1]="r",[32]="r"}; g.castle={}; g.check=true
finishHard(g)
check(g.last==1 and g.history[1].promotion and not g.promotion,"only legal check evasion is a promotion")
g=B.new("janggi","ai",2,"mythic")
g.cells={[77]="K",[14]="k",[55]="R",[28]="r",[50]="P"}
finishHard(g)
check(g.last==28 and g.cells[28]=="R","mythic janggi captures the chariot")

local function ladder(breaker)
    local game=B.new("go","ai",2,"mythic")
    local function put(x,y,s) game.cells[B.index(game,x,y)]=s end
    put(4,4,"s"); put(3,4,"S"); put(4,5,"S"); put(3,3,"S")
    if breaker then put(6,2,"s") end
    finishHard(game)
    return game.last
end
check(ladder(false)==62 and ladder(true)~=62,"ladder and ladder breaker")
for _,attacker in ipairs({"S","s"}) do
    g=B.new("gomoku","ai",2,"mythic")
    for _,pt in ipairs({{7,8},{8,8},{9,8},{10,6},{10,9}}) do
        g.cells[B.index(g,pt[1],pt[2])]=attacker
    end
    g.cells[B.index(g,6,8)]=attacker=="S" and "s" or "S"
    finishHard(g)
    if attacker=="S" then check(g.last==115,"continuous four starts with J8")
    else
        local nextMove=B.mythicAI.gomoku(B.hardAI.position(g),function() end)
        check(g.last==115 or nextMove.to~=115,"defend continuous four")
    end
end
return count
