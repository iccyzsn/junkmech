-- [[ Junk Mechanics | Auto-Farm Suite ]]
-- Target: [UPD] Junk Mechanics / PlaceId 70435795041539
-- Executor: Delta (works on others that expose require/game:GetService)
-- Flow: buy -> travel mechanic -> travel paint (rims) -> travel sell -> accept -> repeat
-- Toggle menu with RightShift

if not game:IsLoaded() then game.Loaded:Wait() end

local Players        = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")
local RunService     = game:GetService("RunService")
local Workspace      = game:GetService("Workspace")
local TweenService   = game:GetService("TweenService")
local VirtualUser    = game:GetService("VirtualUser")
local CoreGui        = game:GetService("CoreGui")

local LP   = Players.LocalPlayer
local RS   = ReplicatedStorage
local CS   = CollectionService
local UIS  = UserInputService
local WS   = Workspace

local function try(fn) local ok, e = pcall(fn); return ok, e end

-- ---------- MODULE RESOLUTION ----------
local Shared   = RS:WaitForChild("Shared", 15)
local Data     = Shared:WaitForChild("Data", 10)
local Net, ReplicaClient, ServerVehicle, JunkConstants, SellConstants, CarPartsData
do
    local ok, r
    ok, r = try(function() return require(Shared:WaitForChild("Net", 10)) end)
    Net = ok and r or {}
    ok, r = try(function() return require(Shared.Libs:WaitForChild("ReplicaClient", 10)) end)
    ReplicaClient = ok and r or nil
    ok, r = try(function() return require(RS.Client.Tools:WaitForChild("ServerVehicle", 10)) end)
    ServerVehicle = ok and r or nil
    ok, r = try(function() return require(Data.Junk:WaitForChild("Constants", 10)) end)
    JunkConstants = ok and r or nil
    ok, r = try(function() return require(Data.Sell:WaitForChild("Constants", 10)) end)
    SellConstants = ok and r or nil
    ok, r = try(function() return require(Data.CarParts:WaitForChild("Data", 10)) end)
    CarPartsData = ok and r or nil
end

-- ---------- LIVE STATE ----------
local State = {
    menuOpen       = true,
    autoFarm       = false,
    autoBuy        = false,
    autoSell       = false,
    autoNegotiate  = false,
    autoRims       = false,
    autoCarPaint   = false,    -- best-effort; needs paint remote open
    rimsColor      = Color3.fromRGB(255, 60, 60),
    walkSpeed      = 16,
    jumpPower      = 50,
    loopDelay      = 1.0,
    negotiateFirst = true,
}
local SellDeals = {}
local Status    = "idle"

-- ---------- REPLICA HOOK ----------
if ReplicaClient and SellConstants and SellConstants.ReplicaToken then
    try(function()
        ReplicaClient.OnNew(SellConstants.ReplicaToken, function(rep)
            local function ingest()
                if type(rep.Data.Deals) == "table" then
                    SellDeals = rep.Data.Deals
                end
            end
            ingest()
            rep:OnChange(function(action, path)
                if action == "Set" and type(path) == "table" and path[1] == "Deals" then
                    ingest()
                end
            end)
        end)
    end)
end

-- ---------- SCANNERS ----------
local function junkCars()
    local list, vehiclesFolder = {}, WS:FindFirstChild("Vehicles")
    local tag = JunkConstants and JunkConstants.JunkVehicleTag
    if tag then
        for _, v in CS:GetTagged(tag) do
            if v:IsA("Model") and v.Parent ~= vehiclesFolder then table.insert(list, v) end
        end
    end
    if #list == 0 then
        for _, v in WS:GetChildren() do
            if v:IsA("Model") and v ~= vehiclesFolder and v:FindFirstChildWhichIsA("ClickDetector", true) then
                table.insert(list, v)
            end
        end
    end
    return list
end

local function nearestByTag(tag)
    local char = LP.Character
    local origin = (char and char:FindFirstChild("HumanoidRootPart")) and char.HumanoidRootPart.Position or Vector3.zero
    local best, bestDist = nil, math.huge
    for _, v in CS:GetTagged(tag) do
        if v:IsA("BasePart") and v:IsDescendantOf(WS) then
            local d = (v.Position - origin).Magnitude
            if d < bestDist then best, bestDist = v, d end
        end
    end
    return best
end

local function paintShop()    return nearestByTag("PAINT_HITBOX") end
local function sellSpot()     return nearestByTag(SellConstants and SellConstants.HitboxTag or "SellHitbox") end
local function mechanicZone() return nearestByTag("SellBound") or nearestByTag("SellerZone") or nearestByTag("PAINT_HITBOX") end

-- ---------- ACTIONS ----------
local function tpTo(pos)
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end
    hrp.CFrame = CFrame.new(pos + Vector3.new(0, 6, 0))
    return true
end

local function buyCar(car)
    if not (ServerVehicle and Net.JunkBuyRequested) then return false end
    local ok, sv = pcall(ServerVehicle.Of, car)
    if not ok or not sv then return false end
    return (try(function() Net.JunkBuyRequested:Fire(sv) end))
end

local function fireAccept(dealerId)
    if not (SellConstants and Net.RequestSellDecision) then return false end
    return (try(function() Net.RequestSellDecision:Fire(dealerId, SellConstants.Actions.Accept) end))
end

local function fireNegotiate(dealerId)
    if not (SellConstants and Net.RequestSellDecision) then return false end
    return (try(function() Net.RequestSellDecision:Fire(dealerId, SellConstants.Actions.Negotiate) end))
end

local function fireRimsPaint(color)
    if not Net.ApplyRimPaintRequested then return false end
    return (try(function() Net.ApplyRimPaintRequested:Fire(color.R, color.G, color.B) end))
end

local function applySpeed()
    local char = LP.Character
    local hum  = char and char:FindFirstChildOfClass("Humanoid")
    if hum then
        hum.WalkSpeed = State.walkSpeed
        hum.JumpPower = State.jumpPower
        hum.UseJumpPower = true
    end
end

-- ---------- AUTO FARM LOOP ----------
local Farm = { phase = "idle", timer = 0, target = nil }

local function stepFarm(dt)
    if not State.autoFarm then
        if Farm.phase ~= "idle" then Status = "idle" end
        Farm.phase, Farm.target = "idle", nil
        return
    end
    Farm.timer = Farm.timer - dt

    if Farm.phase == "idle" then
        if Farm.timer <= 0 then
            local cars = junkCars()
            if #cars > 0 then
                Farm.target = cars[1]
                Status = "buying"
                Farm.phase, Farm.timer = "buy", 0
            else
                Status = "no cars in range"
                Farm.timer = State.loopDelay
            end
        end

    elseif Farm.phase == "buy" then
        if Farm.target and Farm.target.Parent then buyCar(Farm.target) end
        Status = "travelling to mechanic"
        Farm.phase, Farm.timer = "to_mech", 2.5

    elseif Farm.phase == "to_mech" then
        local z = mechanicZone()
        if z then tpTo(z.Position) end
        Status = "at mechanic (repair manual)"
        Farm.phase, Farm.timer = "to_paint", 3

    elseif Farm.phase == "to_paint" then
        local p = paintShop()
        if p then tpTo(p.Position) end
        Status = "at paint shop"
        Farm.phase, Farm.timer = "paint", 2

    elseif Farm.phase == "paint" then
        if State.autoRims then fireRimsPaint(State.rimsColor) end
        Status = "travelling to sell"
        Farm.phase, Farm.timer = "to_sell", 1.5

    elseif Farm.phase == "to_sell" then
        local s = sellSpot()
        if s then tpTo(s.Position) end
        Status = "waiting for offer"
        Farm.phase, Farm.timer = "sell", 6

    elseif Farm.phase == "sell" then
        local any = false
        for id in pairs(SellDeals) do
            any = true
            if State.negotiateFirst then
                fireNegotiate(id); task.wait(0.4)
            end
            fireAccept(id)
            break
        end
        if any then
            Status = "sold"
        else
            Status = "no offer arrived"
        end
        Farm.phase, Farm.timer = "idle", State.loopDelay
    end
end

RunService.Heartbeat:Connect(function(dt) stepFarm(dt) end)

-- ---------- STANDALONE TOGGLES ----------
local function tickAutoBuy()
    if not State.autoBuy then return end
    local cars = junkCars()
    if #cars > 0 then buyCar(cars[1]) end
end
local function tickAutoSell()
    if not State.autoSell then return end
    for id in pairs(SellDeals) do
        if State.negotiateFirst then fireNegotiate(id); task.wait(0.3) end
        fireAccept(id)
        break
    end
end
task.spawn(function()
    while true do
        task.wait(1)
        tickAutoBuy()
        tickAutoSell()
    end
end)

-- ---------- COMMAND BAR ----------
local Commands = {}
local function cmd(desc, fn) table.insert(Commands, {desc=desc, fn=fn}) end
local function out(msg) if UI and UI.console then UI.log(msg) else print("[JunkFarm] "..msg) end end

cmd("help", function() for _, c in Commands do print("  "..c.desc) end end)
cmd("tp junk",     function() local c = junkCars()[1]; if c then local p = c.PrimaryPart or c:FindFirstChildWhichIsA("BasePart", true); if p then tpTo(p.Position) end end end)
cmd("tp sell",     function() local s = sellSpot(); if s then tpTo(s.Position) end end)
cmd("tp paint",    function() local s = paintShop(); if s then tpTo(s.Position) end end)
cmd("tp mech",     function() local s = mechanicZone(); if s then tpTo(s.Position) end end)
cmd("buy",         function() local c = junkCars()[1]; if c then buyCar(c) end end)
cmd("sell",        function() for id in pairs(SellDeals) do fireAccept(id); break end end)
cmd("negotiate",   function() for id in pairs(SellDeals) do fireNegotiate(id); break end end)
cmd("farm on",     function() State.autoFarm = true; Status = "armed" end)
cmd("farm off",    function() State.autoFarm = false; Status = "idle" end)
cmd("speed",       function(n) State.walkSpeed = tonumber(n) or 16; applySpeed() end)
cmd("jump",        function(n) State.jumpPower = tonumber(n) or 50; applySpeed() end)
cmd("rims",        function(r,g,b) State.rimsColor = Color3.fromRGB(tonumber(r) or 255, tonumber(g) or 60, tonumber(b) or 60) end)
cmd("reset",       function() local c = LP.Character; if c then c:BreakJoints() end end)

local function parseCommand(text)
    local parts = {}
    for w in text:gmatch("%S+") do table.insert(parts, w) end
    if #parts == 0 then return end
    local sub = table.remove(parts, 1):lower()
    local verb = sub
    if parts[1] and (parts[1] == "on" or parts[1] == "off") then
        sub = sub.." "..table.remove(parts, 1)
    elseif parts[1] then
        local maybe = sub.." "..parts[1]
        for _, c in Commands do if c.desc == maybe then sub = maybe; table.remove(parts, 1); break end end
    end
    for _, c in Commands do
        if c.desc == sub then
            try(function() c.fn(table.unpack(parts)) end)
            return
        end
    end
    out("unknown: "..verb)
end

-- ---------- UI ----------
local UI = {}
local palette = {
    bg     = Color3.fromRGB(18, 18, 22),
    panel  = Color3.fromRGB(26, 26, 32),
    line   = Color3.fromRGB(45, 45, 55),
    text   = Color3.fromRGB(230, 230, 235),
    mute   = Color3.fromRGB(140, 140, 150),
    accent = Color3.fromRGB(255, 70, 70),
    green  = Color3.fromRGB(90, 220, 130),
}

local screen = Instance.new("ScreenGui")
screen.Name = "JunkFarm"
screen.ResetOnSpawn = false
screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
pcall(function() screen.Parent = CoreGui end)
if not screen.Parent then screen.Parent = LP:WaitForChild("PlayerGui") end

local win = Instance.new("Frame")
win.Name = "Main"
win.Size = UDim2.new(0, 540, 0, 380)
win.Position = UDim2.new(0, 40, 0, 60)
win.BackgroundColor3 = palette.bg
win.BorderSizePixel = 0
win.Active = true
win.Draggable = true
win.ClipsDescendants = true
win.Parent = screen
Instance.new("UICorner", win).CornerRadius = UDim.new(0, 8)
local stroke = Instance.new("UIStroke", win); stroke.Color = palette.line; stroke.Thickness = 1

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 32)
title.BackgroundColor3 = palette.panel
title.BorderSizePixel = 0
title.Text = "  Junk Mechanics — Auto-Farm"
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.TextColor3 = palette.text
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = win
Instance.new("UICorner", title).CornerRadius = UDim.new(0, 8)

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -20, 0, 18)
status.Position = UDim2.new(0, 12, 0, 34)
status.BackgroundTransparency = 1
status.Text = "status: idle"
status.Font = Enum.Font.Code
status.TextSize = 12
status.TextColor3 = palette.mute
status.TextXAlignment = Enum.TextXAlignment.Left
status.Parent = win

local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -24, 0, 28)
tabBar.Position = UDim2.new(0, 12, 0, 58)
tabBar.BackgroundTransparency = 1
tabBar.Parent = win
local tabLayout = Instance.new("UIListLayout", tabBar)
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 4)

local pages = Instance.new("Frame")
pages.Size = UDim2.new(1, -24, 1, -170)
pages.Position = UDim2.new(0, 12, 0, 92)
pages.BackgroundColor3 = palette.panel
pages.BorderSizePixel = 0
pages.Parent = win
Instance.new("UICorner", pages).CornerRadius = UDim.new(0, 6)

local currentPage
local function page(name)
    local f = Instance.new("ScrollingFrame")
    f.Size = UDim2.new(1, -16, 1, -16)
    f.Position = UDim2.new(0, 8, 0, 8)
    f.BackgroundTransparency = 1
    f.BorderSizePixel = 0
    f.ScrollBarThickness = 4
    f.CanvasSize = UDim2.new(0, 0, 0, 0)
    f.AutomaticCanvasSize = Enum.AutomaticSize.Y
    f.Name = name
    f.Visible = false
    f.Parent = pages
    local list = Instance.new("UIListLayout", f)
    list.Padding = UDim.new(0, 6)
    return f
end

local pMain  = page("Main")
local pTele  = page("Teleport")
local pSet   = page("Settings")
local pCmd   = page("Console")
currentPage  = pMain
pMain.Visible = true

local function setPage(f)
    currentPage.Visible = false
    f.Visible = true
    currentPage = f
end

local function tab(name, f)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, 76, 1, 0)
    b.BackgroundColor3 = palette.bg
    b.BorderSizePixel = 0
    b.Font = Enum.Font.Gotham
    b.TextSize = 12
    b.TextColor3 = palette.text
    b.Text = name
    b.Parent = tabBar
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
    b.MouseButton1Click:Connect(function()
        for _, c in tabBar:GetChildren() do
            if c:IsA("TextButton") then c.BackgroundColor3 = palette.bg end
        end
        b.BackgroundColor3 = palette.accent
        setPage(f)
    end)
    if name == "Main" then b.BackgroundColor3 = palette.accent end
end

local function row(parent, label, onToggle)
    local r = Instance.new("Frame")
    r.Size = UDim2.new(1, -8, 0, 30)
    r.BackgroundTransparency = 1
    r.Parent = parent

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -70, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 13
    lbl.TextColor3 = palette.text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text = label
    lbl.Parent = r

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 56, 0, 22)
    btn.Position = UDim2.new(1, -56, 0.5, -11)
    btn.BackgroundColor3 = palette.bg
    btn.BorderSizePixel = 0
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 11
    btn.TextColor3 = palette.mute
    btn.Text = "OFF"
    btn.Parent = r
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)

    btn.MouseButton1Click:Connect(function()
        local nextState = not (btn.Text == "ON")
        btn.Text = nextState and "ON" or "OFF"
        btn.BackgroundColor3 = nextState and palette.accent or palette.bg
        btn.TextColor3 = nextState and Color3.new(1,1,1) or palette.mute
        if onToggle then onToggle(nextState) end
    end)
    return btn
end

local function slider(parent, label, min, max, default, onChange)
    local r = Instance.new("Frame")
    r.Size = UDim2.new(1, -8, 0, 44)
    r.BackgroundTransparency = 1
    r.Parent = parent

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 0, 16)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 12
    lbl.TextColor3 = palette.text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text = label..": "..tostring(default)
    lbl.Parent = r

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -8, 0, 6)
    track.Position = UDim2.new(0, 4, 0, 28)
    track.BackgroundColor3 = palette.bg
    track.BorderSizePixel = 0
    track.Parent = r
    Instance.new("UICorner", track).CornerRadius = UDim.new(0, 3)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new((default-min)/(max-min), 0, 1, 0)
    fill.BackgroundColor3 = palette.accent
    fill.BorderSizePixel = 0
    fill.Parent = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 3)

    local knob = Instance.new("TextButton")
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.Position = UDim2.new(fill.Size.X.Scale, 7, 0.5, -7)
    knob.BackgroundColor3 = Color3.new(1,1,1)
    knob.BorderSizePixel = 0
    knob.Text = ""
    knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local dragging = false
    local function resolve(x)
        local rel = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local val = math.floor(min + (max-min)*rel + 0.5)
        fill.Size = UDim2.new(rel, 0, 1, 0)
        knob.Position = UDim2.new(rel, 7, 0.5, -7)
        lbl.Text = label..": "..tostring(val)
        onChange(val)
    end
    knob.MouseButton1Down:Connect(function() dragging = true end)
    track.InputBegan:Connect(function(input) if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = true; resolve(input.Position.X) end end)
    UIS.InputChanged:Connect(function(input) if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then resolve(input.Position.X) end end)
    UIS.InputEnded:Connect(function(input) if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end end)
end

local function actionBtn(parent, label, cb)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -8, 0, 28)
    b.BackgroundColor3 = palette.bg
    b.BorderSizePixel = 0
    b.Font = Enum.Font.Gotham
    b.TextSize = 12
    b.TextColor3 = palette.text
    b.Text = label
    b.Parent = parent
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
    b.MouseButton1Click:Connect(cb)
    return b
end

-- Main tab
row(pMain, "Auto-Farm (full loop)", function(v) State.autoFarm = v end)
row(pMain, "Auto-Buy (independent)", function(v) State.autoBuy = v end)
row(pMain, "Auto-Sell (independent)", function(v) State.autoSell = v end)
row(pMain, "Negotiate Before Accept", function(v) State.negotiateFirst = v); State.negotiateFirst = false
row(pMain, "Auto Rims Paint", function(v) State.autoRims = v end)
slider(pMain, "Loop Delay (s)", 1, 10, 1, function(v) State.loopDelay = v end)

-- Teleport
actionBtn(pTele, "TP → Nearest Junk Car", function() local c = junkCars()[1]; if c then local p = c.PrimaryPart or c:FindFirstChildWhichIsA("BasePart", true); if p then tpTo(p.Position) end end end)
actionBtn(pTele, "TP → Mechanic",       function() local s = mechanicZone(); if s then tpTo(s.Position) end end)
actionBtn(pTele, "TP → Paint Shop",     function() local s = paintShop(); if s then tpTo(s.Position) end end)
actionBtn(pTele, "TP → Sell Spot",      function() local s = sellSpot(); if s then tpTo(s.Position) end end)

-- Settings
slider(pSet, "Walk Speed", 16, 200, 16, function(v) State.walkSpeed = v; applySpeed() end)
slider(pSet, "Jump Power", 50, 200, 50, function(v) State.jumpPower = v; applySpeed() end)
actionBtn(pSet, "Apply Player Speed/Jump", applySpeed)
actionBtn(pSet, "Reset Character", function() local c = LP.Character; if c then c:BreakJoints() end end)

-- Console
local consoleOut = Instance.new("ScrollingFrame")
consoleOut.Size = UDim2.new(1, -8, 1, -70)
consoleOut.BackgroundColor3 = palette.bg
consoleOut.BorderSizePixel = 0
consoleOut.ScrollBarThickness = 4
consoleOut.AutomaticCanvasSize = Enum.AutomaticSize.Y
consoleOut.CanvasSize = UDim2.new(0, 0, 0, 0)
consoleOut.Parent = pCmd
Instance.new("UICorner", consoleOut).CornerRadius = UDim.new(0, 4)
local log = Instance.new("TextLabel")
log.Size = UDim2.new(1, -8, 0, 0)
log.Position = UDim2.new(0, 4, 0, 4)
log.BackgroundTransparency = 1
log.Font = Enum.Font.Code
log.TextSize = 12
log.TextColor3 = palette.text
log.TextXAlignment = Enum.TextXAlignment.Left
log.TextYAlignment = Enum.TextYAlignment.Top
log.TextWrapped = true
log.AutomaticSize = Enum.AutomaticSize.Y
log.Text = ""
log.Parent = consoleOut

local logBuf = {}
function UI.log(msg)
    table.insert(logBuf, msg)
    if #logBuf > 40 then table.remove(logBuf, 1) end
    log.Text = table.concat(logBuf, "\n")
end
UI.log("ready. type help in console.")

local cmdBox = Instance.new("TextBox")
cmdBox.Size = UDim2.new(1, -8, 0, 30)
cmdBox.Position = UDim2.new(0, 4, 1, -34)
cmdBox.BackgroundColor3 = palette.bg
cmdBox.BorderSizePixel = 0
cmdBox.PlaceholderText = "command… (help / farm on / tp sell / speed 50)"
cmdBox.Font = Enum.Font.Code
cmdBox.TextSize = 12
cmdBox.TextColor3 = palette.text
cmdBox.PlaceholderColor3 = palette.mute
cmdBox.Text = ""
cmdBox.ClearTextOnFocus = false
cmdBox.Parent = pCmd
Instance.new("UICorner", cmdBox).CornerRadius = UDim.new(0, 4)

cmdBox.FocusLost:Connect(function(enter)
    if enter and cmdBox.Text ~= "" then
        UI.log("> "..cmdBox.Text)
        parseCommand(cmdBox.Text)
        cmdBox.Text = ""
    end
end)

tab("Main", pMain)
tab("Teleport", pTele)
tab("Settings", pSet)
tab("Console", pCmd)

-- ---------- SHUTTER ----------
UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        State.menuOpen = not State.menuOpen
        win.Visible = State.menuOpen
    end
end)

-- Status ticker
task.spawn(function()
    while true do
        task.wait(0.25)
        if status then
            local any = State.autoFarm or State.autoBuy or State.autoSell
            status.Text = "status: "..(any and Status or "idle").."   |   deals: "..#(function() local t={} for k in pairs(SellDeals) do t[#t+1]=k end return t end)()
        end
    end
end)

-- Character re-bind
LP.CharacterAdded:Connect(function() task.wait(1); applySpeed() end)
if LP.Character then applySpeed() end

print("[JunkFarm] loaded. RightShift = menu.")
