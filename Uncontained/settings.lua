-- Uncontained settings
-- For server admins and solo players. Change a value, save this file, and restart the game or server.
-- Only the server's (or the solo player's) copy counts: players who join keep their own copy, but
-- it isn't used. If a value can't be read, the mod uses its default and says so in uncontained.log.
-- Tip: keep a copy of this file before installing a new version of the mod.

return {

    -- Chat message to the players near a pack when an Uncontained pal spawns in it,
    -- e.g. "An Inverted pal has spawned nearby!"
    -- true = on, false = off.                                              Default: true
    SpawnMessages = true,

    -- Rarity: 1 wild pack in this many has an Uncontained pal.
    -- They appear near players who have started the quest "Containment Breach" from the
    -- Underground Researcher by the Free Pal Alliance Tower.
    -- Higher = rarer. 200 = 1 in 200 packs. 0 = no wild Uncontained pals.  Default: 200
    Rarity = 200,

}
