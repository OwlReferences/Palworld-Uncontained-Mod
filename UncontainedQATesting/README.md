# UncontainedQATesting

Internal test commands for developing Uncontained. This is a separate mod. It isn't part of Uncontained or its download, and it isn't needed to play.

**While it is installed, every player on the server can use these commands, not only admins.** Several of them change your save, so only use them on a copy.

To use it, install Uncontained first, then put the `UncontainedQATesting` folder next to the `Uncontained` folder in `ue4ss/Mods`. Uncontained starts it, so it has no `enabled.txt`. Don't add one.

Type the commands in the game's chat; capitals don't matter. Parts in `<brackets>` are yours to fill in, without the brackets.

| Command | What it does |
| --- | --- |
| `!unccommands` | Lists every command and how to use it, in your own chat |

**Spawn a pal**

These turn a nearby wild pack into the alpha version of the pal you ask for, so stand where wild pals spawn. Send one command at a time.

| Command | What it does |
| --- | --- |
| `!chrome <Paldeck number> <level>` | Spawns a Chromatic pal. `!chrome 1 20` is a level 20 Lamball. Without a level it's 10, and the highest is 80 |
| `!vibrant <Paldeck number> <level>` | Same, but Vibrant |
| `!faerie <Paldeck number> <level>` | Same, but Astral |
| `!murk <Paldeck number> <level>` | Same, but Inverted. Add a `b` for a variant species: `!murk 5b` |
| `!chrome<1 to 5> <Paldeck number> <level>` | The number picks the passive (table below), such as `!chrome3 1 20`. No number means 1 |
| `!chrome+murk <Paldeck number> <level>` | Joins up to 4 passives with `+`, such as `!chrome2+faerie5 1 20`. The first one usually decides the pal's look |
| `!chrome fix` | Repairs loaded pals that have a Chromatic passive hidden in a fifth slot. Works with the other three types too |

| Number | `!chrome` | `!vibrant` | `!faerie` | `!murk` |
| --- | --- | --- | --- | --- |
| 1 | Plating | Thriving | Unhindered | Unraveling |
| 2 | Sealed Alloy | Carefree | Starfire | Restless |
| 3 | Inert | Cool | Tide Skipper | Reaving |
| 4 | Ironworker | Deep | Orbiting | Woven |
| 5 | Featherweight | Wild | Earthbound | Void Brood |

**Wild spawns**

Changes last until the game or server closes.

| Command | What it does |
| --- | --- |
| `!wild` | Shows the current odds, how many packs were rolled, and whether you've started Containment Breach |
| `!wild <number>` | Makes 1 pack in that many hold an Uncontained pal, with no quest needed, and tells you in chat where each one is. `!wild 3` is 1 pack in 3 |
| `!wild <number> all` | The same, and each of those pals has all four types. `!wild 1 all` does it in every pack |
| `!wild <number> <types>` | The same, with the types you pick, such as `!wild 1 chrome2+murk` |
| `!wild off` | Stops wild Uncontained pals |
| `!wild normal` | Goes back to the `Rarity` in Uncontained's `settings.lua` |
| `!calm` | Wild pals leave everyone alone until you hit them. This covers all wild pals, not only Uncontained ones. Type it again to go back to normal |

**IVs and overfruits**

| Command | What it does |
| --- | --- |
| `!iv` | Shows the IVs and stats of the pal you have summoned |
| `!iv <0 to 255>` | Sets all its IVs to that number, such as `!iv 120` |
| `!iv clean` | Lowers every IV above 100 back to 100, on all loaded pals, including other players' |
| `!fruit <1 to 99>` | Gives you that many of each overfruit. No number means 1 |

**Quests**

| Command | What it does |
| --- | --- |
| `!quest` | Shows the state of each part of the questline |
| `!quest breach` | Starts Containment Breach without the researcher |
| `!quest step <2 or 3>` | Jumps to that step while Containment Breach is open |
| `!quest finish breach` | Finishes Containment Breach without doing it, reward included |
| `!quest reset` | Sets the whole questline back to not started |
| `!quest lock` | Locks the Pal Collider again in your technology tree, for testing. Technology points aren't refunded |
| `!quest researcher` | Shows why the researcher is or isn't at their location |
| `!quest where` | Shows your position and the direction you're facing |

`!quest` also lists the hidden parts that track your progress, such as `murk` or `built`. `!quest finish` accepts those names too.
