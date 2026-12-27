package.loaded["libs/libkoreader-lfs"]=require("lfs")
local desktopFS=package.loaded["libs/libkoreader-lfs"]
package.loaded.lfs=nil
package.preload.lfs=function() error("Unexpected desktop lfs dependency") end
-- Run from epublibre.koplugin with texlua tests/run.lua
local function part(n) return dofile(n..".lua") end
local scan=part("core/catalog")("data/epl.tsv",part("core/search").matcher)
local function now(fn) fn() end
local function check(q,n,count)
    local done=false
    scan(q,n,now,function(rows) assert(#rows==count) done=true end)
    assert(done)
end
check("LEGIÓN Sanderson emperador",50,1)
check("xzqzzwxxx",50,0)
for _,n in ipairs({25,50,100}) do check("la",n,n) end
local pending
local stop=scan("abc",25,function(fn) pending=fn end,function() error("cancel failed") end)
stop()
pending()
local meta=part("core/metadata")
assert(not meta("<title>servidor sobrecargado</title>"))
assert(meta("<title>test</title>magnet:?xt=urn:btih:"..string.rep("b",40)).title=="test")
local v=part("core/validate")
assert(not pcall(v.check,"d4:infod4:name7:/a.epub6:lengthi10eee"))
assert(not pcall(v.check,"d4:infod4:name6:a.epub6:lengthi999999999eee"))
assert(type(part("services/transfers")("./",v))=="function")
local store={readSetting=function(s,k) return s[k] end,saveSetting=function(s,k,x) s[k]=x end}
assert(part("config/settings")(store).cycle()==100)
assert(part("config/settings")(store).limit()==100)
package.preload["ui/widget/container/widgetcontainer"]=function() return {extend=function(_,o)return o end} end
package.preload["ui/uimanager"]=function() return {show=function(_,o) assert(o.text:find("0.8.1",1,true)) end} end
package.preload["ui/widget/infomessage"]=function() return {new=function(_,o)return o end} end
G_reader_settings=store
local p=dofile("./main.lua")
local menu={kindlefetch=1}
p:addToMainMenu(menu)
assert(menu.kindlefetch==1 and p.name==part("_meta").name)
menu.epublibre.sub_item_table[9].callback()
print("OK")
local lib=part("config/library")(store)
local book={id="1",author="A",title="Title"}
assert(lib.push("favorites",book,nil,true))
assert(lib.push("recent",book,500))
assert(not lib.push("recent",book,500))
assert(#lib.get("recent")==1 and #lib.get("favorites")==1)
assert(not lib.push("favorites",book,nil,true))
assert(#lib.get("favorites")==0)
for n=1,45 do lib.push("history",{id=tostring(n)},40) end
assert(#lib.get("history")==40 and lib.get("history")[1].id=="45")
for n=1,35 do lib.log("test") end
assert(#lib.get("events")==30)
assert(#part("core/updates")("<title>Busy</title>")==0)
local fs=desktopFS
assert(fs.mkdir("test_cache_temp"))
local original=os.execute
local queue={}
local svc=part("services/background")("./test_cache_temp/",{scheduleIn=function(_,_,fn) queue[1]=fn end},lib.log,error)
os.execute=function(cmd)
    local path=assert(cmd:match(" %-o ([^ ]+)"))
    local status=assert(cmd:match("echo %$%? >([^%)]+)"))
    io.open(path,"wb"):write("\255\216\255test"):close()
    io.open(status,"w"):write("0"):close()
    return true
end
for i=1,26 do
    svc.fetch("cover",tostring(i),function() end)
    queue[1]()
end
os.execute=original
local count=0
for name in fs.dir("test_cache_temp/cache") do
    if name:match("%.jpg$") then count=count+1 os.remove("test_cache_temp/cache/"..name) end
end
assert(count==24)
fs.rmdir("test_cache_temp/cache")
fs.rmdir("test_cache_temp")
print("Library and cache OK")
