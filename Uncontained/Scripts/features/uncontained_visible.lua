-- Hides the extra pieces our skins put on a pal (hexagons, class effects) together with the pal, and shows
-- them again with it. The game hides only the pal's own mesh, so anything added would stay behind in the air:
--   in a sphere being caught: the game hides the body (SetVisibleCharacterMesh),
--   put away by its owner: the game makes the pal inactive, which is also what its own auras go by.
-- The skin parts hand over what they add with follow(pal, piece).
local log = require("log")("UncontainedVisible")
local V = {}

local function try(f) local ok, v = pcall(f); if ok then return v end return nil end
local function valid(o) return o ~= nil and try(function() return o:IsValid() end) == true end
-- Asking an empty object for its name crashes the game (pcall can't catch that), so it is checked first.
local function fullPath(o) return ((valid(o) and try(function() return o:GetFullName() end) or ""):match("%s(.+)$")) end

local pieces = {}   -- [pal path] = paths of its extra pieces (strings, never objects)

-- Shows or hides a pal's pieces; pieces that are gone are forgotten.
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

local function follow(self, shownOf)
    local char = self:get()
    local path = fullPath(char)
    if not (path and pieces[path]) then return end
    local done, problem = pcall(function() apply(path, shownOf(char)) end)
    if not done then log("could not follow the pal's body: " .. tostring(problem)) end
end
local function given(self, shown) follow(self, function() return shown:get() end) end
local HOOKS = {
    SetVisibleCharacterMesh   = given,
    SetActiveActor            = given,
    SetActiveActorStayVisible = given,
    -- On a server's players the same news arrives over the network.
    OnRep_IsPalActiveActor    = function(self) follow(self, function(char) return char.bIsPalActiveActor end) end,
}
for name, fn in pairs(HOOKS) do
    local ok, err = pcall(RegisterHook, "/Script/Pal.PalCharacter:" .. name, fn)
    if not ok then log("hook PalCharacter:" .. name .. " FAILED: " .. tostring(err)) end
end

return V
