-- ResearcherSkin 0.0.4
-- Gives the Underground Researcher their own robe and eye color. Only the NPC with CHARACTER_ID gets
-- it, so the game's normal doctors keep their look. The textures are in the pak UncontainedQuest_P.
-- The game's own doctor materials stay on; each part gets a copy of its material with our pictures.
-- Every player's own game does this from the NPC's own data, so each player with the mod sees it.

local CONFIG = {
    CHARACTER_ID = "UNC_Researcher",
    FOLDER = "/Game/Mods/UncontainedQuest/Researcher",
    -- SLOT = part of the game's material name. Numbers and colors replace the game's own settings for
    -- its light robe (it brightens the picture 2.5 to 4 times); 1 and white show our picture as painted.
    PARTS = {
        { SLOT = "NPC_Male_Doctor_Body",
          TEXTURES = { ["Emissive Texture"] = "T_UNC_Researcher_Eyes" } },
        { SLOT = "NPC_Male_Doctor",
          TEXTURES = { ["Base Texture"] = "T_UNC_Researcher_Robe4",
                       ["Emissive Texture"] = "T_UNC_Researcher_RobeGlow4",
                       ["MetallicRoughnessOcclusionSpecularTexture"] = "T_UNC_Researcher_RobeMask3",
                       ["Normal Map"] = "T_UNC_Researcher_RobeNormal3" },
          SCALARS = { ["Value"] = 1.0, ["Contrast"] = 1.0, ["Metallic Add"] = 0.0, ["Emissive Texture Intensity"] = 3.0 },
          VECTORS = { ["BaseColor"] = { R = 1, G = 1, B = 1, A = 1 }, ["Hue"] = { R = 1, G = 1, B = 1, A = 1 } } },
    },
}

local log = require("log")("ResearcherSkin")

local function try(f) local ok, v = pcall(f); if ok then return v end return nil end
local function valid(o) return o ~= nil and try(function() return o:IsValid() end) == true end
-- Asking an empty object for its name crashes the game (pcall can't catch that), so it is checked first.
local function objName(o) return valid(o) and try(function() return o:GetFName():ToString() end) or "" end
local function fullPath(o) return ((valid(o) and try(function() return o:GetFullName() end) or ""):match("%s(.+)$")) end
local function unwrap(p) return try(function() return p:get() end) end

-- ===== loading the textures from the pak =====
local loadLogged = {}
local function mkName(str)
    local ok, UEHelpers = pcall(require, "UEHelpers")
    if ok and UEHelpers and UEHelpers.FindOrAddFName then return UEHelpers.FindOrAddFName(str) end
    return FName(str)
end
local function loadAsset(name)
    local package = CONFIG.FOLDER .. "/" .. name
    local a = try(function() return StaticFindObject(package .. "." .. name) end)
    if valid(a) then return a end
    if loadLogged[name] == "missing" then return nil end
    local helpers = try(function() return StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers") end)
    pcall(function() helpers:GetAssetRegistry():ScanPathsSynchronous({ CONFIG.FOLDER .. "/" }, true) end)  -- own pcall (errors even when it works)
    pcall(function() a = helpers:GetAsset({ PackageName = mkName(package), AssetName = mkName(name) }) end)
    if not loadLogged[name] and not valid(a) then log(name .. " NOT found in the pak") end
    loadLogged[name] = valid(a) and "loaded" or "missing"
    return valid(a) and a or nil
end

-- ===== the look =====
-- The name of the game's doctor material this one is or was made from; nil for anything else.
local function doctorMaterial(mat)
    for _ = 1, 5 do
        if not valid(mat) then return nil end
        local n = objName(mat)
        if n:find("NPC_Male_Doctor", 1, true) then return n, mat end
        mat = try(function() return mat.Parent end)
    end
    return nil
end
local function partFor(name)
    for _, part in ipairs(CONFIG.PARTS) do if name:find(part.SLOT, 1, true) then return part end end
    return nil
end

local ours = {}   -- [path of a copy we made] = true
local function dress(mesh)
    local lib = try(function() return StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary") end)
    if not valid(lib) then return end
    for i = 0, (try(function() return mesh:GetNumMaterials() end) or 0) - 1 do
        local cur = try(function() return mesh:GetMaterial(i) end)
        local name, base = doctorMaterial(cur)
        local part = name and not ours[fullPath(cur) or ""] and partFor(name)
        if part then
            local textures, complete = {}, true
            for param, asset in pairs(part.TEXTURES) do
                textures[param] = loadAsset(asset)
                complete = complete and textures[param] ~= nil
            end
            local copy = complete and try(function() return lib:CreateDynamicMaterialInstance(mesh, base, FName("None"), 0) end)
            if valid(copy) then
                local ok, err = pcall(function()
                    for param, t in pairs(textures) do copy:SetTextureParameterValue(FName(param), t) end
                    for param, v in pairs(part.SCALARS or {}) do copy:SetScalarParameterValue(FName(param), v) end
                    for param, c in pairs(part.VECTORS or {}) do copy:SetVectorParameterValue(FName(param), c) end
                    mesh:SetMaterial(i, copy)
                end)
                if ok then ours[fullPath(copy)] = true else log("slot " .. i .. " (" .. name .. ") FAILED: " .. tostring(err)) end
            else
                log("slot " .. i .. " (" .. name .. "): kept the game's look, " .. (complete and "no material copy" or "a texture is missing"))
            end
        end
    end
end

-- ===== hooks: a hook only notes which NPC; the work runs right after the game's function =====
local function characterId(char)
    return try(function() return char.CharacterParameterComponent.IndividualParameter.SaveParameter.CharacterID:ToString() end)
end
local queue = {}
local queueHandle = MakeActionHandle()
local function runQueue()
    local q = queue
    queue = {}
    for path in pairs(q) do
        local ok, err = pcall(function()
            local char = StaticFindObject(path)
            if not valid(char) or characterId(char) ~= CONFIG.CHARACTER_ID then return end
            local mesh = char.Mesh
            if valid(mesh) then dress(mesh) end
        end)
        if not ok then log("error: " .. tostring(err)) end
    end
end
local function fromComponent(comp) return try(function() return comp:GetOwner() end) end
local function fromParam(param) return try(function() return param.IndividualActor end) end
local HOOKS = {
    { "/Script/Pal.PalCharacterParameterComponent:OnInitialize_AfterSetIndividualParameter", fromComponent },
    { "/Script/Pal.PalCharacterParameterComponent:OnRep_IndividualParameter", fromComponent },
    { "/Script/Pal.PalIndividualCharacterParameter:OnRep_SaveParameter", fromParam },
    { "/Script/Pal.PalIndividualCharacterParameter:OnRep_IndividualActor", fromParam },
}
for _, h in ipairs(HOOKS) do
    local ok, err = pcall(function()
        RegisterHook(h[1], function(self)
            local char = h[2](unwrap(self))
            local path = valid(char) and fullPath(char)
            if not path then return end
            queue[path] = true
            ExecuteInGameThreadWithDelay(queueHandle, 1, runQueue)
        end)
    end)
    if not ok then log("hook " .. h[1] .. " FAILED: " .. tostring(err)) end
end

