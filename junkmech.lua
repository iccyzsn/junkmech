-- language: Luau, file: auction_predict.lua, runtime: Roblox client (Delta)
-- Reads Workspace.VehicleViews for IsGarageDisplayVehicle=true models.
-- Maps each to nearest GaragePrompt-tagged garage. Shows exact reward.

local Players            = game:GetService("Players")
local CollectionService  = game:GetService("CollectionService")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local Workspace          = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data   = Shared:WaitForChild("Data")
local VehiclesData = require(Data:WaitForChild("Vehicles"):WaitForChild("Data"))

local PROMPT_TAG       = "GaragePrompt"
local GARAGE_NAME      = "Garage"
local DISPLAY_ATTR     = "IsGarageDisplayVehicle"
local MAX_MATCH_DIST   = 200

local byKey = {}
for key, vd in VehiclesData do byKey[key] = vd end

-- ============================================================
local function findGarages()
    local out = {}
    for _, prompt in CollectionService:GetTagged(PROMPT_TAG) do
        local garage = prompt:FindFirstAncestor(GARAGE_NAME) or prompt:FindFirstAncestorOfClass("Model")
        if garage and garage.Parent then out[garage] = true end
    end
    return out
end

local function collectCars()
    local out = {}
    local vv = Workspace:FindFirstChild("VehicleViews")
    if not vv then return out end
    for _, m in vv:GetChildren() do
        if m:IsA("Model") and m:GetAttribute(DISPLAY_ATTR) == true then
            local name = m:GetAttribute("VehicleName") or m.Name
            local spawnCF = m:GetAttribute("JunkSpawnCFrame")
            local pos = (typeof(spawnCF) == "CFrame" and spawnCF.Position)
                or (m.PrimaryPart and m.PrimaryPart.Position)
                or m:GetPivot().Position
            out[#out+1] = {
                model    = m,
                name     = name,
                price    = m:GetAttribute("JunkPrice") or m:GetAttribute("ForSalePrice") or 0,
                grade    = m:GetAttribute("Grade") or 0,
                tier     = m:GetAttribute("JunkTier") or 0,
                spawnId  = m:GetAttribute("JunkSpawnId") or "?",
                chance   = m:GetAttribute("JunkChance") or 0,
                pos      = pos,
            }
        end
    end
    return out
end

local function garagePos(g)
    local p = g.PrimaryPart or g:FindFirstChildWhichIsA("BasePart", true)
    if p then return p.Position end
    return g:GetPivot().Position
end

local function nearestCar(g, cars)
    local gp = garagePos(g)
    local best, bestD
    for _, c in cars do
        local d = (c.pos - gp).Magnitude
        if d < MAX_MATCH_DIST and (not bestD or d < bestD) then bestD, best = d, c end
    end
    if best then best.distance = bestD end
    return best
end

-- ============================================================
local function tierColor(t)
    if t >= 4 then return Color3.fromRGB(255, 90, 90) end
    if t == 3 then return Color3.fromRGB(255, 180, 60) end
    if t == 2 then return Color3.fromRGB(190, 220, 190) end
    return Color3.fromRGB(150, 150, 160)
end

local function gradeLabel(g)
    if g == 3 then return "G3 · clean" end
    if g == 2 then return "G2 · used" end
    if g == 1 then return "G1 · junk" end
    return "G?"
end

local function render(g, car)
    local anchor = g.PrimaryPart or g:FindFirstChildWhichIsA("BasePart", true)
    if not anchor then return nil end
    local bb = Instance.new("BillboardGui")
    bb.Name = "DD_AuctionPredict"
    bb.Size = UDim2.new(0, 270, 0, car and 90 or 40)
    bb.StudsOffset = Vector3.new(0, 10, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = 500
    bb.Adornee = anchor

    local f = Instance.new("Frame", bb)
    f.Size = UDim2.fromScale(1, 1)
    f.BackgroundColor3 = Color3.fromRGB(10, 10, 16)
    f.BackgroundTransparency = 0.12
    f.BorderSizePixel = 0
    Instance.new("UICorner", f).CornerRadius = UDim.new(0, 8)
    local st = Instance.new("UIStroke", f)
    st.Color = car and tierColor(car.tier) or Color3.fromRGB(90, 90, 100)
    st.Thickness = 2
    local pad = Instance.new("UIPadding", f)
    pad.PaddingTop = UDim.new(0, 6); pad.PaddingBottom = UDim.new(0, 6)
    pad.PaddingLeft = UDim.new(0, 8); pad.PaddingRight = UDim.new(0, 8)
    local layout = Instance.new("UIListLayout", f)
    layout.Padding = UDim.new(0, 2); layout.SortOrder = Enum.SortOrder.LayoutOrder

    local order = 0
    local function row(text, size, color, bold)
        order = order + 1
        local l = Instance.new("TextLabel", f)
        l.Size = UDim2.new(1, 0, 0, size)
        l.BackgroundTransparency = 1
        l.Font = bold and Enum.Font.GothamBold or Enum.Font.Code
        l.TextSize = size
        l.TextColor3 = color or Color3.new(1, 1, 1)
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Text = text
        l.LayoutOrder = order
    end

    if car then
        local vd = byKey[car.name]
        local display = (vd and vd.DisplayName) or car.name
        row("INSIDE:  " .. display:sub(1, 22), 16, tierColor(car.tier), true)
        row(("$%s  ·  %s  ·  Tier %d"):format(
            tostring(math.floor(car.price)),
            gradeLabel(car.grade),
            car.tier
        ), 10, Color3.fromRGB(190, 190, 200))
        row(("spawn %s  ·  %d studs"):format(
            car.spawnId,
            math.floor((car.distance or 0) + 0.5)
        ), 9, Color3.fromRGB(120, 120, 130))
    else
        row("INSIDE:  loading…", 13, Color3.fromRGB(200, 200, 100), true)
        row("walk closer to stream the preview car", 9, Color3.fromRGB(150, 150, 160))
    end

    bb.Parent = anchor
    return bb
end

-- ============================================================
local overlays = {}
local refreshing = {}

local function clear(g)
    if overlays[g] then
        if overlays[g].Parent then overlays[g]:Destroy() end
        overlays[g] = nil
    end
end

local function refresh(g)
    if refreshing[g] then return end
    refreshing[g] = true
    pcall(function()
        clear(g)
        local cars = collectCars()
        local car = nearestCar(g, cars)
        overlays[g] = render(g, car)
    end)
    refreshing[g] = nil
end

local function scan()
    local garages = findGarages()
    local cars = collectCars()
    for g in garages do
        if not overlays[g] then
            local car = nearestCar(g, cars)
            overlays[g] = render(g, car)
        end
    end
    for g in overlays do
        if not garages[g] or not g.Parent then clear(g) end
    end
end

task.wait(2)
scan()

task.spawn(function()
    while true do
        task.wait(3)
        pcall(scan)
    end
end)

local vv = Workspace:FindFirstChild("VehicleViews")
if vv then
    vv.DescendantAdded:Connect(function(inst)
        if inst:IsA("Model") and inst:GetAttribute(DISPLAY_ATTR) == true then
            task.wait(0.4)
            pcall(scan)
        end
    end)
    vv.DescendantRemoving:Connect(function(inst)
        if inst:IsA("Model") and inst.Parent == vv then
            task.wait(0.4)
            pcall(scan)
        end
    end)
end

print("[DD auction predict] armed. walk up to garages to load previews.")
