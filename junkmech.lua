-- car_esp_v5.luau
-- game: [UPD] Junk Mechanics | PlaceId 70435795041539
-- Hardcoded catalog fallback, prompt-detection, junkyard weights, on-screen debug.
-- toggle panel: RIGHT SHIFT   |   toggle ESP: DELETE

local Players     = game:GetService("Players")
local RS          = game:GetService("ReplicatedStorage")
local RunService  = game:GetService("RunService")
local UIS         = game:GetService("UserInputService")
local TweenService= game:GetService("TweenService")
local WS          = game:GetService("Workspace")
local LP          = Players.LocalPlayer
local PG          = LP:WaitForChild("PlayerGui")

-- ═══════════════════════════════════════════════════════════════════════
-- 1. HARDCODED CATALOG (74 Cars from your HTML/PDF dump)
-- ═══════════════════════════════════════════════════════════════════════
local CATALOG = {
    -- T1
    ["volkswald-bite-classic"] = { name = "Volkswald Bite Classic", tier = 1, price = 8500 },
    ["chevy"] = { name = "Chevlon Sparc", tier = 1, price = 9000 },
    ["volkswagen-mk4"] = { name = "Volkswald Vetta MK4", tier = 1, price = 10500 },
    ["expedition-2003"] = { name = "Falcon Experian", tier = 1, price = 12100 },
    ["deep-warner"] = { name = "Deep Warner", tier = 1, price = 13500 },
    ["civic"] = { name = "Hondo Civix", tier = 1, price = 14000 },
    ["camry"] = { name = "Tonyoda Camrio", tier = 1, price = 16200 },
    -- T2
    ["cobalt"] = { name = "Chevlon Cobble", tier = 2, price = 23400 },
    ["audi"] = { name = "Avanti A4", tier = 2, price = 30500 },
    ["bmw-320i"] = { name = "Bavari 320i", tier = 2, price = 37700 },
    ["sabre-900"] = { name = "Sabre 900 Turbo", tier = 2, price = 42000 },
    ["volkswagen-mk7"] = { name = "Volkswald Golfo GTI MK7", tier = 2, price = 45000 },
    ["el-paso"] = { name = "Chevlon El Paso SS", tier = 2, price = 47000 },
    ["civix-rk"] = { name = "Civix RK", tier = 2, price = 48500 },
    ["cooper-s"] = { name = "Minton Club S", tier = 2, price = 48500 },
    ["bmw-e36"] = { name = "Bavari 325 E36", tier = 2, price = 52700 },
    ["mazda-miata-na"] = { name = "Mizdo Miato", tier = 2, price = 52700 },
    ["rx8"] = { name = "Mizdo XR-8", tier = 2, price = 52700 },
    ["hondo-integral"] = { name = "Hondo Integral", tier = 2, price = 55700 },
    ["revolution"] = { name = "Revolution", tier = 2, price = 56500 },
    -- T3
    ["subaru"] = { name = "Subari WRX", tier = 3, price = 60600 },
    ["toyota-gr-corolla"] = { name = "Toyoda GR Corolo", tier = 3, price = 60600 },
    ["ford"] = { name = "Falcon Foco RS", tier = 3, price = 75500 },
    ["mustang"] = { name = "Falcon Stallion GT", tier = 3, price = 89000 },
    ["falcon-f150"] = { name = "Falcon F-150 Thunderbolt", tier = 3, price = 98000 },
    ["nissan"] = { name = "Nitson 350Z", tier = 3, price = 101800 },
    ["toyota-supra-mk3"] = { name = "Tonyoda Supro", tier = 3, price = 101800 },
    ["s2000"] = { name = "Hondo R2000", tier = 3, price = 104000 },
    ["lexus-is350"] = { name = "Leksoh IZ 350", tier = 3, price = 105000 },
    ["300-srt8"] = { name = "Crylon 300 S8", tier = 3, price = 113500 },
    ["gro-juzge"] = { name = "GRO Juzge", tier = 3, price = 118000 },
    ["camaro"] = { name = "Chevlon Camero SS", tier = 3, price = 125000 },
    ["cadicol-bts-5"] = { name = "Cadicol BTS-5", tier = 3, price = 129000 },
    ["dodge-charger"] = { name = "Bull Pursuit SRT 392", tier = 3, price = 135000 },
    ["bavari-346-je"] = { name = "Bavari 346 Junk Edition", tier = 3, price = 150000 },
    ["mercer-190i"] = { name = "Mercer 190i", tier = 3, price = 150000 },
    ["bavaris-w2"] = { name = "Bavari W2", tier = 3, price = 175000 },
    -- T4
    ["corbeta-s6"] = { name = "Chevlon Corbeta S6", tier = 4, price = 167500 },
    ["phoenix-firehawk"] = { name = "Phoenix Firehawk", tier = 4, price = 167500 },
    ["aston-2018"] = { name = "Anto Marto", tier = 4, price = 196000 },
    ["cobra-apt"] = { name = "Falcon Stallion Cobra APT", tier = 4, price = 215000 },
    ["bmw"] = { name = "Bavari W4", tier = 4, price = 250000 },
    ["pursuit-1970"] = { name = "Bull Pursuit R/T '70", tier = 4, price = 250000 },
    ["honda-nsx"] = { name = "Hondo NZX", tier = 4, price = 284500 },
    ["dtx-777"] = { name = "DTX 777", tier = 4, price = 300000 },
    ["hot-rod"] = { name = "Falcon Deuce Roadster", tier = 4, price = 302000 },
    ["fury"] = { name = "Plymont Fury", tier = 4, price = 302000 },
    ["avanti-rz-k8"] = { name = "Avanti RZ K8", tier = 4, price = 320000 },
    ["mercer-m21"] = { name = "Mercer M21", tier = 4, price = 320000 },
    ["mercedes-sl650"] = { name = "Mercer SL650", tier = 4, price = 320000 },
    ["deep-stormclaw"] = { name = "Deep Stormclaw", tier = 4, price = 340700 },
    ["nissan-gtr"] = { name = "Nitson GR-T", tier = 4, price = 394000 },
    ["viper-2016"] = { name = "Vipz-16", tier = 4, price = 450000 },
    ["camero-priest"] = { name = "Chevlon Camero Priest", tier = 4, price = 525000 },
    -- T5
    ["mercedes"] = { name = "Mercer AMV TG-S", tier = 5, price = 619800 },
    ["cobra-rt500"] = { name = "Falcon Stallion Cobra RT500", tier = 5, price = 705000 },
    ["avanti-r8"] = { name = "Avanti R8", tier = 5, price = 728000 },
    ["corbeta-sr1"] = { name = "Chevlon Corbeta SR1", tier = 5, price = 867500 },
    ["bull-pursuit-hellhack"] = { name = "Bull Pursuit Hellhack", tier = 5, price = 920000 },
    ["monarch-gxl"] = { name = "Mercer Monarch GXL", tier = 5, price = 930000 },
    ["bullhorn-rt10"] = { name = "Bullhorn RT 10", tier = 5, price = 1000000 },
    ["mclaren-570s"] = { name = "Loren 570Z", tier = 5, price = 1050000 },
    ["ford-gt"] = { name = "Falcon TG", tier = 5, price = 1250000 },
    ["deep-hellhack"] = { name = "Deep Hellhack", tier = 5, price = 1345000 },
    ["leksoh-lpr"] = { name = "Leksoh LPR", tier = 5, price = 1380000 },
    ["mclaren-765lt"] = { name = "Loren 765LZ", tier = 5, price = 1450000 },
    ["cavaretti-512"] = { name = "Cavaretti Pelirogo 512", tier = 5, price = 1700000 },
    ["ferdinand-119-cs"] = { name = "Ferdinand 119 CS", tier = 5, price = 2500000 },
    ["ferdinand-119-rsr3"] = { name = "Ferdinand 119 RSR3", tier = 5, price = 2500000 },
    ["mazda-787b"] = { name = "Mizdo 787B", tier = 5, price = 2500000 },
    ["mosler-mt900"] = { name = "Mordell MT900", tier = 5, price = 2800000 },
    ["pegaso-gallante"] = { name = "Pegaso Gallante SL", tier = 5, price = 3428000 },
    ["pegaso-tornado-gro"] = { name = "Pegaso Tornado GRO", tier = 5, price = 3428000 },
    ["mercer-tk-lt"] = { name = "Mercer TK-LT", tier = 5, price = 4500000 },
}

-- Pull live weights if possible, fallback to empty
local WEIGHTS = {}
pcall(function()
    local JD = require(RS.Shared.Data.Junk.Junkyards)
    for grade, cfg in pairs(JD) do
        if type(cfg) == "table" and cfg.VehicleWeights then
            for vId, weight in pairs(cfg.VehicleWeights) do
                WEIGHTS[vId] = weight
            end
        end
    end
end)

-- Normalizer
local function norm(s) return (tostring(s):lower():gsub("[%s%-_%.]", "")) end
local SlugIndex, NameToSlug = {}, {}
for slug, info in pairs(CATALOG) do
    SlugIndex[slug] = info
    NameToSlug[norm(slug)] = slug
    NameToSlug[norm(info.name)] = slug
end

local TIER_COLOR = {
    [0] = Color3.fromRGB(160, 160, 160),
    [1] = Color3.fromRGB(220, 220, 220),
    [2] = Color3.fromRGB(140, 255, 140),
    [3] = Color3.fromRGB(120, 220, 255),
    [4] = Color3.fromRGB(200, 140, 255),
    [5] = Color3.fromRGB(255, 196,  80),
}

local S = {
    enabled = true, tierFlags = { true, true, true, true, true },
    showUnknown = true, maxDist = 2000, textSize = 14,
    showName = true, showTier = true, showPrice = true, showDist = true,
}

-- ═══════════════════════════════════════════════════════════════════════
-- 2. IDENTIFICATION & SCANNING
-- ═══════════════════════════════════════════════════════════════════════
local function identifyVehicle(model)
    -- Attr check
    for _, key in ipairs({"CarId", "Slug", "Type", "Id", "VehicleId", "Model", "Car", "Name", "Vehicle"}) do
        local v = model:GetAttribute(key)
        if type(v) == "string" then
            local s = SlugIndex[v] and v or NameToSlug[norm(v)]
            if s then return s end
        end
    end
    -- Value object check
    for _, desc in ipairs(model:GetDescendants()) do
        if desc:IsA("StringValue") or desc:IsA("ObjectValue") then
            local val = desc.Value
            local s = nil
            if type(val) == "string" then
                s = SlugIndex[val] and val or NameToSlug[norm(val)]
            elseif typeof(val) == "Instance" then
                s = SlugIndex[val.Name] and val.Name or NameToSlug[norm(val.Name)]
            end
            if s then return s end
        end
    end
    -- Name check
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
        -- Has a seat
        if inst:FindFirstChildWhichIsA("VehicleSeat", true) or inst:FindFirstChildWhichIsA("Seat", true) then
            return inst
        end
        -- Has a prompt (like "Drive")
        local pr = inst:FindFirstChildWhichIsA("ProximityPrompt", true)
        if pr and (pr.ActionText:lower():find("drive") or pr.ActionText:lower():find("enter")) then
            return inst
        end
        -- Name matches catalog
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

-- ═══════════════════════════════════════════════════════════════════════
-- 3. TRACKER & DRAWING (SelectionBox)
-- ═══════════════════════════════════════════════════════════════════════
local tracked = {}

local function makeEntry(model, slug)
    local info, color, tier
    if slug then
        info, tier = SlugIndex[slug], SlugIndex[slug].tier
        color = TIER_COLOR[tier] or TIER_COLOR[0]
    else
        info, tier = { name = "Unknown Car", price = 0 }, 0
        color = TIER_COLOR[0]
    end

    local entry = { slug = slug, tier = tier, color = color, name = info.name, price = info.price, weight = WEIGHTS[slug] }

    local sel = Instance.new("SelectionBox")
    sel.Adornee = model
    sel.LineThickness = 2
    sel.Color3 = color
    sel.SurfaceColor3 = color
    sel.SurfaceTransparency = 1
    sel.Transparency = 0
    sel.Parent = PG
    entry.sel = sel

    local bb = Instance.new("BillboardGui")
    bb.Adornee = model
    bb.Size = UDim2.fromOffset(280, 26)
    bb.StudsOffset = Vector3.new(0, 4, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = S.maxDist
    bb.LightInfluence = 0

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.fromScale(1, 1)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3 = color
    lbl.TextStrokeTransparency = 0
    lbl.Font = Enum.Font.Code
    lbl.TextSize = S.textSize
    lbl.Parent = bb
    bb.Parent = PG
    entry.bb = bb
    entry.lbl = lbl

    return entry
end

local function unregister(model)
    local e = tracked[model]
    if not e then return end
    if e.sel then e.sel:Destroy() end
    if e.bb then e.bb:Destroy() end
    tracked[model] = nil
end

local function tryRegister(inst)
    local model = getVehicleModel(inst)
    if not model or tracked[model] or isPlayerCharacter(model) then return end
    local slug = identifyVehicle(model)
    local e = makeEntry(model, slug)
    if e then tracked[model] = e end
end

local function fullRescan()
    for _, inst in ipairs(WS:GetDescendants()) do
        if inst:IsA("Model") or inst:IsA("Seat") or inst:IsA("VehicleSeat") then
            tryRegister(inst)
        end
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

task.spawn(function()
    while true do
        task.wait(2)
        for model in pairs(tracked) do
            if not model.Parent then unregister(model) end
        end
        for _, inst in ipairs(WS:GetDescendants()) do
            if (inst:IsA("Model") or inst:IsA("Seat") or inst:IsA("VehicleSeat")) and not tracked[inst] then
                tryRegister(inst)
            end
        end
    end
end)

fullRescan()

-- ═══════════════════════════════════════════════════════════════════════
-- 4. RENDER LOOP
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

RunService.RenderStepped:Connect(function()
    local char = LP.Character
    local myPos = char and char:FindFirstChild("HumanoidRootPart") and char.HumanoidRootPart.Position or nil

    for model, e in pairs(tracked) do
        local visible, dist = false, 0
        local passFilter = S.tierFlags[e.tier]
        if e.tier == 0 and not S.showUnknown then passFilter = false end

        if S.enabled and model.Parent and passFilter then
            dist = myPos and (modelCenter(model) - myPos).Magnitude or 0
            if dist <= S.maxDist then visible = true end
        end

        if not visible then
            if e.sel then e.sel.Transparency = 1 end
            if e.bb then e.bb.Enabled = false end
            continue
        end

        local alpha = 1
        if dist > 0 then alpha = math.clamp(1 - (dist / S.maxDist), 0.15, 1) end

        local parts = {}
        if S.showName then table.insert(parts, e.name) end
        if S.showTier then table.insert(parts, e.tier > 0 and ("[T" .. e.tier .. "]") or "[?]") end
        if S.showPrice and e.price > 0 then table.insert(parts, "$" .. tostring(e.price)) end
        if e.weight then table.insert(parts, string.format("W:%.3f", e.weight)) end
        local text = table.concat(parts, " ")
        if S.showDist then text = text .. " | " .. fmtDist(dist) end

        if e.sel then e.sel.Transparency = 1 - alpha end
        if e.bb then
            e.bb.Enabled = true
            e.lbl.Text = text
            e.lbl.TextSize = S.textSize
            e.lbl.TextColor3 = e.color
        end
    end
end)

-- ═══════════════════════════════════════════════════════════════════════
-- 5. UI
-- ═══════════════════════════════════════════════════════════════════════
local gui = Instance.new("ScreenGui")
gui.Name = "JMCarESP_v5"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 100
gui.Parent = PG

local function corner(inst, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 6)
    c.Parent = inst
end

local BG_DARK, BG_MID = Color3.fromRGB(18, 18, 22), Color3.fromRGB(28, 28, 34)
local TXT_MAIN, TXT_DIM = Color3.fromRGB(230, 230, 235), Color3.fromRGB(150, 150, 160)

local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(280, 540)
panel.Position = UDim2.fromOffset(20, 60)
panel.BackgroundColor3 = BG_DARK
panel.BackgroundTransparency = 0.05
panel.ClipsDescendants = true
panel.Parent = gui
corner(panel, 10)

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 34)
header.BackgroundColor3 = BG_MID
header.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -70, 1, 0)
title.Position = UDim2.fromOffset(10, 0)
title.BackgroundTransparency = 1
title.Text = "Junk Mech · Car ESP v5 (0)"
title.TextColor3 = TXT_MAIN
title.TextSize = 13
title.Font = Enum.Font.Code
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = header

local toggleESP = Instance.new("TextButton")
toggleESP.Size = UDim2.fromOffset(56, 22)
toggleESP.Position = UDim2.new(1, -126, 0, 6)
toggleESP.BackgroundColor3 = Color3.fromRGB(50, 130, 80)
toggleESP.Text = "ON"
toggleESP.TextColor3 = Color3.new(1, 1, 1)
toggleESP.TextSize = 12
toggleESP.Font = Enum.Font.Code
toggleESP.Parent = header
corner(toggleESP, 4)

local minimizeBtn = Instance.new("TextButton")
minimizeBtn.Size = UDim2.fromOffset(22, 22)
minimizeBtn.Position = UDim2.new(1, -62, 0, 6)
minimizeBtn.BackgroundColor3 = BG_MID
minimizeBtn.Text = "–"
minimizeBtn.TextColor3 = TXT_MAIN
minimizeBtn.TextSize = 14
minimizeBtn.Font = Enum.Font.Code
minimizeBtn.Parent = header
corner(minimizeBtn, 4)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(22, 22)
closeBtn.Position = UDim2.new(1, -34, 0, 6)
closeBtn.BackgroundColor3 = Color3.fromRGB(120, 50, 50)
closeBtn.Text = "×"
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.TextSize = 14
closeBtn.Font = Enum.Font.Code
closeBtn.Parent = header
corner(closeBtn, 4)

local body = Instance.new("ScrollingFrame")
body.Size = UDim2.new(1, 0, 1, -34)
body.Position = UDim2.fromOffset(0, 34)
body.BackgroundTransparency = 1
body.ScrollBarThickness = 4
body.AutomaticCanvasSize = Enum.AutomaticSize.Y
body.Parent = panel

local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 4)
list.Parent = body

local padB = Instance.new("UIPadding")
padB.PaddingTop = UDim.new(0, 8)
padB.PaddingLeft = UDim.new(0, 10)
padB.PaddingRight = UDim.new(0, 10)
padB.Parent = body

local function sectionLabel(text)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 0, 18)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = TXT_DIM
    lbl.TextSize = 11
    lbl.Font = Enum.Font.Code
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = body
end

local function tierRow()
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 28)
    row.BackgroundTransparency = 1
    row.Parent = body
    
    local layout = Instance.new("UIListLayout")
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.Padding = UDim.new(0, 4)
    layout.Parent = row

    for tierId = 1, 5 do
        local b = Instance.new("TextButton")
        b.Size = UDim2.fromOffset(46, 26)
        b.BackgroundColor3 = TIER_COLOR[tierId]
        b.BackgroundTransparency = 0.7
        b.Text = "T" .. tierId
        b.TextColor3 = Color3.new(1, 1, 1)
        b.TextSize = 12
        b.Font = Enum.Font.Code
        b.Parent = row
        corner(b, 4)

        local function refresh()
            local on = S.tierFlags[tierId]
            b.BackgroundTransparency = on and 0.15 or 0.9
            b.TextColor3 = on and Color3.new(1, 1, 1) or TXT_DIM
        end
        refresh()

        b.MouseButton1Click:Connect(function()
            S.tierFlags[tierId] = not S.tierFlags[tierId]
            refresh()
        end)
    end
end

local function toggleRow(label, getter, setter)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 26)
    btn.BackgroundColor3 = BG_MID
    btn.Text = ""
    btn.Parent = body
    corner(btn, 4)

    local txt = Instance.new("TextLabel")
    txt.Size = UDim2.new(1, -10, 1, 0)
    txt.Position = UDim2.fromOffset(10, 0)
    txt.BackgroundTransparency = 1
    txt.Text = label
    txt.TextColor3 = TXT_MAIN
    txt.TextSize = 12
    txt.Font = Enum.Font.Code
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.Parent = btn

    local ind = Instance.new("Frame")
    ind.Size = UDim2.fromOffset(30, 16)
    ind.Position = UDim2.new(1, -40, 0.5, -8)
    ind.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
    ind.Parent = btn
    corner(ind, 8)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.fromOffset(12, 12)
    knob.Position = UDim2.fromOffset(2, 2)
    knob.BackgroundColor3 = Color3.new(1, 1, 1)
    knob.Parent = ind
    corner(knob, 6)

    local function refresh()
        local on = getter()
        ind.BackgroundColor3 = on and Color3.fromRGB(50, 130, 80) or Color3.fromRGB(60, 60, 70)
        TweenService:Create(knob, TweenInfo.new(0.12), {
            Position = on and UDim2.fromOffset(16, 2) or UDim2.fromOffset(2, 2)
        }):Play()
    end
    refresh()

    btn.MouseButton1Click:Connect(function()
        setter(not getter())
        refresh()
    end)
end

local function sliderRow(label, min, max, getter, setter)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 34)
    row.BackgroundColor3 = BG_MID
    row.Parent = body
    corner(row, 4)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -10, 0, 16)
    lbl.Position = UDim2.fromOffset(10, 1)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3 = TXT_MAIN
    lbl.TextSize = 11
    lbl.Font = Enum.Font.Code
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -20, 0, 4)
    track.Position = UDim2.new(0, 10, 1, -10)
    track.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
    track.Parent = row
    corner(track, 2)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(120, 200, 255)
    fill.Parent = track
    corner(fill, 2)

    local function refresh()
        local v = getter()
        local a = (v - min) / (max - min)
        fill.Size = UDim2.new(a, 0, 1, 0)
        lbl.Text = string.format("%s: %d", label, v)
    end
    refresh()

    local dragging = false
    local function setFromX(x)
        local abs = track.AbsolutePosition.X
        local wid = track.AbsoluteSize.X
        local a = math.clamp((x - abs) / wid, 0, 1)
        local v = math.floor(min + a * (max - min) + 0.5)
        setter(v)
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
end

sectionLabel("TIERS")
tierRow()
toggleRow("Show Unknown Cars", function() return S.showUnknown end, function(v) S.showUnknown = v end)

sectionLabel("FIELDS")
toggleRow("Name",     function() return S.showName   end, function(v) S.showName   = v end)
toggleRow("Tier",     function() return S.showTier   end, function(v) S.showTier   = v end)
toggleRow("Price",    function() return S.showPrice  end, function(v) S.showPrice  = v end)
toggleRow("Distance", function() return S.showDist   end, function(v) S.showDist   = v end)

sectionLabel("RANGE")
sliderRow("Max distance", 50, 5000, function() return S.maxDist end, function(v) S.maxDist = v end)

sectionLabel("DEBUG")
local debugBtn = Instance.new("TextButton")
debugBtn.Size = UDim2.new(1, 0, 0, 26)
debugBtn.BackgroundColor3 = Color3.fromRGB(160, 60, 60)
debugBtn.Text = "Print Visible Models to Console"
debugBtn.TextColor3 = Color3.new(1, 1, 1)
debugBtn.TextSize = 11
debugBtn.Font = Enum.Font.Code
debugBtn.Parent = body
corner(debugBtn, 4)
debugBtn.MouseButton1Click:Connect(function()
    print("=== [ESP v5 DEBUG] ===")
    for model, e in pairs(tracked) do
        if model.Parent then
            print(string.format("[%s] %s | Weight: %s", e.tier, model.Name, tostring(e.weight)))
        end
    end
    print("Total tracked:", #tracked)
end)

local function setPanelState(open)
    local target = open and UDim2.fromOffset(280, 540) or UDim2.fromOffset(280, 34)
    panel:TweenSize(target, Enum.EasingDirection.Out, Enum.EasingStyle.Quad, 0.2, true)
    body.Visible = open
end

minimizeBtn.MouseButton1Click:Connect(function() setPanelState(not body.Visible) end)
closeBtn.MouseButton1Click:Connect(function() gui.Enabled = false end)
toggleESP.MouseButton1Click:Connect(function()
    S.enabled = not S.enabled
    toggleESP.Text = S.enabled and "ON" or "OFF"
    toggleESP.BackgroundColor3 = S.enabled and Color3.fromRGB(50, 130, 80) or Color3.fromRGB(120, 50, 50)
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
        local count = 0
        for _ in pairs(tracked) do count = count + 1 end
        title.Text = string.format("Junk Mech · Car ESP v5 (%d)", count)
    end
end)

UIS.InputBegan:Connect(function(inp, gp)
    if gp then return end
    if inp.KeyCode == Enum.KeyCode.RightShift then
        gui.Enabled = not gui.Enabled
    elseif inp.KeyCode == Enum.KeyCode.Delete then
        S.enabled = not S.enabled
        toggleESP.Text = S.enabled and "ON" or "OFF"
        toggleESP.BackgroundColor3 = S.enabled and Color3.fromRGB(50, 130, 80) or Color3.fromRGB(120, 50, 50)
    end
end)

return {
    settings = S,
    tracked = tracked,
    catalog = CATALOG,
    weights = WEIGHTS,
    rescan = fullRescan
}
