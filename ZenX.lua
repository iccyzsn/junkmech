-- ZENX Phone — tool-activated workspace scanner
-- file: zenx_phone.lua | game: Junk Mechanics | target: Roblox client (executor / LocalScript)
-- local-only. no RemoteEvents. no WindUI dependency.

local Players      = game:GetService("Players")
local UIS          = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService   = game:GetService("RunService")
local player       = Players.LocalPlayer
local playerGui    = player:WaitForChild("PlayerGui")

-- ============================================================
-- CLEANUP
-- ============================================================
for _, g in ipairs(playerGui:GetChildren()) do
  if g.Name == "ZENXPhoneGui" then g:Destroy() end
end
local function destroyTool(parent)
  if not parent then return end
  local t = parent:FindFirstChild("ZENX Phone")
  if t then t:Destroy() end
end
destroyTool(player:FindFirstChildOfClass("Backpack"))
if player.Character then destroyTool(player.Character) end

-- ============================================================
-- THEME
-- ============================================================
local T = {
  bg       = Color3.fromRGB(6, 10, 20),
  surface  = Color3.fromRGB(14, 22, 38),
  surface2 = Color3.fromRGB(20, 30, 50),
  surface3 = Color3.fromRGB(28, 40, 66),
  ink      = Color3.fromRGB(240, 248, 255),
  muted    = Color3.fromRGB(140, 165, 200),
  line     = Color3.fromRGB(44, 68, 108),
  accent   = Color3.fromRGB(0, 212, 255),
  accent2  = Color3.fromRGB(0, 120, 220),
  cyan     = Color3.fromRGB(80, 230, 255),
  green    = Color3.fromRGB(34, 211, 168),
  amber    = Color3.fromRGB(255, 180, 84),
  red      = Color3.fromRGB(255, 100, 125),
  white    = Color3.fromRGB(255, 255, 255),
}

-- ============================================================
-- PRIMITIVES
-- ============================================================
local function mk(c, p)
  local i = Instance.new(c)
  for k, v in pairs(p or {}) do if k ~= "Parent" then i[k] = v end end
  if p and p.Parent then i.Parent = p.Parent end
  return i
end
local function fr(p) return mk("Frame", p) end
local function lb(p) return mk("TextLabel", p) end
local function bt(p) return mk("TextButton", p) end
local function tx(p) return mk("TextBox", p) end
local function sc(p) return mk("ScrollingFrame", p) end

local function crn(p, r) local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r or 8); c.Parent = p; return c end
local function str(p, col, t, tr) local s = Instance.new("UIStroke"); s.Color = col or T.white; s.Thickness = t or 1; s.Transparency = tr or 0; s.Parent = p; return s end
local function grd(p, c1, c2, rot) local g = Instance.new("UIGradient"); g.Color = ColorSequence.new(c1, c2 or c1); g.Rotation = rot or 90; g.Parent = p; return g end
local function pad(p, a, h, v)
  local pp = Instance.new("UIPadding")
  pp.PaddingTop = UDim.new(0, v or a); pp.PaddingBottom = UDim.new(0, v or a)
  pp.PaddingLeft = UDim.new(0, h or a); pp.PaddingRight = UDim.new(0, h or a)
  pp.Parent = p; return pp
end
local function lst(p, gap, dir)
  local l = Instance.new("UIListLayout")
  l.FillDirection = dir or Enum.FillDirection.Vertical
  l.Padding = UDim.new(0, gap or 6)
  l.SortOrder = Enum.SortOrder.LayoutOrder
  l.Parent = p; return l
end
local function money(n)
  local s = tostring(math.floor(tonumber(n) or 0))
  local out, c = "", 0
  for i = #s, 1, -1 do
    out = s:sub(i, i) .. out; c = c + 1
    if c % 3 == 0 and i > 1 then out = "," .. out end
  end
  return "$" .. out
end

-- ============================================================
-- SCANNER
-- ============================================================
local vehicles   = {}
local lastScanAt = 0
local scanBusy   = false
local scanCount  = 0

local function getPlayerPos()
  local char = player.Character
  if not char then return nil end
  local hrp = char:FindFirstChild("HumanoidRootPart")
  if hrp and hrp:IsA("BasePart") then return hrp.Position end
  return nil
end

local function isVehicleModel(model)
  if not model:IsA("Model") then return false end
  if player.Character == model then return false end
  for _, p in ipairs(Players:GetPlayers()) do
    if p.Character == model then return false end
  end
  for _, c in ipairs(model:GetDescendants()) do
    if c:IsA("VehicleSeat") then return true end
  end
  if model:GetAttribute("Tier") or model:GetAttribute("VehicleId") then return true end
  local n = model.Name:lower()
  if n:find("car") or n:find("vehicle") or n:find("truck") or n:find("tier") then return true end
  return false
end

local function vehiclePosition(model)
  if model.PrimaryPart and model.PrimaryPart:IsA("BasePart") then
    return model.PrimaryPart.Position
  end
  local ok, cf = pcall(function() return model:GetBoundingBox() end)
  if ok and cf then return cf.Position end
  for _, c in ipairs(model:GetDescendants()) do
    if c:IsA("BasePart") then return c.Position end
  end
  return nil
end

local function vehicleAttrs(model)
  local attrs = {}
  local ok, list = pcall(function() return model:GetAttributes() end)
  if ok and list then
    for name, value in pairs(list) do
      if name ~= "ClassName" and name ~= "Tags" then
        table.insert(attrs, {name = name, value = tostring(value)})
      end
    end
  end
  table.sort(attrs, function(a, b) return a.name < b.name end)
  return attrs
end

local function scanWorkspace()
  if scanBusy then return end
  scanBusy = true
  local playerPos = getPlayerPos()
  local found = {}
  local ok, descendants = pcall(function() return workspace:GetDescendants() end)
  if ok and descendants then
    for _, obj in ipairs(descendants) do
      if isVehicleModel(obj) then
        local pos = vehiclePosition(obj)
        local dist = 0
        if playerPos and pos then
          dist = math.floor((pos - playerPos).Magnitude)
        end
        table.insert(found, {
          model = obj,
          name = obj.Name,
          distance = dist,
          attrs = vehicleAttrs(obj),
          position = pos,
        })
      end
    end
  end
  table.sort(found, function(a, b) return a.distance < b.distance end)
  vehicles = found
  scanCount = scanCount + 1
  lastScanAt = os.clock()
  scanBusy = false
end

-- ============================================================
-- PHONE SHELL
-- ============================================================
local screenGui = mk("ScreenGui", {
  Name = "ZENXPhoneGui",
  ResetOnSpawn = false,
  IgnoreGuiInset = true,
  ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
  DisplayOrder = 500,
  Enabled = false,
  Parent = playerGui,
})

local camera = workspace.CurrentCamera
local vp = (camera and camera.ViewportSize) or Vector2.new(1280, 720)
if vp.X < 100 or vp.Y < 100 then vp = Vector2.new(1280, 720) end
local phoneW = 360
local phoneH = math.min(720, vp.Y - 60)

local phone = fr({
  Parent = screenGui, Name = "Phone",
  Size = UDim2.fromOffset(phoneW, phoneH),
  AnchorPoint = Vector2.new(1, 0.5),
  Position = UDim2.new(1, 20 + phoneW, 0.5, 0),
  BackgroundColor3 = T.bg,
  BorderSizePixel = 0,
  ClipsDescendants = true,
})
crn(phone, 32)
str(phone, T.line, 1.5, 0.3)
grd(phone, Color3.fromRGB(10, 16, 30), T.bg, 90)

-- Notch
local notch = fr({
  Parent = phone,
  Size = UDim2.fromOffset(90, 18),
  Position = UDim2.new(0.5, -45, 0, 8),
  BackgroundColor3 = Color3.fromRGB(4, 6, 12),
  BorderSizePixel = 0, ZIndex = 10,
})
crn(notch, 9)
str(notch, T.line, 1, 0.5)
fr({
  Parent = notch,
  Size = UDim2.fromOffset(34, 3),
  Position = UDim2.new(0.5, -17, 0.5, -1),
  BackgroundColor3 = Color3.fromRGB(20, 30, 50),
  BorderSizePixel = 0, ZIndex = 11,
})

-- Inner screen
local screen = fr({
  Parent = phone,
  Size = UDim2.new(1, -16, 1, -16),
  Position = UDim2.new(0, 8, 0, 8),
  BackgroundColor3 = Color3.fromRGB(10, 16, 30),
  BorderSizePixel = 0,
  ClipsDescendants = true,
})
crn(screen, 24)
grd(screen, Color3.fromRGB(14, 22, 40), Color3.fromRGB(6, 10, 20), 90)

-- Radial glow
local glow = fr({
  Parent = screen,
  Size = UDim2.fromOffset(420, 420),
  Position = UDim2.new(0.5, -210, 0, -100),
  BackgroundColor3 = T.accent,
  BackgroundTransparency = 0.96,
  BorderSizePixel = 0,
})
crn(glow, 999)

-- Status bar
local statusBar = fr({ Parent = screen, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 })
pad(statusBar, 0, 14, 2)
local clockLbl = lb({
  Parent = statusBar, Size = UDim2.new(0.5, 0, 1, 0),
  BackgroundTransparency = 1, Text = os.date("%H:%M"),
  Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = T.ink,
  TextXAlignment = Enum.TextXAlignment.Left,
})
lb({
  Parent = statusBar, Size = UDim2.new(0.5, 0, 1, 0),
  Position = UDim2.new(0.5, 0, 0, 0),
  BackgroundTransparency = 1, Text = "5G   ▮▮▮",
  Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = T.ink,
  TextXAlignment = Enum.TextXAlignment.Right,
})

-- Top bar
local topBar = fr({
  Parent = screen, Size = UDim2.new(1, 0, 0, 56),
  Position = UDim2.new(0, 0, 0, 20), BackgroundTransparency = 1,
})
pad(topBar, 0, 14, 8)

local brandMark = fr({ Parent = topBar, Size = UDim2.fromOffset(34, 34), BackgroundColor3 = T.accent, BorderSizePixel = 0 })
crn(brandMark, 11)
grd(brandMark, T.cyan, T.accent2, 135)
str(brandMark, T.accent, 1, 0.4)
lb({ Parent = brandMark, Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "Z",
  Font = Enum.Font.GothamBlack, TextSize = 17, TextColor3 = T.ink })

lb({ Parent = topBar, Size = UDim2.new(0, 130, 0, 16), Position = UDim2.new(0, 44, 0, 2),
  BackgroundTransparency = 1, Text = "ZENX", Font = Enum.Font.GothamBlack, TextSize = 15,
  TextColor3 = T.ink, TextXAlignment = Enum.TextXAlignment.Left })
lb({ Parent = topBar, Size = UDim2.new(0, 130, 0, 11), Position = UDim2.new(0, 44, 0, 19),
  BackgroundTransparency = 1, Text = "VEHICLE INTELLIGENCE", Font = Enum.Font.GothamBold,
  TextSize = 8, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left })

local closeBtn = bt({
  Parent = topBar, Size = UDim2.fromOffset(30, 30),
  Position = UDim2.new(1, -30, 0.5, -15),
  BackgroundColor3 = Color3.fromRGB(255, 255, 255),
  BackgroundTransparency = 0.94, BorderSizePixel = 0,
  Text = "✕", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = T.ink,
  AutoButtonColor = false,
})
crn(closeBtn, 9); str(closeBtn, T.line, 1, 0.6)

local refreshBtn = bt({
  Parent = topBar, Size = UDim2.fromOffset(30, 30),
  Position = UDim2.new(1, -64, 0.5, -15),
  BackgroundColor3 = Color3.fromRGB(255, 255, 255),
  BackgroundTransparency = 0.94, BorderSizePixel = 0,
  Text = "↻", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = T.accent,
  AutoButtonColor = false,
})
crn(refreshBtn, 9); str(refreshBtn, T.line, 1, 0.6)

-- Content
local content = fr({
  Parent = screen, Size = UDim2.new(1, -20, 1, -166),
  Position = UDim2.new(0, 10, 0, 76), BackgroundTransparency = 1,
})

-- Bottom nav
local navBar = fr({
  Parent = screen, Size = UDim2.new(1, -20, 0, 56),
  Position = UDim2.new(0, 10, 1, -64),
  BackgroundColor3 = Color3.fromRGB(12, 20, 36),
  BackgroundTransparency = 0.08, BorderSizePixel = 0,
})
crn(navBar, 16); str(navBar, T.line, 1, 0.4)
local navGrid = Instance.new("UIGridLayout")
navGrid.CellSize = UDim2.new(0.333, -3, 1, -8)
navGrid.CellPadding = UDim2.new(0, 4, 0, 0)
navGrid.SortOrder = Enum.SortOrder.LayoutOrder
navGrid.Parent = navBar
local navPad = Instance.new("UIPadding")
navPad.PaddingTop = UDim.new(0, 4); navPad.PaddingBottom = UDim.new(0, 4)
navPad.PaddingLeft = UDim.new(0, 4); navPad.PaddingRight = UDim.new(0, 4)
navPad.Parent = navBar

local NAV = {
  {key="overview", label="Home",     icon="⌂"},
  {key="vehicles", label="Vehicles", icon="◎"},
  {key="intel",    label="Intel",    icon="◆"},
}
local navBtns = {}
for i, item in ipairs(NAV) do
  local b = bt({
    Parent = navBar, Size = UDim2.new(1, 0, 1, 0),
    BackgroundColor3 = T.accent, BackgroundTransparency = 1,
    BorderSizePixel = 0, AutoButtonColor = false, Text = "",
    LayoutOrder = i,
  })
  crn(b, 12)
  lb({ Parent = b, Size = UDim2.new(1, 0, 0, 20), Position = UDim2.new(0, 0, 0.5, -18),
    BackgroundTransparency = 1, Text = item.icon, Font = Enum.Font.GothamBold,
    TextSize = 16, TextColor3 = T.muted })
  lb({ Parent = b, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 0.5, 2),
    BackgroundTransparency = 1, Text = item.label, Font = Enum.Font.GothamBold,
    TextSize = 9, TextColor3 = T.muted })
  navBtns[item.key] = b
end

-- ============================================================
-- PAGE FRAMES
-- ============================================================
local function newPage(name)
  local p = sc({
    Parent = content, Name = name,
    Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1, BorderSizePixel = 0,
    ScrollBarThickness = 2, ScrollBarImageColor3 = T.accent,
    ScrollBarImageTransparency = 0.4,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ScrollingDirection = Enum.ScrollingDirection.Y,
    Visible = false,
  })
  lst(p, 10)
  pad(p, 0, 2, 4)
  return p
end

local pages = {
  overview = newPage("overview"),
  vehicles = newPage("vehicles"),
  intel    = newPage("intel"),
}

-- ============================================================
-- SHARED UI HELPERS
-- ============================================================
local openVehicleDetail
local refreshVehicleList

local function sectionLabel(parent, text, order)
  local row = fr({ Parent = parent, Size = UDim2.new(1, 0, 0, 16),
    BackgroundTransparency = 1, LayoutOrder = order or 1 })
  lb({ Parent = row, Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
    Text = text:upper(), Font = Enum.Font.GothamBold, TextSize = 10,
    TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left })
  return row
end

local function glassCard(parent, height, order)
  local c = fr({
    Parent = parent, Size = UDim2.new(1, 0, 0, height),
    BackgroundColor3 = T.surface2, BackgroundTransparency = 0.15,
    BorderSizePixel = 0, LayoutOrder = order or 1,
  })
  crn(c, 14); str(c, T.line, 1, 0.35)
  grd(c, T.surface3, T.surface, 90)
  return c
end

local function statCard(parent, labelText, valueText, subText, accentColor, order)
  local c = fr({
    Parent = parent, Size = UDim2.new(0.5, -4, 0, 76),
    BackgroundColor3 = T.surface2, BackgroundTransparency = 0.15,
    BorderSizePixel = 0, LayoutOrder = order or 1,
  })
  crn(c, 12); str(c, T.line, 1, 0.35)
  grd(c, T.surface3, T.surface, 90)
  pad(c, 0, 10, 8)
  lb({ Parent = c, Size = UDim2.new(1, 0, 0, 11), BackgroundTransparency = 1,
    Text = labelText:upper(), Font = Enum.Font.GothamBold, TextSize = 8,
    TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left })
  lb({ Parent = c, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 0, 16),
    BackgroundTransparency = 1, Text = valueText, Font = Enum.Font.GothamBlack,
    TextSize = 20, TextColor3 = accentColor or T.ink,
    TextXAlignment = Enum.TextXAlignment.Left })
  lb({ Parent = c, Size = UDim2.new(1, 0, 0, 11), Position = UDim2.new(0, 0, 0, 42),
    BackgroundTransparency = 1, Text = subText, Font = Enum.Font.Gotham,
    TextSize = 9, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left })
  local dot = fr({ Parent = c, Size = UDim2.fromOffset(6, 6),
    Position = UDim2.new(1, -14, 0, 10),
    BackgroundColor3 = accentColor or T.accent, BorderSizePixel = 0 })
  crn(dot, 999); str(dot, accentColor or T.accent, 2, 0.5)
  return c
end

local function vehicleCard(parent, v, order, onSelect)
  local c = fr({
    Parent = parent, Size = UDim2.new(1, 0, 0, 64),
    BackgroundColor3 = T.surface2, BackgroundTransparency = 0.2,
    BorderSizePixel = 0, LayoutOrder = order or 1, Active = true,
  })
  crn(c, 12); str(c, T.line, 1, 0.4)
  grd(c, T.surface3, T.surface, 90)

  local tile = fr({ Parent = c, Size = UDim2.fromOffset(44, 44),
    Position = UDim2.new(0, 10, 0.5, -22),
    BackgroundColor3 = T.accent, BorderSizePixel = 0 })
  crn(tile, 10); grd(tile, T.cyan, T.accent2, 135); str(tile, T.accent, 1, 0.5)
  lb({ Parent = tile, Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
    Text = "🚗", Font = Enum.Font.GothamBold, TextSize = 20, TextColor3 = T.ink })

  lb({ Parent = c, Size = UDim2.new(1, -110, 0, 16), Position = UDim2.new(0, 62, 0, 10),
    BackgroundTransparency = 1, Text = v.name, Font = Enum.Font.GothamBold,
    TextSize = 12, TextColor3 = T.ink, TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd })

  local attrStr = ""
  if #v.attrs > 0 then
    attrStr = " · " .. v.attrs[1].name .. ":" .. v.attrs[1].value
  end
  lb({ Parent = c, Size = UDim2.new(1, -110, 0, 12), Position = UDim2.new(0, 62, 0, 28),
    BackgroundTransparency = 1, Text = v.distance .. "m" .. attrStr,
    Font = Enum.Font.Gotham, TextSize = 9, TextColor3 = T.muted,
    TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })

  local pill = fr({ Parent = c, Size = UDim2.fromOffset(50, 20),
    Position = UDim2.new(1, -58, 0.5, -10),
    BackgroundColor3 = T.accent, BackgroundTransparency = 0.85, BorderSizePixel = 0 })
  crn(pill, 6); str(pill, T.accent, 1, 0.5)
  lb({ Parent = pill, Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
    Text = v.distance .. "m", Font = Enum.Font.GothamBold, TextSize = 10,
    TextColor3 = T.cyan })

  c.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
      if onSelect then onSelect(v) end
    end
  end)
  return c
end

-- ============================================================
-- OVERVIEW
-- ============================================================
local function buildOverview()
  local page = pages.overview
  for _, c in ipairs(page:GetChildren()) do
    if c:IsA("GuiObject") then c:Destroy() end
  end

  local hero = fr({
    Parent = page, Size = UDim2.new(1, 0, 0, 116),
    BackgroundColor3 = T.surface2, BorderSizePixel = 0,
    ClipsDescendants = true, LayoutOrder = 1,
  })
  crn(hero, 16); str(hero, T.accent, 1, 0.55)
  grd(hero, Color3.fromRGB(18, 40, 80), Color3.fromRGB(8, 14, 28), 135)

  local hg = fr({ Parent = hero, Size = UDim2.fromOffset(200, 200),
    Position = UDim2.new(1, -80, 0, -80),
    BackgroundColor3 = T.accent, BackgroundTransparency = 0.92,
    BorderSizePixel = 0 })
  crn(hg, 999); str(hg, T.accent, 1, 0.85)

  pad(hero, 0, 14, 12)
  lb({ Parent = hero, Size = UDim2.new(1, 0, 0, 12), BackgroundTransparency = 1,
    Text = "⚡ VEHICLE PULSE", Font = Enum.Font.GothamBlack, TextSize = 10,
    TextColor3 = T.cyan, TextXAlignment = Enum.TextXAlignment.Left })
  lb({ Parent = hero, Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 0, 18),
    BackgroundTransparency = 1, Text = "Live scan", Font = Enum.Font.GothamBlack,
    TextSize = 24, TextColor3 = T.ink, TextXAlignment = Enum.TextXAlignment.Left })
  lb({ Parent = hero, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.new(0, 0, 0, 46),
    BackgroundTransparency = 1, Text = "Reading Workspace for vehicle-shaped models",
    Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = T.muted,
    TextXAlignment = Enum.TextXAlignment.Left })

  local pill = fr({ Parent = hero, Size = UDim2.fromOffset(0, 20),
    Position = UDim2.new(0, 0, 0, 80),
    BackgroundColor3 = T.green, BackgroundTransparency = 0.88,
    BorderSizePixel = 0, AutomaticSize = Enum.AutomaticSize.X })
  crn(pill, 999); str(pill, T.green, 1, 0.5); pad(pill, 0, 8, 0)
  local dot = fr({ Parent = pill, Size = UDim2.fromOffset(6, 6),
    Position = UDim2.new(0, 6, 0.5, -3),
    BackgroundColor3 = T.green, BorderSizePixel = 0 })
  crn(dot, 999)
  lb({ Parent = pill, Size = UDim2.new(0, 200, 1, 0), Position = UDim2.new(0, 16, 0, 0),
    BackgroundTransparency = 1, Text = "LIVE · " .. #vehicles .. " VEHICLES IN SCAN",
    Font = Enum.Font.GothamBold, TextSize = 9, TextColor3 = T.green,
    TextXAlignment = Enum.TextXAlignment.Left })

  local grid = fr({ Parent = page, Size = UDim2.new(1, 0, 0, 160),
    BackgroundTransparency = 1, LayoutOrder = 2 })
  local gl = Instance.new("UIGridLayout")
  gl.CellSize = UDim2.new(0.5, -4, 0.5, -4)
  gl.CellPadding = UDim2.new(0, 8, 0, 8)
  gl.SortOrder = Enum.SortOrder.LayoutOrder
  gl.Parent = grid

  local cash = 0
  local ls = player:FindFirstChild("leaderstats")
  if ls then
    local c = ls:FindFirstChild("Cash") or ls:FindFirstChild("Money") or ls:FindFirstChild("Coins")
    if c then cash = tonumber(c.Value) or 0 end
  end

  statCard(grid, "Player balance", money(cash), "Live wallet", T.green, 1)
  statCard(grid, "Tracked vehicles", tostring(#vehicles), "Workspace scan", T.cyan, 2)
  statCard(grid, "Closest target",
    vehicles[1] and (vehicles[1].distance .. "m") or "—",
    vehicles[1] and vehicles[1].name or "None yet", T.amber, 3)
  statCard(grid, "Scan cycles", tostring(scanCount),
    lastScanAt > 0 and ("Last: " .. math.floor(os.clock() - lastScanAt) .. "s ago") or "Not yet",
    T.accent, 4)

  sectionLabel(page, "Nearest vehicles", 3)

  local nearest = fr({ Parent = page, Size = UDim2.new(1, 0, 0, 0),
    BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4 })
  lst(nearest, 6)
  local shown = math.min(3, #vehicles)
  if shown == 0 then
    lb({ Parent = nearest, Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1,
      Text = "No vehicles detected. Tap ↻ to scan Workspace.",
      Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = T.muted,
      TextWrapped = true, LayoutOrder = 1 })
  else
    for i = 1, shown do
      vehicleCard(nearest, vehicles[i], i, function(v) openVehicleDetail(v) end)
    end
  end
end

-- ============================================================
-- VEHICLES PAGE
-- ============================================================
local vState = {search = "", sort = "distance"}
local vResultsFrame

local function buildVehiclesPage()
  local page = pages.vehicles
  for _, c in ipairs(page:GetChildren()) do
    if c:IsA("GuiObject") then c:Destroy() end
  end

  sectionLabel(page, "Nearby vehicles", 1)

  local searchWrap = fr({
    Parent = page, Size = UDim2.new(1, 0, 0, 34),
    BackgroundColor3 = T.surface, BackgroundTransparency = 0.15,
    BorderSizePixel = 0, LayoutOrder = 2,
  })
  crn(searchWrap, 9); str(searchWrap, T.line, 1, 0.4)
  local search = tx({
    Parent = searchWrap, Size = UDim2.new(1, -32, 1, 0),
    Position = UDim2.new(0, 32, 0, 0),
    BackgroundTransparency = 1, Text = vState.search,
    PlaceholderText = "Search name or attribute...",
    PlaceholderColor3 = T.muted, TextColor3 = T.ink,
    Font = Enum.Font.GothamMedium, TextSize = 11,
    ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
  })
  lb({ Parent = searchWrap, Size = UDim2.fromOffset(20, 34),
    Position = UDim2.new(0, 10, 0, 0),
    BackgroundTransparency = 1, Text = "⌕",
    Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = T.accent })

  local searchToken = 0
  search:GetPropertyChangedSignal("Text"):Connect(function()
    vState.search = search.Text
    searchToken = searchToken + 1
    local myToken = searchToken
    task.delay(0.15, function()
      if myToken == searchToken then refreshVehicleList() end
    end)
  end)

  local sortRow = fr({ Parent = page, Size = UDim2.new(1, 0, 0, 26),
    BackgroundTransparency = 1, LayoutOrder = 3 })
  lst(sortRow, 6, Enum.FillDirection.Horizontal)
  local sortLabels = {
    {key = "distance", label = "Distance"},
    {key = "name", label = "Name"},
    {key = "attrs", label = "Attributes"},
  }
  for i, s in ipairs(sortLabels) do
    local b = bt({
      Parent = sortRow, Size = UDim2.fromOffset(84, 24),
      BackgroundColor3 = vState.sort == s.key and T.accent or T.surface2,
      BackgroundTransparency = vState.sort == s.key and 0.2 or 0.3,
      BorderSizePixel = 0, Text = s.label, Font = Enum.Font.GothamBold,
      TextSize = 10, TextColor3 = vState.sort == s.key and T.ink or T.muted,
      AutoButtonColor = false, LayoutOrder = i,
    })
    crn(b, 7); str(b, T.line, 1, 0.5)
    b.MouseButton1Click:Connect(function()
      vState.sort = s.key
      buildVehiclesPage()
    end)
  end

  vResultsFrame = fr({ Parent = page, Size = UDim2.new(1, 0, 0, 0),
    BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4 })
  lst(vResultsFrame, 6)
  refreshVehicleList()
end

refreshVehicleList = function()
  if not vResultsFrame or not vResultsFrame.Parent then return end
  for _, c in ipairs(vResultsFrame:GetChildren()) do
    if c:IsA("GuiObject") then c:Destroy() end
  end
  local q = vState.search:lower()
  local list = {}
  for _, v in ipairs(vehicles) do
    local match = q == "" or v.name:lower():find(q, 1, true) ~= nil
    if not match then
      for _, a in ipairs(v.attrs) do
        if a.name:lower():find(q, 1, true) or a.value:lower():find(q, 1, true) then
          match = true; break
        end
      end
    end
    if match then table.insert(list, v) end
  end

  if vState.sort == "distance" then
    table.sort(list, function(a, b) return a.distance < b.distance end)
  elseif vState.sort == "name" then
    table.sort(list, function(a, b) return a.name < b.name end)
  else
    table.sort(list, function(a, b) return #a.attrs > #b.attrs end)
  end

  if #list == 0 then
    lb({ Parent = vResultsFrame, Size = UDim2.new(1, 0, 0, 60),
      BackgroundTransparency = 1,
      Text = q == "" and "No vehicles detected in Workspace.\nTap ↻ to scan again."
        or ('No vehicles match "' .. q .. '"'),
      Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = T.muted,
      TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center,
      LayoutOrder = 1 })
    return
  end

  for i, v in ipairs(list) do
    vehicleCard(vResultsFrame, v, i, function(vv) openVehicleDetail(vv) end)
  end
end

-- ============================================================
-- INTEL PAGE
-- ============================================================
local function buildIntelPage()
  local page = pages.intel
  for _, c in ipairs(page:GetChildren()) do
    if c:IsA("GuiObject") then c:Destroy() end
  end

  sectionLabel(page, "Session intel", 1)

  local infoCard = glassCard(page, 62, 2)
  pad(infoCard, 0, 12, 8)
  lb({ Parent = infoCard, Size = UDim2.new(1, 0, 0, 14), BackgroundTransparency = 1,
    Text = "Workspace scanner", Font = Enum.Font.GothamBold, TextSize = 12,
    TextColor3 = T.ink, TextXAlignment = Enum.TextXAlignment.Left })
  lb({ Parent = infoCard, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 0, 18),
    BackgroundTransparency = 1,
    Text = "Detects Models with VehicleSeat, Tier attributes, or name hints",
    Font = Enum.Font.Gotham, TextSize = 9, TextColor3 = T.muted,
    TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left })

  local statRow = fr({ Parent = page, Size = UDim2.new(1, 0, 0, 76),
    BackgroundTransparency = 1, LayoutOrder = 3 })
  local srg = Instance.new("UIGridLayout")
  srg.CellSize = UDim2.new(0.5, -4, 1, 0)
  srg.CellPadding = UDim2.new(0, 8, 0, 0)
  srg.SortOrder = Enum.SortOrder.LayoutOrder
  srg.Parent = statRow
  statCard(statRow, "Scan cycles", tostring(scanCount), "This session", T.accent, 1)
  statCard(statRow, "Last scan",
    lastScanAt > 0 and (math.floor(os.clock() - lastScanAt) .. "s ago") or "—",
    "Auto every 4s", T.cyan, 2)

  sectionLabel(page, "Data sources", 4)
  local srcCard = glassCard(page, 130, 5)
  pad(srcCard, 0, 12, 8)
  lst(srcCard, 2)
  local sources = {
    {"Workspace scan",           "LIVE",    T.green},
    {"VehicleSeat detection",    "LIVE",    T.green},
    {"Attribute reading",        "LIVE",    T.green},
    {"ReplicatedStorage catalog","PASSIVE", T.amber},
    {"Player leaderstats",       "LIVE",    T.green},
  }
  for i, s in ipairs(sources) do
    local row = fr({ Parent = srcCard, Size = UDim2.new(1, 0, 0, 16),
      BackgroundTransparency = 1, LayoutOrder = i })
    lb({ Parent = row, Size = UDim2.new(0.65, 0, 1, 0), BackgroundTransparency = 1,
      Text = s[1], Font = Enum.Font.GothamMedium, TextSize = 10,
      TextColor3 = T.ink, TextXAlignment = Enum.TextXAlignment.Left })
    lb({ Parent = row, Size = UDim2.new(0.35, 0, 1, 0), Position = UDim2.new(0.65, 0, 0, 0),
      BackgroundTransparency = 1, Text = s[2], Font = Enum.Font.GothamBold,
      TextSize = 9, TextColor3 = s[3], TextXAlignment = Enum.TextXAlignment.Right })
  end

  sectionLabel(page, "Session stats", 6)
  local statsCard = glassCard(page, 118, 7)
  pad(statsCard, 0, 12, 8)
  lst(statsCard, 2)
  local pPos = getPlayerPos()
  local rows = {
    {"Player position", pPos and string.format("(%.0f, %.0f, %.0f)", pPos.X, pPos.Y, pPos.Z) or "No character"},
    {"Character",     player.Character and "Loaded" or "Not spawned"},
    {"Camera mode",   (camera and camera.CameraType and camera.CameraType.Name) or "Unknown"},
    {"Server",        game.PlaceId ~= 0 and ("Place " .. game.PlaceId) or "Studio"},
  }
  for i, r in ipairs(rows) do
    local row = fr({ Parent = statsCard, Size = UDim2.new(1, 0, 0, 20),
      BackgroundTransparency = 1, LayoutOrder = i })
    lb({ Parent = row, Size = UDim2.new(0.5, 0, 1, 0), BackgroundTransparency = 1,
      Text = r[1], Font = Enum.Font.Gotham, TextSize = 9,
      TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left })
    lb({ Parent = row, Size = UDim2.new(0.5, 0, 1, 0), Position = UDim2.new(0.5, 0, 0, 0),
      BackgroundTransparency = 1, Text = r[2], Font = Enum.Font.GothamBold,
      TextSize = 9, TextColor3 = T.ink, TextXAlignment = Enum.TextXAlignment.Right,
      TextTruncate = Enum.TextTruncate.AtEnd })
  end
end

-- ============================================================
-- DETAIL MODAL
-- ============================================================
local detailModal = nil

openVehicleDetail = function(v)
  if detailModal and detailModal.Parent then detailModal:Destroy() end
  detailModal = nil

  local backdrop = fr({
    Parent = screen, Size = UDim2.new(1, 0, 1, 0),
    BackgroundColor3 = T.bg, BackgroundTransparency = 0.4,
    BorderSizePixel = 0, ZIndex = 50,
  })
  detailModal = backdrop

  local sheet = fr({
    Parent = backdrop, Size = UDim2.new(1, -20, 0, 0),
    Position = UDim2.new(0, 10, 1, -10),
    AnchorPoint = Vector2.new(0, 1),
    BackgroundColor3 = T.surface, BorderSizePixel = 0,
    AutomaticSize = Enum.AutomaticSize.Y,
    ClipsDescendants = true, ZIndex = 51,
  })
  crn(sheet, 20); str(sheet, T.accent, 1.5, 0.4)
  grd(sheet, T.surface3, T.surface, 90)
  pad(sheet, 12, 14, 12)
  lst(sheet, 6)

  lb({ Parent = sheet, Size = UDim2.new(1, -30, 0, 20), BackgroundTransparency = 1,
    Text = v.name, Font = Enum.Font.GothamBlack, TextSize = 16,
    TextColor3 = T.ink, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1 })
  lb({ Parent = sheet, Size = UDim2.new(1, 0, 0, 14), BackgroundTransparency = 1,
    Text = v.distance .. "m from you", Font = Enum.Font.GothamMedium,
    TextSize = 10, TextColor3 = T.accent,
    TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 2 })

  local closeX = bt({
    Parent = sheet, Size = UDim2.fromOffset(26, 26),
    Position = UDim2.new(1, -26, 0, 0),
    BackgroundColor3 = T.surface2, BackgroundTransparency = 0.2,
    BorderSizePixel = 0, Text = "✕", Font = Enum.Font.GothamBold,
    TextSize = 11, TextColor3 = T.ink, AutoButtonColor = false, ZIndex = 52,
  })
  crn(closeX, 8); str(closeX, T.line, 1, 0.4)
  closeX.MouseButton1Click:Connect(function()
    backdrop:Destroy(); detailModal = nil
  end)

  fr({ Parent = sheet, Size = UDim2.new(1, 0, 0, 1),
    BackgroundColor3 = T.line, BackgroundTransparency = 0.6,
    BorderSizePixel = 0, LayoutOrder = 3 })

  if #v.attrs == 0 then
    lb({ Parent = sheet, Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1,
      Text = "No custom attributes on this model.",
      Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = T.muted,
      LayoutOrder = 4 })
  else
    for i, a in ipairs(v.attrs) do
      local row = fr({ Parent = sheet, Size = UDim2.new(1, 0, 0, 18),
        BackgroundTransparency = 1, LayoutOrder = 4 + i })
      lb({ Parent = row, Size = UDim2.new(0.55, 0, 1, 0), BackgroundTransparency = 1,
        Text = a.name, Font = Enum.Font.Gotham, TextSize = 10,
        TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left })
      lb({ Parent = row, Size = UDim2.new(0.45, 0, 1, 0), Position = UDim2.new(0.55, 0, 0, 0),
        BackgroundTransparency = 1, Text = a.value, Font = Enum.Font.GothamBold,
        TextSize = 10, TextColor3 = T.ink, TextXAlignment = Enum.TextXAlignment.Right,
        TextTruncate = Enum.TextTruncate.AtEnd })
    end
  end

  local closeBtn2 = bt({
    Parent = sheet, Size = UDim2.new(1, 0, 0, 30),
    BackgroundColor3 = T.accent, BackgroundTransparency = 0.2,
    BorderSizePixel = 0, Text = "Close", Font = Enum.Font.GothamBold,
    TextSize = 11, TextColor3 = T.ink, AutoButtonColor = false, LayoutOrder = 100,
  })
  crn(closeBtn2, 8); str(closeBtn2, T.accent, 1, 0.4)
  closeBtn2.MouseButton1Click:Connect(function()
    backdrop:Destroy(); detailModal = nil
  end)

  sheet.Position = UDim2.new(0, 10, 1, 20)
  TweenService:Create(sheet, TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
    Position = UDim2.new(0, 10, 1, -10),
  }):Play()
end

-- ============================================================
-- NAVIGATION
-- ============================================================
local currentTab = "overview"

local function navigate(tab)
  for key, p in pairs(pages) do p.Visible = (key == tab) end
  for key, b in pairs(navBtns) do
    if key == tab then
      b.BackgroundTransparency = 0.82
      b.BackgroundColor3 = T.accent
      for _, c in ipairs(b:GetChildren()) do
        if c:IsA("TextLabel") then c.TextColor3 = T.ink end
      end
    else
      b.BackgroundTransparency = 1
      for _, c in ipairs(b:GetChildren()) do
        if c:IsA("TextLabel") then c.TextColor3 = T.muted end
      end
    end
  end
  currentTab = tab
  if tab == "overview" then buildOverview() end
  if tab == "vehicles" then buildVehiclesPage() end
  if tab == "intel"    then buildIntelPage() end
end

for key, b in pairs(navBtns) do
  b.MouseButton1Click:Connect(function() navigate(key) end)
end

-- ============================================================
-- OPEN / CLOSE
-- ============================================================
local phoneOpen = false

local function setPhoneOpen(open)
  if phoneOpen == open then return end
  phoneOpen = open
  if open then
    screenGui.Enabled = true
    scanWorkspace()
    navigate("overview")
    phone.Position = UDim2.new(1, 20 + phoneW, 0.5, 0)
    TweenService:Create(phone, TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
      Position = UDim2.new(1, -20, 0.5, 0),
    }):Play()
  else
    if detailModal and detailModal.Parent then detailModal:Destroy() end
    detailModal = nil
    local tw = TweenService:Create(phone, TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.In), {
      Position = UDim2.new(1, 20 + phoneW, 0.5, 0),
    })
    tw.Completed:Connect(function()
      if not phoneOpen then screenGui.Enabled = false end
    end)
    tw:Play()
  end
end

closeBtn.MouseButton1Click:Connect(function() setPhoneOpen(false) end)
refreshBtn.MouseButton1Click:Connect(function()
  scanWorkspace()
  if currentTab == "overview" then buildOverview() end
  if currentTab == "vehicles" then refreshVehicleList() end
  if currentTab == "intel"    then buildIntelPage() end
end)

UIS.InputBegan:Connect(function(input, gp)
  if gp then return end
  if input.KeyCode == Enum.KeyCode.P then
    setPhoneOpen(not phoneOpen)
  elseif input.KeyCode == Enum.KeyCode.Escape and phoneOpen then
    setPhoneOpen(false)
  end
end)

-- ============================================================
-- TOOL
-- ============================================================
local function spawnTool(parent)
  if not parent then return end
  local existing = parent:FindFirstChild("ZENX Phone")
  if existing then existing:Destroy() end
  local tool = Instance.new("Tool")
  tool.Name = "ZENX Phone"
  tool.RequiresHandle = false
  tool.CanBeDropped = false
  tool.ToolTip = "Vehicle Intelligence Interface · click to toggle"
  tool.Activated:Connect(function() setPhoneOpen(not phoneOpen) end)
  tool.Parent = parent
end

local backpack = player:FindFirstChildOfClass("Backpack")
if not backpack then
  local ok, bp = pcall(function() return player:WaitForChild("Backpack", 10) end)
  if ok then backpack = bp end
end
if backpack then spawnTool(backpack) end

player.CharacterAdded:Connect(function()
  task.wait(0.5)
  local bp = player:FindFirstChildOfClass("Backpack")
  if bp then spawnTool(bp) end
end)

-- ============================================================
-- LIVE REFRESH
-- ============================================================
task.spawn(function()
  while true do
    task.wait(4)
    if phoneOpen then
      scanWorkspace()
      if currentTab == "overview" then buildOverview() end
      if currentTab == "vehicles" then refreshVehicleList() end
      if currentTab == "intel"    then buildIntelPage() end
    end
  end
end)

task.spawn(function()
  while screenGui.Parent do
    pcall(function() clockLbl.Text = os.date("%H:%M") end)
    task.wait(30)
  end
end)

navigate("overview")
