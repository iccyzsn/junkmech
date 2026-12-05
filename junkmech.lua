-- language: Luau, file: auction_reveal_v3.lua, runtime: Roblox client (Delta)
-- Reads exact contents from VehicleViews (cars) AND inside the Garage model (money/XP).

local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local CollectionService  = game:GetService("CollectionService")
local TweenService       = game:GetService("TweenService")
local Workspace          = game:GetService("Workspace")

local Shared    = ReplicatedStorage:WaitForChild("Shared")
local Data      = Shared:WaitForChild("Data")
local Auctions  = Data:WaitForChild("Auctions")
local Config    = require(Auctions:WaitForChild("Config"))
local VehiclesData = require(Data:WaitForChild("Vehicles"):WaitForChild("Data"))

local PROMPT_TAG    = Config.World.PromptTag
local GARAGE_NAME   = Config.World.GarageName
local MODELS_FOLDER = Config.Display.ModelsFolderName
local REWARD_ATT_NAMES = Config.World.RewardAttachmentNames

-- Build lookup for vehicles
local byKey, byDisplay = {}, {}
for key, vd in VehiclesData do
    local rec = { key = key, display = vd.DisplayName or key, tier = vd.Tier or 0, price = vd.Price or 0 }
    byKey[key] = rec
    if vd.DisplayName then byDisplay[vd.DisplayName:lower()] = rec end
end

local function matchVehicle(name)
    if not name then return nil end
    local low = name:lower()
    if byKey[low] then return byKey[low] end
    if byDisplay[low] then return byDisplay[low] end
    for k, rec in byKey do
        if #k >= 4 and low:find(k, 1, true) then return rec end
    end
    return nil
end

-- ============================================================
-- READ CONTENTS
-- ============================================================
local function readGarageContents(garage)
    local vv = Workspace:FindFirstChild("VehicleViews")
    if vv then
        local anchor = garage.PrimaryPart or garage:FindFirstChildWhichIsA("BasePart", true)
        if anchor then
            local best, bestD
            for _, m in vv:GetChildren() do
                if m:IsA("Model") and m:GetAttribute("IsGarageDisplayVehicle") == true then
                    local pos = m:GetAttribute("JunkSpawnCFrame")
                    pos = (typeof(pos) == "CFrame" and pos.Position) or (m.PrimaryPart and m.PrimaryPart.Position) or m:GetPivot().Position
                    local d = (pos - anchor.Position).Magnitude
                    if d <= 200 and (not bestD or d < bestD) then
                        bestD, best = d, m
                    end
                end
            end
            if best then
                local name = best:GetAttribute("VehicleName") or best.Name
                local v = matchVehicle(name)
                if v then
                    return {
                        kind = "Vehicle",
                        display = v.display,
                        tier = best:GetAttribute("JunkTier") or v.tier,
                        price = best:GetAttribute("JunkPrice") or v.price,
                        grade = best:GetAttribute("Grade") or 0,
                        source = "VehicleViews preview"
                    }
                end
            end
        end
    end

    local models = garage:FindFirstChild(MODELS_FOLDER, true)
    if models then
        for _, c in models:GetDescendants() do
            if c.Name == "Money" then return { kind = "Money", display = "Money", source = "Models folder" } end
            if c.Name == "XP"    then return { kind = "XP", display = "XP", source = "Models folder" } end
            local v = matchVehicle(c.Name)
            if v then return { kind = "Vehicle", display = v.display, tier = v.tier, price = v.price, source = "Models folder" } end
        end
    end

    for _, d in garage:GetDescendants() do
        if REWARD_ATT_NAMES[d.Name] then
            for _, c in d:GetDescendants() do
                if c.Name == "Money" then return { kind = "Money", display = "Money", source = "REWARD_ATT" } end
                if c.Name == "XP"    then return { kind = "XP", display = "XP", source = "REWARD_ATT" } end
                local v = matchVehicle(c.Name)
                if v then return { kind = "Vehicle", display = v.display, tier = v.tier, price = v.price, source = "REWARD_ATT" } end
            end
        end
    end

    for _, d in garage:GetDescendants() do
        if d.Name == "Money" then return { kind = "Money", display = "Money", source = "descendant" } end
        if d.Name == "XP"    then return { kind = "XP", display = "XP", source = "descendant" } end
    end

    return nil
end

-- ============================================================
-- PALETTES / HELPERS  (no icons — pure color + type)
-- ============================================================
local PALETTES = {
    Money   = { accent = Color3.fromRGB(90, 220, 130),  dark = Color3.fromRGB(14, 32, 20) },
    XP      = { accent = Color3.fromRGB(140, 180, 255), dark = Color3.fromRGB(16, 22, 44) },
    Tier1   = { accent = Color3.fromRGB(160, 170, 185), dark = Color3.fromRGB(20, 22, 28) },
    Tier2   = { accent = Color3.fromRGB(150, 220, 170), dark = Color3.fromRGB(16, 30, 22) },
    Tier3   = { accent = Color3.fromRGB(255, 185, 70),  dark = Color3.fromRGB(38, 26, 10) },
    Tier4   = { accent = Color3.fromRGB(255, 90, 100),  dark = Color3.fromRGB(42, 12, 18) },
    Unknown = { accent = Color3.fromRGB(210, 195, 90),  dark = Color3.fromRGB(28, 26, 12) },
}

local function getPalette(reward)
    if not reward then return PALETTES.Unknown end
    if reward.kind == "Money" then return PALETTES.Money end
    if reward.kind == "XP"    then return PALETTES.XP end
    local t = reward.tier or 0
    if t >= 4 then return PALETTES.Tier4 end
    if t == 3 then return PALETTES.Tier3 end
    if t == 2 then return PALETTES.Tier2 end
    return PALETTES.Tier1
end

local function fmt(n)
    n = math.floor(tonumber(n) or 0)
    local s = tostring(n)
    local k
    repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
    return s
end

-- ============================================================
-- OVERLAY (pure UI — no emoji)
-- ============================================================
local function render(g, reward)
    local anchor = g.PrimaryPart or g:FindFirstChildWhichIsA("BasePart", true)
    if not anchor then return nil end

    local pal = getPalette(reward)

    local bb = Instance.new("BillboardGui")
    bb.Name = "DD_AuctionReveal"
    bb.Size = UDim2.new(0, 300, 0, 92)
    bb.StudsOffset = Vector3.new(0, 11, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = 500
    bb.Adornee = anchor
    bb.ResetOnSpawn = false

    -- Soft outer glow (pulses for tier 4)
    local glow = Instance.new("Frame", bb)
    glow.Name = "Glow"
    glow.AnchorPoint = Vector2.new(0.5, 0.5)
    glow.Position = UDim2.fromScale(0.5, 0.5)
    glow.Size = UDim2.fromScale(0.75, 0.75)
    glow.BackgroundColor3 = pal.accent
    glow.BackgroundTransparency = 0.78
    glow.BorderSizePixel = 0
    glow.ZIndex = 0
    Instance.new("UICorner", glow).CornerRadius = UDim.new(0, 16)

    -- Main card
    local card = Instance.new("Frame", bb)
    card.Name = "Card"
    card.AnchorPoint = Vector2.new(0.5, 0.5)
    card.Position = UDim2.fromScale(0.5, 0.5)
    card.Size = UDim2.fromScale(0.85, 0.85)
    card.BackgroundColor3 = Color3.fromRGB(12, 13, 18)
    card.BackgroundTransparency = 1
    card.BorderSizePixel = 0
    card.ClipsDescendants = true
    card.ZIndex = 1
    Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)

    local bgGrad = Instance.new("UIGradient", card)
    bgGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, pal.dark),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(8, 9, 13)),
    })
    bgGrad.Rotation = 90

    local stroke = Instance.new("UIStroke", card)
    stroke.Color = pal.accent
    stroke.Thickness = 1.5
    stroke.Transparency = 1

    local pad = Instance.new("UIPadding", card)
    pad.PaddingTop = UDim.new(0, 10)
    pad.PaddingBottom = UDim.new(0, 10)
    pad.PaddingLeft = UDim.new(0, 14)
    pad.PaddingRight = UDim.new(0, 14)

    -- Header: accent dot + "AUCTION REWARD" (+ optional tier badge)
    local header = Instance.new("Frame", card)
    header.BackgroundTransparency = 1
    header.Size = UDim2.new(1, 0, 0, 13)
    header.ZIndex = 2

    local dot = Instance.new("Frame", header)
    dot.Size = UDim2.new(0, 6, 0, 6)
    dot.AnchorPoint = Vector2.new(0, 0.5)
    dot.Position = UDim2.new(0, 0, 0.5, 0)
    dot.BackgroundColor3 = pal.accent
    dot.BorderSizePixel = 0
    dot.ZIndex = 2
    Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

    local headerLabel = Instance.new("TextLabel", header)
    headerLabel.BackgroundTransparency = 1
    headerLabel.Position = UDim2.new(0, 12, 0, 0)
    headerLabel.Size = UDim2.new(0.7, -12, 1, 0)
    headerLabel.Font = Enum.Font.GothamBold
    headerLabel.TextSize = 10
    headerLabel.TextColor3 = pal.accent
    headerLabel.TextXAlignment = Enum.TextXAlignment.Left
    headerLabel.Text = "AUCTION REWARD"
    headerLabel.ZIndex = 2

    if reward and reward.kind == "Vehicle" and (reward.tier or 0) > 0 then
        local badge = Instance.new("Frame", header)
        badge.AnchorPoint = Vector2.new(1, 0.5)
        badge.Position = UDim2.new(1, 0, 0.5, 0)
        badge.Size = UDim2.new(0, 52, 1, 0)
        badge.BackgroundColor3 = pal.accent
        badge.BackgroundTransparency = 0.8
        badge.BorderSizePixel = 0
        badge.ZIndex = 2
        Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 4)

        local badgeStroke = Instance.new("UIStroke", badge)
        badgeStroke.Color = pal.accent
        badgeStroke.Thickness = 1
        badgeStroke.Transparency = 0.4

        local badgeLabel = Instance.new("TextLabel", badge)
        badgeLabel.BackgroundTransparency = 1
        badgeLabel.Size = UDim2.fromScale(1, 1)
        badgeLabel.Font = Enum.Font.GothamBold
        badgeLabel.TextSize = 10
        badgeLabel.TextColor3 = pal.accent
        badgeLabel.Text = "TIER " .. reward.tier
        badgeLabel.ZIndex = 2
    end

    -- Divider under header
    local divider = Instance.new("Frame", card)
    divider.Position = UDim2.new(0, 0, 0, 16)
    divider.Size = UDim2.new(1, 0, 0, 1)
    divider.BackgroundColor3 = pal.accent
    divider.BackgroundTransparency = 0.7
    divider.BorderSizePixel = 0
    divider.ZIndex = 2

    -- Title
    local title = Instance.new("TextLabel", card)
    title.Position = UDim2.new(0, 0, 0, 20)
    title.Size = UDim2.new(1, 0, 0, 24)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBold
    title.TextSize = 22
    title.TextColor3 = Color3.fromRGB(245, 245, 250)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.TextTruncate = Enum.TextTruncate.AtEnd
    title.ZIndex = 2

    -- Meta line
    local meta = Instance.new("TextLabel", card)
    meta.Position = UDim2.new(0, 0, 0, 44)
    meta.Size = UDim2.new(1, 0, 0, 14)
    meta.BackgroundTransparency = 1
    meta.Font = Enum.Font.Gotham
    meta.TextSize = 12
    meta.TextColor3 = Color3.fromRGB(160, 160, 175)
    meta.TextXAlignment = Enum.TextXAlignment.Left
    meta.ZIndex = 2

    if reward then
        if reward.kind == "Money" then
            title.Text = "Money"
            title.TextColor3 = pal.accent
            meta.Text = "Cash payout"
        elseif reward.kind == "XP" then
            title.Text = "Experience"
            title.TextColor3 = pal.accent
            meta.Text = "XP reward"
        elseif reward.kind == "Vehicle" then
            title.Text = reward.display
            meta.Text = "$" .. fmt(reward.price) .. "  \u{00B7}  Grade " .. (reward.grade or 0)
        end
    else
        title.Text = "Analyzing..."
        title.TextColor3 = pal.accent
        meta.Text = "Contents not yet replicated"
    end

    -- Entrance animation
    local ti = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    TweenService:Create(card, ti, {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 0,
    }):Play()
    TweenService:Create(glow, ti, { Size = UDim2.fromScale(1, 1) }):Play()
    TweenService:Create(stroke, TweenInfo.new(0.5), { Transparency = 0.2 }):Play()

    -- Tier 4 pulse
    if reward and reward.kind == "Vehicle" and (reward.tier or 0) >= 4 then
        task.spawn(function()
            while card.Parent do
                TweenService:Create(glow, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
                    { BackgroundTransparency = 0.5 }):Play()
                task.wait(0.8)
                if not card.Parent then break end
                TweenService:Create(glow, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
                    { BackgroundTransparency = 0.8 }):Play()
                task.wait(0.8)
            end
        end)
    end

    bb.Parent = anchor
    return bb
end

-- ============================================================
-- LOOP
-- ============================================================
local overlays   = {}
local lastReward = {}
local refreshing = {}

local function clear(g)
    if overlays[g] then
        if overlays[g].Parent then overlays[g]:Destroy() end
        overlays[g] = nil
    end
    lastReward[g] = nil
end

local function sameReward(a, b)
    if a == nil and b == nil then return true end
    if a == nil or b == nil then return false end
    return a.kind == b.kind
       and a.display == b.display
       and (a.tier or 0) == (b.tier or 0)
       and (a.price or 0) == (b.price or 0)
       and (a.grade or 0) == (b.grade or 0)
end

local function refresh(g)
    if refreshing[g] then return end
    refreshing[g] = true
    pcall(function()
        local reward = readGarageContents(g)
        if overlays[g] and overlays[g].Parent and sameReward(lastReward[g], reward) then
            return
        end
        clear(g)
        lastReward[g] = reward
        overlays[g] = render(g, reward)
    end)
    refreshing[g] = nil
end

local function scan()
    local seen = {}
    for _, prompt in CollectionService:GetTagged(PROMPT_TAG) do
        local g = prompt:FindFirstAncestor(GARAGE_NAME) or prompt:FindFirstAncestorOfClass("Model")
        if g and g.Parent then
            seen[g] = true
            refresh(g)
        end
    end
    for g in overlays do
        if not seen[g] or not g.Parent then clear(g) end
    end
end

task.wait(2)
scan()

task.spawn(function()
    while true do
        task.wait(2)
        pcall(scan)
    end
end)

CollectionService:GetInstanceAddedSignal(PROMPT_TAG):Connect(function(obj)
    task.wait(0.5)
    pcall(scan)
end)

for _, prompt in CollectionService:GetTagged(PROMPT_TAG) do
    if prompt:IsA("ProximityPrompt") then
        prompt.Triggered:Connect(function()
            local g = prompt:FindFirstAncestor(GARAGE_NAME) or prompt:FindFirstAncestorOfClass("Model")
            if g then
                for i = 0, 8 do
                    task.wait(0.1)
                    pcall(refresh, g)
                end
            end
        end)
    end
end

print("[DD auction reveal v3] armed. pure UI.")
