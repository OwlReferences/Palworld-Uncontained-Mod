-- Hides the extra pieces our skins put on a pal (hexagons, class effects) whenever the game hides that
-- pal's body, and shows them again with it. The game does this while a pal is inside a sphere: it hides
-- the pal's own mesh only, so anything added to the pal would stay behind in the air.
-- The skin parts hand over what they add with follow(pal, piece).
local log = require("log")("UncontainedVisible")
local V = {}

local function try(f) local ok, v = pcall(f); if ok then return v end return nil end
local function valid(o) return o ~= nil and try(function() return o:IsValid() end) == true end
-- Asking an empty object for its name crashes the game (pcall can't catch that), so it is checked first.
local function fullPath(o) return ((valid(o) and try(function() return o:GetFullName() end) or ""):match("%s(.+)$")) end

local pieces = {}   -- [pal path] = paths of its extra pieces (strings, never objects)

-- Shows or hides a pal's pieces; pieces that are gone are forgotten. Returns how many there are.
local function apply(path, shown)
    local left = {}
    for _, p in ipairs(pieces[path] or {}) do
        local piece = StaticFindObject(p)
        if valid(piece) then
            piece:SetVisibility(shown, false)
            left[#left + 1] = p
        end
    end
    pieces[path] = #left > 0 and left or nil
    return #left
end

function V.follow(char, piece)
    local path, p = fullPath(char), fullPath(piece)
    if not (path and p) then return end
    local left = {}
    for _, old in ipairs(pieces[path] or {}) do
        if old ~= p and valid(StaticFindObject(old)) then left[#left + 1] = old end
    end
    left[#left + 1] = p
    pieces[path] = left
    if try(function() return char.Mesh.bVisible end) == false then piece:SetVisibility(false, false) end
end

local ok, err = pcall(function()
    RegisterHook("/Script/Pal.PalCharacter:SetVisibleCharacterMesh", function(self, active)
        local path = fullPath(self:get())
        if not (path and pieces[path]) then return end
        local shown = active:get()
        local done, n = pcall(apply, path, shown)
        if not done then log("could not follow the pal's body: " .. tostring(n)) end
    end)
end)
if not ok then log("hook PalCharacter:SetVisibleCharacterMesh FAILED: " .. tostring(err)) end

return V
