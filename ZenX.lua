-- ============================================================
-- Junk Mechanics Hub — JM_CHEAT v6 (mobile fit)
-- mobile: auto-scale 0.65–0.72 · touch drag · pill top-right
-- desktop: unchanged, scale 1.0
-- bind: F1 toggle · F fly · T tp-cursor
-- ============================================================

if getgenv and type(getgenv().JM_CHEAT) == "table" and type(getgenv().JM_CHEAT.Destroy) == "function" then
    pcall(getgenv().JM_CHEAT.Destroy)
end

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local UserInputService  = game:GetService("UserInputService")
local TweenService      = game:GetService("TweenService")
local RunService        = game:GetService("RunService")
local HttpService       = game:GetService("HttpService")
local Workspace         = game:GetService("Workspace")
local GuiService        = game:GetService("GuiService")

local LP = Players.LocalPlayer

-- ============================================================
-- MOBILE DETECTION + SCALE
-- ============================================================
local MOBILE = UserInputService.TouchEnabled
    and (not UserInputService.KeyboardEnabled or not UserInputService.MouseEnabled)

-- logical window size (pre-scale)
local LOGICAL_W, LOGICAL_H = 720, 580
local SIDEBAR_W = 160
local HEADER_H = 40
local CONSOLE_H = 120

local function compute_scale(viewport)
    if not MOBILE then return 1.0 end
    -- try to fill 92% width / 85% height, capped at 0.72
    local sx = (viewport.X * 0.92) / LOGICAL_W
    local sy = (viewport.Y * 0.85) / LOGICAL_H
    local s = math.min(sx, sy, 0.72)
    return math.clamp(s, 0.55, 0.72)
end

local UI_SCALE = compute_scale(Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720))

-- ============================================================
-- THEME
-- ============================================================
local T = {
    bg = Color3.fromRGB(13,13,15), bg2 = Color3.fromRGB(20,20,24),
    bg3 = Color3.fromRGB(28,28,34), bg4 = Color3.fromRGB(36,36,44),
    bgHover = Color3.fromRGB(46,46,56), border = Color3.fromRGB(54,54,62),
    border2 = Color3.fromRGB(74,74,84), text = Color3.fromRGB(232,232,236),
    text2 = Color3.fromRGB(180,180,190), dim = Color3.fromRGB(120,120,132),
    accent = Color3.fromRGB(232,184,92), accent2 = Color3.fromRGB(176,138,68),
    accentDim = Color3.fromRGB(92,74,38),
    danger = Color3.fromRGB(222,92,92), danger2 = Color3.fromRGB(255,120,120),
    ok = Color3.fromRGB(112,202,132), onAccent = Color3.fromRGB(22,18,10),
}
local FONT = Enum.Font.Code
local FONTB = Enum.Font.GothamBold
local FONTS = Enum.Font.GothamMedium

-- text sizes (bumped slightly so scaled-down mobile is still readable)
local SZ_LABEL   = 12
local SZ_BUTTON  = 12
local SZ_SECTION = 13
local SZ_TINY    = 11

-- ============================================================
-- HELPERS
-- ============================================================
local function mk(c, p, parent)
    local i = Instance.new(c)
    for k, v in pairs(p) do if k ~= "Parent" then i[k] = v end end
    if parent then i.Parent = parent end
    return i
end
local function stroke(p, col, th)
    return mk("UIStroke", { Color = col or T.border, Thickness = th or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p)
end
local function corner(p, r) return mk("UICorner", { CornerRadius = UDim.new(0, r or 4) }, p) end
local function pad(p, l, t, r, b)
    return mk("UIPadding", { PaddingLeft = UDim.new(0, l or 0), PaddingTop = UDim.new(0, t or 0),
        PaddingRight = UDim.new(0, r or 0), PaddingBottom = UDim.new(0, b or 0) }, p)
end
local function hoverTween(btn, base, hov)
    btn.BackgroundColor3 = base
    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.08), { BackgroundColor3 = hov }):Play() end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.08), { BackgroundColor3 = base }):Play() end)
end
-- universal drag helper (mouse + touch)
local function is_primary_press(inp)
    return inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch
end
local function is_move(inp)
    return inp.UserInputType == Enum.UserInputType.MouseMovement
        or inp.UserInputType == Enum.UserInputType.Touch
end

-- ============================================================
-- STATE
-- ============================================================
local CFG = {
    bind_toggle_ui = Enum.KeyCode.F1, bind_fly = Enum.KeyCode.F,
    bind_tp_cursor = Enum.KeyCode.T,
    esp_interval = 0.35, sound_interval = 0.75, noclip_interval = 0.05, prompt_interval = 0.20,
    speed_value = 60, jump_value = 120, fly_speed = 120, sound_rolloff = 5000,
    v12_asset = "rbxassetid://108477032280162",
}
local SERVER_TAGS = { "SellJunk", "BuyItem", "Repair", "Upgrade", "Use" }
local CLIENT_TAGS = { "ExitGarage", "GaragePC", "OPEN_UI", "TradingHub" }

local S = {
    esp_on=false, esp_players=true, esp_vehicles=true,
    noclip_on=false, fly_on=false, freecam_on=false,
    sound_on=false, swap_engine=false, auto_prompt=false,
    tag="SellJunk", prompt=nil, prompts={}, filter="",
    spam=false, spam_interval=0.1, spam_thread=nil,
    conns={}, loop_handles={},
    highlights=setmetatable({}, {__mode="k"}),
    billboards=setmetatable({}, {__mode="k"}),
    fly_bv=nil, fly_bg=nil, freecam_cam=nil, freecam_conn=nil,
    gui=nil, win=nil, pill=nil, win_scale=nil, pill_scale=nil,
    net=nil, ui_ctrl=nil, garage_const=nil,
    log_lines={}, current_section="critical",
    hijack_target_tag="SellJunk", hijack_payload=nil, hijack_throttle=0.03,
    prompt_cache={ by_tag={}, all={}, last=0 },
    ui_scale=UI_SCALE,
    mobile=MOBILE,
}
S.log = print
local Net, UIController, GarageConst = nil, nil, nil
local function track(c) table.insert(S.conns, c); return c end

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
        if ok and lib and lib.ProximityPromptTriggered then return lib, "Shared.Net" end
    end
    local re = ReplicatedStorage:FindFirstChild("ProximityPromptTriggered", true)
    if re and re:IsA("RemoteEvent") then return { ProximityPromptTriggered = re }, "RemoteEvent" end
    return nil, nil
end
local function resolve_ui_controller()
    local c = get_child(ReplicatedStorage, "Client", "Controllers", "Gameplay", "UIController")
    if c then local ok, m = pcall(require, c); if ok then return m end end
end
local function resolve_garage_constants()
    local c = get_child(ReplicatedStorage, "Shared", "Data", "Garages", "Constants")
    if c then local ok, m = pcall(require, c); if ok then return m end end
end
local function refresh_modules()
    if not Net then
        local lib, src = resolve_net()
        if lib then Net = lib; if S.log then S.log("net bound: " .. tostring(src), T.ok) end end
    end
    UIController = UIController or resolve_ui_controller()
    GarageConst  = GarageConst  or resolve_garage_constants()
end

-- ============================================================
-- CHARACTER
-- ============================================================
local function get_char() return LP.Character or LP.CharacterAdded:Wait() end
local function get_hrp() local c = get_char(); return c and c:FindFirstChild("HumanoidRootPart") end
local function get_humanoid() local c = get_char(); return c and c:FindFirstChildOfClass("Humanoid") end

-- ============================================================
-- PROMPT SCAN
-- ============================================================
local function scan_prompts(force)
    if not force and os.clock() - S.prompt_cache.last < 3 then return S.prompt_cache end
    local cache = { by_tag = {}, all = {}, last = os.clock() }
    for _, d in Workspace:GetDescendants() do
        if d:IsA("ProximityPrompt") then
            table.insert(cache.all, d)
            local tagset = {}
            for _, t in CollectionService:GetTags(d) do tagset[t] = true end
            if d.Parent then
                for _, t in CollectionService:GetTags(d.Parent) do tagset[t] = true end
            end
            for t in pairs(tagset) do
                cache.by_tag[t] = cache.by_tag[t] or {}
                table.insert(cache.by_tag[t], d)
            end
        end
    end
    S.prompt_cache = cache
    S.prompts = cache.all
    return cache
end
local function find_prompts_by_tag(tag)
    local cache = scan_prompts(false)
    return cache.by_tag[tag] or {}
end

-- ============================================================
-- HIJACK
-- ============================================================
local function hijack_fire(tag, prompt)
    if not Net then
        local lib = resolve_net()
        if not lib then return false, "net unresolved" end
        Net = lib
    end
    if not prompt or not prompt.Parent then return false, "prompt dead" end
    if not Net.ProximityPromptTriggered then return false, "no remote" end
    local ok, err = pcall(function() Net.ProximityPromptTriggered:Fire(tag, prompt) end)
    return ok, err
end
local function get_prompt_root(p)
    if not p then return nil end
    local root = p.Parent
    while root and not root:IsA("Model") and not root:IsA("Tool") do
        root = root.Parent
        if root == Workspace then return p.Parent end
    end
    return root or p.Parent
end
local function bulk_hijack(tags, throttle)
    throttle = throttle or S.hijack_throttle
    local report = {}
    for _, tag in tags do
        local prompts = find_prompts_by_tag(tag)
        local ok, fail = 0, 0
        for _, p in ipairs(prompts) do
            local s, _ = hijack_fire(tag, p)
            if s then ok += 1 else fail += 1 end
            task.wait(throttle)
        end
        report[tag] = { ok = ok, fail = fail }
    end
    return report
end
local function god_hijack(log_fn)
    log_fn = log_fn or S.log or print
    log_fn("═══ GOD HIJACK ═══", T.accent)
    pcall(function() LP:SetAttribute("Rank", 999) end)
    log_fn("rank spoofed → 999", T.ok)
    local cleared = 0
    for k in pairs(LP:GetAttributes()) do
        if string.sub(k, 1, 11) == "DenyPrompt_" or string.sub(k, 1, 14) == "DestroyPrompt_" then
            pcall(function() LP:SetAttribute(k, nil) end); cleared += 1
        end
    end
    log_fn(("cleared %d gate attrs"):format(cleared), T.ok)
    local enabled = 0
    for _, d in Workspace:GetDescendants() do
        if d:IsA("ProximityPrompt") and not d.Enabled then
            pcall(function() d.Enabled = true; enabled += 1 end)
        end
    end
    log_fn(("re-enabled %d prompts"):format(enabled), T.ok)
    scan_prompts(true)
    log_fn(("scanned %d prompts"):format(#S.prompts), T.ok)
    task.wait(0.1)
    local report = bulk_hijack(SERVER_TAGS, S.hijack_throttle)
    local total_ok = 0
    for tag, r in pairs(report) do
        log_fn(("%s → %d ok / %d fail"):format(tag, r.ok, r.fail), r.ok > 0 and T.ok or T.danger)
        total_ok = total_ok + r.ok
    end
    log_fn(("═══ complete: %d fires ═══"):format(total_ok), T.accent)
    return total_ok
end
local function cross_map_fire(tag, prompt)
    if not prompt then return false, "no payload" end
    local ok, err = hijack_fire(tag, prompt)
    if S.log then
        if ok then
            local root = get_prompt_root(prompt)
            S.log(("HIJACK %s ← %s"):format(tag, root and root:GetFullName() or prompt:GetFullName()), T.ok)
        else
            S.log(("hijack fail: " .. tostring(err)), T.danger)
        end
    end
    return ok, err
end

-- ============================================================
-- ESP / MOVEMENT / TELEPORT
-- ============================================================
local ESP_SELF = Color3.fromRGB(80,200,255)
local ESP_PLR  = Color3.fromRGB(255,90,90)
local ESP_VEH  = Color3.fromRGB(255,200,80)

local function clear_esp_for(inst)
    local hl = S.highlights[inst]; if hl then pcall(function() hl:Destroy() end); S.highlights[inst] = nil end
    local bb = S.billboards[inst]; if bb then pcall(function() bb:Destroy() end); S.billboards[inst] = nil end
end
local function add_esp(inst, color, label)
    if not inst or not inst.Parent or S.highlights[inst] then return end
    local hl = Instance.new("Highlight")
    hl.Name = "JM_ESP"; hl.FillColor = color; hl.FillTransparency = 0.5
    hl.OutlineColor = color; hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Adornee = inst; hl.Parent = inst; S.highlights[inst] = hl
    if label and inst:IsA("Model") then
        local head = inst:FindFirstChild("Head") or inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
        if head then
            local bb = Instance.new("BillboardGui")
            bb.Name = "JM_ESP_NAME"; bb.Adornee = head
            bb.Size = UDim2.new(0, 200, 0, 32); bb.StudsOffset = Vector3.new(0,3,0)
            bb.AlwaysOnTop = true; bb.Parent = head
            local tl = Instance.new("TextLabel")
            tl.BackgroundTransparency = 1; tl.Size = UDim2.fromScale(1,1)
            tl.Font = Enum.Font.GothamBold; tl.TextSize = 14
            tl.TextColor3 = color; tl.TextStrokeTransparency = 0.4; tl.Text = label
            tl.Parent = bb; S.billboards[inst] = bb
        end
    end
end
local function is_vehicle(m)
    if not m:IsA("Model") then return false end
    for _, d in m:GetDescendants() do if d:IsA("VehicleSeat") or d:IsA("Wheel") then return true end end
    return false
end
local function tick_esp()
    local seen = {}
    if S.esp_players then
        for _, plr in Players:GetPlayers() do
            local c = plr.Character
            if c and S.esp_on then
                add_esp(c, plr == LP and ESP_SELF or ESP_PLR, plr == LP and (plr.Name .. " (you)") or plr.Name)
                seen[c] = true
            end
        end
    end
    if S.esp_vehicles and S.esp_on then
        for _, d in Workspace:GetDescendants() do
            if d:IsA("Model") and is_vehicle(d) and not seen[d] then
                add_esp(d, ESP_VEH, d.Name ~= "" and d.Name or nil); seen[d] = true
            end
        end
    end
    for inst in S.highlights do
        if not seen[inst] or not inst.Parent then clear_esp_for(inst) end
    end
end
local function tp_to_cframe(cf) local h = get_hrp(); if h then h.CFrame = cf end end
local function tp_to_player(name)
    for _, plr in Players:GetPlayers() do
        if plr ~= LP and plr.Name:lower():find(name:lower(), 1, true) then
            local thrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            if thrp then tp_to_cframe(thrp.CFrame * CFrame.new(0,3,0)); return true end
        end
    end
    return false
end
local function tp_to_cursor()
    local cam = Workspace.CurrentCamera; if not cam then return end
    local ray = cam:ViewportPointToRay(cam.ViewportSize.X/2, cam.ViewportSize.Y/2)
    local p = RaycastParams.new(); p.FilterType = Enum.RaycastFilterType.Exclude
    p.FilterDescendantsInstances = { LP.Character }
    local hit = Workspace:Raycast(ray.Origin, ray.Direction * 2000, p)
    if hit then local h = get_hrp(); if h then h.CFrame = CFrame.new(hit.Position + Vector3.new(0,4,0)) end end
end
local function open_ui_frame(name, prompt)
    refresh_modules(); if not UIController then return false end
    local ok, f = pcall(function() return UIController:Get(name) end)
    if ok and f then
        if prompt and f.OpenFromPrompt then pcall(function() f:OpenFromPrompt(prompt) end); return true end
        if f.Show then pcall(function() f:Show() end); return true end
        if f.Toggle then pcall(function() f:Toggle() end); return true end
    end
    pcall(function() UIController:Toggle(name) end); return true
end
local function open_garage_pc()
    refresh_modules()
    local n = GarageConst and GarageConst.PC and GarageConst.PC.FrameName or "Garage PC"
    return open_ui_frame(n)
end
local function open_marketplace() return open_ui_frame("Marketplace") end
local function open_teleport() return open_ui_frame("Teleport") end
local function force_prompt(p)
    if not p or not p:IsA("ProximityPrompt") then return false end
    pcall(function() p.Enabled = true end)
    pcall(function()
        p:InputHoldBegin(); task.wait(math.max(0.05, p.HoldDuration or 0)); p:InputHoldEnd()
    end)
    return true
end
local function pick_prompt()
    if S.prompt and S.prompt.Parent then return S.prompt end
    if S.prompts[1] then return S.prompts[1] end
    for _, d in Workspace:GetDescendants() do if d:IsA("ProximityPrompt") then return d end end
end
local function start_spam()
    if S.spam_thread then task.cancel(S.spam_thread); S.spam_thread = nil end
    S.spam_thread = task.spawn(function()
        while S.spam do
            local p = pick_prompt()
            if p then hijack_fire(S.tag, p) end
            task.wait(S.spam_interval)
        end
        S.spam_thread = nil
    end)
end
local function spoof_rank(n) pcall(function() LP:SetAttribute("Rank", n or 1) end) end
local function clear_rank() pcall(function() LP:SetAttribute("Rank", 0) end) end
local function clear_deny_destroy()
    local n = 0
    for k in pairs(LP:GetAttributes()) do
        if string.sub(k, 1, 11) == "DenyPrompt_" or string.sub(k, 1, 14) == "DestroyPrompt_" then
            pcall(function() LP:SetAttribute(k, nil) end); n += 1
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
                    pcall(function() s.SoundId = CFG.v12_asset; s.Volume = 6.4 end)
                end
            end
        end
    end
end
local function apply_speed_jump()
    local h = get_humanoid()
    if h then h.WalkSpeed = CFG.speed_value; h.JumpPower = CFG.jump_value; h.UseJumpPower = true end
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
local function fly_on()
    local h = get_hrp(); if not h then return end
    S.fly_bv = Instance.new("BodyVelocity")
    S.fly_bv.Name = "JM_FLY_V"; S.fly_bv.MaxForce = Vector3.new(9e9,9e9,9e9)
    S.fly_bv.Velocity = Vector3.zero; S.fly_bv.Parent = h
    S.fly_bg = Instance.new("BodyGyro")
    S.fly_bg.Name = "JM_FLY_G"; S.fly_bg.MaxTorque = Vector3.new(9e9,9e9,9e9)
    S.fly_bg.P = 9e4; S.fly_bg.D = 1e3; S.fly_bg.CFrame = h.CFrame; S.fly_bg.Parent = h
end
local function fly_off()
    if S.fly_bv then pcall(function() S.fly_bv:Destroy() end); S.fly_bv = nil end
    if S.fly_bg then pcall(function() S.fly_bg:Destroy() end); S.fly_bg = nil end
end
local function fly_tick()
    if not S.fly_on then return end
    local h = get_hrp(); if not h then return end
    if not S.fly_bv or not S.fly_bv.Parent then fly_on() end
    local cam = Workspace.CurrentCamera; if not cam then return end
    local dir = Vector3.zero
    if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir += cam.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir -= cam.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir -= cam.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir += cam.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.new(0,1,0) end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then dir -= Vector3.new(0,1,0) end
    if S.fly_bv then S.fly_bv.Velocity = (dir.Magnitude > 0 and dir.Unit or Vector3.zero) * CFG.fly_speed end
    if S.fly_bg then S.fly_bg.CFrame = cam.CFrame end
    local h2 = get_humanoid(); if h2 then h2.PlatformStand = true end
end
local function freecam_on()
    local cam = Workspace.CurrentCamera; if not cam then return end
    S.freecam_cam = cam; local h = get_hrp()
    cam.CameraType = Enum.CameraType.Scriptable
    cam.CFrame = h and h.CFrame or cam.CFrame
    local yaw, pitch = 0, 0
    S.freecam_conn = track(RunService.RenderStepped:Connect(function()
        if not S.freecam_on then return end
        local c = Workspace.CurrentCamera; if not c then return end
        local d = UserInputService:GetMouseDelta()
        yaw = yaw - d.X * 0.004
        pitch = math.clamp(pitch - d.Y * 0.004, -math.pi/2 + 0.01, math.pi/2 - 0.01)
        local cf = CFrame.new(c.CFrame.Position) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
        local mv = Vector3.zero
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then mv += cf.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then mv -= cf.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then mv -= cf.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then mv += cf.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then mv += Vector3.new(0,1,0) end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then mv -= Vector3.new(0,1,0) end
        local sp = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) and 8 or 60
        if mv.Magnitude > 0 then cf = cf + mv.Unit * sp * (1/60) end
        c.CFrame = cf
    end))
end
local function freecam_off()
    if S.freecam_conn then pcall(function() S.freecam_conn:Disconnect() end); S.freecam_conn = nil end
    if S.freecam_cam then pcall(function() S.freecam_cam.CameraType = Enum.CameraType.Custom end) end
    S.freecam_cam = nil
end
local function start_loops()
    table.insert(S.loop_handles, task.spawn(function()
        while true do task.wait(CFG.esp_interval)
            if S.esp_on then pcall(tick_esp) else for i in S.highlights do clear_esp_for(i) end end
        end
    end))
    table.insert(S.loop_handles, task.spawn(function()
        while true do task.wait(CFG.sound_interval); if S.sound_on or S.swap_engine then pcall(tick_sound) end end
    end))
    table.insert(S.loop_handles, task.spawn(function()
        while true do task.wait(CFG.noclip_interval); if S.noclip_on then pcall(noclip_tick) end end
    end))
    table.insert(S.loop_handles, task.spawn(function()
        while true do task.wait(); if S.fly_on then pcall(fly_tick) else fly_off() end end
    end))
    table.insert(S.loop_handles, task.spawn(function()
        while true do task.wait(CFG.prompt_interval)
            if S.auto_prompt then
                local p = pick_prompt()
                if p then hijack_fire(S.tag, p) end
            end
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
local function section_card(parent, title, subtitle)
    local card = mk("Frame", { Size = UDim2.new(1,0,0,0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = T.bg3, BorderSizePixel = 0 }, parent)
    corner(card, 6); stroke(card, T.border, 1)
    mk("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, card)
    pad(card, 12, 10, 12, 12)
    local head = mk("Frame", { Size = UDim2.new(1,0,0, subtitle and 32 or 18),
        BackgroundTransparency = 1, LayoutOrder = -1 }, card)
    mk("TextLabel", { Size = UDim2.new(1,0,0,18), BackgroundTransparency = 1,
        Font = FONTB, TextSize = SZ_SECTION, TextColor3 = T.accent,
        TextXAlignment = Enum.TextXAlignment.Left, Text = title }, head)
    if subtitle then
        mk("TextLabel", { Size = UDim2.new(1,0,0,12), Position = UDim2.new(0,0,0,18),
            BackgroundTransparency = 1, Font = FONTS, TextSize = SZ_TINY, TextColor3 = T.dim,
            TextXAlignment = Enum.TextXAlignment.Left, Text = subtitle,
            TextTruncate = Enum.TextTruncate.AtEnd }, head)
    end
    return card
end
local function widget_label(parent, text, opts)
    opts = opts or {}
    return mk("TextLabel", {
        Size = UDim2.new(1,0,0, opts.height or 18), BackgroundTransparency = 1,
        Font = opts.font or FONTS, TextSize = opts.size or SZ_LABEL,
        TextColor3 = opts.color or T.text2,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = opts.wrap or false, Text = text,
    }, parent)
end
local function widget_button(parent, text, opts)
    opts = opts or {}
    local b = mk("TextButton", {
        Size = UDim2.new(opts.width or 1, 0, 0, opts.height or 28),
        BackgroundColor3 = opts.bg or T.bg2, BorderSizePixel = 0,
        Font = FONT, TextSize = opts.size or SZ_BUTTON,
        TextColor3 = opts.color or T.text, Text = text, AutoButtonColor = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, parent)
    corner(b, 4); stroke(b, opts.border_col or T.border, opts.border_thick or 1)
    hoverTween(b, opts.bg or T.bg2, opts.hover or T.bgHover)
    if opts.onClick then
        b.MouseButton1Click:Connect(function()
            local ok, err = pcall(opts.onClick, b)
            if not ok then warn("[JM_CHEAT] button error: " .. tostring(err)) end
        end)
    end
    return b
end
local function widget_input(parent, text, opts)
    opts = opts or {}
    local box = mk("TextBox", {
        Size = UDim2.new(opts.width or 1, 0, 0, opts.height or 28),
        BackgroundColor3 = T.bg, BorderSizePixel = 0,
        Font = FONT, TextSize = opts.size or SZ_BUTTON, TextColor3 = T.text,
        PlaceholderText = opts.placeholder or "", PlaceholderColor3 = T.dim,
        Text = text or "", ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, parent)
    corner(box, 4); pad(box, 8, 0, 8, 0)
    local s = stroke(box, T.border, 1)
    box.Focused:Connect(function() s.Color = T.accent end)
    box.FocusLost:Connect(function() s.Color = T.border end)
    return box
end
local function widget_toggle(parent, text, default, cb)
    local row = mk("Frame", { Size = UDim2.new(1,0,0,28), BackgroundColor3 = T.bg2, BorderSizePixel = 0 }, parent)
    corner(row, 4); stroke(row, T.border, 1)
    mk("TextLabel", { Size = UDim2.new(1,-54,1,0), Position = UDim2.new(0,10,0,0),
        BackgroundTransparency = 1, Font = FONTS, TextSize = SZ_LABEL, TextColor3 = T.text,
        TextXAlignment = Enum.TextXAlignment.Left, Text = text,
        TextTruncate = Enum.TextTruncate.AtEnd }, row)
    local on = default
    local pill = mk("TextButton", {
        Size = UDim2.fromOffset(36,18), Position = UDim2.new(1,-46,0.5,-9),
        BackgroundColor3 = on and T.accent or T.bg4, BorderSizePixel = 0,
        Text = "", AutoButtonColor = false }, row)
    corner(pill, 9); stroke(pill, on and T.accent2 or T.border, 1)
    local knob = mk("Frame", {
        Size = UDim2.fromOffset(14,14),
        Position = on and UDim2.new(1,-16,0.5,-7) or UDim2.new(0,2,0.5,-7),
        BackgroundColor3 = T.text, BorderSizePixel = 0 }, pill)
    corner(knob, 7)
    pill.MouseButton1Click:Connect(function()
        on = not on
        TweenService:Create(pill, TweenInfo.new(0.12), {
            BackgroundColor3 = on and T.accent or T.bg4 }):Play()
        TweenService:Create(knob, TweenInfo.new(0.12), {
            Position = on and UDim2.new(1,-16,0.5,-7) or UDim2.new(0,2,0.5,-7) }):Play()
        if cb then pcall(cb, on) end
    end)
    return { row = row, get = function() return on end }
end

-- ============================================================
-- GUI BUILD
-- ============================================================
local function build_gui()
    if S.gui then pcall(function() S.gui:Destroy() end); S.gui = nil end

    local gui = mk("ScreenGui", { Name = "JM_CHEAT_HUB", ResetOnSpawn = false,
        IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 999 },
        LP:WaitForChild("PlayerGui"))
    S.gui = gui

    local win = mk("Frame", {
        Size = UDim2.fromOffset(LOGICAL_W, LOGICAL_H),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        BackgroundColor3 = T.bg2, BorderSizePixel = 0, Active = true }, gui)
    corner(win, 8); stroke(win, T.border2, 1)
    S.win = win

    -- APPLY SCALE
    local win_scale = mk("UIScale", { Scale = S.ui_scale }, win)
    S.win_scale = win_scale

    -- HEADER
    local header = mk("Frame", { Size = UDim2.new(1,0,0,HEADER_H),
        BackgroundColor3 = T.bg3, BorderSizePixel = 0 }, win)
    corner(header, 8)
    mk("Frame", { Size = UDim2.new(1,0,0,12), Position = UDim2.new(0,0,1,-12),
        BackgroundColor3 = T.bg3, BorderSizePixel = 0, ZIndex = 2 }, header)
    mk("Frame", { Size = UDim2.new(1,0,0,2), BackgroundColor3 = T.accent, BorderSizePixel = 0 }, header)
    local dot = mk("Frame", { Size = UDim2.fromOffset(10,10), Position = UDim2.new(0,14,0.5,-5),
        BackgroundColor3 = T.accent, BorderSizePixel = 0 }, header)
    corner(dot, 5)
    mk("TextLabel", { Size = UDim2.new(0,400,1,0), Position = UDim2.new(0,32,0,2),
        BackgroundTransparency = 1, Font = FONTB, TextSize = 14, TextColor3 = T.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = "JM_CHEAT v6" }, header)
    mk("TextLabel", { Size = UDim2.new(0,300,1,0), Position = UDim2.new(0,32,0,2),
        BackgroundTransparency = 1, Font = FONTS, TextSize = SZ_TINY, TextColor3 = T.dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = "  ·  " .. (S.mobile and "mobile " .. tostring(math.floor(S.ui_scale * 100)) .. "%" or tostring(game.PlaceId)) }, header)

    local closeBtn = mk("TextButton", { Size = UDim2.new(0,32,1,0),
        Position = UDim2.new(1,-32,0,0), BackgroundColor3 = T.bg3,
        BorderSizePixel = 0, Font = FONTB, TextSize = 16,
        TextColor3 = T.dim, Text = "×", AutoButtonColor = false }, header)
    hoverTween(closeBtn, T.bg3, T.bgHover)
    closeBtn.MouseButton1Click:Connect(function() gui.Enabled = false end)

    local minBtn = mk("TextButton", { Size = UDim2.new(0,32,1,0),
        Position = UDim2.new(1,-64,0,0), BackgroundColor3 = T.bg3,
        BorderSizePixel = 0, Font = FONTB, TextSize = 16,
        TextColor3 = T.dim, Text = "—", AutoButtonColor = false }, header)
    hoverTween(minBtn, T.bg3, T.bgHover)

    local collapseBtn = mk("TextButton", { Size = UDim2.new(0,32,1,0),
        Position = UDim2.new(1,-96,0,0), BackgroundColor3 = T.bg3,
        BorderSizePixel = 0, Font = FONTB, TextSize = 14,
        TextColor3 = T.dim, Text = "▾", AutoButtonColor = false }, header)
    hoverTween(collapseBtn, T.bg3, T.bgHover)

    -- DRAG — accepts mouse AND touch
    local dragging, dragStart, startPos
    header.InputBegan:Connect(function(inp)
        if is_primary_press(inp) then
            dragging = true; dragStart = inp.Position; startPos = win.Position
            inp.Changed:Connect(function()
                if inp.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    UserInputService.InputChanged:Connect(function(inp)
        if dragging and is_move(inp) then
            local d = inp.Position - dragStart
            win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)

    local collapsed, prev_h = false, LOGICAL_H
    collapseBtn.MouseButton1Click:Connect(function()
        collapsed = not collapsed
        if collapsed then
            prev_h = win.Size.Y.Offset
            win.Size = UDim2.fromOffset(LOGICAL_W, HEADER_H)
        else
            win.Size = UDim2.fromOffset(LOGICAL_W, prev_h)
        end
        collapseBtn.Text = collapsed and "▴" or "▾"
    end)

    -- PILL (minimize)
    local function build_pill()
        if S.pill and S.pill.Parent then return end
        -- mobile: top-right so it doesn't fight the joystick
        -- desktop: bottom-left
        local pill_pos = S.mobile
            and UDim2.new(1, -200, 0, 60)
            or UDim2.new(0, 16, 1, -48)
        local pill = mk("Frame", {
            Size = UDim2.fromOffset(180, 34),
            Position = pill_pos,
            BackgroundColor3 = T.bg2, BorderSizePixel = 0,
            Visible = false, Active = true,
        }, gui)
        corner(pill, 17); stroke(pill, T.accent2, 1)
        local pill_scale = mk("UIScale", { Scale = math.max(S.ui_scale, 0.85) }, pill)
        S.pill_scale = pill_scale
        local pdot = mk("Frame", { Size = UDim2.fromOffset(10,10), Position = UDim2.new(0,12,0.5,-5),
            BackgroundColor3 = T.accent, BorderSizePixel = 0 }, pill)
        corner(pdot, 5)
        mk("TextLabel", { Size = UDim2.new(1,-52,1,0), Position = UDim2.new(0,28,0,0),
            BackgroundTransparency = 1, Font = FONTB, TextSize = 12,
            TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left,
            Text = "JM_CHEAT" }, pill)
        local restoreBtn = mk("TextButton", { Size = UDim2.fromOffset(28,28),
            Position = UDim2.new(1,-34,0.5,-14), BackgroundColor3 = T.bg3,
            BorderSizePixel = 0, Font = FONTB, TextSize = 14,
            TextColor3 = T.accent, Text = "□", AutoButtonColor = false }, pill)
        corner(restoreBtn, 6); stroke(restoreBtn, T.border, 1)
        hoverTween(restoreBtn, T.bg3, T.bgHover)
        restoreBtn.MouseButton1Click:Connect(function()
            pill.Visible = false
            if S.win then S.win.Visible = true end
        end)
        local pdrag, pstart
        pill.InputBegan:Connect(function(inp)
            if is_primary_press(inp) then
                pdrag = true
                pstart = inp.Position - Vector3.new(pill.AbsolutePosition.X, pill.AbsolutePosition.Y, 0)
                inp.Changed:Connect(function()
                    if inp.UserInputState == Enum.UserInputState.End then pdrag = false end
                end)
            end
        end)
        UserInputService.InputChanged:Connect(function(inp)
            if pdrag and is_move(inp) then
                local p = inp.Position - pstart
                pill.Position = UDim2.fromOffset(p.X, p.Y)
            end
        end)
        S.pill = pill
    end
    build_pill()
    minBtn.MouseButton1Click:Connect(function()
        win.Visible = false
        if S.pill then S.pill.Visible = true end
    end)

    -- BODY
    local body = mk("Frame", { Size = UDim2.new(1,0,1,-HEADER_H),
        Position = UDim2.new(0,0,0,HEADER_H), BackgroundColor3 = T.bg2,
        BorderSizePixel = 0 }, win)

    -- sidebar width: shrink on mobile so content isn't squeezed
    local sidebar_w = S.mobile and 130 or SIDEBAR_W

    local sidebar = mk("Frame", { Size = UDim2.new(0, sidebar_w, 1, -CONSOLE_H),
        BackgroundColor3 = T.bg, BorderSizePixel = 0 }, body)
    mk("UIListLayout", { Padding = UDim.new(0,2), SortOrder = Enum.SortOrder.LayoutOrder }, sidebar)
    pad(sidebar, 8, 10, 8, 10)

    local content = mk("Frame", { Size = UDim2.new(1, -sidebar_w, 1, -CONSOLE_H),
        Position = UDim2.new(0, sidebar_w, 0, 0), BackgroundColor3 = T.bg2,
        BorderSizePixel = 0, ClipsDescendants = true }, body)

    local console = mk("ScrollingFrame", { Size = UDim2.new(1,0,0,CONSOLE_H),
        Position = UDim2.new(0,0,1,-CONSOLE_H), BackgroundColor3 = T.bg,
        BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = T.accent,
        CanvasSize = UDim2.new(0,0,0,0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y }, body)
    mk("Frame", { Size = UDim2.new(1,0,0,1), BackgroundColor3 = T.border,
        BorderSizePixel = 0, ZIndex = 2 }, console)
    pad(console, 10, 8, 10, 6)
    mk("UIListLayout", { Padding = UDim.new(0,1), SortOrder = Enum.SortOrder.LayoutOrder }, console)

    local function ts() return os.date("%H:%M:%S") end
    local function log(msg, color)
        local line = string.format("[%s] %s", ts(), msg)
        print("[JM_CHEAT] " .. line)
        table.insert(S.log_lines, line)
        if #S.log_lines > 200 then table.remove(S.log_lines, 1) end
        mk("TextLabel", { Size = UDim2.new(1,0,0,0), AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1, Font = FONT, TextSize = SZ_TINY,
            TextColor3 = color or T.text2,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            TextWrapped = true, Text = line }, console)
        local n = 0
        for _, c in ipairs(console:GetChildren()) do if c:IsA("TextLabel") then n += 1 end end
        if n > 150 then
            for _, c in ipairs(console:GetChildren()) do
                if c:IsA("TextLabel") then c:Destroy(); break end
            end
        end
        task.defer(function() console.CanvasPosition = Vector2.new(0, console.AbsoluteCanvasSize.Y) end)
    end
    S.log = log

    -- ========================================================
    -- SECTIONS
    -- ========================================================
    local section_frames, section_buttons = {}, {}
    local function make_section(key, name, builder)
        local frame = mk("ScrollingFrame", {
            Size = UDim2.new(1,0,1,0), BackgroundTransparency = 1,
            BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = T.accent,
            CanvasSize = UDim2.new(0,0,0,0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollingDirection = Enum.ScrollingDirection.Y, Visible = false }, content)
        mk("UIListLayout", { Padding = UDim.new(0,8), SortOrder = Enum.SortOrder.LayoutOrder }, frame)
        pad(frame, 12, 12, 12, 12)
        section_frames[key] = frame
        builder(frame)

        local btn = mk("TextButton", { Size = UDim2.new(1,0,0,36),
            BackgroundColor3 = T.bg, BorderSizePixel = 0,
            Font = FONTS, TextSize = SZ_BUTTON, TextColor3 = T.text2,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Text = "  " .. name, AutoButtonColor = false }, sidebar)
        corner(btn, 4)
        btn.MouseEnter:Connect(function()
            if S.current_section ~= key then
                TweenService:Create(btn, TweenInfo.new(0.08), { BackgroundColor3 = T.bg3 }):Play()
            end
        end)
        btn.MouseLeave:Connect(function()
            if S.current_section ~= key then
                TweenService:Create(btn, TweenInfo.new(0.08), { BackgroundColor3 = T.bg }):Play()
            end
        end)
        local stripe = mk("Frame", { Name = "Stripe", Size = UDim2.new(0,3,0,20),
            Position = UDim2.new(0,0,0.5,-10), BackgroundColor3 = T.accent,
            BorderSizePixel = 0, Visible = false }, btn)
        corner(stripe, 2)
        section_buttons[key] = btn
        btn.MouseButton1Click:Connect(function()
            S.current_section = key
            for k, f in section_frames do f.Visible = (k == key) end
            for k, b in section_buttons do
                local a = (k == key)
                b.TextColor3 = a and T.accent or T.text2
                TweenService:Create(b, TweenInfo.new(0.1), {
                    BackgroundColor3 = a and T.bg3 or T.bg }):Play()
                local st = b:FindFirstChild("Stripe"); if st then st.Visible = a end
            end
        end)
    end

    -- CRITICAL
    make_section("critical", "⚡ Critical", function(root)
        local head = section_card(root, "CRITICAL EXPLOIT", "dump 4bb044c6…")
        widget_label(head,
            "Client fires Net.ProximityPromptTriggered:Fire(tag, prompt). Tag AND prompt instance are attacker-controlled. Bypasses proximity, PromptGate Deny/Destroy, OwnerGateTag.",
            { size = SZ_TINY, color = T.dim, wrap = true, height = 60 })

        local god = section_card(root, "GOD HIJACK", "one-click full takeover")
        widget_button(god, "⚡ RUN GOD HIJACK", {
            height = 40, bg = T.danger, hover = T.danger2, color = T.onAccent,
            border_col = T.danger2, border_thick = 2,
            onClick = function() task.spawn(function() god_hijack(log) end) end })

        local xmap = section_card(root, "CROSS-MAP PAYLOAD", "fire tag A on prompt B")
        local tag_row = mk("Frame", { Size = UDim2.new(1,0,0,28), BackgroundTransparency = 1 }, xmap)
        mk("TextLabel", { Size = UDim2.new(0,44,1,0), BackgroundTransparency = 1,
            Font = FONTS, TextSize = SZ_LABEL, TextColor3 = T.dim,
            TextXAlignment = Enum.TextXAlignment.Left, Text = "TAG" }, tag_row)
        local tag_box = widget_input(tag_row, S.hijack_target_tag, { width = 200, height = 24 })
        tag_box.Size = UDim2.new(0,200,0,24); tag_box.Position = UDim2.new(0,44,0.5,-12)
        tag_box:GetPropertyChangedSignal("Text"):Connect(function() S.hijack_target_tag = tag_box.Text end)

        local preset_row = mk("Frame", { Size = UDim2.new(1,0,0,0),
            AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, xmap)
        mk("UIGridLayout", { CellSize = UDim2.new(0.33,-3,0,26), CellPadding = UDim.new(0,4,0,4),
            SortOrder = Enum.SortOrder.LayoutOrder }, preset_row)
        for i, tg in ipairs(SERVER_TAGS) do
            local b = mk("TextButton", { BackgroundColor3 = T.bg2, BorderSizePixel = 0,
                Font = FONT, TextSize = SZ_TINY, TextColor3 = T.text2,
                TextTruncate = Enum.TextTruncate.AtEnd,
                Text = tg, AutoButtonColor = false, LayoutOrder = i }, preset_row)
            corner(b, 4); stroke(b, T.border, 1); hoverTween(b, T.bg2, T.bgHover)
            b.MouseButton1Click:Connect(function()
                tag_box.Text = tg; S.hijack_target_tag = tg end)
        end

        widget_label(xmap, "PAYLOAD PROMPT — scan then tap a row",
            { size = SZ_TINY, color = T.dim, height = 14 })
        local search_box = widget_input(xmap, "", { placeholder = "filter", height = 24 })
        local payload_label = widget_label(xmap, "payload: — none —",
            { size = SZ_TINY, color = T.accent, height = 16 })
        local plist = mk("ScrollingFrame", { Size = UDim2.new(1,0,0,140),
            BackgroundColor3 = T.bg, BorderSizePixel = 0,
            ScrollBarThickness = 6, ScrollBarImageColor3 = T.accent,
            CanvasSize = UDim2.new(0,0,0,0), AutomaticCanvasSize = Enum.AutomaticSize.Y }, xmap)
        corner(plist, 4); stroke(plist, T.border, 1)
        mk("UIListLayout", { Padding = UDim.new(0,1), SortOrder = Enum.SortOrder.LayoutOrder }, plist)
        pad(plist, 2, 2, 2, 2)

        local function refresh_payload_list()
            for _, c in ipairs(plist:GetChildren()) do
                if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end
            end
            local q = string.lower(search_box.Text or "")
            local shown = 0
            for _, p in ipairs(S.prompts) do
                local root_inst = get_prompt_root(p)
                local path = root_inst and root_inst:GetFullName() or p:GetFullName()
                if q == "" or string.find(string.lower(path), q, 1, true) then
                    local sel = (p == S.hijack_payload)
                    local row = mk("TextButton", { Size = UDim2.new(1,0,0,24),
                        BackgroundColor3 = sel and T.bg4 or T.bg,
                        BorderSizePixel = 0, Font = FONT, TextSize = SZ_TINY,
                        TextColor3 = sel and T.accent or T.text2,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        Text = "  " .. path, AutoButtonColor = false,
                        TextTruncate = Enum.TextTruncate.AtEnd }, plist)
                    row.MouseButton1Click:Connect(function()
                        S.hijack_payload = p
                        payload_label.Text = "payload: " .. p.Name
                        refresh_payload_list()
                    end)
                    shown += 1
                    if shown >= 200 then break end
                end
            end
            if shown == 0 then
                mk("TextLabel", { Size = UDim2.new(1,0,0,24), BackgroundTransparency = 1,
                    Font = FONT, TextSize = SZ_TINY, TextColor3 = T.dim,
                    Text = "  no prompts — scan first" }, plist)
            end
        end
        S.refresh_payload_list = refresh_payload_list
        search_box:GetPropertyChangedSignal("Text"):Connect(refresh_payload_list)

        local scan_row = mk("Frame", { Size = UDim2.new(1,0,0,28), BackgroundTransparency = 1 }, xmap)
        mk("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal,
            Padding = UDim.new(0,6), SortOrder = Enum.SortOrder.LayoutOrder }, scan_row)
        widget_button(scan_row, "SCAN", { width = 0.5,
            onClick = function()
                scan_prompts(true)
                log(("scanned %d prompts"):format(#S.prompts), T.ok)
                refresh_payload_list()
                if S.refresh_prompt_list then S.refresh_prompt_list() end
            end })
        widget_button(scan_row, "CLEAR", { width = 0.5,
            onClick = function()
                S.hijack_payload = nil
                payload_label.Text = "payload: — none —"
                refresh_payload_list()
            end })

        widget_button(xmap, "⚡ FIRE TAG ON PAYLOAD", {
            height = 36, bg = T.accent2, hover = T.accent, color = T.onAccent,
            onClick = function()
                if not S.hijack_payload then log("no payload selected", T.danger); return end
                cross_map_fire(S.hijack_target_tag, S.hijack_payload)
            end })

        local bulk = section_card(root, "BULK FIRE", "")
        local bulk_grid = mk("Frame", { Size = UDim2.new(1,0,0,0),
            AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, bulk)
        mk("UIGridLayout", { CellSize = UDim2.new(0.33,-3,0,28), CellPadding = UDim2.new(0,4,0,4),
            SortOrder = Enum.SortOrder.LayoutOrder }, bulk_grid)
        local bulk_sel = {}
        for i, tg in ipairs(SERVER_TAGS) do
            bulk_sel[tg] = true
            local b = mk("TextButton", { BackgroundColor3 = T.accentDim, BorderSizePixel = 0,
                Font = FONT, TextSize = SZ_TINY, TextColor3 = T.accent,
                Text = "☑ " .. tg, AutoButtonColor = false, LayoutOrder = i }, bulk_grid)
            corner(b, 4); stroke(b, T.accent2, 1)
            b.MouseButton1Click:Connect(function()
                bulk_sel[tg] = not bulk_sel[tg]
                b.Text = (bulk_sel[tg] and "☑ " or "☐ ") .. tg
                b.BackgroundColor3 = bulk_sel[tg] and T.accentDim or T.bg2
                b.TextColor3 = bulk_sel[tg] and T.accent or T.text2
            end)
        end
        widget_button(bulk, "FIRE ALL SELECTED", {
            height = 34, bg = T.accent2, hover = T.accent, color = T.onAccent,
            onClick = function()
                task.spawn(function()
                    scan_prompts(true)
                    local tags = {}
                    for _, tg in ipairs(SERVER_TAGS) do if bulk_sel[tg] then table.insert(tags, tg) end end
                    log(("bulk fire: %d tags"):format(#tags), T.accent)
                    local report = bulk_hijack(tags, S.hijack_throttle)
                    for tg, r in pairs(report) do
                        log(("%s → %d ok / %d fail"):format(tg, r.ok, r.fail),
                            r.ok > 0 and T.ok or T.danger)
                    end
                end)
            end })

        local throttle_row = mk("Frame", { Size = UDim2.new(1,0,0,26), BackgroundTransparency = 1 }, bulk)
        mk("TextLabel", { Size = UDim2.new(0,120,1,0), BackgroundTransparency = 1,
            Font = FONTS, TextSize = SZ_TINY, TextColor3 = T.dim,
            TextXAlignment = Enum.TextXAlignment.Left, Text = "THROTTLE (s)" }, throttle_row)
        local throttle_box = widget_input(throttle_row, tostring(S.hijack_throttle), { width = 80 })
        throttle_box.Size = UDim2.new(0,80,0,22); throttle_box.Position = UDim2.new(0,120,0.5,-11)
        throttle_box:GetPropertyChangedSignal("Text"):Connect(function()
            local n = tonumber(throttle_box.Text)
            if n and n >= 0 then S.hijack_throttle = n end end)

        refresh_payload_list()
    end)

    -- DASHBOARD
    make_section("dashboard", "Dashboard", function(root)
        local hero = section_card(root, "QUICK ACTIONS", "")
        local grid = mk("Frame", { Size = UDim2.new(1,0,0,0),
            AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, hero)
        mk("UIGridLayout", { CellSize = UDim2.new(0.5,-4,0,40), CellPadding = UDim2.new(0,8,0,8),
            SortOrder = Enum.SortOrder.LayoutOrder }, grid)
        widget_button(grid, "TOGGLE ESP", {
            bg = S.esp_on and T.accentDim or T.bg2,
            onClick = function(btn)
                S.esp_on = not S.esp_on
                btn.BackgroundColor3 = S.esp_on and T.accentDim or T.bg2
                btn.TextColor3 = S.esp_on and T.accent or T.text
            end })
        widget_button(grid, "TOGGLE NOCLIP", {
            bg = S.noclip_on and T.accentDim or T.bg2,
            onClick = function(btn)
                S.noclip_on = not S.noclip_on
                if not S.noclip_on then un_noclip() end
                btn.BackgroundColor3 = S.noclip_on and T.accentDim or T.bg2
                btn.TextColor3 = S.noclip_on and T.accent or T.text
            end })
        widget_button(grid, "TOGGLE FLY (F)", {
            bg = S.fly_on and T.accentDim or T.bg2,
            onClick = function(btn)
                S.fly_on = not S.fly_on
                if S.fly_on then fly_on() else fly_off()
                    local h = get_humanoid(); if h then h.PlatformStand = false end end
                btn.BackgroundColor3 = S.fly_on and T.accentDim or T.bg2
                btn.TextColor3 = S.fly_on and T.accent or T.text
            end })
        widget_button(grid, "⚡ GOD HIJACK", {
            bg = T.danger, color = T.onAccent, hover = T.danger2,
            border_col = T.danger2, border_thick = 2,
            onClick = function() task.spawn(function() god_hijack(S.log) end) end })

        local stat = section_card(root, "SESSION", "")
        local function srow(label, fn, col)
            local row = mk("Frame", { Size = UDim2.new(1,0,0,22), BackgroundTransparency = 1 }, stat)
            mk("TextLabel", { Size = UDim2.new(0.55,0,1,0), BackgroundTransparency = 1,
                Font = FONTS, TextSize = SZ_TINY, TextColor3 = T.dim,
                TextXAlignment = Enum.TextXAlignment.Left, Text = label }, row)
            mk("TextLabel", { Size = UDim2.new(0.45,0,1,0), Position = UDim2.new(0.55,0,0,0),
                BackgroundTransparency = 1, Font = FONTB, TextSize = SZ_TINY,
                TextColor3 = col or T.text, TextXAlignment = Enum.TextXAlignment.Right,
                Text = tostring(fn()) }, row)
        end
        srow("place", function() return game.PlaceId end, T.accent)
        srow("net", function() return Net and "bound" or "unbound" end)
        srow("prompts", function() return #S.prompts end)
        srow("rank", function() return LP:GetAttribute("Rank") or 0 end)
        srow("scale", function() return math.floor(S.ui_scale * 100) .. "%" end, T.accent2)

        local binds = section_card(root, "BINDINGS", "")
        for _, kv in ipairs({ {"F1","toggle hub"},{"F","fly"},{"T","tp cursor"},{"F2","cmdr"} }) do
            local row = mk("Frame", { Size = UDim2.new(1,0,0,20), BackgroundTransparency = 1 }, binds)
            mk("TextLabel", { Size = UDim2.new(0,40,1,0), BackgroundTransparency = 1,
                Font = FONTB, TextSize = SZ_TINY, TextColor3 = T.accent,
                TextXAlignment = Enum.TextXAlignment.Left, Text = kv[1] }, row)
            mk("TextLabel", { Size = UDim2.new(1,-40,1,0), Position = UDim2.new(0,40,0,0),
                BackgroundTransparency = 1, Font = FONTS, TextSize = SZ_TINY,
                TextColor3 = T.text2, TextXAlignment = Enum.TextXAlignment.Left, Text = kv[2] }, row)
        end
    end)

    -- PLAYER
    make_section("player", "Player", function(root)
        local mv = section_card(root, "MOVEMENT", "client physics")
        widget_toggle(mv, "Noclip", S.noclip_on, function(v)
            S.noclip_on = v; if not v then un_noclip() end end)
        widget_toggle(mv, "Fly (F)", S.fly_on, function(v)
            S.fly_on = v
            if v then fly_on() else fly_off()
                local h = get_humanoid(); if h then h.PlatformStand = false end end end)
        widget_toggle(mv, "Freecam", S.freecam_on, function(v)
            S.freecam_on = v; if v then freecam_on() else freecam_off() end end)

        local sp = section_card(root, "SPEED / JUMP", "")
        local row = mk("Frame", { Size = UDim2.new(1,0,0,28), BackgroundTransparency = 1 }, sp)
        mk("TextLabel", { Size = UDim2.new(0,64,1,0), BackgroundTransparency = 1,
            Font = FONTS, TextSize = SZ_TINY, TextColor3 = T.dim,
            TextXAlignment = Enum.TextXAlignment.Left, Text = "SPEED" }, row)
        local spb = widget_input(row, tostring(CFG.speed_value), { width = 60, height = 24 })
        spb.Size = UDim2.new(0,60,0,24); spb.Position = UDim2.new(0,64,0.5,-12)
        mk("TextLabel", { Size = UDim2.new(0,60,1,0), Position = UDim2.new(0,132,0,0),
            BackgroundTransparency = 1, Font = FONTS, TextSize = SZ_TINY, TextColor3 = T.dim,
            TextXAlignment = Enum.TextXAlignment.Left, Text = "JUMP" }, row)
        local jpb = widget_input(row, tostring(CFG.jump_value), { width = 60, height = 24 })
        jpb.Size = UDim2.new(0,60,0,24); jpb.Position = UDim2.new(0,196,0.5,-12)
        spb:GetPropertyChangedSignal("Text"):Connect(function()
            local n = tonumber(spb.Text); if n then CFG.speed_value = n end end)
        jpb:GetPropertyChangedSignal("Text"):Connect(function()
            local n = tonumber(jpb.Text); if n then CFG.jump_value = n end end)
        widget_button(sp, "APPLY TO HUMANOID", {
            bg = T.accent2, hover = T.accent, color = T.onAccent, height = 32,
            onClick = function() apply_speed_jump(); S.log("applied", T.ok) end })
    end)

    -- TELEPORT
    make_section("teleport", "Teleport", function(root)
        local tp = section_card(root, "TELEPORT", "")
        widget_button(tp, "TP → CURSOR (T)", { height = 32, onClick = function()
            tp_to_cursor(); S.log("tp cursor", T.ok) end })
        local pl = section_card(root, "PLAYERS", "")
        local holder = mk("Frame", { Size = UDim2.new(1,0,0,0),
            AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, pl)
        mk("UIListLayout", { Padding = UDim.new(0,3), SortOrder = Enum.SortOrder.LayoutOrder }, holder)
        local btns = {}
        local function refresh()
            for _, b in btns do pcall(function() b:Destroy() end) end; btns = {}
            for _, plr in Players:GetPlayers() do
                if plr == LP then continue end
                local b = widget_button(holder, "→  " .. plr.Name, {
                    height = 28, size = SZ_TINY,
                    onClick = function()
                        if tp_to_player(plr.Name) then S.log("tp " .. plr.Name, T.ok)
                        else S.log("no HRP " .. plr.Name, T.danger) end
                    end })
                table.insert(btns, b)
            end
        end
        refresh()
        track(Players.PlayerAdded:Connect(function() task.wait(0.5); refresh() end))
        track(Players.PlayerRemoving:Connect(function() task.wait(0.1); refresh() end))
    end)

    -- VISUALS
    make_section("visuals", "Visuals", function(root)
        local esp = section_card(root, "ESP", "")
        widget_toggle(esp, "Enable ESP", S.esp_on, function(v) S.esp_on = v end)
        widget_toggle(esp, "Players", S.esp_players, function(v) S.esp_players = v end)
        widget_toggle(esp, "Vehicles", S.esp_vehicles, function(v) S.esp_vehicles = v end)
        local snd = section_card(root, "AUDIO", "")
        widget_toggle(snd, "Sound rolloff boost", S.sound_on, function(v) S.sound_on = v end)
        widget_toggle(snd, "Swap engines → V12", S.swap_engine, function(v) S.swap_engine = v end)
    end)

    -- PROMPTS
    make_section("prompts", "Prompts", function(root)
        local tag_card = section_card(root, "TAG", "")
        local tag_box = widget_input(tag_card, S.tag, { placeholder = "tag", height = 26 })
        tag_box:GetPropertyChangedSignal("Text"):Connect(function() S.tag = tag_box.Text end)
        local preset_row = mk("Frame", { Size = UDim2.new(1,0,0,0),
            AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, tag_card)
        mk("UIGridLayout", { CellSize = UDim2.new(0.33,-4,0,26), CellPadding = UDim.new(0,4,0,4),
            SortOrder = Enum.SortOrder.LayoutOrder }, preset_row)
        for i, tg in ipairs(SERVER_TAGS) do
            local b = mk("TextButton", { BackgroundColor3 = T.bg2, BorderSizePixel = 0,
                Font = FONT, TextSize = SZ_TINY, TextColor3 = T.text2,
                TextTruncate = Enum.TextTruncate.AtEnd,
                Text = tg, AutoButtonColor = false, LayoutOrder = i }, preset_row)
            corner(b, 4); stroke(b, T.border, 1); hoverTween(b, T.bg2, T.bgHover)
            b.MouseButton1Click:Connect(function() tag_box.Text = tg; S.tag = tg end)
        end
        for i, tg in ipairs(CLIENT_TAGS) do
            local b = mk("TextButton", { BackgroundColor3 = T.bg3, BorderSizePixel = 0,
                Font = FONT, TextSize = SZ_TINY, TextColor3 = T.dim,
                TextTruncate = Enum.TextTruncate.AtEnd,
                Text = tg, AutoButtonColor = false, LayoutOrder = i + 10 }, preset_row)
            corner(b, 4); stroke(b, T.border, 1); hoverTween(b, T.bg3, T.bgHover)
            b.MouseButton1Click:Connect(function() tag_box.Text = tg; S.tag = tg end)
        end

        local target = section_card(root, "TARGET PROMPT", "")
        local selLabel = widget_label(target, "selected: — none —", { size = SZ_TINY, color = T.dim, height = 16 })
        local list = mk("ScrollingFrame", { Size = UDim2.new(1,0,0,130), BackgroundColor3 = T.bg,
            BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = T.accent,
            CanvasSize = UDim2.new(0,0,0,0), AutomaticCanvasSize = Enum.AutomaticSize.Y }, target)
        corner(list, 4); stroke(list, T.border, 1)
        mk("UIListLayout", { Padding = UDim.new(0,1), SortOrder = Enum.SortOrder.LayoutOrder }, list)
        pad(list, 2, 2, 2, 2)
        local function refresh_list()
            for _, c in ipairs(list:GetChildren()) do
                if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end
            end
            for _, p in ipairs(S.prompts) do
                local sel = (p == S.prompt)
                local row = mk("TextButton", { Size = UDim2.new(1,0,0,24),
                    BackgroundColor3 = sel and T.bg4 or T.bg, BorderSizePixel = 0,
                    Font = FONT, TextSize = SZ_TINY, TextColor3 = sel and T.accent or T.text2,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    Text = "  " .. p:GetFullName(), AutoButtonColor = false,
                    TextTruncate = Enum.TextTruncate.AtEnd }, list)
                row.MouseButton1Click:Connect(function()
                    S.prompt = p; selLabel.Text = "selected: " .. p.Name
                    refresh_list()
                end)
            end
        end
        S.refresh_prompt_list = refresh_list
        widget_button(target, "SCAN WORKSPACE", { height = 30, onClick = function()
            scan_prompts(true); S.log(("scanned %d"):format(#S.prompts), T.ok); refresh_list() end })

        local fire = section_card(root, "EXECUTE", "")
        widget_button(fire, "FIRE tag+prompt", {
            height = 36, bg = T.accent2, hover = T.accent, color = T.onAccent,
            onClick = function()
                local p = pick_prompt()
                if not p then S.log("no prompt", T.danger); return end
                hijack_fire(S.tag, p)
            end })
        widget_toggle(fire, "Spam loop", S.spam, function(v) S.spam = v; if v then start_spam() end end)
        local irow = mk("Frame", { Size = UDim2.new(1,0,0,28), BackgroundTransparency = 1 }, fire)
        mk("TextLabel", { Size = UDim2.new(0,110,1,0), BackgroundTransparency = 1,
            Font = FONTS, TextSize = SZ_TINY, TextColor3 = T.dim,
            TextXAlignment = Enum.TextXAlignment.Left, Text = "INTERVAL (s)" }, irow)
        local ibox = widget_input(irow, tostring(S.spam_interval), { width = 90, height = 24 })
        ibox.Size = UDim2.new(0,90,0,24); ibox.Position = UDim2.new(0,110,0.5,-12)
        ibox:GetPropertyChangedSignal("Text"):Connect(function()
            local n = tonumber(ibox.Text); if n and n >= 0.02 then S.spam_interval = n end end)

        local auto = section_card(root, "AUTO NEAREST", "")
        widget_toggle(auto, "Auto-fire nearest every 0.2s", S.auto_prompt, function(v) S.auto_prompt = v end)

        local hold = section_card(root, "HOLD TRIGGER", "")
        widget_button(hold, "HOLD SELECTED PROMPT", { height = 32, onClick = function()
            local p = S.prompt
            if not p then S.log("no prompt", T.danger); return end
            pcall(function()
                p:InputHoldBegin(); task.wait((p.HoldDuration or 0) + 0.05); p:InputHoldEnd()
            end)
            S.log("hold fired on " .. p.Name, T.ok)
        end })
        refresh_list()
    end)

    -- EXPLOITS
    make_section("exploits", "Exploits", function(root)
        local rk = section_card(root, "RANK SPOOF", "dump d2376fca…")
        widget_label(rk, "Sets LocalPlayer.Rank client-side. Cmdr server permission is separate.",
            { size = SZ_TINY, color = T.dim, wrap = true, height = 30 })
        local row = mk("Frame", { Size = UDim2.new(1,0,0,28), BackgroundTransparency = 1 }, rk)
        mk("TextLabel", { Size = UDim2.new(0,60,1,0), BackgroundTransparency = 1,
            Font = FONTS, TextSize = SZ_TINY, TextColor3 = T.dim,
            TextXAlignment = Enum.TextXAlignment.Left, Text = "RANK" }, row)
        local rank_box = widget_input(row, "99", { width = 90, height = 24 })
        rank_box.Size = UDim2.new(0,90,0,24); rank_box.Position = UDim2.new(0,60,0.5,-12)
        widget_button(rk, "SET RANK", { height = 30, onClick = function()
            local n = tonumber(rank_box.Text) or 99
            spoof_rank(n); S.log(("rank = %d"):format(n), T.ok) end })
        widget_button(rk, "CLEAR RANK", { height = 30, onClick = function()
            clear_rank(); S.log("rank cleared", T.ok) end })

        local dd = section_card(root, "PROMPT GATE CLEAR", "dump fad2e0a8…")
        widget_label(dd, "Clears DenyPrompt_* / DestroyPrompt_* client attrs; re-enables prompts.",
            { size = SZ_TINY, color = T.dim, wrap = true, height = 30 })
        widget_button(dd, "CLEAR ATTRS", { height = 30, onClick = function()
            local n = clear_deny_destroy(); S.log(("cleared %d"):format(n), T.ok) end })
        widget_button(dd, "RE-ENABLE PROMPTS", { height = 30, onClick = function()
            local n = re_enable_prompts(); S.log(("enabled %d"):format(n), T.ok) end })
    end)

    -- GAME UI
    make_section("gameui", "Game UI", function(root)
        local c = section_card(root, "INTERNAL UIS", "")
        widget_button(c, "OPEN GARAGE PC", { height = 32, onClick = function()
            open_garage_pc(); S.log("garage PC opened", T.ok) end })
        widget_button(c, "OPEN MARKETPLACE", { height = 32, onClick = function()
            open_marketplace(); S.log("marketplace opened", T.ok) end })
        widget_button(c, "OPEN TELEPORT UI", { height = 32, onClick = function()
            open_teleport(); S.log("teleport UI opened", T.ok) end })
        local cm = section_card(root, "CMDR", "")
        widget_button(cm, "OPEN CMDR (F2)", { height = 32, onClick = function()
            local CmdrClient = ReplicatedStorage:FindFirstChild("CmdrClient")
            if not CmdrClient then S.log("CmdrClient not found", T.danger); return end
            local ok, m = pcall(require, CmdrClient)
            if not ok or not m then S.log("require failed", T.danger); return end
            pcall(function() m:SetEnabled(true) end)
            pcall(function() m:Toggle() end)
            S.log("Cmdr toggled", T.ok)
        end })
    end)

    -- RECON
    make_section("recon", "Recon", function(root)
        local tags = section_card(root, "TAG INVENTORY", "")
        widget_button(tags, "SCAN ALL TAGS", { height = 32, onClick = function()
            scan_prompts(true)
            local counts = {}
            for tag, ps in pairs(S.prompt_cache.by_tag) do counts[tag] = #ps end
            local arr = {}
            for t, n in pairs(counts) do table.insert(arr, ("%s(%d)"):format(t, n)) end
            table.sort(arr)
            S.log(#arr > 0 and ("tags: " .. table.concat(arr, "  ")) or "tags: (none)", T.ok)
        end })
        local dump = section_card(root, "RECON DUMP", "")
        widget_button(dump, "PRINT RECON", { height = 32, onClick = function()
            S.log("RECON: " .. HttpService:JSONEncode({
                placeId = game.PlaceId,
                netRemoteKey = "ProximityPromptTriggered",
                netLibraryPath = "ReplicatedStorage.Shared.Net",
                serverTags = SERVER_TAGS, clientTags = CLIENT_TAGS,
                promptCount = #S.prompts, mobile = S.mobile, scale = S.ui_scale,
            }), T.ok)
        end })
    end)

    -- SETTINGS (with mobile scale slider)
    make_section("settings", "Settings", function(root)
        local cfg = section_card(root, "UI SCALE", S.mobile and "mobile: 55–85%" or "desktop: fixed at 100%")
        local scale_row = mk("Frame", { Size = UDim2.new(1,0,0,40), BackgroundTransparency = 1 }, cfg)
        local scale_label = mk("TextLabel", { Size = UDim2.new(0, 100, 1, 0),
            BackgroundTransparency = 1, Font = FONTB, TextSize = SZ_LABEL,
            TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left,
            Text = math.floor(S.ui_scale * 100) .. "%" }, scale_row)
        local minus_btn = mk("TextButton", { Size = UDim2.fromOffset(32, 32),
            Position = UDim2.new(0.4, 0, 0.5, -16), BackgroundColor3 = T.bg2,
            BorderSizePixel = 0, Font = FONTB, TextSize = 18,
            TextColor3 = T.text, Text = "−", AutoButtonColor = false }, scale_row)
        corner(minus_btn, 4); stroke(minus_btn, T.border, 1)
        local plus_btn = mk("TextButton", { Size = UDim2.fromOffset(32, 32),
            Position = UDim2.new(0.4, 40, 0.5, -16), BackgroundColor3 = T.bg2,
            BorderSizePixel = 0, Font = FONTB, TextSize = 18,
            TextColor3 = T.text, Text = "+", AutoButtonColor = false }, scale_row)
        corner(plus_btn, 4); stroke(plus_btn, T.border, 1)
        local function apply_scale()
            if S.win_scale then S.win_scale.Scale = S.ui_scale end
            if S.pill_scale then S.pill_scale.Scale = math.max(S.ui_scale, 0.85) end
            scale_label.Text = math.floor(S.ui_scale * 100) .. "%"
        end
        minus_btn.MouseButton1Click:Connect(function()
            S.ui_scale = math.clamp(S.ui_scale - 0.05, 0.5, 1.0)
            apply_scale()
        end)
        plus_btn.MouseButton1Click:Connect(function()
            S.ui_scale = math.clamp(S.ui_scale + 0.05, 0.5, 1.0)
            apply_scale()
        end)
        widget_button(cfg, "RESET TO AUTO", { height = 28, onClick = function()
            S.ui_scale = compute_scale(Workspace.CurrentCamera.ViewportSize)
            apply_scale()
        end })

        local cfg2 = section_card(root, "CONFIG", "live")
        for _, r in ipairs({
            {"speed", CFG.speed_value, function(v) CFG.speed_value = v; apply_speed_jump() end},
            {"jump", CFG.jump_value, function(v) CFG.jump_value = v; apply_speed_jump() end},
            {"fly", CFG.fly_speed, function(v) CFG.fly_speed = v end},
            {"sound", CFG.sound_rolloff, function(v) CFG.sound_rolloff = v end},
        }) do
            local row = mk("Frame", { Size = UDim2.new(1,0,0,28), BackgroundTransparency = 1 }, cfg2)
            mk("TextLabel", { Size = UDim2.new(0,90,1,0), BackgroundTransparency = 1,
                Font = FONTS, TextSize = SZ_TINY, TextColor3 = T.dim,
                TextXAlignment = Enum.TextXAlignment.Left, Text = r[1] }, row)
            local box = widget_input(row, tostring(r[2]), { width = 110, height = 24 })
            box.Size = UDim2.new(0,110,0,24); box.Position = UDim2.new(1,-110,0.5,-12)
            box:GetPropertyChangedSignal("Text"):Connect(function()
                local n = tonumber(box.Text); if n then r[3](n) end end)
        end
        widget_button(root, "UNLOAD HUB", {
            height = 34, bg = T.danger, hover = T.danger2, color = T.onAccent,
            onClick = function() destroy() end })
    end)

    -- initial section
    S.current_section = "critical"
    section_frames["critical"].Visible = true
    section_buttons["critical"].TextColor3 = T.accent
    section_buttons["critical"].BackgroundColor3 = T.bg3
    local st = section_buttons["critical"]:FindFirstChild("Stripe"); if st then st.Visible = true end

    -- clamp on screen after size settles
    task.defer(function()
        local abs = win.AbsoluteSize
        local vp = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
        if abs.X > vp.X * 0.98 or abs.Y > vp.Y * 0.98 then
            local s = math.min((vp.X * 0.95) / (abs.X / S.ui_scale), (vp.Y * 0.95) / (abs.Y / S.ui_scale))
            S.ui_scale = math.clamp(s, 0.45, 1.0)
            if S.win_scale then S.win_scale.Scale = S.ui_scale end
        end
    end)

    return gui
end

-- ============================================================
-- BINDS
-- ============================================================
local function bind_input()
    track(UserInputService.InputBegan:Connect(function(input, processed)
        if processed then return end
        if input.KeyCode == CFG.bind_toggle_ui then
            if S.gui then S.gui.Enabled = not S.gui.Enabled end
        elseif input.KeyCode == CFG.bind_fly then
            S.fly_on = not S.fly_on
            if S.fly_on then fly_on() else fly_off()
                local h = get_humanoid(); if h then h.PlatformStand = false end end
        elseif input.KeyCode == CFG.bind_tp_cursor then
            tp_to_cursor()
        end
    end))
end

-- ============================================================
-- DESTROY
-- ============================================================
function destroy()
    stop_loops()
    for _, c in S.conns do pcall(function() c:Disconnect() end) end
    S.conns = {}
    fly_off(); freecam_off()
    if S.spam_thread then pcall(function() task.cancel(S.spam_thread) end); S.spam_thread = nil end
    for i in S.highlights do clear_esp_for(i) end
    if S.gui then pcall(function() S.gui:Destroy() end); S.gui = nil end
    if getgenv then getgenv().JM_CHEAT = nil end
end
S.Destroy = destroy

-- ============================================================
-- BOOT (with diagnostics)
-- ============================================================
local function boot_step(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        warn("[JM_CHEAT] BOOT FAILED at step: " .. name)
        warn("[JM_CHEAT] error: " .. tostring(err))
        return false
    end
    print(("[JM_CHEAT] boot: %s OK  (mode=%s scale=%.2f)"):format(
        name, S.mobile and "mobile" or "desktop", S.ui_scale))
    return true
end

if not boot_step("refresh_modules", refresh_modules) then return end
if not boot_step("build_gui", build_gui) then return end
if not boot_step("bind_input", bind_input) then return end
if not boot_step("start_loops", start_loops) then return end

task.spawn(function()
    while true do
        task.wait(2)
        pcall(refresh_modules)
        pcall(apply_speed_jump)
    end
end)

if getgenv then getgenv().JM_CHEAT = S end
if S.log then
    S.log(("JM_CHEAT v6 ready · %s · scale %.0f%%"):format(
        S.mobile and "mobile" or "desktop", S.ui_scale * 100), T.ok)
    S.log("Settings → UI SCALE to fine-tune (55–100%)", T.dim)
end
