-- Uncontained 0.1.0
-- Starts every part of the mod. Each part is one file in Scripts\features.
-- A part that fails to start is named in uncontained.log, and the others still run.

local FEATURES = {
    "ChromeSkin",
    "ChromeUI",
    "ColliderUnlock",
    "FaerieSkin",
    "FaerieUI",
    "IVColor",
    "MurkSkin",
    "MurkUI",
    "ResearcherSkin",
    "ResearcherSpawn",
    "UncontainedBreeding",
    "UncontainedCombinator",
    "UncontainedSkin",
    "UncontainedSpawn",
    "VibrantSkin",
    "VibrantUI",
}

local log = require("log")("Uncontained")
local MODS = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]+[/\\]Scripts[/\\]")

-- The parts used to be separate mods. One that is still in the Mods folder runs instead of the
-- copy in here, so nothing runs twice.
local function isSeparateMod(name)
    local file = io.open(MODS .. "/" .. name .. "/enabled.txt", "r")
    if file then file:close() end
    return file ~= nil
end

local started = 0
for _, name in ipairs(FEATURES) do
    if isSeparateMod(name) then
        log(name .. " skipped: there is still a separate " .. name .. " folder in the Mods folder, and that one runs")
    else
        local ok, err = pcall(require, "features/" .. name)
        if ok then started = started + 1 else log(name .. " FAILED to start: " .. tostring(err)) end
    end
end
log("0.1.0 loaded: " .. started .. " of " .. #FEATURES .. " parts started")

-- The developer's test commands are a separate download. They only start when their folder is here.
local QA = MODS .. "/UncontainedQATesting/Scripts/"
local file = io.open(QA .. "UncontainedQATesting.lua", "r")
if file then
    file:close()
    package.path = package.path .. ";" .. QA .. "?.lua"
    local ok, err = pcall(require, "UncontainedQATesting")
    if not ok then log("UncontainedQATesting FAILED to start: " .. tostring(err)) end
end
