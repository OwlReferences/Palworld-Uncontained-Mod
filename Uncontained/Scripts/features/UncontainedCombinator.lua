-- UncontainedCombinator 0.0.23: the Pal Collider. The combining rules, the building, its model, and the pane in its menu.
--   The building itself (name, recipe, technology) is PalSchema\mods\Uncontained\buildings. It borrows the
--   Surgery Table: small, and it holds no pals. Your own model SM_PalCollider stands in place of the table.
--   Your pals stay in your party or Palbox the whole time.
--   In the building's menu, your widget WBP_CombinatorPane stands where the surgery normally is. Clicking a pal
--   in the list puts it in a socket, clicking it again (there or in the socket) takes it out. The sockets hold
--   the game's own pal circles. What comes out stays a surprise until the third socket fills.
--   Collide sends one request of our own to the server, through the game's request function for buildings. The server
--   (your own game in solo) checks everything again and does the combining. Normal Surgery Tables are left alone.
-- The new pal takes the first pal's place in the party or Palbox. It is what the two would have bred, straight
-- out of the egg:
--   * species: the game's own breeding rules (special recipes first, then the closest breeding power)
--   * level 1, with gender, IVs and one inherited attack rolled the way an egg rolls them
--   * passives: all different passives of both pals. 4 or fewer: it gets all of them. More: 4 random
--     ones, every passive with the same chance, normal or Uncontained. Nothing random is added.
--   * with an Uncontained passive it is an alpha (CONFIG.ALPHA_CHANCE), else the game's alpha chance
-- Order: the first pal's passives come first, so its first surviving class gets the body.
-- The second pal is only removed once the new pal is finished and checked. When anything goes wrong, the first pal gets
-- its own data back from a full copy, and both pals are still there.
-- Hooks only, nothing polled. Must be installed on the server and on every player's PC.

local CONFIG = {
    CLASS_PASSIVES = { "CHROME_Chrome", "FAERIE_Faerie", "MURK_Murk", "VIBRANT_Vibrant" },
    ALPHA_CHANCE = 1,   -- for a new pal with an Uncontained passive; same setting as UncontainedBreeding
    MAX_PASSIVES = 4,
    BUILDING = "UNC_Combinator",   -- same id as in Combinator.json
    PANE = "/Game/Mods/Combinator/WBP_CombinatorPane",   -- your widget, spelled as in Unreal
    MODEL = "/Game/Mods/Combinator/SM_PalCollider",      -- your model, spelled as in Unreal
    TITLE = "Pal Collider",
    HELP = "Destructively combine two pals into one.",
    PROMPT = "Pal Collider Menu",   -- next to the interact key when you stand at the building
    LINES_MS = 500,     -- how long the lines take to light up before the pals are combined, in milliseconds
    PANE_AREA = { Left = 556, Top = 15, Right = 614, Bottom = 644 },   -- x, y, width, height next to the pal list
}

local log = require("log")("UncontainedCombinator")

-- ===== small helpers =====
local function try(f) local ok, v = pcall(f); if ok then return v end return nil end
local function valid(o) return o ~= nil and try(function() return o:IsValid() end) == true end
local function sameGuid(a, b) return a.A == b.A and a.B == b.B and a.C == b.C and a.D == b.D end
-- The game's number for one of its named choices. Looked up by name, because an update can shift the numbers.
local numbers = {}
local function numberOf(list, name)
    local key = list .. "::" .. name
    if not numbers[key] then
        StaticFindObject("/Script/Pal." .. list):ForEachName(function(n, value) numbers[n:ToString()] = value end)
        if not numbers[key] then error("the game has no " .. key .. " any more") end
    end
    return numbers[key]
end
local function text(names) return "[" .. table.concat(names, ", ") .. "]" end

local function reply(pc, msg)
    log(msg)
    pcall(function()
        StaticFindObject("/Script/Pal.Default__PalUtility")
            :SendSystemToPlayerChat(pc, "[Pal Collider] " .. msg, { pc.PlayerState.PlayerUId })
    end)
end

local function partyOf(pc)
    local me = pc:K2_GetPawn():GetFullName()
    for _, holder in ipairs(FindAllOf("PalOtomoHolderComponentBase") or {}) do
        local pawn = valid(holder) and try(function() return holder:TryGetOwnerControlledPawn() end)
        if valid(pawn) and pawn:GetFullName() == me then return holder end
    end
end

-- The pal in a slot: the slot and the pal's data.
local function palIn(slot)
    if not valid(slot) or slot:IsEmpty() then return nil end
    local handle = slot:GetHandle()
    local param = valid(handle) and handle:TryGetIndividualParameter()
    if valid(param) then return { slot = slot, param = param } end
end

local function idOf(param) return param.SaveParameter.CharacterID:ToString() end
local function namesIn(list)
    local names = {}
    list:ForEach(function(_, e) names[#names + 1] = e:get():ToString() end)
    return names
end
-- A property's list has ForEach; a list returned by a game function is a plain Lua table.
local function numbersIn(list)
    local out = {}
    if type(list) == "table" then
        for _, e in ipairs(list) do out[#out + 1] = tonumber(e) or tonumber(e:get()) end
    else
        list:ForEach(function(_, e) out[#out + 1] = tonumber(e:get()) end)
    end
    return out
end
local function passives(param) return namesIn(param.SaveParameter.PassiveSkillList) end

-- ===== the game's breeding tables (read once, kept as plain values) =====
local tables
local function readTables(ctx)
    if tables then return tables end
    local util = StaticFindObject("/Script/Pal.Default__PalUtility")
    local db = util:GetDatabaseCharacterParameter(ctx)
    local rampaging = numberOf("EPalBattleBGMType", "Predator")   -- rampaging pals are not real alphas
    local t = { pals = {}, order = {}, recipes = {}, recipeChild = {}, canInherit = {} }
    db.MonsterParameterDataTable:ForEachRow(function(id, r)
        t.pals[id] = { tribe = r.Tribe, rank = r.CombiRank, priority = r.CombiDuplicatePriority,
            ignore = r.IgnoreCombi, boss = r.IsBoss, male = r.MaleProbability, number = r.ZukanIndex,
            alpha = r.IsBoss and not r.IsTowerBoss and not r.IsRaidBoss and r.BattleBGM ~= rampaging }
        t.order[#t.order + 1] = id
    end)
    db.PalCombiUniqueDataTable:ForEachRow(function(_, r)
        local child = r.ChildCharacterID:ToString()
        t.recipes[#t.recipes + 1] = { a = r.ParentTribeA, ga = r.ParentGenderA, b = r.ParentTribeB, gb = r.ParentGenderB, child = child }
        t.recipeChild[child] = true
    end)
    util:GetWazaDatabase(ctx).WazaDataTable:ForEachRow(function(_, r)
        if not r.IgnoreRandomInherit then t.canInherit[r.WazaType] = true end
    end)
    if #t.order == 0 or #t.recipes == 0 then error("the breeding tables are empty") end
    tables = t
    return t
end

-- ===== the rules (plain values only) =====
local isClass = {}
for _, c in ipairs(CONFIG.CLASS_PASSIVES) do isClass[c] = true end
local function ours(name) return isClass[name:match("^(.-)%d+$") or ""] == true end

-- The species two pals breed, as the game picks it.
local function childOf(t, idA, genderA, idB, genderB)
    local a, b = t.pals[idA], t.pals[idB]
    local function fits(tribe, gender, pal, palGender)
        return tribe == pal.tribe and (gender == 0 or gender == palGender)
    end
    for _, r in ipairs(t.recipes) do
        if (fits(r.a, r.ga, a, genderA) and fits(r.b, r.gb, b, genderB))
            or (fits(r.a, r.ga, b, genderB) and fits(r.b, r.gb, a, genderA)) then
            return r.child, "special recipe"
        end
    end
    local target = (a.rank + b.rank + 1) // 2
    local best, bestDistance, bestPriority
    for _, id in ipairs(t.order) do
        local p = t.pals[id]
        if not p.boss and not p.ignore and not t.recipeChild[id] then
            local d = math.abs(p.rank - target)
            if not best or d < bestDistance or (d == bestDistance and p.priority > bestPriority) then
                best, bestDistance, bestPriority = id, d, p.priority
            end
        end
    end
    return best, "breeding power " .. target
end

local function union(listA, listB, keep)
    local all, seen = {}, {}
    for _, list in ipairs({ listA, listB }) do
        for _, v in ipairs(list) do
            if not seen[v] and (not keep or keep(v)) then seen[v] = true; all[#all + 1] = v end
        end
    end
    return all
end

-- Drops random ones until 4 are left: every passive has the same chance. The order stays.
local function pickPassives(pool)
    local list = { table.unpack(pool) }
    while #list > CONFIG.MAX_PASSIVES do table.remove(list, math.random(#list)) end
    return list
end

-- The three IVs, rolled like an egg's. a and b = { HP, Attack, Defense } of the two pals.
local function pickIVs(a, b, weights)
    local total = 0
    for _, w in ipairs(weights) do total = total + w end
    local r, group = math.random() * total, #weights
    for i, w in ipairs(weights) do
        r = r - w
        if r < 0 then group = i break end
    end
    local branch, inherit = math.random(3), { true, true, true }
    if group == 1 then
        inherit = { branch == 1, branch == 2, branch == 3 }
    elseif group == 2 then
        if branch == 2 then inherit[2] = false elseif branch == 3 then inherit[3] = false end
    end
    local out = {}
    for i = 1, 3 do
        out[i] = inherit[i] and (math.random(2) == 1 and a[i] or b[i]) or math.random(0, 100)
    end
    return out
end

-- ===== the building =====
local MODEL = "PalMapObjectOperatingTableModel"
local function isCombinator(model)
    return valid(model) and model:GetClass():GetFName():ToString() == MODEL
        and model:TryGetMapObjectId():ToString() == CONFIG.BUILDING
end

-- Something from your own pak, loaded the first time it is needed. Never call this straight from a hook:
-- loading while the game is in the middle of something can freeze it.
local missing = {}
local function ownAsset(package, name)
    local full = package .. "." .. name
    local asset = StaticFindObject(full)
    if valid(asset) then return asset end
    local helpers = StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers")
    pcall(function() helpers:GetAssetRegistry():ScanPathsSynchronous({ package:match("^(.+/)") }, true) end)
    pcall(function() asset = helpers:GetAsset({ PackageName = FName(package), AssetName = FName(name) }) end)
    if valid(asset) then return asset end
    if not missing[full] then
        missing[full] = true
        log("not found: " .. full .. " (is the pak in ~mods, and the name spelled the same in Unreal?)")
    end
end

local function ourModel() return ownAsset(CONFIG.MODEL, CONFIG.MODEL:match("([^/]+)$")) end
local function isOurs(actor) return actor.BuildObjectId:ToString() == CONFIG.BUILDING end

-- The game remembers which materials a building normally wears, and puts them back after painting it blue, orange or red.
-- It remembered the Surgery Table's, so those are replaced by your model's. True when the game had something remembered.
local function remember(actor, comp, materials)
    local memory = actor.VisualCtrl
    if not memory.NormalMaterialMapCache:Contains(comp) then return false end
    local normal = memory.NormalMaterialMapCache:Find(comp):get().Materials
    local before = #normal > 0 and normal[1] or nil
    for i, material in ipairs(materials) do normal[i] = material end
    -- Its second list holds changeable copies. Only copies of the Surgery Table's material are replaced, never a guide.
    if valid(before) and memory.MaterialInstanceDynamicMapCache:Contains(comp) then
        local copies = memory.MaterialInstanceDynamicMapCache:Find(comp):get().Materials
        local copy = #copies > 0 and copies[1] or nil
        if valid(copy) and valid(copy.Parent) and copy.Parent:GetAddress() == before:GetAddress() then
            local library = StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary")
            for i, material in ipairs(materials) do
                copies[i] = library:CreateDynamicMaterialInstance(actor, material, FName("None"), 0)
            end
        end
    end
    return true
end

-- The Surgery Table's own mesh takes your model's shape and materials. The game keeps painting that mesh itself:
-- while placing, while it is being built, when it is finished, and when you point at it to dismantle it.
local MOVABLE = 2
local function dress(actor)
    local comp, mesh = actor.StaticMesh, ourModel()
    if not mesh or (valid(comp.StaticMesh) and comp.StaticMesh:GetAddress() == mesh:GetAddress()) then return end
    comp:SetMobility(MOVABLE)   -- a fixed mesh can't change its shape
    comp:SetStaticMesh(mesh)
    local materials = {}
    for i = 1, comp:GetNumMaterials() do materials[i] = mesh:GetMaterial(i - 1) end
    local ok, known = pcall(remember, actor, comp, materials)
    local guide = actor.CurrentState == numberOf("EPalBuildObjectState", "Simulation") and "placing a Pal Collider"
        or actor.CurrentState == numberOf("EPalBuildObjectState", "Building") and "a Pal Collider is being built"
    for i, material in ipairs(materials) do
        -- Painted by the game right now: the Surgery Table has one material, so its paint also goes on your other ones.
        if not guide then comp:SetMaterial(i - 1, material) elseif i > 1 then comp:SetMaterial(i - 1, comp:GetMaterial(0)) end
    end
    if not ok then log("model: the normal materials FAILED: " .. tostring(known)) end
end

-- Changes a building's look a moment later, never inside the game's own call.
local function dressLater(actor)
    ExecuteInGameThreadWithDelay(1, function()
        if not valid(actor) then return end
        local ok, err = pcall(function() if isOurs(actor) then dress(actor) end end)
        if not ok then log("model error: " .. tostring(err)) end
    end)
end

-- ===== doing it (on the server) =====
-- A pal's own number, the same on the server and on every player's game.
local function keyOf(pal)
    local g = pal.param.IndividualId.InstanceId
    return string.format("%08x%08x%08x%08x", g.A & 0xFFFFFFFF, g.B & 0xFFFFFFFF, g.C & 0xFFFFFFFF, g.D & 0xFFFFFFFF)
end

-- The pal in a place of the player's own party or Palbox. Nobody else's pals are ever looked at.
local function ownPal(pc, inParty, index)
    local container
    if inParty then
        local party = partyOf(pc)
        container = party and party.CharacterContainer
    else
        container = pc.PlayerState:GetPalStorage().TargetContainer
    end
    if valid(container) and index < container:Num() then return palIn(container:Get(index)) end
end

-- Empties a pal's place. True only when the place is really empty afterwards.
local function remove(pc, slot)
    local ok, err = pcall(function()
        pc.Transmitter:GetCharacterContainer():RequestEmptySlot_ToServer_Rep(slot:GetSlotId())
    end)
    local empty = try(function() return slot:IsEmpty() end) == true
    if not ok or not empty then log("remove: " .. (ok and "called" or "error " .. tostring(err)) .. ", place empty: " .. tostring(empty)) end
    return empty
end

-- Everything about a pal that combining changes, as one line of text.
local function describe(save)
    local out = { save.CharacterID:ToString(), save.NickName:ToString(), save.SkinName:ToString(), text(namesIn(save.PassiveSkillList)) }
    for _, f in ipairs({ "Gender", "Level", "Exp", "Rank", "RankUpExp", "Rank_HP", "Rank_Attack", "Rank_Defence", "Rank_CraftSpeed",
        "Talent_HP", "Talent_Melee", "Talent_Shot", "Talent_Defense", "FriendshipPoint", "IsRarePal", "bIsAwakening" }) do
        out[#out + 1] = f .. " " .. tostring(save[f])
    end
    for _, f in ipairs({ "EquipWaza", "MasteredWaza" }) do out[#out + 1] = f .. " " .. text(numbersIn(save[f])) end
    for _, f in ipairs({ "GotStatusPointList", "GotExStatusPointList", "GotWorkSuitabilityAddRankList", "WorkSuitabilityOverflowGrantedRankList" }) do
        out[#out + 1] = f .. " " .. #save[f]
    end
    return table.concat(out, ", ")
end

-- A full copy of a pal's data, in the object the game itself uses to carry a pal's data around.
-- It is only used within the same moment, so the game can clean it up afterwards.
local function copyOf(param)
    local copy = StaticConstructObject(StaticFindObject("/Script/Pal.PalIndividualCharacterSaveParameterObject"), StaticFindObject("/Engine/Transient"))
    if not valid(copy) then error("the game didn't make the object for the copy") end
    copy.SaveParameter = param.SaveParameter
    if describe(copy.SaveParameter) ~= describe(param.SaveParameter) then error("the copy differs from the pal") end
    return copy
end

local function applySpecies(ctx, param)
    StaticFindObject("/Script/Pal.Default__PalUtility"):GetDatabaseCharacterParameter(ctx):UpdateApplyDatabaseToIndividualParameter(param)
end

-- Through the game's own functions: this is what tells the skin mods to look at the pal again.
local function setPassives(param, names)
    for _, n in ipairs(passives(param)) do param:RemovePassiveSkill(FName(n)) end
    for _, n in ipairs(names) do param:AddPassiveSkill(FName(n), FName("None")) end
end

-- Gives a pal its own data back. True only when it is really the same pal again.
local function undo(ctx, param, copy)
    local function step(name, fn)
        local ok, err = pcall(fn)
        if not ok then log("  undo: " .. name .. " FAILED: " .. tostring(err)) end
    end
    local function giveBack() param.SaveParameter = copy.SaveParameter end
    step("data", giveBack)
    step("species stats", function() applySpecies(ctx, param) end)
    step("passives", function() setPassives(param, namesIn(copy.SaveParameter.PassiveSkillList)) end)
    step("data again", giveBack)   -- the two steps before may have changed some of it
    return try(function() return describe(param.SaveParameter) == describe(copy.SaveParameter) end) == true
end

-- Turns the first pal into a freshly hatched one. Stops at the first step the game refuses, and names it.
local function rebirth(ctx, param, new)
    local save = param.SaveParameter
    local function step(name, fn)
        local ok, err = pcall(fn)
        if not ok then error(name .. " FAILED: " .. tostring(err), 0) end
    end
    -- Reads every change back right away, because the game can ignore one without an error.
    local function set(field, value)
        step(field, function()
            save[field] = value
            local now = save[field]
            if type(value) == "string" then now = now:ToString() end
            if now ~= value then error("it stayed " .. tostring(now)) end
        end)
    end
    step("CharacterID", function() save.CharacterID = FName(new.id) end)
    set("Gender", new.gender)
    for _, f in ipairs({ "Level", "Rank" }) do set(f, 1) end
    for _, f in ipairs({ "Exp", "RankUpExp", "Rank_HP", "Rank_Attack", "Rank_Defence", "Rank_CraftSpeed",
        "FriendshipPoint", "FriendshipOtomoSec", "FriendshipActiveOtomoSec", "FriendshipBasecampSec", "ArenaRankPoint" }) do
        set(f, 0)
    end
    for _, f in ipairs({ "IsRarePal", "bIsAwakening" }) do set(f, false) end
    for _, f in ipairs({ "NickName", "FilteredNickName" }) do set(f, "") end
    step("SkinName", function() save.SkinName = FName("None") end)
    set("Talent_HP", new.ivs[1])
    set("Talent_Melee", new.ivs[2])
    set("Talent_Shot", new.ivs[2])
    set("Talent_Defense", new.ivs[3])
    for _, f in ipairs({ "GotStatusPointList", "GotExStatusPointList", "GotWorkSuitabilityAddRankList", "WorkSuitabilityOverflowGrantedRankList", "MasteredWaza" }) do
        step(f, function()
            save[f]:Empty()
            if #save[f] > 0 then error("it isn't empty") end
        end)
    end
    step("attacks", function()
        param:ClearEquipWaza()
        if new.attack then save.MasteredWaza[1] = new.attack; param:AddEquipWaza(new.attack) end
        for _, w in ipairs(numbersIn(param:GetEquipableWaza())) do
            if #save.EquipWaza >= 3 then break end
            if w ~= new.attack then param:AddEquipWaza(w) end
        end
    end)
    step("species stats", function() applySpecies(ctx, param) end)
    step("passives", function() setPassives(param, new.passives) end)
    step("health", function() param:FullRecoveryHP() end)
end

-- The finished pal: is everything that makes it this pal still right after the game's own functions ran?
local function check(param, new)
    local save = param.SaveParameter
    local function same(name, is, should)
        is, should = tostring(is), tostring(should)
        if is:lower() ~= should:lower() then error(name .. " is " .. is .. " instead of " .. should, 0) end
    end
    local function sorted(names)
        local list = { table.unpack(names) }
        table.sort(list, function(a, b) return a:lower() < b:lower() end)
        return text(list)
    end
    same("the species", save.CharacterID:ToString(), new.id)
    same("the gender", save.Gender, new.gender)
    same("the skin", save.SkinName:ToString(), "None")
    same("the level", save.Level, 1)
    same("the rank", save.Rank, 1)
    same("the HP IV", save.Talent_HP, new.ivs[1])
    same("the attack IV", save.Talent_Shot, new.ivs[2])
    same("the defense IV", save.Talent_Defense, new.ivs[3])
    same("the passive list", sorted(passives(param)), sorted(new.passives))
    if new.attack and not text(numbersIn(save.EquipWaza)):find("%f[%d]" .. new.attack .. "%f[%D]") then
        log("the new pal didn't get the inherited attack " .. new.attack)   -- no reason to give up on the pal
    end
end

-- What two pals would become, or nil and why they can't be combined. Changes nothing.
local function plan(pc, pals)
    local party = partyOf(pc)
    local out = party and party:TryGetSpawnedOtomoHandle()
    local outParam = valid(out) and out:TryGetIndividualParameter()
    local outKey = valid(outParam) and keyOf({ param = outParam })
    for _, pal in ipairs(pals) do
        if pal.param.SaveParameter.IsFavoritePal then return nil, "Favorites can't be used" end
        if outKey == keyOf(pal) then return nil, "Recall your pal first" end
    end
    local one, two = pals[1].param, pals[2].param
    local t = readTables(pc)
    local idA, idB = idOf(one), idOf(two)
    if not (t.pals[idA] and t.pals[idB]) then return nil, "Only pals can be combined" end
    local child, why = childOf(t, idA, one.SaveParameter.Gender, idB, two.SaveParameter.Gender)
    if not (child and t.pals[child]) then return nil, "These two can't be combined" end
    return { t = t, idA = idA, idB = idB, child = child, why = why, pool = union(passives(one), passives(two)) }
end

local damaged   -- a pal couldn't be given its data back: nothing more is combined until the game restarts
local function combine(pc, pals)
    if damaged then return reply(pc, "Something went wrong earlier. Restart the game first") end
    local one, two = pals[1], pals[2]
    local p, problem = plan(pc, pals)
    if not p then return reply(pc, problem) end
    local t, idA, idB, child, why, pool = p.t, p.idA, p.idB, p.child, p.why, p.pool
    local saveA, saveB = one.param.SaveParameter, two.param.SaveParameter

    -- Everything is decided before anything changes.
    local settings = StaticFindObject("/Script/Pal.Default__PalUtility"):GetGameSetting(pc)
    local weights = try(function() return numbersIn(settings.Combi_TalentInheritNum) end)
    if not weights or #weights ~= 3 then weights = { 3, 2, 1 } end
    local new = { passives = pickPassives(pool) }
    new.gender = numberOf("EPalGenderType", math.random(100) <= t.pals[child].male and "Male" or "Female")
    new.ivs = pickIVs({ saveA.Talent_HP, saveA.Talent_Shot, saveA.Talent_Defense },
        { saveB.Talent_HP, saveB.Talent_Shot, saveB.Talent_Defense }, weights)
    local attacks = union(numbersIn(saveA.EquipWaza), numbersIn(saveB.EquipWaza), function(w) return t.canInherit[w] end)
    new.attack = #attacks > 0 and attacks[math.random(#attacks)] or nil
    local special = false
    for _, n in ipairs(new.passives) do special = special or ours(n) end
    local alphaChance = special and CONFIG.ALPHA_CHANCE or try(function() return settings.Combi_BossPalRate end) or 0
    local boss = t.pals["BOSS_" .. child]
    new.id = boss and boss.alpha and math.random() < alphaChance and "BOSS_" .. child or child

    log("combine " .. idA .. " " .. text(passives(one.param)) .. " + " .. idB .. " " .. text(passives(two.param))
        .. " -> " .. new.id .. " (" .. why .. ") " .. text(new.passives) .. ", IVs " .. table.concat(new.ivs, "/")
        .. ", gender " .. new.gender .. ", attack " .. tostring(new.attack))
    local copied, copy = pcall(copyOf, one.param)
    if not copied then
        log("copying the first pal FAILED: " .. tostring(copy))
        return reply(pc, "Something went wrong, so nothing was combined. You still have both pals")
    end
    -- The second pal goes last, once the new pal is known to be right.
    local ok, err = pcall(function()
        rebirth(pc, one.param, new)
        check(one.param, new)
        if not remove(pc, two.slot) then error("the game didn't let go of the second pal", 0) end
    end)
    if ok then return log("new pal: " .. idOf(one.param) .. " " .. text(passives(one.param))) end
    log("combining stopped: " .. tostring(err))
    if undo(pc, one.param, copy) then
        return reply(pc, "Something went wrong, so nothing was combined. You still have both pals")
    end
    damaged = true
    reply(pc, "Something went wrong, and the first pal couldn't be fully restored. Quit without saving if you can")
end

-- ===== the request to the server =====
-- The game's own request function for buildings: which building, what is asked, and one number. The number holds the two
-- places (for each: party or Palbox, and which slot) and a check number made from the two pals.
local REQUEST = "/Script/Pal.PalNetworkMapObjectComponent:RequestConcreteModel_Server_int32"
local ASK = "UNC_Collide"
local SLOTS, CHECKS = 1024, 512   -- the Palbox has 960 slots; everything together fits the game's 32-bit number
local function checkOf(pals)
    local sum = 0
    for char in (keyOf(pals[1]) .. keyOf(pals[2])):gmatch(".") do sum = (sum * 31 + char:byte()) % 1000003 end
    return sum % CHECKS
end
local function send(menu, pals)
    local pc = menu:GetOwningPlayer()
    local party = partyOf(pc)
    local number = checkOf(pals)
    for _, pal in ipairs(pals) do
        local index = pal.slot:GetSlotIndex()
        if index >= SLOTS then error("this Palbox has more slots than the request can hold") end
        local own = party and index < party.CharacterContainer:Num() and party.CharacterContainer:Get(index)
        local inParty = valid(own) and own:GetAddress() == pal.slot:GetAddress()
        number = number * SLOTS * 2 + index * 2 + (inParty and 1 or 0)
    end
    local id = menu.OperatingTableModel:GetInstanceId()
    pc.Transmitter:GetMapObject():RequestConcreteModel_Server_int32({ A = id.A, B = id.B, C = id.C, D = id.D }, FName(ASK), number)
end
local function placeIn(number) return { inParty = number % 2 == 1, index = number // 2 % SLOTS } end
local function readRequest(number)
    local one = SLOTS * 2
    if number < 0 then return nil end
    return { check = number // one // one, places = { placeIn(number // one % one), placeIn(number % one) } }
end

local function colliderWith(id)
    for _, model in ipairs(FindAllOf(MODEL) or {}) do
        if isCombinator(model) and sameGuid(model:GetInstanceId(), id) then return model end
    end
end

-- Never trusts the player's game: the building must be their guild's, and both pals must be their own.
local function answer(pc, id, request)
    local model = colliderWith(id)
    if not model then return log("request for a building that isn't a Pal Collider") end
    local util = StaticFindObject("/Script/Pal.Default__PalUtility")
    local guild = util:GetGuildByPlayerUId(pc, pc.PlayerState.PlayerUId)
    if not valid(guild) or not sameGuid(guild:GetId(), model:GetActor():GetGroupIdBelongTo()) then
        return reply(pc, "This Pal Collider isn't your guild's")
    end
    local pals = {}
    for i, place in ipairs(request.places) do pals[i] = ownPal(pc, place.inParty, place.index) end
    if not (pals[1] and pals[2]) or checkOf(pals) ~= request.check then
        return reply(pc, "The pals moved, so nothing was combined")
    end
    if keyOf(pals[1]) == keyOf(pals[2]) then return log("request with the same pal twice") end
    combine(pc, pals)
end

-- ===== the pane in the building's menu (your widget) =====
local MENU = "WBP_OperatingTable_C"
local MENU_PATH = "/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/OperatingTable/WBP_OperatingTable." .. MENU
local PANE_NAME = CONFIG.PANE:match("([^/]+)$") .. "_C"
local CIRCLE = "/Game/Pal/Blueprint/UI/Thumbnails/Character/WBP_PalCommonCharacterSlotButton.WBP_PalCommonCharacterSlotButton_C"
local VISIBLE, COLLAPSED, HIDDEN, NOT_CLICKABLE = 0, 1, 2, 3

local function classNameOf(o) return o:GetClass():GetFName():ToString() end
local function paneClass() return ownAsset(CONFIG.PANE, PANE_NAME) end

local function paneAt(canvas)
    for i = 0, canvas:GetChildrenCount() - 1 do
        local c = canvas:GetChildAt(i)
        if valid(c) and classNameOf(c) == PANE_NAME then return c end
    end
end

local onPress
local pressHooked   -- address of the pane class whose button is hooked; a class loaded again needs a new hook
-- The game's own texts in the menu: its title and its help line.
local function textOf(menu, name)
    return StaticFindObject(menu.WidgetTree:GetFullName():match("%s(.+)$") .. "." .. name)
end
local gameTexts = {}   -- [name] = what the game wrote there
local function setTexts(menu, texts)
    for name, value in pairs(texts) do
        local ok, err = pcall(function()
            local block = textOf(menu, name)
            local now = block:GetText():ToString()
            if now == value then return end
            if now ~= CONFIG.TITLE and now ~= CONFIG.HELP then gameTexts[name] = now end
            block:SetText(FText(value))
        end)
        if not ok then log("menu: can't change " .. name .. ": " .. tostring(err)) end
    end
end

-- The surgery part of the menu: its tabs and their page. The game shows it again on every click, so it is hidden again right after.
local gameLook   -- whether the game showed the two before the pane came
local function hideSurgery(menu)
    menu.HorizontalBox_Tab:SetVisibility(COLLAPSED)
    menu.WBP_OperatingTable_TabPage:SetVisibility(COLLAPSED)
end

-- Puts the pane next to the pal list.
local function paneIn(menu)
    local canvas = menu.HorizontalBox_Tab:GetParent()
    local pane = paneAt(canvas)
    if not pane then
        local cls = paneClass()
        if not cls then return end
        pane = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(menu, cls, menu:GetOwningPlayer())
        if not valid(pane) then return log("the game didn't create the pane") end
        -- The texts use the font of the menu's title. Set before the pane is first drawn.
        local title = textOf(menu, "Text_Head")
        gameLook = { menu.HorizontalBox_Tab:GetVisibility(), menu.WBP_OperatingTable_TabPage:GetVisibility() }
        for _, name in ipairs({ "Txt_Button", "Txt_Warning", "Txt_Lore" }) do
            local ok, err = pcall(function()
                pane[name].Font.FontObject = title.Font.FontObject
                pane[name].Font.TypefaceFontName = title.Font.TypefaceFontName
            end)
            if not ok then log("pane: " .. name .. " keeps its own font: " .. tostring(err)) end
        end
        -- This menu has its own help line, so the pane's is not needed here.
        for _, name in ipairs({ "Img_Help", "Txt_Help" }) do pcall(function() pane[name]:SetVisibility(HIDDEN) end) end
        local place = canvas:AddChildToCanvas(pane)
        place:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 0, Y = 0 } })
        place:SetOffsets(CONFIG.PANE_AREA)
        local address = tostring(cls:GetAddress())
        if pressHooked ~= address then
            RegisterHook(CONFIG.PANE .. "." .. PANE_NAME .. ":CombinePressed", function() onPress() end)
            pressHooked = address
        end
    end
    pane:SetVisibility(VISIBLE)
    hideSurgery(menu)
    setTexts(menu, { Text_Head = CONFIG.TITLE, Text_Info = CONFIG.HELP })
    return pane
end

-- The game can reuse a menu for a normal Surgery Table: that one gets everything back.
local function giveBack(menu)
    local pane = paneAt(menu.HorizontalBox_Tab:GetParent())
    if not pane or pane:GetVisibility() == COLLAPSED then return end
    pane:SetVisibility(COLLAPSED)
    menu.HorizontalBox_Tab:SetVisibility(gameLook[1])
    menu.WBP_OperatingTable_TabPage:SetVisibility(gameLook[2])
    setTexts(menu, gameTexts)
end

-- What this player has in the three sockets: { slot, key }. A pal that left its place is dropped.
local picked, result = {}, nil
local charging   -- the lines are lighting up, or the server is working
local waiting    -- what was sent to the server: { before = the first pal's old look, looks = how often it was checked }
local function still(pick)
    local pal = pick and palIn(pick.slot)
    return pal and keyOf(pal) == pick.key and pal or nil
end
local function lookOf(pal)
    local s = pal.param.SaveParameter
    return table.concat({ idOf(pal.param), s.Level, s.Gender, s.Talent_HP, s.Talent_Shot, s.Talent_Defense, text(passives(pal.param)) }, " ")
end

-- The game's own circle in a socket. Each pal gets a new circle, so no old one can jump back in. Its clicks
-- and hovers go through the menu's own list, so the menu treats it like any circle there.
local shown = {}   -- [socket] = the pal its circle was made for
local function show(menu, pane, socket, pick, pal)
    local ok, err = pcall(function()
        local box = pane[socket]
        local want = pal and pick.key .. " " .. lookOf(pal) or nil
        if shown[socket] == want and (box:GetChildrenCount() > 0) == (want ~= nil) then return end
        box:ClearChildren()
        shown[socket] = want
        if not want then return end
        local circle = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(menu, StaticFindObject(CIRCLE), menu:GetOwningPlayer())
        box:AddChild(circle)
        menu.WBP_BoxPalList_Party.WBP_BoxPalList.WBP_BoxPalListBase.WBP_BoxPalScrollList:BindButtonEvents(circle)
        circle:Setup(pick.slot)
    end)
    if not ok then log("pane: can't fill " .. socket .. " (exact name, a Scale Box, and Is Variable ticked?): " .. tostring(err)) end
end

-- Plays one of the widget's animations. Without it everything still works, only less pretty.
local function play(pane, name)
    local ok, err = pcall(function() pane:PlayAnimation(pane[name], 0, 1, 0, 1, false) end)
    if not ok then log("pane: can't play " .. name .. " (exact name?): " .. tostring(err)) end
end

-- The new pal kept its place, so the list doesn't redraw its circle by itself.
local function redraw(menu, pick)
    local ok, err = pcall(function()
        local list, out = menu.WBP_BoxPalList_Party, {}
        local circles = {}
        list.PartySlots:ForEach(function(_, e) circles[#circles + 1] = e:get() end)
        list.WBP_BoxPalList:FindWidgetBySlot(pick.slot, out)
        for _, circle in pairs(out) do circles[#circles + 1] = circle end
        for _, circle in ipairs(circles) do
            local target = {}
            if valid(circle) then circle:GetTargetSlot(target) end
            for _, slot in pairs(target) do
                if valid(slot) and slot:GetAddress() == pick.slot:GetAddress() then circle:Setup(pick.slot) end
            end
        end
    end)
    if not ok then log("menu: can't redraw the new pal in the list: " .. tostring(err)) end
end

-- Looks whether the server has done it: the second pal is gone and the first one is a new pal.
local function checkAnswer(menu)
    local pal = still(picked[1])
    if pal and not still(picked[2]) and lookOf(pal) ~= waiting.before then
        result, picked, charging, waiting = picked[1], {}, false, nil
        redraw(menu, result)
        return true
    end
    waiting.looks = waiting.looks + 1
    if waiting.looks > 4 then
        log("no new pal arrived")
        charging, waiting = false, nil
    end
end

local function fill(menu)
    local pane = paneIn(menu)
    if not pane then return end
    local arrived = waiting and checkAnswer(menu)
    if not charging then
        for i = 1, 2 do if not still(picked[i]) then picked[i] = nil end end
        if not still(result) then result = nil end
    end
    local one, two, new = still(picked[1]), still(picked[2]), still(result)
    show(menu, pane, "Box_PalA", picked[1], one)
    show(menu, pane, "Box_PalB", picked[2], two)
    show(menu, pane, "Box_Result", result, new)
    if arrived then play(pane, "Anm_Result") end
    local text, ready = "Choose two pals", false
    if charging then
        text = "Colliding..."
    elseif one and two then
        local p, problem = plan(menu:GetOwningPlayer(), { one, two })
        ready, text = p ~= nil, p and "Collide" or problem
    end
    local ok = pcall(function()
        pane.Txt_Button:SetText(FText(text))
        pane.Btn_Combine:SetIsEnabled(ready)
    end)
    if not ok then log("pane: can't use Txt_Button or Btn_Combine (exact name, and Is Variable ticked?)") end
    -- The warning that both pals are consumed shows exactly while the button can be pressed.
    ok = pcall(function() pane.Txt_Warning:SetVisibility(ready and NOT_CLICKABLE or HIDDEN) end)
    if not ok then log("pane: can't use Txt_Warning (exact name, and Is Variable ticked?)") end
end

-- Every open Surgery Table or Pal Collider menu on this PC. Menus are looked up fresh each time, never kept.
local function eachMenu(fn)
    for _, menu in ipairs(FindAllOf(MENU) or {}) do
        if valid(menu) and try(function() return valid(menu.OperatingTableModel) and menu:IsVisible() end) then
            local ok, err = pcall(isCombinator(menu.OperatingTableModel) and fn or giveBack, menu)
            if not ok then log("pane error: " .. tostring(err)) end
        end
    end
end
local refreshHandle = MakeActionHandle()
local function refresh() ExecuteInGameThreadWithDelay(refreshHandle, 1, function() eachMenu(fill) end) end

-- A click on a pal: in the list or in a socket. It goes in, or comes out when it was already in.
local function onClick(menu, circle)
    if charging or not isCombinator(menu.OperatingTableModel) then return end
    local out = {}
    circle:GetTargetSlot(out)
    for _, slot in pairs(out) do
        local pal = palIn(slot)
        if not pal then return end
        local key = keyOf(pal)
        result = nil
        if picked[1] and picked[1].key == key then
            picked[1] = nil
        elseif picked[2] and picked[2].key == key then
            picked[2] = nil
        elseif not picked[1] or not picked[2] then
            picked[picked[1] and 2 or 1] = { slot = slot, key = key }
        end
    end
    refresh()
end

onPress = function()
    ExecuteInGameThreadWithDelay(1, function()
        eachMenu(function(menu)
            local pals = { still(picked[1]), still(picked[2]) }
            if charging or not (pals[1] and pals[2]) or not plan(menu:GetOwningPlayer(), pals) then return fill(menu) end
            charging = true
            fill(menu)
            play(paneIn(menu), "Anm_Energy")
            ExecuteInGameThreadWithDelay(CONFIG.LINES_MS, function()
                local sent = false
                eachMenu(function(open)
                    local now = { still(picked[1]), still(picked[2]) }
                    if sent or not (now[1] and now[2]) then return end
                    waiting = { before = lookOf(now[1]), looks = 0 }
                    send(open, now)
                    sent = true
                end)
                if not sent then charging, waiting = false, nil end   -- the menu was closed, or a pal moved
                ExecuteInGameThreadWithDelay(50, refresh)   -- in solo the new pal is there by now
            end)
        end)
    end)
end

-- Hooks the menu's blueprint. The game can throw it away and load it again, and then it needs new hooks.
local built, menuHooked   -- built: a Pal Collider stands in this world
local function hookMenu()
    if not valid(StaticFindObject(MENU_PATH)) then pcall(LoadAsset, MENU_PATH) end
    local cls = StaticFindObject(MENU_PATH)
    if not valid(cls) or menuHooked == tostring(cls:GetAddress()) then return end
    menuHooked = tostring(cls:GetAddress())
    local function hook(name, fn)
        local ok, err = pcall(RegisterHook, MENU_PATH .. ":" .. name, function(self, param)
            local fine, problem = pcall(fn, self:get(), param)
            if not fine then log("menu " .. name .. " error: " .. tostring(problem)) end
        end)
        if not ok then log("menu hook " .. name .. " FAILED: " .. tostring(err)) end
    end
    local function keepHidden(menu) if isCombinator(menu.OperatingTableModel) then hideSurgery(menu) end end
    hook("Setup", function()
        picked, result, shown, charging, waiting = {}, nil, {}, false, nil
        refresh()
    end)
    hook("OnClickBoxPalSlot", function(menu, circle) onClick(menu, circle:get()) end)
    hook("On Click Pal List", function(menu, handle)
        keepHidden(menu)
        -- No pal: the player pressed the close key once, which lets go of the chosen pal in this menu.
        if not valid(handle:get()) and not charging and isCombinator(menu.OperatingTableModel) then
            picked, result = {}, nil
            refresh()
        end
    end)
    hook("SwitchTab", keepHidden)
    -- The game itself calls this every 2 seconds while the menu is open.
    hook("RefreshItemDisplay", function(menu) keepHidden(menu); refresh() end)
end

-- The line next to the interact key. For the menu of a Pal Collider, the game's own function writes it again with our words.
local PROMPTS = "/Game/Pal/Blueprint/UI/WBP_PalInteractiveObjectIndicator"
local promptHooked
local function hookPrompt()
    local canvas, line = PROMPTS .. "Canvas.WBP_PalInteractiveObjectIndicatorCanvas_C", PROMPTS .. "UI.WBP_PalInteractiveObjectIndicatorUI_C"
    if not valid(StaticFindObject(canvas)) then pcall(LoadAsset, canvas) end
    if not valid(StaticFindObject(line)) then pcall(LoadAsset, line) end
    local a, b = StaticFindObject(canvas), StaticFindObject(line)
    if not (valid(a) and valid(b)) then return end
    local address = tostring(a:GetAddress()) .. " " .. tostring(b:GetAddress())
    if promptHooked == address then return end
    promptHooked = address
    local oursNext = false   -- the game picks the words first and writes them right after
    local ok, err = pcall(function()
        RegisterHook(canvas .. ":GetIndicatorText", function(_, target, kind)
            local fine, problem = pcall(function()
                oursNext = false
                if kind:get() ~= numberOf("EPalInteractiveObjectIndicatorType", "OpenOperatingTableMenu") then return end
                local box = target:get()
                oursNext = valid(box) and isOurs(box:GetOwner())
            end)
            if not fine then log("prompt error: " .. tostring(problem)) end
        end)
        RegisterHook(line .. ":UpdateText", function(self, _, locked)
            if not oursNext then return end
            oursNext = false
            local fine, problem = pcall(function() self:get():UpdateText(FText(CONFIG.PROMPT), locked:get()) end)
            if not fine then log("prompt error: " .. tostring(problem)) end
        end)
    end)
    log(ok and "prompt hooks attached" or "prompt hooks FAILED: " .. tostring(err))
end

-- Gets everything ready before the menu is opened, so the pane doesn't come in late. Always runs a moment later:
-- loading something while the game is in the middle of making an object freezes the game.
local readyHandle = MakeActionHandle()
local function getReady()
    ExecuteInGameThreadWithDelay(readyHandle, 1, function()
        hookPrompt()
        hookMenu()
        paneClass()
        refresh()
    end)
end

-- ===== hooks =====
RegisterHook(REQUEST, function(self, building, asked, number)
    local ok, err = pcall(function()
        if asked:get():ToString() ~= ASK then return end
        local request, id = readRequest(number:get()), building:get()
        id = { A = id.A, B = id.B, C = id.C, D = id.D }
        local pc = self:get():GetOwner():GetOwner()   -- whose connection it came through
        if not request then return end
        -- A moment later, once the game is done with its own part.
        ExecuteInGameThreadWithDelay(1, function()
            if not valid(pc) then return end
            local fine, problem = pcall(answer, pc, id, request)
            if not fine then log("combining error: " .. tostring(problem)) end
        end)
    end)
    if not ok then log("request error: " .. tostring(err)) end
end)

-- Every building tells this when it is placed or loaded. The model also goes on at a dedicated server, so that players
-- bump into the same shape there. A dedicated server has no menus to hook.
RegisterHook("/Script/Pal.PalMapObject:BP_OnSetConcreteModel", function(self, modelParam)
    local ok, err = pcall(function()
        local model = modelParam:get()
        if not isCombinator(model) then return end
        dressLater(self:get())
        if not StaticFindObject("/Script/Pal.Default__PalUtility"):IsDedicatedServer(model) then
            built = true
            getReady()
        end
    end)
    if not ok then log("building error: " .. tostring(err)) end
end)

-- The guide that shows where a building will go.
RegisterHook("/Script/Pal.PalBuildObject:OnStartSimulation", function(self) dressLater(self:get()) end)

-- The game makes one of these whenever a building's menu opens. Only needed once a Pal Collider was seen.
NotifyOnNewObject("/Script/Pal.PalHUDDispatchParameter_MapObject", function() if built then getReady() end end)
