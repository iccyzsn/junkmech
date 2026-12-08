--════════════════════════════════════════════════════════════════════════
-- car_esp_v12.luau
-- game: [UPD] Junk Mechanics | PlaceId 70435795041539
--
-- v12 PATCH
--   * ESP labels: TextService-measured auto-sizing (no more clipped wrapped text)
--   * ESP labels: RichText — tier badge and price colored, name bold, base color stays readable
--   * ESP labels: distance-based scale, slider in Display tab
--   * ESP labels: optional speed readout (sps), useful on moving junk
--   * ESP labels: no more leading "  |  " when only distance is enabled
--   * Highlight: Fill slider, AlwaysOnTop / Occluded toggle
--   * Boot: destroys stale ZenX_ESP_Label / ZenX_ESP_HL from prior runs
--   * Teleport: Nearest button, Refresh button, scan timestamp
--   * Deals: Refresh button, scan timestamp, distance precomputed once per candidate
--   * isTabVisible: robust against WindUI tab API drift — defaults to true so refreshes always run
--   * Config: v12, migrates v11 + v10 configs, new keys default cleanly
--   * DEFAULTS and S aligned (no more drift between reset and load)
--════════════════════════════════════════════════════════════════════════

local Players      = game:GetService("Players")
local RS           = game:GetService("ReplicatedStorage")
local RunService   = game:GetService("RunService")
local UIS          = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local WS           = game:GetService("Workspace")
local Lighting     = game:GetService("Lighting")
local HttpService  = game:GetService("HttpService")
local ContentProvider = game:GetService("ContentProvider")
local GuiService   = game:GetService("GuiService")
local TextService  = game:GetService("TextService")
local CollectionService = game:GetService("CollectionService")

local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")

local VEC_ABOVE  = Vector3.new(0, 3, 0)
local VEC_CENTER = Vector3.zero

local function hex(c)
    return string.format("%02X%02X%02X",
        math.clamp(math.floor(c.R * 255 + 0.5), 0, 255),
        math.clamp(math.floor(c.G * 255 + 0.5), 0, 255),
        math.clamp(math.floor(c.B * 255 + 0.5), 0, 255))
end

local function stripRich(text)
    return (tostring(text):gsub("<[^>]+>", ""))
end

local function measureLabel(text, size, maxWidth)
    local plain = stripRich(text)
    local ok, bounds = pcall(function()
        return TextService:GetTextSize(plain, size, Enum.Font.GothamSemibold,
            Vector2.new(maxWidth, 4096))
    end)
    if ok and typeof(bounds) == "Vector2" then return bounds end
    return Vector2.new(maxWidth, size * 2)
end

-- Boot cleanup: destroy stale ZenX ESP GUI objects from a prior run.
for _, obj in ipairs(PG:GetDescendants()) do
    if obj:IsA("BillboardGui") and obj.Name == "ZenX_ESP_Label" then obj:Destroy() end
    if obj:IsA("Highlight")    and obj.Name == "ZenX_ESP_HL"    then obj:Destroy() end
end

--════════════════════════════════════════════════════════════════════════
-- CATALOG (unchanged image ids)
--════════════════════════════════════════════════════════════════════════
local CATALOG = {
    ["volkswald-bite-classic"]={name="Volkswald Bite Classic",tier=1,price=8500,image=90490327688239},
    ["chevy"]={name="Chevlon Sparc",tier=1,price=9000,image=114725225189613},
    ["volkswagen-mk4"]={name="Volkswald Vetta MK4",tier=1,price=10500,image=120721031885487},
    ["expedition-2003"]={name="Falcon Experian",tier=1,price=12100,image=128795353878695},
    ["deep-warner"]={name="Deep Warner",tier=1,price=13500,image=125028876910625},
    ["civic"]={name="Hondo Civix",tier=1,price=14000,image=101341361938385},
    ["camry"]={name="Tonyoda Camrio",tier=1,price=16200,image=122779778427601},
    ["cobalt"]={name="Chevlon Cobble",tier=2,price=23400,image=76773315487829},
    ["audi"]={name="Avanti A4",tier=2,price=30500,image=86405409532989},
    ["bmw-320i"]={name="Bavari 320i",tier=2,price=37700,image=107687023500535},
    ["sabre-900"]={name="Sabre 900 Turbo",tier=2,price=42000,image=136862615150416},
    ["volkswagen-mk7"]={name="Volkswald Golfo GTI MK7",tier=2,price=45000,image=110517013441078},
    ["el-paso"]={name="Chevlon El Paso SS",tier=2,price=47000,image=109202376220597},
    ["civix-rk"]={name="Civix RK",tier=2,price=48500,image=128300538310608},
    ["cooper-s"]={name="Minton Club S",tier=2,price=48500,image=114964342762020},
    ["bmw-e36"]={name="Bavari 325 E36",tier=2,price=52700,image=107687023500535},
    ["mazda-miata-na"]={name="Mizdo Miato",tier=2,price=52700,image=127017023885050},
    ["rx8"]={name="Mizdo XR-8",tier=2,price=52700,image=112462250609828},
    ["hondo-integral"]={name="Hondo Integral",tier=2,price=55700,image=77162175573994},
    ["revolution"]={name="Revolution",tier=2,price=56500,image=90373620932824},
    ["subaru"]={name="Subari WRX",tier=3,price=60600,image=133330639153070},
    ["toyota-gr-corolla"]={name="Toyoda GR Corolo",tier=3,price=60600,image=133330639153070},
    ["ford"]={name="Falcon Foco RS",tier=3,price=75500,image=80578885100909},
    ["mustang"]={name="Falcon Stallion GT",tier=3,price=89000,image=140379527941138},
    ["falcon-f150"]={name="Falcon F-150 Thunderbolt",tier=3,price=98000,image=128068819350503},
    ["nissan"]={name="Nitson 350Z",tier=3,price=101800,image=87705668982270},
    ["toyota-supra-mk3"]={name="Tonyoda Supro",tier=3,price=101800,image=135316111916680},
    ["s2000"]={name="Hondo R2000",tier=3,price=104000,image=99128042638748},
    ["lexus-is350"]={name="Leksoh IZ 350",tier=3,price=105000,image=99021790384394},
    ["300-srt8"]={name="Crylon 300 S8",tier=3,price=113500,image=112022737036831},
    ["gro-juzge"]={name="GRO Juzge",tier=3,price=118000,image=136037308607490},
    ["camaro"]={name="Chevlon Camero SS",tier=3,price=125000,image=138218752807382},
    ["cadicol-bts-5"]={name="Cadicol BTS-5",tier=3,price=129000,image=90572839940947},
    ["dodge-charger"]={name="Bull Pursuit SRT 392",tier=3,price=135000,image=138858612554991},
    ["bavari-346-je"]={name="Bavari 346 Junk Edition",tier=3,price=150000,image=139220491744464},
    ["mercer-190i"]={name="Mercer 190i",tier=3,price=150000,image=115286006625327},
    ["bavaris-w2"]={name="Bavari W2",tier=3,price=175000,image=131882136824848},
    ["corbeta-s6"]={name="Chevlon Corbeta S6",tier=4,price=167500,image=120149052347040},
    ["phoenix-firehawk"]={name="Phoenix Firehawk",tier=4,price=167500,image=131209001207433},
    ["aston-2018"]={name="Anto Marto",tier=4,price=196000,image=93902148470398},
    ["cobra-apt"]={name="Falcon Stallion Cobra APT",tier=4,price=215000,image=78033835513973},
    ["bmw"]={name="Bavari W4",tier=4,price=250000,image=123995069764888},
    ["pursuit-1970"]={name="Bull Pursuit R/T '70",tier=4,price=250000,image=83764934305831},
    ["honda-nsx"]={name="Hondo NZX",tier=4,price=284500,image=132116860513348},
    ["dtx-777"]={name="DTX 777",tier=4,price=300000,image=92501644873753},
    ["hot-rod"]={name="Falcon Deuce Roadster",tier=4,price=302000,image=71791244441157},
    ["fury"]={name="Plymont Fury",tier=4,price=302000,image=113054415306370},
    ["avanti-rz-k8"]={name="Avanti RZ K8",tier=4,price=320000,image=139616388719745},
    ["mercer-m21"]={name="Mercer M21",tier=4,price=320000,image=106621834811084},
    ["mercedes-sl650"]={name="Mercer SL650",tier=4,price=320000,image=106621834811084},
    ["deep-stormclaw"]={name="Deep Stormclaw",tier=4,price=340700,image=139579316437198},
    ["nissan-gtr"]={name="Nitson GR-T",tier=4,price=394000,image=139657469813404},
    ["viper-2016"]={name="Vipz-16",tier=4,price=450000,image=121135002259948},
    ["camero-priest"]={name="Chevlon Camero Priest",tier=4,price=525000,image=106235580959089},
    ["mercedes"]={name="Mercer AMV TG-S",tier=5,price=619800,image=113460298631877},
    ["cobra-rt500"]={name="Falcon Stallion Cobra RT500",tier=5,price=705000,image=92990563806321},
    ["avanti-r8"]={name="Avanti R8",tier=5,price=728000,image=133483039634133},
    ["corbeta-sr1"]={name="Chevlon Corbeta SR1",tier=5,price=867500,image=108254214896588},
    ["bull-pursuit-hellhack"]={name="Bull Pursuit Hellhack",tier=5,price=920000,image=136767469997056},
    ["monarch-gxl"]={name="Mercer Monarch GXL",tier=5,price=930000,image=81750398967221},
    ["bullhorn-rt10"]={name="Bullhorn RT 10",tier=5,price=1000000,image=88970162627572},
    ["mclaren-570s"]={name="Loren 570Z",tier=5,price=1050000,image=81448200765568},
    ["ford-gt"]={name="Falcon TG",tier=5,price=1250000,image=134688016705810},
    ["deep-hellhack"]={name="Deep Hellhack",tier=5,price=1345000,image=138615923588938},
    ["leksoh-lpr"]={name="Leksoh LPR",tier=5,price=1380000,image=76119580352108},
    ["mclaren-765lt"]={name="Loren 765LZ",tier=5,price=1450000,image=75132880839815},
    ["cavaretti-512"]={name="Cavaretti Pelirogo 512",tier=5,price=1700000,image=128247491578221},
    ["ferdinand-119-cs"]={name="Ferdinand 119 CS",tier=5,price=2500000,image=112823647797388},
    ["ferdinand-119-rsr3"]={name="Ferdinand 119 RSR3",tier=5,price=2500000,image=98925939951317},
    ["mazda-787b"]={name="Mizdo 787B",tier=5,price=2500000,image=110988801766829},
    ["mosler-mt900"]={name="Mordell MT900",tier=5,price=2800000,image=127370703026610},
    ["pegaso-gallante"]={name="Pegaso Gallante SL",tier=5,price=3428000,image=102452484051524},
    ["pegaso-tornado-gro"]={name="Pegaso Tornado GRO",tier=5,price=3428000,image=119086739721154},
    ["mercer-tk-lt"]={name="Mercer TK-LT",tier=5,price=4500000,image=108914036625515},
}

local WEIGHTS = {}
pcall(function()
    local JD = require(RS.Shared.Data.Junk.Junkyards)
    for _, cfg in pairs(JD) do
        if type(cfg) == "table" and cfg.VehicleWeights then
            for vId, w in pairs(cfg.VehicleWeights) do WEIGHTS[vId] = w end
        end
    end
end)

local function norm(s) return (tostring(s):lower():gsub("[%s%-_%.]", "")) end
local SlugIndex, NameToSlug = {}, {}
for slug, info in pairs(CATALOG) do
    SlugIndex[slug] = info
    NameToSlug[norm(slug)] = slug
    NameToSlug[norm(info.name)] = slug
end

local TIER_COLOR = {
    [0]=Color3.fromRGB(160,160,160),
    [1]=Color3.fromRGB(220,220,220),
    [2]=Color3.fromRGB(140,255,180),
    [3]=Color3.fromRGB(120,220,255),
    [4]=Color3.fromRGB(210,150,255),
    [5]=Color3.fromRGB(255,200, 80),
}

--════════════════════════════════════════════════════════════════════════
-- SETTINGS + CONFIG
--════════════════════════════════════════════════════════════════════════
local S = {
    enabled           = true,
    tierFlags         = {true,true,true,true,true},
    showUnknown       = true,
    maxDist           = 2000,
    textSize          = 13,
    labelScale        = 0.82,
    showName          = true,
    showTier          = true,
    showPrice         = false,
    showDist          = true,
    showWeight        = false,
    showSpeed         = false,
    showDealEconomics = true,
    onlyStationary    = true,
    velocityThreshold = 2,
    settleTime        = 1.5,
    junkyardBoost     = true,
    maxVisibleLabels  = 12,
    labelPos          = "Above",
    nameFilter        = "",
    blurEnabled       = false,
    updateRate        = 0.1,
    accentIndex       = 1,
    highlightFill     = 0.06,
    depthMode         = "AlwaysOnTop",
    keybindUI         = Enum.KeyCode.RightShift,
    keybindESP        = Enum.KeyCode.Delete,
}

local DEFAULTS = {
    enabled = true, tierFlags = {true,true,true,true,true}, showUnknown = true,
    maxDist = 2000, textSize = 13, labelScale = 0.82,
    showName = true, showTier = true, showPrice = false, showDist = true,
    showWeight = false, showSpeed = false, showDealEconomics = true,
    onlyStationary = true, velocityThreshold = 2, settleTime = 1.5,
    junkyardBoost = true, maxVisibleLabels = 12, labelPos = "Above",
    nameFilter = "", blurEnabled = false, updateRate = 0.1, accentIndex = 1,
    highlightFill = 0.06, depthMode = "AlwaysOnTop",
    keybindUI = Enum.KeyCode.RightShift, keybindESP = Enum.KeyCode.Delete,
}

local CONFIG_VERSION = 12
local CONFIG_DIR  = "ZenX_CarESP_v12"
local CONFIG_FILE = CONFIG_DIR .. "/config.json"
local LEGACY_CONFIG_FILES = {
    "ZenX_CarESP_v11/config.json",
    "JMCarESP_v11/config.json",
    "JMCarESP_v10/config.json",
}
local HAS_FS = (type(writefile) == "function") and (type(readfile) == "function")
    and (type(makefolder) == "function")

local function keycodeFromName(name)
    if not name then return nil end
    for _, item in ipairs(Enum.KeyCode:GetEnumItems()) do
        if item.Name == name then return item end
    end
    return nil
end

local function loadConfig()
    if not HAS_FS then return end
    local ok, data = false, nil
    local configPaths = {CONFIG_FILE}
    for _, legacyPath in ipairs(LEGACY_CONFIG_FILES) do
        table.insert(configPaths, legacyPath)
    end
    for _, sourcePath in ipairs(configPaths) do
        ok, data = pcall(function()
            return HttpService:JSONDecode(readfile(sourcePath))
        end)
        if ok and type(data) == "table" then break end
        ok, data = false, nil
    end
    if not (ok and type(data) == "table") then return end

    local kcU, kcE = keycodeFromName(data.keybindUI), keycodeFromName(data.keybindESP)
    if kcU then S.keybindUI = kcU end
    if kcE then S.keybindESP = kcE end

    if type(data.tierFlags) == "table" and #data.tierFlags == 5 then
        for i = 1, 5 do S.tierFlags[i] = data.tierFlags[i] and true or false end
    end

    local numbers = {maxDist=1,textSize=1,labelScale=1,velocityThreshold=1,settleTime=1,
        maxVisibleLabels=1,updateRate=1,accentIndex=1,highlightFill=1}
    for k in pairs(numbers) do
        if type(data[k]) == "number" then S[k] = data[k] end
    end

    for _, k in ipairs({"enabled","showUnknown","showName","showTier","showPrice",
        "showDist","showWeight","showSpeed","showDealEconomics","onlyStationary",
        "junkyardBoost","blurEnabled"}) do
        if type(data[k]) == "boolean" then S[k] = data[k] end
    end

    if data.labelPos == "Above" or data.labelPos == "Center" then S.labelPos = data.labelPos end
    if data.depthMode == "Above" or data.depthMode == "Occluded" then
        S.depthMode = data.depthMode
    elseif data.depthMode == "AlwaysOnTop" then
        S.depthMode = "AlwaysOnTop"
    end
    if type(data.nameFilter) == "string" then S.nameFilter = data.nameFilter end

    -- Clamp hostile values that could break the render loop
    S.maxDist = math.clamp(S.maxDist, 50, 5000)
    S.textSize = math.clamp(math.floor(S.textSize), 8, 24)
    S.labelScale = math.clamp(S.labelScale, 0.5, 1.0)
    S.maxVisibleLabels = math.clamp(math.floor(S.maxVisibleLabels), 1, 30)
    S.updateRate = math.clamp(S.updateRate, 0.05, 0.3)
    S.highlightFill = math.clamp(S.highlightFill, 0, 0.5)
end
loadConfig()

local function configSnapshot()
    return {
        version = CONFIG_VERSION,
        enabled = S.enabled, tierFlags = S.tierFlags, showUnknown = S.showUnknown,
        maxDist = S.maxDist, textSize = S.textSize, labelScale = S.labelScale,
        showName = S.showName, showTier = S.showTier, showPrice = S.showPrice,
        showDist = S.showDist, showWeight = S.showWeight, showSpeed = S.showSpeed,
        showDealEconomics = S.showDealEconomics, onlyStationary = S.onlyStationary,
        velocityThreshold = S.velocityThreshold, settleTime = S.settleTime,
        junkyardBoost = S.junkyardBoost, maxVisibleLabels = S.maxVisibleLabels,
        labelPos = S.labelPos, nameFilter = S.nameFilter, blurEnabled = S.blurEnabled,
        updateRate = S.updateRate, accentIndex = S.accentIndex,
        highlightFill = S.highlightFill, depthMode = S.depthMode,
        keybindUI = S.keybindUI.Name, keybindESP = S.keybindESP.Name,
    }
end

local lastSavedConfigFingerprint = nil
local function saveConfig()
    if not HAS_FS then return false end
    local ok, encoded = pcall(function()
        return HttpService:JSONEncode(configSnapshot())
    end)
    if not ok then return false end
    local writeOk = pcall(function()
        local folderReady = false
        if type(isfolder) == "function" then
            local folderOk, exists = pcall(isfolder, CONFIG_DIR)
            folderReady = folderOk and exists == true
        end
        if not folderReady then pcall(makefolder, CONFIG_DIR) end
        writefile(CONFIG_FILE, encoded)
    end)
    if writeOk then lastSavedConfigFingerprint = encoded end
    return writeOk
end

task.spawn(function()
    task.wait(2)
    while true do
        task.wait(2)
        if HAS_FS then
            local ok, encoded = pcall(function()
                return HttpService:JSONEncode(configSnapshot())
            end)
            if ok and encoded ~= lastSavedConfigFingerprint then
                saveConfig()
            end
        end
    end
end)

--════════════════════════════════════════════════════════════════════════
-- IDENTIFY
--════════════════════════════════════════════════════════════════════════
local function identifyVehicle(model)
    for _, key in ipairs({"CarId","Slug","Type","Id","VehicleId","Model","Car","Name","Vehicle"}) do
        local v = model:GetAttribute(key)
        if type(v) == "string" then
            local s = SlugIndex[v] and v or NameToSlug[norm(v)]
            if s then return s end
        end
    end
    for _, desc in ipairs(model:GetDescendants()) do
        if desc:IsA("StringValue") or desc:IsA("ObjectValue") then
            local val = desc.Value
            local s
            if type(val) == "string" then
                s = SlugIndex[val] and val or NameToSlug[norm(val)]
            elseif typeof(val) == "Instance" then
                s = SlugIndex[val.Name] and val.Name or NameToSlug[norm(val.Name)]
            end
            if s then return s end
        end
    end
    local n = norm(model.Name)
    if NameToSlug[n] then return NameToSlug[n] end
    local bestSlug, bestLen = nil, 0
    for slug, info in pairs(SlugIndex) do
        local ns, nn = norm(slug), norm(info.name)
        if #ns > bestLen and n:find(ns, 1, true) then bestSlug, bestLen = slug, #ns end
        if #nn > bestLen and n:find(nn, 1, true) then bestSlug, bestLen = slug, #nn end
    end
    return bestSlug
end

local function getVehicleModel(inst)
    if inst:IsA("VehicleSeat") then
        local p = inst.Parent
        while p and p ~= WS do
            if p:IsA("Model") then return p end
            p = p.Parent
        end
    end
    if inst:IsA("Model") then
        if inst:FindFirstChildWhichIsA("VehicleSeat", true) then return inst end
        if inst:FindFirstChild("DriveSeat") then return inst end
        local pr = inst:FindFirstChildWhichIsA("ProximityPrompt", true)
        if pr then
            local at = pr.ActionText:lower()
            if at:find("drive") or at:find("enter") then return inst end
        end
        local n = norm(inst.Name)
        if NameToSlug[n] then return inst end
        for slug, info in pairs(SlugIndex) do
            if n:find(norm(slug), 1, true) or n:find(norm(info.name), 1, true) then return inst end
        end
    end
    return nil
end

local function isPlayerCharacter(model)
    if model == LP.Character then return true end
    return Players:GetPlayerFromCharacter(model) ~= nil
end

local JUNKYARD_KEYS = {"yard","junkyard","spawn","lot","dealer","stock","inventory","forsale","auction"}
local function isInJunkyard(model)
    local p, steps = model.Parent, 0
    while p and p ~= WS and steps < 6 do
        local pn = p.Name:lower()
        for _, kw in ipairs(JUNKYARD_KEYS) do if pn:find(kw) then return true end end
        if p:GetAttribute("Junkyard") == true or p:GetAttribute("ForSale") == true or p:GetAttribute("Buyable") == true then
            return true
        end
        p = p.Parent; steps = steps + 1
    end
    for _, key in ipairs({"ForSale","Buyable","Junkyard","Stock"}) do
        if model:GetAttribute(key) == true then return true end
    end
    local price = model:GetAttribute("Price") or model:GetAttribute("ForSalePrice")
    if type(price) == "number" and price > 0 then return true end
    return false
end

--════════════════════════════════════════════════════════════════════════
-- TRACKER
--════════════════════════════════════════════════════════════════════════
local tracked = {}

local function makeEntry(model, slug)
    local info, tier
    if slug and SlugIndex[slug] then
        info, tier = SlugIndex[slug], SlugIndex[slug].tier
    else
        info, tier = {name = "Unknown Car", price = 0, image = nil}, 0
    end

    local root = model.PrimaryPart
    if not (root and root:IsA("BasePart")) then
        local driveSeat = model:FindFirstChild("DriveSeat")
        if driveSeat and driveSeat:IsA("BasePart") then
            root = driveSeat
        else
            root = model:FindFirstChildWhichIsA("BasePart", true)
        end
    end
    local seat = model:FindFirstChildWhichIsA("VehicleSeat", true) or model:FindFirstChildWhichIsA("Seat", true)

    return {
        model = model, slug = slug, tier = tier,
        name = info.name, price = info.price, image = info.image,
        color = TIER_COLOR[tier] or TIER_COLOR[0], weight = WEIGHTS[slug],
        root = root, seat = seat,
        yard = nil, yardAt = 0, lastMoveTime = 0,
        hl = nil, bb = nil, lbl = nil, labelEdge = nil,
        _visible = false, _buyable = false, _reason = "",
        _dist = 0, _speed = 0, _lastTextSize = 0,
        lastText = "", _dealEconomicsCache = nil,
    }
end

local function hideEntry(e)
    if not e._visible then return end
    e._visible = false
    if e.hl then
        e.hl.OutlineTransparency = 1
        e.hl.FillTransparency = 1
    end
    if e.bb then e.bb.Enabled = false end
end

local function unregister(model)
    local e = tracked[model]
    if e then
        if e.hl then e.hl:Destroy() end
        if e.bb then e.bb:Destroy() end
        tracked[model] = nil
    end
end

local function tryRegister(inst)
    local model = getVehicleModel(inst)
    if not model or tracked[model] or isPlayerCharacter(model) then return end
    tracked[model] = makeEntry(model, identifyVehicle(model))
end

for _, inst in ipairs(WS:GetDescendants()) do
    if inst:IsA("Model") or inst:IsA("Seat") or inst:IsA("VehicleSeat") then
        tryRegister(inst)
    end
end
WS.DescendantAdded:Connect(function(inst)
    if inst:IsA("Model") or inst:IsA("Seat") or inst:IsA("VehicleSeat") then
        task.defer(tryRegister, inst)
    end
end)
WS.DescendantRemoving:Connect(function(inst)
    if tracked[inst] then unregister(inst) end
end)

--════════════════════════════════════════════════════════════════════════
-- BUYABLE
--════════════════════════════════════════════════════════════════════════
local function isBuyable(model, e, now)
    if e.yard == nil or (now - e.yardAt) > 5 then
        e.yard = isInJunkyard(model)
        e.yardAt = now
    end
    if S.junkyardBoost and e.yard then return true, "yard" end

    local seat = e.seat
    if seat and seat.Parent then
        local occ = seat.Occupant
        if occ then
            local plr = occ.Parent and Players:GetPlayerFromCharacter(occ.Parent)
            return false, (plr and plr.Name) or "occupied"
        end
    end

    local root = e.root
    if root and root.Parent then
        local v = root.AssemblyLinearVelocity.Magnitude
        if v > S.velocityThreshold then
            e.lastMoveTime = now
            return false, "moving"
        end
    end
    if now - e.lastMoveTime < S.settleTime then return false, "settling" end
    return true, "parked"
end

--════════════════════════════════════════════════════════════════════════
-- RENDER HELPERS
--════════════════════════════════════════════════════════════════════════
local COLOR_INACTIVE = Color3.fromRGB(90, 90, 90)
local COLOR_DIMTEXT  = Color3.fromRGB(140, 155, 146)

local function fmtDist(d)
    if d >= 1000 then return ("%.2fkm"):format(d / 1000) end
    return ("%dm"):format(math.floor(d))
end

local function fmtPrice(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1,1) == "," then out = out:sub(2) end
    return "$" .. out
end

local function ensureLabel(e)
    if e.bb then return end
    local bb = Instance.new("BillboardGui")
    bb.Name = "ZenX_ESP_Label"
    bb.Size = UDim2.fromOffset(320, 40)
    bb.AlwaysOnTop = true
    bb.MaxDistance = S.maxDist
    bb.LightInfluence = 0
    bb.StudsOffset = VEC_ABOVE
    bb.Adornee = e.model
    bb.Parent = PG

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.fromScale(1, 1)
    lbl.BackgroundColor3 = Color3.fromRGB(12, 14, 15)
    lbl.BackgroundTransparency = 0.20
    lbl.BorderSizePixel = 0
    lbl.TextStrokeTransparency = 0.48
    lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
    lbl.TextTruncate = Enum.TextTruncate.None
    lbl.TextWrapped = true
    lbl.RichText = true
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextYAlignment = Enum.TextYAlignment.Center
    lbl.Font = Enum.Font.GothamSemibold
    lbl.TextSize = 13
    lbl.TextColor3 = Color3.fromRGB(246, 248, 247)
    lbl.Parent = bb

    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 9)
    c.Parent = lbl

    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 10)
    pad.PaddingRight = UDim.new(0, 10)
    pad.PaddingTop = UDim.new(0, 3)
    pad.PaddingBottom = UDim.new(0, 3)
    pad.Parent = lbl

    local edge = Instance.new("UIStroke")
    edge.Color = Color3.fromRGB(70, 232, 205)
    edge.Thickness = 1.15
    edge.Transparency = 0.42
    edge.Parent = lbl

    local bgGradient = Instance.new("UIGradient")
    bgGradient.Color = ColorSequence.new(
        Color3.fromRGB(24, 22, 22),
        Color3.fromRGB(9, 13, 13)
    )
    bgGradient.Rotation = 90
    bgGradient.Parent = lbl

    e.bb, e.lbl, e.labelEdge = bb, lbl, edge
    e._lastTextSize = 0
end

local function ensureHighlight(e)
    if e.hl then return end
    local hl = Instance.new("Highlight")
    hl.Name = "ZenX_ESP_HL"
    hl.Adornee = e.model
    hl.FillTransparency = 1
    hl.OutlineTransparency = 1
    hl.DepthMode = S.depthMode == "Occluded"
        and Enum.HighlightDepthMode.Occluded
        or Enum.HighlightDepthMode.AlwaysOnTop
    hl.Parent = PG
    e.hl = hl
end

local visibleList, textParts = {}, {}
local DealEconomicsSuffix = nil

local function buildText(e)
    table.clear(textParts)
    local parts = textParts

    if S.showName then
        parts[#parts+1] = ("<b>%s</b>"):format(e.name)
    end
    if S.showTier then
        local tier = e.tier > 0 and tostring(e.tier) or "?"
        local tc = TIER_COLOR[e.tier] or TIER_COLOR[0]
        parts[#parts+1] = ("<font color=\"#%s\">[T%s]</font>"):format(hex(tc), tier)
    end
    if S.showPrice and e.price > 0 then
        parts[#parts+1] = ("<font color=\"#FFD060\">%s</font>"):format(fmtPrice(e.price))
    end
    if S.showWeight and e.weight then
        parts[#parts+1] = ("W:%.3f"):format(e.weight)
    end
    if S.showSpeed and (e._speed or 0) > 0.5 then
        parts[#parts+1] = ("<font color=\"#7FE8FF\">%.0f sps</font>"):format(e._speed)
    end
    if e._buyable == false and e._reason ~= "" then
        parts[#parts+1] = ("<font color=\"#B0B0B0\">(%s)</font>"):format(e._reason)
    end

    local text = table.concat(parts, "  ")

    if S.showDist then
        local d = ("<font color=\"#A0A8A4\">%s</font>"):format(fmtDist(e._dist))
        text = (#text > 0) and (text .. "  " .. d) or d
    end
    if S.showDealEconomics and DealEconomicsSuffix then
        local ok, suffix = pcall(DealEconomicsSuffix, e)
        if ok and type(suffix) == "string" and suffix ~= "" then
            text = text .. "  <font color=\"#00E5A0\">" .. suffix .. "</font>"
        end
    end
    return text
end

--════════════════════════════════════════════════════════════════════════
-- v12 UI + READ-ONLY ANALYTICS
--════════════════════════════════════════════════════════════════════════
local ACCENTS = {
    {name = "ZenX",    a = Color3.fromRGB(70, 232, 205), b = Color3.fromRGB(255, 139, 91)},
    {name = "Ember",   a = Color3.fromRGB(255, 105, 58), b = Color3.fromRGB(190, 62, 34)},
    {name = "Forest",  a = Color3.fromRGB(0, 229, 160), b = Color3.fromRGB(0, 145, 105)},
    {name = "Nebula",  a = Color3.fromRGB(180, 100, 255), b = Color3.fromRGB(255, 100, 200)},
    {name = "Ocean",   a = Color3.fromRGB(60, 180, 255), b = Color3.fromRGB(100, 220, 255)},
    {name = "Emerald", a = Color3.fromRGB(40, 230, 120), b = Color3.fromRGB(160, 220, 40)},
    {name = "Crimson", a = Color3.fromRGB(255, 80, 100), b = Color3.fromRGB(255, 130, 180)},
}

local camera = WS.CurrentCamera
local viewX = (camera and camera.ViewportSize.X) or 1280
local viewY = (camera and camera.ViewportSize.Y) or 720
local IS_MOBILE = UIS.TouchEnabled or viewX < 700
local insetTopY, insetBottomY, insetLeftX, insetRightX = 0, 0, 0, 0
pcall(function()
    local topLeft, bottomRight = GuiService:GetGuiInset()
    insetTopY, insetBottomY = topLeft.Y, bottomRight.Y
    insetLeftX, insetRightX = topLeft.X, bottomRight.X
end)
local safeW = math.max(300, viewX - insetLeftX - insetRightX - 24)
local safeH = math.max(300, viewY - insetTopY - insetBottomY - 24)
local MOBILE_PORTRAIT = IS_MOBILE and viewY > viewX
local WIN_W = IS_MOBILE
    and math.min(safeW, math.floor(safeW * (MOBILE_PORTRAIT and 0.93 or 0.89)))
    or math.min(safeW, math.max(620, math.floor(safeW * 0.76)))
local WIN_H = IS_MOBILE
    and math.min(safeH, math.max(MOBILE_PORTRAIT and 360 or 270,
        math.floor(safeH * (MOBILE_PORTRAIT and 0.65 or 0.58))))
    or math.min(safeH, math.max(520, math.floor(safeH * 0.76)))
local MOBILE_SIDE_W = math.clamp(math.floor(WIN_W * 0.15), 58, 150)

local function findPath(root, path)
    local current = root
    for _, name in ipairs(path) do
        if not current then return nil end
        local ok, child = pcall(function()
            return current:FindFirstChild(name) or current:WaitForChild(name, 5)
        end)
        if not ok then return nil end
        current = child
    end
    return current
end

local function requirePath(root, path)
    local module = findPath(root, path)
    if not (module and module:IsA("ModuleScript")) then return nil end
    local ok, result = pcall(require, module)
    if ok then return result end
    return nil
end

local WindUI = nil
local windOk, windResult = pcall(function()
    local localModule = script and script.Parent and script.Parent:FindFirstChild("WindUI")
    if localModule and localModule:IsA("ModuleScript") then
        return require(localModule)
    end
    local compiler = loadstring
    assert(type(compiler) == "function", "loadstring is unavailable in this runtime")
    local urls = {
        "https://github.com/Footagesus/WindUI/releases/download/1.6.66/main.lua",
        "https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua",
    }
    local lastError = "No WindUI source was returned"
    for _, url in ipairs(urls) do
        local httpOk, source = pcall(function() return game:HttpGet(url) end)
        if httpOk and type(source) == "string" and #source > 1000 then
            local compileOk, chunk = pcall(compiler, source)
            if compileOk and type(chunk) == "function" then
                local runOk, result = pcall(chunk)
                if runOk and type(result) == "table" then
                    return result
                end
                lastError = tostring(result)
            else
                lastError = tostring(chunk)
            end
        else
            lastError = tostring(source)
        end
    end
    error(lastError)
end)
if windOk then
    WindUI = windResult
else
    warn("ZenX: WindUI could not be loaded: " .. tostring(windResult))
end

local function toast(message)
    if WindUI and type(WindUI.Notify) == "function" then
        pcall(function()
            WindUI:Notify({
                Title = "ZenX · Junk Mechanics",
                Content = tostring(message),
                Icon = "car-front",
                Duration = 2.5,
            })
        end)
    else
        warn("ZenX: " .. tostring(message))
    end
end

local oldBlur = Lighting:FindFirstChild("JMCarESPBlur")
if oldBlur then oldBlur:Destroy() end
local blur = Instance.new("BlurEffect")
blur.Name = "JMCarESPBlur"
blur.Size = 12
blur.Enabled = false
blur.Parent = Lighting

local AnalyticsShared = findPath(RS, {"Shared"})
local AnalyticsGameData = AnalyticsShared and findPath(AnalyticsShared, {"Data"})
local AnalyticsClient = findPath(RS, {"Client"})
local VehicleData = AnalyticsGameData and requirePath(AnalyticsGameData, {"Vehicles", "Data"}) or nil
local Pricing = AnalyticsGameData and requirePath(AnalyticsGameData, {"Vehicles", "Pricing"}) or nil
local CarPartsData = AnalyticsGameData and requirePath(AnalyticsGameData, {"CarParts", "Data"}) or nil
local GeneralData = AnalyticsGameData and requirePath(AnalyticsGameData, {"General", "Gen"}) or nil
local JunkConstants = AnalyticsGameData and requirePath(AnalyticsGameData, {"Junk", "Constants"}) or nil
local Networth = AnalyticsGameData and requirePath(AnalyticsGameData, {"Analytics", "Networth"}) or nil
local ProfileReplica = AnalyticsClient and requirePath(AnalyticsClient, {"Services", "ProfileReplica"}) or nil

local function getProfile()
    if type(ProfileReplica) ~= "table" then return nil end
    local replica = rawget(ProfileReplica, "_replica")
    if type(replica) == "table" and type(replica.Data) == "table" then
        return replica.Data
    end
    local ok, snapshot = pcall(function()
        return ProfileReplica:GetSnapshot()
    end)
    if ok and type(snapshot) == "table" then return snapshot end
    return nil
end

local function getMoneyAtInit()
    local profile = getProfile()
    local economy = profile and profile.Economy
    return type(economy) == "table" and tonumber(economy.Money) or nil
end

local hubStats = {
    StartMoney = getMoneyAtInit(),
    StartTime = os.clock(),
    Bought = 0, Sold = 0, Spent = 0, Earned = 0,
    Repaired = 0, Wheels = 0, WheelSpent = 0, Painted = 0,
    LastCar = nil, LastProfit = nil, BestProfit = nil,
    Cycles = 0, CycleTime = 0, Errors = 0,
}

-- Inline analytics module (unchanged, working)
local INLINE_ANALYTICS_SOURCE = [====[
-- Junk Mechanics | Read-only dashboard analytics module
local Analytics = {}
local Ctx

local function safeNumber(value, fallback)
    local n = tonumber(value)
    if n == nil then return fallback or 0 end
    return n
end

local function safeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, result = pcall(fn, ...)
    if ok then return result end
    return nil
end

local function getProfile()
    if not Ctx or type(Ctx.GetProfile) ~= "function" then return nil end
    return safeCall(Ctx.GetProfile)
end

local function displayName(key)
    local data = Ctx.VehicleData and Ctx.VehicleData[key]
    if type(data) == "table" then
        return tostring(data.DisplayName or key)
    end
    return tostring(key or "Unknown")
end

local function storedValue(key, record)
    local pricing = Ctx.Pricing
    if type(pricing) == "table" and type(pricing.ComputeStoredValue) == "function" then
        local value = safeCall(pricing.ComputeStoredValue, key, record)
        if tonumber(value) then return tonumber(value) end
    end
    return nil
end

local function storedCondition(key, record)
    local pricing = Ctx.Pricing
    if type(pricing) == "table" and type(pricing.ComputeStoredCondition) == "function" then
        local value = safeCall(pricing.ComputeStoredCondition, key, record)
        if tonumber(value) then return tonumber(value) end
    end
    return nil
end

local function getGarageCapacity(profile)
    local general = Ctx.GeneralData
    local garageData = type(general) == "table" and general.Garages
    local slotData = type(garageData) == "table" and garageData.Slots
    if type(slotData) ~= "table" then return nil end
    local function slotCount(name)
        local info = slotData[name]
        return type(info) == "table" and safeNumber(info.Slots) or 0
    end
    local total = slotCount("Default")
    local garage = profile and profile.Garage
    local owned = type(garage) == "table" and garage.OwnedGarages
    if type(owned) == "table" then
        for key, value in pairs(owned) do
            local name = type(key) == "string" and key or value
            if type(name) == "string" and name ~= "Default" and value then
                total += slotCount(name)
            end
        end
    end
    return total > 0 and total or nil
end

local function buildGarage(profile)
    local garage = profile and profile.Garage
    local vehicles = type(garage) == "table" and garage.Vehicles
    local result = {}
    local count, totalValue, hasStoredValue = 0, 0, false
    if type(vehicles) == "table" then
        for id, record in pairs(vehicles) do
            if type(record) == "table" then
                count += 1
                local key = record.VehicleName
                local value = key and storedValue(key, record) or nil
                local condition = key and storedCondition(key, record) or nil
                if value then
                    totalValue += value
                    hasStoredValue = true
                end
                local partCount, missingParts, wornParts = 0, 0, 0
                if type(record.CarParts) == "table" then
                    for _, part in pairs(record.CarParts) do
                        if type(part) == "table" then
                            partCount += 1
                            if part.Variant == "" or part.Variant == nil then
                                missingParts += 1
                            elseif safeNumber(part.Wear) > 0 then
                                wornParts += 1
                            end
                        end
                    end
                end
                table.insert(result, {
                    id = tostring(id), key = key, name = displayName(key),
                    garage = type(record.Garage) == "string" and record.Garage or "Default",
                    storedValue = value, condition = condition,
                    partSlots = partCount, missingParts = missingParts, wornParts = wornParts,
                })
            end
        end
    end
    table.sort(result, function(a, b) return tostring(a.name) < tostring(b.name) end)
    return { count = count, capacity = getGarageCapacity(profile),
        estimatedStoredValue = hasStoredValue and totalValue or nil, vehicles = result }
end

local function buildInventory(profile)
    local inventory = profile and profile.Inventory
    local items = type(inventory) == "table" and inventory.CarParts
    local partData = Ctx.CarPartsData
    local groupingAvailable = type(partData) == "table" and type(partData.GetVariant) == "function"
    local result = { available = type(items) == "table", groupingAvailable = groupingAvailable,
        partCount = 0, partsBySlot = {}, items = {}, missingCount = 0, wornCount = 0, spareCount = 0 }
    if type(items) == "table" then
        for id, item in pairs(items) do
            if type(item) == "table" then
                result.partCount += 1
                local partName = tostring(item.PartName or "Unknown")
                local slot
                if groupingAvailable then
                    local variant = safeCall(partData.GetVariant, partName)
                    if type(variant) == "table" and type(variant.Group) == "string" then
                        slot = variant.Group
                    end
                    slot = slot or "Other"
                    result.partsBySlot[slot] = (result.partsBySlot[slot] or 0) + 1
                else
                    slot = "Unavailable"
                end
                table.insert(result.items, {id = tostring(id), partName = partName,
                    slot = slot, variant = item.Variant, wear = tonumber(item.Wear)})
            end
        end
    end
    result.spareCount = result.partCount
    local garage = profile and profile.Garage
    local vehicles = type(garage) == "table" and garage.Vehicles
    if type(vehicles) == "table" then
        for _, record in pairs(vehicles) do
            local slots = type(record) == "table" and record.CarParts
            if type(slots) == "table" then
                for _, part in pairs(slots) do
                    if type(part) == "table" then
                        if part.Variant == "" or part.Variant == nil then
                            result.missingCount += 1
                        elseif safeNumber(part.Wear) > 0 then
                            result.wornCount += 1
                        end
                    end
                end
            end
        end
    end
    return result
end

local function buildJunkyardCandidates()
    local collection = Ctx.CollectionService
    local workspace = Ctx.Workspace
    local constants = Ctx.JunkConstants or {}
    if not collection or not workspace then return {}, "Junkyard scanner unavailable" end
    if type(Ctx.Pricing) ~= "table" then return {}, "Pricing module unavailable" end
    if type(Ctx.VehicleData) ~= "table" then return {}, "VehicleData module unavailable" end
    local tag = constants.JunkVehicleTag or "JunkVehicle"
    local nameAttribute = constants.VehicleNameAttribute or "VehicleName"
    local priceAttribute = constants.PriceAttribute or "JunkPrice"
    local tierAttribute = constants.TierAttribute or "JunkTier"
    local candidates = {}
    local okTagged, tagged = pcall(collection.GetTagged, collection, tag)
    if not okTagged or type(tagged) ~= "table" then return {}, "Junkyard tag scan failed" end
    local root
    if type(Ctx.GetRoot) == "function" then root = safeCall(Ctx.GetRoot) end
    for _, model in ipairs(tagged) do
        local ok, candidate = pcall(function()
            if not model:IsA("Model") or not model:IsDescendantOf(workspace)
                or model:GetAttribute("VehicleSpawnLocked") == true then return nil end
            local key = model:GetAttribute(nameAttribute)
            local price = tonumber(model:GetAttribute(priceAttribute))
            local info = key and Ctx.VehicleData[key]
            if type(info) ~= "table" or not price or price <= 0 then return nil end
            local sell
            local pricing = Ctx.Pricing
            if type(pricing.ComputeSellPayout) == "function" then
                local value = safeCall(pricing.ComputeSellPayout, key, 1, 1)
                if tonumber(value) then sell = tonumber(value) end
            end
            if not sell then
                local base = safeNumber(info.Price)
                local profitRate = math.clamp(safeNumber(info.Profit), 0, 0.95)
                sell = math.floor(base * (1 + profitRate))
            end
            local position = model:GetPivot().Position
            local distance
            if root and root.Parent and root:IsA("BasePart") then
                distance = (position - root.Position).Magnitude
            end
            local tier = tonumber(model:GetAttribute(tierAttribute)) or safeNumber(info.Tier)
            local display = tostring(info.DisplayName or key)
            return {key = key, slug = key, name = display, price = price, tier = tier,
                estimatedSellValue = sell, estimatedProfit = sell - price,
                margin = (sell - price) / price, distance = distance, position = position,
                Model = model, model = model}
        end)
        if ok and candidate then table.insert(candidates, candidate) end
    end
    table.sort(candidates, function(a, b)
        if a.estimatedProfit ~= b.estimatedProfit then return a.estimatedProfit > b.estimatedProfit end
        if a.tier ~= b.tier then return a.tier > b.tier end
        if a.price ~= b.price then return a.price < b.price end
        return tostring(a.key) < tostring(b.key)
    end)
    return candidates, nil
end

local function buildStats()
    local source = Ctx.Stats or {}
    local keys = {"Bought","Sold","Spent","Earned","Errors","Repaired","Wheels","WheelSpent",
        "Painted","LastCar","LastProfit","BestProfit","Cycles","CycleTime","StartMoney","StartTime"}
    local result = {}
    for _, key in ipairs(keys) do
        result[string.lower(string.sub(key, 1, 1)) .. string.sub(key, 2)] = source[key]
    end
    return result
end

function Analytics.Init(context)
    assert(type(context) == "table", "Analytics.Init expects a context table")
    assert(type(context.GetProfile) == "function", "context.GetProfile is required")
    Ctx = context
end

function Analytics.GetCapabilities()
    local ctx = Ctx
    return {
        initialized = type(ctx) == "table",
        profile = type(ctx) == "table" and type(ctx.GetProfile) == "function",
        vehicleData = type(ctx) == "table" and type(ctx.VehicleData) == "table",
        pricing = type(ctx) == "table" and type(ctx.Pricing) == "table",
        networth = type(ctx) == "table" and type(ctx.Networth) == "table"
            and type(ctx.Networth.Compute) == "function",
        carPartsData = type(ctx) == "table" and type(ctx.CarPartsData) == "table",
        generalData = type(ctx) == "table" and type(ctx.GeneralData) == "table",
        junkyardScanner = type(ctx) == "table" and ctx.CollectionService ~= nil and ctx.Workspace ~= nil,
    }
end

function Analytics.GetSnapshot(options)
    if not Ctx then
        return { ok = false, error = "Analytics.Init(context) must be called first",
            player = { money = nil, netWorth = nil },
            garage = { count = 0, capacity = nil, estimatedStoredValue = nil, vehicles = {} },
            inventory = { available = false, groupingAvailable = false, partCount = 0, partsBySlot = {}, items = {}, missingCount = 0, wornCount = 0, spareCount = 0 },
            junkyard = { available = false, error = "Analytics unavailable", candidates = {} },
            stats = {}, updatedAt = os.time() }
    end
    local profile = getProfile()
    if type(profile) ~= "table" then
        return { ok = false, error = "Profile snapshot unavailable",
            player = { money = nil, netWorth = nil },
            garage = { count = 0, capacity = nil, estimatedStoredValue = nil, vehicles = {} },
            inventory = { available = false, groupingAvailable = false, partCount = 0, partsBySlot = {}, items = {}, missingCount = 0, wornCount = 0, spareCount = 0 },
            junkyard = { available = false, error = "Profile snapshot unavailable", candidates = {} },
            stats = buildStats(), updatedAt = os.time() }
    end
    local economy = profile.Economy
    local money = type(economy) == "table" and tonumber(economy.Money) or nil
    local netWorth
    if type(Ctx.Networth) == "table" and type(Ctx.Networth.Compute) == "function" then
        netWorth = tonumber(safeCall(Ctx.Networth.Compute, profile))
    end
    local includeJunkyard = not (type(options) == "table" and options.includeJunkyard == false)
    local candidates, candidateError = {}, nil
    if includeJunkyard then candidates, candidateError = buildJunkyardCandidates() end
    return {
        ok = true,
        player = { money = money, netWorth = netWorth },
        garage = buildGarage(profile),
        inventory = buildInventory(profile),
        junkyard = { available = includeJunkyard and candidateError == nil,
            error = candidateError, candidates = candidates },
        stats = buildStats(), updatedAt = os.time(),
    }
end

return Analytics
]====]

local Analytics = nil
local analyticsModule = script and script.Parent and script.Parent:FindFirstChild("analytics")
local analyticsRequireOk, analyticsResult = false, nil
if analyticsModule and analyticsModule:IsA("ModuleScript") then
    analyticsRequireOk, analyticsResult = pcall(require, analyticsModule)
end
if not (analyticsRequireOk and type(analyticsResult) == "table") then
    local compiler = loadstring
    if type(compiler) == "function" then
        local compileOk, chunk = pcall(compiler, INLINE_ANALYTICS_SOURCE)
        if compileOk and type(chunk) == "function" then
            analyticsRequireOk, analyticsResult = pcall(chunk)
        end
    end
end
if analyticsRequireOk and type(analyticsResult) == "table" then
    Analytics = analyticsResult
else
    hubStats.Errors += 1
    Analytics = {
        Init = function() return false end,
        GetCapabilities = function()
            return {initialized = false, pricing = false, vehicleData = false, networth = false}
        end,
        GetSnapshot = function()
            return { ok = false, error = "analytics.lua unavailable",
                player = {money = nil, netWorth = nil},
                garage = {count = 0, capacity = nil, estimatedStoredValue = nil, vehicles = {}},
                inventory = {available = false, partCount = 0, partsBySlot = {}, missingCount = 0, wornCount = 0, spareCount = 0},
                junkyard = {available = false, error = "analytics.lua unavailable", candidates = {}},
                stats = {}, updatedAt = os.time() }
        end,
    }
end

local analyticsInitOk = pcall(function()
    Analytics.Init({
        GetProfile = getProfile,
        VehicleData = VehicleData,
        Pricing = Pricing,
        Networth = Networth,
        CarPartsData = CarPartsData,
        GeneralData = GeneralData,
        JunkConstants = JunkConstants,
        CollectionService = CollectionService,
        Workspace = WS,
        Stats = hubStats,
        GetRoot = function()
            local character = LP.Character
            return character and character:FindFirstChild("HumanoidRootPart")
        end,
    })
end)
if not analyticsInitOk then hubStats.Errors += 1 end

local AnalyticsCaps = {}
pcall(function() AnalyticsCaps = Analytics.GetCapabilities() end)

local function safeNumber(value, fallback)
    local n = tonumber(value)
    if not n or n ~= n or n == math.huge or n == -math.huge then return fallback or 0 end
    return n
end

local function formatMoney(value)
    if value == nil then return "—" end
    local n = math.floor(math.abs(safeNumber(value)))
    local text = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if text:sub(1, 1) == "," then text = text:sub(2) end
    return (safeNumber(value) < 0 and "-$" or "$" ) .. text
end

local function formatSignedMoney(value)
    if value == nil then return "—" end
    local n = safeNumber(value)
    return (n >= 0 and "+" or "-") .. formatMoney(math.abs(n))
end

local function formatDuration(seconds)
    local total = math.max(0, math.floor(safeNumber(seconds)))
    local hours = math.floor(total / 3600)
    local minutes = math.floor((total % 3600) / 60)
    local secs = total % 60
    return string.format("%02d:%02d:%02d", hours, minutes, secs)
end

local function formatPercent(value)
    if value == nil then return "—" end
    local n = safeNumber(value)
    if n <= 1 and n >= -1 then n *= 100 end
    return string.format("%.0f%%", n)
end

local function tierColor(tier)
    return TIER_COLOR[tonumber(tier) or 0] or TIER_COLOR[0]
end

DealEconomicsSuffix = function(entry)
    if type(Pricing) ~= "table" or type(entry) ~= "table" then return nil end
    if entry._buyable ~= true or entry.yard ~= true then return nil end
    local model = entry.model
    if not model then return nil end
    local constants = type(JunkConstants) == "table" and JunkConstants or {}
    local priceAttribute = constants.PriceAttribute or "JunkPrice"
    local nameAttribute = constants.VehicleNameAttribute or "VehicleName"
    local okPrice, rawPrice = pcall(function() return model:GetAttribute(priceAttribute) end)
    if not okPrice then return nil end
    local junkPrice = tonumber(rawPrice)
    if not junkPrice or junkPrice <= 0 then return nil end
    local okKey, key = pcall(function() return model:GetAttribute(nameAttribute) end)
    if not okKey or key == nil then return nil end
    local now = os.clock()
    local cached = entry._dealEconomicsCache
    if type(cached) == "table" and cached.key == key and cached.price == junkPrice
        and now - safeNumber(cached.at) < 1 then
        return cached.text
    end
    local sell
    if type(Pricing.ComputeSellPayout) == "function" then
        local ok, value = pcall(Pricing.ComputeSellPayout, key, 1, 1)
        if ok and tonumber(value) then sell = tonumber(value) end
    end
    if not sell and type(VehicleData) == "table" then
        local info = VehicleData[key]
        if type(info) == "table" and tonumber(info.Price) then
            local rate = math.clamp(safeNumber(info.Profit), 0, 0.95)
            sell = math.floor(tonumber(info.Price) * (1 + rate))
        end
    end
    if not sell then return nil end
    local margin = ((sell - junkPrice) / junkPrice) * 100
    local suffix = string.format("→ %s (%s%.0f%%)", fmtPrice(sell), margin >= 0 and "+" or "", margin)
    entry._dealEconomicsCache = {key = key, price = junkPrice, at = now, text = suffix}
    return suffix
end

local function applyTheme()
    if not WindUI then return end
    local accent = ACCENTS[math.clamp(math.floor(S.accentIndex or 1), 1, #ACCENTS)]
    local themeName = "ZenX " .. tostring(accent.name)
    pcall(function()
        WindUI:AddTheme({
            Name = themeName,
            Accent = accent.a,
            Background = Color3.fromRGB(13, 13, 15),
            Outline = accent.b,
            Text = Color3.fromRGB(246, 242, 239),
            Placeholder = Color3.fromRGB(155, 146, 140),
            Button = Color3.fromRGB(34, 27, 25),
            Icon = accent.a,
        })
        WindUI:SetTheme(themeName)
    end)
end

local refreshTeleport, refreshDeals, refreshGarage
local Window, uiStatus
local DashboardTab, TeleportTab, DealsTab, GarageTab
local panelOpen = true
local setESP
local uiControls = {}

local function registerUiControl(element, setter, getter)
    if element and type(setter) == "function" and type(getter) == "function" then
        table.insert(uiControls, {element = element, setter = setter, getter = getter})
    end
end

local function refreshUiControls()
    for _, item in ipairs(uiControls) do
        pcall(item.setter, item.element, item.getter())
    end
end

local function addToggle(tabOrSection, title, value, callback, getter)
    local element = tabOrSection:Toggle({Title = title, Value = value, Callback = callback})
    if getter then
        registerUiControl(element, function(obj, v) obj:Set(v) end, getter)
    end
    return element
end

local function addSlider(tabOrSection, title, minimum, maximum, step, value, callback, getter)
    local element = tabOrSection:Slider({
        Title = title, Step = step,
        Value = {Min = minimum, Max = maximum, Default = value},
        Callback = callback,
    })
    if getter then
        registerUiControl(element, function(obj, v) obj:Set(v) end, getter)
    end
    return element
end

local function addInput(tabOrSection, title, placeholder, value, callback, getter)
    local element = tabOrSection:Input({
        Title = title, Value = value, Type = "Input", Placeholder = placeholder,
        Callback = callback,
    })
    if getter then
        registerUiControl(element, function(obj, v) obj:Set(v) end, getter)
    end
    return element
end

local function addSection(tab, title, opened)
    return tab:Section({Title = title, Opened = opened ~= false, Box = true, BoxBorder = true})
end

-- isTabVisible: robust against WindUI API drift. Unknown shapes default to true so
-- throttled refreshes still run — a stale dashboard is worse than a redundant read.
local function isTabVisible(tab)
    if not tab then return false end
    local ok, visible = pcall(function()
        local container = tab.ContainerFrame or tab.Container or tab.MainFrame
        if container and container.Visible ~= nil then return container.Visible == true end
        if tab.Selected ~= nil then return tab.Selected == true end
        return true
    end)
    return ok and visible == true
end

local function windowAlive()
    return Window ~= nil and Window.Destroyed ~= true
end

local function updateEspStatus()
    if uiStatus then
        pcall(function()
            uiStatus:SetDesc(S.enabled and "ESP enabled" or "ESP disabled")
        end)
    end
end

setESP = function(enabled)
    S.enabled = enabled == true
    updateEspStatus()
    toast(S.enabled and "Car ESP enabled" or "Car ESP disabled")
end

local function resetConfig()
    for key, value in pairs(DEFAULTS) do
        if key == "tierFlags" then
            S.tierFlags = {true, true, true, true, true}
        else
            S[key] = value
        end
    end
    applyTheme()
    refreshUiControls()
    if Window then pcall(function() Window:SetToggleKey(S.keybindUI) end) end
    blur.Enabled = S.blurEnabled and panelOpen
    saveConfig()
    toast("Settings reset to defaults")
end

local teleportBusy = false
local function teleportToCar(meta)
    if teleportBusy then
        toast("Teleport already in progress")
        return
    end
    local char = LP.Character
    if not char then toast("No character yet") return end
    meta = type(meta) == "table" and meta or {}
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local best, bestDist = nil, nil

    local requestedModel = meta.model
    if typeof(requestedModel) == "Instance" and requestedModel:IsA("Model")
        and requestedModel:IsDescendantOf(WS) then
        local entry = tracked[requestedModel]
        local root = entry and entry.root
        if not (root and root.Parent) then
            root = requestedModel.PrimaryPart or requestedModel:FindFirstChildWhichIsA("BasePart", true)
        end
        if root and root:IsA("BasePart") then best = root end
    end

    if not best then
        for model, ent in pairs(tracked) do
            if ent.slug == meta.slug and model.Parent and ent.root and ent.root.Parent then
                local distance = hrp and (ent.root.Position - hrp.Position).Magnitude or 0
                if not bestDist or distance < bestDist then
                    best, bestDist = ent.root, distance
                end
            end
        end
    end
    if not best or not best.Parent then
        toast("Car no longer available in tracked vehicles")
        if refreshTeleport then refreshTeleport() end
        return
    end
    local humanoid = char:FindFirstChildOfClass("Humanoid")
    if humanoid then
        humanoid.Sit = false
        if humanoid.SeatPart then
            pcall(function() humanoid:ChangeState(Enum.HumanoidStateType.GettingUp) end)
            task.wait(0.12)
            char = LP.Character or char
        end
    end
    if not best.Parent then
        toast("Target disappeared before movement")
        return
    end
    local targetPosition = best.Position + Vector3.new(0, 7, 0)
    teleportBusy = true
    local moveOk, moveError = pcall(function()
        char:PivotTo(CFrame.new(targetPosition))
    end)
    if not moveOk then
        teleportBusy = false
        toast("Move request failed: " .. tostring(moveError))
        return
    end
    toast("Move requested: " .. tostring(meta.name or meta.slug))
    task.delay(1.25, function()
        teleportBusy = false
        local liveCharacter = LP.Character
        local liveRoot = liveCharacter and liveCharacter:FindFirstChild("HumanoidRootPart")
        if liveRoot and (liveRoot.Position - targetPosition).Magnitude > 28 then
            toast("Position was not retained by the server. Use an in-game travel option.")
        end
    end)
end

local function teleportNearest()
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then toast("No character") return end
    local best, bestDist = nil, math.huge
    for model, entry in pairs(tracked) do
        if model.Parent and entry.root and entry.root.Parent then
            local d = (entry.root.Position - hrp.Position).Magnitude
            if d < bestDist then best, bestDist = entry, d end
        end
    end
    if best then
        teleportToCar({slug = best.slug, name = best.name, model = best.model})
    else
        toast("No tracked cars in Workspace")
    end
end

local function paragraphFrame(paragraph)
    return paragraph and (paragraph.ParagraphFrame or paragraph) or nil
end

local function setParagraphTitle(paragraph, title)
    if paragraph and type(paragraph.SetTitle) == "function" then
        pcall(paragraph.SetTitle, paragraph, title)
    end
end

local function setParagraphDesc(paragraph, description)
    if paragraph and type(paragraph.SetDesc) == "function" then
        pcall(paragraph.SetDesc, paragraph, description)
    end
end

local function destroyParagraph(paragraph)
    if paragraph and type(paragraph.Destroy) == "function" then
        pcall(paragraph.Destroy, paragraph)
    end
end

local function setDealParagraphDescription(paragraph, description)
    if not paragraph then return end
    setParagraphDesc(paragraph, description)
    local element = paragraph.ParagraphFrame or paragraph
    local main = element and element.UIElements and element.UIElements.Main
    if not main or type(main.GetDescendants) ~= "function" then return end
    pcall(function()
        for _, child in ipairs(main:GetDescendants()) do
            if child:IsA("TextLabel") and string.find(child.Text or "", "Profit", 1, true) then
                child.RichText = true
            end
        end
    end)
end

local function makeParagraphThumbnail(paragraph, imageId, color)
    if not paragraph then return end
    local element = paragraph.ParagraphFrame or paragraph
    local frame = element and element.UIElements and element.UIElements.Main
    if not frame and paragraph.UIElements then frame = paragraph.UIElements.Main end
    if not frame or type(frame.FindFirstChildWhichIsA) ~= "function" then return end
    local imageLabel = frame:FindFirstChildWhichIsA("ImageLabel", true)
    if not imageLabel then return end
    local fallback = color or TIER_COLOR[0]
    imageLabel.ScaleType = Enum.ScaleType.Fit
    imageLabel.BackgroundColor3 = fallback
    imageLabel.BackgroundTransparency = 0
    imageLabel.ImageTransparency = 0
    imageLabel.ClipsDescendants = true
    if not imageLabel:FindFirstChildOfClass("UICorner") then
        local imageCorner = Instance.new("UICorner")
        imageCorner.CornerRadius = UDim.new(0, 10)
        imageCorner.Parent = imageLabel
    end
    if not imageId then
        imageLabel.Image = ""
        return
    end
    imageLabel.Image = "rbxassetid://" .. tostring(imageId)
    task.spawn(function()
        local loaded = false
        local ok = pcall(function()
            ContentProvider:PreloadAsync({imageLabel}, function(_, status)
                loaded = status == Enum.AssetFetchStatus.Success
            end)
        end)
        if not ok or not loaded or not imageLabel.Parent then
            pcall(function()
                imageLabel.Image = ""
                imageLabel.BackgroundColor3 = fallback
                imageLabel.BackgroundTransparency = 0
            end)
        end
    end)
end

local function makeParagraph(tab, config, imageId, color)
    local ok, paragraph = pcall(function() return tab:Paragraph(config) end)
    if not ok then hubStats.Errors += 1 return nil end
    if imageId or color then makeParagraphThumbnail(paragraph, imageId, color) end
    return paragraph
end

local function setParagraphOrder(paragraph, order)
    pcall(function()
        local element = paragraphFrame(paragraph)
        local main = element and element.UIElements and element.UIElements.Main
        if main then main.LayoutOrder = order end
    end)
end

if WindUI then
    applyTheme()
    pcall(function() WindUI:SetNotificationLower(true) end)

    Window = WindUI:CreateWindow({
        Title = "ZenX",
        Author = "JUNK MECHANICS  /  VEHICLE INTELLIGENCE  ·  v12",
        Icon = "hexagon",
        Folder = "ZenX_CarESP_v12",
        Size = UDim2.fromOffset(WIN_W, WIN_H),
        MinSize = Vector2.new(IS_MOBILE and math.min(260, WIN_W) or 560, IS_MOBILE and math.min(270, WIN_H) or 480),
        MaxSize = Vector2.new(IS_MOBILE and safeW or math.max(1200, WIN_W), IS_MOBILE and safeH or math.max(1000, WIN_H)),
        ToggleKey = S.keybindUI,
        Theme = "ZenX " .. tostring(ACCENTS[math.clamp(S.accentIndex or 1, 1, #ACCENTS)].name),
        Transparent = false,
        Resizable = not IS_MOBILE,
        SideBarWidth = IS_MOBILE and MOBILE_SIDE_W or 190,
        HideSearchBar = true,
        ScrollBarEnabled = true,
        Topbar = {Height = IS_MOBILE and 42 or 48, ButtonsType = "Mac"},
        OpenButton = {
            Enabled = true, Draggable = true, OnlyMobile = false, Title = "ZenX",
            CornerRadius = UDim.new(1, 0), StrokeThickness = 1.5,
            Scale = IS_MOBILE and 0.66 or 0.62,
            Color = ColorSequence.new(ACCENTS[1].a, ACCENTS[1].b),
        },
    })

    if Window then
        pcall(function()
            Window:Tag({Title = "ZENX", Color = ACCENTS[1].a})
            Window:Tag({Title = "v12", Color = ACCENTS[1].b})
        end)
        Window:OnOpen(function() panelOpen = true; blur.Enabled = S.blurEnabled end)
        Window:OnClose(function() panelOpen = false; blur.Enabled = false end)

        DashboardTab = Window:Tab({Title = "Dashboard", Icon = "chart-no-axes-combined"})
        local MainTab = Window:Tab({Title = "ESP", Icon = "eye"})
        TeleportTab = Window:Tab({Title = "Teleport", Icon = "map-pin"})
        DealsTab = Window:Tab({Title = "Deals", Icon = "badge-dollar-sign"})
        GarageTab = Window:Tab({Title = "Garage", Icon = "warehouse"})
        local FiltersTab = Window:Tab({Title = "Filters", Icon = "sliders-horizontal"})
        local DisplayTab = Window:Tab({Title = "Display", Icon = "eye"})
        local SettingsTab = Window:Tab({Title = "Settings", Icon = "settings"})

        -- MAIN
        local mainEsp = addSection(MainTab, "ESP STATUS", true)
        addToggle(mainEsp, "Car ESP enabled", S.enabled, function(value) setESP(value) end,
            function() return S.enabled end)
        uiStatus = mainEsp:Paragraph({Title = "LIVE TRACKING", Desc = "Waiting for tracker..."})
        mainEsp:Paragraph({
            Title = "ESP DISPLAY",
            Desc = "Tier-colored outlines  ·  rich-text labels  ·  distance fade + scale",
        })
        local mainTier = addSection(MainTab, "TIERS", true)
        for tierId = 1, 5 do
            local index = tierId
            addToggle(mainTier, "Tier " .. index, S.tierFlags[index], function(value)
                S.tierFlags[index] = value == true
            end, function() return S.tierFlags[index] end)
        end
        addToggle(mainTier, "Show unknown cars", S.showUnknown, function(value)
            S.showUnknown = value == true
        end, function() return S.showUnknown end)
        local mainSearch = addSection(MainTab, "SEARCH", true)
        addInput(mainSearch, "Vehicle filter", "Car name, e.g. supra", S.nameFilter, function(value)
            S.nameFilter = tostring(value or "")
        end, function() return S.nameFilter end)

        -- DASHBOARD
        DashboardTab:Paragraph({
            Title = "ZENX COMMAND OVERVIEW",
            Desc = "Live vehicle intelligence  ·  garage metrics  ·  junkyard economics",
        })
        local playerSection = addSection(DashboardTab, "PLAYER  /  ASSETS", true)
        local playerBlock = playerSection:Paragraph({Title = "PLAYER OVERVIEW", Desc = "Loading profile snapshot..."})
        local sessionSection = addSection(DashboardTab, "SESSION  /  PERFORMANCE", true)
        local sessionBlock = sessionSection:Paragraph({Title = "SESSION OVERVIEW", Desc = "Initializing hub session..."})
        sessionSection:Paragraph({Title = "SESSION NOTICE", Desc = "Sessions reset on re-execute."})
        local inventorySection = addSection(DashboardTab, "INVENTORY SUMMARY", false)
        local inventoryBlock = inventorySection:Paragraph({Title = "PART SUMMARY", Desc = "Inventory summary is collapsed by default."})

        local function refreshDashboard()
            local ok, snapshot = pcall(Analytics.GetSnapshot, {includeJunkyard = false})
            if not ok or type(snapshot) ~= "table" then
                hubStats.Errors += 1
                setParagraphDesc(playerBlock, "Profile snapshot unavailable.")
                setParagraphDesc(sessionBlock, "Session snapshot unavailable.")
                setParagraphDesc(inventoryBlock, "Inventory unavailable.")
                return
            end
            local elapsed = math.max(0, os.clock() - hubStats.StartTime)
            local player = snapshot.player or {}
            local moneyValue = player.money
            local startMoney = hubStats.StartMoney
            local pnl = (moneyValue ~= nil and startMoney ~= nil) and (moneyValue - startMoney) or nil
            local perHour = pnl ~= nil and (pnl / (math.max(elapsed, 60) / 3600)) or nil
            local lastSale = hubStats.LastCar and (tostring(hubStats.LastCar)
                .. (hubStats.LastProfit ~= nil and (" " .. formatSignedMoney(hubStats.LastProfit)) or "")) or "—"
            setParagraphDesc(sessionBlock, table.concat({
                "Session P/L: " .. formatSignedMoney(pnl),
                "Per Hour: " .. formatSignedMoney(perHour),
                "Uptime: " .. formatDuration(elapsed),
                "Last Sale: " .. lastSale,
                "Best Profit: " .. formatSignedMoney(hubStats.BestProfit),
                "Errors: " .. tostring(hubStats.Errors),
            }, "\n"))

            if snapshot.ok == false then
                local reason = tostring(snapshot.error or "Profile snapshot unavailable")
                setParagraphDesc(playerBlock, reason)
                setParagraphDesc(inventoryBlock, "Inventory unavailable: " .. reason)
                return
            end

            local garage = snapshot.garage or {}
            local netWorthText = player.netWorth ~= nil and formatMoney(player.netWorth) or "—"
            local capacityText = garage.capacity ~= nil and tostring(garage.capacity) or "unavailable"
            setParagraphDesc(playerBlock, table.concat({
                "Money: " .. formatMoney(moneyValue),
                "Net Worth: " .. netWorthText,
                string.format("Garage: %s / %s slots", tostring(garage.count or 0), capacityText),
                "In Range: " .. tostring(#visibleList),
            }, "\n"))

            local inventory = snapshot.inventory or {}
            if inventory.available == false then
                setParagraphDesc(inventoryBlock, "Inventory unavailable (profile.Inventory.CarParts).")
                return
            end
            local slotLines = {}
            for slot, count in pairs(inventory.partsBySlot or {}) do
                table.insert(slotLines, {slot = tostring(slot), count = tonumber(count) or 0})
            end
            table.sort(slotLines, function(a, b) return a.slot < b.slot end)
            local groups = {}
            for _, item in ipairs(slotLines) do
                table.insert(groups, string.format("%s: %d", item.slot, item.count))
            end
            if inventory.groupingAvailable == false then
                groups = {"Parts by slot: unavailable (CarPartsData module)"}
            elseif #groups == 0 then
                table.insert(groups, "Parts by slot: —")
            end
            setParagraphDesc(inventoryBlock, table.concat({
                "Total parts: " .. tostring(inventory.partCount or 0),
                table.concat(groups, "  ·  "),
                string.format("Missing: %d  ·  Worn: %d  ·  Spare: %d",
                    tonumber(inventory.missingCount) or 0,
                    tonumber(inventory.wornCount) or 0,
                    tonumber(inventory.spareCount) or 0),
            }, "\n"))
        end

        -- TELEPORT
        local teleportStatus = TeleportTab:Paragraph({Title = "TRACKED VEHICLES", Desc = "Waiting for tracked cars..."})
        local tpActions = addSection(TeleportTab, "ACTIONS", true)
        tpActions:Button({Title = "Teleport to nearest", Icon = "navigation", Callback = teleportNearest})
        local tpCards = {}
        local tpLastRefresh = 0
        refreshTeleport = function()
            local list, wanted = {}, {}
            local character = LP.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            for model, entry in pairs(tracked) do
                if model.Parent and entry.root and entry.root.Parent and entry.slug then
                    local distance = root and (entry.root.Position - root.Position).Magnitude or (entry._dist or 0)
                    table.insert(list, {model = model, entry = entry, distance = distance})
                end
            end
            table.sort(list, function(a, b)
                local ea, eb = a.entry, b.entry
                if (ea.tier or 0) ~= (eb.tier or 0) then return (ea.tier or 0) > (eb.tier or 0) end
                if (ea.price or 0) ~= (eb.price or 0) then return (ea.price or 0) > (eb.price or 0) end
                return a.distance < b.distance
            end)
            for index, item in ipairs(list) do
                local model, entry = item.model, item.entry
                wanted[model] = true
                local card = tpCards[model]
                local description = string.format("T%d  ·  %s  ·  %s away",
                    tonumber(entry.tier) or 0, fmtPrice(tonumber(entry.price) or 0), fmtDist(item.distance))
                if card then
                    pcall(function()
                        setParagraphTitle(card, entry.name)
                        setParagraphDesc(card, description)
                    end)
                else
                    local catalogInfo = CATALOG[entry.slug]
                    local imageId = entry.image or (catalogInfo and catalogInfo.image)
                    local chosenModel, chosenSlug, chosenName = model, entry.slug, entry.name
                    card = makeParagraph(TeleportTab, {
                        Title = entry.name, Desc = description,
                        Thumbnail = imageId and ("rbxassetid://" .. tostring(imageId)) or nil,
                        ThumbnailSize = 54,
                        Buttons = {{
                            Title = "Teleport", Icon = "navigation",
                            Callback = function()
                                teleportToCar({slug = chosenSlug, name = chosenName, model = chosenModel})
                            end,
                        }},
                    }, imageId, tierColor(entry.tier))
                    if card then tpCards[model] = card end
                end
                if card then setParagraphOrder(card, index) end
            end
            for model, card in pairs(tpCards) do
                if not wanted[model] then
                    destroyParagraph(card)
                    tpCards[model] = nil
                end
            end
            tpLastRefresh = os.clock()
            setParagraphDesc(teleportStatus, string.format("%d tracked · updated %s · T5 first, price desc",
                #list, formatDuration(os.clock() - tpLastRefresh)))
        end

        -- DEALS
        local dealHeader = DealsTab:Paragraph({Title = "JUNKYARD DEAL FINDER", Desc = "Waiting for first scan..."})
        local dealCards = {}
        local rawCandidates = {}
        local dealScanError = nil
        local dealLastScan = 0
        local sortMode = "Profit"
        local minMargin = 30
        local minProfit = 0
        local maxPrice = 5000000
        local tierEnabled = {[1] = true, [2] = true, [3] = true, [4] = true, [5] = true}

        local function candidateDistance(candidate, root)
            if root and typeof(candidate.position) == "Vector3" then
                return (candidate.position - root.Position).Magnitude
            end
            return tonumber(candidate.distance) or math.huge
        end

        local function filteredCandidates()
            local filtered = {}
            local character = LP.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            for _, candidate in ipairs(rawCandidates) do
                local tier = tonumber(candidate.tier) or 0
                if tierEnabled[tier] == true
                    and (tonumber(candidate.margin) or 0) * 100 >= minMargin
                    and (tonumber(candidate.estimatedProfit) or 0) >= minProfit
                    and (tonumber(candidate.price) or 0) <= maxPrice then
                    candidate._renderDist = candidateDistance(candidate, root)
                    table.insert(filtered, candidate)
                end
            end
            table.sort(filtered, function(a, b)
                if sortMode == "Tier" then
                    if (a.tier or 0) ~= (b.tier or 0) then return (a.tier or 0) > (b.tier or 0) end
                    return (a.estimatedProfit or 0) > (b.estimatedProfit or 0)
                elseif sortMode == "Margin" then
                    if (a.margin or 0) ~= (b.margin or 0) then return (a.margin or 0) > (b.margin or 0) end
                    return (a.estimatedProfit or 0) > (b.estimatedProfit or 0)
                elseif sortMode == "Distance" then
                    return (a._renderDist or math.huge) < (b._renderDist or math.huge)
                elseif sortMode == "Price" then
                    return (a.price or 0) < (b.price or 0)
                end
                return (a.estimatedProfit or 0) > (b.estimatedProfit or 0)
            end)
            return filtered
        end

        local function removeDealCard(slug, model)
            local byModel = dealCards[slug]
            local card = byModel and byModel[model]
            if card then
                destroyParagraph(card)
                byModel[model] = nil
                if next(byModel) == nil then dealCards[slug] = nil end
            end
        end

        local function renderDeals()
            local capabilities = AnalyticsCaps
            if type(Analytics.GetCapabilities) == "function" then
                local ok, result = pcall(Analytics.GetCapabilities)
                if ok and type(result) == "table" then capabilities = result end
            end
            if not capabilities.pricing then
                setParagraphDesc(dealHeader, "Pricing module unavailable. Deals are disabled.")
                for slug, models in pairs(dealCards) do
                    for model in pairs(models) do removeDealCard(slug, model) end
                end
                return
            end
            if dealScanError then
                setParagraphDesc(dealHeader, dealScanError)
                for slug, models in pairs(dealCards) do
                    for model in pairs(models) do removeDealCard(slug, model) end
                end
                return
            end
            local visible = filteredCandidates()
            local wanted = {}
            for rank, candidate in ipairs(visible) do
                local model = candidate.Model or candidate.model
                local slug = tostring(candidate.slug or candidate.key or "unknown")
                if model then
                    wanted[slug] = wanted[slug] or {}
                    wanted[slug][model] = true
                    local distance = candidate._renderDist or math.huge
                    local profit = tonumber(candidate.estimatedProfit) or 0
                    local profitColor = profit >= 0 and "#00E5A0" or "#FF5A66"
                    local description = string.format(
                        "T%d  ·  Buy %s  ·  Sell %s\n<font color=\"%s\">Profit %s</font>  ·  Margin %.0f%%  ·  Distance %s",
                        tonumber(candidate.tier) or 0, formatMoney(candidate.price),
                        formatMoney(candidate.estimatedSellValue), profitColor,
                        formatSignedMoney(profit), (tonumber(candidate.margin) or 0) * 100,
                        distance < math.huge and fmtDist(distance) or "—")
                    local byModel = dealCards[slug]
                    local card = byModel and byModel[model]
                    if card then
                        pcall(function()
                            setParagraphTitle(card, tostring(candidate.name or candidate.key or "Unknown vehicle"))
                            setDealParagraphDescription(card, description)
                        end)
                    else
                        local chosen = candidate
                        local catalogInfo = CATALOG[slug] or CATALOG[tostring(candidate.key)]
                        local imageId = catalogInfo and catalogInfo.image
                        local tier = tonumber(candidate.tier) or 0
                        card = makeParagraph(DealsTab, {
                            Title = tostring(candidate.name or candidate.key or "Unknown vehicle"),
                            Desc = description,
                            Thumbnail = imageId and ("rbxassetid://" .. tostring(imageId)) or nil,
                            ThumbnailSize = 54,
                            Buttons = {{
                                Title = "Teleport", Icon = "navigation",
                                Callback = function()
                                    local targetSlug = chosen.Model and identifyVehicle(chosen.Model)
                                    targetSlug = targetSlug or chosen.slug or chosen.key
                                    teleportToCar({slug = targetSlug, name = chosen.name, model = chosen.Model or chosen.model})
                                end,
                            }},
                        }, imageId, tierColor(tier))
                        if card then
                            dealCards[slug] = dealCards[slug] or {}
                            dealCards[slug][model] = card
                            setDealParagraphDescription(card, description)
                        end
                    end
                    if card then setParagraphOrder(card, rank) end
                end
            end
            for slug, models in pairs(dealCards) do
                for model in pairs(models) do
                    if not (wanted[slug] and wanted[slug][model]) then
                        removeDealCard(slug, model)
                    end
                end
            end
            local age = os.clock() - dealLastScan
            if #visible == 0 then
                setParagraphDesc(dealHeader, "No candidates match the current filters. · scanned " .. formatDuration(age) .. " ago")
            else
                setParagraphDesc(dealHeader, string.format("%d matching candidates · sorted by %s · scanned %s ago",
                    #visible, sortMode, formatDuration(age)))
            end
        end

        addSlider(DealsTab, "Minimum margin (%)", 0, 200, 1, 30, function(value)
            minMargin = safeNumber(value, 30)
            renderDeals()
        end)
        addSlider(DealsTab, "Minimum profit ($)", 0, 500000, 5000, 0, function(value)
            minProfit = safeNumber(value)
            renderDeals()
        end)
        addSlider(DealsTab, "Maximum junk price ($)", 0, 5000000, 25000, 5000000, function(value)
            maxPrice = safeNumber(value, 5000000)
            renderDeals()
        end)
        DealsTab:Dropdown({
            Title = "Sort deals by",
            Values = {"Profit", "Tier", "Margin", "Distance", "Price"},
            Value = "Profit",
            Callback = function(value)
                sortMode = tostring(value or "Profit")
                renderDeals()
            end,
        })
        local tierSection = addSection(DealsTab, "TIER FILTERS", true)
        for tierId = 1, 5 do
            local tier = tierId
            addToggle(tierSection, "Tier " .. tier, true, function(value)
                tierEnabled[tier] = value == true
                renderDeals()
            end, function() return tierEnabled[tier] end)
        end

        refreshDeals = function()
            local ok, snapshot = pcall(Analytics.GetSnapshot, {includeJunkyard = true})
            if not ok or type(snapshot) ~= "table" then
                hubStats.Errors += 1
                dealScanError = "Junkyard snapshot unavailable."
                rawCandidates = {}
                dealLastScan = os.clock()
                renderDeals()
                return
            end
            local junkyard = snapshot.junkyard or {}
            if junkyard.available == false then
                dealScanError = tostring(junkyard.error or "Junkyard scanner unavailable")
                rawCandidates = {}
            else
                dealScanError = nil
                rawCandidates = junkyard.candidates or {}
            end
            dealLastScan = os.clock()
            renderDeals()
        end

        local dealActions = addSection(DealsTab, "ACTIONS", true)
        dealActions:Button({Title = "Rescan junkyard", Icon = "refresh-cw", Callback = function()
            refreshDeals()
        end})

        -- GARAGE
        local garageHeader = GarageTab:Paragraph({Title = "STORED GARAGE", Desc = "Loading garage snapshot..."})
        local garageCards = {}
        refreshGarage = function(snapshot)
            local garage = snapshot.garage or {}
            local vehicles = garage.vehicles or {}
            table.sort(vehicles, function(a, b)
                local va = tonumber(a.storedValue) or -math.huge
                local vb = tonumber(b.storedValue) or -math.huge
                if va ~= vb then return va > vb end
                return tostring(a.name) < tostring(b.name)
            end)
            local capacity = garage.capacity ~= nil and tostring(garage.capacity) or "unavailable"
            setParagraphDesc(garageHeader, string.format("%d / %s slots  ·  estimated stored value %s",
                tonumber(garage.count) or #vehicles, capacity, formatMoney(garage.estimatedStoredValue)))
            local wanted = {}
            for rank, vehicle in ipairs(vehicles) do
                local id = tostring(vehicle.id or rank)
                wanted[id] = true
                local description = table.concat({
                    "Garage: " .. tostring(vehicle.garage or "Default"),
                    "Stored value: " .. formatMoney(vehicle.storedValue),
                    "Condition: " .. formatPercent(vehicle.condition),
                    string.format("Missing parts: %d  ·  Worn parts: %d",
                        tonumber(vehicle.missingParts) or 0, tonumber(vehicle.wornParts) or 0),
                }, "\n")
                local card = garageCards[id]
                if card then
                    pcall(function()
                        setParagraphTitle(card, tostring(vehicle.name or vehicle.key or "Unknown vehicle"))
                        setParagraphDesc(card, description)
                    end)
                else
                    card = makeParagraph(GarageTab, {
                        Title = tostring(vehicle.name or vehicle.key or "Unknown vehicle"),
                        Desc = description,
                    })
                    garageCards[id] = card
                end
                if card then setParagraphOrder(card, rank) end
            end
            for id, card in pairs(garageCards) do
                if not wanted[id] then
                    destroyParagraph(card)
                    garageCards[id] = nil
                end
            end
        end

        -- FILTERS
        local availability = addSection(FiltersTab, "AVAILABILITY", true)
        addToggle(availability, "Buyable only", S.onlyStationary, function(value)
            S.onlyStationary = value == true
        end, function() return S.onlyStationary end)
        addToggle(availability, "Junkyard override", S.junkyardBoost, function(value)
            S.junkyardBoost = value == true
        end, function() return S.junkyardBoost end)
        addSlider(FiltersTab, "Move speed cutoff", 0, 20, 1, S.velocityThreshold, function(value)
            S.velocityThreshold = safeNumber(value)
        end, function() return S.velocityThreshold end)
        addSlider(FiltersTab, "Settle time (seconds)", 0, 5, 0.1, S.settleTime, function(value)
            S.settleTime = safeNumber(value)
        end, function() return S.settleTime end)
        local range = addSection(FiltersTab, "RANGE", true)
        addSlider(range, "Max distance", 50, 5000, 50, S.maxDist, function(value)
            S.maxDist = safeNumber(value)
        end, function() return S.maxDist end)
        addSlider(range, "Max visible labels", 1, 30, 1, S.maxVisibleLabels, function(value)
            S.maxVisibleLabels = math.floor(safeNumber(value))
        end, function() return S.maxVisibleLabels end)

        -- DISPLAY
        local labelSection = addSection(DisplayTab, "LABELS", true)
        addSlider(labelSection, "Text size", 8, 24, 1, S.textSize, function(value)
            S.textSize = math.floor(safeNumber(value))
        end, function() return S.textSize end)
        addSlider(labelSection, "Scale @ max distance", 0.5, 1.0, 0.02, S.labelScale, function(value)
            S.labelScale = math.clamp(safeNumber(value, 0.82), 0.5, 1.0)
        end, function() return S.labelScale end)
        local labelPositionControl = DisplayTab:Dropdown({
            Title = "Label position",
            Values = {"Above", "Center"},
            Value = S.labelPos,
            Callback = function(value) S.labelPos = value == "Center" and "Center" or "Above" end,
        })
        registerUiControl(labelPositionControl, function(obj, value) obj:Select(value) end,
            function() return S.labelPos end)

        local fieldSection = addSection(DisplayTab, "FIELDS", true)
        addToggle(fieldSection, "Show name", S.showName, function(value) S.showName = value == true end, function() return S.showName end)
        addToggle(fieldSection, "Show tier", S.showTier, function(value) S.showTier = value == true end, function() return S.showTier end)
        addToggle(fieldSection, "Show price", S.showPrice, function(value) S.showPrice = value == true end, function() return S.showPrice end)
        addToggle(fieldSection, "Show weight", S.showWeight, function(value) S.showWeight = value == true end, function() return S.showWeight end)
        addToggle(fieldSection, "Show distance", S.showDist, function(value) S.showDist = value == true end, function() return S.showDist end)
        addToggle(fieldSection, "Show speed", S.showSpeed, function(value) S.showSpeed = value == true end, function() return S.showSpeed end)
        addToggle(fieldSection, "Show Deal Economics (Junkyard)", S.showDealEconomics, function(value)
            S.showDealEconomics = value == true
        end, function() return S.showDealEconomics end)

        local visualSection = addSection(DisplayTab, "VISUALS", true)
        addSlider(visualSection, "Highlight fill", 0, 0.5, 0.01, S.highlightFill, function(value)
            S.highlightFill = math.clamp(safeNumber(value, 0.06), 0, 0.5)
        end, function() return S.highlightFill end)
        local depthControl = DisplayTab:Dropdown({
            Title = "Highlight depth",
            Values = {"AlwaysOnTop", "Occluded"},
            Value = S.depthMode,
            Callback = function(value)
                S.depthMode = (value == "Occluded") and "Occluded" or "AlwaysOnTop"
            end,
        })
        registerUiControl(depthControl, function(obj, v) obj:Select(v) end,
            function() return S.depthMode end)

        -- SETTINGS
        local themeSection = addSection(SettingsTab, "THEME", true)
        local accentNames = {}
        for _, accent in ipairs(ACCENTS) do table.insert(accentNames, accent.name) end
        local accentControl = SettingsTab:Dropdown({
            Title = "Accent theme",
            Values = accentNames,
            Value = ACCENTS[math.clamp(S.accentIndex or 1, 1, #ACCENTS)].name,
            Callback = function(value)
                for index, accent in ipairs(ACCENTS) do
                    if accent.name == value then S.accentIndex = index break end
                end
                applyTheme()
            end,
        })
        registerUiControl(accentControl, function(obj, value) obj:Select(value) end,
            function() return ACCENTS[math.clamp(S.accentIndex or 1, 1, #ACCENTS)].name end)
        addToggle(SettingsTab, "Screen blur", S.blurEnabled, function(value)
            S.blurEnabled = value == true
            blur.Enabled = S.blurEnabled and panelOpen
        end, function() return S.blurEnabled end)
        addSlider(SettingsTab, "Render update rate (seconds)", 0.05, 0.3, 0.01, S.updateRate, function(value)
            S.updateRate = math.clamp(safeNumber(value), 0.05, 0.3)
        end, function() return S.updateRate end)
        local keySection = addSection(SettingsTab, "KEYBINDS", true)
        keySection:Keybind({
            Title = "Toggle panel", Desc = "Change the WindUI window toggle key",
            Value = S.keybindUI.Name,
            Callback = function(value)
                local key = Enum.KeyCode[tostring(value)]
                if key then
                    S.keybindUI = key
                    pcall(function() Window:SetToggleKey(key) end)
                end
            end,
        })
        keySection:Keybind({
            Title = "Toggle ESP", Desc = "Change the ESP enable / disable key",
            Value = S.keybindESP.Name,
            Callback = function(value)
                local key = Enum.KeyCode[tostring(value)]
                if key then S.keybindESP = key end
            end,
        })
        local configSection = addSection(SettingsTab, "CONFIGURATION", true)
        configSection:Button({Title = "Save config", Icon = "save", Callback = function()
            toast(saveConfig() and "Config saved" or "File API unavailable")
        end})
        configSection:Button({Title = "Load config", Icon = "folder-open", Callback = function()
            loadConfig()
            applyTheme()
            refreshUiControls()
            pcall(function() Window:SetToggleKey(S.keybindUI) end)
            blur.Enabled = S.blurEnabled and panelOpen
            updateEspStatus()
            toast("Config loaded")
        end})
        configSection:Button({Title = "Reset to defaults", Icon = "rotate-ccw", Callback = resetConfig})

        panelOpen = true
        blur.Enabled = S.blurEnabled and panelOpen
        refreshTeleport()
        refreshDashboard()

        task.spawn(function()
            while windowAlive() do
                task.wait(1)
                if panelOpen and isTabVisible(DashboardTab) then
                    local ok = pcall(refreshDashboard)
                    if not ok then hubStats.Errors += 1 end
                end
            end
        end)
        task.spawn(function()
            while windowAlive() do
                task.wait(1.5)
                if panelOpen and isTabVisible(DealsTab) then
                    local ok = pcall(refreshDeals)
                    if not ok then hubStats.Errors += 1 end
                end
            end
        end)
        task.spawn(function()
            while windowAlive() do
                task.wait(2)
                if panelOpen and isTabVisible(GarageTab) then
                    local ok, snapshot = pcall(Analytics.GetSnapshot, {includeJunkyard = false})
                    if ok and type(snapshot) == "table" and snapshot.ok ~= false then
                        local garageOk = pcall(refreshGarage, snapshot)
                        if not garageOk then hubStats.Errors += 1 end
                    else
                        if not ok then hubStats.Errors += 1 end
                        setParagraphDesc(garageHeader, "Garage profile snapshot unavailable.")
                        for id, card in pairs(garageCards) do
                            destroyParagraph(card)
                            garageCards[id] = nil
                        end
                    end
                end
            end
        end)
        task.spawn(function()
            while windowAlive() do
                task.wait(2)
                if panelOpen and isTabVisible(TeleportTab) then
                    local ok = pcall(refreshTeleport)
                    if not ok then hubStats.Errors += 1 end
                end
            end
        end)
    end
end

UIS.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == S.keybindESP then
        setESP(not S.enabled)
    end
end)

if WindUI and Window then
    updateEspStatus()
else
    warn("ZenX: WindUI unavailable; ESP tracking will continue without a UI shell.")
end

--════════════════════════════════════════════════════════════════════════
-- RENDER LOOP
--════════════════════════════════════════════════════════════════════════
task.spawn(function()
    local lastStatus = 0
    while true do
        task.wait(S.updateRate)
        local now = os.clock()
        local char = LP.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local myPos = hrp and hrp.Position or nil

        table.clear(visibleList)
        local trackedCount = 0

        for model, e in pairs(tracked) do
            if not model.Parent then
                unregister(model)
            else
                trackedCount = trackedCount + 1
                local root = e.root
                local dist = 0
                local speed = 0
                if myPos and root and root.Parent then
                    dist = (root.Position - myPos).Magnitude
                    speed = root.AssemblyLinearVelocity.Magnitude
                end
                e._dist = dist
                e._speed = speed

                local tierOk = (e.tier > 0 and S.tierFlags[e.tier]) or (e.tier == 0 and S.showUnknown)
                if not (S.enabled and tierOk) then
                    hideEntry(e)
                elseif S.nameFilter ~= "" and not norm(e.name):find(norm(S.nameFilter), 1, true) then
                    hideEntry(e)
                elseif dist > S.maxDist then
                    hideEntry(e)
                else
                    local buyable, reason = isBuyable(model, e, now)
                    if S.onlyStationary and not buyable then
                        hideEntry(e)
                    else
                        e._buyable = buyable
                        e._reason = reason or ""
                        e._visible = true
                        visibleList[#visibleList + 1] = e
                    end
                end
            end
        end

        table.sort(visibleList, function(a, b) return a._dist < b._dist end)

        for i, e in ipairs(visibleList) do
            local alpha = math.clamp(1 - e._dist / S.maxDist, 0.15, 1)

            ensureHighlight(e)
            local wantColor = e._buyable and e.color or COLOR_INACTIVE
            if e.hl.OutlineColor ~= wantColor then e.hl.OutlineColor = wantColor end
            if e.hl.FillColor ~= wantColor then e.hl.FillColor = wantColor end
            local wantDepth = S.depthMode == "Occluded"
                and Enum.HighlightDepthMode.Occluded
                or Enum.HighlightDepthMode.AlwaysOnTop
            if e.hl.DepthMode ~= wantDepth then e.hl.DepthMode = wantDepth end
            local fillAt = math.clamp(S.highlightFill * alpha, 0, 1)
            local wantFillT = 1 - fillAt
            local wantOutlineT = 1 - alpha
            if math.abs(e.hl.FillTransparency - wantFillT) > 0.005 then
                e.hl.FillTransparency = wantFillT
            end
            if math.abs(e.hl.OutlineTransparency - wantOutlineT) > 0.005 then
                e.hl.OutlineTransparency = wantOutlineT
            end

            if i <= S.maxVisibleLabels then
                ensureLabel(e)
                local text = buildText(e)

                -- distance-based scale: full at 0m, S.labelScale at maxDist
                local baseSize = math.clamp(math.floor(S.textSize), 8, 24)
                local scaleRange = 1 - math.clamp(S.labelScale, 0.5, 1.0)
                local scale = 1 - (e._dist / S.maxDist) * scaleRange
                local labelSize = math.clamp(math.floor(baseSize * math.clamp(scale, 0.5, 1.0)), 8, 26)

                if not e.bb.Enabled then e.bb.Enabled = true end
                if e.bb.Adornee == nil then e.bb.Adornee = e.model end
                if e.bb.MaxDistance ~= S.maxDist then e.bb.MaxDistance = S.maxDist end
                local wantOff = (S.labelPos == "Center") and VEC_CENTER or VEC_ABOVE
                if e.bb.StudsOffset ~= wantOff then e.bb.StudsOffset = wantOff end

                if text ~= e.lastText or labelSize ~= e._lastTextSize then
                    e.lbl.Text = text
                    e.lbl.TextSize = labelSize
                    e.lastText = text
                    e._lastTextSize = labelSize
                    local m = measureLabel(text, labelSize, 300)
                    local w = math.clamp(math.ceil(m.X) + 26, 120, 400)
                    local h = math.clamp(math.ceil(m.Y) + 12, 22, 140)
                    e.bb.Size = UDim2.fromOffset(w, h)
                end

                local tc = e._buyable and e.color or COLOR_DIMTEXT
                if e.lbl.TextColor3 ~= tc then e.lbl.TextColor3 = tc end
                if e.labelEdge then
                    local edgeColor = e._buyable and e.color or Color3.fromRGB(105, 115, 112)
                    if e.labelEdge.Color ~= edgeColor then e.labelEdge.Color = edgeColor end
                end
                local fade = math.clamp(1 - alpha, 0, 0.85)
                e.lbl.BackgroundTransparency = 0.20 + (fade * 0.48)
                e.lbl.TextTransparency = fade * 0.45
                e.lbl.TextStrokeTransparency = 0.48 + (fade * 0.40)
            else
                if e.bb and e.bb.Enabled then e.bb.Enabled = false end
            end
        end

        if now - lastStatus > 1 and uiStatus then
            lastStatus = now
            pcall(function()
                setParagraphDesc(uiStatus, ("Tracked: %d cars  |  in range: %d"):format(trackedCount, #visibleList))
            end)
        end
    end
end)

return {
    settings = S, tracked = tracked, catalog = CATALOG, weights = WEIGHTS,
    analytics = Analytics, stats = hubStats, window = Window, version = "12.0-ZenX",
}
