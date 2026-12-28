-- One log for the whole mod: uncontained.log in the Uncontained folder, wherever the game is installed.
-- Each launch starts a new one; the launch before it is kept as uncontained_previous.log.
-- Only problems and rare events are logged. A line that keeps coming back stops after MAX_REPEATS.
-- In a feature:  local log = require("log")("ChromeUI")   then   log("something happened")

local folder = debug.getinfo(1, "S").source:match("^@(.*)[/\\]Scripts[/\\]")
local path = folder .. "/uncontained.log"
local previous = folder .. "/uncontained_previous.log"
os.remove(previous)
os.rename(path, previous)

local MAX_REPEATS = 10
local seen = {}

return function(feature)
    return function(msg)
        local line = "[" .. feature .. "] " .. tostring(msg)
        seen[line] = (seen[line] or 0) + 1
        if seen[line] > MAX_REPEATS then return end
        line = line .. (seen[line] == MAX_REPEATS and " (repeats from here on are not logged)" or "") .. "\n"
        print(line)
        local file = io.open(path, "a")
        if file then file:write(os.date("%H:%M:%S ") .. line); file:close() end
    end
end
