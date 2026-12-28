-- UncontainedSpawn 0.0.17: rare Uncontained variants in ordinary wild packs
--   A wild spawner that has just chosen its pack rolls once (Rarity in settings.lua: 1 pack in that many).
--   Any player within WILD.NEAR_M of the pack who has started "Containment Breach" lets a variant spawn.
--   On a hit the spawner builds the same pack again with its own SpawnRequest_ByOutside, with one pal type
--   of it changed into a single alpha, LEVEL_ADD levels higher, with one random class passive.
--   SpawnMessages in settings.lua: "An Inverted pal has spawned nearby!" to the players near the pack.
--   The game ignores capitals in names, so names are compared without them.
-- Hooks only, nothing polled. Runs where the server runs (solo, co-op host, dedicated server).

local CONFIG = {
    MAX_LEVEL = 80,           -- the game's level cap (1.0)
    WILD = {
        LEVEL_ADD = 10,       -- levels above the pack it replaces (never above MAX_LEVEL)
        QUEST = "UNC_ContainmentBreach",   -- only near a player who has started this quest
        NEAR_M = 150,         -- "near the pack": players within this many meters of the spawner are checked
    },
    CLASSES = { "CHROME_Chrome", "FAERIE_Faerie", "MURK_Murk", "VIBRANT_Vibrant" },   -- their passives, without the number
    PASSIVES_PER_CLASS = 5,   -- numbered 1 to this
    -- passive prefix -> the class name players see
    CLASS_NAMES = { CHROME = "Chromatic", FAERIE = "Astral", MURK = "Inverted", VIBRANT = "Vibrant" },
}
-- Rarity and spawn messages come from the admin's settings.lua in the Uncontained folder.
local settings = require("settings")

local log = require("log")("UncontainedSpawn")
local function try(f) local ok, r = pcall(f); if ok then return r end end
local function valid(o) return o ~= nil and try(function() return o:IsValid() end) == true end
local function dist2(a, b) local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z; return dx*dx + dy*dy + dz*dz end

-- Plain values only (no game objects kept between moments).
local M = { rolled = 0, hits = 0 }   -- what other parts can use, see the end of this file
local wildFor = {}      -- [spawner full name] = { ids, passives, pal = full name of the pal that got it }; until its next pack
local usedSpawners = {} -- [spawner full name] = true: had a variant already, so waiting there is pointless
local claimed = {}      -- [spawner full name] = true: another part is using it, so it isn't rolled
math.randomseed(os.time())

-- ===== the spawner's own pack lists =====
-- Plain-value backups: backups[spawnerFullName] = { {field, gi, ti, id, lv, lvMax, num, numMax}, ... }
local backups = {}
local function forEachTribe(sp, field, fn)
    if field == "tempSpawnGroupInfo" then   -- one group, not a list
        local ti = 0
        sp[field].PalList:ForEach(function(_, t) ti = ti + 1; fn(1, ti, t:get()) end)
        return
    end
    local gi = 0
    sp[field]:ForEach(function(_, g)
        gi = gi + 1
        local ti = 0
        g:get().PalList:ForEach(function(_, t)
            ti = ti + 1
            fn(gi, ti, t:get())
        end)
    end)
end
local function restorePacks(sp)
    local key = try(function() return sp:GetFullName() end)
    local saved = key and backups[key]
    if not saved then return end
    backups[key] = nil
    local i = 0
    for _, b in ipairs(saved) do
        pcall(forEachTribe, sp, b.field, function(gi, ti, tribe)
            if gi == b.gi and ti == b.ti then
                tribe.PalId.Key = FName(b.id)
                tribe.Level, tribe.Level_Max, tribe.Num, tribe.Num_Max = b.lv, b.lvMax, b.num, b.numMax
                i = i + 1
            end
        end)
    end
end

-- ===== wild variants =====
-- Has this player started or finished the quest that lets the variants out?
local function questStarted(pc)
    local manager, quest = pc.PlayerState:GetQuestManager(), FName(CONFIG.WILD.QUEST)
    return manager:IsQuestOrdered(quest) or manager:IsQuestCompleted(quest)
end

-- Is any player within NEAR_M of this spot allowed to meet variants?
local function unlockedNear(spot)
    local reach = (CONFIG.WILD.NEAR_M * 100) ^ 2
    for _, pc in ipairs(FindAllOf("PalPlayerController") or {}) do
        local d = valid(pc) and try(function() return dist2(pc:K2_GetPawn():K2_GetActorLocation(), spot) end)
        if d and d <= reach and try(function() return questStarted(pc) end) then return true end
    end
    return false
end

-- ordinary pals only (no BOSS_, PREDATOR_, RAID_ ...) that have an alpha version
local function canBeVariant(db, id)
    return id ~= "None" and not id:match("^%u[%u%d]*_") and db:GetIsBoss(FName("BOSS_" .. id))
end

-- A hit: the pack the spawner just built is built again (its own SpawnRequest_ByOutside),
-- with one pal type of it changed into the alpha variant.
local function respawnAsVariant(path, name)
    local w = wildFor[name]
    local sp = StaticFindObject(path)
    if not w or not valid(sp) then wildFor[name] = nil return end
    local util = StaticFindObject("/Script/Pal.Default__PalUtility")
    local db = util:GetDatabaseCharacterParameter(sp)
    local options = {}
    forEachTribe(sp, "tempSpawnGroupInfo", function(_, ti, tribe)
        if canBeVariant(db, tribe.PalId.Key:ToString()) then options[#options + 1] = ti end
    end)
    if #options == 0 then wildFor[name] = nil return end
    local pick = options[math.random(#options)]
    local saved = {}
    forEachTribe(sp, "tempSpawnGroupInfo", function(gi, ti, tribe)
        if ti ~= pick then return end
        local id = tribe.PalId.Key:ToString()
        saved[1] = { field = "tempSpawnGroupInfo", gi = gi, ti = ti, id = id,
            lv = tribe.Level, lvMax = tribe.Level_Max, num = tribe.Num, numMax = tribe.Num_Max }
        tribe.PalId.Key = FName("BOSS_" .. id)
        tribe.Level_Max = math.min(CONFIG.MAX_LEVEL, math.max(tribe.Level, tribe.Level_Max) + CONFIG.WILD.LEVEL_ADD)
        tribe.Level = math.min(CONFIG.MAX_LEVEL, tribe.Level + CONFIG.WILD.LEVEL_ADD)
        tribe.Num, tribe.Num_Max = 1, 1
        w.ids = { [("BOSS_" .. id):lower()] = true }
        log(string.format("WILD: %s (pack Lv%d) becomes BOSS_%s Lv%d-%d with %s", id, saved[1].lv, id, tribe.Level, tribe.Level_Max, table.concat(w.passives, " + ")))
    end)
    backups[name] = saved
    local ok, err = pcall(function() sp:SpawnRequest_ByOutside(true) end)   -- true = clear the pack first
    if not ok then
        log("WILD: respawn failed: " .. tostring(err))
        restorePacks(sp)
        wildFor[name] = nil
    end
end

-- The spawner has just built a pack (its blueprint "Spawn").
local function onPackChosen(self)
    local sp = self:get()
    local name = try(function() return sp:GetFullName() end)
    if not name then return end
    if claimed[name] then return end
    local w = wildFor[name]
    if w and not w.pal then return end   -- our own respawn of a hit, still under way
    wildFor[name] = nil
    local test = M.test
    local oneIn = test and test.oneIn or settings.Rarity
    if oneIn == 0 or (usedSpawners[name] and not test) then return end
    local util = StaticFindObject("/Script/Pal.Default__PalUtility")
    if not util:IsServer(sp) then return end   -- players' own games never roll
    M.rolled = M.rolled + 1
    if math.random(oneIn) ~= 1 then return end
    if not test and not unlockedNear(sp:K2_GetActorLocation()) then return end
    local passives = test and test.passives or { CONFIG.CLASSES[math.random(#CONFIG.CLASSES)] .. math.random(CONFIG.PASSIVES_PER_CLASS) }
    wildFor[name] = { passives = passives, ids = {} }
    local path = name:match("%s(.+)$")
    -- a moment later, once the spawner has finished its own work; the spawner is looked up again then
    ExecuteInGameThreadWithDelay(1, function()
        local ok, err = pcall(respawnAsVariant, path, name)
        if not ok then log("WILD: error: " .. tostring(err)); wildFor[name] = nil end
    end)
end

-- The world's bigger-packs setting multiplies Num; a variant still comes alone.
local function onPackSize(self, ...)
    local w = wildFor[try(function() return self:get():GetFullName() end) or ""]
    if not w or not w.ids then return end
    for _, arg in ipairs({ ... }) do
        if w.ids[(try(function() return arg:get().PalId.Key:ToString() end) or ""):lower()] then return 1 end
    end
end

-- "Spawn" belongs to a blueprint, so it can only be hooked once that is loaded: the first ordinary
-- spawner that builds a pack shows it is.
local wildHooked = false
local function hookPackChosen(sp)
    local cls, depth = sp:GetClass(), 0
    while valid(cls) and depth < 8 do
        depth = depth + 1
        if cls:GetFName():ToString() == "BP_PalSpawner_Standard_C" then
            wildHooked = true
            local path = cls:GetFullName():match("%s(.+)$")
            local ok, err = pcall(RegisterHook, path .. ":Spawn", function(self)
                local ok2, err2 = pcall(onPackChosen, self)
                if not ok2 then log("wild roll error: " .. tostring(err2)) end
            end)
            if not ok then log("hook Spawn FAILED: " .. tostring(err)) end
            return
        end
        cls = cls:GetSuperStruct()
    end
end

-- ===== hooks =====
-- 1) A spawner builds a pack.
local function onCreateGroup(self)
    if not wildHooked then hookPackChosen(self:get()) end
end

-- Passive names of a pal, in slot order (plain strings).
local function passiveNames(param)
    local names = {}
    param.SaveParameter.PassiveSkillList:ForEach(function(_, e) names[#names + 1] = e:get():ToString() end)
    return names
end

-- Add the class passives in the next free slots, in the order asked. When there is no room for all
-- of them, other passives are removed first, the last one first.
local function addPassives(param, passives)
    local names = passiveNames(param)
    local wanted, has, missing = {}, {}, {}
    for _, p in ipairs(passives) do wanted[p] = true end
    for _, n in ipairs(names) do has[n] = true end
    for _, p in ipairs(passives) do if not has[p] then missing[#missing + 1] = p end end
    if #missing == 0 then return "already had it" end
    local removed = {}
    for i = #names, 1, -1 do
        if #names + #missing <= 4 then break end
        if not wanted[names[i]] then
            removed[#removed + 1] = names[i]
            param:RemovePassiveSkill(FName(names[i]))
            table.remove(names, i)
        end
    end
    for _, p in ipairs(missing) do param:AddPassiveSkill(FName(p), FName("None")) end
    return "[" .. table.concat(passiveNames(param), ", ") .. "]"
        .. (#removed > 0 and (", replacing " .. table.concat(removed, ", ")) or "")
end

-- "An Inverted pal has spawned nearby!" to every player within NEAR_M of the pack.
local function announce(spot, passives)
    local class = #passives == 1 and CONFIG.CLASS_NAMES[passives[1]:match("^(%u+)_") or ""] or "Uncontained"
    local msg = (class:match("^[AEIOU]") and "An " or "A ") .. class .. " pal has spawned nearby!"
    local reach = (CONFIG.WILD.NEAR_M * 100) ^ 2
    local util = StaticFindObject("/Script/Pal.Default__PalUtility")
    for _, pc in ipairs(FindAllOf("PalPlayerController") or {}) do
        local d = valid(pc) and try(function() return dist2(pc:K2_GetPawn():K2_GetActorLocation(), spot) end)
        if d and d <= reach then
            local ok, err = pcall(function() util:SendSystemToPlayerChat(pc, msg, { pc.PlayerState.PlayerUId }) end)
            if not ok then log("  (spawn message failed: " .. tostring(err) .. ")") end
        end
    end
end

-- A wild variant arrives. Exactly one pal per pack gets the passives.
local function onWildHandOver(sp, name, h)
    local w = wildFor[name]
    local param = h:get():TryGetIndividualParameter()
    if w.pal or not valid(param) or not w.ids[param.SaveParameter.CharacterID:ToString():lower()] then return end
    w.id = param.SaveParameter.CharacterID:ToString()
    w.pal = param:GetFullName()
    restorePacks(sp)
    local res = addPassives(param, w.passives)
    M.hits = M.hits + 1
    usedSpawners[name] = true
    log(string.format("  WILD %s Lv%d spawned: %s", w.id, param.SaveParameter.Level, res))
    if settings.SpawnMessages then announce(sp:K2_GetActorLocation(), w.passives) end
    if M.test then M.test.found(w.id, param.SaveParameter.Level, w.passives, sp:K2_GetActorLocation()) end
end

-- 2) A spawner hands a new pal over: our alpha gets the class passive.
local function onHandOver(self, h)
    if next(wildFor) == nil then return end
    local sp = self:get()
    local name = try(function() return sp:GetFullName() end)
    if name and wildFor[name] then onWildHandOver(sp, name, h) end
end

local HOOKS = {
    ["/Script/Pal.PalNPCSpawnerBase:RequestCreateGroup"] = onCreateGroup,
    ["/Script/Pal.PalNPCSpawnerBase:AddGroupCharacter"] = onHandOver,
}
for path, fn in pairs(HOOKS) do
    local ok, err = pcall(function()
        RegisterHook(path, function(...)
            local ok2, err2 = pcall(fn, ...)
            if not ok2 then log("hook error (" .. path .. "): " .. tostring(err2)) end
        end)
    end)
    if not ok then log("hook " .. path:match(":(.+)$") .. " FAILED: " .. tostring(err)) end
end
local okNum, errNum = pcall(RegisterHook, "/Script/Pal.PalNPCSpawnerBase:GetSpawnNumRandom_OneTribe", function() end, function(...)
    local ok, res = pcall(onPackSize, ...)
    if ok then return res end
    log("pack size error: " .. tostring(res))
end)
if not okNum then log("hook GetSpawnNumRandom_OneTribe FAILED: " .. tostring(errNum)) end

-- ===== for other parts =====
-- M.test stays nil in normal play. UncontainedQATesting, a separate download, sets it to
-- { oneIn, passives, found = function(id, level, passives, spot) } while it tests wild spawns.
M.forEachTribe, M.backups, M.restorePacks = forEachTribe, backups, restorePacks
M.passiveNames, M.addPassives = passiveNames, addPassives
M.questStarted = questStarted
function M.claim(name) claimed[name] = true; wildFor[name] = nil end
function M.release(name) claimed[name] = nil end
return M
