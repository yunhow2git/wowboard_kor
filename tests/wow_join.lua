-- Full room handshake through two independent WoW API adapters, including
-- the short sender names that the pure protocol harness cannot reproduce.
local M=...
local checks=0
local function check(v,message) checks=checks+1; assert(v,message) end
for _,scenario in ipairs({'same-realm','cross-realm-short','cross-realm-full'}) do
    local people={{'방장','아즈샤라'},{'참가자',scenario=='same-realm' and '아즈샤라' or '하이잘'}}
    local clients,frames,queue={},{},{}
    local function full(i) return people[i][1]..'-'..people[i][2] end
    for i=1,2 do
        local index=i
        local isolated={}; for k,v in pairs(M) do isolated[k]=v end
        local env=setmetatable({},{__index=_G})
        env.Enum={RegisterAddonMessagePrefixResult={Success=0},SendAddonMessageResult={Success=0,TargetOffline=12}}
        env.LE_PARTY_CATEGORY_INSTANCE=2
        env.GetNormalizedRealmName=function() return people[index][2] end
        env.UnitFullName=function(unit)
            if unit=='player' then return unpack(people[index]) end
            if unit=='party1' then return unpack(people[3-index]) end
        end
        env.IsInGroup=function(category) return category~=2 end
        env.IsInRaid=function() return false end
        env.C_ChatInfo={RegisterAddonMessagePrefix=function() return 0 end,
            SendAddonMessage=function(prefix,body,channel,target)
                local receiver=3-index
                if channel=='WHISPER' then
                    local expected=people[index][2]==people[receiver][2] and people[receiver][1] or full(receiver)
                    if target~=expected then return 12 end
                else check(channel=='PARTY','discovery stays in regular party') end
                queue[#queue+1]={receiver=receiver,sender=index,prefix=prefix,body=body,channel=channel}
                return 0
            end}
        env.CreateFrame=function()
            local frame={scripts={}}
            function frame:RegisterEvent() end
            function frame:SetScript(event,fn) self.scripts[event]=fn end
            frames[index]=frame; return frame
        end
        local chunk=assert(love.filesystem.load('WowMahjong/Net/WoW.lua'))
        setfenv(chunk,env)('WowMahjong',isolated)
        clients[index]=M.App.new(600+index)
        isolated.WoWNetwork.attach(clients[index],function() end)
    end
    local function pump(seconds)
        for _=1,math.ceil(seconds/.05) do
            for _,frame in ipairs(frames) do frame.scripts.OnUpdate(frame,.05) end
            local incoming=queue; queue={}
            for _,p in ipairs(incoming) do
                local sender=scenario=='cross-realm-full' and full(p.sender) or people[p.sender][1]
                local frame=frames[p.receiver]
                frame.scripts.OnEvent(frame,'CHAT_MSG_ADDON',p.prefix,p.body,p.channel,sender)
            end
        end
    end
    M.App.action(clients[1],'mp-host')
    M.App.action(clients[2],'mp-find'); pump(2)
    check(clients[2].net.rooms[full(1)],scenario..': room discovered')
    local join
    for _,node in ipairs(M.Scene.build(clients[2])) do if node.action=='mp-join:'..full(1) then join=node.action end end
    -- The find action is also available from slash commands; open its page.
    if not join then M.App.action(clients[2],'mp-open'); pump(1) end
    for _,node in ipairs(M.Scene.build(clients[2])) do if node.action=='mp-join:'..full(1) then join=node.action end end
    check(join,scenario..': join button exists')
    M.App.action(clients[2],join); pump(6)
    local room=clients[2].net.room
    check(room and room.members[2] and room.members[2].name==full(2),scenario..': initial lobby synchronized')
    M.App.action(clients[2],'mp-ready'); pump(4)
    check(clients[1].net.room.members[2].ready,scenario..': ready reaches host')
    M.App.action(clients[1],'mp-start'); pump(8)
    check(clients[2].netView and clients[2].netView.status=='playing',scenario..': private hand received')
    check(not clients[1].net.lastProtocolError and not clients[2].net.lastProtocolError,scenario..': no protocol errors')
end
return checks
