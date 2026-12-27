local function clean(s)
    return (s:gsub("&amp;","&"):gsub("&quot;",'"'):gsub("&#39;","'"):gsub("%s+"," "):match("^%s*(.-)%s*$"))
end
return function(html)
    local list,seen={},{}
    for id,title,body in html:gmatch([[/libro/detalle/(%d+)"[^>]-title="([^"]+)"[^>]-data%-content='(.-)'>]]) do
        local author=body:match('user_silhouette[^>]*>%s*([^<]+)<')
        if author and not seen[id] and #author<512 and #title<512 then
            seen[id]=true
            list[#list+1]={id=id,title=clean(title),author=clean(author)}
        end
    end
    return list
end
