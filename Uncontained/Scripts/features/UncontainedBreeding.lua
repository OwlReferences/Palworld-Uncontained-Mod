-- UncontainedBreeding 0.0.3 (0.0.2 + the random-roll check also looks up normal passives, to prove the lookup works)
-- 0.0.2 (0.0.1 + pals that hatch with an Uncontained passive are alphas)
-- The rules for Uncontained passives in eggs. The game first decides an egg's passives its own way
-- (a random share of both parents' passives). When the egg finishes hatching, before the pal is
-- collected, this script corrects that list:
--   * no Uncontained passive was inherited: nothing changes,
--   * one or more were inherited: exactly ONE stays (a random one of them), and it is rerolled to
--     any numbered passive of the same class. The number it already had is a bit more likely.
--   * the pal also becomes an alpha (CONFIG.ALPHA_CHANCE), if its species has one.
-- Normal passives are never touched. Random rolls and mutations can't give Uncontained passives,
-- because their PalSchema rows have AddPal, AddRarePal, AddWorldTreePal and AddMutationPal off.
-- Hooks only, nothing polled. Runs where the server runs (solo, co-op host, dedicated server).

local CONFIG = {
    -- The passives of every class, without their number (same list as in the skin and UI mods).
    CLASS_PASSIVES = { "CHROME_Chrome", "FAERIE_Faerie", "MURK_Murk", "VIBRANT_Vibrant" },
    PASSIVES_PER_CLASS = 5,   -- numbered 1 to this
    -- How likely the inherited number is, compared with each other number (1 = all the same).
    -- 1.5 with 5 passives: 27% for the inherited one, 18% for each of the other four.
    SAME_NUMBER_WEIGHT = 1.5,
    -- Chance that a pal hatching with an Uncontained passive is turned into an alpha when the game
    -- didn't already make it one. 1 = always an alpha, 0.5 = half of them, 0 = only the game's roll.
    ALPHA_CHANCE = 1,
}

local log = require("log")("UncontainedBreeding")

-- ===== small helpers =====
local function try(f) local ok, v = pcall(f); if ok then return v end return nil end
local function valid(o) return o ~= nil and try(function() return o:IsValid() end) == true end

-- ===== the rule =====
local isClass = {}
for _, c in ipairs(CONFIG.CLASS_PASSIVES) do isClass[c] = true end
-- "CHROME_Chrome3" -> "CHROME_Chrome", 3; nil for a normal passive.
local function split(passive)
    local c, n = passive:match("^(.-)(%d+)$")
    if c and isClass[c] then return c, tonumber(n) end
end
local function reroll(class, number)
    local total = CONFIG.PASSIVES_PER_CLASS - 1 + CONFIG.SAME_NUMBER_WEIGHT
    local r = math.random() * total
    for n = 1, CONFIG.PASSIVES_PER_CLASS do
        r = r - (n == number and CONFIG.SAME_NUMBER_WEIGHT or 1)
        if r < 0 then return class .. n end
    end
    return class .. number
end
-- The corrected list (plain strings), or nil when there is no Uncontained passive in it.
local function correct(names)
    local ours = {}
    for i, n in ipairs(names) do if split(n) then ours[#ours + 1] = i end end
    if #ours == 0 then return nil end
    local keep = ours[math.random(#ours)]
    local list = {}
    for i, n in ipairs(names) do
        if i == keep then list[#list + 1] = reroll(split(n))
        elseif not split(n) then list[#list + 1] = n end
    end
    return list
end

-- ===== reading and writing a pal's passive list =====
local function read(save)
    local names = {}
    pcall(function() save.PassiveSkillList:ForEach(function(_, e) names[#names + 1] = e:get():ToString() end) end)
    return names
end
-- Written entry by entry: this UE4SS version misreads a whole Lua table given to an array.
local function write(save, names)
    local list = save.PassiveSkillList
    if #list ~= #names then list:Empty() end
    for i, n in ipairs(names) do list[i] = FName(n) end
end
local function text(names) return "[" .. table.concat(names, ", ") .. "]" end

-- ===== alphas =====
-- An alpha is the same species under its own internal name: "SheepBall" -> "BOSS_SheepBall".
local function idOf(save) return try(function() return save.CharacterID:ToString() end) or "None" end
-- The alpha name to give this pal, or nil to leave it as it is.
local function alphaId(ctx, id)
    if id == "None" or id:upper():sub(1, 5) == "BOSS_" or math.random() >= CONFIG.ALPHA_CHANCE then return nil end
    local boss = "BOSS_" .. id
    local isBoss = try(function()
        return StaticFindObject("/Script/Pal.Default__PalUtility"):GetDatabaseCharacterParameter(ctx):GetIsBoss(FName(boss))
    end)
    if isBoss == true then return boss end
    log(id .. ": no alpha version found, left as it is")
end

-- ===== hatching =====
-- The incubator keeps one entry per egg: PalEggData.SaveParameter = the pal inside the egg,
-- HatchedCharacterSaveParameter = the pal waiting to be collected.
local function eggEntry(model, test)
    local hit
    model.RepInfoArray.Items:ForEach(function(_, e)
        local egg = e:get()
        if not hit and test(egg) then hit = egg end
    end)
    return hit
end
local pending = {}   -- [incubator path] = { slot, before, after, alpha } between the two halves of the hook
local checkedGame = false

-- Once per game start: confirms no random roll or mutation can pick our passives. Only a problem is logged.
local MAPS = { "PalAssignableSkillMap", "RarePalAssignableSkillMap", "RainbowPalAssignableSkillMap",
               "WorldTreePalAssignableSkillMap", "MutationPalAssignableSkillMap" }
-- Normal passives that pals do roll: the check only counts if it can find these.
local KNOWN = { "PAL_ALLAttack_up1", "Stamina_Up_2", "Deffence_up1", "CraftSpeed_up2", "Legend" }
local function checkGame(ctx)
    if checkedGame then return end
    checkedGame = true
    local util = StaticFindObject("/Script/Pal.Default__PalUtility")
    local manager = try(function() return util:GetPassiveSkillManager(ctx) end)
    for _, m in ipairs(MAPS) do
        local found, ok = {}, true
        for _, c in ipairs(CONFIG.CLASS_PASSIVES) do
            for n = 1, CONFIG.PASSIVES_PER_CLASS do
                local good, has = pcall(function() return manager[m]:Contains(FName(c .. n)) end)
                ok = ok and good
                if good and has then found[#found + 1] = c .. n end
            end
        end
        local known = {}
        for _, k in ipairs(KNOWN) do
            if try(function() return manager[m]:Contains(FName(k)) end) then known[#known + 1] = k end
        end
        if not ok or #known == 0 then log("random rolls, " .. m .. ": couldn't be checked")
        elseif #found > 0 then log("random rolls, " .. m .. " CONTAINS " .. text(found)) end
    end
end

-- Before the game moves the pal out of the egg: correct the egg.
local function beforeFinish(self, work)
    local model, w = self:get(), work:get()
    if not (valid(model) and valid(w)) then return end
    checkGame(model)
    local egg = eggEntry(model, function(e)
        return try(function() return e.WorkProgress:GetAddress() end) == w:GetAddress()
    end)
    if not egg then log("an egg hatched, but its place in the incubator wasn't found") return end
    local save = try(function() return egg.PalEggData.SaveParameter end)
    local before = save and read(save) or {}
    local after = correct(before)
    if not after then
        -- the pal may already sit in the "waiting to be collected" part
        save = egg.HatchedCharacterSaveParameter
        before = read(save)
        after = correct(before)
    end
    local alpha = after and alphaId(model, idOf(save))
    pending[model:GetFullName()] = { slot = egg.SlotIndex, before = before, after = after, alpha = alpha }
    if after then write(save, after) end
    if alpha then save.CharacterID = FName(alpha) end
end

-- After: make sure the pal waiting to be collected has the same corrected list.
local function afterFinish(self)
    local model = self:get()
    local key = valid(model) and model:GetFullName()
    local p = key and pending[key]
    if not p then return end
    pending[key] = nil
    local egg = eggEntry(model, function(e) return e.SlotIndex == p.slot end)
    if not egg then log("the hatched pal wasn't found in incubator place " .. p.slot) return end
    local save = egg.HatchedCharacterSaveParameter
    if p.alpha and idOf(save) ~= p.alpha then save.CharacterID = FName(p.alpha) end
    local id = idOf(save) .. (p.alpha and " (made alpha)" or "")
    local now = read(save)
    if not p.after then return end
    if text(now) ~= text(p.after) then
        write(save, p.after)
        now = read(save)
    end
    if text(now) ~= text(p.after) then log(id .. " hatched with " .. text(now) .. ", but should have " .. text(p.after)) end
end

local function guarded(name, fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then log(name .. " error: " .. tostring(err)) end
    end
end
local HOOK = "/Script/Pal.PalMapObjectHatchingEggModelBase:OnFinishWorkInServer"
local ok, err = pcall(function()
    RegisterHook(HOOK, guarded("before hatching", beforeFinish), guarded("after hatching", afterFinish))
end)
if not ok then log("hook " .. HOOK:match("%.(.+)$") .. " FAILED: " .. tostring(err)) end
