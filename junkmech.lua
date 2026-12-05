-- Junk Mechanics | FIXED Full Cheat GUI + Network Sniffer
-- PlaceId: 70435795041539  |  LocalScript — executor

local Players       = game:GetService("Players")
local RS            = game:GetService("ReplicatedStorage")
local WS            = game:GetService("Workspace")
local CS            = game:GetService("CollectionService")
local UIS           = game:GetService("UserInputService")
local RunService    = game:GetService("RunService")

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

local State = {
    ESP=false, ESPConn=nil, ESPObjects={},
    Fly=false, FlyBV=nil, FlyBG=nil, FlyConn=nil,
    Noclip=false, NoclipConn=nil,
    AutoNearest=false, AutoNearestConn=nil,
    WatchAttrs=false, WatchConn=nil,
}

local genv = (getgenv and getgenv()) or _G
if genv.__JunkCheatGui then pcall(function() genv.__JunkCheatGui:Destroy() end) end

-- ═══════════════════════════════════════════════════════════════
-- GUI BUILD
-- ═══════════════════════════════════════════════════════════════
local gui = Instance.new("ScreenGui")
gui.Name = "JunkCheatV3"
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
title.Text = "JUNK MECHANICS // NETWORK BYPASS // RShift"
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
    statusLbl.Text = "> " .. msg
    task.delay(5, function()
        if statusLbl.Text == "> " .. msg then statusLbl.Text = "> ready" end
    end)
end

local tabs = { "Prompts", "Network", "UI", "Player", "Tools", "Bypass", "Dump" }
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
    content.Visible = false
    content.Parent = contentHost
    contentFrames[name] = content

    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 10); pad.PaddingRight = UDim.new(0, 10); pad.PaddingTop = UDim.new(0, 10)
    pad.Parent = content
    local list = Instance.new("UIListLayout")
    list.Padding = UDim.new(0, 6); list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Parent = content

    local function updateSize()
        task.defer(function()
            content.CanvasSize = UDim2.new(0, 0, 0, list.AbsoluteContentSize.Y + 20)
        end)
    end
    content.ChildAdded:Connect(updateSize)
    content.ChildRemoved:Connect(updateSize)
    updateSize()

    btn.MouseButton1Click:Connect(function() switchTab(name) end)
end

-- ═══════════════════════════════════════════════════════════════
-- WIDGETS
-- ═══════════════════════════════════════════════════════════════
local function makeButton(parent, text, order, color, height)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -6, 0, height or 32)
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
    local b = makeButton(parent, "", order)
    local function refresh()
        b.Text = text .. ": " .. (state and "ON" or "OFF")
        b.BackgroundColor3 = state and Color3.fromRGB(40, 110, 60) or Color3.fromRGB(35, 45, 60)
    end
    refresh()
    b.MouseButton1Click:Connect(function()
        state = not state
        refresh()
        if cb then task.spawn(cb, state) end
    end)
    return b
end

local function makeInput(parent, label, placeholder, order, default, onApply)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -6, 0, 32)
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
    apply.Size = UDim2.fromOffset(50, 32)
    apply.Position = UDim2.new(1, -52, 0, 0)
    apply.BackgroundColor3 = Color3.fromRGB(40, 90, 180)
    apply.Text = "SET"
    apply.Font = Enum.Font.GothamBold
    apply.TextSize = 11
    apply.TextColor3 = Color3.new(1, 1, 1)
    apply.BorderSizePixel = 0
    apply.Parent = row
    Instance.new("UICorner", apply).CornerRadius = UDim.new(0, 5)
    apply.MouseButton1Click:Connect(function() task.spawn(onApply, box.Text) end)
    return box
end

local function makeLabel(parent, text, order, color)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, -6, 0, 20)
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
-- UTILS
-- ═══════════════════════════════════════════════════════════════
local function allPrompts()
    local t = {}
    for _, d in WS:GetDescendants() do
        if d:IsA("ProximityPrompt") then t[#t+1] = d end
    end
    return t
end

local function getPromptPosition(prompt)
    local ok, wp = pcall(function() return prompt.WorldPosition end)
    if ok and wp then return wp end
    local p = prompt.Parent
    while p and not p:IsA("BasePart") do p = p.Parent end
    if p and p:IsA("BasePart") then return p.Position end
    return Vector3.new(0,0,0)
end

-- SNAP TP TRIGGER
local function triggerPromptSnap(prompt)
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    
    local oldCFrame = hrp.CFrame
    local targetPos = getPromptPosition(prompt)
    
    -- Teleport to prompt
    hrp.CFrame = CFrame.new(targetPos + Vector3.new(0, 3, 0))
    task.wait(0.1) -- let client/server catch up
    
    -- Fire it
    local tags = CS:GetTags(prompt)
    if #tags == 0 then
        pcall(function()
            local d, l = prompt.MaxActivationDistance, prompt.RequiresLineOfSight
            prompt.MaxActivationDistance = math.huge; prompt.RequiresLineOfSight = false
            prompt:InputHoldBegin(); task.wait(0.05); prompt:InputHoldEnd()
            prompt.MaxActivationDistance = d; prompt.RequiresLineOfSight = l
        end)
    else
        for _, tag in tags do
            local h = handlerModules[tag]
            if h then
                pcall(h.OnTriggered, prompt)
            elseif ok_net and Net.ProximityPromptTriggered then
                pcall(function() Net.ProximityPromptTriggered:Fire(tag, prompt) end)
            end
        end
    end
    
    task.wait(0.2)
    -- Teleport back
    hrp.CFrame = oldCFrame
    setStatus("Snap-Triggered: " .. prompt.Name)
end

-- ═══════════════════════════════════════════════════════════════
-- TAB: PROMPTS
-- ═══════════════════════════════════════════════════════════════
local pContent = contentFrames["Prompts"]

makeToggle(pContent, "Auto-Trigger Nearest (1s)", 1, false, function(on)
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
                        local d = (getPromptPosition(p) - hrp.Position).Magnitude
                        if d < bestD then bestD = d; best = p end
                    end
                    if best and bestD < 10 then -- Only auto if close
                        pcall(function()
                            best:InputHoldBegin(); task.wait(0.05); best:InputHoldEnd()
                        end)
                    end
                end
            end
        end)
        setStatus("auto-nearest on")
    end
end)

local promptList = Instance.new("Frame")
promptList.Size = UDim2.new(1, -6, 0, 0)
promptList.BackgroundTransparency = 1
promptList.LayoutOrder = 2
promptList.Parent = pContent
local promptListLayout = Instance.new("UIListLayout")
promptListLayout.Padding = UDim.new(0, 4)
promptListLayout.Parent = promptList
promptList.ChildAdded:Connect(function()
    task.defer(function()
        promptList.Size = UDim2.new(1, -6, 0, promptListLayout.AbsoluteContentSize.Y)
        pContent.CanvasSize = UDim2.new(0, 0, 0, pContent:FindFirstChildOfClass("UIListLayout").AbsoluteContentSize.Y + 20)
    end)
end)

local function rebuildPromptList()
    for _, c in promptList:GetChildren() do if c:IsA("Frame") then c:Destroy() end end
    local prompts = allPrompts()
    local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    local hp = hrp and hrp.Position or Vector3.new(0,0,0)
    
    pcall(function()
        table.sort(prompts, function(a, b)
            return (getPromptPosition(a) - hp).Magnitude < (getPromptPosition(b) - hp).Magnitude
        end)
    end)

    for _, prompt in prompts do
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 34)
        row.BackgroundColor3 = Color3.fromRGB(24, 28, 34)
        row.BorderSizePixel = 0
        row.Parent = promptList
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)
        
        local tags = CS:GetTags(prompt)
        local ts = #tags > 0 and table.concat(tags, ",") or "—"
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -170, 1, 0)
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
            b.Size = UDim2.fromOffset(46, 24)
            b.Position = UDim2.new(1, xoff, 0.5, -12)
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
        
        mkbtn("SNAP", -160, Color3.fromRGB(200, 120, 40), function() task.spawn(function() triggerPromptSnap(prompt) end) end)
        mkbtn("TP",  -110, Color3.fromRGB(40, 90, 180),  function() 
            local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
            if hrp then hrp.CFrame = CFrame.new(getPromptPosition(prompt) + Vector3.new(0,3,0)) end
        end)
        mkbtn("FIRE", -60,  Color3.fromRGB(120, 60, 40),  function() 
            local tags = CS:GetTags(prompt)
            if #tags == 0 then
                pcall(function() prompt:InputHoldBegin(); task.wait(0.05); prompt:InputHoldEnd() end)
            else
                for _, tag in tags do
                    if handlerModules[tag] then pcall(handlerModules[tag].OnTriggered, prompt)
                    elseif ok_net and Net.ProximityPromptTriggered then pcall(function() Net.ProximityPromptTriggered:Fire(tag, prompt) end) end
                end
            end
        end)
    end
    setStatus("list: " .. #prompts)
end

makeButton(pContent, "Refresh Prompt List", 3).MouseButton1Click:Connect(rebuildPromptList)

-- ═══════════════════════════════════════════════════════════════
-- TAB: NETWORK (Sniffer)
-- ═══════════════════════════════════════════════════════════════
local nContent = contentFrames["Network"]
makeLabel(nContent, "Network Logger (Spy on Server calls)", 1)

local netLogBox = Instance.new("TextBox")
netLogBox.Size = UDim2.new(1, -6, 0, 200)
netLogBox.BackgroundColor3 = Color3.fromRGB(14, 16, 20)
netLogBox.Text = "-- waiting for remotes --"
netLogBox.Font = Enum.Font.Code
netLogBox.TextSize = 11
netLogBox.TextColor3 = Color3.fromRGB(160, 200, 255)
netLogBox.TextWrapped = true
netLogBox.TextXAlignment = Enum.TextXAlignment.Left
netLogBox.TextYAlignment = Enum.TextYAlignment.Top
netLogBox.ClearTextOnFocus = false
netLogBox.MultiLine = true
netLogBox.LayoutOrder = 2
netLogBox.Parent = nContent
Instance.new("UICorner", netLogBox).CornerRadius = UDim.new(0, 5)

local logCount = 0
local function addLog(txt)
    logCount = logCount + 1
    if logCount > 20 then
        logCount = 1
        netLogBox.Text = ""
    end
    netLogBox.Text = netLogBox.Text .. "\n" .. txt
end

-- Hook Namecall to catch :FireServer and :InvokeServer
local oldNamecall
oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
    local method = getnamecallmethod()
    if method == "FireServer" or method == "InvokeServer" then
        local args = {...}
        local argStr = ""
        for i, v in args do
            if i > 3 then argStr = argStr .. "..." break end
            argStr = argStr .. tostring(v) .. ", "
        end
        addLog(self.Name .. ":" .. method .. "(" .. argStr .. ")")
    end
    return oldNamecall(self, ...)
end)

makeToggle(nContent, "Log RemoteEvents", 3, true, function(on)
    if on then
        oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
            local method = getnamecallmethod()
            if method == "FireServer" or method == "InvokeServer" then
                local args = {...}
                local argStr = ""
                for i, v in args do
                    if i > 3 then argStr = argStr .. "..." break end
                    argStr = argStr .. tostring(v) .. ", "
                end
                addLog(self:GetFullName() .. ":" .. method .. "(" .. argStr .. ")")
            end
            return oldNamecall(self, ...)
        end)
    end
end)

makeButton(nContent, "Dump ALL Remotes in ReplicatedStorage", 4, Color3.fromRGB(60, 60, 90)).MouseButton1Click:Connect(function()
    local lines = { "== Remotes ==" }
    for _, v in RS:GetDescendants() do
        if v:IsA("RemoteEvent") or v:IsA("RemoteFunction") then
            lines[#lines+1] = v:GetFullName()
        end
    end
    netLogBox.Text = table.concat(lines, "\n")
    setStatus("dumped remotes")
end)

-- ═══════════════════════════════════════════════════════════════
-- TAB: UI
-- ═══════════════════════════════════════════════════════════════
local uiContent = contentFrames["UI"]
makeLabel(uiContent, "UIController direct opens", 1)
makeInput(uiContent, "Toggle frame:", "name", 2, "", function(text)
    if not ok_ui or text == "" then return end
    local ok, err = pcall(function() UIController:Toggle(text) end)
    setStatus(ok and ("Toggle("..text..")") or ("err: "..tostring(err)))
end)
makeInput(uiContent, "Get+Show frame:", "name", 3, "", function(text)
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

-- ═══════════════════════════════════════════════════════════════
-- TAB: PLAYER
-- ═══════════════════════════════════════════════════════════════
local plContent = contentFrames["Player"]
makeInput(plContent, "WalkSpeed:", "16", 1, "16", function(t)
    local n = tonumber(t); if not n then return end
    local h = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if h then h.WalkSpeed = n end
    setStatus("WS = "..n)
end)
makeInput(plContent, "JumpPower:", "50", 2, "50", function(t)
    local n = tonumber(t); if not n then return end
    local h = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if h then h.JumpPower = n; h.UseJumpPower = true end
    setStatus("JP = "..n)
end)

makeToggle(plContent, "Fly", 3, false, function(on)
    State.Fly = on
    if on then
        local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        State.FlyBV = Instance.new("BodyVelocity")
        State.FlyBV.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        State.FlyBV.Velocity = Vector3.new(0,0,0)
        State.FlyBV.Parent = hrp
        State.FlyBG = Instance.new("BodyGyro")
        State.FlyBG.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
        State.FlyBG.P = 1000
        State.FlyBG.Parent = hrp
        State.FlyConn = RunService.Heartbeat:Connect(function()
            local h = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
            if not h or not State.FlyBV then return end
            local mv = Vector3.new(0,0,0)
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

makeToggle(plContent, "Noclip", 4, false, function(on)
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

-- ═══════════════════════════════════════════════════════════════
-- TAB: TOOLS
-- ═══════════════════════════════════════════════════════════════
local toolsContent = contentFrames["Tools"]
makeLabel(toolsContent, "Backpack / Character tool control", 1)

makeButton(toolsContent, "Equip ALL Backpack Tools", 2, Color3.fromRGB(40, 90, 180)).MouseButton1Click:Connect(function()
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

makeButton(toolsContent, "Unequip ALL Tools", 3, Color3.fromRGB(120, 60, 40)).MouseButton1Click:Connect(function()
    local h = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if h then pcall(function() h:UnequipTools() end); setStatus("unequipped all") end
end)

-- ═══════════════════════════════════════════════════════════════
-- TAB: BYPASS
-- ═══════════════════════════════════════════════════════════════
local bContent = contentFrames["Bypass"]

makeLabel(bContent, "PromptGate & Cmdr", 1)
makeToggle(bContent, "Cmdr Console (Rank=999)", 2, false, function(on)
    LP:SetAttribute("Rank", on and 999 or 0)
    setStatus(on and "Rank=999 (UI only)" or "Rank=0")
end)
makeButton(bContent, "Clear All DenyPrompt_* attrs", 3, Color3.fromRGB(120, 60, 40)).MouseButton1Click:Connect(function()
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
makeButton(bContent, "Force-Enable All Prompts (local)", 4, Color3.fromRGB(60, 90, 60)).MouseButton1Click:Connect(function()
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

-- ═══════════════════════════════════════════════════════════════
-- TAB: DUMP
-- ═══════════════════════════════════════════════════════════════
local dContent = contentFrames["Dump"]
local infoBox = Instance.new("TextBox")
infoBox.Size = UDim2.new(1, -6, 0, 280)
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

-- ═══════════════════════════════════════════════════════════════
-- BOOT
-- ═══════════════════════════════════════════════════════════════
switchTab("Prompts")
task.spawn(rebuildPromptList)
setStatus("loaded — RShift toggles menu")
