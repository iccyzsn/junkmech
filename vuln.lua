-- ZENX | External Lua Analytics Dashboard
-- Runtime: LÖVE 11.4+ (https://love2d.org)
-- Single-file application. Drag an AbsoluteDumper .lua archive onto the window.
-- This tool parses the archive as TEXT. It never executes captured game code,
-- connects to Roblox, invokes remotes, or modifies game state.

local APP = {
    name = "ZENX",
    version = "1.0.0",
    subtitle = "JUNK MECHANICS / EXTERNAL INTELLIGENCE",
    bg = {0.035, 0.035, 0.045},
    panel = {0.075, 0.075, 0.09},
    panel2 = {0.105, 0.105, 0.125},
    line = {0.22, 0.19, 0.22},
    text = {0.93, 0.92, 0.94},
    muted = {0.57, 0.55, 0.60},
    red = {0.94, 0.16, 0.22},
    red2 = {0.55, 0.07, 0.12},
    green = {0.25, 0.82, 0.55},
    amber = {0.98, 0.68, 0.25},
}

local state = {
    tab = "Overview", query = "", archive = nil, archiveName = "No archive imported",
    records = {}, paths = {}, vehicles = {}, vehicleCatalog = {}, auctions = {}, tasks = {}, parts = {}, pricing = {},
    sourceBytes = 0, recordCount = 0, moduleCount = 0, localCount = 0,
    placeId = "—", gameName = "Waiting for source archive",
    selectedRecord = nil, scroll = 0, toast = "Drop a .lua dump onto this window to begin",
    toastTime = 6, cash = "", networth = "", xp = "", ownedCars = "",
    config = { accent = "crimson", compact = false },
    buttons = {}, inputFocus = nil, dragging = false, dragDX = 0, dragDY = 0,
    win = {x = 70, y = 48, w = 1120, h = 720},
}

local fontCache = {}
local function F(size)
    size = size or 12
    if not fontCache[size] then fontCache[size] = love.graphics.newFont(size) end
    return fontCache[size]
end

local function color(c, a)
    love.graphics.setColor(c[1], c[2], c[3], a or 1)
end
local function money(n)
    n = tonumber(n) or 0
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return "$" .. out
end
local function comma(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    return s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end
local function trim(s) return (s or ""):gsub("^%s+", ""):gsub("%s+$", "") end
local function lower(s) return string.lower(s or "") end
local function has(s, q) return lower(s):find(lower(q), 1, true) ~= nil end
local function rect(x,y,w,h,r,c)
    color(c); love.graphics.rectangle("fill", x,y,w,h,r or 8)
end
local function outline(x,y,w,h,r,c)
    color(c); love.graphics.setLineWidth(1); love.graphics.rectangle("line",x,y,w,h,r or 8)
end
local function txt(s,x,y,font,c)
    color(c or APP.text); love.graphics.setFont(font or love.graphics.getFont())
    love.graphics.print(tostring(s or ""), x, y)
end
local function center(s,x,y,w,font,c)
    font = font or love.graphics.getFont()
    txt(s, x + (w-font:getWidth(s))/2, y, font, c)
end
local function toast(s)
    state.toast, state.toastTime = s, 4
end

local function parseArchive(source, filename)
    local records, paths, vehicles, vehicleCatalog, auctions, tasks, parts, pricing = {}, {}, {}, {}, {}, {}, {}, {}
    local place = source:match("%-%- PlaceId:%s*(%d+)") or "—"
    local game = source:match("%-%- Game:%s*(.-)\n") or "Junk Mechanics"
    local n = 0
    for block in source:gmatch("%-%- RECORD:.-%-%- END RECORD:[^\n]*") do
        n = n + 1
        local path = block:match("%-%- PATH:%s*(.-)\n") or "Unknown"
        local class = block:match("%-%- CLASS:%s*(.-)\n") or "Unknown"
        local target = block:match("%-%- TARGET:%s*(.-)\n") or "?"
        local bytes = tonumber(block:match("%-%- SOURCE BYTES:%s*(%d+)")) or 0
        local body = block:match("%-%- SOURCE BYTES:.-\n%-%- =+\n(.-)\n%-%- =+\n%-%- END RECORD:") or ""
        local item = {path=path,class=class,target=target,bytes=bytes,body=body,bodySize=#body}
        records[#records+1] = item
        paths[path] = (paths[path] or 0) + 1
        if class == "ModuleScript" then state.moduleCount = state.moduleCount + 1 end
        if class == "LocalScript" then state.localCount = state.localCount + 1 end

        -- Read-only extraction of auction lot configuration from captured text.
        if has(path, "Bids.Config") then
            local minNW
