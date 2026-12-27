package.loaded["libs/libkoreader-lfs"]=require("lfs")
local store={readSetting=function(s,k) return s[k] end,saveSetting=function(s,k,x) s[k]=x end}
local library=dofile("config/library.lua")(store)
local shown,opened
local ui={show=function(_,x) shown=x end,close=function() shown=nil end}
local widget={new=function(_,o) o.setTitle=function(self,t) self.title=t end return o end}
package.preload["ui/widget/buttondialog"]=function() return widget end
package.preload["ui/widget/menu"]=function() return widget end
package.preload["device"]=function() return {screen={getWidth=function() return 600 end}} end
package.preload["apps/reader/readerui"]=function() return {showReader=function(_,p) opened=p end} end
local fs=require("lfs")
local dir="Books/BT-"..string.rep("a",40).."-123-456"
assert(fs.mkdir("Books"))
assert(fs.mkdir(dir))
local function put(path,data) local f=assert(io.open(path,"w")) f:write(data) f:close() end
put(dir.."/download.exit","0")
put(dir.."/book.epub","fixture")
put(dir.."/metadata.log","log")
put(dir.."/keep.txt","untouched")
assert(fs.mkdir("documents"))
put("documents/Fixture.epub","existing")
local function fake(_,event)
    event("metadata")
    event("download",42)
    assert(shown.title:find("42%%"))
    event("done",dir.."/book.epub")
end
local app=assert(load((assert(io.open("ui/download.lua")):read("*a"):gsub("/mnt/us/",""))))()(ui,fake,library,error)
app.download({title="Fixture",id="10",author="A"},"fake")
assert(shown.buttons[1][1].text=="Read now")
shown.buttons[1][1].callback()
assert(opened=="documents/Fixture (2).epub")
opened=nil
app.books()
shown:onMenuSelect(shown.item_table[1])
assert(opened=="documents/Fixture (2).epub")
print("Simulated reader and library OK")
assert(fs.attributes(dir.."/keep.txt") and not fs.attributes(dir.."/metadata.log"))
assert(io.open("documents/Fixture.epub"):read("*a")=="existing")
