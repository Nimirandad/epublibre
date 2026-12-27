return function(html)
    local title=html:match("<title>(.-)</title>") or ""
    if title:find("sobrecargado",1,true) then return nil,"Server busy. Try again later." end
    local hash=html:match("magnet:%?xt=urn:btih:(%x+)")
    if title=="" or not hash or #hash~=40 then return nil,"Unsupported or missing online entry." end
    local desc=html:match('Sinopsis</div>%s*<div class="ali_justi">%s*<span>(.-)</span>') or ""
    desc=desc:gsub("<.->"," "):gsub("\r"," "):gsub("%s+"," "):gsub("&amp;","&")
    return {title=title,hash=hash:lower(),description=desc}
end
