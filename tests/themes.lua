local M=...
local checks=0
local function check(value,message) checks=checks+1; assert(value,message) end
local app=M.App.new(701)
local game,revision=app.game,app.game.revision
local saved
app.saveTheme=function(value) saved=value end
local function inspect(theme)
    local emblem,toggle,new,close,tableSkin
    local tiles={}
    for _,n in ipairs(M.Scene.build(app)) do
        if n.role=="table-"..theme.."-emblem" then emblem=n end
        if n.action=='theme-toggle' then toggle=n end
        if n.action=='new' then new=n end
        if n.action=='close' then close=n end
        if n.skin=='table' then tableSkin=M.Scene.skinFor(n) end
        if n.type=='tile' then tiles[#tiles+1]={x=n.x,y=n.y,w=n.w,h=n.h,asset=n.asset,rotation=n.rotation} end
    end
    check(emblem and emblem.h==752/3 and emblem.w==emblem.h and emblem.skinTint[4]==.5,'native faction logo uses square bounds and half opacity')
    check(toggle and new and close and toggle.x+toggle.w<new.x and new.x+new.w<close.x,'header controls do not overlap')
    check(tableSkin==(theme=='alliance' and 'alliance-table' or 'table'),'table selects faction material')
    return M.Wire.encode(tiles)
end
check(app.theme=='alliance','new installs start with requested alliance skin')
local original=inspect('alliance')
M.App.action(app,'theme-toggle')
check(app.theme=='horde' and saved=='horde','toggle saves horde selection')
check(inspect('horde')==original,'theme keeps every tile in place')
check(app.game==game and app.game.revision==revision,'theme does not alter game')
M.App.action(app,'theme-toggle')
check(app.theme=='alliance' and saved=='alliance','toggle returns to alliance')
check(inspect('alliance')==original,'round trip preserves layout')
local F=love.filesystem.load('tests/fixtures.lua')(M)
app.game=F.result()
local state=M.App.resultReveal(app); M.App.update(app,1.5)
local elapsed=state.elapsed
M.App.action(app,'theme-toggle')
check(M.App.resultReveal(app)==state and state.elapsed==elapsed,'theme preserves score reveal clock')
app.net={room={host='other'}}
M.App.action(app,'theme-toggle')
check(app.theme=='alliance','guest can change local theme without a host action')
app.net=nil
-- Declaration panels share faction materials and palette, without moving seats.
for _,theme in ipairs({'horde','alliance'}) do
    app.theme=theme; app.game=F.result(); app.announcementGame=app.game
    local colors=M.Scene.colorsFor(app)
    for _,kind in ipairs({'pon','ron','tsumo','draw'}) do
        app.announcement={kind=kind,seats=kind=='draw' and {} or {2},finished=kind~='pon'}
        local panel,label
        for _,node in ipairs(M.Scene.build(app)) do
            if node.role=='announcement-panel' then panel=node end
            if node.role=='announcement-text' then label=node end
        end
        check(panel and M.Scene.skinFor(panel)==(theme=='alliance' and 'alliance-announcement' or 'announcement'),'faction declaration material')
        check(panel.stroke==(kind=='pon' and colors.announcementAccent or colors.accent),'announcement outline uses the theme accent')
        local decoration
        for _,node in ipairs(M.Scene.build(app)) do
            if node.role=='announcement-decoration' then decoration=node end
        end
        check(not decoration,'no additional top strip over the themed panel')
        check(label.color==(kind=='pon' and colors.announcementAccent or colors.accent),'declaration uses theme accent')
        if kind~='draw' then check(panel.x==1064 and panel.y==468 and panel.w==180 and panel.h==96,'seat panel geometry preserved') end
    end
end
return checks
