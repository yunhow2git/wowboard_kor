-- Shared scene description: the standalone preview and WoW draw the same layout.
local _, M = ...
M.Scene = { width = 1280, height = 860 }
M.Scene.fonts = {
    body = "Media/Fonts/Maplestory Bold.ttf",
}
local S, T = M.Scene, M.Tiles
local doraWidth = 28 * 1.3
local C = {
    background = { .12, .075, .055, 1 }, panel = { .16, .115, .09, 1 },
    felt = { .28, .065, .065, 1 }, inset = { .23, .16, .115, 1 },
    line = { .50, .34, .16, 1 }, gold = { .94, .71, .34, 1 },
    text = { .96, .89, .74, 1 }, muted = { .76, .66, .51, 1 },
    green = { .49, .79, .47, 1 },
    metal = { .66, .45, .21, 1 }, plate = { .19, .13, .095, 1 },
    screen = { .095, .07, .055, 1 }, cyan = { 1, .77, .36, 1 },
    dealer = { .92, .35, .27, 1 }, score = { .98, .90, .71, 1 },
    accent = { .96, .68, .26, 1 }, onAccent = { 1, .96, .85, 1 },
    buttonText = { .20, .105, .045, 1 },
    seatFace = { .25, .19, .13, 1 },
    announcementAccent = { 1, .40, .27, 1 },
    latestDiscard = { 1, .48, .03, 1 },
    matchingDiscard = { .56, .22, .88, 1 },
    winnerGold = { .83, .65, .20, 1 },
}
S.colors = C
local allianceColors={}
for key,value in pairs(C) do allianceColors[key]=value end
local blue={
    background={.045,.08,.14,1},panel={.06,.115,.20,1},inset={.09,.18,.30,1},
    felt={.065,.18,.36,1},plate={.08,.16,.26,1},screen={.035,.08,.15,1},
    text={.90,.95,1,1},muted={.63,.76,.88,1},score={.94,.97,1,1},
    cyan={.48,.77,1,1},accent={1,.79,.37,1},buttonText={.035,.09,.17,1},
    seatFace={.10,.20,.33,1},
    announcementAccent={.48,.77,1,1},
}
for key,value in pairs(blue) do allianceColors[key]=value end
function S.colorsFor(app) return app and app.theme=="alliance" and allianceColors or C end
local themedMaterials={frame=true,table=true,plate=true,well=true,
    button=true,["button-active"]=true,announcement=true}
-- Shared material choices; renderers cache textures and keep hit boxes intact.
function S.skinFor(node)
    local name=node.skin or (node.type=="button" and (node.active and "button-active" or "button"))
    return node.theme=="alliance" and themedMaterials[name] and ("alliance-"..name) or name
end
function S.tileDepth(node) return math.max(2,math.min(5,node.h*.07)) end
-- The window no longer widens in rooms (the 340px chat column was removed).
function S.viewportWidth(app) return S.width end
local winds = { "동", "남", "서", "북" }
local function aiDifficultyLabel(difficulty)
    return difficulty=="hard" and "AI (어려움)" or "AI (쉬움)"
end
local function shortName(name,limit)
    if not name then return "AI" end
    local chars={}
    for char in name:match("^[^-]+"):gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars+1]=char end
    if #chars>(limit or 6) then return table.concat(chars,"",1,limit or 6).."…" end
    return table.concat(chars)
end

local function scoreText(score)
    local sign = score < 0 and "-" or ""
    local digits = tostring(math.floor(math.abs(score)))
    return sign .. digits
end

-- Wrap at yaku boundaries so a name and its value always stay together.
function S.resultYakuLines(score,width,maxSize,maxLines,measure)
    width,maxSize,maxLines=width or 764,maxSize or 18,maxLines or 2
    local entries={}
    for _,yaku in ipairs(score.yaku) do
        entries[#entries+1]=yaku.name.." "..(yaku.yakuman and (yaku.yakuman.."배 역만") or (yaku.han.."판"))
    end
    local function units(value)
        local total=0
        for char in value:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
            total=total+(#char==1 and .65 or 1)
        end
        return total
    end
    for size=maxSize,10,-1 do
        local lines,current,groups,group={},"",{},{}
        for _,entry in ipairs(entries) do
            local candidate=current=="" and entry or (current.." · "..entry)
            local measured=measure and measure(candidate,size) or units(candidate)*size
            if current~="" and measured>width then
                lines[#lines+1]=current; groups[#groups+1]=group; current=entry; group={entry}
            else current=candidate; group[#group+1]=entry end
        end
        if current~="" then lines[#lines+1]=current; groups[#groups+1]=group end
        local fits=#lines<=2 and size<=(maxLines==3 and 18 or 15)
            or (#lines<=maxLines and size<=11)
        if #lines==1 or fits then return lines,size,groups end
    end
    return {table.concat(entries," · ")},10,{entries}
end

function S.discardTooltip(item, advice)
    local lines={T.label(item)}
    if not advice.legal then
        lines[#lines+1]=advice.reason
        return table.concat(lines,"\n")
    end
    local function labels(kinds)
        local out={}; for _,k in ipairs(kinds) do out[#out+1]=T.label({kind=k}) end
        return table.concat(out,", ")
    end
    if not advice.tenpai then
        return nil
    else
        lines[#lines+1]=(advice.afterDiscard==false and "현재 대기: " or "버린 뒤 대기: ")..labels(advice.waits)
        if advice.furiten then
            lines[#lines+1]="후리텐 · 론 불가 (쯔모는 역이 있으면 가능)"
        end
        if advice.noYaku then
            lines[#lines+1]="현재 역 없음 · 추가 역이 있어야 화료 가능합니다."
        elseif #advice.noRonYakuWaits>0 then
            lines[#lines+1]="론 역 없음: "..labels(advice.noRonYakuWaits)
            if #advice.ronWaits==0 and #advice.tsumoWaits>0 then
                lines[#lines+1]="쯔모는 가능 · 론에는 리치 등 추가 역이 필요합니다."
            end
        else
            lines[#lines+1]="대기패에 성립하는 역이 있습니다."
        end
    end
    return table.concat(lines,"\n")
end

-- Shared tooltip layout for the WoW adapter and the executable preview.
function S.waitTooltipScene(hovered)
    local advice=hovered and hovered.waitAdvice
    if not advice or not advice.tenpai then return nil end
    local columns=math.min(7,#advice.waits)
    local rows=math.ceil(#advice.waits/columns)
    local width, height=math.max(320,columns*60+32), 114+rows*92
    local x=math.max(12,math.min(hovered.x+hovered.w/2-width/2,S.width-width-12))
    local y=math.max(12,hovered.y-height-12)
    local light, muted, mint, warning={.96,.99,1,1},{.67,.78,.79,1},{.55,.92,.76,1},{1,.62,.48,1}
    local nodes={{type="rect",x=x,y=y,w=width,h=height,color={.06,.15,.18,.98},radius=10,role="wait-tooltip"}}
    local function text(value,dx,dy,w,size,color,align,role)
        nodes[#nodes+1]={type="text",text=value,x=x+dx,y=y+dy,w=w,h=size*1.55,
            size=size,color=color,align=align or "left",role=role}
    end
    text("대기패",18,13,100,21,light)
    text("남은 "..advice.totalRemaining.."장",120,15,width-138,19,mint,"right","wait-total")
    text((advice.afterDiscard and "이 패를 버리면" or "현재 손패").." · "..#advice.waits.."종 대기",
        18,40,width-36,13,muted)
    for i,kind in ipairs(advice.waits) do
        local row=math.floor((i-1)/columns)
        local rowCount=math.min(columns,#advice.waits-row*columns)
        local dx=(width-rowCount*60+20)/2+(i-1)%columns*60
        local dy=66+row*92
        local count=advice.remainingCounts[kind]
        nodes[#nodes+1]={type="tile",asset=T.asset({kind=kind}),x=x+dx,y=y+dy,
            w=40,h=40*4/3,faceWidth=40,faceHeight=40*4/3,rotation=0,
            dimmed=count==0,role="wait-tile",tileKind=kind}
        text(count.."장",dx-8,dy+56,56,18,count==0 and warning or mint,"center","wait-count")
    end
    local status, tint="화료 가능한 대기패",mint
    if advice.furiten then status,tint="후리텐 · 론 불가",warning
    elseif advice.noYaku then status,tint="역 없음 · 추가 역 필요",warning
    elseif #advice.ronWaits==0 and #advice.tsumoWaits>0 then status,tint="쯔모 가능 · 론은 역 필요",warning
    elseif #advice.noRonYakuWaits>0 then status,tint="일부 대기패는 론 역 없음",warning end
    text(status,18,62+rows*92,width-36,14,tint,nil,"wait-status")
    text("공개 정보 기준 · 상대 손패 포함",18,85+rows*92,width-36,12,muted)
    return nodes
end

-- Coordinates are local to the meld owner, with the bottom edge at y=0.
-- Keep physical IDs intact: the called five can differ from a red five.
function S.meldLayout(meld, owner, width, reveal)
    local entries, standing, called, added = {}, {}, nil, nil
    local addedId = meld.type == "kakan" and (meld.addedId or meld.tiles[#meld.tiles].id)
    for _,item in ipairs(meld.tiles) do
        if meld.type ~= "ankan" and item.id == meld.calledId then called = item
        elseif item.id == addedId then added = item
        else standing[#standing+1] = item end
    end
    T.sort(standing)
    local relative = meld.from and (meld.from-owner)%4
    local position = relative == 3 and 1 or (relative == 2 and 2 or #standing+1)
    if called then table.insert(standing,position,called) end
    local x, height = 0, width*4/3
    for i,item in ipairs(standing) do
        local sideways = item == called
        local w,h = sideways and height or width, sideways and width or height
        local hidden = meld.type == "ankan" and not reveal and (i == 1 or i == #standing)
        entries[#entries+1] = {item=item,x=x,y=-h,w=w,h=h,hidden=hidden,
            called=sideways,rotation=sideways and -math.pi/2 or 0}
        if sideways and added then
            entries[#entries+1] = {item=added,x=x,y=-2*width-2,w=w,h=width,
                added=true,rotation=-math.pi/2}
        end
        x=x+w+2
    end
    return entries, math.max(0,x-2)
end

function S.setHandHover(node, hovered)
    if not node.hoverY then return end
    node.y=hovered and node.hoverY or node.restY
end

-- Hover is presentation-only. Keep hand-selection matches when it ends, and
-- compare kinds so red fives match ordinary fives across all four rivers.
function S.setDiscardHover(nodes, hovered)
    local kind, changed
    for _, node in ipairs(nodes) do
        if node == hovered and node.role == "discard" and not node.suppressTooltip then
            kind = node.tileKind; break
        end
    end
    for _, node in ipairs(nodes) do
        if node.role == "discard" then
            local matching = not not (node.selectedMatch or
                (kind and node ~= hovered and node.tileKind == kind))
            if node.matchingDiscard ~= matching then changed = true end
            node.matchingDiscard = matching
        end
    end
    return changed
end

function S.hitTest(node, x, y)
    -- Keep the original bottom edge clickable after the tile rises.
    local bottom=(node.restY or node.y)+node.h
    return x>=node.x and x<=node.x+node.w and y>=node.y and y<=bottom
end

function S.build(app)
    local C=S.colorsFor(app)
    local nodes = {}
    local function add(node) nodes[#nodes + 1] = node; return node end
    local function rect(x, y, w, h, color, stroke, radius)
        return add({ type = "rect", x = x, y = y, w = w, h = h,
            color = color, stroke = stroke, radius = radius or 8 })
    end
    local function text(value, x, y, w, size, color, align)
        return add({ type = "text", text = value, x = x, y = y, w = w, h = size * 1.55,
            size = size, color = color or C.text, align = align or "left" })
    end
    local function nameText(value,x,y,w,size,color,align)
        local function measure(fontSize)
            if app.measureText then return app.measureText(value,fontSize) end
            local units=0
            for char in value:gmatch("[%z\1-\127\194-\244][\128-\191]*") do units=units+(#char==1 and .65 or 1) end
            return units*fontSize
        end
        local width=measure(size)
        while width>w-2 and size>1 do
            size=math.min(size-.25,size*(w-2)/width)
            width=measure(size)
        end
        local node=text(value,x,y,w,size,color,align)
        node.fullName=true
        return node
    end
    local function button(label, action, x, y, w, active, enabled)
        return add({ type = "button", text = label, action = action, x = x, y = y, w = w, h = 40,
            enabled = enabled ~= false, active = active, size = 14,
            color = active and C.accent or C.panel })
    end
    local function tile(item, x, y, w, action, selected, drawn, rotation)
        local h = w * 4 / 3
        local sideways = math.abs(math.sin(rotation or 0)) > .5
        return add({ type = "tile", asset = T.asset(item), text = item and T.label(item) or "뒷면",
            x = x, y = y, w = sideways and h or w, h = sideways and w or h, action = action,
            faceWidth = w, faceHeight = h, rotation = rotation or 0,
            selected = selected, drawn = drawn, enabled = action ~= nil })
    end
    local function drawMeld(meld, owner, index, x, y, width, angle, reveal)
        local entries, span = S.meldLayout(meld,owner,width,reveal)
        local cos,sin = math.cos(angle or 0),math.sin(angle or 0)
        for _,entry in ipairs(entries) do
            local cx,cy = entry.x+entry.w/2,entry.y+entry.h/2
            local rotation = (angle or 0)+entry.rotation
            local sideways = math.abs(math.sin(rotation))>.5
            local w,h = sideways and width*4/3 or width, sideways and width or width*4/3
            local shown = entry.item; if entry.hidden then shown=nil end
            local node = tile(shown,x+cx*cos-cy*sin-w/2,y+cx*sin+cy*cos-h/2,width,nil,nil,nil,rotation)
            node.role,node.seat,node.meldIndex = "meld",owner,index
            node.tileId,node.called,node.added = entry.item.id,entry.called,entry.added
        end
        return span
    end
    local function finish()
        if app.confirmNewGame then
            for _,node in ipairs(nodes) do
                if node.action then node.enabled=false end
                node.tooltip=nil; node.waitAdvice=nil; node.hoverY=nil; node.suppressTooltip=true
            end
            rect(0,0,S.viewportWidth(app),S.height,{.03,.10,.12,.38},nil,0)
            rect(360,295,560,355,C.panel,C.line,12).role="new-game-confirmation"
            text("새 대국을 진행하시겠습니까?",390,322,500,26,C.text,"center").role="new-game-question"
            button("동풍전 · 동 4국","match-length:east",420,380,200,app.newMatchLength=="east").size=22
            button("반장전 · 남 4국","match-length:south",660,380,200,app.newMatchLength~="east").size=22
            text("AI 난이도",390,443,500,18,C.muted,"center")
            button("쉬움","ai-difficulty:easy",420,477,200,app.newAIDifficulty~="hard").size=22
            button("어려움","ai-difficulty:hard",660,477,200,app.newAIDifficulty=="hard").size=22
            text(app.newAIDifficulty=="hard" and "유효패·타점·상대 리치를 고려합니다." or "패 완성 위주로 진행하는 연습 상대입니다.",390,529,500,17,C.muted,"center")
            local cancel=button("취소","cancel-new",480,578,144,false)
            local confirm=button("확인","confirm-new",656,578,144,true)
            cancel.size,cancel.h,confirm.size,confirm.h=22,44,22,44
        end
        local close=button("X","close",S.viewportWidth(app)-54,18,36,false)
        close.h,close.size,close.role=36,24,"window-close"
        for _,node in ipairs(nodes) do node.theme=app.theme end
        return nodes
    end
    rect(0, 0, S.width, S.height, C.background, nil, 0).skin="frame"
    text(M.App.displayName, 30, 20, 250, 29, C.text)
    local inPartyGame = app.net and (app.net.room or app.net.joining)
    local multiPage = inPartyGame or app.page=="multiplayer"
    button("싱글","mode-single",205,30,70,not multiPage and not app.showCredits,not (app.net and app.net.joining)).size=18
    button("멀티","mp-open",282,30,70,multiPage and not app.showCredits).size=18
    if not inPartyGame then
        button("마작","board-mahjong",368,30,74,not app.showCredits and app.page=="table").size=18
        for i,kind in ipairs(M.BoardGames.order) do
            button(M.BoardGames.games[kind].name,"board-open:"..kind,368+i*85,30,74,
                not app.showCredits and app.page=="board" and app.board.kind==kind).size=18
        end
    end
    button("크레딧","credits",805,30,72,app.showCredits).size=18
    if app.showCredits then
        rect(24,104,1232,736,C.panel,C.line,12)
        text("크레딧",76,120,650,34,C.accent)
        local function credit(x,y,title,author,license,skin)
            rect(x,y,552,110,C.inset,C.line,8)
            text(title,x+24,y+9,skin and 416 or 504,22,C.text)
            text(author,x+24,y+44,500,18,C.text)
            text("라이선스   "..license,x+24,y+74,500,16,C.accent)
            if skin then rect(x+464,y+12,64,64,{1,1,1,1}).skin=skin end
        end
        credit(76,175,"마작패 원화","FluffyStuff · riichi-mahjong-tiles","CC0 1.0 Universal")
        credit(652,175,"효과음","SFXMint 공개 음원 4종 · Kenney","CC0 1.0 Universal")
        credit(76,298,"체스 기물","Colin M. L. Burnett (Cburnett)","BSD 3-Clause",
            "piece-chess-wn")
        credit(652,298,"장기 기물 · 백색 세트","Kadagaden","CC BY 4.0",
            "piece-janggi-wk")
        text("영웅 · 신화 AI",76,425,600,24,C.accent)
        credit(76,470,"체스 · Garbochess-JS / GarboChess Lua","Gary Linscott · Chessforeva · DeltaChess","BSD 3-Clause")
        credit(652,470,"바둑 · Michi","Petr Baudis","MIT")
        credit(76,593,"오목 · Gomoku","lunatikek","MIT")
        credit(652,593,"장기 · easyAI Negamax","Zulko","MIT")
        rect(76,718,1128,100,C.inset,C.line,8)
        rect(100,728,80,80,{1,1,1,1}).skin="creator-mark"
        text("제작 : 윤하우",206,727,900,25,C.text)
        text("AI 슬롭 제작 전문",206,774,900,18,C.muted)
        return finish()
    end
    local theme=button(app.theme=="alliance" and "테마: 얼라이언스" or "테마: 호드",
        "theme-toggle",S.width-394,30,180,false)
    theme.size,theme.role=18,"theme-toggle"

    if app.page=="board" then
        if app.board.room then
            -- Party board: only the host can end the game and return to the lobby.
            local lobby=button("대기실로","board-reset",S.width-202,30,128,false,M.Multiplayer.isHost(app))
            lobby.size=20
        else button("새 대국","board-reset",1078,30,128,false,not app.board.resetting).size=20 end
        M.BoardGames.draw(app,C,rect,text,button)
        return finish()
    end

    if app.page == "gallery" then
        rect(24, 104, 1232, 716, C.panel)
        text("작은 패, 선명한 문양", 50, 123, 600, 24)
        text("기본 34종 + 적도라 3종 + 뒷면 · FluffyStuff / CC0", 50, 162, 900, 14, C.muted)
        local items = {}
        for kind = 1, 34 do items[#items + 1] = { kind = kind } end
        for _, kind in ipairs({ 5, 14, 23 }) do items[#items + 1] = { kind = kind, red = true } end
        items[#items + 1] = false
        for i = 1, 38 do
            local item = items[i]
            local x, y = 60 + (i - 1) % 10 * 119, 212 + math.floor((i - 1) / 10) * 140
            tile(item or nil, x + 15, y, 58)
            text(item and T.label(item) or "뒷면", x - 6, y + 85, 103, 12, C.muted, "center")
        end
        text("문양은 공개 에셋, 패의 표면·테두리·강조 효과는 공통 UI에서 표시합니다.", 50, 786, 1120, 13, C.muted)
        return finish()
    end

    if app.page=="multiplayer" then
        rect(24,104,1232,752,C.panel,nil,16)
        text("멀티플레이",60,132,800,32,C.accent)
        local net,room=app.net,app.net and app.net.room
        text(app.wantsSingle and (M.Multiplayer.isHost(app) and "싱글로 돌아가려면 방 닫기를 누르세요. 모든 참가자가 방에서 나가게 됩니다." or "싱글로 돌아가려면 나가기를 누르세요.") or net and (net.transportError or net.message) or "멀티플레이는 와우에서 사용할 수 있습니다.",60,184,1120,20,C.muted)
        if room then
            local isHost=M.Multiplayer.isHost(app)
            local B=M.BoardGames
            local kind=room.gameKind or "mahjong"
            local boardSpec=B.games[kind]
            local lobby=room.status=="lobby"
            text("방장 · "..room.host,60,229,470,22,C.text)
            -- Game selector (host, lobby only).
            local games={"mahjong"}; for _,k in ipairs(B.order) do games[#games+1]=k end
            for i,k in ipairs(games) do
                local label=k=="mahjong" and "마작" or B.games[k].name
                button(label,"mp-game:"..k,560+(i-1)*130,222,120,kind==k,isHost and lobby).size=20
            end
            -- Board games: host side, lowest guest seat is the opponent, others watch.
            local sides=boardSpec and (room.boardSides and room.status=="playing" and room.boardSides or M.Multiplayer.boardSeats(room))
            for seat=1,4 do
                local p=room.members[seat]
                if p then
                    local y=281+(seat-1)*80
                    rect(60,y,1148,68,C.inset,nil,8)
                    local label
                    if boardSpec then
                        local side=sides[seat]
                        local role=side and boardSpec.sides[side] or "관전"
                        label=p.name and (role.." · "..p.name) or (seat==2 and (boardSpec.sides[3-(room.boardSide or 1)].." · AI 대기") or "빈자리")
                    else label=p.name and (winds[seat].." · "..p.name) or M.App.aiName(app,seat,true) end
                    text(label,80,y+15,800,22,C.text)
                    local empty=boardSpec and (seat==2 and not M.Multiplayer.boardOpponent(room) and "상대 없음 · AI" or "빈자리") or "빈자리 · AI"
                    text(not p.name and empty or (not p.online and "연결 끊김" or (p.ready and "준비 완료" or "준비 중")),840,y+19,200,18,p.online and C.green or C.dealer,"right")
                    if isHost and seat~=1 and p.name and not p.online then button("AI 전환","mp-ai:"..seat,1050,y+14,140,false).size=20 end
                end
            end
            if boardSpec then
                text("방장 진영",60,622,160,22,C.text)
                for side=1,2 do
                    button(boardSpec.sides[side]..(side==1 and " · 선수" or " · 후수"),"mp-side:"..side,225+(side-1)*245,615,225,(room.boardSide or 1)==side,isHost and lobby).size=22
                end
                text("AI 난이도",60,675,160,22,C.text)
                for i,level in ipairs(B.difficultyOrder) do
                    button(B.difficultyNames[level],"mp-board-difficulty:"..level,225+(i-1)*165,668,150,(room.boardDifficulty or "easy")==level,isHost and lobby).size=22
                end
                text(room.disconnected and "방장 응답 없음 · 재연결을 시도하세요." or "가장 앞자리 참가자가 상대가 되고, 상대가 없으면 AI가 둡니다. 나머지는 관전합니다.",60,725,1130,18,room.disconnected and C.dealer or C.muted)
            else
                text("대국 방식",60,622,160,22,C.text)
                button("동풍전 · 동 4국","mp-length:east",225,615,225,room.matchLength=="east",isHost and lobby).size=22
                button("반장전 · 남 4국","mp-length:south",470,615,225,room.matchLength~="east",isHost and lobby).size=22
                text("AI 난이도",60,675,160,22,C.text)
                button("쉬움","mp-difficulty:easy",225,668,225,room.aiDifficulty~="hard",isHost and lobby).size=22
                button("어려움","mp-difficulty:hard",470,668,225,room.aiDifficulty=="hard",isHost and lobby).size=22
                text(room.disconnected and "방장 응답 없음 · 재연결을 시도하세요." or "빈자리 AI 전체에 적용합니다. 설정 변경 후 다시 준비해주세요.",60,725,1130,18,room.disconnected and C.dealer or C.muted)
            end
            button(isHost and "방 닫기" or "나가기","mp-leave",60,775,160,false).size=22
            if isHost and room.status=="lobby" then button("대국 시작","mp-start",1000,775,208,true).size=22
            elseif not isHost and room.status=="lobby" and room.members[room.seat] then
                button(room.members[room.seat].ready and "준비 취소" or "준비","mp-ready",1000,775,208,true).size=22
            elseif room.status=="lobby" then text("좌석 정보 수신 중",946,779,260,20,C.muted,"right")
            else button("테이블로","table",1000,775,208,true).size=22 end
            if not isHost then button("재연결","mp-sync",810,775,170,false).size=22 end
        else
            text("1. 함께 플레이할 사람과 파티를 구성하세요.",60,255,1100,23,C.text)
            text("2. 한 사람이 방을 만들고, 나머지는 방 찾기에서 참가하세요.",60,297,1100,23,C.text)
            text("3. 방장이 마작·체스·바둑·오목·장기 중에서 고르고, 모두 준비하면 시작합니다. 최대 4명 (보드게임은 2명 대국 + 관전).",60,339,1150,23,C.text)
            button("방 만들기","mp-host",60,407,190,true,net~=nil and not net.joining).size=22
            button("방 찾기","mp-find",268,407,190,false,net~=nil).size=22
            local rooms={}; for _,entry in pairs(net and net.rooms or {}) do rooms[#rooms+1]=entry end
            table.sort(rooms,function(a,b) return a.host<b.host end)
            for i=1,math.min(4,#rooms) do
                local entry=rooms[i]; local y=475+(i-1)*76
                rect(60,y,1148,66,C.inset,nil,8)
                local game=entry.gameKind and (entry.gameKind=="mahjong" and "마작" or (M.BoardGames.games[entry.gameKind] and M.BoardGames.games[entry.gameKind].name)) or nil
                text(entry.host.." · "..(game and (game.." · ") or "")..(entry.state=="lobby" and "모집 중" or "진행 중 · 재접속 가능"),80,y+17,910,21,C.text)
                button("참가","mp-join:"..entry.host,1050,y+13,140,true,not net.joining).size=21
            end
        end
        return finish()
    end
    local view = M.App.view(app)
    local announcement=app.announcementGame==app.game and app.announcement or nil
    local canManage=not (app.net and app.net.room) or M.Multiplayer.isHost(app)
    button("새 대국", "new", S.width-202, 30, 128, false,canManage).size=20
    if view.result and not announcement and not app.resultTable then
        local result=view.result
        local winner=result.winners[(app.resultIndex-1)%math.max(1,#result.winners)+1]
        local function seatName(seat)
            if seat~=view.viewer and not view.seats[seat].name then return M.App.aiName(app,seat) end
            return (seat == 1 and "나" or shortName(view.seats[seat].name,5)) .. " · " .. winds[view.seats[seat].wind]
        end
        rect(24, 104, 1232, 752, C.panel, nil, 16)
        text(winds[view.roundWind] .. " " .. view.handNumber .. "국 · " .. result.honba .. "본장", 60, 124, 730, 24, C.muted)
        if winner and app.resultDetails then
            local sc=winner.score
            text(seatName(winner.seat) .. (winner.tsumo and " · 쯔모 화료" or " · 론 화료"), 60, 166, 730, 34, C.accent)
            local h={}; for i,t in ipairs(winner.hand) do h[i]=t end
            local winning
            for i=#h,1,-1 do if h[i].id==winner.winTile.id then winning=table.remove(h,i); break end end
            M.Tiles.sort(h); h[#h+1]=winning
            for i,t in ipairs(h) do tile(t,64+(i-1)*44+(i==#h and 24 or 0),234,40,nil,nil,i==#h) end
            local mx=64
            for i=#winner.melds,1,-1 do
                mx=mx+drawMeld(winner.melds[i],winner.seat,i,mx,343,29,0,true)+16
            end
            text("성립한 역", 64, 350, 710, 24, C.text)
            local yakuPitch=math.min(36,210/math.max(1,math.ceil(#sc.yaku/2)))
            local yakuSize=math.min(22,math.floor(yakuPitch/1.55))
            for i,y in ipairs(sc.yaku) do
                local x=64+(i-1)%2*358; local yPos=396+math.floor((i-1)/2)*yakuPitch
                text(y.name,x,yPos,250,yakuSize,C.text)
                text(y.yakuman and (y.yakuman.." 역만") or (y.han.." 판"),x+254,yPos,80,yakuSize,C.cyan,"right")
            end
            -- Put both indicator racks in one row to reserve space for larger
            -- scoring text and a full fu breakdown, including four-kan hands.
            text("도라 표시패", 800, 204, 204, 20, C.muted)
            for i,t in ipairs(result.indicators) do tile(t,800+(i-1)*(doraWidth+4),240,doraWidth) end
            if #winner.uraIndicators>0 then
                text("우라 표시패", 1014, 204, 204, 20, C.muted)
                for i,t in ipairs(winner.uraIndicators) do tile(t,1014+(i-1)*(doraWidth+4),240,doraWidth) end
            end
            local summary=sc.yakuman>0 and sc.limit or (sc.han.."판 "..sc.fu.."부"..(sc.limit and (" · "..sc.limit) or ""))
            text(summary, 800, 310, 420, 30, C.cyan)
            text(scoreText(winner.payment) .. "점", 800, 357, 420, 40, C.accent)
            local awardedSticks = result.winners[1].seat == winner.seat and result.riichiSticks or 0
            text("본장 포함 · 공탁 " .. awardedSticks .. "개 별도",800,421,420,22,C.muted)
            local fuColumns=#sc.fuDetails>5 and 2 or 1
            for i,f in ipairs(sc.fuDetails) do
                local column=(i-1)%fuColumns
                local x,y=800+column*214,469+math.floor((i-1)/fuColumns)*30
                local width=fuColumns==2 and 200 or 414
                text(f.name,x,y,width-52,19,C.text)
                text(f.fu.."부",x+width-52,y,52,19,C.cyan,"right")
            end
            local paymentNote=result.from and (seatName(result.from).." 방총") or "다른 세 명이 점수를 지불합니다."
            if sc.yakuman>0 and winner.liability and next(winner.liability) then
                paymentNote=(result.from and (seatName(result.from).." 방총 · ") or "").."책임지불 적용 · 아래 점수 증감에 반영"
            end
            text(paymentNote,64,611,750,20,C.muted)
        else
            local title=result.type=="win" and (#result.winners>1 and "복수 론 · 화료 패 공개" or "화료 · 패 공개") or ("유국 · "..result.reason)
            text(title,60,166,1100,34,C.accent)
            local description
            if not winner and result.reason=="패산 소진" then
                local paid=0; for _,delta in ipairs(result.deltas) do if delta>0 then paid=paid+delta end end
                description="텐파이 패와 대기패 공개 · 노텐 손패는 비공개 · "..
                    (paid>0 and ("노텐 벌부 합계 "..scoreText(paid).."점") or "노텐 벌부 없음")
            elseif not winner then
                description="도중 유국 · 노텐 벌부 없음 · 선언 확인 대상의 패를 표시합니다."
            end
            if description then text(description,64,227,1140,20,C.muted) end
            local revealedCount=0
            local revealSeats={1,2,3,4}
            if winner then
                revealSeats={}
                for _,w in ipairs(result.winners) do revealSeats[#revealSeats+1]=w.seat end
            end
            for _,seat in ipairs(revealSeats) do
                local revealed=result.revealedHands and result.revealedHands[seat]
                if revealed then
                local y=(winner and 224 or 266)+revealedCount*(winner and 140 or 88)
                local tileWidth=winner and 39 or 30
                local baseline=winner and 82 or 64
                local handSpan=#revealed.hand*(tileWidth+2)+(revealed.winTile and 18 or 0)-2
                if #revealed.melds>0 then
                    handSpan=handSpan+14
                    for i,meld in ipairs(revealed.melds) do
                        local _,span=S.meldLayout(meld,seat,tileWidth,true)
                        handSpan=handSpan+span+(i>1 and 8 or 0)
                    end
                end
                -- Four quads need extra room; keep their tiles out of the total column.
                local handLeft=winner and math.min(244,956-handSpan) or 244
                revealedCount=revealedCount+1
                local row=rect(64,y,1140,winner and 138 or 84,C.inset,nil,8)
                row.role,row.seat="result-row",seat
                nameText(seatName(seat),80,y+8,handLeft-92,handLeft<244 and 12 or 18,C.text)
                text(revealed.reason,80,y+37,handLeft-92,13,C.cyan)
                local hand,winning={},nil
                    for _,t in ipairs(revealed.hand) do
                        if revealed.winTile and t.id==revealed.winTile.id then winning=t else hand[#hand+1]=t end
                    end
                    T.sort(hand)
                local x=handLeft
                for i=1,#hand do
                    local node=tile(hand[i],x,y+baseline-tileWidth*4/3,tileWidth)
                    node.role,node.seat="result-hand",seat
                    node.tileId=hand[i] and hand[i].id or nil
                    x=x+tileWidth+2
                end
                if winning then
                    x=x+18
                    local node=tile(winning,x,y+baseline-tileWidth*4/3,tileWidth,nil,nil,true)
                    node.role,node.seat,node.tileId="result-winning-tile",seat,winning.id
                    x=x+tileWidth+2
                end
                local melds=revealed.melds
                local handRight=x-2
                x=x+12
                for i=#melds,1,-1 do
                    handRight=x+drawMeld(melds[i],seat,i,x,y+baseline,tileWidth,0,true)
                    x=handRight+8
                end
                if revealed.waits and #revealed.waits>0 then
                    local labels={}; for _,k in ipairs(revealed.waits) do labels[#labels+1]=T.label({kind=k}) end
                    text("대기: "..table.concat(labels,", "),244,y+65,940,12,C.cyan)
                end
                if revealed.winnerIndex then
                    local w=result.winners[revealed.winnerIndex]
                    local visible,showTotal,showPoints=M.App.resultProgress(app,result,revealed.winnerIndex)
                    local yakuWidth=handRight-handLeft
                    local measure=app.measureText and function(value,size)
                        return app.measureText(value,size*1.3)/1.3
                    end
                    local lines,size,groups=S.resultYakuLines(w.score,(yakuWidth-4)/1.3,18,3,measure)
                    local consumed=0
                    for i,group in ipairs(groups) do
                        local parts={}
                        for _,entry in ipairs(group) do
                            consumed=consumed+1
                            if consumed<=visible then parts[#parts+1]=entry end
                        end
                        if #parts>0 then
                            local label=text(table.concat(parts," · "),handLeft,y+83+(i-1)*(#lines>2 and 18 or 26),yakuWidth,size*1.3,C.text)
                            label.h=size*1.3*1.2
                            label.role,label.seat="result-yaku",seat
                        end
                    end
                    if showTotal then
                        local total=w.score.yakuman>0 and (w.score.yakuman.."배 역만") or ("총 "..w.score.han.."판")
                        local label=text(total,968,y+30,220,48,C.accent,"left")
                        label.h,label.role,label.seat=54,"result-han",seat
                    end
                    if showPoints then
                        local label=text(scoreText(w.payment).."점",968,y+84,220,48,C.accent,"left")
                        label.h,label.role,label.seat=54,"result-points",seat
                    end
                end
                end
            end
            if revealedCount==0 then text("공개할 손패가 없습니다.",64,282,1100,20,C.muted) end
            if not winner then
                text(result.matchEnded and (result.finalSticksPoints and ("남은 리치 공탁 "..result.finalSticksPoints.."점은 1위에게 지급됩니다.") or "대국이 종료되었습니다.") or ("리치 공탁 "..result.riichiSticks.."개는 다음 국으로 이월됩니다."),64,621,1100,14,C.muted)
            end
        end
        for seat=1,4 do
            local x=64+(seat-1)*290; local delta=result.deltas[seat]
            if result.matchEnded and result.ranks and result.ranks[seat]==1 then
                rect(x,650,270,104,C.winnerGold,nil,9).role="winner-border"
                rect(x+3,653,264,98,C.inset,nil,6)
            else
                rect(x,650,270,104,C.inset,nil,9)
            end
            nameText((result.ranks and (result.ranks[seat].."위 · ") or "")..seatName(seat),x+16,658,238,result.ranks and 21 or 24,C.muted)
            text(scoreText(result.after[seat]),x+16,701,140,30,C.text)
            text((delta>0 and "+" or "")..scoreText(delta),x+146,709,108,22,delta>=0 and C.green or C.dealer,"right")
        end
        text(result.matchEnded and ((view.matchLength=="east" and "동풍전" or "반장전").." 종료 · 최종 순위") or (result.dealerContinues and "오야 연장 · 본장 +1" or "다음 좌석으로 오야가 이동합니다."),64,767,1140,20,C.muted)
        if app.resultDetails and winner then
            local handsButton=button("공개 패 전체","result-hands",1040,124,180,true)
            handsButton.size,handsButton.radius=22,0
            if #result.winners>1 then button("다음 화료자 " .. app.resultIndex .. "/" .. #result.winners,"result-next",754,807,226,false).size=22 end
        end
        button("테이블 보기","result-table",64,807,190,false).size=22
        button(result.matchEnded and "새 대국" or "다음 국", result.matchEnded and "new" or "next", 1000, 807, 220, true,canManage).size=22
        return finish(),view
    end
    local tableSurface=rect(24, 104, 1232, 752, C.felt, nil, 16)
    tableSurface.skin="table"
    local emblemSize=tableSurface.h/3
    local emblem=rect(tableSurface.x+tableSurface.w-24-emblemSize,tableSurface.y+24,
        emblemSize,emblemSize,{1,1,1,.5})
    local faction=app.theme=="alliance" and "alliance" or "horde"
    emblem.clientTexture=faction=="alliance" and [[Interface\Timer\Alliance-Logo]] or [[Interface\Timer\Horde-Logo]]
    emblem.skinTint,emblem.role=emblem.color,"table-"..faction.."-emblem"
    text(view.matchLength=="east" and "동풍전" or "반장전", 48, 138, 300, 18, C.gold)
    text(aiDifficultyLabel(view.aiDifficulty),160,140,200,15,C.muted)
    if app.netView then text("멀티플레이 · 방장 진행", 1013, 138, 217, 12, C.muted, "right") end
    local function playerName(seat)
        if seat~=view.viewer and not view.seats[seat].name then return M.App.aiName(app,seat) end
        return seat == view.viewer and "나" or (shortName(view.seats[seat].name,4).." · "..winds[view.seats[seat].wind])
    end
    local function riichiBadge(seat,x,y,background)
        local box=rect(x,y,62,30,background,nil,4)
        box.role,box.seat="riichi-status-background",seat
        local label=text("리치",x,y,62,20,C.felt,"center")
        label.h,label.valign,label.role,label.seat=30,"middle","riichi-status",seat
    end
    local function playerLabel(seat,x,y,width,align)
        if view.seats[seat].riichi and (seat==2 or seat==4) then
            -- Side seats have a narrow strip outside the rack. Put the badge
            -- below the name so long AI labels never reach the table border.
            nameText(playerName(seat),x,y,width,view.seats[seat].name and 19 or 22,C.text,align)
            riichiBadge(seat,align=="right" and x+width-62 or x,y+36,C.text)
        elseif view.seats[seat].riichi then
            local named=view.seats[seat].name
            local nameWidth=named and 76 or width-82
            local total=nameWidth+72
            local start=x+(align=="right" and width-total or (align=="center" and (width-total)/2 or 0))
            nameText(named and shortName(named,3) or playerName(seat),start,y,nameWidth,named and 18 or 20,C.text)
            riichiBadge(seat,start+nameWidth+10,y+2,C.text)
        else nameText(playerName(seat),x,y,width,view.seats[seat].name and 19 or 22,C.text,align) end
    end
    playerLabel(3,490,138,300,"center")
    playerLabel(4,44,424,166,"right")
    playerLabel(2,1070,424,166,"left")
    -- Each rack is a single row in that player's coordinates. Only public
    -- counts are needed to separate an opponent's fourteenth (drawn) tile.
    local racks = {
        [2] = { x = 1040, y = 448, angle = -math.pi / 2 },
        [3] = { x = 640, y = 188, angle = math.pi },
        [4] = { x = 240, y = 448, angle = math.pi / 2 },
    }
    for seat = 2, 4 do
        local rack = racks[seat]
        local width, height, pitch = 24, 32, 26
        local cos, sin = math.cos(rack.angle), math.sin(rack.angle)
        local sideways = math.abs(sin) > .5
        for i = 1, view.seats[seat].count do
            local drawn = view.status == "playing" and view.seats[seat].hasDrawn and i == view.seats[seat].count
            local dx = -156 + (i - 1) * pitch + (drawn and width - (pitch - width) or 0)
            local x, y = rack.x + dx * cos, rack.y + dx * sin
            local node = tile(nil, x - (sideways and height or width) / 2,
                y - (sideways and width or height) / 2, width, nil, nil, nil, rack.angle)
            node.role, node.seat = "concealed-hand", seat
        end
        local dx = -156 + view.seats[seat].count * pitch + (view.seats[seat].hasDrawn and 22 or 0) + 12
        local meldWidth = 18 * 1.3
        local meldBaseline = meldWidth * 2 / 3
        for i=#view.seats[seat].melds,1,-1 do
            local x,y = rack.x+(dx-9)*cos-meldBaseline*sin,rack.y+(dx-9)*sin+meldBaseline*cos
            dx=dx+drawMeld(view.seats[seat].melds[i],seat,i,x,y,meldWidth,rack.angle)+8
        end
    end

    local selectedKind
    for _,item in ipairs(view.seats[1].hand) do
        if item.id == app.selected then selectedKind = item.kind; break end
    end
    local kinds,groups={},{}
    for _,o in ipairs(view.options) do
        if not groups[o.kind] then groups[o.kind]={}; kinds[#kinds+1]=o.kind end
        groups[o.kind][#groups[o.kind]+1]=o
    end
    local riichiTurn=view.seats[1].riichi and view.turn==1 and view.phase=="discard"
    if riichiTurn and view.drawnId and #kinds>0 then
        kinds[#kinds+1]="discard"
        groups.discard={{id="discard:"..view.drawnId}}
    end
    local controlsLeft=#kinds>0 and (1043-math.min(3,#kinds)*96+8) or nil
    if app.riichiSelecting then controlsLeft=923 end
    local origins = { {559, 590}, {792, 377}, {559, 278}, {270, 377} }
    for seat = 1, 4 do
        local discards = view.seats[seat].discards
        local horizontal = seat == 1 or seat == 3
        -- Keep every discard at 130% size. Widen the top/bottom rivers to
        -- two rows as they fill, instead of shrinking tiles into the gap.
        local columns = horizontal and math.max(6, math.ceil(#discards / 2)) or 6
        local width = 24 * 1.3
        local height, pitch = width * 4/3, width + 6
        local declarationIndex
        for i,item in ipairs(discards) do
            if item.id==view.seats[seat].riichiTileId then declarationIndex=i; break end
        end
        local extra=declarationIndex and height-width or 0
        local riverWidth=columns*pitch-6+extra
        local origin = origins[seat]
        local startX = horizontal and (640-riverWidth/2) or origin[1]
        if seat==1 and controlsLeft then
            startX=math.min(startX,controlsLeft-12-riverWidth)
        end
        local startY = seat == 3 and (308-height) or origin[2]
        for i, discarded in ipairs(discards) do
            local sideways=i==declarationIndex
            local row=math.floor((i-1)/columns)
            local x = startX + (i-1)%columns*pitch
            if declarationIndex and i>declarationIndex and row==math.floor((declarationIndex-1)/columns) then x=x+extra end
            local y = startY + row*(height+6)*(seat == 3 and -1 or 1)
            if sideways then y=y+(height-width)/2 end
            local node = tile(discarded,x,y,width,nil,nil,nil,sideways and math.pi/2 or 0)
            node.role, node.seat, node.tileId = "discard", seat, discarded.id
            node.riichiDiscard=sideways
            node.latestDiscard = view.lastDiscard and view.lastDiscard.seat == seat and view.lastDiscard.tileId == discarded.id
            node.tileKind = discarded.kind
            node.selectedMatch = discarded.kind == selectedKind
            node.matchingDiscard = node.selectedMatch
        end
    end

    -- Compact four-sided score display. Positive scene angles rotate clockwise.
    local cx, cy = S.width / 2, 448
    local plate=rect(cx - 136, 312, 272, 272, C.plate, nil, 10)
    plate.skin,plate.shadow="plate",true
    rect(cx - 76, 372, 152, 152, C.screen, nil, 8).skin="well"
    text(winds[view.roundWind] .. " " .. view.handNumber .. "국", cx - 68, 389, 136, 27, C.cyan, "center").role = "round"
    text("남은 패", cx - 68, 433, 136, 11, C.muted, "center")
    text(tostring(view.remaining), cx - 68, 452, 136, 27, C.cyan, "center").role = "remaining"
    text(view.honba .. " 본장  ·  공탁 " .. view.riichiSticks, cx - 68, 493, 136, 17, C.muted, "center")

    local angles = { 0, -math.pi / 2, math.pi, math.pi / 2 }
    local function orientedText(value, dx, dy, width, height, size, tint, angle, role, seat)
        local cos, sin = math.cos(angle), math.sin(angle)
        local x, y = cx + dx * cos - dy * sin, cy + dx * sin + dy * cos
        return add({ type = "text", text = value, x = x - width / 2, y = y - height / 2,
            w = width, h = height, size = size, color = tint, align = "center", valign = "middle",
            rotation = angle, role = role, seat = seat })
    end
    local function orientedBox(dx, dy, width, height, tint, stroke, angle)
        local cos, sin = math.cos(angle), math.sin(angle)
        local x, y = cx + dx * cos - dy * sin, cy + dx * sin + dy * cos
        if math.abs(sin) > .5 then width, height = height, width end
        local node=rect(x - width / 2, y - height / 2, width, height, tint, stroke, 3)
        if width>=30 and height>=30 then node.skin,node.skinTint,node.shadow="tile-face",tint,true end
        return node
    end
    for seat, player in ipairs(view.seats) do
        local angle = angles[seat]
        -- The turn edge is independent of the dealer's colored wind background.
        if view.turn == seat and view.status == "playing" then
            local edge = orientedBox(0, 131, 102, 3, C.cyan, nil, angle)
            edge.role, edge.seat = "turn-marker", seat
        end
        orientedBox(-89, 107, 32, 38, player.isDealer and C.dealer or C.seatFace,
            seat == view.viewer and C.cyan or C.metal, angle)
        orientedText(winds[player.wind], -89, 107, 30, 29, 27,
            player.isDealer and C.onAccent or (seat == view.viewer and C.cyan or C.text), angle, "seat-wind", seat)
        if seat == view.viewer then
            orientedText("나", -89, 80, 28, 12, 11, C.cyan, angle, "self-marker", seat)
        end
        orientedText(scoreText(player.score), 0, 108, 128, 36, 27, C.score, angle, "score", seat)
    end
    -- Dora rack grows when kan indicators are revealed.
    text("도라 표시패", 49, 178, 160, 12, C.gold)
    for i,indicator in ipairs(view.indicators) do tile(indicator, 49+(i-1)*(doraWidth+4), 202, doraWidth) end
    text("내 손패", 220, 672, 480, 20, C.muted)
    if view.seats[1].riichi then riichiBadge(1,310,673,C.muted) end
    local allowed, riichiIds = {}, {}
    for _,id in ipairs(view.discardIds) do allowed[id] = true end
    for _,o in ipairs(view.options) do if o.kind == "riichi" then riichiIds[o.ids[1]] = true end end
    local myDiscard=view.phase=="discard" and view.turn==1
    local currentAdvice=not myDiscard and M.App.advice(app) or nil
    for i, item in ipairs(view.seats[1].hand) do
        local isDrawn = item.id == view.drawnId
        local x = 220 + (i-1)*57 + (isDrawn and 47 or 0)
        local selected = app.selected == item.id
        local enabled = allowed[item.id] and not app.paused and (not app.riichiSelecting or riichiIds[item.id])
        local node=tile(item, x, selected and 702 or 712, 52, enabled and ("tile:" .. item.id) or nil,
            selected, isDrawn or (app.riichiSelecting and riichiIds[item.id]))
        node.role, node.tileId = "own-hand", item.id
        node.restY,node.hoverY=node.y,702
        node.dimmed=myDiscard and (not allowed[item.id] or (app.riichiSelecting and not riichiIds[item.id]))
        local advice=myDiscard and M.App.advice(app,item.id,app.riichiSelecting and riichiIds[item.id]) or currentAdvice
        if app.riichiSelecting and allowed[item.id] and not riichiIds[item.id] then
            node.tooltip=T.label(item).."\n이 패로는 리치를 선언할 수 없습니다."
        elseif advice then
            node.tooltip=S.discardTooltip(item,advice)
            node.waitAdvice=advice.legal and advice.tenpai and advice or nil
        end
        -- Also prevent WoW's generic tile-name fallback on ordinary hands.
        node.suppressTooltip=node.tooltip==nil
    end
    local meldX = 220 + #view.seats[1].hand*57 + (view.drawnId and 47 or 0) + 14
    local meldNames = {chi="치",pon="퐁",minkan="대명깡",ankan="암깡",kakan="가깡"}
    for i=#view.seats[1].melds,1,-1 do
        local meld=view.seats[1].melds[i]
        text(meldNames[meld.type], meldX, 702, 95, 11, C.muted)
        meldX=meldX+drawMeld(meld,1,i,meldX,779,27)+12
    end
    local ownStatus = riichiTurn and (#view.options > 0 and "행동을 선택하세요" or "리치 · 자동 버림") or "내 차례"
    local status = view.result and "이번 국 종료 · 테이블 확인" or app.paused and "일시정지" or
        (view.phase == "response" and (view.pending.responded and "다른 플레이어 응답 중" or "버림패에 응답하세요") or
        (view.turn == 1 and ownStatus or playerName(view.turn) .. " 생각 중"))
    text(status, 740, 674, 303, 20, C.gold, "right")
    local message = app.riichiSelecting and "리치할 패를 선택하고 다시 클릭하세요 · 강조된 패만 선택 가능" or
        (view.seats[1].riichi and "리치 후 자동 버림 · 론·쯔모·암깡 가능 시 선택 대기" or
        (app.message ~= "" and app.message or "클릭: 선택 · 같은 패 다시 클릭: 버리기"))
    if view.seats[1].furiten then
        text("후리텐 · 론 불가",220,800,250,18,C.dealer).role="furiten-status"
    end
    if app.net and app.net.room then
        local r=app.net.room
        if r.disconnected then message="방장 연결 끊김 · 멀티 메뉴에서 재연결"
        elseif app.net.pendingAction then message="선택을 방장에게 전달하고 있습니다."
        elseif r.actionError then message=r.actionError
        elseif app.paused then message="대국 일시정지 · 멀티 메뉴에서 연결 상태를 확인하세요." end
    end
    if view.result and not announcement then
        button("결과 보기","result-show",740,800,180,true).size=22
        button(view.result.matchEnded and "새 대국" or "다음 국",view.result.matchEnded and "new" or "next",1000,800,220,false,canManage).size=22
    else text(message, 485, 800, 720, 18, C.muted, "center") end
    local labels={tsumo="쯔모",ron="론",riichi="리치",chi="치",pon="퐁",minkan="대명깡",ankan="암깡",kakan="가깡",pass="패스",discard="버리기",kyuushu="구종구패"}
    if app.riichiSelecting then
        local cancel=button("리치 취소", "cancel-choice", 923, 626, 120, false)
        cancel.size,cancel.h,cancel.role=22,44,"turn-action"
    else
        -- Own-turn and discard-response actions share one right-aligned area.
        -- Extra actions grow upward in rows of three, above the status prompt.
        local rows=math.ceil(#kinds/3)
        local firstRowCount=(#kinds-1)%3+1
        for i,kind in ipairs(kinds) do
            local choices=groups[kind]
            local command=kind=="riichi" and "riichi" or (#choices>1 and ("choose:"..kind) or ("option:"..choices[1].id))
            local row=i<=firstRowCount and 0 or 1+math.floor((i-firstRowCount-1)/3)
            local rowCount=row==0 and firstRowCount or 3
            local column=row==0 and i-1 or (i-firstRowCount-1)%3
            local node=button(labels[kind], command, 1043-rowCount*96+8+column*96, 626-(rows-1-row)*52, 88, kind=="ron" or kind=="tsumo", not app.paused)
            node.size,node.h,node.role=22,44,view.phase=="response" and "discard-response" or "turn-action"
            if kind=="kyuushu" then
                node.size=20; node.tooltip="첫 차례에 1·9·자패가 9종류 이상입니다. 선택하면 유국, 패를 버리면 계속 진행합니다."
            end
        end
    end
    if app.choiceKind and groups[app.choiceKind] then
        local choices=groups[app.choiceKind]
        local pages=math.ceil(#choices/6)
        local page=(app.choicePage-1)%pages+1
        for _,n in ipairs(nodes) do
            if n.action then n.enabled=false end
            n.tooltip=nil; n.waitAdvice=nil; n.suppressTooltip=true; n.hoverY=nil
        end
        local count=math.min(6,#choices-(page-1)*6)
        local columns,rows=math.min(3,count),math.ceil(count/3)
        local cardWidth=84
        for j=1,count do cardWidth=math.max(cardWidth,#choices[(page-1)*6+j].ids*31+17) end
        local panelWidth=math.max(220,columns*cardWidth+(columns-1)*8+20)
        cardWidth=(panelWidth-20-(columns-1)*8)/columns
        local panelHeight=36+rows*60+(rows-1)*6+8+(pages>1 and 30 or 0)
        local panelBottom=670
        local panelX,panelY=1043-panelWidth,panelBottom-panelHeight
        rect(panelX,panelY,panelWidth,panelHeight,C.panel,nil,8).role="meld-choice-panel"
        text(labels[app.choiceKind] .. " · 패 선택",panelX+10,panelY+8,panelWidth-74,16)
        local cancel=button("취소","cancel-choice",panelX+panelWidth-60,panelY+5,50,false)
        cancel.h,cancel.size=26,13
        for j=1,count do
            local o=choices[(page-1)*6+j]
            if o then
                local x=panelX+10+(j-1)%columns*(cardWidth+8)
                local y=panelY+36+math.floor((j-1)/columns)*66
                local command="option:"..o.id
                local card=button("",command,x,y,cardWidth,false,not app.paused)
                card.h,card.color,card.role=60,C.inset,"meld-choice-option"
                local tileX=x+(cardWidth-(#o.ids*31-3))/2
                for k,id in ipairs(o.ids) do
                    for _,item in ipairs(view.seats[1].hand) do if item.id==id then
                        tile(item,tileX+(k-1)*31,y+11,28,not app.paused and command or nil).suppressTooltip=true
                    end end
                end
            end
        end
        if pages>1 then
            local nextPage=button(page .. " / " .. pages .. " 다음","choices-next",panelX+10,panelBottom-34,panelWidth-20,false)
            nextPage.h,nextPage.size=26,13
        end
    end
    if announcement then
        for _,node in ipairs(nodes) do
            if node.y>=104 then
                if node.action then node.enabled=false end
                node.tooltip=nil; node.waitAdvice=nil
                node.suppressTooltip=true; node.hoverY=nil
            end
        end
        local labels={chi="치",pon="퐁",minkan="깡",ankan="암깡",kakan="가깡",riichi="리치",ron="론",tsumo="쯔모",draw="유국"}
        local names={}
        for _,seat in ipairs(announcement.seats) do
            names[#names+1]=seat~=view.viewer and not view.seats[seat].name and M.App.aiName(app,seat) or
                ((seat==view.viewer and "나" or shortName(view.seats[seat].name,5)).."("..winds[view.seats[seat].wind]..")")
        end
        if announcement.finished and announcement.kind~="tsumo" and announcement.kind~="ron" then
            rect(24,104,1232,752,{C.screen[1],C.screen[2],C.screen[3],.32},nil,16).role="announcement-shade"
            local accent=C.accent
            local panel=rect(340,338,600,202,C.panel,accent,14)
            panel.role,panel.skin,panel.shadow="announcement-panel","announcement",true
            text(#names>0 and table.concat(names,"  ·  ") or (view.result and view.result.reason or "이번 국 종료"),360,357,560,22,C.onAccent,"center").role="announcement-players"
            text(labels[announcement.kind] or announcement.kind,360,391,560,72,accent,"center").role="announcement-text"
            text("잠시 후 결과를 표시합니다",360,508,560,15,C.onAccent,"center").role="announcement-caption"
        else
            -- Follow physical seats, not winds: the dealer changes each hand.
            local positions={{550,604},{1064,468},{550,212},{36,468}}
            local accent=announcement.finished and C.accent or C.announcementAccent
            for i,seat in ipairs(announcement.seats) do
                local position=positions[seat]
                local x,y=position[1],position[2]
                local panel=rect(x,y,180,96,C.panel,accent,10)
                panel.role,panel.seat="announcement-panel",seat
                panel.skin,panel.shadow="announcement",true
                local player=nameText(names[i],x+8,y+8,164,16,C.onAccent,"center")
                player.role,player.seat="announcement-players",seat
                local label=text(labels[announcement.kind] or announcement.kind,x+8,y+32,164,40,accent,"center")
                label.role,label.seat="announcement-text",seat
            end
        end
    end
    return finish(),view
end
