
-- AUCTION GARAGE SCANNER
-- Client-side, read-only ESP 

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local Player = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

local tracked = {}
local enabled = true

local function isRelevant(obj)
    local name = obj.Name:lower()

    return name:find("vault")
        or name:find("reward")
        or name:find("garage")
        or name:find("auction")
        or name:find("safe")
        or name:find("loot")
end

local function getPart(obj)
    if obj:IsA("BasePart") then
        return obj
    end

    if obj:IsA("Model") then
        return obj.PrimaryPart
            or obj:FindFirstChildWhichIsA("BasePart", true)
    end

    return nil
end

local function addESP(obj)
    if tracked[obj] or not isRelevant(obj) then
        return
    end

    local part = getPart(obj)
    if not part then return end

    local highlight = Instance.new("Highlight")
    highlight.Adornee = obj:IsA("Model") and obj or part
    highlight.FillColor = Color3.fromRGB(0, 255, 120)
    highlight.OutlineColor = Color3.new(1, 1, 1)
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.Parent = obj

    local gui = Instance.new("BillboardGui")
    gui.Adornee = part
    gui.Size = UDim2.fromOffset(230, 55)
    gui.StudsOffset = Vector3.new(0, 4, 0)
    gui.AlwaysOnTop = true
    gui.Parent = obj

    local label = Instance.new("TextLabel")
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundTransparency = 1
    label.TextColor3 = Color3.fromRGB(0, 255, 120)
    label.TextStrokeTransparency = 0
    label.TextScaled = true
    label.Font = Enum.Font.GothamBold
    label.Parent = gui

    tracked[obj] = {
        part = part,
        gui = gui,
        label = label,
        highlight = highlight
    }
end

for _, obj in ipairs(Workspace:GetDescendants()) do
    addESP(obj)
end

Workspace.DescendantAdded:Connect(function(obj)
    task.wait(0.2)
    if enabled then
        addESP(obj)
    end
end)

RunService.RenderStepped:Connect(function()
    local character = Player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")

    for obj, data in pairs(tracked) do
        if not obj.Parent or not data.part.Parent then
            data.gui:Destroy()
            data.highlight:Destroy()
            tracked[obj] = nil
        elseif root then
            local distance =
                (root.Position - data.part.Position).Magnitude

            data.label.Text =
                obj.Name .. "\n" ..
                math.floor(distance) .. " studs"
        end
    end
end)

print("Auction Garage Scanner loaded!")
