-- language: Luau, file: dd_auction_dump.lua, runtime: Roblox client (Delta), target: Junk Mechanics auction
-- Captures everything during an auction open, writes to .lua for analysis.
-- Crash-safe: no hookmetamethod, no recursion, remote hooks are dedup-tracked.

local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local CollectionService  = game:GetService("CollectionService")
local Workspace          = game:GetService("Workspace")
local LP                 = Players.LocalPlayer
local PG                 = LP:WaitForChild("PlayerGui")

-- ============================================================
-- CONFIG
-- ============================================================
local MAX_TREE_DEPTH   = 10
local MAX_TREE_NODES   = 5000
local MAX_SER_DEPTH    = 8
local CAPTURE_SECONDS  = 45        -- auto-stop safety

local ok, Config = pcall(function()
    return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data")
        :WaitForChild("Auctions"):WaitForChild("Config"))
end)
local PROMPT_TAG  = ok and Config.World.PromptTag or "GaragePrompt"
local GARAGE_NAME = ok and Config.World.GarageName or "Garage"

-- ============================================================
-- SERIALIZER
-- ============================================================
local function q(s) return string.format("%q", s) end

local function ser(v, depth, seen)
    depth = depth or 0; seen = seen or {}
    local tv = typeof(v)
    if tv == "nil"     then return "nil" end
    if tv == "boolean" then return tostring(v) end
    if tv == "number"  then
        if v ~= v then return "0/0" end
        if v == math.huge then return "1/0" end
        if v == -math.huge then return "-1/0" end
        return tostring(v)
    end
    if tv == "string"  then return q(v) end
    if tv == "Vector3" then return ("{__vec3={x=%s,y=%s,z=%s}}"):format(v.X, v.Y, v.Z) end
    if tv == "Vector2" then return ("{__vec2={x=%s,y=%s}}"):format(v.X, v.Y) end
    if tv == "Color3"  then return ("{__color3={r=%s,g=%s,b=%s}}"):format(v.R, v.G, v.B) end
    if tv == "CFrame"  then
        local p = v.Position
        return ("{__cframe={pos={x=%s,y=%s,z=%s}}}"):format(p.X, p.Y, p.Z)
    end
    if tv == "EnumItem" then return ("{__enum=%s}"):format(q(tostring(v))) end
    if tv == "Instance" then return ("{__inst=%s,__class=%s}"):format(q(v:GetFullName()), q(v.ClassName)) end
    if tv == "table" then
        if depth >= MAX_SER_DEPTH then return "{__truncated=true}" end
        if seen[v] then return "{__cycle=true}" end
        seen[v] = true
        local parts = {}
        local n = #v
        for i = 1, n do parts[#parts+1] = ser(v[i], depth+1, seen) end
        for k, val in pairs(v) do
            if type(k) ~= "number" or k > n then
                local ks
                if type(k) == "string" then ks = "["..q(k).."]"
                elseif type(k) == "number" then ks = "["..tostring(k).."]"
                else ks = "["..ser(k, depth+1, seen).."]" end
                parts[#parts+1] = ks.."="..ser(val, depth+1, seen)
            end
        end
        seen[v] = nil
        return "{"..table.concat(parts, ",").."}"
    end
    return ("{__unknown=%s}"):format(q(tostring(tv)))
end

-- ============================================================
-- SNAPSHOT
-- ============================================================
local function attrsOf(inst)
    local out = {}
    for k, v in pairs(inst:GetAttributes()) do out[k] = v end
    return out
end

local function snapshotInstance(root)
    local count, truncated = 0, false
    local function walk(inst, depth)
        if count >= MAX_TREE_NODES then truncated = true; return nil end
        count = count + 1
        local node = { class = inst.ClassName, name = inst.Name, attrs = attrsOf(inst) }
        if inst:IsA("BasePart") then
            node.pos, node.size = inst.Position, inst.Size
        elseif inst:IsA("Model") then
            local ok2, piv = pcall(function() return inst:GetPivot().Position end)
            if ok2 then node.pivot = piv end
        end
        if depth < MAX_TREE_DEPTH then
            local kids = inst:GetChildren()
            if #kids > 0 then
                node.children = {}
                for _, c in kids do
                    local cn = walk(c, depth+1)
                    if cn then node.children[#node.children+1] = cn end
                end
            end
        else truncated = true end
        return node
    end
    local tree = walk(root, 0)
    if truncated then tree.__truncated = true; tree.__nodeCount = count end
    return tree
end

-- ============================================================
-- SESSION
-- ============================================================
local session = nil
local function nowMs() return math.floor(tick() * 1000) end
local function logEvent(e) if session then e.t = nowMs() - session.startMs; session.events[#session.events+1] = e end end

-- ============================================================
-- GARAGE ID
-- ============================================================
local function findGarage(prompt)
    return prompt:FindFirstAncestor(GARAGE_NAME) or prompt:FindFirstAncestorOfClass("Model")
end

local function garageOf(inst)
    local cur = inst
    while cur and cur ~= Workspace do
        if cur:IsA("Model") then
            for _, p in cur:GetDescendants() do
                if p:IsA("ProximityPrompt") and CollectionService:HasTag(p, PROMPT_TAG) then
                    return cur
                end
            end
        end
        cur = cur.Parent
    end
    return nil
end

-- ============================================================
-- HOOKS
-- ============================================================
local activeConns = {}
local function track(c) activeConns[#activeConns+1] = c; return c end
local hookedRemotes = {}   -- persistent across sessions; prevents double-hook

local function installHooks()
    local function hookPrompt(p)
        track(p.Triggered:Connect(function()
            local g = findGarage(p)
            logEvent({ kind = "prompt_triggered", garage = g and g:GetFullName(), prompt = p:GetFullName() })
        end))
    end
    for _, p in CollectionService:GetTagged(PROMPT_TAG) do
        if p:IsA("ProximityPrompt") then hookPrompt(p) end
    end
    track(CollectionService:GetInstanceAddedSignal(PROMPT_TAG):Connect(function(obj)
        if obj:IsA("ProximityPrompt") then hookPrompt(obj) end
    end))

    track(Workspace.DescendantAdded:Connect(function(inst)
        local g = garageOf(inst)
        local vv = inst:FindFirstAncestor("VehicleViews")
        if g or vv then
            logEvent({
                kind = "added",
                parent = inst.Parent and inst.Parent:GetFullName(),
                name = inst.Name,
                class = inst.ClassName,
                underGarage = g and g:GetFullName(),
                underVehicleViews = vv and true or nil,
                snapshot = snapshotInstance(inst),
            })
        end
    end))

    if hookfunction then
        local function tryHook(inst)
            if hookedRemotes[inst] then return end
            hookedRemotes[inst] = true
            local ok1 = pcall(function()
                if inst:IsA("RemoteEvent") then
                    local old = hookfunction(inst.FireServer, function(self, ...)
                        if session then
                            local args = table.pack(...)
                            local out = {}
                            for i = 1, args.n do out[i] = args[i] end
                            logEvent({ kind = "remote_fire", remote = self:GetFullName(), nargs = args.n, args = out })
                        end
                        return old(self, ...)
                    end)
                    if ok1 then logEvent({ kind = "hooked", remote = inst:GetFullName(), type = "FireServer" }) end
                elseif inst:IsA("RemoteFunction") then
                    local old = hookfunction(inst.InvokeServer, function(self, ...)
                        if session then
                            local args = table.pack(...)
                            local out = {}
                            for i = 1, args.n do out[i] = args[i] end
                            logEvent({ kind = "remote_invoke", remote = self:GetFullName(), nargs = args.n, args = out })
                        end
                        return old(self, ...)
                    end)
                    if ok1 then logEvent({ kind = "hooked", remote = inst:GetFullName(), type = "InvokeServer" }) end
                end
            end)
        end

        for _, inst in ReplicatedStorage:GetDescendants() do
            if inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") then
                local ok2 = pcall(tryHook, inst)
            end
        end
        track(ReplicatedStorage.DescendantAdded:Connect(function(inst)
            if inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") then
                pcall(tryHook, inst)
            end
        end))
    else
        logEvent({ kind = "warn", msg = "hookfunction unavailable; remote traffic not captured" })
    end
end

local function teardown()
    for _, c in activeConns do pcall(function() c:Disconnect() end) end
    activeConns = {}
end

-- ============================================================
-- DIFF
-- ============================================================
local function treePaths(tree, prefix, out)
    out = out or {}
    if not tree then return out end
    out[#out+1] = { path = prefix, class = tree.class, name = tree.name, attrs = tree.attrs }
    if tree.children then for _, c in tree.children do treePaths(c, prefix.."/"..c.name, out) end end
    return out
end

local function diffTrees(before, after)
    local b, a = treePaths(before, ""), treePaths(after, "")
    local bSet, aSet = {}, {}
    for _, e in b do bSet[e.path] = true end
    for _, e in a do aSet[e.path] = true end
    local added, removed = {}, {}
    for _, e in a do if not bSet[e.path] then added[#added+1] = e end end
    for _, e in b do if not aSet[e.path] then removed[#removed+1] = e end end
    return { added = added, removed = removed }
end

-- ============================================================
-- START / STOP
-- ============================================================
local function startCapture()
    if session then warn("[DD] already capturing"); return end
    session = {
        startMs = nowMs(),
        startTime = os.date("%Y-%m-%d %H:%M:%S"),
        placeId = game.PlaceId,
        jobId = game.JobId,
        baseline = {},
        events = {},
    }

    for _, p in CollectionService:GetTagged(PROMPT_TAG) do
        local g = p:FindFirstAncestor(GARAGE_NAME) or p:FindFirstAncestorOfClass("Model")
        if g then session.baseline[g:GetFullName()] = snapshotInstance(g) end
    end
    local vv = Workspace:FindFirstChild("VehicleViews")
    if vv then session.baseline["VehicleViews"] = snapshotInstance(vv) end

    installHooks()
    if _G.DD_UI then _G.DD_UI.setStatus("● CAPTURING…") end
    print("[DD] capture started · open a garage now")
    task.delay(CAPTURE_SECONDS, function()
        if session and _G.DD and _G.DD.stop then
            print("[DD] auto-stop after "..CAPTURE_SECONDS.."s")
            _G.DD.stop()
        end
    end)
end

local function stopCapture()
    if not session then warn("[DD] not capturing"); return end
    local s = session
    session = nil
    teardown()

    s.endMs = nowMs()
    s.durationMs = s.endMs - s.startMs
    s.final, s.diffs = {}, {}

    for _, p in CollectionService:GetTagged(PROMPT_TAG) do
        local g = p:FindFirstAncestor(GARAGE_NAME) or p:FindFirstAncestorOfClass("Model")
        if g then
            local path = g:GetFullName()
            s.final[path] = snapshotInstance(g)
            if s.baseline[path] then
                s.diffs[path] = diffTrees(s.baseline[path], s.final[path])
            else
                s.diffs[path] = { added = treePaths(s.final[path], ""), removed = {} }
            end
        end
    end
    local vv = Workspace:FindFirstChild("VehicleViews")
    if vv then
        s.final["VehicleViews"] = snapshotInstance(vv)
        if s.baseline["VehicleViews"] then
            s.diffs["VehicleViews"] = diffTrees(s.baseline["VehicleViews"], s.final["VehicleViews"])
        end
    end

    local ts = os.date("%Y%m%d_%H%M%S")
    local path = "dd_auction_dump_"..ts..".lua"
    local content = "return "..ser(s).."\n"
    local written, writtenPath = false, nil

    if writefile then
        local okW = pcall(writefile, path, content)
        if okW then written, writtenPath = true, path
        else warn("[DD] writefile failed — check executor permissions") end
    end
    if not written then
        _G.DD_LAST_DUMP = s
        warn("[DD] writefile unavailable; dump stored in _G.DD_LAST_DUMP")
    end

    local eventN = #s.events
    local diffN = 0
    for _ in pairs(s.diffs) do diffN = diffN + 1 end

    if _G.DD_UI then _G.DD_UI.setStatus("■ STOPPED · "..(writtenPath or "console")) end
    print(("[DD] capture complete · %d events · %d diffs · file: %s"):format(eventN, diffN, writtenPath or "(not written)"))
    if writtenPath then
        print("[DD] send me the contents of: "..writtenPath)
    end
end

-- ============================================================
-- UI
-- ============================================================
local function buildUI()
    local old = PG:FindFirstChild("DD_AuctionDumpUI")
    if old then old:Destroy() end
    local gui = Instance.new("ScreenGui")
    gui.Name = "DD_AuctionDumpUI"; gui.ResetOnSpawn = false; gui.Parent = PG

    local f = Instance.new("Frame", gui)
    f.Name = "Panel"
    f.Size = UDim2.new(0, 230, 0, 140)
    f.Position = UDim2.new(1, -250, 0, 20)
    f.BackgroundColor3 = Color3.fromRGB(12, 12, 18)
    f.BorderSizePixel = 0; f.Active = true; f.Draggable = true
    Instance.new("UICorner", f).CornerRadius = UDim.new(0, 8)
    local st = Instance.new("UIStroke", f); st.Color = Color3.fromRGB(69,255,171); st.Thickness = 2
    local pad = Instance.new("UIPadding", f)
    pad.PaddingTop = UDim.new(0,8); pad.PaddingBottom = UDim.new(0,8)
    pad.PaddingLeft = UDim.new(0,8); pad.PaddingRight = UDim.new(0,8)

    local title = Instance.new("TextLabel", f)
    title.Size = UDim2.new(1,0,0,20); title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBold; title.TextSize = 13
    title.TextColor3 = Color3.fromRGB(69,255,171)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "DD · AUCTION DUMP"

    local status = Instance.new("TextLabel", f)
    status.Name = "Status"; status.Size = UDim2.new(1,0,0,16)
    status.Position = UDim2.new(0,0,0,24); status.BackgroundTransparency = 1
    status.Font = Enum.Font.Code; status.TextSize = 11
    status.TextColor3 = Color3.fromRGB(220,220,220)
    status.TextXAlignment = Enum.TextXAlignment.Left
    status.Text = "idle"

    local function mkBtn(name, text, y, col)
        local b = Instance.new("TextButton", f)
        b.Name = name; b.Size = UDim2.new(1,0,0,24)
        b.Position = UDim2.new(0,0,0,y)
        b.BackgroundColor3 = col; b.BorderSizePixel = 0
        b.Font = Enum.Font.GothamBold; b.TextSize = 12
        b.TextColor3 = Color3.new(0,0,0); b.Text = text
        Instance.new("UICorner", b).CornerRadius = UDim.new(0,6)
        return b
    end
    local startBtn = mkBtn("Start", "▶  START", 44, Color3.fromRGB(69,255,171))
    local stopBtn  = mkBtn("Stop",  "■  STOP",  72, Color3.fromRGB(255,90,90))
    local info     = Instance.new("TextLabel", f)
    info.Size = UDim2.new(1,0,0,20); info.Position = UDim2.new(0,0,0,100)
    info.BackgroundTransparency = 1
    info.Font = Enum.Font.Code; info.TextSize = 10
    info.TextColor3 = Color3.fromRGB(150,150,160)
    info.TextXAlignment = Enum.TextXAlignment.Left
    info.Text = "START → open a garage → STOP"

    startBtn.MouseButton1Click:Connect(function()
        local okS = pcall(startCapture)
        if not okS then warn("[DD] start error") end
    end)
    stopBtn.MouseButton1Click:Connect(function()
        local okS = pcall(stopCapture)
        if not okS then warn("[DD] stop error") end
    end)

    _G.DD_UI = { setStatus = function(t) status.Text = t end }
end

buildUI()

_G.DD = {
    start  = startCapture,
    stop   = stopCapture,
    status = function()
        if not session then return "idle" end
        return ("capturing · %d events · %.1fs"):format(#session.events, (tick() - session.startMs/1000))
    end,
}

print("[DD] ready. START → open a garage → STOP.")
print("[DD] file written to: dd_auction_dump_<timestamp>.lua (use listfiles() to find it)")
