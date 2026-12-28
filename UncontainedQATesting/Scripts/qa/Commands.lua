-- !unccommands: lists every command, only to the player who typed it. A new or changed command anywhere
-- in this mod = also change its line here and in the README.
local chat = require("qa/chat")

chat.help({
    "Fill in the <parts in brackets>, without the brackets. Capitals don't matter.",
    "!chrome <Paldeck number> <level> - spawns a Chromatic pal near you. The level can be left out (10).",
    "!faerie, !murk, !vibrant <Paldeck number> <level> - the same, but Astral, Inverted or Vibrant.",
    "!chrome<1 to 5> <Paldeck number> <level> - picks which of the 5 passives it gets, e.g. !chrome3 1 20",
    "!chrome+murk <Paldeck number> <level> - several kinds on one pal, up to 4, e.g. !chrome2+faerie5 1 20",
    "!chrome fix - repairs pals with a hidden 5th passive. Also !faerie, !murk and !vibrant fix.",
    "!wild - shows the odds of wild Uncontained pals.",
    "!wild <number> - 1 wild pack in <number> has one, and chat says where.",
    "!wild <number> all - the same, and each one has all four kinds.",
    "!wild <number> <kinds> - the same with the kinds you pick, e.g. !wild 1 chrome2+murk",
    "!wild off - no wild Uncontained pals. !wild normal - back to settings.lua.",
    "!calm - wild pals leave you alone until you hit them. Again = back to normal.",
    "!iv - shows the IVs of the pal you have summoned.",
    "!iv <0 to 255> - sets all its IVs to that number.",
    "!iv clean - lowers every IV above 100 to 100, on all loaded pals.",
    "!fruit <1 to 99> - gives you that many of each overfruit. No number = 1.",
    "!quest - shows the state of your Uncontained quests.",
    "!quest breach - starts the quest Containment Breach without the researcher.",
    "!quest step <2 or 3> - jumps to that step while the quest is open.",
    "!quest finish <quest> - finishes an open quest, reward included.",
    "!quest reset - sets all of them back to not started.",
    "!quest researcher - shows why the researcher is or isn't at their spot.",
    "!quest lock - locks the Pal Collider again in your technology tree, for testing. No points back.",
    "!quest where - shows your position and direction.",
    "!unccommands - shows this list.",
})

chat.on("!unccommands", function(pc)
    local util = StaticFindObject("/Script/Pal.Default__PalUtility")
    for _, line in ipairs(chat.lines) do util:SendSystemToPlayerChat(pc, line, { pc.PlayerState.PlayerUId }) end
end)
