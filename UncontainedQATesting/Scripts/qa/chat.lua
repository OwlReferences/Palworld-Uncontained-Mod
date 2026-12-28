-- Chat commands: one hook for all of them. Every player on the server can use them.
--   chat.on("!iv", function(pc, uid, word1, word2) ... end)   word1 and word2 as typed, "" when missing
--   chat.other(function(cmd) ... end)   for commands without a fixed name: returns such a function, or nil
local M = { lines = {} }
local log = require("log")("QA Chat")

function M.try(f) local ok, v = pcall(f); if ok then return v end return nil end
local function valid(o) return o ~= nil and M.try(function() return o:IsValid() end) == true end
M.valid = valid

local function sameGuid(a, b) return a.A == b.A and a.B == b.B and a.C == b.C and a.D == b.D end
function M.controllerOf(uid)
    for _, pc in ipairs(FindAllOf("PalPlayerController") or {}) do
        if valid(pc) and M.try(function() return sameGuid(pc.PlayerState.PlayerUId, uid) end) then return pc end
    end
end

-- A part's own reply(pc, text): in that player's chat and in uncontained.log.
function M.replier(name, partLog)
    return function(pc, msg)
        partLog(msg)
        local ok, err = pcall(function()
            StaticFindObject("/Script/Pal.Default__PalUtility")
                :SendSystemToPlayerChat(pc, "[QA " .. name .. "] " .. msg, { pc.PlayerState.PlayerUId })
        end)
        if not ok then partLog("  (chat reply failed: " .. tostring(err) .. ")") end
    end
end

local commands, others = {}, {}
function M.on(cmd, fn) commands[cmd] = fn end
function M.other(find) others[#others + 1] = find end
function M.help(lines) for _, line in ipairs(lines) do M.lines[#M.lines + 1] = line end end

local function commandFor(cmd)
    if commands[cmd] then return commands[cmd] end
    for _, find in ipairs(others) do
        local fn = find(cmd)
        if fn then return fn end
    end
end

-- The game shares every chat message on the server.
local function onChat(gameState, m)
    local cmd, word1, word2 = m.Message:ToString():match("^%s*(!%S+)%s*(%S*)%s*(%S*)")
    local fn = cmd and commandFor(cmd:lower())
    if not fn or not gameState:HasAuthority() then return end   -- only the server acts
    local id = m.SenderPlayerUId
    local uid = { A = id.A, B = id.B, C = id.C, D = id.D }
    -- act a moment later, outside the chat function; the player is looked up then
    ExecuteInGameThreadWithDelay(1, function()
        local pc = M.controllerOf(uid)
        if not pc then return end   -- not typed by a player: the lines of !unccommands come through here too
        local ok, err = pcall(fn, pc, uid, word1, word2)
        if not ok then log(cmd .. " error: " .. tostring(err)) end
    end)
end

local ok, err = pcall(RegisterHook, "/Script/Pal.PalGameStateInGame:BroadcastChatMessage", function(self, chat)
    local ok2, err2 = pcall(function() onChat(self:get(), chat:get()) end)
    if not ok2 then log("chat error: " .. tostring(err2)) end
end)
if not ok then log("chat hook FAILED: " .. tostring(err)) end

return M
