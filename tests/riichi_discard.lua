local M=...
local G=M.Game
local F=love.filesystem.load('tests/fixtures.lua')(M)
local checks=0
local function check(value,message) checks=checks+1; assert(value,message) end
local function river(app,seat)
    local out={}
    for _,n in ipairs(M.Scene.build(app)) do if n.role=='discard' and n.seat==seat then out[#out+1]=n end end
    return out
end
local function overlap(a,b)
    return a.x<b.x+b.w-.001 and b.x<a.x+a.w-.001 and a.y<b.y+b.h-.001 and b.y<a.y+a.h-.001
end
-- The sideways tile needs extra horizontal space, including at row boundaries.
local app=M.App.new(701)
for seat=1,4 do for _,count in ipairs({6,12,24}) do
    app.game=F.hint('riichi-status')
    local p=app.game.seats[seat]
    p.discards={}
    for i=1,count do p.discards[i]={kind=i%34+1,id=1000+i} end
    for _,index in ipairs({1,6,7,count}) do if index<=count then
        p.riichiTileId=p.discards[index].id
        local nodes=river(app,seat)
        check(#nodes==count,'river preserves all tiles')
        for i,n in ipairs(nodes) do
            check(n.riichiDiscard==(i==index),'only declaration tile is marked')
            check(n.rotation==(i==index and math.pi/2 or 0),'declaration tile rotates 90 degrees')
            check((n.w>n.h)==(i==index),'sideways tile swaps width and height')
            check(not n.selected,'declaration is not a selected-hand border')
            check(n.x>=0 and n.y>=104 and n.x+n.w<=1280 and n.y+n.h<=860,'river stays in table bounds')
            for j=i+1,#nodes do check(not overlap(n,nodes[j]),'discard tiles do not overlap') end
        end
    end end
end end

-- Real riichi declaration, a called declaration tile, and its replacement.
local g=F.game({[1]='11m456789s23455p',[4]='123456m23455p678s'},{turn=4})
local declaration=g.seats[4].hand[1].id
check(G.act(g,4,'riichi:'..declaration,g.revision),'declare riichi')
app.game=g
local first=river(app,4)[1]
check(first.riichiDiscard and first.tileId==declaration,'actual declaration is sideways immediately')
for seat=2,4 do local pass=F.option(g,seat,'pass'); if pass then assert(G.act(g,seat,pass.id,g.revision)) end end
assert(G.act(g,1,assert(F.option(g,1,'pon')).id,g.revision)); F.pass(g)
check(g.seats[4].riichiTileId==nil and #river(app,4)==0,'called declaration removed from river')
for _=1,12 do
    if g.phase=='response' then F.pass(g)
    elseif g.turn==4 then break
    else assert(G.discard(g,g.turn,assert(G.view(g,g.turn).discardIds[1]),g.revision)) end
end
check(g.turn==4 and g.phase=='discard','declarer receives next turn')
local replacement=g.drawnId
assert(G.discard(g,4,replacement,g.revision))
check(g.seats[4].riichiTileId==replacement,'next discard replaces called declaration marker')
local nextTile=river(app,4)[1]
check(nextTile.riichiDiscard and nextTile.tileId==replacement,'replacement declaration is also sideways')
return checks
