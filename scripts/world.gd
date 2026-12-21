class_name World
extends Node3D
## Streams 32x32-tile chunks around the player: a pixel-textured voxel-ish ground mesh,
## animated water and lava, one MultiMesh of sprite objects, and 3D structures.

const C := 32
const W := Data.W
const H := Data.H
const RADIUS := 3

var gen: WorldGen
var main: Variant = null
var chunks := {}          # Vector2i -> {root, objs}
var obj_hp := {}          # tile index -> remaining hp
var regrow: Array = []    # [time_left, index, object id]
var by_chunk := {}        # Vector2i -> Array of struct records
var map_tex: ImageTexture
var map_dirty := false
var ground_mat: StandardMaterial3D
var water_mat: ShaderMaterial
var lava_mat: ShaderMaterial
var obj_mat: ShaderMaterial
var vnoise := FastNoiseLite.new()
var _queue: Array[Vector2i] = []


func setup(g: WorldGen, m) -> void:
	gen = g
	main = m
	vnoise.seed = g.seed_v
	vnoise.frequency = 0.08
	ground_mat = StandardMaterial3D.new()
	ground_mat.albedo_texture = Data.atlases["tiles"]["tex"]
	ground_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	ground_mat.vertex_color_use_as_albedo = true
	ground_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ground_mat.roughness = 1.0
	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://shaders/water.gdshader")
	lava_mat = ShaderMaterial.new()
	lava_mat.shader = water_mat.shader
	lava_mat.set_shader_parameter("lava", true)
	obj_mat = ShaderMaterial.new()
	obj_mat.shader = load("res://shaders/objects.gdshader")
	obj_mat.set_shader_parameter("atlas", Data.atlases["objects"]["tex"])
	map_tex = ImageTexture.create_from_image(gen.map_img)
	for r in gen.structs:
		_index_struct(r)


func _index_struct(r: Dictionary) -> void:
	var k := Vector2i(r["x"] / C, r["z"] / C)
	if not by_chunk.has(k):
		by_chunk[k] = []
	by_chunk[k].append(r)


# ---------------------------------------------------------------- queries
func idx(x: int, z: int) -> int:
	return z * W + x


func inb(x: int, z: int) -> bool:
	return x >= 0 and z >= 0 and x < W and z < H


func ter_at(x: int, z: int) -> int:
	return gen.ter[z * W + x] if inb(x, z) else Data.T_DEEP


func obj_at(x: int, z: int) -> int:
	return gen.obj[z * W + x] if inb(x, z) else 0


func height_of(t: int, i: int) -> float:
	match t:
		Data.T_DEEP: return -0.9
		Data.T_SHALLOW, Data.T_LAVA: return -0.45
		Data.T_ROCK: return 0.5 * gen.lvl[i]
	return 0.0


func surface_y(px: float, pz: float) -> float:
	var x := floori(px)
	var z := floori(pz)
	if not inb(x, z):
		return 0.0
	var t := gen.ter[z * W + x]
	if t == Data.T_SHALLOW:
		return -0.32
	return 0.0


func ter_solid(t: int) -> bool:
	return t == Data.T_DEEP or t == Data.T_ROCK or t == Data.T_LAVA


## Circle (radius r) against solid terrain tiles and solid objects.
func blocked(px: float, pz: float, r: float) -> bool:
	var x0 := floori(px - r - 0.5)
	var x1 := floori(px + r + 0.5)
	var z0 := floori(pz - r - 0.5)
	var z1 := floori(pz + r + 0.5)
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			if not inb(x, z):
				if absf(px - (x + 0.5)) < 0.5 + r and absf(pz - (z + 0.5)) < 0.5 + r:
					return true
				continue
			var i := z * W + x
			var t := gen.ter[i]
			var o := gen.obj[i]
			if ter_solid(t) or o == Data.O_STRUCT:
				var cx := clampf(px, x, x + 1)
				var cz := clampf(pz, z, z + 1)
				if (px - cx) * (px - cx) + (pz - cz) * (pz - cz) < r * r:
					return true
			elif o != 0 and Data.OBJ[o][2]:
				var dx := px - (x + 0.5)
				var dz := pz - (z + 0.5)
				var rr := r + 0.3
				if dx * dx + dz * dz < rr * rr:
					return true
	return false


func speed_at(px: float, pz: float) -> float:
	var t := ter_at(floori(px), floori(pz))
	if t == Data.T_SHALLOW or t == Data.T_SWAMP:
		return 0.62 if t == Data.T_SHALLOW else 0.85
	if t == Data.T_PATH or t == Data.T_COBBLE or t == Data.T_BRIDGE:
		return 1.12
	return 1.0


func walkable_tile(x: int, z: int) -> bool:
	if not inb(x, z):
		return false
	var i := z * W + x
	var o := gen.obj[i]
	return not ter_solid(gen.ter[i]) and (o == 0 or not (o == Data.O_STRUCT or Data.OBJ[o][2]))


func biome_at(px: float, pz: float) -> int:
	return gen.biome_at(floori(px), floori(pz))


func veil_at(px: float, pz: float) -> float:
	return gen.veil_at(px, pz)


# ---------------------------------------------------------------- streaming
func update_stream(p: Vector3, budget_ms := 6.0) -> void:
	var pc := Vector2i(floori(p.x / C), floori(p.z / C))
	_queue.clear()
	for dz in range(-RADIUS, RADIUS + 1):
		for dx in range(-RADIUS, RADIUS + 1):
			var k := pc + Vector2i(dx, dz)
			if k.x < 0 or k.y < 0 or k.x >= W / C or k.y >= H / C:
				continue
			if not chunks.has(k):
				_queue.append(k)
	_queue.sort_custom(func(a, b): return (a - pc).length_squared() < (b - pc).length_squared())
	var t0 := Time.get_ticks_msec()
	for k in _queue:
		build_chunk(k)
		if Time.get_ticks_msec() - t0 > budget_ms:
			break
	for k in chunks.keys():
		if absi(k.x - pc.x) > RADIUS + 1 or absi(k.y - pc.y) > RADIUS + 1:
			chunks[k]["root"].queue_free()
			chunks.erase(k)


func build_chunk(k: Vector2i) -> void:
	if chunks.has(k):
		chunks[k]["root"].queue_free()
	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [k.x, k.y]
	add_child(root)
	var g := MeshInstance3D.new()
	g.mesh = _ground_mesh(k)
	g.material_override = ground_mat
	root.add_child(g)
	for liquid in [false, true]:
		var lm := _liquid_mesh(k, liquid)
		if lm:
			var mi := MeshInstance3D.new()
			mi.mesh = lm
			mi.material_override = lava_mat if liquid else water_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
			if liquid:
				var l := OmniLight3D.new()
				l.light_color = Color(1, 0.45, 0.15)
				l.omni_range = 14
				l.light_energy = 1.4
				l.position = Vector3(k.x * C + C / 2.0, 2.0, k.y * C + C / 2.0)
				root.add_child(l)
	var objs := _objects(k)
	root.add_child(objs)
	if by_chunk.has(k):
		for r in by_chunk[k]:
			var s := Structures.build(r)
			root.add_child(s)
			r["node"] = s
	chunks[k] = {"root": root, "objs": objs}


func rebuild_objects(x: int, z: int) -> void:
	var k := Vector2i(x / C, z / C)
	if chunks.has(k):
		chunks[k]["objs"].queue_free()
		var objs := _objects(k)
		chunks[k]["root"].add_child(objs)
		chunks[k]["objs"] = objs


func _tile_uv(tex: int, x: int, z: int) -> Vector2:
	return Vector2(((tex % 8) * 64 + (x & 3) * 16) / 512.0, ((tex / 8) * 64 + (z & 3) * 16) / 256.0)


func _ground_mesh(k: Vector2i) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var nm := PackedVector3Array()
	var col := PackedColorArray()
	var ind := PackedInt32Array()
	var x0 := k.x * C
	var z0 := k.y * C
	var du := 16.0 / 512.0
	var dv := 16.0 / 256.0
	var bright := PackedFloat32Array()
	bright.resize((C + 1) * (C + 1))
	for z in C + 1:
		for x in C + 1:
			bright[z * (C + 1) + x] = 0.94 + vnoise.get_noise_2d(x0 + x, z0 + z) * 0.08
	for z in range(z0, z0 + C):
		for x in range(x0, x0 + C):
			var i := z * W + x
			var t := gen.ter[i]
			var y := height_of(t, i)
			var tex := t
			if t == Data.T_SAND or t == Data.T_DESERT:
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nt := ter_at(x + d.x, z + d.y)
					if nt == Data.T_SHALLOW or nt == Data.T_DEEP:
						tex = Data.TEX_WETSAND
						break
			var shade := 1.0
			if t != Data.T_ROCK and inb(x, z - 1) and gen.ter[i - W] == Data.T_ROCK:
				shade = 0.72     # contact shadow under cliffs
			var base := v.size()
			var u0 := _tile_uv(tex, x, z)
			var lx := x - x0
			var lz := z - z0
			v.append_array([Vector3(x, y, z), Vector3(x + 1, y, z), Vector3(x + 1, y, z + 1), Vector3(x, y, z + 1)])
			uv.append_array([u0, u0 + Vector2(du, 0), u0 + Vector2(du, dv), u0 + Vector2(0, dv)])
			for q in 4:
				nm.append(Vector3.UP)
			var bs := [bright[lz * (C + 1) + lx], bright[lz * (C + 1) + lx + 1], bright[(lz + 1) * (C + 1) + lx + 1], bright[(lz + 1) * (C + 1) + lx]]
			for q in 4:
				var b: float = bs[q] * shade * (1.0 + 0.04 * gen.lvl[i])
				col.append(Color(b, b, b))
			ind.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
			# cliff / bank faces towards lower neighbours
			for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var nz: int = z + d.y
				var ny := -0.9
				if inb(nx, nz):
					ny = height_of(gen.ter[nz * W + nx], nz * W + nx)
				if ny >= y - 0.01:
					continue
				var side := Data.TEX_DIRTSIDE
				if t == Data.T_ROCK:
					side = Data.TEX_CLIFF
				elif t == Data.T_SNOW or t == Data.T_ICE:
					side = Data.TEX_SNOWSIDE
				elif t == Data.T_SAND or t == Data.T_DESERT:
					side = Data.TEX_SANDSIDE
				var a: Vector3
				var b: Vector3
				var along := x
				if d == Vector2i(0, 1):
					a = Vector3(x, 0, z + 1); b = Vector3(x + 1, 0, z + 1)
				elif d == Vector2i(0, -1):
					a = Vector3(x + 1, 0, z); b = Vector3(x, 0, z)
				elif d == Vector2i(1, 0):
					a = Vector3(x + 1, 0, z + 1); b = Vector3(x + 1, 0, z); along = z
				else:
					a = Vector3(x, 0, z); b = Vector3(x, 0, z + 1); along = z
				var sb := v.size()
				var cu := ((side % 8) * 64 + (along & 3) * 16) / 512.0
				var cv0 := ((side / 8) * 64) / 256.0
				var vt := cv0 + (2.6 - y) * 16.0 / 256.0
				var vb := cv0 + (2.6 - ny) * 16.0 / 256.0
				v.append_array([Vector3(a.x, y, a.z), Vector3(b.x, y, b.z), Vector3(b.x, ny, b.z), Vector3(a.x, ny, a.z)])
				uv.append_array([Vector2(cu, vt), Vector2(cu + du, vt), Vector2(cu + du, vb), Vector2(cu, vb)])
				var n3 := Vector3(d.x, 0, d.y)
				for q in 4:
					nm.append(n3)
				var sc := 0.82 if d.y == 1 else 0.68
				col.append_array([Color(sc, sc, sc), Color(sc, sc, sc), Color(sc * 0.7, sc * 0.7, sc * 0.7), Color(sc * 0.7, sc * 0.7, sc * 0.7)])
				ind.append_array([sb, sb + 1, sb + 2, sb, sb + 2, sb + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = ind
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _is_water(x: int, z: int) -> bool:
	var t := ter_at(x, z)
	return t == Data.T_DEEP or t == Data.T_SHALLOW


func _liquid_mesh(k: Vector2i, lava: bool) -> ArrayMesh:
	var v := PackedVector3Array()
	var col := PackedColorArray()
	var nm := PackedVector3Array()
	var ind := PackedInt32Array()
	var x0 := k.x * C
	var z0 := k.y * C
	var y := -0.1 if lava else -0.14
	for z in range(z0, z0 + C):
		for x in range(x0, x0 + C):
			var t := gen.ter[z * W + x]
			if lava != (t == Data.T_LAVA):
				continue
			if not lava and not (t == Data.T_DEEP or t == Data.T_SHALLOW):
				continue
			var base := v.size()
			var corners := [Vector2i(x, z), Vector2i(x + 1, z), Vector2i(x + 1, z + 1), Vector2i(x, z + 1)]
			for c in corners:
				v.append(Vector3(c.x, y, c.y))
				nm.append(Vector3.UP)
				var deep := 0.0
				var shore := 0.0
				for o in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
					var tt := ter_at(c.x + o.x, c.y + o.y)
					if tt == Data.T_DEEP:
						deep += 0.25
					elif tt != Data.T_SHALLOW and tt != Data.T_LAVA:
						shore = 1.0
				col.append(Color(deep, shore, 0))
			ind.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	if v.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = ind
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _objects(k: Vector2i) -> MultiMeshInstance3D:
	var list: Array[int] = []
	var x0 := k.x * C
	var z0 := k.y * C
	for z in range(z0, z0 + C):
		for x in range(x0, x0 + C):
			var o := gen.obj[z * W + x]
			if o != 0 and o != Data.O_STRUCT:
				list.append(z * W + x)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = Data.card_quad
	mm.instance_count = list.size()
	var asz := Data.atlas_size("objects")
	for n in list.size():
		var i := list[n]
		var x := i % W
		var z := i / W
		var d: Array = Data.OBJ[gen.obj[i]]
		var key: String = d[0]
		if d[1] > 1:
			key = "%s_%d" % [d[0], int(WorldGen.h01(x, z, 3) * d[1])]
		var r := Data.rect("objects", key)
		var w := r.size.x / 16.0
		var h := r.size.y / 16.0
		var fl := 1.0 if WorldGen.h01(x, z, 4) > 0.5 else 0.0
		var jx := (WorldGen.h01(x, z, 5) - 0.5) * 0.3
		var jz := (WorldGen.h01(x, z, 6) - 0.5) * 0.3
		var y := height_of(gen.ter[i], i)
		mm.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(w, h, 1.0)), Vector3(x + 0.5 + jx, y, z + 0.5 + jz)))
		mm.set_instance_custom_data(n, Color(r.position.x / asz.x, r.position.y / asz.y, r.size.x / asz.x, r.size.y / asz.y))
		var tint := 0.92 + WorldGen.h01(x, z, 7) * 0.16
		mm.set_instance_color(n, Color(tint, fl, 0.0, d[7]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = obj_mat
	return mi


# ---------------------------------------------------------------- objects
## Hit the world object at a tile. Returns "" or a short reason it can't be hit.
func hit_object(x: int, z: int, dmg: float, tool: String, power: int) -> String:
	if not inb(x, z):
		return "none"
	var i := z * W + x
	var o := gen.obj[i]
	if o == 0 or o == Data.O_STRUCT:
		return "none"
	var d: Array = Data.OBJ[o]
	if d[4] == "":
		return "none"
	if d[4] != "any" and d[4] != tool:
		return "Needs an " + ("axe" if d[4] == "axe" else "pickaxe")
	if power < d[5]:
		return "Your pickaxe is too weak for this"
	var hp: float = obj_hp.get(i, float(d[3])) - dmg
	var pos := Vector3(x + 0.5, 0.6, z + 0.5)
	var colr := Color(0.45, 0.75, 0.3) if d[4] == "axe" or d[4] == "any" else Color(0.6, 0.6, 0.65)
	if d[4] == "axe":
		colr = Color(0.55, 0.38, 0.22)
	main.fx.burst(pos, colr, 6, 3.0)
	if hp > 0:
		obj_hp[i] = hp
		return ""
	obj_hp.erase(i)
	for dr in d[6]:
		if randf() <= dr[3]:
			var n := randi_range(dr[1], dr[2])
			if n > 0:
				main.drop_item(dr[0], n, pos)
	if o == 20:
		gen.obj[i] = 21
		regrow.append([240.0, i, 20])
	else:
		gen.obj[i] = 0
		if o in Data.TREE_IDS:
			main.fx.fell_tree(pos, d[0])
	main.fx.burst(pos + Vector3(0, 0.6, 0), colr, 16, 5.0)
	set_map_pixel(x, z)
	rebuild_objects(x, z)
	return ""


func set_map_pixel(x: int, z: int) -> void:
	gen.map_img.set_pixel(x, z, gen.map_color(z * W + x))
	map_dirty = true


func tick(dt: float) -> void:
	for k in range(regrow.size() - 1, -1, -1):
		regrow[k][0] -= dt
		if regrow[k][0] <= 0:
			var i: int = regrow[k][1]
			if gen.obj[i] == 21:
				gen.obj[i] = regrow[k][2]
				rebuild_objects(i % W, i / W)
			regrow.remove_at(k)
	if map_dirty:
		map_dirty = false
		map_tex.update(gen.map_img)


# ---------------------------------------------------------------- structures
func structs_near(p: Vector2, r: float) -> Array:
	var out := []
	var k0 := Vector2i(floori((p.x - r) / C), floori((p.y - r) / C))
	var k1 := Vector2i(floori((p.x + r) / C), floori((p.y + r) / C))
	for kz in range(k0.y, k1.y + 1):
		for kx in range(k0.x, k1.x + 1):
			for rec in by_chunk.get(Vector2i(kx, kz), []):
				var sz: Vector2i = Data.STRUCTS[rec["k"]]["size"]
				var c := Vector2(rec["x"] + sz.x / 2.0, rec["z"] + sz.y / 2.0)
				if c.distance_to(p) <= r + max(sz.x, sz.y) * 0.5:
					out.append(rec)
	return out


func struct_at(x: int, z: int) -> Variant:
	for rec in by_chunk.get(Vector2i(x / C, z / C), []):
		var sz: Vector2i = Data.STRUCTS[rec["k"]]["size"]
		if x >= rec["x"] and z >= rec["z"] and x < rec["x"] + sz.x and z < rec["z"] + sz.y:
			return rec
	return null


func can_place(k: String, x: int, z: int) -> bool:
	var sz: Vector2i = Data.STRUCTS[k]["size"]
	for zz in range(z, z + sz.y):
		for xx in range(x, x + sz.x):
			if not inb(xx, zz):
				return false
			var i := zz * W + xx
			var t := gen.ter[i]
			if ter_solid(t) or t == Data.T_SHALLOW or t == Data.T_BRIDGE:
				return false
			var o := gen.obj[i]
			if o == Data.O_STRUCT or (o != 0 and (Data.OBJ[o][2] or Data.OBJ[o][4] != "")):
				return false
	return true


func place_struct(k: String, x: int, z: int) -> Dictionary:
	var sz: Vector2i = Data.STRUCTS[k]["size"]
	for zz in range(z, z + sz.y):
		for xx in range(x, x + sz.x):
			gen.obj[zz * W + xx] = Data.O_STRUCT
			set_map_pixel(xx, zz)
	var rec := {"k": k, "x": x, "z": z}
	gen.structs.append(rec)
	_index_struct(rec)
	var ck := Vector2i(x / C, z / C)
	if chunks.has(ck):
		var s := Structures.build(rec)
		chunks[ck]["root"].add_child(s)
		rec["node"] = s
		s.scale = Vector3(1, 0.05, 1)
		create_tween().tween_property(s, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	rebuild_objects(x, z)
	return rec


func remove_struct(rec: Dictionary) -> void:
	var sz: Vector2i = Data.STRUCTS[rec["k"]]["size"]
	for zz in range(rec["z"], rec["z"] + sz.y):
		for xx in range(rec["x"], rec["x"] + sz.x):
			gen.obj[zz * W + xx] = 0
			set_map_pixel(xx, zz)
	gen.structs.erase(rec)
	var ck := Vector2i(rec["x"] / C, rec["z"] / C)
	if by_chunk.has(ck):
		by_chunk[ck].erase(rec)
	if rec.has("node") and is_instance_valid(rec["node"]):
		rec["node"].queue_free()
