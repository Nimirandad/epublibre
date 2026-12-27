return function(ui,start,library,msg,opt)
    local busy=false
    local function read(book)
        if not require("libs/libkoreader-lfs").attributes(book.path) then return msg("Book moved or missing.") end
        require("apps/reader/readerui"):showReader(book.path)
    end
    local function dialog(title,rows)
        local modal
        local buttons={}
        for _,row in ipairs(rows) do
            local fn=row[2]
            buttons[#buttons+1]={{text=row[1],callback=function()
                ui:close(modal)
                if fn then fn() end
            end}}
        end
        modal=require("ui/widget/buttondialog"):new{title=title,buttons=buttons}
        ui:show(modal)
    end
    local function books()
        local rows={}
        for _,book in ipairs(library.get("books")) do
            local b=book
            rows[#rows+1]={text=b.title.." — "..b.author,callback=function() read(b) end}
        end
        if #rows==0 then return msg("No completed downloads yet.") end
        local menu=require("ui/widget/menu"):new{title="My Library",item_table=rows,
            width=require("device").screen:getWidth(),onMenuSelect=function(_,item) item.callback() end}
        menu.close_callback=function() ui:close(menu) end
        ui:show(menu)
    end
    -- Remove only known auxiliary files from a completed transfer.
    local function cleanTransfer(source)
        local fs=require("libs/libkoreader-lfs")
        local dir=source:match("^(.*)/book%.epub$")
        if not dir then return false end
        local hash=dir:match("^/mnt/us/Books/BT%-(%x+)%-%d+%-%d+$")
            or dir:match("^/mnt/us/documents/BT%-(%x+)%-%d+%-%d+$")
        if not hash or #hash~=40 or fs.attributes(source) then return false end
        local f=io.open(dir.."/download.exit","r")
        if not f then return false end
        local code=f:read("*n") f:close()
        if code~=0 then return false end
        local allowed={ [hash..".torrent"]=true, ["phase.txt"]=true, cancel=true,
            ["metadata.log"]=true,["download.log"]=true,["metadata.exit"]=true,
            ["download.exit"]=true,["metadata.exit.old"]=true,["download.exit.old"]=true,
            ["book.epub.aria2"]=true,[hash..".torrent.aria2"]=true }
        local names={}
        for name in fs.dir(dir) do
            if allowed[name] and fs.attributes(dir.."/"..name,"mode")=="file" then
                names[#names+1]=name
            end
        end
        local ok=true
        for _,name in ipairs(names) do if not os.remove(dir.."/"..name) then ok=false end end
        return fs.rmdir(dir) and ok or false
    end
    -- Publish only the verified EPUB before removing transfer diagnostics.
    local function publish(book,source)
        local fs=require("libs/libkoreader-lfs")
        local root="/mnt/us/documents/"
        local title=tostring(book.title or "Book")
        title=title:gsub('[%c/\\:*?"<>|]','_'):gsub('^%s+',''):gsub('[%s%.]+$','')
        if title=="" then title="Book" end
        if #title>180 then
            local cut=181
            while cut>1 and title:byte(cut) and title:byte(cut)>=128 and title:byte(cut)<192 do cut=cut-1 end
            title=title:sub(1,cut-1)
        end
        if not fs.attributes(root) and not fs.mkdir(root) then return nil,"Cannot create documents." end
        local dest=root..title..".epub"
        local n=2
        while fs.attributes(dest) do
            dest=root..title.." ("..n..").epub"
            n=n+1
        end
        if not os.rename(source,dest) then return nil,"Cannot move EPUB. Recover from Settings > Transfers." end
        return dest
    end
    local function done(b)
        dialog("Ready to read\n"..b.title,{{"Read now",function() read(b) end},
            {"Plugin download history",books},{"Close"}})
    end
    local function download(book,h,probe,resume,finish)
        if not probe and opt and not resume then
            for _,pending in ipairs(library.get("pending")) do
                if (h and pending.hash==h) or (book.id and pending.id==book.id) then
                    return msg("Already queued. Use Settings > Transfers.")
                end
            end
        end
        if busy then return msg("Download already in progress.") end
        local cancel,modal,last,paused,job
        busy=true
        local function update(text)
            if text~=last then modal:setTitle(text) last=text end
        end
        modal=require("ui/widget/buttondialog"):new{title="Preparing…",dismissable=false,
            buttons={{{text="Cancel",callback=function()
                if cancel and cancel() then update("Cancelling…") else msg("Could not cancel.") end
            end}}}}
        if not probe and opt then
            local rows=modal.buttons
            table.insert(rows,1,{{text="Pause",callback=function()
                if cancel and cancel() then paused=true update("Pausing…") end
            end}})
            modal=require("ui/widget/buttondialog"):new{title="Preparing…",dismissable=false,buttons=rows}
        end
        ui:show(modal)
        local status=""
        local function event(stage,value,phase,pct)
            if stage=="job" then
                job={title=book.title,author=book.author,id=book.id or pct,hash=pct,dir=value,phase=phase}
                library.push("pending",job)
                return
            end
            if stage=="stats" then
                status="\n"..value
                if phase=="metadata" then return update("Finding peers and metadata…"..status) end
                if not pct then return update("Downloading…"..status) end
                return
            end
            if stage=="metadata" then return update("Finding peers and metadata…") end
            if stage=="checking" then return update("Checking EPUB…") end
            if stage=="download" then
                if not value then return update("Downloading…") end
                local n=math.floor(value/10)
                return update("Downloading · "..value.."%\n"..("■"):rep(n)..("□"):rep(10-n)..status)
            end
            busy=false
            ui:close(modal)
            library.log("Transfer "..stage)
            if finish then return finish(stage=="probe_ok",value or stage) end
            local completedSource
            if stage=="done" then
                completedSource=value
                local path,err=publish(book,value)
                if not path then return msg(err) end
                value=path
            end
            if job and (stage=="done" or (stage=="cancelled" and not paused)) then library.push("pending",job,nil,true) end
            if stage=="cancelled" and paused then return msg("Paused. Settings > Transfers to resume.") end
            if stage=="probe_ok" then return msg("Ubuntu metadata received via DHT or tracker. No ISO downloaded.") end
            if stage=="error" then
                library.log(value:match("^[^\n]+") or "Error")
                return msg(value)
            end
            if stage=="cancelled" then return msg("Cancelled. Partial files retained.") end
            local b={title=book.title,author=book.author,id=book.id or value,path=value}
            library.push("books",b)
            if completedSource then
                local ok,cleaned=pcall(cleanTransfer,completedSource)
                if not ok or not cleaned then library.log("Auxiliary files retained: cleanup incomplete") end
            end
            done(b)
        end
        local ok,result=pcall(start,h,event,probe,resume)
        if ok then cancel=result else event("error","Transfer could not start.") end
    end
    return {download=download,books=books,read=read,busy=function() return busy end,
        pending=function()
            if busy then return msg("Transfer active.") end
            local rows={}
            for _,v in ipairs(library.get("pending")) do
                local b=v
                rows[#rows+1]={text=b.title.." · "..b.phase,callback=function()
                    dialog("Public P2P. Resume only files you may share.",{
                        {"Resume / recover",function() download(b,b.hash,false,b.dir) end},
                        {"Forget entry (keep files)",function() library.push("pending",b,nil,true) end},
                        {"Back"}})
                end}
            end
            if #rows==0 then return msg("No pending transfers.") end
            local m=require("ui/widget/menu"):new{title="Transfers",item_table=rows,width=require("device").screen:getWidth(),onMenuSelect=function(_,item) item.callback() end}
            m.close_callback=function() ui:close(m) end
            ui:show(m)
        end}
end
