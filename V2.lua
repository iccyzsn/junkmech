--[=[
================================================================================
 ZENX CAR TRACKER — PREMIUM SCRIPT HUB  ·  v2.2.1 (perf pass)
 Game: [UPD] Junk Mechanics · PlaceId 70435795041539
================================================================================
 SINGLE-FILE EXECUTOR SCRIPT (client-side only, authorized game interfaces).

 Data sources (real, replicated):
   - Player profile via ReplicaClient (Economy / Garage / Trading / Stats / Profile)
   - Net worth via game's Analytics.Networth (falls back to cash+vehicles)
   - Live junkyard cars via CollectionService tag "JunkVehicle"
   - Catalog mirrors ReplicatedStorage.Shared.Data.Vehicles.Data

 UNAVAILABLE (honestly shown, never faked):
   - Lifetime earned/spent, lifetime cars purchased, historical net worth %

 v2.2.1 perf:
   - lazy page build (no tab-switch rebuild)
   - coalesced dirty-flag data loop (0.5s)
   - throttled LiveV.rescan (0.5s)
   - memoized Cat.price / Cat.junkyardName
   - non-blocking module warmup + Profile.connect
   - slider drag batches disk writes
   - ESP iterates every 3rd frame, distance + cap gated
================================================================================
]=]

-- Services
local Players            = game:GetService("Players")
local RunService         = game:GetService("RunService")
local TweenService       = game:GetService("TweenService")
local UserInputService   = game:GetService("UserInputService")
local CollectionService  = game:GetService("CollectionService")
local HttpService        = game:GetService("HttpService")
local Workspace          = game:GetService("Workspace")
local Lighting           = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer
while LocalPlayer == nil do task.wait(0.05); LocalPlayer = Players.LocalPlayer end
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui", 10)

-- Environment guards
local genv = _G
do
    local ok = pcall(function() genv = getgenv and getgenv() or _G end)
    if not ok then genv = _G end
end
local HAS_WRITEFILE, HAS_READFILE = false, false
pcall(function()
    if type(writefile) == "function" then HAS_WRITEFILE = true end
    if type(readfile) == "function"  then HAS_READFILE  = true end
end)

-- Duplicate-instance cleanup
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

local Utils, Conf, Cat, Profile, LiveV = {}, {}, {}, {}, {}
local ESPSys, Notif, Comp, Shell, Pages, Main = {}, {}, {}, {}, {}, {}

local VERSION     = "2.2.1"
local BUILD       = "Junk Mechanics · PlaceId 70435795041539"
local CONFIG_FILE = "zct_config.json"

local CONNS = {}
local LOOPS_STOP = false
local alive = true

local function bind(conn)
    if conn then table.insert(CONNS, conn) end
    return conn
end
local function bindAll(list)
    for i = 1, #list do bind(list[i]) end
end

-- ============================================================ CONFIG =========
local CONFIG_DEFAULT = {
    uiScale         = 1,
    accent          = "violet",
    blurEnabled     = true,
    animations      = true,
    sidebarCollapsed= false,
    -- esp
    espGlobal       = true,
    espT1 = false, espT2 = false, espT3 = true, espT4 = true, espT5 = true,
    espShowName     = true, espShowTier = true, espShowDist = true,
    espShowPrice    = true, espShowLoc  = true,
    espHighlight    = true,
    espMaxDist      = 2000,
    espMaxLabels    = 30,
    espColorMode    = "tier",
    espCustomColor  = "violet",
    espSortDist     = true,
    -- notifier
    notifEnabled    = true,
    notifSound      = true,
    notifDuration   = 6,
    notifMax        = 4,
    notifPosition   = "Right",
    notifT3 = true, notifT4 = true, notifT5 = true,
    -- teleport page
    teleMode        = "live",
    teleAvailable   = true,
    teleTier        = "all",
    teleLocation    = "all",
    teleSort        = "tier",
    -- pill drag position (normalized viewport)
    pillX           = 0.02,
    pillY           = 0.94,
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

-- ============================================================ CATALOG ========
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
    {name="Civix RK",                tier=2, price=48500,   engine="L6",    profit=0.5,   slug="civix-rk",              image=128300538310608},
    {name="Minton Club S",           tier=2, price=48500,   engine="L4",    profit=0.5,   slug="cooper-s",              image=114964342762020},
    {name="Bavari 325 E36",          tier=2, price=52700,   engine="L6",    profit=0.5,   slug="bmw-e36",               image=107687023500535},
    {name="Mizdo Miato",             tier=2, price=52700,   engine="L4",    profit=0.5,   slug="mazda-miata-na",        image=127017023885050},
    {name="Mizdo XR-8",              tier=2, price=52700,   engine="L6",    profit=0.5,   slug="rx8",                   image=112462250609828},
    {name="Hondo Integral",          tier=2, price=55700,   engine="L4",    profit=0.5,   slug="hondo-integral",        image=77162175573994},
    {name="Revolution",              tier=2, price=56500,   engine="L4",    profit=0.5,   slug="revolution",            image=90373620932824},
    -- Tier 3 (17)
    {name="Subari WRX",              tier=3, price=60600,   engine="L4",    profit=0.651, slug="subaru",                image=133330639153070},
    {name="Toyoda GR Corolo",        tier=3, price=60600,   engine="L4",    profit=0.651, slug="toyota-gr-corolla",     image=133330639153070},
    {name="Falcon Foco RS",          tier=3, price=75500,   engine="L4",    profit=0.5301,slug="ford",                  image=80578885100909},
    {name="Falcon Stallion GT",      tier=3, price=89000,   engine="V6",    profit=0.5115,slug="mustang",               image=140379527941138},
    {name="Falcon F-150 Thunderbolt",tier=3, price=98000,   engine="V8",    profit=0.5115,slug="falcon-f150",           image=128068819350503},
    {name="Nitson 350Z",             tier=3, price=101800,  engine="V6",    profit=0.5115,slug="nissan",                image=87705668982270},
    {name="Tonyoda Supro",           tier=3, price=101800,  engine="L6",    profit=0.5115,slug="toyota-supra-mk3",      image=135316111916680},
    {name="Hondo R2000",             tier=3, price=104000,  engine="L6",    profit=0.5115,slug="s2000",                 image=99128042638748},
    {name="Leksoh IZ 350",           tier=3, price=105000,  engine="V6",    profit=0.5115,slug="lexus-is350",           image=99021790384394},
    {name="Crylon 300 S8",           tier=3, price=113500,  engine="V6",    profit=0.5115,slug="300-srt8",              image=112022737036831},
    {name="GRO Juzge",               tier=3, price=118000,  engine="V6",    profit=0.5115,slug="gro-juzge",             image=136037308607490},
    {name="Chevlon Camero SS",       tier=3, price=125000,  engine="V6",    profit=0.5208,slug="camaro",                image=138218752807382},
    {name="Cadicol BTS-5",           tier=3, price=129000,  engine="V6",    profit=0.5115,slug="cadicol-bts-5",         image=90572839940947},
    {name="Bull Pursuit SRT 392",    tier=3, price=135000,  engine="V8",    profit=0.5115,slug="dodge-charger",         image=138858612554991},
    {name="Bavari 346 Junk Edition", tier=3, price=150000,  engine="V6",    profit=0.5,   slug="bavari-346-je",         image=139220491744464},
    {name="Mercer 190i",             tier=3, price=150000,  engine="V6",    profit=0.5,   slug="mercer-190i",           image=115286006625327},
    {name="Bavari W2",               tier=3, price=175000,  engine="L6",    profit=0.4278,slug="bavaris-w2",            image=131882136824848},
    -- Tier 4 (17)
    {name="Chevlon Corbeta S6",      tier=4, price=167500,  engine="V8",    profit=0.55,  slug="corbeta-s6",            image=120149052347040},
    {name="Phoenix Firehawk",        tier=4, price=167500,  engine="V8",    profit=0.55,  slug="phoenix-firehawk",      image=131209001207433},
    {name="Anto Marto",              tier=4, price=196000,  engine="V8",    profit=0.5,   slug="aston-2018",            image=93902148470398},
    {name="Falcon Stallion Cobra APT",tier=4,price=215000,  engine="V8",    profit=0.3,   slug="cobra-apt",             image=78033835513973},
    {name="Bavari W4",               tier=4, price=250000,  engine="L6",    profit=0.4,   slug="bmw",                   image=123995069764888},
    {name="Bull Pursuit R/T '70",    tier=4, price=250000,  engine="HEMI-V8-6.2L", profit=0.55, slug="pursuit-1970",     image=83764934305831},
    {name="Hondo NZX",               tier=4, price=284500,  engine="V6",    profit=0.35,  slug="honda-nsx",             image=132116860513348},
    {name="DTX 777",                 tier=4, price=300000,  engine="V8",    profit=0.33,  slug="dtx-777",               image=92501644873753},
    {name="Falcon Deuce Roadster",   tier=4, price=302000,  engine="V8",    profit=0.55,  slug="hot-rod",               image=71791244441157},
    {name="Plymont Fury",            tier=4, price=302000,  engine="V8",    profit=0.55,  slug="fury",                  image=113054415306370},
    {name="Avanti RZ K8",            tier=4, price=320000,  engine="V8",    profit=0.33,  slug="avanti-rz-k8",          image=139616388719745},
    {name="Mercer M21",              tier=4, price=320000,  engine="V6",    profit=0.33,  slug="mercer-m21",            image=106621834811084},
    {name="Mercer SL650",            tier=4, price=320000,  engine="V12",   profit=0.33,  slug="mercedes-sl650",        image=106621834811084},
    {name="Deep Stormclaw",          tier=4, price=340700,  engine="V8",    profit=0.33,  slug="deep-stormclaw",        image=139579316437198},
    {name="Nitson GR-T",             tier=4, price=394000,  engine="V6",    profit=0.33,  slug="nissan-gtr",            image=139657469813404},
    {name="Vipz-16",                 tier=4, price=450000,  engine="V8",    profit=0.33,  slug="viper-2016",            image=121135002259948},
    {name="Chevlon Camero Priest",   tier=4, price=525000,  engine="V8",    profit=0.56,  slug="camero-priest",         image=106235580959089},
    -- Tier 5 (20)
    {name="Mercer AMV TG-S",         tier=5, price=619800,  engine="V8",    profit=0.3,   slug="mercedes",              image=113460298631877},
    {name="Falcon Stallion Cobra RT500",tier=5,price=705000,engine="V8",    profit=0.3,   slug="cobra-rt500",           image=92990563806321},
    {name="Avanti R8",               tier=5, price=728000,  engine="V10",   profit=0.3,   slug="avanti-r8",             image=133483039634133},
    {name="Chevlon Corbeta SR1",     tier=5, price=867500,  engine="V8",    profit=0.3,   slug="corbeta-sr1",           image=108254214896588},
    {name="Bull Pursuit Hellhack",   tier=5, price=920000,  engine="HEMI-V8-6.2L", profit=0.33, slug="bull-pursuit-hellhack", image=136767469997056},
    {name="Mercer Monarch GXL",      tier=5, price=930000,  engine="V8",    profit=0.4,   slug="monarch-gxl",           image=81750398967221},
    {name="Bullhorn RT 10",          tier=5, price=1000000, engine="V10",   profit=0.25,  slug="bullhorn-rt10",         image=88970162627572},
    {name="Loren 570Z",              tier=5, price=1050000, engine="V8",    profit=0.25,  slug="mclaren-570s",          image=81448200765568},
    {name="Falcon TG",               tier=5, price=1250000, engine="V8",    profit=0.25,  slug="ford-gt",               image=134688016705810},
    {name="Deep Hellhack",           tier=5, price=1345000, engine="HEMI-V8-6.2L", profit=0.15, slug="deep-hellhack",    image=138615923588938},
    {name="Leksoh LPR",              tier=5, price=1380000, engine="V10",   profit=0.25,  slug="leksoh-lpr",            image=76119580352108},
    {name="Loren 765LZ",             tier=5, price=1450000, engine="V8",    profit=0.25,  slug="mclaren-765lt",         image=75132880839815},
    {name="Cavaretti Pelirogo 512",  tier=5, price=1700000, engine="V12",   profit=0.2,   slug="cavaretti-512",         image=128247491578221},
    {name="Ferdinand 119 CS",        tier=5, price=2500000, engine="L6",    profit=0.2,   slug="ferdinand-119-cs",      image=112823647797388},
    {name="Ferdinand 119 RSR3",      tier=5, price=2500000, engine="L6",    profit=0.2,   slug="ferdinand-119-rsr3",    image=98925939951317},
    {name="Mizdo 787B",              tier=5, price=2500000, engine="V8",    profit=0.35,  slug="mazda-787b",            image=110988801766829},
    {name="Mordell MT900",           tier=5, price=2800000, engine="V8",    profit=0.35,  slug="mosler-mt900",          image=127370703026610},
    {name="Pegaso Gallante SL",      tier=5, price=3428000, engine="V10",   profit=0.2,   slug="pegaso-gallante",       image=102452484051524},
    {name="Pegaso Tornado GRO",      tier=5, price=3428000, engine="V10",   profit=0.2,   slug="pegaso-tornado-gro",    image=119086739721154},
    {name="Mercer TK-LT",            tier=5, price=4500000, engine="V12",   profit=0.1,   slug="mercer-tk-lt",          image=108914036625515},
}

function Utils.norm(s)
    s = tostring(s or ""):lower()
    s = s:gsub("%s+", "")
    s = s:gsub("[^%w]", "")
    return s
end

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
    Cat.TIER_COUNTS[e.tier] = Cat.TIER_COUNTS[e.tier] + 1
end

-- Non-blocking module warmup + memoized reads
Cat.GameVehicles, Cat.GamePricing, Cat.GameNetworth,
Cat.GameJunkyards, Cat.GameTierColors = nil, nil, nil, nil, nil
Cat._priceCache    = {}
Cat._junkNameCache = {}

Cat.JUNKYARD_NAMES = {
    [1] = "Roadside Junkyard",
    [2] = "Industrial Junkyard",
    [3] = "Regional Junkyard",
    [4] = "Elite Junkyard",
}

Cat.TIER_COLOR = {
    [1] = Color3.fromRGB(200, 200, 200),
    [2] = Color3.fromRGB(140, 255, 140),
    [3] = Color3.fromRGB(120, 220, 255),
    [4] = Color3.fromRGB(200, 140, 255),
    [5] = Color3.fromRGB(255, 196, 80),
}

local function warmGameModules()
    local ok, sharedData = pcall(function()
        local RS = game:GetService("ReplicatedStorage")
        local shared = RS:FindFirstChild("Shared")
        if not shared then return nil end
        return shared:FindFirstChild("Data")
    end)
    if not (ok and sharedData) then return end

    local function load(path, sink)
        local ok2, mod = pcall(function()
            local cur = sharedData
            for i = 1, #path do
                if not cur then return nil end
                cur = cur:FindFirstChild(path[i])
                if not cur then return nil end
            end
            return require(cur)
        end)
        if ok2 and type(mod) == "table" then sink(mod) end
    end

    load({"Vehicles", "Data"},       function(m) Cat.GameVehicles   = m end)
    load({"Vehicles", "Pricing"},    function(m) Cat.GamePricing    = m end)
    load({"Analytics", "Networth"},  function(m) Cat.GameNetworth   = m end)
    load({"Junk", "Junkyards"},      function(m) Cat.GameJunkyards  = m end)
    load({"Vehicles", "TierColors"}, function(m) Cat.GameTierColors = m end)

    if Cat.GameTierColors then
        for tier = 1, 5 do
            local c = Cat.GameTierColors[tier] or Cat.GameTierColors[tostring(tier)]
            if typeof and typeof(c) == "Color3" then Cat.TIER_COLOR[tier] = c end
        end
    end
end
task.spawn(warmGameModules)

function Cat.price(entry)
    if not entry then return 0 end
    local cached = Cat._priceCache[entry]
    if cached ~= nil then return cached end
    local v = entry.price or 0
    if Cat.GameVehicles then
        local ok, p = pcall(function()
            local d = Cat.GameVehicles[entry.name]
            if type(d) == "table" and type(d.Price) == "number" then return d.Price end
        end)
        if ok and type(p) == "number" then v = p end
    end
    Cat._priceCache[entry] = v
    return v
end

function Cat.junkyardName(grade)
    local cached = Cat._junkNameCache[grade]
    if cached then return cached end
    local name = nil
    if Cat.GameJunkyards then
        local ok, n = pcall(function()
            local g = Cat.GameJunkyards.ByGrade and Cat.GameJunkyards.ByGrade[grade]
            if g and type(g.DisplayName) == "string" then return g.DisplayName end
        end)
        if ok and type(n) == "string" then name = n end
    end
    name = name or Cat.JUNKYARD_NAMES[grade] or ("Junkyard " .. tostring(grade or "?"))
    Cat._junkNameCache[grade] = name
    return name
end

-- ============================================================ PROFILE ========
Profile.replica     = nil
Profile.sources     = {}
Profile.sessionMoneyBase = nil
Profile.moneyHistory = {last = nil, earned = 0, spent = 0}

function Profile.isConnected() return Profile.replica ~= nil end

function Profile.connect()
    task.spawn(function()
        pcall(function()
            local RS = game:GetService("ReplicatedStorage")
            local shared = RS:FindFirstChild("Shared")
            if not shared then return end
            local libs     = shared:FindFirstChild("Libs")
            local dataRoot = shared:FindFirstChild("Data")
            if not (libs and dataRoot) then return end
            local profiles   = dataRoot:FindFirstChild("Profiles")
            local replicaMod = libs:FindFirstChild("ReplicaClient")
            local schemaMod  = profiles and profiles:FindFirstChild("PlayerProfileSchema")
            if not (replicaMod and schemaMod) then return end
            local ReplicaClient = require(replicaMod)
            local Schema        = require(schemaMod)
            if not (ReplicaClient and Schema and Schema.ReplicaToken) then return end
            bind(ReplicaClient.OnNew(Schema.ReplicaToken, function(replica)
                Profile.replica = replica
                table.insert(Profile.sources, "ReplicaClient profile (server-authoritative)")
                local function hook(path)
                    pcall(function()
                        bind(replica:OnSet(path, function() Main.markDataDirty() end))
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
            end))
        end)
    end)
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
    end)
    if ok then return v end
end

function Profile.xp()
    local r = Profile.replica
    if not r then return nil end
    local ok, v = pcall(function()
        local p = r.Data and r.Data.Profile
        if type(p) == "table" then return num(p.XP) end
    end)
    if ok then return v end
end

function Profile.playTime()
    local r = Profile.replica
    if not r then return nil end
    local ok, v = pcall(function()
        local s = r.Data and r.Data.Stats
        if type(s) == "table" then return num(s.PlayTime) end
    end)
    if ok then return v end
end

function Profile.carsSold()
    local r = Profile.replica
    if not r then return nil end
    local ok, v = pcall(function()
        local s = r.Data and r.Data.Stats
        if type(s) == "table" then return num(s.CarsSold) end
    end)
    if ok then return v end
end

function Profile.studsDriven()
    local r = Profile.replica
    if not r then return nil end
    local ok, v = pcall(function()
        local s = r.Data and r.Data.Stats
        if type(s) == "table" then return num(s.StudsDriven) end
    end)
    if ok then return v end
end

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
end

function Profile.currentGarage()
    local r = Profile.replica
    if not r then return nil end
    local ok, v = pcall(function()
        local garage = r.Data and r.Data.Garage
        if type(garage) == "table" and type(garage.CurrentGarage) == "string" then
            return garage.CurrentGarage
        end
    end)
    if ok then return v end
end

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

-- ============================================================ LIVE VEHICLES ==
LiveV.tracked          = {}
LiveV.entryInstances   = {}
LiveV.baselineDone     = false
LiveV.notifiedSpawnIds = {}
LiveV._lastRescan      = 0
LiveV._rescanPending   = false
LiveV._summaryCache    = {}
LiveV._summaryCacheT   = 0

local VEHICLE_NAME_ATTR = "VehicleName"
local TIER_ATTR         = "JunkTier"
local PRICE_ATTR        = "JunkPrice"
local GRADE_ATTR        = "Grade"
local SPAWN_ID_ATTR     = "JunkSpawnId"
local SPAWNED_AT_ATTR   = "JunkSpawnedAt"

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
end

function LiveV.isOccupied(model)
    local ok, occ = pcall(function()
        local seat = model:FindFirstChildWhichIsA("VehicleSeat", true)
                  or model:FindFirstChildWhichIsA("Seat", true)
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
        entry = {name = vname, tier = tier, price = 0, engine = "?", profit = 0,
                 slug = Utils.norm(vname), image = nil, unknown = true,
                 norm = Utils.norm(vname), idx = 999}
    end

    local grade = model:GetAttribute(GRADE_ATTR)
    if type(grade) ~= "number" then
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

    local spawnId   = model:GetAttribute(SPAWN_ID_ATTR)
    local spawnedAt = model:GetAttribute(SPAWNED_AT_ATTR)

    return {
        model     = model,
        entry     = entry,
        tier      = entry.unknown and tier or entry.tier,
        price     = price,
        grade     = grade,
        location  = Cat.junkyardName(grade),
        spawnId   = type(spawnId) == "string" and spawnId or nil,
        spawnedAt = type(spawnedAt) == "number" and spawnedAt or nil,
        root      = LiveV.vehicleRoot(model),
        dist      = math.huge,
        seenAt    = os.clock(),
    }
end

function LiveV.register(model, viaEvent)
    if LiveV.tracked[model] then return end
    local info = readVehicle(model)
    if info == nil then return end
    LiveV.tracked[model] = info
    local list = LiveV.entryInstances[info.entry]
    if not list then
        list = {}
        LiveV.entryInstances[info.entry] = list
    end
    table.insert(list, model)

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

function LiveV.rescan(force)
    local now = os.clock()
    if not force then
        if LiveV._rescanPending then return false end
        if now - LiveV._lastRescan < 0.5 then return false end
    end
    LiveV._rescanPending = true
    LiveV._lastRescan    = now
    local ok = pcall(function()
        for _, model in ipairs(CollectionService:GetTagged("JunkVehicle")) do
            LiveV.register(model, false)
        end
        for model, info in pairs(LiveV.tracked) do
            if model.Parent == nil or not Workspace:IsAncestorOf(model) then
                LiveV.unregister(model)
            else
                info.root = LiveV.vehicleRoot(model)
                local price = model:GetAttribute(PRICE_ATTR)
                if type(price) == "number" then info.price = price end
                info.occupied = nil
            end
        end
    end)
    LiveV.baselineDone   = true
    LiveV._rescanPending = false
    LiveV._summaryCache  = {}
    LiveV._summaryCacheT = 0
    return ok
end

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

function LiveV.countByTier()
    local counts = {0, 0, 0, 0, 0}
    for _, info in pairs(LiveV.tracked) do
        if info.tier >= 1 and info.tier <= 5 then
            counts[info.tier] = counts[info.tier] + 1
        end
    end
    return counts
end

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

function LiveV.entryLiveSummary(entry)
    local now = os.clock()
    if now - LiveV._summaryCacheT > 0.5 then
        LiveV._summaryCache  = {}
        LiveV._summaryCacheT = now
    end
    local hit = LiveV._summaryCache[entry]
    if hit ~= nil then return hit or nil end

    local list = LiveV.entryInstances[entry]
    if not list or #list == 0 then
        LiveV._summaryCache[entry] = false
        return nil
    end

    local char = LocalPlayer.Character
    local hrp  = char and char:FindFirstChild("HumanoidRootPart")
    local sum  = {count = 0, avail = 0, nearestDist = math.huge, price = nil, locs = {}}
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
    if sum.count == 0 then
        LiveV._summaryCache[entry] = false
        return nil
    end
    LiveV._summaryCache[entry] = sum
    return sum
end

function LiveV.bestInstance(entry)
    local list = LiveV.entryInstances[entry]
    if not list or #list == 0 then return nil, math.huge, nil, false end
    local char = LocalPlayer.Character
    local hrp  = char and char:FindFirstChild("HumanoidRootPart")
    local bestAvail, bestAvailDist, bestInfo = nil, math.huge, nil
    local bestAny,   bestAnyDist             = nil, math.huge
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
                    occupied      = info.occupied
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

local function tpFail(msg)
    Main.toast(msg, "error")
    return false, msg
end

function LiveV.teleportTo(entry)
    if entry == nil then return tpFail("No vehicle selected.") end
    LiveV.rescan(true)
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
                    part.AssemblyLinearVelocity  = Vector3.new(0, 0, 0)
                    part.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
                end
            end
        end)
    end
    apply()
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
    if Pages.refreshTeleportStatuses then Pages.refreshTeleportStatuses() end
    return true, nil
end

-- ============================================================ THEME ==========
Comp.T = {
    BG        = Color3.fromRGB(10, 7, 18),
    BG2       = Color3.fromRGB(8, 5, 15),
    CARD      = Color3.fromRGB(18, 13, 32),
    CARD_H    = Color3.fromRGB(25, 17, 44),
    STROKE    = Color3.fromRGB(44, 33, 70),
    SHOWCASE  = Color3.fromRGB(38, 26, 64),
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
function Comp.accent2()
    local a = Comp.T.ACCENTS[CONFIG.accent] or Comp.T.ACCENTS.violet
    return a[2]
end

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

Comp.onChange = {}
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

-- ============================================================ COMPONENTS =====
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
    local descLabel = Comp.mk("TextLabel", {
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

    return {
        frame = card,
        setValue = function(v, color)
            valueLabel.Text = v
            valueLabel.TextColor3 = color or Comp.T.TEXT
        end,
        setDescription = function(d) descLabel.Text = d end,
        setClick = function(fn)
            card.InputBegan:Connect(function(io)
                if io.UserInputType == Enum.UserInputType.MouseButton1
                    or io.UserInputType == Enum.UserInputType.Touch then
                    pcall(fn)
                end
            end)
        end,
    }
end

function Comp.createToggle(parent, key, title, description)
    local row = Comp.mk("Frame", {
        Name = "Toggle_" .. key,
        BackgroundColor3 = Comp.T.CARD,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, description and 62 or 50),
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

    local function render()
        local on = CONFIG[key] == true
        pill.BackgroundColor3 = on and Comp.accent() or Comp.T.CARD_H
        knob.BackgroundColor3 = on and Comp.T.WHITE or Comp.T.FAINT
        knob.Position = UDim2.new(on and 1 or 0, on and -21 or 3, 0, 3)
    end
    render()

    pill.MouseButton1Click:Connect(function()
        local on = not (CONFIG[key] == true)
        Comp.set(key, on)
        render()
        if CONFIG.animations then
            TweenService:Create(knob,
                TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
                {Position = UDim2.new(on and 1 or 0, on and -21 or 3, 0, 3)}):Play()
        end
    end)
    Comp.onConfigChanged(key, render)
    return {row = row, set = render}
end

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
    value = math.clamp(value, minimum, maximum)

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

    local function render()
        local rel = (value - minimum) / math.max(1e-6, maximum - minimum)
        rel = math.clamp(rel, 0, 1)
        fill.Size    = UDim2.new(rel, 0, 1, 0)
        nub.Position = UDim2.new(rel, -7, 0.5, -7)
        valueLabel.Text = fmt and fmt(value) or tostring(math.floor(value))
    end
    local function setValue(v, notify, save)
        v = math.clamp(v, minimum, maximum)
        v = math.floor((v + step * 0.5) / step) * step
        if v ~= value then
            value = v
            render()
            if notify ~= false then Comp.set(key, v, save == true) end
            if callback then pcall(callback, v) end
        end
    end
    render()

    local dragging = false
    local function setFromX(x)
        local abs  = track.AbsolutePosition.X
        local size = math.max(1, track.AbsoluteSize.X)
        local rel  = math.clamp((x - abs) / size, 0, 1)
        setValue(minimum + rel * (maximum - minimum), true, false)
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
            if dragging then
                dragging = false
                Conf.save()
            end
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
    return {row = row, set = setValue}
end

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
    Comp.mk("UIListLayout", {
        Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder,
    }, panel)
    Comp.padding(4, panel)

    local open = false
    local function setHeight(h)
        local w = holder.Size.Width
        holder.Size = UDim2.new(w.Scale, w.Offset, 0, h)
    end
    local function close() open = false; panel.Visible = false; setHeight(46) end
    local function toggle()
        open = not open
        panel.Visible = open
        setHeight(open and (52 + #options * 28) or 46)
    end
    button.MouseButton1Click:Connect(toggle)

    local function select(opt)
        currentLabel  = opt.label
        button.Text   = (title and (title .. ": ") or "") .. opt.label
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
    return {row = holder, close = close}
end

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
            glow.BackgroundTransparency      = active and 0.82 or 1
            indicator.BackgroundTransparency = active and 0    or 1
            iconLabel.TextColor3 = active and Comp.T.WHITE or Comp.T.MUTED
            label.TextColor3     = active and Comp.T.TEXT  or Comp.T.MUTED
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
    btn.MouseButton1Click:Connect(function() Shell.go(page.id) end)
    return handle
end

function Comp.createToast(message, toastType)
    if not (Shell.toastLayer and Shell.toastLayer.Parent) then return end
    local color = Comp.T.MUTED
    if toastType == "success" then color = Comp.T.GOOD end
    if toastType == "error"   then color = Comp.T.BAD  end
    if toastType == "info"    then color = Comp.accent() end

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
        TweenService:Create(scale,
            TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
            {Scale = 1}):Play()
        task.delay(2.4, function()
            if card.Parent then
                TweenService:Create(card,
                    TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                    {BackgroundTransparency = 1}):Play()
                task.delay(0.25, function() card:Destroy() end)
            end
        end)
    else
        task.delay(2.4, function() if card.Parent then card:Destroy() end end)
    end
end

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
    Comp.mk("UIListLayout", {
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
    }, panel)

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
    Comp.mk("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        Padding = UDim.new(0, 10),
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
    }, btnRow)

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

-- ============================================================ SHELL ==========
Shell.gui         = nil
Shell.root        = nil
Shell.scale       = nil
Shell.sidebar     = nil
Shell.navButtons  = {}
Shell.activePage  = nil
Shell.blur        = nil
Shell.open        = false
Shell._pageBuilt  = {}
Shell.PAGE_DEFS   = {}

function Shell.isOpen()
    return Shell.open and Shell.root and Shell.root.Parent ~= nil
end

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
    Comp.mk("UIListLayout", {
        Padding = UDim.new(0, 12),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, sf)
    return sf
end

function Shell.build()
    for _, guiName in ipairs({"ZCT_Hub", "ZCT_Toasts", "ZCT_Notifs", "ZCT_Mini"}) do
        pcall(function()
            local old = PlayerGui:FindFirstChild(guiName)
            if old then old:Destroy() end
        end)
    end
    Shell.activePage       = nil
    Shell.navButtons       = {}
    Shell._pageBuilt       = {}
    Shell.currentCollapsed = nil

    -- toast overlay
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
    Comp.mk("UIListLayout", {
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
        VerticalAlignment = Enum.VerticalAlignment.Top,
    }, Shell.toastLayer)

    -- notification stack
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
    Comp.mk("UIListLayout", {
        Padding = UDim.new(0, 10),
        SortOrder = Enum.SortOrder.LayoutOrder,
        VerticalAlignment = Enum.VerticalAlignment.Bottom,
    }, Shell.notifStack)
    Shell.applyNotifPosition()

    -- minimized pill
    local miniGui = Comp.mk("ScreenGui", {
        Name = "ZCT_Mini",
        IgnoreGuiInset = true,
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 1500,
    }, PlayerGui)
    Shell.miniGui = miniGui

    local PILL_W, PILL_H = 168, 48
    local pill = Comp.mk("TextButton", {
        Name = "Pill",
        AutoButtonColor = false,
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 18, 1, -18),
        Size = UDim2.new(0, PILL_W, 0, PILL_H),
        BackgroundColor3 = Comp.T.CARD,
        BorderSizePixel = 0,
        Text = "",
        Visible = false,
    }, miniGui)
    Comp.corner(14, pill)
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
        if ap.X == 0 and ap.Y == 0 then return end
        CONFIG.pillX = math.clamp(ap.X / vp.X, 0, 1)
        CONFIG.pillY = math.clamp(ap.Y / vp.Y, 0, 1)
        Conf.save()
    end
    pill.InputBegan:Connect(function(io)
        if io.UserInputType == Enum.UserInputType.MouseButton1
            or io.UserInputType == Enum.UserInputType.Touch then
            pillDrag.active = true
            pillDrag.moved  = 0
            pillDrag.start  = io.Position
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
            return
        end
        Shell.show()
    end)
    Shell.pill = pill

    -- main gui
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
        Size = UDim2.new(0.92, 0, 0.9, 0),
        BackgroundColor3 = Comp.T.BG,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, gui)
    Shell.root = root
    Comp.corner(18, root)
    Comp.stroke(Comp.accent(), 0.6, 1, root)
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

    -- SIDEBAR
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
        BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, 0),
        Font = Enum.Font.GothamBold, Text = "CT",
        TextColor3 = Comp.T.WHITE, TextSize = 16,
    }, logoMark)
    Comp.mk("TextLabel", {
        Name = "Brand",
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 66, 0, 22), Size = UDim2.new(1, -80, 0, 18),
        Font = Enum.Font.GothamBold, Text = "CAR TRACKER",
        TextColor3 = Comp.T.WHITE, TextSize = 15,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, logo)
    Comp.mk("TextLabel", {
        Name = "BrandSub",
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 66, 0, 40), Size = UDim2.new(1, -80, 0, 13),
        Font = Enum.Font.Gotham, Text = "ZENX HUB · JUNK MECHANICS",
        TextColor3 = Comp.T.MUTED, TextSize = 9,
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
    Comp.mk("UIListLayout", {
        Padding = UDim.new(0, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, navHolder)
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
        Position = UDim2.new(0, 16, 0, 12), Size = UDim2.new(1, -26, 0, 13),
        Font = Enum.Font.GothamBold, Text = "v" .. VERSION,
        TextColor3 = Comp.T.TEXT, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, footer)
    Comp.mk("TextLabel", {
        Name = "Build",
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 16, 0, 27), Size = UDim2.new(1, -26, 0, 11),
        Font = Enum.Font.Gotham, Text = "Junk Mechanics · 70435795041539",
        TextColor3 = Comp.T.FAINT, TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, footer)
    Comp.mk("TextLabel", {
        Name = "Persistence",
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 16, 0, 42), Size = UDim2.new(1, -26, 0, 11),
        Font = Enum.Font.Gotham,
        Text = (HAS_WRITEFILE and HAS_READFILE) and "config: saved to file" or "config: session only",
        TextColor3 = (HAS_WRITEFILE and HAS_READFILE) and Comp.T.GOOD or Comp.T.WARN,
        TextSize = 9, TextXAlignment = Enum.TextXAlignment.Left,
    }, footer)
    local liveLabel = Comp.mk("TextLabel", {
        Name = "Live",
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 16, 0, 57), Size = UDim2.new(1, -26, 0, 11),
        Font = Enum.Font.Gotham,
        Text = "data: " .. (Profile.isConnected() and "profile replica LIVE" or "profile connecting..."),
        TextColor3 = Profile.isConnected() and Comp.T.GOOD or Comp.T.MUTED,
        TextSize = 9, TextXAlignment = Enum.TextXAlignment.Left,
    }, footer)
    Shell.footerLive = liveLabel

    -- HEADER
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
    task.spawn(function()
        pcall(function()
            local thumb = Players:GetUserThumbnailAsync(LocalPlayer.UserId,
                Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
            avatarBox.Image = thumb
        end)
    end)
    Comp.mk("TextLabel", {
        Name = "DisplayName",
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 66, 0, 14), Size = UDim2.new(0, 300, 0, 18),
        Font = Enum.Font.GothamBold, Text = LocalPlayer.DisplayName,
        TextColor3 = Comp.T.TEXT, TextSize = 16,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, header)
    Comp.mk("TextLabel", {
        Name = "Username",
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 66, 0, 33), Size = UDim2.new(0, 300, 0, 14),
        Font = Enum.Font.Gotham, Text = "@" .. LocalPlayer.Name,
        TextColor3 = Comp.T.MUTED, TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, header)
    Shell.xpChip = Comp.mk("TextLabel", {
        Name = "XPChip",
        BackgroundColor3 = Comp.T.CARD,
        BorderSizePixel = 0,
        Position = UDim2.new(0, 66, 0, 49), Size = UDim2.new(0, 150, 0, 14),
        Font = Enum.Font.GothamBold, Text = "XP UNAVAILABLE",
        TextColor3 = Comp.T.MUTED, TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, header)

    Shell.pageChip = Comp.mk("TextLabel", {
        Name = "PageChip",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -200, 0.5, 0), Size = UDim2.new(0, 150, 0, 18),
        Font = Enum.Font.GothamBold, Text = "",
        TextColor3 = Comp.T.MUTED, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, header)

    Shell.clockLabel = Comp.mk("TextLabel", {
        Name = "Clock",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -190, 0.5, 0), Size = UDim2.new(0, 76, 0, 16),
        Font = Enum.Font.Code, Text = "",
        TextColor3 = Comp.T.MUTED, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Right,
    }, header)

    local refreshBtn = Comp.mk("TextButton", {
        Name = "Refresh",
        AutoButtonColor = false,
        AnchorPoint = Vector2.new(1, 0.5),
        BackgroundColor3 = Comp.T.CARD,
        BorderSizePixel = 0,
        Position = UDim2.new(1, -110, 0.5, 0), Size = UDim2.new(0, 44, 0, 32),
        Font = Enum.Font.GothamBold, Text = "SYNC",
        TextColor3 = Comp.T.TEXT, TextSize = 10,
    }, header)
    Comp.corner(8, refreshBtn)
    Comp.stroke(Comp.T.STROKE, 0.2, 1, refreshBtn)
    Comp.hoverable(refreshBtn, Comp.T.CARD, Comp.T.CARD_H)
    refreshBtn.MouseButton1Click:Connect(function()
        LiveV.rescan(true)
        Main.markDataDirty()
        Main.toast("Game data re-synced", "info")
    end)

    local miniBtn = Comp.mk("TextButton", {
        Name = "Minimize",
        AutoButtonColor = false,
        AnchorPoint = Vector2.new(1, 0.5),
        BackgroundColor3 = Comp.T.CARD,
        BorderSizePixel = 0,
        Position = UDim2.new(1, -62, 0.5, 0), Size = UDim2.new(0, 44, 0, 32),
        Font = Enum.Font.GothamBold, Text = "—",
        TextColor3 = Comp.T.TEXT, TextSize = 16,
    }, header)
    Comp.corner(8, miniBtn)
    Comp.stroke(Comp.T.STROKE, 0.2, 1, miniBtn)
    Comp.hoverable(miniBtn, Comp.T.CARD, Comp.T.CARD_H)
    miniBtn.MouseButton1Click:Connect(function() Shell.minimize() end)

    local closeBtn = Comp.mk("TextButton", {
        Name = "Close",
        AutoButtonColor = false,
        AnchorPoint = Vector2.new(1, 0.5),
        BackgroundColor3 = Comp.T.CARD,
        BorderSizePixel = 0,
        Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.new(0, 44, 0, 32),
        Font = Enum.Font.GothamBold, Text = "X",
        TextColor3 = Comp.T.BAD, TextSize = 12,
    }, header)
    Comp.corner(8, closeBtn)
    Comp.stroke(Comp.T.STROKE, 0.2, 1, closeBtn)
    Comp.hoverable(closeBtn, Comp.T.CARD, Color3.fromRGB(60, 20, 30))
    closeBtn.MouseButton1Click:Connect(function() Shell.close() end)

    -- header drag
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
            dragging   = true
            dragStart  = io.Position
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

    -- CONTENT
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

    -- register page frames only; build lazily on first visit
    for i = 1, #Shell.PAGE_DEFS do
        local def = Shell.PAGE_DEFS[i]
        local page = Comp.mk("Frame", {
            Name = "Page_" .. def.id,
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, 0),
            Visible = false,
        }, content)
        def.frame  = page
        def.scroll = Shell.pageScroll(page)
    end

    -- nav buttons
    for i = 1, #Shell.PAGE_DEFS do
        local def = Shell.PAGE_DEFS[i]
        local handle = Comp.createNavigationButton(navHolder, def)
        handle.button.LayoutOrder = i
        Shell.navButtons[def.id] = handle
    end

    Shell.applyCollapsed(CONFIG.sidebarCollapsed == true)
    Shell.applyScale(CONFIG.uiScale)
    Shell.applyBlur(CONFIG.blurEnabled == true)
    Shell.go("dashboard")
    return root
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
        Shell.content.Size     = UDim2.new(1, -w, 1, -71)
    end
    local header = Shell.root and Shell.root:FindFirstChild("Header")
    if header then
        header.Position = UDim2.new(0, w, 0, 3)
        header.Size     = UDim2.new(1, -w, 0, 68)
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
                Shell.blur.Name    = "ZCT_Blur"
                Shell.blur.Size    = 10
                Shell.blur.Enabled = false
                Shell.blur.Parent  = Lighting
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
    if (CONFIG.notifPosition or "Right") == "Left" then
        Shell.notifStack.AnchorPoint = Vector2.new(0, 1)
        Shell.notifStack.Position    = UDim2.new(0, 18, 1, -18)
    else
        Shell.notifStack.AnchorPoint = Vector2.new(1, 1)
        Shell.notifStack.Position    = UDim2.new(1, -18, 1, -18)
    end
end

function Shell.go(pageId)
    if Shell.activePage == pageId then return end
    Shell.activePage = pageId
    if Shell.pageChip then
        for i = 1, #Shell.PAGE_DEFS do
            local def = Shell.PAGE_DEFS[i]
            if def.id == pageId then
                Shell.pageChip.Text      = string.upper(def.title or pageId)
                Shell.pageChip.TextColor3 = Comp.accent()
            end
        end
    end
    for i = 1, #Shell.PAGE_DEFS do
        local def = Shell.PAGE_DEFS[i]
        local active = def.id == pageId
        def.frame.Visible = active
        if active then
            if not Shell._pageBuilt[def.id] then
                def.build()
                Shell._pageBuilt[def.id] = true
            elseif type(def.refresh) == "function" then
                pcall(def.refresh)
            end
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
    Main.markDataDirty()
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

-- ============================================================ FORMAT =========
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

-- ============================================================ ESP ============
ESPSys._frame = 0

local function ensureBillboard(model, info)
    local bg = model:FindFirstChild("ZCT_ESP")
    if bg then return bg end
    local root = LiveV.vehicleRoot(model)
    if not root then return nil end
    bg = Comp.mk("BillboardGui", {
        Name          = "ZCT_ESP",
        Size          = UDim2.new(0, 180, 0, 54),
        StudsOffset   = Vector3.new(0, 4, 0),
        AlwaysOnTop   = true,
        MaxDistance   = CONFIG.espMaxDist,
        LightInfluence = 0,
    }, root)
    local card = Comp.mk("Frame", {
        BackgroundColor3 = Comp.T.BG,
        BackgroundTransparency = 0.15,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 1, 0),
    }, bg)
    Comp.corner(6, card)
    local tier = info.tier
    local tierColor = Cat.TIER_COLOR[tier] or Comp.T.MUTED
    if CONFIG.espColorMode == "custom" then
        tierColor = (Comp.T.ACCENTS[CONFIG.espCustomColor] or Comp.T.ACCENTS.violet)[1]
    end
    local stroke = Comp.stroke(tierColor, 0.35, 1, card)
    stroke.Name = "TierStroke"

    Comp.mk("TextLabel", {
        Name = "NameLabel",
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 4, 0, 2),
        Size = UDim2.new(1, -8, 0, 16),
        Font = Enum.Font.GothamBold,
        Text = info.entry.name,
        TextColor3 = Comp.T.TEXT, TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Visible = CONFIG.espShowName,
    }, card)
    Comp.mk("TextLabel", {
        Name = "TierLabel",
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 4, 0, 18),
        Size = UDim2.new(0.5, -4, 0, 14),
        Font = Enum.Font.GothamBold,
        Text = "T" .. tostring(tier),
        TextColor3 = tierColor, TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        Visible = CONFIG.espShowTier,
    }, card)
    Comp.mk("TextLabel", {
        Name = "DistLabel",
        BackgroundTransparency = 1,
        Position = UDim2.new(0.5, 0, 0, 18),
        Size = UDim2.new(0.5, -4, 0, 14),
        Font = Enum.Font.Gotham,
        Text = "?",
        TextColor3 = Comp.T.MUTED, TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Right,
        Visible = CONFIG.espShowDist,
    }, card)
    Comp.mk("TextLabel", {
        Name = "PriceLabel",
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 4, 0, 34),
        Size = UDim2.new(0.6, -4, 0, 14),
        Font = Enum.Font.GothamBold,
        Text = "$?",
        TextColor3 = Comp.T.GOOD, TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        Visible = CONFIG.espShowPrice,
    }, card)
    Comp.mk("TextLabel", {
        Name = "LocLabel",
        BackgroundTransparency = 1,
        Position = UDim2.new(0.4, 0, 0, 34),
        Size = UDim2.new(0.6, -4, 0, 14),
        Font = Enum.Font.Gotham,
        Text = "?",
        TextColor3 = Comp.T.MUTED, TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Right,
        Visible = CONFIG.espShowLoc,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, card)

    return bg
end

local function ensureHighlight(model, info)
    local hl = model:FindFirstChild("ZCT_HL")
    if hl then return hl end
    local tier = info.tier
    local tierColor = Cat.TIER_COLOR[tier] or Comp.T.MUTED
    if CONFIG.espColorMode == "custom" then
        tierColor = (Comp.T.ACCENTS[CONFIG.espCustomColor] or Comp.T.ACCENTS.violet)[1]
    end
    hl = Comp.mk("Highlight", {
        Name               = "ZCT_HL",
        FillColor          = tierColor,
        FillTransparency   = 0.7,
        OutlineColor       = tierColor,
        OutlineTransparency= 0.2,
        DepthMode          = Enum.HighlightDepthMode.AlwaysOnTop,
    }, model)
    return hl
end

function ESPSys.remove(model)
    pcall(function()
        local bg = model:FindFirstChild("ZCT_ESP"); if bg then bg:Destroy() end
        local hl = model:FindFirstChild("ZCT_HL");  if hl then hl:Destroy() end
    end)
end

function ESPSys.update()
    ESPSys._frame = ESPSys._frame + 1
    if ESPSys._frame % 3 ~= 0 then return end

    local g = CONFIG.espGlobal
    local char = LocalPlayer.Character
    local hrp  = char and char:FindFirstChild("HumanoidRootPart")
    if not (g and hrp) then
        -- clean all
        for model in pairs(LiveV.tracked) do ESPSys.remove(model) end
        return
    end

    local myPos    = hrp.Position
    local maxDist  = CONFIG.espMaxDist
    local maxLbl   = CONFIG.espMaxLabels
    local tierOn   = {
        [1]=CONFIG.espT1,[2]=CONFIG.espT2,[3]=CONFIG.espT3,[4]=CONFIG.espT4,[5]=CONFIG.espT5,
    }

    -- collect eligible, sorted by distance if configured
    local eligible = {}
    for model, info in pairs(LiveV.tracked) do
        if model.Parent and Workspace:IsAncestorOf(model) then
            local t = info.tier
            if t >= 1 and t <= 5 and tierOn[t] then
                local root = info.root or LiveV.vehicleRoot(model)
                if root then
                    local d = (root.Position - myPos).Magnitude
                    if d <= maxDist then
                        table.insert(eligible, {model = model, info = info, root = root, dist = d})
                    end
                end
            else
                ESPSys.remove(model)
            end
        end
    end
    if CONFIG.espSortDist then
        table.sort(eligible, function(a, b) return a.dist < b.dist end)
    end

    local shown = 0
    for i = 1, #eligible do
        local e = eligible[i]
        if shown >= maxLbl then
            ESPSys.remove(e.model)
        else
            shown = shown + 1
            local info = e.info
            local bg   = ensureBillboard(e.model, info)
            if bg then
                bg.MaxDistance = maxDist
                local card = bg:FindFirstChildOfClass("Frame")
                if card then
                    local nameLbl  = card:FindFirstChild("NameLabel")
                    local tierLbl  = card:FindFirstChild("TierLabel")
                    local distLbl  = card:FindFirstChild("DistLabel")
                    local priceLbl = card:FindFirstChild("PriceLabel")
                    local locLbl   = card:FindFirstChild("LocLabel")
                    if nameLbl then
                        nameLbl.Text    = info.entry.name
                        nameLbl.Visible = CONFIG.espShowName
                    end
                    if tierLbl then
                        tierLbl.Text    = "T" .. tostring(info.tier)
                        tierLbl.Visible = CONFIG.espShowTier
                    end
                    if distLbl then
                        distLbl.Text    = Utils.fmtDist(e.dist) .. " studs"
                        distLbl.Visible = CONFIG.espShowDist
                    end
                    if priceLbl then
                        priceLbl.Text    = Utils.fmtMoney(info.price)
                        priceLbl.Visible = CONFIG.espShowPrice
                    end
                    if locLbl then
                        locLbl.Text    = info.location or "?"
                        locLbl.Visible = CONFIG.espShowLoc
                    end
                end
            end
            if CONFIG.espHighlight then
                local hl = ensureHighlight(e.model, info)
                if hl then hl.Enabled = true end
            else
                local hl = e.model:FindFirstChild("ZCT_HL")
                if hl then hl.Enabled = false end
            end
        end
    end
end

function ESPSys.clearAll()
    for model in pairs(LiveV.tracked) do ESPSys.remove(model) end
end

-- ============================================================ NOTIF ==========
Notif._stack = {}

function Notif.push(info)
    if not CONFIG.notifEnabled then return end
    local stack = Shell.notifStack
    if not stack or not stack.Parent then return end

    if #Notif._stack >= CONFIG.notifMax then
        local oldest = table.remove(Notif._stack, 1)
        if oldest and oldest.Parent then oldest:Destroy() end
    end

    local tierColor = Cat.TIER_COLOR[info.tier] or Comp.T.MUTED
    local card = Comp.mk("Frame", {
        Name = "NotifCard",
        BackgroundColor3 = Comp.T.CARD,
        BorderSizePixel = 0,
        Size = UDim2.new(0, 310, 0, 82),
        LayoutOrder = -os.clock(),
        ClipsDescendants = true,
    }, stack)
    Comp.corner(12, card)
    local stroke = Comp.stroke(tierColor, 0.45, 1, card)
    stroke.Name = "TierStroke"

    local sideBar = Comp.mk("Frame", {
        BackgroundColor3 = tierColor,
        BorderSizePixel = 0,
        Size = UDim2.new(0, 4, 1, 0),
    }, card)
    Comp.corner(2, sideBar)

    Comp.mk("TextLabel", {
        Name = "Title",
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 14, 0, 10),
        Size = UDim2.new(1, -60, 0, 18),
        Font = Enum.Font.GothamBold,
        Text = info.entry.name,
        TextColor3 = Comp.T.TEXT, TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, card)

    Comp.mk("TextLabel", {
        Name = "Tier",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 10),
        Size = UDim2.new(0, 46, 0, 18),
        Font = Enum.Font.GothamBold,
        Text = "T" .. tostring(info.tier),
        TextColor3 = tierColor, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Right,
    }, card)

    Comp.mk("TextLabel", {
        Name = "Sub",
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 14, 0, 30),
        Size = UDim2.new(1, -28, 0, 14),
        Font = Enum.Font.Gotham,
        Text = string.format("%s  ·  %s  ·  %s",
            Utils.fmtMoney(info.price),
            info.location or "?",
            (info.grade and info.grade > 0) and "available" or "?"),
        TextColor3 = Comp.T.MUTED, TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, card)

    local tpBtn = Comp.mk("TextButton", {
        Name = "Teleport",
        AutoButtonColor = false,
        BackgroundColor3 = Comp.T.CARD_H,
        BorderSizePixel = 0,
        Position = UDim2.new(0, 14, 1, -30),
        Size = UDim2.new(0, 84, 0, 22),
        Font = Enum.Font.GothamBold, Text = "TELEPORT",
        TextColor3 = Comp.T.TEXT, TextSize = 10,
    }, card)
    Comp.corner(6, tpBtn)
    Comp.hoverable(tpBtn, Comp.T.CARD_H, Comp.accent())
    tpBtn.MouseButton1Click:Connect(function()
        LiveV.teleportTo(info.entry)
        card:Destroy()
    end)

    local closeBtn = Comp.mk("TextButton", {
        Name = "Close",
        AutoButtonColor = false,
        BackgroundTransparency = 1,
        Position = UDim2.new(1, -26, 1, -30),
        Size = UDim2.new(0, 18, 0, 22),
        Font = Enum.Font.GothamBold, Text = "x",
        TextColor3 = Comp.T.MUTED, TextSize = 12,
    }, card)
    closeBtn.MouseButton1Click:Connect(function() card:Destroy() end)

    table.insert(Notif._stack, card)

    -- prune dead entries
    for i = #Notif._stack, 1, -1 do
        if not Notif._stack[i].Parent then table.remove(Notif._stack, i) end
    end

    if CONFIG.animations then
        local scale = Comp.mk("UIScale", {Scale = 0.85}, card)
        TweenService:Create(scale,
            TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
            {Scale = 1}):Play()
    end

    task.delay(math.max(2, CONFIG.notifDuration), function()
        if card.Parent then
            for i = #Notif._stack, 1, -1 do
                if Notif._stack[i] == card then table.remove(Notif._stack, i) end
            end
            if CONFIG.animations then
                TweenService:Create(card,
                    TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                    {BackgroundTransparency = 1}):Play()
                task.delay(0.25, function() if card.Parent then card:Destroy() end end)
            else
                card:Destroy()
            end
        end
    end)
end

-- ============================================================ PAGES ==========
Pages._dashboardBuilt = false

function Pages.renderFeatured(parent)
    for _, c in ipairs(parent:GetChildren()) do
        if c:IsA("GuiObject") then c:Destroy() end
    end
    local owned = Profile.ownedVehicles()
    local featured = {}
    if owned then
        for _, o in ipairs(owned) do table.insert(featured, o) end
        table.sort(featured, function(a, b) return (a.value or 0) > (b.value or 0) end)
        while #featured > 3 do table.remove(featured) end
    end
    if #featured == 0 then
        local placeholder = Comp.mk("Frame", {
            BackgroundColor3 = Comp.T.CARD,
            BorderSizePixel = 0,
            Size = UDim2.new(1, 0, 0, 80),
        }, parent)
        Comp.corner(10, placeholder)
        Comp.stroke(Comp.T.STROKE, 0.25, 1, placeholder)
        Comp.mk("TextLabel", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, 0),
            Font = Enum.Font.Gotham,
            Text = owned == nil and "Vehicle data UNAVAILABLE (profile replica offline)" or "No featured vehicles — visit the Teleport tab",
            TextColor3 = Comp.T.MUTED, TextSize = 12,
        }, placeholder)
        return
    end

    for i = 1, #featured do
        local o = featured[i]
        local card = Comp.mk("Frame", {
            BackgroundColor3 = Comp.T.CARD,
            BorderSizePixel = 0,
            LayoutOrder = i,
            ClipsDescendants = true,
        }, parent)
        Comp.corner(12, card)
        Comp.stroke(Cat.TIER_COLOR[o.entry.tier] or Comp.T.STROKE, 0.35, 1, card)

        local showcase = Comp.mk("Frame", {
            BackgroundColor3 = Comp.T.SHOWCASE,
            BorderSizePixel = 0,
            Size = UDim2.new(1, 0, 0.55, 0),
        }, card)
        Comp.corner(12, showcase)
        if o.entry.image then
            Comp.mk("ImageLabel", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, -16, 1, -16),
                Position = UDim2.new(0, 8, 0, 8),
                Image = "rbxassetid://" .. tostring(o.entry.image),
                ScaleType = Enum.ScaleType.Fit,
            }, showcase)
        end

        local tierChip = Comp.mk("TextLabel", {
            BackgroundColor3 = Cat.TIER_COLOR[o.entry.tier] or Comp.T.MUTED,
            BorderSizePixel = 0,
            Position = UDim2.new(1, -40, 0, 6),
            Size = UDim2.new(0, 34, 0, 18),
            Font = Enum.Font.GothamBold,
            Text = "T" .. tostring(o.entry.tier),
            TextColor3 = Comp.T.BG, TextSize = 10,
        }, card)
        Comp.corner(9, tierChip)

        Comp.mk("TextLabel", {
            BackgroundTransparency = 1,
            Position = UDim2.new(0, 8, 0.58, 0),
            Size = UDim2.new(1, -16, 0, 16),
            Font = Enum.Font.GothamBold,
            Text = o.entry.name,
            TextColor3 = Comp.T.TEXT, TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        Comp.mk("TextLabel", {
            BackgroundTransparency = 1,
            Position = UDim2.new(0, 8, 0.58, 18),
            Size = UDim2.new(1, -16, 0, 14),
            Font = Enum.Font.Gotham,
            Text = Utils.fmtMoney(o.value),
            TextColor3 = Comp.T.GOOD, TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, card)

        local tpBtn = Comp.mk("TextButton", {
            AutoButtonColor = false,
            BackgroundColor3 = Comp.T.CARD_H,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 8, 1, -30),
            Size = UDim2.new(1, -16, 0, 22),
            Font = Enum.Font.GothamBold, Text = "TELEPORT",
            TextColor3 = Comp.T.TEXT, TextSize = 10,
        }, card)
        Comp.corner(6, tpBtn)
        Comp.hoverable(tpBtn, Comp.T.CARD_H, Comp.accent())
        tpBtn.MouseButton1Click:Connect(function()
            LiveV.teleportTo(o.entry)
        end)
    end
end

function Pages.buildDashboard()
    if Pages._dashboardBuilt then
        if Pages.refreshDashboard then Pages.refreshDashboard() end
        return
    end
    Pages._dashboardBuilt = true
    local scroll = Shell.PAGE_DEFS[1].scroll
    for _, c in ipairs(scroll:GetChildren()) do
        if not c:IsA("UIListLayout") then c:Destroy() end
    end
    local order = 0
    local function nextOrder() order = order + 1; return order end

    Comp.createSectionHeader(scroll, "Player Intelligence", "Server-authoritative profile replica", nextOrder())

    local hero = Comp.createCard(scroll, 120, nextOrder())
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
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 68, 0, -4), Size = UDim2.new(1, -80, 0, 13),
        Font = Enum.Font.Gotham, Text = "TOTAL NET WORTH",
        TextColor3 = Comp.T.MUTED, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
    }, hero)
    local nwValue = Comp.mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 68, 0, 10), Size = UDim2.new(1, -80, 0, 34),
        Font = Enum.Font.GothamBold, Text = "UNAVAILABLE",
        TextColor3 = Comp.T.TEXT, TextSize = 28, TextXAlignment = Enum.TextXAlignment.Left,
    }, hero)
    local nwSub = Comp.mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 68, 0, 48), Size = UDim2.new(1, -170, 0, 14),
        Font = Enum.Font.Gotham, Text = "",
        TextColor3 = Comp.T.FAINT, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, hero)
    local delta = Comp.mk("TextLabel", {
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -6, 0, 10), Size = UDim2.new(0, 110, 0, 22),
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

    local grid = Comp.mk("Frame", {
        Name = "StatGrid", BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 220), LayoutOrder = nextOrder(),
    }, scroll)
    Comp.mk("UIGridLayout", {
        CellSize = UDim2.new(0.5, -6, 0, 104),
        CellPadding = UDim2.new(0, 12, 0, 12),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, grid)

    local moneyCard  = Comp.createStatCard(grid, "Current Money", "...", "auto-updates via profile replica", "$", 1)
    local carsCard   = Comp.createStatCard(grid, "Cars Owned", "...", "tap for the vehicle collection", "C", 2)
    local garageCard = Comp.createStatCard(grid, "Garages Owned", "...", "tap for garage info", "G", 3)
    local playCard   = Comp.createStatCard(grid, "Playtime", "...", "server-reported total", "T", 4)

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
        Comp.createModal(Shell.content, {title = "Garage Information", rows = rows})
    end)

    Comp.createSectionHeader(scroll, "Featured Vehicles", "Your most valuable cars — live teleport", nextOrder())
    local featGrid = Comp.mk("Frame", {
        Name = "Featured", BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 262), LayoutOrder = nextOrder(),
    }, scroll)
    Comp.mk("UIGridLayout", {
        CellSize = UDim2.new(0.33, -8, 0, 262),
        CellPadding = UDim2.new(0, 12, 0, 12),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, featGrid)
    Pages.renderFeatured(featGrid)

    Comp.createSectionHeader(scroll, "Additional Analytics", "Honest data — UNAVAILABLE fields need server stats", nextOrder())
    local aGrid = Comp.mk("Frame", {
        Name = "Analytics", BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = nextOrder(),
    }, scroll)
    Comp.mk("UIGridLayout", {
        CellSize = UDim2.new(0.5, -6, 0, 60),
        CellPadding = UDim2.new(0, 12, 0, 12),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, aGrid)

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
            BackgroundTransparency = 1,
            Position = UDim2.new(0, 0, 0, 18), Size = UDim2.new(1, 0, 0, 18),
            Font = Enum.Font.GothamBold, Text = "-", TextColor3 = Comp.T.TEXT,
            TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, f)
        return v
    end
    local vCollection = mini("Collection value (owned)")
    local vMostExp    = mini("Most expensive owned")
    local vCheapest   = mini("Cheapest owned")
    local vEarned     = mini("Money earned (session)")
    local vSpent      = mini("Money spent (session)")
    local vSold       = mini("Cars sold (lifetime)")
    local vStuds      = mini("Studs driven (lifetime)")
    local vInWorld    = mini("Vehicles in world now")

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
            if Main.nwBaseline == nil and nw.total > 0 then Main.nwBaseline = nw.total end
            if Main.nwBaseline and Main.nwBaseline > 0 then
                local d = (nw.total - Main.nwBaseline) / Main.nwBaseline * 100
                delta.Text = string.format("%+.1f%% (session)", d)
                delta.TextColor3 = d >= 0 and Comp.T.GOOD or Comp.T.BAD
            else
                delta.Text = ""
            end
        else
            nwValue.Text = "UNAVAILABLE"
            nwSub.Text   = ""
            delta.Text   = ""
        end

        local owned = Profile.ownedVehicles()
        if owned then
            carsCard.setValue(tostring(#owned), Comp.T.TEXT)
            local coll, most, cheap = 0, nil, nil
            for _, o in ipairs(owned) do
                coll = coll + (o.value or 0)
                if most  == nil or o.value > most.value  then most  = o end
                if cheap == nil or o.value < cheap.value then cheap = o end
            end
            vCollection.Text = Utils.fmtMoney(coll)
            vMostExp.Text    = most  and most.entry.name  or "-"
            vCheapest.Text   = cheap and cheap.entry.name or "-"
        else
            carsCard.setValue("UNAVAILABLE", Comp.T.WARN)
            vCollection.Text = "UNAVAILABLE"
            vMostExp.Text    = "UNAVAILABLE"
            vCheapest.Text   = "UNAVAILABLE"
        end

        local garages = Profile.ownedGarages()
        if garages then
            garageCard.setValue(tostring(#garages), Comp.T.TEXT)
        else
            garageCard.setValue("UNAVAILABLE", Comp.T.WARN)
        end

        local pt = Profile.playTime()
        playCard.setValue(pt and Utils.fmtPlaytime(pt) or "UNAVAILABLE",
            pt and Comp.T.TEXT or Comp.T.WARN)

        vEarned.Text = Utils.fmtMoney(Profile.moneyHistory.earned)
        vSpent.Text  = Utils.fmtMoney(Profile.moneyHistory.spent)
        local sold  = Profile.carsSold()
        local studs = Profile.studsDriven()
        vSold.Text  = sold  and Utils.fmtNum(sold)  or "UNAVAILABLE"
        vStuds.Text = studs and Utils.fmtNum(studs) or "UNAVAILABLE"
        local inWorld, _ = LiveV.liveTotals()
        vInWorld.Text = tostring(inWorld)

        -- XP chip in header
        if Shell.xpChip then
            local xp = Profile.xp()
            if xp then
                Shell.xpChip.Text      = "XP " .. Utils.fmtNum(xp)
                Shell.xpChip.TextColor3 = Comp.T.TEXT
            else
                Shell.xpChip.Text      = "XP UNAVAILABLE"
                Shell.xpChip.TextColor3 = Comp.T.MUTED
            end
        end
    end

    pcall(Pages.refreshDashboard)
end

-- Teleport page --------------------------------------------------------------
Pages._teleBuild = false

function Pages.refreshTeleportStatuses()
    if Pages._teleGrid and Pages._teleGrid.Parent then
        Pages._renderTeleportCards()
    end
end

function Pages._renderTeleportCards()
    local grid = Pages._teleGrid
    if not grid then return end
    for _, c in ipairs(grid:GetChildren()) do
        if c:IsA("GuiObject") then c:Destroy() end
    end

    local tierFilter = CONFIG.teleTier
    local locFilter  = CONFIG.teleLocation
    local availOnly  = CONFIG.teleAvailable
    local mode       = CONFIG.teleMode

    local seen = {}
    local list = {}
    if mode == "live" then
        for _, info in pairs(LiveV.tracked) do
            local e = info.entry
            local sum = LiveV.entryLiveSummary(e)
            if sum then
                if not seen[e] then
                    seen[e] = true
                    table.insert(list, {entry = e, summary = sum})
                end
            end
        end
    else
        for i = 1, #Cat.LIST do
            local e = Cat.LIST[i]
            local sum = LiveV.entryLiveSummary(e)
            table.insert(list, {entry = e, summary = sum})
        end
    end

    -- filters
    local filtered = {}
    for _, row in ipairs(list) do
        local e   = row.entry
        local sum = row.summary
        local pass = true
        if tierFilter ~= "all" and tostring(e.tier) ~= tostring(tierFilter) then pass = false end
        if locFilter ~= "all" then
            local locOK = false
            if sum and sum.locs then
                for loc in pairs(sum.locs) do
                    if loc == locFilter then locOK = true break end
                end
            end
            if not locOK then pass = false end
        end
        if availOnly and mode == "live" and (sum == nil or sum.avail == 0) then pass = false end
        if pass then table.insert(filtered, row) end
    end

    -- sort
    local sortMode = CONFIG.teleSort
    table.sort(filtered, function(a, b)
        if sortMode == "tier" then
            return a.entry.tier < b.entry.tier
        elseif sortMode == "price" then
            return Cat.price(a.entry) < Cat.price(b.entry)
        elseif sortMode == "distance" then
            local da = a.summary and a.summary.nearestDist or math.huge
            local db = b.summary and b.summary.nearestDist or math.huge
            return da < db
        end
        return a.entry.name < b.entry.name
    end)

    if #filtered == 0 then
        local empty = Comp.mk("Frame", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 60),
        }, grid)
        Comp.mk("TextLabel", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, 0),
            Font = Enum.Font.Gotham,
            Text = (mode == "live" and "No vehicles currently in the world matching filters." or "No vehicles in catalog matching filters."),
            TextColor3 = Comp.T.MUTED, TextSize = 12,
        }, empty)
        return
    end

    for i, row in ipairs(filtered) do
        local e   = row.entry
        local sum = row.summary
        local card = Comp.mk("Frame", {
            BackgroundColor3 = Comp.T.CARD,
            BorderSizePixel = 0,
            LayoutOrder = i,
        }, grid)
        Comp.corner(10, card)
        Comp.stroke(Cat.TIER_COLOR[e.tier] or Comp.T.STROKE, 0.4, 1, card)
        Comp.padding(10, card)

        local tierChip = Comp.mk("TextLabel", {
            BackgroundColor3 = Cat.TIER_COLOR[e.tier] or Comp.T.MUTED,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 0, 0, 0),
            Size = UDim2.new(0, 32, 0, 18),
            Font = Enum.Font.GothamBold,
            Text = "T" .. tostring(e.tier),
            TextColor3 = Comp.T.BG, TextSize = 10,
        }, card)
        Comp.corner(9, tierChip)

        Comp.mk("TextLabel", {
            BackgroundTransparency = 1,
            Position = UDim2.new(0, 40, 0, 0),
            Size = UDim2.new(1, -170, 0, 18),
            Font = Enum.Font.GothamBold,
            Text = e.name,
            TextColor3 = Comp.T.TEXT, TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)

        -- status/price/distance/location
        local statText
        if sum then
            statText = string.format("%s · %s · %s · %s",
                Utils.fmtMoney(sum.price or Cat.price(e)),
                tostring(sum.count) .. " live",
                Utils.fmtDist(sum.nearestDist) .. " studs",
                (function()
                    local parts = {}
                    for loc in pairs(sum.locs) do table.insert(parts, loc) end
                    return #parts > 0 and parts[1] or "?"
                end)())
        else
            statText = Utils.fmtMoney(Cat.price(e)) .. " · not spawned"
        end

        Comp.mk("TextLabel", {
            BackgroundTransparency = 1,
            Position = UDim2.new(0, 0, 0, 22),
            Size = UDim2.new(1, -84, 0, 16),
            Font = Enum.Font.Gotham,
            Text = statText,
            TextColor3 = Comp.T.MUTED, TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)

        local tpBtn = Comp.mk("TextButton", {
            AutoButtonColor = false,
            BackgroundColor3 = sum and (sum.avail > 0 and Comp.accent() or Comp.T.CARD_H) or Comp.T.CARD_H,
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, 0, 0, 0),
            Size = UDim2.new(0, 80, 0, 22),
            Font = Enum.Font.GothamBold,
            Text = sum and (sum.avail > 0 and "TELEPORT" or "IN USE") or "OFFLINE",
            TextColor3 = Comp.T.WHITE, TextSize = 10,
        }, card)
        Comp.corner(6, tpBtn)
        tpBtn.MouseButton1Click:Connect(function()
            if sum then
                LiveV.teleportTo(e)
                Pages.refreshTeleportStatuses()
            else
                Main.toast(e.name .. " is not currently in the world.", "error")
            end
        end)

        card.Size = UDim2.new(1, 0, 0, 52)
    end
end

function Pages.buildTeleport()
    local scroll = Shell.PAGE_DEFS[2].scroll
    for _, c in ipairs(scroll:GetChildren()) do
        if not c:IsA("UIListLayout") then c:Destroy() end
    end
    local order = 0
    local function nextOrder() order = order + 1; return order end

    Comp.createSectionHeader(scroll, "Teleport",
        "Live stock · available first · validated before move", nextOrder())

    -- live totals row
    local totals = Comp.mk("Frame", {
        BackgroundColor3 = Comp.T.CARD,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 54),
        LayoutOrder = nextOrder(),
    }, scroll)
    Comp.corner(10, totals)
    Comp.stroke(Comp.T.STROKE, 0.3, 1, totals)
    Comp.padding(10, totals)

    local totalsLabel = Comp.mk("TextLabel", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 1, 0),
        Font = Enum.Font.GothamMedium,
        Text = "",
        TextColor3 = Comp.T.TEXT, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, totals)

    -- filter row
    local filterRow = Comp.mk("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 46),
        LayoutOrder = nextOrder(),
    }, scroll)
    Comp.mk("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
        VerticalAlignment = Enum.VerticalAlignment.Center,
    }, filterRow)

    local function pillButton(parent, label, key, value, order)
        local btn = Comp.mk("TextButton", {
            AutoButtonColor = false,
            BackgroundColor3 = (tostring(CONFIG[key]) == tostring(value)) and Comp.accent() or Comp.T.CARD,
            BorderSizePixel = 0,
            Size = UDim2.new(0, 74, 0, 30),
            LayoutOrder = order,
            Font = Enum.Font.GothamBold, Text = label,
            TextColor3 = Comp.T.WHITE, TextSize = 11,
        }, parent)
        Comp.corner(8, btn)
        Comp.hoverable(btn, btn.BackgroundColor3, Comp.T.CARD_H)
        btn.MouseButton1Click:Connect(function()
            Comp.set(key, value)
            for _, c in ipairs(parent:GetChildren()) do
                if c:IsA("TextButton") then
                    local matches = false
                    if c == btn then matches = true end
                    c.BackgroundColor3 = matches and Comp.accent() or Comp.T.CARD
                end
            end
            Pages._renderTeleportCards()
        end)
        return btn
    end

    pillButton(filterRow, "LIVE",     "teleMode",      "live",     1)
    pillButton(filterRow, "CATALOG",  "teleMode",      "catalog",  2)

    local spacer = Comp.mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(0, 8, 0, 1), LayoutOrder = 3}, filterRow)

    local availToggle = Comp.mk("TextButton", {
        AutoButtonColor = false,
        BackgroundColor3 = CONFIG.teleAvailable and Comp.accent() or Comp.T.CARD,
        BorderSizePixel = 0,
        Size = UDim2.new(0, 110, 0, 30),
        LayoutOrder = 4,
        Font = Enum.Font.GothamBold, Text = "AVAILABLE ONLY",
        TextColor3 = Comp.T.WHITE, TextSize = 11,
    }, filterRow)
    Comp.corner(8, availToggle)
    availToggle.MouseButton1Click:Connect(function()
        CONFIG.teleAvailable = not CONFIG.teleAvailable
        availToggle.BackgroundColor3 = CONFIG.teleAvailable and Comp.accent() or Comp.T.CARD
        Conf.save()
        Pages._renderTeleportCards()
    end)

    local refreshBtn = Comp.mk("TextButton", {
        AutoButtonColor = false,
        BackgroundColor3 = Comp.T.CARD_H,
        BorderSizePixel = 0,
        Size = UDim2.new(0, 74, 0, 30),
        LayoutOrder = 5,
        Font = Enum.Font.GothamBold, Text = "RE-SCAN",
        TextColor3 = Comp.T.TEXT, TextSize = 11,
    }, filterRow)
    Comp.corner(8, refreshBtn)
    refreshBtn.MouseButton1Click:Connect(function()
        LiveV.rescan(true)
        Pages.refreshTeleportStatuses()
    end)

    -- grid of cards
    local grid = Comp.mk("Frame", {
        Name = "TeleGrid",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = nextOrder(),
    }, scroll)
    Comp.mk("UIListLayout", {
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, grid)
    Pages._teleGrid = grid

    Pages._renderTeleportCards()

    -- slow status refresh timer (visual only)
    task.spawn(function()
        while alive and not LOOPS_STOP do
            task.wait(1.5)
            if not Pages._teleGrid or not Pages._teleGrid.Parent then break end
            if Shell.activePage ~= "teleport" then break end
            pcall(function()
                local inWorld, avail = LiveV.liveTotals()
                local counts = LiveV.countByTier()
                totalsLabel.Text = string.format(
                    "Live in world: %d  ·  available: %d    |    T1 %d  T2 %d  T3 %d  T4 %d  T5 %d",
                    inWorld, avail, counts[1], counts[2], counts[3], counts[4], counts[5])
            end)
        end
    end)
end

-- Settings page --------------------------------------------------------------
function Pages.buildSettings()
    local scroll = Shell.PAGE_DEFS[3].scroll
    for _, c in ipairs(scroll:GetChildren()) do
        if not c:IsA("UIListLayout") then c:Destroy() end
    end
    local order = 0
    local function nextOrder() order = order + 1; return order end

    Comp.createSectionHeader(scroll, "Interface", "Theme + scale", nextOrder())
    local uiCard = Comp.createCard(scroll, 260, nextOrder())
    Comp.mk("UIListLayout", {
        Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder,
    }, uiCard)

    Comp.createDropdown(uiCard, "accent", {
        {label = "Violet",  value = "violet"},
        {label = "Blue",    value = "blue"},
        {label = "Crimson", value = "crimson"},
        {label = "Emerald", value = "emerald"},
    }, "Accent", function(v)
        Main.toast("Accent set to " .. v .. " — reopen hub to fully apply", "info")
    end)
    Comp.createSlider(uiCard, "uiScale", 0.75, 1.25, 0.05, "UI Scale",
        function(v) return string.format("%.2fx", v) end,
        function(v) Shell.applyScale(v) end)
    Comp.createToggle(uiCard, "blurEnabled", "Blur background", "Enables a blur effect while the hub is open")
    Comp.createToggle(uiCard, "animations", "UI animations", "Tweened toggles and card openings")
    Comp.createToggle(uiCard, "sidebarCollapsed", "Collapse sidebar", "Icon-only sidebar")

    Comp.createSectionHeader(scroll, "ESP", "Highlight + billboards for live junkyard cars", nextOrder())
    local espCard = Comp.createCard(scroll, 0, nextOrder())
    espCard.AutomaticSize = Enum.AutomaticSize.Y
    Comp.mk("UIListLayout", {
        Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder,
    }, espCard)

    Comp.createToggle(espCard, "espGlobal", "ESP enabled", "Master toggle")
    Comp.createToggle(espCard, "espT1", "Tier 1", nil)
    Comp.createToggle(espCard, "espT2", "Tier 2", nil)
    Comp.createToggle(espCard, "espT3", "Tier 3", nil)
    Comp.createToggle(espCard, "espT4", "Tier 4", nil)
    Comp.createToggle(espCard, "espT5", "Tier 5", nil)
    Comp.createToggle(espCard, "espHighlight", "Highlight outline", "Neon outline on each tracked car")
    Comp.createToggle(espCard, "espShowName", "Show name", nil)
    Comp.createToggle(espCard, "espShowTier", "Show tier", nil)
    Comp.createToggle(espCard, "espShowDist", "Show distance", nil)
    Comp.createToggle(espCard, "espShowPrice", "Show price", nil)
    Comp.createToggle(espCard, "espShowLoc", "Show location", nil)
    Comp.createSlider(espCard, "espMaxDist", 200, 5000, 100, "Max distance",
        function(v) return tostring(math.floor(v)) .. " studs" end,
        function() end)
    Comp.createSlider(espCard, "espMaxLabels", 5, 100, 1, "Max labels",
        function(v) return tostring(math.floor(v)) end,
        function() end)
    Comp.createDropdown(espCard, "espColorMode", {
        {label = "Tier color", value = "tier"},
        {label = "Custom",     value = "custom"},
    }, "Color mode", function()
        ESPSys.clearAll()
    end)
    Comp.createDropdown(espCard, "espCustomColor", {
        {label = "Violet",  value = "violet"},
        {label = "Blue",    value = "blue"},
        {label = "Crimson", value = "crimson"},
        {label = "Emerald", value = "emerald"},
    }, "Custom color", function()
        ESPSys.clearAll()
    end)

    Comp.createSectionHeader(scroll, "Notifications", "Spawn alerts for tiers 3-5", nextOrder())
    local nCard = Comp.createCard(scroll, 0, nextOrder())
    nCard.AutomaticSize = Enum.AutomaticSize.Y
    Comp.mk("UIListLayout", {
        Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder,
    }, nCard)

    Comp.createToggle(nCard, "notifEnabled", "Notifications enabled", nil)
    Comp.createToggle(nCard, "notifT3", "Notify Tier 3", nil)
    Comp.createToggle(nCard, "notifT4", "Notify Tier 4", nil)
    Comp.createToggle(nCard, "notifT5", "Notify Tier 5", nil)
    Comp.createSlider(nCard, "notifDuration", 2, 20, 1, "Duration",
        function(v) return tostring(math.floor(v)) .. "s" end, nil)
    Comp.createSlider(nCard, "notifMax", 1, 10, 1, "Max stacked",
        function(v) return tostring(math.floor(v)) end, nil)
    Comp.createDropdown(nCard, "notifPosition", {
        {label = "Right", value = "Right"},
        {label = "Left",  value = "Left"},
    }, "Position", function()
        Shell.applyNotifPosition()
    end)

    Comp.createSectionHeader(scroll, "Config", nil, nextOrder())
    local cfgCard = Comp.createCard(scroll, 50, nextOrder())
    local resetBtn = Comp.mk("TextButton", {
        AutoButtonColor = false,
        BackgroundColor3 = Comp.T.BAD,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 1, 0),
        Font = Enum.Font.GothamBold, Text = "RESET CONFIG TO DEFAULT",
        TextColor3 = Comp.T.WHITE, TextSize = 12,
    }, cfgCard)
    Comp.corner(8, resetBtn)
    Comp.hoverable(resetBtn, Comp.T.BAD, Color3.fromRGB(180, 60, 60))
    resetBtn.MouseButton1Click:Connect(function()
        Conf.reset()
        Main.toast("Config reset — reopen hub", "success")
    end)
end

-- Register pages -------------------------------------------------------------
Shell.PAGE_DEFS = {
    {id = "dashboard", title = "Dashboard", icon = "D", build = Pages.buildDashboard, refresh = function() if Pages.refreshDashboard then Pages.refreshDashboard() end end},
    {id = "teleport",  title = "Teleport",  icon = "T", build = Pages.buildTeleport,  refresh = Pages.refreshTeleportStatuses},
    {id = "settings",  title = "Settings",  icon = "S", build = Pages.buildSettings},
}

-- ============================================================ MAIN ===========
Main.nwBaseline  = nil
Main._dirty      = false

function Main.markDataDirty() Main._dirty = true end
function Main.refreshData(force) if force then Main._dirty = true end end
function Main.toast(msg, t) Comp.createToast(msg, t) end

local function spawnTool()
    local ok = pcall(function()
        local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
        if not backpack then return end
        local oldTool = backpack:FindFirstChild("Car Tracker")
        if oldTool and oldTool:GetAttribute("ZCT_Marker") == true then oldTool:Destroy() end

        local tool = Instance.new("Tool")
        tool.Name            = "Car Tracker"
        tool.RequiresHandle  = false
        tool.CanBeDropped    = false
        tool:SetAttribute("ZCT_Marker", true)

        local handle = Instance.new("Part")
        handle.Name          = "Handle"
        handle.Size          = Vector3.new(0.1, 0.1, 0.1)
        handle.Transparency  = 1
        handle.CanCollide    = false
        handle.Parent        = tool

        tool.Activated:Connect(function()
            Shell.toggle()
        end)
        tool.Parent = backpack
    end)
    return ok
end

local function onCharAdded()
    task.wait(1)
    if alive then spawnTool() end
end

function Main.init()
    Profile.connect()
    Shell.build()
    LiveV.rescan(true)

    bind(CollectionService:GetInstanceAddedSignal("JunkVehicle"):Connect(function(model)
        LiveV.register(model, true)
    end))
    bind(CollectionService:GetInstanceRemovedSignal("JunkVehicle"):Connect(function(model)
        LiveV.unregister(model)
    end))

    -- keybinds
    bind(UserInputService.InputBegan:Connect(function(input, gpe)
        if gpe then return end
        local key = input.KeyCode
        if key == Enum.KeyCode.P or key == Enum.KeyCode.RightShift then
            Shell.toggle()
        elseif key == Enum.KeyCode.Escape and Shell.isOpen() then
            Shell.close()
        end
    end))

    -- data dirty coalescer
    task.spawn(function()
        while alive and not LOOPS_STOP do
            task.wait(0.5)
            if Main._dirty then
                Main._dirty = false
                pcall(function()
                    Profile.trackMoney()
                    if Shell.activePage == "dashboard" and Pages.refreshDashboard then
                        Pages.refreshDashboard()
                    end
                    if Shell.footerLive then
                        Shell.footerLive.Text = "data: " ..
                            (Profile.isConnected() and "profile replica LIVE" or "profile connecting...")
                        Shell.footerLive.TextColor3 = Profile.isConnected() and Comp.T.GOOD or Comp.T.MUTED
                    end
                end)
            end
        end
    end)

    -- ESP loop
    bind(RunService.RenderStepped:Connect(function()
        if not alive then return end
        pcall(ESPSys.update)
    end))

    -- viewport watcher
    task.spawn(function()
        while alive and not LOOPS_STOP do
            task.wait(0.5)
            pcall(Shell.checkViewport)
        end
    end)

    -- clock
    task.spawn(function()
        while alive and not LOOPS_STOP do
            task.wait(1)
            if Shell.clockLabel then
                Shell.clockLabel.Text = os.date("%H:%M:%S")
            end
        end
    end)

    -- tool
    spawnTool()
    bind(LocalPlayer.CharacterAdded:Connect(onCharAdded))

    -- cleanup registrar
    genv.__ZENX_CAR_TRACKER_CLEANUP = function()
        alive = false
        LOOPS_STOP = true
        for _, c in ipairs(CONNS) do pcall(function() c:Disconnect() end) end
        CONNS = {}
        pcall(ESPSys.clearAll)
        for _, guiName in ipairs({"ZCT_Hub", "ZCT_Toasts", "ZCT_Notifs", "ZCT_Mini"}) do
            pcall(function()
                local old = PlayerGui:FindFirstChild(guiName)
                if old then old:Destroy() end
            end)
        end
        pcall(function()
            for _, holder in ipairs({LocalPlayer:FindFirstChild("Backpack"), LocalPlayer.Character}) do
                if holder then
                    local t = holder:FindFirstChild("Car Tracker")
                    if t and t:GetAttribute("ZCT_Marker") == true then t:Destroy() end
                end
            end
        end)
        pcall(function()
            if Shell.blur then Shell.blur:Destroy() end
        end)
    end

    Main.toast("Car Tracker v" .. VERSION .. " loaded", "success")
end

-- ============================================================ BOOT ===========
Conf.load()
Main.init()
