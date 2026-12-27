return function(store)
    local spec={
        {"timeout","Transfer timeout (s)",300,180,600},
        {"http","HTTP timeout (s)",20,10,30,45},
        {"connect","Connect timeout (s)",6,10,15},
        {"retry","HTTP retries",2,0,1,3},
        {"ip","IPv6","Auto","Off"},
        {"trackers","Public trackers (share IP + hash)","Off","On"},
        {"interval","Refresh (s)",5,3,10},
        {"max","EPUB limit (MiB)",64,16,32,96},
        {"reserve","Reserve (MiB)",100,64,150,200},
        {"covers","Cached covers",24,12,48},
        {"folder","Save in","Books","documents"},
        {"logging","Log","Normal","Errors only"},
        {"compat","Compatibility","Standard","Simple UI"},
    }
    local key="epublibre_v7_options"
    local function read(row)
        local t=store:readSetting(key)
        if type(t)=="table" then
            for i=3,#row do if t[row[1]]==row[i] then return i end end
        end
        return 3
    end
    local function get(k)
        for _,r in ipairs(spec) do if r[1]==k then return r[read(r)] end end
    end
    local function change(row)
        local t={}
        for _,r in ipairs(spec) do t[r[1]]=get(r[1]) end
        local i=read(row)
        t[row[1]]=row[i==#row and 3 or i+1]
        store:saveSetting(key,t)
    end
    return {spec=spec,get=get,change=change,reset=function() store:saveSetting(key,{}) end}
end
