--[[
 ZENX PHONE v2.0 | Junk Mechanics | Local-only client interface
 Inspired by the supplied ZENX Vehicle Intelligence phone prototype.

 Install as a LocalScript in an experience you own / are authorized to test.
 This is a read-only local interface. It does not invoke remotes, teleport,
 buy/sell/repair, alter server inventory, or claim server-side ownership.
 Live data is limited to vehicle-like Models replicated in Workspace and
 their readable attributes. Unknown values are shown as unavailable.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local Workspace = game:GetService("Workspace")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")
local Backpack = Player:WaitForChild("Backpack")

local APP = "ZENX"
local TOOL_NAME = "ZENX Phone"
local GUI_NAME = "ZENX_Phone_v2"
local SCAN_INTERVAL = 2.5

local C = {
    bg = Color3.fromRGB(4, 7, 13), surface = Color3.fromRGB(9, 15, 25),
    card = Color3.fromRGB(14, 23, 36), card2 = Color3.fromRGB(18, 30, 46),
    line = Color3.fromRGB(36, 54, 76), blue = Color3.fromRGB(22, 139, 255),
    cyan = Color3.fromRGB(57, 217, 255), text = Color3.fromRGB(241, 247, 255),
    muted = Color3.fromRGB(143, 160, 181), green = Color3.fromRGB(55, 217, 154),
    amber = Color3.fromRGB(255, 180, 84), red = Color3.fromRGB(255, 100, 125),
}

local Themes = {
    ZenX = Color3.fromRGB(22,139,255), Ember = Color3.fromRGB(255,138,69),
    Forest = Color3.fromRGB(73,189,131), Nebula = Color3.fromRGB(155,131,255),
    Emerald = Color3.fromRGB(33,201,154), Crimson = Color3.fromRGB(255,82,108),
}

local Defaults = {
    theme = "ZenX", animations = true, notifications = true, compact = false,
    espEnabled = false, highlight = true, billboard = true, buyableOnly = false,
    junkyardOnly = false, maxDistance = 1200, maxLabels = 20, interval = 0.6,
    labelPosition = "Above", transparency = 8,
    tiers = {true,true,true,true,true},
    fields = {name=true,tier=true,price=true,distance=true,status=true,weight=false},
}

local function deepCopy(source)
    local copy = {}
    for k,v in pairs(source) do
        copy[k] = type(v) == "table" and deepCopy(v) or v
    end
    return copy
end

local Config = deepCopy(Defaults)
local env = (type(getgenv) == "function" and getgenv()) or _G
env.ZENX_PHONE_CONFIG = env.ZENX_PHONE_CONFIG or deepCopy(Defaults)
if type(env.ZENX_PHONE_CONFIG) == "table" then
    for k,v in pairs(env.ZENX_PHONE_CONFIG) do
        if Config[k] ~= nil then Config[k] = type(v) == "table" and deepCopy(v) or v end
    end
end

local function saveConfig()
    env.ZENX_PHONE_CONFIG = deepCopy(Config)
end

local function applyTheme()
    C.blue = Themes[Config.theme] or Themes.ZenX
end
applyTheme()

local function make(class, props, parent)
    local obj = Instance.new(class)
    for k,v in pairs(props or {}) do obj[k] = v end
    obj.Parent = parent
    return obj
end

local function round(parent, radius)
    return make("UICorner", {CornerRadius=UDim.new(0,radius or 12)}, parent)
end

local function outline(parent, color, alpha)
    return make("UIStroke", {Color=color or C.line, Transparency=alpha or 0.3, Thickness=1}, parent)
end

local function addPadding(parent, n)
    make("UIPadding", {PaddingTop=UDim.new(0,n),PaddingBottom=UDim.new(0,n),PaddingLeft=UDim.new(0,n),PaddingRight=UDim.new(0,n)}, parent)
end

local function label(parent, text, size, color, font, height)
    return make("TextLabel", {
        BackgroundTransparency=1, Text=text or "", TextColor3=color or C.text,
        TextSize=size or 12, Font=font or Enum.Font.Gotham,
        TextXAlignment=Enum.TextXAlignment.Left, TextYAlignment=Enum.TextYAlignment.Center,
        Size=UDim2.new(1,0,0,height or 22), TextWrapped=true,
    }, parent)
end

local function button(parent, text, callback, style, height)
    local b = make("TextButton", {
        AutoButtonColor=true, Text=text, TextSize=10, Font=Enum.Font.GothamBold,
        TextColor3=C.text, BackgroundColor3=(style=="primary" and C.blue or C.card2),
        BorderSizePixel=0, Size=UDim2.new(1,0,0,height or 34),
    }, parent)
    round(b,9)
    b.MouseButton1Click:Connect(callback or function() end)
    return b
end

local function card(parent, height)
    local f = make("Frame", {BackgroundColor3=C.card, BorderSizePixel=0,
        Size=UDim2.new(1,0,0,height or 80)}, parent)
    round(f,14); outline(f,C.line,0.35); addPadding(f,11)
    return f
end

local function section(parent, title, tag)
    local row = make("Frame", {BackgroundTransparency=1,Size=UDim2.new(1,0,0,26)}, parent)
    label(row,title,13,C.text,Enum.Font.GothamBold,26).Size=UDim2.new(0.72,0,1,0)
    local right=label(row,tag or "",8,C.muted,Enum.Font.GothamBold,26)
    right.TextXAlignment=Enum.TextXAlignment.Right; right.Position=UDim2.new(0.72,0,0,0); right.Size=UDim2.new(0.28,0,1,0)
    return row
end

local function money(value)
    if type(value) ~= "number" then return "—" end
    local s = tostring(math.floor(value))
    local out = s:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
    return "$"..out
end

local function readNumber(model, names)
    for _,name in ipairs(names) do
        local value = model:GetAttribute(name)
        if type(value) == "number" then return value end
        local child = model:FindFirstChild(name)
        if child and (child:IsA("NumberValue") or child:IsA("IntValue")) then return child.Value end
    end
    return nil
end

local function readString(model, names)
    for _,name in ipairs(names) do
        local value = model:GetAttribute(name)
        if type(value) == "string" and value ~= "" then return value end
        local child = model:FindFirstChild(name)
        if child and child:IsA("StringValue") and child.Value ~= "" then return child.Value end
    end
    return nil
end

local function isCandidate(model)
    if not model:IsA("Model") then return false end
    local n = model.Name:lower()
    return model:FindFirstChildWhichIsA("VehicleSeat",true) ~= nil
        or n:find("vehicle") ~= nil or n:find("car") ~= nil
        or n:find("truck") ~= nil or n:find("sedan") ~= nil
        or n:find("coupe") ~= nil
end

local function getRoot(model)
    return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart",true)
end

local function distanceTo(model)
    local char = Player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local part = getRoot(model)
    if root and part then return (root.Position-part.Position).Magnitude end
    return nil
end

local VehicleData = {}
local Selected = nil
local LastScan = 0

local function scan()
    local results, seen = {}, {}
    for _,obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("Model") and isCandidate(obj) and not seen[obj] then
            seen[obj]=true
            local d=distanceTo(obj)
            local tier=readNumber(obj,{"Tier","VehicleTier","RarityTier"})
            local price=readNumber(obj,{"Price","BuyPrice","Cost","JunkyardPrice"})
            local sell=readNumber(obj,{"SellPrice","Value","EstimatedValue","MarketValue"})
            local weight=readNumber(obj,{"Weight","VehicleWeight"})
            local status=readString(obj,{"Status","VehicleStatus"}) or "OBSERVED"
            table.insert(results,{model=obj,name=obj.Name,distance=d,tier=tier,price=price,sell=sell,weight=weight,status=status,seat=obj:FindFirstChildWhichIsA("VehicleSeat",true)~=nil})
        end
    end
    table.sort(results,function(a,b)
        if a.distance==nil then return false end
        if b.distance==nil then return true end
        return a.distance<b.distance
    end)
    VehicleData=results
    LastScan=os.clock()
    return results
end

-- Remove previous local UI / tool generated by this script.
local oldGui=PlayerGui:FindFirstChild(GUI_NAME); if oldGui then oldGui:Destroy() end
local oldTool=Backpack:FindFirstChild(TOOL_NAME); if oldTool then oldTool:Destroy() end

local Tool=Instance.new("Tool")
Tool.Name=TOOL_NAME; Tool.ToolTip="Open ZENX Vehicle Intelligence"
Tool.RequiresHandle=false; Tool.CanBeDropped=false; Tool.Parent=Backpack

local Gui=make("ScreenGui",{Name=GUI_NAME,ResetOnSpawn=false,IgnoreGuiInset=true,DisplayOrder=40,Enabled=false},PlayerGui)
local Shade=make("Frame",{BackgroundColor3=Color3.new(0,0,0),BackgroundTransparency=0.38,BorderSizePixel=0,Size=UDim2.fromScale(1,1)},Gui)
local Phone=make("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(.92,.88),BackgroundColor3=C.bg,BorderSizePixel=0,ClipsDescendants=true},Shade)
round(Phone,28); outline(Phone,C.line,0.05)
make("UISizeConstraint",{MinSize=Vector2.new(310,470),MaxSize=Vector2.new(480,900)},Phone)

local StatusBar=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,25)},Phone)
local Clock=label(StatusBar,"9:41",9,C.text,Enum.Font.GothamBold,22); Clock.Position=UDim2.fromOffset(17,1); Clock.Size=UDim2.fromOffset(80,22)
local StatusRight=label(StatusBar,"●  LOCAL  ▰",8,C.muted,Enum.Font.GothamBold,22); StatusRight.TextXAlignment=Enum.TextXAlignment.Right; StatusRight.Position=UDim2.new(1,-112,0,1); StatusRight.Size=UDim2.fromOffset(96,22)

local Top=make("Frame",{BackgroundTransparency=1,Position=UDim2.fromOffset(0,25),Size=UDim2.new(1,0,0,58)},Phone)
local Mark=make("Frame",{Position=UDim2.fromOffset(15,9),Size=UDim2.fromOffset(37,37),BackgroundColor3=C.blue,BorderSizePixel=0},Top); round(Mark,12)
local MarkText=label(Mark,"Z",20,Color3.new(1,1,1),Enum.Font.GothamBlack,37); MarkText.TextXAlignment=Enum.TextXAlignment.Center
local Brand=label(Top,"ZENX",16,C.text,Enum.Font.GothamBlack,23); Brand.Position=UDim2.fromOffset(61,7); Brand.Size=UDim2.fromOffset(120,23)
local BrandSub=label(Top,"VEHICLE INTELLIGENCE",8,C.muted,Enum.Font.GothamBold,17); BrandSub.Position=UDim2.fromOffset(62,29); BrandSub.Size=UDim2.fromOffset(150,17)
local NotifyBtn=button(Top,"◉",function() end,"",31); NotifyBtn.Size=UDim2.fromOffset(32,31); NotifyBtn.Position=UDim2.new(1,-82,0,11)
local CloseBtn=button(Top,"×",function() Gui.Enabled=false end,"",31); CloseBtn.Size=UDim2.fromOffset(32,31); CloseBtn.Position=UDim2.new(1,-43,0,11)

local Body=make("Frame",{BackgroundTransparency=1,Position=UDim2.fromOffset(0,83),Size=UDim2.new(1,0,1,-151),ClipsDescendants=true},Phone)
local Pages={}; local CurrentPage="Home"; local NavButtons={}
local function newPage(name)
    local p=make("ScrollingFrame",{Name=name,Visible=false,BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.fromScale(1,1),CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollBarThickness=2,ScrollBarImageColor3=C.blue},Body)
    addPadding(p,14); make("UIListLayout",{Padding=UDim.new(0,9),SortOrder=Enum.SortOrder.LayoutOrder},p)
    Pages[name]=p; return p
end

local function miniStat(parent,title,value,desc)
    local f=card(parent,77)
    label(f,title:upper(),8,C.muted,Enum.Font.GothamBold,14)
    local v=label(f,value,20,C.text,Enum.Font.GothamBlack,26); v.Position=UDim2.fromOffset(0,16)
    local d=label(f,desc or "",8,C.muted,Enum.Font.Gotham,15); d.Position=UDim2.fromOffset(0,43)
    return v
end

local function textRow(parent,left,right,color)
    local r=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,25)},parent)
    local a=label(r,left,9,C.muted,Enum.Font.Gotham,25); a.Size=UDim2.new(.62,0,1,0)
    local b=label(r,right,9,color or C.text,Enum.Font.GothamBold,25); b.Position=UDim2.new(.62,0,0,0); b.Size=UDim2.new(.38,0,1,0); b.TextXAlignment=Enum.TextXAlignment.Right
    return r
end

local function makeInput(parent,placeholder)
    local box=make("TextBox",{BackgroundColor3=C.card2,BorderSizePixel=0,Size=UDim2.new(1,0,0,35),PlaceholderText=placeholder,PlaceholderColor3=C.muted,Text="",TextColor3=C.text,TextSize=10,Font=Enum.Font.Gotham,ClearTextOnFocus=false},parent)
    round(box,9); addPadding(box,9); return box
end

local function makeSelect(parent,items,default)
    local holder=make("Frame",{BackgroundColor3=C.card2,BorderSizePixel=0,Size=UDim2.new(1,0,0,35)},parent); round(holder,9)
    local b=make("TextButton",{BackgroundTransparency=1,Size=UDim2.fromScale(1,1),Text=default or items[1],TextColor3=C.text,TextSize=9,Font=Enum.Font.GothamBold},holder)
    local index=table.find(items,b.Text) or 1
    b.MouseButton1Click:Connect(function() index=index%#items+1; b.Text=items[index]; b:SetAttribute("Value",items[index]) end)
    b:SetAttribute("Value",b.Text); return b
end

local function makeToggle(parent,title,key,desc)
    local row=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,37)},parent)
    local t=label(row,title,9,C.text,Enum.Font.GothamBold,18); t.Size=UDim2.new(1,-54,0,18)
    if desc then local d=label(row,desc,7,C.muted,Enum.Font.Gotham,15); d.Position=UDim2.fromOffset(0,17); d.Size=UDim2.new(1,-54,0,15) end
    local b=make("TextButton",{Position=UDim2.new(1,-43,0,5),Size=UDim2.fromOffset(39,22),BackgroundColor3=Config[key] and C.blue or C.line,Text=Config[key] and "ON" or "OFF",TextColor3=C.text,TextSize=7,Font=Enum.Font.GothamBold},row); round(b,11)
    b.MouseButton1Click:Connect(function() Config[key]=not Config[key]; b.BackgroundColor3=Config[key] and C.blue or C.line; b.Text=Config[key] and "ON" or "OFF"; saveConfig() end)
    return row
end

local function selectPage(name)
    CurrentPage=name
    for n,p in pairs(Pages) do p.Visible=(n==name) end
    for n,b in pairs(NavButtons) do b.BackgroundColor3=(n==name) and Color3.fromRGB(20,52,83) or C.surface; b.TextColor3=(n==name) and C.cyan or C.muted end
end

-- HOME PAGE
local Home=newPage("Home")
local hero=card(Home,122); hero.BackgroundColor3=Color3.fromRGB(8,23,41)
label(hero,"[UPD] JUNK MECHANICS  ·  CLIENT VIEW",8,C.cyan,Enum.Font.GothamBold,15)
local heroTitle=label(hero,"See the whole\nvehicle picture.",19,C.text,Enum.Font.GothamBlack,49); heroTitle.Position=UDim2.fromOffset(0,18)
local heroDesc=label(hero,"Vehicle tracking, garage insights and deal comparison.",8,C.muted,Enum.Font.Gotham,20); heroDesc.Position=UDim2.fromOffset(0,75)
local heroStatus=label(hero,"● LOCAL SESSION  ·  READ-ONLY",7,C.green,Enum.Font.GothamBold,15); heroStatus.Position=UDim2.fromOffset(0,98)
section(Home,"Live overview","WORKSPACE SCAN")
local statsGrid=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,164)},Home)
make("UIGridLayout",{CellSize=UDim2.new(.485,0,0,77),CellPadding=UDim2.fromOffset(7,7)},statsGrid)
local statVehicles=miniStat(statsGrid,"Vehicle candidates","0","Visible replicated models")
local statNear=miniStat(statsGrid,"Within 150m","0","Distance from your character")
local statPriced=miniStat(statsGrid,"With price data","0","Readable numeric attributes")
local statTiers=miniStat(statsGrid,"Tier identified","0","Models exposing tier attributes")
section(Home,"Vehicle tracker","NEAREST FIRST")
local tracker=card(Home,10); tracker.AutomaticSize=Enum.AutomaticSize.Y
local trackerList=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,10),AutomaticSize=Enum.AutomaticSize.Y},tracker)
make("UIListLayout",{Padding=UDim.new(0,5)},trackerList)
section(Home,"System capabilities","SOURCE STATUS")
local capabilities=card(Home,10); capabilities.AutomaticSize=Enum.AutomaticSize.Y
for _,v in ipairs({{"Workspace vehicle scan","AVAILABLE",C.green},{"Vehicle attributes","PARTIAL",C.amber},{"Ownership / net worth","NOT VERIFIED",C.red},{"Market feed","NOT CONNECTED",C.red},{"Server transactions","DISABLED",C.green}}) do
    textRow(capabilities,v[1],v[2],v[3])
end

-- VEHICLES PAGE
local Vehicles=newPage("Vehicles")
section(Vehicles,"Vehicle navigation","TARGET PREVIEW ONLY")
local vehicleSearch=makeInput(Vehicles,"Search vehicle name or tier…")
local statusFilter=makeSelect(Vehicles,{"ALL","OBSERVED","AVAILABLE","OCCUPIED","PARKED","MOVING"},"ALL")
local sortFilter=makeSelect(Vehicles,{"CLOSEST","NAME A-Z","HIGHEST TIER"},"CLOSEST")
local vehicleList=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,10),AutomaticSize=Enum.AutomaticSize.Y},Vehicles)
make("UIListLayout",{Padding=UDim.new(0,7)},vehicleList)
section(Vehicles,"Target preview","NO MOVEMENT")
local targetCard=card(Vehicles,120)
local targetName=label(targetCard,"Select a vehicle",12,C.text,Enum.Font.GothamBold,22)
local targetInfo=label(targetCard,"Choose a detected vehicle to inspect its local position and readable attributes. No teleport action is available.",8,C.muted,Enum.Font.Gotham,75); targetInfo.Position=UDim2.fromOffset(0,27); targetInfo.TextYAlignment=Enum.TextYAlignment.Top

-- DEALS PAGE
local Deals=newPage("Deals")
section(Deals,"Deal intelligence","ATTRIBUTE-BASED")
local dealStats=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,164)},Deals)
make("UIGridLayout",{CellSize=UDim2.new(.485,0,0,77),CellPadding=UDim2.fromOffset(7,7)},dealStats)
local dealCandidates=miniStat(dealStats,"Candidates","0","Visible vehicle models")
local dealPriced=miniStat(dealStats,"Comparable","0","Buy and sell values both found")
local dealProfit=miniStat(dealStats,"Best estimate","—","Only from readable attributes")
local dealMargin=miniStat(dealStats,"Best margin","—","No invented prices")
local dealSearch=makeInput(Deals,"Search deal candidates…")
local dealTier=makeSelect(Deals,{"ALL TIERS","TIER 1","TIER 2","TIER 3","TIER 4","TIER 5"},"ALL TIERS")
local dealSort=makeSelect(Deals,{"HIGHEST PROFIT","HIGHEST MARGIN","LOWEST PRICE","CLOSEST"},"HIGHEST PROFIT")
local dealList=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,10),AutomaticSize=Enum.AutomaticSize.Y},Deals)
make("UIListLayout",{Padding=UDim.new(0,7)},dealList)

-- GARAGE PAGE
local Garage=newPage("Garage")
section(Garage,"Garage analytics","LOCAL OBSERVATIONS")
local garageStats=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,164)},Garage)
make("UIGridLayout",{CellSize=UDim2.new(.485,0,0,77),CellPadding=UDim2.fromOffset(7,7)},garageStats)
local garageCount=miniStat(garageStats,"Observed","0","Not confirmed owned")
local garageValue=miniStat(garageStats,"Known values","0","Models with value attributes")
local garageSlots=miniStat(garageStats,"Capacity","—","Not exposed to this client")
local garageWorth=miniStat(garageStats,"Net worth","—","Ownership not verified")
local garageSearch=makeInput(Garage,"Search observed vehicles…")
local garageTier=makeSelect(Garage,{"ALL TIERS","TIER 1","TIER 2","TIER 3","TIER 4","TIER 5"},"ALL TIERS")
local garageSort=makeSelect(Garage,{"HIGHEST VALUE","NAME A-Z","HIGHEST TIER"},"HIGHEST VALUE")
local garageList=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,10),AutomaticSize=Enum.AutomaticSize.Y},Garage)
make("UIListLayout",{Padding=UDim.new(0,7)},garageList)
section(Garage,"Inventory distribution","OBSERVED MODELS")
local tierCard=card(Garage,120)
local tierSummary=label(tierCard,"Tier distribution will appear when readable tier attributes are available.",8,C.muted,Enum.Font.Gotham,90); tierSummary.TextYAlignment=Enum.TextYAlignment.Top
section(Garage,"Session telemetry","LOCAL ONLY")
local telemetry=card(Garage,130)
local telemetryText=label(telemetry,"Scan status: waiting\nData source: Workspace\nOwnership: unverified\nTransactions: disabled",8,C.muted,Enum.Font.Gotham,100); telemetryText.TextYAlignment=Enum.TextYAlignment.Top

-- ESP PAGE
local ESP=newPage("ESP")
section(ESP,"ESP control center","LOCAL VISUALIZATION")
local espHero=card(ESP,95); label(espHero,"VEHICLE VISUALIZATION",8,C.cyan,Enum.Font.GothamBold,15)
local espHeadline=label(espHero,"Configure your view.",16,C.text,Enum.Font.GothamBlack,25); espHeadline.Position=UDim2.fromOffset(0,19)
local espSub=label(espHero,"Local labels for vehicle-like models replicated to your client.",8,C.muted,Enum.Font.Gotham,30); espSub.Position=UDim2.fromOffset(0,48)
local espMaster=card(ESP,10); espMaster.AutomaticSize=Enum.AutomaticSize.Y
makeToggle(espMaster,"Vehicle ESP labels","espEnabled","Toggle local BillboardGui labels")
makeToggle(espMaster,"Vehicle highlight","highlight","Highlight detected models locally")
makeToggle(espMaster,"Billboard labels","billboard","Show name and selected attributes")
makeToggle(espMaster,"Buyable-only filter","buyableOnly","Requires an explicit readable Buyable attribute")
makeToggle(espMaster,"Junkyard-only filter","junkyardOnly","Requires a readable Junkyard attribute")
section(ESP,"Display limits","LOCAL SETTINGS")
local displayCard=card(ESP,10); displayCard.AutomaticSize=Enum.AutomaticSize.Y
local function sliderRow(parent,title,key,min,max,step,suffix)
    local row=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,51)},parent)
    local top=label(row,title,8,C.text,Enum.Font.GothamBold,17)
    local value=label(row,tostring(Config[key])..(suffix or ""),8,C.cyan,Enum.Font.GothamBold,17); value.TextXAlignment=Enum.TextXAlignment.Right; value.Position=UDim2.new(.55,0,0,0); value.Size=UDim2.new(.45,0,0,17)
    local minus=button(row,"−",function() Config[key]=math.max(min,Config[key]-step); value.Text=tostring(Config[key])..(suffix or ""); saveConfig() end); minus.Size=UDim2.fromOffset(32,25); minus.Position=UDim2.fromOffset(0,22)
    local plus=button(row,"+",function() Config[key]=math.min(max,Config[key]+step); value.Text=tostring(Config[key])..(suffix or ""); saveConfig() end); plus.Size=UDim2.fromOffset(32,25); plus.Position=UDim2.new(1,-32,0,22)
    local bar=make("Frame",{Position=UDim2.new(0,40,0,32),Size=UDim2.new(1,-80,0,5),BackgroundColor3=C.line,BorderSizePixel=0},row); round(bar,4)
    local fill=make("Frame",{Size=UDim2.new((Config[key]-min)/(max-min),0,1,0),BackgroundColor3=C.blue,BorderSizePixel=0},bar); round(fill,4)
end
sliderRow(displayCard,"Maximum distance","maxDistance",50,2000,50,"m")
sliderRow(displayCard,"Maximum labels","maxLabels",1,50,1,"")
sliderRow(displayCard,"Update interval","interval",0.2,3,0.2,"s")
section(ESP,"Visible tiers","FILTERS")
local tierToggles=card(ESP,10); tierToggles.AutomaticSize=Enum.AutomaticSize.Y
for i=1,5 do
    local row=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,30)},tierToggles)
    label(row,"Tier "..i,9,C.text,Enum.Font.GothamBold,30).Size=UDim2.new(.65,0,1,0)
    local b=button(row,Config.tiers[i] and "ON" or "OFF",function() Config.tiers[i]=not Config.tiers[i]; b.Text=Config.tiers[i] and "ON" or "OFF"; saveConfig() end)
    b.Size=UDim2.fromOffset(55,23); b.Position=UDim2.new(1,-55,0,3)
end
section(ESP,"Label information","FIELDS")
local fieldCard=card(ESP,10); fieldCard.AutomaticSize=Enum.AutomaticSize.Y
for _,field in ipairs({{"name","Vehicle name"},{"tier","Tier"},{"price","Price"},{"distance","Distance"},{"status","Status"},{"weight","Weight"}}) do
    local row=make("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,30)},fieldCard)
    label(row,field[2],9,C.text,Enum.Font.GothamBold,30).Size=UDim2.new(1,-65,1,0)
    local b=button(row,Config.fields[field[1]] and "ON" or "OFF",function()
        Config.fields[field[1]]=not Config.fields[field[1]]
        b.Text=Config.fields[field[1]] and "ON" or "OFF"
        saveConfig()
    end)
    b.Size=UDim2.fromOffset(55,23); b.Position=UDim2.new(1,-55,0,3)
end

-- SETTINGS PAGE
local Settings=newPage("Settings")
section(Settings,"Settings","LOCAL PROFILE")
local themeCard=card(Settings,10); themeCard.AutomaticSize=Enum.AutomaticSize.Y
label(themeCard,"ACCENT PRESETS",8,C.muted,Enum.Font.GothamBold,18)
for name,color in pairs(Themes) do
    local b=button(themeCard,name,function() Config.theme=name; applyTheme(); saveConfig(); C.blue=color; Brand.TextColor3=C.text; Mark.BackgroundColor3=color end)
    b.BackgroundColor3=color; b.Size=UDim2.new(1,0,0,29)
end
section(Settings,"Interface preferences","SAVED IN CLIENT SESSION")
local prefCard=card(Settings,10); prefCard.AutomaticSize=Enum.AutomaticSize.Y
makeToggle(prefCard,"Animations","animations")
makeToggle(prefCard,"Compact mode","compact")
makeToggle(prefCard,"Notifications","notifications")
section(Settings,"Configuration management","LOCAL")
local configCard=card(Settings,110)
local configStatus=label(configCard,"Configuration loaded from this client session.",8,C.muted,Enum.Font.Gotham,25)
button(configCard,"SAVE CONFIGURATION",function() saveConfig(); configStatus.Text="Configuration saved for this client session." end,"primary")
button(configCard,"RESTORE SAVED CONFIG",function() Config=deepCopy(env.ZENX_PHONE_CONFIG or Defaults); applyTheme(); configStatus.Text="Saved configuration restored. Reopen the phone to refresh controls." end)
button(configCard,"RESET TO DEFAULTS",function() Config=deepCopy(Defaults); saveConfig(); applyTheme(); configStatus.Text="Default configuration restored." end)

-- Bottom navigation, matching the phone reference layout.
local Bottom=make("Frame",{AnchorPoint=Vector2.new(.5,1),Position=UDim2.new(.5,0,1,-8),Size=UDim2.new(1,-20,0,55),BackgroundColor3=Color3.fromRGB(9,17,29),BorderSizePixel=0},Phone)
round(Bottom,16); outline(Bottom,C.line,0.15)
local navLayout=make("UIGridLayout",{CellSize=UDim2.new(1/6,-5,1,-8),CellPadding=UDim2.fromOffset(3,0),FillDirectionMaxCells=6,SortOrder=Enum.SortOrder.LayoutOrder},Bottom)
addPadding(Bottom,4)
for i,name in ipairs({"Home","Vehicles","Deals","Garage","ESP","Settings"}) do
    local short=({Home="HOME",Vehicles="CARS",Deals="DEALS",Garage="GARAGE",ESP="ESP",Settings="SET"})[name]
    local b=make("TextButton",{LayoutOrder=i,BackgroundColor3=C.surface,BorderSizePixel=0,Text=short,TextColor3=C.muted,TextSize=7,Font=Enum.Font.GothamBold},Bottom)
    round(b,10); b.MouseButton1Click:Connect(function() selectPage(name) end); NavButtons[name]=b
end

-- Local-only ESP adornments. They attach only to replicated Workspace candidates.
local EspObjects={}
local function removeEsp(model)
    local entry=EspObjects[model]
    if entry then
        if entry.billboard then entry.billboard:Destroy() end
        if entry.highlight then entry.highlight:Destroy() end
        EspObjects[model]=nil
    end
end

local function buildLabelText(item)
    local parts={}
    if Config.fields.name then table.insert(parts,item.name) end
    if Config.fields.tier then table.insert(parts,item.tier and ("T"..item.tier) or "T?") end
    if Config.fields.price then table.insert(parts,item.price and money(item.price) or "Price —") end
    if Config.fields.distance then table.insert(parts,item.distance and (math.floor(item.distance).."m") or "Distance —") end
    if Config.fields.status then table.insert(parts,item.status) end
    if Config.fields.weight then table.insert(parts,item.weight and ("W "..tostring(item.weight)) or "Weight —") end
    return table.concat(parts,"\n")
end

local function syncEsp()
    local count=0
    for _,item in ipairs(VehicleData) do
        local model=item.model
        local within=item.distance and item.distance<=Config.maxDistance
        local tierOk=(not item.tier) or (item.tier>=1 and item.tier<=5 and Config.tiers[item.tier])
        local buyableOk=(not Config.buyableOnly) or model:GetAttribute("Buyable")==true
        local junkyardOk=(not Config.junkyardOnly) or model:GetAttribute("Junkyard")==true
        local valid=Config.espEnabled and model.Parent and within and tierOk and buyableOk and junkyardOk and count<Config.maxLabels
        if valid then
            count+=1
            local entry=EspObjects[model] or {}; EspObjects[model]=entry
            if Config.billboard and not entry.billboard then
                local bb=Instance.new("BillboardGui"); bb.Name="ZENX_LocalLabel"; bb.Size=UDim2.fromOffset(180,70); bb.StudsOffset=Vector3.new(0,3,0); bb.AlwaysOnTop=false; bb.Adornee=getRoot(model); bb.Parent=PlayerGui; entry.billboard=bb
                local txt=Instance.new("TextLabel"); txt.BackgroundColor3=Color3.fromRGB(5,13,24); txt.BackgroundTransparency=.12; txt.Size=UDim2.fromScale(1,1); txt.Font=Enum.Font.GothamBold; txt.TextSize=10; txt.TextColor3=C.cyan; txt.TextStrokeTransparency=.8; txt.TextWrapped=true; txt.Parent=bb; round(txt,7); entry.text=txt
            end
            if entry.billboard then entry.billboard.Enabled=Config.billboard; entry.billboard.Adornee=getRoot(model); if entry.text then entry.text.Text=buildLabelText(item) end end
            if Config.highlight and not entry.highlight then
                local h=Instance.new("Highlight"); h.Name="ZENX_LocalHighlight"; h.FillColor=C.blue; h.OutlineColor=C.cyan; h.FillTransparency=.83; h.OutlineTransparency=.2; h.DepthMode=Enum.HighlightDepthMode.Occluded; h.Adornee=model; h.Parent=PlayerGui; entry.highlight=h
            end
            if entry.highlight then entry.highlight.Enabled=Config.highlight end
        else
            removeEsp(model)
        end
    end
    for model in pairs(EspObjects) do if not model.Parent then removeEsp(model) end end
end

local function clearList(frame)
    for _,child in ipairs(frame:GetChildren()) do
        if child:IsA("Frame") or child:IsA("TextButton") or child:IsA("TextLabel") then child:Destroy() end
    end
end

local function vehicleRow(parent,item,detailCallback)
    local b=make("TextButton",{BackgroundColor3=C.card,BorderSizePixel=0,Size=UDim2.new(1,0,0,63),Text="",AutoButtonColor=true},parent)
    round(b,11); outline(b,C.line,.45)
    local name=label(b,item.name,10,C.text,Enum.Font.GothamBold,20); name.Position=UDim2.fromOffset(11,6); name.Size=UDim2.new(1,-22,0,20)
    local tier=item.tier and ("T"..item.tier) or "T?"
    local dist=item.distance and (math.floor(item.distance).."m") or "—"
    local sub=label(b,tier.."   ·   "..dist.."   ·   "..item.status,8,C.muted,Enum.Font.Gotham,17); sub.Position=UDim2.fromOffset(11,30); sub.Size=UDim2.new(1,-22,0,17)
    local val=label(b,item.price and money(item.price) or "PRICE —",8,C.cyan,Enum.Font.GothamBold,16); val.Position=UDim2.fromOffset(11,46); val.Size=UDim2.new(1,-22,0,15)
    b.MouseButton1Click:Connect(function() detailCallback(item) end)
    return b
end

local function renderHome()
    clearList(trackerList)
    for i,item in ipairs(VehicleData) do
        if i>4 then break end
        vehicleRow(trackerList,item,function(selected)
            Selected=selected; selectPage("Vehicles")
            targetName.Text=selected.name
            local pos=selected.model and selected.model.Parent and selected.model:GetPivot().Position
            targetInfo.Text=string.format("Distance: %s\nTier: %s\nPrice attribute: %s\nPosition: %s\n\nLocal inspection only — no movement is performed.",selected.distance and (math.floor(selected.distance).." studs") or "Unavailable",selected.tier or "Unknown",money(selected.price),pos and string.format("%.1f, %.1f, %.1f",pos.X,pos.Y,pos.Z) or "Unavailable")
        end)
    end
    statVehicles.Text=tostring(#VehicleData)
    local near,priced,tiers=0,0,0
    for _,v in ipairs(VehicleData) do
        if v.distance and v.distance<=150 then near+=1 end
        if v.price then priced+=1 end
        if v.tier then tiers+=1 end
    end
    statNear.Text=tostring(near); statPriced.Text=tostring(priced); statTiers.Text=tostring(tiers)
end

local function renderVehicles()
    clearList(vehicleList)
    local q=vehicleSearch.Text:lower(); local status=statusFilter:GetAttribute("Value") or "ALL"; local sort=sortFilter:GetAttribute("Value") or "CLOSEST"
    local arr={}
    for _,v in ipairs(VehicleData) do
        local tierText=v.tier and tostring(v.tier) or ""
        if (v.name:lower():find(q,1,true) or tierText:find(q,1,true)) and (status=="ALL" or v.status==status) then table.insert(arr,v) end
    end
    table.sort(arr,function(a,b)
        if sort=="NAME A-Z" then return a.name<b.name end
        if sort=="HIGHEST TIER" then return (a.tier or 0)>(b.tier or 0) end
        return (a.distance or math.huge)<(b.distance or math.huge)
    end)
    for _,v in ipairs(arr) do
        vehicleRow(vehicleList,v,function(item)
            Selected=item; targetName.Text=item.name
            local pos=item.model and item.model.Parent and item.model:GetPivot().Position
            targetInfo.Text=string.format("Status: %s\nDistance: %s\nTier: %s\nPrice: %s\nSell/value: %s\nPosition: %s\n\nTarget preview only. No teleport or character movement is performed.",item.status,item.distance and (math.floor(item.distance).." studs") or "Unavailable",item.tier or "Unknown",money(item.price),money(item.sell),pos and string.format("%.1f, %.1f, %.1f",pos.X,pos.Y,pos.Z) or "Unavailable")
        end)
    end
    if #arr==0 then label(vehicleList,"No matching vehicle candidates.",8,C.muted,Enum.Font.Gotham,35) end
end

local function comparable(item)
    return item.price~=nil and item.sell~=nil
end

local function renderDeals()
    clearList(dealList)
    local q=dealSearch.Text:lower(); local tier=dealTier:GetAttribute("Value") or "ALL TIERS"; local sort=dealSort:GetAttribute("Value") or "HIGHEST PROFIT"
    local arr={}; local count=0; local bestProfit,bestMargin=nil,nil
    for _,v in ipairs(VehicleData) do
        if comparable(v) then
            count+=1
            local profit=v.sell-v.price; local margin=v.price~=0 and (profit/v.price*100) or 0
            if not bestProfit or profit>bestProfit then bestProfit=profit end
            if not bestMargin or margin>bestMargin then bestMargin=margin end
        end
        local tierOk=tier=="ALL TIERS" or (v.tier and v.tier==tonumber(tier:match("%d+")))
        if tierOk and v.name:lower():find(q,1,true) then table.insert(arr,v) end
    end
    table.sort(arr,function(a,b)
        if sort=="LOWEST PRICE" then return (a.price or math.huge)<(b.price or math.huge) end
        if sort=="CLOSEST" then return (a.distance or math.huge)<(b.distance or math.huge) end
        if sort=="HIGHEST MARGIN" then
            local am=a.price and a.sell and a.price~=0 and ((a.sell-a.price)/a.price) or -math.huge
            local bm=b.price and b.sell and b.price~=0 and ((b.sell-b.price)/b.price) or -math.huge
            return am>bm
        end
        return ((a.sell and a.price) and (a.sell-a.price) or -math.huge)>((b.sell and b.price) and (b.sell-b.price) or -math.huge)
    end)
    dealCandidates.Text=tostring(#VehicleData); dealPriced.Text=tostring(count)
    dealProfit.Text=bestProfit and money(bestProfit) or "—"; dealMargin.Text=bestMargin and (string.format("%.1f%%",bestMargin)) or "—"
    for _,v in ipairs(arr) do
        local f=card(dealList,100)
        label(f,v.name,10,C.text,Enum.Font.GothamBold,20)
        textRow(f,"Tier / distance",(v.tier and ("T"..v.tier) or "Unknown").." · "..(v.distance and math.floor(v.distance).."m" or "—"))
        textRow(f,"Observed buy price",money(v.price))
        textRow(f,"Observed sell / value",money(v.sell))
        if comparable(v) then
            local profit=v.sell-v.price; local margin=v.price~=0 and profit/v.price*100 or 0
            textRow(f,"Estimated difference",money(profit),profit>=0 and C.green or C.red)
            textRow(f,"Margin",string.format("%.2f%%",margin),profit>=0 and C.green or C.red)
        else
            textRow(f,"Comparison","Insufficient readable price attributes",C.amber)
        end
    end
    if #arr==0 then label(dealList,"No candidates match the current filters.",8,C.muted,Enum.Font.Gotham,35) end
end

local function renderGarage()
    clearList(garageList)
    local q=garageSearch.Text:lower(); local tier=garageTier:GetAttribute("Value") or "ALL TIERS"; local sort=garageSort:GetAttribute("Value") or "HIGHEST VALUE"
    local arr={}; local valued=0
    for _,v in ipairs(VehicleData) do
        if v.sell then valued+=1 end
        local tierOk=tier=="ALL TIERS" or (v.tier and v.tier==tonumber(tier:match("%d+")))
        if tierOk and v.name:lower():find(q,1,true) then table.insert(arr,v) end
    end
    table.sort(arr,function(a,b)
        if sort=="NAME A-Z" then return a.name<b.name end
        if sort=="HIGHEST TIER" then return (a.tier or 0)>(b.tier or 0) end
        return (a.sell or -math.huge)>(b.sell or -math.huge)
    end)
    garageCount.Text=tostring(#VehicleData); garageValue.Text=tostring(valued)
    garageSlots.Text="—"; garageWorth.Text="—"
    local counts={0,0,0,0,0}
    for _,v in ipairs(VehicleData) do if v.tier and v.tier>=1 and v.tier<=5 then counts[v.tier]+=1 end end
    tierSummary.Text=string.format("Tier 1: %d\nTier 2: %d\nTier 3: %d\nTier 4: %d\nTier 5: %d\n\nThese are observed Workspace models, not confirmed owned garage entries.",counts[1],counts[2],counts[3],counts[4],counts[5])
    for _,v in ipairs(arr) do
        local f=card(garageList,75)
        label(f,v.name,10,C.text,Enum.Font.GothamBold,20)
        textRow(f,"Tier / model state",(v.tier and ("T"..v.tier) or "Unknown").." · "..v.status)
        textRow(f,"Readable estimated value",money(v.sell))
        textRow(f,"Distance",v.distance and (math.floor(v.distance).." studs") or "Unavailable")
    end
    if #arr==0 then label(garageList,"No observed models match the filters.",8,C.muted,Enum.Font.Gotham,35) end
    telemetryText.Text=string.format("Last scan: %.1fs ago\nObserved models: %d\nModels with price: %d\nOwnership: not verified\nNet worth: unavailable\nServer transactions: disabled",os.clock()-LastScan,#VehicleData,valued)
end

local function renderAll()
    renderHome(); renderVehicles(); renderDeals(); renderGarage(); syncEsp()
end

vehicleSearch:GetPropertyChangedSignal("Text"):Connect(renderVehicles)
vehicleSearch.FocusLost:Connect(renderVehicles)
dealSearch:GetPropertyChangedSignal("Text"):Connect(renderDeals)
garageSearch:GetPropertyChangedSignal("Text"):Connect(renderGarage)
for _,sel in ipairs({statusFilter,sortFilter,dealTier,dealSort,garageTier,garageSort}) do
    sel:GetAttributeChangedSignal("Value"):Connect(function() renderVehicles(); renderDeals(); renderGarage() end)
end

NotifyBtn.MouseButton1Click:Connect(function()
    if not Config.notifications then return end
    local toast=make("TextLabel",{AnchorPoint=Vector2.new(.5,0),Position=UDim2.new(.5,0,0,88),Size=UDim2.new(1,-35,0,42),BackgroundColor3=C.card2,Text="ZENX · Local read-only session",TextColor3=C.text,TextSize=9,Font=Enum.Font.GothamBold,ZIndex=20},Phone)
    round(toast,10); outline(toast,C.blue,.2)
    task.delay(2.5,function() if toast then toast:Destroy() end end)
end)

local opened=false
local function setOpen(value)
    opened=value; Gui.Enabled=value
    if value then
        scan(); renderAll(); selectPage("Home")
        if Config.animations then
            Phone.Position=UDim2.fromScale(.5,.53)
            TweenService:Create(Phone,TweenInfo.new(.2,Enum.EasingStyle.Quart,Enum.EasingDirection.Out),{Position=UDim2.fromScale(.5,.5)}):Play()
        end
    end
end
Tool.Activated:Connect(function() setOpen(not opened) end)
Tool.Unequipped:Connect(function() setOpen(false) end)
CloseBtn.MouseButton1Click:Connect(function() setOpen(false) end)

-- Drag the phone by its header area.
local dragging,dragStart,startPos=false,nil,nil
Top.InputBegan:Connect(function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
        dragging=true; dragStart=input.Position; startPos=Phone.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType==Enum.UserInputType.MouseMovement or input.UserInputType==Enum.UserInputType.Touch) then
        local delta=input.Position-dragStart
        Phone.Position=UDim2.new(startPos.X.Scale,startPos.X.Offset+delta.X,startPos.Y.Scale,startPos.Y.Offset+delta.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then dragging=false end
end)

local function clockTick()
    local t=os.date("!*t")
    Clock.Text=string.format("%02d:%02d",(t.hour+8)%24,t.min)
end
clockTick()

local running=true
task.spawn(function()
    while running and Tool.Parent do
        if opened then
            scan(); renderAll()
        end
        clockTick()
        task.wait(SCAN_INTERVAL)
    end
end)

Player.CharacterAdded:Connect(function()
    task.wait(.8)
    if Tool and Tool.Parent and Tool.Parent~=Backpack then Tool.Parent=Backpack end
    setOpen(false)
end)

selectPage("Home")
print("[ZENX] Phone v2 initialized. Local-only / read-only mode.")
