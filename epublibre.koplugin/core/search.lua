local M={}
local function fold(q)
 for _,v in ipairs({"áa","ée","íi","óo","úu","üu","ñn","Áa","Ée","Íi","Óo","Úu","Üu","Ñn"}) do q=q:gsub(v:sub(1,2),v:sub(3)) end
 return q:lower()
end
function M.matcher(query)
    local terms={}
    for word in fold(query):gmatch("%S+") do terms[#terms+1]=word end
    if #terms==0 then return nil end
    table.sort(terms,function(a,b) return #a>#b end)
    return function(key)
        for _,term in ipairs(terms) do
            if not key:find(term,1,true) then return false end
        end
        return true
    end
end
M.fold=fold
return M
