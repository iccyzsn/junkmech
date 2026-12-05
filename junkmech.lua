-- language: Luau, file: auction_reveal.lua, runtime: Roblox client (Delta/executor), target: Junk Mechanics auction garages

local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local CollectionService  = game:GetService("CollectionService")
local Workspace          = game:GetService("Workspace")
local RunService         = game:GetService("RunService")
local LP                 = Players.LocalPlayer

-- ============================================================
-- CONFIG
-- ============================================================
local CFG = {
    ShowUnknown          = true,    -- draw panel on garages with nothing readable
    MaxScanDistance      = 300,     -- studs; how far to look for a VehicleView near a garage
    StudsOffset          = Vector3.new(0, 10, 0),
    DumpStructure        = false,   -- console-print every child of every garage once (turn on to learn the layout)
    LogRemotes           = true,    -- log suspected buy/auction remote traffic
    RemoteNameFilters    = { "auction", "garage", "buy", "purchase", "roll", "reward", "car", "vehicle" },
}

-- ============================================================
-- MODULES
-- ============================================================
local Shared    = ReplicatedStorage:WaitForChild("Shared")
local Data      = Shared:WaitForChild("Data")
local Auctions  = Data:WaitForChild("Auctions")
local Config    = require(Auctions:WaitForChild("Config"))
local VehiclesData = require(Data:WaitForChild("Vehicles"):WaitForChild("Data"))

local PROMPT_TAG    = Config.World.PromptTag               -- "GaragePrompt"
local GARAGE_NAME   = Config.World.GarageName              -- "Garage"
local CURTAIN_NAME  = Config.World.GatePartName            -- "Curtain"
local MODELS_FOLDER = Config.Display.ModelsFolderName      -- "Models"
local CARSPAWN_TAG  = Config.World.VehicleSpawnAttachmentTag -- "auction_carspawn"
local ATTACH_TAG    = Config.World.RewardAttachmentTag     -- "REWARD_ATT"
local REWARD_ATT_NAMES = Config.World.RewardAttachmentNames -- {RewardAtt=true, REWARD_ATT=true}

-- ============================================================
-- NAME INDEX: vehicle key + display name -> canonical record
-- ============================================================
local byKey, byDisplay = {}, {}
for key, vd in VehiclesData do
    byKey[key] = { key = key, display = vd.DisplayName or key, tier = vd.Tier or 0, price = vd.Price or 0 }
    if vd.DisplayName then
        byDisplay[vd.DisplayName:lower()] = { key = key, display = vd.DisplayName, tier = vd.Tier or 0, price = vd.Price or 0 }
    end
end

local function matchRewardName(name)
    if not name then return nil end
    local low = name:lower()
    if byKey[low] then return byKey[low] end
    if byDisplay[low] then return byDisplay[low] end
    -- substring fallback: reward model names are sometimes "<key>_Model" or "Reward_<key>"
    for k, rec in byKey do
        if low:find(k, 1, true) then return rec end
    end
    for disp, rec in byDisplay do
        if low:find(disp, 1, true) then return rec end
    end
    return nil
end

local MONEY_NAMES = { ["money"] = true, ["cash"] = true, ["$"] = true }
local XP_NAMES    = { ["xp"] = true, ["experience"] = true }

local function classifyModel(m)
    local name = m.Name
    local low = name:lower()
    if MONEY_NAMES[low] or (low:find("money") and not low:find("vehicle")) then
        return { kind = "Money", display = name }
    end
    if XP_NAMES[low] then
        return { kind = "XP", display = name }
    end
    local v = matchRewardName(name)
    if v then
        return { kind = "Vehicle", display = v.display, key = v.key, tier = v.tier, price = v.price }
    end
    -- some reward models are the vehicle model itself, name is an opaque handle; try tags/attributes
    local id = m:GetAttribute("VehicleName") or m:GetAttribute("VehicleId") or m:GetAttribute("Reward")
    if type(id) == "string" then
        local v2 = matchRewardName(id)
        if v2 then return { kind = "Vehicle", display = v2.display, key = v2.key, tier = v2.tier, price = v2.price } end
    end
    return nil
end

-- ============================================================
-- REWARD EXTRACTION FROM A GARAGE MODEL
-- Look order (highest confidence first):
--   1) REWARD_ATT attachment descendants  (Config says these hold the reward)
--   2) "Models" folder descendants        (Display.ModelsFolderName)
--   3) auction_carspawn part descendants  (vehicle spawn marker)
--   4) any BasePart/Model descendant whose name resolves
--   5) nearest Workspace.VehicleViews match within MaxScanDistance
-- ============================================================
local function findVehicleViewsContainer()
    return Workspace:FindFirstChild("VehicleViews")
end

local function nearestVehicleView(garage)
    local vv = findVehicleViewsContainer()
    if not vv then return nil end
    local anchor = garage.PrimaryPart or garage:FindFirstChildWhichIsA("BasePart", true)
    if not anchor then return nil end
    local best, bestD
    for _, m in vv:GetChildren() do
        if m:IsA("Model") or m:IsA("BasePart") then
            local pos = m:IsA("Model") and (m.PrimaryPart and m.PrimaryPart.Position or m:GetPivot().Position) or m.Position
            local d = (pos - anchor.Position).Magnitude
            if d <= CFG.MaxScanDistance and (not bestD or d < bestD) then
                bestD, best = d, m
            end
        end
    end
    if not best then return nil end
    local rec = classifyModel(best)
    if rec then
        rec.distance = bestD
        rec.source   = "VehicleViews nearest (" .. math.floor(bestD + 0.5) .. " studs)"
        return rec
    end
    return nil
end

local function readGarageReward(garage)
    -- 1) REWARD_ATT / RewardAtt attachments
    for _, d in garage:GetDescendants() do
        if REWARD_ATT_NAMES[d.Name] and (d:IsA("Attachment") or d:IsA("BasePart") or d:IsA("Model")) then
            for _, child in d:GetDescendants() do
                local rec = classifyModel(child)
                if rec then rec.source = "REWARD_ATT"; return rec end
            end
            -- the attachment's parent might itself be the reward
            local rec = classifyModel(d)
            if rec then rec.source = "REWARD_ATT"; return rec end
        end
    end
    -- 2) Models folder
    local models = garage:FindFirstChild(MODELS_FOLDER, true)
    if models then
        for _, c in models:GetDescendants() do
            local rec = classifyModel(c)
            if rec then rec.source = "Models folder"; return rec end
        end
    end
    -- 3) auction_carspawn
    for _, d in garage:GetDescendants() do
        if d:HasTag(CARSPAWN_TAG) then
            for _, c in d:GetDescendants() do
                local rec = classifyModel(c)
                if rec then rec.source = "auction_carspawn"; return rec end
            end
        end
    end
    -- 4) any descendant whose name resolves
    for _, c in garage:GetDescendants() do
        if (c:IsA("Model") or c:IsA("BasePart")) then
            local rec = classifyModel(c)
            if rec then rec.source = "named descendant"; return rec end
        end
    end
    -- 5) nearest VehicleView
    local vv = nearestVehicleView(garage)
    if vv then return vv end
    return nil
end

-- ============================================================
-- OVERLAY
-- ============================================================
local function shortName(s) return (s or "?"):sub(1, 22) end
local function tierColor(t)
    if t >= 5 then return Color3.fromRGB(255, 80, 80) end
    if t == 4 then return Color3.fromRGB(255, 140, 70) end
    if t == 3 then return Color3.fromRGB(255, 210, 90) end
    if t == 2 then return Color3.fromRGB(180, 220, 180) end
    return Color3.fromRGB(150, 150, 160)
end

local function renderOverlay(garage, reward, detectedVariant, promptText)
    local anchor = garage.PrimaryPart or garage:FindFirstChildWhichIsA("BasePart", true)
    if not anchor then return nil end

    local bb = Instance.new("BillboardGui")
    bb.Name = "DD_AuctionReveal"
    bb.Size = UDim2.new(0, 260, 0, 80)
    bb.StudsOffset = CFG.StudsOffset
    bb.AlwaysOnTop = true
    bb.MaxDistance = 400
    bb.Adornee = anchor
    bb.Parent = anchor

    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromScale(1, 1)
    frame.BackgroundColor3 = Color3.fromRGB(10, 10, 16)
    frame.BackgroundTransparency = 0.12
    frame.BorderSizePixel = 0
    frame.Parent = bb
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
    local st = Instance.new("UIStroke", frame)
    st.Color = reward and tierColor(reward.tier or 0) or Color3.fromRGB(90, 90, 100)
    st.Thickness = 2
    local pad = Instance.new("UIPadding", frame)
    pad.PaddingTop = UDim.new(0, 6); pad.PaddingBottom = UDim.new(0, 6)
    pad.PaddingLeft = UDim.new(0, 8); pad.PaddingRight = UDim.new(0, 8)
    local layout = Instance.new("UIListLayout", frame)
    layout.Padding = UDim.new(0, 2); layout.SortOrder = Enum.SortOrder.LayoutOrder

    local order = 0
    local function row(text, size, color, bold)
        order = order + 1
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, 0, 0, size)
        l.BackgroundTransparency = 1
        l.Font = bold and Enum.Font.GothamBold or Enum.Font.Code
        l.TextSize = size
        l.TextColor3 = color or Color3.new(1, 1, 1)
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Text = text
        l.LayoutOrder = order
        l.Parent = frame
        return l
    end

    if detectedVariant then
        local accent = (detectedVariant == "Premium") and Color3.fromRGB(227, 255, 69) or Color3.fromRGB(69, 255, 171)
        row("◈  " .. detectedVariant:upper(), 12, accent, true)
    end

    if reward then
        if reward.kind == "Vehicle" then
            row("INSIDE:  " .. shortName(reward.display), 16, tierColor(reward.tier or 0), true)
            local sub = "Tier " .. tostring(reward.tier or "?")
            if reward.price and reward.price > 0 then sub = sub .. "  ·  $" .. tostring(reward.price) end
            row(sub, 10, Color3.fromRGB(180, 180, 190))
            row("read via: " .. (reward.source or "?"), 9, Color3.fromRGB(110, 110, 120))
        elseif reward.kind == "Money" then
            row("INSIDE:  MONEY", 16, Color3.fromRGB(120, 230, 120), true)
            row("read via: " .. (reward.source or "?"), 9, Color3.fromRGB(110, 110, 120))
        elseif reward.kind == "XP" then
            row("INSIDE:  XP", 16, Color3.fromRGB(140, 180, 255), true)
            row("read via: " .. (reward.source or "?"), 9, Color3.fromRGB(110, 110, 120))
        end
    else
        row("INSIDE:  not replicated", 13, Color3.fromRGB(200, 120, 120), true)
        row("server has not sent this garage's reward", 9, Color3.fromRGB(150, 150, 160))
    end

    if promptText and promptText ~= "" then
        row("prompt: \"" .. promptText:sub(1, 28) .. "\"", 9, Color3.fromRGB(120, 120, 130))
    end

    return bb
end

-- ============================================================
-- VARIANT DETECTION (price tells — same as prior script)
-- ============================================================
local NORMAL_PRICE = Config.Variants.Normal.Purchase.MoneyCost
local function detectVariant(prompt)
    local texts = {}
    if prompt.ActionText then table.insert(texts, prompt.ActionText) end
    if prompt.ObjectText then table.insert(texts, prompt.ObjectText) end
    for _, d in prompt:GetDescendants() do
        if d:IsA("TextLabel") or d:IsA("TextButton") then
            pcall(function() table.insert(texts, d.Text) end)
        end
    end
    for _, t in texts do
        if type(t) == "string" then
            local low = t:lower()
            if low:find("79,999") or low:find("79999") then return "Normal", t end
            if low:find("premium") or low:find("key") then return "Premium", t end
        end
    end
    return nil, texts[1]
end

-- ============================================================
-- ATTACH / DETACH
-- ============================================================
local overlays = {}  -- [garageModel] = billboardGui

local function findGarage(prompt)
    return prompt:FindFirstAncestor(GARAGE_NAME) or prompt:FindFirstAncestorOfClass("Model")
end

local function clearGarage(garage)
    if overlays[garage] then
        if overlays[garage].Parent then overlays[garage]:Destroy() end
        overlays[garage] = nil
    end
end

local function refreshGarage(garage, prompt)
    clearGarage(garage)
    local reward = readGarageReward(garage)
    if not reward and not CFG.ShowUnknown then return end
    local variant, promptText = prompt and detectVariant(prompt) or nil, nil
    overlays[garage] = renderOverlay(garage, reward, variant, promptText)
end

local function attachPrompt(prompt)
    local garage = findGarage(prompt)
    if not garage or not garage.Parent then return end
    refreshGarage(garage, prompt)
end

-- ============================================================
-- SIGNALS: tag add/remove + descendant added on every garage
-- (reward model may be parented AFTER the prompt is tagged)
-- ============================================================
local watched = {}  -- [garage] = true
local function watchGarage(garage)
    if watched[garage] then return end
    watched[garage] = true
    garage.DescendantAdded:Connect(function()
        local prompt = garage:FindFirstChildWhichIsA("ProximityPrompt", true)
        task.defer(function()
            refreshGarage(garage, prompt)
        end)
    end)
    garage.Destroying:Connect(function()
        watched[garage] = nil
        clearGarage(garage)
    end)
end

local function scan()
    for _, prompt in CollectionService:GetTagged(PROMPT_TAG) do
        local garage = findGarage(prompt)
        if garage and garage.Parent then
            watchGarage(garage)
            if not overlays[garage] then
                refreshGarage(garage, prompt)
            end
        end
    end
    for garage in overlays do
        if not garage.Parent then clearGarage(garage) end
    end
end

scan()
CollectionService:GetInstanceAddedSignal(PROMPT_TAG):Connect(function()
    task.wait(0.3)
    scan()
end)
CollectionService:GetInstanceRemovedSignal(PROMPT_TAG):Connect(function(obj)
    local garage = findGarage(obj)
    if garage then clearGarage(garage) end
end)

-- periodic re-scan
task.spawn(function()
    while true do
        task.wait(2)
        pcall(scan)
    end
end)

-- ============================================================
-- PROMPT TRIGGERED: reveal fire is closest to the exact instant
-- the roll is confirmed. Re-read the garage immediately.
-- ============================================================
local function hookPrompt(prompt)
    prompt.Triggered:Connect(function()
        local garage = findGarage(prompt)
        if not garage then return end
        for i = 0, 8 do
            task.wait(0.05 * i + 0.05)
            refreshGarage(garage, prompt)
        end
    end)
end
for _, prompt in CollectionService:GetTagged(PROMPT_TAG) do
    if prompt:IsA("ProximityPrompt") then pcall(hookPrompt, prompt) end
end
CollectionService:GetInstanceAddedSignal(PROMPT_TAG):Connect(function(obj)
    if obj:IsA("ProximityPrompt") then pcall(hookPrompt, obj) end
end)

-- ============================================================
-- REMOTE LOGGER: catches the buy/roll traffic if the reward is
-- only sent as a remote response. Turn off when not tuning.
-- ============================================================
if CFG.LogRemotes then
    local function shouldLog(name)
        local low = name:lower()
        for _, f in CFG.RemoteNameFilters do
            if low:find(f, 1, true) then return true end
        end
        return false
    end

    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
        local method = getnamecallmethod()
        if method == "FireServer" or method == "InvokeServer" then
            if typeof(self) == "Instance" and shouldLog(self.Name) then
                local args = { ... }
                print(("[DD auction] %s.%s"):format(self.ClassName, self.Name), unpack(args))
            end
        end
        return oldNamecall(self, ...)
    end)
end

-- ============================================================
-- OPTIONAL STRUCTURE DUMP: learn the reward layout once
-- ============================================================
if CFG.DumpStructure then
    task.spawn(function()
        task.wait(3)
        for _, prompt in CollectionService:GetTagged(PROMPT_TAG) do
            local garage = findGarage(prompt)
            if garage then
                print("[DD dump] garage " .. garage:GetFullName())
                for _, d in garage:GetDescendants() do
                    print(("  %s  %s"):format(d.ClassName, d.Name))
                end
            end
        end
        local vv = Workspace:FindFirstChild("VehicleViews")
        if vv then
            print("[DD dump] VehicleViews children:")
            for _, c in vv:GetChildren() do print("  " .. c.ClassName .. "  " .. c.Name) end
        end
    end)
end

print("[DD auction reveal] armed. panels show exact contents where replicated.")
