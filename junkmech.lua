-- ============================================================================
-- AuctionScope v1 — executor GUI (Delta / mobile-friendly)
-- language: Luau · paste-and-run in your executor
-- scope:    the local DataModel of the game you're in. client-visible only.
--           no protection bypass, no server-only source, no foreign place.
--
-- What it does:
--   scans Workspace + ReplicatedStorage for auction/garage nodes, vehicles,
--   proximity prompts, attributes and tags; analyzes reward config if the
--   Auctions.Config module is replicated; exports deterministic JSON.
--
-- Controls:
--   Scan  — chunked; yields to keep UI alive on mobile.
--   Copy  — setclipboard(json)
--   File  — writefile(AuctionScope_<ts>.json)  (hidden if unsupported)
--   Clr   — clears output.
--
-- Programmatic:
--   getgenv().AuctionScope.scan()
--   getgenv().AuctionScope.RewardAnalyzer.from_place()
-- ============================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LOCAL_PLAYER = Players.LocalPlayer
local CAMERA = workspace.CurrentCamera

-- ---------------------------------------------------------------------------
-- config
-- ---------------------------------------------------------------------------
local CONFIG = {
	Roots = { "Workspace", "ReplicatedStorage" },
	MaxVisited = 100000,
	MaxHierarchyNodes = 4000,
	MaxHierarchyDepth = 8,
	MaxProximityPromptsPerNode = 12,
	AuctionNamePatterns = {
		"auction", "garage", "bids", "curtain", "garagegate", "garageprompt",
	},
	AuctionTags = { "AUCTION_BLOCK", "GaragePrompt", "REWARD_ATT", "auction_carspawn" },
	AuctionAttributes = {
		"AuctionPresentationId", "AuctionPresentationStartedAt", "OwnerId",
	},
	VehicleNameAttribute = "VehicleName",
	YieldEvery = 250,
}

-- ---------------------------------------------------------------------------
-- util
-- ---------------------------------------------------------------------------
local function path_of(inst)
	local parts, cur = {}, inst
	while cur and cur ~= game do
		table.insert(parts, 1, cur.Name)
		cur = cur.Parent
	end
	return table.concat(parts, ".")
end

local function capture_attributes(inst)
	local out = {}
	local ok, attrs = pcall(function() return inst:GetAttributes() end)
	if ok and attrs then
		for k, v in pairs(attrs) do out[k] = v end
	end
	return out
end

local function capture_tags(inst)
	local out = {}
	local ok, tags = pcall(function() return CollectionService:GetTags(inst) end)
	if ok and tags then
		for _, t in ipairs(tags) do table.insert(out, t) end
	end
	table.sort(out)
	return out
end

-- ---------------------------------------------------------------------------
-- JSON encoder
-- ---------------------------------------------------------------------------
local JSON = {}
local function esc(s)
	s = s:gsub("\\", "\\\\"):gsub("\"", "\\\""):gsub("\n", "\\n")
		:gsub("\r", "\\r"):gsub("\t", "\\t")
	s = s:gsub("[%z\1-\31]", function(c) return string.format("\\u%04x", string.byte(c)) end)
	return s
end
local function is_array(t)
	local n = 0
	for k in pairs(t) do
		if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then return false end
		if k > n then n = k end
	end
	for i = 1, n do if t[i] == nil then return false end end
	return true
end
local function num(v)
	if v ~= v or v == math.huge or v == -math.huge then return "null" end
	if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
	return string.format("%.14g", v)
end
local enc
enc = function(v, indent)
	indent = indent or ""
	local ty = typeof(v)
	if ty == "nil" then return "null"
	elseif ty == "boolean" then return v and "true" or "false"
	elseif ty == "number" then return num(v)
	elseif ty == "string" then return '"' .. esc(v) .. '"'
	elseif ty == "Vector3" then return enc({ X = v.X, Y = v.Y, Z = v.Z }, indent)
	elseif ty == "Color3" then return enc({ R = v.R, G = v.G, B = v.B }, indent)
	elseif ty == "CFrame" then
		local p = v.Position
		return enc({ Position = { X = p.X, Y = p.Y, Z = p.Z } }, indent)
	elseif ty == "Instance" then
		return enc({ Name = v.Name, ClassName = v.ClassName, Path = path_of(v) }, indent)
	elseif ty == "table" then
		local nexti = indent .. "  "
		if is_array(v) then
			if #v == 0 then return "[]" end
			local out = {}
			for _, item in ipairs(v) do
				table.insert(out, nexti .. enc(item, nexti))
			end
			return "[\n" .. table.concat(out, ",\n") .. "\n" .. indent .. "]"
		else
			local keys = {}
			for k in pairs(v) do table.insert(keys, k) end
			table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
			if #keys == 0 then return "{}" end
			local out = {}
			for _, k in ipairs(keys) do
				table.insert(out,
					nexti .. '"' .. esc(tostring(k)) .. '": ' .. enc(v[k], nexti))
			end
			return "{\n" .. table.concat(out, ",\n") .. "\n" .. indent .. "}"
		end
	end
	return '"<' .. tostring(ty) .. '>"'
end
function JSON.encode(v) return enc(v, "") end

-- ---------------------------------------------------------------------------
-- node classifiers
-- ---------------------------------------------------------------------------
local function name_matches(name)
	local ln = string.lower(name)
	for _, pat in ipairs(CONFIG.AuctionNamePatterns) do
		if string.find(ln, pat, 1, true) then return true end
	end
	return false
end
local function is_auction_node(inst)
	if name_matches(inst.Name) then return true end
	for _, tag in ipairs(CONFIG.AuctionTags) do
		if CollectionService:HasTag(inst, tag) then return true end
	end
	for _, attr in ipairs(CONFIG.AuctionAttributes) do
		if inst:GetAttribute(attr) ~= nil then return true end
	end
	return false
end
local function is_vehicle_node(inst)
	if not inst:IsA("Model") then return false end
	if inst:FindFirstChildWhichIsA("VehicleSeat", true) then return true end
	if inst:GetAttribute(CONFIG.VehicleNameAttribute) ~= nil then return true end
	return false
end

-- ---------------------------------------------------------------------------
-- scanners
-- ---------------------------------------------------------------------------
local function scan_proximity(root)
	local out = {}
	local function walk(inst, depth)
		if depth > 12 then return end
		for _, child in ipairs(inst:GetChildren()) do
			if child:IsA("ProximityPrompt") then
				if #out < CONFIG.MaxProximityPromptsPerNode then
					local parent = child.Parent
					local pos = nil
					if parent and parent:IsA("BasePart") then
						local p = parent.Position
						pos = { X = p.X, Y = p.Y, Z = p.Z }
					elseif parent and parent:IsA("Attachment") and parent.Parent
						and parent.Parent:IsA("BasePart") then
						local p = parent.WorldPosition
						pos = { X = p.X, Y = p.Y, Z = p.Z }
					end
					table.insert(out, {
						Name = child.Name,
						Path = path_of(child),
						ActionText = child.ActionText,
						ObjectText = child.ObjectText,
						HoldDuration = child.HoldDuration,
						MaxActivationDistance = child.MaxActivationDistance,
						RequiresLineOfSight = child.RequiresLineOfSight,
						Enabled = child.Enabled,
						ParentPosition = pos,
					})
				end
			elseif child:IsA("Model") or child:IsA("Folder") or child:IsA("BasePart") then
				walk(child, depth + 1)
			end
		end
	end
	walk(root, 0)
	return out
end

local function capture_vehicle(inst)
	local seat = inst:FindFirstChildWhichIsA("VehicleSeat", true)
	local pos = nil
	if inst.PrimaryPart then
		local p = inst.PrimaryPart.Position
		pos = { X = p.X, Y = p.Y, Z = p.Z }
	elseif seat then
		local p = seat.Position
		pos = { X = p.X, Y = p.Y, Z = p.Z }
	end
	return {
		Name = inst.Name,
		ClassName = inst.ClassName,
		Path = path_of(inst),
		VehicleName = inst:GetAttribute(CONFIG.VehicleNameAttribute) or inst.Name,
		HasDriveSeat = seat ~= nil,
		Position = pos,
		Attributes = capture_attributes(inst),
		Tags = capture_tags(inst),
	}
end

local function dump_hierarchy(root, max_nodes, max_depth)
	local out, count = {}, 0
	local function walk(inst, depth)
		if count >= max_nodes then return end
		count = count + 1
		table.insert(out, {
			Name = inst.Name,
			ClassName = inst.ClassName,
			Path = path_of(inst),
			Depth = depth,
			ChildCount = #inst:GetChildren(),
			Attributes = capture_attributes(inst),
			Tags = capture_tags(inst),
		})
		if depth >= max_depth then return end
		for _, child in ipairs(inst:GetChildren()) do
			walk(child, depth + 1)
			if count >= max_nodes then return end
		end
	end
	walk(root, 0)
	return out
end

-- ---------------------------------------------------------------------------
-- reward config analyzer
-- ---------------------------------------------------------------------------
local RewardAnalyzer = {}
local function sum_by_kind(defs, kind)
	local s = 0
	for _, d in ipairs(defs) do
		if d.Kind == kind then s = s + (d.Weight or 0) end
	end
	return s
end
local function total_weight(defs)
	local s = 0
	for _, d in ipairs(defs) do s = s + (d.Weight or 0) end
	return s
end
function RewardAnalyzer.analyze(variant_cfg, vehicles_data)
	local defs = variant_cfg and variant_cfg.Definitions or {}
	local total = total_weight(defs)
	if total <= 0 then return { error = "Definitions total weight must be > 0" } end
	local money_w = sum_by_kind(defs, "Money")
	local xp_w = sum_by_kind(defs, "XP")
	local veh_w = sum_by_kind(defs, "Vehicle")
	local function prob(w) return (w or 0) / total end
	local with_space = {}
	for _, d in ipairs(defs) do
		local entry = {
			Kind = d.Kind, Amount = d.Amount, Name = d.Name,
			Weight = d.Weight, Probability = prob(d.Weight),
		}
		if d.Kind == "Vehicle" and d.Name and vehicles_data and vehicles_data[d.Name] then
			entry.DisplayName = vehicles_data[d.Name].DisplayName
			entry.Tier = vehicles_data[d.Name].Tier
		end
		table.insert(with_space, entry)
	end
	local buckets = {}
	for _, d in ipairs(defs) do
		if d.Kind == "Money" then
			local key = "Money:" .. tostring(d.Amount)
			buckets[key] = (buckets[key] or 0) + (d.Weight or 0)
		elseif d.Kind == "XP" then
			local key = "XP:" .. tostring(d.Amount)
			buckets[key] = (buckets[key] or 0) + (d.Weight or 0)
		end
	end
	if veh_w > 0 and variant_cfg.VehicleFallbackMoney then
		local key = "Money:" .. tostring(variant_cfg.VehicleFallbackMoney)
		buckets[key] = (buckets[key] or 0) + veh_w
	end
	local garage_full = {}
	for k, w in pairs(buckets) do
		local kind, amt = k:match("^(%a+):(.+)$")
		table.insert(garage_full, {
			Kind = kind, Amount = tonumber(amt), Weight = w, Probability = prob(w),
		})
	end
	table.sort(garage_full, function(a, b) return a.Probability > b.Probability end)
	return {
		Totals = {
			DefinitionWeight = total,
			MoneyDefinitionWeight = money_w,
			XPDefinitionWeight = xp_w,
			VehicleDefinitionWeight = veh_w,
		},
		Fallbacks = {
			ReceiptFallbackMoney = variant_cfg.ReceiptFallbackMoney,
			VehicleFallbackMoney = variant_cfg.VehicleFallbackMoney,
		},
		Odds = { WithGarageSpace = with_space, GarageFull = garage_full },
	}
end
function RewardAnalyzer.from_place()
	local ok, result = pcall(function()
		local shared = ReplicatedStorage:FindFirstChild("Shared")
		if not shared then return nil end
		local data = shared:FindFirstChild("Data")
		if not data then return nil end
		local auctions = data:FindFirstChild("Auctions")
		if not auctions then return nil end
		local cfg_mod = auctions:FindFirstChild("Config")
		if not cfg_mod then return nil end
		local cfg = require(cfg_mod)
		local vdata = nil
		local vehicles = data:FindFirstChild("Vehicles")
		if vehicles then
			local vmod = vehicles:FindFirstChild("Data")
			if vmod then
				local vok, vres = pcall(function() return require(vmod) end)
				if vok then vdata = vres end
			end
		end
		local out = {}
		if cfg.Variants then
			for name, variant in pairs(cfg.Variants) do
				out[name] = RewardAnalyzer.analyze(variant, vdata)
			end
		end
		return out
	end)
	if ok then return result end
	return nil
end

-- ---------------------------------------------------------------------------
-- pipeline (chunked)
-- ---------------------------------------------------------------------------
local function run_scan(on_progress)
	local result = {
		Tool = "AuctionScope",
		Version = "1.0",
		GeneratedAt = os.time(),
		Place = { PlaceId = game.PlaceId, Name = game.Name },
		Auctions = {},
		Vehicles = {},
		Hierarchy = {},
		RewardAnalysis = nil,
	}
	local seen_vehicle = {}
	local visited = 0
	for _, root_name in ipairs(CONFIG.Roots) do
		local root = game:FindFirstChild(root_name)
		if root then
			local stack = { root }
			while #stack > 0 do
				local inst = table.remove(stack)
				visited = visited + 1
				if visited > CONFIG.MaxVisited then break end
				if visited % CONFIG.YieldEvery == 0 then
					if on_progress then on_progress(visited) end
					task.wait()
				end
				if inst ~= root and is_vehicle_node(inst) then
					local p = path_of(inst)
					if not seen_vehicle[p] then
						seen_vehicle[p] = true
						table.insert(result.Vehicles, capture_vehicle(inst))
					end
				elseif inst ~= root and is_auction_node(inst) then
					table.insert(result.Auctions, {
						Name = inst.Name,
						ClassName = inst.ClassName,
						Path = path_of(inst),
						Attributes = capture_attributes(inst),
						Tags = capture_tags(inst),
						Proximity = scan_proximity(inst),
					})
				end
				for _, child in ipairs(inst:GetChildren()) do
					table.insert(stack, child)
				end
			end
			table.insert(result.Hierarchy, {
				Root = root_name,
				Nodes = dump_hierarchy(root, CONFIG.MaxHierarchyNodes, CONFIG.MaxHierarchyDepth),
			})
		end
	end
	local seen_prompt = {}
	for _, a in ipairs(result.Auctions) do
		local keep = {}
		for _, p in ipairs(a.Proximity) do
			if not seen_prompt[p.Path] then
				seen_prompt[p.Path] = true
				table.insert(keep, p)
			end
		end
		a.Proximity = keep
	end
	result.RewardAnalysis = RewardAnalyzer.from_place()
	return result
end

-- ---------------------------------------------------------------------------
-- UI helpers
-- ---------------------------------------------------------------------------
local function get_hui()
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and h then return h end
	end
	local ok, cg = pcall(function() return game:GetService("CoreGui") end)
	if ok and cg then return cg end
	return LOCAL_PLAYER:WaitForChild("PlayerGui")
end

local function mk(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end

local function corner(inst, r)
	mk("UICorner", { CornerRadius = UDim.new(0, r or 6) }, inst)
end

local function stroke(inst, color, thick)
	mk("UIStroke", {
		Color = color or Color3.fromRGB(60, 60, 70),
		Thickness = thick or 1,
	}, inst)
end

-- ---------------------------------------------------------------------------
-- build GUI
-- ---------------------------------------------------------------------------
local old = nil
if type(getgenv) == "function" then
	old = getgenv().AuctionScope_GUI
end
if old then pcall(function() old:Destroy() end) end

local vp = CAMERA and CAMERA.ViewportSize or Vector2.new(800, 600)
local W = math.min(400, vp.X - 20)
local H = math.min(560, vp.Y - 40)

local gui = mk("ScreenGui", {
	Name = "AuctionScope",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 9999,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, get_hui())

if type(getgenv) == "function" then
	getgenv().AuctionScope_GUI = gui
end

local root = mk("Frame", {
	Name = "Root",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(0, W, 0, H),
	BackgroundColor3 = Color3.fromRGB(24, 24, 28),
	BorderSizePixel = 0,
}, gui)
corner(root, 10)
stroke(root, Color3.fromRGB(55, 55, 65), 1)

-- header
local header = mk("Frame", {
	Name = "Header",
	Size = UDim2.new(1, 0, 0, 38),
	BackgroundColor3 = Color3.fromRGB(30, 30, 36),
	BorderSizePixel = 0,
}, root)
corner(header, 10)

mk("TextLabel", {
	Size = UDim2.new(1, -100, 1, 0),
	Position = UDim2.new(0, 12, 0, 0),
	BackgroundTransparency = 1,
	Text = "AuctionScope",
	TextColor3 = Color3.fromRGB(230, 230, 235),
	Font = Enum.Font.GothamBold,
	TextSize = 15,
	TextXAlignment = Enum.TextXAlignment.Left,
}, header)

local min_btn = mk("TextButton", {
	Size = UDim2.new(0, 28, 0, 28),
	Position = UDim2.new(1, -66, 0, 5),
	BackgroundColor3 = Color3.fromRGB(45, 45, 55),
	Text = "—",
	TextColor3 = Color3.fromRGB(220, 220, 225),
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	BorderSizePixel = 0,
	AutoButtonColor = true,
}, header)
corner(min_btn, 6)

local close_btn = mk("TextButton", {
	Size = UDim2.new(0, 28, 0, 28),
	Position = UDim2.new(1, -34, 0, 5),
	BackgroundColor3 = Color3.fromRGB(70, 40, 45),
	Text = "×",
	TextColor3 = Color3.fromRGB(255, 180, 180),
	Font = Enum.Font.GothamBold,
	TextSize = 18,
	BorderSizePixel = 0,
	AutoButtonColor = true,
}, header)
corner(close_btn, 6)

-- body
local body = mk("Frame", {
	Name = "Body",
	Size = UDim2.new(1, 0, 1, -38),
	Position = UDim2.new(0, 0, 0, 38),
	BackgroundTransparency = 1,
}, root)

-- button row stack
local button_area = mk("Frame", {
	Name = "Buttons",
	Size = UDim2.new(1, -16, 0, 0),
	Position = UDim2.new(0, 8, 0, 8),
	BackgroundTransparency = 1,
	AutomaticSize = Enum.AutomaticSize.Y,
}, body)
mk("UIListLayout", {
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, button_area)

local function mkb(text, color, order)
	local b = mk("TextButton", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = color,
		Text = text,
		TextColor3 = Color3.fromRGB(10, 10, 10),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		BorderSizePixel = 0,
		LayoutOrder = order,
		AutoButtonColor = true,
	}, button_area)
	corner(b, 6)
	return b
end

local scan_btn  = mkb("Scan",          Color3.fromRGB(69, 255, 171),  1)
local copy_btn  = mkb("Copy JSON",     Color3.fromRGB(160, 200, 255), 2)
local save_btn  = nil
if type(writefile) == "function" then
	save_btn = mkb("Save to file", Color3.fromRGB(200, 200, 210), 3)
end
local clear_btn = mkb("Clear",         Color3.fromRGB(200, 130, 130), save_btn and 4 or 3)

-- status bar
local status = mk("TextLabel", {
	Size = UDim2.new(1, -16, 0, 20),
	Position = UDim2.new(0, 8, 0, 200),
	BackgroundTransparency = 1,
	Text = "ready",
	TextColor3 = Color3.fromRGB(150, 150, 160),
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
}, body)

-- output scroll
local output_height = button_area.AbsoluteSize.Y + 12 + 24
local scroll = mk("ScrollingFrame", {
	Size = UDim2.new(1, -16, 1, -24),
	Position = UDim2.new(0, 8, 0, 0),
	BackgroundColor3 = Color3.fromRGB(18, 18, 22),
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = Color3.fromRGB(80, 80, 95),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(0, 0, 0, 0),
}, body)
corner(scroll, 6)
stroke(scroll, Color3.fromRGB(45, 45, 55), 1)

local label = mk("TextLabel", {
	Size = UDim2.new(1, -12, 0, 0),
	Position = UDim2.new(0, 6, 0, 6),
	BackgroundTransparency = 1,
	Text = "",
	TextColor3 = Color3.fromRGB(200, 200, 210),
	Font = Enum.Font.Code,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	TextWrapped = true,
	AutomaticSize = Enum.AutomaticSize.Y,
}, scroll)

-- reposition scroll after layout settles
task.defer(function()
	task.wait(0.1)
	local btns_h = button_area.AbsoluteSize.Y
	scroll.Size = UDim2.new(1, -16, 1, -(btns_h + 16 + 28))
	scroll.Position = UDim2.new(0, 8, 0, btns_h + 16)
	status.Position = UDim2.new(0, 8, 1, -24)
end)

-- ---------------------------------------------------------------------------
-- drag (touch + mouse)
-- ---------------------------------------------------------------------------
local drag_state = { active = false, start = nil, start_pos = nil, source = nil }

local function begin_drag(input)
	drag_state.active = true
	drag_state.start = input.Position
	drag_state.start_pos = root.Position
	drag_state.source = input
end

local function move_drag(input)
	if not drag_state.active then return end
	if input ~= drag_state.source then return end
	local delta = input.Position - drag_state.start
	root.Position = UDim2.new(
		drag_state.start_pos.X.Scale,
		drag_state.start_pos.X.Offset + delta.X,
		drag_state.start_pos.Y.Scale,
		drag_state.start_pos.Y.Offset + delta.Y
	)
end

local function end_drag()
	drag_state.active = false
	drag_state.source = nil
end

header.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		begin_drag(input)
	end
end)
UIS.InputChanged:Connect(function(input)
	if drag_state.active then move_drag(input) end
end)
UIS.InputEnded:Connect(function(input)
	if drag_state.active and input == drag_state.source then
		end_drag()
	end
end)

-- ---------------------------------------------------------------------------
-- interactions
-- ---------------------------------------------------------------------------
local busy = false
local last_json = ""

local function set_status(text, color)
	status.Text = text
	status.TextColor3 = color or Color3.fromRGB(150, 150, 160)
end

scan_btn.MouseButton1Click:Connect(function()
	if busy then return end
	busy = true
	scan_btn.Text = "Scanning…"
	scan_btn.BackgroundColor3 = Color3.fromRGB(60, 200, 130)
	set_status("scanning…")
	label.Text = ""
	last_json = ""
	local ok, res = pcall(run_scan, function(v)
		set_status("scanning… " .. v .. " nodes", Color3.fromRGB(150, 150, 160))
	end)
	busy = false
	scan_btn.Text = "Scan"
	scan_btn.BackgroundColor3 = Color3.fromRGB(69, 255, 171)
	if not ok then
		set_status("error: " .. tostring(res), Color3.fromRGB(255, 130, 130))
		label.Text = "scan failed:\n" .. tostring(res)
		return
	end
	last_json = JSON.encode(res)
	local summary = string.format(
		"done — %d auctions · %d vehicles · %d roots · reward analysis %s",
		#res.Auctions, #res.Vehicles, #res.Hierarchy,
		res.RewardAnalysis and ("(" .. (function()
			local n = 0
			for _ in pairs(res.RewardAnalysis) do n = n + 1 end
			return n .. " variants)"
		end)()) or "(none)"
	)
	set_status(summary, Color3.fromRGB(120, 220, 160))
	label.Text = last_json
end)

copy_btn.MouseButton1Click:Connect(function()
	if last_json == "" then
		set_status("run a scan first", Color3.fromRGB(200, 180, 100))
		return
	end
	if type(setclipboard) == "function" then
		local ok, err = pcall(setclipboard, last_json)
		if ok then
			set_status("copied " .. #last_json .. " bytes to clipboard",
				Color3.fromRGB(120, 220, 160))
		else
			set_status("setclipboard failed: " .. tostring(err),
				Color3.fromRGB(255, 130, 130))
		end
	else
		set_status("setclipboard not available in this executor",
			Color3.fromRGB(200, 180, 100))
	end
end)

if save_btn then
	save_btn.MouseButton1Click:Connect(function()
		if last_json == "" then
			set_status("run a scan first", Color3.fromRGB(200, 180, 100))
			return
		end
		local ts = os.date("!%Y%m%d_%H%M%S")
		local fname = "AuctionScope_" .. ts .. ".json"
		local ok, err = pcall(writefile, fname, last_json)
		if ok then
			set_status("saved → " .. fname, Color3.fromRGB(120, 220, 160))
		else
			set_status("writefile failed: " .. tostring(err),
				Color3.fromRGB(255, 130, 130))
		end
	end)
end

clear_btn.MouseButton1Click:Connect(function()
	label.Text = ""
	last_json = ""
	set_status("cleared", Color3.fromRGB(150, 150, 160))
end)

close_btn.MouseButton1Click:Connect(function()
	if type(getgenv) == "function" then
		getgenv().AuctionScope_GUI = nil
	end
	gui:Destroy()
end)

-- minimize: collapse body, keep header
local minimized = false
min_btn.MouseButton1Click:Connect(function()
	minimized = not minimized
	body.Visible = not minimized
	if minimized then
		root.Size = UDim2.new(0, W, 0, 38)
	else
		root.Size = UDim2.new(0, W, 0, H)
	end
end)

-- ---------------------------------------------------------------------------
-- expose
-- ---------------------------------------------------------------------------
if type(getgenv) == "function" then
	getgenv().AuctionScope = {
		scan = run_scan,
		JSON = JSON,
		RewardAnalyzer = RewardAnalyzer,
	}
end
_G.AuctionScope = {
	scan = run_scan,
	JSON = JSON,
	RewardAnalyzer = RewardAnalyzer,
}

set_status("ready — tap Scan", Color3.fromRGB(150, 150, 160))
