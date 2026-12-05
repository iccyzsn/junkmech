-- language: Lua, target: Roblox / Junk Mechanics
-- purpose: toggleable GUI that shows what's inside the garages

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")

-- Cleanup old instances
if pg:FindFirstChild("GarageScannerGui") then
    pg.GarageScannerGui:Destroy()
end

-- 1. GUI Setup
local gui = Instance.new("ScreenGui")
gui.Name = "GarageScannerGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = pg

-- Toggle Button
local toggleBtn = Instance.new("TextButton")
toggleBtn.Name = "ToggleBtn"
toggleBtn.Size = UDim2.new(0, 100, 0, 30)
toggleBtn.Position = UDim2.new(0, 10, 0, 10)
toggleBtn.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
toggleBtn.Text = "Garage: OFF"
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextSize = 14
toggleBtn.Parent = gui

local btnCorner = Instance.new("UICorner")
btnCorner.CornerRadius = UDim.new(0, 6)
btnCorner.Parent = toggleBtn

local btnStroke = Instance.new("UIStroke")
btnStroke.Color = Color3.fromRGB(255, 0, 0)
btnStroke.Thickness = 2
btnStroke.Parent = toggleBtn

-- Main Frame
local frame = Instance.new("Frame")
frame.Name = "MainFrame"
frame.Size = UDim2.new(0, 300, 0, 400)
frame.Position = UDim2.new(0.5, -150, 0.5, -200)
frame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
frame.BackgroundTransparency = 0.1
frame.BorderSizePixel = 0
frame.Visible = false
frame.Parent = gui

local frameCorner = Instance.new("UICorner")
frameCorner.CornerRadius = UDim.new(0, 8)
frameCorner.Parent = frame

local frameStroke = Instance.new("UIStroke")
frameStroke.Color = Color3.fromRGB(0, 255, 120)
frameStroke.Thickness = 2
frameStroke.Parent = frame

-- Title Bar (Draggable)
local titleBar = Instance.new("Frame")
titleBar.Name = "TitleBar"
titleBar.Size = UDim2.new(1, 0, 0, 30)
titleBar.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
titleBar.BorderSizePixel = 0
titleBar.Parent = frame

local titleCorner = Instance.new("UICorner")
titleCorner.CornerRadius = UDim.new(0, 8)
titleCorner.Parent = titleBar

local titleText = Instance.new("TextLabel")
titleText.Size = UDim2.new(1, -10, 1, 0)
titleText.Position = UDim2.new(0, 10, 0, 0)
titleText.BackgroundTransparency = 1
titleText.Text = "Garage Contents"
titleText.TextColor3 = Color3.fromRGB(0, 255, 120)
titleText.Font = Enum.Font.GothamBold
titleText.TextSize = 16
titleText.TextXAlignment = Enum.TextXAlignment.Left
titleText.Parent = titleBar

-- Draggable logic
local dragging, dragStart, startPos
titleBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = frame.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

-- Scrolling List
local scrollFrame = Instance.new("ScrollingFrame")
scrollFrame.Name = "ScrollFrame"
scrollFrame.Size = UDim2.new(1, -20, 1, -50)
scrollFrame.Position = UDim2.new(0, 10, 0, 40)
scrollFrame.BackgroundTransparency = 1
scrollFrame.ScrollBarThickness = 6
scrollFrame.ScrollBarImageColor3 = Color3.fromRGB(0, 255, 120)
scrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
scrollFrame.Parent = frame

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 4)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = scrollFrame

local function addItem(text, color)
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, 0, 0, 24)
    label.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
    label.BackgroundTransparency = 0.5
    label.Text = text
    label.TextColor3 = color or Color3.fromRGB(255, 255, 255)
    label.Font = Enum.Font.Gotham
    label.TextSize = 14
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = scrollFrame
    
    local padding = Instance.new("UIPadding")
    padding.PaddingLeft = UDim.new(0, 8)
    padding.Parent = label
    
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 4)
    corner.Parent = label
    
    scrollFrame.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y + 10)
    return label
end

local function clearList()
    for _, v in ipairs(scrollFrame:GetChildren()) do
        if v:IsA("TextLabel") then
            v:Destroy()
        end
    end
    scrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
end

-- 2. Data Scraping Logic
local isOn = false
local foundItems = {}

local function scanWorkspace()
    clearList()
    foundItems = {}
    
    local count = 0
    for _, v in ipairs(Workspace:GetDescendants()) do
        if v:IsA("Model") or v:IsA("BasePart") then
            -- Check if it's inside a garage/storage unit
            local p = v.Parent
            local inGarage = false
            while p and p ~= Workspace do
                local name = p.Name:lower()
                if name:find("garage") or name:find("unit") or name:find("storage") or name:find("locker") then
                    inGarage = true
                    break
                end
                p = p.Parent
            end
            
            if inGarage then
                local itemName = v.Name
                -- Skip generic building parts
                if itemName ~= "Baseplate" and itemName ~= "Part" and itemName ~= "Wedge" and itemName ~= "Cylinder" then
                    if not foundItems[itemName] then
                        foundItems[itemName] = true
                        addItem(itemName, Color3.fromRGB(0, 255, 120))
                        count = count + 1
                    end
                end
            end
        end
    end
    
    if count == 0 then
        addItem("No physical items found in workspace.", Color3.fromRGB(255, 100, 100))
    end
end

-- 3. Remote Interceptor (for hidden data)
local remoteData = {}

local function hookRemotes()
    for _, obj in ipairs(ReplicatedStorage:GetDescendants()) do
        if obj:IsA("RemoteEvent") then
            local name = obj.Name:lower()
            if name:find("garage") or name:find("auction") or name:find("loot") or name:find("item") then
                obj.OnClientEvent:Connect(function(...)
                    if not isOn then return end
                    local args = {...}
                    for _, v in ipairs(args) do
                        if type(v) == "table" then
                            for k, val in pairs(v) do
                                local text = tostring(k) .. " = " .. tostring(val)
                                if not remoteData[text] then
                                    remoteData[text] = true
                                    addItem(text, Color3.fromRGB(100, 200, 255))
                                end
                            end
                        else
                            local text = tostring(v)
                            if not remoteData[text] then
                                remoteData[text] = true
                                addItem(text, Color3.fromRGB(255, 200, 100))
                            end
                        end
                    end
                end)
            end
        end
    end
end
hookRemotes()

-- 4. Toggle Logic
toggleBtn.MouseButton1Click:Connect(function()
    isOn = not isOn
    frame.Visible = isOn
    toggleBtn.Text = isOn and "Garage: ON" or "Garage: OFF"
    btnStroke.Color = isOn and Color3.fromRGB(0, 255, 120) or Color3.fromRGB(255, 0, 0)
    
    if isOn then
        scanWorkspace()
    else
        clearList()
        remoteData = {}
    end
end)

-- 5. Auto-Refresh
task.spawn(function()
    while task.wait(3) do
        if isOn then
            scanWorkspace()
        end
    end
end)
