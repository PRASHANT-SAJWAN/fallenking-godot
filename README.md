# The Fallen King (Godot 4.8)

An open-world action RPG prototype. The look is a 3D world (terrain, cliffs, water and buildings) dressed in 16 px-per-metre pixel textures, with upright pixel-art sprites for characters, trees and items. It has real-time lights and shadows, a day-night cycle, bloom and a tilt-shift depth-of-field camera.

## Download and play

No install needed. Download the build for your computer, unzip it and run it.

| Computer | Download | Size |
|---|---|---|
| **Windows** 10/11 (64-bit) | [TheFallenKing-Windows.zip](https://github.com/PRASHANT-SAJWAN/fallenking-godot/releases/latest/download/TheFallenKing-Windows.zip) | 38 MB |
| **macOS** 11+ (Apple Silicon and Intel) | [TheFallenKing-macOS.zip](https://github.com/PRASHANT-SAJWAN/fallenking-godot/releases/latest/download/TheFallenKing-macOS.zip) | 59 MB |

All versions are on the [Releases page](https://github.com/PRASHANT-SAJWAN/fallenking-godot/releases).

### Windows
1. Download **TheFallenKing-Windows.zip**, right-click it and choose **Extract All**.
2. Double-click **TheFallenKing.exe**.
3. If a blue "Windows protected your PC" box appears, click **More info**, then **Run anyway**.
   This shows for any game that isn't signed with a paid certificate.

### macOS
1. Download **TheFallenKing-macOS.zip** and double-click it to unzip. You get **The Fallen King.app**
   (you can drag it into Applications).
2. The first time, **right-click** the app, choose **Open**, then **Open** again.
   This is needed because the app isn't notarized by Apple.
3. If macOS says the app "is damaged" or still won't open, go to **System Settings → Privacy & Security**,
   scroll down and click **Open Anyway**. Or run this once in Terminal:
   `xattr -dr com.apple.quarantine "/Applications/The Fallen King.app"`

### Requirements
A graphics card with Vulkan (Windows) or Metal (macOS) support. Most computers from 2016 on are fine.
Saves are kept in your user folder, so they survive updates.

## Run from source

```
godot --path ~/Repositories/fallenking-godot          # play (needs Godot 4.8)
godot -e --path ~/Repositories/fallenking-godot       # open in the editor
```

### Build the downloads yourself
Install the Godot 4.8 export templates (Editor → Manage Export Templates), then:
```
mkdir -p builds/macos builds/windows
godot --headless --export-release "macOS" builds/macos/TheFallenKing.zip
godot --headless --export-release "Windows Desktop" builds/windows/TheFallenKing.exe
```

## Controls

| Key | Action |
|---|---|
| WASD | Move (relative to the camera) |
| Left mouse (hold) | Attack or use the held item in the direction you face |
| Mouse | Turn the camera around the knight and tilt it, from the overhead default down to just above the ground. The pointer only appears on the inventory, map, skill and pause screens, and while holding something to build |
| Right mouse (hold) | Bows, staffs, the boomerang and yoyos: aim. Swords, spears, tools and an empty hand: press to raise a forcefield around the knight for 2 seconds. It stops attacks from every side and shoves attackers back. A hit in its first 0.4 seconds (gold bubble) is a parry: attackers all around are thrown much further and stunned for 1 second. The forcefield then recharges for 5 seconds (shield button next to the hotbar). Aim: the mouse moves a crosshair; the knight turns to it and left mouse fires or swings there. The crosshair's gap is your aim error: it opens when aiming starts, while walking, after a shot or a dodge, and closes in about a second when you stand still. Over a creature it turns red and brackets its hit box |
| Mouse wheel | Zoom the camera |
| Space | Dodge roll (brief invulnerability) |
| F / E | Interact: ride or tame a horse, milk, shear, open a chest, rest, pick berries |
| 1-0 | Hotbar slot |
| I / Tab | Pack, equipment, trash, chest and crafting |
| M | World map: a planet you can spin; zoom in for the detailed map |
| K | Skill tree (placeholder) |
| H | Quick heal |
| Esc | Close a panel, or pause (save, quit) |
| F1 | Debug: one of every weapon and plenty of materials |

Holding an axe or pickaxe outlines what it will hit: the tree, rock or structure in front of
you (or under the crosshair while aiming). Breaking a placed structure puts it back in your pack.

Holding a placeable item (workbench, campfire, chest, hut kit...) frees the mouse pointer: a see-through
preview the size of the building follows it, green where you can build and red where you can't, with a
ring showing your 7 m build range. Left-click builds. Switch to another hotbar slot to get mouse-look back.

## Boss Arena (playtest)

Pick **Boss Arena (playtest)** on the title screen, or run with `-- --arena`. You start at level 8
with a full kit, alone in an endless flat desert under a standing sandstorm (about 40% visibility).
The **Dune Devourer** sandworm hunts you: it is 10 knights long and 3 wide. Nothing in the arena is saved.
When the worm dies, a new one rises 8 seconds later.

| Phase | What happens | What to do |
|---|---|---|
| Burrow | A sand wake races at you: a bulge in the sand, dark bumps, ripples and dust. It speeds up as it closes in. Near it the ground rumbles and slows you to half speed. | Keep moving |
| Dolphin leap | A short wake surge, then it bursts out of one hole and arcs high over you into a second hole. The body streams through both holes. Low rings hurt on contact. | Dodge sideways, or hit the low rings |
| Eruption | A ring expands under you for 0.9 s, then it shoots straight up (area damage). It hovers and roars for 1.2–1.6 s, spits 5 stone shards, then sinks back down the same hole. | Get out of the ring, then hit it while it hovers |
| Dive deep | Run more than ~48 m away and it sinks into deep sand, vanishes and heals. Come back and it erupts under you. | Stay and fight |

Two leaps, then an eruption, on repeat. The forcefield parry stuns it for 1 s.

**How the body moves** (`scripts/sandworm.gd`): the head leaves a path point every 2.5 units of travel,
and ring *i* sits exactly *i* × `segmentSpacing` behind it on that path. Rings below the sand are not drawn.
Every time the head breaks the surface it leaves a `sand_mound` hole, which stays until the tail clears it
and then fades over 1.2 s. Rings in the air cast shadows that shrink with height. All the tunables
(`segmentCount`, `segmentSpacing`, `burrowSpeed`, `turnRate`, `eruptTelegraphMs`, `eruptHoldMs`,
`eruptHeight`, `dolphinSpeed`, `dolphinJumpVz`, `gravity`, ...) are at the top of the file, in spec
units (`UNIT` = 0.25 m).

**Sprites:** `tools/gen_boss.py` draws `sandworm_head_open`, `sandworm_head_closed`, `sandworm_segment`,
`sandworm_segment_b`, `sandworm_tail` and `sand_mound` into `assets/boss.png`. To use your own art, put
transparent PNGs with those names in `assets/sandworm/` (head facing right) and rerun the script.

## Seeing through things

Anything between the camera and the knight (trees, roofs, walls, rocks) is stippled away in a small
circle around the knight, so you, your pickups and nearby enemies stay visible. While aiming, the same
happens around the crosshair, but only when nothing solid stands between you and the target; if a tree
or wall blocks the shot, it stays solid so you can see why.

## Features

- **World:** a seeded 1536 x 1024 tile continent, laid out like the World Blueprint but stretched
  wide. Each seed shifts the regions, coastline, lakes and islands, so no two worlds match.
  | Region | Where | Level | Veil at its borders | Boss (lair) |
  |---|---|---|---|---|
  | Kingsmeadow (meadow) | centre and south | 1-2 | mist | Bramble Brute (Old Barrow) |
  | Elderwood (forest) | west | 2-3 | a wall of dense forest | Alpha Duskfang (Wolf Den) |
  | Sunscar Dunes (desert) | south-west | 3-4 | sand-dune haze | The Sun-Scorched King (Sunken Tomb) |
  | Mirefen (swamp) | middle east | 3-5 | mist | The Bog Mother (Sunken Pool) |
  | Coral Isles (islands) | off the east coast | 4-5 | mist | Tidecaller (Wreck Shoal) |
  | Frostpeak (snow) | north-west | 5-6 | snow-hail | Rimebone Warden (Frost Keep) |
  | Ashen Caldera (volcanic) | north-east, round a lava volcano | 6-7 | ash smoke | Cinder Maw (Caldera Rim) |
  - **Veils:** where two regions meet there is a band about 36 tiles wide. Fog closes in, the region's
    weather blows through, and hardly any monsters or animals spawn. Each side shows its own region's veil.
    Roads are the clear way through. From inside a region you only see your own region's veil: it thickens
    towards the border into a soft wall, and nothing past it is visible (that includes islands out at sea)
    until you cross over. Then the wall swaps to hide the region you just left (`shaders/veil_wall.gdshader`).
  - **Region life:** each region has its own monsters by day and by night, its own livestock and its own
    level band. A banner names the region as you enter it.
  - **Bosses:** each region has one boss in a stone-ringed arena far from its towns. It wakes when you come
    within 40 tiles, stays near its lair, and winds up a ground slam that the forcefield can block or parry.
    Beaten bosses stay dead (saved) and drop rare loot. Lairs are shown on the map.
  - every region has a capital and 1-3 villages: a cobbled plaza with a waystone, well, market stalls and
    crafting stations; four wide avenues out to a ring street; cottages, stone houses, huts, watchtowers and
    a manor on their own lots; torch-lit streets; fenced wheat fields on the outskirts
  - towns joined by wide dirt highways with cleared verges and bridges
  - terraced peaks and mesas holding copper, iron and gold
  - view-only life: cloud shadows sweeping over the land, thin cloud wisps, flocks of birds

  The ground streams in 32 x 32 chunks, and the full map can be zoomed. On the minimap, flat map and globe, a red arrow shows which way the knight faces, with a faint wedge for the camera view.
- **Inventory:** a 50-slot pack with a 10-slot hotbar. Left-click picks up or swaps a stack, right-click takes one item, and shift-click quick-moves. There are slots for head, body, legs and two accessories, plus a trash slot and chests. Recipes unlock near a workbench, furnace, anvil or campfire.
- **Weapons:** swords (including the Blood Blade, which fires crescents), a spear, yoyos you hold at the cursor, bows with arrows, fire, frost and arcane staffs, a boomerang, axes and pickaxes. Hits come with knockback, critical hits, hit-stop, screen shake and damage numbers.
- **Creatures:** slimes vary by region, and there are zombies (more at night), skeleton archers, wolves that lunge, and bats. Each region has its own level band (see the table above).
- **Livestock and mounts:**
  - cows give milk; sheep can be sheared and regrow their wool
  - chickens lay eggs; pigs give meat
  - a wild horse is tamed with an apple, after which you can ride it at twice your walking speed
- **Building:** campfires, torches, workbenches, furnaces, anvils, chests, log walls and fences, plus prebuilt huts, cottages, watchtowers and waystones. Mining a structure with a pickaxe takes it down and returns it as an item.
- **Progression:** you earn XP and level up, gaining more life and mana and a skill point each level. The skill tree has no skills yet.
- **Saving:** saves happen from the pause menu and automatically every 2 minutes. The whole world is saved, including the buildings you placed, your tamed horses and the bosses you have beaten. Saves from before the wide continent are not loaded (start a New world).

## Art

`tools/gen_art.py` draws all of the current pixel art: terrain, objects, characters, items, effects and building textures. You can replace any PNG in `assets/` with your own art of the same size. Sprite rectangles are listed in each atlas's `.json` file.

## Code (`scripts/`)

| File | What it does |
|---|---|
| `data.gd` | Tables for terrain, objects, items, recipes, creatures and structures; atlases; input setup |
| `game.gd` | Inventory, crafting, stats, XP and saving |
| `sandworm.gd` | The Dune Devourer boss: segmented body on the head's path, burrow, breach, eruption and dive-deep phases |
| `worldgen.gd` | Blueprint continent, regions and veils, ore, towns, boss lairs, roads and the map image |
| `world.gd` | Chunk meshes, water, object MultiMeshes, collision, structures |
| `player.gd`, `enemy.gd`, `animal.gd`, `projectile.gd`, `pickup.gd` | Things that move in the world |
| `structures.gd` | 3D models for placeable structures |
| `fx.gd` | Visual effects |
| `ui.gd` | All interface screens |
| `main.gd` | Game loop, camera, lighting, spawning and combat |

## Test flags

Put these after `--` on the command line:

- `--autostart`, `--seed=N`, `--continue`
- `--biome=<terrain id>`, `--time=0.85`, `--kit`, `--mobs`, `--ride`, `--build`
- `--sel=<item>`, `--swing`, `--aim`, `--yaw=deg`, `--pitch=deg`, `--zoom=dist`, `--panel=inv|map|skills`
- `--veil=mist|forest|sand|snow|ash` (`--depth=0.8`): start inside a veil; `--lair=N`: start at a boss lair; `--killboss=S`; `--mapdump=<file.png>` (also writes a region/veil map)
- `--arena`: boss arena; `--wormlog` (print worm phases), `--wormstate=N --wormt=S`: screenshot when the worm enters phase N (0 burrow, 1 surge, 2 dolphin leap, 3 warning, 4 rise, 5 hover, 6 sink); `--wormflee=S`, `--parrytest`
- `--shot=<file.png>`, `--delay=S`: save a screenshot after S seconds, then quit
