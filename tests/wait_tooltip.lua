local M=...
local G,S=M.Game,M.Scene
local F=love.filesystem.load('tests/fixtures.lua')(M)
local checks=0
local function check(value,message) checks=checks+1; assert(value,message) end
local function eq(actual,expected,message) check(actual==expected,message..': '..tostring(actual)..' ~= '..tostring(expected)) end
local function inspect(mode)
    local g,id=F.hint(mode)
    local advice=G.discardAdvice(g,1,id)
    local app=M.App.new(12); app.game=g
    local hovered
    for _,node in ipairs(S.build(app)) do if node.role=='own-hand' and node.tileId==id then hovered=node end end
    check(hovered and hovered.waitAdvice,'tenpai hand exposes structured tooltip')
    local scene=assert(S.waitTooltipScene(hovered))
    local panel=scene[1]
    for _,node in ipairs(scene) do
        check(node.x>=0 and node.y>=0 and node.x+node.w<=S.width+.01 and node.y+node.h<=S.height+.01,'tooltip within viewport')
        check(node.x>=panel.x and node.y>=panel.y and node.x+node.w<=panel.x+panel.w+.01 and node.y+node.h<=panel.y+panel.h+.01,'tooltip content inside panel')
    end
    return g,id,advice,scene
end
local g,id,advice,scene=inspect('waits')
eq(#advice.waits,2,'two-sided wait')
eq(advice.remainingCounts[23],2,'two public five bamboo reduce remaining to two')
eq(advice.remainingCounts[26],3,'one public eight bamboo reduces remaining to three')
eq(advice.totalRemaining,5,'remaining total sums waits')
local pictures,counts=0,{}
for _,node in ipairs(scene) do
    if node.role=='wait-tile' then pictures=pictures+1 end
    if node.role=='wait-count' then counts[node.text]=true end
end
eq(pictures,2,'waits displayed as tile images')
check(counts['2장'] and counts['3장'],'each wait image has its remaining count')
-- Hidden information must have no influence on the displayed count.
local before=G.unseenCounts(g,1)
for seat=2,4 do g.seats[seat].hand={{id=999,kind=23,red=true}} end
g.wall={{id=998,kind=26}}; g.deadWall[6]={id=997,kind=23}
local after=G.unseenCounts(g,1)
for kind=1,34 do eq(after[kind],before[kind],'hidden hand/wall/ura independence') end
g.deadWall[5]={id=996,kind=23}
eq(G.unseenCounts(g,1)[23],1,'visible dora indicator counted')
g.pending={tile=g.seats[2].discards[1]}
eq(G.unseenCounts(g,1)[23],1,'pending discard is not counted twice')
g.pending={tile={id=995,kind=23,red=true}}
eq(G.unseenCounts(g,1)[23],0,'new public kan tile counted; red and normal combined')
g.seats[3].melds={{type='pon',tiles={{id=801,kind=26},{id=802,kind=26},{id=803,kind=26}}}}
eq(G.unseenCounts(g,1)[26],0,'exposed meld tiles counted')

g,id,advice,scene=inspect('empty-waits')
eq(advice.remainingCounts[23],0,'exhausted wait shown as zero')
eq(advice.totalRemaining,3,'exhausted wait adds zero to total')
for _,node in ipairs(scene) do if node.role=='wait-tile' and node.tileKind==23 then check(node.dimmed,'exhausted tile dimmed') end end
g,id,advice,scene=inspect('wide-waits')
eq(#advice.waits,13,'kokushi thirteen-sided wait supported')
local ys={}
for _,node in ipairs(scene) do if node.role=='wait-tile' then ys[node.y]=true end end
local rows=0; for _ in pairs(ys) do rows=rows+1 end
eq(rows,2,'wide wait wraps to two rows')

g,id=F.hint('furiten'); advice=G.discardAdvice(g,1,id)
eq(advice.remainingCounts[26],2,'proposed discard remains known, counted once')
check(advice.furiten,'furiten warning preserved')
local revision=g.revision
G.discardAdvice(g,1,id); eq(g.revision,revision,'tooltip advice is read only')
g=F.game({[1]='123456m23455p67s',[4]='147m258p369s1234z'},{turn=4})
local app=M.App.new(3); app.game=g
local current=G.waitAdvice(g,1)
check(current.tenpai and not current.afterDiscard,'current waits available on opponent turn')
for _,node in ipairs(S.build(app)) do if node.role=='own-hand' then
    check(node.waitAdvice and not node.waitAdvice.afterDiscard,'every hand tile can show current waits')
end end
g=F.game({[1]='147m258p369s12345z'})
advice=G.discardAdvice(g,1,g.drawnId)
check(not advice.tenpai,'noten does not produce a wait popup')
check(not S.waitTooltipScene({waitAdvice=advice}),'noten popup omitted')
return checks
