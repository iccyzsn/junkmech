-- ZENX Phone — Vehicle Intelligence
-- file: zenx_phone.lua | game: [UPD] Junk Mechanics (PlaceId 70435795041539)
-- single-file local script. no RemoteEvents. no external deps.
-- Sources: zenx_vehicle_intelligence.html, car_esp_v11.luau, vehicle_catalog.html

-- ============================================================
-- SERVICES + CLEANUP
-- ============================================================
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")
local UIS               = game:GetService("UserInputService")
local HttpService       = game:GetService("HttpService")
local WS                = game:GetService("Workspace")

local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")

for _, g in ipairs(PG:GetChildren()) do
  if g.Name == "ZENXPhoneGui" then g:Destroy() end
end
for _, c in ipairs({LP:FindFirstChildOfClass("Backpack"), LP.Character}) do
  if c then
    local t = c:FindFirstChild("ZENX Phone")
    if t then t:Destroy() end
  end
end

-- Re-execution guard: fully tear down a previous instance so its scan loop,
-- RenderStepped loop and input connections don't stack (major FPS-kill).
local SHUTDOWN = false
local CONNS = {}
local function conn(signal, fn)
  local c = signal:Connect(fn)
  CONNS[#CONNS + 1] = c
  return c
end
if type(_G.ZENX_PHONE_UNLOAD) == "function" then
  pcall(_G.ZENX_PHONE_UNLOAD)
end

-- ============================================================
-- THEME
-- ============================================================
local THEMES = {
  Ocean   = { name="Ocean",   accent=Color3.fromRGB( 22,139,255), cyan=Color3.fromRGB( 57,217,255) },
  Ember   = { name="Ember",   accent=Color3.fromRGB(255,138, 69), cyan=Color3.fromRGB(255,180, 84) },
  Forest  = { name="Forest",  accent=Color3.fromRGB( 73,189,131), cyan=Color3.fromRGB(100,220,160) },
  Nebula  = { name="Nebula",  accent=Color3.fromRGB(155,131,255), cyan=Color3.fromRGB(200,180,255) },
  Emerald = { name="Emerald", accent=Color3.fromRGB( 33,201,154), cyan=Color3.fromRGB( 80,230,190) },
  Crimson = { name="Crimson", accent=Color3.fromRGB(255, 82,108), cyan=Color3.fromRGB(255,130,150) },
}
local B = {
  bg       = Color3.fromRGB(  6, 10, 20),
  surface  = Color3.fromRGB( 14, 20, 32),
  surface2 = Color3.fromRGB( 20, 28, 44),
  surface3 = Color3.fromRGB( 28, 40, 60),
  ink      = Color3.fromRGB(240, 248, 255),
  muted    = Color3.fromRGB(140, 165, 200),
  line     = Color3.fromRGB( 44, 68, 108),
  green    = Color3.fromRGB( 52, 211, 153),
  amber    = Color3.fromRGB(255, 180,  84),
  red      = Color3.fromRGB(255, 100, 125),
  white    = Color3.fromRGB(255, 255, 255),
  black    = Color3.fromRGB(  0,   0,   0),
}
local theme = THEMES.Ocean

-- ============================================================
-- CATALOG (74 vehicles)
-- ============================================================
local CATALOG = {
  ["volkswald-bite-classic"]={name="Volkswald Bite Classic",tier=1,price=8500},
  ["chevy"]={name="Chevlon Sparc",tier=1,price=9000},
  ["volkswagen-mk4"]={name="Volkswald Vetta MK4",tier=1,price=10500},
  ["expedition-2003"]={name="Falcon Experian",tier=1,price=12100},
  ["deep-warner"]={name="Deep Warner",tier=1,price=13500},
  ["civic"]={name="Hondo Civix",tier=1,price=14000},
  ["camry"]={name="Tonyoda Camrio",tier=1,price=16200},
  ["cobalt"]={name="Chevlon Cobble",tier=2,price=23400},
  ["audi"]={name="Avanti A4",tier=2,price=30500},
  ["bmw-320i"]={name="Bavari 320i",tier=2,price=37700},
  ["sabre-900"]={name="Sabre 900 Turbo",tier=2,price=42000},
  ["volkswagen-mk7"]={name="Volkswald Golfo GTI MK7",tier=2,price=45000},
  ["el-paso"]={name="Chevlon El Paso SS",tier=2,price=47000},
  ["civix-rk"]={name="Civix RK",tier=2,price=48500},
  ["cooper-s"]={name="Minton Club S",tier=2,price=48500},
  ["bmw-e36"]={name="Bavari 325 E36",tier=2,price=52700},
  ["mazda-miata-na"]={name="Mizdo Miato",tier=2,price=52700},
  ["rx8"]={name="Mizdo XR-8",tier=2,price=52700},
  ["hondo-integral"]={name="Hondo Integral",tier=2,price=55700},
  ["revolution"]={name="Revolution",tier=2,price=56500},
  ["subaru"]={name="Subari WRX",tier=3,price=60600},
  ["toyota-gr-corolla"]={name="Toyoda GR Corolo",tier=3,price=60600},
  ["ford"]={name="Falcon Foco RS",tier=3,price=75500},
  ["mustang"]={name="Falcon Stallion GT",tier=3,price=89000},
  ["falcon-f150"]={name="Falcon F-150 Thunderbolt",tier=3,price=98000},
  ["nissan"]={name="Nitson 350Z",tier=3,price=101800},
  ["toyota-supra-mk3"]={name="Tonyoda Supro",tier=3,price=101800},
  ["s2000"]={name="Hondo R2000",tier=3,price=104000},
  ["lexus-is350"]={name="Leksoh IZ 350",tier=3,price=105000},
  ["300-srt8"]={name="Crylon 300 S8",tier=3,price=113500},
  ["gro-juzge"]={name="GRO Juzge",tier=3,price=118000},
  ["camaro"]={name="Chevlon Camero SS",tier=3,price=125000},
  ["cadicol-bts-5"]={name="Cadicol BTS-5",tier=3,price=129000},
  ["dodge-charger"]={name="Bull Pursuit SRT 392",tier=3,price=135000},
  ["bavari-346-je"]={name="Bavari 346 Junk Edition",tier=3,price=150000},
  ["mercer-190i"]={name="Mercer 190i",tier=3,price=150000},
  ["bavaris-w2"]={name="Bavari W2",tier=3,price=175000},
  ["corbeta-s6"]={name="Chevlon Corbeta S6",tier=4,price=167500},
  ["phoenix-firehawk"]={name="Phoenix Firehawk",tier=4,price=167500},
  ["aston-2018"]={name="Anto Marto",tier=4,price=196000},
  ["cobra-apt"]={name="Falcon Stallion Cobra APT",tier=4,price=215000},
  ["bmw"]={name="Bavari W4",tier=4,price=250000},
  ["pursuit-1970"]={name="Bull Pursuit R/T '70",tier=4,price=250000},
  ["honda-nsx"]={name="Hondo NZX",tier=4,price=284500},
  ["dtx-777"]={name="DTX 777",tier=4,price=300000},
  ["hot-rod"]={name="Falcon Deuce Roadster",tier=4,price=302000},
  ["fury"]={name="Plymont Fury",tier=4,price=302000},
  ["avanti-rz-k8"]={name="Avanti RZ K8",tier=4,price=320000},
  ["mercer-m21"]={name="Mercer M21",tier=4,price=320000},
  ["mercedes-sl650"]={name="Mercer SL650",tier=4,price=320000},
  ["deep-stormclaw"]={name="Deep Stormclaw",tier=4,price=340700},
  ["nissan-gtr"]={name="Nitson GR-T",tier=4,price=394000},
  ["viper-2016"]={name="Vipz-16",tier=4,price=450000},
  ["camero-priest"]={name="Chevlon Camero Priest",tier=4,price=525000},
  ["mercedes"]={name="Mercer AMV TG-S",tier=5,price=619800},
  ["cobra-rt500"]={name="Falcon Stallion Cobra RT500",tier=5,price=705000},
  ["avanti-r8"]={name="Avanti R8",tier=5,price=728000},
  ["corbeta-sr1"]={name="Chevlon Corbeta SR1",tier=5,price=867500},
  ["bull-pursuit-hellhack"]={name="Bull Pursuit Hellhack",tier=5,price=920000},
  ["monarch-gxl"]={name="Mercer Monarch GXL",tier=5,price=930000},
  ["bullhorn-rt10"]={name="Bullhorn RT 10",tier=5,price=1000000},
  ["mclaren-570s"]={name="Loren 570Z",tier=5,price=1050000},
  ["ford-gt"]={name="Falcon TG",tier=5,price=1250000},
  ["deep-hellhack"]={name="Deep Hellhack",tier=5,price=1345000},
  ["leksoh-lpr"]={name="Leksoh LPR",tier=5,price=1380000},
  ["mclaren-765lt"]={name="Loren 765LZ",tier=5,price=1450000},
  ["cavaretti-512"]={name="Cavaretti Pelirogo 512",tier=5,price=1700000},
  ["ferdinand-119-cs"]={name="Ferdinand 119 CS",tier=5,price=2500000},
  ["ferdinand-119-rsr3"]={name="Ferdinand 119 RSR3",tier=5,price=2500000},
  ["mazda-787b"]={name="Mizdo 787B",tier=5,price=2500000},
  ["mosler-mt900"]={name="Mordell MT900",tier=5,price=2800000},
  ["pegaso-gallante"]={name="Pegaso Gallante SL",tier=5,price=3428000},
  ["pegaso-tornado-gro"]={name="Pegaso Tornado GRO",tier=5,price=3428000},
  ["mercer-tk-lt"]={name="Mercer TK-LT",tier=5,price=4500000},
}
local TIER_COLOR = {
  [0]=Color3.fromRGB(160,160,160), [1]=Color3.fromRGB(220,220,220),
  [2]=Color3.fromRGB(140,255,180), [3]=Color3.fromRGB(120,220,255),
  [4]=Color3.fromRGB(210,150,255), [5]=Color3.fromRGB(255,200, 80),
}

local WEIGHTS = {}
pcall(function()
  local JD = require(ReplicatedStorage.Shared.Data.Junk.Junkyards)
  for _, cfg in pairs(JD) do
    if type(cfg) == "table" and cfg.VehicleWeights then
      for vid, w in pairs(cfg.VehicleWeights) do WEIGHTS[vid] = w end
    end
  end
end)

-- ============================================================
-- VEHICLE SCAN
-- ============================================================
local function norm(s) return (tostring(s):lower():gsub("[%s%-_%.]", "")) end
local SlugIndex, NameToSlug, SLUG_LIST = {}, {}, {}
for slug, info in pairs(CATALOG) do
  SlugIndex[slug] = info
  local ns, nn = norm(slug), norm(info.name)
  NameToSlug[ns] = slug
  NameToSlug[nn] = slug
  -- Precomputed once: avoids re-normalizing 74 slugs per model on every scan.
  SLUG_LIST[#SLUG_LIST + 1] = { slug = slug, ns = ns, nn = nn }
end

-- Identification cache: models persist between scans, so identifying work
-- is only ever done once per model instead of on every scan cycle.
local IDENT_CACHE = {}

local function identifyVehicle(model)
  local cached = IDENT_CACHE[model]
  if cached ~= nil then return cached end
  local slug
  for _, key in ipairs({"CarId","Slug","Type","Id","VehicleId","Model","Car","Name","Vehicle"}) do
    local v = model:GetAttribute(key)
    if type(v) == "string" then
      slug = SlugIndex[v] and v or NameToSlug[norm(v)]
      if slug then break end
    end
  end
  if not slug then
    for _, d in ipairs(model:GetDescendants()) do
      if d:IsA("StringValue") or d:IsA("ObjectValue") then
        local val = d.Value
        if type(val) == "string" then
          slug = SlugIndex[val] and val or NameToSlug[norm(val)]
        elseif typeof(val) == "Instance" then
          slug = SlugIndex[val.Name] and val.Name or NameToSlug[norm(val.Name)]
        end
        if slug then break end
      end
    end
  end
  if not slug then
    local n = norm(model.Name)
    slug = NameToSlug[n]
    if not slug then
      local len = 0
      for _, e in ipairs(SLUG_LIST) do
        if #e.ns > len and n:find(e.ns, 1, true) then slug, len = e.slug, #e.ns end
        if #e.nn > len and n:find(e.nn, 1, true) then slug, len = e.slug, #e.nn end
      end
    end
  end
  IDENT_CACHE[model] = slug
  return slug
end

local function getVehicleModel(inst)
  if inst:IsA("VehicleSeat") then
    local p = inst.Parent
    while p and p ~= WS do
      if p:IsA("Model") then return p end
      p = p.Parent
    end
  end
  if inst:IsA("Model") then
    -- Fast path: name match (covers the vast majority, no deep scans).
    local n = norm(inst.Name)
    if NameToSlug[n] then return inst end
    for _, e in ipairs(SLUG_LIST) do
      if n:find(e.ns, 1, true) or n:find(e.nn, 1, true) then return inst end
    end
    -- Cheap structural check before any recursive descendant scans.
    if not inst:FindFirstChildWhichIsA("BasePart") then return nil end
    if inst:FindFirstChild("DriveSeat") then return inst end
    local pr = inst:FindFirstChildWhichIsA("ProximityPrompt", true)
    if pr then
      local at = tostring(pr.ActionText):lower()
      if at:find("drive") or at:find("enter") then return inst end
    end
    if inst:FindFirstChildWhichIsA("VehicleSeat", true) then return inst end
  end
  return nil
end

local function isPlayerCharacter(model)
  if model == LP.Character then return true end
  for _, p in ipairs(Players:GetPlayers()) do
    if p.Character == model then return true end
  end
  return false
end

local JUNK_KEYS = {"yard","junkyard","spawn","lot","dealer","stock","inventory","forsale","auction"}
local function isInJunkyard(model)
  local p, steps = model.Parent, 0
  while p and p ~= WS and steps < 6 do
    local pn = p.Name:lower()
    for _, kw in ipairs(JUNK_KEYS) do if pn:find(kw) then return true end end
    if p:GetAttribute("Junkyard")==true or p:GetAttribute("ForSale")==true or p:GetAttribute("Buyable")==true then return true end
    p = p.Parent; steps = steps + 1
  end
  for _, key in ipairs({"ForSale","Buyable","Junkyard","Stock"}) do
    if model:GetAttribute(key) == true then return true end
  end
  local price = model:GetAttribute("Price") or model:GetAttribute("ForSalePrice")
  if type(price) == "number" and price > 0 then return true end
  return false
end

local function getVehicleRoot(model)
  local root = model.PrimaryPart
  if root and root:IsA("BasePart") then return root end
  local driveSeat = model:FindFirstChild("DriveSeat")
  if driveSeat and driveSeat:IsA("BasePart") then return driveSeat end
  return model:FindFirstChildWhichIsA("BasePart", true)
end

local function buildVehicle(model, slug, playerPos)
  local info = slug and SlugIndex[slug] or { name="Unknown", tier=0, price=0 }
  local root = getVehicleRoot(model)
  local seat = model:FindFirstChildWhichIsA("VehicleSeat", true)
  local dist = 0
  if playerPos and root then dist = math.floor((root.Position - playerPos).Magnitude) end
  local occ = seat and seat.Occupant
  local jy = isInJunkyard(model)
  local status = "PARKED"
  local velocity = 0
  if root then velocity = root.AssemblyLinearVelocity.Magnitude end
  if occ then status = "OCCUPIED"
  elseif velocity > 2 then status = "MOVING"
  elseif jy then status = "AVAILABLE" end
  return {
    model = model, slug = slug,
    name = info.name, tier = info.tier, price = info.price,
    color = TIER_COLOR[info.tier] or TIER_COLOR[0],
    root = root, seat = seat,
    distance = dist, status = status,
    junkyard = jy,
    weight = slug and WEIGHTS[slug] or nil,
    velocity = velocity,
  }
end

local function scanVehicles()
  local playerPos = nil
  local char = LP.Character
  if char then
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if hrp then playerPos = hrp.Position end
  end
  local out, seen = {}, {}
  for _, inst in ipairs(WS:GetDescendants()) do
    if inst:IsA("Model") and not seen[inst] and not isPlayerCharacter(inst) then
      local model = getVehicleModel(inst)
      if model and not seen[model] then
        seen[model] = true
        -- Skip all nested sub-models of a detected vehicle: they were being
        -- re-evaluated as candidate vehicles on every scan (wasted deep scans).
        for _, d in ipairs(model:GetDescendants()) do
          if d:IsA("Model") then seen[d] = true end
        end
        local slug = identifyVehicle(model)
        local v = buildVehicle(model, slug, playerPos)
        if v.root then out[#out+1] = v end
      end
    end
  end
  table.sort(out, function(a, b) return a.distance < b.distance end)
  return out
end

-- ============================================================
-- PLAYER DATA
-- ============================================================
local function getCash()
  local ls = LP:FindFirstChild("leaderstats")
  if ls then
    for _, name in ipairs({"Cash","Money","Coins","Balance"}) do
      local v = ls:FindFirstChild(name)
      if v and typeof(v.Value) == "number" then return v.Value end
    end
  end
  for _, name in ipairs({"Cash","Money","Coins","Balance"}) do
    local v = LP:GetAttribute(name)
    if type(v) == "number" then return v end
  end
  return nil
end

local function getGarageFolder()
  for _, name in ipairs({"Garage","Cars","OwnedVehicles","OwnedCars","Inventory","Vehicles"}) do
    local v = LP:FindFirstChild(name)
    if v then return v end
  end
  return nil
end

local function scanGarage()
  local folder = getGarageFolder()
  if not folder then return {} end
  local out = {}
  for _, item in ipairs(folder:GetChildren()) do
    local slug, info
    if item:IsA("Model") then
      slug = identifyVehicle(item)
      info = slug and SlugIndex[slug] or { name=item.Name, tier=0, price=0 }
    else
      info = { name=item.Name, tier=tonumber(item:GetAttribute("Tier")) or 0, price=0 }
    end
    local value = item:GetAttribute("Value") or item:GetAttribute("SellPrice") or item:GetAttribute("Price") or info.price or 0
    out[#out+1] = {
      name = info.name, tier = info.tier, value = value,
      condition = item:GetAttribute("Condition") or "—",
      bay = item:GetAttribute("Bay") or item:GetAttribute("Slot") or "—",
      slots = item:GetAttribute("Slots") or 0,
      missing = item:GetAttribute("MissingParts") or 0,
      worn = item:GetAttribute("WornParts") or 0,
    }
  end
  return out
end

-- ============================================================
-- CONFIG (persistence)
-- ============================================================
local DEFAULTS = {
  theme="Ocean",
  notifications=true,
  espEnabled=true, highlight=true, billboard=true,
  buyableOnly=false, junkyardOnly=true,
  maxDistance=500, maxLabels=20, interval=1.0,
  labelPosition="Above",
  tierVisibility={true,true,true,true,true},
  fields={name=true,tier=true,price=true,weight=true,distance=true,reason=false,sell=true,profit=true},
}
local config = {}
for k, v in pairs(DEFAULTS) do
  if type(v) == "table" then
    local c = {}
    for kk, vv in pairs(v) do c[kk] = vv end
    config[k] = c
  else
    config[k] = v
  end
end
theme = THEMES[config.theme] or THEMES.Ocean

local TOGGLE_KEY = Enum.KeyCode.RightShift
local dashboardRefs = { pulse = nil }
local ESP = { active = {}, acc = 0, count = 0 }

local CONFIG_FILE = "zenx_phone.json"
local HAS_FS = (writefile ~= nil) and (readfile ~= nil)

local function loadConfig()
  if not HAS_FS then return end
  local ok, raw = pcall(function() return readfile(CONFIG_FILE) end)
  if not ok or not raw then return end
  local ok2, data = pcall(function() return HttpService:JSONDecode(raw) end)
  if not ok2 or type(data) ~= "table" then return end
  for k, v in pairs(DEFAULTS) do
    local nv = data[k]
    if nv ~= nil then
      if type(v) == "table" and type(nv) == "table" then
        for kk in pairs(v) do
          if nv[kk] ~= nil then config[k][kk] = nv[kk] end
        end
      elseif type(nv) == type(v) then
        config[k] = nv
      end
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

-- ============================================================
-- PRIMITIVES
-- ============================================================
local function mk(class, props)
  local inst = Instance.new(class)
  local parent = props and props.Parent
  if props then for k, v in pairs(props) do if k ~= "Parent" then inst[k] = v end end end
  if parent then inst.Parent = parent end
  return inst
end
local function fr(props) return mk("Frame", props) end
local function lb(props) return mk("TextLabel", props) end
local function bt(props) return mk("TextButton", props) end
local function tx(props) return mk("TextBox", props) end

local function crn(p, r)
  local c = Instance.new("UICorner", p)
  c.CornerRadius = UDim.new(0, r or 8)
  return c
end
local function strk(p, col, thick, trans)
  local s = Instance.new("UIStroke", p)
  s.Color = col or B.white; s.Thickness = thick or 1; s.Transparency = trans or 0
  return s
end
local function grad(p, c1, c2, rot)
  local g = Instance.new("UIGradient", p)
  g.Color = ColorSequence.new(c1, c2 or c1)
  g.Rotation = rot or 90
  return g
end
local function pad(p, all, h, v)
  local pp = Instance.new("UIPadding", p)
  pp.PaddingTop = UDim.new(0, v or all); pp.PaddingBottom = UDim.new(0, v or all)
  pp.PaddingLeft = UDim.new(0, h or all); pp.PaddingRight = UDim.new(0, h or all)
  return pp
end
local function lst(p, gap, dir)
  local l = Instance.new("UIListLayout", p)
  l.FillDirection = dir or Enum.FillDirection.Vertical
  l.Padding = UDim.new(0, gap or 6)
  l.SortOrder = Enum.SortOrder.LayoutOrder
  return l
end

local function money(n)
  n = math.floor(tonumber(n) or 0)
  local s = tostring(n)
  local out, c = "", 0
  for i = #s, 1, -1 do
    out = s:sub(i,i) .. out; c = c + 1
    if c % 3 == 0 and i > 1 then out = "," .. out end
  end
  return "$" .. out
end
local function fmtDist(d)
  d = tonumber(d) or 0
  if d >= 1000 then return string.format("%.1fkm", d/1000) end
  return math.floor(d) .. "m"
end
local function fmtWeight(w)
  if not w then return "—" end
  return string.format("%.2f", w)
end

-- ============================================================
-- SMOOTH SCROLL
-- ============================================================
local ScrollRegistry = {}
local SCROLL_LERP     = 16
local SCROLL_DEADZONE = 3
local SCROLL_RUBBER   = 0.28
local SCROLL_WHEEL    = 48
local SCROLL_INERTIA  = 0.14
local activeScroll    = nil

local function makeScrollPage(parent, key)
  local viewport = fr({
    Parent = parent, Name = "VP_" .. key,
    Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1, BorderSizePixel = 0,
    ClipsDescendants = true,
  })
  local canvas = fr({
    Parent = viewport, Name = "Canvas",
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1, BorderSizePixel = 0,
  })
  lst(canvas, 8)
  pad(canvas, 0, 0, 2)
  local st = {
    viewport = viewport, canvas = canvas,
    target = 0, current = 0, dragVel = 0, isDragging = false,
    lastY = 0, lastT = 0, mouseOver = false,
  }
  ScrollRegistry[key] = st

  viewport.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch
    or input.UserInputType == Enum.UserInputType.MouseButton1 then
      st.isDragging = true
      st.dragVel = 0
      st.lastY = input.Position.Y
      st.lastT = tick()
      activeScroll = st
    end
  end)
  viewport.MouseEnter:Connect(function() st.mouseOver = true end)
  viewport.MouseLeave:Connect(function() st.mouseOver = false end)
  return viewport, canvas
end

conn(UIS.InputChanged, function(input)
  if not activeScroll then return end
  local ok = input.UserInputType == Enum.UserInputType.Touch
           or input.UserInputType == Enum.UserInputType.MouseMovement
  if not ok then return end
  local now = tick()
  local dy = input.Position.Y - activeScroll.lastY
  local dt = now - activeScroll.lastT
  if dt <= 0 then return end
  if math.abs(dy) >= SCROLL_DEADZONE then
    activeScroll.target = activeScroll.target + dy
    activeScroll.dragVel = dy / dt
    activeScroll.lastY = input.Position.Y
    activeScroll.lastT = now
  end
end)

conn(UIS.InputEnded, function(input)
  if not activeScroll then return end
  if input.UserInputType == Enum.UserInputType.Touch
  or input.UserInputType == Enum.UserInputType.MouseButton1 then
    activeScroll.target = activeScroll.target + activeScroll.dragVel * SCROLL_INERTIA
    activeScroll.dragVel = 0
    activeScroll.isDragging = false
    activeScroll = nil
  end
end)

conn(UIS.InputChanged, function(input)
  if input.UserInputType ~= Enum.UserInputType.MouseWheel then return end
  for _, st in pairs(ScrollRegistry) do
    if st.mouseOver and st.viewport.Visible and st.viewport.AbsoluteSize.Y > 0 then
      st.target = st.target - input.Position.Z * SCROLL_WHEEL
      break
    end
  end
end)

conn(RunService.RenderStepped, function(dt)
  for _, st in pairs(ScrollRegistry) do
    -- Guard instead of `continue`: some executor Lua parsers don't accept it.
    if st.canvas and st.canvas.Parent and st.viewport.AbsoluteSize.Y >= 1 then
      local contentH = st.canvas.AbsoluteSize.Y
      local viewH = st.viewport.AbsoluteSize.Y
      local minY = -math.max(0, contentH - viewH)
      local maxY = 0
      local desired
      if st.isDragging then
        if st.target > maxY then
          desired = maxY + (st.target - maxY) * SCROLL_RUBBER
        elseif st.target < minY then
          desired = minY + (st.target - minY) * SCROLL_RUBBER
        else
          desired = st.target
        end
      else
        st.target = math.clamp(st.target, minY, maxY)
        desired = st.target
      end
      local diff = desired - st.current
      if math.abs(diff) > 0.5 then
        st.current = st.current + diff * math.min(1, dt * SCROLL_LERP)
      else
        st.current = desired
      end
      st.canvas.Position = UDim2.new(0, 0, 0, st.current)
    end
  end
end)

local function resetScroll(key)
  local st = ScrollRegistry[key]
  if st then st.target = 0; st.current = 0 end
end

-- ============================================================
-- UI COMPONENTS
-- ============================================================
local function tapButton(props, onClick)
  local parent = props.Parent
  props.Parent = nil
  props.AutoButtonColor = false
  props.BorderSizePixel = 0
  local b = bt(props)
  b.Parent = parent
  local downPos, downTime
  b.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch
    or input.UserInputType == Enum.UserInputType.MouseButton1 then
      downPos = input.Position
      downTime = tick()
    end
  end)
  b.InputEnded:Connect(function(input)
    if downPos and (input.UserInputType == Enum.UserInputType.Touch
    or input.UserInputType == Enum.UserInputType.MouseButton1) then
      local dx = input.Position.X - downPos.X
      local dy = input.Position.Y - downPos.Y
      if math.sqrt(dx*dx+dy*dy) < 6 and (tick() - downTime) < 0.6 then
        pcall(onClick, b)
      end
      downPos = nil
    end
  end)
  return b
end

local function glassCard(parent, height, order)
  local c = fr({
    Parent = parent, Size = UDim2.new(1, 0, 0, height or 60),
    BackgroundColor3 = B.surface2, BackgroundTransparency = 0.1,
    BorderSizePixel = 0, LayoutOrder = order or 1,
  })
  crn(c, 14); strk(c, B.line, 1, 0.4)
  grad(c, B.surface3, B.surface, 90)
  return c
end

local function pill(parent, text, fg, bg, bgTrans, order)
  local p = fr({
    Parent = parent, Size = UDim2.fromOffset(0, 16),
    BackgroundColor3 = bg or B.surface3, BackgroundTransparency = bgTrans or 0.9,
    BorderSizePixel = 0, AutomaticSize = Enum.AutomaticSize.X,
    LayoutOrder = order or 1,
  })
  crn(p, 5); strk(p, fg, 1, 0.7)
  lb({ Parent = p, Size = UDim2.new(0, 0, 1, 0), BackgroundTransparency = 1,
    Text = text:upper(), Font = Enum.Font.GothamBold, TextSize = 8,
    TextColor3 = fg, AutomaticSize = Enum.AutomaticSize.X,
    TextXAlignment = Enum.TextXAlignment.Center })
  pad(p, 0, 6, 0)
  return p
end

local function sectionHead(parent, text, small, order)
  local row = fr({
    Parent = parent, Size = UDim2.new(1, 0, 0, 16),
    BackgroundTransparency = 1, LayoutOrder = order or 1,
  })
  lb({ Parent = row, Size = UDim2.new(1, -70, 1, 0), BackgroundTransparency = 1,
    Text = text:upper(), Font = Enum.Font.GothamBold, TextSize = 10,
    TextColor3 = B.muted, TextXAlignment = Enum.TextXAlignment.Left })
  if small then
    lb({ Parent = row, Size = UDim2.fromOffset(70, 16), Position = UDim2.new(1, -70, 0, 0),
      BackgroundTransparency = 1, Text = small:upper(), Font = Enum.Font.GothamBold,
      TextSize = 8, TextColor3 = B.muted, TextXAlignment = Enum.TextXAlignment.Right })
  end
  return row
end

local function statCard(parent, label, value, sub, accentColor, order)
  local c = fr({
    Parent = parent, Size = UDim2.new(0.5, -4, 0, 68),
    BackgroundColor3 = B.surface2, BackgroundTransparency = 0.1,
    BorderSizePixel = 0, LayoutOrder = order or 1,
  })
  crn(c, 12); strk(c, B.line, 1, 0.4)
  grad(c, B.surface3, B.surface, 90)
  pad(c, 0, 10, 8)
  lb({ Parent = c, Size = UDim2.new(1, -16, 0, 11), BackgroundTransparency = 1,
    Text = label:upper(), Font = Enum.Font.GothamBold, TextSize = 8,
    TextColor3 = B.muted, TextXAlignment = Enum.TextXAlignment.Left })
  lb({ Parent = c, Size = UDim2.new(1, 0, 0, 20), Position = UDim2.new(0, 0, 0, 14),
    BackgroundTransparency = 1, Text = value, Font = Enum.Font.GothamBlack,
    TextSize = 18, TextColor3 = accentColor or B.ink,
    TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
  lb({ Parent = c, Size = UDim2.new(1, 0, 0, 11), Position = UDim2.new(0, 0, 0, 36),
    BackgroundTransparency = 1, Text = sub or "", Font = Enum.Font.Gotham,
    TextSize = 8, TextColor3 = B.muted, TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd })
  local dot = fr({ Parent = c, Size = UDim2.fromOffset(6, 6),
    Position = UDim2.new(1, -14, 0, 10),
    BackgroundColor3 = accentColor or theme.accent, BorderSizePixel = 0 })
  crn(dot, 999); strk(dot, accentColor or theme.accent, 2, 0.4)
  return c
end

local function toggleRow(parent, key, title, desc, order)
  local row = fr({
    Parent = parent, Size = UDim2.new(1, 0, 0, desc and 34 or 24),
    BackgroundTransparency = 1, LayoutOrder = order or 1,
  })
  lb({ Parent = row, Size = UDim2.new(1, -44, 0, 14), BackgroundTransparency = 1,
    Text = title, Font = Enum.Font.GothamMedium, TextSize = 11,
    TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Left })
  if desc then
    lb({ Parent = row, Size = UDim2.new(1, -44, 0, 10), Position = UDim2.new(0, 0, 0, 15),
      BackgroundTransparency = 1, Text = desc, Font = Enum.Font.Gotham,
      TextSize = 8, TextColor3 = B.muted, TextXAlignment = Enum.TextXAlignment.Left })
  end
  local dot
  local track = tapButton({
    Parent = row, Size = UDim2.fromOffset(32, 18),
    Position = UDim2.new(1, -32, 0, 2),
    BackgroundColor3 = config[key] and theme.accent or Color3.fromRGB(52, 65, 82),
    Text = "",
  }, function()
    config[key] = not config[key]
    track.BackgroundColor3 = config[key] and theme.accent or Color3.fromRGB(52, 65, 82)
    if dot then dot.Position = config[key] and UDim2.new(1, -14, 0.5, -7) or UDim2.new(0, 2, 0.5, -7) end
  end)
  crn(track, 999)
  dot = fr({
    Parent = track, Size = UDim2.fromOffset(14, 14),
    Position = config[key] and UDim2.new(1, -14, 0.5, -7) or UDim2.new(0, 2, 0.5, -7),
    BackgroundColor3 = B.white, BorderSizePixel = 0,
  })
  crn(dot, 999)
  return row
end

local function sliderRow(parent, key, title, min, max, step, suffix, order)
  suffix = suffix or ""
  local row = fr({
    Parent = parent, Size = UDim2.new(1, 0, 0, 30),
    BackgroundTransparency = 1, LayoutOrder = order or 1,
  })
  lb({ Parent = row, Size = UDim2.new(1, -50, 0, 14), BackgroundTransparency = 1,
    Text = title, Font = Enum.Font.GothamMedium, TextSize = 11,
    TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Left })
  local valText = tostring(config[key]) .. suffix
  local val = lb({ Parent = row, Size = UDim2.fromOffset(50, 14), Position = UDim2.new(1, -50, 0, 0),
    BackgroundTransparency = 1, Text = valText, Font = Enum.Font.GothamBold,
    TextSize = 10, TextColor3 = theme.cyan, TextXAlignment = Enum.TextXAlignment.Right })
  local track = fr({
    Parent = row, Size = UDim2.new(1, 0, 0, 4),
    Position = UDim2.new(0, 0, 0, 22),
    BackgroundColor3 = Color3.fromRGB(52, 65, 82), BorderSizePixel = 0,
  })
  crn(track, 999)
  local pct = (config[key] - min) / math.max(0.001, max - min)
  local fill = fr({ Parent = track, Size = UDim2.new(pct, 0, 1, 0),
    BackgroundColor3 = theme.accent, BorderSizePixel = 0 })
  crn(fill, 999)
  local thumb = fr({ Parent = track, Size = UDim2.fromOffset(10, 10),
    Position = UDim2.new(pct, -5, 0.5, -5),
    BackgroundColor3 = B.white, BorderSizePixel = 0 })
  crn(thumb, 999)
  local dragging = false
  local function updateFromX(absX)
    local w = track.AbsoluteSize.X
    local p = math.clamp((absX - track.AbsolutePosition.X) / math.max(1, w), 0, 1)
    local raw = min + p * (max - min)
    local v2 = math.clamp(min + math.floor((raw - min) / step + 0.5) * step, min, max)
    config[key] = v2
    fill.Size = UDim2.new(p, 0, 1, 0)
    thumb.Position = UDim2.new(p, -5, 0.5, -5)
    val.Text = (step < 1 and string.format("%.1f", v2) or tostring(v2)) .. suffix
  end
  track.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1
    or i.UserInputType == Enum.UserInputType.Touch then
      dragging = true; updateFromX(i.Position.X)
    end
  end)
  -- These hang off UIS (not the row), so they outlive the destroyed row and
  -- stack up on every page rebuild. Disconnect on destroy.
  local c1 = UIS.InputChanged:Connect(function(i)
    if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement
    or i.UserInputType == Enum.UserInputType.Touch) then
      updateFromX(i.Position.X)
    end
  end)
  local c2 = UIS.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1
    or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
  end)
  row.Destroying:Connect(function()
    c1:Disconnect(); c2:Disconnect()
  end)
  return row
end

local function dropdownRow(parent, key, title, options, order)
  local row = fr({
    Parent = parent, Size = UDim2.new(1, 0, 0, 24),
    BackgroundTransparency = 1, LayoutOrder = order or 1,
  })
  lb({ Parent = row, Size = UDim2.new(0.5, 0, 1, 0), BackgroundTransparency = 1,
    Text = title, Font = Enum.Font.GothamMedium, TextSize = 11,
    TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Left })
  local b = tapButton({
    Parent = row, Size = UDim2.new(0.5, 0, 0, 22),
    Position = UDim2.new(0.5, 0, 0.5, -11),
    BackgroundColor3 = Color3.fromRGB(14, 20, 32),
    Text = tostring(config[key]),
    Font = Enum.Font.GothamMedium, TextSize = 9, TextColor3 = B.ink,
  }, function()
    local idx = 1
    for i, o in ipairs(options) do if tostring(config[key]) == tostring(o) then idx = i; break end end
    idx = idx % #options + 1
    config[key] = options[idx]
    b.Text = tostring(options[idx])
  end)
  crn(b, 6); strk(b, B.line, 1, 0.5)
  return row
end

-- ============================================================
-- PHONE SHELL
-- ============================================================
local cam = WS.CurrentCamera
local vp = (cam and cam.ViewportSize) or Vector2.new(1280, 720)
if vp.X < 200 or vp.Y < 400 then vp = Vector2.new(1280, 720) end

local ASPECT = 19.5 / 9
local phoneW = math.floor(math.min(380, vp.X * 0.28))
local phoneH = math.floor(phoneW * ASPECT)
if phoneH > vp.Y - 50 then
  phoneH = vp.Y - 50
  phoneW = math.floor(phoneH / ASPECT)
end

local screenGui = mk("ScreenGui", {
  Name = "ZENXPhoneGui",
  ResetOnSpawn = false,
  IgnoreGuiInset = true,
  ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
  DisplayOrder = 500,
  Enabled = false,
  Parent = PG,
})

-- Drop shadow (two-layer)
local shadowOuter = fr({
  Parent = screenGui, Name = "ShadowOuter",
  Size = UDim2.fromOffset(phoneW + 30, phoneH + 30),
  AnchorPoint = Vector2.new(1, 0.5),
  Position = UDim2.new(1, -5, 0.5, 12),
  BackgroundColor3 = B.black, BackgroundTransparency = 0.88,
  BorderSizePixel = 0, ZIndex = 1,
})
crn(shadowOuter, 46)
local shadowInner = fr({
  Parent = screenGui, Name = "ShadowInner",
  Size = UDim2.fromOffset(phoneW + 14, phoneH + 14),
  AnchorPoint = Vector2.new(1, 0.5),
  Position = UDim2.new(1, -13, 0.5, 6),
  BackgroundColor3 = B.black, BackgroundTransparency = 0.78,
  BorderSizePixel = 0, ZIndex = 2,
})
crn(shadowInner, 40)

-- Phone bezel
local phone = fr({
  Parent = screenGui, Name = "Phone",
  Size = UDim2.fromOffset(phoneW, phoneH),
  AnchorPoint = Vector2.new(1, 0.5),
  Position = UDim2.new(1, 20 + phoneW, 0.5, 0),
  BackgroundColor3 = Color3.fromRGB(18, 18, 22),
  BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 3,
})
crn(phone, 36)
strk(phone, Color3.fromRGB(60, 60, 70), 1, 0.4)
grad(phone, Color3.fromRGB(30, 30, 38), Color3.fromRGB(8, 8, 12), 90)

-- Inner screen
local screen = fr({
  Parent = phone, Name = "Screen",
  Size = UDim2.new(1, -16, 1, -16),
  Position = UDim2.new(0, 8, 0, 8),
  BackgroundColor3 = B.bg,
  BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 4,
})
crn(screen, 28)
grad(screen, Color3.fromRGB(12, 18, 30), Color3.fromRGB(4, 8, 14), 90)

-- Ambient glow
local ambient = fr({
  Parent = screen, Size = UDim2.fromOffset(380, 380),
  Position = UDim2.new(0.5, -190, 0, -180),
  BackgroundColor3 = theme.accent, BackgroundTransparency = 0.96,
  BorderSizePixel = 0, ZIndex = 5,
})
crn(ambient, 999)

-- Notch (dynamic island)
local notch = fr({
  Parent = screen, Name = "Notch",
  Size = UDim2.fromOffset(96, 22),
  Position = UDim2.new(0.5, -48, 0, 8),
  BackgroundColor3 = Color3.fromRGB(0, 0, 0),
  BorderSizePixel = 0, ZIndex = 10,
})
crn(notch, 11)
local camDot = fr({
  Parent = notch, Size = UDim2.fromOffset(6, 6),
  Position = UDim2.new(1, -16, 0.5, -3),
  BackgroundColor3 = Color3.fromRGB(20, 25, 40), BorderSizePixel = 0,
  ZIndex = 11,
})
crn(camDot, 999)
strk(camDot, Color3.fromRGB(40, 45, 60), 1)

-- Status bar
local statusBar = fr({
  Parent = screen, Name = "Status",
  Size = UDim2.new(1, 0, 0, 30), Position = UDim2.new(0, 0, 0, 6),
  BackgroundTransparency = 1, ZIndex = 6,
})
pad(statusBar, 0, 18, 8)
local clockLabel = lb({
  Parent = statusBar, Size = UDim2.new(0.5, 0, 0, 12),
  Position = UDim2.new(0, 0, 0.5, -6),
  BackgroundTransparency = 1, Text = os.date("%H:%M"),
  Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = B.ink,
  TextXAlignment = Enum.TextXAlignment.Left,
})
lb({
  Parent = statusBar, Size = UDim2.new(0.5, 0, 0, 12),
  Position = UDim2.new(0.5, 0, 0.5, -6),
  BackgroundTransparency = 1, Text = "5G  ▮▮▮",
  Font = Enum.Font.GothamBold, TextSize = 9, TextColor3 = B.ink,
  TextXAlignment = Enum.TextXAlignment.Right,
})

-- Top bar
local topBar = fr({
  Parent = screen, Name = "TopBar",
  Size = UDim2.new(1, 0, 0, 52), Position = UDim2.new(0, 0, 0, 36),
  BackgroundTransparency = 1, ZIndex = 6,
})
pad(topBar, 0, 14, 8)
local brandMark = fr({
  Parent = topBar, Size = UDim2.fromOffset(34, 34),
  BackgroundColor3 = theme.accent, BorderSizePixel = 0,
})
crn(brandMark, 11)
grad(brandMark, theme.accent, theme.cyan, 135)
strk(brandMark, theme.cyan, 1, 0.6)
lb({ Parent = brandMark, Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
  Text = "Z", Font = Enum.Font.GothamBlack, TextSize = 16, TextColor3 = B.white })
lb({ Parent = topBar, Size = UDim2.new(0, 120, 0, 14), Position = UDim2.new(0, 44, 0, 2),
  BackgroundTransparency = 1, Text = "ZENX", Font = Enum.Font.GothamBlack,
  TextSize = 14, TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Left })
lb({ Parent = topBar, Size = UDim2.new(0, 120, 0, 10), Position = UDim2.new(0, 44, 0, 17),
  BackgroundTransparency = 1, Text = "VEHICLE INTELLIGENCE",
  Font = Enum.Font.GothamBold, TextSize = 7, TextColor3 = B.muted,
  TextXAlignment = Enum.TextXAlignment.Left })

-- Forward declarations (page builders + notifications) must come before
-- the top-bar buttons that reference them. `navigateTo` MUST be forward-declared
-- here too: the gear/nav buttons below are created before its definition, and
-- without the upvalue they resolved a nil GLOBAL and errored on click.
local buildDashboard, buildVehicles, buildDeals, buildGarage, buildESP, buildSettings
local openNotifications
local navigateTo

local gearBtn = tapButton({
  Parent = topBar, Size = UDim2.fromOffset(28, 28),
  Position = UDim2.new(1, -28, 0, 3),
  BackgroundColor3 = B.surface2, Text = "⚙",
  Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = B.ink,
}, function() navigateTo("settings") end)
crn(gearBtn, 8); strk(gearBtn, B.line, 1, 0.4)

local notifBtn = tapButton({
  Parent = topBar, Size = UDim2.fromOffset(28, 28),
  Position = UDim2.new(1, -60, 0, 3),
  BackgroundColor3 = B.surface2, Text = "◉",
  Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = theme.cyan,
}, function() openNotifications() end)
crn(notifBtn, 8); strk(notifBtn, B.line, 1, 0.4)
local notifDot = fr({
  Parent = notifBtn, Size = UDim2.fromOffset(5, 5),
  Position = UDim2.new(1, -7, 0, 3),
  BackgroundColor3 = theme.cyan, BorderSizePixel = 0,
})
crn(notifDot, 999)

-- Content host
local contentHost = fr({
  Parent = screen, Name = "Content",
  Size = UDim2.new(1, -16, 1, -156),
  Position = UDim2.new(0, 8, 0, 92),
  BackgroundTransparency = 1, ZIndex = 5, ClipsDescendants = true,
})

-- Bottom nav
local navBar = fr({
  Parent = screen, Name = "Nav",
  Size = UDim2.new(1, -16, 0, 52),
  Position = UDim2.new(0, 8, 1, -62),
  BackgroundColor3 = Color3.fromRGB(10, 16, 28),
  BackgroundTransparency = 0.05, BorderSizePixel = 0, ZIndex = 8,
})
crn(navBar, 16); strk(navBar, B.line, 1, 0.3)
local navGrid = Instance.new("UIGridLayout", navBar)
navGrid.CellSize = UDim2.new(0.25, -3, 1, -6)
navGrid.CellPadding = UDim2.new(0, 4, 0, 0)
navGrid.SortOrder = Enum.SortOrder.LayoutOrder
local navPad = Instance.new("UIPadding", navBar)
navPad.PaddingTop = UDim.new(0, 3); navPad.PaddingBottom = UDim.new(0, 3)
navPad.PaddingLeft = UDim.new(0, 3); navPad.PaddingRight = UDim.new(0, 3)

local NAV = {
  { key="dashboard", label="Home",     icon="⌂" },
  { key="vehicles",  label="Vehicles", icon="◎" },
  { key="deals",     label="Deals",    icon="◆" },
  { key="garage",    label="Garage",   icon="⌗" },
}
local navBtns = {}
for i, item in ipairs(NAV) do
  local b = tapButton({
    Parent = navBar, Size = UDim2.new(1, 0, 1, 0),
    BackgroundColor3 = theme.accent, BackgroundTransparency = 1,
    Text = "", LayoutOrder = i,
  }, function() navigateTo(item.key) end)
  crn(b, 12)
  lb({ Parent = b, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 0.5, -16),
    BackgroundTransparency = 1, Text = item.icon, Font = Enum.Font.GothamBold,
    TextSize = 16, TextColor3 = B.muted, Name = "Icon" })
  lb({ Parent = b, Size = UDim2.new(1, 0, 0, 10), Position = UDim2.new(0, 0, 0.5, 2),
    BackgroundTransparency = 1, Text = item.label, Font = Enum.Font.GothamBold,
    TextSize = 8, TextColor3 = B.muted, Name = "Label" })
  navBtns[item.key] = b
end

-- Home indicator
local homeInd = fr({
  Parent = screen, Size = UDim2.fromOffset(100, 4),
  Position = UDim2.new(0.5, -50, 1, -10),
  BackgroundColor3 = B.white, BackgroundTransparency = 0.7,
  BorderSizePixel = 0, ZIndex = 9,
})
crn(homeInd, 999)

-- Toast stack
local toastStack = fr({
  Parent = screen, Size = UDim2.new(1, -20, 0, 140),
  Position = UDim2.new(0, 10, 0, 92),
  BackgroundTransparency = 1, ZIndex = 20, ClipsDescendants = true,
})
lst(toastStack, 6)

-- Modal
local modalBackdrop = fr({
  Parent = screen, Size = UDim2.new(1, 0, 1, 0),
  BackgroundColor3 = B.black, BackgroundTransparency = 0.4,
  Visible = false, ZIndex = 30, BorderSizePixel = 0,
})
-- Backdrop dismiss button sits BELOW the sheet — clicks on the sheet don't reach it.
local modalBackdropBtn = tapButton({
  Parent = modalBackdrop, Size = UDim2.new(1, 0, 1, 0),
  BackgroundColor3 = B.black, BackgroundTransparency = 1,
  Text = "", ZIndex = 30,
}, function() closeModal() end)
local modalSheet = fr({
  Parent = modalBackdrop, Size = UDim2.new(1, -20, 0, 0),
  Position = UDim2.new(0, 10, 1, -10), AnchorPoint = Vector2.new(0, 1),
  BackgroundColor3 = B.surface, BorderSizePixel = 0,
  AutomaticSize = Enum.AutomaticSize.Y, ClipsDescendants = true, ZIndex = 31,
})
crn(modalSheet, 20); strk(modalSheet, theme.accent, 1.5, 0.4)
grad(modalSheet, B.surface3, B.surface, 90)
pad(modalSheet, 12, 14, 12)
lst(modalSheet, 4)
local modalTitle = lb({
  Parent = modalSheet, Size = UDim2.new(1, -32, 0, 20), BackgroundTransparency = 1,
  Text = "", Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = B.ink,
  TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1,
})
local modalClose = tapButton({
  Parent = modalSheet, Size = UDim2.fromOffset(26, 26),
  Position = UDim2.new(1, -26, 0, 0),
  BackgroundColor3 = B.surface2, Text = "✕",
  Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = B.ink, ZIndex = 32,
}, function() closeModal() end)
crn(modalClose, 8); strk(modalClose, B.line, 1, 0.4)
local modalBody = fr({
  Parent = modalSheet, Size = UDim2.new(1, 0, 0, 0),
  Position = UDim2.new(0, 0, 0, 26), BackgroundTransparency = 1,
  AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, ZIndex = 32,
})
lst(modalBody, 3)

-- ============================================================
-- MODAL / TOAST
-- ============================================================
local function openModal(title, builder)
  modalTitle.Text = title
  for _, c in ipairs(modalBody:GetChildren()) do
    if c:IsA("GuiObject") then c:Destroy() end
  end
  builder(modalBody)
  modalBackdrop.Visible = true
  modalSheet.Position = UDim2.new(0, 10, 1, 20)
  TweenService:Create(modalSheet, TweenInfo.new(0.25, Enum.EasingStyle.Quart,
    Enum.EasingDirection.Out), { Position = UDim2.new(0, 10, 1, -10) }):Play()
end
function closeModal()
  local tw = TweenService:Create(modalSheet, TweenInfo.new(0.2, Enum.EasingStyle.Quart,
    Enum.EasingDirection.In), { Position = UDim2.new(0, 10, 1, 20) })
  tw.Completed:Connect(function() modalBackdrop.Visible = false end)
  tw:Play()
end

local function toast(title, detail)
  if not config.notifications then return end
  local t = fr({
    Parent = toastStack, Size = UDim2.new(1, 0, 0, 38),
    BackgroundColor3 = B.surface2, BackgroundTransparency = 0.05, BorderSizePixel = 0,
  })
  crn(t, 10); strk(t, theme.accent, 1, 0.5); pad(t, 0, 10, 6)
  lb({ Parent = t, Size = UDim2.new(1, 0, 0, 14), BackgroundTransparency = 1,
    Text = title, Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = B.ink,
    TextXAlignment = Enum.TextXAlignment.Left })
  lb({ Parent = t, Size = UDim2.new(1, 0, 0, 11), Position = UDim2.new(0, 0, 0, 16),
    BackgroundTransparency = 1, Text = detail or "", Font = Enum.Font.Gotham,
    TextSize = 8, TextColor3 = B.muted, TextXAlignment = Enum.TextXAlignment.Left })
  task.delay(3, function() if t.Parent then t:Destroy() end end)
end

-- ============================================================
-- PAGE BUILDERS
-- ============================================================
local pages = {}
local currentPage = "dashboard"

local function newPage(key)
  local host = fr({
    Parent = contentHost, Name = "Page_" .. key,
    Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1, Visible = false,
  })
  local vpFrame, canvas = makeScrollPage(host, key)
  pages[key] = { host = host, viewport = vpFrame, canvas = canvas }
  return host, canvas
end

for _, k in ipairs({"dashboard","vehicles","deals","garage","esp","settings"}) do
  newPage(k)
end

local function clearCanvas(key)
  local page = pages[key]
  if not page then return end
  for _, c in ipairs(page.canvas:GetChildren()) do
    if c:IsA("GuiObject") then c:Destroy() end
  end
end

function navigateTo(key)
  if not pages[key] then return end
  for k, p in pairs(pages) do p.host.Visible = (k == key) end
  currentPage = key
  for k, b in pairs(navBtns) do
    local active = (k == key)
    b.BackgroundTransparency = active and 0.8 or 1
    local icon = b:FindFirstChild("Icon")
    local lbl = b:FindFirstChild("Label")
    if icon then icon.TextColor3 = active and B.ink or B.muted end
    if lbl then lbl.TextColor3 = active and B.ink or B.muted end
  end
  if key == "dashboard" then buildDashboard() end
  if key == "vehicles" then buildVehicles() end
  if key == "deals" then buildDeals() end
  if key == "garage" then buildGarage() end
  if key == "esp" then buildESP() end
  if key == "settings" then buildSettings() end
end

-- ============================================================
-- VEHICLE CARD (shared)
-- ============================================================
local function vehicleCard(parent, v, order, onTap)
  local card = tapButton({
    Parent = parent, Size = UDim2.new(1, 0, 0, 58),
    BackgroundColor3 = B.surface2, BackgroundTransparency = 0.1,
    Text = "", LayoutOrder = order or 1,
  }, onTap)
  crn(card, 12); strk(card, B.line, 1, 0.4)
  grad(card, B.surface3, B.surface, 90)
  local tile = fr({
    Parent = card, Size = UDim2.fromOffset(38, 38),
    Position = UDim2.new(0, 10, 0.5, -19),
    BackgroundColor3 = theme.accent, BorderSizePixel = 0,
  })
  crn(tile, 9)
  grad(tile, theme.accent, theme.cyan, 135)
  strk(tile, theme.cyan, 1, 0.5)
  lb({ Parent = tile, Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
    Text = v.tier > 0 and ("T" .. v.tier) or "?",
    Font = Enum.Font.GothamBlack, TextSize = 13,
    TextColor3 = B.white })
  lb({ Parent = card, Size = UDim2.new(1, -110, 0, 14), Position = UDim2.new(0, 56, 0, 10),
    BackgroundTransparency = 1, Text = v.name, Font = Enum.Font.GothamBold,
    TextSize = 11, TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd })
  local meta = fmtDist(v.distance)
  if v.price > 0 then meta = meta .. " · " .. money(v.price) end
  if v.weight then meta = meta .. " · W:" .. fmtWeight(v.weight) end
  lb({ Parent = card, Size = UDim2.new(1, -110, 0, 11), Position = UDim2.new(0, 56, 0, 26),
    BackgroundTransparency = 1, Text = meta, Font = Enum.Font.Gotham,
    TextSize = 9, TextColor3 = B.muted, TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd })
  local tagRow = fr({ Parent = card, Size = UDim2.new(1, -110, 0, 14),
    Position = UDim2.new(0, 56, 0, 40), BackgroundTransparency = 1 })
  lst(tagRow, 4, Enum.FillDirection.Horizontal)
  local statusCol = (v.status == "AVAILABLE" or v.status == "PARKED") and B.green
    or (v.status == "OCCUPIED") and B.amber or B.muted
  pill(tagRow, v.status, statusCol, B.surface3, 0.7, 1)
  if v.junkyard then pill(tagRow, "JUNK", theme.cyan, B.surface3, 0.7, 2) end
  lb({ Parent = card, Size = UDim2.fromOffset(16, 16), Position = UDim2.new(1, -22, 0.5, -8),
    BackgroundTransparency = 1, Text = "›", Font = Enum.Font.GothamBold,
    TextSize = 16, TextColor3 = B.muted })
  return card
end

-- ============================================================
-- DASHBOARD
-- ============================================================
local vehiclesCache, garageCache = {}, {}
local cashCache = nil
local lastScanAt = 0
local scanCycle = 0

local function refreshData()
  vehiclesCache = scanVehicles()
  garageCache = scanGarage()
  cashCache = getCash()
  lastScanAt = tick()
  scanCycle = scanCycle + 1
end

local function buildCapabilities()
  local caps = {}
  caps[#caps+1] = { "Vehicle Data",    "LIVE",    B.green }
  caps[#caps+1] = { "Vehicle Pricing", "PARTIAL", B.amber }
  local weightsOK = false
  for _ in pairs(WEIGHTS) do weightsOK = true; break end
  caps[#caps+1] = { "Vehicle Weights", weightsOK and "LIVE" or "PARTIAL", weightsOK and B.green or B.amber }
  caps[#caps+1] = { "Garage Data",     (#garageCache > 0) and "LIVE" or "PARTIAL", (#garageCache > 0) and B.green or B.amber }
  caps[#caps+1] = { "Net Worth Analytics", cashCache and "LIVE" or "UNAVAILABLE", cashCache and B.green or B.red }
  caps[#caps+1] = { "Sell Prices",     "UNAVAILABLE", B.red }
  return caps
end

local function previewLines()
  local v = vehiclesCache[1]
  if not v then return { "No vehicles in scan yet" } end
  local f = config.fields
  local lines = {}
  local head = v.name
  if f.tier and v.tier > 0 then head = head .. " · TIER " .. v.tier end
  if f.name then table.insert(lines, head) end
  local l1 = {}
  if f.price and v.price > 0 then table.insert(l1, money(v.price)) end
  if f.weight and v.weight then table.insert(l1, "W:" .. fmtWeight(v.weight)) end
  if #l1 > 0 then table.insert(lines, table.concat(l1, " · ")) end
  local l2 = {}
  if f.distance then table.insert(l2, fmtDist(v.distance)) end
  table.insert(l2, v.status)
  table.insert(lines, table.concat(l2, " · "))
  return lines
end

buildDashboard = function()
  local key = "dashboard"
  clearCanvas(key)
  local page = pages[key].canvas

  -- Hero
  local hero = fr({
    Parent = page, Size = UDim2.new(1, 0, 0, 96),
    BackgroundColor3 = B.surface2, BorderSizePixel = 0,
    ClipsDescendants = true, LayoutOrder = 1,
  })
  crn(hero, 16); strk(hero, theme.accent, 1, 0.55)
  grad(hero, Color3.fromRGB(18, 40, 80), Color3.fromRGB(8, 14, 28), 135)
  local ring = fr({ Parent = hero, Size = UDim2.fromOffset(170, 170),
    Position = UDim2.new(1, -70, 0, -70),
    BackgroundColor3 = theme.accent, BackgroundTransparency = 0.94,
    BorderSizePixel = 0 })
  crn(ring, 999); strk(ring, theme.accent, 1, 0.85)
  pad(hero, 0, 14, 12)
  lb({ Parent = hero, Size = UDim2.new(1, 0, 0, 10), BackgroundTransparency = 1,
    Text = "VEHICLE PULSE", Font = Enum.Font.GothamBlack, TextSize = 8,
    TextColor3 = theme.cyan, TextXAlignment = Enum.TextXAlignment.Left })
  lb({ Parent = hero, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 0, 14),
    BackgroundTransparency = 1, Text = "Live scan", Font = Enum.Font.GothamBlack,
    TextSize = 22, TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Left })
  lb({ Parent = hero, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.new(0, 0, 0, 38),
    BackgroundTransparency = 1, Text = "Reading Workspace for vehicle models",
    Font = Enum.Font.Gotham, TextSize = 9, TextColor3 = B.muted,
    TextXAlignment = Enum.TextXAlignment.Left })
  local sessPill = fr({ Parent = hero, Size = UDim2.fromOffset(0, 20),
    Position = UDim2.new(0, 0, 0, 62),
    BackgroundColor3 = B.green, BackgroundTransparency = 0.88,
    BorderSizePixel = 0, AutomaticSize = Enum.AutomaticSize.X })
  crn(sessPill, 999); strk(sessPill, B.green, 1, 0.5); pad(sessPill, 0, 8, 0)
  local pulse = fr({ Parent = sessPill, Size = UDim2.fromOffset(6, 6),
    Position = UDim2.new(0, 6, 0.5, -3),
    BackgroundColor3 = B.green, BorderSizePixel = 0 })
  crn(pulse, 999)
  local pulseLabel = lb({ Parent = sessPill, Size = UDim2.new(0, 220, 1, 0), Position = UDim2.new(0, 18, 0, 0),
    BackgroundTransparency = 1,
    Text = "LIVE · " .. #vehiclesCache .. " VEHICLES · " .. #garageCache .. " GARAGE",
    Font = Enum.Font.GothamBold, TextSize = 8, TextColor3 = B.green,
    TextXAlignment = Enum.TextXAlignment.Left })
  dashboardRefs.pulse = pulseLabel

  -- Refresh button
  local refreshBtn = tapButton({
    Parent = hero, Size = UDim2.fromOffset(30, 30),
    Position = UDim2.new(1, -30, 0, 58),
    BackgroundColor3 = B.surface2, Text = "↻",
    Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = B.ink,
  }, function()
    refreshData()
    local st = ScrollRegistry["dashboard"]
    local prevY = st and st.current or 0
    buildDashboard()
    if st then st.current = prevY; st.target = prevY end
    toast("Scan complete", #vehiclesCache .. " vehicles · " .. #garageCache .. " garage")
  end)
  crn(refreshBtn, 9); strk(refreshBtn, B.line, 1, 0.4)

  -- Stat grid 2x2
  local grid = fr({ Parent = page, Size = UDim2.new(1, 0, 0, 148),
    BackgroundTransparency = 1, LayoutOrder = 2 })
  local gl = Instance.new("UIGridLayout", grid)
  gl.CellSize = UDim2.new(0.5, -4, 0, 68)
  gl.CellPadding = UDim2.new(0, 8, 0, 8)
  gl.SortOrder = Enum.SortOrder.LayoutOrder

  local netWorth = cashCache or 0
  for _, g in ipairs(garageCache) do netWorth = netWorth + (g.value or 0) end
  local closest = vehiclesCache[1]

  statCard(grid, "Balance", cashCache and money(cashCache) or "—", "Live wallet", B.green, 1)
  statCard(grid, "Net worth", cashCache and money(netWorth) or "—", "Cash + garage", theme.cyan, 2)
  statCard(grid, "Tracked", tostring(#vehiclesCache), "In scan range", theme.accent, 3)
  statCard(grid, "Closest", closest and fmtDist(closest.distance) or "—", closest and closest.name or "None", B.amber, 4)

  -- Vehicle tracker
  sectionHead(page, "Vehicle tracker", "top 3", 3)
  local trackerWrap = fr({ Parent = page, Size = UDim2.new(1, 0, 0, 0),
    BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4 })
  lst(trackerWrap, 6)
  if #vehiclesCache == 0 then
    lb({ Parent = trackerWrap, Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1,
      Text = "No vehicles in Workspace yet. Tap ↻ or wait for scan.",
      Font = Enum.Font.Gotham, TextSize = 9, TextColor3 = B.muted,
      TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 1 })
  else
    for i = 1, math.min(3, #vehiclesCache) do
      local v = vehiclesCache[i]
      vehicleCard(trackerWrap, v, i, function() openVehicleDetail(v) end)
    end
  end

  -- Capabilities
  sectionHead(page, "System capabilities", "source status", 5)
  local capsCard = glassCard(page, 124, 6)
  pad(capsCard, 0, 10, 8)
  local capsList = fr({ Parent = capsCard, Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1 })
  lst(capsList, 2)
  for i, c in ipairs(buildCapabilities()) do
    local row = fr({ Parent = capsList, Size = UDim2.new(1, 0, 0, 14),
      BackgroundTransparency = 1, LayoutOrder = i })
    lb({ Parent = row, Size = UDim2.new(0.65, 0, 1, 0), BackgroundTransparency = 1,
      Text = c[1], Font = Enum.Font.GothamMedium, TextSize = 10,
      TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Left })
    lb({ Parent = row, Size = UDim2.new(0.35, 0, 1, 0), Position = UDim2.new(0.65, 0, 0, 0),
      BackgroundTransparency = 1, Text = c[2], Font = Enum.Font.GothamBold,
      TextSize = 9, TextColor3 = c[3], TextXAlignment = Enum.TextXAlignment.Right })
  end

  -- ESP preview
  sectionHead(page, "ESP control center", "config", 7)
  local espCard = glassCard(page, 110, 8)
  pad(espCard, 0, 10, 8)
  local espTop = fr({ Parent = espCard, Size = UDim2.new(1, 0, 0, 22),
    BackgroundTransparency = 1 })
  lb({ Parent = espTop, Size = UDim2.new(1, -60, 0, 14), BackgroundTransparency = 1,
    Text = "Vehicle ESP", Font = Enum.Font.GothamBold, TextSize = 11,
    TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Left })
  lb({ Parent = espTop, Size = UDim2.new(1, -60, 0, 10), Position = UDim2.new(0, 0, 0, 12),
    BackgroundTransparency = 1, Text = "Preview label configuration",
    Font = Enum.Font.Gotham, TextSize = 8, TextColor3 = B.muted,
    TextXAlignment = Enum.TextXAlignment.Left })
  local espDot
  local espTrack = tapButton({
    Parent = espTop, Size = UDim2.fromOffset(32, 18),
    Position = UDim2.new(1, -32, 0, 2),
    BackgroundColor3 = config.espEnabled and theme.accent or Color3.fromRGB(52, 65, 82),
    Text = "",
  }, function()
    config.espEnabled = not config.espEnabled
    espTrack.BackgroundColor3 = config.espEnabled and theme.accent or Color3.fromRGB(52, 65, 82)
    if espDot then espDot.Position = config.espEnabled and UDim2.new(1, -14, 0.5, -7) or UDim2.new(0, 2, 0.5, -7) end
  end)
  crn(espTrack, 999)
  espDot = fr({ Parent = espTrack, Size = UDim2.fromOffset(14, 14),
    Position = config.espEnabled and UDim2.new(1, -14, 0.5, -7) or UDim2.new(0, 2, 0.5, -7),
    BackgroundColor3 = B.white, BorderSizePixel = 0 })
  crn(espDot, 999)
  local previewCard = fr({ Parent = espCard, Size = UDim2.new(1, 0, 0, 68),
    Position = UDim2.new(0, 0, 0, 30),
    BackgroundColor3 = Color3.fromRGB(13, 43, 77), BackgroundTransparency = 0.15,
    BorderSizePixel = 0 })
  crn(previewCard, 10); strk(previewCard, theme.accent, 1, 0.6)
  pad(previewCard, 0, 10, 6)
  local pvList = fr({ Parent = previewCard, Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1 })
  lst(pvList, 2)
  for i, line in ipairs(previewLines()) do
    lb({ Parent = pvList, Size = UDim2.new(1, 0, 0, 12), BackgroundTransparency = 1,
      Text = line, Font = Enum.Font.GothamMedium, TextSize = 9,
      TextColor3 = i == 1 and B.ink or B.muted,
      TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
      LayoutOrder = i })
  end
  local configBtn = tapButton({
    Parent = espCard, Size = UDim2.new(0, 90, 0, 20),
    Position = UDim2.new(1, -90, 0, 4),
    BackgroundColor3 = B.surface2, Text = "Configure →",
    Font = Enum.Font.GothamBold, TextSize = 8, TextColor3 = B.ink,
  }, function() navigateTo("esp") end)
  crn(configBtn, 6); strk(configBtn, B.line, 1, 0.4)

  -- Analytics
  sectionHead(page, "Analytics snapshot", "live", 9)
  local chartCard = glassCard(page, 82, 10)
  pad(chartCard, 0, 10, 8)
  lb({ Parent = chartCard, Size = UDim2.new(1, 0, 0, 12), BackgroundTransparency = 1,
    Text = "Vehicles by tier", Font = Enum.Font.GothamBold, TextSize = 10,
    TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Left })
  local chart = fr({ Parent = chartCard, Size = UDim2.new(1, 0, 0, 50),
    Position = UDim2.new(0, 0, 0, 16), BackgroundTransparency = 1 })
  local chl = Instance.new("UIListLayout", chart)
  chl.FillDirection = Enum.FillDirection.Horizontal
  chl.Padding = UDim.new(0, 4)
  chl.SortOrder = Enum.SortOrder.LayoutOrder
  chl.VerticalAlignment = Enum.VerticalAlignment.Bottom
  local maxC = 1
  local counts = {}
  for t = 1, 5 do
    counts[t] = 0
    for _, v in ipairs(vehiclesCache) do if v.tier == t then counts[t] = counts[t] + 1 end end
    if counts[t] > maxC then maxC = counts[t] end
  end
  for t = 1, 5 do
    local pct = counts[t] / maxC
    local bar = fr({ Parent = chart, Size = UDim2.new(0.2, -4, pct, 0),
      BackgroundColor3 = TIER_COLOR[t], BorderSizePixel = 0, LayoutOrder = t })
    crn(bar, 3)
    grad(bar, TIER_COLOR[t], B.surface3, 90)
  end
  for t = 1, 5 do
    lb({ Parent = chart, Size = UDim2.new(0.2, -4, 0, 10),
      Position = UDim2.new((t - 1) * 0.2, 0, 1, 2),
      BackgroundTransparency = 1, Text = "T" .. t .. "(" .. counts[t] .. ")",
      Font = Enum.Font.GothamBold, TextSize = 7, TextColor3 = B.muted })
  end
end

-- ============================================================
-- VEHICLES
-- ============================================================
local vState = { search = "", status = "all", sort = "distance" }
local vResultsHost = nil

buildVehicles = function()
  local key = "vehicles"
  clearCanvas(key)
  local page = pages[key].canvas

  sectionHead(page, "Nearby vehicles", "live scan", 1)

  local searchWrap = fr({
    Parent = page, Size = UDim2.new(1, 0, 0, 32),
    BackgroundColor3 = B.surface, BackgroundTransparency = 0.15,
    BorderSizePixel = 0, LayoutOrder = 2,
  })
  crn(searchWrap, 9); strk(searchWrap, B.line, 1, 0.4)
  lb({ Parent = searchWrap, Size = UDim2.fromOffset(20, 32),
    Position = UDim2.new(0, 8, 0, 0),
    BackgroundTransparency = 1, Text = "⌕", Font = Enum.Font.GothamBold,
    TextSize = 14, TextColor3 = theme.accent })
  local searchBox = tx({
    Parent = searchWrap, Size = UDim2.new(1, -30, 1, 0),
    Position = UDim2.new(0, 30, 0, 0),
    BackgroundTransparency = 1, Text = vState.search,
    PlaceholderText = "Search vehicles...",
    PlaceholderColor3 = B.muted, TextColor3 = B.ink,
    Font = Enum.Font.GothamMedium, TextSize = 10,
    ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
  })
  local debounce = 0
  searchBox:GetPropertyChangedSignal("Text"):Connect(function()
    vState.search = searchBox.Text
    debounce = debounce + 1
    local my = debounce
    task.delay(0.15, function() if my == debounce then refreshVehicleList() end end)
  end)

  local filterRow = fr({ Parent = page, Size = UDim2.new(1, 0, 0, 26),
    BackgroundTransparency = 1, LayoutOrder = 3 })
  lst(filterRow, 6, Enum.FillDirection.Horizontal)
  for i, s in ipairs({
    { key="distance", label="Distance" },
    { key="name", label="Name" },
    { key="price", label="Price" },
  }) do
    local active = vState.sort == s.key
    local b = tapButton({
      Parent = filterRow, Size = UDim2.fromOffset(84, 24),
      BackgroundColor3 = active and theme.accent or B.surface2,
      BackgroundTransparency = active and 0.15 or 0.3,
      Text = s.label, Font = Enum.Font.GothamBold, TextSize = 9,
      TextColor3 = active and B.ink or B.muted, LayoutOrder = i,
    }, function()
      vState.sort = s.key
      buildVehicles()
    end)
    crn(b, 7); strk(b, B.line, 1, 0.4)
  end

  local resultsWrap = fr({
    Parent = page, Size = UDim2.new(1, 0, 0, 0),
    BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4,
  })
  lst(resultsWrap, 6)
  vResultsHost = resultsWrap
  refreshVehicleList()
end

function refreshVehicleList()
  if not vResultsHost or not vResultsHost.Parent then return end
  for _, c in ipairs(vResultsHost:GetChildren()) do
    if c:IsA("GuiObject") then c:Destroy() end
  end
  local q = vState.search:lower()
  local list = {}
  for _, v in ipairs(vehiclesCache) do
    local ok = q == "" or v.name:lower():find(q, 1, true) ~= nil
    if ok and (vState.status == "all" or v.status == vState.status) then
      list[#list+1] = v
    end
  end
  if vState.sort == "distance" then
    table.sort(list, function(a, b) return a.distance < b.distance end)
  elseif vState.sort == "name" then
    table.sort(list, function(a, b) return a.name < b.name end)
  elseif vState.sort == "price" then
    table.sort(list, function(a, b) return a.price > b.price end)
  end
  if #list == 0 then
    lb({ Parent = vResultsHost, Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1,
      Text = q == "" and "No vehicles in Workspace." or ('No match for "' .. q .. '"'),
      Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = B.muted,
      TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 1 })
    return
  end
  for i, v in ipairs(list) do
    vehicleCard(vResultsHost, v, i, function() openVehicleDetail(v) end)
  end
end

-- ============================================================
-- VEHICLE DETAIL MODAL
-- ============================================================
function openVehicleDetail(v)
  openModal(v.name, function(body)
    local info = {
      { "Tier", v.tier > 0 and ("T" .. v.tier) or "?" },
      { "Price", v.price > 0 and money(v.price) or "—" },
      { "Weight", fmtWeight(v.weight) },
      { "Distance", fmtDist(v.distance) },
      { "Status", v.status },
      { "Junkyard", v.junkyard and "Yes" or "No" },
    }
    for i, row in ipairs(info) do
      local r = fr({ Parent = body, Size = UDim2.new(1, 0, 0, 18),
        BackgroundTransparency = 1, LayoutOrder = i })
      lb({ Parent = r, Size = UDim2.new(0.5, 0, 1, 0), BackgroundTransparency = 1,
        Text = row[1], Font = Enum.Font.Gotham, TextSize = 10,
        TextColor3 = B.muted, TextXAlignment = Enum.TextXAlignment.Left })
      lb({ Parent = r, Size = UDim2.new(0.5, 0, 1, 0), Position = UDim2.new(0.5, 0, 0, 0),
        BackgroundTransparency = 1, Text = tostring(row[2]), Font = Enum.Font.GothamBold,
        TextSize = 10, TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Right })
    end
    local canTP = v.root and v.root.Parent
    if canTP then
      local tpBtn = tapButton({
        Parent = body, Size = UDim2.new(1, 0, 0, 30),
        Position = UDim2.new(0, 0, 0, 8),
        BackgroundColor3 = theme.accent, Text = "Teleport to vehicle",
        Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = B.white,
        LayoutOrder = 100,
      }, function()
        local char = LP.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not (char and hrp and hum) then
          toast("Teleport failed", "No character")
          return
        end
        if hum.Sit then hum.Sit = false end
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
        hum:ChangeState(Enum.HumanoidStateType.Physics)
        char:PivotTo(CFrame.new(v.root.Position + Vector3.new(0, 6, 0)))
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
        hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        toast("Teleported", "Moved to " .. v.name)
        closeModal()
      end)
      crn(tpBtn, 8); strk(tpBtn, theme.cyan, 1, 0.5)
    end
  end)
end

-- ============================================================
-- DEALS
-- ============================================================
local dState = { sort = "price", tier = "all", search = "" }
local dResultsHost = nil

buildDeals = function()
  local key = "deals"
  clearCanvas(key)
  local page = pages[key].canvas

  sectionHead(page, "Deal intelligence", "junkyard", 1)

  local deals = {}
  for _, v in ipairs(vehiclesCache) do
    if v.junkyard and v.price > 0 then deals[#deals+1] = v end
  end

  local grid = fr({ Parent = page, Size = UDim2.new(1, 0, 0, 148),
    BackgroundTransparency = 1, LayoutOrder = 2 })
  local gl = Instance.new("UIGridLayout", grid)
  gl.CellSize = UDim2.new(0.5, -4, 0, 68)
  gl.CellPadding = UDim.new(0, 8, 0, 8)
  gl.SortOrder = Enum.SortOrder.LayoutOrder

  local avail, total = 0, 0
  local cheapest, priciest = nil, nil
  for _, d in ipairs(deals) do
    avail = avail + 1
    total = total + d.price
    if not cheapest or d.price < cheapest.price then cheapest = d end
    if not priciest or d.price > priciest.price then priciest = d end
  end
  statCard(grid, "Candidates", tostring(#deals), "Junkyard finds", theme.accent, 1)
  statCard(grid, "Available", tostring(avail), "Ready to buy", B.green, 2)
  statCard(grid, "Total value", money(total), "Combined price", theme.cyan, 3)
  statCard(grid, "Cheapest", cheapest and money(cheapest.price) or "—", cheapest and cheapest.name or "—", B.amber, 4)

  sectionHead(page, "Featured", "top value", 3)
  local featured = priciest
  if featured then
    local fc = fr({ Parent = page, Size = UDim2.new(1, 0, 0, 82),
      BackgroundColor3 = B.surface2, BorderSizePixel = 0, LayoutOrder = 4,
      ClipsDescendants = true })
    crn(fc, 14); strk(fc, theme.accent, 1, 0.5)
    grad(fc, Color3.fromRGB(16, 43, 73), Color3.fromRGB(11, 20, 33), 135)
    pad(fc, 0, 12, 10)
    lb({ Parent = fc, Size = UDim2.new(1, 0, 0, 10), BackgroundTransparency = 1,
      Text = "TOP VALUE · TIER " .. featured.tier, Font = Enum.Font.GothamBold,
      TextSize = 8, TextColor3 = theme.cyan, TextXAlignment = Enum.TextXAlignment.Left })
    lb({ Parent = fc, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.new(0, 0, 0, 14),
      BackgroundTransparency = 1, Text = featured.name, Font = Enum.Font.GothamBlack,
      TextSize = 13, TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Left })
    lb({ Parent = fc, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 0, 32),
      BackgroundTransparency = 1, Text = money(featured.price) .. " · " .. fmtDist(featured.distance),
      Font = Enum.Font.Gotham, TextSize = 9, TextColor3 = B.muted,
      TextXAlignment = Enum.TextXAlignment.Left })
    local viewBtn = tapButton({
      Parent = fc, Size = UDim2.new(0, 80, 0, 22),
      Position = UDim2.new(1, -80, 1, -32),
      BackgroundColor3 = theme.accent, Text = "Details →",
      Font = Enum.Font.GothamBold, TextSize = 9, TextColor3 = B.white,
    }, function() openVehicleDetail(featured) end)
    crn(viewBtn, 7)
  else
    local empty = glassCard(page, 60, 4)
    pad(empty, 0, 12, 10)
    lb({ Parent = empty, Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
      Text = "No junkyard vehicles detected in scan.",
      Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = B.muted,
      TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center })
  end

  sectionHead(page, "Junkyard candidates", "list", 5)
  local searchWrap = fr({ Parent = page, Size = UDim2.new(1, 0, 0, 30),
    BackgroundColor3 = B.surface, BackgroundTransparency = 0.15,
    BorderSizePixel = 0, LayoutOrder = 6 })
  crn(searchWrap, 9); strk(searchWrap, B.line, 1, 0.4)
  local searchBox = tx({
    Parent = searchWrap, Size = UDim2.new(1, -12, 1, 0),
    Position = UDim2.new(0, 8, 0, 0),
    BackgroundTransparency = 1, PlaceholderText = "Search junkyard...",
    PlaceholderColor3 = B.muted, TextColor3 = B.ink,
    Font = Enum.Font.GothamMedium, TextSize = 10,
    ClearTextOnFocus = false,
  })
  searchBox:GetPropertyChangedSignal("Text"):Connect(function()
    dState.search = searchBox.Text
    buildDealsList()
  end)

  local listWrap = fr({ Parent = page, Size = UDim2.new(1, 0, 0, 0),
    BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 7 })
  lst(listWrap, 6)
  dResultsHost = listWrap
  buildDealsList()
end

function buildDealsList()
  if not dResultsHost or not dResultsHost.Parent then return end
  for _, c in ipairs(dResultsHost:GetChildren()) do
    if c:IsA("GuiObject") then c:Destroy() end
  end
  local q = dState.search:lower()
  local list = {}
  for _, v in ipairs(vehiclesCache) do
    if v.junkyard and v.price > 0 then
      if q == "" or v.name:lower():find(q, 1, true) then list[#list+1] = v end
    end
  end
  table.sort(list, function(a, b) return a.price > b.price end)
  if #list == 0 then
    lb({ Parent = dResultsHost, Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1,
      Text = "No junkyard vehicles match.", Font = Enum.Font.Gotham, TextSize = 10,
      TextColor3 = B.muted, TextWrapped = true,
      TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 1 })
    return
  end
  for i, v in ipairs(list) do
    vehicleCard(dResultsHost, v, i, function() openVehicleDetail(v) end)
  end
end

-- ============================================================
-- GARAGE
-- ============================================================
buildGarage = function()
  local key = "garage"
  clearCanvas(key)
  local page = pages[key].canvas

  sectionHead(page, "Garage analytics", "owned", 1)

  local grid = fr({ Parent = page, Size = UDim2.new(1, 0, 0, 148),
    BackgroundTransparency = 1, LayoutOrder = 2 })
  local gl = Instance.new("UIGridLayout", grid)
  gl.CellSize = UDim2.new(0.5, -4, 0, 68)
  gl.CellPadding = UDim.new(0, 8, 0, 8)
  gl.SortOrder = Enum.SortOrder.LayoutOrder

  local totalVal = 0
  for _, g in ipairs(garageCache) do totalVal = totalVal + (g.value or 0) end
  statCard(grid, "Stored", tostring(#garageCache), "Owned vehicles", theme.accent, 1)
  statCard(grid, "Value", money(totalVal), "Total value", B.green, 2)
  statCard(grid, "Capacity", #garageCache .. " / 10", "Slots used", theme.cyan, 3)
  statCard(grid, "Free", tostring(math.max(0, 10 - #garageCache)), "Open slots", B.amber, 4)

  sectionHead(page, "Stored vehicles", #garageCache > 0 and (#garageCache .. " cars") or "", 3)

  if #garageCache == 0 then
    local emptyCard = glassCard(page, 60, 4)
    pad(emptyCard, 0, 12, 10)
    lb({ Parent = emptyCard, Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
      Text = "No garage folder detected. Player data unavailable.",
      Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = B.muted,
      TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center })
  else
    local listWrap = fr({ Parent = page, Size = UDim2.new(1, 0, 0, 0),
      BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4 })
    lst(listWrap, 6)
    for i, g in ipairs(garageCache) do
      local card = fr({ Parent = listWrap, Size = UDim2.new(1, 0, 0, 54),
        BackgroundColor3 = B.surface2, BackgroundTransparency = 0.1,
        BorderSizePixel = 0, LayoutOrder = i })
      crn(card, 12); strk(card, B.line, 1, 0.4)
      grad(card, B.surface3, B.surface, 90)
      local tile = fr({ Parent = card, Size = UDim2.fromOffset(36, 36),
        Position = UDim2.new(0, 10, 0.5, -18),
        BackgroundColor3 = TIER_COLOR[g.tier] or TIER_COLOR[0], BorderSizePixel = 0 })
      crn(tile, 9)
      lb({ Parent = tile, Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
        Text = "T" .. (g.tier or 0), Font = Enum.Font.GothamBlack, TextSize = 12,
        TextColor3 = B.white })
      lb({ Parent = card, Size = UDim2.new(1, -110, 0, 14), Position = UDim2.new(0, 54, 0, 8),
        BackgroundTransparency = 1, Text = g.name, Font = Enum.Font.GothamBold,
        TextSize = 11, TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd })
      lb({ Parent = card, Size = UDim2.new(1, -110, 0, 11), Position = UDim2.new(0, 54, 0, 22),
        BackgroundTransparency = 1, Text = (g.bay or "—") .. " · " .. (g.condition or "—"),
        Font = Enum.Font.Gotham, TextSize = 9, TextColor3 = B.muted,
        TextXAlignment = Enum.TextXAlignment.Left })
      lb({ Parent = card, Size = UDim2.new(1, -110, 0, 11), Position = UDim2.new(0, 54, 0, 34),
        BackgroundTransparency = 1, Text = "missing " .. (g.missing or 0) .. " · worn " .. (g.worn or 0),
        Font = Enum.Font.Gotham, TextSize = 8, TextColor3 = B.muted,
        TextXAlignment = Enum.TextXAlignment.Left })
      lb({ Parent = card, Size = UDim2.fromOffset(70, 14), Position = UDim2.new(1, -80, 0.5, -7),
        BackgroundTransparency = 1, Text = money(g.value), Font = Enum.Font.GothamBold,
        TextSize = 10, TextColor3 = B.green, TextXAlignment = Enum.TextXAlignment.Right })
    end
  end

  sectionHead(page, "Tier distribution", "spread", 5)
  local donutCard = glassCard(page, 90, 6)
  pad(donutCard, 0, 10, 8)
  local counts, total = {}, 0
  for t = 1, 5 do counts[t] = 0 end
  for _, g in ipairs(garageCache) do
    if g.tier >= 1 and g.tier <= 5 then counts[g.tier] = counts[g.tier] + 1 end
    total = total + 1
  end
  local donut = fr({ Parent = donutCard, Size = UDim2.fromOffset(70, 70),
    Position = UDim2.new(0, 0, 0.5, -35),
    BackgroundColor3 = theme.accent, BorderSizePixel = 0 })
  crn(donut, 999)
  local donutInner = fr({ Parent = donut, Size = UDim2.new(0.65, 0, 0.65, 0),
    Position = UDim2.new(0.175, 0, 0.175, 0),
    BackgroundColor3 = B.surface, BorderSizePixel = 0 })
  crn(donutInner, 999)
  lb({ Parent = donutInner, Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
    Text = total .. "\nCARS", Font = Enum.Font.GothamBlack, TextSize = 9,
    TextColor3 = B.ink })
  local legend = fr({ Parent = donutCard, Size = UDim2.new(1, -85, 1, -8),
    Position = UDim2.new(0, 85, 0, 4), BackgroundTransparency = 1 })
  lst(legend, 2)
  for t = 1, 5 do
    local pct = total > 0 and (counts[t] / total * 100) or 0
    local r = fr({ Parent = legend, Size = UDim2.new(1, 0, 0, 13),
      BackgroundTransparency = 1, LayoutOrder = t })
    lb({ Parent = r, Size = UDim2.new(0.5, 0, 1, 0), BackgroundTransparency = 1,
      Text = "Tier " .. t, Font = Enum.Font.Gotham, TextSize = 8,
      TextColor3 = B.muted, TextXAlignment = Enum.TextXAlignment.Left })
    lb({ Parent = r, Size = UDim2.new(0.5, 0, 1, 0), Position = UDim2.new(0.5, 0, 0, 0),
      BackgroundTransparency = 1, Text = string.format("%d · %.0f%%", counts[t], pct),
      Font = Enum.Font.GothamBold, TextSize = 8,
      TextColor3 = TIER_COLOR[t], TextXAlignment = Enum.TextXAlignment.Right })
  end

  sectionHead(page, "Session stats", "live", 7)
  local statsCard = glassCard(page, 100, 8)
  pad(statsCard, 0, 12, 8)
  local statList = fr({ Parent = statsCard, Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1 })
  lst(statList, 2)
  local junkyardCount = 0
  for _, v in ipairs(vehiclesCache) do
    if v.junkyard and v.price > 0 then junkyardCount = junkyardCount + 1 end
  end
  local rows = {
    { "Cash", cashCache and money(cashCache) or "—" },
    { "Vehicles scanned", tostring(#vehiclesCache) },
    { "Garage slots", #garageCache .. " / 10" },
    { "Junkyard candidates", tostring(junkyardCount) },
    { "Last scan", lastScanAt > 0 and (math.floor(tick() - lastScanAt) .. "s ago") or "—" },
    { "Scan cycles", tostring(scanCycle) },
  }
  for i, r in ipairs(rows) do
    local row = fr({ Parent = statList, Size = UDim2.new(1, 0, 0, 13),
      BackgroundTransparency = 1, LayoutOrder = i })
    lb({ Parent = row, Size = UDim2.new(0.55, 0, 1, 0), BackgroundTransparency = 1,
      Text = r[1], Font = Enum.Font.Gotham, TextSize = 9,
      TextColor3 = B.muted, TextXAlignment = Enum.TextXAlignment.Left })
    lb({ Parent = row, Size = UDim2.new(0.45, 0, 1, 0), Position = UDim2.new(0.55, 0, 0, 0),
      BackgroundTransparency = 1, Text = r[2], Font = Enum.Font.GothamBold,
      TextSize = 9, TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Right })
  end
end

-- ============================================================
-- ESP PAGE
-- ============================================================
buildESP = function()
  local key = "esp"
  clearCanvas(key)
  local page = pages[key].canvas

  sectionHead(page, "ESP control center", "live render", 1)

  local masterCard = glassCard(page, 106, 2)
  pad(masterCard, 0, 10, 8)
  local masterList = fr({ Parent = masterCard, Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1 })
  lst(masterList, 4)
  toggleRow(masterList, "espEnabled", "Vehicle ESP", "Draws BillboardGui labels on vehicles", 1)
  toggleRow(masterList, "highlight", "Vehicle highlight", "Tint matching vehicles", 2)
  toggleRow(masterList, "billboard", "Billboard labels", "Text label above vehicle", 3)

  sectionHead(page, "Display behavior", nil, 3)
  local dispCard = glassCard(page, 148, 4)
  pad(dispCard, 0, 10, 8)
  local dispList = fr({ Parent = dispCard, Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1 })
  lst(dispList, 4)
  toggleRow(dispList, "buyableOnly", "Buyable only", nil, 1)
  sliderRow(dispList, "maxDistance", "Max distance", 50, 2000, 50, "m", 2)
  sliderRow(dispList, "maxLabels", "Max labels", 1, 50, 1, "", 3)
  sliderRow(dispList, "interval", "Update rate", 0.2, 5, 0.2, "s", 4)
  dropdownRow(dispList, "labelPosition", "Label position", { "Above", "Below", "Center" }, 5)

  sectionHead(page, "Detection filters", nil, 5)
  local filtCard = glassCard(page, 42, 6)
  pad(filtCard, 0, 10, 8)
  local filtList = fr({ Parent = filtCard, Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1 })
  lst(filtList, 4)
  toggleRow(filtList, "junkyardOnly", "Junkyard only", "Restrict render to junkyard finds", 1)

  sectionHead(page, "Visible tiers", nil, 7)
  local tierCard = glassCard(page, 146, 8)
  pad(tierCard, 0, 10, 8)
  local tierList = fr({ Parent = tierCard, Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1 })
  lst(tierList, 3)
  for t = 1, 5 do
    local row = fr({ Parent = tierList, Size = UDim2.new(1, 0, 0, 22),
      BackgroundTransparency = 1, LayoutOrder = t })
    lb({ Parent = row, Size = UDim2.new(1, -44, 1, 0), BackgroundTransparency = 1,
      Text = "Tier " .. t, Font = Enum.Font.GothamMedium, TextSize = 10,
      TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Left })
    local dot
    local track = tapButton({
      Parent = row, Size = UDim2.fromOffset(32, 18),
      Position = UDim2.new(1, -32, 0.5, -9),
      BackgroundColor3 = config.tierVisibility[t] and theme.accent or Color3.fromRGB(52, 65, 82),
      Text = "",
    }, function()
      config.tierVisibility[t] = not config.tierVisibility[t]
      track.BackgroundColor3 = config.tierVisibility[t] and theme.accent or Color3.fromRGB(52, 65, 82)
      if dot then dot.Position = config.tierVisibility[t] and UDim2.new(1, -14, 0.5, -7) or UDim2.new(0, 2, 0.5, -7) end
    end)
    crn(track, 999)
    dot = fr({ Parent = track, Size = UDim2.fromOffset(14, 14),
      Position = config.tierVisibility[t] and UDim2.new(1, -14, 0.5, -7) or UDim2.new(0, 2, 0.5, -7),
      BackgroundColor3 = B.white, BorderSizePixel = 0 })
    crn(dot, 999)
  end

  sectionHead(page, "Label fields", nil, 9)
  local fieldCard = glassCard(page, 8 * 22 + 12, 10)
  pad(fieldCard, 0, 10, 8)
  local fieldList = fr({ Parent = fieldCard, Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1 })
  lst(fieldList, 1)
  local fields = {
    { "Vehicle name", "name" }, { "Tier", "tier" }, { "Price", "price" },
    { "Weight", "weight" }, { "Distance", "distance" }, { "Buyability", "reason" },
    { "Sell value", "sell" }, { "Profit %", "profit" },
  }
  for i, f in ipairs(fields) do
    local row = fr({ Parent = fieldList, Size = UDim2.new(1, 0, 0, 22),
      BackgroundTransparency = 1, LayoutOrder = i })
    lb({ Parent = row, Size = UDim2.new(1, -44, 1, 0), BackgroundTransparency = 1,
      Text = f[1], Font = Enum.Font.GothamMedium, TextSize = 10,
      TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Left })
    local dot
    local track = tapButton({
      Parent = row, Size = UDim2.fromOffset(32, 18),
      Position = UDim2.new(1, -32, 0.5, -9),
      BackgroundColor3 = config.fields[f[2]] and theme.accent or Color3.fromRGB(52, 65, 82),
      Text = "",
    }, function()
      config.fields[f[2]] = not config.fields[f[2]]
      track.BackgroundColor3 = config.fields[f[2]] and theme.accent or Color3.fromRGB(52, 65, 82)
      if dot then dot.Position = config.fields[f[2]] and UDim2.new(1, -14, 0.5, -7) or UDim2.new(0, 2, 0.5, -7) end
    end)
    crn(track, 999)
    dot = fr({ Parent = track, Size = UDim2.fromOffset(14, 14),
      Position = config.fields[f[2]] and UDim2.new(1, -14, 0.5, -7) or UDim2.new(0, 2, 0.5, -7),
      BackgroundColor3 = B.white, BorderSizePixel = 0 })
    crn(dot, 999)
  end

  sectionHead(page, "Live preview", "updates instantly", 11)
  local previewCard = glassCard(page, 76, 12)
  pad(previewCard, 0, 10, 8)
  local pvList = fr({ Parent = previewCard, Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1 })
  lst(pvList, 2)
  for i, line in ipairs(previewLines()) do
    lb({ Parent = pvList, Size = UDim2.new(1, 0, 0, 12), BackgroundTransparency = 1,
      Text = line, Font = Enum.Font.GothamMedium, TextSize = 9,
      TextColor3 = i == 1 and B.ink or B.muted,
      TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = i })
  end
end

-- ============================================================
-- SETTINGS
-- ============================================================
buildSettings = function()
  local key = "settings"
  clearCanvas(key)
  local page = pages[key].canvas

  sectionHead(page, "Accent presets", nil, 1)
  local themeCard = glassCard(page, 82, 2)
  pad(themeCard, 0, 10, 8)
  local themeGrid = fr({ Parent = themeCard, Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1 })
  local tg = Instance.new("UIGridLayout", themeGrid)
  tg.CellSize = UDim2.new(0.25, -6, 0.5, -4)
  tg.CellPadding = UDim.new(0, 8, 0, 8)
  tg.SortOrder = Enum.SortOrder.LayoutOrder
  local tnames = { "Ocean", "Ember", "Forest", "Nebula", "Emerald", "Crimson" }
  for i, name in ipairs(tnames) do
    local t = THEMES[name]
    local active = config.theme == name
    local b = tapButton({
      Parent = themeGrid, Size = UDim2.new(1, 0, 1, 0),
      BackgroundColor3 = B.surface2, BackgroundTransparency = 0.15,
      Text = "", LayoutOrder = i,
    }, function()
      config.theme = name
      theme = THEMES[name]
      for _, k in ipairs({"dashboard","vehicles","deals","garage","esp","settings"}) do
        if pages[k].host.Visible then
          if k == "dashboard" then buildDashboard() end
          if k == "vehicles" then buildVehicles() end
          if k == "deals" then buildDeals() end
          if k == "garage" then buildGarage() end
          if k == "esp" then buildESP() end
          if k == "settings" then buildSettings() end
        end
      end
      brandMark.BackgroundColor3 = theme.accent
      for _, ch in ipairs(brandMark:GetChildren()) do
        if ch:IsA("UIGradient") then
          ch.Color = ColorSequence.new(theme.accent, theme.cyan)
        end
        if ch:IsA("UIStroke") then ch.Color = theme.cyan end
      end
      ambient.BackgroundColor3 = theme.accent
      toast("Theme changed", name .. " applied")
    end)
    crn(b, 8); strk(b, active and t.accent or B.line, active and 2 or 1, active and 0.2 or 0.5)
    local sw = fr({ Parent = b, Size = UDim2.fromOffset(14, 14),
      Position = UDim2.new(0.5, -7, 0, 8),
      BackgroundColor3 = t.accent, BorderSizePixel = 0 })
    crn(sw, 999)
    lb({ Parent = b, Size = UDim2.new(1, 0, 0, 10), Position = UDim2.new(0, 0, 0, 26),
      BackgroundTransparency = 1, Text = name, Font = Enum.Font.GothamBold,
      TextSize = 8, TextColor3 = active and B.ink or B.muted })
  end

  sectionHead(page, "Interface", nil, 3)
  local ifCard = glassCard(page, 66, 4)
  pad(ifCard, 0, 10, 8)
  local ifList = fr({ Parent = ifCard, Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1 })
  lst(ifList, 4)
  toggleRow(ifList, "notifications", "Notifications", "Show toast pop-ups", 1)

  sectionHead(page, "Configuration", nil, 5)
  local cfgCard = glassCard(page, 130, 6)
  pad(cfgCard, 0, 10, 8)
  local cfgList = fr({ Parent = cfgCard, Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1 })
  lst(cfgList, 4)
  local statusLabel = lb({ Parent = cfgList, Size = UDim2.new(1, 0, 0, 14),
    BackgroundTransparency = 1, Text = HAS_FS and "Filesystem available" or "In-memory only",
    Font = Enum.Font.Gotham, TextSize = 9, TextColor3 = B.muted,
    TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1 })

  local saveB = tapButton({
    Parent = cfgList, Size = UDim2.new(1, 0, 0, 26),
    BackgroundColor3 = theme.accent, Text = "Save configuration",
    Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = B.white,
    LayoutOrder = 2,
  }, function()
    local ok, msg = saveConfig()
    statusLabel.Text = ok and ("Saved · " .. os.date("%H:%M:%S")) or ("Save failed · " .. (msg or "unknown"))
    toast(ok and "Configuration saved" or "Save failed", msg or "")
  end)
  crn(saveB, 8); strk(saveB, theme.cyan, 1, 0.4)

  local resetB = tapButton({
    Parent = cfgList, Size = UDim2.new(1, 0, 0, 26),
    BackgroundColor3 = B.surface2, Text = "Reset to defaults",
    Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = B.ink,
    LayoutOrder = 3,
  }, function()
    for k, v in pairs(DEFAULTS) do
      if type(v) == "table" then
        local c = {}
        for kk, vv in pairs(v) do c[kk] = vv end
        config[k] = c
      else
        config[k] = v
      end
    end
    theme = THEMES[config.theme] or THEMES.Ocean
    saveConfig()
    toast("Reset", "Defaults restored")
    buildSettings()
  end)
  crn(resetB, 8); strk(resetB, B.line, 1, 0.4)

  sectionHead(page, "Session", nil, 7)
  local sessCard = glassCard(page, 70, 8)
  pad(sessCard, 0, 10, 8)
  local sessList = fr({ Parent = sessCard, Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1 })
  lst(sessList, 4)
  lb({ Parent = sessList, Size = UDim2.new(1, 0, 0, 14), BackgroundTransparency = 1,
    Text = "Toggle key: " .. TOGGLE_KEY.Name,
    Font = Enum.Font.Gotham, TextSize = 9, TextColor3 = B.muted,
    TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1 })
  lb({ Parent = sessList, Size = UDim2.new(1, 0, 0, 14), BackgroundTransparency = 1,
    Text = "ESP: " .. (config.espEnabled and "on" or "off") .. " · " .. tostring(ESP.count) .. " labels drawn",
    Font = Enum.Font.Gotham, TextSize = 9, TextColor3 = B.muted,
    TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 2 })
end

-- ============================================================
-- NOTIFICATIONS MODAL
-- ============================================================
openNotifications = function()
  openModal("Notifications", function(body)
    local yard = {}
    for _, v in ipairs(vehiclesCache) do
      if v.junkyard and v.price > 0 then yard[#yard+1] = v end
    end
    table.sort(yard, function(a, b) return a.distance < b.distance end)
    if #yard == 0 then
      lb({ Parent = body, Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1,
        Text = "No junkyard vehicles in range.",
        Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = B.muted,
        TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 1 })
    else
      for i = 1, math.min(5, #yard) do
        local v = yard[i]
        local r = fr({ Parent = body, Size = UDim2.new(1, 0, 0, 20),
          BackgroundTransparency = 1, LayoutOrder = i })
        lb({ Parent = r, Size = UDim2.new(0.7, 0, 1, 0), BackgroundTransparency = 1,
          Text = v.name, Font = Enum.Font.GothamMedium, TextSize = 10,
          TextColor3 = B.ink, TextXAlignment = Enum.TextXAlignment.Left,
          TextTruncate = Enum.TextTruncate.AtEnd })
        lb({ Parent = r, Size = UDim2.new(0.3, 0, 1, 0), Position = UDim2.new(0.7, 0, 0, 0),
          BackgroundTransparency = 1, Text = money(v.price) .. " · " .. fmtDist(v.distance),
          Font = Enum.Font.GothamBold, TextSize = 9, TextColor3 = B.green,
          TextXAlignment = Enum.TextXAlignment.Right })
      end
    end
    local sum = fr({ Parent = body, Size = UDim2.new(1, 0, 0, 36),
      BackgroundTransparency = 1, LayoutOrder = 100 })
    lb({ Parent = sum, Size = UDim2.new(1, 0, 0, 12), BackgroundTransparency = 1,
      Text = "Scan: " .. #vehiclesCache .. " vehicles · " .. #garageCache .. " garage",
      Font = Enum.Font.Gotham, TextSize = 9, TextColor3 = B.muted,
      TextXAlignment = Enum.TextXAlignment.Left })
    lb({ Parent = sum, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 0, 12),
      BackgroundTransparency = 1, Text = "Cash: " .. (cashCache and money(cashCache) or "—"),
      Font = Enum.Font.Gotham, TextSize = 9, TextColor3 = B.muted,
      TextXAlignment = Enum.TextXAlignment.Left })
  end)
end

-- ============================================================
-- ESP RENDERER (BillboardGui)
-- ============================================================
local function espLine(v)
  local f = config.fields
  local parts = {}
  if f.name then table.insert(parts, v.name) end
  if f.tier and v.tier > 0 then table.insert(parts, "T" .. v.tier) end
  if f.price and v.price > 0 then table.insert(parts, money(v.price)) end
  if f.weight and v.weight then table.insert(parts, "W:" .. fmtWeight(v.weight)) end
  if f.distance then table.insert(parts, fmtDist(v.distance)) end
  return table.concat(parts, " · ")
end

local function espPasses(v)
  if not config.espEnabled then return false end
  if config.junkyardOnly and not v.junkyard then return false end
  if config.buyableOnly and not (v.junkyard and v.price > 0) then return false end
  if v.distance > config.maxDistance then return false end
  if v.tier >= 1 and v.tier <= 5 and not config.tierVisibility[v.tier] then return false end
  return true
end

local function clearESP()
  for m, e in pairs(ESP.active) do
    if e.gui then e.gui:Destroy() end
    ESP.active[m] = nil
  end
end

local function updateESP()
  if not config.espEnabled then
    clearESP()
    return
  end
  local list = {}
  for _, v in ipairs(vehiclesCache) do
    if espPasses(v) and v.root and v.root.Parent then
      list[#list+1] = v
    end
  end
  table.sort(list, function(a, b) return a.distance < b.distance end)
  local keep = {}
  for i = 1, math.min(#list, config.maxLabels) do
    keep[list[i].model] = list[i]
  end
  for m, e in pairs(ESP.active) do
    if not keep[m] then
      if e.gui then e.gui:Destroy() end
      ESP.active[m] = nil
    end
  end
  for m, v in pairs(keep) do
    local e = ESP.active[m]
    if not e then
      local bb = Instance.new("BillboardGui")
      bb.Name = "ZENX_ESP"
      bb.Size = UDim2.new(0, 200, 0, 40)
      bb.AlwaysOnTop = true
      bb.LightInfluence = 0
      bb.MaxDistance = config.maxDistance
      local tl = Instance.new("TextLabel")
      tl.BackgroundTransparency = 1
      tl.Size = UDim2.new(1, 0, 1, 0)
      tl.Font = Enum.Font.GothamBold
      tl.TextSize = 12
      tl.TextWrapped = true
      tl.TextStrokeTransparency = 0
      tl.TextStrokeColor3 = Color3.new(0, 0, 0)
      tl.Parent = bb
      bb.Parent = PG
      e = { gui = bb, label = tl }
      ESP.active[m] = e
    end
    e.gui.Adornee = v.root
    local off = config.labelPosition == "Below" and Vector3.new(0, -3, 0)
      or config.labelPosition == "Center" and Vector3.new(0, 0, 0)
      or Vector3.new(0, 3, 0)
    e.gui.StudsOffset = off
    e.label.Text = espLine(v)
    e.label.TextColor3 = v.color
  end
  -- ESP.active is keyed by model instance: `#` on a dictionary is undefined
  -- and reported 0. Count properly for the settings-page readout.
  local n = 0
  for _ in pairs(ESP.active) do n = n + 1 end
  ESP.count = n
end

-- ============================================================
-- ENTRY POINT
-- ============================================================
local phoneOpen = false
local OPEN_X = UDim2.new(1, -20, 0.5, 0)
local HIDDEN_X = UDim2.new(1, 20 + phoneW, 0.5, 0)
local HIDDEN_SHADOW_OUTER = UDim2.new(1, -5 + phoneW + 20, 0.5, 12)
local HIDDEN_SHADOW_INNER = UDim2.new(1, -13 + phoneW + 20, 0.5, 6)
local OPEN_SHADOW_OUTER = UDim2.new(1, -5, 0.5, 12)
local OPEN_SHADOW_INNER = UDim2.new(1, -13, 0.5, 6)

phone.Position = HIDDEN_X
shadowOuter.Position = HIDDEN_SHADOW_OUTER
shadowInner.Position = HIDDEN_SHADOW_INNER
screenGui.Enabled = false

local function setPhoneOpen(open)
  phoneOpen = open
  if open then
    screenGui.Enabled = true
    phone.Position = HIDDEN_X
    shadowOuter.Position = HIDDEN_SHADOW_OUTER
    shadowInner.Position = HIDDEN_SHADOW_INNER
    TweenService:Create(phone, TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = OPEN_X }):Play()
    TweenService:Create(shadowOuter, TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = OPEN_SHADOW_OUTER }):Play()
    TweenService:Create(shadowInner, TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = OPEN_SHADOW_INNER }):Play()
    navigateTo(currentPage or "dashboard")
  else
    TweenService:Create(phone, TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.In), { Position = HIDDEN_X }):Play()
    TweenService:Create(shadowOuter, TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.In), { Position = HIDDEN_SHADOW_OUTER }):Play()
    TweenService:Create(shadowInner, TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.In), { Position = HIDDEN_SHADOW_INNER }):Play()
    task.delay(0.25, function()
      if not phoneOpen then screenGui.Enabled = false end
    end)
  end
end

conn(UIS.InputBegan, function(input, gp)
  if gp then return end
  if input.KeyCode == TOGGLE_KEY then
    setPhoneOpen(not phoneOpen)
  end
end)

-- Initial data pass so the first open has fresh cache.
pcall(refreshData)
navigateTo("dashboard")

-- Scan loop. The full Workspace:GetDescendants() scan is the most expensive
-- operation in the script; it was running every 0.5s and reading the whole
-- map. Split it: heavy scan on a slow cadence, cheap ESP reconcile fast.
local SCAN_MIN_INTERVAL = 2.0
task.spawn(function()
  local lastScan = 0
  while not SHUTDOWN do
    local now = tick()
    if now - lastScan >= math.max(SCAN_MIN_INTERVAL, config.interval or 1) then
      lastScan = now
      local ok = pcall(refreshData)
      if ok and dashboardRefs.pulse and dashboardRefs.pulse.Parent then
        dashboardRefs.pulse.Text = "LIVE · " .. #vehiclesCache .. " VEHICLES · " .. #garageCache .. " GARAGE"
      end
    end
    pcall(updateESP)
    task.wait(0.3)
  end
end)

-- Respawn: re-warm cache once the new character has a root.
conn(LP.CharacterAdded, function(char)
  char:WaitForChild("HumanoidRootPart", 10)
  task.wait(1)
  if not SHUTDOWN then pcall(refreshData) end
end)

-- Cleanup on unload / re-execution. (The original only disconnected an
-- _G variable this script never set, so nothing ever unloaded and
-- re-executing stacked duplicate loops — a major FPS drain.)
_G.ZENX_PHONE_UNLOAD = function()
  SHUTDOWN = true
  for _, c in ipairs(CONNS) do
    pcall(function() c:Disconnect() end)
  end
  table.clear(CONNS)
  pcall(clearESP)
  pcall(function() screenGui:Destroy() end)
  _G.ZENX_PHONE_UNLOAD = nil
end
