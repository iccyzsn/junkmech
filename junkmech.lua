-- car_esp_v2.luau
-- game: [UPD] Junk Mechanics | PlaceId 70435795041539
-- client context — car ESP with control panel
-- toggle panel: RIGHT SHIFT   |   toggle ESP: DELETE
-- Drawing-backed boxes, SelectionBox+BillboardGui fallback if Drawing missing

local Players     = game:GetService("Players")
local RS          = game:GetService("ReplicatedStorage")
local RunService  = game:GetService("RunService")
local UIS         = game:GetService("UserInputService")
local TweenService= game:GetService("TweenService")
local WS          = game:GetService("Workspace")
local LP          = Players.LocalPlayer
local PG          = LP:WaitForChild("PlayerGui")
local Camera      = WS.CurrentCamera

-- ═══════════════════════════════════════════════════════════════════════
-- catalog
-- ═══════════════════════════════════════════════════════════════════════
local VehicleData = require(RS.Shared.Data.Vehicles.Data)
local TierMeta    = require(RS.Shared.Data.Junk.Tiers)

local SlugIndex = {}
for slug, car in pairs(VehicleData) do
    SlugIndex[slug] = {
        tier   = car.Tier,
        name   = car.DisplayName,
        price  = car.Price,
        profit = car.Profit,
        engine = car.Mechanic and car.Mechanic.Engine or "?",
    }
end

local function norm(s)
    return (tostring(s):lower():gsub("[%s%-_%.]", ""))
end

local NameToSlug = {}
for slug, info in pairs(SlugIndex) do
    NameToSlug[norm(slug)]       = slug
    NameToSlug[norm(info.name)]  = slug
end

-- ═══════════════════════════════════════════════════════════════════════
-- tier colors — match Junk.Tiers chat colors, boosted for screen
-- ═══════════════════════════════════════════════════════════════════════
local TIER_COLOR = {
    [1] = Color3.fromRGB(220, 220, 220),
    [2] = Color3.fromRGB(140, 255, 140),
    [3] = Color3.fromRGB(120, 220, 255),
    [4] = Color3.fromRGB(200, 140, 255),
    [5] = Color3.fromRGB(255, 196,  80),
}

-- ═══════════════════════════════════════════════════════════════════════
-- settings
-- ═══════════════════════════════════════════════════════════════════════
local S = {
    enabled     = true,
    tierFlags   = { true, true, true, true, true },
    maxDist     = 2000,
    showName    = true,
    showTier    = true,
    showPrice   = true,
    showDist    = true,
    showEngine  = false,
    style       = "corners",     -- "corners" | "box"
    filled      = false,
    textSize    = 14,
    fade        = true,
    onlyNearest = 0,             -- 0 = off, N>0 = nearest N only
}

-- ═══════════════════════════════════════════════════════════════════════
-- identify
-- ═══════════════════════════════════════════════════════════════════════
local function identifyFromModel(model)
    for _, key in { "CarId", "Slug", "Type", "Id", "VehicleId", "Model" } do
        local v = model:GetAttribute(key)
        if type(v) == "string" then
            local s = SlugIndex[v] and v or NameToSlug[norm(v)]
            if s then return s end
        end
    end
    for _, name in { "CarId", "Slug", "Type", "Id", "VehicleId" } do
        local c = model:FindFirstChild(name)
        if c and c:IsA("StringValue") then
            local s = SlugIndex[c.Value] and c.Value or NameToSlug[norm(c.Value)]
            if s then return s end
        end
    end
    return NameToSlug[norm(model.Name)]
end

local function resolveAndIdentify(inst)
    if not (inst:IsA("Model") or inst:IsA("BasePart")) then return nil end
    local candidate = inst
    for _ = 1, 6 do
        if candidate:IsA("Model") and candidate:FindFirstChildWhichIsA("VehicleSeat", true) then
            local slug = identifyFromModel(candidate)
            if slug then return candidate, slug end
        end
        local p = candidate.Parent
        if not p or p == WS then return nil end
        candidate = p
    end
    return nil
end

local function isOwnModel(model)
    local char = LP.Character
    if not char then return false end
    return model == char or model:IsDescendantOf(char)
end

-- ═══════════════════════════════════════════════════════════════════════
-- backends
-- ═══════════════════════════════════════════════════════════════════════
local DrawingLib = rawget(getfenv(0), "Drawing") or (getgenv and getgenv().Drawing)
local USE_DRAWING = DrawingLib ~= nil

-- ── Drawing backend ────────────────────────────────────────────────────
local D = USE_DRAWING and {
    newSquare = function()
        local sq = DrawingLib.new("Square")
        sq.Thickness = 1; sq.Filled = false; sq.Visible = false
        return sq
    end,
    newText = function()
        local t = DrawingLib.new("Text")
        t.Center = true; t.Outline = true; t.Font = 2
        t.OutlineColor = Color3.new(0, 0, 0); t.Visible = false
        return t
    end,
    newLine = function()
        local l = DrawingLib.new("Line")
        l.Thickness = 1; l.Visible = false
        return l
    end,
} or nil

-- ── Fallback backend (SelectionBox + BillboardGui) ─────────────────────
local F = not USE_DRAWING and {
    newEntry = function(model, color, textSize)
        local part = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
        if not part then return nil end

        local sel = Instance.new("SelectionBox")
        sel.Adornee        = model
        sel.LineThickness  = 2
        sel.LineColor3     = color
        sel.SurfaceColor3  = color
        sel.SurfaceTransparency = 1
        sel.Transparency   = 1
        sel.Parent         = PG

        local bb = Instance.new("BillboardGui")
        bb.Adornee       = part
        bb.Size          = UDim2.fromOffset(260, 24)
        bb.StudsOffset   = Vector3.new(0, 3, 0)
        bb.AlwaysOnTop   = true
        bb.MaxDistance   = S.maxDist
        bb.LightInfluence= 0

        local lbl = Instance.new("TextLabel")
        lbl.Size              = UDim2.fromScale(1, 1)
        lbl.BackgroundTransparency = 1
        lbl.TextColor3        = color
        lbl.TextStrokeTransparency = 0
        lbl.TextStrokeColor3  = Color3.new(0, 0, 0)
        lbl.TextScaled        = false
        lbl.Font              = Enum.Font.Code
        lbl.TextSize          = textSize
        lbl.Text              = ""
        lbl.Parent            = bb
        bb.Parent = PG

        return { sel = sel, bb = bb, lbl = lbl }
    end,
}

-- ═══════════════════════════════════════════════════════════════════════
-- tracker
-- ═══════════════════════════════════════════════════════════════════════
local tracked = {}   -- [model] = entry
local roots   = {}

local function makeEntry(model, slug)
    local info  = SlugIndex[slug]
    local color = TIER_COLOR[info.tier] or Color3.new(1, 1, 1)

    if USE_DRAWING then
        local box  = D.newSquare()
        local fill = S.filled and D.newSquare() or nil
        if fill then fill.Filled = true; fill.Transparency = 0.8; fill.Color = color end

        local txt = D.newText()
        txt.Size  = S.textSize
        txt.Color = color

        local corners = { D.newLine(), D.newLine(), D.newLine(), D.newLine(),
                          D.newLine(), D.newLine(), D.newLine(), D.newLine() }

        return {
            slug = slug, tier = info.tier, color = color,
            box = box, fill = fill, txt = txt, corners = corners,
        }
    else
        local fb = F.newEntry(model, color, S.textSize)
        if not fb then return nil end
        return { slug = slug, tier = info.tier, color = color, fb = fb }
    end
end

local function destroyEntry(e)
    if USE_DRAWING then
        e.box:Remove(); e.txt:Remove()
        if e.fill then e.fill:Remove() end
        for _, l in ipairs(e.corners) do l:Remove() end
    elseif e.fb then
        e.fb.sel:Destroy(); e.fb.bb:Destroy()
    end
end

local function unregister(model)
    local e = tracked[model]
    if not e then return end
    destroyEntry(e)
    tracked[model] = nil
end

local function tryRegister(inst)
    if inst:IsA("Model") and tracked[inst] then return end
    local model, slug = resolveAndIdentify(inst)
    if not model or not slug or tracked[model] then return end
    if isOwnModel(model) then return end
    local e = makeEntry(model, slug)
    if e then tracked[model] = e end
end

local function fullRescan()
    for _, inst in ipairs(WS:GetDescendants()) do
        if inst:IsA("VehicleSeat") or inst:IsA("Model") then
            tryRegister(inst)
        end
    end
end

WS.DescendantAdded:Connect(function(inst)
    if inst:IsA("VehicleSeat") or inst:IsA("Model") then
        task.defer(tryRegister, inst)
    end
end)

WS.DescendantRemoving:Connect(function(inst)
    if tracked[inst] then unregister(inst) end
end)

task.spawn(function()
    while true do
        task.wait(2)
        for model in pairs(tracked) do
            if not model.Parent then unregister(model) end
        end
        -- light top-level rescan, catches seats spawned under non-firing paths
        for _, inst in ipairs(WS:GetChildren()) do
            if inst:IsA("Model") and not tracked[inst] then tryRegister(inst) end
        end
    end
end)

fullRescan()

-- ═══════════════════════════════════════════════════════════════════════
-- renderer
-- ═══════════════════════════════════════════════════════════════════════
local function getCharacterRoot()
    local c = LP.Character
    if not c then return nil end
    return c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("Head")
end

local function modelCenter(model)
    local ok, cf, size = pcall(function()
        local c, s = model:GetBoundingBox()
        return c, s
    end)
    if ok and cf then return cf.Position end
    return model:GetPivot().Position
end

local function worldCorners(model)
    local ok, cf, size = pcall(function()
        local c, s = model:GetBoundingBox()
        return c, s
    end)
    if not ok or not cf then return nil end
    local x, y, z = size.X / 2, size.Y / 2, size.Z / 2
    return {
        cf * Vector3.new(-x, -y, -z), cf * Vector3.new( x, -y, -z),
        cf * Vector3.new(-x,  y, -z), cf * Vector3.new( x,  y, -z),
        cf * Vector3.new(-x, -y,  z), cf * Vector3.new( x, -y,  z),
        cf * Vector3.new(-x,  y,  z), cf * Vector3.new( x,  y,  z),
    }
end

local function screenBounds(model)
    local corners = worldCorners(model)
    if not corners then return nil end
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    local any = false
    for _, w in ipairs(corners) do
        local sp, on = Camera:WorldToViewportPoint(w)
        if on and sp.Z > 0 then
            any = true
            if sp.X < minX then minX = sp.X end
            if sp.Y < minY then minY = sp.Y end
            if sp.X > maxX then maxX = sp.X end
            if sp.Y > maxY then maxY = sp.Y end
        end
    end
    if not any then return nil end
    return minX, minY, maxX, maxY
end

local function fmtDist(d)
    if d >= 1000 then return ("%.2fkm"):format(d / 1000) end
    return ("%dm"):format(math.floor(d))
end

local function buildLabelText(info, tier)
    local parts = {}
    if S.showName  then table.insert(parts, info.name) end
    if S.showTier  then table.insert(parts, "[T" .. tier .. "]") end
    if S.showPrice then table.insert(parts, "$" .. tostring(info.price)) end
    if S.showEngine and info.engine ~= "?" then table.insert(parts, info.engine) end
    return table.concat(parts, " ")
end

local function applyStyleToggle()
    if not USE_DRAWING then return end
    for _, e in pairs(tracked) do
        local useCorners = S.style == "corners"
        e.box.Visible = false
        if e.fill then e.fill.Visible = false end
        for _, l in ipairs(e.corners) do l.Visible = false end
    end
end

local renderConn = RunService.RenderStepped:Connect(function()
    local char = LP.Character
    local myPos = char and char:FindFirstChild("HumanoidRootPart")
                  and char.HumanoidRootPart.Position or nil

    -- nearest-N filter prep
    local visibleModels = {}
    if S.enabled then
        for model, e in pairs(tracked) do
            if model.Parent and S.tierFlags[e.tier] then
                local dist = myPos and (modelCenter(model) - myPos).Magnitude or 0
                if dist <= S.maxDist then
                    table.insert(visibleModels, { model = model, e = e, dist = dist })
                end
            end
        end
        if S.onlyNearest > 0 then
            table.sort(visibleModels, function(a, b) return a.dist < b.dist end)
            for i = S.onlyNearest + 1, #visibleModels do
                visibleModels[i] = nil
            end
        end
    end

    local shown = {}
    for _, item in ipairs(visibleModels) do shown[item.model] = item end

    for model, e in pairs(tracked) do
        local info = SlugIndex[e.slug]
        local item = shown[model]
        local visible = item ~= nil and model.Parent ~= nil

        if not visible then
            if USE_DRAWING then
                e.box.Visible = false; e.txt.Visible = false
                if e.fill then e.fill.Visible = false end
                for _, l in ipairs(e.corners) do l.Visible = false end
            else
                e.fb.sel.Transparency = 1; e.fb.bb.Enabled = false
            end
            continue
        end

        local alpha = 1
        if S.fade and S.maxDist > 0 then
            alpha = math.clamp(1 - (item.dist / S.maxDist), 0.15, 1)
        end

        local text  = buildLabelText(info, e.tier)
        if S.showDist then text = text .. " | " .. fmtDist(item.dist) end

        if USE_DRAWING then
            local x1, y1, x2, y2 = screenBounds(model)
            if not x1 then
                e.box.Visible = false; e.txt.Visible = false
                if e.fill then e.fill.Visible = false end
                for _, l in ipairs(e.corners) do l.Visible = false end
            else
                local col = e.color
                local transp = 1 - alpha

                if S.style == "box" then
                    e.box.Visible = true
                    e.box.From = Vector2.new(x1, y1)
                    e.box.To   = Vector2.new(x2, y2)
                    e.box.Color = col
                    e.box.Transparency = transp
                    for _, l in ipairs(e.corners) do l.Visible = false end
                    if e.fill then
                        e.fill.Visible = S.filled
                        if S.filled then
                            e.fill.From = Vector2.new(x1, y1)
                            e.fill.To   = Vector2.new(x2, y2)
                            e.fill.Color = col
                            e.fill.Transparency = math.max(0.75, transp)
                        end
                    end
                else -- corners
                    e.box.Visible = false
                    if e.fill then e.fill.Visible = false end
                    local w  = x2 - x1
                    local h  = y2 - y1
                    local cl = math.min(w, h) * 0.25
                    local seg = {
                        -- tl
                        { x1, y1, x1 + cl, y1 }, { x1, y1, x1, y1 + cl },
                        -- tr
                        { x2 - cl, y1, x2, y1 }, { x2, y1, x2, y1 + cl },
                        -- bl
                        { x1, y2, x1 + cl, y2 }, { x1, y2 - cl, x1, y2 },
                        -- br
                        { x2 - cl, y2, x2, y2 }, { x2, y2 - cl, x2, y2 },
                    }
                    for i, s in ipairs(seg) do
                        local l = e.corners[i]
                        l.Visible = true
                        l.From = Vector2.new(s[1], s[2])
                        l.To   = Vector2.new(s[3], s[4])
                        l.Color = col
                        l.Thickness = 1.5
                        l.Transparency = transp
                    end
                end

                e.txt.Visible = true
                e.txt.Text = text
                e.txt.Position = Vector2.new((x1 + x2) / 2, y1 - S.textSize - 2)
                e.txt.Size = S.textSize
                e.txt.Color = col
                e.txt.Transparency = transp
            end
        else
            e.fb.sel.Transparency = 1 - alpha
            e.fb.bb.Enabled = true
            e.fb.lbl.Text = text
            e.fb.lbl.TextSize = S.textSize
            e.fb.lbl.TextColor3 = e.color
            e.fb.bb.MaxDistance = S.maxDist
        end
    end
end)

-- ═══════════════════════════════════════════════════════════════════════
-- GUI
-- ═══════════════════════════════════════════════════════════════════════
local gui = Instance.new("ScreenGui")
gui.Name = "JMCarESP"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 100
gui.Parent = PG

local function corner(inst, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 6)
    c.Parent = inst
end

local function stroke(inst, col, th)
    local s = Instance.new("UIStroke")
    s.Color = col or Color3.fromRGB(60, 60, 70)
    s.Thickness = th or 1
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Parent = inst
end

local function pad(inst, n)
    local p = Instance.new("UIPadding")
    p.PaddingTop = UDim.new(0, n)
    p.PaddingBottom = UDim.new(0, n)
    p.PaddingLeft = UDim.new(0, n)
    p.PaddingRight = UDim.new(0, n)
    p.Parent = inst
end

local BG_DARK    = Color3.fromRGB(18, 18, 22)
local BG_MID     = Color3.fromRGB(28, 28, 34)
local BG_LIGHT   = Color3.fromRGB(38, 38, 46)
local TXT_MAIN   = Color3.fromRGB(230, 230, 235)
local TXT_DIM    = Color3.fromRGB(150, 150, 160)
local ACCENT     = Color3.fromRGB(120, 200, 255)

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.Size = UDim2.fromOffset(280, 480)
panel.Position = UDim2.fromOffset(20, 60)
panel.BackgroundColor3 = BG_DARK
panel.BackgroundTransparency = 0.05
panel.BorderSizePixel = 0
panel.Active = true
panel.ClipsDescendants = true
panel.Parent = gui
corner(panel, 10); stroke(panel, Color3.fromRGB(50, 50, 60), 1)

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 34)
header.BackgroundColor3 = BG_MID
header.BorderSizePixel = 0
header.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -70, 1, 0)
title.Position = UDim2.fromOffset(10, 0)
title.BackgroundTransparency = 1
title.Text = "Junk Mech · Car ESP"
title.TextColor3 = TXT_MAIN
title.TextSize = 13
title.Font = Enum.Font.Code
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = header

local toggleESP = Instance.new("TextButton")
toggleESP.Size = UDim2.fromOffset(56, 22)
toggleESP.Position = UDim2.new(1, -126, 0, 6)
toggleESP.BackgroundColor3 = Color3.fromRGB(50, 130, 80)
toggleESP.Text = "ON"
toggleESP.TextColor3 = Color3.new(1, 1, 1)
toggleESP.TextSize = 12
toggleESP.Font = Enum.Font.Code
toggleESP.BorderSizePixel = 0
toggleESP.AutoButtonColor = false
toggleESP.Parent = header
corner(toggleESP, 4)

local minimizeBtn = Instance.new("TextButton")
minimizeBtn.Size = UDim2.fromOffset(22, 22)
minimizeBtn.Position = UDim2.new(1, -62, 0, 6)
minimizeBtn.BackgroundColor3 = BG_LIGHT
minimizeBtn.Text = "–"
minimizeBtn.TextColor3 = TXT_MAIN
minimizeBtn.TextSize = 14
minimizeBtn.Font = Enum.Font.Code
minimizeBtn.BorderSizePixel = 0
minimizeBtn.Parent = header
corner(minimizeBtn, 4)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(22, 22)
closeBtn.Position = UDim2.new(1, -34, 0, 6)
closeBtn.BackgroundColor3 = Color3.fromRGB(120, 50, 50)
closeBtn.Text = "×"
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.TextSize = 14
closeBtn.Font = Enum.Font.Code
closeBtn.BorderSizePixel = 0
closeBtn.Parent = header
corner(closeBtn, 4)

local body = Instance.new("ScrollingFrame")
body.Size = UDim2.new(1, 0, 1, -34)
body.Position = UDim2.fromOffset(0, 34)
body.BackgroundTransparency = 1
body.BorderSizePixel = 0
body.ScrollBarThickness = 4
body.ScrollBarImageColor3 = ACCENT
body.CanvasSize = UDim2.new(0, 0, 0, 0)
body.AutomaticCanvasSize = Enum.AutomaticSize.Y
body.Parent = panel

local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 4)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Parent = body

local padB = Instance.new("UIPadding")
padB.PaddingTop = UDim.new(0, 8)
padB.PaddingLeft = UDim.new(0, 10)
padB.PaddingRight = UDim.new(0, 10)
padB.PaddingBottom = UDim.new(0, 8)
padB.Parent = body

-- ── widget helpers ──────────────────────────────────────────────────────
local function sectionLabel(text, order)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 0, 18)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = TXT_DIM
    lbl.TextSize = 11
    lbl.Font = Enum.Font.Code
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.LayoutOrder = order
    lbl.Parent = body
    return lbl
end

local function tierRow(order)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 28)
    row.BackgroundTransparency = 1
    row.LayoutOrder = order
    row.Parent = body

    local layout = Instance.new("UIListLayout")
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.Padding = UDim.new(0, 4)
    layout.Parent = row

    for tierId = 1, 5 do
        local b = Instance.new("TextButton")
        b.Size = UDim2.fromOffset(46, 26)
        b.BackgroundColor3 = TIER_COLOR[tierId]
        b.BackgroundTransparency = 0.7
        b.Text = "T" .. tierId
        b.TextColor3 = Color3.new(1, 1, 1)
        b.TextSize = 12
        b.Font = Enum.Font.Code
        b.BorderSizePixel = 0
        b.AutoButtonColor = false
        b.LayoutOrder = tierId
        b.Parent = row
        corner(b, 4)
        stroke(b, TIER_COLOR[tierId], 1)

        local function refresh()
            local on = S.tierFlags[tierId]
            b.BackgroundTransparency = on and 0.15 or 0.9
            b.TextColor3 = on and Color3.new(1, 1, 1) or TXT_DIM
        end
        refresh()

        b.MouseButton1Click:Connect(function()
            S.tierFlags[tierId] = not S.tierFlags[tierId]
            refresh()
        end)
    end
    return row
end

local function toggleRow(label, order, getter, setter)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 26)
    btn.BackgroundColor3 = BG_MID
    btn.Text = ""
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.LayoutOrder = order
    btn.Parent = body
    corner(btn, 4)

    local txt = Instance.new("TextLabel")
    txt.Size = UDim2.new(1, -10, 1, 0)
    txt.Position = UDim2.fromOffset(10, 0)
    txt.BackgroundTransparency = 1
    txt.Text = label
    txt.TextColor3 = TXT_MAIN
    txt.TextSize = 12
    txt.Font = Enum.Font.Code
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.Parent = btn

    local ind = Instance.new("Frame")
    ind.Size = UDim2.fromOffset(30, 16)
    ind.Position = UDim2.new(1, -40, 0.5, -8)
    ind.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
    ind.BorderSizePixel = 0
    ind.Parent = btn
    corner(ind, 8)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.fromOffset(12, 12)
    knob.Position = UDim2.fromOffset(2, 2)
    knob.BackgroundColor3 = Color3.new(1, 1, 1)
    knob.BorderSizePixel = 0
    knob.Parent = ind
    corner(knob, 6)

    local function refresh()
        local on = getter()
        ind.BackgroundColor3 = on and Color3.fromRGB(50, 130, 80) or Color3.fromRGB(60, 60, 70)
        TweenService:Create(knob, TweenInfo.new(0.12), {
            Position = on and UDim2.fromOffset(16, 2) or UDim2.fromOffset(2, 2)
        }):Play()
    end
    refresh()

    btn.MouseButton1Click:Connect(function()
        setter(not getter())
        refresh()
    end)
    return btn
end

local function sliderRow(label, order, min, max, getter, setter, isFloat)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 34)
    row.BackgroundColor3 = BG_MID
    row.BorderSizePixel = 0
    row.LayoutOrder = order
    row.Parent = body
    corner(row, 4)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -10, 0, 16)
    lbl.Position = UDim2.fromOffset(10, 1)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3 = TXT_MAIN
    lbl.TextSize = 11
    lbl.Font = Enum.Font.Code
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -20, 0, 4)
    track.Position = UDim2.new(0, 10, 1, -10)
    track.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
    track.BorderSizePixel = 0
    track.Parent = row
    corner(track, 2)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = ACCENT
    fill.BorderSizePixel = 0
    fill.Parent = track
    corner(fill, 2)

    local function refresh()
        local v = getter()
        local a = (v - min) / (max - min)
        fill.Size = UDim2.new(a, 0, 1, 0)
        lbl.Text = ("%s: %s"):format(label,
            isFloat and ("%.2f"):format(v) or tostring(v))
    end
    refresh()

    local dragging = false
    local function setFromX(x)
        local abs = track.AbsolutePosition.X
        local wid = track.AbsoluteSize.X
        local a = math.clamp((x - abs) / wid, 0, 1)
        local v = min + a * (max - min)
        if not isFloat then v = math.floor(v + 0.5) end
        setter(v)
        refresh()
    end

    track.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            setFromX(i.Position.X)
        end
    end)
    UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            setFromX(i.Position.X)
        end
    end)
    UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    return row
end

-- ── build panel ─────────────────────────────────────────────────────────
sectionLabel("TIERS", 1)
tierRow(2)

sectionLabel("FIELDS", 10)
toggleRow("Name",    11, function() return S.showName   end, function(v) S.showName   = v end)
toggleRow("Tier",    12, function() return S.showTier   end, function(v) S.showTier   = v end)
toggleRow("Price",   13, function() return S.showPrice  end, function(v) S.showPrice  = v end)
toggleRow("Distance",14, function() return S.showDist   end, function(v) S.showDist   = v end)
toggleRow("Engine",  15, function() return S.showEngine end, function(v) S.showEngine = v end)

sectionLabel("STYLE", 20)
toggleRow("Corners (vs box)", 21,
    function() return S.style == "corners" end,
    function(v) S.style = v and "corners" or "box" end)
toggleRow("Filled box", 22,
    function() return S.filled end,
    function(v) S.filled = v end)
toggleRow("Distance fade", 23,
    function() return S.fade end,
    function(v) S.fade = v end)

sectionLabel("RANGE", 30)
sliderRow("Max distance", 31, 50, 5000, function() return S.maxDist end, function(v) S.maxDist = v end, false)
sliderRow("Text size",    32, 8, 28,   function() return S.textSize end, function(v) S.textSize = v end, false)
sliderRow("Only nearest N", 33, 0, 20, function() return S.onlyNearest end, function(v) S.onlyNearest = v end, false)

sectionLabel("NEAREST CARS", 40)
local nearestFrame = Instance.new("Frame")
nearestFrame.Size = UDim2.new(1, 0, 0, 130)
nearestFrame.BackgroundColor3 = BG_MID
nearestFrame.BorderSizePixel = 0
nearestFrame.LayoutOrder = 41
nearestFrame.Parent = body
corner(nearestFrame, 4)
pad(nearestFrame, 6)

local nearestList = Instance.new("Frame")
nearestList.Size = UDim2.fromScale(1, 1)
nearestList.BackgroundTransparency = 1
nearestList.Parent = nearestFrame

local nlLayout = Instance.new("UIListLayout")
nlLayout.Padding = UDim.new(0, 2)
nlLayout.Parent = nearestList

local function setPanelState(open)
    local target = open and UDim2.fromOffset(280, 480) or UDim2.fromOffset(280, 34)
    panel:TweenSize(target, Enum.EasingDirection.Out, Enum.EasingStyle.Quad, 0.2, true)
    body.Visible = open
end

minimizeBtn.MouseButton1Click:Connect(function()
    setPanelState(not body.Visible)
end)

closeBtn.MouseButton1Click:Connect(function()
    gui.Enabled = false
end)

toggleESP.MouseButton1Click:Connect(function()
    S.enabled = not S.enabled
    toggleESP.Text = S.enabled and "ON" or "OFF"
    toggleESP.BackgroundColor3 = S.enabled and Color3.fromRGB(50, 130, 80)
                                 or Color3.fromRGB(120, 50, 50)
end)

-- drag panel by header
do
    local dragging, dragStart, startPos
    header.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true; dragStart = i.Position; startPos = panel.Position
        end
    end)
    UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - dragStart
            panel.Position = UDim2.fromOffset(
                math.max(0, startPos.X.Offset + d.X),
                math.max(0, startPos.Y.Offset + d.Y))
        end
    end)
    UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

-- nearest list refresher
task.spawn(function()
    local items = {}
    for i = 1, 5 do
        local f = Instance.new("TextLabel")
        f.Size = UDim2.new(1, 0, 0, 18)
        f.BackgroundTransparency = 1
        f.TextColor3 = TXT_MAIN
        f.TextSize = 11
        f.Font = Enum.Font.Code
        f.TextXAlignment = Enum.TextXAlignment.Left
        f.Text = ""
        f.Parent = nearestList
        items[i] = f
    end

    while true do
        task.wait(0.3)
        local char = LP.Character
        local myPos = char and char:FindFirstChild("HumanoidRootPart")
                      and char.HumanoidRootPart.Position

        if not myPos then
            for _, f in items do f.Text = "" end
        else
            local arr = {}
            for model, e in pairs(tracked) do
                if model.Parent and S.tierFlags[e.tier] then
                    local d = (modelCenter(model) - myPos).Magnitude
                    if d <= S.maxDist then
                        table.insert(arr, { name = SlugIndex[e.slug].name, tier = e.tier, d = d })
                    end
                end
            end
            table.sort(arr, function(a, b) return a.d < b.d end)
            for i = 1, 5 do
                local f = items[i]
                local a = arr[i]
                if a then
                    f.Text = ("T%d  %s  %s"):format(a.tier, a.name, fmtDist(a.d))
                    f.TextColor3 = TIER_COLOR[a.tier] or TXT_MAIN
                else
                    f.Text = ""
                end
            end
        end
    end
end)

-- panel toggle keybind
UIS.InputBegan:Connect(function(inp, gp)
    if gp then return end
    if inp.KeyCode == Enum.KeyCode.RightShift then
        gui.Enabled = not gui.Enabled
    elseif inp.KeyCode == Enum.KeyCode.Delete then
        S.enabled = not S.enabled
        toggleESP.Text = S.enabled and "ON" or "OFF"
        toggleESP.BackgroundColor3 = S.enabled and Color3.fromRGB(50, 130, 80)
                                     or Color3.fromRGB(120, 50, 50)
    end
end)

-- ═══════════════════════════════════════════════════════════════════════
-- public
-- ═══════════════════════════════════════════════════════════════════════
return {
    settings  = S,
    tracked   = tracked,
    gui       = gui,
    backend   = USE_DRAWING and "drawing" or "fallback",
    rescan    = fullRescan,
    setTier   = function(t, on) S.tierFlags[t] = on end,
    setMaxDist= function(d) S.maxDist = d end,
}
