--════════════════════════════════════════════════════════════════════════
-- car_esp_v11.luau
-- game: [UPD] Junk Mechanics | PlaceId 70435795041539
--
-- v11 CHANGELOG (on top of v10.1)
--   TELEPORT: Anti-rubberband fix. Uses PivotTo + velocity zero + physics
--             state toggle. Optional smooth tween mode to walk past
--             server-side movement checks. Teleport grid sorted by tier
--             descending (T5 -> T1), then price descending.
--   UI      : Full WindUI integration. Replaced hand-rolled ScreenGui with
--             WindUI window, tabs, sections, toggles, sliders, dropdowns,
--             inputs, and buttons. No more glued-to-screen panel. Draggable,
--             resizable, mobile-aware.
--   CONFIG  : WindUI-native config manager plus legacy JSON file for settings.
--   BUGFIX  : All v10.1 fixes carried forward.
--════════════════════════════════════════════════════════════════════════

local Players      = game:GetService("Players")
local RS           = game:GetService("ReplicatedStorage")
local RunService   = game:GetService("RunService")
local UIS          = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local WS           = game:GetService("Workspace")
local Lighting     = game:GetService("Lighting")
local HttpService  = game:GetService("HttpService")

local cloneref = cloneref or clonereference or function(i) return i end
local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")

--════════════════════════════════════════════════════════════════════════
-- WINDUI BOOTSTRAP
--════════════════════════════════════════════════════════════════════════
local WindUI
do
    local ok, result = pcall(function()
        return loadstring(game:HttpGet("https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua"))()
    end)
    if ok and result then WindUI = result else
        error("[JMCarESP] WindUI failed to load. Check executor and network.")
    end
end

--════════════════════════════════════════════════════════════════════════
-- CATALOG  (image ids from the html catalog)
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
-- SETTINGS
--════════════════════════════════════════════════════════════════════════
local S = {
    enabled           = true,
    tierFlags         = {true,true,true,true,true},
    showUnknown       = true,
    maxDist           = 2000,
    textSize          = 12,
    showName          = true,
    showTier          = true,
    showPrice         = false,
    showDist          = true,
    showWeight        = false,
    onlyStationary    = true,
    velocityThreshold = 2,
    settleTime        = 1.5,
    junkyardBoost     = true,
    maxVisibleLabels  = 10,
    labelPos          = "Above",
    nameFilter        = "",
    blurEnabled       = false,
    updateRate        = 0.1,
    accentIndex       = 1,
    keybindUI         = Enum.KeyCode.RightShift,
    keybindESP        = Enum.KeyCode.Delete,
    -- teleport
    teleportSmooth    = true,
    teleportSpeed     = 120,   -- studs/sec when smooth
    teleportOffset    = 7,     -- Y offset above car root
}

local CONFIG_DIR  = "JMCarESP_v11"
local CONFIG_FILE = CONFIG_DIR .. "/config.json"
local HAS_FS = (writefile ~= nil) and (readfile ~= nil) and (isfolder ~= nil) and (makefolder ~= nil)

local function keycodeFromName(name)
    if not name then return nil end
    for _, item in ipairs(Enum.KeyCode:GetEnumItems()) do
        if item.Name == name then return item end
    end
    return nil
end

local function loadConfig()
    if HAS_FS and isfile and isfile(CONFIG_FILE) then
        local ok, data = pcall(function()
            return HttpService:JSONDecode(readfile(CONFIG_FILE))
        end)
        if ok and type(data) == "table" then
            local kcU, kcE = keycodeFromName(data.keybindUI), keycodeFromName(data.keybindESP)
            if kcU then S.keybindUI = kcU end
            if kcE then S.keybindESP = kcE end
            if type(data.tierFlags) == "table" and #data.tierFlags == 5 then
                for i = 1, 5 do S.tierFlags[i] = data.tierFlags[i] and true or false end
            end
            for _, k in ipairs({"maxDist","textSize","velocityThreshold","settleTime",
                "maxVisibleLabels","updateRate","accentIndex","teleportSpeed","teleportOffset"}) do
                if type(data[k]) == "number" then S[k] = data[k] end
            end
            for _, k in ipairs({"enabled","showUnknown","showName","showTier","showPrice",
                "showDist","showWeight","onlyStationary","junkyardBoost","blurEnabled",
                "teleportSmooth"}) do
                if type(data[k]) == "boolean" then S[k] = data[k] end
            end
            if data.labelPos == "Above" or data.labelPos == "Center" then S.labelPos = data.labelPos end
            if type(data.nameFilter) == "string" then S.nameFilter = data.nameFilter end
        end
    end
end
loadConfig()

local function saveConfig()
    if not HAS_FS then return false end
    local data = {
        enabled = S.enabled, tierFlags = S.tierFlags, showUnknown = S.showUnknown,
        maxDist = S.maxDist, textSize = S.textSize, showName = S.showName,
        showTier = S.showTier, showPrice = S.showPrice, showDist = S.showDist,
        showWeight = S.showWeight, onlyStationary = S.onlyStationary,
        velocityThreshold = S.velocityThreshold, settleTime = S.settleTime,
        junkyardBoost = S.junkyardBoost, maxVisibleLabels = S.maxVisibleLabels,
        labelPos = S.labelPos, nameFilter = S.nameFilter, blurEnabled = S.blurEnabled,
        updateRate = S.updateRate, accentIndex = S.accentIndex,
        keybindUI = S.keybindUI.Name, keybindESP = S.keybindESP.Name,
        teleportSmooth = S.teleportSmooth, teleportSpeed = S.teleportSpeed,
        teleportOffset = S.teleportOffset,
    }
    local ok = pcall(function()
        if not isfolder(CONFIG_DIR) then makefolder(CONFIG_DIR) end
        writefile(CONFIG_FILE, HttpService:JSONEncode(data))
    end)
    return ok
end

--════════════════════════════════════════════════════════════════════════
-- IDENTIFY + TRACKER  (same core as v10.1)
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
        model = model,
        slug = slug, tier = tier, name = info.name, price = info.price,
        image = info.image,
        color = TIER_COLOR[tier] or TIER_COLOR[0], weight = WEIGHTS[slug],
        root = root, seat = seat,
        yard = nil, yardAt = 0,
        lastMoveTime = 0,
        hl = nil, bb = nil, lbl = nil,
        _visible = false, _buyable = false, _reason = "", _dist = 0,
        lastText = "",
    }
end

local function hideEntry(e)
    if not e._visible then return end
    e._visible = false
    if e.hl then e.hl.OutlineTransparency = 1 end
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
-- BUYABLE + RENDER HELPERS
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
    bb.Size = UDim2.fromOffset(280, 26)
    bb.AlwaysOnTop = true
    bb.MaxDistance = S.maxDist
    bb.LightInfluence = 0
    bb.Parent = PG

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.fromScale(1, 1)
    lbl.BackgroundColor3 = Color3.fromRGB(8, 18, 14)
    lbl.BackgroundTransparency = 0.35
    lbl.TextStrokeTransparency = 0.6
    lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
    lbl.TextTruncate = Enum.TextTruncate.AtEnd
    lbl.Font = Enum.Font.GothamBold
    lbl.TextColor3 = COLOR_DIMTEXT
    lbl.Parent = bb

    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 6)
    c.Parent = lbl

    e.bb, e.lbl = bb, lbl
end

local function ensureHighlight(e)
    if e.hl then return end
    local hl = Instance.new("Highlight")
    hl.Adornee = e.model
    hl.FillTransparency = 1
    hl.OutlineTransparency = 1
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Parent = PG
    e.hl = hl
end

local visibleList, textParts = {}, {}

local function buildText(e)
    table.clear(textParts)
    if S.showName  then textParts[#textParts + 1] = e.name end
    if S.showTier  then textParts[#textParts + 1] = (e.tier > 0 and ("[T" .. e.tier .. "]") or "[?]") end
    if S.showPrice and e.price > 0 then textParts[#textParts + 1] = fmtPrice(e.price) end
    if S.showWeight and e.weight then textParts[#textParts + 1] = ("W:%.3f"):format(e.weight) end
    if e._buyable == false and e._reason ~= "" then textParts[#textParts + 1] = "(" .. e._reason .. ")" end
    local text = table.concat(textParts, "  ")
    if S.showDist then text = text .. "  |  " .. fmtDist(e._dist) end
    return text
end

--════════════════════════════════════════════════════════════════════════
-- ANTI-RUBBERBAND TELEPORT
--════════════════════════════════════════════════════════════════════════
local function zeroVelocity(root)
    if not root then return end
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    root.Velocity = Vector3.zero
end

local function teleportCharacter(targetCFrame)
    local char = LP.Character
    if not char then return false, "No character" end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hum or not hrp then return false, "No humanoid/HRP" end

    if hum.Sit then hum.Sit = false end
    zeroVelocity(hrp)

    -- force physics state so the humanoid does not try to correct position
    hum:ChangeState(Enum.HumanoidStateType.Physics)

    if S.teleportSmooth then
        -- walk the character in a straight line. avoids server-side
        -- movement validation triggers from a single-frame position jump.
        local start = hrp.CFrame
        local dist = (targetCFrame.Position - start.Position).Magnitude
        local duration = math.clamp(dist / math.max(S.teleportSpeed, 20), 0.08, 1.5)
        local tween = TweenService:Create(hrp, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
            CFrame = targetCFrame
        })
        tween:Play()
        tween.Completed:Wait()
        zeroVelocity(hrp)
        hum:ChangeState(Enum.HumanoidStateType.GettingUp)
    else
        -- instant pivot with velocity zero and physics state already set
        char:PivotTo(targetCFrame)
        zeroVelocity(hrp)
        hum:ChangeState(Enum.HumanoidStateType.GettingUp)
    end
    return true
end

--════════════════════════════════════════════════════════════════════════
-- WINDUI WINDOW
--════════════════════════════════════════════════════════════════════════
local Window = WindUI:CreateWindow({
    Title = "Junk Mechanics | ESP",
    Author = "DeepDork",
    Folder = "JMCarESP_v11",
    Icon = "car",
    Theme = "Mellowsi",
    Size = UDim2.fromOffset(620, 520),
    Transparent = true,
    HideSearchBar = true,
    OpenButton = {
        Title = "Open ESP",
        CornerRadius = UDim.new(1, 0),
        StrokeThickness = 2,
        Enabled = true,
        Draggable = true,
        OnlyMobile = false,
        Scale = 0.5,
        Color = ColorSequence.new(Color3.fromHex("#00e5a0"), Color3.fromHex("#007a55")),
    },
    Topbar = { Height = 44, ButtonsType = "Mac" },
})

--════════════════════════════════════════════════════════════════════════
-- TABS
--════════════════════════════════════════════════════════════════════════
local Tabs = {
    Main = Window:Tab({ Title = "Main", Icon = "layout-grid" }),
    Teleport = Window:Tab({ Title = "Teleport", Icon = "map-pin" }),
    Filters = Window:Tab({ Title = "Filters", Icon = "filter" }),
    Display = Window:Tab({ Title = "Display", Icon = "eye" }),
    Settings = Window:Tab({ Title = "Settings", Icon = "settings" }),
}

--════════════════════════════════════════════════════════════════════════
-- MAIN TAB
--════════════════════════════════════════════════════════════════════════
local MainSection = Tabs.Main:Section({ Title = "ESP" })
MainSection:Toggle({
    Title = "Car ESP Enabled",
    Value = S.enabled,
    Callback = function(v) S.enabled = v end,
})

MainSection:Toggle({
    Title = "Show Unknown Cars",
    Value = S.showUnknown,
    Callback = function(v) S.showUnknown = v end,
})

MainSection:Input({
    Title = "Filter",
    Placeholder = "car name, e.g. supra",
    Value = S.nameFilter,
    Callback = function(v) S.nameFilter = v end,
})

local TierSection = Tabs.Main:Section({ Title = "Tiers" })
for tierId = 1, 5 do
    TierSection:Toggle({
        Title = "Tier " .. tierId,
        Value = S.tierFlags[tierId],
        Callback = function(v) S.tierFlags[tierId] = v end,
    })
end

local statusLabel = Tabs.Main:Section({ Title = "Status" }):Label({
    Title = "Tracked: 0 cars | in range: 0",
    Value = "",
})

--════════════════════════════════════════════════════════════════════════
-- FILTERS TAB
--════════════════════════════════════════════════════════════════════════
local FilterSection = Tabs.Filters:Section({ Title = "Availability" })
FilterSection:Toggle({
    Title = "Buyable Only",
    Value = S.onlyStationary,
    Callback = function(v) S.onlyStationary = v end,
})
FilterSection:Toggle({
    Title = "Junkyard Override",
    Value = S.junkyardBoost,
    Callback = function(v) S.junkyardBoost = v end,
})
FilterSection:Slider({
    Title = "Move Speed Cutoff",
    Value = { Min = 0, Max = 20, Default = S.velocityThreshold },
    Step = 0.1,
    Callback = function(v) S.velocityThreshold = v end,
})
FilterSection:Slider({
    Title = "Settle Time (s)",
    Value = { Min = 0, Max = 5, Default = S.settleTime },
    Step = 0.1,
    Callback = function(v) S.settleTime = v end,
})

local RangeSection = Tabs.Filters:Section({ Title = "Range" })
RangeSection:Slider({
    Title = "Max Distance",
    Value = { Min = 50, Max = 5000, Default = S.maxDist },
    Step = 50,
    Callback = function(v) S.maxDist = v end,
})
RangeSection:Slider({
    Title = "Max Labels",
    Value = { Min = 1, Max = 30, Default = S.maxVisibleLabels },
    Step = 1,
    Callback = function(v) S.maxVisibleLabels = math.floor(v) end,
})

--════════════════════════════════════════════════════════════════════════
-- DISPLAY TAB
--════════════════════════════════════════════════════════════════════════
local DisplaySection = Tabs.Display:Section({ Title = "Labels" })
DisplaySection:Slider({
    Title = "Text Size",
    Value = { Min = 8, Max = 24, Default = S.textSize },
    Step = 1,
    Callback = function(v) S.textSize = math.floor(v) end,
})
DisplaySection:Dropdown({
    Title = "Label Position",
    Values = { "Above", "Center" },
    Value = S.labelPos,
    Callback = function(v) S.labelPos = v end,
})

local FieldSection = Tabs.Display:Section({ Title = "Fields" })
for _, field in ipairs({ "showName", "showTier", "showPrice", "showWeight", "showDist" }) do
    FieldSection:Toggle({
        Title = field:gsub("show", ""),
        Value = S[field],
        Callback = function(v) S[field] = v end,
    })
end

--════════════════════════════════════════════════════════════════════════
-- SETTINGS TAB
--════════════════════════════════════════════════════════════════════════
local PerfSection = Tabs.Settings:Section({ Title = "Performance" })
PerfSection:Toggle({
    Title = "Screen Blur",
    Value = S.blurEnabled,
    Callback = function(v)
        S.blurEnabled = v
        local blur = Lighting:FindFirstChildOfClass("BlurEffect")
        if blur then blur.Enabled = v end
    end,
})
PerfSection:Slider({
    Title = "Update Rate (s)",
    Value = { Min = 0.05, Max = 0.3, Default = S.updateRate },
    Step = 0.01,
    Callback = function(v) S.updateRate = math.clamp(v, 0.05, 0.3) end,
})

local TeleportSection = Tabs.Settings:Section({ Title = "Teleport" })
TeleportSection:Toggle({
    Title = "Smooth Teleport",
    Value = S.teleportSmooth,
    Callback = function(v) S.teleportSmooth = v end,
})
TeleportSection:Slider({
    Title = "Smooth Speed (studs/s)",
    Value = { Min = 20, Max = 300, Default = S.teleportSpeed },
    Step = 10,
    Callback = function(v) S.teleportSpeed = v end,
})
TeleportSection:Slider({
    Title = "Offset Above Car",
    Value = { Min = 3, Max = 20, Default = S.teleportOffset },
    Step = 1,
    Callback = function(v) S.teleportOffset = v end,
})

local KeybindSection = Tabs.Settings:Section({ Title = "Keybinds" })
KeybindSection:Input({
    Title = "Toggle Panel Key",
    Placeholder = "RightShift",
    Value = S.keybindUI.Name,
    Callback = function(v)
        local kc = keycodeFromName(v)
        if kc then S.keybindUI = kc end
    end,
})
KeybindSection:Input({
    Title = "Toggle ESP Key",
    Placeholder = "Delete",
    Value = S.keybindESP.Name,
    Callback = function(v)
        local kc = keycodeFromName(v)
        if kc then S.keybindESP = kc end
    end,
})

local ConfigSection = Tabs.Settings:Section({ Title = "Config" })
ConfigSection:Button({
    Title = "Save Config",
    Callback = function()
        if saveConfig() then
            WindUI:Notify({ Title = "Config", Content = "Saved.", Duration = 2 })
        else
            WindUI:Notify({ Title = "Config", Content = "File API unavailable.", Duration = 3 })
        end
    end,
})
ConfigSection:Button({
    Title = "Load Config",
    Callback = function()
        loadConfig()
        WindUI:Notify({ Title = "Config", Content = "Loaded.", Duration = 2 })
    end,
})
ConfigSection:Button({
    Title = "Reset to Defaults",
    Callback = function()
        for k, v in pairs({
            enabled = true, showUnknown = true, maxDist = 2000, textSize = 12,
            showName = true, showTier = true, showPrice = false, showDist = true,
            showWeight = false, onlyStationary = true, velocityThreshold = 2,
            settleTime = 1.5, junkyardBoost = true, maxVisibleLabels = 10,
            labelPos = "Above", nameFilter = "", blurEnabled = false,
            updateRate = 0.1, teleportSmooth = true, teleportSpeed = 120,
            teleportOffset = 7,
        }) do S[k] = v end
        for i = 1, 5 do S.tierFlags[i] = true end
        WindUI:Notify({ Title = "Config", Content = "Reset.", Duration = 2 })
    end,
})

--════════════════════════════════════════════════════════════════════════
-- TELEPORT TAB  (sorted T5 -> T1)
--════════════════════════════════════════════════════════════════════════
local TeleportSection = Tabs.Teleport:Section({ Title = "Cars" })
local teleportCards = {}

local function refreshTeleport()
    -- wipe old cards
    for slug, card in pairs(teleportCards) do
        if card.Destroy then card:Destroy() end
    end
    teleportCards = {}

    -- collect nearest instance per slug with tier
    local bySlug = {}
    for m, ent in pairs(tracked) do
        if m.Parent and ent.root and ent.root.Parent then
            local d = ent._dist or 0
            local prev = bySlug[ent.slug]
            if not prev or d < prev.dist then
                bySlug[ent.slug] = { ent = ent, dist = d }
            end
        end
    end

    -- sort slugs by tier descending, then price descending
    local slugs = {}
    for slug in pairs(bySlug) do slugs[#slugs + 1] = slug end
    table.sort(slugs, function(a, b)
        local ea, eb = bySlug[a].ent, bySlug[b].ent
        if ea.tier ~= eb.tier then return ea.tier > eb.tier end
        return (ea.price or 0) > (eb.price or 0)
    end)

    for _, slug in ipairs(slugs) do
        local data = bySlug[slug]
        local ent = data.ent
        local dist = data.dist
        local card = TeleportSection:Button({
            Title = ent.name .. " [T" .. ent.tier .. "]",
            Desc = fmtPrice(ent.price) .. " | " .. fmtDist(dist),
            Icon = "car",
            Callback = function()
                local char = LP.Character
                if not char then return end
                local hrp = char:FindFirstChild("HumanoidRootPart")
                if not hrp then return end
                local targetPos = ent.root.Position + Vector3.new(0, S.teleportOffset, 0)
                local targetCFrame = CFrame.new(targetPos)
                local ok, err = teleportCharacter(targetCFrame)
                if ok then
                    WindUI:Notify({ Title = "Teleport", Content = "Moved to " .. ent.name, Duration = 2 })
                else
                    WindUI:Notify({ Title = "Teleport", Content = err or "Failed", Duration = 3 })
                end
            end,
        })
        teleportCards[slug] = card
    end
end

-- refresh teleport list when the tab is opened
Tabs.Teleport:OnClick(function()
    task.spawn(refreshTeleport)
end)

-- also refresh periodically while the teleport tab is visible
task.spawn(function()
    while true do
        task.wait(2)
        if Tabs.Teleport.Visible then
            refreshTeleport()
        end
    end
end)

--════════════════════════════════════════════════════════════════════════
-- BLUR SETUP
--════════════════════════════════════════════════════════════════════════
local oldBlur = Lighting:FindFirstChildOfClass("BlurEffect")
if oldBlur then oldBlur:Destroy() end
local blur = Instance.new("BlurEffect")
blur.Size = 18
blur.Enabled = S.blurEnabled
blur.Parent = Lighting

--════════════════════════════════════════════════════════════════════════
-- RENDER LOOP
--════════════════════════════════════════════════════════════════════════
local VEC_ABOVE  = Vector3.new(0, 3, 0)
local VEC_CENTER = Vector3.zero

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
                if myPos and root and root.Parent then
                    dist = (root.Position - myPos).Magnitude
                end
                e._dist = dist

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
            e.hl.OutlineTransparency = 1 - alpha

            if i <= S.maxVisibleLabels then
                ensureLabel(e)
                local text = buildText(e)
                if not e.bb.Enabled then e.bb.Enabled = true end
                if e.bb.Adornee == nil then e.bb.Adornee = e.model end
                if e.bb.MaxDistance ~= S.maxDist then e.bb.MaxDistance = S.maxDist end
                local wantOff = (S.labelPos == "Center") and VEC_CENTER or VEC_ABOVE
                if e.bb.StudsOffset ~= wantOff then e.bb.StudsOffset = wantOff end
                if text ~= e.lastText then
                    e.lbl.Text = text
                    e.lastText = text
                end
                if e.lbl.TextSize ~= S.textSize then e.lbl.TextSize = S.textSize end
                local tc = e._buyable and e.color or COLOR_DIMTEXT
                if e.lbl.TextColor3 ~= tc then e.lbl.TextColor3 = tc end
            else
                if e.bb and e.bb.Enabled then e.bb.Enabled = false end
            end
        end

        if now - lastStatus > 1 and statusLabel then
            lastStatus = now
            statusLabel:Set(("Tracked: %d cars  |  in range: %d"):format(trackedCount, #visibleList))
        end
    end
end)

--════════════════════════════════════════════════════════════════════════
-- KEYBINDS
--════════════════════════════════════════════════════════════════════════
UIS.InputBegan:Connect(function(inp, gp)
    if gp then return end
    if inp.KeyCode == S.keybindUI then
        Window:Toggle()
    elseif inp.KeyCode == S.keybindESP then
        S.enabled = not S.enabled
    end
end)

--════════════════════════════════════════════════════════════════════════
-- STARTUP
--════════════════════════════════════════════════════════════════════════
Window:SetToggleKey(S.keybindUI)
WindUI:Notify({
    Title = "Junk Mechanics ESP",
    Content = "Loaded. Toggle panel: " .. S.keybindUI.Name,
    Duration = 4,
    Icon = "check",
})
