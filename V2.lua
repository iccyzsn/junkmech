--[=[
================================================================================
 ZENX — PREMIUM VEHICLE INTELLIGENCE  ·  v2.14.0
 Game: [UPD] Junk Mechanics · PlaceId 70435795041539
================================================================================
 SINGLE-FILE EXECUTOR SCRIPT (client-side only, authorized game interfaces).

 WHAT IS REAL DATA vs WHAT IS NOT ACCESSIBLE (read this first):
 - Player money / net worth / owned vehicles / owned garages / playtime /
   XP / cars sold  -> read from the game's OWN replicated player profile
   (ReplicaService "ReplicaClient" profile replica) exactly like the game's
   own HUD does. 100% server-authoritative, replicated to the client.
 - Net worth is computed with the game's own Analytics.Networth module
   (sources: Cash / Trade Tokens / Vehicles / Garages) — identical numbers
   to the in-game "Networth" frame.
 - Live junkyard vehicles are discovered via the game's own CollectionService
   tag "JunkVehicle" with attributes VehicleName / JunkTier / JunkPrice /
   Grade / JunkSpawnId / JunkSpawnedAt — the same contract the game's
   JunkSpawn controller uses. Junkyard names come from the game's own
   Junkyards module (Roadside / Industrial / Regional / Elite Junkyard).
 - Vehicle catalog (74 cars, tiers 1-5, prices, image ids) mirrors the
   game's own ReplicatedStorage.Shared.Data.Vehicles.Data module.
 - Spawn notifications are driven by CollectionService events (no polling,
   no fabricated chat reading): the game itself sets AnnounceInChat for
   tiers 1-5; we surface tiers 3-5 as styled cards, deduped by JunkSpawnId.

 NOT ACCESSIBLE TO ANY CLIENT SCRIPT (displayed as UNAVAILABLE, never faked):
 - Lifetime totals money earned / spent (server analytics only)
 - Total cars purchased (lifetime) — only CarsSold is replicated in Stats
 - Properties owned (no replicated source; this game has no property system)
 - Historical net worth % change before this session (no historical series)

 TELEPORTS use the same movement the game allows for the local character
 (PivotTo + velocity zeroing) to stand next to a junkyard vehicle, with
 re-validation of the target instance right before the move.

 CONFIG persistence uses writefile/readfile when the executor provides it;
 otherwise it falls back to safe session-only defaults (status shown in
 Settings). All loops are event-driven or throttled; every connection is
 tracked and disconnected on cleanup. Press P / RightShift to toggle,
 Escape closes. Tool "Car Tracker" appears in your Backpack.

 v2.4: mobile-first glass shell; compact profile/cash/XP header; portrait
       bottom dock with gesture-safe padding; landscape 70px navigation rail;
       no desktop window controls; single accent and consistent hairline strokes.
 v2.5: wider 480px overlay cap; softer glass corners and hairline borders;
       dashboard analytics consolidated into a clean quick-stats list; removed
       collection value, vehicle extremes, and session earned/spent dashboard stats.
 v2.6: expanded responsive overlay cap to 560px; moderately tightened spacing,
       card heights, and internal padding while preserving readable type and touch targets.
 v2.7: refined panel gutters/radii, increased responsive width to 640px,
       debounced touch toggles/navigation, added slider drag threshold, and
       expanded ESP maximum distance to 10,000 studs.
 v2.8: authoritative catalog sync (current game dump: 74 keyed vehicle records),
       map-safe garage iteration, trading-listed car inclusion, exact game price
       key resolution, richer profile stats, resilient replica binding/retry,
       top-three owned cars by tier, separate content scale, minimize-to-pill,
       overlay dropdowns, unified surface radii, and 620px responsive width.
 v2.9: true shared radius tiers and continuous surface strokes; fixed
       viewport-compensated content scale; right-anchored minimize control;
       direct logo asset support and backpack texture; redesigned Stock and Alerts.
 v2.10: Unslop design pass: deliberate 4px spacing rhythm, graphite surfaces,
        quiet hairlines, nested radius tokens, restrained type and sentence-case
        labels; vehicle imagery is no longer overlaid with gradients; logo and
        Car Tracker use the supplied Roblox image asset ID.
 v2.11: refined dashboard composition, horizontal featured-car rail, four key
        account metrics, native halftone atmosphere, draggable restore pill,
        consistent glass layering and a safer touch drag/click distinction.
 v2.12: repaired clipped card strokes with scroll gutters and overflow-safe
        card surfaces; fixed featured-car values and expanded the rail to six;
        added optional session-only Discord/Telegram delivery and a Server tab.
 UI design principles adapted from Unslop by Damir Sokolovsky, CC BY 4.0:
 https://github.com/heydamir/unslop
 UI process: evidence-led requirements, semantic tokens, screenshot inspection,
 responsive layout checks, interaction lifecycle review and explicit limitations.
 v2.13: six cars in a 3 × 2 grid; safe-area shell position; inset shell edge;
         glyph-free dropdowns; adaptive Stock filters; image-ready webhooks;
         player-limit and auto-hop controls in the Server page.
 TELEPORT defaults to LIVE STOCK — only vehicles actually in the world
 right now, available ones first, with live distance / price / location
 per card (FULL CATALOG view still one click away); ESP adds a neon
 Highlight outline, junkyard location on billboards and per-tier live
 counts; notification history auto-refreshes while the page is open.
================================================================================
]=]

-- Services -------------------------------------------------------------------
local Players            = game:GetService("Players")
local RunService         = game:GetService("RunService")
local TweenService       = game:GetService("TweenService")
local UserInputService   = game:GetService("UserInputService")
local CollectionService  = game:GetService("CollectionService")
local HttpService        = game:GetService("HttpService")
local TeleportService     = game:GetService("TeleportService")
local Workspace          = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
while LocalPlayer == nil do
        task.wait(0.05)
        LocalPlayer = Players.LocalPlayer
end
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui", 10)

-- Environment guards ----------------------------------------------------------
local genv = _G
do
        local ok = pcall(function() genv = getgenv and getgenv() or _G end)
        if not ok then genv = _G end
end
local HAS_WRITEFILE = false
local HAS_READFILE  = false
pcall(function()
        if type(writefile) == "function" then HAS_WRITEFILE = true end
        if type(readfile) == "function"  then HAS_READFILE  = true end
end)

-- Reload / duplicate-instance protection ---------------------------------------
-- If a previous copy of this hub is alive, ask it to clean itself up first.
if type(genv.__ZENX_CAR_TRACKER_CLEANUP) == "function" then
        pcall(genv.__ZENX_CAR_TRACKER_CLEANUP)
        genv.__ZENX_CAR_TRACKER_CLEANUP = nil
        task.wait(0.1)
end
for _, guiName in ipairs({"ZCT_Hub", "ZCT_Toasts", "ZCT_Notifs", "ZCT_Mini"}) do
        pcall(function()
                local old = PlayerGui:FindFirstChild(guiName)
                if old then old:Destroy() end
        end)
end
pcall(function()
        for _, holder in ipairs({LocalPlayer:FindFirstChild("Backpack"), LocalPlayer.Character}) do
                if holder then
                        local oldTool = holder:FindFirstChild("Car Tracker")
                        if oldTool and oldTool:GetAttribute("ZCT_Marker") == true then
                                oldTool:Destroy()
                        end
                end
        end
end)

-- Namespace forward declarations (order-free wiring) --------------------------
local Utils, Conf, Cat, Profile, LiveV = {}, {}, {}, {}, {}
local ESPSys, Notif, Comp, Shell, Pages, Main, ServerFinder = {}, {}, {}, {}, {}, {}, {}

local VERSION   = "2.14.0"
local BUILD     = "Junk Mechanics · PlaceId 70435795041539"
local CONFIG_FILE = "zct_config.json"
-- User-provided Roblox image asset used for both the ZENX brand mark and tool icon.
local LOGO_IMAGE_ID = "rbxassetid://79574630624088"
local TOOL_TEXTURE_ID = "rbxassetid://79574630624088"

-- Optional local background image. The loader checks the executor's working
-- folder plus common workspace/assets subfolders. Set BG_IMAGE_ASSET_ID to a
-- published Roblox image asset ID to avoid local-file executor dependencies.
local BG_IMAGE_FILE = "ZenX-Background.png"
local BG_IMAGE_ASSET_ID = "" -- example: "rbxassetid://1234567890"
local BG_IMAGE_PATHS = {
        BG_IMAGE_FILE,
        "workspace/" .. BG_IMAGE_FILE,
        "Workspace/" .. BG_IMAGE_FILE,
        "Assets/" .. BG_IMAGE_FILE,
        "assets/" .. BG_IMAGE_FILE,
}

local function hasUsableLogoImageId(value)
        return type(value) == "string"
                and value:match("^rbxassetid://%d+$") ~= nil
                and value ~= "rbxassetid://0"
end

local CONNS = {}          -- application-lifetime RBXScriptConnections
local SHELL_CONNS = {}    -- global-input listeners tied to the rebuildable UI shell
local LOOPS_STOP = false  -- set true by cleanup; loops exit
local alive = true

local function bind(conn)
        if conn then table.insert(CONNS, conn) end
        return conn
end
local function bindAll(list)
        for i = 1, #list do bind(list[i]) end
end
local function bindShell(conn)
        if conn then table.insert(SHELL_CONNS, conn) end
        return conn
end
local function clearShellConnections()
        for i = #SHELL_CONNS, 1, -1 do
                pcall(function() SHELL_CONNS[i]:Disconnect() end)
                table.remove(SHELL_CONNS, i)
        end
end

-- Delayed callbacks are owned by the app lifecycle and cancelled on cleanup.
local TASKS = {}
local function schedule(delaySeconds, callback)
        local thread
        thread = task.delay(math.max(0, tonumber(delaySeconds) or 0), function()
                TASKS[thread] = nil
                if not alive then return end
                local ok, err = pcall(callback)
                if not ok then
                        warn("[ZENX] Scheduled callback failed: " .. tostring(err))
                end
        end)
        TASKS[thread] = true
        return thread
end

--]] CONFIG ---------------------------------------------------------------------
local CONFIG_DEFAULT = {
        -- interface
        uiScale         = 1,
        contentScale    = 1.0, -- independent inner scale; default fills the page canvas
        accent          = "orange",   -- fixed Signal Orange theme accent
        uiThemeVersion  = 3,
        blurEnabled     = true, -- native Roblox BlurEffect used as the glass backdrop
        animations      = true,
        sidebarCollapsed= false,
        atmosphereEnabled = true,
        miniX = -1,
        miniY = -1,
        -- esp / tracker
        espGlobal       = true,
        espT1 = false, espT2 = false, espT3 = true, espT4 = true, espT5 = true,
        espShowName     = true,
        espShowTier     = true,
        espShowDist     = true,
        espShowPrice    = true,
        espShowLoc      = true,
        espHighlight    = true,
        espMaxDist      = 2000,
        espMaxLabels    = 30,
        espColorMode    = "tier",     -- tier | custom
        espCustomColor  = "violet",
        espSortDist     = true,
        -- notifier
        notifEnabled    = true,
        notifSound      = true,
        notifDuration   = 6,
        notifMax        = 4,
        notifPosition    = "Right",   -- Right | Left
        notifT3 = true, notifT4 = true, notifT5 = true,
        -- teleport page
        teleMode       = "live",    -- live | catalog
        teleAvailable  = true,
        teleTier       = "all",
        teleLocation   = "all",
        teleSort       = "tier",
}
local CONFIG = {}

function Utils.shallowCopy(t)
        local out = {}
        for k, v in pairs(t) do out[k] = v end
        return out
end

-- Executor HTTP adapter. Secrets are never included in logs or config files.
function Utils.httpRequest(method, url, payload, allowGetFallback)
        method = string.upper(tostring(method or "GET"))
        local requestFn
        pcall(function()
                if syn and type(syn.request) == "function" then requestFn = syn.request end
        end)
        if not requestFn then
                pcall(function()
                        if http and type(http.request) == "function" then requestFn = http.request end
                end)
        end
        if not requestFn and type(http_request) == "function" then requestFn = http_request end
        if not requestFn and type(request) == "function" then requestFn = request end

        local body = payload ~= nil and HttpService:JSONEncode(payload) or nil
        if requestFn then
                local ok, response = pcall(requestFn, {
                        Url = url, Method = method,
                        Headers = body and { ["Content-Type"] = "application/json" } or nil,
                        Body = body,
                })
                if ok then
                        if type(response) == "string" then return response, 200, nil end
                        if type(response) == "table" then
                                local responseBody = response.Body or response.body or ""
                                local status = tonumber(response.StatusCode or response.ResponseCode or response.Status
                                        or (response.Success == true and 200) or 0) or 0
                                if status == 0 and responseBody ~= "" then status = 200 end
                                if status > 0 or responseBody ~= "" then
                                        return tostring(responseBody), status, response
                                end
                                if method ~= "GET" or allowGetFallback ~= true then
                                        local detail = response.StatusMessage or response.Message or response.Error or "Empty HTTP response"
                                        return nil, status, tostring(detail)
                                end
                        end
                elseif method ~= "GET" or allowGetFallback ~= true then
                        return nil, 0, tostring(response)
                end
        end

        if method == "GET" and allowGetFallback == true then
                local ok, result = pcall(function() return game:HttpGet(url, true) end)
                if ok then return result, 200, nil end
                return nil, 0, tostring(result)
        end
        return nil, 0, "Executor HTTP request is unavailable"
end

function Conf.merge(dst, src)
        for k, v in pairs(src) do
                if type(v) == "table" and type(dst[k]) == "table" then
                        Conf.merge(dst[k], v)
                else
                        dst[k] = v
                end
        end
end

function Conf.save()
        if not HAS_WRITEFILE then return false end
        local ok = pcall(function()
                writefile(CONFIG_FILE, HttpService:JSONEncode(CONFIG))
        end)
        return ok
end

function Conf.load()
        CONFIG = Utils.shallowCopy(CONFIG_DEFAULT)
        if HAS_READFILE then
                pcall(function()
                        local raw = readfile(CONFIG_FILE)
                        local decoded = HttpService:JSONDecode(raw)
                        if type(decoded) == "table" then
                                local savedThemeVersion = tonumber(decoded.uiThemeVersion) or 0
                                local legacyGlassTheme = savedThemeVersion < 2
                                local legacyContentLayout = savedThemeVersion < 3
                                Conf.merge(CONFIG, decoded)
                                if legacyGlassTheme then CONFIG.blurEnabled = true end
                                if legacyContentLayout then CONFIG.contentScale = 1.0 end
                                CONFIG.uiThemeVersion = 3
                                -- sanitize critical numeric ranges
                                CONFIG.uiScale       = math.clamp(tonumber(CONFIG.uiScale) or 1, 0.75, 1.0)
                                CONFIG.contentScale  = math.clamp(tonumber(CONFIG.contentScale) or 1.0, 0.96, 1.0)
                                CONFIG.espMaxDist    = math.clamp(tonumber(CONFIG.espMaxDist) or 2000, 200, 10000)
                                CONFIG.espMaxLabels  = math.clamp(tonumber(CONFIG.espMaxLabels) or 30, 5, 100)
                                CONFIG.notifDuration = math.clamp(tonumber(CONFIG.notifDuration) or 6, 2, 20)
                                CONFIG.notifMax      = math.clamp(tonumber(CONFIG.notifMax) or 4, 1, 10)

                                -- Migrate legacy visual preferences into the new ZENX palette.
                                if CONFIG.accent == "violet" then CONFIG.accent = "orange" end
                                if CONFIG.accent == "emerald" then CONFIG.accent = "silver" end
                                local validAccents = {orange = true, silver = true, crimson = true}
                                if not validAccents[CONFIG.accent] then CONFIG.accent = "orange" end
                                CONFIG.blurEnabled = CONFIG.blurEnabled == true
                                CONFIG.animations = CONFIG.animations ~= false
                                CONFIG.atmosphereEnabled = CONFIG.atmosphereEnabled ~= false
                                CONFIG.miniX = tonumber(CONFIG.miniX) or -1
                                CONFIG.miniY = tonumber(CONFIG.miniY) or -1
                                CONFIG.notifEnabled = CONFIG.notifEnabled ~= false
                                CONFIG.notifSound = CONFIG.notifSound ~= false
                                CONFIG.espGlobal = CONFIG.espGlobal == true
                                CONFIG.teleAvailable = CONFIG.teleAvailable ~= false
                        end
                end)
        end
        CONFIG.accent = "orange"
end

function Conf.reset()
        CONFIG = Utils.shallowCopy(CONFIG_DEFAULT)
        Conf.save()
end

--]] CATALOG: 74 vehicles of Junk Mechanics (mirrors Shared.Data.Vehicles.Data)
Cat.LIST = {
        -- Tier 1 (7)
        {name="Volkswald Bite Classic", tier=1, price=8500,    engine="L4",    profit=0.7,   slug="volkswald-bite-classic", image=90490327688239},
        {name="Chevlon Sparc",           tier=1, price=9000,    engine="L4",    profit=0.7,   slug="chevy",                  image=114725225189613},
        {name="Volkswald Vetta MK4",     tier=1, price=10500,   engine="L4",    profit=0.7,   slug="volkswagen-mk4",        image=120721031885487},
        {name="Falcon Experian",         tier=1, price=12100,   engine="L4",    profit=0.7,   slug="expedition-2003",       image=128795353878695},
        {name="Deep Warner",             tier=1, price=13500,   engine="L4",    profit=0.7,   slug="deep-warner",           image=125028876910625},
        {name="Hondo Civix",             tier=1, price=14000,   engine="L4",    profit=0.7,   slug="civic",                 image=101341361938385},
        {name="Tonyoda Camrio",          tier=1, price=16200,   engine="L4",    profit=0.65,  slug="camry",                 image=122779778427601},
        -- Tier 2 (13)
        {name="Chevlon Cobble",          tier=2, price=23400,   engine="L4",    profit=0.6,   slug="cobalt",                image=76773315487829},
        {name="Avanti A4",               tier=2, price=30500,   engine="L6",    profit=0.5,   slug="audi",                  image=86405409532989},
        {name="Bavari 320i",             tier=2, price=37700,   engine="L6",    profit=0.5,   slug="bmw-320i",              image=107687023500535},
        {name="Sabre 900 Turbo",         tier=2, price=42000,   engine="L4",    profit=0.5,   slug="sabre-900",             image=136862615150416},
        {name="Volkswald Golfo GTI MK7", tier=2, price=45000,   engine="L4",    profit=0.5,   slug="volkswagen-mk7",        image=110517013441078},
        {name="Chevlon El Paso SS",      tier=2, price=47000,   engine="L6",    profit=0.4,   slug="el-paso",               image=109202376220597},
        {name="Civix RK",               tier=2, price=48500,   engine="L6",    profit=0.5,   slug="civix-rk",              image=128300538310608},
        {name="Minton Club S",           tier=2, price=48500,   engine="L4",    profit=0.5,   slug="cooper-s",              image=114964342762020},
        {name="Bavari 325 E36",         tier=2, price=52700,   engine="L6",    profit=0.5,   slug="bmw-e36",               image=107687023500535},
        {name="Mizdo Miato",             tier=2, price=52700,   engine="L4",    profit=0.5,   slug="mazda-miata-na",        image=127017023885050},
        {name="Mizdo XR-8",              tier=2, price=52700,   engine="L6",    profit=0.5,   slug="rx8",                   image=112462250609828},
        {name="Hondo Integral",         tier=2, price=55700,   engine="L4",    profit=0.5,   slug="hondo-integral",        image=77162175573994},
        {name="Revolution",              tier=2, price=56500,   engine="L4",    profit=0.5,   slug="revolution",            image=90373620932824},
        -- Tier 3 (17)
        {name="Subari WRX",              tier=3, price=60600,   engine="L4",    profit=0.651, slug="subaru",                image=133330639153070},
        {name="Toyoda GR Corolo",        tier=3, price=60600,   engine="L4",    profit=0.651, slug="toyota-gr-corolla",     image=133330639153070},
        {name="Falcon Foco RS",          tier=3, price=75500,   engine="L4",    profit=0.5301,slug="ford",                  image=80578885100909},
        {name="Falcon Stallion GT",      tier=3, price=89000,   engine="V6",    profit=0.5115,slug="mustang",               image=140379527941138},
        {name="Falcon F-150 Thunderbolt",tier=3, price=98000,   engine="V8",    profit=0.5115,slug="falcon-f150",           image=128068819350503},
        {name="Nitson 350Z",             tier=3, price=101800,  engine="V6",    profit=0.5115,slug="nissan",                image=87705668982270},
        {name="Tonyoda Supro",           tier=3, price=101800,  engine="L6",    profit=0.5115,slug="toyota-supra-mk3",     image=135316111916680},
        {name="Hondo R2000",             tier=3, price=104000,  engine="L6",    profit=0.5115,slug="s2000",                image=99128042638748},
        {name="Leksoh IZ 350",           tier=3, price=105000,  engine="V6",    profit=0.5115,slug="lexus-is350",          image=99021790384394},
        {name="Crylon 300 S8",           tier=3, price=113500,  engine="V6",    profit=0.5115,slug="300-srt8",             image=112022737036831},
        {name="GRO Juzge",               tier=3, price=118000,  engine="V6",    profit=0.5115,slug="gro-juzge",            image=136037308607490},
        {name="Chevlon Camero SS",       tier=3, price=125000,  engine="V6",    profit=0.5208,slug="camaro",               image=138218752807382},
        {name="Cadicol BTS-5",            tier=3, price=129000,  engine="V6",    profit=0.5115,slug="cadicol-bts-5",        image=90572839940947},
        {name="Bull Pursuit SRT 392",    tier=3, price=135000,  engine="V8",    profit=0.5115,slug="dodge-charger",        image=138858612554991},
        {name="Bavari 346 Junk Edition", tier=3, price=150000,  engine="V6",    profit=0.5,   slug="bavari-346-je",        image=139220491744464},
        {name="Mercer 190i",             tier=3, price=150000,  engine="V6",    profit=0.5,   slug="mercer-190i",           image=115286006625327},
        {name="Bavari W2",               tier=3, price=175000,  engine="L6",    profit=0.4278,slug="bavaris-w2",           image=131882136824848},
        -- Tier 4 (17)
        {name="Chevlon Corbeta S6",      tier=4, price=167500,  engine="V8",    profit=0.55,  slug="corbeta-s6",           image=120149052347040},
        {name="Phoenix Firehawk",        tier=4, price=167500,  engine="V8",    profit=0.55,  slug="phoenix-firehawk",      image=131209001207433},
        {name="Anto Marto",              tier=4, price=196000,  engine="V8",    profit=0.5,   slug="aston-2018",           image=93902148470398},
        {name="Falcon Stallion Cobra APT",tier=4,price=215000,  engine="V8",    profit=0.3,   slug="cobra-apt",            image=78033835513973},
        {name="Bavari W4",               tier=4, price=250000,  engine="L6",    profit=0.4,   slug="bmw",                  image=123995069764888},
        {name="Bull Pursuit R/T '70",    tier=4, price=250000,  engine="HEMI-V8-6.2L", profit=0.55, slug="pursuit-1970", image=83764934305831},
        {name="Hondo NZX",               tier=4, price=284500,  engine="V6",    profit=0.35,  slug="honda-nsx",            image=132116860513348},
        {name="DTX 777",                 tier=4, price=300000,  engine="V8",    profit=0.33,  slug="dtx-777",              image=92501644873753},
        {name="Falcon Deuce Roadster",   tier=4, price=302000,  engine="V8",    profit=0.55,  slug="hot-rod",              image=71791244441157},
        {name="Plymont Fury",            tier=4, price=302000,  engine="V8",    profit=0.55,  slug="fury",                 image=113054415306370},
        {name="Avanti RZ K8",            tier=4, price=320000,  engine="V8",    profit=0.33,  slug="avanti-rz-k8",         image=139616388719745},
        {name="Mercer M21",              tier=4, price=320000,  engine="V6",    profit=0.33,  slug="mercer-m21",           image=106621834811084},
        {name="Mercer SL650",            tier=4, price=320000,  engine="V12",   profit=0.33,  slug="mercedes-sl650",      image=106621834811084},
        {name="Deep Stormclaw",          tier=4, price=340700,  engine="V8",    profit=0.33,  slug="deep-stormclaw",       image=139579316437198},
        {name="Nitson GR-T",             tier=4, price=394000,  engine="V6",    profit=0.33,  slug="nissan-gtr",           image=139657469813404},
        {name="Vipz-16",                 tier=4, price=450000,  engine="V8",    profit=0.33,  slug="viper-2016",           image=121135002259948},
        {name="Chevlon Camero Priest",   tier=4, price=525000,  engine="V8",    profit=0.56,  slug="camero-priest",        image=106235580959089},
        -- Tier 5 (20)
        {name="Mercer AMV TG-S",         tier=5, price=619800,  engine="V8",    profit=0.3,   slug="mercedes",             image=113460298631877},
        {name="Falcon Stallion Cobra RT500",tier=5,price=705000,engine="V8",    profit=0.3,   slug="cobra-rt500",          image=92990563806321},
        {name="Avanti R8",               tier=5, price=728000,  engine="V10",   profit=0.3,   slug="avanti-r8",            image=133483039634133},
        {name="Chevlon Corbeta SR1",     tier=5, price=867500,  engine="V8",    profit=0.3,   slug="corbeta-sr1",          image=108254214896588},
        {name="Bull Pursuit Hellhack",   tier=5, price=920000,  engine="HEMI-V8-6.2L", profit=0.33, slug="bull-pursuit-hellhack", image=136767469997056},
        {name="Mercer Monarch GXL",      tier=5, price=930000,  engine="V8",    profit=0.4,   slug="monarch-gxl",          image=81750398967221},
        {name="Bullhorn RT 10",          tier=5, price=1000000, engine="V10",   profit=0.25,  slug="bullhorn-rt10",        image=88970162627572},
        {name="Loren 570Z",              tier=5, price=1050000, engine="V8",    profit=0.25,  slug="mclaren-570s",         image=81448200765568},
        {name="Falcon TG",               tier=5, price=1250000, engine="V8",    profit=0.25,  slug="ford-gt",             image=134688016705810},
        {name="Deep Hellhack",           tier=5, price=1345000, engine="HEMI-V8-6.2L", profit=0.15, slug="deep-hellhack", image=138615923588938},
        {name="Leksoh LPR",              tier=5, price=1380000, engine="V10",   profit=0.25,  slug="leksoh-lpr",          image=76119580352108},
        {name="Loren 765LZ",             tier=5, price=1450000, engine="V8",    profit=0.25,  slug="mclaren-765lt",        image=75132880839815},
        {name="Cavaretti Pelirogo 512",  tier=5, price=1700000, engine="V12",   profit=0.2,   slug="cavaretti-512",       image=128247491578221},
        {name="Ferdinand 119 CS",        tier=5, price=2500000, engine="L6",    profit=0.2,   slug="ferdinand-119-cs",    image=112823647797388},
        {name="Ferdinand 119 RSR3",      tier=5, price=2500000, engine="L6",    profit=0.2,   slug="ferdinand-119-rsr3",  image=98925939951317},
        {name="Mizdo 787B",              tier=5, price=2500000, engine="V8",    profit=0.35,  slug="mazda-787b",          image=110988801766829},
        {name="Mordell MT900",           tier=5, price=2800000, engine="V8",    profit=0.35,  slug="mosler-mt900",         image=127370703026610},
        {name="Pegaso Gallante SL",      tier=5, price=3428000, engine="V10",   profit=0.2,   slug="pegaso-gallante",     image=102452484051524},
        {name="Pegaso Tornado GRO",      tier=5, price=3428000, engine="V10",   profit=0.2,   slug="pegaso-tornado-gro",  image=119086739721154},
        {name="Mercer TK-LT",             tier=5, price=4500000, engine="V12",   profit=0.1,   slug="mercer-tk-lt",        image=108914036625515},
}

function Utils.norm(s)
        s = tostring(s or "")
        s = s:lower()
        s = s:gsub("%s+", "")
        s = s:gsub("[^%w]", "")
        return s
end

-- Catalog indexes
Cat.byName = {}
Cat.byNorm = {}
Cat.bySlug = {}
Cat.TIER_COUNTS = {0, 0, 0, 0, 0}
Cat.rebuildIndexes = Cat.rebuildIndexes or function() end
for i = 1, #Cat.LIST do
        local e = Cat.LIST[i]
        e.idx = i
        e.norm = Utils.norm(e.name)
        e.slugNorm = Utils.norm(e.slug)
        Cat.byName[e.name] = e
        Cat.byNorm[e.norm] = e
        Cat.byNorm[e.slugNorm] = e
        Cat.bySlug[e.slug] = e
        Cat.TIER_COUNTS[e.tier] = Cat.TIER_COUNTS[e.tier] + 1
end

-- Game-owned live modules (real data sources; all optional + pcall-guarded) ----
Cat.GameVehicles  = nil  -- Shared.Data.Vehicles.Data
Cat.GamePricing   = nil  -- Shared.Data.Vehicles.Pricing
Cat.GameNetworth  = nil  -- Shared.Data.Analytics.Networth
Cat.GameGarageOwnership = nil -- Shared.Data.Garages.Ownership
Cat.GameJunkyards = nil  -- Shared.Data.Junk.Junkyards
Cat.GameTierColors= nil  -- Shared.Data.Vehicles.TierColors
do
        local RS = game:GetService("ReplicatedStorage")
        local function safeRequire(sharedData, path, store)
                local ok, mod = pcall(function()
                        local cur = sharedData
                        for i = 1, #path do
                                if not cur then return nil end
                                cur = cur:WaitForChild(path[i], 5)
                        end
                        if not cur then return nil end
                        return require(cur)
                end)
                if ok and type(mod) == "table" then store(mod) end
        end
        -- resolve the game's Shared.Data root ONCE (fast bail-out in any other game)
        local ok, sharedData = pcall(function()
                local shared = RS:FindFirstChild("Shared") or RS:WaitForChild("Shared", 4)
                if not shared then return nil end
                return shared:FindFirstChild("Data") or shared:WaitForChild("Data", 4)
        end)
        if ok and sharedData then
                safeRequire(sharedData, {"Vehicles", "Data"},     function(m) Cat.GameVehicles  = m end)
                safeRequire(sharedData, {"Vehicles", "Pricing"},   function(m) Cat.GamePricing   = m end)
                safeRequire(sharedData, {"Analytics", "Networth"}, function(m) Cat.GameNetworth  = m end)
                safeRequire(sharedData, {"Garages", "Ownership"},   function(m) Cat.GameGarageOwnership = m end)
                safeRequire(sharedData, {"Junk", "Junkyards"},     function(m) Cat.GameJunkyards = m end)
                safeRequire(sharedData, {"Vehicles", "TierColors"},function(m) Cat.GameTierColors = m end)
        end
end

function Cat.rebuildIndexes()
        Cat.byName, Cat.byNorm, Cat.bySlug = {}, {}, {}
        Cat.TIER_COUNTS = {0, 0, 0, 0, 0}
        for i = 1, #Cat.LIST do
                local e = Cat.LIST[i]
                e.idx = i
                e.norm = Utils.norm(e.name)
                e.slugNorm = Utils.norm(e.slug)
                Cat.byName[e.name] = e
                Cat.byNorm[e.norm] = e
                Cat.byNorm[e.slugNorm] = e
                Cat.bySlug[e.slug] = e
                Cat.TIER_COUNTS[e.tier] = (Cat.TIER_COUNTS[e.tier] or 0) + 1
        end
end

-- Prefer the live game catalog. Its records are keyed by slug, not display name.
function Cat.syncFromGame()
        if type(Cat.GameVehicles) ~= "table" then return false end
        local live = {}
        for slug, data in pairs(Cat.GameVehicles) do
                if type(data) == "table" and type(data.DisplayName) == "string" then
                        local imageId = nil
                        if type(data.Image) == "string" then imageId = tonumber(data.Image:match("(%d+)$")) end
                        local mechanic = type(data.Mechanic) == "table" and data.Mechanic or {}
                        table.insert(live, {
                                name = data.DisplayName,
                                tier = math.clamp(math.floor(tonumber(data.Tier) or 1), 1, 5),
                                price = math.max(0, tonumber(data.Price) or 0),
                                engine = tostring(mechanic.Engine or mechanic.CylinderHead or "—"),
                                profit = tonumber(data.Profit) or 0,
                                slug = tostring(slug),
                                image = imageId,
                                gameData = data,
                        })
                end
        end
        if #live == 0 then return false end
        table.sort(live, function(a, b)
                if a.tier ~= b.tier then return a.tier < b.tier end
                return a.price < b.price
        end)
        Cat.LIST = live
        Cat.catalogSource = "GAME"
        Cat.rebuildIndexes()
        return true
end

function Cat.resolve(name)
        local norm = Utils.norm(name)
        local known = Cat.byName[tostring(name or "")] or Cat.byNorm[norm]
        if known then return known end
        if type(Cat.GameVehicles) == "table" then
                for slug, data in pairs(Cat.GameVehicles) do
                        if type(data) == "table" and (Utils.norm(slug) == norm or Utils.norm(data.DisplayName) == norm) then
                                local imageId = type(data.Image) == "string" and tonumber(data.Image:match("(%d+)$")) or nil
                                local mechanic = type(data.Mechanic) == "table" and data.Mechanic or {}
                                return {
                                        name = tostring(data.DisplayName or name),
                                        tier = math.clamp(math.floor(tonumber(data.Tier) or 1), 1, 5),
                                        price = math.max(0, tonumber(data.Price) or 0),
                                        engine = tostring(mechanic.Engine or mechanic.CylinderHead or "—"),
                                        profit = tonumber(data.Profit) or 0,
                                        slug = tostring(slug), image = imageId, gameData = data,
                                }
                        end
                end
        end
        return nil
end

Cat.syncFromGame()

-- Correct game data lookup: Vehicles.Data is keyed by slug, not DisplayName.
function Cat.price(entry)
        if entry then
                if type(Cat.GameVehicles) == "table" then
                        local ok, v = pcall(function()
                                local d = Cat.GameVehicles[entry.slug] or Cat.GameVehicles[entry.name]
                                if type(d) == "table" and type(d.Price) == "number" then return d.Price end
                                return nil
                        end)
                        if ok and type(v) == "number" then return v end
                end
                return tonumber(entry.price) or 0
        end
        return 0
end

-- Junkyard display names (game's own Junkyards module; static fallbacks match)
Cat.JUNKYARD_NAMES = {
        [1] = "Roadside Junkyard",
        [2] = "Industrial Junkyard",
        [3] = "Regional Junkyard",
        [4] = "Elite Junkyard",
}
function Cat.junkyardName(grade)
        if Cat.GameJunkyards then
                local ok, name = pcall(function()
                        local g = Cat.GameJunkyards.ByGrade and Cat.GameJunkyards.ByGrade[grade]
                        if g and type(g.DisplayName) == "string" then return g.DisplayName end
                        return nil
                end)
                if ok and type(name) == "string" then return name end
        end
        return Cat.JUNKYARD_NAMES[grade] or ("Junkyard " .. tostring(grade or "?"))
end

-- Tier colors (game's own TierColors module; static fallbacks match the dump)
Cat.TIER_COLOR = {
        [1] = Color3.fromRGB(200, 200, 200),
        [2] = Color3.fromRGB(140, 255, 140),
        [3] = Color3.fromRGB(120, 220, 255),
        [4] = Color3.fromRGB(200, 140, 255),
        [5] = Color3.fromRGB(255, 196, 80),
}
do
        local ok, colors = pcall(function()
                if not Cat.GameTierColors then return nil end
                return Cat.GameTierColors
        end)
        if ok and type(colors) == "table" then
                for tier = 1, 5 do
                        local c = colors[tier] or colors[tostring(tier)]
                        if typeof and typeof(c) == "Color3" then Cat.TIER_COLOR[tier] = c end
                end
        end
end
--]] PROFILE — the game's own ReplicaService player profile -----------------------
Profile.replica = nil
Profile.sources = {}
Profile.sessionMoneyBase = nil
Profile.moneyHistory = {last = nil, earned = 0, spent = 0}
Profile.connectionState = "NOT_STARTED"
Profile.connectionError = nil
Profile._subscribed = false
Profile._retryThread = nil

function Profile.isConnected()
        return Profile.replica ~= nil
end

function Profile.connect()
        if Profile._subscribed then return true end
        Profile.connectionState = "CONNECTING"
        local ok, err = pcall(function()
                local RS = game:GetService("ReplicatedStorage")
                local shared = RS:WaitForChild("Shared", 8)
                assert(shared, "ReplicatedStorage.Shared was not found")
                local libs = shared:WaitForChild("Libs", 8)
                local data = shared:WaitForChild("Data", 8)
                assert(libs and data, "Shared.Libs / Shared.Data unavailable")
                local profiles = data:WaitForChild("Profiles", 8)
                assert(profiles, "Shared.Data.Profiles unavailable")
                local replicaModule = libs:WaitForChild("ReplicaClient", 8)
                local schemaModule = profiles:WaitForChild("PlayerProfileSchema", 8)
                assert(replicaModule and schemaModule, "ReplicaClient / PlayerProfileSchema unavailable")
                local ReplicaClient = require(replicaModule)
                local Schema = require(schemaModule)
                assert(ReplicaClient and type(ReplicaClient.OnNew) == "function", "ReplicaClient.OnNew unavailable")
                assert(Schema and Schema.ReplicaToken == "PlayerProfile", "Unexpected PlayerProfile replica token")

                -- Game client modules use this same OnNew(token, callback) contract.
                local connection = ReplicaClient.OnNew(Schema.ReplicaToken, function(replica)
                        if not alive or not replica then return end
                        Profile.replica = replica
                        Profile.connectionState = "LIVE"
                        Profile.connectionError = nil
                        if not Profile._sourceRecorded then
                                table.insert(Profile.sources, "ReplicaClient / PlayerProfile (game replica)")
                                Profile._sourceRecorded = true
                        end
                        local function hook(path)
                                pcall(function()
                                        local c = replica:OnSet(path, function()
                                                Main.markDataDirty()
                                        end)
                                        if c then bind(c) end
                                end)
                        end
                        hook({"Economy"})
                        hook({"Garage"})
                        hook({"Trading"})
                        hook({"Stats"})
                        hook({"Profile"})
                        hook({"Trade"})
                        hook({"DragRace"})
                        local money = Profile.money()
                        if money ~= nil then Profile.moneyHistory.last = money end
                        Main.markDataDirty()
                end)
                if connection then bind(connection) end
                Profile._subscribed = true
                Profile.connectionState = Profile.replica and "LIVE" or "WAITING_FOR_REPLICA"
        end)
        if not ok then
                Profile.connectionState = "RETRYING"
                Profile.connectionError = tostring(err)
                if alive and not Profile._retryThread then
                        Profile._retryThread = schedule(4, function()
                                Profile._retryThread = nil
                                Profile.connect()
                        end)
                end
                return false
        end
        return true
end

local function num(v)
        if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then return v end
        return nil
end

local function profileTable(path)
        local r = Profile.replica
        if not r or type(r.Data) ~= "table" then return nil end
        local current = r.Data
        for i = 1, #path do
                if type(current) ~= "table" then return nil end
                current = current[path[i]]
        end
        return type(current) == "table" and current or nil
end

local function profileNumber(path)
        local current = Profile.replica and Profile.replica.Data
        if type(current) ~= "table" then return nil end
        for i = 1, #path do
                if type(current) ~= "table" then return nil end
                current = current[path[i]]
        end
        return num(current)
end

function Profile.money() return profileNumber({"Economy", "Money"}) end
function Profile.xp() return profileNumber({"Profile", "XP"}) end
function Profile.playTime() return profileNumber({"Stats", "PlayTime"}) end
function Profile.driveSeconds() return profileNumber({"Stats", "DriveSeconds"}) end
function Profile.carsSold() return profileNumber({"Stats", "CarsSold"}) end
function Profile.studsDriven() return profileNumber({"Stats", "StudsDriven"}) end
function Profile.tradesCompleted() return profileNumber({"Trade", "TradesCompleted"}) end
function Profile.carsTraded() return profileNumber({"Trade", "CarsTraded"}) end
function Profile.dragRaceWins() return profileNumber({"DragRace", "Wins"}) or profileNumber({"DragWins"}) end
function Profile.dragRaceCount() return profileNumber({"DragRace", "Races"}) end
function Profile.raceWins() return profileNumber({"RaceWins"}) end
function Profile.tradeTokens() return profileNumber({"Trading", "Tokens"}) end
function Profile.eventXP() return profileNumber({"Event", "XP"}) end
function Profile.eventCurrency() return profileNumber({"EventCurrency"}) end
function Profile.inventoryExtraSlots() return profileNumber({"Inventory", "ExtraSlots"}) end
function Profile.inventoryPartsCount()
        local parts = profileTable({"Inventory", "CarParts"})
        if not parts then return nil end
        local count = 0
        for _ in pairs(parts) do count = count + 1 end
        return count
end
function Profile.garageCapacity()
        local r = Profile.replica
        local garage = r and r.Data and r.Data.Garage
        if type(garage) ~= "table" or type(Cat.GameGarageOwnership) ~= "table"
                or type(Cat.GameGarageOwnership.TotalCapacity) ~= "function" then
                return nil
        end
        local ok, result = pcall(Cat.GameGarageOwnership.TotalCapacity, garage)
        if ok and type(result) == "table" then return result end
        return nil
end

function Profile.rank()
        local r = LocalPlayer:GetAttribute("Rank")
        if type(r) == "number" and r > 0 then return r end
        return nil
end

local function vehicleRecordValue(vehicleName, record, entry)
        if Cat.GamePricing and type(Cat.GamePricing.ComputeStoredValue) == "function" then
                local ok, value = pcall(function()
                        return Cat.GamePricing.ComputeStoredValue(vehicleName, record)
                end)
                if ok and type(value) == "number" then return value end
        end
        return entry and Cat.price(entry) or 0
end

-- Vehicle records are keyed maps in the game profile; use pairs, not ipairs.
-- Trading.Listed.Car is also included because the game's net-worth module counts listed cars.
function Profile.ownedVehicles()
        local r = Profile.replica
        if not r or type(r.Data) ~= "table" then return nil end
        local garage = r.Data.Garage
        if type(garage) ~= "table" or type(garage.Vehicles) ~= "table" then return nil end

        local out, seenIds = {}, {}
        local function appendRecord(vehicleId, record, source)
                if type(record) ~= "table" or record.IsTestDrive == true then return end
                local vehicleName = record.VehicleName
                if type(vehicleName) ~= "string" or vehicleName == "" then return end
                local entry = Cat.resolve(vehicleName)
                if not entry then return end
                local id = vehicleId ~= nil and tostring(vehicleId) or nil
                if id and seenIds[id] then return end
                if id then seenIds[id] = true end
                table.insert(out, {
                        entry = entry,
                        value = vehicleRecordValue(vehicleName, record, entry),
                        data = record,
                        vehicleId = id,
                        source = source or "Garage",
                })
        end

        for vehicleId, record in pairs(garage.Vehicles) do
                appendRecord(vehicleId, record, "Garage")
        end

        local trading = r.Data.Trading
        local listed = type(trading) == "table" and trading.Listed or nil
        if type(listed) == "table" then
                for listingId, offer in pairs(listed) do
                        if type(offer) == "table" and type(offer.Car) == "table" then
                                appendRecord(offer.VehicleId or listingId, offer.Car, "Listed")
                        end
                end
        end
        return out
end

function Profile.ownsAnything()
        local owned = Profile.ownedVehicles()
        return owned ~= nil and #owned > 0 or false
end

function Profile.ownedGarages()
        local r = Profile.replica
        if not r then return nil end
        local garage = r.Data and r.Data.Garage
        if type(garage) ~= "table" then return nil end
        local owned = type(garage.OwnedGarages) == "table" and garage.OwnedGarages or nil
        if not owned then return nil end
        local names, seen = {}, {}
        for key, flag in pairs(owned) do
                if flag == true then
                        seen[tostring(key)] = true
                        table.insert(names, tostring(key))
                end
        end
        local current = garage.CurrentGarage
        if type(current) == "string" and current ~= "" and not seen[current] then
                table.insert(names, current)
        end
        table.sort(names)
        return names
end

function Profile.currentGarage()
        local r = Profile.replica
        if not r then return nil end
        local garage = r.Data and r.Data.Garage
        if type(garage) == "table" and type(garage.CurrentGarage) == "string" then
                return garage.CurrentGarage
        end
        return nil
end

function Profile.extraGarageSlots()
        local r = Profile.replica
        local garage = r and r.Data and r.Data.Garage
        local bought = type(garage) == "table" and garage.BoughtSlots or nil
        if type(bought) ~= "table" then return nil end
        local count = 0
        for _, value in pairs(bought) do
                if type(value) == "number" and value == value then
                        local bays = math.clamp(math.floor(value), 0, 400)
                        count = count + math.ceil(bays / 2) * 2
                end
        end
        return count
end

-- Exact same source list and source Compute functions used by the game's Networth frame.
function Profile.netWorth()
        local r = Profile.replica
        if not r or type(r.Data) ~= "table" then return nil end
        local out = {total = 0, sources = {}, source = "FALLBACK"}
        local ok = pcall(function()
                if Cat.GameNetworth and type(Cat.GameNetworth.Sources) == "table" then
                        for _, src in ipairs(Cat.GameNetworth.Sources) do
                                local ok2, value = pcall(function()
                                        return math.max(0, src.Compute(r.Data))
                                end)
                                if ok2 and type(value) == "number" then
                                        out.total = out.total + value
                                        table.insert(out.sources, {key = src.Key, name = src.Name, value = value})
                                end
                        end
                        out.source = "GAME FORMULA"
                        return
                end
                local cash = Profile.money() or 0
                local owned = Profile.ownedVehicles() or {}
                local vehicleValue = 0
                for i = 1, #owned do vehicleValue = vehicleValue + (owned[i].value or 0) end
                out.total = cash + vehicleValue
                table.insert(out.sources, {key = "Cash", name = "Cash", value = cash})
                table.insert(out.sources, {key = "Vehicles", name = "Vehicles", value = vehicleValue})
        end)
        if not ok then return nil end
        return out
end

function Profile.trackMoney()
        local money = Profile.money()
        if money == nil then return end
        local history = Profile.moneyHistory
        if history.last ~= nil and money ~= history.last then
                local delta = money - history.last
                if delta > 0 then history.earned = history.earned + delta
                else history.spent = history.spent - delta end
        end
        history.last = money
end

--]] LIVE VEHICLES — the game's own "JunkVehicle" CollectionService tag ---------
-- Attribute contract (from Shared.Data.Junk.Constants):
--   VehicleName, JunkTier, JunkPrice, JunkChance, Grade, JunkSpawnId,
--   JunkSpawnedAt, JunkSpawnCFrame
LiveV.tracked = {}      -- [model] = entry-state
LiveV.entryInstances = {} -- [catalog entry] = {models...}
LiveV.baselineDone = false
LiveV.notifiedSpawnIds = {}

local VEHICLE_NAME_ATTR = "VehicleName"
local TIER_ATTR = "JunkTier"
local PRICE_ATTR = "JunkPrice"
local GRADE_ATTR = "Grade"
local SPAWN_ID_ATTR = "JunkSpawnId"
local SPAWNED_AT_ATTR = "JunkSpawnedAt"

function LiveV.vehicleRoot(model)
        if not model or model.Parent == nil then return nil end
        local ok, root = pcall(function()
                local r = model.PrimaryPart
                if not (r and r:IsA("BasePart")) then
                        r = model:FindFirstChildWhichIsA("BasePart", true)
                end
                return r
        end)
        if ok and root and root.Parent then return root end
        return nil
end

function LiveV.isOccupied(model)
        local ok, occ = pcall(function()
                local seat = model:FindFirstChildWhichIsA("VehicleSeat", true) or model:FindFirstChildWhichIsA("Seat", true)
                if seat and seat.Occupant then return true end
                return false
        end)
        if ok then return occ end
        return false
end

local function readVehicle(model)
        if model == nil or model.Parent == nil then return nil end
        if not (model:IsA("Model") or model:IsA("BasePart")) then return nil end
        if Players:GetPlayerFromCharacter(model) then return nil end
        if model == LocalPlayer.Character then return nil end

        local vname = model:GetAttribute(VEHICLE_NAME_ATTR)
        if type(vname) ~= "string" or vname == "" then return nil end
        local tier = model:GetAttribute(TIER_ATTR)
        if type(tier) ~= "number" then tier = 0 end
        tier = math.clamp(math.floor(tier), 0, 5)

        local entry = Cat.byName[vname] or Cat.byNorm[Utils.norm(vname)]
        if entry == nil then
                -- name not in catalog: still trackable with raw data
                entry = {name = vname, tier = tier, price = 0, engine = "?", profit = 0,
                        slug = Utils.norm(vname), image = nil, unknown = true,
                        norm = Utils.norm(vname), idx = 999}
        end

        local grade = model:GetAttribute(GRADE_ATTR)
        if type(grade) ~= "number" then
                -- resolve grade from the junkyard zone ancestor
                local anc = model.Parent
                local steps = 0
                while anc and anc ~= Workspace and steps < 6 do
                        local g = anc:GetAttribute(GRADE_ATTR)
                        if type(g) == "number" then grade = g end
                        anc = anc.Parent
                        steps = steps + 1
                end
        end
        if type(grade) ~= "number" then grade = 0 end

        local price = model:GetAttribute(PRICE_ATTR)
        if type(price) ~= "number" then price = Cat.price(entry) end

        local spawnId = model:GetAttribute(SPAWN_ID_ATTR)
        local spawnedAt = model:GetAttribute(SPAWNED_AT_ATTR)

        return {
                model = model,
                entry = entry,
                tier = entry.unknown and tier or entry.tier,
                price = price,
                grade = grade,
                location = Cat.junkyardName(grade),
                spawnId = type(spawnId) == "string" and spawnId or nil,
                spawnedAt = type(spawnedAt) == "number" and spawnedAt or nil,
                root = LiveV.vehicleRoot(model),
                dist = math.huge,
                seenAt = os.clock(),
        }
end

function LiveV.register(model, viaEvent)
        local info = readVehicle(model)
        if info == nil then return end

        local existing = LiveV.tracked[model]
        if existing then
                -- Refresh the record in place so consumers keep a stable reference.
                if existing.entry ~= info.entry then
                        local oldList = LiveV.entryInstances[existing.entry]
                        if oldList then
                                for i = #oldList, 1, -1 do
                                        if oldList[i] == model then table.remove(oldList, i) end
                                end
                                if #oldList == 0 then LiveV.entryInstances[existing.entry] = nil end
                        end
                        local newList = LiveV.entryInstances[info.entry] or {}
                        LiveV.entryInstances[info.entry] = newList
                        table.insert(newList, model)
                end
                local priorOccupied = existing.occupied
                for key, value in pairs(info) do existing[key] = value end
                if existing.occupied == nil then existing.occupied = priorOccupied end
                return existing
        end

        LiveV.tracked[model] = info
        local list = LiveV.entryInstances[info.entry]
        if not list then
                list = {}
                LiveV.entryInstances[info.entry] = list
        end
        table.insert(list, model)

        -- Event-driven spawn notification (tiers 3-5 only, deduped by spawnId)
        if viaEvent and LiveV.baselineDone then
                local tier = info.tier
                local tierKey = "notifT" .. tostring(tier)
                if tier >= 3 and tier <= 5 and CONFIG[tierKey] == true and CONFIG.notifEnabled == true then
                        local key = info.spawnId or (tostring(info.entry.name) .. ":" .. tostring(info.grade))
                        if LiveV.notifiedSpawnIds[key] then return end
                        LiveV.notifiedSpawnIds[key] = os.clock()
                        Notif.push(info)
                end
        end
end

function LiveV.unregister(model)
        local info = LiveV.tracked[model]
        if info == nil then return end
        LiveV.tracked[model] = nil
        local list = LiveV.entryInstances[info.entry]
        if list then
                for i = #list, 1, -1 do
                        if list[i] == model then table.remove(list, i) end
                end
                if #list == 0 then LiveV.entryInstances[info.entry] = nil end
        end
        ESPSys.remove(model)
end

function LiveV.rescan()
        local ok = pcall(function()
                for _, model in ipairs(CollectionService:GetTagged("JunkVehicle")) do
                        LiveV.register(model, false)
                end
                -- prune models that vanished without a removal event
                for model, info in pairs(LiveV.tracked) do
                        if model.Parent == nil or not Workspace:IsAncestorOf(model) then
                                LiveV.unregister(model)
                        else
                                -- refresh cheap dynamic fields
                                pcall(function()
                                        info.root = LiveV.vehicleRoot(model)
                                        info.occupied = LiveV.isOccupied(model)
                                        local price = model:GetAttribute(PRICE_ATTR)
                                        if type(price) == "number" then info.price = price end
                                end)
                        end
                end
        end)
        LiveV.baselineDone = true
        return ok
end

-- Availability: honest, freshly validated, never inferred from old notifications
function LiveV.availability(info)
        if info == nil then return "NOT SPAWNED", false end
        local model = info.model
        if model == nil or model.Parent == nil or not Workspace:IsAncestorOf(model) then
                return "NOT SPAWNED", false
        end
        if info.occupied == nil then info.occupied = LiveV.isOccupied(model) end
        if info.occupied then return "IN USE", false end
        return "AVAILABLE", true
end

function LiveV.instancesOf(entry)
        local list = LiveV.entryInstances[entry]
        if not list then return nil, 0 end
        return list, #list
end

function LiveV.nearestInstance(entry)
        local list = LiveV.entryInstances[entry]
        if not list or #list == 0 then return nil end
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local best, bestDist = nil, math.huge
        for i = 1, #list do
                local model = list[i]
                if model.Parent ~= nil then
                        local root = LiveV.vehicleRoot(model)
                        if root then
                                local d = math.huge
                                if hrp then d = (root.Position - hrp.Position).Magnitude end
                                if d < bestDist then best, bestDist = model, d end
                        end
                end
        end
        return best, bestDist
end

function LiveV.countByTier()
        local counts = {0, 0, 0, 0, 0}
        for _, info in pairs(LiveV.tracked) do
                if info.tier >= 1 and info.tier <= 5 then
                        counts[info.tier] = counts[info.tier] + 1
                end
        end
        return counts
end

-- Live totals: (vehicles in world, currently available) — honest occupancy counts
function LiveV.liveTotals()
        local n, avail = 0, 0
        for _, info in pairs(LiveV.tracked) do
                if info.model and info.model.Parent ~= nil and Workspace:IsAncestorOf(info.model) then
                        n = n + 1
                        if info.occupied ~= true then avail = avail + 1 end
                end
        end
        return n, avail
end

-- Per-entry live summary: {count, avail, nearestDist, price, locs}
function LiveV.entryLiveSummary(entry)
        local list = LiveV.entryInstances[entry]
        if not list or #list == 0 then return nil end
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local sum = {count = 0, avail = 0, nearestDist = math.huge, price = nil, locs = {}}
        for i = 1, #list do
                local model = list[i]
                if model.Parent ~= nil and Workspace:IsAncestorOf(model) then
                        sum.count = sum.count + 1
                        local info = LiveV.tracked[model]
                        if info then
                                if info.occupied == nil then info.occupied = LiveV.isOccupied(model) end
                                if info.occupied ~= true then sum.avail = sum.avail + 1 end
                                if info.location and not sum.locs[info.location] then
                                        sum.locs[info.location] = true
                                end
                                if type(info.price) == "number" then
                                        if sum.price == nil or info.price < sum.price then sum.price = info.price end
                                end
                        end
                        local root = LiveV.vehicleRoot(model)
                        if root and hrp then
                                local d = (root.Position - hrp.Position).Magnitude
                                if d < sum.nearestDist then sum.nearestDist = d end
                        end
                end
        end
        if sum.count == 0 then return nil end
        return sum
end

-- Best teleport target: nearest AVAILABLE instance; falls back to the nearest
-- instance overall (flagged IN USE) so the player can still go and wait.
function LiveV.bestInstance(entry)
        local list = LiveV.entryInstances[entry]
        if not list or #list == 0 then return nil, math.huge, nil, false end
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local bestAvail, bestAvailDist, bestInfo = nil, math.huge, nil
        local bestAny, bestAnyDist = nil, math.huge
        for i = 1, #list do
                local model = list[i]
                if model.Parent ~= nil and Workspace:IsAncestorOf(model) then
                        local root = LiveV.vehicleRoot(model)
                        if root then
                                local d = hrp and (root.Position - hrp.Position).Magnitude or math.huge
                                local info = LiveV.tracked[model]
                                local occupied = info and info.occupied
                                if info and info.occupied == nil then
                                        info.occupied = LiveV.isOccupied(model)
                                        occupied = info.occupied
                                end
                                if occupied ~= true and d < bestAvailDist then
                                        bestAvail, bestAvailDist, bestInfo = model, d, info
                                end
                                if d < bestAnyDist then bestAny, bestAnyDist = model, d end
                        end
                end
        end
        if bestAvail then return bestAvail, bestAvailDist, bestInfo, true end
        return bestAny, bestAnyDist, nil, false
end

-- Teleport: validated, re-validated, anti-rubberband re-assert (PivotTo)
local function tpFail(msg)
        Main.toast(msg, "error")
        return false, msg
end
function LiveV.teleportTo(entry)
        if entry == nil then return tpFail("No vehicle selected.") end
        LiveV.rescan()
        local model, dist, info, hasAvail = LiveV.bestInstance(entry)
        if model == nil then
                return tpFail(entry.name .. " is not currently in the world.")
        end
        local root = LiveV.vehicleRoot(model)
        if root == nil then
                return tpFail("Vehicle root no longer exists (stale reference).")
        end
        if not Workspace:IsAncestorOf(root) then
                return tpFail("Destination is outside the workspace.")
        end
        local char = LocalPlayer.Character
        if not char then return tpFail("Your character is not spawned.") end
        local hrp = char:FindFirstChild("HumanoidRootPart")
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not (hrp and hum and hum.Health > 0) then
                return tpFail("Your character is not alive.")
        end

        local function apply()
                -- Re-resolve the target and character immediately before each move.
                if not alive or model.Parent == nil or not Workspace:IsAncestorOf(model) then return false end
                local currentRoot = LiveV.vehicleRoot(model)
                local currentCharacter = LocalPlayer.Character
                if not currentRoot or not Workspace:IsAncestorOf(currentRoot) then return false end
                if not currentCharacter or currentCharacter ~= char or currentCharacter.Parent == nil then return false end
                local currentHumanoid = currentCharacter:FindFirstChildOfClass("Humanoid")
                local currentRootPart = currentCharacter:FindFirstChild("HumanoidRootPart")
                if not currentHumanoid or currentHumanoid.Health <= 0 or not currentRootPart then return false end

                currentCharacter:PivotTo(currentRoot.CFrame + Vector3.new(0, 5, 0))
                pcall(function()
                        for _, part in ipairs(currentCharacter:GetDescendants()) do
                                if part:IsA("BasePart") then
                                        part.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
                                        part.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
                                end
                        end
                end)
                return true
        end
        if not apply() then
                return tpFail("The vehicle or character changed before the move could be applied.")
        end
        -- Reassert only while the original target and living character remain valid.
        schedule(0.25, apply)
        schedule(0.6, apply)

        local where = info and info.location or "?"
        if hasAvail then
                Main.toast(("Teleported to %s — %s"):format(entry.name, where), "success")
        else
                Main.toast(("Teleported beside %s — every instance is IN USE"):format(entry.name), "info")
        end
        LiveV.rescan()
        if Pages.refreshTeleportStatuses then Pages.refreshTeleportStatuses() end
        return true, nil
end
--]] THEME -----------------------------------------------------------------------
Comp.T = {
        -- Graphite surfaces stay quiet; signal orange marks selection and action only.
        BG        = Color3.fromRGB(9, 9, 10),
        BG2       = Color3.fromRGB(15, 15, 16),
        SURFACE   = Color3.fromRGB(20, 20, 21),
        CARD      = Color3.fromRGB(26, 26, 27),
        CARD_H    = Color3.fromRGB(36, 36, 38),
        STROKE    = Color3.fromRGB(237, 237, 239),
        SHOWCASE  = Color3.fromRGB(22, 22, 23),
        PATTERN   = Color3.fromRGB(226, 229, 234),
        TEXT      = Color3.fromRGB(242, 242, 243),
        MUTED     = Color3.fromRGB(185, 186, 190),
        FAINT     = Color3.fromRGB(132, 134, 139),
        GOOD      = Color3.fromRGB(86, 174, 128),
        BAD       = Color3.fromRGB(211, 106, 110),
        WARN      = Color3.fromRGB(211, 153, 94),
        WHITE     = Color3.fromRGB(255, 255, 255),
        ACCENTS = {
                orange = {Color3.fromRGB(255, 123, 0), Color3.fromRGB(255, 123, 0)},
        },
}
Comp.R = {
        SHELL = 20,
        PANEL = 16,
        CARD = 14,
        CONTROL = 9,
        SMALL = 6,
        MICRO = 4,
}
function Comp.accent()
        return Comp.T.ACCENTS.orange[1], Comp.T.ACCENTS.orange[2]
end

-- Instance construction helpers -------------------------------------------------
function Comp.mk(className, props, parent)
        local inst = Instance.new(className)
        if props then
                for k, v in pairs(props) do
                        if k ~= "Parent" then inst[k] = v end
                end
        end
        if parent then inst.Parent = parent end
        return inst
end
function Comp.corner(r, parent)
        if not parent then return nil end
        local name = tostring(parent.Name or "")
        local radius
        if name == "Root" then
                radius = Comp.R.SHELL
        elseif name == "NavigationDock" or name == "NavigationRail" then
                radius = Comp.R.PANEL
        elseif name == "Card" or name == "NetWorthHero" or name == "QuickStats" or name == "Panel"
                or name == "FeaturedSurface" or name == "EmptyState"
                or name == "AlertSummary" or name == "StockFilters"
                or name == "HistoryEmpty" or name == "NotifCard"
                or name:match("Card$") or name:match("Panel$") then
                radius = Comp.R.CARD
        elseif name == "Pill" then
                radius = 12 -- switch track
        elseif name == "Knob" then
                radius = 9
        elseif name == "Track" or name == "Fill" or name == "ActiveDot" then
                radius = 3
        elseif name == "StatusDot" or name == "Dot" then
                radius = Comp.R.MICRO
        elseif name:match("^DropdownPopup_") then
                radius = 12
        elseif name:match("^Dropdown_") or name:match("^Slider_") then
                radius = Comp.R.CONTROL
        elseif name == "TierChip" or name:find("Badge", 1, true)
                or name:find("Chip", 1, true) then
                radius = Comp.R.SMALL
        elseif parent:IsA("TextButton") or parent:IsA("TextBox") or parent:IsA("ImageButton") then
                radius = Comp.R.CONTROL
        elseif parent:IsA("ImageLabel") then
                radius = 8
        elseif tonumber(r) and tonumber(r) <= 5 then
                -- Thin dividers, dots and slider tracks keep a small geometric radius.
                radius = 3
        else
                -- One shared control radius replaces ad-hoc 8/10/11/12/14/16px values.
                radius = Comp.R.CONTROL
        end
        local existing = parent:FindFirstChildOfClass("UICorner")
        if existing then
                existing.CornerRadius = UDim.new(0, radius)
                return existing
        end
        return Comp.mk("UICorner", {CornerRadius = UDim.new(0, radius)}, parent)
end

function Comp.normalizeCorners(root)
        if not root then return end
        local largeSurfaces = {
                NetWorthHero = Comp.R.CARD, QuickStats = Comp.R.CARD, Panel = Comp.R.CARD,
                FeaturedSurface = Comp.R.CARD, EmptyState = Comp.R.CARD,
                AlertSummary = Comp.R.CARD, StockFilters = Comp.R.CARD,
                HistoryEmpty = Comp.R.CARD, NotifCard = Comp.R.CARD,
        }
        local structural = {
                Header = true, HeaderDivider = true, DockDivider = true,
                RailDivider = true, Content = true, PopupLayer = true,
                Nav = true, NavItems = true, RailItems = true,
        }
        for _, inst in ipairs(root:GetDescendants()) do
                local radius = largeSurfaces[inst.Name]
                if not radius and (inst.Name:match("Card$") or inst.Name:match("Panel$")) then
                        radius = Comp.R.CARD
                end
                if radius then
                        Comp.corner(radius, inst)
                elseif inst:IsA("TextButton") or inst:IsA("TextBox") or inst:IsA("ImageButton") then
                        Comp.corner(Comp.R.CONTROL, inst)
                elseif inst:IsA("ImageLabel") and inst.Name ~= "BrandLogo" and inst.Image ~= "" then
                        Comp.corner(8, inst)
                elseif inst:IsA("Frame") and not structural[inst.Name]
                        and inst.BackgroundTransparency < 1 then
                        Comp.corner(Comp.R.CONTROL, inst)
                end
        end
end
function Comp.stroke(color, opacity, thickness, parent)
        -- Hairlines are deliberately quiet: depth comes from surface steps, not bright outlines.
        local alpha = math.clamp(tonumber(opacity) or 0.08, 0.06, 0.10)
        return Comp.mk("UIStroke", {
                Color = color or Comp.T.STROKE,
                Transparency = 1 - alpha,
                Thickness = thickness or 1,
                LineJoinMode = Enum.LineJoinMode.Round,
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        }, parent)
end
function Comp.padding(px, parent)
        px = math.floor((tonumber(px) or 8) / 4 + 0.5) * 4
        return Comp.mk("UIPadding", {
                PaddingTop = UDim.new(0, px), PaddingBottom = UDim.new(0, px),
                PaddingLeft = UDim.new(0, px), PaddingRight = UDim.new(0, px),
        }, parent)
end
function Comp.hoverable(frame, normalColor, hoverColor)
        frame.BackgroundColor3 = normalColor
        frame.MouseEnter:Connect(function() frame.BackgroundColor3 = hoverColor end)
        frame.MouseLeave:Connect(function() frame.BackgroundColor3 = normalColor end)
end

-- Config-change plumbing ----------------------------------------------------------
Comp.onChange = {}      -- key -> ordered callback entries
Comp.onChangeKeys = {}   -- key -> stable source-id -> callback entry
function Comp.onConfigChanged(key, fn, sourceId)
        if not Comp.onChange[key] then Comp.onChange[key] = {} end
        if sourceId ~= nil then
                if not Comp.onChangeKeys[key] then Comp.onChangeKeys[key] = {} end
                local existing = Comp.onChangeKeys[key][sourceId]
                if existing then
                        existing.callback = fn
                        return existing
                end
                local entry = { callback = fn, sourceId = sourceId }
                Comp.onChangeKeys[key][sourceId] = entry
                table.insert(Comp.onChange[key], entry)
                return entry
        end
        local entry = { callback = fn }
        table.insert(Comp.onChange[key], entry)
        return entry
end
function Comp.fire(key, value)
        local list = Comp.onChange[key]
        if list then
                for i = 1, #list do
                        local entry = list[i]
                        local callback = type(entry) == "table" and entry.callback or entry
                        if type(callback) == "function" then
                                pcall(callback, value)
                        end
                end
        end
end
function Comp.set(key, value, doSave)
        CONFIG[key] = value
        if doSave ~= false then Conf.save() end
        Comp.fire(key, value)
end

--] COMPONENTS (the required component system) --------------------------------------

-- createCard(parent, height, order) -> Frame
function Comp.createCard(parent, height, order)
        local card = Comp.mk("Frame", {
                Name = "Card",
                BackgroundColor3 = Comp.T.CARD,
                BackgroundTransparency = 0.10,
                BorderSizePixel = 0,
                ClipsDescendants = false, -- keep the full UIStroke perimeter visible
                Size = UDim2.new(1, 0, 0, height),
                LayoutOrder = order or 0,
        }, parent)
        Comp.corner(Comp.R.CARD, card)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, card)
        Comp.padding(12, card)
        return card
end

-- createSectionHeader(parent, title, subtitle, order) -> Frame
function Comp.createSectionHeader(parent, title, subtitle, order)
        local head = Comp.mk("Frame", {
                Name = "SectionHeader",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, subtitle and 40 or 28),
                LayoutOrder = order or 0,
        }, parent)
        local bar = Comp.mk("Frame", {
                BackgroundColor3 = Comp.T.MUTED,
                BackgroundTransparency = 0.12,
                Size = UDim2.new(0, 3, 0, subtitle and 28 or 20),
                Position = UDim2.new(0, 0, 0, 3),
                BorderSizePixel = 0,
        }, head)
        Comp.corner(2, bar)
        Comp.mk("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 14, 0, 0),
                Size = UDim2.new(1, -16, 0, subtitle and 20 or 18),
                Font = Enum.Font.GothamMedium,
                Text = title,
                TextColor3 = Comp.T.TEXT,
                TextSize = 15,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, head)
        if subtitle then
                Comp.mk("TextLabel", {
                        Name = "Subtitle",
                        BackgroundTransparency = 1,
                        Position = UDim2.new(0, 12, 0, 20),
                        Size = UDim2.new(1, -14, 0, 16),
                        Font = Enum.Font.Gotham,
                        Text = subtitle,
                        TextColor3 = Comp.T.MUTED,
                        TextSize = 12,
                        TextXAlignment = Enum.TextXAlignment.Left,
                }, head)
        end
        return head
end

-- createStatCard(parent, label, value, description, icon, order) -> handle
function Comp.createStatCard(parent, label, value, description, icon, order)
        local card = Comp.mk("Frame", {
                Name = "StatCard",
                BackgroundColor3 = Comp.T.CARD,
                BackgroundTransparency = 0.10,
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 88),
                LayoutOrder = order or 0,
                ClipsDescendants = false,
        }, parent)
        Comp.corner(Comp.R.CARD, card)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, card)

        Comp.mk("TextLabel", {
                Name = "Label",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 12, 0, 10),
                Size = UDim2.new(1, -24, 0, 16),
                Font = Enum.Font.Gotham,
                Text = label or "Stat",
                TextColor3 = Comp.T.MUTED,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, card)
        local valueLabel = Comp.mk("TextLabel", {
                Name = "Value",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 12, 0, 28),
                Size = UDim2.new(1, -24, 0, 28),
                Font = Enum.Font.GothamMedium,
                Text = value or "Unavailable",
                TextColor3 = Comp.T.TEXT,
                TextSize = 21,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        Comp.mk("TextLabel", {
                Name = "Description",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 12, 0, 60),
                Size = UDim2.new(1, -24, 0, 16),
                Font = Enum.Font.Gotham,
                Text = description or "",
                TextColor3 = Comp.T.FAINT,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)

        local handle = {
                frame = card,
                setValue = function(v, color)
                        valueLabel.Text = v
                        valueLabel.TextColor3 = color or Comp.T.TEXT
                end,
                setDescription = function(d)
                        local desc = card:FindFirstChild("Description")
                        if desc then desc.Text = d end
                end,
                setClick = function(fn)
                        card.InputBegan:Connect(function(io)
                                if io.UserInputType == Enum.UserInputType.MouseButton1
                                        or io.UserInputType == Enum.UserInputType.Touch then
                                        pcall(fn)
                                end
                        end)
                end,
        }
        return handle
end

-- createToggle(parent, key, title, description) -> handle
function Comp.createToggle(parent, key, title, description)
        -- The whole setting row is a TextButton, so title, subtitle, empty space,
        -- and the visual switch all share one forgiving mobile tap target.
        local row = Comp.mk("TextButton", {
                Name = "Toggle_" .. key,
                AutoButtonColor = false,
                Text = "",
                BackgroundColor3 = Comp.T.CARD,
                BackgroundTransparency = 0.02,
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, description and 60 or 44),
                LayoutOrder = 0,
        }, parent)
        Comp.corner(12, row)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, row)
        Comp.padding(12, row)

        local titleLabel = Comp.mk("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, -82, 0, 19),
                Position = UDim2.new(0, 0, 0, description and 4 or 0),
                Font = Enum.Font.GothamMedium,
                Text = title,
                TextColor3 = Comp.T.TEXT,
                TextSize = 14,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, row)
        if description then
                Comp.mk("TextLabel", {
                        Name = "Description",
                        BackgroundTransparency = 1,
                Position = UDim2.new(0, 0, 0, 26),
                Size = UDim2.new(1, -76, 0, 24),
                        Font = Enum.Font.Gotham,
                        Text = description,
                        TextColor3 = Comp.T.MUTED,
                        TextSize = 12,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        TextWrapped = true,
                        TextYAlignment = Enum.TextYAlignment.Top,
                }, row)
        end

        -- Decorative switch: the parent row owns all click/touch input.
        local pill = Comp.mk("Frame", {
                Name = "Pill",
                BackgroundColor3 = Comp.T.CARD_H,
                BorderSizePixel = 0,
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -1, 0.5, 0),
                Size = UDim2.new(0, 44, 0, 24),
        }, row)
        Comp.corner(12, pill)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, pill)
        local knob = Comp.mk("Frame", {
                Name = "Knob",
                BackgroundColor3 = Comp.T.MUTED,
                BorderSizePixel = 0,
                Size = UDim2.new(0, 18, 0, 18),
                Position = UDim2.new(0, 3, 0, 3),
        }, pill)
        Comp.corner(9, knob)

        local handle = {}
        local function render()
                local on = CONFIG[key] == true
                pill.BackgroundColor3 = on and Comp.accent() or Comp.T.CARD_H
                knob.BackgroundColor3 = on and Comp.T.WHITE or Comp.T.MUTED
                knob.Position = UDim2.new(on and 1 or 0, on and -21 or 3, 0, 3)
        end
        local lastToggleAt = 0
        local function toggle()
                local now = os.clock()
                if now - lastToggleAt < 0.22 then return end
                lastToggleAt = now
                local on = not (CONFIG[key] == true)
                Comp.set(key, on)
                render()
                if CONFIG.animations then
                        local tw = TweenService:Create(knob,
                                TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
                                {Position = UDim2.new(on and 1 or 0, on and -23 or 3, 0, 3)})
                        tw:Play()
                end
        end
        render()
        handle.render = render
        row.MouseButton1Click:Connect(toggle)
        Comp.onConfigChanged(key, render, row:GetFullName() .. "|toggle")
        handle.row = row
        handle.set = render
        return handle
end

-- createSlider(parent, key, minimum, maximum, step, title, fmt, callback) -> handle
function Comp.createSlider(parent, key, minimum, maximum, step, title, fmt, callback)
        local row = Comp.mk("Frame", {
                Name = "Slider_" .. key,
                BackgroundColor3 = Comp.T.CARD,
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 72),
        }, parent)
        Comp.corner(12, row)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, row)
        Comp.padding(12, row)

        local value = tonumber(CONFIG[key]) or minimum
        if value < minimum then value = minimum end
        if value > maximum then value = maximum end

        local valueLabel = Comp.mk("TextLabel", {
                Name = "Value",
                BackgroundTransparency = 1,
                Size = UDim2.new(0, 90, 0, 16),
                Position = UDim2.new(1, -90, 0, 0),
                Font = Enum.Font.GothamMedium,
                Text = "",
                TextColor3 = Comp.T.TEXT,
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Right,
        }, row)
        Comp.mk("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, -100, 0, 16),
                Font = Enum.Font.GothamMedium,
                Text = title or key,
                TextColor3 = Comp.T.TEXT,
                TextSize = 14,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, row)

        local track = Comp.mk("Frame", {
                Name = "Track",
                BackgroundColor3 = Comp.T.CARD_H,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 36),
                Size = UDim2.new(1, 0, 0, 6),
        }, row)
        Comp.corner(3, track)
        local fill = Comp.mk("Frame", {
                Name = "Fill",
                BackgroundColor3 = Comp.accent(),
                BorderSizePixel = 0,
                Size = UDim2.new(0.5, 0, 1, 0),
        }, track)
        Comp.corner(3, fill)
        local nub = Comp.mk("Frame", {
                Name = "Nub",
                BackgroundColor3 = Comp.T.WHITE,
                BorderSizePixel = 0,
                Size = UDim2.new(0, 14, 0, 14),
                Position = UDim2.new(0.5, -7, 0.5, -7),
        }, track)
        Comp.corner(7, nub)

        local handle = {}
        local function render()
                local rel = (value - minimum) / math.max(1e-6, maximum - minimum)
                rel = math.clamp(rel, 0, 1)
                fill.Size = UDim2.new(rel, 0, 1, 0)
                nub.Position = UDim2.new(rel, -7, 0.5, -7)
                valueLabel.Text = fmt and fmt(value) or tostring(math.floor(value))
        end
        local function setValue(v, notify)
                v = math.clamp(v, minimum, maximum)
                v = math.floor((v + step * 0.5) / step) * step
                if v ~= value then
                        value = v
                        render()
                        if notify ~= false then Comp.set(key, v) end
                        if callback then pcall(callback, v) end
                end
        end
        render()
        handle.render = render
        handle.row = row

        local dragging = false
        local touchStartX = nil
        local touchDragging = false
        local TOUCH_DRAG_THRESHOLD = 7
        local function setFromX(x)
                local abs = track.AbsolutePosition.X
                local size = math.max(1, track.AbsoluteSize.X)
                local rel = math.clamp((x - abs) / size, 0, 1)
                setValue(minimum + rel * (maximum - minimum), true)
        end
        track.InputBegan:Connect(function(io)
                if io.UserInputType == Enum.UserInputType.MouseButton1
                        or io.UserInputType == Enum.UserInputType.Touch then
                        if io.UserInputType == Enum.UserInputType.Touch then
                                -- Ignore tiny finger jitter; only begin changing after a deliberate drag.
                                touchStartX = io.Position.X
                                touchDragging = false
                                dragging = true
                        else
                                dragging = true
                                setFromX(io.Position.X)
                        end
                end
        end)
        local inputEndConn = bindShell(UserInputService.InputEnded:Connect(function(io)
                if io.UserInputType == Enum.UserInputType.MouseButton1
                        or io.UserInputType == Enum.UserInputType.Touch then
                        dragging = false
                        touchStartX = nil
                        touchDragging = false
                end
        end))
        local inputChangedConn = bindShell(UserInputService.InputChanged:Connect(function(io)
                if not dragging then return end
                if io.UserInputType == Enum.UserInputType.MouseMovement then
                        setFromX(io.Position.X)
                elseif io.UserInputType == Enum.UserInputType.Touch and touchStartX then
                        if not touchDragging and math.abs(io.Position.X - touchStartX) >= TOUCH_DRAG_THRESHOLD then
                                touchDragging = true
                        end
                        if touchDragging then setFromX(io.Position.X) end
                end
        end))
        row.Destroying:Connect(function()
                if inputEndConn then inputEndConn:Disconnect() end
                if inputChangedConn then inputChangedConn:Disconnect() end
        end)
        Comp.onConfigChanged(key, function(v)
                v = tonumber(v) or value
                if v ~= value then
                        value = v
                        render()
                end
        end, row:GetFullName() .. "|slider")
        return handle
end

-- createDropdown(parent, key, options, title, callback) -> handle
-- Menus are rendered above the scroll/card layer, never expand the filter card,
-- and use Activated so taps and mouse clicks follow the same selection path.
function Comp.createDropdown(parent, key, options, title, callback)
        local holder = Comp.mk("Frame", {
                Name = "Dropdown_" .. key, BackgroundColor3 = Comp.T.CARD,
                BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 40), ClipsDescendants = false,
        }, parent)
        Comp.corner(Comp.R.CONTROL, holder)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, holder)
        Comp.padding(8, holder)

        local current = tostring(CONFIG[key] or "")
        local currentLabel = current
        local function resolveOptions()
                local resolved = type(options) == "function" and options() or options
                return type(resolved) == "table" and resolved or {}
        end
        local function labelFor(value)
                for _, opt in ipairs(resolveOptions()) do
                        if tostring(opt.value) == tostring(value) then return opt.label end
                end
                return resolveOptions()[1] and resolveOptions()[1].label or tostring(value)
        end
        currentLabel = labelFor(current)

        local button = Comp.mk("TextButton", {
                Name = "Button", BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 1, 0), Font = Enum.Font.GothamMedium,
                Text = (title and (title .. ": ") or "") .. currentLabel,
                TextColor3 = Comp.T.TEXT, TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
                AutoButtonColor = false,
        }, holder)

        local panel = Comp.mk("Frame", {
                Name = "DropdownPopup_" .. key, BackgroundColor3 = Comp.T.CARD_H,
                BackgroundTransparency = 0, BorderSizePixel = 0, Visible = false,
                Size = UDim2.fromOffset(180, 160), ZIndex = 500,
                ClipsDescendants = false, -- preserve the complete rounded popup stroke
        }, Shell.popupLayer or Shell.root)
        Comp.corner(12, panel)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, panel)
        local optionScroll = Comp.mk("ScrollingFrame", {
                Name = "Options", BackgroundTransparency = 1, BorderSizePixel = 0,
                Position = UDim2.fromOffset(5, 5), Size = UDim2.new(1, -10, 1, -10),
                CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
                ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3,
                ScrollBarImageColor3 = Comp.T.MUTED, ZIndex = 501,
        }, panel)
        local optionLayout = Comp.mk("UIListLayout", {
                Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder,
        }, optionScroll)
        local optionPadding = Comp.mk("UIPadding", {
                PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2),
        }, optionScroll)

        local handle = {row = holder, button = button, panel = panel}
        local isOpen = false
        local optionButtons = {}
        local function positionPanel()
                local root = Shell.root
                if not root or not panel or not button then return end
                local outerScale = Shell.scale and math.max(0.01, Shell.scale.Scale) or 1
                local rootPos, rootSize = root.AbsolutePosition, root.AbsoluteSize
                local buttonPos, buttonSize = button.AbsolutePosition, button.AbsoluteSize
                local x = (buttonPos.X - rootPos.X) / outerScale
                local y = (buttonPos.Y - rootPos.Y + buttonSize.Y + 5) / outerScale
                local panelW = math.max(154, buttonSize.X / outerScale)
                local panelH = (panel.Size.Y.Offset > 0 and panel.Size.Y.Offset or 160)
                local maxW = math.max(100, rootSize.X / outerScale - 16)
                panelW = math.min(panelW, maxW)
                local rootH = rootSize.Y / outerScale
                local topLimit = 82
                local bottomReserve = Shell.layoutMode == "dock" and 88 or 10
                local bottomLimit = math.max(topLimit + 42, rootH - bottomReserve)
                panelH = math.min(panelH, math.max(90, bottomLimit - topLimit))
                if y + panelH > bottomLimit then
                        y = (buttonPos.Y - rootPos.Y) / outerScale - panelH - 5
                end
                x = math.clamp(x, 8, math.max(8, rootSize.X / outerScale - panelW - 8))
                y = math.clamp(y, topLimit, math.max(topLimit, bottomLimit - panelH))
                panel.Position = UDim2.fromOffset(x, y)
                panel.Size = UDim2.fromOffset(panelW, panelH)
        end
        local function close()
                isOpen = false
                panel.Visible = false
                if Comp.activeDropdown == handle then Comp.activeDropdown = nil end
                button.Text = (title and (title .. ": ") or "") .. labelFor(CONFIG[key])
        end
        local function selectOption(opt)
                current = tostring(opt.value)
                currentLabel = tostring(opt.label)
                Comp.set(key, opt.value)
                if callback then pcall(callback, opt.value) end
                close()
        end
        local function rebuildOptions()
                for _, item in ipairs(optionButtons) do pcall(function() item:Destroy() end) end
                table.clear(optionButtons)
                local resolved = resolveOptions()
                for i, opt in ipairs(resolved) do
                        local btn = Comp.mk("TextButton", {
                                Name = "Option_" .. tostring(i),
                                BackgroundColor3 = tostring(opt.value) == tostring(CONFIG[key]) and Comp.T.CARD or Comp.T.CARD_H,
                                BackgroundTransparency = 0.08, BorderSizePixel = 0,
                                Size = UDim2.new(1, 0, 0, 30),
                                Font = Enum.Font.GothamMedium, Text = tostring(opt.label),
                                TextColor3 = tostring(opt.value) == tostring(CONFIG[key]) and Comp.T.TEXT or Comp.T.MUTED,
                                TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left,
                                AutoButtonColor = false, LayoutOrder = i, ZIndex = 502,
                        }, optionScroll)
                        Comp.corner(9, btn)
                        local inset = Comp.mk("UIPadding", {PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 6)}, btn)
                        btn.Activated:Connect(function() selectOption(opt) end)
                        table.insert(optionButtons, btn)
                end
                local visibleRows = math.min(#resolved, 7)
                local height = math.max(42, visibleRows * 33 + 12)
                panel.Size = UDim2.fromOffset(180, height)
                optionScroll.CanvasPosition = Vector2.new(0, 0)
                return #resolved
        end
        local function toggle()
                if isOpen then close(); return end
                if Comp.activeDropdown and Comp.activeDropdown ~= handle then Comp.activeDropdown.close() end
                rebuildOptions()
                if #optionButtons == 0 then return end
                isOpen = true
                Comp.activeDropdown = handle
                button.Text = (title and (title .. ": ") or "") .. labelFor(CONFIG[key])
                panel.Visible = true
                positionPanel()
        end
        button.Activated:Connect(toggle)
        handle.close = close
        handle.updateOptions = function(nextOptions)
                options = nextOptions
                if isOpen then rebuildOptions(); positionPanel() end
                button.Text = (title and (title .. ": ") or "") .. labelFor(CONFIG[key])
        end
        return handle
end

-- createNavigationButton(parent, page) -> handle
function Comp.createNavigationButton(parent, page, variant)
        local isRail = variant == "rail"
        local btn = Comp.mk("TextButton", {
                Name = "Nav_" .. page.id .. "_" .. tostring(variant or "dock"),
                AutoButtonColor = false,
                BackgroundColor3 = Comp.accent(),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Size = isRail and UDim2.fromOffset(48, 42) or UDim2.new(1, 0, 1, 0),
                Text = "",
        }, parent)
        Comp.corner(12, btn)
        local border = Comp.stroke(Comp.T.STROKE, 0.08, 1, btn)
        border.Enabled = false

        local iconText = type(page.icon) == "string" and page.icon or ""
        local iconLabel = Comp.mk("TextLabel", {
                Name = "Icon",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(0.5, 0),
                Position = UDim2.new(0.5, 0, 0, 4),
                Size = UDim2.new(1, -8, 0, 22),
                Font = Enum.Font.GothamMedium,
                Text = iconText,
                Visible = iconText ~= "",
                TextColor3 = Comp.T.MUTED,
                TextSize = 18,
                TextXAlignment = Enum.TextXAlignment.Center,
        }, btn)
        local label = Comp.mk("TextLabel", {
                Name = "Label",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(0.5, 0),
                Position = iconText == "" and UDim2.new(0.5, 0, 0.5, -7)
                        or UDim2.new(0.5, 0, 0, isRail and 25 or 26),
                Size = UDim2.new(1, -4, 0, 14),
                Font = Enum.Font.GothamMedium,
                Text = page.title or page.id,
                TextColor3 = Comp.T.MUTED,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Center,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, btn)
        local indicator = Comp.mk("Frame", {
                Name = "ActiveDot",
                BackgroundColor3 = Comp.accent(),
                BorderSizePixel = 0,
                AnchorPoint = Vector2.new(0.5, 1),
                Position = UDim2.new(0.5, 0, 1, isRail and -2 or -1),
                Size = UDim2.fromOffset(5, 5),
                BackgroundTransparency = 1,
        }, btn)
        Comp.corner(3, indicator)

        local handle = {
                button = btn,
                setActive = function(active)
                        btn.BackgroundColor3 = active and Comp.T.CARD_H or Comp.T.CARD
                        btn.BackgroundTransparency = active and 0.28 or 1
                        border.Enabled = false
                        iconLabel.TextColor3 = active and Comp.accent() or Comp.T.MUTED
                        label.TextColor3 = active and Comp.accent() or Comp.T.MUTED
                        indicator.BackgroundTransparency = active and 0 or 1
                end,
                setCollapsed = function() end,
        }
        local lastNavAt = 0
        btn.MouseButton1Click:Connect(function()
                local now = os.clock()
                if now - lastNavAt < 0.18 then return end
                lastNavAt = now
                Shell.go(page.id)
        end)
        return handle
end

-- createToast(message, type) — top-center stack in the overlay gui
function Comp.createToast(message, toastType)
        if not (Shell.toastLayer and Shell.toastLayer.Parent) then return end
        local color = Comp.T.MUTED
        if toastType == "success" then color = Comp.T.GOOD end
        if toastType == "error" then color = Comp.T.BAD end
        if toastType == "info" then color = Comp.accent() end

        local card = Comp.mk("Frame", {
                Name = "Toast",
                BackgroundColor3 = Comp.T.CARD,
                BorderSizePixel = 0,
                Size = UDim2.new(0, 260, 0, 38),
                LayoutOrder = -os.clock(),
        }, Shell.toastLayer)
        Comp.corner(10, card)
        Comp.stroke(Comp.T.STROKE, 0.2, 1, card)
        local dot = Comp.mk("Frame", {
                BackgroundColor3 = color,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 10, 0.5, -4),
                Size = UDim2.new(0, 8, 0, 8),
        }, card)
        Comp.corner(4, dot)
        Comp.mk("TextLabel", {
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 26, 0, 0),
                Size = UDim2.new(1, -36, 1, 0),
                Font = Enum.Font.GothamMedium,
                Text = tostring(message),
                TextColor3 = Comp.T.TEXT,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)

        if CONFIG.animations then
                local scale = Comp.mk("UIScale", {Scale = 0.85}, card)
                TweenService:Create(scale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = 1}):Play()
                schedule(2.4, function()
                        if card.Parent then
                                TweenService:Create(card, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                                        {BackgroundTransparency = 1}):Play()
                                schedule(0.25, function() card:Destroy() end)
                        end
                end)
        else
                schedule(2.4, function() card:Destroy() end)
        end
end

-- createModal(parent, config{title, rows, buttons}) — in-window modal
function Comp.createModal(parent, config)
        local overlay = Comp.mk("TextButton", {
                Name = "ModalOverlay",
                AutoButtonColor = false,
                BackgroundColor3 = Comp.T.BG,
                BackgroundTransparency = 0.35,
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 1, 0),
                Text = "",
                ZIndex = 50,
        }, parent)

        local panel = Comp.mk("Frame", {
                Name = "Modal",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.5, 0, 0.5, 0),
                BackgroundColor3 = Comp.T.CARD,
                BorderSizePixel = 0,
                Size = UDim2.new(0, 420, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                ZIndex = 51,
        }, overlay)
        Comp.corner(14, panel)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, panel)
        Comp.padding(16, panel)

        Comp.mk("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 24),
                Font = Enum.Font.GothamMedium,
                Text = config.title or "",
                TextColor3 = Comp.T.TEXT,
                TextSize = 17,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, panel)

        local list = Comp.mk("UIListLayout", {
                Padding = UDim.new(0, 8),
                SortOrder = Enum.SortOrder.LayoutOrder,
                HorizontalAlignment = Enum.HorizontalAlignment.Center,
        }, panel)
        list.Parent = panel

        if config.rows then
                for i = 1, #config.rows do
                        local r = config.rows[i]
                        local row = Comp.mk("Frame", {
                                BackgroundColor3 = Comp.T.CARD_H,
                                BorderSizePixel = 0,
                                Size = UDim2.new(1, 0, 0, 40),
                                LayoutOrder = i,
                        }, panel)
                        Comp.corner(8, row)
                        Comp.padding(10, row)
                        Comp.mk("TextLabel", {
                                BackgroundTransparency = 1,
                                Size = UDim2.new(0.55, 0, 1, 0),
                                Font = Enum.Font.GothamMedium,
                                Text = r.label or "",
                                TextColor3 = Comp.T.TEXT,
                                TextSize = 13,
                                TextXAlignment = Enum.TextXAlignment.Left,
                        }, row)
                        Comp.mk("TextLabel", {
                                BackgroundTransparency = 1,
                                Position = UDim2.new(0.55, 0, 0, 0),
                                Size = UDim2.new(0.45, 0, 1, 0),
                                Font = Enum.Font.GothamMedium,
                                Text = r.value or "",
                                TextColor3 = r.color or Comp.T.MUTED,
                                TextSize = 13,
                                TextXAlignment = Enum.TextXAlignment.Right,
                                TextTruncate = Enum.TextTruncate.AtEnd,
                        }, row)
                end
        end
        if config.custom then pcall(config.custom, panel) end

        local btnRow = Comp.mk("Frame", {
                Name = "Buttons",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 34),
                LayoutOrder = 100,
        }, panel)
        local btnList = Comp.mk("UIListLayout", {
                FillDirection = Enum.FillDirection.Horizontal,
                Padding = UDim.new(0, 10),
                HorizontalAlignment = Enum.HorizontalAlignment.Center,
        }, btnRow)
        btnList.Parent = btnRow

        local buttons = config.buttons or {{label = "CLOSE"}}
        for i = 1, #buttons do
                local b = buttons[i]
                local btn = Comp.mk("TextButton", {
                        AutoButtonColor = false,
                        BackgroundColor3 = b.primary and Comp.accent() or Comp.T.CARD_H,
                        BorderSizePixel = 0,
                        Size = UDim2.new(0, 130, 1, 0),
                        Font = Enum.Font.GothamMedium,
                        Text = b.label,
                        TextColor3 = Comp.T.WHITE,
                        TextSize = 13,
                }, btnRow)
                Comp.corner(8, btn)
                Comp.hoverable(btn, b.primary and Comp.accent() or Comp.T.CARD_H, Comp.T.CARD_H)
                btn.MouseButton1Click:Connect(function()
                        overlay:Destroy()
                        if b.callback then pcall(b.callback) end
                end)
        end
        overlay.MouseButton1Click:Connect(function()
                if config.dismiss ~= false then overlay:Destroy() end
        end)
        return overlay
end
--]] SHELL — main window, sidebar, header, pages --------------------------------
Shell.gui = nil
Shell.root = nil
Shell.scale = nil
Shell.sidebar = nil
Shell.navButtons = {}
Shell.pageScrolls = {}
Shell.activePage = nil
Shell.blur = nil
Shell.open = false
Shell.miniConnections = {}
Shell.miniGui = nil
SplashShown = false

function Shell.isOpen()
        return Shell.open and Shell.root and Shell.root.Parent ~= nil
end

-- page registry (filled by Pages modules below)
Shell.PAGE_DEFS = {}

function Shell.pageScroll(parent)
        local sf = Comp.mk("ScrollingFrame", {
                Name = "Scroll",
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 18, 0, 14),
                Size = UDim2.new(1, -36, 1, -28),
                ClipsDescendants = true,
                CanvasSize = UDim2.new(0, 0, 0, 0),
                AutomaticCanvasSize = Enum.AutomaticSize.Y,
                ScrollingDirection = Enum.ScrollingDirection.Y,
                ScrollBarThickness = 4,
                ScrollBarImageColor3 = Comp.T.FAINT,
                ScrollBarImageTransparency = 0.45,
                ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
        }, parent)
        local list = Comp.mk("UIListLayout", {
                Padding = UDim.new(0, 12),
                SortOrder = Enum.SortOrder.LayoutOrder,
        }, sf)
        list.Parent = sf
        -- UIStroke is centered on the card edge. Keep a real inset between that
        -- edge and the ScrollingFrame clip boundary on both sides.
        Comp.mk("UIPadding", {
                PaddingLeft = UDim.new(0, 4),
                PaddingRight = UDim.new(0, 6),
        }, sf)
        return sf
end

function Shell.resolveBackgroundAsset()
        if type(BG_IMAGE_ASSET_ID) == "string"
                and BG_IMAGE_ASSET_ID:match("^rbxassetid://%d+$") then
                return BG_IMAGE_ASSET_ID, "Roblox asset ID"
        end

        local assetLoader
        local fileExists
        pcall(function()
                if type(getcustomasset) == "function" then
                        assetLoader = getcustomasset
                elseif type(getsynasset) == "function" then
                        assetLoader = getsynasset
                elseif type(genv.getcustomasset) == "function" then
                        assetLoader = genv.getcustomasset
                elseif type(genv.getsynasset) == "function" then
                        assetLoader = genv.getsynasset
                end
                if type(isfile) == "function" then
                        fileExists = isfile
                elseif type(genv.isfile) == "function" then
                        fileExists = genv.isfile
                end
        end)
        if type(assetLoader) ~= "function" then
                return nil, "Local image loading is not supported by this executor"
        end

        for _, path in ipairs(BG_IMAGE_PATHS) do
                local exists = true
                if type(fileExists) == "function" then
                        local ok, found = pcall(fileExists, path)
                        exists = ok and found == true
                end
                if exists then
                        local ok, asset = pcall(assetLoader, path)
                        if ok and type(asset) == "string" and asset ~= "" then
                                return asset, path
                        end
                end
        end
        return nil, "File not found: " .. BG_IMAGE_FILE
end

function Shell.createBackgroundImage(parent)
        if not parent then return nil end
        local asset, source = Shell.resolveBackgroundAsset()
        Shell.backgroundImageStatus = source
        if not asset then
                warn("[ZENX] Background image not loaded: " .. tostring(source)
                        .. ". Add " .. BG_IMAGE_FILE .. " to the executor file workspace or set BG_IMAGE_ASSET_ID.")
                return nil
        end

        local image = Comp.mk("ImageLabel", {
                Name = "ZenXBackgroundImage",
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Position = UDim2.fromScale(0, 0),
                Size = UDim2.fromScale(1, 1),
                Image = asset,
                ImageColor3 = Color3.new(1, 1, 1),
                ImageTransparency = 0.24,
                ScaleType = Enum.ScaleType.Crop,
                ZIndex = 1,
                Active = false,
                Selectable = false,
        }, parent)
        Comp.mk("Frame", {
                Name = "ZenXBackgroundTint",
                BackgroundColor3 = Comp.T.BG,
                BackgroundTransparency = 0.43,
                BorderSizePixel = 0,
                Position = UDim2.fromScale(0, 0),
                Size = UDim2.fromScale(1, 1),
                ZIndex = 1,
                Active = false,
                Selectable = false,
        }, parent)
        Shell.backgroundImage = image
        return image
end

function Shell.createAtmosphere(parent)
        if not parent or CONFIG.atmosphereEnabled == false then return nil end
        local layer = Comp.mk("Frame", {
                Name = "Atmosphere", BackgroundTransparency = 1, BorderSizePixel = 0,
                Size = UDim2.fromScale(1, 1), ClipsDescendants = true,
                Active = false, Selectable = false, ZIndex = 1,
        }, parent)
        -- Procedural halftone: brighter near the outer edges, fading toward the
        -- readable center. Native Frames avoid remote-image and executor loaders.
        local columns, rows = 24, 13
        for row = 1, rows do
                local ny = (row - 0.5) / rows
                for col = 1, columns do
                        local nx = (col - 0.5) / columns
                        local left = math.exp(-nx * 5.2)
                        local right = math.exp(-(1 - nx) * 5.2)
                        local edge = math.max(left, right)
                        local wave = 0.5 + 0.5 * math.sin((nx * 17.0) + (ny * 10.5))
                        local vertical = 0.55 + 0.45 * math.sin(ny * math.pi)
                        local opacity = (0.012 + 0.075 * edge + 0.018 * wave) * vertical
                        if opacity >= 0.025 then
                                local dotSize = 1.5 + (wave * 0.8)
                                local dot = Comp.mk("Frame", {
                                        Name = "HalftoneDot",
                                        AnchorPoint = Vector2.new(0.5, 0.5),
                                        Position = UDim2.fromScale(nx, ny),
                                        Size = UDim2.fromOffset(dotSize, dotSize),
                                        BackgroundColor3 = Comp.T.PATTERN,
                                        BackgroundTransparency = 1 - math.clamp(opacity, 0.02, 0.105),
                                        BorderSizePixel = 0, ZIndex = 1,
                                        Active = false, Selectable = false,
                                }, layer)
                                Comp.corner(1, dot)
                        end
                end
        end
        -- Two restrained glints echo the supplied monochrome reference without
        -- placing a large decorative symbol behind important information.
        local function glint(x, y, length, rotation, opacity)
                local ray = Comp.mk("Frame", {
                        Name = "AtmosphereGlint", AnchorPoint = Vector2.new(0.5, 0.5),
                        Position = UDim2.fromScale(x, y), Size = UDim2.fromOffset(1, length),
                        Rotation = rotation, BackgroundColor3 = Comp.T.PATTERN,
                        BackgroundTransparency = 1 - opacity, BorderSizePixel = 0,
                        ZIndex = 1, Active = false, Selectable = false,
                }, layer)
                Comp.corner(1, ray)
        end
        glint(0.78, 0.23, 34, 0, 0.045)
        glint(0.78, 0.23, 28, 90, 0.035)
        glint(0.22, 0.76, 22, 35, 0.028)
        glint(0.22, 0.76, 18, -35, 0.025)
        return layer
end

local function getSafeShellBounds(viewport)
        -- Keep the shell below Roblox's mobile status/top-bar region.
        local topSafe = math.clamp(math.floor(viewport.Y * 0.13), 48, 82)
        local bottomSafe = math.clamp(math.floor(viewport.Y * 0.025), 10, 18)
        local usableHeight = math.max(200, viewport.Y - topSafe - bottomSafe)
        local height = math.min(900, math.max(200, usableHeight * 0.92))
        local centerY = topSafe + (viewport.Y - topSafe - bottomSafe) * 0.5
        return height, centerY
end

function Shell.build()
        -- Rebuild-safe cleanup: disconnect mini-pill input listeners before replacing it.
        Shell.destroyMiniPill()
        -- Rebuild-safe cleanup: only owned overlays are removed.
        pcall(function()
                for _, guiName in ipairs({"ZCT_Hub", "ZCT_Toasts", "ZCT_Notifs", "ZCT_Mini"}) do
                        local old = PlayerGui:FindFirstChild(guiName)
                        if old then old:Destroy() end
                end
        end)
        Shell.activePage = nil
        Shell.navButtons = {}
        Shell.currentCollapsed = false
        Shell.pill = nil
        Shell.miniGui = nil

        -- Independent toast layer.
        local toastGui = Comp.mk("ScreenGui", {
                Name = "ZCT_Toasts", IgnoreGuiInset = true, ResetOnSpawn = false,
                ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 2000,
        }, PlayerGui)
        Shell.toastGui = toastGui
        Shell.toastLayer = Comp.mk("Frame", {
                Name = "Stack", AnchorPoint = Vector2.new(0.5, 0),
                Position = UDim2.new(0.5, 0, 0, 56), Size = UDim2.new(0, 280, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
        }, toastGui)
        Comp.mk("UIListLayout", {
                Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder,
                VerticalAlignment = Enum.VerticalAlignment.Top,
        }, Shell.toastLayer)

        -- Independent spawn-notification layer.
        local notifGui = Comp.mk("ScreenGui", {
                Name = "ZCT_Notifs", IgnoreGuiInset = true, ResetOnSpawn = false,
                ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 1900,
        }, PlayerGui)
        Shell.notifGui = notifGui
        Shell.notifStack = Comp.mk("Frame", {
                Name = "Stack", AnchorPoint = Vector2.new(1, 1),
                Position = UDim2.new(1, -18, 1, -18),
                Size = UDim2.new(0, math.max(220, math.min(360, (Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize.X or 390) - 24)), 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
        }, notifGui)
        Comp.mk("UIListLayout", {
                Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder,
                VerticalAlignment = Enum.VerticalAlignment.Bottom,
        }, Shell.notifStack)
        Shell.applyNotifPosition()

        -- Main mobile-first glass container. Portrait uses bottom navigation;
        -- landscape uses a 70px left rail with 54px controls (44px minimum target).
        local gui = Comp.mk("ScreenGui", {
                Name = "ZCT_Hub", IgnoreGuiInset = true, ResetOnSpawn = false,
                ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 1000,
        }, PlayerGui)
        Shell.gui = gui

        local camera = Workspace.CurrentCamera
        local viewport = camera and camera.ViewportSize or Vector2.new(390, 844)
        local rootWidth = math.min(620, math.max(280, viewport.X - 32))
        local rootHeight, rootCenterY = getSafeShellBounds(viewport)
        local root = Comp.mk("Frame", {
                Name = "Root", AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.5, 0, 0, rootCenterY),
                Size = UDim2.fromOffset(rootWidth, rootHeight),
                BackgroundColor3 = Comp.T.SURFACE, BackgroundTransparency = 0.14,
                BorderSizePixel = 0, ClipsDescendants = true,
        }, gui)
        Shell.root = root
        Comp.corner(Comp.R.SHELL, root)
        local rootEdge = Comp.mk("Frame", {
                Name = "RootEdge", BackgroundTransparency = 1, BorderSizePixel = 0,
                Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4),
                ZIndex = 100, Active = false, Selectable = false,
        }, root)
        Comp.corner(math.max(4, Comp.R.SHELL - 2), rootEdge)
        Comp.stroke(Comp.T.STROKE, 0.10, 1, rootEdge)
        Comp.mk("UIScale", {Name = "Scale", Scale = math.min(1, tonumber(CONFIG.uiScale) or 1)}, root)
        Shell.scale = root:FindFirstChild("Scale")
        Shell.backgroundImage = nil
        Shell.createBackgroundImage(root)
        Shell.atmosphere = Shell.createAtmosphere(root)

        -- Header: identity/status on the left; current cash and XP on the right.
        local header = Comp.mk("Frame", {
                Name = "Header", BackgroundColor3 = Comp.T.BG2,
                BackgroundTransparency = 0.14, BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(1, 0, 0, 80),
        }, root)
        Shell.header = header
        Comp.mk("Frame", {
                Name = "HeaderDivider", BackgroundColor3 = Comp.T.STROKE,
                BackgroundTransparency = 0.88, BorderSizePixel = 0,
                Position = UDim2.new(0, 16, 1, -1), Size = UDim2.new(1, -32, 0, 1),
        }, header)
        local logoReady = hasUsableLogoImageId(LOGO_IMAGE_ID)
        if logoReady then
                Comp.mk("ImageLabel", {
                        Name = "BrandLogo", BackgroundTransparency = 1,
                        Position = UDim2.new(0, 12, 0.5, -22), Size = UDim2.fromOffset(44, 44),
                        Image = LOGO_IMAGE_ID, ScaleType = Enum.ScaleType.Fit,
                        ImageTransparency = 0,
                }, header)
        else
                local fallback = Comp.mk("Frame", {
                        Name = "BrandMark", BackgroundColor3 = Comp.T.CARD_H, BorderSizePixel = 0,
                        Position = UDim2.new(0, 12, 0.5, -20), Size = UDim2.fromOffset(40, 40),
                }, header)
                Comp.corner(10, fallback)
                Comp.mk("TextLabel", {
                        Name = "Monogram", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
                        Font = Enum.Font.GothamMedium, Text = "Z", TextColor3 = Comp.T.TEXT, TextSize = 20,
                }, fallback)
        end
        Comp.mk("TextLabel", {
                Name = "Brand", BackgroundTransparency = 1,
                Position = UDim2.new(0, 64, 0, 15), Size = UDim2.new(0, 104, 0, 24),
                Font = Enum.Font.GothamMedium, Text = "ZENX", TextColor3 = Comp.T.TEXT,
                TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left,
                Visible = true,
        }, header)
        local status = Comp.mk("TextLabel", {
                Name = "ProfileStatus", BackgroundTransparency = 1,
                Position = UDim2.new(0, 64, 0, 42), Size = UDim2.new(0, 132, 0, 18),
                Font = Enum.Font.Gotham,
                Text = Profile.isConnected() and "Connected" or "Connecting",
                TextColor3 = Profile.isConnected() and Comp.T.GOOD or Comp.T.WARN,
                TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
        }, header)
        Shell.footerLive = status

        local stats = Comp.mk("Frame", {
                Name = "HeaderStats", BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -52, 0.5, 0),
                Size = UDim2.new(0, 176, 0, 48),
        }, header)
        local function makeHeaderStat(name, title, value, xScale, width)
                local block = Comp.mk("Frame", {
                        Name = name, BackgroundTransparency = 1,
                        Position = UDim2.new(xScale, 0, 0, 0), Size = UDim2.new(0, width, 1, 0),
                }, stats)
                Comp.mk("TextLabel", {
                        Name = "Label", BackgroundTransparency = 1,
                        Position = UDim2.new(0, 0, 0, 2), Size = UDim2.new(1, 0, 0, 14),
                        Font = Enum.Font.GothamMedium, Text = title,
                        TextColor3 = Comp.T.FAINT, TextSize = 11,
                        TextXAlignment = Enum.TextXAlignment.Right,
                }, block)
                local valueLabel = Comp.mk("TextLabel", {
                        Name = "Value", BackgroundTransparency = 1,
                        Position = UDim2.new(0, 0, 0, 19), Size = UDim2.new(1, 0, 0, 24),
                        Font = Enum.Font.GothamMedium, Text = value,
                        TextColor3 = Comp.T.TEXT, TextSize = 13,
                        TextXAlignment = Enum.TextXAlignment.Right,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                }, block)
                return valueLabel
        end
        Shell.moneyChip = makeHeaderStat("CashStat", "Cash", "Unavailable", 0, 84)
        Shell.xpChip = makeHeaderStat("XPStat", "XP", "Unavailable", 0, 0)
        -- Place the XP stat in the right half of the stats group.
        local xpBlock = stats:FindFirstChild("XPStat")
        if xpBlock then
                xpBlock.Position = UDim2.new(0, 92, 0, 0)
                xpBlock.Size = UDim2.new(0, 84, 1, 0)
        end
        local minimizeButton = Comp.mk("TextButton", {
                Name = "MinimizeButton", AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD_H, BackgroundTransparency = 0.08,
                BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5),
                Size = UDim2.fromOffset(30, 30),
                Position = UDim2.new(1, -12, 0.5, 0),
                Font = Enum.Font.GothamMedium, Text = "−", TextSize = 22,
                TextColor3 = Comp.T.MUTED,
        }, header)
        Comp.corner(Comp.R.CONTROL, minimizeButton)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, minimizeButton)
        minimizeButton.Activated:Connect(function() Shell.minimize() end)
        Shell.minimizeButton = minimizeButton

        -- Scrollable pages are built once; page selection only switches visibility.
        local content = Comp.mk("Frame", {
                Name = "Content", BackgroundTransparency = 1,
                Position = UDim2.new(0, 0, 0, 80), Size = UDim2.new(1, 0, 1, -160),
                ClipsDescendants = true,
        }, root)
        Shell.content = content
        local innerScale = Comp.mk("UIScale", {
                Name = "ContentScale", Scale = math.clamp(tonumber(CONFIG.contentScale) or 1.0, 0.96, 1.0),
        }, content)
        Shell.innerScale = innerScale
        -- Dropdowns render in a shell-level overlay so they are never clipped by cards/scroll frames.
        Shell.popupLayer = Comp.mk("Frame", {
                Name = "PopupLayer", BackgroundTransparency = 1, BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(1, 0, 1, 0),
                ZIndex = 200, ClipsDescendants = false, Active = false,
        }, root)
        for i = 1, #Shell.PAGE_DEFS do
                local def = Shell.PAGE_DEFS[i]
                local page = Comp.mk("Frame", {
                        Name = "Page_" .. def.id, BackgroundTransparency = 1,
                        Size = UDim2.new(1, 0, 1, 0), Visible = false,
                }, content)
                def.frame = page
                def.scroll = Shell.pageScroll(page)
                def.build()
        end

        -- Portrait bottom dock: 24px reserved at the bottom for gesture-safe padding.
        local navDock = Comp.mk("Frame", {
                Name = "NavigationDock", BackgroundColor3 = Comp.T.BG2,
                BackgroundTransparency = 0.18, BorderSizePixel = 0,
                AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0),
                Size = UDim2.new(1, 0, 0, 80),
        }, root)
        Shell.navDock = navDock
        Comp.corner(Comp.R.PANEL, navDock)
        Comp.stroke(Comp.T.STROKE, 0.10, 1, navDock)
        Comp.mk("Frame", {
                Name = "DockDivider", BackgroundColor3 = Comp.T.STROKE,
                BackgroundTransparency = 0.88, BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 1),
        }, navDock)
        local navHolder = Comp.mk("Frame", {
                Name = "Nav", BackgroundTransparency = 1,
                Position = UDim2.new(0, 5, 0, 4), Size = UDim2.new(1, -10, 0, 50),
        }, navDock)
        Shell.navHolder = navHolder
        local navGrid = Comp.mk("UIGridLayout", {
                CellSize = UDim2.new(1 / math.max(1, #Shell.PAGE_DEFS), -2, 0, 50),
                CellPadding = UDim2.new(0, 2, 0, 0), SortOrder = Enum.SortOrder.LayoutOrder,
                HorizontalAlignment = Enum.HorizontalAlignment.Center,
                VerticalAlignment = Enum.VerticalAlignment.Center,
        }, navHolder)
        Shell.navGrid = navGrid

        -- Landscape side rail; each control is 54x54 and centered in a 70px rail.
        local sidebar = Comp.mk("Frame", {
                Name = "NavigationRail", BackgroundColor3 = Comp.T.BG2,
                BackgroundTransparency = 0.18, BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 80), Size = UDim2.new(0, 70, 1, -80),
                Visible = false,
        }, root)
        Shell.sidebar = sidebar
        Comp.mk("Frame", {
                Name = "RailDivider", BackgroundColor3 = Comp.T.STROKE,
                BackgroundTransparency = 0.88, BorderSizePixel = 0,
                AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0),
                Size = UDim2.new(0, 1, 1, 0),
        }, sidebar)
        local railHolder = Comp.mk("Frame", {
                Name = "RailItems", BackgroundTransparency = 1,
                Position = UDim2.new(0, 8, 0, 10), Size = UDim2.new(1, -16, 1, -20),
        }, sidebar)
        Comp.mk("UIListLayout", {
                Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder,
                HorizontalAlignment = Enum.HorizontalAlignment.Center,
        }, railHolder)
        for i = 1, #Shell.PAGE_DEFS do
                local def = Shell.PAGE_DEFS[i]
                local dockHandle = Comp.createNavigationButton(navHolder, def, "dock")
                dockHandle.button.LayoutOrder = i
                local railHandle = Comp.createNavigationButton(railHolder, def, "rail")
                railHandle.button.LayoutOrder = i
                Shell.navButtons[def.id] = {dock = dockHandle, rail = railHandle}
        end

        Comp.normalizeCorners(root)
        Shell.applyScale(CONFIG.uiScale)
        Shell.applyInnerScale(CONFIG.contentScale)
        Shell.applyBlur(CONFIG.blurEnabled == true)
        Shell.go("dashboard")
        Shell.checkViewport()
        return root
end

function Comp.accent2()
        return Comp.T.ACCENTS.orange[2]
end

function Shell.applyScale(v)
        if Shell.scale then Shell.scale.Scale = math.clamp(tonumber(v) or 1, 0.75, 1) end
end
function Shell.applyInnerScale(v)
        local scale = math.clamp(tonumber(v) or 1.0, 0.96, 1.0)
        if Shell.innerScale then Shell.innerScale.Scale = scale end
        -- UIScale shrinks descendants around the content center. Expand the page
        -- canvases inversely so scroll surfaces continue to meet the same edges.
        if Shell.PAGE_DEFS then
                for _, def in ipairs(Shell.PAGE_DEFS) do
                        if def.frame then
                                def.frame.AnchorPoint = Vector2.new(0.5, 0.5)
                                def.frame.Position = UDim2.fromScale(0.5, 0.5)
                                def.frame.Size = UDim2.new(1 / scale, 0, 1 / scale, 0)
                        end
                end
        end
end
function Shell.closePopup()
        if Comp.activeDropdown and Comp.activeDropdown.close then
                pcall(Comp.activeDropdown.close)
        end
end
function Shell.clearMiniConnections()
        for i = #Shell.miniConnections, 1, -1 do
                pcall(function() Shell.miniConnections[i]:Disconnect() end)
                table.remove(Shell.miniConnections, i)
        end
end
function Shell.destroyMiniPill()
        Shell.clearMiniConnections()
        if Shell.miniGui then
                pcall(function() Shell.miniGui:Destroy() end)
                Shell.miniGui = nil
        end
        Shell.pill = nil
end
function Shell.createMiniPill()
        if Shell.miniGui and Shell.miniGui.Parent then return end
        Shell.clearMiniConnections()
        local miniGui = Comp.mk("ScreenGui", {
                Name = "ZCT_Mini", IgnoreGuiInset = true, ResetOnSpawn = false,
                ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 1200,
        }, PlayerGui)
        Shell.miniGui = miniGui
        local camera = Workspace.CurrentCamera
        local viewport = camera and camera.ViewportSize or Vector2.new(390, 844)
        local pillWidth, pillHeight = 124, 48
        local savedX = tonumber(CONFIG.miniX) or -1
        local savedY = tonumber(CONFIG.miniY) or -1
        local initialX = savedX >= 0 and savedX or (viewport.X - pillWidth - 18)
        local initialY = savedY >= 0 and savedY or math.floor(viewport.Y * 0.42)
        initialX = math.clamp(initialX, 8, math.max(8, viewport.X - pillWidth - 8))
        initialY = math.clamp(initialY, 8, math.max(8, viewport.Y - pillHeight - 8))
        local pill = Comp.mk("TextButton", {
                Name = "RestoreZENX", AutoButtonColor = false,
                AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromOffset(initialX, initialY),
                Size = UDim2.fromOffset(pillWidth, pillHeight), BackgroundColor3 = Comp.T.SURFACE,
                BackgroundTransparency = 0.06, BorderSizePixel = 0,
                Font = Enum.Font.GothamMedium, Text = "", TextSize = 13,
                TextColor3 = Comp.T.TEXT, Active = true, Selectable = true,
        }, miniGui)
        Shell.pill = pill
        Comp.corner(16, pill)
        Comp.stroke(Comp.T.STROKE, 0.10, 1, pill)
        local accentRail = Comp.mk("Frame", {
                Name = "PillAccent", BackgroundColor3 = Comp.accent(), BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 9), Size = UDim2.fromOffset(3, 30),
        }, pill)
        Comp.corner(2, accentRail)
        if hasUsableLogoImageId(LOGO_IMAGE_ID) then
                Comp.mk("ImageLabel", {
                        Name = "RestoreLogo", BackgroundTransparency = 1,
                        Position = UDim2.new(0, 10, 0.5, -15), Size = UDim2.fromOffset(30, 30),
                        Image = LOGO_IMAGE_ID, ScaleType = Enum.ScaleType.Fit,
                }, pill)
        end
        Comp.mk("TextLabel", {
                Name = "RestoreLabel", BackgroundTransparency = 1,
                Position = UDim2.new(0, 48, 0, 0), Size = UDim2.new(1, -56, 1, 0),
                Font = Enum.Font.GothamMedium, Text = "ZENX",
                TextColor3 = Comp.T.TEXT, TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, pill)
        local startPointer, startPosition, dragInput, moved
        local function addMiniConnection(signal, callback)
                local connection = signal:Connect(callback)
                table.insert(Shell.miniConnections, connection)
                return connection
        end
        addMiniConnection(pill.InputBegan, function(input)
                if input.UserInputType == Enum.UserInputType.Touch
                        or input.UserInputType == Enum.UserInputType.MouseButton1 then
                        startPointer = input.Position
                        startPosition = Vector2.new(pill.Position.X.Offset, pill.Position.Y.Offset)
                        dragInput = input.UserInputType == Enum.UserInputType.Touch and input or nil
                        moved = false
                end
        end)
        addMiniConnection(UserInputService.InputChanged, function(input)
                if not startPointer then return end
                local isPointerMove = input.UserInputType == Enum.UserInputType.MouseMovement
                        or (dragInput ~= nil and input == dragInput)
                if not isPointerMove then return end
                local delta = input.Position - startPointer
                if delta.Magnitude >= 7 then moved = true end
                if moved then
                        local cam = Workspace.CurrentCamera
                        local size = cam and cam.ViewportSize or viewport
                        local x = math.clamp(startPosition.X + delta.X, 8, math.max(8, size.X - pill.AbsoluteSize.X - 8))
                        local y = math.clamp(startPosition.Y + delta.Y, 8, math.max(8, size.Y - pill.AbsoluteSize.Y - 8))
                        pill.Position = UDim2.fromOffset(x, y)
                end
        end)
        addMiniConnection(UserInputService.InputEnded, function(input)
                local ended = input.UserInputType == Enum.UserInputType.MouseButton1
                        or (dragInput ~= nil and input == dragInput)
                if not ended or not startPointer then return end
                local wasDragged = moved == true
                startPointer, startPosition, dragInput, moved = nil, nil, nil, nil
                if wasDragged then
                        CONFIG.miniX = pill.Position.X.Offset
                        CONFIG.miniY = pill.Position.Y.Offset
                        Conf.save()
                else
                        Shell.show()
                end
        end)
end
function Shell.applyCollapsed(_collapsed)
        -- Kept as a compatibility adapter for older saved configurations.
        -- ZENX 2.4 selects a portrait dock or landscape rail automatically.
        Shell.currentCollapsed = false
end
function Shell.applyBlur(on)
        if on then
                if not Shell.blur then
                        local ok = pcall(function()
                                Shell.blur = Instance.new("BlurEffect")
                                Shell.blur.Name = "ZCT_Blur"
                                Shell.blur.Size = 8
                                Shell.blur.Enabled = false
                                Shell.blur.Parent = game:GetService("Lighting")
                        end)
                        if not ok then Shell.blur = nil end
                end
                if Shell.blur then Shell.blur.Enabled = Shell.isOpen() end
        else
                if Shell.blur then Shell.blur.Enabled = false end
        end
end
function Shell.applyNotifPosition()
        if not Shell.notifStack then return end
        local side = CONFIG.notifPosition or "Right"
        local cam = Workspace.CurrentCamera
        local width = cam and math.max(220, math.min(360, cam.ViewportSize.X - 24)) or 300
        Shell.notifStack.Size = UDim2.new(0, width, 0, 0)
        if side == "Left" then
                Shell.notifStack.AnchorPoint = Vector2.new(0, 1)
                Shell.notifStack.Position = UDim2.new(0, 12, 1, -12)
        else
                Shell.notifStack.AnchorPoint = Vector2.new(1, 1)
                Shell.notifStack.Position = UDim2.new(1, -12, 1, -12)
        end
end

function Shell.go(pageId)
        Shell.closePopup()
        if Shell.activePage == pageId then return end
        Shell.activePage = pageId
        for i = 1, #Shell.PAGE_DEFS do
                local def = Shell.PAGE_DEFS[i]
                local active = def.id == pageId
                def.frame.Visible = active
                if active and def.rebuild ~= false then
                        def.build()
                end
                local handles = Shell.navButtons[def.id]
                if handles then
                        if handles.dock then handles.dock.setActive(active) end
                        if handles.rail then handles.rail.setActive(active) end
                end
        end
end

function Shell.refreshHeaderStats()
        if Shell.moneyChip then
                local money = Profile.money()
                Shell.moneyChip.Text = money and Utils.fmtMoney(money) or "UNAVAILABLE"
                Shell.moneyChip.TextColor3 = money and Comp.T.TEXT or Comp.T.WARN
        end
        if Shell.xpChip then
                local xp = Profile.xp()
                local rank = Profile.rank()
                if xp then
                        Shell.xpChip.Text = Utils.fmtNum(xp) .. " XP"
                elseif rank then
                        Shell.xpChip.Text = "RANK " .. tostring(rank)
                else
                        Shell.xpChip.Text = "UNAVAILABLE"
                end
        end
        if Shell.footerLive then
                Shell.footerLive.Text = Profile.isConnected() and "Connected" or "Connecting"
                Shell.footerLive.TextColor3 = Profile.isConnected() and Comp.T.GOOD or Comp.T.WARN
        end
end

function Shell.show()
        if not Shell.root then return end
        Shell.destroyMiniPill()
        Shell.root.Visible = true
        Shell.open = true
        Shell.applyBlur(CONFIG.blurEnabled == true)
        if Shell.activePage and Shell.navButtons[Shell.activePage] then
                local handles = Shell.navButtons[Shell.activePage]
                if handles.dock then handles.dock.setActive(true) end
                if handles.rail then handles.rail.setActive(true) end
        end
        Shell.refreshHeaderStats()
        Main.refreshData(true)
end
function Shell.close()
        if not Shell.root then return end
        Shell.closePopup()
        Shell.root.Visible = false
        Shell.open = false
        Shell.applyBlur(false)
        Shell.destroyMiniPill()
end
function Shell.minimize()
        -- The floating restore pill was removed per the UI specification.
        -- Keep this compatibility entry point so the existing header control
        -- and any older callers continue to work without creating UI debris.
        Shell.close()
end
function Shell.toggle()
        if Shell.isOpen() then Shell.close() else Shell.show() end
end

function Shell.checkViewport()
        local cam = Workspace.CurrentCamera
        if not cam or not Shell.root or not Shell.root.Parent then return end
        local viewport = cam.ViewportSize
        local width = math.min(620, math.max(280, viewport.X - 32))
        local height, centerY = getSafeShellBounds(viewport)
        Shell.root.Size = UDim2.fromOffset(width, height)
        Shell.root.Position = UDim2.new(0.5, 0, 0, centerY)
        local compactHeader = width < 460
        local veryCompactHeader = width < 360
        local headerStats = Shell.header and Shell.header:FindFirstChild("HeaderStats")
        if headerStats then
                local statsWidth = veryCompactHeader and 108 or (compactHeader and 144 or 176)
                local rightReserve = veryCompactHeader and 48 or 52
                headerStats.Size = UDim2.new(0, statsWidth, 0, 48)
                headerStats.Position = UDim2.new(1, -rightReserve, 0.5, 0)
                local cashBlock = headerStats:FindFirstChild("CashStat")
                local xpBlock = headerStats:FindFirstChild("XPStat")
                local cashWidth = veryCompactHeader and 52 or (compactHeader and 68 or 84)
                local xpWidth = veryCompactHeader and 52 or (compactHeader and 68 or 84)
                if cashBlock then cashBlock.Size = UDim2.new(0, cashWidth, 1, 0) end
                if xpBlock then
                        xpBlock.Position = UDim2.new(0, cashWidth + 4, 0, 0)
                        xpBlock.Size = UDim2.new(0, xpWidth, 1, 0)
                end
        end
        if Shell.minimizeButton then
                Shell.minimizeButton.AnchorPoint = Vector2.new(1, 0.5)
                Shell.minimizeButton.Position = UDim2.new(1, -12, 0.5, 0)
                Shell.minimizeButton.Size = UDim2.fromOffset(32, 32)
        end
        if Shell.header then
                local brand = Shell.header:FindFirstChild("Brand")
                local status = Shell.header:FindFirstChild("ProfileStatus")
                local logo = Shell.header:FindFirstChild("BrandLogo")
                if brand then
                        brand.Position = UDim2.new(0, 64, 0, 15)
                        brand.Size = UDim2.new(0, 96, 0, 24)
                        brand.TextSize = 18
                end
                if logo then
                        local markSize = veryCompactHeader and 36 or 44
                        logo.Size = UDim2.fromOffset(markSize, markSize)
                        logo.Position = UDim2.new(0, 12, 0.5, -markSize / 2)
                end
                if status then
                        local statsStart = width - ((veryCompactHeader and 48 or 52) + (veryCompactHeader and 108 or (compactHeader and 144 or 176)))
                        status.Position = UDim2.new(0, 64, 0, 42)
                        status.Size = UDim2.new(0, math.max(48, statsStart - 72), 0, 18)
                        status.TextSize = 11
                end
        end

        Shell.closePopup()
        local useRail = viewport.X > viewport.Y
        Shell.layoutMode = useRail and "rail" or "dock"
        if Shell.navDock then Shell.navDock.Visible = not useRail end
        if Shell.sidebar then Shell.sidebar.Visible = useRail end
        if Shell.content then
                if useRail then
                        Shell.content.Position = UDim2.new(0, 70, 0, 80)
                        Shell.content.Size = UDim2.new(1, -70, 1, -80)
                else
                        Shell.content.Position = UDim2.new(0, 0, 0, 80)
                        Shell.content.Size = UDim2.new(1, 0, 1, -160)
                end
        end
        if Shell.navGrid and #Shell.PAGE_DEFS > 0 then
                Shell.navGrid.CellSize = UDim2.new(1 / #Shell.PAGE_DEFS, -2, 0, 50)
        end
        Shell.currentCollapsed = false
end

--]] FORMAT HELPERS --------------------------------------------------------------
function Utils.fmtMoney(n)
        if type(n) ~= "number" then return "UNAVAILABLE" end
        local neg = n < 0
        n = math.floor(math.abs(n) + 0.5)
        local s = tostring(n)
        local out = s:reverse():gsub("(%d%d%d)", "%1,")
        out = out:reverse()
        if out:sub(1, 1) == "," then out = out:sub(2) end
        return (neg and "-$" or "$") .. out
end
function Utils.fmtNum(n)
        if type(n) ~= "number" then return "UNAVAILABLE" end
        local s = tostring(math.floor(n + 0.5))
        local out = s:reverse():gsub("(%d%d%d)", "%1,")
        out = out:reverse()
        if out:sub(1, 1) == "," then out = out:sub(2) end
        return out
end
function Utils.fmtPlaytime(seconds)
        if type(seconds) ~= "number" then return "UNAVAILABLE" end
        local h = math.floor(seconds / 3600)
        local m = math.floor((seconds % 3600) / 60)
        if h > 0 then return h .. "h " .. m .. "m" end
        return m .. "m"
end
function Utils.fmtDist(d)
        if type(d) ~= "number" then return "?" end
        if d >= 1000 then return string.format("%.1fk", d / 1000) end
        return tostring(math.floor(d))
end
function Utils.unavailable(note)
        return "UNAVAILABLE", note or "Requires server-side data"
end

--]] PAGE 1 · DASHBOARD ----------------------------------------------------------
function Pages.buildDashboard()
        local scroll = Shell.PAGE_DEFS[1].scroll
        for _, c in ipairs(scroll:GetChildren()) do
                if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then c:Destroy() end
        end
        local order = 0
        local function nextOrder()
                order = order + 1
                return order
        end

        Comp.createSectionHeader(scroll, "Player profile", "Live profile data from the game", nextOrder())

        -- ===== Net worth hero =====
        local hero = Comp.createCard(scroll, 148, nextOrder())
        hero.Name = "NetWorthHero"
        hero.BackgroundTransparency = 0.08
        local heroIcon = Comp.mk("Frame", {
                BackgroundColor3 = Comp.T.CARD_H, BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(0, 50, 0, 50),
        }, hero)
        Comp.corner(12, heroIcon)
        Comp.stroke(Comp.T.STROKE, 0.10, 1, heroIcon)
        Comp.mk("TextLabel", {
                BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, 0),
                Font = Enum.Font.GothamMedium, Text = "$", TextColor3 = Comp.T.MUTED, TextSize = 22,
        }, heroIcon)
        Comp.mk("TextLabel", {
                Name = "NWLabel",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 62, 0, -3),
                Size = UDim2.new(1, -74, 0, 13),
                Font = Enum.Font.Gotham, Text = "Total net worth",
                TextColor3 = Comp.T.MUTED, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
        }, hero)
        local nwValue = Comp.mk("TextLabel", {
                Name = "NWValue",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 62, 0, 9),
                Size = UDim2.new(1, -74, 0, 34),
                Font = Enum.Font.GothamMedium, Text = "UNAVAILABLE",
                TextColor3 = Comp.T.TEXT, TextSize = 28, TextXAlignment = Enum.TextXAlignment.Left,
        }, hero)
        local nwSub = Comp.mk("TextLabel", {
                Name = "NWSub",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 62, 0, 48),
                Size = UDim2.new(1, -150, 0, 14),
                Font = Enum.Font.Gotham, Text = "",
                TextColor3 = Comp.T.FAINT, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, hero)
        local compositionTrack = Comp.mk("Frame", {
                Name = "NWComposition", BackgroundColor3 = Comp.T.CARD_H,
                BackgroundTransparency = 0.15, BorderSizePixel = 0,
                Position = UDim2.new(0, 62, 0, 78), Size = UDim2.new(1, -184, 0, 6),
                ClipsDescendants = true,
        }, hero)
        Comp.corner(3, compositionTrack)
        local compositionLegend = Comp.mk("Frame", {
                Name = "NWLegend", BackgroundTransparency = 1,
                Position = UDim2.new(0, 62, 0, 94),
                Size = UDim2.new(1, -74, 0, 32),
        }, hero)
        local legendLayout = Comp.mk("UIGridLayout", {
                CellSize = UDim2.new(0.5, -4, 0, 16),
                CellPadding = UDim2.new(0, 8, 0, 0),
                FillDirectionMaxCells = 2,
                SortOrder = Enum.SortOrder.LayoutOrder,
        }, compositionLegend)
        local delta = Comp.mk("TextLabel", {
                Name = "NWDelta",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, -6, 0, 12),
                Size = UDim2.new(0, 110, 0, 22),
                Font = Enum.Font.GothamMedium, Text = "", TextColor3 = Comp.T.GOOD,
                TextSize = 13, TextXAlignment = Enum.TextXAlignment.Right,
        }, hero)
        local breakdownBtn = Comp.mk("TextButton", {
                AutoButtonColor = false, BackgroundColor3 = Comp.T.CARD_H, BorderSizePixel = 0,
                AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 44),
                Size = UDim2.new(0, 110, 0, 28),
                Font = Enum.Font.GothamMedium, Text = "Breakdown", TextColor3 = Comp.T.TEXT, TextSize = 11,
        }, hero)
        Comp.corner(8, breakdownBtn)
        Comp.hoverable(breakdownBtn, Comp.T.CARD_H, Comp.T.CARD)
        breakdownBtn.MouseButton1Click:Connect(function()
                local nw = Profile.netWorth()
                if not nw then
                        Comp.createModal(Shell.content, {title = "Net Worth", rows = {
                                {label = "Status", value = "UNAVAILABLE", color = Comp.T.WARN},
                        }})
                        return
                end
                local rows = {}
                for i = 1, #nw.sources do
                        local pct = nw.total > 0 and string.format("%.0f%%", nw.sources[i].value / nw.total * 100) or "-"
                        table.insert(rows, {label = nw.sources[i].name,
                                value = Utils.fmtMoney(nw.sources[i].value) .. "  (" .. pct .. " of net worth)",
                                color = Comp.T.TEXT})
                end
                table.insert(rows, {label = "TOTAL", value = Utils.fmtMoney(nw.total), color = Comp.T.GOOD})
                Comp.createModal(Shell.content, {title = "Asset Breakdown (game's own Networth module)", rows = rows})
        end)

        -- ===== 2x2 account overview =====
        local grid = Comp.mk("Frame", {
                Name = "StatGrid", BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 190), LayoutOrder = nextOrder(),
        }, scroll)
        local gl = Comp.mk("UIGridLayout", {
                CellSize = UDim2.new(0.5, -5, 0, 88),
                CellPadding = UDim2.new(0, 10, 0, 10),
                SortOrder = Enum.SortOrder.LayoutOrder,
        }, grid)
        gl.Parent = grid

        local moneyCard = Comp.createStatCard(grid, "Cash", "...", "current profile balance", "$", 1)
        local carsCard = Comp.createStatCard(grid, "Cars Owned", "...", "tap to browse your garage", "C", 2)
        local garagesCard = Comp.createStatCard(grid, "Garages", "...", "owned garage locations", "G", 3)
        local playtimeCard = Comp.createStatCard(grid, "Playtime", "...", "total time in Junk Mechanics", "T", 4)

        moneyCard.setClick(function()
                local m = Profile.money()
                Comp.createModal(Shell.content, {title = "Money Information", rows = {
                        {label = "Current balance", value = m and Utils.fmtMoney(m) or "UNAVAILABLE"},
                        {label = "Source", value = "profile replica (server-authoritative)", color = Comp.T.GOOD},
                }})
        end)
        local function renderNetWorthComposition(nw)
                for _, child in ipairs(compositionTrack:GetChildren()) do child:Destroy() end
                for _, child in ipairs(compositionLegend:GetChildren()) do
                        if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then child:Destroy() end
                end
                if not nw or type(nw.sources) ~= "table" or (tonumber(nw.total) or 0) <= 0 then
                        return
                end
                local palette = {
                        Cash = Comp.T.GOOD,
                        ["Trade Tokens"] = Comp.T.WARN,
                        Vehicles = Color3.fromRGB(145, 165, 190),
                        Garages = Color3.fromRGB(112, 119, 132),
                }
                local offset = 0
                for index, source in ipairs(nw.sources) do
                        local value = math.max(0, tonumber(source.value) or 0)
                        local ratio = value / nw.total
                        local color = palette[source.name] or Comp.T.MUTED
                        if ratio > 0 then
                                local segment = Comp.mk("Frame", {
                                        Name = "AssetSegment", BackgroundColor3 = color,
                                        BorderSizePixel = 0, Position = UDim2.new(offset, 0, 0, 0),
                                        Size = UDim2.new(ratio, 0, 1, 0),
                                }, compositionTrack)
                                if ratio > 0.04 then Comp.corner(3, segment) end
                                offset = offset + ratio
                                local item = Comp.mk("Frame", {
                                        Name = "LegendItem", BackgroundTransparency = 1,
                                        Size = UDim2.new(0.5, -4, 0, 16), LayoutOrder = index,
                                }, compositionLegend)
                                Comp.mk("Frame", {
                                        Name = "Swatch", BackgroundColor3 = color, BorderSizePixel = 0,
                                        Position = UDim2.new(0, 0, 0.5, -4),
                                        Size = UDim2.fromOffset(8, 8),
                                }, item)
                                Comp.corner(4, item.Swatch)
                                Comp.mk("TextLabel", {
                                        Name = "LegendLabel", BackgroundTransparency = 1,
                                        Position = UDim2.new(0, 12, 0, 0),
                                        Size = UDim2.new(1, -12, 1, 0),
                                        Font = Enum.Font.Gotham,
                                        Text = tostring(source.name),
                                        TextColor3 = Comp.T.MUTED,
                                        TextSize = 10,
                                        TextXAlignment = Enum.TextXAlignment.Left,
                                        TextTruncate = Enum.TextTruncate.AtEnd,
                                }, item)
                        end
                end
        end

        carsCard.setClick(function()
                local owned = Profile.ownedVehicles()
                local rows = {}
                if owned == nil then
                        table.insert(rows, {label = "Owned vehicles", value = "UNAVAILABLE", color = Comp.T.WARN})
                        table.insert(rows, {label = "Source", value = "PlayerProfile.Garage.Vehicles"})
                else
                        table.insert(rows, {label = "Owned vehicles", value = tostring(#owned), color = Comp.T.GOOD})
                        for i = 1, math.min(owned and #owned or 0, 12) do
                                local item = owned[i]
                                table.insert(rows, {label = item.entry.name, value = "T" .. tostring(item.entry.tier) .. " · " .. Utils.fmtMoney(item.value)})
                        end
                end
                Comp.createModal(Shell.content, {title = "My Vehicles", rows = rows,
                        buttons = {{label = "OPEN STOCK", primary = true, callback = function() Shell.go("teleport") end}}})
        end)
        local function showGarageInfo()
                local owned = Profile.ownedGarages()
                local rows = {}
                if owned == nil then
                        table.insert(rows, {label = "Garages owned", value = "UNAVAILABLE", color = Comp.T.WARN})
                else
                        table.insert(rows, {label = "Owned garages", value = tostring(#owned)})
                        for i = 1, math.min(#owned, 8) do
                                table.insert(rows, {label = "  · " .. owned[i], value = "owned"})
                        end
                end
                local cur = Profile.currentGarage()
                if cur then table.insert(rows, {label = "Current garage", value = cur}) end
                local slots = Profile.extraGarageSlots()
                table.insert(rows, {label = "Purchased garage slots", value = slots and tostring(slots) or "UNAVAILABLE"})
                Comp.createModal(Shell.content, {title = "Garage Information", rows = rows})
        end
        garagesCard.setClick(showGarageInfo)
        playtimeCard.setClick(function()
                local value = Profile.playTime()
                Comp.createModal(Shell.content, {title = "Playtime", rows = {
                        {label = "Total playtime", value = value ~= nil and Utils.fmtPlaytime(value) or "UNAVAILABLE",
                                color = value ~= nil and Comp.T.TEXT or Comp.T.WARN},
                        {label = "Data source", value = "PlayerProfile.Stats.PlayTime"},
                }})
        end)

        -- ===== Featured cars =====
        Comp.createSectionHeader(scroll, "Your vehicles", "Up to six highest-tier cars in your garage", nextOrder())
        local featGrid = Comp.mk("Frame", {
                Name = "Featured", BackgroundTransparency = 1, BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
                LayoutOrder = nextOrder(), ClipsDescendants = false,
        }, scroll)
        local fgl = Comp.mk("UIGridLayout", {
                CellSize = UDim2.new(1 / 3, -8, 0, 154),
                CellPadding = UDim2.fromOffset(8, 10),
                SortOrder = Enum.SortOrder.LayoutOrder,
                HorizontalAlignment = Enum.HorizontalAlignment.Center,
                VerticalAlignment = Enum.VerticalAlignment.Top,
        }, featGrid)
        Pages.renderFeatured(featGrid)

        -- ===== Compact player stats: one glass surface, no individual stat cards =====
        Comp.createSectionHeader(scroll, "Player stats", "Profile and world activity", nextOrder())
        local quickStats = Comp.mk("Frame", {
                Name = "QuickStats", BackgroundColor3 = Comp.T.CARD,
                BackgroundTransparency = 0.30, BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
                LayoutOrder = nextOrder(),
        }, scroll)
        Comp.corner(Comp.R.CARD, quickStats)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, quickStats)
        Comp.padding(12, quickStats)
        local quickStatsLayout = Comp.mk("UIListLayout", {
                Padding = UDim.new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder,
        }, quickStats)
        quickStatsLayout.Parent = quickStats

        local function quickStatRow(label, index, total)
                local row = Comp.mk("Frame", {
                        Name = "StatRow_" .. tostring(index),
                        BackgroundTransparency = 1,
                        BorderSizePixel = 0,
                        Size = UDim2.new(1, 0, 0, 36),
                        LayoutOrder = index,
                }, quickStats)
                Comp.mk("TextLabel", {
                        Name = "Label", BackgroundTransparency = 1,
                        Position = UDim2.new(0, 2, 0, 0),
                        Size = UDim2.new(0.58, -4, 1, 0),
                        Font = Enum.Font.GothamMedium, Text = label,
                        TextColor3 = Comp.T.MUTED, TextSize = 12,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                }, row)
                local value = Comp.mk("TextLabel", {
                        Name = "Value", BackgroundTransparency = 1,
                        AnchorPoint = Vector2.new(1, 0),
                        Position = UDim2.new(1, -2, 0, 0),
                        Size = UDim2.new(0.42, -4, 1, 0),
                        Font = Enum.Font.GothamMedium, Text = "-",
                        TextColor3 = Comp.T.TEXT, TextSize = 14,
                        TextXAlignment = Enum.TextXAlignment.Right,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                }, row)
                if index < total then
                        Comp.mk("Frame", {
                                Name = "Divider", BackgroundColor3 = Comp.T.STROKE,
                                BackgroundTransparency = 0.88, BorderSizePixel = 0,
                                Position = UDim2.new(0, 2, 1, -1),
                                Size = UDim2.new(1, -4, 0, 1),
                        }, row)
                end
                return value
        end

        local vSold = quickStatRow("Cars sold (lifetime)", 1, 15)
        local vStuds = quickStatRow("Studs driven (lifetime)", 2, 15)
        local vInWorld = quickStatRow("Junk vehicles in world", 3, 15)
        local vGarage = quickStatRow("Garages owned", 4, 15)
        local vPlaytime = quickStatRow("Total playtime", 5, 15)
        local vDriveTime = quickStatRow("Time spent driving", 6, 15)
        local vTrades = quickStatRow("Trades completed", 7, 15)
        local vCarsTraded = quickStatRow("Cars traded", 8, 15)
        local vRaceWins = quickStatRow("Race wins", 9, 15)
        local vDragWins = quickStatRow("Drag race wins", 10, 15)
        local vDragRaces = quickStatRow("Drag races entered", 11, 15)
        local vTradeTokens = quickStatRow("Trade tokens", 12, 15)
        local vGarageCapacity = quickStatRow("Garage capacity", 13, 15)
        local vInventoryParts = quickStatRow("Car parts owned", 14, 15)
        local vRank = quickStatRow("Player rank", 15, 15)

        local garageInfoButton = Comp.mk("TextButton", {
                Name = "GarageDetails", AutoButtonColor = false,
                BackgroundTransparency = 1, BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 34), Text = "View garage details",
                Font = Enum.Font.GothamMedium, TextColor3 = Comp.T.MUTED, TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                LayoutOrder = 16,
        }, quickStats)
        garageInfoButton.MouseButton1Click:Connect(showGarageInfo)

        -- ===== refresh callback (reused by the 2s data loop) =====
        Pages.refreshDashboard = function()
                local money = Profile.money()
                moneyCard.setValue(money and Utils.fmtMoney(money) or "UNAVAILABLE",
                        money and Comp.T.GOOD or Comp.T.WARN)

                local nw = Profile.netWorth()
                if nw then
                        nwValue.Text = Utils.fmtMoney(nw.total)
                        local parts = {}
                        for i = 1, #nw.sources do
                                if nw.sources[i].value > 0 then
                                        table.insert(parts, nw.sources[i].name .. " " .. Utils.fmtMoney(nw.sources[i].value))
                                end
                        end
                        nwSub.Text = table.concat(parts, "  ·  ")
                        renderNetWorthComposition(nw)
                        -- session delta (only if we have a session baseline = honest history)
                        if Main.nwBaseline == nil and nw.total > 0 then Main.nwBaseline = nw.total end
                        if Main.nwBaseline and Main.nwBaseline > 0 then
                                local d = (nw.total - Main.nwBaseline) / Main.nwBaseline * 100
                                if math.abs(d) >= 0.01 then
                                        delta.Text = string.format("%s%.2f%%", d > 0 and "+" or "", d)
                                        delta.TextColor3 = d >= 0 and Comp.T.GOOD or Comp.T.BAD
                                else
                                        delta.Text = "SESSION 0.00%"
                                        delta.TextColor3 = Comp.T.FAINT
                                end
                        else
                                delta.Text = ""
                        end
                else
                        nwValue.Text = "UNAVAILABLE"
                        nwSub.Text = "profile replica not received yet"
                        delta.Text = ""
                        renderNetWorthComposition(nil)
                end

                local owned = Profile.ownedVehicles()
                carsCard.setValue(owned and tostring(#owned) or "UNAVAILABLE",
                        owned and Comp.T.TEXT or Comp.T.WARN)
                local garages = Profile.ownedGarages()
                vGarage.Text = garages and Utils.fmtNum(#garages) or "UNAVAILABLE"
                garagesCard.setValue(garages and Utils.fmtNum(#garages) or "UNAVAILABLE",
                        garages and Comp.T.TEXT or Comp.T.WARN)
                local pt = Profile.playTime()
                vPlaytime.Text = pt ~= nil and Utils.fmtPlaytime(pt) or "UNAVAILABLE"
                playtimeCard.setValue(pt ~= nil and Utils.fmtPlaytime(pt) or "UNAVAILABLE",
                        pt ~= nil and Comp.T.TEXT or Comp.T.WARN)

                local sold = Profile.carsSold()
                vSold.Text = sold ~= nil and Utils.fmtNum(sold) or "UNAVAILABLE"
                local studs = Profile.studsDriven()
                vStuds.Text = studs ~= nil and Utils.fmtNum(studs) .. " studs" or "UNAVAILABLE"
                local inWorld = 0
                for _ in pairs(LiveV.tracked) do inWorld = inWorld + 1 end
                vInWorld.Text = tostring(inWorld) .. " junk vehicles"
                local driveSeconds = Profile.driveSeconds()
                vDriveTime.Text = driveSeconds ~= nil and Utils.fmtPlaytime(driveSeconds) or "UNAVAILABLE"
                local trades = Profile.tradesCompleted()
                vTrades.Text = trades ~= nil and Utils.fmtNum(trades) or "UNAVAILABLE"
                local carsTraded = Profile.carsTraded()
                vCarsTraded.Text = carsTraded ~= nil and Utils.fmtNum(carsTraded) or "UNAVAILABLE"
                local raceWins = Profile.raceWins()
                vRaceWins.Text = raceWins ~= nil and Utils.fmtNum(raceWins) or "UNAVAILABLE"
                local dragWins = Profile.dragRaceWins()
                vDragWins.Text = dragWins ~= nil and Utils.fmtNum(dragWins) or "UNAVAILABLE"
                local dragRaces = Profile.dragRaceCount()
                vDragRaces.Text = dragRaces ~= nil and Utils.fmtNum(dragRaces) or "UNAVAILABLE"
                local tradeTokens = Profile.tradeTokens()
                vTradeTokens.Text = tradeTokens ~= nil and Utils.fmtNum(tradeTokens) or "UNAVAILABLE"
                local capacity = Profile.garageCapacity()
                if capacity then
                        vGarageCapacity.Text = Utils.fmtNum(capacity.Used or 0) .. " / "
                                .. Utils.fmtNum(capacity.Limit or 0) .. "  ·  "
                                .. Utils.fmtNum(capacity.Free or 0) .. " free"
                else
                        vGarageCapacity.Text = "UNAVAILABLE"
                end
                local parts = Profile.inventoryPartsCount()
                vInventoryParts.Text = parts ~= nil and Utils.fmtNum(parts) or "UNAVAILABLE"
                local rank = Profile.rank()
                vRank.Text = rank ~= nil and Utils.fmtNum(rank) or "UNAVAILABLE"

                Shell.refreshHeaderStats()
                if Pages.refreshSourceStatuses then Pages.refreshSourceStatuses() end
        end
        Pages.refreshDashboard()
end

function Comp.createFeaturedVehicleCard(parent, item, order)
        local entry = item.entry
        local card = Comp.mk("Frame", {
                Name = "FeaturedVehicle_" .. tostring(order),
                BackgroundColor3 = Comp.T.CARD, BackgroundTransparency = 0.08,
                BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 154),
                LayoutOrder = order or 0, ClipsDescendants = false, -- preserve the complete outer stroke
        }, parent)
        Comp.corner(Comp.R.CARD, card)
        Comp.stroke(Comp.T.STROKE, 0.09, 1, card)
        local image = Comp.mk("ImageLabel", {
                Name = "VehicleImage", BackgroundColor3 = Comp.T.SHOWCASE,
                BackgroundTransparency = 0.05, BorderSizePixel = 0,
                Position = UDim2.fromOffset(7, 7), Size = UDim2.new(1, -14, 0, 82),
                Image = entry.image and (tostring(entry.image):find("rbxassetid://", 1, true)
                        and tostring(entry.image) or ("rbxassetid://" .. tostring(entry.image))) or "",
                ImageColor3 = Color3.new(1, 1, 1), ScaleType = Enum.ScaleType.Fit,
        }, card)
        Comp.corner(Comp.R.CONTROL, image)
        local tier = Comp.mk("TextLabel", {
                Name = "Tier", BackgroundColor3 = Cat.TIER_COLOR[entry.tier] or Comp.T.MUTED,
                BorderSizePixel = 0, Position = UDim2.fromOffset(13, 13),
                Size = UDim2.fromOffset(34, 20), Font = Enum.Font.GothamBold,
                Text = "T" .. tostring(entry.tier or "?"), TextColor3 = Comp.T.BG, TextSize = 11,
        }, card)
        Comp.corner(Comp.R.SMALL, tier)
        Comp.mk("TextLabel", {
                Name = "VehicleName", BackgroundTransparency = 1,
                Position = UDim2.new(0, 9, 0, 96), Size = UDim2.new(1, -18, 0, 19),
                Font = Enum.Font.GothamMedium, Text = entry.name,
                TextColor3 = Comp.T.TEXT, TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        Comp.mk("TextLabel", {
                Name = "VehicleMeta", BackgroundTransparency = 1,
                Position = UDim2.new(0, 9, 0, 120), Size = UDim2.new(1, -18, 0, 17),
                Font = Enum.Font.Gotham, Text = Utils.fmtMoney(tonumber(item.value) or Cat.price(entry)),
                TextColor3 = Comp.T.GOOD, TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        return card
end

function Pages.renderFeatured(grid)
        for _, child in ipairs(grid:GetChildren()) do
                if not child:IsA("UIGridLayout") and not child:IsA("UIListLayout") then
                        child:Destroy()
                end
        end
        local owned = Profile.ownedVehicles()
        local picks = {}
        if owned then
                table.sort(owned, function(a, b)
                        local tierA = tonumber(a.entry and a.entry.tier) or 0
                        local tierB = tonumber(b.entry and b.entry.tier) or 0
                        if tierA ~= tierB then return tierA > tierB end
                        local valueA = tonumber(a.value) or 0
                        local valueB = tonumber(b.value) or 0
                        if valueA ~= valueB then return valueA > valueB end
                        return tostring(a.entry and a.entry.name or "") < tostring(b.entry and b.entry.name or "")
                end)
                for i = 1, math.min(6, #owned) do
                        local item = owned[i]
                        table.insert(picks, {
                                entry = item.entry,
                                value = tonumber(item.value) or Cat.price(item.entry),
                                tag = (item.source == "Listed" and "LISTED · " or "YOUR CAR · ") .. "T" .. tostring(item.entry.tier)
                                        .. " · " .. Utils.fmtMoney(tonumber(item.value) or Cat.price(item.entry)),
                        })
                end
        end
        if #picks > 0 then
                for i, pick in ipairs(picks) do
                        Comp.createFeaturedVehicleCard(grid, pick, i)
                end
                return
        end

        local empty = Comp.mk("Frame", {
                Name = "FeaturedEmpty", BackgroundColor3 = Comp.T.CARD,
                BackgroundTransparency = 0.16, BorderSizePixel = 0,
                Size = UDim2.fromOffset(242, 142), LayoutOrder = 1,
        }, grid)
        Comp.corner(16, empty)
        Comp.stroke(Comp.T.STROKE, 0.12, 1, empty)
        Comp.mk("TextLabel", {
                BackgroundTransparency = 1, Position = UDim2.new(0, 12, 0, 24),
                Size = UDim2.new(1, -24, 0, 24), Font = Enum.Font.GothamMedium,
                Text = owned == nil and "Player garage data is not connected yet" or "No owned vehicles found",
                TextColor3 = Comp.T.TEXT, TextSize = 14,
                TextXAlignment = Enum.TextXAlignment.Center,
        }, empty)
        Comp.mk("TextLabel", {
                BackgroundTransparency = 1, Position = UDim2.new(0, 12, 0, 54),
                Size = UDim2.new(1, -24, 0, 44), Font = Enum.Font.Gotham,
                Text = owned == nil and "Waiting for the PlayerProfile replica / Garage.Vehicles data." or "Cars you own will appear here, highest tier first.",
                TextColor3 = Comp.T.MUTED, TextSize = 11,
                TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center,
        }, empty)
end

--]] VEHICLE CARD (grid cell used by Dashboard featured + Teleport grid) ----------
function Comp.createVehicleCard(parent, vehicle, order, callbackOrTag)
        local entry = vehicle
        local tag = type(callbackOrTag) == "string" and callbackOrTag or nil
        local card = Comp.mk("Frame", {
                Name = "Vehicle_" .. tostring(order),
                BackgroundColor3 = Comp.T.CARD,
                BackgroundTransparency = 0.08,
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 236),
                LayoutOrder = order or 0,
                ClipsDescendants = false,
        }, parent)
        Comp.corner(Comp.R.CARD, card)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, card)
        Comp.hoverable(card, Comp.T.CARD, Comp.T.CARD_H)

        local tierColor = Cat.TIER_COLOR[entry.tier] or Comp.T.MUTED
        -- showcase panel: brighter backdrop + brightened render so the car
        -- image pops instead of sinking into the dark card background
        local img = Comp.mk("ImageLabel", {
                Name = "Image",
                BackgroundColor3 = Comp.T.SHOWCASE,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 8, 0, 8),
                Size = UDim2.new(1, -16, 0, 124),
                Image = entry.image and (tostring(entry.image):find("rbxassetid://", 1, true) and tostring(entry.image) or ("rbxassetid://" .. tostring(entry.image))) or "",
                ImageColor3 = Color3.new(1, 1, 1),
                ScaleType = Enum.ScaleType.Fit,
        }, card)
        Comp.corner(8, img)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, img)
        -- studio vignette: bright at the top, dimmed floor at the bottom
        local tierChip = Comp.mk("TextLabel", {
                Name = "TierChip",
                BackgroundColor3 = tierColor,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 16, 0, 16),
                Size = UDim2.new(0, 44, 0, 22),
                Font = Enum.Font.GothamMedium, Text = "T" .. tostring(entry.tier or "?"),
                TextColor3 = Comp.T.BG, TextSize = 12,
        }, card)
        Comp.corner(6, tierChip)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, tierChip)

        Comp.mk("TextLabel", {
                Name = "Name",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 8, 0, 140),
                Size = UDim2.new(1, -16, 0, 17),
                Font = Enum.Font.GothamMedium,
                Text = entry.name,
                TextColor3 = Comp.T.TEXT, TextSize = 14,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        Comp.mk("TextLabel", {
                Name = "Price",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 8, 0, 160),
                Size = UDim2.new(0.5, 0, 0, 14),
                Font = Enum.Font.GothamMedium,
                Text = Utils.fmtMoney(Cat.price(entry)),
                TextColor3 = Comp.T.GOOD, TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, card)
        Comp.mk("TextLabel", {
                Name = "Engine",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, -8, 0, 160),
                Size = UDim2.new(0.4, 0, 0, 14),
                Font = Enum.Font.Gotham,
                Text = entry.engine or "",
                TextColor3 = Comp.T.MUTED, TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Right,
        }, card)
        local statusLabel = Comp.mk("TextLabel", {
                Name = "Status",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 8, 0, 178),
                Size = UDim2.new(1, -16, 0, 13),
                Font = Enum.Font.GothamMedium,
                Text = "checking...",
                TextColor3 = Comp.T.MUTED, TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        local tagLabel = Comp.mk("TextLabel", {
                Name = "Tag",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 8, 0, 194),
                Size = UDim2.new(1, -16, 0, 11),
                Font = Enum.Font.Gotham,
                Text = tag or "",
                TextColor3 = Comp.T.MUTED, TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)

        local tpBtn = Comp.mk("TextButton", {
                Name = "TeleportBtn",
                AutoButtonColor = false,
                BackgroundColor3 = Comp.accent(),
                BorderSizePixel = 0,
                Position = UDim2.new(0, 8, 1, -36),
                Size = UDim2.new(1, -16, 0, 28),
                Font = Enum.Font.GothamMedium,
                Text = "Teleport",
                TextColor3 = Comp.T.BG, TextSize = 12,
        }, card)
        Comp.corner(Comp.R.CONTROL, tpBtn)
        Comp.hoverable(tpBtn, Comp.accent(), Comp.accent2())
        tpBtn.MouseButton1Click:Connect(function()
                if type(callbackOrTag) == "function" then
                        pcall(callbackOrTag, entry)
                else
                        LiveV.teleportTo(entry)
                end
        end)

        local handle = {
                card = card, entry = entry, status = statusLabel, button = tpBtn, tag = tagLabel,
        }
        return handle
end

--]] PAGE 2 · TELEPORT ------------------------------------------------------------
Pages.vehicleCards = {}
Pages.teleportFilter = {query = "", tier = "all", location = "all", sort = "tier"}

function Pages.buildTeleport()
        local scroll = Shell.PAGE_DEFS[2].scroll
        if not Pages._teleportScrollHook then
                Pages._teleportScrollHook = true
                bindShell(scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
                        Shell.closePopup()
                end))
        end
        for _, c in ipairs(scroll:GetChildren()) do
                if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then c:Destroy() end
        end
        Pages.vehicleCards = {}
        Pages.lastLiveSig = nil

        Comp.createSectionHeader(scroll, "Vehicle Discovery & Teleport",
                "Browse live junkyard stock or the full vehicle catalog", 1)

        local filterCard = Comp.createCard(scroll, 210, 2)
        filterCard.Name = "StockFilters"

        local searchBox = Comp.mk("TextBox", {
                Name = "Search",
                BackgroundTransparency = 0, BackgroundColor3 = Comp.T.CARD_H,
                Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(1, 0, 0, 36),
                PlaceholderText = "Search by vehicle name, ID or engine",
                Text = Pages.teleportFilter.query,
                Font = Enum.Font.Gotham, TextColor3 = Comp.T.TEXT, PlaceholderColor3 = Comp.T.FAINT,
                TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false,
        }, filterCard)
        Comp.corner(11, searchBox)
        Comp.stroke(Comp.T.STROKE, 0.20, 1, searchBox)
        Comp.mk("UIPadding", {
                PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 8),
        }, searchBox)

        local searchToken = 0
        searchBox:GetPropertyChangedSignal("Text"):Connect(function()
                searchToken = searchToken + 1
                local token, text = searchToken, searchBox.Text
                schedule(0.25, function()
                        if searchToken == token and Pages.teleportFilter.query ~= text then
                                Pages.teleportFilter.query = text
                                Pages.applyTeleportFilters()
                        end
                end)
        end)
        searchBox.FocusLost:Connect(function()
                Pages.teleportFilter.query = searchBox.Text
                Pages.applyTeleportFilters()
        end)

        local tierDD = Comp.createDropdown(filterCard, "teleTier",
                {{label = "All tiers", value = "all"}, {label = "Tier 1", value = "1"}, {label = "Tier 2", value = "2"},
                 {label = "Tier 3", value = "3"}, {label = "Tier 4", value = "4"}, {label = "Tier 5", value = "5"}},
                "Tier")
        tierDD.row.Position = UDim2.new(0, 0, 0, 46)
        tierDD.row.Size = UDim2.new(0.32, -5, 0, 38)
        tierDD.row.BackgroundTransparency = 0.05

        local locDD = Comp.createDropdown(filterCard, "teleLocation", function() return Pages.locationOptions() end, "Location")
        locDD.row.Position = UDim2.new(0.34, 0, 0, 46)
        locDD.row.Size = UDim2.new(0.32, -5, 0, 38)
        locDD.row.BackgroundTransparency = 0.05

        local sortDD = Comp.createDropdown(filterCard, "teleSort",
                {{label = "Tier (T5 first)", value = "tier"}, {label = "Name A-Z", value = "name"},
                 {label = "Price (high first)", value = "price"}, {label = "Price (low first)", value = "pricelow"},
                 {label = "Distance (nearest)", value = "dist"}},
                "Sort")
        sortDD.row.Position = UDim2.new(0.68, 0, 0, 46)
        sortDD.row.Size = UDim2.new(0.32, 0, 0, 38)
        sortDD.row.BackgroundTransparency = 0.05

        local availableToggle = Comp.createToggle(filterCard, "teleAvailable", "Available only", nil)
        availableToggle.row.Name = "AvailableOnly"
        availableToggle.row.Position = UDim2.new(0, 0, 0, 92)
        availableToggle.row.Size = UDim2.new(0.31, -5, 0, 34)
        availableToggle.row.BackgroundTransparency = 0.05
        availableToggle.row:FindFirstChild("Title").TextSize = 11
        availableToggle.row:FindFirstChild("Title").Position = UDim2.new(0, 0, 0, 0)
        availableToggle.row:FindFirstChild("Title").Size = UDim2.new(1, -52, 1, 0)
        Comp.onConfigChanged("teleAvailable", function()
                Pages.applyTeleportFilters()
        end, "stock-available-filter")
        Pages.applyTeleportFilters()

        local modeLiveBtn = Comp.mk("TextButton", {
                Name = "ModeLive", AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD_H,
                Position = UDim2.new(0.34, 0, 0, 92), Size = UDim2.new(0.29, -5, 0, 34),
                Font = Enum.Font.GothamMedium, Text = "Live stock",
                TextColor3 = Comp.T.TEXT, TextSize = 11,
        }, filterCard)
        Comp.corner(10, modeLiveBtn)
        Comp.stroke(Comp.T.STROKE, 0.20, 1, modeLiveBtn)

        local modeCatBtn = Comp.mk("TextButton", {
                Name = "ModeCatalog", AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD_H,
                Position = UDim2.new(0.66, 0, 0, 92), Size = UDim2.new(0.34, 0, 0, 34),
                Font = Enum.Font.GothamMedium, Text = "Full catalog (" .. tostring(#Cat.LIST) .. ")",
                TextColor3 = Comp.T.TEXT, TextSize = 11,
        }, filterCard)
        Comp.corner(10, modeCatBtn)
        Comp.stroke(Comp.T.STROKE, 0.20, 1, modeCatBtn)

        local function paintModeButtons()
                local live = Pages.teleportMode() == "live"
                modeLiveBtn.BackgroundColor3 = live and Comp.accent() or Comp.T.CARD_H
                modeLiveBtn.TextColor3 = live and Comp.T.WHITE or Comp.T.MUTED
                modeCatBtn.BackgroundColor3 = not live and Comp.accent() or Comp.T.CARD_H
                modeCatBtn.TextColor3 = not live and Comp.T.WHITE or Comp.T.MUTED
        end
        modeLiveBtn.Activated:Connect(function()
                if CONFIG.teleMode ~= "live" then
                        Comp.set("teleMode", "live")
                        paintModeButtons()
                        Pages.rebuildTeleportGrid()
                end
        end)
        modeCatBtn.Activated:Connect(function()
                if CONFIG.teleMode ~= "catalog" then
                        Comp.set("teleMode", "catalog")
                        paintModeButtons()
                        Pages.rebuildTeleportGrid()
                end
        end)
        paintModeButtons()

        local refreshBtn = Comp.mk("TextButton", {
                Name = "Refresh", AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD_H,
                Position = UDim2.new(0, 0, 0, 134), Size = UDim2.new(1, 0, 0, 32),
                Font = Enum.Font.GothamMedium, Text = "Refresh vehicle list",
                TextColor3 = Comp.T.TEXT, TextSize = 11,
        }, filterCard)
        Comp.corner(10, refreshBtn)
        Comp.stroke(Comp.T.STROKE, 0.20, 1, refreshBtn)
        refreshBtn.Activated:Connect(function()
                LiveV.rescan()
                Pages.rebuildTeleportGrid()
                Main.toast("Vehicle list refreshed", "info")
        end)

        Pages.teleportStats = Comp.mk("TextLabel", {
                Name = "Stats", BackgroundTransparency = 1,
                Position = UDim2.new(0, 0, 0, 172), Size = UDim2.new(1, 0, 0, 16),
                Font = Enum.Font.Gotham, Text = "",
                TextColor3 = Comp.T.MUTED, TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, filterCard)

        local grid = Comp.mk("Frame", {
                Name = "Grid", BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
                LayoutOrder = 3,
        }, scroll)
        local gl = Comp.mk("UIGridLayout", {
                CellSize = UDim2.new(1, 0, 0, 250),
                CellPadding = UDim2.new(0, 0, 0, 12),
                SortOrder = Enum.SortOrder.LayoutOrder,
                HorizontalAlignment = Enum.HorizontalAlignment.Center,
        }, grid)
        gl.Parent = grid
        Pages.teleGrid = grid

        if not Pages._teleportHooks then
                Pages._teleportHooks = true
                Comp.onConfigChanged("teleTier", function(v) Pages.teleportFilter.tier = tostring(v); Pages.applyTeleportFilters() end)
                Comp.onConfigChanged("teleLocation", function(v) Pages.teleportFilter.location = tostring(v); Pages.applyTeleportFilters() end)
                Comp.onConfigChanged("teleSort", function(v) Pages.teleportFilter.sort = tostring(v); Pages.applyTeleportFilters() end)
        end

        Pages.rebuildTeleportGrid()
        if Pages.teleportFilter.location ~= "all" then
                local found = false
                for _, opt in ipairs(Pages.locationOptions()) do
                        if tostring(opt.value) == tostring(Pages.teleportFilter.location) then found = true end
                end
                if not found then
                        Pages.teleportFilter.location = "all"
                        Comp.set("teleLocation", "all", false)
                end
        end
        locDD.updateOptions(function() return Pages.locationOptions() end)

        local function layoutStockFilters()
                if not filterCard.Parent then return end
                local narrow = filterCard.AbsoluteSize.X < 440
                if narrow then
                        filterCard.Size = UDim2.new(1, 0, 0, 288)
                        tierDD.row.Position = UDim2.new(0, 0, 0, 46)
                        tierDD.row.Size = UDim2.new(0.49, -4, 0, 38)
                        locDD.row.Position = UDim2.new(0.51, 0, 0, 46)
                        locDD.row.Size = UDim2.new(0.49, 0, 0, 38)
                        sortDD.row.Position = UDim2.new(0, 0, 0, 90)
                        sortDD.row.Size = UDim2.new(1, 0, 0, 38)
                        for _, handle in ipairs({tierDD, locDD, sortDD}) do
                                handle.button.TextSize = 10
                        end
                        availableToggle.row.Position = UDim2.new(0, 0, 0, 136)
                        availableToggle.row.Size = UDim2.new(1, 0, 0, 34)
                        modeLiveBtn.Position = UDim2.new(0, 0, 0, 178)
                        modeLiveBtn.Size = UDim2.new(0.49, -4, 0, 34)
                        modeCatBtn.Position = UDim2.new(0.51, 0, 0, 178)
                        modeCatBtn.Size = UDim2.new(0.49, 0, 0, 34)
                        refreshBtn.Position = UDim2.new(0, 0, 0, 222)
                        refreshBtn.Size = UDim2.new(1, 0, 0, 32)
                        Pages.teleportStats.Position = UDim2.new(0, 0, 0, 260)
                else
                        filterCard.Size = UDim2.new(1, 0, 0, 210)
                        tierDD.row.Position = UDim2.new(0, 0, 0, 46)
                        tierDD.row.Size = UDim2.new(0.32, -5, 0, 38)
                        locDD.row.Position = UDim2.new(0.34, 0, 0, 46)
                        locDD.row.Size = UDim2.new(0.32, -5, 0, 38)
                        sortDD.row.Position = UDim2.new(0.68, 0, 0, 46)
                        sortDD.row.Size = UDim2.new(0.32, 0, 0, 38)
                        for _, handle in ipairs({tierDD, locDD, sortDD}) do
                                handle.button.TextSize = 11
                        end
                        availableToggle.row.Position = UDim2.new(0, 0, 0, 92)
                        availableToggle.row.Size = UDim2.new(0.31, -5, 0, 34)
                        modeLiveBtn.Position = UDim2.new(0.34, 0, 0, 92)
                        modeLiveBtn.Size = UDim2.new(0.29, -5, 0, 34)
                        modeCatBtn.Position = UDim2.new(0.66, 0, 0, 92)
                        modeCatBtn.Size = UDim2.new(0.34, 0, 0, 34)
                        refreshBtn.Position = UDim2.new(0, 0, 0, 134)
                        refreshBtn.Size = UDim2.new(1, 0, 0, 32)
                        Pages.teleportStats.Position = UDim2.new(0, 0, 0, 172)
                end
        end
        filterCard:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutStockFilters)
        task.defer(layoutStockFilters)
end

function Pages.locationOptions()
        local opts = {{label = "All locations", value = "all"}}
        local seen = {}
        for _, info in pairs(LiveV.tracked) do
                if info.location and not seen[info.location] then
                        seen[info.location] = true
                        table.insert(opts, {label = info.location, value = info.location})
                end
        end
        return opts
end

function Pages.teleportMode()
        return CONFIG.teleMode == "catalog" and "catalog" or "live"
end

function Pages.locsText(sum)
        local names = {}
        for loc in pairs(sum.locs or {}) do table.insert(names, loc) end
        table.sort(names)
        return table.concat(names, " / ")
end

function Pages.applyTeleportFilters()
        local f = Pages.teleportFilter
        local q = Utils.norm(f.query)
        local shown = 0
        for _, h in ipairs(Pages.vehicleCards) do
                local entry = h.entry
                local ok = true
                if #q > 0 then
                        local hay = entry.norm .. Utils.norm(entry.slug) .. Utils.norm(entry.engine or "")
                        if not hay:find(q, 1, true) then ok = false end
                end
                if ok and f.tier ~= "all" and tostring(entry.tier) ~= f.tier then ok = false end
                if ok and f.location ~= "all" then
                        local list, _ = LiveV.instancesOf(entry)
                        local found = false
                        if list then
                                for i = 1, #list do
                                        local info = LiveV.tracked[list[i]]
                                        if info and info.location == f.location then found = true end
                                end
                        end
                        if not found then ok = false end
                end
                if ok and CONFIG.teleAvailable == true then
                        local sum = LiveV.entryLiveSummary(entry)
                        if not sum or sum.avail == 0 then ok = false end
                end
                h.card.Visible = ok
                if ok then shown = shown + 1 end
                -- sort order
                local key
                if f.sort == "name" then key = string.format("%04d", entry.idx)
                elseif f.sort == "price" then key = string.format("%012d", 999999999999 - Cat.price(entry))
                elseif f.sort == "pricelow" then key = string.format("%012d", Cat.price(entry))
                elseif f.sort == "dist" then
                        local sum = LiveV.entryLiveSummary(entry)
                        local d = sum and math.floor(math.min(sum.nearestDist, 999999999)) or 999999999
                        key = string.format("%012d", d)
                else key = string.format("%04d", (6 - entry.tier) * 100 + entry.idx) end
                h.card.LayoutOrder = tonumber(key) or entry.idx
        end
        if Pages.teleportStats then
                local live, avail = LiveV.liveTotals()
                if Pages.teleportMode() == "live" then
                        Pages.teleportStats.Text = ("LIVE STOCK · %d vehicles in world · %d available · %d shown"):format(live, avail, shown)
                else
                        Pages.teleportStats.Text = ("%d shown of 74 catalog vehicles · %d live in world · %d available"):format(shown, live, avail)
                end
        end
end

function Pages.paintLiveCard(h, sum)
        local ok = sum.avail > 0
        local availText = ok and "AVAILABLE" or "IN USE"
        local loc = Pages.locsText(sum)
        local priceStr = (sum.price and Utils.fmtMoney(sum.price)) or Utils.fmtMoney(Cat.price(h.entry))
        local dist = sum.nearestDist ~= math.huge and (" · nearest " .. Utils.fmtDist(sum.nearestDist) .. "m") or ""
        h.status.Text = ("%s · %s · %s%s"):format(loc ~= "" and loc or "?", availText, priceStr, dist)
        h.status.TextColor3 = ok and Comp.T.GOOD or Comp.T.WARN
        h.button.BackgroundColor3 = ok and Comp.accent() or Comp.T.CARD_H
        h.button.TextColor3 = ok and Comp.T.WHITE or Comp.T.FAINT
        if sum.count > 1 then
                h.tag.Text = sum.count .. " in world · TELEPORT goes to the nearest available"
        else
                h.tag.Text = "freshly validated on teleport"
        end
end

function Pages.liveSignature()
        local parts = {}
        for model, info in pairs(LiveV.tracked) do
                if model.Parent ~= nil and Workspace:IsAncestorOf(model) then
                        table.insert(parts, info.entry.name .. ":" .. tostring(info.tier)
                                .. ":" .. tostring(info.grade) .. ":" .. tostring(info.occupied == true))
                end
        end
        table.sort(parts)
        return table.concat(parts, "|")
end

-- Rebuild the teleport grid from the CURRENT world state.
-- Live mode: only vehicles actually in the world right now.
function Pages.rebuildTeleportGrid()
        if not (Pages.teleGrid and Pages.teleGrid.Parent) then return end
        Pages.lastLiveSig = Pages.liveSignature()
        for _, c in ipairs(Pages.teleGrid:GetChildren()) do
                if not c:IsA("UIGridLayout") then c:Destroy() end
        end
        Pages.vehicleCards = {}
        if Pages.teleportMode() == "catalog" then
                for i = 1, #Cat.LIST do
                        local h = Comp.createVehicleCard(Pages.teleGrid, Cat.LIST[i], i)
                        table.insert(Pages.vehicleCards, h)
                end
        else
                local seen, list = {}, {}
                for _, info in pairs(LiveV.tracked) do
                        if info.model and info.model.Parent ~= nil and not seen[info.entry] then
                                seen[info.entry] = true
                                table.insert(list, info.entry)
                        end
                end
                table.sort(list, function(a, b) return a.idx < b.idx end)
                for i = 1, #list do
                        local h = Comp.createVehicleCard(Pages.teleGrid, list[i], i)
                        table.insert(Pages.vehicleCards, h)
                end
                if #list == 0 then
                        local empty = Comp.mk("Frame", {
                                Name = "EmptyState", BackgroundColor3 = Comp.T.CARD,
                                BackgroundTransparency = 0.04, BorderSizePixel = 0,
                                Size = UDim2.new(1, -4, 0, 250),
                        }, Pages.teleGrid)
                        Comp.corner(16, empty)
                        Comp.stroke(Comp.T.STROKE, 0.10, 1, empty)
                        local illustration = Comp.mk("Frame", {
                                Name = "VehicleIllustration", BackgroundColor3 = Comp.T.CARD_H,
                                AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 48),
                                Size = UDim2.fromOffset(74, 48), BorderSizePixel = 0,
                        }, empty)
                        Comp.corner(14, illustration)
                        Comp.mk("Frame", {
                                Name = "CarBody", BackgroundColor3 = Comp.T.MUTED,
                                Position = UDim2.new(0.5, -24, 0, 25),
                                Size = UDim2.fromOffset(48, 11), BorderSizePixel = 0,
                        }, illustration)
                        local roof = Comp.mk("Frame", {
                                Name = "CarRoof", BackgroundColor3 = Comp.T.MUTED,
                                Position = UDim2.new(0.5, -15, 0, 17),
                                Size = UDim2.fromOffset(30, 10), BorderSizePixel = 0,
                        }, illustration)
                        Comp.corner(4, roof)
                        for wheelIndex = 1, 2 do
                                local wheel = Comp.mk("Frame", {
                                        Name = "Wheel" .. wheelIndex, BackgroundColor3 = Comp.T.BG,
                                        Position = UDim2.new(0.5, wheelIndex == 1 and -17 or 9, 0, 32),
                                        Size = UDim2.fromOffset(9, 9), BorderSizePixel = 0,
                                }, illustration)
                                Comp.corner(5, wheel)
                        end
                        Comp.mk("TextLabel", {
                                Name = "EmptyTitle", BackgroundTransparency = 1,
                                Position = UDim2.new(0, 12, 0, 112), Size = UDim2.new(1, -24, 0, 22),
                                Font = Enum.Font.GothamMedium, Text = "No vehicles found",
                                TextColor3 = Comp.T.TEXT, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center,
                        }, empty)
                        Comp.mk("TextLabel", {
                                Name = "EmptyDescription", BackgroundTransparency = 1,
                                Position = UDim2.new(0, 18, 0, 140), Size = UDim2.new(1, -36, 0, 54),
                                Font = Enum.Font.Gotham, TextWrapped = true,
                                Text = "No live junkyard stock is available right now. New spawns will appear here automatically.",
                                TextColor3 = Comp.T.MUTED, TextSize = 11,
                                TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top,
                        }, empty)
                end
        end
        Pages.applyTeleportFilters()
        Pages.refreshTeleportStatuses(true)
end

function Pages.refreshTeleportStatuses(skipRebuild)
        if Pages.teleportMode() == "catalog" then
                for _, h in ipairs(Pages.vehicleCards) do
                        local sum = LiveV.entryLiveSummary(h.entry)
                        if not sum then
                                h.status.Text = "NOT SPAWNED — not in any junkyard right now"
                                h.status.TextColor3 = Comp.T.FAINT
                                h.button.BackgroundColor3 = Comp.T.CARD_H
                                h.button.TextColor3 = Comp.T.FAINT
                                h.tag.Text = "switch to LIVE STOCK to see what is in the world"
                        else
                                Pages.paintLiveCard(h, sum)
                        end
                end
                Pages.applyTeleportFilters()
                return
        end
        -- live mode: rebuild whenever the world set actually changed
        local sig = Pages.liveSignature()
        if not skipRebuild and sig ~= Pages.lastLiveSig then
                Pages.rebuildTeleportGrid()
                return
        end
        for _, h in ipairs(Pages.vehicleCards) do
                local sum = LiveV.entryLiveSummary(h.entry)
                if sum then Pages.paintLiveCard(h, sum) end
        end
        Pages.applyTeleportFilters()
end
--]] PAGE 3 · TRACKER (TIER ESP) --------------------------------------------------
function Pages.buildTracker()
        local scroll = Shell.PAGE_DEFS[3].scroll
        for _, c in ipairs(scroll:GetChildren()) do
                if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then c:Destroy() end
        end

        Comp.createSectionHeader(scroll, "Tier Tracking", "Independent T1-T5 world tracking — live from the game's own JunkVehicle tag", 1)

        Pages.trackerCount = Comp.mk("TextLabel", {
                BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 16),
                Font = Enum.Font.GothamMedium, Text = "Tracking 0 vehicles",
                TextColor3 = Comp.accent(), TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left,
                LayoutOrder = 2,
        }, scroll)

        local tierGrid = Comp.mk("Frame", {
                Name = "TierGrid", BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
                LayoutOrder = 3,
        }, scroll)
        local tgl = Comp.mk("UIGridLayout", {
                CellSize = UDim2.new(0.5, -6, 0, 50), CellPadding = UDim2.new(0, 12, 0, 12),
                SortOrder = Enum.SortOrder.LayoutOrder,
        }, tierGrid)
        tgl.Parent = tierGrid
        Pages.tierChips = {}

        local tierDefs = {
                {key = "espT1", title = "Tier 1 Tracking", tier = 1},
                {key = "espT2", title = "Tier 2 Tracking", tier = 2},
                {key = "espT3", title = "Tier 3 Tracking", tier = 3},
                {key = "espT4", title = "Tier 4 Tracking", tier = 4},
                {key = "espT5", title = "Tier 5 Tracking", tier = 5},
        }
        for i = 1, #tierDefs do
                local d = tierDefs[i]
                local t = Comp.createToggle(tierGrid, d.key, d.title, nil)
                t.row.LayoutOrder = i
                local chip = Comp.mk("TextLabel", {
                        BackgroundColor3 = Cat.TIER_COLOR[d.tier], BorderSizePixel = 0,
                        Position = UDim2.new(1, -76, 0, 17), Size = UDim2.new(0, 48, 0, 16),
                        Font = Enum.Font.GothamMedium, Text = "T" .. d.tier, TextColor3 = Comp.T.BG, TextSize = 11,
                }, t.row)
                Comp.corner(5, chip)
                Pages.tierChips[d.tier] = chip
        end
        Pages.refreshTrackerCounts()

        Comp.createSectionHeader(scroll, "ESP Options", "Billboard tracking tuned to your machine", 4)
        Comp.createToggle(scroll, "espGlobal", "Global ESP", "Master switch for all tier billboards", 5)
        Comp.createToggle(scroll, "espShowName", "Vehicle name", "Show the name on each billboard", 6)
        Comp.createToggle(scroll, "espShowTier", "Tier label", "Show [T#] chip on each billboard", 7)
        Comp.createToggle(scroll, "espShowDist", "Distance", "Show studs from you", 8)
        Comp.createToggle(scroll, "espShowPrice", "Junk price", "Show the live junkyard price", 9)
        Comp.createToggle(scroll, "espHighlight", "Vehicle highlight", "Neon outline around every tracked vehicle", 10)
                .row.LayoutOrder = 10
        Comp.createToggle(scroll, "espShowLoc", "Junkyard location", "Show the junkyard name on each billboard", 11)
                .row.LayoutOrder = 11
        Comp.createSlider(scroll, "espMaxDist", 200, 10000, 100, "Maximum tracking distance", function(v) return tostring(math.floor(v)) .. " studs" end)
                .row.LayoutOrder = 12
        Comp.createSlider(scroll, "espMaxLabels", 5, 100, 1, "Maximum visible labels", function(v) return tostring(v) end)
                .row.LayoutOrder = 13
        Comp.createDropdown(scroll, "espColorMode",
                {{label = "Tier colors (game's own)", value = "tier"}, {label = "Custom color", value = "custom"}},
                "Name color").row.LayoutOrder = 14
        Comp.createDropdown(scroll, "espCustomColor",
                {{label = "Violet", value = "violet"}, {label = "Blue", value = "blue"},
                 {label = "Green", value = "green"}, {label = "Red", value = "red"},
                 {label = "Gold", value = "gold"}, {label = "White", value = "white"}},
                "Custom").row.LayoutOrder = 15
        Comp.createToggle(scroll, "espSortDist", "Distance sorting", "Nearest vehicles get the label slots first", 16)

        local note = Comp.mk("TextLabel", {
                BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26),
                Font = Enum.Font.Gotham, TextWrapped = true,
                Text = "Tracks only vehicles the game itself tags as junkyard stock (tag: JunkVehicle). Cars being driven, sold or removed lose their indicator immediately.",
                TextColor3 = Comp.T.FAINT, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
                LayoutOrder = 17,
        }, scroll)
end

function Pages.refreshTrackerCounts()
        local counts = LiveV.countByTier()
        for tier = 1, 5 do
                local chip = Pages.tierChips and Pages.tierChips[tier]
                if chip and chip.Parent then
                        chip.Text = "T" .. tostring(tier) .. "·" .. tostring(counts[tier] or 0)
                end
        end
end

--]] ESP ENGINE -------------------------------------------------------------------
ESPSys.track = {}          -- [model] = {bb, label}
ESPSys.CUSTOM = {
        violet = Color3.fromRGB(167, 139, 250), blue = Color3.fromRGB(96, 165, 250),
        green = Color3.fromRGB(52, 211, 153), red = Color3.fromRGB(248, 113, 113),
        gold = Color3.fromRGB(255, 196, 80), white = Color3.fromRGB(235, 231, 247),
}
ESPSys.SPACES = {}        -- [tier] = count, for the tracker page counter

function ESPSys.nameColor(tier)
        if CONFIG.espColorMode == "custom" then
                return ESPSys.CUSTOM[CONFIG.espCustomColor] or ESPSys.CUSTOM.violet
        end
        return Cat.TIER_COLOR[tier] or Comp.T.TEXT
end

function ESPSys.remove(model)
        local t = ESPSys.track[model]
        if t then
                pcall(function() if t.bb then t.bb:Destroy() end end)
                pcall(function() if t.hl then t.hl:Destroy() end end)
                ESPSys.track[model] = nil
        end
end

function ESPSys.clearAll()
        for model in pairs(ESPSys.track) do
                ESPSys.remove(model)
        end
end

-- neon outline around the whole vehicle (game's own Highlight instance)
function ESPSys.makeHighlight(model, tier)
        local hl = Instance.new("Highlight")
        hl.Name = "ZCT_ESP_HL"
        hl.FillTransparency = 1
        hl.OutlineColor = Cat.TIER_COLOR[tier] or Comp.T.TEXT
        hl.OutlineTransparency = 0.15
        hl.DepthMode = Enum.DepthMode.AlwaysOnTop
        hl.Enabled = true
        hl.Parent = model
        return hl
end

function ESPSys.ensure(model, info)
        local t = ESPSys.track[model]
        if t then
                -- keep the outline in sync with the config while tracked
                if CONFIG.espHighlight == true and not t.hl and info.model then
                        pcall(function() t.hl = ESPSys.makeHighlight(info.model, info.tier) end)
                elseif CONFIG.espHighlight ~= true and t.hl then
                        pcall(function() t.hl:Destroy() end)
                        t.hl = nil
                end
                return
        end
        local bb = Instance.new("BillboardGui")
        bb.Name = "ZCT_ESP"
        bb.Adornee = info.root
        bb.Size = UDim2.fromOffset(260, 22)
        bb.StudsOffset = Vector3.new(0, 4, 0)
        bb.AlwaysOnTop = true
        bb.LightInfluence = 0
        bb.MaxDistance = CONFIG.espMaxDist or 2000
        bb.ResetOnSpawn = false

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.fromScale(1, 1)
        lbl.BackgroundTransparency = 0.25
        lbl.BackgroundColor3 = Color3.fromRGB(8, 10, 12)
        lbl.RichText = true
        lbl.Font = Enum.Font.GothamMedium
        lbl.TextSize = 13
        lbl.TextColor3 = Comp.T.TEXT
        lbl.TextStrokeTransparency = 0.4
        lbl.TextTruncate = Enum.TextTruncate.AtEnd
        lbl.Parent = bb
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 6)
        corner.Parent = lbl

        bb.Parent = info.root

        local hl = nil
        if CONFIG.espHighlight == true and info.model then
                pcall(function() hl = ESPSys.makeHighlight(info.model, info.tier) end)
        end
        ESPSys.track[model] = {bb = bb, label = lbl, hl = hl}
end

local function hex(c)
        return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

function ESPSys.updateBillboard(model, info, dist)
        local t = ESPSys.track[model]
        if not t then return end
        t.bb.MaxDistance = CONFIG.espMaxDist or 2000
        local parts = {}
        if CONFIG.espShowName ~= false then
                table.insert(parts, "<b>" .. info.entry.name .. "</b>")
        end
        if CONFIG.espShowTier ~= false then
                local tc = Cat.TIER_COLOR[info.tier] or Comp.T.MUTED
                table.insert(parts, "<font color=\"" .. hex(tc) .. "\">[T" .. tostring(info.tier) .. "]</font>")
        end
        if CONFIG.espShowDist ~= false then
                table.insert(parts, "<font color=\"#9FA7B0\">" .. Utils.fmtDist(dist) .. "m</font>")
        end
        if CONFIG.espShowLoc ~= false and info.location then
                table.insert(parts, "<font color=\"#9FA7B0\">" .. info.location .. "</font>")
        end
        if CONFIG.espShowPrice ~= false and info.price and info.price > 0 then
                table.insert(parts, "<font color=\"" .. hex(Comp.T.GOOD) .. "\">" .. Utils.fmtMoney(info.price) .. "</font>")
        end
        local nc = ESPSys.nameColor(info.tier)
        t.label.Text = table.concat(parts, "  ")
        t.label.TextColor3 = nc
end

function ESPSys.update()
        if CONFIG.espGlobal ~= true then
                ESPSys.clearAll()
                return
        end
        -- drop indicators for vehicles that disappeared
        for model in pairs(ESPSys.track) do
                if not LiveV.tracked[model] then
                        ESPSys.remove(model)
                end
        end

        local hrp = nil
        do
                local char = LocalPlayer.Character
                if char then hrp = char:FindFirstChild("HumanoidRootPart") end
        end

        local candidates = {}
        for model, info in pairs(LiveV.tracked) do
                local tierKey = "espT" .. tostring(info.tier)
                if CONFIG[tierKey] ~= true then
                        ESPSys.remove(model)
                else
                        local root = info.root or LiveV.vehicleRoot(model)
                        info.root = root
                        if not root then
                                ESPSys.remove(model)
                        else
                                local dist = 0
                                if hrp then
                                        dist = (root.Position - hrp.Position).Magnitude
                                        info.dist = dist
                                end
                                if CONFIG.espMaxDist and dist > CONFIG.espMaxDist then
                                        ESPSys.remove(model)
                                else
                                        table.insert(candidates, {model = model, info = info, dist = dist})
                                end
                        end
                end
        end

        if CONFIG.espSortDist ~= false then
                table.sort(candidates, function(a, b) return a.dist < b.dist end)
        end

        local shown = 0
        local maxLabels = CONFIG.espMaxLabels or 30
        for i = 1, #candidates do
                local c = candidates[i]
                if shown < maxLabels then
                        shown = shown + 1
                        ESPSys.ensure(c.model, c.info)
                        ESPSys.updateBillboard(c.model, c.info, c.dist)
                else
                        ESPSys.remove(c.model)
                end
        end

        ESPSys.SPACES = {shown = shown, total = #candidates}
        if Pages.trackerCount and Pages.trackerCount.Parent then
                Pages.trackerCount.Text = ("TRACKING: %d of %d ELIGIBLE VEHICLES"):format(shown, #candidates)
        end
end

--]] PAGE 4 · NOTIFIER --------------------------------------------------------------
Notif.HISTORY = {}
Notif.count = 0
Notif.lastPageRebuild = 0
Notif.SPawnsoundId = "rbxassetid://118199862616504"  -- the game's own T4/T5 spawn sound

Notif.webhooks = {
        discordUrl = "", telegramToken = "", telegramChatId = "", imageUrl = "",
        discordEnabled = false, telegramEnabled = false,
        lastStatus = "External delivery is off.",
}

local function validDiscordWebhook(url)
        if type(url) ~= "string" then return false end
        return url:match("^https://discord%.com/api/webhooks/%d+/[%w%._%-]+$") ~= nil
                or url:match("^https://discordapp%.com/api/webhooks/%d+/[%w%._%-]+$") ~= nil
end
local function validTelegramConfig(token, chatId)
        if type(token) ~= "string" or not token:match("^%d+:[%w_%-]+$") then return false end
        if type(chatId) ~= "string" or chatId == "" then return false end
        return chatId:match("^%-?%d+$") ~= nil or chatId:match("^@[%w_]+$") ~= nil
end
local function validWebhookImage(url)
        return type(url) == "string"
                and #url <= 1000
                and url:match("^https://[%w%.%-]+/.+") ~= nil
                and not url:find("[%c%s<>]")
end
local function escapeHtml(value)
        return tostring(value or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
end
local function resolveWebhookImage(info, configuredUrl)
        if validWebhookImage(configuredUrl) then return configuredUrl end
        local imageId = tonumber(info and info.image)
        if not imageId and info and type(info.entry) == "table" then
                imageId = tonumber(info.entry.image)
        end
        if imageId and imageId > 0 then
                return "https://www.roblox.com/asset/?id=" .. tostring(math.floor(imageId))
        end
        return nil
end

function Notif.setWebhookStatus(message, success)
        Notif.webhooks.lastStatus = tostring(message or "")
        local label = Pages.webhookStatusLabel
        if label and label.Parent then
                label.Text = Notif.webhooks.lastStatus
                label.TextColor3 = success == true and Comp.T.GOOD or (success == false and Comp.T.WARN or Comp.T.MUTED)
        end
end

function Notif.deliverWebhook(info, isTest)
        local settings = Notif.webhooks
        local attempted, delivered, failures = 0, 0, {}
        local name = tostring(info and info.name or "Unknown vehicle")
        local tier = math.clamp(math.floor(tonumber(info and info.tier) or 0), 0, 5)
        local location = tostring(info and info.location or "Unknown location")
        local timeText = tostring(info and info.time or os.date("%H:%M:%S"))
        local prefix = isTest and "TEST / " or ""
        local imageUrl = resolveWebhookImage(info, settings.imageUrl)
        local tierColor = ({[3] = 5793266, [4] = 11141290, [5] = 16753920})[tier] or 16753920

        if settings.discordEnabled then
                attempted = attempted + 1
                if not validDiscordWebhook(settings.discordUrl) then
                        table.insert(failures, "Discord URL is missing or invalid")
                else
                        local embed = {
                                author = {name = "ZENX  /  JUNKYARD INTELLIGENCE"},
                                title = prefix .. "T" .. tostring(tier) .. " VEHICLE DETECTED",
                                description = "**" .. name .. "**\nA new vehicle has been discovered in the live junkyard.",
                                color = tierColor,
                                fields = {
                                        {name = "TIER", value = "T" .. tostring(tier), inline = true},
                                        {name = "LOCATION", value = location, inline = true},
                                        {name = "DETECTED", value = timeText, inline = true},
                                },
                                footer = {text = "ZENX  •  Junk Mechanics  •  Live Spawn Monitor"},
                                timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
                        }
                        if imageUrl then embed.image = {url = imageUrl} end
                        local payload = {
                                username = "ZENX | Live Alerts",
                                allowed_mentions = {parse = {}},
                                embeds = {embed},
                        }
                        local _, status = Utils.httpRequest("POST", settings.discordUrl, payload, false)
                        if status >= 200 and status < 300 then delivered = delivered + 1
                        else table.insert(failures, "Discord delivery failed (HTTP " .. tostring(status) .. ")") end
                end
        end

        if settings.telegramEnabled then
                attempted = attempted + 1
                if not validTelegramConfig(settings.telegramToken, settings.telegramChatId) then
                        table.insert(failures, "Telegram bot token or chat ID is missing or invalid")
                else
                        local message = prefix .. "<b>ZENX  /  LIVE JUNKYARD ALERT</b>"
                                .. "\n\n<b>" .. escapeHtml(name) .. "</b>"
                                .. "\nTier: <code>T" .. tostring(tier) .. "</code>"
                                .. "\nLocation: " .. escapeHtml(location)
                                .. "\nDetected: <code>" .. escapeHtml(timeText) .. "</code>"
                                .. "\n\n<i>Junk Mechanics  •  Vehicle Intelligence</i>"
                        local endpoint
                        local payload
                        if imageUrl then
                                endpoint = "https://api.telegram.org/bot" .. settings.telegramToken .. "/sendPhoto"
                                payload = {
                                        chat_id = settings.telegramChatId,
                                        photo = imageUrl,
                                        caption = message,
                                        parse_mode = "HTML",
                                }
                        else
                                endpoint = "https://api.telegram.org/bot" .. settings.telegramToken .. "/sendMessage"
                                payload = {
                                        chat_id = settings.telegramChatId,
                                        text = message,
                                        parse_mode = "HTML",
                                        disable_web_page_preview = true,
                                }
                        end
                        local body, status = Utils.httpRequest("POST", endpoint, payload, false)
                        local apiOk = false
                        if status >= 200 and status < 300 and type(body) == "string" then
                                local okDecode, decoded = pcall(function() return HttpService:JSONDecode(body) end)
                                apiOk = okDecode and type(decoded) == "table" and decoded.ok == true
                        end
                        if apiOk then delivered = delivered + 1
                        else table.insert(failures, "Telegram delivery failed (HTTP " .. tostring(status) .. ")") end
                end
        end

        if attempted == 0 then
                Notif.setWebhookStatus("Enable Discord or Telegram to send external alerts.", false)
                return false, "No webhook provider is enabled"
        end
        local message = tostring(delivered) .. "/" .. tostring(attempted) .. " webhook(s) delivered"
        if #failures > 0 then message = message .. " · " .. table.concat(failures, "; ") end
        Notif.setWebhookStatus(message, delivered > 0 and #failures == 0)
        return delivered > 0, message
end

function Notif.playSound()
        pcall(function()
                local s = Instance.new("Sound")
                s.Name = "ZCT_Sound"
                s.SoundId = Notif.SPawnsoundId
                s.Volume = 0.6
                s.Parent = PlayerGui
                s:Play()
                s.Ended:Connect(function() s:Destroy() end)
                schedule(4, function()
                        if s.Parent then s:Destroy() end
                end)
        end)
end

-- createNotification(parent, notification) — history row / live card
function Comp.createNotification(parent, notification)
        local tierColor = Cat.TIER_COLOR[notification.tier] or Comp.T.MUTED
        local card = Comp.mk("Frame", {
                Name = "NotifCard",
                BackgroundColor3 = Comp.T.CARD,
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 108),
                LayoutOrder = notification.order or 0,
                ClipsDescendants = false, -- preserve the complete rounded notification stroke
        }, parent)
        Comp.corner(12, card)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, card)

        if notification.image then
                local img = Comp.mk("ImageLabel", {
                        BackgroundColor3 = Comp.T.SHOWCASE, BorderSizePixel = 0,
                        Position = UDim2.new(0, 10, 0, 10), Size = UDim2.new(0, 88, 0, 88),
                        Image = "rbxassetid://" .. tostring(notification.image),
                        ImageColor3 = Color3.new(1, 1, 1),
                        ScaleType = Enum.ScaleType.Fit,
                }, card)
                Comp.corner(10, img)
                else
                local img = Comp.mk("Frame", {
                        BackgroundColor3 = Comp.T.CARD_H, BorderSizePixel = 0,
                        Position = UDim2.new(0, 10, 0, 10), Size = UDim2.new(0, 88, 0, 88),
                }, card)
                Comp.corner(10, img)
                Comp.mk("TextLabel", {
                        BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, 0),
                        Font = Enum.Font.GothamMedium, Text = "T" .. tostring(notification.tier),
                        TextColor3 = tierColor, TextSize = 18,
                }, img)
        end

        Comp.mk("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 110, 0, 10), Size = UDim2.new(1, -120, 0, 18),
                Font = Enum.Font.GothamBold,
                Text = ("Tier %d vehicle spotted"):format(notification.tier),
                TextColor3 = tierColor, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left,
        }, card)
        Comp.mk("TextLabel", {
                Name = "Vehicle",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 110, 0, 31), Size = UDim2.new(1, -120, 0, 17),
                Font = Enum.Font.GothamMedium, Text = notification.name,
                TextColor3 = Comp.T.TEXT, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        Comp.mk("TextLabel", {
                Name = "Location",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 110, 0, 52), Size = UDim2.new(1, -120, 0, 14),
                Font = Enum.Font.Gotham, Text = notification.location or "?",
                TextColor3 = Comp.T.MUTED, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        Comp.mk("TextLabel", {
                Name = "Time",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 110, 0, 72), Size = UDim2.new(1, -120, 0, 14),
                Font = Enum.Font.Code, Text = notification.time or "",
                TextColor3 = Comp.T.FAINT, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
        }, card)
        return card
end

-- live spawn alert card (in the corner stack)
function Notif.push(info)
        table.insert(Notif.HISTORY, 1, {
                name = info.entry.name,
                tier = info.tier,
                location = info.location,
                time = os.date("%H:%M:%S"),
                image = info.entry.image,
                order = Notif.count + 1,
        })
        if #Notif.HISTORY > 50 then table.remove(Notif.HISTORY, #Notif.HISTORY) end

        if CONFIG.notifSound ~= false then Notif.playSound() end
        if Notif.webhooks.discordEnabled or Notif.webhooks.telegramEnabled then
                task.spawn(function()
                        pcall(Notif.deliverWebhook, {
                                name = info.entry.name, tier = info.tier,
                                location = info.location, time = os.date("%H:%M:%S"),
                                entry = info.entry, image = info.entry.image,
                        }, false)
                end)
        end
        if not Shell.notifStack then return end

        Notif.count = Notif.count + 1
        local card = Comp.createNotification(Shell.notifStack, {
                name = info.entry.name,
                tier = info.tier,
                location = info.location,
                time = os.date("%H:%M:%S"),
                image = info.entry.image,
                order = Notif.count,
        })
        local viewportWidth = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize.X or 360
        card.Size = UDim2.new(0, math.max(240, math.min(360, viewportWidth - 24)), 0, 108)

        if CONFIG.animations then
                local sc = Comp.mk("UIScale", {Scale = 0.88}, card)
                TweenService:Create(sc, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = 1}):Play()
        end

        -- cap on-screen notifications: drop the oldest
        local kids = {}
        for _, c in ipairs(Shell.notifStack:GetChildren()) do
                if c.Name == "NotifCard" then table.insert(kids, c) end
        end
        while #kids > (CONFIG.notifMax or 4) do
                local oldest = table.remove(kids, 1)
                pcall(function() oldest:Destroy() end)
        end

        -- keep the notifier page's history list live while it is open
        if Shell.isOpen() and Shell.activePage == "notifier"
                and os.clock() - (Notif.lastPageRebuild or 0) > 1 then
                Notif.lastPageRebuild = os.clock()
                schedule(0.05, function()
                        if alive then pcall(Pages.buildNotifier) end
                end)
        end

        -- auto dismiss
        local dur = CONFIG.notifDuration or 6
        schedule(dur, function()
                if alive and card.Parent then
                        if CONFIG.animations then
                                local sc = card:FindFirstChildOfClass("UIScale")
                                if sc then
                                        TweenService:Create(sc, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Scale = 0.9}):Play()
                                end
                                TweenService:Create(card, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                                        {BackgroundTransparency = 1}):Play()
                                schedule(0.2, function() card:Destroy() end)
                        else
                                card:Destroy()
                        end
                end
        end)
end

function Pages.buildNotifier()
        local scroll = Shell.PAGE_DEFS[4].scroll
        for _, c in ipairs(scroll:GetChildren()) do
                if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then c:Destroy() end
        end

        Comp.createSectionHeader(scroll, "Live Spawn Alerts",
                "A live feed of high-tier junkyard vehicles", 1)

        local summary = Comp.createCard(scroll, 68, 2)
        summary.Name = "AlertSummary"
        Pages.alertSummary = summary
        local enabled = CONFIG.notifEnabled ~= false
        local statusDot = Comp.mk("Frame", {
                Name = "StatusDot", BackgroundColor3 = enabled and Comp.T.GOOD or Comp.T.FAINT,
                BorderSizePixel = 0, Position = UDim2.fromOffset(2, 8), Size = UDim2.fromOffset(8, 8),
        }, summary)
        Comp.corner(4, statusDot)
        Comp.mk("TextLabel", {
                Name = "StatusTitle", BackgroundTransparency = 1,
                Position = UDim2.fromOffset(18, 2), Size = UDim2.new(1, -20, 0, 20),
                Font = Enum.Font.GothamMedium, Text = enabled and "ALERT MONITOR ACTIVE" or "ALERT MONITOR PAUSED",
                TextColor3 = enabled and Comp.T.GOOD or Comp.T.MUTED, TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, summary)
        Comp.mk("TextLabel", {
                Name = "StatusMeta", BackgroundTransparency = 1,
                Position = UDim2.fromOffset(18, 25), Size = UDim2.new(1, -20, 0, 18),
                Font = Enum.Font.Gotham, Text = ("%d alerts stored this session  ·  Tier 3–5"):format(#Notif.HISTORY),
                TextColor3 = Comp.T.MUTED, TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, summary)

        Comp.createSectionHeader(scroll, "Delivery Preferences", "Choose when and where alerts appear", 3)
        local enabledToggle = Comp.createToggle(scroll, "notifEnabled", "Notifications enabled",
                "Show a card when a new Tier 3, 4 or 5 vehicle spawns")
        enabledToggle.row.LayoutOrder = 4
        local soundToggle = Comp.createToggle(scroll, "notifSound", "Spawn sound",
                "Play the configured local alert sound")
        soundToggle.row.LayoutOrder = 5

        local deliveryGrid = Comp.mk("Frame", {
                Name = "DeliveryControls", BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
                LayoutOrder = 6,
        }, scroll)
        Comp.mk("UIGridLayout", {
                CellSize = UDim2.new(0.5, -6, 0, 76),
                CellPadding = UDim2.new(0, 12, 0, 10),
                SortOrder = Enum.SortOrder.LayoutOrder,
        }, deliveryGrid)
        local durationSlider = Comp.createSlider(deliveryGrid, "notifDuration", 2, 20, 1,
                "Duration", function(v) return tostring(v) .. " sec" end)
        durationSlider.row.LayoutOrder = 1
        durationSlider.row.Size = UDim2.new(1, 0, 0, 76)
        local maxSlider = Comp.createSlider(deliveryGrid, "notifMax", 1, 10, 1,
                "Visible alerts", function(v) return tostring(v) end)
        maxSlider.row.LayoutOrder = 2
        maxSlider.row.Size = UDim2.new(1, 0, 0, 76)

        local positionRow = Comp.createDropdown(scroll, "notifPosition",
                {{label = "Right side", value = "Right"}, {label = "Left side", value = "Left"}},
                "Notification position")
        positionRow.row.LayoutOrder = 7
        positionRow.row.Size = UDim2.new(1, 0, 0, 40)

        Comp.createSectionHeader(scroll, "Tier Filters", "Select which vehicle tiers trigger alerts", 8)
        local tierGrid = Comp.mk("Frame", {
                Name = "TierGrid", BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
                LayoutOrder = 9,
        }, scroll)
        Comp.mk("UIGridLayout", {
                CellSize = UDim2.new(0.5, -6, 0, 52),
                CellPadding = UDim2.new(0, 12, 0, 10),
                SortOrder = Enum.SortOrder.LayoutOrder,
        }, tierGrid)
        local t3 = Comp.createToggle(tierGrid, "notifT3", "Tier 3 alerts", nil); t3.row.LayoutOrder = 1; t3.row.Size = UDim2.new(1, 0, 0, 52)
        local t4 = Comp.createToggle(tierGrid, "notifT4", "Tier 4 alerts", nil); t4.row.LayoutOrder = 2; t4.row.Size = UDim2.new(1, 0, 0, 52)
        local t5 = Comp.createToggle(tierGrid, "notifT5", "Tier 5 alerts", nil); t5.row.LayoutOrder = 3; t5.row.Size = UDim2.new(1, 0, 0, 52)

        if not Pages._notifierHooks then
                Pages._notifierHooks = true
                Comp.onConfigChanged("notifPosition", function() Shell.applyNotifPosition() end)
                Comp.onConfigChanged("notifEnabled", function(v)
                        local activeSummary = Pages.alertSummary
                        if not activeSummary or not activeSummary.Parent then return end
                        local dot = activeSummary:FindFirstChild("StatusDot")
                        local title = activeSummary:FindFirstChild("StatusTitle")
                        if dot then dot.BackgroundColor3 = v and Comp.T.GOOD or Comp.T.FAINT end
                        if title then
                                title.Text = v and "Alert monitor active" or "Alert monitor paused"
                                title.TextColor3 = v and Comp.T.GOOD or Comp.T.MUTED
                        end
                end, "alerts-summary-status")
        end

        -- Optional Discord / Telegram delivery. Credentials stay in memory only
        -- and are intentionally excluded from CONFIG persistence.
        Comp.createSectionHeader(scroll, "Webhook delivery",
                "Optional image-rich Discord embeds and Telegram photo alerts", 10)
        local webhookCard = Comp.createCard(scroll, 390, 11)
        webhookCard.Name = "WebhookDeliveryCard"

        local brandPreview = Comp.mk("Frame", {
                Name = "WebhookBrandPreview", BackgroundColor3 = Comp.T.CARD_H,
                BackgroundTransparency = 0.04, BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(1, 0, 0, 48),
        }, webhookCard)
        Comp.corner(Comp.R.CONTROL, brandPreview)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, brandPreview)
        if hasUsableLogoImageId(LOGO_IMAGE_ID) then
                Comp.mk("ImageLabel", {
                        Name = "WebhookBrandLogo", BackgroundTransparency = 1,
                        Position = UDim2.fromOffset(8, 4), Size = UDim2.fromOffset(40, 40),
                        Image = LOGO_IMAGE_ID, ScaleType = Enum.ScaleType.Fit,
                }, brandPreview)
        end
        Comp.mk("TextLabel", {
                Name = "WebhookBrandTitle", BackgroundTransparency = 1,
                Position = UDim2.new(0, 56, 0, 6), Size = UDim2.new(1, -64, 0, 18),
                Font = Enum.Font.GothamBold, Text = "ZENX  /  LIVE DISPATCH",
                TextColor3 = Comp.T.TEXT, TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, brandPreview)
        Comp.mk("TextLabel", {
                Name = "WebhookBrandSubtitle", BackgroundTransparency = 1,
                Position = UDim2.new(0, 56, 0, 25), Size = UDim2.new(1, -64, 0, 14),
                Font = Enum.Font.GothamMedium, Text = "TIER 3–5 VEHICLE SPAWN NOTIFICATIONS",
                TextColor3 = Comp.accent(), TextSize = 9,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, brandPreview)

        local function webhookLabel(text, y)
                Comp.mk("TextLabel", {
                        BackgroundTransparency = 1, Position = UDim2.fromOffset(0, y),
                        Size = UDim2.new(1, 0, 0, 14), Font = Enum.Font.GothamBold,
                        Text = text, TextColor3 = Comp.T.MUTED, TextSize = 9,
                        TextXAlignment = Enum.TextXAlignment.Left,
                }, webhookCard)
        end
        local function webhookInput(name, placeholder, y)
                local box = Comp.mk("TextBox", {
                        Name = name, BackgroundColor3 = Comp.T.CARD_H,
                        BackgroundTransparency = 0.04, BorderSizePixel = 0,
                        Position = UDim2.new(0, 0, 0, y), Size = UDim2.new(1, 0, 0, 30),
                        ClearTextOnFocus = false, Text = Notif.webhooks[name] or "",
                        PlaceholderText = placeholder, PlaceholderColor3 = Comp.T.FAINT,
                        Font = Enum.Font.Gotham, TextColor3 = Comp.T.TEXT,
                        TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
                }, webhookCard)
                Comp.corner(Comp.R.CONTROL, box)
                Comp.stroke(Comp.T.STROKE, 0.08, 1, box)
                Comp.mk("UIPadding", {
                        PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9),
                }, box)
                box.FocusLost:Connect(function()
                        Notif.webhooks[name] = tostring(box.Text or ""):gsub("^%s+", ""):gsub("%s+$", "")
                end)
                return box
        end

        webhookLabel("DISCORD WEBHOOK URL", 56)
        local discordInput = webhookInput("discordUrl", "https://discord.com/api/webhooks/...", 72)
        webhookLabel("TELEGRAM BOT TOKEN", 108)
        local telegramTokenInput = webhookInput("telegramToken", "123456:bot-token", 124)
        webhookLabel("TELEGRAM CHAT ID", 160)
        local telegramChatInput = webhookInput("telegramChatId", "Chat ID or @channel", 176)
        webhookLabel("IMAGE URL  /  OPTIONAL OVERRIDE", 212)
        local webhookImageInput = webhookInput("imageUrl", "Direct HTTPS image link (catalog image used by default)", 228)

        local discordToggle = Comp.mk("TextButton", {
                Name = "DiscordDeliveryToggle", AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD_H, BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 268), Size = UDim2.new(0.5, -5, 0, 30),
                Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = Comp.T.MUTED,
                Text = "DISCORD  /  OFF",
        }, webhookCard)
        Comp.corner(Comp.R.CONTROL, discordToggle)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, discordToggle)
        local telegramToggle = Comp.mk("TextButton", {
                Name = "TelegramDeliveryToggle", AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD_H, BorderSizePixel = 0,
                Position = UDim2.new(0.5, 5, 0, 268), Size = UDim2.new(0.5, -5, 0, 30),
                Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = Comp.T.MUTED,
                Text = "TELEGRAM  /  OFF",
        }, webhookCard)
        Comp.corner(Comp.R.CONTROL, telegramToggle)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, telegramToggle)

        local function refreshWebhookControls()
                local d = Notif.webhooks.discordEnabled == true
                local t = Notif.webhooks.telegramEnabled == true
                discordToggle.Text = d and "DISCORD  /  ON" or "DISCORD  /  OFF"
                telegramToggle.Text = t and "TELEGRAM  /  ON" or "TELEGRAM  /  OFF"
                discordToggle.TextColor3 = d and Comp.T.GOOD or Comp.T.MUTED
                telegramToggle.TextColor3 = t and Comp.T.GOOD or Comp.T.MUTED
                discordToggle.BackgroundColor3 = d and Comp.T.SURFACE or Comp.T.CARD_H
                telegramToggle.BackgroundColor3 = t and Comp.T.SURFACE or Comp.T.CARD_H
        end
        discordToggle.Activated:Connect(function()
                Notif.webhooks.discordEnabled = not Notif.webhooks.discordEnabled
                refreshWebhookControls()
        end)
        telegramToggle.Activated:Connect(function()
                Notif.webhooks.telegramEnabled = not Notif.webhooks.telegramEnabled
                refreshWebhookControls()
        end)
        refreshWebhookControls()

        local testWebhookButton = Comp.mk("TextButton", {
                Name = "TestWebhook", AutoButtonColor = false,
                BackgroundColor3 = Comp.accent(), BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 308), Size = UDim2.new(0, 132, 0, 30),
                Font = Enum.Font.GothamBold, Text = "SEND TEST ALERT",
                TextColor3 = Comp.T.WHITE, TextSize = 10,
        }, webhookCard)
        Comp.corner(Comp.R.CONTROL, testWebhookButton)
        Comp.stroke(Comp.accent(), 0.10, 1, testWebhookButton)
        local webhookStatus = Comp.mk("TextLabel", {
                Name = "WebhookStatus", BackgroundTransparency = 1,
                Position = UDim2.new(0, 0, 0, 346), Size = UDim2.new(1, 0, 0, 30),
                Font = Enum.Font.GothamMedium, Text = Notif.webhooks.lastStatus or "External delivery is off.",
                TextColor3 = Comp.T.MUTED, TextSize = 10, TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
        }, webhookCard)
        Pages.webhookStatusLabel = webhookStatus

        local function syncWebhookInputs()
                Notif.webhooks.discordUrl = tostring(discordInput.Text or ""):gsub("^%s+", ""):gsub("%s+$", "")
                Notif.webhooks.telegramToken = tostring(telegramTokenInput.Text or ""):gsub("^%s+", ""):gsub("%s+$", "")
                Notif.webhooks.telegramChatId = tostring(telegramChatInput.Text or ""):gsub("^%s+", ""):gsub("%s+$", "")
                Notif.webhooks.imageUrl = tostring(webhookImageInput.Text or ""):gsub("^%s+", ""):gsub("%s+$", "")
        end
        testWebhookButton.Activated:Connect(function()
                syncWebhookInputs()
                webhookStatus.Text = "Preparing rich test notification..."
                webhookStatus.TextColor3 = Comp.T.MUTED
                task.spawn(function()
                        local ok, message = Notif.deliverWebhook({
                                name = "ZENX test notification", tier = 5,
                                location = "Webhook test", time = os.date("%H:%M:%S"),
                                image = Cat.LIST[1] and Cat.LIST[1].image,
                        }, true)
                        Main.toast(message, ok and "success" or "error")
                end)
        end)

        local historyHeader = Comp.mk("Frame", {
                Name = "HistoryHeader", BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 13,
        }, scroll)
        Comp.mk("TextLabel", {
                BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 1),
                Size = UDim2.new(1, -112, 1, -2),
                Font = Enum.Font.GothamMedium, Text = "Notification history",
                TextColor3 = Comp.T.TEXT, TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, historyHeader)
        local clearBtn = Comp.mk("TextButton", {
                Name = "ClearHistory", AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD_H, BorderSizePixel = 0,
                AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0),
                Size = UDim2.fromOffset(104, 28), Text = "Clear history",
                Font = Enum.Font.GothamMedium, TextColor3 = Comp.T.MUTED, TextSize = 11,
        }, historyHeader)
        Comp.corner(10, clearBtn)
        Comp.stroke(Comp.T.STROKE, 0.20, 1, clearBtn)
        clearBtn.Activated:Connect(function()
                Notif.HISTORY = {}
                Pages.buildNotifier()
                Main.toast("Notification history cleared", "info")
        end)

        if #Notif.HISTORY == 0 then
                local empty = Comp.createCard(scroll, 88, 14)
                empty.Name = "HistoryEmpty"
                local historyDot = Comp.mk("Frame", {
                        Name = "HistoryDot", BackgroundColor3 = Comp.T.FAINT,
                        BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0),
                        Position = UDim2.new(0.5, 0, 0, 14), Size = UDim2.fromOffset(7, 7),
                }, empty)
                Comp.corner(4, historyDot)
                Comp.mk("TextLabel", {
                        Name = "HistoryEmptyText", BackgroundTransparency = 1,
                        Position = UDim2.new(0, 8, 0, 39), Size = UDim2.new(1, -16, 0, 22),
                        Font = Enum.Font.Gotham, Text = "No alerts yet. New T3–T5 spawns will appear here.",
                        TextColor3 = Comp.T.MUTED, TextSize = 11,
                        TextXAlignment = Enum.TextXAlignment.Center,
                }, empty)
        else
                for i = 1, #Notif.HISTORY do
                        Comp.createNotification(scroll, Notif.HISTORY[i]).LayoutOrder = 13 + i
                end
        end
end

--]] PAGE 5 · SERVER FINDER -----------------------------------------------------------
ServerFinder.servers = ServerFinder.servers or {}
ServerFinder.loading = false
ServerFinder.lastFetch = ServerFinder.lastFetch or 0
ServerFinder.maxPages = 5
ServerFinder.minPlayers = 0
ServerFinder.maxPlayersAllowed = 1
ServerFinder.skipCurrent = true
ServerFinder.autoEnabled = false
ServerFinder.autoThread = nil
ServerFinder.lastError = nil
ServerFinder.pending = false
ServerFinder.pendingServerId = nil
ServerFinder.pendingJobId = nil

function ServerFinder.refresh(force)
        if ServerFinder.loading then return nil, "A server scan is already running" end
        if not force and ServerFinder.lastFetch > 0 and os.clock() - ServerFinder.lastFetch < 8 then
                return ServerFinder.servers, "Please wait a few seconds before refreshing again"
        end

        ServerFinder.loading = true
        ServerFinder.lastFetch = os.clock()

        local okScan, collectedOrError = pcall(function()
                local collected, cursor = {}, nil
                for _ = 1, ServerFinder.maxPages do
                        local url = string.format(
                                "https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100",
                                game.PlaceId
                        )
                        if cursor and cursor ~= "" then
                                url = url .. "&cursor=" .. HttpService:UrlEncode(cursor)
                        end

                        local body, status, err = Utils.httpRequest("GET", url, nil, true)
                        if type(body) ~= "string" or status < 200 or status >= 300 then
                                error("Server list request failed (HTTP " .. tostring(status) .. ")"
                                        .. (err and (": " .. tostring(err)) or ""))
                        end

                        local data = HttpService:JSONDecode(body)
                        if type(data) ~= "table" or type(data.data) ~= "table" then
                                error("Roblox returned an invalid server-list response")
                        end

                        for _, server in ipairs(data.data) do
                                if type(server) == "table" then
                                        local playing = tonumber(server.playing)
                                        local maximum = tonumber(server.maxPlayers)
                                        local id = type(server.id) == "string" and server.id or nil
                                        if id and playing and maximum and maximum > 0 then
                                                local isCurrent = id == game.JobId
                                                if playing < maximum and playing >= ServerFinder.minPlayers
                                                        and playing <= ServerFinder.maxPlayersAllowed
                                                        and (not ServerFinder.skipCurrent or not isCurrent) then
                                                        table.insert(collected, {
                                                                id = id, playing = playing, maxPlayers = maximum,
                                                        })
                                                end
                                        end
                                end
                        end

                        cursor = data.nextPageCursor
                        if not cursor or cursor == "" then break end
                end

                table.sort(collected, function(a, b)
                        if a.playing ~= b.playing then return a.playing < b.playing end
                        if a.maxPlayers ~= b.maxPlayers then return a.maxPlayers < b.maxPlayers end
                        return a.id < b.id
                end)
                return collected
        end)

        ServerFinder.loading = false
        if not okScan then
                local message = "Server scan failed: " .. tostring(collectedOrError)
                return nil, message
        end

        ServerFinder.servers = collectedOrError
        if #ServerFinder.servers == 0 then
                return ServerFinder.servers, "No matching public servers were found"
        end
        return ServerFinder.servers, nil
end

function ServerFinder.join(server)
        if type(server) ~= "table" or type(server.id) ~= "string" or server.id == "" then
                return false, "Invalid server selection"
        end
        if server.id == game.JobId then return false, "You are already in that server" end
        if ServerFinder.pending then return false, "A teleport is already pending" end

        -- TeleportToPlaceInstance is deprecated, but it remains the documented
        -- client-side method for joining a known public JobId. TeleportAsync is
        -- server-only and cannot be substituted from this client-only script.
        ServerFinder.pending = true
        ServerFinder.pendingServerId = server.id
        ServerFinder.pendingJobId = game.JobId
        ServerFinder.lastError = nil

        local ok, err = pcall(function()
                TeleportService:TeleportToPlaceInstance(game.PlaceId, server.id, LocalPlayer)
        end)
        if not ok then
                ServerFinder.pending = false
                ServerFinder.pendingServerId = nil
                ServerFinder.lastError = "Teleport call rejected: " .. tostring(err)
                return false, ServerFinder.lastError
        end

        -- A successful pcall only means the request was issued. Roblox can
        -- still reject it asynchronously through TeleportInitFailed.
        schedule(35, function()
                if ServerFinder.pending
                        and ServerFinder.pendingServerId == server.id
                        and ServerFinder.pendingJobId == game.JobId then
                        ServerFinder.pending = false
                        ServerFinder.pendingServerId = nil
                        ServerFinder.lastError = "No teleport transition was detected. The server may have closed, filled, or stopped accepting joins. Scan again and choose another public server."
                        if Pages.serverStatusLabel and Pages.serverStatusLabel.Parent then
                                Pages.serverStatusLabel.Text = ServerFinder.lastError
                                Pages.serverStatusLabel.TextColor3 = Comp.T.WARN
                        end
                        Main.toast("Teleport did not complete. Try another server.", "error")
                end
        end)
        return true, "Teleport initiated · waiting for Roblox"
end

function ServerFinder.setAuto(enabled)
        enabled = enabled == true
        if enabled == ServerFinder.autoEnabled then return end
        ServerFinder.autoEnabled = enabled
        if not enabled then
                if ServerFinder.autoThread then
                        pcall(task.cancel, ServerFinder.autoThread)
                        ServerFinder.autoThread = nil
                end
                if Pages.serverStatusLabel and Pages.serverStatusLabel.Parent then
                        Pages.serverStatusLabel.Text = "Auto hop stopped."
                        Pages.serverStatusLabel.TextColor3 = Comp.T.MUTED
                end
                if Pages.updateServerAutoButton then Pages.updateServerAutoButton() end
                return
        end

        if Pages.updateServerAutoButton then Pages.updateServerAutoButton() end
        ServerFinder.autoThread = task.spawn(function()
                while alive and ServerFinder.autoEnabled do
                        local currentCount = #Players:GetPlayers()
                        local targetLimit = math.clamp(math.floor(tonumber(ServerFinder.maxPlayersAllowed) or 1), 0, 100)
                        if currentCount <= targetLimit then
                                if Pages.serverStatusLabel and Pages.serverStatusLabel.Parent then
                                        Pages.serverStatusLabel.Text = ("Target met · current server %d / max %d players"):format(currentCount, targetLimit)
                                        Pages.serverStatusLabel.TextColor3 = Comp.T.GOOD
                                end
                                task.wait(5)
                        else
                                if Pages.serverStatusLabel and Pages.serverStatusLabel.Parent then
                                        Pages.serverStatusLabel.Text = ("Finding a public server with %d or fewer players..."):format(targetLimit)
                                        Pages.serverStatusLabel.TextColor3 = Comp.T.MUTED
                                end
                                local servers, err = ServerFinder.refresh(true)
                                if servers and #servers > 0 then
                                        local target = servers[1]
                                        if target.playing < currentCount then
                                                local ok, message = ServerFinder.join(target)
                                                if ok then
                                                        ServerFinder.autoEnabled = false
                                                        if Pages.serverStatusLabel and Pages.serverStatusLabel.Parent then
                                                                Pages.serverStatusLabel.Text = ("Teleport requested · target %d/%d players"):format(target.playing, target.maxPlayers)
                                                                Pages.serverStatusLabel.TextColor3 = Comp.T.GOOD
                                                        end
                                                        Main.toast("Auto hop: " .. message, "success")
                                                        break
                                                else
                                                        ServerFinder.lastError = message
                                                end
                                        else
                                                ServerFinder.lastError = "No result has fewer players than this server"
                                        end
                                else
                                        ServerFinder.lastError = err or "No matching servers found"
                                end
                                if Pages.serverStatusLabel and Pages.serverStatusLabel.Parent then
                                        Pages.serverStatusLabel.Text = tostring(ServerFinder.lastError or "No target yet") .. " · retrying"
                                        Pages.serverStatusLabel.TextColor3 = Comp.T.WARN
                                end
                                task.wait(12)
                        end
                end
                ServerFinder.autoThread = nil
                if Pages.updateServerAutoButton then Pages.updateServerAutoButton() end
        end)
end

function Pages.buildServer()
        local scroll = Shell.PAGE_DEFS[5].scroll
        for _, child in ipairs(scroll:GetChildren()) do
                if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then child:Destroy() end
        end

        Comp.createSectionHeader(scroll, "Public server finder",
                "Choose a population limit and hop to a lower-population public server", 1)

        local actionCard = Comp.createCard(scroll, 124, 2)
        actionCard.Name = "ServerFinderActions"
        Comp.mk("TextLabel", {
                Name = "ThresholdLabel", BackgroundTransparency = 1,
                Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(0.68, -8, 0, 28),
                Font = Enum.Font.GothamMedium, Text = "Max players in target server",
                TextColor3 = Comp.T.TEXT, TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, actionCard)
        local maxBox = Comp.mk("TextBox", {
                Name = "MaxPlayersAllowed", BackgroundColor3 = Comp.T.CARD_H,
                BorderSizePixel = 0, Position = UDim2.new(0.70, 0, 0, 0),
                Size = UDim2.new(0.30, 0, 0, 28),
                Font = Enum.Font.GothamBold, Text = tostring(ServerFinder.maxPlayersAllowed),
                PlaceholderText = "0–100", TextColor3 = Comp.T.TEXT, TextSize = 12,
                ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Center,
        }, actionCard)
        Comp.corner(Comp.R.CONTROL, maxBox)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, maxBox)
        maxBox.FocusLost:Connect(function()
                local value = tonumber(maxBox.Text)
                if not value then value = 1 end
                value = math.clamp(math.floor(value), 0, 100)
                ServerFinder.maxPlayersAllowed = value
                maxBox.Text = tostring(value)
                ServerFinder.lastFetch = 0
                ServerFinder.servers = {}
                if Pages.serverStatusLabel and Pages.serverStatusLabel.Parent then
                        Pages.serverStatusLabel.Text = ("Target server limit: %d players · current server: %d"):format(value, #Players:GetPlayers())
                end
        end)

        local refreshButton = Comp.mk("TextButton", {
                Name = "RefreshServers", AutoButtonColor = false,
                BackgroundColor3 = Comp.accent(), BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 38), Size = UDim2.new(0.5, -5, 0, 32),
                Font = Enum.Font.GothamBold, Text = ServerFinder.loading and "SCANNING..." or "SCAN PUBLIC SERVERS",
                TextColor3 = Comp.T.WHITE, TextSize = 10,
                Active = not ServerFinder.loading,
        }, actionCard)
        Comp.corner(Comp.R.CONTROL, refreshButton)
        local joinLowest = Comp.mk("TextButton", {
                Name = "JoinLowest", AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD_H, BorderSizePixel = 0,
                Position = UDim2.new(0.5, 5, 0, 38), Size = UDim2.new(0.5, -5, 0, 32),
                Font = Enum.Font.GothamBold, Text = "HOP TO LOWEST",
                TextColor3 = Comp.T.TEXT, TextSize = 10,
                Active = #ServerFinder.servers > 0,
        }, actionCard)
        Comp.corner(Comp.R.CONTROL, joinLowest)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, joinLowest)

        local autoButton = Comp.mk("TextButton", {
                Name = "AutoHop", AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD_H, BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 78), Size = UDim2.new(1, 0, 0, 30),
                Font = Enum.Font.GothamBold,
                Text = ServerFinder.autoEnabled and "AUTO HOP  /  ON" or "AUTO HOP  /  OFF",
                TextColor3 = ServerFinder.autoEnabled and Comp.T.GOOD or Comp.T.MUTED,
                TextSize = 10,
        }, actionCard)
        Comp.corner(Comp.R.CONTROL, autoButton)
        Comp.stroke(Comp.T.STROKE, 0.08, 1, autoButton)
        Pages.serverAutoButton = autoButton
        Pages.updateServerAutoButton = function()
                if not autoButton.Parent then return end
                autoButton.Text = ServerFinder.autoEnabled and "AUTO HOP  /  ON" or "AUTO HOP  /  OFF"
                autoButton.TextColor3 = ServerFinder.autoEnabled and Comp.T.GOOD or Comp.T.MUTED
                autoButton.BackgroundColor3 = ServerFinder.autoEnabled and Comp.T.SURFACE or Comp.T.CARD_H
        end
        autoButton.Activated:Connect(function()
                ServerFinder.setAuto(not ServerFinder.autoEnabled)
        end)

        local statusCard = Comp.createCard(scroll, 62, 3)
        statusCard.Name = "ServerFinderStatus"
        local currentCount = #Players:GetPlayers()
        local statusText = ServerFinder.pending and "Teleport initiated · waiting for Roblox..."
                or (ServerFinder.loading and "Scanning public servers..."
                or (#ServerFinder.servers > 0 and (tostring(#ServerFinder.servers) .. " matching servers cached")
                or ("Current server: " .. tostring(currentCount) .. " players · target: " .. tostring(ServerFinder.maxPlayersAllowed))))
        if ServerFinder.lastError then statusText = ServerFinder.lastError end
        local statusLabel = Comp.mk("TextLabel", {
                Name = "ServerStatus", BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 24), Font = Enum.Font.GothamMedium,
                Text = statusText, TextColor3 = ServerFinder.lastError and Comp.T.WARN or Comp.T.MUTED,
                TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
        }, statusCard)
        Pages.serverStatusLabel = statusLabel
        Comp.mk("TextLabel", {
                Name = "ServerFinderNote", BackgroundTransparency = 1,
                Position = UDim2.new(0, 0, 0, 28), Size = UDim2.new(1, 0, 0, 14),
                Font = Enum.Font.Gotham, Text = "Public servers only · current server excluded · auto hop stops after a teleport request",
                TextColor3 = Comp.T.FAINT, TextSize = 9, TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, statusCard)

        Comp.createSectionHeader(scroll, "Matching servers",
                "Sorted from lowest to highest population", 4)
        if #ServerFinder.servers == 0 then
                local empty = Comp.createCard(scroll, 70, 5)
                Comp.mk("TextLabel", {
                        BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, 0),
                        Font = Enum.Font.Gotham, Text = "No server results yet. Scan public servers to begin.",
                        TextColor3 = Comp.T.MUTED, TextSize = 11, TextWrapped = true,
                        TextXAlignment = Enum.TextXAlignment.Center,
                }, empty)
        else
                for i = 1, math.min(8, #ServerFinder.servers) do
                        local server = ServerFinder.servers[i]
                        local row = Comp.createCard(scroll, 58, 4 + i)
                        row.Name = "ServerResult_" .. tostring(i)
                        Comp.mk("TextLabel", {
                                Name = "ServerName", BackgroundTransparency = 1,
                                Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(0.58, -4, 0, 18),
                                Font = Enum.Font.GothamMedium, Text = "Server " .. tostring(i),
                                TextColor3 = Comp.T.TEXT, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left,
                        }, row)
                        Comp.mk("TextLabel", {
                                Name = "ServerId", BackgroundTransparency = 1,
                                Position = UDim2.new(0, 0, 0, 22), Size = UDim2.new(0.68, -4, 0, 14),
                                Font = Enum.Font.Code, Text = "ID: " .. string.sub(server.id, 1, 12) .. "...",
                                TextColor3 = Comp.T.FAINT, TextSize = 9, TextXAlignment = Enum.TextXAlignment.Left,
                        }, row)
                        Comp.mk("TextLabel", {
                                Name = "PlayerCount", BackgroundTransparency = 1,
                                AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -84, 0, 2),
                                Size = UDim2.new(0, 76, 0, 18), Font = Enum.Font.GothamMedium,
                                Text = tostring(server.playing) .. "/" .. tostring(server.maxPlayers),
                                TextColor3 = Comp.T.GOOD, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right,
                        }, row)
                        local joinButton = Comp.mk("TextButton", {
                                Name = "JoinServer", AutoButtonColor = false,
                                BackgroundColor3 = Comp.T.CARD_H, BorderSizePixel = 0,
                                AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
                                Size = UDim2.fromOffset(70, 32), Font = Enum.Font.GothamBold,
                                Text = "JOIN", TextColor3 = Comp.T.TEXT, TextSize = 10,
                        }, row)
                        Comp.corner(Comp.R.CONTROL, joinButton)
                        Comp.stroke(Comp.T.STROKE, 0.08, 1, joinButton)
                        joinButton.Activated:Connect(function()
                                local ok, message = ServerFinder.join(server)
                                Main.toast(message, ok and "success" or "error")
                        end)
                end
        end

        refreshButton.Activated:Connect(function()
                if ServerFinder.loading then return end
                ServerFinder.lastError = nil
                if statusLabel and statusLabel.Parent then
                        statusLabel.Text = "Scanning public servers..."
                        statusLabel.TextColor3 = Comp.T.MUTED
                end
                task.spawn(function()
                        local servers, err = ServerFinder.refresh()
                        ServerFinder.lastError = err
                        if Shell.activePage == "server" and alive then pcall(Pages.buildServer) end
                        if err then Main.toast(err, "error")
                        else Main.toast(tostring(#(servers or {})) .. " matching public servers loaded", "success") end
                end)
        end)
        joinLowest.Activated:Connect(function()
                local target = ServerFinder.servers[1]
                if not target then
                        Main.toast("Scan for matching public servers first", "info")
                        return
                end
                local ok, message = ServerFinder.join(target)
                Main.toast(message, ok and "success" or "error")
        end)
end

--]] PAGE 6 · SETTINGS ---------------------------------------------------------------
function Pages.buildSettings()
        local scroll = Shell.PAGE_DEFS[6].scroll
        for _, c in ipairs(scroll:GetChildren()) do
                if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then c:Destroy() end
        end

        Comp.createSectionHeader(scroll, "Appearance", "Dark glass · charcoal · silver · signal orange", 1)
        local themeCard = Comp.createCard(scroll, 58, 2)
        local themeLabel = Comp.mk("TextLabel", {
                BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18),
                Font = Enum.Font.GothamMedium, Text = "Graphite and signal orange",
                TextColor3 = Comp.T.TEXT, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left,
        }, themeCard)
        Comp.mk("TextLabel", {
                BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, 22),
                Size = UDim2.new(1, 0, 0, 18), Font = Enum.Font.Gotham,
                Text = "Accent is fixed to orange for consistent active states.",
                TextColor3 = Comp.T.MUTED, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
        }, themeCard)
        local scaleSlider = Comp.createSlider(scroll, "uiScale", 0.75, 1.0, 0.05, "Window scale",
                function(v) return string.format("%.2fx", v) end)
        scaleSlider.row.LayoutOrder = 3
        local innerScaleSlider = Comp.createSlider(scroll, "contentScale", 0.96, 1.0, 0.01, "Content scale",
                function(v) return string.format("%.2fx", v) end)
        innerScaleSlider.row.LayoutOrder = 4
        if not Pages._settingsHooks then
                Pages._settingsHooks = true
                Comp.onConfigChanged("uiScale", function(v) Shell.applyScale(tonumber(v) or 1) end)
                Comp.onConfigChanged("contentScale", function(v) Shell.applyInnerScale(tonumber(v) or 1.0) end)
                Comp.onConfigChanged("blurEnabled", function(v) Shell.applyBlur(v == true) end)
                Comp.onConfigChanged("atmosphereEnabled", function(v)
                        if Shell.atmosphere then Shell.atmosphere.Visible = v == true end
                end)
        end
        Comp.createToggle(scroll, "blurEnabled", "Background blur", "Native Roblox blur behind the frosted glass overlay", 5)
                .row.LayoutOrder = 5
        Comp.createToggle(scroll, "animations", "Animations", "Restrained transitions and notification feedback", 6)
                .row.LayoutOrder = 6
        Comp.createToggle(scroll, "atmosphereEnabled", "Halftone atmosphere", "Subtle monochrome edge texture based on your reference image", 7)
                .row.LayoutOrder = 7

        Comp.createSectionHeader(scroll, "Notifications & Tracker (quick)", "Mirrors of the Notifier / Tracker pages", 8)
        Comp.createToggle(scroll, "notifEnabled", "Notifications", nil).row.LayoutOrder = 9
        Comp.createToggle(scroll, "notifSound", "Notification sound", nil).row.LayoutOrder = 10
        Comp.createToggle(scroll, "espGlobal", "Global ESP", nil).row.LayoutOrder = 11
        Comp.createToggle(scroll, "espShowName", "ESP vehicle name", nil).row.LayoutOrder = 12
        Comp.createToggle(scroll, "espShowDist", "ESP distance", nil).row.LayoutOrder = 13

        Comp.createSectionHeader(scroll, "General", "Data, config and window", 14)
        local actions = Comp.mk("Frame", {
                BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 15,
        }, scroll)
        local agl = Comp.mk("UIGridLayout", {
                CellSize = UDim2.new(0.5, -6, 0, 38), CellPadding = UDim2.new(0, 12, 0, 12),
        }, actions)
        agl.Parent = actions
        local mkBtn = function(text, primary, cb)
                local b = Comp.mk("TextButton", {
                        AutoButtonColor = false,
                        BackgroundColor3 = primary and Comp.accent() or Comp.T.CARD_H,
                        BorderSizePixel = 0, Text = text,
                        Font = Enum.Font.GothamMedium, TextColor3 = Comp.T.WHITE, TextSize = 11,
                }, actions)
                Comp.corner(8, b)
                Comp.stroke(primary and Comp.accent() or Comp.T.STROKE, 0.2, 1, b)
                Comp.hoverable(b, primary and Comp.accent() or Comp.T.CARD_H, Comp.T.CARD)
                b.MouseButton1Click:Connect(cb)
                return b
        end
        mkBtn("REFRESH GAME DATA", true, function()
                Main.refreshData(true)
                Main.toast("Game data re-synced", "success")
        end)
        mkBtn("RESET SETTINGS", false, function()
                Comp.createModal(Shell.content, {
                        title = "Reset all settings?",
                        rows = {{label = "Action", value = "Restore defaults + rebuild UI", color = Comp.T.WARN}},
                        buttons = {
                                {label = "RESET", primary = true, callback = function()
                                        Conf.reset()
                                        Main.rebuildUI()
                                        Main.toast("Settings reset to defaults", "success")
                                end},
                                {label = "CANCEL"},
                        },
                })
        end)

        -- Data-source statuses use a fixed right column for clean alignment.
        Comp.createSectionHeader(scroll, "Data Sources & Limitations", "What is live, and what is not available client-side", 16)
        local srcCard = Comp.createCard(scroll, 210, 17)
        local sources = {}
        table.insert(sources, {key = "profile", label = "PlayerProfile replica (stats / garage / economy)",
                value = Profile.isConnected() and "LIVE" or Profile.connectionState,
                color = Profile.isConnected() and Comp.T.GOOD or Comp.T.WARN})
        table.insert(sources, {key = "catalog", label = "Vehicles.Data (authoritative game catalog)",
                value = Cat.GameVehicles and (tostring(#Cat.LIST) .. " VEHICLES") or (tostring(#Cat.LIST) .. " FALLBACK"),
                color = Cat.GameVehicles and Comp.T.GOOD or Comp.T.WARN})
        table.insert(sources, {label = "Analytics.Networth (game's own formula)",
                value = Cat.GameNetworth and "LIVE" or "FALLBACK", color = Cat.GameNetworth and Comp.T.GOOD or Comp.T.WARN})
        table.insert(sources, {label = "Junkyards / JunkVehicle tag (live spawns)",
                value = "LIVE (CollectionService)", color = Comp.T.GOOD})
        table.insert(sources, {label = "Config persistence (writefile)",
                value = HAS_WRITEFILE and "SAVED" or "SESSION ONLY", color = HAS_WRITEFILE and Comp.T.GOOD or Comp.T.WARN})
        table.insert(sources, {label = "Lifetime money earned/spent, cars bought",
                value = "UNAVAILABLE — server analytics only", color = Comp.T.WARN})
        local sourceLayout = Comp.mk("UIListLayout", {
                Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder,
        }, srcCard)
        Pages.sourceStatusLabels = {}
        for i = 1, #sources do
                local r = sources[i]
                local row = Comp.mk("Frame", {
                        Name = "SourceStatusRow", BackgroundTransparency = 1,
                        Size = UDim2.new(1, 0, 0, 25), LayoutOrder = i,
                }, srcCard)
                Comp.mk("TextLabel", {
                        Name = "SourceLabel", BackgroundTransparency = 1,
                        Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(0.68, -6, 1, 0),
                        Font = Enum.Font.Gotham, Text = r.label, TextWrapped = false,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                        TextColor3 = Comp.T.MUTED, TextSize = 11,
                        TextXAlignment = Enum.TextXAlignment.Left,
                }, row)
                local statusText = r.value
                if string.find(statusText, "UNAVAILABLE", 1, true) then statusText = "UNAVAILABLE"
                elseif string.find(statusText, "SESSION ONLY", 1, true) then statusText = "SESSION ONLY"
                elseif string.find(statusText, "LIVE", 1, true) then statusText = "LIVE"
                elseif string.find(statusText, "FALLBACK", 1, true) then statusText = "FALLBACK"
                elseif string.find(statusText, "CONNECTING", 1, true) then statusText = "CONNECTING" end
                local statusLabel = Comp.mk("TextLabel", {
                        Name = "SourceStatus", BackgroundTransparency = 1,
                        AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0),
                        Size = UDim2.new(0.32, 0, 1, 0),
                        Font = Enum.Font.GothamMedium, Text = statusText, TextWrapped = false,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                        TextColor3 = r.color, TextSize = 11,
                        TextXAlignment = Enum.TextXAlignment.Right,
                }, row)
                if r.key then Pages.sourceStatusLabels[r.key] = statusLabel end
        end
        Pages.refreshSourceStatuses = function()
                local labels = Pages.sourceStatusLabels or {}
                local profileLabel = labels.profile
                if profileLabel and profileLabel.Parent then
                        profileLabel.Text = Profile.isConnected() and "LIVE" or tostring(Profile.connectionState or "WAITING")
                        profileLabel.TextColor3 = Profile.isConnected() and Comp.T.GOOD or Comp.T.WARN
                end
                local catalogLabel = labels.catalog
                if catalogLabel and catalogLabel.Parent then
                        catalogLabel.Text = Cat.GameVehicles and (tostring(#Cat.LIST) .. " LIVE") or (tostring(#Cat.LIST) .. " FALLBACK")
                        catalogLabel.TextColor3 = Cat.GameVehicles and Comp.T.GOOD or Comp.T.WARN
                end
        end
        Pages.refreshSourceStatuses()
end
--]] BACKPACK TOOL INTEGRATION ------------------------------------------------------
Main.tool = nil

function Main.ensureTool()
        pcall(function()
                local backpack = LocalPlayer:FindFirstChild("Backpack")
                if not backpack then return end
                -- re-use our own tool if it already exists
                local existing = backpack:FindFirstChild("Car Tracker")
                if existing and existing:IsA("Tool") and existing:GetAttribute("ZCT_Marker") == true then
                        existing.TextureId = TOOL_TEXTURE_ID
                        Main.tool = existing
                        return
                end
                local charTool = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Car Tracker")
                if charTool and charTool:IsA("Tool") and charTool:GetAttribute("ZCT_Marker") == true then
                        charTool.TextureId = TOOL_TEXTURE_ID
                        Main.tool = charTool
                        return
                end
                local tool = Instance.new("Tool")
                tool.Name = "Car Tracker"
                tool.RequiresHandle = false
                tool.CanBeDropped = false
                tool.ToolTip = "ZENX Car Tracker — tap to open the mobile hub"
                tool:SetAttribute("ZCT_Marker", true)
                tool.TextureId = TOOL_TEXTURE_ID
                tool.Activated:Connect(function()
                        Shell.toggle()
                end)
                tool.Parent = backpack
                Main.tool = tool
        end)
end

--]] EVENT WIRING (all tracked, event-driven) ----------------------------------------
function Main.bindEvents()
        -- Roblox may reject a teleport after the initial API call returns.
        bind(TeleportService.TeleportInitFailed:Connect(function(player, result, errorMessage, targetPlaceId)
                if player ~= LocalPlayer then return end
                ServerFinder.pending = false
                ServerFinder.pendingServerId = nil
                local resultName = tostring(result)
                pcall(function() resultName = result.Name end)
                local detail = tostring(errorMessage or "No error details supplied")
                ServerFinder.lastError = ("Teleport failed (%s): %s"):format(resultName, detail)
                if Pages.serverStatusLabel and Pages.serverStatusLabel.Parent then
                        Pages.serverStatusLabel.Text = ServerFinder.lastError
                        Pages.serverStatusLabel.TextColor3 = Comp.T.WARN
                end
                Main.toast(ServerFinder.lastError, "error")
                warn("[ZENX] " .. ServerFinder.lastError .. " · PlaceId " .. tostring(targetPlaceId))
        end))

        -- live junkyard vehicles: the game's own tag lifecycle
        bind(CollectionService:GetInstanceAddedSignal("JunkVehicle"):Connect(function(model)
                schedule(0.4, function()
                        if alive then LiveV.register(model, true) end
                end)
        end))
        bind(CollectionService:GetInstanceRemovedSignal("JunkVehicle"):Connect(function(model)
                LiveV.unregister(model)
        end))

        -- respawn: keep GUI (ResetOnSpawn=false) and re-seat the tool
        bind(Players.LocalPlayer.CharacterAdded:Connect(function()
                task.wait(0.5)
                if alive then Main.ensureTool() end
        end))

        -- keybinds
        bind(UserInputService.InputBegan:Connect(function(input, gameProcessed)
                if gameProcessed then return end
                if input.KeyCode == Enum.KeyCode.P or input.KeyCode == Enum.KeyCode.RightShift then
                        Shell.toggle()
                elseif input.KeyCode == Enum.KeyCode.Escape then
                        if Shell.isOpen() then Shell.close() end
                end
        end))

        -- responsiveness
        local cameraViewportConn = nil
        local function bindCameraViewport()
                if cameraViewportConn then
                        pcall(function() cameraViewportConn:Disconnect() end)
                        cameraViewportConn = nil
                end
                local camera = Workspace.CurrentCamera
                if camera then
                        cameraViewportConn = bind(camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
                                Shell.checkViewport()
                                Shell.applyNotifPosition()
                        end))
                end
                Shell.checkViewport()
                Shell.applyNotifPosition()
        end
        bind(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCameraViewport))
        bindCameraViewport()
end

--]] CONTROLLED REFRESH LOOP (single heartbeat driver) ---------------------------------
Main.timers = {clock = 0, data = 0, scan = 0, esp = 0, tpStatus = 0}
Main.dataDirty = false

function Main.markDataDirty()
        Main.dataDirty = true
end

function Main.refreshData(force, skipWorldScan)
        Profile.trackMoney()
        Shell.refreshHeaderStats()
        if Pages.refreshSourceStatuses then Pages.refreshSourceStatuses() end
        if not skipWorldScan then LiveV.rescan() end
        if force then Main.dataDirty = true end
        if Main.dataDirty then
                Main.dataDirty = false
                if Shell.isOpen() then
                        if Shell.activePage == "dashboard" and Pages.refreshDashboard then
                                pcall(Pages.refreshDashboard)
                                local featured = Shell.PAGE_DEFS[1] and Shell.PAGE_DEFS[1].scroll
                                        and Shell.PAGE_DEFS[1].scroll:FindFirstChild("Featured")
                                if featured then pcall(Pages.renderFeatured, featured) end
                        end
                        if Shell.activePage == "teleport" and Pages.refreshTeleportStatuses then
                                pcall(Pages.refreshTeleportStatuses)
                        end
                end
        end
end

function Main.toast(message, kind)
        Comp.createToast(message, kind)
end

function Main.heartbeat(dt)
        if LOOPS_STOP then return end
        local T = Main.timers
        T.clock = T.clock + dt
        T.data = T.data + dt
        T.scan = T.scan + dt
        T.esp = T.esp + dt
        T.tpStatus = T.tpStatus + dt

        if T.clock >= 1 then
                T.clock = 0
                -- Reserved for future lightweight status refreshes; no clock clutter in the header.
        end
        if T.scan >= 1 then
                T.scan = 0
                local needScan = CONFIG.notifEnabled == true
                        or CONFIG.espGlobal == true
                        or Shell.isOpen()
                if needScan then
                        LiveV.rescan()
                        Main.refreshData(false, true)
                end
                if Shell.isOpen() and Shell.activePage == "tracker" then
                        pcall(Pages.refreshTrackerCounts)
                end
        end
        if T.data >= 2 then
                T.data = 0
                if Shell.isOpen() then
                        Main.refreshData(true, true)
                end
        end
        if T.esp >= 0.25 then
                T.esp = 0
                if CONFIG.espGlobal == true or next(ESPSys.track) ~= nil then
                        ESPSys.update()
                end
        end
        if T.tpStatus >= 3 then
                T.tpStatus = 0
                if Shell.isOpen() and Shell.activePage == "teleport" and Pages.refreshTeleportStatuses then
                        pcall(Pages.refreshTeleportStatuses)
                end
        end
end

--]] UI REBUILD (accent change / reset) -----------------------------------------------
function Main.rebuildUI()
        clearShellConnections()
        Shell.destroyMiniPill()
        pcall(function()
                if Shell.gui then Shell.gui:Destroy() end
                if Shell.toastGui then Shell.toastGui:Destroy() end
                if Shell.notifGui then Shell.notifGui:Destroy() end
        end)
        -- drop stale references so Shell.build() re-creates them cleanly
        -- (a destroyed pill/toast stack would otherwise stay invisible)
        Shell.pill = nil
        Shell.miniGui = nil
        Shell.toastGui, Shell.toastLayer = nil, nil
        Shell.notifGui, Shell.notifStack = nil, nil
        -- config-change callbacks registered by page builders point at the OLD
        -- (now destroyed) UI: drop them so pages re-register fresh ones on build
        Comp.onChange = {}
        Comp.onChangeKeys = {}
        Comp._accentHooked = nil
        Pages._teleportHooks = nil
        Pages._teleportScrollHook = nil
        Pages._notifierHooks = nil
        Pages._settingsHooks = nil
        Shell.gui = nil
        Shell.root = nil
        Shell.scale = nil
        Shell.sidebar = nil
        Shell.navButtons = {}
        Shell.pageScrolls = {}
        Shell.activePage = nil
        Pages.vehicleCards = {}
        Shell.build()
        Shell.show()
end

--]] CLEANUP ----------------------------------------------------------------------------
local function cleanup()
        ServerFinder.autoEnabled = false
        if ServerFinder.autoThread then
                pcall(task.cancel, ServerFinder.autoThread)
                ServerFinder.autoThread = nil
        end
        if not alive then return end
        alive = false
        LOOPS_STOP = true
        clearShellConnections()
        Shell.destroyMiniPill()
        for i = #CONNS, 1, -1 do
                pcall(function() CONNS[i]:Disconnect() end)
                table.remove(CONNS, i)
        end
        for thread in pairs(TASKS) do
                pcall(function() task.cancel(thread) end)
                TASKS[thread] = nil
        end
        ESPSys.clearAll()
        pcall(function()
                for _, name in ipairs({"ZCT_Hub", "ZCT_Toasts", "ZCT_Notifs", "ZCT_Mini"}) do
                        local g = PlayerGui:FindFirstChild(name)
                        if g then g:Destroy() end
                end
        end)
        pcall(function()
                for _, s in ipairs(PlayerGui:GetChildren()) do
                        if s.Name == "ZCT_ESP" or s.Name == "ZCT_Sound" then s:Destroy() end
                end
        end)
        pcall(function()
                for _, d in ipairs(Workspace:GetDescendants()) do
                        if d.Name == "ZCT_ESP_HL" then d:Destroy() end
                end
        end)
        pcall(function()
                if Shell.blur then Shell.blur:Destroy() end
        end)
        pcall(function()
                if Main.tool then Main.tool:Destroy() end
        end)
        if genv.__ZENX_CAR_TRACKER_CLEANUP == cleanup then
                genv.__ZENX_CAR_TRACKER_CLEANUP = nil
        end
end
genv.__ZENX_CAR_TRACKER_CLEANUP = cleanup

--]] BOOT -------------------------------------------------------------------------------
local function boot()
        Conf.load()
        -- restore UI filter preferences persisted by the dropdowns
        Pages.teleportFilter.tier = tostring(CONFIG.teleTier or "all")
        Pages.teleportFilter.sort = tostring(CONFIG.teleSort or "tier")
        local savedLoc = CONFIG.teleLocation
        if type(savedLoc) == "string" then Pages.teleportFilter.location = savedLoc end

        -- register pages
        table.insert(Shell.PAGE_DEFS, {id = "dashboard", title = "Home", icon = "⌂", build = Pages.buildDashboard})
        table.insert(Shell.PAGE_DEFS, {id = "teleport", title = "Stock", icon = "↗", build = Pages.buildTeleport, rebuild = false})
        table.insert(Shell.PAGE_DEFS, {id = "tracker", title = "ESP", icon = "◎", build = Pages.buildTracker})
        table.insert(Shell.PAGE_DEFS, {id = "notifier", title = "Alerts", icon = "◉", build = Pages.buildNotifier})
        table.insert(Shell.PAGE_DEFS, {id = "server", title = "Server", icon = "", build = Pages.buildServer})
        table.insert(Shell.PAGE_DEFS, {id = "settings", title = "Settings", icon = "⚙", build = Pages.buildSettings})

        -- data layer first: profile replica binds fire immediately when already loaded
        Profile.connect()

        -- baseline scan BEFORE the UI build so the live-stock teleport grid
        -- has the real world set on first paint (no notifying on baseline)
        LiveV.rescan()

        Shell.build()
        Shell.checkViewport()
        Main.bindEvents()
        Main.ensureTool()

        bind(RunService.Heartbeat:Connect(function(dt)
                Main.heartbeat(dt)
        end))

        Shell.show()
        schedule(0.6, function()
                if alive then
                        local n = 0
                        for _ in pairs(LiveV.tracked) do n = n + 1 end
                        Comp.createToast(("ZENX ready · %d live junk vehicles"):format(n), "success")
                end
        end)
end

boot()

-- Re-execute safety: if the executor reloads this file, the old copy cleans itself.
-- (guard registered above as genv.__ZENX_CAR_TRACKER_CLEANUP)
