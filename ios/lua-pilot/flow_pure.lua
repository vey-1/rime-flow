-- Compact read-only index; each hash collision is resolved by exact key.
local function keep(list,c)
    for i,v in ipairs(list) do
        if v.path==c.path and v.start==c.start then
            if v.cost<=c.cost then return end
            table.remove(list,i)
            break
        end
    end
    local i=1
    while list[i] and list[i].cost<=c.cost do i=i+1 end
    if i<=3 then table.insert(list,i,c); list[4]=nil end
end

local function factory(root)
    local file=assert(io.open(root..'/flow.idx','rb'))
    local bytes=file:read('*a')
    file:close()
    local base=65537*4+1
    return function(input)
        local n=#input
        if n==0 or n>64 or input:find('[^a-z]') then return nil end
        local dp={}
        for i=0,n do dp[i]={{},{},{}} end
        dp[0][1][1]={cost=0,en=0,path='',start=0}
        for i=0,n-1 do
            local h=0
            for j=i+1,math.min(i+24,n) do
                h=(h*131+input:byte(j))%65536
                local a,b=string.unpack('<I4I4',bytes,h*4+1)
                if b>a then
                    local bucket=bytes:sub(base+a,base+b-1)
                    local k='\n'..input:sub(i+1,j)..':'
                    local _,pos=bucket:find(k,1,true)
                    if pos then
                        local z,e,w=bucket:match('(%d+):(%d+):([A-Za-z]*)',pos+1)
                        z,e=tonumber(z)/1000,tonumber(e)/1000
                        for st,list in ipairs(dp[i]) do
                            for _,v in ipairs(list) do
                                if z>0 then
                                    local sw=st==3 and 3 or 0
                                    keep(dp[j][st==1 and 1 or 2],{cost=v.cost+z+sw,
                                        en=v.en+sw,path=v.path,start=v.start})
                                end
                                if e>0 then
                                    local fee=e+((st~=3 and i>0) and 3 or 0)
                                    local p=v.path
                                    if i>v.start then p=p..'\tP:'..v.start..':'..i end
                                    keep(dp[j][3],{cost=v.cost+fee,en=v.en+fee,
                                        path=p..'\tE:'..w,start=j})
                                end
                            end
                        end
                    end
                end
            end
        end
        local pure=dp[n][1][1]
        local best={}
        for st=2,3 do
            for _,v in ipairs(dp[n][st]) do
                if v.start<n then v.path=v.path..'\tP:'..v.start..':'..n end
                keep(best,v)
            end
        end
        local lines={}
        for _,v in ipairs(best) do
            local margin=v.cost-(pure and pure.cost or 1000)
            if margin<4 then
                lines[#lines+1]=string.format('%.3f\t%.3f%s\n',margin,v.en,v.path)
            end
        end
        if #lines>0 then return table.concat(lines) end
    end
end
return factory
