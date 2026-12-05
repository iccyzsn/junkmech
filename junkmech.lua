
-- language: Luau
-- Auction Reveal V6
-- Roblox client-side overlay for replicated auction preview data.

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
    if type(name) ~= "string" then
        return nil
    end

    local low = string.lower(name)

    if byKey[low] then
        return byKey[low]
    end

    for key, vehicleData in pairs(byKey) do
        if #key >= 4 and string.find(low, key, 1, true) then
            return vehicleData
        end
    end

    return nil
end

--============================================================
-- POSITION HELPERS
--============================================================

local function getPromptPosition(prompt)
    if not prompt or not prompt.Parent then
        return nil
    end

    local parent = prompt.Parent

    if parent:IsA("Attachment") then
        return parent.WorldPosition
    elseif parent:IsA("BasePart") then
        return parent.Position
    elseif parent:IsA("Model") then
        return parent:GetPivot().Position
    end

    local part = parent:FindFirstChildWhichIsA("BasePart", true)

    if part then
        return part.Position
    end

    return nil
end

local function getPromptAnchor(prompt)
    if not prompt or not prompt.Parent then
        return nil
    end

    local parent = prompt.Parent

    if parent:IsA("Attachment") or parent:IsA("BasePart") then
        return parent
    end

    if parent:IsA("Model") then
        return parent.PrimaryPart
            or parent:FindFirstChildWhichIsA("BasePart", true)
    end

    return parent:FindFirstChildWhichIsA("BasePart", true)
end

--============================================================
-- VEHICLE WEAR
--============================================================

local function getAverageWear(model)
    local partsString = model:GetAttribute("Parts")

    if type(partsString) ~= "string" then
        return 0
    end

    local success, decoded = pcall(function()
        return HttpService:JSONDecode(partsString)
    end)

    if not success or type(decoded) ~= "table" then
        return 0
    end

    local total = 0
    local count = 0

    for _, part in pairs(decoded) do
        if type(part) == "table" then
            local wear = tonumber(part.wear)

            if wear then
                total += wear
                count += 1
            end
        end
    end

    if count == 0 then
        return 0
    end

    return total / count
end

--============================================================
-- READ CONTENTS
--============================================================

local function readContents(prompt)
    local promptPosition = getPromptPosition(prompt)

    if not promptPosition then
        return nil
    end

    -- 1. Look for a replicated garage display vehicle.
    local vehicleViews = Workspace:FindFirstChild("VehicleViews")

    if vehicleViews then
        local bestModel = nil
        local bestDistance = nil

        for _, model in ipairs(vehicleViews:GetChildren()) do
            if model:IsA("Model")
                and model:GetAttribute("IsGarageDisplayVehicle") == true then

                local spawnCFrame = model:GetAttribute("JunkSpawnCFrame")
                local vehiclePosition

                if typeof(spawnCFrame) == "CFrame" then
                    vehiclePosition = spawnCFrame.Position
                else
                    local success, pivot = pcall(function()
                        return model:GetPivot()
                    end)

                    if success then
                        vehiclePosition = pivot.Position
                    end
                end

                if vehiclePosition then
                    local distance = (vehiclePosition - promptPosition).Magnitude

                    if distance < 30
                        and (not bestDistance or distance < bestDistance) then

                        bestDistance = distance
                        bestModel = model
                    end
                end
            end
        end

        if bestModel then
            local vehicleName =
                bestModel:GetAttribute("VehicleName")
                or bestModel.Name

            local vehicleData = matchVehicle(vehicleName)

            if vehicleData then
                local tier = tonumber(bestModel:GetAttribute("JunkTier"))
                    or tonumber(vehicleData.Tier)
                    or 1

                local price = tonumber(bestModel:GetAttribute("JunkPrice"))
                    or tonumber(vehicleData.Price)
                    or 0

                local grade = tonumber(bestModel:GetAttribute("Grade")) or 1

                return {
                    kind = "Vehicle",
                    display = vehicleData.DisplayName or vehicleName,
                    tier = tier,
                    price = price,
                    grade = grade,
                    wear = getAverageWear(bestModel),
                }
            end
        end
    end

    -- 2. Check prompt ancestors for replicated Money or XP models.
    local current = prompt.Parent

    while current and current ~= Workspace do
        if current:IsA("Model") or current:IsA("Folder") then
            local models = current:FindFirstChild(MODELS_FOLDER, true)

            if models then
                for _, child in ipairs(models:GetDescendants()) do
                    if child.Name == "Money" then
                        return {
                            kind = "Money",
                            display = "Cash",
                        }
                    elseif child.Name == "XP" then
                        return {
                            kind = "XP",
                            display = "XP",
                        }
                    end
                end
            end

            for _, descendant in ipairs(current:GetDescendants()) do
                if REWARD_ATT_NAMES[descendant.Name] then
                    for _, child in ipairs(descendant:GetDescendants()) do
                        if child.Name == "Money" then
                            return {
                                kind = "Money",
                                display = "Cash",
                            }
                        elseif child.Name == "XP" then
                            return {
                                kind = "XP",
                                display = "XP",
                            }
                        end
                    end
                end
            end
        end

        current = current.Parent
    end

    return nil
end

--============================================================
-- UI HELPERS
--============================================================

local function tierColor(tier)
    tier = tonumber(tier) or 1

    if tier >= 4 then
        return Color3.fromRGB(255, 75, 75)
    elseif tier == 3 then
        return Color3.fromRGB(255, 160, 50)
    elseif tier == 2 then
        return Color3.fromRGB(100, 220, 100)
    end

    return Color3.fromRGB(160, 160, 170)
end

local function gradeLabel(grade)
    grade = tonumber(grade) or 0

    if grade == 3 then
        return "MINT"
    elseif grade == 2 then
        return "USED"
    elseif grade == 1 then
        return "JUNK"
    end

    return "UNKNOWN"
end

local function wearColor(wear)
    if wear < 0.3 then
        return Color3.fromRGB(100, 255, 100)
    elseif wear < 0.7 then
        return Color3.fromRGB(255, 255, 100)
    end

    return Color3.fromRGB(255, 100, 100)
end

--============================================================
-- RENDER OVERLAY
--============================================================

local function render(prompt, reward)
    local anchor = getPromptAnchor(prompt)

    if not anchor then
        return nil
    end

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "DD_AuctionV6"
    billboard.Size = UDim2.fromOffset(220, 100)
    billboard.StudsOffset = Vector3.new(0, 6, 0)
    billboard.AlwaysOnTop = true
    billboard.MaxDistance = 300
    billboard.Adornee = anchor

    -- Shadow
    local shadow = Instance.new("ImageLabel")
    shadow.Name = "Shadow"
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
    main.Name = "Main"
    main.Size = UDim2.fromScale(1, 1)
    main.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
    main.BackgroundTransparency = 0.05
    main.BorderSizePixel = 0
    main.ZIndex = 2
    main.Parent = billboard

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = main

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

    local accentCorner = Instance.new("UICorner")
    accentCorner.CornerRadius = UDim.new(0, 8)
    accentCorner.Parent = accent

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

            local badgeCorner = Instance.new("UICorner")
            badgeCorner.CornerRadius = UDim.new(0, 4)
            badgeCorner.Parent = badge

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

        local bgCorner = Instance.new("UICorner")
        bgCorner.CornerRadius = UDim.new(1, 0)
        bgCorner.Parent = background

        local fill = Instance.new("Frame")
        fill.Size = UDim2.new(math.clamp(wear, 0, 1), 0, 1, 0)
        fill.BackgroundColor3 = wearColor(wear)
        fill.BorderSizePixel = 0
        fill.ZIndex = 6
        fill.Parent = background

        local fillCorner = Instance.new("UICorner")
        fillCorner.CornerRadius = UDim.new(1, 0)
        fillCorner.Parent = fill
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
            addRow("CASH REWARD", 20, Color3.fromRGB(100, 255, 100), true)
            addRow("Money pile inside garage", 11, Color3.fromRGB(180, 180, 190))

        elseif reward.kind == "XP" then
            addRow("AUCTION PREVIEW", 10, Color3.fromRGB(150, 150, 160))
            addRow("EXPERIENCE", 20, Color3.fromRGB(100, 180, 255), true)
        end
    else
        addRow("AUCTION PREVIEW", 10, Color3.fromRGB(150, 150, 160))
        addRow("NOT LOADED", 14, Color3.fromRGB(200, 200, 100), true)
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

    if refreshing[prompt] then
        return
    end

    refreshing[prompt] = true

    local success, err = pcall(function()
        local reward = readContents(prompt)

        local newType = "none"

        if reward then
            newType = tostring(reward.kind)
                .. tostring(reward.display or "")
                .. tostring(reward.tier or "")
                .. tostring(reward.price or "")
        end

        local current = overlays[prompt]

        if current and current.Parent
            and current:GetAttribute("RewardType") == newType then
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

-- Refresh shortly after prompt activation.
for _, prompt in ipairs(CollectionService:GetTagged(PROMPT_TAG)) do
    if prompt:IsA("ProximityPrompt") then
        prompt.Triggered:Connect(function()
            for _ = 1, 8 do
                task.wait(0.1)
                if not prompt.Parent then
                    break
                end
                refresh(prompt)
            end
        end)
    end
end

-- Handle prompts added after the script starts.
CollectionService:GetInstanceAddedSignal(PROMPT_TAG):Connect(function(instance)
    if instance:IsA("ProximityPrompt") then
        task.wait(0.2)
        refresh(instance)

        instance.Triggered:Connect(function()
            for _ = 1, 8 do
                task.wait(0.1)
                if not instance.Parent then
                    break
                end
                refresh(instance)
            end
        end)
    end
end)

CollectionService:GetInstanceRemovedSignal(PROMPT_TAG):Connect(function(instance)
    clear(instance)
end)

print("[DD Auction V6] Loaded.")
