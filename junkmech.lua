-- Language: Lua (Roblox)
-- File: junk_mechanics_automator.lua
-- Runtime: Roblox Client (Delta Executor / Script-Ware / Fluxus compatible)
-- Purpose: Automated gameplay loop for Junk Mechanics (Buy -> Repair -> Paint -> Sell) with integrated utility GUI.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- // Configuration & State
local Config = {
    AutoFarmEnabled = false,
    TeleportEnabled = true,
    CurrentState = "IDLE", -- IDLE, BUYING, REPAIRING, PAINTING, SELLING
    TargetJunkyardGrade = 1,
    DelayMin = 0.5,
    DelayMax = 1.5
}

local StateMachine = {
    BUYING = "BUYING",
    REPAIRING = "REPAIRING",
    PAINTING = "PAINTING",
    SELLING = "SELLING"
}

-- // Utility Functions
local function waitRandom(min, max)
    task.wait(min + math.random() * (max - min))
end

local function requireSafe(path)
    local success, result = pcall(function()
        return require(path)
    end)
    return success and result or nil
end

local function getOwnedVehicle()
    -- Based on dump: ReplicatedStorage.Shared.Util.VehicleModel / Workspace.Vehicles
    local vehiclesFolder = Workspace:FindFirstChild("Vehicles")
    if not vehiclesFolder then return nil end
    
    for _, vehicle in ipairs(vehiclesFolder:GetChildren()) do
        if vehicle:IsA("Model") then
            local ownerId = vehicle:GetAttribute("OwnerUserId")
            if ownerId == LocalPlayer.UserId and vehicle:GetAttribute("IsGarageDisplayVehicle") ~= true then
                return vehicle
            end
        end
    end
    return nil
end

local function teleportTo(position)
    if not Config.TeleportEnabled then return end
    local char = LocalPlayer.Character
    if char and char:FindFirstChild("HumanoidRootPart") then
        char.HumanoidRootPart.CFrame = CFrame.new(position + Vector3.new(0, 3, 0))
        waitRandom(0.2, 0.5)
    end
end

-- // Core Automation Actions

local function buyJunkCar()
    Config.CurrentState = StateMachine.BUYING
    print("[NIX] State: BUYING")
    
    -- Attempt to use Client Controller if accessible, otherwise fallback to UI/Remote simulation
    local marketplaceCtrl = requireSafe(ReplicatedStorage.Client.Controllers.Gameplay.UIController.Frames.Marketplace)
    
    if marketplaceCtrl and marketplaceCtrl.BuyJunkCar then
        pcall(function() marketplaceCtrl.BuyJunkCar(Config.TargetJunkyardGrade) end)
    else
        -- Fallback: Find Junkyard prompt in workspace
        local junkyardPrompt = Workspace:FindFirstChild("JunkyardPrompt", true) or Workspace:FindFirstChild("BuyPrompt", true)
        if junkyardPrompt and junkyardPrompt:IsA("ProximityPrompt") then
            fireproximityprompt(junkyardPrompt)
        else
            -- Fallback 2: Simulate Cmdr command if available (dump shows CmdrClient exists)
            triggerCmdr("buyJunkCar " .. Config.TargetJunkyardGrade)
        end
    end
    
    -- Wait for vehicle to spawn
    local timeout = 15
    while timeout > 0 and not getOwnedVehicle() do
        task.wait(1)
        timeout -= 1
    end
    
    if getOwnedVehicle() then
        Config.CurrentState = StateMachine.REPAIRING
    else
        warn("[NIX] Failed to acquire vehicle. Retrying...")
        task.wait(2)
    end
end

local function repairVehicle()
    Config.CurrentState = StateMachine.REPAIRING
    print("[NIX] State: REPAIRING")
    
    local vehicle = getOwnedVehicle()
    if not vehicle then 
        Config.CurrentState = StateMachine.BUYING
        return 
    end

    -- Teleport to Repair Shop (based on dump: "Repair Shop" POI)
    teleportTo(Vector3.new(0, 0, 0)) -- Replace with actual Repair Shop coordinates from your game
    
    -- Equip Wrench Tool (Dump: ReplicatedStorage.Client.Controllers.Gameplay.Wrench)
    local wrenchTool = LocalPlayer.Backpack:FindFirstChild("Wrench") or LocalPlayer.Character:FindFirstChild("Wrench")
    if not wrenchTool then
        -- Attempt to equip via controller
        local wrenchCtrl = requireSafe(ReplicatedStorage.Client.Controllers.Gameplay.Wrench)
        if wrenchCtrl and wrenchCtrl.Equip then
            pcall(function() wrenchCtrl.Equip() end)
        end
    else
        LocalPlayer.Character.Humanoid:EquipTool(wrenchTool)
    end
    
    waitRandom(1, 2)
    
    -- Find damaged parts (Dump attributes: "Wear", "CarPartType")
    local repairedCount = 0
    for _, part in ipairs(vehicle:GetDescendants()) do
        if part:GetAttribute("Wear") and part:GetAttribute("Wear") > 0 then
            -- Simulate repair interaction
            local prompt = part:FindFirstChildWhichIsA("ProximityPrompt", true)
            if prompt then
                fireproximityprompt(prompt)
                repairedCount += 1
                waitRandom(Config.DelayMin, Config.DelayMax)
            else
                -- Fallback: Fire repair remote if known, or click detector
                local clickDet = part:FindFirstChildWhichIsA("ClickDetector", true)
                if clickDet then fireclickdetector(clickDet) end
            end
        end
    end
    
    print("[NIX] Repaired " .. repairedCount .. " components.")
    Config.CurrentState = StateMachine.PAINTING
end

local function paintVehicle()
    Config.CurrentState = StateMachine.PAINTING
    print("[NIX] State: PAINTING")
    
    local vehicle = getOwnedVehicle()
    if not vehicle then 
        Config.CurrentState = StateMachine.BUYING
        return 
    end

    -- Teleport to Paint Shop
    teleportTo(Vector3.new(100, 0, 100)) -- Replace with actual Paint Shop coordinates
    
    -- Trigger Paint Shop UI / Interaction
    local paintCtrl = requireSafe(ReplicatedStorage.Client.Controllers.Gameplay.Customization.Views.Paint)
    if paintCtrl and paintCtrl.ApplyDefaultPaint then
        pcall(function() paintCtrl.ApplyDefaultPaint(vehicle) end)
    else
        -- Fallback: Find Paint Shop prompt
        local paintPrompt = Workspace:FindFirstChild("PaintShopPrompt", true)
        if paintPrompt and paintPrompt:IsA("ProximityPrompt") then
            fireproximityprompt(paintPrompt)
            waitRandom(1, 2)
            -- Simulate UI confirmation if a GUI pops up
            local confirmBtn = PlayerGui:FindFirstChild("PaintConfirm", true)
            if confirmBtn and confirmBtn:IsA("TextButton") then
                fireclickdetector(confirmBtn) -- or fire signal
            end
        end
    end
    
    waitRandom(2, 3)
    Config.CurrentState = StateMachine.SELLING
end

local function sellVehicle()
    Config.CurrentState = StateMachine.SELLING
    print("[NIX] State: SELLING")
    
    local vehicle = getOwnedVehicle()
    if not vehicle then 
        Config.CurrentState = StateMachine.BUYING
        return 
    end

    -- Teleport to Sell Spot (Dump: "Car Dealership 1", "SellSpotHint")
    teleportTo(Vector3.new(-100, 0, -100)) -- Replace with actual Sell Spot coordinates
    
    -- Dump indicates: v_u_8.SellCarConfirmed.Fire() in Sell controller
    local sellCtrl = requireSafe(ReplicatedStorage.Client.Controllers.Gameplay.UIController.Frames.Sell)
    if sellCtrl and sellCtrl.SellCarConfirmed and sellCtrl.SellCarConfirmed.Fire then
        pcall(function() sellCtrl.SellCarConfirmed:Fire() end)
    else
        -- Fallback: Proximity prompt at sell zone
        local sellPrompt = Workspace:FindFirstChild("SellPrompt", true) or Workspace:FindFirstChild("JuanPrompt", true)
        if sellPrompt and sellPrompt:IsA("ProximityPrompt") then
            fireproximityprompt(sellPrompt)
            waitRandom(1, 2)
            
            -- Confirm UI
            local confirmBtn = PlayerGui:FindFirstChild("SellConfirm", true)
            if confirmBtn and confirmBtn:IsA("TextButton") then
                fireclickdetector(confirmBtn)
            end
        end
    end
    
    waitRandom(2, 4)
    Config.CurrentState = StateMachine.BUYING
end

-- // Cmdr Integration (Dump: ReplicatedStorage.CmdrClient)
local function triggerCmdr(commandString)
    local cmdrGui = PlayerGui:FindFirstChild("Cmdr")
    if not cmdrGui then return end
    
    local frame = cmdrGui:FindFirstChild("Frame")
    local textBox = frame and frame:FindFirstChild("TextBox")
    
    if textBox and textBox:IsA("TextBox") then
        textBox.Text = ":" .. commandString
        waitRandom(0.1, 0.2)
        -- Simulate Enter key
        local args = {
            KeyCode = Enum.KeyCode.Return,
            UserInputType = Enum.UserInputType.Keyboard
        }
        UserInputService:InputBegan(args, false)
    end
end

-- // Main Loop
task.spawn(function()
    while true do
        if Config.AutoFarmEnabled then
            if Config.CurrentState == StateMachine.BUYING or Config.CurrentState == "IDLE" then
                buyJunkCar()
            elseif Config.CurrentState == StateMachine.REPAIRING then
                repairVehicle()
            elseif Config.CurrentState == StateMachine.PAINTING then
                paintVehicle()
            elseif Config.CurrentState == StateMachine.SELLING then
                sellVehicle()
            end
        else
            task.wait(1)
        end
        task.wait(1)
    end
end)

-- // GUI Construction
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "NIX_JunkMechanics"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = PlayerGui

local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.new(0, 280, 0, 320)
MainFrame.Position = UDim2.new(0, 20, 0, 20)
MainFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
MainFrame.BorderSizePixel = 0
MainFrame.Parent = ScreenGui

-- Dragging logic
local dragging, dragInput, dragStart, startPos
local function update(input)
    local delta = input.Position - dragStart
    MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
end

MainFrame.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = MainFrame.Position
        
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)

MainFrame.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
        dragInput = input
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if input == dragInput and dragging then
        update(input)
    end
end)

-- UI Elements
local function createLabel(text, pos, size, color)
    local lbl = Instance.new("TextLabel")
    lbl.Text = text
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 14
    lbl.TextColor3 = color or Color3.fromRGB(255, 255, 255)
    lbl.BackgroundTransparency = 1
    lbl.Size = size
    lbl.Position = pos
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = MainFrame
    return lbl
end

createLabel("NIX // Junk Mechanics", UDim2.new(0, 10, 0, 10), UDim2.new(1, -20, 0, 20), Color3.fromRGB(100, 255, 100))

-- Toggles
local function createToggle(name, pos, configKey, callback)
    local container = Instance.new("Frame")
    container.Size = UDim2.new(1, -20, 0, 30)
    container.Position = pos
    container.BackgroundTransparency = 1
    container.Parent = MainFrame
    
    local label = Instance.new("TextLabel")
    label.Text = name
    label.Font = Enum.Font.Gotham
    label.TextSize = 13
    label.TextColor3 = Color3.fromRGB(200, 200, 200)
    label.BackgroundTransparency = 1
    label.Size = UDim2.new(0.7, 0, 1, 0)
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = container
    
    local button = Instance.new("TextButton")
    button.Size = UDim2.new(0.3, 0, 1, 0)
    button.Position = UDim2.new(0.7, 0, 0, 0)
    button.BackgroundColor3 = Config[configKey] and Color3.fromRGB(50, 200, 50) or Color3.fromRGB(200, 50, 50)
    button.Text = Config[configKey] and "ON" or "OFF"
    button.Font = Enum.Font.GothamBold
    button.TextSize = 12
    button.TextColor3 = Color3.fromRGB(255, 255, 255)
    button.Parent = container
    
    button.MouseButton1Click:Connect(function()
        Config[configKey] = not Config[configKey]
        button.BackgroundColor3 = Config[configKey] and Color3.fromRGB(50, 200, 50) or Color3.fromRGB(200, 50, 50)
        button.Text = Config[configKey] and "ON" or "OFF"
        if callback then callback(Config[configKey]) end
    end)
end

createToggle("Auto Farm Loop", UDim2.new(0, 10, 0, 40), "AutoFarmEnabled")
createToggle("Teleport to Zones", UDim2.new(0, 10, 0, 80), "TeleportEnabled")

-- Cmdr Input
local cmdrFrame = Instance.new("Frame")
cmdrFrame.Size = UDim2.new(1, -20, 0, 30)
cmdrFrame.Position = UDim2.new(0, 10, 0, 130)
cmdrFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
cmdrFrame.Parent = MainFrame

local cmdrInput = Instance.new("TextBox")
cmdrInput.Size = UDim2.new(0.75, 0, 1, 0)
cmdrInput.Position = UDim2.new(0, 5, 0, 0)
cmdrInput.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
cmdrInput.TextColor3 = Color3.fromRGB(255, 255, 255)
cmdrInput.Font = Enum.Font.Gotham
cmdrInput.TextSize = 12
cmdrInput.PlaceholderText = "Cmdr command..."
cmdrInput.ClearTextOnFocus = false
cmdrInput.Parent = cmdrFrame

local cmdrBtn = Instance.new("TextButton")
cmdrBtn.Size = UDim2.new(0.25, -5, 1, 0)
cmdrBtn.Position = UDim2.new(0.75, 0, 0, 0)
cmdrBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
cmdrBtn.Text = "Exec"
cmdrBtn.Font = Enum.Font.GothamBold
cmdrBtn.TextSize = 12
cmdrBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
cmdrBtn.Parent = cmdrFrame

cmdrBtn.MouseButton1Click:Connect(function()
    if cmdrInput.Text ~= "" then
        triggerCmdr(cmdrInput.Text)
        cmdrInput.Text = ""
    end
end)

cmdrInput.FocusLost:Connect(function(enterPressed)
    if enterPressed and cmdrInput.Text ~= "" then
        triggerCmdr(cmdrInput.Text)
        cmdrInput.Text = ""
    end
end)

-- Status Label
local statusLabel = createLabel("Status: IDLE", UDim2.new(0, 10, 0, 180), UDim2.new(1, -20, 0, 20), Color3.fromRGB(150, 150, 150))

-- State monitor
task.spawn(function()
    while true do
        statusLabel.Text = "Status: " .. Config.CurrentState
        statusLabel.TextColor3 = Config.AutoFarmEnabled and Color3.fromRGB(100, 255, 100) or Color3.fromRGB(255, 100, 100)
        task.wait(0.5)
    end
end)

print("[NIX] Junk Mechanics Automator initialized. GUI loaded.")
