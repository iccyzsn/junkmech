
--!nocheck
--=====================================================================
-- F-01 PoC — ProximityPromptTriggered remote abuse
-- PlaceId 70435795041539  ·  LocalScript / executor
-- ImGui-style panel: tag presets, prompt picker, spam, gate spoof,
-- hold trigger, recon. Direct Fire() bypasses the client listener.
--=====================================================================

local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local CollectionService  = game:GetService("CollectionService")
local UserInputService   = game:GetService("UserInputService")
local TweenService       = game:GetService("TweenService")
local HttpService        = game:GetService("HttpService")

local LP = Players.LocalPlayer

if _G.__F01 and typeof(_G.__F01) == "Instance" then
    pcall(function() _G.__F01:Destroy() end)
end

--=====================================================================
-- THEME
--=====================================================================
local T = {
    bg        = Color3.fromRGB( 16,  16,  18),
    bg2       = Color3.fromRGB( 24,  24,  28),
    bg3       = Color3.fromRGB( 34,  34,  40),
    bgHover   = Color3.fromRGB( 44,  44,  52),
    border    = Color3.fromRGB( 56,  56,  64),
    text      = Color3.fromRGB(228, 228, 232),
    dim       = Color3.fromRGB(138, 138, 148),
    accent    = Color3.fromRGB(232, 184,  92),
    accent2   = Color3.fromRGB(176, 138,  68),
    danger    = Color3.fromRGB(222,  92,  92),
    ok        = Color3.fromRGB(112, 202, 132),
    onAccent  = Color3.fromRGB( 24,  20,  12),
}
local FONT = Enum.Font.Code

--=====================================================================
-- HELPERS
--=====================================================================
local function mk(class, props, parent)
    local inst = Instance.new(class)
    for k, v in pairs(props) do
        if k ~= "Parent" then inst[k] = v end
    end
    if parent then inst.Parent = parent end
    return inst
end
local function stroke(parent, color, thickness)
    return mk("UIStroke", {
        Color = color or T.border,
        Thickness = thickness or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, parent)
end
local function hoverTween(btn, base, hover)
    btn.BackgroundColor3 = base
    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.08), { BackgroundColor3 = hover }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.08), { BackgroundColor3 = base }):Play()
    end)
end

--=====================================================================
-- STATE
--=====================================================================
local State = {
    tag       = "SellJunk",
    prompt    = nil,
    prompts   = {},
    filter    = "",
    spam      = false,
    interval  = 0.1,
}

--=====================================================================
-- GUI ROOT
--=====================================================================
local gui = mk("ScreenGui", {
    Name = "F01_GUI",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 999,
}, LP:WaitForChild("PlayerGui"))
_G.__F01 = gui

local WIN_W, WIN_H = 480, 560
local win = mk("Frame", {
    Size = UDim2.fromOffset(WIN_W, WIN_H),
    Position = UDim2.new(0.5, -WIN_W/2, 0.5, -WIN_H/2),
    BackgroundColor3 = T.bg2,
    BorderSizePixel = 0,
}, gui)
stroke(win, T.border, 1)

--=====================================================================
-- TITLEBAR
--=====================================================================
local bar = mk("Frame", {
    Size = UDim2.new(1, 0, 0, 34),
    BackgroundColor3 = T.bg3,
    BorderSizePixel = 0,
}, win)

mk("Frame", {  -- accent strip
    Size = UDim2.new(1, 0, 0, 2),
    BackgroundColor3 = T.accent,
    BorderSizePixel = 0,
}, bar)

mk("TextLabel", {
    Size = UDim2.new(1, -120, 1, 0),
    Position = UDim2.new(0, 12, 0, 2),
    BackgroundTransparency = 1,
    Font = FONT,
    TextSize = 13,
    TextColor3 = T.accent,
    TextXAlignment = Enum.TextXAlignment.Left,
    Text = "PROMPT EXPLOIT // F-01",
}, bar)
mk("TextLabel", {
    Size = UDim2.new(0, 100, 1, 0),
    Position = UDim2.new(1, -190, 0, 2),
    BackgroundTransparency = 1,
    Font = FONT,
    TextSize = 10,
    TextColor3 = T.dim,
    TextXAlignment = Enum.TextXAlignment.Right,
    Text = "JunkMechanics",
}, bar)

local collapseBtn = mk("TextButton", {
    Size = UDim2.new(0, 28, 1, 0),
    Position = UDim2.new(1, -60, 0, 2),
    BackgroundColor3 = T.bg3,
    BorderSizePixel = 0,
    Font = FONT,
    TextSize = 14,
    TextColor3 = T.dim,
    Text = "—",
    AutoButtonColor = false,
}, bar)
hoverTween(collapseBtn, T.bg3, T.bgHover)

local closeBtn = mk("TextButton", {
    Size = UDim2.new(0, 28, 1, 0),
    Position = UDim2.new(1, -28, 0, 2),
    BackgroundColor3 = T.bg3,
    BorderSizePixel = 0,
    Font = FONT,
    TextSize = 14,
    TextColor3 = T.danger,
    Text = "×",
    AutoButtonColor = false,
}, bar)
hoverTween(closeBtn, T.bg3, T.bgHover)

-- drag
local dragging, dragStart, startPos
bar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = input.Position
        startPos = win.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local d = input.Position - dragStart
        win.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + d.X,
            startPos.Y.Scale, startPos.Y.Offset + d.Y
        )
    end
end)

local collapsed, prevH = false, WIN_H
collapseBtn.MouseButton1Click:Connect(function()
    collapsed = not collapsed
    if collapsed then
        prevH = win.Size.Y.Offset
        win.Size = UDim2.fromOffset(WIN_W, 34)
    else
        win.Size = UDim2.fromOffset(WIN_W, prevH)
    end
    bar.Parent = win
end)
closeBtn.MouseButton1Click:Connect(function()
    gui:Destroy()
    _G.__F01 = nil
end)

--=====================================================================
-- BODY / TABS / CONTENT / CONSOLE / STATUS
--=====================================================================
local body = mk("Frame", {
    Size = UDim2.new(1, 0, 1, -34),
    Position = UDim2.new(0, 0, 0, 34),
    BackgroundColor3 = T.bg2,
    BorderSizePixel = 0,
}, win)

local tabBar = mk("Frame", {
    Size = UDim2.new(1, 0, 0, 30),
    BackgroundColor3 = T.bg,
    BorderSizePixel = 0,
}, body)

local content = mk("Frame", {
    Size = UDim2.new(1, 0, 1, -30 - 100 - 22),
    Position = UDim2.new(0, 0, 0, 30),
    BackgroundColor3 = T.bg2,
    BorderSizePixel = 0,
    ClipsDescendants = true,
}, body)

local console = mk("ScrollingFrame", {
    Size = UDim2.new(1, 0, 0, 100),
    Position = UDim2.new(0, 0, 1, -122),
    BackgroundColor3 = T.bg,
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = T.dim,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, body)
mk("UIPadding", {
    PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4),
    PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6),
}, console)
mk("UIListLayout", {
    Padding = UDim.new(0, 1),
    SortOrder = Enum.SortOrder.LayoutOrder,
}, console)

local status = mk("Frame", {
    Size = UDim2.new(1, 0, 0, 22),
    Position = UDim2.new(0, 0, 1, -22),
    BackgroundColor3 = T.bg3,
    BorderSizePixel = 0,
}, body)
local statusText = mk("TextLabel", {
    Size = UDim2.new(1, -8, 1, 0),
    Position = UDim2.new(0, 4, 0, 0),
    BackgroundTransparency = 1,
    Font = FONT, TextSize = 11, TextColor3 = T.dim,
    TextXAlignment = Enum.TextXAlignment.Left,
    Text = "READY",
}, status)

--=====================================================================
-- LOG
--=====================================================================
local function ts()
    return os.date("%H:%M:%S")
end
local function log(msg, color)
    local line = string.format("[%s] %s", ts(), msg)
    print("[F-01] " .. line)
    mk("TextLabel", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        Font = FONT,
        TextSize = 11,
        TextColor3 = color or T.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
        Text = line,
    }, console)
    -- trim to 150 lines
    local count = 0
    for _, c in ipairs(console:GetChildren()) do
        if c:IsA("TextLabel") then count += 1 end
    end
    if count > 150 then
        for _, c in ipairs(console:GetChildren()) do
            if c:IsA("TextLabel") then c:Destroy(); break end
        end
    end
    task.defer(function()
        console.CanvasPosition = Vector2.new(0, console.AbsoluteCanvasSize.Y)
    end)
end

--=====================================================================
-- WIDGET HELPERS
--=====================================================================
local function section(parent, title)
    local card = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = T.bg3,
        BorderSizePixel = 0,
    }, parent)
    mk("UIListLayout", {
        Padding = UDim.new(0, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, card)
    mk("UIPadding", {
        PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8),
        PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10),
    }, card)
    stroke(card, T.border, 1)
    mk("TextLabel", {
        Size = UDim2.new(1, 0, 0, 16),
        BackgroundTransparency = 1,
        Font = FONT, TextSize = 11, TextColor3 = T.accent,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = title,
    }, card)
    return card
end

local function label(parent, text, opts)
    opts = opts or {}
    return mk("TextLabel", {
        Size = UDim2.new(1, 0, 0, opts.height or 16),
        BackgroundTransparency = 1,
        Font = FONT,
        TextSize = opts.size or 12,
        TextColor3 = opts.color or T.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = opts.wrap or false,
        Text = text,
    }, parent)
end

local function button(parent, text, opts)
    opts = opts or {}
    local b = mk("TextButton", {
        Size = UDim2.new(opts.width or 1, 0, 0, opts.height or 26),
        BackgroundColor3 = opts.bg or T.bg2,
        BorderSizePixel = 0,
        Font = FONT,
        TextSize = opts.size or 12,
        TextColor3 = opts.color or T.text,
        Text = text,
        AutoButtonColor = false,
    }, parent)
    stroke(b, T.border, 1)
    hoverTween(b, opts.bg or T.bg2, opts.hover or T.bgHover)
    if opts.onClick then b.MouseButton1Click:Connect(opts.onClick) end
    return b
end

local function input(parent, text, opts)
    opts = opts or {}
    local box = mk("TextBox", {
        Size = UDim2.new(opts.width or 1, 0, 0, opts.height or 26),
        BackgroundColor3 = T.bg,
        BorderSizePixel = 0,
        Font = FONT,
        TextSize = opts.size or 12,
        TextColor3 = T.text,
        PlaceholderText = opts.placeholder or "",
        PlaceholderColor3 = T.dim,
        Text = text or "",
        ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, parent)
    mk("UIPadding", {
        PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8),
    }, box)
    local s = stroke(box, T.border, 1)
    box.Focused:Connect(function() s.Color = T.accent end)
    box.FocusLost:Connect(function() s.Color = T.border end)
    return box
end

local function toggle(parent, text, default, cb)
    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 24),
        BackgroundTransparency = 1,
    }, parent)
    mk("TextLabel", {
        Size = UDim2.new(1, -50, 1, 0),
        BackgroundTransparency = 1,
        Font = FONT, TextSize = 12, TextColor3 = T.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = text,
    }, row)
    local on = default
    local pill = mk("TextButton", {
        Size = UDim2.fromOffset(38, 18),
        Position = UDim2.new(1, -38, 0.5, -9),
        BackgroundColor3 = on and T.accent or T.bg3,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
    }, row)
    mk("UICorner", { CornerRadius = UDim.new(0, 9) }, pill)
    stroke(pill, T.border, 1)
    local knob = mk("Frame", {
        Size = UDim2.fromOffset(14, 14),
        Position = on and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7),
        BackgroundColor3 = T.text,
        BorderSizePixel = 0,
    }, pill)
    mk("UICorner", { CornerRadius = UDim.new(0, 7) }, knob)
    pill.MouseButton1Click:Connect(function()
        on = not on
        TweenService:Create(pill, TweenInfo.new(0.15), {
            BackgroundColor3 = on and T.accent or T.bg3,
        }):Play()
        TweenService:Create(knob, TweenInfo.new(0.15), {
            Position = on and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7),
        }):Play()
        if cb then cb(on) end
    end)
    return { row = row, get = function() return on end }
end

--=====================================================================
-- NET RESOLUTION + FIRE
--=====================================================================
local Net = nil
local function resolveNet()
    local shared = ReplicatedStorage:FindFirstChild("Shared")
    local net = shared and shared:FindFirstChild("Net")
    if net then
        local ok, lib = pcall(require, net)
        if ok and lib and lib.ProximityPromptTriggered then
            return lib, "Shared.Net"
        end
    end
    local re = ReplicatedStorage:FindFirstChild("ProximityPromptTriggered", true)
    if re and re:IsA("RemoteEvent") then
        return { ProximityPromptTriggered = re }, "RemoteEvent"
    end
    return nil, nil
end

local function pickPrompt()
    if State.prompt and State.prompt.Parent then return State.prompt end
    if State.prompts[1] then return State.prompts[1] end
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("ProximityPrompt") then return d end
    end
    return nil
end

local function doFire()
    if not Net then
        local lib, src = resolveNet()
        if not lib then
            log("Net.ProximityPromptTriggered could not be resolved", T.danger)
            return
        end
        Net = lib
        log("bound: " .. src, T.ok)
    end
    if not State.tag or State.tag == "" then
        log("no tag set", T.danger); return
    end
    local prompt = pickPrompt()
    if not prompt then
        log("no prompt available — scan workspace first", T.danger); return
    end
    local ok, err = pcall(function()
        Net.ProximityPromptTriggered:Fire(State.tag, prompt)
    end)
    if ok then
        log(("FIRE  tag=%s  prompt=%s"):format(State.tag, prompt.Name), T.ok)
        statusText.Text = ("LAST FIRE %s  tag=%s"):format(ts(), State.tag)
    else
        log("fire failed: " .. tostring(err), T.danger)
    end
end

local spamThread
local function startSpam()
    if spamThread then task.cancel(spamThread) end
    spamThread = task.spawn(function()
        while State.spam do
            doFire()
            task.wait(State.interval)
        end
        spamThread = nil
    end)
end

--=====================================================================
-- REMOTE TAB
--=====================================================================
local function buildRemoteTab(root)
    local scroll = mk("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = T.dim,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
    }, root)
    mk("UIListLayout", {
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, scroll)
    mk("UIPadding", {
        PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10),
        PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
    }, scroll)

    -- TAG
    local tagCard = section(scroll, "TAG")
    local tagBox = input(tagCard, State.tag, { placeholder = "tag string" })
    tagBox:GetPropertyChangedSignal("Text"):Connect(function()
        State.tag = tagBox.Text
    end)

    label(tagCard, "PRESETS — first 5 assumed server-facing; last 4 locally-handled",
        { size = 10, color = T.dim, height = 14 })

    local presetHolder = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
    }, tagCard)
    mk("UIGridLayout", {
        CellSize = UDim2.new(0, 84, 0, 24),
        CellPadding = UDim2.new(0, 4, 0, 4),
        FillDirection = Enum.FillDirection.Horizontal,
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, presetHolder)

    local presets = { "SellJunk", "BuyItem", "Repair", "Upgrade", "Use",
                      "ExitGarage", "GaragePC", "OPEN_UI", "TradingHub" }
    for i, tag in ipairs(presets) do
        local b = mk("TextButton", {
            Size = UDim2.new(0, 84, 0, 24),
            BackgroundColor3 = T.bg2,
            BorderSizePixel = 0,
            Font = FONT, TextSize = 11, TextColor3 = T.text,
            Text = tag, AutoButtonColor = false,
            LayoutOrder = i,
        }, presetHolder)
        stroke(b, T.border, 1)
        hoverTween(b, T.bg2, T.bgHover)
        b.MouseButton1Click:Connect(function()
            tagBox.Text = tag
            State.tag = tag
            log("tag = " .. tag)
        end)
    end

    -- PROMPT
    local promptCard = section(scroll, "PROMPT")
    local selectedLabel = label(promptCard,
        State.prompt and ("SELECTED: " .. State.prompt.Name) or "SELECTED: — none —",
        { size = 11, color = T.dim })

    local filterBox = input(promptCard, State.filter, { placeholder = "filter prompts", height = 24 })

    local list = mk("ScrollingFrame", {
        Size = UDim2.new(1, 0, 0, 120),
        BackgroundColor3 = T.bg,
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = T.dim,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, promptCard)
    mk("UIListLayout", { Padding = UDim.new(0, 1), SortOrder = Enum.SortOrder.LayoutOrder }, list)
    mk("UIPadding", {
        PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2),
        PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2),
    }, list)
    stroke(list, T.border, 1)

    local function refreshList()
        for _, c in ipairs(list:GetChildren()) do
            if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end
        end
        local q = string.lower(State.filter or "")
        local shown = 0
        for _, p in ipairs(State.prompts) do
            local path = p:GetFullName()
            if q == "" or string.find(string.lower(path), q, 1, true) then
                local sel = (p == State.prompt)
                local row = mk("TextButton", {
                    Size = UDim2.new(1, 0, 0, 20),
                    BackgroundColor3 = sel and T.bg3 or T.bg,
                    BorderSizePixel = 0,
                    Font = FONT, TextSize = 11,
                    TextColor3 = sel and T.accent or T.text,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    Text = "  " .. path,
                    AutoButtonColor = false,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                }, list)
                row.MouseButton1Click:Connect(function()
                    State.prompt = p
                    selectedLabel.Text = "SELECTED: " .. p.Name
                    refreshList()
                end)
                shown += 1
                if shown >= 300 then break end
            end
        end
        if shown == 0 then
            mk("TextLabel", {
                Size = UDim2.new(1, 0, 0, 20),
                BackgroundTransparency = 1,
                Font = FONT, TextSize = 11, TextColor3 = T.dim,
                Text = "  no matches",
            }, list)
        end
    end

    filterBox:GetPropertyChangedSignal("Text"):Connect(function()
        State.filter = filterBox.Text
        refreshList()
    end)

    button(promptCard, "SCAN WORKSPACE FOR PROMPTS", {
        onClick = function()
            log("scanning workspace...")
            task.spawn(function()
                local found = {}
                for _, d in ipairs(workspace:GetDescendants()) do
                    if d:IsA("ProximityPrompt") then
                        table.insert(found, d)
                    end
                end
                table.sort(found, function(a, b) return a:GetFullName() < b:GetFullName() end)
                State.prompts = found
                log(("found %d prompts"):format(#found), T.ok)
                refreshList()
            end)
        end,
    })

    -- FIRE
    local fireCard = section(scroll, "EXECUTE")
    local fireBtn = button(fireCard, "FIRE  →  net.ProximityPromptTriggered:Fire(tag, prompt)", {
        height = 34,
        bg = T.accent2,
        hover = T.accent,
        color = T.onAccent,
        onClick = function() doFire() end,
    })
    fireBtn.TextSize = 12

    local spamToggle = toggle(fireCard, "SPAM LOOP", State.spam, function(on)
        State.spam = on
        if on then startSpam() end
    end)

    local intRow = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 26),
        BackgroundTransparency = 1,
    }, fireCard)
    mk("TextLabel", {
        Size = UDim2.new(0, 120, 1, 0),
        BackgroundTransparency = 1,
        Font = FONT, TextSize = 11, TextColor3 = T.dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        Text = "INTERVAL (s)",
    }, intRow)
    local intBox = mk("TextBox", {
        Size = UDim2.new(0, 90, 0, 22),
        Position = UDim2.new(0, 120, 0.5, -11),
        BackgroundColor3 = T.bg,
        BorderSizePixel = 0,
        Font = FONT, TextSize = 12, TextColor3 = T.text,
        Text = tostring(State.interval),
        ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, intRow)
    mk("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, intBox)
    stroke(intBox, T.border, 1)
    intBox:GetPropertyChangedSignal("Text"):Connect(function()
        local n = tonumber(intBox.Text)
        if n and n >= 0.02 then State.interval = n end
    end)

    refreshList()
end

--=====================================================================
-- GATE TAB
--=====================================================================
local function buildGateTab(root)
    local scroll = mk("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = T.dim,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
    }, root)
    mk("UIListLayout", {
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, scroll)
    mk("UIPadding", {
        PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10),
        PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
    }, scroll)

    local card = section(scroll, "RANK SPOOF (F-04)")
    label(card, "LocalPlayer:SetAttribute('Rank', N). Cosmetic client gate — server Cmdr Permission is the real boundary.",
        { size = 11, color = T.dim, wrap = true, height = 32 })
    local rankBox = input(card, "99", { placeholder = "rank value" })
    button(card, "SET RANK", { onClick = function()
        local n = tonumber(rankBox.Text) or 99
        LP:SetAttribute("Rank", n)
        log(("set LocalPlayer.Rank = %d"):format(n), T.ok)
    end })

    local card2 = section(scroll, "DENY / DESTROY CLEAR (F-05)")
    label(card2, "Removes DenyPrompt_* / DestroyPrompt_* local attributes; re-enables all replicated prompts.",
        { size = 11, color = T.dim, wrap = true, height = 32 })
    button(card2, "CLEAR DENY / DESTROY ATTRS", { onClick = function()
        local n = 0
        for k, _ in pairs(LP:GetAttributes()) do
            if string.sub(k, 1, 11) == "DenyPrompt_" or string.sub(k, 1, 14) == "DestroyPrompt_" then
                LP:SetAttribute(k, nil)
                n += 1
            end
        end
        log(("cleared %d attributes"):format(n), T.ok)
    end })
    button(card2, "RE-ENABLE ALL PROMPTS", { onClick = function()
        local n = 0
        for _, d in ipairs(workspace:GetDescendants()) do
            if d:IsA("ProximityPrompt") and not d.Enabled then
                pcall(function() d.Enabled = true; n += 1 end)
            end
        end
        log(("enabled %d prompts"):format(n), T.ok)
    end })

    local card3 = section(scroll, "HOLD TRIGGER (F-06)")
    label(card3, "InputHoldBegin/End on selected prompt. Skips engine MaxActivationDistance UI gate.",
        { size = 11, color = T.dim, wrap = true, height = 32 })
    button(card3, "HOLD SELECTED PROMPT", { onClick = function()
        local p = State.prompt
        if not p then log("no prompt selected", T.danger); return end
        local ok, err = pcall(function()
            p:InputHoldBegin()
            task.wait((p.HoldDuration or 0) + 0.05)
            p:InputHoldEnd()
        end)
        if ok then log("hold fired on " .. p.Name, T.ok)
        else log("hold failed: " .. tostring(err), T.danger) end
    end })

    local card4 = section(scroll, "AUTO CHAIN")
    button(card4, "RANK 99 + CLEAR ATTRS + FIRE", {
        height = 32,
        bg = T.accent2,
        hover = T.accent,
        color = T.onAccent,
        onClick = function()
            LP:SetAttribute("Rank", 99)
            for k, _ in pairs(LP:GetAttributes()) do
                if string.sub(k, 1, 11) == "DenyPrompt_" or string.sub(k, 1, 14) == "DestroyPrompt_" then
                    LP:SetAttribute(k, nil)
                end
            end
            doFire()
        end,
    })
end

--=====================================================================
-- RECON TAB
--=====================================================================
local function buildReconTab(root)
    local scroll = mk("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = T.dim,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
    }, root)
    mk("UIListLayout", {
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, scroll)
    mk("UIPadding", {
        PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10),
        PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
    }, scroll)

    local card = section(scroll, "LOCAL TAGS (client listener short-circuits these)")
    label(card, "ExitGarage · GaragePC · OPEN_UI · TradingHub",
        { size = 12, color = T.accent })
    label(card, "Direct Fire() bypasses the client listener. All tags reach the server this way.",
        { size = 11, color = T.dim, wrap = true, height = 32 })

    local card2 = section(scroll, "TAG INVENTORY")
    label(card2, "Every tag on any prompt is a candidate for a server-facing dispatch key.",
        { size = 11, color = T.dim, wrap = true, height = 32 })
    button(card2, "SCAN ALL PROMPT TAGS", { onClick = function()
        local counts = {}
        for _, d in ipairs(workspace:GetDescendants()) do
            if d:IsA("ProximityPrompt") then
                for _, t in ipairs(CollectionService:GetTags(d)) do
                    counts[t] = (counts[t] or 0) + 1
                end
            end
        end
        local arr = {}
        for t, n in pairs(counts) do table.insert(arr, ("%s(%d)"):format(t, n)) end
        table.sort(arr)
        log(#arr > 0 and ("tags: " .. table.concat(arr, "  ")) or "tags: (none)", T.ok)
    end })

    local card3 = section(scroll, "RECON DUMP")
    button(card3, "PRINT RECON JSON", { onClick = function()
        local recon = {
            placeId = game.PlaceId,
            netRemoteKey = "ProximityPromptTriggered",
            netLibraryPath = "ReplicatedStorage.Shared.Net",
            locallyHandledTags = { "ExitGarage", "GaragePC", "OPEN_UI", "TradingHub" },
            cmdrActivationKeys = { "F2", "Quote" },
            cmdrPlaceName = "JUNK",
            promptCount = #State.prompts,
        }
        log("RECON: " .. HttpService:JSONEncode(recon))
    end })
    button(card3, "OPEN CMDR CONSOLE (F2)", { onClick = function()
        local CmdrClient = ReplicatedStorage:FindFirstChild("CmdrClient")
        if not CmdrClient then log("CmdrClient not found", T.danger); return end
        local ok, cmdr = pcall(require, CmdrClient)
        if not ok or not cmdr then log("require(CmdrClient) failed", T.danger); return end
        pcall(function() cmdr:SetEnabled(true) end)
        pcall(function() cmdr:Toggle() end)
        log("Cmdr console toggled", T.ok)
    end })
end

--=====================================================================
-- TAB SYSTEM
--=====================================================================
local tabDefs = {
    { name = "REMOTE", build = buildRemoteTab },
    { name = "GATE",   build = buildGateTab   },
    { name = "RECON",  build = buildReconTab  },
}
local tabFrames, tabButtons = {}, {}
local currentTab = nil

local function selectTab(idx)
    if currentTab == idx then return end
    for i, f in ipairs(tabFrames) do
        f.Visible = (i == idx)
        local active = (i == idx)
        tabButtons[i].TextColor3 = active and T.accent or T.dim
        tabButtons[i].BackgroundColor3 = active and T.bg3 or T.bg
        tabButtons[i].Text = active and ("[" .. tabDefs[i].name .. "]") or tabDefs[i].name
    end
    currentTab = idx
end

for i, def in ipairs(tabDefs) do
    local frame = mk("Frame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Visible = false,
    }, content)
    table.insert(tabFrames, frame)
    def.build(frame)

    local btn = mk("TextButton", {
        Size = UDim2.new(0, 96, 1, 0),
        Position = UDim2.new(0, (i - 1) * 96, 0, 0),
        BackgroundColor3 = T.bg,
        BorderSizePixel = 0,
        Font = FONT,
        TextSize = 11,
        TextColor3 = T.dim,
        Text = def.name,
        AutoButtonColor = false,
    }, tabBar)
    table.insert(tabButtons, btn)
    local idx = i
    btn.MouseButton1Click:Connect(function() selectTab(idx) end)
end

selectTab(1)

--=====================================================================
-- BOOT
--=====================================================================
log("F-01 PoC ready · place=" .. tostring(game.PlaceId), T.ok)
log("bypass: direct Fire() skips the client listener · all tags reach the server")

task.spawn(function()
    local lib, src = resolveNet()
    if lib then
        Net = lib
        log("bound: " .. src, T.ok)
    else
        log("Net not resolved yet — will retry on first fire", T.dim)
    end
end)

task.spawn(function()
    local n = 0
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("ProximityPrompt") then n += 1 end
    end
    log(("workspace: %d prompts present (scan tab to populate picker)"):format(n), T.dim)
end)
