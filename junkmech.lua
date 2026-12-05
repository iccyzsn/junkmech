-- language: Luau, file: auction_reveal_v5.lua, runtime: Roblox client (Delta)
-- Fixes UI layout (missing text) and anchors to specific garage doors instead of the whole row.

local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local CollectionService  = game:GetService("CollectionService")
local Workspace          = game:GetService("Workspace")
local HttpService        = game:GetService("HttpService")

local Shared    = ReplicatedStorage:WaitForChild("Shared")
local Data      = Shared:WaitForChild("Data")
local Auctions  = Data:WaitForChild("Auctions")
local Config    = require(Auctions:WaitForChild("Config"))
local VehiclesData = require(Data:WaitForChild("Vehicles"):WaitForChild("Data"))

local PROMPT_TAG    = Config.World.PromptTag
local MODELS_FOLDER = Config.Display.ModelsFolderName
local REWARD_ATT_NAMES = Config.World.RewardAttachmentNames

-- Vehicle Index
local byKey = {}
for key, vd in VehiclesData do byKey[key] = vd end

local function matchVehicle(name)
    if not name then return nil end
    local low = name:lower()
    if byKey[low] then return byKey[low] end
    for k, v in byKey do
        if #k >= 4 and low:find(k, 1, true) then return v end
    end
    return nil
end

-- ============================================================
-- READ CONTENTS
-- ============================================================
local function readContents(prompt)
    local pPos = prompt.WorldPosition

    -- 1. Check VehicleViews for nearby display car
    local vv = Workspace:FindFirstChild("VehicleViews")
    if vv then
        local best, bestD
        for _, m in vv:GetChildren() do
            if m:IsA("Model") and m:GetAttribute("IsGarageDisplayVehicle") == true then
                local cpos = m:GetAttribute("JunkSpawnCFrame")
                cpos = (typeof(cpos) == "CFrame" and cpos.Position) or (m.PrimaryPart and m.PrimaryPart.Position) or m:GetPivot().Position
                local d = (cpos - pPos).Magnitude
                if d < 30 and (not bestD or d < bestD) then
                    bestD, best = d, m
                end
            end
        end
        if best then
            local name = best:GetAttribute("VehicleName") or best.Name
            local vData = matchVehicle(name)
            if vData then
                local wear = 0
                local partsStr = best:GetAttribute("Parts")
                if type(partsStr) == "string" then
                    local ok, decoded = pcall(function() return HttpService:JSONDecode(partsStr) end)
                    if ok and decoded then
                        local count, total = 0, 0
                        for _, part in pairs(decoded) do
                            if part.wear then total = total + part.wear; count = count + 1 end
                        end
                        if count > 0 then wear = total / count end
                    end
                end
                return {
                    kind = "Vehicle",
                    display = vData.DisplayName or name,
                    tier = best:GetAttribute("JunkTier") or vData.Tier or 1,
                    price = best:GetAttribute("JunkPrice") or vData.Price or 0,
                    grade = best:GetAttribute("Grade") or 1,
                    wear = wear,
                }
            end
        end
    end

    -- 2. Check inside the prompt's parent/ancestors for Money/XP
    local cur = prompt.Parent
    while cur and cur ~= Workspace do
        if cur:IsA("Model") or cur:IsA("Folder") then
            local models = cur:FindFirstChild(MODELS_FOLDER, true)
            if models then
                for _, c in models:GetDescendants() do
                    if c.Name == "Money" then return { kind = "Money", display = "Cash" } end
                    if c.Name == "XP" then return { kind = "XP", display = "XP" } end
                end
            end
            for _, d in cur:GetDescendants() do
                if REWARD_ATT_NAMES[d.Name] then
                    for _, c in d:GetDescendants() do
                        if c.Name == "Money" then return { kind = "Money", display = "Cash" } end
                        if c.Name == "XP" then return { kind = "XP", display = "XP" } end
                    end
                end
            end
        end
        cur = cur.Parent
    end

    return nil
end

-- ============================================================
-- UI HELPERS
-- ============================================================
local function tierColor(t)
    if t >= 4 then return Color3.fromRGB(255, 75, 75) end
    if t == 3 then return Color3.fromRGB(255, 160, 50) end
    if t == 2 then return Color3.fromRGB(100, 220, 100) end
    return Color3.fromRGB(160, 160, 170)
end

local function gradeLabel(g)
    if g == 3 then return "MINT" end
    if g == 2 then return "USED" end
    if g == 1 then return "JUNK" end
    return "UNKNOWN"
end

local function wearColor(w)
    if w < 0.3 then return Color3.fromRGB(100, 255, 100) end
    if w < 0.7 then return Color3.fromRGB(255, 255, 100) end
    return Color3.fromRGB(255, 100, 100)
end

-- ============================================================
-- RENDER
-- ============================================================
local function render(prompt, reward)
    local anchor = prompt.Parent
    if not anchor or not anchor:IsA("BasePart") then
        anchor = prompt.Parent:FindFirstChildWhichIsA("BasePart") or prompt.Parent
    end
    if not anchor then return nil end

    local bb = Instance.new("BillboardGui")
    bb.Name = "DD_AuctionV5"
    bb.StudsOffset = Vector3.new(0, 6, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = 300
    bb.Adornee = anchor

    -- Shadow (sibling to main, not inside layout)
    local shadow = Instance.new("ImageLabel", bb)
    shadow.Size = UDim2.new(1, 16, 1, 16)
    shadow.Position = UDim2.new(0, -8, 0, -8)
    shadow.BackgroundTransparency = 1
    shadow.Image = "rbxassetid://1316045217"
    shadow.ImageColor3 = Color3.new(0,0,0)
    shadow.ImageTransparency = 0.5
    shadow.ScaleType = Enum.ScaleType.Slice
    shadow.SliceCenter = Rect.new(10,10,118,118)
    shadow.ZIndex = 1

    -- Main container
    local main = Instance.new("Frame", bb)
    main.Size = UDim2.fromScale(1, 1)
    main.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
    main.BackgroundTransparency = 0.05
    main.BorderSizePixel = 0
    main.ZIndex = 2
    Instance.new("UICorner", main).CornerRadius = UDim.new(0, 8)

    local stroke = Instance.new("UIStroke", main)
    stroke.Color = reward and tierColor(reward.tier or 0) or Color3.fromRGB(60, 60, 75)
    stroke.Thickness = 2
    stroke.Transparency = 0.1

    -- Top accent bar
    local accentBar = Instance.new("Frame", main)
    accentBar.Size = UDim2.new(1, 0, 0, 4)
    accentBar.BackgroundColor3 = stroke.Color
    accentBar.BorderSizePixel = 0
    accentBar.ZIndex = 3
    Instance.new("UICorner", accentBar).CornerRadius = UDim.new(0, 8)
    local fix = Instance.new("Frame", accentBar)
    fix.Size = UDim2.new(1, 0, 0.5, 0)
    fix.Position = UDim2.new(0, 0, 0.5, 0)
    fix.BackgroundColor3 = accentBar.BackgroundColor3
    fix.BorderSizePixel = 0
    fix.ZIndex = 3

    -- Content container (list layout lives here)
    local content = Instance.new("Frame", main)
    content.Size = UDim2.new(1, -16, 1, -16)
    content.Position = UDim2.new(0, 8, 0, 8)
    content.BackgroundTransparency = 1
    content.ZIndex = 3

    local layout = Instance.new("UIListLayout", content)
    layout.Padding = UDim.new(0, 4)
    layout.SortOrder = Enum.SortOrder.LayoutOrder

    local order = 0
    local function row(text, size, color, bold)
        order = order + 1
        local l = Instance.new("TextLabel", content)
        l.Size = UDim2.new(1, 0, 0, size)
        l.BackgroundTransparency = 1
        l.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
        l.TextSize = size
        l.TextColor3 = color or Color3.fromRGB(240, 240, 245)
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Text = text
        l.LayoutOrder = order
        l.ZIndex = 4
        return l
    end

    if reward then
        if reward.kind == "Vehicle" then
            row("AUCTION PREVIEW", 10, Color3.fromRGB(150, 150, 160))
            row(reward.display, 20, tierColor(reward.tier), true)
            
            -- Badge row
            local badgeRow = Instance.new("Frame", content)
            badgeRow.Size = UDim2.new(1, 0, 0, 20)
            badgeRow.BackgroundTransparency = 1
            badgeRow.LayoutOrder = order + 1
            badgeRow.ZIndex = 4
            local bl = Instance.new("UIListLayout", badgeRow)
            bl.FillDirection = Enum.FillDirection.Horizontal
            bl.Padding = UDim.new(0, 6)
            
            local function mkBadge(txt, col)
                local b = Instance.new("TextLabel", badgeRow)
                b.BackgroundColor3 = col
                b.BackgroundTransparency = 0.85
                b.Size = UDim2.new(0, 0, 1, 0)
                b.AutomaticSize = Enum.AutomaticSize.X
                b.Font = Enum.Font.GothamBold
                b.TextSize = 10
                b.TextColor3 = col
                b.Text = " "..txt.." "
                Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
                local st = Instance.new("UIStroke", b)
                st.Color = col
                st.Thickness = 1
                st.Transparency = 0.5
            end
            mkBadge("TIER "..tostring(reward.tier), tierColor(reward.tier))
            mkBadge(gradeLabel(reward.grade), Color3.fromRGB(180, 180, 200))
            mkBadge("$"..tostring(math.floor(reward.price)), Color3.fromRGB(69, 255, 171))
            order = order + 1

            -- Wear bar
            if reward.wear and reward.wear > 0 then
                local cRow = Instance.new("Frame", content)
                cRow.Size = UDim2.new(1, 0, 0, 14)
                cRow.BackgroundTransparency = 1
                cRow.LayoutOrder = order + 1
                cRow.ZIndex = 4
                
                local cText = Instance.new("TextLabel", cRow)
                cText.Size = UDim2.new(0.4, 0, 1, 0)
                cText.BackgroundTransparency = 1
                cText.Font = Enum.Font.Gotham
                cText.TextSize = 10
                cText.TextColor3 = Color3.fromRGB(160, 160, 170)
                cText.Text = "Engine Wear"
                cText.TextXAlignment = Enum.TextXAlignment.Left
                
                local barBg = Instance.new("Frame", cRow)
                barBg.Size = UDim2.new(0.55, 0, 0, 6)
                barBg.Position = UDim2.new(0.45, 0, 0.5, -3)
                barBg.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
                barBg.BorderSizePixel = 0
                Instance.new("UICorner", barBg).CornerRadius = UDim.new(1, 0)
                
                local barFill = Instance.new("Frame", barBg)
                barFill.Size = UDim2.new(reward.wear, 0, 1, 0)
                barFill.BackgroundColor3 = wearColor(reward.wear)
                barFill.BorderSizePixel = 0
                Instance.new("UICorner", barFill).CornerRadius = UDim.new(1, 0)
                order = order + 1
            end

        elseif reward.kind == "Money" then
            row("AUCTION PREVIEW", 10, Color3.fromRGB(150, 150, 160))
            row("CASH REWARD", 20, Color3.fromRGB(100, 255, 100), true)
            row("Money pile inside garage", 11, Color3.fromRGB(180, 180, 190))
        elseif reward.kind == "XP" then
            row("AUCTION PREVIEW", 10, Color3.fromRGB(150, 150, 160))
            row("EXPERIENCE", 20, Color3.fromRGB(100, 180, 255), true)
        end
    else
        row("AUCTION PREVIEW", 10, Color3.fromRGB(150, 150, 160))
        row("NOT LOADED", 14, Color3.fromRGB(200, 200, 100), true)
    end

    -- Dynamic Height Calculation
    local totalH, count = 0, 0
    for _, child in content:GetChildren() do
        if child:IsA("GuiObject") then
            totalH = totalH + child.Size.Y.Offset
            count = count + 1
        end
    end
    totalH = totalH + (count > 1 and (count - 1) * 4 or 0)
    bb.Size = UDim2.new(0, 220, 0, totalH + 16)

    bb.Parent = anchor
    return bb
end

-- ============================================================
-- LOOP
-- ============================================================
local overlays = {}   -- keyed by ProximityPrompt
local refreshing = {}

local function clear(p)
    if overlays[p] then
        if overlays[p].Parent then overlays[p]:Destroy() end
        overlays[p] = nil
    end
end

local function refresh(p)
    if refreshing[p] then return end
    refreshing[p] = true
    pcall(function()
        local reward = readContents(p)
        local newType = reward and (reward.kind .. (reward.display or "")) or "none"
        local current = overlays[p]
        
        if current and current:GetAttribute("RewardType") == newType then
            return
        end
        
        clear(p)
        local newGui = render(p, reward)
        if newGui then
            newGui:SetAttribute("RewardType", newType)
            overlays[p] = newGui
        end
    end)
    refreshing[p] = nil
end

local function scan()
    local seen = {}
    for _, prompt in CollectionService:GetTagged(PROMPT_TAG) do
        if prompt:IsA("ProximityPrompt") then
            seen[prompt] = true
            refresh(prompt)
        end
    end
    for p in overlays do
        if not seen[p] or not p.Parent then clear(p) end
    end
end

task.wait(2)
scan()

task.spawn(function()
    while true do
        task.wait(1.5)
        pcall(scan)
    end
end)

for _, prompt in CollectionService:GetTagged(PROMPT_TAG) do
    if prompt:IsA("ProximityPrompt") then
        prompt.Triggered:Connect(function()
            for i = 0, 8 do
                task.wait(0.1)
                pcall(refresh, prompt)
            end
        end)
    end
end

print("[DD auction v5] armed. fixed UI layout and anchors.")
