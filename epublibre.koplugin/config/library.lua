return function(store)
    local function key(k) return "epublibre_"..k end
    local function get(k) return store:readSetting(key(k)) or {} end
    local function save(k,rows) store:saveSetting(key(k),rows) end
    local function push(k,item,max,toggle)
        local rows,found={},false
        for _,v in ipairs(get(k)) do
            if v.id==item.id then found=true else rows[#rows+1]=v end
        end
        if not toggle or not found then table.insert(rows,1,item) end
        if max then rows[max+1]=nil end
        save(k,rows)
        return not found
    end
    local function log(event)
        if store:readSetting("epublibre_v7_options") and store:readSetting("epublibre_v7_options").logging=="Errors only" and (event:match(" OK$") or event=="Transfer done") then return end
        local rows=get("events")
        table.insert(rows,1,os.date("%m-%d %H:%M ")..event)
        rows[31]=nil
        save("events",rows)
    end
    return {get=get,push=push,log=log}
end
