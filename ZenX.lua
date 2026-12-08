-- ZENX Vehicle Intelligence — WindUI build
-- file: zenx_windui.lua | game: Junk Mechanics | target: Roblox client (executor / LocalScript)
-- local-only. no RemoteEvents, no server calls, no state writes.
-- UI library: WindUI by Footagesus — https://github.com/Footagesus/WindUI

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local WindUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua"))()

-- ============================================================
-- DATA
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

local SAMPLE = {
  {id=1,name="Rusted Falcon",tier=3,price=125000,sell=150000,weight=0.450,distance=124,status="PARKED",buyability="Available listing",junkyard=true,garage="Bay 01",value=150000,condition="Good",slots=8,missing=1,worn=2},
  {id=2,name="Copperhead GT",tier=4,price=85000,sell=115000,weight=0.620,distance=86,status="AVAILABLE",buyability="No blocker detected in sample",junkyard=true,garage="Bay 02",value=115000,condition="Fair",slots=10,missing=2,worn=1},
  {id=3,name="Dust Runner",tier=2,price=42000,sell=51000,weight=0.390,distance=210,status="MOVING",buyability="Movement state; availability uncertain",junkyard=true,garage="Bay 03",value=51000,condition="Worn",slots=6,missing=0,worn=4},
  {id=4,name="Iron Comet",tier=5,price=210000,sell=285000,weight=0.810,distance=340,status="OCCUPIED",buyability="Occupied; not currently available",junkyard=true,garage="Bay 04",value=285000,condition="Excellent",slots=12,missing=0,worn=1},
  {id=5,name="Blue Wrecker",tier=1,price=18000,sell=24000,weight=0.280,distance=54,status="UNKNOWN",buyability="Availability not confirmed",junkyard=false,garage="Bay 05",value=24000,condition="Fair",slots=5,missing=2,worn=2},
  {id=6,name="Night Hauler",tier=3,price=97000,sell=126000,weight=0.570,distance=172,status="SETTLING",buyability="State transition; recheck later",junkyard=true,garage="Bay 06",value=126000,condition="Good",slots=9,missing=1,worn=1},
}

local CAPABILITIES = {
  {"Vehicle Data","available"},{"Vehicle Pricing","partial"},{"Vehicle Weights","available"},
  {"Garage Data","partial"},{"Net Worth Analytics","partial"},{"Profile Information","unavailable"},
}

local DEALS = {}
for _, v in ipairs(SAMPLE) do
  if v.junkyard then
    local d = {}
    for k, val in pairs(v) do d[k] = val end
    d.profit = v.sell - v.price
    d.margin = (v.sell - v.price) / v.price * 100
    table.insert(DEALS, d)
  end
end

-- ============================================================
-- DEFAULTS + PERSISTENCE
-- ============================================================
local DEFAULTS = {
  theme = "Dark", compact = false, animations = true, blur = true, notifications = true,
  scale = 100, transparency = 55,
  espEnabled = true, highlight = true, billboard = true, buyableOnly = false,
  junkyardOnly = true, maxDistance = 500, maxLabels = 20, interval = 1.0,
  labelPosition = "Above", tierVisibility = {true,true,true,true,true},
  fields = {name=true,tier=true,price=true,weight=true,distance=true,reason=false,sell=true,profit=true},
}

local config = {}
for k, v in pairs(DEFAULTS) do
  if type(v) == "table" then
    local copy = {}
    for kk, vv in pairs(v) do copy[kk] = vv end
    config[k] = copy
  else
    config[k] = v
  end
end

local CONFIG_FILE = "zenx_windui_config.json"
local canWrite = type(writefile) == "function" and type(readfile) == "function"

local function saveConfig()
  if canWrite then
    pcall(function() writefile(CONFIG_FILE, HttpService:JSONEncode(config)) end)
  end
  WindUI:Notify({Title="Configuration saved", Content="Stored locally", Icon="check", Duration=4})
end

local function restoreConfig()
  if not canWrite then
    WindUI:Notify({Title="Restore unavailable", Content="No filesystem access", Icon="alert-circle", Duration=4})
    return
  end
  local ok, raw = pcall(readfile, CONFIG_FILE)
  if not ok or not raw then
    WindUI:Notify({Title="Restore unavailable", Content="No saved configuration", Icon="alert-circle", Duration=4})
    return
  end
  local decoded
  local ok2 = pcall(function() decoded = HttpService:JSONDecode(raw) end)
  if not ok2 or type(decoded) ~= "table" then
    WindUI:Notify({Title="Restore failed", Content="Saved file is invalid", Icon="alert-circle", Duration=4})
    return
  end
  for k, v in pairs(DEFAULTS) do
    if decoded[k] ~= nil then
      if type(v) == "table" and type(decoded[k]) == "table" then
        for kk in pairs(v) do
          if decoded[k][kk] ~= nil then config[k][kk] = decoded[k][kk] end
        end
      else
        config[k] = decoded[k]
      end
    end
  end
  WindUI:Notify({Title="Configuration restored", Content="Preferences loaded", Icon="refresh-cw", Duration=4})
end

local function resetConfig()
  for k, v in pairs(DEFAULTS) do
    if type(v) == "table" then
      local copy = {}
      for kk, vv in pairs(v) do copy[kk] = vv end
      config[k] = copy
    else
      config[k] = v
    end
  end
  WindUI:Notify({Title="Defaults restored", Content="Save to keep these settings", Icon="rotate-ccw", Duration=4})
end

-- ============================================================
-- HELPERS
-- ============================================================
local function money(n)
  local s = tostring(math.floor(tonumber(n) + 0.5))
  local out, c = "", 0
  for i = #s, 1, -1 do
    out = s:sub(i, i) .. out
    c = c + 1
    if c % 3 == 0 and i > 1 then out = "," .. out end
  end
  return "$" .. out
end

local function pct(n)
  local s = string.format("%.2f", n * 100)
  s = s:gsub("0+$", ""):gsub("%.$", "")
  return s .. "%"
end

local function findVehicle(id)
  for _, v in ipairs(SAMPLE) do if v.id == id then return v end end
  return nil
end

local function destroy(obj)
  if obj and obj.Destroy then pcall(function() obj:Destroy() end) end
end

local function applyTheme()
  pcall(function() WindUI:SetTheme(config.theme) end)
  pcall(function() Window:SetUIScale(config.scale / 100) end)
end

-- ============================================================
-- WINDOW
-- ============================================================
local Window = WindUI:CreateWindow({
  Title = "ZENX — Vehicle Intelligence",
  Author = "ZENX · local intel",
  Folder = "zenx",
  Icon = "solar:car-bold-duotone",
  Theme = "Dark",
  Size = UDim2.fromOffset(760, 620),
  NewElements = true,
  HideSearchBar = false,
  OpenButton = {
    Title = "Open ZENX",
    Enabled = true,
    Draggable = true,
    OnlyMobile = false,
    Scale = 0.5,
    CornerRadius = UDim.new(1, 0),
    StrokeThickness = 2,
    Color = ColorSequence.new(Color3.fromHex("#168bff"), Color3.fromHex("#39d9ff")),
  },
  Topbar = { Height = 44, ButtonsType = "Mac" },
})

Window:Tag({Title = "LOCAL · SAMPLE DATA", Icon = "shield", Color = Color3.fromHex("#102b49"), Border = true})

-- ============================================================
-- TABS
-- ============================================================
local DashboardTab = Window:Tab({Title="Dashboard", Icon="solar:home-2-bold"})
local VehiclesTab  = Window:Tab({Title="Vehicles",  Icon="solar:map-point-bold"})
local DealsTab     = Window:Tab({Title="Deals",     Icon="solar:tag-bold"})
local GarageTab    = Window:Tab({Title="Garage",    Icon="solar:garage-bold"})
local ESPTab       = Window:Tab({Title="ESP",       Icon="solar:eye-bold"})
local SettingsTab  = Window:Tab({Title="Settings",  Icon="solar:settings-bold"})

-- ============================================================
-- SHARED PREVIEW BUILDER
-- ============================================================
local function previewText()
  local v = SAMPLE[1]
  local parts = {}
  local f = config.fields
  if f.name then
    local head = v.name
    if f.tier then head = head .. " · TIER " .. v.tier end
    table.insert(parts, head)
  end
  local line = {}
  if f.price then table.insert(line, money(v.price)) end
  if f.weight then table.insert(line, "W:" .. string.format("%.3f", v.weight)) end
  if #line > 0 then table.insert(parts, table.concat(line, " · ")) end
  line = {}
  if f.distance then table.insert(line, v.distance .. "m") end
  table.insert(line, v.status)
  table.insert(parts, table.concat(line, " · "))
  line = {}
  if f.sell then table.insert(line, "EST. SELL: " .. money(v.sell)) end
  if f.profit then table.insert(line, "PROFIT: +" .. money(v.sell - v.price)) end
  if f.reason then table.insert(line, v.buyability) end
  if #line > 0 then table.insert(parts, table.concat(line, " · ")) end
  return table.concat(parts, "\n")
end

-- ============================================================
-- DASHBOARD
-- ============================================================
local dashStats = DashboardTab:Group({})
dashStats:Paragraph({Title="Player balance", Desc="$245K\nSample profile value"})
dashStats:Space()
dashStats:Paragraph({Title="Estimated net worth", Desc="$1.42M\nIllustrative estimate"})
dashStats:Space()
dashStats:Paragraph({Title="Tracked vehicles", Desc="06\nDemo tracker entries"})
dashStats:Space()
dashStats:Paragraph({Title="Available deals", Desc="03\nSample candidates"})

local dashTracker = DashboardTab:Section({Title="Vehicle tracker", Opened=true})
for i = 1, 3 do
  local v = SAMPLE[i]
  dashTracker:Paragraph({
    Title = v.name .. " · T" .. v.tier,
    Desc = money(v.price) .. " · W:" .. string.format("%.3f", v.weight) .. " · " .. v.distance .. "m\n" .. v.status .. " · " .. (v.junkyard and "JUNKYARD" or "TRACKED"),
    Buttons = {{
      Title = "Details", Icon = "arrow-up-right",
      Callback = function()
        WindUI:Popup({
          Title = v.name .. " · Vehicle details",
          Icon = "car",
          Content = "Tier " .. v.tier .. " · " .. v.status .. " · " .. v.distance .. "m away\n\n"
            .. "Estimated price: " .. money(v.price) .. "\n"
            .. "Estimated selling value: " .. money(v.sell) .. "\n"
            .. "Weight: " .. string.format("%.3f", v.weight) .. "\n"
            .. "Buyability: " .. v.buyability .. "\n"
            .. "Garage location: " .. v.garage .. "\n\n"
            .. "Demonstration data, not verified game state.",
          Buttons = {{Title="Close", Variant="Tertiary"}},
        })
      end,
    }},
  })
  if i < 3 then dashTracker:Space() end
end

local dashCaps = DashboardTab:Section({Title="System capabilities", Opened=true})
for _, c in ipairs(CAPABILITIES) do
  dashCaps:Paragraph({Title=c[1], Desc=c[2]:upper()})
end

local dashESP = DashboardTab:Section({Title="ESP control center", Opened=true})
dashESP:Toggle({
  Title = "Vehicle ESP", Desc = "Preview label configuration",
  Value = config.espEnabled,
  Callback = function(v) config.espEnabled = v end,
})
dashESP:Space()
dashESP:Paragraph({Title="Current preview", Desc=previewText()})

DashboardTab:Section({Title="Analytics snapshot", Opened=true}):Paragraph({
  Title = "Estimated garage value",
  Desc = "M 30%  T 38%  W 36%  T 50%  F 61%  S 68%  S 82%\nIllustrative only",
})

-- ============================================================
-- VEHICLES TAB
-- ============================================================
local vehicleSearch = ""
local vehicleStatus = "all"
local vehicleSort = "distance"
local vehicleResultsSection
local targetPreviewSection

local function renderVehicles()
  destroy(vehicleResultsSection)
  destroy(targetPreviewSection)

  local q = vehicleSearch:lower()
  local list = {}
  for _, v in ipairs(SAMPLE) do
    local nameMatch = v.name:lower():find(q, 1, true) ~= nil
    local tierMatch = tostring(v.tier):find(q, 1, true) ~= nil
    if (q == "" or nameMatch or tierMatch) and (vehicleStatus == "all" or v.status == vehicleStatus) then
      table.insert(list, v)
    end
  end

  if vehicleSort == "distance" then
    table.sort(list, function(a,b) return a.distance < b.distance end)
  elseif vehicleSort == "tier" then
    table.sort(list, function(a,b) return a.tier > b.tier end)
  else
    table.sort(list, function(a,b) return a.name < b.name end)
  end

  vehicleResultsSection = VehiclesTab:Section({Title="Results · " .. #list .. " vehicles", Opened=true})
  if #list == 0 then
    vehicleResultsSection:Paragraph({Title="No matching vehicles", Desc="Adjust search or filters."})
  else
    for i, v in ipairs(list) do
      vehicleResultsSection:Paragraph({
        Title = v.name .. " · T" .. v.tier,
        Desc = money(v.price) .. " · " .. v.distance .. "m · " .. v.status,
        Buttons = {{
          Title = "Inspect", Icon = "search",
          Callback = function()
            destroy(targetPreviewSection)
            targetPreviewSection = VehiclesTab:Section({Title="Target preview · " .. v.name, Opened=true})
            targetPreviewSection:Paragraph({
              Title = "TARGET SELECTED · T" .. v.tier,
              Desc = v.distance .. "m · " .. v.status .. "\nDestination estimate: " .. v.distance .. "m away\nMovement status: Not requested\n\nPreview only. No character movement or teleport request is sent.",
            })
            if config.notifications then
              WindUI:Notify({Title="Target selected", Content=v.name .. " · local preview only", Icon="map-pin", Duration=3})
            end
          end,
        }},
      })
      if i < #list then vehicleResultsSection:Space() end
    end
  end
end

VehiclesTab:Input({
  Title = "Search vehicle", Placeholder = "Name or tier...",
  Callback = function(v) vehicleSearch = v or ""; renderVehicles() end,
})
VehiclesTab:Space()
VehiclesTab:Dropdown({
  Title = "Status", Values = {"all","AVAILABLE","OCCUPIED","MOVING","PARKED","UNKNOWN","SETTLING"},
  Value = "all",
  Callback = function(v) vehicleStatus = v; renderVehicles() end,
})
VehiclesTab:Space()
VehiclesTab:Dropdown({
  Title = "Sort", Values = {"distance","name","tier"}, Value = "distance",
  Callback = function(v) vehicleSort = v; renderVehicles() end,
})
VehiclesTab:Space()

renderVehicles()

-- ============================================================
-- DEALS TAB
-- ============================================================
local dealSort = "profit"
local dealTier = "all"
local dealAvailability = "all"
local dealSearch = ""
local dealResultsSection
local dealFeaturedSection
local dealStatsGroup

local function renderDeals()
  destroy(dealResultsSection)
  destroy(dealFeaturedSection)
  destroy(dealStatsGroup)

  local available = {}
  for _, d in ipairs(DEALS) do
    if d.status == "AVAILABLE" or d.status == "PARKED" then table.insert(available, d) end
  end
  local totalProfit, bestMargin = 0, 0
  for _, d in ipairs(available) do
    totalProfit = totalProfit + d.profit
    if d.margin > bestMargin then bestMargin = d.margin end
  end

  dealStatsGroup = DealsTab:Group({})
  dealStatsGroup:Paragraph({Title="Candidates", Desc=tostring(#DEALS) .. "\nJunkyard sample"})
  dealStatsGroup:Space()
  dealStatsGroup:Paragraph({Title="Available", Desc=tostring(#available) .. "\nParked / available"})
  dealStatsGroup:Space()
  dealStatsGroup:Paragraph({Title="Est. total profit", Desc=money(totalProfit) .. "\nAvailable sample only"})
  dealStatsGroup:Space()
  dealStatsGroup:Paragraph({Title="Best margin", Desc=string.format("%.1f%%", bestMargin) .. "\nIllustrative margin"})

  local featured = available[1]
  for _, d in ipairs(available) do if d.profit > featured.profit then featured = d end end
  if not featured then featured = DEALS[1] end

  dealFeaturedSection = DealsTab:Section({Title="Featured opportunity", Opened=true})
  dealFeaturedSection:Paragraph({
    Title = featured.name .. " · T" .. featured.tier,
    Desc = "Buy " .. money(featured.price) .. " · Sell " .. money(featured.sell) .. "\n"
      .. "+" .. money(featured.profit) .. " estimated · +" .. string.format("%.2f%%", featured.margin)
      .. "\nIllustrative comparison only. Excludes fees, repairs and market variation.",
  })

  local list = {}
  for _, d in ipairs(DEALS) do
    local tierOk = dealTier == "all" or d.tier == tonumber(dealTier)
    local availOk = dealAvailability == "all" or d.status == dealAvailability
    local searchOk = dealSearch == "" or d.name:lower():find(dealSearch:lower(), 1, true) ~= nil
    if tierOk and availOk and searchOk then table.insert(list, d) end
  end
  if dealSort == "profit" then
    table.sort(list, function(a,b) return a.profit > b.profit end)
  elseif dealSort == "margin" then
    table.sort(list, function(a,b) return a.margin > b.margin end)
  elseif dealSort == "tier" then
    table.sort(list, function(a,b) return a.tier > b.tier end)
  elseif dealSort == "price" then
    table.sort(list, function(a,b) return a.price < b.price end)
  else
    table.sort(list, function(a,b) return a.distance < b.distance end)
  end

  dealResultsSection = DealsTab:Section({Title="Junkyard candidates · " .. #list .. " matches", Opened=true})
  if #list == 0 then
    dealResultsSection:Paragraph({Title="No deals match", Desc="Adjust filters."})
  else
    for i, d in ipairs(list) do
      dealResultsSection:Paragraph({
        Title = d.name .. " · T" .. d.tier,
        Desc = "Junkyard price: " .. money(d.price) .. "\n"
          .. "Estimated selling value: " .. money(d.sell) .. "\n"
          .. "Estimated profit: +" .. money(d.profit) .. " · Margin +" .. string.format("%.2f%%", d.margin) .. "\n"
          .. d.buyability,
        Buttons = {{
          Title = "Inspect", Icon = "tag",
          Callback = function()
            WindUI:Popup({
              Title = d.name .. " · Deal details",
              Icon = "tag",
              Content = "Tier " .. d.tier .. " · " .. d.status .. " · " .. d.distance .. "m\n\n"
                .. "Junkyard price: " .. money(d.price) .. "\n"
                .. "Estimated selling value: " .. money(d.sell) .. "\n"
                .. "Estimated profit: +" .. money(d.profit) .. "\n"
                .. "Margin: +" .. string.format("%.2f%%", d.margin) .. "\n\n"
                .. d.buyability,
              Buttons = {{Title="Close", Variant="Tertiary"}},
            })
          end,
        }},
      })
      if i < #list then dealResultsSection:Space() end
    end
  end
end

DealsTab:Dropdown({
  Title = "Sort", Values = {"profit","margin","tier","price","distance"}, Value = "profit",
  Callback = function(v) dealSort = v; renderDeals() end,
})
DealsTab:Space()
DealsTab:Dropdown({
  Title = "Tier", Values = {"all","1","2","3","4","5"}, Value = "all",
  Callback = function(v) dealTier = v; renderDeals() end,
})
DealsTab:Space()
DealsTab:Dropdown({
  Title = "Availability", Values = {"all","AVAILABLE","OCCUPIED"}, Value = "all",
  Callback = function(v) dealAvailability = v; renderDeals() end,
})
DealsTab:Space()
DealsTab:Input({
  Title = "Search deals", Placeholder = "Search deals...",
  Callback = function(v) dealSearch = v or ""; renderDeals() end,
})
DealsTab:Space()

renderDeals()

-- ============================================================
-- GARAGE TAB
-- ============================================================
local garageSearch = ""
local garageTier = "all"
local garageSort = "value"
local garageStatsGroup
local garageListSection

local function renderGarage()
  destroy(garageStatsGroup)
  destroy(garageListSection)

  local total = 0
  for _, v in ipairs(SAMPLE) do total = total + v.value end

  garageStatsGroup = GarageTab:Group({})
  garageStatsGroup:Paragraph({Title="Stored vehicles", Desc="06\nDemo inventory"})
  garageStatsGroup:Space()
  garageStatsGroup:Paragraph({Title="Estimated value", Desc=money(total) .. "\nSample valuation"})
  garageStatsGroup:Space()
  garageStatsGroup:Paragraph({Title="Capacity", Desc="06 / 10\nIllustrative slots"})
  garageStatsGroup:Space()
  garageStatsGroup:Paragraph({Title="Free slots", Desc="04\nSample capacity"})

  local list = {}
  for _, v in ipairs(SAMPLE) do
    local tierOk = garageTier == "all" or v.tier == tonumber(garageTier)
    local searchOk = garageSearch == "" or v.name:lower():find(garageSearch:lower(), 1, true) ~= nil or v.garage:lower():find(garageSearch:lower(), 1, true) ~= nil
    if tierOk and searchOk then table.insert(list, v) end
  end
  if garageSort == "value" then
    table.sort(list, function(a,b) return a.value > b.value end)
  elseif garageSort == "tier" then
    table.sort(list, function(a,b) return a.tier > b.tier end)
  else
    table.sort(list, function(a,b) return a.name < b.name end)
  end

  garageListSection = GarageTab:Section({Title="Stored vehicles · " .. #list, Opened=true})
  if #list == 0 then
    garageListSection:Paragraph({Title="No inventory matches", Desc="Adjust search or filters."})
  else
    for i, v in ipairs(list) do
      garageListSection:Paragraph({
        Title = v.name .. " · T" .. v.tier,
        Desc = v.garage .. " · " .. v.condition .. "\n" .. money(v.value) .. " · " .. v.slots .. " part slots\nMissing " .. v.missing .. " · Worn " .. v.worn,
        Buttons = {{
          Title = "Details", Icon = "arrow-up-right",
          Callback = function()
            WindUI:Popup({
              Title = v.name .. " · Garage details",
              Icon = "garage",
              Content = "Tier " .. v.tier .. " · " .. v.garage .. "\n\n"
                .. "Condition: " .. v.condition .. "\n"
                .. "Installed part slots: " .. (v.slots - v.missing) .. " / " .. v.slots .. "\n"
                .. "Missing parts: " .. v.missing .. "\n"
                .. "Worn parts: " .. v.worn .. "\n"
                .. "Estimated value: " .. money(v.value) .. "\n\n"
                .. "No actual part inventory or condition data is connected. Values are fictional examples.",
              Buttons = {{Title="Close", Variant="Tertiary"}},
            })
          end,
        }},
      })
      if i < #list then garageListSection:Space() end
    end
  end

  local counts = {}
  for t = 1, 5 do counts[t] = 0 end
  for _, v in ipairs(SAMPLE) do counts[v.tier] = counts[v.tier] + 1 end
  GarageTab:Section({Title="Inventory distribution", Opened=true}):Paragraph({
    Title = "Tier spread",
    Desc = "T1 " .. counts[1] .. "  ·  T2 " .. counts[2] .. "  ·  T3 " .. counts[3] .. "  ·  T4 " .. counts[4] .. "  ·  T5 " .. counts[5],
  })

  GarageTab:Section({Title="Session telemetry", Opened=true}):Paragraph({
    Title = "Hub-local sample",
    Desc = "Starting balance: $220,000\nCurrent balance: $245,000\nMoney earned: $35,000\nMoney spent: $10,000\n"
      .. "Vehicles purchased: 2\nVehicles sold: 1\nRepairs / wheels / paint: 3 / 4 / 1\n"
      .. "Last vehicle: Copperhead GT\nLast profit: +$12,000\nBest profit: +$30,000\n"
      .. "Completed cycles: 4\nErrors: 0",
  })
end

GarageTab:Input({
  Title = "Search garage", Placeholder = "Name or bay...",
  Callback = function(v) garageSearch = v or ""; renderGarage() end,
})
GarageTab:Space()
GarageTab:Dropdown({
  Title = "Tier", Values = {"all","1","2","3","4","5"}, Value = "all",
  Callback = function(v) garageTier = v; renderGarage() end,
})
GarageTab:Space()
GarageTab:Dropdown({
  Title = "Sort", Values = {"value","name","tier"}, Value = "value",
  Callback = function(v) garageSort = v; renderGarage() end,
})
GarageTab:Space()

renderGarage()

-- ============================================================
-- ESP TAB
-- ============================================================
local espPreviewSection

local function renderESPPreview()
  destroy(espPreviewSection)
  espPreviewSection = ESPTab:Section({Title="Live label preview", Opened=true})
  espPreviewSection:Paragraph({Title="Preview", Desc=previewText()})
end

local espMaster = ESPTab:Section({Title="Master", Opened=true})
espMaster:Toggle({
  Title = "Vehicle ESP", Desc = "Local visualization preference",
  Value = config.espEnabled,
  Callback = function(v) config.espEnabled = v end,
})
espMaster:Toggle({
  Title = "Vehicle highlight", Value = config.highlight,
  Callback = function(v) config.highlight = v end,
})
espMaster:Toggle({
  Title = "Billboard labels", Value = config.billboard,
  Callback = function(v) config.billboard = v end,
})

local espDisplay = ESPTab:Section({Title="Display behavior", Opened=true})
espDisplay:Toggle({
  Title = "Buyable vehicle filter", Value = config.buyableOnly,
  Callback = function(v) config.buyableOnly = v end,
})
espDisplay:Slider({
  Title = "Max distance", Step = 50, IsTooltip = true,
  Value = {Min=50, Max=2000, Default=config.maxDistance},
  Callback = function(v) config.maxDistance = v end,
})
espDisplay:Slider({
  Title = "Maximum labels", Step = 1, IsTooltip = true,
  Value = {Min=1, Max=50, Default=config.maxLabels},
  Callback = function(v) config.maxLabels = v end,
})
espDisplay:Slider({
  Title = "Update interval", Step = 0.2, IsTooltip = true,
  Value = {Min=0.2, Max=5, Default=config.interval},
  Callback = function(v) config.interval = v end,
})
espDisplay:Dropdown({
  Title = "Label position", Values = {"Above","Below","Center"}, Value = config.labelPosition,
  Callback = function(v) config.labelPosition = v; renderESPPreview() end,
})

local espFilters = ESPTab:Section({Title="Detection filters", Opened=true})
espFilters:Toggle({
  Title = "Junkyard detection", Desc = "Restrict preview to junkyard candidates",
  Value = config.junkyardOnly,
  Callback = function(v) config.junkyardOnly = v end,
})

local espTiers = ESPTab:Section({Title="Visible tiers", Opened=true})
for i = 1, 5 do
  espTiers:Toggle({
    Title = "Tier " .. i, Value = config.tierVisibility[i],
    Callback = function(v) config.tierVisibility[i] = v end,
  })
end

local espFields = ESPTab:Section({Title="Label information", Opened=true})
local fieldLabels = {
  {name="Vehicle name", key="name"},
  {name="Tier", key="tier"},
  {name="Price", key="price"},
  {name="Weight", key="weight"},
  {name="Distance", key="distance"},
  {name="Buyability reason", key="reason"},
  {name="Estimated selling value", key="sell"},
  {name="Profit percentage", key="profit"},
}
for _, f in ipairs(fieldLabels) do
  espFields:Toggle({
    Title = f.name, Value = config.fields[f.key],
    Callback = function(v) config.fields[f.key] = v; renderESPPreview() end,
  })
end

renderESPPreview()

-- ============================================================
-- SETTINGS TAB
-- ============================================================
local settingsSections = {}

local function renderSettings()
  for _, s in ipairs(settingsSections) do destroy(s) end
  settingsSections = {}

  local themesSection = SettingsTab:Section({Title="Accent presets", Opened=true})
  table.insert(settingsSections, themesSection)
  themesSection:Dropdown({
    Title = "Theme", Values = {"Dark","Light","Amber","Rose","Emerald","Ocean","Crimson","Nebula"},
    Value = config.theme,
    Callback = function(v)
      config.theme = v
      applyTheme()
      if config.notifications then
        WindUI:Notify({Title="Theme changed", Content=v .. " accent applied", Icon="palette", Duration=3})
      end
    end,
  })

  local interfaceSection = SettingsTab:Section({Title="Interface preferences", Opened=true})
  table.insert(settingsSections, interfaceSection)
  interfaceSection:Toggle({Title="Compact mode", Value=config.compact, Callback=function(v) config.compact=v end})
  interfaceSection:Toggle({Title="Animations", Value=config.animations, Callback=function(v) config.animations=v end})
  interfaceSection:Toggle({Title="Blur effects", Value=config.blur, Callback=function(v) config.blur=v end})
  interfaceSection:Toggle({Title="Notifications", Value=config.notifications, Callback=function(v) config.notifications=v end})
  interfaceSection:Slider({
    Title="UI scaling", Step=5, IsTooltip=true,
    Value={Min=85, Max=110, Default=config.scale},
    Callback=function(v) config.scale=v; pcall(function() Window:SetUIScale(v/100) end) end,
  })
  interfaceSection:Slider({
    Title="Panel transparency", Step=5, IsTooltip=true,
    Value={Min=20, Max=85, Default=config.transparency},
    Callback=function(v) config.transparency=v end,
  })

  local espPrefs = SettingsTab:Section({Title="ESP preferences", Opened=true})
  table.insert(settingsSections, espPrefs)
  espPrefs:Slider({
    Title="Max distance", Step=50, IsTooltip=true,
    Value={Min=50, Max=2000, Default=config.maxDistance},
    Callback=function(v) config.maxDistance=v end,
  })
  espPrefs:Slider({
    Title="Update interval", Step=0.2, IsTooltip=true,
    Value={Min=0.2, Max=5, Default=config.interval},
    Callback=function(v) config.interval=v end,
  })
  espPrefs:Slider({
    Title="Max labels", Step=1, IsTooltip=true,
    Value={Min=1, Max=50, Default=config.maxLabels},
    Callback=function(v) config.maxLabels=v end,
  })
  espPrefs:Dropdown({
    Title="Label position", Values={"Above","Below","Center"}, Value=config.labelPosition,
    Callback=function(v) config.labelPosition=v end,
  })
  espPrefs:Toggle({Title="Highlight visibility", Value=config.highlight, Callback=function(v) config.highlight=v end})

  local configSection = SettingsTab:Section({Title="Configuration management", Opened=true})
  table.insert(settingsSections, configSection)
  configSection:Paragraph({
    Title = "Configuration status",
    Desc = canWrite and "Filesystem available · " .. CONFIG_FILE or "In-memory only · filesystem unavailable",
  })
  configSection:Button({Title="Save configuration", Icon="save", Justify="Center", Callback=saveConfig})
  configSection:Button({Title="Restore saved configuration", Icon="refresh-cw", Justify="Center", Callback=function()
    restoreConfig()
    renderSettings()
  end})
  configSection:Button({Title="Reset to defaults", Icon="rotate-ccw", Justify="Center", Callback=function()
    resetConfig()
    renderSettings()
  end})

  local aboutSection = SettingsTab:Section({Title="About", Opened=true})
  table.insert(settingsSections, aboutSection)
  aboutSection:Paragraph({
    Title = "ZENX prototype",
    Desc = "Read-only game information model. No remote calls, transactions, or character movement are implemented. All game values are illustrative sample data.",
  })
end

renderSettings()

-- ============================================================
-- BOOT
-- ============================================================
applyTheme()

WindUI:Notify({
  Title = "ZENX loaded",
  Content = "Vehicle intelligence interface · local sample data",
  Icon = "car",
  Duration = 5,
})
