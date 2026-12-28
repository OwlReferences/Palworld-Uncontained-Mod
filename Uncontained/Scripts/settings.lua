-- Reads settings.lua in the Uncontained folder (the file admins edit) and checks every value.
-- In a feature:  local settings = require("settings")   then   settings.Rarity
local log = require("log")("Settings")

local DEFAULTS = {
    SpawnMessages = true,
    Rarity = 200,
}
local CHECKS = {
    SpawnMessages = function(v) return type(v) == "boolean" end,
    Rarity = function(v) return type(v) == "number" and v >= 0 and v == math.floor(v) end,
}

local folder = debug.getinfo(1, "S").source:match("^@(.*)[/\\]Scripts[/\\]")
local settings = {}
for k, v in pairs(DEFAULTS) do settings[k] = v end

local chunk, err = loadfile(folder .. "/settings.lua", "t", {})   -- read only: the file can't run anything
local ok, file = false, nil
if chunk then ok, file = pcall(chunk) end
if not chunk or not ok or type(file) ~= "table" then
    log("settings.lua could not be read, all defaults used: " .. tostring(chunk and file or err))
else
    for k in pairs(file) do
        if DEFAULTS[k] == nil then log("settings.lua: unknown setting " .. tostring(k) .. " (ignored)") end
    end
    for k, default in pairs(DEFAULTS) do
        local v = file[k]
        if v == nil then
            log("settings.lua: " .. k .. " missing, default " .. tostring(default) .. " used")
        elseif not CHECKS[k](v) then
            log("settings.lua: " .. k .. " = " .. tostring(v) .. " is not valid, default " .. tostring(default) .. " used")
        else
            settings[k] = v
        end
    end
end
log(string.format("SpawnMessages = %s, Rarity = %d", tostring(settings.SpawnMessages), settings.Rarity))
return settings
