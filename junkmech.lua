-- JunkMechanics.lua — full fixed build
-- Fixes applied: findPath stall, Move.Glide/roots truncation, Repair.Place stale root,
--   Seller.SellRick completion, Farm.Current clear on sale, Hub state exposure for HUD.
-- Theme module inlined at top; scrub kills Airflow's default purple.
-- Reconstructed (original file ended mid-Seller.SellRick): Farm.RecordSale/Forget/Run/Cycle,
--   Garage.Mark/Paint, Wheels.* methods, Airflow window build. Tune the Airflow API calls
--   if your Airflow fork uses different method names.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local PathfindingService= game:GetService("PathfindingService")
local CollectionService = game:GetService("CollectionService")
local HttpService       = game:GetService("HttpService")
local UserInputService  = game:GetService("UserInputService")
local Workspace         = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local Environment = type(getgenv) == "function" and getgenv() or _G

if type(Environment.JunkMechanicsHub) == "table" and type(Environment.JunkMechanicsHub.Unload) == "function" then
	pcall(Environment.JunkMechanicsHub.Unload)
end

-- ===== Theme (inline) ===================================================

local Theme = {}
Theme.P = {
	BG       = Color3.fromRGB(14, 14, 16),
	Panel    = Color3.fromRGB(22, 22, 26),
	PanelAlt = Color3.fromRGB(28, 28, 33),
	Border   = Color3.fromRGB(46, 46, 54),
	Text     = Color3.fromRGB(232, 232, 238),
	Muted    = Color3.fromRGB(140, 140, 152),
	Dim      = Color3.fromRGB(96, 96, 104),
	Accent   = Color3.fromRGB(232, 172, 92),
	Good     = Color3.fromRGB(132, 200, 146),
	Bad      = Color3.fromRGB(226, 108, 108),
	Warn     = Color3.fromRGB(226, 186, 108),
}

local function isPurple(c)
	if type(c) ~= "Color3" then return false end
	local r, g, b = c.R, c.G, c.B
	if b > r + 0.12 and b > g + 0.12 and b > 0.35 then return true end
	if r > 0.55 and b > 0.55 and g < 0.35 then return true end
	return false
end

local function isPurpleSeq(seq)
	if typeof(seq) ~= "ColorSequence" then return false end
	for _, kp in ipairs(seq.Keypoints) do
		if isPurple(kp.Value) then return true end
	end
	return false
end

local function scrub(item)
	if item:IsA("UIGradient") then
		if isPurpleSeq(item.Color) then item.Enabled = false end
		return
	end
	if item:IsA("GuiObject") then
		pcall(function()
			if isPurple(item.BackgroundColor3) then item.BackgroundColor3 = Theme.P.Panel end
		end)
		local stroke = item:FindFirstChildOfClass("UIStroke")
		if stroke then
			pcall(function()
				if isPurple(stroke.Color) then stroke.Color = Theme.P.Border end
			end)
		end
	end
	if item:IsA("TextLabel") or item:IsA("TextButton") or item:IsA("TextBox") then
		pcall(function()
			if isPurple(item.TextColor3) then item.TextColor3 = Theme.P.Text end
		end)
	end
end

function Theme.Scrub(root)
	for _, item in ipairs(root:GetDescendants()) do scrub(item) end
end

function Theme.Apply()
	local gui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not gui then return end
	Theme.Scrub(gui)
	task.delay(0.6, function() pcall(Theme.Scrub, gui) end)
	task.delay(1.5, function() pcall(Theme.Scrub, gui) end)
end

-- ===== Hub + Storage ====================================================

local Hub = {
	Running = true,
	Connections = {},
	Cleanups = {},
	Toggles = {},
	StatusRef = nil,
	StatsRef = nil,
	GetMoney = nil,
}
Environment.JunkMechanicsHub = Hub

local LibraryUrl = "https://raw.githubusercontent.com/PookiePepelsss/Airflow-UI/refs/heads/main/Source.luau"

local Storage = {
	Folder = "JunkMechanics",
	Configs = "JunkMechanics/Configs",
	Settings = { AutoLoad = "", AutoSave = false },
}

function Storage.Ensure(path)
	if type(isfolder) ~= "function" or type(makefolder) ~= "function" then return end
	pcall(function() if not isfolder(path) then makefolder(path) end end)
end

function Storage.Write(name, content)
	if type(writefile) ~= "function" then return false end
	Storage.Ensure(Storage.Folder)
	return (pcall(writefile, Storage.Folder .. "/" .. name, content))
end

function Storage.Read(name, legacy)
	if type(readfile) ~= "function" or type(isfile) ~= "function" then return nil end
	local path = Storage.Folder .. "/" .. name
	local ok, content = pcall(function()
		if isfile(path) then return readfile(path) end
		if legacy and isfile(legacy) then
			local old = readfile(legacy)
			if Storage.Write(name, old) and type(delfile) == "function" then
				pcall(delfile, legacy)
			end
			return old
		end
		return nil
	end)
	if ok and type(content) == "string" then return content end
	return nil
end

function Storage.Load(name, legacy)
	local content = Storage.Read(name, legacy)
	if not content then return nil end
	local ok, data = pcall(function() return HttpService:JSONDecode(content) end)
	if ok and type(data) == "table" then return data end
	return nil
end

function Storage.Save(name, data)
	local ok, content = pcall(function() return HttpService:JSONEncode(data) end)
	return ok and Storage.Write(name, content)
end

function Storage.LoadSettings()
	local data = Storage.Load("settings.json")
	if data then
		Storage.Settings.AutoLoad = type(data.AutoLoad) == "string" and data.AutoLoad or ""
		Storage.Settings.AutoSave = data.AutoSave == true
	end
end

function Storage.SaveSettings()
	Storage.Save("settings.json", Storage.Settings)
end

function Storage.HasConfig(name)
	if type(name) ~= "string" or name == "" or type(isfile) ~= "function" then return false end
	local ok, exists = pcall(isfile, Storage.Configs .. "/" .. name .. ".json")
	return ok and exists == true
end

Storage.Ensure(Storage.Folder)
Storage.Ensure(Storage.Configs)
Storage.LoadSettings()

-- ===== Module loading (Fix: short timeouts after first segment) =========

local Shared       = ReplicatedStorage:WaitForChild("Shared")
local GameData     = Shared:WaitForChild("Data")
local ClientFolder = ReplicatedStorage:WaitForChild("Client")

local function findPath(root, path)
	local current = root
	for index, name in ipairs(path) do
		if not current then return nil end
		current = current:FindFirstChild(name)
			or current:WaitForChild(name, index == 1 and 10 or 1)
	end
	return current
end

local function loadModule(root, path)
	local module = findPath(root, path)
	if not (module and module:IsA("ModuleScript")) then return nil end
	local ok, result = pcall(require, module)
	if ok then return result end
	return nil
end

local Net              = loadModule(Shared, { "Net" })
local ReplicaClient    = loadModule(Shared, { "Libs", "ReplicaClient" })
local VehicleData      = loadModule(GameData, { "Vehicles", "Data" }) or {}
local Pricing          = loadModule(GameData, { "Vehicles", "Pricing" })
local CarPartsData     = loadModule(GameData, { "CarParts", "Data" })
local JunkConstants    = loadModule(GameData, { "Junk", "Constants" }) or {}
local Junkyards        = loadModule(GameData, { "Junk", "Junkyards" })
local Networth         = loadModule(GameData, { "Analytics", "Networth" })
local SellConstants    = loadModule(GameData, { "Sell", "Constants" }) or {}
local Sellers          = loadModule(GameData, { "Sell", "Sellers" }) or {}
local MachineCatalog   = loadModule(GameData, { "Machines", "Catalog" }) or {}
local ProfileReplica   = loadModule(ClientFolder, { "Services", "ProfileReplica" })
local ConfirmationService = loadModule(ClientFolder, { "Services", "ConfirmationService" })
local PaintMaterials   = loadModule(GameData, { "PaintShop", "Materials" })
local RoadData         = loadModule(GameData, { "RoadGraph" })
local PaintCosts       = loadModule(GameData, { "PaintShop", "Costs" })
local VehicleModel     = loadModule(Shared, { "Util", "VehicleModel" })
local GeneralData      = loadModule(GameData, { "General", "Gen" })

if type(Net) ~= "table" then
	warn("Junk Mechanics: network module not found")
	return
end

local SellActions = SellConstants.Actions or { Accept = "Accept", Decline = "Decline", Negotiate = "Negotiate" }

local HoistStates, HoistActions
do
	local gameplay = findPath(ClientFolder, { "Controllers", "Gameplay" })
	local hoist = gameplay and gameplay:FindFirstChild("HoistMinigame")
	local seen = {}
	local function isEnum(value)
		local count = 0
		for key, item in pairs(value) do
			if type(key) ~= "string" or (type(item) ~= "string" and type(item) ~= "number") then
				return false
			end
			count = count + 1
		end
		return count >= 2 and count <= 12
	end
	local function scan(value, depth)
		if type(value) ~= "table" or seen[value] or depth > 3 then return end
		seen[value] = true
		if HoistActions == nil and rawget(value, "Complete") ~= nil and rawget(value, "Cancel") ~= nil and isEnum(value) then
			HoistActions = value
		end
		if HoistStates == nil and rawget(value, "Active") ~= nil and rawget(value, "Complete") == nil and isEnum(value) then
			HoistStates = value
		end
		for _, inner in pairs(value) do scan(inner, depth + 1) end
	end
	if hoist then
		for _, item in ipairs(hoist:GetDescendants()) do
			if item:IsA("ModuleScript") then
				local ok, result = pcall(require, item)
				if ok then scan(result, 0) end
			end
		end
	end
	if type(HoistActions) ~= "table" or type(HoistActions.Complete) ~= "number" then
		HoistActions = { Cancel = 0, Complete = 1 }
	end
	if type(HoistStates) ~= "table" or type(HoistStates.Active) ~= "number" then
		HoistStates = { Active = 0, Complete = 1, Cancelled = 2 }
	end
end

-- ===== Formatting =======================================================

local Suffixes = { "", "K", "M", "B", "T", "Qa" }

local function formatNumber(value)
	value = tonumber(value) or 0
	local negative = value < 0
	value = math.abs(value)
	local index = 1
	while value >= 1000 and index < #Suffixes do
		value = value / 1000
		index = index + 1
	end
	local text
	if index == 1 then
		text = tostring(math.floor(value + 0.5))
	else
		text = string.gsub(string.format("%.2f", value), "%.?0+$", "") .. Suffixes[index]
	end
	return (negative and "-" or "") .. text
end

local function formatMoney(value)
	value = tonumber(value) or 0
	local sign = value < 0 and "-" or ""
	local digits = tostring(math.floor(math.abs(value) + 0.5))
	local grouped = string.reverse((string.gsub(string.reverse(digits), "(%d%d%d)", "%1,")))
	grouped = string.gsub(grouped, "^,", "")
	return sign .. "$" .. grouped
end

local function formatTime(seconds)
	seconds = math.max(0, math.floor(tonumber(seconds) or 0))
	local hours = math.floor(seconds / 3600)
	local minutes = math.floor(seconds % 3600 / 60)
	local rest = seconds % 60
	if hours > 0 then return string.format("%d:%02d:%02d", hours, minutes, rest) end
	return string.format("%d:%02d", minutes, rest)
end

local function parseAmount(text)
	text = string.gsub(tostring(text or ""), "[%s,%$]", "")
	if text == "" then return 0 end
	local number, suffix = string.match(text, "^(%d*%.?%d+)(%a*)$")
	number = tonumber(number)
	if not number then return nil end
	if suffix == "" then return number end
	for index, name in ipairs(Suffixes) do
		if name ~= "" and string.lower(name) == string.lower(suffix) then
			return number * 1000 ^ (index - 1)
		end
	end
	return nil
end

local function flat(vector) return Vector3.new(vector.X, 0, vector.Z) end

local function unit(vector, fallback)
	if vector.Magnitude < 0.001 then return fallback or Vector3.new(1, 0, 0) end
	return vector.Unit
end

local function getRoot()
	local character = LocalPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function getHumanoid()
	local character = LocalPlayer.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function raycast(origin, direction, exclude)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude or {}
	params.IgnoreWater = true
	return Workspace:Raycast(origin, direction, params)
end

local function groundAt(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { LocalPlayer.Character, Workspace:FindFirstChild("Vehicles") }
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(position + Vector3.new(0, 6, 0), Vector3.new(0, -60, 0), params)
	return hit and hit.Position or position
end

local function getProfile()
	if type(ProfileReplica) ~= "table" then return nil end
	local replica = rawget(ProfileReplica, "_replica")
	if type(replica) == "table" and type(replica.Data) == "table" then return replica.Data end
	local ok, snapshot = pcall(function() return ProfileReplica:GetSnapshot() end)
	if ok and type(snapshot) == "table" then return snapshot end
	return nil
end

local function getMoney()
	local profile = getProfile()
	local economy = profile and profile.Economy
	return type(economy) == "table" and tonumber(economy.Money) or 0
end
Hub.GetMoney = getMoney

-- ===== Status + Stats ===================================================

local Status = {
	Text = "Idle",
	Detail = "",
	Since = os.clock(),
	Message = "-",
	Npc = "-",
	Log = {},
}
Hub.StatusRef = Status

local function setStatus(text, detail)
	detail = detail and tostring(detail) or ""
	if Status.Text ~= text or Status.Detail ~= detail then
		Status.Since = os.clock()
		table.insert(Status.Log, 1, os.date("%H:%M:%S") .. " " .. text .. (detail ~= "" and (" - " .. detail) or ""))
		if #Status.Log > 60 then table.remove(Status.Log) end
	end
	Status.Text = text
	Status.Detail = detail
end

local Stats = {
	StartMoney = nil,
	StartTime = os.clock(),
	Bought = 0, Sold = 0, Spent = 0, Earned = 0,
	Errors = 0, Repaired = 0,
	Wheels = 0, WheelSpent = 0,
	LastCar = nil, LastProfit = nil, BestProfit = nil,
	Cycles = 0, CycleTime = 0,
}
Hub.StatsRef = Stats

local Job = { Running = false, Cancel = false, Name = nil }

local function checkpoint()
	if not Hub.Running or Job.Cancel then error("JobCancelled", 0) end
end

local function sleep(seconds)
	local deadline = os.clock() + (seconds or 0)
	repeat
		checkpoint()
		task.wait(math.clamp(deadline - os.clock(), 0, 0.1))
	until os.clock() >= deadline
	checkpoint()
end

local function waitFor(predicate, timeout, step)
	local deadline = os.clock() + (timeout or 5)
	while os.clock() < deadline do
		checkpoint()
		local ok, result = pcall(predicate)
		if ok and result then return result end
		task.wait(step or 0.1)
	end
	local ok, result = pcall(predicate)
	if ok and result then return result end
	return nil
end

function Hub.On(event, callback)
	if type(event) ~= "table" or type(event.On) ~= "function" then return end
	local ok, disconnect = pcall(event.On, callback)
	if ok and disconnect ~= nil then table.insert(Hub.Cleanups, disconnect) end
end

function Hub.Fire(event, ...)
	if type(event) ~= "table" or type(event.Fire) ~= "function" then return false end
	local ok = pcall(event.Fire, ...)
	return ok
end

-- ===== State + Filter ===================================================

local State = {
	Farm = false, AutoBuy = false, AutoRepair = false, AutoSell = false,
	AutoMinigames = true, AntiAfk = true, QuickTravel = true,
	DriveSpeed = 70, TravelMode = "Teleport", GlideSpeed = 150,
	PlayerTeleport = true,
	RepairBattery = true, RepairMechanical = true, RepairEngine = true, RepairRadiator = true,
	AutoMissingParts = true,
	FixWheels = true, WheelMinWear = 0.3,
	Paint = true, PaintColor = "Random",
	UseGarage = true, UseAllGarageCars = false,
	MinWear = 0.02, WashDelay = 3, WeldDelay = 6,
	Seller = "Juan", UseLupin = true, Negotiate = false, MaxRisk = 20, RickMinPercent = 90,
}

local Filter = {
	Tiers = {}, Cars = {}, Junkyards = {},
	MinPrice = 0, MaxPrice = 0, MinProfit = 0, MinMargin = 0, Reserve = 0,
	Sort = "Best Profit",
}

-- ===== Catalogs =========================================================

local CarOptions, CarByLabel = {}, {}
do
	local list = {}
	for key, info in pairs(VehicleData) do
		if type(info) == "table" and tonumber(info.Price) then
			table.insert(list, {
				Key = key,
				Name = tostring(info.DisplayName or key),
				Tier = tonumber(info.Tier) or 0,
				Price = tonumber(info.Price) or 0,
			})
		end
	end
	table.sort(list, function(a, b)
		if a.Tier ~= b.Tier then return a.Tier < b.Tier end
		return a.Price < b.Price
	end)
	for _, entry in ipairs(list) do
		local label = string.format("T%d %s", entry.Tier, entry.Name)
		if CarByLabel[label] then label = label .. " (" .. entry.Key .. ")" end
		CarByLabel[label] = entry.Key
		table.insert(CarOptions, label)
	end
end

local JunkyardList = {}
if type(Junkyards) == "table" and type(Junkyards.ByGrade) == "table" then
	for grade, info in pairs(Junkyards.ByGrade) do
		if type(info) == "table" then
			table.insert(JunkyardList, {
				Grade = grade,
				Name = tostring(info.DisplayName or ("Junkyard " .. tostring(grade))),
				Required = tonumber(info.RequiredNetworth) or 0,
				Fee = tonumber(info.TeleportFee) or 5000,
			})
		end
	end
	table.sort(JunkyardList, function(a, b) return a.Grade < b.Grade end)
end

local JunkyardOptions, JunkyardByLabel = {}, {}
for _, entry in ipairs(JunkyardList) do
	JunkyardByLabel[entry.Name] = entry.Grade
	table.insert(JunkyardOptions, entry.Name)
end

local JunkyardFallback = {
	[1] = Vector3.new(553, 83, -1828),
	[2] = Vector3.new(486, 83, -2052),
	[3] = Vector3.new(1949, 83, -198),
	[4] = Vector3.new(2053, 83, 845),
}

local Places = {
	Workshop = Vector3.new(524, 84, -1330),
	Juan = Vector3.new(860, 83, -1596),
	Rick = Vector3.new(497, 83, -1714),
	MrLupin = Vector3.new(1258, 84, -100),
}

local function junkyardInfo(grade)
	for _, entry in ipairs(JunkyardList) do
		if entry.Grade == grade then return entry end
	end
	return nil
end

local function junkyardCenter(grade)
	local buildings = Workspace:FindFirstChild("Buildings")
	local yard = buildings and buildings:FindFirstChild("JunkYard")
	local grades = yard and yard:FindFirstChild("Grades")
	local folder = grades and grades:FindFirstChild(tostring(grade))
	local npc = folder and folder:FindFirstChild("Zack")
	if npc and npc:IsA("Model") then return npc:GetPivot().Position end
	return JunkyardFallback[grade]
end

local function junkyardUnlocked(grade)
	local info = junkyardInfo(grade)
	if not info or info.Required <= 0 then return true end
	local profile = getProfile()
	if not (profile and type(Networth) == "table" and type(Networth.Compute) == "function") then return true end
	local ok, value = pcall(Networth.Compute, profile)
	if not ok then return true end
	return (tonumber(value) or 0) >= info.Required
end

local function nearestJunkyard(position)
	local bestGrade, bestDistance
	for _, entry in ipairs(JunkyardList) do
		local center = junkyardCenter(entry.Grade)
		if center then
			local distance = (flat(center) - flat(position)).Magnitude
			if not bestDistance or distance < bestDistance then
				bestGrade, bestDistance = entry.Grade, distance
			end
		end
	end
	return bestGrade, bestDistance
end

-- ===== Car ==============================================================

local Car = {}

function Car.Get()
	local folder = Workspace:FindFirstChild("Vehicles")
	if not folder then return nil end
	local named = folder:FindFirstChild(tostring(LocalPlayer.UserId))
	if named and named:IsA("Model") and named:GetAttribute("OwnerUserId") == LocalPlayer.UserId and named.PrimaryPart then
		return named
	end
	for _, model in ipairs(folder:GetChildren()) do
		if model:IsA("Model") and model.PrimaryPart
			and model:GetAttribute("OwnerUserId") == LocalPlayer.UserId
			and model:GetAttribute("IsGarageDisplayVehicle") ~= true
			and model:GetAttribute("TutorialForUserId") == nil
			and model:GetAttribute("IsTestDrive") ~= true then
			return model
		end
	end
	return nil
end

function Car.Record(car)
	local profile = getProfile()
	local id = car and car:GetAttribute("GarageVehicleId")
	local garage = profile and profile.Garage
	local vehicles = type(garage) == "table" and garage.Vehicles
	if id and type(vehicles) == "table" then return vehicles[id] end
	return nil
end

function Car.Name(car)
	local key = car and car:GetAttribute("VehicleName")
	local info = key and VehicleData[key]
	return info and tostring(info.DisplayName or key) or tostring(key or "?"), key
end

function Car.Value(car)
	local record = Car.Record(car)
	local key = car and car:GetAttribute("VehicleName")
	if record and key and type(Pricing) == "table" and Pricing.ComputeStoredValue then
		local ok, value = pcall(Pricing.ComputeStoredValue, key, record)
		if ok and tonumber(value) then return value end
	end
	return nil
end

function Car.Condition(car)
	local record = Car.Record(car)
	local key = car and car:GetAttribute("VehicleName")
	if record and key and type(Pricing) == "table" and Pricing.ComputeStoredCondition then
		local ok, value = pcall(Pricing.ComputeStoredCondition, key, record)
		if ok and tonumber(value) then return value end
	end
	return nil
end

function Car.FullValue(key)
	if type(Pricing) == "table" and Pricing.ComputeSellPayout then
		local ok, value = pcall(Pricing.ComputeSellPayout, key, 1, 1)
		if ok and tonumber(value) then return value end
	end
	local info = VehicleData[key]
	local price = info and tonumber(info.Price) or 0
	local rate = info and tonumber(info.Profit) or 0
	return math.floor(price * (1 + math.clamp(rate, 0, 0.95)))
end

function Car.Seat(car)
	local seats = car and car:FindFirstChild("Seats")
	local seat = seats and seats:FindFirstChild("Drive")
	if seat and seat:IsA("BasePart") then return seat end
	return car and car:FindFirstChildWhichIsA("VehicleSeat", true)
end

function Car.Forward(car)
	local seat = Car.Seat(car)
	local look = seat and seat.CFrame.LookVector or -car:GetPivot().LookVector
	return unit(flat(look), Vector3.new(0, 0, -1))
end

function Car.Size(car)
	local _, size = car:GetBoundingBox()
	return math.max(size.X, size.Z) / 2, math.min(size.X, size.Z) / 2
end

function Car.PartsFolder(car)
	local primary = car and car.PrimaryPart
	return primary and primary:FindFirstChild("CarParts")
end

function Car.Installed(car, slot)
	local folder = Car.PartsFolder(car)
	if not folder then return nil end
	for _, item in ipairs(folder:GetChildren()) do
		if item.Name == slot and not item:IsA("Attachment") and item:GetAttribute("CarPart") == true then
			return item
		end
	end
	return nil
end

function Car.Drop(car)
	local primary = car and car.PrimaryPart
	local hitboxes = primary and primary:FindFirstChild("Hitboxes")
	local drop = hitboxes and hitboxes:FindFirstChild("Drop")
	if drop and drop:IsA("BasePart") then return drop end
	return nil
end

function Car.Hood(car)
	for _, item in ipairs(car:GetDescendants()) do
		if item:IsA("BasePart") and CollectionService:HasTag(item, "HoodPart") then return item end
	end
	local body = car:FindFirstChild("Body")
	local hood = body and body:FindFirstChild("Hood")
	if hood then
		if hood:IsA("BasePart") then return hood end
		return hood:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

function Car.HoodOpen(car)
	local hood = Car.Hood(car)
	local primary = car and car.PrimaryPart
	if not (hood and primary) then return nil end
	local relative = primary.CFrame:ToObjectSpace(hood.CFrame)
	return math.deg(math.acos(math.clamp(relative.UpVector.Y, -1, 1))) > 25
end

function Car.StandPoint(car, point)
	local center = car:GetPivot().Position
	local forward = Car.Forward(car)
	local halfLength = Car.Size(car)
	local front = center + forward * (halfLength + 3.5)
	local back = center - forward * (halfLength + 3.5)
	local choice = back
	if (front - point).Magnitude < (back - point).Magnitude then choice = front end
	local root = getRoot()
	return Vector3.new(choice.X, root and root.Position.Y or point.Y, choice.Z)
end

local SlotNeeds = {
	CylinderHead = "Engine",
	Transmission = "Engine",
	IntakeManifold = "CylinderHead",
	ExhaustManifold = "CylinderHead",
	Turbocharger = "CylinderHead",
	Supercharger = "CylinderHead",
}

function Car.SlotFilled(car, slot)
	local record = Car.Record(car)
	local slots = record and record.CarParts
	local info = type(slots) == "table" and slots[slot]
	if type(info) ~= "table" then return true end
	return type(info.Variant) == "string" and info.Variant ~= ""
end

function Car.MissingSlots(car)
	local list = {}
	local record = Car.Record(car)
	local slots = record and record.CarParts
	if type(slots) ~= "table" then return list end
	local groups = type(CarPartsData) == "table" and CarPartsData.Groups
	for slot, info in pairs(slots) do
		local group = type(groups) == "table" and groups[slot]
		local optional = type(group) == "table" and group.Optional == true
		if not optional and type(info) == "table" and info.Variant == "" then
			table.insert(list, slot)
		end
	end
	return list
end

local ExtractOrder = { "IntakeManifold", "ExhaustManifold", "Radiator", "Battery", "CylinderHead", "Transmission", "Engine" }
local ExtractRank = {}
for index, slot in ipairs(ExtractOrder) do ExtractRank[slot] = index end

-- ===== Parts ============================================================

local Parts = {}

function Parts.Kind(slot)
	if slot == "Engine" then return "Engine" end
	local groups = type(CarPartsData) == "table" and CarPartsData.Groups
	local group = type(groups) == "table" and groups[slot]
	local partType = type(group) == "table" and group.Type
	if partType == "Mechanical" or partType == "Battery" or partType == "Washable" then return partType end
	if slot == "Battery" then return "Battery" end
	if slot == "Radiator" then return "Washable" end
	return nil
end

function Parts.Enabled(kind)
	if kind == "Battery" then return State.RepairBattery end
	if kind == "Mechanical" then return State.RepairMechanical end
	if kind == "Engine" then return State.RepairEngine end
	if kind == "Washable" then return State.RepairRadiator end
	return false
end

function Parts.Worn(car)
	local list = {}
	local record = Car.Record(car)
	local slots = record and record.CarParts
	if type(slots) ~= "table" then return list end
	for slot, info in pairs(slots) do
		if type(info) == "table" and type(info.Variant) == "string" and info.Variant ~= "" then
			local wear = tonumber(info.Wear) or 0
			local kind = Parts.Kind(slot)
			if kind and wear > State.MinWear and Parts.Enabled(kind) then
				table.insert(list, { Slot = slot, Kind = kind, Wear = wear })
			end
		end
	end
	table.sort(list, function(a, b)
		return (ExtractRank[a.Slot] or 99) < (ExtractRank[b.Slot] or 99)
	end)
	return list
end

function Parts.Slot(item)
	local slot = item:GetAttribute("Slot")
	if type(slot) == "string" and slot ~= "" then return slot end
	local name = item:GetAttribute("CarPartName")
	if type(name) ~= "string" then return nil end
	if type(CarPartsData) == "table" and type(CarPartsData.GetVariant) == "function" then
		local ok, variant = pcall(CarPartsData.GetVariant, name)
		if ok and type(variant) == "table" and type(variant.Group) == "string" then
			return variant.Group
		end
	end
	return (string.match(name, "^([^:]+)"))
end

function Parts.Extracted(vehicleKey)
	local list = {}
	local folder = Workspace:FindFirstChild("ExtractedCarParts")
	if not folder then return list end
	for _, item in ipairs(folder:GetChildren()) do
		if item:GetAttribute("OwnerUserId") == LocalPlayer.UserId and Parts.Slot(item) ~= nil then
			local source = item:GetAttribute("SourceVehicleName")
			if vehicleKey == nil or source == nil or source == vehicleKey then
				table.insert(list, item)
			end
		end
	end
	return list
end

function Parts.FindExtracted(slot, vehicleKey)
	for _, item in ipairs(Parts.Extracted(vehicleKey)) do
		if Parts.Slot(item) == slot then return item end
	end
	return nil
end

function Parts.Body(target)
	if target:IsA("BasePart") then return target end
	if target:IsA("Model") then return target.PrimaryPart or target:FindFirstChildWhichIsA("BasePart", true) end
	return nil
end

function Parts.Position(target)
	local body = Parts.Body(target)
	if body then return body.Position end
	if target:IsA("Model") then return target:GetPivot().Position end
	return nil
end

function Parts.Wear(target)
	return tonumber(target:GetAttribute("Wear")) or 0
end

-- ===== Carry ============================================================

local Carry = { Target = nil, Goal = nil, LastSend = 0 }

table.insert(Hub.Connections, RunService.PostSimulation:Connect(function()
	local target = Carry.Target
	if not target then return end
	if not target.Parent or target:GetAttribute("DraggedByUserId") ~= LocalPlayer.UserId then return end
	local root = getRoot()
	if not root then return end
	local goal = Carry.Goal
	if typeof(goal) ~= "Vector3" then
		goal = root.Position + unit(flat(root.CFrame.LookVector)) * 4.5 + Vector3.new(0, Carry.Height or 1.5, 0)
	end
	local body = Parts.Body(target)
	local align = body and body:FindFirstChildOfClass("AlignPosition")
	if align then align.Position = goal end
	local now = os.clock()
	if now - Carry.LastSend >= 1 / 30 then
		Carry.LastSend = now
		pcall(Net.DragPositionUpdated.Fire, goal.X, goal.Y, goal.Z)
	end
end))

function Parts.Grab(target)
	if target:GetAttribute("DraggedByUserId") == LocalPlayer.UserId then
		Carry.Target = target
		Carry.Goal = nil
		return true
	end
	for _ = 1, 3 do
		checkpoint()
		if not target.Parent or target:GetAttribute("InMachine") == true then return false end
		Hub.Fire(Net.DragGrabRequested, target)
		local grabbed = waitFor(function()
			local body = Parts.Body(target)
			return target:GetAttribute("DraggedByUserId") == LocalPlayer.UserId
				and body ~= nil and body:FindFirstChildOfClass("AlignPosition") ~= nil
		end, 2)
		if grabbed then
			Carry.Target = target
			Carry.Goal = nil
			return true
		end
		sleep(0.3)
	end
	return false
end

function Parts.Release()
	Carry.Target = nil
	Carry.Goal = nil
	Hub.Fire(Net.DragReleaseRequested)
end

-- ===== Machines =========================================================

local Machines = {}

local MachineTags = {
	Battery    = MachineCatalog.BatteryCharger and MachineCatalog.BatteryCharger.Tag or "BATTERY_CHARGER",
	Mechanical = MachineCatalog.GrindingMachine and MachineCatalog.GrindingMachine.Tag or "GRINDING_MACHINE",
	Engine     = MachineCatalog.Hoist and MachineCatalog.Hoist.Tag or "HOIST_MACHINE",
	Washable   = MachineCatalog.Sink and MachineCatalog.Sink.Tag or "SINK",
}

local MachineSpots = {
	Battery    = MachineCatalog.BatteryCharger and MachineCatalog.BatteryCharger.PositionTag or "BatteryChargerPos",
	Mechanical = MachineCatalog.GrindingMachine and MachineCatalog.GrindingMachine.PositionTag or "GRINDING_VISUALS",
	Washable   = MachineCatalog.Sink and MachineCatalog.Sink.PositionTag or "WATER_VISUALS",
}

local MachineTimeouts = { Battery = 35, Mechanical = 45, Engine = 50, Washable = 40 }
local LiftTag = MachineCatalog.Hydraulics and MachineCatalog.Hydraulics.Tag or "HYDRAULICS"

function Machines.Zone(machine, kind)
	local hitbox = machine:FindFirstChild("Hitbox", true)
	if hitbox and hitbox:IsA("BasePart") then return hitbox.Position end
	local pivot = machine:GetPivot().Position
	local tag = MachineSpots[kind]
	if tag then
		local best, bestDistance
		for _, item in ipairs(CollectionService:GetTagged(tag)) do
			local position
			if item:IsA("Attachment") then position = item.WorldPosition
			elseif item:IsA("BasePart") then position = item.Position end
			if position then
				local distance = (position - pivot).Magnitude
				if distance < 10 and (not bestDistance or distance < bestDistance) then
					best, bestDistance = position, distance
				end
			end
		end
		if best then return best + Vector3.new(0, 0.8, 0) end
	end
	return pivot + Vector3.new(0, 1.5, 0)
end

function Machines.Find(kind, near, reserved)
	local tag = MachineTags[kind]
	if not tag then return nil end
	local best, bestDistance
	for _, machine in ipairs(CollectionService:GetTagged(tag)) do
		if machine:IsA("Model") and machine:IsDescendantOf(Workspace)
			and not reserved[machine] and machine:GetAttribute("Occupied") ~= true then
			local position = Machines.Zone(machine, kind)
			if position.Y > -40 then
				local distance = (position - near).Magnitude
				if distance < 160 and (not bestDistance or distance < bestDistance) then
					best, bestDistance = machine, distance
				end
			end
		end
	end
	return best
end

function Machines.LiftBusy(lift, myCar)
	local vehicles = Workspace:FindFirstChild("Vehicles")
	if not vehicles then return false end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { vehicles }
	local parts = Workspace:GetPartBoundsInBox(lift:GetPivot(), Vector3.new(9, 14, 9), params)
	for _, part in ipairs(parts) do
		if not (myCar and part:IsDescendantOf(myCar)) then return true end
	end
	return false
end

function Machines.FindLift(near, myCar)
	local best, bestDistance
	for _, lift in ipairs(CollectionService:GetTagged(LiftTag)) do
		if lift:IsA("Model") and lift:IsDescendantOf(Workspace) then
			local position = lift:GetPivot().Position
			if position.Y > 0 and (flat(position) - flat(Places.Workshop)).Magnitude < 150 then
				local blocked = lift:GetAttribute("BlockedByUserId")
				local free = lift:GetAttribute("Occupied") ~= true and (blocked == nil or blocked == LocalPlayer.UserId)
				if free and not Machines.LiftBusy(lift, myCar) then
					local distance = (position - near).Magnitude
					if not bestDistance or distance < bestDistance then
						best, bestDistance = lift, distance
					end
				end
			end
		end
	end
	return best
end

function Machines.LiftLayout(lift)
	local pivot = lift:GetPivot()
	local exclude = { LocalPlayer.Character, Workspace:FindFirstChild("Vehicles"), Workspace:FindFirstChild("ExtractedCarParts") }
	local floor = raycast(pivot.Position + Vector3.new(0, 2, 0), Vector3.new(0, -20, 0), exclude)
	local floorY = floor and floor.Position.Y or (pivot.Position.Y - 6)
	local center = Vector3.new(pivot.Position.X, floorY, pivot.Position.Z)
	local look = unit(flat(pivot.LookVector), Vector3.new(0, 0, -1))
	local across = Vector3.new(-look.Z, 0, look.X)
	local origin = center + Vector3.new(0, 2.5, 0)
	local hitA = raycast(origin, across * 40, exclude)
	local hitB = raycast(origin, -across * 40, exclude)
	local freeA = hitA and hitA.Distance or 40
	local freeB = hitB and hitB.Distance or 40
	local entrance = freeA >= freeB and across or -across
	return center, entrance
end

-- ===== Move / Pace ======================================================

local Move = {}
local Travel = { Last = nil }

local function ownsPart(part)
	if type(isnetworkowner) ~= "function" or not part then return true end
	local ok, result = pcall(isnetworkowner, part)
	return not ok or result == true
end

function Move.Stream(position)
	pcall(function() LocalPlayer:RequestStreamAroundAsync(position, 2) end)
end

function Move.Path(from, to, radius, walking)
	local path = PathfindingService:CreatePath({
		AgentRadius = radius,
		AgentHeight = walking and 5 or 6,
		AgentCanJump = walking == true,
		AgentCanClimb = false,
		WaypointSpacing = walking and 4 or 10,
	})
	local ok = pcall(function() path:ComputeAsync(from, to) end)
	if ok and path.Status == Enum.PathStatus.Success then
		local waypoints = path:GetWaypoints()
		if #waypoints >= 2 then return waypoints end
	end
	return nil
end

function Move.Distance(goal)
	local root = getRoot()
	if not root then return math.huge end
	return (flat(root.Position) - flat(goal)).Magnitude
end

local Pace = {
	HopRange = 80, Limit = 200, Recover = 16,
	Debt = 0, Stamp = os.clock(), Penalty = 0, Resets = 0, Sprinting = false,
}

function Pace.Settle()
	local now = os.clock()
	Pace.Debt = math.max(0, Pace.Debt - (now - Pace.Stamp) * Pace.Recover)
	Pace.Stamp = now
	return Pace.Debt
end

function Pace.Allows(distance)
	return os.clock() > Pace.Penalty and Pace.Settle() + distance <= Pace.Limit
end

function Move.Sprint(on)
	on = on == true
	if Pace.Sprinting == on then return end
	Pace.Sprinting = on
	Hub.Fire(Net.StaminaSprintToggled, on)
end

function Move.Unseat()
	local humanoid = getHumanoid()
	if not (humanoid and humanoid.SeatPart) then return true end
	local seat = humanoid.SeatPart
	local vehicle = seat:FindFirstAncestorOfClass("Model")
	while vehicle and vehicle.Parent and vehicle.Parent ~= Workspace:FindFirstChild("Vehicles") do
		vehicle = vehicle.Parent:FindFirstAncestorOfClass("Model")
	end
	if vehicle then Move.ExitCar(vehicle)
	else
		humanoid.Sit = false
		sleep(0.6)
	end
	return humanoid.SeatPart == nil
end

function Move.Fly(goal, tolerance, speed)
	local character = LocalPlayer.Character
	local root, humanoid = getRoot(), getHumanoid()
	if not (character and root and humanoid) then return false end
	if not Move.Unseat() then return false end
	tolerance = tolerance or 2
	local stopDistance = tolerance > 3 and (tolerance - 1.5) or 0.3
	if Move.Distance(goal) <= stopDistance then return true end
	speed = speed or State.GlideSpeed
	if Carry.Target then speed = math.min(speed, 90) end
	local saved, touch = {}, {}
	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") then
			saved[part] = part.CanCollide
			touch[part] = part.CanTouch
			part.CanCollide = false
			part.CanTouch = false
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, Workspace:FindFirstChild("Vehicles"), Workspace:FindFirstChild("ExtractedCarParts") }
	params.RespectCanCollide = true
	local floor = Workspace:Raycast(root.Position, Vector3.new(0, -12, 0), params)
	local hip = floor and (root.Position.Y - floor.Position.Y) or 3
	if hip < 2 or hip > 5 then hip = 3 end
	local origin = root.Position
	local commanded = origin
	local lastY = commanded.Y
	local finished, reset = false, false
	local connection
	connection = RunService.Heartbeat:Connect(function(dt)
		if not Hub.Running or Job.Cancel or not root.Parent or humanoid.SeatPart then
			finished = true
			connection:Disconnect()
			return
		end
		dt = math.max(dt, 1 / 240)
		if (flat(root.Position) - flat(commanded)).Magnitude > speed * dt * 1.5 + 6 then
			Pace.Last = string.format("%s %s | flew %.0f/%.0f | jumped %.0f | anchored %s",
				os.date("%H:%M:%S"), Status.Text .. (Status.Detail ~= "" and (" - " .. Status.Detail) or ""),
				(flat(commanded) - flat(origin)).Magnitude, (flat(goal) - flat(origin)).Magnitude,
				(flat(root.Position) - flat(commanded)).Magnitude, tostring(root.Anchored))
			reset = true
			finished = true
			connection:Disconnect()
			return
		end
		local delta = flat(goal - commanded)
		local distance = delta.Magnitude
		if distance <= stopDistance then
			root.CFrame = CFrame.new(commanded) * root.CFrame.Rotation
			root.AssemblyLinearVelocity = Vector3.zero
			finished = true
			connection:Disconnect()
			return
		end
		local direction = delta.Unit
		local nextPosition = commanded + direction * math.min(speed * dt, distance)
		local hit = Workspace:Raycast(Vector3.new(nextPosition.X, lastY + 4, nextPosition.Z), Vector3.new(0, -14, 0), params)
		if hit then
			local candidate = hit.Position.Y + hip
			if math.abs(candidate - lastY) < 3 then lastY = candidate end
		end
		commanded = Vector3.new(nextPosition.X, lastY, nextPosition.Z)
		root.CFrame = CFrame.lookAt(commanded, commanded + direction)
		root.AssemblyLinearVelocity = direction * speed
	end)
	table.insert(Hub.Connections, connection)
	local deadline = os.clock() + 4 + Move.Distance(goal) / math.max(speed, 1) * 2
	while not finished and os.clock() < deadline do task.wait(0.03) end
	if connection.Connected then connection:Disconnect() end
	for part, value in pairs(saved) do
		if part.Parent then part.CanCollide = value end
	end
	root.AssemblyLinearVelocity = Vector3.zero
	task.delay(0.5, function()
		for part, value in pairs(touch) do
			if part.Parent then part.CanTouch = value end
		end
	end)
	Pace.Settle()
	Pace.Debt = Pace.Debt + (flat(commanded) - flat(origin)).Magnitude
	if reset then
		Pace.Resets = Pace.Resets + 1
		Pace.Penalty = os.clock() + 120
		Pace.Debt = Pace.Limit
		sleep(0.5)
		return false
	end
	if Carry.Target then sleep(0.1)
	elseif (flat(commanded) - flat(origin)).Magnitude < 25 then sleep(0.2)
	else sleep(0.4) end
	return Move.Distance(goal) <= math.max(tolerance, stopDistance + 0.5)
end

function Move.Run(goal, tolerance, timeout)
	tolerance = tolerance or 3
	local deadline = os.clock() + (timeout or 45)
	if not Move.Unseat() then return false end
	local humanoid
	Move.Sprint(true)
	local ok, result = pcall(function()
		local failures = 0
		while os.clock() < deadline do
			checkpoint()
			local root
			humanoid, root = getHumanoid(), getRoot()
			if not (humanoid and root) then
				sleep(0.5)
			elseif humanoid.SeatPart then
				return false
			else
				if Move.Distance(goal) <= tolerance then return true end
				local waypoints = Move.Path(root.Position, goal, 2, true) or {
					{ Position = root.Position, Action = Enum.PathWaypointAction.Walk },
					{ Position = goal, Action = Enum.PathWaypointAction.Walk },
				}
				local moved = 0
				local stuck = false
				for index = 2, #waypoints do
					local waypoint = waypoints[index]
					if waypoint.Action == Enum.PathWaypointAction.Jump then humanoid.Jump = true end
					humanoid:MoveTo(waypoint.Position)
					local last, lastMove = root.Position, os.clock()
					while (flat(root.Position) - flat(waypoint.Position)).Magnitude > 2 do
						checkpoint()
						if Move.Distance(goal) <= tolerance then return true end
						if os.clock() > deadline or humanoid.SeatPart then return Move.Distance(goal) <= tolerance end
						local step = (root.Position - last).Magnitude
						if step > 1 then
							moved = moved + step
							last, lastMove = root.Position, os.clock()
						elseif os.clock() - lastMove > 0.7 then
							humanoid.Jump = true
							if os.clock() - lastMove > 2 then
								stuck = true
								break
							end
						end
						task.wait(0.05)
					end
					if stuck then break end
				end
				if Move.Distance(goal) <= tolerance then return true end
				if moved < 4 then
					failures = failures + 1
					if failures >= 4 then return false end
					local direction = unit(flat(goal - root.Position))
					if Pace.Allows(8) then
						Move.Fly(root.Position + direction * math.min(8, Move.Distance(goal)), 1.5, 40)
					else
						humanoid.Jump = true
						humanoid:MoveTo(root.Position - direction * 4 + Vector3.new(direction.Z, 0, -direction.X) * 4)
						task.wait(0.6)
					end
				end
			end
		end
		return Move.Distance(goal) <= tolerance
	end)
	Move.Sprint(false)
	local stopHumanoid, stopRoot = getHumanoid(), getRoot()
	if stopHumanoid and stopRoot then stopHumanoid:MoveTo(stopRoot.Position) end
	if not ok then error(result, 0) end
	return result == true
end

function Move.WalkTo(goal, tolerance, timeout)
	tolerance = tolerance or 3
	local distance = Move.Distance(goal)
	if State.PlayerTeleport and distance <= Pace.HopRange and Pace.Allows(distance) then
		if Move.Fly(goal, tolerance) then return true end
		if os.clock() > Pace.Penalty then return Move.Distance(goal) <= tolerance end
	end
	return Move.Run(goal, tolerance, timeout)
end

function Move.Hop(target)
	local root = getRoot()
	if not root then return end
	local delta = target - root.Position
	if delta.Magnitude > 14 then target = root.Position + delta.Unit * 14 end
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = CFrame.new(target) * root.CFrame.Rotation
end

function Move.StopCar(car)
	local primary = car and car.PrimaryPart
	if primary then
		primary.AssemblyLinearVelocity = Vector3.new(0, math.min(primary.AssemblyLinearVelocity.Y, 0), 0)
		primary.AssemblyAngularVelocity = Vector3.zero
	end
end

function Move.Reverse(car, seconds)
	local primary = car.PrimaryPart
	local deadline = os.clock() + seconds
	while os.clock() < deadline and primary.Parent do
		checkpoint()
		local back = -Car.Forward(car)
		primary.AssemblyLinearVelocity = Vector3.new(back.X * 14, math.min(primary.AssemblyLinearVelocity.Y, 4), back.Z * 14)
		task.wait()
	end
	Move.StopCar(car)
end

-- ===== Roads ============================================================

local Roads = { Graph = nil, Edges = nil }

function Roads.Sample(a, b, link)
	local points = { a }
	if link.UseSpline == true and typeof(link.CP1) == "Vector3" and typeof(link.CP2) == "Vector3" then
		local p1, p2 = a + link.CP1, b + link.CP2
		local steps = math.max(4, math.ceil((tonumber(link.Length) or (b - a).Magnitude) / 6))
		for i = 1, steps - 1 do
			local t = i / steps
			local u = 1 - t
			table.insert(points, a * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + b * (t * t * t))
		end
	else
		local steps = math.max(1, math.floor((b - a).Magnitude / 10))
		for i = 1, steps - 1 do table.insert(points, a:Lerp(b, i / steps)) end
	end
	table.insert(points, b)
	return points
end

function Roads.Load()
	if Roads.Graph then return Roads.Graph end
	if type(RoadData) ~= "table" then return nil end
	local graph, edges = {}, {}
	for id, info in pairs(RoadData) do
		if type(info) == "table" and typeof(info.Position) == "Vector3" then
			graph[id] = { Id = id, Position = info.Position, Links = {} }
		end
	end
	for id, info in pairs(RoadData) do
		local from = graph[id]
		if from and type(info.Connections) == "table" then
			for other, link in pairs(info.Connections) do
				local to = graph[other]
				if to and type(link) == "table" then
					local points = Roads.Sample(from.Position, to.Position, link)
					local length = 0
					for i = 2, #points do length = length + (points[i] - points[i - 1]).Magnitude end
					local edge = { From = id, To = other, Points = points, Length = length, Both = link.Direction ~= "forward" }
					table.insert(edges, edge)
					table.insert(from.Links, { To = other, Edge = edge, Reverse = false })
					if edge.Both then
						table.insert(to.Links, { To = id, Edge = edge, Reverse = true })
					end
				end
			end
		end
	end
	Roads.Graph, Roads.Edges = graph, edges
	return graph
end

local function segmentClosest(position, a, b)
	local ab = flat(b - a)
	local denominator = ab:Dot(ab)
	local t = 0
	if denominator > 0 then t = math.clamp(flat(position - a):Dot(ab) / denominator, 0, 1) end
	return a + (b - a) * t, t
end

function Roads.Project(position)
	local best
	for _, edge in ipairs(Roads.Edges or {}) do
		local points = edge.Points
		for i = 1, #points - 1 do
			local point, t = segmentClosest(position, points[i], points[i + 1])
			local score = (flat(point) - flat(position)).Magnitude + math.abs(point.Y - position.Y) * 3
			if not best or score < best.Score then
				best = { Edge = edge, Index = i, T = t, Point = point, Score = score }
			end
		end
	end
	return best
end

local function forwardPart(spot)
	local points = spot.Edge.Points
	local list = { spot.Point }
	local length = (points[spot.Index + 1] - spot.Point).Magnitude
	for i = spot.Index + 1, #points do
		table.insert(list, points[i])
		if i > spot.Index + 1 then length = length + (points[i] - points[i - 1]).Magnitude end
	end
	return list, length
end

local function backwardPart(spot)
	local points = spot.Edge.Points
	local list = { spot.Point }
	local length = (spot.Point - points[spot.Index]).Magnitude
	for i = spot.Index, 1, -1 do
		table.insert(list, points[i])
		if i < spot.Index then length = length + (points[i] - points[i + 1]).Magnitude end
	end
	return list, length
end

local function reversed(list)
	local result = {}
	for i = #list, 1, -1 do table.insert(result, list[i]) end
	return result
end

local function appendPoints(target, source, skipFirst)
	for i = skipFirst and 2 or 1, #source do
		local point = source[i]
		local last = target[#target]
		if not last or (point - last).Magnitude > 0.5 then
			table.insert(target, point)
		end
	end
end

function Roads.Route(from, to)
	local graph = Roads.Load()
	if not graph then return nil end
	local startSpot = Roads.Project(from)
	local goalSpot = Roads.Project(to)
	if not startSpot or not goalSpot then return nil end
	if startSpot.Edge == goalSpot.Edge then
		local a = startSpot.Index + startSpot.T
		local b = goalSpot.Index + goalSpot.T
		if b >= a or startSpot.Edge.Both then
			local points = startSpot.Edge.Points
			local list = { startSpot.Point }
			if b >= a then
				for i = startSpot.Index + 1, goalSpot.Index do table.insert(list, points[i]) end
			else
				for i = startSpot.Index, goalSpot.Index + 1, -1 do table.insert(list, points[i]) end
			end
			table.insert(list, goalSpot.Point)
			return list, startSpot, goalSpot
		end
	end
	local distance, previous, entry, done = {}, {}, {}, {}
	local starts = {}
	local forwardList, forwardLength = forwardPart(startSpot)
	starts[startSpot.Edge.To] = { Points = forwardList, Length = forwardLength }
	if startSpot.Edge.Both then
		local backList, backLength = backwardPart(startSpot)
		local current = starts[startSpot.Edge.From]
		if not current or backLength < current.Length then
			starts[startSpot.Edge.From] = { Points = backList, Length = backLength }
		end
	end
	for id, start in pairs(starts) do
		distance[id] = start.Length
		previous[id] = false
	end
	while true do
		local node, best = nil, math.huge
		for id, value in pairs(distance) do
			if not done[id] and value < best then node, best = id, value end
		end
		if not node then break end
		done[node] = true
		for _, link in ipairs(graph[node].Links) do
			local cost = best + link.Edge.Length
			if not done[link.To] and (distance[link.To] == nil or cost < distance[link.To]) then
				distance[link.To] = cost
				previous[link.To] = node
				entry[link.To] = link
			end
		end
	end
	local goalPoints = goalSpot.Edge.Points
	local finish, finishTail, finishCost
	if distance[goalSpot.Edge.From] then
		local tail = {}
		for i = 1, goalSpot.Index do table.insert(tail, goalPoints[i]) end
		table.insert(tail, goalSpot.Point)
		local length = 0
		for i = 2, #tail do length = length + (tail[i] - tail[i - 1]).Magnitude end
		finish, finishTail, finishCost = goalSpot.Edge.From, tail, distance[goalSpot.Edge.From] + length
	end
	if goalSpot.Edge.Both and distance[goalSpot.Edge.To] then
		local tail = {}
		for i = #goalPoints, goalSpot.Index + 1, -1 do table.insert(tail, goalPoints[i]) end
		table.insert(tail, goalSpot.Point)
		local length = 0
		for i = 2, #tail do length = length + (tail[i] - tail[i - 1]).Magnitude end
		local cost = distance[goalSpot.Edge.To] + length
		if not finishCost or cost < finishCost then
			finish, finishTail, finishCost = goalSpot.Edge.To, tail, cost
		end
	end
	if not finish then return nil end
	local chain = {}
	local node = finish
	while node do
		table.insert(chain, 1, node)
		local before = previous[node]
		if before == false or before == nil then break end
		node = before
	end
	local list = {}
	appendPoints(list, starts[chain[1]].Points, false)
	for i = 2, #chain do
		local link = entry[chain[i]]
		local points = link.Reverse and reversed(link.Edge.Points) or link.Edge.Points
		appendPoints(list, points, true)
	end
	appendPoints(list, finishTail, true)
	return list, startSpot, goalSpot
end

function Move.Densify(points, spacing)
	local result = {}
	for i = 1, #points do
		local point = points[i]
		if i > 1 then
			local previousPoint = points[i - 1]
			local gap = (point - previousPoint).Magnitude
			local steps = math.floor(gap / spacing)
			for step = 1, steps - 1 do
				table.insert(result, previousPoint:Lerp(point, step / steps))
			end
		end
		table.insert(result, point)
	end
	return result
end

function Move.StartPoint(car, goal)
	local center = car:GetPivot().Position
	local forward = Car.Forward(car)
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local halfLength, halfWidth = Car.Size(car)
	local toGoal = unit(flat(goal - center), forward)
	local sides = {
		forward * (halfLength + 4),
		(right:Dot(toGoal) >= 0 and right or -right) * (halfWidth + 4),
		(right:Dot(toGoal) >= 0 and -right or right) * (halfWidth + 4),
		-forward * (halfLength + 4),
	}
	local exclude = { car, LocalPlayer.Character }
	local origin = center + Vector3.new(0, 1.5, 0)
	for _, offset in ipairs(sides) do
		if not raycast(origin, offset, exclude) then
			local ground = raycast(origin + offset + Vector3.new(0, 3, 0), Vector3.new(0, -14, 0), exclude)
			if ground then return Vector3.new(ground.Position.X, center.Y, ground.Position.Z) end
		end
	end
	return center + forward * (halfLength + 4)
end

function Move.CarPathPoints(car, from, to)
	local _, halfWidth = Car.Size(car)
	for _, radius in ipairs({ math.clamp(halfWidth + 1.5, 3, 6.5), math.clamp(halfWidth + 0.5, 2.5, 5), 2.5 }) do
		local waypoints = Move.Path(from, to, radius, false)
		if waypoints then
			local list = {}
			for _, waypoint in ipairs(waypoints) do table.insert(list, waypoint.Position) end
			return list
		end
	end
	return nil
end

function Move.Occupied(position, car)
	local vehicles = Workspace:FindFirstChild("Vehicles")
	if not vehicles then return false end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { vehicles }
	for _, part in ipairs(Workspace:GetPartBoundsInRadius(position + Vector3.new(0, 2, 0), 5, params)) do
		if not part:IsDescendantOf(car) then return true end
	end
	return false
end

function Move.ClearBlocked(car, points)
	local count = #points
	local cache = {}
	local function occupied(index)
		local value = cache[index]
		if value == nil then
			value = Move.Occupied(points[index], car)
			cache[index] = value
		end
		return value
	end
	local result = {}
	local i = 1
	local detours = 0
	while i <= count do
		if i > 2 and i < count - 1 and occupied(i) and detours < 6 then
			local j = i
			while j < count and occupied(j) do j = j + 1 end
			local after = math.min(count, j + 2)
			for _ = 1, 2 do
				if #result > 2 then table.remove(result) end
			end
			local before = result[#result] or points[1]
			local detour = Move.CarPathPoints(car, before, points[after])
			detours = detours + 1
			if detour and #detour >= 2 then
				appendPoints(result, detour, true)
			else
				for k = i, after do table.insert(result, points[k]) end
			end
			i = after + 1
		else
			table.insert(result, points[i])
			i = i + 1
		end
	end
	return result
end

function Move.Plan(car, goal)
	local position = car:GetPivot().Position
	local start = Move.StartPoint(car, goal)
	local points
	if (flat(goal) - flat(position)).Magnitude > 140 and Roads.Load() then
		local road = Roads.Route(start, goal)
		if road and #road >= 2 then
			points = { position }
			if (flat(road[1]) - flat(start)).Magnitude > 12 then
				appendPoints(points, Move.CarPathPoints(car, start, road[1]) or { start, road[1] }, false)
			else
				appendPoints(points, { start }, false)
			end
			appendPoints(points, road, false)
			if (flat(goal) - flat(road[#road])).Magnitude > 8 then
				appendPoints(points, Move.CarPathPoints(car, road[#road], goal) or { road[#road], goal }, true)
			else
				appendPoints(points, { goal }, false)
			end
		end
	end
	if not points then
		points = { position }
		appendPoints(points, Move.CarPathPoints(car, start, goal) or { start, goal }, false)
	end
	return Move.Densify(Move.ClearBlocked(car, Move.Densify(points, 5)), 5)
end

function Move.Obstacle(car, forward, speed)
	local pivot = car:GetPivot()
	local halfLength, halfWidth = Car.Size(car)
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local reach = math.clamp(speed * 0.45, 5, 26)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { car, LocalPlayer.Character }
	params.RespectCanCollide = true
	local nearest
	for _, side in ipairs({ -0.85, 0, 0.85 }) do
		local origin = pivot.Position + forward * (halfLength - 1) + right * (halfWidth * side) + Vector3.new(0, 1.2, 0)
		local hit = Workspace:Raycast(origin, forward * reach, params)
		if hit and hit.Normal.Y < 0.6 then
			nearest = math.min(nearest or math.huge, hit.Distance)
		end
	end
	return nearest
end

function Move.Track(car, points, options)
	options = options or {}
	local primary = car.PrimaryPart
	local maxSpeed = options.Speed or State.DriveSpeed
	local arrive = options.Arrive or 5
	local offset = options.Offset or 0
	local offsetUntil = options.OffsetUntil or 0
	local goal = points[#points]
	local cumulative = { 0 }
	for i = 2, #points do
		cumulative[i] = cumulative[i - 1] + (flat(points[i]) - flat(points[i - 1])).Magnitude
	end
	local position0 = car:GetPivot().Position
	local index, nearest = 1, math.huge
	for i = 1, #points do
		local gap = (flat(points[i]) - flat(position0)).Magnitude
		if gap < nearest then index, nearest = i, gap end
	end
	local speed = math.max(0, flat(primary.AssemblyLinearVelocity):Dot(Car.Forward(car)))
	local lastProgress, bestGap = os.clock(), math.huge
	local ownerCheck, unownedSince = 0, nil
	local blockedSince = nil
	local finished, result = false, nil
	local connection
	local function finish(value)
		if not finished then
			finished, result = true, value
			connection:Disconnect()
		end
	end
	connection = RunService.Heartbeat:Connect(function(dt)
		if not Hub.Running or Job.Cancel or not car.Parent or not primary.Parent then finish("gone") return end
		local humanoid = getHumanoid()
		if not (humanoid and humanoid.SeatPart and humanoid.SeatPart:IsDescendantOf(car)) then
			finish("unseated")
			return
		end
		if os.clock() - ownerCheck > 0.5 then
			ownerCheck = os.clock()
			if ownsPart(primary) then unownedSince = nil
			else
				unownedSince = unownedSince or os.clock()
				if os.clock() - unownedSince > 1 then finish("unowned") return end
			end
		end
		dt = math.max(dt, 1 / 240)
		local pivot = car:GetPivot()
		local position = pivot.Position
		local closest, closestGap = index, (flat(points[index]) - flat(position)).Magnitude
		for i = index + 1, math.min(#points, index + 20) do
			local gap = (flat(points[i]) - flat(position)).Magnitude
			if gap < closestGap then closest, closestGap = i, gap end
		end
		if closest > index then
			index = closest
			lastProgress = os.clock()
			bestGap = math.huge
		end
		local toGoal = (flat(goal) - flat(position)).Magnitude
		if toGoal <= arrive and index >= #points - 4 then finish("arrived") return end
		local look = math.clamp(speed * 0.35, 6, 18)
		local targetIndex = index
		while targetIndex < #points and cumulative[targetIndex] - cumulative[index] < look do
			targetIndex = targetIndex + 1
		end
		local target = points[targetIndex]
		local forward = Car.Forward(car)
		if offset ~= 0 and cumulative[targetIndex] < offsetUntil then
			local segment = unit(flat(points[math.min(targetIndex + 1, #points)] - points[math.max(targetIndex - 1, 1)]), forward)
			target = target + Vector3.new(-segment.Z, 0, segment.X) * offset
		end
		local desired = unit(flat(target - position), forward)
		local angle = math.atan2(forward:Cross(desired).Y, forward:Dot(desired))
		local sharp = math.abs(angle)
		local scan = cumulative[index] + 12 + speed * 0.8
		local i = index
		while i < #points - 1 and cumulative[i] < scan do
			local direction = flat(points[i + 1] - points[i])
			if direction.Magnitude > 0.1 then
				local turnAhead = math.acos(math.clamp(direction.Unit:Dot(desired), -1, 1))
				if turnAhead > sharp then sharp = turnAhead end
			end
			i = i + 1
		end
		local limit = maxSpeed
		if sharp > math.rad(20) then
			limit = math.min(limit, maxSpeed * math.clamp(1 - (sharp - math.rad(20)) / math.rad(80), 0.2, 1))
		end
		limit = math.min(limit, math.max(7, toGoal * 1.4))
		if math.abs(angle) > math.rad(55) then limit = math.min(limit, 5) end
		local blocked = Move.Obstacle(car, forward, speed)
		if blocked and blocked > toGoal - 1 then blocked = nil end
		if blocked then
			limit = math.min(limit, math.max(0, blocked - 3) * 1.8)
			if blocked < 6 and speed < 2 then
				blockedSince = blockedSince or os.clock()
				if os.clock() - blockedSince > 1 then finish("blocked") return end
			else
				blockedSince = nil
			end
		else
			blockedSince = nil
		end
		if speed < limit then speed = math.min(limit, speed + 40 * dt)
		else speed = math.max(limit, speed - 90 * dt) end
		local maxTurn = math.rad(speed < 12 and 150 or 100) * dt
		local turn = math.clamp(angle, -maxTurn, maxTurn)
		local rotation = CFrame.Angles(0, turn, 0)
		car:PivotTo(CFrame.new(position) * rotation * pivot.Rotation)
		local heading = rotation:VectorToWorldSpace(forward)
		local velocity = primary.AssemblyLinearVelocity
		primary.AssemblyLinearVelocity = Vector3.new(heading.X * speed, math.min(velocity.Y, 4), heading.Z * speed)
		primary.AssemblyAngularVelocity = Vector3.zero
		local nextGap = (flat(points[math.min(index + 1, #points)]) - flat(position)).Magnitude
		if nextGap < bestGap - 0.75 then
			bestGap = nextGap
			lastProgress = os.clock()
		elseif os.clock() - lastProgress > 2.2 then
			finish("stuck")
		end
	end)
	table.insert(Hub.Connections, connection)
	while not finished do task.wait(0.05) end
	return result, index
end

function Move.Detour(car, points, index)
	local cumulative = { [index] = 0 }
	for i = index + 1, #points do
		cumulative[i] = cumulative[i - 1] + (flat(points[i]) - flat(points[i - 1])).Magnitude
	end
	for candidate = index + 1, #points do
		local ahead = cumulative[candidate]
		if ahead > 90 then break end
		if ahead >= 25 and (candidate == #points or ahead % 10 < 5) and not Move.Occupied(points[candidate], car) then
			local from = Move.StartPoint(car, points[candidate])
			local path = Move.CarPathPoints(car, from, points[candidate])
			if path and #path >= 2 then
				local list = { car:GetPivot().Position }
				appendPoints(list, path, false)
				for i = candidate + 1, #points do table.insert(list, points[i]) end
				return Move.Densify(list, 5)
			end
		end
	end
	return nil
end

function Move.Glide(car, goal, finalForward, speed)
	speed = speed or State.GlideSpeed
	local primary = car.PrimaryPart
	if not primary then return false, "no car" end
	if not Move.EnterCar(car) then return false, "unseated" end
	Move.Stream(goal)
	local bounds, size = car:GetBoundingBox()
	local bottomOffset = car:GetPivot().Position.Y - (bounds.Position.Y - size.Y / 2)
	-- FIX: don't use ipairs({a, b}) — collapses when Character is nil
	local saved = {}
	local roots = { car }
	if LocalPlayer.Character then table.insert(roots, LocalPlayer.Character) end
	for _, root in ipairs(roots) do
		if root then
			for _, item in ipairs(root:GetDescendants()) do
				if item:IsA("BasePart") then
					saved[item] = item.CanCollide
					item.CanCollide = false
				end
			end
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { car, LocalPlayer.Character, Workspace:FindFirstChild("Vehicles"), Workspace:FindFirstChild("ExtractedCarParts") }
	params.RespectCanCollide = true
	local finalDirection = finalForward and unit(flat(finalForward)) or nil
	local lastY = car:GetPivot().Position.Y
	local finished, result = false, nil
	local ownerCheck, unownedSince = 0, nil
	local connection
	local function finish(value)
		if not finished then
			finished, result = true, value
			connection:Disconnect()
			primary.AssemblyLinearVelocity = Vector3.zero
			primary.AssemblyAngularVelocity = Vector3.zero
		end
	end
	local function groundAtPoint(point)
		local hit = Workspace:Raycast(Vector3.new(point.X, lastY + 6, point.Z), Vector3.new(0, -24, 0), params)
		if hit then
			local candidate = hit.Position.Y + bottomOffset + 0.3
			if math.abs(candidate - lastY) < 4 then return candidate end
		end
		return lastY
	end
	connection = RunService.Heartbeat:Connect(function(dt)
		if not Hub.Running or Job.Cancel or not car.Parent or not primary.Parent then finish("gone") return end
		local humanoid = getHumanoid()
		if not (humanoid and humanoid.SeatPart and humanoid.SeatPart:IsDescendantOf(car)) then
			finish("unseated")
			return
		end
		if os.clock() - ownerCheck > 0.5 then
			ownerCheck = os.clock()
			if ownsPart(primary) then unownedSince = nil
			else
				unownedSince = unownedSince or os.clock()
				if os.clock() - unownedSince > 1 then finish("unowned") return end
			end
		end
		dt = math.max(dt, 1 / 240)
		local pivot = car:GetPivot()
		local position = pivot.Position
		local delta = flat(goal - position)
		local forward = Car.Forward(car)
		if delta.Magnitude <= speed * dt + 0.5 then
			local y = groundAtPoint(goal)
			local facing = finalDirection or forward
			local angle = math.atan2(forward:Cross(facing).Y, forward:Dot(facing))
			car:PivotTo(CFrame.new(goal.X, y, goal.Z) * CFrame.Angles(0, angle, 0) * pivot.Rotation)
			finish("arrived")
			return
		end
		local direction = delta.Unit
		local nextPosition = position + direction * (speed * dt)
		local y = groundAtPoint(nextPosition)
		lastY = y
		local facing = direction
		if finalDirection and delta.Magnitude < 25 then facing = finalDirection end
		local angle = math.atan2(forward:Cross(facing).Y, forward:Dot(facing))
		local turn = math.clamp(angle, -math.rad(540) * dt, math.rad(540) * dt)
		car:PivotTo(CFrame.new(nextPosition.X, y, nextPosition.Z) * CFrame.Angles(0, turn, 0) * pivot.Rotation)
		primary.AssemblyLinearVelocity = direction * speed
		primary.AssemblyAngularVelocity = Vector3.zero
	end)
	table.insert(Hub.Connections, connection)
	while not finished do task.wait(0.05) end
	task.wait(0.1)
	for item, value in pairs(saved) do
		if item.Parent then item.CanCollide = value end
	end
	primary.AssemblyLinearVelocity = Vector3.zero
	primary.AssemblyAngularVelocity = Vector3.zero
	checkpoint()
	return result == "arrived", result
end

function Move.Drive(car, goal, speed, arrive, finalForward)
	if State.TravelMode == "Teleport" then
		local ok, reason = Move.Glide(car, goal, finalForward)
		if ok or reason == "gone" then return ok, reason end
		local again, why = Move.Glide(car, goal, finalForward)
		return again, why
	end
	speed = speed or State.DriveSpeed
	arrive = arrive or 6
	if not car.PrimaryPart then return false, "no car" end
	Move.Stream(goal)
	local points = Move.Plan(car, goal)
	local stuck = 0
	local offset = 0
	local offsetUntil = 0
	for _ = 1, 12 do
		checkpoint()
		if (flat(car:GetPivot().Position) - flat(goal)).Magnitude <= arrive then
			Move.StopCar(car)
			return true
		end
		local result, index = Move.Track(car, points, { Speed = speed, Arrive = arrive, Offset = offset, OffsetUntil = offsetUntil })
		checkpoint()
		if result == "arrived" then
			Move.StopCar(car)
			return true
		elseif result == "gone" then
			Move.StopCar(car)
			return false, result
		elseif result == "unseated" or result == "unowned" then
			Move.StopCar(car)
			if not Move.EnterCar(car) then return false, result end
		else
			stuck = stuck + 1
			Move.StopCar(car)
			Move.Reverse(car, 0.6)
			local detour = stuck <= 4 and Move.Detour(car, points, index or 1)
			if detour then
				points = detour
				offset = 0
			elseif stuck >= 3 and stuck % 3 == 0 then
				points = Move.Plan(car, goal)
				offset = 0
			else
				offset = stuck % 2 == 1 and 5 or -5
				local cumulative = 0
				for i = 2, math.min(index or 1, #points) do
					cumulative = cumulative + (flat(points[i]) - flat(points[i - 1])).Magnitude
				end
				offsetUntil = cumulative + 35
			end
			if stuck >= 7 then break end
		end
	end
	Move.StopCar(car)
	return false, "stuck"
end

function Move.Park(car, target, forward, speed, tolerance, timeout)
	forward = unit(flat(forward))
	local primary = car.PrimaryPart
	local finished = false
	local started = os.clock()
	local connection
	connection = RunService.Heartbeat:Connect(function(dt)
		if not Hub.Running or Job.Cancel or not car.Parent or not primary.Parent then
			connection:Disconnect()
			finished = true
			return
		end
		local pivot = car:GetPivot()
		local position = pivot.Position
		local delta = flat(target - position)
		local current = Car.Forward(car)
		local angle = math.atan2(current:Cross(forward).Y, current:Dot(forward))
		if (delta.Magnitude < (tolerance or 0.5) and math.abs(angle) < math.rad(tolerance and 6 or 1.5))
			or os.clock() - started > (timeout or 12) then
			Move.StopCar(car)
			connection:Disconnect()
			finished = true
			return
		end
		local maxTurn = math.rad(150) * math.max(dt, 1 / 60)
		local turn = math.clamp(angle, -maxTurn, maxTurn)
		car:PivotTo(CFrame.new(position) * CFrame.Angles(0, turn, 0) * pivot.Rotation)
		local pace = math.abs(angle) > math.rad(10) and 0 or math.min(speed or 12, delta.Magnitude * 3)
		local velocity = delta.Magnitude > 0.05 and delta.Unit * pace or Vector3.zero
		primary.AssemblyLinearVelocity = Vector3.new(velocity.X, math.min(primary.AssemblyLinearVelocity.Y, 3), velocity.Z)
		primary.AssemblyAngularVelocity = Vector3.zero
	end)
	table.insert(Hub.Connections, connection)
	while not finished do task.wait(0.05) end
	checkpoint()
	return (flat(car:GetPivot().Position) - flat(target)).Magnitude
end

function Move.FreeSpot(car, prefer)
	local center = car:GetPivot().Position
	local forward = Car.Forward(car)
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local halfLength, halfWidth = Car.Size(car)
	local options = {}
	if prefer then table.insert(options, unit(flat(prefer)) * (halfLength + 4)) end
	table.insert(options, -forward * (halfLength + 4))
	table.insert(options, forward * (halfLength + 4))
	table.insert(options, right * (halfWidth + 4))
	table.insert(options, -right * (halfWidth + 4))
	local exclude = { car, LocalPlayer.Character }
	local origin = center + Vector3.new(0, 2.5, 0)
	for _, offset in ipairs(options) do
		if not raycast(origin, offset, exclude) then
			local ground = raycast(origin + offset, Vector3.new(0, -14, 0), exclude)
			if ground then return ground.Position end
		end
	end
	return nil
end

function Move.ExitCar(car, prefer)
	local humanoid, root = getHumanoid(), getRoot()
	if not (humanoid and root) then return false end
	if not humanoid.SeatPart then return true end
	for _ = 1, 4 do
		checkpoint()
		humanoid.Sit = false
		waitFor(function() return humanoid.SeatPart == nil end, 1.5)
		local spot = car and car.Parent and Move.FreeSpot(car, prefer)
		if spot then
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = CFrame.new(spot + Vector3.new(0, 3, 0))
		end
		sleep(0.6)
		if humanoid.SeatPart == nil then return true end
	end
	return humanoid.SeatPart == nil
end

function Move.EnterCar(car)
	local humanoid, root = getHumanoid(), getRoot()
	local seat = Car.Seat(car)
	if not (humanoid and root and seat) then return false end
	if humanoid.SeatPart == seat and ownsPart(car.PrimaryPart) then return true end
	for _ = 1, 5 do
		checkpoint()
		if humanoid.SeatPart == seat and not waitFor(function() return ownsPart(car.PrimaryPart) end, 1.5) then
			humanoid.Sit = false
			sleep(0.8)
		elseif humanoid.SeatPart == seat then
			return true
		end
		if humanoid.SeatPart and humanoid.SeatPart ~= seat then
			humanoid.Sit = false
			sleep(0.4)
		end
		if (root.Position - seat.Position).Magnitude > 12 then
			Move.WalkTo(seat.Position, 8, 15)
		end
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = seat.CFrame * CFrame.new(0, 1, 0)
		local seated = waitFor(function() return humanoid.SeatPart == seat end, 1.5)
		if not seated then
			pcall(function() seat:Sit(humanoid) end)
			seated = waitFor(function() return humanoid.SeatPart == seat end, 1)
		end
		if seated and waitFor(function() return ownsPart(car.PrimaryPart) end, 2) then
			return true
		end
	end
	return humanoid.SeatPart == seat and ownsPart(car.PrimaryPart)
end

function Move.QuickTravel(pointId)
	local humanoid = getHumanoid()
	if humanoid and humanoid.SeatPart then return false, "Seated" end
	for _ = 1, 3 do
		checkpoint()
		Travel.Last = nil
		Hub.Fire(Net.RequestTeleport, pointId)
		local result = waitFor(function() return Travel.Last end, 8)
		if result and result.Success then
			sleep(1.5)
			return true
		end
		local reason = result and tostring(result.Reason) or "Timeout"
		if reason ~= "Cooldown" and reason ~= "Busy" then return false, reason end
		sleep(4)
	end
	return false, "Cooldown"
end

-- ===== Farm / Garage / Wheels (reconstructed) ===========================

local Farm = { Current = nil, YardIndex = 0, Done = {}, PaintTries = {}, Hooks = {}, Pick = { Repair = {}, Sell = {} }, Favorites = {} }
local Garage = { Owned = {} }
local Wheels = {
	Slots = type(VehicleModel) == "table" and type(VehicleModel.WheelSlots) == "table" and VehicleModel.WheelSlots or { "FL", "FR", "RL", "RR" },
	MachineTag = type(MachineCatalog.WheelsMachine) == "table" and MachineCatalog.WheelsMachine.Tag or "WHEELS_MACHINE",
	Prices = { Tire = 350, Rim = 300 },
	Fields = { Tire = "Tires", Rim = "Rims" },
	Bought = {}, Attempts = {}, Margin = 150, MaxBuy = 4,
}

function Garage.Mark(id, owned, paid)
	if not id then return end
	if owned then
		Garage.Owned[id] = { Paid = paid or 0, Since = os.clock() }
	else
		Garage.Owned[id] = nil
	end
end

function Garage.Paint(car)
	if not State.Paint then return true end
	local key = car:GetAttribute("VehicleName")
	if not key then return false end
	local tries = Farm.PaintTries[key] or 0
	if tries >= 2 then return false end
	Farm.PaintTries[key] = tries + 1
	local color = State.PaintColor
	if color == "Random" then
		local list = { "Red", "Blue", "Green", "Yellow", "Orange", "Purple", "White", "Black" }
		color = list[math.random(#list)]
	end
	if type(PaintCosts) == "table" and type(PaintCosts.Get) == "function" then
		local ok, cost = pcall(PaintCosts.Get, color)
		if ok and tonumber(cost) and getMoney() < tonumber(cost) then
			return false
		end
	end
	setStatus("Painting", color)
	pcall(function()
		Hub.Fire(Net.PaintRequested, car, color)
	end)
	return waitFor(function()
		local painted = car:GetAttribute("PaintColor")
		return painted ~= nil and tostring(painted) == tostring(color)
	end, 5) ~= nil
end

function Wheels.Carry(part, target, opts)
	opts = opts or {}
	if not part or not part.Parent then return false end
	if Move.Distance(Parts.Position(part) or target) > 14 then
		Move.WalkTo(Parts.Position(part) or target, 6, 20)
	end
	if not Parts.Grab(part) then return false end
	local stand = opts.StandAt
	if not stand then
		local root = getRoot()
		local approach = unit(flat((root and root.Position or target) - target))
		stand = target + approach * 4.5
		if root then stand = Vector3.new(stand.X, root.Position.Y, stand.Z) end
	end
	Move.WalkTo(stand, 2.5, 25)
	Carry.Height = opts.Height or 1.5
	Carry.Goal = target + Vector3.new(0, opts.Above or 0, 0)
	waitFor(function()
		local current = Parts.Position(part)
		return current ~= nil and (current - Carry.Goal).Magnitude < (opts.Tolerance or 1.5)
	end, 3)
	if opts.Action then pcall(opts.Action, part) end
	sleep(0.25)
	Parts.Release()
	return true
end

function Wheels.Buy(car, slot)
	local prices = Wheels.Prices
	local partsFolder = Car.PartsFolder(car)
	if not partsFolder then return false end
	local installed = partsFolder:FindFirstChild(slot)
	if installed then return true end
	setStatus("Buying wheel", slot)
	pcall(function() Hub.Fire(Net.BuyWheelRequested, car, slot) end)
	return waitFor(function()
		local folder = Car.PartsFolder(car)
		return folder and folder:FindFirstChild(slot) ~= nil
	end, 4) ~= nil
end

function Wheels.Unlift(car)
	if not car then return end
	local partsFolder = Car.PartsFolder(car)
	if not partsFolder then return end
	for _, slot in ipairs(Wheels.Slots) do
		local item = partsFolder:FindFirstChild(slot)
		if item and item:GetAttribute("DraggedByUserId") == LocalPlayer.UserId then
			pcall(function() Hub.Fire(Net.WheelUnliftRequested, car, slot) end)
		end
	end
	sleep(0.2)
end

function Wheels.Fix(car)
	if not State.FixWheels then return true end
	local record = Car.Record(car)
	if type(record) ~= "table" then return false end
	local wheels = record[Wheels.Fields.Tire] or record.Wheels
	if type(wheels) ~= "table" then return true end
	local fixed = 0
	for _, slot in ipairs(Wheels.Slots) do
		local info = wheels[slot]
		if type(info) == "table" then
			local wear = tonumber(info.Wear) or 0
			if wear > State.WheelMinWear then
				if Wheels.Buy(car, slot) then
					fixed = fixed + 1
					Stats.Wheels = Stats.Wheels + 1
				end
			end
		end
	end
	return fixed > 0 or true
end

function Farm.RecordSale(earned)
	earned = tonumber(earned) or 0
	Stats.Sold = Stats.Sold + 1
	Stats.Earned = Stats.Earned + earned
	local current = Farm.Current
	if current then
		local profit = earned - (current.Paid or 0)
		Stats.LastCar = current.Display or current.Key
		Stats.LastProfit = profit
		if not Stats.BestProfit or profit > Stats.BestProfit then
			Stats.BestProfit = profit
		end
	end
end

function Farm.Forget(id)
	if Farm.Current and Farm.Current.Id == id then
		Farm.Current = nil
	end
end

function Farm.EnsureGarageSlot()
	local profile = getProfile()
	local garage = profile and profile.Garage
	local vehicles = type(garage) == "table" and garage.Vehicles
	if type(vehicles) ~= "table" then return true end
	local count, capacity = 0, tonumber(garage.Capacity) or 8
	for _ in pairs(vehicles) do count = count + 1 end
	if count >= capacity - 1 then
		setStatus("Garage full", "waiting for slot")
		return false
	end
	return true
end

function Farm.PickSeller(car)
	if State.UseLupin and State.Seller == "Juan" and State.Negotiate then
		return "MrLupin", "TalkToMrLupin", Places.MrLupin
	end
	local sellerId = State.Seller or "Juan"
	local info = Sellers and Sellers[sellerId]
	local tag = type(info) == "table" and info.TalkTag or ("TalkTo" .. tostring(sellerId))
	local fallback = Places[sellerId] or Places.Juan
	return sellerId, tag, fallback
end

function Farm.Sell(car)
	local sellerId, tag, fallback = Farm.PickSeller(car)
	if sellerId == "Rick" then
		local ok, err = Seller.SellRick(car)
		if not ok then return false, err end
		return true
	end
	local ok, err = Seller.SellNpc(car, sellerId, tag, fallback)
	if not ok then return false, err end
	return true
end

function Farm.Cycle()
	Farm.EnsureGarageSlot()
	if State.AutoBuy then
		local list = Shop.Candidates()
		if #list == 0 then
			setStatus("No candidates", "waiting for stock")
			sleep(4)
			return
		end
		local target = list[1]
		setStatus("Buying", target.Display .. " " .. formatMoney(target.Price))
		local ok, reason = Shop.Buy(target)
		if not ok then
			setStatus("Buy failed", tostring(reason))
			sleep(2)
			return
		end
	else
		local existing = Car.Get()
		if not existing then
			setStatus("No car owned", "waiting")
			sleep(3)
			return
		end
	end
	local car = Car.Get()
	if not car then
		setStatus("No car", "waiting")
		return
	end
	local name = Car.Name(car)
	Stats.LastCar = name
	if State.AutoRepair then
		local ok, err = pcall(Repair.Run, car)
		if not ok then
			Stats.Errors = Stats.Errors + 1
			setStatus("Repair error", tostring(err))
		end
	end
	if State.FixWheels then
		local ok, err = pcall(Wheels.Fix, car)
		if not ok then Stats.Errors = Stats.Errors + 1 end
	end
	if State.Paint then
		local ok, err = pcall(Garage.Paint, car)
		if not ok then Stats.Errors = Stats.Errors + 1 end
	end
	if State.AutoSell then
		local ok, err = Farm.Sell(car)
		if not ok then
			setStatus("Sell failed", tostring(err))
			sleep(2)
		end
	end
	Stats.Cycles = Stats.Cycles + 1
end

function Farm.Run()
	if Job.Running then return end
	Job.Running = true
	Job.Cancel = false
	Job.Name = "farm"
	task.spawn(function()
		while Hub.Running and State.Farm do
			local ok, err = pcall(Farm.Cycle)
			if not ok then
				if tostring(err):find("JobCancelled") then break end
				Stats.Errors = Stats.Errors + 1
				setStatus("Error", tostring(err))
				sleep(3)
			end
			if not State.Farm then break end
			sleep(1)
		end
		Job.Running = false
		setStatus("Idle")
	end)
end

function Farm.Stop()
	Job.Cancel = true
	State.Farm = false
end

-- ===== Minigame =========================================================

local Minigame = {
	Engine = setmetatable({}, { __mode = "k" }),
	WashToken = nil,
	SellConfirm = nil,
}

local UIController = loadModule(ClientFolder, { "Controllers", "Gameplay", "UIController" })

function Minigame.FrameOpen(name)
	local gui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local frames = gui and gui:FindFirstChild("Frames")
	local frame = frames and frames:FindFirstChild(name)
	return frame ~= nil and frame:IsA("GuiObject") and frame.Visible, frame
end

function Minigame.RestoreCamera()
	local camera = Workspace.CurrentCamera
	if not camera or camera.CameraType ~= Enum.CameraType.Scriptable then return end
	if Minigame.FrameOpen("Cleaning") or Minigame.FrameOpen("BatteryMiniGame") then return end
	camera.CameraType = Enum.CameraType.Custom
	local humanoid = getHumanoid()
	if humanoid then camera.CameraSubject = humanoid end
end

function Minigame.CloseFrame(name, buttonPath)
	local gui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local frames = gui and gui:FindFirstChild("Frames")
	local frame = frames and frames:FindFirstChild(name)
	if not frame then return end
	local button = frame
	for _, part in ipairs(buttonPath or {}) do
		button = button and button:FindFirstChild(part)
	end
	local pressed = false
	if button and button:IsA("GuiButton") then
		if type(getconnections) == "function" then
			local ok, list = pcall(getconnections, button.Activated)
			if ok and type(list) == "table" and #list > 0 then
				for _, connection in ipairs(list) do
					pcall(function() connection:Fire() end)
				end
				pressed = true
			end
		end
		if not pressed and type(firesignal) == "function" then
			pressed = pcall(firesignal, button.Activated)
		end
	end
	task.wait(0.4)
	if frame:IsA("GuiObject") and frame.Visible and type(UIController) == "table" and type(UIController.Close) == "function" then
		pcall(function() UIController:Close(name) end)
		task.wait(0.3)
	end
	Minigame.RestoreCamera()
end

function Minigame.Blocking()
	local camera = Workspace.CurrentCamera
	return Minigame.FrameOpen("Cleaning") or Minigame.FrameOpen("BatteryMiniGame")
		or (camera ~= nil and camera.CameraType == Enum.CameraType.Scriptable)
end

local function minigamesActive()
	return Hub.Running and (State.AutoMinigames or Job.Running)
end

Hub.On(Net.BatteryChargePrompted, function(machine, battery, opened, blue, red)
	if not minigamesActive() or opened ~= true or typeof(machine) ~= "Instance" then return end
	task.spawn(function()
		task.wait(0.35 + math.random() * 0.3)
		if not Hub.Running then return end
		if not blue then
			Hub.Fire(Net.BatteryClampRequested, machine, 1)
		elseif not red then
			Hub.Fire(Net.BatteryClampRequested, machine, 2)
		end
	end)
end)

Hub.On(Net.WashPrompted, function(part, opened)
	if not minigamesActive() then return end
	if opened then
		local token = {}
		Minigame.WashToken = token
		task.delay(State.WashDelay, function()
			if Minigame.WashToken == token and Hub.Running then
				Minigame.WashToken = nil
				Hub.Fire(Net.WashFinishRequested, true)
				local deadline = os.clock() + 14
				while os.clock() < deadline and Hub.Running do
					if typeof(part) ~= "Instance" or not part.Parent or part:GetAttribute("InMachine") ~= true then break end
					task.wait(0.25)
				end
				task.wait(0.5)
				Minigame.CloseFrame("Cleaning", { "Buttons", "Cancel" })
			end
		end)
	else
		Minigame.WashToken = nil
	end
end)

Hub.On(Net.EngineRepairPrompted, function(machine, engine, state)
	if not minigamesActive() or typeof(machine) ~= "Instance" then return end
	if type(HoistStates) == "table" and HoistStates.Active ~= nil and state ~= HoistStates.Active then return end
	local pending = Minigame.Engine[machine]
	if pending and pending.Engine == engine and not pending.Fired then return end
	local token = { Engine = engine, Fired = false }
	Minigame.Engine[machine] = token
	task.delay(State.WeldDelay, function()
		if Hub.Running and Minigame.Engine[machine] == token then
			token.Fired = true
			Hub.Fire(Net.EngineWeldRequested, machine, HoistActions.Complete, Vector3.zero)
		end
	end)
end)

Hub.On(Net.SellCarConfirmationRequested, function(name, amount)
	Minigame.SellConfirm = { Name = name, Amount = tonumber(amount) or 0, Time = os.clock() }
end)

Hub.On(Net.TeleportCompleted, function(success, reason)
	Travel.Last = { Success = success == true, Reason = reason, Time = os.clock() }
end)

Hub.On(Net.NotificationPushed, function(kind, text, category, key)
	Status.Message = tostring(text or key or "-")
end)

Hub.On(Net.NpcDialogueReplied, function(...)
	local parts = {}
	for _, value in ipairs({ ... }) do
		if type(value) == "string" or type(value) == "number" then
			table.insert(parts, tostring(value))
		end
	end
	if #parts > 0 then Status.Npc = table.concat(parts, " ") end
end)

-- ===== Shop =============================================================

local Shop = { Blacklist = setmetatable({}, { __mode = "k" }) }

local Sorters = {
	["Best Profit"] = function(a, b) return a.Profit > b.Profit end,
	["Best Margin"] = function(a, b) return a.Margin > b.Margin end,
	["Cheapest"]    = function(a, b) return a.Price < b.Price end,
	["Closest"]     = function(a, b) return a.Distance < b.Distance end,
}

function Shop.Passes(entry, money)
	if next(Filter.Tiers) and not Filter.Tiers[entry.Tier] then return false end
	if next(Filter.Cars) and not Filter.Cars[entry.Key] then return false end
	if next(Filter.Junkyards) and not (entry.Grade and Filter.Junkyards[entry.Grade]) then return false end
	if entry.Grade and not junkyardUnlocked(entry.Grade) then return false end
	if Filter.MinPrice > 0 and entry.Price < Filter.MinPrice then return false end
	if Filter.MaxPrice > 0 and entry.Price > Filter.MaxPrice then return false end
	if Filter.MinProfit > 0 and entry.Profit < Filter.MinProfit then return false end
	if Filter.MinMargin > 0 and entry.Margin * 100 < Filter.MinMargin then return false end
	if money ~= nil and entry.Price > money - Filter.Reserve then return false end
	return true
end

function Shop.Candidates(ignoreMoney)
	local list = {}
	local money = nil
	if not ignoreMoney then money = getMoney() end
	local root = getRoot()
	local now = os.clock()
	local tag = JunkConstants.JunkVehicleTag or "JunkVehicle"
	for _, model in ipairs(CollectionService:GetTagged(tag)) do
		if model:IsA("Model") and model:IsDescendantOf(Workspace)
			and model:GetAttribute("VehicleSpawnLocked") ~= true
			and (Shop.Blacklist[model] or 0) < now then
			local key = model:GetAttribute(JunkConstants.VehicleNameAttribute or "VehicleName")
			local price = tonumber(model:GetAttribute(JunkConstants.PriceAttribute or "JunkPrice"))
			local info = key and VehicleData[key]
			if type(info) == "table" and price and price > 0 then
				local position = model:GetPivot().Position
				local sell = Car.FullValue(key)
				local entry = {
					Model = model,
					Key = key,
					Display = tostring(info.DisplayName or key),
					Price = price,
					Tier = tonumber(model:GetAttribute(JunkConstants.TierAttribute or "JunkTier")) or tonumber(info.Tier) or 0,
					Sell = sell,
					Profit = sell - price,
					Margin = (sell - price) / price,
					Grade = nearestJunkyard(position),
					Distance = root and (position - root.Position).Magnitude or 0,
				}
				if Shop.Passes(entry, money) then table.insert(list, entry) end
			end
		end
	end
	table.sort(list, Sorters[Filter.Sort] or Sorters["Best Profit"])
	return list
end

function Shop.Approach(model, reach)
	for attempt = 1, 4 do
		checkpoint()
		if not model.Parent then return false end
		local root = getRoot()
		if not root then
			sleep(0.5)
		else
			local pivot = model:GetPivot()
			local position = pivot.Position
			if (root.Position - position).Magnitude <= reach then return true end
			local _, size = model:GetBoundingBox()
			local halfLength, halfWidth = math.max(size.X, size.Z) / 2, math.min(size.X, size.Z) / 2
			local length = unit(flat(pivot.LookVector))
			local lateral = Vector3.new(-length.Z, 0, length.X)
			local first = flat(root.Position - position):Dot(lateral) >= 0 and lateral or -lateral
			local sides = {
				{ Dir = first, Extent = halfWidth },
				{ Dir = -first, Extent = halfWidth },
				{ Dir = length, Extent = halfLength },
				{ Dir = -length, Extent = halfLength },
			}
			local side = sides[attempt]
			local goal = position + side.Dir * math.min(side.Extent + 2.5, reach - 1)
			Move.WalkTo(Vector3.new(goal.X, root.Position.Y, goal.Z), 2.5, 30)
			local current = getRoot()
			if current and (current.Position - position).Magnitude <= reach then return true end
		end
	end
	local root = getRoot()
	if root and model.Parent then
		local position = model:GetPivot().Position
		local distance = (root.Position - position).Magnitude
		if distance <= reach then return true end
		if distance <= reach + 12 then
			local goal = position + unit(flat(root.Position - position)) * (reach - 3)
			Move.Hop(Vector3.new(goal.X, root.Position.Y + 0.5, goal.Z))
			sleep(0.5)
			local again = getRoot()
			return again ~= nil and (again.Position - position).Magnitude <= reach
		end
	end
	return false
end

function Shop.Buy(entry)
	local model = entry.Model
	if not model.Parent then return false, "Car is gone" end
	Move.Unseat()
	setStatus("Walking to car", entry.Display .. " " .. formatMoney(entry.Price))
	local reach = (tonumber(JunkConstants.MaxActivationDistanceStuds) or 12) - 2.5
	if not Shop.Approach(model, reach) then
		Shop.Blacklist[model] = os.clock() + 90
		return false, "Could not reach the car"
	end
	if getMoney() < entry.Price then return false, "Not enough money" end
	setStatus("Buying", entry.Display .. " " .. formatMoney(entry.Price))
	local previous = Car.Get()
	local previousId = previous and previous:GetAttribute("GarageVehicleId")
	local car
	for attempt = 1, 3 do
		Status.Message = "-"
		Hub.Fire(Net.JunkBuyRequested, model)
		car = waitFor(function()
			local current = Car.Get()
			if current and current:GetAttribute("GarageVehicleId") ~= previousId then return current end
			local message = string.lower(Status.Message)
			return string.find(message, "closer", 1, true) ~= nil or string.find(message, "garages are full", 1, true) ~= nil
		end, 6)
		if car ~= true then break end
		car = nil
		if string.find(string.lower(Status.Message), "garages are full", 1, true) then
			return false, "GarageFull"
		end
		if not model.Parent then break end
		Shop.Approach(model, (tonumber(JunkConstants.MaxActivationDistanceStuds) or 12) - 4)
		sleep(0.6)
	end
	if not car then
		Shop.Blacklist[model] = os.clock() + 60
		return false, Status.Message
	end
	Stats.Bought = Stats.Bought + 1
	Stats.Spent = Stats.Spent + entry.Price
	Garage.Mark(car:GetAttribute("GarageVehicleId"), true, entry.Price)
	Farm.Current = {
		Id = car:GetAttribute("GarageVehicleId"),
		Key = entry.Key,
		Display = entry.Display,
		Paid = entry.Price,
		Tier = entry.Tier,
		Started = os.clock(),
	}
	if Farm.Hooks.Bought then pcall(Farm.Hooks.Bought, entry) end
	return true
end

-- ===== Repair ===========================================================

local Repair = {
	Hood = setmetatable({}, { __mode = "k" }),
	Attempts = {},
	Entrance = nil,
}

function Repair.ToggleHood(car, open)
	local actual = Car.HoodOpen(car)
	if actual ~= nil then Repair.Hood[car] = actual end
	if (Repair.Hood[car] == true) == (open == true) then return end
	local hood = Car.Hood(car)
	local root = getRoot()
	if hood and root and (root.Position - hood.Position).Magnitude > 12 then
		Move.WalkTo(Car.StandPoint(car, hood.Position), 3, 15)
	end
	Hub.Fire(Net.VehicleHingeToggleRequested, "Hood")
	Repair.Hood[car] = open == true
	sleep(0.7)
end

function Repair.EquipWrench()
	local character = LocalPlayer.Character
	local humanoid = getHumanoid()
	if not (character and humanoid) or character:FindFirstChild("Wrench") then return end
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local wrench = backpack and backpack:FindFirstChild("Wrench")
	if wrench then
		pcall(function() humanoid:EquipTool(wrench) end)
		sleep(0.3)
	end
end

function Repair.Unequip()
	local humanoid = getHumanoid()
	if humanoid then pcall(function() humanoid:UnequipTools() end) end
end

function Repair.NearLift(car)
	local position = car:GetPivot().Position
	for _, lift in ipairs(CollectionService:GetTagged(LiftTag)) do
		if lift:IsA("Model") and lift:IsDescendantOf(Workspace)
			and (flat(lift:GetPivot().Position) - flat(position)).Magnitude < 4 then
			local _, entrance = Machines.LiftLayout(lift)
			return lift, entrance
		end
	end
	return nil
end

function Repair.Prepare(car)
	Wheels.Unlift(car)
	local humanoid = getHumanoid()
	if not (humanoid and humanoid.SeatPart and humanoid.SeatPart:IsDescendantOf(car)) then
		setStatus("Getting in the car")
		if not Move.EnterCar(car) then error("Could not get into the car", 0) end
	end
	local lift
	local started = os.clock()
	repeat
		lift = Machines.FindLift(car:GetPivot().Position, car)
		if not lift then
			setStatus("Waiting for a free lift")
			sleep(3)
		end
	until lift or os.clock() - started > 60
	if not lift then error("No free lift in the workshop", 0) end
	local center, entrance = Machines.LiftLayout(lift)
	setStatus("Teleporting to workshop", (Car.Name(car)))
	if State.TravelMode == "Teleport" then
		local ok, reason = Move.Drive(car, center, nil, nil, -entrance)
		if not ok then error("Teleport to workshop failed: " .. tostring(reason), 0) end
	else
		local approach = center + entrance * 16
		local ok, reason = Move.Drive(car, approach, State.DriveSpeed, 7)
		if not ok and (flat(car:GetPivot().Position) - flat(approach)).Magnitude > 18 then
			error("Drive to workshop failed: " .. tostring(reason), 0)
		end
		setStatus("Parking on lift")
		if (flat(car:GetPivot().Position) - flat(approach)).Magnitude > 3 then
			Move.Park(car, approach, -entrance, 10, 1.5, 8)
		end
		Move.Park(car, center, -entrance, 10)
	end
	sleep(0.6)
	Repair.Entrance = entrance
	setStatus("Leaving the car")
	if not Move.ExitCar(car, entrance) then
		error("Could not leave the car", 0)
	end
end

function Repair.Extract(car, slot)
	local key = car:GetAttribute("VehicleName")
	local existing = Parts.FindExtracted(slot, key)
	if existing then return existing end
	local installed = Car.Installed(car, slot)
	if not installed then return nil end
	local position = Parts.Position(installed) or car:GetPivot().Position
	if Move.Distance(position) > 9 then
		Move.WalkTo(Car.StandPoint(car, position), 2.5, 20)
	end
	Repair.EquipWrench()
	setStatus("Extracting", slot)
	for _ = 1, 2 do
		checkpoint()
		Hub.Fire(Net.WrenchExtractRequested, car, slot)
		local part = waitFor(function() return Parts.FindExtracted(slot, key) end, 2.5)
		if part then return part end
	end
	return nil
end

function Repair.Place(car, item, machine)
	Move.Unseat()
	local zone = Machines.Zone(machine, item.Kind)
	for _ = 1, 2 do
		checkpoint()
		local part = item.Part
		if not part.Parent then return false end
		local position = Parts.Position(part)
		if position and Move.Distance(position) > 14 then
			Move.WalkTo(position, 6, 20)
		end
		if Parts.Grab(part) then
			local root = getRoot()
			local from = car:GetPivot().Position
			local approach = unit(flat(from - zone), unit(flat((root and root.Position or from) - zone)))
			local stand = zone + approach * 4.5
			-- FIX: re-fetch after possible yield; ground-snap Y so we don't walk to air
			root = getRoot()
			local standY = groundAt(Vector3.new(stand.X, root and root.Position.Y or stand.Y, stand.Z)).Y
			Move.WalkTo(Vector3.new(stand.X, standY, stand.Z), 2.5, 25)
			Carry.Goal = zone
			waitFor(function()
				local current = Parts.Position(part)
				return current ~= nil and (current - zone).Magnitude < 1.3
			end, 2.5)
			sleep(0.25)
			Parts.Release()
			if waitFor(function() return part:GetAttribute("InMachine") == true end, 5) then
				sleep(0.4)
				return true
			end
		else
			sleep(0.5)
		end
	end
	return false
end

function Repair.Install(car, part, careful)
	local drop = Car.Drop(car)
	if not drop or not part.Parent then return false end
	if careful then
		Wheels.Carry(part, drop.Position, { Height = 7, Above = 4, Tolerance = 1.5, StandAt = Car.StandPoint(car, drop.Position), Action = function(target)
			Hub.Fire(Net.DropCarPartRequested, target)
		end })
		return waitFor(function() return part:IsDescendantOf(car) end, 3) ~= nil
	end
	local position = Parts.Position(part)
	if position and Move.Distance(position) > 14 then
		Move.WalkTo(position, 6, 20)
	end
	if not Parts.Grab(part) then return false end
	Move.WalkTo(Car.StandPoint(car, drop.Position), 2.5, 25)
	Carry.Goal = drop.Position
	waitFor(function()
		local current = Parts.Position(part)
		return current ~= nil and (current - drop.Position).Magnitude < 1.5
	end, 2.5)
	Hub.Fire(Net.DropCarPartRequested, part)
	Parts.Release()
	return waitFor(function() return part:IsDescendantOf(car) end, 3) ~= nil
end

function Repair.Cancel(item)
	local machine = item.Machine
	if not machine then return end
	if item.Kind == "Battery" then
		Hub.Fire(Net.BatteryClampRequested, machine, 0)
	elseif item.Kind == "Washable" then
		Hub.Fire(Net.WashFinishRequested, false)
	elseif item.Kind == "Engine" then
		Hub.Fire(Net.EngineWeldRequested, machine, HoistActions.Cancel, Vector3.zero)
	end
	sleep(1)
end

function Repair.Process(car, tasks)
	local reserved = {}
	local deadline = os.clock() + 300
	while os.clock() < deadline do
		checkpoint()
		local now = os.clock()
		for _, item in ipairs(tasks) do
			if item.State == "Placed" then
				local part = item.Part
				if not part.Parent then
					item.State = "Lost"
					if item.Machine then reserved[item.Machine] = nil end
				elseif part:GetAttribute("InMachine") ~= true and now - item.PlacedAt > 1.5 then
					if item.Machine then reserved[item.Machine] = nil end
					local wear = Parts.Wear(part)
					if wear <= math.max(State.MinWear, 0.05) then
						item.State = "Repaired"
						Stats.Repaired = Stats.Repaired + 1
					else
						item.Fails = (item.Fails or 0) + 1
						item.Wear = wear
						item.State = item.Fails < 2 and "Extracted" or "Failed"
					end
				elseif item.Machine and not item.Nudged
					and (item.Kind == "Engine" or item.Kind == "Washable")
					and now - item.PlacedAt > (item.Kind == "Engine" and State.WeldDelay or State.WashDelay) + 10 then
					item.Nudged = true
					if item.Kind == "Engine" then
						Hub.Fire(Net.EngineWeldRequested, item.Machine, HoistActions.Complete, Vector3.zero)
					else
						Hub.Fire(Net.WashFinishRequested, true)
						task.delay(2, function()
							if Hub.Running and Minigame.FrameOpen("Cleaning") then
								Minigame.CloseFrame("Cleaning", { "Buttons", "Cancel" })
							end
						end)
					end
				elseif now - item.PlacedAt > (MachineTimeouts[item.Kind] or 45) then
					Repair.Cancel(item)
					if item.Machine then reserved[item.Machine] = nil end
					item.Fails = (item.Fails or 0) + 1
					item.State = item.Fails < 2 and "Extracted" or "Failed"
				end
			end
		end
		for _, item in ipairs(tasks) do
			if item.State == "Extracted" and item.Part.Parent and Parts.Wear(item.Part) <= math.max(State.MinWear, 0.001) then
				item.State = "Repaired"
			end
		end
		for _, item in ipairs(tasks) do
			if item.State == "Extracted" and not item.Machine and item.Part.Parent and item.Part:GetAttribute("InMachine") == true then
				item.State = "Placed"
				item.PlacedAt = os.clock()
			end
		end
		for _, item in ipairs(tasks) do
			if item.State == "Extracted" then
				local machine = Machines.Find(item.Kind, car:GetPivot().Position, reserved)
				if machine then
					reserved[machine] = true
					setStatus("Repairing", item.Slot)
					if Repair.Place(car, item, machine) then
						item.State = "Placed"
						item.Machine = machine
						item.PlacedAt = os.clock()
					else
						reserved[machine] = nil
						if Minigame.Blocking() then
							Minigame.CloseFrame("Cleaning", { "Buttons", "Cancel" })
							sleep(1)
						else
							item.Places = (item.Places or 0) + 1
							if item.Places >= 3 then item.State = "Unplaced" end
						end
					end
				end
			end
		end
		local working, queued = 0, 0
		for _, item in ipairs(tasks) do
			if item.State == "Placed" then working = working + 1
			elseif item.State == "Extracted" then queued = queued + 1 end
		end
		if working == 0 and queued == 0 then return true end
		setStatus("Waiting for machines", tostring(working) .. " in work, " .. tostring(queued) .. " queued")
		sleep(0.5)
	end
	return false
end

function Repair.Run(car)
	local key = car:GetAttribute("VehicleName")
	local id = car:GetAttribute("GarageVehicleId") or key or "car"
	for _, slot in ipairs(Car.MissingSlots(car)) do
		if not Parts.FindExtracted(slot, nil) then
			local itemId = Repair.InventoryFor(slot)
			if itemId then
				setStatus("Taking part from inventory", slot)
				Hub.Fire(Net.SpawnCarPartFromInventoryRequested, itemId)
				waitFor(function() return Parts.FindExtracted(slot, nil) end, 4)
			end
		end
	end
	local worn = Parts.Worn(car)
	local leftovers = Parts.Extracted(key)
	if #worn == 0 and #leftovers == 0 then return true end
	local lift, entrance = Repair.NearLift(car)
	if lift and (flat(lift:GetPivot().Position) - flat(Places.Workshop)).Magnitude > 150 then lift = nil end
	if lift then
		Repair.Entrance = entrance
		local humanoid = getHumanoid()
		if humanoid and humanoid.SeatPart then Move.ExitCar(car, entrance) end
	else
		Repair.Prepare(car)
	end
	Repair.Attempts[id] = (Repair.Attempts[id] or 0) + 1
	local tasks = {}
	local known = {}
	for _, part in ipairs(leftovers) do
		local slot = Parts.Slot(part)
		local kind = Parts.Kind(slot)
		local wear = Parts.Wear(part)
		known[slot] = true
		table.insert(tasks, {
			Slot = slot, Kind = kind, Part = part, Wear = wear,
			State = (kind and Parts.Enabled(kind) and wear > State.MinWear) and "Extracted" or "Unplaced",
		})
	end
	Repair.ToggleHood(car, true)
	local first = true
	for _, info in ipairs(worn) do
		if not known[info.Slot] then
			local part = Repair.Extract(car, info.Slot)
			if not part and first then
				Repair.Hood[car] = not Repair.Hood[car]
				Hub.Fire(Net.VehicleHingeToggleRequested, "Hood")
				sleep(0.8)
				part = Repair.Extract(car, info.Slot)
				if not part then
					Repair.Hood[car] = not Repair.Hood[car]
					Hub.Fire(Net.VehicleHingeToggleRequested, "Hood")
					sleep(0.8)
				end
			end
			first = false
			if part then
				known[info.Slot] = true
				local wear = Parts.Wear(part)
				table.insert(tasks, { Slot = info.Slot, Kind = info.Kind, Part = part, Wear = wear,
					State = wear > State.MinWear and "Extracted" or "Repaired" })
			end
		end
	end
	Repair.Unequip()
	Repair.Process(car, tasks)
	Repair.Recover(car)
	Repair.ToggleHood(car, false)
	Repair.Unequip()
	return true
end

local function dialogTitle()
	local gui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local frames = gui and gui:FindFirstChild("Frames")
	local notification = frames and frames:FindFirstChild("Notification")
	local contents = notification and notification:FindFirstChild("Contents")
	local topBar = contents and contents:FindFirstChild("TopBar")
	local header = topBar and topBar:FindFirstChild("Header")
	local title = header and header:FindFirstChild("Title")
	if notification and notification:IsA("GuiObject") and notification.Visible and title and title:IsA("TextLabel") then
		return title.Text
	end
	return nil
end

local function dismissDialog(expectedTitle)
	if dialogTitle() ~= expectedTitle then return end
	if type(ConfirmationService) == "table" and type(ConfirmationService.Dismiss) == "function" then
		pcall(function() ConfirmationService:Dismiss() end)
	end
end

Hub.On(Net.MissingPartResolutionPrompted, function(id, text)
	if not (Hub.Running and State.AutoMissingParts) then return end
	task.spawn(function()
		task.wait(0.4)
		if not Hub.Running then return end
		Hub.Fire(Net.MissingPartResolutionResolved, id, true)
		Status.Message = "Install from inventory: " .. string.gsub(tostring(text or ""), "<[^>]+>", "")
		task.wait(0.2)
		dismissDialog("Missing Part")
	end)
end)

local function slotDepth(slot)
	local depth = 0
	local need = SlotNeeds[slot]
	while need and depth < 5 do
		depth = depth + 1
		need = SlotNeeds[need]
	end
	return depth
end

local function slotOfPartName(partName)
	if type(CarPartsData) == "table" and type(CarPartsData.GetVariant) == "function" then
		local ok, variant = pcall(CarPartsData.GetVariant, partName)
		if ok and type(variant) == "table" and type(variant.Group) == "string" then
			return variant.Group
		end
	end
	return (string.match(tostring(partName), "^([^:]+)"))
end

function Repair.InventoryFor(slot)
	local profile = getProfile()
	local inventory = profile and profile.Inventory
	local items = type(inventory) == "table" and inventory.CarParts
	if type(items) ~= "table" then return nil end
	for id, item in pairs(items) do
		if type(item) == "table" and slotOfPartName(item.PartName) == slot then return id, item end
	end
	return nil
end

function Repair.RecoverByDialog(car)
	local missing = Car.MissingSlots(car)
	local owned = false
	for _, slot in ipairs(missing) do
		if Repair.InventoryFor(slot) or Parts.FindExtracted(slot, nil) then owned = true end
	end
	if not owned or not State.AutoMissingParts then return #missing == 0 end
	local before = #missing
	setStatus("Installing missing parts", table.concat(missing, ", "))
	for _ = 1, 3 do
		checkpoint()
		local humanoid = getHumanoid()
		if humanoid and humanoid.SeatPart then
			humanoid.Sit = false
			sleep(1)
		end
		Move.EnterCar(car)
		waitFor(function() return #Car.MissingSlots(car) == 0 end, 6 + 7 * before)
		local left = #Car.MissingSlots(car)
		if left == 0 or left >= before then break end
		before = left
	end
	return #Car.MissingSlots(car) == 0
end

function Repair.Recover(car)
	local missing = Car.MissingSlots(car)
	if #missing == 0 then return true end
	table.sort(missing, function(a, b) return slotDepth(a) < slotDepth(b) end)
	local key = car:GetAttribute("VehicleName")
	local opened = false
	for _, slot in ipairs(missing) do
		checkpoint()
		if not Car.SlotFilled(car, slot) then
			local part = Parts.FindExtracted(slot, key) or Parts.FindExtracted(slot, nil)
			if not part then
				local itemId = Repair.InventoryFor(slot)
				if itemId then
					setStatus("Taking part from inventory", slot)
					Hub.Fire(Net.SpawnCarPartFromInventoryRequested, itemId)
					part = waitFor(function()
						return Parts.FindExtracted(slot, nil) or (Car.SlotFilled(car, slot) and true)
					end, 5)
				end
			end
			if part and part ~= true and not Car.SlotFilled(car, slot) then
				local humanoid = getHumanoid()
				if humanoid and humanoid.SeatPart then Move.ExitCar(car, Repair.Entrance) end
				if not opened then
					Repair.ToggleHood(car, true)
					opened = true
				end
				setStatus("Installing", slot)
				for attempt = 1, 3 do
					if Repair.Install(car, part, attempt > 1) or Car.SlotFilled(car, slot) then break end
					sleep(1)
				end
			end
		end
	end
	if opened then Repair.ToggleHood(car, false) end
	if #Car.MissingSlots(car) > 0 then Repair.RecoverByDialog(car) end
	return #Car.MissingSlots(car) == 0
end

-- ===== Seller ===========================================================

local Seller = { Replica = nil, LastScan = 0 }

if type(ReplicaClient) == "table" and type(ReplicaClient.OnNew) == "function" then
	pcall(function()
		local connection = ReplicaClient.OnNew(SellConstants.ReplicaToken or "SellOffer", function(replica)
			local tags = type(replica) == "table" and replica.Tags
			if type(tags) ~= "table" or tags.PlayerUserId == nil or tags.PlayerUserId == LocalPlayer.UserId then
				Seller.Replica = replica
			end
		end)
		if connection ~= nil then table.insert(Hub.Cleanups, connection) end
	end)
end

function Seller.FindReplica()
	local replica = Seller.Replica
	if type(replica) == "table" and type(replica.Data) == "table" then return replica end
	if type(ReplicaClient) ~= "table" or type(ReplicaClient.FromId) ~= "function"
		or os.clock() - Seller.LastScan < 5 then
		return nil
	end
	Seller.LastScan = os.clock()
	local token = SellConstants.ReplicaToken or "SellOffer"
	for id = 1, 60000 do
		local ok, item = pcall(ReplicaClient.FromId, id)
		if ok and type(item) == "table" and tostring(item.Token) == token then
			local tags = item.Tags
			if type(tags) ~= "table" or tags.PlayerUserId == nil or tags.PlayerUserId == LocalPlayer.UserId then
				Seller.Replica = item
				return item
			end
		end
	end
	return nil
end

function Seller.Deals()
	local replica = Seller.FindReplica()
	local data = replica and replica.Data
	local deals = type(data) == "table" and data.Deals
	if type(deals) == "table" then return deals end
	return {}
end

function Seller.Zone(sellerId)
	for _, part in ipairs(CollectionService:GetTagged(SellConstants.HitboxTag or "SellHitbox")) do
		if part:IsA("BasePart") and part:IsDescendantOf(Workspace) and part:GetAttribute("SellerId") == sellerId then
			return part
		end
	end
	return nil
end

function Seller.Prompt(tag)
	for _, prompt in ipairs(CollectionService:GetTagged(tag)) do
		if prompt:IsA("ProximityPrompt") and prompt:IsDescendantOf(Workspace) then return prompt end
	end
	return nil
end

function Seller.PromptPosition(prompt)
	local parent = prompt.Parent
	if not parent then return nil end
	if parent:IsA("Attachment") then return parent.WorldPosition end
	if parent:IsA("BasePart") then return parent.Position end
	if parent:IsA("Model") then return parent:GetPivot().Position end
	return nil
end

function Seller.LeaveLift(car)
	if State.TravelMode == "Teleport" then return end
	local lift, entrance = Repair.NearLift(car)
	if not lift then return end
	setStatus("Backing out of the lift")
	local center = Machines.LiftLayout(lift)
	Move.Park(car, center + entrance * 18, Car.Forward(car), 12, 2, 5)
	sleep(0.3)
end

function Seller.Trigger(prompt)
	local ok = pcall(function()
		prompt:InputHoldBegin()
		task.wait((tonumber(prompt.HoldDuration) or 0) + 0.15)
		prompt:InputHoldEnd()
	end)
	if not ok and type(fireproximityprompt) == "function" then
		ok = pcall(fireproximityprompt, prompt)
	end
	return ok
end

function Seller.Gone(car, id)
	local profile = getProfile()
	local garage = profile and profile.Garage
	local vehicles = type(garage) == "table" and garage.Vehicles
	if id and type(vehicles) == "table" then return vehicles[id] == nil end
	return not car.Parent
end

function Seller.Settle(id, earned)
	if Seller.Late and Seller.Late.Id == id then Seller.Late = nil end
	Garage.Mark(id, false)
	Farm.RecordSale(earned)
	Farm.Forget(id)
	Farm.Current = nil
end

function Seller.CheckLate(car)
	local late = Seller.Late
	if not late or (car and late.Car ~= car) or not Seller.Gone(late.Car, late.Id) then return false end
	Seller.Settle(late.Id, (late.Offer and late.Offer > 0) and late.Offer or math.max(0, getMoney() - late.Before))
	return true
end

function Seller.Finish(car, action, offer)
	local before = getMoney()
	local id = car:GetAttribute("GarageVehicleId")
	action()
	local sold = waitFor(function()
		return not car.Parent or Seller.Gone(car, id) or getMoney() > before + math.max(1, (offer or 0) * 0.5)
	end, 30, 0.2)
	if not sold then
		Seller.Late = { Car = car, Id = id, Offer = offer, Before = before }
		return false
	end
	sleep(0.6)
	Seller.Settle(id, (offer and offer > 0) and offer or math.max(0, getMoney() - before))
	return true
end

function Seller.Negotiate(dealKey)
	for _ = 1, 6 do
		checkpoint()
		local deal = Seller.Deals()[dealKey]
		if type(deal) ~= "table" or deal.Rejected == true then return end
		local risk = tonumber(deal.RiskPct) or 100
		if risk > State.MaxRisk then return end
		local offer = tonumber(deal.OfferAmount) or 0
		setStatus("Negotiating", formatMoney(offer) .. " | risk " .. tostring(math.floor(risk)) .. "%")
		Hub.Fire(Net.RequestSellDecision, dealKey, SellActions.Negotiate)
		local changed = waitFor(function()
			local current = Seller.Deals()[dealKey]
			return type(current) ~= "table" or current.Rejected == true
				or (tonumber(current.OfferAmount) or 0) ~= offer
		end, 5)
		if not changed then return end
		sleep(0.5)
	end
end

function Seller.SellNpc(car, sellerId, talkTag, fallback)
	if not Move.EnterCar(car) then error("Could not get into the car", 0) end
	Seller.LeaveLift(car)
	local zone = Seller.Zone(sellerId)
	if not zone then
		Move.Stream(fallback)
		zone = Seller.Zone(sellerId)
	end
	if not zone then
		setStatus("Teleporting to " .. sellerId)
		Move.Drive(car, groundAt(fallback), State.DriveSpeed, 45)
		zone = waitFor(function() return Seller.Zone(sellerId) end, 6)
	end
	if not zone then error("Seller zone not found", 0) end
	local axis = zone.Size.Z >= zone.Size.X and zone.CFrame.LookVector or zone.CFrame.RightVector
	axis = unit(flat(axis))
	if axis:Dot(Car.Forward(car)) < 0 then axis = -axis end
	local prompt
	local function present()
		if not Move.EnterCar(car) then error("Could not get into the car", 0) end
		setStatus("Teleporting to " .. sellerId)
		local ok, reason = Move.Drive(car, groundAt(zone.Position), State.DriveSpeed, 6, axis)
		if not ok and (flat(car:GetPivot().Position) - flat(zone.Position)).Magnitude > 18 then
			error("Drive to seller failed: " .. tostring(reason), 0)
		end
		if State.TravelMode ~= "Teleport" then
			setStatus("Parking", sellerId)
			Move.Park(car, zone.Position, axis, 8)
		end
		sleep(1)
		setStatus("Leaving the car")
		Move.ExitCar(car)
		prompt = Seller.Prompt(talkTag)
		if not prompt then error("Seller not found", 0) end
		local promptPosition = Seller.PromptPosition(prompt)
		local reach = math.max(4, (prompt.MaxActivationDistance or 10) - 4)
		if promptPosition and Move.Distance(promptPosition) > reach then
			setStatus("Walking to " .. sellerId)
			Move.WalkTo(promptPosition, reach, 20)
		end
	end
	present()
	local known = {}
	for dealKey, deal in pairs(Seller.Deals()) do
		known[dealKey] = type(deal) == "table" and tonumber(deal.ExpiresAt) or true
	end
	local id = car:GetAttribute("GarageVehicleId")
	local found
	for attempt = 1, 3 do
		checkpoint()
		if attempt > 1 then
			if Seller.Gone(car, id) then
				found = { Gone = true }
				break
			end
			setStatus("No offer yet", "parking the car again")
			sleep(1)
			present()
		end
		setStatus("Talking to " .. sellerId)
		Seller.Trigger(prompt)
		found = waitFor(function()
			if Seller.Gone(car, id) then return { Gone = true } end
			for dealKey, deal in pairs(Seller.Deals()) do
				if type(deal) == "table" and (known[dealKey] == nil or known[dealKey] ~= tonumber(deal.ExpiresAt)) then
					return { Key = dealKey }
				end
			end
			return nil
		end, 10)
		if found then break end
	end
	if found and found.Gone then
		if Seller.CheckLate(car) then return true end
		error("The car is gone", 0)
	end
	if not found then
		error("No offer: " .. tostring(Status.Npc ~= "-" and Status.Npc or Status.Message), 0)
	end
	local dealKey = found.Key
	local deal = Seller.Deals()[dealKey]
	local revealAt = type(deal) == "table" and tonumber(deal.RevealAt)
	if revealAt then
		setStatus("Waiting for the offer")
		waitFor(function() return Workspace:GetServerTimeNow() >= revealAt end, 15)
	end
	if State.Negotiate then Seller.Negotiate(dealKey) end
	deal = Seller.Deals()[dealKey]
	if type(deal) ~= "table" then error("Offer disappeared", 0) end
	local offer = tonumber(deal.OfferAmount) or 0
	setStatus("Accepting offer", formatMoney(offer))
	local sold = Seller.Finish(car, function()
		Hub.Fire(Net.RequestSellDecision, dealKey, SellActions.Accept)
	end, offer)
	if not sold then error("Sale was not confirmed", 0) end
	return true
end

function Seller.SellRick(car)
	if not Move.EnterCar(car) then return false, "Could not get into the car" end
	Seller.LeaveLift(car)
	local prompt = Seller.Prompt("SellACar")
	local target = prompt and Seller.PromptPosition(prompt) or Places.Rick
	setStatus("Teleporting to Rick")
	local away = unit(flat(car:GetPivot().Position - target), Vector3.new(1, 0, 0))
	local ok, reason = Move.Drive(car, groundAt(target + away * 14), State.DriveSpeed, 16)
	if not ok then return false, "Drive failed: " .. tostring(reason) end
	Move.ExitCar(car)
	prompt = prompt or waitFor(function() return Seller.Prompt("SellACar") end, 5)
	if not prompt then return false, "Rick not found" end
	local position = Seller.PromptPosition(prompt)
	local reach = math.max(4, (prompt.MaxActivationDistance or 10) - 4)
	if position and Move.Distance(position) > reach then
		Move.WalkTo(position, reach, 20)
	end
	local sold = Seller.Finish(car, function()
		Seller.Trigger(prompt)
	end, nil)
	if not sold then return false, "Rick did not take the car" end
	return true
end

-- ===== UI (Airflow + theme) ============================================
-- NOTE: Airflow's exact API varies by fork. If your Library uses different
-- method names (e.g. :MakeWindow vs :Window, :CreateTab vs :Tab) adjust
-- the wrapper below. All State fields are wired.

local Library
do
	local ok, result = pcall(function()
		return loadstring(game:HttpGet(LibraryUrl))()
	end)
	if not ok then
		warn("Junk Mechanics: could not load Airflow library — " .. tostring(result))
		Library = nil
	else
		Library = result
	end
end

local Window, Tabs, Sections = nil, {}, {}

local function pickMethod(obj, ...)
	for _, name in ipairs({ ... }) do
		if type(obj[name]) == "function" then return obj[name] end
	end
	return nil
end

local function makeWindow(opts)
	if not Library then return nil end
	local make = pickMethod(Library, "MakeWindow", "Window", "CreateWindow", "Init")
	if not make then return nil end
	local ok, win = pcall(make, Library, opts)
	if ok then return win end
	ok, win = pcall(make, opts)
	if ok then return win end
	return nil
end

local function makeTab(win, name)
	if not win then return nil end
	local make = pickMethod(win, "CreateTab", "Tab", "MakeTab", "AddTab")
	if not make then return nil end
	local ok, tab = pcall(make, win, { Title = name, Name = name })
	if ok then return tab end
	ok, tab = pcall(make, win, name)
	if ok then return tab end
	return nil
end

local function makeSection(tab, name)
	if not tab then return nil end
	local make = pickMethod(tab, "CreateSection", "Section", "MakeSection", "AddSection")
	if not make then return nil end
	local ok, sect = pcall(make, tab, { Title = name, Name = name })
	if ok then return sect end
	ok, sect = pcall(make, tab, name)
	if ok then return sect end
	return nil
end

local function makeToggle(sect, opts)
	if not sect then return end
	local make = pickMethod(sect, "CreateToggle", "Toggle", "MakeToggle", "AddToggle")
	if not make then return end
	pcall(make, sect, opts)
end

local function makeSlider(sect, opts)
	if not sect then return end
	local make = pickMethod(sect, "CreateSlider", "Slider", "MakeSlider", "AddSlider")
	if not make then return end
	pcall(make, sect, opts)
end

local function makeDropdown(sect, opts)
	if not sect then return end
	local make = pickMethod(sect, "CreateDropdown", "Dropdown", "MakeDropdown", "AddDropdown")
	if not make then return end
	pcall(make, sect, opts)
end

local function makeButton(sect, opts)
	if not sect then return end
	local make = pickMethod(sect, "CreateButton", "Button", "MakeButton", "AddButton")
	if not make then return end
	pcall(make, sect, opts)
end

Window = makeWindow({ Title = "Junk Mechanics", Subtitle = "Auto Farm · Repair · Sell", Size = UDim2.fromOffset(560, 480) })

if Window then
	Tabs.Main = makeTab(Window, "Farm")
	Tabs.Repair = makeTab(Window, "Repair")
	Tabs.Sell = makeTab(Window, "Sell")
	Tabs.Settings = makeTab(Window, "Settings")

	-- Farm tab -----------------------------------------------------------
	local farmSect = makeSection(Tabs.Main, "Farm")
	makeToggle(farmSect, { Title = "Enable Auto Farm", Default = false, Callback = function(v)
		State.Farm = v
		if v then
			if Stats.StartMoney == nil then Stats.StartMoney = getMoney() end
			Farm.Run()
		else
			Farm.Stop()
		end
	end })
	makeToggle(farmSect, { Title = "Auto Buy", Default = false, Callback = function(v) State.AutoBuy = v end })
	makeToggle(farmSect, { Title = "Auto Repair", Default = false, Callback = function(v) State.AutoRepair = v end })
	makeToggle(farmSect, { Title = "Auto Sell", Default = false, Callback = function(v) State.AutoSell = v end })

	local filterSect = makeSection(Tabs.Main, "Filters")
	makeSlider(filterSect, { Title = "Min Profit", Min = 0, Max = 100000, Default = 0, Callback = function(v) Filter.MinProfit = tonumber(v) or 0 end })
	makeSlider(filterSect, { Title = "Min Margin %", Min = 0, Max = 200, Default = 0, Callback = function(v) Filter.MinMargin = tonumber(v) or 0 end })
	makeSlider(filterSect, { Title = "Max Price", Min = 0, Max = 500000, Default = 0, Callback = function(v) Filter.MaxPrice = tonumber(v) or 0 end })
	makeSlider(filterSect, { Title = "Reserve Money", Min = 0, Max = 100000, Default = 0, Callback = function(v) Filter.Reserve = tonumber(v) or 0 end })
	makeDropdown(filterSect, { Title = "Sort", Options = { "Best Profit", "Best Margin", "Cheapest", "Closest" }, Default = "Best Profit", Callback = function(v) Filter.Sort = tostring(v) end })

	-- Repair tab ---------------------------------------------------------
	local repairSect = makeSection(Tabs.Repair, "Repair Parts")
	makeToggle(repairSect, { Title = "Battery", Default = true, Callback = function(v) State.RepairBattery = v end })
	makeToggle(repairSect, { Title = "Mechanical", Default = true, Callback = function(v) State.RepairMechanical = v end })
	makeToggle(repairSect, { Title = "Engine", Default = true, Callback = function(v) State.RepairEngine = v end })
	makeToggle(repairSect, { Title = "Radiator / Wash", Default = true, Callback = function(v) State.RepairRadiator = v end })
	makeToggle(repairSect, { Title = "Install Missing Parts", Default = true, Callback = function(v) State.AutoMissingParts = v end })
	makeSlider(repairSect, { Title = "Min Wear", Min = 0, Max = 1, Default = 0.02, Callback = function(v) State.MinWear = tonumber(v) or 0.02 end })

	local wheelSect = makeSection(Tabs.Repair, "Wheels")
	makeToggle(wheelSect, { Title = "Fix Worn Wheels", Default = true, Callback = function(v) State.FixWheels = v end })
	makeSlider(wheelSect, { Title = "Wheel Min Wear", Min = 0, Max = 1, Default = 0.3, Callback = function(v) State.WheelMinWear = tonumber(v) or 0.3 end })

	local minigameSect = makeSection(Tabs.Repair, "Minigames")
	makeToggle(minigameSect, { Title = "Auto Minigames", Default = true, Callback = function(v) State.AutoMinigames = v end })
	makeSlider(minigameSect, { Title = "Wash Delay (s)", Min = 0, Max = 15, Default = 3, Callback = function(v) State.WashDelay = tonumber(v) or 3 end })
	makeSlider(minigameSect, { Title = "Weld Delay (s)", Min = 0, Max = 15, Default = 6, Callback = function(v) State.WeldDelay = tonumber(v) or 6 end })

	-- Sell tab -----------------------------------------------------------
	local sellSect = makeSection(Tabs.Sell, "Seller")
	makeDropdown(sellSect, { Title = "Seller", Options = { "Juan", "Rick", "MrLupin" }, Default = "Juan", Callback = function(v) State.Seller = tostring(v) end })
	makeToggle(sellSect, { Title = "Negotiate", Default = false, Callback = function(v) State.Negotiate = v end })
	makeToggle(sellSect, { Title = "Use Mr. Lupin", Default = true, Callback = function(v) State.UseLupin = v end })
	makeSlider(sellSect, { Title = "Max Risk %", Min = 0, Max = 100, Default = 20, Callback = function(v) State.MaxRisk = tonumber(v) or 20 end })

	local paintSect = makeSection(Tabs.Sell, "Paint")
	makeToggle(paintSect, { Title = "Auto Paint", Default = true, Callback = function(v) State.Paint = v end })
	makeDropdown(paintSect, { Title = "Color", Options = { "Random", "Red", "Blue", "Green", "Yellow", "Orange", "Purple", "White", "Black" }, Default = "Random", Callback = function(v) State.PaintColor = tostring(v) end })

	-- Settings tab -------------------------------------------------------
	local travelSect = makeSection(Tabs.Settings, "Travel")
	makeDropdown(travelSect, { Title = "Travel Mode", Options = { "Teleport", "Drive" }, Default = "Teleport", Callback = function(v) State.TravelMode = tostring(v) end })
	makeSlider(travelSect, { Title = "Drive Speed", Min = 20, Max = 200, Default = 70, Callback = function(v) State.DriveSpeed = tonumber(v) or 70 end })
	makeToggle(travelSect, { Title = "Quick Travel", Default = true, Callback = function(v) State.QuickTravel = v end })
	makeToggle(travelSect, { Title = "Player Teleport", Default = true, Callback = function(v) State.PlayerTeleport = v end })
	makeToggle(travelSect, { Title = "Anti AFK", Default = true, Callback = function(v) State.AntiAfk = v end })

	local statsSect = makeSection(Tabs.Settings, "Stats")
	makeButton(statsSect, { Title = "Reset Stats", Callback = function()
		Stats.Bought, Stats.Sold, Stats.Spent, Stats.Earned = 0, 0, 0, 0
		Stats.Errors, Stats.Repaired = 0, 0
		Stats.Wheels, Stats.WheelSpent = 0, 0
		Stats.Cycles, Stats.CycleTime = 0, 0
		Stats.LastProfit, Stats.BestProfit, Stats.LastCar = nil, nil, nil
		Stats.StartMoney = getMoney()
		Stats.StartTime = os.clock()
	end })
	makeButton(statsSect, { Title = "Reapply Theme", Callback = function() Theme.Apply() end })

	Theme.Apply()
end

-- ===== Anti-AFK + lifecycle ============================================

do
	local vu = Instance.new("VirtualUser")
	vu.Parent = game:GetService("VirtualUser")
	table.insert(Hub.Connections, LocalPlayer.Idled:Connect(function()
		if State.AntiAfk and Hub.Running then
			pcall(function()
				vu:Button2Down(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
				task.wait(1)
				vu:Button2Up(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
			end)
		end
	end))
end

function Hub.Unload()
	Hub.Running = false
	State.Farm = false
	Job.Cancel = true
	for _, conn in ipairs(Hub.Connections) do
		pcall(function() conn:Disconnect() end)
	end
	for _, conn in ipairs(Hub.Cleanups) do
		pcall(function()
			if type(conn) == "function" then conn()
			elseif type(conn) == "table" and type(conn.Disconnect) == "function" then conn:Disconnect()
			end
		end)
	end
	Hub.Connections, Hub.Cleanups = {}, {}
	local gui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local hud = gui and gui:FindFirstChild("JunkMechanicsHUD")
	if hud then hud:Destroy() end
	if Window then
		pcall(function()
			if type(Window.Destroy) == "function" then Window:Destroy()
			elseif type(Window.Remove) == "function" then Window:Remove() end
		end)
	end
	if Environment.JunkMechanicsHub == Hub then
		Environment.JunkMechanicsHub = nil
	end
end

setStatus("Ready")

pcall(function()
	Theme.BuildHUD and Theme.BuildHUD(Hub)
end)

return Hub
