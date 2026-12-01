local M=...
local A=M.App
local F=love.filesystem.load('tests/fixtures.lua')(M)
local checks=0
local function check(value,message) checks=checks+1; assert(value,message) end
local function show(app)
    local game,seed,revision=app.game,app.seed,app.game.revision
    A.action(app,'new')
    check(app.confirmNewGame,'new action opens confirmation')
    check(app.game==game and app.seed==seed,'opening dialog preserves current game')
    check(not A.update(app,10) and app.game.revision==revision,'dialog freezes game progression')
    local actions={}
    local question
    for _,n in ipairs(M.Scene.build(app)) do
        if n.role=='new-game-question' then question=n.text end
        if n.action and n.enabled~=false then actions[n.action]=true end
    end
    check(question=='새 대국을 진행하시겠습니까?','requested confirmation wording')
    check(actions['confirm-new'] and actions['cancel-new'],'confirm and cancel visible')
    for action in pairs(actions) do check(action=='close' or action=='confirm-new' or action=='cancel-new' or action:match('^match%-length:') or action:match('^ai%-difficulty:'),'underlying game actions blocked') end
    A.action(app,'gallery'); A.action(app,'pause'); A.action(app,'next'); A.action(app,'option:tsumo')
    check(app.game==game and app.game.revision==revision,'other commands cannot bypass modal')
end
local app=A.new(701)
app.game=F.game({[2]='123456789m12345p'},{turn=2})
app.selected=app.game.seats[1].hand[1].id; app.elapsed=.4
local game,selected=app.game,app.selected
show(app)
A.action(app,'cancel-new')
check(not app.confirmNewGame and app.game==game,'cancel retains current match')
check(app.selected==selected and app.elapsed==.4,'cancel retains selection and timing')
check(not app.paused and app.page=='table','dialog did not alter pause or page')
check(A.update(app,.25),'AI resumes after cancel')

-- Cancelling also preserves an already paused table and a win announcement.
app=A.new(701); app.paused=true; show(app); A.action(app,'cancel-new')
check(app.paused,'cancel preserves existing pause')
app=A.new(701); app.game=F.game({[1]='123456m23455p678s'})
A.action(app,'option:tsumo')
local announcement=app.announcement
show(app); A.action(app,'cancel-new')
check(app.announcement==announcement and announcement.remaining==2,'cancel preserves win banner and timer')
A.update(app,2); show(app)
local expectedSeed=app.game.nextSeed or app.seed+1
A.action(app,'confirm-new')
check(not app.confirmNewGame and app.game.status=='playing' and not app.game.result,'confirm creates a fresh game')
check(not app.announcement and not app.selected and not app.resultDetails,'confirm clears previous UI state')
check(app.seed==expectedSeed and not app.paused,'confirm resets once and resumes play')
for _,seat in ipairs(app.game.seats) do check(seat.score==25000,'confirmed game resets scores') end
game=app.game; A.action(app,'confirm-new')
check(app.game==game and app.seed==expectedSeed,'duplicate confirmation cannot start another match')

-- Slash new can ask while the gallery is open as well.
A.action(app,'gallery'); show(app); A.action(app,'cancel-new')
check(app.page=='gallery','gallery cancellation preserves page')
A.action(app,'new'); A.action(app,'confirm-new')
check(app.page=='table','confirmed new match opens the table')
return checks
