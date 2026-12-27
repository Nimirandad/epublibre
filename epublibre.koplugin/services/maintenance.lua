return function(root,ask,msg,folder)
    local fs=require("libs/libkoreader-lfs")
    local live=root.."ui/app.lua"
    local backup=live..".previous"
    local zip=(folder or "/mnt/us/").."epl-update.zip"
    local function digest(path)
        local f=io.popen("sha256sum "..path.." 2>/dev/null")
        if not f then return end
        local hash=(f:read("*l") or ""):match("^(%x+)")
        f:close()
        if hash and #hash==64 then return hash end
    end
    local function commit(file,body)
        local tmp=file..".stage"
        local f=io.open(tmp,"wb")
        if not f then return false end
        local w=f:write(body)
        local c=f:close()
        if not w or not c then return false end
        local r=io.open(tmp,"rb")
        if not r then return false end
        local same=r:read("*a")==body
        r:close()
        return same and os.rename(tmp,file)
    end
    local function localFile(path)
        local f=io.open(path,"rb")
        if not f then return end
        local s=f:read(262145)
        f:close()
        if s and #s<=262144 and s:byte(1)~=27 and loadfile(path) then return s end
    end
    return function(rollback)
        if not root:match("^/[%w%._%/-]+/$") then return msg("Unexpected installation path.") end
        local old=localFile(live)
        if not old then return msg("Current file unreadable. Nothing changed.") end
        local candidate
        if rollback=='factory' then
            candidate=[====[return function(loadPart,root)
    local ui=require("ui/uimanager")
    local settings=loadPart("config/settings")(G_reader_settings)
    local lookup=loadPart("core/metadata")
    local library=loadPart("config/library")(G_reader_settings)
    local searchCore=loadPart("core/search")
    local scan=loadPart("core/catalog")(root.."data/epl.tsv",searchCore.matcher,
        function() return library.get("recent") end,searchCore.fold)
    local function msg(text)
        ui:show(require("ui/widget/infomessage"):new{text=text})
    end
    local function ask(text,fn)
        ui:show(require("ui/widget/confirmbox"):new{text=text,ok_callback=fn})
    end
    local start=loadPart("services/transfers")(root,loadPart("core/validate"),ui)
    local downloads=loadPart("ui/download")(ui,start,library,msg)
    local warning="Public P2P exposes your IP and may upload pieces. Only download files you may share."
    local function manual()
        ask(warning,function() downloads.download({title="Manual EPUB",author=""},nil) end)
    end
    local fs=require("libs/libkoreader-lfs")
    local net=loadPart("services/background")(root,ui,library.log,msg)
    local function viewer(book,path)
        ui:show(require("ui/widget/imageviewer"):new{
            file=path,title_text=book.title,caption=book.author,with_title_bar=true})
    end
    local function cover(book)
        local path=net.cover(book.id)
        if fs.attributes(path,"mode")=="file" then return viewer(book,path) end
        ask("Download and cache this cover? The book ID will be sent to images.epublibre.org.",function()
            net.fetch("cover",book.id,function(file) viewer(book,file) end)
        end)
    end
    local function card(book,result)
        local saved
        for _,b in ipairs(library.get("books")) do
            if b.id==book.id and fs.attributes(b.path) then saved=b break end
        end
        local favorite=false
        for _,b in ipairs(library.get("favorites")) do
            if b.id==book.id then favorite=true break end
        end
        local dialog
        local function button(text,fn)
            return {{text=text,callback=function() ui:close(dialog) fn() end}}
        end
        dialog={
            title=book.title.."\n"..book.author..(result and not saved and ("\n"..warning) or ""),
            buttons={
                button("View cover",function() cover(book) end),
                button(favorite and "Remove from favorites" or "Add to favorites",function()
                    msg(library.push("favorites",book,nil,true) and "Added to favorites" or "Removed from favorites")
                end),

                button("Back",function() end),
            },
        }
        local rows=dialog.buttons
        if saved then
            table.insert(rows,1,button("Read now",function() downloads.read(saved) end))
        elseif result then
            table.insert(rows,1,button("Download",function() downloads.download(book,result.hash) end))
        end
        if result and result.description~="" then
            table.insert(rows,2,{{text="Synopsis",callback=function()
                ui:show(require("ui/widget/textviewer"):new{title=book.title,text=result.description})
            end}})
        end
        dialog=require("ui/widget/buttondialog"):new{title=dialog.title,buttons=rows}
        local path=net.cover(book.id)
        if fs.attributes(path,"mode")=="file" then
            local ok=pcall(function()
                local h=math.floor(require("device").screen:getHeight()*0.19)
                local thumb=require("ui/widget/imagewidget"):new{
                    file=path,width=math.floor(h*2/3),height=h,scale_factor=0}
                dialog:addWidget(require("ui/widget/container/centercontainer"):new{
                    dimen=require("ui/geometry"):new{w=dialog:getAddedWidgetAvailableWidth(),h=h},
                    thumb})
            end)
            if not ok then library.log("Thumbnail unavailable") end
        end
        ui:show(dialog)
    end
    local function details(book)
        library.push("history",book,40)
        for _,b in ipairs(library.get("books")) do
            if b.id==book.id and fs.attributes(b.path) then return card(book) end
        end
        local function offline() card(book) end
        local function fetch()
            local active=true
            local loading
            loading=require("ui/widget/buttondialog"):new{title="Loading book details…",dismissable=false,
                buttons={{{text="Use offline",callback=function()
                    active=false
                    ui:close(loading)
                    offline()
                end}}}}
            ui:show(loading)
            local function show(result,err)
                if not active then return end
                active=false
                ui:close(loading)
                card(book,result)
                if err then msg(err) end
            end
            net.fetch("detail",book.id,function(html)
                if not active then return end
                local result,err=lookup(html)
                if not result then return show(nil,err) end
                if fs.attributes(net.cover(book.id)) then return show(result) end
                net.fetch("cover",book.id,function() show(result) end,function() show(result) end)
            end,function(err) show(nil,err) end)
        end
        if G_reader_settings:readSetting("epublibre_online_details") then return fetch() end
        ui:show(require("ui/widget/confirmbox"):new{
            text="Load covers and summaries automatically? Book IDs will be sent to ePubLibre. Change this in Settings.",
            ok_text="Enable",cancel_text="Offline",
            ok_callback=function() G_reader_settings:saveSetting("epublibre_online_details",true) fetch() end,
            cancel_callback=offline})
    end
    local function update()
        ask("Check ePubLibre’s latest releases? Up to 500 recent entries are kept separately.",function()
            net.fetch("update","0",function(html)
                local rows=loadPart("core/updates")(html)
                if #rows==0 then library.log("No usable updates") return msg("No valid entries. Catalog unchanged.") end
                local count=0
                for i=#rows,1,-1 do
                    if library.push("recent",rows[i],500) then count=count+1 end
                end
                library.log("Latest releases: "..count.." new")
                msg(count.." added to recent releases. Offline index preserved.")
            end)
        end)
    end
    local function diagnostics()
        local function exists(path) return fs.attributes(root..path,"size") and "present" or "missing" end
        local lines={"ePubLibre 0.6.1","Index: "..exists("data/epl.tsv"),"aria2c: "..exists("aria2c"),
            "Favorites: "..#library.get("favorites"),"Recent releases: "..#library.get("recent")}
        for i,event in ipairs(library.get("events")) do
            if i<=5 then lines[#lines+1]=event end
        end
        ask(table.concat(lines,"\n").."\nRun offline search test?",function()
            scan("legion sanderson emperador",25,function(step) ui:scheduleIn(0.01,step) end,function(rows)
                local status="Index test failed"
                for _,row in ipairs(rows or {}) do if row.id=="14612" then status="Index test passed" end end
                library.log(status)
                msg(status)
            end)
        end)
    end
    local function results(books,err)
        if err then return msg(err) end
        if #books==0 then return msg("No matches in the offline index.") end
        local items={}
        for _,book in ipairs(books) do
            items[#items+1]={text=book.title.." — "..book.author,book=book}
        end
        local menu=require("ui/widget/menu"):new{
            title="ePubLibre · "..#items.." results",item_table=items,
            width=require("device").screen:getWidth(),
            onMenuSelect=function(_,item) details(item.book) end,
        }
        menu.close_callback=function() ui:close(menu) end
        ui:show(menu)
    end
    local function search()
        local dialog
        local function submit()
            local q=dialog:getInputText()
            ui:close(dialog)
            local cancel,progress
            progress=require("ui/widget/infomessage"):new{
                text="Searching offline… Tap to cancel.",
                dismiss_callback=function() if cancel then cancel() end end,
            }
            ui:show(progress)
            cancel=scan(q,settings.limit(),function(step) ui:scheduleIn(0.01,step) end,
                function(rows,err)
                    cancel=nil
                    ui:close(progress)
                    results(rows,err)
                end)
        end
        dialog=require("ui/widget/inputdialog"):new{
            title="ePubLibre · Offline search",input_hint="Title or author",
            buttons={{{text="Cancel",callback=function() ui:close(dialog) end},
                {text="Search",is_enter_default=true,callback=submit}}},
        }
        ui:show(dialog)
        dialog:onShowKeyboard()
    end
    return {search=search,transfer=manual,books=downloads.books,
        favorites=function() results(library.get("favorites")) end,
        history=function() results(library.get("history")) end,
        diagnostics=diagnostics,update=update,
        settings=function()
            local online=G_reader_settings:readSetting("epublibre_online_details")
            local dialog
            dialog=require("ui/widget/buttondialog"):new{title="Settings",buttons={
                {{text="Online details: "..(online and "On" or "Off"),callback=function()
                    G_reader_settings:saveSetting("epublibre_online_details",not online)
                    ui:close(dialog)
                end}},
                {{text="Result limit: "..settings.limit().." · Change",callback=function()
                    ui:close(dialog)
                    msg("Result limit: "..settings.cycle())
                end}},
            }}
            ui:show(dialog)
        end,
        about=function() msg("ePubLibre 0.6.1\n71,506 offline records · Historical index\nOptional Local BitTorrent") end}
end
]====]
        elseif rollback then
            candidate=localFile(backup)
            if not candidate or digest(backup)~=G_reader_settings:readSetting("epl_previous_sha") or not digest(backup) then
                return msg("No previous local update. Select Restore 0.6.1.")
            end
        else
            local n=fs.attributes(zip,"size")
            if not n or n>524288 then return msg("Provide /mnt/us/epl-update.zip (max 512 KiB).") end
            local f=io.popen("unzip -p "..zip.." app.lua 2>/dev/null | head -c 262145")
            if not f then return msg("Cannot read update.") end
            candidate=f:read("*a")
            f:close()
            if #candidate>262144 or not candidate:match("^%-%- ePubLibre %d+%.%d+%.%d+ ") or
                not (loadstring or load)(candidate) then return msg("Invalid app.lua. Nothing changed.") end
        end
        if old==candidate then return msg("Already installed.") end
        local hash=digest(rollback=="factory" and live or rollback and backup or zip)
        if not hash then return msg("SHA-256 unavailable.") end
        local prompt=rollback=="factory" and "Restore original 0.6.1? Current SHA-256:" or rollback and "Restore previous version?" or "Trusted update only. Compare ZIP SHA-256 with the publisher before accepting."
        ask(prompt.."\n"..hash:sub(1,32).."\n"..hash:sub(33),function()
            if localFile(live)~=old or digest(rollback=="factory" and live or rollback and backup or zip)~=hash then return msg("Files changed. Aborted.") end
            if not commit(backup,old) then return msg("Backup failed. No changes.") end
            local sha=digest(backup)
            if not sha or sha~=digest(live) then return msg("Backup mismatch. Aborted.") end
            G_reader_settings:saveSetting("epl_previous_sha",sha)
            if not commit(live,candidate) then return msg("Install failed. Original retained.") end
            msg("Installed. Exit and reopen KOReader.")
        end)
    end
end
