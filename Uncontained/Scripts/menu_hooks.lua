-- Hooks functions of the game's own menus. That only works once a menu is loaded, and the game loads many of them late.
-- So this waits for one event: the game hands you your character when you enter a world. A moment later it loads
-- the menus that aren't there yet and attaches every hook, once. Nothing is polled.
-- The event only reaches a player's own game, so a dedicated server never loads any menus.
--   require("menu_hooks")(log, { [menu's full path] = { [function] = callback } })

local waiting = {}   -- { log, menus } of each part, until the hooks are attached
local started

local function menuAt(path)
    local menu = StaticFindObject(path)
    if menu:IsValid() then return menu end
    local package, name = path:match("^(.+)%.([^.]+)$")
    return StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers")
        :GetAsset({ PackageName = FName(package), AssetName = FName(name) })
end

local function attach(log, path, functions)
    local short = path:match("[^.]+$")
    local ok, menu = pcall(menuAt, path)
    if not ok or menu == nil or not menu:IsValid() then return log("menu " .. short .. " can't be loaded: " .. (ok and "not found" or tostring(menu))) end
    for name, fn in pairs(functions) do
        local fine, err = pcall(RegisterHook, path .. ":" .. name, function(...)
            local worked, problem = pcall(fn, ...)
            if not worked then log("error in " .. short .. ":" .. name .. ": " .. tostring(problem)) end
        end)
        if not fine then log("hook " .. short .. ":" .. name .. " FAILED: " .. tostring(err)) end
    end
end

-- The hooks stay for the whole session, also in the next world, so only the first time counts.
RegisterHook("/Script/Engine.PlayerController:ClientRestart", function()
    if started then return end
    started = true
    ExecuteInGameThreadWithDelay(1, function()   -- never load inside a hook
        for _, part in ipairs(waiting) do
            for path, functions in pairs(part.menus) do attach(part.log, path, functions) end
        end
        waiting = {}
    end)
end)

return function(log, menus) waiting[#waiting + 1] = { log = log, menus = menus } end
