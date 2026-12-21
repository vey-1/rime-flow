local t=os.clock()
local split
if rust_loader then split=assert(rust_loader('private'))
else split=assert(dofile('target/pure/lua/flow_pure.lua')('target/pure/mixed-input')) end
collectgarbage()
print('load_ms',1000*(os.clock()-t),'lua_KiB',collectgarbage('count'))
for s in io.lines('target/pure/inputs') do
    local x=split(s) or ''
    print(s,x:match('^[^\n]*'))
end
assert(not split(('a'):rep(65)))
local line='yongpythonxiegjiaobenbazhgeapiceyixia'
local times={}
for r=1,3 do
    for n=1,#line do
        local start=os.clock()
        split(line:sub(1,n))
        times[#times+1]=1000*(os.clock()-start)
    end
end
table.sort(times)
print('timing',#times,times[math.ceil(#times*.95)],times[#times],collectgarbage('count'))
