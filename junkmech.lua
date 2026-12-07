-- car_esp_v8.luau
-- game: [UPD] Junk Mechanics | PlaceId 70435795041539
-- Optimized for FPS. Native Highlight boxes. Nearest-10 text limit.
-- toggle panel: RIGHT SHIFT   |   toggle ESP: DELETE

local Players     = game:GetService("Players")
local RS          = game:GetService("ReplicatedStorage")
local RunService  = game:GetService("RunService")
local UIS         = game:GetService("UserInputService")
local TweenService= game:GetService("TweenService")
local WS          = game:GetService("Workspace")
local Lighting    = game:GetService("Lighting")
local LP          = Players.LocalPlayer
local PG          = LP:WaitForChild("PlayerGui")

-- ═══════════════════════════════════════════════════════════════════════
-- HARDCODED CATALOG
-- ═══════════════════════════════════════════════════════════════════════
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

local S = {
    enabled       = true,
    tierFlags     = {true,true,true,true,true},
    showUnknown   = true,
    maxDist       = 2000,
    textSize      = 12,     -- Smaller text
    showName      = true,
    showTier      = true,
    showPrice     = false,  -- Off by default to stop text spam
    showDist      = true,
    showWeight    = false,  -- Off by default to stop text spam
    onlyStationary    = true,
    velocityThreshold = 2,
    settleTime        = 1.5,
    junkyardBoost     = true,
    maxVisibleLabels  = 10, -- NEW: Stops overlapping text!
}

-- ═══════════════════════════════════════════════════════════════════════
-- IDENTIFY
-- ═══════════════════════════════════════════════════════════════════════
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
            if type(val) == "string" then s = SlugIndex[val] and val or NameToSlug[norm(val)]
            elseif typeof(val) == "Instance" then s = SlugIndex[val.Name] and val.Name or NameToSlug[norm(val.Name)] end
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
    if not S.junkyardBoost then return false end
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

local function getOccupant(model)
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("VehicleSeat") or d:IsA("Seat") then
            if d.Occupant then return d.Occupant end
        end
    end
    return nil
end

local function getRootPart(model)
    return model.PrimaryPart or model:FindFirstChild("DriveSeat") or model:FindFirstChildWhichIsA("BasePart", true)
end

-- ═══════════════════════════════════════════════════════════════════════
-- TRACKER (Removed SelectionBox, Added Highlight)
-- ═══════════════════════════════════════════════════════════════════════
local tracked = {}

local function makeEntry(model, slug)
    local info, tier, color
    if slug then
        info, tier = SlugIndex[slug], SlugIndex[slug].tier
        color = TIER_COLOR[tier] or TIER_COLOR[0]
    else
        info, tier = {name="Unknown Car", price=0}, 0
        color = TIER_COLOR[0]
    end

    local entry = { slug=slug, tier=tier, color=color, name=info.name, price=info.price, weight=WEIGHTS[slug], lastMoveTime=0, lastVelocity=0 }

    -- 1. NATIVE HIGHLIGHT (Wraps exact mesh, 0 fps hit)
    local hl = Instance.new("Highlight")
    hl.Adornee = model
    hl.FillTransparency = 1
    hl.OutlineColor = color
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Parent = PG
    entry.hl = hl

    -- 2. BILLBOARD TEXT (Thinner, cleaner)
    local bb = Instance.new("BillboardGui")
    bb.Adornee = model
    bb.Size = UDim2.fromOffset(200, 22)
    bb.StudsOffset = Vector3.new(0, 3, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = S.maxDist
    bb.LightInfluence = 0

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.fromScale(1, 1)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3 = color
    lbl.TextStrokeTransparency = 0.8 -- Thinner shadow, less clutter
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = S.textSize
    lbl.Parent = bb
    bb.Parent = PG
    entry.bb = bb
    entry.lbl = lbl

    return entry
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
    local e = makeEntry(model, identifyVehicle(model))
    if e then tracked[model] = e end
end

-- Initial scan (Runs ONCE to save massive FPS)
for _, inst in ipairs(WS:GetDescendants()) do
    if inst:IsA("Model") or inst:IsA("Seat") or inst:IsA("VehicleSeat") then tryRegister(inst) end
end

-- Live listeners (No more heavy while loops)
WS.DescendantAdded:Connect(function(inst)
    if inst:IsA("Model") or inst:IsA("Seat") or inst:IsA("VehicleSeat") then task.defer(tryRegister, inst) end
end)
WS.DescendantRemoving:Connect(function(inst) if tracked[inst] then unregister(inst) end end)

-- ═══════════════════════════════════════════════════════════════════════
-- BUYABLE TEST
-- ═══════════════════════════════════════════════════════════════════════
local function isBuyable(model, e, now)
    if isInJunkyard(model) then return true, "yard", 0, nil end
    local occ = getOccupant(model)
    if occ then return false, "occupied", 0, occ.Name end
    local root = getRootPart(model)
    local v = 0
    if root and root:IsA("BasePart") then v = root.AssemblyLinearVelocity.Magnitude end
    e.lastVelocity = v
    if v > S.velocityThreshold then e.lastMoveTime = now; return false, "moving", v, nil end
    if now - e.lastMoveTime < S.settleTime then return false, "settling", v, nil end
    return true, "parked", v, nil
end

-- ═══════════════════════════════════════════════════════════════════════
-- RENDER (Optimized to 10Hz, max 10 labels)
-- ═══════════════════════════════════════════════════════════════════════
local function modelCenter(model)
    local ok, cf = pcall(function() return model:GetBoundingBox() end)
    if ok and cf then return cf.Position end
    return model:GetPivot().Position
end

local function fmtDist(d)
    if d >= 1000 then return ("%.2fkm"):format(d / 1000) end
    return ("%dm"):format(math.floor(d))
end

-- Change from RenderStepped to task.wait loop to save massive FPS
task.spawn(function()
    while true do
        task.wait(0.1) -- 10 FPS update, 90% less CPU
        local now = tick()
        local char = LP.Character
        local myPos = char and char:FindFirstChild("HumanoidRootPart") and char.HumanoidRootPart.Position or nil
        
        -- 1. Gather visible cars
        local visibleList = {}
        for model, e in pairs(tracked) do
            if not model.Parent then
                unregister(model)
            else
                local tierOk = S.tierFlags[e.tier]
                if e.tier == 0 and not S.showUnknown then tierOk = false end
                if S.enabled and tierOk then
                    local dist = myPos and (modelCenter(model) - myPos).Magnitude or 0
                    if dist <= S.maxDist then
                        local buyable, reason = isBuyable(model, e, now)
                        if not S.onlyStationary or buyable then
                            table.insert(visibleList, { model=model, e=e, dist=dist, buyable=buyable, reason=reason })
                        else
                            e.hl.OutlineTransparency = 1
                            e.bb.Enabled = false
                        end
                    else
                        e.hl.OutlineTransparency = 1
                        e.bb.Enabled = false
                    end
                else
                    e.hl.OutlineTransparency = 1
                    e.bb.Enabled = false
                end
            end
        end
        
        -- 2. Sort by distance (Nearest first)
        table.sort(visibleList, function(a, b) return a.dist < b.dist end)
        
        -- 3. Render limit (Stops text overlap)
        for i, v in ipairs(visibleList) do
            local e = v.e
            local alpha = math.clamp(1 - (v.dist / S.maxDist), 0.15, 1)
            
            -- Always show highlight
            e.hl.OutlineColor = v.buyable and e.color or Color3.fromRGB(90,90,90)
            e.hl.OutlineTransparency = 1 - alpha
            
            -- Only show text for the nearest X cars
            if i <= S.maxVisibleLabels then
                local parts = {}
                if S.showName then table.insert(parts, e.name) end
                if S.showTier then table.insert(parts, e.tier > 0 and ("[T" .. e.tier .. "]") or "[?]") end
                if S.showPrice and e.price > 0 then table.insert(parts, "$" .. tostring(e.price)) end
                if S.showWeight and e.weight then table.insert(parts, string.format("W:%.3f", e.weight)) end
                if not v.buyable then table.insert(parts, "(" .. v.reason .. ")") end
                local text = table.concat(parts, " ")
                if S.showDist then text = text .. " | " .. fmtDist(v.dist) end

                e.bb.Enabled = true
                e.lbl.Text = text
                e.lbl.TextSize = S.textSize
                e.lbl.TextColor3 = v.buyable and e.color or Color3.fromRGB(140,140,140)
            else
                e.bb.Enabled = false -- Hide text if car is too far down the list
            end
        end
    end
end)

-- ═══════════════════════════════════════════════════════════════════════
-- APPLE GLASS UI
-- ═══════════════════════════════════════════════════════════════════════
local blur = Instance.new("BlurEffect")
blur.Size = 15; blur.Enabled = false; blur.Parent = Lighting

local gui = Instance.new("ScreenGui")
gui.Name = "JMCarESP_v8"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 100; gui.Parent = PG

local function corner(inst, r) local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r or 12); c.Parent = inst end
local function stroke(inst, col, th, trans) local s = Instance.new("UIStroke"); s.Color = col or Color3.fromRGB(255,255,255); s.Thickness = th or 1; s.Transparency = trans or 0.8; s.Parent = inst end

local BG_GLASS, BG_ELEMENT = Color3.fromRGB(28, 28, 30), Color3.fromRGB(44, 44, 46)
local TXT_MAIN, TXT_DIM = Color3.fromRGB(255, 255, 255), Color3.fromRGB(152, 152, 157)
local ACCENT_GREEN, ACCENT_BLUE, SWITCH_OFF = Color3.fromRGB(52, 199, 89), Color3.fromRGB(10, 132, 255), Color3.fromRGB(120, 120, 128)

local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(280, 580); panel.Position = UDim2.fromOffset(20, 60)
panel.BackgroundColor3 = BG_GLASS; panel.BackgroundTransparency = 0.3; panel.BorderSizePixel = 0; panel.ClipsDescendants = true; panel.Parent = gui
corner(panel, 16); stroke(panel, Color3.fromRGB(255,255,255), 1.5, 0.85)

local header = Instance.new("Frame"); header.Size = UDim2.new(1, 0, 0, 44); header.BackgroundTransparency = 1; header.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -100, 1, 0); title.Position = UDim2.fromOffset(16, 0)
title.BackgroundTransparency = 1; title.Text = "Car ESP (0 / 0)"; title.TextColor3 = TXT_MAIN; title.TextSize = 16; title.Font = Enum.Font.GothamBold; title.TextXAlignment = Enum.TextXAlignment.Left; title.Parent = header

local toggleESP = Instance.new("TextButton")
toggleESP.Size = UDim2.fromOffset(54, 24); toggleESP.Position = UDim2.new(1, -120, 0.5, -12)
toggleESP.BackgroundColor3 = ACCENT_GREEN; toggleESP.Text = "ON"; toggleESP.TextColor3 = TXT_MAIN; toggleESP.TextSize = 12; toggleESP.Font = Enum.Font.GothamBold; toggleESP.BorderSizePixel = 0; toggleESP.AutoButtonColor = false; toggleESP.Parent = header
corner(toggleESP, 8)

local minimizeBtn = Instance.new("TextButton")
minimizeBtn.Size = UDim2.fromOffset(24, 24); minimizeBtn.Position = UDim2.new(1, -60, 0.5, -12)
minimizeBtn.BackgroundColor3 = BG_ELEMENT; minimizeBtn.Text = "–"; minimizeBtn.TextColor3 = TXT_MAIN; minimizeBtn.TextSize = 16; minimizeBtn.Font = Enum.Font.GothamBold; minimizeBtn.BorderSizePixel = 0; minimizeBtn.Parent = header
corner(minimizeBtn, 8)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(24, 24); closeBtn.Position = UDim2.new(1, -32, 0.5, -12)
closeBtn.BackgroundColor3 = BG_ELEMENT; closeBtn.Text = "×"; closeBtn.TextColor3 = TXT_MAIN; closeBtn.TextSize = 16; closeBtn.Font = Enum.Font.GothamBold; closeBtn.BorderSizePixel = 0; closeBtn.Parent = header
corner(closeBtn, 8)

local body = Instance.new("ScrollingFrame")
body.Size = UDim2.new(1, 0, 1, -44); body.Position = UDim2.fromOffset(0, 44)
body.BackgroundTransparency = 1; body.BorderSizePixel = 0; body.ScrollBarThickness = 0; body.AutomaticCanvasSize = Enum.AutomaticSize.Y; body.Parent = panel

local list = Instance.new("UIListLayout"); list.Padding = UDim.new(0, 12); list.Parent = body
local padB = Instance.new("UIPadding"); padB.PaddingTop = UDim.new(0, 4); padB.PaddingLeft = UDim.new(0, 16); padB.PaddingRight = UDim.new(0, 16); padB.PaddingBottom = UDim.new(0, 16); padB.Parent = body

local function sectionLabel(text)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 0, 16); lbl.BackgroundTransparency = 1
    lbl.Text = text; lbl.TextColor3 = TXT_DIM; lbl.TextSize = 12; lbl.Font = Enum.Font.GothamBold; lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.Parent = body
end

local function tierRow()
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 32); row.BackgroundColor3 = BG_ELEMENT; row.BackgroundTransparency = 0.5; row.BorderSizePixel = 0; row.Parent = body
    corner(row, 8)
    local layout = Instance.new("UIListLayout"); layout.FillDirection = Enum.FillDirection.Horizontal; layout.Padding = UDim.new(0, 4); layout.HorizontalAlignment = Enum.HorizontalAlignment.Center; layout.VerticalAlignment = Enum.VerticalAlignment.Center; layout.Parent = row

    for tierId = 1, 5 do
        local b = Instance.new("TextButton")
        b.Size = UDim2.fromOffset(44, 24); b.BackgroundColor3 = TIER_COLOR[tierId]; b.BackgroundTransparency = 1
        b.Text = "T" .. tierId; b.TextColor3 = Color3.new(1, 1, 1); b.TextSize = 12; b.Font = Enum.Font.GothamBold; b.BorderSizePixel = 0; b.AutoButtonColor = false; b.Parent = row
        corner(b, 6); stroke(b, TIER_COLOR[tierId], 1, 0.5)
        local function refresh()
            local on = S.tierFlags[tierId]
            b.BackgroundTransparency = on and 0.2 or 1
            b.TextColor3 = on and Color3.new(1, 1, 1) or TXT_DIM
        end
        refresh()
        b.MouseButton1Click:Connect(function() S.tierFlags[tierId] = not S.tierFlags[tierId]; refresh() end)
    end
end

local function toggleRow(label, getter, setter)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 36); btn.BackgroundColor3 = BG_ELEMENT; btn.BackgroundTransparency = 0.4; btn.Text = ""; btn.BorderSizePixel = 0; btn.AutoButtonColor = false; btn.Parent = body
    corner(btn, 10)

    local txt = Instance.new("TextLabel")
    txt.Size = UDim2.new(1, -60, 1, 0); txt.Position = UDim2.fromOffset(12, 0); txt.BackgroundTransparency = 1
    txt.Text = label; txt.TextColor3 = TXT_MAIN; txt.TextSize = 13; txt.Font = Enum.Font.Gotham; txt.TextXAlignment = Enum.TextXAlignment.Left; txt.Parent = btn

    local ind = Instance.new("Frame")
    ind.Size = UDim2.fromOffset(40, 22); ind.Position = UDim2.new(1, -52, 0.5, -11); ind.BackgroundColor3 = SWITCH_OFF; ind.BorderSizePixel = 0; ind.Parent = btn
    corner(ind, 11)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.fromOffset(18, 18); knob.Position = UDim2.fromOffset(2, 2); knob.BackgroundColor3 = Color3.new(1, 1, 1); knob.BorderSizePixel = 0; knob.Parent = ind
    corner(knob, 9)

    local function refresh()
        local on = getter()
        ind.BackgroundColor3 = on and ACCENT_GREEN or SWITCH_OFF
        TweenService:Create(knob, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Position = on and UDim2.fromOffset(20, 2) or UDim2.fromOffset(2, 2)
        }):Play()
    end
    refresh()

    btn.MouseButton1Click:Connect(function() setter(not getter()); refresh() end)
end

local function sliderRow(label, min, max, getter, setter)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 46); row.BackgroundColor3 = BG_ELEMENT; row.BackgroundTransparency = 0.4; row.BorderSizePixel = 0; row.Parent = body
    corner(row, 10)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -24, 0, 16); lbl.Position = UDim2.fromOffset(12, 6); lbl.BackgroundTransparency = 1
    lbl.TextColor3 = TXT_MAIN; lbl.TextSize = 13; lbl.Font = Enum.Font.Gotham; lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.Parent = row

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -24, 0, 4); track.Position = UDim2.new(0, 12, 1, -16); track.BackgroundColor3 = SWITCH_OFF; track.BorderSizePixel = 0; track.Parent = row
    corner(track, 2)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(0, 0, 1, 0); fill.BackgroundColor3 = ACCENT_BLUE; fill.BorderSizePixel = 0; fill.Parent = track
    corner(fill, 2)

    local thumb = Instance.new("Frame")
    thumb.Size = UDim2.fromOffset(16, 16); thumb.AnchorPoint = Vector2.new(0.5, 0.5); thumb.Position = UDim2.new(0, 0, 0.5, 0)
    thumb.BackgroundColor3 = Color3.new(1, 1, 1); thumb.BorderSizePixel = 0; thumb.Parent = track
    corner(thumb, 8)

    local function refresh()
        local v = getter()
        local a = (v - min) / (max - min)
        fill.Size = UDim2.new(a, 0, 1, 0)
        thumb.Position = UDim2.new(a, 0, 0.5, 0)
        lbl.Text = string.format("%s: %s", label, tostring(v))
    end
    refresh()

    local dragging = false
    local function setFromX(x)
        local abs = track.AbsolutePosition.X
        local wid = track.AbsoluteSize.X
        local a = math.clamp((x - abs) / wid, 0, 1)
        local v = min + a * (max - min)
        setter(math.floor(v + 0.5))
        refresh()
    end
    track.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true; setFromX(i.Position.X)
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
end

sectionLabel("TIERS")
tierRow()
toggleRow("Show Unknown", function() return S.showUnknown end, function(v) S.showUnknown = v end)

sectionLabel("FILTERS")
toggleRow("Buyable Only", function() return S.onlyStationary end, function(v) S.onlyStationary = v end)
toggleRow("Junkyard Override", function() return S.junkyardBoost end, function(v) S.junkyardBoost = v end)
sliderRow("Max Labels (Clutter)", 1, 30, function() return S.maxVisibleLabels end, function(v) S.maxVisibleLabels = v end)
sliderRow("Max distance", 50, 5000, function() return S.maxDist end, function(v) S.maxDist = v end)

sectionLabel("FIELDS")
toggleRow("Name", function() return S.showName end, function(v) S.showName = v end)
toggleRow("Tier", function() return S.showTier end, function(v) S.showTier = v end)
toggleRow("Price", function() return S.showPrice end, function(v) S.showPrice = v end)
toggleRow("Weight", function() return S.showWeight end, function(v) S.showWeight = v end)
toggleRow("Distance", function() return S.showDist end, function(v) S.showDist = v end)

local function setPanelState(open)
    local target = open and UDim2.fromOffset(280, 580) or UDim2.fromOffset(280, 44)
    panel:TweenSize(target, Enum.EasingDirection.Out, Enum.EasingStyle.Quad, 0.3, true)
    body.Visible = open
    blur.Enabled = open
end

minimizeBtn.MouseButton1Click:Connect(function() setPanelState(not body.Visible) end)
closeBtn.MouseButton1Click:Connect(function() gui.Enabled = false; blur.Enabled = false end)
toggleESP.MouseButton1Click:Connect(function()
    S.enabled = not S.enabled
    toggleESP.Text = S.enabled and "ON" or "OFF"
    toggleESP.BackgroundColor3 = S.enabled and ACCENT_GREEN or SWITCH_OFF
end)

do
    local dragging, dragStart, startPos
    header.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true; dragStart = i.Position; startPos = panel.Position
        end
    end)
    UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - dragStart
            panel.Position = UDim2.fromOffset(math.max(0, startPos.X.Offset + d.X), math.max(0, startPos.Y.Offset + d.Y))
        end
    end)
    UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

task.spawn(function()
    while true do
        task.wait(0.5)
        local total = 0
        for _ in pairs(tracked) do total = total + 1 end
        title.Text = string.format("Car ESP (%d Cars)", total)
    end
end)

UIS.InputBegan:Connect(function(inp, gp)
    if gp then return end
    if inp.KeyCode == Enum.KeyCode.RightShift then
        gui.Enabled = not gui.Enabled
        blur.Enabled = gui.Enabled and body.Visible
    elseif inp.KeyCode == Enum.KeyCode.Delete then
        S.enabled = not S.enabled
        toggleESP.Text = S.enabled and "ON" or "OFF"
        toggleESP.BackgroundColor3 = S.enabled and ACCENT_GREEN or SWITCH_OFF
    end
end)

return { settings = S, tracked = tracked, catalog = CATALOG, weights = WEIGHTS }
