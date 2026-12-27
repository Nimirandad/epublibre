local Plugin = require("ui/widget/container/widgetcontainer"):extend{
    name="epublibre", is_doc_only=false,
}
local root = assert(debug.getinfo(1,"S").source:match("^@(.*/)"))
if root=="plugins/epublibre.koplugin/" or root=="./plugins/epublibre.koplugin/" then root="/mnt/us/koreader/plugins/epublibre.koplugin/" end
local function loadPart(name)
    return dofile(root .. name .. ".lua")
end

function Plugin:init()
    self.ui.menu:registerToMainMenu(self)
end

function Plugin:addToMainMenu(items)
    local function open(action)
        return function()
            local ok, problem = pcall(function()
                if not self.app then
                    self.app = loadPart("ui/app")(loadPart,root)
                end
                self.app[action]()
            end)
            if not ok then
                require("logger").warn("ePubLibre",problem)
                require("ui/uimanager"):show(require("ui/widget/infomessage"):new{
                    text="ePubLibre: "..tostring(problem)})
            end
        end
    end
    items.epublibre = {text="ePubLibre",sorting_hint="search",sub_item_table={
        {text="Search by title or author",callback=open("search")},
        {text="My Library",callback=open("books")},
        {text="Favorites",callback=open("favorites")},
        {text="History",callback=open("history")},
        {text="Update catalog",callback=open("update")},
        {text="Diagnostics",callback=open("diagnostics")},
        {text="Local BitTorrent",callback=open("transfer")},
        {text="Settings",callback=open("settings")},
        {text="About",callback=open("about")},
    }}
end
return Plugin
