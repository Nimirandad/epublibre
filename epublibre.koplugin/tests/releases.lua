local dir=assert(arg[1]).."/"
local out=dir.."epl-update.zip"
local function write(path,s) local f=assert(io.open(path,"wb")) f:write(s) f:close() end
local function read(path) local f=assert(io.open(path,"rb")) local s=f:read("*a") f:close() return s end
local data="PK\003\004fixture"
write(dir.."fixture",data)
local p=io.popen("sha256sum "..dir.."fixture")
local digest=p:read("*l"):match("^%x+") p:close()
local tag="v0.8.0"
package.loaded.json={decode=function(s)
    assert(s=="manifest")
    return {tag_name=tag,assets={{name="epl-update.zip",id=124,size=#data,digest="sha256:"..digest}}}
end}
package.loaded["ui/widget/infomessage"]={new=function(_,v)return v end}
local nextfn,message,confirm
local ui={show=function()end,close=function()end,scheduleIn=function(_,_,fn)nextfn=fn end}
local function drain()
    for i=1,100 do
        if not nextfn then return end
        os.execute("sleep 0.03")
        local fn=nextfn nextfn=nil fn()
    end
    error("timeout")
end
local api=dofile("services/releases.lua")(dir,ui,function(_,cb)confirm=cb end,function(m)message=m end,"0.8.0",out)
api.check() assert(message:find("Private"))
write(dir.."github.token","github_pat_fake_test")
write(out,"keep")
api.check() drain() assert(message:find("Up to date"),message)
tag="v0.8.1"
api.check() drain() assert(confirm and read(out)=="keep",message)
local valid=digest
digest=string.rep("a",64)
confirm=nil
api.check() drain() confirm() drain()
assert(message:find("verification failed") and read(out)=="keep",message)
digest=valid
api.check() drain() confirm() drain()
assert(read(out)==data and message:find("Not installed"),message)
print("Update checks, opt-in, redirect isolation, digest rejection and ZIP replacement OK")
