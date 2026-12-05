--[[
    AuctionScope v1.0
    Research-only Roblox Studio diagnostic LocalScript.

    INSTALL:
      1. Open a Roblox Studio experience you own or are authorized to inspect.
      2. Place this LocalScript in StarterPlayer > StarterPlayerScripts.
      3. Run Play mode and inspect the Output window.
      4. Copy the printed AUCTIONSCOPE_REPORT blocks into a text/JSON editor.

    SCOPE / LIMITATIONS:
      - Scans only client-visible/replicated instances.
      - Does not read ModuleScript.Source or Script.Source.
      - Does not inspect ServerStorage, ServerScriptService, or server memory.
      - Does not bypass permissions, anti-cheat, or Roblox security.
      - A LocalScript cannot write arbitrary files to your computer.
      - For a place you own, use Studio's server-side tools for server-only data.

    This script records runtime metadata, not hidden reward contents.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local CONFIG = {
    SCAN_INTERVAL = 0, -- 0 = one scan; set e.g. 15 to rescan every 15 seconds
    MAX_INSTANCES = 12000,
    MAX_DESCENDANTS_PER_TARGET = 250,
    MAX_STRING_LENGTH = 240,
    INCLUDE_ALL_ATTRIBUTES = true,
    INCLUDE_VALUE_OBJECTS = true,
    INCLUDE_PROMPTS = true,
    INCLUDE_VEHICLES = true,
    PRINT_JSON_CHUNKS = true,
    JSON_CHUNK_SIZE = 3500,
}

local KEYWORDS = {
    "auction", "garage", "vault", "storage", "vehicle",
    "car", "mustang", "reward", "bid", "presentation",
}

local player = Players.LocalPlayer

local function cleanString(value)
    local s = tostring(value)
    if #s > CONFIG.MAX_STRING_LENGTH then
        s = string.sub(s, 1, CONFIG.MAX_STRING_LENGTH) .. "..."
    end
    return s
end

local function lower(value)
    return string.lower(tostring(value or ""))
end

local function matchesKeyword(value)
    local s = lower(value)
    for _, keyword in ipairs(KEYWORDS) do
        if string.find(s, keyword, 1, true) then
            return true, keyword
        end
    end
    return false, nil
end

local function safeFullName(instance)
    local ok, result = pcall(function()
        return instance:GetFullName()
    end)
    return ok and result or instance.Name
end

local function safePosition(instance)
    if instance:IsA("BasePart") then
        local p = instance.Position
        return {x = math.floor(p.X * 100) / 100,
                y = math.floor(p.Y * 100) / 100,
                z = math.floor(p.Z * 100) / 100}
    elseif instance:IsA("Model") then
        local ok, cf = pcall(function()
            return instance:GetPivot()
        end)
        if ok then
            local p = cf.Position
            return {x = math.floor(p.X * 100) / 100,
                    y = math.floor(p.Y * 100) / 100,
                    z = math.floor(p.Z * 100) / 100}
        end
    end
    return nil
end

local function getAttributes(instance)
    if not CONFIG.INCLUDE_ALL_ATTRIBUTES then
