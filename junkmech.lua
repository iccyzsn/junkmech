-- language: Lua, target: Roblox / Junk Mechanics
-- purpose: toggleable GUI that shows car name + cash value inside each garage

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")

if pg:FindFirstChild("GarageContentsGui") then
    pg.GarageContentsGui:Destroy()
end

-- 1. GUI FRAME
local gui = Instance.new("ScreenGui")
gui.Name = "GarageContentsGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = pg

local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.new(0, 140, 0, 30)
toggleBtn.Position = UDim2.new(0, 10, 0, 10)
toggleBtn.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
toggleBtn.Text = "Garage: OFF"
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextSize = 14
toggleBtn.Parent = gui

Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 6)
local btnStroke = Instance.new("UIStroke", toggleBtn)
btnStroke.Color = Color3.fromRGB(255, 0, 0)
btnStroke.Thickness = 2

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 360, 0, 420)
frame.Position = UDim2.new(0.5, -180, 0.5, -210)
frame.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
frame.BackgroundTransparency = 0.05
frame.BorderSizePixel = 0
frame.Visible = false
frame.Parent = gui

Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
local frameStroke = Instance.new("UIStroke", frame)
frameStroke.Color = Color3.fromRGB(0, 255, 120)
frameStroke.Thickness = 2

local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, 32)
titleBar.BackgroundColor3 = Color3.fromRGB(32, 32, 32)
titleBar.BorderSizePixel = 0
titleBar.Parent = frame
Instance.new("UICorner", titleBar).CornerRadius = UDim.new(0, 8)

local titleText = Instance.new("TextLabel")
titleText.Size = UDim2.new(1, -12, 1, 0)
titleText.Position = UDim2.new(0, 12, 0, 0)
titleText.BackgroundTransparency = 1
titleText.Text = "Garage Contents — Car & Cash"
titleText.TextColor3 = Color3.fromRGB(0, 255, 120)
titleText.Font = Enum.Font.GothamBold
titleText.TextSize = 15
titleText.TextXAlignment = Enum.TextXAlignment.Left
titleText.Parent = titleBar

-- drag
local dragging, dragStart, startPos
titleBar.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        dragging, dragStart, startPos = true, i.Position, frame.Position
        i.Changed:Connect(function()
            if i.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
UserInputService.InputChanged:Connect(function(i)
    if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
        local d = i.Position - dragStart
        frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)

local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.new(1, -20, 1, -50)
scroll.Position = UDim2.new(0, 10, 0, 40)
scroll.BackgroundTransparency = 1
scroll.ScrollBarThickness = 6
scroll.ScrollBarImageColor3 = Color3.fromRGB(0, 255, 120)
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.Parent = frame

local layout = Instance.new("UIListLayout", scroll)
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder

local function clearList()
    for _, v in ipairs(scroll:GetChildren()) do
        if v:IsA("Frame") then v:Destroy() end
    end
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
end

local function addCard(garageName, carName, cashValue, source)
    local card = Instance.new("Frame")
    card.Size = UDim2.new(1, -6, 0, 56)
    card.BackgroundColor3 = Color3.fromRGB(28, 28, 28)
    card.BorderSizePixel = 0
    card.Parent = scroll
    Instance.new("UICorner", card).CornerRadius = UDim.new(0, 6)

    local stripe = Instance.new("Frame")
    stripe.Size = UDim2.new(0, 4, 1, 0)
    stripe.BackgroundColor3 = source == "remote" and Color3.fromRGB(0, 255, 120) or Color3.fromRGB(100, 200, 255)
    stripe.BorderSizePixel = 0
    stripe.Parent = card
    Instance.new("UICorner", stripe).CornerRadius = UDim.new(0, 6)

    local gLabel = Instance.new("TextLabel")
    gLabel.Size = UDim2.new(1, -16, 0, 18)
    gLabel.Position = UDim2.new(0, 12, 0, 4)
    gLabel.BackgroundTransparency = 1
    gLabel.Text = garageName
    gLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
    gLabel.Font = Enum.Font.Gotham
    gLabel.TextSize = 12
    gLabel.TextXAlignment = Enum.TextXAlignment.Left
    gLabel.Parent = card

    local cLabel = Instance.new("TextLabel")
    cLabel.Size = UDim2.new(0.65, 0, 0, 22)
    cLabel.Position = UDim2.new(0, 12, 0, 24)
    cLabel.BackgroundTransparency = 1
    cLabel.Text = carName
    cLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
    cLabel.Font = Enum.Font.GothamBold
    cLabel.TextSize = 15
    cLabel.TextXAlignment = Enum.TextXAlignment.Left
    cLabel.TextTruncate = Enum.TextTruncate.AtEnd
    cLabel.Parent = card

    local mLabel = Instance.new("TextLabel")
    mLabel.Size = UDim2.new(0.35, -12, 0, 22)
    mLabel.Position = UDim2.new(0.65, 0, 0, 24)
    mLabel.BackgroundTransparency = 1
    mLabel.Text = "$" .. tostring(cashValue)
    mLabel.TextColor3 = Color3.fromRGB(0, 255, 120)
    mLabel.Font = Enum.Font.GothamBold
    mLabel.TextSize = 15
    mLabel.TextXAlignment = Enum.TextXAlignment.Right
    mLabel.Parent = card

    scroll.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 10)
end

-- 2. REMOTE INTERCEPTOR
-- The GaragePC prompt fires Net.ProximityPromptTriggered. Server replies with a table.
-- We hook every remote whose name smells like garage/auction/loot and parse tables.

local isOn = false
local parsedEntries = {}

local function parseTable(tbl, garageName, source)
    -- Recursively walk table looking for { name = "...", value = N } patterns
    local foundCar, foundCash
    for k, v in pairs(tbl) do
        if type(v) == "string" then
            local kl = tostring(k):lower()
            if kl:find("car") or kl:find("name") or kl:find("model") or kl:find("vehicle") then
                foundCar = v
            end
        elseif type(v) == "number" then
            local kl = tostring(k):lower()
            if kl:find("value") or kl:find("price") or kl:find("cash") or kl:find("money") or kl:find("worth") or kl:find("bid") then
                foundCash = v
            end
        elseif type(v) == "table" then
            parseTable(v, garageName, source)
        end
    end
    if foundCar then
        local key = garageName .. "|" .. foundCar
        if not parsedEntries[key] then
            parsedEntries[key] = true
            addCard(garageName, foundCar, foundCash or "?", source)
        end
    end
end

local function hookRemote(obj)
    if obj:IsA("RemoteEvent") then
        obj.OnClientEvent:Connect(function(...)
            if not isOn then return end
            local args = {...}
            for _, v in ipairs(args) do
                if type(v) == "table" then
                    parseTable(v, obj.Name, "remote")
                end
            end
        end)
    end
end

for _, obj in ipairs(ReplicatedStorage:GetDescendants()) do
    local name = obj.Name:lower()
    if (name:find("garage") or name:find("auction") or name:find("loot") or name:find("bid") or name:find("item")) and (obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction")) then
        hookRemote(obj)
    end
end

-- 3. WORKSPACE FALLBACK — attribute scan
-- If the server stores car model + price as attributes on the garage model, read them directly.

local function scanWorkspace()
    for _, v in ipairs(Workspace:GetDescendants()) do
        if not (v:IsA("Model") or v:IsA("BasePart")) then continue end
        local p = v.Parent
        local inGarage = false
        while p and p ~= Workspace do
            local pn = p.Name:lower()
            if pn:find("garage") or pn:find("unit") or pn:find("storage") or pn:find("locker") then
                inGarage = true
                break
            end
            p = p.Parent
        end
        if not inGarage then continue end

        local carAttr = v:GetAttribute("CarName") or v:GetAttribute("VehicleName") or v:GetAttribute("Car") or v:GetAttribute("Model")
        local cashAttr = v:GetAttribute("Value") or v:GetAttribute("Price") or v:GetAttribute("Cash") or v:GetAttribute("Worth") or v:GetAttribute("Money")
        if carAttr then
            local key = v:GetFullName() .. "|" .. tostring(carAttr)
            if not parsedEntries[key] then
                parsedEntries[key] = true
                addCard(v:GetFullName(), tostring(carAttr), cashAttr or "?", "attribute")
            end
        end
    end
end

-- 4. PROMPT TAP — fires when you walk up to a garage
-- This triggers the server to send the payload, so the remote hook gets data.

local CollectionService = game:GetService("CollectionService")
local function hookPromptTag(tag)
    for _, prompt in ipairs(CollectionService:GetTagged(tag)) do
        if prompt:IsA("ProximityPrompt") and not prompt:GetAttribute("DDHooked") then
            prompt:SetAttribute("DDHooked", true)
            prompt.Triggered:Connect(function()
                if isOn then
                    task.wait(0.3)
                    scanWorkspace()
                end
            end)
        end
    end
end
hookPromptTag("GaragePC")
CollectionService:GetInstanceAddedSignal("GaragePC"):Connect(function(p)
    if p:IsA("ProximityPrompt") and not p:GetAttribute("DDHooked") then
        p:SetAttribute("DDHooked", true)
        p.Triggered:Connect(function()
            if isOn then
                task.wait(0.3)
                scanWorkspace()
            end
        end)
    end
end)

-- 5. TOGGLE
toggleBtn.MouseButton1Click:Connect(function()
    isOn = not isOn
    frame.Visible = isOn
    toggleBtn.Text = isOn and "Garage: ON" or "Garage: OFF"
    btnStroke.Color = isOn and Color3.fromRGB(0, 255, 120) or Color3.fromRGB(255, 0, 0)
    if isOn then
        scanWorkspace()
    else
        clearList()
        parsedEntries = {}
    end
end)

-- 6. REFRESH LOOP
task.spawn(function()
    while task.wait(4) do
        if isOn then scanWorkspace() end
    end
end)
