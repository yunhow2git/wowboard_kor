-- Exercise the actual WoW transport entry point with API return enums/events.
local M=...
local checks=0
local function check(v,m) checks=checks+1; assert(v,m) end
local isolated={}; for k,v in pairs(M) do isolated[k]=v end
local sent,frames={},{}
local units={player={'방장','아즈샤라'},party1={'참가자','아즈샤라'}}
local registerResult,sendResult,grouped,instance,raid=1,0,true,false,false
local env=setmetatable({},{__index=_G})
env.Enum={RegisterAddonMessagePrefixResult={Success=0,DuplicatePrefix=1},SendAddonMessageResult={Success=0}}
env.LE_PARTY_CATEGORY_INSTANCE=2
env.GetNormalizedRealmName=function() return '아즈샤라' end
env.UnitFullName=function(unit) if units[unit] then return unpack(units[unit]) end end
env.IsInGroup=function(category) return category==2 and instance or category==nil and grouped end
env.IsInRaid=function() return raid end
env.C_ChatInfo={
    RegisterAddonMessagePrefix=function(prefix) check(prefix==M.Wire.PREFIX,'register expected prefix'); return registerResult end,
    SendAddonMessage=function(prefix,body,channel,target)
        sent[#sent+1]={prefix=prefix,body=body,channel=channel,target=target}
        return sendResult
    end,
}
env.CreateFrame=function()
    local frame={events={},scripts={}}
    function frame:RegisterEvent(event) self.events[event]=true end
    function frame:SetScript(event,callback) self.scripts[event]=callback end
    frames[#frames+1]=frame; return frame
end
local chunk=assert(love.filesystem.load('WowMahjong/Net/WoW.lua'))
setfenv(chunk,env)('WowMahjong',isolated)
local app=M.App.new(91); local renders=0
isolated.WoWNetwork.attach(app,function() renders=renders+1 end)
check(app.net~=nil,'duplicate registered prefix is valid')
local n,frame=app.net,app.net.frame
check(frame.events.CHAT_MSG_ADDON and frame.events.GROUP_ROSTER_UPDATE,'transport registers required events')
check(n.io.channel()=='PARTY','regular party channel')
raid=true; check(n.io.channel()=='RAID','raid channel'); raid=false
instance=true; check(n.io.channel()==nil,'instance-only groups excluded'); instance=false
check(n.io.member('참가자'),'same realm names canonicalized')
check(not n.io.member('외부인-아즈샤라'),'outsiders excluded')
local function tick(dt) frame.scripts.OnUpdate(frame,dt) end
M.App.action(app,'mp-host'); tick(1)
check(#sent>0 and sent[1].channel=='PARTY','room discovery uses party channel')
check(n.clock==1,'dedicated frame advances network once')
M.App.update(app,1,true); check(n.clock==1,'UI update can skip network clock')
local packet={kind='join',version=M.Wire.VERSION,session=n.room.session}
local body='1:100:1:1:'..M.Wire.encode(packet)
frame.scripts.OnEvent(frame,'CHAT_MSG_ADDON',M.Wire.PREFIX,body,'WHISPER','외부인')
check(not n.room.members[2].name,'outsider event is rejected')
frame.scripts.OnEvent(frame,'CHAT_MSG_ADDON','UNRELATED',body,'WHISPER','참가자')
check(not n.room.members[2].name,'other addon prefix ignored')
frame.scripts.OnEvent(frame,'CHAT_MSG_ADDON',M.Wire.PREFIX,body,'WHISPER','참가자')
check(n.room.members[2].name=='참가자-아즈샤라','incoming sender is fully qualified')
sendResult=3; tick(.2); local queued=#n.wire.queue
check(queued>0,'throttle leaves frames queued')
sendResult=0; tick(1); check(#n.wire.queue<queued,'successful enum flushes retry queue')
local whispers=0
for _,p in ipairs(sent) do
    check(#p.body<=255,'native message byte limit')
    if p.channel=='WHISPER' then whispers=whispers+1; check(p.target=='참가자','same-realm state uses a local whisper target') end
end
check(whispers>0,'private snapshot transmitted')
check(not n.transportError,'successful sends clear transport error')
sendResult=12; check(not n.io.send('참가자-아즈샤라','retry','WHISPER'),'offline failure retries')
check(n.transportError and n.transportError:find('12'),'send failure is visible instead of silently timing out')
sendResult=0; n.io.send('참가자-아즈샤라','retry','WHISPER')
check(not n.transportError,'recovery clears failure notice')
units.party2={'다른서버','하이 잘'}
frame.scripts.OnEvent(frame,'GROUP_ROSTER_UPDATE')
check(n.io.member('다른서버'),'unqualified cross-realm sender resolves through roster')
check(n.io.member('다른서버-하이잘'),'normalized cross-realm sender resolves')
n.io.send('다른서버-하이잘','private','WHISPER')
check(sent[#sent].target=='다른서버-하이잘','cross-realm whisper retains realm')
units.party3={'참가자','하이잘'}
frame.scripts.OnEvent(frame,'GROUP_ROSTER_UPDATE')
check(not n.io.member('참가자'),'ambiguous short names are not assigned to the wrong seat')
check(n.io.member('참가자-아즈샤라') and n.io.member('참가자-하이잘'),'qualified duplicate names remain distinct')
units.party2=nil; units.party3=nil
-- No root window is present or visible in this harness: the transport frame
-- must still run and notice departed participants without UI OnUpdate.
units.party1=nil; frame.scripts.OnEvent(frame,'GROUP_ROSTER_UPDATE'); tick(1)
check(not n.room.members[2].online and app.paused,'hidden window still notices disconnect and pauses')
check(renders>0,'state changes invalidate visible UI through callback')
local before=#sent
check(n.io.send('참가자-아즈샤라','old','WHISPER')==true and #sent==before,'departed target drops obsolete frames')
registerResult=2; local failed=M.App.new(92); isolated.WoWNetwork.attach(failed,function() end)
check(not failed.net and failed.message:find('등록'),'prefix registration failure is visible')
registerResult=true; local legacy=M.App.new(93); isolated.WoWNetwork.attach(legacy,function() end)
check(legacy.net~=nil,'legacy boolean registration supported')
sendResult=true; check(legacy.net.io.send(nil,'hello','PARTY'),'legacy boolean send supported')
return checks
