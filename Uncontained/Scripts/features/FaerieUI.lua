-- FaerieUI 0.0.11 (0.0.10 + the base assignment board, and any other screen that uses the pal box info pane)
-- FaerieUI 0.0.10 (0.0.9 + 5 numbered passives per class; the alpha icon follows the class that owns the body)
-- FaerieUI 0.0.9 (0.0.8 + the stats box of a pal you walk up to at your base)
-- FaerieUI 0.0.8 (0.0.7 + the popup right after catching a pal)
-- FaerieUI 0.0.7 (0.0.6 + dropped sphere popup + bubble alpha icon)
-- 0.0.7: dropped pal sphere popup (pal read from its CachedSaveParameter) and the off-screen bubble's alpha icon (a pal list entry inside it, now handled outside menus too).
-- animation doesn't touch; 0.0.5 set Color and Opacity, which the animation repaints)
-- 0.0.3: passive slots update from their own SetPassiveSkill (every screen); off-screen bubbles hooked by their own functions; a class slot with no pal link logs the screens around it once.
-- 0.0.2: the off-screen pal bubble (arrow that shows where your pal is) gets the class alpha icon too.
-- Decides each pal's class from the pal's OWN data in memory (its passive list), then:
--   * dresses that pal's Faerie passive slot with your widget (and hides the game's rank arrow),
--   * makes the alpha icon of Faerie ALPHA pals draw your picture instead of the red one.
-- Everything runs from HOOKS: when the game fills a screen with a pal, the script reacts.
-- There is no backup polling. A screen the hooks don't cover yet simply stays vanilla.
-- Runs side by side with ChromeUI: each mod only dresses its own class, and neither puts the
-- game's name text or arrow back while the other class's widget sits on that slot.
-- Edit CONFIG, save, then restart the game (or restart mods from the UE4SS GUI).

local CONFIG = {
    -- One line per class: the class passives (internal name without the number: 1, 2, 3 ...), your slot widget, the skill name
    -- color on that slot (nil = game's color), and your alpha icon widget (nil = leave it red).
    -- nameText = name of a Text inside your slot widget ("Is Variable" ticked). When set, the
    -- game's own name text is hidden and the name is shown in YOUR Text instead, so the game's
    -- animations can't repaint it (that was the flicker). 'text' then colors your Text
    -- (nil = the color you picked in Unreal). If your Text isn't found, the game's text stays.
    -- Widgets live in WIDGET_FOLDER. The alpha widget only lends its picture: the script takes
    -- the texture (or UI material) of the Image inside it.
    CLASSES = {
        { passive = "FAERIE_Faerie", widget = "WBP_FaerieSlotFX",
          nameText = "SkillName",
          text  = nil,   -- nil = the color you give the Text in Unreal. Candied Blueberry (#522196): R = 0.0844, G = 0.0152, B = 0.305
          -- Color of the game's frame around the slot (SkillBase + SkillBase_1). nil = game's color.
          -- Pink Katydid (#FF62BB). Light pink (#FFB1D8) would be R = 1.0, G = 0.4397, B = 0.6867.
          frame = { R = 1.0, G = 0.1221, B = 0.4969, A = 1.0 },
          alphaWidget = "WBP_FaerieAlphaIcon" },
    },
    -- The passives of every class, without their number. The FIRST class passive in a pal's list
    -- owns its body, and only that class draws the alpha icon.
    CLASS_PASSIVES = { "CHROME_Chrome", "FAERIE_Faerie", "MURK_Murk", "VIBRANT_Vibrant" },
    WIDGET_FOLDER = "/Game/Mods/FaerieSlotFx",   -- spelled exactly as in your Unreal project
    WIDGET_ZORDER = -10,                          -- slot widget: low = behind the name text
    HIDE_VANILLA_ARROW = true,                    -- hide the game's rank arrow on class slots
    -- Game layers of the slot that sit ON TOP of your widget and dim it: Base is a near-black
    -- box at 40%, Canvas_PrismEff holds a purple pattern at 20% (and the rank 4 triangles).
    -- They are hidden while your widget is on the slot and shown again after.
    -- Add "SkillBase" to also hide the game's teal frame around the slot.
    HIDE_PARTS = { "Base", "Canvas_PrismEff" },
    -- The game's frame pictures, tinted with the class's 'frame' color.
    FRAME_PARTS = { "SkillBase", "SkillBase_1" },

    -- The game's alpha icon picture (/Game/Pal/Texture/UI/InGame/<name>).
    ALPHA_TEXTURE = "T_icon_enemy_strong",
    -- Pictures whose name contains this are another class mod's alpha icon (e.g. ChromeUI's
    -- T_Chrome_AlphaIcon): still an alpha icon, so a Faerie alpha can take that spot over.
    OTHER_ALPHA_PICTURES = "AlphaIcon",
    -- Widgets whose class name contains this (any upper/lower case) belong to a class mod (ours or ChromeUI's).
    CLASS_WIDGET_MARK = "SlotFX",

    -- Game functions that fill a screen piece with a pal. When the game runs any of them, the
    -- script updates passive slots and alpha icons once. Paths are inside /Game/Pal/Blueprint/UI/.
    HOOKS = {
        ["Thumbnails/Character/WBP_PalCommonCharacterSlot"] = { "On Update Slot Binded", "On Set Empty Binded", "On Set Rarity Binded" }, -- pal list entries (pal box, party)
        ["UserInterface/MainMenu/Pal/WBP_MainMenu_Pal_00"] = { "BindFromHandle", "SetPassiveSkill" },          -- party/status screen
        ["UserInterface/IngameMenu/PalBox/WBP_IngameMenu_PalBox_PalDetail"] = { "BindFromHandle", "SetRarity", "SetEmpty", "SetPassiveSkill" }, -- pal box right pane
        ["UserInterface/MainMenu/Pal/WBP_MainMenu_Pal_Skill_Passive"] = { "SetPassiveSkill" },   -- the passive slot itself, on any screen
        ["Loupe/WBP_OtomoLoupe"] = { "Setup", "OnActivateOtomo" }, -- off-screen bubble for your pal
        ["UserInterface/InGame/PalLoupe/WBP_PalLoupe"] = { "SetTargetPal" },      -- pal info inside bubbles
        ["CommonWidget/PalSaveParameterDisplayWidget/WBP_DroppedPalInfoWIdget"] = { "SetBaseParameter", "SetPassiveSkill", "SetupAfterDisplayed" }, -- popup at a dropped pal sphere
    },
    -- Screen pieces that draw the alpha icon (checked on every hooked update).
    ALPHA_HOSTS = { "WBP_MainMenu_Pal_00_C" },
    -- Alpha icons are only touched while one of these menus is open.
    MENUS = { "WBP_MainMenu_C", "WBP_PalStorageMenu_C" },
    -- Alpha icons out in the world (no menu needed): the off-screen bubbles that point at your
    -- pal (WBP_OtomoLoupe_C) and at other pals (WBP_PalLoupe_C).
    -- WBP_PalCommonCharacterSlot_C (pal list entry) is used in menus AND in the world: inside the
    -- off-screen bubble, the level-up list, the pal HP gauge...
    -- WBP_IngameMenu_PalBox_PalDetail_C (pal info pane) is used in the pal box, on the base
    -- assignment board and on other screens.
    HUD_ALPHA_HOSTS = { "WBP_PalCommonCharacterSlot_C", "WBP_IngameMenu_PalBox_PalDetail_C" },
    -- Screens that keep a copy of the pal's save data itself (a struct, not a link): member name.
    SAVE_DATA_HOSTS = { WBP_DroppedPalInfoWIdget_C = "CachedSaveParameter" },
    -- Screen pieces that know their own pal: the game's function that returns it (its data).
    -- Asked first; if it has no pal, the screens around it are asked like before.
    BOUND_PAL = { WBP_IngameMenu_PalBox_PalDetail_C = "GetBindedIndividualParameter" },
    -- The stats box at the bottom of the screen when you walk up to a pal at your base keeps no
    -- link to it. The game hands it the pal in this function (first input = the pal's handle).
    HANDED_PAL = { WBP_PalWorkerInfo_C = "Setup" },
    -- The popup right after catching a pal keeps no link to it. Its pal is read from the capture
    -- data the game sends to the player who made the catch.
    CAPTURE_POPUP = "WBP_PalInfo_C",
    CAPTURE_HOOK = "/Script/Pal.PalPlayerState:RegisterForPalDex_ToClient",

}

local SLOT_CLASS = "WBP_MainMenu_Pal_Skill_Passive_C"   -- the game's passive skill slot

local log = require("log")("FaerieUI")

-- ===== small helpers =====
local function try(f) local ok, v = pcall(f); if ok then return v end return nil end
local function valid(o) return o ~= nil and try(function() return o:IsValid() end) == true end
-- Asking an empty object for its name crashes the game (pcall can't catch that), so it is checked first.
local function className(o) return valid(o) and try(function() return o:GetClass():GetFName():ToString() end) or "" end
local function objName(o) return valid(o) and try(function() return o:GetFName():ToString() end) or "" end
local function isLive(w)   -- a real, visible screen piece (not the class template)
    local n = valid(w) and objName(w) or ""
    return n ~= "" and n:sub(1, 9) ~= "Default__" and try(function() return w:IsVisible() end) == true
end
local function slate(c) return { SpecifiedColor = c, ColorUseRule = 0 } end

-- "CHROME_Chrome3" -> "CHROME_Chrome"; nil for a passive that isn't one of ours.
local isClass = {}
for _, c in ipairs(CONFIG.CLASS_PASSIVES) do isClass[c] = true end
local function classOf(passive)
    local c = passive and passive:match("^(.-)%d+$")
    return c and isClass[c] and c or nil
end
local byClass, ourSlotWidget = {}, {}
for _, c in ipairs(CONFIG.CLASSES) do
    byClass[c.passive] = c
    ourSlotWidget[c.widget .. "_C"] = true
end

-- Per widget CLASS: names of its members whose type passes `want(typeName)`. Names only (never
-- objects), read once from the class layout.
local memberCache = {}
local function members(w, tag, want)
    local key = className(w) .. "|" .. tag
    if memberCache[key] then return memberCache[key] end
    local list = {}
    local cls = try(function() return w:GetClass() end)
    for _ = 1, 8 do
        if not valid(cls) then break end
        local cname = objName(cls)
        if cname == "UserWidget" or cname == "Widget" then break end
        pcall(function()
            cls:ForEachProperty(function(prop)
                if try(function() return prop:GetClass():GetFName():ToString() end) ~= "ObjectProperty" then return end
                local t = try(function() return prop:GetPropertyClass():GetFName():ToString() end) or ""
                if want(t) then list[#list + 1] = { name = objName(prop), type = t } end
            end)
        end)
        cls = try(function() return cls:GetSuperStruct() end)
    end
    memberCache[key] = list
    return list
end

-- ===== PALS: read from the pal's own data =====
-- UPalIndividualCharacterParameter.SaveParameter: CharacterID ("BOSS_..." = alpha) and
-- PassiveSkillList.
local function palInfoFromSave(sp, passiveList)
    if not sp then return nil end
    local info = { id = try(function() return sp.CharacterID:ToString() end) or "", passives = {} }
    if info.id == "" or info.id == "None" then return nil end   -- empty slot / player
    pcall(function()
        sp[passiveList or "PassiveSkillList"]:ForEach(function(_, e)
            local n = try(function() return e:get():ToString() end)
            if n then info.passives[#info.passives + 1] = n end
        end)
    end)
    info.alpha = info.id:upper():sub(1, 5) == "BOSS_"
    local owner   -- class of the first class passive = whose body it is
    for _, n in ipairs(info.passives) do
        local c = classOf(n)
        owner = owner or c
        info.class = info.class or (c and byClass[c])   -- one of ours is on the pal (passive slots)
    end
    info.body = owner and byClass[owner]                  -- the body is ours (alpha icon)
    return info
end
local function palInfo(param) return palInfoFromSave(try(function() return param.SaveParameter end)) end

-- How a screen piece can point at a pal, in order of preference. Each returns pal data or nil.
-- Handles need a function call, so they are only used once the game's pal manager exists.
local worldReady = false
local function hop(o, f) if not valid(o) then return nil end local v = try(function() return f(o) end); return valid(v) and v or nil end
local LINKS = {
    { type = "PalIndividualCharacterParameter", get = function(o) return o end },
    { type = "PalIndividualCharacterSlot",      get = function(o) return hop(o, function(x) return x.ReplicateIndividualParameter end) end },
    { type = "PalIndividualCharacterHandle",    get = function(o) return worldReady and hop(o, function(x) return x:TryGetIndividualParameter() end) or nil end },
}
local LINK_RANK = {}
for i, l in ipairs(LINKS) do LINK_RANK[l.type] = i end
local function linkMembers(w)
    local list = members(w, "links", function(t) return LINK_RANK[t] ~= nil end)
    table.sort(list, function(a, b) return LINK_RANK[a.type] < LINK_RANK[b.type] end)
    return list
end
local lastCapture = nil   -- the pal caught last (plain strings only)
local handedPal = {}      -- [screen piece address] = the pal it was handed (plain strings only)
local function palOfWidget(w)
    if CONFIG.HANDED_PAL[className(w)] then return handedPal[tostring(w:GetAddress())], className(w) .. "." .. CONFIG.HANDED_PAL[className(w)] end
    if className(w) == CONFIG.CAPTURE_POPUP then return lastCapture, "capture data" end
    local saveMember = CONFIG.SAVE_DATA_HOSTS[className(w)]
    if saveMember then
        local info = palInfoFromSave(try(function() return w[saveMember] end))
        if info then return info, className(w) .. "." .. saveMember end
        return nil
    end
    for _, m in ipairs(linkMembers(w)) do
        local o = try(function() return w[m.name] end)
        local param = valid(o) and LINKS[LINK_RANK[m.type]].get(o)
        local info = valid(param) and palInfo(param) or nil
        if info then return info, className(w) .. "." .. m.name end
    end
    return nil
end
-- The NEAREST screen piece (this one, then the screens it sits in) that has pal links decides.
-- If those links are empty there is no pal: never borrow one from a bigger screen.
local function boundPal(w)
    local fn = CONFIG.BOUND_PAL[className(w)]
    if not fn or not worldReady then return nil end
    local out = {}   -- the game puts its answer in here
    if not pcall(function() w[fn](w, out) end) then return nil end
    for _, param in pairs(out) do
        local info = valid(param) and palInfo(param) or nil
        if info then return info, className(w) .. "." .. fn end
    end
    return nil
end
local function findPal(w)
    local cur = w
    for _ = 1, 10 do
        if not valid(cur) then return nil end
        local info, via = boundPal(cur)
        if info then return info, via end
        if #linkMembers(cur) > 0 or CONFIG.SAVE_DATA_HOSTS[className(cur)] or className(cur) == CONFIG.CAPTURE_POPUP or CONFIG.HANDED_PAL[className(cur)] then return palOfWidget(cur) end
        local tree = try(function() return cur:GetOuter() end)         -- its WidgetTree
        cur = valid(tree) and try(function() return tree:GetOuter() end) or nil
    end
    return nil
end

-- ===== loading your widget classes from the pak (same way UE4SS's BPModLoader does) =====
local loadTried = {}
local function mkName(str)
    local ok, UEHelpers = pcall(require, "UEHelpers")
    if ok and UEHelpers and UEHelpers.FindOrAddFName then return UEHelpers.FindOrAddFName(str) end
    return FName(str)
end
local function widgetClass(name)
    local package = CONFIG.WIDGET_FOLDER .. "/" .. name
    local full = package .. "." .. name .. "_C"
    local c = try(function() return StaticFindObject(full) end)
    if valid(c) then return c end
    -- The game can unload our class when nothing uses it; load again, at most every 3 s.
    if loadTried[name] and os.time() - loadTried[name] < 3 then return nil end
    local first = loadTried[name] == nil
    loadTried[name] = os.time()
    local helpers = try(function() return StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers") end)
    -- The folder scan errors in Lua even when it does its job, so it gets its own pcall:
    -- inside the same one, the error skipped GetAsset and nothing loaded (0.0.43).
    pcall(function() helpers:GetAssetRegistry():ScanPathsSynchronous({ CONFIG.WIDGET_FOLDER .. "/" }, true) end)
    pcall(function() c = helpers:GetAsset({ PackageName = mkName(package), AssetName = mkName(name .. "_C") }) end)
    if valid(c) then return c end
    if first then log(name .. " NOT found: pak not in ~mods, or WIDGET_FOLDER / widget name doesn't match Unreal") end
    return nil
end
local function newWidget(cls, context)
    local lib = try(function() return StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary") end)
    local pc = try(function() return FindFirstOf("PlayerController") end)
    local fx
    pcall(function() fx = lib:Create(context, cls, valid(pc) and pc or nil) end)
    return valid(fx) and fx or nil
end

-- ===== PASSIVE SLOTS =====
-- Slots are reused for other passives, so what we change is remembered by slot ADDRESS (never
-- the object) and put back when the slot shows something else.
local slotState = {}   -- [address] = { applied = class entry, arrowOpacity, textColor }
local function ourWidgetOn(canvas)
    local n = try(function() return canvas:GetChildrenCount() end) or 0
    for i = 0, n - 1 do
        local c = try(function() return canvas:GetChildAt(i) end)
        if valid(c) and ourSlotWidget[className(c)] then return c end
    end
    return nil
end
local function placeSlotWidget(slot, entry)
    local canvas = try(function() return slot.CanvasPanel_Info end)
    if not valid(canvas) then return "x(no CanvasPanel_Info)" end
    local existing = ourWidgetOn(canvas)
    if existing then
        if className(existing) == entry.widget .. "_C" then return "already" end
        pcall(function() existing:RemoveFromParent() end)   -- slot switched to another class
    end
    local cls = widgetClass(entry.widget)
    if not cls then return "x(no class)" end
    local fx = newWidget(cls, slot)
    if not fx then return "x(create failed)" end
    local cs = try(function() return canvas:AddChildToCanvas(fx) end)
    if not valid(cs) then return "x(add failed)" end
    pcall(function() cs:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }) end)
    pcall(function() cs:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end)
    pcall(function() cs:SetZOrder(CONFIG.WIDGET_ZORDER) end)
    pcall(function() fx:SetVisibility(3) end)   -- HitTestInvisible: never blocks clicks
    return "placed"
end
-- nameText: copy the game's name into our widget's Text, then hide the game's Text.
-- The game's animations only repaint the text's COLOR, never its opacity, so hidden stays hidden.
local nameWarned = {}
local function showOwnName(slot, entry)
    local canvas = try(function() return slot.CanvasPanel_Info end)
    local fx = valid(canvas) and ourWidgetOn(canvas)
    local tb = fx and try(function() return fx[entry.nameText] end)
    if not valid(tb) then
        if not nameWarned[entry.widget] then
            nameWarned[entry.widget] = true
            log("name: no Text called '" .. entry.nameText .. "' in " .. entry.widget .. " (is 'Is Variable' ticked?). Game text kept.")
        end
        return false
    end
    local ok = pcall(function() tb:SetText(slot.Text_SkillName:GetText()) end)
    if not ok then return false end
    if entry.text then pcall(function() tb:SetColorAndOpacity(slate(entry.text)) end) end
    pcall(function() slot.Text_SkillName:SetRenderOpacity(0.0) end)
    return true
end
-- A game layer of the slot, found by name among CanvasPanel_Info's children.
local function slotPart(canvas, name)
    local n = try(function() return canvas:GetChildrenCount() end) or 0
    for i = 0, n - 1 do
        local c = try(function() return canvas:GetChildAt(i) end)
        if valid(c) and objName(c) == name then return c end
    end
    return nil
end
-- These layers always show at full opacity in the game, so "shown" = 1.
local function showParts(slot, opacity)
    local canvas = try(function() return slot.CanvasPanel_Info end)
    if not valid(canvas) then return end
    for _, name in ipairs(CONFIG.HIDE_PARTS or {}) do
        local part = slotPart(canvas, name)
        if part then pcall(function() part:SetRenderOpacity(opacity) end) end
    end
end
-- Tints the frame pictures through their brush tint (color = nil puts back plain white, the
-- brush default). The game's animation keeps repainting Color and Opacity, but never the brush
-- tint, and the two multiply: a white frame becomes exactly this color.
local WHITE = { R = 1.0, G = 1.0, B = 1.0, A = 1.0 }
local function tintFrame(slot, st, color)
    local canvas = try(function() return slot.CanvasPanel_Info end)
    if not valid(canvas) then return end
    for _, name in ipairs(CONFIG.FRAME_PARTS or {}) do
        local part = slotPart(canvas, name)
        if part then
            local ok, err = pcall(function() part:SetBrushTintColor(slate(color or WHITE)) end)
            if not ok then log("frame " .. name .. " tint FAILED: " .. tostring(err)) end
        end
    end
end
local function dressSlot(slot, st, entry)
    -- Remembered to put back later. 0 means another class mod hid it a moment ago: the game's own
    -- value is 1 then.
    if st.arrowOpacity == nil then st.arrowOpacity = try(function() return slot.IconRankArrow.RenderOpacity end) or 1.0 end
    if st.textOpacity == nil then st.textOpacity = try(function() return slot.Text_SkillName.RenderOpacity end) or 1.0 end
    if st.arrowOpacity < 0.01 then st.arrowOpacity = 1.0 end
    if st.textOpacity < 0.01 then st.textOpacity = 1.0 end
    if st.textColor == nil then
        st.textColor = try(function() local c = slot.Text_SkillName.ColorAndOpacity.SpecifiedColor; return { R = c.R, G = c.G, B = c.B, A = c.A } end)
    end
    if CONFIG.HIDE_VANILLA_ARROW then pcall(function() slot.IconRankArrow:SetRenderOpacity(0.0) end) end
    showParts(slot, 0.0)
    if entry.frame then tintFrame(slot, st, entry.frame) end
    local res = placeSlotWidget(slot, entry)
    local own = entry.nameText and showOwnName(slot, entry)
    if not own then
        pcall(function() slot.Text_SkillName:SetRenderOpacity(st.textOpacity) end)
        if entry.text then pcall(function() slot.Text_SkillName:SetColorAndOpacity(slate(entry.text)) end) end
    end
    return res .. (own and " +name" or "")
end
-- Another class mod's widget on this slot (e.g. ChromeUI's): that mod now owns the name text
-- and arrow, so we must not show them again.
local function otherClassWidgetOn(canvas)
    local n = try(function() return canvas:GetChildrenCount() end) or 0
    for i = 0, n - 1 do
        local c = try(function() return canvas:GetChildAt(i) end)
        local cn = valid(c) and className(c) or ""
        if not ourSlotWidget[cn] and cn:lower():find(CONFIG.CLASS_WIDGET_MARK:lower(), 1, true) then return true end
    end
    return false
end
local function undressSlot(slot, st)
    local canvas = try(function() return slot.CanvasPanel_Info end)
    local fx = valid(canvas) and ourWidgetOn(canvas)
    if fx then pcall(function() fx:RemoveFromParent() end) end
    if valid(canvas) and otherClassWidgetOn(canvas) then return end
    showParts(slot, 1.0)
    tintFrame(slot, st, nil)
    pcall(function() slot.IconRankArrow:SetRenderOpacity(st.arrowOpacity or 1.0) end)
    pcall(function() slot.Text_SkillName:SetRenderOpacity(st.textOpacity or 1.0) end)
    if st.textColor then pcall(function() slot.Text_SkillName:SetColorAndOpacity(slate(st.textColor)) end) end
end
local function slotPass()
    for _, slot in ipairs(FindAllOf(SLOT_CLASS) or {}) do
        if valid(slot) then
            local name = try(function() return slot.BindedPassiveSkillName:ToString() end) or ""
            local key = tostring(slot:GetAddress())
            local st = slotState[key] or {}
            slotState[key] = st
            local entry, cand = nil, byClass[classOf(name) or ""]
            if cand then
                local pal = findPal(slot)
                if pal and pal.class == cand then entry = cand end
            end
            if entry then
                dressSlot(slot, st, entry)
                st.applied = entry
            elseif st.applied then
                undressSlot(slot, st)
                slotState[key] = {}
            end
        end
    end
end

-- ===== ALPHA ICONS =====
-- The game's alpha icon (an Image drawing ALPHA_TEXTURE) is told to draw your picture instead:
-- same spot and size on every screen. A UI material keeps its own animation.
local ourPicPath, ourPicName = {}, {}   -- alphaWidget -> picture path; picture name -> true
local function firstImageIn(root, depth)
    if not valid(root) or depth > 4 then return nil end
    if className(root) == "Image" then return root end
    local n = try(function() return root:GetChildrenCount() end) or 0
    for i = 0, n - 1 do
        local hit = firstImageIn(try(function() return root:GetChildAt(i) end), depth + 1)
        if hit then return hit end
    end
    return firstImageIn(try(function() return root:GetContent() end), depth + 1)
end
local function ourPicture(entry, context)
    local path = ourPicPath[entry.alphaWidget]
    local o = path and try(function() return StaticFindObject(path) end)
    if valid(o) then return o end
    local cls = widgetClass(entry.alphaWidget)
    local fx = cls and newWidget(cls, context)
    local img = fx and firstImageIn(try(function() return fx.WidgetTree.RootWidget end), 0)
    local res = valid(img) and try(function() return img.Brush.ResourceObject end)
    if not valid(res) then
        if not ourPicPath[entry.alphaWidget .. "?"] then ourPicPath[entry.alphaWidget .. "?"] = true; log("alpha: no picture found inside " .. entry.alphaWidget) end
        return nil
    end
    local full = try(function() return res:GetFullName() end) or ""
    ourPicPath[entry.alphaWidget] = full:match("%s(.+)$")
    ourPicName[objName(res)] = true
    return res
end
local function gamePicture()
    local t = CONFIG.ALPHA_TEXTURE
    return try(function() return StaticFindObject("/Game/Pal/Texture/UI/InGame/" .. t .. "." .. t) end)
end
local function setPicture(img, res)
    local cur = try(function() return img.Brush.ResourceObject end)
    if valid(cur) and cur:GetAddress() == res:GetAddress() then return false end
    pcall(function() img:SetBrushResourceObject(res) end)
    return true
end
local function menuOpen()
    for _, m in ipairs(CONFIG.MENUS) do
        for _, mw in ipairs(FindAllOf(m) or {}) do
            if isLive(mw) then return true end
        end
    end
    return false
end
local function alphaPass()
    local hosts = {}
    for _, h in ipairs(CONFIG.HUD_ALPHA_HOSTS) do hosts[#hosts + 1] = h end
    if menuOpen() then
        for _, h in ipairs(CONFIG.ALPHA_HOSTS) do hosts[#hosts + 1] = h end
    end
    for _, host in ipairs(hosts) do
        for _, w in ipairs(FindAllOf(host) or {}) do
            if isLive(w) then
                for _, m in ipairs(members(w, "images", function(t) return t == "Image" end)) do
                    local img = try(function() return w[m.name] end)
                    local res = valid(img) and try(function() return img.Brush.ResourceObject end)
                    local pic = valid(res) and objName(res) or ""
                    local otherClass = not ourPicName[pic] and pic:find(CONFIG.OTHER_ALPHA_PICTURES, 1, true) ~= nil
                    if pic == CONFIG.ALPHA_TEXTURE or ourPicName[pic] or otherClass then
                        local pal = findPal(w)
                        local want = pal and pal.alpha and pal.body and pal.body.alphaWidget and pal.body
                        if want then
                            local ours = ourPicture(want, w)
                            if ours then setPicture(img, ours) end
                        elseif pal and ourPicName[pic] then
                            -- shows another pal now: back to the game's picture. (No pal read at
                            -- all = the game is mid-update; leave it, the next hook settles it.)
                            local g = gamePicture()
                            if valid(g) then setPicture(img, g) end
                        end
                    end
                end
            end
        end
    end
end

-- ===== HOOKS =====
-- Any hooked game function asks for ONE update, run on the game thread right after the game's
-- function has finished. Many hooks in the same moment still give one update.
local updateHandle = MakeActionHandle()
local function update()
    worldReady = valid(try(function() return FindFirstOf("PalPlayerCharacter") end))
        and valid(try(function() return FindFirstOf("PalCharacterManager") end))
    if not worldReady then return end
    local ok, err = pcall(slotPass)
    if not ok then log("slot update error: " .. tostring(err)) end
    ok, err = pcall(alphaPass)
    if not ok then log("alpha update error: " .. tostring(err)) end
end
local function requestUpdate()
    ExecuteInGameThreadWithDelay(updateHandle, 1, update)
end

-- A pal was caught: the game sends its ID and passives to the player who made the catch.
local okCapture, errCapture = pcall(function()
    RegisterHook(CONFIG.CAPTURE_HOOK, function(_, data)
        lastCapture = try(function() return palInfoFromSave(data:get(), "PassiveSkillNameList") end)
        requestUpdate()
    end)
end)
if not okCapture then log("hook " .. CONFIG.CAPTURE_HOOK:match("%.(.+)$") .. " FAILED: " .. tostring(errCapture)) end

-- The game hands these screen pieces their pal in the hooked function; it is remembered per piece.
local function onHandedPal(self, handle)
    local w = try(function() return self:get() end)
    if not valid(w) then return end
    local param = hop(try(function() return handle:get() end), function(h) return h:TryGetIndividualParameter() end)
    handedPal[tostring(w:GetAddress())] = param and palInfo(param) or nil
    requestUpdate()
end

local UI = "/Game/Pal/Blueprint/UI/"
local menus = {}
for path, functions in pairs(CONFIG.HOOKS) do
    local hooks = {}
    for _, fn in ipairs(functions) do hooks[fn] = requestUpdate end
    menus[UI .. path .. "." .. path:match("[^/]+$") .. "_C"] = hooks
end
menus[UI .. "UserInterface/InGame/WorkerInfo/WBP_PalWorkerInfo.WBP_PalWorkerInfo_C"] = { [CONFIG.HANDED_PAL.WBP_PalWorkerInfo_C] = onHandedPal }
require("menu_hooks")(log, menus)
