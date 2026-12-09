--!nocheck
--═════════════════════════════════════════════════════════════════════════
--  ZENX HUB · VEHICLE INTELLIGENCE
--  Game: [UPD] Junk Mechanics (PlaceId 70435795041539)
--
--  Single-file client script. No external libraries, no loadstring, no
--  HttpGet, no RemoteEvents. A classic script-hub window (big, wide and
--  draggable, ~1080x780 on a 1080p viewport) rendering a fixed 1000-wide
--  design canvas through a UIScale. Carried in your backpack as the
--  "ZENX Hub" tool: equip/activate it or press P to toggle. Escape
--  hides the hub. Works on PC, Android and iOS: every list scrolls by
--  mouse wheel, drag and touch fling through a single global input
--  hit-test (touch may begin on any card or button).
--
--  * 6 tabs: Dashboard / Vehicles / Deals / Garage / ESP / Settings
--  * Catalog images: every vehicle renders its real artwork asset
--   (rbxassetid:// from the game's own catalog data).
--  * Reads the game's live PlayerProfile replica (ReplicaService) for
--   Money / XP / race wins, plus junkyard grades, garage slot grades,
--   vehicle weights and the Cmdr Rank attribute.
--  * Custom inertial scroll physics, glass cards, toasts, centered
--    modals, live 4s rescans, catalog-backed vehicle identification.
--  * ESP renders real Highlights + BillboardGuis from live config.
--  * Teleport (only on explicit tap) uses PivotTo + velocity zeroing +
--    humanoid physics state to resist rubberbanding.
--  * Config persists to disk only when the executor provides the
--    filesystem API; otherwise persistence silently no-ops.
--═════════════════════════════════════════════════════════════════════════

--═════════════════════════════════════════════════════════════════════════
-- 1 · SERVICES + CLEANUP
--═════════════════════════════════════════════════════════════════════════
local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")
local UserInputService  = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local HttpService       = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace         = game:GetService("Workspace")

local LP        = Players.LocalPlayer
local PlayerGui = LP:WaitForChild("PlayerGui")

-- kill a previous instance of this script
if _G.__ZENX_HUB_CLEANUP then
        pcall(_G.__ZENX_HUB_CLEANUP)
end
if _G.__ZENX_PAD_CLEANUP then
        pcall(_G.__ZENX_PAD_CLEANUP)     -- shut down an older ZENX Pad build
        _G.__ZENX_PAD_CLEANUP = nil
end
if _G.__ZENX_PHONE_CLEANUP then
        pcall(_G.__ZENX_PHONE_CLEANUP)   -- shut down an older ZENX Phone build
        _G.__ZENX_PHONE_CLEANUP = nil
end

local Alive       = true
local Connections = {}
local function bind(signal, handler)
        local c = signal:Connect(handler)
        Connections[#Connections + 1] = c
        return c
end
_G.__ZENX_HUB_CLEANUP = function()
        Alive = false
        for _, c in ipairs(Connections) do
                pcall(function() c:Disconnect() end)
        end
        Connections = {}
end

--═════════════════════════════════════════════════════════════════════════
-- 2 · SAFE GLOBALS + FILESYSTEM GUARD
--═════════════════════════════════════════════════════════════════════════
local safeType = typeof or type        -- typeof fallback on low-UNC executors
local clock    = os.clock              -- never call tick() directly
local BOOT_TIME = clock()               -- session start (live "session time" stat)

local FS_WRITEFILE = writefile
local FS_READFILE  = readfile
local FS_ISFILE    = isfile
local FS_ISFOLDER  = isfolder
local FS_MAKEFOLDER = makefolder

local FS_OK = (safeType(FS_WRITEFILE) == "function")
        and (safeType(FS_READFILE) == "function")
        and (safeType(FS_ISFOLDER) == "function")
        and (safeType(FS_MAKEFOLDER) == "function")

local CONFIG_DIR  = "ZENX_Phone"   -- kept so saved settings from the phone build carry over
local CONFIG_FILE = CONFIG_DIR .. "/config.json"

--═════════════════════════════════════════════════════════════════════════
-- 3 · THEME PALETTE (THEMES + B)
--═════════════════════════════════════════════════════════════════════════
local B = {                                   -- base (non-accent) palette
        bezel  = Color3.fromRGB(18, 18, 22),
        card  = Color3.fromRGB(13, 20, 31),
        card2 = Color3.fromRGB(9, 15, 25),
        navBg = Color3.fromRGB(11, 17, 27),
        line  = Color3.fromRGB(38, 54, 74),
        text  = Color3.fromRGB(233, 242, 255),
        muted = Color3.fromRGB(155, 168, 184),
        dim   = Color3.fromRGB(118, 131, 148),
        green = Color3.fromRGB(55, 217, 154),
        amber = Color3.fromRGB(255, 180, 84),
        red   = Color3.fromRGB(255, 100, 125),
}

local THEMES = {
        { name = "Ocean",   accent = Color3.fromRGB(22, 139, 255),  accent2 = Color3.fromRGB(57, 217, 255) },
        { name = "Ember",   accent = Color3.fromRGB(255, 138, 69),  accent2 = Color3.fromRGB(255, 199, 128) },
        { name = "Forest",  accent = Color3.fromRGB(73, 189, 131),  accent2 = Color3.fromRGB(133, 232, 180) },
        { name = "Nebula",  accent = Color3.fromRGB(155, 131, 255), accent2 = Color3.fromRGB(199, 182, 255) },
        { name = "Emerald", accent = Color3.fromRGB(33, 201, 154),   accent2 = Color3.fromRGB(97, 240, 197) },
        { name = "Crimson", accent = Color3.fromRGB(255, 82, 108),  accent2 = Color3.fromRGB(255, 145, 164) },
}

-- live theme tokens (rebuilt by applyTheme)
local T = { name = "Ocean", A = THEMES[1].accent, A2 = THEMES[1].accent2, AD = THEMES[1].accent, AF = THEMES[1].accent, AS = THEMES[1].accent }

-- forward-declared shell hooks (assigned in section 8)
local BrandGrad, styleNav, ShadowGlow, Aurora, AuroraGrad
local SolidChip, SolidChipStrk, SolidChipText

local function themeByName(n)
        for _, th in ipairs(THEMES) do
                if th.name == n then return th end
        end
        return THEMES[1]
end

local function applyTheme(name)
        local th = themeByName(name)
        T.name = th.name
        T.A  = th.accent
        T.A2 = th.accent2
        T.AD = th.accent:Lerp(Color3.new(0, 0, 0), 0.45)
        T.AF = th.accent:Lerp(B.card, 0.82)   -- subtle accent fill
        T.AS = th.accent:Lerp(B.card, 0.52)  -- accent stroke
        if BrandGrad then
                pcall(function() BrandGrad.Color = ColorSequence.new(T.A, T.AD) end)
        end
        if ShadowGlow then
                pcall(function() ShadowGlow.BackgroundColor3 = T.A end)
        end
        if Aurora then
                pcall(function()
                        Aurora.BackgroundColor3 = T.A
                        if AuroraGrad then
                                AuroraGrad.Color = ColorSequence.new(
                                        T.A:Lerp(Color3.fromRGB(16, 26, 44), 0.35),
                                        Color3.fromRGB(5, 8, 14))
                        end
                end)
        end
        if SolidChip then
                pcall(function()
                        SolidChip.BackgroundColor3 = T.AF
                        if SolidChipStrk then SolidChipStrk.Color = T.AS end
                        if SolidChipText then SolidChipText.TextColor3 = T.A2 end
                end)
        end
        if styleNav then
                pcall(styleNav)
        end
end

--═════════════════════════════════════════════════════════════════════════
-- 4 · CATALOG (74 vehicles · tiers 1-5)
--═════════════════════════════════════════════════════════════════════════
local CATALOG = {
        -- tier 1
        ["volkswald-bite-classic"] = { name = "Volkswald Bite Classic", tier = 1, price = 8500,    engine = "L4",  profit = 0.7,   image = 90490327688239 },
        ["chevy"]                  = { name = "Chevlon Sparc",          tier = 1, price = 9000,    engine = "L4",  profit = 0.7,   image = 114725225189613 },
        ["volkswagen-mk4"]         = { name = "Volkswald Vetta MK4",     tier = 1, price = 10500,   engine = "L4",  profit = 0.7,   image = 120721031885487 },
        ["expedition-2003"]       = { name = "Falcon Experian",         tier = 1, price = 12100,   engine = "L4",  profit = 0.7,   image = 128795353878695 },
        ["deep-warner"]            = { name = "Deep Warner",            tier = 1, price = 13500,   engine = "L4",  profit = 0.7,   image = 125028876910625 },
        ["civic"]                  = { name = "Hondo Civix",            tier = 1, price = 14000,   engine = "L4",  profit = 0.7,   image = 101341361938385 },
        ["camry"]                  = { name = "Tonyoda Camrio",         tier = 1, price = 16200,   engine = "L4",  profit = 0.65,  image = 122779778427601 },
        -- tier 2
        ["cobalt"]                  = { name = "Chevlon Cobble",        tier = 2, price = 23400,   engine = "L4",  profit = 0.6,   image = 76773315487829 },
        ["audi"]                    = { name = "Avanti A4",             tier = 2, price = 30500,   engine = "L6",  profit = 0.5,   image = 86405409532989 },
        ["bmw-320i"]                = { name = "Bavari 320i",          tier = 2, price = 37700,   engine = "L6",  profit = 0.5,   image = 107687023500535 },
        ["sabre-900"]               = { name = "Sabre 900 Turbo",       tier = 2, price = 42000,   engine = "L4",  profit = 0.5,   image = 136862615150416 },
        ["volkswagen-mk7"]          = { name = "Volkswald Golfo GTI MK7", tier = 2, price = 45000, engine = "L4",  profit = 0.5,   image = 110517013441078 },
        ["el-paso"]                 = { name = "Chevlon El Paso SS",    tier = 2, price = 47000,   engine = "L6",  profit = 0.4,   image = 109202376220597 },
        ["civix-rk"]                = { name = "Civix RK",              tier = 2, price = 48500,   engine = "L6",  profit = 0.5,   image = 128300538310608 },
        ["cooper-s"]                = { name = "Minton Club S",         tier = 2, price = 48500,   engine = "L4",  profit = 0.5,   image = 114964342762020 },
        ["bmw-e36"]                 = { name = "Bavari 325 E36",       tier = 2, price = 52700,   engine = "L6",  profit = 0.5,   image = 107687023500535 },
        ["mazda-miata-na"]          = { name = "Mizdo Miato",           tier = 2, price = 52700,   engine = "L4",  profit = 0.5,   image = 127017023885050 },
        ["rx8"]                     = { name = "Mizdo XR-8",            tier = 2, price = 52700,   engine = "L6",  profit = 0.5,   image = 112462250609828 },
        ["hondo-integral"]          = { name = "Hondo Integral",        tier = 2, price = 55700,   engine = "L4",  profit = 0.5,   image = 77162175573994 },
        ["revolution"]              = { name = "Revolution",            tier = 2, price = 56500,   engine = "L4",  profit = 0.5,   image = 90373620932824 },
        -- tier 3
        ["subaru"]                  = { name = "Subari WRX",            tier = 3, price = 60600,   engine = "L4",  profit = 0.651, image = 133330639153070 },
        ["toyota-gr-corolla"]       = { name = "Toyoda GR Corolo",      tier = 3, price = 60600,   engine = "L4",  profit = 0.651, image = 133330639153070 },
        ["ford"]                    = { name = "Falcon Foco RS",       tier = 3, price = 75500,   engine = "L4",  profit = 0.5301, image = 80578885100909 },
        ["mustang"]                 = { name = "Falcon Stallion GT",    tier = 3, price = 89000,   engine = "V6",  profit = 0.5115, image = 140379527941138 },
        ["falcon-f150"]             = { name = "Falcon F-150 Thunderbolt", tier = 3, price = 98000, engine = "V8",  profit = 0.5115, image = 128068819350503 },
        ["nissan"]                  = { name = "Nitson 350Z",          tier = 3, price = 101800,  engine = "V6",  profit = 0.5115, image = 87705668982270 },
        ["toyota-supra-mk3"]        = { name = "Tonyoda Supro",        tier = 3, price = 101800,  engine = "L6",  profit = 0.5115, image = 135316111916680 },
        ["s2000"]                    = { name = "Hondo R2000",           tier = 3, price = 104000,  engine = "L6",  profit = 0.5115, image = 99128042638748 },
        ["lexus-is350"]             = { name = "Leksoh IZ 350",         tier = 3, price = 105000,  engine = "V6",  profit = 0.5115, image = 99021790384394 },
        ["300-srt8"]                = { name = "Crylon 300 S8",         tier = 3, price = 113500,  engine = "V6",  profit = 0.5115, image = 112022737036831 },
        ["gro-juzge"]               = { name = "GRO Juzge",             tier = 3, price = 118000,  engine = "V6",  profit = 0.5115, image = 136037308607490 },
        ["camaro"]                  = { name = "Chevlon Camero SS",     tier = 3, price = 125000,  engine = "V6",  profit = 0.5208, image = 138218752807382 },
        ["cadicol-bts-5"]           = { name = "Cadicol BTS-5",         tier = 3, price = 129000,  engine = "V6",  profit = 0.5115, image = 90572839940947 },
        ["dodge-charger"]           = { name = "Bull Pursuit SRT 392",  tier = 3, price = 135000,  engine = "V8",  profit = 0.5115, image = 138858612554991 },
        ["bavari-346-je"]           = { name = "Bavari 346 Junk Edition", tier = 3, price = 150000, engine = "V6", profit = 0.5,   image = 139220491744464 },
        ["mercer-190i"]             = { name = "Mercer 190i",           tier = 3, price = 150000,  engine = "V6",  profit = 0.5,   image = 115286006625327 },
        ["bavaris-w2"]              = { name = "Bavari W2",             tier = 3, price = 175000,  engine = "L6",  profit = 0.4278, image = 131882136824848 },
        -- tier 4
        ["corbeta-s6"]              = { name = "Chevlon Corbeta S6",    tier = 4, price = 167500,  engine = "V8",  profit = 0.55,  image = 120149052347040 },
        ["phoenix-firehawk"]        = { name = "Phoenix Firehawk",      tier = 4, price = 167500,  engine = "V8",  profit = 0.55,  image = 131209001207433 },
        ["aston-2018"]              = { name = "Anto Marto",            tier = 4, price = 196000,  engine = "V8",  profit = 0.5,   image = 93902148470398 },
        ["cobra-apt"]               = { name = "Falcon Stallion Cobra APT", tier = 4, price = 215000, engine = "V8", profit = 0.3,  image = 78033835513973 },
        ["bmw"]                     = { name = "Bavari W4",             tier = 4, price = 250000,  engine = "L6",  profit = 0.4,   image = 123995069764888 },
        ["pursuit-1970"]            = { name = "Bull Pursuit R/T '70", tier = 4, price = 250000,  engine = "HEMI-V8-6.2L", profit = 0.55, image = 83764934305831 },
        ["honda-nsx"]               = { name = "Hondo NZX",             tier = 4, price = 284500,  engine = "V6",  profit = 0.35,  image = 132116860513348 },
        ["dtx-777"]                 = { name = "DTX 777",               tier = 4, price = 300000,  engine = "V8",  profit = 0.33,  image = 92501644873753 },
        ["hot-rod"]                 = { name = "Falcon Deuce Roadster", tier = 4, price = 302000, engine = "V8",  profit = 0.55,  image = 71791244441157 },
        ["fury"]                    = { name = "Plymont Fury",          tier = 4, price = 302000,  engine = "V8",  profit = 0.55,  image = 113054415306370 },
        ["avanti-rz-k8"]            = { name = "Avanti RZ K8",          tier = 4, price = 320000,  engine = "V8",  profit = 0.33,  image = 139616388719745 },
        ["mercer-m21"]              = { name = "Mercer M21",             tier = 4, price = 320000,  engine = "V6",  profit = 0.33,  image = 106621834811084 },
        ["mercedes-sl650"]          = { name = "Mercer SL650",           tier = 4, price = 320000,  engine = "V12", profit = 0.33,  image = 106621834811084 },
        ["deep-stormclaw"]          = { name = "Deep Stormclaw",         tier = 4, price = 340700,  engine = "V8",  profit = 0.33,  image = 139579316437198 },
        ["nissan-gtr"]              = { name = "Nitson GR-T",            tier = 4, price = 394000,  engine = "V6",  profit = 0.33,  image = 139657469813404 },
        ["viper-2016"]              = { name = "Vipz-16",                tier = 4, price = 450000,  engine = "V8",  profit = 0.33,  image = 121135002259948 },
        ["camero-priest"]           = { name = "Chevlon Camero Priest",  tier = 4, price = 525000,  engine = "V8",  profit = 0.56,  image = 106235580959089 },
        -- tier 5
        ["mercedes"]                = { name = "Mercer AMV TG-S",        tier = 5, price = 619800,   engine = "V8",  profit = 0.3,  image = 113460298631877 },
        ["cobra-rt500"]             = { name = "Falcon Stallion Cobra RT500", tier = 5, price = 705000, engine = "V8", profit = 0.3, image = 92990563806321 },
        ["avanti-r8"]               = { name = "Avanti R8",              tier = 5, price = 728000,   engine = "V10", profit = 0.3,  image = 133483039634133 },
        ["corbeta-sr1"]             = { name = "Chevlon Corbeta SR1",    tier = 5, price = 867500,   engine = "V8",  profit = 0.3,  image = 108254214896588 },
        ["bull-pursuit-hellhack"]   = { name = "Bull Pursuit Hellhack",  tier = 5, price = 920000,   engine = "HEMI-V8-6.2L", profit = 0.33, image = 136767469997056 },
        ["monarch-gxl"]             = { name = "Mercer Monarch GXL",     tier = 5, price = 930000,   engine = "V8",  profit = 0.4,  image = 81750398967221 },
        ["bullhorn-rt10"]           = { name = "Bullhorn RT 10",        tier = 5, price = 1000000,  engine = "V10", profit = 0.25, image = 88970162627572 },
        ["mclaren-570s"]            = { name = "Loren 570Z",             tier = 5, price = 1050000,  engine = "V8",  profit = 0.25, image = 81448200765568 },
        ["ford-gt"]                 = { name = "Falcon TG",              tier = 5, price = 1250000,  engine = "V8",  profit = 0.25, image = 134688016705810 },
        ["deep-hellhack"]           = { name = "Deep Hellhack",          tier = 5, price = 1345000,  engine = "HEMI-V8-6.2L", profit = 0.15, image = 138615923588938 },
        ["leksoh-lpr"]              = { name = "Leksoh LPR",             tier = 5, price = 1380000,  engine = "V10", profit = 0.25, image = 76119580352108 },
        ["mclaren-765lt"]           = { name = "Loren 765LZ",            tier = 5, price = 1450000,  engine = "V8",  profit = 0.25, image = 75132880839815 },
        ["cavaretti-512"]           = { name = "Cavaretti Pelirogo 512", tier = 5, price = 1700000,  engine = "V12", profit = 0.2,  image = 128247491578221 },
        ["ferdinand-119-cs"]        = { name = "Ferdinand 119 CS",       tier = 5, price = 2500000,  engine = "L6",  profit = 0.2,  image = 112823647797388 },
        ["ferdinand-119-rsr3"]      = { name = "Ferdinand 119 RSR3",     tier = 5, price = 2500000,  engine = "L6",  profit = 0.2,  image = 98925939951317 },
        ["mazda-787b"]              = { name = "Mizdo 787B",             tier = 5, price = 2500000,  engine = "V8",  profit = 0.35, image = 110988801766829 },
        ["mosler-mt900"]            = { name = "Mordell MT900",         tier = 5, price = 2800000,  engine = "V8",  profit = 0.35, image = 127370703026610 },
        ["pegaso-gallante"]         = { name = "Pegaso Gallante SL",     tier = 5, price = 3428000,  engine = "V10", profit = 0.2,  image = 102452484051524 },
        ["pegaso-tornado-gro"]      = { name = "Pegaso Tornado GRO",     tier = 5, price = 3428000,  engine = "V10", profit = 0.2,  image = 119086739721154 },
        ["mercer-tk-lt"]            = { name = "Mercer TK-LT",           tier = 5, price = 4500000,  engine = "V12", profit = 0.1,  image = 108914036625515 },
}

--═════════════════════════════════════════════════════════════════════════
-- 4b · REAL GAME DATA (read-only, straight from ReplicatedStorage)
--═════════════════════════════════════════════════════════════════════════
-- The game ships its own shared data modules to the client. Reading them
-- keeps every number on this pad real instead of guessed:
--   Shared.Data.Junk.Junkyards       → junkyard grades (name / icon /
--                                     RequiredNetworth / RequiredXP /
--                                     TeleportFee / tier & vehicle weights)
--   Shared.Data.General.Gen          → garage slot grades (Slots / Cost /
--                                     DisplayName / Icon), starter money,
--                                     inventory & VIP config
-- Player stats live on the player as Money / XP / PlayTime (plus a Rank
-- attribute that gates the game's Cmdr console).

local YARD_GRADES = {}      -- { {grade,name,icon,networth,xp,fee} ... } sorted
local GARAGE_GRADES = {}    -- { {key,name,icon,slots,cost,order} ... } sorted
local STARTER_MONEY = nil
local WEIGHTS = {}          -- slug → junkyard spawn weight (game data)

local function pullWeights(cfg)
        if safeType(cfg) == "table" and safeType(cfg.VehicleWeights) == "table" then
                for vId, w in pairs(cfg.VehicleWeights) do
                        if safeType(w) == "number" then WEIGHTS[vId] = w end
                end
        end
end

pcall(function()
        local shared = ReplicatedStorage:FindFirstChild("Shared")
        if not shared then return end
        local data = shared:FindFirstChild("Data")
        if not data then return end

        -- junkyard grades
        local junk = data:FindFirstChild("Junk")
        local yards = junk and junk:FindFirstChild("Junkyards")
        if yards then
                local JD = require(yards)
                if safeType(JD) == "table" then
                        local byGrade = JD.ByGrade or JD
                        local grades = {}
                        for g, cfg in pairs(byGrade) do
                                local gn = tonumber(g)
                                if gn and safeType(cfg) == "table" and safeType(cfg.DisplayName) == "string" then
                                        grades[#grades + 1] = {
                                                grade = gn,
                                                name = cfg.DisplayName,
                                                icon = (safeType(cfg.Icon) == "string") and cfg.Icon or nil,
                                                networth = (safeType(cfg.RequiredNetworth) == "number") and cfg.RequiredNetworth or 0,
                                                xp = (safeType(cfg.RequiredXP) == "number") and cfg.RequiredXP or 0,
                                                fee = (safeType(cfg.TeleportFee) == "number") and cfg.TeleportFee or 0,
                                        }
                                        pullWeights(cfg)
                                end
                        end
                        table.sort(grades, function(a, b) return a.grade < b.grade end)
                        YARD_GRADES = grades
                end
        end

        -- garage grades + starter money + inventory
        local general = data:FindFirstChild("General")
        local gen = general and general:FindFirstChild("Gen")
        if gen then
                local G = require(gen)
                if safeType(G) == "table" then
                        if safeType(G.Starter) == "table" and safeType(G.Starter.Money) == "number" then
                                STARTER_MONEY = G.Starter.Money
                        end
                        local slots = (safeType(G.Garages) == "table") and G.Garages.Slots or nil
                        if safeType(slots) == "table" then
                                local out = {}
                                for key, s in pairs(slots) do
                                        if safeType(s) == "table" and safeType(s.DisplayName) == "string" then
                                                out[#out + 1] = {
                                                        key = key,
                                                        name = s.DisplayName,
                                                        icon = (safeType(s.Icon) == "string") and s.Icon or nil,
                                                        slots = (safeType(s.Slots) == "number") and s.Slots or 0,
                                                        cost = (safeType(s.Cost) == "number") and s.Cost or 0,
                                                        order = (safeType(s.Order) == "number") and s.Order or 99,
                                                }
                                        end
                                end
                                table.sort(out, function(a, b) return a.order < b.order end)
                                GARAGE_GRADES = out
                        end
                end
        end
end)

-- catalog artwork helper ("rbxassetid://<id>" from an image id)
local function imgURL(id)
        if id and safeType(id) == "number" and id > 0 then
                return "rbxassetid://" .. tostring(math.floor(id))
        elseif id and safeType(id) == "string" and #id > 0 then
                return id
        end
        return nil
end

local function norm(s)
        return (string.lower(tostring(s)):gsub("[%s%-_%.]", ""))
end

local SlugIndex, NameToSlug = {}, {}
for slug, info in pairs(CATALOG) do
        SlugIndex[slug] = info
        NameToSlug[norm(slug)] = slug
        NameToSlug[norm(info.name)] = slug
end

local TIER_COLOR = {
        [0] = Color3.fromRGB(160, 160, 160),
        [1] = Color3.fromRGB(220, 220, 220),
        [2] = Color3.fromRGB(140, 255, 180),
        [3] = Color3.fromRGB(120, 220, 255),
        [4] = Color3.fromRGB(210, 150, 255),
        [5] = Color3.fromRGB(255, 200, 80),
}

--═════════════════════════════════════════════════════════════════════════
-- 5 · CONFIG + LOAD/SAVE
--═════════════════════════════════════════════════════════════════════════
local DEFAULTS = {
        theme = "Ocean",
        notifications = true,
        vehicleImages = true,
        espEnabled = true,
        espHighlight = true,
        espBillboard = true,
        buyableOnly = false,
        maxDist = 500,
        maxLabels = 20,
        updateRate = 1.0,
        labelPos = "Above",
        tiers = { true, true, true, true, true },
        fields = {
                name = true, tier = true, price = true, weight = false,
                distance = true, buyability = false, sell = false, profit = false,
        },
}

local function copyDefaults()
        local c = {}
        for k, v in pairs(DEFAULTS) do
                if safeType(v) == "table" then
                        local t = {}
                        for k2, v2 in pairs(v) do t[k2] = v2 end
                        c[k] = t
                else
                        c[k] = v
                end
        end
        return c
end

local Config = copyDefaults()

local function loadConfig()
        if not FS_OK then return end
        pcall(function()
                if not FS_ISFILE(CONFIG_FILE) then return end
                local data = HttpService:JSONDecode(FS_READFILE(CONFIG_FILE))
                if safeType(data) ~= "table" then return end
                for _, th in ipairs(THEMES) do
                        if data.theme == th.name then Config.theme = data.theme end
                end
                if safeType(data.notifications) == "boolean" then Config.notifications = data.notifications end
                for _, k in ipairs({ "espEnabled", "espHighlight", "espBillboard", "buyableOnly", "vehicleImages" }) do
                        if safeType(data[k]) == "boolean" then Config[k] = data[k] end
                end
                for _, k in ipairs({ "maxDist", "maxLabels", "updateRate" }) do
                        if safeType(data[k]) == "number" then Config[k] = data[k] end
                end
                if data.labelPos == "Above" or data.labelPos == "Below" or data.labelPos == "Center" then
                        Config.labelPos = data.labelPos
                end
                if safeType(data.tiers) == "table" and #data.tiers == 5 then
                        for i = 1, 5 do
                                if data.tiers[i] == true or data.tiers[i] == false then
                                        Config.tiers[i] = data.tiers[i]
                                end
                        end
                end
                if safeType(data.fields) == "table" then
                        for k, v in pairs(data.fields) do
                                if Config.fields[k] ~= nil and safeType(v) == "boolean" then
                                        Config.fields[k] = v
                                end
                        end
                end
        end)
end

local function saveConfig()
        if not FS_OK then
                return false, "Filesystem API unavailable on this executor"
        end
        local ok = pcall(function()
                if not FS_ISFOLDER(CONFIG_DIR) then FS_MAKEFOLDER(CONFIG_DIR) end
                FS_WRITEFILE(CONFIG_FILE, HttpService:JSONEncode(Config))
        end)
        if ok then
                return true, "Saved " .. CONFIG_FILE
        end
        return false, "Write failed"
end

local function resetConfig()
        Config = copyDefaults()
end

loadConfig()
applyTheme(Config.theme)

--═════════════════════════════════════════════════════════════════════════
-- formatting helpers
--═════════════════════════════════════════════════════════════════════════
local function fmtDist(d)
        if not d or d ~= d or d == math.huge then return "—" end
        if d >= 1000 then return string.format("%.2fkm", d / 1000) end
        return string.format("%dm", math.floor(d + 0.5))
end

local function fmtPrice(n)
        if not n or n <= 0 then return "$0" end
        local s = tostring(math.floor(n + 0.5))
        s = s:reverse():gsub("(%d%d%d)", "%1,")
        s = s:reverse():gsub("^,", "")
        return "$" .. s
end

local function nowHM()
        local ok, s = pcall(function()
                local t = os.date("*t")
                local h = t.hour % 12
                if h == 0 then h = 12 end
                return string.format("%d:%02d", h, t.min)
        end)
        return ok and s or "?"
end

--═════════════════════════════════════════════════════════════════════════
-- 6 · SCROLL PHYSICS (custom, not Roblox default)
--═════════════════════════════════════════════════════════════════════════
-- design→screen scale factor (assigned in the window shell section).
-- Drag input arrives in screen pixels while canvas positions are written
-- in design units, so the scroll math converts through this factor.
local UI_SCALE = 1

local SCROLL_LERP     = 16
local SCROLL_DEADZONE = 3
local SCROLL_RUBBER   = 0.28
local SCROLL_WHEEL    = 48
local SCROLL_INERTIA  = 0.14

local ScrollStates = {}
local hoveredScroll = nil
local ScrollTouched = 0   -- clock() of last drag movement (suppresses accidental taps)
local InputLock = false   -- true while dragging a slider

local function makeScroll(name, viewport, canvas, activeCheck)
        local st = {
                name = name, viewport = viewport, canvas = canvas,
                activeCheck = activeCheck or function() return true end,
                target = 0, current = 0, dragVel = 0,
                dragging = false, lastY = 0, lastT = 0,
        }
        ScrollStates[#ScrollStates + 1] = st
        viewport.MouseEnter:Connect(function() hoveredScroll = st end)
        viewport.MouseLeave:Connect(function()
                if hoveredScroll == st then hoveredScroll = nil end
        end)
        return st
end

-- Global drag hit-testing: one handler for PC mouse AND Android/iOS touch.
-- Touching a list ANYWHERE (even on top of a card, toggle or button) starts
-- a scroll drag on the deepest visible scroll viewport that contains the
-- touch point. Deferred a tick so slider rows (which grab InputLock first)
-- always win the gesture.
bind(UserInputService.InputBegan, function(io)
        local t = io.UserInputType
        if t ~= Enum.UserInputType.MouseButton1
        and t ~= Enum.UserInputType.Touch then
                return
        end
        task.defer(function()
                if not Alive or InputLock then return end
                local x = io.Position.X
                local y = io.Position.Y
                for _, st in ipairs(ScrollStates) do
                        if st.dragging then
                                return   -- a gesture is already active
                        end
                        if st.activeCheck() and st.viewport.Parent then
                                local ap = st.viewport.AbsolutePosition
                                local as = st.viewport.AbsoluteSize
                                if as.X > 0 and as.Y > 0
                                and x >= ap.X and x <= ap.X + as.X
                                and y >= ap.Y and y <= ap.Y + as.Y then
                                        st.dragging = true
                                        st.dragVel = 0
                                        st.lastY = y
                                        st.lastT = clock()
                                        return
                                end
                        end
                end
        end)
end)

-- wheel + drag movement (single global handler)
bind(UserInputService.InputChanged, function(io)
        local t = io.UserInputType
        if t == Enum.UserInputType.Wheel then
                if hoveredScroll then
                        hoveredScroll.target = hoveredScroll.target - io.Position.Z * SCROLL_WHEEL
                end
        elseif t == Enum.UserInputType.MouseMovement
        or t == Enum.UserInputType.Touch then
                if not InputLock then
                        for _, st in ipairs(ScrollStates) do
                                if st.dragging then
                                        local dy = (io.Position.Y - st.lastY) / UI_SCALE
                                        local now = clock()
                                        local dt = now - st.lastT
                                        if dt <= 0 then dt = 1 / 120 end
                                        if math.abs(dy) >= SCROLL_DEADZONE then
                                                st.target = st.target + dy
                                                st.dragVel = dy / dt
                                                st.lastY = io.Position.Y
                                                st.lastT = now
                                                ScrollTouched = now
                                        end
                                end
                        end
                end
        end
end)

-- drag release → fling
bind(UserInputService.InputEnded, function(io)
        local t = io.UserInputType
        if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
                for _, st in ipairs(ScrollStates) do
                        if st.dragging then
                                st.dragging = false
                                st.target = st.target + st.dragVel * SCROLL_INERTIA
                                st.dragVel = 0
                        end
                end
        end
end)

-- per-frame integration
bind(RunService.RenderStepped, function(dt)
        for _, st in ipairs(ScrollStates) do
                if st.canvas.Parent and st.viewport.AbsoluteSize.Y > 0 then
                        local maxY = math.max(0, (st.canvas.AbsoluteSize.Y - st.viewport.AbsoluteSize.Y) / UI_SCALE)
                        local desired = st.target
                        if st.dragging then
                                if desired < 0 then
                                        desired = desired * SCROLL_RUBBER
                                elseif desired > maxY then
                                        desired = maxY + (desired - maxY) * SCROLL_RUBBER
                                end
                        else
                                if desired < 0 then desired = 0 end
                                if desired > maxY then desired = maxY end
                                st.target = desired
                        end
                        local diff = desired - st.current
                        if math.abs(diff) > 0.25 then
                                st.current = st.current + diff * math.min(1, dt * SCROLL_LERP)
                        else
                                st.current = desired
                        end
                        st.canvas.Position = UDim2.fromOffset(12, math.floor(st.current + 0.5))
                end
        end
end)

--═════════════════════════════════════════════════════════════════════════
-- 7 · PRIMITIVES (crn / strk / grad / pad / mk / label)
--═════════════════════════════════════════════════════════════════════════
local function mk(parent, class, props)
        local inst = Instance.new(class)
        if props then
                for k, v in pairs(props) do inst[k] = v end
        end
        inst.Parent = parent
        return inst
end

local function crn(parent, r)
        return mk(parent, "UICorner", { CornerRadius = UDim.new(0, r) })
end

local function strk(parent, color, th, trans)
        return mk(parent, "UIStroke", {
                Color = color or B.line,
                Thickness = th or 1,
                Transparency = trans or 0.2,
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
end

local function grad(parent, c1, c2, rot)
        return mk(parent, "UIGradient", {
                Color = ColorSequence.new(c1, c2),
                Rotation = rot or 90,
        })
end

local function pad(parent, l, t, r, b)
        return mk(parent, "UIPadding", {
                PaddingLeft = UDim.new(0, l),
                PaddingTop = UDim.new(0, t),
                PaddingRight = UDim.new(0, r),
                PaddingBottom = UDim.new(0, b),
        })
end

local function label(parent, props)
        local p = props or {}
        p.BackgroundTransparency = p.BackgroundTransparency or 1
        p.Font = p.Font or Enum.Font.Gotham
        p.TextColor3 = p.TextColor3 or B.text
        p.TextSize = p.TextSize or 9
        p.Text = p.Text or ""
        p.TextXAlignment = p.TextXAlignment or Enum.TextXAlignment.Left
        p.BorderSizePixel = 0
        return mk(parent, "TextLabel", p)
end

-- hover + press feedback for interactive elements
local function addHover(btn, step)
        local s = step or 0.06
        btn.MouseEnter:Connect(function()
                btn.BackgroundTransparency = math.max(0, btn.BackgroundTransparency - s)
        end)
        btn.MouseLeave:Connect(function()
                btn.BackgroundTransparency = math.min(1, btn.BackgroundTransparency + s)
        end)
        btn.MouseButton1Down:Connect(function()
                btn.BackgroundTransparency = math.max(0, btn.BackgroundTransparency - s * 2)
        end)
        btn.MouseButton1Up:Connect(function()
                btn.BackgroundTransparency = math.min(1, btn.BackgroundTransparency + s * 2)
        end)
end

--═════════════════════════════════════════════════════════════════════════
-- 8 · SCRIPT-HUB WINDOW SHELL
--═════════════════════════════════════════════════════════════════════════
-- forward declarations resolved later in the file
local togglePhone, setPhone, showPage, rebuildPage
local openModal, closeModal, toast
local refreshData, updateClock
local buildPreviewText, updatePreview, openNotificationsModal
local openVehicleModal, teleportTo

local Root = mk(PlayerGui, "ScreenGui", {
        Name = "ZENX_Hub_Root",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 999,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})

-- viewport geometry: a normal script-hub window — big, wide and centered
-- (width = min(1080, vw*0.84), height = min(780, vh*0.9)). The whole
-- interface is authored on a fixed 1000-wide design canvas and rendered
-- through a UIScale, so widget literals stay resolution-independent while
-- the window is far bigger and wider than the old phone-shaped body.
local vpW, vpH = 1920, 1080
pcall(function()
        local cam = Workspace.CurrentCamera
        if cam then
                local vs = cam.ViewportSize
                vpW, vpH = vs.X, vs.Y
        end
end)

local DESIGN_W = 1000                                   -- design canvas width
local padW = math.min(1080, math.floor(vpW * 0.84 + 0.5))
local padH = math.min(780, math.floor(vpH * 0.9 + 0.5))
UI_SCALE = padW / DESIGN_W
local DESIGN_H = math.floor(padH / UI_SCALE + 0.5)

local padOpen = false
local currentPage = "dashboard"

-- hub window container (starts off-screen right; slides in on open and
-- can be dragged anywhere by its title bar)
local Pad = mk(Root, "Frame", {
        Name = "HubWindow",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(1.5, 0, 0.5, 0),
        Size = UDim2.fromOffset(padW, padH),
        ZIndex = 10,
})

-- ambient accent glow behind the window (theme-tinted halo) plus a
-- two-layer deep drop shadow — the classic script-hub look
ShadowGlow = mk(Pad, "Frame", {
        BackgroundColor3 = T.A,
        BackgroundTransparency = 0.955,
        Size = UDim2.new(1, 150, 1, 150),
        Position = UDim2.new(0, -75, 0, -75),
        ZIndex = 0,
})
crn(ShadowGlow, 110)
local shadow1 = mk(Pad, "Frame", {
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 0.9,
        Size = UDim2.new(1, 120, 1, 120),
        Position = UDim2.new(0, -60, 0, 8),
        ZIndex = 1,
})
crn(shadow1, 90)
local shadow2 = mk(Pad, "Frame", {
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 0.8,
        Size = UDim2.new(1, 66, 1, 66),
        Position = UDim2.new(0, -33, 0, 22),
        ZIndex = 2,
})
crn(shadow2, 60)

-- window body: one rounded dark panel (no device bezel — a normal hub)
local Bezel = mk(Pad, "Frame", {
        Name = "Body",
        BackgroundColor3 = B.bezel,
        Size = UDim2.new(1, 0, 1, 0),
        ClipsDescendants = true,
        ZIndex = 3,
})
crn(Bezel, 20)
strk(Bezel, Color3.fromRGB(42, 46, 55), 1, 0.4)
grad(Bezel, Color3.fromRGB(24, 24, 30), Color3.fromRGB(12, 12, 16), 90)

-- top-of-window aurora wash (theme-tinted, fades down into the base
-- gradient behind the content)
Aurora = mk(Bezel, "Frame", {
        BackgroundColor3 = T.A,
        BackgroundTransparency = 0.93,
        Size = UDim2.new(1, 0, 0, 220),
        ZIndex = 4,
})
crn(Aurora, 20)
AuroraGrad = grad(Aurora, T.A:Lerp(Color3.fromRGB(16, 26, 44), 0.35), Color3.fromRGB(5, 8, 14), 90)

-- design root: renders the fixed 1000-wide design canvas at UI_SCALE,
-- filling the window body edge to edge
local DesignRoot = mk(Bezel, "Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(DESIGN_W, DESIGN_H),
        ZIndex = 5,
})
mk(DesignRoot, "UIScale", { Scale = UI_SCALE })

--═════════════════════════════════════════════════════════════════════════
-- 8b · TITLE BAR (brand, clock, actions, window drag handle)
--═════════════════════════════════════════════════════════════════════════
local TitleBar = mk(DesignRoot, "Frame", {
        Name = "TitleBar",
        BackgroundColor3 = B.navBg,
        BackgroundTransparency = 0.35,
        Size = UDim2.new(1, 0, 0, 56),
        ZIndex = 40,
        Active = true,
})
grad(TitleBar, Color3.fromRGB(14, 20, 31), Color3.fromRGB(9, 14, 23), 90)

local BrandMark = mk(TitleBar, "Frame", {
        BackgroundColor3 = T.A,
        Position = UDim2.fromOffset(14, 11),
        Size = UDim2.fromOffset(34, 34),
})
BrandGrad = grad(BrandMark, T.A2, T.AD, 135)
crn(BrandMark, 10)
label(BrandMark, {
        Text = "Z",
        Font = Enum.Font.GothamBlack,
        TextSize = 18,
        TextColor3 = Color3.new(1, 1, 1),
        Size = UDim2.new(1, 0, 1, 0),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Center,
})
label(TitleBar, {
        Text = "ZENX HUB",
        Font = Enum.Font.GothamBold,
        TextSize = 15,
        Position = UDim2.fromOffset(58, 10),
        Size = UDim2.fromOffset(120, 16),
})
label(TitleBar, {
        Text = "JUNK MECHANICS · VEHICLE INTELLIGENCE",
        TextSize = 8,
        TextColor3 = B.muted,
        Position = UDim2.fromOffset(58, 29),
        Size = UDim2.fromOffset(250, 10),
})
-- SOLID build chip next to the wordmark
SolidChip = mk(TitleBar, "Frame", {
        BackgroundColor3 = T.AF,
        Position = UDim2.fromOffset(176, 12),
        Size = UDim2.fromOffset(44, 14),
        ZIndex = 41,
})
crn(SolidChip, 7)
SolidChipStrk = strk(SolidChip, T.AS, 1, 0.3)
SolidChipText = label(SolidChip, {
        Text = "SOLID",
        Font = Enum.Font.GothamBold,
        TextSize = 7,
        TextColor3 = T.A2,
        Size = UDim2.new(1, 0, 1, 0),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Center,
})
-- clock in the title bar
local ClockLabel = label(TitleBar, {
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextColor3 = Color3.fromRGB(219, 232, 248),
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -152, 0, 22),
        Size = UDim2.fromOffset(90, 12),
        TextXAlignment = Enum.TextXAlignment.Right,
})
-- title bar actions (gear · bell · minimize · close)
local GearBtn = mk(TitleBar, "TextButton", {
        BackgroundColor3 = B.card,
        BackgroundTransparency = 0.55,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -124, 0, 13),
        Size = UDim2.fromOffset(30, 30),
        Text = "⚙",
        Font = Enum.Font.Gotham,
        TextSize = 14,
        TextColor3 = B.text,
        AutoButtonColor = false,
        ZIndex = 41,
})
crn(GearBtn, 9)
strk(GearBtn, B.line, 1, 0.3)
addHover(GearBtn)
GearBtn.MouseButton1Click:Connect(function() showPage("settings") end)

local BellBtn = mk(TitleBar, "TextButton", {
        BackgroundColor3 = B.card,
        BackgroundTransparency = 0.55,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -88, 0, 13),
        Size = UDim2.fromOffset(30, 30),
        Text = "✉",
        Font = Enum.Font.Gotham,
        TextSize = 13,
        TextColor3 = B.text,
        AutoButtonColor = false,
        ZIndex = 41,
})
crn(BellBtn, 9)
strk(BellBtn, B.line, 1, 0.3)
addHover(BellBtn)
local bellDot = mk(BellBtn, "Frame", {
        BackgroundColor3 = T.A2,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -5, 0, 4),
        Size = UDim2.fromOffset(5, 5),
        ZIndex = 42,
})
crn(bellDot, 3)
BellBtn.MouseButton1Click:Connect(function() openNotificationsModal() end)

local MinBtn = mk(TitleBar, "TextButton", {
        BackgroundColor3 = B.card,
        BackgroundTransparency = 0.55,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -52, 0, 13),
        Size = UDim2.fromOffset(30, 30),
        Text = "—",
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextColor3 = B.text,
        AutoButtonColor = false,
        ZIndex = 41,
})
crn(MinBtn, 9)
strk(MinBtn, B.line, 1, 0.3)
addHover(MinBtn)
MinBtn.MouseButton1Click:Connect(function()
        setPhone(false)
end)

local CloseBtn = mk(TitleBar, "TextButton", {
        BackgroundColor3 = B.card,
        BackgroundTransparency = 0.55,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -16, 0, 13),
        Size = UDim2.fromOffset(30, 30),
        Text = "✕",
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextColor3 = B.text,
        AutoButtonColor = false,
        ZIndex = 41,
})
crn(CloseBtn, 9)
strk(CloseBtn, B.line, 1, 0.3)
addHover(CloseBtn)
CloseBtn.MouseButton1Click:Connect(function()
        setPhone(false)
        task.delay(0.4, function()
                toast("Hub hidden", "Press P or activate the tool to reopen")
        end)
end)

-- window dragging (mouse or touch on the title bar)
local hubDrag = { active = false, sx = 0, sy = 0, px = 0, py = 0 }
TitleBar.InputBegan:Connect(function(io)
        local t = io.UserInputType
        if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
                hubDrag.active = true
                hubDrag.sx, hubDrag.sy = io.Position.X, io.Position.Y
                hubDrag.px, hubDrag.py = Pad.Position.X.Offset, Pad.Position.Y.Offset
                ScrollTouched = clock()   -- suppress accidental taps under the bar
        end
end)
bind(UserInputService.InputChanged, function(io)
        local t = io.UserInputType
        if hubDrag.active
        and (t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch) then
                local dx = io.Position.X - hubDrag.sx
                local dy = io.Position.Y - hubDrag.sy
                local nx = math.clamp(hubDrag.px + dx, -(vpW / 2) + 70, (vpW / 2) - 70)
                local ny = math.clamp(hubDrag.py + dy, -(vpH / 2) + 28, (vpH / 2) - 28)
                Pad.Position = UDim2.new(0.5, nx, 0.5, ny)
        end
end)
bind(UserInputService.InputEnded, function(io)
        local t = io.UserInputType
        if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
                hubDrag.active = false
        end
end)

--═════════════════════════════════════════════════════════════════════════
-- 8c · TAB BAR (6 tabs across the top, under the title bar)
--═════════════════════════════════════════════════════════════════════════
local NavBar = mk(DesignRoot, "Frame", {
        BackgroundColor3 = B.navBg,
        BackgroundTransparency = 0.2,
        Position = UDim2.fromOffset(8, 62),
        Size = UDim2.new(1, -16, 0, 42),
        ZIndex = 45,
})
crn(NavBar, 12)
strk(NavBar, B.line, 1, 0.25)
pad(NavBar, 5, 4, 5, 4)

local NavButtons = {}
local function createNavButton(slot, pageName, glyph, caption)
        local b = mk(NavBar, "TextButton", {
                Name = "NAV_" .. pageName,
                BackgroundColor3 = Color3.new(1, 1, 1),
                BackgroundTransparency = 1,
                Position = UDim2.new((slot - 1) / 6, 2, 0, 0),
                Size = UDim2.new(1 / 6, -4, 1, 0),
                Text = "",
                AutoButtonColor = false,
                ZIndex = 51,
        })
        crn(b, 9)
        local pair = mk(b, "Frame", {
                Name = "Pair",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.5, 0, 0.5, 0),
                Size = UDim2.fromOffset(140, 18),
        })
        label(pair, {
                Name = "Icon",
                Text = glyph,
                TextSize = 12,
                TextColor3 = B.dim,
                Position = UDim2.fromOffset(0, 2),
                Size = UDim2.fromOffset(16, 14),
                TextXAlignment = Enum.TextXAlignment.Center,
                TextYAlignment = Enum.TextYAlignment.Center,
        })
        label(pair, {
                Name = "Cap",
                Text = caption,
                Font = Enum.Font.GothamBold,
                TextSize = 9,
                TextColor3 = B.dim,
                Position = UDim2.fromOffset(20, 3),
                Size = UDim2.new(1, -20, 0, 12),
                TextXAlignment = Enum.TextXAlignment.Left,
        })
        b.MouseButton1Click:Connect(function() showPage(pageName) end)
        NavButtons[#NavButtons + 1] = b
        return b
end

function styleNav()
        for _, b in ipairs(NavButtons) do
                local active = (b.Name == "NAV_" .. (currentPage or ""))
                b.BackgroundColor3 = active and T.AF or Color3.new(1, 1, 1)
                b.BackgroundTransparency = active and 0.8 or 1
                local ic = b:FindFirstChild("Icon", true)
                local cap = b:FindFirstChild("Cap", true)
                if ic then ic.TextColor3 = active and T.A2 or B.dim end
                if cap then cap.TextColor3 = active and B.text or B.dim end
        end
end

createNavButton(1, "dashboard", "⌂", "HOME")
createNavButton(2, "vehicles", "▣", "VEHICLES")
createNavButton(3, "deals", "◆", "DEALS")
createNavButton(4, "garage", "▤", "GARAGE")
createNavButton(5, "esp", "◈", "ESP")
createNavButton(6, "settings", "⚙", "SETTINGS")

-- content host (between tab bar and the window bottom edge)
local ContentHost = mk(DesignRoot, "Frame", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(0, 110),
        Size = UDim2.new(1, 0, 1, -110),
        ZIndex = 10,
})

-- toast area (overlays the top of the content host)
local ToastArea = mk(DesignRoot, "Frame", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(0, 114),
        Size = UDim2.new(1, 0, 0, 130),
        ZIndex = 70,
})
mk(ToastArea, "UIListLayout", {
        Padding = UDim.new(0, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
})
pad(ToastArea, 12, 0, 12, 0)

-- modal shell (centered dialog, scrollable body)
local ModalBackdrop = mk(DesignRoot, "TextButton", {
        Name = "ModalBackdrop",
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 0.6,
        Size = UDim2.new(1, 0, 1, 0),
        Visible = false,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 80,
})
local ModalSheet = mk(ModalBackdrop, "Frame", {
        BackgroundColor3 = B.card,
        Active = true,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0.84, -8, 0.72, 0),
        ZIndex = 81,
})
crn(ModalSheet, 18)
strk(ModalSheet, Color3.fromRGB(41, 65, 91), 1, 0.15)
grad(ModalSheet, B.card, B.card2, 90)

local ModalHead = mk(ModalSheet, "Frame", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(16, 10),
        Size = UDim2.new(1, -32, 0, 26),
})
local ModalTitle = label(ModalHead, {
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        Position = UDim2.fromOffset(0, 6),
        Size = UDim2.new(1, -40, 0, 16),
        TextTruncate = Enum.TextTruncate.AtEnd,
})
local ModalClose = mk(ModalHead, "TextButton", {
        BackgroundColor3 = B.card2,
        BackgroundTransparency = 0.2,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 0, 0, 0),
        Size = UDim2.fromOffset(26, 26),
        Text = "✕",
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextColor3 = B.muted,
        AutoButtonColor = false,
})
crn(ModalClose, 8)
addHover(ModalClose)
ModalClose.MouseButton1Click:Connect(function() closeModal() end)
ModalBackdrop.MouseButton1Click:Connect(function() closeModal() end)

local ModalViewport = mk(ModalSheet, "Frame", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(0, 44),
        Size = UDim2.new(1, 0, 1, -52),
        ClipsDescendants = true,
})
local ModalBody = mk(ModalViewport, "Frame", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(16, 4),
        Size = UDim2.new(1, -32, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
})
mk(ModalBody, "UIListLayout", {
        Padding = UDim.new(0, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
})
local ModalScrollState = makeScroll("modal", ModalViewport, ModalBody, function()
        return ModalBackdrop.Visible
end)

--═════════════════════════════════════════════════════════════════════════
-- 9 · PAGE SHELLS (6 scrollable pages)
--═════════════════════════════════════════════════════════════════════════
local Pages = {}
local function createPage(name)
        local frame = mk(ContentHost, "Frame", {
                Name = "Page_" .. name,
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 1, 0),
                Visible = false,
        })
        local viewport = mk(frame, "Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 1, 0),
                ClipsDescendants = true,
        })
        local canvas = mk(viewport, "Frame", {
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(12, 4),
                Size = UDim2.new(1, -24, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
        })
        mk(canvas, "UIListLayout", {
                Padding = UDim.new(0, 8),
                SortOrder = Enum.SortOrder.LayoutOrder,
        })
        local st = makeScroll(name, viewport, canvas, function()
                return frame.Visible
        end)
        Pages[name] = { frame = frame, viewport = viewport, canvas = canvas, scroll = st }
        return Pages[name]
end

for _, name in ipairs({ "dashboard", "vehicles", "deals", "garage", "esp", "settings" }) do
        createPage(name)
end

--═════════════════════════════════════════════════════════════════════════
-- open / close animations
--═════════════════════════════════════════════════════════════════════════
function setPhone(open)
        if open == padOpen then return end
        padOpen = open
        -- reopen returns to center; close slides out to the right edge
        local pos = open and UDim2.new(0.5, 0, 0.5, 0) or UDim2.new(1.5, 0, 0.5, 0)
        TweenService:Create(Pad,
                TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
                { Position = pos }):Play()
        if open then
                if not currentPage then showPage("dashboard") end
        elseif ModalBackdrop.Visible then
                closeModal()
        end
end

function togglePhone()
        setPhone(not padOpen)
end

function updateClock()
        pcall(function() ClockLabel.Text = nowHM() end)
end

--═════════════════════════════════════════════════════════════════════════
-- 10 · SHARED UI COMPONENTS
--═════════════════════════════════════════════════════════════════════════

-- returns true when the list has NOT just been scrolled (safe to treat as a tap)
local function tapOk()
        return (clock() - ScrollTouched) > 0.25
end

-- config access that understands "tiers.3" and "fields.price" style keys
local function cfgGet(key)
        local head = string.sub(key, 1, 6)
        if head == "tiers." then
                return Config.tiers[tonumber(string.sub(key, 7))]
        end
        if string.sub(key, 1, 7) == "fields." then
                return Config.fields[string.sub(key, 8)]
        end
        return Config[key]
end

local function cfgSet(key, v)
        if string.sub(key, 1, 6) == "tiers." then
                Config.tiers[tonumber(string.sub(key, 7))] = v
                return
        end
        if string.sub(key, 1, 7) == "fields." then
                Config.fields[string.sub(key, 8)] = v
                return
        end
        Config[key] = v
end

-- glass card
local function glassCard(parent, height, order)
        local f = mk(parent, "Frame", {
                BackgroundColor3 = B.card,
                BackgroundTransparency = 0.15,
                Size = UDim2.new(1, 0, 0, height),
                LayoutOrder = order or 0,
        })
        grad(f, B.card, B.card2, 90)
        crn(f, 12)
        strk(f, B.line, 1, 0.15)
        pad(f, 8, 8, 8, 8)
        mk(f, "UIListLayout", {
                Padding = UDim.new(0, 4),
                SortOrder = Enum.SortOrder.LayoutOrder,
        })
        return f
end

-- section header
local function sectionHead(parent, text, small, order)
        local f = mk(parent, "Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 18),
                LayoutOrder = order or 0,
        })
        label(f, {
                Text = string.upper(text),
                Font = Enum.Font.GothamBold,
                TextSize = 9,
                TextColor3 = B.text,
                Position = UDim2.fromOffset(0, 3),
                Size = UDim2.new(1, -110, 0, 12),
        })
        if small then
                label(f, {
                        Text = string.upper(small),
                        TextSize = 8,
                        TextColor3 = B.dim,
                        Position = UDim2.new(1, 0, 0, 4),
                        AnchorPoint = Vector2.new(1, 0),
                        Size = UDim2.fromOffset(105, 10),
                        TextXAlignment = Enum.TextXAlignment.Right,
                })
        end
        return f
end

-- stat card + N-per-row grid (4 across on the wide hub canvas)
local function statCard(row, spec, slot, cols)
        if not spec then return end
        cols = cols or 4
        local f = mk(row, "Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1 / cols, -4, 1, 0),
                Position = UDim2.new((slot - 1) / cols, 0, 0, 0),
        })
        local card = mk(f, "Frame", {
                BackgroundColor3 = B.card,
                BackgroundTransparency = 0.2,
                Size = UDim2.new(1, 0, 1, 0),
        })
        grad(card, B.card, B.card2, 90)
        crn(card, 12)
        strk(card, B.line, 1, 0.15)
        pad(card, 8, 6, 8, 6)
        label(card, {
                Text = spec[1],
                TextSize = 8,
                TextColor3 = B.muted,
                Position = UDim2.fromOffset(0, 2),
                Size = UDim2.new(1, -12, 0, 10),
        })
        local dot = mk(card, "Frame", {
                BackgroundColor3 = T.A,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, -4, 0, 4),
                Size = UDim2.fromOffset(6, 6),
        })
        crn(dot, 3)
        label(card, {
                Text = spec[2],
                Font = Enum.Font.GothamBold,
                TextSize = 14,
                Position = UDim2.fromOffset(0, 16),
                Size = UDim2.new(1, 0, 0, 16),
                TextTruncate = Enum.TextTruncate.AtEnd,
        })
        label(card, {
                Text = spec[3],
                TextSize = 8,
                TextColor3 = B.dim,
                Position = UDim2.fromOffset(0, 38),
                Size = UDim2.new(1, 0, 0, 10),
                TextTruncate = Enum.TextTruncate.AtEnd,
        })
        return card
end

local function statGrid(parent, specs, order, cols)
        cols = cols or 4
        local rows = math.ceil(#specs / cols)
        local base = order or 0
        for r = 1, rows do
                local row = mk(parent, "Frame", {
                        BackgroundTransparency = 1,
                        Size = UDim2.new(1, 0, 0, 64),
                        LayoutOrder = base + r,
                })
                for c = 1, cols do
                        statCard(row, specs[(r - 1) * cols + c], c, cols)
                end
        end
end

-- toggle row (pill toggle bound to config)
local function toggleRow(parent, key, title, desc, order, onChange)
        local h = desc and 38 or 30
        local row = mk(parent, "TextButton", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, h),
                LayoutOrder = order or 0,
                Text = "",
                AutoButtonColor = false,
        })
        label(row, {
                Text = title,
                Font = Enum.Font.GothamMedium or Enum.Font.Gotham,
                TextSize = 10,
                Position = UDim2.fromOffset(0, desc and 3 or 9),
                Size = UDim2.new(1, -44, 0, 12),
        })
        if desc then
                label(row, {
                        Text = desc,
                        TextSize = 8,
                        TextColor3 = B.dim,
                        Position = UDim2.fromOffset(0, 17),
                        Size = UDim2.new(1, -44, 0, 10),
                        TextTruncate = Enum.TextTruncate.AtEnd,
                })
        end
        local tg = mk(row, "Frame", {
                BackgroundColor3 = Color3.fromRGB(52, 65, 82),
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, 0, 0, desc and 11 or 7),
                Size = UDim2.fromOffset(30, 16),
        })
        crn(tg, 8)
        local knob = mk(tg, "Frame", {
                BackgroundColor3 = Color3.new(1, 1, 1),
                Position = UDim2.fromOffset(2, 2),
                Size = UDim2.fromOffset(12, 12),
        })
        crn(knob, 6)
        local function setVisual(on)
                tg.BackgroundColor3 = on and T.A or Color3.fromRGB(52, 65, 82)
                TweenService:Create(knob,
                        TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
                        { Position = on and UDim2.fromOffset(16, 2) or UDim2.fromOffset(2, 2) }):Play()
        end
        setVisual(cfgGet(key) and true or false)
        row.MouseButton1Click:Connect(function()
                if not tapOk() then return end
                cfgSet(key, not cfgGet(key))
                setVisual(cfgGet(key) and true or false)
                if onChange then pcall(onChange, cfgGet(key)) end
        end)
        addHover(row, 0.02)
        return row
end

-- slider row (custom track + fill + thumb + drag handler)
local ActiveSlider = nil

local function sliderRow(parent, key, title, minv, maxv, stepv, suffix, order, onChange)
        local row = mk(parent, "Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 42),
                LayoutOrder = order or 0,
        })
        label(row, {
                Text = title,
                TextSize = 9,
                TextColor3 = B.muted,
                Position = UDim2.fromOffset(0, 2),
                Size = UDim2.new(1, -70, 0, 11),
        })
        local valLbl = label(row, {
                Text = "",
                Font = Enum.Font.GothamBold,
                TextSize = 10,
                TextColor3 = T.A2,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, 0, 0, 0),
                Size = UDim2.fromOffset(66, 11),
                TextXAlignment = Enum.TextXAlignment.Right,
        })
        local track = mk(row, "Frame", {
                BackgroundColor3 = Color3.fromRGB(38, 50, 66),
                Position = UDim2.fromOffset(0, 26),
                Size = UDim2.new(1, 0, 0, 4),
        })
        crn(track, 2)
        local fill = mk(track, "Frame", {
                BackgroundColor3 = T.A,
                Size = UDim2.new(0.5, 0, 1, 0),
        })
        crn(fill, 2)
        local thumb = mk(row, "Frame", {
                BackgroundColor3 = T.A2,
                Position = UDim2.new(0.5, -5, 0, 23),
                Size = UDim2.fromOffset(10, 10),
        })
        crn(thumb, 5)
        local hit = mk(row, "TextButton", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 42),
                Text = "",
                AutoButtonColor = false,
                ZIndex = 5,
        })

        local function fmtVal(v)
                if stepv < 1 then
                        return string.format("%.1f", v) .. (suffix or "")
                end
                return tostring(math.floor(v + 0.5)) .. (suffix or "")
        end

        local function apply(v, fire)
                v = math.clamp(v, minv, maxv)
                local stepped = math.floor((v - minv) / stepv + 0.5) * stepv + minv
                v = math.clamp(stepped, minv, maxv)
                cfgSet(key, v)
                local frac = (maxv == minv) and 0 or (v - minv) / (maxv - minv)
                frac = math.clamp(frac, 0, 1)
                valLbl.Text = fmtVal(v)
                fill.Size = UDim2.new(frac, 0, 1, 0)
                thumb.Position = UDim2.new(frac, -5, 0, 23)
                if fire and onChange then pcall(onChange, v) end
        end
        apply(cfgGet(key), false)

        local function fromX(x)
                local frac = (x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X)
                frac = math.clamp(frac, 0, 1)
                apply(minv + frac * (maxv - minv), true)
        end

        hit.InputBegan:Connect(function(io)
                if io.UserInputType == Enum.UserInputType.MouseButton1
                or io.UserInputType == Enum.UserInputType.Touch then
                        InputLock = true
                        for _, st in ipairs(ScrollStates) do
                                st.dragging = false
                        end
                        ActiveSlider = fromX
                        fromX(io.Position.X)
                end
        end)
        return row
end

-- global slider drag handling
bind(UserInputService.InputChanged, function(io)
        if ActiveSlider then
                local t = io.UserInputType
                if t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch then
                        pcall(ActiveSlider, io.Position.X)
                end
        end
end)
bind(UserInputService.InputEnded, function(io)
        if ActiveSlider then
                local t = io.UserInputType
                if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
                        ActiveSlider = nil
                        InputLock = false
                end
        end
end)

-- dropdown row (cycle button)
local function dropdownRow(parent, key, title, opts, order, onChange)
        local row = mk(parent, "TextButton", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 30),
                LayoutOrder = order or 0,
                Text = "",
                AutoButtonColor = false,
        })
        label(row, {
                Text = title,
                TextSize = 10,
                Position = UDim2.fromOffset(0, 9),
                Size = UDim2.new(1, -110, 0, 12),
        })
        local box = mk(row, "Frame", {
                BackgroundColor3 = B.card2,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, 0, 0, 5),
                Size = UDim2.fromOffset(104, 20),
        })
        crn(box, 6)
        strk(box, B.line, 1, 0.25)
        local cur = label(box, {
                Text = tostring(cfgGet(key)),
                Font = Enum.Font.GothamBold,
                TextSize = 9,
                TextColor3 = T.A2,
                Position = UDim2.fromOffset(8, 4),
                Size = UDim2.new(1, -32, 0, 12),
                TextTruncate = Enum.TextTruncate.AtEnd,
        })
        label(box, {
                Text = "◂▸",
                TextSize = 8,
                TextColor3 = B.dim,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, -6, 0, 6),
                Size = UDim2.fromOffset(20, 10),
                TextXAlignment = Enum.TextXAlignment.Right,
        })
        row.MouseButton1Click:Connect(function()
                if not tapOk() then return end
                local idx = 1
                for i, o in ipairs(opts) do
                        if o == cfgGet(key) then idx = i end
                end
                idx = idx % #opts + 1
                cfgSet(key, opts[idx])
                cur.Text = tostring(opts[idx])
                if onChange then pcall(onChange, opts[idx]) end
        end)
        addHover(row, 0.02)
        return row
end

-- status → color
local function statusColor(status)
        if status == "YARD" or status == "PARKED" or status == "AVAILABLE" then
                return B.green
        elseif status == "MOVING" or status == "SETTLING" then
                return B.amber
        elseif status == "OCCUPIED" then
                return B.red
        end
        return B.dim
end

-- vehicle card (catalog artwork + name + meta + status pill, tap → modal)
local function vehicleCard(parent, e, order, onTap)
        local card = mk(parent, "TextButton", {
                BackgroundColor3 = B.card,
                BackgroundTransparency = 0.2,
                Size = UDim2.new(1, 0, 0, 58),
                LayoutOrder = order or 0,
                Text = "",
                AutoButtonColor = false,
        })
        grad(card, B.card, B.card2, 90)
        crn(card, 12)
        strk(card, B.line, 1, 0.2)

        -- artwork slot: the vehicle's real catalog image asset
        local art = mk(card, "Frame", {
                BackgroundColor3 = e.color:Lerp(B.card2, 0.78),
                Position = UDim2.fromOffset(8, 9),
                Size = UDim2.fromOffset(78, 40),
        })
        crn(art, 8)
        local url = imgURL(Config.vehicleImages and e.image or nil)
        if url then
                mk(art, "ImageLabel", {
                        BackgroundTransparency = 1,
                        Size = UDim2.new(1, 0, 1, 0),
                        Image = url,
                        ScaleType = Enum.ScaleType.Fit,
                        ImageTransparency = 0.05,
                })
        else
                label(art, {
                        Text = "T" .. e.tier,
                        Font = Enum.Font.GothamBlack,
                        TextSize = 15,
                        TextColor3 = e.color,
                        Size = UDim2.new(1, 0, 1, 0),
                        TextXAlignment = Enum.TextXAlignment.Center,
                        TextYAlignment = Enum.TextYAlignment.Center,
                })
        end
        -- tier badge overlapping the artwork corner
        local tBadge = mk(card, "Frame", {
                BackgroundColor3 = Color3.new(0, 0, 0),
                BackgroundTransparency = 0.35,
                Position = UDim2.fromOffset(8, 37),
                Size = UDim2.fromOffset(22, 12),
                ZIndex = 3,
        })
        crn(tBadge, 4)
        label(tBadge, {
                Text = "TIER " .. e.tier,
                Font = Enum.Font.GothamBold,
                TextSize = 7,
                TextColor3 = e.color,
                Size = UDim2.new(1, 0, 1, 0),
                TextXAlignment = Enum.TextXAlignment.Center,
                TextYAlignment = Enum.TextYAlignment.Center,
        })
        label(card, {
                Text = e.name,
                Font = Enum.Font.GothamBold,
                TextSize = 11,
                Position = UDim2.fromOffset(96, 7),
                Size = UDim2.new(1, -96 - 64, 0, 13),
                TextTruncate = Enum.TextTruncate.AtEnd,
        })
        local meta = fmtDist(e.dist) .. "  ·  " .. fmtPrice(e.price)
        if e.engine then meta = meta .. "  ·  " .. e.engine end
        label(card, {
                Text = meta,
                TextSize = 8,
                TextColor3 = B.dim,
                Position = UDim2.fromOffset(96, 23),
                Size = UDim2.new(1, -96 - 64, 0, 10),
                TextTruncate = Enum.TextTruncate.AtEnd,
        })
        local sc = statusColor(e.status)
        local pill = mk(card, "Frame", {
                BackgroundColor3 = sc:Lerp(B.card2, 0.82),
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, -8, 0, 10),
                Size = UDim2.fromOffset(52, 14),
        })
        crn(pill, 4)
        label(pill, {
                Text = e.status,
                Font = Enum.Font.GothamBold,
                TextSize = 8,
                TextColor3 = sc,
                Size = UDim2.new(1, 0, 1, 0),
                TextXAlignment = Enum.TextXAlignment.Center,
                TextYAlignment = Enum.TextYAlignment.Center,
        })
        if e.owned then
                label(card, {
                        Text = "OWNED",
                        Font = Enum.Font.GothamBold,
                        TextSize = 7,
                        TextColor3 = B.green,
                        AnchorPoint = Vector2.new(1, 0),
                        Position = UDim2.new(1, -8, 0, 28),
                        Size = UDim2.fromOffset(52, 9),
                        TextXAlignment = Enum.TextXAlignment.Right,
                })
        end
        card.MouseButton1Click:Connect(function()
                if onTap and tapOk() then pcall(onTap, e) end
        end)
        addHover(card, 0.03)
        return card
end

-- compact grid card (3 per row on the wide hub canvas, artwork on top)
local function vehicleGridCard(cell, e, onTap)
        local card = mk(cell, "TextButton", {
                BackgroundColor3 = B.card,
                BackgroundTransparency = 0.2,
                Size = UDim2.new(1, 0, 1, 0),
                Text = "",
                AutoButtonColor = false,
        })
        grad(card, B.card, B.card2, 90)
        crn(card, 12)
        strk(card, B.line, 1, 0.2)

        local art = mk(card, "Frame", {
                BackgroundColor3 = e.color:Lerp(B.card2, 0.82),
                Position = UDim2.fromOffset(6, 6),
                Size = UDim2.new(1, -12, 0, 62),
        })
        crn(art, 9)
        local url = imgURL(Config.vehicleImages and e.image or nil)
        if url then
                mk(art, "ImageLabel", {
                        BackgroundTransparency = 1,
                        Size = UDim2.new(1, 0, 1, 0),
                        Image = url,
                        ScaleType = Enum.ScaleType.Fit,
                        ImageTransparency = 0.05,
                })
        else
                label(art, {
                        Text = "T" .. e.tier,
                        Font = Enum.Font.GothamBlack,
                        TextSize = 20,
                        TextColor3 = e.color,
                        Size = UDim2.new(1, 0, 1, 0),
                        TextXAlignment = Enum.TextXAlignment.Center,
                        TextYAlignment = Enum.TextYAlignment.Center,
                })
        end
        -- live status dot on the artwork corner
        local sc = statusColor(e.status)
        local dot = mk(art, "Frame", {
                BackgroundColor3 = sc,
                AnchorPoint = Vector2.new(1, 1),
                Position = UDim2.new(1, -6, 1, -6),
                Size = UDim2.fromOffset(7, 7),
                ZIndex = 3,
        })
        crn(dot, 4)
        label(card, {
                Text = e.name,
                Font = Enum.Font.GothamBold,
                TextSize = 10,
                Position = UDim2.fromOffset(6, 72),
                Size = UDim2.new(1, -12, 0, 12),
                TextTruncate = Enum.TextTruncate.AtEnd,
        })
        label(card, {
                Text = fmtPrice(e.price) .. "  ·  TIER " .. e.tier,
                Font = Enum.Font.GothamBold,
                TextSize = 8,
                TextColor3 = T.A2,
                Position = UDim2.fromOffset(6, 86),
                Size = UDim2.new(1, -12, 0, 10),
                TextTruncate = Enum.TextTruncate.AtEnd,
        })
        label(card, {
                Text = fmtDist(e.dist) .. (e.owned and "  ·  OWNED" or ""),
                TextSize = 8,
                TextColor3 = B.dim,
                Position = UDim2.fromOffset(6, 98),
                Size = UDim2.new(1, -12, 0, 10),
                TextTruncate = Enum.TextTruncate.AtEnd,
        })
        card.MouseButton1Click:Connect(function()
                if onTap and tapOk() then pcall(onTap, e) end
        end)
        addHover(card, 0.03)
        return card
end

-- lay a list out as fixed-height rows of N cells (fills the wide canvas)
local function gridRows(parent, list, cols, rowH, order0, buildCell)
        local i = 0
        while i < #list do
                local row = mk(parent, "Frame", {
                        BackgroundTransparency = 1,
                        Size = UDim2.new(1, 0, 0, rowH),
                        LayoutOrder = order0 + math.floor(i / cols) + 1,
                })
                for c = 1, cols do
                        i = i + 1
                        local e = list[i]
                        if e then
                                local cell = mk(row, "Frame", {
                                        BackgroundTransparency = 1,
                                        Position = UDim2.new((c - 1) / cols, (c == 1) and 0 or 5, 0, 0),
                                        Size = UDim2.new(1 / cols, -5, 1, 0),
                                })
                                buildCell(cell, e)
                        end
                end
        end
end

-- hero banner
local function heroCard(parent, order, eyebrow, title, subtitle)
        local h = mk(parent, "Frame", {
                BackgroundColor3 = B.card,
                BackgroundTransparency = 0.08,
                Size = UDim2.new(1, 0, 0, 116),
                LayoutOrder = order or 0,
        })
        grad(h, T.AD:Lerp(B.card2, 0.45), B.card2, 115)
        crn(h, 16)
        strk(h, T.AS, 1, 0.1)
        pad(h, 14, 12, 14, 12)
        label(h, {
                Text = eyebrow or "VEHICLE PULSE",
                Font = Enum.Font.GothamBold,
                TextSize = 8,
                TextColor3 = T.A2,
                Position = UDim2.fromOffset(0, 2),
                Size = UDim2.new(1, 0, 0, 10),
        })
        label(h, {
                Text = title or "Live scan",
                Font = Enum.Font.GothamBlack,
                TextSize = 21,
                Position = UDim2.fromOffset(0, 14),
                Size = UDim2.new(1, 0, 0, 26),
        })
        label(h, {
                Text = subtitle or "Workspace vehicle tracking, deal intel and garage analytics.",
                TextSize = 9,
                TextColor3 = B.muted,
                Position = UDim2.fromOffset(0, 46),
                Size = UDim2.new(1, -20, 0, 22),
                TextWrapped = true,
        })
        local livePill = mk(h, "Frame", {
                BackgroundColor3 = B.green:Lerp(B.card2, 0.8),
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.new(0, 0, 1, -2),
                Size = UDim2.fromOffset(110, 16),
        })
        crn(livePill, 8)
        local pulse = mk(livePill, "Frame", {
                BackgroundColor3 = B.green,
                Position = UDim2.fromOffset(8, 5),
                Size = UDim2.fromOffset(6, 6),
        })
        crn(pulse, 3)
        label(livePill, {
                Text = "LIVE · " .. "0" .. " TRACKED",
                Font = Enum.Font.GothamBold,
                TextSize = 8,
                TextColor3 = B.green,
                Position = UDim2.fromOffset(18, 3),
                Size = UDim2.new(1, -18, 0, 10),
        })
        return h, livePill:FindFirstChildOfClass("TextLabel") or nil
end

-- live pill helper (returns a settext closure for the hero)
local function heroPillText(h)
        local lbl = nil
        for _, ch in ipairs(h:GetChildren()) do
                if ch:IsA("Frame") then
                        local tl = ch:FindFirstChildOfClass("TextLabel")
                        if tl then lbl = tl end
                end
        end
        return lbl
end

-- capability row
local function capabilityRow(parent, nameText, stateText, order)
        local f = mk(parent, "Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 20),
                LayoutOrder = order or 0,
        })
        label(f, {
                Text = nameText,
                TextSize = 9,
                Position = UDim2.fromOffset(0, 3),
                Size = UDim2.new(1, -80, 0, 11),
        })
        local col
        if stateText == "LIVE" then
                col = B.green
        elseif stateText == "PARTIAL" then
                col = B.amber
        else
                col = B.red
        end
        label(f, {
                Text = stateText,
                Font = Enum.Font.GothamBold,
                TextSize = 8,
                TextColor3 = col,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, 0, 0, 3),
                Size = UDim2.fromOffset(90, 11),
                TextXAlignment = Enum.TextXAlignment.Right,
        })
        return f
end

-- mini row (label left, value right)
local function miniRow(parent, labelText, valueText, order)
        local f = mk(parent, "Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 18),
                LayoutOrder = order or 0,
        })
        label(f, {
                Text = labelText,
                TextSize = 9,
                TextColor3 = B.dim,
                Position = UDim2.fromOffset(0, 3),
                Size = UDim2.new(1, -150, 0, 11),
        })
        label(f, {
                Text = valueText,
                Font = Enum.Font.GothamBold,
                TextSize = 9,
                TextColor3 = B.text,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, 0, 0, 3),
                Size = UDim2.fromOffset(160, 11),
                TextXAlignment = Enum.TextXAlignment.Right,
                TextTruncate = Enum.TextTruncate.AtEnd,
        })
        return f
end

-- empty state
local function emptyState(parent, msg, order)
        local f = mk(parent, "Frame", {
                BackgroundColor3 = B.card2,
                BackgroundTransparency = 0.35,
                Size = UDim2.new(1, 0, 0, 52),
                LayoutOrder = order or 0,
        })
        crn(f, 10)
        strk(f, B.line, 1, 0.3)
        label(f, {
                Text = msg,
                TextSize = 9,
                TextColor3 = B.dim,
                Position = UDim2.fromOffset(6, 4),
                Size = UDim2.new(1, -12, 1, -8),
                TextWrapped = true,
                TextYAlignment = Enum.TextYAlignment.Top,
        })
        return f
end

-- text button
local function textButton(parent, txt, order, cb, kind)
        local b = mk(parent, "TextButton", {
                BackgroundColor3 = (kind ~= "ghost") and ((kind == "primary") and T.A or B.card) or Color3.new(1, 1, 1),
                BackgroundTransparency = (kind == "ghost") and 1 or 0.12,
                Size = UDim2.new(1, 0, 0, 26),
                LayoutOrder = order or 0,
                Text = txt,
                Font = Enum.Font.GothamBold,
                TextSize = 9,
                TextColor3 = (kind == "primary") and Color3.fromRGB(6, 10, 16) or B.text,
                AutoButtonColor = false,
        })
        if kind == "primary" then
                grad(b, T.A2, T.A, 90)
        end
        crn(b, 8)
        if kind ~= "primary" then
                strk(b, B.line, 1, 0.2)
        end
        b.MouseButton1Click:Connect(function()
                if cb and tapOk() then pcall(cb) end
        end)
        addHover(b, 0.04)
        return b
end

-- tier bar chart (vertical bars, height = count)
local function barChart(parent, counts, order)
        local f = mk(parent, "Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 64),
                LayoutOrder = order or 0,
        })
        local max = 1
        for i = 1, 5 do
                if counts[i] and counts[i] > max then max = counts[i] end
        end
        for i = 1, 5 do
                local c = counts[i] or 0
                local hBar = math.max(3, math.floor(38 * c / max + 0.5))
                local col = mk(f, "Frame", {
                        BackgroundTransparency = 1,
                        Position = UDim2.new((i - 1) * 0.2, 0, 0, 0),
                        Size = UDim2.new(0.2, 0, 1, 0),
                })
                local bar = mk(col, "Frame", {
                        BackgroundColor3 = T.A,
                        AnchorPoint = Vector2.new(0.5, 1),
                        Position = UDim2.new(0.5, 0, 1, -14),
                        Size = UDim2.fromOffset(20, hBar),
                })
                grad(bar, T.A2, T.A, 180)
                crn(bar, 4)
                label(col, {
                        Text = tostring(c),
                        Font = Enum.Font.GothamBold,
                        TextSize = 8,
                        TextColor3 = B.muted,
                        AnchorPoint = Vector2.new(0.5, 1),
                        Position = UDim2.new(0.5, 0, 1, -16 - hBar),
                        Size = UDim2.fromOffset(30, 9),
                        TextXAlignment = Enum.TextXAlignment.Center,
                })
                label(col, {
                        Text = "T" .. i,
                        TextSize = 8,
                        TextColor3 = B.dim,
                        AnchorPoint = Vector2.new(0.5, 0),
                        Position = UDim2.new(0.5, 0, 1, -12),
                        Size = UDim2.fromOffset(30, 9),
                        TextXAlignment = Enum.TextXAlignment.Center,
                })
        end
        return f
end

-- live label preview card
local EspPreviewLabel = nil
local function previewCard(parent, order, title)
        local f = mk(parent, "Frame", {
                BackgroundColor3 = B.card2,
                BackgroundTransparency = 0.25,
                Size = UDim2.new(1, 0, 0, 64),
                LayoutOrder = order or 0,
        })
        crn(f, 10)
        strk(f, T.AS, 1, 0.25)
        pad(f, 8, 8, 8, 8)
        label(f, {
                Text = title or "LIVE LABEL PREVIEW",
                TextSize = 8,
                TextColor3 = B.muted,
                Position = UDim2.fromOffset(0, 0),
                Size = UDim2.new(1, 0, 0, 10),
        })
        local lb = label(f, {
                Text = "",
                Font = Enum.Font.GothamBold,
                TextSize = 9,
                TextColor3 = T.A2,
                Position = UDim2.fromOffset(0, 12),
                Size = UDim2.new(1, 0, 0, 36),
                TextWrapped = true,
                TextYAlignment = Enum.TextYAlignment.Top,
        })
        EspPreviewLabel = lb
        lb.Text = buildPreviewText()
        return f
end

function updatePreview()
        if EspPreviewLabel and EspPreviewLabel.Parent then
                EspPreviewLabel.Text = buildPreviewText()
        end
end

-- search input (debounced)
local function searchInput(parent, order, placeholder, initial, onEdit)
        local tb = mk(parent, "TextBox", {
                BackgroundColor3 = B.card2,
                BackgroundTransparency = 0.15,
                Size = UDim2.new(1, 0, 0, 30),
                LayoutOrder = order or 0,
                PlaceholderText = placeholder or "Search…",
                Text = initial or "",
                Font = Enum.Font.Gotham,
                TextSize = 10,
                TextColor3 = B.text,
                PlaceholderColor3 = B.dim,
                ClearTextOnFocus = false,
        })
        crn(tb, 10)
        strk(tb, B.line, 1, 0.25)
        pad(tb, 10, 0, 10, 0)
        local token = 0
        tb:GetPropertyChangedSignal("Text"):Connect(function()
                token = token + 1
                local mytok = token
                task.delay(0.25, function()
                        if mytok == token and Alive then
                                pcall(onEdit, tb.Text)
                        end
                end)
        end)
        return tb
end

--═════════════════════════════════════════════════════════════════════════
-- 11 · VEHICLE SCANNER
--═════════════════════════════════════════════════════════════════════════
-- Live state
local Vehicles = {}      -- sorted array of entries (nearest first)
local Tracked   = {}      -- model → entry
local SeenModels = {}
local GarageList = {}
local GarageDetected = false
local Notifications = {}
local Stats = {
        balance = nil, balanceSrc = nil, netWorth = nil,
        xp = nil, xpSrc = nil, playtime = nil, playtimeIsSession = false, rank = nil,
        raceWins = nil, dragWins = nil,
        tracked = 0, yardCount = 0, junkValue = 0, cheapest = nil, avgPrice = 0,
        garageValue = 0, closest = nil, tierCounts = { 0, 0, 0, 0, 0 },
}

-- CollectionService intel from the game dump
local VEHICLE_TAGS = { "Vehicle", "Car", "JunkCar", "JunkVehicle", "SpawnedVehicle" }
local ZONE_TAGS    = { "Junkyard", "JunkYard", "Scrapyard", "CarLot", "Junk" }
local PROMPT_TAGS  = { "GaragePC", "TradingHub", "ExitGarage", "OPEN_UI" }
local JUNKYARD_KEYS = { "yard", "junkyard", "spawn", "lot", "dealer", "stock", "inventory", "forsale", "auction" }

local ZoneSet = {}
local PromptZoneSet = {}

local function isPlayerCharacter(model)
        if model == LP.Character then return true end
        return Players:GetPlayerFromCharacter(model) ~= nil
end

local function hasAnyTag(inst, tags)
        for _, t in ipairs(tags) do
                if CollectionService:HasTag(inst, t) then return true end
        end
        return false
end

local function buildZones()
        ZoneSet = {}
        PromptZoneSet = {}
        pcall(function()
                for _, tag in ipairs(ZONE_TAGS) do
                        for _, inst in ipairs(CollectionService:GetTagged(tag)) do
                                ZoneSet[inst] = true
                                local p = inst.Parent
                                while p and p ~= Workspace do
                                        ZoneSet[p] = true
                                        p = p.Parent
                                end
                        end
                end
        end)
        pcall(function()
                for _, tag in ipairs(PROMPT_TAGS) do
                        for _, prompt in ipairs(CollectionService:GetTagged(tag)) do
                                local p = prompt.Parent
                                local steps = 0
                                while p and p ~= Workspace and steps < 5 do
                                        PromptZoneSet[p] = true
                                        p = p.Parent
                                        steps = steps + 1
                                end
                        end
                end
        end)
end

-- detection cascade (tags → seat → prompt text → name → catalog fuzzy)
local function isVehicleModel(model)
        -- primary: CollectionService tags
        if hasAnyTag(model, VEHICLE_TAGS) then return true end
        -- secondary: VehicleSeat / DriveSeat in direct children
        for _, ch in ipairs(model:GetChildren()) do
                if ch:IsA("VehicleSeat") or ch.Name == "DriveSeat" then return true end
                if ch:IsA("ProximityPrompt") then
                        local at = string.lower(ch.ActionText or "")
                        if at:find("drive", 1, true) or at:find("buy", 1, true) or at:find("enter", 1, true) then
                                return true
                        end
                end
        end
        -- tertiary: deep seat search
        if model:FindFirstChildWhichIsA("VehicleSeat", true) then return true end
        -- quaternary: name matching
        local n = string.lower(model.Name or "")
        if n:find("car", 1, true) or n:find("vehicle", 1, true) or n:find("truck", 1, true) then
                return true
        end
        local nn = norm(model.Name)
        if NameToSlug[nn] then return true end
        for slug, info in pairs(CATALOG) do
                if #nn > 3 then
                        if nn:find(norm(slug), 1, true) or nn:find(norm(info.name), 1, true) then
                                return true
                        end
                end
        end
        return false
end

-- identification (attributes → StringValue/ObjectValue → name → fuzzy)
local function identifyVehicle(model)
        for _, key in ipairs({ "CarId", "Slug", "Type", "Id", "VehicleId", "Model", "Car", "Name", "Vehicle" }) do
                local v = model:GetAttribute(key)
                if safeType(v) == "string" then
                        local s = SlugIndex[v] and v or NameToSlug[norm(v)]
                        if s then return s end
                end
        end
        for _, desc in ipairs(model:GetDescendants()) do
                if desc:IsA("StringValue") or desc:IsA("ObjectValue") then
                        local val = desc.Value
                        local s
                        if safeType(val) == "string" then
                                s = SlugIndex[val] and val or NameToSlug[norm(val)]
                        elseif safeType(val) == "Instance" then
                                s = SlugIndex[val.Name] and val.Name or NameToSlug[norm(val.Name)]
                        end
                        if s then return s end
                end
        end
        local n = norm(model.Name)
        if NameToSlug[n] then return NameToSlug[n] end
        local bestSlug, bestLen = nil, 0
        for slug, info in pairs(CATALOG) do
                local ns, nm = norm(slug), norm(info.name)
                if #ns > bestLen and n:find(ns, 1, true) then
                        bestSlug, bestLen = slug, #ns
                end
                if #nm > bestLen and n:find(nm, 1, true) then
                        bestSlug, bestLen = slug, #nm
                end
        end
        return bestSlug
end

local function getRoot(model)
        local root = model.PrimaryPart
        if root and root:IsA("BasePart") and root.Parent then return root end
        local driveSeat = model:FindFirstChild("DriveSeat")
        if driveSeat and driveSeat:IsA("BasePart") then return driveSeat end
        root = model:FindFirstChildWhichIsA("BasePart", true)
        if root and root.Parent then return root end
        return nil
end

local function isInJunkyard(model)
        local p, steps = model, 0
        while p and p ~= Workspace and steps < 6 do
                if ZoneSet[p] or PromptZoneSet[p] then return true end
                local pn = string.lower(p.Name or "")
                for _, kw in ipairs(JUNKYARD_KEYS) do
                        if pn:find(kw, 1, true) then return true end
                end
                if p:GetAttribute("Junkyard") == true
                or p:GetAttribute("ForSale") == true
                or p:GetAttribute("Buyable") == true then
                        return true
                end
                p = p.Parent
                steps = steps + 1
        end
        for _, key in ipairs({ "ForSale", "Buyable", "Junkyard", "Stock" }) do
                if model:GetAttribute(key) == true then return true end
        end
        local price = model:GetAttribute("Price") or model:GetAttribute("ForSalePrice")
        if safeType(price) == "number" and price > 0 then return true end
        return false
end

local function detectOwned(model)
        local p, steps = model, 0
        local myName = string.lower(LP.Name or "")
        local myId = tostring(LP.UserId)
        while p and p ~= Workspace and steps < 8 do
                local n = string.lower(p.Name or "")
                if #myName > 2 and n:find(myName, 1, true) then return true end
                if n:find(myId, 1, true) then return true end
                local owner = p:GetAttribute("Owner")
                if owner == LP.UserId or owner == LP.Name then return true end
                p = p.Parent
                steps = steps + 1
        end
        return false
end

local function makeEntry(model, slug)
        local info = slug and SlugIndex[slug] or nil
        local tier = info and info.tier or 0
        return {
                model = model,
                slug = slug,
                tier = tier,
                name = info and info.name or (model.Name ~= "" and model.Name or "Unknown Vehicle"),
                price = info and info.price or 0,
                engine = info and info.engine or nil,
                profit = info and info.profit or nil,
                image = info and info.image or nil,
                color = TIER_COLOR[tier] or TIER_COLOR[0],
                weight = WEIGHTS[slug],
                root = nil,
                seat = model:FindFirstChildWhichIsA("VehicleSeat", true),
                dist = math.huge,
                yard = false,
                status = "UNKNOWN",
                reason = "",
                owned = false,
                lastMove = 0,
                hl = nil,
                bb = nil,
                lbl = nil,
        }
end

local function tryRegister(inst)
        if not Alive then return end
        pcall(function()
                if not inst:IsA("Model") then return end
                if Tracked[inst] or isPlayerCharacter(inst) then return end
                if isVehicleModel(inst) then
                        local root = getRoot(inst)
                        if root then
                                Tracked[inst] = makeEntry(inst, identifyVehicle(inst))
                                Tracked[inst].root = root
                        end
                end
        end)
end

local function destroyESP(e)
        if e.hl then
                pcall(function() e.hl:Destroy() end)
                e.hl = nil
        end
        if e.bb then
                pcall(function() e.bb:Destroy() end)
                e.bb = nil
                e.lbl = nil
        end
end

local function pushNotification(title, detail, kind)
        Notifications[#Notifications + 1] = {
                title = title,
                detail = detail,
                kind = kind or "System",
                time = nowHM(),
        }
        if #Notifications > 12 then
                table.remove(Notifications, 1)
        end
end

-- status machine
local function computeStatus(e, now)
        local seat = e.seat
        if seat and seat.Parent and seat.Occupant then
                return "OCCUPIED", "seat in use"
        end
        local root = e.root
        if root and root.Parent then
                local v = root.AssemblyLinearVelocity.Magnitude
                if v > 2 then
                        e.lastMove = now
                        return "MOVING", "in motion"
                end
                if now - (e.lastMove or 0) < 1.5 then
                        return "SETTLING", "recently moved"
                end
        end
        return "PARKED", "stationary"
end

-- balance + stats: this game has NO leaderstats — the real numbers live in
-- the PlayerProfile replica (ReplicaService) that the game replicates to
-- every client: Data.Economy.Money, Data.Profile.XP, Data.RaceWins,
-- Data.DragWins. We hook ReplicaClient.OnNew("PlayerProfile") which fires
-- immediately for the already-registered replica. leaderstats and player
-- attributes stay as generic fallbacks for other games.
local ProfileRep = nil        -- live PlayerProfile replica table
local ProfileHookTries = 0

local function profileField(n)
        if not ProfileRep then return nil end
        local d = ProfileRep.Data
        if safeType(d) ~= "table" then return nil end
        local v
        if n == "Money" or n == "Cash" or n == "Balance" or n == "Coins" or n == "Funds" then
                if safeType(d.Economy) == "table" then v = d.Economy.Money end
        elseif n == "XP" then
                if safeType(d.Profile) == "table" then v = d.Profile.XP end
        elseif n == "RaceWins" or n == "DragWins" then
                v = d[n]
        else
                if safeType(d.Profile) == "table" then v = d.Profile[n] end
                if v == nil and safeType(d.Economy) == "table" then v = d.Economy[n] end
        end
        if safeType(v) == "number" then return v end
        return nil
end

local function readStat(names)
        -- 1 · live PlayerProfile replica (this game's real source)
        for _, n in ipairs(names) do
                local v = profileField(n)
                if v ~= nil then
                        return v, "profile." .. n
                end
        end
        -- 2 · leaderstats (generic fallback for other games)
        local ls = LP:FindFirstChild("leaderstats")
        if ls then
                for _, v in ipairs(ls:GetChildren()) do
                        if v:IsA("IntValue") or v:IsA("NumberValue") then
                                for _, n in ipairs(names) do
                                        if string.lower(v.Name) == string.lower(n) then
                                                return v.Value, "leaderstats." .. v.Name
                                        end
                                end
                        end
                end
        end
        -- 3 · player attributes
        for _, n in ipairs(names) do
                local a = LP:GetAttribute(n)
                if safeType(a) == "number" then
                        return a, "attribute " .. n
                end
        end
        return nil, nil
end

local function readBalance()
        return readStat({ "Cash", "Money", "Balance", "Coins", "Funds" })
end

-- attach the profile hook (bounded retries; called from refreshData)
local function hookProfileReplica()
        if ProfileRep or not Alive or ProfileHookTries >= 8 then return end
        ProfileHookTries = ProfileHookTries + 1
        pcall(function()
                local shared = ReplicatedStorage:WaitForChild("Shared", 5)
                if not shared then return end
                local libs = shared:WaitForChild("Libs", 3)
                if not libs then return end
                local rc = require(libs:WaitForChild("ReplicaClient", 5))
                if safeType(rc) ~= "table" or safeType(rc.OnNew) ~= "function" then return end
                -- ReplicaToken lives in the PlayerProfileSchema module; the
                -- shipped game uses "PlayerProfile"
                local token = "PlayerProfile"
                pcall(function()
                        local prof = shared:FindFirstChild("Data")
                        prof = prof and prof:FindFirstChild("Profiles")
                        prof = prof and prof:FindFirstChild("PlayerProfileSchema")
                        if prof then
                                local schema = require(prof)
                                if safeType(schema) == "table" and safeType(schema.ReplicaToken) == "string" then
                                        token = schema.ReplicaToken
                                end
                        end
                end)
                rc.OnNew(token, function(replica)
                        if safeType(replica) == "table" and safeType(replica.Data) == "table" then
                                ProfileRep = replica
                        end
                end)
        end)
end

--═════════════════════════════════════════════════════════════════════════
-- ESP label text
--═════════════════════════════════════════════════════════════════════════
local buildLabelText
local function buildLabelTextImpl(e)
        local f = Config.fields
        local parts = {}
        if f.name then parts[#parts + 1] = e.name end
        if f.tier then parts[#parts + 1] = "T" .. e.tier end
        if f.price and e.price > 0 then parts[#parts + 1] = fmtPrice(e.price) end
        if f.weight then
                parts[#parts + 1] = "W:" .. (e.weight and string.format("%.3f", e.weight) or "?")
        end
        if f.distance then parts[#parts + 1] = fmtDist(e.dist) end
        if f.buyability then
                parts[#parts + 1] = "(" .. (e.reason ~= "" and e.reason or e.status) .. ")"
        end
        if f.sell and e.price > 0 then parts[#parts + 1] = "sell " .. fmtPrice(e.price) end
        if f.profit and e.profit then
                parts[#parts + 1] = string.format("+%d%%", math.floor(e.profit * 100 + 0.5))
        end
        return table.concat(parts, "  ·  ")
end

function buildPreviewText()
        local e = Vehicles[1]
        if not e then
                return "No vehicles tracked — label appears once a vehicle is detected."
        end
        return buildLabelTextImpl(e) .. "  |  pos: " .. string.lower(Config.labelPos)
end

buildLabelText = buildLabelTextImpl

--═════════════════════════════════════════════════════════════════════════
-- full data refresh (rescan distances / statuses / zones / stats)
--═════════════════════════════════════════════════════════════════════════
function refreshData()
        if not Alive then return end
        buildZones()
        local now = clock()
        local char = LP.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local myPos = hrp and hrp.Position
        local list = {}
        local discovered = 0

        for model, e in pairs(Tracked) do
                if not model.Parent then
                        Tracked[model] = nil
                        SeenModels[model] = nil
                        destroyESP(e)
                else
                        if not SeenModels[model] then
                                SeenModels[model] = true
                                if discovered < 3 then
                                        discovered = discovered + 1
                                        pushNotification("Vehicle discovered", e.name .. "  ·  T" .. e.tier, "Tracker")
                                end
                        end
                        local root = e.root
                        if root and root.Parent then
                                e.dist = myPos and (root.Position - myPos).Magnitude or math.huge
                                local status, reason = computeStatus(e, now)
                                e.status = status
                                e.reason = reason
                                e.yard = isInJunkyard(model)
                                if e.yard and e.status == "PARKED" then
                                        e.status = "YARD"
                                        e.reason = "junkyard listing"
                                end
                                e.owned = detectOwned(model)
                                list[#list + 1] = e
                        else
                                local newRoot = getRoot(model)
                                if newRoot then
                                        e.root = newRoot
                                        list[#list + 1] = e
                                end
                        end
                end
        end

        table.sort(list, function(a, b) return a.dist < b.dist end)
        Vehicles = list

        -- stats
        Stats.tracked = #list
        Stats.tierCounts = { 0, 0, 0, 0, 0 }
        for _, e in ipairs(list) do
                if e.tier >= 1 and e.tier <= 5 then
                        Stats.tierCounts[e.tier] = Stats.tierCounts[e.tier] + 1
                end
        end
        local yard = {}
        for _, e in ipairs(list) do
                if e.yard and e.dist ~= math.huge then yard[#yard + 1] = e end
        end
        Stats.yardCount = #yard
        Stats.junkValue = 0
        Stats.cheapest = nil
        for _, e in ipairs(yard) do
                Stats.junkValue = Stats.junkValue + e.price
                if not Stats.cheapest or e.price < Stats.cheapest.price then
                        Stats.cheapest = e
                end
        end
        Stats.avgPrice = #yard > 0 and Stats.junkValue / #yard or 0
        -- keep attaching the profile replica in the background until it takes
        task.spawn(function()
                if not ProfileRep then hookProfileReplica() end
        end)
        local bal, src = readBalance()
        Stats.balance = bal
        Stats.balanceSrc = src
        local xp, xpsrc = readStat({ "XP" })
        Stats.xp = xp
        Stats.xpSrc = xpsrc
        Stats.raceWins = profileField("RaceWins")
        Stats.dragWins = profileField("DragWins")
        -- playtime is server-side in this game; show live session time instead
        local pt = readStat({ "PlayTime" })
        Stats.playtime = pt or (clock() - BOOT_TIME)
        Stats.playtimeIsSession = (pt == nil)
        local rank = LP:GetAttribute("Rank")
        Stats.rank = (safeType(rank) == "number") and rank or nil
        local garage = {}
        for _, e in ipairs(list) do
                if e.owned then garage[#garage + 1] = e end
        end
        GarageList = garage
        GarageDetected = #garage > 0
        local gval = 0
        for _, e in ipairs(garage) do gval = gval + e.price end
        Stats.garageValue = gval
        Stats.netWorth = bal and (bal + gval) or nil
        Stats.closest = list[1]
        updatePreview()
end

--═════════════════════════════════════════════════════════════════════════
-- ESP RENDERER (Highlights + BillboardGuis from live config)
--═════════════════════════════════════════════════════════════════════════
local function ensureHighlight(e)
        if e.hl and e.hl.Parent then return e.hl end
        local hl = Instance.new("Highlight")
        hl.Adornee = e.model
        hl.FillTransparency = 1
        hl.OutlineTransparency = 1
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.Parent = PlayerGui
        e.hl = hl
        return hl
end

local function ensureBillboard(e)
        if e.bb and e.bb.Parent then return e.bb end
        local bb = Instance.new("BillboardGui")
        bb.Adornee = e.model
        bb.AlwaysOnTop = true
        bb.LightInfluence = 0
        bb.Size = UDim2.fromOffset(260, 20)
        bb.Parent = PlayerGui
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, 0, 1, 0)
        lbl.BackgroundTransparency = 0.35
        lbl.BackgroundColor3 = Color3.fromRGB(8, 18, 14)
        lbl.Font = Enum.Font.GothamBold
        lbl.TextSize = 10
        lbl.TextColor3 = B.dim
        lbl.TextTruncate = Enum.TextTruncate.AtEnd
        lbl.BorderSizePixel = 0
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, 4)
        c.Parent = lbl
        lbl.Parent = bb
        e.bb = bb
        e.lbl = lbl
        return bb
end

local function renderESP()
        if not Alive or not Root.Parent then return end
        local myPos = nil
        local char = LP.Character
        if char then
                local hrp = char:FindFirstChild("HumanoidRootPart")
                if hrp then myPos = hrp.Position end
        end
        local labeled = 0
        for _, e in ipairs(Vehicles) do
                local on = Config.espEnabled
                if on then
                        on = (e.tier == 0 or Config.tiers[e.tier])
                end
                if on then
                        if myPos and e.root and e.root.Parent then
                                local d = (e.root.Position - myPos).Magnitude
                                if d > Config.maxDist then on = false end
                        else
                                on = false
                        end
                end
                if on and Config.buyableOnly and not (e.status == "YARD" or e.status == "PARKED") then
                        on = false
                end
                if on then
                        if Config.espHighlight then
                                local hl = ensureHighlight(e)
                                local buyable = (e.status == "YARD" or e.status == "PARKED")
                                hl.OutlineColor = buyable and e.color or B.dim
                                hl.OutlineTransparency = 0.2
                        elseif e.hl then
                                e.hl:Destroy()
                                e.hl = nil
                        end
                        if Config.espBillboard and labeled < Config.maxLabels then
                                labeled = labeled + 1
                                local bb = ensureBillboard(e)
                                bb.MaxDistance = Config.maxDist
                                local off = Vector3.new(0, 3, 0)
                                if Config.labelPos == "Below" then
                                        off = Vector3.new(0, -3, 0)
                                elseif Config.labelPos == "Center" then
                                        off = Vector3.new(0, 0, 0)
                                end
                                bb.StudsOffset = off
                                e.lbl.Text = buildLabelTextImpl(e)
                                local buyable = (e.status == "YARD" or e.status == "PARKED")
                                e.lbl.TextColor3 = buyable and e.color or B.dim
                        elseif e.bb then
                                e.bb:Destroy()
                                e.bb = nil
                                e.lbl = nil
                        end
                else
                        if e.hl then e.hl:Destroy() e.hl = nil end
                        if e.bb then e.bb:Destroy() e.bb = nil e.lbl = nil end
                end
        end
end

--═════════════════════════════════════════════════════════════════════════
-- TELEPORT (anti-rubberband: velocity zero + physics state + PivotTo)
--═════════════════════════════════════════════════════════════════════════
function teleportTo(e)
        local char = LP.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not (hum and hrp) then
                toast("Teleport failed", "No character")
                return
        end
        if not (e.root and e.root.Parent) then
                toast("Teleport failed", "Vehicle root missing")
                return
        end
        local target = CFrame.new(e.root.Position + Vector3.new(0, 7, 0))
        local ok = pcall(function()
                if hum.Sit then hum.Sit = false end
                hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
                hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
                hum:ChangeState(Enum.HumanoidStateType.Physics)
                char:PivotTo(target)
                hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
                task.wait()
                hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        end)
        if ok then
                toast("Teleported", e.name .. "  ·  " .. fmtDist(e.dist))
        else
                toast("Teleport failed", "Character move rejected")
        end
end

--═════════════════════════════════════════════════════════════════════════
-- 12 · PAGE BUILDERS
--═════════════════════════════════════════════════════════════════════════
local PageBuilders = {}
local vehicleQuery = ""
local vehicleSort = "distance"
local vehicleTierFilter = "all"

local function clearCanvas(cv)
        for _, ch in ipairs(cv:GetChildren()) do
                if not ch:IsA("UIListLayout") then
                        ch:Destroy()
                end
        end
end

function rebuildPage(name)
        local pg = Pages[name]
        if not pg then return end
        local keep = pg.scroll and pg.scroll.target or 0
        clearCanvas(pg.canvas)
        pcall(PageBuilders[name], pg.canvas)
        local st = pg.scroll
        if st then
                st.target = keep
                st.current = keep
                st.dragging = false
                st.dragVel = 0
        end
end

function showPage(name)
        if not Pages[name] then name = "dashboard" end
        currentPage = name
        for k, pg in pairs(Pages) do
                pg.frame.Visible = (k == name)
        end
        styleNav()
        local st = Pages[name].scroll
        if st then
                st.target = 0
                st.current = 0
        end
        rebuildPage(name)
end

--═════════════════════════════════════════════════════════════════════════
-- DASHBOARD
--═════════════════════════════════════════════════════════════════════════
PageBuilders.dashboard = function(cv)
        local h, _ = heroCard(cv, 1, "VEHICLE PULSE", "Live scan",
                "Workspace vehicle tracking, deal intel and garage analytics.")
        local pillLbl = heroPillText(h)
        if pillLbl then
                pillLbl.Text = "LIVE · " .. Stats.tracked .. " TRACKED"
        end

        local balStr = Stats.balance and fmtPrice(Stats.balance) or "UNAVAILABLE"
        local balSub = Stats.balance and Stats.balanceSrc or "connecting to profile…"
        local netStr = Stats.netWorth and fmtPrice(Stats.netWorth) or "UNAVAILABLE"
        local netSub = Stats.netWorth and "cash + garage value" or "requires balance source"
        local closest = Stats.closest
        local cStr = closest and closest.name or "—"
        local cSub = closest and (fmtDist(closest.dist) .. "  ·  T" .. closest.tier) or "no vehicles tracked"

        statGrid(cv, {
                { "BALANCE",   balStr, balSub },
                { "NET WORTH", netStr, netSub },
                { "TRACKED",   Stats.tracked .. " vehicles", "live scan" },
                { "CLOSEST",   cStr, cSub },
        }, 10)

        -- junkyard access: the game's own grade data, gated by live net worth
        sectionHead(cv, "Junkyard access", "GAME GRADE DATA", 20)
        if #YARD_GRADES > 0 then
                local worth = Stats.netWorth or Stats.balance
                local yc = glassCard(cv, #YARD_GRADES * 46 + 12, 21)
                for i, yg in ipairs(YARD_GRADES) do
                        local row = mk(yc, "Frame", {
                                BackgroundTransparency = 1,
                                Size = UDim2.new(1, 0, 0, 42),
                                LayoutOrder = i,
                        })
                        local icon = mk(row, "Frame", {
                                BackgroundColor3 = B.card2,
                                BackgroundTransparency = 0.1,
                                Position = UDim2.fromOffset(0, 1),
                                Size = UDim2.fromOffset(40, 40),
                        })
                        crn(icon, 9)
                        strk(icon, B.line, 1, 0.25)
                        local icUrl = imgURL(yg.icon)
                        if icUrl then
                                mk(icon, "ImageLabel", {
                                        BackgroundTransparency = 1,
                                        Size = UDim2.new(1, -6, 1, -6),
                                        Position = UDim2.fromOffset(3, 3),
                                        Image = icUrl,
                                        ScaleType = Enum.ScaleType.Fit,
                                })
                        else
                                label(icon, {
                                        Text = "G" .. yg.grade,
                                        Font = Enum.Font.GothamBlack,
                                        TextSize = 12,
                                        TextColor3 = B.muted,
                                        Size = UDim2.new(1, 0, 1, 0),
                                        TextXAlignment = Enum.TextXAlignment.Center,
                                        TextYAlignment = Enum.TextYAlignment.Center,
                                })
                        end
                        local short = string.gsub(yg.name, " Junkyard$", "")
                        label(row, {
                                Text = string.upper(short),
                                Font = Enum.Font.GothamBold,
                                TextSize = 10,
                                Position = UDim2.fromOffset(50, 3),
                                Size = UDim2.new(1, -50 - 92, 0, 12),
                                TextTruncate = Enum.TextTruncate.AtEnd,
                        })
                        local req = "net worth " .. fmtPrice(yg.networth) .. "  ·  XP " .. fmtPrice(yg.xp)
                        if yg.fee > 0 then req = req .. "  ·  fee " .. fmtPrice(yg.fee) end
                        label(row, {
                                Text = req,
                                TextSize = 8,
                                TextColor3 = B.dim,
                                Position = UDim2.fromOffset(50, 17),
                                Size = UDim2.new(1, -50 - 92, 0, 10),
                                TextTruncate = Enum.TextTruncate.AtEnd,
                        })
                        local unlocked
                        if worth then
                                unlocked = (worth >= yg.networth)
                        end
                        local pTxt, pCol
                        if unlocked == nil then
                                pTxt = "CHECK"
                                pCol = B.amber
                        elseif unlocked then
                                pTxt = "UNLOCKED"
                                pCol = B.green
                        else
                                pTxt = "LOCKED"
                                pCol = B.red
                        end
                        local pill = mk(row, "Frame", {
                                BackgroundColor3 = pCol:Lerp(B.card2, 0.82),
                                AnchorPoint = Vector2.new(1, 0),
                                Position = UDim2.new(1, 0, 0, 12),
                                Size = UDim2.fromOffset(84, 15),
                        })
                        crn(pill, 5)
                        label(pill, {
                                Text = pTxt,
                                Font = Enum.Font.GothamBold,
                                TextSize = 8,
                                TextColor3 = pCol,
                                Size = UDim2.new(1, 0, 1, 0),
                                TextXAlignment = Enum.TextXAlignment.Center,
                                TextYAlignment = Enum.TextYAlignment.Center,
                        })
                end
        else
                emptyState(cv, "Junkyard grade data unavailable on this executor — the game's Shared data modules were not reachable.", 21)
        end

        sectionHead(cv, "Vehicle tracker", "NEAREST 3", 30)
        if #Vehicles == 0 then
                emptyState(cv, "No vehicles detected in Workspace yet. The tracker fills automatically as cars spawn.", 31)
        else
                for i = 1, math.min(3, #Vehicles) do
                        vehicleCard(cv, Vehicles[i], 30 + i, openVehicleModal)
                end
        end

        sectionHead(cv, "System capabilities", "SOURCE STATUS", 40)
        local weightsLive = false
        for _ in pairs(WEIGHTS) do weightsLive = true end
        local caps = {
                { "Vehicle tracking",   Stats.tracked > 0 and "LIVE" or "PARTIAL" },
                { "Catalog pricing",    "LIVE" },
                { "Catalog artwork",    "LIVE" },
                { "Vehicle weights",    weightsLive and "LIVE" or "UNAVAILABLE" },
                { "Junkyard grades",    #YARD_GRADES > 0 and "LIVE" or "UNAVAILABLE" },
                { "Junkyard detection", Stats.yardCount > 0 and "LIVE" or "PARTIAL" },
                { "Garage inventory",   GarageDetected and "LIVE" or "PARTIAL" },
                { "Profile replica",    ProfileRep and "LIVE" or "PARTIAL" },
                { "Player balance",     Stats.balance and "LIVE" or "PARTIAL" },
        }
        local capCard = glassCard(cv, #caps * 24 + 12, 41)
        for i, c in ipairs(caps) do
                capabilityRow(capCard, c[1], c[2], i)
        end

        sectionHead(cv, "ESP control center", "LOCAL", 50)
        local ec = glassCard(cv, 154, 51)
        toggleRow(ec, "espEnabled", "Vehicle ESP", "Highlight + billboard labels", 1, updatePreview)
        previewCard(ec, 2, "CURRENT PREVIEW")
        textButton(ec, "CONFIGURE ESP", 3, function() showPage("esp") end, "secondary")
        sectionHead(cv, "Analytics", "TIER DISTRIBUTION", 60)
        local ac = glassCard(cv, 88, 61)
        barChart(ac, Stats.tierCounts, 1)
end

--═════════════════════════════════════════════════════════════════════════
-- VEHICLES
--═════════════════════════════════════════════════════════════════════════
local function filterVehicles()
        local q = string.lower(vehicleQuery or "")
        local tf = vehicleTierFilter
        local out = {}
        for _, e in ipairs(Vehicles) do
                local match = true
                if q ~= "" then
                        local hay = string.lower(e.name .. " t" .. e.tier .. " tier" .. e.tier)
                        if not hay:find(q, 1, true) then match = false end
                end
                if match and tf ~= "all" then
                        if e.tier ~= tonumber(tf) then match = false end
                end
                if match then out[#out + 1] = e end
        end
        if vehicleSort == "name" then
                table.sort(out, function(a, b) return string.lower(a.name) < string.lower(b.name) end)
        elseif vehicleSort == "price" then
                table.sort(out, function(a, b) return a.price > b.price end)
        elseif vehicleSort == "tier" then
                table.sort(out, function(a, b)
                        if a.tier ~= b.tier then return a.tier > b.tier end
                        return a.dist < b.dist
                end)
        else
                table.sort(out, function(a, b) return a.dist < b.dist end)
        end
        return out
end

-- results list lives in its own container so search/sort only rebuild
-- the list (keeps the search box and its focus intact)
local vehiclesListContainer = nil

local function rebuildVehiclesList()
        local cv = vehiclesListContainer
        if not (cv and cv.Parent) then return end
        for _, ch in ipairs(cv:GetChildren()) do
                if not ch:IsA("UIListLayout") then ch:Destroy() end
        end
        local list = filterVehicles()
        sectionHead(cv, "Results", #list .. " OF " .. Stats.tracked .. " TRACKED", 1)
        if #list == 0 then
                emptyState(cv, Stats.tracked == 0
                        and "No vehicles detected in Workspace yet."
                        or "No vehicles match this search or filter.", 2)
        else
                gridRows(cv, list, 3, 116, 2, function(cell, e)
                        vehicleGridCard(cell, e, openVehicleModal)
                end)
        end
end

PageBuilders.vehicles = function(cv)
        sectionHead(cv, "Vehicle navigation", "LIVE SCAN", 1)
        searchInput(cv, 2, "Search name or tier…", vehicleQuery, function(t)
                vehicleQuery = t
                rebuildVehiclesList()
        end)

        -- sort segmented control (restyles itself on every change)
        local sortRow = mk(cv, "Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 26),
                LayoutOrder = 3,
        })
        local defs = { { "distance", "DISTANCE" }, { "name", "NAME" }, { "price", "PRICE" }, { "tier", "TIER" } }
        local sortBtns = {}
        local function restyleSort()
                for i, b in ipairs(sortBtns) do
                        local active = (vehicleSort == defs[i][1])
                        b.BackgroundColor3 = active and T.AF or B.card2
                        b.BackgroundTransparency = active and 0.5 or 0.1
                        b.TextColor3 = active and T.A2 or B.muted
                        local s = b:FindFirstChildOfClass("UIStroke")
                        if s then s.Color = active and T.AS or B.line end
                end
        end
        for i, d in ipairs(defs) do
                local b = mk(sortRow, "TextButton", {
                        BackgroundColor3 = (vehicleSort == d[1]) and T.AF or B.card2,
                        BackgroundTransparency = (vehicleSort == d[1]) and 0.5 or 0.1,
                        Position = UDim2.new((i - 1) * 0.25, 0, 0, 0),
                        Size = UDim2.new(0.245, 0, 1, 0),
                        Text = d[2],
                        Font = Enum.Font.GothamBold,
                        TextSize = 8,
                        TextColor3 = (vehicleSort == d[1]) and T.A2 or B.muted,
                        AutoButtonColor = false,
                })
                crn(b, 8)
                strk(b, (vehicleSort == d[1]) and T.AS or B.line, 1, 0.2)
                addHover(b, 0.04)
                b.MouseButton1Click:Connect(function()
                        if not tapOk() then return end
                        vehicleSort = d[1]
                        restyleSort()
                        rebuildVehiclesList()
                end)
                sortBtns[#sortBtns + 1] = b
        end

        -- tier filter chips (ALL / T1..T5)
        local tierRow = mk(cv, "Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 22),
                LayoutOrder = 4,
        })
        local tierDefs = { { "all", "ALL" }, { "1", "T1" }, { "2", "T2" }, { "3", "T3" }, { "4", "T4" }, { "5", "T5" } }
        local tierBtns = {}
        local function restyleTier()
                for i, b in ipairs(tierBtns) do
                        local active = (vehicleTierFilter == tierDefs[i][1])
                        b.BackgroundColor3 = active and T.AF or B.card2
                        b.BackgroundTransparency = active and 0.5 or 0.1
                        b.TextColor3 = active and T.A2 or B.muted
                        local s = b:FindFirstChildOfClass("UIStroke")
                        if s then s.Color = active and T.AS or B.line end
                end
        end
        for i, d in ipairs(tierDefs) do
                local b = mk(tierRow, "TextButton", {
                        BackgroundColor3 = (vehicleTierFilter == d[1]) and T.AF or B.card2,
                        BackgroundTransparency = (vehicleTierFilter == d[1]) and 0.5 or 0.1,
                        Position = UDim2.new((i - 1) / 6, 0, 0, 0),
                        Size = UDim2.new(1 / 6, -2, 1, 0),
                        Text = d[2],
                        Font = Enum.Font.GothamBold,
                        TextSize = 8,
                        TextColor3 = (vehicleTierFilter == d[1]) and T.A2 or B.muted,
                        AutoButtonColor = false,
                })
                crn(b, 6)
                strk(b, (vehicleTierFilter == d[1]) and T.AS or B.line, 1, 0.2)
                addHover(b, 0.04)
                b.MouseButton1Click:Connect(function()
                        if not tapOk() then return end
                        vehicleTierFilter = d[1]
                        restyleTier()
                        rebuildVehiclesList()
                end)
                tierBtns[#tierBtns + 1] = b
        end

        vehiclesListContainer = mk(cv, "Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                LayoutOrder = 5,
        })
        mk(vehiclesListContainer, "UIListLayout", {
                Padding = UDim.new(0, 8),
                SortOrder = Enum.SortOrder.LayoutOrder,
        })
        rebuildVehiclesList()
end

--═════════════════════════════════════════════════════════════════════════
-- DEALS
--═════════════════════════════════════════════════════════════════════════
PageBuilders.deals = function(cv)
        sectionHead(cv, "Deal intelligence", "JUNKYARD LIVE", 1)
        local cheapName = Stats.cheapest and Stats.cheapest.name or "no listings"
        local cheapSub = Stats.cheapest and fmtPrice(Stats.cheapest.price) or "junkyard empty"
        statGrid(cv, {
                { "CANDIDATES", Stats.yardCount .. " vehicles", "junkyard listings" },
                { "TOTAL VALUE", fmtPrice(Stats.junkValue), "listing prices" },
                { "CHEAPEST",   cheapName, cheapSub },
                { "AVG PRICE",  Stats.avgPrice > 0 and fmtPrice(Stats.avgPrice) or "no listings", "mean listing" },
        }, 2)

        sectionHead(cv, "Featured opportunity", "HIGHEST VALUE", 10)
        local featured = nil
        for _, e in ipairs(Vehicles) do
                if e.yard and e.dist ~= math.huge then
                        if not featured or e.price > featured.price then featured = e end
                end
        end
        if featured then
                local fc = glassCard(cv, 118, 11)
                local headRow = mk(fc, "Frame", {
                        BackgroundTransparency = 1,
                        Size = UDim2.new(1, 0, 0, 52),
                        LayoutOrder = 1,
                })
                local art = mk(headRow, "Frame", {
                        BackgroundColor3 = featured.color:Lerp(B.card2, 0.78),
                        Position = UDim2.fromOffset(0, 2),
                        Size = UDim2.fromOffset(84, 46),
                })
                crn(art, 9)
                local fUrl = imgURL(Config.vehicleImages and featured.image or nil)
                if fUrl then
                        mk(art, "ImageLabel", {
                                BackgroundTransparency = 1,
                                Size = UDim2.new(1, 0, 1, 0),
                                Image = fUrl,
                                ScaleType = Enum.ScaleType.Fit,
                                ImageTransparency = 0.05,
                        })
                else
                        label(art, {
                                Text = "T" .. featured.tier,
                                Font = Enum.Font.GothamBlack,
                                TextSize = 15,
                                TextColor3 = featured.color,
                                Size = UDim2.new(1, 0, 1, 0),
                                TextXAlignment = Enum.TextXAlignment.Center,
                                TextYAlignment = Enum.TextYAlignment.Center,
                        })
                end
                label(headRow, {
                        Text = featured.name,
                        Font = Enum.Font.GothamBold,
                        TextSize = 12,
                        Position = UDim2.fromOffset(94, 2),
                        Size = UDim2.new(1, -94, 0, 14),
                        TextTruncate = Enum.TextTruncate.AtEnd,
                })
                label(headRow, {
                        Text = fmtPrice(featured.price) .. "  ·  " .. fmtDist(featured.dist) .. "  ·  " .. featured.status,
                        TextSize = 8,
                        TextColor3 = B.dim,
                        Position = UDim2.fromOffset(94, 18),
                        Size = UDim2.new(1, -94, 0, 10),
                        TextTruncate = Enum.TextTruncate.AtEnd,
                })
                label(headRow, {
                        Text = "Highest-value junkyard listing in range",
                        TextSize = 8,
                        TextColor3 = T.A2,
                        Position = UDim2.fromOffset(94, 32),
                        Size = UDim2.new(1, -94, 0, 10),
                })
                textButton(fc, "VIEW DETAILS", 2, function() openVehicleModal(featured) end, "secondary")
        else
                emptyState(cv, "No junkyard vehicles detected right now. Junkyard listings appear here when the scanner finds them.", 11)
        end

        sectionHead(cv, "Junkyard candidates", Stats.yardCount .. " LISTINGS", 20)
        local yards = {}
        for _, e in ipairs(Vehicles) do
                if e.yard and e.dist ~= math.huge then yards[#yards + 1] = e end
        end
        table.sort(yards, function(a, b) return a.price > b.price end)
        if #yards == 0 then
                emptyState(cv, "No junkyard candidates in range.", 21)
        else
                local shown = {}
                for i, e in ipairs(yards) do
                        if i <= 26 then shown[#shown + 1] = e end
                end
                gridRows(cv, shown, 3, 116, 21, function(cell, e)
                        vehicleGridCard(cell, e, openVehicleModal)
                end)
        end
end

--═════════════════════════════════════════════════════════════════════════
-- GARAGE
--═════════════════════════════════════════════════════════════════════════
PageBuilders.garage = function(cv)
        sectionHead(cv, "Garage analytics", GarageDetected and "LIVE INVENTORY" or "NO SOURCE", 1)
        local baseSlots = (#GARAGE_GRADES > 0 and GARAGE_GRADES[1].slots or 0)
        if baseSlots <= 0 then baseSlots = 10 end   -- fallback when game data is unreachable
        statGrid(cv, {
                { "STORED",     #GarageList .. " vehicles", "detected inventory" },
                { "VALUE",      fmtPrice(Stats.garageValue), "catalog pricing" },
                { "CAPACITY",   #GarageList .. " / " .. baseSlots, "starter garage slots" },
                { "FREE SLOTS", tostring(math.max(0, baseSlots - #GarageList)), "open bays" },
        }, 2)

        sectionHead(cv, "Player profile", "LIVE REPLICA DATA", 10)
        local pp = glassCard(cv, 144, 11)
        miniRow(pp, "Money", Stats.balance and fmtPrice(Stats.balance) or "UNAVAILABLE", 1)
        miniRow(pp, "XP", Stats.xp and fmtPrice(Stats.xp) or "UNAVAILABLE", 2)
        miniRow(pp, Stats.playtimeIsSession and "Session time" or "Play time", string.format("%d min", (Stats.playtime or 0) / 60 + 0.5), 3)
        miniRow(pp, "Race wins", Stats.raceWins ~= nil and tostring(Stats.raceWins) or "UNAVAILABLE", 4)
        miniRow(pp, "Drag wins", Stats.dragWins ~= nil and tostring(Stats.dragWins) or "UNAVAILABLE", 5)
        miniRow(pp, "Console rank", Stats.rank and tostring(Stats.rank) or "UNAVAILABLE", 6)

        sectionHead(cv, "Garage grades", "GAME DATA", 20)
        if #GARAGE_GRADES > 0 then
                local gc = glassCard(cv, #GARAGE_GRADES * 46 + 12, 21)
                for i, gg in ipairs(GARAGE_GRADES) do
                        local row = mk(gc, "Frame", {
                                BackgroundTransparency = 1,
                                Size = UDim2.new(1, 0, 0, 42),
                                LayoutOrder = i,
                        })
                        local icon = mk(row, "Frame", {
                                BackgroundColor3 = B.card2,
                                BackgroundTransparency = 0.1,
                                Position = UDim2.fromOffset(0, 1),
                                Size = UDim2.fromOffset(40, 40),
                        })
                        crn(icon, 9)
                        strk(icon, B.line, 1, 0.25)
                        local icUrl = imgURL(gg.icon)
                        if icUrl then
                                mk(icon, "ImageLabel", {
                                        BackgroundTransparency = 1,
                                        Size = UDim2.new(1, -6, 1, -6),
                                        Position = UDim2.fromOffset(3, 3),
                                        Image = icUrl,
                                        ScaleType = Enum.ScaleType.Fit,
                                })
                        else
                                label(icon, {
                                        Text = "G" .. i,
                                        Font = Enum.Font.GothamBlack,
                                        TextSize = 12,
                                        TextColor3 = B.muted,
                                        Size = UDim2.new(1, 0, 1, 0),
                                        TextXAlignment = Enum.TextXAlignment.Center,
                                        TextYAlignment = Enum.TextYAlignment.Center,
                                })
                        end
                        label(row, {
                                Text = string.upper(gg.name),
                                Font = Enum.Font.GothamBold,
                                TextSize = 10,
                                Position = UDim2.fromOffset(50, 3),
                                Size = UDim2.new(1, -50 - 92, 0, 12),
                                TextTruncate = Enum.TextTruncate.AtEnd,
                        })
                        local sub = gg.slots .. " slots  ·  " .. (gg.cost > 0 and fmtPrice(gg.cost) or "free")
                        label(row, {
                                Text = sub,
                                TextSize = 8,
                                TextColor3 = B.dim,
                                Position = UDim2.fromOffset(50, 17),
                                Size = UDim2.new(1, -50 - 92, 0, 10),
                                TextTruncate = Enum.TextTruncate.AtEnd,
                        })
                        local afford
                        if Stats.balance then
                                afford = (Stats.balance >= gg.cost)
                        end
                        local pTxt, pCol
                        if afford == nil then
                                pTxt = "CHECK"
                                pCol = B.amber
                        elseif afford then
                                pTxt = "AFFORDABLE"
                                pCol = B.green
                        else
                                pTxt = "LOCKED"
                                pCol = B.red
                        end
                        local pill = mk(row, "Frame", {
                                BackgroundColor3 = pCol:Lerp(B.card2, 0.82),
                                AnchorPoint = Vector2.new(1, 0),
                                Position = UDim2.new(1, 0, 0, 12),
                                Size = UDim2.fromOffset(84, 15),
                        })
                        crn(pill, 5)
                        label(pill, {
                                Text = pTxt,
                                Font = Enum.Font.GothamBold,
                                TextSize = 8,
                                TextColor3 = pCol,
                                Size = UDim2.new(1, 0, 1, 0),
                                TextXAlignment = Enum.TextXAlignment.Center,
                                TextYAlignment = Enum.TextYAlignment.Center,
                        })
                end
        else
                emptyState(cv, "Garage grade data unavailable — the game's Shared data modules were not reachable from this executor.", 21)
        end

        sectionHead(cv, "Stored vehicles", GarageDetected and "PLAYER OWNED" or "EMPTY", 30)
        if not GarageDetected then
                emptyState(cv, "No garage inventory detected for your player. Owned vehicles appear here once the game exposes them under your name or UserId.", 31)
        else
                local sorted = {}
                for _, e in ipairs(GarageList) do sorted[#sorted + 1] = e end
                table.sort(sorted, function(a, b) return a.price > b.price end)
                gridRows(cv, sorted, 3, 116, 31, function(cell, e)
                        vehicleGridCard(cell, e, openVehicleModal)
                end)
        end
end

--═════════════════════════════════════════════════════════════════════════
-- ESP
--═════════════════════════════════════════════════════════════════════════
local onEspChanged = function() updatePreview() end

PageBuilders.esp = function(cv)
        sectionHead(cv, "ESP control center", "LOCAL CONFIG", 1)
        local m = glassCard(cv, 114, 2)
        toggleRow(m, "espEnabled", "Vehicle ESP", nil, 1, onEspChanged)
        toggleRow(m, "espHighlight", "Highlight", nil, 2, onEspChanged)
        toggleRow(m, "espBillboard", "Billboard", nil, 3, onEspChanged)

        sectionHead(cv, "Display behavior", "RANGE & FILTERS", 10)
        local d = glassCard(cv, 226, 11)
        toggleRow(d, "buyableOnly", "Buyable only", "Show yard/parked cars only", 1, onEspChanged)
        sliderRow(d, "maxDist", "Max distance", 50, 2000, 50, "m", 2, onEspChanged)
        sliderRow(d, "maxLabels", "Max labels", 1, 50, 1, "", 3, onEspChanged)
        sliderRow(d, "updateRate", "Update rate", 0.2, 5, 0.2, "s", 4, onEspChanged)
        dropdownRow(d, "labelPos", "Label position", { "Above", "Below", "Center" }, 5, onEspChanged)

        sectionHead(cv, "Visible tiers", "T1 - T5", 20)
        local t = glassCard(cv, 182, 21)
        for i = 1, 5 do
                toggleRow(t, "tiers." .. i, "Tier " .. i, nil, i, onEspChanged)
        end

        sectionHead(cv, "Label information", "VISIBLE FIELDS", 30)
        local fl = glassCard(cv, 284, 31)
        local fieldDefs = {
                { "fields.name", "Vehicle name" },
                { "fields.tier", "Tier" },
                { "fields.price", "Price" },
                { "fields.weight", "Weight" },
                { "fields.distance", "Distance" },
                { "fields.buyability", "Buyability reason" },
                { "fields.sell", "Estimated sell value" },
                { "fields.profit", "Catalog profit" },
        }
        for i, fd in ipairs(fieldDefs) do
                toggleRow(fl, fd[1], fd[2], nil, i, onEspChanged)
        end

        sectionHead(cv, "Live label preview", "UPDATES INSTANTLY", 40)
        previewCard(cv, 41, "LIVE LABEL PREVIEW")
end

--═════════════════════════════════════════════════════════════════════════
-- SETTINGS
--═════════════════════════════════════════════════════════════════════════
PageBuilders.settings = function(cv)
        sectionHead(cv, "Settings", "LOCAL PROFILE", 1)
        local th = glassCard(cv, 70, 2)
        local themeRow = mk(th, "Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 48),
        })
        for i, theme in ipairs(THEMES) do
                local selected = (Config.theme == theme.name)
                local sw = mk(themeRow, "TextButton", {
                        BackgroundTransparency = 1,
                        Position = UDim2.new((i - 1) / 6, 0, 0, 0),
                        Size = UDim2.new(1 / 6, -2, 1, 0),
                        Text = "",
                        AutoButtonColor = false,
                })
                local dot = mk(sw, "Frame", {
                        BackgroundColor3 = theme.accent,
                        AnchorPoint = Vector2.new(0.5, 0),
                        Position = UDim2.new(0.5, 0, 0, 8),
                        Size = UDim2.fromOffset(18, 18),
                })
                crn(dot, 9)
                label(sw, {
                        Text = string.upper(theme.name),
                        TextSize = 7,
                        TextColor3 = selected and T.A2 or B.dim,
                        AnchorPoint = Vector2.new(0.5, 0),
                        Position = UDim2.new(0.5, 0, 0, 32),
                        Size = UDim2.fromOffset(56, 9),
                        TextXAlignment = Enum.TextXAlignment.Center,
                })
                if selected then
                        strk(sw, T.AS, 1, 0.1)
                        crn(sw, 9)
                end
                sw.MouseButton1Click:Connect(function()
                        if not tapOk() then return end
                        Config.theme = theme.name
                        applyTheme(theme.name)
                        styleNav()
                        rebuildPage("settings")
                        toast("Theme applied", theme.name .. " accent")
                end)
        end

        sectionHead(cv, "Interface preferences", "LOCAL ONLY", 10)
        local ip = glassCard(cv, 96, 11)
        toggleRow(ip, "notifications", "Notifications", "Toasts and the event feed", 1, nil)
        toggleRow(ip, "vehicleImages", "Catalog artwork", "Vehicle images from game data", 2, function()
                rebuildPage(currentPage)
        end)

        sectionHead(cv, "Configuration management", "PERSISTENCE", 20)
        local cm = glassCard(cv, 120, 21)
        miniRow(cm, "Filesystem", FS_OK and "SUPPORTED" or "UNAVAILABLE", 1)
        miniRow(cm, "Config path", FS_OK and CONFIG_FILE or "memory only", 2)
        textButton(cm, "SAVE CONFIGURATION", 3, function()
                local ok, msg = saveConfig()
                if ok then
                        toast("Configuration saved", msg)
                else
                        toast("Save unavailable", msg)
                end
        end, "primary")
        textButton(cm, "RESET DEFAULTS", 4, function()
                resetConfig()
                applyTheme(Config.theme)
                styleNav()
                rebuildPage("settings")
                toast("Defaults restored", "Save to persist")
        end, "secondary")

        sectionHead(cv, "About", "ZENX", 30)
        local ab = glassCard(cv, 168, 31)
        miniRow(ab, "Junkyard grades", #YARD_GRADES > 0 and (#YARD_GRADES .. " loaded" ) or "UNAVAILABLE", 1)
        miniRow(ab, "Garage grades", #GARAGE_GRADES > 0 and (#GARAGE_GRADES .. " loaded") or "UNAVAILABLE", 2)
        miniRow(ab, "Catalog artwork", "74 images", 3)
        miniRow(ab, "Console rank", Stats.rank and tostring(Stats.rank) or "UNAVAILABLE", 4)
        label(ab, {
                Text = "ZENX Hub is a read-only client overlay for [UPD] Junk Mechanics. It scans Workspace for vehicles, matches them against the 74-car catalog (with real artwork), reads the game's live PlayerProfile replica (money / XP / race wins), its junkyard and garage grade data, and renders live dashboards, deals and ESP in a draggable script-hub window. No RemoteEvents are fired; your character only moves when you press Teleport.",
                TextSize = 8,
                TextColor3 = B.dim,
                Position = UDim2.fromOffset(0, 2),
                Size = UDim2.new(1, 0, 0, 60),
                TextWrapped = true,
                TextYAlignment = Enum.TextYAlignment.Top,
                LayoutOrder = 5,
        })
end

--═════════════════════════════════════════════════════════════════════════
-- 13 · NAVIGATION (declared above as forward local, wired here)
--═════════════════════════════════════════════════════════════════════════
-- showPage / rebuildPage are already defined (see page builders section).

--═════════════════════════════════════════════════════════════════════════
-- 14 · MODAL SYSTEM + TOASTS
--═════════════════════════════════════════════════════════════════════════
function openModal(title, buildFn)
        if not Alive then return end
        ModalTitle.Text = title
        clearCanvas(ModalBody)
        pcall(buildFn, ModalBody)
        ModalScrollState.target = 0
        ModalScrollState.current = 0
        ModalBackdrop.Visible = true
        ModalBackdrop.BackgroundTransparency = 1
        TweenService:Create(ModalBackdrop, TweenInfo.new(0.15), { BackgroundTransparency = 0.6 }):Play()
        ModalSheet.Position = UDim2.new(0.5, 0, 0.5, 48)
        TweenService:Create(ModalSheet,
                TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
                { Position = UDim2.new(0.5, 0, 0.5, 0) }):Play()
end

function closeModal()
        if not ModalBackdrop.Visible then return end
        local tw = TweenService:Create(ModalSheet,
                TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                { Position = UDim2.new(0.5, 0, 0.5, 52) })
        tw:Play()
        tw.Completed:Connect(function()
                if ModalBackdrop.Visible then
                        ModalBackdrop.Visible = false
                end
        end)
end

-- vehicle detail modal
function openVehicleModal(e)
        openModal(e.name, function(body)
                -- hero artwork (the vehicle's real catalog image)
                local mUrl = imgURL(Config.vehicleImages and e.image or nil)
                local hero = mk(body, "Frame", {
                        BackgroundColor3 = e.color:Lerp(B.card2, 0.75),
                        Size = UDim2.new(1, 0, 0, 108),
                        LayoutOrder = 0,
                })
                crn(hero, 12)
                strk(hero, e.color:Lerp(B.card2, 0.4), 1, 0.3)
                if mUrl then
                        mk(hero, "ImageLabel", {
                                BackgroundTransparency = 1,
                                Size = UDim2.new(1, -12, 1, -12),
                                Position = UDim2.fromOffset(6, 6),
                                Image = mUrl,
                                ScaleType = Enum.ScaleType.Fit,
                                ImageTransparency = 0.05,
                        })
                else
                        label(hero, {
                                Text = "TIER " .. e.tier,
                                Font = Enum.Font.GothamBlack,
                                TextSize = 26,
                                TextColor3 = e.color,
                                Size = UDim2.new(1, 0, 1, 0),
                                TextXAlignment = Enum.TextXAlignment.Center,
                                TextYAlignment = Enum.TextYAlignment.Center,
                        })
                end
                local tierPill = mk(hero, "Frame", {
                        BackgroundColor3 = e.color:Lerp(B.card2, 0.55),
                        AnchorPoint = Vector2.new(1, 0),
                        Position = UDim2.new(1, -10, 0, 8),
                        Size = UDim2.fromOffset(64, 16),
                        ZIndex = 3,
                })
                crn(tierPill, 5)
                label(tierPill, {
                        Text = "TIER " .. e.tier,
                        Font = Enum.Font.GothamBold,
                        TextSize = 8,
                        TextColor3 = e.color,
                        Size = UDim2.new(1, 0, 1, 0),
                        TextXAlignment = Enum.TextXAlignment.Center,
                        TextYAlignment = Enum.TextYAlignment.Center,
                })
                miniRow(body, "Catalog price", fmtPrice(e.price), 1)
                miniRow(body, "Car ID", e.slug and e.slug or "UNKNOWN", 2)
                if e.engine then
                        miniRow(body, "Engine", e.engine, 3)
                end
                if e.weight then
                        miniRow(body, "Junk weight", string.format("%.3f", e.weight), 4)
                end
                miniRow(body, "Distance", fmtDist(e.dist), 5)
                miniRow(body, "Status", e.status .. (e.reason ~= "" and ("  ·  " .. e.reason) or ""), 6)
                miniRow(body, "Location", e.yard and "Junkyard listing" or (e.owned and "Player garage" or "Open world"), 7)
                if e.root and e.root.Parent then
                        textButton(body, "TELEPORT TO VEHICLE", 20, function()
                                closeModal()
                                teleportTo(e)
                        end, "primary")
                        label(body, {
                                Text = "Teleport pivots your character above the vehicle with velocity zeroed to resist rubberbanding.",
                                TextSize = 8,
                                TextColor3 = B.dim,
                                LayoutOrder = 21,
                                Size = UDim2.new(1, 0, 0, 24),
                                TextWrapped = true,
                                TextYAlignment = Enum.TextYAlignment.Top,
                        })
                else
                        emptyState(body, "No root part — teleport unavailable for this vehicle.", 20)
                end
        end)
end

-- notifications modal
function openNotificationsModal()
        openModal("Notifications", function(body)
                if #Notifications == 0 then
                        emptyState(body, "No notifications yet. Discoveries and system events appear here.", 1)
                        return
                end
                for i, n in ipairs(Notifications) do
                        local f = mk(body, "Frame", {
                                BackgroundColor3 = B.card,
                                BackgroundTransparency = 0.2,
                                Size = UDim2.new(1, 0, 0, 46),
                                LayoutOrder = i,
                        })
                        crn(f, 10)
                        strk(f, B.line, 1, 0.15)
                        label(f, {
                                Text = n.title,
                                Font = Enum.Font.GothamBold,
                                TextSize = 9,
                                Position = UDim2.fromOffset(0, 2),
                                Size = UDim2.new(1, -70, 0, 11),
                                TextTruncate = Enum.TextTruncate.AtEnd,
                        })
                        label(f, {
                                Text = n.detail,
                                TextSize = 8,
                                TextColor3 = B.dim,
                                Position = UDim2.fromOffset(0, 16),
                                Size = UDim2.new(1, 0, 0, 10),
                                TextTruncate = Enum.TextTruncate.AtEnd,
                        })
                        label(f, {
                                Text = string.upper(n.kind) .. " · " .. n.time,
                                TextSize = 7,
                                TextColor3 = T.A2,
                                AnchorPoint = Vector2.new(1, 0),
                                Position = UDim2.new(1, 0, 0, 3),
                                Size = UDim2.fromOffset(70, 9),
                                TextXAlignment = Enum.TextXAlignment.Right,
                                TextTruncate = Enum.TextTruncate.AtEnd,
                        })
                end
        end)
end

-- toasts (3s lifetime, fade out)
local toastSeq = 0
function toast(title, sub)
        if not Config.notifications then return end
        if not (ToastArea and ToastArea.Parent) then return end
        toastSeq = toastSeq + 1
        local t = mk(ToastArea, "Frame", {
                BackgroundColor3 = Color3.fromRGB(16, 29, 44),
                BackgroundTransparency = 0.15,
                Size = UDim2.new(1, 0, 0, 34),
                LayoutOrder = toastSeq,
        })
        crn(t, 10)
        strk(t, T.AS, 1, 0.35)
        local l1 = label(t, {
                Text = title,
                Font = Enum.Font.GothamBold,
                TextSize = 9,
                Position = UDim2.fromOffset(8, 5),
                Size = UDim2.new(1, -16, 0, 11),
                TextTruncate = Enum.TextTruncate.AtEnd,
        })
        local l2 = label(t, {
                Text = (sub or "") .. "  ·  " .. nowHM(),
                TextSize = 8,
                TextColor3 = B.dim,
                Position = UDim2.fromOffset(8, 19),
                Size = UDim2.new(1, -16, 0, 10),
                TextTruncate = Enum.TextTruncate.AtEnd,
        })
        task.delay(2.7, function()
                if not Alive or not t.Parent then return end
                local tw = TweenService:Create(t, TweenInfo.new(0.3), { BackgroundTransparency = 1 })
                TweenService:Create(l1, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
                TweenService:Create(l2, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
                tw:Play()
                tw.Completed:Connect(function() t:Destroy() end)
        end)
end

--═════════════════════════════════════════════════════════════════════════
-- 15 · TOOL + KEYBINDS
--═════════════════════════════════════════════════════════════════════════
local function createHubTool()
        pcall(function()
                local backpack = LP:FindFirstChildOfClass("Backpack")
                if not backpack then return end
                -- remove older builds' tools so exactly one icon stays
                for _, old in ipairs({ "ZENX Hub", "ZENX Pad", "ZENX Phone" }) do
                        local ex = backpack:FindFirstChild(old)
                        if ex then ex:Destroy() end
                end
                local tool = Instance.new("Tool")
                tool.Name = "ZENX Hub"
                tool.RequiresHandle = false
                tool.CanBeDropped = false
                tool.Activated:Connect(function() togglePhone() end)
                tool.Parent = backpack
        end)
end

-- recreate the tool on respawn (0.5s delay)
bind(LP.CharacterAdded, function()
        task.delay(0.5, createHubTool)
end)

-- keybinds: P toggles the hub, Escape hides it (modal first)
bind(UserInputService.InputBegan, function(io, gp)
        if io.KeyCode == Enum.KeyCode.P and not gp then
                togglePhone()
        elseif io.KeyCode == Enum.KeyCode.Escape then
                if ModalBackdrop.Visible then
                        closeModal()
                elseif padOpen then
                        setPhone(false)
                end
        end
end)

--═════════════════════════════════════════════════════════════════════════
-- 16 · BACKGROUND LOOPS (all pcall-wrapped)
--═════════════════════════════════════════════════════════════════════════
-- clock (30s)
task.spawn(function()
        while Alive do
                pcall(updateClock)
                task.wait(30)
        end
end)

-- live refresh (4s while the hub is open; skips re-render while typing)
task.spawn(function()
        while Alive do
                task.wait(4)
                pcall(function()
                        if padOpen and Root.Parent then
                                refreshData()
                                local typing = false
                                pcall(function() typing = (UserInputService:GetFocusedTextBox() ~= nil) end)
                                if not typing then
                                        rebuildPage(currentPage)
                                end
                        end
                end)
        end
end)

-- ESP render loop (config update rate, 0.2s - 5s)
task.spawn(function()
        while Alive do
                local w = 1
                pcall(function() w = math.clamp(Config.updateRate, 0.2, 5) end)
                task.wait(w)
                pcall(renderESP)
        end
end)

-- live registration / unregistration of models
bind(Workspace.DescendantAdded, function(inst)
        task.defer(tryRegister, inst)
end)
bind(Workspace.DescendantRemoving, function(inst)
        local e = Tracked[inst]
        if e then
                Tracked[inst] = nil
                SeenModels[inst] = nil
                destroyESP(e)
        end
end)

--═════════════════════════════════════════════════════════════════════════
-- 17 · STARTUP
--═════════════════════════════════════════════════════════════════════════
updateClock()

-- initial full scan (capped for large maps)
pcall(function()
        local all = Workspace:GetDescendants()
        local n = #all
        if n > 80000 then n = 80000 end
        for i = 1, n do
                local inst = all[i]
                if inst:IsA("Model") and not Tracked[inst] and not isPlayerCharacter(inst) then
                        if isVehicleModel(inst) then
                                local root = getRoot(inst)
                                if root then
                                        local entry = makeEntry(inst, identifyVehicle(inst))
                                        entry.root = root
                                        Tracked[inst] = entry
                                end
                        end
                end
        end
end)

pcall(refreshData)
pushNotification("ZENX Hub started", "Live workspace monitoring active", "System")
showPage("dashboard")
setPhone(true)
createHubTool()

task.delay(1.0, function()
        toast("ZENX Hub ready", "Press P or activate the tool to toggle")
end)

print(("[ZENX Hub] loaded · script-hub window %dx%d · %d vehicles tracked · %d junkyard grades · %d garage grades · artwork %s · press P to toggle")
        :format(padW, padH, Stats.tracked, #YARD_GRADES, #GARAGE_GRADES, tostring(Config.vehicleImages ~= false)))





