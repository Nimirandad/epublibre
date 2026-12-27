return function(root,fs)
    local function run(cmd)
        local p=io.popen(cmd.." 2>/dev/null")
        if not p then return "" end
        local s=p:read("*l") or ""
        p:close()
        return s
    end
    local function route()
        local f=io.open("/proc/net/route","r")
        if not f then return "unknown" end
        local data=f:read("*a")
        f:close()
        return data:match("wlan%d+%s+00000000") and "Wi-Fi route" or "no wlan default route"
    end
    local function report()
        local rows={"ePubLibre 0.7.4 · local checks","Clock: "..os.date("%Y-%m-%d %H:%M"),"IPv4: "..route()}
        for _,cmd in ipairs({"curl","sha256sum","sh","unzip","grep","head","df","tail","sleep"}) do
            rows[#rows+1]=cmd..(run("command -v "..cmd)=="" and ": missing" or ": OK")
        end
        for _,file in ipairs({"services/worker.sh","data/epl.tsv","aria2c"}) do
            rows[#rows+1]=file..(fs.attributes(root..file,"mode")=="file" and ": present" or ": missing")
        end
        local p=root.."cache/"
        if not fs.attributes(p) then fs.mkdir(p) end
        local path=p.."write-test-"..os.time()
        local f=not fs.attributes(path) and io.open(path,"w")
        if f then f:close() os.remove(path) end
        rows[#rows+1]="Cache write: "..(f and "OK" or "failed")
        if root:match("^/[%w%._%/-]+/$") then
            local hash=run("sha256sum "..root.."aria2c"):match("^%x+")
            local valid=hash=="6ff7f2adea9a83ef97e5b7f2b44d0b27807c2c3f2690969ac5a0ced76df0248b"
            rows[#rows+1]="aria2c SHA-256: "..(valid and "OK" or "check installation")
            if valid then rows[#rows+1]="aria2c launch: "..(run(root.."aria2c -v"):find("aria2") and "OK" or "failed") end
            local kb=run("df -k "..root.." | tail -1"):match("(%d+)%s+%d+%%")
            rows[#rows+1]="Free MiB: "..(kb and math.floor(kb/1024) or "unknown")
        end
        return rows
    end
    local hosts={"router.bittorrent.com","router.utorrent.com","dht.transmissionbt.com"}
    local cache=root.."cache/"
    local function inspect()
        local f=io.open(cache.."dht.dat","rb")
        if not f then return "missing or unreadable" end
        local header=f:read(56) or ""
        local size=f:seek("end")
        f:close()
        if #header<56 then return "truncated" end
        if header:sub(1,8)~=string.char(161,162,2,0,0,0,0,3) then return "unknown format" end
        local a,b,c,d=header:byte(49,52)
        local count=((a*256+b)*256+c)*256+d
        if size~=56+56*count then return "size mismatch" end
        return count.." saved nodes ("..size.." bytes)",count
    end
    local function public(ip)
        local a,b,c,d=ip:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
        if not a or #ip>15 then return end
        a,b,c,d=tonumber(a),tonumber(b),tonumber(c),tonumber(d)
        if a<1 or a>=224 or b>255 or c>255 or d>255 or a==10 or a==127
            or a==169 and b==254 or a==172 and b>=16 and b<=31 or a==192 and (b==168 or b==0)
            or a==100 and b>=64 and b<=127 or a==198 and (b==18 or b==19 or b==51)
            or a==203 and b==0 and c==113 then return end
        if ip==table.concat({a,b,c,d},".") then return string.char(a,b,c,d) end
    end
    local function entry()
        local f=io.open(cache.."bootstrap.txt","r")
        if f then
            local v=f:read(64) or ""
            f:close()
            if public(v) then return v end
        end
        return hosts[1]
    end
    local function save(name,data)
        local path=cache..name
        local f=io.open(path..".tmp","wb")
        if not f then return false end
        local w=f:write(data)
        return f:close() and w and os.rename(path..".tmp",path)
    end
    local function random(n)
        local f=assert(io.open("/dev/urandom","rb"))
        local s=f:read(n)
        f:close()
        assert(s and #s==n)
        return s
    end
    local function reply(s,t)
        assert(#s<=4096)
        local i=1
        local function parse(depth)
            assert(depth<8)
            local tag=s:sub(i,i)
            if tag=="d" or tag=="l" then
                local v={}
                i=i+1
                while s:sub(i,i)~="e" do
                    if tag=="d" then
                        local k=parse(depth+1)
                        assert(type(k)=="string" and not v[k])
                        v[k]=parse(depth+1)
                    else v[#v+1]=parse(depth+1) end
                end
                i=i+1
                return v
            end
            if tag=="i" then
                local n,j=s:match("^i(%-?%d+)e()",i)
                i=assert(j)
                return tonumber(n)
            end
            local len,j=s:match("^(%d+):()",i)
            i=assert(j)+tonumber(len)
            assert(i<=#s+1)
            return s:sub(j,i-1)
        end
        local p=parse(1)
        assert(i==#s+1 and p.t==t and p.y=="r" and type(p.r.id)=="string" and #p.r.id==20)
        return p.r
    end
    local function pack32(n)
        return string.char(math.floor(n/16777216)%256,math.floor(n/65536)%256,math.floor(n/256)%256,n%256)
    end
    local function seed(id,nodes)
        local z=string.char(0)
        local data=string.char(161,162,2,0,0,0,0,3)..z:rep(4)..pack32(os.time())..z:rep(8)..id..z:rep(4)..pack32(#nodes)..z:rep(4)
        for _,node in ipairs(nodes) do
            data=data..string.char(6)..z:rep(7)..node.addr..z:rep(18)..node.id..z:rep(4)
        end
        return save("dht-seed.dat",data)
    end
    local function probe(ui,rows,done)
        local ok,socket=pcall(require,"socket")
        local ready,id=pcall(random,20)
        if not ok or not socket.udp or not ready then
            rows[#rows+1]="UDP probe unavailable"
            return done()
        end
        local chosen,backup,seen,queue,verified=nil,nil,{},{},{}
        local function query(ip,port,kind,cb)
            local udp,tx,ticks=nil,nil,0
            local function finish(r)
                if udp then pcall(udp.close,udp) end
                cb(r)
            end
            local function poll()
                ticks=ticks+1
                local good,s=pcall(udp.receive,udp)
                if good and s then
                    local valid,r=pcall(reply,s,tx)
                    if valid then return finish(r) end
                end
                if ticks>=8 then return finish() end
                ui:scheduleIn(0.25,poll)
            end
            local sent=pcall(function()
                tx=random(4)
                udp=assert(socket.udp())
                assert(udp:settimeout(0))
                assert(udp:setpeername(ip,port))
                local target=kind=="ping" and "" or "6:target20:"..id
                assert(udp:send("d1:ad2:id20:"..id..target.."e1:q"..#kind..":"..kind.."1:t4:"..tx.."1:y1:qe"))
            end)
            if not sent then return finish() end
            ui:scheduleIn(0.25,poll)
        end
        local function complete()
            local ip=chosen or backup
            rows[#rows+1]="IPv4 entry saved: "..(ip and save("bootstrap.txt",ip) and "yes" or "no")
            rows[#rows+1]="Verified nodes: "..#verified.." / "..#queue
            if #verified>0 then
                rows[#rows+1]="Seed file: "..(seed(id,verified) and "ready" or "write failed")
            end
            done()
        end
        local function verify()
            local left=#queue
            if left==0 then return complete() end
            for _,item in ipairs(queue) do
                local node=item
                query(node.ip,node.port,"ping",function(r)
                    if r and r.id==node.id then verified[#verified+1]=node end
                    left=left-1
                    if left==0 then complete() end
                end)
            end
        end
        local i=0
        local function advance()
            i=i+1
            local host=hosts[i]
            if not host then return verify() end
            local resolved,ip=pcall(function() return socket.dns.toip(host) end)
            if not resolved or not ip or not public(ip) then
                rows[#rows+1]=host.." DNS: failed or non-public"
                return advance()
            end
            query(ip,6881,"ping",function(p)
                if p then backup=backup or ip end
                query(ip,6881,"find_node",function(r)
                    local s=r and r.nodes
                    local valid=type(s)=="string" and #s%26==0
                    rows[#rows+1]=host.." DNS OK · ping "..(p and "OK" or "-").." · find_node "..(valid and tostring(#s/26) or "-")
                    if valid and #s>0 then
                        chosen=chosen or ip
                        local added=0
                        for j=1,#s,26 do
                            local a,b,c,d,e,f=s:byte(j+20,j+25)
                            local address=table.concat({a,b,c,d},".")
                            local port=256*e+f
                            if port>=1024 and public(address) and not seen[address] then
                                seen[address]=true
                                queue[#queue+1]={ip=address,port=port,id=s:sub(j,j+19),addr=s:sub(j+20,j+25)}
                                added=added+1
                                if added>=4 then break end
                            end
                        end
                    end
                    ui:scheduleIn(0.05,advance)
                end)
            end)
        end
        advance()
    end
    return {route=route,report=report,inspect=inspect,entry=entry,probe=probe}
end
