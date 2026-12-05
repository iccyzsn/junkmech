-- language: Luau, file: auction_reveal_v3.lua, runtime: Roblox client (Delta)
-- Reads exact contents from VehicleViews (cars) AND inside the Garage model (money/XP).

local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local CollectionService  = game:GetService("CollectionService")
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
    -- 1. Check Workspace.VehicleViews for nearest display car (predicts car rewards)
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

    -- 2. Check inside the garage for Money, XP, or REWARD_ATT models
    local models = garage:FindFirstChild(MODELS_FOLDER, true)
    if models then
        for _, c in models:GetDescendants() do
            if c.Name == "Money" then return { kind = "Money", display = "Money", source = "Models folder" } end
            if c.Name == "XP"    then return { kind = "XP", display = "XP", source = "Models folder" } end
            local v = matchVehicle(c.Name)
            if v then return { kind = "Vehicle", display = v.display, tier = v.tier, price = v.price, source = "Models folder" } end
        end
    end

    -- 3. Check REWARD_ATT attachments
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

    -- 4. Fallback: any descendant named Money/XP
    for _, d in garage:GetDescendants() do
        if d.Name == "Money" then return { kind = "Money", display = "Money", source = "descendant" } end
        if d.Name == "XP"    then return { kind = "XP", display = "XP", source = "descendant" } end
    end

    return nil
end

-- ============================================================
-- OVERLAY
-- ============================================================
local function tierColor(t)
    if t >= 4 then return Color3.fromRGB(255, 90, 90) end
    if t == 3 then return Color3.fromRGB(255, 180, 60) end
    if t == 2 then return Color3.fromRGB(190, 220, 190) end
    return Color3.fromRGB(150, 150, 160)
end

local function render(g, reward)
    local anchor = g.PrimaryPart or g:FindFirstChildWhichIsA("BasePart", true)
    if not anchor then return nil end

    local bb = Instance.new("BillboardGui")
    bb.Name = "DD_AuctionReveal"
    bb.Size = UDim2.new(0, 260, 0, reward and 76 or 50)
    bb.StudsOffset = Vector3.new(0, 10, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = 500
    bb.Adornee = anchor

    local f = Instance.new("Frame", bb)
    f.Size = UDim2.fromScale(1, 1)
    f.BackgroundColor3 = Color3.fromRGB(10, 10, 16)
    f.BackgroundTransparency = 0.12
    f.BorderSizePixel = 0
    Instance.new("UICorner", f).CornerRadius = UDim.new(0, 8)
    local st = Instance.new("UIStroke", f)
    st.Color = reward and tierColor(reward.tier or 0) or Color3.fromRGB(90, 90, 100)
    st.Thickness = 2
    local pad = Instance.new("UIPadding", f)
    pad.PaddingTop = UDim.new(0, 6); pad.PaddingBottom = UDim.new(0, 6)
    pad.PaddingLeft = UDim.new(0, 8); pad.PaddingRight = UDim.new(0, 8)
    local layout = Instance.new("UIListLayout", f)
    layout.Padding = UDim.new(0, 2); layout.SortOrder = Enum.SortOrder.LayoutOrder

    local order = 0
    local function row(text, size, color, bold)
        order = order + 1
        local l = Instance.new("TextLabel", f)
        l.Size = UDim2.new(1, 0, 0, size)
        l.BackgroundTransparency = 1
        l.Font = bold and Enum.Font.GothamBold or Enum.Font.Code
        l.TextSize = size
        l.TextColor3 = color or Color3.new(1, 1, 1)
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Text = text
        l.LayoutOrder = order
    end

    if reward then
        if reward.kind == "Money" then
            row("INSIDE:  MONEY", 16, Color3.fromRGB(120, 230, 120), true)
            row("read via: " .. (reward.source or "?"), 9, Color3.fromRGB(110, 110, 120))
        elseif reward.kind == "XP" then
            row("INSIDE:  XP", 16, Color3.fromRGB(140, 180, 255), true)
            row("read via: " .. (reward.source or "?"), 9, Color3.fromRGB(110, 110, 120))
        elseif reward.kind == "Vehicle" then
            row("INSIDE:  " .. reward.display:sub(1, 22), 16, tierColor(reward.tier), true)
            row(("$%s  ·  G%d  ·  Tier %d"):format(tostring(math.floor(reward.price)), reward.grade, reward.tier), 10, Color3.fromRGB(190, 190, 200))
            row("read via: " .. (reward.source or "?"), 9, Color3.fromRGB(110, 110, 120))
        end
    else
        row("INSIDE:  unknown", 13, Color3.fromRGB(200, 200, 100), true)
        row("no reward replicated yet", 9, Color3.fromRGB(150, 150, 160))
    end

    bb.Parent = anchor
    return bb
end

-- ============================================================
-- LOOP
-- ============================================================
local overlays = {}
local refreshing = {}

local function clear(g)
    if overlays[g] then
        if overlays[g].Parent then overlays[g]:Destroy() end
        overlays[g] = nil
    end
end

local function refresh(g)
    if refreshing[g] then return end
    refreshing[g] = true
    pcall(function()
        clear(g)
        local reward = readGarageContents(g)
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

-- Update when a garage opens (new contents land in Models / REWARD_ATT)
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

print("[DD auction reveal v3] armed. cars AND money.")
