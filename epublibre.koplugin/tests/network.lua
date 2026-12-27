package.loaded["libs/libkoreader-lfs"]=require("lfs")
-- Optional live test. Run in a disposable copy with texlua, not on the Kindle.
local fs=require("lfs")
local wait={}
local ui={scheduleIn=function(_,_,fn) wait[#wait+1]=fn end}
local service=dofile("services/background.lua")("./",ui,print,print)
local function test(kind,id)
    local result
    service.fetch(kind,id,function(x) result=x end)
    while #wait>0 do os.execute("sleep 0.3") table.remove(wait,1)() end
    return result
end
local cover=test("cover","14612")
print("Cover",cover and fs.attributes(cover,"size"))
local html=test("update","0")
print("Entries",html and #dofile("core/updates.lua")(html))
local detail=test("detail","14612")
print("Detail",detail and dofile("core/metadata.lua")(detail)~=nil)
