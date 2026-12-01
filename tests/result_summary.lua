local M=...
local F=love.filesystem.load('tests/fixtures.lua')(M)
local checks=0
local function check(value,message) checks=checks+1; assert(value,message) end
local games={F.result(),F.reveal('multi'),F.melds(true)}
local yakuman=F.game({[1]='11122233344455z'})
assert(M.Game.act(yakuman,1,assert(F.option(yakuman,1,'tsumo')).id,yakuman.revision))
games[#games+1]=yakuman
local fourKan=F.game({[1]='55z'},{melds={[1]={
    {'ankan','1111m'},{'ankan','2222p'},{'ankan','3333s'},{'ankan','4444z'}}}})
assert(M.Game.act(fourKan,1,assert(F.option(fourKan,1,'tsumo')).id,fourKan.revision))
games[#games+1]=fourKan
for _,game in ipairs(games) do
    local app=M.App.new(701); app.game=game
    local state=M.App.resultReveal(app); state.elapsed=state.duration
    local nodes=M.Scene.build(app)
    local rows,labels,totals={},{},{}
    for _,n in ipairs(nodes) do
        check(not (n.action and n.action:match('^result%-detail:')),'overview has no detail buttons')
        check(not (n.text and n.text:find('화료패는',1,true)),'obsolete explanation removed')
        if n.role=='result-row' then rows[n.seat]=n end
        if n.role=='result-yaku' then labels[n.seat]=(labels[n.seat] or '')..n.text end
        if n.role=='result-han' then totals[n.seat]=n.text end
    end
    for _,w in ipairs(game.result.winners) do
        for _,yaku in ipairs(w.score.yaku) do
            local expected=yaku.name..' '..(yaku.yakuman and (yaku.yakuman..'배 역만') or (yaku.han..'판'))
            check(labels[w.seat]:find(expected,1,true),'every yaku and dora value is visible')
        end
        local expected=w.score.yakuman>0 and (w.score.yakuman..'배 역만') or ('총 '..w.score.han..'판')
        check(totals[w.seat]==expected,'total uses scored han or yakuman multiplier')
    end
    for _,n in ipairs(nodes) do
        if n.role=='result-hand' or n.role=='result-winning-tile' or n.role=='meld' then
            local row=rows[n.seat]
            check(n.faceWidth==39,'all revealed winning tiles are enlarged 30 percent')
            check(n.y>=row.y and n.y+n.h<=row.y+82,'even stacked kan tiles fit above yaku')
            check(n.x+n.w<=956,'even four quads leave the total column clear')
        elseif n.role=='result-yaku' or n.role=='result-han' or n.role=='result-points' then
            local row=rows[n.seat]
            check(n.y>=row.y and n.y+n.h<=row.y+row.h,'summary fits inside result row')
            if n.role=='result-yaku' then check(n.y>=row.y+82,'yaku stays below tiles') end
            if n.role=='result-han' then check(n.y==row.y+30,'total is above payment') end
            if n.role=='result-points' then check(n.y==row.y+84,'payment position is preserved') end
            if n.role~='result-yaku' then check(n.size==48,'total and points use double text size') end
        end
    end
end
-- Exact presentation boundaries, including sequential multi-ron and reopening.
local app=M.App.new(701); app.game=F.reveal('score-multi')
local result=app.game.result
local function progress(index,count,total,points)
    local a,b,c=M.App.resultProgress(app,result,index)
    check(a==count and b==total and c==points,'reveal timing for winner '..index)
end
local state=M.App.resultReveal(app)
progress(1,0,false,false); progress(2,0,false,false)
M.App.update(app,.999); progress(1,0,false,false)
M.App.update(app,.001); progress(1,1,false,false)
M.App.update(app,.499); progress(1,1,false,false)
M.App.update(app,.001); progress(1,2,false,false)
state.elapsed=state.stages[1].total-.001
progress(1,#result.winners[1].score.yaku,false,false)
M.App.update(app,.001); progress(1,#result.winners[1].score.yaku,true,false)
M.App.update(app,.999); progress(1,#result.winners[1].score.yaku,true,false)
M.App.update(app,.001); progress(1,#result.winners[1].score.yaku,true,true)
progress(2,0,false,false)
M.App.update(app,1); progress(2,1,false,false)
local before=state.elapsed
M.App.action(app,'result-table'); M.App.update(app,10)
check(state.elapsed==before,'table review pauses reveal')
M.App.action(app,'result-show'); check(M.App.resultReveal(app)==state,'reopening preserves reveal')
app.announcement={remaining=1}; check(not M.App.updateResultReveal(app,1),'declaration pauses score reveal'); app.announcement=nil
app.netView=M.Game.view(app.game,1)
check(M.App.resultReveal(app)==state,'network snapshot replacement preserves clock')
app.netView=M.Game.view(app.game,1)
check(M.App.resultReveal(app)==state,'repeated snapshot does not replay animation')
app.netView=nil; app.game=F.result()
check(M.App.resultReveal(app)~=state,'new finished hand gets a fresh clock')
-- Three legal ron winners still fit above the unchanged balance cards.
local g=F.game({[3]='1m123456789p123s',[4]='23m123789p456s55z',
    [1]='23m123789p456s66z',[2]='23m123789p456s77z'},{turn=3})
for _,seat in ipairs({4,1,2}) do g.seats[seat].riichi=true end
assert(M.Game.discard(g,3,g.seats[3].hand[1].id,g.revision))
for _,seat in ipairs({4,1,2}) do assert(M.Game.act(g,seat,assert(F.option(g,seat,'ron')).id,g.revision)) end
F.pass(g); app.game=g
state=M.App.resultReveal(app); state.elapsed=state.duration
local count=0
for _,n in ipairs(M.Scene.build(app)) do
    if n.role=='result-row' then
        count=count+1; check(n.y+n.h<650,'triple ron stays above balances')
        check(n.seat==g.result.winners[count].seat,'rows follow reveal order even across seat wraparound')
    end
end
check(count==3,'three winners shown')
-- A long legal scoring combination must wrap without dropping an entry.
local entries={{name='더블 리치',han=2},{name='일발',han=1},{name='멘젠 쯔모',han=1},
    {name='해저로월',han=1},{name='핑후',han=1},{name='청일색',han=6},
    {name='량페코',han=3},{name='도라',han=4},{name='적도라',han=1},{name='우라도라',han=4}}
local lines,size=M.Scene.resultYakuLines({yaku=entries})
check(#lines==2 and size<=15,'long yaku list wraps into two rows')
local all=table.concat(lines,' · ')
for _,entry in ipairs(entries) do check(all:find(entry.name..' '..entry.han..'판',1,true),'wrapped entry remains intact') end
return checks
