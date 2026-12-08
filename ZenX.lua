-- ZENX Vehicle Intelligence — WindUI shell, HTML-faithful body
-- file: zenx_windui_v2.lua | game: Junk Mechanics | target: Roblox client (executor)
-- local-only. no RemoteEvents, no server calls.

local UIS       = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

local WindUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua"))()

-- ============================================================
-- DATA
-- ============================================================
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
    local d = {}; for k, val in pairs(v) do d[k] = val end
    d.profit = v.sell - v.price
    d.margin = (v.sell - v.price) / v.price * 100
    table.insert(DEALS, d)
  end
end

local THEMES = {
  Ocean=Color3.fromHex("#168bff"), ZenX=Color3.fromHex("#168bff"),
  Ember=Color3.fromHex("#ff8a45"), Forest=Color3.fromHex("#49bd83"),
  Nebula=Color3.fromHex("#9b83ff"), Emerald=Color3.fromHex("#21c99a"),
  Crimson=Color3.fromHex("#ff526c"),
}
local DEFAULTS = {
  theme="Ocean", compact=false, animations=true, blur=true, notifications=true, scale=100, transparency=55,
  espEnabled=true, highlight=true, billboard=true, buyableOnly=false, junkyardOnly=true,
  maxDistance=500, maxLabels=20, interval=1.0, labelPosition="Above",
  tierVisibility={true,true,true,true,true},
  fields={name=true,tier=true,price=true,weight=true,distance=true,reason=false,sell=true,profit=true},
}
local config = {}
for k, v in pairs(DEFAULTS) do
  if type(v) == "table" then
    local c = {}; for kk, vv in pairs(v) do c[kk] = vv end
    config[k] = c
  else config[k] = v end
end

-- Palette
local ACCENT  = THEMES[config.theme]
local CYAN    = Color3.fromHex("#39d9ff")
local TEXT_C  = Color3.fromHex("#ffffff")
local MUTED_C = Color3.fromHex("#9ba8b8")
local BG_DARK = Color3.fromHex("#030407")
local GREEN   = Color3.fromHex("#37d99a")
local AMBER   = Color3.fromHex("#ffb454")
local RED_C   = Color3.fromHex("#ff647d")
local LINE_C  = Color3.fromHex("#ffffff")

local ACCENT_ELEMENTS = {}
local function tag(inst, kind) table.insert(ACCENT_ELEMENTS, {inst=inst, kind=kind}) end
local function applyTheme()
  ACCENT = THEMES[config.theme] or THEMES.Ocean
  for _, item in ipairs(ACCENT_ELEMENTS) do
    if item.inst and item.inst.Parent then
      if item.kind == "bg" then item.inst.BackgroundColor3 = ACCENT
      elseif item.kind == "text" then item.inst.TextColor3 = ACCENT end
    end
  end
end

-- ============================================================
-- PRIMITIVES
-- ============================================================
local function mk(c, p, k)
  local i = Instance.new(c)
  for kk, v in pairs(p or {}) do if kk ~= "Parent" then i[kk] = v end end
  if p and p.Parent then i.Parent = p.Parent end
  if k then for _, x in ipairs(k) do x.Parent = i end end
  return i
end
local function fr(p,k) return mk("Frame",p,k) end
local function lb(p,k) return mk("TextLabel",p,k) end
local function bt(p,k) return mk("TextButton",p,k) end
local function tx(p,k) return mk("TextBox",p,k) end
local function sc(p,k) return mk("ScrollingFrame",p,k) end

local function crn(p, r) local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r or 8); c.Parent = p; return c end
local function str(p, col, t, tr)
  local s = Instance.new("UIStroke"); s.Color = col or TEXT_C; s.Thickness = t or 1; s.Transparency = tr or 0; s.Parent = p; return s
end
local function grd(p, c1, c2, rot)
  local g = Instance.new("UIGradient"); g.Color = ColorSequence.new(c1, c2 or c1); g.Rotation = rot or 90; g.Parent = p; return g
end
local function pad(p, a, h, v)
  local p1 = Instance.new("UIPadding")
  p1.PaddingTop = UDim.new(0, v or a); p1.PaddingBottom = UDim.new(0, v or a)
  p1.PaddingLeft = UDim.new(0, h or a); p1.PaddingRight = UDim.new(0, h or a)
  p1.Parent = p; return p1
end
local function lst(p, dir, gap)
  local l = Instance.new("UIListLayout")
  l.FillDirection = dir or Enum.FillDirection.Vertical
  l.Padding = UDim.new(0, gap or 6)
  l.SortOrder = Enum.SortOrder.LayoutOrder
  l.Parent = p; return l
end

local function money(n)
  local s = tostring(math.floor(tonumber(n) + 0.5))
  local out, c = "", 0
  for i = #s, 1, -1 do
    out = s:sub(i, i) .. out; c = c + 1
    if c % 3 == 0 and i > 1 then out = "," .. out end
  end
  return "$" .. out
end
local function findVehicle(id) for _, v in ipairs(SAMPLE) do if v.id == id then return v end end end

-- Glass card
local function glassCard(parent, height, order)
  local card = fr({Parent=parent, Size=UDim2.new(1, 0, 0, height or 60), BackgroundColor3=Color3.fromHex("#ffffff"), BackgroundTransparency=0.945, BorderSizePixel=0, LayoutOrder=order or 1})
  crn(card, 12); str(card, LINE_C, 1, 0.91)
  return card
end

-- Pill tag
local function pill(parent, text, fg, bg, bgT)
  fg = fg or MUTED_C
  local p = fr({Parent=parent, Size=UDim2.new(0, 0, 0, 14), BackgroundColor3=bg or Color3.fromHex("#ffffff"), BackgroundTransparency=bgT or 0.94, BorderSizePixel=0, AutomaticSize=Enum.AutomaticSize.X})
  crn(p, 4); str(p, fg, 1, 0.75)
  local lb1 = lb({Parent=p, Size=UDim2.new(0, 0, 1, 0), BackgroundTransparency=1, Text=text:upper(), Font=Enum.Font.GothamBold, TextSize=8, TextColor3=fg, AutomaticSize=Enum.AutomaticSize.X})
  pad(p, 0, 5, 0)
  return p
end

-- Car art
local function carArt(parent, w, h)
  w, h = w or 68, h or 52
  local art = fr({Parent=parent, Size=UDim2.fromOffset(w, h), BackgroundColor3=Color3.fromHex("#152b43"), ClipsDescendants=true, BorderSizePixel=0})
  crn(art, 10); str(art, Color3.fromHex("#29415b"), 1)
  grd(art, Color3.fromHex("#1a3450"), Color3.fromHex("#0b111c"), 145)
  local body = fr({Parent=art, Size=UDim2.new(0.86, 0, 0.34, 0), Position=UDim2.new(0.07, 0, 0.48, 0), BackgroundColor3=Color3.fromHex("#477da9"), BorderSizePixel=0})
  crn(body, 4); str(body, Color3.fromHex("#8bcaff"), 1)
  local cabin = fr({Parent=art, Size=UDim2.new(0.42, 0, 0.22, 0), Position=UDim2.new(0.29, 0, 0.24, 0), BackgroundColor3=Color3.fromHex("#10253c"), BorderSizePixel=0})
  crn(cabin, 3); str(cabin, Color3.fromHex("#8bcaff"), 1)
  for _, xp in ipairs({0.28, 0.74}) do
    local wh = fr({Parent=art, Size=UDim2.fromOffset(w*0.19, w*0.19), Position=UDim2.new(xp, -w*0.095, 0.72, 0), BackgroundColor3=Color3.fromHex("#080d15"), BorderSizePixel=0, ZIndex=2})
    crn(wh, 999); str(wh, Color3.fromHex("#91b6d4"), 2)
  end
  local light = fr({Parent=art, Size=UDim2.new(0.06, 0, 0.06, 0), Position=UDim2.new(0.92, 0, 0.55, 0), BackgroundColor3=Color3.fromHex("#e8f7ff"), BorderSizePixel=0, ZIndex=3})
  crn(light, 2)
  return art
end

-- Toggle
local function toggleRow(parent, key, title, desc, order)
  local row = fr({Parent=parent, Size=UDim2.new(1, 0, 0, desc and 38 or 28), BackgroundTransparency=1, BorderSizePixel=0, LayoutOrder=order or 1})
  lb({Parent=row, Size=UDim2.new(1, -46, 0, 16), BackgroundTransparency=1, Text=title, Font=Enum.Font.GothamMedium, TextSize=11, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left, TextYAlignment=Enum.TextYAlignment.Top})
  if desc then
    lb({Parent=row, Size=UDim2.new(1, -46, 0, 12), Position=UDim2.new(0, 0, 0, 17), BackgroundTransparency=1, Text=desc, Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
  end
  local track = bt({Parent=row, Size=UDim2.fromOffset(34, 18), Position=UDim2.new(1, -34, 0, 2), BackgroundColor3=config[key] and ACCENT or Color3.fromHex("#344152"), BorderSizePixel=0, AutoButtonColor=false, Text=""})
  crn(track, 999)
  if config[key] then tag(track, "bg") end
  local dot = fr({Parent=track, Size=UDim2.fromOffset(14, 14), Position=config[key] and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7), BackgroundColor3=TEXT_C, BorderSizePixel=0})
  crn(dot, 999)
  track.MouseButton1Click:Connect(function()
    config[key] = not config[key]
    if config[key] then
      track.BackgroundColor3 = ACCENT; tag(track, "bg")
      dot.Position = UDim2.new(1, -16, 0.5, -7)
    else
      track.BackgroundColor3 = Color3.fromHex("#344152")
      dot.Position = UDim2.new(0, 2, 0.5, -7)
    end
    if onConfigChange then onConfigChange(key) end
  end)
  return row
end

-- Slider
local function sliderRow(parent, key, title, min, max, step, suffix, order)
  suffix = suffix or ""
  local row = fr({Parent=parent, Size=UDim2.new(1, 0, 0, 32), BackgroundTransparency=1, BorderSizePixel=0, LayoutOrder=order or 1})
  lb({Parent=row, Size=UDim2.new(1, -50, 0, 14), BackgroundTransparency=1, Text=title, Font=Enum.Font.GothamMedium, TextSize=11, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
  local val = lb({Parent=row, Size=UDim2.fromOffset(50, 14), Position=UDim2.new(1, -50, 0, 0), BackgroundTransparency=1, Text=tostring(config[key]) .. suffix, Font=Enum.Font.GothamBold, TextSize=10, TextColor3=CYAN, TextXAlignment=Enum.TextXAlignment.Right})
  local track = bt({Parent=row, Size=UDim2.new(1, 0, 0, 4), Position=UDim2.new(0, 0, 0, 22), BackgroundColor3=Color3.fromHex("#26384e"), BorderSizePixel=0, AutoButtonColor=false, Text=""})
  crn(track, 999)
  local fill = fr({Parent=track, Size=UDim2.new((config[key]-min)/(max-min), 0, 1, 0), BackgroundColor3=ACCENT, BorderSizePixel=0})
  crn(fill, 999); tag(fill, "bg")
  local thumb = fr({Parent=track, Size=UDim2.fromOffset(10, 10), Position=UDim2.new((config[key]-min)/(max-min), -5, 0.5, -5), BackgroundColor3=TEXT_C, BorderSizePixel=0})
  crn(thumb, 999)
  local dragging = false
  local function setFromX(absX)
    local w = track.AbsoluteSize.X
    local pct = math.clamp((absX - track.AbsolutePosition.X) / math.max(1, w), 0, 1)
    local raw = min + pct * (max - min)
    local val2 = math.clamp(min + math.floor((raw - min) / step + 0.5) * step, min, max)
    config[key] = val2
    fill.Size = UDim2.new(pct, 0, 1, 0)
    thumb.Position = UDim2.new(pct, -5, 0.5, -5)
    val.Text = (key == "interval" and string.format("%.1f", val2) or tostring(val2)) .. suffix
    if onConfigChange then onConfigChange(key) end
  end
  track.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = true; setFromX(i.Position.X) end end)
  UIS.InputChanged:Connect(function(i) if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then setFromX(i.Position.X) end end)
  UIS.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end end)
  return row
end

-- Dropdown
local function dropdownRow(parent, key, title, options, order)
  local row = fr({Parent=parent, Size=UDim2.new(1, 0, 0, 28), BackgroundTransparency=1, BorderSizePixel=0, LayoutOrder=order or 1})
  lb({Parent=row, Size=UDim2.new(0.5, 0, 1, 0), BackgroundTransparency=1, Text=title, Font=Enum.Font.GothamMedium, TextSize=11, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
  local b = bt({Parent=row, Size=UDim2.new(0.5, 0, 0, 24), Position=UDim2.new(0.5, 0, 0.5, -12), BackgroundColor3=Color3.fromHex("#0a111c"), BorderSizePixel=0, AutoButtonColor=false, Text=tostring(config[key] or "—"), Font=Enum.Font.GothamMedium, TextSize=10, TextColor3=TEXT_C})
  crn(b, 6); str(b, Color3.fromHex("#26384e"), 1)
  local idx = 1
  for i, o in ipairs(options) do if tostring(config[key]) == tostring(o) then idx = i break end end
  b.MouseButton1Click:Connect(function()
    idx = idx % #options + 1
    config[key] = options[idx]
    b.Text = tostring(options[idx])
    if onConfigChange then onConfigChange(key) end
  end)
  return row
end

-- Section header
local function sectionHead(parent, title, small, order)
  local row = fr({Parent=parent, Size=UDim2.new(1, 0, 0, 18), BackgroundTransparency=1, BorderSizePixel=0, LayoutOrder=order or 1})
  lb({Parent=row, Size=UDim2.new(1, -80, 1, 0), BackgroundTransparency=1, Text=title:upper(), Font=Enum.Font.GothamBold, TextSize=11, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
  if small then
    lb({Parent=row, Size=UDim2.fromOffset(80, 18), Position=UDim2.new(1, -80, 0, 0), BackgroundTransparency=1, Text=small:upper(), Font=Enum.Font.GothamBold, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Right})
  end
  return row
end

-- ============================================================
-- SHARED STATE
-- ============================================================
local MODAL_REF = {}
local toastStack
local onConfigChange
local pageFrames = {}
local navButtons = {}

local function toast(title, detail)
  if not config.notifications or not toastStack then return end
  local t = fr({Parent=toastStack, Size=UDim2.new(1, 0, 0, 38), BackgroundColor3=Color3.fromHex("#101d2c"), BorderSizePixel=0})
  crn(t, 10); str(t, ACCENT, 1, 0.55); pad(t, 0, 10, 6)
  lb({Parent=t, Size=UDim2.new(1, 0, 0, 14), BackgroundTransparency=1, Text=title, Font=Enum.Font.GothamBold, TextSize=10, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=t, Size=UDim2.new(1, 0, 0, 12), Position=UDim2.new(0, 0, 0, 16), BackgroundTransparency=1, Text=detail, Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
  task.delay(3, function() if t and t.Parent then t:Destroy() end end)
end

local function openModal(title, bodyBuilder)
  if not MODAL_REF.backdrop then return end
  MODAL_REF.title.Text = title
  for _, c in ipairs(MODAL_REF.body:GetChildren()) do
    if c:IsA("GuiObject") then c:Destroy() end
  end
  bodyBuilder(MODAL_REF.body)
  MODAL_REF.backdrop.Visible = true
end
local function closeModal()
  if MODAL_REF.backdrop then MODAL_REF.backdrop.Visible = false end
end

local function miniRow(parent, label, value, valueColor, order)
  local r = fr({Parent=parent, Size=UDim2.new(1, 0, 0, 20), BackgroundTransparency=1, BorderSizePixel=0, LayoutOrder=order or 1})
  lb({Parent=r, Size=UDim2.new(0.6, 0, 1, 0), BackgroundTransparency=1, Text=label, Font=Enum.Font.Gotham, TextSize=10, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=r, Size=UDim2.new(0.4, 0, 1, 0), Position=UDim2.new(0.6, 0, 0, 0), BackgroundTransparency=1, Text=tostring(value), Font=Enum.Font.GothamBold, TextSize=10, TextColor3=valueColor or TEXT_C, TextXAlignment=Enum.TextXAlignment.Right})
  return r
end

local function divider(parent, order)
  local d = fr({Parent=parent, Size=UDim2.new(1, 0, 0, 1), BackgroundColor3=LINE_C, BackgroundTransparency=0.85, BorderSizePixel=0, LayoutOrder=order or 1})
  return d
end

-- ============================================================
-- PREVIEW TEXT (ESP + dashboard)
-- ============================================================
local function previewHTML(builder)
  local v = SAMPLE[1]
  local f = config.fields
  local y = 1
  if f.name then
    local head = v.name
    if f.tier then head = head .. " · TIER " .. v.tier end
    lb({Parent=builder, Size=UDim2.new(1, 0, 0, 14), BackgroundTransparency=1, Text=head, Font=Enum.Font.GothamBold, TextSize=11, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=y}); y = y + 1
  end
  local line = {}
  if f.price then table.insert(line, money(v.price)) end
  if f.weight then table.insert(line, "W:" .. string.format("%.3f", v.weight)) end
  if #line > 0 then
    lb({Parent=builder, Size=UDim2.new(1, 0, 0, 12), BackgroundTransparency=1, Text=table.concat(line, " · "), Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=y}); y = y + 1
  end
  line = {}
  if f.distance then table.insert(line, v.distance .. "m") end
  table.insert(line, v.status)
  lb({Parent=builder, Size=UDim2.new(1, 0, 0, 12), BackgroundTransparency=1, Text=table.concat(line, " · "), Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=y}); y = y + 1
  line = {}
  if f.sell then table.insert(line, "EST. SELL: " .. money(v.sell)) end
  if f.profit then table.insert(line, "PROFIT: +" .. money(v.sell - v.price)) end
  if f.reason then table.insert(line, v.buyability) end
  if #line > 0 then
    lb({Parent=builder, Size=UDim2.new(1, 0, 0, 12), BackgroundTransparency=1, Text=table.concat(line, " · "), Font=Enum.Font.Gotham, TextSize=9, TextColor3=CYAN, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=y}); y = y + 1
  end
end

local function previewCard(parent, order)
  local card = fr({Parent=parent, Size=UDim2.new(1, 0, 0, 60), BackgroundColor3=Color3.fromHex("#0d2b4d"), BackgroundTransparency=0.15, BorderSizePixel=0, LayoutOrder=order or 1})
  crn(card, 10); str(card, ACCENT, 1, 0.6); pad(card, 0, 10, 8)
  lst(card, Enum.FillDirection.Vertical, 2)
  previewHTML(card)
  return card
end

-- ============================================================
-- WINDOW
-- ============================================================
local Window = WindUI:CreateWindow({
  Title = "ZENX", Author = "", Icon = "solar:car-bold-duotone",
  Theme = "Dark", Size = UDim2.fromOffset(480, 780),
  Topbar = { Height = 28, ButtonsType = "Mac" },
  HideSearchBar = true, Folder = "zenx",
})
local Tab = Window:Tab({Title = "ZENX", Icon = "car"})
local Section = Tab:Section({Title = "", Opened = true})

-- ============================================================
-- PHONE
-- ============================================================
local phone = fr({Size=UDim2.new(1, 0, 1, 0), BackgroundColor3=Color3.fromHex("#05080e"), BorderSizePixel=0, ClipsDescendants=true})
crn(phone, 20); str(phone, Color3.fromHex("#26364b"), 1)

local screen = fr({Parent=phone, Size=UDim2.new(1, -8, 1, -8), Position=UDim2.new(0, 4, 0, 4), BackgroundColor3=BG_DARK, BorderSizePixel=0, ClipsDescendants=true})
crn(screen, 16); grd(screen, Color3.fromHex("#080d16"), Color3.fromHex("#060910"), 90)

-- Status bar
local status = fr({Parent=screen, Size=UDim2.new(1, 0, 0, 22), BackgroundTransparency=1})
pad(status, 0, 14, 5)
local clock = lb({Parent=status, Size=UDim2.new(0.5, 0, 1, 0), BackgroundTransparency=1, Text=os.date("%H:%M"), Font=Enum.Font.GothamBold, TextSize=10, TextColor3=Color3.fromHex("#dbe8f8"), TextXAlignment=Enum.TextXAlignment.Left})
lb({Parent=status, Size=UDim2.new(0.5, 0, 1, 0), Position=UDim2.new(0.5, 0, 0, 0), BackgroundTransparency=1, Text="LTE   ▰", Font=Enum.Font.GothamBold, TextSize=10, TextColor3=Color3.fromHex("#dbe8f8"), TextXAlignment=Enum.TextXAlignment.Right})
task.spawn(function() while screen.Parent do pcall(function() clock.Text = os.date("%H:%M") end) task.wait(30) end end)

-- Topbar
local topbar = fr({Parent=screen, Size=UDim2.new(1, 0, 0, 52), Position=UDim2.new(0, 0, 0, 22), BackgroundTransparency=1})
pad(topbar, 0, 14, 10)
local brandMark = fr({Parent=topbar, Size=UDim2.fromOffset(34, 34), BackgroundColor3=ACCENT, BorderSizePixel=0})
crn(brandMark, 11); tag(brandMark, "bg")
lb({Parent=brandMark, Size=UDim2.new(1, 0, 1, 0), BackgroundTransparency=1, Text="Z", Font=Enum.Font.GothamBlack, TextSize=16, TextColor3=TEXT_C})
lb({Parent=topbar, Size=UDim2.new(0, 120, 0, 16), Position=UDim2.new(0, 44, 0, 2), BackgroundTransparency=1, Text="ZENX", Font=Enum.Font.GothamBold, TextSize=13, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
lb({Parent=topbar, Size=UDim2.new(0, 140, 0, 10), Position=UDim2.new(0, 44, 0, 18), BackgroundTransparency=1, Text="VEHICLE INTELLIGENCE", Font=Enum.Font.Gotham, TextSize=8, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})

local notifBtn = bt({Parent=topbar, Size=UDim2.fromOffset(32, 32), Position=UDim2.new(1, -70, 0.5, -16), BackgroundColor3=Color3.fromHex("#ffffff"), BackgroundTransparency=0.94, BorderSizePixel=0, Text="◉", Font=Enum.Font.GothamBold, TextSize=14, TextColor3=CYAN, AutoButtonColor=false})
crn(notifBtn, 10); str(notifBtn, LINE_C, 1, 0.91)
local notifDot = fr({Parent=notifBtn, Size=UDim2.fromOffset(6, 6), Position=UDim2.new(1, -8, 0, 4), BackgroundColor3=CYAN, BorderSizePixel=0})
crn(notifDot, 999)

local gearBtn = bt({Parent=topbar, Size=UDim2.fromOffset(32, 32), Position=UDim2.new(1, -34, 0.5, -16), BackgroundColor3=Color3.fromHex("#ffffff"), BackgroundTransparency=0.94, BorderSizePixel=0, Text="⚙", Font=Enum.Font.GothamBold, TextSize=14, TextColor3=Color3.fromHex("#d9e8fa"), AutoButtonColor=false})
crn(gearBtn, 10); str(gearBtn, LINE_C, 1, 0.91)

-- Content
local content = fr({Parent=screen, Size=UDim2.new(1, -20, 1, -172), Position=UDim2.new(0, 10, 0, 84), BackgroundTransparency=1})

-- Bottom nav
local nav = fr({Parent=screen, Size=UDim2.new(1, -20, 0, 56), Position=UDim2.new(0, 10, 1, -66), BackgroundColor3=Color3.fromHex("#0b111b"), BackgroundTransparency=0.15, BorderSizePixel=0})
crn(nav, 16); str(nav, Color3.fromHex("#25364a"), 1)
local grid = Instance.new("UIGridLayout"); grid.CellSize = UDim2.new(0.25, -4, 1, -8); grid.CellPadding = UDim2.new(0, 4, 0, 0); grid.SortOrder = Enum.SortOrder.LayoutOrder; grid.Parent = nav
local np = Instance.new("UIPadding"); np.PaddingTop = UDim.new(0, 4); np.PaddingBottom = UDim.new(0, 4); np.PaddingLeft = UDim.new(0, 4); np.PaddingRight = UDim.new(0, 4); np.Parent = nav

local NAV_ITEMS = {
  {key="dashboard", label="Home", icon="⌂"},
  {key="vehicles", label="Vehicles", icon="◎"},
  {key="deals", label="Deals", icon="◆"},
  {key="garage", label="Garage", icon="⌗"},
}
for i, item in ipairs(NAV_ITEMS) do
  local b = bt({Parent=nav, Size=UDim2.new(1, 0, 1, 0), BackgroundColor3=ACCENT, BackgroundTransparency=1, BorderSizePixel=0, AutoButtonColor=false, Text="", LayoutOrder=i})
  crn(b, 12)
  lb({Parent=b, Size=UDim2.new(1, 0, 0, 18), Position=UDim2.new(0, 0, 0.5, -16), BackgroundTransparency=1, Text=item.icon, Font=Enum.Font.GothamBold, TextSize=16, TextColor3=MUTED_C})
  lb({Parent=b, Size=UDim2.new(1, 0, 0, 12), Position=UDim2.new(0, 0, 0.5, 2), BackgroundTransparency=1, Text=item.label, Font=Enum.Font.GothamBold, TextSize=8, TextColor3=MUTED_C})
  navButtons[item.key] = b
end

-- Modals
local backdrop = fr({Parent=screen, Size=UDim2.new(1, 0, 1, 0), BackgroundColor3=Color3.fromHex("#000000"), BackgroundTransparency=0.35, Visible=false, ZIndex=10, BorderSizePixel=0})
local modal = fr({Parent=backdrop, Size=UDim2.new(1, -16, 0, 0), Position=UDim2.new(0, 8, 1, -8), AnchorPoint=Vector2.new(0, 1), BackgroundColor3=Color3.fromHex("#0b121e"), BorderSizePixel=0, AutomaticSize=Enum.AutomaticSize.Y, ClipsDescendants=true, ZIndex=11})
crn(modal, 18); str(modal, Color3.fromHex("#29415b"), 1); pad(modal, 10, 12, 12)
local modalTitle = lb({Parent=modal, Size=UDim2.new(1, -30, 0, 20), BackgroundTransparency=1, Text="", Font=Enum.Font.GothamBold, TextSize=13, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left, ZIndex=12})
local modalClose = bt({Parent=modal, Size=UDim2.fromOffset(24, 24), Position=UDim2.new(1, -24, 0, 0), BackgroundColor3=Color3.fromHex("#ffffff"), BackgroundTransparency=0.94, BorderSizePixel=0, Text="✕", Font=Enum.Font.GothamBold, TextSize=10, TextColor3=TEXT_C, AutoButtonColor=false, ZIndex=12})
crn(modalClose, 6)
local modalBody = fr({Parent=modal, Size=UDim2.new(1, 0, 0, 0), Position=UDim2.new(0, 0, 0, 28), BackgroundTransparency=1, AutomaticSize=Enum.AutomaticSize.Y, ZIndex=12})
lst(modalBody, Enum.FillDirection.Vertical, 4)
modalClose.MouseButton1Click:Connect(closeModal)
MODAL_REF = {backdrop=backdrop, title=modalTitle, body=modalBody, close=modalClose}

-- Toasts
toastStack = fr({Parent=screen, Size=UDim2.new(1, -20, 0, 130), Position=UDim2.new(0, 10, 0, 58), BackgroundTransparency=1, ZIndex=15, ClipsDescendants=true})
lst(toastStack, Enum.FillDirection.Vertical, 6)

-- Attach phone to WindUI section
local added = false
if Section.AddElement then
  local ok = pcall(function() Section:AddElement(phone) end)
  if ok then added = true end
end
if not added then
  -- fallback
  phone.Parent = Section
  phone.Size = UDim2.new(1, 0, 1, 0)
end

-- ============================================================
-- PAGE BUILDERS
-- ============================================================
local function newPage(key)
  local p = sc({Parent=content, Size=UDim2.new(1, 0, 1, 0), BackgroundTransparency=1, BorderSizePixel=0, ScrollBarThickness=3, ScrollBarImageColor3=ACCENT, CanvasSize=UDim2.new(0, 0, 0, 0), AutomaticCanvasSize=Enum.AutomaticSize.Y, Visible=(key == "dashboard")})
  lst(p, Enum.FillDirection.Vertical, 10)
  pad(p, 0, 2, 4)
  pageFrames[key] = p
  return p
end

-- ============================================================
-- DASHBOARD
-- ============================================================
local dash = newPage("dashboard")
do
  -- Hero
  local hero = fr({Parent=dash, Size=UDim2.new(1, 0, 0, 108), BackgroundColor3=Color3.fromHex("#0d2745"), BorderSizePixel=0, ClipsDescendants=true, LayoutOrder=1})
  crn(hero, 14); str(hero, Color3.fromHex("#1c4771"), 1)
  grd(hero, Color3.fromHex("#0d2745"), Color3.fromHex("#0a101a"), 135)
  local ring = fr({Parent=hero, Size=UDim2.fromOffset(150, 150), Position=UDim2.new(1, -60, 0, -60), BackgroundTransparency=1, BorderSizePixel=0})
  crn(ring, 999); str(ring, Color3.fromHex("#3a9fff"), 1, 0.85)
  pad(hero, 0, 14, 12)
  lb({Parent=hero, Size=UDim2.new(1, 0, 0, 12), BackgroundTransparency=1, Text="[UPD] JUNK MECHANICS · READ-ONLY PROTOTYPE", Font=Enum.Font.GothamBold, TextSize=8, TextColor3=Color3.fromHex("#8bbce9"), TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=hero, Size=UDim2.new(1, 0, 0, 24), Position=UDim2.new(0, 0, 0, 14), BackgroundTransparency=1, Text="See the whole", Font=Enum.Font.GothamBlack, TextSize=20, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=hero, Size=UDim2.new(1, 0, 0, 24), Position=UDim2.new(0, 0, 0, 34), BackgroundTransparency=1, Text="vehicle picture.", Font=Enum.Font.GothamBlack, TextSize=20, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=hero, Size=UDim2.new(1, 0, 0, 14), Position=UDim2.new(0, 0, 0, 58), BackgroundTransparency=1, Text="Vehicle tracking, deal intelligence and garage analytics.", Font=Enum.Font.Gotham, TextSize=9, TextColor3=Color3.fromHex("#a9bfd7"), TextXAlignment=Enum.TextXAlignment.Left})
  local sess = fr({Parent=hero, Size=UDim2.fromOffset(0, 16), Position=UDim2.new(0, 0, 0, 84), BackgroundColor3=Color3.fromHex("#0c2a37"), BorderSizePixel=0, AutomaticSize=Enum.AutomaticSize.X})
  crn(sess, 999); str(sess, Color3.fromHex("#1c5363"), 1); pad(sess, 0, 8, 0)
  local dot = fr({Parent=sess, Size=UDim2.fromOffset(5, 5), Position=UDim2.new(0, 6, 0.5, -2), BackgroundColor3=GREEN, BorderSizePixel=0})
  crn(dot, 999)
  lb({Parent=sess, Size=UDim2.new(0, 200, 1, 0), Position=UDim2.new(0, 14, 0, 0), BackgroundTransparency=1, Text="LOCAL DEMO SESSION  ·  SAMPLE DATA", Font=Enum.Font.GothamBold, TextSize=8, TextColor3=Color3.fromHex("#7de9d2"), TextXAlignment=Enum.TextXAlignment.Left})

  -- 4-stat grid
  local stats = fr({Parent=dash, Size=UDim2.new(1, 0, 0, 168), BackgroundTransparency=1, LayoutOrder=2})
  local g = Instance.new("UIGridLayout"); g.CellSize = UDim2.new(0.5, -5, 0.5, -5); g.CellPadding = UDim2.new(0, 10, 0, 10); g.SortOrder = Enum.SortOrder.LayoutOrder; g.Parent = stats
  local function statCard(labelText, valueText, subText, order)
    local c = fr({Parent=stats, Size=UDim2.new(1, 0, 1, 0), BackgroundColor3=Color3.fromHex("#ffffff"), BackgroundTransparency=0.945, BorderSizePixel=0, LayoutOrder=order})
    crn(c, 12); str(c, LINE_C, 1, 0.91); pad(c, 0, 10, 8)
    lb({Parent=c, Size=UDim2.new(1, 0, 0, 12), BackgroundTransparency=1, Text=labelText, Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
    lb({Parent=c, Size=UDim2.new(1, 0, 0, 24), Position=UDim2.new(0, 0, 0, 18), BackgroundTransparency=1, Text=valueText, Font=Enum.Font.GothamBlack, TextSize=18, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
    lb({Parent=c, Size=UDim2.new(1, 0, 0, 12), Position=UDim2.new(0, 0, 0, 46), BackgroundTransparency=1, Text=subText, Font=Enum.Font.Gotham, TextSize=8, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
  end
  statCard("Player balance", "$245K", "Sample profile value", 1)
  statCard("Estimated net worth", "$1.42M", "Illustrative estimate", 2)
  statCard("Tracked vehicles", "06", "Demo tracker entries", 3)
  statCard("Available deals", "03", "Sample candidates", 4)

  -- Vehicle tracker
  dash:FindFirstChildOfClass("UIListLayout").Parent = dash
  sectionHead(dash, "Vehicle tracker", "top 3", 3)
  for i = 1, 3 do
    local v = SAMPLE[i]
    local card = glassCard(dash, 62, 3 + i)
    pad(card, 0, 10, 8)
    local art = carArt(card, 54, 46)
    art.Position = UDim2.new(0, 0, 0.5, -23)
    lb({Parent=card, Size=UDim2.new(1, -110, 0, 14), Position=UDim2.new(0, 62, 0, 4), BackgroundTransparency=1, Text=v.name .. " · T" .. v.tier, Font=Enum.Font.GothamBold, TextSize=11, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left, TextTruncate=Enum.TextTruncate.AtEnd})
    lb({Parent=card, Size=UDim2.new(1, -110, 0, 12), Position=UDim2.new(0, 62, 0, 20), BackgroundTransparency=1, Text=money(v.price) .. " · W:" .. string.format("%.3f", v.weight) .. " · " .. v.distance .. "m", Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
    local statusColor = (v.status == "AVAILABLE" or v.status == "PARKED") and GREEN or (v.status == "OCCUPIED" and AMBER or MUTED_C)
    local pillRow = fr({Parent=card, Size=UDim2.new(1, -110, 0, 14), Position=UDim2.new(0, 62, 0, 36), BackgroundTransparency=1})
    lst(pillRow, Enum.FillDirection.Horizontal, 4)
    local s1 = pill(pillRow, v.status, statusColor, statusColor, 0.92)
    local s2 = pill(pillRow, v.junkyard and "JUNKYARD" or "TRACKED", MUTED_C, LINE_C, 0.96)
    local detailBtn = bt({Parent=card, Size=UDim2.fromOffset(58, 22), Position=UDim2.new(1, -58, 0.5, -11), BackgroundColor3=ACCENT, BorderSizePixel=0, AutoButtonColor=false, Text="Details ↗", Font=Enum.Font.GothamBold, TextSize=9, TextColor3=TEXT_C})
    crn(detailBtn, 7); tag(detailBtn, "bg")
    detailBtn.MouseButton1Click:Connect(function()
      openModal(v.name, function(body)
        lb({Parent=body, Size=UDim2.new(1, 0, 0, 14), BackgroundTransparency=1, Text="Tier " .. v.tier .. " · " .. v.status .. " · " .. v.distance .. "m away", Font=Enum.Font.GothamBold, TextSize=10, TextColor3=CYAN, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=1})
        miniRow(body, "Estimated price", money(v.price), TEXT_C, 2)
        miniRow(body, "Estimated selling value", money(v.sell), TEXT_C, 3)
        miniRow(body, "Weight", string.format("%.3f", v.weight), TEXT_C, 4)
        miniRow(body, "Buyability", v.buyability, TEXT_C, 5)
        miniRow(body, "Garage location", v.garage, TEXT_C, 6)
        divider(body, 7)
        lb({Parent=body, Size=UDim2.new(1, 0, 0, 24), BackgroundTransparency=1, Text="Values above are fictional prototype data.", Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextWrapped=true, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=8})
      end)
    end)
  end

  -- Capabilities
  sectionHead(dash, "System capabilities", "source status", 8)
  local capsCard = glassCard(dash, 6 * 22 + 12, 9)
  pad(capsCard, 0, 10, 6); lst(capsCard, Enum.FillDirection.Vertical, 0)
  for i, c in ipairs(CAPABILITIES) do
    local row = fr({Parent=capsCard, Size=UDim2.new(1, 0, 0, 20), BackgroundTransparency=1, LayoutOrder=i})
    lb({Parent=row, Size=UDim2.new(1, -70, 1, 0), BackgroundTransparency=1, Text=c[1], Font=Enum.Font.Gotham, TextSize=10, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
    local col = c[2] == "available" and GREEN or c[2] == "partial" and AMBER or RED_C
    lb({Parent=row, Size=UDim2.fromOffset(70, 20), Position=UDim2.new(1, -70, 0, 0), BackgroundTransparency=1, Text=c[2]:upper(), Font=Enum.Font.GothamBold, TextSize=8, TextColor3=col, TextXAlignment=Enum.TextXAlignment.Right})
    if i < #CAPABILITIES then divider(capsCard, 100 + i) end
  end

  -- ESP card
  sectionHead(dash, "ESP control center", "local preferences", 11)
  local espCard = glassCard(dash, 100, 12)
  pad(espCard, 0, 10, 8); lst(espCard, Enum.FillDirection.Vertical, 4)
  local espTop = fr({Parent=espCard, Size=UDim2.new(1, 0, 0, 20), BackgroundTransparency=1, LayoutOrder=1})
  lb({Parent=espTop, Size=UDim2.new(1, -50, 0, 14), BackgroundTransparency=1, Text="Vehicle ESP", Font=Enum.Font.GothamBold, TextSize=11, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=espTop, Size=UDim2.new(1, -50, 0, 10), Position=UDim2.new(0, 0, 0, 12), BackgroundTransparency=1, Text="Preview label configuration", Font=Enum.Font.Gotham, TextSize=8, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
  local espToggleTrack = bt({Parent=espTop, Size=UDim2.fromOffset(34, 18), Position=UDim2.new(1, -34, 0, 2), BackgroundColor3=config.espEnabled and ACCENT or Color3.fromHex("#344152"), BorderSizePixel=0, AutoButtonColor=false, Text=""})
  crn(espToggleTrack, 999)
  local espDot = fr({Parent=espToggleTrack, Size=UDim2.fromOffset(14, 14), Position=config.espEnabled and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7), BackgroundColor3=TEXT_C, BorderSizePixel=0})
  crn(espDot, 999)
  espToggleTrack.MouseButton1Click:Connect(function()
    config.espEnabled = not config.espEnabled
    espToggleTrack.BackgroundColor3 = config.espEnabled and ACCENT or Color3.fromHex("#344152")
    espDot.Position = config.espEnabled and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7)
  end)
  local configureBtn = bt({Parent=espCard, Size=UDim2.new(0, 100, 0, 18), BackgroundColor3=Color3.fromHex("#ffffff"), BackgroundTransparency=0.94, BorderSizePixel=0, AutoButtonColor=false, Text="Configure ESP", Font=Enum.Font.GothamBold, TextSize=9, TextColor3=TEXT_C, LayoutOrder=2})
  crn(configureBtn, 6); str(configureBtn, LINE_C, 1, 0.91)
  configureBtn.MouseButton1Click:Connect(function()
    pageFrames.dashboard.Visible = false; pageFrames.esp.Visible = true
    for _, b in pairs(navButtons) do b.BackgroundTransparency = 1 end
  end)
  previewCard(espCard, 3)

  -- Analytics chart
  sectionHead(dash, "Analytics snapshot", "demo", 13)
  local chartCard = glassCard(dash, 100, 14)
  pad(chartCard, 0, 10, 8)
  lb({Parent=chartCard, Size=UDim2.new(1, 0, 0, 14), BackgroundTransparency=1, Text="Estimated garage value", Font=Enum.Font.GothamBold, TextSize=10, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
  local chart = fr({Parent=chartCard, Size=UDim2.new(1, 0, 0, 70), Position=UDim2.new(0, 0, 0, 18), BackgroundTransparency=1})
  local hl = Instance.new("UIListLayout"); hl.FillDirection = Enum.FillDirection.Horizontal; hl.Padding = UDim.new(0, 5); hl.SortOrder = Enum.SortOrder.LayoutOrder; hl.VerticalAlignment = Enum.VerticalAlignment.Bottom; hl.Parent = chart
  for i, h in ipairs({38, 48, 42, 66, 60, 82, 76}) do
    local bar = fr({Parent=chart, Size=UDim2.new(1/7, -4, h/100, 0), BackgroundColor3=ACCENT, BorderSizePixel=0, LayoutOrder=i})
    crn(bar, 4); grd(bar, CYAN, ACCENT, 90)
  end
end

-- ============================================================
-- VEHICLES
-- ============================================================
local vehiclesPage = newPage("vehicles")
local vState = {search="", status="all", sort="distance", target=nil}
local vResults
do
  sectionHead(vehiclesPage, "Vehicle navigation", "local preview only", 1)
  local hero2 = fr({Parent=vehiclesPage, Size=UDim2.new(1, 0, 0, 78), BackgroundColor3=Color3.fromHex("#0d2745"), BorderSizePixel=0, ClipsDescendants=true, LayoutOrder=2})
  crn(hero2, 14); str(hero2, Color3.fromHex("#1c4771"), 1); grd(hero2, Color3.fromHex("#0d2745"), Color3.fromHex("#0a101a"), 135); pad(hero2, 0, 12, 10)
  lb({Parent=hero2, Size=UDim2.new(1, 0, 0, 10), BackgroundTransparency=1, Text="TARGET INTELLIGENCE", Font=Enum.Font.GothamBold, TextSize=8, TextColor3=Color3.fromHex("#8bbce9"), TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=hero2, Size=UDim2.new(1, 0, 0, 22), Position=UDim2.new(0, 0, 0, 12), BackgroundTransparency=1, Text="Find a vehicle.", Font=Enum.Font.GothamBlack, TextSize=18, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=hero2, Size=UDim2.new(1, 0, 0, 24), Position=UDim2.new(0, 0, 0, 34), BackgroundTransparency=1, Text="Select a tracked target to inspect its location and status. No movement is performed.", Font=Enum.Font.Gotham, TextSize=9, TextColor3=Color3.fromHex("#a9bfd7"), TextXAlignment=Enum.TextXAlignment.Left, TextWrapped=true})

  local searchBox = tx({Parent=vehiclesPage, Size=UDim2.new(1, 0, 0, 30), BackgroundColor3=Color3.fromHex("#0a111c"), BorderSizePixel=0, Text="", PlaceholderText="Search vehicle name or tier...", PlaceholderColor3=Color3.fromHex("#64758a"), TextColor3=TEXT_C, Font=Enum.Font.Gotham, TextSize=10, ClearTextOnFocus=false, LayoutOrder=3})
  crn(searchBox, 8); str(searchBox, Color3.fromHex("#26384e"), 1); pad(searchBox, 0, 8, 0)
  searchBox:GetPropertyChangedSignal("Text"):Connect(function() vState.search = searchBox.Text; if renderVehicles then renderVehicles() end end)

  local filters = fr({Parent=vehiclesPage, Size=UDim2.new(1, 0, 0, 28), BackgroundTransparency=1, LayoutOrder=4})
  local fg = Instance.new("UIGridLayout"); fg.CellSize = UDim2.new(0.5, -3, 1, 0); fg.CellPadding = UDim2.new(0, 6, 0, 0); fg.SortOrder = Enum.SortOrder.LayoutOrder; fg.Parent = filters
  local statusBtn = bt({Parent=filters, Size=UDim2.new(1, 0, 1, 0), BackgroundColor3=Color3.fromHex("#0a111c"), BorderSizePixel=0, AutoButtonColor=false, Text="All statuses ▾", Font=Enum.Font.Gotham, TextSize=9, TextColor3=TEXT_C, LayoutOrder=1})
  crn(statusBtn, 7); str(statusBtn, Color3.fromHex("#26384e"), 1)
  local statusOptions = {"all","AVAILABLE","OCCUPIED","MOVING","PARKED","UNKNOWN","SETTLING"}
  local statusIndex = 1
  statusBtn.MouseButton1Click:Connect(function()
    statusIndex = statusIndex % #statusOptions + 1
    vState.status = statusOptions[statusIndex]
    statusBtn.Text = (vState.status == "all" and "All statuses" or vState.status) .. " ▾"
    if renderVehicles then renderVehicles() end
  end)
  local sortBtn = bt({Parent=filters, Size=UDim2.new(1, 0, 1, 0), BackgroundColor3=Color3.fromHex("#0a111c"), BorderSizePixel=0, AutoButtonColor=false, Text="Closest first ▾", Font=Enum.Font.Gotham, TextSize=9, TextColor3=TEXT_C, LayoutOrder=2})
  crn(sortBtn, 7); str(sortBtn, Color3.fromHex("#26384e"), 1)
  local sortOptions = {{"distance","Closest first"},{"name","Name A-Z"},{"tier","Highest tier"}}
  local sortIndex = 1
  sortBtn.MouseButton1Click:Connect(function()
    sortIndex = sortIndex % #sortOptions + 1
    vState.sort = sortOptions[sortIndex][1]
    sortBtn.Text = sortOptions[sortIndex][2] .. " ▾"
    if renderVehicles then renderVehicles() end
  end)

  vResults = fr({Parent=vehiclesPage, Size=UDim2.new(1, 0, 0, 0), BackgroundTransparency=1, AutomaticSize=Enum.AutomaticSize.Y, LayoutOrder=5})
  lst(vResults, Enum.FillDirection.Vertical, 6)

  sectionHead(vehiclesPage, "Target preview", "not a teleport", 6)
  local targetPreview = glassCard(vehiclesPage, 60, 7)
  pad(targetPreview, 0, 10, 8); lst(targetPreview, Enum.FillDirection.Vertical, 3)
  local emptyLbl = lb({Parent=targetPreview, Size=UDim2.new(1, 0, 0, 40), BackgroundTransparency=1, Text="Select a vehicle above to inspect its target information.", Font=Enum.Font.Gotham, TextSize=10, TextColor3=MUTED_C, TextWrapped=true, LayoutOrder=1})
  vState.previewFrame = targetPreview
  vState.previewEmpty = emptyLbl
end

function renderVehicles()
  if not vResults then return end
  for _, c in ipairs(vResults:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
  local q = vState.search:lower()
  local list = {}
  for _, v in ipairs(SAMPLE) do
    local nameMatch = v.name:lower():find(q, 1, true) ~= nil
    local tierMatch = tostring(v.tier):find(q, 1, true) ~= nil
    if (q == "" or nameMatch or tierMatch) and (vState.status == "all" or v.status == vState.status) then
      table.insert(list, v)
    end
  end
  if vState.sort == "distance" then table.sort(list, function(a,b) return a.distance < b.distance end)
  elseif vState.sort == "tier" then table.sort(list, function(a,b) return a.tier > b.tier end)
  else table.sort(list, function(a,b) return a.name < b.name end) end

  if #list == 0 then
    lb({Parent=vResults, Size=UDim2.new(1, 0, 0, 40), BackgroundTransparency=1, Text="No matching vehicles.", Font=Enum.Font.Gotham, TextSize=10, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Center})
    return
  end

  for i, v in ipairs(list) do
    local card = glassCard(vResults, 66, i)
    pad(card, 0, 10, 8)
    local art = carArt(card, 54, 46); art.Position = UDim2.new(0, 0, 0.5, -23)
    lb({Parent=card, Size=UDim2.new(1, -110, 0, 14), Position=UDim2.new(0, 62, 0, 4), BackgroundTransparency=1, Text=v.name .. " · T" .. v.tier, Font=Enum.Font.GothamBold, TextSize=11, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left, TextTruncate=Enum.TextTruncate.AtEnd})
    lb({Parent=card, Size=UDim2.new(1, -110, 0, 12), Position=UDim2.new(0, 62, 0, 20), BackgroundTransparency=1, Text=money(v.price) .. " · " .. v.distance .. "m · " .. v.status, Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
    local inspectBtn = bt({Parent=card, Size=UDim2.fromOffset(70, 20), Position=UDim2.new(1, -70, 0, 34), BackgroundColor3=ACCENT, BorderSizePixel=0, AutoButtonColor=false, Text="Inspect target", Font=Enum.Font.GothamBold, TextSize=9, TextColor3=TEXT_C})
    crn(inspectBtn, 6); tag(inspectBtn, "bg")
    inspectBtn.MouseButton1Click:Connect(function()
      vState.target = v
      local pv = vState.previewFrame
      if vState.previewEmpty then vState.previewEmpty:Destroy() end
      for _, c in ipairs(pv:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
      lb({Parent=pv, Size=UDim2.new(1, 0, 0, 16), BackgroundTransparency=1, Text=v.name .. " · TARGET SELECTED", Font=Enum.Font.GothamBold, TextSize=11, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=1})
      lb({Parent=pv, Size=UDim2.new(1, 0, 0, 12), BackgroundTransparency=1, Text=v.distance .. "m · " .. v.status, Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=2})
      lb({Parent=pv, Size=UDim2.new(1, 0, 0, 12), BackgroundTransparency=1, Text="Destination estimate: " .. v.distance .. "m away · Not requested", Font=Enum.Font.Gotham, TextSize=9, TextColor3=CYAN, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=3})
      lb({Parent=pv, Size=UDim2.new(1, 0, 0, 20), BackgroundTransparency=1, Text="Preview only. No character movement or teleport request is sent.", Font=Enum.Font.Gotham, TextSize=8, TextColor3=MUTED_C, TextWrapped=true, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=4})
      toast("Target selected", v.name .. " · local preview only")
    end)
  end
end

-- ============================================================
-- DEALS
-- ============================================================
local dealsPage = newPage("deals")
local dState = {sort="profit", tier="all", avail="all", search=""}
local dResults, dStats
do
  sectionHead(dealsPage, "Deal intelligence", "demo values", 1)
  dStats = fr({Parent=dealsPage, Size=UDim2.new(1, 0, 0, 168), BackgroundTransparency=1, LayoutOrder=2})
  local dg = Instance.new("UIGridLayout"); dg.CellSize = UDim2.new(0.5, -5, 0.5, -5); dg.CellPadding = UDim2.new(0, 10, 0, 10); dg.SortOrder = Enum.SortOrder.LayoutOrder; dg.Parent = dStats

  sectionHead(dealsPage, "Featured opportunity", "illustrative", 3)
  local featuredCard = fr({Parent=dealsPage, Size=UDim2.new(1, 0, 0, 96), BackgroundColor3=Color3.fromHex("#102b49"), BorderSizePixel=0, ClipsDescendants=true, LayoutOrder=4})
  crn(featuredCard, 14); str(featuredCard, Color3.fromHex("#28639a"), 1); grd(featuredCard, Color3.fromHex("#102b49"), Color3.fromHex("#0b1421"), 135); pad(featuredCard, 0, 12, 10)
  local available = {}
  for _, d in ipairs(DEALS) do if d.status == "AVAILABLE" or d.status == "PARKED" then table.insert(available, d) end end
  table.sort(available, function(a,b) return a.profit > b.profit end)
  local featured = available[1] or DEALS[1]
  lb({Parent=featuredCard, Size=UDim2.new(1, 0, 0, 10), BackgroundTransparency=1, Text="TOP SAMPLE MARGIN · TIER " .. featured.tier, Font=Enum.Font.GothamBold, TextSize=8, TextColor3=Color3.fromHex("#8bbce9"), TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=featuredCard, Size=UDim2.new(1, 0, 0, 18), Position=UDim2.new(0, 0, 0, 14), BackgroundTransparency=1, Text=featured.name, Font=Enum.Font.GothamBold, TextSize=13, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=featuredCard, Size=UDim2.new(1, 0, 0, 12), Position=UDim2.new(0, 0, 0, 34), BackgroundTransparency=1, Text="Buy " .. money(featured.price) .. " · Sell " .. money(featured.sell), Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=featuredCard, Size=UDim2.new(0.5, 0, 0, 16), Position=UDim2.new(0, 0, 0, 50), BackgroundTransparency=1, Text="+" .. money(featured.profit) .. " estimated", Font=Enum.Font.GothamBold, TextSize=11, TextColor3=GREEN, TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=featuredCard, Size=UDim2.new(0.5, 0, 0, 16), Position=UDim2.new(0.5, 0, 0, 50), BackgroundTransparency=1, Text="+" .. string.format("%.2f%%", featured.margin), Font=Enum.Font.GothamBold, TextSize=10, TextColor3=GREEN, TextXAlignment=Enum.TextXAlignment.Right})
  lb({Parent=featuredCard, Size=UDim2.new(1, 0, 0, 12), Position=UDim2.new(0, 0, 0, 70), BackgroundTransparency=1, Text="Illustrative comparison only.", Font=Enum.Font.Gotham, TextSize=8, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})

  sectionHead(dealsPage, "Junkyard candidates", "filters", 5)
  local dfilters = fr({Parent=dealsPage, Size=UDim2.new(1, 0, 0, 28), BackgroundTransparency=1, LayoutOrder=6})
  local dfg = Instance.new("UIGridLayout"); dfg.CellSize = UDim2.new(0.5, -3, 1, 0); dfg.CellPadding = UDim2.new(0, 6, 0, 0); dfg.SortOrder = Enum.SortOrder.LayoutOrder; dfg.Parent = dfilters
  local dSortBtn = bt({Parent=dfilters, Size=UDim2.new(1, 0, 1, 0), BackgroundColor3=Color3.fromHex("#0a111c"), BorderSizePixel=0, AutoButtonColor=false, Text="Highest profit ▾", Font=Enum.Font.Gotham, TextSize=9, TextColor3=TEXT_C, LayoutOrder=1})
  crn(dSortBtn, 7); str(dSortBtn, Color3.fromHex("#26384e"), 1)
  local dSortOpts = {{"profit","Highest profit"},{"margin","Highest margin"},{"tier","Highest tier"},{"price","Lowest price"},{"distance","Closest distance"}}
  local dSortIdx = 1
  dSortBtn.MouseButton1Click:Connect(function()
    dSortIdx = dSortIdx % #dSortOpts + 1
    dState.sort = dSortOpts[dSortIdx][1]
    dSortBtn.Text = dSortOpts[dSortIdx][2] .. " ▾"
    renderDeals()
  end)
  local dTierBtn = bt({Parent=dfilters, Size=UDim2.new(1, 0, 1, 0), BackgroundColor3=Color3.fromHex("#0a111c"), BorderSizePixel=0, AutoButtonColor=false, Text="All tiers ▾", Font=Enum.Font.Gotham, TextSize=9, TextColor3=TEXT_C, LayoutOrder=2})
  crn(dTierBtn, 7); str(dTierBtn, Color3.fromHex("#26384e"), 1)
  local dTierOpts = {{"all","All tiers"},{"1","Tier 1"},{"2","Tier 2"},{"3","Tier 3"},{"4","Tier 4"},{"5","Tier 5"}}
  local dTierIdx = 1
  dTierBtn.MouseButton1Click:Connect(function()
    dTierIdx = dTierIdx % #dTierOpts + 1
    dState.tier = dTierOpts[dTierIdx][1]
    dTierBtn.Text = dTierOpts[dTierIdx][2] .. " ▾"
    renderDeals()
  end)

  local dsearch = tx({Parent=dealsPage, Size=UDim2.new(1, 0, 0, 28), BackgroundColor3=Color3.fromHex("#0a111c"), BorderSizePixel=0, PlaceholderText="Search deals...", PlaceholderColor3=Color3.fromHex("#64758a"), TextColor3=TEXT_C, Font=Enum.Font.Gotham, TextSize=10, ClearTextOnFocus=false, LayoutOrder=7})
  crn(dsearch, 7); str(dsearch, Color3.fromHex("#26384e"), 1); pad(dsearch, 0, 8, 0)
  dsearch:GetPropertyChangedSignal("Text"):Connect(function() dState.search = dsearch.Text; renderDeals() end)

  dResults = fr({Parent=dealsPage, Size=UDim2.new(1, 0, 0, 0), BackgroundTransparency=1, AutomaticSize=Enum.AutomaticSize.Y, LayoutOrder=8})
  lst(dResults, Enum.FillDirection.Vertical, 6)
end

function renderDeals()
  if not dResults then return end
  for _, c in ipairs(dResults:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
  local avail = {}
  for _, d in ipairs(DEALS) do if d.status == "AVAILABLE" or d.status == "PARKED" then table.insert(avail, d) end end
  local total, best = 0, 0
  for _, d in ipairs(avail) do total = total + d.profit; if d.margin > best then best = d.margin end end

  -- stats rebuild
  for _, c in ipairs(dStats:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
  local function dstat(labelText, valueText, subText, order)
    local c = fr({Parent=dStats, Size=UDim2.new(1, 0, 1, 0), BackgroundColor3=Color3.fromHex("#ffffff"), BackgroundTransparency=0.945, BorderSizePixel=0, LayoutOrder=order})
    crn(c, 12); str(c, LINE_C, 1, 0.91); pad(c, 0, 10, 8)
    lb({Parent=c, Size=UDim2.new(1, 0, 0, 12), BackgroundTransparency=1, Text=labelText, Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
    lb({Parent=c, Size=UDim2.new(1, 0, 0, 22), Position=UDim2.new(0, 0, 0, 16), BackgroundTransparency=1, Text=valueText, Font=Enum.Font.GothamBlack, TextSize=17, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
    lb({Parent=c, Size=UDim2.new(1, 0, 0, 10), Position=UDim2.new(0, 0, 0, 44), BackgroundTransparency=1, Text=subText, Font=Enum.Font.Gotham, TextSize=8, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
  end
  dstat("Candidates", tostring(#DEALS), "Junkyard sample", 1)
  dstat("Available", tostring(#avail), "Parked / available", 2)
  dstat("Est. total profit", money(total), "Available sample only", 3)
  dstat("Best margin", string.format("%.1f%%", best), "Illustrative margin", 4)

  local q = dState.search:lower()
  local list = {}
  for _, d in ipairs(DEALS) do
    local tierOk = dState.tier == "all" or d.tier == tonumber(dState.tier)
    local searchOk = q == "" or d.name:lower():find(q, 1, true) ~= nil
    if tierOk and searchOk then table.insert(list, d) end
  end
  if dState.sort == "profit" then table.sort(list, function(a,b) return a.profit > b.profit end)
  elseif dState.sort == "margin" then table.sort(list, function(a,b) return a.margin > b.margin end)
  elseif dState.sort == "tier" then table.sort(list, function(a,b) return a.tier > b.tier end)
  elseif dState.sort == "price" then table.sort(list, function(a,b) return a.price < b.price end)
  else table.sort(list, function(a,b) return a.distance < b.distance end) end

  if #list == 0 then
    lb({Parent=dResults, Size=UDim2.new(1, 0, 0, 30), BackgroundTransparency=1, Text="No deals match.", Font=Enum.Font.Gotham, TextSize=10, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Center})
    return
  end
  for i, d in ipairs(list) do
    local card = glassCard(dResults, 92, i)
    pad(card, 0, 10, 8)
    lb({Parent=card, Size=UDim2.new(1, 0, 0, 14), BackgroundTransparency=1, Text=d.name .. " · T" .. d.tier, Font=Enum.Font.GothamBold, TextSize=11, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
    lb({Parent=card, Size=UDim2.new(1, 0, 0, 12), Position=UDim2.new(0, 0, 0, 18), BackgroundTransparency=1, Text=d.distance .. "m · " .. d.status, Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
    divider(card, 100)
    lb({Parent=card, Size=UDim2.new(1, 0, 0, 12), Position=UDim2.new(0, 0, 0, 38), BackgroundTransparency=1, Text="Junkyard price", Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
    lb({Parent=card, Size=UDim2.new(0.5, 0, 0, 12), Position=UDim2.new(0.5, 0, 0, 38), BackgroundTransparency=1, Text=money(d.price), Font=Enum.Font.GothamBold, TextSize=9, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Right})
    lb({Parent=card, Size=UDim2.new(1, 0, 0, 12), Position=UDim2.new(0, 0, 0, 52), BackgroundTransparency=1, Text="Estimated selling value", Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
    lb({Parent=card, Size=UDim2.new(0.5, 0, 0, 12), Position=UDim2.new(0.5, 0, 0, 52), BackgroundTransparency=1, Text=money(d.sell), Font=Enum.Font.GothamBold, TextSize=9, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Right})
    lb({Parent=card, Size=UDim2.new(1, 0, 0, 12), Position=UDim2.new(0, 0, 0, 66), BackgroundTransparency=1, Text="Estimated profit · margin", Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
    lb({Parent=card, Size=UDim2.new(0.5, 0, 0, 12), Position=UDim2.new(0.5, 0, 0, 66), BackgroundTransparency=1, Text="+" .. money(d.profit) .. " · +" .. string.format("%.1f%%", d.margin), Font=Enum.Font.GothamBold, TextSize=9, TextColor3=GREEN, TextXAlignment=Enum.TextXAlignment.Right})
  end
end

-- ============================================================
-- GARAGE
-- ============================================================
local garagePage = newPage("garage")
local gState = {search="", tier="all", sort="value"}
local gStats, gResults
do
  sectionHead(garagePage, "Garage analytics", "demo inventory", 1)
  gStats = fr({Parent=garagePage, Size=UDim2.new(1, 0, 0, 168), BackgroundTransparency=1, LayoutOrder=2})
  local gg = Instance.new("UIGridLayout"); gg.CellSize = UDim2.new(0.5, -5, 0.5, -5); gg.CellPadding = UDim2.new(0, 10, 0, 10); gg.SortOrder = Enum.SortOrder.LayoutOrder; gg.Parent = gStats

  sectionHead(garagePage, "Stored vehicles", "sample", 3)
  local gsearch = tx({Parent=garagePage, Size=UDim2.new(1, 0, 0, 28), BackgroundColor3=Color3.fromHex("#0a111c"), BorderSizePixel=0, PlaceholderText="Search garage...", PlaceholderColor3=Color3.fromHex("#64758a"), TextColor3=TEXT_C, Font=Enum.Font.Gotham, TextSize=10, ClearTextOnFocus=false, LayoutOrder=4})
  crn(gsearch, 7); str(gsearch, Color3.fromHex("#26384e"), 1); pad(gsearch, 0, 8, 0)
  gsearch:GetPropertyChangedSignal("Text"):Connect(function() gState.search = gsearch.Text; renderGarage() end)

  local gfilters = fr({Parent=garagePage, Size=UDim2.new(1, 0, 0, 28), BackgroundTransparency=1, LayoutOrder=5})
  local gfg = Instance.new("UIGridLayout"); gfg.CellSize = UDim2.new(0.5, -3, 1, 0); gfg.CellPadding = UDim2.new(0, 6, 0, 0); gfg.SortOrder = Enum.SortOrder.LayoutOrder; gfg.Parent = gfilters
  local gTierBtn = bt({Parent=gfilters, Size=UDim2.new(1, 0, 1, 0), BackgroundColor3=Color3.fromHex("#0a111c"), BorderSizePixel=0, AutoButtonColor=false, Text="All tiers ▾", Font=Enum.Font.Gotham, TextSize=9, TextColor3=TEXT_C, LayoutOrder=1})
  crn(gTierBtn, 7); str(gTierBtn, Color3.fromHex("#26384e"), 1)
  local gTierOpts = {{"all","All tiers"},{"1","Tier 1"},{"2","Tier 2"},{"3","Tier 3"},{"4","Tier 4"},{"5","Tier 5"}}
  local gTierIdx = 1
  gTierBtn.MouseButton1Click:Connect(function()
    gTierIdx = gTierIdx % #gTierOpts + 1
    gState.tier = gTierOpts[gTierIdx][1]
    gTierBtn.Text = gTierOpts[gTierIdx][2] .. " ▾"
    renderGarage()
  end)
  local gSortBtn = bt({Parent=gfilters, Size=UDim2.new(1, 0, 1, 0), BackgroundColor3=Color3.fromHex("#0a111c"), BorderSizePixel=0, AutoButtonColor=false, Text="Highest value ▾", Font=Enum.Font.Gotham, TextSize=9, TextColor3=TEXT_C, LayoutOrder=2})
  crn(gSortBtn, 7); str(gSortBtn, Color3.fromHex("#26384e"), 1)
  local gSortOpts = {{"value","Highest value"},{"name","Name A-Z"},{"tier","Highest tier"}}
  local gSortIdx = 1
  gSortBtn.MouseButton1Click:Connect(function()
    gSortIdx = gSortIdx % #gSortOpts + 1
    gState.sort = gSortOpts[gSortIdx][1]
    gSortBtn.Text = gSortOpts[gSortIdx][2] .. " ▾"
    renderGarage()
  end)

  gResults = fr({Parent=garagePage, Size=UDim2.new(1, 0, 0, 0), BackgroundTransparency=1, AutomaticSize=Enum.AutomaticSize.Y, LayoutOrder=6})
  lst(gResults, Enum.FillDirection.Vertical, 6)

  sectionHead(garagePage, "Inventory distribution", "demo", 7)
  local donutCard = glassCard(garagePage, 92, 8)
  pad(donutCard, 0, 10, 8)
  local donut = fr({Parent=donutCard, Size=UDim2.fromOffset(70, 70), Position=UDim2.new(0, 0, 0.5, -35), BackgroundColor3=ACCENT, BorderSizePixel=0})
  crn(donut, 999); tag(donut, "bg")
  local donutInner = fr({Parent=donut, Size=UDim2.new(0.6, 0, 0.6, 0), Position=UDim2.new(0.2, 0, 0.2, 0), BackgroundColor3=Color3.fromHex("#0a101a"), BorderSizePixel=0})
  crn(donutInner, 999)
  lb({Parent=donutInner, Size=UDim2.new(1, 0, 1, 0), BackgroundTransparency=1, Text="DEMO", Font=Enum.Font.GothamBold, TextSize=8, TextColor3=MUTED_C})
  local legend = fr({Parent=donutCard, Size=UDim2.new(1, -80, 1, -8), Position=UDim2.new(0, 80, 0, 4), BackgroundTransparency=1})
  lst(legend, Enum.FillDirection.Vertical, 2)
  for t = 1, 5 do
    local count = 0
    for _, v in ipairs(SAMPLE) do if v.tier == t then count = count + 1 end end
    local r = fr({Parent=legend, Size=UDim2.new(1, 0, 0, 14), BackgroundTransparency=1, LayoutOrder=t})
    lb({Parent=r, Size=UDim2.new(0.5, 0, 1, 0), BackgroundTransparency=1, Text="Tier " .. t, Font=Enum.Font.Gotham, TextSize=8, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
    lb({Parent=r, Size=UDim2.new(0.5, 0, 1, 0), Position=UDim2.new(0.5, 0, 0, 0), BackgroundTransparency=1, Text=count .. " vehicles", Font=Enum.Font.GothamBold, TextSize=8, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Right})
  end

  sectionHead(garagePage, "Session telemetry", "hub-local", 9)
  local tele = glassCard(garagePage, 200, 10)
  pad(tele, 0, 10, 6); lst(tele, Enum.FillDirection.Vertical, 2)
  local telemetry = {
    {"Starting balance","$220,000"},{"Current balance","$245,000"},{"Money earned","$35,000"},
    {"Money spent","$10,000"},{"Vehicles purchased","2"},{"Vehicles sold","1"},
    {"Repairs / wheels / paint","3 / 4 / 1"},{"Last vehicle","Copperhead GT"},
    {"Last profit","+ $12,000"},{"Best profit","+ $30,000"},{"Completed cycles","4"},{"Errors","0"},
  }
  for i, t in ipairs(telemetry) do
    miniRow(tele, t[1], t[2], TEXT_C, i)
  end

  sectionHead(garagePage, "Garage value trend", "demo history", 11)
  local gchartCard = glassCard(garagePage, 90, 12)
  pad(gchartCard, 0, 10, 8)
  local gchart = fr({Parent=gchartCard, Size=UDim2.new(1, 0, 0, 60), Position=UDim2.new(0, 0, 0, 6), BackgroundTransparency=1})
  local ghl = Instance.new("UIListLayout"); ghl.FillDirection = Enum.FillDirection.Horizontal; ghl.Padding = UDim.new(0, 5); ghl.SortOrder = Enum.SortOrder.LayoutOrder; ghl.VerticalAlignment = Enum.VerticalAlignment.Bottom; ghl.Parent = gchart
  for i, h in ipairs({30, 38, 36, 50, 61, 68, 82}) do
    local bar = fr({Parent=gchart, Size=UDim2.new(1/7, -4, h/100, 0), BackgroundColor3=ACCENT, BorderSizePixel=0, LayoutOrder=i})
    crn(bar, 4); grd(bar, CYAN, ACCENT, 90)
  end
end

function renderGarage()
  if not gResults then return end
  for _, c in ipairs(gResults:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
  local total = 0
  for _, v in ipairs(SAMPLE) do total = total + v.value end

  for _, c in ipairs(gStats:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
  local function gstat(labelText, valueText, subText, order)
    local c = fr({Parent=gStats, Size=UDim2.new(1, 0, 1, 0), BackgroundColor3=Color3.fromHex("#ffffff"), BackgroundTransparency=0.945, BorderSizePixel=0, LayoutOrder=order})
    crn(c, 12); str(c, LINE_C, 1, 0.91); pad(c, 0, 10, 8)
    lb({Parent=c, Size=UDim2.new(1, 0, 0, 12), BackgroundTransparency=1, Text=labelText, Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
    lb({Parent=c, Size=UDim2.new(1, 0, 0, 22), Position=UDim2.new(0, 0, 0, 16), BackgroundTransparency=1, Text=valueText, Font=Enum.Font.GothamBlack, TextSize=17, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
    lb({Parent=c, Size=UDim2.new(1, 0, 0, 10), Position=UDim2.new(0, 0, 0, 44), BackgroundTransparency=1, Text=subText, Font=Enum.Font.Gotham, TextSize=8, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
  end
  gstat("Stored vehicles", "06", "Demo inventory", 1)
  gstat("Estimated value", money(total), "Sample valuation", 2)
  gstat("Capacity", "06 / 10", "Illustrative slots", 3)
  gstat("Free slots", "04", "Sample capacity", 4)

  local q = gState.search:lower()
  local list = {}
  for _, v in ipairs(SAMPLE) do
    local tierOk = gState.tier == "all" or v.tier == tonumber(gState.tier)
    local searchOk = q == "" or v.name:lower():find(q, 1, true) ~= nil or v.garage:lower():find(q, 1, true) ~= nil
    if tierOk and searchOk then table.insert(list, v) end
  end
  if gState.sort == "value" then table.sort(list, function(a,b) return a.value > b.value end)
  elseif gState.sort == "tier" then table.sort(list, function(a,b) return a.tier > b.tier end)
  else table.sort(list, function(a,b) return a.name < b.name end) end

  if #list == 0 then
    lb({Parent=gResults, Size=UDim2.new(1, 0, 0, 30), BackgroundTransparency=1, Text="No inventory matches.", Font=Enum.Font.Gotham, TextSize=10, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Center})
    return
  end
  for i, v in ipairs(list) do
    local card = glassCard(gResults, 74, i)
    pad(card, 0, 10, 8)
    local art = carArt(card, 54, 46); art.Position = UDim2.new(0, 0, 0.5, -23)
    lb({Parent=card, Size=UDim2.new(1, -110, 0, 14), Position=UDim2.new(0, 62, 0, 4), BackgroundTransparency=1, Text=v.name .. " · T" .. v.tier, Font=Enum.Font.GothamBold, TextSize=11, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
    lb({Parent=card, Size=UDim2.new(1, -110, 0, 11), Position=UDim2.new(0, 62, 0, 18), BackgroundTransparency=1, Text=v.garage .. " · " .. v.condition, Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
    lb({Parent=card, Size=UDim2.new(1, -110, 0, 11), Position=UDim2.new(0, 62, 0, 30), BackgroundTransparency=1, Text=money(v.value) .. " · " .. v.slots .. " part slots", Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
    lb({Parent=card, Size=UDim2.new(1, -110, 0, 10), Position=UDim2.new(0, 62, 0, 44), BackgroundTransparency=1, Text="Missing " .. v.missing .. " · Worn " .. v.worn, Font=Enum.Font.Gotham, TextSize=8, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
    local detailBtn = bt({Parent=card, Size=UDim2.fromOffset(58, 20), Position=UDim2.new(1, -58, 0.5, -10), BackgroundColor3=ACCENT, BorderSizePixel=0, AutoButtonColor=false, Text="Details", Font=Enum.Font.GothamBold, TextSize=9, TextColor3=TEXT_C})
    crn(detailBtn, 6); tag(detailBtn, "bg")
    detailBtn.MouseButton1Click:Connect(function()
      openModal(v.name .. " · Garage", function(body)
        lb({Parent=body, Size=UDim2.new(1, 0, 0, 14), BackgroundTransparency=1, Text="Tier " .. v.tier .. " · " .. v.garage, Font=Enum.Font.GothamBold, TextSize=10, TextColor3=CYAN, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=1})
        miniRow(body, "Condition", v.condition, TEXT_C, 2)
        miniRow(body, "Installed slots", (v.slots - v.missing) .. " / " .. v.slots, TEXT_C, 3)
        miniRow(body, "Missing parts", tostring(v.missing), TEXT_C, 4)
        miniRow(body, "Worn parts", tostring(v.worn), TEXT_C, 5)
        miniRow(body, "Estimated value", money(v.value), TEXT_C, 6)
        divider(body, 7)
        lb({Parent=body, Size=UDim2.new(1, 0, 0, 24), BackgroundTransparency=1, Text="No actual part inventory data is connected.", Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextWrapped=true, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=8})
      end)
    end)
  end
end

-- ============================================================
-- ESP PAGE
-- ============================================================
local espPage = newPage("esp")
do
  sectionHead(espPage, "ESP control center", "local config", 1)
  local hero3 = fr({Parent=espPage, Size=UDim2.new(1, 0, 0, 78), BackgroundColor3=Color3.fromHex("#0d2745"), BorderSizePixel=0, ClipsDescendants=true, LayoutOrder=2})
  crn(hero3, 14); str(hero3, Color3.fromHex("#1c4771"), 1); grd(hero3, Color3.fromHex("#0d2745"), Color3.fromHex("#0a101a"), 135); pad(hero3, 0, 12, 10)
  lb({Parent=hero3, Size=UDim2.new(1, 0, 0, 10), BackgroundTransparency=1, Text="VEHICLE VISUALIZATION", Font=Enum.Font.GothamBold, TextSize=8, TextColor3=Color3.fromHex("#8bbce9"), TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=hero3, Size=UDim2.new(1, 0, 0, 22), Position=UDim2.new(0, 0, 0, 12), BackgroundTransparency=1, Text="Configure your view.", Font=Enum.Font.GothamBlack, TextSize=18, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=hero3, Size=UDim2.new(1, 0, 0, 24), Position=UDim2.new(0, 0, 0, 34), BackgroundTransparency=1, Text="These controls only update this prototype's local preview and saved preferences.", Font=Enum.Font.Gotham, TextSize=9, TextColor3=Color3.fromHex("#a9bfd7"), TextWrapped=true, TextXAlignment=Enum.TextXAlignment.Left})

  local masterCard = glassCard(espPage, 108, 3)
  pad(masterCard, 0, 10, 6); lst(masterCard, Enum.FillDirection.Vertical, 4)
  toggleRow(masterCard, "espEnabled", "Vehicle ESP", "Local visualization preference", 1)
  toggleRow(masterCard, "highlight", "Vehicle highlight", nil, 2)
  toggleRow(masterCard, "billboard", "Billboard labels", nil, 3)

  sectionHead(espPage, "Display behavior", "", 4)
  local dispCard = glassCard(espPage, 152, 5)
  pad(dispCard, 0, 10, 6); lst(dispCard, Enum.FillDirection.Vertical, 4)
  toggleRow(dispCard, "buyableOnly", "Buyable vehicle filter", nil, 1)
  sliderRow(dispCard, "maxDistance", "Max distance", 50, 2000, 50, "m", 2)
  sliderRow(dispCard, "maxLabels", "Maximum labels", 1, 50, 1, "", 3)
  sliderRow(dispCard, "interval", "Update interval", 0.2, 5, 0.2, "s", 4)
  dropdownRow(dispCard, "labelPosition", "Label position", {"Above","Below","Center"}, 5)

  sectionHead(espPage, "Detection filters", "", 6)
  local filtCard = glassCard(espPage, 44, 7)
  pad(filtCard, 0, 10, 6); lst(filtCard, Enum.FillDirection.Vertical, 4)
  toggleRow(filtCard, "junkyardOnly", "Junkyard detection", "Restrict preview to junkyard candidates", 1)

  sectionHead(espPage, "Visible tiers", "", 8)
  local tiersCard = glassCard(espPage, 150, 9)
  pad(tiersCard, 0, 10, 6); lst(tiersCard, Enum.FillDirection.Vertical, 4)
  for i = 1, 5 do
    local row = fr({Parent=tiersCard, Size=UDim2.new(1, 0, 0, 26), BackgroundTransparency=1, LayoutOrder=i})
    lb({Parent=row, Size=UDim2.new(1, -46, 1, 0), BackgroundTransparency=1, Text="Tier " .. i, Font=Enum.Font.GothamMedium, TextSize=11, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
    local track = bt({Parent=row, Size=UDim2.fromOffset(34, 18), Position=UDim2.new(1, -34, 0, 4), BackgroundColor3=config.tierVisibility[i] and ACCENT or Color3.fromHex("#344152"), BorderSizePixel=0, AutoButtonColor=false, Text=""})
    crn(track, 999)
    local dot = fr({Parent=track, Size=UDim2.fromOffset(14, 14), Position=config.tierVisibility[i] and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7), BackgroundColor3=TEXT_C, BorderSizePixel=0})
    crn(dot, 999)
    track.MouseButton1Click:Connect(function()
      config.tierVisibility[i] = not config.tierVisibility[i]
      track.BackgroundColor3 = config.tierVisibility[i] and ACCENT or Color3.fromHex("#344152")
      dot.Position = config.tierVisibility[i] and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7)
    end)
  end

  sectionHead(espPage, "Label information", "", 10)
  local fieldsCard = glassCard(espPage, 8 * 26 + 12, 11)
  pad(fieldsCard, 0, 10, 6); lst(fieldsCard, Enum.FillDirection.Vertical, 0)
  local fields = {
    {name="Vehicle name", key="name"}, {name="Tier", key="tier"},
    {name="Price", key="price"}, {name="Weight", key="weight"},
    {name="Distance", key="distance"}, {name="Buyability reason", key="reason"},
    {name="Estimated selling value", key="sell"}, {name="Profit percentage", key="profit"},
  }
  for i, f in ipairs(fields) do
    local row = fr({Parent=fieldsCard, Size=UDim2.new(1, 0, 0, 24), BackgroundTransparency=1, LayoutOrder=i})
    lb({Parent=row, Size=UDim2.new(1, -46, 1, 0), BackgroundTransparency=1, Text=f.name, Font=Enum.Font.GothamMedium, TextSize=10, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
    local track = bt({Parent=row, Size=UDim2.fromOffset(30, 16), Position=UDim2.new(1, -30, 0, 4), BackgroundColor3=config.fields[f.key] and ACCENT or Color3.fromHex("#344152"), BorderSizePixel=0, AutoButtonColor=false, Text=""})
    crn(track, 999)
    local dot = fr({Parent=track, Size=UDim2.fromOffset(12, 12), Position=config.fields[f.key] and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6), BackgroundColor3=TEXT_C, BorderSizePixel=0})
    crn(dot, 999)
    track.MouseButton1Click:Connect(function()
      config.fields[f.key] = not config.fields[f.key]
      track.BackgroundColor3 = config.fields[f.key] and ACCENT or Color3.fromHex("#344152")
      dot.Position = config.fields[f.key] and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
    end)
  end

  sectionHead(espPage, "Live label preview", "updates instantly", 12)
  local previewHolder = glassCard(espPage, 90, 13)
  pad(previewHolder, 0, 10, 8)
  lst(previewHolder, Enum.FillDirection.Vertical, 2)
  previewHTML(previewHolder)
end

-- ============================================================
-- SETTINGS PAGE
-- ============================================================
local settingsPage = newPage("settings")
do
  sectionHead(settingsPage, "Settings", "local profile", 1)
  local hero4 = fr({Parent=settingsPage, Size=UDim2.new(1, 0, 0, 78), BackgroundColor3=Color3.fromHex("#0d2745"), BorderSizePixel=0, ClipsDescendants=true, LayoutOrder=2})
  crn(hero4, 14); str(hero4, Color3.fromHex("#1c4771"), 1); grd(hero4, Color3.fromHex("#0d2745"), Color3.fromHex("#0a101a"), 135); pad(hero4, 0, 12, 10)
  lb({Parent=hero4, Size=UDim2.new(1, 0, 0, 10), BackgroundTransparency=1, Text="PERSONALIZE ZENX", Font=Enum.Font.GothamBold, TextSize=8, TextColor3=Color3.fromHex("#8bbce9"), TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=hero4, Size=UDim2.new(1, 0, 0, 22), Position=UDim2.new(0, 0, 0, 12), BackgroundTransparency=1, Text="Your workspace.", Font=Enum.Font.GothamBlack, TextSize=18, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
  lb({Parent=hero4, Size=UDim2.new(1, 0, 0, 24), Position=UDim2.new(0, 0, 0, 34), BackgroundTransparency=1, Text="Preferences are stored locally.", Font=Enum.Font.Gotham, TextSize=9, TextColor3=Color3.fromHex("#a9bfd7"), TextXAlignment=Enum.TextXAlignment.Left})

  sectionHead(settingsPage, "Accent presets", "", 3)
  local themesCard = glassCard(settingsPage, 84, 4)
  pad(themesCard, 0, 10, 8)
  local themeGrid = fr({Parent=themesCard, Size=UDim2.new(1, 0, 1, 0), BackgroundTransparency=1})
  local tg = Instance.new("UIGridLayout"); tg.CellSize = UDim2.new(0.25, -6, 0.5, -4); tg.CellPadding = UDim2.new(0, 8, 0, 8); tg.SortOrder = Enum.SortOrder.LayoutOrder; tg.Parent = themeGrid
  local themeNames = {"Ocean", "Ember", "Forest", "Nebula", "Emerald", "Crimson", "ZenX"}
  for i, name in ipairs(themeNames) do
    local color = THEMES[name]
    local b = bt({Parent=themeGrid, Size=UDim2.new(1, 0, 1, 0), BackgroundColor3=Color3.fromHex("#ffffff"), BackgroundTransparency=0.94, BorderSizePixel=0, AutoButtonColor=false, Text="", LayoutOrder=i})
    crn(b, 8); str(b, config.theme == name and color or LINE_C, config.theme == name and 2 or 1, config.theme == name and 0 or 0.9)
    local swatch = fr({Parent=b, Size=UDim2.fromOffset(16, 16), Position=UDim2.new(0.5, -8, 0, 8), BackgroundColor3=color, BorderSizePixel=0})
    crn(swatch, 999)
    lb({Parent=b, Size=UDim2.new(1, 0, 0, 12), Position=UDim2.new(0, 0, 0, 28), BackgroundTransparency=1, Text=name, Font=Enum.Font.GothamBold, TextSize=8, TextColor3=TEXT_C})
    b.MouseButton1Click:Connect(function()
      config.theme = name
      applyTheme()
      toast("Theme changed", name .. " accent applied")
    end)
  end

  sectionHead(settingsPage, "Interface preferences", "", 5)
  local ifCard = glassCard(settingsPage, 152, 6)
  pad(ifCard, 0, 10, 6); lst(ifCard, Enum.FillDirection.Vertical, 4)
  toggleRow(ifCard, "compact", "Compact mode", nil, 1)
  toggleRow(ifCard, "animations", "Animations", nil, 2)
  toggleRow(ifCard, "blur", "Blur effects", nil, 3)
  toggleRow(ifCard, "notifications", "Notifications", nil, 4)
  sliderRow(ifCard, "scale", "UI scaling", 85, 110, 5, "%", 5)
  sliderRow(ifCard, "transparency", "Panel transparency", 20, 85, 5, "%", 6)

  sectionHead(settingsPage, "ESP preferences", "", 7)
  local espPrefs = glassCard(settingsPage, 140, 8)
  pad(espPrefs, 0, 10, 6); lst(espPrefs, Enum.FillDirection.Vertical, 4)
  sliderRow(espPrefs, "maxDistance", "Max distance", 50, 2000, 50, "m", 1)
  sliderRow(espPrefs, "interval", "Update interval", 0.2, 5, 0.2, "s", 2)
  sliderRow(espPrefs, "maxLabels", "Max labels", 1, 50, 1, "", 3)
  dropdownRow(espPrefs, "labelPosition", "Label position", {"Above","Below","Center"}, 4)
  toggleRow(espPrefs, "highlight", "Highlight visibility", nil, 5)

  sectionHead(settingsPage, "Configuration management", "", 9)
  local cfgCard = glassCard(settingsPage, 130, 10)
  pad(cfgCard, 0, 10, 8); lst(cfgCard, Enum.FillDirection.Vertical, 6)
  lb({Parent=cfgCard, Size=UDim2.new(1, 0, 0, 16), BackgroundTransparency=1, Text="Configuration status", Font=Enum.Font.GothamBold, TextSize=11, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=1})
  local cfgStatus = lb({Parent=cfgCard, Size=UDim2.new(1, 0, 0, 12), BackgroundTransparency=1, Text="Default configuration loaded", Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=2})
  local saveBtn = bt({Parent=cfgCard, Size=UDim2.new(1, 0, 0, 24), BackgroundColor3=ACCENT, BorderSizePixel=0, AutoButtonColor=false, Text="Save configuration", Font=Enum.Font.GothamBold, TextSize=10, TextColor3=TEXT_C, LayoutOrder=3})
  crn(saveBtn, 7); tag(saveBtn, "bg")
  saveBtn.MouseButton1Click:Connect(function()
    if type(writefile) == "function" then
      local ok = pcall(function() writefile("zenx_config.json", HttpService:JSONEncode(config)) end)
      if ok then
        cfgStatus.Text = "Saved · " .. os.date("%H:%M:%S")
        toast("Configuration saved", "Stored locally")
      else
        cfgStatus.Text = "Save failed"
        toast("Save failed", "No filesystem access")
      end
    else
      cfgStatus.Text = "Filesystem unavailable"
      toast("Save failed", "No writefile in this executor")
    end
  end)
  local restoreBtn = bt({Parent=cfgCard, Size=UDim2.new(1, 0, 0, 24), BackgroundColor3=Color3.fromHex("#ffffff"), BackgroundTransparency=0.94, BorderSizePixel=0, AutoButtonColor=false, Text="Restore saved", Font=Enum.Font.GothamBold, TextSize=10, TextColor3=TEXT_C, LayoutOrder=4})
  crn(restoreBtn, 7); str(restoreBtn, LINE_C, 1, 0.91)
  restoreBtn.MouseButton1Click:Connect(function()
    if type(readfile) ~= "function" then
      toast("Restore unavailable", "No readfile in this executor")
      return
    end
    local ok, raw = pcall(function() return readfile("zenx_config.json") end)
    if not ok or not raw then
      toast("Restore unavailable", "No saved configuration")
      return
    end
    local ok2, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
    if not ok2 or type(decoded) ~= "table" then
      toast("Restore failed", "Saved file is invalid")
      return
    end
    for k, v in pairs(DEFAULTS) do
      if decoded[k] ~= nil then
        if type(v) == "table" and type(decoded[k]) == "table" then
          for kk in pairs(v) do if decoded[k][kk] ~= nil then config[k][kk] = decoded[k][kk] end end
        else config[k] = decoded[k] end
      end
    end
    cfgStatus.Text = "Configuration restored"
    toast("Configuration restored", "Preferences loaded")
  end)
  local resetBtn = bt({Parent=cfgCard, Size=UDim2.new(1, 0, 0, 24), BackgroundColor3=Color3.fromHex("#ffffff"), BackgroundTransparency=0.94, BorderSizePixel=0, AutoButtonColor=false, Text="Reset to defaults", Font=Enum.Font.GothamBold, TextSize=10, TextColor3=TEXT_C, LayoutOrder=5})
  crn(resetBtn, 7); str(resetBtn, LINE_C, 1, 0.91)
  resetBtn.MouseButton1Click:Connect(function()
    for k, v in pairs(DEFAULTS) do
      if type(v) == "table" then
        local c = {}; for kk, vv in pairs(v) do c[kk] = vv end
        config[k] = c
      else config[k] = v end
    end
    cfgStatus.Text = "Defaults restored (not saved yet)"
    toast("Defaults restored", "Save to keep these settings")
  end)

  sectionHead(settingsPage, "About", "", 11)
  local aboutCard = glassCard(settingsPage, 60, 12)
  pad(aboutCard, 0, 10, 8)
  lb({Parent=aboutCard, Size=UDim2.new(1, 0, 1, 0), BackgroundTransparency=1, Text="ZENX prototype · Read-only game information model · No remote calls, transactions, or character movement are implemented.", Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextWrapped=true, TextXAlignment=Enum.TextXAlignment.Left})
end

-- ============================================================
-- NOTIFICATIONS MODAL
-- ============================================================
local notifData = {
  {title="Vehicle discovered", detail="Rusted Falcon added to demo tracker.", time="Just now", type="Tracker"},
  {title="Capability partial", detail="Garage data requires a verified source.", time="2 min ago", type="System"},
  {title="Sample mode active", detail="All displayed game values are illustrative.", time="Session start", type="Notice"},
}
notifBtn.MouseButton1Click:Connect(function()
  notifDot.Visible = false
  openModal("Notification center", function(body)
    for i, n in ipairs(notifData) do
      local row = fr({Parent=body, Size=UDim2.new(1, 0, 0, 46), BackgroundTransparency=1, LayoutOrder=i})
      lb({Parent=row, Size=UDim2.new(1, -50, 0, 14), BackgroundTransparency=1, Text=n.title, Font=Enum.Font.GothamBold, TextSize=10, TextColor3=TEXT_C, TextXAlignment=Enum.TextXAlignment.Left})
      lb({Parent=row, Size=UDim2.new(1, -50, 0, 12), Position=UDim2.new(0, 0, 0, 16), BackgroundTransparency=1, Text=n.detail, Font=Enum.Font.Gotham, TextSize=9, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Left})
      lb({Parent=row, Size=UDim2.fromOffset(50, 14), Position=UDim2.new(1, -50, 0, 0), BackgroundTransparency=1, Text=n.time, Font=Enum.Font.Gotham, TextSize=8, TextColor3=MUTED_C, TextXAlignment=Enum.TextXAlignment.Right})
      local p = pill(row, n.type, CYAN, ACCENT, 0.9); p.Position = UDim2.new(0, 0, 0, 30)
    end
  end)
end)

-- ============================================================
-- NAVIGATION
-- ============================================================
local function navigate(pageKey)
  for key, p in pairs(pageFrames) do p.Visible = (key == pageKey) end
  for key, b in pairs(navButtons) do
    if key == pageKey then
      b.BackgroundTransparency = 0.82
      b.BackgroundColor3 = ACCENT
      for _, c in ipairs(b:GetChildren()) do
        if c:IsA("TextLabel") then c.TextColor3 = TEXT_C end
      end
    else
      b.BackgroundTransparency = 1
      for _, c in ipairs(b:GetChildren()) do
        if c:IsA("TextLabel") then c.TextColor3 = MUTED_C end
      end
    end
  end
  currentPage = pageKey
end

for key, b in pairs(navButtons) do
  b.MouseButton1Click:Connect(function() navigate(key) end)
end
gearBtn.MouseButton1Click:Connect(function() navigate("settings") end)

-- Initial render
renderVehicles()
renderDeals()
renderGarage()
navigate("dashboard")

applyTheme()

WindUI:Notify({
  Title = "ZENX loaded",
  Content = "Vehicle Intelligence · sample data · local only",
  Icon = "car",
  Duration = 4,
})

toast("Session started", "Local demo · sample data")
