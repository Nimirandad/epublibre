-- The caller schedules one batch at a time. No full catalog in memory.
return function(path,matcher,extra,fold)
    return function(query,limit,schedule,finish)
        local match=matcher(query)
        if not match then return finish(nil,"Enter a title or author.") end
        local file=io.open(path,"rb")
        if not file then return finish(nil,"Missing data/epl.tsv") end
        local rows={}
        local seen={}
        for _,book in ipairs(extra and extra() or {}) do
            seen[book.id]=true
            if match(fold(book.title.." "..book.author)) then
                rows[#rows+1]=book
                if #rows>=limit then file:close() return finish(rows) end
            end
        end
        local function close()
            if file then file:close() file=nil end
        end
        local function step()
            if not file then return end
            for i=1,1500 do
                local line=file:read("*l")
                if not line then close() return finish(rows) end
                local key=line:match("^[^\t]*\t[^\t]*\t[^\t]*\t(.*)$") or ""
                if match(key) then
                    local id,title,author=line:match("^(%d+)\t([^\t]+)\t([^\t]*)\t")
                    if id and not seen[id] then
                        rows[#rows+1]={id=id,title=title,author=author}
                        if #rows>=limit then close() return finish(rows) end
                    end
                end
            end
            schedule(step)
        end
        schedule(step)
        return close
    end
end
