-- Junk Mechanics | GUI Cheat Menu
-- PlaceId: 70435795041539
-- LocalScript — executor

local Players       = game:GetService("Players")
local RS            = game:GetService("ReplicatedStorage")
local WS            = game:GetService("Workspace")
local CS            = game:GetService("CollectionService")
local UIS           = game:GetService("UserInputService")
local RunService    = game:GetService("RunService")
local TweenService  = game:GetService("TweenService")

local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")
local Camera = WS.CurrentCamera

-- ═══════════════════════════════════════════════════════════════
-- MODULE PATHS (from archive)
-- ═══════════════════════════════════════════════════════════════
local ClientCtrls = RS:WaitForChild("Client"):WaitForChild("Controllers")
local Core        = ClientCtrls:WaitForChild("Core")
local Gameplay    = ClientCtrls:WaitForChild("Gameplay")
local Shared      = RS:WaitForChild("Shared")

local ok_scan,  Scanner      = pcall(require, Core:WaitForChild("ProximityScanner"))
local ok_net,   Net          = pcall(require, Shared:WaitForChild("Net"))
local ok_ui,    UIController = pcall(require, Gameplay:WaitForChild("UIController"))
local ok_const, Constants    = pcall(require, Shared:WaitForChild("Data"):WaitForChild("Garages"):WaitForChild("Constants"))
local ok_gate,  PromptGate   = pcall(require, Core:WaitForChild("PromptGate"))

-- load every Standard handler module by name
local handlerModules = {}
local handlerFolder = Core:WaitForChild("ProximityPromptListener")
    :WaitForChild("_Internal"):WaitForChild("Handlers"):WaitForChild("Standard")
for _, child in handlerFolder:GetChildren() do
    if child:IsA("ModuleScript") then
        local ok, mod = pcall(require, child)
        if ok and type(mod) == "table" and type(mod.OnTriggered) == "function" then
            handlerModules[child.Name] = mod
        end
    end
end

-- ═══════════════════════════════════════════════════════════════
-- STATE
-- ═══════════════════════════════════════════════════════════════
local State = {
    ESP          = false,
    ESPConn      = nil,
    ESPObjects   = {},
    Fly          = false,
    FlyBV        = nil,
    FlyBG        = nil,
    FlyConn      = nil,
    Noclip       = false,
    Speed        = 16,
    Jump         = 50,
    CmdrEnabled  = false,
    ScannerHooked = false,
    Status       = "ready",
}

local genv = (getgenv and getgenv()) or _G
if genv.__JunkCheatGui then pcall(function() genv.__JunkCheatGui:Destroy() end) end

-- ═══════════════════════════════════════════════════════════════
-- GUI BUILD
-- ═══════════════════════════════════════════════════════════════
local gui = Instance.new("ScreenGui")
gui.Name = "JunkCheat"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 999
gui.Parent = PG
genv.__JunkCheatGui = gui

local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.fromOffset(640, 420)
main.Position = UDim2.new(0.5, -320, 0.5, -210)
main.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
main.BorderSizePixel = 0
main.Active = true
main.Draggable = true
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 8)

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(60, 140, 255)
stroke.Thickness = 1.5
stroke.Parent = main

local titleBar = Instance.new("Frame")
titleBar.Name = "TitleBar"
titleBar.Size = UDim2.new(1, 0, 0, 32)
titleBar.BackgroundColor3 = Color3.fromRGB(24, 27, 33)
titleBar.BorderSizePixel = 0
titleBar.Parent = main
Instance.new("UICorner", titleBar).CornerRadius = UDim.new(0, 8)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -80, 1, 0)
title.Position = UDim2.fromOffset(12, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.TextColor3 = Color3.fromRGB(220, 230, 255)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "JUNK MECHANICS  //  GUI"
title.Parent = titleBar

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(24, 24)
closeBtn.Position = UDim2.new(1, -32, 0.5, -12)
closeBtn.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
closeBtn.Text = "X"
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.BorderSizePixel = 0
closeBtn.Parent = titleBar
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)
closeBtn.MouseButton1Click:Connect(function() gui.Enabled = false end)

-- sidebar
local sidebar = Instance.new("Frame")
sidebar.Size = UDim2.fromOffset(110, 420 - 32 - 24)
sidebar.Position = UDim2.fromOffset(0, 32)
sidebar.BackgroundColor3 = Color3.fromRGB(22, 25, 30)
sidebar.BorderSizePixel = 0
sidebar.Parent = main

local sidebarList = Instance.new("UIListLayout")
sidebarList.Padding = UDim.new(0, 2)
sidebarList.SortOrder = Enum.SortOrder.LayoutOrder
sidebarList.Parent = sidebar

local tabs = { "Prompts", "UI", "Player", "Bypass", "Info" }
local contentFrames = {}
local tabButtons = {}

local contentHost = Instance.new("Frame")
contentHost.Size = UDim2.new(1, -110, 1, -32 - 24)
contentHost.Position = UDim2.fromOffset(110, 32)
contentHost.BackgroundTransparency = 1
contentHost.Parent = main

local function switchTab(name)
    for tabName, frame in contentFrames do
        frame.Visible = (tabName == name)
    end
    for tabName, btn in tabButtons do
        btn.BackgroundColor3 = (tabName == name)
            and Color3.fromRGB(40, 90, 180)
            or  Color3.fromRGB(26, 30, 36)
    end
end

for i, name in tabs do
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 32)
    btn.BackgroundColor3 = Color3.fromRGB(26, 30, 36)
    btn.Text = "  " .. name
    btn.Font = Enum.Font.Gotham
    btn.TextSize = 13
    btn.TextColor3 = Color3.fromRGB(200, 210, 230)
    btn.TextXAlignment = Enum.TextXAlignment.Left
    btn.BorderSizePixel = 0
    btn.LayoutOrder = i
    btn.Parent = sidebar
    tabButtons[name] = btn

    local content = Instance.new("ScrollingFrame")
    content.Size = UDim2.fromScale(1, 1)
    content.BackgroundTransparency = 1
    content.BorderSizePixel = 0
    content.ScrollBarThickness = 4
    content.CanvasSize = UDim2.new(0, 0, 0, 0)
    content.AutomaticCanvasSize = Enum.AutomaticSize.Y
    content.Visible = false
    content.Parent = contentHost
    contentFrames[name] = content

    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 10)
    pad.PaddingRight = UDim.new(0, 10)
    pad.PaddingTop = UDim.new(0, 10)
    pad.Parent = content

    local list = Instance.new("UIListLayout")
    list.Padding = UDim.new(0, 6)
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Parent = content

    btn.MouseButton1Click:Connect(function() switchTab(name) end)
end

-- status bar
local statusBar = Instance.new("Frame")
statusBar.Size = UDim2.new(1, 0, 0, 24)
statusBar.Position = UDim2.new(0, 0, 1, -24)
statusBar.BackgroundColor3 = Color3.fromRGB(14, 16, 20)
statusBar.BorderSizePixel = 0
statusBar.Parent = main

local statusLbl = Instance.new("TextLabel")
statusLbl.Size = UDim2.new(1, -12, 1, 0)
statusLbl.Position = UDim2.fromOffset(12, 0)
statusLbl.BackgroundTransparency = 1
statusLbl.Font = Enum.Font.Code
statusLbl.TextSize = 11
statusLbl.TextColor3 = Color3.fromRGB(140, 180, 255)
statusLbl.TextXAlignment = Enum.TextXAlignment.Left
statusLbl.Text = "> ready"
statusLbl.Parent = statusBar

local function setStatus(msg)
    State.Status = msg
    statusLbl.Text = "> " .. msg
    task.delay(4, function()
        if State.Status == msg then statusLbl.Text = "> ready" end
    end)
end

-- ═══════════════════════════════════════════════════════════════
-- HELPERS — button factory
-- ═══════════════════════════════════════════════════════════════
local function makeButton(parent, text, order, color)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, 0, 0, 30)
    b.BackgroundColor3 = color or Color3.fromRGB(35, 45, 60)
    b.Text = text
    b.Font = Enum.Font.Gotham
    b.TextSize = 12
    b.TextColor3 = Color3.fromRGB(220, 230, 250)
    b.BorderSizePixel = 0
    b.LayoutOrder = order or 1
    b.Parent = parent
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
    return b
end

local function makeToggle(parent, text, order, initial)
    local b = makeButton(parent, text .. ": " .. (initial and "ON" or "OFF"), order,
        initial and Color3.fromRGB(40, 110, 60) or Color3.fromRGB(35, 45, 60))
    local state = initial
    local function refresh()
        b.Text = text .. ": " .. (state and "ON" or "OFF")
        b.BackgroundColor3 = state and Color3.fromRGB(40, 110, 60) or Color3.fromRGB(35, 45, 60)
    end
    b.MouseButton1Click:Connect(function()
        state = not state
        refresh()
        if b:GetAttribute("OnToggle") then b:GetAttribute("OnToggle")(state) end
    end)
    b:SetAttribute("State", initial)
    return b, function() return b:GetAttribute("State") end, function(s)
        state = s
        b:SetAttribute("State", s)
        refresh()
    end
end

local function makeInputRow(parent, labelText, placeholder, order, default, onApply)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 30)
    row.BackgroundTransparency = 1
    row.LayoutOrder = order
    row.Parent = parent

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0, 110, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 12
    lbl.TextColor3 = Color3.fromRGB(200, 210, 230)
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text = labelText
    lbl.Parent = row

    local box = Instance.new("TextBox")
    box.Size = UDim2.new(1, -170, 1, 0)
    box.Position = UDim2.fromOffset(112, 0)
    box.BackgroundColor3 = Color3.fromRGB(26, 30, 36)
    box.Text = default or ""
    box.PlaceholderText = placeholder or ""
    box.Font = Enum.Font.Code
    box.TextSize = 12
    box.TextColor3 = Color3.fromRGB(220, 230, 250)
    box.BorderSizePixel = 0
    box.Parent = row
    Instance.new("UICorner", box).CornerRadius = UDim.new(0, 5)

    local apply = Instance.new("TextButton")
    apply.Size = UDim2.fromOffset(50, 30)
    apply.Position = UDim2.new(1, -52, 0, 0)
    apply.BackgroundColor3 = Color3.fromRGB(40, 90, 180)
    apply.Text = "SET"
    apply.Font = Enum.Font.GothamBold
    apply.TextSize = 11
    apply.TextColor3 = Color3.new(1, 1, 1)
    apply.BorderSizePixel = 0
    apply.Parent = row
    Instance.new("UICorner", apply).CornerRadius = UDim.new(0, 5)

    apply.MouseButton1Click:Connect(function()
        onApply(box.Text)
    end)
    return box
end

-- ═══════════════════════════════════════════════════════════════
-- PROMPT UTILS
-- ═══════════════════════════════════════════════════════════════
local function getPromptPosition(prompt)
    local ok, wp = pcall(function() return prompt.WorldPosition end)
    if ok and wp then return wp end
    local p = prompt.Parent
    while p and not p:IsA("BasePart") do p = p.Parent end
    if p then return p.Position end
    return nil
end

local function getPromptAdornee(prompt)
    local p = prompt.Parent
    if p and p:IsA("BasePart") then return p end
    if p and p:IsA("Attachment") then return p end
    if p and p:IsA("Model") then
        local pp = p.PrimaryPart or p:FindFirstChildWhichIsA("BasePart")
        if pp then return pp end
    end
    return nil
end

local function triggerPrompt(prompt)
    local tags = CS:GetTags(prompt)
    if #tags == 0 then
        -- fallback: simulate input hold
        pcall(function()
            local oldDist = prompt.MaxActivationDistance
            local oldLos  = prompt.RequiresLineOfSight
            prompt.MaxActivationDistance = math.huge
            prompt.RequiresLineOfSight = false
            prompt:InputHoldBegin()
            task.wait(0.05)
            prompt:InputHoldEnd()
            prompt.MaxActivationDistance = oldDist
            prompt.RequiresLineOfSight = oldLos
        end)
        return
    end
    for _, tag in tags do
        local handler = handlerModules[tag]
        if handler then
            local ok, err = pcall(handler.OnTriggered, prompt)
            setStatus(ok and ("handler " .. tag .. " fired") or ("handler err: " .. tostring(err)))
        elseif Net and Net.ProximityPromptTriggered then
            local ok, err = pcall(function()
                Net.ProximityPromptTriggered:Fire(tag, prompt)
            end)
            setStatus(ok and ("net fired: " .. tag) or ("net err: " .. tostring(err)))
        end
    end
end

local function teleportTo(v3)
    local char = LP.Character
    local hrp  = char and char:FindFirstChild("HumanoidRootPart")
    if hrp and v3 then
        hrp.CFrame = CFrame.new(v3 + Vector3.new(0, 3, 0))
        setStatus("teleported")
    end
end

-- ═══════════════════════════════════════════════════════════════
-- TAB: PROMPTS
-- ═══════════════════════════════════════════════════════════════
local promptsContent = contentFrames["Prompts"]

local espToggle, _, espSet = makeToggle(promptsContent, "Prompt ESP", 1, false)

local function clearESP()
    for _, obj in State.ESPObjects do
        if obj and obj.Parent then obj:Destroy() end
    end
    State.ESPObjects = {}
    if State.ESPConn then State.ESPConn:Disconnect(); State.ESPConn = nil end
end

local function buildESP()
    clearESP()
    local prompts = {}
    for _, d in WS:GetDescendants() do
        if d:IsA("ProximityPrompt") then prompts[#prompts+1] = d end
    end
    for _, prompt in prompts do
        local adornee = getPromptAdornee(prompt)
        if not adornee then continue end
        local bb = Instance.new("BillboardGui")
        bb.Size = UDim2.fromOffset(180, 44)
        bb.StudsOffset = Vector3.new(0, 2, 0)
        bb.AlwaysOnTop = true
        bb.Adornee = adornee
        bb.Parent = gui

        local tags = CS:GetTags(prompt)
        local tagStr = #tags > 0 and table.concat(tags, ",") or "untagged"

        local tl = Instance.new("TextLabel")
        tl.Size = UDim2.fromScale(1, 1)
        tl.BackgroundTransparency = 1
        tl.Font = Enum.Font.Code
        tl.TextSize = 11
        tl.TextColor3 = (#tags > 0) and Color3.fromRGB(80, 220, 120) or Color3.fromRGB(255, 190, 80)
        tl.TextStrokeTransparency = 0
        tl.Text = prompt.Name .. "\n[" .. tagStr .. "]"
        tl.Parent = bb

        State.ESPObjects[#State.ESPObjects+1] = bb
    end
    -- distance updater
    State.ESPConn = RunService.Heartbeat:Connect(function()
        local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        local idx = 1
        for _, prompt in WS:GetDescendants() do
            if not prompt:IsA("ProximityPrompt") then continue end
            local bb = State.ESPObjects[idx]
            if not bb then break end
            idx = idx + 1
            local pos = getPromptPosition(prompt)
            if pos then
                local lbl = bb:FindFirstChildOfClass("TextLabel")
                if lbl then
                    local dist = math.floor((pos - hrp.Position).Magnitude)
                    local tags = CS:GetTags(prompt)
                    local tagStr = #tags > 0 and table.concat(tags, ",") or "untagged"
                    lbl.Text = prompt.Name .. "  " .. dist .. "m\n[" .. tagStr .. "]"
                end
            end
        end
    end)
    setStatus("ESP on — " .. #State.ESPObjects .. " prompts")
end

espToggle:SetAttribute("OnToggle", function(on)
    State.ESP = on
    if on then buildESP() else clearESP() setStatus("ESP off") end
end)

local refreshBtn = makeButton(promptsContent, "Refresh Prompt List", 2)
local triggerAllBtn = makeButton(promptsContent, "Trigger ALL Prompts", 3, Color3.fromRGB(120, 60, 40))

-- prompt list container
local promptList = Instance.new("Frame")
promptList.Size = UDim2.new(1, 0, 0, 0)
promptList.AutomaticSize = Enum.AutomaticSize.Y
promptList.BackgroundTransparency = 1
promptList.LayoutOrder = 4
promptList.Parent = promptsContent
local promptListLayout = Instance.new("UIListLayout")
promptListLayout.Padding = UDim.new(0, 3)
promptListLayout.Parent = promptList

local function rebuildPromptList()
    for _, c in promptList:GetChildren() do
        if c:IsA("Frame") then c:Destroy() end
    end
    local prompts = {}
    for _, d in WS:GetDescendants() do
        if d:IsA("ProximityPrompt") then prompts[#prompts+1] = d end
    end
    table.sort(prompts, function(a, b)
        local pa = getPromptPosition(a) or Vector3.zero
        local pb = getPromptPosition(b) or Vector3.zero
        local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
        local hp = hrp and hrp.Position or Vector3.zero
        return (pa - hp).Magnitude < (pb - hp).Magnitude
    end)
    for _, prompt in prompts do
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 26)
        row.BackgroundColor3 = Color3.fromRGB(24, 28, 34)
        row.BorderSizePixel = 0
        row.Parent = promptList
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)

        local tags = CS:GetTags(prompt)
        local tagStr = #tags > 0 and table.concat(tags, ",") or "—"

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -110, 1, 0)
        lbl.Position = UDim2.fromOffset(6, 0)
        lbl.BackgroundTransparency = 1
        lbl.Font = Enum.Font.Code
        lbl.TextSize = 11
        lbl.TextColor3 = Color3.fromRGB(200, 215, 240)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Text = prompt.Name .. "  [" .. tagStr .. "]"
        lbl.Parent = row

        local tpBtn = Instance.new("TextButton")
        tpBtn.Size = UDim2.fromOffset(40, 22)
        tpBtn.Position = UDim2.new(1, -90, 0.5, -11)
        tpBtn.BackgroundColor3 = Color3.fromRGB(40, 90, 180)
        tpBtn.Text = "TP"
        tpBtn.Font = Enum.Font.GothamBold
        tpBtn.TextSize = 10
        tpBtn.TextColor3 = Color3.new(1, 1, 1)
        tpBtn.BorderSizePixel = 0
        tpBtn.Parent = row
        Instance.new("UICorner", tpBtn).CornerRadius = UDim.new(0, 3)
        tpBtn.MouseButton1Click:Connect(function()
            local pos = getPromptPosition(prompt)
            if pos then teleportTo(pos) end
        end)

        local trgBtn = Instance.new("TextButton")
        trgBtn.Size = UDim2.fromOffset(40, 22)
        trgBtn.Position = UDim2.new(1, -46, 0.5, -11)
        trgBtn.BackgroundColor3 = Color3.fromRGB(120, 60, 40)
        trgBtn.Text = "TRG"
        trgBtn.Font = Enum.Font.GothamBold
        trgBtn.TextSize = 10
        trgBtn.TextColor3 = Color3.new(1, 1, 1)
        trgBtn.BorderSizePixel = 0
        trgBtn.Parent = row
        Instance.new("UICorner", trgBtn).CornerRadius = UDim.new(0, 3)
        trgBtn.MouseButton1Click:Connect(function()
            triggerPrompt(prompt)
        end)
    end
    setStatus("prompt list: " .. #prompts)
end

refreshBtn.MouseButton1Click:Connect(rebuildPromptList)
triggerAllBtn.MouseButton1Click:Connect(function()
    local count = 0
    for _, d in WS:GetDescendants() do
        if d:IsA("ProximityPrompt") then
            task.spawn(function() triggerPrompt(d) end)
            count = count + 1
            task.wait(0.02)
        end
    end
    setStatus("triggered " .. count .. " prompts")
end)

-- ═══════════════════════════════════════════════════════════════
-- TAB: UI
-- ═══════════════════════════════════════════════════════════════
local uiContent = contentFrames["UI"]

makeButton(uiContent, "Open ExitGarage UI", 1, Color3.fromRGB(40, 90, 180)).MouseButton1Click:Connect(function()
    local prompts = CS:GetTagged("ExitGarage")
    if #prompts > 0 then
        triggerPrompt(prompts[1])
    else
        setStatus("no ExitGarage prompt in world")
    end
end)

makeButton(uiContent, "Open GaragePC UI", 2, Color3.fromRGB(40, 90, 180)).MouseButton1Click:Connect(function()
    local prompts = CS:GetTagged("GaragePC")
    if #prompts > 0 then
        triggerPrompt(prompts[1])
    else
        setStatus("no GaragePC prompt in world")
    end
end)

makeButton(uiContent, "Open TradingHub UI", 3, Color3.fromRGB(40, 90, 180)).MouseButton1Click:Connect(function()
    local prompts = CS:GetTagged("TradingHub")
    if #prompts > 0 then
        triggerPrompt(prompts[1])
    else
        setStatus("no TradingHub prompt in world")
    end
end)

makeButton(uiContent, "Open OPEN_UI tagged (first)", 4, Color3.fromRGB(40, 90, 180)).MouseButton1Click:Connect(function()
    local prompts = CS:GetTagged("OPEN_UI")
    if #prompts > 0 then
        triggerPrompt(prompts[1])
    else
        setStatus("no OPEN_UI prompt in world")
    end
end)

-- UIController direct toggle
makeInputRow(uiContent, "Frame name:", "e.g. Marketplace", 5, "", function(text)
    if not ok_ui then setStatus("UIController require failed"); return end
    if text == "" then return end
    local ok, err = pcall(function() UIController:Toggle(text) end)
    setStatus(ok and ("UIController:Toggle(" .. text .. ")") or ("err: " .. tostring(err)))
end)

-- Pre-fill known frame names from Constants if available
makeButton(uiContent, "Dump Constants PC frame name", 6, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    if ok_const and Constants.PC and Constants.PC.FrameName then
        setStatus("PC.FrameName = " .. tostring(Constants.PC.FrameName))
    else
        setStatus("Constants not loaded")
    end
end)

-- ═══════════════════════════════════════════════════════════════
-- TAB: PLAYER
-- ═══════════════════════════════════════════════════════════════
local playerContent = contentFrames["Player"]

makeInputRow(playerContent, "WalkSpeed:", "16", 1, "16", function(text)
    local n = tonumber(text)
    if not n then setStatus("not a number"); return end
    State.Speed = n
    local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if hum then hum.WalkSpeed = n end
    setStatus("WalkSpeed = " .. n)
end)

makeInputRow(playerContent, "JumpPower:", "50", 2, "50", function(text)
    local n = tonumber(text)
    if not n then setStatus("not a number"); return end
    State.Jump = n
    local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if hum then hum.JumpPower = n; hum.UseJumpPower = true end
    setStatus("JumpPower = " .. n)
end)

local flyToggle = makeToggle(playerContent, "Fly", 3, false)
local function stopFly()
    if State.FlyBV then State.FlyBV:Destroy(); State.FlyBV = nil end
    if State.FlyBG then State.FlyBG:Destroy(); State.FlyBG = nil end
    if State.FlyConn then State.FlyConn:Disconnect(); State.FlyConn = nil end
end
flyToggle:SetAttribute("OnToggle", function(on)
    State.Fly = on
    if on then
        local char = LP.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not hrp then setStatus("no HRP"); return end
        State.FlyBV = Instance.new("BodyVelocity")
        State.FlyBV.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        State.FlyBV.Velocity = Vector3.zero
        State.FlyBV.Parent = hrp
        State.FlyBG = Instance.new("BodyGyro")
        State.FlyBG.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
        State.FlyBG.P = 1000
        State.FlyBG.Parent = hrp
        State.FlyConn = RunService.Heartbeat:Connect(function()
            local hrp2 = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
            if not hrp2 or not State.FlyBV then return end
            local move = Vector3.zero
            local cam = Camera.CFrame
            if UIS:IsKeyDown(Enum.KeyCode.W) then move = move + cam.LookVector end
            if UIS:IsKeyDown(Enum.KeyCode.S) then move = move - cam.LookVector end
            if UIS:IsKeyDown(Enum.KeyCode.A) then move = move - cam.RightVector end
            if UIS:IsKeyDown(Enum.KeyCode.D) then move = move + cam.RightVector end
            if UIS:IsKeyDown(Enum.KeyCode.Space) then move = move + Vector3.new(0,1,0) end
            if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then move = move - Vector3.new(0,1,0) end
            State.FlyBV.Velocity = move * 50
            State.FlyBG.CFrame = cam
        end)
        setStatus("fly on")
    else
        stopFly()
        setStatus("fly off")
    end
end)

local noclipToggle = makeToggle(playerContent, "Noclip", 4, false)
noclipToggle:SetAttribute("OnToggle", function(on)
    State.Noclip = on
    if on then
        if not State.NoclipConn then
            State.NoclipConn = RunService.Stepped:Connect(function()
                if not State.Noclip then return end
                local char = LP.Character
                if char then
                    for _, p in char:GetDescendants() do
                        if p:IsA("BasePart") then p.CanCollide = false end
                    end
                end
            end)
        end
        setStatus("noclip on")
    else
        setStatus("noclip off")
    end
end)

makeButton(playerContent, "Teleport to Camera Look", 5, Color3.fromRGB(40, 90, 180)).MouseButton1Click:Connect(function()
    local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    if hrp then
        local look = Camera.CFrame.LookVector
        local target = hrp.Position + look * 20
        hrp.CFrame = CFrame.new(target + Vector3.new(0, 3, 0))
        setStatus("teleported forward")
    end
end)

-- ═══════════════════════════════════════════════════════════════
-- TAB: BYPASS
-- ═══════════════════════════════════════════════════════════════
local bypassContent = contentFrames["Bypass"]

local cmdrToggle = makeToggle(bypassContent, "Cmdr Console (Rank=999)", 1, false)
cmdrToggle:SetAttribute("OnToggle", function(on)
    State.CmdrEnabled = on
    LP:SetAttribute("Rank", on and 999 or 0)
    setStatus(on and "Rank set to 999 (UI only — server cmd validation still applies)" or "Rank cleared")
end)

makeButton(bypassContent, "Clear All DenyPrompt_* Attributes", 2, Color3.fromRGB(120, 60, 40)).MouseButton1Click:Connect(function()
    local cleared = 0
    for attr, _ in LP:GetAttributes() do
        if attr:sub(1, 11) == "DenyPrompt_" then
            local tag = attr:sub(12)
            if ok_gate then
                pcall(function() PromptGate:AllowTag(tag) end)
            end
            LP:SetAttribute(attr, false)
            cleared = cleared + 1
        end
    end
    setStatus("cleared " .. cleared .. " deny attrs")
end)

makeButton(bypassContent, "Hook ProximityScanner (force visible)", 3, Color3.fromRGB(60, 90, 60)).MouseButton1Click:Connect(function()
    if not ok_scan then setStatus("scanner require failed"); return end
    if State.ScannerHooked then setStatus("already hooked"); return end
    local old = Scanner.Register
    Scanner.Register = function(self, target, options)
        if options then
            options.RequiresSight = false
            options.HideRadius = 1000
            options.ShowRadius = 1000
        end
        return old(self, target, options)
    end
    State.ScannerHooked = true
    setStatus("scanner hooked — new prompts auto-visible")
end)

makeButton(bypassContent, "Force-Enable All Prompts (local)", 4, Color3.fromRGB(60, 90, 60)).MouseButton1Click:Connect(function()
    local n = 0
    for _, d in WS:GetDescendants() do
        if d:IsA("ProximityPrompt") then
            pcall(function()
                d.Enabled = true
                d.MaxActivationDistance = math.huge
                d.RequiresLineOfSight = false
                d.HoldDuration = 0
            end)
            n = n + 1
        end
    end
    setStatus("enabled " .. n .. " prompts locally")
end)

makeButton(bypassContent, "Auto-Trigger Nearest Prompt", 5, Color3.fromRGB(120, 60, 40)).MouseButton1Click:Connect(function()
    local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local best, bestDist = nil, math.huge
    for _, d in WS:GetDescendants() do
        if d:IsA("ProximityPrompt") then
            local pos = getPromptPosition(d)
            if pos then
                local dist = (pos - hrp.Position).Magnitude
                if dist < bestDist then bestDist = dist; best = d end
            end
        end
    end
    if best then
        triggerPrompt(best)
        setStatus("triggered nearest: " .. best.Name .. " (" .. math.floor(bestDist) .. "m)")
    else
        setStatus("no prompts found")
    end
end)

-- ═══════════════════════════════════════════════════════════════
-- TAB: INFO
-- ═══════════════════════════════════════════════════════════════
local infoContent = contentFrames["Info"]

local infoBox = Instance.new("TextBox")
infoBox.Size = UDim2.new(1, 0, 0, 260)
infoBox.BackgroundColor3 = Color3.fromRGB(14, 16, 20)
infoBox.Text = "-- dumps appear here --"
infoBox.Font = Enum.Font.Code
infoBox.TextSize = 11
infoBox.TextColor3 = Color3.fromRGB(160, 200, 255)
infoBox.TextWrapped = true
infoBox.TextXAlignment = Enum.TextXAlignment.Left
infoBox.TextYAlignment = Enum.TextYAlignment.Top
infoBox.ClearTextOnFocus = false
infoBox.MultiLine = true
infoBox.LayoutOrder = 99
infoBox.Parent = infoContent
Instance.new("UICorner", infoBox).CornerRadius = UDim.new(0, 5)

local function dumpInfo(text)
    infoBox.Text = text
    setStatus("info dumped")
end

makeButton(infoContent, "Dump LocalPlayer Attributes", 1, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    local lines = { "== LocalPlayer attributes ==" }
    for k, v in LP:GetAttributes() do
        lines[#lines+1] = string.format("%s = %s", k, tostring(v))
    end
    dumpInfo(table.concat(lines, "\n"))
end)

makeButton(infoContent, "Dump Net Remote Names", 2, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    if not ok_net then dumpInfo("Net require failed") return end
    local lines = { "== Net keys ==" }
    for k, v in Net do
        lines[#lines+1] = string.format("%s  (%s)", tostring(k), typeof(v))
    end
    dumpInfo(table.concat(lines, "\n"))
end)

makeButton(infoContent, "Dump All Tags on All Prompts", 3, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    local lines = { "== Prompt tags ==" }
    for _, d in WS:GetDescendants() do
        if d:IsA("ProximityPrompt") then
            local tags = CS:GetTags(d)
            if #tags > 0 then
                lines[#lines+1] = d.Name .. " -> " .. table.concat(tags, ", ")
            end
        end
    end
    dumpInfo(table.concat(lines, "\n"))
end)

makeButton(infoContent, "Dump Handler Modules", 4, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    local lines = { "== Loaded handlers ==" }
    for name, _ in handlerModules do lines[#lines+1] = name end
    dumpInfo(table.concat(lines, "\n"))
end)

-- ═══════════════════════════════════════════════════════════════
-- KEYBIND — RightShift to toggle
-- ═══════════════════════════════════════════════════════════════
UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        gui.Enabled = not gui.Enabled
    end
end)

-- ═══════════════════════════════════════════════════════════════
-- BOOT
-- ═══════════════════════════════════════════════════════════════
switchTab("Prompts")
rebuildPromptList()
setStatus("loaded — RightShift toggles menu")
print("[JunkCheat] loaded. handlers:", #(function() local t={} for k in handlerModules do t[#t+1]=k end return t end)(),
      "| net:", ok_net, "| scanner:", ok_scan, "| gate:", ok_gate)
