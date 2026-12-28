-- IVColor 0.0.10: pal IVs above 100
--   1. Colors: IVs above 100 show in purple (vanilla only colors exactly 100). Runs on each player's PC.
--   2. The infused IV overfruits, see overfruits.lua.

local NORMAL_MAX = 100
local COLOR = { R = 0.5711, G = 0.2051, B = 1.0, A = 1.0 }   -- #C77DFF (linear values)

local log = require("log")("IVColor")
local function try(f) local ok, r = pcall(f); if ok then return r end end
local function valid(o) return o ~= nil and try(function() return o:IsValid() end) == true end

-- ===== colors =====
-- Each screen piece that shows IVs has a game function that fills in the numbers. Right after the
-- game runs it, the numbers are recolored from the pal's own IVs.

-- The game's look of each text we turned purple: [text full name] = plain numbers + material path.
local original = {}

local function paint(text, iv)
    if not valid(text) then return end
    local key = text:GetFullName()
    if iv > NORMAL_MAX then
        if not original[key] then
            local c, material = text.ColorAndOpacity.SpecifiedColor, text.Font.FontMaterial
            original[key] = { R = c.R, G = c.G, B = c.B, A = c.A,
                material = valid(material) and material:GetFullName():match("%s(.+)$") or nil }
        end
        text:SetFontMaterial(nil)   -- the game's blue or gold is a font material that would tint ours
        text:SetColorAndOpacity({ SpecifiedColor = COLOR, ColorUseRule = 0 })
    elseif original[key] then       -- the same text now shows a normal IV: back to the game's look
        local o = original[key]
        original[key] = nil
        text:SetColorAndOpacity({ SpecifiedColor = { R = o.R, G = o.G, B = o.B, A = o.A }, ColorUseRule = 0 })
        if o.material and not valid(text.Font.FontMaterial) then
            local material = StaticFindObject(o.material)
            if valid(material) then text:SetFontMaterial(material) end
        end
    end
end

-- Pal box and party screen: both use the same small IV widget.
local function paintMenu(widget, hp, attack, defense)
    paint(widget.Text_HP, hp)
    paint(widget.Text_ATK, attack)
    paint(widget.Text_DEF, defense)
end

-- Ability Glasses: the IVs in a pal's health bar, out in the world.
local function paintGauge(self, isEnable, param)
    local pal = param:get()
    if not isEnable:get() or not valid(pal) then return end
    local widget, iv = self:get(), pal.SaveParameter
    paint(widget.BPPalTextBlock_HP, iv.Talent_HP)
    paint(widget.BPPalTextBlock_ATK, iv.Talent_Shot)
    paint(widget.BPPalTextBlock_DEF, iv.Talent_Defense)
    return widget
end

local UI = "/Game/Pal/Blueprint/UI/UserInterface/"
local HOOKS = {
    [UI .. "MainMenu/Pal/WBP_Menu_Pal_Potencial.WBP_Menu_Pal_Potencial_C"] = {
        SetupByNum = function(self, hp, attack, defense)
            paintMenu(self:get(), hp:get(), attack:get(), defense:get())
        end,
        SetupByParameter = function(self, param)
            local pal = param:get()
            if not valid(pal) then return end
            local iv = pal.SaveParameter
            paintMenu(self:get(), iv.Talent_HP, iv.Talent_Shot, iv.Talent_Defense)
        end,
    },
    [UI .. "InGame/EnemyGauge/WBP_EnemyGauge.WBP_EnemyGauge_C"] = {
        ["Set Enable Talent Detail"] = function(self, isEnable, param)
            local widget = paintGauge(self, isEnable, param)
            -- This part of the bar is drawn from a stored picture: ask the game to redraw it.
            if widget and valid(widget.RetainerBox_CommonDetail) then
                widget.RetainerBox_CommonDetail:RequestRender()
            end
        end,
    },
    [UI .. "InGame/BossGauge/WBP_IngameBossHP.WBP_IngameBossHP_C"] = {
        ["Set Enable Talent Detail"] = function(self, isEnable, param)
            paintGauge(self, isEnable, param)
        end,
    },
}

-- ===== overfruits =====
local function copyGuid(g) return { A = g.A, B = g.B, C = g.C, D = g.D } end
local fruits = require("features/overfruits")({ log = log, try = try, valid = valid, copyGuid = copyGuid })
for class, functions in pairs(fruits.hooks) do HOOKS[class] = functions end
require("menu_hooks")(log, HOOKS)
return { fruits = fruits }
