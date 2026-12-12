--[=[
================================================================================
 ZENX — YARD OPS CONSOLE  ·  v3.0.0
 Game: [UPD] Junk Mechanics · PlaceId 70435795041539
================================================================================
 SINGLE-FILE EXECUTOR SCRIPT (client-side only, authorized game interfaces).
 Complete UI redesign: new visual identity ("Yard Ops" industrial console),
 new layout, new navigation, new component kit, new interaction patterns.
 Backend systems (profile replica, junk vehicle discovery, catalog, ESP,
 spawn alerts, teleport, config persistence) are preserved and integrated.

 WHAT IS REAL DATA vs WHAT IS NOT ACCESSIBLE (unchanged honesty contract):
 - Money / net worth / owned vehicles / owned garages / playtime / XP /
   cars sold -> read from the game's OWN ReplicaService profile replica,
   exactly like the game's own HUD (server-authoritative).
 - Net worth uses the game's own Analytics.Networth module when reachable.
 - Live junk vehicles come from the game's own CollectionService tag
   "JunkVehicle" (attributes VehicleName / JunkTier / JunkPrice / Grade /
   JunkSpawnId / JunkSpawnedAt). Junkyard names from the game's own
   Junkyards module. Catalog mirrors Shared.Data.Vehicles.Data (74 cars).
 - Spawn alerts are event-driven from tag signals (no polling, no fake
   data), deduped by JunkSpawnId; sound is the game's own T4/T5 spawn jingle.
 NOT ACCESSIBLE TO ANY CLIENT SCRIPT (displayed as UNAVAILABLE, never faked):
 - Lifetime money earned/spent totals (server analytics only)
 - Lifetime cars purchased (only CarsSold is replicated in Stats)
 - Historical net worth % change before this session

 TELEPORTS use the same movement available to the local character
 (PivotTo + velocity zeroing + delayed re-assertion, re-validated before
 each application) to stand next to a junkyard vehicle.

 CONFIG persistence uses writefile/readfile when the executor provides it
 (file: zct_config.json — compatible with v2.x saves); otherwise settings
 are session-only and the footer says so. All config writes go through a
 schema validator. Press P / RightShift to toggle, Escape hides,
 "Car Tracker" tool click toggles.

 v3.0 (this build) — UI rebuilt from scratch:
   * "Yard Ops" industrial console identity (graphite + signal accents,
     mono data readouts, bracket motifs, LED indicators)
   * sidebar replaced by a command bar + horizontal module tabs
   * lazy per-module pages updated IN PLACE (no rebuild churn)
   * single-owner world scanning (fixes v2.x double-scan heartbeat)
   * vehicle records refreshed on every scan; bounded spawn-ID dedup
   * cancellable task registry; owned-reference cleanup (no workspace
     descendant scans); ESP instances live in one owned FX folder
   * accent live-repaint (no full UI rebuild on accent change)

 v3.1 (THIS BUILD) — crash fix + Android-first + Glass direction:
   * FIX (boot crash): "Unable to assign property Color. Color3 expected,
     got nil" — Theme.bind resolved tokens from the wrong table; every
     bound color was nil, the first UIStroke assignment aborted HUD.build
     and the console never appeared. Tokens now resolve through a
     type-checked guard with a hard fallback, and every bound property
     write is pcall-guarded: a bad token warns, it can never crash a
     build. Each boot step is also individually pcall-wrapped now.
   * ANDROID-FIRST (primary target):
     - the console canvas SHRINKS on small screens (480-820px wide) instead
       of scaling a desktop window down to illegible text; render scale
       never drops below 0.8 automatically; uiScale remains a user pref
     - window dragging is clamped on-screen; rotation / resolution changes
       re-fit the console live (ViewportSize signal, debounced)
     - backdrop blur (BlurEffect = full-screen post pass) is auto-disabled
       on touch devices; glass look comes from layered translucency instead
     - 44px+ touch targets on toggles/sliders/dropdowns/chips/tabs, with
       press feedback (MouseEnter never fires on Android)
     - the on-screen keyboard lifts the console out of the way
     - spawn alerts/ticker avoid the Roblox mobile thumb/jump zone
     - compact topbar/footer when the canvas is narrow (portrait)
   * VISUAL: "Glass" — deep black + charcoal layers, silver hairlines and
     text, selective signal-orange accent, soft vertical gradients, larger
     radii, faint glow edge, non-blocking scrim behind the console.
================================================================================
]=]

-- Services -------------------------------------------------------------------
local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")
local UserInputService  = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local HttpService       = game:GetService("HttpService")
local Lighting          = game:GetService("Lighting")
local Workspace         = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
while LocalPlayer == nil do
  task.wait(0.05)
  LocalPlayer = Players.LocalPlayer
end
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui", 10)

-- Touch platform detection (Android phones/tablets via executor). Drives the
-- blur guard, keyboard lift, notification offsets and hint texts. Sizing is
-- driven by the live viewport, not by this flag, so touch-capable laptops only
-- lose the (expensive) blur effect — nothing else.
local IS_TOUCH = false
pcall(function()
  IS_TOUCH = UserInputService.TouchEnabled == true
end)

-- Environment guards ----------------------------------------------------------
local genv = _G
do
  local ok = pcall(function() genv = getgenv and getgenv() or _G end)
  if not ok then genv = _G end
end
local HAS_WRITEFILE = false
local HAS_READFILE  = false
pcall(function()
  if type(writefile) == "function" then HAS_WRITEFILE = true end
  if type(readfile) == "function"  then HAS_READFILE  = true end
end)

-- Reload / duplicate-instance protection ---------------------------------------
-- If a previous copy of this hub (any version sharing the same handshake key)
-- is alive, ask it to clean itself up first.
if type(genv.__ZENX_CAR_TRACKER_CLEANUP) == "function" then
  pcall(genv.__ZENX_CAR_TRACKER_CLEANUP)
  genv.__ZENX_CAR_TRACKER_CLEANUP = nil
  task.wait(0.1)
end
-- Destroy any leftover GUIs from both the new and the legacy v2.x names.
for _, guiName in ipairs({
  "ZENX_Console", "ZENX_Feed", "ZENX_Mini",
  "ZCT_Hub", "ZCT_Toasts", "ZCT_Notifs", "ZCT_Mini",
}) do
  pcall(function()
    local old = PlayerGui:FindFirstChild(guiName)
    if old then old:Destroy() end
  end)
end
pcall(function()
  for _, holder in ipairs({LocalPlayer:FindFirstChild("Backpack"), LocalPlayer.Character}) do
    if holder then
      local oldTool = holder:FindFirstChild("Car Tracker")
      if oldTool and oldTool:GetAttribute("ZCT_Marker") == true then
        oldTool:Destroy()
      end
    end
  end
end)

-- Namespace declarations --------------------------------------------------------
-- Backend services preserved from v2.x:
local Utils, Conf, Cat, Profile, LiveV = {}, {}, {}, {}, {}
local ESPSys, Notif = {}, {}
-- Presentation layer rebuilt for v3.0:
local Theme, Kit, HUD, Views, Main = {}, {}, {}, {}, {}

local VERSION     = "3.1.0"
local BUILD       = "Junk Mechanics · PlaceId 70435795041539"
local CONFIG_FILE = "zct_config.json"   -- same file as v2.x (settings migrate)

local CONNS = {}          -- every RBXScriptConnection, disconnected on cleanup
local LOOPS_STOP = false  -- set true by cleanup; scheduler exits
local alive = true

local function bind(conn)
  if conn then table.insert(CONNS, conn) end
  return conn
end

local function logErr(context, err)
  warn("[ZENX] " .. tostring(context) .. " -> " .. tostring(err))
end

--]] TASKS — cancellable delayed-work registry ------------------------------------
-- Every delayed callback goes through here so cleanup() can cancel pending work
-- (v2.x used raw task.delay, which kept running after unload).
local Tasks = { list = {}, seq = 0 }

function Tasks.delay(t, fn)
  Tasks.seq = Tasks.seq + 1
  table.insert(Tasks.list, { due = os.clock() + (t or 0), fn = fn, token = Tasks.seq })
  return Tasks.seq
end

function Tasks.cancel(token)
  for i = 1, #Tasks.list do
    if Tasks.list[i].token == token then Tasks.list[i].cancelled = true end
  end
end

function Tasks.pump()  -- called from the single heartbeat scheduler
  local now = os.clock()
  local i = 1
  while i <= #Tasks.list do
    local t = Tasks.list[i]
    if t.cancelled then
      table.remove(Tasks.list, i)
    elseif t.due <= now then
      table.remove(Tasks.list, i)
      if not t.cancelled then
        local ok, err = pcall(t.fn)
        if not ok then logErr("task", err) end
      end
    else
      i = i + 1
    end
  end
end

function Tasks.clear()
  for i = #Tasks.list, 1, -1 do Tasks.list[i].cancelled = true end
  Tasks.list = {}
end

--]] CONFIG — schema-validated persistence ----------------------------------------
local CONFIG_DEFAULT = {
  -- interface
  uiScale        = 1,
  accent         = "orange",  -- orange | violet | blue | cyan | emerald | crimson
  blurEnabled    = true,
  animations     = true,
  -- esp / visual tracking
  espGlobal      = true,
  espT1 = false, espT2 = false, espT3 = true, espT4 = true, espT5 = true,
  espShowName    = true,
  espShowTier    = true,
  espShowDist    = true,
  espShowPrice   = true,
  espShowLoc     = true,
  espHighlight   = true,
  espMaxDist     = 2000,
  espMaxLabels   = 30,
  espColorMode   = "tier",   -- tier | custom
  espCustomColor = "violet", -- violet | blue | green | red | gold | white
  espSortDist    = true,
  -- spawn alerts
  notifEnabled   = true,
  notifSound     = true,
  notifDuration  = 6,
  notifMax       = 4,
  notifPosition  = "Right", -- Right | Left
  notifT3 = true, notifT4 = true, notifT5 = true,
  -- jump (teleport) module
  teleMode       = "live",  -- live | catalog
  teleAvailable  = true,
  teleTier       = "all",   -- all | 1..5
  teleLocation   = "all",   -- all | junkyard display name
  teleSort       = "tier",  -- tier | name | price | pricelow | dist
  -- live board module
  liveSort       = "tier",  -- tier | name | price | pricelow | dist
  liveT1 = true, liveT2 = true, liveT3 = true, liveT4 = true, liveT5 = true,
}
local CONFIG = {}

-- Whitelist + type/range validation (fixes v2.x permissive merge).
Conf.SCHEMA = {
  uiScale        = { t = "number", min = 0.75, max = 1.25 },
  accent         = { t = "enum", list = { "orange", "violet", "blue", "cyan", "emerald", "crimson" } },
  blurEnabled    = { t = "boolean" },
  animations     = { t = "boolean" },
  espGlobal      = { t = "boolean" },
  espT1 = { t = "boolean" }, espT2 = { t = "boolean" }, espT3 = { t = "boolean" },
  espT4 = { t = "boolean" }, espT5 = { t = "boolean" },
  espShowName    = { t = "boolean" },
  espShowTier    = { t = "boolean" },
  espShowDist    = { t = "boolean" },
  espShowPrice   = { t = "boolean" },
  espShowLoc     = { t = "boolean" },
  espHighlight   = { t = "boolean" },
  espMaxDist     = { t = "number", min = 200, max = 5000 },
  espMaxLabels   = { t = "number", min = 5,   max = 100 },
  espColorMode   = { t = "enum", list = { "tier", "custom" } },
  espCustomColor = { t = "enum", list = { "violet", "blue", "green", "red", "gold", "white" } },
  espSortDist    = { t = "boolean" },
  notifEnabled   = { t = "boolean" },
  notifSound     = { t = "boolean" },
  notifDuration  = { t = "number", min = 2, max = 20 },
  notifMax       = { t = "number", min = 1, max = 10 },
  notifPosition  = { t = "enum", list = { "Right", "Left" } },
  notifT3 = { t = "boolean" }, notifT4 = { t = "boolean" }, notifT5 = { t = "boolean" },
  teleMode       = { t = "enum", list = { "live", "catalog" } },
  teleAvailable  = { t = "boolean" },
  teleTier       = { t = "enum", list = { "all", "1", "2", "3", "4", "5" } },
  teleLocation   = { t = "string", maxLen = 64 },
  teleSort       = { t = "enum", list = { "tier", "name", "price", "pricelow", "dist" } },
  liveSort       = { t = "enum", list = { "tier", "name", "price", "pricelow", "dist" } },
  liveT1 = { t = "boolean" }, liveT2 = { t = "boolean" }, liveT3 = { t = "boolean" },
  liveT4 = { t = "boolean" }, liveT5 = { t = "boolean" },
  pillX          = { t = "number", min = 0, max = 1 },  -- minimized badge position
  pillY          = { t = "number", min = 0, max = 1 },
}

-- Returns the validated value, or nil when the value does not match the schema.
function Conf.validate(key, value)
  -- v3.1: legacy v3.0 saves stored the accent as "amber" — remap once so old
  -- configs keep working with the retuned orange signal accent.
  if key == "accent" and value == "amber" then value = "orange" end
  local spec = Conf.SCHEMA[key]
  if not spec then return nil end
  if spec.t == "boolean" then
    if type(value) == "boolean" then return value end
    return nil
  elseif spec.t == "number" then
    local n = tonumber(value)
    if n == nil or n ~= n then return nil end
    if spec.min then n = math.max(spec.min, n) end
    if spec.max then n = math.min(spec.max, n) end
    return n
  elseif spec.t == "enum" then
    for i = 1, #spec.list do
      if value == spec.list[i] then return value end
    end
    return nil
  elseif spec.t == "string" then
    if type(value) ~= "string" then return nil end
    if #value > (spec.maxLen or 64) then value = value:sub(1, spec.maxLen or 64) end
    return value
  end
  return nil
end

Conf.LISTENERS = {}       -- key -> array of callbacks fired on Conf.set
local savePending = false

function Conf.fire(key, value)
  local list = Conf.LISTENERS[key]
  if list then
    for i = 1, #list do
      local ok, err = pcall(list[i], value)
      if not ok then logErr("conf listener " .. key, err) end
    end
  end
end

function Conf.listen(key, fn)
  if not Conf.LISTENERS[key] then Conf.LISTENERS[key] = {} end
  table.insert(Conf.LISTENERS[key], fn)
end

function Conf.saveNow()
  if not (HAS_WRITEFILE and HAS_READFILE) then return false end
  local ok = pcall(function()
    writefile(CONFIG_FILE, HttpService:JSONEncode(CONFIG))
  end)
  return ok
end

-- Debounced save (slider drags no longer hammer the disk like v2.x did).
function Conf.saveSoon()
  if not (HAS_WRITEFILE and HAS_READFILE) then return end
  if savePending then return end
  savePending = true
  Tasks.delay(0.8, function()
    savePending = false
    Conf.saveNow()
  end)
end

function Conf.load()
  CONFIG = Utils.shallowCopy(CONFIG_DEFAULT)
  if HAS_READFILE then
    pcall(function()
      local raw = readfile(CONFIG_FILE)
      local decoded = HttpService:JSONDecode(raw)
      if type(decoded) ~= "table" then return end
      for key, spec in pairs(Conf.SCHEMA) do
        -- schema whitelist: unknown or invalid persisted keys fall back to
        -- the built-in default for that key
        local v = Conf.validate(key, decoded[key])
        if v ~= nil then
          CONFIG[key] = v
        end
      end
    end)
  end
end

function Conf.reset()
  CONFIG = Utils.shallowCopy(CONFIG_DEFAULT)
  Conf.saveNow()
end

function Conf.set(key, value)
  local v = Conf.validate(key, value)
  if v == nil then return false end
  local changed = CONFIG[key] ~= v
  CONFIG[key] = v
  if changed then
    Conf.fire(key, v)
    Conf.saveSoon()
  end
  return true
end

function Conf.get(key)
  return CONFIG[key]
end

function Conf.persistStatus()
  if HAS_WRITEFILE and HAS_READFILE then return "SAVED TO FILE" end
  if HAS_READFILE then return "READ ONLY" end
  return "SESSION ONLY"
end

--]] UTILS — formatting helpers ----------------------------------------------------
function Utils.shallowCopy(t)
  local out = {}
  for k, v in pairs(t) do out[k] = v end
  return out
end

function Utils.norm(s)
  s = tostring(s or "")
  s = s:lower()
  s = s:gsub("%s+", "")
  s = s:gsub("[^%w]", "")
  return s
end

function Utils.fmtMoney(n)
  if type(n) ~= "number" then return "UNAVAILABLE" end
  local neg = n < 0
  n = math.floor(math.abs(n) + 0.5)
  local s = tostring(n)
  local out = s:reverse():gsub("(%d%d%d)", "%1,")
  out = out:reverse()
  if out:sub(1, 1) == "," then out = out:sub(2) end
  return (neg and "-$" or "$") .. out
end

function Utils.fmtNum(n)
  if type(n) ~= "number" then return "UNAVAILABLE" end
  local s = tostring(math.floor(n + 0.5))
  local out = s:reverse():gsub("(%d%d%d)", "%1,")
  out = out:reverse()
  if out:sub(1, 1) == "," then out = out:sub(2) end
  return out
end

function Utils.fmtPlaytime(seconds)
  if type(seconds) ~= "number" then return "UNAVAILABLE" end
  local h = math.floor(seconds / 3600)
  local m = math.floor((seconds % 3600) / 60)
  if h > 0 then return h .. "h " .. m .. "m" end
  return m .. "m"
end

-- 142 -> "142m" ; 1520 -> "1.52km" (v2.x rendered "1.5km" as "1.5k studs + m")
function Utils.fmtDist(d)
  if type(d) ~= "number" then return "?" end
  if d >= 1000 then return string.format("%.2fkm", d / 1000) end
  return tostring(math.floor(d)) .. "m"
end

function Utils.clockText()
  local ok, t = pcall(function() return os.date("%H:%M:%S") end)
  if ok and type(t) == "string" then return t end
  return "--:--:--"
end

-- Darken a Color3 by fraction f (0..1) for chip backgrounds.
function Utils.dim(c, f)
  return c:Lerp(Color3.new(0, 0, 0), f or 0.7)
end

function Utils.tierBg(c)
  return c:Lerp(Color3.fromRGB(16, 17, 20), 0.78)
end

--]] CATALOG: 74 vehicles of Junk Mechanics (mirrors Shared.Data.Vehicles.Data)
Cat.LIST = {
  -- Tier 1 (7)
  {name="Volkswald Bite Classic", tier=1, price=8500,    engine="L4",    profit=0.7,   slug="volkswald-bite-classic", image=90490327688239},
  {name="Chevlon Sparc",           tier=1, price=9000,    engine="L4",    profit=0.7,   slug="chevy",                  image=114725225189613},
  {name="Volkswald Vetta MK4",     tier=1, price=10500,   engine="L4",    profit=0.7,   slug="volkswagen-mk4",        image=120721031885487},
  {name="Falcon Experian",         tier=1, price=12100,   engine="L4",    profit=0.7,   slug="expedition-2003",       image=128795353878695},
  {name="Deep Warner",             tier=1, price=13500,   engine="L4",    profit=0.7,   slug="deep-warner",           image=125028876910625},
  {name="Hondo Civix",             tier=1, price=14000,   engine="L4",    profit=0.7,   slug="civic",                 image=101341361938385},
  {name="Tonyoda Camrio",          tier=1, price=16200,   engine="L4",    profit=0.65,  slug="camry",                 image=122779778427601},
  -- Tier 2 (13)
  {name="Chevlon Cobble",          tier=2, price=23400,   engine="L4",    profit=0.6,   slug="cobalt",                image=76773315487829},
  {name="Avanti A4",               tier=2, price=30500,   engine="L6",    profit=0.5,   slug="audi",                  image=86405409532989},
  {name="Bavari 320i",             tier=2, price=37700,   engine="L6",    profit=0.5,   slug="bmw-320i",              image=107687023500535},
  {name="Sabre 900 Turbo",         tier=2, price=42000,   engine="L4",    profit=0.5,   slug="sabre-900",             image=136862615150416},
  {name="Volkswald Golfo GTI MK7", tier=2, price=45000,   engine="L4",    profit=0.5,   slug="volkswagen-mk7",        image=110517013441078},
  {name="Chevlon El Paso SS",      tier=2, price=47000,   engine="L6",    profit=0.4,   slug="el-paso",               image=109202376220597},
  {name="Civix RK",               tier=2, price=48500,   engine="L6",    profit=0.5,   slug="civix-rk",              image=128300538310608},
  {name="Minton Club S",           tier=2, price=48500,   engine="L4",    profit=0.5,   slug="cooper-s",              image=114964342762020},
  {name="Bavari 325 E36",         tier=2, price=52700,   engine="L6",    profit=0.5,   slug="bmw-e36",               image=107687023500535},
  {name="Mizdo Miato",             tier=2, price=52700,   engine="L4",    profit=0.5,   slug="mazda-miata-na",        image=127017023885050},
  {name="Mizdo XR-8",              tier=2, price=52700,   engine="L6",    profit=0.5,   slug="rx8",                   image=112462250609828},
  {name="Hondo Integral",         tier=2, price=55700,   engine="L4",    profit=0.5,   slug="hondo-integral",        image=77162175573994},
  {name="Revolution",              tier=2, price=56500,   engine="L4",    profit=0.5,   slug="revolution",            image=90373620932824},
  -- Tier 3 (17)
  {name="Subari WRX",              tier=3, price=60600,   engine="L4",    profit=0.651, slug="subaru",                image=133330639153070},
  {name="Toyoda GR Corolo",        tier=3, price=60600,   engine="L4",    profit=0.651, slug="toyota-gr-corolla",     image=133330639153070},
  {name="Falcon Foco RS",          tier=3, price=75500,   engine="L4",    profit=0.5301,slug="ford",                  image=80578885100909},
  {name="Falcon Stallion GT",      tier=3, price=89000,   engine="V6",    profit=0.5115,slug="mustang",               image=140379527941138},
  {name="Falcon F-150 Thunderbolt",tier=3, price=98000,   engine="V8",    profit=0.5115,slug="falcon-f150",           image=128068819350503},
  {name="Nitson 350Z",             tier=3, price=101800,  engine="V6",    profit=0.5115,slug="nissan",                image=87705668982270},
  {name="Tonyoda Supro",           tier=3, price=101800,  engine="L6",    profit=0.5115,slug="toyota-supra-mk3",     image=135316111916680},
  {name="Hondo R2000",             tier=3, price=104000,  engine="L6",    profit=0.5115,slug="s2000",                image=99128042638748},
  {name="Leksoh IZ 350",           tier=3, price=105000,  engine="V6",    profit=0.5115,slug="lexus-is350",          image=99021790384394},
  {name="Crylon 300 S8",           tier=3, price=113500,  engine="V6",    profit=0.5115,slug="300-srt8",             image=112022737036831},
  {name="GRO Juzge",               tier=3, price=118000,  engine="V6",    profit=0.5115,slug="gro-juzge",            image=136037308607490},
  {name="Chevlon Camero SS",       tier=3, price=125000,  engine="V6",    profit=0.5208,slug="camaro",               image=138218752807382},
  {name="Cadicol BTS-5",            tier=3, price=129000,  engine="V6",    profit=0.5115,slug="cadicol-bts-5",        image=90572839940947},
  {name="Bull Pursuit SRT 392",    tier=3, price=135000,  engine="V8",    profit=0.5115,slug="dodge-charger",        image=138858612554991},
  {name="Bavari 346 Junk Edition", tier=3, price=150000,  engine="V6",    profit=0.5,   slug="bavari-346-je",        image=139220491744464},
  {name="Mercer 190i",             tier=3, price=150000,  engine="V6",    profit=0.5,   slug="mercer-190i",           image=115286006625327},
  {name="Bavari W2",               tier=3, price=175000,  engine="L6",    profit=0.4278,slug="bavaris-w2",           image=131882136824848},
  -- Tier 4 (17)
  {name="Chevlon Corbeta S6",      tier=4, price=167500,  engine="V8",    profit=0.55,  slug="corbeta-s6",           image=120149052347040},
  {name="Phoenix Firehawk",        tier=4, price=167500,  engine="V8",    profit=0.55,  slug="phoenix-firehawk",      image=131209001207433},
  {name="Anto Marto",              tier=4, price=196000,  engine="V8",    profit=0.5,   slug="aston-2018",           image=93902148470398},
  {name="Falcon Stallion Cobra APT",tier=4,price=215000,  engine="V8",    profit=0.3,   slug="cobra-apt",            image=78033835513973},
  {name="Bavari W4",               tier=4, price=250000,  engine="L6",    profit=0.4,   slug="bmw",                  image=123995069764888},
  {name="Bull Pursuit R/T '70",    tier=4, price=250000,  engine="HEMI-V8-6.2L", profit=0.55, slug="pursuit-1970", image=83764934305831},
  {name="Hondo NZX",               tier=4, price=284500,  engine="V6",    profit=0.35,  slug="honda-nsx",            image=132116860513348},
  {name="DTX 777",                 tier=4, price=300000,  engine="V8",    profit=0.33,  slug="dtx-777",              image=92501644873753},
  {name="Falcon Deuce Roadster",   tier=4, price=302000,  engine="V8",    profit=0.55,  slug="hot-rod",              image=71791244441157},
  {name="Plymont Fury",            tier=4, price=302000,  engine="V8",    profit=0.55,  slug="fury",                 image=113054415306370},
  {name="Avanti RZ K8",            tier=4, price=320000,  engine="V8",    profit=0.33,  slug="avanti-rz-k8",         image=139616388719745},
  {name="Mercer M21",              tier=4, price=320000,  engine="V6",    profit=0.33,  slug="mercer-m21",           image=106621834811084},
  {name="Mercer SL650",            tier=4, price=320000,  engine="V12",   profit=0.33,  slug="mercedes-sl650",      image=106621834811084},
  {name="Deep Stormclaw",          tier=4, price=340700,  engine="V8",    profit=0.33,  slug="deep-stormclaw",       image=139579316437198},
  {name="Nitson GR-T",             tier=4, price=394000,  engine="V6",    profit=0.33,  slug="nissan-gtr",           image=139657469813404},
  {name="Vipz-16",                 tier=4, price=450000,  engine="V8",    profit=0.33,  slug="viper-2016",           image=121135002259948},
  {name="Chevlon Camero Priest",   tier=4, price=525000,  engine="V8",    profit=0.56,  slug="camero-priest",        image=106235580959089},
  -- Tier 5 (20)
  {name="Mercer AMV TG-S",         tier=5, price=619800,  engine="V8",    profit=0.3,   slug="mercedes",             image=113460298631877},
  {name="Falcon Stallion Cobra RT500",tier=5,price=705000,engine="V8",    profit=0.3,   slug="cobra-rt500",          image=92990563806321},
  {name="Avanti R8",               tier=5, price=728000,  engine="V10",   profit=0.3,   slug="avanti-r8",            image=133483039634133},
  {name="Chevlon Corbeta SR1",     tier=5, price=867500,  engine="V8",    profit=0.3,   slug="corbeta-sr1",          image=108254214896588},
  {name="Bull Pursuit Hellhack",   tier=5, price=920000,  engine="HEMI-V8-6.2L", profit=0.33, slug="bull-pursuit-hellhack", image=136767469997056},
  {name="Mercer Monarch GXL",      tier=5, price=930000,  engine="V8",    profit=0.4,   slug="monarch-gxl",          image=81750398967221},
  {name="Bullhorn RT 10",          tier=5, price=1000000, engine="V10",   profit=0.25,  slug="bullhorn-rt10",        image=88970162627572},
  {name="Loren 570Z",              tier=5, price=1050000, engine="V8",    profit=0.25,  slug="mclaren-570s",         image=81448200765568},
  {name="Falcon TG",               tier=5, price=1250000, engine="V8",    profit=0.25,  slug="ford-gt",             image=134688016705810},
  {name="Deep Hellhack",           tier=5, price=1345000, engine="HEMI-V8-6.2L", profit=0.15, slug="deep-hellhack", image=138615923588938},
  {name="Leksoh LPR",              tier=5, price=1380000, engine="V10",   profit=0.25,  slug="leksoh-lpr",          image=76119580352108},
  {name="Loren 765LZ",             tier=5, price=1450000, engine="V8",    profit=0.25,  slug="mclaren-765lt",        image=75132880839815},
  {name="Cavaretti Pelirogo 512",  tier=5, price=1700000, engine="V12",   profit=0.2,   slug="cavaretti-512",       image=128247491578221},
  {name="Ferdinand 119 CS",        tier=5, price=2500000, engine="L6",    profit=0.2,   slug="ferdinand-119-cs",    image=112823647797388},
  {name="Ferdinand 119 RSR3",      tier=5, price=2500000, engine="L6",    profit=0.2,   slug="ferdinand-119-rsr3",  image=98925939951317},
  {name="Mizdo 787B",              tier=5, price=2500000, engine="V8",    profit=0.35,  slug="mazda-787b",           image=110988801766829},
  {name="Mordell MT900",           tier=5, price=2800000, engine="V8",    profit=0.35,  slug="mosler-mt900",         image=127370703026610},
  {name="Pegaso Gallante SL",      tier=5, price=3428000, engine="V10",   profit=0.2,   slug="pegaso-gallante",     image=102452484051524},
  {name="Pegaso Tornado GRO",      tier=5, price=3428000, engine="V10",   profit=0.2,   slug="pegaso-tornado-gro",  image=119086739721154},
  {name="Mercer TK-LT",             tier=5, price=4500000, engine="V12",   profit=0.1,   slug="mercer-tk-lt",        image=108914036625515},
}

-- Catalog indexes
Cat.byName = {}
Cat.byNorm = {}
Cat.bySlug = {}
Cat.TIER_COUNTS = {0, 0, 0, 0, 0}
for i = 1, #Cat.LIST do
  local e = Cat.LIST[i]
  e.idx = i
  e.norm = Utils.norm(e.name)
  e.slugNorm = Utils.norm(e.slug)
  Cat.byName[e.name] = e
  Cat.byNorm[e.norm] = e
  Cat.byNorm[e.slugNorm] = e
  Cat.bySlug[e.slug] = e
  Cat.TIER_COUNTS[e.tier] = Cat.TIER_COUNTS[e.tier] + 1
end

-- Game-owned live modules (real data sources; all optional + pcall-guarded) ----
Cat.GameVehicles  = nil  -- Shared.Data.Vehicles.Data
Cat.GamePricing   = nil  -- Shared.Data.Vehicles.Pricing
Cat.GameNetworth  = nil  -- Shared.Data.Analytics.Networth
Cat.GameJunkyards = nil  -- Shared.Data.Junk.Junkyards
Cat.GameTierColors= nil  -- Shared.Data.Vehicles.TierColors
do
  local RS = game:GetService("ReplicatedStorage")
  local function safeRequire(sharedData, path, store)
    local ok, mod = pcall(function()
      local cur = sharedData
      for i = 1, #path do
        if not cur then return nil end
        cur = cur:WaitForChild(path[i], 5)
      end
      if not cur then return nil end
      return require(cur)
    end)
    if ok and type(mod) == "table" then store(mod) end
  end
  -- resolve the game's Shared.Data root ONCE (fast bail-out in any other game)
  local ok, sharedData = pcall(function()
    local shared = RS:FindFirstChild("Shared") or RS:WaitForChild("Shared", 4)
    if not shared then return nil end
    return shared:FindFirstChild("Data") or shared:WaitForChild("Data", 4)
  end)
  if ok and sharedData then
    safeRequire(sharedData, {"Vehicles", "Data"},     function(m) Cat.GameVehicles  = m end)
    safeRequire(sharedData, {"Vehicles", "Pricing"}, function(m) Cat.GamePricing   = m end)
    safeRequire(sharedData, {"Analytics", "Networth"},function(m) Cat.GameNetworth  = m end)
    safeRequire(sharedData, {"Junk", "Junkyards"},    function(m) Cat.GameJunkyards = m end)
    safeRequire(sharedData, {"Vehicles", "TierColors"},function(m) Cat.GameTierColors = m end)
  end
end

-- Price straight from the game's own catalog when the module is reachable.
function Cat.price(entry)
  if entry then
    if Cat.GameVehicles then
      local ok, v = pcall(function()
        local d = Cat.GameVehicles[entry.name]
        if type(d) == "table" and type(d.Price) == "number" then return d.Price end
        return nil
      end)
      if ok and type(v) == "number" then return v end
    end
    return entry.price
  end
  return 0
end

-- Junkyard display names (game's own Junkyards module; static fallbacks match)
Cat.JUNKYARD_NAMES = {
  [1] = "Roadside Junkyard",
  [2] = "Industrial Junkyard",
  [3] = "Regional Junkyard",
  [4] = "Elite Junkyard",
}
function Cat.junkyardName(grade)
  if Cat.GameJunkyards then
    local ok, name = pcall(function()
      local g = Cat.GameJunkyards.ByGrade and Cat.GameJunkyards.ByGrade[grade]
      if g and type(g.DisplayName) == "string" then return g.DisplayName end
      return nil
    end)
    if ok and type(name) == "string" then return name end
  end
  return Cat.JUNKYARD_NAMES[grade] or ("Junkyard " .. tostring(grade or "?"))
end

-- Tier colors (game's own TierColors module; static fallbacks match the dump)
Cat.TIER_COLOR = {
  [1] = Color3.fromRGB(200, 200, 200),
  [2] = Color3.fromRGB(140, 255, 140),
  [3] = Color3.fromRGB(120, 220, 255),
  [4] = Color3.fromRGB(200, 140, 255),
  [5] = Color3.fromRGB(255, 196, 80),
}
do
  local ok, colors = pcall(function()
    if not Cat.GameTierColors then return nil end
    return Cat.GameTierColors
  end)
  if ok and type(colors) == "table" then
    for tier = 1, 5 do
      local c = colors[tier] or colors[tostring(tier)]
      if typeof and typeof(c) == "Color3" then Cat.TIER_COLOR[tier] = c end
    end
  end
end

--]] PROFILE — the game's own ReplicaService player profile ----------------------
Profile.replica     = nil
Profile.sources     = {}   -- human-readable list of what data sources are live
Profile.moneyHistory = {last = nil, earned = 0, spent = 0}

function Profile.isConnected()
  return Profile.replica ~= nil
end

-- Wire the replica. OnNew fires immediately if the replica already exists.
function Profile.connect()
  local ok, err = pcall(function()
    local RS = game:GetService("ReplicatedStorage")
    local shared = RS:WaitForChild("Shared", 8)
    if not shared then return end
    local libs = shared:WaitForChild("Libs", 8)
    local profiles = shared:WaitForChild("Data", 8) and shared.Data:WaitForChild("Profiles", 8)
    if not (libs and profiles) then return end
    local ReplicaClient = require(libs:WaitForChild("ReplicaClient", 8))
    local Schema = require(profiles:WaitForChild("PlayerProfileSchema", 8))
    if not (ReplicaClient and Schema and Schema.ReplicaToken) then return end
    bind(ReplicaClient.OnNew(Schema.ReplicaToken, function(replica)
      Profile.replica = replica
      table.insert(Profile.sources, "ReplicaClient profile (server-authoritative)")
      local function hook(path)
        pcall(function()
          bind(replica:OnSet(path, function()
            Main.markDataDirty()
          end))
        end)
      end
      hook({"Economy"})
      hook({"Garage"})
      hook({"Trading"})
      hook({"Stats"})
      hook({"Profile"})
      local m = Profile.money()
      if m then Profile.moneyHistory.last = m end
      Main.markDataDirty()
    end))
  end)
  return ok
end

local function num(v)
  if type(v) == "number" and v == v then return v end
  return nil
end

function Profile.money()
  local r = Profile.replica
  if not r then return nil end
  local ok, v = pcall(function()
    local eco = r.Data and r.Data.Economy
    if type(eco) == "table" and type(eco.Money) == "number" then return eco.Money end
    return nil
  end)
  if ok then return v end
  return nil
end

function Profile.xp()
  local r = Profile.replica
  if not r then return nil end
  local ok, v = pcall(function()
    local p = r.Data and r.Data.Profile
    if type(p) == "table" then return num(p.XP) end
    return nil
  end)
  if ok then return v end
  return nil
end

function Profile.playTime()
  local r = Profile.replica
  if not r then return nil end
  local ok, v = pcall(function()
    local s = r.Data and r.Data.Stats
    if type(s) == "table" then return num(s.PlayTime) end
    return nil
  end)
  if ok then return v end
  return nil
end

function Profile.carsSold()
  local r = Profile.replica
  if not r then return nil end
  local ok, v = pcall(function()
    local s = r.Data and r.Data.Stats
    if type(s) == "table" then return num(s.CarsSold) end
    return nil
  end)
  if ok then return v end
  return nil
end

function Profile.studsDriven()
  local r = Profile.replica
  if not r then return nil end
  local ok, v = pcall(function()
    local s = r.Data and r.Data.Stats
    if type(s) == "table" then return num(s.StudsDriven) end
    return nil
  end)
  if ok then return v end
  return nil
end

function Profile.rank()
  local r = LocalPlayer:GetAttribute("Rank")
  if type(r) == "number" and r > 0 then return r end
  return nil
end

-- Owned vehicles: array of {entry, value, vehicleTable}
-- Returns nil ONLY when the garage data source is genuinely unavailable;
-- returns an empty array when the replica is live and you own nothing.
function Profile.ownedVehicles()
  local r = Profile.replica
  if not r then return nil end
  local out = {}
  local hasGarageData = false
  local ok = pcall(function()
    local garage = r.Data and r.Data.Garage
    if type(garage) ~= "table" then return end
    if type(garage.Vehicles) == "table" then hasGarageData = true end
    local list = garage.Vehicles
    if type(list) ~= "table" then return end
    for _, v in ipairs(list) do
      if type(v) == "table" and v.IsTestDrive ~= true then
        local vname = v.VehicleName
        if type(vname) == "string" then
          local entry = Cat.byName[vname] or Cat.byNorm[Utils.norm(vname)]
          local value = nil
          if Cat.GamePricing then
            local ok2, val = pcall(function()
              return Cat.GamePricing.ComputeStoredValue(vname, v)
            end)
            if ok2 and type(val) == "number" then value = val end
          end
          if value == nil and entry then value = entry.price end
          if entry then
            table.insert(out, {entry = entry, value = value or entry.price, data = v})
          end
        end
      end
    end
  end)
  if not ok or not hasGarageData then return nil end
  return out
end

function Profile.ownsAnything()
  local r = Profile.replica
  if not r then return false end
  local ok, has = pcall(function()
    local garage = r.Data and r.Data.Garage
    if type(garage) ~= "table" then return false end
    if type(garage.Vehicles) == "table" and #garage.Vehicles > 0 then return true end
    local cars = r.Data.Vehicles and r.Data.Vehicles.Cars
    if type(cars) == "table" then
      for _ in pairs(cars) do return true end
    end
    return false
  end)
  if ok then return has end
  return false
end

function Profile.ownedGarages()
  local r = Profile.replica
  if not r then return nil end
  local ok, list = pcall(function()
    local garage = r.Data and r.Data.Garage
    if type(garage) ~= "table" then return nil end
    local owned = garage.OwnedGarages
    if type(owned) ~= "table" then return nil end
    local names = {}
    for key, flag in pairs(owned) do
      if flag == true then table.insert(names, key) end
    end
    return names
  end)
  if ok then return list end
  return nil
end

function Profile.currentGarage()
  local r = Profile.replica
  if not r then return nil end
  local ok, v = pcall(function()
    local garage = r.Data and r.Data.Garage
    if type(garage) == "table" and type(garage.CurrentGarage) == "string" then
      return garage.CurrentGarage
    end
    return nil
  end)
  if ok then return v end
  return nil
end

-- Net worth with the game's own Analytics.Networth module.
-- Returns { total, sources = {{key,name,value}, ...} } or nil when offline.
function Profile.netWorth()
  local r = Profile.replica
  if not r then return nil end
  local out = {total = 0, sources = {}}
  local ok = pcall(function()
    local data = r.Data
    if Cat.GameNetworth and Cat.GameNetworth.Sources then
      for _, src in ipairs(Cat.GameNetworth.Sources) do
        local ok2, val = pcall(function()
          return math.max(0, src.Compute(data))
        end)
        if ok2 and type(val) == "number" then
          out.total = out.total + val
          table.insert(out.sources, {key = src.Key, name = src.Name, value = val})
        end
      end
      return
    end
    -- fallback (same weights, no Trade Tokens/Escrow): cash + vehicles
    local cash = Profile.money() or 0
    local vehicles = Profile.ownedVehicles() or {}
    local vsum = 0
    for i = 1, #vehicles do vsum = vsum + vehicles[i].value end
    out.total = cash + vsum
    table.insert(out.sources, {key = "Cash", name = "Cash", value = cash})
    table.insert(out.sources, {key = "Vehicles", name = "Vehicles", value = vsum})
  end)
  if not ok then return nil end
  return out
end

-- Session money movement tracking (honest: labeled "session")
function Profile.trackMoney()
  local m = Profile.money()
  if m == nil then return end
  local h = Profile.moneyHistory
  if h.last ~= nil and m ~= h.last then
    local d = m - h.last
    if d > 0 then h.earned = h.earned + d else h.spent = h.spent - d end
    h.last = m
  elseif h.last == nil then
    h.last = m
  end
end

--]] LIVE VEHICLES — the game's own "JunkVehicle" CollectionService tag ---------
-- Attribute contract (from Shared.Data.Junk.Constants):
--   VehicleName, JunkTier, JunkPrice, JunkChance, Grade, JunkSpawnId,
--   JunkSpawnedAt, JunkSpawnCFrame
LiveV.tracked = {}        -- [model] = record
LiveV.entryInstances = {} -- [catalog entry] = {models...}
LiveV.baselineDone = false
LiveV.notifiedSpawnIds = {}

local VEHICLE_NAME_ATTR = "VehicleName"
local TIER_ATTR = "JunkTier"
local PRICE_ATTR = "JunkPrice"
local GRADE_ATTR = "Grade"
local SPAWN_ID_ATTR = "JunkSpawnId"
local SPAWNED_AT_ATTR = "JunkSpawnedAt"

local NOTIFY_DEDUP_MAX_AGE = 900  -- seconds a spawn id stays in the dedup set
local NOTIFY_DEDUP_MAX_KEYS = 256

function LiveV.vehicleRoot(model)
  if not model or model.Parent == nil then return nil end
  local ok, root = pcall(function()
    local r = model.PrimaryPart
    if not (r and r:IsA("BasePart")) then
      r = model:FindFirstChildWhichIsA("BasePart", true)
    end
    return r
  end)
  if ok and root and root.Parent then return root end
  return nil
end

function LiveV.isOccupied(model)
  local ok, occ = pcall(function()
    local seat = model:FindFirstChildWhichIsA("VehicleSeat", true) or model:FindFirstChildWhichIsA("Seat", true)
    if seat and seat.Occupant then return true end
    return false
  end)
  if ok then return occ end
  return false
end

local function readVehicle(model)
  if model == nil or model.Parent == nil then return nil end
  if not (model:IsA("Model") or model:IsA("BasePart")) then return nil end
  if Players:GetPlayerFromCharacter(model) then return nil end
  if model == LocalPlayer.Character then return nil end

  local vname = model:GetAttribute(VEHICLE_NAME_ATTR)
  if type(vname) ~= "string" or vname == "" then return nil end
  local tier = model:GetAttribute(TIER_ATTR)
  if type(tier) ~= "number" then tier = 0 end
  tier = math.clamp(math.floor(tier), 0, 5)

  local entry = Cat.byName[vname] or Cat.byNorm[Utils.norm(vname)]
  if entry == nil then
    -- name not in catalog: still trackable with raw data
    entry = {name = vname, tier = tier, price = 0, engine = "?", profit = 0,
      slug = Utils.norm(vname), image = nil, unknown = true,
      norm = Utils.norm(vname), idx = 999}
  end

  local grade = model:GetAttribute(GRADE_ATTR)
  if type(grade) ~= "number" then
    -- resolve grade from the junkyard zone ancestor
    local anc = model.Parent
    local steps = 0
    while anc and anc ~= Workspace and steps < 6 do
      local g = anc:GetAttribute(GRADE_ATTR)
      if type(g) == "number" then grade = g end
      anc = anc.Parent
      steps = steps + 1
    end
  end
  if type(grade) ~= "number" then grade = 0 end

  local price = model:GetAttribute(PRICE_ATTR)
  if type(price) ~= "number" then price = Cat.price(entry) end

  local spawnId = model:GetAttribute(SPAWN_ID_ATTR)
  local spawnedAt = model:GetAttribute(SPAWNED_AT_ATTR)

  return {
    model = model,
    entry = entry,
    tier = entry.unknown and tier or entry.tier,
    price = price,
    grade = grade,
    location = Cat.junkyardName(grade),
    spawnId = type(spawnId) == "string" and spawnId or nil,
    spawnedAt = type(spawnedAt) == "number" and spawnedAt or nil,
    root = LiveV.vehicleRoot(model),
    occupied = LiveV.isOccupied(model),
    dist = math.huge,
    seenAt = os.clock(),
  }
end

-- Refresh the dynamic fields of an EXISTING record in place (P1 fix: v2.x never
-- re-read attributes of already-registered models, leaving stale records).
function LiveV.refreshRecord(info)
  local model = info.model
  if not model or model.Parent == nil then return end
  pcall(function()
    local price = model:GetAttribute(PRICE_ATTR)
    if type(price) == "number" then info.price = price end
    local grade = model:GetAttribute(GRADE_ATTR)
    if type(grade) == "number" then
      info.grade = grade
      info.location = Cat.junkyardName(grade)
    end
    local spawnedAt = model:GetAttribute(SPAWNED_AT_ATTR)
    if type(spawnedAt) == "number" then info.spawnedAt = spawnedAt end
    local tier = model:GetAttribute(TIER_ATTR)
    if info.entry and not info.entry.unknown then
      info.tier = info.entry.tier  -- catalog-bound tier stays authoritative
    elseif type(tier) == "number" then
      info.tier = math.clamp(math.floor(tier), 0, 5)
    end
    info.root = LiveV.vehicleRoot(model)
    info.occupied = LiveV.isOccupied(model)
  end)
end

-- Bound the spawn-id dedup set (P1 fix: v2.x let this table grow all session).
local function pruneNotified(now)
  local n = 0
  for key, at in pairs(LiveV.notifiedSpawnIds) do
    if now - at > NOTIFY_DEDUP_MAX_AGE then
      LiveV.notifiedSpawnIds[key] = nil
    else
      n = n + 1
    end
  end
  if n > NOTIFY_DEDUP_MAX_KEYS then
    -- over cap: drop the oldest entries blindly (small table, cheap)
    for key in pairs(LiveV.notifiedSpawnIds) do
      LiveV.notifiedSpawnIds[key] = nil
      n = n - 1
      if n <= NOTIFY_DEDUP_MAX_KEYS then break end
    end
  end
end

function LiveV.register(model, viaEvent)
  local info = readVehicle(model)
  if info == nil then return end
  if LiveV.tracked[model] then
    LiveV.refreshRecord(LiveV.tracked[model])
    return
  end
  LiveV.tracked[model] = info
  local list = LiveV.entryInstances[info.entry]
  if not list then
    list = {}
    LiveV.entryInstances[info.entry] = list
  end
  table.insert(list, model)

  -- Event-driven spawn alert (tiers 3-5 only, deduped by spawnId)
  if viaEvent and LiveV.baselineDone then
    local tier = info.tier
    local tierKey = "notifT" .. tostring(tier)
    if tier >= 3 and tier <= 5 and CONFIG[tierKey] == true and CONFIG.notifEnabled == true then
      local now = os.clock()
      pruneNotified(now)
      local key = info.spawnId or (tostring(info.entry.name) .. ":" .. tostring(info.grade))
      if LiveV.notifiedSpawnIds[key] then return end
      LiveV.notifiedSpawnIds[key] = now
      Notif.push(info)
    end
  end
end

function LiveV.unregister(model)
  local info = LiveV.tracked[model]
  if info == nil then return end
  LiveV.tracked[model] = nil
  local list = LiveV.entryInstances[info.entry]
  if list then
    for i = #list, 1, -1 do
      if list[i] == model then table.remove(list, i) end
    end
    if #list == 0 then LiveV.entryInstances[info.entry] = nil end
  end
  ESPSys.remove(model)
end

-- Single authoritative world scan: registers new models, prunes vanished ones
-- (by tag set AND ancestry), and refreshes the dynamic fields of survivors.
function LiveV.rescan()
  local ok = pcall(function()
    local tagged = CollectionService:GetTagged("JunkVehicle")
    local taggedSet = {}
    for i = 1, #tagged do taggedSet[tagged[i]] = true end
    for i = 1, #tagged do
      -- only NEW models go through register(); survivors are refreshed exactly
      -- once by the loop below (no double attribute read per scan)
      if not LiveV.tracked[tagged[i]] then
        LiveV.register(tagged[i], false)
      end
    end
    -- prune models that vanished or lost their tag without a removal event
    for model, info in pairs(LiveV.tracked) do
      if model.Parent == nil or not Workspace:IsAncestorOf(model) or not taggedSet[model] then
        LiveV.unregister(model)
      else
        LiveV.refreshRecord(info)
      end
    end
  end)
  LiveV.baselineDone = true
  return ok
end

-- Availability: honest, freshly validated, never inferred from old notifications
function LiveV.availability(info)
  if info == nil then return "NOT SPAWNED", false end
  local model = info.model
  if model == nil or model.Parent == nil or not Workspace:IsAncestorOf(model) then
    return "NOT SPAWNED", false
  end
  if info.occupied == nil then info.occupied = LiveV.isOccupied(model) end
  if info.occupied then return "IN USE", false end
  return "AVAILABLE", true
end

function LiveV.instancesOf(entry)
  local list = LiveV.entryInstances[entry]
  if not list then return nil, 0 end
  return list, #list
end

function LiveV.nearestInstance(entry)
  local list = LiveV.entryInstances[entry]
  if not list or #list == 0 then return nil end
  local char = LocalPlayer.Character
  local hrp = char and char:FindFirstChild("HumanoidRootPart")
  local best, bestDist = nil, math.huge
  for i = 1, #list do
    local model = list[i]
    if model.Parent ~= nil then
      local root = LiveV.vehicleRoot(model)
      if root then
        local d = math.huge
        if hrp then d = (root.Position - hrp.Position).Magnitude end
        if d < bestDist then best, bestDist = model, d end
      end
    end
  end
  return best, bestDist
end

function LiveV.countByTier()
  local counts = {0, 0, 0, 0, 0}
  for _, info in pairs(LiveV.tracked) do
    if info.tier >= 1 and info.tier <= 5 then
      counts[info.tier] = counts[info.tier] + 1
    end
  end
  return counts
end

-- Live totals: (vehicles in world, currently available) — honest occupancy counts
function LiveV.liveTotals()
  local n, avail = 0, 0
  for _, info in pairs(LiveV.tracked) do
    if info.model and info.model.Parent ~= nil and Workspace:IsAncestorOf(info.model) then
      n = n + 1
      if info.occupied ~= true then avail = avail + 1 end
    end
  end
  return n, avail
end

-- Per-entry live summary: {count, avail, nearestDist, price, locs}
function LiveV.entryLiveSummary(entry)
  local list = LiveV.entryInstances[entry]
  if not list or #list == 0 then return nil end
  local char = LocalPlayer.Character
  local hrp = char and char:FindFirstChild("HumanoidRootPart")
  local sum = {count = 0, avail = 0, nearestDist = math.huge, price = nil, locs = {}}
  for i = 1, #list do
    local model = list[i]
    if model.Parent ~= nil and Workspace:IsAncestorOf(model) then
      sum.count = sum.count + 1
      local info = LiveV.tracked[model]
      if info then
        if info.occupied == nil then info.occupied = LiveV.isOccupied(model) end
        if info.occupied ~= true then sum.avail = sum.avail + 1 end
        if info.location and not sum.locs[info.location] then
          sum.locs[info.location] = true
        end
        if type(info.price) == "number" then
          if sum.price == nil or info.price < sum.price then sum.price = info.price end
        end
      end
      local root = LiveV.vehicleRoot(model)
      if root and hrp then
        local d = (root.Position - hrp.Position).Magnitude
        if d < sum.nearestDist then sum.nearestDist = d end
      end
    end
  end
  if sum.count == 0 then return nil end
  return sum
end

-- Best teleport target: nearest AVAILABLE instance; falls back to the nearest
-- instance overall (flagged IN USE) so the player can still go and wait.
function LiveV.bestInstance(entry)
  local list = LiveV.entryInstances[entry]
  if not list or #list == 0 then return nil, math.huge, nil, false end
  local char = LocalPlayer.Character
  local hrp = char and char:FindFirstChild("HumanoidRootPart")
  local bestAvail, bestAvailDist, bestInfo = nil, math.huge, nil
  local bestAny, bestAnyDist = nil, math.huge
  for i = 1, #list do
    local model = list[i]
    if model.Parent ~= nil and Workspace:IsAncestorOf(model) then
      local root = LiveV.vehicleRoot(model)
      if root then
        local d = hrp and (root.Position - hrp.Position).Magnitude or math.huge
        local info = LiveV.tracked[model]
        local occupied = info and info.occupied
        if info and info.occupied == nil then
          info.occupied = LiveV.isOccupied(model)
          occupied = info.occupied
        end
        if occupied ~= true and d < bestAvailDist then
          bestAvail, bestAvailDist, bestInfo = model, d, info
        end
        if d < bestAnyDist then bestAny, bestAnyDist = model, d end
      end
    end
  end
  if bestAvail then return bestAvail, bestAvailDist, bestInfo, true end
  return bestAny, bestAnyDist, nil, false
end

-- Teleport: validated, re-validated before every application (P1 fix), with
-- anti-rubberband re-asserts routed through the cancellable Tasks registry.
local function tpFail(msg)
  Main.toast(msg, "error")
  return false, msg
end

function LiveV.teleportTo(entry)
  if entry == nil then return tpFail("No vehicle selected.") end
  LiveV.rescan()
  local model, dist, info, hasAvail = LiveV.bestInstance(entry)
  if model == nil then
    return tpFail(entry.name .. " is not currently in the world.")
  end
  local root = LiveV.vehicleRoot(model)
  if root == nil then
    return tpFail("Vehicle root no longer exists (stale reference).")
  end
  if not Workspace:IsAncestorOf(root) then
    return tpFail("Destination is outside the workspace.")
  end
  local char = LocalPlayer.Character
  if not char then return tpFail("Your character is not spawned.") end
  local hrp = char:FindFirstChild("HumanoidRootPart")
  local hum = char:FindFirstChildOfClass("Humanoid")
  if not (hrp and hum and hum.Health > 0) then
    return tpFail("Your character is not alive.")
  end

  local dest = root.CFrame + Vector3.new(0, 5, 0)
  local function apply()
    -- full re-validation right before each movement (v2.x only checked parents)
    if not alive then return end
    local rootNow = LiveV.vehicleRoot(model)
    if not rootNow or not Workspace:IsAncestorOf(rootNow) then return end
    local charNow = LocalPlayer.Character
    if not charNow or charNow.Parent == nil then return end
    local humNow = charNow:FindFirstChildOfClass("Humanoid")
    if not (humNow and humNow.Health > 0) then return end
    charNow:PivotTo(dest)
    pcall(function()
      for _, part in ipairs(charNow:GetDescendants()) do
        if part:IsA("BasePart") then
          part.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
          part.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
        end
      end
    end)
  end
  apply()
  -- anti-rubberband: re-assert twice shortly after (cancellable on cleanup)
  Tasks.delay(0.25, apply)
  Tasks.delay(0.6, apply)

  local where = info and info.location or "?"
  if hasAvail then
    Main.toast(("Jumped to %s — %s"):format(entry.name, where), "success")
  else
    Main.toast(("Jumped beside %s — every instance is IN USE"):format(entry.name), "info")
  end
  LiveV.rescan()
  Main.refreshData(true)
  return true, nil
end

--]] ESP ENGINE — visual tracking, rebuilt for v3.0 --------------------------------
-- Improvements over v2.x:
--   * all ESP instances live in ONE owned Workspace folder ("ZENX_FX") with
--     Adornee set, so cleanup is a single Destroy (v2.x parented billboards
--     into vehicle models and cleanup had to scan Workspace:GetDescendants())
--   * distance culling uses BillboardGui.MaxDistance + Highlight.Enabled
--     instead of create/destroy churn every 0.25s tick
--   * billboard text is cached; the Text property is only written on change
-- Feature parity kept: global + per-tier gates, content toggles (name/tier/
-- dist/price/location), highlight, max distance, max labels + distance sort,
-- tier/custom color modes.
ESPSys.track = {}   -- [model] = {bb, label, hl, lastText}
ESPSys.fx = nil     -- owned folder under Workspace
ESPSys.SPACES = {shown = 0, total = 0}

ESPSys.CUSTOM = {
  violet = Color3.fromRGB(167, 139, 250),
  blue   = Color3.fromRGB(96, 165, 250),
  green  = Color3.fromRGB(52, 211, 153),
  red    = Color3.fromRGB(248, 113, 113),
  gold   = Color3.fromRGB(255, 196, 80),
  white  = Color3.fromRGB(235, 231, 247),
}

-- Highlight depth mode: prefer the modern enum, fall back to the legacy alias
local HL_ALWAYS_ON_TOP = nil
do
  local ok1, v1 = pcall(function() return Enum.HighlightDepthMode.AlwaysOnTop end)
  if ok1 and v1 ~= nil then
    HL_ALWAYS_ON_TOP = v1
  else
    local ok2, v2 = pcall(function() return Enum.DepthMode.AlwaysOnTop end)
    if ok2 and v2 ~= nil then HL_ALWAYS_ON_TOP = v2 end
  end
end

function ESPSys.ensureFolder()
  if ESPSys.fx and ESPSys.fx.Parent then return ESPSys.fx end
  local ok, f = pcall(function()
    local f = Instance.new("Folder")
    f.Name = "ZENX_FX"
    f.Parent = Workspace
    return f
  end)
  if ok and f then ESPSys.fx = f end
  return ESPSys.fx
end

function ESPSys.nameColor(tier)
  if CONFIG.espColorMode == "custom" then
    return ESPSys.CUSTOM[CONFIG.espCustomColor] or ESPSys.CUSTOM.violet
  end
  return Cat.TIER_COLOR[tier] or Theme.C.ink
end

function ESPSys.remove(model)
  local t = ESPSys.track[model]
  if t then
    pcall(function() if t.bb then t.bb:Destroy() end end)
    pcall(function() if t.hl then t.hl:Destroy() end end)
    ESPSys.track[model] = nil
  end
end

function ESPSys.clearAll()
  for model in pairs(ESPSys.track) do
    ESPSys.remove(model)
  end
end

function ESPSys.makeHighlight(model, tier)
  local hl = Instance.new("Highlight")
  hl.Name = "ZENX_ESP_HL"
  hl.Adornee = model
  local c = ESPSys.nameColor(tier)
  hl.FillColor = c
  hl.FillTransparency = 0.85
  hl.OutlineColor = c
  hl.OutlineTransparency = 0.1
  if HL_ALWAYS_ON_TOP then hl.DepthMode = HL_ALWAYS_ON_TOP end
  hl.Enabled = true
  hl.Parent = ESPSys.ensureFolder()
  return hl
end

function ESPSys.ensure(model, info)
  local t = ESPSys.track[model]
  if t then
    -- keep visuals in sync with config while tracked
    if CONFIG.espHighlight == true and not t.hl then
      t.hl = ESPSys.makeHighlight(model, info.tier)
    elseif CONFIG.espHighlight ~= true and t.hl then
      pcall(function() t.hl:Destroy() end)
      t.hl = nil
    end
    if t.bb and t.bb.Adornee ~= info.root then t.bb.Adornee = info.root end
    if t.hl and t.hl.Adornee ~= model then t.hl.Adornee = model end
    return
  end
  local fx = ESPSys.ensureFolder()
  if not fx then return end

  local bb = Instance.new("BillboardGui")
  bb.Name = "ZENX_ESP"
  bb.Adornee = info.root
  bb.Size = UDim2.fromOffset(300, 24)
  bb.StudsOffset = Vector3.new(0, 5, 0)
  bb.AlwaysOnTop = true
  bb.LightInfluence = 0
  bb.MaxDistance = CONFIG.espMaxDist or 2000
  bb.Enabled = true

  local lbl = Instance.new("TextLabel")
  lbl.Size = UDim2.fromScale(1, 1)
  lbl.BackgroundTransparency = 0.15   -- v3.1: darker plate — readable over bright mobile scenes
  lbl.BackgroundColor3 = Theme.C.sunken
  lbl.RichText = true
  lbl.Font = Theme.F.mono
  lbl.TextSize = 14                  -- v3.1: up from 13 for small screens
  lbl.TextColor3 = Theme.C.ink
  lbl.TextStrokeTransparency = 0.55  -- softer outline, keeps contrast without glare
  lbl.TextTruncate = Enum.TextTruncate.AtEnd
  lbl.Parent = bb
  local corner = Instance.new("UICorner")
  corner.CornerRadius = UDim.new(0, 6)
  corner.Parent = lbl

  bb.Parent = fx

  local hl = nil
  if CONFIG.espHighlight == true then
    hl = ESPSys.makeHighlight(model, info.tier)
  end
  ESPSys.track[model] = {bb = bb, label = lbl, hl = hl, lastText = nil}
end

local function hex(c)
  return string.format("#%02X%02X%02X",
    math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

function ESPSys.updateBillboard(model, info, dist)
  local t = ESPSys.track[model]
  if not t then return end
  t.bb.MaxDistance = CONFIG.espMaxDist or 2000
  local parts = {}
  if CONFIG.espShowName ~= false then
    table.insert(parts, "<b>" .. info.entry.name .. "</b>")
  end
  if CONFIG.espShowTier ~= false then
    local tc = Cat.TIER_COLOR[info.tier] or Theme.C.ink2
    table.insert(parts, "<font color=\"" .. hex(tc) .. "\">[T" .. tostring(info.tier) .. "]</font>")
  end
  if CONFIG.espShowDist ~= false then
    table.insert(parts, "<font color=\"#96A4B2\">" .. Utils.fmtDist(dist) .. "</font>")
  end
  if CONFIG.espShowLoc ~= false and info.location then
    table.insert(parts, "<font color=\"#96A4B2\">" .. info.location .. "</font>")
  end
  if CONFIG.espShowPrice ~= false and info.price and info.price > 0 then
    table.insert(parts, "<font color=\"" .. hex(Theme.C.ok) .. "\">" .. Utils.fmtMoney(info.price) .. "</font>")
  end
  local text = table.concat(parts, "  ")
  if text ~= t.lastText then
    t.lastText = text
    t.label.Text = text
    t.label.TextColor3 = ESPSys.nameColor(info.tier)
  end
end

function ESPSys.update()
  if CONFIG.espGlobal ~= true then
    if next(ESPSys.track) then ESPSys.clearAll() end
    ESPSys.SPACES = {shown = 0, total = 0}
    return
  end
  -- drop indicators for vehicles that vanished or whose tier got disabled
  for model in pairs(ESPSys.track) do
    local info = LiveV.tracked[model]
    if not info or CONFIG["espT" .. tostring(info.tier)] ~= true then
      ESPSys.remove(model)
    end
  end

  local hrp = nil
  do
    local char = LocalPlayer.Character
    if char then hrp = char:FindFirstChild("HumanoidRootPart") end
  end

  local candidates = {}
  for model, info in pairs(LiveV.tracked) do
    if CONFIG["espT" .. tostring(info.tier)] == true then
      local root = info.root or LiveV.vehicleRoot(model)
      info.root = root
      if root then
        local dist = hrp and (root.Position - hrp.Position).Magnitude or math.huge
        info.dist = dist
        table.insert(candidates, {model = model, info = info, dist = dist})
      end
    end
  end

  if CONFIG.espSortDist ~= false then
    table.sort(candidates, function(a, b) return a.dist < b.dist end)
  end

  local shown = 0
  local maxLabels = CONFIG.espMaxLabels or 30
  local maxDist = CONFIG.espMaxDist or 2000
  for i = 1, #candidates do
    local c = candidates[i]
    if shown < maxLabels then
      shown = shown + 1
      ESPSys.ensure(c.model, c.info)
      local t = ESPSys.track[c.model]
      if t then
        -- range handling without create/destroy churn
        if t.hl then t.hl.Enabled = (c.dist <= maxDist) end
        ESPSys.updateBillboard(c.model, c.info, c.dist)
      end
    else
      ESPSys.remove(c.model)
    end
  end

  ESPSys.SPACES = {shown = shown, total = #candidates}
end

--]] NOTIF — spawn alert records, sound and display routing ------------------------
Notif.HISTORY = {}   -- newest first, session memory, capped
Notif.count = 0
Notif.SOUND_ID = "rbxassetid://118199862616504"  -- the game's own T4/T5 spawn sound

function Notif.playSound()
  pcall(function()
    local s = Instance.new("Sound")
    s.Name = "ZENX_Sound"
    s.SoundId = Notif.SOUND_ID
    s.Volume = 0.6
    local holder = (HUD.sfx and HUD.sfx.Parent) and HUD.sfx or PlayerGui
    s.Parent = holder
    s:Play()
    s.Ended:Connect(function() s:Destroy() end)
    Tasks.delay(4, function()
      if s.Parent then s:Destroy() end
    end)
  end)
end

-- Called by LiveV.register for eligible event-driven spawns only
-- (tier gate + notifEnabled gate + spawn-id dedup all happen upstream).
function Notif.push(info)
  Notif.count = Notif.count + 1
  local rec = {
    name = info.entry.name,
    tier = info.tier,
    price = info.price,
    location = info.location,
    time = Utils.clockText(),
    image = info.entry.image,
    order = Notif.count,
  }
  table.insert(Notif.HISTORY, 1, rec)
  if #Notif.HISTORY > 50 then table.remove(Notif.HISTORY, #Notif.HISTORY) end

  if CONFIG.notifSound ~= false then Notif.playSound() end
  HUD.alertCard(rec)
end

function Notif.clear()
  Notif.HISTORY = {}
end

--]] THEME — Glass design tokens (deep black / silver / signal orange) ----------------
-- v3.1: palette retuned from the blue-tinted "Yard Ops" graphite to the glass
-- direction — deep black foundation, charcoal layered surfaces, silver
-- hairlines and text, and a selective signal-orange accent for interactive
-- highlights only (nav indicator, active states, key buttons).
Theme.C = {
  bg       = Color3.fromRGB(10, 11, 13),   -- deep black foundation
  surface  = Color3.fromRGB(16, 17, 20),   -- charcoal glass panel
  raised   = Color3.fromRGB(24, 25, 30),   -- raised glass element
  sunken   = Color3.fromRGB(7, 8, 10),     -- inset well
  line     = Color3.fromRGB(66, 70, 80),   -- silver hairline
  lineSoft = Color3.fromRGB(47, 50, 58),   -- soft silver border
  ink      = Color3.fromRGB(240, 243, 248),-- white text
  ink2     = Color3.fromRGB(172, 180, 192),-- soft silver text
  ink3     = Color3.fromRGB(114, 122, 136),-- muted gray text
  ok       = Color3.fromRGB(66, 214, 148),
  warn     = Color3.fromRGB(255, 170, 64),
  err      = Color3.fromRGB(255, 92, 92),
  info     = Color3.fromRGB(122, 200, 255),
  accent     = Color3.fromRGB(255, 122, 26),  -- signal orange
  accentSoft = Color3.fromRGB(255, 170, 106),
}

Theme.F = {
  head = Enum.Font.GothamBold,
  body = Enum.Font.Gotham,
  med  = Enum.Font.GothamMedium,
  mono = Enum.Font.Code,
}

Theme.ACCENTS = {
  orange  = { Color3.fromRGB(255, 122, 26), Color3.fromRGB(255, 170, 106) }, -- default
  amber   = { Color3.fromRGB(255, 122, 26), Color3.fromRGB(255, 170, 106) }, -- legacy save alias -> orange
  violet  = { Color3.fromRGB(139, 92, 246), Color3.fromRGB(176, 148, 255) },
  blue    = { Color3.fromRGB(64, 132, 244), Color3.fromRGB(120, 170, 255) },
  cyan    = { Color3.fromRGB(34, 211, 238), Color3.fromRGB(110, 235, 255) },
  emerald = { Color3.fromRGB(52, 211, 153), Color3.fromRGB(110, 235, 188) },
  crimson = { Color3.fromRGB(240, 72, 96),  Color3.fromRGB(255, 130, 150) },
}

-- Registry of accent-bound properties: accent changes repaint live instead of
-- rebuilding the whole UI (v2.x destroyed and rebuilt every GUI on accent swap).
Theme.BOUND = {}   -- { {inst, prop, which} }

-- v3.1 FIX (the reported crash): v3.0 resolved tokens from the Theme NAMESPACE
-- table ("Theme.accent" -> nil) and assigned the nil straight into Color3
-- properties, which threw "Unable to assign property Color. Color3 expected,
-- got nil" at every bind site and killed the entire boot. The palette lives in
-- Theme.C. The resolved value is now type-checked with a hard fallback and the
-- assignment itself is pcall-guarded, so a missing token can only log a
-- warning — it can never abort a build again.
function Theme.bind(inst, prop, which)
  which = which or "accent"
  local v = Theme.C[which]
  if typeof(v) ~= "Color3" then
    v = Theme.C.accent
    if typeof(v) ~= "Color3" then v = Color3.fromRGB(255, 122, 26) end
    logErr("theme token missing", tostring(which) .. " (fallback applied)")
  end
  table.insert(Theme.BOUND, {inst = inst, prop = prop, which = which})
  local ok, err = pcall(function() inst[prop] = v end)
  if not ok then logErr("theme bind", tostring(prop) .. " -> " .. tostring(err)) end
  return inst
end

function Theme.bindFn(inst, fn)
  -- bind a custom repaint function instead of a simple property
  table.insert(Theme.BOUND, {inst = inst, fn = fn})
  fn()
  return inst
end

function Theme.accentName()
  local n = CONFIG.accent
  if Theme.ACCENTS[n] then return n end
  return "orange"
end

function Theme.setAccent(name)
  if not Theme.ACCENTS[name] then name = "orange" end
  local pair = Theme.ACCENTS[name]
  Theme.C.accent = pair[1]
  Theme.C.accentSoft = pair[2]
  for i = #Theme.BOUND, 1, -1 do
    local b = Theme.BOUND[i]
    local ok, err
    if b.fn then
      ok, err = pcall(b.fn)
    else
      local v = (b.which == "accentSoft") and pair[2] or pair[1]
      ok, err = pcall(function() b.inst[b.prop] = v end)
    end
    if not ok then logErr("theme repaint", err) end
  end
end

--]] KIT — Yard Ops component library ------------------------------------------------
-- Every repeated interface element is built here once. Presentation only:
-- components read CONFIG through Conf-bound controls and never touch the
-- backend services directly.

function Kit.mk(className, props, parent)
  local inst = Instance.new(className)
  if props then
    for k, v in pairs(props) do
      if k ~= "Parent" then inst[k] = v end
    end
  end
  if parent then inst.Parent = parent end
  return inst
end

function Kit.corner(r, parent)
  return Kit.mk("UICorner", {CornerRadius = UDim.new(0, r or 6)}, parent)
end

function Kit.stroke(color, transparency, thickness, parent)
  return Kit.mk("UIStroke", {
    Color = color or Theme.C.line,
    Transparency = transparency or 0,
    Thickness = thickness or 1,
    ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
  }, parent)
end

-- v3.1: soft vertical gradient (glass sheen). One cheap UIGradient per surface,
-- no post-processing — Android renderer friendly.
function Kit.grad(parent, c1, c2, rotation)
  return Kit.mk("UIGradient", {
    Color = ColorSequence.new(c1, c2),
    Rotation = rotation or 90,
  }, parent)
end

function Kit.padding(px, parent)
  return Kit.mk("UIPadding", {
    PaddingTop = UDim.new(0, px), PaddingBottom = UDim.new(0, px),
    PaddingLeft = UDim.new(0, px), PaddingRight = UDim.new(0, px),
  }, parent)
end

function Kit.paddingSides(px, parent)
  return Kit.mk("UIPadding", {
    PaddingLeft = UDim.new(0, px), PaddingRight = UDim.new(0, px),
  }, parent)
end

-- Tween helper: applies the final state instantly when animations are off.
function Kit.anim(inst, t, props, style)
  if not inst then return end
  if CONFIG.animations ~= false then
    TweenService:Create(inst,
      TweenInfo.new(t or 0.16, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
      props):Play()
  else
    for k, v in pairs(props) do
      pcall(function() inst[k] = v end)
    end
  end
end

function Kit.hoverable(btn, base, hover)
  btn.BackgroundColor3 = base
  btn.MouseEnter:Connect(function()
    if CONFIG.animations ~= false then
      Kit.anim(btn, 0.1, {BackgroundColor3 = hover})
    else
      btn.BackgroundColor3 = hover
    end
  end)
  btn.MouseLeave:Connect(function()
    if CONFIG.animations ~= false then
      Kit.anim(btn, 0.14, {BackgroundColor3 = base})
    else
      btn.BackgroundColor3 = base
    end
  end)
  -- v3.1: touch press feedback — MouseEnter/MouseLeave never fire on Android,
  -- so without this buttons gave zero tap feedback on the target platform.
  btn.InputBegan:Connect(function(io)
    if io.UserInputType == Enum.UserInputType.MouseButton1
        or io.UserInputType == Enum.UserInputType.Touch then
      if CONFIG.animations ~= false then
        Kit.anim(btn, 0.08, {BackgroundColor3 = hover})
      else
        btn.BackgroundColor3 = hover
      end
    end
  end)
  btn.InputEnded:Connect(function(io)
    if io.UserInputType == Enum.UserInputType.MouseButton1
        or io.UserInputType == Enum.UserInputType.Touch then
      if CONFIG.animations ~= false then
        Kit.anim(btn, 0.14, {BackgroundColor3 = base})
      else
        btn.BackgroundColor3 = base
      end
    end
  end)
end

-- Corner bracket motif (HUD reticle corners)
function Kit.brackets(parent, len, thick, inset)
  local arms = {}
  local positions = {
    {UDim2.new(0, -(inset or 0), 0, -(inset or 0)),                             nil,               nil},
    {UDim2.new(1, (inset or 0), 0, -(inset or 0)),                              nil,               nil},
    {UDim2.new(0, -(inset or 0), 1, (inset or 0)),                              nil,               nil},
    {UDim2.new(1, (inset or 0), 1, (inset or 0)),                               nil,               nil},
  }
  for i = 1, 4 do
    local vAnchor = (i == 1 or i == 2) and 0 or 1
    local hAnchor = (i == 1 or i == 3) and 0 or 1
    local corner = Kit.mk("Frame", {
      BackgroundTransparency = 1,
      AnchorPoint = Vector2.new(hAnchor, vAnchor),
      Position = positions[i][1],
      Size = UDim2.new(0, len, 0, len),
      BorderSizePixel = 0,
    }, parent)
    -- horizontal arm along the corner's top/bottom edge
    local h = Kit.mk("Frame", {
      BackgroundColor3 = Theme.C.line,   -- v3.1: silver hairline, orange stays interactive-only
      BackgroundTransparency = 0.25,
      BorderSizePixel = 0,
      Position = (vAnchor == 0) and UDim2.new(0, 0, 0, 0) or UDim2.new(0, 0, 1, -thick),
      Size = UDim2.new(1, 0, 0, thick),
    }, corner)
    -- vertical arm along the corner's left/right edge
    local v = Kit.mk("Frame", {
      BackgroundColor3 = Theme.C.line,
      BackgroundTransparency = 0.25,
      BorderSizePixel = 0,
      Position = (hAnchor == 0) and UDim2.new(0, 0, 0, 0) or UDim2.new(1, -thick, 0, 0),
      Size = UDim2.new(0, thick, 1, 0),
    }, corner)
    Kit.corner(1, h)
    Kit.corner(1, v)
    table.insert(arms, h)
    table.insert(arms, v)
  end
  return arms
end

function Kit.label(parent, text, opts)
  opts = opts or {}
  return Kit.mk("TextLabel", {
    BackgroundTransparency = 1,
    Size = opts.size or UDim2.new(1, 0, 1, 0),
    Position = opts.pos or UDim2.new(0, 0, 0, 0),
    Font = opts.mono and Theme.F.mono or (opts.head and Theme.F.head or Theme.F.body),
    Text = text,
    TextSize = opts.textSize or 12,
    TextColor3 = opts.color or Theme.C.ink2,
    TextXAlignment = opts.align or Enum.TextXAlignment.Left,
    TextYAlignment = opts.yalign or Enum.TextYAlignment.Center,
    TextWrapped = opts.wrap or false,
    TextTruncate = opts.truncate and Enum.TextTruncate.AtEnd or Enum.TextTruncate.None,
    RichText = opts.rich or false,
    LayoutOrder = opts.order or 0,
  }, parent)
end

-- Buttons: kind = "solid" (accent), "line" (accent outline), "ghost" (raised), "danger"
function Kit.button(parent, opts, onClick)
  opts = opts or {}
  local btn = Kit.mk("TextButton", {
    AutoButtonColor = false,
    BackgroundColor3 = Theme.C.raised,
    BorderSizePixel = 0,
    Size = opts.size or UDim2.new(0, 120, 0, 34),
    Position = opts.pos,
    Font = opts.mono and Theme.F.mono or Theme.F.head,
    Text = opts.text or "",
    TextSize = opts.textSize or 12,
    TextColor3 = Theme.C.ink,
    LayoutOrder = opts.order or 0,
  }, parent)
  local kind = opts.kind or "ghost"
  if kind == "solid" then
    Theme.bind(btn, "BackgroundColor3")
    btn.TextColor3 = Theme.C.sunken
    Kit.corner(8, btn)
    Kit.grad(btn, Theme.C.accentSoft, Theme.C.accent)  -- gentle orange gradient
    Kit.hoverable(btn, Theme.C.accent, Theme.C.accentSoft)
  elseif kind == "line" then
    btn.BackgroundTransparency = 1
    btn.TextColor3 = Theme.C.accent
    Theme.bind(Kit.stroke(Theme.C.accent, 0, 1, btn), "Color")
    Kit.corner(8, btn)
    btn.MouseEnter:Connect(function() btn.TextColor3 = Theme.C.accentSoft end)
    btn.MouseLeave:Connect(function() btn.TextColor3 = Theme.C.accent end)
  elseif kind == "danger" then
    btn.BackgroundColor3 = Theme.C.raised
    btn.TextColor3 = Theme.C.err
    Kit.stroke(Theme.C.err, 0.4, 1, btn)
    Kit.corner(8, btn)
    Kit.hoverable(btn, Theme.C.raised, Utils.dim(Theme.C.err, 0.75))
  else -- ghost
    Kit.stroke(Theme.C.lineSoft, 0.2, 1, btn)
    Kit.corner(8, btn)
    Kit.hoverable(btn, Theme.C.raised, Theme.C.line)
  end
  if onClick then
    btn.MouseButton1Click:Connect(function()
      local ok, err = pcall(onClick)
      if not ok then logErr("button", err) end
    end)
  end
  return btn
end

function Kit.iconBtn(parent, glyph, onClick, opts)
  opts = opts or {}
  local btn = Kit.mk("TextButton", {
    AutoButtonColor = false,
    BackgroundColor3 = Theme.C.raised,
    BorderSizePixel = 0,
    Size = UDim2.new(0, opts.size or 36, 0, opts.size or 36),
    Position = opts.pos,
    Font = opts.mono and Theme.F.mono or Theme.F.head,
    Text = glyph or "",
    TextSize = opts.textSize or 13,
    TextColor3 = opts.color or Theme.C.ink2,
    LayoutOrder = opts.order or 0,
  }, parent)
  Kit.corner(8, btn)
  Kit.stroke(Theme.C.lineSoft, 0.2, 1, btn)
  Kit.hoverable(btn, Theme.C.raised, Theme.C.line)
  if onClick then
    btn.MouseButton1Click:Connect(function()
      local ok, err = pcall(onClick)
      if not ok then logErr("iconBtn", err) end
    end)
  end
  return btn
end

function Kit.led(parent, color, size)
  local holder = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Size = UDim2.new(0, size or 8, 0, size or 8),
    Position = UDim2.new(0, 0, 0.5, -(size or 8) / 2),
  }, parent)
  local dot = Kit.mk("Frame", {
    BackgroundColor3 = color or Theme.C.ink3,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 1, 0),
  }, holder)
  Kit.corner((size or 8) / 2, dot)
  local handle = {frame = holder}
  function handle.setColor(c)
    Kit.anim(dot, 0.15, {BackgroundColor3 = c})
  end
  function handle.set(on)
    handle.setColor(on and Theme.C.ok or Theme.C.ink3)
  end
  return handle
end

-- Colored tier tag: mono "T5" chip
function Kit.tierTag(parent, tier)
  local c = Cat.TIER_COLOR[tier] or Theme.C.ink3
  local tag = Kit.mk("TextLabel", {
    BackgroundColor3 = Utils.tierBg(c),
    BorderSizePixel = 0,
    Size = UDim2.new(0, 36, 0, 20),
    Font = Theme.F.mono,
    Text = tier and tier > 0 and ("T" .. tostring(tier)) or "?",
    TextSize = 12,
    TextColor3 = c,
    LayoutOrder = 0,
  }, parent)
  Kit.corner(5, tag)
  Kit.stroke(c, 0.55, 1, tag)
  local handle = {}
  function handle.set(t)
    local cc = Cat.TIER_COLOR[t] or Theme.C.ink3
    tag.Text = t and t > 0 and ("T" .. tostring(t)) or "?"
    tag.TextColor3 = cc
    tag.BackgroundColor3 = Utils.tierBg(cc)
  end
  handle.frame = tag
  return handle
end

-- Toggleable filter chip (auto width)
function Kit.chip(parent, text, opts)
  opts = opts or {}
  local c = opts.color or Theme.C.accent
  local chip = Kit.mk("TextButton", {
    AutoButtonColor = false,
    BackgroundColor3 = Theme.C.surface,
    BorderSizePixel = 0,
    AutomaticSize = Enum.AutomaticSize.X,
    Size = UDim2.new(0, 0, 0, opts.height or 30),
    Font = Theme.F.mono,
    Text = text,
    TextSize = opts.textSize or 12,
    TextColor3 = Theme.C.ink3,
    LayoutOrder = opts.order or 0,
  }, parent)
  Kit.corner(6, chip)
  Kit.paddingSides(12, chip)
  local s = Kit.stroke(Theme.C.lineSoft, 0.2, 1, chip)
  local handle = {btn = chip}
  local function render(active)
    if active then
      chip.BackgroundColor3 = Utils.tierBg(c)
      chip.TextColor3 = c
      s.Color = c
      s.Transparency = 0.3
    else
      chip.BackgroundColor3 = Theme.C.surface
      chip.TextColor3 = Theme.C.ink3
      s.Color = Theme.C.lineSoft
      s.Transparency = 0.2
    end
  end
  render(opts.active == true)
  function handle.setActive(active)
    Kit.anim(chip, 0.12, {BackgroundColor3 = active and Utils.tierBg(c) or Theme.C.surface})
    render(active)
  end
  if opts.onClick then
    chip.MouseButton1Click:Connect(function()
      local ok, err = pcall(opts.onClick)
      if not ok then logErr("chip", err) end
    end)
  end
  handle.render = render
  return handle
end

-- Conf-bound toggle switch row (v3.1: 44/54px rows, 46x26 pill rail, and the
-- WHOLE ROW is the tap target — thumbs were missing the old 36x20 switch).
function Kit.toggle(parent, key, title, hint, order)
  local h = hint and 54 or 44
  local row = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.raised,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 0, h),
    LayoutOrder = order or 0,
  }, parent)
  Kit.corner(10, row)
  Kit.stroke(Theme.C.lineSoft, 0.2, 1, row)
  Kit.label(row, title, {
    pos = UDim2.new(0, 12, 0, hint and 7 or 0),
    size = UDim2.new(1, -72, 0, 16),
    head = true, textSize = 12, color = Theme.C.ink,
  })
  if hint then
    Kit.label(row, hint, {
      pos = UDim2.new(0, 12, 0, 29),
      size = UDim2.new(1, -72, 0, 18),
      textSize = 10, color = Theme.C.ink3, wrap = true,
    })
  end
  local rail = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.lineSoft,
    BorderSizePixel = 0,
    Position = UDim2.new(1, -58, 0.5, -13),
    Size = UDim2.new(0, 46, 0, 26),
  }, row)
  Kit.corner(13, rail)
  local knob = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.ink3,
    BorderSizePixel = 0,
    Size = UDim2.new(0, 20, 0, 20),
    Position = UDim2.new(0, 3, 0.5, -10),
  }, rail)
  Kit.corner(10, knob)

  local handle = {row = row}
  local function render()
    local on = CONFIG[key] == true
    rail.BackgroundColor3 = on and Theme.C.accent or Theme.C.lineSoft
    knob.Position = UDim2.new(0, on and 23 or 3, 0.5, -10)
    knob.BackgroundColor3 = on and Theme.C.ink or Theme.C.ink3
  end
  render()
  handle.render = render
  local hit = Kit.mk("TextButton", {
    BackgroundTransparency = 1,
    Size = UDim2.new(1, 0, 1, 0),
    Text = "",
    AutoButtonColor = false,
    ZIndex = 3,
  }, row)
  hit.MouseButton1Click:Connect(function()
    Conf.set(key, CONFIG[key] ~= true)
  end)
  Conf.listen(key, function(v)
    if CONFIG.animations ~= false then
      Kit.anim(knob, 0.12, {Position = UDim2.new(0, v == true and 23 or 3, 0.5, -10)})
    end
    render()
  end)
  return handle
end

-- Conf-bound slider row (v3.1: 64px row, 6px track with a 28px invisible touch
-- zone so thumbs can grab it, 16px nub; drag listeners self-disconnect with
-- the row so rebuilds no longer leak zombie connections).
function Kit.slider(parent, key, min, max, step, title, fmt, order)
  local row = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.raised,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 0, 64),
    LayoutOrder = order or 0,
  }, parent)
  Kit.corner(10, row)
  Kit.stroke(Theme.C.lineSoft, 0.2, 1, row)
  Kit.label(row, title, {
    pos = UDim2.new(0, 12, 0, 8),
    size = UDim2.new(1, -106, 0, 16),
    head = true, textSize = 12, color = Theme.C.ink, truncate = true,
  })
  local valueLabel = Kit.label(row, "", {
    pos = UDim2.new(1, -96, 0, 8),
    size = UDim2.new(0, 84, 0, 16),
    mono = true, textSize = 12, color = Theme.C.ink2, align = Enum.TextXAlignment.Right,
  })
  local track = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.sunken,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 12, 0, 42),
    Size = UDim2.new(1, -24, 0, 6),
  }, row)
  Kit.corner(3, track)
  local fill = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.accent,
    BorderSizePixel = 0,
    Size = UDim2.new(0.5, 0, 1, 0),
  }, track)
  Kit.corner(3, fill)
  Theme.bind(fill, "BackgroundColor3")
  local nub = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.ink,
    BorderSizePixel = 0,
    Size = UDim2.new(0, 16, 0, 16),
    Position = UDim2.new(0.5, -8, 0.5, -8),
  }, track)
  Kit.corner(8, nub)
  Kit.stroke(Theme.C.bg, 0,  1, nub)

  local value = tonumber(CONFIG[key]) or min
  if value < min then value = min end
  if value > max then value = max end
  local handle = {row = row}
  local function render()
    local rel = (value - min) / math.max(1e-6, max - min)
    rel = math.clamp(rel, 0, 1)
    fill.Size = UDim2.new(rel, 0, 1, 0)
    nub.Position = UDim2.new(rel, -8, 0.5, -8)
    valueLabel.Text = fmt and fmt(value) or tostring(math.floor(value))
  end
  local function setValue(v, notify)
    v = math.clamp(v, min, max)
    v = math.floor((v + step * 0.5) / step) * step
    if v ~= value then
      value = v
      render()
      if notify ~= false then Conf.set(key, v) end
    end
  end
  render()
  handle.render = render
  handle.value = function() return value end

  local dragging = false
  local function setFromX(x)
    local abs = track.AbsolutePosition.X
    local size = math.max(1, track.AbsoluteSize.X)
    local rel = math.clamp((x - abs) / size, 0, 1)
    setValue(min + rel * (max - min), true)
  end
  local function onBegin(io)
    if io.UserInputType == Enum.UserInputType.MouseButton1
        or io.UserInputType == Enum.UserInputType.Touch then
      dragging = true
      setFromX(io.Position.X)
    end
  end
  -- invisible 28px grab zone over the thin track (Android fingers can't hit 6px)
  local zone = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 2, 0, 32),
    Size = UDim2.new(1, -4, 0, 28),
    ZIndex = 2,
  }, row)
  zone.InputBegan:Connect(onBegin)
  track.InputBegan:Connect(onBegin)
  local endConn, moveConn
  endConn = UserInputService.InputEnded:Connect(function(io)
    if io.UserInputType == Enum.UserInputType.MouseButton1
        or io.UserInputType == Enum.UserInputType.Touch then
      dragging = false
    end
  end)
  moveConn = UserInputService.InputChanged:Connect(function(io)
    if dragging and (io.UserInputType == Enum.UserInputType.MouseMovement
        or io.UserInputType == Enum.UserInputType.Touch) then
      setFromX(io.Position.X)
    end
  end)
  bind(endConn)
  bind(moveConn)
  row.Destroying:Connect(function()
    dragging = false
    pcall(function() endConn:Disconnect() end)
    pcall(function() moveConn:Disconnect() end)
  end)
  Conf.listen(key, function(v)
    v = tonumber(v) or value
    if v ~= value then
      value = math.clamp(v, min, max)
      render()
    end
  end)
  return handle
end

-- Conf-bound inline-expanding dropdown (v3.1: 44px trigger, 34px option rows —
-- touch-friendly; the closed height now respects the caller's own row height
-- instead of snapping back to a hardcoded value).
function Kit.dropdown(parent, key, options, title, onChanged, order)
  local holder = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.raised,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 0, 44),
    LayoutOrder = order or 0,
  }, parent)
  Kit.corner(10, holder)
  Kit.stroke(Theme.C.lineSoft, 0.2, 1, holder)

  local current = tostring(CONFIG[key] or "")
  local currentLabel = options[1] and options[1].label or current
  for i = 1, #options do
    if tostring(options[i].value) == current then currentLabel = options[i].label end
  end

  local button = Kit.mk("TextButton", {
    BackgroundTransparency = 1,
    Size = UDim2.new(1, 0, 1, 0),
    Font = Theme.F.mono,
    Text = (title and (title .. " // ") or "") .. currentLabel,
    TextColor3 = Theme.C.ink,
    TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left,
    AutoButtonColor = false,
  }, holder)
  Kit.paddingSides(12, button)

  local panel = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.raised,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 0, 1, 4),
    Size = UDim2.new(1, 0, 0, #options * 34 + 10),
    Visible = false,
    ZIndex = 6,
  }, holder)
  Kit.corner(10, panel)
  Kit.stroke(Theme.C.line, 0.1, 1, panel)
  Kit.mk("UIListLayout", {
    Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder,
  }, panel)

  local handle = {row = holder}
  local open = false
  local baseH = holder.Size.Y.Offset
  local function setHeight(hx)
    local w = holder.Size
    holder.Size = UDim2.new(w.Scale, w.Offset, 0, hx)
  end
  local function close()
    open = false
    panel.Visible = false
    setHeight(baseH)
  end
  local function toggle()
    open = not open
    panel.Visible = open
    if open then
      baseH = holder.Size.Y.Offset
      setHeight(baseH + 4 + #options * 34 + 10)
    else
      setHeight(baseH)
    end
  end
  button.MouseButton1Click:Connect(toggle)

  local function select(opt)
    currentLabel = opt.label
    button.Text = (title and (title .. " // ") or "") .. opt.label
    Conf.set(key, opt.value)
    if onChanged then pcall(onChanged, opt.value) end
    close()
  end
  for i = 1, #options do
    local opt = options[i]
    local btn = Kit.mk("TextButton", {
      BackgroundColor3 = Theme.C.raised,
      BackgroundTransparency = 1,
      Size = UDim2.new(1, 0, 0, 34),
      Font = Theme.F.mono,
      Text = opt.label,
      TextColor3 = Theme.C.ink3,
      TextSize = 12,
      TextXAlignment = Enum.TextXAlignment.Left,
      LayoutOrder = i,
      AutoButtonColor = false,
      ZIndex = 6,
    }, panel)
    Kit.paddingSides(10, btn)
    Kit.corner(6, btn)
    btn.MouseEnter:Connect(function() btn.TextColor3 = Theme.C.accent end)
    btn.MouseLeave:Connect(function() btn.TextColor3 = Theme.C.ink3 end)
    -- touch press feedback: highlight the row while the finger is down
    btn.InputBegan:Connect(function(io)
      if io.UserInputType == Enum.UserInputType.MouseButton1
          or io.UserInputType == Enum.UserInputType.Touch then
        btn.BackgroundColor3 = Theme.C.sunken
        btn.BackgroundTransparency = 0
        btn.TextColor3 = Theme.C.accent
      end
    end)
    btn.InputEnded:Connect(function(io)
      if io.UserInputType == Enum.UserInputType.MouseButton1
          or io.UserInputType == Enum.UserInputType.Touch then
        btn.BackgroundTransparency = 1
        btn.TextColor3 = Theme.C.ink3
      end
    end)
    btn.MouseButton1Click:Connect(function() select(opt) end)
  end
  handle.close = close
  return handle
end

-- Conf-bound segmented control
function Kit.segment(parent, key, options, title, onChanged, order)
  local row = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.raised,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 0, 44),
    LayoutOrder = order or 0,
  }, parent)
  Kit.corner(10, row)
  Kit.stroke(Theme.C.lineSoft, 0.2, 1, row)
  local leftPad = 10
  if title then
    Kit.label(row, title, {
      pos = UDim2.new(0, 10, 0, 0),
      size = UDim2.new(0, 90, 1, 0),
      mono = true, textSize = 10, color = Theme.C.ink3,
    })
    leftPad = 104
  end
  local segHolder = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, leftPad, 0, 5),
    Size = UDim2.new(1, -leftPad - 10, 1, -10),
  }, row)
  local segList = Kit.mk("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder,
  }, segHolder)

  local buttons = {}
  local function render()
    for i = 1, #options do
      local btn = buttons[i]
      if btn then
        local active = CONFIG[key] == options[i].value
        btn.btn.BackgroundColor3 = active and Theme.C.accent or Theme.C.sunken
        btn.btn.TextColor3 = active and Theme.C.sunken or Theme.C.ink3
        btn.indicator.BackgroundTransparency = active and 0 or 1
      end
    end
  end
  for i = 1, #options do
    local opt = options[i]
    local btn = Kit.mk("TextButton", {
      AutoButtonColor = false,
      BackgroundColor3 = Theme.C.sunken,
      BorderSizePixel = 0,
      Size = UDim2.new(1 / #options, -6, 1, 0),
      Font = Theme.F.mono,
      Text = opt.label,
      TextSize = 11,
      TextColor3 = Theme.C.ink3,
      LayoutOrder = i,
    }, segHolder)
    Kit.corner(8, btn)
    local indicator = Kit.mk("Frame", {
      BackgroundColor3 = Theme.C.accentSoft,
      BorderSizePixel = 0,
      AnchorPoint = Vector2.new(0.5, 1),
      Position = UDim2.new(0.5, 0, 1, -1),
      Size = UDim2.new(0, 14, 0, 2),
      BackgroundTransparency = 1,
    }, btn)
    Theme.bind(indicator, "BackgroundColor3", "accentSoft")
    buttons[i] = {btn = btn, indicator = indicator}
    btn.MouseButton1Click:Connect(function()
      Conf.set(key, opt.value)
      if onChanged then pcall(onChanged, opt.value) end
    end)
  end
  render()
  Conf.listen(key, render)
  -- accent changes repaint active segments through render() (single bound fn,
  -- no per-button registry growth)
  Theme.bindFn(row, render)
  local handle = {row = row, render = render}
  return handle
end

-- Titled panel with fixed height (caller controls layout precisely)
function Kit.panel(parent, title, order, height)
  local frame = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.surface,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 0, height),
    LayoutOrder = order or 0,
    ClipsDescendants = true,
  }, parent)
  Kit.corner(12, frame)
  Kit.stroke(Theme.C.lineSoft, 0.15, 1, frame)
  Kit.grad(frame, Theme.C.raised, Theme.C.surface)  -- v3.1: gentle glass sheen
  local slash = Kit.label(frame, "//", {
    pos = UDim2.new(0, 10, 0, 5),
    size = UDim2.new(0, 14, 0, 14),
    mono = true, textSize = 11, color = Theme.C.accent,
  })
  Theme.bind(slash, "TextColor3")
  local titleText = Kit.label(frame, title or "", {
    pos = UDim2.new(0, 24, 0, 5),
    size = UDim2.new(1, -34, 0, 14),
    mono = true, textSize = 11, color = Theme.C.ink3,
  })
  local content = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 0, 0, 24),
    Size = UDim2.new(1, 0, 1, -24),
  }, frame)
  local handle = {frame = frame, content = content}
  function handle.setTitle(t)
    titleText.Text = t
  end
  return handle
end

-- ScrollingFrame with vertical list layout and auto canvas
function Kit.scroll(parent, opts)
  opts = opts or {}
  local sf = Kit.mk("ScrollingFrame", {
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    Position = opts.pos or UDim2.new(0, 0, 0, 0),
    Size = opts.size or UDim2.new(1, 0, 1, 0),
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ScrollingDirection = Enum.ScrollingDirection.Y,
    ScrollBarThickness = 4,
    ScrollBarImageTransparency = 0.2,
    ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
    LayoutOrder = opts.order or 0,
  }, parent)
  Theme.bind(sf, "ScrollBarImageColor3")
  Kit.mk("UIListLayout", {
    Padding = UDim.new(0, opts.padding or 8),
    SortOrder = Enum.SortOrder.LayoutOrder,
  }, sf)
  return sf
end

-- UIGridLayout container with auto height
function Kit.grid(parent, cellSize, gap)
  local frame = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
  }, parent)
  Kit.mk("UIGridLayout", {
    CellSize = cellSize or UDim2.new(0.5, -5, 0, 100),
    CellPadding = gap or UDim2.new(0, 10, 0, 10),
    SortOrder = Enum.SortOrder.LayoutOrder,
  }, frame)
  return frame
end

-- Debounced search box (trailing-edge flush reads the latest text; no drops)
function Kit.search(parent, placeholder, onChanged, order)
  local box = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.sunken,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 0, 40),
    LayoutOrder = order or 0,
  }, parent)
  Kit.corner(8, box)
  Kit.stroke(Theme.C.lineSoft, 0.2, 1, box)
  local hint = Kit.label(box, "SEARCH", {
    pos = UDim2.new(0, 8, 0, 0),
    size = UDim2.new(0, 52, 1, 0),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  local input = Kit.mk("TextBox", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 64, 0, 0),
    Size = UDim2.new(1, -70, 1, 0),
    Font = Theme.F.body,
    PlaceholderText = placeholder or "name...",
    Text = "",
    TextColor3 = Theme.C.ink,
    PlaceholderColor3 = Theme.C.ink3,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Left,
    ClearTextOnFocus = false,
  }, box)
  local pending = false
  input:GetPropertyChangedSignal("Text"):Connect(function()
    if pending then return end
    pending = true
    Tasks.delay(0.2, function()
      pending = false
      if input.Parent and onChanged then
        local ok, err = pcall(onChanged, input.Text)
        if not ok then logErr("search", err) end
      end
    end)
  end)
  input.FocusLost:Connect(function()
    if onChanged then pcall(onChanged, input.Text) end
  end)
  local handle = {frame = box, input = input}
  function handle.setText(t)
    input.Text = t or ""
  end
  return handle
end

-- Vehicle image panel: brightened showcase render or tier monogram fallback
function Kit.imagePanel(parent, imageId, fallbackText)
  local frame = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.sunken,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 1, 0),
  }, parent)
  Kit.corner(8, frame)
  Kit.stroke(Theme.C.lineSoft, 0.2, 1, frame)
  local img = Kit.mk("ImageLabel", {
    BackgroundTransparency = 1,
    Size = UDim2.new(1, -8, 1, -8),
    Position = UDim2.new(0, 4, 0, 4),
    Image = imageId and ("rbxassetid://" .. tostring(imageId)) or "",
    ImageColor3 = Color3.new(1.3, 1.26, 1.2),  -- brighten the dark catalog renders
    ScaleType = Enum.ScaleType.Fit,
  }, frame)
  local mono = Kit.label(frame, fallbackText or "?", {
    size = UDim2.new(1, 0, 1, 0),
    head = true, textSize = 26, color = Theme.C.ink3,
    align = Enum.TextXAlignment.Center,
  })
  mono.Visible = (imageId == nil)
  local handle = {}
  function handle.setImage(id, fallback)
    if id then
      img.Image = "rbxassetid://" .. tostring(id)
      img.Visible = true
      mono.Visible = false
    else
      img.Visible = false
      mono.Text = fallback or "?"
      mono.Visible = true
    end
  end
  handle.frame = frame
  handle.label = mono
  return handle
end

-- Big value tile (dashboards)
function Kit.statTile(parent, order)
  local tile = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.surface,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 0, 78),
    LayoutOrder = order or 0,
    ClipsDescendants = true,
  }, parent)
  Kit.corner(10, tile)
  Kit.stroke(Theme.C.lineSoft, 0.15, 1, tile)
  Kit.grad(tile, Theme.C.raised, Theme.C.surface)
  local tick = Kit.mk("Frame", {  -- accent tick, top-left
    BackgroundColor3 = Theme.C.accent,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 10, 0, 0),
    Size = UDim2.new(0, 22, 0, 2),
  }, tile)
  Theme.bind(tick, "BackgroundColor3")
  Kit.label(tile, "", {  -- title (set via handle)
    pos = UDim2.new(0, 12, 0, 10),
    size = UDim2.new(1, -24, 0, 12),
    mono = true, textSize = 9, color = Theme.C.ink3,
  })
  local value = Kit.label(tile, "--", {
    pos = UDim2.new(0, 12, 0, 24),
    size = UDim2.new(1, -24, 0, 26),
    head = true, textSize = 20, color = Theme.C.ink, truncate = true,
  })
  local sub = Kit.label(tile, "", {
    pos = UDim2.new(0, 12, 0, 54),
    size = UDim2.new(1, -24, 0, 14),
    mono = true, textSize = 10, color = Theme.C.ink3, truncate = true,
  })
  local handle = {frame = tile, value = value, sub = sub}
  local titleLabel = tile:FindFirstChildOfClass("TextLabel")
  function handle.setTitle(t)
    if titleLabel then titleLabel.Text = t end
  end
  function handle.set(text, subText, tone)
    value.Text = text
    value.TextColor3 = tone or Theme.C.ink
    sub.Text = subText or ""
  end
  function handle.setClick(fn)
    tile.InputBegan:Connect(function(io)
      if io.UserInputType == Enum.UserInputType.MouseButton1
          or io.UserInputType == Enum.UserInputType.Touch then
        local ok, err = pcall(fn)
        if not ok then logErr("tile click", err) end
      end
    end)
  end
  return handle
end

-- Label/value spec row (data sheets)
function Kit.specRow(parent, title, order)
  local row = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Size = UDim2.new(1, 0, 0, 24),
    LayoutOrder = order or 0,
  }, parent)
  Kit.label(row, title, {
    size = UDim2.new(0.55, 0, 1, 0),
    body = true, textSize = 12, color = Theme.C.ink2, truncate = true,
  })
  local value = Kit.label(row, "--", {
    pos = UDim2.new(0.55, 0, 0, 0),
    size = UDim2.new(0.45, 0, 1, 0),
    mono = true, textSize = 12, color = Theme.C.ink,
    align = Enum.TextXAlignment.Right, truncate = true,
  })
  local handle = {frame = row, value = value}
  function handle.set(text, tone)
    value.Text = text
    value.TextColor3 = tone or Theme.C.ink
  end
  return handle
end

function Kit.emptyState(parent, text, order)
  local holder = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Size = UDim2.new(1, 0, 0, 44),
    LayoutOrder = order or 0,
  }, parent)
  local slash = Kit.label(holder, "//", {
    pos = UDim2.new(0, 0, 0.5, -8),
    size = UDim2.new(1, 0, 0, 16),
    mono = true, textSize = 11, color = Theme.C.accent,
    align = Enum.TextXAlignment.Center,
  })
  Theme.bind(slash, "TextColor3")
  Kit.label(holder, text, {
    pos = UDim2.new(0, 0, 0.5, 6),
    size = UDim2.new(1, 0, 0, 14),
    body = true, textSize = 11, color = Theme.C.ink3,
    align = Enum.TextXAlignment.Center, wrap = true,
  })
  return holder
end

-- Modal dialog: cfg = {title, rows = {{label, value, color}}, body, buttons = {{label, kind, callback}}, dismiss}
function Kit.modal(parent, cfg)
  local overlay = Kit.mk("TextButton", {
    Name = "ModalOverlay",
    AutoButtonColor = false,
    BackgroundColor3 = Theme.C.sunken,
    BackgroundTransparency = 0.45,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 1, 0),
    Text = "",
    ZIndex = 50,
  }, parent)

  local panel = Kit.mk("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(0.5, 0, 0.5, 0),
    BackgroundColor3 = Theme.C.raised,
    BorderSizePixel = 0,
    Size = UDim2.new(0.88, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    ZIndex = 51,
  }, overlay)
  -- v3.1: responsive — 88% of the console canvas, capped at 430px (desktop) and
  -- floored at 260px so narrow phone canvases never clip the dialog
  Kit.mk("UISizeConstraint", {
    MaxSize = Vector2.new(430, math.huge),
    MinSize = Vector2.new(260, 0),
  }, panel)
  Kit.corner(14, panel)
  Kit.grad(panel, Color3.fromRGB(27, 28, 34), Theme.C.raised)
  Theme.bind(Kit.stroke(Theme.C.accent, 0.45, 1, panel), "Color")
  Kit.brackets(panel, 10, 1, 5)
  Kit.padding(16, panel)

  Kit.label(panel, cfg.title or "", {
    size = UDim2.new(1, 0, 0, 22),
    head = true, textSize = 15, color = Theme.C.ink, order = 1,
  })
  Kit.mk("UIListLayout", {
    Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder,
  }, panel)

  if cfg.body then
    Kit.label(panel, cfg.body, {
      size = UDim2.new(1, 0, 0, 34),
      textSize = 12, color = Theme.C.ink2, wrap = true, order = 2,
    })
  end
  if cfg.rows then
    for i = 1, #cfg.rows do
      local r = cfg.rows[i]
      local rowFrame = Kit.mk("Frame", {
        BackgroundColor3 = Theme.C.sunken,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 34),
        LayoutOrder = 2 + i,
        ZIndex = 51,
      }, panel)
      Kit.corner(6, rowFrame)
      Kit.paddingSides(10, rowFrame)
      Kit.label(rowFrame, r.label or "", {
        size = UDim2.new(0.58, 0, 1, 0),
        body = true, textSize = 12, color = Theme.C.ink2,
      })
      Kit.label(rowFrame, r.value or "", {
        pos = UDim2.new(0.58, 0, 0, 0),
        size = UDim2.new(0.42, 0, 1, 0),
        mono = true, textSize = 12, color = r.color or Theme.C.ink,
        align = Enum.TextXAlignment.Right, truncate = true,
      })
    end
  end

  local btnRow = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Size = UDim2.new(1, 0, 0, 40),
    LayoutOrder = 100,
    ZIndex = 51,
  }, panel)
  Kit.mk("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 8),
    HorizontalAlignment = Enum.HorizontalAlignment.Right,
    SortOrder = Enum.SortOrder.LayoutOrder,
  }, btnRow)

  local buttons = cfg.buttons or { {label = "CLOSE"} }
  for i = 1, #buttons do
    local b = buttons[i]
    Kit.button(btnRow, {text = b.label, kind = b.kind or "ghost", mono = true,
      size = UDim2.new(0, 112, 1, 0), order = i}, function()
      overlay:Destroy()
      if b.callback then pcall(b.callback) end
    end)
  end
  -- touch support: tap the scrim to dismiss (MouseButton1Click covers touch)
  overlay.MouseButton1Click:Connect(function()
    if cfg.dismiss ~= false then overlay:Destroy() end
  end)
  if CONFIG.animations ~= false then
    local sc = Kit.mk("UIScale", {Scale = 0.92}, panel)
    Kit.anim(sc, 0.18, {Scale = 1}, Enum.EasingStyle.Back)
  end
  return overlay
end

--]] HUD — Yard Ops console shell -----------------------------------------------------
-- Owns: window lifecycle, command bar, module tabs, stage + page routing,
-- status footer, minimized badge, ticker toasts, spawn alert cards, modals,
-- backdrop blur, viewport fitting, drag interactions.
-- Pages are registered via HUD.registerPage and built lazily on first visit.

HUD.gui = nil
HUD.root = nil
HUD.scale = nil
HUD.stage = nil
HUD.strip = nil
HUD.indicator = nil
HUD.tabBtns = {}      -- [pageId] = {btn, underline}
HUD.pages = {}        -- registered page defs
HUD.activePage = nil
HUD.open = false
HUD.blur = nil
HUD.refs = {}
HUD.feedGui = nil
HUD.sfx = nil
HUD.alertStack = nil
HUD.tickerLayer = nil
HUD.miniGui = nil
HUD.miniBadge = nil
HUD.backdrop = nil     -- v3.1: non-blocking glass scrim behind the console
HUD.canvasW, HUD.canvasH = 820, 560  -- v3.1: live logical canvas (shrinks on phones)
HUD.compact = false    -- v3.1: narrow-canvas mode (portrait phones)
HUD.kbPrevY = nil      -- v3.1: window Y before the on-screen keyboard lifted it

function HUD.isOpen()
  return HUD.open == true and HUD.root and HUD.root.Parent ~= nil
end

function HUD.registerPage(def)
  table.insert(HUD.pages, def)
end

local function viewportSize()
  local cam = Workspace.CurrentCamera
  return cam and cam.ViewportSize or Vector2.new(1280, 720)
end

-- v3.1: keep the whole console inside the visible screen at all times — the
-- window can never be dragged (or rotated) half off-screen on Android.
function HUD.clampRoot()
  if not HUD.root then return end
  local scale = (HUD.scale and HUD.scale.Scale) or 1
  local vp = viewportSize()
  local rw = (HUD.canvasW or 820) * scale
  local rh = (HUD.canvasH or 560) * scale
  local minX = math.min(rw / 2 + 4, vp.X / 2)
  local maxX = math.max(vp.X - rw / 2 - 4, vp.X / 2)
  local minY = math.min(rh / 2 + 4, vp.Y / 2)
  local maxY = math.max(vp.Y - rh / 2 - 4, vp.Y / 2)
  local pos = HUD.root.Position
  local ox = math.clamp(pos.X.Offset, minX - vp.X / 2, maxX - vp.X / 2)
  local oy = math.clamp(pos.Y.Offset, minY - vp.Y / 2, maxY - vp.Y / 2)
  if ox ~= pos.X.Offset or oy ~= pos.Y.Offset then
    HUD.root.Position = UDim2.new(0.5, ox, 0.5, oy)
  end
end

-- v3.1: narrow-canvas mode — on portrait phones the topbar sheds its live
-- readouts (they live in the pages anyway) so nothing ever overlaps.
function HUD.applyCompact()
  local r = HUD.refs
  if not (r and r.compactHide) then return end
  local hide = HUD.compact == true
  for i = 1, #r.compactHide do
    r.compactHide[i].Visible = not hide
  end
end

-- v3.1: ANDROID-FIRST SIZING. v3.0 rendered a fixed 820x560 desktop window
-- scaled by min(vw/880, vh/620) — on a 915x412 landscape phone that was a
-- 0.66 scale, turning every 12px label into 8px type. Now the canvas itself
-- shrinks (480-820px wide) so the layout reflows at full size, and the render
-- scale never drops below 0.8 automatically (the uiScale setting stays a user
-- preference above that floor).
function HUD.applyScale(v)
  local vp = viewportSize()
  local user = tonumber(v) or tonumber(CONFIG.uiScale) or 1
  local fit = math.min(1, vp.X / 900, vp.Y / 640)
  local autoFit = math.clamp(fit, 0.8, 1)   -- auto shrink floor: readable text
  local scale = math.clamp(user * autoFit, 0.6, 1.25)
  local w = math.clamp(math.min(820, (vp.X * 0.96) / scale), 480, 820)
  local h = math.clamp(math.min(560, (vp.Y * 0.92) / scale), 430, 560)
  HUD.canvasW, HUD.canvasH = w, h
  HUD.compact = w < 640
  if HUD.root then
    HUD.root.Size = UDim2.new(0, w, 0, h)
  end
  if HUD.scale then HUD.scale.Scale = scale end
  HUD.clampRoot()
  HUD.applyCompact()
end

-- v3.1: the on-screen keyboard covers the lower ~45% of an Android screen.
-- While it is up, lift the console to the top of the screen and remember the
-- previous position; restore when it hides. All access is pcall-guarded from
-- the caller (the property does not exist on desktop platforms).
function HUD.onKeyboard(visible)
  if not (HUD.root and HUD.root.Visible) then return end
  local scale = (HUD.scale and HUD.scale.Scale) or 1
  local vp = viewportSize()
  local rh = (HUD.canvasH or 560) * scale
  if visible then
    if HUD.kbPrevY == nil then
      local curY = HUD.root.Position.Y.Offset
      local off = (10 + rh / 2) - vp.Y / 2   -- window top pinned 10px from edge
      if off >= curY then return end         -- already high enough; nothing to do
      HUD.kbPrevY = curY
      if CONFIG.animations ~= false then
        Kit.anim(HUD.root, 0.18, {Position = UDim2.new(0.5, HUD.root.Position.X.Offset, 0.5, off)})
      else
        HUD.root.Position = UDim2.new(0.5, HUD.root.Position.X.Offset, 0.5, off)
      end
    end
  else
    if HUD.kbPrevY ~= nil then
      local py = HUD.kbPrevY
      HUD.kbPrevY = nil
      if CONFIG.animations ~= false then
        Kit.anim(HUD.root, 0.18, {Position = UDim2.new(0.5, HUD.root.Position.X.Offset, 0.5, py)})
      else
        HUD.root.Position = UDim2.new(0.5, HUD.root.Position.X.Offset, 0.5, py)
      end
    end
  end
end

function HUD.applyBlur(on)
  -- v3.1 ANDROID GUARD: BlurEffect is a full-screen post-process pass. On the
  -- mobile renderer it is both expensive and unreliable, so touch devices
  -- never get one — the glass look comes from the scrim + layered surfaces.
  if IS_TOUCH then
    if HUD.blur then HUD.blur.Enabled = false end
    return
  end
  if on then
    if not (HUD.blur and HUD.blur.Parent) then
      local ok = pcall(function()
        HUD.blur = Instance.new("BlurEffect")
        HUD.blur.Name = "ZENX_Blur"
        HUD.blur.Size = 12
        HUD.blur.Enabled = false
        HUD.blur.Parent = Lighting
      end)
      if not ok then HUD.blur = nil end
    end
    if HUD.blur then HUD.blur.Enabled = HUD.isOpen() end
  else
    if HUD.blur then HUD.blur.Enabled = false end
  end
end

function HUD.applyNotifPosition()
  if not HUD.alertStack then return end
  -- v3.1: on touch devices keep spawn cards clear of Roblox's mobile jump
  -- button / thumbstick zone at the bottom-right of the screen.
  local bottom = IS_TOUCH and -118 or -16
  if CONFIG.notifPosition == "Left" then
    HUD.alertStack.AnchorPoint = Vector2.new(0, 1)
    HUD.alertStack.Position = UDim2.new(0, 16, 1, bottom)
  else
    HUD.alertStack.AnchorPoint = Vector2.new(1, 1)
    HUD.alertStack.Position = UDim2.new(1, -16, 1, bottom)
  end
end

-- Ticker toast (bottom-center feed GUI; visible even when the console is hidden)
function HUD.toast(msg, kind)
  if not (HUD.tickerLayer and HUD.tickerLayer.Parent) then return end
  local color = Theme.C.ink2
  if kind == "success" then color = Theme.C.ok end
  if kind == "error" then color = Theme.C.err end
  if kind == "info" then color = Theme.C.accent end
  local card = Kit.mk("Frame", {
    Name = "Ticker",
    BackgroundColor3 = Theme.C.raised,
    BorderSizePixel = 0,
    Size = UDim2.new(0, math.min(360, math.max(200, viewportSize().X - 24)), 0, 34),
    LayoutOrder = math.floor(-os.clock() * 1000),
  }, HUD.tickerLayer)
  Kit.corner(10, card)
  Kit.stroke(Theme.C.line, 0.2, 1, card)
  local led = Kit.mk("Frame", {
    BackgroundColor3 = color,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 10, 0.5, -3),
    Size = UDim2.new(0, 6, 0, 6),
  }, card)
  Kit.corner(3, led)
  Kit.label(card, tostring(msg), {
    pos = UDim2.new(0, 26, 0, 0),
    size = UDim2.new(1, -34, 1, 0),
    mono = true, textSize = 12, color = Theme.C.ink,
    truncate = true,
  })
  if CONFIG.animations ~= false then
    local sc = Kit.mk("UIScale", {Scale = 0.9}, card)
    Kit.anim(sc, 0.18, {Scale = 1}, Enum.EasingStyle.Back)
  end
  Tasks.delay(2.6, function()
    if card.Parent then
      if CONFIG.animations ~= false then
        Kit.anim(card, 0.22, {BackgroundTransparency = 1}, Enum.EasingStyle.Quad)
        for _, c in ipairs(card:GetChildren()) do
          if c:IsA("TextLabel") then Kit.anim(c, 0.22, {TextTransparency = 1}) end
        end
        Tasks.delay(0.24, function() card:Destroy() end)
      else
        card:Destroy()
      end
    end
  end)
end

-- Spawn alert card (edge stack; the "Notifier" feature of v2.x, restyled)
function HUD.alertCard(rec)
  if not (HUD.alertStack and HUD.alertStack.Parent) then return end
  local tierColor = Cat.TIER_COLOR[rec.tier] or Theme.C.ink3
  local card = Kit.mk("Frame", {
    Name = "AlertCard",
    BackgroundColor3 = Theme.C.raised,
    BackgroundTransparency = 0.06,
    BorderSizePixel = 0,
    Size = UDim2.new(0, math.min(320, math.max(220, viewportSize().X - 24)), 0, 84),
    LayoutOrder = rec.order or 0,
    ClipsDescendants = true,
  }, HUD.alertStack)
  Kit.corner(12, card)
  Kit.grad(card, Theme.C.raised, Theme.C.surface)
  Kit.stroke(tierColor, 0.5, 1, card)

  Kit.mk("Frame", {  -- tier edge
    BackgroundColor3 = tierColor,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 0, 0, 0),
    Size = UDim2.new(0, 3, 1, 0),
  }, card)

  local imgHolder = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.sunken,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 10, 0, 10),
    Size = UDim2.new(0, 64, 0, 64),
  }, card)
  Kit.corner(4, imgHolder)
  if rec.image then
    Kit.mk("ImageLabel", {
      BackgroundTransparency = 1,
      Size = UDim2.new(1, -6, 1, -6),
      Position = UDim2.new(0, 3, 0, 3),
      Image = "rbxassetid://" .. tostring(rec.image),
      ImageColor3 = Color3.new(1.3, 1.26, 1.2),
      ScaleType = Enum.ScaleType.Fit,
    }, imgHolder)
  else
    Kit.label(imgHolder, "T" .. tostring(rec.tier), {
      size = UDim2.new(1, 0, 1, 0),
      head = true, textSize = 18, color = tierColor,
      align = Enum.TextXAlignment.Center,
    })
  end

  local led = Kit.led(card, Theme.C.accent, 6)
  led.frame.Position = UDim2.new(0, 82, 0, 11)
  Kit.label(card, "SPAWN DETECTED", {
    pos = UDim2.new(0, 96, 0, 8),
    size = UDim2.new(1, -104, 0, 13),
    mono = true, textSize = 9, color = Theme.C.ink3,
  })
  Kit.label(card, rec.name or "?", {
    pos = UDim2.new(0, 86, 0, 22),
    size = UDim2.new(1, -96, 0, 16),
    head = true, textSize = 13, color = Theme.C.ink, truncate = true,
  })
  Kit.label(card, (rec.price and rec.price > 0) and (Utils.fmtMoney(rec.price) .. "  ·  " .. (rec.location or "?")) or (rec.location or "?"), {
    pos = UDim2.new(0, 86, 0, 40),
    size = UDim2.new(1, -96, 0, 13),
    mono = true, textSize = 10, color = Theme.C.ink2, truncate = true,
  })
  Kit.label(card, rec.time or "", {
    pos = UDim2.new(0, 86, 0, 58),
    size = UDim2.new(1, -96, 0, 12),
    mono = true, textSize = 9, color = Theme.C.ink3,
  })
  local closeBtn = Kit.iconBtn(card, "x", function() card:Destroy() end,
    {pos = UDim2.new(1, -34, 0, 8), size = 26, textSize = 12, mono = true})
  closeBtn.BackgroundTransparency = 1
  closeBtn.TextColor3 = Theme.C.ink3

  if CONFIG.animations ~= false then
    local sc = Kit.mk("UIScale", {Scale = 0.9}, card)
    Kit.anim(sc, 0.2, {Scale = 1}, Enum.EasingStyle.Back)
  end

  -- cap on-screen cards: drop the oldest beyond notifMax
  local kids = {}
  for _, c in ipairs(HUD.alertStack:GetChildren()) do
    if c.Name == "AlertCard" then table.insert(kids, c) end
  end
  while #kids > (CONFIG.notifMax or 4) do
    local oldest = table.remove(kids, 1)
    pcall(function() oldest:Destroy() end)
  end

  -- auto dismiss after notifDuration
  Tasks.delay(tonumber(CONFIG.notifDuration) or 6, function()
    if card.Parent then
      if CONFIG.animations ~= false then
        Kit.anim(card, 0.2, {BackgroundTransparency = 1})
        for _, c in ipairs(card:GetChildren()) do
          if c:IsA("TextLabel") then Kit.anim(c, 0.2, {TextTransparency = 1}) end
          if c:IsA("Frame") then Kit.anim(c, 0.2, {BackgroundTransparency = 1}) end
        end
        Tasks.delay(0.22, function() card:Destroy() end)
      else
        card:Destroy()
      end
    end
  end)
end

function HUD.modal(cfg)
  if HUD.root then return Kit.modal(HUD.root, cfg) end
  return nil
end

-- Top bar / footer live readouts -----------------------------------------------
function HUD.refreshTopbar()
  local r = HUD.refs
  if not (r.topLive and r.topCash) then return end
  local live, avail = LiveV.liveTotals()
  r.topLive.Text = "LIVE " .. tostring(live)
  r.topAvail.Text = "FREE " .. tostring(avail)
  local m = Profile.money()
  r.topCash.Text = (m and ("CASH " .. Utils.fmtMoney(m))) or "CASH --"
  if r.led then r.led.set(Profile.isConnected()) end
end

function HUD.refreshFooter()
  local r = HUD.refs
  if not r.footerCfg then return end
  r.footerCfg.Text = "CFG // " .. Conf.persistStatus()
  r.footerData.Text = "DATA // " .. (Profile.isConnected() and "REPLICA LIVE" or "CONNECTING")
  if r.footerClock then r.footerClock.Text = Utils.clockText() end
end

function HUD.miniSetLive(n)
  if HUD.miniLive and HUD.miniLive.Parent then
    HUD.miniLive.Text = tostring(n) .. " LIVE"
  end
end

-- Tab indicator -------------------------------------------------------------------
function HUD.slideIndicator()
  if not (HUD.indicator and HUD.indicator.Parent) then return end
  local def = nil
  for i = 1, #HUD.pages do
    if HUD.pages[i].id == HUD.activePage then def = HUD.pages[i] end
  end
  local t = def and HUD.tabBtns[def.id]
  if not (t and t.btn.Parent) then return end
  local stripPos = HUD.strip.AbsolutePosition.X
  local tabPos = t.btn.AbsolutePosition.X
  local width = t.btn.AbsoluteSize.X
  if stripPos == 0 and tabPos == 0 then return end  -- not laid out yet
  HUD.indicator.Position = UDim2.new(0, tabPos - stripPos, 1, -3)
  HUD.indicator.Size = UDim2.new(0, width, 0, 3)
end

-- Page routing --------------------------------------------------------------------
function HUD.go(pageId)
  HUD.activePage = pageId
  local activeDef = nil
  for i = 1, #HUD.pages do
    local def = HUD.pages[i]
    local active = def.id == pageId
    if def.frame then def.frame.Visible = active end
    local t = HUD.tabBtns[def.id]
    if t and t.btn.Parent then
      t.btn.TextColor3 = active and Theme.C.ink or Theme.C.ink3
      t.underline.BackgroundTransparency = active and 0 or 1
    end
    if active then
      activeDef = def
      if not def.built and def.build and def.frame then
        local ok, err = pcall(def.build, def.frame)
        if ok then
          def.built = true
        else
          logErr("page build " .. def.id, err)
        end
      end
    end
  end
  HUD.slideIndicator()
  if activeDef and activeDef.refresh then
    local ok, err = pcall(activeDef.refresh)
    if not ok then logErr("page refresh " .. pageId, err) end
  end
end

-- Window state --------------------------------------------------------------------
function HUD.show()
  if not HUD.root then return end
  HUD.root.Visible = true
  HUD.open = true
  HUD.kbPrevY = nil
  if HUD.miniBadge then HUD.miniBadge.Visible = false end
  if HUD.backdrop then
    HUD.backdrop.Visible = true
    if CONFIG.animations ~= false then
      HUD.backdrop.BackgroundTransparency = 1
      Kit.anim(HUD.backdrop, 0.16, {BackgroundTransparency = 0.45})
    else
      HUD.backdrop.BackgroundTransparency = 0.45
    end
  end
  HUD.applyBlur(CONFIG.blurEnabled == true)
  if CONFIG.animations ~= false then
    HUD.root.Position = UDim2.new(0.5, 0, 0.5, 10)
    Kit.anim(HUD.root, 0.2, {Position = UDim2.new(0.5, 0, 0.5, 0)})
  end
  HUD.go(HUD.activePage or (HUD.pages[1] and HUD.pages[1].id))
  Tasks.delay(0.05, function() if alive then HUD.slideIndicator() end end)
  Main.refreshData(true)
end

-- fully hidden (Escape / close button): reopen with P or the tool
function HUD.hide()
  if not HUD.root then return end
  HUD.root.Visible = false
  HUD.open = false
  HUD.kbPrevY = nil
  if HUD.backdrop then HUD.backdrop.Visible = false end
  HUD.applyBlur(false)
end

-- minimized to the draggable badge (the v2.x pill feature, restyled)
function HUD.minimize()
  if not HUD.root then return end
  HUD.root.Visible = false
  HUD.open = false
  HUD.kbPrevY = nil
  if HUD.backdrop then HUD.backdrop.Visible = false end
  HUD.applyBlur(false)
  if HUD.miniBadge then HUD.miniBadge.Visible = true end
  HUD.refreshTopbar()
  HUD.miniSetLive(select(1, LiveV.liveTotals()))
  HUD.toast("Console minimized — drag the badge, click to reopen", "info")
end

function HUD.toggle()
  if HUD.isOpen() then HUD.hide() else HUD.show() end
end

function HUD.checkViewport()
  HUD.applyScale(CONFIG.uiScale)
end

-- Construction --------------------------------------------------------------------
function HUD.build()
  HUD.tabBtns = {}

  -- feed gui: ticker + spawn alerts + sounds (independent of the console)
  local feedGui = Kit.mk("ScreenGui", {
    Name = "ZENX_Feed",
    IgnoreGuiInset = true,
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 1900,
  }, PlayerGui)
  HUD.feedGui = feedGui
  HUD.sfx = Kit.mk("Folder", {Name = "SFX"}, feedGui)
  HUD.alertStack = Kit.mk("Frame", {
    Name = "AlertStack",
    AnchorPoint = Vector2.new(1, 1),
    Position = UDim2.new(1, -16, 1, -16),
    Size = UDim2.new(0, 320, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
  }, feedGui)
  Kit.mk("UIListLayout", {
    Padding = UDim.new(0, 8),
    SortOrder = Enum.SortOrder.LayoutOrder,
    VerticalAlignment = Enum.VerticalAlignment.Bottom,
  }, HUD.alertStack)
  HUD.tickerLayer = Kit.mk("Frame", {
    Name = "TickerLayer",
    AnchorPoint = Vector2.new(0.5, 1),
    Position = UDim2.new(0.5, 0, 1, IS_TOUCH and -84 or -52),
    Size = UDim2.new(0, 380, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
  }, feedGui)
  Kit.mk("UIListLayout", {
    Padding = UDim.new(0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder,
    VerticalAlignment = Enum.VerticalAlignment.Bottom,
  }, HUD.tickerLayer)
  HUD.applyNotifPosition()

  -- minimized badge gui
  local miniGui = Kit.mk("ScreenGui", {
    Name = "ZENX_Mini",
    IgnoreGuiInset = true,
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 1500,
  }, PlayerGui)
  HUD.miniGui = miniGui
  local badge = Kit.mk("TextButton", {
    Name = "Badge",
    AutoButtonColor = false,
    BackgroundColor3 = Theme.C.raised,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 16, 1, -64),
    Size = UDim2.new(0, 158, 0, 46),
    Text = "",
    Visible = false,
  }, miniGui)
  HUD.miniBadge = badge
  Kit.corner(12, badge)
  Kit.grad(badge, Theme.C.raised, Theme.C.surface)
  Theme.bind(Kit.stroke(Theme.C.accent, 0.4, 1, badge), "Color")
  Kit.brackets(badge, 8, 1, 2)
  local bled = Kit.led(badge, Theme.C.accent, 6)
  bled.frame.Position = UDim2.new(0, 12, 0.5, -3)
  Kit.label(badge, "ZENX", {
    pos = UDim2.new(0, 26, 0, 6),
    size = UDim2.new(1, -32, 0, 15),
    head = true, textSize = 13, color = Theme.C.ink,
  })
  HUD.miniLive = Kit.label(badge, "0 LIVE", {
    pos = UDim2.new(0, 26, 0, 24),
    size = UDim2.new(1, -32, 0, 12),
    mono = true, textSize = 10, color = Theme.C.accentSoft,
  })
  Theme.bind(HUD.miniLive, "TextColor3", "accentSoft")
  -- grip dots
  local grip = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -8, 0.5, 0),
    Size = UDim2.new(0, 5, 0, 18),
  }, badge)
  for gy = 1, 3 do
    for gx = 1, 1 do
      Kit.mk("Frame", {
        BackgroundColor3 = Theme.C.ink3,
        BorderSizePixel = 0,
        Position = UDim2.new(0, (gx - 1) * 6, 0, (gy - 1) * 7 + 3),
        Size = UDim2.new(0, 3, 0, 3),
      }, grip)
    end
  end

  -- badge drag (mouse + touch, click vs drag threshold, position persisted)
  local bd = {active = false, moved = 0, start = nil, origin = nil, suppressClick = false}
  local BADGE_W, BADGE_H = 158, 46
  local function clampBadge(v2)
    local vp = viewportSize()
    return Vector2.new(
      math.clamp(v2.X, 8, math.max(8, vp.X - BADGE_W - 8)),
      math.clamp(v2.Y, 8, math.max(8, vp.Y - BADGE_H - 8)))
  end
  local function saveBadgePos()
    local vp = viewportSize()
    local ap = badge.AbsolutePosition
    if ap.X == 0 and ap.Y == 0 then return end
    Conf.set("pillX", math.clamp(ap.X / vp.X, 0, 1))
    Conf.set("pillY", math.clamp(ap.Y / vp.Y, 0, 1))
  end
  badge.InputBegan:Connect(function(io)
    if io.UserInputType == Enum.UserInputType.MouseButton1
        or io.UserInputType == Enum.UserInputType.Touch then
      bd.active = true
      bd.moved = 0
      bd.start = io.Position
      bd.origin = Vector2.new(badge.AbsolutePosition.X, badge.AbsolutePosition.Y)
    end
  end)
  badge.InputEnded:Connect(function(io)
    if io.UserInputType == Enum.UserInputType.MouseButton1
        or io.UserInputType == Enum.UserInputType.Touch then
      if bd.active and bd.moved > 8 then
        bd.suppressClick = true
        saveBadgePos()
      end
      bd.active = false
    end
  end)
  bind(UserInputService.InputChanged:Connect(function(io)
    if bd.active and (io.UserInputType == Enum.UserInputType.MouseMovement
        or io.UserInputType == Enum.UserInputType.Touch) then
      local d = io.Position - bd.start
      bd.moved = math.max(bd.moved, d.Magnitude)
      local target = clampBadge(bd.origin + Vector2.new(d.X, d.Y))
      badge.AnchorPoint = Vector2.new(0, 0)
      badge.Position = UDim2.new(0, target.X, 0, target.Y)
    end
  end))
  if type(CONFIG.pillX) == "number" and type(CONFIG.pillY) == "number" then
    local vp = viewportSize()
    badge.AnchorPoint = Vector2.new(0, 0)
    badge.Position = UDim2.new(0, math.clamp(CONFIG.pillX * vp.X, 8, math.max(8, vp.X - BADGE_W - 8)),
      0, math.clamp(CONFIG.pillY * vp.Y, 8, math.max(8, vp.Y - BADGE_H - 8)))
  end
  badge.MouseButton1Click:Connect(function()
    if bd.suppressClick then
      bd.suppressClick = false
      return
    end
    HUD.show()
  end)

  -- console gui
  local gui = Kit.mk("ScreenGui", {
    Name = "ZENX_Console",
    IgnoreGuiInset = true,
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 1000,
  }, PlayerGui)
  HUD.gui = gui

  -- v3.1: non-blocking glass scrim — subtle background separation while the
  -- console is open. Active=false, so the Roblox mobile thumbstick and jump
  -- button keep working underneath; removed on minimize.
  HUD.backdrop = Kit.mk("Frame", {
    Name = "Scrim",
    BackgroundColor3 = Color3.fromRGB(4, 5, 6),
    BackgroundTransparency = 0.45,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 1, 0),
    Visible = false,
    ZIndex = 1,
  }, gui)

  local root = Kit.mk("Frame", {
    Name = "Root",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(0.5, 0, 0.5, 0),
    Size = UDim2.new(0, 820, 0, 560),
    BackgroundColor3 = Theme.C.bg,
    BackgroundTransparency = 0.06,   -- glass: the scene ghosts through, just barely
    BorderSizePixel = 0,
    ClipsDescendants = true,
    ZIndex = 2,
  }, gui)
  HUD.root = root
  Kit.corner(16, root)
  Kit.stroke(Theme.C.line, 0.25, 1, root)          -- silver hairline
  Kit.stroke(Theme.C.accent, 0.88, 1, root)         -- faint orange glow edge
  Kit.grad(root, Color3.fromRGB(17, 18, 22), Color3.fromRGB(9, 10, 12))
  Kit.mk("Frame", {                                  -- top sheen highlight
    Name = "Sheen",
    BackgroundColor3 = Color3.new(1, 1, 1),
    BackgroundTransparency = 0.88,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 16, 0, 1),
    Size = UDim2.new(1, -32, 0, 1),
    ZIndex = 2,
  }, root)
  Kit.brackets(root, 14, 1, 6)
  HUD.scale = Kit.mk("UIScale", {Scale = CONFIG.uiScale or 1}, root)

  -- ===== command bar (topbar) =====
  local topbar = Kit.mk("Frame", {
    Name = "CommandBar",
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 0, 0, 0),
    Size = UDim2.new(1, 0, 0, 52),
  }, root)
  local zen = Kit.label(topbar, "ZEN", {
    pos = UDim2.new(0, 18, 0, 8),
    size = UDim2.new(0, 50, 0, 22),
    head = true, textSize = 20, color = Theme.C.ink,
  })
  local zenx = Kit.label(topbar, "X", {
    pos = UDim2.new(0, 60, 0, 8),
    size = UDim2.new(0, 14, 0, 22),
    head = true, textSize = 20,
  })
  Theme.bind(zenx, "TextColor3")
  local yardops = Kit.label(topbar, "// GLASS", {
    pos = UDim2.new(0, 80, 0, 14),
    size = UDim2.new(0, 90, 0, 14),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  local vchip = Kit.label(topbar, "v" .. VERSION, {
    pos = UDim2.new(0, 150, 0, 14),
    size = UDim2.new(0, 50, 0, 14),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  Kit.label(topbar, LocalPlayer.DisplayName:upper(), {
    pos = UDim2.new(0, 18, 0, 32),
    size = UDim2.new(0, 240, 0, 12),
    mono = true, textSize = 10, color = Theme.C.ink3, truncate = true,
  })

  -- live readouts (right side of the command bar; hidden in compact mode —
  -- v3.1 also fixes the v3.0 desktop overlap between CASH and SYNC)
  local r = HUD.refs
  r.led = Kit.led(topbar, Theme.C.ink3, 7)
  r.led.frame.Position = UDim2.new(1, -424, 0.5, -4)
  r.topLive = Kit.label(topbar, "LIVE 0", {
    pos = UDim2.new(1, -406, 0.5, -8),
    size = UDim2.new(0, 64, 0, 16),
    mono = true, textSize = 12, color = Theme.C.ink,
  })
  r.topAvail = Kit.label(topbar, "FREE 0", {
    pos = UDim2.new(1, -406, 0.5, 8),
    size = UDim2.new(0, 64, 0, 12),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  r.topCash = Kit.label(topbar, "CASH --", {
    pos = UDim2.new(1, -322, 0.5, -8),
    size = UDim2.new(0, 120, 0, 16),
    mono = true, textSize = 12, color = Theme.C.accentSoft,
    align = Enum.TextXAlignment.Right,
  })
  Theme.bind(r.topCash, "TextColor3", "accentSoft")
  local session = Kit.label(topbar, "SESSION LIVE", {
    pos = UDim2.new(1, -322, 0.5, 8),
    size = UDim2.new(0, 120, 0, 12),
    mono = true, textSize = 10, color = Theme.C.ink3,
    align = Enum.TextXAlignment.Right,
  })
  r.compactHide = {r.led.frame, r.topLive, r.topAvail, r.topCash, session, vchip}

  local syncBtn = Kit.button(topbar, {text = "SYNC", kind = "line", mono = true,
    size = UDim2.new(0, 52, 0, 34), pos = UDim2.new(1, -142, 0.5, -17)}, function()
    Main.refreshData(true)
    HUD.toast("Game data re-synced", "info")
  end)
  local miniBtn = Kit.iconBtn(topbar, "_", function() HUD.minimize() end,
    {pos = UDim2.new(1, -86, 0.5, -18), size = 36, mono = true, textSize = 14})
  local closeBtn = Kit.iconBtn(topbar, "X", function() HUD.hide() end,
    {pos = UDim2.new(1, -44, 0.5, -18), size = 36, mono = true, textSize = 12,
     color = Theme.C.err})

  -- command bar drag (ignore interactive children)
  local function overControl(pos)
    for _, c in ipairs(topbar:GetChildren()) do
      if c:IsA("GuiButton") or c:IsA("TextBox") then
        local ap, asz = c.AbsolutePosition, c.AbsoluteSize
        if pos.X >= ap.X and pos.X <= ap.X + asz.X
            and pos.Y >= ap.Y and pos.Y <= ap.Y + asz.Y then
          return true
        end
      end
    end
    return false
  end
  local dragging, dragStart, dragOrigin = false, nil, nil
  topbar.InputBegan:Connect(function(io)
    if (io.UserInputType == Enum.UserInputType.MouseButton1
        or io.UserInputType == Enum.UserInputType.Touch)
        and not overControl(io.Position) then
      dragging = true
      dragStart = io.Position
      dragOrigin = root.Position
    end
  end)
  topbar.InputEnded:Connect(function(io)
    if io.UserInputType == Enum.UserInputType.MouseButton1
        or io.UserInputType == Enum.UserInputType.Touch then
      dragging = false
    end
  end)
  bind(UserInputService.InputChanged:Connect(function(io)
    if dragging and (io.UserInputType == Enum.UserInputType.MouseMovement
        or io.UserInputType == Enum.UserInputType.Touch) then
      local d = io.Position - dragStart
      root.Position = dragOrigin + UDim2.new(0, d.X, 0, d.Y)
      HUD.clampRoot()   -- v3.1: window can never leave the visible screen
    end
  end))

  -- ===== module tab strip =====
  local strip = Kit.mk("Frame", {
    Name = "Tabs",
    BackgroundColor3 = Theme.C.surface,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 0, 0, 52),
    Size = UDim2.new(1, 0, 0, 48),
  }, root)
  HUD.strip = strip
  Kit.mk("Frame", {  -- hairline under the command bar
    BackgroundColor3 = Theme.C.lineSoft,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 0, 1),
  }, strip)
  local tabHolder = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 14, 0, 0),
    Size = UDim2.new(1, -28, 1, 0),
  }, strip)
  Kit.mk("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 4),
    SortOrder = Enum.SortOrder.LayoutOrder,
    VerticalAlignment = Enum.VerticalAlignment.Center,
  }, tabHolder)

  for i = 1, #HUD.pages do
    local def = HUD.pages[i]
    local btn = Kit.mk("TextButton", {
      AutoButtonColor = false,
      BackgroundTransparency = 1,
      AutomaticSize = Enum.AutomaticSize.X,
      Size = UDim2.new(0, 0, 0, 34),
      Font = Theme.F.mono,
      Text = def.label or def.id,
      TextSize = 13,
      TextColor3 = Theme.C.ink3,
      LayoutOrder = i,
    }, tabHolder)
    Kit.paddingSides(12, btn)
    local underline = Kit.mk("Frame", {
      BackgroundColor3 = Theme.C.accent,
      BorderSizePixel = 0,
      AnchorPoint = Vector2.new(0.5, 1),
      Position = UDim2.new(0.5, 0, 1, -4),
      Size = UDim2.new(0, 26, 0, 3),
      BackgroundTransparency = 1,
    }, btn)
    Theme.bind(underline, "BackgroundColor3")
    HUD.tabBtns[def.id] = {btn = btn, underline = underline}
    btn.MouseButton1Click:Connect(function() HUD.go(def.id) end)
  end
  HUD.indicator = Kit.mk("Frame", {
    Name = "Indicator",
    BackgroundColor3 = Theme.C.accent,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 16, 1, -4),
    Size = UDim2.new(0, 22, 0, 3),
    ZIndex = 2,
  }, strip)
  Theme.bind(HUD.indicator, "BackgroundColor3")
  Kit.mk("Frame", {  -- hairline under the tabs
    BackgroundColor3 = Theme.C.lineSoft,
    BorderSizePixel = 0,
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 0, 1, -1),
    Size = UDim2.new(1, 0, 0, 1),
  }, strip)

  -- ===== stage =====
  local stage = Kit.mk("Frame", {
    Name = "Stage",
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 0, 0, 100),
    Size = UDim2.new(1, 0, 1, -128),
    ClipsDescendants = true,
  }, root)
  HUD.stage = stage
  for i = 1, #HUD.pages do
    local def = HUD.pages[i]
    local page = Kit.mk("Frame", {
      Name = "Page_" .. def.id,
      BackgroundTransparency = 1,
      Size = UDim2.new(1, 0, 1, 0),
      Visible = false,
    }, stage)
    def.frame = page
    def.built = false
  end

  -- ===== status footer =====
  local footer = Kit.mk("Frame", {
    Name = "Footer",
    BackgroundColor3 = Theme.C.surface,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 0, 1, -28),
    Size = UDim2.new(1, 0, 0, 28),
  }, root)
  Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.lineSoft,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 0, 1),
  }, footer)
  -- v3.1: platform-aware hint — there is no P/Escape on an Android keyboard
  r.footerKeys = Kit.label(footer,
    IS_TOUCH and "DRAG TOP BAR TO MOVE  ·  MINI BADGE REOPENS"
    or "[P] TOGGLE   [ESC] HIDE   TOOL: CAR TRACKER", {
    pos = UDim2.new(0, 12, 0, 0),
    size = UDim2.new(0.38, 0, 1, 0),
    mono = true, textSize = 10, color = Theme.C.ink3, truncate = true,
  })
  r.footerCfg = Kit.label(footer, "CFG // " .. Conf.persistStatus(), {
    pos = UDim2.new(0.42, 0, 0, 0),
    size = UDim2.new(0.16, 0, 1, 0),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  r.footerData = Kit.label(footer, "DATA // " .. (Profile.isConnected() and "REPLICA LIVE" or "CONNECTING"), {
    pos = UDim2.new(0.60, 0, 0, 0),
    size = UDim2.new(0.22, 0, 1, 0),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  r.footerClock = Kit.label(footer, "--:--:--", {
    pos = UDim2.new(1, -86, 0, 0),
    size = UDim2.new(0, 74, 1, 0),
    mono = true, textSize = 10, color = Theme.C.ink2,
    align = Enum.TextXAlignment.Right,
  })

  -- cross-cutting config reactions (registered once per build)
  Conf.listen("uiScale", function(v) HUD.applyScale(tonumber(v) or 1) end)
  Conf.listen("blurEnabled", function(v) HUD.applyBlur(v == true) end)
  Conf.listen("accent", function(name) Theme.setAccent(name) end)
  Conf.listen("notifPosition", function() HUD.applyNotifPosition() end)

  HUD.applyScale(CONFIG.uiScale)
  HUD.applyBlur(CONFIG.blurEnabled == true)
end

-- Full rebuild (used by "restore defaults"; accent swaps repaint live instead)
function HUD.rebuild()
  pcall(function()
    if HUD.gui then HUD.gui:Destroy() end
    if HUD.feedGui then HUD.feedGui:Destroy() end
    if HUD.miniGui then HUD.miniGui:Destroy() end
  end)
  HUD.gui = nil
  HUD.root = nil
  HUD.scale = nil
  HUD.stage = nil
  HUD.strip = nil
  HUD.indicator = nil
  HUD.feedGui = nil
  HUD.sfx = nil
  HUD.alertStack = nil
  HUD.tickerLayer = nil
  HUD.miniGui = nil
  HUD.miniBadge = nil
  HUD.miniLive = nil
  HUD.backdrop = nil
  HUD.kbPrevY = nil
  HUD.activePage = nil
  HUD.open = false
  HUD.refs = {}
  HUD.tabBtns = {}
  -- config listeners + theme binds from the old UI point at destroyed
  -- instances; pages re-register fresh ones as they build
  Conf.LISTENERS = {}
  Theme.BOUND = {}
  Views.S = {}
  for i = 1, #HUD.pages do
    HUD.pages[i].built = false
    HUD.pages[i].frame = nil
  end
  HUD.build()
  HUD.show()
end

--]] VIEWS — page implementations -----------------------------------------------------
-- Each page: build(frame) once (lazy), refresh() updates values in place.
-- State lives in Views.S[pageId]; HUD.rebuild resets it.

Views.S = {}

-- Config-bound boolean chip
function Views.configChip(parent, key, label, opts)
  opts = opts or {}
  local chip = Kit.chip(parent, label, {
    color = opts.color,
    active = CONFIG[key] == true,
    onClick = function()
      Conf.set(key, CONFIG[key] ~= true)
    end,
  })
  Conf.listen(key, function(v) chip.setActive(v == true) end)
  return chip
end

-- Single-select enum chip group (e.g. custom ESP tint)
function Views.enumChips(parent, key, entries, order)
  local holder = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Size = UDim2.new(1, 0, 0, 24),
    LayoutOrder = order or 0,
  }, parent)
  Kit.mk("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder,
  }, holder)
  local chips = {}
  for i = 1, #entries do
    local e = entries[i]
    local chip = Kit.chip(holder, e.label, {
      color = e.color or Theme.C.accent,
      active = CONFIG[key] == e.value,
      order = i,
      onClick = function() Conf.set(key, e.value) end,
    })
    chips[i] = chip
  end
  local function render()
    for i = 1, #entries do
      chips[i].setActive(CONFIG[key] == entries[i].value)
    end
  end
  Conf.listen(key, render)
  return holder
end

-- Shared sort key (same option set as v2.x: tier / name / price / pricelow / dist)
function Views.sortKey(kind, entry, dist)
  if kind == "name" then
    return string.format("%04d", entry.idx or 0)
  elseif kind == "price" then
    return string.format("%012d", 999999999999 - math.floor(Cat.price(entry)))
  elseif kind == "pricelow" then
    return string.format("%012d", math.floor(Cat.price(entry)))
  elseif kind == "dist" then
    local d = (type(dist) == "number" and dist ~= math.huge) and dist or 999999999
    return string.format("%012d", math.floor(math.min(d, 999999999)))
  end
  return string.format("%06d", (6 - (entry.tier or 0)) * 1000 + (entry.idx or 0))
end

local UNAV = "UNAVAILABLE"

--]] PAGE: OVERVIEW — operator pulse board ------------------------------------------
function Views.buildOverview(frame)
  local S = {frame = frame}
  Views.S.overview = S
  local inner = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 10, 0, 10),
    Size = UDim2.new(1, -20, 1, -20),
  }, frame)
  local scroll = Kit.scroll(inner, {padding = 10})
  local order = 0
  local function nextOrder()
    order = order + 1
    return order
  end

  -- row A: stat tiles ------------------------------------------------------------
  local rowA = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Size = UDim2.new(1, 0, 0, 78),
    LayoutOrder = nextOrder(),
  }, scroll)
  local tCash = Kit.statTile(rowA)
  tCash.frame.Position = UDim2.new(0, 0, 0, 0)
  tCash.frame.Size = UDim2.new(0.333, -4, 1, 0)
  tCash.setTitle("CASH // REPLICA")
  local tNW = Kit.statTile(rowA)
  tNW.frame.Position = UDim2.new(0.333, 4, 0, 0)
  tNW.frame.Size = UDim2.new(0.334, -8, 1, 0)
  tNW.setTitle("NET WORTH // GAME FORMULA")
  local tSes = Kit.statTile(rowA)
  tSes.frame.Position = UDim2.new(0.667, 4, 0, 0)
  tSes.frame.Size = UDim2.new(0.333, -4, 1, 0)
  tSes.setTitle("SESSION FLOW // LOCAL")
  S.tCash, S.tNW, S.tSes = tCash, tNW, tSes

  tCash.setClick(function()
    local m = Profile.money()
    local h = Profile.moneyHistory
    HUD.modal({title = "Cash", rows = {
      {label = "Current balance", value = m and Utils.fmtMoney(m) or UNAV},
      {label = "Source", value = "profile replica", color = Theme.C.ok},
      {label = "Earned this session", value = Utils.fmtMoney(h.earned)},
      {label = "Spent this session", value = Utils.fmtMoney(h.spent)},
    }})
  end)
  tNW.setClick(function()
    local nw = Profile.netWorth()
    if not nw then
      HUD.modal({title = "Asset Breakdown", rows = {{label = "Status", value = UNAV, color = Theme.C.warn}}})
      return
    end
    local rows = {}
    for i = 1, #nw.sources do
      local pct = nw.total > 0 and string.format("%.0f%%", nw.sources[i].value / nw.total * 100) or "-"
      table.insert(rows, {label = nw.sources[i].name,
        value = Utils.fmtMoney(nw.sources[i].value) .. " (" .. pct .. ")"})
    end
    table.insert(rows, {label = "TOTAL", value = Utils.fmtMoney(nw.total), color = Theme.C.ok})
    HUD.modal({title = "Asset Breakdown (game's own Networth module)", rows = rows})
  end)

  -- row B: junk world strip (v3.1: two-line layout — the tier chip row no
  -- longer shares a line with the LIVE numbers, so it fits every canvas width)
  local strip = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.surface,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 0, 86),
    LayoutOrder = nextOrder(),
  }, scroll)
  Kit.corner(12, strip)
  Kit.grad(strip, Theme.C.raised, Theme.C.surface)
  Kit.stroke(Theme.C.lineSoft, 0.15, 1, strip)
  Kit.label(strip, "JUNK WORLD //", {
    pos = UDim2.new(0, 12, 0, 8),
    size = UDim2.new(0, 110, 0, 12),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  local liveBig = Kit.label(strip, "0", {
    pos = UDim2.new(0, 12, 0, 20),
    size = UDim2.new(0, 40, 0, 26),
    head = true, textSize = 22,
  })
  Theme.bind(liveBig, "TextColor3")
  Kit.label(strip, "LIVE", {
    pos = UDim2.new(0, 56, 0, 36),
    size = UDim2.new(0, 40, 0, 12),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  S.liveFree = Kit.label(strip, "-- FREE", {
    pos = UDim2.new(0, 120, 0, 46),
    size = UDim2.new(0, 100, 0, 18),
    mono = true, textSize = 11, color = Theme.C.ink2,
  })
  Kit.button(strip, {text = "OPEN LIVE BOARD", kind = "line", mono = true,
    size = UDim2.new(0, 150, 0, 32), pos = UDim2.new(1, -162, 0, 16)},
    function() HUD.go("live") end)
  -- per-tier live chips (click opens the live board)
  local tierRow = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 12, 0, 54),
    Size = UDim2.new(1, -24, 0, 30),
  }, strip)
  Kit.mk("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 4),
    SortOrder = Enum.SortOrder.LayoutOrder,
  }, tierRow)
  S.tierChips = {}
  for tier = 1, 5 do
    local chip = Kit.chip(tierRow, "T" .. tier .. " 0", {
      color = Cat.TIER_COLOR[tier],
      order = tier,
      onClick = function() HUD.go("live") end,
    })
    S.tierChips[tier] = chip
  end
  S.liveBig = liveBig

  -- row C: operator + garage panels ------------------------------------------------
  local rowC = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Size = UDim2.new(1, 0, 0, 236),
    LayoutOrder = nextOrder(),
  }, scroll)
  local op = Kit.panel(rowC, "OPERATOR", 1, 236)
  op.frame.Position = UDim2.new(0, 0, 0, 0)
  op.frame.Size = UDim2.new(0.42, -4, 1, 0)
  local gar = Kit.panel(rowC, "GARAGE", 2, 236)
  gar.frame.Position = UDim2.new(0.42, 4, 0, 0)
  gar.frame.Size = UDim2.new(0.58, -4, 1, 0)
  S.op, S.gar = op, gar

  -- operator content
  local avatar = Kit.mk("ImageLabel", {
    BackgroundColor3 = Theme.C.sunken,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 10, 0, 4),
    Size = UDim2.new(0, 38, 0, 38),
    Image = "",
  }, op.content)
  Kit.corner(4, avatar)
  Kit.stroke(Theme.C.lineSoft, 0, 1, avatar)
  S.avatar = avatar
  task.spawn(function()
    pcall(function()
      local thumb = Players:GetUserThumbnailAsync(LocalPlayer.UserId,
        Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
      if alive and avatar.Parent then avatar.Image = thumb end
    end)
  end)
  Kit.label(op.content, LocalPlayer.DisplayName, {
    pos = UDim2.new(0, 56, 0, 6),
    size = UDim2.new(1, -66, 0, 16),
    head = true, textSize = 13, color = Theme.C.ink, truncate = true,
  })
  Kit.label(op.content, "@" .. LocalPlayer.Name, {
    pos = UDim2.new(0, 56, 0, 24),
    size = UDim2.new(1, -66, 0, 12),
    mono = true, textSize = 10, color = Theme.C.ink3, truncate = true,
  })
  local opRows = {}
  local opDefs = {"RANK", "XP", "PLAYTIME", "CARS SOLD", "STUDS DRIVEN"}
  for i = 1, #opDefs do
    opRows[i] = Kit.specRow(op.content, opDefs[i], i)
    opRows[i].frame.Position = UDim2.new(0, 10, 0, 48 + (i - 1) * 24)
    opRows[i].frame.Size = UDim2.new(1, -20, 0, 24)
  end
  S.opRows = opRows

  -- garage content
  local garDefs = {"OWNED VEHICLES", "COLLECTION VALUE", "CURRENT GARAGE"}
  local garRows = {}
  for i = 1, #garDefs do
    garRows[i] = Kit.specRow(gar.content, garDefs[i], i)
    garRows[i].frame.Position = UDim2.new(0, 10, 0, 2 + (i - 1) * 22)
    garRows[i].frame.Size = UDim2.new(1, -20, 0, 22)
  end
  S.garRows = garRows
  Kit.label(gar.content, "TOP FLEET //", {
    pos = UDim2.new(0, 10, 0, 70),
    size = UDim2.new(0, 90, 0, 12),
    mono = true, textSize = 9, color = Theme.C.ink3,
  })
  S.fleet = {}
  for i = 1, 3 do
    local row = Kit.mk("Frame", {
      BackgroundTransparency = 1,
      Position = UDim2.new(0, 10, 0, 84 + (i - 1) * 32),
      Size = UDim2.new(1, -20, 0, 30),
    }, gar.content)
    local img = Kit.imagePanel(row, nil, "?")
    img.frame.Size = UDim2.new(0, 30, 1, 0)
    local nameLabel = Kit.label(row, "--", {
      pos = UDim2.new(0, 38, 0, 0),
      size = UDim2.new(1, -140, 1, 0),
      head = true, textSize = 12, color = Theme.C.ink, truncate = true,
    })
    local val = Kit.label(row, "--", {
      pos = UDim2.new(1, -86, 0, 0),
      size = UDim2.new(0, 86, 1, 0),
      mono = true, textSize = 11, color = Theme.C.ink2,
      align = Enum.TextXAlignment.Right, truncate = true,
    })
    S.fleet[i] = {row = row, img = img, name = nameLabel, val = val}
  end
  Kit.button(gar.content, {text = "GARAGE INFO", kind = "line", mono = true,
    size = UDim2.new(0, 120, 0, 32), pos = UDim2.new(0, 10, 1, -40)}, function()
    local owned = Profile.ownedGarages()
    local rows = {}
    if owned == nil then
      table.insert(rows, {label = "Garages owned", value = UNAV, color = Theme.C.warn})
    elseif #owned == 0 then
      table.insert(rows, {label = "Garages owned", value = "0 (starter only)"})
    else
      table.insert(rows, {label = "Garages owned", value = tostring(#owned)})
      for i = 1, math.min(#owned, 8) do
        table.insert(rows, {label = "  · " .. owned[i], value = "owned"})
      end
    end
    local cur = Profile.currentGarage()
    if cur then table.insert(rows, {label = "Currently inside", value = cur}) end
    table.insert(rows, {label = "Extra slots", value = "see in-game garage PC"})
    HUD.modal({title = "Garage", rows = rows})
  end)

  -- row D: recent spawns -------------------------------------------------------------
  local alertsPanel = Kit.panel(scroll, "RECENT SPAWNS", nextOrder(), 118)
  Kit.button(alertsPanel.frame, {text = "OPEN ALERTS", kind = "line", mono = true,
    size = UDim2.new(0, 110, 0, 30), pos = UDim2.new(1, -122, 0, 3)},
    function() HUD.go("alerts") end)
  S.alertRows = {}
  for i = 1, 3 do
    local row = Kit.mk("Frame", {
      BackgroundTransparency = 1,
      Position = UDim2.new(0, 10, 0, 4 + (i - 1) * 26),
      Size = UDim2.new(1, -20, 0, 26),
    }, alertsPanel.content)
    local tag = Kit.tierTag(row, 5)
    tag.frame.Position = UDim2.new(0, 0, 0.5, -9)
    local nameLabel = Kit.label(row, "--", {
      pos = UDim2.new(0, 42, 0, 0),
      size = UDim2.new(1, -130, 1, 0),
      head = true, textSize = 12, color = Theme.C.ink, truncate = true,
    })
    local subLabel = Kit.label(row, "--", {
      pos = UDim2.new(1, -86, 0, 0),
      size = UDim2.new(0, 86, 1, 0),
      mono = true, textSize = 10, color = Theme.C.ink3,
      align = Enum.TextXAlignment.Right, truncate = true,
    })
    S.alertRows[i] = {row = row, tag = tag, name = nameLabel, sub = subLabel}
  end
  S.alertsEmpty = Kit.label(alertsPanel.content, "No spawns recorded this session.", {
    pos = UDim2.new(0, 10, 0, 40),
    size = UDim2.new(1, -20, 0, 14),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })

  Views.refreshOverview()
end

function Views.refreshOverview()
  local S = Views.S.overview
  if not (S and S.frame and S.frame.Parent) then return end

  -- tiles
  local m = Profile.money()
  S.tCash.set(m and Utils.fmtMoney(m) or UNAV,
    m and "profile replica · live" or "profile replica not received",
    m and Theme.C.ink or Theme.C.ink3)

  local nw = Profile.netWorth()
  if nw then
    local parts = {}
    for i = 1, #nw.sources do
      if nw.sources[i].value > 0 then
        table.insert(parts, nw.sources[i].name:upper() .. " " .. Utils.fmtMoney(nw.sources[i].value))
      end
    end
    local deltaText = ""
    if Main.nwBaseline == nil and nw.total > 0 then Main.nwBaseline = nw.total end
    if Main.nwBaseline and Main.nwBaseline > 0 then
      local d = (nw.total - Main.nwBaseline) / Main.nwBaseline * 100
      deltaText = string.format("%s%.2f%% this session", d >= 0 and "+" or "", d)
    end
    S.tNW.set(Utils.fmtMoney(nw.total), table.concat(parts, " · ") .. (deltaText ~= "" and ("  ·  " .. deltaText) or ""))
  else
    S.tNW.set(UNAV, "requires the profile replica", Theme.C.ink3)
  end

  local h = Profile.moneyHistory
  S.tSes.set("+" .. Utils.fmtMoney(h.earned),
    "-" .. Utils.fmtMoney(h.spent) .. " spent · session deltas", Theme.C.ok)

  -- junk world strip
  local live, avail = LiveV.liveTotals()
  S.liveBig.Text = tostring(live)
  S.liveFree.Text = tostring(avail) .. " FREE"
  local counts = LiveV.countByTier()
  for tier = 1, 5 do
    S.tierChips[tier].btn.Text = "T" .. tier .. " " .. tostring(counts[tier] or 0)
  end

  -- operator rows
  local S2 = S
  local rank = Profile.rank()
  local xp = Profile.xp()
  S2.opRows[1].set(rank and ("RANK " .. rank) or UNAV, rank and Theme.C.ink or Theme.C.ink3)
  S2.opRows[2].set(xp and Utils.fmtNum(xp) or UNAV, xp and Theme.C.ink or Theme.C.ink3)
  local pt = Profile.playTime()
  S2.opRows[3].set(pt and Utils.fmtPlaytime(pt) or UNAV, pt and Theme.C.ink or Theme.C.ink3)
  local sold = Profile.carsSold()
  S2.opRows[4].set(sold and Utils.fmtNum(sold) or UNAV, sold and Theme.C.ink or Theme.C.ink3)
  local studs = Profile.studsDriven()
  S2.opRows[5].set(studs and (Utils.fmtNum(studs) .. " studs") or UNAV, studs and Theme.C.ink or Theme.C.ink3)

  -- garage rows
  local owned = Profile.ownedVehicles()
  S2.garRows[1].set(owned and tostring(#owned) or UNAV, owned and Theme.C.ink or Theme.C.ink3)
  if owned then
    local sum = 0
    for i = 1, #owned do sum = sum + owned[i].value end
    S2.garRows[2].set(Utils.fmtMoney(sum), Theme.C.ink)
  else
    S2.garRows[2].set(UNAV, Theme.C.ink3)
  end
  local cur = Profile.currentGarage()
  S2.garRows[3].set(cur or UNAV, cur and Theme.C.ink or Theme.C.ink3)

  -- top fleet (owned, else catalog highlights — same honest fallback as v2.x)
  local picks = {}
  if owned then
    local sorted = {}
    for i = 1, #owned do table.insert(sorted, owned[i]) end
    table.sort(sorted, function(a, b) return a.value > b.value end)
    for i = 1, math.min(3, #sorted) do
      table.insert(picks, {entry = sorted[i].entry, value = sorted[i].value, tag = "YOURS"})
    end
  end
  if #picks == 0 then
    local top = {}
    for i = 1, #Cat.LIST do table.insert(top, Cat.LIST[i]) end
    table.sort(top, function(a, b) return Cat.price(b) > Cat.price(a) end)
    for i = 1, 3 do
      table.insert(picks, {entry = top[i], value = Cat.price(top[i]), tag = "CATALOG TOP"})
    end
  end
  for i = 1, 3 do
    local f = S2.fleet[i]
    local p = picks[i]
    if p then
      f.row.Visible = true
      f.img.setImage(p.entry.image, p.entry.name:sub(1, 2):upper())
      f.name.Text = p.entry.name
      f.name.TextColor3 = Theme.C.ink
      f.val.Text = Utils.fmtMoney(p.value)
    else
      f.row.Visible = false
    end
  end

  -- recent spawn rows
  for i = 1, 3 do
    local r = S2.alertRows[i]
    local rec = Notif.HISTORY[i]
    if rec then
      r.row.Visible = true
      r.tag.set(rec.tier)
      r.name.Text = rec.name
      r.sub.Text = ((rec.price and rec.price > 0) and (Utils.fmtMoney(rec.price) .. " · ") or "")
        .. (rec.location or "?") .. " · " .. rec.time
    else
      r.row.Visible = false
    end
  end
  S2.alertsEmpty.Visible = #Notif.HISTORY == 0
end

--]] PAGE: LIVE — junk hotsheet + ESP setup drawer ------------------------------------
function Views.buildLive(frame)
  local S = {frame = frame, rows = {}, searchText = "", drawerOpen = false}
  Views.S.live = S
  local inner = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 10, 0, 10),
    Size = UDim2.new(1, -20, 1, -20),
  }, frame)

  -- ===== control strip =====
  local strip = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.surface,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 0, 0, 0),
    Size = UDim2.new(1, 0, 0, 84),
    ZIndex = 5,  -- its expanding dropdown must float above the drawer/list
  }, inner)
  Kit.corner(12, strip)
  Kit.grad(strip, Theme.C.raised, Theme.C.surface)
  Kit.stroke(Theme.C.lineSoft, 0.15, 1, strip)

  local function onSearch(text)
    S.searchText = text
    Views.refreshLive()
  end
  local search = Kit.search(strip, "vehicle name...", onSearch)
  search.frame.Position = UDim2.new(0, 10, 0, 8)
  search.frame.Size = UDim2.new(0.38, -10, 0, 40)

  local sortDD = Kit.dropdown(strip, "liveSort", {
    {label = "SORT // TIER", value = "tier"},
    {label = "SORT // NAME", value = "name"},
    {label = "SORT // PRICE HI", value = "price"},
    {label = "SORT // PRICE LO", value = "pricelow"},
    {label = "SORT // NEAREST", value = "dist"},
  }, nil, nil)
  sortDD.row.Position = UDim2.new(0.38, 10, 0, 8)
  sortDD.row.Size = UDim2.new(0.24, -10, 0, 40)

  local espChip = Views.configChip(strip, "espGlobal", "ESP ON", {color = Theme.C.accent})
  espChip.btn.Position = UDim2.new(0.64, 6, 0, 12)

  S.setupBtn = Kit.button(strip, {text = "ESP SETUP", kind = "line", mono = true,
    size = UDim2.new(0, 96, 0, 32), pos = UDim2.new(1, -108, 0, 10)}, function()
    Views.setEspDrawer(not S.drawerOpen)
  end)

  -- tier filter chips + counts
  local tierRow = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 10, 0, 46),
    Size = UDim2.new(1, -240, 0, 30),
  }, strip)
  Kit.mk("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 4),
    SortOrder = Enum.SortOrder.LayoutOrder,
  }, tierRow)
  for tier = 1, 5 do
    Views.configChip(tierRow, "liveT" .. tier, "T" .. tier, {color = Cat.TIER_COLOR[tier], order = tier})
  end
  S.counts = Kit.label(strip, "--", {
    pos = UDim2.new(1, -228, 0, 46),
    size = UDim2.new(0, 218, 0, 30),
    mono = true, textSize = 10, color = Theme.C.ink3,
    align = Enum.TextXAlignment.Right,
  })

  -- ===== ESP setup drawer (hidden until requested) =====
  local drawer = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.surface,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 0, 0, 92),
    Size = UDim2.new(1, 0, 0, 256),
    Visible = false,
    ZIndex = 4,
  }, inner)
  Kit.corner(12, drawer)
  Kit.grad(drawer, Theme.C.raised, Theme.C.surface)
  Kit.stroke(Theme.C.lineSoft, 0.15, 1, drawer)
  S.drawer = drawer

  Kit.label(drawer, "// VISUAL TRACKING SETUP", {
    pos = UDim2.new(0, 12, 0, 6),
    size = UDim2.new(1, -24, 0, 12),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })

  local bbRow = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 12, 0, 26),
    Size = UDim2.new(1, -24, 0, 30),
  }, drawer)
  Kit.mk("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 4),
    SortOrder = Enum.SortOrder.LayoutOrder,
  }, bbRow)
  Kit.label(bbRow, "BILLBOARD", {
    size = UDim2.new(0, 70, 1, 0),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  local bbDefs = {
    {key = "espShowName",  label = "NAME"},
    {key = "espShowTier",  label = "TIER"},
    {key = "espShowDist",  label = "DIST"},
    {key = "espShowPrice", label = "PRICE"},
    {key = "espShowLoc",   label = "LOC"},
    {key = "espHighlight", label = "OUTLINE"},
  }
  for i = 1, #bbDefs do
    Views.configChip(bbRow, bbDefs[i].key, bbDefs[i].label, {color = Theme.C.ok, order = i})
  end

  local tierEspRow = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 12, 0, 64),
    Size = UDim2.new(1, -24, 0, 30),
  }, drawer)
  Kit.mk("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 4),
    SortOrder = Enum.SortOrder.LayoutOrder,
  }, tierEspRow)
  Kit.label(tierEspRow, "TIERS", {
    size = UDim2.new(0, 70, 1, 0),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  for tier = 1, 5 do
    Views.configChip(tierEspRow, "espT" .. tier, "T" .. tier, {color = Cat.TIER_COLOR[tier], order = tier})
  end
  Views.configChip(tierEspRow, "espSortDist", "SORT NEAR", {color = Theme.C.info, order = 6})

  local colorSeg = Kit.segment(drawer, "espColorMode", {
    {label = "TIER COLORS", value = "tier"},
    {label = "CUSTOM TINT", value = "custom"},
  }, nil, nil)
  colorSeg.row.Position = UDim2.new(0, 12, 0, 102)
  colorSeg.row.Size = UDim2.new(1, -24, 0, 36)

  local tintLabel = Kit.label(drawer, "TINT", {
    pos = UDim2.new(0, 12, 0, 146),
    size = UDim2.new(0, 70, 0, 30),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  local tintRow = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 86, 0, 144),
    Size = UDim2.new(1, -98, 0, 30),
  }, drawer)
  Kit.mk("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder,
  }, tintRow)
  Views.enumChips(tintRow, "espCustomColor", {
    {label = "VIOLET", value = "violet", color = ESPSys.CUSTOM.violet},
    {label = "BLUE",   value = "blue",   color = ESPSys.CUSTOM.blue},
    {label = "GREEN",  value = "green",  color = ESPSys.CUSTOM.green},
    {label = "RED",    value = "red",    color = ESPSys.CUSTOM.red},
    {label = "GOLD",   value = "gold",   color = ESPSys.CUSTOM.gold},
    {label = "WHITE",  value = "white",  color = ESPSys.CUSTOM.white},
  })
  local function renderTintRow()
    local custom = CONFIG.espColorMode == "custom"
    tintRow.Visible = custom
    tintLabel.Visible = custom
  end
  Conf.listen("espColorMode", renderTintRow)
  renderTintRow()

  local distSlider = Kit.slider(drawer, "espMaxDist", 200, 5000, 100, "Max tracking distance",
    function(v) return tostring(math.floor(v)) .. " studs" end)
  distSlider.row.Position = UDim2.new(0, 12, 0, 182)
  distSlider.row.Size = UDim2.new(0.5, -14, 0, 64)
  local labelsSlider = Kit.slider(drawer, "espMaxLabels", 5, 100, 1, "Max visible labels",
    function(v) return tostring(math.floor(v)) end)
  labelsSlider.row.Position = UDim2.new(0.5, 8, 0, 182)
  labelsSlider.row.Size = UDim2.new(0.5, -12, 0, 64)

  -- ===== list panel =====
  local list = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.surface,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 0, 0, 84),
    Size = UDim2.new(1, 0, 1, -84),
  }, inner)
  Kit.corner(12, list)
  Kit.grad(list, Theme.C.raised, Theme.C.surface)
  Kit.stroke(Theme.C.lineSoft, 0.15, 1, list)
  S.list = list
  S.sheetTitle = Kit.label(list, "// HOTSHEET", {
    pos = UDim2.new(0, 12, 0, 7),
    size = UDim2.new(0, 200, 0, 12),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  S.sheetCount = Kit.label(list, "--", {
    pos = UDim2.new(1, -190, 0, 7),
    size = UDim2.new(0, 178, 0, 12),
    mono = true, textSize = 10, color = Theme.C.accentSoft,
    align = Enum.TextXAlignment.Right,
  })
  S.rowScroll = Kit.scroll(list, {
    pos = UDim2.new(0, 10, 0, 26),
    size = UDim2.new(1, -20, 1, -34),
    padding = 6,
  })
  S.empty = Kit.emptyState(S.rowScroll, "No junk vehicles in the world right now - spawns appear here instantly.")
  S.empty.Visible = false

  -- rebuild the hotsheet whenever a filter or sort changes
  for tier = 1, 5 do
    Conf.listen("liveT" .. tier, function() Views.refreshLive() end)
  end
  Conf.listen("liveSort", function() Views.refreshLive() end)

  Views.refreshLive()
end

function Views.setEspDrawer(open)
  local S = Views.S.live
  if not (S and S.frame and S.frame.Parent) then return end
  S.drawerOpen = open
  S.drawer.Visible = open
  S.list.Position = open and UDim2.new(0, 0, 0, 356) or UDim2.new(0, 0, 0, 84)
  S.list.Size = open and UDim2.new(1, 0, 1, -356) or UDim2.new(1, 0, 1, -84)
  S.setupBtn.Text = open and "CLOSE SETUP" or "ESP SETUP"
end

local function makeLiveRow(S, model)
  local row = Kit.mk("Frame", {
    Name = "LiveRow",
    BackgroundColor3 = Theme.C.raised,
    BorderSizePixel = 0,
    Size = UDim2.new(1, 0, 0, 52),
  }, S.rowScroll)
  Kit.corner(10, row)
  Kit.stroke(Theme.C.lineSoft, 0.2, 1, row)
  local bar = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.ink3,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 0, 0, 0),
    Size = UDim2.new(0, 4, 1, 0),
  }, row)
  Kit.corner(2, bar)
  local tag = Kit.tierTag(row, 0)
  tag.frame.Position = UDim2.new(0, 10, 0, 16)
  local name = Kit.label(row, "--", {
    pos = UDim2.new(0, 54, 0, 10),
    size = UDim2.new(1, -258, 0, 16),
    head = true, textSize = 12, color = Theme.C.ink, truncate = true,
  })
  local sub = Kit.label(row, "--", {
    pos = UDim2.new(0, 54, 0, 30),
    size = UDim2.new(1, -258, 0, 13),
    mono = true, textSize = 10, color = Theme.C.ink3, truncate = true,
  })
  local dist = Kit.label(row, "--", {
    pos = UDim2.new(1, -192, 0, 0),
    size = UDim2.new(0, 76, 1, 0),
    mono = true, textSize = 12, color = Theme.C.ink2,
    align = Enum.TextXAlignment.Right,
  })
  local led = Kit.led(row, Theme.C.ok, 7)
  led.frame.Position = UDim2.new(1, -112, 0.5, -3)
  local go = Kit.button(row, {text = "GO", kind = "line", mono = true,
    size = UDim2.new(0, 48, 0, 32), pos = UDim2.new(1, -58, 0.5, -16)}, function()
    local rec = LiveV.tracked[model]
    if rec then LiveV.teleportTo(rec.entry) end
  end)
  local r = {row = row, bar = bar, tag = tag, name = name, sub = sub, dist = dist, led = led}
  S.rows[model] = r
  return r
end

function Views.refreshLive()
  local S = Views.S.live
  if not (S and S.frame and S.frame.Parent) then return end

  -- drop rows for models that left the world
  for model, r in pairs(S.rows) do
    if not LiveV.tracked[model] then
      if r.row and r.row.Parent then r.row:Destroy() end
      S.rows[model] = nil
    end
  end

  local q = Utils.norm(S.searchText or "")
  local hrp = nil
  do
    local char = LocalPlayer.Character
    if char then hrp = char:FindFirstChild("HumanoidRootPart") end
  end

  local shown, tracked = 0, 0
  for model, info in pairs(LiveV.tracked) do
    tracked = tracked + 1
    local r = S.rows[model] or makeLiveRow(S, model)
    local tc = Cat.TIER_COLOR[info.tier] or Theme.C.ink3
    r.bar.BackgroundColor3 = tc
    r.tag.set(info.tier)
    r.name.Text = info.entry.name
    r.sub.Text = (info.location or "?") .. "  ·  " .. Utils.fmtMoney(info.price or 0)
    local dist = (info.root and hrp) and (info.root.Position - hrp.Position).Magnitude or math.huge
    r.dist.Text = dist ~= math.huge and Utils.fmtDist(dist) or "--"
    r.led.setColor(info.occupied == true and Theme.C.warn or Theme.C.ok)

    local tierOk = (info.tier >= 1 and info.tier <= 5 and CONFIG["liveT" .. info.tier] == true)
      or (info.tier < 1)  -- unclassified junk always visible
    local textOk = #q == 0
      or (info.entry.norm .. Utils.norm(info.entry.engine or "")):find(q, 1, true) ~= nil
    local visible = tierOk and textOk
    r.row.Visible = visible
    if visible then
      shown = shown + 1
      r.row.LayoutOrder = tonumber(Views.sortKey(CONFIG.liveSort, info.entry, dist)) or 0
    end
  end

  S.counts.Text = ("TRACKED %d // SHOWN %d"):format(tracked, shown)
  S.sheetCount.Text = ("%d ROWS"):format(shown)
  S.empty.Visible = shown == 0
end

-- Junkyard names currently present in the world (sorted, deduped)
function Views.locationNames()
  local names, seen = {}, {}
  for _, info in pairs(LiveV.tracked) do
    if info.location and not seen[info.location] then
      seen[info.location] = true
      table.insert(names, info.location)
    end
  end
  table.sort(names)
  return names
end

-- Rebuild the location dropdown (its options follow the live junkyard set)
function Views.rebuildLocDD(S)
  if S.locDD and S.locDD.row and S.locDD.row.Parent then
    S.locDD.row:Destroy()
  end
  local opts = {{label = "ALL LOCATIONS", value = "all"}}
  local names = Views.locationNames()
  for i = 1, #names do
    table.insert(opts, {label = names[i]:upper(), value = names[i]})
  end
  local dd = Kit.dropdown(S.strip, "teleLocation", opts, nil, nil)
  dd.row.Position = UDim2.new(0.63, 8, 0, 54)
  dd.row.Size = UDim2.new(0.24, -10, 0, 40)
  S.locDD = dd
  S.locSig = table.concat(names, "|")
end

--]] PAGE: JUMP — live-first teleport grid ----------------------------------------------
function Views.buildJump(frame)
  local S = {frame = frame, cards = {}, selected = nil, spotlightOpen = false,
    searchText = "", locSig = nil, locDD = nil}
  Views.S.jump = S
  local inner = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 10, 0, 10),
    Size = UDim2.new(1, -20, 1, -20),
  }, frame)

  -- ===== filter strip =====
  local strip = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.surface,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 0, 0, 0),
    Size = UDim2.new(1, 0, 0, 112),
    ZIndex = 3,
  }, inner)
  S.strip = strip
  Kit.corner(12, strip)
  Kit.grad(strip, Theme.C.raised, Theme.C.surface)
  Kit.stroke(Theme.C.lineSoft, 0.15, 1, strip)

  local modeSeg = Kit.segment(strip, "teleMode", {
    {label = "LIVE STOCK", value = "live"},
    {label = "FULL CATALOG", value = "catalog"},
  }, nil, nil)
  modeSeg.row.Position = UDim2.new(0.56, 10, 0, 8)
  modeSeg.row.Size = UDim2.new(0.44, -20, 0, 36)

  local function onSearch(text)
    S.searchText = text
    Views.refreshJump()
  end
  local search = Kit.search(strip, "name / engine...", onSearch)
  search.frame.Position = UDim2.new(0, 10, 0, 8)
  search.frame.Size = UDim2.new(0.55, -10, 0, 40)

  local tierDD = Kit.dropdown(strip, "teleTier", {
    {label = "ALL TIERS", value = "all"},
    {label = "TIER 1", value = "1"}, {label = "TIER 2", value = "2"},
    {label = "TIER 3", value = "3"}, {label = "TIER 4", value = "4"},
    {label = "TIER 5", value = "5"},
  }, nil, nil)
  tierDD.row.Position = UDim2.new(0, 10, 0, 54)
  tierDD.row.Size = UDim2.new(0.15, -10, 0, 40)

  S.tierDD = tierDD

  local sortDD = Kit.dropdown(strip, "teleSort", {
    {label = "TIER FIRST", value = "tier"},
    {label = "NAME A-Z", value = "name"},
    {label = "PRICE HI", value = "price"},
    {label = "PRICE LO", value = "pricelow"},
    {label = "NEAREST", value = "dist"},
  }, nil, nil)
  sortDD.row.Position = UDim2.new(0.21, 6, 0, 54)
  sortDD.row.Size = UDim2.new(0.16, -8, 0, 40)

  local availChip = Views.configChip(strip, "teleAvailable", "AVAILABLE ONLY", {color = Theme.C.ok})
  availChip.btn.Position = UDim2.new(0.40, 8, 0, 58)

  S.stats = Kit.label(strip, "--", {
    pos = UDim2.new(0, 10, 0, 98),
    size = UDim2.new(0.75, -10, 0, 14),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  Kit.button(strip, {text = "RESCAN", kind = "ghost", mono = true,
    size = UDim2.new(0, 96, 0, 30), pos = UDim2.new(1, -106, 0, 90)}, function()
    LiveV.rescan()
    Views.refreshJump()
    HUD.toast("World re-scanned", "info")
  end)

  -- location dropdown (options follow the live junkyard set)
  Views.rebuildLocDD(S)

  -- ===== spotlight bar (selected vehicle) =====
  local spot = Kit.mk("Frame", {
    BackgroundColor3 = Theme.C.raised,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 0, 0, 116),
    Size = UDim2.new(1, 0, 0, 104),
    Visible = false,
  }, inner)
  Kit.corner(12, spot)
  Kit.grad(spot, Theme.C.raised, Theme.C.surface)
  Kit.stroke(Theme.C.accent, 0.35, 1, spot)
  Kit.brackets(spot, 10, 1, 3)
  S.spot = spot
  local spotImg = Kit.imagePanel(spot, nil, "?")
  spotImg.frame.Position = UDim2.new(0, 8, 0, 8)
  spotImg.frame.Size = UDim2.new(0, 84, 0, 88)
  S.spotImg = spotImg
  S.spotTag = Kit.tierTag(spot, 5)
  S.spotTag.frame.Position = UDim2.new(0, 104, 0, 10)
  S.spotName = Kit.label(spot, "--", {
    pos = UDim2.new(0, 148, 0, 10),
    size = UDim2.new(1, -400, 0, 16),
    head = true, textSize = 13, color = Theme.C.ink, truncate = true,
  })
  S.spotStatus = Kit.label(spot, "--", {
    pos = UDim2.new(0, 148, 0, 28),
    size = UDim2.new(1, -400, 0, 13),
    mono = true, textSize = 10, color = Theme.C.ink3, truncate = true,
  })
  S.spotPrice = Kit.label(spot, "--", {
    pos = UDim2.new(0, 148, 0, 46),
    size = UDim2.new(0, 200, 0, 14),
    mono = true, textSize = 11, color = Theme.C.ok, truncate = true,
  })
  S.spotDist = Kit.label(spot, "--", {
    pos = UDim2.new(1, -206, 0, 10),
    size = UDim2.new(0, 96, 0, 14),
    mono = true, textSize = 11, color = Theme.C.ink2,
    align = Enum.TextXAlignment.Right,
  })
  S.spotGo = Kit.button(spot, {text = "JUMP", kind = "solid", mono = true,
    size = UDim2.new(0, 100, 0, 36), pos = UDim2.new(1, -112, 1, -46)}, function()
    if S.selected then LiveV.teleportTo(S.selected) end
  end)
  Kit.iconBtn(spot, "x", function()
    S.selected = nil
    Views.setSpotlight(S, nil)
  end, {pos = UDim2.new(1, -38, 0, 8), size = 28, textSize = 12, mono = true})

  -- ===== card grid =====
  local gridScroll = Kit.mk("ScrollingFrame", {
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    Position = UDim2.new(0, 0, 0, 116),
    Size = UDim2.new(1, 0, 1, -116),
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ScrollingDirection = Enum.ScrollingDirection.Y,
    ScrollBarThickness = 4,
    ScrollBarImageTransparency = 0.2,
    ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
  }, inner)
  Theme.bind(gridScroll, "ScrollBarImageColor3")
  Kit.paddingSides(0, gridScroll)
  local grid = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
  }, gridScroll)
  Kit.mk("UIGridLayout", {
    CellSize = UDim2.new(0.333, -7, 0, 172),
    CellPadding = UDim2.new(0, 10, 0, 10),
    SortOrder = Enum.SortOrder.LayoutOrder,
  }, grid)
  S.gridScroll = gridScroll
  S.grid = grid

  for i = 1, #Cat.LIST do
    local entry = Cat.LIST[i]
    Views.makeJumpCard(S, entry)
  end
  S.empty = Kit.emptyState(grid, "No junkyard vehicles in the world right now - new spawns appear here instantly.")
  S.empty.Size = UDim2.new(1, 0, 0, 60)
  S.empty.Visible = false

  -- filter reactions
  Conf.listen("teleMode", function() Views.refreshJump() end)
  Conf.listen("teleTier", function() Views.refreshJump() end)
  Conf.listen("teleSort", function() Views.refreshJump() end)
  Conf.listen("teleAvailable", function() Views.refreshJump() end)
  Conf.listen("teleLocation", function() Views.refreshJump() end)

  Views.refreshJump()
end

function Views.makeJumpCard(S, entry)
  local card = Kit.mk("Frame", {
    Name = "Card_" .. tostring(entry.idx),
    BackgroundColor3 = Theme.C.surface,
    BorderSizePixel = 0,
    ClipsDescendants = true,
  }, S.grid)
  Kit.corner(12, card)
  Kit.grad(card, Theme.C.raised, Theme.C.surface)
  Kit.stroke(Theme.C.lineSoft, 0.15, 1, card)
  local img = Kit.imagePanel(card, entry.image, entry.name:sub(1, 2):upper())
  img.frame.Position = UDim2.new(0, 6, 0, 6)
  img.frame.Size = UDim2.new(1, -12, 0, 74)
  local tag = Kit.tierTag(card, entry.tier)
  tag.frame.Position = UDim2.new(0, 12, 0, 12)
  local name = Kit.label(card, entry.name, {
    pos = UDim2.new(0, 8, 0, 84),
    size = UDim2.new(1, -16, 0, 15),
    head = true, textSize = 12, color = Theme.C.ink, truncate = true,
  })
  local price = Kit.label(card, Utils.fmtMoney(Cat.price(entry)), {
    pos = UDim2.new(0, 8, 0, 101),
    size = UDim2.new(0.55, 0, 0, 13),
    mono = true, textSize = 11, color = Theme.C.ink2, truncate = true,
  })
  local engine = Kit.label(card, entry.engine or "", {
    pos = UDim2.new(1, -74, 0, 101),
    size = UDim2.new(0, 66, 0, 13),
    mono = true, textSize = 9, color = Theme.C.ink3,
    align = Enum.TextXAlignment.Right, truncate = true,
  })
  local status = Kit.label(card, "--", {
    pos = UDim2.new(0, 8, 0, 118),
    size = UDim2.new(1, -90, 0, 12),
    mono = true, textSize = 9, color = Theme.C.ink3, truncate = true,
  })
  local dist = Kit.label(card, "--", {
    pos = UDim2.new(1, -80, 0, 118),
    size = UDim2.new(0, 72, 0, 12),
    mono = true, textSize = 9, color = Theme.C.ink3,
    align = Enum.TextXAlignment.Right, truncate = true,
  })
  local go = Kit.button(card, {text = "GO", kind = "line", mono = true,
    size = UDim2.new(1, -16, 0, 32), pos = UDim2.new(0, 8, 1, -38)}, function()
    LiveV.teleportTo(entry)
  end)
  -- click anywhere on the card (except the GO button) selects it in the spotlight
  card.InputBegan:Connect(function(io)
    if io.UserInputType == Enum.UserInputType.MouseButton1
        or io.UserInputType == Enum.UserInputType.Touch then
      local overGo = false
      local ap, asz = go.AbsolutePosition, go.AbsoluteSize
      if io.Position.X >= ap.X and io.Position.X <= ap.X + asz.X
          and io.Position.Y >= ap.Y and io.Position.Y <= ap.Y + asz.Y then
        overGo = true
      end
      if not overGo then Views.setSpotlight(S, entry) end
    end
  end)
  local handle = {card = card, entry = entry, img = img, tag = tag, price = price,
    status = status, dist = dist, go = go}
  S.cards[entry] = handle
  return handle
end

function Views.setSpotlight(S, entry)
  local open = entry ~= nil
  S.selected = entry
  if not (S.spot and S.spot.Parent) then return end
  S.spot.Visible = open
  if S.gridScroll then
    S.gridScroll.Position = open and UDim2.new(0, 0, 0, 228) or UDim2.new(0, 0, 0, 116)
    S.gridScroll.Size = open and UDim2.new(1, 0, 1, -228) or UDim2.new(1, 0, 1, -116)
  end
  if not open then return end
  S.spotImg.setImage(entry.image, entry.name:sub(1, 2):upper())
  S.spotTag.set(entry.tier)
  S.spotName.Text = entry.name
  local sum = LiveV.entryLiveSummary(entry)
  local price = (sum and sum.price) or Cat.price(entry)
  S.spotPrice.Text = Utils.fmtMoney(price)
  local statusText
  if not sum then
    statusText = "OFF WORLD - not in any junkyard right now"
  elseif sum.avail > 0 then
    statusText = ("AVAILABLE - %d in world"):format(sum.count)
  else
    statusText = ("IN USE - %d in world, nearest first"):format(sum.count)
  end
  S.spotStatus.Text = statusText
  S.spotDist.Text = (sum and sum.nearestDist ~= math.huge) and ("NEAR " .. Utils.fmtDist(sum.nearestDist)) or "--"
  S.spotGo.BackgroundColor3 = sum and Theme.C.accent or Theme.C.sunken
  S.spotGo.TextColor3 = sum and Theme.C.sunken or Theme.C.ink3
end

function Views.refreshJump()
  local S = Views.S.jump
  if not (S and S.frame and S.frame.Parent) then return end

  -- rebuild the location dropdown when the live junkyard set changes
  if S.strip and S.strip.Parent then
    local sig = table.concat(Views.locationNames(), "|")
    if sig ~= S.locSig then
      Views.rebuildLocDD(S)
    end
  end

  local liveMode = CONFIG.teleMode ~= "catalog"
  local q = Utils.norm(S.searchText or "")
  local tierFilter = CONFIG.teleTier or "all"
  local locFilter = CONFIG.teleLocation or "all"
  local availOnly = CONFIG.teleAvailable == true
  local shown = 0
  local live, avail = LiveV.liveTotals()

  for _, h in pairs(S.cards) do
    local entry = h.entry
    local sum = LiveV.entryLiveSummary(entry)
    local visible = true
    if liveMode and not sum then visible = false end
    if visible and tierFilter ~= "all" and tostring(entry.tier) ~= tierFilter then visible = false end
    if visible and #q > 0 then
      local hay = entry.norm .. Utils.norm(entry.slug) .. Utils.norm(entry.engine or "")
      if not hay:find(q, 1, true) then visible = false end
    end
    if visible and locFilter ~= "all" then
      local list = LiveV.instancesOf(entry)
      local found = false
      if list then
        for i = 1, #list do
          local info = LiveV.tracked[list[i]]
          if info and info.location == locFilter then found = true end
        end
      end
      if not found then visible = false end
    end
    if visible and availOnly then
      if not sum or sum.avail == 0 then visible = false end
    end
    h.card.Visible = visible
    if visible then
      shown = shown + 1
      h.card.LayoutOrder = tonumber(Views.sortKey(CONFIG.teleSort, entry,
        sum and sum.nearestDist or nil)) or 0
    end
    -- live data
    local price = (sum and sum.price) or Cat.price(entry)
    h.price.Text = Utils.fmtMoney(price)
    if not sum then
      h.status.Text = liveMode and "NOT SPAWNED" or "OFF WORLD"
      h.status.TextColor3 = Theme.C.ink3
      h.dist.Text = "--"
      h.go.BackgroundColor3 = Theme.C.sunken
      h.go.TextColor3 = Theme.C.ink3
    else
      if sum.avail > 0 then
        h.status.Text = ("AVAILABLE x%d"):format(sum.avail)
        h.status.TextColor3 = Theme.C.ok
        h.go.BackgroundColor3 = Theme.C.accent
        h.go.TextColor3 = Theme.C.sunken
      else
        h.status.Text = "IN USE"
        h.status.TextColor3 = Theme.C.warn
        h.go.BackgroundColor3 = Theme.C.sunken
        h.go.TextColor3 = Theme.C.ink3
      end
      h.dist.Text = sum.nearestDist ~= math.huge and Utils.fmtDist(sum.nearestDist) or "--"
    end
  end

  if liveMode then
    S.stats.Text = ("LIVE STOCK // %d vehicles in world // %d available // %d shown"):format(live, avail, shown)
  else
    S.stats.Text = ("%d shown of %d catalog vehicles // %d live in world // %d available")
      :format(shown, #Cat.LIST, live, avail)
  end
  S.empty.Visible = liveMode and shown == 0

  -- keep the spotlight (if open) in sync
  if S.selected then
    local stillVisible = S.cards[S.selected] and S.cards[S.selected].card.Visible
    if stillVisible then
      Views.setSpotlight(S, S.selected)
    else
      Views.setSpotlight(S, nil)
    end
  end
end

--]] PAGE: ALERTS — spawn alert rules + session feed ----------------------------------
function Views.buildAlerts(frame)
  local S = {frame = frame, lastCount = -1, lastTopKey = nil}
  Views.S.alerts = S
  local inner = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 10, 0, 10),
    Size = UDim2.new(1, -20, 1, -20),
  }, frame)

  -- left: rules (v3.1: the rule list SCROLLS inside its panel — on short
  -- mobile stages the rows no longer clip behind the footer)
  local rules = Kit.panel(inner, "ALERT RULES // T3-T5", 1, 420)
  rules.frame.Position = UDim2.new(0, 0, 0, 0)
  rules.frame.Size = UDim2.new(0.38, -4, 1, 0)
  local rc = Kit.scroll(rules.content, {
    pos = UDim2.new(0, 10, 0, 4),
    size = UDim2.new(1, -20, 1, -8),
    padding = 6,
  })

  Kit.toggle(rc, "notifEnabled", "Spawn alerts", "Master switch for tier 3-5 spawn events", 1)
  Kit.toggle(rc, "notifSound", "Spawn sound", "The game's own T4/T5 spawn jingle", 2)
  local t3 = Kit.toggle(rc, "notifT3", "Tier 3 alerts", nil, 3)
  local t4 = Kit.toggle(rc, "notifT4", "Tier 4 alerts", nil, 4)
  local t5 = Kit.toggle(rc, "notifT5", "Tier 5 alerts", nil, 5)
  for _, t in ipairs({{t3, 3}, {t4, 4}, {t5, 5}}) do
    local tag = Kit.tierTag(t.row, t[2])
    tag.frame.Position = UDim2.new(1, -108, 0.5, -10)
  end
  local dur = Kit.slider(rc, "notifDuration", 2, 20, 1, "Card duration",
    function(v) return tostring(math.floor(v)) .. "s" end, 6)
  local max = Kit.slider(rc, "notifMax", 1, 10, 1, "Max cards on screen",
    function(v) return tostring(math.floor(v)) end, 7)
  Kit.segment(rc, "notifPosition", {
    {label = "RIGHT EDGE", value = "Right"},
    {label = "LEFT EDGE", value = "Left"},
  }, nil, nil, 8)

  -- right: feed
  local feed = Kit.panel(inner, "FEED", 2, 420)
  feed.frame.Position = UDim2.new(0.38, 4, 0, 0)
  feed.frame.Size = UDim2.new(0.62, -4, 1, 0)
  S.feedTitle = feed
  S.feedCount = Kit.label(feed.frame, "--", {
    pos = UDim2.new(0, 92, 0, 5),
    size = UDim2.new(0, 60, 0, 14),
    mono = true, textSize = 11, color = Theme.C.accentSoft,
  })
  Theme.bind(S.feedCount, "TextColor3", "accentSoft")
  Kit.button(feed.frame, {text = "CLEAR FEED", kind = "ghost", mono = true,
    size = UDim2.new(0, 96, 0, 20), pos = UDim2.new(1, -106, 0, 4)}, function()
    Notif.clear()
    Views.refreshAlerts()
    HUD.toast("Spawn feed cleared", "info")
  end)
  S.feedScroll = Kit.scroll(feed.content, {
    pos = UDim2.new(0, 10, 0, 4),
    size = UDim2.new(1, -20, 1, -8),
    padding = 6,
  })
  S.feedEmpty = Kit.emptyState(S.feedScroll, "No spawns recorded this session - T3/T4/T5 spawns land here.")

  Views.refreshAlerts()
end

function Views.refreshAlerts()
  local S = Views.S.alerts
  if not (S and S.frame and S.frame.Parent) then return end
  local n = #Notif.HISTORY
  local topKey = Notif.HISTORY[1] and (Notif.HISTORY[1].name .. tostring(Notif.HISTORY[1].order)) or nil
  if n == S.lastCount and topKey == S.lastTopKey then
    S.feedCount.Text = tostring(n) .. " RECORDS"
    return
  end
  S.lastCount = n
  S.lastTopKey = topKey
  -- rebuild the feed rows (spawn events are rare, so this is cheap)
  for _, c in ipairs(S.feedScroll:GetChildren()) do
    if c:IsA("Frame") and c.Name == "FeedRow" then c:Destroy() end
  end
  S.feedScroll.CanvasPosition = Vector2.new(0, 0)
  for i = n, 1, -1 do
    local rec = Notif.HISTORY[i]
    local row = Kit.mk("Frame", {
      Name = "FeedRow",
      BackgroundColor3 = Theme.C.raised,
      BorderSizePixel = 0,
      Size = UDim2.new(1, 0, 0, 46),
      LayoutOrder = -i,  -- newest first
    }, S.feedScroll)
    Kit.corner(10, row)
    Kit.stroke(Theme.C.lineSoft, 0.2, 1, row)
    local bar = Kit.mk("Frame", {
      BackgroundColor3 = Cat.TIER_COLOR[rec.tier] or Theme.C.ink3,
      BorderSizePixel = 0,
      Size = UDim2.new(0, 3, 1, 0),
    }, row)
    Kit.corner(2, bar)
    local tag = Kit.tierTag(row, rec.tier)
    tag.frame.Position = UDim2.new(0, 10, 0.5, -10)
    Kit.label(row, rec.name or "?", {
      pos = UDim2.new(0, 54, 0, 7),
      size = UDim2.new(1, -214, 0, 15),
      head = true, textSize = 12, color = Theme.C.ink, truncate = true,
    })
    Kit.label(row, ((rec.price and rec.price > 0) and (Utils.fmtMoney(rec.price) .. "  ·  ") or "")
      .. (rec.location or "?"), {
      pos = UDim2.new(0, 54, 0, 25),
      size = UDim2.new(1, -214, 0, 13),
      mono = true, textSize = 10, color = Theme.C.ink2, truncate = true,
    })
    Kit.label(row, rec.time or "", {
      pos = UDim2.new(1, -100, 0, 0),
      size = UDim2.new(0, 90, 1, 0),
      mono = true, textSize = 10, color = Theme.C.ink3,
      align = Enum.TextXAlignment.Right,
    })
  end
  S.feedEmpty.Visible = n == 0
  S.feedCount.Text = tostring(n) .. " RECORDS"
end

--]] PAGE: SYSTEM — appearance, storage, sources, danger zone ---------------------------
function Views.buildSystem(frame)
  local S = {frame = frame}
  Views.S.system = S
  local inner = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 10, 0, 10),
    Size = UDim2.new(1, -20, 1, -20),
  }, frame)
  local scroll = Kit.scroll(inner, {padding = 10})
  local order = 0
  local function nextOrder()
    order = order + 1
    return order
  end

  -- appearance
  local look = Kit.panel(scroll, "APPEARANCE", nextOrder(), 186)
  Kit.label(look.content, "ACCENT", {
    pos = UDim2.new(0, 10, 0, 8),
    size = UDim2.new(0, 80, 0, 24),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  local tintRow = Kit.mk("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.new(0, 96, 0, 4),
    Size = UDim2.new(1, -106, 0, 32),
  }, look.content)
  Kit.mk("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 4),
    SortOrder = Enum.SortOrder.LayoutOrder,
  }, tintRow)
  Views.enumChips(tintRow, "accent", {
    {label = "ORANGE",  value = "orange",  color = Theme.ACCENTS.orange[1]},
    {label = "VIOLET",  value = "violet",  color = Theme.ACCENTS.violet[1]},
    {label = "BLUE",    value = "blue",    color = Theme.ACCENTS.blue[1]},
    {label = "CYAN",    value = "cyan",    color = Theme.ACCENTS.cyan[1]},
    {label = "EMERALD", value = "emerald", color = Theme.ACCENTS.emerald[1]},
    {label = "CRIMSON", value = "crimson", color = Theme.ACCENTS.crimson[1]},
  })
  local blurT = Kit.toggle(look.content, "blurEnabled", "Backdrop blur",
    IS_TOUCH and "Auto-disabled on touch devices (mobile performance)"
      or "Frosted glass backdrop behind the console", nil)
  blurT.row.Position = UDim2.new(0, 10, 0, 44)
  blurT.row.Size = UDim2.new(0.5, -12, 0, 54)
  local animT = Kit.toggle(look.content, "animations", "Animations",
    "Micro-interactions and panel transitions", nil)
  animT.row.Position = UDim2.new(0.5, 2, 0, 44)
  animT.row.Size = UDim2.new(0.5, -12, 0, 54)
  local scaleSlider = Kit.slider(look.content, "uiScale", 0.75, 1.25, 0.05, "Console scale",
    function(v) return string.format("%.2fx", v) end)
  scaleSlider.row.Position = UDim2.new(0, 10, 0, 108)
  scaleSlider.row.Size = UDim2.new(1, -20, 0, 64)

  -- storage
  local storage = Kit.panel(scroll, "STORAGE // " .. CONFIG_FILE, nextOrder(), 92)
  S.storageTitle = storage
  S.storageStatus = Kit.label(storage.content, "--", {
    pos = UDim2.new(0, 10, 0, 6),
    size = UDim2.new(1, -20, 0, 26),
    mono = true, textSize = 10, color = Theme.C.ink2, wrap = true,
  })
  Kit.button(storage.content, {text = "SAVE NOW", kind = "ghost", mono = true,
    size = UDim2.new(0, 120, 0, 32), pos = UDim2.new(0, 10, 1, -38)}, function()
    if Conf.saveNow() then
      HUD.toast("Configuration saved to " .. CONFIG_FILE, "success")
    else
      HUD.toast("This executor does not allow file writes", "error")
    end
  end)
  Kit.button(storage.content, {text = "RESTORE DEFAULTS", kind = "danger", mono = true,
    size = UDim2.new(0, 150, 0, 32), pos = UDim2.new(0, 140, 1, -38)}, function()
    HUD.modal({
      title = "Restore all defaults?",
      body = "Every setting returns to factory values and the console rebuilds itself.",
      buttons = {
        {label = "RESTORE", kind = "danger", callback = function()
          Conf.reset()
          Theme.setAccent(CONFIG.accent)
          HUD.rebuild()
          HUD.toast("Settings restored to defaults", "success")
        end},
        {label = "CANCEL"},
      },
    })
  end)

  -- data sources (live-computed, honest)
  local sources = Kit.panel(scroll, "DATA SOURCES", nextOrder(), 196)
  S.srcRows = {}
  local srcDefs = {
    "PROFILE REPLICA (MONEY, NET WORTH, OWNED CARS)",
    "VEHICLES.DATA (GAME CATALOG)",
    "ANALYTICS.NETWORTH (GAME FORMULA)",
    "JUNKYARDS MODULE (GAME NAMES)",
    "TIERCOLORS MODULE (GAME COLORS)",
    "JUNKVEHICLE TAG (LIVE SPAWNS)",
    "CONFIG PERSISTENCE (WRITEFILE)",
  }
  for i = 1, #srcDefs do
    local row = Kit.specRow(sources.content, srcDefs[i], i)
    row.frame.Position = UDim2.new(0, 10, 0, 2 + (i - 1) * 24)
    row.frame.Size = UDim2.new(1, -20, 0, 24)
    S.srcRows[i] = row
  end

  -- session / about + danger zone
  local about = Kit.panel(scroll, "SESSION", nextOrder(), 160)
  Kit.label(about.content, "ZENX GLASS v" .. VERSION, {
    pos = UDim2.new(0, 10, 0, 4),
    size = UDim2.new(1, -20, 0, 13),
    head = true, textSize = 12, color = Theme.C.ink,
  })
  Kit.label(about.content, BUILD, {
    pos = UDim2.new(0, 10, 0, 19),
    size = UDim2.new(1, -20, 0, 12),
    mono = true, textSize = 10, color = Theme.C.ink3,
  })
  Kit.label(about.content,
    IS_TOUCH and "TOUCH: drag the top bar to move  ·  tap the mini badge to reopen  ·  the Car Tracker tool tap-toggles"
    or "P / RIGHT-SHIFT toggle console  ·  ESC hide  ·  tool \"Car Tracker\" click toggles", {
    pos = UDim2.new(0, 10, 0, 35),
    size = UDim2.new(1, -20, 0, 12),
    mono = true, textSize = 10, color = Theme.C.ink3, wrap = true,
  })
  Kit.label(about.content, "Honesty note: lifetime money earned/spent and lifetime cars purchased are server-side analytics - shown as UNAVAILABLE, never faked.", {
    pos = UDim2.new(0, 10, 0, 54),
    size = UDim2.new(1, -20, 0, 24),
    body = true, textSize = 10, color = Theme.C.ink2, wrap = true,
  })
  Kit.label(about.content, "Visual direction: black + charcoal glass, silver hairlines, selective orange accent.", {
    pos = UDim2.new(0, 10, 0, 82),
    size = UDim2.new(1, -20, 0, 22),
    body = true, textSize = 10, color = Theme.C.ink3, wrap = true,
  })
  Kit.button(about.content, {text = "UNLOAD ZENX", kind = "danger", mono = true,
    size = UDim2.new(0, 140, 0, 32), pos = UDim2.new(0, 10, 1, -38)}, function()
    HUD.modal({
      title = "Unload ZENX?",
      body = "Stops every loop, removes ESP, alerts, the tool and all GUI instances. Re-execute the script to restart.",
      buttons = {
        {label = "UNLOAD", kind = "danger", callback = function()
          Main.unload()
        end},
        {label = "CANCEL"},
      },
    })
  end)

  Views.refreshSystem()
end

function Views.refreshSystem()
  local S = Views.S.system
  if not (S and S.frame and S.frame.Parent) then return end
  S.storageStatus.Text = "STATUS // " .. Conf.persistStatus()
    .. "  ·  file: " .. CONFIG_FILE
    .. "  ·  writes are schema-validated and debounced"
  local ok, warn, un = Theme.C.ok, Theme.C.warn, Theme.C.ink3
  S.srcRows[1].set(Profile.isConnected() and "LIVE" or "CONNECTING", Profile.isConnected() and ok or warn)
  S.srcRows[2].set(Cat.GameVehicles and "LIVE" or "STATIC FALLBACK", Cat.GameVehicles and ok or warn)
  S.srcRows[3].set(Cat.GameNetworth and "LIVE" or "FALLBACK", Cat.GameNetworth and ok or warn)
  S.srcRows[4].set(Cat.GameJunkyards and "LIVE" or "STATIC FALLBACK", Cat.GameJunkyards and ok or warn)
  S.srcRows[5].set(Cat.GameTierColors and "LIVE" or "STATIC FALLBACK", Cat.GameTierColors and ok or warn)
  S.srcRows[6].set("LIVE (CollectionService)", ok)
  local rw = HAS_WRITEFILE and HAS_READFILE
  S.srcRows[7].set(rw and "SAVED" or "SESSION ONLY", rw and ok or warn)
end

--]] MAIN — runtime coordinator -------------------------------------------------------
-- The single heartbeat owns ALL scheduling. v2.x scanned the world up to three
-- times per second on some paths (heartbeat scan + refreshData + again inside
-- refreshData); v3.0 has exactly one scan owner and page-specific refresh gates.

Main.timers = {clock = 0, data = 0, scan = 0, esp = 0, status = 0}
Main.dataDirty = false
Main.nwBaseline = nil
Main.tool = nil

function Main.markDataDirty()
  Main.dataDirty = true
end

-- Data refresh WITHOUT any world scan (scanning is owned by the 1s tick).
function Main.refreshData(force)
  Profile.trackMoney()
  if force then Main.dataDirty = true end
  if Main.dataDirty and HUD.isOpen() then
    Main.dataDirty = false
    local page = HUD.activePage
    if page == "overview" and Views.refreshOverview then
      pcall(Views.refreshOverview)
    elseif page == "live" and Views.refreshLive then
      pcall(Views.refreshLive)
    elseif page == "jump" and Views.refreshJump then
      pcall(Views.refreshJump)
    elseif page == "alerts" and Views.refreshAlerts then
      pcall(Views.refreshAlerts)
    elseif page == "system" and Views.refreshSystem then
      pcall(Views.refreshSystem)
    end
    HUD.refreshTopbar()
    HUD.refreshFooter()
  end
end

function Main.toast(message, kind)
  HUD.toast(message, kind)
end

function Main.tick(dt)
  if LOOPS_STOP or not alive then return end
  Tasks.pump()
  local T = Main.timers
  T.clock = T.clock + dt
  T.data = T.data + dt
  T.scan = T.scan + dt
  T.esp = T.esp + dt
  T.status = T.status + dt

  -- ESP pass (only while enabled or visuals remain to clean up)
  if T.esp >= 0.25 then
    T.esp = 0
    if CONFIG.espGlobal == true or next(ESPSys.track) ~= nil then
      local ok, err = pcall(ESPSys.update)
      if not ok then logErr("esp update", err) end
    end
  end

  -- 1-second tick: single world scan + light per-page refresh
  if T.scan >= 1 then
    T.scan = 0
    local needScan = CONFIG.notifEnabled == true
      or CONFIG.espGlobal == true
      or HUD.isOpen()
    if needScan then
      LiveV.rescan()
      -- refreshData does NOT scan here (that was the v2.x double-scan); it keeps
      -- session money tracking alive while the console is hidden and flushes
      -- the dirty flag when it is open
      Main.refreshData(false)
    end
  end

  if T.clock >= 1 then
    T.clock = 0
    if HUD.isOpen() then
      HUD.refreshTopbar()
      HUD.refreshFooter()
      local page = HUD.activePage
      if page == "live" and Views.refreshLive then
        pcall(Views.refreshLive)
      elseif page == "alerts" and Views.refreshAlerts then
        pcall(Views.refreshAlerts)
      end
    end
    -- minimized badge keeps its live count current
    if HUD.miniBadge and HUD.miniBadge.Visible then
      local live = select(1, LiveV.liveTotals())
      HUD.miniSetLive(live)
    end
  end

  -- 2-second tick: profile-derived data (money, net worth, session)
  if T.data >= 2 then
    T.data = 0
    if HUD.isOpen() then
      Main.refreshData(true)
    end
  end

  -- 3-second tick: jump board status refresh
  if T.status >= 3 then
    T.status = 0
    if HUD.isOpen() and HUD.activePage == "jump" and Views.refreshJump then
      pcall(Views.refreshJump)
    end
  end
end

--]] BACKPACK TOOL --------------------------------------------------------------------
function Main.ensureTool()
  pcall(function()
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if not backpack then return end
    -- re-use our own tool if it already exists
    local existing = backpack:FindFirstChild("Car Tracker")
    if existing and existing:IsA("Tool") and existing:GetAttribute("ZCT_Marker") == true then
      Main.tool = existing
      return
    end
    local charTool = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Car Tracker")
    if charTool and charTool:IsA("Tool") and charTool:GetAttribute("ZCT_Marker") == true then
      Main.tool = charTool
      return
    end
    local tool = Instance.new("Tool")
    tool.Name = "Car Tracker"
    tool.RequiresHandle = false
    tool.CanBeDropped = false
    tool.ToolTip = IS_TOUCH
      and "ZENX Glass - tap while equipped to toggle the console"
      or "ZENX Glass - click to toggle the console (or press P)"
    tool:SetAttribute("ZCT_Marker", true)
    tool.TextureId = ""
    tool.Activated:Connect(function()
      HUD.toggle()
    end)
    tool.Parent = backpack
    Main.tool = tool
  end)
end

--]] VIEWPORT REFIT ---------------------------------------------------------------------
-- v3.1: re-fit the console whenever the SCREEN changes (rotation, resolution,
-- executor viewport). The old build only listened for the camera being REPLACED,
-- so rotating an Android device left a stale, possibly clipped window.
Main.vpConn = nil
Main.vpDebounce = nil
function Main.bindViewport()
  if Main.vpConn then
    pcall(function() Main.vpConn:Disconnect() end)
    Main.vpConn = nil
  end
  local cam = Workspace.CurrentCamera
  if not cam then return end
  Main.vpConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
    if Main.vpDebounce then Tasks.cancel(Main.vpDebounce) end
    Main.vpDebounce = Tasks.delay(0.2, function()
      Main.vpDebounce = nil
      HUD.checkViewport()
    end)
  end)
  bind(Main.vpConn)
end

--]] EVENT WIRING (all tracked, event-driven) --------------------------------------------
function Main.bindEvents()
  -- live junkyard vehicles: the game's own tag lifecycle
  bind(CollectionService:GetInstanceAddedSignal("JunkVehicle"):Connect(function(model)
    Tasks.delay(0.4, function()
      if alive then LiveV.register(model, true) end
    end)
  end))
  bind(CollectionService:GetInstanceRemovedSignal("JunkVehicle"):Connect(function(model)
    LiveV.unregister(model)
  end))

  -- respawn: keep GUI (ResetOnSpawn=false) and re-seat the tool
  bind(LocalPlayer.CharacterAdded:Connect(function()
    Tasks.delay(0.5, function()
      if alive then Main.ensureTool() end
    end)
  end))

  -- keybinds (same as v2.x; harmless on Android where there is no keyboard —
  -- the mini badge and the Car Tracker tool are the mobile toggle paths)
  bind(UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == Enum.KeyCode.P or input.KeyCode == Enum.KeyCode.RightShift then
      HUD.toggle()
    elseif input.KeyCode == Enum.KeyCode.Escape then
      if HUD.isOpen() then HUD.hide() end
    end
  end))

  -- responsiveness / camera changes (rebind the ViewportSize listener too,
  -- because a camera swap orphans the old connection)
  bind(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    HUD.checkViewport()
    Main.bindViewport()
  end))
  Main.bindViewport()

  -- v3.1: Android on-screen keyboard — lift the console out of the keyboard's
  -- way while typing, restore afterwards. Property is mobile-only; the whole
  -- hook is pcall-guarded so desktops skip it silently.
  pcall(function()
    bind(UserInputService:GetPropertyChangedSignal("OnScreenKeyboardVisible"):Connect(function()
      pcall(HUD.onKeyboard, UserInputService.OnScreenKeyboardVisible == true)
    end))
  end)
end

--]] CLEANUP ------------------------------------------------------------------------------
-- Everything this script created is reachable through owned references:
-- CONNS, Tasks, ESPSys.track (all FX instances), the ZENX_FX folder, three GUIs,
-- the blur and the tool. No Workspace descendant scans are needed.
local function cleanup()
  if not alive then return end
  alive = false
  LOOPS_STOP = true

  Tasks.clear()
  for i = #CONNS, 1, -1 do
    pcall(function() CONNS[i]:Disconnect() end)
    table.remove(CONNS, i)
  end

  ESPSys.clearAll()
  pcall(function()
    if ESPSys.fx then ESPSys.fx:Destroy() end
    ESPSys.fx = nil
  end)

  pcall(function()
    for _, name in ipairs({
      "ZENX_Console", "ZENX_Feed", "ZENX_Mini",
      "ZCT_Hub", "ZCT_Toasts", "ZCT_Notifs", "ZCT_Mini",  -- v2.x leftovers
    }) do
      local g = PlayerGui:FindFirstChild(name)
      if g then g:Destroy() end
    end
  end)
  pcall(function()
    if HUD.blur then HUD.blur:Destroy() end
    HUD.blur = nil
  end)
  pcall(function()
    if Main.tool then Main.tool:Destroy() end
    Main.tool = nil
  end)

  if genv.__ZENX_CAR_TRACKER_CLEANUP == cleanup then
    genv.__ZENX_CAR_TRACKER_CLEANUP = nil
  end
end
Main.unload = cleanup
genv.__ZENX_CAR_TRACKER_CLEANUP = cleanup

--]] BOOT ---------------------------------------------------------------------------------
-- v3.1: every boot step is individually pcall-wrapped. In v3.0 a single
-- throwing step (the Theme.bind crash) aborted the WHOLE boot chain, which is
-- why the console never appeared at all; now a failed step logs and the rest
-- of the boot continues.
local function step(name, fn)
  local ok, err = pcall(fn)
  if not ok then logErr("boot " .. tostring(name), err) end
  return ok
end

local function boot()
  step("config", Conf.load)
  step("accent", function() Theme.setAccent(CONFIG.accent) end)
  if IS_TOUCH and CONFIG.blurEnabled == true then
    -- Android: BlurEffect is a full-screen post pass — turn it off once and
    -- persist the choice so the toggle in SYSTEM reflects reality.
    step("mobile blur off", function() Conf.set("blurEnabled", false) end)
  end

  -- module registry (lazy build on first visit, in-place refresh afterwards)
  HUD.registerPage({id = "overview", label = "OVERVIEW", build = Views.buildOverview,   refresh = Views.refreshOverview})
  HUD.registerPage({id = "live",     label = "LIVE",     build = Views.buildLive,       refresh = Views.refreshLive})
  HUD.registerPage({id = "jump",     label = "JUMP",     build = Views.buildJump,       refresh = Views.refreshJump})
  HUD.registerPage({id = "alerts",   label = "ALERTS",   build = Views.buildAlerts,     refresh = Views.refreshAlerts})
  HUD.registerPage({id = "system",   label = "SYSTEM",   build = Views.buildSystem,     refresh = Views.refreshSystem})

  -- data layer first: replica hooks fire immediately when already loaded
  step("profile", Profile.connect)

  -- baseline scan BEFORE the UI build so the live board has the real world set
  -- on first paint (existing stock never triggers spawn alerts)
  step("scan", LiveV.rescan)

  step("hud", HUD.build)
  step("viewport", function() HUD.checkViewport() end)
  step("events", Main.bindEvents)
  step("tool", Main.ensureTool)
  step("heartbeat", function()
    bind(RunService.Heartbeat:Connect(function(dt)
      Main.tick(dt)
    end))
  end)

  if HUD.root then
    step("show", HUD.show)
  else
    warn("[ZENX] console could not be built — check the boot errors above")
  end
  Tasks.delay(0.6, function()
    if alive then
      local n = 0
      for _ in pairs(LiveV.tracked) do n = n + 1 end
      HUD.toast(("ZENX Glass ready // %d junk vehicles live // %s"):format(n,
        IS_TOUCH and "mini badge reopens the console" or "[P] toggles"), "success")
    end
  end)
end

boot()

-- Re-execute safety: when this file is executed again, the cleanup hook above
-- asks the previous copy to release every connection, task and instance first.
