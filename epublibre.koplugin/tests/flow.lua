package.loaded["libs/libkoreader-lfs"]=require("lfs")
-- Uses a temporary fake aria2c. Run from the plugin folder on a desktop.
local fs=require("lfs")
local path=assert(arg[1]).."/"
local function put(name,s)
    local f=assert(io.open(path..name,"wb"))
    f:write(s)
    f:close()
end
local h=string.rep("a",40)
local n=assert(fs.attributes(path.."fixture.epub","size"))
put("aria2c",[=[#!/bin/sh
case "$*" in
 *metadata-only*)
 printf 'd4:infod4:name6:a.epub6:lengthi]=]..n..[=[eee' > ]=]..h..[=[.torrent
 ;;
 *)
 echo '1MiB/2MiB(50%)'
 sleep 2
 cp ../fixture.epub book.epub
 ;;
esac
]=])
os.execute("chmod +x "..path.."aria2c")
local tick
local ui={scheduleIn=function(_,_,fn) tick=fn end}
local start=dofile("services/transfers.lua")(path,dofile("core/validate.lua"),ui,path,function() return true end)
local function test(stop,bad)
    local events={}
    local cancel=start(h,function(stage,v)
        events[stage]=v or true
        if stage=="error" and not bad then error(v) end
    end)
    for i=1,40 do
        if not tick then break end
        os.execute("sleep 0.3")
        local fn=tick
        tick=nil
        fn()
        if stop and events.download==50 and not events.stopped then assert(cancel()) events.stopped=true end
    end
    assert(events.metadata and events.download==50)
    if bad then assert(events.error and not events.done)
    elseif stop then assert(events.cancelled and not events.done)
    else assert(events.checking and fs.attributes(events.done)) end
end
test(false)
test(true)
put("fixture.epub","incomplete")
test(false,true)
print("Completion, cancellation, incomplete file OK")
local probe="01c137287d6f0ed05a56742dae794f632c79ff3d"
put("aria2c","#!/bin/sh\necho 'CN:3 SD:1'\nsleep 1\necho ok > "..probe..".torrent\n")
local passed,seen=false,false
start(nil,function(stage,v)
    assert(stage~="download" and stage~="error")
    if stage=="stats" and v:find("CN 3") then seen=true end
    if stage=="probe_ok" then passed=true end
end,true)
local function drain()
    for i=1,30 do
        if not tick then return end
        os.execute("sleep 0.3")
        local fn=tick; tick=nil; fn()
    end
end
drain()
assert(passed and seen)
put("aria2c","#!/bin/sh\necho 'CN:0 SD:0'\nexit 7\n")
local message
start(nil,function(stage,v) if stage=="error" then message=v end end,true)
drain()
assert(message:find("No peer connections"))
print("Metadata-only diagnostic and exit 7 OK")
local opt={get=function(k) return ({max=64,interval=5,reserve=100,timeout=300,ip="Auto"})[k] end}
local transfer=dofile("services/transfers.lua")(path,dofile("core/validate.lua"),ui,path,function()return true end,opt)
local dir
local function state(stage,v)
 if stage=="job" then dir=v end
end
transfer(h,state)
drain()
assert(dir)
local checked=false
transfer(h,function(stage,v) if stage=="error" then checked=v:find("aria2 7") end end,false,dir)
drain()
assert(checked)
print("Recovery path and metadata retry OK")
local health=dofile("services/health.lua")(path,fs)
put("cache/bootstrap.txt","8.8.8.8")
put("cache/dht-seed.dat",string.char(161,162,2,0,0,0,0,3)..string.rep(string.char(0),43)..string.char(1)..string.rep(string.char(0),60))
put("aria2c",[=[#!/bin/sh
echo "$@" > ../cmd
echo 'failed to load DHT PRIVATE'
exit 7
]=])
local check=dofile("services/transfers.lua")(path,dofile("core/validate.lua"),ui,path,function()return true end,opt,health)
check(nil,function(stage,v) if stage=="error" then message=v end end,true)
drain()
local cmd=assert(io.open(path.."cache/cmd")):read("*a")
assert(cmd:find("8.8.8.8:6881",1,true) and cmd:find("--bt-tracker=",1,true) and cmd:find("--stop=90",1,true))
assert(message:find("Seed imported: yes") and message:find("failed to load dht") and not message:find("PRIVATE"))
print("Seed import, tracker flags, log filtering OK")
