return function(store)
    local key="epublibre_result_limit"
    local function limit()
        local n=store:readSetting(key)
        if n==25 or n==100 then return n end
        return 50
    end
    return {limit=limit,cycle=function()
        local nextLimit=({[25]=50,[50]=100,[100]=25})[limit()]
        store:saveSetting(key,nextLimit)
        return nextLimit
    end}
end
