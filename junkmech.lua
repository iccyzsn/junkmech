-- language: Luau, file: auction_reveal_v4.lua, runtime: Roblox client (Delta)
-- Richer UI, deeper details, badges, condition parsing.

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

-- Vehicle Index
local byKey = {}
for key, vd in VehiclesData do byKey[key] = vd end

local function matchVehicle(name)
    if not name then return nil end
    local low = name:lower()
    if byKey[low] then return byKey[low] end
    for k, v in byKey do
        if #k >= 4 and low:find(k, 1, true) then return v end
    end
    return nil
end

-- ============================================================
-- READ CONTENTS (DEEP)
-- ============================================================
local function readGarageContents(garage)
    -- 1. Check VehicleViews
    local vv = Workspace:FindFirstChild("VehicleViews")
    local anchor = garage.PrimaryPart or garage:FindFirstChildWhichIsA("BasePart", true)
    if vv and anchor then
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
            local vData = matchVehicle(name)
            if vData then
                local wear = 0
                local partsStr = best:GetAttribute("Parts")
                if type(partsStr) == "string" then
                    local success, decoded = pcall(function() return game:GetService("HttpService"):JSONDecode(partsStr) end)
                    if success and decoded then
                        local count, total = 0, 0
                        for _, part in pairs(decoded) do
                            if part.wear then total = total + part.wear; count = count + 1 end
                        end
                        if count > 0 then wear = total / count end
                    end
                end
                return {
                    kind = "Vehicle",
                    display = vData.DisplayName or name,
                    tier = best:GetAttribute("JunkTier") or vData.Tier or 1,
                    price = best:GetAttribute("JunkPrice") or vData.Price or 0,
                    grade = best:GetAttribute("Grade") or 1,
                    wear = wear,
                    source = "VehicleViews"
                }
            end
        end
    end

    -- 2. Check Models folder inside garage
    local models = garage:FindFirstChild(MODELS_FOLDER, true)
    if models then
        for _, c in models:GetDescendants() do
            if c.Name == "Money" then
                local amt = 0
                local val = c:FindFirstChildWhichIsA("NumberValue") or c:FindFirstChildWhichIsA("StringValue")
                if val then amt = tonumber(val.Value) or 0 end
                return { kind = "Money", display = "Cash", amount = amt, source = "Models" }
            end
            if c.Name == "XP" then return { kind = "XP", display = "XP", source = "Models" } end
            local vData = matchVehicle(c.Name)
            if vData then return { kind = "Vehicle", display = vData.DisplayName or c.Name, tier = vData.Tier or 1, price = vData.Price or 0, grade = 1, wear = 0, source = "Models" } end
        end
    end

    -- 3. Check REWARD_ATT attachments
    for _, d in garage:GetDescendants() do
        if REWARD_ATT_NAMES[d.Name] then
            for _, c in d:GetDescendants() do
                if c.Name == "Money" then return { kind = "Money", display = "Cash", amount = 0, source = "REWARD_ATT" } end
                if c.Name == "XP"    then return { kind = "XP", display = "XP", source = "REWARD_ATT" } end
                local vData = matchVehicle(c.Name)
                if vData then return { kind = "Vehicle", display = vData.DisplayName or c.Name, tier = vData.Tier or 1, price = vData.Price or 0, grade = 1, wear = 0, source = "REWARD_ATT" } end
            end
        end
    end

    return nil
end

-- ============================================================
-- UI HELPERS
-- ============================================================
local function tierColor(t)
    if t >= 4 then return Color3.fromRGB(255, 75, 75) end
    if t == 3 then return Color3.fromRGB(255, 160, 50) end
    if t == 2 then return Color3.fromRGB(100, 220, 100) end
    return Color3.fromRGB(160, 160, 170)
end

local function gradeLabel(g)
    if g == 3 then return "Mint" end
    if g == 2 then return "Used" end
    if g == 1 then return "Junk" end
    return "Unknown"
end

local function wearColor(w)
    if w < 0.3 then return Color3.fromRGB(100, 255, 100) end
    if w < 0.7 then return Color3.fromRGB(255, 255, 100) end
    return Color3.fromRGB(255, 100, 100)
end

-- ============================================================
-- RENDER
-- ============================================================
local function render(g, reward)
    local anchor = g.PrimaryPart or g:FindFirstChildWhichIsA("BasePart", true)
    if not anchor then return nil end

    local bb = Instance.new("BillboardGui")
    bb.Name = "DD_AuctionV4"
    bb.Size = UDim2.new(0, 290, 0, reward and 120 or 60)
    bb.StudsOffset = Vector3.new(0, 12, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = 500
    bb.Adornee = anchor

    -- Main Container
    local main = Instance.new("Frame", bb)
    main.Size = UDim2.fromScale(1, 1)
    main.BackgroundColor3 = Color3.fromRGB(14, 14, 20)
    main.BackgroundTransparency = 0.05
    main.BorderSizePixel = 0
    Instance.new("UICorner", main).CornerRadius = UDim.new(0, 10)

    local shadow = Instance.new("ImageLabel", main)
    shadow.Name = "Shadow"
    shadow.Size = UDim2.new(1, 10, 1, 10)
    shadow.Position = UDim2.new(0, -5, 0, -5)
    shadow.BackgroundTransparency = 1
    shadow.Image = "rbxassetid://1316045217"
    shadow.ImageColor3 = Color3.new(0,0,0)
    shadow.ImageTransparency = 0.6
    shadow.ScaleType = Enum.ScaleType.Slice
    shadow.SliceCenter = Rect.new(10,10,118,118)
    shadow.ZIndex = 0

    local stroke = Instance.new("UIStroke", main)
    stroke.Color = reward and tierColor(reward.tier or 0) or Color3.fromRGB(60, 60, 75)
    stroke.Thickness = 2
    stroke.Transparency = 0.1

    -- Header gradient bar
    local accentBar = Instance.new("Frame", main)
    accentBar.Size = UDim2.new(1, 0, 0, 4)
    accentBar.BackgroundColor3 = stroke.Color
    accentBar.BorderSizePixel = 0
    accentBar.ZIndex = 1
    Instance.new("UICorner", accentBar).CornerRadius = UDim.new(0, 10)
    -- square off bottom corners of the accent bar
    local fix = Instance.new("Frame", accentBar)
    fix.Size = UDim2.new(1, 0, 0.5, 0)
    fix.Position = UDim2.new(0, 0, 0.5, 0)
    fix.BackgroundColor3 = accentBar.BackgroundColor3
    fix.BorderSizePixel = 0

    local pad = Instance.new("UIPadding", main)
    pad.PaddingTop = UDim.new(0, 12)
    pad.PaddingBottom = UDim.new(0, 10)
    pad.PaddingLeft = UDim.new(0, 12)
    pad.PaddingRight = UDim.new(0, 12)

    local layout = Instance.new("UIListLayout", main)
    layout.Padding = UDim.new(0, 6)
    layout.SortOrder = Enum.SortOrder.LayoutOrder

    local order = 0
    local function row(text, size, color, bold, align)
        order = order + 1
        local l = Instance.new("TextLabel", main)
        l.Size = UDim2.new(1, 0, 0, size)
        l.BackgroundTransparency = 1
        l.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
        l.TextSize = size
        l.TextColor3 = color or Color3.fromRGB(240, 240, 245)
        l.TextXAlignment = align or Enum.TextXAlignment.Left
        l.Text = text
        l.LayoutOrder = order
        l.ZIndex = 2
        return l
    end

    if reward then
        if reward.kind == "Vehicle" then
            row("AUCTION PREVIEW", 10, Color3.fromRGB(150, 150, 160))
            row(reward.display, 20, tierColor(reward.tier), true)
            
            -- Badges row
            order = order + 1
            local badgeRow = Instance.new("Frame", main)
            badgeRow.Size = UDim2.new(1, 0, 0, 20)
            badgeRow.BackgroundTransparency = 1
            badgeRow.LayoutOrder = order
            badgeRow.ZIndex = 2
            local bl = Instance.new("UIListLayout", badgeRow)
            bl.FillDirection = Enum.FillDirection.Horizontal
            bl.Padding = UDim.new(0, 6)
            
            local function mkBadge(txt, col)
                local b = Instance.new("TextLabel", badgeRow)
                b.BackgroundColor3 = col
                b.BackgroundTransparency = 0.8
                b.Size = UDim2.new(0, 0, 1, 0)
                b.AutomaticSize = Enum.AutomaticSize.X
                b.Font = Enum.Font.GothamBold
                b.TextSize = 10
                b.TextColor3 = col
                b.Text = " "..txt.." "
                Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
                local st = Instance.new("UIStroke", b)
                st.Color = col
                st.Thickness = 1
                st.Transparency = 0.5
            end
            mkBadge("TIER "..tostring(reward.tier), tierColor(reward.tier))
            mkBadge(gradeLabel(reward.grade):upper(), Color3.fromRGB(180, 180, 200))
            mkBadge("$"..tostring(math.floor(reward.price)), Color3.fromRGB(69, 255, 171))

            -- Condition bar
            if reward.wear and reward.wear > 0 then
                order = order + 1
                local cRow = Instance.new("Frame", main)
                cRow.Size = UDim2.new(1, 0, 0, 14)
                cRow.BackgroundTransparency = 1
                cRow.LayoutOrder = order
                cRow.ZIndex = 2
                
                local cText = Instance.new("TextLabel", cRow)
                cText.Size = UDim2.new(0.4, 0, 1, 0)
                cText.BackgroundTransparency = 1
                cText.Font = Enum.Font.Gotham
                cText.TextSize = 10
                cText.TextColor3 = Color3.fromRGB(160, 160, 170)
                cText.Text = "Engine Wear"
                cText.TextXAlignment = Enum.TextXAlignment.Left
                
                local barBg = Instance.new("Frame", cRow)
                barBg.Size = UDim2.new(0.55, 0, 0, 6)
                barBg.Position = UDim2.new(0.45, 0, 0.5, -3)
                barBg.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
                barBg.BorderSizePixel = 0
                Instance.new("UICorner", barBg).CornerRadius = UDim.new(1, 0)
                
                local barFill = Instance.new("Frame", barBg)
                barFill.Size = UDim2.new(reward.wear, 0, 1, 0)
                barFill.BackgroundColor3 = wearColor(reward.wear)
                barFill.BorderSizePixel = 0
                Instance.new("UICorner", barFill).CornerRadius = UDim.new(1, 0)
            end

        elseif reward.kind == "Money" then
            row("AUCTION PREVIEW", 10, Color3.fromRGB(150, 150, 160))
            row("CASH REWARD", 20, Color3.fromRGB(100, 255, 100), true)
            order = order + 1
            local desc = Instance.new("TextLabel", main)
            desc.Size = UDim2.new(1, 0, 0, 14)
            desc.BackgroundTransparency = 1
            desc.Font = Enum.Font.Gotham
            desc.TextSize = 11
            desc.TextColor3 = Color3.fromRGB(180, 180, 190)
            desc.Text = "Money pile detected inside garage"
            desc.LayoutOrder = order
            desc.ZIndex = 2
        elseif reward.kind == "XP" then
            row("AUCTION PREVIEW", 10, Color3.fromRGB(150, 150, 160))
            row("EXPERIENCE", 20, Color3.fromRGB(100, 180, 255), true)
        end
    else
        row("AUCTION PREVIEW", 10, Color3.fromRGB(150, 150, 160))
        row("SCANNING...", 16, Color3.fromRGB(200, 200, 100), true)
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
        local reward = readGarageContents(g)
        -- Check if reward changed to avoid needless UI redraws
        local current = overlays[g]
        local currentType = current and current:GetAttribute("RewardType")
        local newType = reward and (reward.kind .. (reward.display or "")) or "none"
        
        if currentType == newType then return end -- no change
        
        clear(g)
        local newGui = render(g, reward)
        if newGui then
            newGui:SetAttribute("RewardType", newType)
            overlays[g] = newGui
        end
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
        task.wait(1.5)
        pcall(scan)
    end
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

print("[DD auction v4] armed. rich UI.")
