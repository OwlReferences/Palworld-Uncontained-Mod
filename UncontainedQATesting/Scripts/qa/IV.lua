-- !iv: the IVs of the pal you have summoned. !fruit: overfruits in your bag.

local NORMAL_MAX = 100
local IVS = { "Talent_HP", "Talent_Melee", "Talent_Shot", "Talent_Defense" }

local chat = require("qa/chat")
local log = require("log")("QA IV")
local try, valid = chat.try, chat.valid
local fruits = require("features/IVColor").fruits
local reply = chat.replier("IV", log)

-- The data of the pal this player has summoned right now.
local function summonedPal(pc)
    if not valid(pc.Pawn) then return nil end
    local me = pc.Pawn:GetFullName()
    for _, holder in ipairs(FindAllOf("PalOtomoHolderComponentBase") or {}) do
        local pawn = valid(holder) and try(function() return holder:TryGetOwnerControlledPawn() end)
        if valid(pawn) and pawn:GetFullName() == me then
            local handle = holder:TryGetSpawnedOtomoHandle()
            local param = valid(handle) and handle:TryGetIndividualParameter()
            if valid(param) then return param end
        end
    end
end

local function palName(param) return param.SaveParameter.CharacterID:ToString() end
local function setIVs(param, value)
    for _, name in ipairs(IVS) do param.SaveParameter[name] = value end
end
local function ivText(param)
    local s = param.SaveParameter
    return string.format("HP %d, Attack %d, Defense %d", s.Talent_HP, s.Talent_Shot, s.Talent_Defense)
end
local function stats(param)
    return { param:GetMaxHP(), param:GetShotAttack(), param:GetDefense() }
end
local function statText(s) return string.format("HP %d, Attack %d, Defense %d", s[1], s[2], s[3]) end

local function showPal(pc, param)
    reply(pc, palName(param) .. " IVs: " .. ivText(param))
    reply(pc, "stats: " .. statText(stats(param)))
    reply(pc, "overfruits can raise its IVs to " .. fruits.limit(param))
end

local function setPal(pc, param, value)
    log(palName(param) .. " IVs before: " .. ivText(param))
    setIVs(param, NORMAL_MAX)
    local normal = stats(param)
    setIVs(param, value)
    reply(pc, palName(param) .. " IVs now: " .. ivText(param))
    reply(pc, "stats at IV " .. NORMAL_MAX .. ": " .. statText(normal))
    reply(pc, "stats at IV " .. value .. ": " .. statText(stats(param)))
end

local function clean(pc)
    local fixed, checked = 0, 0
    for _, param in ipairs(FindAllOf("PalIndividualCharacterParameter") or {}) do
        if valid(param) then
            checked = checked + 1
            local high = false
            for _, name in ipairs(IVS) do
                if param.SaveParameter[name] > NORMAL_MAX then
                    param.SaveParameter[name] = NORMAL_MAX
                    high = true
                end
            end
            if high then fixed = fixed + 1; log("cleaned " .. palName(param)) end
        end
    end
    reply(pc, "cleaned " .. fixed .. " pal(s), checked " .. checked)
end

local function give(pc, id, count)
    local bag = pc.PlayerState:GetInventoryData()
    local result = bag:AddItem_ServerInternal(FName(id), count, false, 0.0, true)
    local name = StaticFindObject("/Script/Pal.EPalItemOperationResult"):GetNameByValue(result):ToString()
    return name:match("[^:]+$") == "Success"
end
local function giveFruits(pc, _, arg)
    local count = arg == "" and 1 or tonumber(arg)
    if not (count and count >= 1 and count <= 99 and count % 1 == 0) then return reply(pc, "use !fruit or !fruit 5 (1 to 99)") end
    for _, id in ipairs(fruits.ids) do
        if not give(pc, id, math.floor(count)) then return reply(pc, "couldn't give " .. id .. ", see uncontained.log") end
    end
    reply(pc, "gave you " .. math.floor(count) .. " of each overfruit")
end

local function ivCommand(pc, _, arg)
    arg = arg:lower()
    if arg == "clean" then return clean(pc) end
    local value = tonumber(arg)
    if arg ~= "" and not (value and value >= 0 and value <= 255 and value % 1 == 0) then
        return reply(pc, "use !iv, !iv 120 (0 to 255) or !iv clean")
    end
    local param = summonedPal(pc)
    if not param then return reply(pc, "summon the pal first, then type the command again") end
    if value then setPal(pc, param, math.floor(value)) else showPal(pc, param) end
end

chat.on("!iv", ivCommand)
chat.on("!fruit", giveFruits)
