local M={}
function M.hash(s)
 local h=s:match("^%s*magnet:%?xt=urn:btih:(%x+)") or s:match("^%s*(%x+)%s*$")
 if h and #h==40 then return h:lower() end
end
function M.check(s,max)
 local i=1
 local function parse(depth)
  assert(depth<12)
  local c=s:sub(i,i)
  if c=="d" then
   i=i+1
   local t={}
   while s:sub(i,i)~="e" do
    local k=parse(depth+1)
    assert(type(k)=="string" and not t[k])
    t[k]=parse(depth+1)
   end
   i=i+1
   return t
  elseif c=="i" then
   local n,j=s:match("^i(%d+)e()",i)
   assert(j)
   i=j
   return tonumber(n)
  end
  local n,j=s:match("^(%d+):()",i)
  assert(j and tonumber(n)<=#s-j+1)
  i=j+tonumber(n)
  return s:sub(j,i-1)
 end
 local t=parse(0)
 assert(i==#s+1 and type(t.info)=="table")
 for k in pairs(t) do assert(k=="info" or k=="creation date" or k=="created by" or k=="comment" or k=="encoding") end
 local b=t.info
 for k in pairs(b) do assert(k=="name" or k=="length" or k=="pieces" or k=="piece length") end
 assert(type(b.length)=="number" and b.length>0 and b.length<=(max or 33554432))
 assert(#b.name<=150 and not b.name:find("[/%c]") and not b.name:find("\\",1,true) and b.name:lower():match("%.epub$"))
 return b.name,b.length
end
return M
