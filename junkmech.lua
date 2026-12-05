-- language: Luau, file: auction_reveal_v2.lua, runtime: Roblox client (Delta/executor), target: Junk Mechanics auction garages
-- v2: fixes DescendantAdded recursion crash + unpack + namecall hook

local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local CollectionService  = game:GetService("CollectionService")
local Workspace          = game:GetService("Workspace")

local CFG = {
    ShowUnknown      = true,
    MaxScanDistance  = 300,
    StudsOffset      = Vector3.new(0, 10, 0),
    DumpStructure    = false,
    LogRemotes       = false,   -- off by default (was the other crash)
}

local Shared    = ReplicatedStorage:WaitForChild("Shared")
local Data      = Shared:WaitForChild("Data")
local Auctions  = Data:WaitForChild("Auctions")
local Config    = require(Auctions:WaitForChild("Config"))
local VehiclesData = require(Data:WaitForChild("Vehicles"):WaitForChild("Data"))

local PROMPT_TAG    = Config.World.PromptTag
local GARAGE_NAME   = Config.World.GarageName
local MODELS_FOLDER = Config.Display.ModelsFolderName
local CARSPAWN_TAG  = Config.World.VehicleSpawnAttachmentTag
local REWARD_ATT_NAMES = Config.World.RewardAttachmentNames

-- ============================================================
-- vehicle index
-- ============================================================
local byKey, byDisplay = {}, {}
for key, vd in VehiclesData do
    local rec = { key = key, display = vd.DisplayName or key, tier = vd.Tier or 0, price = vd.Price or 0 }
    byKey[key] = rec
    if vd.DisplayName then byDisplay[vd.DisplayName:lower()] = rec end
end

local function matchRewardName(name)
    if not name then return nil end
    local low = name:lower()
    if byKey[low] then return byKey[low] end
    if byDisplay[low] then return byDisplay[low] end
    for k, rec in byKey do
        if #k >= 4 and low:find(k, 1, true) then return rec end
    end
    for disp, rec in byDisplay do
        if #disp >= 4 and low:find(disp, 1, true) then return rec end
    end
    return nil
end

local MONEY_NAMES = { money = true, cash = true }
local XP_NAMES    = { xp = true, experience = true }

local function classifyModel(m)
    local low = m.Name:lower()
    if MONEY_NAMES[low] then return { kind = "Money", display = m.Name } end
    if XP_NAMES[low]    then return { kind = "XP", display = m.Name } end
    local v = matchRewardName(m.Name)
    if v then return { kind = "Vehicle", display = v.display, tier = v.tier, price = v.price } end
    local id = m:GetAttribute("VehicleName") or m:GetAttribute("VehicleId") or m:GetAttribute("Reward")
    if type(id) == "string" then
        local v2 = matchRewardName(id)
        if v2 then return { kind = "Vehicle", display = v2.display, tier = v2.tier, price = v2.price } end
    end
    return nil
end

-- ============================================================
-- reward read
-- ============================================================
local function nearestVehicleView(garage)
    local vv = Workspace:FindFirstChild("VehicleViews")
    if not vv then return nil end
    local anchor = garage.PrimaryPart or garage:FindFirstChildWhichIsA("BasePart", true)
    if not anchor then return nil end
    local best, bestD
    for _, m in vv:GetChildren() do
        local ok, pos = pcall(function()
            return m:IsA("Model") and (m.PrimaryPart and m.PrimaryPart.Position or m:GetPivot().Position) or m.Position
        end)
        if ok and pos then
            local d = (pos - anchor.Position).Magnitude
            if d <= CFG.MaxScanDistance and (not bestD or d < bestD) then bestD, best = d, m end
        end
    end
    if not best then return nil end
    local rec = classifyModel(best)
    if rec then
        rec.source = "VehicleViews nearest (" .. math.floor(bestD + 0.5) .. " studs)"
        return rec
    end
    return nil
end

local function readGarageReward(garage)
    for _, d in garage:GetDescendants() do
        if REWARD_ATT_NAMES[d.Name] then
            for _, c in d:GetDescendants() do
                local rec = classifyModel(c)
                if rec then rec.source = "REWARD_ATT"; return rec end
            end
            local rec = classifyModel(d)
            if rec then rec.source = "REWARD_ATT"; return rec end
        end
    end
    local models = garage:FindFirstChild(MODELS_FOLDER, true)
    if models then
        for _, c in models:GetDescendants() do
            local rec = classifyModel(c)
            if rec then rec.source = "Models folder"; return rec end
        end
    end
    for _, d in garage:GetDescendants() do
        if d:HasTag(CARSPAWN_TAG) then
            for _, c in d:GetDescendants() do
                local rec = classifyModel(c)
                if rec then rec.source = "auction_carspawn"; return rec end
            end
        end
    end
    for _, c in garage:GetDescendants() do
        if c:IsA("Model") or c:IsA("BasePart") then
            local rec = classifyModel(c)
            if rec then rec.source = "named descendant"; return rec end
        end
    end
    return nearestVehicleView(garage)
end

-- ============================================================
-- overlay
-- ============================================================
local function tierColor(t)
    if t >= 5 then return Color3.fromRGB(255, 80, 80) end
    if t == 4 then return Color3.fromRGB(255, 140, 70) end
    if t == 3 then return Color3.fromRGB(255, 210, 90) end
    if t == 2 then return Color3.fromRGB(180, 220, 180) end
    return Color3.fromRGB(150, 150, 160)
end

local function renderOverlay(garage, reward, detectedVariant)
    local anchor = garage.PrimaryPart or garage:FindFirstChildWhichIsA("BasePart", true)
    if not anchor then return nil end

    local bb = Instance.new("BillboardGui")
    bb.Name = "DD_AuctionReveal"
    bb.Size = UDim2.new(0, 260, 0, reward and 80 or 60)
    bb.StudsOffset = CFG.StudsOffset
    bb.AlwaysOnTop = true
    bb.MaxDistance = 400
    bb.Adornee = anchor

    local frame = Instance.new("Frame", bb)
    frame.Size = UDim2.fromScale(1, 1)
    frame.BackgroundColor3 = Color3.fromRGB(10, 10, 16)
    frame.BackgroundTransparency = 0.12
    frame.BorderSizePixel = 0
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
        local l = Instance.new("TextLabel", frame)
        l.Size = UDim2.new(1, 0, 0, size)
        l.BackgroundTransparency = 1
        l.Font = bold and Enum.Font.GothamBold or Enum.Font.Code
        l.TextSize = size
        l.TextColor3 = color or Color3.new(1, 1, 1)
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Text = text
        l.LayoutOrder = order
    end

    if detectedVariant then
        local accent = (detectedVariant == "Premium") and Color3.fromRGB(227, 255, 69) or Color3.fromRGB(69, 255, 171)
        row("◈  " .. detectedVariant:upper(), 12, accent, true)
    end

    if reward then
        if reward.kind == "Vehicle" then
            row("INSIDE:  " .. (reward.display or "?"):sub(1, 22), 16, tierColor(reward.tier or 0), true)
            row(("Tier %s  ·  $%s"):format(tostring(reward.tier or "?"), tostring(reward.price or 0)), 10, Color3.fromRGB(180, 180, 190))
            row("read via: " .. (reward.source or "?"), 9, Color3.fromRGB(110, 110, 120))
        elseif reward.kind == "Money" then
            row("INSIDE:  MONEY", 16, Color3.fromRGB(120, 230, 120), true)
            row("read via: " .. (reward.source or "?"), 9, Color3.fromRGB(110, 110, 120))
        else
            row("INSIDE:  XP", 16, Color3.fromRGB(140, 180, 255), true)
            row("read via: " .. (reward.source or "?"), 9, Color3.fromRGB(110, 110, 120))
        end
    else
        row("INSIDE:  not replicated", 13, Color3.fromRGB(200, 120, 120), true)
        row("server has not sent this garage's reward", 9, Color3.fromRGB(150, 150, 160))
    end

    -- CRITICAL: parent to anchor LAST, after all descendants exist.
    -- This is what prevented the original recursion — the gui was
    -- parented to the garage mid-build, re-firing DescendantAdded.
    bb.Parent = anchor
    return bb
end

-- ============================================================
-- variant detect
-- ============================================================
local function detectVariant(prompt)
    local texts = {}
    if prompt.ActionText then table.insert(texts, prompt.ActionText) end
    if prompt.ObjectText then table.insert(texts, prompt.ObjectText) end
    for _, d in prompt:GetDescendants() do
        if d:IsA("TextLabel") or d:IsA("TextButton") then
            local ok, t = pcall(function() return d.Text end)
            if ok and t then table.insert(texts, t) end
        end
    end
    for _, t in texts do
        if type(t) == "string" then
            local low = t:lower()
            if low:find("79,999") or low:find("79999") then return "Normal" end
            if low:find("premium") or low:find("key") then return "Premium" end
        end
    end
    return nil
end

-- ============================================================
-- attach / refresh — recursion-guarded
-- ============================================================
local overlays = {}     -- [garage] = BillboardGui
local refreshing = {}   -- [garage] = true while building

local function findGarage(prompt)
    return prompt:FindFirstAncestor(GARAGE_NAME) or prompt:FindFirstAncestorOfClass("Model")
end

local function clearGarage(garage)
    local bb = overlays[garage]
    if bb then
        if bb.Parent then bb:Destroy() end
        overlays[garage] = nil
    end
end

local function refreshGarage(garage)
    if refreshing[garage] then return end
    refreshing[garage] = true
    local ok, err = pcall(function()
        clearGarage(garage)
        local reward = readGarageReward(garage)
        if not reward and not CFG.ShowUnknown then return end
        local prompt = garage:FindFirstChildWhichIsA("ProximityPrompt", true)
        local variant = prompt and detectVariant(prompt) or nil
        overlays[garage] = renderOverlay(garage, reward, variant)
    end)
    if not ok then warn("[DD auction] refresh: " .. tostring(err)) end
    refreshing[garage] = nil
end

-- ============================================================
-- DescendantAdded — COALESCED, and ignores our own gui
-- ============================================================
local pending = {}   -- [garage] = true

local function isOurGui(inst)
    return inst.Name == "DD_AuctionReveal" or (inst.Parent and inst.Parent.Name == "DD_AuctionReveal")
end

local function scheduleRefresh(garage)
    if pending[garage] or refreshing[garage] then return end
    pending[garage] = true
    task.defer(function()
        pending[garage] = nil
        if garage.Parent then refreshGarage(garage) end
    end)
end

local watched = {}
local function watchGarage(garage)
    if watched[garage] then return end
    watched[garage] = true

    garage.DescendantAdded:Connect(function(child)
        if isOurGui(child) then return end          -- never react to our own overlay
        if refreshing[garage] then return end       -- never react during our own build
        scheduleRefresh(garage)
    end)

    garage.Destroying:Connect(function()
        watched[garage] = nil
        pending[garage] = nil
        refreshing[garage] = nil
        clearGarage(garage)
    end)
end

-- ============================================================
-- scan
-- ============================================================
local function scan()
    local seen = {}
    local tagged = CollectionService:GetTagged(PROMPT_TAG)
    for _, prompt in tagged do
        local garage = findGarage(prompt)
        if garage and garage.Parent then
            seen[garage] = true
            watchGarage(garage)
            if not overlays[garage] then refreshGarage(garage) end
        end
    end
    -- snapshot before iterating — safe against mid-loop mutation
    local stale = {}
    for g in overlays do if not seen[g] or not g.Parent then table.insert(stale, g) end end
    for _, g in stale do clearGarage(g) end
end

scan()

CollectionService:GetInstanceAddedSignal(PROMPT_TAG):Connect(function(obj)
    task.wait(0.3)
    local garage = findGarage(obj)
    if garage and garage.Parent then
        watchGarage(garage)
        scheduleRefresh(garage)
    end
end)

CollectionService:GetInstanceRemovedSignal(PROMPT_TAG):Connect(function(obj)
    local garage = findGarage(obj)
    if garage then clearGarage(garage) end
end)

-- periodic rescan (safe if it overlaps with scheduleRefresh — both guard)
task.spawn(function()
    while true do
        task.wait(2)
        pcall(scan)
    end
end)

-- ============================================================
-- prompt trigger — reveal the moment you tap
-- ============================================================
local hooked = {}
local function hookPrompt(prompt)
    if hooked[prompt] then return end
    hooked[prompt] = true
    prompt.Triggered:Connect(function()
        local garage = findGarage(prompt)
        if not garage then return end
        for i = 0, 8 do
            task.wait(0.05 * i + 0.05)
            if garage.Parent then pcall(refreshGarage, garage) end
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
-- optional structure dump
-- ============================================================
if CFG.DumpStructure then
    task.spawn(function()
        task.wait(3)
        for _, prompt in CollectionService:GetTagged(PROMPT_TAG) do
            local garage = findGarage(prompt)
            if garage then
                print("[DD dump] " .. garage:GetFullName())
                for _, d in garage:GetDescendants() do
                    print(("  %s  %s"):format(d.ClassName, d.Name))
                end
            end
        end
    end)
end

-- ============================================================
-- optional remote logger — safe hookfunction on specific remotes
-- (does NOT use hookmetamethod; that was the second crash source)
-- ============================================================
if CFG.LogRemotes then
    local filters = { "auction", "garage", "buy", "purchase", "roll", "reward" }
    local function shouldLog(name)
        local low = name:lower()
        for _, f in filters do if low:find(f, 1, true) then return true end end
        return false
    end
    if hookfunction then
        for _, inst in game:GetDescendants() do
            if inst:IsA("RemoteEvent") and shouldLog(inst.Name) then
                local ok = pcall(function()
                    local old = hookfunction(inst.FireServer, function(self, ...)
                        local args = table.pack(...)          -- table.pack, not unpack
                        print(("[DD remote] FireServer %s  nargs=%d"):format(self:GetFullName(), args.n))
                        for i = 1, args.n do print("  [" .. i .. "]", typeof(args[i])) end
                        return old(self, table.unpack(args, 1, args.n))
                    end)
                end)
                if ok then print("[DD remote] hooked " .. inst:GetFullName()) end
            end
        end
    else
        warn("[DD remote] hookfunction unavailable on this executor — skip logger")
    end
end

print("[DD auction reveal v2] armed. crash-safe.")
