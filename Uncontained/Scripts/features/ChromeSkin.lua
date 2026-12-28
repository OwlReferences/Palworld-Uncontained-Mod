-- ChromeSkin 0.0.11 (several classes on one pal, 5 numbered passives per class)
--   BODY    the FIRST class passive in the pal's list is a Chrome one: the Chrome materials go on.
--   EFFECT  another class owns the body and the pal has a Chrome passive, OR Chrome owns the body and
--           the pal has a second Chrome passive: the Niagara system is attached (once).
-- ChromeSkin 0.0.8 (0.0.6 + the separate brow/lash part some pals have gets its own chrome material)
-- Gives Chromatic pals a chrome body. Every player's own game decides it from the pal's OWN
-- data in memory (its passive list), so on a server each player who has this mod sees it.
-- Hooks only: when the game links a pal's body to its data (or that data changes), the
-- script checks that one pal. No polling.
-- The material comes from your pak (MyProject, same folder as the slot widgets).
-- Chromatic pals in the world also get an aura: a few thin silver arcs orbiting the body
-- (your Niagara system, one arc per copy, each copy tilted differently).
-- Also dresses the 3D pal preview in menus (party screen, pal box) when the pal shown there is
-- Chromatic.

local CONFIG = {
    PASSIVE = "CHROME_Chrome",   -- the Chrome passives, without their number (CHROME_Chrome1, 2, 3 ...)
    -- The passives of every class, without their number. The FIRST class passive in a pal's list
    -- owns its body. Keep this list the same in all four skin mods and all four UI mods.
    CLASS_PASSIVES = { "CHROME_Chrome", "FAERIE_Faerie", "MURK_Murk", "VIBRANT_Vibrant" },
    -- The body, face and brow materials of all four classes, to tell them from the game's own.
    CLASS_MATERIALS = { "MI_ChromePal", "MI_ChromeBrow", "MI_FaeriePal", "MI_FaerieFace", "MI_FaerieBrow",
                        "MI_MurkPal", "MI_MurkFace", "MI_MurkBrow", "MI_VibrantPal", "MI_VibrantFace", "MI_VibrantBrow",
                        "MI_UncontainedInside", "MI_UncontainedFace", "MI_UncontainedBrow" },
    FOLDER   = "/Game/Mods/ChromeSlotFx",        -- spelled exactly as in your Unreal project
    MATERIAL = "MI_ChromePal",                   -- your chrome material instance in FOLDER
    -- Material slots keep the game's look when the game material they use (or one it is built
    -- from) has one of these in its name. CharacterEyeBase = eyes AND mouth: the game moves
    -- those pictures to show expressions, so they stay vanilla.
    KEEP = { "CharacterEyeBase" },
    -- Slots with one of these in the name are separate brows/lashes. They hold the brows of ALL
    -- faces at once, one per square of the 2 x 4 face grid on UV channel 1. The brow material
    -- shows only the top left square and the script slides the wanted brow there with UVOffset1
    -- (the game does the same with its own). Not in the pak = brows stay vanilla.
    BROW_SLOTS = { "_Brow", "CharacterBrowBase" },
    BROW_MATERIAL = "MI_ChromeBrow",

    -- Aura: your Niagara system in FOLDER (one arc on a flat ring). One copy per line below,
    -- turned by these angles (degrees); Yaw also spreads the arcs around the circle.
    -- The arcs circle the CENTRE OF THE PAL'S BODY (its mesh bounds, not its feet).
    -- RADIUS = the body's biggest half-size x this (sets User.Radius). AURA = nil turns it off.
    AURA = {
        SYSTEM = "NS_ChromeAura",
        RADIUS = 1.2,
        -- Fixed arcs (used when RANDOM = false). Roll 180 flips an arc so it spins the other
        -- way. Size multiplies that arc's ring (1 = RADIUS).
        ARCS = {
            { Pitch =  65, Yaw =   0, Roll =   0, Size = 1.00 },
            { Pitch = -50, Yaw = 120, Roll = 180, Size = 1.15 },
            { Pitch =  15, Yaw = 240, Roll = 100, Size = 0.90 },
        },
        -- RANDOM = true: every Chromatic pal gets its own arrangement of COUNT arcs (new each
        -- time it appears): any tilt up to MAX_TILT degrees, random spin direction, sizes
        -- between SIZE_MIN and SIZE_MAX.
        RANDOM = true, COUNT = 3, MAX_TILT = 80, SIZE_MIN = 0.9, SIZE_MAX = 1.25,
    },

}

local log = require("log")("ChromeSkin")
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

-- ===== loading your material from the pak (same way as ChromeUI loads its widgets) =====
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
local function chromeMaterial() return loadAsset(CONFIG.MATERIAL) end

-- ===== putting chrome on, and taking it off again =====
-- What we swapped is remembered by the mesh's PATH and the original materials' PATHS (strings,
-- never objects), so the game's own materials can be put back if the pal stops being Chromatic.
local swapped = {}   -- [mesh path] = { [slot index] = original material path }
-- Looks through the material and the ones it is built from (the game wraps each in a dynamic
-- copy, so the real names are one or two levels up).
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
local function isOurs(mat) return chainHas(mat, { CONFIG.MATERIAL, CONFIG.BROW_MATERIAL }) end
-- Another class mod's look (its owner takes it off itself; we never copy from it).
local function isOtherClass(mat) return chainHas(mat, CONFIG.CLASS_MATERIALS) and not isOurs(mat) end
-- The chrome is one shared material, but each pal shows its own face, so a brow slot gets its own
-- copy of the brow material. Kept by PATH: brows[mesh path][slot] = { from = game material, mid = copy }
local brows = {}
local function browMaterial(mesh, i, gameMat)
    local base = loadAsset(CONFIG.BROW_MATERIAL)
    local mpath, from = fullPath(mesh), fullPath(gameMat)
    if not (base and mpath and from) then return nil end
    local rec = brows[mpath] or {}
    brows[mpath] = rec
    local mid = rec[i] and rec[i].from == from and try(function() return StaticFindObject(rec[i].mid) end)
    if valid(mid) then return mid end
    local lib = try(function() return StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary") end)
    mid = try(function() return lib:CreateDynamicMaterialInstance(mesh, base, FName("None"), 0) end)
    if not valid(mid) then return nil end
    pcall(function()
        local v = gameMat:K2_GetVectorParameterValue(FName("UVOffset1"))
        mid:SetVectorParameterValue(FName("UVOffset1"), { R = v.R, G = v.G, B = v.B, A = v.A })
    end)
    rec[i] = { from = from, mid = fullPath(mid) }
    return mid
end
-- Puts chrome on every slot of a mesh except the kept ones. Returns how many slots changed, how
-- many were kept, and how many still wear another class.
local function dressMesh(mesh)
    local n = try(function() return mesh:GetNumMaterials() end) or 0
    if n == 0 then return nil end
    local chrome = chromeMaterial()
    if not chrome then return nil end
    local mpath = fullPath(mesh)
    local rec = swapped[mpath] or {}
    swapped[mpath] = rec
    local count, kept, others = 0, 0, 0
    for i = 0, n - 1 do
        local cur = try(function() return mesh:GetMaterial(i) end)
        if valid(cur) and isOtherClass(cur) then
            others = others + 1
        elseif valid(cur) and not isOurs(cur) then
            local mine = chrome
            if chainHas(cur, CONFIG.KEEP) then mine = nil
            elseif chainHas(cur, CONFIG.BROW_SLOTS) then mine = browMaterial(mesh, i, cur) end
            if not mine then
                kept = kept + 1
            else
                rec[i] = fullPath(cur)
                pcall(function() mesh:SetMaterial(i, mine) end)
                count = count + 1
            end
        end
    end
    return count, kept, others
end
local function undressMesh(mesh)
    local mpath = fullPath(mesh)
    local rec = mpath and swapped[mpath]
    if not rec then return false end
    for i, matPath in pairs(rec) do
        local orig = try(function() return StaticFindObject(matPath) end)
        -- only where our look is still on (the game or the new class may have replaced it already)
        if valid(orig) and isOurs(try(function() return mesh:GetMaterial(i) end)) then
            pcall(function() mesh:SetMaterial(i, orig) end)
        end
    end
    swapped[mpath] = nil
    brows[mpath] = nil
    return true
end
-- ===== the aura =====
-- The arcs are attached to the pal's body, so they move with it and vanish with it. What we
-- attached is remembered by PATH (strings), so it can be taken off if the pal stops being
-- Chromatic.
local auras = {}   -- [char path] = { arc component paths }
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
local function addAura(char, path, info)
    local A = CONFIG.AURA
    if not A or hasAura(path) then return end
    removeAura(path)   -- leftovers of a half-built aura
    local system = loadAsset(A.SYSTEM)
    local lib = try(function() return StaticFindObject("/Script/Niagara.Default__NiagaraFunctionLibrary") end)
    local root = try(function() return char:K2_GetRootComponent() end)
    local mesh = try(function() return char.Mesh end)
    if not (system and valid(lib) and valid(root) and valid(mesh)) then return end
    -- Body box of the mesh (world space): its middle is where the arcs circle.
    local kit = try(function() return StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end)
    local origin, extent = {}, {}
    local ok, err = pcall(function() kit:GetComponentBounds(mesh, origin, extent, {}) end)
    local ox, oy, oz = tonumber(origin.X), tonumber(origin.Y), tonumber(origin.Z)
    local ex, ey, ez = tonumber(extent.X), tonumber(extent.Y), tonumber(extent.Z)
    if not (ox and ex) then
        log(info.id .. ": aura skipped, body size unreadable (" .. tostring(err) .. ")")
        return
    end
    local radius = math.max(ex, ey, ez, 30) * A.RADIUS
    local arcs = A.ARCS
    if A.RANDOM then
        arcs = {}
        local step = 360 / A.COUNT
        for i = 1, A.COUNT do
            arcs[i] = {
                Pitch = (math.random() * 2 - 1) * A.MAX_TILT,
                Yaw   = (i - 1) * step + math.random() * step,     -- spread around the pal
                Roll  = (math.random() < 0.5 and 0 or 180) + (math.random() * 2 - 1) * A.MAX_TILT,
                Size  = A.SIZE_MIN + math.random() * (A.SIZE_MAX - A.SIZE_MIN),
            }
        end
    end
    local list = {}
    for _, rot in ipairs(arcs) do
        local comp
        pcall(function()
            comp = lib:SpawnSystemAttached(system, root, FName("None"), { X = ox, Y = oy, Z = oz },
                { Pitch = rot.Pitch, Yaw = rot.Yaw, Roll = rot.Roll },
                1,       -- placed at the body's middle (world position), then follows the pal
                false,   -- don't auto destroy
                false,   -- activate after the size is set
                0,       -- no pooling
                false)
        end)
        if valid(comp) then
            pcall(function() comp:SetVariableFloat(FName("User.Radius"), radius * (rot.Size or 1)) end)
            pcall(function() comp:Activate(true) end)
            list[#list + 1] = fullPath(comp)
            visible.follow(char, comp)
        end
    end
    auras[path] = list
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
-- the pal shown is read from the open menu's own data, and the mesh gets chrome if that pal is
-- Chromatic and the mesh really is that species. The game's next clear puts its own look back.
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
            local count, kept = dressMesh(mesh)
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

-- ===== expressions (brows only: eyes and mouth keep the game's material) =====
-- The script follows which face the game asks for and slides our brow copy to that face's square.
-- Squares (left/right column, row from top), checked against the game's own values:
local CELLS = {
    [1] = { 0.0, 0.00 },   -- Default (open)
    [5] = { 0.5, 0.00 },   -- Smile
    [3] = { 0.0, 0.25 },   -- HalfClose
    [6] = { 0.5, 0.25 },   -- Anger
    [2] = { 0.0, 0.50 },   -- Close
    [7] = { 0.5, 0.50 },   -- Trouble, teary
    [4] = { 0.0, 0.75 },   -- Pain
    [8] = { 0.5, 0.75 },   -- GuruGuru, swirl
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
    local mesh = try(function() return char.Mesh end)
    local rec = brows[fullPath(mesh) or ""]
    if not (st and rec) then return end
    local x, y = cell(st.now)
    for _, b in pairs(rec) do
        local mine = try(function() return StaticFindObject(b.mid) end)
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
    -- passive list changed on this game (host / solo, e.g. ChromeSpawn adding Chromatic)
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

