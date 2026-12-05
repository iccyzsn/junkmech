
-- Auction Reveal V4
-- Client-side display of replicated garage reward data.
-- Does not predict or expose server-only rewards.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Auctions = Data:WaitForChild("Auctions")

local Config = require(Auctions:WaitForChild("Config"))
local VehiclesData = require(Data:WaitForChild("Vehicles"):WaitForChild("Data"))

local PROMPT_TAG = Config.World.PromptTag
local GARAGE_NAME = Config.World.GarageName
local MODELS_FOLDER = Config.Display.ModelsFolderName

local GUI_NAME = "DD_AuctionReveal_V4"
local MAX_DISTANCE = 500
local REFRESH_INTERVAL = 1.5

local byKey = {}
local byDisplay = {}

for key, vehicle in pairs(VehiclesData) do
    local record = {
        key = tostring(key),
        display = vehicle.DisplayName or tostring(key),
        tier = tonumber(vehicle.Tier) or 0,
        price = tonumber(vehicle.Price) or 0,
    }

    byKey[string.lower(record.key)] = record
    byDisplay[string.lower(record.display)] = record
end

local function matchVehicle(name)
    if type(name) ~= "string" then
        return nil
    end

    local low = string.lower(name)

    if byKey[low] then
        return byKey[low]
    end

    if byDisplay[low] then
        return byDisplay[low]
    end

    for key, record in pairs(byKey) do
        if #key >= 4 and string.find(low, key, 1, true) then
            return record
        end
    end

    return nil
end

local function getGarage(prompt)
    if not prompt or not prompt:IsA("ProximityPrompt") then
        return nil
    end

    local current = prompt.Parent

    while current and current ~= Workspace do
        if current:IsA("Model") and current.Name == GARAGE_NAME then
            return current
        end

        current = current.Parent
    end

    return nil
end

local function getAnchor(garage)
    if not garage then
        return nil
    end

    return garage.PrimaryPart
        or garage:FindFirstChildWhichIsA("BasePart", true)
end

local function readGarageContents(garage)
    local models = garage:FindFirstChild(MODELS_FOLDER, true)

    if not models then
        return nil
    end

    local found

    for _, item in ipairs(models:GetDescendants()) do
        if item.Name == "Money" then
            found = {
                kind = "Money",
                display = "Money",
                source = "Garage models",
            }
            break

        elseif item.Name == "XP" then
            found = {
                kind = "XP",
                display = "XP",
                source = "Garage models",
            }
            break

        elseif item:IsA("Model") then
            local vehicle = matchVehicle(
                item:GetAttribute("VehicleName") or item.Name
            )

            if vehicle then
                found = {
                    kind = "Vehicle",
                    display = vehicle.display,
                    tier = tonumber(item:GetAttribute("JunkTier"))
                        or vehicle.tier,
                    price = tonumber(item:GetAttribute("JunkPrice"))
                        or vehicle.price,
                    grade = tonumber(item:GetAttribute("Grade")) or 0,
                    source = "Garage models",
                }
                break
            end
        end
    end

    return found
end

local function tierColor(tier)
    tier = tonumber(tier) or 0

    if tier >= 4 then
        return Color3.fromRGB(255, 90, 90)
    elseif tier == 3 then
        return Color3.fromRGB(255, 180, 60)
    elseif tier == 2 then
        return Color3.fromRGB(190, 220, 190)
    end

    return Color3.fromRGB(150, 150, 160)
end

local function makeOverlay(garage, reward)
    local anchor = getAnchor(garage)

    if not anchor then
        return nil
    end

    local billboard = Instance.new("BillboardGui")
    billboard.Name = GUI_NAME
    billboard.Size = UDim2.fromOffset(260, 76)
    billboard.StudsOffset = Vector3.new(0, 10, 0)
    billboard.AlwaysOnTop = true
    billboard.MaxDistance = MAX_DISTANCE
    billboard.Adornee = anchor

    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromScale(1, 1)
    frame.BackgroundColor3 = Color3.fromRGB(10, 10, 16)
    frame.BackgroundTransparency = 0.12
    frame.BorderSizePixel = 0
    frame.Parent = billboard

    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

    local stroke = Instance.new("UIStroke")
    stroke.Color = reward and tierColor(reward.tier) or Color3.fromRGB(90, 90, 100)
    stroke.Thickness = 2
    stroke.Parent = frame

    local padding = Instance.new("UIPadding")
    padding.PaddingTop = UDim.new(0, 6)
    padding.PaddingBottom = UDim.new(0, 6)
    padding.PaddingLeft = UDim.new(0, 8)
    padding.PaddingRight = UDim.new(0, 8)
    padding.Parent = frame

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 2)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = frame

    local function addRow(text, size, color, bold, order)
        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1, 0, 0, size)
        label.BackgroundTransparency = 1
        label.Font = bold and Enum.Font.GothamBold or Enum.Font.Code
        label.TextSize = size
        label.TextColor3 = color
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextTruncate = Enum.TextTruncate.AtEnd
        label.Text = tostring(text)
        label.LayoutOrder = order
        label.Parent = frame
    end

    if not reward then
        addRow("AUCTION PREVIEW", 13,
            Color3.fromRGB(200, 200, 100), true, 1)

        addRow("No reward data replicated",
            10, Color3.fromRGB(150, 150, 160), false, 2)

    elseif reward.kind == "Vehicle" then
        addRow("INSIDE: " .. reward.display, 16,
            tierColor(reward.tier), true, 1)

        addRow(
            ("$%d  |  Grade %d  |  Tier %d"):format(
                math.floor(reward.price),
                reward.grade,
                reward.tier
            ),
            10,
            Color3.fromRGB(190, 190, 200),
            false,
            2
        )

        addRow("Source: " .. reward.source, 9,
            Color3.fromRGB(110, 110, 120), false, 3)

    elseif reward.kind == "Money" then
        addRow("INSIDE: MONEY", 16,
            Color3.fromRGB(120, 230, 120), true, 1)

        addRow("Source: " .. reward.source, 9,
            Color3.fromRGB(110, 110, 120), false, 2)

    elseif reward.kind == "XP" then
        addRow("INSIDE: XP", 16,
            Color3.fromRGB(140, 180, 255), true, 1)

        addRow("Source: " .. reward.source, 9,
            Color3.fromRGB(110, 110, 120), false, 2)
    end

    billboard.Parent = anchor
    return billboard
end

local overlays = {}
local lastResults = {}

local function clearOverlay(garage)
    local gui = overlays[garage]

    if gui then
        gui:Destroy()
    end

    overlays[garage] = nil
    lastResults[garage] = nil
end

local function refresh(garage)
    if not garage or not garage.Parent then
        clearOverlay(garage)
        return
    end

    local reward = readGarageContents(garage)

    local signature = reward and table.concat({
        reward.kind or "",
        reward.display or "",
        tostring(reward.tier or ""),
        tostring(reward.price or ""),
        tostring(reward.grade or ""),
        reward.source or "",
    }, "|") or "unknown"

    if lastResults[garage] == signature
        and overlays[garage]
        and overlays[garage].Parent then
        return
    end

    clearOverlay(garage)

    local gui = makeOverlay(garage, reward)

    overlays[garage] = gui
    lastResults[garage] = signature
end

local function scan()
    local seen = {}

    for _, prompt in ipairs(CollectionService:GetTagged(PROMPT_TAG)) do
        local garage = getGarage(prompt)

        if garage then
            seen[garage] = true
            refresh(garage)
        end
    end

    for garage in pairs(overlays) do
        if not seen[garage] or not garage.Parent then
            clearOverlay(garage)
        end
    end
end

task.wait(2)
scan()

task.spawn(function()
    while task.wait(REFRESH_INTERVAL) do
        pcall(scan)
    end
end)

CollectionService:GetInstanceAddedSignal(PROMPT_TAG):Connect(function()
    task.wait(0.25)
    pcall(scan)
end)

CollectionService:GetInstanceRemovedSignal(PROMPT_TAG):Connect(function()
    pcall(scan)
end)

print("[DD Auction Reveal V4] Loaded.")
