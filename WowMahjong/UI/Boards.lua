local _, M = ...
local B = M.BoardGames
local chess = {K="킹",Q="퀸",N="나이트",R="룩",B="비숍",P="폰"}
local janggi = {A="사",N="마",E="상",R="차",C="포"}
local rules = {
    chess={"내 말을 선택하면 이동할 칸이 표시됩니다.", "상대 킹을 체크메이트하면 승리합니다."},
    janggi={"내 기물을 선택한 뒤 표시된 곳으로 옮기세요.", "포는 포 이외의 기물 하나를 넘어갑니다.", "빅장은 한 수 쉬어 무승부로 받을 수 있습니다."},
    gomoku={"빈 교차점을 눌러 돌을 놓으세요.", "가로·세로·대각선으로 다섯 돌을 이으면 승리합니다.", "자유 오목으로 장목도 승리하며 금수는 없습니다."},
    go={"빈 교차점을 눌러 돌을 놓으세요.", "두 번 연속 쉬면 죽은 돌을 고른 뒤 계가합니다.", "돌과 집을 합산하며 백에게 덤 7.5점을 줍니다."},
}
local descriptions = {
    chess="8 × 8   /   클래식 체스", janggi="9 × 10   /   고정 차림",
    go="19 × 19   /   면적 계가", gomoku="15 × 15   /   자유 오목",
}
local clear = {0,0,0,0}
local cream,ink = {1,.94,.85,1},{.14,.12,.10,1}
-- Snap the outer square once, then derive every edge from the same two physical pixels.
-- originX/Y are screen pixels; draw receives offsets and sizes in cell-local UI units.
function B.drawOutline(cellSize,pixelsPerUnit,originX,originY,draw)
    local span = math.floor((cellSize-2)*pixelsPerUnit+.5)
    local inset = (cellSize*pixelsPerUnit-span)/2
    local x = (math.floor(originX+inset+.5)-originX)/pixelsPerUnit
    local y = (math.floor(originY+inset+.5)-originY)/pixelsPerUnit
    local size,thickness = span/pixelsPerUnit,2/pixelsPerUnit
    draw(1,x,y,size,thickness)
    draw(2,x,y+size-thickness,size,thickness)
    draw(3,x,y+thickness,thickness,size-2*thickness)
    draw(4,x+size-thickness,y+thickness,thickness,size-2*thickness)
end

local function pieceName(g,piece)
    local kind = piece:upper()
    if g.kind == "chess" then return chess[kind] end
    if g.kind == "janggi" then
        if kind == "K" then return piece == "K" and "초" or "한" end
        if kind == "P" then return piece == "P" and "졸" or "병" end
        return janggi[kind]
    end
end

-- Room boards: who plays each side (member name, or the room's AI).
local function sideName(app,g,side)
    local r = app.net and app.net.room
    for seat,s in pairs(r and r.boardSides or {}) do
        if s == side then
            local p = r.members[seat]
            local name = p and p.name and p.name:match("^([^-]+)") or "?"
            return seat == r.seat and (name.." (나)") or name
        end
    end
    return "AI · "..(B.difficultyNames[g.difficulty] or "일반")
end

function B.draw(app,C,rect,text,button)
    local g = app.board
    local spec = B.games[g.kind]
    local room = g.room and app.net and app.net.room
    local pending = room and app.net.pendingAction
    rect(24,104,1232,736,C.felt).skin = "table"
    local pitch = math.floor(620/math.max(g.h,g.w))
    local w,h = pitch*g.w,pitch*g.h
    local left,top = 404-w/2,472-h/2
    rect(left-7,top-7,w+14,h+14,C.screen,C.line,2)
    rect(left,top,w,h,clear,nil,0).skin = "board-"..g.kind
    local letters = B.columns(g)
    local flipped = g.playerSide == 2
    for x=1,g.w do
        local file = flipped and g.w+1-x or x
        text(letters:sub(file,file),left+(x-1)*pitch,top+h+10,pitch,14,C.muted,"center")
    end
    for y=1,g.h do
        text(tostring(flipped and y or g.h-y+1),left-41,top+(y-.5)*pitch-10,30,14,C.muted,"center")
    end
    local locked = g.result or g.resetting or g.promotion or (not g.scoring and g.mode == "ai" and g.turn ~= g.playerSide)
    if room then
        locked = g.result or pending or app.boardPromotion or not g.mySide or (not g.scoring and g.turn ~= g.mySide)
    end
    for at=1,g.w*g.h do
        local x,y = B.xy(g,at)
        if flipped then x,y = g.w+1-x,g.h+1-y end
        local piece = g.cells[at]
        local edge = at == g.selected and C.gold or (at == g.last and {.70,.25,.08,1} or nil)
        local target = g.targets and g.targets[at]
        local n = rect(left+(x-1)*pitch,top+(y-1)*pitch,pitch,pitch,clear,nil,0)
        n.action = not locked and ("board-cell:"..at) or nil
        if piece then
            if g.kind == "chess" or g.kind == "janggi" then
                local side = B.side(piece) == 1 and "w" or "b"
                n.skin = "piece-"..g.kind.."-"..side..piece:lower()
                n.tooltip = spec.sides[B.side(piece)].." · "..pieceName(g,piece)
            else
                n.skin = piece == "s" and "board-ivory" or "board-slate"
                if g.dead and g.dead[at] then
                    n.text,n.labelColor = "×",piece == "s" and ink or cream
                    n.size,n.align,n.valign = math.floor(pitch*.33),"center","middle"
                end
            end
        end
        if target then
            if piece then edge = C.green
            else
                local mark = pitch*.20
                rect(n.x+(pitch-mark)/2,n.y+(pitch-mark)/2,mark,mark,{.15,.30,.18,.85},nil,3)
            end
        end
        n.boardOutline = edge
    end

    rect(754,132,472,678,C.panel,C.line,8)
    local x = 782
    text(spec.name,x,156,206,38,C.text)
    local outcome = (not room or g.mySide) and B.outcome(g)
    if outcome then
        local label = outcome == "win" and "승리" or outcome == "loss" and "패배" or "무승부"
        local tint = outcome == "win" and C.gold or outcome == "loss" and {1,.62,.48,1} or C.muted
        text(label,x+210,156,202,38,tint,"right").role = "board-result"
    end
    text(descriptions[g.kind],x,221,410,18,C.muted)
    rect(x,269,412,1,C.line,nil,0)
    local status = g.result or (g.scoring and "계가") or (spec.sides[g.turn].." 차례")
    text(status,x,292,185,30,C.accent)
    if room then
        text(g.mySide and ("내 진영  "..spec.sides[g.mySide]) or "관전 중",x,344,184,17,C.text)
    else
        text((g.mode == "ai" and "내 진영  " or "아래쪽  ")..spec.sides[g.playerSide],x,344,184,17,C.text)
    end
    local logX = x+191
    rect(logX-10,283,1,145,C.line,nil,0)
    text("착수 기록",logX,288,100,18,C.text)
    local last = g.historyEnd or #g.history
    if #g.history > B.historyRows then
        local prev = button("이전","board-history-prev",logX+105,286,50,false,last>B.historyRows and not g.resetting)
        local nextPage = button("다음","board-history-next",logX+162,286,50,false,last<#g.history and not g.resetting)
        prev.h,prev.size,nextPage.h,nextPage.size = 26,14,26,14
    end
    if #g.history == 0 then text("첫 수를 기다리는 중",logX,327,222,15,C.muted) end
    local start = math.max(1,last-B.historyRows+1)
    for i=start,last do
        local move = g.history[i]
        local coords = move.to and B.coordinate(g,move.to) or "한 수 쉼"
        if move.from then coords = B.coordinate(g,move.from).." → "..coords end
        if move.promotion then coords = coords.."="..move.promotion end
        text(i..".  "..spec.sides[move.side].."   "..coords,logX,323+(i-start)*26,224,16,
            i==#g.history and C.accent or C.text).role="board-history-entry"
    end
    local detail = (room and app.boardNotice) or g.message
    if room and app.confirmResign then detail = "기권하려면 기권 버튼을 한 번 더 누르세요."
    elseif room and g.scoring then
        local agree = g.scoreAgree or {}
        local waiting = g.mySide and agree[g.mySide] and "상대의 확정을 기다리는 중"
            or (g.mySide and agree[3-g.mySide] and "상대가 확정했습니다. 표시를 확인하고 확정하세요.")
        detail = waiting or (g.mode == "ai" and "죽은 돌을 눌러 표시한 뒤 확정하세요." or "죽은 돌을 표시하고 양쪽이 확정하면 계가합니다.")
    elseif g.scoring then detail = "죽은 돌을 눌러 표시한 뒤 확정하세요."
    elseif g.promotion or (room and app.boardPromotion) then detail = "폰이 승급할 말을 선택하세요."
    elseif room and pending then detail = "수를 방장에게 전달하고 있습니다."
    elseif room and not detail and not g.result then
        if not g.mySide then detail = sideName(app,g,g.turn).." 차례 · 관전 중"
        elseif g.turn == g.mySide then detail = g.check and (g.kind == "chess" and "체크 · 내 차례" or "장군 · 내 차례") or "내 차례"
        else detail = sideName(app,g,g.turn):match("^AI") and "AI가 생각 중입니다." or "상대 차례를 기다리는 중" end
    elseif not detail and g.check then detail = g.kind == "chess" and "체크" or "장군"
    elseif not detail and g.bikjang then detail = "두 궁이 마주 봅니다."
    elseif not detail then detail = g.mode == "ai" and (g.turn == g.playerSide and "내 차례" or "AI가 생각 중입니다.") or "같은 화면에서 번갈아 두세요." end
    text(detail,x,444,416,17,C.text)
    text(g.moves.."수 진행",x,377,180,16,C.muted)
    if g.kind == "go" then
        text("잡은 돌   흑 "..g.captured[1].."  ·  백 "..g.captured[2],x,405,185,15,C.muted)
    end
    local function control(label,action,at,y,width,active,enabled)
        button(label,action,at,y,width,active,enabled).size = 17
    end
    if g.scoring then
        local canScore = not g.resetting and (not room or (g.mySide and not pending))
        control("계가 확정","board-score",x,480,192,true,canScore)
        control("대국 재개","board-resume",x+206,480,206,false,canScore)
    elseif room and app.boardPromotion then
        for i,kind in ipairs({"Q","R","B","N"}) do
            control(chess[kind],"board-promote:"..kind,x+(i-1)*104,480,96,false,true)
        end
    elseif g.promotion then
        for i,kind in ipairs({"Q","R","B","N"}) do
            control(chess[kind],"board-promote:"..kind,x+(i-1)*104,480,96,false,not g.resetting)
        end
    elseif g.kind == "go" or g.kind == "janggi" then
        control(g.bikjang and "빅장 수락" or "한 수 쉼","board-pass",x,480,192,false,not locked and not g.check)
    end
    rect(x,542,412,1,C.line,nil,0)
    if g.resetting then
        text(g.mode=="ai" and "새 대국 · 내 진영 선택" or "새 대국 · 아래쪽 진영 선택",x,551,415,22,C.text)
        for side=1,2 do
            local label = spec.sides[side]..(side==1 and " (선수)" or " (후수)")
            control(label,"board-side:"..side,x+(side-1)*206,588,192,g.resetSide==side)
        end
        if g.mode == "ai" then
            text("AI 난이도",x,636,410,18,C.text)
            for i,level in ipairs(B.difficultyOrder) do
                control(B.difficultyNames[level],"board-difficulty:"..level,x+(i-1)*140,666,132,g.resetDifficulty==level)
            end
        end
        text("시작하면 현재 대국과 착수 기록이 초기화됩니다.",x,716,415,16,C.muted)
        control("취소","board-reset-no",x,749,192,false)
        control("새 대국 시작","board-reset-yes",x+206,749,206,true)
    elseif room then
        for i,line in ipairs(rules[g.kind]) do text(line,x,562+(i-1)*27,422,16,C.muted) end
        text("파티 대국",x,650,412,18,C.text)
        for side=1,2 do
            text(spec.sides[side].."   "..sideName(app,g,side),x,680+(side-1)*26,412,16,
                side == g.turn and not g.result and C.accent or C.text).role = "board-player"
        end
        control(app.confirmResign and "기권 확인" or "기권","board-resign",x,749,192,app.confirmResign,
            g.mySide ~= nil and not g.result and not pending)
        control("방 메뉴","mp-menu",x+206,749,206,false)
    else
        for i,line in ipairs(rules[g.kind]) do text(line,x,562+(i-1)*27,422,16,C.muted) end
        text("대국 상대  ·  "..M.App.aiName(app,2,false,g),x,670,412,18,C.text)
        control("연습 AI · "..(B.difficultyNames[g.difficulty] or "일반"),"board-mode:ai",x,716,192,g.mode == "ai")
        text("파티원과 두려면 상단의 멀티에서 방을 만드세요.",x,770,412,15,C.muted)
    end
end
