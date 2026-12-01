-- Pure Lua riichi hand analysis and scoring. See RULES.md for table options.
local _, M = ...
M.Rules = {}
local R = M.Rules
local function copy(a) local b = {}; for k,v in pairs(a) do b[k]=v end; return b end
local function rank(k) return (k-1)%9+1 end
local function terminal(k) return k>27 or rank(k)==1 or rank(k)==9 end
local function suitedTerminal(k) return k<=27 and (rank(k)==1 or rank(k)==9) end
R.terminal = terminal
function R.counts(hand)
    local c = {}; for k=1,34 do c[k]=0 end
    for _,t in ipairs(hand) do c[t.kind]=c[t.kind]+1 end
    return c
end
function R.closed(melds)
    for _,m in ipairs(melds or {}) do if m.open then return false end end
    return true
end
local orphans = {1,9,10,18,19,27,28,29,30,31,32,33,34}
function R.shapes(hand, melds)
    melds = melds or {}
    if #hand ~= 14-3*#melds then return {} end
    local c, out = R.counts(hand), {}
    local physical = copy(c)
    for _,m in ipairs(melds) do for _,t in ipairs(m.tiles) do physical[t.kind]=physical[t.kind]+1 end end
    for k=1,34 do if physical[k]>4 then return {} end end
    if #melds==0 then
        local pairs=0; for k=1,34 do if c[k]==2 then pairs=pairs+1 end end
        if pairs==7 then out[#out+1]={special="chiitoi"} end
        local unique, pair=0,false
        for _,k in ipairs(orphans) do if c[k]>0 then unique=unique+1 end; if c[k]==2 then pair=true end end
        if unique==13 and pair then out[#out+1]={special="kokushi"} end
    end
    local groups={}
    local function search()
        local k; for i=1,34 do if c[i]>0 then k=i; break end end
        if not k then
            local g={}; for i,v in ipairs(groups) do g[i]=copy(v) end
            out[#out+1]={pair=groups.pair, groups=g}; return
        end
        if #groups >= 4-#melds then return end
        if c[k]>=3 then
            c[k]=c[k]-3; groups[#groups+1]={kind=k, type="triplet"}; search()
            groups[#groups]=nil; c[k]=c[k]+3
        end
        if k<=27 and rank(k)<=7 and c[k+1]>0 and c[k+2]>0 then
            c[k],c[k+1],c[k+2]=c[k]-1,c[k+1]-1,c[k+2]-1
            groups[#groups+1]={kind=k, type="sequence"}; search(); groups[#groups]=nil
            c[k],c[k+1],c[k+2]=c[k]+1,c[k+1]+1,c[k+2]+1
        end
    end
    for k=1,34 do
        if c[k]>=2 then c[k]=c[k]-2; groups.pair=k; search(); c[k]=c[k]+2 end
    end
    return out
end
function R.waits(hand, melds)
    melds=melds or {}
    if #hand~=13-3*#melds then return {} end
    local c=R.counts(hand)
    for _,m in ipairs(melds) do for _,t in ipairs(m.tiles) do c[t.kind]=c[t.kind]+1 end end
    local h={}; for i,t in ipairs(hand) do h[i]=t end
    local result={}
    for k=1,34 do
        if c[k]<4 then
            h[#hand+1]={kind=k}
            if #R.shapes(h,melds)>0 then result[#result+1]=k end
        end
    end
    return result
end
function R.shanten(hand, melds)
    melds=melds or {}
    local c=R.counts(hand)
    local best=8
    local function walk(start, sets, pairs, partial)
        while start<=34 and c[start]==0 do start=start+1 end
        if start>34 then
            local blocks=math.min(partial,4-sets-#melds)
            best=math.min(best,8-2*(sets+#melds)-blocks-pairs); return
        end
        local k=start
        if c[k]>=3 then c[k]=c[k]-3; walk(k,sets+1,pairs,partial); c[k]=c[k]+3 end
        if k<=27 and rank(k)<=7 and c[k+1]>0 and c[k+2]>0 then
            c[k],c[k+1],c[k+2]=c[k]-1,c[k+1]-1,c[k+2]-1
            walk(k,sets+1,pairs,partial)
            c[k],c[k+1],c[k+2]=c[k]+1,c[k+1]+1,c[k+2]+1
        end
        if c[k]>=2 then
            c[k]=c[k]-2
            if pairs==0 then walk(k,sets,1,partial) end
            walk(k,sets,pairs,partial+1); c[k]=c[k]+2
        end
        if k<=27 then
            for d=1,2 do if rank(k)+d<=9 and c[k+d]>0 then
                c[k],c[k+d]=c[k]-1,c[k+d]-1; walk(k,sets,pairs,partial+1)
                c[k],c[k+d]=c[k]+1,c[k+d]+1
            end end
        end
        c[k]=c[k]-1; walk(k,sets,pairs,partial); c[k]=c[k]+1
    end
    walk(1,0,0,0)
    if #melds==0 then
        local pairs,unique,ou,op=0,0,0,0
        for k=1,34 do if c[k]>0 then unique=unique+1 end; if c[k]>=2 then pairs=pairs+1 end end
        for _,k in ipairs(orphans) do if c[k]>0 then ou=ou+1 end; if c[k]>1 then op=1 end end
        best=math.min(best,6-pairs+math.max(0,7-unique),13-ou-op)
    end
    return best
end
function R.doraKind(k)
    if k<=27 then return k-rank(k)+(rank(k)%9)+1 end
    if k<=31 then return 28+(k-28+1)%4 end
    return 32+(k-32+1)%3
end
function R.basePoints(han,fu,yakuman)
    if yakuman and yakuman>0 then return 8000*yakuman, yakuman>1 and (yakuman.."배 역만") or "역만" end
    if han>=13 then return 8000,"헤아림 역만" end
    if han>=11 then return 6000,"삼배만" end
    if han>=8 then return 4000,"배만" end
    if han>=6 then return 3000,"하네만" end
    local base=fu*2^(han+2)
    if han>=5 or base>=2000 then return 2000,"만관" end
    return base,nil
end
local function round100(n) return math.ceil(n/100)*100 end
function R.payments(score, winner, dealer, from, honba, liability)
    local delta={0,0,0,0}; honba=honba or 0
    if from then
        local n=round100(score.base*(winner==dealer and 6 or 4))+honba*300
        delta[from]=-n; delta[winner]=n
    else
        for seat=1,4 do if seat~=winner then
            local n=round100(score.base*((winner==dealer or seat==dealer) and 2 or 1))+honba*100
            delta[seat]=-n; delta[winner]=delta[winner]+n
        end end
    end
    if liability and (score.yakuman or 0)>0 then
        local liableCount,lastLiable=0,nil
        for _,y in ipairs(score.yaku or {}) do
            local liable=liability[y.name]
            if liable and y.yakuman then
                local part={base=8000*y.yakuman}
                local ordinary=R.payments(part,winner,dealer,from,0)
                for i=1,4 do delta[i]=delta[i]-ordinary[i] end
                local total=ordinary[winner]
                delta[winner]=delta[winner]+total
                if from then
                    delta[from]=delta[from]-total/2; delta[liable]=delta[liable]-total/2
                else delta[liable]=delta[liable]-total end
                liableCount=liableCount+y.yakuman; lastLiable=liable
            end
        end
        if not from and liableCount==score.yakuman then
            -- If all yakuman are liable, that payer also pays all honba.
            for i=1,4 do if i~=winner then delta[i]=delta[i]+honba*100 end end
            delta[lastLiable]=delta[lastLiable]-honba*300
        end
    end
    return delta
end
function R.score(hand, melds, ctx)
    melds,ctx=melds or {},ctx or {}
    local shapes=R.shapes(hand,melds)
    if #shapes==0 then return nil,"화료 형태가 아닙니다." end
    local closed=R.closed(melds)
    local all={}; for _,t in ipairs(hand) do all[#all+1]=t end
    for _,m in ipairs(melds) do for _,t in ipairs(m.tiles) do all[#all+1]=t end end
    local best
    local function evaluate(shape, winGroup)
        local yaku,han,ym={},0,0
        local function add(name,value,limit)
            if limit then ym=ym+value; yaku[#yaku+1]={name=name,yakuman=value}
            else han=han+value; yaku[#yaku+1]={name=name,han=value} end
        end
        local groups={}
        for i,g in ipairs(shape.groups or {}) do
            local t=copy(g); t.open=not ctx.tsumo and winGroup==i and t.type=="triplet"
            groups[#groups+1]=t
        end
        for _,m in ipairs(melds) do
            local k=35; for _,t in ipairs(m.tiles) do k=math.min(k,t.kind) end
            groups[#groups+1]={kind=k,type=m.type=="chi" and "sequence" or "triplet",open=m.open,kan=#m.tiles==4}
        end
        local allSimple,allTerminal,allHonor,allGreen,allOutside=true,true,true,true,true
        local suits,hasHonor={},false
        local green={[20]=true,[21]=true,[22]=true,[24]=true,[26]=true,[33]=true}
        for _,t in ipairs(all) do
            local k=t.kind
            if terminal(k) then allSimple=false end
            if not suitedTerminal(k) then allTerminal=false end
            if k<=27 then allHonor=false; suits[math.floor((k-1)/9)+1]=true else hasHonor=true end
            if not green[k] then allGreen=false end
            if not terminal(k) then allOutside=false end
        end
        local suitCount=0; for _ in pairs(suits) do suitCount=suitCount+1 end
        local trips,seqs,concealed,kans,dragons,windTrips=0,0,0,0,0,0
        local seqCount,tripCount={},{}
        local outsideGroups=shape.pair and terminal(shape.pair)
        for _,g in ipairs(groups) do
            if g.type=="sequence" then
                seqs=seqs+1; seqCount[g.kind]=(seqCount[g.kind] or 0)+1
                if rank(g.kind)~=1 and rank(g.kind)~=7 then outsideGroups=false end
            else
                trips=trips+1; tripCount[g.kind]=true
                if not g.open then concealed=concealed+1 end
                if g.kan then kans=kans+1 end
                if g.kind>=32 then dragons=dragons+1 elseif g.kind>=28 then windTrips=windTrips+1 end
                if not terminal(g.kind) then outsideGroups=false end
            end
        end
        if shape.special=="kokushi" then add("국사무쌍",1,true) end
        if concealed==4 and (ctx.tsumo or winGroup==0) then add("사암각",1,true) end
        if dragons==3 then add("대삼원",1,true) end
        if windTrips==4 then add("대사희",1,true)
        elseif windTrips==3 and shape.pair and shape.pair>=28 and shape.pair<=31 then add("소사희",1,true) end
        if allHonor then add("자일색",1,true) end
        if allTerminal then add("청로두",1,true) end
        if allGreen then add("녹일색",1,true) end
        if kans==4 then add("사공자",1,true) end
        if closed and #melds==0 and suitCount==1 and not hasHonor then
            local c=R.counts(hand); local start
            for s in pairs(suits) do start=(s-1)*9+1 end
            local nine=c[start]>=3 and c[start+8]>=3
            for k=start+1,start+7 do if c[k]<1 then nine=false end end
            if nine then add("구련보등",1,true) end
        end
        if ctx.firstTurn and ctx.tsumo and closed then add(ctx.dealer and "천화" or "지화",1,true) end
        if ctx.riichi and closed then add(ctx.doubleRiichi and "더블 리치" or "리치",ctx.doubleRiichi and 2 or 1) end
        if ctx.ippatsu and ctx.riichi then add("일발",1) end
        if closed and ctx.tsumo then add("멘젠쯔모",1) end
        if ctx.rinshan and ctx.tsumo then add("영상개화",1) end
        if ctx.chankan and not ctx.tsumo then add("창깡",1) end
        if ctx.lastTile and not ctx.rinshan and not ctx.chankan then add(ctx.tsumo and "해저로월" or "하저로어",1) end
        if allSimple then add("탕야오",1) end
        if shape.special=="chiitoi" then add("치또이츠",2) end
        local pairFu=0
        if shape.pair then
            if shape.pair>=32 then pairFu=pairFu+2 end
            if shape.pair==27+(ctx.seatWind or 1) then pairFu=pairFu+2 end
            if shape.pair==27+(ctx.roundWind or 1) then pairFu=pairFu+2 end
        end
        local waitFu=winGroup==0 and 2 or 0
        local winning=shape.groups and shape.groups[winGroup]
        if winning and winning.type=="sequence" then
            local offset=(ctx.winKind or 0)-winning.kind
            if offset==1 or (rank(winning.kind)==1 and offset==2) or (rank(winning.kind)==7 and offset==0) then waitFu=2 end
        end
        local pinfu=closed and seqs==4 and pairFu==0 and waitFu==0
        if pinfu then add("핑후",1) end
        if closed then
            local doubles=0; for _,n in pairs(seqCount) do doubles=doubles+math.floor(n/2) end
            if doubles>=2 then add("량페코",3) elseif doubles==1 then add("이페코",1) end
        end
        for k=32,34 do if tripCount[k] then add(({"역패 · 백","역패 · 발","역패 · 중"})[k-31],1) end end
        if tripCount[27+(ctx.seatWind or 1)] then add("자풍패",1) end
        if tripCount[27+(ctx.roundWind or 1)] then add("장풍패",1) end
        if trips==4 then add("또이또이",2) end
        if concealed>=3 then add("삼암각",2) end
        if kans>=3 then add("삼공자",2) end
        if dragons==2 and shape.pair and shape.pair>=32 then add("소삼원",2) end
        for k=1,7 do if seqCount[k] and seqCount[k+9] and seqCount[k+18] then add("삼색동순",closed and 2 or 1); break end end
        for k=1,9 do if tripCount[k] and tripCount[k+9] and tripCount[k+18] then add("삼색동각",2); break end end
        for k=1,19,9 do if seqCount[k] and seqCount[k+3] and seqCount[k+6] then add("일기통관",closed and 2 or 1); break end end
        if allOutside then add("혼노두",2)
        elseif outsideGroups and seqs>0 then add(hasHonor and "찬타" or "준찬타",hasHonor and (closed and 2 or 1) or (closed and 3 or 2)) end
        if suitCount==1 then add(hasHonor and "혼일색" or "청일색",hasHonor and (closed and 3 or 2) or (closed and 6 or 5)) end
        if han==0 and ym==0 then return end -- Dora never supplies the required yaku.
        local yakuhan=han
        local dora,ura,red=0,0,0
        for _,t in ipairs(all) do
            if t.red then red=red+1 end
            for _,d in ipairs(ctx.indicators or {}) do if t.kind==R.doraKind(d.kind) then dora=dora+1 end end
            if ctx.riichi then for _,d in ipairs(ctx.uraIndicators or {}) do if t.kind==R.doraKind(d.kind) then ura=ura+1 end end end
        end
        if ym>0 then
            local limits={}; for _,y in ipairs(yaku) do if y.yakuman then limits[#limits+1]=y end end
            yaku=limits; han=0
        else
            if dora>0 then add("도라",dora) end
            if red>0 then add("적도라",red) end
            if ura>0 then add("우라도라",ura) end
        end
        local fu,details=20,{{name="기본",fu=20}}
        local function addFu(name,n) if n>0 then fu=fu+n; details[#details+1]={name=name,fu=n} end end
        if shape.special=="chiitoi" then fu=25; details={{name="치또이츠 고정",fu=25}}
        elseif shape.special=="kokushi" or ym>0 then fu=0; details={}
        elseif pinfu and ctx.tsumo then details={{name="핑후 쯔모",fu=20}}
        else
            if closed and not ctx.tsumo then addFu("멘젠 론",10) end
            if ctx.tsumo then addFu("쯔모",2) end
            addFu("역패 머리",pairFu); addFu("대기 형태",waitFu)
            for _,g in ipairs(groups) do if g.type=="triplet" then
                local f=2*(g.open and 1 or 2)*(terminal(g.kind) and 2 or 1)*(g.kan and 4 or 1)
                addFu((g.kan and "깡" or "각자")..(g.open and " · 공개" or " · 암각"),f)
            end end
            if not closed and not ctx.tsumo and fu==20 then addFu("부로 론 최소부",10) end
            fu=math.ceil(fu/10)*10
        end
        local base,limit=R.basePoints(han,fu,ym)
        local score={han=han,yakuHan=yakuhan,fu=fu,fuDetails=details,yaku=yaku,yakuman=ym,base=base,limit=limit,dora=dora,ura=ura,red=red}
        local payer
        if not ctx.tsumo then payer=3 end
        local payments=R.payments(score,ctx.dealer and 1 or 2,1,payer,0)
        local value=payments[ctx.dealer and 1 or 2]
        if not best or value>best.value or (value==best.value and han>best.han) then score.value=value; best=score end
    end
    for _,shape in ipairs(shapes) do
        if shape.special then evaluate(shape,-1)
        else
            if shape.pair==ctx.winKind then evaluate(shape,0) end
            for i,g in ipairs(shape.groups) do
                if g.kind==ctx.winKind or (g.type=="sequence" and ctx.winKind and ctx.winKind>=g.kind and ctx.winKind<=g.kind+2) then evaluate(shape,i) end
            end
        end
    end
    if best then return best end
    return nil,"역이 없습니다. 도라만으로는 화료할 수 없습니다."
end
