-- VibrantSkin 0.0.11 (several classes on one pal, 5 numbered passives per class)
--   BODY    the FIRST class passive in the pal's list is a Vibrant one: the Vibrant materials go on.
--   EFFECT  another class owns the body and the pal has a Vibrant passive, OR Vibrant owns the body and
--           the pal has a second Vibrant passive: the Niagara system is attached (once).
-- VibrantSkin 0.0.8 (0.0.7 + the effect NS_VibrantBloom: hexagons blooming off the skin in its own colors)
-- VibrantSkin 0.0.7 (0.0.5 + the separate brow/lash part some pals have gets its own Vibrant material)
-- Every player's own game decides from the pal's OWN data in memory (its passive list), so on a
-- server each player who has this mod sees it.
-- Body slots get a copy of MI_VibrantPal with that slot's own Base Texture, glow and metal. Face
-- slots get MI_VibrantFace with the face's own picture; expressions: the face picture is a 2 x 4
-- grid and the script slides UVOffset0 to the square the game asks for.
-- M_VibrantFace must NOT add "UVOffset0 AddUV" (doubles it).
-- Brow slots hold the brows of ALL faces at once, one per square of the same grid on UV channel 1.
-- MI_VibrantBrow shows only what lies in the top left square; the script slides the wanted brow
-- there with UVOffset1 (the game does the same with its own brow material).

local CONFIG = {
    PASSIVE = "VIBRANT_Vibrant",   -- the Vibrant passives, without their number (VIBRANT_Vibrant1, 2, 3 ...)
    -- The passives of every class, without their number. The FIRST class passive in a pal's list
    -- owns its body. Keep this list the same in all four skin mods and all four UI mods.
    CLASS_PASSIVES = { "CHROME_Chrome", "FAERIE_Faerie", "MURK_Murk", "VIBRANT_Vibrant" },
    -- The body, face and brow materials of all four classes, to tell them from the game's own.
    CLASS_MATERIALS = { "MI_ChromePal", "MI_ChromeBrow", "MI_FaeriePal", "MI_FaerieFace", "MI_FaerieBrow",
                        "MI_MurkPal", "MI_MurkFace", "MI_MurkBrow", "MI_VibrantPal", "MI_VibrantFace", "MI_VibrantBrow",
                        "MI_UncontainedInside", "MI_UncontainedFace", "MI_UncontainedBrow" },
    FOLDER  = "/Game/Mods/VibrantSlotFx",      -- spelled exactly as in your Unreal project

    -- ----- BODY -----
    MATERIAL = "MI_VibrantPal",                -- your Vibrant material instance in FOLDER
    -- Texture parameters copied from the game's material of each slot into your copy. Your
    -- material needs Texture Parameters with exactly these names (the game's own names).
    TEXTURES = { "Base Texture" },
    -- Copied only when the pal's own material sets it. (Asking the game's material for a texture
    -- it doesn't set returns a default picture, which would make the whole pal glow.)
    OWN_TEXTURES = { "Emissive Texture", "MetallicRoughnessOcclusionSpecularTexture" },
    SCALARS = { "Emissive Texture Intensity", "Metallic Add" },
    -- Slots whose game material (or one it is built from) has one of these in its name are the
    -- face. CharacterEyeBase = eyes AND mouth.
    KEEP = { "CharacterEyeBase" },
    -- Slots with one of these in the name are separate brows/lashes. They get THIS material
    -- (nil, or not in the pak = brows stay vanilla).
    BROW_SLOTS = { "_Brow", "CharacterBrowBase" },
    BROW = { MATERIAL = "MI_VibrantBrow", VECTORS = { "UVOffset1" } },
    -- Face slots get THIS material instead (nil = face stays vanilla).
    FACE = { MATERIAL = "MI_VibrantFace", TEXTURES = { "Base Texture" },
             VECTORS = { "UVOffset0" } },

    -- ----- EFFECT -----
    -- Your Niagara system in FOLDER, one copy at the middle of the body. AURA = nil turns it off.
    -- MESH_PARAM = the system's Skeletal Mesh user parameter that gets the pal's own mesh.
    -- PAL_MATERIAL = the hexagon material; each pal's effect gets its own copy with that pal's body
    -- texture as Base Texture, handed over as the user parameter MATERIAL_PARAM.
    -- BOOST: bigger pals get more hexagons. User.SpawnBoost = (biggest half-size / SIZE) to the
    -- power POWER, between 1 and MAX. SIZE 110 = an alpha Lamball. Higher POWER = more on big pals.
    AURA = { SYSTEM = "NS_VibrantBloom", MESH_PARAM = "SkeletalMesh",
             PAL_MATERIAL = "MI_VibrantBloom", MATERIAL_PARAM = "BloomMaterial",
             BOOST = { SIZE = 110, POWER = 1.0, MAX = 8 } },
}

local log = require("log")("VibrantSkin")
local rule = require("features/uncontained_rule")   -- a pal with all four classes
local visible = require("features/uncontained_visible")   -- added pieces hide together with the pal

-- ===== small helpers =====
local function try(f) local ok, v = pcall(f); if ok then return v end return nil end
local function valid(o) return o ~= nil and try(function() return o:IsValid() end) == true end
-- Asking an empty object for its name crashes the game (pcall can't catch that), so it is checked first.
local function objName(o) return valid(o) and try(function() return o:GetFName():ToString() end) or "" end
local function className(o) return valid(o) and try(function() return o:GetClass():GetFName():ToString() end) or "" end
local function fullPath(o) return ((valid(o) and try(function() return o:GetFullName() end) or ""):match("%s(.+)$")) end
local function unwrap(p) return try(function() return p:get() end) end

-- ===== the pal's own data =====
-- "CHROME_Chrome3" -> "CHROME_Chrome"; nil for a passive that isn't one of ours.
local isClass = {}
for _, c in ipairs(CONFIG.CLASS_PASSIVES) do isClass[c] = true end
local function classOf(passive)
    local c = passive and passive:match("^(.-)%d+$")
    return c and isClass[c] and c or nil
end
local function paramInfo(param)
    local sp = valid(param) and try(function() return param.SaveParameter end)
    if not sp then return nil end
    local id = try(function() return sp.CharacterID:ToString() end) or ""
    if id == "" or id == "None" then return nil end          -- players, empty data
    local owner, mine = nil, 0   -- owner = class of the first class passive; mine = how many of ours
    local classes = {}
    pcall(function()
        sp.PassiveSkillList:ForEach(function(_, e)
            local c = classOf(try(function() return e:get():ToString() end))
            owner = owner or c
            if c then classes[c] = true end
            if c == CONFIG.PASSIVE then mine = mine + 1 end
        end)
    end)
    local uncontained = rule.applies(classes)   -- all four classes: none owns the body, none adds its effect
    if uncontained then owner = rule.OWNER end
    local body = owner == CONFIG.PASSIVE
    return { id = id, owner = owner, body = body, effect = not uncontained and mine >= (body and 2 or 1) }
end
local function palInfo(char)
    return paramInfo(try(function() return char.CharacterParameterComponent.IndividualParameter end))
end

-- ===== loading your assets from the pak (same way as ChromeUI loads its widgets) =====
local loadLogged = {}
local function mkName(str)
    local ok, UEHelpers = pcall(require, "UEHelpers")
    if ok and UEHelpers and UEHelpers.FindOrAddFName then return UEHelpers.FindOrAddFName(str) end
    return FName(str)
end
local function loadAsset(name)
    local package = CONFIG.FOLDER .. "/" .. name
    local m = try(function() return StaticFindObject(package .. "." .. name) end)
    if valid(m) then return m end
    if loadLogged[name] == "missing" then return nil end   -- not in the pak: don't search again
    local helpers = try(function() return StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers") end)
    pcall(function() helpers:GetAssetRegistry():ScanPathsSynchronous({ CONFIG.FOLDER .. "/" }, true) end)  -- own pcall (errors even when it works)
    pcall(function() m = helpers:GetAsset({ PackageName = mkName(package), AssetName = mkName(name) }) end)
    if not loadLogged[name] and not valid(m) then
        log(name .. " NOT found: pak not in ~mods, or FOLDER / name doesn't match Unreal")
    end
    loadLogged[name] = valid(m) and "loaded" or "missing"
    return valid(m) and m or nil
end

-- ===== putting the Vibrant look on, and taking it off again =====
-- What we swapped is remembered by the pal's PATH and material PATHS (strings, never objects):
--   orig[slot] = the game's material, to put back if the pal stops being Vibrant,
--   ours[slot] = { from = game material path, mid = our copy's path }: reused when the game puts
--                that SAME material back (the menu preview mesh shows other pals too, so a copy
--                made from another material is never reused).
local swapped = {}   -- [mesh path] = { orig = {}, ours = {} }
local function chainHas(mat, words)
    local cur = mat
    for _ = 1, 5 do
        if not valid(cur) then return false end
        local n = objName(cur)
        for _, k in ipairs(words) do if n:find(k, 1, true) then return true end end
        cur = try(function() return cur.Parent end)
    end
    return false
end
local function keepSlot(mat) return chainHas(mat, CONFIG.KEEP) end
local function isOurs(mat)
    return chainHas(mat, { CONFIG.MATERIAL, CONFIG.FACE and CONFIG.FACE.MATERIAL or CONFIG.MATERIAL,
                           CONFIG.BROW and CONFIG.BROW.MATERIAL or CONFIG.MATERIAL })
end

-- Another class mod's look (its owner takes it off itself; we never copy from it).
local function isOtherClass(mat) return chainHas(mat, CONFIG.CLASS_MATERIALS) and not isOurs(mat) end

-- A texture the game's material uses for `name`: asked directly (the game's materials are
-- dynamic copies, which answer this), else read from the instance chain's own list.
local function textureOf(mat, name, ownOnly)
    local t = not ownOnly and try(function() return mat:K2_GetTextureParameterValue(FName(name)) end)
    if t and valid(t) then return t end
    local cur = mat
    for _ = 1, 5 do
        if not valid(cur) then return nil end
        local hit
        pcall(function()
            cur.TextureParameterValues:ForEach(function(_, e)
                local v = e:get()
                if not hit and v.ParameterInfo.Name:ToString() == name and valid(v.ParameterValue) then hit = v.ParameterValue end
            end)
        end)
        if hit then return hit end
        cur = try(function() return cur.Parent end)
    end
    return nil
end

local copyLogged = {}
local function makeCopy(mesh, gameMat, id, matName, textures, vectors, own, scalars)
    local base = loadAsset(matName)
    local lib = try(function() return StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary") end)
    if not (base and valid(lib)) then return nil end
    local mid
    pcall(function() mid = lib:CreateDynamicMaterialInstance(mesh, base, FName("None"), 0) end)
    if not valid(mid) then return nil end
    local got = {}
    for _, name in ipairs(textures) do
        local t = textureOf(gameMat, name)
        if t then
            pcall(function() mid:SetTextureParameterValue(FName(name), t) end)
            got[#got + 1] = name
        end
    end
    for _, name in ipairs(vectors or {}) do
        local c = try(function()
            local v = gameMat:K2_GetVectorParameterValue(FName(name))
            return { R = v.R, G = v.G, B = v.B, A = v.A }
        end)
        if c then
            pcall(function() mid:SetVectorParameterValue(FName(name), c) end)
            got[#got + 1] = name
        end
    end
    for _, name in ipairs(own or {}) do
        local t = textureOf(gameMat, name, true)
        if t then
            pcall(function() mid:SetTextureParameterValue(FName(name), t) end)
            got[#got + 1] = name
        end
    end
    for _, name in ipairs(scalars or {}) do
        local v = tonumber(try(function() return gameMat:K2_GetScalarParameterValue(FName(name)) end))
        if v and v ~= 0 then
            pcall(function() mid:SetScalarParameterValue(FName(name), v) end)
            got[#got + 1] = name .. "=" .. string.format("%.2f", v)
        end
    end
    local source = objName(try(function() return gameMat.Parent end))
    return mid
end

-- Puts the Vibrant look on every slot of a mesh except the kept ones. Returns how many slots
-- changed, how many were kept and how many still wear another class.
local function dressMesh(mesh, id)
    local n = try(function() return mesh:GetNumMaterials() end) or 0
    if n == 0 or not loadAsset(CONFIG.MATERIAL) then return nil end
    local mpath = fullPath(mesh)
    local rec = swapped[mpath] or { orig = {}, ours = {} }
    swapped[mpath] = rec
    local count, kept, others = 0, 0, 0
    local F, B = CONFIG.FACE, CONFIG.BROW
    for i = 0, n - 1 do
        local cur = try(function() return mesh:GetMaterial(i) end)
        if valid(cur) and isOtherClass(cur) then
            others = others + 1
        elseif valid(cur) and not isOurs(cur) then
            local brow = chainHas(cur, CONFIG.BROW_SLOTS)
            local face = not brow and keepSlot(cur)
            if (face and not (F and loadAsset(F.MATERIAL))) or (brow and not (B and loadAsset(B.MATERIAL))) or not textureOf(cur, "Base Texture") then
                kept = kept + 1
            else
                local from = fullPath(cur)
                rec.orig[i] = from
                local o = rec.ours[i]
                local mine = o and o.from == from and try(function() return StaticFindObject(o.mid) end)
                if not valid(mine) then
                    if face then mine = makeCopy(mesh, cur, id, F.MATERIAL, F.TEXTURES, F.VECTORS)
                    elseif brow then mine = makeCopy(mesh, cur, id, B.MATERIAL, CONFIG.TEXTURES, B.VECTORS, CONFIG.OWN_TEXTURES, CONFIG.SCALARS)
                    else mine = makeCopy(mesh, cur, id, CONFIG.MATERIAL, CONFIG.TEXTURES, nil, CONFIG.OWN_TEXTURES, CONFIG.SCALARS) end
                    rec.ours[i] = valid(mine) and { from = from, mid = fullPath(mine) } or nil
                end
                if valid(mine) then
                    pcall(function() mesh:SetMaterial(i, mine) end)
                    count = count + 1
                    if face or brow then
                        rec.faces = rec.faces or {}
                        rec.faces[i] = { game = from, mine = fullPath(mine), brow = brow }
                    end
                end
            end
        end
    end
    return count, kept, others
end
local function undressMesh(mesh)
    local mpath = fullPath(mesh)
    local rec = mpath and swapped[mpath]
    if not rec then return false end
    for i, matPath in pairs(rec.orig) do
        local orig = try(function() return StaticFindObject(matPath) end)
        -- only where our look is still on (the game or the new class may have replaced it already)
        if valid(orig) and isOurs(try(function() return mesh:GetMaterial(i) end)) then
            pcall(function() mesh:SetMaterial(i, orig) end)
        end
    end
    swapped[mpath] = nil
    return true
end

-- ===== the aura =====
-- The aura is attached to the pal's body, so it moves with it and vanishes with it. What we
-- attached is remembered by PATH (strings), so it can be taken off if the pal stops being
-- Vibrant.
local auras = {}   -- [char path] = { aura component path }
local function hasAura(path)
    local list = auras[path]
    if not list then return false end
    for _, p in ipairs(list) do
        if not valid(try(function() return StaticFindObject(p) end)) then return false end
    end
    return true
end
local function removeAura(path)
    for _, p in ipairs(auras[path] or {}) do
        local c = try(function() return StaticFindObject(p) end)
        if valid(c) then pcall(function() c:K2_DestroyComponent(c) end) end
    end
    auras[path] = nil
end
-- The game's own material of a slot, read from the mesh asset (for bodies that wear a class look).
local function assetMaterial(mesh, i)
    local a = try(function() return mesh:GetSkeletalMeshAsset() end)
    if not valid(a) then a = try(function() return mesh.SkeletalMesh end) end
    local m = valid(a) and try(function() return a.Materials[i + 1].MaterialInterface end)
    return valid(m) and m or nil
end
-- The first body texture of the pal (face and brow slots skipped), whoever owns its body now.
local function bodyTexture(mesh)
    for i = 0, (try(function() return mesh:GetNumMaterials() end) or 0) - 1 do
        local mat = try(function() return mesh:GetMaterial(i) end)
        if valid(mat) and chainHas(mat, CONFIG.CLASS_MATERIALS) then mat = assetMaterial(mesh, i) end
        if valid(mat) and not keepSlot(mat) and not chainHas(mat, CONFIG.BROW_SLOTS) then
            local t = textureOf(mat, "Base Texture")
            if t then return t end
        end
    end
    return nil
end
local function addAura(char, path, info)
    local A = CONFIG.AURA
    if not A or hasAura(path) then return end
    removeAura(path)   -- leftovers of a half-built aura
    local system = loadAsset(A.SYSTEM)
    local lib = try(function() return StaticFindObject("/Script/Niagara.Default__NiagaraFunctionLibrary") end)
    local root = try(function() return char:K2_GetRootComponent() end)
    local mesh = try(function() return char.Mesh end)
    if not (system and valid(lib) and valid(root) and valid(mesh)) then return end
    -- Body box of the mesh (world space): its middle is where the aura sits.
    local kit = try(function() return StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end)
    local origin, extent = {}, {}
    local ok, err = pcall(function() kit:GetComponentBounds(mesh, origin, extent, {}) end)
    local ox, oy, oz = tonumber(origin.X), tonumber(origin.Y), tonumber(origin.Z)
    local ex, ey, ez = tonumber(extent.X), tonumber(extent.Y), tonumber(extent.Z)
    if not (ox and ex) then
        log(info.id .. ": aura skipped, body size unreadable (" .. tostring(err) .. ")")
        return
    end
    local half = math.max(ex, ey, ez)
    local boost = math.max(1, math.min(A.BOOST.MAX, (half / A.BOOST.SIZE) ^ A.BOOST.POWER))
    local comp
    pcall(function()
        comp = lib:SpawnSystemAttached(system, root, FName("None"), { X = ox, Y = oy, Z = oz },
            { Pitch = 0, Yaw = 0, Roll = 0 },
            1,       -- placed at the body's middle (world position), then follows the pal
            false,   -- don't auto destroy
            false,   -- activate after the size is set
            0,       -- no pooling
            false)
    end)
    if not valid(comp) then return end
    pcall(function() comp:SetVariableFloat(FName("User.SpawnBoost"), boost) end)
    -- the engine wants the name with or without "User." depending on version: give both
    for _, name in ipairs({ A.MESH_PARAM, "User." .. A.MESH_PARAM }) do
        local ok, err = pcall(function() lib:OverrideSystemUserVariableSkeletalMeshComponent(comp, name, mesh) end)
        if not ok then log(info.id .. ": aura mesh as '" .. name .. "' FAILED: " .. tostring(err)) end
    end
    local base, texture = loadAsset(A.PAL_MATERIAL), bodyTexture(mesh)
    if base and texture then
        local matLib = try(function() return StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary") end)
        local mid = try(function() return matLib:CreateDynamicMaterialInstance(comp, base, FName("None"), 0) end)
        if valid(mid) then
            local ok, err = pcall(function()
                mid:SetTextureParameterValue(FName("Base Texture"), texture)
                comp:SetVariableMaterial(FName("User." .. A.MATERIAL_PARAM), mid)
            end)
            if not ok then log(info.id .. ": aura colors FAILED: " .. tostring(err)) end
        end
    end
    pcall(function() comp:Activate(true) end)
    auras[path] = { fullPath(comp) }
    visible.follow(char, comp)
end

-- ===== the two steps =====
local retries = {}   -- [char path] = how often we waited for another class's look to come off
local function check(char, why)
    if not valid(char) then return end
    local path = fullPath(char)
    local info = path and palInfo(char)
    if not info then return end
    -- EFFECT: see the top of this file
    if info.effect then
        addAura(char, path, info)
    elseif auras[path] then
        removeAura(path)
    end
    -- BODY: this class is the first one in the list
    local mesh = try(function() return char.Mesh end)
    if not valid(mesh) then return end
    if not info.body then
        retries[path] = nil
        undressMesh(mesh)
        return
    end
    local count, kept, others = dressMesh(mesh, info.id)
    -- The body just changed class and the old class mod hasn't put the game's materials back yet:
    -- look again a moment later, 3 times at most.
    if count and others > 0 and (retries[path] or 0) < 3 then
        retries[path] = (retries[path] or 0) + 1
        ExecuteInGameThreadWithDelay(100, function()
            local ok, err = pcall(function() check(StaticFindObject(path), "body changed class") end)
            if not ok then log("check error (body changed class): " .. tostring(err)) end
        end)
    else
        retries[path] = nil
    end
end

-- ===== MENU PREVIEW (the 3D pal in the party screen and pal box) =====
-- The game draws it with a separate preview actor that only knows the pal's species, and clears
-- that mesh's materials each time it shows a new pal (ClearOverrideMaterials). Right after that,
-- the pal shown is read from the open menu's own data, and the mesh gets the Vibrant look if that
-- pal has a Vibrant body and the mesh really is that species. The game's next clear puts its own look back.
local function isLive(w)
    local n = valid(w) and objName(w) or ""
    return n ~= "" and n:sub(1, 9) ~= "Default__" and try(function() return w:IsVisible() end) == true
end
local function hop(o, f) if not valid(o) then return nil end local v = try(function() return f(o) end); return valid(v) and v or nil end
-- Anything a menu points at, turned into the pal's data (stored properties first, calls last).
local function paramOf(o)
    if not valid(o) then return nil end
    if className(o) == "PalIndividualCharacterParameter" then return o end
    return hop(o, function(x) return x.CurrentBoundParameter end)
        or hop(o, function(x) return x.ReplicateIndividualParameter end)
        or hop(o, function(x) return x.TargetSlot.ReplicateIndividualParameter end)
        or hop(o, function(x) return x:TryGetIndividualParameter() end)
end
local MENU_PALS = {   -- open menu class -> member that holds the pal it shows
    { "WBP_MainMenu_Pal_00_C", "CachedIndividualHandle" },   -- party / status screen
    { "WBP_PalStorageMenu_C",  "CachedLastHoveredSlot" },    -- pal box (hovered pal)
}
local function menuPals()
    local list = {}
    for _, m in ipairs(MENU_PALS) do
        for _, w in ipairs(FindAllOf(m[1]) or {}) do
            if isLive(w) then
                local info = paramInfo(paramOf(try(function() return w[m[2]] end)))
                if info then list[#list + 1] = info end
            end
        end
    end
    return list
end
local function meshAssetName(mesh)
    local a = try(function() return mesh:GetSkeletalMeshAsset() end)
    if not valid(a) then a = try(function() return mesh.SkeletalMesh end) end
    if not valid(a) then a = try(function() return mesh.SkinnedAsset end) end
    return valid(a) and objName(a) or ""
end
local function species(id) return (id:gsub("^BOSS_", "")):lower() end
local function checkPreview(mesh)
    if not valid(mesh) then return end
    local meshName = meshAssetName(mesh):lower()
    for _, info in ipairs(menuPals()) do
        if info.body and meshName ~= "" and meshName:find(species(info.id), 1, true) then
            local count, kept = dressMesh(mesh, info.id)
            return
        end
    end
end
local previewQueue = {}
local previewHandle = MakeActionHandle()
local function runPreviewQueue()
    local q = previewQueue
    previewQueue = {}
    for path in pairs(q) do
        local ok, err = pcall(function() checkPreview(StaticFindObject(path)) end)
        if not ok then log("preview error: " .. tostring(err)) end
    end
end
local okPreview, errPreview = pcall(function()
    RegisterHook("/Script/Pal.PalUIInframeRenderer:ClearOverrideMaterials", function(self, mesh)
        local path = fullPath(unwrap(mesh))
        if not path then return end
        previewQueue[path] = true
        ExecuteInGameThreadWithDelay(previewHandle, 1, runPreviewQueue)
    end)
end)
if not okPreview then log("hook PalUIInframeRenderer:ClearOverrideMaterials FAILED: " .. tostring(errPreview)) end

-- ===== expressions =====
-- Every pal's eye picture is a 2 x 4 grid of faces. The game shows a face by sliding the
-- picture to its square (UVOffset0). It doesn't do that for our face material, so this script
-- follows which face the game asks for and slides OUR face material to that square.
-- Squares (left/right column, row from top), checked against the game's own values:
local CELLS = {
    [1] = { 0.0, 0.00 },   -- Default (open)
    [5] = { 0.5, 0.00 },   -- Smile (from the picture, not yet seen in game)
    [3] = { 0.0, 0.25 },   -- HalfClose (game value seen)
    [6] = { 0.5, 0.25 },   -- Anger (game value seen)
    [2] = { 0.0, 0.50 },   -- Close (game value seen)
    [7] = { 0.5, 0.50 },   -- Trouble, teary (game value seen)
    [4] = { 0.0, 0.75 },   -- Pain (from the picture, not yet seen in game)
    [8] = { 0.5, 0.75 },   -- GuruGuru, swirl (game value seen)
}
local function cell(eye)
    local c = CELLS[tonumber(eye) or 1] or CELLS[1]
    return c[1], c[2]
end
local faceState = {}    -- pal path -> { default = eye type, now = eye type }
local function setFace(path, fname, a1)
    local st = faceState[path] or { default = 1, now = 1 }
    faceState[path] = st
    local eye = tonumber(a1 and try(function() return a1:get() end)) or 0
    if fname == "SetDefaultLayer" then
        if eye > 0 then st.default = eye end
        st.now = st.default
    elseif fname == "ChangeDefaultFacial" then
        st.now = st.default
    elseif fname == "ChangeEyeAndMouthMesh" or fname == "ChangeEye_ForMontageNotify" then
        st.now = (eye > 0) and eye or st.default
    end
end
local function applyFace(path)
    local char = try(function() return StaticFindObject(path) end)
    if not valid(char) then faceState[path] = nil return end
    local st = faceState[path]
    if not st then return end
    local mesh = try(function() return char.Mesh end)
    local rec = swapped[fullPath(mesh) or ""]
    local x, y = cell(st.now)
    if rec and rec.faces then
        -- only the EYE slot slides (the mouth has its own picture and its own faces)
        local fc = try(function() return char:GetComponentByClass(StaticFindObject("/Script/Pal.PalFacialComponent")) end)
        local eyeSlot = valid(fc) and try(function() return fc.MainModule.EyeMaterialIndex end)
        for slot, link in pairs(rec.faces) do
          if link.brow then
            local mine = try(function() return StaticFindObject(link.mine) end)
            if valid(mine) then
                pcall(function() mine:SetVectorParameterValue(FName("UVOffset1"), { R = -x, G = -y, B = 0, A = 0 }) end)
            end
          elseif slot == eyeSlot then
            local mine = try(function() return StaticFindObject(link.mine) end)
            if valid(mine) then
                -- AddUV kept at 0 in case a face material still adds it in
                pcall(function() mine:SetVectorParameterValue(FName("UVOffset0"), { R = x, G = y, B = 0, A = 0 }) end)
                pcall(function() mine:SetVectorParameterValue(FName("UVOffset0 AddUV"), { R = 0, G = 0, B = 0, A = 0 }) end)
            end
          end
        end
    end
end
local faceQueue = {}
local faceHandle = MakeActionHandle()
local function runFaceQueue()
    local q = faceQueue
    faceQueue = {}
    for path in pairs(q) do pcall(applyFace, path) end
end
for _, fname in ipairs({ "SetDefaultLayer", "ChangeDefaultFacial", "ChangeEyeAndMouthMesh", "ChangeEye_ForMontageNotify" }) do
    local ok, err = pcall(function()
        RegisterHook("/Script/Pal.PalFacialComponent:" .. fname, function(self, a1)
            local char = try(function() return unwrap(self):GetOwner() end)
            local path = valid(char) and fullPath(char)
            if not path then return end
            setFace(path, fname, a1)
            faceQueue[path] = true
            ExecuteInGameThreadWithDelay(faceHandle, 1, runFaceQueue)
        end)
    end)
    if not ok then log("hook PalFacialComponent:" .. fname .. " FAILED: " .. tostring(err)) end
end

-- ===== HOOKS =====
-- A hook only notes WHICH pal (by path) and why; the check runs on the game thread right after
-- the game's function has finished. Several hooks in the same moment give one check per pal.
local queue = {}
local queueHandle = MakeActionHandle()
local function runQueue()
    local q = queue
    queue = {}
    for path, why in pairs(q) do
        local ok, err = pcall(function() check(StaticFindObject(path), why) end)
        if not ok then log("check error (" .. why .. "): " .. tostring(err)) end
    end
end
local function want(char, why)
    local path = valid(char) and fullPath(char)
    if not path then return end
    queue[path] = queue[path] or why
    ExecuteInGameThreadWithDelay(queueHandle, 1, runQueue)
end
local fromComponent = function(comp) return try(function() return comp:GetOwner() end) end
local fromParam     = function(param) return try(function() return param.IndividualActor end) end
local fromChar      = function(char) return char end

local HOOKS = {
    -- body linked to its data (every game: host, server and each player)
    { "/Script/Pal.PalCharacterParameterComponent:OnInitialize_AfterSetIndividualParameter", fromComponent },
    -- data arrived or changed over the network (players on a server)
    { "/Script/Pal.PalCharacterParameterComponent:OnRep_IndividualParameter", fromComponent },
    { "/Script/Pal.PalIndividualCharacterParameter:OnRep_SaveParameter", fromParam },
    { "/Script/Pal.PalIndividualCharacterParameter:OnRep_IndividualActor", fromParam },
    -- passive list changed on this game (host / solo, e.g. UncontainedSpawn adding Vibrant)
    { "/Script/Pal.PalIndividualCharacterParameter:AddPassiveSkill", fromParam },
    { "/Script/Pal.PalIndividualCharacterParameter:RemovePassiveSkill", fromParam },
    -- the game re-applying a pal's skin (could put its own materials back)
    { "/Script/Pal.PalMonsterCharacter:RefreshSkin", fromChar },
}
for _, h in ipairs(HOOKS) do
    local fn, toChar = h[1], h[2]
    local short = fn:match("%.(.+)$")
    local ok, err = pcall(function()
        RegisterHook(fn, function(self) want(toChar(unwrap(self)), short) end)
    end)
    if not ok then log("hook " .. short .. " FAILED: " .. tostring(err)) end
end

