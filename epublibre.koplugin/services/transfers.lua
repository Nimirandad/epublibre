return function(base,V,ui,root,checkBinary,opt,health)
    local function get(k,d) return opt and opt.get(k) or d end
    local fs=require("libs/libkoreader-lfs")
    local fixedRoot=root
    local bin=base.."aria2c"
    local digest="6ff7f2adea9a83ef97e5b7f2b44d0b27807c2c3f2690969ac5a0ced76df0248b"
    local function read(path,max)
        local f=io.open(path,"rb")
        if not f then return "" end
        local s=f:read(max+1) or ""
        f:close()
        return #s<=max and s or ""
    end
    local function run(cmd)
        local a=os.execute(cmd)
        return a==true or a==0
    end
    local function verified()
        local p=io.popen("sha256sum "..bin.." 2>/dev/null")
        if not p then return false end
        local sum=p:read("*l") or ""
        p:close()
        return sum:sub(1,64)==digest and run(bin.." -v >/dev/null 2>&1")
    end
    local function start(hash,event,probe,resume)
        local root=fixedRoot or ("/mnt/us/"..get("folder","Books").."/")
        local timeout=probe and 90 or get("timeout",300)
        local max=get("max",64)
        if probe then hash="01c137287d6f0ed05a56742dae794f632c79ff3d" end
        local h=hash or V.hash(read((fixedRoot or "/mnt/us/Books/").."magnet.txt",8192))
        local function fail(s) event("error",s) end
        if type(h)~="string" or #h~=40 or not h:match("^%x+$") then
            return fail("Expected a v1 magnet in Books/magnet.txt.")
        end
        if not base:match("^/[%w%._%/-]+/$") or not root:match("^/[%w%._%/-]+/$") then
            return fail("Unsupported path.")
        end
        if not (checkBinary or verified)() then return fail("Missing or incompatible aria2c.") end
        if resume and not fixedRoot and resume:match("^/mnt/us/documents/") then root="/mnt/us/documents/" end
        if resume and not fixedRoot and resume:match("^/mnt/us/Books/") then root="/mnt/us/Books/" end
        if not fs.attributes(root) and not fs.mkdir(root) then return fail("Cannot create Books.") end
        local state=base.."cache/"
        if not fs.attributes(state) and not fs.mkdir(state) then return fail("Cannot write cache.") end
        if not fs.attributes(base.."services/worker.sh") then return fail("Missing worker.sh in 0.6.1.") end
        local ipv6=false
        local a=io.open("/proc/net/if_inet6","r")
        if a then
            for line in a:lines() do
                if line:match("^[23]%x+%s+%x+%s+%x+%s+00%s+") then ipv6=true end
            end
            a:close()
        end
        local space=io.popen("df -k "..root.." 2>/dev/null | tail -1")
        if space then
            local kb=tonumber((space:read("*l") or ""):match("(%d+)%s+%d+%%"))
            space:close()
            if kb and kb<(get("reserve",100)+(probe and 1 or max))*1024 then return fail("Insufficient free space for configured limit and reserve. No files removed.") end
        end
        local dir=(probe and state or root).."BT-"..h.."-"..os.time().."-"..math.random(1000,9999)
        if resume then
            if resume:sub(1,#root)~=root or not resume:sub(#root+1):match("^BT%-"..h.."%-%d+%-%d+$") then return fail("Invalid recovery path.") end
            dir=resume
        elseif not fs.mkdir(dir) then return fail("Cannot create download folder.") end
        local torrent=dir.."/"..h..".torrent"
        local out=dir.."/book.epub"
        local seeded=false
        if health and health.inspect then
            local _,count=health.inspect()
            local raw=read(state.."dht-seed.dat",728)
            local n=raw:byte(52) or 0
            if (count==0 or not fs.attributes(state.."dht.dat")) and n>=1 and n<=12 and #raw==56+56*n
                and raw:sub(1,8)==string.char(161,162,2,0,0,0,0,3) and raw:sub(49,51)==string.rep(string.char(0),3) then
                local tmp=state.."dht-import.tmp"
                local f=io.open(tmp,"wb")
                if f then
                    local w=f:write(raw)
                    seeded=f:close() and w and os.rename(tmp,state.."dht.dat")
                end
            end
        end
        local flags=" --no-conf --dir="..dir.." --stop="..timeout.." --max-tries=2 --enable-dht=true --dht-entry-point="..(health and health.entry and health.entry() or "router.bittorrent.com")..":6881 --enable-dht6=false --dht-file-path="..state.."dht.dat --bt-max-peers=8 --disk-cache=1M --seed-time=0 --max-upload-limit=8K --file-allocation=none --allow-overwrite=false --auto-file-renaming=false --summary-interval=2 --show-console-readout=true --enable-color=false "
        if not ipv6 or get("ip","Auto")=="Off" then flags=flags.." --disable-ipv6=true " end
        if probe then
            flags=flags.." --bt-tracker=https://torrent.ubuntu.com/announce,http://torrent.ubuntu.com:6969/announce --console-log-level=debug "
        elseif get("trackers","Off")=="On" then
            flags=flags.." --bt-tracker=udp://tracker.opentrackr.org:1337/announce,udp://open.stealth.si:80/announce "
        end
        local function summary()
            local f=io.open(dir.."/metadata.log","rb")
            local tags={}
            local seen={}
            if f then
                for line in f:lines() do
                    local l=line:lower()
                    for _,key in ipairs({"failed to load dht","failed to bind","name resolution failed","timeout","tracker response","connection refused","network is unreachable","failed to save dht","unrecognized option"}) do
                        if not seen[key] and l:find(key,1,true) then seen[key]=true tags[#tags+1]=key end
                    end
                end
                f:close()
            end
            return "Disk cache can include imported nodes.\nSeed imported: "..(seeded and "yes" or "no").." · tracker enabled\nLog signals: "..(#tags>0 and table.concat(tags,", ") or "none detected")
        end
        local cancelled,expected=false,nil
        local early=false
        local function phase(stage,args)
            if not probe and opt then
                local marker=io.open(dir.."/phase.txt","w")
                if not marker then return fail("Cannot save transfer state.") end
                marker:write(stage) marker:close()
                event("job",dir,stage,h)
            end
            local cmd="("..(probe and "ulimit -f 4096 2>/dev/null || true; " or "").."cd "..dir.." && sh "..base.."services/worker.sh "..stage.." "..bin..flags..args..") </dev/null >/dev/null 2>&1 &"
            if not run(cmd) then return fail("Launch failed.") end
            event(stage)
            local ticks,started,peak=0,os.time(),0
            local function stats()
                local f=io.open(dir.."/"..stage..".log","rb")
                local text=""
                if f then
                    local length=f:seek("end") or 0
                    f:seek("set",math.max(0,length-8192))
                    text=f:read("*a") or ""
                    f:close()
                end
                local cn,sd,pct
                for c,d in text:gmatch("CN:(%d+)%s+SD:(%d+)") do
                    cn,sd=c,d
                    peak=math.max(peak,tonumber(c))
                end
                for n in text:gmatch("%((%d+)%%%)") do pct=math.min(100,tonumber(n)) end
                return pct,string.format("%ds / "..timeout.."s · CN %s · SD %s",math.max(0,os.time()-started),cn or "-",sd or "-")
            end
            local poll
            local function step()
                ticks=ticks+1
                local code=tonumber(read(dir.."/"..stage..".exit",32))
                if not code then
                    if stage=="metadata" and not probe and not cancelled and not early and ticks==45 and health and health.inspect and get("trackers","Off")=="Off" then
                        stats()
                        local _,n=health.inspect()
                        local log=read(dir.."/metadata.log",131072):lower()
                        if n==0 and peak==0 and (log:find("failed to initialize dht",1,true) or log:find("dht is disabled",1,true)) then
                            local stop=io.open(dir.."/cancel","w")
                            if stop then stop:close() early=true end
                        end
                    end
                    if ticks>timeout+40 then return fail("Worker status unknown. Check "..dir) end
                    if not cancelled and (ticks==1 or ticks%get("interval",5)==0) then
                        local pct,status=stats()
                        if health and health.route()=="no wlan default route" then status=status.."\nCheck Wi-Fi" end
                        if stage=="metadata" and peak==0 and ticks>=30 and health and health.inspect then
                            local _,nodes=health.inspect()
                            if nodes==0 then status=status.."\nNo peers yet · empty disk cache" end
                        end
                        event("stats",status,stage,pct)
                    end
                    if stage=="download" and not cancelled and (not opt or ticks%get("interval",5)==0) then
                        local pct=stats()
                        if pct then event(stage,pct) end
                    end
                    return ui:scheduleIn(1,poll)
                end
                if cancelled then return event("cancelled") end
                if early and code~=0 then return fail("DHT initialization failed. Transfer paused. Run diagnostics.") end
                if code~=0 then
                    stats()
                    local reason=({[2]="Timeout",[6]="Network error",[9]="Storage full",[16]="File system error",[19]="DNS error",[28]="Option rejected"})[code]
                    if code==7 then
                        reason=(os.time()-started>=timeout-2 and "Time limit reached" or "Stopped before completion")
                        reason=reason.." · peak CN "..peak
                        if peak==0 then reason=reason..". No peer connections observed" end
                        if health and health.inspect then reason=reason.."\nDHT cache: "..health.inspect() end
                    end
                    if probe then return fail("aria2 "..code.." · "..(reason or "Transfer failed").."\n"..summary()) end
                    return fail(stage.." · aria2 "..code.."\n"..(reason or "Transfer failed").."\n"..stage..".log in "..dir)
                end
                if probe then
                    if (fs.attributes(torrent,"size") or 0)>0 then return event("probe_ok",summary()) end
                    return fail("DHT test ended without metadata.")
                end
                if stage=="metadata" then
                    local ok,name,n=pcall(V.check,read(torrent,524288),max*1048576)
                    if not ok then return fail("Unsupported metadata. One EPUB up to "..max.." MiB required.") end
                    expected=n
                    return phase("download","--check-integrity=true --index-out=1=book.epub "..torrent)
                end
                event("checking")
                if fs.attributes(out,"size")~=expected or fs.attributes(out..".aria2")
                    or not run("unzip -p "..out.." mimetype 2>/dev/null | head -c 32 | grep -qx application/epub+zip")
                    or not run("unzip -l "..out.." | grep -q 'META-INF/container.xml'") then
                    return fail("Incomplete or unrecognized EPUB. Files kept in "..dir)
                end
                event("done",out)
            end
            poll=function()
                local ok=pcall(step)
                if not ok then fail("Monitor error. Check the worker before retrying.") end
            end
            ui:scheduleIn(1,poll)
        end
        if resume then
            local last=read(dir.."/phase.txt",24)
            if last~="metadata" and last~="download" then return fail("No recovery marker.") end
            local exit=dir.."/"..last..".exit"
            local code=tonumber(read(exit,32))
            if not code then return fail("Worker may still be active. No new transfer started.") end
            if fs.attributes(dir.."/cancel") and not os.remove(dir.."/cancel") then return fail("Cannot reset pause.") end
            if last=="download" or code==0 then
                local ok,name,n=pcall(V.check,read(torrent,524288),max*1048576)
                if not ok then return fail("Cannot resume: invalid metadata.") end
                expected=n
                if last=="download" and code==0 and fs.attributes(out,"size")==n and not fs.attributes(out..".aria2")
                    and run("unzip -p "..out.." mimetype | head -c 32 | grep -qx application/epub+zip")
                    and run("unzip -l "..out.." | grep -q 'META-INF/container.xml'") then return event("done",out) end
                if last=="download" and not os.rename(exit,exit..".old") then return fail("Cannot archive exit code.") end
                phase("download","--continue=true --check-integrity=true --index-out=1=book.epub "..torrent)
            else
                if not os.rename(exit,exit..".old") then return fail("Cannot archive exit code.") end
                phase("metadata","--bt-metadata-only=true --bt-save-metadata=true 'magnet:?xt=urn:btih:"..h.."'")
            end
        else
        phase("metadata","--bt-metadata-only=true --bt-save-metadata=true 'magnet:?xt=urn:btih:"..h.."'")
        end
        return function()
            local f=io.open(dir.."/cancel","w")
            if not f then return false end
            f:close()
            cancelled=true
            return true
        end
    end
    return start
end
