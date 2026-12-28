-- ColliderUnlock 0.0.4
-- The Pal Collider stays in the technology tree (level 52, 3 technology points), but a player can only
-- unlock it after finishing step 1 of Containment Breach. Until then its card looks and acts like the
-- game's own "Must defeat ..." technologies: dark, with a red banner, and a click does nothing.
-- The game's technology table can ask for a boss, a research or another technology, but not for a quest,
-- so this is done on the card itself. Nothing extra is saved: the player's finished quests decide.

local QUEST = "UNC_Breach_Reward"   -- the hidden quest that is finished together with step 1
local TECHNOLOGY = "UNC_Combinator"
local BANNER = "Must complete Containment Breach Part 1"
local CARD = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/Technology/WBP_MainMenu_Technology_Content.WBP_MainMenu_Technology_Content_C"
local NOT_CLICKABLE = 3   -- Unreal's ESlateVisibility: visible, and the mouse still reaches the card

local log = require("log")("ColliderUnlock")
local function valid(o) return o ~= nil and o:IsValid() end

-- Is this the Pal Collider's card, for a player who hasn't finished step 1 or unlocked it before?
local function needsQuest(card)
    if card.BindedTechnologyName:ToString():lower() ~= TECHNOLOGY:lower() then return false end
    local pc = card:GetOwningPlayer()
    local state = valid(pc) and pc.PlayerState
    if not valid(state) then return false end
    local quests, technology = state:GetQuestManager(), state:GetTechnologyData()
    if not (valid(quests) and valid(technology)) then return false end
    return not quests:IsQuestCompleted(FName(QUEST)) and not technology:IsUnlockRecipeTechnology(FName(TECHNOLOGY))
end

-- The game uses its cards again for other technologies, so a card we locked is given back.
local locked = {}   -- [card's address] = true
local function dress(card)
    local key = tostring(card:GetAddress())
    if needsQuest(card) then
        card.Text_Lock:SetText(FText(BANNER))
        card.Overlay_Lock:SetVisibility(NOT_CLICKABLE)
        card.WBP_PalInvisibleButton:SetIsLocked(true)   -- still reacts to the mouse, but no longer to clicks
        locked[key] = true
    elseif locked[key] then
        card.WBP_PalInvisibleButton:SetIsLocked(false)
        locked[key] = nil
    end
end

-- These run after the game's own function. isUnlockable's answer is what makes the game darken a card.
local function dressCard(self) dress(self:get()) end
local HOOKS = {
    ["Setup"] = dressCard,
    ["Update Button Detail"] = dressCard,
    ["isUnlockable"] = function(self, answer)
        local card = self:get()
        if answer:get() and needsQuest(card) then answer:set(false) end
    end,
}

require("menu_hooks")(log, { [CARD] = HOOKS })
log("0.0.4 loaded")
