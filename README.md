<h1 align="center">
  <img src="docs/images/logo.png" width="640" alt="Uncontained">
</h1>

<p align="center">A Palworld mod that adds rare pal variants, custom passives, a questline, and a machine for combining pals.</p>

<p align="center">By <b>OwlReferences</b> (<b>Dymonlord</b> on Steam)</p>

<p align="center"><a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3864734793"><b>Steam Workshop</b></a> (coming soon) · <a href="https://www.youtube.com/watch?v=uER4-DvkDXI"><b>Watch the trailer on YouTube</b></a></p>

After the calamity, a research group called the Underground retreated to a secret facility to fight it their own way. Years of failure led to radical experiments with...interesting results.

Now their unfinished pals are loose. They're rare, they're dangerous, and perhaps you can tame them. 20 new passives, 5 new skins, new items and buildings, and 1 rather incompetent secret organization. Explore what Palworld Uncontained has to offer.

**Contents:** [Requirements](#requirements) · [Uncontained pal types](#uncontained-pal-types) · [Custom passive list](#custom-passive-list) · [Gameplay](#gameplay) · [Steam Workshop](#steam-workshop) · [Manual installation](#manual-installation) · [Settings](#settings) · [Reporting a problem](#reporting-a-problem)

## Requirements

Built on UE4SS and PalSchema. You need:

- Palworld on PC (Steam)
- [UE4SS for Palworld](https://github.com/Okaetsu/RE-UE4SS/releases/latest)
- [PalSchema](https://github.com/Okaetsu/PalSchema/releases/latest) 0.6.73 or newer ([install guide](https://okaetsu.github.io/PalSchema/docs/installation))

These links are for installing by hand. For the Steam Workshop version, use the Workshop versions linked [below](#steam-workshop) instead.

## Uncontained pal types

Any species can appear as one of four types. Each type has its own appearance, passive slot design, and set of five passives.

| Vibrant | Inverted |
| :---: | :---: |
| <img src="docs/images/vibrant.png" height="320" alt="A Vibrant pal in the game"> | <img src="docs/images/inverted.png" height="320" alt="An Inverted pal in the game"> |
| More colorful than the original with a transient foil effect | Colors flipped with a transient grid effect |
| **Chromatic** | **Astral** |
| <img src="docs/images/chromatic.png" height="320" alt="A Chromatic pal in the game"> | <img src="docs/images/astral.png" height="320" alt="An Astral pal in the game"> |
| Reflective and metallic | Pink and purple nebula colored with a transient invisibility effect |

A pal's appearance follows the first Uncontained passive in its list.

### A fifth type?

The Underground's notes mention a fifth type - an amalgamation of the others. What it looks like, and how to make one, is left for you to discover.

## Custom passive list

| Type | Passive | Effect |
| --- | --- | --- |
| Vibrant | Thriving | Attack +20%, defense +10%, work speed +20%, movement speed +10% |
| Vibrant | Carefree | Hunger and SAN drop 30% slower, attack -10% |
| Vibrant | Cool | Neutral, Ice, and Water attack damage +30% |
| Vibrant | Deep | Dark, Fire, and Earth attack damage +30% |
| Vibrant | Wild | Dragon, Grass, and Electric attack damage +30% |
| Inverted | Unraveling | Attack +40%, health regeneration -100% |
| Inverted | Restless | Work speed +60%, movement speed +10%, health regeneration -25% |
| Inverted | Reaving | Attack +15%, 5% of damage dealt restores health, health regeneration -25% |
| Inverted | Woven | Health regeneration +25%, defense +10% |
| Inverted | Void Brood | Egg production +15% and incubation speed +15% at a base, health regeneration -25% |
| Chromatic | Plating | Immune to flinch, knockback, and explosion damage, defense +50% |
| Chromatic | Sealed Alloy | Immune to flinch, poison damage, and burn damage, attack +20% |
| Chromatic | Inert | Immune to flinch, Dragon, Dark, and Neutral damage taken -20% |
| Chromatic | Ironworker | Immune to flinch, work speed +40%, hunger drops 30% slower |
| Chromatic | Featherweight | Immune to flinch, movement speed +10%, max stamina +50% (rideable pals) |
| Astral | Unhindered | Skill cooldowns -15%, two extra mounted jumps |
| Astral | Starfire | Skill cooldowns -15%, attack +25% |
| Astral | Tide Skipper | Skill cooldowns -15%, movement speed on water +30%, Water damage taken -10% |
| Astral | Orbiting | Skill cooldowns -15%, movement speed +25% |
| Astral | Earthbound | Work speed +40%, skill cooldowns +15% |

## Gameplay

### Containment Breach

This questline begins with the Underground Researcher, who stands next to the Free Pal Alliance tower. Defeat the tower boss before you speak to them.

1. **Show the researcher all four Uncontained types.** Completing this step awards 3 technology points, the exact cost of the Pal Collider, and allows you to unlock it.
2. **Build a Pal Collider.**
3. **Show the researcher what the Pal Collider is truly capable of.**

### Wild Uncontained pals

Once you have accepted the Containment Breach quest, about 1 in 200 wild packs near you includes an Uncontained pal. It is always an alpha, 10 levels above the level it would normally have. Server admins and solo players can change the rarity in the [settings](#settings).

### Pal Collider

The Pal Collider combines two pals into one and consumes both. Any of their passives can carry over, which makes it the way to collect several Uncontained passives on one pal.

It is in the technology tree at level 52 and costs 3 technology points. It stays locked until you complete the first step of Containment Breach.

<p align="center">
  <img src="docs/images/pal-collider.png" width="520" alt="3D render of the Pal Collider, a grey machine with a large glowing hexagon and two smaller ones">
</p>

### Overfruits

Uncontained pals drop overfruits when they are defeated or caught. Overfruits raise an Uncontained pal's IVs above the usual limit of 100. Each Uncontained passive on a pal raises its maximum IV by 5, up to 120 with four. IVs above 100 are shown in purple.

<p align="center">
  <img src="docs/images/overfruits.png" width="300" alt="Icons of the Life, Power, and Stout Overfruits">
</p>

### Breeding

An egg can inherit only one Uncontained passive, and it may be a different passive of the same type.

## Steam Workshop

The Workshop version is coming soon. Until its [page](https://steamcommunity.com/sharedfiles/filedetails/?id=3864734793) is live, use the [manual installation](#manual-installation). Once it is:

**Back up your save first.** Uncontained adds passives, items, quests, and a building to your world, so a save that contains them may not load properly without the mod.

1. If you installed Uncontained by hand before, [remove that copy](#uninstalling-manually) first.
2. Subscribe to [Uncontained](https://steamcommunity.com/sharedfiles/filedetails/?id=3864734793), [UE4SS](https://steamcommunity.com/sharedfiles/filedetails/?id=3625223587), and [PalSchema](https://steamcommunity.com/sharedfiles/filedetails/?id=3625280368).
3. In the game, open **Options**, then **Mod Management**, and enable all three.
4. Restart the game.

Steam downloads updates for you. Keep a copy of your `settings.lua`, because an update may replace it with the default values.

## Manual installation

These steps, including updating and uninstalling, are for installing the mod by hand. If you use the Steam Workshop version, skip them. Uncontained is also planned for Nexus Mods.

**Back up your save first**, for the same reason as above.

### Steps

1. Install the [requirements](#requirements), then close the game.
2. Download the Uncontained zip from this repository's **Releases** page. The green Code button doesn't include the pak files, which the mod needs.
3. Extract the zip into your Palworld folder, usually `Steam/steamapps/common/Palworld`. To find it, right-click Palworld in Steam and choose **Manage**, then **Browse local files**.

### Where the files go

After installation, these are the files and folders that belong to Uncontained:

```text
Palworld/
└── Pal/
    ├── Content/
    │   └── Paks/
    │       └── ~mods/
    │           ├── UncontainedVisuals_P.pak    pal, menu, and building visuals
    │           └── UncontainedQuest_P.pak      quests, dialogue, and the researcher
    └── Binaries/
        └── Win64/
            └── ue4ss/
                └── Mods/
                    ├── Uncontained/
                    │   ├── enabled.txt         tells UE4SS to load the mod
                    │   ├── settings.lua        your settings
                    │   ├── LICENSE.txt
                    │   ├── uncontained.log     created when the game starts
                    │   ├── uncontained_previous.log
                    │   └── Scripts/
                    │       ├── main.lua
                    │       ├── log.lua
                    │       ├── menu_hooks.lua
                    │       ├── settings.lua    reads your settings, don't edit
                    │       └── features/       one script per feature
                    └── PalSchema/
                        └── mods/
                            └── Uncontained/
                                ├── metadata.json
                                ├── buildings/      the Pal Collider
                                ├── items/          overfruits
                                ├── npcs/           the researcher
                                ├── raw/            passives and quests
                                ├── resources/
                                │   └── images/     item and building icons
                                ├── spawns/         the researcher's location
                                └── translations/
                                    └── en/         English text
```

### Updating manually

Keep a copy of your `settings.lua` before you extract a new version, because the zip contains a new one with the default values.

### Uninstalling manually

Delete the two pak files and the two `Uncontained` folders shown above. Restore the save you backed up if your world no longer loads properly.

## Multiplayer

Every player needs the mod installed, including the host. Dedicated servers haven't been tested yet.

## Settings

Open `settings.lua` in a text editor, change a value, and restart the game. In multiplayer, only the host's or server's copy counts.

The file is in your Palworld folder:

- **Steam Workshop:** `Mods/NativeMods/UE4SS/Mods/UncontainedMod/settings.lua`
- **Manual installation:** `Pal/Binaries/Win64/ue4ss/Mods/Uncontained/settings.lua`

| Setting | Default | What it does |
| --- | --- | --- |
| `SpawnMessages` | `true` | Chat message when an Uncontained pal spawns nearby |
| `Rarity` | `200` | 1 wild pack in this many has an Uncontained pal. Higher is rarer, 0 turns them off |

To see Uncontained pals sooner, set `Rarity` to a low number, such as 5. They still only appear once Containment Breach has been accepted.

## Reporting a problem

Open an issue in this repository and attach `uncontained.log`, which is in the same folder as your [settings](#settings) file. The log starts over at each launch, so copy it right after the problem happens. The log from the launch before is kept as `uncontained_previous.log`.

## Repository contents

- `Uncontained/`: the Lua scripts, one file per part in `Scripts/features`
- `PalSchema/mods/Uncontained/`: passives, items, the building, quests, and texts
- `LICENSE`: the MIT License
- `UncontainedQATesting/`: internal development tools, not part of the mod or its download

You can read all of the mod's scripts and data files here before you download anything. The `Uncontained` and `PalSchema/mods/Uncontained` folders are the same ones that are in the release zip.

The look of the pals and menus, and the quest, are in the two pak files, which come with each release. They're Unreal Engine files, so they can't be read as text, but you can look inside them with a tool such as [FModel](https://fmodel.app).

## AI disclaimer

This project was created with the help of AI, primarily the Lua scripts, the Pal Collider model, the hexagon meshes, and understanding the APIs that Palworld uses. UE work, quests, and design by OwlReferences.

## License

Uncontained is released under the [MIT License](LICENSE). You may use, change, and share it, and run it on any Palworld server, public or private. If you share it or build on it, keep the copyright notice and credit OwlReferences.

The license covers Uncontained's own files. Palworld and its content belong to Pocketpair.

## Credits

Made by **OwlReferences**, known as **Dymonlord** on Steam.

With thanks to the makers of [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) and [PalSchema](https://github.com/Okaetsu/PalSchema).

This is an unofficial fan mod. It isn't affiliated with or endorsed by Pocketpair.
