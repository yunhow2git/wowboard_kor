-- WoW-only transport. Private state is sent by WHISPER, never to the party.
local _,M=...
M.WoWNetwork={}
function M.WoWNetwork.attach(app,changed)
    if not C_ChatInfo or not C_ChatInfo.RegisterAddonMessagePrefix or not C_ChatInfo.SendAddonMessage or not UnitFullName then return end
    local function full(unit)
        local name,realm=UnitFullName(unit)
        if not name then return end
        return name.."-"..((realm and realm~="" and realm or GetNormalizedRealmName()):gsub("%s+",""))
    end
    local id=full("player"); if not id then return end
    local roster,shortNames={},{}
    local function key(name) return name:gsub("%s+",""):lower() end
    local function refresh()
        roster={}; shortNames={}
        local function add(name)
            if not name then return end
            roster[key(name)]=name
            local short=key(name:match("^([^-]+)"))
            if shortNames[short]==nil then shortNames[short]=name
            elseif shortNames[short]~=name then shortNames[short]=false end
        end
        add(id)
        for _,prefix in ipairs({"party","raid"}) do
            for i=1,(prefix=="party" and 4 or 40) do add(full(prefix..i)) end
        end
    end
    local function resolve(name)
        if type(name)~="string" then return end
        -- Some addon events omit the realm, including cross-realm party
        -- members. Resolve only unique roster names; never guess a realm.
        if not name:find("-",1,true) then return shortNames[key(name)] or nil end
        return roster[key(name)]
    end
    refresh()
    local ok,result=pcall(C_ChatInfo.RegisterAddonMessagePrefix,M.Wire.PREFIX)
    local registered=Enum and Enum.RegisterAddonMessagePrefixResult and Enum.RegisterAddonMessagePrefixResult.Success
    local duplicate=Enum and Enum.RegisterAddonMessagePrefixResult and Enum.RegisterAddonMessagePrefixResult.DuplicatePrefix
    if not ok or result==false or (registered and type(result)=="number" and result~=registered and result~=duplicate) then
        app.message="멀티플레이 통신을 등록하지 못했습니다."; return
    end
    local io={id=id,member=function(name) return resolve(name)~=nil end,seed=function() return math.random(1,2147483646) end}
    io.channel=function()
        if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return nil end
        if IsInRaid and IsInRaid() then return "RAID" end
        if IsInGroup and IsInGroup() then return "PARTY" end
    end
    local net
    local function sendError(value)
        if not net then return end
        local label=tostring(value)
        for name,code in pairs(Enum and Enum.SendAddonMessageResult or {}) do if code==value then label=name; break end end
        local message="통신 전송 실패 ("..label..") · 파티와 연결 상태를 확인하세요."
        if value==(Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.AddOnMessageLockdown) then
            message="와우가 애드온 통신을 제한하고 있습니다. 제한이 해제된 뒤 다시 시도하세요."
        end
        if net.transportError~=message then net.transportError=message; net.dirty=true end
    end
    io.send=function(target,body,channel)
        if target and not resolve(target) then return true end -- departed member: drop obsolete queued frames
        if target then
            target=resolve(target)
            local name,realm=target:match("^([^-]+)%-(.+)$")
            if key(realm)==key(GetNormalizedRealmName()) then target=name end
        end
        local sent,value=pcall(C_ChatInfo.SendAddonMessage,M.Wire.PREFIX,body,channel,target)
        if not sent then sendError("API 오류"); return false end
        local success=Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success or 0
        local accepted=value==nil or value==true or value==success
        if accepted then
            if net and net.transportError then net.transportError=nil; net.dirty=true end
        else sendError(value) end
        return accepted
    end
    net=M.Multiplayer.attach(app,io)
    local frame=CreateFrame("Frame")
    frame:RegisterEvent("CHAT_MSG_ADDON"); frame:RegisterEvent("GROUP_ROSTER_UPDATE"); frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:SetScript("OnEvent",function(_,event,prefix,body,channel,sender)
        if event~="CHAT_MSG_ADDON" then refresh(); return end
        if prefix~=M.Wire.PREFIX then return end
        local name=resolve(sender)
        if not name then refresh(); name=resolve(sender) end
        if name then M.Wire.receive(net.wire,name,body,channel) end
    end)
    -- A hidden game window must not disconnect the room or stop its host.
    frame:SetScript("OnUpdate",function(_,dt)
        if app.net.room or app.page=="multiplayer" then
            if M.App.update(app,dt) then changed() end
        else
            local dirty=M.Multiplayer.update(app,dt)
            if dirty then changed() end
        end
    end)
    net.frame=frame
end
