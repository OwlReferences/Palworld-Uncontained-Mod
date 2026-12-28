-- The rule for a pal that has a passive of EVERY class: its body belongs to none of the four classes,
-- it gets the Uncontained look (UncontainedSkin.lua). The four skin parts and UncontainedSkin ask here.
-- Until the Uncontained materials are in the pak, such a pal keeps the look of its first class.
local log = require("log")("UncontainedSkin")
local R = {
    CLASS_PASSIVES = { "CHROME_Chrome", "FAERIE_Faerie", "MURK_Murk", "VIBRANT_Vibrant" },
    FOLDER = "/Game/Mods/UncontainedSlotFx",   -- spelled exactly as in the Unreal project
    BODY   = "MI_UncontainedInside",
    OWNER  = "UNCONTAINED",
}

local function try(f) local ok, v = pcall(f); if ok then return v end return nil end
local function valid(o) return o ~= nil and try(function() return o:IsValid() end) == true end
local function mkName(str)
    local ok, UEHelpers = pcall(require, "UEHelpers")
    if ok and UEHelpers and UEHelpers.FindOrAddFName then return UEHelpers.FindOrAddFName(str) end
    return FName(str)
end
local state = {}
function R.load(name)
    local package = R.FOLDER .. "/" .. name
    local m = try(function() return StaticFindObject(package .. "." .. name) end)
    if valid(m) then return m end
    if state[name] == "missing" then return nil end   -- not in the pak: don't search again
    local helpers = try(function() return StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers") end)
    pcall(function() helpers:GetAssetRegistry():ScanPathsSynchronous({ R.FOLDER .. "/" }, true) end)  -- own pcall (errors even when it works)
    pcall(function() m = helpers:GetAsset({ PackageName = mkName(package), AssetName = mkName(name) }) end)
    if not state[name] and not valid(m) then
        log(name .. " NOT found: not in the pak, or its folder / name doesn't match Unreal")
    end
    state[name] = valid(m) and "loaded" or "missing"
    return valid(m) and m or nil
end

-- classes = { [class] = true } of one pal
function R.applies(classes)
    for _, c in ipairs(R.CLASS_PASSIVES) do if not classes[c] then return false end end
    return R.load(R.BODY) ~= nil
end
return R
