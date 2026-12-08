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
