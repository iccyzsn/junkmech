--[=[
================================================================================
 ZENX CAR TRACKER — PREMIUM SCRIPT HUB  ·  v2.1.0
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

 v2.1: header MINIMIZE button collapses the hub into a floating pill
       (tap it or press P to expand); the window is draggable by its header;
 v2.2: the minimized pill is DRAGGABLE (position saved across sessions);
       vehicle card images get a bright showcase panel (bigger + brightened);
       header/stat-card proportions fixed; search debounce no longer drops
       keystrokes; UI rebuild no longer leaves a dead pill/toast stack.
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
local ESPSys, Notif, Comp, Shell, Pages, Main = {}, {}, {}, {}, {}, {}

local VERSION   = "2.2.0"
local BUILD     = "Junk Mechanics · PlaceId 70435795041539"
local CONFIG_FILE = "zct_config.json"

local CONNS = {}          -- every RBXScriptConnection, disconnected on cleanup
local LOOPS_STOP = false  -- set true by cleanup; loops exit
local alive = true

local function bind(conn)
        if conn then table.insert(CONNS, conn) end
        return conn
end
local function bindAll(list)
        for i = 1, #list do bind(list[i]) end
end

--]] CONFIG ---------------------------------------------------------------------
local CONFIG_DEFAULT = {
        -- interface
        uiScale         = 1,
        accent          = "violet",   -- violet | blue | crimson | emerald
        blurEnabled     = true,
        animations      = true,
        sidebarCollapsed= false,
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
        if not (HAS_WRITEFILE and HAS_READFILE) then return false end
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
                                Conf.merge(CONFIG, decoded)
                                -- sanitize critical numeric ranges
                                CONFIG.uiScale       = math.clamp(tonumber(CONFIG.uiScale) or 1, 0.75, 1.25)
                                CONFIG.espMaxDist    = math.clamp(tonumber(CONFIG.espMaxDist) or 2000, 200, 5000)
                                CONFIG.espMaxLabels  = math.clamp(tonumber(CONFIG.espMaxLabels) or 30, 5, 100)
                                CONFIG.notifDuration = math.clamp(tonumber(CONFIG.notifDuration) or 6, 2, 20)
                                CONFIG.notifMax      = math.clamp(tonumber(CONFIG.notifMax) or 4, 1, 10)
                        end
                end)
        end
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
                safeRequire(sharedData, {"Junk", "Junkyards"},     function(m) Cat.GameJunkyards = m end)
                safeRequire(sharedData, {"Vehicles", "TierColors"},function(m) Cat.GameTierColors = m end)
        end
end

-- Price straight from the game's own catalog when the module is reachable.
function Cat.price(entry)
        if entry then
                if Cat.GameVehicles then
                        local ok, v = pcall(function()
                                local d = Cat.GameVehicles[entry.name]
                                if type(d) == "table" and type(d.Price) == "number" then return d.Price end
                                return nil
                        end)
                        if ok and type(v) == "number" then return v end
                end
                return entry.price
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
--]] PROFILE — the game's own ReplicaService player profile ----------------------
Profile.replica     = nil
Profile.sources     = {}   -- human-readable list of what data sources are live
Profile.sessionMoneyBase = nil
Profile.moneyHistory = {last = nil, earned = 0, spent = 0}
Profile.connecting = false
Profile.connectionRegistered = false

function Profile.isConnected()
        return Profile.replica ~= nil
end

-- Wire the replica. OnNew fires immediately if the replica already exists.
function Profile.connect()
        if Profile.replica or Profile.connectionRegistered or Profile.connecting then
                return Profile.replica ~= nil or Profile.connectionRegistered
        end

        Profile.connecting = true
        task.spawn(function()
                -- Poll only for the presence of replicated modules; do not block
                -- UI boot on long WaitForChild chains during a fresh join.
                for attempt = 1, 30 do
                        if not alive or Profile.replica or Profile.connectionRegistered then break end
                        local ok, registered = pcall(function()
                                local RS = game:GetService("ReplicatedStorage")
                                local shared = RS:FindFirstChild("Shared")
                                local libs = shared and shared:FindFirstChild("Libs")
                                local data = shared and shared:FindFirstChild("Data")
                                local profiles = data and data:FindFirstChild("Profiles")
                                local replicaModule = libs and libs:FindFirstChild("ReplicaClient")
                                local schemaModule = profiles and profiles:FindFirstChild("PlayerProfileSchema")
                                if not (replicaModule and schemaModule) then return false end

                                local ReplicaClient = require(replicaModule)
                                local Schema = require(schemaModule)
                                if not (ReplicaClient and Schema and Schema.ReplicaToken)
                                        or type(ReplicaClient.OnNew) ~= "function" then
                                        return false
                                end

                                local connection = ReplicaClient.OnNew(Schema.ReplicaToken, function(replica)
                                        Profile.replica = replica
                                        table.insert(Profile.sources, "ReplicaClient profile (server-authoritative)")
                                        local function hook(path)
                                                pcall(function()
                                                        bind(replica:OnSet(path, function()
                                                                Main.markDataDirty()
                                                        end))
                                                end)
                                        end
                                        hook({"Economy"})
                                        hook({"Garage"})
                                        hook({"Trading"})
                                        hook({"Stats"})
                                        hook({"Profile"})
                                        local m = Profile.money()
                                        if m then Profile.moneyHistory.last = m end
                                        Main.markDataDirty()
                                end)
                                if connection then bind(connection) end
                                Profile.connectionRegistered = true
                                return true
                        end)
                        if ok and registered then break end
                        task.wait(2)
                end
                Profile.connecting = false
        end)
        return true
end

local function num(v)
        if type(v) == "number" and v == v then return v end
        return nil
end

function Profile.money()
        local r = Profile.replica
        if not r then return nil end
        local ok, v = pcall(function()
                local eco = r.Data and r.Data.Economy
                if type(eco) == "table" and type(eco.Money) == "number" then return eco.Money end
                return nil
        end)
        if ok then return v end
        return nil
end

function Profile.xp()
        local r = Profile.replica
        if not r then return nil end
        local ok, v = pcall(function()
                local p = r.Data and r.Data.Profile
                if type(p) == "table" then return num(p.XP) end
                return nil
        end)
        if ok then return v end
        return nil
end

function Profile.playTime()
        local r = Profile.replica
        if not r then return nil end
        local ok, v = pcall(function()
                local s = r.Data and r.Data.Stats
                if type(s) == "table" then return num(s.PlayTime) end
                return nil
        end)
        if ok then return v end
        return nil
end

function Profile.carsSold()
        local r = Profile.replica
        if not r then return nil end
        local ok, v = pcall(function()
                local s = r.Data and r.Data.Stats
                if type(s) == "table" then return num(s.CarsSold) end
                return nil
        end)
        if ok then return v end
        return nil
end

function Profile.studsDriven()
        local r = Profile.replica
        if not r then return nil end
        local ok, v = pcall(function()
                local s = r.Data and r.Data.Stats
                if type(s) == "table" then return num(s.StudsDriven) end
                return nil
        end)
        if ok then return v end
        return nil
end

function Profile.rank()
        local r = LocalPlayer:GetAttribute("Rank")
        if type(r) == "number" and r > 0 then return r end
        return nil
end

-- Owned vehicles: array of {entry, value, vehicleTable}
-- Returns nil ONLY when the garage data source is genuinely unavailable;
-- returns an empty array when the replica is live and you own nothing.
function Profile.ownedVehicles()
        local r = Profile.replica
        if not r then return nil end
        local out = {}
        local hasGarageData = false
        local ok = pcall(function()
                local garage = r.Data and r.Data.Garage
                if type(garage) ~= "table" then return end
                if type(garage.Vehicles) == "table" then hasGarageData = true end
                local list = garage.Vehicles
                if type(list) ~= "table" then return end
                for _, v in ipairs(list) do
                        if type(v) == "table" and v.IsTestDrive ~= true then
                                local vname = v.VehicleName
                                if type(vname) == "string" then
                                        local entry = Cat.byName[vname] or Cat.byNorm[Utils.norm(vname)]
                                        local value = nil
                                        if Cat.GamePricing then
                                                local ok2, val = pcall(function()
                                                        return Cat.GamePricing.ComputeStoredValue(vname, v)
                                                end)
                                                if ok2 and type(val) == "number" then value = val end
                                        end
                                        if value == nil and entry then value = entry.price end
                                        if entry then
                                                table.insert(out, {entry = entry, value = value or entry.price, data = v})
                                        end
                                end
                        end
                end
        end)
        if not ok or not hasGarageData then return nil end
        return out
end

function Profile.ownsAnything()
        local r = Profile.replica
        if not r then return false end
        local ok, has = pcall(function()
                local garage = r.Data and r.Data.Garage
                if type(garage) ~= "table" then return false end
                if type(garage.Vehicles) == "table" and #garage.Vehicles > 0 then return true end
                local cars = r.Data.Vehicles and r.Data.Vehicles.Cars
                if type(cars) == "table" then
                        for _ in pairs(cars) do return true end
                end
                return false
        end)
        if ok then return has end
        return false
end

function Profile.ownedGarages()
        local r = Profile.replica
        if not r then return nil end
        local ok, list = pcall(function()
                local garage = r.Data and r.Data.Garage
                if type(garage) ~= "table" then return nil end
                local owned = garage.OwnedGarages
                if type(owned) ~= "table" then return nil end
                local names = {}
                for key, flag in pairs(owned) do
                        if flag == true then table.insert(names, key) end
                end
                return names
        end)
        if ok then return list end
        return nil
end

function Profile.currentGarage()
        local r = Profile.replica
        if not r then return nil end
        local ok, v = pcall(function()
                local garage = r.Data and r.Data.Garage
                if type(garage) == "table" and type(garage.CurrentGarage) == "string" then
                        return garage.CurrentGarage
                end
                return nil
        end)
        if ok then return v end
        return nil
end

-- Net worth with the game's own Analytics.Networth module.
-- Returns { total, sources = {{key,name,value}, ...} } or nil when offline.
function Profile.netWorth()
        local r = Profile.replica
        if not r then return nil end
        local out = {total = 0, sources = {}}
        local ok = pcall(function()
                local data = r.Data
                if Cat.GameNetworth and Cat.GameNetworth.Sources then
                        for _, src in ipairs(Cat.GameNetworth.Sources) do
                                local ok2, val = pcall(function()
                                        return math.max(0, src.Compute(data))
                                end)
                                if ok2 and type(val) == "number" then
                                        out.total = out.total + val
                                        table.insert(out.sources, {key = src.Key, name = src.Name, value = val})
                                end
                        end
                        return
                end
                -- fallback (same weights, no Trade Tokens/Escrow): cash + vehicles + garages
                local cash = Profile.money() or 0
                local vehicles = Profile.ownedVehicles() or {}
                local vsum = 0
                for i = 1, #vehicles do vsum = vsum + vehicles[i].value end
                out.total = cash + vsum
                table.insert(out.sources, {key = "Cash", name = "Cash", value = cash})
                table.insert(out.sources, {key = "Vehicles", name = "Vehicles", value = vsum})
        end)
        if not ok then return nil end
        return out
end

-- Session money movement tracking (honest: labeled "session")
function Profile.trackMoney()
        local m = Profile.money()
        if m == nil then return end
        local h = Profile.moneyHistory
        if h.last ~= nil and m ~= h.last then
                local d = m - h.last
                if d > 0 then h.earned = h.earned + d else h.spent = h.spent - d end
                h.last = m
        elseif h.last == nil then
                h.last = m
        end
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
        if LiveV.tracked[model] then return end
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

        local dest = root.CFrame + Vector3.new(0, 5, 0)
        local function apply()
                char:PivotTo(dest)
                pcall(function()
                        for _, part in ipairs(char:GetDescendants()) do
                                if part:IsA("BasePart") then
                                        part.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
                                        part.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
                                end
                        end
                end)
        end
        apply()
        -- anti-rubberband: re-assert twice shortly after
        task.delay(0.25, function()
                if alive and model.Parent ~= nil and char.Parent ~= nil then apply() end
        end)
        task.delay(0.6, function()
                if alive and model.Parent ~= nil and char.Parent ~= nil then apply() end
        end)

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
        BG        = Color3.fromRGB(10, 7, 18),    -- deep black-violet window
        BG2       = Color3.fromRGB(8, 5, 15),      -- sidebar
        CARD      = Color3.fromRGB(18, 13, 32),   -- deep navy card
        CARD_H    = Color3.fromRGB(25, 17, 44),
        STROKE    = Color3.fromRGB(44, 33, 70),
        SHOWCASE  = Color3.fromRGB(38, 26, 64),   -- bright panel behind vehicle renders
        TEXT      = Color3.fromRGB(235, 231, 247),
        MUTED     = Color3.fromRGB(141, 132, 165),
        FAINT     = Color3.fromRGB(95, 88, 118),
        GOOD      = Color3.fromRGB(52, 211, 153),
        BAD       = Color3.fromRGB(248, 113, 113),
        WARN      = Color3.fromRGB(250, 204, 21),
        WHITE     = Color3.fromRGB(255, 255, 255),
        ACCENTS = {
                violet  = {Color3.fromRGB(139, 92, 246),  Color3.fromRGB(167, 139, 250)},
                blue    = {Color3.fromRGB(59, 130, 246),  Color3.fromRGB(96, 165, 250)},
                crimson = {Color3.fromRGB(225, 29, 72),   Color3.fromRGB(251, 113, 133)},
                emerald = {Color3.fromRGB(16, 185, 129),  Color3.fromRGB(52, 211, 153)},
        },
}
function Comp.accent()
        local a = Comp.T.ACCENTS[CONFIG.accent] or Comp.T.ACCENTS.violet
        return a[1], a[2]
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
        return Comp.mk("UICorner", {CornerRadius = UDim.new(0, r or 10)}, parent)
end
function Comp.stroke(color, transparency, thickness, parent)
        return Comp.mk("UIStroke", {
                Color = color or Comp.T.STROKE,
                Transparency = transparency or 0,
                Thickness = thickness or 1,
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        }, parent)
end
function Comp.padding(px, parent)
        return Comp.mk("UIPadding", {
                PaddingTop = UDim.new(0, px), PaddingBottom = UDim.new(0, px),
                PaddingLeft = UDim.new(0, px), PaddingRight = UDim.new(0, px),
        }, parent)
end
function Comp.gradient(c1, c2, rot, parent)
        return Comp.mk("UIGradient", {
                Color = ColorSequence.new(c1, c2), Rotation = rot or 90,
        }, parent)
end
function Comp.hoverable(frame, normalColor, hoverColor)
        frame.BackgroundColor3 = normalColor
        frame.MouseEnter:Connect(function() frame.BackgroundColor3 = hoverColor end)
        frame.MouseLeave:Connect(function() frame.BackgroundColor3 = normalColor end)
end

-- Config-change plumbing ----------------------------------------------------------
Comp.onChange = {}   -- key -> array of callbacks
function Comp.onConfigChanged(key, fn)
        if not Comp.onChange[key] then Comp.onChange[key] = {} end
        table.insert(Comp.onChange[key], fn)
end
function Comp.fire(key, value)
        local list = Comp.onChange[key]
        if list then
                for i = 1, #list do
                        pcall(list[i], value)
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
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, height),
                LayoutOrder = order or 0,
        }, parent)
        Comp.corner(14, card)
        Comp.stroke(Comp.T.STROKE, 0.2, 1, card)
        Comp.padding(12, card)
        return card
end

-- createSectionHeader(parent, title, subtitle, order) -> Frame
function Comp.createSectionHeader(parent, title, subtitle, order)
        local head = Comp.mk("Frame", {
                Name = "SectionHeader",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, subtitle and 42 or 30),
                LayoutOrder = order or 0,
        }, parent)
        local bar = Comp.mk("Frame", {
                BackgroundColor3 = Comp.accent(),
                Size = UDim2.new(0, 4, 0, subtitle and 26 or 18),
                Position = UDim2.new(0, 0, 0, 3),
                BorderSizePixel = 0,
        }, head)
        Comp.corner(2, bar)
        Comp.gradient(Comp.accent(), Comp.accent2(), 90, bar)
        Comp.mk("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 14, 0, 0),
                Size = UDim2.new(1, -14, 0, subtitle and 20 or 18),
                Font = Enum.Font.GothamBold,
                Text = title,
                TextColor3 = Comp.T.TEXT,
                TextSize = 16,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, head)
        if subtitle then
                Comp.mk("TextLabel", {
                        Name = "Subtitle",
                        BackgroundTransparency = 1,
                        Position = UDim2.new(0, 14, 0, 20),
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
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 104),
                LayoutOrder = order or 0,
                ClipsDescendants = true,
        }, parent)
        Comp.corner(14, card)
        Comp.stroke(Comp.T.STROKE, 0.2, 1, card)
        Comp.hoverable(card, Comp.T.CARD, Comp.T.CARD_H)

        local iconBox = Comp.mk("Frame", {
                Name = "Icon",
                BackgroundColor3 = Comp.T.CARD_H,
                Position = UDim2.new(0, 14, 0, 27),
                Size = UDim2.new(0, 50, 0, 50),
                BorderSizePixel = 0,
        }, card)
        Comp.corner(12, iconBox)
        Comp.gradient(Comp.accent(), Comp.T.CARD_H, 135, iconBox)
        Comp.mk("TextLabel", {
                Name = "IconGlyph",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 1, 0),
                Font = Enum.Font.GothamBold,
                Text = icon or "*",
                TextColor3 = Comp.T.WHITE,
                TextSize = 20,
        }, iconBox)

        Comp.mk("TextLabel", {
                Name = "Label",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 76, 0, 16),
                Size = UDim2.new(1, -88, 0, 14),
                Font = Enum.Font.Gotham,
                Text = (label or "STAT"):upper(),
                TextColor3 = Comp.T.MUTED,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, card)
        local valueLabel = Comp.mk("TextLabel", {
                Name = "Value",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 76, 0, 33),
                Size = UDim2.new(1, -88, 0, 26),
                Font = Enum.Font.GothamBold,
                Text = value or "UNAVAILABLE",
                TextColor3 = Comp.T.TEXT,
                TextSize = 22,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        Comp.mk("TextLabel", {
                Name = "Description",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 76, 0, 66),
                Size = UDim2.new(1, -88, 0, 14),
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
                        card.Description.Text = d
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
        local row = Comp.mk("Frame", {
                Name = "Toggle_" .. key,
                BackgroundColor3 = Comp.T.CARD,
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, description and 62 or 50),
                LayoutOrder = 0,
        }, parent)
        Comp.corner(10, row)
        Comp.stroke(Comp.T.STROKE, 0.25, 1, row)
        Comp.padding(12, row)

        Comp.mk("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, -74, 0, 16),
                Position = UDim2.new(0, 0, 0, description and 12 or 0),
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
                        Position = UDim2.new(0, 0, 0, 30),
                        Size = UDim2.new(1, -74, 0, 26),
                        Font = Enum.Font.Gotham,
                        Text = description,
                        TextColor3 = Comp.T.MUTED,
                        TextSize = 11,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        TextWrapped = true,
                }, row)
        end

        local pill = Comp.mk("TextButton", {
                Name = "Pill",
                AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD_H,
                BorderSizePixel = 0,
                Position = UDim2.new(1, -48, 0, description and 19 or 13),
                Size = UDim2.new(0, 44, 0, 24),
                Text = "",
        }, row)
        Comp.corner(12, pill)
        Comp.stroke(Comp.T.STROKE, 0.2, 1, pill)
        local knob = Comp.mk("Frame", {
                Name = "Knob",
                BackgroundColor3 = Comp.T.FAINT,
                BorderSizePixel = 0,
                Size = UDim2.new(0, 18, 0, 18),
                Position = UDim2.new(0, 3, 0, 3),
        }, pill)
        Comp.corner(9, knob)

        local handle = {}
        local function render()
                local on = CONFIG[key] == true
                pill.BackgroundColor3 = on and Comp.accent() or Comp.T.CARD_H
                knob.BackgroundColor3 = on and Comp.T.WHITE or Comp.T.FAINT
                knob.Position = UDim2.new(on and 1 or 0, on and -21 or 3, 0, 3)
        end
        render()
        handle.render = render

        pill.MouseButton1Click:Connect(function()
                local on = not (CONFIG[key] == true)
                Comp.set(key, on)
                render()
                if CONFIG.animations then
                        local tw = TweenService:Create(knob, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
                                {Position = UDim2.new(on and 1 or 0, on and -21 or 3, 0, 3)})
                        tw:Play()
                end
        end)
        -- keep multiple instances of the same key in sync
        Comp.onConfigChanged(key, render)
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
                Size = UDim2.new(1, 0, 0, 78),
        }, parent)
        Comp.corner(10, row)
        Comp.stroke(Comp.T.STROKE, 0.25, 1, row)
        Comp.padding(12, row)

        local value = tonumber(CONFIG[key]) or minimum
        if value < minimum then value = minimum end
        if value > maximum then value = maximum end

        local valueLabel = Comp.mk("TextLabel", {
                Name = "Value",
                BackgroundTransparency = 1,
                Size = UDim2.new(0, 90, 0, 16),
                Position = UDim2.new(1, -90, 0, 0),
                Font = Enum.Font.GothamBold,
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
                Position = UDim2.new(0, 0, 0, 38),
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
        local function setFromX(x)
                local abs = track.AbsolutePosition.X
                local size = math.max(1, track.AbsoluteSize.X)
                local rel = math.clamp((x - abs) / size, 0, 1)
                setValue(minimum + rel * (maximum - minimum), true)
        end
        track.InputBegan:Connect(function(io)
                if io.UserInputType == Enum.UserInputType.MouseButton1
                        or io.UserInputType == Enum.UserInputType.Touch then
                        dragging = true
                        setFromX(io.Position.X)
                end
        end)
        bind(UserInputService.InputEnded:Connect(function(io)
                if io.UserInputType == Enum.UserInputType.MouseButton1
                        or io.UserInputType == Enum.UserInputType.Touch then
                        dragging = false
                end
        end))
        bind(UserInputService.InputChanged:Connect(function(io)
                if dragging and (io.UserInputType == Enum.UserInputType.MouseMovement
                        or io.UserInputType == Enum.UserInputType.Touch) then
                        setFromX(io.Position.X)
                end
        end))
        Comp.onConfigChanged(key, function(v)
                v = tonumber(v) or value
                if v ~= value then
                        value = v
                        render()
                end
        end)
        return handle
end

-- createDropdown(parent, key, options, title, callback) -> handle
-- options: array of {label=..., value=...}
function Comp.createDropdown(parent, key, options, title, callback)
        local holder = Comp.mk("Frame", {
                Name = "Dropdown_" .. key,
                BackgroundColor3 = Comp.T.CARD,
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 46),
                ClipsDescendants = false,
        }, parent)
        Comp.corner(10, holder)
        Comp.stroke(Comp.T.STROKE, 0.25, 1, holder)
        Comp.padding(10, holder)

        local current = tostring(CONFIG[key] or "")
        local currentLabel = options[1] and options[1].label or current
        for i = 1, #options do
                if tostring(options[i].value) == current then currentLabel = options[i].label end
        end

        local button = Comp.mk("TextButton", {
                Name = "Button",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 24),
                Font = Enum.Font.GothamMedium,
                Text = (title and (title .. ": ") or "") .. currentLabel,
                TextColor3 = Comp.T.TEXT,
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left,
                AutoButtonColor = false,
        }, holder)

        local panel = Comp.mk("Frame", {
                Name = "Panel",
                BackgroundColor3 = Comp.T.CARD_H,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 1, 6),
                Size = UDim2.new(1, 0, 0, #options * 28),
                Visible = false,
                ZIndex = 5,
        }, holder)
        Comp.corner(10, panel)
        Comp.stroke(Comp.T.STROKE, 0.15, 1, panel)
        local list = Comp.mk("UIListLayout", {
                Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder,
        }, panel)
        list.Parent = panel
        Comp.padding(4, panel)

        local handle = {row = holder}
        local open = false
        local function setHeight(h)
                -- preserve any custom width the page applied to this dropdown
                local w = holder.Size.Width
                holder.Size = UDim2.new(w.Scale, w.Offset, 0, h)
        end
        local function close()
                open = false
                panel.Visible = false
                setHeight(46)
        end
        local function toggle()
                open = not open
                panel.Visible = open
                setHeight(open and (52 + #options * 28) or 46)
        end
        button.MouseButton1Click:Connect(toggle)

        local function select(opt)
                currentLabel = opt.label
                button.Text = (title and (title .. ": ") or "") .. opt.label
                Comp.set(key, opt.value)
                if callback then pcall(callback, opt.value) end
                close()
        end
        for i = 1, #options do
                local opt = options[i]
                local btn = Comp.mk("TextButton", {
                        BackgroundTransparency = 1,
                        BackgroundColor3 = Comp.T.CARD,
                        Size = UDim2.new(1, 0, 0, 26),
                        Font = Enum.Font.Gotham,
                        Text = opt.label,
                        TextColor3 = Comp.T.MUTED,
                        TextSize = 12,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        LayoutOrder = i,
                        AutoButtonColor = false,
                        ZIndex = 5,
                }, panel)
                Comp.corner(8, btn)
                btn.MouseEnter:Connect(function() btn.TextColor3 = Comp.T.TEXT end)
                btn.MouseLeave:Connect(function() btn.TextColor3 = Comp.T.MUTED end)
                btn.MouseButton1Click:Connect(function() select(opt) end)
        end
        handle.close = close
        return handle
end

-- createNavigationButton(parent, page) -> handle
function Comp.createNavigationButton(parent, page)
        local btn = Comp.mk("TextButton", {
                Name = "Nav_" .. page.id,
                AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 44),
                Text = "",
        }, parent)
        Comp.corner(10, btn)

        local glow = Comp.mk("Frame", {
                Name = "ActiveGlow",
                BackgroundColor3 = Comp.accent(),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 1, 0),
        }, btn)
        Comp.corner(10, glow)
        Comp.gradient(Comp.accent(), Comp.T.BG2, 0, glow)
        local indicator = Comp.mk("Frame", {
                Name = "Indicator",
                BackgroundColor3 = Comp.accent(),
                BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 10),
                Size = UDim2.new(0, 3, 1, -20),
                BackgroundTransparency = 1,
        }, btn)
        Comp.corner(2, indicator)

        local iconBox = Comp.mk("Frame", {
                Name = "Icon",
                BackgroundColor3 = Comp.T.CARD,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 12, 0.5, -14),
                Size = UDim2.new(0, 28, 0, 28),
        }, btn)
        Comp.corner(8, iconBox)
        local iconLabel = Comp.mk("TextLabel", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 1, 0),
                Font = Enum.Font.GothamBold,
                Text = page.icon,
                TextColor3 = Comp.T.MUTED,
                TextSize = 13,
        }, iconBox)
        local label = Comp.mk("TextLabel", {
                Name = "Label",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 50, 0, 0),
                Size = UDim2.new(1, -58, 1, 0),
                Font = Enum.Font.GothamMedium,
                Text = page.title,
                TextColor3 = Comp.T.MUTED,
                TextSize = 14,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, btn)

        local handle = {
                button = btn,
                setActive = function(active)
                        glow.BackgroundTransparency = active and 0.82 or 1
                        indicator.BackgroundTransparency = active and 0 or 1
                        iconLabel.TextColor3 = active and Comp.T.WHITE or Comp.T.MUTED
                        label.TextColor3 = active and Comp.T.TEXT or Comp.T.MUTED
                        iconBox.BackgroundColor3 = Comp.T.CARD
                        iconBox.BackgroundTransparency = active and 0.35 or 1
                end,
                setCollapsed = function(collapsed)
                        label.Visible = not collapsed
                        btn.Size = UDim2.new(1, 0, 0, collapsed and 40 or 44)
                end,
        }
        btn.MouseEnter:Connect(function()
                if Shell.activePage ~= page.id then label.TextColor3 = Comp.T.TEXT end
        end)
        btn.MouseLeave:Connect(function()
                if Shell.activePage ~= page.id then label.TextColor3 = Comp.T.MUTED end
        end)
        btn.MouseButton1Click:Connect(function()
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
                TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()
                task.delay(2.4, function()
                        if card.Parent then
                                TweenService:Create(card, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                                        {BackgroundTransparency = 1}):Play()
                                task.delay(0.25, function() card:Destroy() end)
                        end
                end)
        else
                task.delay(2.4, function() card:Destroy() end)
        end
end

-- createModal(parent, config{title, rows, buttons}) — in-window modal
function Comp.createModal(parent, config)
        local overlay = Comp.mk("TextButton", {
                Name = "ModalOverlay",
                AutoButtonColor = false,
                BackgroundColor3 = Color3.fromRGB(5, 3, 10),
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
        Comp.stroke(Comp.accent(), 0.55, 1, panel)
        Comp.padding(16, panel)

        Comp.mk("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 24),
                Font = Enum.Font.GothamBold,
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
                                Font = Enum.Font.GothamBold,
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
                        Font = Enum.Font.GothamBold,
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
                Position = UDim2.new(0, 14, 0, 14),
                Size = UDim2.new(1, -28, 1, -28),
                CanvasSize = UDim2.new(0, 0, 0, 0),
                AutomaticCanvasSize = Enum.AutomaticSize.Y,
                ScrollingDirection = Enum.ScrollingDirection.Y,
                ScrollBarThickness = 4,
                ScrollBarImageColor3 = Comp.accent(),
                ScrollBarImageTransparency = 0.4,
                ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
        }, parent)
        local list = Comp.mk("UIListLayout", {
                Padding = UDim.new(0, 12),
                SortOrder = Enum.SortOrder.LayoutOrder,
        }, sf)
        list.Parent = sf
        return sf
end

function Shell.build()
        -- rebuild-safe: wipe any previous copies of our overlay guis first
        pcall(function()
                for _, guiName in ipairs({"ZCT_Hub", "ZCT_Toasts", "ZCT_Notifs", "ZCT_Mini"}) do
                        local old = PlayerGui:FindFirstChild(guiName)
                        if old then old:Destroy() end
                end
        end)
        Shell.activePage = nil
        Shell.navButtons = {}
        Shell.currentCollapsed = nil

        -- overlay gui for toasts (works even when hub is closed)
        local toastGui = Comp.mk("ScreenGui", {
                Name = "ZCT_Toasts",
                IgnoreGuiInset = true,
                ResetOnSpawn = false,
                ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
                DisplayOrder = 2000,
        }, PlayerGui)
        Shell.toastGui = toastGui
        Shell.toastLayer = Comp.mk("Frame", {
                Name = "Stack",
                AnchorPoint = Vector2.new(0.5, 0),
                Position = UDim2.new(0.5, 0, 0, 60),
                Size = UDim2.new(0, 280, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
        }, toastGui)
        local tl = Comp.mk("UIListLayout", {
                Padding = UDim.new(0, 8),
                SortOrder = Enum.SortOrder.LayoutOrder,
                VerticalAlignment = Enum.VerticalAlignment.Top,
        }, Shell.toastLayer)
        tl.Parent = Shell.toastLayer

        -- notification stack gui (used by the Notifier module)
        local notifGui = Comp.mk("ScreenGui", {
                Name = "ZCT_Notifs",
                IgnoreGuiInset = true,
                ResetOnSpawn = false,
                ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
                DisplayOrder = 1900,
        }, PlayerGui)
        Shell.notifGui = notifGui
        Shell.notifStack = Comp.mk("Frame", {
                Name = "Stack",
                AnchorPoint = Vector2.new(1, 1),
                Position = UDim2.new(1, -18, 1, -18),
                Size = UDim2.new(0, 330, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
        }, notifGui)
        local nl = Comp.mk("UIListLayout", {
                Padding = UDim.new(0, 10),
                SortOrder = Enum.SortOrder.LayoutOrder,
                VerticalAlignment = Enum.VerticalAlignment.Bottom,
        }, Shell.notifStack)
        nl.Parent = Shell.notifStack
        Shell.applyNotifPosition()

        -- minimized launcher pill (shown while the hub is minimized)
        local miniGui = Comp.mk("ScreenGui", {
                Name = "ZCT_Mini",
                IgnoreGuiInset = true,
                ResetOnSpawn = false,
                ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
                DisplayOrder = 1500,
        }, PlayerGui)
        Shell.miniGui = miniGui
        local pill = Comp.mk("TextButton", {
                Name = "Pill",
                AutoButtonColor = false,
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.new(0, 18, 1, -18),
                Size = UDim2.new(0, 168, 0, 48),
                BackgroundColor3 = Comp.T.CARD,
                BorderSizePixel = 0,
                Text = "",
                Visible = false,
        }, miniGui)
        local PILL_W, PILL_H = 168, 48
        Comp.corner(14, pill)
        -- NOTE: UIGradient multiplies BackgroundColor3, so gradients here are
        -- white-based (lift) instead of dark-on-dark (which renders black)
        Comp.gradient(Color3.fromRGB(255, 255, 255), Color3.fromRGB(185, 185, 200), 115, pill)
        Comp.stroke(Comp.accent(), 0.45, 1, pill)
        Comp.hoverable(pill, Comp.T.CARD, Comp.T.CARD_H)
        local pillMark = Comp.mk("Frame", {
                Name = "Mark",
                BackgroundColor3 = Comp.accent(),
                Position = UDim2.new(0, 8, 0.5, -17),
                Size = UDim2.new(0, 34, 0, 34),
                BorderSizePixel = 0,
        }, pill)
        Comp.corner(10, pillMark)
        Comp.gradient(Comp.accent(), Comp.accent2(), 135, pillMark)
        Comp.mk("TextLabel", {
                Name = "Monogram",
                BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, 0),
                Font = Enum.Font.GothamBold, Text = "CT", TextColor3 = Comp.T.WHITE, TextSize = 13,
        }, pillMark)
        Comp.mk("TextLabel", {
                Name = "PillLabel",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 52, 0, 9), Size = UDim2.new(1, -70, 0, 15),
                Font = Enum.Font.GothamBold, Text = "CAR TRACKER",
                TextColor3 = Comp.T.TEXT, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, pill)
        Comp.mk("TextLabel", {
                Name = "PillSub",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 52, 0, 26), Size = UDim2.new(1, -70, 0, 12),
                Font = Enum.Font.Gotham, Text = "drag to move · tap to open",
                TextColor3 = Comp.T.MUTED, TextSize = 9, TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, pill)
        -- drag grip dots (right edge)
        local grip = Comp.mk("Frame", {
                Name = "Grip",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -9, 0.5, 0),
                Size = UDim2.new(0, 11, 0, 24),
        }, pill)
        for gy = 1, 3 do
                for gx = 1, 2 do
                        Comp.mk("Frame", {
                                BackgroundColor3 = Comp.T.FAINT,
                                BorderSizePixel = 0,
                                Position = UDim2.new(0, (gx - 1) * 6 + 1, 0, (gy - 1) * 8 + 4),
                                Size = UDim2.new(0, 3, 0, 3),
                        }, grip)
                end
        end

        -- ======================= DRAGGABLE MINIMIZED PILL =======================
        -- mouse + touch drag; click vs drag disambiguated by a movement threshold;
        -- position is clamped to the viewport and persisted across sessions.
        local pillDrag = {active = false, moved = 0, start = nil, origin = nil, suppressClick = false}
        local function pillViewport()
                local cam = Workspace.CurrentCamera
                return cam and cam.ViewportSize or Vector2.new(1280, 720)
        end
        local function clampPillPos(v2)
                local vp = pillViewport()
                return Vector2.new(
                        math.clamp(v2.X, 8, math.max(8, vp.X - PILL_W - 8)),
                        math.clamp(v2.Y, 8, math.max(8, vp.Y - PILL_H - 8)))
        end
        local function savePillPos()
                local vp = pillViewport()
                local ap = pill.AbsolutePosition
                if ap.X == 0 and ap.Y == 0 then return end -- not laid out yet
                CONFIG.pillX = math.clamp(ap.X / vp.X, 0, 1)
                CONFIG.pillY = math.clamp(ap.Y / vp.Y, 0, 1)
                Conf.save()
        end
        pill.InputBegan:Connect(function(io)
                if io.UserInputType == Enum.UserInputType.MouseButton1
                                or io.UserInputType == Enum.UserInputType.Touch then
                        pillDrag.active = true
                        pillDrag.moved = 0
                        pillDrag.start = io.Position
                        pillDrag.origin = Vector2.new(pill.AbsolutePosition.X, pill.AbsolutePosition.Y)
                end
        end)
        pill.InputEnded:Connect(function(io)
                if io.UserInputType == Enum.UserInputType.MouseButton1
                                or io.UserInputType == Enum.UserInputType.Touch then
                        if pillDrag.active and pillDrag.moved > 8 then
                                pillDrag.suppressClick = true
                                savePillPos()
                        end
                        pillDrag.active = false
                end
        end)
        bind(UserInputService.InputChanged:Connect(function(io)
                if pillDrag.active and (io.UserInputType == Enum.UserInputType.MouseMovement
                                or io.UserInputType == Enum.UserInputType.Touch) then
                        local d = io.Position - pillDrag.start
                        pillDrag.moved = math.max(pillDrag.moved, d.Magnitude)
                        local target = clampPillPos(pillDrag.origin + Vector2.new(d.X, d.Y))
                        pill.AnchorPoint = Vector2.new(0, 0)
                        pill.Position = UDim2.new(0, target.X, 0, target.Y)
                end
        end))
        -- restore the saved pill position (clamped to the current viewport)
        if type(CONFIG.pillX) == "number" and type(CONFIG.pillY) == "number" then
                local vp = pillViewport()
                local x = math.clamp(CONFIG.pillX * vp.X, 8, math.max(8, vp.X - PILL_W - 8))
                local y = math.clamp(CONFIG.pillY * vp.Y, 8, math.max(8, vp.Y - PILL_H - 8))
                pill.AnchorPoint = Vector2.new(0, 0)
                pill.Position = UDim2.new(0, x, 0, y)
        end
        pill.MouseButton1Click:Connect(function()
                if pillDrag.suppressClick then
                        pillDrag.suppressClick = false
                        return -- that was a drag release, not a tap
                end
                Shell.show()
        end)
        Shell.pill = pill

        -- main hub gui
        local gui = Comp.mk("ScreenGui", {
                Name = "ZCT_Hub",
                IgnoreGuiInset = true,
                ResetOnSpawn = false,
                ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
                DisplayOrder = 1000,
        }, PlayerGui)
        Shell.gui = gui

        local root = Comp.mk("Frame", {
                Name = "Root",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.5, 0, 0.5, 0),
                Size = UDim2.new(0.92, 0, 0.9, 0),   -- BIG and WIDE
                BackgroundColor3 = Comp.T.BG,
                BorderSizePixel = 0,
                ClipsDescendants = true,
        }, gui)
        Shell.root = root
        Comp.corner(18, root)
        Comp.stroke(Comp.accent(), 0.6, 1, root)
        -- white-based gradient = subtle diagonal lift (top bright, bottom dimmed)
        Comp.gradient(Color3.fromRGB(255, 255, 255), Color3.fromRGB(205, 205, 220), 115, root)
        Comp.mk("UIScale", {Name = "Scale", Scale = CONFIG.uiScale or 1}, root)
        Shell.scale = root:FindFirstChild("Scale")

        local topBar = Comp.mk("Frame", {
                Name = "TopAccent",
                BackgroundColor3 = Comp.accent(),
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 3),
        }, root)
        Comp.gradient(Comp.accent(), Comp.accent2(), 0, topBar)
        Comp.mk("ImageLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 20, 0, -1),
                Size = UDim2.new(1, -40, 0, 2),
                ImageTransparency = 1,
        }, topBar)

        -- ============================== SIDEBAR ==============================
        local sidebar = Comp.mk("Frame", {
                Name = "Sidebar",
                BackgroundColor3 = Comp.T.BG2,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 3),
                Size = UDim2.new(0, 230, 1, -3),
        }, root)
        Shell.sidebar = sidebar
        Comp.gradient(Color3.fromRGB(255, 255, 255), Color3.fromRGB(218, 218, 232), 90, sidebar)
        local sideStroke = Comp.stroke(Comp.T.STROKE, 0.5, 1, sidebar)
        sideStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual

        local logo = Comp.mk("Frame", {
                Name = "Logo",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 76),
        }, sidebar)
        local logoMark = Comp.mk("Frame", {
                Name = "Mark",
                BackgroundColor3 = Comp.accent(),
                Position = UDim2.new(0, 16, 0, 18),
                Size = UDim2.new(0, 40, 0, 40),
                BorderSizePixel = 0,
        }, logo)
        Comp.corner(10, logoMark)
        Comp.gradient(Comp.accent(), Comp.accent2(), 135, logoMark)
        Comp.mk("TextLabel", {
                Name = "Monogram",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 1, 0),
                Font = Enum.Font.GothamBold,
                Text = "CT",
                TextColor3 = Comp.T.WHITE,
                TextSize = 16,
        }, logoMark)
        Comp.mk("TextLabel", {
                Name = "Brand",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 66, 0, 22),
                Size = UDim2.new(1, -80, 0, 18),
                Font = Enum.Font.GothamBold,
                Text = "CAR TRACKER",
                TextColor3 = Comp.T.WHITE,
                TextSize = 15,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, logo)
        Comp.mk("TextLabel", {
                Name = "BrandSub",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 66, 0, 40),
                Size = UDim2.new(1, -80, 0, 13),
                Font = Enum.Font.Gotham,
                Text = "ZENX HUB · JUNK MECHANICS",
                TextColor3 = Comp.T.MUTED,
                TextSize = 9,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, logo)
        Shell.logoLabels = {logo.Brand, logo.BrandSub}
        Shell.logoMark = logoMark

        local navHolder = Comp.mk("Frame", {
                Name = "Nav",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 10, 0, 84),
                Size = UDim2.new(1, -20, 1, -170),
        }, sidebar)
        local navList = Comp.mk("UIListLayout", {
                Padding = UDim.new(0, 6),
                SortOrder = Enum.SortOrder.LayoutOrder,
        }, navHolder)
        navList.Parent = navHolder
        Shell.navHolder = navHolder

        local footer = Comp.mk("Frame", {
                Name = "Footer",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 0, 1, -84),
                Size = UDim2.new(1, 0, 0, 84),
        }, sidebar)
        Comp.mk("TextLabel", {
                Name = "Version",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 16, 0, 12),
                Size = UDim2.new(1, -26, 0, 13),
                Font = Enum.Font.GothamBold,
                Text = "v" .. VERSION,
                TextColor3 = Comp.T.TEXT,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, footer)
        Comp.mk("TextLabel", {
                Name = "Build",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 16, 0, 27),
                Size = UDim2.new(1, -26, 0, 11),
                Font = Enum.Font.Gotham,
                Text = "Junk Mechanics · 70435795041539",
                TextColor3 = Comp.T.FAINT,
                TextSize = 9,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, footer)
        Comp.mk("TextLabel", {
                Name = "Persistence",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 16, 0, 42),
                Size = UDim2.new(1, -26, 0, 11),
                Font = Enum.Font.Gotham,
                Text = (HAS_WRITEFILE and HAS_READFILE) and "config: saved to file" or "config: session only",
                TextColor3 = (HAS_WRITEFILE and HAS_READFILE) and Comp.T.GOOD or Comp.T.WARN,
                TextSize = 9,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, footer)
        Comp.mk("TextLabel", {
                Name = "Live",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 16, 0, 57),
                Size = UDim2.new(1, -26, 0, 11),
                Font = Enum.Font.Gotham,
                Text = "data: " .. (Profile.isConnected() and "profile replica LIVE" or "profile connecting..."),
                TextColor3 = Profile.isConnected() and Comp.T.GOOD or Comp.T.MUTED,
                TextSize = 9,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, footer)
        Shell.footerLive = footer.Live
        Shell.footerVersion = footer.Version

        -- ============================== HEADER ==============================
        local header = Comp.mk("Frame", {
                Name = "Header",
                BackgroundColor3 = Comp.T.BG,
                BackgroundTransparency = 0.25,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 230, 0, 3),
                Size = UDim2.new(1, -230, 0, 68),
        }, root)

        local avatarBox = Comp.mk("ImageLabel", {
                Name = "Avatar",
                BackgroundColor3 = Comp.T.CARD,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 14, 0, 13),
                Size = UDim2.new(0, 42, 0, 42),
                Image = "",
                ImageTransparency = 0.2,
        }, header)
        Comp.corner(11, avatarBox)
        Comp.stroke(Comp.accent(), 0.5, 1, avatarBox)
        Shell.avatarBox = avatarBox
        task.spawn(function()
                pcall(function()
                        local thumb = Players:GetUserThumbnailAsync(LocalPlayer.UserId,
                                Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
                        avatarBox.Image = thumb
                end)
        end)

        local nameLabel = Comp.mk("TextLabel", {
                Name = "DisplayName",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 66, 0, 14),
                Size = UDim2.new(0, 300, 0, 18),
                Font = Enum.Font.GothamBold,
                Text = LocalPlayer.DisplayName,
                TextColor3 = Comp.T.TEXT,
                TextSize = 16,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, header)
        Comp.mk("TextLabel", {
                Name = "Username",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 66, 0, 33),
                Size = UDim2.new(0, 300, 0, 14),
                Font = Enum.Font.Gotham,
                Text = "@" .. LocalPlayer.Name,
                TextColor3 = Comp.T.MUTED,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, header)
        local xpChip = Comp.mk("TextLabel", {
                Name = "XPChip",
                BackgroundColor3 = Comp.T.CARD,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 66, 0, 49),
                Size = UDim2.new(0, 150, 0, 14),
                Font = Enum.Font.GothamBold,
                Text = "XP UNAVAILABLE",
                TextColor3 = Comp.T.MUTED,
                TextSize = 10,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, header)
        Shell.xpChip = xpChip

        local pageChip = Comp.mk("TextLabel", {
                Name = "PageChip",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -200, 0.5, 0),
                Size = UDim2.new(0, 150, 0, 18),
                Font = Enum.Font.GothamBold,
                Text = "",
                TextColor3 = Comp.T.MUTED,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Right,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, header)
        Shell.pageChip = pageChip

        local clockLabel = Comp.mk("TextLabel", {
                Name = "Clock",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -190, 0.5, 0),
                Size = UDim2.new(0, 76, 0, 16),
                Font = Enum.Font.Code,
                Text = "",
                TextColor3 = Comp.T.MUTED,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Right,
        }, header)
        Shell.clockLabel = clockLabel

        local refreshBtn = Comp.mk("TextButton", {
                Name = "Refresh",
                AutoButtonColor = false,
                AnchorPoint = Vector2.new(1, 0.5),
                BackgroundColor3 = Comp.T.CARD,
                BorderSizePixel = 0,
                Position = UDim2.new(1, -110, 0.5, 0),
                Size = UDim2.new(0, 44, 0, 32),
                Font = Enum.Font.GothamBold,
                Text = "SYNC",
                TextColor3 = Comp.T.TEXT,
                TextSize = 10,
        }, header)
        Comp.corner(8, refreshBtn)
        Comp.stroke(Comp.T.STROKE, 0.2, 1, refreshBtn)
        Comp.hoverable(refreshBtn, Comp.T.CARD, Comp.T.CARD_H)
        refreshBtn.MouseButton1Click:Connect(function()
                Main.refreshData(true)
                Main.toast("Game data re-synced", "info")
        end)

        local miniBtn = Comp.mk("TextButton", {
                Name = "Minimize",
                AutoButtonColor = false,
                AnchorPoint = Vector2.new(1, 0.5),
                BackgroundColor3 = Comp.T.CARD,
                BorderSizePixel = 0,
                Position = UDim2.new(1, -62, 0.5, 0),
                Size = UDim2.new(0, 44, 0, 32),
                Font = Enum.Font.GothamBold,
                Text = "—",
                TextColor3 = Comp.T.TEXT,
                TextSize = 16,
        }, header)
        Comp.corner(8, miniBtn)
        Comp.stroke(Comp.T.STROKE, 0.2, 1, miniBtn)
        Comp.hoverable(miniBtn, Comp.T.CARD, Comp.T.CARD_H)
        miniBtn.MouseButton1Click:Connect(function()
                Shell.minimize()
        end)

        local closeBtn = Comp.mk("TextButton", {
                Name = "Close",
                AutoButtonColor = false,
                AnchorPoint = Vector2.new(1, 0.5),
                BackgroundColor3 = Comp.T.CARD,
                BorderSizePixel = 0,
                Position = UDim2.new(1, -14, 0.5, 0),
                Size = UDim2.new(0, 44, 0, 32),
                Font = Enum.Font.GothamBold,
                Text = "X",
                TextColor3 = Comp.T.BAD,
                TextSize = 12,
        }, header)
        Comp.corner(8, closeBtn)
        Comp.stroke(Comp.T.STROKE, 0.2, 1, closeBtn)
        Comp.hoverable(closeBtn, Comp.T.CARD, Color3.fromRGB(60, 20, 30))
        closeBtn.MouseButton1Click:Connect(function()
                Shell.close()
        end)

        -- window dragging (mouse + touch), ignoring header control buttons
        local function overHeaderControl(pos)
                for _, c in ipairs(header:GetChildren()) do
                        if c:IsA("GuiButton") or c:IsA("TextBox") then
                                local ap, asz = c.AbsolutePosition, c.AbsoluteSize
                                if pos.X >= ap.X and pos.X <= ap.X + asz.X
                                        and pos.Y >= ap.Y and pos.Y <= ap.Y + asz.Y then
                                        return true
                                end
                        end
                end
                return false
        end
        local dragging, dragStart, dragOrigin = false, nil, nil
        header.InputBegan:Connect(function(io)
                if (io.UserInputType == Enum.UserInputType.MouseButton1
                                or io.UserInputType == Enum.UserInputType.Touch)
                                and not overHeaderControl(io.Position) then
                        dragging = true
                        dragStart = io.Position
                        dragOrigin = root.Position
                end
        end)
        header.InputEnded:Connect(function(io)
                if io.UserInputType == Enum.UserInputType.MouseButton1
                                or io.UserInputType == Enum.UserInputType.Touch then
                        dragging = false
                end
        end)
        bind(UserInputService.InputChanged:Connect(function(io)
                if dragging and (io.UserInputType == Enum.UserInputType.MouseMovement
                                or io.UserInputType == Enum.UserInputType.Touch) then
                        local d = io.Position - dragStart
                        root.Position = dragOrigin + UDim2.new(0, d.X, 0, d.Y)
                end
        end))

        -- ============================== CONTENT ==============================
        local content = Comp.mk("Frame", {
                Name = "Content",
                BackgroundColor3 = Comp.T.BG,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 230, 0, 71),
                Size = UDim2.new(1, -230, 1, -71),
                ClipsDescendants = true,
        }, root)
        Shell.content = content

        -- build page scrolls
        for i = 1, #Shell.PAGE_DEFS do
                local def = Shell.PAGE_DEFS[i]
                local page = Comp.mk("Frame", {
                        Name = "Page_" .. def.id,
                        BackgroundTransparency = 1,
                        Size = UDim2.new(1, 0, 1, 0),
                        Visible = false,
                }, content)
                def.frame = page
                def.scroll = Shell.pageScroll(page)
                def.build()
        end

        -- nav buttons
        for i = 1, #Shell.PAGE_DEFS do
                local def = Shell.PAGE_DEFS[i]
                local handle = Comp.createNavigationButton(navHolder, def)
                handle.navDef = def
                handle.button.LayoutOrder = i
                Shell.navButtons[def.id] = handle
        end

        Shell.applyCollapsed(CONFIG.sidebarCollapsed == true)
        Shell.applyScale(CONFIG.uiScale)
        Shell.applyBlur(CONFIG.blurEnabled == true)
        Shell.go("dashboard")
        return root
end

function Comp.accent2()
        local a = Comp.T.ACCENTS[CONFIG.accent] or Comp.T.ACCENTS.violet
        return a[2]
end

function Shell.applyScale(v)
        if Shell.scale then Shell.scale.Scale = v end
end
function Shell.applyCollapsed(collapsed)
        if not Shell.sidebar then return end
        local w = collapsed and 64 or 230
        Shell.sidebar.Size = UDim2.new(0, w, 1, -3)
        if Shell.content then
                Shell.content.Position = UDim2.new(0, w, 0, 71)
                Shell.content.Size = UDim2.new(1, -w, 1, -71)
        end
        local header = Shell.root and Shell.root:FindFirstChild("Header")
        if header then
                header.Position = UDim2.new(0, w, 0, 3)
                header.Size = UDim2.new(1, -w, 0, 68)
        end
        if Shell.logoLabels then
                Shell.logoLabels[1].Visible = not collapsed
                Shell.logoLabels[2].Visible = not collapsed
        end
        if Shell.logoMark then
                Shell.logoMark.Position = UDim2.new(0, collapsed and 14 or 16, 0, 18)
        end
        for _, handle in pairs(Shell.navButtons) do
                handle.setCollapsed(collapsed)
        end
end
function Shell.applyBlur(on)
        if on then
                if not Shell.blur then
                        local ok = pcall(function()
                                Shell.blur = Instance.new("BlurEffect")
                                Shell.blur.Name = "ZCT_Blur"
                                Shell.blur.Size = 10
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
        if side == "Left" then
                Shell.notifStack.AnchorPoint = Vector2.new(0, 1)
                Shell.notifStack.Position = UDim2.new(0, 18, 1, -18)
        else
                Shell.notifStack.AnchorPoint = Vector2.new(1, 1)
                Shell.notifStack.Position = UDim2.new(1, -18, 1, -18)
        end
end

function Shell.go(pageId)
        if Shell.activePage == pageId then return end
        Shell.activePage = pageId
        if Shell.pageChip then
                for i = 1, #Shell.PAGE_DEFS do
                        local def = Shell.PAGE_DEFS[i]
                        if def.id == pageId then
                                Shell.pageChip.Text = string.upper(def.title or pageId)
                                Shell.pageChip.TextColor3 = Comp.accent()
                        end
                end
        end
        for i = 1, #Shell.PAGE_DEFS do
                local def = Shell.PAGE_DEFS[i]
                local active = def.id == pageId
                def.frame.Visible = active
                if active and def.rebuild ~= false then
                        def.build()
                end
                local handle = Shell.navButtons[def.id]
                if handle then handle.setActive(active) end
        end
end

function Shell.show()
        if not Shell.root then return end
        Shell.root.Visible = true
        Shell.open = true
        if Shell.pill then Shell.pill.Visible = false end
        Shell.applyBlur(CONFIG.blurEnabled == true)
        if Shell.activePage and Shell.navButtons[Shell.activePage] then
                Shell.navButtons[Shell.activePage].setActive(true)
        end
        Main.refreshData(true)
end
function Shell.close()
        if not Shell.root then return end
        Shell.root.Visible = false
        Shell.open = false
        Shell.applyBlur(false)
end
function Shell.minimize()
        if not Shell.root then return end
        Shell.root.Visible = false
        Shell.open = false
        Shell.applyBlur(false)
        if Shell.pill then Shell.pill.Visible = true end
        Main.toast("Hub minimized — drag the pill anywhere, tap it to reopen", "info")
end
function Shell.toggle()
        if Shell.isOpen() then Shell.close() else Shell.show() end
end

-- responsive: auto-collapse on narrow screens
function Shell.checkViewport()
        local cam = Workspace.CurrentCamera
        if not cam then return end
        local w = cam.ViewportSize.X
        local want = CONFIG.sidebarCollapsed == true or w < 760
        if Shell.currentCollapsed ~= want then
                Shell.currentCollapsed = want
                Shell.applyCollapsed(want)
        end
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
                if not c:IsA("UIListLayout") then c:Destroy() end
        end
        local order = 0
        local function nextOrder()
                order = order + 1
                return order
        end

        Comp.createSectionHeader(scroll, "Player Intelligence", "Server-authoritative profile replica", nextOrder())

        -- ===== Net worth hero =====
        local hero = Comp.createCard(scroll, 120, nextOrder())
        hero.BackgroundTransparency = 0
        Comp.gradient(Comp.T.CARD, Comp.T.CARD_H, 115, hero)
        local heroIcon = Comp.mk("Frame", {
                BackgroundColor3 = Comp.T.CARD_H, BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(0, 54, 0, 54),
        }, hero)
        Comp.corner(12, heroIcon)
        Comp.gradient(Comp.accent(), Comp.accent2(), 135, heroIcon)
        Comp.mk("TextLabel", {
                BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, 0),
                Font = Enum.Font.GothamBold, Text = "$", TextColor3 = Comp.T.WHITE, TextSize = 22,
        }, heroIcon)
        Comp.mk("TextLabel", {
                Name = "NWLabel",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 68, 0, -4),
                Size = UDim2.new(1, -80, 0, 13),
                Font = Enum.Font.Gotham, Text = "TOTAL NET WORTH",
                TextColor3 = Comp.T.MUTED, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
        }, hero)
        local nwValue = Comp.mk("TextLabel", {
                Name = "NWValue",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 68, 0, 10),
                Size = UDim2.new(1, -80, 0, 34),
                Font = Enum.Font.GothamBold, Text = "UNAVAILABLE",
                TextColor3 = Comp.T.TEXT, TextSize = 28, TextXAlignment = Enum.TextXAlignment.Left,
        }, hero)
        local nwSub = Comp.mk("TextLabel", {
                Name = "NWSub",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 68, 0, 48),
                Size = UDim2.new(1, -170, 0, 14),
                Font = Enum.Font.Gotham, Text = "",
                TextColor3 = Comp.T.FAINT, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, hero)
        local delta = Comp.mk("TextLabel", {
                Name = "NWDelta",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, -6, 0, 10),
                Size = UDim2.new(0, 110, 0, 22),
                Font = Enum.Font.GothamBold, Text = "", TextColor3 = Comp.T.GOOD,
                TextSize = 13, TextXAlignment = Enum.TextXAlignment.Right,
        }, hero)
        local breakdownBtn = Comp.mk("TextButton", {
                AutoButtonColor = false, BackgroundColor3 = Comp.T.CARD_H, BorderSizePixel = 0,
                AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 40),
                Size = UDim2.new(0, 110, 0, 26),
                Font = Enum.Font.GothamBold, Text = "BREAKDOWN", TextColor3 = Comp.T.TEXT, TextSize = 10,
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

        -- ===== 2x2 stat grid =====
        local grid = Comp.mk("Frame", {
                Name = "StatGrid", BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 220), LayoutOrder = nextOrder(),
        }, scroll)
        local gl = Comp.mk("UIGridLayout", {
                CellSize = UDim2.new(0.5, -6, 0, 104),
                CellPadding = UDim2.new(0, 12, 0, 12),
                SortOrder = Enum.SortOrder.LayoutOrder,
        }, grid)
        gl.Parent = grid

        local moneyCard = Comp.createStatCard(grid, "Current Money", "...", "auto-updates via profile replica", "$", 1)
        local carsCard = Comp.createStatCard(grid, "Cars Owned", "...", "tap for the vehicle collection", "C", 2)
        local garageCard = Comp.createStatCard(grid, "Garages Owned", "...", "tap for garage info", "G", 3)
        local playCard = Comp.createStatCard(grid, "Playtime", "...", "server-reported total", "T", 4)

        moneyCard.setClick(function()
                local m = Profile.money()
                local h = Profile.moneyHistory
                Comp.createModal(Shell.content, {title = "Money Information", rows = {
                        {label = "Current balance", value = m and Utils.fmtMoney(m) or "UNAVAILABLE"},
                        {label = "Source", value = "profile replica (server-authoritative)", color = Comp.T.GOOD},
                        {label = "Earned this session", value = Utils.fmtMoney(h.earned)},
                        {label = "Spent this session", value = Utils.fmtMoney(h.spent)},
                }})
        end)
        carsCard.setClick(function() Shell.go("teleport") end)
        garageCard.setClick(function()
                local owned = Profile.ownedGarages()
                local rows = {}
                if owned == nil then
                        table.insert(rows, {label = "Garages owned", value = "UNAVAILABLE", color = Comp.T.WARN})
                elseif #owned == 0 then
                        table.insert(rows, {label = "Garages owned", value = "0 (starter garage only)"})
                else
                        table.insert(rows, {label = "Owned", value = tostring(#owned)})
                        for i = 1, math.min(#owned, 8) do
                                table.insert(rows, {label = "  · " .. owned[i], value = "owned"})
                        end
                end
                local cur = Profile.currentGarage()
                if cur then table.insert(rows, {label = "Currently inside", value = cur}) end
                table.insert(rows, {label = "Extra slots bought", value = "see in-game garage PC"})
                Comp.createModal(Shell.content, {title = "Garage Information", rows = rows})
        end)

        -- ===== Featured cars =====
        Comp.createSectionHeader(scroll, "Featured Vehicles", "Your most valuable cars — live teleport", nextOrder())
        local featGrid = Comp.mk("Frame", {
                Name = "Featured", BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 262), LayoutOrder = nextOrder(),
        }, scroll)
        local fgl = Comp.mk("UIGridLayout", {
                CellSize = UDim2.new(0.33, -8, 0, 262),
                CellPadding = UDim2.new(0, 12, 0, 12),
                SortOrder = Enum.SortOrder.LayoutOrder,
        }, featGrid)
        fgl.Parent = featGrid
        Pages.renderFeatured(featGrid)

        -- ===== Additional analytics =====
        Comp.createSectionHeader(scroll, "Additional Analytics", "Honest data — UNAVAILABLE fields need server stats", nextOrder())
        local aGrid = Comp.mk("Frame", {
                Name = "Analytics", BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
                LayoutOrder = nextOrder(),
        }, scroll)
        local agl = Comp.mk("UIGridLayout", {
                CellSize = UDim2.new(0.5, -6, 0, 60),
                CellPadding = UDim2.new(0, 12, 0, 12),
                SortOrder = Enum.SortOrder.LayoutOrder,
        }, aGrid)
        agl.Parent = aGrid

        local function mini(label)
                local f = Comp.mk("Frame", {
                        BackgroundColor3 = Comp.T.CARD, BorderSizePixel = 0,
                }, aGrid)
                Comp.corner(10, f)
                Comp.stroke(Comp.T.STROKE, 0.25, 1, f)
                Comp.padding(12, f)
                Comp.mk("TextLabel", {
                        BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 12),
                        Font = Enum.Font.Gotham, Text = label:upper(), TextColor3 = Comp.T.MUTED,
                        TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left,
                }, f)
                local v = Comp.mk("TextLabel", {
                        BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, 18), Size = UDim2.new(1, 0, 0, 18),
                        Font = Enum.Font.GothamBold, Text = "-", TextColor3 = Comp.T.TEXT,
                        TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
                }, f)
                return v
        end
        local vCollection = mini("Collection value (owned)")
        local vMostExp = mini("Most expensive owned")
        local vCheapest = mini("Cheapest owned")
        local vEarned = mini("Money earned (session)")
        local vSpent = mini("Money spent (session)")
        local vSold = mini("Cars sold (lifetime)")
        local vStuds = mini("Studs driven (lifetime)")
        local vInWorld = mini("Vehicles in world now")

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
                end

                local owned = Profile.ownedVehicles()
                carsCard.setValue(owned and tostring(#owned) or "UNAVAILABLE",
                        owned and Comp.T.TEXT or Comp.T.WARN)
                local garages = Profile.ownedGarages()
                if garages == nil then
                        garageCard.setValue("UNAVAILABLE", Comp.T.WARN)
                else
                        local n = 0
                        for _ in ipairs(garages) do n = n + 1 end
                        garageCard.setValue(tostring(n + 1), Comp.T.TEXT)
                        garageCard.setDescription(tostring(n) .. " extra + starter garage")
                end
                local pt = Profile.playTime()
                playCard.setValue(pt and Utils.fmtPlaytime(pt) or "UNAVAILABLE",
                        pt and Comp.T.TEXT or Comp.T.WARN)

                if owned then
                        local sum, most, cheap = 0, nil, nil
                        for i = 1, #owned do
                                local v = owned[i].value
                                sum = sum + v
                                if not most or v > most.value then most = owned[i] end
                                if not cheap or v < cheap.value then cheap = owned[i] end
                        end
                        vCollection.Text = Utils.fmtMoney(sum)
                        vMostExp.Text = most and (most.entry.name .. " · " .. Utils.fmtMoney(most.value)) or "-"
                        vCheapest.Text = cheap and (cheap.entry.name .. " · " .. Utils.fmtMoney(cheap.value)) or "-"
                else
                        vCollection.Text = "UNAVAILABLE"
                        vMostExp.Text = "UNAVAILABLE"
                        vCheapest.Text = "UNAVAILABLE"
                end
                local h = Profile.moneyHistory
                vEarned.Text = Utils.fmtMoney(h.earned)
                vSpent.Text = Utils.fmtMoney(h.spent)
                local sold = Profile.carsSold()
                vSold.Text = sold and Utils.fmtNum(sold) or "UNAVAILABLE"
                local studs = Profile.studsDriven()
                vStuds.Text = studs and Utils.fmtNum(studs) .. " studs" or "UNAVAILABLE"
                local n = 0
                for _ in pairs(LiveV.tracked) do n = n + 1 end
                vInWorld.Text = tostring(n) .. " junk vehicles"

                if Shell.xpChip then
                        local xp = Profile.xp()
                        local rank = Profile.rank()
                        if rank then
                                Shell.xpChip.Text = "RANK " .. tostring(rank) .. "  ·  " .. (xp and (Utils.fmtNum(xp) .. " XP") or "XP UNAVAILABLE")
                        elseif xp then
                                Shell.xpChip.Text = Utils.fmtNum(xp) .. " XP"
                        else
                                Shell.xpChip.Text = "XP UNAVAILABLE (no replicated source)"
                        end
                end
                if Shell.footerLive then
                        Shell.footerLive.Text = "data: " .. (Profile.isConnected() and "profile replica LIVE" or "profile connecting...")
                        Shell.footerLive.TextColor3 = Profile.isConnected() and Comp.T.GOOD or Comp.T.MUTED
                end
        end
        Pages.refreshDashboard()
end

function Pages.renderFeatured(grid)
        for _, c in ipairs(grid:GetChildren()) do
                if not c:IsA("UIGridLayout") then c:Destroy() end
        end
        local owned = Profile.ownedVehicles()
        local picks = {}
        if owned then
                table.sort(owned, function(a, b) return a.value > b.value end)
                for i = 1, math.min(3, #owned) do
                        table.insert(picks, {entry = owned[i].entry, tag = "YOURS · " .. Utils.fmtMoney(owned[i].value)})
                end
        end
        if #picks == 0 then
                -- no owned data: show the 3 highest catalog cars as collection highlights
                local top = {}
                for i = 1, #Cat.LIST do table.insert(top, Cat.LIST[i]) end
                table.sort(top, function(a, b) return Cat.price(b) > Cat.price(a) end)
                for i = 1, 3 do
                        table.insert(picks, {entry = top[i], tag = "CATALOG TOP VALUE"})
                end
        end
        for i = 1, #picks do
                local pick = picks[i]
                Comp.createVehicleCard(grid, pick.entry, i, pick.tag)
        end
end

--]] VEHICLE CARD (grid cell used by Dashboard featured + Teleport grid) ----------
function Comp.createVehicleCard(parent, vehicle, order, callbackOrTag)
        local entry = vehicle
        local tag = type(callbackOrTag) == "string" and callbackOrTag or nil
        local card = Comp.mk("Frame", {
                Name = "Vehicle_" .. tostring(order),
                BackgroundColor3 = Comp.T.CARD,
                BorderSizePixel = 0,
                Size = UDim2.new(0, 258, 0, 262),
                LayoutOrder = order or 0,
                ClipsDescendants = true,
        }, parent)
        Comp.corner(14, card)
        local cardStroke = Comp.stroke(Comp.T.STROKE, 0.25, 1, card)
        Comp.hoverable(card, Comp.T.CARD, Comp.T.CARD_H)
        -- accent border on hover so cards feel interactive
        card.MouseEnter:Connect(function()
                cardStroke.Color = Comp.accent(); cardStroke.Transparency = 0.3
        end)
        card.MouseLeave:Connect(function()
                cardStroke.Color = Comp.T.STROKE; cardStroke.Transparency = 0.25
        end)

        local tierColor = Cat.TIER_COLOR[entry.tier] or Comp.T.MUTED
        -- showcase panel: brighter backdrop + brightened render so the car
        -- image pops instead of sinking into the dark card background
        local img = Comp.mk("ImageLabel", {
                Name = "Image",
                BackgroundColor3 = Comp.T.SHOWCASE,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 8, 0, 8),
                Size = UDim2.new(1, -16, 0, 148),
                Image = entry.image and ("rbxassetid://" .. tostring(entry.image)) or "",
                ImageColor3 = Color3.new(1.3, 1.26, 1.2),  -- brighten the dark catalog renders
                ScaleType = Enum.ScaleType.Fit,
        }, card)
        Comp.corner(10, img)
        Comp.stroke(Comp.T.STROKE, 0.35, 1, img)
        -- studio vignette: bright at the top, dimmed floor at the bottom
        Comp.gradient(Color3.fromRGB(255, 255, 255), Color3.fromRGB(108, 108, 128), 90, img)
        Comp.mk("TextLabel", {
                Name = "ImageId",
                BackgroundTransparency = 0.35,
                BackgroundColor3 = Comp.T.BG2,
                AnchorPoint = Vector2.new(1, 1),
                Position = UDim2.new(1, -8, 1, -6),
                Size = UDim2.new(1, -16, 0, 12),
                Font = Enum.Font.Code,
                Text = "IMAGE_ID " .. (entry.image and tostring(entry.image) or "—"),
                TextColor3 = Comp.T.MUTED, TextSize = 8,
                TextXAlignment = Enum.TextXAlignment.Right,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, img)
        local tierChip = Comp.mk("TextLabel", {
                Name = "TierChip",
                BackgroundColor3 = tierColor,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 16, 0, 16),
                Size = UDim2.new(0, 46, 0, 22),
                Font = Enum.Font.GothamBold, Text = "T" .. tostring(entry.tier or "?"),
                TextColor3 = Comp.T.BG, TextSize = 12,
        }, card)
        Comp.corner(6, tierChip)
        Comp.stroke(Comp.T.BG, 0.35, 1, tierChip)

        Comp.mk("TextLabel", {
                Name = "Name",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 8, 0, 162),
                Size = UDim2.new(1, -16, 0, 17),
                Font = Enum.Font.GothamBold,
                Text = entry.name,
                TextColor3 = Comp.T.TEXT, TextSize = 14,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        Comp.mk("TextLabel", {
                Name = "Price",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 8, 0, 181),
                Size = UDim2.new(0.5, 0, 0, 14),
                Font = Enum.Font.GothamBold,
                Text = Utils.fmtMoney(Cat.price(entry)),
                TextColor3 = Comp.T.GOOD, TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left,
        }, card)
        Comp.mk("TextLabel", {
                Name = "Engine",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, -8, 0, 181),
                Size = UDim2.new(0.4, 0, 0, 14),
                Font = Enum.Font.Gotham,
                Text = entry.engine or "",
                TextColor3 = Comp.T.MUTED, TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Right,
        }, card)
        local statusLabel = Comp.mk("TextLabel", {
                Name = "Status",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 8, 0, 197),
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
                Position = UDim2.new(0, 8, 0, 213),
                Size = UDim2.new(1, -16, 0, 11),
                Font = Enum.Font.Gotham,
                Text = tag or "",
                TextColor3 = Comp.T.MUTED, TextSize = 9,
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
                Font = Enum.Font.GothamBold,
                Text = "TELEPORT",
                TextColor3 = Comp.T.WHITE, TextSize = 12,
        }, card)
        Comp.corner(9, tpBtn)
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
        for _, c in ipairs(scroll:GetChildren()) do
                if not c:IsA("UIListLayout") then c:Destroy() end
        end
        Pages.vehicleCards = {}
        Pages.lastLiveSig = nil

        Comp.createSectionHeader(scroll, "Vehicle Discovery & Teleport",
                "Live junkyard stock — re-validated before every teleport", 1)

        -- filter card
        local filterCard = Comp.createCard(scroll, 160, 2)
        local searchBox = Comp.mk("TextBox", {
                Name = "Search",
                BackgroundTransparency = 0, BackgroundColor3 = Comp.T.CARD_H,
                Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(0.55, -6, 0, 32),
                PlaceholderText = "Search vehicle name, id, engine...",
                Text = Pages.teleportFilter.query,
                Font = Enum.Font.Gotham, TextColor3 = Comp.T.TEXT, PlaceholderColor3 = Comp.T.FAINT,
                TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false,
        }, filterCard)
        Comp.corner(8, searchBox)
        Comp.stroke(Comp.T.STROKE, 0.2, 1, searchBox)
        -- live-as-you-type filtering (trailing-edge debounce, never drops keystrokes)
        local searchToken = 0
        searchBox:GetPropertyChangedSignal("Text"):Connect(function()
                searchToken = searchToken + 1
                local token, text = searchToken, searchBox.Text
                task.delay(0.25, function()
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
        tierDD.row.Position = UDim2.new(0.55, 6, 0, 0)
        tierDD.row.Size = UDim2.new(0.22, -6, 0, 32)
        tierDD.row.BackgroundTransparency = 1

        local locDD = Comp.createDropdown(filterCard, "teleLocation", Pages.locationOptions(), "Location")
        locDD.row.Position = UDim2.new(0.78, 6, 0, 0)
        locDD.row.Size = UDim2.new(0.22, -12, 0, 32)
        locDD.row.BackgroundTransparency = 1

        local sortDD = Comp.createDropdown(filterCard, "teleSort",
                {{label = "Tier (T5 first)", value = "tier"}, {label = "Name A-Z", value = "name"},
                 {label = "Price (high first)", value = "price"}, {label = "Price (low first)", value = "pricelow"},
                 {label = "Distance (nearest)", value = "dist"}},
                "Sort")
        sortDD.row.Position = UDim2.new(0, 0, 0, 40)
        sortDD.row.Size = UDim2.new(0.24, 0, 0, 32)
        sortDD.row.BackgroundTransparency = 1

        local availBtn = Comp.mk("TextButton", {
                Name = "AvailableOnly",
                AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD_H,
                Position = UDim2.new(0.25, 6, 0, 40), Size = UDim2.new(0.24, -8, 0, 32),
                Font = Enum.Font.GothamBold,
                Text = CONFIG.teleAvailable == true and "AVAILABLE ONLY: ON" or "AVAILABLE ONLY: OFF",
                TextColor3 = CONFIG.teleAvailable == true and Comp.T.GOOD or Comp.T.MUTED, TextSize = 10,
        }, filterCard)
        Comp.corner(8, availBtn)
        Comp.stroke(Comp.T.STROKE, 0.2, 1, availBtn)
        availBtn.MouseButton1Click:Connect(function()
                Comp.set("teleAvailable", CONFIG.teleAvailable ~= true)
                availBtn.Text = CONFIG.teleAvailable == true and "AVAILABLE ONLY: ON" or "AVAILABLE ONLY: OFF"
                availBtn.TextColor3 = CONFIG.teleAvailable == true and Comp.T.GOOD or Comp.T.MUTED
                Pages.applyTeleportFilters()
        end)

        local modeLiveBtn = Comp.mk("TextButton", {
                Name = "ModeLive",
                AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD_H,
                Position = UDim2.new(0.5, 6, 0, 40), Size = UDim2.new(0.24, -8, 0, 32),
                Font = Enum.Font.GothamBold, Text = "LIVE STOCK",
                TextColor3 = Comp.T.TEXT, TextSize = 10,
        }, filterCard)
        Comp.corner(8, modeLiveBtn)
        Comp.stroke(Comp.T.STROKE, 0.2, 1, modeLiveBtn)
        Comp.hoverable(modeLiveBtn, Comp.T.CARD_H, Comp.T.CARD)

        local modeCatBtn = Comp.mk("TextButton", {
                Name = "ModeCatalog",
                AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD_H,
                Position = UDim2.new(0.75, 6, 0, 40), Size = UDim2.new(0.25, -12, 0, 32),
                Font = Enum.Font.GothamBold, Text = "FULL CATALOG (74)",
                TextColor3 = Comp.T.TEXT, TextSize = 10,
        }, filterCard)
        Comp.corner(8, modeCatBtn)
        Comp.stroke(Comp.T.STROKE, 0.2, 1, modeCatBtn)
        Comp.hoverable(modeCatBtn, Comp.T.CARD_H, Comp.T.CARD)

        local function paintModeButtons()
                local live = Pages.teleportMode() == "live"
                modeLiveBtn.BackgroundColor3 = live and Comp.accent() or Comp.T.CARD_H
                modeLiveBtn.TextColor3 = live and Comp.T.WHITE or Comp.T.MUTED
                modeCatBtn.BackgroundColor3 = not live and Comp.accent() or Comp.T.CARD_H
                modeCatBtn.TextColor3 = not live and Comp.T.WHITE or Comp.T.MUTED
        end
        modeLiveBtn.MouseButton1Click:Connect(function()
                if CONFIG.teleMode ~= "live" then
                        Comp.set("teleMode", "live")
                        paintModeButtons()
                        Pages.rebuildTeleportGrid()
                end
        end)
        modeCatBtn.MouseButton1Click:Connect(function()
                if CONFIG.teleMode ~= "catalog" then
                        Comp.set("teleMode", "catalog")
                        paintModeButtons()
                        Pages.rebuildTeleportGrid()
                end
        end)
        paintModeButtons()

        local refreshBtn = Comp.mk("TextButton", {
                Name = "Refresh",
                AutoButtonColor = false,
                BackgroundColor3 = Comp.T.CARD_H,
                Position = UDim2.new(0, 0, 0, 80), Size = UDim2.new(1, 0, 0, 30),
                Font = Enum.Font.GothamBold, Text = "REFRESH VEHICLE LIST",
                TextColor3 = Comp.T.TEXT, TextSize = 11,
        }, filterCard)
        Comp.corner(8, refreshBtn)
        Comp.stroke(Comp.T.STROKE, 0.2, 1, refreshBtn)
        Comp.hoverable(refreshBtn, Comp.T.CARD_H, Comp.T.CARD)
        refreshBtn.MouseButton1Click:Connect(function()
                LiveV.rescan()
                Pages.rebuildTeleportGrid()
                Main.toast("Vehicle list refreshed", "info")
        end)

        Pages.teleportStats = Comp.mk("TextLabel", {
                Name = "Stats",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 0, 0, 118), Size = UDim2.new(1, 0, 0, 14),
                Font = Enum.Font.Gotham, Text = "",
                TextColor3 = Comp.T.MUTED, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
        }, filterCard)

        -- vehicle grid
        local grid = Comp.mk("Frame", {
                Name = "Grid", BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
                LayoutOrder = 3,
        }, scroll)
        local gl = Comp.mk("UIGridLayout", {
                CellSize = UDim2.new(0, 258, 0, 262),
                CellPadding = UDim2.new(0, 12, 0, 12),
                SortOrder = Enum.SortOrder.LayoutOrder,
                HorizontalAlignment = Enum.HorizontalAlignment.Center,
        }, grid)
        gl.Parent = grid
        Pages.teleGrid = grid

        Comp.onConfigChanged("teleTier", function(v) Pages.teleportFilter.tier = tostring(v); Pages.applyTeleportFilters() end)
        Comp.onConfigChanged("teleLocation", function(v) Pages.teleportFilter.location = tostring(v); Pages.applyTeleportFilters() end)
        Comp.onConfigChanged("teleSort", function(v) Pages.teleportFilter.sort = tostring(v); Pages.applyTeleportFilters() end)

        Pages.rebuildTeleportGrid()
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
                        Comp.mk("TextLabel", {
                                Name = "Empty",
                                BackgroundTransparency = 1,
                                Size = UDim2.new(1, 0, 0, 40),
                                Font = Enum.Font.Gotham, TextWrapped = true,
                                Text = "No junkyard vehicles in the world right now — new spawns appear here instantly.",
                                TextColor3 = Comp.T.FAINT, TextSize = 12,
                        }, Pages.teleGrid)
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
                if not c:IsA("UIListLayout") then c:Destroy() end
        end

        Comp.createSectionHeader(scroll, "Tier Tracking", "Independent T1-T5 world tracking — live from the game's own JunkVehicle tag", 1)

        Pages.trackerCount = Comp.mk("TextLabel", {
                BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 16),
                Font = Enum.Font.GothamBold, Text = "TRACKING: 0 VEHICLES",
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
                        Font = Enum.Font.GothamBold, Text = "T" .. d.tier, TextColor3 = Comp.T.BG, TextSize = 9,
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
        Comp.createSlider(scroll, "espMaxDist", 200, 5000, 100, "Maximum tracking distance", function(v) return tostring(math.floor(v)) .. " studs" end)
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
        lbl.BackgroundColor3 = Color3.fromRGB(8, 5, 15)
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
                table.insert(parts, "<font color=\"#8E84A8\">" .. Utils.fmtDist(dist) .. "m</font>")
        end
        if CONFIG.espShowLoc ~= false and info.location then
                table.insert(parts, "<font color=\"#8E84A8\">" .. info.location .. "</font>")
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

function Notif.playSound()
        pcall(function()
                local s = Instance.new("Sound")
                s.Name = "ZCT_Sound"
                s.SoundId = Notif.SPawnsoundId
                s.Volume = 0.6
                s.Parent = PlayerGui
                s:Play()
                s.Ended:Connect(function() s:Destroy() end)
                task.delay(4, function()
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
                Size = UDim2.new(1, 0, 0, 92),
                LayoutOrder = notification.order or 0,
                ClipsDescendants = true,
        }, parent)
        Comp.corner(12, card)
        Comp.stroke(tierColor, 0.45, 1, card)

        if notification.image then
                local img = Comp.mk("ImageLabel", {
                        BackgroundColor3 = Comp.T.SHOWCASE, BorderSizePixel = 0,
                        Position = UDim2.new(0, 10, 0, 10), Size = UDim2.new(0, 72, 0, 72),
                        Image = "rbxassetid://" .. tostring(notification.image),
                        ImageColor3 = Color3.new(1.3, 1.26, 1.2),  -- brighten dark renders
                        ScaleType = Enum.ScaleType.Fit,
                }, card)
                Comp.corner(10, img)
                Comp.gradient(Color3.fromRGB(255, 255, 255), Color3.fromRGB(108, 108, 128), 90, img)
        else
                local img = Comp.mk("Frame", {
                        BackgroundColor3 = Comp.T.CARD_H, BorderSizePixel = 0,
                        Position = UDim2.new(0, 10, 0, 10), Size = UDim2.new(0, 72, 0, 72),
                }, card)
                Comp.corner(10, img)
                Comp.mk("TextLabel", {
                        BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, 0),
                        Font = Enum.Font.GothamBold, Text = "T" .. tostring(notification.tier),
                        TextColor3 = tierColor, TextSize = 18,
                }, img)
        end

        Comp.mk("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 94, 0, 10), Size = UDim2.new(1, -104, 0, 18),
                Font = Enum.Font.GothamBold,
                Text = ("T%d CAR SPAWNED"):format(notification.tier),
                TextColor3 = tierColor, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left,
        }, card)
        Comp.mk("TextLabel", {
                Name = "Vehicle",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 94, 0, 30), Size = UDim2.new(1, -104, 0, 15),
                Font = Enum.Font.GothamBold, Text = notification.name,
                TextColor3 = Comp.T.TEXT, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        Comp.mk("TextLabel", {
                Name = "Location",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 94, 0, 47), Size = UDim2.new(1, -104, 0, 14),
                Font = Enum.Font.Gotham, Text = notification.location or "?",
                TextColor3 = Comp.T.MUTED, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        Comp.mk("TextLabel", {
                Name = "Time",
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 94, 0, 63), Size = UDim2.new(1, -104, 0, 14),
                Font = Enum.Font.Code, Text = notification.time or "",
                TextColor3 = Comp.T.FAINT, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left,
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
        card.Size = UDim2.new(0, 330, 0, 92)

        if CONFIG.animations then
                local sc = Comp.mk("UIScale", {Scale = 0.88}, card)
                TweenService:Create(sc, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()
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
                task.delay(0.05, function()
                        if alive then pcall(Pages.buildNotifier) end
                end)
        end

        -- auto dismiss
        local dur = CONFIG.notifDuration or 6
        task.delay(dur, function()
                if alive and card.Parent then
                        if CONFIG.animations then
                                local sc = card:FindFirstChildOfClass("UIScale")
                                if sc then
                                        TweenService:Create(sc, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Scale = 0.9}):Play()
                                end
                                TweenService:Create(card, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                                        {BackgroundTransparency = 1}):Play()
                                task.delay(0.2, function() card:Destroy() end)
                        else
                                card:Destroy()
                        end
                end
        end)
end

function Pages.buildNotifier()
        local scroll = Shell.PAGE_DEFS[4].scroll
        for _, c in ipairs(scroll:GetChildren()) do
                if not c:IsA("UIListLayout") then c:Destroy() end
        end

        Comp.createSectionHeader(scroll, "Live Spawn Alerts",
                "Tiers 3-5 only — event-driven from the game's own spawn events", 1)
        Comp.createToggle(scroll, "notifEnabled", "Notifications enabled", "Master switch for spawn alerts", 2)
        Comp.createToggle(scroll, "notifSound", "Sound", "Uses the game's own T4/T5 spawn sound", 3)
        Comp.createSlider(scroll, "notifDuration", 2, 20, 1, "Notification duration", function(v) return tostring(v) .. "s" end)
                .row.LayoutOrder = 4
        Comp.createSlider(scroll, "notifMax", 1, 10, 1, "Max on screen", function(v) return tostring(v) end)
                .row.LayoutOrder = 5
        Comp.createDropdown(scroll, "notifPosition",
                {{label = "Right side", value = "Right"}, {label = "Left side", value = "Left"}},
                "Position").row.LayoutOrder = 6

        local tierGrid = Comp.mk("Frame", {
                Name = "TierGrid", BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
                LayoutOrder = 7,
        }, scroll)
        local tgl = Comp.mk("UIGridLayout", {
                CellSize = UDim2.new(0.5, -6, 0, 50), CellPadding = UDim2.new(0, 12, 0, 12),
                SortOrder = Enum.SortOrder.LayoutOrder,
        }, tierGrid)
        tgl.Parent = tierGrid
        local t3 = Comp.createToggle(tierGrid, "notifT3", "Tier 3 alerts", nil); t3.row.LayoutOrder = 1
        local t4 = Comp.createToggle(tierGrid, "notifT4", "Tier 4 alerts", nil); t4.row.LayoutOrder = 2
        local t5 = Comp.createToggle(tierGrid, "notifT5", "Tier 5 alerts", nil); t5.row.LayoutOrder = 3
        Comp.onConfigChanged("notifPosition", function() Shell.applyNotifPosition() end)

        Comp.createSectionHeader(scroll, "Notification History", "Last 50 alerts this session", 8)
        local clearBtn = Comp.mk("TextButton", {
                AutoButtonColor = false, BackgroundColor3 = Comp.T.CARD_H, BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 32), Text = "CLEAR HISTORY",
                Font = Enum.Font.GothamBold, TextColor3 = Comp.T.TEXT, TextSize = 11,
                LayoutOrder = 9,
        }, scroll)
        Comp.corner(8, clearBtn)
        Comp.stroke(Comp.T.STROKE, 0.2, 1, clearBtn)
        Comp.hoverable(clearBtn, Comp.T.CARD_H, Comp.T.CARD)
        clearBtn.MouseButton1Click:Connect(function()
                Notif.HISTORY = {}
                Pages.buildNotifier()
                Main.toast("Notification history cleared", "info")
        end)

        if #Notif.HISTORY == 0 then
                local empty = Comp.mk("TextLabel", {
                        BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40),
                        Text = "No alerts yet — T3/T4/T5 spawns will appear here.",
                        Font = Enum.Font.Gotham, TextColor3 = Comp.T.FAINT, TextSize = 12,
                        LayoutOrder = 10,
                }, scroll)
        else
                for i = 1, #Notif.HISTORY do
                        Comp.createNotification(scroll, Notif.HISTORY[i]).LayoutOrder = 10 + i
                end
        end
end

--]] PAGE 5 · SETTINGS ---------------------------------------------------------------
function Pages.buildSettings()
        local scroll = Shell.PAGE_DEFS[5].scroll
        for _, c in ipairs(scroll:GetChildren()) do
                if not c:IsA("UIListLayout") then c:Destroy() end
        end

        Comp.createSectionHeader(scroll, "Interface", "Premium dark theme · neon accents", 1)
        local accentDD = Comp.createDropdown(scroll, "accent",
                {{label = "Neon Violet", value = "violet"}, {label = "Deep Blue", value = "blue"},
                 {label = "Crimson", value = "crimson"}, {label = "Emerald", value = "emerald"}},
                "Accent")
        accentDD.row.LayoutOrder = 2
        if not Comp._accentHooked then
                Comp._accentHooked = true
                Comp.onConfigChanged("accent", function()
                        Comp.createToast("Rebuilding interface with new accent...", "info")
                        task.delay(0.3, function() Main.rebuildUI() end)
                end)
        end
        local scaleSlider = Comp.createSlider(scroll, "uiScale", 0.75, 1.25, 0.05, "UI scale",
                function(v) return string.format("%.2fx", v) end)
        scaleSlider.row.LayoutOrder = 3
        Comp.onConfigChanged("uiScale", function(v) Shell.applyScale(tonumber(v) or 1) end)
        Comp.createToggle(scroll, "blurEnabled", "Background blur", "Soft backdrop while the hub is open", 4)
                .row.LayoutOrder = 4
        Comp.createToggle(scroll, "animations", "Animations", "Tweens on cards, toasts and notifications", 5)
                .row.LayoutOrder = 5
        Comp.createToggle(scroll, "sidebarCollapsed", "Collapse sidebar", "Icons-only rail (auto on small screens)", 6)
                .row.LayoutOrder = 6
        Comp.onConfigChanged("blurEnabled", function(v) Shell.applyBlur(v == true) end)
        Comp.onConfigChanged("sidebarCollapsed", function(v) Shell.applyCollapsed(v == true) end)

        Comp.createSectionHeader(scroll, "Notifications & Tracker (quick)", "Mirrors of the Notifier / Tracker pages", 7)
        Comp.createToggle(scroll, "notifEnabled", "Notifications", nil).row.LayoutOrder = 8
        Comp.createToggle(scroll, "notifSound", "Notification sound", nil).row.LayoutOrder = 9
        Comp.createToggle(scroll, "espGlobal", "Global ESP", nil).row.LayoutOrder = 10
        Comp.createToggle(scroll, "espShowName", "ESP vehicle name", nil).row.LayoutOrder = 11
        Comp.createToggle(scroll, "espShowDist", "ESP distance", nil).row.LayoutOrder = 12

        Comp.createSectionHeader(scroll, "General", "Data, config and window", 13)
        local actions = Comp.mk("Frame", {
                BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 14,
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
                        Font = Enum.Font.GothamBold, TextColor3 = Comp.T.WHITE, TextSize = 11,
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
        mkBtn("CLOSE INTERFACE", false, function() Shell.close() end)
        mkBtn("REOPEN WITH P KEY", false, function() Shell.close() end)

        -- data source status card (honest transparency)
        Comp.createSectionHeader(scroll, "Data Sources & Limitations", "What is real, and what needs the server", 15)
        local srcCard = Comp.createCard(scroll, 190, 16)
        local sources = {}
        table.insert(sources, {label = "Profile replica (money, net worth, owned cars, playtime)",
                value = Profile.isConnected() and "LIVE" or "CONNECTING",
                color = Profile.isConnected() and Comp.T.GOOD or Comp.T.WARN})
        table.insert(sources, {label = "Vehicles.Data (game's own catalog)",
                value = Cat.GameVehicles and "LIVE" or "FALLBACK", color = Cat.GameVehicles and Comp.T.GOOD or Comp.T.WARN})
        table.insert(sources, {label = "Analytics.Networth (game's own formula)",
                value = Cat.GameNetworth and "LIVE" or "FALLBACK", color = Cat.GameNetworth and Comp.T.GOOD or Comp.T.WARN})
        table.insert(sources, {label = "Junkyards / JunkVehicle tag (live spawns)",
                value = "LIVE (CollectionService)", color = Comp.T.GOOD})
        table.insert(sources, {label = "Config persistence (writefile)",
                value = HAS_WRITEFILE and "SAVED" or "SESSION ONLY", color = HAS_WRITEFILE and Comp.T.GOOD or Comp.T.WARN})
        table.insert(sources, {label = "Lifetime money earned/spent, cars bought",
                value = "UNAVAILABLE — server analytics only", color = Comp.T.WARN})
        for i = 1, #sources do
                local r = sources[i]
                Comp.mk("TextLabel", {
                        BackgroundTransparency = 1,
                        Position = UDim2.new(0, 0, 0, (i - 1) * 26), Size = UDim2.new(0.62, 0, 0, 24),
                        Font = Enum.Font.Gotham, Text = r.label, TextWrapped = true,
                        TextColor3 = Comp.T.TEXT, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
                }, srcCard)
                Comp.mk("TextLabel", {
                        BackgroundTransparency = 1,
                        Position = UDim2.new(0.62, 0, 0, (i - 1) * 26), Size = UDim2.new(0.38, 0, 0, 24),
                        Font = Enum.Font.GothamBold, Text = r.value, TextWrapped = true,
                        TextColor3 = r.color, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right,
                }, srcCard)
        end
end
--]] BACKPACK TOOL INTEGRATION ------------------------------------------------------
Main.tool = nil
Main.toolPending = false

function Main.ensureTool()
        local ok, err = pcall(function()
                local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
                if not backpack then
                        if not Main.toolPending then
                                Main.toolPending = true
                                task.spawn(function()
                                        for _ = 1, 20 do
                                                if not alive then break end
                                                if LocalPlayer:FindFirstChildOfClass("Backpack") then
                                                        Main.toolPending = false
                                                        Main.ensureTool()
                                                        return
                                                end
                                                task.wait(0.5)
                                        end
                                        Main.toolPending = false
                                end)
                        end
                        return
                end
                local existing = backpack:FindFirstChild("Car Tracker")
                if existing and existing:IsA("Tool") and existing:GetAttribute("ZCT_Marker") == true then
                        Main.tool = existing
                        return
                end
                local charTool = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Car Tracker")
                if charTool and charTool:IsA("Tool") and charTool:GetAttribute("ZCT_Marker") == true then
                        Main.tool = charTool
                        return
                end
                local tool = Instance.new("Tool")
                tool.Name = "Car Tracker"
                tool.RequiresHandle = false
                tool.CanBeDropped = false
                tool.ToolTip = "ZENX Car Tracker — click to open the hub (or press P)"
                tool:SetAttribute("ZCT_Marker", true)
                tool.TextureId = ""
                bind(tool.Activated:Connect(function()
                        Shell.toggle()
                end))
                tool.Parent = backpack
                Main.tool = tool
        end)
        if not ok then warn("[ZENX] Backpack tool setup failed: " .. tostring(err)) end
end

--]] EVENT WIRING (all tracked, event-driven) ----------------------------------------
function Main.bindEvents()
        -- live junkyard vehicles: the game's own tag lifecycle
        bind(CollectionService:GetInstanceAddedSignal("JunkVehicle"):Connect(function(model)
                task.delay(0.4, function()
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
        bind(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
                Shell.checkViewport()
        end))
end

--]] CONTROLLED REFRESH LOOP (single heartbeat driver) ---------------------------------
Main.timers = {clock = 0, data = 0, scan = 0, esp = 0, tpStatus = 0}
Main.dataDirty = false

function Main.markDataDirty()
        Main.dataDirty = true
end

local function refreshDataInternal(force, skipRescan)
        Profile.trackMoney()
        if not skipRescan then LiveV.rescan() end
        if force then Main.dataDirty = true end
        if Main.dataDirty then
                Main.dataDirty = false
                if Shell.isOpen() then
                        if Shell.activePage == "dashboard" and Pages.refreshDashboard then
                                pcall(Pages.refreshDashboard)
                        end
                        if Shell.activePage == "teleport" and Pages.refreshTeleportStatuses then
                                pcall(Pages.refreshTeleportStatuses)
                        end
                end
        end
end

function Main.refreshData(force)
        return refreshDataInternal(force, false)
end

function Main.refreshVisibleData(force)
        return refreshDataInternal(force, true)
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
                if Shell.isOpen() and Shell.clockLabel then
                        Shell.clockLabel.Text = os.date("%H:%M:%S")
                end
        end
        if T.data >= 2 then
                T.data = 0
                if Shell.isOpen() then
                        Main.refreshVisibleData(true)
                end
        end
        if T.scan >= 1 then
                T.scan = 0
                local needScan = CONFIG.notifEnabled == true
                        or CONFIG.espGlobal == true
                        or Shell.isOpen()
                if needScan then
                        Main.refreshData(false)
                end
                if Shell.isOpen() and Shell.activePage == "tracker" then
                        pcall(Pages.refreshTrackerCounts)
                end
        end
        if T.esp >= 0.5 then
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
        pcall(function()
                if Shell.gui then Shell.gui:Destroy() end
                if Shell.miniGui then Shell.miniGui:Destroy() end
                if Shell.toastGui then Shell.toastGui:Destroy() end
                if Shell.notifGui then Shell.notifGui:Destroy() end
        end)
        -- drop stale references so Shell.build() re-creates them cleanly
        -- (a destroyed pill/toast stack would otherwise stay invisible)
        Shell.pill = nil
        Shell.toastGui, Shell.toastLayer = nil, nil
        Shell.notifGui, Shell.notifStack = nil, nil
        -- config-change callbacks registered by page builders point at the OLD
        -- (now destroyed) UI: drop them so pages re-register fresh ones on build
        Comp.onChange = {}
        Comp._accentHooked = nil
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
        if not alive then return end
        alive = false
        LOOPS_STOP = true
        for i = #CONNS, 1, -1 do
                pcall(function() CONNS[i]:Disconnect() end)
                table.remove(CONNS, i)
        end
        ESPSys.clearAll()
        pcall(function()
                if Shell.window then Shell.window:Destroy() end
        end)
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

--]] ZENX V2 UI LAYER — WINDUI / MIDNIGHT PURPLE -------------------------------
-- The original data, profile, catalog, teleport validation, ESP, notification,
-- persistence, and cleanup modules above are retained. This layer replaces the
-- old presentation and binds WindUI controls to the existing module functions.

local LegacyUI = {
        shellBuild = Shell.build,
        shellShow = Shell.show,
        shellClose = Shell.close,
        shellToggle = Shell.toggle,
        shellIsOpen = Shell.isOpen,
        shellGo = Shell.go,
        shellCheckViewport = Shell.checkViewport,
        shellApplyScale = Shell.applyScale,
        shellApplyCollapsed = Shell.applyCollapsed,
        shellApplyBlur = Shell.applyBlur,
        shellApplyNotifPosition = Shell.applyNotifPosition,
        compToast = Comp.createToast,
        mainToast = Main.toast,
        mainBindEvents = Main.bindEvents,
        mainRebuildUI = Main.rebuildUI,
        notifPush = Notif.push,
        refreshDashboard = Pages.refreshDashboard,
        refreshTeleportStatuses = Pages.refreshTeleportStatuses,
        refreshTrackerCounts = Pages.refreshTrackerCounts,
}

local WindUI = nil
local WindWindow = nil
local WindTabs = {}
local WindUIElementFailure = nil
local selectedVehicleName = Cat.LIST[1] and Cat.LIST[1].name or nil
local selectedTierFilter = tostring(CONFIG.teleTier or "all")
local selectedVehicleMode = CONFIG.teleMode == "catalog" and "Full Catalog" or "Live Stock"
local selectedVehicleLocation = tostring(CONFIG.teleLocation or "all")
local selectedVehicleSort = tostring(CONFIG.teleSort or "tier")
local vehicleDropdown = nil
local vehicleLocationDropdown = nil
local dashboardParagraph = nil
local vehicleStatusParagraph = nil
local trackerStatusParagraph = nil
local notifierStatusParagraph = nil

local PURPLE = Color3.fromRGB(167, 139, 250)
local PURPLE_DARK = Color3.fromRGB(91, 33, 182)
local SURFACE = Color3.fromRGB(18, 13, 32)

local function safeNotify(title, content, icon, duration)
        if not WindUI then
                warn("[ZENX] " .. tostring(title) .. ": " .. tostring(content))
                return
        end
        pcall(function()
                WindUI:Notify({
                        Title = tostring(title or "ZENX"),
                        Content = tostring(content or ""),
                        Icon = icon or "info",
                        Duration = duration or 3,
                })
        end)
end

local function safeElement(tab, method, config)
        if not tab then
                WindUIElementFailure = WindUIElementFailure or ("missing tab for " .. tostring(method))
                return nil
        end
        local ok, result = pcall(function()
                local fn = tab[method]
                if type(fn) ~= "function" then error("WindUI element missing: " .. method) end
                return fn(tab, config)
        end)
        if not ok then
                WindUIElementFailure = WindUIElementFailure or (tostring(method) .. ": " .. tostring(result))
                warn("[ZENX] WindUI " .. tostring(method) .. " failed: " .. tostring(result))
                return nil
        end
        return result
end

local function makeSection(tab, title)
        local ok, section = pcall(function()
                return tab:Section({Title = title})
        end)
        if ok and section then return section end
        if not ok then
                WindUIElementFailure = WindUIElementFailure or ("Section: " .. tostring(section))
        end
        return tab
end

local function addParagraph(tab, title, desc, icon)
        return safeElement(tab, "Paragraph", {
                Title = title,
                Desc = desc,
                Image = icon or "info",
                ImageSize = 18,
                Color = "White",
        })
end

local function addButton(tab, title, callback, icon, color)
        return safeElement(tab, "Button", {
                Title = title,
                Icon = icon or "arrow-right",
                Color = color or PURPLE,
                Callback = callback,
        })
end

local function addToggle(tab, key, title, desc)
        return safeElement(tab, "Toggle", {
                Title = title,
                Desc = desc,
                Value = CONFIG[key] == true,
                Callback = function(value)
                        Comp.set(key, value == true)
                end,
        })
end

local function addSlider(tab, key, title, minValue, maxValue, step, desc)
        return safeElement(tab, "Slider", {
                Title = title,
                Desc = desc,
                Value = {
                        Min = minValue,
                        Max = maxValue,
                        Default = tonumber(CONFIG[key]) or minValue,
                },
                Step = step,
                Callback = function(value)
                        local n = tonumber(value)
                        if n then
                                Comp.set(key, n)
                                if key == "uiScale" and WindUI and WindUI.UIScaleObj then
                                        pcall(function() WindUI.UIScaleObj.Scale = n end)
                                end
                        end
                end,
        })
end

local function addDropdown(tab, title, values, defaultValue, callback, searchable)
        return safeElement(tab, "Dropdown", {
                Title = title,
                Values = values,
                Value = defaultValue,
                SearchBarEnabled = searchable == true,
                Callback = callback,
        })
end

local updateVehicleStatus

local function vehicleOptions()
        local options = {}
        local summaries = {}
        local tierWanted = selectedTierFilter
        -- Compute each live summary once; the distance comparator previously
        -- repeated full stock scans O(n log n) times during dropdown refresh.
        for _, entry in ipairs(Cat.LIST) do
                local summary = LiveV.entryLiveSummary(entry)
                summaries[entry] = summary
                local tierOk = tierWanted == "all" or tostring(entry.tier) == tostring(tierWanted)
                local stockOk = (selectedVehicleMode == "Full Catalog" or summary ~= nil)
                        and (CONFIG.teleAvailable ~= true or (summary and summary.avail > 0))
                local locationOk = selectedVehicleLocation == "all"
                        or (summary and summary.locs and summary.locs[selectedVehicleLocation] == true)
                if tierOk and stockOk and locationOk then
                        table.insert(options, entry)
                end
        end
        table.sort(options, function(a, b)
                if selectedVehicleSort == "name" then return a.name < b.name end
                if selectedVehicleSort == "price" then return a.price > b.price end
                if selectedVehicleSort == "pricelow" then return a.price < b.price end
                if selectedVehicleSort == "dist" then
                        local sa, sb = summaries[a], summaries[b]
                        local da = sa and sa.nearestDist or math.huge
                        local db = sb and sb.nearestDist or math.huge
                        if da ~= db then return da < db end
                end
                if a.tier ~= b.tier then return a.tier > b.tier end
                return a.name < b.name
        end)
        local names = {}
        for _, entry in ipairs(options) do table.insert(names, entry.name) end
        if #names == 0 then table.insert(names, "No matching vehicles") end
        return names
end

local function refreshVehicleDropdown()
        local values = vehicleOptions()
        local found = false
        for _, name in ipairs(values) do
                if name == selectedVehicleName then found = true break end
        end
        if not found then
                selectedVehicleName = values[1] ~= "No matching vehicles" and values[1] or nil
        end
        if vehicleDropdown then
                pcall(function() vehicleDropdown:Refresh(values) end)
                if selectedVehicleName then
                        pcall(function() vehicleDropdown:Select(selectedVehicleName) end)
                end
        end
        if vehicleLocationDropdown then
                local locations = {"All locations"}
                local seen = {}
                for _, info in pairs(LiveV.tracked) do
                        if info.location and not seen[info.location] then
                                seen[info.location] = true
                                table.insert(locations, info.location)
                        end
                end
                pcall(function() vehicleLocationDropdown:Refresh(locations) end)
        end
        updateVehicleStatus()
end

local function updateDashboardText()
        if not dashboardParagraph then return end
        local money = Profile.money()
        local nw = Profile.netWorth()
        local owned = Profile.ownedVehicles()
        local playtime = Profile.playTime()
        local garages = Profile.ownedGarages()
        local garageCount = garages and (#garages + 1) or nil
        local sold = Profile.carsSold()
        local xp = Profile.xp()
        local rank = Profile.rank()
        local studs = Profile.studsDriven()
        local moneyHistory = Profile.moneyHistory or {earned = 0, spent = 0}
        local liveCount, availableCount = LiveV.liveTotals()
        local text = table.concat({
                "Player: " .. tostring(LocalPlayer.DisplayName or LocalPlayer.Name),
                "Profile replica: " .. (Profile.isConnected() and "CONNECTED" or "CONNECTING"),
                "Money: " .. (money and Utils.fmtMoney(money) or "UNAVAILABLE"),
                "Net worth: " .. (nw and Utils.fmtMoney(nw.total) or "UNAVAILABLE"),
                "Owned vehicles: " .. (owned and tostring(#owned) or "UNAVAILABLE"),
                "Garages: " .. (garageCount and tostring(garageCount) or "UNAVAILABLE"),
                "Current garage: " .. tostring(Profile.currentGarage() or "Not in a garage"),
                "Playtime: " .. (playtime and Utils.fmtPlaytime(playtime) or "UNAVAILABLE"),
                "Rank / XP: " .. (rank and tostring(rank) or "UNAVAILABLE") .. " / " .. (xp and Utils.fmtNum(xp) or "UNAVAILABLE"),
                "Cars sold: " .. (sold and Utils.fmtNum(sold) or "UNAVAILABLE"),
                "Distance driven: " .. (studs and (Utils.fmtNum(studs) .. " studs") or "UNAVAILABLE"),
                "Session earned / spent: " .. Utils.fmtMoney(moneyHistory.earned) .. " / " .. Utils.fmtMoney(moneyHistory.spent),
                "Live junk vehicles: " .. tostring(liveCount) .. " (" .. tostring(availableCount) .. " available)",
        }, "\n")
        pcall(function() dashboardParagraph:SetDesc(text) end)
end

updateVehicleStatus = function()
        if not vehicleStatusParagraph then return end
        LiveV.rescan()
        local liveCount, availableCount = LiveV.liveTotals()
        local counts = LiveV.countByTier()
        local text = string.format(
                "Live world stock: %d\nAvailable: %d\nT1: %d  |  T2: %d  |  T3: %d  |  T4: %d  |  T5: %d\nSelected: %s\nTeleport validates the target immediately before moving.",
                liveCount, availableCount, counts[1], counts[2], counts[3], counts[4], counts[5],
                tostring(selectedVehicleName or "None"))
        pcall(function() vehicleStatusParagraph:SetDesc(text) end)
end

local function updateTrackerStatus()
        if not trackerStatusParagraph then return end
        local counts = LiveV.countByTier()
        local total, available = LiveV.liveTotals()
        local text = string.format(
                "Tracking world vehicles: %d\nAvailable: %d\nTier counts — T1 %d / T2 %d / T3 %d / T4 %d / T5 %d",
                total, available, counts[1], counts[2], counts[3], counts[4], counts[5])
        pcall(function() trackerStatusParagraph:SetDesc(text) end)
end

local function buildWindUI()
        WindUIElementFailure = nil
        local ok, library = pcall(function()
                local source = game:HttpGet("https://github.com/Footagesus/WindUI/releases/download/1.6.66/main.lua")
                local loader = loadstring(source)
                if type(loader) ~= "function" then error("WindUI loader did not return a function") end
                return loader()
        end)
        if not ok or type(library) ~= "table" then
                warn("[ZENX] WindUI could not be loaded: " .. tostring(library))
                return false
        end
        WindUI = library
        pcall(function() WindUI.TransparencyValue = 0.08 end)
        pcall(function()
                WindUI:AddTheme({
                        Name = "ZenX Midnight",
                        Accent = Color3.fromRGB(139, 92, 246),
                        Background = Color3.fromRGB(10, 7, 18),
                        Outline = Color3.fromRGB(74, 52, 112),
                        Text = Color3.fromRGB(245, 240, 255),
                        Placeholder = Color3.fromRGB(148, 137, 170),
                        Button = Color3.fromRGB(91, 33, 182),
                        Icon = Color3.fromRGB(196, 181, 253),
                })
                WindUI:SetTheme("ZenX Midnight")
        end)

        local windowOk, window = pcall(function()
                return WindUI:CreateWindow({
                        Title = "ZENX",
                        Author = "CAR TRACKER  ·  PREMIUM",
                        Icon = "car-front",
                        Folder = "ZenXCarTracker",
                        Theme = "ZenX Midnight",
                        Size = UDim2.fromOffset(790, 570),
                        MinSize = Vector2.new(650, 470),
                        MaxSize = Vector2.new(1100, 820),
                        Resizable = true,
                        Acrylic = true,
                        SideBarWidth = 190,
                        HideSearchBar = false,
                        ScrollBarEnabled = true,
                })
        end)
        if not windowOk or not window then
                warn("[ZENX] WindUI window creation failed: " .. tostring(window))
                WindUI = nil
                return false
        end
        WindWindow = window
        Shell.window = window
        Shell.open = true
        Shell.activePage = "dashboard"
        pcall(function() WindUI:ToggleAcrylic(CONFIG.blurEnabled == true) end)
        pcall(function()
                if WindUI.UIScaleObj then WindUI.UIScaleObj.Scale = tonumber(CONFIG.uiScale) or 1 end
        end)
        pcall(function()
                window:Tag({Title = "V3.0.0", Color = PURPLE})
                window:Tag({Title = "MIDNIGHT PURPLE", Color = PURPLE_DARK})
                window:SetIconSize(30)
        end)
        pcall(function() window:OnOpen(function() Shell.open = true end) end)
        pcall(function() window:OnClose(function() Shell.open = false end) end)

        WindTabs.dashboard = window:Tab({Title = "Overview", Icon = "layout-dashboard", Desc = "Player intelligence and live world data"})
        WindTabs.vehicles = window:Tab({Title = "Vehicles", Icon = "car-front", Desc = "Vehicle catalog and live-stock teleport"})
        WindTabs.tracker = window:Tab({Title = "Tracker", Icon = "radar", Desc = "Tier tracking and ESP configuration"})
        WindTabs.notifier = window:Tab({Title = "Alerts", Icon = "bell-ring", Desc = "Spawn notifications and history"})
        WindTabs.settings = window:Tab({Title = "Settings", Icon = "settings-2", Desc = "Interface and configuration"})
        WindTabs.about = window:Tab({Title = "About", Icon = "info", Desc = "Data sources and limitations"})

        -- OVERVIEW ------------------------------------------------------------
        local overview = makeSection(WindTabs.dashboard, "PLAYER INTELLIGENCE")
        dashboardParagraph = addParagraph(overview, "Live profile overview", "Loading replicated player profile...", "chart-no-axes-combined")
        addButton(overview, "Refresh game data", function()
                Profile.trackMoney()
                LiveV.rescan()
                updateDashboardText()
                refreshVehicleDropdown()
                updateVehicleStatus()
                safeNotify("Data refreshed", "Profile and junkyard data were re-scanned.", "refresh-cw", 3)
        end, "refresh-cw")
        local nw = Profile.netWorth()
        local nwText = nw and Utils.fmtMoney(nw.total) or "UNAVAILABLE"
        addParagraph(overview, "Net worth", nwText .. "\nUses the game's Analytics.Networth source when available.", "wallet")
        addParagraph(overview, "Live world activity", "Event-driven JunkVehicle discovery. No fabricated stock or chat scraping.", "activity")
        updateDashboardText()

        -- VEHICLE FINDER ------------------------------------------------------
        local vehicleSection = makeSection(WindTabs.vehicles, "VEHICLE DISCOVERY")
        addParagraph(vehicleSection, "Live stock status", "Scanning current junkyard stock...", "scan-search")
        vehicleStatusParagraph = addParagraph(vehicleSection, "World stock details", "Loading live stock...", "car-front")
        addDropdown(vehicleSection, "Vehicle source", {"Live Stock", "Full Catalog"}, selectedVehicleMode, function(value)
                selectedVehicleMode = tostring(value)
                Comp.set("teleMode", selectedVehicleMode == "Full Catalog" and "catalog" or "live")
                refreshVehicleDropdown()
        end, false)
        addDropdown(vehicleSection, "Tier filter", {"All tiers", "Tier 1", "Tier 2", "Tier 3", "Tier 4", "Tier 5"},
                selectedTierFilter == "all" and "All tiers" or ("Tier " .. selectedTierFilter), function(value)
                selectedTierFilter = value == "All tiers" and "all" or tostring(value):match("%d+")
                Comp.set("teleTier", selectedTierFilter)
                refreshVehicleDropdown()
        end, false)
        local locationValues = {"All locations"}
        local seenLocations = {}
        for _, info in pairs(LiveV.tracked) do
                if info.location and not seenLocations[info.location] then
                        seenLocations[info.location] = true
                        table.insert(locationValues, info.location)
                end
        end
        vehicleLocationDropdown = addDropdown(vehicleSection, "Junkyard location", locationValues,
                selectedVehicleLocation == "all" and "All locations" or selectedVehicleLocation, function(value)
                selectedVehicleLocation = value == "All locations" and "all" or tostring(value)
                Comp.set("teleLocation", selectedVehicleLocation)
                refreshVehicleDropdown()
        end, true)
        safeElement(vehicleSection, "Toggle", {
                Title = "Available vehicles only",
                Desc = "Hide stock that is currently occupied.",
                Value = CONFIG.teleAvailable == true,
                Callback = function(value)
                        Comp.set("teleAvailable", value == true)
                        refreshVehicleDropdown()
                end,
        })
        addDropdown(vehicleSection, "Sort vehicles", {"tier", "name", "price", "pricelow", "dist"}, selectedVehicleSort, function(value)
                selectedVehicleSort = tostring(value)
                Comp.set("teleSort", selectedVehicleSort)
                refreshVehicleDropdown()
        end, false)
        vehicleDropdown = addDropdown(vehicleSection, "Search vehicle catalog", vehicleOptions(), selectedVehicleName, function(value)
                selectedVehicleName = tostring(value)
                if selectedVehicleName == "No matching vehicles" then selectedVehicleName = nil end
                updateVehicleStatus()
        end, true)
        addButton(vehicleSection, "Teleport to selected live vehicle", function()
                local entry = selectedVehicleName and Cat.byName[selectedVehicleName]
                if not entry then
                        safeNotify("No vehicle selected", "Choose a catalog entry first.", "alert-circle", 3)
                        return
                end
                LiveV.teleportTo(entry)
                updateVehicleStatus()
        end, "map-pin", PURPLE)
        addButton(vehicleSection, "Refresh live stock", function()
                LiveV.rescan()
                local newLocations = {"All locations"}
                local seen = {}
                for _, info in pairs(LiveV.tracked) do
                        if info.location and not seen[info.location] then
                                seen[info.location] = true
                                table.insert(newLocations, info.location)
                        end
                end
                refreshVehicleDropdown()
                updateVehicleStatus()
                safeNotify("Live stock refreshed", "World vehicle data has been re-scanned.", "refresh-cw", 2)
        end, "refresh-cw")
        addParagraph(vehicleSection, "Teleport safety", "Targets are revalidated immediately before movement. Vehicles marked IN USE remain identified as occupied by the original logic.", "shield-check")
        updateVehicleStatus()

        -- TRACKER / ESP -------------------------------------------------------
        local tracker = makeSection(WindTabs.tracker, "TIER TRACKING")
        trackerStatusParagraph = addParagraph(tracker, "Live tier counts", "Scanning...", "radar")
        addToggle(tracker, "espGlobal", "Global ESP", "Master switch for all tier billboards and highlights.")
        addToggle(tracker, "espT1", "Tier 1 tracking", "Track T1 junkyard stock.")
        addToggle(tracker, "espT2", "Tier 2 tracking", "Track T2 junkyard stock.")
        addToggle(tracker, "espT3", "Tier 3 tracking", "Track T3 junkyard stock.")
        addToggle(tracker, "espT4", "Tier 4 tracking", "Track T4 junkyard stock.")
        addToggle(tracker, "espT5", "Tier 5 tracking", "Track T5 junkyard stock.")
        local espSection = makeSection(WindTabs.tracker, "ESP DISPLAY")
        addToggle(espSection, "espShowName", "Vehicle name", "Show the vehicle name on each billboard.")
        addToggle(espSection, "espShowTier", "Tier label", "Show the T1–T5 tier chip.")
        addToggle(espSection, "espShowDist", "Distance", "Show distance from your character.")
        addToggle(espSection, "espShowPrice", "Junk price", "Show the live junkyard price.")
        addToggle(espSection, "espShowLoc", "Junkyard location", "Show the source junkyard name.")
        addToggle(espSection, "espHighlight", "Vehicle highlight", "Add an outline to tracked junk vehicles.")
        addToggle(espSection, "espSortDist", "Distance sorting", "Prioritize nearest vehicles for visible labels.")
        addSlider(espSection, "espMaxDist", "Maximum tracking distance", 200, 5000, 100, "Studs")
        addSlider(espSection, "espMaxLabels", "Maximum visible labels", 5, 100, 1, "Billboard limit")
        addDropdown(espSection, "Name color mode", {"tier", "custom"}, CONFIG.espColorMode or "tier", function(value)
                Comp.set("espColorMode", value)
        end, false)
        addDropdown(espSection, "Custom ESP color", {"violet", "blue", "green", "red", "gold", "white"}, CONFIG.espCustomColor or "violet", function(value)
                Comp.set("espCustomColor", value)
        end, false)
        updateTrackerStatus()

        -- NOTIFIER ------------------------------------------------------------
        local alerts = makeSection(WindTabs.notifier, "LIVE SPAWN ALERTS")
        addParagraph(alerts, "Notification source", "Alerts are generated from the game's CollectionService JunkVehicle events. Tiers 3–5 are deduplicated by spawn ID.", "bell-ring")
        addToggle(alerts, "notifEnabled", "Notifications enabled", "Master switch for spawn alerts.")
        addToggle(alerts, "notifSound", "Notification sound", "Play the existing in-game spawn sound.")
        addToggle(alerts, "notifT3", "Tier 3 alerts", "Notify on new T3 spawns.")
        addToggle(alerts, "notifT4", "Tier 4 alerts", "Notify on new T4 spawns.")
        addToggle(alerts, "notifT5", "Tier 5 alerts", "Notify on new T5 spawns.")
        addSlider(alerts, "notifDuration", "Notification duration", 2, 20, 1, "Seconds")
        addSlider(alerts, "notifMax", "Maximum simultaneous alerts", 1, 10, 1, "On-screen limit")
        addParagraph(alerts, "Notification placement", "WindUI manages the notification stack placement automatically.", "align-right")
        notifierStatusParagraph = addParagraph(alerts, "Recent alert history", "No new alerts this session.", "history")
        addButton(alerts, "Clear notification history", function()
                Notif.HISTORY = {}
                if notifierStatusParagraph then
                        pcall(function() notifierStatusParagraph:SetDesc("Notification history cleared.") end)
                end
                safeNotify("History cleared", "Spawn alert history has been cleared.", "trash-2", 2)
        end, "trash-2")

        -- SETTINGS ------------------------------------------------------------
        local appearance = makeSection(WindTabs.settings, "APPEARANCE")
        addParagraph(appearance, "Midnight Purple", "Dark surfaces, violet highlights, restrained transparency and a compact developer layout.", "palette")
        addDropdown(appearance, "ESP accent preference", {"violet", "blue", "crimson", "emerald"}, CONFIG.accent or "violet", function(value)
                Comp.set("accent", value)
        end, false)
        addSlider(appearance, "uiScale", "UI scale preference", 0.75, 1.25, 0.05, "Saved preference; WindUI controls its own responsive layout.")
        addToggle(appearance, "animations", "Animations", "Enable the original tracker animation behavior.")
        safeElement(appearance, "Toggle", {
                Title = "Acrylic background blur",
                Desc = "Toggle WindUI's acrylic backdrop effect.",
                Value = CONFIG.blurEnabled == true,
                Callback = function(value)
                        Comp.set("blurEnabled", value == true)
                        pcall(function() WindUI:ToggleAcrylic(value == true) end)
                end,
        })
        local general = makeSection(WindTabs.settings, "DATA & CONFIGURATION")
        addParagraph(general, "Configuration storage", HAS_WRITEFILE and "File persistence available. Settings are stored in zct_config.json." or "File persistence unavailable. Settings are session-only in this environment.", "save")
        addButton(general, "Refresh game data", function()
                Main.refreshData(true)
                updateDashboardText()
                refreshVehicleDropdown()
                updateVehicleStatus()
                updateTrackerStatus()
                safeNotify("Refresh complete", "Profile and world data re-scanned.", "refresh-cw", 3)
        end, "refresh-cw")
        addButton(general, "Restore default settings", function()
                Conf.reset()
                safeNotify("Defaults restored", "Re-execute ZenX V2 to rebuild all control defaults.", "rotate-ccw", 4)
        end, "rotate-ccw")
        addButton(general, "Close ZenX", function()
                Shell.close()
        end, "x")

        -- ABOUT / DATA TRANSPARENCY ------------------------------------------
        local about = makeSection(WindTabs.about, "ZENX CAR TRACKER")
        addParagraph(about, "Version 3.0.0", "WindUI presentation · Midnight Purple theme · original ZenX data modules retained.", "badge-check")
        addParagraph(about, "Verified data sources", "Player money, XP, playtime, cars and garages: replicated player profile. Net worth: game's Analytics.Networth module when available. Live stock: CollectionService JunkVehicle tag and its attributes. Vehicle catalog: game's Vehicles.Data module with built-in fallback.", "database")
        addParagraph(about, "Unavailable fields", "Lifetime money earned/spent, total cars purchased and historical net-worth change are not exposed by the client profile source. These are intentionally not fabricated.", "shield-alert")
        addParagraph(about, "Controls", "RightShift toggles the window. P toggles the window. Escape closes it. The Car Tracker backpack tool also opens the interface.", "keyboard")

        if WindUIElementFailure then
                error("WindUI controls did not load: " .. tostring(WindUIElementFailure))
        end
        return true
end

-- WindUI-compatible shell facade used by the retained engine modules.
function Shell.isOpen()
        return Shell.open == true and Shell.window ~= nil
end
function Shell.show()
        Shell.open = true
        if Shell.window then pcall(function() Shell.window:Open() end) end
end
function Shell.close()
        Shell.open = false
        if Shell.window then pcall(function() Shell.window:Close() end) end
end
function Shell.toggle()
        if Shell.window then
                pcall(function() Shell.window:Toggle() end)
                Shell.open = not Shell.open
        end
end
function Shell.go(pageId)
        Shell.activePage = pageId
        -- WindUI owns tab selection; the method is retained for legacy callbacks.
end
function Shell.checkViewport() end
function Shell.applyScale(v)
        CONFIG.uiScale = math.clamp(tonumber(v) or 1, 0.75, 1.25)
        pcall(function()
                if WindUI and WindUI.UIScaleObj then WindUI.UIScaleObj.Scale = CONFIG.uiScale end
        end)
        Conf.save()
end
function Shell.applyCollapsed(collapsed)
        -- WindUI owns its sidebar layout; retain the canonical callback contract
        -- without mutating the library's internal layout or changing its appearance.
        CONFIG.sidebarCollapsed = collapsed == true
end
function Shell.applyBlur(on)
        pcall(function()
                if WindUI then WindUI:ToggleAcrylic(on == true) end
        end)
end
function Shell.applyNotifPosition() end

function Comp.createToast(message, toastType)
        local icons = {success = "check-circle", error = "x-circle", warning = "alert-triangle", info = "info"}
        safeNotify("ZENX", message, icons[toastType] or "info", 3)
end
function Main.toast(message, kind)
        Comp.createToast(message, kind)
end

-- Replace legacy UI-dependent refreshers with WindUI paragraph refreshers.
function Pages.refreshDashboard()
        updateDashboardText()
end
function Pages.refreshTeleportStatuses(skipRebuild)
        -- WindUI renders a status paragraph/dropdown rather than legacy vehicle cards.
        updateVehicleStatus()
end
function Pages.refreshTrackerCounts()
        updateTrackerStatus()
end

-- Keep event-driven discovery and notification history, but render alerts through
-- WindUI instead of the legacy custom toast stack.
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
        Notif.count = Notif.count + 1
        safeNotify(
                "TIER " .. tostring(info.tier) .. " SPAWN DETECTED",
                tostring(info.entry.name) .. "\n" .. tostring(info.location or "Unknown junkyard"),
                "car-front",
                tonumber(CONFIG.notifDuration) or 6)
        if notifierStatusParagraph then
                local lines = {}
                for i = 1, math.min(#Notif.HISTORY, 8) do
                        local item = Notif.HISTORY[i]
                        table.insert(lines, string.format("T%d · %s · %s", item.tier, item.name, item.time))
                end
                pcall(function() notifierStatusParagraph:SetDesc(table.concat(lines, "\n")) end)
        end
end

function Main.bindEvents()
        bind(CollectionService:GetInstanceAddedSignal("JunkVehicle"):Connect(function(model)
                task.delay(0.4, function()
                        if alive then LiveV.register(model, true) end
                end)
        end))
        bind(CollectionService:GetInstanceRemovedSignal("JunkVehicle"):Connect(function(model)
                LiveV.unregister(model)
        end))
        bind(Players.LocalPlayer.CharacterAdded:Connect(function()
                task.wait(0.5)
                if alive then Main.ensureTool() end
        end))
        bind(UserInputService.InputBegan:Connect(function(input, gameProcessed)
                if gameProcessed then return end
                if input.KeyCode == Enum.KeyCode.P or input.KeyCode == Enum.KeyCode.RightShift then
                        Shell.toggle()
                elseif input.KeyCode == Enum.KeyCode.Escape then
                        if Shell.isOpen() then Shell.close() end
                end
        end))
end

function Main.rebuildUI()
        safeNotify("ZenX", "Re-execute ZenX V2 to rebuild the WindUI interface.", "refresh-cw", 3)
end

-- BOOT -----------------------------------------------------------------------
local function boot()
        Conf.load()
        Pages.teleportFilter.tier = tostring(CONFIG.teleTier or "all")
        Pages.teleportFilter.sort = tostring(CONFIG.teleSort or "tier")
        local savedLoc = CONFIG.teleLocation
        if type(savedLoc) == "string" then Pages.teleportFilter.location = savedLoc end

        Profile.connect()
        LiveV.rescan()

        local buildOk, uiLoaded = pcall(buildWindUI)
        if not buildOk then
                warn("[ZENX] WindUI build failed; using built-in interface: " .. tostring(uiLoaded))
                uiLoaded = false
        end
        if not uiLoaded then
                pcall(function()
                        if WindWindow and type(WindWindow.Destroy) == "function" then
                                WindWindow:Destroy()
                        end
                end)
                WindWindow = nil
                Shell.window = nil
                WindTabs = {}
                -- Fall back to the original interface if WindUI cannot be fetched.
                Shell.build = LegacyUI.shellBuild
                Shell.show = LegacyUI.shellShow
                Shell.close = LegacyUI.shellClose
                Shell.toggle = LegacyUI.shellToggle
                Shell.isOpen = LegacyUI.shellIsOpen
                Shell.go = LegacyUI.shellGo
                Shell.checkViewport = LegacyUI.shellCheckViewport
                Shell.applyScale = LegacyUI.shellApplyScale
                Shell.applyCollapsed = LegacyUI.shellApplyCollapsed
                Shell.applyBlur = LegacyUI.shellApplyBlur
                Shell.applyNotifPosition = LegacyUI.shellApplyNotifPosition
                Comp.createToast = LegacyUI.compToast
                Main.toast = LegacyUI.mainToast
                Main.bindEvents = LegacyUI.mainBindEvents
                Main.rebuildUI = LegacyUI.mainRebuildUI
                Notif.push = LegacyUI.notifPush
                Pages.refreshDashboard = LegacyUI.refreshDashboard
                Pages.refreshTeleportStatuses = LegacyUI.refreshTeleportStatuses
                Pages.refreshTrackerCounts = LegacyUI.refreshTrackerCounts
                Shell.PAGE_DEFS = {}
                table.insert(Shell.PAGE_DEFS, {id = "dashboard", title = "Dashboard", icon = "DB", build = Pages.buildDashboard})
                table.insert(Shell.PAGE_DEFS, {id = "teleport", title = "Teleport", icon = "TP", build = Pages.buildTeleport, rebuild = false})
                table.insert(Shell.PAGE_DEFS, {id = "tracker", title = "Tracker", icon = "TR", build = Pages.buildTracker})
                table.insert(Shell.PAGE_DEFS, {id = "notifier", title = "Notifier", icon = "NT", build = Pages.buildNotifier})
                table.insert(Shell.PAGE_DEFS, {id = "settings", title = "Settings", icon = "ST", build = Pages.buildSettings})
                Shell.build()
                Shell.checkViewport()
                Main.bindEvents()
                Main.ensureTool()
                bind(RunService.Heartbeat:Connect(function(dt) Main.heartbeat(dt) end))
                Shell.show()
                return
        end

        Main.bindEvents()
        Main.ensureTool()
        bind(RunService.Heartbeat:Connect(function(dt)
                Main.heartbeat(dt)
        end))
        task.spawn(function()
                while alive do
                        task.wait(3)
                        if alive and Shell.isOpen() then
                                refreshVehicleDropdown()
                                updateDashboardText()
                                updateTrackerStatus()
                        end
                end
        end)
        Shell.show()
        task.delay(0.8, function()
                if alive then
                        local n = 0
                        for _ in pairs(LiveV.tracked) do n = n + 1 end
                        safeNotify("ZENX V2 READY", string.format("%d junk vehicles currently tracked · Midnight Purple", n), "check-circle", 4)
                end
        end)
end

boot()

-- Re-execute safety: the previous instance is cleaned up before this build starts.
-- (guard registered above in genv.__ZENX_CAR_TRACKER_CLEANUP)
