-- ============================================================================
-- AuctionScope v3 — interaction-filtered capture
-- language: Luau · executor GUI (Delta / mobile-friendly)
-- scope:    local DataModel only.
--
-- Changes over v2:
--   · CaptureMode: "interacted" (default) | "all"
--     interacted  → only garages showing evidence of a buy/click/open
--     all         → every garage that matched a target (v2 behavior)
--   · InteractionSignals per garage — why it was kept
--   · Result block — the reward side (spawned vehicle, curtain displaced,
--     reward_att still present) captured as first-class fields
--   · Curtain rest-position baseline stored in getgenv across scans
--   · Both lists always present in JSON: Garages (filtered) + GaragesAll
--   · Mode toggle button persists in getgenv().AuctionScope_Mode
--
-- Programmatic:
--   getgenv().AuctionScope.scan()               -- honors current mode
--   getgenv().AuctionScope.set_mode("all")      -- flip
--   getgenv().AuctionScope.diff(a, b)           -- diffs GaragesAll always
-- ============================================================================

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LOCAL_PLAYER = Players.LocalPlayer
local CAMERA = workspace.CurrentCamera
local MY_USERID = LOCAL_PLAYER and LOCAL_PLAYER.UserId or 0

-- ---------------------------------------------------------------------------
-- config
-- ---------------------------------------------------------------------------
local TARGETS = {
	"Garage", "GarageGate", "Curtain",
	"REWARD_ATT", "RewardAtt",
	"auction_carspawn",
	"AuctionPresentationId", "AuctionPresentationStartedAt",
	"OwnerId", "OwnerUserId",
	"VehicleName", "IsGarageDisplayVehicle",
}

local CONFIG = {
	Roots = { "Workspace", "ReplicatedStorage" },
	MaxVisited = 150000,
	MaxHierarchyNodes = 6000,
	MaxHierarchyDepth = 10,
	MaxProximityPromptsPerNode = 12,
	MaxSubtreeDepth = 14,
	YieldEvery = 250,

	-- curtain displacement threshold in studs. extract Gate.OpenHeight = 1.319,
	-- so 0.05 is well under a full open and well above float noise.
	CurtainDisplaceThreshold = 0.05,

	AttributeTargets = {
		AuctionPresentationId = true,
		AuctionPresentationStartedAt = true,
		OwnerId = true,
		OwnerUserId = true,
		VehicleName = true,
		IsGarageDisplayVehicle = true,
	},
	TagTargets = { REWARD_ATT = true, auction_carspawn = true },
	GarageRoots = { Garage = true, GarageGate = true },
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
	if ok and attrs then for k, v in pairs(attrs) do out[k] = v end end
	return out
end
local function capture_tags(inst)
	local out = {}
	local ok, tags = pcall(function() return CollectionService:GetTags(inst) end)
	if ok and tags then for _, t in ipairs(tags) do table.insert(out, t) end end
	table.sort(out)
	return out
end
local function world_pos(inst)
	if inst:IsA("BasePart") then
		local p = inst.Position
		return { X = p.X, Y = p.Y, Z = p.Z }
	elseif inst:IsA("Attachment") then
		local p = inst.WorldPosition
		return { X = p.X, Y = p.Y, Z = p.Z }
	elseif inst:IsA("Model") and inst.PrimaryPart then
		local p = inst.PrimaryPart.Position
		return { X = p.X, Y = p.Y, Z = p.Z }
	end
	return nil
end
local function pos_dist(a, b)
	if not a or not b then return 0 end
	local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end
local function name_hits_target(name, target)
	if name == target then return true end
	if #name <= #target then return false end
	if name:sub(1, #target) ~= target then return false end
	return name:sub(#target + 1):match("^[_%-%s]?%d*$") ~= nil
end
local function inst_hits_target(inst, target)
	if name_hits_target(inst.Name, target) then return true end
	if CONFIG.TagTargets[target] and CollectionService:HasTag(inst, target) then return true end
	if CONFIG.AttributeTargets[target] and inst:GetAttribute(target) ~= nil then return true end
	return false
end
local function is_garage_root(inst)
	for t in pairs(CONFIG.GarageRoots) do
		if inst_hits_target(inst, t) then return true end
	end
	return false
end
local function is_reward_att(inst)
	return inst_hits_target(inst, "REWARD_ATT") or inst_hits_target(inst, "RewardAtt")
end
local function is_vehicle_spawn(inst)
	return inst_hits_target(inst, "auction_carspawn")
end
local function is_curtain(inst)
	return inst_hits_target(inst, "Curtain")
end

-- ---------------------------------------------------------------------------
-- JSON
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
-- vehicles data cache
-- ---------------------------------------------------------------------------
local _vehicles_cache = nil
local function get_vehicles_data()
	if _vehicles_cache ~= nil then return _vehicles_cache or nil end
	local ok, res = pcall(function()
		local shared = ReplicatedStorage:FindFirstChild("Shared")
		if not shared then return nil end
		local data = shared:FindFirstChild("Data")
		if not data then return nil end
		local vehicles = data:FindFirstChild("Vehicles")
		if not vehicles then return nil end
		local vmod = vehicles:FindFirstChild("Data")
		if not vmod then return nil end
		return require(vmod)
	end)
	_vehicles_cache = (ok and res) or false
	if _vehicles_cache == false then return nil end
	return _vehicles_cache
end

-- ---------------------------------------------------------------------------
-- presentation + result capture
-- ---------------------------------------------------------------------------
local function capture_presentation(inst)
	return {
		AuctionPresentationId = inst:GetAttribute("AuctionPresentationId"),
		AuctionPresentationStartedAt = inst:GetAttribute("AuctionPresentationStartedAt"),
		OwnerId = inst:GetAttribute("OwnerId"),
		OwnerUserId = inst:GetAttribute("OwnerUserId"),
	}
end
local function presentation_present(p)
	return p.AuctionPresentationId ~= nil
		or p.AuctionPresentationStartedAt ~= nil
		or p.OwnerId ~= nil
		or p.OwnerUserId ~= nil
end

local function scan_spawned_vehicle(parent_inst)
	for _, child in ipairs(parent_inst:GetChildren()) do
		if child:IsA("Model") then
			local seat = child:FindFirstChildWhichIsA("VehicleSeat", true)
			local disp = child:GetAttribute("IsGarageDisplayVehicle")
			if disp == nil then
				local bv = child:FindFirstChild("IsGarageDisplayVehicle")
				if bv and bv:IsA("BoolValue") then disp = bv.Value end
			end
			return {
				Name = child.Name,
				Path = path_of(child),
				ClassName = child.ClassName,
				VehicleName = child:GetAttribute("VehicleName") or child.Name,
				HasDriveSeat = seat ~= nil,
				IsGarageDisplayVehicle = disp,
				Position = world_pos(child),
				Attributes = capture_attributes(child),
				Tags = capture_tags(child),
			}
		end
	end
	return nil
end

local function scan_attachment(att)
	local spawned = nil
	if att:IsA("Attachment") then
		spawned = scan_spawned_vehicle(att)
		if not spawned and att.Parent then
			spawned = scan_spawned_vehicle(att.Parent)
		end
	else
		spawned = scan_spawned_vehicle(att)
	end
	return {
		Name = att.Name,
		Path = path_of(att),
		ClassName = att.ClassName,
		ParentPath = att.Parent and path_of(att.Parent) or nil,
		Position = world_pos(att),
		Attributes = capture_attributes(att),
		Tags = capture_tags(att),
		SpawnedVehicle = spawned,
	}
end

-- ---------------------------------------------------------------------------
-- rest baseline — curtain rest positions per garage path
-- persisted across scans in getgenv().AuctionScope_Rest
-- ---------------------------------------------------------------------------
local function get_rest()
	if type(getgenv) ~= "function" then return {} end
	getgenv().AuctionScope_Rest = getgenv().AuctionScope_Rest or {}
	return getgenv().AuctionScope_Rest
end

local function curtain_state(path, curtain_positions)
	local rest = get_rest()
	local base = rest[path]
	if not base then
		-- first time seeing this garage: this is rest
		rest[path] = { Curtains = curtain_positions }
		return { HasBaseline = true, Displaced = false, MaxDistance = 0 }
	end
	local max_d = 0
	for i, cur in ipairs(curtain_positions) do
		local b = base.Curtains and base.Curtains[i]
		if b and cur.Position then
			local d = pos_dist(cur.Position, b)
			if d > max_d then max_d = d end
		end
	end
	return {
		HasBaseline = true,
		Displaced = max_d > CONFIG.CurtainDisplaceThreshold,
		MaxDistance = max_d,
	}
end

-- ---------------------------------------------------------------------------
-- garage subtree walk
-- ---------------------------------------------------------------------------
local function walk_garage_subtree(root)
	local reward_atts, spawns, curtains, prompts = {}, {}, {}, {}
	local function walk(inst, depth)
		if depth > CONFIG.MaxSubtreeDepth then return end
		if inst ~= root then
			if is_reward_att(inst) then
				table.insert(reward_atts, scan_attachment(inst))
			elseif is_vehicle_spawn(inst) then
				table.insert(spawns, scan_attachment(inst))
			elseif is_curtain(inst) then
				table.insert(curtains, {
					Name = inst.Name,
					Path = path_of(inst),
					ClassName = inst.ClassName,
					Position = world_pos(inst),
				})
			elseif inst:IsA("ProximityPrompt") then
				if #prompts < CONFIG.MaxProximityPromptsPerNode then
					table.insert(prompts, {
						Name = inst.Name,
						Path = path_of(inst),
						ActionText = inst.ActionText,
						ObjectText = inst.ObjectText,
						HoldDuration = inst.HoldDuration,
						MaxActivationDistance = inst.MaxActivationDistance,
						Enabled = inst.Enabled,
						ParentPosition = inst.Parent and world_pos(inst.Parent) or nil,
					})
				end
			end
		end
		for _, child in ipairs(inst:GetChildren()) do
			walk(child, depth + 1)
		end
	end
	walk(root, 0)
	return reward_atts, spawns, curtains, prompts
end

-- ---------------------------------------------------------------------------
-- interaction signals — the "was this touched?" test
-- ---------------------------------------------------------------------------
local function build_signals(pres, reward_atts, spawns, curtains, prompts, me)
	local spawned_vehicle = nil
	for _, sp in ipairs(spawns) do
		if sp.SpawnedVehicle then spawned_vehicle = sp.SpawnedVehicle; break end
	end

	local owner_id = pres.OwnerId or pres.OwnerUserId
	local owner_is_me = owner_id ~= nil and tostring(owner_id) == tostring(me) and me ~= 0

	local curtain = curtain_state(path_of(curtains[1] or {}), curtains)

	local signals = {
		PresentationAttrsPresent = presentation_present(pres),
		PresentationIdSet = pres.AuctionPresentationId ~= nil,
		StartedAtSet = pres.AuctionPresentationStartedAt ~= nil,
		OwnerSet = owner_id ~= nil,
		OwnerIsMe = owner_is_me,
		SpawnedVehiclePresent = spawned_vehicle ~= nil,
		RewardAttPresent = #reward_atts > 0,
		CurtainDisplaced = curtain.Displaced,
		CurtainMaxDistance = curtain.MaxDistance,
		AnyPromptDisabled = false,
	}
	for _, p in ipairs(prompts) do
		if p.Enabled == false then
			signals.AnyPromptDisabled = true
			break
		end
	end

	-- any positive signal = interacted
	signals.Interacted =
		signals.PresentationAttrsPresent
		or signals.SpawnedVehiclePresent
		or signals.CurtainDisplaced

	-- the result block — what the open actually yielded
	local result = {
		HasResult = signals.SpawnedVehiclePresent,
		SpawnedVehicleName = spawned_vehicle and spawned_vehicle.VehicleName or nil,
		SpawnedVehiclePath = spawned_vehicle and spawned_vehicle.Path or nil,
		SpawnedVehicleTier = nil,
		SpawnedVehicleDisplayName = nil,
		RewardAttStillPresent = signals.RewardAttPresent,
		CurtainOpen = signals.CurtainDisplaced,
	}

	if result.SpawnedVehicleName then
		local vd = get_vehicles_data()
		if vd and vd[result.SpawnedVehicleName] then
			result.SpawnedVehicleDisplayName = vd[result.SpawnedVehicleName].DisplayName
			result.SpawnedVehicleTier = vd[result.SpawnedVehicleName].Tier
		end
	end

	return signals, result, curtain
end

local function derive_state(signals)
	if signals.SpawnedVehiclePresent then return "opened" end
	if signals.PresentationAttrsPresent and signals.RewardAttPresent then return "staged" end
	if signals.PresentationAttrsPresent then return "engaged" end
	if signals.CurtainDisplaced or signals.RewardAttPresent then return "stale" end
	return "untouched"
end

-- ---------------------------------------------------------------------------
-- garage capture
-- ---------------------------------------------------------------------------
local function capture_garage(inst, me)
	local pres = capture_presentation(inst)
	local reward_atts, spawns, curtains, prompts = walk_garage_subtree(inst)
	local signals, result, curtain = build_signals(
		pres, reward_atts, spawns, curtains, prompts, me)
	return {
		Name = inst.Name,
		ClassName = inst.ClassName,
		Path = path_of(inst),
		Attributes = capture_attributes(inst),
		Tags = capture_tags(inst),
		Presentation = pres,
		PresentationState = derive_state(signals),
		InteractionSignals = signals,
		Result = result,
		CurtainState = curtain,
		Curtains = curtains,
		RewardAttachments = reward_atts,
		VehicleSpawns = spawns,
		Proximity = prompts,
	}
end

-- ---------------------------------------------------------------------------
-- orphan scan
-- ---------------------------------------------------------------------------
local function ancestor_is_garage(inst)
	local cur = inst.Parent
	while cur and cur ~= game do
		if is_garage_root(cur) then return true end
		cur = cur.Parent
	end
	return false
end
local function scan_orphans(root)
	local orphans = { RewardAttachments = {}, VehicleSpawns = {} }
	local stack = { root }
	local visited = 0
	while #stack > 0 do
		local inst = table.remove(stack)
		visited = visited + 1
		if visited > CONFIG.MaxVisited then break end
		if inst ~= root and not ancestor_is_garage(inst) then
			if is_reward_att(inst) then
				table.insert(orphans.RewardAttachments, scan_attachment(inst))
			elseif is_vehicle_spawn(inst) then
				table.insert(orphans.VehicleSpawns, scan_attachment(inst))
			end
		end
		for _, child in ipairs(inst:GetChildren()) do
			table.insert(stack, child)
		end
	end
	return orphans
end

-- ---------------------------------------------------------------------------
-- hierarchy dump
-- ---------------------------------------------------------------------------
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
-- reward analyzer (unchanged from v1/v2)
-- ---------------------------------------------------------------------------
local RewardAnalyzer = {}
local function sum_by_kind(defs, kind)
	local s = 0
	for _, d in ipairs(defs) do if d.Kind == kind then s = s + (d.Weight or 0) end end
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
		local vdata = get_vehicles_data()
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
-- diff
-- ---------------------------------------------------------------------------
local function index_by_path(list)
	local m = {}
	for _, g in ipairs(list) do m[g.Path] = g end
	return m
end
local function spawn_signature(g)
	local s = {}
	for _, sp in ipairs(g.VehicleSpawns) do
		if sp.SpawnedVehicle then
			table.insert(s, sp.SpawnedVehicle.VehicleName or sp.SpawnedVehicle.Name)
		end
	end
	table.sort(s)
	return table.concat(s, "|")
end

local Diff = {}
function Diff.compare(a, b)
	local result = {
		GaragesAppeared = {}, GaragesDisappeared = {}, GaragesChanged = {},
		Summary = { Appeared = 0, Disappeared = 0, Changed = 0, Transitions = {} },
	}
	if not a or not b then return result end
	-- diff always off GaragesAll so nothing is lost when filtered
	local la = a.GaragesAll or a.Garages or {}
	local lb = b.GaragesAll or b.Garages or {}
	local ia = index_by_path(la)
	local ib = index_by_path(lb)
	for path in pairs(ib) do
		if not ia[path] then table.insert(result.GaragesAppeared, path) end
	end
	for path in pairs(ia) do
		if not ib[path] then table.insert(result.GaragesDisappeared, path) end
	end
	for path, ga in pairs(ia) do
		local gb = ib[path]
		if gb then
			local pa = ga.Presentation or {}
			local pb = gb.Presentation or {}
			local sa = ga.PresentationState
			local sb = gb.PresentationState
			local spa = spawn_signature(ga)
			local spb = spawn_signature(gb)
			local ra_a = #(ga.RewardAttachments or {})
			local ra_b = #(gb.RewardAttachments or {})
			local ia_a = ga.InteractionSignals and ga.InteractionSignals.Interacted or false
			local ia_b = gb.InteractionSignals and gb.InteractionSignals.Interacted or false
			local changed =
				sa ~= sb or spa ~= spb or ra_a ~= ra_b or ia_a ~= ia_b
				or pa.AuctionPresentationId ~= pb.AuctionPresentationId
				or pa.AuctionPresentationStartedAt ~= pb.AuctionPresentationStartedAt
				or pa.OwnerId ~= pb.OwnerId
				or pa.OwnerUserId ~= pb.OwnerUserId
			if changed then
				table.insert(result.GaragesChanged, {
					Path = path,
					PresentationA = pa, PresentationB = pb,
					StateA = sa, StateB = sb,
					SpawnA = spa, SpawnB = spb,
					RewardAttCountA = ra_a, RewardAttCountB = ra_b,
					InteractedA = ia_a, InteractedB = ia_b,
					AuctionPresentationIdChanged = pa.AuctionPresentationId ~= pb.AuctionPresentationId,
					StartedAtChanged = pa.AuctionPresentationStartedAt ~= pb.AuctionPresentationStartedAt,
					OwnerChanged = (pa.OwnerId ~= pb.OwnerId) or (pa.OwnerUserId ~= pb.OwnerUserId),
				})
				local key = (sa or "?") .. "->" .. (sb or "?")
				result.Summary.Transitions[key] = (result.Summary.Transitions[key] or 0) + 1
			end
		end
	end
	result.Summary.Appeared = #result.GaragesAppeared
	result.Summary.Disappeared = #result.GaragesDisappeared
	result.Summary.Changed = #result.GaragesChanged
	table.sort(result.GaragesAppeared)
	table.sort(result.GaragesDisappeared)
	table.sort(result.GaragesChanged, function(x, y) return x.Path < y.Path end)
	return result
end

-- ---------------------------------------------------------------------------
-- mode persistence
-- ---------------------------------------------------------------------------
local function get_mode()
	if type(getgenv) ~= "function" then return "interacted" end
	local m = getgenv().AuctionScope_Mode
	if m ~= "all" and m ~= "interacted" then m = "interacted" end
	return m
end
local function set_mode(m)
	if m ~= "all" and m ~= "interacted" then return end
	if type(getgenv) == "function" then getgenv().AuctionScope_Mode = m end
end

-- ---------------------------------------------------------------------------
-- pipeline
-- ---------------------------------------------------------------------------
local function run_scan(on_progress)
	local mode = get_mode()
	local result = {
		Tool = "AuctionScope",
		Version = "3.0",
		GeneratedAt = os.time(),
		Place = { PlaceId = game.PlaceId, Name = game.Name },
		CaptureMode = mode,
		Config = { TARGETS = TARGETS, Roots = CONFIG.Roots },
		Garages = {},           -- filtered per mode
		GaragesAll = {},        -- unfiltered full list
		GaragesDropped = 0,
		Orphans = { RewardAttachments = {}, VehicleSpawns = {} },
		Hierarchy = {},
		RewardAnalysis = nil,
		DeltaVsPrevious = nil,
	}
	local seen_garage = {}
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
				if inst ~= root and is_garage_root(inst) then
					local p = path_of(inst)
					if not seen_garage[p] then
						seen_garage[p] = true
						table.insert(result.GaragesAll, capture_garage(inst, MY_USERID))
					end
				end
				for _, child in ipairs(inst:GetChildren()) do
					table.insert(stack, child)
				end
			end
		end
	end

	-- filter
	if mode == "interacted" then
		for _, g in ipairs(result.GaragesAll) do
			if g.InteractionSignals.Interacted then
				table.insert(result.Garages, g)
			else
				result.GaragesDropped = result.GaragesDropped + 1
			end
		end
	else
		for _, g in ipairs(result.GaragesAll) do
			table.insert(result.Garages, g)
		end
		result.GaragesDropped = 0
	end

	local ws = game:FindFirstChild("Workspace")
	if ws then result.Orphans = scan_orphans(ws) end

	if ReplicatedStorage then
		table.insert(result.Hierarchy, {
			Root = "ReplicatedStorage",
			Nodes = dump_hierarchy(ReplicatedStorage, CONFIG.MaxHierarchyNodes, CONFIG.MaxHierarchyDepth),
		})
	end

	result.RewardAnalysis = RewardAnalyzer.from_place()

	local prev = getgenv and getgenv().AuctionScope_LastResult or nil
	if prev then
		local ok, d = pcall(Diff.compare, prev, result)
		if ok then result.DeltaVsPrevious = d end
	end
	if getgenv then getgenv().AuctionScope_LastResult = result end

	return result
end

-- ---------------------------------------------------------------------------
-- UI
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
local function corner(inst, r) mk("UICorner", { CornerRadius = UDim.new(0, r or 6) }, inst) end
local function stroke(inst, color, thick)
	mk("UIStroke", { Color = color or Color3.fromRGB(60, 60, 70), Thickness = thick or 1 }, inst)
end

if type(getgenv) == "function" and getgenv().AuctionScope_GUI then
	pcall(function() getgenv().AuctionScope_GUI:Destroy() end)
end

local vp = CAMERA and CAMERA.ViewportSize or Vector2.new(800, 600)
local W = math.min(400, vp.X - 20)
local H = math.min(620, vp.Y - 40)

local gui = mk("ScreenGui", {
	Name = "AuctionScope", ResetOnSpawn = false, IgnoreGuiInset = true,
	DisplayOrder = 9999, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, get_hui())
if type(getgenv) == "function" then getgenv().AuctionScope_GUI = gui end

local root = mk("Frame", {
	Name = "Root", AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, W, 0, H),
	BackgroundColor3 = Color3.fromRGB(24, 24, 28), BorderSizePixel = 0,
}, gui)
corner(root, 10)
stroke(root, Color3.fromRGB(55, 55, 65), 1)

local header = mk("Frame", {
	Name = "Header", Size = UDim2.new(1, 0, 0, 38),
	BackgroundColor3 = Color3.fromRGB(30, 30, 36), BorderSizePixel = 0,
}, root)
corner(header, 10)
mk("TextLabel", {
	Size = UDim2.new(1, -100, 1, 0), Position = UDim2.new(0, 12, 0, 0),
	BackgroundTransparency = 1, Text = "AuctionScope v3",
	TextColor3 = Color3.fromRGB(230, 230, 235),
	Font = Enum.Font.GothamBold, TextSize = 15,
	TextXAlignment = Enum.TextXAlignment.Left,
}, header)

local min_btn = mk("TextButton", {
	Size = UDim2.new(0, 28, 0, 28), Position = UDim2.new(1, -66, 0, 5),
	BackgroundColor3 = Color3.fromRGB(45, 45, 55),
	Text = "—", TextColor3 = Color3.fromRGB(220, 220, 225),
	Font = Enum.Font.GothamBold, TextSize = 16, BorderSizePixel = 0,
}, header)
corner(min_btn, 6)
local close_btn = mk("TextButton", {
	Size = UDim2.new(0, 28, 0, 28), Position = UDim2.new(1, -34, 0, 5),
	BackgroundColor3 = Color3.fromRGB(70, 40, 45),
	Text = "×", TextColor3 = Color3.fromRGB(255, 180, 180),
	Font = Enum.Font.GothamBold, TextSize = 18, BorderSizePixel = 0,
}, header)
corner(close_btn, 6)

local body = mk("Frame", {
	Name = "Body", Size = UDim2.new(1, 0, 1, -38),
	Position = UDim2.new(0, 0, 0, 38), BackgroundTransparency = 1,
}, root)
local button_area = mk("Frame", {
	Name = "Buttons", Size = UDim2.new(1, -16, 0, 0),
	Position = UDim2.new(0, 8, 0, 8), BackgroundTransparency = 1,
	AutomaticSize = Enum.AutomaticSize.Y,
}, body)
mk("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, button_area)

local function mkb(text, color, order)
	local b = mk("TextButton", {
		Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = color,
		Text = text, TextColor3 = Color3.fromRGB(10, 10, 10),
		Font = Enum.Font.GothamBold, TextSize = 14,
		BorderSizePixel = 0, LayoutOrder = order,
	}, button_area)
	corner(b, 6)
	return b
end

local scan_btn  = mkb("Scan",               Color3.fromRGB(69, 255, 171),  1)
local mode_btn  = mkb("Mode: interacted ▸", Color3.fromRGB(255, 200, 100), 2)
local res_btn   = mkb("Results only",       Color3.fromRGB(180, 220, 255), 3)
local diff_btn  = mkb("Diff vs previous",   Color3.fromRGB(200, 180, 100), 4)
local copy_btn  = mkb("Copy JSON",          Color3.fromRGB(200, 200, 210), 5)
local save_btn  = nil
if type(writefile) == "function" then
	save_btn = mkb("Save to file", Color3.fromRGB(200, 200, 210), 6)
end
local clear_btn = mkb("Clear",              Color3.fromRGB(200, 130, 130),
	save_btn and 7 or 6)

local status = mk("TextLabel", {
	Size = UDim2.new(1, -16, 0, 20), Position = UDim2.new(0, 8, 0, 200),
	BackgroundTransparency = 1, Text = "ready",
	TextColor3 = Color3.fromRGB(150, 150, 160), Font = Enum.Font.Gotham,
	TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left,
}, body)

local scroll = mk("ScrollingFrame", {
	Size = UDim2.new(1, -16, 1, -24), Position = UDim2.new(0, 8, 0, 0),
	BackgroundColor3 = Color3.fromRGB(18, 18, 22), BorderSizePixel = 0,
	ScrollBarThickness = 6, ScrollBarImageColor3 = Color3.fromRGB(80, 80, 95),
	AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(0, 0, 0, 0),
}, body)
corner(scroll, 6)
stroke(scroll, Color3.fromRGB(45, 45, 55), 1)

local label = mk("TextLabel", {
	Size = UDim2.new(1, -12, 0, 0), Position = UDim2.new(0, 6, 0, 6),
	BackgroundTransparency = 1, Text = "",
	TextColor3 = Color3.fromRGB(200, 200, 210), Font = Enum.Font.Code,
	TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y,
}, scroll)

task.defer(function()
	task.wait(0.1)
	local bh = button_area.AbsoluteSize.Y
	scroll.Size = UDim2.new(1, -16, 1, -(bh + 16 + 28))
	scroll.Position = UDim2.new(0, 8, 0, bh + 16)
	status.Position = UDim2.new(0, 8, 1, -24)
end)

-- drag
local drag = { active = false, start = nil, start_pos = nil, source = nil }
header.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		drag.active = true
		drag.start = input.Position
		drag.start_pos = root.Position
		drag.source = input
	end
end)
UIS.InputChanged:Connect(function(input)
	if not drag.active or input ~= drag.source then return end
	local d = input.Position - drag.start
	root.Position = UDim2.new(
		drag.start_pos.X.Scale, drag.start_pos.X.Offset + d.X,
		drag.start_pos.Y.Scale, drag.start_pos.Y.Offset + d.Y)
end)
UIS.InputEnded:Connect(function(input)
	if drag.active and input == drag.source then
		drag.active = false
		drag.source = nil
	end
end)

-- interactions
local busy = false
local last_result = nil
local last_json = ""
local function set_status(text, color)
	status.Text = text
	status.TextColor3 = color or Color3.fromRGB(150, 150, 160)
end
local function refresh_mode_btn()
	mode_btn.Text = "Mode: " .. get_mode() .. " ▸"
end
refresh_mode_btn()

local function render_list(res, list, header_text)
	local lines = { header_text, string.rep("-", 60) }
	if #list == 0 then
		table.insert(lines, "(none)")
		return table.concat(lines, "\n")
	end
	table.sort(list, function(a, b) return a.Path < b.Path end)
	for _, g in ipairs(list) do
		local p = g.Presentation or {}
		local sig = g.InteractionSignals or {}
		local rr = g.Result or {}
		local spawned = rr.SpawnedVehicleName or "-"
		local disp = rr.SpawnedVehicleDisplayName and (" (" .. rr.SpawnedVehicleDisplayName .. ")") or ""
		table.insert(lines, string.format(
			"%s\n  state=%s  interacted=%s\n  presId=%s  started=%s  owner=%s\n  curtainOpen=%s  rewardAtt=%s  spawned=%s%s",
			g.Path,
			tostring(g.PresentationState),
			tostring(sig.Interacted),
			tostring(p.AuctionPresentationId),
			tostring(p.AuctionPresentationStartedAt),
			tostring(p.OwnerId or p.OwnerUserId),
			tostring(rr.CurtainOpen),
			tostring(rr.RewardAttStillPresent),
			spawned, disp
		))
	end
	return table.concat(lines, "\n")
end

local function render_results(res)
	local opened = {}
	for _, g in ipairs(res.GaragesAll or {}) do
		if g.Result and g.Result.HasResult then
			table.insert(opened, g)
		end
	end
	local lines = {
		string.format("RESULTS — %d spawned rewards across %d garages",
			#opened, #(res.GaragesAll or {})),
		string.rep("-", 60),
	}
	if #opened == 0 then
		table.insert(lines, "(no spawned vehicles detected — nothing opened yet, or result not replicated)")
		return table.concat(lines, "\n")
	end
	table.sort(opened, function(a, b) return a.Path < b.Path end)
	for _, g in ipairs(opened) do
		local r = g.Result
		local vd = get_vehicles_data()
		local display = r.SpawnedVehicleDisplayName or r.SpawnedVehicleName or "?"
		local tier = r.SpawnedVehicleTier
		table.insert(lines, string.format(
			"%s\n  -> %s%s%s",
			g.Path,
			display,
			tier and (" (tier " .. tostring(tier) .. ")") or "",
			r.RewardAttStillPresent and "  [reward att still present]" or ""
		))
	end
	return table.concat(lines, "\n")
end

local function render_diff(res)
	local d = res.DeltaVsPrevious
	if not d then return "(no previous scan — run Scan twice)" end
	local lines = {
		"DIFF vs previous",
		string.format("appeared=%d disappeared=%d changed=%d",
			d.Summary.Appeared, d.Summary.Disappeared, d.Summary.Changed),
	}
	for k, v in pairs(d.Summary.Transitions or {}) do
		table.insert(lines, "  transition " .. k .. " x" .. v)
	end
	if #d.GaragesChanged > 0 then
		table.insert(lines, "")
		table.insert(lines, "CHANGED")
		for _, c in ipairs(d.GaragesChanged) do
			table.insert(lines, string.format(
				"%s\n  state %s -> %s   interacted %s -> %s\n  spawn '%s' -> '%s'",
				c.Path, tostring(c.StateA), tostring(c.StateB),
				tostring(c.InteractedA), tostring(c.InteractedB),
				tostring(c.SpawnA), tostring(c.SpawnB)))
		end
	end
	return table.concat(lines, "\n")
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
		set_status("scanning… " .. v .. " nodes")
	end)
	busy = false
	scan_btn.Text = "Scan"
	scan_btn.BackgroundColor3 = Color3.fromRGB(69, 255, 171)
	if not ok then
		set_status("error: " .. tostring(res), Color3.fromRGB(255, 130, 130))
		label.Text = "scan failed:\n" .. tostring(res)
		return
	end
	last_result = res
	last_json = JSON.encode(res)
	local delta_note = ""
	if res.DeltaVsPrevious then
		delta_note = string.format(" · Δ %d/%d/%d",
			res.DeltaVsPrevious.Summary.Appeared,
			res.DeltaVsPrevious.Summary.Disappeared,
			res.DeltaVsPrevious.Summary.Changed)
	end
	set_status(string.format(
		"done [%s] — %d kept · %d dropped · %d total%s",
		res.CaptureMode,
		#res.Garages, res.GaragesDropped, #res.GaragesAll, delta_note),
		Color3.fromRGB(120, 220, 160))
	label.Text = render_list(res, res.Garages,
		"CAPTURED (" .. res.CaptureMode .. ") — " .. #res.Garages .. " of " .. #res.GaragesAll)
end)

mode_btn.MouseButton1Click:Connect(function()
	local cur = get_mode()
	set_mode(cur == "interacted" and "all" or "interacted")
	refresh_mode_btn()
	set_status("mode = " .. get_mode() .. " — rescan to apply",
		Color3.fromRGB(200, 180, 100))
end)

res_btn.MouseButton1Click:Connect(function()
	if not last_result then
		set_status("run a scan first", Color3.fromRGB(200, 180, 100))
		return
	end
	label.Text = render_results(last_result)
	set_status("results rendered", Color3.fromRGB(150, 150, 160))
end)

diff_btn.MouseButton1Click:Connect(function()
	if not last_result then
		set_status("run a scan first", Color3.fromRGB(200, 180, 100))
		return
	end
	label.Text = render_diff(last_result)
	set_status("diff rendered", Color3.fromRGB(150, 150, 160))
end)

copy_btn.MouseButton1Click:Connect(function()
	if last_json == "" then
		set_status("run a scan first", Color3.fromRGB(200, 180, 100))
		return
	end
	if type(setclipboard) == "function" then
		local ok, err = pcall(setclipboard, last_json)
		if ok then
			set_status("copied " .. #last_json .. " bytes", Color3.fromRGB(120, 220, 160))
		else
			set_status("setclipboard failed: " .. tostring(err), Color3.fromRGB(255, 130, 130))
		end
	else
		set_status("setclipboard not available", Color3.fromRGB(200, 180, 100))
	end
end)

if save_btn then
	save_btn.MouseButton1Click:Connect(function()
		if last_json == "" then
			set_status("run a scan first", Color3.fromRGB(200, 180, 100))
			return
		end
		local ts = os.date("!%Y%m%d_%H%M%S")
		local fname = "AuctionScope_" .. get_mode() .. "_" .. ts .. ".json"
		local ok, err = pcall(writefile, fname, last_json)
		if ok then
			set_status("saved → " .. fname, Color3.fromRGB(120, 220, 160))
		else
			set_status("writefile failed: " .. tostring(err), Color3.fromRGB(255, 130, 130))
		end
	end)
end

clear_btn.MouseButton1Click:Connect(function()
	label.Text = ""
	last_json = ""
	set_status("cleared", Color3.fromRGB(150, 150, 160))
end)

close_btn.MouseButton1Click:Connect(function()
	if type(getgenv) == "function" then getgenv().AuctionScope_GUI = nil end
	gui:Destroy()
end)

local minimized = false
min_btn.MouseButton1Click:Connect(function()
	minimized = not minimized
	body.Visible = not minimized
	root.Size = minimized and UDim2.new(0, W, 0, 38) or UDim2.new(0, W, 0, H)
end)

if type(getgenv) == "function" then
	getgenv().AuctionScope = {
		scan = run_scan,
		diff = Diff.compare,
		set_mode = function(m) set_mode(m); refresh_mode_btn() end,
		get_mode = get_mode,
		JSON = JSON,
		RewardAnalyzer = RewardAnalyzer,
	}
end
_G.AuctionScope = getgenv and getgenv().AuctionScope or { scan = run_scan, JSON = JSON }

set_status("ready [" .. get_mode() .. "] — tap Scan", Color3.fromRGB(150, 150, 160))
