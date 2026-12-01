local M = ...
local A, G, R = M.App, M.Game, M.Rules
local F = love.filesystem.load('tests/fixtures.lua')(M)
local checks = 0
local function check(value, message) checks=checks+1; assert(value, message) end
local function eq(actual, expected, message)
    check(actual==expected, message..': '..tostring(actual)..' ~= '..tostring(expected))
end
local function ready(hand, opponent)
    local app=A.new(700)
    app.game=F.game({[1]=hand, [4]=opponent}, {turn=opponent and 4 or 1})
    local g, before=app.game, {}
    local p=g.seats[1]
    p.riichi=true; p.score=24000; g.riichiSticks=1
    for _,tile in ipairs(p.hand) do
        if g.turn~=1 or tile.id~=g.drawnId then before[#before+1]=tile end
    end
    p.riichiWaits=R.waits(before,{})
    check(#p.riichiWaits>0, 'fixture is a riichi tenpai hand')
    return app
end
local function button(app, label)
    for _,node in ipairs(M.Scene.build(app)) do
        if node.type=='button' and node.text==label and node.enabled then
            check(node.x>=0 and node.y>=0 and node.x+node.w<=1280 and node.y+node.h<=860,
                'decision button stays inside window')
            check(node.x>=763 and node.x+node.w<=1043 and node.y+node.h<=670 and node.size==22,
                'all turn and response decisions share the upper-right action area')
            return node
        end
    end
end
local ordinary='123456m23455p67s9m'
local app=ready(ordinary)
local g, drawn=app.game, app.game.drawnId
local handIds={}
for _,tile in ipairs(g.seats[1].hand) do if tile.id~=drawn then handIds[tile.id]=true end end
eq(#G.options(g,1),0,'ordinary riichi draw has no decision')
app.selected=drawn
check(not A.update(app,.3), 'auto discard allows a brief draw display')
check(not A.update(app,.3), 'draw display delay is cumulative')
check(A.update(app,.06), 'riichi discards automatically without a click')
eq(g.lastDiscard.seat,1,'automatic discard belongs to human')
eq(g.lastDiscard.tileId,drawn,'only newly drawn tile is discarded')
eq(#g.seats[1].hand,13,'locked hand is preserved')
for _,tile in ipairs(g.seats[1].hand) do check(handIds[tile.id], 'original hand tile retained') end
eq(app.selected,nil,'auto discard clears selection')
eq(app.elapsed,0,'auto discard resets pacing')

app=ready(ordinary); g=app.game
g.seats[1].riichi=false
check(not A.update(app,10),'non-riichi hand remains manual')
eq(g.revision,0,'non-riichi hand unchanged')
g.seats[1].riichi=true
app.paused=true; check(not A.update(app,10),'pause suspends automatic discard')
app.paused=false; A.action(app,'gallery')
check(not A.update(app,10),'gallery suspends automatic discard')
eq(g.revision,0,'paused and gallery time cannot discard')
A.action(app,'table'); check(A.update(app,.65),'returning to table resumes automatic discard')
A.action(app,'new'); A.action(app,'confirm-new'); check(not app.game.seats[1].riichi,'new game clears riichi automation')

-- A winning draw waits indefinitely for the visible tsumo button.
app=ready('123456m23455p678s'); g=app.game; drawn=g.drawnId
check(F.option(g,1,'tsumo'),'winning draw offers tsumo')
for _=1,10 do check(not A.update(app,10),'winning tile must never auto-discard') end
eq(g.revision,0,'tsumo waits without altering game')
eq(g.drawnId,drawn,'winning drawn tile remains in hand')
local tsumo=assert(button(app,'쯔모'))
check(button(app,'버리기'),'declining tsumo has an explicit discard button')
A.action(app,tsumo.action)
eq(g.status,'finished','tsumo button wins')
check(g.result.winners[1].tsumo,'result records tsumo')

app=ready('123456m23455p678s'); g=app.game; drawn=g.drawnId
A.action(app,assert(button(app,'버리기')).action)
eq(g.lastDiscard.tileId,drawn,'explicitly declining tsumo discards drawn tile')

-- Existing legal concealed-kan decisions must not disappear under automation.
app=ready('111m234p567s99p23s1m'); g=app.game; drawn=g.drawnId
check(F.option(g,1,'ankan'),'post-riichi concealed kan is available')
check(not A.update(app,10),'concealed kan waits for human choice')
check(button(app,'암깡') and button(app,'버리기'),'kan and continue buttons visible')
A.action(app,assert(button(app,'버리기')).action)
eq(g.lastDiscard.tileId,drawn,'declining kan continues by discarding drawn tile')

local function ronReady()
    local state=ready('23m123789p456s55z','123456789m12345p')
    local game=state.game
    check(G.discard(game,4,game.seats[4].hand[1].id,game.revision),'opponent discards winning tile')
    check(F.option(game,1,'ron'),'riichi ron offered')
    for _=1,10 do A.update(state,1) end
    eq(game.status,'playing','AI cannot resolve human ron automatically')
    eq(game.phase,'response','ron response remains pending')
    check(F.option(game,1,'ron'),'ron remains available after waiting')
    return state
end
app=ronReady(); g=app.game
check(button(app,'패스'),'ron may be declined explicitly')
A.action(app,assert(button(app,'론')).action)
F.pass(g)
eq(g.status,'finished','ron button wins')
eq(g.result.winners[1].seat,1,'human receives ron win')
check(not g.result.winners[1].tsumo,'ron is not recorded as tsumo')

app=ronReady(); g=app.game
A.action(app,assert(button(app,'패스')).action); F.pass(g)
check(g.seats[1].riichiFuriten,'passing ron still applies riichi furiten')
check(not button(app,'론'),'resolved ron prompt is removed')
return checks
