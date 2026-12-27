return function(loadPart,root)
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
    local opt=loadPart("config/options")(G_reader_settings)
    local health=loadPart("services/health")(root,require("libs/libkoreader-lfs"))
    local releases=loadPart("services/releases")(root,ui,ask,msg,"0.8.1")
    local install=loadPart("services/maintenance")(root,ask,msg)
    local start=loadPart("services/transfers")(root,loadPart("core/validate"),ui,nil,nil,opt,health)
    local downloads=loadPart("ui/download")(ui,start,library,msg,opt)
    local warning="Public P2P exposes your IP and may upload pieces. Only download files you may share."
    local function manual()
        ask(warning,function() downloads.download({title="Manual EPUB",author=""},nil) end)
    end
    local fs=require("libs/libkoreader-lfs")
    local net=loadPart("services/background")(root,ui,library.log,msg,opt)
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
        if opt.get("compat")=="Standard" and fs.attributes(path,"mode")=="file" then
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
        library.push("history",book,50)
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
    local function offlineTest()
        local function exists(path) return fs.attributes(root..path,"size") and "present" or "missing" end
        local lines={"ePubLibre 0.8.1","Index: "..exists("data/epl.tsv"),"aria2c: "..exists("aria2c"),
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
    local function runAll()
        if downloads.busy() then return msg("Wait for the transfer to finish.") end
        ask("Run checks and export diagnostics.txt? Includes HTTPS, public DHT queries and Ubuntu metadata with tracker (IP visible, no ISO). Local debug log may contain IPs. Allow 1–3 minutes.",function()
            local rows=health.report()
            local function save()
                local text=table.concat(rows,"\n")
                local f=io.open(root.."diagnostics.txt.tmp","w")
                if f then
                    local w=f:write(text)
                    local ok=f:close()
                    if not (w and ok and os.rename(root.."diagnostics.txt.tmp",root.."diagnostics.txt")) then return msg("Report write failed.") end
                else return msg("Cannot write diagnostics.txt") end
                ui:show(require("ui/widget/textviewer"):new{title="diagnostics.txt",text=text})
            end
            scan("legion sanderson emperador",25,function(step) ui:scheduleIn(0.01,step) end,function(list)
                local found=false
                for _,b in ipairs(list or {}) do if b.id=="14612" then found=true end end
                rows[#rows+1]="Search: "..(found and "OK" or "failed")
                local function probe(line)
                    rows[#rows+1]=line
                    rows[#rows+1]="DHT before: "..health.inspect()
                    local wait=require("ui/widget/infomessage"):new{text="Testing ping + find_node…",dismissable=false}
                    ui:show(wait)
                    health.probe(ui,rows,function()
                        ui:close(wait)
                        if downloads.busy() then rows[#rows+1]="Metadata skipped: busy" return save() end
                        downloads.download({},nil,true,nil,function(ok,detail)
                            local state,n=health.inspect()
                            rows[#rows+1]="Disk cache after (may include seed): "..state
                            rows[#rows+1]="Ubuntu metadata: "..(ok and ("OK · "..detail) or detail)
                            if n==0 then rows[#rows+1]="No saved nodes. DHT unconfirmed." end
                            save()
                        end)
                    end)
                end
                net.fetch("update","0",function(html)
                    probe("DNS + HTTPS: OK · releases "..#loadPart("core/updates")(html))
                end,function(err) probe("HTTPS: "..err) end)
            end)
        end)
    end
    local function cleanup()
        if downloads.busy() or net.busy() then return msg("Wait for active requests to finish.") end
        local cache=root.."cache/"
        if not fs.attributes(cache) then return msg("Cache empty.") end
        local candidates={}
        for file in fs.dir(cache) do
            local path=cache..file
            local t=fs.attributes(path,"modification")
            local cover=file:match("^%d+%.jpg$")
            local stale=file:match("^%d+%-%d+%.part$") or file:match("^%d+%-%d+%.status$")
            if t and fs.attributes(path,"mode")=="file" and (cover or (stale and os.time()-t>86400)) then
                candidates[#candidates+1]={path,t}
            end
        end
        if #candidates==0 then return msg("No removable cache files.") end
        ask("Delete "..#candidates.." cached covers and old HTTP temporary files? DHT and transfers are preserved.",function()
            if downloads.busy() or net.busy() then return msg("Wait for active requests to finish.") end
            local n=0
            for _,v in ipairs(candidates) do
                if fs.attributes(v[1],"modification")==v[2] and fs.attributes(v[1],"mode")=="file" and os.remove(v[1]) then n=n+1 end
            end
            msg(n.." cache files removed.")
        end)
    end
    local function diagnostics()
        local d
        local function option(label,fn)
            return {{text=label,callback=function() ui:close(d) fn() end}}
        end
        d=require("ui/widget/buttondialog"):new{title="ePubLibre 0.8.1 · Diagnostics",buttons={
            option("Run all & export",runAll),
            option("Status & offline test",offlineTest),
            option("HTTPS test",function()
                ask("Check the public ePubLibre releases page?",function()
                    net.fetch("update","0",function(html)
                        local n=#loadPart("core/updates")(html)
                        msg("HTTPS OK · "..n.." entries recognized. Catalog unchanged.")
                    end)
                end)
            end),
            option("Ubuntu metadata test",function()
                ask("Test Ubuntu 24.04.4 metadata only? Peers and tracker see your IP. Local debug log may contain IPs. No ISO. Up to 90 seconds.",function()
                    downloads.download({},nil,true)
                end)
            end),
            option("Clear safe cache",cleanup),
            option("Close",function() end),
        }}
        ui:show(d)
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
            local rows={}
            local function row(text,fn)
                rows[#rows+1]={text=text,callback=function()
                    ui:close(dialog)
                    fn()
                end}
            end
            row("Check for updates",releases.check)
            row("Transfers · "..#library.get("pending"),downloads.pending)
            row("Online details: "..(online and "On" or "Off"),function()
                G_reader_settings:saveSetting("epublibre_online_details",not online)
                msg("Online details: "..(online and "Off" or "On"))
            end)
            row("Result limit: "..settings.limit(),function() msg("Limit: "..settings.cycle()) end)
            for _,v in ipairs(opt.spec) do
                local r=v
                row(r[2]..": "..opt.get(r[1]),function()
                    opt.change(r)
                    msg(r[2]..": "..opt.get(r[1]))
                end)
            end
            row("Reset options",function()
                ask("Reset preferences only? Books and saved lists stay.",function()
                    opt.reset()
                    G_reader_settings:saveSetting("epublibre_online_details",false)
                    G_reader_settings:saveSetting("epublibre_result_limit",50)
                end)
            end)
            row("Clear safe cache",cleanup)
            row("Install local ZIP",function() if releases.busy() then msg("Wait for the update download.") elseif not downloads.busy() then install(false) end end)
            row("Restore 0.6.1",function() if not downloads.busy() then install("factory") end end)
            row("Rollback",function() if not downloads.busy() then install(true) end end)
            dialog=require("ui/widget/menu"):new{title="Settings · Tap to change",item_table=rows,
                width=require("device").screen:getWidth(),onMenuSelect=function(_,item) item.callback() end}
            dialog.close_callback=function() ui:close(dialog) end
            ui:show(dialog)
        end,
        about=function() msg("ePubLibre 0.8.1\n71,506 offline records · Historical index\nOptional Local BitTorrent") end}
end
