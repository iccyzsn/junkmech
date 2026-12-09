-- ZENX Phone — Feature Complete & Compact
-- game: [UPD] Junk Mechanics | PlaceId 70435795041539
-- single-file local script. no external deps.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")
local UIS               = game:GetService("UserInputService")
local HttpService       = game:GetService("HttpService")
local WS                = game:GetService("Workspace")

local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")

-- Purge previous
for _, g in ipairs(PG:GetChildren()) do if g.Name == "ZENXPhoneGui" then g:Destroy() end end
for _, c in ipairs({LP:FindFirstChildOfClass("Backpack"), LP.Character}) do
  if c then local t = c:FindFirstChild("ZENX Phone"); if t then t:Destroy() end end
end

-- Safe globals
local typeof = typeof or function(v) if type(v) == "userdata" then return "Instance" end return type(v) end
local clock = os and os.clock or function() return 0 end
local tickFn = tick or clock
local HAS_FS = (writefile ~= nil) and (readfile ~= nil)

-- Theme
local THEMES = {
  Ocean   = { name="Ocean",   accent=Color3.fromRGB( 22,139,255), cyan=Color3.fromRGB( 57,217,255) },
  Ember   = { name="Ember",   accent=Color3.fromRGB(255,138, 69), cyan=Color3.fromRGB(255,180, 84) },
  Forest  = { name="Forest",  accent=Color3.fromRGB( 73,189,131), cyan=Color3.fromRGB(100,220,160) },
  Nebula  = { name="Nebula",  accent=Color3.fromRGB(155,131,255), cyan=Color3.fromRGB(200,180,255) },
  Emerald = { name="Emerald", accent=Color3.fromRGB( 33,201,154), cyan=Color3.fromRGB( 80,230,190) },
  Crimson = { name="Crimson", accent=Color3.fromRGB(255, 82,108), cyan=Color3.fromRGB(255,130,150) },
}
local B = {
  bg=Color3.fromRGB(6,10,20), surface=Color3.fromRGB(14,20,32), surface2=Color3.fromRGB(20,28,44),
  surface3=Color3.fromRGB(28,40,60), ink=Color3.fromRGB(240,248,255), muted=Color3.fromRGB(140,165,200),
  line=Color3.fromRGB(44,68,108), green=Color3.fromRGB(52,211,153), amber=Color3.fromRGB(255,180,84),
  red=Color3.fromRGB(255,100,125), white=Color3.fromRGB(255,255,255), black=Color3.fromRGB(0,0,0),
}
local theme = THEMES.Ocean

-- Catalog
local CATALOG = {
  ["volkswald-bite-classic"]={name="Volkswald Bite Classic",tier=1,price=8500}, ["chevy"]={name="Chevlon Sparc",tier=1,price=9000},
  ["volkswagen-mk4"]={name="Volkswald Vetta MK4",tier=1,price=10500}, ["expedition-2003"]={name="Falcon Experian",tier=1,price=12100},
  ["deep-warner"]={name="Deep Warner",tier=1,price=13500}, ["civic"]={name="Hondo Civix",tier=1,price=14000},
  ["camry"]={name="Tonyoda Camrio",tier=1,price=16200}, ["cobalt"]={name="Chevlon Cobble",tier=2,price=23400},
  ["audi"]={name="Avanti A4",tier=2,price=30500}, ["bmw-320i"]={name="Bavari 320i",tier=2,price=37700},
  ["sabre-900"]={name="Sabre 900 Turbo",tier=2,price=42000}, ["volkswagen-mk7"]={name="Volkswald Golfo GTI MK7",tier=2,price=45000},
  ["el-paso"]={name="Chevlon El Paso SS",tier=2,price=47000}, ["civix-rk"]={name="Civix RK",tier=2,price=48500},
  ["cooper-s"]={name="Minton Club S",tier=2,price=48500}, ["bmw-e36"]={name="Bavari 325 E36",tier=2,price=52700},
  ["mazda-miata-na"]={name="Mizdo Miato",tier=2,price=52700}, ["rx8"]={name="Mizdo XR-8",tier=2,price=52700},
  ["hondo-integral"]={name="Hondo Integral",tier=2,price=55700}, ["revolution"]={name="Revolution",tier=2,price=56500},
  ["subaru"]={name="Subari WRX",tier=3,price=60600}, ["toyota-gr-corolla"]={name="Toyoda GR Corolo",tier=3,price=60600},
  ["ford"]={name="Falcon Foco RS",tier=3,price=75500}, ["mustang"]={name="Falcon Stallion GT",tier=3,price=89000},
  ["falcon-f150"]={name="Falcon F-150 Thunderbolt",tier=3,price=98000}, ["nissan"]={name="Nitson 350Z",tier=3,price=101800},
  ["toyota-supra-mk3"]={name="Tonyoda Supro",tier=3,price=101800}, ["s2000"]={name="Hondo R2000",tier=3,price=104000},
  ["lexus-is350"]={name="Leksoh IZ 350",tier=3,price=105000}, ["300-srt8"]={name="Crylon 300 S8",tier=3,price=113500},
  ["gro-juzge"]={name="GRO Juzge",tier=3,price=118000}, ["camaro"]={name="Chevlon Camero SS",tier=3,price=125000},
  ["cadicol-bts-5"]={name="Cadicol BTS-5",tier=3,price=129000}, ["dodge-charger"]={name="Bull Pursuit SRT 392",tier=3,price=135000},
  ["bavari-346-je"]={name="Bavari 346 Junk Edition",tier=3,price=150000}, ["mercer-190i"]={name="Mercer 190i",tier=3,price=150000},
  ["bavaris-w2"]={name="Bavari W2",tier=3,price=175000}, ["corbeta-s6"]={name="Chevlon Corbeta S6",tier=4,price=167500},
  ["phoenix-firehawk"]={name="Phoenix Firehawk",tier=4,price=167500}, ["aston-2018"]={name="Anto Marto",tier=4,price=196000},
  ["cobra-apt"]={name="Falcon Stallion Cobra APT",tier=4,price=215000}, ["bmw"]={name="Bavari W4",tier=4,price=250000},
  ["pursuit-1970"]={name="Bull Pursuit R/T '70",tier=4,price=250000}, ["honda-nsx"]={name="Hondo NZX",tier=4,price=284500},
  ["dtx-777"]={name="DTX 777",tier=4,price=300000}, ["hot-rod"]={name="Falcon Deuce Roadster",tier=4,price=302000},
  ["fury"]={name="Plymont Fury",tier=4,price=302000}, ["avanti-rz-k8"]={name="Avanti RZ K8",tier=4,price=320000},
  ["mercer-m21"]={name="Mercer M21",tier=4,price=320000}, ["mercedes-sl650"]={name="Mercer SL650",tier=4,price=320000},
  ["deep-stormclaw"]={name="Deep Stormclaw",tier=4,price=340700}, ["nissan-gtr"]={name="Nitson GR-T",tier=4,price=394000},
  ["viper-2016"]={name="Vipz-16",tier=4,price=450000}, ["camero-priest"]={name="Chevlon Camero Priest",tier=4,price=525000},
  ["mercedes"]={name="Mercer AMV TG-S",tier=5,price=619800}, ["cobra-rt500"]={name="Falcon Stallion Cobra RT500",tier=5,price=705000},
  ["avanti-r8"]={name="Avanti R8",tier=5,price=728000}, ["corbeta-sr1"]={name="Chevlon Corbeta SR1",tier=5,price=867500},
  ["bull-pursuit-hellhack"]={name="Bull Pursuit Hellhack",tier=5,price=920000}, ["monarch-gxl"]={name="Mercer Monarch GXL",tier=5,price=930000},
  ["bullhorn-rt10"]={name="Bullhorn RT 10",tier=5,price=1000000}, ["mclaren-570s"]={name="Loren 570Z",tier=5,price=1050000},
  ["ford-gt"]={name="Falcon TG",tier=5,price=1250000}, ["deep-hellhack"]={name="Deep Hellhack",tier=5,price=1345000},
  ["leksoh-lpr"]={name="Leksoh LPR",tier=5,price=1380000}, ["mclaren-765lt"]={name="Loren 765LZ",tier=5,price=1450000},
  ["cavaretti-512"]={name="Cavaretti Pelirogo 512",tier=5,price=1700000}, ["ferdinand-119-cs"]={name="Ferdinand 119 CS",tier=5,price=2500000},
  ["ferdinand-119-rsr3"]={name="Ferdinand 119 RSR3",tier=5,price=2500000}, ["mazda-787b"]={name="Mizdo 787B",tier=5,price=2500000},
  ["mosler-mt900"]={name="Mordell MT900",tier=5,price=2800000}, ["pegaso-gallante"]={name="Pegaso Gallante SL",tier=5,price=3428000},
  ["pegaso-tornado-gro"]={name="Pegaso Tornado GRO",tier=5,price=3428000}, ["mercer-tk-lt"]={name="Mercer TK-LT",tier=5,price=4500000},
}
local TIER_COLOR = { [0]=B.muted, [1]=Color3.fromRGB(220,220,220), [2]=Color3.fromRGB(140,255,180), [3]=Color3.fromRGB(120,220,255), [4]=Color3.fromRGB(210,150,255), [5]=Color3.fromRGB(255,200,80) }

-- Helpers
local function money(n)
  n = math.floor(tonumber(n) or 0)
  local s = tostring(n)
  local out, c = "", 0
  for i = #s, 1, -1 do out = s:sub(i,i) .. out; c = c + 1; if c % 3 == 0 and i > 1 then out = "," .. out end end
  return "$" .. out
end
local function fmtDist(d)
  d = tonumber(d) or 0
  if d >= 1000 then return string.format("%.1fkm", d/1000) end
  return math.floor(d) .. "m"
end
local function norm(s) return (tostring(s):lower():gsub("[%s%-_%.]", "")) end

-- Scan logic (broad)
local SlugIndex, NameToSlug = {}, {}
for slug, info in pairs(CATALOG) do
  SlugIndex[slug] = info
  NameToSlug[norm(slug)] = slug
  NameToSlug[norm(info.name)] = slug
end

local function identifyVehicle(model)
  for _, key in ipairs({"CarId","Slug","Type","Id","VehicleId","Model","Car","Name"}) do
    local v = model:GetAttribute(key)
    if type(v) == "string" then
      local s = SlugIndex[v] and v or NameToSlug[norm(v)]
      if s then return s end
    end
  end
  for _, d in ipairs(model:GetDescendants()) do
    if d:IsA("StringValue") or d:IsA("ObjectValue") then
      local val = d.Value
      local s
      if type(val) == "string" then s = SlugIndex[val] and val or NameToSlug[norm(val)]
      elseif typeof(val) == "Instance" then s = SlugIndex[val.Name] and val.Name or NameToSlug[norm(val.Name)] end
      if s then return s end
    end
  end
  local n = norm(model.Name)
  if NameToSlug[n] then return NameToSlug[n] end
  local best, len = nil, 0
  for slug, info in pairs(SlugIndex) do
    local ns, nn = norm(slug), norm(info.name)
    if #ns > len and n:find(ns, 1, true) then best, len = slug, #ns end
    if #nn > len and n:find(nn, 1, true) then best, len = slug, #nn end
  end
  return best
end

local function isVehicleModel(model)
  if not model:IsA("Model") then return false end
  if model == LP.Character then return false end
  for _, p in ipairs(Players:GetPlayers()) do if p.Character == model then return false end end
  
  if model:FindFirstChildWhichIsA("VehicleSeat", true) or model:FindFirstChild("DriveSeat") then return true end
  
  local prompt = model:FindFirstChildWhichIsA("ProximityPrompt", true)
  if prompt then
    local act = string.lower(prompt.ActionText)
    if act:find("drive") or act:find("buy") or act:find("enter") then return true end
  end
  
  local n = model.Name:lower()
  if n:find("car") or n:find("vehicle") or n:find("truck") then return true end
  if NameToSlug[norm(model.Name)] then return true end
  
  return false
end

local JUNK_KEYS = {"yard","junkyard","spawn","lot","dealer","stock","forsale"}
local function isInJunkyard(model)
  local p, steps = model.Parent, 0
  while p and p ~= WS and steps < 6 do
    local pn = p.Name:lower()
    for _, kw in ipairs(JUNK_KEYS) do if pn:find(kw) then return true end end
    if p:GetAttribute("Junkyard")==true or p:GetAttribute("ForSale")==true then return true end
    p = p.Parent; steps = steps + 1
  end
  local price = model:GetAttribute("Price") or model:GetAttribute("ForSalePrice")
  if type(price) == "number" and price > 0 then return true end
  return false
end

local function getVehicleRoot(model)
  local root = model.PrimaryPart
  if root and root:IsA("BasePart") then return root end
  local ds = model:FindFirstChild("DriveSeat")
  if ds and ds:IsA("BasePart") then return ds end
  return model:FindFirstChildWhichIsA("BasePart", true)
end

-- Player Data
local function getCash()
  local ls = LP:FindFirstChild("leaderstats")
  if ls then
    for _, name in ipairs({"Cash","Money","Coins","Balance"}) do
      local v = ls:FindFirstChild(name)
      if v and typeof(v.Value) == "number" then return v.Value end
    end
  end
  return nil
end

local function getGarageFolder()
  for _, name in ipairs({"Garage","Cars","OwnedVehicles","OwnedCars","Inventory"}) do
    local v = LP:FindFirstChild(name)
    if v then return v end
  end
  return nil
end

-- Config
local DEFAULTS = {
  theme="Ocean", notifications=true, espEnabled=true, highlight=true, billboard=true,
  buyableOnly=false, junkyardOnly=true, maxDistance=500, maxLabels=20, interval=1.0,
  labelPosition="Above", tierVisibility={true,true,true,true,true},
  fields={name=true,tier=true,price=true,weight=true,distance=true,reason=false,sell=true,profit=true},
}
local config = {}
for k, v in pairs(DEFAULTS) do
  if type(v) == "table" then local c = {} for kk, vv in pairs(v) do c[kk] = vv end config[k] = c
  else config[k] = v end
end
theme = THEMES[config.theme] or THEMES.Ocean
local CONFIG_FILE = "zenx_phone.json"

local function loadConfig()
  if not HAS_FS then return end
  local ok, raw = pcall(function() return readfile(CONFIG_FILE) end)
  if not ok or not raw then return end
  local ok2, data = pcall(function() return HttpService:JSONDecode(raw) end)
  if not ok2 or type(data) ~= "table" then return end
  for k, v in pairs(DEFAULTS) do
    local nv = data[k]
    if nv ~= nil then
      if type(v) == "table" and type(nv) == "table" then for kk in pairs(v) do if nv[kk] ~= nil then config[k][kk] = nv[kk] end end
      elseif type(nv) == type(v) then config[k] = nv end
    end
  end
  theme = THEMES[config.theme] or THEMES.Ocean
end
local function saveConfig()
  if not HAS_FS then return false, "No filesystem" end
  local ok = pcall(function() writefile(CONFIG_FILE, HttpService:JSONEncode(config)) end)
  return ok, ok and "Saved" or "Write failed"
end
loadConfig()

-- Scroll & UI
local ScrollRegistry = {}
local SCROLL_LERP, SCROLL_DEADZONE, SCROLL_RUBBER, SCROLL_WHEEL, SCROLL_INERTIA = 16, 3, 0.28, 48, 0.14
local activeScroll = nil

local function makeScrollPage(parent, key)
  local viewport = Instance.new("Frame", parent)
  viewport.Size = UDim2.new(1, 0, 1, 0)
  viewport.BackgroundTransparency = 1
  viewport.ClipsDescendants = true
  
  local canvas = Instance.new("Frame", viewport)
  canvas.Size = UDim2.new(1, 0, 0, 0)
  canvas.AutomaticSize = Enum.AutomaticSize.Y
  canvas.BackgroundTransparency = 1
  
  local ll = Instance.new("UIListLayout", canvas)
  ll.Padding = UDim.new(0, 6)
  ll.SortOrder = Enum.SortOrder.LayoutOrder
  
  local st = { viewport=viewport, canvas=canvas, target=0, current=0, dragVel=0, isDragging=false, lastY=0, lastT=0, mouseOver=false }
  ScrollRegistry[key] = st

  viewport.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
      st.isDragging = true; st.dragVel = 0; st.lastY = input.Position.Y; st.lastT = tickFn()
      activeScroll = st
    end
  end)
  viewport.MouseEnter:Connect(function() st.mouseOver = true end)
  viewport.MouseLeave:Connect(function() st.mouseOver = false end)
  return viewport, canvas
end

UIS.InputChanged:Connect(function(input)
  if not activeScroll then return end
  if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
  local now = tickFn(); local dy = input.Position.Y - activeScroll.lastY; local dt = now - activeScroll.lastT
  if dt <= 0 then return end
  if math.abs(dy) >= SCROLL_DEADZONE then
    activeScroll.target = activeScroll.target + dy
    activeScroll.dragVel = dy / dt
    activeScroll.lastY = input.Position.Y
    activeScroll.lastT = now
  end
end)

UIS.InputEnded:Connect(function(input)
  if not activeScroll then return end
  if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
    activeScroll.target = activeScroll.target + activeScroll.dragVel * SCROLL_INERTIA
    activeScroll.dragVel = 0; activeScroll.isDragging = false; activeScroll = nil
  end
end)

UIS.InputChanged:Connect(function(input)
  if input.UserInputType ~= Enum.UserInputType.MouseWheel then return end
  for _, st in pairs(ScrollRegistry) do
    if st.mouseOver and st.viewport.Visible then st.target = st.target - input.Position.Z * SCROLL_WHEEL; break end
  end
end)

RunService.RenderStepped:Connect(function(dt)
  for _, st in pairs(ScrollRegistry) do
    if not (st.canvas and st.canvas.Parent) then continue end
    if st.viewport.AbsoluteSize.Y < 1 then continue end
    local minY = -math.max(0, st.canvas.AbsoluteSize.Y - st.viewport.AbsoluteSize.Y)
    local maxY = 0
    local desired
    if st.isDragging then
      if st.target > maxY then desired = maxY + (st.target - maxY) * SCROLL_RUBBER
      elseif st.target < minY then desired = minY + (st.target - minY) * SCROLL_RUBBER
      else desired = st.target end
    else
      st.target = math.clamp(st.target, minY, maxY); desired = st.target
    end
    local diff = desired - st.current
    if math.abs(diff) > 0.5 then st.current = st.current + diff * math.min(1, dt * SCROLL_LERP)
    else st.current = desired end
    st.canvas.Position = UDim2.new(0, 0, 0, st.current)
  end
end)

-- Primitives
local function crn(p, r) local c = Instance.new("UICorner", p); c.CornerRadius = UDim.new(0, r or 6); return c end
local function strk(p, col, thick, trans) local s = Instance.new("UIStroke", p); s.Color = col or B.white; s.Thickness = thick or 1; s.Transparency = trans or 0; return s end
local function grad(p, c1, c2, rot) local g = Instance.new("UIGradient", p); g.Color = ColorSequence.new(c1, c2 or c1); g.Rotation = rot or 90; return g end
local function pad(p, all, h, v)
  local pp = Instance.new("UIPadding", p)
  pp.PaddingTop = UDim.new(0, v or all); pp.PaddingBottom = UDim.new(0, v or all)
  pp.PaddingLeft = UDim.new(0, h or all); pp.PaddingRight = UDim.new(0, h or all); return pp
end

-- Phone Shell
local cam = WS.CurrentCamera
local vp = (cam and cam.ViewportSize) or Vector2.new(1280, 720)
if vp.X < 200 then vp = Vector2.new(1280, 720) end
local phoneW = math.floor(math.min(380, vp.X * 0.28))
local phoneH = math.floor(phoneW * (19.5 / 9))
if phoneH > vp.Y - 50 then phoneH = vp.Y - 50; phoneW = math.floor(phoneH / (19.5/9)) end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ZENXPhoneGui"; screenGui.ResetOnSpawn = false; screenGui.IgnoreGuiInset = true
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling; screenGui.DisplayOrder = 500; screenGui.Enabled = false; screenGui.Parent = PG

local shadowOuter = Instance.new("Frame", screenGui); shadowOuter.Size = UDim2.fromOffset(phoneW + 30, phoneH + 30); shadowOuter.AnchorPoint = Vector2.new(1, 0.5); shadowOuter.Position = UDim2.new(1, -5, 0.5, 12); shadowOuter.BackgroundColor3 = B.black; shadowOuter.BackgroundTransparency = 0.88; shadowOuter.BorderSizePixel = 0; crn(shadowOuter, 46)
local shadowInner = Instance.new("Frame", screenGui); shadowInner.Size = UDim2.fromOffset(phoneW + 14, phoneH + 14); shadowInner.AnchorPoint = Vector2.new(1, 0.5); shadowInner.Position = UDim2.new(1, -13, 0.5, 6); shadowInner.BackgroundColor3 = B.black; shadowInner.BackgroundTransparency = 0.78; shadowInner.BorderSizePixel = 0; crn(shadowInner, 40)

local phone = Instance.new("Frame", screenGui); phone.Size = UDim2.fromOffset(phoneW, phoneH); phone.AnchorPoint = Vector2.new(1, 0.5); phone.Position = UDim2.new(1, 20 + phoneW, 0.5, 0); phone.BackgroundColor3 = Color3.fromRGB(18, 18, 22); phone.BorderSizePixel = 0; phone.ClipsDescendants = true; crn(phone, 36); strk(phone, Color3.fromRGB(60, 60, 70), 1, 0.4); grad(phone, Color3.fromRGB(30, 30, 38), Color3.fromRGB(8, 8, 12), 90)

local screen = Instance.new("Frame", phone); screen.Size = UDim2.new(1, -16, 1, -16); screen.Position = UDim2.new(0, 8, 0, 8); screen.BackgroundColor3 = B.bg; screen.BorderSizePixel = 0; screen.ClipsDescendants = true; crn(screen, 28); grad(screen, Color3.fromRGB(12, 18, 30), Color3.fromRGB(4, 8, 14), 90)

local notch = Instance.new("Frame", screen); notch.Size = UDim2.fromOffset(96, 22); notch.Position = UDim2.new(0.5, -48, 0, 8); notch.BackgroundColor3 = B.black; notch.BorderSizePixel = 0; notch.ZIndex = 10; crn(notch, 11)

local statusBar = Instance.new("Frame", screen); statusBar.Size = UDim2.new(1, 0, 0, 30); statusBar.Position = UDim2.new(0, 0, 0, 6); statusBar.BackgroundTransparency = 1; statusBar.ZIndex = 6; pad(statusBar, 0, 18, 8)
local clockLabel = Instance.new("TextLabel", statusBar); clockLabel.Size = UDim2.new(0.5, 0, 0, 12); clockLabel.Position = UDim2.new(0, 0, 0.5, -6); clockLabel.BackgroundTransparency = 1; clockLabel.Text = os.date("%H:%M"); clockLabel.Font = Enum.Font.GothamBold; clockLabel.TextSize = 10; clockLabel.TextColor3 = B.ink; clockLabel.TextXAlignment = Enum.TextXAlignment.Left
local sigLabel = Instance.new("TextLabel", statusBar); sigLabel.Size = UDim2.new(0.5, 0, 0, 12); sigLabel.Position = UDim2.new(0.5, 0, 0.5, -6); sigLabel.BackgroundTransparency = 1; sigLabel.Text = "5G  ▮▮▮"; sigLabel.Font = Enum.Font.GothamBold; sigLabel.TextSize = 9; sigLabel.TextColor3 = B.ink; sigLabel.TextXAlignment = Enum.TextXAlignment.Right

local topBar = Instance.new("Frame", screen); topBar.Size = UDim2.new(1, 0, 0, 52); topBar.Position = UDim2.new(0, 0, 0, 36); topBar.BackgroundTransparency = 1; topBar.ZIndex = 6; pad(topBar, 0, 14, 8)
local brandMark = Instance.new("Frame", topBar); brandMark.Size = UDim2.fromOffset(34, 34); brandMark.BackgroundColor3 = theme.accent; brandMark.BorderSizePixel = 0; crn(brandMark, 11); grad(brandMark, theme.accent, theme.cyan, 135); strk(brandMark, theme.cyan, 1, 0.6)
local brandLetter = Instance.new("TextLabel", brandMark); brandLetter.Size = UDim2.new(1, 0, 1, 0); brandLetter.BackgroundTransparency = 1; brandLetter.Text = "Z"; brandLetter.Font = Enum.Font.GothamBlack; brandLetter.TextSize = 16; brandLetter.TextColor3 = B.white
local brandName = Instance.new("TextLabel", topBar); brandName.Size = UDim2.new(0, 120, 0, 14); brandName.Position = UDim2.new(0, 44, 0, 2); brandName.BackgroundTransparency = 1; brandName.Text = "ZENX"; brandName.Font = Enum.Font.GothamBlack; brandName.TextSize = 14; brandName.TextColor3 = B.ink; brandName.TextXAlignment = Enum.TextXAlignment.Left
local brandSub = Instance.new("TextLabel", topBar); brandSub.Size = UDim2.new(0, 120, 0, 10); brandSub.Position = UDim2.new(0, 44, 0, 17); brandSub.BackgroundTransparency = 1; brandSub.Text = "VEHICLE INTELLIGENCE"; brandSub.Font = Enum.Font.GothamBold; brandSub.TextSize = 7; brandSub.TextColor3 = B.muted; brandSub.TextXAlignment = Enum.TextXAlignment.Left

local gearBtn = Instance.new("TextButton", topBar); gearBtn.Size = UDim2.fromOffset(28, 28); gearBtn.Position = UDim2.new(1, -28, 0, 3); gearBtn.BackgroundColor3 = B.surface2; gearBtn.Text = "⚙"; gearBtn.Font = Enum.Font.GothamBold; gearBtn.TextSize = 14; gearBtn.TextColor3 = B.ink; crn(gearBtn, 8); strk(gearBtn, B.line, 1, 0.4)
local notifBtn = Instance.new("TextButton", topBar); notifBtn.Size = UDim2.fromOffset(28, 28); notifBtn.Position = UDim2.new(1, -60, 0, 3); notifBtn.BackgroundColor3 = B.surface2; notifBtn.Text = "◉"; notifBtn.Font = Enum.Font.GothamBold; notifBtn.TextSize = 12; notifBtn.TextColor3 = theme.cyan; crn(notifBtn, 8); strk(notifBtn, B.line, 1, 0.4)

local contentHost = Instance.new("Frame", screen); contentHost.Size = UDim2.new(1, -16, 1, -156); contentHost.Position = UDim2.new(0, 8, 0, 92); contentHost.BackgroundTransparency = 1; contentHost.ZIndex = 5; contentHost.ClipsDescendants = true

local navBar = Instance.new("Frame", screen); navBar.Size = UDim2.new(1, -16, 0, 52); navBar.Position = UDim2.new(0, 8, 1, -62); navBar.BackgroundColor3 = Color3.fromRGB(10, 16, 28); navBar.BackgroundTransparency = 0.05; navBar.BorderSizePixel = 0; navBar.ZIndex = 8; crn(navBar, 16); strk(navBar, B.line, 1, 0.3)
local navGrid = Instance.new("UIGridLayout", navBar); navGrid.CellSize = UDim2.new(0.25, -3, 1, -6); navGrid.CellPadding = UDim.new(0, 4, 0, 0); navGrid.SortOrder = Enum.SortOrder.LayoutOrder

local NAV = { { key="dashboard", label="Home", icon="⌂" }, { key="vehicles", label="Vehicles", icon="◎" }, { key="deals", label="Deals", icon="◆" }, { key="garage", label="Garage", icon="⌗" } }
local navBtns = {}
for i, item in ipairs(NAV) do
  local b = Instance.new("TextButton", navBar); b.Size = UDim2.new(1, 0, 1, 0); b.BackgroundColor3 = theme.accent; b.BackgroundTransparency = 1; b.Text = ""; b.LayoutOrder = i; crn(b, 12)
  local icon = Instance.new("TextLabel", b); icon.Name = "Icon"; icon.Size = UDim2.new(1, 0, 0, 18); icon.Position = UDim2.new(0, 0, 0.5, -16); icon.BackgroundTransparency = 1; icon.Text = item.icon; icon.Font = Enum.Font.GothamBold; icon.TextSize = 16; icon.TextColor3 = B.muted
  local lbl = Instance.new("TextLabel", b); lbl.Name = "Label"; lbl.Size = UDim2.new(1, 0, 0, 10); lbl.Position = UDim2.new(0, 0, 0.5, 2); lbl.BackgroundTransparency = 1; lbl.Text = item.label; lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 8; lbl.TextColor3 = B.muted
  navBtns[item.key] = b
end

local homeBar = Instance.new("Frame", screen); homeBar.Size = UDim2.fromOffset(100, 4); homeBar.Position = UDim2.new(0.5, -50, 1, -10); homeBar.BackgroundColor3 = B.white; homeBar.BackgroundTransparency = 0.7; homeBar.BorderSizePixel = 0; crn(homeBar, 999)

-- Pages
local pages = {}
local function newPage(key)
  local host = Instance.new("Frame", contentHost); host.Name = "Page_" .. key; host.Size = UDim2.new(1, 0, 1, 0); host.BackgroundTransparency = 1; host.Visible = false
  local vpFrame, canvas = makeScrollPage(host, key)
  pages[key] = { host = host, viewport = vpFrame, canvas = canvas }
end
for _, k in ipairs({"dashboard","vehicles","deals","garage","esp","settings"}) do newPage(k) end

local function clearCanvas(key)
  local p = pages[key]
  if not p then return end
  for _, c in ipairs(p.canvas:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
end

-- Shared UI Components
local function glassCard(parent, height, order)
  local c = Instance.new("Frame", parent); c.Size = UDim2.new(1, 0, 0, height or 60); c.BackgroundColor3 = B.surface2; c.BackgroundTransparency = 0.1; c.BorderSizePixel = 0; c.LayoutOrder = order or 1; crn(c, 12); strk(c, B.line, 1, 0.4); grad(c, B.surface3, B.surface, 90)
  return c
end

local function statCard(parent, label, value, sub, accent, order)
  local c = glassCard(parent, 64, order); pad(c, 0, 8, 6)
  local l = Instance.new("TextLabel", c); l.Size = UDim2.new(1, 0, 0, 10); l.BackgroundTransparency = 1; l.Text = label:upper(); l.Font = Enum.Font.GothamBold; l.TextSize = 8; l.TextColor3 = B.muted; l.TextXAlignment = Enum.TextXAlignment.Left
  local v = Instance.new("TextLabel", c); v.Size = UDim2.new(1, 0, 0, 18); v.Position = UDim2.new(0, 0, 0, 12); v.BackgroundTransparency = 1; v.Text = value; v.Font = Enum.Font.GothamBlack; v.TextSize = 16; v.TextColor3 = accent or B.ink; v.TextXAlignment = Enum.TextXAlignment.Left; v.TextTruncate = Enum.TextTruncate.AtEnd
  local s = Instance.new("TextLabel", c); s.Size = UDim2.new(1, 0, 0, 10); s.Position = UDim2.new(0, 0, 0, 32); s.BackgroundTransparency = 1; s.Text = sub or ""; s.Font = Enum.Font.Gotham; s.TextSize = 8; s.TextColor3 = B.muted; s.TextXAlignment = Enum.TextXAlignment.Left
  local dot = Instance.new("Frame", c); dot.Size = UDim2.fromOffset(5, 5); dot.Position = UDim2.new(1, -12, 0, 8); dot.BackgroundColor3 = accent or theme.accent; dot.BorderSizePixel = 0; crn(dot, 999); strk(dot, accent or theme.accent, 2, 0.4)
  return c
end

local function sectionHead(parent, text, small, order)
  local row = Instance.new("Frame", parent); row.Size = UDim2.new(1, 0, 0, 16); row.BackgroundTransparency = 1; row.LayoutOrder = order or 1
  local l = Instance.new("TextLabel", row); l.Size = UDim2.new(1, -60, 1, 0); l.BackgroundTransparency = 1; l.Text = text:upper(); l.Font = Enum.Font.GothamBold; l.TextSize = 9; l.TextColor3 = B.muted; l.TextXAlignment = Enum.TextXAlignment.Left
  if small then local s = Instance.new("TextLabel", row); s.Size = UDim2.fromOffset(60, 16); s.Position = UDim2.new(1, -60, 0, 0); s.BackgroundTransparency = 1; s.Text = small:upper(); s.Font = Enum.Font.GothamBold; s.TextSize = 8; s.TextColor3 = B.muted; s.TextXAlignment = Enum.TextXAlignment.Right end
  return row
end

local function toggleRow(parent, key, title, desc, order)
  local row = Instance.new("Frame", parent); row.Size = UDim2.new(1, 0, 0, desc and 30 or 20); row.BackgroundTransparency = 1; row.LayoutOrder = order or 1
  local l = Instance.new("TextLabel", row); l.Size = UDim2.new(1, -40, 0, 12); l.BackgroundTransparency = 1; l.Text = title; l.Font = Enum.Font.GothamMedium; l.TextSize = 10; l.TextColor3 = B.ink; l.TextXAlignment = Enum.TextXAlignment.Left
  if desc then local d = Instance.new("TextLabel", row); d.Size = UDim2.new(1, -40, 0, 10); d.Position = UDim2.new(0, 0, 0, 12); d.BackgroundTransparency = 1; d.Text = desc; d.Font = Enum.Font.Gotham; d.TextSize = 8; d.TextColor3 = B.muted; d.TextXAlignment = Enum.TextXAlignment.Left end
  
  local track = Instance.new("TextButton", row); track.Size = UDim2.fromOffset(28, 16); track.Position = UDim2.new(1, -28, 0, 2); track.BackgroundColor3 = config[key] and theme.accent or Color3.fromRGB(52, 65, 82); track.Text = ""; track.AutoButtonColor = false; crn(track, 999)
  local dot = Instance.new("Frame", track); dot.Size = UDim2.fromOffset(12, 12); dot.Position = config[key] and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6); dot.BackgroundColor3 = B.white; dot.BorderSizePixel = 0; crn(dot, 999)
  
  track.MouseButton1Click:Connect(function()
    config[key] = not config[key]
    track.BackgroundColor3 = config[key] and theme.accent or Color3.fromRGB(52, 65, 82)
    dot.Position = config[key] and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
  end)
  return row
end

local function sliderRow(parent, key, title, min, max, step, suffix, order)
  suffix = suffix or ""
  local row = Instance.new("Frame", parent); row.Size = UDim2.new(1, 0, 0, 26); row.BackgroundTransparency = 1; row.LayoutOrder = order or 1
  local l = Instance.new("TextLabel", row); l.Size = UDim2.new(1, -40, 0, 12); l.BackgroundTransparency = 1; l.Text = title; l.Font = Enum.Font.GothamMedium; l.TextSize = 10; l.TextColor3 = B.ink; l.TextXAlignment = Enum.TextXAlignment.Left
  local v = Instance.new("TextLabel", row); v.Size = UDim2.fromOffset(40, 12); v.Position = UDim2.new(1, -40, 0, 0); v.BackgroundTransparency = 1; v.Text = tostring(config[key]) .. suffix; v.Font = Enum.Font.GothamBold; v.TextSize = 9; v.TextColor3 = theme.cyan; v.TextXAlignment = Enum.TextXAlignment.Right
  
  local track = Instance.new("Frame", row); track.Size = UDim2.new(1, 0, 0, 3); track.Position = UDim2.new(0, 0, 0, 18); track.BackgroundColor3 = Color3.fromRGB(52, 65, 82); track.BorderSizePixel = 0; crn(track, 999)
  local pct = (config[key] - min) / math.max(0.001, max - min)
  local fill = Instance.new("Frame", track); fill.Size = UDim2.new(pct, 0, 1, 0); fill.BackgroundColor3 = theme.accent; fill.BorderSizePixel = 0; crn(fill, 999)
  local thumb = Instance.new("Frame", track); thumb.Size = UDim2.fromOffset(8, 8); thumb.Position = UDim2.new(pct, -4, 0.5, -4); thumb.BackgroundColor3 = B.white; thumb.BorderSizePixel = 0; crn(thumb, 999)
  
  local dragging = false
  local function update(absX)
    local p = math.clamp((absX - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
    local raw = min + p * (max - min)
    local v2 = math.clamp(min + math.floor((raw - min) / step + 0.5) * step, min, max)
    config[key] = v2
    fill.Size = UDim2.new(p, 0, 1, 0); thumb.Position = UDim2.new(p, -4, 0.5, -4)
    v.Text = (step < 1 and string.format("%.1f", v2) or tostring(v2)) .. suffix
  end
  track.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = true; update(i.Position.X) end end)
  UIS.InputChanged:Connect(function(i) if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then update(i.Position.X) end end)
  UIS.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end end)
  return row
end

local function dropdownRow(parent, key, title, opts, order)
  local row = Instance.new("Frame", parent); row.Size = UDim2.new(1, 0, 0, 22); row.BackgroundTransparency = 1; row.LayoutOrder = order or 1
  local l = Instance.new("TextLabel", row); l.Size = UDim2.new(0.5, 0, 1, 0); l.BackgroundTransparency = 1; l.Text = title; l.Font = Enum.Font.GothamMedium; l.TextSize = 10; l.TextColor3 = B.ink; l.TextXAlignment = Enum.TextXAlignment.Left
  local b = Instance.new("TextButton", row); b.Size = UDim2.new(0.5, 0, 0, 20); b.Position = UDim2.new(0.5, 0, 0.5, -10); b.BackgroundColor3 = Color3.fromRGB(14, 20, 32); b.Text = tostring(config[key]); b.Font = Enum.Font.GothamMedium; b.TextSize = 9; b.TextColor3 = B.ink; b.AutoButtonColor = false; crn(b, 6); strk(b, B.line, 1, 0.5)
  b.MouseButton1Click:Connect(function()
    local idx = 1
    for i, o in ipairs(opts) do if tostring(config[key]) == tostring(o) then idx = i; break end end
    idx = idx % #opts + 1
    config[key] = opts[idx]
    b.Text = tostring(opts[idx])
  end)
  return row
end

local function vehicleCard(parent, v, order, onTap)
  local c = Instance.new("TextButton", parent); c.Size = UDim2.new(1, 0, 0, 44); c.BackgroundColor3 = B.surface2; c.BackgroundTransparency = 0.1; c.Text = ""; c.LayoutOrder = order or 1; c.AutoButtonColor = false; crn(c, 10); strk(c, B.line, 1, 0.4); grad(c, B.surface3, B.surface, 90)
  c.MouseButton1Click:Connect(function() pcall(onTap) end)
  
  local tile = Instance.new("Frame", c); tile.Size = UDim2.fromOffset(28, 28); tile.Position = UDim2.new(0, 8, 0.5, -14); tile.BackgroundColor3 = theme.accent; tile.BorderSizePixel = 0; crn(tile, 8); grad(tile, theme.accent, theme.cyan, 135); strk(tile, theme.cyan, 1, 0.5)
  local tl = Instance.new("TextLabel", tile); tl.Size = UDim2.new(1, 0, 1, 0); tl.BackgroundTransparency = 1; tl.Text = v.tier > 0 and ("T" .. v.tier) or "?"; tl.Font = Enum.Font.GothamBlack; tl.TextSize = 11; tl.TextColor3 = B.white
  
  local n = Instance.new("TextLabel", c); n.Size = UDim2.new(1, -90, 0, 12); n.Position = UDim2.new(0, 44, 0, 8); n.BackgroundTransparency = 1; n.Text = v.name; n.Font = Enum.Font.GothamBold; n.TextSize = 10; n.TextColor3 = B.ink; n.TextXAlignment = Enum.TextXAlignment.Left; n.TextTruncate = Enum.TextTruncate.AtEnd
  local m = Instance.new("TextLabel", c); m.Size = UDim2.new(1, -90, 0, 10); m.Position = UDim2.new(0, 44, 0, 22); m.BackgroundTransparency = 1; m.Text = fmtDist(v.distance) .. (v.price > 0 and (" · " .. money(v.price)) or ""); m.Font = Enum.Font.Gotham; m.TextSize = 8; m.TextColor3 = B.muted; m.TextXAlignment = Enum.TextXAlignment.Left
  
  local statusCol = (v.status == "AVAILABLE" or v.status == "PARKED") and B.green or (v.status == "OCCUPIED") and B.amber or B.muted
  local p = Instance.new("Frame", c); p.Size = UDim2.fromOffset(0, 12); p.Position = UDim2.new(1, -8, 0.5, -6); p.AnchorPoint = Vector2.new(1, 0); p.BackgroundColor3 = statusCol; p.BackgroundTransparency = 0.9; p.BorderSizePixel = 0; p.AutomaticSize = Enum.AutomaticSize.X; crn(p, 4); strk(p, statusCol, 1, 0.6); pad(p, 0, 4, 0)
  local pl = Instance.new("TextLabel", p); pl.Size = UDim2.new(0, 0, 1, 0); pl.BackgroundTransparency = 1; pl.Text = v.status:upper(); pl.Font = Enum.Font.GothamBold; pl.TextSize = 7; pl.TextColor3 = statusCol; pl.AutomaticSize = Enum.AutomaticSize.X
  return c
end

-- Data Cache
local vehiclesCache, garageCache = {}, {}
local cashCache, lastScanAt, scanCycle = nil, 0, 0

local function refreshData()
  pcall(function()
    local playerPos = nil
    local char = LP.Character
    if char then local hrp = char:FindFirstChild("HumanoidRootPart"); if hrp then playerPos = hrp.Position end end
    
    vehiclesCache = {}
    local seen = {}
    for _, inst in ipairs(WS:GetDescendants()) do
      if isVehicleModel(inst) and not seen[inst] then
        seen[inst] = true
        local root = getVehicleRoot(inst)
        if root then
          local slug = identifyVehicle(inst)
          local info = slug and SlugIndex[slug] or { name=inst.Name, tier=0, price=0 }
          local dist = playerPos and (root.Position - playerPos).Magnitude or 0
          vehiclesCache[#vehiclesCache+1] = {
            model=inst, name=info.name, tier=info.tier, price=info.price,
            distance=dist, root=root, status=isInJunkyard(inst) and "AVAILABLE" or "PARKED",
            junkyard=isInJunkyard(inst)
          }
        end
      end
    end
    table.sort(vehiclesCache, function(a, b) return a.distance < b.distance end)
    
    garageCache = {}
    local gf = getGarageFolder()
    if gf then
      for _, item in ipairs(gf:GetChildren()) do
        local slug = identifyVehicle(item)
        local info = slug and SlugIndex[slug] or { name=item.Name, tier=0, price=0 }
        garageCache[#garageCache+1] = { name=info.name, tier=info.tier, value=item:GetAttribute("Value") or info.price, condition="Good" }
      end
    end
    
    cashCache = getCash()
    lastScanAt = clock()
    scanCycle = scanCycle + 1
  end)
end

-- Build Pages
local function buildDashboard()
  clearCanvas("dashboard")
  local page = pages.dashboard.canvas
  
  local hero = glassCard(page, 84, 1); strk(hero, theme.accent, 1, 0.5); grad(hero, Color3.fromRGB(18, 40, 80), Color3.fromRGB(8, 14, 28), 135); pad(hero, 0, 12, 10)
  local ring = Instance.new("Frame", hero); ring.Size = UDim2.fromOffset(150, 150); ring.Position = UDim2.new(1, -60, 0, -60); ring.BackgroundColor3 = theme.accent; ring.BackgroundTransparency = 0.94; ring.BorderSizePixel = 0; crn(ring, 999)
  local h1 = Instance.new("TextLabel", hero); h1.Size = UDim2.new(1, 0, 0, 10); h1.BackgroundTransparency = 1; h1.Text = "VEHICLE PULSE"; h1.Font = Enum.Font.GothamBlack; h1.TextSize = 8; h1.TextColor3 = theme.cyan; h1.TextXAlignment = Enum.TextXAlignment.Left
  local h2 = Instance.new("TextLabel", hero); h2.Size = UDim2.new(1, 0, 0, 20); h2.Position = UDim2.new(0, 0, 0, 12); h2.BackgroundTransparency = 1; h2.Text = "Live scan"; h2.Font = Enum.Font.GothamBlack; h2.TextSize = 20; h2.TextColor3 = B.ink; h2.TextXAlignment = Enum.TextXAlignment.Left
  local p = Instance.new("TextLabel", hero); p.Size = UDim2.new(1, 0, 0, 12); p.Position = UDim2.new(0, 0, 0, 34); p.BackgroundTransparency = 1; p.Text = "Reading Workspace for vehicle models"; p.Font = Enum.Font.Gotham; p.TextSize = 8; p.TextColor3 = B.muted; p.TextXAlignment = Enum.TextXAlignment.Left
  local pill = Instance.new("Frame", hero); pill.Size = UDim2.new(0, 150, 0, 18); pill.Position = UDim2.new(0, 0, 0, 52); pill.BackgroundColor3 = B.green; pill.BackgroundTransparency = 0.88; pill.BorderSizePixel = 0; crn(pill, 999); strk(pill, B.green, 1, 0.5); pad(pill, 0, 6, 0)
  local pl = Instance.new("TextLabel", pill); pl.Size = UDim2.new(1, 0, 1, 0); pl.BackgroundTransparency = 1; pl.Text = "LIVE · " .. #vehiclesCache .. " VEHICLES"; pl.Font = Enum.Font.GothamBold; pl.TextSize = 8; pl.TextColor3 = B.green
  
  local grid = Instance.new("Frame", page); grid.Size = UDim2.new(1, 0, 0, 136); grid.BackgroundTransparency = 1; grid.LayoutOrder = 2
  local gl = Instance.new("UIGridLayout", grid); gl.CellSize = UDim2.new(0.5, -3, 0, 64); gl.CellPadding = UDim2.new(0, 6, 0, 8); gl.SortOrder = Enum.SortOrder.LayoutOrder
  local netWorth = cashCache or 0
  for _, g in ipairs(garageCache) do netWorth = netWorth + (g.value or 0) end
  local closest = vehiclesCache[1]
  statCard(grid, "Balance", cashCache and money(cashCache) or "—", "Live wallet", B.green, 1)
  statCard(grid, "Net worth", cashCache and money(netWorth) or "—", "Cash + garage", theme.cyan, 2)
  statCard(grid, "Tracked", tostring(#vehiclesCache), "In scan range", theme.accent, 3)
  statCard(grid, "Closest", closest and fmtDist(closest.distance) or "—", closest and closest.name or "None", B.amber, 4)

  sectionHead(page, "Vehicle tracker", "top 3", 3)
  local tracker = Instance.new("Frame", page); tracker.Size = UDim2.new(1, 0, 0, 0); tracker.AutomaticSize = Enum.AutomaticSize.Y; tracker.BackgroundTransparency = 1; tracker.LayoutOrder = 4
  local tl = Instance.new("UIListLayout", tracker); tl.Padding = UDim.new(0, 6)
  if #vehiclesCache == 0 then
    local e = Instance.new("TextLabel", tracker); e.Size = UDim2.new(1, 0, 0, 30); e.BackgroundTransparency = 1; e.Text = "No vehicles in Workspace."; e.Font = Enum.Font.Gotham; e.TextSize = 9; e.TextColor3 = B.muted; e.TextWrapped = true
  else
    for i = 1, math.min(3, #vehiclesCache) do vehicleCard(tracker, vehiclesCache[i], i, function() openVehicleDetail(vehiclesCache[i]) end) end
  end

  sectionHead(page, "System capabilities", "source status", 5)
  local capsCard = glassCard(page, 90, 6); pad(capsCard, 0, 10, 8)
  local capsList = Instance.new("Frame", capsCard); capsList.Size = UDim2.new(1, 0, 1, 0); capsList.BackgroundTransparency = 1
  local cl = Instance.new("UIListLayout", capsList); cl.Padding = UDim.new(0, 2)
  local caps = { {"Vehicle Data","LIVE",B.green}, {"Vehicle Pricing","PARTIAL",B.amber}, {"Vehicle Weights","LIVE",B.green}, {"Garage Data","LIVE",B.green}, {"Net Worth Analytics","LIVE",B.green} }
  for i, c in ipairs(caps) do
    local r = Instance.new("Frame", capsList); r.Size = UDim2.new(1, 0, 0, 12); r.BackgroundTransparency = 1; r.LayoutOrder = i
    local a = Instance.new("TextLabel", r); a.Size = UDim2.new(0.65, 0, 1, 0); a.BackgroundTransparency = 1; a.Text = c[1]; a.Font = Enum.Font.GothamMedium; a.TextSize = 9; a.TextColor3 = B.ink; a.TextXAlignment = Enum.TextXAlignment.Left
    local b = Instance.new("TextLabel", r); b.Size = UDim2.new(0.35, 0, 1, 0); b.Position = UDim2.new(0.65, 0, 0, 0); b.BackgroundTransparency = 1; b.Text = c[2]; b.Font = Enum.Font.GothamBold; b.TextSize = 8; b.TextColor3 = c[3]; b.TextXAlignment = Enum.TextXAlignment.Right
  end
  
  sectionHead(page, "ESP control center", "config", 7)
  local espCard = glassCard(page, 82, 8); pad(espCard, 0, 10, 8)
  local et = Instance.new("Frame", espCard); et.Size = UDim2.new(1, 0, 0, 18); et.BackgroundTransparency = 1
  local el = Instance.new("TextLabel", et); el.Size = UDim2.new(1, -40, 0, 12); el.BackgroundTransparency = 1; el.Text = "Vehicle ESP"; el.Font = Enum.Font.GothamBold; el.TextSize = 10; el.TextColor3 = B.ink; el.TextXAlignment = Enum.TextXAlignment.Left
  local etrack = Instance.new("TextButton", et); etrack.Size = UDim2.fromOffset(28, 16); etrack.Position = UDim2.new(1, -28, 0, 2); etrack.BackgroundColor3 = config.espEnabled and theme.accent or Color3.fromRGB(52, 65, 82); etrack.Text = ""; etrack.AutoButtonColor = false; crn(etrack, 999)
  local edot = Instance.new("Frame", etrack); edot.Size = UDim2.fromOffset(12, 12); edot.Position = config.espEnabled and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6); edot.BackgroundColor3 = B.white; edot.BorderSizePixel = 0; crn(edot, 999)
  etrack.MouseButton1Click:Connect(function()
    config.espEnabled = not config.espEnabled
    etrack.BackgroundColor3 = config.espEnabled and theme.accent or Color3.fromRGB(52, 65, 82)
    edot.Position = config.espEnabled and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
  end)
  
  local pv = Instance.new("Frame", espCard); pv.Size = UDim2.new(1, 0, 0, 40); pv.Position = UDim2.new(0, 0, 0, 22); pv.BackgroundColor3 = Color3.fromRGB(13, 43, 77); pv.BackgroundTransparency = 0.15; pv.BorderSizePixel = 0; crn(pv, 8); strk(pv, theme.accent, 1, 0.6); pad(pv, 0, 8, 4)
  local pvl = Instance.new("Frame", pv); pvl.Size = UDim2.new(1, 0, 1, 0); pvl.BackgroundTransparency = 1
  local pll = Instance.new("UIListLayout", pvl); pll.Padding = UDim.new(0, 1)
  local v1 = vehiclesCache[1]
  local lines = {"No vehicles", "—"}
  if v1 then lines = {v1.name .. (v1.tier>0 and " · T"..v1.tier or ""), fmtDist(v1.distance).." · "..v1.status} end
  for i, line in ipairs(lines) do local l = Instance.new("TextLabel", pvl); l.Size = UDim2.new(1, 0, 0, 10); l.BackgroundTransparency = 1; l.Text = line; l.Font = Enum.Font.GothamMedium; l.TextSize = 8; l.TextColor3 = i==1 and B.ink or B.muted; l.TextXAlignment = Enum.TextXAlignment.Left; l.LayoutOrder = i end
end

local function buildVehicles()
  clearCanvas("vehicles")
  local page = pages.vehicles.canvas
  sectionHead(page, "Nearby vehicles", "live scan", 1)
  local sw = glassCard(page, 28, 2); pad(sw, 0, 8, 0)
  local sb = Instance.new("TextBox", sw); sb.Size = UDim2.new(1, 0, 1, 0); sb.BackgroundTransparency = 1; sb.PlaceholderText = "Search vehicles..."; sb.PlaceholderColor3 = B.muted; sb.TextColor3 = B.ink; sb.Font = Enum.Font.GothamMedium; sb.TextSize = 9; sb.ClearTextOnFocus = false; sb.TextXAlignment = Enum.TextXAlignment.Left
  sb:GetPropertyChangedSignal("Text"):Connect(function() refreshVehicleList(sb.Text) end)
  
  local list = Instance.new("Frame", page); list.Size = UDim2.new(1, 0, 0, 0); list.AutomaticSize = Enum.AutomaticSize.Y; list.BackgroundTransparency = 1; list.LayoutOrder = 3
  local ll = Instance.new("UIListLayout", list); ll.Padding = UDim.new(0, 6)
  vListHost = list
  refreshVehicleList("")
end

function refreshVehicleList(q)
  if not vListHost or not vListHost.Parent then return end
  for _, c in ipairs(vListHost:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
  local list = {}
  for _, v in ipairs(vehiclesCache) do if q == "" or v.name:lower():find(q:lower(), 1, true) then list[#list+1] = v end end
  if #list == 0 then local e = Instance.new("TextLabel", vListHost); e.Size = UDim2.new(1, 0, 0, 30); e.BackgroundTransparency = 1; e.Text = "No match."; e.Font = Enum.Font.Gotham; e.TextSize = 9; e.TextColor3 = B.muted; e.TextWrapped = true
  else for i, v in ipairs(list) do vehicleCard(vListHost, v, i, function() openVehicleDetail(v) end) end end
end
local vListHost = nil

local function buildDeals()
  clearCanvas("deals")
  local page = pages.deals.canvas
  sectionHead(page, "Deal intelligence", "junkyard", 1)
  local deals = {}
  for _, v in ipairs(vehiclesCache) do if v.junkyard and v.price > 0 then deals[#deals+1] = v end end
  local grid = Instance.new("Frame", page); grid.Size = UDim2.new(1, 0, 0, 136); grid.BackgroundTransparency = 1; grid.LayoutOrder = 2
  local gl = Instance.new("UIGridLayout", grid); gl.CellSize = UDim2.new(0.5, -3, 0, 64); gl.CellPadding = UDim.new(0, 6, 0, 8); gl.SortOrder = Enum.SortOrder.LayoutOrder
  local total = 0; local cheap = nil
  for _, d in ipairs(deals) do total = total + d.price; if not cheap or d.price < cheap.price then cheap = d end end
  statCard(grid, "Candidates", tostring(#deals), "Finds", theme.accent, 1)
  statCard(grid, "Total value", money(total), "Combined", theme.cyan, 2)
  statCard(grid, "Cheapest", cheap and money(cheap.price) or "—", cheap and cheap.name or "—", B.green, 3)
  statCard(grid, "Avg price", #deals>0 and money(total/#deals) or "—", "Mean", B.amber, 4)
  
  sectionHead(page, "Junkyard list", nil, 3)
  local list = Instance.new("Frame", page); list.Size = UDim2.new(1, 0, 0, 0); list.AutomaticSize = Enum.AutomaticSize.Y; list.BackgroundTransparency = 1; list.LayoutOrder = 4
  local ll = Instance.new("UIListLayout", list); ll.Padding = UDim.new(0, 6)
  for i, v in ipairs(deals) do vehicleCard(list, v, i, function() openVehicleDetail(v) end) end
  if #deals == 0 then local e = Instance.new("TextLabel", list); e.Size = UDim2.new(1, 0, 0, 30); e.BackgroundTransparency = 1; e.Text = "No junkyard vehicles found."; e.Font = Enum.Font.Gotham; e.TextSize = 9; e.TextColor3 = B.muted end
end

local function buildGarage()
  clearCanvas("garage")
  local page = pages.garage.canvas
  sectionHead(page, "Garage analytics", "owned", 1)
  local grid = Instance.new("Frame", page); grid.Size = UDim2.new(1, 0, 0, 136); grid.BackgroundTransparency = 1; grid.LayoutOrder = 2
  local gl = Instance.new("UIGridLayout", grid); gl.CellSize = UDim2.new(0.5, -3, 0, 64); gl.CellPadding = UDim.new(0, 6, 0, 8); gl.SortOrder = Enum.SortOrder.LayoutOrder
  local total = 0; for _, g in ipairs(garageCache) do total = total + g.value end
  statCard(grid, "Stored", tostring(#garageCache), "Vehicles", theme.accent, 1)
  statCard(grid, "Value", money(total), "Total", B.green, 2)
  statCard(grid, "Capacity", #garageCache .. " / 10", "Slots", theme.cyan, 3)
  statCard(grid, "Free", tostring(math.max(0, 10 - #garageCache)), "Open", B.amber, 4)
  
  sectionHead(page, "Stored vehicles", nil, 3)
  local list = Instance.new("Frame", page); list.Size = UDim2.new(1, 0, 0, 0); list.AutomaticSize = Enum.AutomaticSize.Y; list.BackgroundTransparency = 1; list.LayoutOrder = 4
  local ll = Instance.new("UIListLayout", list); ll.Padding = UDim.new(0, 6)
  if #garageCache == 0 then local e = Instance.new("TextLabel", list); e.Size = UDim2.new(1, 0, 0, 30); e.BackgroundTransparency = 1; e.Text = "No garage data detected."; e.Font = Enum.Font.Gotham; e.TextSize = 9; e.TextColor3 = B.muted
  else for i, g in ipairs(garageCache) do vehicleCard(list, {name=g.name, tier=g.tier, price=g.value, distance=0, status="PARKED"}, i, function() end) end end
end

local function buildESP()
  clearCanvas("esp")
  local page = pages.esp.canvas
  sectionHead(page, "ESP configuration", "local", 1)
  local mc = glassCard(page, 80, 2); pad(mc, 0, 8, 6)
  local ml = Instance.new("Frame", mc); ml.Size = UDim2.new(1, 0, 1, 0); ml.BackgroundTransparency = 1; local mll = Instance.new("UIListLayout", ml); mll.Padding = UDim.new(0, 4)
  toggleRow(ml, "espEnabled", "Vehicle ESP", nil, 1)
  toggleRow(ml, "highlight", "Highlight", nil, 2)
  toggleRow(ml, "billboard", "Billboard", nil, 3)
  
  sectionHead(page, "Display", nil, 3)
  local dc = glassCard(page, 120, 4); pad(dc, 0, 8, 6)
  local dl = Instance.new("Frame", dc); dl.Size = UDim2.new(1, 0, 1, 0); dl.BackgroundTransparency = 1; local dll = Instance.new("UIListLayout", dl); dll.Padding = UDim.new(0, 4)
  toggleRow(dl, "buyableOnly", "Buyable only", nil, 1)
  sliderRow(dl, "maxDistance", "Max distance", 50, 2000, 50, "m", 2)
  sliderRow(dl, "maxLabels", "Max labels", 1, 50, 1, "", 3)
  sliderRow(dl, "interval", "Update rate", 0.2, 5, 0.2, "s", 4)
  dropdownRow(dl, "labelPosition", "Position", {"Above","Below","Center"}, 5)
  
  sectionHead(page, "Tiers", nil, 5)
  local tc = glassCard(page, 116, 6); pad(tc, 0, 8, 6)
  local tl = Instance.new("Frame", tc); tl.Size = UDim2.new(1, 0, 1, 0); tl.BackgroundTransparency = 1; local tll = Instance.new("UIListLayout", tl); tll.Padding = UDim.new(0, 2)
  for t = 1, 5 do toggleRow(tl, "tierVisibility", "Tier " .. t, nil, t) end
  
  sectionHead(page, "Live label", nil, 7)
  local pc = glassCard(page, 50, 8); pad(pc, 0, 8, 6)
  local pvl = Instance.new("Frame", pc); pvl.Size = UDim2.new(1, 0, 1, 0); pvl.BackgroundTransparency = 1; local pll = Instance.new("UIListLayout", pvl); pll.Padding = UDim.new(0, 2)
  local v = vehiclesCache[1]
  local lines = {"No vehicles in scan", "—"}
  if v then lines = {v.name .. (v.tier>0 and " · T"..v.tier or ""), money(v.price).." · "..fmtDist(v.distance)} end
  for i, line in ipairs(lines) do local l = Instance.new("TextLabel", pvl); l.Size = UDim2.new(1, 0, 0, 12); l.BackgroundTransparency = 1; l.Text = line; l.Font = Enum.Font.GothamMedium; l.TextSize = 9; l.TextColor3 = i==1 and B.ink or B.muted; l.TextXAlignment = Enum.TextXAlignment.Left; l.LayoutOrder = i end
end

local function buildSettings()
  clearCanvas("settings")
  local page = pages.settings.canvas
  sectionHead(page, "Accent presets", nil, 1)
  local tc = glassCard(page, 64, 2); pad(tc, 0, 8, 6)
  local tg = Instance.new("Frame", tc); tg.Size = UDim2.new(1, 0, 1, 0); tg.BackgroundTransparency = 1
  local tgl = Instance.new("UIGridLayout", tg); tgl.CellSize = UDim2.new(0.33, -4, 0.5, -2); tgl.CellPadding = UDim.new(0, 6, 0, 4); tgl.SortOrder = Enum.SortOrder.LayoutOrder
  local names = {"Ocean","Ember","Forest","Nebula","Emerald","Crimson"}
  for i, name in ipairs(names) do
    local t = THEMES[name]
    local active = config.theme == name
    local b = Instance.new("TextButton", tg); b.Size = UDim2.new(1, 0, 1, 0); b.BackgroundColor3 = B.surface2; b.BackgroundTransparency = 0.15; b.Text = ""; b.AutoButtonColor = false; b.LayoutOrder = i; crn(b, 6); strk(b, active and t.accent or B.line, active and 2 or 1, active and 0.2 or 0.5)
    local sw = Instance.new("Frame", b); sw.Size = UDim2.fromOffset(12, 12); sw.Position = UDim2.new(0.5, -6, 0, 4); sw.BackgroundColor3 = t.accent; sw.BorderSizePixel = 0; crn(sw, 999)
    local lbl = Instance.new("TextLabel", b); lbl.Size = UDim2.new(1, 0, 0, 8); lbl.Position = UDim2.new(0, 0, 0, 18); lbl.BackgroundTransparency = 1; lbl.Text = name; lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 7; lbl.TextColor3 = active and B.ink or B.muted
    b.MouseButton1Click:Connect(function()
      config.theme = name; theme = THEMES[name]
      brandMark.BackgroundColor3 = theme.accent
      for _, ch in ipairs(brandMark:GetChildren()) do if ch:IsA("UIGradient") then ch.Color = ColorSequence.new(theme.accent, theme.cyan) end end
      navigateTo("settings")
    end)
  end
  
  sectionHead(page, "Interface", nil, 3)
  local ic = glassCard(page, 34, 4); pad(ic, 0, 8, 6)
  local il = Instance.new("Frame", ic); il.Size = UDim2.new(1, 0, 1, 0); il.BackgroundTransparency = 1; local ill = Instance.new("UIListLayout", il); ill.Padding = UDim.new(0, 2)
  toggleRow(il, "notifications", "Notifications", nil, 1)
  
  sectionHead(page, "Config", nil, 5)
  local cc = glassCard(page, 64, 6); pad(cc, 0, 8, 6)
  local cl = Instance.new("Frame", cc); cl.Size = UDim2.new(1, 0, 1, 0); cl.BackgroundTransparency = 1; local cll = Instance.new("UIListLayout", cl); cll.Padding = UDim.new(0, 4)
  local sb = Instance.new("TextButton", cl); sb.Size = UDim2.new(1, 0, 0, 20); sb.BackgroundColor3 = theme.accent; sb.Text = "Save Configuration"; sb.Font = Enum.Font.GothamBold; sb.TextSize = 9; sb.TextColor3 = B.white; sb.AutoButtonColor = false; sb.LayoutOrder = 1; crn(sb, 6)
  sb.MouseButton1Click:Connect(function()
    local ok, msg = saveConfig()
    openModal("Config", function(body) local l = Instance.new("TextLabel", body); l.Size = UDim2.new(1, 0, 0, 20); l.BackgroundTransparency = 1; l.Text = msg; l.Font = Enum.Font.Gotham; l.TextSize = 10; l.TextColor3 = B.ink end)
  end)
  local rb = Instance.new("TextButton", cl); rb.Size = UDim2.new(1, 0, 0, 20); rb.BackgroundColor3 = B.surface2; rb.Text = "Reset Defaults"; rb.Font = Enum.Font.GothamBold; rb.TextSize = 9; rb.TextColor3 = B.ink; rb.AutoButtonColor = false; rb.LayoutOrder = 2; crn(rb, 6); strk(rb, B.line, 1, 0.4)
  rb.MouseButton1Click:Connect(function()
    for k, v in pairs(DEFAULTS) do if type(v) == "table" then local c = {} for kk, vv in pairs(v) do c[kk] = vv end config[k] = c else config[k] = v end end
    theme = THEMES[config.theme] or THEMES.Ocean
    navigateTo("settings")
  end)
end

-- Navigation
local currentPage = "dashboard"
local function navigateTo(key)
  if not pages[key] then return end
  for k, p in pairs(pages) do p.host.Visible = (k == key) end
  currentPage = key
  for k, b in pairs(navBtns) do
    local active = (k == key)
    b.BackgroundTransparency = active and 0.8 or 1
    for _, ch in ipairs(b:GetChildren()) do if ch:IsA("TextLabel") then ch.TextColor3 = active and B.ink or B.muted end end
  end
  pcall(function()
    if key == "dashboard" then buildDashboard() end
    if key == "vehicles" then buildVehicles() end
    if key == "deals" then buildDeals() end
    if key == "garage" then buildGarage() end
    if key == "esp" then buildESP() end
    if key == "settings" then buildSettings() end
  end)
end

for k, b in pairs(navBtns) do b.MouseButton1Click:Connect(function() navigateTo(k) end) end
gearBtn.MouseButton1Click:Connect(function() navigateTo("settings") end)
notifBtn.MouseButton1Click:Connect(function()
  openModal("Notifications", function(body)
    local l = Instance.new("TextLabel", body); l.Size = UDim2.new(1, 0, 0, 30); l.BackgroundTransparency = 1; l.Text = "Live scan active · " .. #vehiclesCache .. " vehicles found."; l.Font = Enum.Font.Gotham; l.TextSize = 9; l.TextColor3 = B.muted; l.TextWrapped = true
  end)
end)

-- Modal
local modalBackdrop = Instance.new("Frame", screen); modalBackdrop.Size = UDim2.new(1, 0, 1, 0); modalBackdrop.BackgroundColor3 = B.black; modalBackdrop.BackgroundTransparency = 0.4; modalBackdrop.Visible = false; modalBackdrop.ZIndex = 30; modalBackdrop.BorderSizePixel = 0
local modalSheet = Instance.new("Frame", modalBackdrop); modalSheet.Size = UDim2.new(1, -20, 0, 0); modalSheet.Position = UDim2.new(0, 10, 1, -10); modalSheet.AnchorPoint = Vector2.new(0, 1); modalSheet.BackgroundColor3 = B.surface; modalSheet.BorderSizePixel = 0; modalSheet.AutomaticSize = Enum.AutomaticSize.Y; modalSheet.ClipsDescendants = true; modalSheet.ZIndex = 31; crn(modalSheet, 16); strk(modalSheet, theme.accent, 1.5, 0.4); grad(modalSheet, B.surface3, B.surface, 90); pad(modalSheet, 10, 10, 10)
local ml = Instance.new("UIListLayout", modalSheet); ml.Padding = UDim.new(0, 4)
local modalTitle = Instance.new("TextLabel", modalSheet); modalTitle.Size = UDim2.new(1, -24, 0, 16); modalTitle.BackgroundTransparency = 1; modalTitle.Text = ""; modalTitle.Font = Enum.Font.GothamBlack; modalTitle.TextSize = 12; modalTitle.TextColor3 = B.ink; modalTitle.TextXAlignment = Enum.TextXAlignment.Left; modalTitle.LayoutOrder = 1
local modalClose = Instance.new("TextButton", modalSheet); modalClose.Size = UDim2.fromOffset(20, 20); modalClose.Position = UDim2.new(1, -20, 0, 0); modalClose.BackgroundColor3 = B.surface2; modalClose.Text = "✕"; modalClose.Font = Enum.Font.GothamBold; modalClose.TextSize = 9; modalClose.TextColor3 = B.ink; modalClose.ZIndex = 32; crn(modalClose, 6); strk(modalClose, B.line, 1, 0.4)
local modalBody = Instance.new("Frame", modalSheet); modalBody.Size = UDim2.new(1, 0, 0, 0); modalBody.Position = UDim2.new(0, 0, 0, 20); modalBody.BackgroundTransparency = 1; modalBody.AutomaticSize = Enum.AutomaticSize.Y; modalBody.LayoutOrder = 2; modalBody.ZIndex = 32
local mbl = Instance.new("UIListLayout", modalBody); mbl.Padding = UDim.new(0, 2)

local function closeModal()
  local tw = TweenService:Create(modalSheet, TweenInfo.new(0.2, Enum.EasingStyle.Quart, Enum.EasingDirection.In), { Position = UDim2.new(0, 10, 1, 20) })
  tw.Completed:Connect(function() modalBackdrop.Visible = false end); tw:Play()
end
modalClose.MouseButton1Click:Connect(closeModal)
modalBackdrop.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then closeModal() end end)

local function openModal(title, builder)
  modalTitle.Text = title
  for _, c in ipairs(modalBody:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
  builder(modalBody)
  modalBackdrop.Visible = true
  modalSheet.Position = UDim2.new(0, 10, 1, 20)
  TweenService:Create(modalSheet, TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = UDim2.new(0, 10, 1, -10) }):Play()
end

function openVehicleDetail(v)
  openModal(v.name, function(body)
    local rows = { {"Tier", v.tier > 0 and ("T" .. v.tier) or "?"}, {"Price", v.price > 0 and money(v.price) or "—"}, {"Distance", fmtDist(v.distance)}, {"Status", v.status} }
    for i, r in ipairs(rows) do
      local row = Instance.new("Frame", body); row.Size = UDim2.new(1, 0, 0, 14); row.BackgroundTransparency = 1; row.LayoutOrder = i
      local a = Instance.new("TextLabel", row); a.Size = UDim2.new(0.5, 0, 1, 0); a.BackgroundTransparency = 1; a.Text = r[1]; a.Font = Enum.Font.Gotham; a.TextSize = 9; a.TextColor3 = B.muted; a.TextXAlignment = Enum.TextXAlignment.Left
      local b = Instance.new("TextLabel", row); b.Size = UDim2.new(0.5, 0, 1, 0); b.Position = UDim2.new(0.5, 0, 0, 0); b.BackgroundTransparency = 1; b.Text = tostring(r[2]); b.Font = Enum.Font.GothamBold; b.TextSize = 9; b.TextColor3 = B.ink; b.TextXAlignment = Enum.TextXAlignment.Right
    end
  end)
end

-- Tool + Open
local phoneOpen = false
local function setPhoneOpen(open)
  if phoneOpen == open then return end
  phoneOpen = open
  if open then
    refreshData()
    navigateTo(currentPage)
    screenGui.Enabled = true
    phone.Position = UDim2.new(1, 20 + phoneW, 0.5, 0)
    TweenService:Create(phone, TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = UDim2.new(1, -20, 0.5, 0) }):Play()
  else
    local tw = TweenService:Create(phone, TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.In), { Position = UDim2.new(1, 20 + phoneW, 0.5, 0) })
    tw.Completed:Connect(function() if not phoneOpen then screenGui.Enabled = false end end); tw:Play()
    if modalBackdrop.Visible then closeModal() end
  end
end

local function spawnTool(parent)
  if not parent then return end
  local old = parent:FindFirstChild("ZENX Phone"); if old then old:Destroy() end
  local t = Instance.new("Tool"); t.Name = "ZENX Phone"; t.RequiresHandle = false; t.CanBeDropped = false; t.ToolTip = "Vehicle Intelligence"
  t.Activated:Connect(function() setPhoneOpen(not phoneOpen) end)
  t.Parent = parent
end

local bp = LP:FindFirstChildOfClass("Backpack"); if bp then spawnTool(bp) end
LP.CharacterAdded:Connect(function() task.wait(0.5); local nb = LP:FindFirstChildOfClass("Backpack"); if nb then spawnTool(nb) end end)

UIS.InputBegan:Connect(function(i, gp)
  if gp then return end
  if i.KeyCode == Enum.KeyCode.P then setPhoneOpen(not phoneOpen) end
  if i.KeyCode == Enum.KeyCode.Escape and phoneOpen then setPhoneOpen(false) end
end)

-- Loops
task.spawn(function() while true do task.wait(30); pcall(function() clockLabel.Text = os.date("%H:%M") end) end end)
task.spawn(function()
  while true do
    task.wait(4)
    if phoneOpen then
      refreshData()
      if currentPage == "dashboard" then pcall(buildDashboard) end
      if currentPage == "vehicles" then pcall(function() refreshVehicleList("") end) end
    end
  end
end)

navigateTo("dashboard")
screenGui.Enabled = false
