local M=...
local A=M.App
local F=love.filesystem.load('tests/fixtures.lua')(M)
local checks=0
local function check(value,message) checks=checks+1; assert(value,message) end
for theme,pool in pairs(A.aiNamePools) do
    check(#pool==100,'one hundred characters per faction')
    local names={}
    for _,name in ipairs(pool) do check(not names[name],'pool entries are unique'); names[name]=true end
    local seen={}
    for seed=1,350 do
        local app=A.new(seed); app.theme=theme
        local original=M.Wire.encode(app.game)
        local assigned={}
        for seat=1,4 do
            local name=A.aiName(app,seat)
            check(names[name] and not assigned[name],'one distinct faction character per seat')
            assigned[name]=true; seen[name]=true
            check(A.aiName(app,seat)==name,'redraw keeps names')
        end
        check(M.Wire.encode(app.game)==original,'names do not change game or random state')
    end
    for _,name in ipairs(pool) do check(seen[name],'every roster entry can be selected') end
end
local app=A.new(701)
local original=A.aiName(app,2)
app.game=F.result(); A.action(app,'next')
check(A.aiName(app,2)==original,'next hand keeps match identity')
A.action(app,'theme-toggle'); A.action(app,'theme-toggle')
check(A.aiName(app,2)==original,'theme round trip restores names')
A.action(app,'new'); A.action(app,'confirm-new')
check(app.aiNameSeed==app.seed and app.aiNameSeed~=701,'new match gets a new name seed')
-- Remote players see the same physical AI under their rotated viewpoints.
local host,guest=A.new(1),A.new(2)
host.net={room={session='test-room',seat=1}}
guest.net={room={session='test-room',seat=2}}
for seat=1,4 do
    check(A.aiName(host,seat)==A.aiName(guest,M.Perspective.seat(seat,2)),'remote viewpoint preserves AI identity')
    check(A.aiName(guest,seat,true)==A.aiName(host,seat),'lobby uses absolute seat identity')
end
app=A.new(701)
local scene=M.Scene.build(app)
local difficulty=0
for _,node in ipairs(scene) do
    if node.text=='AI (쉬움)' then difficulty=difficulty+1; check(node.y==140,'difficulty stays in table header only') end
end
check(difficulty==1,'difficulty remains visible once')
app.game=F.result()
local labels={}
for _,node in ipairs(M.Scene.build(app)) do if node.text then labels[node.text]=true end end
for seat=2,4 do check(labels[A.aiName(app,seat)],'score cards use the same character names') end
-- Exercise every full name in narrow seat labels, riichi labels and result cards.
local function measure(value,size)
    local units=0
    for char in value:gmatch('[%z\1-\127\194-\244][\128-\191]*') do units=units+(#char==1 and .65 or 1) end
    return units*size
end
for theme,pool in pairs(A.aiNamePools) do
    for _,name in ipairs(pool) do
        app=A.new(701); app.theme=theme; app.measureText=measure
        app.aiNameRosters={[theme..':701']={name,name,name,name}}
        app.game.seats[2].riichi=true; app.game.seats[3].riichi=true
        for _,mode in ipairs({'table','result'}) do
            if mode=='result' then app.game=F.result() end
            local shown=0
            for _,node in ipairs(M.Scene.build(app)) do
                if node.fullName then
                    check(measure(node.text,node.size)<=node.w,'full name fits reserved width')
                    if node.text==name then shown=shown+1 end
                end
            end
            check(shown>=3,'all AI names remain complete in '..mode)
        end
    end
end
return checks
