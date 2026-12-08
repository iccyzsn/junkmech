--[[
    ZENX // JUNK MECHANICS INTELLIGENCE
    Build: 0.2.0
    Type: Roblox LocalScript (read-only research / analytics UI)

    Included:
      * Responsive dark graphite + amber interface
      * Overview dashboard and live refresh
      * Garage / vehicle analytics through an optional injected context
      * Workspace ProximityPrompt inventory (read-only)
      * ReplicatedStorage RemoteEvent / RemoteFunction inventory (read-only)
      * Prompt tag and local attribute inspection
      * Security notes that distinguish observations from confirmed vulnerabilities
      * Search, filtering, log console, minimize, close, and refresh
      * Viewport-aware scaling, refined gradient surfaces, and protected scan jobs
      * No external HTTP loader or URL fetch is used by this file

    Not included:
      * RemoteEvent:FireServer / RemoteFunction:InvokeServer
      * ProximityPrompt activation or spam
      * Rank spoofing, attribute clearing, gate bypasses
      * Purchase, sell, repair, teleport, or transaction automation

    INTEGRATION:
      In the parent script (where getProfile, VehicleData, Pricing, Networth,
      GeneralData, JunkConstants, and Stats are in scope), set this BEFORE
      loading ZenX:

      _G.ZENX_CONTEXT = {
          GetProfile = getProfile,
          VehicleData = VehicleData,
          Pricing = Pricing,
          Networth = Networth,
          GeneralData = GeneralData,
          JunkConstants = JunkConstants,
          Stats = Stats,
      }

    Missing context does not break the UI; game-data cards show "Not connected".
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

if _G.__ZENX_GUI and typeof(_G.__ZENX_GUI) == "Instance" then
    pcall(function() _G.__ZENX_GUI:Destroy() end)
end

local Theme = {
    bg = Color3.fromRGB(11, 13, 17),
    panel = Color3.fromRGB(17, 20, 26),
    panel2 = Color3.fromRGB(23, 27, 35),
    panel3 = Color3.fromRGB(30, 35, 44),
    hover = Color3.fromRGB(39, 45, 56),
    line = Color3.fromRGB(47, 54, 66),
    text = Color3.fromRGB(236, 239, 244),
    muted = Color3.fromRGB(143, 153, 169),
    dim = Color3.fromRGB(94, 104, 120),
    amber = Color3.fromRGB(244, 177, 72),
    amber2 = Color3.fromRGB(193, 126, 40),
    green = Color3.fromRGB(89, 204, 143),
    red = Color3.fromRGB(235, 100, 105),
    blue = Color3.fromRGB(100, 164, 235),
    purple = Color3.fromRGB(167, 132, 235),
}

local function create(className, props, parent)
    local obj = Instance.new(className)
    for key, value in pairs(props or {}) do
        obj[key] = value
    end
    obj.Parent = parent
    return obj
end

local function corner(parent, radius)
    return create("UICorner", {CornerRadius = UDim.new(0, radius or 9)}, parent)
end

local function outline(parent, color, thickness, transparency)
    return create("UIStroke", {
        Color = color or Theme.line,
        Thickness = thickness or 1,
        Transparency = transparency or 0,
    }, parent)
end

local function pad(parent, top, right, bottom, left)
    return create("UIPadding", {
        PaddingTop = UDim.new(0, top or 0),
        PaddingRight = UDim.new(0, right or 0),
        PaddingBottom = UDim.new(0, bottom or 0),
        PaddingLeft = UDim.new(0, left or 0),
    }, parent)
end

local function tween(object, duration, props)
    TweenService:Create(object, TweenInfo.new(duration or 0.16, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), props):Play()
end

local function money(value)
    value = tonumber(value)
    if not value then return "—" end
    local sign = value < 0 and "-" or ""
    local n = math.floor(math.abs(value))
    local s = tostring(n)
    local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return sign .. "$" .. formatted
end

local function safeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, result = pcall(fn, ...)
    if ok then return result end
    return nil
end

local Context = rawget(_G, "ZENX_CONTEXT")
local State = {
    page = "Overview",
    query = "",
    prompts = {},
    remotes = {},
    tags = {},
    logs = {},
    lastScan = "Not scanned",
    snapshot = nil,
    minimized = false,
    scanBusy = false,
}

local gui = create("ScreenGui", {
    Name = "ZENX_Intelligence",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 900,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, PlayerGui)
_G.__ZENX_GUI = gui

local root = create("Frame", {
    Name = "Window",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(1040, 690),
    BackgroundColor3 = Theme.bg,
    BorderSizePixel = 0,
    ClipsDescendants = true,
}, gui)
corner(root, 14)
outline(root, Theme.line, 1)

local rootScale = create("UIScale", {Scale = 1}, root)
local function resize()
    local camera = Workspace.CurrentCamera
    if not camera then return end
    local viewport = camera.ViewportSize
    local scale = math.min(viewport.X / 1120, viewport.Y / 760, 1)
    rootScale.Scale = math.clamp(scale, 0.62, 1)
end
resize()
if Workspace.CurrentCamera then
    Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(resize)
end

-- Ambient accent rail
create("Frame", {
    Size = UDim2.new(1, 0, 0, 3),
    BackgroundColor3 = Theme.amber,
    BorderSizePixel = 0,
}, root)

local topbar = create("Frame", {
    Size = UDim2.new(1, 0, 0, 62),
    Position = UDim2.fromOffset(0, 3),
    BackgroundColor3 = Theme.panel,
    BorderSizePixel = 0,
}, root)
create("Frame", {
    Size = UDim2.new(1, 0, 0, 1),
    Position = UDim2.new(0, 0, 1, -1),
    BackgroundColor3 = Theme.line,
    BorderSizePixel = 0,
}, topbar)

local brandMark = create("Frame", {
    Size = UDim2.fromOffset(34, 34),
    Position = UDim2.fromOffset(19, 13),
    BackgroundColor3 = Theme.amber,
    BorderSizePixel = 0,
}, topbar)
corner(brandMark, 10)
create("TextLabel", {
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBlack,
    Text = "Z",
    TextSize = 22,
    TextColor3 = Theme.bg,
}, brandMark)

create("TextLabel", {
    Position = UDim2.fromOffset(64, 12),
    Size = UDim2.fromOffset(220, 22),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBlack,
    Text = "ZENX",
    TextSize = 18,
    TextColor3 = Theme.text,
    TextXAlignment = Enum.TextXAlignment.Left,
}, topbar)
create("TextLabel", {
    Position = UDim2.fromOffset(65, 34),
    Size = UDim2.fromOffset(300, 15),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamMedium,
    Text = "JUNK MECHANICS  /  INTELLIGENCE SUITE",
    TextSize = 9,
    TextColor3 = Theme.muted,
    TextXAlignment = Enum.TextXAlignment.Left,
}, topbar)

local livePill = create("Frame", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -130, 0.5, 0),
    Size = UDim2.fromOffset(104, 26),
    BackgroundColor3 = Theme.panel2,
    BorderSizePixel = 0,
}, topbar)
corner(livePill, 13)
local liveDot = create("Frame", {
    Size = UDim2.fromOffset(7, 7),
    Position = UDim2.fromOffset(10, 9),
    BackgroundColor3 = Theme.green,
    BorderSizePixel = 0,
}, livePill)
corner(liveDot, 5)
create("TextLabel", {
    Position = UDim2.fromOffset(24, 0),
    Size = UDim2.new(1, -28, 1, 0),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    Text = "READ-ONLY",
    TextSize = 9,
    TextColor3 = Theme.green,
    TextXAlignment = Enum.TextXAlignment.Left,
}, livePill)

local minimize = create("TextButton", {
    Size = UDim2.fromOffset(34, 34),
    Position = UDim2.new(1, -83, 0, 14),
    BackgroundColor3 = Theme.panel2,
    Text = "—",
    Font = Enum.Font.GothamBold,
    TextSize = 16,
    TextColor3 = Theme.muted,
    AutoButtonColor = false,
}, topbar)
corner(minimize, 8)
local close = create("TextButton", {
    Size = UDim2.fromOffset(34, 34),
    Position = UDim2.new(1, -43, 0, 14),
    BackgroundColor3 = Theme.panel2,
    Text = "×",
    Font = Enum.Font.GothamBold,
    TextSize = 19,
    TextColor3 = Theme.red,
    AutoButtonColor = false,
}, topbar)
corner(close, 8)

-- Main layout
local body = create("Frame", {
    Position = UDim2.fromOffset(0, 65),
    Size = UDim2.new(1, 0, 1, -65),
    BackgroundTransparency = 1,
}, root)

local sidebar = create("Frame", {
    Size = UDim2.new(0, 190, 1, 0),
    BackgroundColor3 = Theme.panel,
    BorderSizePixel = 0,
}, body)
create("Frame", {
    Position = UDim2.new(1, -1, 0, 0),
    Size = UDim2.new(0, 1, 1, 0),
    BackgroundColor3 = Theme.line,
    BorderSizePixel = 0,
}, sidebar)

local sideLabel = create("TextLabel", {
    Position = UDim2.fromOffset(17, 18),
    Size = UDim2.new(1, -30, 0, 18),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    Text = "WORKSPACE",
    TextSize = 9,
    TextColor3 = Theme.dim,
    TextXAlignment = Enum.TextXAlignment.Left,
}, sidebar)

local navHolder = create("Frame", {
    Position = UDim2.fromOffset(10, 46),
    Size = UDim2.new(1, -20, 0, 250),
    BackgroundTransparency = 1,
}, sidebar)
create("UIListLayout", {
    Padding = UDim.new(0, 5),
    SortOrder = Enum.SortOrder.LayoutOrder,
}, navHolder)

local sidebarBottom = create("Frame", {
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 12, 1, -14),
    Size = UDim2.new(1, -24, 0, 74),
    BackgroundColor3 = Theme.panel2,
    BorderSizePixel = 0,
}, sidebar)
corner(sidebarBottom, 10)
outline(sidebarBottom, Theme.line, 1)
create("TextLabel", {
    Position = UDim2.fromOffset(11, 9),
    Size = UDim2.new(1, -22, 0, 16),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    Text = "ZENX CORE",
    TextSize = 10,
    TextColor3 = Theme.amber,
    TextXAlignment = Enum.TextXAlignment.Left,
}, sidebarBottom)
create("TextLabel", {
    Position = UDim2.fromOffset(11, 29),
    Size = UDim2.new(1, -22, 0, 30),
    BackgroundTransparency = 1,
    Font = Enum.Font.Gotham,
    Text = "Local inspection only\nNo game actions are sent.",
    TextSize = 9,
    TextColor3 = Theme.muted,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Top,
}, sidebarBottom)

local main = create("Frame", {
    Position = UDim2.fromOffset(190, 0),
    Size = UDim2.new(1, -190, 1, 0),
    BackgroundColor3 = Theme.bg,
    BorderSizePixel = 0,
}, body)

local pageHeader = create("Frame", {
    Size = UDim2.new(1, 0, 0, 76),
    BackgroundTransparency = 1,
}, main)
local pageTitle = create("TextLabel", {
    Position = UDim2.fromOffset(25, 16),
    Size = UDim2.new(1, -250, 0, 27),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    Text = "Overview",
    TextSize = 21,
    TextColor3 = Theme.text,
    TextXAlignment = Enum.TextXAlignment.Left,
}, pageHeader)
local pageSubtitle = create("TextLabel", {
    Position = UDim2.fromOffset(26, 44),
    Size = UDim2.new(1, -250, 0, 17),
    BackgroundTransparency = 1,
    Font = Enum.Font.Gotham,
    Text = "Live game intelligence and session overview",
    TextSize = 10,
    TextColor3 = Theme.muted,
    TextXAlignment = Enum.TextXAlignment.Left,
}, pageHeader)

local refreshButton = create("TextButton", {
    AnchorPoint = Vector2.new(1, 0),
    Position = UDim2.new(1, -22, 0, 23),
    Size = UDim2.fromOffset(112, 31),
    BackgroundColor3 = Theme.amber,
    Text = "↻   REFRESH",
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    TextColor3 = Theme.bg,
    AutoButtonColor = false,
}, pageHeader)
corner(refreshButton, 8)

local pageArea = create("Frame", {
    Position = UDim2.fromOffset(18, 76),
    Size = UDim2.new(1, -36, 1, -92),
    BackgroundTransparency = 1,
    ClipsDescendants = true,
}, main)

local pages = {}
local navButtons = {}

local function makePage(name)
    local frame = create("ScrollingFrame", {
        Name = name,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = Theme.dim,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Visible = false,
    }, pageArea)
    create("UIListLayout", {
        Padding = UDim.new(0, 12),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, frame)
    pad(frame, 3, 4, 16, 2)
    pages[name] = frame
    return frame
end

local function card(parent, title, subtitle)
    local frame = create("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = Theme.panel,
        BorderSizePixel = 0,
    }, parent)
    corner(frame, 11)
    outline(frame, Theme.line, 1)
    pad(frame, 13, 14, 13, 14)
    create("UIListLayout", {
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, frame)
    create("TextLabel", {
        Size = UDim2.new(1, 0, 0, 17),
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold,
        Text = title,
        TextSize = 11,
        TextColor3 = Theme.amber,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, frame)
    if subtitle then
        create("TextLabel", {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            Font = Enum.Font.Gotham,
            Text = subtitle,
            TextSize = 10,
            TextColor3 = Theme.muted,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, frame)
    end
    return frame
end

local function textLine(parent, text, color, height)
    return create("TextLabel", {
        Size = UDim2.new(1, 0, 0, height or 20),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        Text = text,
        TextSize = 11,
        TextColor3 = color or Theme.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        TextWrapped = true,
    }, parent)
end

local function statCard(parent, title, value, detail, accent)
    local frame = create("Frame", {
        BackgroundColor3 = Theme.panel,
        BorderSizePixel = 0,
    }, parent)
    corner(frame, 10)
    outline(frame, Theme.line, 1)
    create("Frame", {
        Size = UDim2.new(0, 3, 1, -20),
        Position = UDim2.fromOffset(0, 10),
        BackgroundColor3 = accent or Theme.amber,
        BorderSizePixel = 0,
    }, frame)
    create("TextLabel", {
        Position = UDim2.fromOffset(13, 10),
        Size = UDim2.new(1, -24, 0, 15),
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold,
        Text = title,
        TextSize = 9,
        TextColor3 = Theme.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, frame)
    local val = create("TextLabel", {
        Position = UDim2.fromOffset(13, 29),
        Size = UDim2.new(1, -24, 0, 25),
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold,
        Text = value or "—",
        TextSize = 19,
        TextColor3 = Theme.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, frame)
    local sub = create("TextLabel", {
        Position = UDim2.fromOffset(13, 56),
        Size = UDim2.new(1, -24, 0, 14),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        Text = detail or "",
        TextSize = 9,
        TextColor3 = Theme.dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, frame)
    return {Frame = frame, Value = val, Detail = sub}
end

local function button(parent, label, callback, color)
    local b = create("TextButton", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = color or Theme.panel2,
        Text = label,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextColor3 = Theme.text,
        AutoButtonColor = false,
    }, parent)
    corner(b, 7)
    outline(b, Theme.line, 1)
    b.MouseEnter:Connect(function() tween(b, 0.12, {BackgroundColor3 = Theme.hover}) end)
    b.MouseLeave:Connect(function() tween(b, 0.12, {BackgroundColor3 = color or Theme.panel2}) end)
    b.MouseButton1Click:Connect(callback)
    return b
end

local function grid(parent, columns, cellHeight)
    local holder = create("Frame", {
        Size = UDim2.new(1, 0, 0, cellHeight),
        BackgroundTransparency = 1,
    }, parent)
    create("UIGridLayout", {
        CellPadding = UDim2.fromOffset(10, 10),
        CellSize = UDim2.new(1 / columns, -((columns - 1) * 10) / columns, 0, cellHeight),
        FillDirectionMaxCells = columns,
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, holder)
    return holder
end

local logCard, logHolder
local function log(message, color)
    local stamp = os.date("%H:%M:%S")
    table.insert(State.logs, 1, {Text = "[" .. stamp .. "] " .. tostring(message), Color = color or Theme.muted})
    while #State.logs > 80 do table.remove(State.logs) end
    if logHolder then
        for _, child in ipairs(logHolder:GetChildren()) do
            if child:IsA("TextLabel") then child:Destroy() end
        end
        for i = 1, math.min(#State.logs, 14) do
            local item = State.logs[i]
            textLine(logHolder, item.Text, item.Color, 17)
        end
    end
end

-- Overview
local overview = makePage("Overview")
local overviewStats = grid(overview, 4, 82)
local cashStat = statCard(overviewStats, "PLAYER CASH", "Not connected", "Profile.Economy.Money", Theme.green)
local netStat = statCard(overviewStats, "NET WORTH", "Not connected", "Uses game Networth.Compute", Theme.amber)
local garageStat = statCard(overviewStats, "GARAGE", "Not connected", "Stored vehicles / capacity", Theme.blue)
local promptStat = statCard(overviewStats, "PROMPTS", "0", "Local workspace inventory", Theme.purple)

local overviewLower = grid(overview, 2, 206)
local activityCard = card(overviewLower, "SESSION & ECONOMY", "Read-only snapshot from the optional parent-script integration.")
local activityLines = {}
for _, labelText in ipairs({"Bought: —   Sold: —", "Spent: —   Earned: —", "Repairs: —   Wheels: —   Paints: —", "Best recorded profit: —", "Profile status: Waiting for context"}) do
    table.insert(activityLines, textLine(activityCard, labelText, Theme.text, 20))
end
local healthCard = card(overviewLower, "RESEARCH STATUS", "Local observations are not proof of a server-side vulnerability.")
local healthLines = {}
for _, labelText in ipairs({"Remote inventory: Not scanned", "Prompt inventory: Not scanned", "Player attributes: Ready to inspect", "Security conclusion: No verdict"}) do
    table.insert(healthLines, textLine(healthCard, labelText, Theme.muted, 20))
end

logCard = card(overview, "ACTIVITY CONSOLE", "Recent ZENX operations")
logHolder = create("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
}, logCard)
create("UIListLayout", {Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder}, logHolder)
log("ZENX initialized in read-only mode.", Theme.green)

-- Vehicles
local vehiclesPage = makePage("Vehicles")
local vehicleSummary = card(vehiclesPage, "GARAGE INTELLIGENCE", "Data comes from profile.Garage.Vehicles when a context adapter is connected.")
local vehicleSummaryText = textLine(vehicleSummary, "Connect the game-data adapter to populate vehicle records.", Theme.muted, 22)
local vehicleListCard = card(vehiclesPage, "STORED VEHICLES", "Stored vehicle records only; no take-out, purchase, or sale actions.")
local vehicleRows = create("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
}, vehicleListCard)
create("UIListLayout", {Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder}, vehicleRows)

-- Market
local marketPage = makePage("Market")
local marketCard = card(marketPage, "JUNKYARD MARKET SCAN", "Read-only scan of tagged JunkVehicle models and their visible attributes.")
local marketInfo = textLine(marketCard, "No scan performed yet.", Theme.muted, 20)
local marketRows = create("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
}, marketCard)
create("UIListLayout", {Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder}, marketRows)

-- Recon
local reconPage = makePage("Recon")
local reconSummary = grid(reconPage, 3, 78)
local remoteCountStat = statCard(reconSummary, "REMOTE OBJECTS", "0", "ReplicatedStorage", Theme.blue)
local promptCountStat = statCard(reconSummary, "PROXIMITY PROMPTS", "0", "Workspace descendants", Theme.purple)
local tagCountStat = statCard(reconSummary, "PROMPT TAGS", "0", "Unique CollectionService tags", Theme.amber)

local reconCard = card(reconPage, "REMOTE INVENTORY", "Names and classes only. ZENX never fires or invokes discovered remotes.")
local searchBox = create("TextBox", {
    Size = UDim2.new(1, 0, 0, 32),
    BackgroundColor3 = Theme.bg,
    BorderSizePixel = 0,
    PlaceholderText = "Filter by remote name or class...",
    PlaceholderColor3 = Theme.dim,
    Text = "",
    TextColor3 = Theme.text,
    Font = Enum.Font.Gotham,
    TextSize = 10,
    ClearTextOnFocus = false,
    TextXAlignment = Enum.TextXAlignment.Left,
}, reconCard)
corner(searchBox, 7)
outline(searchBox, Theme.line, 1)
pad(searchBox, 0, 9, 0, 9)
local remoteRows = create("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
}, reconCard)
create("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder}, remoteRows)

local promptCard = card(reconPage, "PROMPT INVENTORY", "Prompt paths, enabled state, hold duration, and tags. No prompt activation.")
local promptRows = create("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
}, promptCard)
create("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder}, promptRows)

-- Security
local securityPage = makePage("Security")
local securityCard = card(securityPage, "LOCAL SECURITY OBSERVATIONS", "These checks are indicators for authorized review, not proof that a server accepts forged state.")
local securityRows = create("Frame", {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
}, securityCard)
create("UIListLayout", {Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder}, securityRows)

local notesCard = card(securityPage, "IMPORTANT INTERPRETATION", "Client-side visibility does not establish server-side trust.")
textLine(notesCard, "• A RemoteEvent existing in ReplicatedStorage does not mean it is unprotected.", Theme.muted, 20)
textLine(notesCard, "• A local Player attribute change does not prove the server accepts that value.", Theme.muted, 20)
textLine(notesCard, "• A prompt's Enabled property is only a client-visible observation.", Theme.muted, 20)
textLine(notesCard, "• Confirm validation only in a game you own or an authorized test environment.", Theme.muted, 20)

-- Settings
local settingsPage = makePage("Settings")
local settingsCard = card(settingsPage, "ZENX CONFIGURATION", "This build keeps settings in memory for the current session.")
local contextStatus = textLine(settingsCard, "Context adapter: Not connected", Theme.muted, 20)
local refreshRateText = textLine(settingsCard, "Dashboard refresh: 2 seconds", Theme.muted, 20)
button(settingsCard, "RECONNECT CONTEXT", function()
    Context = rawget(_G, "ZENX_CONTEXT")
    contextStatus.Text = Context and "Context adapter: Detected" or "Context adapter: Not connected"
    log(Context and "Context adapter detected." or "No ZENX_CONTEXT found.", Context and Theme.green or Theme.red)
end)
button(settingsCard, "RUN ALL READ-ONLY SCANS", function()
    -- Assigned after scanner definitions.
    if State.RunAllScans then State.RunAllScans() end
end, Theme.panel3)
button(settingsCard, "CLOSE ZENX", function()
    gui:Destroy()
    _G.__ZENX_GUI = nil
end, Theme.panel3)

local navItems = {
    {Name = "Overview", Icon = "◈", Hint = "Dashboard"},
    {Name = "Vehicles", Icon = "▣", Hint = "Garage & condition"},
    {Name = "Market", Icon = "⌕", Hint = "Junkyard candidates"},
    {Name = "Recon", Icon = "⌘", Hint = "Remotes & prompts"},
    {Name = "Security", Icon = "◇", Hint = "Audit observations"},
    {Name = "Settings", Icon = "⚙", Hint = "Configuration"},
}

local function selectPage(name)
    State.page = name
    for pageName, frame in pairs(pages) do
        frame.Visible = pageName == name
    end
    for itemName, btn in pairs(navButtons) do
        local active = itemName == name
        btn.BackgroundColor3 = active and Theme.panel3 or Theme.panel
        btn.TextColor3 = active and Theme.amber or Theme.muted
        local strokeObj = btn:FindFirstChildOfClass("UIStroke")
        if strokeObj then strokeObj.Color = active and Theme.amber2 or Theme.line end
    end
    pageTitle.Text = name
    local subtitles = {
        Overview = "Live game intelligence and session overview",
        Vehicles = "Stored vehicles, condition, and valuation",
        Market = "Visible junkyard candidates and estimated margins",
        Recon = "Read-only remote and prompt inventory",
        Security = "Client-side observations and validation notes",
        Settings = "ZENX configuration and connection status",
    }
    pageSubtitle.Text = subtitles[name] or ""
end

for _, item in ipairs(navItems) do
    local b = create("TextButton", {
        Size = UDim2.new(1, 0, 0, 39),
        BackgroundColor3 = Theme.panel,
        Text = item.Icon .. "     " .. item.Name,
        Font = Enum.Font.GothamSemibold,
        TextSize = 11,
        TextColor3 = Theme.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
        AutoButtonColor = false,
    }, navHolder)
    corner(b, 8)
    local s = outline(b, Theme.line, 1)
    pad(b, 0, 8, 0, 11)
    b.MouseEnter:Connect(function()
        if State.page ~= item.Name then tween(b, 0.12, {BackgroundColor3 = Theme.panel2}) end
    end)
    b.MouseLeave:Connect(function()
        if State.page ~= item.Name then tween(b, 0.12, {BackgroundColor3 = Theme.panel}) end
    end)
    b.MouseButton1Click:Connect(function() selectPage(item.Name) end)
    navButtons[item.Name] = b
end

-- Scanners: inventory only, never dispatch actions.
local function scanRemotes()
    local found = {}
    for _, obj in ipairs(ReplicatedStorage:GetDescendants()) do
        if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") or obj:IsA("UnreliableRemoteEvent") then
            table.insert(found, {
                Name = obj.Name,
                Class = obj.ClassName,
                Path = obj:GetFullName(),
            })
        end
    end
    table.sort(found, function(a, b) return a.Path < b.Path end)
    State.remotes = found
    remoteCountStat.Value.Text = tostring(#found)
    log(("Remote inventory scanned: %d objects. No remotes were called."):format(#found), Theme.green)
end

local function scanPrompts()
    local found, tagCounts = {}, {}
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("ProximityPrompt") then
            local tags = CollectionService:GetTags(obj)
            for _, tag in ipairs(tags) do tagCounts[tag] = (tagCounts[tag] or 0) + 1 end
            table.insert(found, {
                Name = obj.Name,
                Path = obj:GetFullName(),
                Enabled = obj.Enabled,
                Hold = obj.HoldDuration,
                Distance = obj.MaxActivationDistance,
                Tags = tags,
            })
        end
    end
    table.sort(found, function(a, b) return a.Path < b.Path end)
    State.prompts = found
    State.tags = tagCounts
    promptCountStat.Value.Text = tostring(#found)
    tagCountStat.Value.Text = tostring((function() local n=0 for _ in pairs(tagCounts) do n+=1 end return n end)())
    promptStat.Value.Text = tostring(#found)
    promptStat.Detail.Text = "Workspace prompt inventory"
    State.lastScan = os.date("%H:%M:%S")
    local uniqueTagCount = 0
    for _ in pairs(tagCounts) do uniqueTagCount += 1 end
    log(("Prompt scan complete: %d prompts, %d unique tags."):format(#found, uniqueTagCount), Theme.green)
end

local function clearRows(frame)
    for _, child in ipairs(frame:GetChildren()) do
        if child:IsA("TextLabel") or child:IsA("Frame") then child:Destroy() end
    end
end

local function renderRemotes()
    clearRows(remoteRows)
    local query = string.lower(searchBox.Text or "")
    local count = 0
    for _, entry in ipairs(State.remotes) do
        local haystack = string.lower(entry.Name .. " " .. entry.Class .. " " .. entry.Path)
        if query == "" or string.find(haystack, query, 1, true) then
            local row = create("Frame", {
                Size = UDim2.new(1, 0, 0, 42),
                BackgroundColor3 = Theme.panel2,
                BorderSizePixel = 0,
            }, remoteRows)
            corner(row, 7)
            create("TextLabel", {
                Position = UDim2.fromOffset(10, 5),
                Size = UDim2.new(1, -115, 0, 15),
                BackgroundTransparency = 1,
                Font = Enum.Font.GothamSemibold,
                Text = entry.Name,
                TextSize = 10,
                TextColor3 = Theme.text,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
            }, row)
            create("TextLabel", {
                Position = UDim2.fromOffset(10, 22),
                Size = UDim2.new(1, -20, 0, 13),
                BackgroundTransparency = 1,
                Font = Enum.Font.Code,
                Text = entry.Path,
                TextSize = 8,
                TextColor3 = Theme.dim,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
            }, row)
            local pill = create("TextLabel", {
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -8, 0.5, 0),
                Size = UDim2.fromOffset(92, 20),
                BackgroundColor3 = Theme.bg,
                Text = entry.Class,
                Font = Enum.Font.GothamBold,
                TextSize = 8,
                TextColor3 = Theme.blue,
            }, row)
            corner(pill, 6)
            count += 1
        end
    end
    if count == 0 then textLine(remoteRows, "No matching remotes. Run a scan first.", Theme.dim, 22) end
end

local function renderPrompts()
    clearRows(promptRows)
    for i, entry in ipairs(State.prompts) do
        if i > 100 then
            textLine(promptRows, ("Showing first 100 of %d prompts."):format(#State.prompts), Theme.dim, 20)
            break
        end
        local tagText = #entry.Tags > 0 and table.concat(entry.Tags, ", ") or "No tags"
        textLine(promptRows, string.format("%s  |  %s  |  hold %.2fs  |  %.0f studs", entry.Name, entry.Enabled and "Enabled" or "Disabled", entry.Hold, entry.Distance), entry.Enabled and Theme.text or Theme.red, 18)
        textLine(promptRows, entry.Path .. "  ·  " .. tagText, Theme.dim, 16)
    end
    if #State.prompts == 0 then textLine(promptRows, "No prompts found. Run a scan first.", Theme.dim, 20) end
end

searchBox:GetPropertyChangedSignal("Text"):Connect(renderRemotes)

local function scanSecurity()
    clearRows(securityRows)
    local attrs = Player:GetAttributes()
    local rank = attrs.Rank
    local denyCount, destroyCount = 0, 0
    for key in pairs(attrs) do
        if string.sub(key, 1, 11) == "DenyPrompt_" then denyCount += 1 end
        if string.sub(key, 1, 14) == "DestroyPrompt_" then destroyCount += 1 end
    end
    local checks = {
        {"Local Rank attribute", rank ~= nil and tostring(rank) or "Not present", Theme.muted},
        {"DenyPrompt_* attributes", tostring(denyCount), Theme.muted},
        {"DestroyPrompt_* attributes", tostring(destroyCount), Theme.muted},
        {"Remote objects inventoried", tostring(#State.remotes), Theme.blue},
        {"Proximity prompts inventoried", tostring(#State.prompts), Theme.blue},
        {"Server validation status", "Unknown — client dump cannot confirm", Theme.amber},
    }
    for _, row in ipairs(checks) do
        local line = create("Frame", {
            Size = UDim2.new(1, 0, 0, 31),
            BackgroundColor3 = Theme.panel2,
            BorderSizePixel = 0,
        }, securityRows)
        corner(line, 7)
        create("TextLabel", {
            Position = UDim2.fromOffset(10, 0),
            Size = UDim2.new(0.48, -10, 1, 0),
            BackgroundTransparency = 1,
            Font = Enum.Font.GothamSemibold,
            Text = row[1],
            TextSize = 10,
            TextColor3 = Theme.text,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, line)
        create("TextLabel", {
            Position = UDim2.new(0.48, 0, 0, 0),
            Size = UDim2.new(0.52, -10, 1, 0),
            BackgroundTransparency = 1,
            Font = Enum.Font.Gotham,
            Text = row[2],
            TextSize = 9,
            TextColor3 = row[3],
            TextXAlignment = Enum.TextXAlignment.Right,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, line)
    end
    healthLines[1].Text = "Remote inventory: " .. tostring(#State.remotes) .. " objects"
    healthLines[2].Text = "Prompt inventory: " .. tostring(#State.prompts) .. " objects"
    healthLines[3].Text = "Player attributes: inspected"
    healthLines[4].Text = "Security conclusion: server validation unknown"
end

local function getSnapshot()
    Context = rawget(_G, "ZENX_CONTEXT")
    if type(Context) ~= "table" or type(Context.GetProfile) ~= "function" then return nil end
    local profile = safeCall(Context.GetProfile)
    if type(profile) ~= "table" then return nil end

    local economy = type(profile.Economy) == "table" and profile.Economy or {}
    local garage = type(profile.Garage) == "table" and profile.Garage or {}
    local vehicles = type(garage.Vehicles) == "table" and garage.Vehicles or {}
    local count, totalValue = 0, 0
    local vehicleRowsData = {}
    local vehicleData = type(Context.VehicleData) == "table" and Context.VehicleData or {}
    local pricing = type(Context.Pricing) == "table" and Context.Pricing or {}

    for id, record in pairs(vehicles) do
        if type(record) == "table" then
            count += 1
            local key = record.VehicleName
            local info = key and vehicleData[key]
            local display = info and tostring(info.DisplayName or key) or tostring(key or "Unknown vehicle")
            local value, condition
            if key and type(pricing.ComputeStoredValue) == "function" then
                value = tonumber(safeCall(pricing.ComputeStoredValue, key, record))
            end
            if key and type(pricing.ComputeStoredCondition) == "function" then
                condition = tonumber(safeCall(pricing.ComputeStoredCondition, key, record))
            end
            if value then totalValue += value end
            table.insert(vehicleRowsData, {
                Id = tostring(id),
                Name = display,
                Key = tostring(key or "?"),
                Garage = tostring(record.Garage or "Default"),
                Value = value,
                Condition = condition,
            })
        end
    end
    table.sort(vehicleRowsData, function(a, b) return a.Name < b.Name end)

    local netWorth
    if type(Context.Networth) == "table" and type(Context.Networth.Compute) == "function" then
        netWorth = tonumber(safeCall(Context.Networth.Compute, profile))
    end

    local capacity
    local generalData = Context.GeneralData
    local slotData = type(generalData) == "table" and type(generalData.Garages) == "table" and generalData.Garages.Slots
    if type(slotData) == "table" then
        capacity = tonumber(type(slotData.Default) == "table" and slotData.Default.Slots) or 0
        local owned = type(garage.OwnedGarages) == "table" and garage.OwnedGarages or {}
        for k, v in pairs(owned) do
            local garageName = type(k) == "string" and k or v
            if type(garageName) == "string" and garageName ~= "Default" and v then
                local info = slotData[garageName]
                if type(info) == "table" then capacity += tonumber(info.Slots) or 0 end
            end
        end
    end

    local stats = type(Context.Stats) == "table" and Context.Stats or {}
    local inventory = type(profile.Inventory) == "table" and profile.Inventory or {}
    local parts = type(inventory.CarParts) == "table" and inventory.CarParts or {}
    local partCount = 0
    for _ in pairs(parts) do partCount += 1 end

    return {
        Money = tonumber(economy.Money),
        NetWorth = netWorth,
        GarageCount = count,
        GarageCapacity = capacity,
        GarageValue = totalValue,
        Vehicles = vehicleRowsData,
        PartCount = partCount,
        Stats = stats,
    }
end

local function renderVehicles(snapshot)
    clearRows(vehicleRows)
    if not snapshot then
        vehicleSummaryText.Text = "Context not connected. See the integration instructions at the top of this file."
        textLine(vehicleRows, "No vehicle data available.", Theme.muted, 22)
        return
    end
    vehicleSummaryText.Text = string.format("%d stored vehicles  ·  estimated stored value %s  ·  %d inventory parts", snapshot.GarageCount, money(snapshot.GarageValue), snapshot.PartCount)
    for _, v in ipairs(snapshot.Vehicles) do
        local row = create("Frame", {
            Size = UDim2.new(1, 0, 0, 46),
            BackgroundColor3 = Theme.panel2,
            BorderSizePixel = 0,
        }, vehicleRows)
        corner(row, 7)
        create("TextLabel", {
            Position = UDim2.fromOffset(10, 5),
            Size = UDim2.new(0.48, -10, 0, 16),
            BackgroundTransparency = 1,
            Font = Enum.Font.GothamSemibold,
            Text = v.Name,
            TextSize = 10,
            TextColor3 = Theme.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)
        create("TextLabel", {
            Position = UDim2.fromOffset(10, 23),
            Size = UDim2.new(0.48, -10, 0, 13),
            BackgroundTransparency = 1,
            Font = Enum.Font.Gotham,
            Text = v.Garage .. "  ·  ID " .. v.Id,
            TextSize = 8,
            TextColor3 = Theme.dim,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, row)
        create("TextLabel", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -10, 0.5, 0),
            Size = UDim2.new(0.48, -10, 0, 18),
            BackgroundTransparency = 1,
            Font = Enum.Font.GothamBold,
            Text = v.Value and money(v.Value) or "Value unavailable",
            TextSize = 10,
            TextColor3 = Theme.green,
            TextXAlignment = Enum.TextXAlignment.Right,
        }, row)
    end
end

local function scanMarket()
    clearRows(marketRows)
    local ctx = rawget(_G, "ZENX_CONTEXT")
    local vehicleData = type(ctx) == "table" and type(ctx.VehicleData) == "table" and ctx.VehicleData or {}
    local pricing = type(ctx) == "table" and type(ctx.Pricing) == "table" and ctx.Pricing or {}
    local junkConstants = type(ctx) == "table" and type(ctx.JunkConstants) == "table" and ctx.JunkConstants or {}
    local tag = junkConstants.JunkVehicleTag or "JunkVehicle"
    local nameAttr = junkConstants.VehicleNameAttribute or "VehicleName"
    local priceAttr = junkConstants.PriceAttribute or "JunkPrice"
    local tierAttr = junkConstants.TierAttribute or "JunkTier"
    local candidates = {}

    for _, model in ipairs(CollectionService:GetTagged(tag)) do
        if model:IsA("Model") and model:IsDescendantOf(Workspace) then
            local key = model:GetAttribute(nameAttr)
            local price = tonumber(model:GetAttribute(priceAttr))
            local info = key and vehicleData[key]
            if type(info) == "table" and price and price > 0 then
                local sell
                if type(pricing.ComputeSellPayout) == "function" then
                    sell = tonumber(safeCall(pricing.ComputeSellPayout, key, 1, 1))
                end
                if not sell then
                    local base = tonumber(info.Price) or 0
                    local rate = math.clamp(tonumber(info.Profit) or 0, 0, 0.95)
                    sell = math.floor(base * (1 + rate))
                end
                table.insert(candidates, {
                    Name = tostring(info.DisplayName or key),
                    Tier = tonumber(model:GetAttribute(tierAttr)) or tonumber(info.Tier) or 0,
                    Price = price,
                    Sell = sell,
                    Profit = sell - price,
                })
            end
        end
    end
    table.sort(candidates, function(a, b) return a.Profit > b.Profit end)
    marketInfo.Text = ("Found %d visible tagged candidates. Values are estimates; no purchase actions are available."):format(#candidates)
    if #candidates == 0 then
        textLine(marketRows, "No candidates found, or game-data context is not connected.", Theme.muted, 22)
    end
    for i, entry in ipairs(candidates) do
        if i > 60 then break end
        local line = textLine(marketRows, string.format("%02d   %s   ·   T%d   ·   Cost %s   ·   Est. sale %s   ·   Margin %s",
            i, entry.Name, entry.Tier, money(entry.Price), money(entry.Sell), money(entry.Profit)), entry.Profit >= 0 and Theme.green or Theme.red, 20)
        line.TextSize = 9
    end
    log(("Market scan complete: %d visible candidates."):format(#candidates), Theme.green)
end

local function refreshDashboard()
    Context = rawget(_G, "ZENX_CONTEXT")
    local snapshot = getSnapshot()
    State.snapshot = snapshot
    if snapshot then
        cashStat.Value.Text = money(snapshot.Money)
        netStat.Value.Text = snapshot.NetWorth and money(snapshot.NetWorth) or "Unavailable"
        garageStat.Value.Text = tostring(snapshot.GarageCount) .. " / " .. (snapshot.GarageCapacity and tostring(snapshot.GarageCapacity) or "?")
        cashStat.Detail.Text = "Profile.Economy.Money"
        netStat.Detail.Text = snapshot.NetWorth and "Game-provided Networth.Compute" or "Networth module unavailable"
        garageStat.Detail.Text = money(snapshot.GarageValue) .. " estimated stored value"
        local s = snapshot.Stats
        activityLines[1].Text = string.format("Bought: %s   Sold: %s", tostring(s.Bought or 0), tostring(s.Sold or 0))
        activityLines[2].Text = string.format("Spent: %s   Earned: %s", money(s.Spent), money(s.Earned))
        activityLines[3].Text = string.format("Repairs: %s   Wheels: %s   Paints: %s", tostring(s.Repaired or 0), tostring(s.Wheels or 0), tostring(s.Painted or 0))
        activityLines[4].Text = "Best recorded profit: " .. money(s.BestProfit)
        activityLines[5].Text = "Profile status: Connected"
        contextStatus.Text = "Context adapter: Connected"
        renderVehicles(snapshot)
    else
        cashStat.Value.Text = "Not connected"
        netStat.Value.Text = "Not connected"
        garageStat.Value.Text = "Not connected"
        activityLines[5].Text = "Profile status: Waiting for context"
        contextStatus.Text = "Context adapter: Not connected"
        renderVehicles(nil)
    end
    healthLines[1].Text = "Remote inventory: " .. tostring(#State.remotes) .. " objects"
    healthLines[2].Text = "Prompt inventory: " .. tostring(#State.prompts) .. " objects"
    healthLines[3].Text = "Player attributes: available"
    healthLines[4].Text = "Security conclusion: server validation unknown"
end

State.RunAllScans = function()
    if State.scanBusy then return end
    State.scanBusy = true

    local jobs = {
        {"Remote scan", scanRemotes},
        {"Prompt scan", scanPrompts},
        {"Remote rendering", renderRemotes},
        {"Prompt rendering", renderPrompts},
        {"Security inspection", scanSecurity},
        {"Market scan", scanMarket},
        {"Dashboard refresh", refreshDashboard},
    }

    for _, job in ipairs(jobs) do
        local ok, err = pcall(job[2])
        if not ok then
            log(job[1] .. " failed: " .. tostring(err), Theme.red)
        end
    end

    State.scanBusy = false
    log("Read-only scan cycle finished.", Theme.green)
end

refreshButton.MouseButton1Click:Connect(function()
    refreshDashboard()
    if State.page == "Recon" then
        scanRemotes()
        scanPrompts()
        renderRemotes()
        renderPrompts()
    elseif State.page == "Security" then
        scanSecurity()
    elseif State.page == "Market" then
        scanMarket()
    end
    log("Dashboard refreshed.", Theme.green)
end)

local collapsed = false
minimize.MouseButton1Click:Connect(function()
    collapsed = not collapsed
    body.Visible = not collapsed
    root.Size = collapsed and UDim2.fromOffset(1040, 65) or UDim2.fromOffset(1040, 690)
    minimize.Text = collapsed and "+" or "—"
end)
close.MouseButton1Click:Connect(function()
    gui:Destroy()
    _G.__ZENX_GUI = nil
end)

-- Drag window from titlebar
local dragging, dragStart, startPosition
topbar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPosition = root.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        root.Position = UDim2.new(startPosition.X.Scale, startPosition.X.Offset + delta.X, startPosition.Y.Scale, startPosition.Y.Offset + delta.Y)
    end
end)

selectPage("Overview")
refreshDashboard()
task.delay(1, function()
    if not gui.Parent then return end
    State.RunAllScans()
end)

-- Keep profile cards current without rescanning the whole world every frame.
task.spawn(function()
    while gui.Parent do
        task.wait(2)
        if not gui.Parent then break end
        local ok, err = pcall(refreshDashboard)
        if not ok then
            log("Dashboard refresh failed: " .. tostring(err), Theme.red)
        end
    end
end)

log("Use Recon to inspect object names and paths; no remote calls are made.", Theme.muted)
