local M=...
local A,G=M.App,M.Game
local F=love.filesystem.load('tests/fixtures.lua')(M)
local checks=0
local function check(value,message) checks=checks+1; assert(value,message) end
local function eq(a,b,message) check(a==b,message..': '..tostring(a)..' ~= '..tostring(b)) end
local function appFor(g) local app=A.new(701); app.game=g; return app end
local function act(g,seat,kind)
    local o=assert(F.option(g,seat,kind),kind..' unavailable')
    assert(G.act(g,seat,o.id,g.revision))
end
local function human(app,kind)
    A.action(app,'option:'..assert(F.option(app.game,1,kind)).id)
end
local function passOthers(g)
    for seat=2,4 do if F.option(g,seat,'pass') then act(g,seat,'pass') end end
end
local function node(app,role)
    for _,n in ipairs(M.Scene.build(app)) do if n.role==role then return n end end
end
local function nextButton(app)
    for _,n in ipairs(M.Scene.build(app)) do if n.action=='next' then return n end end
end
local function callReady(kind)
    local hand=kind=='chi' and '23m456789p12355s' or
        (kind=='minkan' and '111m456789p1235s' or '11m456789s23455p')
    local g=F.game({[1]=hand,[4]='123456789m12345p'},{turn=4})
    assert(G.discard(g,4,g.seats[4].hand[1].id,g.revision)); passOthers(g)
    return appFor(g)
end

-- Real accepted calls display once, then resume only after a full second.
for _,kind in ipairs({'chi','pon','minkan','ankan','kakan'}) do
    local app
    if kind=='ankan' then app=appFor(F.game({[1]='1111m234p567s1122z'}))
    elseif kind=='kakan' then app=appFor(F.game({[1]='1m234p567s1122z'},{melds={[1]={{'pon','111m'}}}}))
    else app=callReady(kind) end
    human(app,kind)
    eq(app.announcement.kind,kind,'accepted call kind')
    eq(app.announcement.seats[1],1,'human actor')
    eq(app.announcement.duration,1,'normal call duration')
    check(node(app,'announcement-players').text:find('나'), 'human name visible')
    local banner=node(app,'announcement-text')
    check(banner.size>=32 and banner.size<60,'personal declaration uses compact readable lettering')
    local revision=app.game.revision
    local discard=G.view(app.game,1).discardIds[1]
    if discard then A.action(app,'tile:'..discard); A.action(app,'tile:'..discard) end
    eq(app.game.revision,revision,'input cannot skip declaration')
    check(not A.update(app,.6),'first fraction keeps banner')
    check(not A.update(app,.39),'banner survives until one second')
    eq(app.game.revision,revision,'AI cannot advance under banner')
    check(A.update(app,.01),'expiration requests redraw')
    eq(app.announcement,nil,'banner removed after one second')
    eq(app.game.revision,revision,'expiration itself does not act')
    eq(app.announcementQueue,nil,'queue released when empty')
end

-- A single resolution may confirm riichi and a pon: preserve both in order.
local g=F.game({[1]='11m456789s23455p',[4]='123456m23455p678s'},{turn=4})
local riichi
for _,o in ipairs(G.options(g,4)) do
    if o.kind=='riichi' and o.ids[1]==g.seats[4].hand[1].id then riichi=o end
end
assert(riichi); assert(G.act(g,4,riichi.id,g.revision)); passOthers(g)
local app=appFor(g); human(app,'pon')
eq(app.announcement.kind,'riichi','confirmed riichi shown first')
eq(app.announcement.duration,1.5,'riichi lasts half a second longer than calls')
eq(app.announcement.seats[1],4,'riichi identifies AI actor')
check(node(app,'announcement-players').text==A.aiName(app,4), 'AI character name visible')
eq(#app.announcementQueue,1,'pon queued behind riichi')
check(A.update(app,3),'large frame expires current banner')
eq(app.announcement.kind,'pon','next declaration survives frame overshoot')
eq(app.announcement.remaining,1,'queued declaration receives full second')
check(A.update(app,1),'second declaration expires')
eq(app.announcement,nil,'queue drained')

-- Losing-priority calls must not announce a meld that was never performed.
g=F.game({[1]='123456789m12345p',[2]='23m456789p12355s',[3]='11m456789s23455p'})
assert(G.discard(g,1,g.seats[1].hand[1].id,g.revision))
act(g,2,'chi'); act(g,3,'pon'); F.pass(g)
eq(#g.announcements,1,'only accepted call announced')
eq(g.announcements[1].kind,'pon','pon wins priority')
eq(g.announcements[1].seats[1],3,'actual caller identified')

-- Tsumo settles immediately, but results and next hand wait for 2 seconds.
app=appFor(F.game({[1]='123456m23455p678s'})); human(app,'tsumo')
eq(app.game.status,'finished','score settlement is immediate')
eq(app.announcement.kind,'tsumo','tsumo banner')
eq(app.announcement.duration,2,'winning duration')
eq(node(app,'announcement-text').text,'쯔모','winning label')
eq(node(app,'announcement-panel').seat,1,'human tsumo shown at own seat')
check(node(app,'announcement-panel').y>550,'human tsumo panel below center')
check(not node(app,'announcement-shade'),'tsumo leaves table undimmed')
check(not nextButton(app),'results hidden during winning declaration')
local finished=app.game
A.action(app,'next'); eq(app.game,finished,'next hand blocked during win banner')
check(not A.update(app,1.99),'win banner lasts longer than ordinary calls')
check(A.update(app,.01),'win expires after 2 seconds')
check(nextButton(app),'results appear after win announcement')
check(not node(app,'announcement-text'),'expired declaration hidden')
A.action(app,'next'); check(app.game~=finished,'next hand works after banner')
check(not app.game.announcements,'new hand starts without past declarations')

-- Real AI wins follow each physical seat, independently of changing winds.
for seat=2,4 do
app=appFor(F.game({[seat]='123456m23455p678s'},{turn=seat}))
app.game.dealer=seat%4+1
check(A.update(app,.65),'AI takes winning action')
eq(app.announcement.kind,'tsumo','AI tsumo banner')
eq(app.announcement.seats[1],seat,'AI winner identified')
eq(app.announcement.duration,2,'AI win duration')
local panel=node(app,'announcement-panel')
eq(panel.seat,seat,'win panel follows physical seat')
check((seat==2 and panel.x>1000) or (seat==3 and panel.y<300) or (seat==4 and panel.x<200),'winner panel appears on correct side')
check(not node(app,'announcement-shade'),'AI win leaves table undimmed')
end

-- Multiple ron resolves as one 2-second announcement naming every winner.
g=F.game({[1]='123456789m12345p',[2]='23m123789p456s55z',[3]='23m234678p789s66z'})
g.seats[2].riichi=true; g.seats[3].riichi=true
assert(G.discard(g,1,g.seats[1].hand[1].id,g.revision))
if F.option(g,4,'pass') then act(g,4,'pass') end
app=appFor(g)
for _=1,4 do if g.status=='playing' then A.update(app,.65) end end
eq(g.status,'finished','AI ron resolves')
eq(app.announcement.kind,'ron','ron banner')
eq(#app.announcement.seats,2,'both ron winners named')
eq(app.announcement.duration,2,'multiple ron shares winning duration')
local panels,players={},{}
for _,n in ipairs(M.Scene.build(app)) do
    if n.role=='announcement-panel' then panels[n.seat]=n end
    if n.role=='announcement-players' then players[n.seat]=n.text end
end
check(panels[2] and panels[3] and not panels[1] and not panels[4],'multiple ron shows one panel per winner only')
check(players[2]==A.aiName(app,2) and players[3]==A.aiName(app,3),'each ron winner displays its faction character name')
check(not node(app,'announcement-shade'),'multiple ron leaves table undimmed')
eq(#app.announcementQueue,0,'no duplicate win banners')

-- Pause and gallery preserve display time; new games remove old banners.
A.action(app,'pause'); check(not A.update(app,10),'pause stops declaration timer')
eq(app.announcement.remaining,2,'paused timer preserved')
A.action(app,'pause'); A.action(app,'gallery')
check(not A.update(app,10),'gallery stops declaration timer')
check(not node(app,'announcement-text'),'gallery omits declaration overlay')
A.action(app,'table'); eq(app.announcement.remaining,2,'return resumes timer')
A.action(app,'new'); A.action(app,'confirm-new'); eq(app.announcement,nil,'new game clears banner')
eq(app.announcementQueue,nil,'new game clears queue')
A.action(app,'option:pass'); eq(app.announcement,nil,'invalid action has no announcement')

-- Exhaustive/abortive draws announce the end; action history stays bounded.
for _,mode in ipairs({'draw','abort'}) do
    g=F.reveal(mode)
    local event=g.announcements[#g.announcements]
    eq(event.kind,'draw','draw announcement '..mode)
    check(event.finished,'draw is an end-of-hand event')
end
g=F.game({[1]='123456m23455p678s'})
g.announcements={}; g.announcementSerial=20
for serial=13,20 do g.announcements[#g.announcements+1]={serial=serial,kind='pon',seats={2}} end
app=appFor(g); human(app,'tsumo')
eq(#g.announcements,8,'event history remains bounded')
eq(g.announcements[1].serial,14,'oldest event evicted')
eq(app.announcement.kind,'tsumo','past events never replay')
eq(#app.announcementQueue,0,'only new event collected')
app.game=F.game({[1]='123456m23455p678s'})
check(not node(app,'announcement-text'),'replaced game cannot show stale banner')
A.update(app,0); eq(app.announcement,nil,'replaced game releases old timer')
return checks
