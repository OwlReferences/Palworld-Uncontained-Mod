-- !quest: try the Uncontained quests.
--   !quest             state of every Uncontained quest for you
--   !quest where       where you stand and look, for placing an NPC
--   !quest researcher  what the researcher's spawner is doing
--   !quest lock        the Pal Collider is locked again in the technology tree (no points back), for testing
--   !quest breach      starts "Containment Breach" without the researcher
--   !quest step 2     jumps to "build a Pal Collider" while the quest is open; step 3 = show the four-in-one pal
--   !quest reset       every Uncontained quest back to "not started"
--   !quest finish breach    finishes that quest without its tasks, reward included
-- The quest the player sees is breach. The others are hidden quests that remember what was done:
-- murk to faerie = shown to the researcher, reward = step 1 paid, built = Pal Collider built,
-- fourmurk to fourfaerie = the checks of step 3. The mission log never shows them.
-- reset, step and finish change the save they are used on: testing only, on a copy of a save.
-- The quests themselves are blueprints (UncontainedQuest_P.pak) listed in the game's quest table by
-- PalSchema (UncontainedQuests). Runs where the server runs. Hooks only, nothing polled.

-- word in chat, row in the game's quest table
local QUESTS = {
    { "breach",    "UNC_ContainmentBreach" },
    { "murk",      "UNC_Breach_Murk" },
    { "vibrant",   "UNC_Breach_Vibrant" },
    { "chromatic", "UNC_Breach_Chromatic" },
    { "faerie",    "UNC_Breach_Faerie" },
    { "reward",        "UNC_Breach_Reward" },
    { "built",         "UNC_Breach_Built" },
    { "fourmurk",      "UNC_Four_Murk" },
    { "fourvibrant",   "UNC_Four_Vibrant" },
    { "fourchromatic", "UNC_Four_Chromatic" },
    { "fourfaerie",    "UNC_Four_Faerie" },
}
local STEP_1 = { "murk", "vibrant", "chromatic", "faerie", "reward" }   -- the hidden quests of step 1

local chat = require("qa/chat")
local log = require("log")("QA Quest")
local try, valid = chat.try, chat.valid
local reply, controllerOf = chat.replier("Quest", log), chat.controllerOf

local function rowOf(word)
    for _, q in ipairs(QUESTS) do if q[1] == word then return q[2] end end
end

local function stateOf(manager, quest)
    if not manager.QuestDataSet:FindRow(quest) then return "missing from the quest table (is PalSchema's UncontainedQuests installed?)" end
    if manager:IsQuestOrdered(FName(quest)) then return "open" end
    if manager:IsQuestCompleted(FName(quest)) then return "finished" end
    return "not started"
end

local function status(pc)
    local manager = pc.PlayerState:GetQuestManager()
    for _, q in ipairs(QUESTS) do reply(pc, q[1] .. ": " .. stateOf(manager, q[2])) end
end

local function where(pc)
    local pawn = pc.Pawn
    if not valid(pawn) then reply(pc, "you have no body right now") return end
    local spot, turn = pawn:K2_GetActorLocation(), pawn:K2_GetActorRotation()
    reply(pc, string.format("X %.1f  Y %.1f  Z %.1f  Yaw %.1f", spot.X, spot.Y, spot.Z, turn.Yaw))
end

-- What can keep the game's NPC spawner empty, read from the researcher's own spawner.
local function researcher(pc)
    local found = 0
    for _, s in ipairs(FindAllOf("BP_MonoNPCSpawner_C") or {}) do
        if valid(s) and s.CharaName:ToString() == "UNC_Researcher" then
            found = found + 1
            local spot = s:K2_GetActorLocation()
            reply(pc, string.format("spawner at X %.0f  Y %.0f  Z %.0f, spawned: %s, body: %s", spot.X, spot.Y, spot.Z,
                tostring(s.Spawned), tostring(valid(s.SpawnedHandle) and valid(s.SpawnedHandle:TryGetIndividualActor()))))
            local skip = s.IgnoreBaseCampCheck
            s.IgnoreBaseCampCheck = false
            local near = s:IsNearBaseCamp()
            s.IgnoreBaseCampCheck = true
            local nearSkipped = s:IsNearBaseCamp()
            s.IgnoreBaseCampCheck = skip
            reply(pc, "base nearby: " .. tostring(near) .. ", with the check skipped: " .. tostring(nearSkipped) .. ", skipped now: " .. tostring(skip))
            reply(pc, "loading: " .. tostring(s.IsLoading) .. ", world loaded: " .. tostring(s.IsWorldLoadComplete)
                .. ", switched off: " .. tostring(s:IsSpawnDisable()) .. ", wait to respawn: " .. tostring(s.RespawnTimer))
        end
    end
    if found == 0 then reply(pc, "the researcher's spawner isn't in the world right now") end
end

local function lockCollider(pc)
    local technology, name = pc.PlayerState:GetTechnologyData(), "UNC_Combinator"
    local list, keep = technology.UnlockedTechnologyNameArray, {}
    list:ForEach(function(_, e)
        local had = e:get():ToString()
        if had:lower() ~= name:lower() then keep[#keep + 1] = had end
    end)
    list:Empty()
    for i, had in ipairs(keep) do list[i] = FName(had) end
    if pc:IsLocalPlayerController() then technology:OnRep_UnlockedTechnologyNameArray() end
    reply(pc, "Pal Collider: " .. (technology:IsUnlockRecipeTechnology(FName(name)) and "still unlocked" or "locked"))
end

local function start(pc, uid, word)
    local quest = rowOf(word)
    if not quest then reply(pc, "no quest called " .. word) return end
    local manager = pc.PlayerState:GetQuestManager()
    local state = stateOf(manager, quest)
    local again = state == "finished" and manager:CanReorderableQuest(FName(quest))
    if state ~= "not started" and not again then reply(pc, word .. ": " .. state) return end
    manager:OrderQuest_ServerInternal(FName(quest), 0)
    ExecuteInGameThreadWithDelay(3000, function()   -- the game loads the quest's files first
        local pcNow = controllerOf(uid)
        if not valid(pcNow) then return end
        local ok, err = pcall(function()
            local now = stateOf(pcNow.PlayerState:GetQuestManager(), quest)
            reply(pcNow, word .. ": " .. (now ~= "open" and state == now and "the game didn't start it (is the quest pak installed?)" or now))
        end)
        if not ok then log("status error: " .. tostring(err)) end
    end)
end

-- Jumps to step 2 or 3 and sets the hidden quests as if the player had done the steps before.
local function step(pc, uid, number)
    local manager, main, built = pc.PlayerState:GetQuestManager(), FName(rowOf("breach")), FName(rowOf("built"))
    if number ~= 2 and number ~= 3 then reply(pc, "use !quest step 2 or !quest step 3") return end
    if not manager:IsQuestOrdered(main) then reply(pc, "start it first with !quest breach") return end
    for _, word in ipairs(STEP_1) do
        if manager:IsQuestOrdered(FName(rowOf(word))) then manager:ForceCompleteQuest_ServerInternal(FName(rowOf(word))) end
    end
    if stateOf(manager, rowOf("built")) == "not started" then manager:OrderQuest_ServerInternal(built, 0) end
    ExecuteInGameThreadWithDelay(3000, function()   -- the game loads the quest's files first
        local pcNow = controllerOf(uid)
        if not valid(pcNow) then return end
        local ok, err = pcall(function()
            local now = pcNow.PlayerState:GetQuestManager()
            if number == 3 and now:IsQuestOrdered(built) then now:ForceCompleteQuest_ServerInternal(built) end
            now:JumpToQuestBlock_ServerInternal(main, number - 1)
            reply(pcNow, "breach: step " .. number)
        end)
        if not ok then log("step error: " .. tostring(err)) end
    end)
end

-- The game has no call to un-finish a quest, so its name is taken out of the player's finished list.
local function forget(manager, quest)
    local list, keep = manager.CompletedQuestNames, {}
    list:ForEach(function(_, e)
        local name = e:get():ToString()
        if name:lower() ~= quest:lower() then keep[#keep + 1] = name end
    end)
    list:Empty()
    for i, name in ipairs(keep) do list[i] = FName(name) end
end

-- An open quest is finished first, because the game only clears its running steps that way.
local function reset(pc, uid)
    local manager = pc.PlayerState:GetQuestManager()
    for _, q in ipairs(QUESTS) do
        local quest = q[2]
        if manager:IsQuestOrdered(FName(quest)) then manager:ForceCompleteQuest_ServerInternal(FName(quest)) end
    end
    ExecuteInGameThreadWithDelay(2000, function()
        local pcNow = controllerOf(uid)
        if not valid(pcNow) then return end
        local ok, err = pcall(function()
            local now = pcNow.PlayerState:GetQuestManager()
            for _, q in ipairs(QUESTS) do
                local quest = q[2]
                if now:IsQuestCompleted(FName(quest)) then forget(now, quest) end
            end
            status(pcNow)
        end)
        if not ok then log("reset error: " .. tostring(err)) end
    end)
end

local function finish(pc, word)
    local quest = rowOf(word)
    if not quest then reply(pc, "use !quest finish breach, or a name from the !quest list") return end
    local manager = pc.PlayerState:GetQuestManager()
    if not manager:IsQuestOrdered(FName(quest)) then reply(pc, word .. " isn't open") return end
    manager:ForceCompleteQuest_ServerInternal(FName(quest))
    reply(pc, word .. ": " .. stateOf(manager, quest))
end

chat.on("!quest", function(pc, uid, word, extra)
    word, extra = word:lower(), extra:lower()
    if word == "" then status(pc)
    elseif word == "where" then where(pc)
    elseif word == "researcher" then researcher(pc)
    elseif word == "lock" then lockCollider(pc)
    elseif word == "reset" then reset(pc, uid)
    elseif word == "finish" then finish(pc, extra)
    elseif word == "step" then step(pc, uid, tonumber(extra))
    elseif word == "breach" then
        for _, w in ipairs(STEP_1) do start(pc, uid, w) end
        start(pc, uid, "breach")
    else start(pc, uid, word) end
end)
