-- ============================================================
-- Junk Mechanics — unified loader (cheat + prompt exploit)
-- language: Lua 5.1 / Luau, target: Roblox client (executor)
-- panel: F-01 ImGui-style, tabs MAIN / PROMPTS / GATE / RECON
-- bind: F1 toggle panel · F fly · T tp-cursor
-- ============================================================

-- re-execute guard
if getgenv and type(getgenv().JM_CHEAT) == "table" and type(getgenv().JM_CHEAT.Destroy) == "function" then
    pcall(getgenv().JM_CHEAT.Destroy)
end

-- ============================================================
-- SERVICES
-- ============================================================
local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local CollectionService  = game:GetService("CollectionService")
local UserInputService   = game:GetService("UserInputService")
local TweenService       = game:GetService("TweenService")
local RunService         = game:GetService("RunService")
local HttpService        = game:GetService("HttpService")
local Workspace          = game:GetService("Workspace")

local LP = Players.LocalPlayer

-- ============================================================
-- THEME
-- ============================================================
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

-- ============================================================
-- GUI HELPERS
-- ============================================================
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

-- ============================================================
-- STATE
-- ============================================================
local CFG = {
    bind_toggle_ui   = Enum.KeyCode.F1,
    bind_fly         = Enum.KeyCode.F,
    bind_tp_cursor   = Enum.KeyCode.T,
    esp_interval     = 0.35,
    sound_interval   = 0.75,
    noclip_interval  = 0.05,
    prompt_interval  = 0.20,
    speed_value      = 60,
    jump_value       = 120,
    fly_speed        = 120,
    sound_rolloff    = 5000,
    v12_asset        = "rbxassetid://108477032280162",
}

local S = {
    -- feature toggles
    esp_on = false, noclip_on = false, fly_on = false,
    freecam_on = false, sound_on = false, swap_engine = false,
    auto_prompt = false, ui_visible = true,
    -- prompt exploit state
    tag = "SellJunk", prompt = nil, prompts = {}, filter = "",
    spam = false, spam_interval = 0.1, spam_thread = nil,
    -- internals
    conns = {}, loop_handles = {},
    highlights = setmetatable({}, { __mode = "k" }),
    billboards = setmetatable({}, { __mode = "k" }),
    fly_bv = nil, fly_bg = nil,
    freecam_cam = nil, freecam_conn = nil,
    gui = nil, net = nil, ui_ctrl = nil, garage_const = nil,
}
local Net  = nil
local UIController = nil
local GarageConst  = nil

local function track(conn)
    table.insert(S.conns, conn)
    return conn
end

-- ============================================================
-- MODULE RESOLUTION
-- ============================================================
local function get_child(root, ...)
    local cur = root
    for i = 1, select("#", ...) do
        if not cur then return nil end
        cur = cur:FindFirstChild((select(i, ...)))
    end
    return cur
end

local function resolve_net()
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

local function resolve_ui_controller()
    local ctrl = get_child(ReplicatedStorage, "Client", "Controllers", "Gameplay", "UIController")
    if ctrl then
        local ok, mod = pcall(require, ctrl)
        if ok then return mod end
    end
    return nil
end

local function resolve_garage_constants()
    local c = get_child(ReplicatedStorage, "Shared", "Data", "Garages", "Constants")
    if c then
        local ok, mod = pcall(require, c)
        if ok then return mod end
    end
    return nil
end

local function refresh_modules()
    if not Net then
        local lib, src = resolve_net()
        if lib then Net = lib; if S.log then S.log("bound: " .. tostring(src), T.ok) end end
    end
    UIController = UIController or resolve_ui_controller()
    GarageConst  = GarageConst  or resolve_garage_constants()
end

-- ============================================================
-- CHARACTER HELPERS
-- ============================================================
local function get_char()
    return LP.Character or LP.CharacterAdded:Wait()
end
local function get_hrp()
    local c = get_char(); return c and c:FindFirstChild("HumanoidRootPart")
end
local function get_humanoid()
    local c = get_char(); return c and c:FindFirstChildOfClass("Humanoid")
end

-- ============================================================
-- ESP
-- ============================================================
local ESP_COLOR_PLAYER = Color3.fromRGB(255, 80, 80)
local ESP_COLOR_SELF   = Color3.fromRGB(80, 200, 255)
local ESP_COLOR_VEH    = Color3.fromRGB(255, 200, 80)

local function clear_esp_for(inst)
    local hl = S.highlights[inst]; if hl then pcall(function() hl:Destroy() end); S.highlights[inst] = nil end
    local bb = S.billboards[inst]; if bb then pcall(function() bb:Destroy() end); S.billboards[inst] = nil end
end

local function add_esp(inst, color, label)
    if not inst or not inst.Parent or S.highlights[inst] then return end
    local hl = Instance.new("Highlight")
    hl.Name = "JM_ESP"; hl.FillColor = color; hl.FillTransparency = 0.55
    hl.OutlineColor = color; hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Adornee = inst; hl.Parent = inst
    S.highlights[inst] = hl
    if label and inst:IsA("Model") then
        local head = inst:FindFirstChild("Head") or inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
        if head then
            local bb = Instance.new("BillboardGui")
            bb.Name = "JM_ESP_NAME"; bb.Adornee = head
            bb.Size = UDim2.new(0, 200, 0, 32)
            bb.StudsOffset = Vector3.new(0, 3, 0)
            bb.AlwaysOnTop = true; bb.Parent = head
            local tl = Instance.new("TextLabel")
            tl.BackgroundTransparency = 1; tl.Size = UDim2.fromScale(1, 1)
            tl.Font = Enum.Font.GothamBold; tl.TextSize = 14
            tl.TextColor3 = color; tl.TextStrokeTransparency = 0.4
            tl.Text = label; tl.Parent = bb
            S.billboards[inst] = bb
        end
    end
end

local function is_vehicle(model)
    if not model:IsA("Model") then return false end
    for _, d in model:GetDescendants() do
        if d:IsA("VehicleSeat") or d:IsA("Wheel") then return true end
    end
    return false
end

local function tick_esp()
    local seen = {}
    for _, plr in Players:GetPlayers() do
        local c = plr.Character
        if c and S.esp_on then
            add_esp(c, plr == LP and ESP_COLOR_SELF or ESP_COLOR_PLAYER,
                plr == LP and (plr.Name .. " (you)") or plr.Name)
            seen[c] = true
        end
    end
    if S.esp_on then
        for _, d in Workspace:GetDescendants() do
            if d:IsA("Model") and is_vehicle(d) and not seen[d] then
                add_esp(d, ESP_COLOR_VEH, d.Name ~= "" and d.Name or nil); seen[d] = true
            end
        end
    end
    for inst in S.highlights do
        if not seen[inst] or not inst.Parent then clear_esp_for(inst) end
    end
end

-- ============================================================
-- TELEPORT
-- ============================================================
local function tp_to_cframe(cf)
    local hrp = get_hrp(); if hrp then hrp.CFrame = cf end
end
local function tp_to_player(name)
    for _, plr in Players:GetPlayers() do
        if plr ~= LP and plr.Name:lower():find(name:lower(), 1, true) then
            local thrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            if thrp then tp_to_cframe(thrp.CFrame * CFrame.new(0, 3, 0)); return true end
        end
    end
    return false
end
local function tp_to_cursor()
    local cam = Workspace.CurrentCamera; if not cam then return end
    local ray = cam:ViewportPointToRay(cam.ViewportSize.X/2, cam.ViewportSize.Y/2)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { LP.Character }
    local hit = Workspace:Raycast(ray.Origin, ray.Direction * 2000, params)
    if hit then
        local hrp = get_hrp()
        if hrp then hrp.CFrame = CFrame.new(hit.Position + Vector3.new(0, 4, 0)) end
    end
end

-- ============================================================
-- UI OPENERS
-- ============================================================
local function open_ui_frame(frame_name, prompt)
    refresh_modules()
    if not UIController then return false end
    local ok, frame = pcall(function() return UIController:Get(frame_name) end)
    if ok and frame then
        if prompt and frame.OpenFromPrompt then pcall(function() frame:OpenFromPrompt(prompt) end); return true end
        if frame.Show then pcall(function() frame:Show() end); return true end
        if frame.Toggle then pcall(function() frame:Toggle() end); return true end
    end
    pcall(function() UIController:Toggle(frame_name) end)
    return true
end
local function open_garage_pc()
    refresh_modules()
    local fname = GarageConst and GarageConst.PC and GarageConst.PC.FrameName or "Garage PC"
    return open_ui_frame(fname)
end
local function open_marketplace() return open_ui_frame("Marketplace") end
local function open_teleport()   return open_ui_frame("Teleport") end

-- ============================================================
-- PROMPT FIRE
-- ============================================================
local function force_prompt(prompt)
    if not prompt or not prompt:IsA("ProximityPrompt") then return false end
    pcall(function() prompt.Enabled = true end)
    pcall(function()
        prompt:InputHoldBegin()
        task.wait(math.max(0.05, prompt.HoldDuration or 0))
        prompt:InputHoldEnd()
    end)
    return true
end

local function fire_prompt_tag(tag)
    refresh_modules()
    local fired = 0
    for _, prompt in CollectionService:GetTagged(tag) do
        if prompt:IsA("ProximityPrompt") then
            if Net and Net.ProximityPromptTriggered then
                pcall(function() Net.ProximityPromptTriggered:Fire(tag, prompt) end)
            end
            force_prompt(prompt); fired = fired + 1
        end
    end
    for _, prompt in Workspace:GetDescendants() do
        if prompt:IsA("ProximityPrompt") then
            local tags = CollectionService:GetTags(prompt.Parent)
            for _, t in tags do
                if t == tag then
                    if Net and Net.ProximityPromptTriggered then
                        pcall(function() Net.ProximityPromptTriggered:Fire(tag, prompt) end)
                    end
                    force_prompt(prompt); fired = fired + 1; break
                end
            end
        end
    end
    return fired
end

local function fire_nearest_prompt()
    local hrp = get_hrp(); if not hrp then return 0 end
    local origin = hrp.Position
    local best, best_d = nil, math.huge
    for _, prompt in Workspace:GetDescendants() do
        if prompt:IsA("ProximityPrompt") and prompt.Parent and prompt.Parent:IsA("BasePart") then
            local d = (prompt.Parent.Position - origin).Magnitude
            if d < best_d and d < 40 then best_d = d; best = prompt end
        end
    end
    if best then force_prompt(best); return 1 end
    return 0
end

local function pick_prompt()
    if S.prompt and S.prompt.Parent then return S.prompt end
    if S.prompts[1] then return S.prompts[1] end
    for _, d in Workspace:GetDescendants() do
        if d:IsA("ProximityPrompt") then return d end
    end
    return nil
end

local function do_fire()
    if not Net then
        local lib, src = resolve_net()
        if not lib then
            if S.log then S.log("Net.ProximityPromptTriggered could not be resolved", T.danger) end
            return false
        end
        Net = lib
        if S.log then S.log("bound: " .. src, T.ok) end
    end
    if not S.tag or S.tag == "" then
        if S.log then S.log("no tag set", T.danger) end
        return false
    end
    local p = pick_prompt()
    if not p then
        if S.log then S.log("no prompt available — scan first", T.danger) end
        return false
    end
    local ok, err = pcall(function() Net.ProximityPromptTriggered:Fire(S.tag, p) end)
    if ok then
        if S.log then S.log(("FIRE  tag=%s  prompt=%s"):format(S.tag, p.Name), T.ok) end
        return true
    else
        if S.log then S.log("fire failed: " .. tostring(err), T.danger) end
        return false
    end
end

local function start_spam()
    if S.spam_thread then task.cancel(S.spam_thread); S.spam_thread = nil end
    S.spam_thread = task.spawn(function()
        while S.spam do
            do_fire()
            task.wait(S.spam_interval)
        end
        S.spam_thread = nil
    end)
end

-- ============================================================
-- RANK SPOOF / GATE
-- ============================================================
local function spoof_rank(n)
    pcall(function() LP:SetAttribute("Rank", n or 1) end)
end
local function clear_rank()
    pcall(function() LP:SetAttribute("Rank", 0) end)
end
local function clear_deny_destroy()
    local n = 0
    for k in pairs(LP:GetAttributes()) do
        if string.sub(k, 1, 11) == "DenyPrompt_" or string.sub(k, 1, 14) == "DestroyPrompt_" then
            LP:SetAttribute(k, nil); n += 1
        end
    end
    return n
end
local function re_enable_prompts()
    local n = 0
    for _, d in Workspace:GetDescendants() do
        if d:IsA("ProximityPrompt") and not d.Enabled then
            pcall(function() d.Enabled = true; n += 1 end)
        end
    end
    return n
end

-- ============================================================
-- SOUND
-- ============================================================
local function tick_sound()
    for _, s in Workspace:GetDescendants() do
        if s:IsA("Sound") then
            pcall(function()
                s.RollOffMaxDistance = CFG.sound_rolloff
                s.RollOffMinDistance = math.max(s.RollOffMinDistance or 10, CFG.sound_rolloff)
                if s.Volume < 1 then s.Volume = 1 end
            end)
        end
    end
    if S.swap_engine then
        for _, s in Workspace:GetDescendants() do
            if s:IsA("Sound") then
                local id = s.SoundId or ""
                if id:find("98705130137543") or id:find("136831133413695")
                    or id:find("74219662049137") or id:find("74881250012074") then
                    pcall(function()
                        s.SoundId = CFG.v12_asset
                        s.Volume = 6.4
                    end)
                end
            end
        end
    end
end

-- ============================================================
-- CHARACTER MODS
-- ============================================================
local function apply_speed_jump()
    local hum = get_humanoid()
    if hum then
        hum.WalkSpeed = CFG.speed_value
        hum.JumpPower = CFG.jump_value
        hum.UseJumpPower = true
    end
end
local function noclip_tick()
    local c = LP.Character; if not c then return end
    for _, d in c:GetDescendants() do
        if d:IsA("BasePart") and d.CanCollide then d.CanCollide = false end
    end
end
local function un_noclip()
    local c = LP.Character; if not c then return end
    for _, d in c:GetDescendants() do
        if d:IsA("BasePart") and not d.CanCollide then d.CanCollide = true end
    end
end

-- ============================================================
-- FLY
-- ============================================================
local function fly_on()
    local hrp = get_hrp(); if not hrp then return end
    S.fly_bv = Instance.new("BodyVelocity")
    S.fly_bv.Name = "JM_FLY_V"; S.fly_bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
    S.fly_bv.Velocity = Vector3.zero; S.fly_bv.Parent = hrp
    S.fly_bg = Instance.new("BodyGyro")
    S.fly_bg.Name = "JM_FLY_G"; S.fly_bg.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
    S.fly_bg.P = 9e4; S.fly_bg.D = 1e3
    S.fly_bg.CFrame = hrp.CFrame; S.fly_bg.Parent = hrp
end
local function fly_off()
    if S.fly_bv then pcall(function() S.fly_bv:Destroy() end); S.fly_bv = nil end
    if S.fly_bg then pcall(function() S.fly_bg:Destroy() end); S.fly_bg = nil end
end
local function fly_tick()
    if not S.fly_on then return end
    local hrp = get_hrp(); if not hrp then return end
    if not S.fly_bv or not S.fly_bv.Parent then fly_on() end
    local cam = Workspace.CurrentCamera; if not cam then return end
    local dir = Vector3.zero
    if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir += cam.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir -= cam.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir -= cam.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir += cam.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.new(0,1,0) end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then dir -= Vector3.new(0,1,0) end
    if S.fly_bv then
        S.fly_bv.Velocity = (dir.Magnitude > 0 and dir.Unit or Vector3.zero) * CFG.fly_speed
    end
    if S.fly_bg then S.fly_bg.CFrame = cam.CFrame end
    local hum = get_humanoid(); if hum then hum.PlatformStand = true end
end

-- ============================================================
-- FREECAM
-- ============================================================
local function freecam_on()
    local cam = Workspace.CurrentCamera; if not cam then return end
    S.freecam_cam = cam
    local hrp = get_hrp()
    cam.CameraType = Enum.CameraType.Scriptable
    cam.CFrame = hrp and hrp.CFrame or cam.CFrame
    local yaw, pitch = 0, 0
    S.freecam_conn = track(RunService.RenderStepped:Connect(function()
        if not S.freecam_on then return end
        local c = Workspace.CurrentCamera; if not c then return end
        local delta = UserInputService:GetMouseDelta()
        yaw   = yaw   - delta.X * 0.004
        pitch = math.clamp(pitch - delta.Y * 0.004, -math.pi/2 + 0.01, math.pi/2 - 0.01)
        local cf = CFrame.new(c.CFrame.Position) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
        local move = Vector3.zero
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then move += cf.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then move -= cf.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then move -= cf.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then move += cf.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then move += Vector3.new(0,1,0) end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then move -= Vector3.new(0,1,0) end
        local speed = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) and 8 or 60
        if move.Magnitude > 0 then cf = cf + move.Unit * speed * (1/60) end
        c.CFrame = cf
    end))
end
local function freecam_off()
    if S.freecam_conn then pcall(function() S.freecam_conn:Disconnect() end); S.freecam_conn = nil end
    if S.freecam_cam then pcall(function() S.freecam_cam.CameraType = Enum.CameraType.Custom end) end
    S.freecam_cam = nil
end

-- ============================================================
-- LOOP MANAGERS
-- ============================================================
local function start_loops()
    table.insert(S.loop_handles, task.spawn(function()
        while true do
            task.wait(CFG.esp_interval)
            if S.esp_on then pcall(tick_esp) else
                for inst in S.highlights do clear_esp_for(inst) end
            end
        end
    end))
    table.insert(S.loop_handles, task.spawn(function()
        while true do
            task.wait(CFG.sound_interval)
            if S.sound_on or S.swap_engine then pcall(tick_sound) end
        end
    end))
    table.insert(S.loop_handles, task.spawn(function()
        while true do
            task.wait(CFG.noclip_interval)
            if S.noclip_on then pcall(noclip_tick) end
        end
    end))
    table.insert(S.loop_handles, task.spawn(function()
        while true do
            task.wait()
            if S.fly_on then pcall(fly_tick) else fly_off() end
        end
    end))
    table.insert(S.loop_handles, task.spawn(function()
        while true do
            task.wait(CFG.prompt_interval)
            if S.auto_prompt then fire_nearest_prompt() end
        end
    end))
end
local function stop_loops()
    for _, th in S.loop_handles do pcall(function() task.cancel(th) end) end
    S.loop_handles = {}
end

-- ============================================================
-- WIDGETS
-- ============================================================
local function section(parent, title)
    local card = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = T.bg3, BorderSizePixel = 0,
    }, parent)
    mk("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, card)
    mk("UIPadding", {
        PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8),
        PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10),
    }, card)
    stroke(card, T.border, 1)
    mk("TextLabel", {
        Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1,
        Font = FONT, TextSize = 11, TextColor3 = T.accent,
        TextXAlignment = Enum.TextXAlignment.Left, Text = title,
    }, card)
    return card
end

local function label(parent, text, opts)
    opts = opts or {}
    return mk("TextLabel", {
        Size = UDim2.new(1, 0, 0, opts.height or 16),
        BackgroundTransparency = 1, Font = FONT,
        TextSize = opts.size or 12, TextColor3 = opts.color or T.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = opts.wrap or false, Text = text,
    }, parent)
end

local function button(parent, text, opts)
    opts = opts or {}
    local b = mk("TextButton", {
        Size = UDim2.new(opts.width or 1, 0, 0, opts.height or 26),
        BackgroundColor3 = opts.bg or T.bg2, BorderSizePixel = 0,
        Font = FONT, TextSize = opts.size or 12,
        TextColor3 = opts.color or T.text, Text = text, AutoButtonColor = false,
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
        BackgroundColor3 = T.bg, BorderSizePixel = 0,
        Font = FONT, TextSize = opts.size or 12, TextColor3 = T.text,
        PlaceholderText = opts.placeholder or "",
        PlaceholderColor3 = T.dim,
        Text = text or "", ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, parent)
    mk("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, box)
    local s = stroke(box, T.border, 1)
    box.Focused:Connect(function() s.Color = T.accent end)
    box.FocusLost:Connect(function() s.Color = T.border end)
    return box
end

local function toggle(parent, text, default, cb)
    local row = mk("Frame", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1 }, parent)
    mk("TextLabel", {
        Size = UDim2.new(1, -50, 1, 0), BackgroundTransparency = 1,
        Font = FONT, TextSize = 12, TextColor3 = T.text,
        TextXAlignment = Enum.TextXAlignment.Left, Text = text,
    }, row)
    local on = default
    local pill = mk("TextButton", {
        Size = UDim2.fromOffset(38, 18), Position = UDim2.new(1, -38, 0.5, -9),
        BackgroundColor3 = on and T.accent or T.bg3,
        BorderSizePixel = 0, Text = "", AutoButtonColor = false,
    }, row)
    mk("UICorner", { CornerRadius = UDim.new(0, 9) }, pill)
    stroke(pill, T.border, 1)
    local knob = mk("Frame", {
        Size = UDim2.fromOffset(14, 14),
        Position = on and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7),
        BackgroundColor3 = T.text, BorderSizePixel = 0,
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

-- ============================================================
-- GUI ROOT
-- ============================================================
local WIN_W, WIN_H = 520, 620

local function build_gui()
    if S.gui then pcall(function() S.gui:Destroy() end); S.gui = nil end

    local gui = mk("ScreenGui", {
        Name = "F01_GUI", ResetOnSpawn = false, IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 999,
    }, LP:WaitForChild("PlayerGui"))
    S.gui = gui

    local win = mk("Frame", {
        Size = UDim2.fromOffset(WIN_W, WIN_H),
        Position = UDim2.new(0.5, -WIN_W/2, 0.5, -WIN_H/2),
        BackgroundColor3 = T.bg2, BorderSizePixel = 0, Active = true,
    }, gui)
    stroke(win, T.border, 1)

    -- titlebar
    local bar = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = T.bg3, BorderSizePixel = 0,
    }, win)
    mk("Frame", { Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = T.accent, BorderSizePixel = 0 }, bar)
    mk("TextLabel", {
        Size = UDim2.new(1, -120, 1, 0), Position = UDim2.new(0, 12, 0, 2),
        BackgroundTransparency = 1, Font = FONT, TextSize = 13, TextColor3 = T.accent,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = "JUNK MECHANICS // JM_CHEAT v2",
    }, bar)
    mk("TextLabel", {
        Size = UDim2.new(0, 100, 1, 0), Position = UDim2.new(1, -190, 0, 2),
        BackgroundTransparency = 1, Font = FONT, TextSize = 10, TextColor3 = T.dim,
        TextXAlignment = Enum.TextXAlignment.Right, Text = "place 70435795041539",
    }, bar)

    local collapseBtn = mk("TextButton", {
        Size = UDim2.new(0, 28, 1, 0), Position = UDim2.new(1, -60, 0, 2),
        BackgroundColor3 = T.bg3, BorderSizePixel = 0, Font = FONT,
        TextSize = 14, TextColor3 = T.dim, Text = "—", AutoButtonColor = false,
    }, bar)
    hoverTween(collapseBtn, T.bg3, T.bgHover)
    local closeBtn = mk("TextButton", {
        Size = UDim2.new(0, 28, 1, 0), Position = UDim2.new(1, -28, 0, 2),
        BackgroundColor3 = T.bg3, BorderSizePixel = 0, Font = FONT,
        TextSize = 14, TextColor3 = T.danger, Text = "×", AutoButtonColor = false,
    }, bar)
    hoverTween(closeBtn, T.bg3, T.bgHover)

    -- drag
    local dragging, dragStart, startPos
    bar.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true; dragStart = inp.Position; startPos = win.Position
            inp.Changed:Connect(function()
                if inp.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    UserInputService.InputChanged:Connect(function(inp)
        if dragging and inp.UserInputType == Enum.UserInputType.MouseMovement then
            local d = inp.Position - dragStart
            win.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + d.X,
                startPos.Y.Scale, startPos.Y.Offset + d.Y
            )
        end
    end)

    local collapsed, prev_h = false, WIN_H
    collapseBtn.MouseButton1Click:Connect(function()
        collapsed = not collapsed
        if collapsed then
            prev_h = win.Size.Y.Offset
            win.Size = UDim2.fromOffset(WIN_W, 34)
        else
            win.Size = UDim2.fromOffset(WIN_W, prev_h)
        end
    end)
    closeBtn.MouseButton1Click:Connect(function() S.gui:Destroy(); S.gui = nil end)

    -- body
    local body = mk("Frame", {
        Size = UDim2.new(1, 0, 1, -34), Position = UDim2.new(0, 0, 0, 34),
        BackgroundColor3 = T.bg2, BorderSizePixel = 0,
    }, win)
    local tabBar = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = T.bg, BorderSizePixel = 0,
    }, body)
    local content = mk("Frame", {
        Size = UDim2.new(1, 0, 1, -30 - 100 - 22),
        Position = UDim2.new(0, 0, 0, 30),
        BackgroundColor3 = T.bg2, BorderSizePixel = 0, ClipsDescendants = true,
    }, body)
    local console = mk("ScrollingFrame", {
        Size = UDim2.new(1, 0, 0, 100), Position = UDim2.new(0, 0, 1, -122),
        BackgroundColor3 = T.bg, BorderSizePixel = 0,
        ScrollBarThickness = 4, ScrollBarImageColor3 = T.dim,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, body)
    mk("UIPadding", {
        PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4),
        PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6),
    }, console)
    mk("UIListLayout", { Padding = UDim.new(0, 1), SortOrder = Enum.SortOrder.LayoutOrder }, console)

    local status = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 1, -22),
        BackgroundColor3 = T.bg3, BorderSizePixel = 0,
    }, body)
    local statusText = mk("TextLabel", {
        Size = UDim2.new(1, -8, 1, 0), Position = UDim2.new(0, 4, 0, 0),
        BackgroundTransparency = 1, Font = FONT, TextSize = 11, TextColor3 = T.dim,
        TextXAlignment = Enum.TextXAlignment.Left, Text = "READY",
    }, status)

    local function ts() return os.date("%H:%M:%S") end
    local function log(msg, color)
        local line = string.format("[%s] %s", ts(), msg)
        print("[JM_CHEAT] " .. line)
        mk("TextLabel", {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1, Font = FONT, TextSize = 11,
            TextColor3 = color or T.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            TextWrapped = true, Text = line,
        }, console)
        local count = 0
        for _, c in ipairs(console:GetChildren()) do
            if c:IsA("TextLabel") then count += 1 end
        end
        if count > 150 then
            for _, c in ipairs(console:GetChildren()) do
                if c:IsA("TextLabel") then c:Destroy(); break end
            end
        end
        task.defer(function() console.CanvasPosition = Vector2.new(0, console.AbsoluteCanvasSize.Y) end)
    end
    S.log = log
    S.status_text = statusText

    -- ========================================================
    -- TAB: MAIN
    -- ========================================================
    local function build_main_tab(root)
        local scroll = mk("ScrollingFrame", {
            Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
            BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = T.dim,
            AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(0, 0, 0, 0),
        }, root)
        mk("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
        mk("UIPadding", {
            PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10),
            PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
        }, scroll)

        local vis = section(scroll, "VISUALS")
        toggle(vis, "ESP (players + vehicles)", S.esp_on, function(v) S.esp_on = v end)
        toggle(vis, "Sound rolloff boost", S.sound_on, function(v) S.sound_on = v end)
        toggle(vis, "Swap engines → V12", S.swap_engine, function(v) S.swap_engine = v end)

        local mv = section(scroll, "MOVEMENT")
        toggle(mv, "Noclip", S.noclip_on, function(v)
            S.noclip_on = v; if not v then un_noclip() end
        end)
        toggle(mv, "Fly (F)", S.fly_on, function(v)
            S.fly_on = v
            if v then fly_on() else
                fly_off(); local hum = get_humanoid(); if hum then hum.PlatformStand = false end
            end
        end)
        toggle(mv, "Freecam", S.freecam_on, function(v)
            S.freecam_on = v
            if v then freecam_on() else freecam_off() end
        end)
        button(mv, "APPLY SPEED/JUMP  (" .. CFG.speed_value .. "/" .. CFG.jump_value .. ")", {
            onClick = function() apply_speed_jump(); log("speed/jump applied", T.ok) end
        })

        local tp = section(scroll, "TELEPORT")
        button(tp, "TP → CURSOR (T)", { onClick = function() tp_to_cursor() end })
        local plrHolder = mk("Frame", {
            Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
        }, tp)
        mk("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, plrHolder)
        local player_btns = {}
        local function refresh_players()
            for _, b in player_btns do pcall(function() b:Destroy() end) end
            player_btns = {}
            for _, plr in Players:GetPlayers() do
                if plr == LP then continue end
                local b = button(plrHolder, "TP → " .. plr.Name, {
                    height = 22, size = 11,
                    onClick = function()
                        if not tp_to_player(plr.Name) then log("no HRP for " .. plr.Name, T.danger) end
                    end,
                })
                table.insert(player_btns, b)
            end
        end
        refresh_players()
        track(Players.PlayerAdded:Connect(function() task.wait(0.5); refresh_players() end))
        track(Players.PlayerRemoving:Connect(function() task.wait(0.1); refresh_players() end))

        local ui = section(scroll, "GAME UI OPENS")
        button(ui, "OPEN GARAGE PC", { onClick = function() open_garage_pc(); log("garage PC UI opened", T.ok) end })
        button(ui, "OPEN MARKETPLACE", { onClick = function() open_marketplace(); log("marketplace opened", T.ok) end })
        button(ui, "OPEN TELEPORT UI", { onClick = function() open_teleport(); log("teleport UI opened", T.ok) end })
    end

    -- ========================================================
    -- TAB: PROMPTS
    -- ========================================================
    local function build_prompts_tab(root)
        local scroll = mk("ScrollingFrame", {
            Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
            BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = T.dim,
            AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(0, 0, 0, 0),
        }, root)
        mk("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
        mk("UIPadding", {
            PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10),
            PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
        }, scroll)

        -- tag
        local tagCard = section(scroll, "TAG")
        local tagBox = input(tagCard, S.tag, { placeholder = "tag string" })
        tagBox:GetPropertyChangedSignal("Text"):Connect(function() S.tag = tagBox.Text end)

        label(tagCard, "PRESETS — first 5 server-facing candidates; last 4 locally-handled by client listener",
            { size = 10, color = T.dim, height = 14 })

        local presetHolder = mk("Frame", {
            Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
        }, tagCard)
        mk("UIGridLayout", {
            CellSize = UDim2.new(0, 84, 0, 24), CellPadding = UDim2.new(0, 4, 0, 4),
            FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder,
        }, presetHolder)
        local presets = { "SellJunk", "BuyItem", "Repair", "Upgrade", "Use",
                          "ExitGarage", "GaragePC", "OPEN_UI", "TradingHub" }
        for i, tg in ipairs(presets) do
            local b = mk("TextButton", {
                Size = UDim2.new(0, 84, 0, 24), BackgroundColor3 = T.bg2,
                BorderSizePixel = 0, Font = FONT, TextSize = 11, TextColor3 = T.text,
                Text = tg, AutoButtonColor = false, LayoutOrder = i,
            }, presetHolder)
            stroke(b, T.border, 1)
            hoverTween(b, T.bg2, T.bgHover)
            b.MouseButton1Click:Connect(function()
                tagBox.Text = tg; S.tag = tg; log("tag = " .. tg)
            end)
        end

        -- prompt picker
        local promptCard = section(scroll, "PROMPT TARGET")
        local selectedLabel = label(promptCard,
            S.prompt and ("SELECTED: " .. S.prompt.Name) or "SELECTED: — none —",
            { size = 11, color = T.dim })
        local filterBox = input(promptCard, S.filter, { placeholder = "filter prompts", height = 24 })
        local list = mk("ScrollingFrame", {
            Size = UDim2.new(1, 0, 0, 120), BackgroundColor3 = T.bg,
            BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = T.dim,
            CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        }, promptCard)
        mk("UIListLayout", { Padding = UDim.new(0, 1), SortOrder = Enum.SortOrder.LayoutOrder }, list)
        mk("UIPadding", {
            PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2),
            PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2),
        }, list)
        stroke(list, T.border, 1)

        local function refresh_list()
            for _, c in ipairs(list:GetChildren()) do
                if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end
            end
            local q = string.lower(S.filter or "")
            local shown = 0
            for _, p in ipairs(S.prompts) do
                local path = p:GetFullName()
                if q == "" or string.find(string.lower(path), q, 1, true) then
                    local sel = (p == S.prompt)
                    local row = mk("TextButton", {
                        Size = UDim2.new(1, 0, 0, 20),
                        BackgroundColor3 = sel and T.bg3 or T.bg,
                        BorderSizePixel = 0, Font = FONT, TextSize = 11,
                        TextColor3 = sel and T.accent or T.text,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        Text = "  " .. path, AutoButtonColor = false,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                    }, list)
                    row.MouseButton1Click:Connect(function()
                        S.prompt = p
                        selectedLabel.Text = "SELECTED: " .. p.Name
                        refresh_list()
                    end)
                    shown += 1
                    if shown >= 300 then break end
                end
            end
            if shown == 0 then
                mk("TextLabel", {
                    Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1,
                    Font = FONT, TextSize = 11, TextColor3 = T.dim, Text = "  no matches",
                }, list)
            end
        end
        S.refresh_prompt_list = refresh_list
        filterBox:GetPropertyChangedSignal("Text"):Connect(function()
            S.filter = filterBox.Text; refresh_list()
        end)

        button(promptCard, "SCAN WORKSPACE FOR PROMPTS", {
            onClick = function()
                log("scanning workspace...")
                task.spawn(function()
                    local found = {}
                    for _, d in ipairs(Workspace:GetDescendants()) do
                        if d:IsA("ProximityPrompt") then table.insert(found, d) end
                    end
                    table.sort(found, function(a, b) return a:GetFullName() < b:GetFullName() end)
                    S.prompts = found
                    log(("found %d prompts"):format(#found), T.ok)
                    refresh_list()
                end)
            end,
        })

        -- fire
        local fireCard = section(scroll, "EXECUTE")
        button(fireCard, "FIRE  →  net.ProximityPromptTriggered:Fire(tag, prompt)", {
            height = 34, bg = T.accent2, hover = T.accent,
            color = T.onAccent,
            onClick = function()
                if do_fire() and S.status_text then
                    S.status_text.Text = ("LAST FIRE %s  tag=%s"):format(ts(), S.tag)
                end
            end,
        })
        toggle(fireCard, "SPAM LOOP", S.spam, function(v)
            S.spam = v
            if v then start_spam() end
        end)
        local intRow = mk("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1 }, fireCard)
        mk("TextLabel", {
            Size = UDim2.new(0, 120, 1, 0), BackgroundTransparency = 1,
            Font = FONT, TextSize = 11, TextColor3 = T.dim,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Center, Text = "INTERVAL (s)",
        }, intRow)
        local intBox = mk("TextBox", {
            Size = UDim2.new(0, 90, 0, 22), Position = UDim2.new(0, 120, 0.5, -11),
            BackgroundColor3 = T.bg, BorderSizePixel = 0,
            Font = FONT, TextSize = 12, TextColor3 = T.text,
            Text = tostring(S.spam_interval), ClearTextOnFocus = false,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, intRow)
        mk("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, intBox)
        stroke(intBox, T.border, 1)
        intBox:GetPropertyChangedSignal("Text"):Connect(function()
            local n = tonumber(intBox.Text)
            if n and n >= 0.02 then S.spam_interval = n end
        end)

        -- auto nearest
        local autoCard = section(scroll, "AUTO NEAREST PROMPT")
        toggle(autoCard, "Fire nearest prompt every 0.2s", S.auto_prompt, function(v)
            S.auto_prompt = v
        end)
        button(autoCard, "FIRE NEAREST NOW", { onClick = function()
            local n = fire_nearest_prompt()
            log(("nearest fire: %d"):format(n), n > 0 and T.ok or T.danger)
        end })

        -- hold
        local holdCard = section(scroll, "HOLD TRIGGER")
        label(holdCard, "InputHoldBegin/End on selected prompt. Skips engine MaxActivationDistance UI gate.",
            { size = 11, color = T.dim, wrap = true, height = 32 })
        button(holdCard, "HOLD SELECTED PROMPT", { onClick = function()
            local p = S.prompt
            if not p then log("no prompt selected", T.danger); return end
            local ok, err = pcall(function()
                p:InputHoldBegin()
                task.wait((p.HoldDuration or 0) + 0.05)
                p:InputHoldEnd()
            end)
            if ok then log("hold fired on " .. p.Name, T.ok)
            else log("hold failed: " .. tostring(err), T.danger) end
        end })

        refresh_list()
    end

    -- ========================================================
    -- TAB: GATE
    -- ========================================================
    local function build_gate_tab(root)
        local scroll = mk("ScrollingFrame", {
            Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
            BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = T.dim,
            AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(0, 0, 0, 0),
        }, root)
        mk("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
        mk("UIPadding", {
            PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10),
            PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
        }, scroll)

        local card = section(scroll, "RANK SPOOF (F-04)")
        label(card, "LocalPlayer:SetAttribute('Rank', N). Client-side gate on Cmdr UI — the server-side Cmdr Permission attribute is the real boundary.",
            { size = 11, color = T.dim, wrap = true, height = 32 })
        local rankBox = input(card, "99", { placeholder = "rank value" })
        button(card, "SET RANK", { onClick = function()
            local n = tonumber(rankBox.Text) or 99
            spoof_rank(n); log(("set LocalPlayer.Rank = %d"):format(n), T.ok)
        end })
        button(card, "CLEAR RANK", { onClick = function() clear_rank(); log("cleared rank", T.ok) end })

        local card2 = section(scroll, "DENY / DESTROY CLEAR (F-05)")
        label(card2, "Removes DenyPrompt_* / DestroyPrompt_* local attributes; re-enables all replicated prompts.",
            { size = 11, color = T.dim, wrap = true, height = 32 })
        button(card2, "CLEAR DENY / DESTROY ATTRS", { onClick = function()
            local n = clear_deny_destroy()
            log(("cleared %d attributes"):format(n), T.ok)
        end })
        button(card2, "RE-ENABLE ALL PROMPTS", { onClick = function()
            local n = re_enable_prompts()
            log(("enabled %d prompts"):format(n), T.ok)
        end })

        local card3 = section(scroll, "AUTO CHAIN")
        button(card3, "RANK 99 + CLEAR ATTRS + FIRE", {
            height = 32, bg = T.accent2, hover = T.accent, color = T.onAccent,
            onClick = function()
                spoof_rank(99)
                clear_deny_destroy()
                do_fire()
                if S.status_text then
                    S.status_text.Text = ("AUTOCHAIN %s  tag=%s"):format(ts(), S.tag)
                end
            end,
        })
    end

    -- ========================================================
    -- TAB: RECON
    -- ========================================================
    local function build_recon_tab(root)
        local scroll = mk("ScrollingFrame", {
            Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
            BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = T.dim,
            AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(0, 0, 0, 0),
        }, root)
        mk("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
        mk("UIPadding", {
            PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10),
            PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
        }, scroll)

        local card = section(scroll, "LOCAL TAGS (client listener short-circuits)")
        label(card, "ExitGarage · GaragePC · OPEN_UI · TradingHub", { size = 12, color = T.accent })
        label(card, "Direct Fire() bypasses the client listener — all tags reach the server this way.",
            { size = 11, color = T.dim, wrap = true, height = 32 })

        local card2 = section(scroll, "TAG INVENTORY")
        button(card2, "SCAN ALL PROMPT TAGS", { onClick = function()
            local counts = {}
            for _, d in ipairs(Workspace:GetDescendants()) do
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
                promptCount = #S.prompts,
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

    -- ========================================================
    -- TAB ROUTER
    -- ========================================================
    local tabDefs = {
        { name = "MAIN",    build = build_main_tab    },
        { name = "PROMPTS", build = build_prompts_tab },
        { name = "GATE",    build = build_gate_tab    },
        { name = "RECON",   build = build_recon_tab   },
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
        local frame = mk("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Visible = false }, content)
        table.insert(tabFrames, frame)
        def.build(frame)
        local btn = mk("TextButton", {
            Size = UDim2.new(0, 110, 1, 0), Position = UDim2.new(0, (i - 1) * 110, 0, 0),
            BackgroundColor3 = T.bg, BorderSizePixel = 0, Font = FONT,
            TextSize = 11, TextColor3 = T.dim, Text = def.name, AutoButtonColor = false,
        }, tabBar)
        table.insert(tabButtons, btn)
        local idx = i
        btn.MouseButton1Click:Connect(function() selectTab(idx) end)
    end
    selectTab(1)
    return gui
end

-- ============================================================
-- INPUT BINDS
-- ============================================================
local function bind_input()
    track(UserInputService.InputBegan:Connect(function(input, processed)
        if processed then return end
        if input.KeyCode == CFG.bind_toggle_ui then
            if S.gui then S.gui.Enabled = not S.gui.Enabled; S.ui_visible = S.gui.Enabled end
        elseif input.KeyCode == CFG.bind_fly then
            S.fly_on = not S.fly_on
            if S.fly_on then fly_on() else
                fly_off(); local hum = get_humanoid(); if hum then hum.PlatformStand = false end
            end
        elseif input.KeyCode == CFG.bind_tp_cursor then
            tp_to_cursor()
        end
    end))
end

-- ============================================================
-- DESTROY
-- ============================================================
local function destroy()
    stop_loops()
    for _, c in S.conns do pcall(function() c:Disconnect() end) end
    S.conns = {}
    fly_off(); freecam_off()
    if S.spam_thread then pcall(function() task.cancel(S.spam_thread) end); S.spam_thread = nil end
    for inst in S.highlights do clear_esp_for(inst) end
    if S.gui then pcall(function() S.gui:Destroy() end); S.gui = nil end
    if getgenv then getgenv().JM_CHEAT = nil end
end
S.Destroy = destroy

-- ============================================================
-- BOOT
-- ============================================================
refresh_modules()
build_gui()
bind_input()
start_loops()

task.spawn(function()
    while true do
        task.wait(2)
        pcall(refresh_modules)
        pcall(apply_speed_jump)
    end
end)

if getgenv then getgenv().JM_CHEAT = S end
if S.log then
    S.log("JM_CHEAT v2 ready · place=" .. tostring(game.PlaceId), T.ok)
    S.log("F1 panel · F fly · T tp-cursor · PROMPTS tab for tag/prompt fires")
end
