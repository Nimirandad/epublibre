-- Fixed HTTPS hosts. Each job writes to a unique temporary path.
return function(root,ui,log,notify,opt)
    local function get(k,d) return opt and opt.get(k) or d end
    local fs=require("libs/libkoreader-lfs")
    local cache=root.."cache/"
    local active=false
    local function safe(path) return path:match("^[%w%._/%-]+$") end
    local function cover(id) return cache..id..".jpg" end
    local function prune(keep)
        local files={}
        for name in fs.dir(cache) do
            if name:match("^%d+%.jpg$") and cache..name~=keep then
                files[#files+1]=cache..name
            end
        end
        table.sort(files,function(a,b) return fs.attributes(a,"modification")<fs.attributes(b,"modification") end)
        for i=1,#files-get("covers",24)+1 do os.remove(files[i]) end
    end
    local function fetch(kind,id,callback,onError)
        local notify=onError or notify
        if active then return notify("A request is already running.") end
        if not safe(cache) or not id:match("^%d+$") then return notify("Invalid path or ID.") end
        if not fs.attributes(cache) and not fs.mkdir(cache) then return notify("Cache unavailable.") end
        local urls={cover="https://images.epublibre.org/libros/"..id..".jpg",
            detail="https://www.epublibre.org/libro/detalle/"..id,
            update="https://www.epublibre.org/catalogo/novedades"}
        local prefix=cache..os.time().."-"..math.random(100000,999999)
        local temp,status=prefix..".part",prefix..".status"
        if fs.attributes(temp) or fs.attributes(status) then return notify("Retry request.") end
        local cmd="(curl -q -fsSL --max-redirs 10 --proto-redir '=https' --proto '=https' --connect-timeout "..get("connect",6).." --max-time "..get("http",20).." --max-filesize 1048576 -o "..temp.." "..urls[kind].."; echo $? >"..status..") </dev/null >/dev/null 2>&1 &"
        local count=0
        local function launch()
            count=count+1
            return os.execute(cmd)
        end
        local rc=launch()
        if rc~=0 and rc~=true then return notify("Cannot launch curl.") end
        active=true
        local ticks=0
        local function fail(reason)
            active=false
            os.remove(temp)
            os.remove(status)
            log(kind.." "..reason)
            notify(reason)
        end
        local function poll()
            ticks=ticks+1
            local f=io.open(status,"r")
            local code
            if f then code=f:read("*n") f:close() end
            if not code then
                if ticks>(get("http",20)+6)*4 then return fail("Request timeout") end
                return ui:scheduleIn(0.3,poll)
            end
            if code~=0 then
                local reason=({[6]="DNS failure",[7]="Cannot connect",[22]="HTTP response error",[28]="Timeout",[47]="Redirect limit or loop",[60]="Certificate rejected",[63]="Too large"})[code]
                if count<=get("retry",2) and (code==47 or code==6 or code==7 or code==28) then
                    log(kind.." retry "..code)
                    os.remove(temp)
                    os.remove(status)
                    return ui:scheduleIn(2,function()
                        ticks=0
                        local r=launch()
                        if r~=0 and r~=true then return fail("Retry failed") end
                        ui:scheduleIn(0.3,poll)
                    end)
                end
                return fail(kind.." · curl "..code.." · "..(reason or "Request failed"))
            end
            local size=fs.attributes(temp,"size")
            if not size or size<3 or size>1048576 then return fail("Invalid response size") end
            local stream=io.open(temp,"rb")
            if not stream then return fail("Cannot read response") end
            local data=stream:read("*a")
            stream:close()
            if kind=="cover" then
                if data:sub(1,3)~="\255\216\255" then return fail("Invalid cover") end
                if not os.rename(temp,cover(id)) then return fail("Cannot cache cover") end
                data=cover(id)
                pcall(prune,data)
            else os.remove(temp) end
            os.remove(status)
            active=false
            log(kind.." HTTP OK")
            local ok=pcall(callback,data)
            if not ok then log(kind.." callback failed") notify("Could not display response.") end
        end
        ui:scheduleIn(0.3,poll)
    end
    return {fetch=fetch,cover=cover,busy=function() return active end}
end
