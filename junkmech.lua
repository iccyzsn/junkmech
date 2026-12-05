-- Junk Mechanics | Full Cheat GUI v2
-- PlaceId: 70435795041539  |  LocalScript — executor

local Players       = game:GetService("Players")
local RS            = game:GetService("ReplicatedStorage")
local WS            = game:GetService("Workspace")
local CS            = game:GetService("CollectionService")
local UIS           = game:GetService("UserInputService")
local RunService    = game:GetService("RunService")
local ContextAction = game:GetService("ContextActionService")
local StarterGui    = game:GetService("StarterGui")

local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")
local Camera = WS.CurrentCamera

local ClientCtrls = RS:WaitForChild("Client"):WaitForChild("Controllers")
local Core        = ClientCtrls:WaitForChild("Core")
local Gameplay    = ClientCtrls:WaitForChild("Gameplay")
local Shared      = RS:WaitForChild("Shared")

local ok_scan,  Scanner      = pcall(require, Core:WaitForChild("ProximityScanner"))
local ok_net,   Net          = pcall(require, Shared:WaitForChild("Net"))
local ok_ui,    UIController = pcall(require, Gameplay:WaitForChild("UIController"))
local ok_const, Constants    = pcall(require, Shared:WaitForChild("Data"):WaitForChild("Garages"):WaitForChild("Constants"))
local ok_gate,  PromptGate   = pcall(require, Core:WaitForChild("PromptGate"))

local handlerModules = {}
pcall(function()
    local folder = Core:WaitForChild("ProximityPromptListener"):WaitForChild("_Internal")
        :WaitForChild("Handlers"):WaitForChild("Standard")
    for _, child in folder:GetChildren() do
        if child:IsA("ModuleScript") then
            local ok, mod = pcall(require, child)
            if ok and type(mod) == "table" and type(mod.OnTriggered) == "function" then
                handlerModules[child.Name] = mod
            end
        end
    end
end)

-- ═══════════════════════════════════════════════════════════════
-- STATE
-- ═══════════════════════════════════════════════════════════════
local State = {
    ESP=false, ESPConn=nil, ESPObjects={},
    Fly=false, FlyBV=nil, FlyBG=nil, FlyConn=nil,
    Noclip=false, NoclipConn=nil,
    Speed=16, Jump=50,
    AutoNearest=false, AutoNearestConn=nil,
    WatchAttrs=false, WatchConn=nil,
    StyleForce=false,
    Status="ready",
}

local genv = (getgenv and getgenv()) or _G
if genv.__JunkCheatGui then pcall(function() genv.__JunkCheatGui:Destroy() end) end

-- ═══════════════════════════════════════════════════════════════
-- GUI
-- ═══════════════════════════════════════════════════════════════
local gui = Instance.new("ScreenGui")
gui.Name = "JunkCheatV2"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 1000
gui.Parent = PG
genv.__JunkCheatGui = gui

local main = Instance.new("Frame")
main.Size = UDim2.fromOffset(760, 480)
main.Position = UDim2.new(0.5, -380, 0.5, -240)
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
title.Text = "JUNK MECHANICS // FULL  //  RShift"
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

local sidebar = Instance.new("Frame")
sidebar.Size = UDim2.fromOffset(120, 480 - 32 - 24)
sidebar.Position = UDim2.fromOffset(0, 32)
sidebar.BackgroundColor3 = Color3.fromRGB(22, 25, 30)
sidebar.BorderSizePixel = 0
sidebar.Parent = main
local sidebarList = Instance.new("UIListLayout")
sidebarList.Padding = UDim.new(0, 2)
sidebarList.Parent = sidebar

local contentHost = Instance.new("Frame")
contentHost.Size = UDim2.new(1, -120, 1, -32 - 24)
contentHost.Position = UDim2.fromOffset(120, 32)
contentHost.BackgroundTransparency = 1
contentHost.Parent = main

local statusBar = Instance.new("Frame")
statusBar.Size = UDim2.new(1, 0, 0, 24)
statusBar.Position = UDim2.new(0, 0, 1, -24)
statusBar.BackgroundColor3 = Color3.fromRGB(14, 16, 20)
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
    task.delay(5, function()
        if State.Status == msg then statusLbl.Text = "> ready" end
    end)
end

local tabs = { "Prompts", "UI", "Player", "Tools", "Bypass", "Dump", "Hotkeys" }
local contentFrames, tabButtons = {}, {}

local function switchTab(name)
    for n, f in contentFrames do f.Visible = (n == name) end
    for n, b in tabButtons do
        b.BackgroundColor3 = (n == name) and Color3.fromRGB(40, 90, 180) or Color3.fromRGB(26, 30, 36)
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
    pad.PaddingLeft = UDim.new(0, 10); pad.PaddingRight = UDim.new(0, 10); pad.PaddingTop = UDim.new(0, 10)
    pad.Parent = content
    local list = Instance.new("UIListLayout")
    list.Padding = UDim.new(0, 6); list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Parent = content

    btn.MouseButton1Click:Connect(function() switchTab(name) end)
end

-- ═══════════════════════════════════════════════════════════════
-- WIDGETS
-- ═══════════════════════════════════════════════════════════════
local function makeButton(parent, text, order, color, height)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, 0, 0, height or 30)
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

local function makeToggle(parent, text, order, initial, cb)
    local state = initial or false
    local b = makeButton(parent, "", order, nil)
    local function refresh()
        b.Text = text .. ": " .. (state and "ON" or "OFF")
        b.BackgroundColor3 = state and Color3.fromRGB(40, 110, 60) or Color3.fromRGB(35, 45, 60)
    end
    refresh()
    b.MouseButton1Click:Connect(function()
        state = not state
        refresh()
        if cb then cb(state) end
    end)
    return b
end

local function makeInput(parent, label, placeholder, order, default, onApply)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 30)
    row.BackgroundTransparency = 1
    row.LayoutOrder = order
    row.Parent = parent
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0, 120, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 12
    lbl.TextColor3 = Color3.fromRGB(200, 210, 230)
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text = label
    lbl.Parent = row
    local box = Instance.new("TextBox")
    box.Size = UDim2.new(1, -180, 1, 0)
    box.Position = UDim2.fromOffset(122, 0)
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
    apply.MouseButton1Click:Connect(function() onApply(box.Text) end)
    return box
end

local function makeLabel(parent, text, order, color)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, 0, 0, 18)
    l.BackgroundTransparency = 1
    l.Font = Enum.Font.GothamBold
    l.TextSize = 11
    l.TextColor3 = color or Color3.fromRGB(120, 160, 220)
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Text = text
    l.LayoutOrder = order or 1
    l.Parent = parent
    return l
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
    if p and (p:IsA("BasePart") or p:IsA("Attachment")) then return p end
    if p and p:IsA("Model") then
        local pp = p.PrimaryPart or p:FindFirstChildWhichIsA("BasePart")
        if pp then return pp end
    end
    return nil
end

local function triggerPrompt(prompt)
    local tags = CS:GetTags(prompt)
    if #tags == 0 then
        pcall(function()
            local d, l = prompt.MaxActivationDistance, prompt.RequiresLineOfSight
            prompt.MaxActivationDistance = math.huge; prompt.RequiresLineOfSight = false
            prompt:InputHoldBegin(); task.wait(0.03); prompt:InputHoldEnd()
            prompt.MaxActivationDistance = d; prompt.RequiresLineOfSight = l
        end)
        return
    end
    for _, tag in tags do
        local h = handlerModules[tag]
        if h then
            local ok, err = pcall(h.OnTriggered, prompt)
            setStatus(ok and ("handler "..tag) or ("err: "..tostring(err)))
        elseif Net and Net.ProximityPromptTriggered then
            local ok, err = pcall(function() Net.ProximityPromptTriggered:Fire(tag, prompt) end)
            setStatus(ok and ("net "..tag) or ("err: "..tostring(err)))
        end
    end
end

local function teleportTo(v3)
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp and v3 then
        hrp.CFrame = CFrame.new(v3 + Vector3.new(0, 3, 0))
        setStatus("teleported")
    end
end

local function allPrompts()
    local t = {}
    for _, d in WS:GetDescendants() do
        if d:IsA("ProximityPrompt") then t[#t+1] = d end
    end
    return t
end

-- ═══════════════════════════════════════════════════════════════
-- TAB: PROMPTS
-- ═══════════════════════════════════════════════════════════════
local pContent = contentFrames["Prompts"]

-- ESP
local function clearESP()
    for _, o in State.ESPObjects do if o and o.Parent then o:Destroy() end end
    State.ESPObjects = {}
    if State.ESPConn then State.ESPConn:Disconnect(); State.ESPConn = nil end
end
local function buildESP()
    clearESP()
    for _, prompt in allPrompts() do
        local adornee = getPromptAdornee(prompt)
        if not adornee then continue end
        local bb = Instance.new("BillboardGui")
        bb.Size = UDim2.fromOffset(220, 44)
        bb.StudsOffset = Vector3.new(0, 2, 0)
        bb.AlwaysOnTop = true
        bb.Adornee = adornee
        bb.Parent = gui
        local tl = Instance.new("TextLabel")
        tl.Size = UDim2.fromScale(1, 1)
        tl.BackgroundTransparency = 1
        tl.Font = Enum.Font.Code
        tl.TextSize = 11
        tl.TextStrokeTransparency = 0
        tl.TextColor3 = Color3.fromRGB(255, 190, 80)
        tl.Text = prompt.Name
        tl.Parent = bb
        State.ESPObjects[#State.ESPObjects+1] = bb
    end
    State.ESPConn = RunService.Heartbeat:Connect(function()
        local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        local idx = 1
        for _, prompt in allPrompts() do
            local bb = State.ESPObjects[idx]
            if not bb then break end
            idx = idx + 1
            local pos = getPromptPosition(prompt)
            local tags = CS:GetTags(prompt)
            local ts = #tags > 0 and table.concat(tags, ",") or "untagged"
            if pos then
                local lbl = bb:FindFirstChildOfClass("TextLabel")
                if lbl then
                    lbl.Text = prompt.Name .. " " .. math.floor((pos - hrp.Position).Magnitude) .. "m\n[" .. ts .. "]"
                    lbl.TextColor3 = (#tags > 0) and Color3.fromRGB(80, 220, 120) or Color3.fromRGB(255, 190, 80)
                end
            end
        end
    end)
    setStatus("ESP on — " .. #State.ESPObjects)
end
makeToggle(pContent, "Prompt ESP", 1, false, function(on)
    State.ESP = on
    if on then buildESP() else clearESP() setStatus("ESP off") end
end)

-- auto nearest
makeToggle(pContent, "Auto-Trigger Nearest (every 1s)", 2, false, function(on)
    State.AutoNearest = on
    if State.AutoNearestConn then State.AutoNearestConn:Disconnect(); State.AutoNearestConn = nil end
    if on then
        State.AutoNearestConn = task.spawn(function()
            while State.AutoNearest do
                task.wait(1)
                local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
                if hrp then
                    local best, bestD = nil, math.huge
                    for _, p in allPrompts() do
                        local pos = getPromptPosition(p)
                        if pos then
                            local d = (pos - hrp.Position).Magnitude
                            if d < bestD then bestD = d; best = p end
                        end
                    end
                    if best then pcall(triggerPrompt, best) end
                end
            end
        end)
        setStatus("auto-nearest on")
    else
        setStatus("auto-nearest off")
    end
end)

makeButton(pContent, "Trigger ALL Prompts", 3, Color3.fromRGB(120, 60, 40)).MouseButton1Click:Connect(function()
    local n = 0
    for _, p in allPrompts() do task.spawn(function() triggerPrompt(p) end); n = n + 1; task.wait(0.01) end
    setStatus("triggered " .. n)
end)

makeButton(pContent, "Refresh List", 4).MouseButton1Click:Connect(function()
    rebuildPromptList()
end)

-- list
local promptList = Instance.new("Frame")
promptList.Size = UDim2.new(1, 0, 0, 0)
promptList.AutomaticSize = Enum.AutomaticSize.Y
promptList.BackgroundTransparency = 1
promptList.LayoutOrder = 5
promptList.Parent = pContent
Instance.new("UIListLayout").Parent = promptList

function rebuildPromptList()
    for _, c in promptList:GetChildren() do if c:IsA("Frame") then c:Destroy() end end
    local prompts = allPrompts()
    local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    local hp = hrp and hrp.Position or Vector3.zero
    table.sort(prompts, function(a, b)
        return ((getPromptPosition(a) or Vector3.zero) - hp).Magnitude
             < ((getPromptPosition(b) or Vector3.zero) - hp).Magnitude
    end)
    for _, prompt in prompts do
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 26)
        row.BackgroundColor3 = Color3.fromRGB(24, 28, 34)
        row.BorderSizePixel = 0
        row.Parent = promptList
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)
        local tags = CS:GetTags(prompt)
        local ts = #tags > 0 and table.concat(tags, ",") or "—"
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -140, 1, 0)
        lbl.Position = UDim2.fromOffset(6, 0)
        lbl.BackgroundTransparency = 1
        lbl.Font = Enum.Font.Code
        lbl.TextSize = 11
        lbl.TextColor3 = Color3.fromRGB(200, 215, 240)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Text = prompt.Name .. " [" .. ts .. "]"
        lbl.Parent = row
        local function mkbtn(txt, xoff, col, cb)
            local b = Instance.new("TextButton")
            b.Size = UDim2.fromOffset(38, 22)
            b.Position = UDim2.new(1, xoff, 0.5, -11)
            b.BackgroundColor3 = col
            b.Text = txt
            b.Font = Enum.Font.GothamBold
            b.TextSize = 10
            b.TextColor3 = Color3.new(1, 1, 1)
            b.BorderSizePixel = 0
            b.Parent = row
            Instance.new("UICorner", b).CornerRadius = UDim.new(0, 3)
            b.MouseButton1Click:Connect(cb)
        end
        mkbtn("TP",  -130, Color3.fromRGB(40, 90, 180),  function() teleportTo(getPromptPosition(prompt)) end)
        mkbtn("TRG", -90,  Color3.fromRGB(120, 60, 40),  function() triggerPrompt(prompt) end)
        mkbtn("DEST",-48,  Color3.fromRGB(90, 40, 40),   function()
            pcall(function() prompt:Destroy() end)
            setStatus("destroyed locally")
        end)
    end
    setStatus("list: " .. #prompts)
end

-- ═══════════════════════════════════════════════════════════════
-- TAB: UI
-- ═══════════════════════════════════════════════════════════════
local uiContent = contentFrames["UI"]
makeLabel(uiContent, "UIController direct opens", 1)
makeInput(uiContent, "Toggle frame:", "frame name", 2, "", function(text)
    if not ok_ui or text == "" then return end
    local ok, err = pcall(function() UIController:Toggle(text) end)
    setStatus(ok and ("Toggle("..text..")") or ("err: "..tostring(err)))
end)
makeInput(uiContent, "Get+Show frame:", "frame name", 3, "", function(text)
    if not ok_ui or text == "" then return end
    local ok, err = pcall(function()
        local f = UIController:Get(text)
        if f and f.Show then f:Show() end
    end)
    setStatus(ok and ("Get("..text.."):Show()") or ("err: "..tostring(err)))
end)
makeButton(uiContent, "OpenForExit (any prompt)", 4, Color3.fromRGB(40, 90, 180)).MouseButton1Click:Connect(function()
    if not ok_ui then return end
    local p = allPrompts()[1]
    if p then
        local ok, err = pcall(function() UIController:OpenForExit(p) end)
        setStatus(ok and "OpenForExit fired" or ("err: "..tostring(err)))
    else setStatus("no prompts") end
end)
makeButton(uiContent, "Dump Constants.PC.FrameName", 5, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    if ok_const and Constants.PC then setStatus("PC.FrameName = "..tostring(Constants.PC.FrameName))
    else setStatus("Constants not loaded") end
end)

makeLabel(uiContent, "Tagged prompt openers", 6)
for _, entry in { {"ExitGarage", 7}, {"GaragePC", 8}, {"TradingHub", 9}, {"OPEN_UI", 10} } do
    local tag, order = entry[1], entry[2]
    makeButton(uiContent, "Fire "..tag.." prompt (first tagged)", order).MouseButton1Click:Connect(function()
        local t = CS:GetTagged(tag)
        if #t > 0 then triggerPrompt(t[1]) else setStatus("no "..tag.." tagged") end
    end)
end

-- ═══════════════════════════════════════════════════════════════
-- TAB: PLAYER
-- ═══════════════════════════════════════════════════════════════
local plContent = contentFrames["Player"]
makeInput(plContent, "WalkSpeed:", "16", 1, "16", function(t)
    local n = tonumber(t); if not n then return end
    State.Speed = n
    local h = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if h then h.WalkSpeed = n end
    setStatus("WS = "..n)
end)
makeInput(plContent, "JumpPower:", "50", 2, "50", function(t)
    local n = tonumber(t); if not n then return end
    State.Jump = n
    local h = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if h then h.JumpPower = n; h.UseJumpPower = true end
    setStatus("JP = "..n)
end)
makeInput(plContent, "HipHeight:", "2", 3, "2", function(t)
    local n = tonumber(t); if not n then return end
    local h = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if h then h.HipHeight = n end
    setStatus("HH = "..n)
end)
makeInput(plContent, "Gravity:", "196.2", 4, "196.2", function(t)
    local n = tonumber(t); if not n then return end
    WS.Gravity = n
    setStatus("gravity = "..n)
end)

-- Fly
makeToggle(plContent, "Fly", 5, false, function(on)
    State.Fly = on
    if on then
        local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        State.FlyBV = Instance.new("BodyVelocity")
        State.FlyBV.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        State.FlyBV.Velocity = Vector3.zero
        State.FlyBV.Parent = hrp
        State.FlyBG = Instance.new("BodyGyro")
        State.FlyBG.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
        State.FlyBG.P = 1000
        State.FlyBG.Parent = hrp
        State.FlyConn = RunService.Heartbeat:Connect(function()
            local h = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
            if not h or not State.FlyBV then return end
            local mv = Vector3.zero
            local cam = Camera.CFrame
            if UIS:IsKeyDown(Enum.KeyCode.W) then mv = mv + cam.LookVector end
            if UIS:IsKeyDown(Enum.KeyCode.S) then mv = mv - cam.LookVector end
            if UIS:IsKeyDown(Enum.KeyCode.A) then mv = mv - cam.RightVector end
            if UIS:IsKeyDown(Enum.KeyCode.D) then mv = mv + cam.RightVector end
            if UIS:IsKeyDown(Enum.KeyCode.Space) then mv = mv + Vector3.new(0,1,0) end
            if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then mv = mv - Vector3.new(0,1,0) end
            State.FlyBV.Velocity = mv * 50
            State.FlyBG.CFrame = cam
        end)
        setStatus("fly on")
    else
        if State.FlyBV then State.FlyBV:Destroy(); State.FlyBV=nil end
        if State.FlyBG then State.FlyBG:Destroy(); State.FlyBG=nil end
        if State.FlyConn then State.FlyConn:Disconnect(); State.FlyConn=nil end
        setStatus("fly off")
    end
end)

-- Noclip
makeToggle(plContent, "Noclip", 6, false, function(on)
    State.Noclip = on
    if on and not State.NoclipConn then
        State.NoclipConn = RunService.Stepped:Connect(function()
            if not State.Noclip then return end
            local c = LP.Character
            if c then for _, p in c:GetDescendants() do
                if p:IsA("BasePart") then p.CanCollide = false end
            end end
        end)
        setStatus("noclip on")
    else
        setStatus("noclip off")
    end
end)

makeButton(plContent, "TP: forward 20 studs", 7, Color3.fromRGB(40, 90, 180)).MouseButton1Click:Connect(function()
    local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    if hrp then
        hrp.CFrame = CFrame.new(hrp.Position + Camera.CFrame.LookVector * 20 + Vector3.new(0, 3, 0))
        setStatus("tp forward")
    end
end)
makeButton(plContent, "TP: up 100 studs", 8, Color3.fromRGB(40, 90, 180)).MouseButton1Click:Connect(function()
    local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    if hrp then hrp.CFrame = hrp.CFrame + Vector3.new(0, 100, 0); setStatus("tp up") end
end)
makeButton(plContent, "Anti-Void (save from fall)", 9, Color3.fromRGB(60, 90, 60)).MouseButton1Click:Connect(function()
    if State.VoidConn then State.VoidConn:Disconnect() end
    State.VoidConn = RunService.Heartbeat:Connect(function()
        local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
        if hrp and hrp.Position.Y < -100 then
            hrp.CFrame = CFrame.new(0, 50, 0)
            setStatus("anti-void saved")
        end
    end)
    setStatus("anti-void on")
end)
makeButton(plContent, "Reset Character", 10, Color3.fromRGB(120, 60, 40)).MouseButton1Click:Connect(function()
    local h = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if h then h.Health = 0; setStatus("reset") end
end)

-- ═══════════════════════════════════════════════════════════════
-- TAB: TOOLS (Satchel/Backpack abuse)
-- ═══════════════════════════════════════════════════════════════
local toolsContent = contentFrames["Tools"]
makeLabel(toolsContent, "Backpack / Character tool control", 1)

makeButton(toolsContent, "List Backpack Tools", 2, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    local bp = LP:FindFirstChild("Backpack")
    if bp then
        local t = {}
        for _, c in bp:GetChildren() do if c:IsA("Tool") then t[#t+1] = c.Name end end
        setStatus("backpack: " .. (next(t) and table.concat(t, ", ") or "empty"))
    else setStatus("no Backpack") end
end)

makeButton(toolsContent, "Equip ALL Backpack Tools", 3, Color3.fromRGB(40, 90, 180)).MouseButton1Click:Connect(function()
    local bp = LP:FindFirstChild("Backpack")
    local char = LP.Character
    if not bp or not char then return end
    local h = char:FindFirstChildOfClass("Humanoid")
    if not h then return end
    local n = 0
    for _, c in bp:GetChildren() do
        if c:IsA("Tool") then
            pcall(function() h:EquipTool(c) end)
            n = n + 1
        end
    end
    setStatus("equipped " .. n)
end)

makeButton(toolsContent, "Unequip ALL Tools", 4, Color3.fromRGB(120, 60, 40)).MouseButton1Click:Connect(function()
    local h = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if h then pcall(function() h:UnequipTools() end); setStatus("unequipped all") end
end)

-- Force tool into slot by name
makeInput(toolsContent, "Equip by name:", "ToolName", 5, "", function(text)
    local bp = LP:FindFirstChild("Backpack")
    local char = LP.Character
    if not bp or not char or text == "" then return end
    local h = char:FindFirstChildOfClass("Humanoid")
    if not h then return end
    local tool = bp:FindFirstChild(text)
    if tool and tool:IsA("Tool") then
        pcall(function() h:EquipTool(tool) end)
        setStatus("equipped "..text)
    else
        setStatus("tool not in backpack: "..text)
    end
end)

-- Satchel / Backpack GUI force-toggle
makeButton(toolsContent, "Force-toggle Satchel Backpack", 6, Color3.fromRGB(60, 90, 60)).MouseButton1Click:Connect(function()
    local satchelOk, Satchel = pcall(require, Core:WaitForChild("Satchel"))
    if not satchelOk then setStatus("Satchel require failed"); return end
    if Satchel.OpenClose then pcall(function() Satchel.OpenClose() end); setStatus("Satchel.OpenClose fired")
    elseif Satchel.IsOpen ~= nil then
        Satchel.IsOpen = not Satchel.IsOpen
        setStatus("Satchel.IsOpen = "..tostring(Satchel.IsOpen))
    end
end)

-- Backpack ItemAdded / Empty BindableEvents
makeButton(toolsContent, "Fire BackpackEmpty event", 7, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    local bp = LP:FindFirstChild("Backpack")
    if bp then
        local ev = bp:FindFirstChild("BackpackEmpty")
        if ev then ev:Fire(); setStatus("BackpackEmpty fired") else setStatus("no BackpackEmpty") end
    end
end)

-- hotbar force-select via Humanoid
makeInput(toolsContent, "Hotbar equip #:", "1-9", 8, "", function(t)
    local n = tonumber(t)
    if not n then return end
    local char = LP.Character
    local h = char and char:FindFirstChildOfClass("Humanoid")
    if not h then return end
    -- press the number key
    pcall(function()
        UIS:GetPropertyChangedSignal("TouchEnabled") -- no-op
    end)
    local keycode = Enum.KeyCode[tostring(n) == "0" and "Zero" or
        ({"One","Two","Three","Four","Five","Six","Seven","Eight","Nine"})[n]]
    if keycode then
        pcall(function()
            local input = Instance.new("BindableEvent")
            -- try to select tool #n
            local bp = LP:FindFirstChild("Backpack")
            if not bp then return end
            local tools = {}
            for _, c in bp:GetChildren() do if c:IsA("Tool") then tools[#tools+1] = c end end
            local tool = tools[n]
            if tool then h:EquipTool(tool); setStatus("equipped tool #"..n.." "..tool.Name) end
        end)
    end
end)

-- ═══════════════════════════════════════════════════════════════
-- TAB: BYPASS
-- ═══════════════════════════════════════════════════════════════
local bContent = contentFrames["Bypass"]

makeLabel(bContent, "Cmdr", 1)
makeToggle(bContent, "Cmdr Console (Rank=999)", 2, false, function(on)
    LP:SetAttribute("Rank", on and 999 or 0)
    setStatus(on and "Rank=999 (UI only)" or "Rank=0")
end)
makeButton(bContent, "Dump CmdrClient methods", 3, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    local ok, c = pcall(require, RS:WaitForChild("CmdrClient"))
    if not ok then setStatus("CmdrClient require failed"); return end
    local keys = {}
    for k in c do keys[#keys+1] = tostring(k) end
    if #keys == 0 and getmetatable(c) then
        local mt = getmetatable(c)
        for k in mt.__index or {} do keys[#keys+1] = "__index."..tostring(k) end
    end
    setStatus("Cmdr keys: "..(#keys>0 and table.concat(keys,",") or "empty"))
end)

makeLabel(bContent, "PromptGate", 4)
makeButton(bContent, "Dump PromptGate state", 5, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    if not ok_gate then setStatus("PromptGate not loaded"); return end
    local lines = {}
    for tag in PromptGate._deniedTags or {} do lines[#lines+1] = "DENY:"..tag end
    for tag in PromptGate._destroyedTags or {} do lines[#lines+1] = "DEST:"..tag end
    for tag, attr in PromptGate._ownerGatedTags or {} do lines[#lines+1] = "OWNER:"..tag.." -> attr "..tostring(attr) end
    setStatus(#lines > 0 and table.concat(lines, " | ") or "PromptGate: empty")
end)
makeButton(bContent, "Clear All DenyPrompt_* attrs", 6, Color3.fromRGB(120, 60, 40)).MouseButton1Click:Connect(function()
    local n = 0
    for attr in LP:GetAttributes() do
        if attr:sub(1,11) == "DenyPrompt_" then
            local tag = attr:sub(12)
            if ok_gate then pcall(function() PromptGate:AllowTag(tag) end) end
            LP:SetAttribute(attr, false)
            n = n + 1
        end
    end
    setStatus("cleared "..n.." deny attrs")
end)
makeButton(bContent, "Clear All DestroyPrompt_* attrs", 7, Color3.fromRGB(120, 60, 40)).MouseButton1Click:Connect(function()
    local n = 0
    for attr in LP:GetAttributes() do
        if attr:sub(1,14) == "DestroyPrompt_" then
            LP:SetAttribute(attr, false)
            n = n + 1
        end
    end
    setStatus("cleared "..n.." destroy attrs")
end)
makeButton(bContent, "Allow All PromptGate Tags", 8, Color3.fromRGB(60, 90, 60)).MouseButton1Click:Connect(function()
    if not ok_gate then setStatus("PromptGate not loaded"); return end
    local n = 0
    for tag in PromptGate._deniedTags or {} do
        pcall(function() PromptGate:AllowTag(tag) end)
        n = n + 1
    end
    setStatus("allowed "..n.." tags")
end)

-- OWNERGATE bypass — client-side attribute spoof
makeButton(bContent, "Force OwnerGate Pass (spoof attr)", 9, Color3.fromRGB(60, 90, 60)).MouseButton1Click:Connect(function()
    if not ok_gate then setStatus("PromptGate not loaded"); return end
    local myId = LP.UserId
    local n = 0
    for tag, attr in PromptGate._ownerGatedTags or {} do
        for _, prompt in CS:GetTagged(tag) do
            -- walk ancestors and set attr to our UserId
            local p = prompt.Parent
            while p do
                if p:IsA("Model") or p:IsA("Folder") or p:IsA("BasePart") or p:IsA("Configuration") then
                    pcall(function() p:SetAttribute(attr, myId) end)
                end
                p = p.Parent
            end
            -- directly re-run the watch
            pcall(function()
                local resolved = prompt
                while resolved do
                    local v = resolved:GetAttribute(attr)
                    if type(v) == "number" then
                        prompt.Enabled = (v == myId)
                        break
                    end
                    resolved = resolved.Parent
                end
            end)
            n = n + 1
        end
    end
    setStatus("owner-spoofed "..n.." prompts")
end)

makeLabel(bContent, "Scanner hook + prompt force", 10)
makeToggle(bContent, "Hook ProximityScanner (force visible)", 11, false, function(on)
    if not ok_scan then setStatus("Scanner not loaded"); return end
    if on and not State.ScannerHooked then
        State.ScannerHooked = true
        local old = Scanner.Register
        Scanner.Register = function(self, target, options)
            if options then
                options.RequiresSight = false
                options.HideRadius = 1000
                options.ShowRadius = 1000
            end
            return old(self, target, options)
        end
        setStatus("Scanner hooked")
    elseif not on and State.ScannerHooked then
        -- can't easily unhook, note it
        setStatus("Scanner hook is one-way (session-persistent)")
    end
end)

makeButton(bContent, "Force-Enable All Prompts (local)", 12, Color3.fromRGB(60, 90, 60)).MouseButton1Click:Connect(function()
    local n = 0
    for _, p in allPrompts() do
        pcall(function()
            p.Enabled = true
            p.MaxActivationDistance = math.huge
            p.RequiresLineOfSight = false
            p.HoldDuration = 0
        end)
        n = n + 1
    end
    setStatus("enabled "..n.." locally")
end)

makeToggle(bContent, "Force Style = Default (local)", 13, false, function(on)
    State.StyleForce = on
    if on then
        local n = 0
        for _, p in allPrompts() do
            pcall(function()
                p.Style = Enum.ProximityPromptStyle.Default
            end)
            n = n + 1
        end
        setStatus("style->default on "..n.." prompts")
    end
end)

makeButton(bContent, "Set ClickablePrompt on all", 14, Color3.fromRGB(60, 90, 60)).MouseButton1Click:Connect(function()
    local n = 0
    for _, p in allPrompts() do pcall(function() p.ClickablePrompt = true end); n = n + 1 end
    setStatus("clickable "..n)
end)

makeButton(bContent, "Reset MouseLock BoundKeys to LeftControl", 15, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    -- reverse the archive's Controls hook
    pcall(function()
        local pm = LP.PlayerScripts:WaitForChild("PlayerModule", 5)
        local cm = pm and pm:WaitForChild("CameraModule", 5)
        local ml = cm and cm:WaitForChild("MouseLockController", 5)
        local bk = ml and ml:WaitForChild("BoundKeys", 5)
        if bk then bk.Value = "LeftControl"; setStatus("BoundKeys = LeftControl (archive default)") end
    end)
end)

makeLabel(bContent, "Net remote spam", 16)
makeButton(bContent, "Spam Net.ProximityPromptTriggered (all tags)", 17, Color3.fromRGB(120, 60, 40)).MouseButton1Click:Connect(function()
    if not ok_net or not Net.ProximityPromptTriggered then setStatus("Net missing"); return end
    local seen = {}
    local n = 0
    for _, p in allPrompts() do
        for _, tag in CS:GetTags(p) do
            if not seen[tag] then
                seen[tag] = true
                pcall(function() Net.ProximityPromptTriggered:Fire(tag, p) end)
                n = n + 1
            end
        end
    end
    setStatus("spam fired "..n.." tags")
end)

-- ═══════════════════════════════════════════════════════════════
-- TAB: DUMP
-- ═══════════════════════════════════════════════════════════════
local dContent = contentFrames["Dump"]
local infoBox = Instance.new("TextBox")
infoBox.Size = UDim2.new(1, 0, 0, 280)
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
infoBox.Parent = dContent
Instance.new("UICorner", infoBox).CornerRadius = UDim.new(0, 5)

local function dump(text) infoBox.Text = text; setStatus("dumped") end

makeButton(dContent, "Dump LocalPlayer Attributes", 1, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    local lines = { "== LocalPlayer attrs ==" }
    for k, v in LP:GetAttributes() do lines[#lines+1] = string.format("%s = %s", k, tostring(v)) end
    dump(table.concat(lines, "\n"))
end)

makeButton(dContent, "Dump Net keys", 2, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    if not ok_net then dump("Net missing") return end
    local lines = { "== Net ==" }
    for k, v in Net do lines[#lines+1] = tostring(k).."  ("..typeof(v)..")" end
    if #lines == 1 then
        local mt = getmetatable(Net)
        if mt and mt.__index then
            for k in mt.__index do lines[#lines+1] = "__index."..tostring(k) end
        end
    end
    dump(table.concat(lines, "\n"))
end)

makeButton(dContent, "Dump UIController keys", 3, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    if not ok_ui then dump("UIController missing") return end
    local lines = { "== UIController ==" }
    for k, v in UIController do lines[#lines+1] = tostring(k).." ("..typeof(v)..")" end
    local mt = getmetatable(UIController)
    if mt and mt.__index then
        for k in mt.__index do lines[#lines+1] = "__index."..tostring(k) end
    end
    dump(table.concat(lines, "\n"))
end)

makeButton(dContent, "Dump CollectionService tags", 4, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    local tags = CS:GetAllTags()
    table.sort(tags)
    local lines = { "== CS tags ("..#tags..") ==" }
    for _, t in tags do lines[#lines+1] = t .. "  ["..CS:GetTagged(t) and #CS:GetTagged(t) or 0 .."]" end
    dump(table.concat(lines, "\n"))
end)

makeButton(dContent, "Dump Handler modules", 5, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    local t = {}
    for n in handlerModules do t[#t+1] = n end
    table.sort(t)
    dump("== Handlers ==\n"..table.concat(t, "\n"))
end)

makeButton(dContent, "Dump PromptGate tables", 6, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    if not ok_gate then dump("PromptGate missing") return end
    local lines = { "== PromptGate ==" }
    for t in PromptGate._deniedTags or {} do lines[#lines+1] = "DENY:"..t end
    for t in PromptGate._destroyedTags or {} do lines[#lines+1] = "DEST:"..t end
    for t, a in PromptGate._ownerGatedTags or {} do lines[#lines+1] = "OWNER:"..t.." -> "..tostring(a) end
    dump(table.concat(lines, "\n"))
end)

makeButton(dContent, "Dump All Prompt tags + positions", 7, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    local lines = { "== Prompts ==" }
    for _, p in allPrompts() do
        local tags = CS:GetTags(p)
        local pos = getPromptPosition(p)
        lines[#lines+1] = string.format("%s  [%s]  @ %s",
            p.Name, #tags>0 and table.concat(tags,",") or "untagged",
            pos and string.format("%.0f,%.0f,%.0f", pos.X, pos.Y, pos.Z) or "?")
    end
    dump(table.concat(lines, "\n"))
end)

makeButton(dContent, "Dump Constants (all keys)", 8, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    if not ok_const then dump("Constants missing") return end
    local lines = { "== Constants ==" }
    local function walk(t, pre)
        if type(t) ~= "table" then return end
        for k, v in t do
            if type(v) == "table" then walk(v, pre..tostring(k)..".") 
            else lines[#lines+1] = pre..tostring(k).." = "..tostring(v) end
        end
    end
    walk(Constants, "")
    dump(table.concat(lines, "\n"))
end)

-- ═══════════════════════════════════════════════════════════════
-- TAB: HOTKEYS
-- ═══════════════════════════════════════════════════════════════
local hContent = contentFrames["Hotkeys"]
makeLabel(hContent, "Global hotkeys (work while GUI closed)", 1)
makeLabel(hContent, "RShift  — toggle this menu", 2)
makeLabel(hContent, "F1      — trigger nearest prompt", 3)
makeLabel(hContent, "F2      — TP to nearest prompt", 4)
makeLabel(hContent, "F3      — toggle Fly", 5)
makeLabel(hContent, "F4      — toggle Noclip", 6)
makeLabel(hContent, "F5      — Clear DenyPrompt_* attrs", 7)
makeLabel(hContent, "F6      — Force-Enable all prompts locally", 8)
makeLabel(hContent, "F7      — Open Cmdr console (Rank=999)", 9)

UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        gui.Enabled = not gui.Enabled
        return
    end

    -- F1: trigger nearest
    if input.KeyCode == Enum.KeyCode.F1 then
        local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
        if hrp then
            local best, bestD = nil, math.huge
            for _, p in allPrompts() do
                local pos = getPromptPosition(p)
                if pos then
                    local d = (pos - hrp.Position).Magnitude
                    if d < bestD then bestD = d; best = p end
                end
            end
            if best then triggerPrompt(best) end
        end
    end
    -- F2: TP nearest
    if input.KeyCode == Enum.KeyCode.F2 then
        local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
        if hrp then
            local best, bestD = nil, math.huge
            for _, p in allPrompts() do
                local pos = getPromptPosition(p)
                if pos then
                    local d = (pos - hrp.Position).Magnitude
                    if d < bestD then bestD = d; best = p end
                end
            end
            if best then teleportTo(getPromptPosition(best)) end
        end
    end
    -- F3: fly toggle
    if input.KeyCode == Enum.KeyCode.F3 then
        State.Fly = not State.Fly
        if State.Fly then
            local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
            if hrp then
                State.FlyBV = Instance.new("BodyVelocity")
                State.FlyBV.MaxForce = Vector3.new(1e5,1e5,1e5)
                State.FlyBV.Velocity = Vector3.zero
                State.FlyBV.Parent = hrp
                State.FlyBG = Instance.new("BodyGyro")
                State.FlyBG.MaxTorque = Vector3.new(1e5,1e5,1e5)
                State.FlyBG.P = 1000
                State.FlyBG.Parent = hrp
                State.FlyConn = RunService.Heartbeat:Connect(function()
                    local h = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
                    if not h or not State.FlyBV then return end
                    local mv = Vector3.zero; local cam = Camera.CFrame
                    if UIS:IsKeyDown(Enum.KeyCode.W) then mv = mv + cam.LookVector end
                    if UIS:IsKeyDown(Enum.KeyCode.S) then mv = mv - cam.LookVector end
                    if UIS:IsKeyDown(Enum.KeyCode.A) then mv = mv - cam.RightVector end
                    if UIS:IsKeyDown(Enum.KeyCode.D) then mv = mv + cam.RightVector end
                    if UIS:IsKeyDown(Enum.KeyCode.Space) then mv = mv + Vector3.new(0,1,0) end
                    if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then mv = mv - Vector3.new(0,1,0) end
                    State.FlyBV.Velocity = mv * 50
                    State.FlyBG.CFrame = cam
                end)
                setStatus("fly on (F3)")
            end
        else
            if State.FlyBV then State.FlyBV:Destroy(); State.FlyBV=nil end
            if State.FlyBG then State.FlyBG:Destroy(); State.FlyBG=nil end
            if State.FlyConn then State.FlyConn:Disconnect(); State.FlyConn=nil end
            setStatus("fly off (F3)")
        end
    end
    -- F4: noclip
    if input.KeyCode == Enum.KeyCode.F4 then
        State.Noclip = not State.Noclip
        if State.Noclip and not State.NoclipConn then
            State.NoclipConn = RunService.Stepped:Connect(function()
                if not State.Noclip then return end
                local c = LP.Character
                if c then for _, p in c:GetDescendants() do
                    if p:IsA("BasePart") then p.CanCollide = false end
                end end
            end)
        end
        setStatus("noclip "..(State.Noclip and "on" or "off"))
    end
    -- F5: clear deny attrs
    if input.KeyCode == Enum.KeyCode.F5 then
        local n = 0
        for attr in LP:GetAttributes() do
            if attr:sub(1,11) == "DenyPrompt_" then
                local tag = attr:sub(12)
                if ok_gate then pcall(function() PromptGate:AllowTag(tag) end) end
                LP:SetAttribute(attr, false)
                n = n + 1
            end
        end
        setStatus("F5 cleared "..n)
    end
    -- F6: force-enable all
    if input.KeyCode == Enum.KeyCode.F6 then
        for _, p in allPrompts() do pcall(function()
            p.Enabled = true; p.MaxActivationDistance = math.huge
            p.RequiresLineOfSight = false; p.HoldDuration = 0
        end) end
        setStatus("F6 enabled all")
    end
    -- F7: cmdr
    if input.KeyCode == Enum.KeyCode.F7 then
        LP:SetAttribute("Rank", 999)
        pcall(function()
            local c = require(RS:WaitForChild("CmdrClient"))
            if c.Toggle then c:Toggle() elseif c.Show then c:Show() end
        end)
        setStatus("F7 Cmdr toggle fired")
    end
end)

-- ═══════════════════════════════════════════════════════════════
-- ATTRIBUTE WATCHDOG
-- ═══════════════════════════════════════════════════════════════
local function startWatch()
    if State.WatchConn then State.WatchConn:Disconnect() end
    State.WatchConn = LP.AttributeChanged:Connect(function(attr)
        if attr:sub(1,11) == "DenyPrompt_" or attr:sub(1,14) == "DestroyPrompt_" then
            local v = LP:GetAttribute(attr)
            setStatus("ATTR "..attr.." = "..tostring(v))
        end
    end)
    setStatus("watchdog on")
end
makeToggle(bContent, "Attribute Watchdog", 18, false, function(on)
    State.WatchAttrs = on
    if on then startWatch()
    else if State.WatchConn then State.WatchConn:Disconnect(); State.WatchConn=nil end
    setStatus("watchdog off") end
end)

-- ═══════════════════════════════════════════════════════════════
-- BOOT
-- ═══════════════════════════════════════════════════════════════
switchTab("Prompts")
rebuildPromptList()
setStatus("loaded — RShift toggles  |  F1-F7 hotkeys live")
print(("[JunkCheatV2] handlers=%d net=%s scanner=%s gate=%s ui=%s const=%s"):format(
    (function() local n=0 for _ in handlerModules do n=n+1 end return n end)(),
    tostring(ok_net), tostring(ok_scan), tostring(ok_gate), tostring(ok_ui), tostring(ok_const)))
