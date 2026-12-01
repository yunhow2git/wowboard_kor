-- Fixed walls and rotation of the hard seat reduce opening-hand/dealer bias.
-- This is a reproducible small benchmark, not a rank or win-rate guarantee.
local M=...
local G,AI=M.Game,M.AI
local seeds=12
local stats={games=0,wins=0,hardWins=0,hardDealIns=0,easyDealIns=0,hardDelta=0,baselineDelta=0,decisions=0,maxDecision=0,seconds=0}
local function play(seed,hardSeat)
    local g=G.new(seed)
    for _=1,1000 do
        if g.status=='finished' then break end
        local seat=g.turn
        if g.phase=='response' then
            seat=nil
            for i=1,4 do if #G.options(g,i)>0 then seat=i; break end end
        end
        assert(seat,'AI game has no actor')
        local v=G.view(g,seat); v.aiDifficulty=seat==hardSeat and 'hard' or 'easy'
        for i=1,4 do if i~=seat then assert(not v.seats[i].hand,'opponent hand leaked') end end
        local start=love.timer.getTime()
        local command=assert(AI.chooseAction(v),'AI game has no action')
        local duration=love.timer.getTime()-start
        if seat==hardSeat then
            stats.decisions=stats.decisions+1; stats.maxDecision=math.max(stats.maxDecision,duration); stats.seconds=stats.seconds+duration
        end
        local id=tonumber(command:match('^discard:(%d+)$'))
        local ok,err
        if id then ok,err=G.discard(g,seat,id,g.revision) else ok,err=G.act(g,seat,command,g.revision) end
        assert(ok,err)
        local total=g.riichiSticks*1000
        for _,p in ipairs(g.seats) do total=total+p.score end
        assert(total==100000,'AI game must conserve all points')
        local seen,count={},0
        local function tile(t) assert(not seen[t.id],'duplicate tile'); seen[t.id]=true; count=count+1 end
        for _,p in ipairs(g.seats) do
            for _,t in ipairs(p.hand) do tile(t) end
            for _,t in ipairs(p.discards) do tile(t) end
            for _,m in ipairs(p.melds) do for _,t in ipairs(m.tiles) do tile(t) end end
        end
        for i=g.cursor,#g.wall do tile(g.wall[i]) end
        for _,t in ipairs(g.deadWall) do tile(t) end
        assert(count==136,'AI game must conserve every tile')
    end
    assert(g.status=='finished','AI game did not finish')
    return g
end
for seed=1,seeds do
    local baseline=play(9000+seed,nil)
    for seat=1,4 do
        local g=play(9000+seed,seat)
        stats.games=stats.games+1
        stats.hardDelta=stats.hardDelta+g.seats[seat].score-25000
        stats.baselineDelta=stats.baselineDelta+baseline.seats[seat].score-25000
        if g.result.type=='win' then
            stats.wins=stats.wins+1
            for _,w in ipairs(g.result.winners) do if w.seat==seat then stats.hardWins=stats.hardWins+1 end end
            if g.result.from==seat then stats.hardDealIns=stats.hardDealIns+1
            elseif g.result.from then stats.easyDealIns=stats.easyDealIns+1 end
        end
    end
    print('AI benchmark: '..seed..'/'..seeds..' fixed walls completed')
end
return string.format('PASS: %d mixed games, %d all-easy baselines; 136 tiles and 100000 points conserved.\nHard wins: %d/%d; deal-ins: hard %d, three easy seats combined %d.\nAverage hard score change: %.1f; paired easy baseline: %.1f.\nHard decisions: %d; mean %.2f ms; max %.2f ms.\n',
    stats.games,seeds,stats.hardWins,stats.games,stats.hardDealIns,stats.easyDealIns,stats.hardDelta/stats.games,stats.baselineDelta/stats.games,
    stats.decisions,stats.seconds/stats.decisions*1000,stats.maxDecision*1000)
