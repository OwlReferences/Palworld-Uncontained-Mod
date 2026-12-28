-- Infused IV overfruits (items are in PalSchema\mods\Uncontained\items)
--   Each one adds STEP to one IV, from 100 up. A pal's limit is 100 + PER_PASSIVE for each
--   Uncontained passive it has, so 120 with four. Ordinary fruits still do everything up to 100.
--   An Uncontained pal has one of each overfruit among the items the game gives for it when it is
--   defeated or caught. The Meat Cleaver and the Pal Disassembly Conveyor give none.
-- The use rules run on each player's PC (what the menu allows) and on the server (what happens);
-- the drops only on the server.

local CONFIG = {
    BASE_MAX = 100,
    PER_PASSIVE = 5,
    STEP = 5,
    DROPS = 1,          -- of each overfruit, per Uncontained pal
    CLASS_PASSIVES = { "CHROME_Chrome", "FAERIE_Faerie", "MURK_Murk", "VIBRANT_Vibrant" },   -- without their number
    FRUITS = {          -- item id -> the pal's own IV field
        UNC_Overfruit_HP      = "Talent_HP",
        UNC_Overfruit_Attack  = "Talent_Shot",
        UNC_Overfruit_Defense = "Talent_Defense",
    },
}

return function(tools)
    local log, try, valid = tools.log, tools.try, tools.valid
    local M = { ids = {} }
    for id in pairs(CONFIG.FRUITS) do M.ids[#M.ids + 1] = id end
    table.sort(M.ids)

    local function util() return StaticFindObject("/Script/Pal.Default__PalUtility") end

    -- ===== the rules =====
    local isClass = {}
    for _, name in ipairs(CONFIG.CLASS_PASSIVES) do isClass[name] = true end

    local function countPassives(param)
        local n = 0
        param.SaveParameter.PassiveSkillList:ForEach(function(_, e)
            if isClass[e:get():ToString():match("^(.-)%d+$") or ""] then n = n + 1 end
        end)
        return n
    end

    function M.limit(param) return CONFIG.BASE_MAX + CONFIG.PER_PASSIVE * countPassives(param) end

    -- How many of this fruit the pal can still take. nil = not one of our fruits.
    local function usable(id, param)
        local field = CONFIG.FRUITS[id]
        if not field then return nil end
        local iv, limit = param.SaveParameter[field], M.limit(param)
        if iv < CONFIG.BASE_MAX or iv >= limit then return 0 end
        return math.ceil((limit - iv) / CONFIG.STEP)
    end

    -- ===== using a fruit =====
    -- The game refuses every IV fruit from 100 up. Each question it asks about a fruit gets our answer
    -- when the fruit is ours, and is left alone otherwise.
    local gameState   -- only there to tell the game which world we mean
    local function world()
        if not valid(gameState) then gameState = FindFirstOf("PalGameStateInGame") end
        return gameState
    end

    local function palByID(id)
        local param = util():GetIndividualCharacterParameterByIstanceID(world(), id)
        return valid(param) and param or nil
    end

    -- For a native function the second callback runs after it, gets the game's answer first, and what
    -- it returns replaces that answer.
    local function after(name, fn)
        local ok, err = pcall(RegisterHook, "/Script/Pal." .. name, function() end, function(...)
            local ok2, res = pcall(fn, ...)
            if ok2 then return res end
            log("error in " .. name .. ": " .. tostring(res))
        end)
        if not ok then log("hook " .. name .. " FAILED: " .. tostring(err)) end
    end

    local function canUse(id, target)
        if not CONFIG.FRUITS[id] then return end
        local param = palByID(target:get())
        if param then return usable(id, param) > 0 end
    end

    after("PalItemUseProcessor:CanUseItemToCharacter", function(_, _, item, target)
        return canUse(item:get().ID:ToString(), target)
    end)
    after("PalStaticItemDataBase:CanUseItemToCharacter", function(self, _, _, target)
        return canUse(self:get().ID:ToString(), target)
    end)
    after("PalItemSlot:CanUseItemToCharacter", function(self, _, target)
        return canUse(self:get():GetItemId().StaticId:ToString(), target)
    end)
    after("PalStaticItemDataBase:GetMaxUseableNumToCharacter", function(self, _, target)
        local id, param = self:get().ID:ToString(), target:get()
        if CONFIG.FRUITS[id] and valid(param) then return usable(id, param) end
    end)
    after("PalIndividualCharacterParameter:CanAddTalentByItem", function(self, _, name)
        local id, param = name:get():ToString(), self:get()
        if CONFIG.FRUITS[id] then return usable(id, param) > 0 end
    end)

    -- The "Use on whom?" pop-up asks its own helper, PalUIItemUseHandler, who can be picked.
    local function handlerCanUse(name, paramOf)
        after("PalUIItemUseHandler:" .. name, function(self, _, target)
            local item = self:get():GetCurrentItem()
            local id = valid(item) and item.ID:ToString()
            if not CONFIG.FRUITS[id] then return end
            local param = paramOf(target:get())
            if valid(param) then return usable(id, param) > 0 end
        end)
    end

    local function paramOfHandle(handle) return valid(handle) and handle:TryGetIndividualParameter() or nil end
    local function handleOfSlot(slot) return valid(slot) and slot:GetHandle() or nil end

    handlerCanUse("CanUseToTarget", function(param) return param end)
    handlerCanUse("EvaluateTarget", paramOfHandle)
    handlerCanUse("EvaluateTargetSlot", function(slot) return paramOfHandle(handleOfSlot(slot)) end)

    -- Clicking a pal in the pop-up. The game's helper fails for an IV fruit from 100 up, so for ours we
    -- send the game's own use request, one fruit per click.
    local function requestResult(name)
        local enum, found = StaticFindObject("/Script/Pal.EPalUIItemUseRequestResult"), nil
        enum:ForEachName(function(key, value)
            if key:ToString():match("[^:]+$") == name then found = value end
        end)
        return found
    end

    local function myController()
        for _, pc in ipairs(FindAllOf("PalPlayerController") or {}) do
            if valid(pc) and pc:IsLocalPlayerController() then return pc end
        end
    end

    -- The sound the game plays for this type of item, from the pop-up helper's own list. Types that aren't
    -- on it get the helper's sound for feeding a pal.
    local function soundPath(helper, item)
        local sound = helper.PalEatAkEvent
        helper.ConsumeAkEventMap:ForEach(function(itemType, event)
            if itemType:get() == item.TypeB then sound = event:get() end
        end)
        return sound:GetObjectID():GetAssetPathName():ToString()
    end

    local function playUseSound(pc, path)
        ExecuteInGameThreadWithDelay(1, function()   -- never load inside a hook
            local ok, err = pcall(function()
                local sound = StaticFindObject(path)
                if not valid(sound) then sound = LoadAsset(path) end
                if valid(sound) then util():GetHUDService(pc):PlayAkSound(sound) else log("use sound " .. path .. " NOT FOUND") end
            end)
            if not ok then log("error in use sound: " .. tostring(err)) end
        end)
    end

    local function handlerRequest(name, handleOf)
        after("PalUIItemUseHandler:" .. name, function(self, result, target)
            local item = self:get():GetCurrentItem()
            local id = valid(item) and item.ID:ToString()
            if not CONFIG.FRUITS[id] then return end
            local handle = handleOf(target:get())
            local param = paramOfHandle(handle)
            if not valid(param) then return end
            if usable(id, param) == 0 or result:get() ~= requestResult("Failed") then return end
            local slot, pal = self:get():GetTargetSlot(), handle.ID
            local pc = myController()
            pc:RequestUseItemToCharacter(
                { SlotId = { ContainerId = { ID = tools.copyGuid(slot.ContainerId.ID) }, SlotIndex = slot.SlotIndex }, Num = 1 },
                { PlayerUId = tools.copyGuid(pal.PlayerUId), InstanceId = tools.copyGuid(pal.InstanceId) })
            local ok, path = pcall(soundPath, self:get(), item)   -- a sound problem must not undo the use
            if ok then playUseSound(pc, path) else log("error in use sound: " .. tostring(path)) end
            return requestResult("Used")
        end)
    end

    handlerRequest("RequestUseItem", function(handle) return handle end)
    handlerRequest("RequestUseItemToSlot", handleOfSlot)

    -- Right-click only opens "Use on whom?" when the player or a party pal can take the item. For our
    -- fruits it always opens: the right pal may be in the box, and pals that can't take it are greyed out.
    M.hooks = {
        ["/Game/Pal/Blueprint/UI/System/BP_PalUIFunctionLibrary.BP_PalUIFunctionLibrary_C"] = {
            CanUseItem_PlayerOrOtomo = function(_, slot, _, canUse)
                local target = slot:get()
                if not valid(target) or not CONFIG.FRUITS[target:GetItemId().StaticId:ToString()] then return end
                if not canUse:get() then canUse:set(true) end
            end,
        },
    }

    -- The server uses the fruit. Returns how many were used up.
    local before = nil
    local useName = "/Script/Pal.PalItemUseProcessor:UseItemToCharacter_ServerInternal"
    local ok, err = pcall(RegisterHook, useName, function(self, item, count, target)
        before = nil
        local ok2, err2 = pcall(function()
            local id = item:get().ID:ToString()
            if not CONFIG.FRUITS[id] then return end
            local param = palByID(target:get())
            if not param then return log("use: " .. id .. ", but the pal wasn't found") end
            before = { iv = param.SaveParameter[CONFIG.FRUITS[id]], count = math.min(count:get(), usable(id, param)) }
        end)
        if not ok2 then log("error before use: " .. tostring(err2)) end
    end, function(self, result, item, count, target)
        local was = before
        before = nil
        if not was then return end
        local ok2, res = pcall(function()
            local id = item:get().ID:ToString()
            local param = palByID(target:get())
            local field = CONFIG.FRUITS[id]
            -- count 0 = refused: undo what the game itself may have added
            param.SaveParameter[field] = was.count > 0
                and math.min(M.limit(param), was.iv + CONFIG.STEP * was.count) or was.iv
            return was.count
        end)
        if ok2 then return res end
        log("error in use: " .. tostring(res))
    end)
    if not ok then log("hook use FAILED: " .. tostring(err)) end

    -- ===== drops (server only) =====
    -- We drop nothing ourselves. The game keeps a drop list for each kind of pal (DT_PalDropItem). While
    -- it works out the items of an Uncontained pal, one of each overfruit is on that pal's list; after
    -- that the list is put back. So the game itself drops them, or puts them in the bag, with its other items.
    local rowsOf    -- kind of pal -> the names of its rows (one per level range)
    local changed = {}   -- every place we changed and haven't put back: { row, slot, was = { rate, min, max } }
    local stopped        -- a place couldn't be put back: no more overfruits until the game restarts

    local function dropTable() return util():GetDatabaseCharacterParameter(world()).DropItemDataTable end
    local function kindOf(param) return param.SaveParameter.CharacterID:ToString():lower() end

    local function putBack(a)
        local row = dropTable():FindRow(a.row)
        row["ItemId" .. a.slot] = FName("None")
        row["Rate" .. a.slot], row["min" .. a.slot], row["Max" .. a.slot] = a.was[1], a.was[2], a.was[3]
        if row["ItemId" .. a.slot]:ToString() ~= "None" then error("the game kept the item") end
    end

    -- Puts every changed place back, whatever kind of pal it belongs to. One that fails is tried again next time.
    local function removeFruits()
        local left = {}
        for _, a in ipairs(changed) do
            local ok, err = pcall(putBack, a)
            if not ok then left[#left + 1] = a; log("drop list: putting back FAILED: " .. tostring(err)) end
        end
        changed = left
        if #left > 0 and not stopped then
            stopped = true
            log("no more overfruits from pals until the game restarts")
        end
    end

    local function addFruits(kind, why)
        local tbl = dropTable()
        if not rowsOf then
            rowsOf = {}
            tbl:ForEachRow(function(name, row)
                local k = row.CharacterID:ToString():lower()
                rowsOf[k] = rowsOf[k] or {}
                table.insert(rowsOf[k], name)
            end)
        end
        local missing = 0
        for _, name in ipairs(rowsOf[kind] or {}) do
            local row, slot = tbl:FindRow(name), 1
            for _, fruit in ipairs(M.ids) do
                while slot <= 10 and row["ItemId" .. slot]:ToString() ~= "None" do slot = slot + 1 end
                if slot <= 10 then
                    -- noted before it is changed, so it can always be put back
                    changed[#changed + 1] = { row = name, slot = slot, was = { row["Rate" .. slot], row["min" .. slot], row["Max" .. slot] } }
                    row["ItemId" .. slot] = FName(fruit)
                    row["Rate" .. slot], row["min" .. slot], row["Max" .. slot] = 100.0, CONFIG.DROPS, CONFIG.DROPS
                else
                    missing = missing + 1
                end
            end
        end
        if #changed == 0 then
            log(why .. ": " .. kind .. " has no drop list or no free place on it, no overfruits")
        elseif missing > 0 then
            log(why .. ": " .. kind .. ", " .. missing .. " overfruit(s) did not fit on its drop list")
        end
    end

    -- Defeated or caught: one game function each. The list is set right before it runs for
    -- this very pal and put back right after, so no other pal can get the fruits. It is also put back
    -- before every pal, ours or not, in case the time after was missed.
    local function around(name, why, palOf)
        local ok, err = pcall(RegisterHook, "/Script/Pal." .. name, function(...)
            removeFruits()
            if stopped then return end
            local ok2, err2 = pcall(function(...)
                local actor = palOf(...):get()
                local param = valid(actor) and util():GetIndividualCharacterParameterByActor(actor)
                if not valid(param) then return end
                local kind = kindOf(param)
                if countPassives(param) == 0 then return end
                addFruits(kind, why)
            end, ...)
            if not ok2 then removeFruits(); log("error before " .. name .. ": " .. tostring(err2)) end
        end, removeFruits)
        if not ok then log("hook " .. name .. " FAILED: " .. tostring(err)) end
    end
    around("PalUtility:DropItem_FromEnemyDeath", "defeated", function(_, enemy) return enemy end)
    around("PalUtility:PalCaptureSuccess", "caught", function(_, _, monster) return monster end)

    return M
end
