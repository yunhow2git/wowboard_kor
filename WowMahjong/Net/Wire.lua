-- Bounded data-only codec and addon-message framing. Never evaluates received Lua.
local _,M=...
-- VERSION 5: public state is broadcast once to the group and only private
-- hand/options travel by whisper. VERSION 6: board games in rooms.
-- VERSION 7: room chat (whispered to members). VERSION 8: room chat removed;
-- members talk in /party, so all public state is one broadcast again.
-- BURST/RATE mirror the client per-prefix addon-message allowance
-- (10 messages, refilled 1 per second, shared by every chat type/target).
local W={VERSION=8,PREFIX="WMJ4V1",MAX_BYTES=60000,CHUNK=220,BURST=10,RATE=1,MAX_AGE=120}
M.Wire=W
local words={}
for word in ("seats viewer turn revision remaining status phase indicator indicators log roundWind handNumber dealer honba riichiSticks lastDiscard result options discardIds count discards melds score ai wind isDealer riichi riichiTileId hand tempFuriten riichiFuriten furiten hasDrawn drawnId pending source tile kan responded id kind ids label waits forbidden open from calledId addedId type winners revealedHands deltas before after dealerContinues reason winTile tsumo uraIndicators payment liability winnerIndex han fu yaku yakuman base value limit fuDetails name dora ura red yakuHan discardKinds announcements serial finished members ready online host room session state seq epoch paused decision view patch baseSeq command request message error playing lobby discard response end win draw chi pon minkan ankan kakan ron pass start join leave sync ack ping advert discover readyState close action statePacket pub priv privSeq genbutsu beat chatAck actionAck joined chatSubmit pong nonce text sender accepted seat tileId turnDrawn board gameKind boardSide boardDifficulty game rev sides cells history captured castle ep winnerSide scoring dead moves passes check bikjang mode difficulty scoreAgree last side to chess go gomoku janggi mahjong net easy hard mythic south east have privHave"):gmatch("%S+") do words[#words+1]=word end
local wordIds={}; for i,v in ipairs(words) do wordIds[v]=i end
local tiles=M.Tiles.newWall()
function W.copy(v)
    if type(v)~="table" then return v end
    local out={}; for k,x in pairs(v) do out[k]=W.copy(x) end; return out
end
function W.encode(value)
    local out,nodes={},0
    local function put(v,depth)
        nodes=nodes+1; assert(depth<=24 and nodes<=18000,"packet too complex")
        local t=type(v)
        if t=="nil" then out[#out+1]="Z"
        elseif t=="boolean" then out[#out+1]=v and "Y" or "F"
        elseif t=="number" then
            assert(v==v and math.abs(v)<1e15,"invalid number"); out[#out+1]="N"..tostring(v)..";"
        elseif t=="string" then
            assert(not v:find("[%z\1-\8\11\12\14-\31]"),"control byte")
            if wordIds[v] then out[#out+1]="K"..wordIds[v]..":"
            else out[#out+1]="S"..#v..":"..v end
        elseif t=="table" then
            local canonical=tiles[v.id or 0]
            local count=0; for _ in pairs(v) do count=count+1 end
            if canonical and v.kind==canonical.kind and not not v.red==not not canonical.red and count<=3 then
                out[#out+1]="P"..v.id..":"; return
            end
            local array=#v==count
            if array then for i=1,count do if v[i]==nil then array=false; break end end end
            out[#out+1]=(array and "A" or "T")..count..":"
            if array then for i=1,count do put(v[i],depth+1) end
            else
                local keys={}; for k in pairs(v) do assert(type(k)=="string" or type(k)=="number","invalid key"); keys[#keys+1]=k end
                table.sort(keys,function(a,b) return type(a)==type(b) and a<b or type(a)<type(b) end)
                for _,k in ipairs(keys) do put(k,depth+1); put(v[k],depth+1) end
            end
        else error("unsupported packet value") end
    end
    put(value,0); local result=table.concat(out); assert(#result<=W.MAX_BYTES,"packet too large"); return result
end
function W.decode(data)
    if type(data)~="string" or #data>W.MAX_BYTES then return nil,"invalid packet length" end
    local pos,nodes=1,0
    local function count()
        local finish=data:find(":",pos,true); assert(finish and finish-pos<=6,"invalid count")
        local s=data:sub(pos,finish-1); assert(s:match("^%d+$"),"invalid count")
        pos=finish+1; return tonumber(s)
    end
    local function get(depth)
        nodes=nodes+1; assert(nodes<=18000 and depth<=24,"packet too complex")
        local tag=data:sub(pos,pos); pos=pos+1
        if tag=="Z" then return nil elseif tag=="Y" then return true elseif tag=="F" then return false
        elseif tag=="N" then
            local finish=data:find(";",pos,true); assert(finish and finish-pos<=24,"invalid number")
            local v=tonumber(data:sub(pos,finish-1)); assert(v and v==v and math.abs(v)<1e15,"invalid number")
            pos=finish+1; return v
        elseif tag=="K" then return assert(words[count()],"unknown dictionary word")
        elseif tag=="P" then return M.Tiles.copy(assert(tiles[count()],"invalid tile"))
        elseif tag=="S" then
            local n=count(); assert(n<=W.MAX_BYTES and pos+n-1<=#data,"truncated string")
            local s=data:sub(pos,pos+n-1); pos=pos+n; assert(not s:find("[%z\1-\8\11\12\14-\31]"),"control byte"); return s
        elseif tag=="A" or tag=="T" then
            local n=count(); assert(n<=6000,"too many entries"); local out={}
            for i=1,n do
                local k=tag=="A" and i or get(depth+1)
                assert((type(k)=="string" or type(k)=="number") and out[k]==nil,"invalid or duplicate key")
                local v=get(depth+1); assert(v~=nil,"nil table entry"); out[k]=v
            end
            return out
        end
        error("invalid tag")
    end
    local ok,result=pcall(function() local v=get(0); assert(pos==#data+1,"trailing data"); return v end)
    if ok then return result end; return nil,"malformed packet"
end
-- A patch is either a replacement or a set of child changes/removals. Select
-- the smaller encoding so long rivers do not get resent on every response.
-- Patch forms: a bare scalar replaces the value; {false,table} replaces with
-- a table; {true,changed[,removed]} edits a table key by key.
function W.diff(old,new)
    if W.encode(old)==W.encode(new) then return nil end
    if type(new)~="table" then return new end
    local full={false,new}
    if type(old)~="table" then return full end
    local changed,removed={},{}
    for k,v in pairs(new) do local d=W.diff(old[k],v); if d~=nil then changed[k]=d end end -- d may be false
    for k in pairs(old) do if new[k]==nil then removed[#removed+1]=k end end
    -- An empty removal list is omitted: most patches only change keys.
    local patch={true,changed,#removed>0 and removed or nil}
    return #W.encode(patch)<#W.encode(full) and patch or full
end
function W.patch(old,patch,depth)
    depth=depth or 0; assert(depth<24,"invalid patch")
    if type(patch)~="table" then return patch end
    if patch[1]==false then assert(type(patch[2])=="table","invalid patch"); return W.copy(patch[2]) end
    assert(patch[1]==true and type(patch[2])=="table" and (patch[3]==nil or type(patch[3])=="table"),"invalid patch")
    local out=type(old)=="table" and W.copy(old) or {}
    for _,key in ipairs(patch[3] or {}) do out[key]=nil end
    for key,value in pairs(patch[2]) do out[key]=W.patch(out[key],value,depth+1) end
    return out
end
function W.new(send,receive,allowed)
    return {send=send,receive=receive,allowed=allowed,queue={},parts={},clock=0,nextId=0,credit=W.BURST,
        queued={},flushedAt={}}
end
-- opts.prio: control frames jump ahead of bulk state chunks.
-- opts.key: a newer frame with the same key/target replaces an unsent one
-- (acks carry the latest sequence numbers, so older acks are obsolete).
function W.send(w,target,packet,channel,reuseId,opts)
    opts=opts or {}
    local data=W.encode(packet)
    if opts.key then
        for i=#w.queue,1,-1 do
            local q=w.queue[i]
            if q.key==opts.key and q.target==target then
                table.remove(w.queue,i); w.queued[q.id]=(w.queued[q.id] or 1)-1
                if w.queued[q.id]<=0 then w.queued[q.id]=nil end
            end
        end
    end
    if not reuseId then w.nextId=w.nextId+1 end
    local messageId=reuseId or w.nextId
    -- Use the whole 255-byte addon message: size the payload by the longest
    -- header this message can have ("1:<id>:<index>:<count>:").
    local count=math.ceil(#data/W.CHUNK)
    local size
    repeat
        size=255-#("1:"..messageId..":"..count..":"..count..":")
        local needed=math.ceil(#data/size)
        local stable=needed==count
        count=needed
    until stable
    if #w.queue+count>1500 then return false end
    for i=1,count do
        local body="1:"..messageId..":"..i..":"..count..":"..data:sub((i-1)*size+1,i*size)
        assert(#body<=255,"addon message too long")
        w.queue[#w.queue+1]={target=target,channel=channel or "WHISPER",body=body,at=w.clock,id=messageId,key=opts.key,prio=opts.prio}
    end
    w.queued[messageId]=(w.queued[messageId] or 0)+count; w.flushedAt[messageId]=nil
    return messageId
end
-- nil while any chunk of the message is still waiting in the local queue,
-- otherwise the clock time its last chunk left this client.
function W.flushed(w,id)
    if not id or w.queued[id] then return nil end
    return w.flushedAt[id] or 0
end
local function dequeue(w,index)
    local q=table.remove(w.queue,index)
    local left=(w.queued[q.id] or 1)-1
    if left<=0 then w.queued[q.id]=nil; w.flushedAt[q.id]=w.clock else w.queued[q.id]=left end
    return q
end
function W.update(w,dt)
    w.clock=w.clock+dt; w.credit=math.min(W.BURST,w.credit+dt*W.RATE)
    for key,part in pairs(w.parts) do if w.clock-part.at>30 then w.parts[key]=nil end end
    -- Drop whole messages that waited far too long; owners retransmit if needed.
    for i=#w.queue,1,-1 do if w.clock-w.queue[i].at>W.MAX_AGE then dequeue(w,i) end end
    local n=0; for _ in pairs(w.flushedAt) do n=n+1 end
    if n>256 then for id,at in pairs(w.flushedAt) do if w.clock-at>60 then w.flushedAt[id]=nil end end end
    while w.credit>=1 and #w.queue>0 do
        local index=1
        for i,q in ipairs(w.queue) do if q.prio then index=i; break end end
        local q=w.queue[index]
        if w.send(q.target,q.body,q.channel)==false then w.credit=0; break end
        dequeue(w,index); w.credit=w.credit-1
    end
end
function W.receive(w,sender,body,channel)
    if not w.allowed(sender) or type(body)~="string" or #body>255 then return end
    local id,index,total,data=body:match("^1:(%d+):(%d+):(%d+):(.*)$")
    id,index,total=tonumber(id),tonumber(index),tonumber(total)
    if not id or id>1e12 or not total or total<1 or total>273 or index<1 or index>total then return end
    local key=sender..":"..id
    local part=w.parts[key]
    if not part then
        local slots=0; for _ in pairs(w.parts) do slots=slots+1 end
        if slots>=24 then return end
        part={at=w.clock,total=total,count=0,bytes=0,chunks={},channel=channel}; w.parts[key]=part
    end
    if part.total~=total or part.channel~=channel then w.parts[key]=nil; return end
    if part.chunks[index] and part.chunks[index]~=data then w.parts[key]=nil; return end
    -- Expiry counts from the latest chunk: at one frame per second a long
    -- packet may legitimately take tens of seconds to arrive.
    if not part.chunks[index] then part.chunks[index]=data; part.count=part.count+1; part.bytes=part.bytes+#data; part.at=w.clock end
    if part.bytes>W.MAX_BYTES then w.parts[key]=nil; return end
    if part.count==total then
        w.parts[key]=nil
        local packet,err=W.decode(table.concat(part.chunks)); w.lastError=err
        if type(packet)=="table" then w.receive(sender,packet,channel) end
    end
end
