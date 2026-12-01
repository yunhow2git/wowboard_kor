local M=...
local A,G=M.App,M.Game
local F=love.filesystem.load('tests/fixtures.lua')(M)
local checks=0
local function check(v,m) checks=checks+1; assert(v,m) end
local function win(length,wind,dealer)
    local g=F.game({[1]='123456m23455p678s'})
    g.matchLength=length; g.roundWind=wind; g.handNumber=4; g.dealer=dealer
    assert(G.act(g,1,assert(F.option(g,1,'tsumo')).id,g.revision))
    return g
end
for _,length in ipairs({'east','south'}) do
    local lastWind=length=='east' and 1 or 2
    local g=win(length,lastWind,4)
    check(g.result.matchEnded and G.matchEnded(g),'last non-dealer win ends match')
    check(G.nextHand(g)==nil,'cannot advance beyond selected length')
    local ranks={}; for seat,rank in ipairs(g.result.ranks) do ranks[rank]=seat end
    check(#ranks==4 and ranks[1]==1,'final standings computed')
    local v=M.Perspective.view(G.view(g,3),3)
    check(v.result.ranks[3]==g.result.ranks[1],'final ranks rotate to viewer')
    local app=A.new(1); app.game=g
    local nextButton,newButton=false,false
    for _,n in ipairs(M.Scene.build(app)) do
        if n.action=='next' then nextButton=true end
        if n.action=='new' then newButton=true end
        check(n.x>=0 and n.y>=0 and n.x+n.w<=1280.01 and n.y+n.h<=860.01,'final result stays within screen')
    end
    check(not nextButton and newButton,'finished match offers new match')
    A.action(app,'next'); check(app.game==g,'next action cannot restart ended match')
    g=win(length,lastWind,1)
    check(not g.result.matchEnded,'last dealer win continues')
    local nextGame=assert(G.nextHand(g))
    check(nextGame.roundWind==lastWind and nextGame.handNumber==4 and nextGame.honba==1,'last hand renchan keeps round')
    check(nextGame.matchLength==length,'length carries across hands')
end
local g=win('south',1,4)
check(not g.result.matchEnded,'hanchan includes south round')
local nextGame=assert(G.nextHand(g))
check(nextGame.roundWind==2 and nextGame.handNumber==1,'east four advances to south one')
local app=A.new(7); local original=app.game
check(original.matchLength=='south','default is hanchan')
A.action(app,'new'); A.action(app,'match-length:east')
check(app.newMatchLength=='east' and app.game==original,'selection is pending until confirmation')
A.action(app,'cancel-new'); check(app.game==original and original.matchLength=='south','cancel preserves active rules')
A.action(app,'new'); A.action(app,'match-length:east'); A.action(app,'confirm-new')
check(app.game.matchLength=='east','confirmed local match uses east length')
A.action(app,'match-length:south'); check(app.game.matchLength=='east','cannot change active match length')
-- Exhaustive final draw: no dealer tenpai; remaining sticks go to the leader.
g=F.game({[1]='147m258p369s12345z',[2]='147m258p369s1234z',[3]='147m258p369s1234z',[4]='147m258p369s1234z'})
g.matchLength='east'; g.roundWind=1; g.handNumber=4; g.dealer=4
g.cursor=#g.wall+1; g.riichiSticks=2; g.seats[1].score=23000
assert(G.discard(g,1,g.drawnId,g.revision)); F.pass(g)
check(g.result and g.result.matchEnded,'last exhaustive draw ends when dealer not tenpai')
check(g.result.finalSticksSeat==2 and g.result.finalSticksPoints==2000,'unclaimed sticks awarded by score then initial seat order')
app=A.new(7); app.game=g
local endChimes=0
app.playSound=function(_,key) if key=='matchWin' then endChimes=endChimes+1 end end
M.Audio.sync(app); M.Audio.sync(app)
check(endChimes==1,'a final draw plays the chime once for a non-winning seat')
local total=g.riichiSticks*1000; for _,p in ipairs(g.seats) do total=total+p.score end
check(total==100000,'final draw preserves all points')
return checks
