-- UncontainedQATesting 0.0.3: test commands for developing Uncontained. Not part of the public mod.
-- Uncontained starts this file when this folder sits next to its own in the Mods folder. It has no
-- enabled.txt on purpose: UE4SS must not start it by itself, because it works inside Uncontained.
-- While it is installed, EVERY player on the server can use the commands.

local log = require("log")("QA")
local PARTS = { "Commands", "Spawn", "IV", "Quest", "Lab" }

local folder = debug.getinfo(1, "S").source:match("^@(.*[/\\])")
local function installed(part)
    local file = io.open(folder .. "qa/" .. part .. ".lua", "r")
    if file then file:close() end
    return file ~= nil
end

for _, part in ipairs(PARTS) do
    if installed(part) then   -- the public copy comes without Lab
        local ok, err = pcall(require, "qa/" .. part)
        if not ok then log(part .. " FAILED to start: " .. tostring(err)) end
    end
end
log("test commands are ON for every player, type !unccommands")
