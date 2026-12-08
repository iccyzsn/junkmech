-- ZENX Phone Tool — vehicle intelligence interface
-- file: zenx_phone.lua | game: Junk Mechanics | target: Roblox client (executor / LocalScript)
-- local-only. no RemoteEvents, no server calls, no state writes.

local Players = game:GetService("Players")
local UIS     = game:GetService("UserInputService")
local Tween   = game:GetService("TweenService")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ============================================================
-- THEME
-- ============================================================
local ORANGE      = Color3.fromRGB(242, 140, 40)
local ORANGE_DIM  = Color3.fromRGB(150, 80, 20)
local INK         = Color3.fromRGB(230, 230, 235)
local MUTED       = Color3.fromRGB(140, 140, 148)
local LINE        = Color3.fromRGB(48, 48, 54)
local PANEL       = Color3.fromRGB(28, 28, 32)
local PANEL_HOVER = Color3.fromRGB(40, 40, 46)
local BG_DARK     = Color3.fromRGB(16, 16, 18)
local WHITE       = Color3.fromRGB(255, 255, 255)

-- ============================================================
-- DATA — 74 vehicles · 5 tiers
-- {name, price, carId, engine, profit, imageId}
-- ============================================================
local CATALOG = {
  { tier = 1, cars = {
    {"Volkswald Bite Classic",  8500,   "volkswald-bite-classic", "L4",           0.7,    "90490327688239"},
    {"Chevlon Sparc",           9000,   "chevy",                  "L4",           0.7,    "114725225189613"},
    {"Volkswald Vetta MK4",     10500,  "volkswagen-mk4",         "L4",           0.7,    "120721031885487"},
    {"Falcon Experian",         12100,  "expedition-2003",        "L4",           0.7,    "128795353878695"},
    {"Deep Warner",             13500,  "deep-warner",            "L4",           0.7,    "125028876910625"},
    {"Hondo Civix",             14000,  "civic",                  "L4",           0.7,    "101341361938385"},
    {"Tonyoda Camrio",          16200,  "camry",                  "L4",           0.65,   "122779778427601"},
  }},
  { tier = 2, cars = {
    {"Chevlon Cobble",          23400,  "cobalt",                 "L4",           0.6,    "76773315487829"},
    {"Avanti A4",               30500,  "audi",                   "L6",           0.5,    "86405409532989"},
    {"Bavari 320i",             37700,  "bmw-320i",               "L6",           0.5,    "107687023500535"},
    {"Sabre 900 Turbo",         42000,  "sabre-900",              "L4",           0.5,    "136862615150416"},
    {"Volkswald Golfo GTI MK7", 45000,  "volkswagen-mk7",         "L4",           0.5,    "110517013441078"},
    {"Chevlon El Paso SS",      47000,  "el-paso",                "L6",           0.4,    "109202376220597"},
    {"Civix RK",                48500,  "civix-rk",               "L6",           0.5,    "128300538310608"},
    {"Minton Club S",           48500,  "cooper-s",               "L4",           0.5,    "114964342762020"},
    {"Bavari 325 E36",          52700,  "bmw-e36",                "L6",           0.5,    "107687023500535"},
    {"Mizdo Miato",             52700,  "mazda-miata-na",         "L4",           0.5,    "127017023885050"},
    {"Mizdo XR-8",              52700,  "rx8",                    "L6",           0.5,    "112462250609828"},
    {"Hondo Integral",          55700,  "hondo-integral",         "L4",           0.5,    "77162175573994"},
    {"Revolution",              56500,  "revolution",             "L4",           0.5,    "90373620932824"},
  }},
  { tier = 3, cars = {
    {"Subari WRX",              60600,  "subaru",                 "L4",           0.651,  "133330639153070"},
    {"Toyoda GR Corolo",        60600,  "toyota-gr-corolla",      "L4",           0.651,  "133330639153070"},
    {"Falcon Foco RS",          75500,  "ford",                   "L4",           0.5301, "80578885100909"},
    {"Falcon Stallion GT",      89000,  "mustang",                "V6",           0.5115, "140379527941138"},
    {"Falcon F-150 Thunderbolt",98000,  "falcon-f150",            "V8",           0.5115, "128068819350503"},
    {"Nitson 350Z",             101800, "nissan",                 "V6",           0.5115, "87705668982270"},
    {"Tonyoda Supro",           101800, "toyota-supra-mk3",       "L6",           0.5115, "135316111916680"},
    {"Hondo R2000",             104000, "s2000",                  "L6",           0.5115, "99128042638748"},
    {"Leksoh IZ 350",           105000, "lexus-is350",            "V6",           0.5115, "99021790384394"},
    {"Crylon 300 S8",           113500, "300-srt8",               "V6",           0.5115, "112022737036831"},
    {"GRO Juzge",               118000, "gro-juzge",              "V6",           0.5115, "136037308607490"},
    {"Chevlon Camero SS",       125000, "camaro",                 "V6",           0.5208, "138218752807382"},
    {"Cadicol BTS-5",           129000, "cadicol-bts-5",          "V6",           0.5115, "90572839940947"},
    {"Bull Pursuit SRT 392",    135000, "dodge-charger",          "V8",           0.5115, "138858612554991"},
    {"Bavari 346 Junk Edition", 150000, "bavari-346-je",          "V6",           0.5,    "139220491744464"},
    {"Mercer 190i",             150000, "mercer-190i",            "V6",           0.5,    "115286006625327"},
    {"Bavari W2",               175000, "bavaris-w2",             "L6",           0.4278, "131882136824848"},
  }},
  { tier = 4, cars = {
    {"Chevlon Corbeta S6",      167500, "corbeta-s6",             "V8",           0.55,   "120149052347040"},
    {"Phoenix Firehawk",        167500, "phoenix-firehawk",       "V8",           0.55,   "131209001207433"},
    {"Anto Marto",              196000, "aston-2018",             "V8",           0.5,    "93902148470398"},
    {"Falcon Stallion Cobra APT",215000,"cobra-apt",              "V8",           0.3,    "78033835513973"},
    {"Bavari W4",               250000, "bmw",                    "L6",           0.4,    "123995069764888"},
    {"Bull Pursuit R/T '70",    250000, "pursuit-1970",           "HEMI-V8-6.2L", 0.55,   "83764934305831"},
    {"Hondo NZX",               284500, "honda-nsx",              "V6",           0.35,   "132116860513348"},
    {"DTX 777",                 300000, "dtx-777",                "V8",           0.33,   "92501644873753"},
    {"Falcon Deuce Roadster",   302000, "hot-rod",                "V8",           0.55,   "71791244441157"},
    {"Plymont Fury",            302000, "fury",                   "V8",           0.55,   "113054415306370"},
    {"Avanti RZ K8",            320000, "avanti-rz-k8",           "V8",           0.33,   "139616388719745"},
    {"Mercer M21",              320000, "mercer-m21",             "V6",           0.33,   "106621834811084"},
    {"Mercer SL650",            320000, "mercedes-sl650",         "V12",          0.33,   "106621834811084"},
    {"Deep Stormclaw",          340700, "deep-stormclaw",         "V8",           0.33,   "139579316437198"},
    {"Nitson GR-T",             394000, "nissan-gtr",             "V6",           0.33,   "139657469813404"},
    {"Vipz-16",                 450000, "viper-2016",             "V8",           0.33,   "121135002259948"},
    {"Chevlon Camero Priest",   525000, "camero-priest",          "V8",           0.56,   "106235580959089"},
  }},
  { tier = 5, cars = {
    {"Mercer AMV TG-S",         619800,  "mercedes",              "V8",           0.3,   "113460298631877"},
    {"Falcon Stallion Cobra RT500",705000,"cobra-rt500",           "V8",           0.3,   "92990563806321"},
    {"Avanti R8",               728000,  "avanti-r8",             "V10",          0.3,   "133483039634133"},
    {"Chevlon Corbeta SR1",     867500,  "corbeta-sr1",           "V8",           0.3,   "108254214896588"},
    {"Bull Pursuit Hellhack",   920000,  "bull-pursuit-hellhack", "HEMI-V8-6.2L", 0.33,  "136767469997056"},
    {"Mercer Monarch GXL",      930000,  "monarch-gxl",           "V8",           0.4,   "81750398967221"},
    {"Bullhorn RT 10",          1000000, "bullhorn-rt10",         "V10",          0.25,  "88970162627572"},
    {"Loren 570Z",              1050000, "mclaren-570s",          "V8",           0.25,  "81448200765568"},
    {"Falcon TG",               1250000, "ford-gt",               "V8",           0.25,  "134688016705810"},
    {"Deep Hellhack",           1345000, "deep-hellhack",         "HEMI-V8-6.2L", 0.15,  "138615923588938"},
    {"Leksoh LPR",              1380000, "leksoh-lpr",            "V10",          0.25,  "76119580352108"},
    {"Loren 765LZ",             1450000, "mclaren-765lt",         "V8",           0.25,  "75132880839815"},
    {"Cavaretti Pelirogo 512",  1700000, "cavaretti-512",         "V12",          0.2,   "128247491578221"},
    {"Ferdinand 119 CS",        2500000, "ferdinand-119-cs",      "L6",           0.2,   "112823647797388"},
    {"Ferdinand 119 RSR3",      2500000, "ferdinand-119-rsr3",    "L6",           0.2,   "98925939951317"},
    {"Mizdo 787B",              2500000, "mazda-787b",            "V8",           0.35,  "110988801766829"},
    {"Mordell MT900",           2800000, "mosler-mt900",          "V8",           0.35,  "127370703026610"},
    {"Pegaso Gallante SL",      3428000, "pegaso-gallante",       "V10",          0.2,   "102452484051524"},
    {"Pegaso Tornado GRO",      3428000, "pegaso-tornado-gro",    "V10",          0.2,   "119086739721154"},
    {"Mercer TK-LT",            4500000, "mercer-tk-lt",          "V12",          0.1,   "108914036625515"},
  }},
}

-- ============================================================
-- HELPERS
-- ============================================================
local function mk(class, props)
  local inst = Instance.new(class)
  local parent = nil
  for k, v in pairs(props or {}) do
    if k == "Parent" then parent = v else inst[k] = v end
  end
  if parent then inst.Parent = parent end
  return inst
end

local function fmtPrice(n)
  local s = tostring(math.floor(n + 0.5))
  local out, c = "", 0
  for i = #s, 1, -1 do
    out = s:sub(i, i) .. out
    c = c + 1
    if c % 3 == 0 and i > 1 then out = "," .. out end
  end
  return "$" .. out
end

local function fmtProfit(n)
  local s = string.format("%.2f", n * 100)
  s = s:gsub("0+$", ""):gsub("%.$", "")
  return s .. "%"
end

-- ============================================================
-- CLEANUP PREVIOUS RUN
-- ============================================================
for _, gui in ipairs(playerGui:GetChildren()) do
  if gui.Name == "ZENXPhoneGui" then gui:Destroy() end
end
local existingBp = player:FindFirstChildOfClass("Backpack")
if existingBp then
  local old = existingBp:FindFirstChild("ZENX Phone")
  if old then old:Destroy() end
end

-- ============================================================
-- PHONE DIMENSIONS
-- ============================================================
local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(1280, 720)
if vp.X < 100 or vp.Y < 100 then vp = Vector2.new(1280, 720) end
local phoneW = math.min(400, vp.X - 40)
local phoneH = math.min(700, vp.Y - 40)

-- ============================================================
-- SCREEN GUI
-- ============================================================
local screenGui = mk("ScreenGui", {
  Name = "ZENXPhoneGui",
  ResetOnSpawn = false,
  IgnoreGuiInset = true,
  ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
  DisplayOrder = 999,
  Enabled = false,
  Parent = playerGui,
})

-- ============================================================
-- PHONE FRAME
-- ============================================================
local phone = mk("Frame", {
  Name = "Phone",
  Size = UDim2.new(0, phoneW, 0, phoneH),
  AnchorPoint = Vector2.new(0.5, 0.5),
  Position = UDim2.new(0.5, 0, 1.3, 0),
  BackgroundColor3 = BG_DARK,
  BorderSizePixel = 0,
  ClipsDescendants = true,
  Parent = screenGui,
})
mk("UICorner", { CornerRadius = UDim.new(0, 26), Parent = phone })
mk("UIStroke", { Color = ORANGE, Thickness = 2, Transparency = 0.35, Parent = phone })

-- ============================================================
-- TOP BAR (drag handle · ZENX · clock · close)
-- ============================================================
local topBar = mk("Frame", {
  Name = "TopBar",
  Size = UDim2.new(1, 0, 0, 36),
  BackgroundTransparency = 1,
  Active = true,
  Parent = phone,
})

mk("TextLabel", {
  Position = UDim2.new(0, 18, 0, 0),
  Size = UDim2.new(0, 100, 1, 0),
  BackgroundTransparency = 1,
  Text = "ZENX",
  Font = Enum.Font.GothamBlack,
  TextColor3 = ORANGE,
  TextSize = 14,
  TextXAlignment = Enum.TextXAlignment.Left,
  Parent = topBar,
})

mk("TextLabel", {
  Position = UDim2.new(0, 78, 0, 0),
  Size = UDim2.new(0, 60, 1, 0),
  BackgroundTransparency = 1,
  Text = "PHONE",
  Font = Enum.Font.GothamBold,
  TextColor3 = MUTED,
  TextSize = 9,
  TextXAlignment = Enum.TextXAlignment.Left,
  Parent = topBar,
})

local clock = mk("TextLabel", {
  Position = UDim2.new(0.5, -30, 0, 0),
  Size = UDim2.new(0, 60, 1, 0),
  BackgroundTransparency = 1,
  Text = os.date("%H:%M"),
  Font = Enum.Font.GothamMedium,
  TextColor3 = INK,
  TextSize = 12,
  Parent = topBar,
})

local closeBtn = mk("TextButton", {
  Position = UDim2.new(1, -42, 0, 8),
  Size = UDim2.new(0, 30, 0, 20),
  BackgroundColor3 = PANEL,
  BorderSizePixel = 0,
  Text = "X",
  Font = Enum.Font.GothamBold,
  TextColor3 = MUTED,
  TextSize = 11,
  AutoButtonColor = false,
  Parent = topBar,
})
mk("UICorner", { CornerRadius = UDim.new(0, 6), Parent = closeBtn })

-- ============================================================
-- HEADER
-- ============================================================
local header = mk("Frame", {
  Size = UDim2.new(1, -32, 0, 74),
  Position = UDim2.new(0, 16, 0, 42),
  BackgroundTransparency = 1,
  Parent = phone,
})

mk("TextLabel", {
  Size = UDim2.new(1, 0, 0, 30),
  BackgroundTransparency = 1,
  Text = "JUNK MECHANICS",
  Font = Enum.Font.GothamBlack,
  TextColor3 = WHITE,
  TextSize = 22,
  TextXAlignment = Enum.TextXAlignment.Left,
  Parent = header,
})

mk("TextLabel", {
  Position = UDim2.new(0, 0, 0, 30),
  Size = UDim2.new(1, 0, 0, 16),
  BackgroundTransparency = 1,
  Text = "VEHICLE CATALOG  ·  TIERS 1-5  ·  74 VEHICLES",
  Font = Enum.Font.GothamBold,
  TextColor3 = ORANGE,
  TextSize = 11,
  TextXAlignment = Enum.TextXAlignment.Left,
  Parent = header,
})

-- ============================================================
-- SEARCH
-- ============================================================
local searchWrap = mk("Frame", {
  Size = UDim2.new(1, -32, 0, 38),
  Position = UDim2.new(0, 16, 0, 124),
  BackgroundColor3 = PANEL,
  BorderSizePixel = 0,
  Parent = phone,
})
mk("UICorner", { CornerRadius = UDim.new(0, 8), Parent = searchWrap })
mk("UIStroke", { Color = LINE, Thickness = 1, Parent = searchWrap })

local searchBox = mk("TextBox", {
  Size = UDim2.new(1, -24, 1, 0),
  Position = UDim2.new(0, 12, 0, 0),
  BackgroundTransparency = 1,
  Text = "",
  PlaceholderText = "Search car, ID, engine, image ID...",
  PlaceholderColor3 = MUTED,
  TextColor3 = INK,
  Font = Enum.Font.GothamMedium,
  TextSize = 13,
  ClearTextOnFocus = false,
  TextXAlignment = Enum.TextXAlignment.Left,
  Parent = searchWrap,
})

-- ============================================================
-- TIER FILTER
-- ============================================================
local filterRow = mk("Frame", {
  Size = UDim2.new(1, -32, 0, 30),
  Position = UDim2.new(0, 16, 0, 172),
  BackgroundTransparency = 1,
  Parent = phone,
})
mk("UIListLayout", {
  FillDirection = Enum.FillDirection.Horizontal,
  Padding = UDim.new(0, 6),
  SortOrder = Enum.SortOrder.LayoutOrder,
  Parent = filterRow,
})

local tierButtons = {}

local function makeTierBtn(label, tier, order)
  local btn = mk("TextButton", {
    Size = UDim2.new(0, 52, 1, 0),
    BackgroundColor3 = PANEL,
    BorderSizePixel = 0,
    Text = label,
    Font = Enum.Font.GothamBold,
    TextColor3 = MUTED,
    TextSize = 11,
    AutoButtonColor = false,
    LayoutOrder = order,
    Parent = filterRow,
  })
  mk("UICorner", { CornerRadius = UDim.new(0, 6), Parent = btn })
  tierButtons[label] = { btn = btn, tier = tier }
  return btn
end

makeTierBtn("ALL", "all", 1)
for t = 1, 5 do makeTierBtn("T" .. t, t, t + 1) end

-- ============================================================
-- SCROLL
-- ============================================================
local scroll = mk("ScrollingFrame", {
  Size = UDim2.new(1, -32, 1, -240),
  Position = UDim2.new(0, 16, 0, 212),
  BackgroundTransparency = 1,
  BorderSizePixel = 0,
  ScrollBarThickness = 4,
  ScrollBarImageColor3 = ORANGE,
  CanvasSize = UDim2.new(0, 0, 0, 0),
  AutomaticCanvasSize = Enum.AutomaticSize.Y,
  Parent = phone,
})
mk("UIListLayout", {
  SortOrder = Enum.SortOrder.LayoutOrder,
  Padding = UDim.new(0, 16),
  Parent = scroll,
})

-- ============================================================
-- TIER SECTIONS + ROWS
-- ============================================================
for _, tierData in ipairs(CATALOG) do
  local t = tierData.tier
  local section = mk("Frame", {
    Name = "Tier" .. t,
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    LayoutOrder = t,
    Parent = scroll,
  })
  mk("UIListLayout", {
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 4),
    Parent = section,
  })

  local sh = mk("Frame", {
    Size = UDim2.new(1, 0, 0, 26),
    BackgroundTransparency = 1,
    LayoutOrder = 1,
    Parent = section,
  })
  mk("TextLabel", {
    Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1,
    Text = "TIER " .. t .. "   ·   " .. #tierData.cars .. " VEHICLES",
    Font = Enum.Font.GothamBold,
    TextColor3 = ORANGE,
    TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = sh,
  })
  mk("Frame", {
    Size = UDim2.new(1, 0, 0, 1),
    Position = UDim2.new(0, 0, 1, 0),
    BackgroundColor3 = ORANGE,
    BackgroundTransparency = 0.55,
    BorderSizePixel = 0,
    Parent = sh,
  })

  for i, car in ipairs(tierData.cars) do
    local name, price, id, engine, profit, image = car[1], car[2], car[3], car[4], car[5], car[6]

    local row = mk("Frame", {
      Name = "row_" .. i,
      Size = UDim2.new(1, 0, 0, 50),
      BackgroundColor3 = PANEL,
      BackgroundTransparency = 0.3,
      BorderSizePixel = 0,
      LayoutOrder = i + 1,
      Parent = section,
    })
    mk("UICorner", { CornerRadius = UDim.new(0, 6), Parent = row })

    mk("TextLabel", {
      Position = UDim2.new(0, 12, 0, 6),
      Size = UDim2.new(0.62, -12, 0, 18),
      BackgroundTransparency = 1,
      Text = name,
      Font = Enum.Font.GothamBold,
      TextColor3 = WHITE,
      TextSize = 13,
      TextXAlignment = Enum.TextXAlignment.Left,
      TextTruncate = Enum.TextTruncate.AtEnd,
      Parent = row,
    })

    mk("TextLabel", {
      Position = UDim2.new(0.62, 0, 0, 6),
      Size = UDim2.new(0.38, -12, 0, 18),
      BackgroundTransparency = 1,
      Text = fmtPrice(price),
      Font = Enum.Font.GothamBold,
      TextColor3 = ORANGE,
      TextSize = 13,
      TextXAlignment = Enum.TextXAlignment.Right,
      Parent = row,
    })

    mk("TextLabel", {
      Position = UDim2.new(0, 12, 0, 27),
      Size = UDim2.new(1, -24, 0, 15),
      BackgroundTransparency = 1,
      Text = string.format("%s  ·  %s  ·  %s  ·  img %s", id, engine, fmtProfit(profit), image),
      Font = Enum.Font.Code,
      TextColor3 = MUTED,
      TextSize = 10,
      TextXAlignment = Enum.TextXAlignment.Left,
      TextTruncate = Enum.TextTruncate.AtEnd,
      Parent = row,
    })

    row.MouseEnter:Connect(function()
      row.BackgroundTransparency = 0
      row.BackgroundColor3 = PANEL_HOVER
    end)
    row.MouseLeave:Connect(function()
      row.BackgroundTransparency = 0.3
      row.BackgroundColor3 = PANEL
    end)
  end
end

-- ============================================================
-- FOOTER
-- ============================================================
mk("TextLabel", {
  Position = UDim2.new(0, 0, 1, -20),
  Size = UDim2.new(1, 0, 0, 14),
  BackgroundTransparency = 1,
  Text = "ZENX  ·  LOCAL INTEL  ·  74 CARS  ·  5 TIERS",
  Font = Enum.Font.GothamBold,
  TextColor3 = ORANGE_DIM,
  TextSize = 9,
  TextXAlignment = Enum.TextXAlignment.Center,
  Parent = phone,
})

-- ============================================================
-- FILTER LOGIC
-- ============================================================
local currentTier = "all"

local function applyFilter()
  local q = searchBox.Text:lower():gsub("^%s+", ""):gsub("%s+$", "")
  for _, tierData in ipairs(CATALOG) do
    local section = scroll:FindFirstChild("Tier" .. tierData.tier)
    if not section then continue end
    local tierMatch = (currentTier == "all") or (currentTier == tierData.tier)
    if not tierMatch then
      section.Visible = false
      continue
    end
    local shown = 0
    for i, car in ipairs(tierData.cars) do
      local row = section:FindFirstChild("row_" .. i)
      if not row then continue end
      local hay = (car[1] .. " " .. car[3] .. " " .. car[4] .. " " .. car[6]):lower()
      if q == "" or hay:find(q, 1, true) then
        row.Visible = true
        shown = shown + 1
      else
        row.Visible = false
      end
    end
    section.Visible = shown > 0
  end
end

local function selectTier(t)
  currentTier = t
  for _, data in pairs(tierButtons) do
    if data.tier == t then
      data.btn.BackgroundColor3 = ORANGE
      data.btn.TextColor3 = BG_DARK
    else
      data.btn.BackgroundColor3 = PANEL
      data.btn.TextColor3 = MUTED
    end
  end
  applyFilter()
end

for _, data in pairs(tierButtons) do
  data.btn.MouseButton1Click:Connect(function()
    selectTier(data.tier)
  end)
end

searchBox:GetPropertyChangedSignal("Text"):Connect(applyFilter)

-- ============================================================
-- PHONE OPEN / CLOSE
-- ============================================================
local phoneOpen = false

local function togglePhone(force)
  local target = force
  if target == nil then target = not phoneOpen end
  if target == phoneOpen then return end
  phoneOpen = target

  if target then
    screenGui.Enabled = true
    phone.Position = UDim2.new(0.5, 0, 1.3, 0)
    Tween:Create(phone, TweenInfo.new(0.4, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
      Position = UDim2.new(0.5, 0, 0.5, 0),
    }):Play()
  else
    local tw = Tween:Create(phone, TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.In), {
      Position = UDim2.new(0.5, 0, 1.3, 0),
    })
    tw.Completed:Connect(function()
      if not phoneOpen then screenGui.Enabled = false end
    end)
    tw:Play()
  end
end

closeBtn.MouseButton1Click:Connect(function() togglePhone(false) end)

-- keyboard: Escape closes, P opens
UIS.InputBegan:Connect(function(input, gp)
  if input.KeyCode == Enum.KeyCode.Escape and not gp and phoneOpen then
    togglePhone(false)
  elseif input.KeyCode == Enum.KeyCode.P and not gp then
    togglePhone()
  end
end)

-- ============================================================
-- DRAG
-- ============================================================
local dragging, dragStart, startPos = false, nil, nil

topBar.InputBegan:Connect(function(input)
  if input.UserInputType == Enum.UserInputType.MouseButton1
     or input.UserInputType == Enum.UserInputType.Touch then
    dragging = true
    dragStart = input.Position
    startPos = phone.Position
    input.Changed:Connect(function()
      if input.UserInputState == Enum.UserInputState.End then
        dragging = false
      end
    end)
  end
end)

UIS.InputChanged:Connect(function(input)
  if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
                   or input.UserInputType == Enum.UserInputType.Touch) then
    local delta = input.Position - dragStart
    phone.Position = UDim2.new(
      startPos.X.Scale, startPos.X.Offset + delta.X,
      startPos.Y.Scale, startPos.Y.Offset + delta.Y
    )
  end
end)

-- ============================================================
-- TOOL SPAWN
-- ============================================================
local function spawnTool(parent)
  local old = parent:FindFirstChild("ZENX Phone")
  if old then old:Destroy() end
  local tool = Instance.new("Tool")
  tool.Name = "ZENX Phone"
  tool.RequiresHandle = false
  tool.CanBeDropped = false
  tool.ToolTip = "Vehicle Intelligence Interface"
  tool.Activated:Connect(function()
    togglePhone(true)
  end)
  tool.Parent = parent
end

local backpack = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 15)
if backpack then
  spawnTool(backpack)
end

player.CharacterAdded:Connect(function()
  local bp = player:WaitForChild("Backpack", 5)
  if bp and not bp:FindFirstChild("ZENX Phone") then
    spawnTool(bp)
  end
end)

-- initial state
selectTier("all")
