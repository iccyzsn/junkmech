-- language: Luau
-- Auction Reveal V6 Fixed (Pre-buy detection active)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Auctions = Data:WaitForChild("Auctions")

local Config = require(Auctions:WaitForChild("Config"))
local VehiclesData = require(Data:WaitForChild("Vehicles"):WaitForChild("Data"))

local PROMPT_TAG = Config.World.PromptTag
local MODELS_FOLDER = Config.Display.ModelsFolderName
local REWARD_ATT_NAMES = Config.World.RewardAttachmentNames

--============================================================
-- VEHICLE INDEX
--============================================================

local byKey = {}
for key, vehicleData in pairs(VehiclesData) do
    byKey[string.lower(tostring(key))] = vehicleData
end

local function matchVehicle(name)
    if type(name) ~= "string" then return nil end
    local low = string.lower(name)
    if byKey[low] then return byKey[low] end
    for key, vehicleData in pairs(byKey) do
        if #key >= 4 and string.find(low, key, 1, true) then return vehicleData end
    end
    return nil
end

--============================================================
-- POSITION HELPERS
--============================================================

local function getPromptPosition(prompt)
    if not prompt or not prompt.Parent then return nil end
    local parent = prompt.Parent
    if parent:IsA("Attachment") then
        return parent.WorldPosition
    elseif parent:IsA("BasePart") then
        return parent.Position
    elseif parent:IsA("Model") then
        return parent:GetPivot().Position
    end
    local part = parent:FindFirstChildWhichIsA("BasePart", true)
    return part and part.Position or nil
end

local function getPromptAnchor(prompt)
    if not prompt or not prompt.Parent then return nil end
    local parent = prompt.Parent
    if parent:IsA("Attachment") or parent:IsA("BasePart") then return parent end
    if parent:IsA("Model") then return parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart", true) end
    return parent:FindFirstChildWhichIsA("BasePart", true)
end

--============================================================
-- VEHICLE WEAR
--============================================================

local function getAverageWear(model)
    local partsString = model:GetAttribute("Parts")
    if type(partsString) ~= "string" then return 0 end

    local success, decoded = pcall(function() return HttpService:JSONDecode(partsString) end)
    if not success or type(decoded) ~= "table" then return 0 end

    local total, count = 0, 0
    for _, part in pairs(decoded) do
        if type(part) == "table" then
            local wear = tonumber(part.wear)
            if wear then
                total += wear
                count += 1
            end
        end
    end
    return count > 0 and (total / count) or 0
end

--============================================================
-- READ CONTENTS
--============================================================

local function readContents(prompt)
    local promptPosition = getPromptPosition(prompt)
    if not promptPosition then return nil end

    local garage = prompt:FindFirstAncestor(Config.World.GarageName) or prompt:FindFirstAncestorWhichIsA("Model")

    -- 1. Look for a replicated garage display vehicle.
    local vehicleViews = Workspace:FindFirstChild("VehicleViews")
    if vehicleViews then
        local bestModel = nil
        local bestDistance = nil

        for _, model in ipairs(vehicleViews:GetChildren()) do
            if model:IsA("Model") and model:GetAttribute("IsGarageDisplayVehicle") == true then
                local spawnCFrame = model:GetAttribute("JunkSpawnCFrame")
                local vehiclePosition = (typeof(spawnCFrame) == "CFrame" and spawnCFrame.Position) or model:GetPivot().Position

                if vehiclePosition then
                    local distance = (vehiclePosition - promptPosition).Magnitude
                    -- Fixed: Increased from 30 to 120 because garage doors are large.
                    if distance < 120 and (not bestDistance or distance < bestDistance) then
                        bestDistance = distance
                        bestModel = model
                    end
                end
            end
        end

        if bestModel then
            local vehicleName = bestModel:GetAttribute("VehicleName") or bestModel.Name
            local vehicleData = matchVehicle(vehicleName)

            if vehicleData then
                return {
                    kind = "Vehicle",
                    display = vehicleData.DisplayName or vehicleName,
                    tier = tonumber(bestModel:GetAttribute("JunkTier")) or tonumber(vehicleData.Tier) or 1,
                    price = tonumber(bestModel:GetAttribute("JunkPrice")) or tonumber(vehicleData.Price) or 0,
                    grade = tonumber(bestModel:GetAttribute("Grade")) or 1,
                    wear = getAverageWear(bestModel),
                }
            end
        end
    end

    -- 2. Check inside the garage for Money/XP (only exists after opening).
    if garage then
        local models = garage:FindFirstChild(MODELS_FOLDER, true)
        if models then
            for _, child in ipairs(models:GetDescendants()) do
                if child.Name == "Money" then return { kind = "Money", display = "Cash" } end
                if child.Name == "XP" then return { kind = "XP", display = "XP" } end
            end
        end

        for _, descendant in ipairs(garage:GetDescendants()) do
            if REWARD_ATT_NAMES[descendant.Name] then
                for _, child in ipairs(descendant:GetDescendants()) do
                    if child.Name == "Money" then return { kind = "Money", display = "Cash" } end
                    if child.Name == "XP" then return { kind = "XP", display = "XP" } end
                end
            end
        end
    end

    -- 3. Fallback: If there's no car preview, it means the game rolled Cash/XP.
    -- Show the odds-based hint instead of "NOT LOADED".
    return {
        kind = "Money",
        display = "CASH (ODDS)",
        tier = 0, price = 0, grade = 0, wear = 0
    }
end

--============================================================
-- UI HELPERS
--============================================================

local function tierColor(tier)
    tier = tonumber(tier) or 1
    if tier >= 4 then return Color3.fromRGB(255, 75, 75) end
    if tier == 3 then return Color3.fromRGB(255, 160, 50) end
    if tier == 2 then return Color3.fromRGB(100, 220, 100) end
    return Color3.fromRGB(160, 160, 170)
end

local function gradeLabel(grade)
    grade = tonumber(grade) or 0
    if grade == 3 then return "MINT" end
    if grade == 2 then return "USED" end
    if grade == 1 then return "JUNK" end
    return "UNKNOWN"
end

local function wearColor(wear)
    if wear < 0.3 then return Color3.fromRGB(100, 255, 100) end
    if wear < 0.7 then return Color3.fromRGB(255, 255, 100) end
    return Color3.fromRGB(255, 100, 100)
end

--============================================================
-- RENDER OVERLAY
--============================================================

local function render(prompt, reward)
    local anchor = getPromptAnchor(prompt)
    if not anchor then return nil end

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "DD_AuctionV6"
    billboard.Size = UDim2.fromOffset(220, 100)
    billboard.StudsOffset = Vector3.new(0, 6, 0)
    billboard.AlwaysOnTop = true
    billboard.MaxDistance = 300
    billboard.Adornee = anchor

    -- Shadow
    local shadow = Instance.new("ImageLabel")
    shadow.Size = UDim2.new(1, 16, 1, 16)
    shadow.Position = UDim2.new(0, -8, 0, -8)
    shadow.BackgroundTransparency = 1
    shadow.Image = "rbxassetid://1316045217"
    shadow.ImageColor3 = Color3.new(0, 0, 0)
    shadow.ImageTransparency = 0.5
    shadow.ScaleType = Enum.ScaleType.Slice
    shadow.SliceCenter = Rect.new(10, 10, 118, 118)
    shadow.ZIndex = 1
    shadow.Parent = billboard

    -- Main container
    local main = Instance.new("Frame")
    main.Size = UDim2.fromScale(1, 1)
    main.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
    main.BackgroundTransparency = 0.05
    main.BorderSizePixel = 0
    main.ZIndex = 2
    main.Parent = billboard
    Instance.new("UICorner", main).CornerRadius = UDim.new(0, 8)

    local stroke = Instance.new("UIStroke")
    stroke.Color = reward and tierColor(reward.tier) or Color3.fromRGB(60, 60, 75)
    stroke.Thickness = 2
    stroke.Transparency = 0.1
    stroke.Parent = main

    -- Accent bar
    local accent = Instance.new("Frame")
    accent.Size = UDim2.new(1, 0, 0, 4)
    accent.BackgroundColor3 = stroke.Color
    accent.BorderSizePixel = 0
    accent.ZIndex = 3
    accent.Parent = main
    Instance.new("UICorner", accent).CornerRadius = UDim.new(0, 8)

    -- Content
    local content = Instance.new("Frame")
    content.Size = UDim2.new(1, -16, 1, -16)
    content.Position = UDim2.fromOffset(8, 8)
    content.BackgroundTransparency = 1
    content.ZIndex = 3
    content.Parent = main

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 4)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = content

    local order = 0

    local function addRow(text, height, color, bold)
        order += 1
        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1, 0, 0, height)
        label.BackgroundTransparency = 1
        label.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
        label.TextSize = height
        label.TextColor3 = color or Color3.fromRGB(240, 240, 245)
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextYAlignment = Enum.TextYAlignment.Center
        label.TextWrapped = true
        label.Text = tostring(text)
        label.LayoutOrder = order
        label.ZIndex = 4
        label.Parent = content
        return label
    end

    local function addBadgeRow(rewardData)
        order += 1
        local badgeRow = Instance.new("Frame")
        badgeRow.Size = UDim2.new(1, 0, 0, 20)
        badgeRow.BackgroundTransparency = 1
        badgeRow.LayoutOrder = order
        badgeRow.ZIndex = 4
        badgeRow.Parent = content

        local badgeLayout = Instance.new("UIListLayout")
        badgeLayout.FillDirection = Enum.FillDirection.Horizontal
        badgeLayout.Padding = UDim.new(0, 6)
        badgeLayout.Parent = badgeRow

        local function makeBadge(text, color)
            local badge = Instance.new("TextLabel")
            badge.BackgroundColor3 = color
            badge.BackgroundTransparency = 0.85
            badge.Size = UDim2.new(0, 0, 1, 0)
            badge.AutomaticSize = Enum.AutomaticSize.X
            badge.Font = Enum.Font.GothamBold
            badge.TextSize = 10
            badge.TextColor3 = color
            badge.Text = " " .. tostring(text) .. " "
            badge.ZIndex = 5
            badge.Parent = badgeRow
            Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 4)

            local badgeStroke = Instance.new("UIStroke")
            badgeStroke.Color = color
            badgeStroke.Thickness = 1
            badgeStroke.Transparency = 0.5
            badgeStroke.Parent = badge
        end

        makeBadge("TIER " .. tostring(rewardData.tier), tierColor(rewardData.tier))
        makeBadge(gradeLabel(rewardData.grade), Color3.fromRGB(180, 180, 200))
        makeBadge("$" .. tostring(math.floor(rewardData.price)), Color3.fromRGB(69, 255, 171))
    end

    local function addWearBar(wear)
        order += 1
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 14)
        row.BackgroundTransparency = 1
        row.LayoutOrder = order
        row.ZIndex = 4
        row.Parent = content

        local text = Instance.new("TextLabel")
        text.Size = UDim2.new(0.4, 0, 1, 0)
        text.BackgroundTransparency = 1
        text.Font = Enum.Font.Gotham
        text.TextSize = 10
        text.TextColor3 = Color3.fromRGB(160, 160, 170)
        text.Text = "Engine Wear"
        text.TextXAlignment = Enum.TextXAlignment.Left
        text.ZIndex = 5
        text.Parent = row

        local background = Instance.new("Frame")
        background.Size = UDim2.new(0.55, 0, 0, 6)
        background.Position = UDim2.new(0.45, 0, 0.5, -3)
        background.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
        background.BorderSizePixel = 0
        background.ZIndex = 5
        background.Parent = row
        Instance.new("UICorner", background).CornerRadius = UDim.new(1, 0)

        local fill = Instance.new("Frame")
        fill.Size = UDim2.new(math.clamp(wear, 0, 1), 0, 1, 0)
        fill.BackgroundColor3 = wearColor(wear)
        fill.BorderSizePixel = 0
        fill.ZIndex = 6
        fill.Parent = background
        Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
    end

    -- Display reward information
    if reward then
        if reward.kind == "Vehicle" then
            addRow("AUCTION PREVIEW", 10, Color3.fromRGB(150, 150, 160))
            addRow(reward.display, 20, tierColor(reward.tier), true)
            addBadgeRow(reward)

            if reward.wear and reward.wear > 0 then
                addWearBar(reward.wear)
            end

        elseif reward.kind == "Money" then
            addRow("AUCTION PREVIEW", 10, Color3.fromRGB(150, 150, 160))
            addRow(reward.display == "Cash" and "CASH REWARD" or reward.display, 20, Color3.fromRGB(100, 255, 100), true)
            if reward.display == "CASH (ODDS)" then
                addRow("No car preview detected", 11, Color3.fromRGB(180, 180, 190))
            else
                addRow("Money pile inside garage", 11, Color3.fromRGB(180, 180, 190))
            end

        elseif reward.kind == "XP" then
            addRow("AUCTION PREVIEW", 10, Color3.fromRGB(150, 150, 160))
            addRow("EXPERIENCE", 20, Color3.fromRGB(100, 180, 255), true)
        end
    end

    -- Calculate content height
    local totalHeight = 0
    local count = 0
    for _, child in ipairs(content:GetChildren()) do
        if child:IsA("GuiObject") and child ~= layout then
            totalHeight += child.Size.Y.Offset
            count += 1
        end
    end
    totalHeight += count > 1 and (count - 1) * 4 or 0

    billboard.Size = UDim2.fromOffset(220, totalHeight + 16)
    billboard.Parent = anchor

    return billboard
end

--============================================================
-- REFRESH / CLEANUP
--============================================================

local overlays = {}
local refreshing = {}

local function clear(prompt)
    local gui = overlays[prompt]
    if gui then
        gui:Destroy()
        overlays[prompt] = nil
    end
end

local function refresh(prompt)
    if not prompt or not prompt.Parent then
        clear(prompt)
        return
    end
    if refreshing[prompt] then return end
    refreshing[prompt] = true

    local success, err = pcall(function()
        local reward = readContents(prompt)
        local newType = "none"
        if reward then
            newType = tostring(reward.kind) .. tostring(reward.display or "") .. tostring(reward.tier or "") .. tostring(reward.price or "")
        end

        local current = overlays[prompt]
        if current and current.Parent and current:GetAttribute("RewardType") == newType then
            return
        end

        clear(prompt)
        local newGui = render(prompt, reward)
        if newGui then
            newGui:SetAttribute("RewardType", newType)
            overlays[prompt] = newGui
        end
    end)

    if not success then
        warn("[DD Auction V6] Refresh error:", err)
    end
    refreshing[prompt] = nil
end

--============================================================
-- SCAN
--============================================================

local function scan()
    local seen = {}
    for _, prompt in ipairs(CollectionService:GetTagged(PROMPT_TAG)) do
        if prompt:IsA("ProximityPrompt") then
            seen[prompt] = true
            refresh(prompt)
        end
    end
    for prompt in pairs(overlays) do
        if not seen[prompt] or not prompt.Parent then
            clear(prompt)
        end
    end
end

--============================================================
-- START
--============================================================

task.wait(2)
scan()

task.spawn(function()
    while task.wait(1.5) do
        pcall(scan)
    end
end)

for _, prompt in ipairs(CollectionService:GetTagged(PROMPT_TAG)) do
    if prompt:IsA("ProximityPrompt") then
        prompt.Triggered:Connect(function()
            for _ = 1, 8 do
                task.wait(0.1)
                if not prompt.Parent then break end
                refresh(prompt)
            end
        end)
    end
end

CollectionService:GetInstanceAddedSignal(PROMPT_TAG):Connect(function(instance)
    if instance:IsA("ProximityPrompt") then
        task.wait(0.2)
        refresh(instance)
        instance.Triggered:Connect(function()
            for _ = 1, 8 do
                task.wait(0.1)
                if not instance.Parent then break end
                refresh(instance)
            end
        end)
    end
end)

CollectionService:GetInstanceRemovedSignal(PROMPT_TAG):Connect(function(instance)
    clear(instance)
end)

print("[DD Auction V6 Fixed] Pre-buy detection active.")
