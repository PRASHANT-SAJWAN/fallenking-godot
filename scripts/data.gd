extends Node
## Static game data: terrain, world objects, items, recipes, creatures, structures,
## plus the sprite atlases and shared materials. Autoloaded as `Data`.

const W := 1536              # world is W x H tiles, 1 tile = 1 m (wide continent)
const H := 1024
const CHUNK := 32
const PITCH := 52.0          # default camera tilt (degrees below the horizon)
const PITCH_MIN := 12.0     # lowest tilt: just above the ground
const PITCH_MAX := 52.0     # highest tilt: the default overhead angle
var pitch := PITCH           # current tilt; the mouse changes it in play
var SV := 1.0 / cos(deg_to_rad(PITCH))   # upright sprites are stretched by this so pixels look square on screen
var cam_yaw := 0.0                       # camera orbit angle; sprite planes turn to face it


## World ground vector (x, z) -> screen vector (x right, y down) for the current camera yaw.
func to_screen(v: Vector2) -> Vector2:
	return v.rotated(cam_yaw)


## Screen vector (x right, y down) -> world ground vector (x, z).
func from_screen(v: Vector2) -> Vector2:
	return v.rotated(-cam_yaw)


## Screen-space roll angle for a card pointing along a world ground direction.
func screen_angle(v: Vector2) -> float:
	var s := to_screen(v)
	return atan2(-s.y, s.x)

# ---------------------------------------------------------------- terrain
enum { T_DEEP, T_SHALLOW, T_SAND, T_GRASS, T_FOREST, T_PATH, T_SNOW, T_DESERT, T_SWAMP, T_ASH, T_ROCK, T_ICE, T_COBBLE, T_BRIDGE, T_LAVA, T_FARM }
const TEX_CLIFF := 16
const TEX_DIRTSIDE := 17
const TEX_SNOWSIDE := 18
const TEX_SANDSIDE := 19
const TEX_WETSAND := 20

const TER_NAMES := ["Deep sea", "Shallows", "Beach", "Meadow", "Forest", "Road", "Tundra", "Desert", "Swamp", "Ashlands", "Mountain", "Ice", "Plaza", "Bridge", "Lava", "Farmland"]
const TER_MAP := [Color8(28, 62, 112), Color8(58, 128, 168), Color8(226, 200, 140), Color8(98, 162, 72), Color8(52, 112, 58), Color8(176, 140, 92), Color8(232, 238, 246), Color8(222, 170, 98), Color8(82, 102, 62), Color8(74, 64, 66), Color8(118, 116, 124), Color8(172, 212, 236), Color8(156, 154, 160), Color8(140, 100, 60), Color8(244, 104, 30), Color8(112, 76, 46)]

# ---------------------------------------------------------------- world objects
const O_STRUCT := 200
# id: [sprite key, variants, solid, hp, tool, power, drops [[item, min, max, chance]], sway, label]
var OBJ := {
	1: ["oak", 3, true, 30, "axe", 0, [["wood", 3, 5, 1.0]], 1.0, "Oak"],
	2: ["forestoak", 3, true, 36, "axe", 0, [["wood", 4, 6, 1.0]], 0.9, "Old oak"],
	3: ["birch", 2, true, 24, "axe", 0, [["wood", 3, 4, 1.0]], 1.2, "Birch"],
	4: ["autumn", 2, true, 30, "axe", 0, [["wood", 3, 5, 1.0]], 1.0, "Maple"],
	5: ["apple", 2, true, 30, "axe", 0, [["wood", 3, 4, 1.0], ["apple", 1, 3, 1.0]], 1.0, "Apple tree"],
	6: ["pine", 3, true, 30, "axe", 0, [["wood", 3, 5, 1.0]], 0.6, "Pine"],
	7: ["snowpine", 3, true, 30, "axe", 0, [["wood", 3, 5, 1.0]], 0.5, "Snowy pine"],
	8: ["palm", 2, true, 24, "axe", 0, [["wood", 2, 4, 1.0]], 1.4, "Palm"],
	9: ["dead", 2, true, 18, "axe", 0, [["wood", 1, 3, 1.0]], 0.2, "Dead tree"],
	10: ["swamptree", 2, true, 30, "axe", 0, [["wood", 3, 5, 1.0], ["mushroom", 0, 1, 0.5]], 0.6, "Swamp tree"],
	11: ["cactus", 2, true, 14, "axe", 0, [["wood", 1, 2, 1.0]], 0.0, "Cactus"],
	12: ["rock", 2, true, 30, "pick", 1, [["stone", 2, 4, 1.0]], 0.0, "Rock"],
	13: ["sandrock", 2, true, 26, "pick", 1, [["stone", 2, 3, 1.0]], 0.0, "Sandstone"],
	14: ["snowrock", 2, true, 30, "pick", 1, [["stone", 2, 4, 1.0]], 0.0, "Frozen rock"],
	15: ["obsidian", 2, true, 50, "pick", 2, [["stone", 3, 5, 1.0], ["gold_ore", 0, 2, 0.4]], 0.0, "Obsidian"],
	16: ["copperrock", 1, true, 36, "pick", 1, [["copper_ore", 2, 4, 1.0], ["stone", 1, 2, 1.0]], 0.0, "Copper vein"],
	17: ["ironrock", 1, true, 46, "pick", 2, [["iron_ore", 2, 4, 1.0], ["stone", 1, 2, 1.0]], 0.0, "Iron vein"],
	18: ["goldrock", 1, true, 60, "pick", 3, [["gold_ore", 2, 3, 1.0], ["stone", 1, 2, 1.0]], 0.0, "Gold vein"],
	19: ["bush", 1, false, 6, "any", 0, [["wood", 1, 1, 0.6]], 0.6, "Bush"],
	20: ["berrybush", 1, false, 1, "any", 0, [["berries", 2, 4, 1.0]], 0.6, "Berry bush"],
	21: ["berrybush_empty", 1, false, 0, "", 0, [], 0.6, "Berry bush"],
	22: ["tuft", 1, false, 0, "", 0, [], 2.0, ""],
	23: ["flowers", 1, false, 0, "", 0, [], 2.0, ""],
	24: ["flowers2", 1, false, 0, "", 0, [], 2.0, ""],
	25: ["snowtuft", 1, false, 0, "", 0, [], 1.5, ""],
	26: ["drybush", 1, false, 0, "", 0, [], 1.0, ""],
	27: ["reeds", 1, false, 0, "", 0, [], 2.0, ""],
	28: ["mushroom", 1, false, 1, "any", 0, [["mushroom", 1, 2, 1.0]], 0.0, "Mushrooms"],
	29: ["wheat", 1, false, 0, "", 0, [], 2.2, ""],
}
const TREE_IDS := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]

# ---------------------------------------------------------------- items
# style: swing | thrust | yoyo | bow | staff | boomerang | tool | consume | place | material | armor | accessory | ammo
var ITEMS := {
	# weapons
	"wood_sword": {"name": "Wooden Sword", "style": "swing", "dmg": 7, "use": 0.42, "kb": 4.0, "reach": 1.7, "rarity": 0},
	"copper_sword": {"name": "Copper Sword", "style": "swing", "dmg": 10, "use": 0.38, "kb": 5.0, "reach": 1.8, "rarity": 0},
	"iron_broadsword": {"name": "Iron Broadsword", "style": "swing", "dmg": 17, "use": 0.42, "kb": 6.5, "reach": 2.2, "rarity": 1},
	"blood_blade": {"name": "Blood Blade", "style": "swing", "dmg": 34, "use": 0.32, "kb": 6.0, "reach": 2.4, "rarity": 4, "shoot": "blood", "desc": "Every swing looses a crescent of blood."},
	"iron_spear": {"name": "Iron Spear", "style": "thrust", "dmg": 15, "use": 0.48, "kb": 5.5, "reach": 3.0, "rarity": 1},
	"wood_yoyo": {"name": "Wooden Yoyo", "style": "yoyo", "dmg": 8, "use": 0.25, "kb": 2.5, "reach": 5.5, "speed": 10.0, "rarity": 0, "desc": "Hold to keep it spinning at the cursor."},
	"gold_yoyo": {"name": "Golden Yoyo", "style": "yoyo", "dmg": 17, "use": 0.25, "kb": 3.0, "reach": 8.0, "speed": 13.0, "rarity": 2, "desc": "Hold to keep it spinning at the cursor."},
	"wood_bow": {"name": "Wooden Bow", "style": "bow", "dmg": 7, "use": 0.62, "kb": 1.5, "speed": 18.0, "rarity": 0, "desc": "Uses arrows."},
	"iron_bow": {"name": "Iron Bow", "style": "bow", "dmg": 11, "use": 0.48, "kb": 2.0, "speed": 22.0, "rarity": 1, "desc": "Uses arrows."},
	"boomerang": {"name": "Boomerang", "style": "boomerang", "dmg": 10, "use": 0.5, "kb": 6.0, "reach": 7.0, "speed": 13.0, "rarity": 0},
	"ember_staff": {"name": "Ember Staff", "style": "staff", "dmg": 18, "use": 0.5, "kb": 4.0, "mana": 7, "speed": 13.0, "shoot": "fire", "rarity": 2, "desc": "Fireballs burst on impact."},
	"frost_staff": {"name": "Frost Staff", "style": "staff", "dmg": 13, "use": 0.34, "kb": 2.0, "mana": 5, "speed": 17.0, "shoot": "ice", "rarity": 1, "desc": "Piercing shards that slow."},
	"arcane_staff": {"name": "Arcane Staff", "style": "staff", "dmg": 20, "use": 0.42, "kb": 3.0, "mana": 8, "speed": 11.0, "shoot": "arcane", "rarity": 3, "desc": "Bolts seek the nearest foe."},
	# tools
	"copper_axe": {"name": "Copper Axe", "style": "tool", "tool": "axe", "power": 1, "dmg": 5, "use": 0.4, "kb": 3.0, "reach": 1.6, "rarity": 0},
	"copper_pick": {"name": "Copper Pickaxe", "style": "tool", "tool": "pick", "power": 1, "dmg": 4, "use": 0.36, "kb": 2.0, "reach": 1.6, "rarity": 0},
	"iron_pick": {"name": "Iron Pickaxe", "style": "tool", "tool": "pick", "power": 2, "dmg": 6, "use": 0.32, "kb": 2.0, "reach": 1.7, "rarity": 1},
	"gold_pick": {"name": "Gold Pickaxe", "style": "tool", "tool": "pick", "power": 3, "dmg": 8, "use": 0.28, "kb": 2.0, "reach": 1.8, "rarity": 2},
	# materials
	"wood": {"name": "Wood", "style": "material"},
	"stone": {"name": "Stone", "style": "material"},
	"copper_ore": {"name": "Copper Ore", "style": "material"},
	"iron_ore": {"name": "Iron Ore", "style": "material"},
	"gold_ore": {"name": "Gold Ore", "style": "material"},
	"copper_bar": {"name": "Copper Bar", "style": "material"},
	"iron_bar": {"name": "Iron Bar", "style": "material"},
	"gold_bar": {"name": "Gold Bar", "style": "material"},
	"gel": {"name": "Gel", "style": "material"},
	"leather": {"name": "Leather", "style": "material"},
	"wool": {"name": "Wool", "style": "material"},
	"feather": {"name": "Feather", "style": "material"},
	"bone": {"name": "Bone", "style": "material"},
	"weapon_gem": {"name": "Blood Gem", "style": "material", "rarity": 3},
	"arrow": {"name": "Arrow", "style": "ammo", "stack": 999},
	# food and potions: heal, mana
	"apple": {"name": "Apple", "style": "consume", "heal": 10, "desc": "Feed one to a wild horse to tame it."},
	"berries": {"name": "Berries", "style": "consume", "heal": 6},
	"mushroom": {"name": "Mushroom", "style": "consume", "heal": 4},
	"raw_meat": {"name": "Raw Meat", "style": "consume", "heal": 4, "desc": "Cook it at a campfire."},
	"cooked_meat": {"name": "Cooked Meat", "style": "consume", "heal": 35},
	"egg": {"name": "Egg", "style": "consume", "heal": 8},
	"milk": {"name": "Milk", "style": "consume", "heal": 15},
	"health_potion": {"name": "Healing Potion", "style": "consume", "heal": 80, "potion": true, "rarity": 1},
	"mana_potion": {"name": "Mana Potion", "style": "consume", "mana": 100, "rarity": 1},
	# armour: slot 0 head, 1 body, 2 legs; accessories go in 3..4
	"copper_helmet": {"name": "Copper Helmet", "style": "armor", "slot": 0, "def": 2},
	"copper_chest": {"name": "Copper Chainmail", "style": "armor", "slot": 1, "def": 3},
	"copper_legs": {"name": "Copper Greaves", "style": "armor", "slot": 2, "def": 2},
	"iron_helmet": {"name": "Iron Helmet", "style": "armor", "slot": 0, "def": 4, "rarity": 1},
	"iron_chest": {"name": "Iron Chainmail", "style": "armor", "slot": 1, "def": 6, "rarity": 1},
	"iron_legs": {"name": "Iron Greaves", "style": "armor", "slot": 2, "def": 4, "rarity": 1},
	"swift_boots": {"name": "Swift Boots", "style": "accessory", "speed": 0.2, "rarity": 1, "desc": "+20% movement speed"},
	"vigor_band": {"name": "Band of Vigor", "style": "accessory", "regen": 2.0, "rarity": 2, "desc": "+2 life regeneration"},
	# placeables
	"workbench": {"name": "Workbench", "style": "place", "place": "workbench"},
	"furnace": {"name": "Furnace", "style": "place", "place": "furnace"},
	"anvil": {"name": "Anvil", "style": "place", "place": "anvil"},
	"campfire": {"name": "Campfire", "style": "place", "place": "campfire"},
	"chest": {"name": "Chest", "style": "place", "place": "chest"},
	"torch": {"name": "Torch", "style": "place", "place": "torch"},
	"wood_wall": {"name": "Log Wall", "style": "place", "place": "wood_wall"},
	"fence": {"name": "Fence", "style": "place", "place": "fence"},
	"hut_kit": {"name": "Hut (prebuilt)", "style": "place", "place": "hut", "rarity": 1, "desc": "A small log hut. Rest inside to set your spawn."},
	"cottage_kit": {"name": "Cottage (prebuilt)", "style": "place", "place": "cottage", "rarity": 2, "desc": "Timber cottage. Rest inside to set your spawn."},
	"tower_kit": {"name": "Watchtower (prebuilt)", "style": "place", "place": "tower", "rarity": 2},
	"waystone_kit": {"name": "Waystone (prebuilt)", "style": "place", "place": "waystone", "rarity": 3, "desc": "Marks a fast-travel point on the map."},
}
const RARITY_COL := [Color(1, 1, 1), Color(0.55, 0.65, 1), Color(0.45, 1, 0.45), Color(1, 0.65, 0.25), Color(1, 0.35, 0.4)]

# station: "" = by hand
var RECIPES := [
	{"out": "workbench", "n": 1, "need": {"wood": 10}, "at": ""},
	{"out": "torch", "n": 3, "need": {"wood": 1, "gel": 1}, "at": ""},
	{"out": "campfire", "n": 1, "need": {"wood": 8, "stone": 2}, "at": ""},
	{"out": "wood_sword", "n": 1, "need": {"wood": 7}, "at": "workbench"},
	{"out": "wood_bow", "n": 1, "need": {"wood": 10}, "at": "workbench"},
	{"out": "arrow", "n": 15, "need": {"wood": 1, "stone": 1}, "at": "workbench"},
	{"out": "wood_yoyo", "n": 1, "need": {"wood": 8, "gel": 3}, "at": "workbench"},
	{"out": "boomerang", "n": 1, "need": {"wood": 9}, "at": "workbench"},
	{"out": "chest", "n": 1, "need": {"wood": 8, "copper_bar": 2}, "at": "workbench"},
	{"out": "furnace", "n": 1, "need": {"stone": 20, "wood": 4, "torch": 3}, "at": "workbench"},
	{"out": "wood_wall", "n": 4, "need": {"wood": 2}, "at": "workbench"},
	{"out": "fence", "n": 4, "need": {"wood": 2}, "at": "workbench"},
	{"out": "swift_boots", "n": 1, "need": {"leather": 6, "feather": 4}, "at": "workbench"},
	{"out": "hut_kit", "n": 1, "need": {"wood": 40, "stone": 10}, "at": "workbench"},
	{"out": "cottage_kit", "n": 1, "need": {"wood": 60, "stone": 30, "wool": 6, "iron_bar": 4}, "at": "workbench"},
	{"out": "tower_kit", "n": 1, "need": {"stone": 50, "wood": 30, "copper_bar": 4}, "at": "workbench"},
	{"out": "copper_bar", "n": 1, "need": {"copper_ore": 3}, "at": "furnace"},
	{"out": "iron_bar", "n": 1, "need": {"iron_ore": 3}, "at": "furnace"},
	{"out": "gold_bar", "n": 1, "need": {"gold_ore": 4}, "at": "furnace"},
	{"out": "anvil", "n": 1, "need": {"iron_bar": 6}, "at": "workbench"},
	{"out": "copper_sword", "n": 1, "need": {"copper_bar": 8}, "at": "anvil"},
	{"out": "copper_axe", "n": 1, "need": {"copper_bar": 8, "wood": 3}, "at": "anvil"},
	{"out": "copper_pick", "n": 1, "need": {"copper_bar": 10, "wood": 3}, "at": "anvil"},
	{"out": "copper_helmet", "n": 1, "need": {"copper_bar": 12}, "at": "anvil"},
	{"out": "copper_chest", "n": 1, "need": {"copper_bar": 18}, "at": "anvil"},
	{"out": "copper_legs", "n": 1, "need": {"copper_bar": 14}, "at": "anvil"},
	{"out": "iron_broadsword", "n": 1, "need": {"iron_bar": 10}, "at": "anvil"},
	{"out": "iron_spear", "n": 1, "need": {"iron_bar": 9, "wood": 4}, "at": "anvil"},
	{"out": "iron_bow", "n": 1, "need": {"iron_bar": 8}, "at": "anvil"},
	{"out": "iron_pick", "n": 1, "need": {"iron_bar": 12, "wood": 3}, "at": "anvil"},
	{"out": "iron_helmet", "n": 1, "need": {"iron_bar": 15}, "at": "anvil"},
	{"out": "iron_chest", "n": 1, "need": {"iron_bar": 22}, "at": "anvil"},
	{"out": "iron_legs", "n": 1, "need": {"iron_bar": 18}, "at": "anvil"},
	{"out": "frost_staff", "n": 1, "need": {"iron_bar": 8, "feather": 6, "gel": 10}, "at": "anvil"},
	{"out": "ember_staff", "n": 1, "need": {"gold_bar": 8, "gel": 15}, "at": "anvil"},
	{"out": "gold_yoyo", "n": 1, "need": {"gold_bar": 10, "gel": 8}, "at": "anvil"},
	{"out": "gold_pick", "n": 1, "need": {"gold_bar": 12, "wood": 3}, "at": "anvil"},
	{"out": "vigor_band", "n": 1, "need": {"gold_bar": 6, "berries": 10}, "at": "anvil"},
	{"out": "waystone_kit", "n": 1, "need": {"stone": 30, "gold_bar": 5}, "at": "anvil"},
	{"out": "blood_blade", "n": 1, "need": {"gold_bar": 12, "bone": 20, "weapon_gem": 1}, "at": "anvil"},
	{"out": "cooked_meat", "n": 1, "need": {"raw_meat": 1}, "at": "campfire"},
	{"out": "health_potion", "n": 1, "need": {"berries": 3, "mushroom": 1, "gel": 1}, "at": "campfire"},
	{"out": "mana_potion", "n": 1, "need": {"berries": 2, "feather": 1, "gel": 1}, "at": "campfire"},
]

# ---------------------------------------------------------------- creatures
# kind: hop | walk | fly. drops [[item, min, max, chance]]
var ENEMIES := {
	"slime_green": {"name": "Green Slime", "kind": "hop", "hp": 14, "dmg": 7, "speed": 3.0, "xp": 4, "r": 0.4, "drops": [["gel", 1, 2, 1.0]], "col": Color(0.4, 0.85, 0.3)},
	"slime_blue": {"name": "Blue Slime", "kind": "hop", "hp": 22, "dmg": 9, "speed": 3.2, "xp": 6, "r": 0.4, "drops": [["gel", 1, 3, 1.0]], "col": Color(0.3, 0.55, 0.95)},
	"slime_sand": {"name": "Sand Slime", "kind": "hop", "hp": 26, "dmg": 11, "speed": 3.4, "xp": 7, "r": 0.4, "drops": [["gel", 2, 3, 1.0]], "col": Color(0.85, 0.7, 0.3)},
	"slime_ice": {"name": "Ice Slime", "kind": "hop", "hp": 30, "dmg": 12, "speed": 3.0, "xp": 8, "r": 0.4, "drops": [["gel", 2, 3, 1.0]], "col": Color(0.6, 0.85, 0.95)},
	"slime_lava": {"name": "Lava Slime", "kind": "hop", "hp": 40, "dmg": 16, "speed": 3.6, "xp": 12, "r": 0.4, "drops": [["gel", 2, 4, 1.0], ["weapon_gem", 1, 1, 0.04]], "col": Color(1, 0.4, 0.1)},
	"slime_purple": {"name": "Bog Slime", "kind": "hop", "hp": 28, "dmg": 11, "speed": 3.3, "xp": 8, "r": 0.4, "drops": [["gel", 2, 3, 1.0]], "col": Color(0.6, 0.3, 0.85)},
	"zombie": {"name": "Zombie", "kind": "walk", "hp": 36, "dmg": 13, "speed": 2.2, "xp": 9, "r": 0.35, "drops": [["leather", 0, 1, 0.6]], "col": Color(0.4, 0.6, 0.3)},
	"skeleton": {"name": "Skeleton", "kind": "walk", "hp": 44, "dmg": 15, "speed": 2.5, "xp": 12, "r": 0.35, "ranged": true, "drops": [["bone", 1, 3, 1.0], ["arcane_staff", 1, 1, 0.03], ["weapon_gem", 1, 1, 0.03]], "col": Color(0.9, 0.88, 0.8)},
	"bat": {"name": "Cave Bat", "kind": "fly", "hp": 16, "dmg": 10, "speed": 4.2, "xp": 5, "r": 0.3, "drops": [["leather", 0, 1, 0.3]], "col": Color(0.4, 0.3, 0.55)},
	"wolf": {"name": "Wolf", "kind": "walk", "hp": 34, "dmg": 14, "speed": 4.4, "xp": 9, "r": 0.4, "lunge": true, "drops": [["leather", 1, 2, 1.0], ["raw_meat", 1, 1, 0.8]], "col": Color(0.5, 0.5, 0.55)},
}

var ANIMALS := {
	"cow": {"name": "Cow", "hp": 30, "speed": 1.3, "r": 0.5, "xp": 2, "drops": [["raw_meat", 2, 3, 1.0], ["leather", 1, 2, 1.0]]},
	"pig": {"name": "Pig", "hp": 24, "speed": 1.5, "r": 0.4, "xp": 2, "drops": [["raw_meat", 2, 4, 1.0]]},
	"sheep": {"name": "Sheep", "hp": 22, "speed": 1.3, "r": 0.4, "xp": 2, "drops": [["raw_meat", 1, 2, 1.0], ["wool", 1, 2, 1.0]]},
	"chicken": {"name": "Chicken", "hp": 8, "speed": 1.6, "r": 0.25, "xp": 1, "drops": [["feather", 1, 2, 1.0], ["raw_meat", 1, 1, 0.7]]},
	"horse": {"name": "Horse", "hp": 60, "speed": 2.4, "r": 0.55, "xp": 3, "drops": [["leather", 2, 3, 1.0]]},
}

# ---------------------------------------------------------------- biomes
# Regions of the continent. Each has its own monsters (by day and night, weighted),
# livestock, a level band, a boss in a lair, and a veil: the weather wall at its borders.
enum { B_OCEAN, B_GRASS, B_FOREST, B_SWAMP, B_DESERT, B_SNOW, B_VOLCANIC, B_TROPICAL }
var BIOMES := [
	{"name": "Open Sea", "veil": "mist", "lv": [1, 1], "day": [], "night": [], "animals": []},
	{"name": "Kingsmeadow", "veil": "mist", "lv": [1, 2],
		"day": [["slime_green", 6], ["slime_blue", 2]], "night": [["zombie", 5], ["slime_blue", 2], ["bat", 1]],
		"animals": [["cow", 2], ["sheep", 2], ["pig", 2], ["chicken", 3], ["horse", 1]],
		"boss": {"base": "zombie", "name": "Bramble Brute", "lair": "Old Barrow", "hp": 8.4, "dmg": 1.15, "scale": 2.4, "tint": Color(0.75, 1.0, 0.6), "xp": 120,
			"drops": [["weapon_gem", 1, 1, 1.0], ["iron_ore", 4, 8, 1.0], ["health_potion", 2, 3, 1.0]]}},
	{"name": "Elderwood", "veil": "forest", "lv": [2, 3],
		"day": [["wolf", 4], ["slime_green", 3]], "night": [["wolf", 4], ["zombie", 3], ["bat", 2]],
		"animals": [["pig", 3], ["chicken", 2], ["horse", 1]],
		"boss": {"base": "wolf", "name": "Alpha Duskfang", "lair": "Wolf Den", "hp": 8.4, "dmg": 1.15, "scale": 2.3, "tint": Color(0.55, 0.5, 0.6), "xp": 180,
			"drops": [["weapon_gem", 1, 2, 1.0], ["leather", 6, 10, 1.0], ["swift_boots", 1, 1, 0.5]]}},
	{"name": "Mirefen", "veil": "mist", "lv": [3, 5],
		"day": [["slime_purple", 5], ["bat", 2]], "night": [["slime_purple", 3], ["zombie", 3], ["bat", 3]],
		"animals": [["pig", 2], ["chicken", 1]],
		"boss": {"base": "slime_purple", "name": "The Bog Mother", "lair": "Sunken Pool", "hp": 9.6, "dmg": 1.15, "scale": 3.4, "tint": Color(0.8, 0.7, 1.0), "xp": 260,
			"drops": [["weapon_gem", 2, 2, 1.0], ["gel", 12, 20, 1.0], ["mana_potion", 3, 4, 1.0]]}},
	{"name": "Sunscar Dunes", "veil": "sand", "lv": [3, 4],
		"day": [["slime_sand", 5], ["skeleton", 1]], "night": [["skeleton", 4], ["slime_sand", 3]],
		"animals": [["horse", 1]],
		"boss": {"base": "skeleton", "name": "The Sun-Scorched King", "lair": "Sunken Tomb", "hp": 8.4, "dmg": 1.15, "scale": 2.4, "tint": Color(1.0, 0.85, 0.45), "xp": 240,
			"drops": [["weapon_gem", 2, 2, 1.0], ["gold_ore", 6, 10, 1.0], ["ember_staff", 1, 1, 0.5]]}},
	{"name": "Frostpeak", "veil": "snow", "lv": [5, 6],
		"day": [["slime_ice", 5], ["wolf", 2]], "night": [["skeleton", 3], ["slime_ice", 3], ["wolf", 2]],
		"animals": [["sheep", 1]],
		"boss": {"base": "skeleton", "name": "Rimebone Warden", "lair": "Frost Keep", "hp": 9.6, "dmg": 1.15, "scale": 2.5, "tint": Color(0.65, 0.85, 1.0), "xp": 360,
			"drops": [["weapon_gem", 2, 3, 1.0], ["iron_bar", 4, 6, 1.0], ["frost_staff", 1, 1, 0.6]]}},
	{"name": "Ashen Caldera", "veil": "ash", "lv": [6, 7],
		"day": [["slime_lava", 5], ["skeleton", 2]], "night": [["slime_lava", 4], ["skeleton", 2], ["bat", 2]],
		"animals": [],
		"boss": {"base": "slime_lava", "name": "Cinder Maw", "lair": "Caldera Rim", "hp": 10.8, "dmg": 1.15, "scale": 3.6, "tint": Color(1.0, 0.7, 0.5), "xp": 480,
			"drops": [["weapon_gem", 3, 3, 1.0], ["gold_bar", 4, 6, 1.0], ["vigor_band", 1, 1, 0.6]]}},
	{"name": "Coral Isles", "veil": "mist", "lv": [4, 5],
		"day": [["slime_blue", 5], ["skeleton", 1]], "night": [["skeleton", 3], ["slime_blue", 3], ["bat", 1]],
		"animals": [["chicken", 2], ["pig", 1]],
		"boss": {"base": "slime_blue", "name": "Tidecaller", "lair": "Wreck Shoal", "hp": 9.0, "dmg": 1.15, "scale": 3.2, "tint": Color(0.6, 1.0, 0.95), "xp": 300,
			"drops": [["weapon_gem", 2, 2, 1.0], ["gold_yoyo", 1, 1, 0.5], ["health_potion", 3, 4, 1.0]]}},
]
# Fog colour and particle look of each veil.
const VEIL_COL := {"mist": Color(0.8, 0.82, 0.86), "forest": Color(0.36, 0.46, 0.38), "sand": Color(0.86, 0.72, 0.5), "snow": Color(0.88, 0.93, 1.0), "ash": Color(0.46, 0.41, 0.4)}


## Weighted pick from [[value, weight], ...]; "" when empty.
func pick_weighted(list: Array) -> String:
	var tot := 0.0
	for e in list:
		tot += e[1]
	var r := randf() * tot
	for e in list:
		r -= e[1]
		if r <= 0.0:
			return e[0]
	return list[-1][0] if not list.is_empty() else ""


# ---------------------------------------------------------------- structures
# size in tiles; station names unlock recipes nearby
var STRUCTS := {
	"workbench": {"name": "Workbench", "size": Vector2i(1, 1), "station": "workbench", "item": "workbench"},
	"furnace": {"name": "Furnace", "size": Vector2i(1, 1), "station": "furnace", "item": "furnace"},
	"anvil": {"name": "Anvil", "size": Vector2i(1, 1), "station": "anvil", "item": "anvil"},
	"campfire": {"name": "Campfire", "size": Vector2i(1, 1), "station": "campfire", "item": "campfire"},
	"chest": {"name": "Chest", "size": Vector2i(1, 1), "item": "chest"},
	"torch": {"name": "Torch", "size": Vector2i(1, 1), "item": "torch"},
	"wood_wall": {"name": "Log Wall", "size": Vector2i(1, 1), "item": "wood_wall"},
	"fence": {"name": "Fence", "size": Vector2i(1, 1), "item": "fence"},
	"hut": {"name": "Hut", "size": Vector2i(3, 3), "item": "hut_kit", "rest": true},
	"cottage": {"name": "Cottage", "size": Vector2i(4, 3), "item": "cottage_kit", "rest": true},
	"tower": {"name": "Watchtower", "size": Vector2i(2, 2), "item": "tower_kit"},
	"waystone": {"name": "Waystone", "size": Vector2i(1, 1), "item": "waystone_kit"},
	# town-only buildings (breaking them returns materials)
	"stonehouse": {"name": "Stone House", "size": Vector2i(4, 3), "item": "cottage_kit", "rest": true},
	"manor": {"name": "Manor", "size": Vector2i(6, 4), "item": "cottage_kit", "rest": true},
	"well": {"name": "Well", "size": Vector2i(2, 2), "item": "stone"},
	"stall": {"name": "Market Stall", "size": Vector2i(3, 2), "item": "wood"},
}

# ---------------------------------------------------------------- atlases and materials
var atlases := {}      # name -> {tex, size, rects}
var card_quad: QuadMesh
var card_quad_center: QuadMesh
var _card_mats := {}
var _icons := {}
var _build_mats := {}
var window_mat: ShaderMaterial


func _ready() -> void:
	for a in ["objects", "chars", "items", "fx", "boss"]:
		var f := FileAccess.open("res://assets/%s.json" % a, FileAccess.READ)
		var j = JSON.parse_string(f.get_as_text())
		var rects := {}
		for k in j["rects"]:
			var r = j["rects"][k]
			rects[k] = Rect2(r[0], r[1], r[2], r[3])
		atlases[a] = {"tex": load("res://assets/%s.png" % a), "size": Vector2(j["size"][0], j["size"][1]), "rects": rects}
	atlases["tiles"] = {"tex": load("res://assets/tiles.png"), "size": Vector2(512, 256), "rects": {}}
	card_quad = QuadMesh.new()
	card_quad.size = Vector2(1, 1)
	card_quad.center_offset = Vector3(0, 0.5, 0)
	card_quad_center = QuadMesh.new()
	card_quad_center.size = Vector2(1, 1)
	for id in ITEMS:
		var it: Dictionary = ITEMS[id]
		if not it.has("stack"):
			it["stack"] = 1 if it["style"] in ["swing", "thrust", "yoyo", "bow", "staff", "boomerang", "tool", "armor", "accessory"] else 99
		if not it.has("rarity"):
			it["rarity"] = 0
	window_mat = quad_mat("window").duplicate()
	window_mat.set_shader_parameter("emission_color", Color(1.0, 0.7, 0.35))
	_setup_input()


func rect(atlas: String, key: String) -> Rect2:
	var r = atlases[atlas]["rects"].get(key)
	if r == null:
		push_warning("missing sprite %s/%s" % [atlas, key])
		return Rect2(0, 0, 8, 8)
	return r


func has_sprite(atlas: String, key: String) -> bool:
	return atlases[atlas]["rects"].has(key)


func atlas_size(atlas: String) -> Vector2:
	return atlases[atlas]["size"]


func card_mat(atlas: String) -> ShaderMaterial:
	if not _card_mats.has(atlas):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/card.gdshader")
		m.set_shader_parameter("atlas", atlases[atlas]["tex"])
		_card_mats[atlas] = m
	return _card_mats[atlas]


func icon(id: String) -> AtlasTexture:
	if not _icons.has(id):
		var t := AtlasTexture.new()
		t.atlas = atlases["items"]["tex"]
		t.region = rect("items", id)
		_icons[id] = t
	return _icons[id]


func build_mat(name: String) -> ShaderMaterial:
	if not _build_mats.has(name):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/build.gdshader")
		m.set_shader_parameter("tex", load("res://assets/build/%s.png" % name))
		_build_mats[name] = m
	return _build_mats[name]


## Flat-UV structure surface (doors, windows) with the see-through behaviour.
func quad_mat(name: String) -> ShaderMaterial:
	var key := "quad:" + name
	if not _build_mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/build.gdshader")
		m.set_shader_parameter("tex", load("res://assets/build/%s.png" % name))
		m.set_shader_parameter("triplanar", false)
		_build_mats[key] = m
	return _build_mats[key]


func item_name(id: String) -> String:
	return ITEMS[id]["name"] if ITEMS.has(id) else id


func item_desc(id: String) -> String:
	var it: Dictionary = ITEMS[id]
	var lines: Array[String] = []
	match it["style"]:
		"swing", "thrust", "yoyo", "bow", "staff", "boomerang":
			lines.append("%d damage" % it["dmg"])
			lines.append(_speed_word(it["use"]) + " speed")
			if it.has("mana"):
				lines.append("Uses %d mana" % it["mana"])
		"tool":
			lines.append("%d damage" % it["dmg"])
			lines.append(("Chops trees" if it["tool"] == "axe" else "Mines rock, power %d" % it["power"]))
		"consume":
			if it.has("heal"):
				lines.append("Restores %d life" % it["heal"])
			if it.has("mana"):
				lines.append("Restores %d mana" % it["mana"])
		"armor":
			lines.append("%d defense" % it["def"])
			lines.append(["Head", "Body", "Legs"][it["slot"]] + " armour")
		"accessory":
			lines.append("Accessory")
		"place":
			lines.append("Can be placed")
		"material", "ammo":
			lines.append("Material" if it["style"] == "material" else "Ammunition")
	if it.has("desc"):
		lines.append(it["desc"])
	return "\n".join(lines)


func _speed_word(t: float) -> String:
	if t <= 0.3:
		return "Very fast"
	if t <= 0.4:
		return "Fast"
	if t <= 0.5:
		return "Average"
	return "Slow"


func _setup_input() -> void:
	var keys := {
		"up": [KEY_W, KEY_UP], "down": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"interact": [KEY_F, KEY_E], "dodge": [KEY_SPACE], "inventory": [KEY_I, KEY_TAB], "map": [KEY_M],
		"skills": [KEY_K], "pause": [KEY_ESCAPE], "debug_kit": [KEY_F1], "heal": [KEY_H], "rotate": [KEY_R],
	}
	for a in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for k in keys[a]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(a, ev)
	for a in ["use", "aim"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT if a == "use" else MOUSE_BUTTON_RIGHT
		InputMap.action_add_event(a, mb)
	for i in 10:
		var a := "slot%d" % i
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_1 + i if i < 9 else KEY_0
		InputMap.action_add_event(a, ev)
