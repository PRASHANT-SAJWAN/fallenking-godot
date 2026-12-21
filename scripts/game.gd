extends Node
## Player-side state: inventory (Terraria-style), equipment, crafting, levels, saving.
## Autoloaded as `Game`.

signal inv_changed
signal stats_changed
signal toast(text: String, color: Color)

const INV_SIZE := 50          # slots 0-9 are the hotbar
const CHEST_SIZE := 30
const SAVE_PATH := "user://world2.save"     # v2: wide blueprint continent

var inv: Array = []
var equip: Array = [null, null, null, null, null]   # head, body, legs, accessory, accessory
var trash: Variant = null
var cursor: Variant = null              # item held by the mouse in the inventory
var chests := {}               # "x,z" -> Array of CHEST_SIZE
var open_chest := ""
var sel := 0                   # selected hotbar slot

var level := 1
var xp := 0
var skill_points := 0
var kills := 0
var bosses := {}            # region id (string) -> true once its boss is slain
var spawn_point := Vector2(512, 512)
var day := 1
var time := 0.3                # 0..1 through the day

var main = null                # set by Main


func reset() -> void:
	inv.clear()
	inv.resize(INV_SIZE)
	equip = [null, null, null, null, null]
	trash = null
	cursor = null
	chests.clear()
	open_chest = ""
	sel = 0
	level = 1
	xp = 0
	skill_points = 0
	kills = 0
	bosses = {}
	day = 1
	time = 0.3
	for s in [["copper_sword", 1], ["copper_pick", 1], ["copper_axe", 1], ["wood_bow", 1], ["arrow", 40], ["apple", 3], ["torch", 5], ["workbench", 1]]:
		add_item(s[0], s[1])
	inv_changed.emit()
	stats_changed.emit()


# ---------------------------------------------------------------- inventory
func selected_id() -> String:
	var s = inv[sel]
	return s["id"] if s else ""


func stack_max(id: String) -> int:
	return Data.ITEMS[id]["stack"] if Data.ITEMS.has(id) else 99


## Returns how many could NOT be added.
func add_item(id: String, n: int, quiet := false) -> int:
	var left := n
	var mx := stack_max(id)
	for i in INV_SIZE:
		var s = inv[i]
		if s and s["id"] == id and s["n"] < mx:
			var take := mini(mx - s["n"], left)
			s["n"] += take
			left -= take
			if left == 0:
				break
	if left > 0:
		for i in INV_SIZE:
			if inv[i] == null:
				var take := mini(mx, left)
				inv[i] = {"id": id, "n": take}
				left -= take
				if left == 0:
					break
	if left != n:
		inv_changed.emit()
		if not quiet and main:
			main.popup_text("+%d %s" % [n - left, Data.item_name(id)], Data.RARITY_COL[Data.ITEMS[id]["rarity"]])
	return left


func can_fit(id: String) -> bool:
	for s in inv:
		if s == null or (s["id"] == id and s["n"] < stack_max(id)):
			return true
	return false


func count(id: String) -> int:
	var c := 0
	for s in inv:
		if s and s["id"] == id:
			c += s["n"]
	return c


func remove_item(id: String, n: int) -> bool:
	if count(id) < n:
		return false
	var left := n
	for i in range(INV_SIZE - 1, -1, -1):
		var s = inv[i]
		if s and s["id"] == id:
			var take := mini(s["n"], left)
			s["n"] -= take
			left -= take
			if s["n"] <= 0:
				inv[i] = null
			if left == 0:
				break
	inv_changed.emit()
	return true


func consume_selected() -> void:
	var s = inv[sel]
	if s:
		s["n"] -= 1
		if s["n"] <= 0:
			inv[sel] = null
		inv_changed.emit()


## Container access for the UI. kind: "inv" | "equip" | "trash" | "chest"
func get_slot(kind: String, i: int) -> Variant:
	match kind:
		"inv": return inv[i]
		"equip": return equip[i]
		"trash": return trash
		"chest": return chests[open_chest][i] if chests.has(open_chest) else null
	return null


func set_slot(kind: String, i: int, v) -> void:
	match kind:
		"inv": inv[i] = v
		"equip": equip[i] = v
		"trash": trash = v
		"chest":
			if chests.has(open_chest):
				chests[open_chest][i] = v


func slot_accepts(kind: String, i: int, it) -> bool:
	if it == null or kind == "inv" or kind == "chest" or kind == "trash":
		return true
	var d: Dictionary = Data.ITEMS[it["id"]]
	if i < 3:
		return d["style"] == "armor" and d["slot"] == i
	if d["style"] != "accessory":
		return false
	for k in [3, 4]:   # no duplicate accessories
		if k != i and equip[k] and equip[k]["id"] == it["id"]:
			return false
	return true


## Terraria-style click: left picks up / places / swaps / merges, right takes one.
func click_slot(kind: String, i: int, right: bool, shift: bool) -> void:
	var s = get_slot(kind, i)
	if shift and s and cursor == null:
		_quick_move(kind, i)
		return
	if right:
		if s == null:
			return
		if cursor == null:
			cursor = {"id": s["id"], "n": 1}
		elif cursor["id"] == s["id"] and cursor["n"] < stack_max(s["id"]):
			cursor["n"] += 1
		else:
			return
		s["n"] -= 1
		if s["n"] <= 0:
			set_slot(kind, i, null)
	else:
		if cursor == null and s == null:
			return
		if cursor and not slot_accepts(kind, i, cursor):
			return
		if kind == "trash" and cursor:
			trash = cursor
			cursor = null
		elif cursor and s and cursor["id"] == s["id"]:
			var mx := stack_max(s["id"])
			var take := mini(mx - s["n"], cursor["n"])
			s["n"] += take
			cursor["n"] -= take
			if cursor["n"] <= 0:
				cursor = null
		else:
			set_slot(kind, i, cursor)
			cursor = s
	inv_changed.emit()
	stats_changed.emit()


func _quick_move(kind: String, i: int) -> void:
	var s = get_slot(kind, i)
	if kind == "chest":
		var left := add_item(s["id"], s["n"], true)
		set_slot(kind, i, null if left == 0 else {"id": s["id"], "n": left})
	elif kind == "inv" and open_chest != "":
		var box: Array = chests[open_chest]
		for k in CHEST_SIZE:
			if box[k] == null:
				box[k] = s
				inv[i] = null
				break
	elif kind == "inv":
		var d: Dictionary = Data.ITEMS[s["id"]]
		if d["style"] == "armor":
			var old = equip[d["slot"]]
			equip[d["slot"]] = s
			inv[i] = old
		elif d["style"] == "accessory":
			for k in [3, 4]:
				if equip[k] == null and slot_accepts("equip", k, s):
					equip[k] = s
					inv[i] = null
					break
		else:  # hotbar <-> backpack
			var rng := range(10, INV_SIZE) if i < 10 else range(0, 10)
			for k in rng:
				if inv[k] == null:
					inv[k] = s
					inv[i] = null
					break
	elif kind == "equip":
		for k in range(10, INV_SIZE):
			if inv[k] == null:
				inv[k] = s
				equip[i] = null
				break
	inv_changed.emit()
	stats_changed.emit()


func return_cursor() -> void:
	if cursor:
		var left := add_item(cursor["id"], cursor["n"], true)
		if left > 0 and main:
			main.drop_item(cursor["id"], left, main.player.global_position)
		cursor = null
		inv_changed.emit()


# ---------------------------------------------------------------- crafting
func stations_near(pos: Vector3) -> Dictionary:
	var out := {"": true}
	if main and main.world:
		for rec in main.world.structs_near(Vector2(pos.x, pos.z), 6.0):
			var st = Data.STRUCTS[rec["k"]].get("station")
			if st:
				out[st] = true
	return out


func can_craft(r: Dictionary) -> bool:
	for id in r["need"]:
		if count(id) < r["need"][id]:
			return false
	return true


func craft(r: Dictionary) -> bool:
	if not can_craft(r):
		return false
	if cursor and (cursor["id"] != r["out"] or cursor["n"] + r["n"] > stack_max(r["out"])):
		return false
	for id in r["need"]:
		remove_item(id, r["need"][id])
	if cursor:
		cursor["n"] += r["n"]
	else:
		cursor = {"id": r["out"], "n": r["n"]}
	inv_changed.emit()
	return true


# ---------------------------------------------------------------- stats
func defense() -> int:
	var d := 0
	for k in 3:
		if equip[k]:
			d += Data.ITEMS[equip[k]["id"]]["def"]
	return d


func acc_bonus(key: String) -> float:
	var v := 0.0
	for k in [3, 4]:
		if equip[k]:
			v += Data.ITEMS[equip[k]["id"]].get(key, 0.0)
	return v


func max_hp() -> float:
	return 100.0 + (level - 1) * 10.0


func max_mana() -> float:
	return 40.0 + (level - 1) * 5.0


func dmg_mult() -> float:
	return 1.0 + (level - 1) * 0.04


func xp_needed() -> int:
	return int(25.0 * pow(level, 1.5))


func add_xp(n: int) -> void:
	xp += n
	while xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		skill_points += 1
		toast.emit("Level up! You are now level %d. +1 skill point" % level, Color(1, 0.85, 0.3))
		if main and main.player:
			main.player.on_level_up()
	stats_changed.emit()


# ---------------------------------------------------------------- saving
func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game() -> void:
	if main == null or main.world == null or main.arena:
		return
	var w = main.world
	var p = main.player
	var horses := []
	for a in main.animals:
		if a.type == "horse" and a.tamed:
			horses.append([a.position.x, a.position.z])
	var d := {
		"v": 2, "seed": w.gen.seed_v, "towns": w.gen.towns, "structs": w.gen.structs, "lairs": w.gen.lairs, "bosses": bosses,
		"bio": Marshalls.raw_to_base64(w.gen.bio.compress(FileAccess.COMPRESSION_ZSTD)),
		"spawn": [w.gen.spawn.x, w.gen.spawn.y],
		"ter": Marshalls.raw_to_base64(w.gen.ter.compress(FileAccess.COMPRESSION_ZSTD)),
		"obj": Marshalls.raw_to_base64(w.gen.obj.compress(FileAccess.COMPRESSION_ZSTD)),
		"lvl": Marshalls.raw_to_base64(w.gen.lvl.compress(FileAccess.COMPRESSION_ZSTD)),
		"inv": inv, "equip": equip, "chests": chests, "level": level, "xp": xp, "sp": skill_points,
		"kills": kills, "spawn_point": [spawn_point.x, spawn_point.y], "day": day, "time": time,
		"player": [p.position.x, p.position.z, p.hp, p.mana], "horses": horses, "sel": sel,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	toast.emit("Game saved", Color(0.7, 0.9, 1))


func load_save() -> Dictionary:
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return {}
	return d


func apply_save(d: Dictionary) -> void:
	inv = _fix_items(d["inv"])
	inv.resize(INV_SIZE)
	equip = _fix_items(d["equip"])
	chests = {}
	for k in d["chests"]:
		chests[k] = _fix_items(d["chests"][k])
	level = int(d["level"])
	xp = int(d["xp"])
	skill_points = int(d["sp"])
	kills = int(d.get("kills", 0))
	bosses = d.get("bosses", {})
	spawn_point = Vector2(d["spawn_point"][0], d["spawn_point"][1])
	day = int(d["day"])
	time = float(d["time"])
	sel = int(d.get("sel", 0))
	cursor = null
	trash = null
	inv_changed.emit()
	stats_changed.emit()


func _fix_items(a: Array) -> Array:
	var out := []
	for s in a:
		out.append({"id": s["id"], "n": int(s["n"])} if s else null)
	return out
