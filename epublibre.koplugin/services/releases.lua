-- Read-only GitHub Releases client. Never executes or installs downloaded code.
return function(root,ui,ask,msg,current,destination)
    local target=destination or "/mnt/us/epl-update.zip"
    local token=root.."github.token"
    local active=false
    local function version(s)
        local a,b,c=tostring(s):match("^v?(%d+)%.(%d+)%.(%d+)$")
        if a and #a<=6 and #b<=6 and #c<=6 then
            return string.format("%06d%06d%06d",tonumber(a),tonumber(b),tonumber(c))
        end
    end
    local function read(path,n)
        local f=io.open(path,"rb")
        if not f then return "" end
        local s=f:read(n+1) or ""
        f:close()
        return #s<=n and s or ""
    end
    local function request(asset,callback)
        if active then return msg("Update check already running.") end
        if not root:match("^/[%w%._%/-]+/$") or not target:match("^/[%w%._%/-]+$") then return msg("Unsupported update path.") end
        local base=target.."."..os.time().."-"..math.random(100000,999999)
        local tmp,status=base..".part",base..".result"
        local endpoint=asset and "assets/"..asset or "latest"
        local accept=asset and "application/octet-stream" or "application/vnd.github+json"
        -- Only the API call receives credentials. Follow a signed asset redirect separately.
        local script=[=[
umask 077
key=$(head -c 512 TOKEN | tr -d '\r\n')
case "$key" in *[!a-zA-Z0-9_]*|'') exit 81;; github_pat_*) ;; *) exit 81;; esac
fetch() {
  curl -q -sS --proto '=https' --connect-timeout 8 --max-time 25 --max-filesize 524288 -o TMP -K - "$@"
}
response=$(printf 'header = "Authorization: Bearer %s"\n' "$key" | fetch -H 'Accept: ACCEPT' -w '%{http_code} %{redirect_url}' https://api.github.com/repos/Nimirandad/epublibre/releases/ENDPOINT) || exit $?
unset key
case "$response" in
  "200 "*) exit 0 ;;
  "302 https://release-assets.githubusercontent.com/"*|"302 https://objects.githubusercontent.com/"*)
    url=${response#302 }
    case "$url" in *'"'*|*'\'*|*[[:space:]]*) exit 82;; esac
    code=$(printf 'url = "%s"\n' "$url" | fetch -w '%{http_code}') || exit $?
    [ "$code" = 200 ] || exit 83 ;;
  "401 "*|"403 "*|"404 "*) exit 84 ;;
  *) exit 85 ;;
esac
]=]
        script=script:gsub("TOKEN",token):gsub("TMP",tmp):gsub("ACCEPT",accept):gsub("ENDPOINT",endpoint)
        local cmd="( (\n"..script.."\n); echo $? >"..status.." ) </dev/null >/dev/null 2>&1 &"
        local ok=os.execute(cmd)
        if ok~=0 and ok~=true then return msg("Cannot start curl.") end
        active=true
        local wait=require("ui/widget/infomessage"):new{text=asset and "Downloading update…" or "Checking GitHub…",dismissable=false}
        ui:show(wait)
        local ticks=0
        local function poll()
            ticks=ticks+1
            local code=tonumber(read(status,12))
            if not code and ticks<240 then return ui:scheduleIn(0.3,poll) end
            active=false
            ui:close(wait)
            os.remove(status)
            if code~=0 then
                os.remove(tmp)
                local reasons={[81]="Add a read-only GitHub token to epublibre.koplugin/github.token",
                    [84]="Check token access, API limits and latest release.",[60]="TLS certificate rejected.",[6]="DNS failed.",[28]="GitHub timed out."}
                return msg(reasons[code] or "Update request failed ("..tostring(code or "timeout")..").")
            end
            local success,err=pcall(callback,tmp)
            os.remove(tmp)
            if not success then msg("Unable to verify GitHub response.") end
        end
        ui:scheduleIn(0.3,poll)
    end
    local function check()
        if not read(token,512):match("^github_pat_[%w_]+%s*$") then
            return msg("Private repository. Save a fine-grained token (Contents: read only) in "..token)
        end
        request(nil,function(path)
            local release=require("json").decode(read(path,524288))
            local tag=release.tag_name
            if release.draft or release.prerelease or not version(tag) then return msg("Invalid stable release.") end
            if version(tag)<=version(current) then return msg("Up to date · "..current) end
            for _,item in ipairs(release.assets or {}) do
                if item.name=="epl-update.zip" then
                    local id=tostring(item.id)
                    local digest=tostring(item.digest):match("^sha256:(%x+)$")
                    if not id:match("^%d+$") or not digest or #digest~=64 or item.size>524288 or item.size<1 then break end
                    return ask("Download "..tag.." ("..item.size.." bytes)? Replaces only epl-update.zip. No installation.",function()
                        request(id,function(file)
                            local data=read(file,524288)
                            local p=assert(io.popen("sha256sum "..file,"r"))
                            local hash=(p:read("*l") or ""):match("^%x+")
                            p:close()
                            if #data~=item.size or data:sub(1,4)~="PK\003\004" or hash~=digest then
                                return msg("ZIP verification failed. Previous file kept.")
                            end
                            if not os.rename(file,target) then return msg("Cannot save ZIP. Check storage.") end
                            msg(tag.." downloaded and verified.\n"..target.."\nNot installed.")
                        end)
                    end)
                end
            end
            msg("Release missing a verified epl-update.zip.")
        end)
    end
    return {check=check,busy=function() return active end}
end
