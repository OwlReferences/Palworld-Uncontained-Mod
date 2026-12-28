-- ResearcherSpawn 0.0.1
-- PalSchema puts the game's own NPC spawner (BP_MonoNPCSpawner) at the researcher's spot. That spawner
-- stays empty while a player's base is nearby, which would lock the quest for anyone who builds there.
-- The game has a setting on each spawner to skip that check, and this part turns it on for ours only.

local SPAWNER = "/Game/Pal/Blueprint/Spawner/BP_MonoNPCSpawner.BP_MonoNPCSpawner_C"
local CHARACTER_ID = "UNC_Researcher"

local log = require("log")("ResearcherSpawn")

-- PalSchema writes the NPC's name into the spawner right after making it, so this looks a moment later.
NotifyOnNewObject(SPAWNER, function(new)
    local path = new:GetFullName():match("%s(.+)$")
    ExecuteInGameThreadWithDelay(1, function()
        local ok, err = pcall(function()
            local spawner = StaticFindObject(path)
            if not spawner:IsValid() or spawner.CharaName:ToString() ~= CHARACTER_ID then return end
            spawner.IgnoreBaseCampCheck = true
            log("the researcher's spawner is in the world, its base check is off")
        end)
        if not ok then log("error: " .. tostring(err)) end
    end)
end)
log("0.0.1 loaded")
