--════════════════════════════════════════════════════════════════════════
-- car_esp_v10.luau
-- game: [UPD] Junk Mechanics | PlaceId 70435795041539
--
-- v10 CHANGELOG (on top of v9)
--   TELEPORT : New sidebar tab. Every car tracked in the world gets a live 3D
--              thumbnail card (ViewportFrame of the actual model) with name,
--              price, tier and live distance. Click a card to teleport to the
--              nearest instance of that car. Cards appear/disappear as cars
--              spawn/despawn; models that cannot be cloned fall back to a
--              tier-colored plate so the grid always works.
--   UI       : LITTLEBEE-style layout - left sidebar navigation + content
--              pane on the right, dark-green fintech palette by default
--              (new "Forest" accent, 6 palettes now). All v9 tabs kept.
--   MOBILE   : Auto-detects phones/tablets (small viewport and/or touch).
--              Window becomes compact and screen-centered, sidebar narrows,
--              teleport grid stays 2-column with the same look. Dragging is
--              clamped to the screen on both axes (mouse + touch).
--   CATALOG  : Verified against the full 74-vehicle list (names, tiers,
--              prices all match).
--
-- v9 NOTES
--   PERF    : - Highlight + Billboard are created LAZILY (only for cars that
--               actually become visible). Unknown/off-screen cars cost ~0.
--             - Bounding-box scan removed from the render loop; the root part
--               and the seat are cached once at registration. Distance, speed
--               and occupancy checks now touch a single cached instance.
--             - Junkyard detection cached per-car (hierarchy rarely changes).
--             - All label / highlight property writes are change-guarded:
--               nothing is written to the GPU unless a value really changed.
--             - Reused scratch tables (visibleList / textParts) - no GC churn.
--             - Screen blur is now OPTIONAL and OFF by default (big FPS win).
--             - Update rate adjustable in Settings (default 10 Hz).
--   KEYS    : RIGHT SHIFT = toggle panel (rebindable) | DELETE = toggle ESP
--             (rebindable) - set them in the Settings tab.
--════════════════════════════════════════════════════════════════════════

local Players      = game:GetService("Players")
local RS           = game:GetService("ReplicatedStorage")
local RunService   = game:GetService("RunService")
local UIS          = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local WS           = game:GetService("Workspace")
local Lighting     = game:GetService("Lighting")
local HttpService  = game:GetService("HttpService")

local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")

--════════════════════════════════════════════════════════════════════════
-- HARDCODED CATALOG
--════════════════════════════════════════════════════════════════════════
local CATALOG = {
    ["volkswald-bite-classic"]={name="Volkswald Bite Classic",tier=1,price=8500},
    ["chevy"]={name="Chevlon Sparc",tier=1,price=9000},
    ["volkswagen-mk4"]={name="Volkswald Vetta MK4",tier=1,price=10500},
    ["expedition-2003"]={name="Falcon Experian",tier=1,price=12100},
    ["deep-warner"]={name="Deep Warner",tier=1,price=13500},
    ["civic"]={name="Hondo Civix",tier=1,price=14000},
    ["camry"]={name="Tonyoda Camrio",tier=1,price=16200},
    ["cobalt"]={name="Chevlon Cobble",tier=2,price=23400},
    ["audi"]={name="Avanti A4",tier=2,price=30500},
    ["bmw-320i"]={name="Bavari 320i",tier=2,price=37700},
    ["sabre-900"]={name="Sabre 900 Turbo",tier=2,price=42000},
    ["volkswagen-mk7"]={name="Volkswald Golfo GTI MK7",tier=2,price=45000},
    ["el-paso"]={name="Chevlon El Paso SS",tier=2,price=47000},
    ["civix-rk"]={name="Civix RK",tier=2,price=48500},
    ["cooper-s"]={name="Minton Club S",tier=2,price=48500},
    ["bmw-e36"]={name="Bavari 325 E36",tier=2,price=52700},
    ["mazda-miata-na"]={name="Mizdo Miato",tier=2,price=52700},
    ["rx8"]={name="Mizdo XR-8",tier=2,price=52700},
    ["hondo-integral"]={name="Hondo Integral",tier=2,price=55700},
    ["revolution"]={name="Revolution",tier=2,price=56500},
    ["subaru"]={name="Subari WRX",tier=3,price=60600},
    ["toyota-gr-corolla"]={name="Toyoda GR Corolo",tier=3,price=60600},
    ["ford"]={name="Falcon Foco RS",tier=3,price=75500},
    ["mustang"]={name="Falcon Stallion GT",tier=3,price=89000},
    ["falcon-f150"]={name="Falcon F-150 Thunderbolt",tier=3,price=98000},
    ["nissan"]={name="Nitson 350Z",tier=3,price=101800},
    ["toyota-supra-mk3"]={name="Tonyoda Supro",tier=3,price=101800},
    ["s2000"]={name="Hondo R2000",tier=3,price=104000},
    ["lexus-is350"]={name="Leksoh IZ 350",tier=3,price=105000},
    ["300-srt8"]={name="Crylon 300 S8",tier=3,price=113500},
    ["gro-juzge"]={name="GRO Juzge",tier=3,price=118000},
    ["camaro"]={name="Chevlon Camero SS",tier=3,price=125000},
    ["cadicol-bts-5"]={name="Cadicol BTS-5",tier=3,price=129000},
    ["dodge-charger"]={name="Bull Pursuit SRT 392",tier=3,price=135000},
    ["bavari-346-je"]={name="Bavari 346 Junk Edition",tier=3,price=150000},
    ["mercer-190i"]={name="Mercer 190i",tier=3,price=150000},
    ["bavaris-w2"]={name="Bavari W2",tier=3,price=175000},
    ["corbeta-s6"]={name="Chevlon Corbeta S6",tier=4,price=167500},
    ["phoenix-firehawk"]={name="Phoenix Firehawk",tier=4,price=167500},
    ["aston-2018"]={name="Anto Marto",tier=4,price=196000},
    ["cobra-apt"]={name="Falcon Stallion Cobra APT",tier=4,price=215000},
    ["bmw"]={name="Bavari W4",tier=4,price=250000},
    ["pursuit-1970"]={name="Bull Pursuit R/T '70",tier=4,price=250000},
    ["honda-nsx"]={name="Hondo NZX",tier=4,price=284500},
    ["dtx-777"]={name="DTX 777",tier=4,price=300000},
    ["hot-rod"]={name="Falcon Deuce Roadster",tier=4,price=302000},
    ["fury"]={name="Plymont Fury",tier=4,price=302000},
    ["avanti-rz-k8"]={name="Avanti RZ K8",tier=4,price=320000},
    ["mercer-m21"]={name="Mercer M21",tier=4,price=320000},
    ["mercedes-sl650"]={name="Mercer SL650",tier=4,price=320000},
    ["deep-stormclaw"]={name="Deep Stormclaw",tier=4,price=340700},
    ["nissan-gtr"]={name="Nitson GR-T",tier=4,price=394000},
    ["viper-2016"]={name="Vipz-16",tier=4,price=450000},
    ["camero-priest"]={name="Chevlon Camero Priest",tier=4,price=525000},
    ["mercedes"]={name="Mercer AMV TG-S",tier=5,price=619800},
    ["cobra-rt500"]={name="Falcon Stallion Cobra RT500",tier=5,price=705000},
    ["avanti-r8"]={name="Avanti R8",tier=5,price=728000},
    ["corbeta-sr1"]={name="Chevlon Corbeta SR1",tier=5,price=867500},
    ["bull-pursuit-hellhack"]={name="Bull Pursuit Hellhack",tier=5,price=920000},
    ["monarch-gxl"]={name="Mercer Monarch GXL",tier=5,price=930000},
    ["bullhorn-rt10"]={name="Bullhorn RT 10",tier=5,price=1000000},
    ["mclaren-570s"]={name="Loren 570Z",tier=5,price=1050000},
    ["ford-gt"]={name="Falcon TG",tier=5,price=1250000},
    ["deep-hellhack"]={name="Deep Hellhack",tier=5,price=1345000},
    ["leksoh-lpr"]={name="Leksoh LPR",tier=5,price=1380000},
    ["mclaren-765lt"]={name="Loren 765LZ",tier=5,price=1450000},
    ["cavaretti-512"]={name="Cavaretti Pelirogo 512",tier=5,price=1700000},
    ["ferdinand-119-cs"]={name="Ferdinand 119 CS",tier=5,price=2500000},
    ["ferdinand-119-rsr3"]={name="Ferdinand 119 RSR3",tier=5,price=2500000},
    ["mazda-787b"]={name="Mizdo 787B",tier=5,price=2500000},
    ["mosler-mt900"]={name="Mordell MT900",tier=5,price=2800000},
    ["pegaso-gallante"]={name="Pegaso Gallante SL",tier=5,price=3428000},
    ["pegaso-tornado-gro"]={name="Pegaso Tornado GRO",tier=5,price=3428000},
    ["mercer-tk-lt"]={name="Mercer TK-LT",tier=5,price=4500000},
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
    [2]=Color3.fromRGB(140,255,140),
    [3]=Color3.fromRGB(120,220,255),
    [4]=Color3.fromRGB(200,140,255),
    [5]=Color3.fromRGB(255,196, 80),
}

--════════════════════════════════════════════════════════════════════════
-- SETTINGS + CONFIG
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
    labelPos          = "Above",   -- "Above" | "Center"
    nameFilter        = "",        -- empty = show everything
    blurEnabled       = false,     -- OFF by default: blur eats FPS
    updateRate        = 0.1,       -- seconds between render ticks
    accentIndex       = 1,
    keybindUI         = Enum.KeyCode.RightShift,
    keybindESP        = Enum.KeyCode.Delete,
}

local CONFIG_DIR  = "JMCarESP_v10"
local CONFIG_FILE = CONFIG_DIR .. "/config.json"
local HAS_FS = (writefile ~= nil) and (readfile ~= nil) and (isfolder ~= nil) and (makefolder ~= nil)

local function keycodeFromName(name)
    if not name then return nil end
    for _, item in ipairs(Enum.KeyCode:GetEnumItems()) do
        if item.Name == name then return item end
    end
    return nil
end

-- Load saved config (merge only known keys so a corrupt file can't break us)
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
            local numbers = {maxDist=1,textSize=1,velocityThreshold=1,settleTime=1,
                maxVisibleLabels=1,updateRate=1,accentIndex=1}
            for k in pairs(numbers) do
                if type(data[k]) == "number" then S[k] = data[k] end
            end
            for _, k in ipairs({"enabled","showUnknown","showName","showTier","showPrice",
                "showDist","showWeight","onlyStationary","junkyardBoost","blurEnabled"}) do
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
    }
    local ok = pcall(function()
        if not isfolder(CONFIG_DIR) then makefolder(CONFIG_DIR) end
        writefile(CONFIG_FILE, HttpService:JSONEncode(data))
    end)
    return ok
end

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
    for slug, info in pairs(SlugIndex) do
        if n:find(norm(slug)) or n:find(norm(info.name)) then return slug end
    end
    return nil
end

local function getVehicleModel(inst)
    if inst:IsA("VehicleSeat") or inst:IsA("Seat") then
        local p = inst.Parent
        while p and p ~= WS do
            if p:IsA("Model") then return p end
            p = p.Parent
        end
    end
    if inst:IsA("Model") then
        if inst:FindFirstChildWhichIsA("VehicleSeat", true) or inst:FindFirstChildWhichIsA("Seat", true) then return inst end
        local pr = inst:FindFirstChildWhichIsA("ProximityPrompt", true)
        if pr and (pr.ActionText:lower():find("drive") or pr.ActionText:lower():find("enter")) then return inst end
        local n = norm(inst.Name)
        if NameToSlug[n] then return inst end
        for slug, info in pairs(SlugIndex) do
            if n:find(norm(slug)) or n:find(norm(info.name)) then return inst end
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
        if p:GetAttribute("Junkyard") or p:GetAttribute("ForSale") or p:GetAttribute("Buyable") then return true end
        p = p.Parent; steps = steps + 1
    end
    for _, key in ipairs({"ForSale","Buyable","Junkyard","Stock","Price","ForSalePrice"}) do
        if model:GetAttribute(key) ~= nil then return true end
    end
    return false
end

--════════════════════════════════════════════════════════════════════════
-- TRACKER  (lazy visuals, cached root/seat/junkyard - cheap per tick)
--════════════════════════════════════════════════════════════════════════
local tracked = {}

local function makeEntry(model, slug)
    local info, tier
    if slug and SlugIndex[slug] then
        info, tier = SlugIndex[slug], SlugIndex[slug].tier
    else
        info, tier = {name = "Unknown Car", price = 0}, 0
    end

    -- Cache the root part ONCE. The old version re-ran FindFirstChildWhichIsA
    -- (a full tree walk) for every car, every tick.
    local root = model.PrimaryPart
    if not (root and root:IsA("BasePart")) then
        root = model:FindFirstChild("DriveSeat") or model:FindFirstChildWhichIsA("BasePart", true)
    end
    -- Cache the first seat so the occupancy check is a single property read.
    local seat = model:FindFirstChildWhichIsA("VehicleSeat", true) or model:FindFirstChildWhichIsA("Seat", true)

    return {
        model = model,
        slug = slug, tier = tier, name = info.name, price = info.price,
        color = TIER_COLOR[tier] or TIER_COLOR[0], weight = WEIGHTS[slug],
        root = root, seat = seat,
        yard = nil,            -- junkyard flag, resolved lazily on first use
        lastMoveTime = 0,
        hl = nil, bb = nil, lbl = nil,   -- visuals created only when visible
        _visible = false, _buyable = false, _reason = "", _dist = 0,
        lastText = "",
    }
end

local function destroyLabel(e)
    if e.bb then e.bb:Destroy(); e.bb = nil; e.lbl = nil end
end

local function hideEntry(e)
    if not e._visible then return end   -- already hidden, skip the writes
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

-- Initial scan (once) + live listeners, no polling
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
-- BUYABLE CHECK  (all state reads hit the cached root/seat, not the tree)
--════════════════════════════════════════════════════════════════════════
local function isBuyable(model, e, now)
    if e.yard == nil then e.yard = isInJunkyard(model) end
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

local function ensureLabel(e)
    if e.bb then return end
    local bb = Instance.new("BillboardGui")
    bb.Size = UDim2.fromOffset(260, 28)
    bb.AlwaysOnTop = true
    bb.MaxDistance = S.maxDist
    bb.LightInfluence = 0
    bb.Parent = PG  -- BillboardGui must be parented to render; Adornee is set when shown

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.fromScale(1, 1)
    lbl.BackgroundTransparency = 1
    lbl.TextStrokeTransparency = 0.8
    lbl.Font = Enum.Font.GothamBold
    lbl.Parent = bb

    e.bb, e.lbl = bb, lbl
end

local function ensureHighlight(e)
    if e.hl then return end
    local hl = Instance.new("Highlight")
    hl.Adornee = e.model          -- must point at the car model to render
    hl.FillTransparency = 1
    hl.OutlineTransparency = 1
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Parent = PG
    e.hl = hl
end

--════════════════════════════════════════════════════════════════════════
-- RENDER HELPERS
--════════════════════════════════════════════════════════════════════════
local COLOR_INACTIVE = Color3.fromRGB(90, 90, 90)
local COLOR_DIMTEXT  = Color3.fromRGB(140, 140, 140)

local function fmtDist(d)
    if d >= 1000 then return ("%.2fkm"):format(d / 1000) end
    return ("%dm"):format(math.floor(d))
end

local function fmtPrice(n)
    local s = tostring(math.floor(n))
    return "$" .. (s:reverse():gsub("(%d%d%d)", "%1,"):reverse())
end

-- Reused scratch tables: zero garbage per tick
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
-- UI STATE SHARED WITH THE RENDER LOOP
--════════════════════════════════════════════════════════════════════════
local uiStatus = nil      -- "Tracked: N" label in the Main tab

--════════════════════════════════════════════════════════════════════════
-- UI LIBRARY  (LITTLEBEE-style: left sidebar nav + content pane, dark green)
--════════════════════════════════════════════════════════════════════════
local ACCENTS = {
    {name = "Forest",  a = Color3.fromRGB(22, 199, 132), b = Color3.fromRGB(13, 148, 106)},
    {name = "Nebula",  a = Color3.fromRGB(168, 85, 247), b = Color3.fromRGB(236, 72, 153)},
    {name = "Ocean",   a = Color3.fromRGB(59, 130, 246), b = Color3.fromRGB(34, 211, 238)},
    {name = "Emerald", a = Color3.fromRGB(16, 185, 129), b = Color3.fromRGB(132, 204, 22)},
    {name = "Sunset",  a = Color3.fromRGB(249, 115, 22), b = Color3.fromRGB(251, 191, 36)},
    {name = "Crimson", a = Color3.fromRGB(239, 68, 68),  b = Color3.fromRGB(244, 114, 182)},
}

local THEME = {
    accent  = Color3.fromRGB(22, 199, 132),
    accent2 = Color3.fromRGB(13, 148, 106),
    bg      = Color3.fromRGB(10, 21, 17),
    card    = Color3.fromRGB(18, 33, 27),
    cardHi  = Color3.fromRGB(26, 46, 38),
    text    = Color3.fromRGB(235, 245, 240),
    dim     = Color3.fromRGB(132, 155, 146),
    stroke  = Color3.fromRGB(255, 255, 255),
    off     = Color3.fromRGB(66, 92, 80),
}

local DEFAULTS = {
    enabled = true, showUnknown = true, maxDist = 2000, textSize = 12,
    showName = true, showTier = true, showPrice = false, showDist = true,
    showWeight = false, onlyStationary = true, velocityThreshold = 2,
    settleTime = 1.5, junkyardBoost = true, maxVisibleLabels = 10,
    labelPos = "Above", nameFilter = "", blurEnabled = false,
    updateRate = 0.1, accentIndex = 1,
    keybindUI = Enum.KeyCode.RightShift, keybindESP = Enum.KeyCode.Delete,
}

-- device scaling (phones / tablets get a compact, centered window) ----------
local camera = WS.CurrentCamera
local viewX  = (camera and camera.ViewportSize.X) or 1280
local IS_MOBILE = (viewX < 700) or (UIS.TouchEnabled and viewX < 1024)

local SIDE_W    = IS_MOBILE and 62  or 110
local WIN_W     = IS_MOBILE and 320 or 470
local WIN_H     = IS_MOBILE and 380 or 420
local HDR_H     = 40
local CELL_H    = IS_MOBILE and 96  or 108

local OPEN_SIZE = UDim2.fromOffset(WIN_W, WIN_H)
local MIN_SIZE  = UDim2.fromOffset(WIN_W, 46)

local blur = Instance.new("BlurEffect")
blur.Size = 18
blur.Enabled = false
blur.Parent = Lighting

local gui = Instance.new("ScreenGui")
gui.Name = "JMCarESP_v10"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 100
gui.Parent = PG

-- refresh registries -------------------------------------------------------
local REFRESHERS = {}        -- every widget refresh (config reset / ESP flips)
local THEME_FNS = {}         -- widgets that repaint accent colors
local keybindConsumers = {}  -- active key-capture consumers (rebinding)

-- small helpers --------------------------------------------------------------
local function corner(inst, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 12)
    c.Parent = inst
end

local function stroke(inst, col, th, trans)
    local s = Instance.new("UIStroke")
    s.Color = col or THEME.stroke
    s.Thickness = th or 1
    s.Transparency = trans or 0.8
    s.Parent = inst
    return s
end

local function shade(c, f)
    return Color3.new(
        math.clamp(c.R * f, 0, 1),
        math.clamp(c.G * f, 0, 1),
        math.clamp(c.B * f, 0, 1)
    )
end

local function hover(inst)
    local target = inst.BackgroundColor3
    inst.MouseEnter:Connect(function()
        TweenService:Create(inst, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {BackgroundColor3 = shade(target, 1.3)}):Play()
    end)
    inst.MouseLeave:Connect(function()
        TweenService:Create(inst, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {BackgroundColor3 = target}):Play()
    end)
end

local function toast(msg)
    local t = Instance.new("TextLabel")
    t.Size = UDim2.fromOffset(240, 36)
    t.Position = UDim2.new(0.5, -120, 1, -90)
    t.BackgroundColor3 = THEME.card
    t.TextColor3 = THEME.text
    t.TextSize = 13
    t.Font = Enum.Font.GothamBold
    t.Text = msg
    t.BorderSizePixel = 0
    t.ZIndex = 50
    corner(t, 10)
    stroke(t, THEME.stroke, 1, 0.85)
    t.Parent = gui
    t.BackgroundTransparency = 1
    t.TextTransparency = 1
    TweenService:Create(t, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        {BackgroundTransparency = 0.1, TextTransparency = 0}):Play()
    task.delay(1.8, function()
        local tw = TweenService:Create(t, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
            {BackgroundTransparency = 1, TextTransparency = 1})
        tw:Play()
        tw.Completed:Wait()
        t:Destroy()
    end)
end

-- window chrome ---------------------------------------------------------------
local win = Instance.new("CanvasGroup")
win.Size = OPEN_SIZE
if IS_MOBILE then
    win.Position = UDim2.new(0.5, -WIN_W / 2, 0.5, -WIN_H / 2)
else
    win.Position = UDim2.fromOffset(20, 60)
end
win.BackgroundColor3 = THEME.bg
win.BackgroundTransparency = 0.06
win.BorderSizePixel = 0
win.GroupTransparency = 1   -- faded in at startup
win.ClipsDescendants = true
win.Parent = gui
corner(win, 14)
stroke(win, THEME.stroke, 1.5, 0.85)

-- forward declarations
local currentTab = 1
local selectTab
local refreshTeleport
local applyTheme

-- left sidebar -----------------------------------------------------------------
local side = Instance.new("Frame")
side.Size = UDim2.new(0, SIDE_W, 1, 0)
side.BackgroundColor3 = THEME.card
side.BackgroundTransparency = 0.4
side.BorderSizePixel = 0
side.Parent = win
corner(side, 14)

local logo = Instance.new("TextLabel")
logo.Size = UDim2.new(1, -16, 0, 36)
logo.Position = UDim2.fromOffset(10, 8)
logo.BackgroundTransparency = 1
logo.Text = IS_MOBILE and "ESP" or "CAR ESP"
logo.TextColor3 = THEME.accent
logo.TextSize = IS_MOBILE and 13 or 15
logo.Font = Enum.Font.GothamBold
logo.TextXAlignment = Enum.TextXAlignment.Left
logo.Parent = side

local navList = Instance.new("Frame")
navList.Size = UDim2.new(1, -12, 1, -60)
navList.Position = UDim2.fromOffset(6, 50)
navList.BackgroundTransparency = 1
navList.Parent = side
local nl = Instance.new("UIListLayout")
nl.Padding = UDim.new(0, 6)
nl.Parent = navList

local NAV = {"Main", "Teleport", "Filters", "Display", "Settings"}
local navButtons = {}

for i, name in ipairs(NAV) do
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, 0, 0, IS_MOBILE and 32 or 34)
    b.BackgroundColor3 = THEME.card
    b.BackgroundTransparency = 0.25
    b.Text = IS_MOBILE and name:sub(1, 4):upper() or name:upper()
    b.TextColor3 = THEME.dim
    b.TextSize = IS_MOBILE and 10 or 12
    b.Font = Enum.Font.GothamBold
    b.BorderSizePixel = 0
    b.AutoButtonColor = false
    b.Parent = navList
    corner(b, 8)
    navButtons[i] = b

    b.MouseButton1Click:Connect(function()
        if selectTab then selectTab(i) end
    end)
    b.MouseEnter:Connect(function()
        if i ~= currentTab then b.TextColor3 = shade(THEME.dim, 1.35) end
    end)
    b.MouseLeave:Connect(function()
        if i ~= currentTab then b.TextColor3 = THEME.dim end
    end)
end

local verTag = Instance.new("TextLabel")
verTag.Size = UDim2.new(1, -16, 0, 14)
verTag.Position = UDim2.new(0, 10, 1, -20)
verTag.BackgroundTransparency = 1
verTag.Text = "v10"
verTag.TextColor3 = THEME.dim
verTag.TextSize = 10
verTag.Font = Enum.Font.GothamBold
verTag.TextXAlignment = Enum.TextXAlignment.Left
verTag.Parent = side

-- content area + header strip ----------------------------------------------------
local mainArea = Instance.new("Frame")
mainArea.Size = UDim2.new(1, -SIDE_W, 1, 0)
mainArea.Position = UDim2.fromOffset(SIDE_W, 0)
mainArea.BackgroundTransparency = 1
mainArea.Parent = win

local hdr = Instance.new("Frame")
hdr.Size = UDim2.new(1, 0, 0, HDR_H)
hdr.BackgroundTransparency = 1
hdr.Parent = mainArea

local hdrTitle = Instance.new("TextLabel")
hdrTitle.Size = UDim2.new(1, -130, 1, 0)
hdrTitle.Position = UDim2.fromOffset(12, 0)
hdrTitle.BackgroundTransparency = 1
hdrTitle.Text = "MAIN"
hdrTitle.TextColor3 = THEME.text
hdrTitle.TextSize = 14
hdrTitle.Font = Enum.Font.GothamBold
hdrTitle.TextXAlignment = Enum.TextXAlignment.Left
hdrTitle.Parent = hdr

local espPill = Instance.new("TextButton")
espPill.Size = UDim2.fromOffset(52, 24)
espPill.Position = UDim2.new(1, -118, 0.5, -12)
espPill.BackgroundColor3 = THEME.accent
espPill.Text = "ON"
espPill.TextColor3 = Color3.new(1, 1, 1)
espPill.TextSize = 12
espPill.Font = Enum.Font.GothamBold
espPill.BorderSizePixel = 0
espPill.AutoButtonColor = false
espPill.Parent = hdr
corner(espPill, 12)

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.fromOffset(24, 24)
minBtn.Position = UDim2.new(1, -60, 0.5, -12)
minBtn.BackgroundColor3 = THEME.card
minBtn.Text = "-"
minBtn.TextColor3 = THEME.text
minBtn.TextSize = 16
minBtn.Font = Enum.Font.GothamBold
minBtn.BorderSizePixel = 0
minBtn.AutoButtonColor = false
minBtn.Parent = hdr
corner(minBtn, 8)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(24, 24)
closeBtn.Position = UDim2.new(1, -32, 0.5, -12)
closeBtn.BackgroundColor3 = THEME.card
closeBtn.Text = "X"
closeBtn.TextColor3 = THEME.text
closeBtn.TextSize = 14
closeBtn.Font = Enum.Font.GothamBold
closeBtn.BorderSizePixel = 0
closeBtn.AutoButtonColor = false
closeBtn.Parent = hdr
corner(closeBtn, 8)

local function refreshESP()
    espPill.Text = S.enabled and "ON" or "OFF"
    espPill.BackgroundColor3 = S.enabled and THEME.accent or THEME.off
    espPill.TextColor3 = S.enabled and Color3.new(1, 1, 1) or THEME.text
end
refreshESP()
THEME_FNS[#THEME_FNS + 1] = refreshESP
REFRESHERS[#REFRESHERS + 1] = refreshESP

-- tab content frames ---------------------------------------------------------------
local tabFrames = {}
local tpGrid = nil   -- teleport tab uses a card grid instead of a list

for i, name in ipairs(NAV) do
    local sf = Instance.new("ScrollingFrame")
    sf.Size = UDim2.new(1, 0, 1, -HDR_H)
    sf.Position = UDim2.fromOffset(0, HDR_H)
    sf.BackgroundTransparency = 1
    sf.BorderSizePixel = 0
    sf.ScrollBarThickness = 3
    sf.ScrollBarImageTransparency = 0.5
    sf.CanvasSize = UDim2.new()
    sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
    sf.Visible = (i == 1)

    if name == "Teleport" then
        tpGrid = sf
        local grid = Instance.new("UIGridLayout")
        grid.CellSize = UDim2.new(0.5, -6, 0, CELL_H)
        grid.CellPadding = UDim2.new(0, 6, 0, 6)
        grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
        grid.SortOrder = Enum.SortOrder.LayoutOrder
        grid.Parent = sf
    else
        local l = Instance.new("UIListLayout")
        l.Padding = UDim.new(0, 8)
        l.Parent = sf
    end

    local p = Instance.new("UIPadding")
    p.PaddingTop = UDim.new(0, 6)
    p.PaddingLeft = UDim.new(0, 12)
    p.PaddingRight = UDim.new(0, 12)
    p.PaddingBottom = UDim.new(0, 12)
    p.Parent = sf

    sf.Parent = mainArea
    tabFrames[i] = sf
end

selectTab = function(idx)
    currentTab = idx
    for i = 1, #NAV do
        tabFrames[i].Visible = (i == idx)
        navButtons[i].BackgroundColor3 = (i == idx) and THEME.accent or THEME.card
        navButtons[i].BackgroundTransparency = (i == idx) and 0.12 or 0.25
        navButtons[i].TextColor3 = (i == idx) and Color3.new(1, 1, 1) or THEME.dim
    end
    hdrTitle.Text = NAV[idx]:upper()
    if idx == 2 and refreshTeleport then
        task.spawn(refreshTeleport)   -- instant refresh when opening Teleport
    end
end

-- sidebar repaints with the accent theme
THEME_FNS[#THEME_FNS + 1] = function()
    logo.TextColor3 = THEME.accent
    verTag.TextColor3 = THEME.dim
    if selectTab then selectTab(currentTab) end
end

-- widget builders ----------------------------------------------------------------
local function mkSection(parent, text)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 0, 16)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = THEME.dim
    lbl.TextSize = 11
    lbl.Font = Enum.Font.GothamBold
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = parent
end

local function mkToggle(parent, label, get, set)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 34)
    btn.BackgroundColor3 = THEME.card
    btn.BackgroundTransparency = 0.25
    btn.Text = ""
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.Parent = parent
    corner(btn, 10)

    local txt = Instance.new("TextLabel")
    txt.Size = UDim2.new(1, -70, 1, 0)
    txt.Position = UDim2.fromOffset(12, 0)
    txt.BackgroundTransparency = 1
    txt.Text = label
    txt.TextColor3 = THEME.text
    txt.TextSize = 13
    txt.Font = Enum.Font.Gotham
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.Parent = btn

    local ind = Instance.new("Frame")
    ind.Size = UDim2.fromOffset(38, 20)
    ind.Position = UDim2.new(1, -50, 0.5, -10)
    ind.BackgroundColor3 = THEME.off
    ind.BorderSizePixel = 0
    ind.Parent = btn
    corner(ind, 10)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.fromOffset(14, 14)
    knob.Position = UDim2.fromOffset(3, 3)
    knob.BackgroundColor3 = Color3.new(1, 1, 1)
    knob.BorderSizePixel = 0
    knob.Parent = ind
    corner(knob, 7)

    local function refresh()
        local on = get()
        ind.BackgroundColor3 = on and THEME.accent or THEME.off
        TweenService:Create(knob, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {Position = on and UDim2.fromOffset(21, 3) or UDim2.fromOffset(3, 3)}):Play()
    end
    refresh()
    THEME_FNS[#THEME_FNS + 1] = refresh
    REFRESHERS[#REFRESHERS + 1] = refresh

    btn.MouseButton1Click:Connect(function()
        set(not get())
        refresh()
    end)
    hover(btn)
    return btn
end

local function mkSlider(parent, label, min, max, decimals, get, set)
    local step = 10 ^ (-decimals)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 44)
    row.BackgroundColor3 = THEME.card
    row.BackgroundTransparency = 0.25
    row.BorderSizePixel = 0
    row.Parent = parent
    corner(row, 10)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -24, 0, 16)
    lbl.Position = UDim2.fromOffset(12, 6)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3 = THEME.text
    lbl.TextSize = 13
    lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -24, 0, 4)
    track.Position = UDim2.new(0, 12, 1, -16)
    track.BackgroundColor3 = THEME.off
    track.BorderSizePixel = 0
    track.Parent = row
    corner(track, 2)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = THEME.accent
    fill.BorderSizePixel = 0
    fill.Parent = track
    corner(fill, 2)

    local thumb = Instance.new("Frame")
    thumb.Size = UDim2.fromOffset(14, 14)
    thumb.AnchorPoint = Vector2.new(0.5, 0.5)
    thumb.Position = UDim2.new(0, 0, 0.5, 0)
    thumb.BackgroundColor3 = Color3.new(1, 1, 1)
    thumb.BorderSizePixel = 0
    thumb.Parent = track
    corner(thumb, 7)

    local function refresh()
        local v = get()
        local a = math.clamp((v - min) / (max - min), 0, 1)
        fill.Size = UDim2.new(a, 0, 1, 0)
        thumb.Position = UDim2.new(a, 0, 0.5, 0)
        lbl.Text = ("%s: %s"):format(label, ("%." .. decimals .. "f"):format(v))
    end
    refresh()
    THEME_FNS[#THEME_FNS + 1] = function() fill.BackgroundColor3 = THEME.accent end
    REFRESHERS[#REFRESHERS + 1] = refresh

    local dragging = false
    local function setFromX(x)
        local abs = track.AbsolutePosition.X
        local wid = math.max(track.AbsoluteSize.X, 1)
        local a = math.clamp((x - abs) / wid, 0, 1)
        local v = math.floor((min + a * (max - min)) / step + 0.5) * step
        set(v)
        refresh()
    end
    track.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            setFromX(i.Position.X)
        end
    end)
    UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            setFromX(i.Position.X)
        end
    end)
    UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
    return row
end

local function mkDropdown(parent, label, options, get, set)
    local container = Instance.new("Frame")
    container.Size = UDim2.new(1, 0, 0, 34)
    container.BackgroundTransparency = 1
    container.Parent = parent

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 34)
    btn.BackgroundColor3 = THEME.card
    btn.BackgroundTransparency = 0.25
    btn.Text = ""
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.Parent = container
    corner(btn, 10)

    local txt = Instance.new("TextLabel")
    txt.Size = UDim2.new(1, -110, 1, 0)
    txt.Position = UDim2.fromOffset(12, 0)
    txt.BackgroundTransparency = 1
    txt.Text = label
    txt.TextColor3 = THEME.text
    txt.TextSize = 13
    txt.Font = Enum.Font.Gotham
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.Parent = btn

    local value = Instance.new("TextLabel")
    value.Size = UDim2.new(0, 80, 1, 0)
    value.Position = UDim2.new(1, -108, 0, 0)
    value.BackgroundTransparency = 1
    value.Text = tostring(get())
    value.TextColor3 = THEME.accent
    value.TextSize = 12
    value.Font = Enum.Font.GothamBold
    value.TextXAlignment = Enum.TextXAlignment.Right
    value.Parent = btn

    local arrow = Instance.new("TextLabel")
    arrow.Size = UDim2.fromOffset(18, 18)
    arrow.Position = UDim2.new(1, -26, 0.5, -9)
    arrow.BackgroundTransparency = 1
    arrow.Text = "v"
    arrow.TextColor3 = THEME.dim
    arrow.TextSize = 12
    arrow.Font = Enum.Font.GothamBold
    arrow.Parent = btn

    local list = Instance.new("Frame")
    list.Size = UDim2.new(1, 0, 0, 0)
    list.BackgroundTransparency = 1
    list.Visible = false
    list.Parent = container

    local ll = Instance.new("UIListLayout")
    ll.Padding = UDim.new(0, 4)
    ll.Parent = list

    local function refresh()
        value.Text = tostring(get())
    end
    REFRESHERS[#REFRESHERS + 1] = refresh
    THEME_FNS[#THEME_FNS + 1] = function() value.TextColor3 = THEME.accent end

    local open = false
    local function setOpen(o)
        open = o
        local listH = #options * 30 + (#options - 1) * 4 + 6
        list.Visible = o
        list.Size = UDim2.new(1, 0, 0, o and listH or 0)
        container.Size = UDim2.new(1, 0, 0, o and (34 + listH) or 34)
        arrow.Text = o and "^" or "v"
    end

    btn.MouseButton1Click:Connect(function() setOpen(not open) end)

    for _, opt in ipairs(options) do
        local ob = Instance.new("TextButton")
        ob.Size = UDim2.new(1, 0, 0, 30)
        ob.BackgroundColor3 = THEME.cardHi
        ob.BackgroundTransparency = 0.2
        ob.Text = ""
        ob.BorderSizePixel = 0
        ob.AutoButtonColor = false
        ob.Parent = list
        corner(ob, 8)

        local ol = Instance.new("TextLabel")
        ol.Size = UDim2.new(1, -16, 1, 0)
        ol.Position = UDim2.fromOffset(12, 0)
        ol.BackgroundTransparency = 1
        ol.Text = opt
        ol.TextColor3 = (opt == get()) and THEME.accent or THEME.dim
        ol.TextSize = 12
        ol.Font = Enum.Font.Gotham
        ol.TextXAlignment = Enum.TextXAlignment.Left
        ol.Parent = ob

        ob.MouseButton1Click:Connect(function()
            set(opt)
            refresh()
            setOpen(false)
        end)
        hover(ob)
    end

    hover(btn)
    return container
end

local function mkInput(parent, label, placeholder, get, set)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 34)
    row.BackgroundColor3 = THEME.card
    row.BackgroundTransparency = 0.25
    row.BorderSizePixel = 0
    row.Parent = parent
    corner(row, 10)

    local txt = Instance.new("TextLabel")
    txt.Size = UDim2.new(0, 88, 1, 0)
    txt.Position = UDim2.fromOffset(12, 0)
    txt.BackgroundTransparency = 1
    txt.Text = label
    txt.TextColor3 = THEME.text
    txt.TextSize = 13
    txt.Font = Enum.Font.Gotham
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.Parent = row

    local box = Instance.new("TextBox")
    box.Size = UDim2.new(1, -112, 1, -12)
    box.Position = UDim2.new(0, 102, 0.5, 0)
    box.AnchorPoint = Vector2.new(0, 0.5)
    box.BackgroundTransparency = 1
    box.Text = get()
    box.PlaceholderText = placeholder
    box.PlaceholderColor3 = THEME.dim
    box.TextColor3 = THEME.accent
    box.TextSize = 13
    box.Font = Enum.Font.Gotham
    box.TextXAlignment = Enum.TextXAlignment.Left
    box.ClearTextOnFocus = false
    box.Parent = row

    box.FocusLost:Connect(function()
        set(box.Text)
    end)
    REFRESHERS[#REFRESHERS + 1] = function()
        if box.Text ~= get() then box.Text = get() end
    end
    THEME_FNS[#THEME_FNS + 1] = function() box.TextColor3 = THEME.accent end
    return row
end

local function mkKeybind(parent, label, getKey, setKey)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 34)
    btn.BackgroundColor3 = THEME.card
    btn.BackgroundTransparency = 0.25
    btn.Text = ""
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.Parent = parent
    corner(btn, 10)

    local txt = Instance.new("TextLabel")
    txt.Size = UDim2.new(1, -130, 1, 0)
    txt.Position = UDim2.fromOffset(12, 0)
    txt.BackgroundTransparency = 1
    txt.Text = label
    txt.TextColor3 = THEME.text
    txt.TextSize = 13
    txt.Font = Enum.Font.Gotham
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.Parent = btn

    local kb = Instance.new("TextLabel")
    kb.Size = UDim2.fromOffset(112, 22)
    kb.Position = UDim2.new(1, -124, 0.5, -11)
    kb.BackgroundColor3 = THEME.cardHi
    kb.Text = getKey().Name
    kb.TextColor3 = THEME.accent
    kb.TextSize = 12
    kb.Font = Enum.Font.GothamBold
    kb.BorderSizePixel = 0
    kb.Parent = btn
    corner(kb, 8)

    local waiting = false
    local function refresh()
        if waiting then
            kb.Text = "press a key..."
            kb.TextColor3 = THEME.text
            kb.BackgroundColor3 = THEME.accent
        else
            kb.Text = getKey().Name
            kb.TextColor3 = THEME.accent
            kb.BackgroundColor3 = THEME.cardHi
        end
    end

    btn.MouseButton1Click:Connect(function()
        waiting = not waiting
        refresh()
    end)

    keybindConsumers[#keybindConsumers + 1] = function(inp)
        if not waiting then return false end
        if inp.KeyCode ~= Enum.KeyCode.Unknown then
            setKey(inp.KeyCode)
            waiting = false
            refresh()
        end
        return true
    end

    REFRESHERS[#REFRESHERS + 1] = refresh
    THEME_FNS[#THEME_FNS + 1] = refresh
    hover(btn)
    return btn
end

local function mkButton(parent, text, callback)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, 0, 0, 30)
    b.BackgroundColor3 = THEME.card
    b.BackgroundTransparency = 0.25
    b.Text = text
    b.TextColor3 = THEME.text
    b.TextSize = 13
    b.Font = Enum.Font.GothamBold
    b.BorderSizePixel = 0
    b.AutoButtonColor = false
    b.Parent = parent
    corner(b, 10)
    b.MouseButton1Click:Connect(callback)
    hover(b)
    return b
end

local function mkAccentRow(parent)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 36)
    row.BackgroundColor3 = THEME.card
    row.BackgroundTransparency = 0.25
    row.BorderSizePixel = 0
    row.Parent = parent
    corner(row, 10)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0, 80, 1, 0)
    lbl.Position = UDim2.fromOffset(12, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = "Accent"
    lbl.TextColor3 = THEME.text
    lbl.TextSize = 13
    lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local hl = Instance.new("UIListLayout")
    hl.FillDirection = Enum.FillDirection.Horizontal
    hl.Padding = UDim.new(0, 8)
    hl.VerticalAlignment = Enum.VerticalAlignment.Center
    hl.HorizontalAlignment = Enum.HorizontalAlignment.Right
    hl.Parent = row

    local rings = {}
    for i, th in ipairs(ACCENTS) do
        local sw = Instance.new("TextButton")
        sw.Size = UDim2.fromOffset(18, 18)
        sw.BackgroundColor3 = th.a
        sw.Text = ""
        sw.BorderSizePixel = 0
        sw.AutoButtonColor = false
        sw.Parent = row
        corner(sw, 9)
        rings[i] = stroke(sw, Color3.new(1, 1, 1), 1.6, 0.9)
        sw.MouseButton1Click:Connect(function()
            S.accentIndex = i
            applyTheme()
            saveConfig()
            toast("Theme: " .. th.name)
        end)
    end

    local function refreshRings()
        for i = 1, #ACCENTS do
            rings[i].Transparency = (i == S.accentIndex) and 0.1 or 0.85
        end
    end
    REFRESHERS[#REFRESHERS + 1] = refreshRings
    refreshRings()
    return row
end

-- theme applier -----------------------------------------------------------------
applyTheme = function()
    local th = ACCENTS[S.accentIndex] or ACCENTS[1]
    THEME.accent, THEME.accent2 = th.a, th.b
    for _, fn in ipairs(THEME_FNS) do fn() end
end

-- config reset --------------------------------------------------------------------
local function resetConfig()
    for i = 1, 5 do S.tierFlags[i] = true end   -- tier chips back to all-on
    for k, v in pairs(DEFAULTS) do
        S[k] = v
    end
    applyTheme()
    for _, fn in ipairs(REFRESHERS) do fn() end
    toast("Settings reset")
end

-- panel state + animations ------------------------------------------------------------
local minimized = false
local panelOpen = true

local function runRefreshers()
    for _, fn in ipairs(REFRESHERS) do fn() end
end

local function setESP(on)
    S.enabled = on
    runRefreshers()
end

local function applyMinimized(m)
    minimized = m
    side.Visible = not m
    if m then
        mainArea.Position = UDim2.fromOffset(0, 0)
        mainArea.Size = UDim2.new(1, 0, 1, 0)
    else
        mainArea.Position = UDim2.fromOffset(SIDE_W, 0)
        mainArea.Size = UDim2.new(1, -SIDE_W, 1, 0)
    end
    for i = 1, #NAV do
        tabFrames[i].Visible = (not m) and (i == currentTab)
    end
    minBtn.Text = m and "+" or "-"
end

local function setMinimized(m)
    if m == minimized then return end
    applyMinimized(m)
    TweenService:Create(win, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        {Size = m and MIN_SIZE or OPEN_SIZE}):Play()
end

local function closePanel()
    panelOpen = false
    blur.Enabled = false
    saveConfig()  -- autosave on close
    local tw = TweenService:Create(win, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
        {GroupTransparency = 1, Size = MIN_SIZE})
    tw:Play()
    tw.Completed:Once(function()
        gui.Enabled = false
        win.Size = minimized and MIN_SIZE or OPEN_SIZE
    end)
end

local function openPanel()
    panelOpen = true
    gui.Enabled = true
    side.Visible = true
    if minimized then
        applyMinimized(true)
    else
        mainArea.Position = UDim2.fromOffset(SIDE_W, 0)
        mainArea.Size = UDim2.new(1, -SIDE_W, 1, 0)
        for i = 1, #NAV do
            tabFrames[i].Visible = (i == currentTab)
        end
    end
    win.Size = MIN_SIZE
    win.GroupTransparency = 1
    task.defer(function()
        TweenService:Create(win, TweenInfo.new(0.26, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {Size = minimized and MIN_SIZE or OPEN_SIZE}):Play()
        TweenService:Create(win, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {GroupTransparency = 0}):Play()
        if S.blurEnabled and not minimized then blur.Enabled = true end
    end)
end

local function togglePanel()
    if panelOpen then closePanel() else openPanel() end
end

--════════════════════════════════════════════════════════════════════════
-- TELEPORT  (live 3D thumbnail cards, click = teleport to nearest instance)
--════════════════════════════════════════════════════════════════════════
local tpCards = {}   -- slug -> {frame = card, dist = distance label}

local function cloneForViewport(model)
    local ok, clone = pcall(function()
        local was = model.Archivable
        model.Archivable = true
        local c = model:Clone()
        model.Archivable = was
        return c
    end)
    if not ok or not clone then return nil end
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("LuaSourceContainer") or d:IsA("Sound") then
            d:Destroy()
        end
    end
    return clone
end

local function teleportToCar(meta)
    local char = LP.Character
    if not char then toast("No character yet") return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local best, bestDist = nil, nil
    for m, ent in pairs(tracked) do
        if ent.slug == meta.slug and m.Parent and ent.root and ent.root.Parent then
            local d = 0
            if hrp then d = (ent.root.Position - hrp.Position).Magnitude end
            if not bestDist or d < bestDist then
                best, bestDist = ent.root, d
            end
        end
    end
    if not best then
        toast("Car no longer available")
        refreshTeleport()
        return
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then hum.Sit = false end
    char:PivotTo(CFrame.new(best.Position + Vector3.new(0, 7, 0)))
    toast("Teleported: " .. meta.name)
end

local function makeCard(slug, ent, d)
    local card = Instance.new("TextButton")
    card.Size = UDim2.new(0.5, -6, 0, CELL_H)
    card.BackgroundColor3 = THEME.card
    card.BackgroundTransparency = 0.25
    card.Text = ""
    card.BorderSizePixel = 0
    card.AutoButtonColor = false
    card.LayoutOrder = (ent.tier or 0) * 10000000 + (ent.price or 0)
    corner(card, 10)

    local meta = {slug = slug, name = ent.name}

    -- live 3D thumbnail of the actual model
    local thumbOk = false
    local ok, clone = pcall(cloneForViewport, ent.model)
    local parts = 0
    if ok and clone then parts = #clone:GetDescendants() end

    if ok and clone and parts > 0 and parts <= 500 then
        local vp = Instance.new("ViewportFrame")
        vp.Size = UDim2.new(1, 0, 1, -32)
        vp.BackgroundTransparency = 1
        vp.Ambient = Color3.fromRGB(150, 150, 150)
        vp.LightColor = Color3.fromRGB(240, 240, 240)
        vp.Parent = card

        local world = Instance.new("WorldModel")
        world.Parent = vp
        clone.Parent = world

        local camOk = pcall(function()
            local cf, sz = clone:GetBoundingBox()
            local mag = math.max(sz.X, sz.Y, sz.Z) * 1.15 + 2
            local cam = Instance.new("Camera")
            cam.CFrame = CFrame.new(
                cf.Position + Vector3.new(mag * 0.85, mag * 0.5, mag * 0.85),
                cf.Position)
            cam.Parent = vp
            vp.CurrentCamera = cam
        end)

        if camOk then
            thumbOk = true
        else
            vp:Destroy()
            world:Destroy()
        end
    elseif clone then
        clone:Destroy()
    end

    if not thumbOk then
        -- fallback: tier-colored plate with the car's initials
        local plate = Instance.new("TextLabel")
        plate.Size = UDim2.new(1, 0, 1, -32)
        plate.BackgroundColor3 = ent.color
        plate.BackgroundTransparency = 0.8
        plate.Text = string.sub(ent.name, 1, 2):upper()
        plate.TextColor3 = ent.color
        plate.TextSize = 20
        plate.Font = Enum.Font.GothamBold
        plate.Parent = card
        corner(plate, 8)
    end

    local nm = Instance.new("TextLabel")
    nm.Size = UDim2.new(1, -16, 0, 14)
    nm.Position = UDim2.fromOffset(8, CELL_H - 26)
    nm.BackgroundTransparency = 1
    nm.Text = ent.name
    nm.TextColor3 = THEME.text
    nm.TextSize = IS_MOBILE and 10 or 11
    nm.Font = Enum.Font.GothamBold
    nm.TextXAlignment = Enum.TextXAlignment.Left
    nm.TextTruncate = Enum.TextTruncate.AtEnd
    nm.Parent = card

    local pr = Instance.new("TextLabel")
    pr.Size = UDim2.new(1, -60, 0, 12)
    pr.Position = UDim2.fromOffset(8, CELL_H - 13)
    pr.BackgroundTransparency = 1
    pr.Text = fmtPrice(ent.price)
    pr.TextColor3 = THEME.accent
    pr.TextSize = 10
    pr.Font = Enum.Font.Gotham
    pr.TextXAlignment = Enum.TextXAlignment.Left
    pr.Parent = card

    local dist = Instance.new("TextLabel")
    dist.Size = UDim2.fromOffset(56, 12)
    dist.Position = UDim2.new(1, -60, 0, CELL_H - 13)
    dist.BackgroundTransparency = 1
    dist.Text = fmtDist(d or 0)
    dist.TextColor3 = THEME.dim
    dist.TextSize = 10
    dist.Font = Enum.Font.Gotham
    dist.TextXAlignment = Enum.TextXAlignment.Right
    dist.Parent = card

    card.MouseButton1Click:Connect(function()
        teleportToCar(meta)
    end)
    hover(card)

    card.Parent = tpGrid
    return {frame = card, dist = dist}
end

refreshTeleport = function()
    if not tpGrid then return end
    -- nearest live instance per slug
    local wantedEnt, wantedDist = {}, {}
    for m, ent in pairs(tracked) do
        if m.Parent and ent.root and ent.root.Parent then
            local d = ent._dist or 0
            if wantedEnt[ent.slug] == nil or d < wantedDist[ent.slug] then
                wantedEnt[ent.slug] = ent
                wantedDist[ent.slug] = d
            end
        end
    end

    -- remove cards whose car despawned / update live distances
    for slug, c in pairs(tpCards) do
        if not wantedEnt[slug] then
            c.frame:Destroy()
            tpCards[slug] = nil
        else
            c.dist.Text = fmtDist(wantedDist[slug])
        end
    end

    -- add cards for newly available cars
    for slug, ent in pairs(wantedEnt) do
        if not tpCards[slug] then
            local ok, card = pcall(makeCard, slug, ent, wantedDist[slug])
            if ok and card then
                tpCards[slug] = card
            end
        end
    end
end

-- background refresh: only runs while the Teleport tab is actually open
task.spawn(function()
    while true do
        task.wait(2)
        if panelOpen and (not minimized) and currentTab == 2 then
            refreshTeleport()
        end
    end
end)

--════════════════════════════════════════════════════════════════════════
-- BUILD TABS
--════════════════════════════════════════════════════════════════════════
do  -- MAIN (tab 1) ----------------------------------------------------------
    local t = tabFrames[1]

    mkSection(t, "ESP")
    mkToggle(t, "Car ESP enabled",
        function() return S.enabled end,
        function(v)
            S.enabled = v
            refreshESP()
        end)

    uiStatus = Instance.new("TextLabel")
    uiStatus.Size = UDim2.new(1, 0, 0, 18)
    uiStatus.BackgroundTransparency = 1
    uiStatus.Text = "Tracked: 0 cars"
    uiStatus.TextColor3 = THEME.dim
    uiStatus.TextSize = 12
    uiStatus.Font = Enum.Font.Gotham
    uiStatus.TextXAlignment = Enum.TextXAlignment.Left
    uiStatus.Parent = t

    mkSection(t, "TIERS")

    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 34)
    row.BackgroundColor3 = THEME.card
    row.BackgroundTransparency = 0.25
    row.BorderSizePixel = 0
    row.Parent = t
    corner(row, 10)
    local rl = Instance.new("UIListLayout")
    rl.FillDirection = Enum.FillDirection.Horizontal
    rl.Padding = UDim.new(0, 5)
    rl.VerticalAlignment = Enum.VerticalAlignment.Center
    rl.HorizontalAlignment = Enum.HorizontalAlignment.Center
    rl.Parent = row

    for tierId = 1, 5 do
        local b = Instance.new("TextButton")
        b.Size = UDim2.fromOffset(46, 22)
        b.BackgroundColor3 = TIER_COLOR[tierId]
        b.BackgroundTransparency = 1
        b.Text = "T" .. tierId
        b.TextColor3 = Color3.new(1, 1, 1)
        b.TextSize = 12
        b.Font = Enum.Font.GothamBold
        b.BorderSizePixel = 0
        b.AutoButtonColor = false
        b.Parent = row
        corner(b, 7)
        stroke(b, TIER_COLOR[tierId], 1, 0.45)

        local function refresh()
            local on = S.tierFlags[tierId]
            b.BackgroundTransparency = on and 0.15 or 1
            b.TextColor3 = on and Color3.new(1, 1, 1) or THEME.dim
        end
        refresh()
        REFRESHERS[#REFRESHERS + 1] = refresh
        b.MouseButton1Click:Connect(function()
            S.tierFlags[tierId] = not S.tierFlags[tierId]
            refresh()
        end)
    end

    mkToggle(t, "Show unknown cars",
        function() return S.showUnknown end,
        function(v) S.showUnknown = v end)

    mkSection(t, "SEARCH")
    mkInput(t, "Filter", "car name, e.g. supra",
        function() return S.nameFilter end,
        function(v) S.nameFilter = v end)
end

do  -- FILTERS (tab 3) ---------------------------------------------------------
    local t = tabFrames[3]

    mkSection(t, "AVAILABILITY")
    mkToggle(t, "Buyable only",
        function() return S.onlyStationary end,
        function(v) S.onlyStationary = v end)
    mkToggle(t, "Junkyard override",
        function() return S.junkyardBoost end,
        function(v) S.junkyardBoost = v end)
    mkSlider(t, "Move speed cutoff", 0, 20, 1,
        function() return S.velocityThreshold end,
        function(v) S.velocityThreshold = v end)
    mkSlider(t, "Settle time (s)", 0, 5, 1,
        function() return S.settleTime end,
        function(v) S.settleTime = v end)

    mkSection(t, "RANGE")
    mkSlider(t, "Max distance", 50, 5000, 0,
        function() return S.maxDist end,
        function(v) S.maxDist = v end)
    mkSlider(t, "Max labels", 1, 30, 0,
        function() return S.maxVisibleLabels end,
        function(v) S.maxVisibleLabels = math.floor(v) end)
end

do  -- DISPLAY (tab 4) ---------------------------------------------------------
    local t = tabFrames[4]

    mkSection(t, "LABELS")
    mkSlider(t, "Text size", 8, 24, 0,
        function() return S.textSize end,
        function(v) S.textSize = math.floor(v) end)
    mkDropdown(t, "Label position", {"Above", "Center"},
        function() return S.labelPos end,
        function(v) S.labelPos = v end)

    mkSection(t, "FIELDS")
    mkToggle(t, "Name",   function() return S.showName   end, function(v) S.showName   = v end)
    mkToggle(t, "Tier",   function() return S.showTier   end, function(v) S.showTier   = v end)
    mkToggle(t, "Price",  function() return S.showPrice  end, function(v) S.showPrice  = v end)
    mkToggle(t, "Weight", function() return S.showWeight end, function(v) S.showWeight = v end)
    mkToggle(t, "Distance", function() return S.showDist end, function(v) S.showDist  = v end)
end

do  -- SETTINGS (tab 5) --------------------------------------------------------
    local t = tabFrames[5]

    mkSection(t, "THEME")
    mkAccentRow(t)

    mkSection(t, "PERFORMANCE")
    mkToggle(t, "Screen blur",
        function() return S.blurEnabled end,
        function(v)
            S.blurEnabled = v
            blur.Enabled = v and panelOpen and (not minimized)
        end)
    mkSlider(t, "Update rate (s)", 0.05, 0.3, 2,
        function() return S.updateRate end,
        function(v) S.updateRate = math.clamp(v, 0.05, 0.3) end)

    mkSection(t, "KEYBINDS")
    mkKeybind(t, "Toggle panel",
        function() return S.keybindUI end,
        function(k) S.keybindUI = k end)
    mkKeybind(t, "Toggle ESP",
        function() return S.keybindESP end,
        function(k) S.keybindESP = k end)

    mkSection(t, "CONFIG")
    mkButton(t, "Save config", function()
        if saveConfig() then toast("Config saved") else toast("File API unavailable") end
    end)
    mkButton(t, "Load config", function()
        loadConfig()
        applyTheme()
        runRefreshers()
        toast("Config loaded")
    end)
    mkButton(t, "Reset to defaults", function() resetConfig() end)
end

--════════════════════════════════════════════════════════════════════════
-- BUTTONS, DRAG, KEYBINDS
--════════════════════════════════════════════════════════════════════════
espPill.MouseButton1Click:Connect(function() setESP(not S.enabled) end)
minBtn.MouseButton1Click:Connect(function() setMinimized(not minimized) end)
closeBtn.MouseButton1Click:Connect(function() closePanel() end)

do  -- drag via sidebar or header, clamped to the screen (mouse + touch)
    local dragging, dragStart, startPos
    local function beginDrag(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = i.Position
            startPos = win.Position
        end
    end
    side.InputBegan:Connect(beginDrag)
    hdr.InputBegan:Connect(beginDrag)
    UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - dragStart
            local cam = WS.CurrentCamera
            local vw = (cam and cam.ViewportSize.X) or 1280
            local vh = (cam and cam.ViewportSize.Y) or 720
            win.Position = UDim2.fromOffset(
                math.clamp(startPos.X.Offset + d.X, 0, math.max(0, vw - win.Size.X.Offset)),
                math.clamp(startPos.Y.Offset + d.Y, 0, math.max(0, vh - win.Size.Y.Offset)))
        end
    end)
    UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

UIS.InputBegan:Connect(function(inp, gp)
    -- keybind capture (rebinding) consumes the key first
    for _, fn in ipairs(keybindConsumers) do
        if fn(inp) then return end
    end
    if gp then return end
    if inp.KeyCode == S.keybindUI then
        togglePanel()
    elseif inp.KeyCode == S.keybindESP then
        setESP(not S.enabled)
    end
end)

--════════════════════════════════════════════════════════════════════════
-- RENDER LOOP  (change-guarded writes, lazy visuals, no tree walks)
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
                local tierOk = (e.tier > 0 and S.tierFlags[e.tier]) or (e.tier == 0 and S.showUnknown)
                if not (S.enabled and tierOk) then
                    hideEntry(e)
                else
                    if S.nameFilter ~= "" and not norm(e.name):find(norm(S.nameFilter), 1, true) then
                        hideEntry(e)
                    else
                        local root = e.root
                        local dist = 0
                        if myPos and root and root.Parent then
                            dist = (root.Position - myPos).Magnitude
                        end
                        if dist > S.maxDist then
                            hideEntry(e)
                        else
                            local buyable, reason = isBuyable(model, e, now)
                            if S.onlyStationary and not buyable then
                                hideEntry(e)
                            else
                                e._buyable = buyable
                                e._reason = reason or ""
                                e._dist = dist
                                visibleList[#visibleList + 1] = e
                            end
                        end
                    end
                end
            end
        end

        table.sort(visibleList, function(a, b) return a._dist < b._dist end)

        for i, e in ipairs(visibleList) do
            local alpha = math.clamp(1 - e._dist / S.maxDist, 0.15, 1)

            -- outline (created lazily on first visibility)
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
                -- inside range but beyond the label limit: outline only
                if e.bb and e.bb.Enabled then e.bb.Enabled = false end
            end
        end

        if now - lastStatus > 1 and uiStatus then
            lastStatus = now
            uiStatus.Text = ("Tracked: %d cars  |  in range: %d"):format(trackedCount, #visibleList)
        end
    end
end)

--════════════════════════════════════════════════════════════════════════
-- STARTUP
--════════════════════════════════════════════════════════════════════════
applyTheme()
selectTab(1)
refreshESP()

task.defer(function()
    TweenService:Create(win, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        {GroupTransparency = 0}):Play()
end)

return { settings = S, tracked = tracked, catalog = CATALOG, weights = WEIGHTS }
