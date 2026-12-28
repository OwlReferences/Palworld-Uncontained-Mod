-- Spawning Uncontained pals by command, and testing wild spawns.
-- !chrome and the others: the nearest wild spawner's own pack list is set to the species' ALPHA (BOSS_
-- version) at the asked level, the spawner clears and respawns, and its packs are put back right after.
-- When the spawner hands the alpha over, it gets the passives in the next free slots (with 4 full, the
-- last one is removed first). With the world's bigger-packs setting there may be 2 alphas; both get them.
-- !wild changes how Uncontained's own wild roll behaves, so what is tested is what players get.

local CONFIG = {
    DEFAULT_LEVEL = 10,
    MAX_LEVEL = 80,           -- the game's level cap (1.0)
    CLASSES = {               -- chat command -> that class's passives, without their number
        ["!chrome"]  = "CHROME_Chrome",
        ["!faerie"]  = "FAERIE_Faerie",
        ["!murk"]    = "MURK_Murk",
        ["!vibrant"] = "VIBRANT_Vibrant",
    },
    PASSIVES_PER_CLASS = 5,   -- numbered 1 to this
}

local chat = require("qa/chat")
local log = require("log")("QA Spawn")
local try, valid = chat.try, chat.valid
local settings = require("settings")
local spawns = require("features/UncontainedSpawn")   -- Uncontained's own wild spawns
local forEachTribe, backups, restorePacks = spawns.forEachTribe, spawns.backups, spawns.restorePacks
local passiveNames, addPassives = spawns.passiveNames, spawns.addPassives
local reply = chat.replier("Spawn", log)
-- For comparing the game's names: it ignores capitals and can answer in another spelling than it was given.
local function same(a, b) return a ~= nil and b ~= nil and a:lower() == b:lower() end
local function dist2(a, b) local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z; return dx*dx + dy*dy + dz*dz end

-- Plain values only (no game objects kept between moments).
local armed = nil       -- { spawner = full name, id = "BOSS_x", passives = { names } }: waiting for that spawner to pick a pack
local passiveFor = {}   -- [spawner full name] = { id = "BOSS_x", passives = { names } }; closed when it builds a pack without it

-- ===== the spawner's own pack lists =====
-- Fields on the spawner (or its blueprint parents) that are lists of pack groups.
local function groupListFields(sp)
    local found = {}
    local cls = try(function() return sp:GetClass() end)
    local depth = 0
    while valid(cls) and depth < 8 do
        depth = depth + 1
        local cname = try(function() return cls:GetFName():ToString() end) or "?"
        pcall(function()
            cls:ForEachProperty(function(prop)
                local pname = prop:GetFName():ToString()
                local ptype = prop:GetClass():GetFName():ToString()
                local inner = ""
                if ptype == "ArrayProperty" then
                    inner = try(function() return prop:GetInner():GetStruct():GetFName():ToString() end) or ""
                elseif ptype == "StructProperty" then
                    inner = try(function() return prop:GetStruct():GetFName():ToString() end) or ""
                end
                if inner == "PalSpawnerGroupInfo" then found[#found + 1] = pname end
            end)
        end)
        cls = try(function() return cls:GetSuperStruct() end)
    end
    return found
end

local function setPacks(sp, fields, bossId, level)
    local key = sp:GetFullName()
    local saved, count = {}, 0
    for _, field in ipairs(fields) do
        local ok, err = pcall(forEachTribe, sp, field, function(gi, ti, tribe)
            saved[#saved + 1] = { field = field, gi = gi, ti = ti, id = tribe.PalId.Key:ToString(),
                lv = tribe.Level, lvMax = tribe.Level_Max, num = tribe.Num, numMax = tribe.Num_Max }
            tribe.PalId.Key = FName(bossId)
            tribe.Level, tribe.Level_Max, tribe.Num, tribe.Num_Max = level, level, 1, 1
            if tribe.PalId.Key:ToString() == bossId then count = count + 1 end
        end)
        if not ok then log("  edit " .. field .. " failed: " .. tostring(err)) end
    end
    backups[key] = saved
    return count
end

-- ===== Paldeck number -> internal ID, read from the game's own pal table (built once) =====
local paldeck = nil   -- [number] = { ids... } (plain strings)
local byLower = {}    -- [row name in small letters] = row name, every row of the game's pal table
local function buildPaldeck(ctx)
    local util = StaticFindObject("/Script/Pal.Default__PalUtility")
    local db = util:GetDatabaseCharacterParameter(ctx)
    local dtLib = StaticFindObject("/Script/Engine.Default__DataTableFunctionLibrary")
    local rows = {}
    dtLib:GetDataTableRowNames(db.MonsterParameterDataTable, rows)
    local map, count = {}, 0
    for _, r in ipairs(rows) do
        local id = try(function() return r:get():ToString() end) or try(function() return r:ToString() end)
        if id then byLower[id:lower()] = id end
        -- skip special copies (BOSS_, PREDATOR_, GYM_, RAID_ ...): all-caps prefix + underscore
        if id and not id:match("^%u[%u%d]*_") and not id:lower():match("^boss_") then
            local n = try(function() return db:GetZukanIndex(FName(id)) end)
            if n and n > 0 then
                map[n] = map[n] or {}
                table.insert(map[n], id)
                count = count + 1
            end
        end
    end
    for _, ids in pairs(map) do   -- base form first (no _Element suffix), then variants
        table.sort(ids, function(a, b)
            local va, vb = a:find("_") ~= nil, b:find("_") ~= nil
            if va ~= vb then return not va end
            return a < b
        end)
    end
    return map
end

-- "1" -> SheepBall; "5b" -> the 5B variant. Anything else is taken as an internal ID.
local function resolveSpecies(ctx, text)
    local num, suffix = text:match("^(%d+)([bB]?)$")
    if not paldeck then
        local ok, res = pcall(buildPaldeck, ctx)
        if not ok then log("paldeck build failed: " .. tostring(res)) return nil, "couldn't read the game's pal table" end
        paldeck = res
    end
    if not num then
        local id = byLower[(text:lower():gsub("^boss_", ""))]
        if not id then return nil, "no pal called " .. text .. " in the game's table (use its Paldeck number)" end
        return id
    end
    local ids = paldeck[tonumber(num)]
    if not ids then return nil, "no pal with Paldeck number " .. num end
    local id = suffix == "" and ids[1] or ids[2]
    if not id then return nil, "Paldeck " .. num .. " has no B variant" end
    return id
end

local function startSpawn(controller, species, level, passives)
    local id, why = resolveSpecies(controller, species)
    if not id then reply(controller, why) return end
    local bossId = "BOSS_" .. id
    local db = try(function() return StaticFindObject("/Script/Pal.Default__PalUtility"):GetDatabaseCharacterParameter(controller) end)
    if next(byLower) and not byLower[bossId:lower()] then
        log("  " .. bossId .. " is not in the game's pal table")
        reply(controller, id .. " has no alpha version in the game") return
    end
    if db and try(function() return db:GetIsBoss(FName(bossId)) end) == false then
        reply(controller, id .. " has no alpha version in the game") return
    end
    local pawn = try(function() return controller:K2_GetPawn() end)
    if not valid(pawn) then reply(controller, "you have no character in the world right now") return end
    local here = pawn:K2_GetActorLocation()

    -- real wild spawners (have a name, not police / raid / incident), nearest first
    local cands = {}
    for _, sp in ipairs(FindAllOf("PalNPCSpawnerBase") or {}) do
        if valid(sp) and not try(function() return sp:IsSpawnDisable() end) then
            local name = try(function() return sp:GetSpawnerName():ToString() end) or "None"
            local cls = try(function() return sp:GetClass():GetFName():ToString() end) or "?"
            local skip = name == "None" or cls:find("Police") or cls:find("Incident") or cls:find("Raid")
            local d = not skip and try(function() return dist2(sp:K2_GetActorLocation(), here) end)
            if d then cands[#cands + 1] = { sp = sp, d = d } end
        end
    end
    if #cands == 0 then reply(controller, "no wild spawner loaded near you") return end
    table.sort(cands, function(a, b) return a.d < b.d end)

    if armed then   -- an earlier command whose spawner never picked: put its packs back first
        for _, o in ipairs(FindAllOf("PalNPCSpawnerBase") or {}) do
            if try(function() return o:GetFullName() end) == armed.spawner then restorePacks(o) end
        end
        spawns.release(armed.spawner)
        armed = nil
    end
    -- the nearest one whose pack list can be edited (some spawners keep an empty list)
    local best, bestD
    for i = 1, math.min(5, #cands) do
        local sp = cands[i].sp
        local fields = groupListFields(sp)
        local n = #fields > 0 and setPacks(sp, fields, bossId, level) or 0
        if n > 0 then best, bestD = sp, cands[i].d break end
        restorePacks(sp)   -- puts back anything half-changed
    end
    if not best then reply(controller, "none of the 5 nearest spawners has a pack list I can edit; move a bit and try again") return end
    armed = { spawner = best:GetFullName(), id = bossId, passives = passives }
    spawns.claim(armed.spawner)   -- this pack belongs to the command, not to a wild variant
    log(string.format("command: %s with %s via spawner %s, %.0f m away", bossId, table.concat(passives, " + "),
        tostring(try(function() return best:GetSpawnerName():ToString() end)), math.sqrt(bestD) / 100))
    local ok, err = pcall(function() best:SpawnRequest_ByOutside(true) end)   -- true = clear its current pack first, so it always respawns
    if not ok then
        restorePacks(best)
        spawns.release(armed.spawner)
        armed = nil
        reply(controller, "spawner refused: " .. tostring(err))
        return
    end
    reply(controller, string.format("summoning %s at a spawner %.0f m away", bossId, math.sqrt(bestD) / 100))
end

-- A spawner builds a pack.
local function onCreateGroup(self, list)
    local sp = self:get()
    local name = try(function() return sp:GetFullName() end)
    if not name then return end
    local picked = try(function() return list:get()[1]:ToString() end)
    local isArmed = armed and armed.spawner == name
    if passiveFor[name] and not same(picked, passiveFor[name].id) and not isArmed then
        passiveFor[name] = nil   -- that spawner moved on to a normal pack: window closed
        spawns.release(name)
    end
    if not isArmed then return end
    if same(picked, armed.id) then
        passiveFor[name] = { id = armed.id, passives = armed.passives }
    else
        restorePacks(sp)
        passiveFor[name] = nil
        spawns.release(name)
    end
    armed = nil
end

-- A spawner hands a new pal over: our alpha gets the passives.
local function onHandOver(self, h)
    if next(passiveFor) == nil then return end
    local sp = self:get()
    local want = passiveFor[try(function() return sp:GetFullName() end) or ""]
    if not want then return end
    restorePacks(sp)   -- does nothing once restored
    local param = try(function() return h:get():TryGetIndividualParameter() end)
    local id = valid(param) and try(function() return param.SaveParameter.CharacterID:ToString() end)
    if not same(id, want.id) then return end
    local ok, res = pcall(addPassives, param, want.passives)
    if res ~= "already had it" then   -- the game reports each pal twice
        log("  " .. id .. " spawned; " .. table.concat(want.passives, " + ") .. (ok and (" given: " .. tostring(res)) or (" FAILED: " .. tostring(res))))
    end
end

for name, fn in pairs({ RequestCreateGroup = onCreateGroup, AddGroupCharacter = onHandOver }) do
    local ok, err = pcall(RegisterHook, "/Script/Pal.PalNPCSpawnerBase:" .. name, function(...)
        local ok2, err2 = pcall(fn, ...)
        if not ok2 then log(name .. " error: " .. tostring(err2)) end
    end)
    if not ok then log("hook " .. name .. " FAILED: " .. tostring(err)) end
end

local isClass = {}
for _, c in pairs(CONFIG.CLASSES) do isClass[c] = true end
local function classOf(passive) return passive:match("^(.-)%d+$") or "" end

-- REPAIR: pals that got a class passive as a hidden 5th one (ChromeSpawn 0.0.21 and older): drop
-- slot 4 so it moves up. Only touches pals with more than 4 passives that include that class.
local function repairPals(controller, passive)
    local fixed, checked = 0, 0
    for _, p in ipairs(FindAllOf("PalIndividualCharacterParameter") or {}) do
        if valid(p) then
            local names = try(function() return passiveNames(p) end) or {}
            checked = checked + 1
            local has = false
            for _, n in ipairs(names) do if classOf(n) == classOf(passive) then has = true end end
            if #names > 4 and has then
                local id = try(function() return p.SaveParameter.CharacterID:ToString() end) or "?"
                local before = table.concat(names, ", ")
                -- remove other passives from slot 4 on until only 4 remain
                local i = 4
                while #names > 4 and i <= #names do
                    if not isClass[classOf(names[i])] then
                        pcall(function() p:RemovePassiveSkill(FName(names[i])) end)
                        table.remove(names, i)
                    else
                        i = i + 1
                    end
                end
                local after = try(function() return table.concat(passiveNames(p), ", ") end) or "?"
                log("repair " .. id .. ": [" .. before .. "] -> [" .. after .. "]")
                fixed = fixed + 1
            end
        end
    end
    reply(controller, "repair: fixed " .. fixed .. " pal(s) with a hidden 5th passive (checked " .. checked .. ")")
end

-- "!chrome2+faerie5" -> { "CHROME_Chrome2", "FAERIE_Faerie5" }; no number = 1. nil = not one of our
-- commands; a second value = the part that isn't one of our passives.
local function passivesOf(cmd)
    if cmd:sub(1, 1) ~= "!" then return nil end
    local list, seen, unknown, ours = {}, {}, nil, false
    for part in cmd:sub(2):gmatch("[^+]+") do
        local word, num = part:match("^(%a+)(%d*)$")
        local class = word and CONFIG.CLASSES["!" .. word]
        local n = num == "" and 1 or tonumber(num)
        ours = ours or class ~= nil
        if not class or n < 1 or n > CONFIG.PASSIVES_PER_CLASS then unknown = unknown or part
        else
            local p = class .. math.floor(n)
            if not seen[p] then seen[p] = true; list[#list + 1] = p end
        end
    end
    if not ours then return nil end
    return list, unknown
end

-- ===== !calm: wild pals don't start fights =====
-- How a wild pal reacts to whoever it sees comes from one of these presets of the game. Each pal gets
-- its own copy when it spawns, so both the presets and the copies of the pals already there are changed.
-- What it does once it is hit stays the game's own. Lasts until the game closes.
local PRESETS = { "Boss", "Default", "Escape_to_Battle", "Kill_All", "Warlike", "Warlike_Anyway", "Warlike_WithoutPlayer", "escape", "friendly" }
local SIGHTS = { "Discover_Player", "Discover_Greater", "Discover_Equal", "Discover_Smaller" }
local calmed = nil   -- while calm: [preset] = { [sight] = the game's own value }

local function eachPreset(fn)
    for _, name in ipairs(PRESETS) do
        local class = "BP_AIResponsePreset_" .. name
        local preset = StaticFindObject("/Game/Pal/Blueprint/Controller/AIResponsePreset/" .. class .. ".Default__" .. class .. "_C")
        if valid(preset) then fn(name, preset, FindAllOf(class .. "_C") or {}) end
    end
end

local function calmCommand(controller)
    if calmed then
        local before = calmed
        calmed = nil
        eachPreset(function(name, preset, copies)
            for sight, value in pairs(before[name] or {}) do
                preset[sight] = value
                for _, copy in ipairs(copies) do copy[sight] = value end
            end
        end)
        reply(controller, "wild pals behave normally again")
        return
    end
    local ignore
    StaticFindObject("/Script/Pal.EPalAIResponseType"):ForEachName(function(key, value)
        if key:ToString():match("::Ignore$") then ignore = value end
    end)
    if not ignore then reply(controller, "couldn't find the game's Ignore reaction, nothing changed") return end
    calmed = {}
    local presets, pals = 0, 0
    eachPreset(function(name, preset, copies)
        calmed[name] = {}
        for _, sight in ipairs(SIGHTS) do
            calmed[name][sight] = preset[sight]
            preset[sight] = ignore
            for _, copy in ipairs(copies) do copy[sight] = ignore end
        end
        presets, pals = presets + 1, pals + #copies
    end)
    if presets == 0 then calmed = nil; reply(controller, "couldn't find the game's reaction presets, nothing changed") return end
    reply(controller, "wild pals leave you alone until you hit them (" .. pals .. " nearby changed); !calm again = back to normal")
end

-- ===== !wild =====
-- "40 m ahead", seen from where that player looks.
local function whereFrom(pc, spot)
    local here = pc:K2_GetPawn():K2_GetActorLocation()
    local a = (math.deg(math.atan(spot.Y - here.Y, spot.X - here.X)) - pc:GetControlRotation().Yaw) % 360
    local side = (a < 45 or a >= 315) and "ahead" or a < 135 and "to your right" or a < 225 and "behind you" or "to your left"
    return string.format("%.0f m %s", math.sqrt(dist2(spot, here)) / 100, side)
end

-- "!wild", "!wild 3", "!wild 1 all", "!wild 1 chrome2+murk", "!wild off", "!wild normal"
local function wildCommand(controller, uid, arg, mix)
    local n = tonumber(arg)
    local passives, unknown
    if n and mix ~= "" then passives, unknown = passivesOf("!" .. (mix == "all" and "chrome+faerie+murk+vibrant" or mix)) end
    if n and n >= 1 and (mix == "" or passives and not unknown and #passives <= 4) then
        spawns.test = { oneIn = math.floor(n), passives = passives, found = function(id, level, got, spot)
            local pc = chat.controllerOf(uid)
            if not valid(pc) then return end
            local ok, place = pcall(whereFrom, pc, spot)
            reply(pc, string.format("wild %s, level %d, %s, %s", id:sub(6), level, table.concat(got, " + "), ok and place or "place unknown"))
        end }
    elseif arg == "off" then spawns.test = { oneIn = 0, found = function() end }
    elseif arg == "normal" then spawns.test = nil
    elseif arg ~= "" then reply(controller, "usage: !wild, !wild 3, !wild 1 all, !wild 1 chrome+murk, !wild off or !wild normal") return end
    local ok, started = pcall(spawns.questStarted, controller)
    if not ok then log("quest check error: " .. tostring(started)) end
    local test = spawns.test
    local oneIn = test and test.oneIn or settings.Rarity
    reply(controller, string.format("wild variants: %s%s; %d packs rolled, %d variants so far; Containment Breach: %s%s",
        oneIn == 0 and "off" or ("1 pack in " .. oneIn),
        test and test.passives and (", each with " .. table.concat(test.passives, " + ")) or "", spawns.rolled, spawns.hits,
        not ok and "couldn't read it (see log)" or started and "started" or "not started yet",
        test and oneIn > 0 and " (ignored while testing)" or ""))
end

-- ===== commands =====
chat.on("!calm", calmCommand)
chat.on("!wild", function(pc, uid, arg, mix) wildCommand(pc, uid, arg:lower(), mix:lower()) end)
chat.other(function(cmd)   -- !chrome, !chrome2+faerie5 ...
    local passives, unknown = passivesOf(cmd)
    if not passives then return nil end
    return function(pc, _, species, lvl)
        if unknown then
            reply(pc, "no passive called " .. unknown .. " (use chrome, faerie, murk or vibrant with a number from 1 to " .. CONFIG.PASSIVES_PER_CLASS .. ")")
        elseif #passives > 4 then reply(pc, "a pal has 4 passive slots, you asked for " .. #passives)
        elseif species == "" then
            reply(pc, "usage: " .. cmd .. " <Paldeck number> [level], e.g. " .. cmd .. " 1 20")
        elseif species:lower() == "fix" then
            for _, p in ipairs(passives) do repairPals(pc, p) end
        else
            local level = math.max(1, math.min(CONFIG.MAX_LEVEL, math.floor(tonumber(lvl) or CONFIG.DEFAULT_LEVEL)))
            startSpawn(pc, species, level, passives)
        end
    end
end)
