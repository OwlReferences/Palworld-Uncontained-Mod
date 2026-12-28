-- UncontainedSkin 0.0.7: the look of a pal that has a passive of EVERY class (uncontained_rule.lua).
--   BODY    black, with a teal core glowing inside (MI_UncontainedInside).
--   BROWS   separate brows/lashes some pals have: the same black (MI_UncontainedBrow).
--   CRYSTAL crystals and shells made of the game's own crystal material get the black too.
--   FACE    eyes and mouth keep the game's look.
--   HEXAGONS a second mesh (Suit_<name of the pal's own mesh>) that follows the pal's bones; the
--           flipping happens in its material (MI_UncontainedPlate). Species without one: no hexagons.
-- Every player's own game decides from the pal's OWN data in memory (its passive list), so on a
-- server each player who has this mod sees it.
-- The 3D pal in the menus (party screen, pal box) gets the same black body and hexagons.

local CONFIG = {
    CLASS_PASSIVES = { "CHROME_Chrome", "FAERIE_Faerie", "MURK_Murk", "VIBRANT_Vibrant" },
    -- The body, face and brow materials of all four classes, to tell them from the game's own.
    CLASS_MATERIALS = { "MI_ChromePal", "MI_ChromeBrow", "MI_FaeriePal", "MI_FaerieFace", "MI_FaerieBrow",
                        "MI_MurkPal", "MI_MurkFace", "MI_MurkBrow", "MI_VibrantPal", "MI_VibrantFace", "MI_VibrantBrow",
                        "MI_UncontainedInside", "MI_UncontainedFace", "MI_UncontainedBrow" },

    MATERIAL = "MI_UncontainedInside",
    -- Slots that use the game's crystal material, which has no "Base Texture": Snock Terra's shell and
    -- the crystals of Panthalus, Selyne, Pierdon Cryst and Beakon Cryst. Flames, smoke and stars have
    -- no "Base Texture" either and stay as the game has them.
    CRYSTALS = { "MI_ElecSnail_Ground_Extra", "MI_KingWhale_Extra02", "MI_MoonQueen_Extra",
                 "MI_RockBeast_Ice_Extra_2", "MI_ThunderBird_Ice_Extra" },
    KEEP = { "CharacterEyeBase" },                    -- game materials of the face (eyes AND mouth)
    -- Separate brows/lashes: they hold the brows of ALL faces at once, one per square of the 2 x 4
    -- face grid on UV channel 1. The brow material shows only the top left square and the script
    -- slides the wanted brow there with UVOffset1. Not in the pak = brows stay vanilla.
    BROW_SLOTS = { "_Brow", "CharacterBrowBase" },
    BROW = { MATERIAL = "MI_UncontainedBrow", VECTORS = { "UVOffset1" } },
    SUIT = { PREFIX = "Suit_", MATERIAL = "MI_UncontainedPlate", TEXTURE = "Base Texture", STYLES = 3 },
}

local log = require("log")("UncontainedSkin")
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
    local classes = {}
    pcall(function()
        sp.PassiveSkillList:ForEach(function(_, e)
            local c = classOf(try(function() return e:get():ToString() end))
            if c then classes[c] = true end
        end)
    end)
    return { id = id, param = param, body = rule.applies(classes) }
end
local function palInfo(char)
    return paramInfo(try(function() return char.CharacterParameterComponent.IndividualParameter end))
end

-- Which spreading style a pal has, and its own random numbers: from the ID the game gave this one
-- pal, so every player sees the same and it stays the same.
local function palSeed(param)
    local g = param.IndividualId.InstanceId
    local h = 0
    for _, v in ipairs({ g.A, g.B, g.C, g.D }) do
        h = ((h ~ (v & 0xffffffff)) * 0x9e3779b1) & 0xffffffff
        h = h ~ (h >> 15)
    end
    return (h >> 16) % CONFIG.SUIT.STYLES, h & 0xffff
end

local loadAsset = rule.load

-- ===== putting the look on, and taking it off again =====
-- What we swapped is remembered by the pal's PATH and material PATHS (strings, never objects):
--   orig[slot] = the game's material, to put back if the pal stops being Uncontained,
--   ours[slot] = { from = game material path, mid = our copy's path }: reused when the game puts
--                that SAME material back (the menu preview mesh shows other pals too, so a copy
--                made from another material is never reused).
local swapped = {}   -- [mesh path] = { orig = {}, ours = {}, suit = { comp, asset } }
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
    return chainHas(mat, { CONFIG.MATERIAL, CONFIG.BROW.MATERIAL })
end

-- Another class mod's look (its owner takes it off itself; we never copy from it).
local function isOtherClass(mat) return chainHas(mat, CONFIG.CLASS_MATERIALS) and not isOurs(mat) end

-- A texture the game's material uses for `name`: asked directly (the game's materials are
-- dynamic copies, which answer this), else read from the instance chain's own list.
local function textureOf(mat, name)
    local t = try(function() return mat:K2_GetTextureParameterValue(FName(name)) end)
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

local function makeCopy(mesh, gameMat, matName, vectors)
    local base = loadAsset(matName)
    local lib = try(function() return StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary") end)
    if not (base and valid(lib)) then return nil end
    local mid
    pcall(function() mid = lib:CreateDynamicMaterialInstance(mesh, base, FName("None"), 0) end)
    if not valid(mid) then return nil end
    for _, name in ipairs(vectors or {}) do
        local c = try(function()
            local v = gameMat:K2_GetVectorParameterValue(FName(name))
            return { R = v.R, G = v.G, B = v.B, A = v.A }
        end)
        if c then pcall(function() mid:SetVectorParameterValue(FName(name), c) end) end
    end
    return mid
end

-- The menus replace some crystals by a version made for the menu picture ("_ForUICapture"). Whether such
-- a slot goes black is decided by the pal's own material, so the menu shows what the world shows.
local function ownMaterial(mesh, i, cur)
    if not chainHas(cur, { "_ForUICapture" }) then return cur end
    local own = try(function() return mesh:GetSkeletalMeshAsset().Materials[i + 1].MaterialInterface end)
    return valid(own) and own or cur
end

-- Puts the Uncontained look on every slot of a mesh except the kept ones. Returns how many slots
-- changed, how many were kept and how many still wear another class.
local function dressMesh(mesh)
    local n = try(function() return mesh:GetNumMaterials() end) or 0
    if n == 0 or not loadAsset(CONFIG.MATERIAL) then return nil end
    local mpath = fullPath(mesh)
    local rec = swapped[mpath] or { orig = {}, ours = {} }
    swapped[mpath] = rec
    local count, kept, others = 0, 0, 0
    local B = CONFIG.BROW
    for i = 0, n - 1 do
        local cur = try(function() return mesh:GetMaterial(i) end)
        if valid(cur) and isOtherClass(cur) then
            others = others + 1
        elseif valid(cur) and not isOurs(cur) then
            local own = ownMaterial(mesh, i, cur)
            local brow = chainHas(cur, CONFIG.BROW_SLOTS)
            if (not brow and keepSlot(cur)) or (brow and not loadAsset(B.MATERIAL)) or not (textureOf(own, "Base Texture") or chainHas(own, CONFIG.CRYSTALS)) then
                kept = kept + 1
            else
                local from = fullPath(cur)
                rec.orig[i] = from
                local o = rec.ours[i]
                local mine = o and o.from == from and try(function() return StaticFindObject(o.mid) end)
                if not valid(mine) then
                    if brow then mine = makeCopy(mesh, cur, B.MATERIAL, B.VECTORS)
                    else mine = makeCopy(mesh, cur, CONFIG.MATERIAL) end
                    rec.ours[i] = valid(mine) and { from = from, mid = fullPath(mine) } or nil
                end
                if valid(mine) then
                    pcall(function() mesh:SetMaterial(i, mine) end)
                    count = count + 1
                    if brow then
                        rec.brows = rec.brows or {}
                        rec.brows[i] = fullPath(mine)
                    end
                end
            end
        end
    end
    return count, kept, others
end

-- ===== the hexagons =====
local SNAP, NO_COLLISION = 2, 0   -- EAttachmentRule.SnapToTarget, ECollisionEnabled.NoCollision
local function removeSuit(rec)
    local comp = rec.suit and try(function() return StaticFindObject(rec.suit.comp) end)
    rec.suit = nil
    if valid(comp) then comp:K2_DestroyComponent(comp) end
end
local function bodyTexture(rec)
    local other
    for _, matPath in pairs(rec.orig) do
        local mat = StaticFindObject(matPath)
        if valid(mat) and not chainHas(mat, CONFIG.BROW_SLOTS) then
            local t = textureOf(mat, CONFIG.SUIT.TEXTURE)
            if t and chainHas(mat, { "_Body" }) then return t end   -- the skin itself before crystals and wings
            other = other or t
        end
    end
    return other
end
-- actor = what the hexagons are added to (the pal, or the menu's preview actor); param = the pal's data.
-- Returns the new hexagon component, or nil when there was nothing to do.
local function addSuit(actor, mesh, param)
    local rec = swapped[fullPath(mesh)]
    local own = mesh:GetSkeletalMeshAsset()
    if not (rec and next(rec.orig) and valid(own)) then return nil end
    local name = CONFIG.SUIT.PREFIX .. objName(own)
    if rec.suit then
        if rec.suit.asset == name and valid(StaticFindObject(rec.suit.comp)) then return nil end
        removeSuit(rec)
    end
    local asset, base = loadAsset(name), loadAsset(CONFIG.SUIT.MATERIAL)
    if not (asset and base) then return nil end
    local comp = actor:AddComponentByClass(StaticFindObject("/Script/Engine.SkeletalMeshComponent"), true,
        { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = { X = 0, Y = 0, Z = 0 }, Scale3D = { X = 1, Y = 1, Z = 1 } }, false)
    if not valid(comp) then error("the game gave no component for the hexagons") end
    rec.suit = { comp = fullPath(comp), asset = name }
    comp:SetCollisionEnabled(NO_COLLISION)
    comp:SetCastShadow(false)                  -- the body underneath already casts one
    comp:SetReceivesDecals(false)
    comp.bUseBoundsFromLeaderPoseComponent = true
    comp:SetSkinnedAssetAndUpdate(asset, true)
    comp:K2_AttachToComponent(mesh, FName("None"), SNAP, SNAP, SNAP, false)
    comp:SetLeaderPoseComponent(mesh, true, false)
    local lib = StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary")
    local mid = lib:CreateDynamicMaterialInstance(comp, base, FName("None"), 0)
    local style, seed = palSeed(param)
    mid:SetScalarParameterValue(FName("Style"), style)
    mid:SetScalarParameterValue(FName("Seed"), seed)
    local t = bodyTexture(rec)
    if t then mid:SetTextureParameterValue(FName(CONFIG.SUIT.TEXTURE), t) end
    comp:SetMaterial(0, mid)
    return comp
end

local function undressMesh(mesh)
    local mpath = fullPath(mesh)
    local rec = mpath and swapped[mpath]
    if not rec then return false end
    removeSuit(rec)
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

-- ===== the check =====
local retries = {}   -- [char path] = how often we waited for a class's look to come off
local function check(char, why)
    if not valid(char) then return end
    local path = fullPath(char)
    local info = path and palInfo(char)
    local mesh = info and try(function() return char.Mesh end)
    if not valid(mesh) then return end
    if not info.body then
        retries[path] = nil
        undressMesh(mesh)
        return
    end
    local count, kept, others = dressMesh(mesh)
    if count then
        local ok, suit = pcall(addSuit, char, mesh, info.param)
        if not ok then log(info.id .. ": hexagons FAILED: " .. tostring(suit))
        elseif suit then visible.follow(char, suit) end
    end
    -- The class that wore the body until now hasn't put the game's materials back yet: look again
    -- a moment later, 3 times at most.
    if count and others > 0 and (retries[path] or 0) < 3 then
        retries[path] = (retries[path] or 0) + 1
        ExecuteInGameThreadWithDelay(100, function()
            local ok, err = pcall(function() check(StaticFindObject(path), "body changed class") end)
            if not ok then log("check error (body changed class): " .. tostring(err)) end
        end)
        return
    end
    retries[path] = nil
end

-- ===== MENU PREVIEW (the 3D pal in the party screen and pal box) =====
-- The game draws it with a separate preview actor that only knows the pal's species. For each pal it
-- shows, it clears that actor's materials (ClearOverrideMaterials) and the last pal's extra pieces
-- (ClearAttachedMeshes). Right after that, the pal shown is read from the open menu's own data.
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
-- The four-class pal an open menu shows on this mesh, or nil.
local function menuPal(mesh)
    local name = objName(try(function() return mesh:GetSkeletalMeshAsset() end)):lower()
    if name == "" then return nil end
    for _, m in ipairs(MENU_PALS) do
        for _, w in ipairs(FindAllOf(m[1]) or {}) do
            local info = isLive(w) and paramInfo(paramOf(try(function() return w[m[2]] end)))
            if info and name:find((info.id:gsub("^BOSS_", "")):lower(), 1, true) then
                return info.body and info or nil
            end
        end
    end
    return nil
end
-- The preview camera may draw only the pieces on its own list (as with the game's extra pieces, which
-- SetupAttachedMeshes puts there), and its lights may reach only certain lighting channels.
local SHOW_ONLY_LIST = 2   -- ESceneCapturePrimitiveRenderMode.PRM_UseShowOnlyList
local function showInPreview(renderer, mesh, suit)
    local c = mesh.LightingChannels
    suit:SetLightingChannels(c.bChannel0, c.bChannel1, c.bChannel2)
    local camera = renderer.SceneCaptureComponent2D
    if valid(camera) and camera.PrimitiveRenderMode == SHOW_ONLY_LIST then camera:ShowOnlyComponent(suit) end
end
local function checkPreview(mesh)
    if not valid(mesh) then return end
    local rec = swapped[fullPath(mesh)]
    if rec then
        local old = rec.suit and StaticFindObject(rec.suit.comp)   -- it belonged to the pal shown before
        local renderer = mesh:GetOwner()
        local camera = valid(old) and valid(renderer) and renderer.SceneCaptureComponent2D
        if camera and valid(camera) then camera:RemoveShowOnlyComponent(old) end
        removeSuit(rec)
        for i in pairs(rec.orig) do
            if not isOurs(try(function() return mesh:GetMaterial(i) end)) then rec.orig[i] = nil end
        end
    end
    local info = menuPal(mesh)
    if not info then undressMesh(mesh) return end
    if not dressMesh(mesh) then return end
    local renderer = mesh:GetOwner()
    if not valid(renderer) then return end
    local suit = addSuit(renderer, mesh, info.param)
    if suit then showInPreview(renderer, mesh, suit) end
end
local previewQueue = {}
local previewHandle = MakeActionHandle()
local function runPreviewQueue()
    local q = previewQueue
    previewQueue = {}
    for path in pairs(q) do
        local ok, err = pcall(function() checkPreview(StaticFindObject(path)) end)
        if not ok then log("menu preview FAILED: " .. tostring(err)) end
    end
end
local function wantPreview(mesh)
    local path = valid(mesh) and fullPath(mesh)
    if not path then return end
    previewQueue[path] = true
    ExecuteInGameThreadWithDelay(previewHandle, 1, runPreviewQueue)
end
local PREVIEW_HOOKS = {
    ClearOverrideMaterials = function(_, mesh) return unwrap(mesh) end,
    ClearAttachedMeshes    = function(renderer) return try(function() return unwrap(renderer).SkeletalMesh end) end,
}
for fname, toMesh in pairs(PREVIEW_HOOKS) do
    local ok, err = pcall(function()
        RegisterHook("/Script/Pal.PalUIInframeRenderer:" .. fname, function(self, mesh) wantPreview(toMesh(self, mesh)) end)
    end)
    if not ok then log("hook PalUIInframeRenderer:" .. fname .. " FAILED: " .. tostring(err)) end
end

-- ===== brows follow the expression =====
-- The game shows one of 8 brows by sliding UVOffset1 on its own brow material. It doesn't do that
-- for ours, so this script follows which face the game asks for and slides our brow material.
-- Squares of the face grid (left/right column, row from top), checked against the game's own values:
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
    for _, brow in pairs(rec and rec.brows or {}) do
        local mine = try(function() return StaticFindObject(brow) end)
        if valid(mine) then
            pcall(function() mine:SetVectorParameterValue(FName("UVOffset1"), { R = -x, G = -y, B = 0, A = 0 }) end)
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
    -- passive list changed on this game (host / solo, e.g. UncontainedSpawn adding classes)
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

