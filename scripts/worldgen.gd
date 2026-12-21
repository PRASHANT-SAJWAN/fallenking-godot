class_name WorldGen
extends RefCounted
## Seeded W x H continent laid out like the World Blueprint: snowy peaks in the north-west,
## the volcanic caldera in the north-east, forest and swamp across the middle, meadows in
## the heart and south, desert in the south-west and coral islands off the east coast.
## Every seed jitters the regions, coast, islands and lakes. Regions meet in veil bands
## (see veil_at). Each region has a capital, villages and a boss lair.

const W := Data.W
const H := Data.H

var seed_v := 0
var ter := PackedByteArray()
var obj := PackedByteArray()
var lvl := PackedByteArray()
var towns: Array = []       # {name, x, z}
var structs: Array = []     # {k, x, z}  (x, z = top-left tile)
var spawn := Vector2i(W / 2, H / 2)
var map_img: Image
var progress := 0.0
var status := ""


static func h01(x: int, z: int, s: int) -> float:
	var h := (x * 374761393 + z * 668265263 + s * 1442695041) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float((h ^ (h >> 16)) & 0xffff) / 65536.0


## Blueprint layout (fractions of the map; distances measured in the blueprint's own
## 512 x 720 frame so the shapes keep their proportions while the map is twice as wide).
const BPW := 512.0
const BPH := 720.0
const SEEDS := [[Data.B_SNOW, 0.30, 0.13, 1.0], [Data.B_VOLCANIC, 0.69, 0.12, 1.0], [Data.B_FOREST, 0.20, 0.38, 1.0],
	[Data.B_SWAMP, 0.64, 0.38, 0.95], [Data.B_GRASS, 0.47, 0.60, 1.15], [Data.B_GRASS, 0.60, 0.80, 1.0], [Data.B_DESERT, 0.20, 0.79, 1.12]]
const ISLANDS := [[0.88, 0.70, 24.0], [0.93, 0.80, 17.0], [0.86, 0.89, 30.0], [0.95, 0.94, 14.0]]
const CAPITALS := {Data.B_GRASS: "Fallen King's Keep", Data.B_FOREST: "Elderhaven", Data.B_SWAMP: "Stiltwater", Data.B_DESERT: "Sunreach",
	Data.B_SNOW: "Frostgard", Data.B_VOLCANIC: "Cinderhold", Data.B_TROPICAL: "Palmport"}
const VILLAGES := {Data.B_GRASS: ["Ashford", "Brightwater", "Thornvale", "Willowmere", "Redbarrow"], Data.B_FOREST: ["Mossgate", "Fernhollow", "Oakhearth"],
	Data.B_SWAMP: ["Reedholm", "Murkwater", "Saltmarsh"], Data.B_DESERT: ["Dunmere", "Sandmoor", "Duskwell"], Data.B_SNOW: ["Highcairn", "Rimeholt", "Frosthold"],
	Data.B_VOLCANIC: ["Emberfall", "Slagford"], Data.B_TROPICAL: ["Gullhaven", "Coralbay"]}
const EC := 4                       # coarse cell for the biome and border grids, in tiles
const EW := W / EC
const EH := H / EC
const BAND := 18.0                  # veil depth on each side of a biome border, in tiles

var bio := PackedByteArray()        # biome per tile (Data.B_*)
var edge := PackedByteArray()       # coarse grid: tiles to the nearest border with another biome (cap 255)
var cbio := PackedByteArray()       # coarse grid: biome
var vbio := PackedByteArray()       # coarse grid: region owning each cell, sea included (veil walls)
var lairs: Array = []               # {b, x, z, name, boss}
var seeds: Array = []               # this world's jittered biome seeds
var islands: Array = []
var volcano := Vector2.ZERO
var _n1: PackedByteArray
var _n2: PackedByteArray
var _n3: PackedByteArray
var _w1: PackedByteArray
var _w2: PackedByteArray


func _noise(s: int, freq: float, oct: int, w := W, h := H) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.seed = s
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = oct
	n.frequency = freq
	var img := n.get_image(w, h, false, false, true)
	img.convert(Image.FORMAT_L8)
	return img.get_data()


static func _ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Signed distance to the mainland coast in blueprint pixels (negative on land): a
## rounded box with noisy, bay-cut margins, the east coast pulling in towards the south.
func _coast_sd(x: int, z: int) -> float:
	var i := z * W + x
	var fx := (x + 0.5) / W
	var fy := (z + 0.5) / H
	var X := fx * BPW
	var Y := fy * BPH
	var a := (_n1[i] / 255.0 - 0.5) * 2.2
	var b := (_n2[i] / 255.0 - 0.5) * 2.2
	var c := (_n3[i] / 255.0 - 0.5) * 1.5
	var bay := c * 70.0
	var coast := BPW * (0.84 - 0.14 * _ss(0.5, 1.0, fy)) + c * 80.0
	var Lm := 34.0 + a * 120.0 * 0.5 + bay
	var Tm := 34.0 + b * 120.0 * 0.5 + bay
	var Bm := 36.0 - a * 120.0 * 0.5 + bay
	var R0 := 55.0
	var qx := maxf(maxf(Lm + R0 - X, X - (coast - R0)), 0.0)
	var qy := maxf(maxf(Tm + R0 - Y, Y - (BPH - Bm - R0)), 0.0)
	var sd: float
	if qx > 0.0 or qy > 0.0:
		sd = Vector2(qx, qy).length() - R0
	else:
		sd = -minf(minf(X - (Lm + R0), (coast - R0) - X), minf(Y - (Tm + R0), (BPH - Bm - R0) - Y)) - R0
	# key places always keep a disc of land
	for sp in seeds:
		var d := Vector2((fx - sp[1]) * BPW, (fy - sp[2]) * BPH).length() - 16.0
		sd = minf(sd, d)
	# always open sea along the map edges
	var margin := minf(minf(X / BPW * BPH, (BPW - X) / BPW * BPH), minf(Y, BPH - Y))
	return maxf(sd, 22.0 - margin)


func _island_sd(x: int, z: int) -> float:
	var fx := (x + 0.5) / W
	var fy := (z + 0.5) / H
	var c := (_n3[z * W + x] / 255.0 - 0.5) * 2.2
	var best := 999.0
	for il in islands:
		best = minf(best, Vector2((fx - il[0]) * BPW, (fy - il[1]) * BPH).length() + c * 14.0 - il[2])
	return best


## Land biome at a tile from the warped, weighted nearest seed.
func _seed_biome(x: int, z: int) -> int:
	var i := z * W + x
	var X := (x + 0.5) / W * BPW + (_w1[i] / 255.0 - 0.5) * 2.0 * 105.0
	var Y := (z + 0.5) / H * BPH + (_w2[i] / 255.0 - 0.5) * 2.0 * 105.0
	var best := 1e9
	var bb := Data.B_GRASS
	for sp in seeds:
		var d: float = Vector2(X - sp[1] * BPW, Y - sp[2] * BPH).length() / sp[3]
		if d < best:
			best = d
			bb = sp[0]
	return bb


func _variation(rng: RandomNumberGenerator) -> void:
	# same map every time for a seed, but every seed shifts and reshapes the regions
	seeds.clear()
	for sp in SEEDS:
		seeds.append([sp[0], sp[1] + rng.randf_range(-0.045, 0.045), sp[2] + rng.randf_range(-0.035, 0.035), sp[3] * rng.randf_range(0.88, 1.12)])
	# one extra pocket of meadow or forest somewhere in the middle band
	seeds.append([[Data.B_GRASS, Data.B_FOREST][rng.randi() % 2], rng.randf_range(0.3, 0.7), rng.randf_range(0.42, 0.7), rng.randf_range(0.55, 0.75)])
	islands.clear()
	for il in ISLANDS:
		if rng.randf() < 0.85 or islands.is_empty():
			islands.append([il[0] + rng.randf_range(-0.02, 0.02), il[1] + rng.randf_range(-0.02, 0.02), il[2] * rng.randf_range(0.8, 1.25)])
	if rng.randf() < 0.6:
		islands.append([rng.randf_range(0.86, 0.95), rng.randf_range(0.58, 0.68), rng.randf_range(10.0, 18.0)])
	var vs: Array = seeds[1]
	volcano = Vector2((vs[1] + 0.01) * W, (vs[2] - 0.015) * H)


func generate(s: int) -> void:
	seed_v = s
	var rng := RandomNumberGenerator.new()
	rng.seed = s * 7 + 3
	status = "Raising the continent"
	ter.resize(W * H)
	obj.resize(W * H)
	lvl.resize(W * H)
	bio.resize(W * H)
	ter.fill(Data.T_DEEP)
	obj.fill(0)
	lvl.fill(0)
	bio.fill(Data.B_OCEAN)
	_variation(rng)
	_n1 = _noise(s + 1, 0.0035, 4)
	_n2 = _noise(s + 2, 0.0035, 4)
	_n3 = _noise(s + 3, 0.007, 3)
	_w1 = _noise(s + 4, 0.0028, 2)
	_w2 = _noise(s + 5, 0.0028, 2)
	var E := _noise(s + 11, 0.012, 4)       # hills and mesas
	var R := _noise(s + 13, 0.009, 4)       # mountain ridges
	var P := _noise(s + 17, 0.03, 3)        # swamp pools
	var L := _noise(s + 19, 0.006, 3)       # lakes
	var V := _noise(s + 29, 0.012, 2)       # lava flows
	var F := _noise(s + 51, 0.02, 3)        # tree density
	var D := _noise(s + 67, 0.05, 2)        # detail
	progress = 0.08
	status = "Painting regions"
	_coarse_biomes()
	_compute_edges()
	progress = 0.18
	status = "Shaping the land"
	for z in H:
		for x in W:
			var i := z * W + x
			var sd := _coast_sd(x, z)
			var b := Data.B_OCEAN
			var shore := 99.0
			if sd < 0.0:
				var jx := clampi(x + int((h01(x, z, s + 91) - 0.5) * 7.0), 0, W - 1)
				var jz := clampi(z + int((h01(x, z, s + 92) - 0.5) * 7.0), 0, H - 1)
				b = cbio[(jz / EC) * EW + jx / EC]
				shore = -sd
			else:
				var isd := _island_sd(x, z)
				if isd < 0.0:
					b = Data.B_TROPICAL
					shore = -isd
				else:
					sd = minf(sd, isd)
			bio[i] = b
			var tt := Data.T_DEEP
			if b == Data.B_OCEAN:
				var near_snow: bool = cbio[(z / EC) * EW + x / EC] == Data.B_SNOW
				if sd < 3.0:
					tt = Data.T_ICE if near_snow and sd < 1.5 else Data.T_SHALLOW
				ter[i] = tt
				continue
			var e := E[i] / 255.0
			var lk := L[i] / 255.0
			var veil := veil_at(x + 0.5, z + 0.5)
			var beach := shore < 2.2
			match b:
				Data.B_GRASS:
					tt = Data.T_SAND if beach else Data.T_GRASS
					if not beach and lk > 0.77 and veil < 0.3:
						tt = Data.T_SHALLOW if lk < 0.8 else Data.T_DEEP
					elif not beach and e > 0.78:
						tt = Data.T_ROCK
						lvl[i] = 1 + int(e > 0.84)
				Data.B_FOREST:
					tt = Data.T_SAND if beach else (Data.T_GRASS if F[i] < 70 and veil < 0.2 else Data.T_FOREST)
					if not beach and lk > 0.76 and veil < 0.3:
						tt = Data.T_SHALLOW if lk < 0.81 else Data.T_DEEP
					elif not beach and e > 0.8:
						tt = Data.T_ROCK
						lvl[i] = 1 + int(e > 0.86)
				Data.B_SWAMP:
					tt = Data.T_SWAMP
					if P[i] < 84 and veil < 0.6:
						tt = Data.T_SHALLOW
				Data.B_DESERT:
					tt = Data.T_SAND if beach else Data.T_DESERT
					if not beach and lk > 0.8 and veil < 0.3:
						tt = Data.T_SHALLOW      # oasis
					elif not beach and e > 0.8:
						tt = Data.T_ROCK         # mesas
						lvl[i] = 1 + int(e > 0.85)
				Data.B_SNOW:
					tt = Data.T_SNOW
					var r := 1.0 - absf(R[i] / 255.0 * 2.0 - 1.0)
					var hgt := pow(r, 1.6) * (0.5 + e)
					if lk > 0.78 and hgt < 0.5:
						tt = Data.T_ICE
					elif hgt > 0.7 and not beach and veil < 0.8:
						tt = Data.T_ROCK
						lvl[i] = clampi(1 + int((hgt - 0.7) / 0.07), 1, 5)
				Data.B_VOLCANIC:
					tt = Data.T_ASH
					var dv := Vector2(x, z).distance_to(volcano)
					var flow := absf(V[i] / 255.0 - 0.5) < 0.011 and dv < 150.0 and veil < 0.5
					if dv < 7.0:
						tt = Data.T_LAVA
					elif dv < 26.0:
						tt = Data.T_ROCK
						lvl[i] = clampi(5 - int((dv - 7.0) / 4.0), 1, 5)
					elif flow:
						tt = Data.T_LAVA
				Data.B_TROPICAL:
					tt = Data.T_SAND if shore < 4.0 else Data.T_GRASS
			if tt == Data.T_ROCK:
				_ore(i, x, z, s, 0.7 if b in [Data.B_SNOW, Data.B_VOLCANIC] else 0.3)
			ter[i] = tt
			if obj[i] == 0:
				_scatter_biome(i, x, z, s, b, tt, F[i] / 255.0, veil)
		if z % 32 == 0:
			progress = 0.18 + 0.5 * float(z) / H
	_compute_edges(true)
	status = "Founding towns"
	progress = 0.7
	_towns(rng)
	status = "Waking the bosses"
	_lairs(rng)
	status = "Laying roads"
	progress = 0.8
	_roads()
	status = "Drawing the map"
	progress = 0.9
	build_map()
	progress = 1.0


## Boss playtest arena: one huge, flat, open desert with nothing in the way except a
## few far-off cacti and dead bushes to judge movement by. No towns, lairs or borders.
func generate_arena(s: int) -> void:
	seed_v = s
	status = "Clearing the arena"
	ter.resize(W * H)
	obj.resize(W * H)
	lvl.resize(W * H)
	bio.resize(W * H)
	ter.fill(Data.T_DESERT)
	obj.fill(0)
	lvl.fill(0)
	bio.fill(Data.B_DESERT)
	var c := Vector2(W / 2, H / 2)
	for k in 9000:
		var x := randi_range(2, W - 3)
		var z := randi_range(2, H - 3)
		if Vector2(x, z).distance_to(c) > 70.0:
			obj[z * W + x] = [11, 26, 26, 9][k % 4]
	towns.clear()
	structs.clear()
	lairs.clear()
	spawn = Vector2i(c)
	cbio.resize(EW * EH)
	cbio.fill(Data.B_DESERT)
	progress = 0.4
	_compute_edges(true)
	progress = 0.6
	status = "Drawing the map"
	build_map()
	progress = 1.0


# ---------------------------------------------------------------- biome grids
func _coarse_biomes() -> void:
	cbio.resize(EW * EH)
	for cz in EH:
		for cx in EW:
			cbio[cz * EW + cx] = _seed_biome(cx * EC + EC / 2, cz * EC + EC / 2)
	# melt away small pockets of one region inside another
	for pass_ in 2:
		var out := cbio.duplicate()
		for cz in range(1, EH - 1):
			for cx in range(1, EW - 1):
				var k := cz * EW + cx
				var me := cbio[k]
				var same := 0
				var other := -1
				for dz in [-EW, 0, EW]:
					for dx in [-1, 0, 1]:
						var v := cbio[k + dz + dx]
						if v == me:
							same += 1
						else:
							other = v
				if same <= 3 and other >= 0:
					out[k] = other
		cbio = out


## Chamfer distance (in tiles) from every coarse cell to the nearest land border
## between two different biomes. Sea between them is not a border.
## Veil grid: every coarse cell gets a region (sea cells take the nearest land region,
## so islands sit behind a veil out at sea too), then a chamfer distance (in tiles) from
## every cell to the nearest border between two regions.
func _compute_edges(use_tiles := false) -> void:
	vbio.resize(EW * EH)
	var queue: Array[int] = []
	for cz in EH:
		for cx in EW:
			var x := cx * EC + EC / 2
			var z := cz * EC + EC / 2
			var k := cz * EW + cx
			var b := Data.B_OCEAN
			if use_tiles:
				# majority of the cell's tiles (borders are dithered tile by tile)
				var cnt := PackedInt32Array()
				cnt.resize(8)
				for tz in range(cz * EC, cz * EC + EC):
					for tx in range(cx * EC, cx * EC + EC):
						cnt[bio[tz * W + tx]] += 1
				var bestn := 0
				for kb in range(1, 8):
					if cnt[kb] > bestn:
						bestn = cnt[kb]
						b = kb
				if cnt[0] > EC * EC / 2:
					b = Data.B_OCEAN
			elif _coast_sd(x, z) < 0.0:
				b = cbio[k]
			elif _island_sd(x, z) < 0.0:
				b = Data.B_TROPICAL
			vbio[k] = b
			if b != Data.B_OCEAN:
				queue.append(k)
	var qi := 0
	while qi < queue.size():
		var k := queue[qi]
		qi += 1
		var cx := k % EW
		var cz := k / EW
		for n in [k - 1 if cx > 0 else -1, k + 1 if cx + 1 < EW else -1, k - EW if cz > 0 else -1, k + EW if cz + 1 < EH else -1]:
			if n >= 0 and vbio[n] == Data.B_OCEAN:
				vbio[n] = vbio[k]
				queue.append(n)
	var dist := PackedFloat32Array()
	dist.resize(EW * EH)
	for k in EW * EH:
		dist[k] = 1e6
	for cz in EH:
		for cx in EW:
			var k := cz * EW + cx
			var b := vbio[k]
			if (cx + 1 < EW and vbio[k + 1] != b) or (cz + 1 < EH and vbio[k + EW] != b) \
					or (cx > 0 and vbio[k - 1] != b) or (cz > 0 and vbio[k - EW] != b):
				dist[k] = 0.5
	var dg := 1.4142
	for cz in EH:
		for cx in EW:
			var k := cz * EW + cx
			var v := dist[k]
			if cx > 0:
				v = minf(v, dist[k - 1] + 1.0)
			if cz > 0:
				v = minf(v, dist[k - EW] + 1.0)
				if cx > 0:
					v = minf(v, dist[k - EW - 1] + dg)
				if cx + 1 < EW:
					v = minf(v, dist[k - EW + 1] + dg)
			dist[k] = v
	for cz in range(EH - 1, -1, -1):
		for cx in range(EW - 1, -1, -1):
			var k := cz * EW + cx
			var v := dist[k]
			if cx + 1 < EW:
				v = minf(v, dist[k + 1] + 1.0)
			if cz + 1 < EH:
				v = minf(v, dist[k + EW] + 1.0)
				if cx + 1 < EW:
					v = minf(v, dist[k + EW + 1] + dg)
				if cx > 0:
					v = minf(v, dist[k + EW - 1] + dg)
			dist[k] = v
	edge.resize(EW * EH)
	for k in EW * EH:
		edge[k] = mini(255, int(dist[k] * EC))


## Tiles to the nearest biome border (bilinear over the coarse grid).
func edge_at(x: float, z: float) -> float:
	var gx := clampf(x / EC - 0.5, 0.0, EW - 1.001)
	var gz := clampf(z / EC - 0.5, 0.0, EH - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var k := iz * EW + ix
	var a := lerpf(edge[k], edge[k + 1], fx)
	var b := lerpf(edge[k + EW], edge[k + EW + 1], fx)
	return lerpf(a, b, fz)


## 1 right on a biome border, fading to 0 at BAND tiles inside a region.
func veil_at(x: float, z: float) -> float:
	return clampf(1.0 - edge_at(x, z) / BAND, 0.0, 1.0)


## Region whose veil owns this spot (sea included).
func veil_biome_at(x: float, z: float) -> int:
	var cx := clampi(int(x) / EC, 0, EW - 1)
	var cz := clampi(int(z) / EC, 0, EH - 1)
	return vbio[cz * EW + cx]


## Texture for the veil-wall shader: R = region id * 32, G = tiles to the nearest border.
func veil_image() -> Image:
	var d := PackedByteArray()
	d.resize(EW * EH * 2)
	for k in EW * EH:
		d[k * 2] = vbio[k] * 32
		d[k * 2 + 1] = edge[k]
	return Image.create_from_data(EW, EH, false, Image.FORMAT_RG8, d)


func biome_at(x: int, z: int) -> int:
	if x < 0 or z < 0 or x >= W or z >= H:
		return Data.B_OCEAN
	return bio[z * W + x]


# ---------------------------------------------------------------- scatter
func _scatter_biome(i: int, x: int, z: int, s: int, b: int, t: int, f: float, veil: float) -> void:
	var r := h01(x, z, s + 3)
	var r2 := h01(x, z, s + 4)
	# the veil: each region thickens its own kind of cover towards its borders
	if veil > 0.12 and t != Data.T_SHALLOW and t != Data.T_DEEP and t != Data.T_LAVA and t != Data.T_ROCK:
		var v := (veil - 0.12) / 0.88
		match b:
			Data.B_FOREST:
				if r < v * 0.34:
					obj[i] = [2, 2, 6, 6, 1, 3][int(r2 * 6)]
					return
				if r < v * 0.5:
					obj[i] = 22 if r2 < 0.7 else 28
					return
			Data.B_SNOW:
				if r < v * 0.09:
					obj[i] = 7 if r2 < 0.7 else 14
					return
			Data.B_DESERT:
				if r < v * 0.05:
					obj[i] = 9 if r2 < 0.3 else (13 if r2 < 0.6 else 26)
					return
			Data.B_VOLCANIC:
				if r < v * 0.06:
					obj[i] = 15 if r2 < 0.6 else 9
					return
	if b == Data.B_TROPICAL:
		if r < (0.05 if t == Data.T_GRASS else 0.015):
			obj[i] = 8
		elif t == Data.T_GRASS and r < 0.1:
			obj[i] = 22
		elif r < 0.115:
			obj[i] = 12
		return
	_scatter(i, x, z, s, t, f)


func _ore(i: int, x: int, z: int, s: int, t: float) -> void:
	var r := h01(x, z, s + 5)
	if r < 0.02:
		obj[i] = 16
	elif r < 0.032:
		obj[i] = 17
	elif r < 0.036 + (0.004 if t > 0.6 else 0.0):
		obj[i] = 18
	elif r < 0.06:
		obj[i] = 12


func _scatter(i: int, x: int, z: int, s: int, t: int, f: float) -> void:
	var r := h01(x, z, s)
	var r2 := h01(x, z, s + 1)
	match t:
		Data.T_GRASS:
			var tree := 0.006 + f * f * 0.05
			if r < tree:
				obj[i] = [1, 1, 1, 3, 4, 5][int(r2 * 6)]
			elif r < tree + 0.008:
				obj[i] = 19
			elif r < tree + 0.011:
				obj[i] = 20
			elif r < tree + 0.016:
				obj[i] = 12
			elif r < tree + 0.1:
				obj[i] = 22
			elif r < tree + 0.13:
				obj[i] = 23 if r2 < 0.6 else 24
		Data.T_FOREST:
			var tree := 0.03 + f * 0.13
			if r < tree:
				obj[i] = [2, 2, 1, 6, 3, 4][int(r2 * 6)]
			elif r < tree + 0.012:
				obj[i] = 28
			elif r < tree + 0.03:
				obj[i] = 19
			elif r < tree + 0.036:
				obj[i] = 20
			elif r < tree + 0.13:
				obj[i] = 22
		Data.T_SNOW:
			if r < 0.02 + f * 0.1:
				obj[i] = 7
			elif r < 0.13:
				obj[i] = 14 if r2 < 0.12 else (25 if r2 < 0.6 else 0)
		Data.T_DESERT:
			if r < 0.012:
				obj[i] = 11
			elif r < 0.02:
				obj[i] = 13
			elif r < 0.035:
				obj[i] = 26
			elif r < 0.038:
				obj[i] = 9
		Data.T_SAND:
			if r < 0.02:
				obj[i] = 8
			elif r < 0.03:
				obj[i] = 26
		Data.T_SWAMP:
			if r < 0.03 + f * 0.1:
				obj[i] = 10
			elif r < 0.17:
				obj[i] = 27 if r2 < 0.7 else 28
		Data.T_ASH:
			if r < 0.02:
				obj[i] = 9
			elif r < 0.05:
				obj[i] = 15


func _is_open(x: int, z: int) -> bool:
	if x < 2 or z < 2 or x >= W - 2 or z >= H - 2:
		return false
	var t := ter[z * W + x]
	return t in [Data.T_GRASS, Data.T_FOREST, Data.T_SNOW, Data.T_DESERT, Data.T_SAND, Data.T_SWAMP, Data.T_ASH]


func _towns(rng: RandomNumberGenerator) -> void:
	towns.clear()
	structs.clear()
	# a capital near the heart of every region, then villages scattered inside it
	var order := [Data.B_GRASS, Data.B_FOREST, Data.B_DESERT, Data.B_SWAMP, Data.B_SNOW, Data.B_VOLCANIC, Data.B_TROPICAL]
	for b in order:
		var home := Vector2.ZERO
		for sp in seeds:
			if sp[0] == b:
				home = Vector2(sp[1] * W, sp[2] * H)
				break
		if b == Data.B_TROPICAL and not islands.is_empty():
			var big: Array = islands[0]
			for il in islands:
				if il[2] > big[2]:
					big = il
			home = Vector2(big[0] * W, big[1] * H)
		var R := 38 if b == Data.B_GRASS else 30
		var c := _find_town_spot(rng, b, home, 160.0, R, 700)
		if c.x < 0 and b == Data.B_TROPICAL:
			R = 22
			c = _find_town_spot(rng, b, home, 120.0, R, 500)
		if c.x >= 0:
			towns.append({"name": CAPITALS[b], "x": c.x, "z": c.y, "r": R, "b": b, "capital": true})
			_build_town(c.x, c.y, b == Data.B_GRASS, rng, R)
		var names: Array = VILLAGES[b].duplicate()
		var want := 1 if b in [Data.B_TROPICAL, Data.B_VOLCANIC] else 2 + int(rng.randf() < 0.5)
		for k in want:
			var v := _find_town_spot(rng, b, Vector2(-1, -1), 0.0, 26, 500)
			if v.x < 0:
				continue
			var nm: String = names.pop_at(rng.randi() % names.size()) if not names.is_empty() else "Hamlet"
			towns.append({"name": nm, "x": v.x, "z": v.y, "r": 26, "b": b, "capital": false})
			_build_town(v.x, v.y, false, rng, 26)
	if towns.is_empty():
		towns.append({"name": "Camp", "x": W / 2, "z": H / 2, "r": 20, "b": Data.B_GRASS, "capital": true})
	spawn = Vector2i(towns[0]["x"], towns[0]["z"] + 5)


## A clear spot for a town of radius R inside biome b, away from its borders and other
## towns. With a home point, the candidate closest to it wins.
func _find_town_spot(rng: RandomNumberGenerator, b: int, home: Vector2, reach: float, R: int, tries: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd := 1e9
	for t in tries:
		var x: int
		var z: int
		if home.x >= 0:
			var a := rng.randf() * TAU
			var rr := sqrt(rng.randf()) * reach
			x = int(home.x + cos(a) * rr)
			z = int(home.y + sin(a) * rr)
		else:
			x = rng.randi_range(R + 8, W - R - 8)
			z = rng.randi_range(R + 8, H - R - 8)
		if x < R + 6 or z < R + 6 or x >= W - R - 6 or z >= H - R - 6:
			continue
		if bio[z * W + x] != b or edge_at(x, z) < R + 14:
			continue
		var far := true
		for tw in towns:
			if Vector2(tw["x"], tw["z"]).distance_to(Vector2(x, z)) < 110:
				far = false
				break
		if not far or not _town_ground(x, z, R):
			continue
		if home.x < 0:
			return Vector2i(x, z)
		var d := Vector2(x, z).distance_to(home)
		if d < bd:
			bd = d
			best = Vector2i(x, z)
	return best


func _town_ground(x: int, z: int, R: int) -> bool:
	var bad := 0
	for a in 16:
		var ang := a * TAU / 16
		for rr in [0.0, R * 0.35, R * 0.7, R - 2.0]:
			var t := ter[int(z + sin(ang) * rr) * W + int(x + cos(ang) * rr)]
			if t in [Data.T_DEEP, Data.T_LAVA, Data.T_ROCK]:
				return false
			if t in [Data.T_SHALLOW, Data.T_ICE]:
				bad += 1
	return bad <= 10


## One boss lair per region: a ring of standing stones round a cleared arena, deep in
## the region and well away from its towns.
func _lairs(rng: RandomNumberGenerator) -> void:
	lairs.clear()
	for b in [Data.B_GRASS, Data.B_FOREST, Data.B_SWAMP, Data.B_DESERT, Data.B_SNOW, Data.B_VOLCANIC, Data.B_TROPICAL]:
		var def: Dictionary = Data.BIOMES[b]["boss"]
		var best := Vector2i(-1, -1)
		var score := -1e9
		var small: bool = b == Data.B_TROPICAL
		for t in 1600:
			var strict := t < 900
			var x := rng.randi_range(20, W - 20)
			var z := rng.randi_range(20, H - 20)
			if bio[z * W + x] != b or edge_at(x, z) < (14 if small or not strict else 26):
				continue
			var ok := true
			for a in 12:
				var ang := a * TAU / 12
				for rr in [0.0, 5.0, 10.0]:
					var j := int(z + sin(ang) * rr) * W + int(x + cos(ang) * rr)
					if ter[j] in [Data.T_DEEP, Data.T_LAVA] or bio[j] == Data.B_OCEAN or obj[j] == Data.O_STRUCT:
						ok = false
			if not ok:
				continue
			var near := 1e9
			for tw in towns:
				near = minf(near, Vector2(tw["x"], tw["z"]).distance_to(Vector2(x, z)))
			if near < (40 if small or not strict else 90):
				continue
			if best.x >= 0 and not strict:
				break
			var sc := minf(near, 220.0) + edge_at(x, z) * 0.5 + rng.randf() * 30.0
			if sc > score:
				score = sc
				best = Vector2i(x, z)
		if best.x < 0:
			continue
		_build_lair(best.x, best.y, b)
		lairs.append({"b": b, "x": best.x, "z": best.y, "name": def["lair"], "boss": def["name"]})


func _build_lair(cx: int, cz: int, b: int) -> void:
	var stone: int = {Data.B_SNOW: 14, Data.B_DESERT: 13, Data.B_VOLCANIC: 15}.get(b, 12)
	for z in range(cz - 12, cz + 13):
		for x in range(cx - 12, cx + 13):
			var i := z * W + x
			var d := Vector2(x - cx, z - cz).length()
			if d > 12.5 or obj[i] == Data.O_STRUCT:
				continue
			# flatten the arena: no hills, pools or ice inside the ring
			if ter[i] in [Data.T_ROCK, Data.T_SHALLOW, Data.T_ICE]:
				ter[i] = {Data.B_SNOW: Data.T_SNOW, Data.B_DESERT: Data.T_DESERT, Data.B_VOLCANIC: Data.T_ASH, Data.B_SWAMP: Data.T_SWAMP, Data.B_TROPICAL: Data.T_SAND}.get(b, Data.T_GRASS)
				lvl[i] = 0
			if d < 9.5:
				obj[i] = 0
				if ter[i] in [Data.T_FOREST, Data.T_GRASS, Data.T_SWAMP]:
					ter[i] = Data.T_PATH if d < 6.0 or h01(x / 3, z / 3, 77) < 0.45 else ter[i]
			elif d < 11.0:
				var ang := fposmod(atan2(z - cz, x - cx), TAU / 3.0)
				obj[i] = 0 if ang < 0.45 else stone     # three gaps to walk in
			else:
				obj[i] = 0
	for k in 4:
		var a := k * TAU / 4 + 0.4
		_place("torch", cx + int(cos(a) * 8), cz + int(sin(a) * 8))


func _set_area(x0: int, z0: int, w: int, d: int, t: int) -> void:
	for z in range(z0, z0 + d):
		for x in range(x0, x0 + w):
			var i := z * W + x
			ter[i] = t
			obj[i] = 0


func _place(k: String, x: int, z: int) -> bool:
	var sz: Vector2i = Data.STRUCTS[k]["size"]
	for zz in range(z, z + sz.y):
		for xx in range(x, x + sz.x):
			if not _is_open(xx, zz) and ter[zz * W + xx] != Data.T_COBBLE and ter[zz * W + xx] != Data.T_PATH:
				return false
			if obj[zz * W + xx] == Data.O_STRUCT:
				return false
	for zz in range(z, z + sz.y):
		for xx in range(x, x + sz.x):
			obj[zz * W + xx] = Data.O_STRUCT
	structs.append({"k": k, "x": x, "z": z})
	return true


## A building lot: the footprint plus a one-tile yard must be open ground (no street,
## no other building), so houses never sit on roads or touch each other.
func _place_lot(k: String, x: int, z: int) -> bool:
	var sz: Vector2i = Data.STRUCTS[k]["size"]
	for zz in range(z - 1, z + sz.y + 1):
		for xx in range(x - 1, x + sz.x + 1):
			var i := zz * W + xx
			if obj[i] == Data.O_STRUCT:
				return false
			var inside := xx >= x and xx < x + sz.x and zz >= z and zz < z + sz.y
			if inside and (not _is_open(xx, zz) or ter[i] == Data.T_PATH or ter[i] == Data.T_COBBLE or ter[i] == Data.T_FARM):
				return false
	return _place(k, x, z)


func _paint_disc(cx: float, cz: float, r: float, t: int, clear_r: float) -> void:
	for z in range(int(cz - clear_r) - 1, int(cz + clear_r) + 2):
		for x in range(int(cx - clear_r) - 1, int(cx + clear_r) + 2):
			if x < 1 or z < 1 or x >= W - 1 or z >= H - 1:
				continue
			var i := z * W + x
			var d := Vector2(x + 0.5 - cx, z + 0.5 - cz).length()
			if d > clear_r or obj[i] == Data.O_STRUCT:
				continue
			if d <= r and (_is_open(x, z) or ter[i] == Data.T_PATH or ter[i] == Data.T_COBBLE):
				if not (t == Data.T_PATH and ter[i] == Data.T_COBBLE):
					ter[i] = t
				obj[i] = 0
			elif obj[i] in Data.TREE_IDS or obj[i] in [12, 13, 14, 15, 16, 17, 18, 19, 20, 21]:
				obj[i] = 0


## Towns: a cobbled plaza with the waystone and well, four wide avenues running out to a
## ring street, houses on lots facing the streets, market stalls round the plaza,
## torches along the avenues and fenced fields on the outskirts.
func _build_town(cx: int, cz: int, capital: bool, rng: RandomNumberGenerator, R: int) -> void:
	var ground := ter[cz * W + cx]
	# clear and green the town ground; keep a few trees in the outskirts
	for z in range(cz - R - 4, cz + R + 5):
		for x in range(cx - R - 4, cx + R + 5):
			var i := z * W + x
			var d := Vector2(x - cx, z - cz).length()
			if d < R + 3 and ter[i] in [Data.T_SHALLOW, Data.T_ICE]:
				ter[i] = Data.T_GRASS if ground != Data.T_SNOW else Data.T_SNOW
			if d < R + 3 and obj[i] != Data.O_STRUCT and _is_open(x, z):
				if ground in [Data.T_FOREST, Data.T_SWAMP] or ter[i] in [Data.T_FOREST, Data.T_SWAMP]:
					ter[i] = Data.T_GRASS
				var keep := d > R - 4 and h01(x, z, 11) < 0.05 and ter[i] == Data.T_GRASS
				obj[i] = 1 if keep else (23 if h01(x, z, 9) < 0.03 else (24 if h01(x, z, 10) < 0.02 else 0))
	var plaza := 9 if capital else 7
	_paint_disc(cx + 0.5, cz + 0.5, plaza + 0.5, Data.T_COBBLE, plaza + 1.5)
	# four avenues, 3 tiles wide; cobbled near the plaza, dirt further out
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for k in range(plaza - 1, R + 6):
			var p := Vector2(cx + 0.5, cz + 0.5) + Vector2(dir) * k
			_paint_disc(p.x, p.y, 1.6, Data.T_COBBLE if k < plaza + 8 else Data.T_PATH, 2.0)
	# ring street
	var ring := int(R * 0.62)
	for a in range(0, 360, 2):
		var p := Vector2(cx + 0.5, cz + 0.5) + Vector2.from_angle(deg_to_rad(a)) * ring
		_paint_disc(p.x, p.y, 1.1, Data.T_PATH, 1.5)
	# plaza furniture
	_place("waystone", cx, cz - 2)
	_place("well", cx - 1, cz + 1)
	_place("campfire", cx + 3, cz + 3)
	_place("workbench", cx - 4, cz + 3)
	if capital:
		_place("anvil", cx - 5, cz + 3)
		_place("furnace", cx + 4, cz - 4)
		_place("chest", cx - 4, cz - 4)
	var stalls := [[3, -7], [-6, -7], [5, 1], [-8, 1]] if capital else [[3, -5], [-6, 1]]
	for st in stalls:
		_place("stall", cx + st[0], cz + st[1])
	for t in [[-3, -3], [3, -3], [-3, 4], [4, 4]]:
		_place("torch", cx + t[0] * (plaza / 4.0) as int, cz + t[1] * (plaza / 4.0) as int)
	# houses along both sides of each avenue, and along the ring street
	var kinds := ["cottage", "cottage", "stonehouse", "hut", "cottage", "stonehouse", "hut"]
	var spots: Array = []
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var side := Vector2i(-dir.y, dir.x)
		var k := plaza + 3
		while k < R - 2:
			for sgn in [1, -1]:
				spots.append([Vector2(cx, cz) + Vector2(dir) * k + Vector2(side) * sgn * 3.5, dir, side * sgn])
			k += 8
	for a in range(0, 360, 22):
		var v := Vector2.from_angle(deg_to_rad(a + 11))
		for off in ([-3.5] if (a / 22) % 2 == 0 else [3.5]):
			spots.append([Vector2(cx, cz) + v * (ring + off), Vector2i(roundi(v.x), roundi(v.y)), Vector2i(roundi(v.x * signf(off)), roundi(v.y * signf(off)))])
	spots.shuffle()
	var placed_manor := not capital
	for sp in spots:
		if placed_manor and rng.randf() < 0.3:
			continue   # leave gardens and open yards between houses
		var k: String = kinds[rng.randi() % kinds.size()]
		if not placed_manor:
			k = "manor"
		elif rng.randf() < 0.08:
			k = "tower"
		var sz: Vector2i = Data.STRUCTS[k]["size"]
		# the spot is the lot's street-side edge centre; push the footprint away from the street
		var out: Vector2i = sp[2]
		var c: Vector2 = sp[0] + Vector2(out) * (maxf(sz.x, sz.y) / 2.0 - 1.0)
		var ox := int(round(c.x - sz.x / 2.0))
		var oz := int(round(c.y - sz.y / 2.0))
		if Vector2(ox + sz.x / 2.0 - cx, oz + sz.y / 2.0 - cz).length() > R:
			continue
		if _place_lot(k, ox, oz):
			if k == "manor":
				placed_manor = true
	# torches every few tiles along the avenues
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var side := Vector2i(-dir.y, dir.x)
		var k := plaza + 4
		while k < R:
			var p: Vector2i = Vector2i(cx, cz) + dir * k + side * 2
			_place("torch", p.x, p.y)
			k += 8
	# fenced fields just outside the ring street
	var fields := 0
	for a in range(20, 360, 45):
		if fields >= (4 if capital else 3):
			break
		var v := Vector2.from_angle(deg_to_rad(a))
		var fc := Vector2(cx, cz) + v * (R - 6)
		if _field(int(fc.x) - 4, int(fc.y) - 3, 8, 6):
			fields += 1


func _field(fx: int, fz: int, w: int, d: int) -> bool:
	for z in range(fz - 2, fz + d + 2):
		for x in range(fx - 2, fx + w + 2):
			var i := z * W + x
			if not _is_open(x, z) or obj[i] == Data.O_STRUCT or ter[i] == Data.T_PATH or ter[i] == Data.T_COBBLE:
				return false
	for z in range(fz, fz + d):
		for x in range(fx, fx + w):
			ter[z * W + x] = Data.T_FARM
			obj[z * W + x] = 29 if (z - fz) % 3 != 2 else 0
	for x in range(fx - 1, fx + w + 1):
		_place("fence", x, fz - 1)
		if x != fx + w / 2:
			_place("fence", x, fz + d)
	for z in range(fz, fz + d):
		_place("fence", fx - 1, z)
		_place("fence", fx + w, z)
	return true


func _roads() -> void:
	var done := {}
	for a in towns.size():
		var dists := []
		for b in towns.size():
			if a != b:
				dists.append([Vector2(towns[a]["x"], towns[a]["z"]).distance_to(Vector2(towns[b]["x"], towns[b]["z"])), b])
		dists.sort_custom(func(p, q): return p[0] < q[0])
		for k in mini(2, dists.size()):
			var b: int = dists[k][1]
			var key := "%d-%d" % [mini(a, b), maxi(a, b)]
			if done.has(key):
				continue
			done[key] = true
			_road(Vector2(towns[a]["x"] + 0.5, towns[a]["z"] + 0.5), Vector2(towns[b]["x"] + 0.5, towns[b]["z"] + 0.5))


## Highway between towns: 3-4 tiles of dirt with a cleared verge (no trees or rocks
## right at the edge), bridges over water and lava.
func _road(a: Vector2, b: Vector2) -> void:
	var dist := a.distance_to(b)
	var dir := (b - a) / dist
	var perp := Vector2(-dir.y, dir.x)
	var steps := int(dist * 2.0)
	for k in steps:
		var t := float(k) / steps
		var wob := (sin(t * 7.0 + a.x * 0.01) * 7.0 + sin(t * 17.0 + a.y * 0.02) * 2.0) * sin(t * PI)
		var p := a.lerp(b, t) + perp * wob
		for oz in range(-3, 4):
			for ox in range(-3, 4):
				var x := int(floor(p.x)) + ox
				var z := int(floor(p.y)) + oz
				if x < 1 or z < 1 or x >= W - 1 or z >= H - 1:
					continue
				var i := z * W + x
				if obj[i] == Data.O_STRUCT:
					continue
				var d := Vector2(x + 0.5, z + 0.5).distance_to(p)
				if d > 3.4:
					continue
				var t0 := ter[i]
				if d <= 1.8:
					if t0 in [Data.T_DEEP, Data.T_SHALLOW, Data.T_LAVA, Data.T_ICE]:
						ter[i] = Data.T_BRIDGE
					elif t0 == Data.T_ROCK:
						ter[i] = Data.T_PATH
						lvl[i] = 0
					elif t0 != Data.T_COBBLE and t0 != Data.T_BRIDGE and t0 != Data.T_FARM:
						ter[i] = Data.T_PATH
					obj[i] = 0
				elif obj[i] in Data.TREE_IDS or obj[i] in [12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 28]:
					obj[i] = 0


func map_color(i: int) -> Color:
	var t := ter[i]
	var c: Color = Data.TER_MAP[t]
	if t == Data.T_ROCK:
		c = c.lightened(lvl[i] * 0.07)
	var o := obj[i]
	if o == Data.O_STRUCT:
		c = Color8(120, 70, 52)
	elif o > 0 and o <= 11:
		c = c.darkened(0.28)
	elif o >= 12 and o <= 18:
		c = c.darkened(0.15)
	return c


func build_map() -> void:
	var bytes := PackedByteArray()
	bytes.resize(W * H * 3)
	var lut := []
	for c in Data.TER_MAP:
		lut.append([int(c.r8), int(c.g8), int(c.b8)])
	for i in W * H:
		var t := ter[i]
		var o := obj[i]
		var c: Array = lut[t]
		var r: int = c[0]
		var g: int = c[1]
		var b: int = c[2]
		if t == Data.T_ROCK:
			var k := 1.0 + lvl[i] * 0.08
			r = mini(255, int(r * k))
			g = mini(255, int(g * k))
			b = mini(255, int(b * k))
		if o == Data.O_STRUCT:
			r = 120
			g = 70
			b = 52
		elif o > 0 and o <= 11:
			r = r * 3 / 4
			g = g * 3 / 4
			b = b * 3 / 4
		if bio[i] != Data.B_OCEAN:
			# veil bands show as a soft haze on the map
			var ev: int = edge[((i / W) / EC) * EW + (i % W) / EC]
			if ev < int(BAND):
				var k := (int(BAND) - ev) * 6
				r = (r * (256 - k) + 205 * k) >> 8
				g = (g * (256 - k) + 205 * k) >> 8
				b = (b * (256 - k) + 210 * k) >> 8
		bytes[i * 3] = r
		bytes[i * 3 + 1] = g
		bytes[i * 3 + 2] = b
	map_img = Image.create_from_data(W, H, false, Image.FORMAT_RGB8, bytes)


func load_from(d: Dictionary) -> void:
	seed_v = int(d["seed"])
	status = "Loading world"
	ter = Marshalls.base64_to_raw(d["ter"]).decompress(W * H, FileAccess.COMPRESSION_ZSTD)
	obj = Marshalls.base64_to_raw(d["obj"]).decompress(W * H, FileAccess.COMPRESSION_ZSTD)
	lvl = Marshalls.base64_to_raw(d["lvl"]).decompress(W * H, FileAccess.COMPRESSION_ZSTD)
	bio = Marshalls.base64_to_raw(d["bio"]).decompress(W * H, FileAccess.COMPRESSION_ZSTD)
	towns = d["towns"]
	lairs = d.get("lairs", [])
	cbio.resize(EW * EH)
	for cz in EH:
		for cx in EW:
			cbio[cz * EW + cx] = bio[(cz * EC + EC / 2) * W + cx * EC + EC / 2]
	_compute_edges(true)
	structs = []
	for r in d["structs"]:
		structs.append({"k": r["k"], "x": int(r["x"]), "z": int(r["z"])})
	spawn = Vector2i(int(d["spawn"][0]), int(d["spawn"][1]))
	progress = 0.5
	build_map()
	progress = 1.0
