-- language: Luau, file: auction_odds_esp.lua, runtime: Roblox client (Delta/executor), target: Junk Mechanics auction garages

local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local CollectionService  = game:GetService("CollectionService")
local Workspace          = game:GetService("Workspace")
local LP                 = Players.LocalPlayer

-- ============================================================
-- CONFIG (tweak here)
-- ============================================================
local CFG = {
    TopN            = 10,       -- vehicles listed per overlay
    ShowBoth        = false,    -- if true, ignores detection and stacks Normal+Premium
    RefreshSeconds  = 2,        -- rescan interval
    MaxDistance     = 260,      -- billboard draw distance (studs)
    StudsOffset     = Vector3.new(0, 10, 0),
    ShowEV          = true,
    ShowVariantTag  = true,
}

-- ============================================================
-- MODULE RESOLVE (client-replicated Shared modules)
-- ============================================================
local Shared    = ReplicatedStorage:WaitForChild("Shared")
local Data      = Shared:WaitForChild("Data")
local Auctions  = Data:WaitForChild("Auctions")
local Config    = require(Auctions:WaitForChild("Config"))
local Pool      = require(Auctions:WaitForChild("Pool"))
local VehiclesData = require(Data:WaitForChild("Vehicles"):WaitForChild("Data"))

local PROMPT_TAG  = Config.World.PromptTag         -- "GaragePrompt"
local GARAGE_NAME = Config.World.GarageName        -- "Garage"
local NORMAL_PRICE= Config.Variants.Normal.Purchase.MoneyCost  -- 79999
local PREMIUM_KEYS= Config.Variants.Premium.Purchase.PremiumKeys -- 1

-- ============================================================
-- ODDS EXTRACTION (from precomputed Pool module — same math
-- the game uses; the WithGarageSpace branch is the "you have a
-- free slot" distribution)
-- ============================================================
local cache = {}

local function buildCache(variantName)
    if cache[variantName] then return cache[variantName] end
    local v = Pool[variantName]
    if not v then return nil end

    local vehicles = {}
    local moneyEV, vehicleEV, totalEV = 0, 0, 0
    local garageFullEV = 0

    for _, o in v.Odds.WithGarageSpace do
        if o.Kind == "Vehicle" then
            local vd = VehiclesData[o.VehicleName]
            local price = (vd and vd.Price) or 0
            table.insert(vehicles, {
                name    = o.VehicleName,
                display = o.DisplayName or o.VehicleName,
                tier    = o.Tier or 0,
                p       = o.Probability,
                price   = price,
            })
            vehicleEV = vehicleEV + o.Probability * price
            totalEV   = totalEV   + o.Probability * price
        elseif o.Kind == "Money" then
            moneyEV = moneyEV + o.Probability * o.Amount
            totalEV = totalEV + o.Probability * o.Amount
        end
    end

    for _, o in v.Odds.GarageFull do
        if o.Kind == "Money" then
            garageFullEV = garageFullEV + o.Probability * o.Amount
        end
    end

    table.sort(vehicles, function(a, b) return a.p > b.p end)

    cache[variantName] = {
        vehicles      = vehicles,
        moneyEV       = moneyEV,
        vehicleEV     = vehicleEV,
        totalEV       = totalEV,
        garageFullEV  = garageFullEV,
    }
    return cache[variantName]
end

buildCache("Normal")
buildCache("Premium")

-- ============================================================
-- VARIANT DETECTION
-- No deterministic roll exists client-side, but the prompt's
-- displayed buy price IS the variant tell:
--   $79,999       -> Normal
--   "Key" / "Premium" -> Premium
-- Anything else    -> unknown (default Normal, the common case)
-- ============================================================
local function detectVariant(prompt)
    local texts = {}
    pcall(function()
        if prompt.ActionText then table.insert(texts, prompt.ActionText) end
        if prompt.ObjectText then table.insert(texts, prompt.ObjectText) end
    end)
    for _, d in prompt:GetDescendants() do
        if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
            pcall(function() table.insert(texts, d.Text) end)
        end
    end
    for _, t in texts do
        if type(t) == "string" then
            local low = t:lower()
            if low:find("79,999") or low:find("79999") then return "Normal", t end
            if low:find("premium") or low:find("key") then return "Premium", t end
        end
    end
    return nil, nil
end

-- ============================================================
-- OVERLAY BUILD
-- ============================================================
local function pct(p) return string.format("%.2f%%", p * 100) end
local function money(n) return string.format("$%s", tostring(math.floor(n + 0.5))):gsub("(%d)(%d%d%d)", "%1,%2") end

local function tierColor(t)
    if t >= 4 then return Color3.fromRGB(255, 90, 90) end
    if t == 3 then return Color3.fromRGB(255, 180, 60) end
    if t == 2 then return Color3.fromRGB(190, 190, 200) end
    return Color3.fromRGB(140, 140, 150)
end

local function buildOverlay(garageModel, variantName, promptText)
    local data = cache[variantName]
    if not data then return nil end

    local anchor = garageModel.PrimaryPart or garageModel:FindFirstChildWhichIsA("BasePart", true)
    if not anchor then return nil end

    local accent = (variantName == "Premium") and Color3.fromRGB(227, 255, 69) or Color3.fromRGB(69, 255, 171)

    local bb = Instance.new("BillboardGui")
    bb.Name = "DD_AuctionOdds"
    bb.Size = UDim2.new(0, 280, 0, 24 + (CFG.TopN * 14) + 70)
    bb.StudsOffset = CFG.StudsOffset
    bb.AlwaysOnTop = true
    bb.MaxDistance = CFG.MaxDistance
    bb.Adornee = anchor
    bb.Parent = anchor

    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromScale(1, 1)
    frame.BackgroundColor3 = Color3.fromRGB(12, 12, 18)
    frame.BackgroundTransparency = 0.15
    frame.BorderSizePixel = 0
    frame.Parent = bb

    local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, 8); corner.Parent = frame
    local stroke = Instance.new("UIStroke"); stroke.Color = accent; stroke.Thickness = 2; stroke.Transparency = 0.1; stroke.Parent = frame

    local pad = Instance.new("UIPadding")
    pad.PaddingTop = UDim.new(0, 6); pad.PaddingBottom = UDim.new(0, 6)
    pad.PaddingLeft = UDim.new(0, 8); pad.PaddingRight = UDim.new(0, 8)
    pad.Parent = frame

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 2)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = frame

    local order = 0
    local function addRow(text, size, color, bold)
        order = order + 1
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, 0, 0, size)
        l.BackgroundTransparency = 1
        l.Font = bold and Enum.Font.Code or Enum.Font.Code
        l.TextSize = size
        l.TextColor3 = color or Color3.new(1, 1, 1)
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Text = text
        l.LayoutOrder = order
        l.Parent = frame
        return l
    end

    addRow("◈  " .. variantName:upper() .. "  AUCTION", 16, accent)
    if CFG.ShowVariantTag then
        local tag = "match: $" .. tostring(NORMAL_PRICE):gsub("(%d)(%d%d%d)", "%1,%2")
        if variantName == "Premium" then
            tag = "match: " .. PREMIUM_KEYS .. "x PremiumKey"
        end
        if promptText and promptText ~= "" then
            tag = "prompt: \"" .. promptText:sub(1, 32) .. "\""
        end
        addRow(tag, 10, Color3.fromRGB(160, 160, 170))
    end

    if CFG.ShowEV then
        addRow(string.format("EV/open: %s  (money %s | cars %s)",
            money(data.totalEV), money(data.moneyEV), money(data.vehicleEV)),
            11, Color3.fromRGB(210, 210, 220))
        addRow(string.format("EV if garage full: %s", money(data.garageFullEV)),
            10, Color3.fromRGB(150, 150, 160))
    end

    addRow("─────────────────────", 10, Color3.fromRGB(70, 70, 80))

    for i = 1, math.min(CFG.TopN, #data.vehicles) do
        local v = data.vehicles[i]
        local label = string.format("%2d. %-18s %s", i, (v.display or v.name):sub(1, 18), pct(v.p))
        addRow(label, 11, tierColor(v.tier))
    end

    addRow("ODDS · no client-visible roll", 9, Color3.fromRGB(90, 90, 100))

    return bb
end

-- ============================================================
-- ATTACH / DETACH
-- ============================================================
local overlays = {}  -- [garageModel] = { Normal = bb?, Premium = bb? }

local function findGarage(prompt)
    return prompt:FindFirstAncestor(GARAGE_NAME) or prompt:FindFirstAncestorOfClass("Model")
end

local function clearModel(model)
    if overlays[model] then
        for _, bb in overlays[model] do
            if bb and bb.Parent then bb:Destroy() end
        end
        overlays[model] = nil
    end
end

local function attachPrompt(prompt)
    local model = findGarage(prompt)
    if not model or not model.Parent then return end
    clearModel(model)

    local detected, promptText = detectVariant(prompt)
    local set = {}

    if CFG.ShowBoth then
        set.Normal  = buildOverlay(model, "Normal", promptText)
        set.Premium = buildOverlay(model, "Premium", promptText)
        if set.Premium then
            set.Premium.StudsOffset = CFG.StudsOffset + Vector3.new(0, set.Normal and 22 or 0, 0)
        end
    else
        local v = detected or "Normal"
        set[v] = buildOverlay(model, v, promptText)
    end

    overlays[model] = set
end

-- ============================================================
-- SCAN LOOP + SIGNALS
-- ============================================================
local function scan()
    local seen = {}
    for _, prompt in CollectionService:GetTagged(PROMPT_TAG) do
        local model = findGarage(prompt)
        if model and model.Parent then
            seen[model] = true
            if not overlays[model] then
                attachPrompt(prompt)
            end
        end
    end
    for model in overlays do
        if not seen[model] or not model.Parent then
            clearModel(model)
        end
    end
end

scan()

CollectionService:GetInstanceAddedSignal(PROMPT_TAG):Connect(function(obj)
    task.wait(0.4)
    if obj:IsA("ProximityPrompt") and obj:IsDescendantOf(Workspace) then
        attachPrompt(obj)
    end
end)

CollectionService:GetInstanceRemovedSignal(PROMPT_TAG):Connect(function(obj)
    local model = findGarage(obj)
    if model then clearModel(model) end
end)

task.spawn(function()
    while true do
        task.wait(CFG.RefreshSeconds)
        local ok, err = pcall(scan)
        if not ok then warn("[DD auction esp] scan: " .. tostring(err)) end
    end
end)

print(("[DD auction esp] live · %d garages · variants cached"):format((function()
    local n = 0 for _ in pairs(overlays) do n = n + 1 end return n
end)()))
