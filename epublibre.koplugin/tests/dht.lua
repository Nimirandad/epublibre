local dir=arg[1].."/"
local h=dofile("services/health.lua")(dir,require("lfs"))
local function write(s)
local f=assert(io.open(dir.."cache/dht.dat","wb"))
f:write(s) f:close()
end
local z=string.char(0)
local header=string.char(161,162,2,0,0,0,0,3)..z:rep(43)
assert(h.inspect():find("missing"))
write(header)
assert(h.inspect()=="truncated")
write(header..z:rep(5))
assert(select(2,h.inspect())==0)
write(header..string.char(1)..z:rep(4))
assert(h.inspect()=="size mismatch")
write(header..string.char(1)..z:rep(60))
assert(select(2,h.inspect())==1)
local node=string.rep("a",20)
local addr=string.char(8,8,8,8,26,225)
package.loaded.socket={dns={toip=function(host) if not host:find("bittorrent") then return "9.9.9.9" end end},udp=function()
local tx,kind
return {settimeout=function() return 1 end,setpeername=function() return 1 end,
send=function(_,s) tx=s:sub(-11,-8) kind=s:find("find_node",1,true) return 1 end,
receive=function() return "d1:rd2:id20:"..node..(kind and "5:nodes26:"..node..addr or "").."e1:t4:"..tx.."1:y1:re" end,close=function() end} end}
local rows,done={},false
h.probe({scheduleIn=function(_,_,f) f() end},rows,function() done=true end)
print(table.concat(rows," | "))
assert(done and h.entry()=="9.9.9.9" and rows[1]:find("failed"))
local f=assert(io.open(dir.."cache/dht-seed.dat","rb"))
local s=f:read("*a") f:close()
assert(#s==112 and s:sub(65,70)==addr and s:sub(89,108)==node)
write(s)
assert(select(2,h.inspect())==1)
print("DHT fixtures OK")
