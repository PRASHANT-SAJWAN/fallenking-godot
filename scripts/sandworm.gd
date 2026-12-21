class_name Sandworm
extends Enemy
## The Dune Devourer: a segmented giant sandworm (ten knights long, three wide).
##
## Spine: the head leaves a breadcrumb trail (a sample every `breadcrumbStep` units of
## travel). Segment i sits on that trail exactly `i * segmentSpacing` units behind the head,
## so the body follows every underground curve, vertical rise and leaping arc.
##
## Spec coordinates: (x, y) is ground, z is height above the sand (z < 0 underground).
## Distances are in spec units; UNIT converts them to metres (Godot: ground X/Z, height Y).
##
## Cycle: BURROW, then DOLPHIN_BREACH (via SURGE) or ERUPT_VERTICAL, then BURROW again.
## Too far away and it dives deep and vanishes (DEEP, GONE), and erupts when you return.

# ================================================================ tunables (spec units)
const UNIT := 0.25                  # metres per spec unit
const segmentCount := 13
const segmentSpacing := 6.2         # 1.55 m between rings
const breadcrumbStep := 2.5
const burrowDepth := -12.0
const wakeDepth := -24.0
const burrowSpeed := 30.0
const burrowSpeedNear := 46.0
const turnRate := 2.2               # rad/s
const wiggleAmp := 0.35
const wiggleHz := 0.6
const eruptTelegraphMs := 900
const eruptHoldMs := [1200, 1600]
const eruptHeight := 30.0
const eruptRiseSpeed := 110.0
const eruptRadius := 20.0
const dolphinSurgeMs := 500
const dolphinSpeed := 72.0
const dolphinJumpVz := 96.0
const gravity := 120.0
const tailScale := 0.62
const darkenPerSegment := 0.035
const breachShake := 0.12
const deepDepth := -48.0
const fleeDistance := 192.0
const leashDistance := 340.0
const returnDistance := 128.0
const HEAD_SCALE := 2.0
const BODY_SCALE := 2.4
const MOUND_SCALE := 2.2

enum { BURROW, SURGE, DOLPHIN, ERUPT_WARN, ERUPT_RISE, ERUPT_HOLD, ERUPT_SINK, DEEP, GONE }
const STATE_NAMES := ["BURROW", "SURGE", "DOLPHIN_BREACH", "ERUPT_WARN", "ERUPT_RISE", "ERUPT_HOLD", "ERUPT_SINK", "DEEP", "GONE"]

var st := BURROW
var st_t := 0.0
var hpos := Vector3.ZERO            # metres: x/z ground, y height above the sand
var heading := Vector2(1, 0)
var vz := 0.0
var hvel := Vector2.ZERO
var landed := false

var pts := PackedVector3Array()     # breadcrumbs, oldest first
var angs := PackedFloat32Array()
var cum := PackedFloat32Array()     # head odometer at each breadcrumb
var s_head := 0.0

var cards: Array[Card] = []
var base: Array[Vector2] = []
var seg_h: Array[float] = []
var blobs: Array[MeshInstance3D] = []
var holes: Array[Dictionary] = []
var bumps: Array[Dictionary] = []
var hump: MeshInstance3D
var ring: MeshInstance3D
var ring_mat: StandardMaterial3D

var target := Vector2.ZERO
var targetable := false
var attack_n := 0
var hold_total := 1.4
var spat := false
var wake_t := 0.0
var ripple_t := 0.0
var quake_t := 0.0
var hurt_cd := 0.0
var last_pp := Vector2.ZERO
var pvel := Vector2.ZERO
var reposition_t := 0.0


func setup_worm(m, at: Vector2) -> void:
	main = m
	world = m.world
	type = "sandworm"
	d = {"name": "Dune Devourer", "kind": "worm", "col": Color(0.85, 0.65, 0.35),
		"drops": [["weapon_gem", 2, 3, 1.0], ["gold_bar", 3, 5, 1.0]]}
	boss = true
	boss_name = "Dune Devourer"
	boss_def = {"drops": [["health_potion", 2, 3, 1.0]]}
	home = at
	max_hp = 1600.0
	hp = max_hp
	dmg = 22.0
	xp = 600
	radius = 2.1
	lvl = 6
	plane.scale = Vector3(1, Data.SV, 1)
	add_child(plane)
	shadow = MeshInstance3D.new()
	add_child(shadow)
	shadow.visible = false
	for k in segmentCount + 2:
		var key := "sandworm_segment" if k % 2 == 1 else "sandworm_segment_b"
		if k == 0:
			key = "sandworm_head_open"
		elif k == segmentCount + 1:
			key = "sandworm_tail"
		var c := Card.new("boss", true)
		c.top_level = true
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c)
		c.frame(key)
		var f := 1.0 - darkenPerSegment * k
		c.set_tint(Color(f, f, f, 1.0))
		var r := Data.rect("boss", key)
		var taper := lerpf(1.0, tailScale, float(k) / float(segmentCount + 1))
		var sc := HEAD_SCALE if k == 0 else BODY_SCALE * taper
		base.append(Vector2(r.size.x, r.size.y) / 16.0 * sc)
		cards.append(c)
		seg_h.append(-99.0)
		var bl := MeshInstance3D.new()
		bl.mesh = Entity._shadow_mesh
		bl.material_override = Entity._shadow_mat
		bl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bl.top_level = true
		bl.visible = false
		add_child(bl)
		blobs.append(bl)
	body = cards[0]
	hump = _sand_blob(Color(0.8, 0.62, 0.38))
	ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.9
	tor.outer_radius = 1.0
	tor.rings = 64
	ring.mesh = tor
	ring_mat = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(1, 0.55, 0.2, 0.8)
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.top_level = true
	ring.visible = false
	add_child(ring)
	_reset_spine(Vector3(at.x, burrowDepth * UNIT, at.y))
	last_pp = m.player.p2()
	position = Vector3(at.x, _gy(at.x, at.y), at.y)
	_enter(BURROW, 2.5)


# ================================================================ Entity overrides
func hit_half() -> float:
	return 2.4 if targetable else -1000.0


func hit_height() -> float:
	return 4.0


func hit_aabb() -> AABB:
	if not targetable:
		return AABB(Vector3(0, -500, 0), Vector3.ONE * 0.01)
	return AABB(global_position + Vector3(-2.2, -0.5, -2.2), Vector3(4.4, 4.5, 4.4))


func flash(t := 0.12, col := Color.WHITE) -> void:
	flash_t = t
	for c in cards:
		c.set_flash(1.0, col)


func on_hurt() -> void:
	kb = Vector2.ZERO


func _process(_dt: float) -> void:
	pass


# ================================================================ spine
func _reset_spine(p: Vector3) -> void:
	hpos = p
	pts = PackedVector3Array()
	angs = PackedFloat32Array()
	cum = PackedFloat32Array()
	var n := int(_body_len() / (breadcrumbStep * UNIT)) + 4
	for k in range(n, -1, -1):
		var q := p - Vector3(heading.x, 0, heading.y) * k * breadcrumbStep * UNIT
		q.y = minf(p.y, burrowDepth * UNIT)
		pts.append(q)
		angs.append(heading.angle())
		cum.append((n - k) * breadcrumbStep * UNIT)
	s_head = cum[cum.size() - 1]


func _body_len() -> float:
	return (segmentCount + 1) * segmentSpacing * UNIT + 1.2


func _advance(p: Vector3) -> void:
	var last := pts[pts.size() - 1]
	s_head = cum[cum.size() - 1] + last.distance_to(p)
	hpos = p
	if last.distance_to(p) >= breadcrumbStep * UNIT:
		pts.append(p)
		angs.append(heading.angle())
		cum.append(s_head)
		if pts.size() > 160:
			var cut := 0
			while cut < pts.size() - 2 and cum[cut + 1] < s_head - _body_len() - 4.0:
				cut += 1
			if cut > 0:
				pts = pts.slice(cut)
				angs = angs.slice(cut)
				cum = cum.slice(cut)


## Pull the head back along its own path (retracting into its hole).
func _retreat(ds: float) -> void:
	s_head = maxf(cum[0] + _body_len(), s_head - ds)
	hpos = _sample(s_head)
	while pts.size() > 2 and cum[cum.size() - 1] > s_head:
		pts.resize(pts.size() - 1)
		angs.resize(angs.size() - 1)
		cum.resize(cum.size() - 1)


func _sample(s: float) -> Vector3:
	var n := pts.size()
	if s >= cum[n - 1]:
		var seg := hpos.distance_to(pts[n - 1])
		if seg < 0.0001:
			return hpos
		return pts[n - 1].lerp(hpos, clampf((s - cum[n - 1]) / seg, 0.0, 1.0))
	if s <= cum[0]:
		return pts[0]
	var lo := 0
	var hi := n - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= s:
			lo = mid
		else:
			hi = mid
	return pts[lo].lerp(pts[hi], (s - cum[lo]) / maxf(cum[hi] - cum[lo], 0.0001))


func _gy(x: float, z: float) -> float:
	return world.surface_y(x, z)


func _world(p: Vector3) -> Vector3:
	return Vector3(p.x, _gy(p.x, p.z) + p.y, p.z)


# ================================================================ brain
func _enter(s: int, t: float) -> void:
	if main._args.has("wormlog"):
		print("WORM ", STATE_NAMES[s], " t=", snappedf(Time.get_ticks_msec() / 1000.0, 0.1), " hp=", int(main.player.hp))
	st = s
	st_t = t
	ring.visible = s == ERUPT_WARN


func tick(dt: float) -> void:
	kb = Vector2.ZERO
	if flash_t > 0.0:
		flash_t -= dt
		if flash_t <= 0.0:
			for c in cards:
				c.set_flash(0.0)
	hp_bar_t = maxf(0.0, hp_bar_t - dt)
	hurt_cd -= dt
	var pl = main.player
	var pp: Vector2 = pl.p2()
	pvel = pvel.lerp((pp - last_pp) / maxf(dt, 0.001), minf(1.0, dt * 4.0))
	last_pp = pp
	var h2 := Vector2(hpos.x, hpos.z)
	var prev_h := hpos.y
	if stun_t > 0.0:
		stun_t -= dt
		_pose()
		return
	st_t -= dt
	if st != DEEP and st != GONE and (pp.distance_to(h2) > fleeDistance * UNIT or pp.distance_to(home) > leashDistance * UNIT):
		_enter(DEEP, 2.0)
		main.ui.message("The Dune Devourer sinks into the deep sand...", Color(0.95, 0.8, 0.5))
	match st:
		BURROW:
			_tick_burrow(dt, pl, pp, h2)
		SURGE:
			_steer(dt, target, 6.0)
			var spd := clampf(h2.distance_to(target) / maxf(st_t, 0.05), burrowSpeed * UNIT, dolphinSpeed * UNIT * 3.0)
			_move(dt, spd, burrowDepth * UNIT)
			if h2.distance_to(target) < 0.6 or st_t <= 0.0:
				_launch_dolphin()
		DOLPHIN:
			var p := h2 + hvel * dt
			vz -= gravity * UNIT * dt
			var h := hpos.y + vz * dt
			if h <= burrowDepth * UNIT and vz < 0.0:
				h = burrowDepth * UNIT
				vz = 0.0
				landed = true
			if landed:
				hvel = hvel.move_toward(heading * burrowSpeed * UNIT, 20.0 * dt)
			_advance(Vector3(p.x, h, p.y))
			_contact(pl)
			if landed and _tail_h() < 0.0:
				_enter(BURROW, randf_range(1.8, 2.8))
		ERUPT_WARN:
			var k := 1.0 - st_t / (eruptTelegraphMs / 1000.0)
			if k < 0.55:
				target = target.lerp(pp + pvel * 0.5, minf(1.0, dt * 4.0))
			_steer(dt, target, 8.0)
			_move(dt, clampf(h2.distance_to(target) / maxf(st_t, 0.05), 0.0, 40.0), burrowDepth * UNIT)
			var rr := eruptRadius * UNIT * clampf(0.25 + k, 0.25, 1.0)
			ring.global_position = Vector3(target.x, _gy(target.x, target.y) + 0.06, target.y)
			ring.scale = Vector3(rr, 0.04, rr)
			ring_mat.albedo_color = Color(1, 0.5 + 0.2 * sin(k * 28.0), 0.2, 0.45 + 0.45 * k)
			_quake(dt, target, rr + 1.0, pl, 1.0 + k)
			if st_t <= 0.0:
				ring.visible = false
				_advance(Vector3(target.x, burrowDepth * UNIT, target.y))
				_aoe(target, eruptRadius * UNIT, dmg * 1.4, pl)
				_enter(ERUPT_RISE, 2.0)
		ERUPT_RISE:
			var top := eruptHeight * UNIT
			var nh := minf(top, hpos.y + eruptRiseSpeed * UNIT * dt * clampf((top - hpos.y) / 3.0 + 0.25, 0.25, 1.0))
			_advance(Vector3(hpos.x, nh, hpos.z))
			_contact(pl)
			if top - nh < 0.05:
				hold_total = randf_range(eruptHoldMs[0], eruptHoldMs[1]) / 1000.0
				spat = false
				_enter(ERUPT_HOLD, hold_total)
				main.shake(0.35)
				main.ui.message("The Dune Devourer roars!", Color(1, 0.6, 0.3))
		ERUPT_HOLD:
			_contact(pl)
			if not spat and st_t < hold_total * 0.6:
				spat = true
				_spit(pl)
			if st_t <= 0.0:
				_enter(ERUPT_SINK, 3.0)
		ERUPT_SINK:
			_retreat(eruptRiseSpeed * UNIT * dt)
			_contact(pl)
			if hpos.y < burrowDepth * UNIT + 0.01:
				attack_n += 1
				_enter(BURROW, randf_range(1.8, 2.8))
		DEEP:
			_steer(dt, h2 + heading * 20.0, 1.0)
			_move(dt, 10.0, deepDepth * UNIT)
			if st_t <= 0.0:
				hp = max_hp
				_enter(GONE, 0.0)
		GONE:
			targetable = false
			position = Vector3(home.x, _gy(home.x, home.y), home.y)
			for c in cards:
				c.visible = false
			for bl in blobs:
				bl.visible = false
			hump.visible = false
			if pp.distance_to(home) < returnDistance * UNIT:
				var from := pp + Vector2.from_angle(randf() * TAU) * 14.0
				heading = (pp - from).normalized()
				_reset_spine(Vector3(from.x, burrowDepth * UNIT, from.y))
				target = pp
				_enter(ERUPT_WARN, eruptTelegraphMs / 1000.0)
				main.ui.message("The Dune Devourer returns!", Color(1, 0.6, 0.3))
			_tick_fx(dt)
			return
	if signf(prev_h) != signf(hpos.y) and st != DEEP:
		_crossing(Vector2(hpos.x, hpos.z), hpos.y > prev_h)
	_pose()
	_tick_fx(dt)
	_anchor(pp)


func _tick_burrow(dt: float, pl, pp: Vector2, h2: Vector2) -> void:
	var dist := h2.distance_to(pp)
	var close := 1.0 - clampf((dist - 4.0) / 26.0, 0.0, 1.0)
	var aim := pp + (h2 - pp).normalized().orthogonal() * 4.0
	var want_dolphin := attack_n % 3 != 2      # every third attack is an eruption
	var need := _dolphin_lead()
	if st_t <= 0.0 and want_dolphin and dist < need + 2.0:
		aim = pp + (h2 - pp).normalized() * (need + 8.0)   # swing out to line up a leap
		reposition_t += dt
		if reposition_t > 3.0:
			want_dolphin = false
	_steer(dt, aim, 1.0)
	_move(dt, lerpf(burrowSpeed, burrowSpeedNear, close) * UNIT, burrowDepth * UNIT)
	_quake(dt, h2, 7.0, pl, close)
	if st_t > 0.0:
		return
	if not want_dolphin:
		reposition_t = 0.0
		target = pp
		_enter(ERUPT_WARN, eruptTelegraphMs / 1000.0)
		main.ui.message("The sand churns beneath you!", Color(1, 0.6, 0.3))
	elif dist >= need + 2.0:
		reposition_t = 0.0
		target = pp - (pp - h2).normalized() * need
		_enter(SURGE, dolphinSurgeMs / 1000.0)


## Horizontal metres from the launch point to the top of the arc.
func _dolphin_lead() -> float:
	var g := gravity * UNIT
	var v := dolphinJumpVz * UNIT
	var disc := sqrt(maxf(0.0, v * v - 2.0 * g * (-burrowDepth * UNIT)))
	var t_out := (v - disc) / g
	var t_in := (v + disc) / g
	return dolphinSpeed * UNIT * (t_out + (t_in - t_out) * 0.5)


func _launch_dolphin() -> void:
	var pp: Vector2 = main.player.p2()
	var h2 := Vector2(hpos.x, hpos.z)
	heading = (pp - h2).normalized() if pp.distance_to(h2) > 1.0 else heading
	hvel = heading * dolphinSpeed * UNIT
	vz = dolphinJumpVz * UNIT
	landed = false
	_enter(DOLPHIN, 2.0 * vz / (gravity * UNIT))
	attack_n += 1


func _steer(dt: float, to: Vector2, mul: float) -> void:
	var want := to - Vector2(hpos.x, hpos.z)
	if want.length() > 0.3:
		var a := heading.angle_to(want.normalized())
		var cap := turnRate * mul * dt
		heading = heading.rotated(clampf(a, -cap, cap))


func _move(dt: float, spd: float, depth: float) -> void:
	var wig := heading.orthogonal() * sin(Time.get_ticks_msec() / 1000.0 * TAU * wiggleHz) * wiggleAmp
	var p := Vector2(hpos.x, hpos.z) + (heading + wig).normalized() * spd * dt
	_advance(Vector3(p.x, lerpf(hpos.y, depth, minf(1.0, dt * 3.0)), p.y))


func _tail_h() -> float:
	return _sample(s_head - _body_len()).y


# ================================================================ attacks
func _aoe(c: Vector2, r: float, amount: float, pl) -> void:
	main.shake(0.5)
	main.hitstop = maxf(main.hitstop, 0.05)
	if not pl.dead and pl.p2().distance_to(c) < r:
		var away: Vector2 = pl.p2() - c
		pl.hurt(amount, away.normalized() if away.length() > 0.1 else Vector2(1, 0))


func _contact(pl) -> void:
	if pl.dead or hurt_cd > 0.0:
		return
	var pp: Vector2 = pl.p2()
	for k in cards.size():
		if seg_h[k] < -1.0 or seg_h[k] > 2.6:
			continue
		var p := cards[k].global_position
		var rel := pp - Vector2(p.x, p.z)
		if rel.length() < radius * (1.2 if k == 0 else 0.9) + pl.radius:
			pl.hurt(dmg, rel.normalized() if rel.length() > 0.1 else heading)
			hurt_cd = 0.5
			return


func _spit(pl) -> void:
	var h2 := Vector2(hpos.x, hpos.z)
	var dir: Vector2 = (pl.p2() - h2).normalized()
	for k in 5:
		main.spawn_proj("bone", h2 + dir * 1.5, dir.rotated((k - 2) * 0.22), dmg * 0.5, 3.0, 11.0, {"hostile": true, "range": 18.0})
	main.shake(0.2)


func _quake(dt: float, c: Vector2, r: float, pl, power: float) -> void:
	if pl.dead or pl.p2().distance_to(c) > r:
		return
	pl.sand_slow_t = 0.2
	quake_t -= dt
	if quake_t <= 0.0:
		quake_t = 0.09
		main.shake(0.04 + 0.05 * power)
		var q: Vector2 = pl.p2() + Vector2.from_angle(randf() * TAU) * randf_range(0.6, 3.0)
		main.fx.burst(Vector3(q.x, _gy(q.x, q.y) + 0.1, q.y), Color(0.86, 0.72, 0.5), 3, 1.6)


# ================================================================ sand
func _crossing(at: Vector2, upward: bool) -> void:
	var p3 := Vector3(at.x, _gy(at.x, at.y), at.y)
	main.shake(breachShake * (1.5 if upward else 1.0))
	main.fx.ring(p3, Color(0.92, 0.78, 0.55))
	main.fx.burst(p3 + Vector3(0, 0.3, 0), Color(0.9, 0.75, 0.5), 22, 6.0)
	main.fx.burst(p3 + Vector3(0, 0.3, 0), Color(0.55, 0.42, 0.3), 10, 7.5)
	for h in holes:
		var hp3: Vector3 = h["p"]
		if Vector2(hp3.x, hp3.z).distance_to(at) < 2.0 and h["fade"] < 0.0:
			return
	var c := Card.new("boss", true)
	c.top_level = true
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(c)
	c.frame("sand_mound")
	holes.append({"p": p3, "card": c, "age": 0.0, "fade": -1.0})


func _sand_blob(col: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 1.0
	sp.radial_segments = 12
	sp.rings = 6
	m.mesh = sp
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 1.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.top_level = true
	m.visible = false
	add_child(m)
	return m


func _tick_fx(dt: float) -> void:
	for i in range(holes.size() - 1, -1, -1):
		var h: Dictionary = holes[i]
		h["age"] += dt
		var hp3: Vector3 = h["p"]
		var busy := false
		for k in cards.size():
			if seg_h[k] > -base[k].y * 0.4:
				var cp := cards[k].global_position
				if Vector2(cp.x, cp.z).distance_to(Vector2(hp3.x, hp3.z)) < 3.0:
					busy = true
					break
		if h["fade"] < 0.0 and not busy and h["age"] > 0.4:
			h["fade"] = 1.2
		var c: Card = h["card"]
		var a := 1.0
		if h["fade"] >= 0.0:
			h["fade"] -= dt
			a = clampf(h["fade"] / 1.2, 0.0, 1.0)
			if h["fade"] <= 0.0:
				c.queue_free()
				holes.remove_at(i)
				continue
		c.set_tint(Color(1, 1, 1, a))
		var sz := Vector2(48, 20) / 16.0 * MOUND_SCALE * (1.0 + 0.08 * sin(h["age"] * 14.0) * a)
		_place_card(c, hp3 + Vector3(0, sz.y * 0.12, 0), sz, false)
	var gy := _gy(hpos.x, hpos.z)
	var under := hpos.y < 0.0 and hpos.y > wakeDepth * UNIT and st != GONE
	hump.visible = under
	if under:
		var near := 1.0 - clampf(-hpos.y / (-wakeDepth * UNIT), 0.0, 1.0)
		var w := 1.6 + 1.4 * near
		hump.global_position = Vector3(hpos.x, gy - 0.05, hpos.z)
		hump.scale = Vector3(w, 0.35 + 0.5 * near, w * 1.25)
		hump.rotation.y = -heading.angle()
		var pp: Vector2 = main.player.p2()
		var dense := 1.0 + 2.0 * (1.0 - clampf(pp.distance_to(Vector2(hpos.x, hpos.z)) / 20.0, 0.0, 1.0))
		if st == SURGE or st == ERUPT_WARN:
			dense = 3.0
		wake_t -= dt * dense
		if wake_t <= 0.0:
			wake_t = 0.09
			var side := heading.orthogonal() * randf_range(-1.6, 1.6)
			var q := Vector2(hpos.x, hpos.z) + heading * randf_range(-1.0, 1.8) + side
			_bump(Vector3(q.x, _gy(q.x, q.y), q.y))
			var back := Vector2(hpos.x, hpos.z) - heading * randf_range(0.5, 3.0)
			main.fx.burst(Vector3(back.x, gy + 0.3, back.y), Color(0.86, 0.7, 0.46), int(3 * dense), 2.4 + dense)
		ripple_t -= dt
		if ripple_t <= 0.0:
			ripple_t = 0.35 / dense
			main.fx.ring(Vector3(hpos.x, gy + 0.03, hpos.z), Color(0.95, 0.82, 0.58))
	for i in range(bumps.size() - 1, -1, -1):
		var b: Dictionary = bumps[i]
		b["t"] += dt
		var m: MeshInstance3D = b["m"]
		var k: float = b["t"] / 0.9
		if k >= 1.0:
			m.queue_free()
			bumps.remove_at(i)
			continue
		var s := sin(k * PI)
		var bw: float = b["w"]
		m.scale = Vector3(bw, 0.25 * s + 0.02, bw) * (0.6 + 0.4 * s)
		(m.material_override as StandardMaterial3D).albedo_color.a = 0.85 * s


func _bump(p: Vector3) -> void:
	if bumps.size() > 24:
		return
	var m := _sand_blob(Color(0.72, 0.55, 0.33).lerp(Color(0.92, 0.78, 0.52), randf()))
	m.visible = true
	m.global_position = p
	bumps.append({"m": m, "t": 0.0, "w": randf_range(0.5, 1.1)})


# ================================================================ drawing
func _pose() -> void:
	var sway := 0.0
	if st == ERUPT_HOLD:
		sway = sin(Time.get_ticks_msec() / 180.0) * 0.45
	for k in cards.size():
		var s := s_head - (0.0 if k == 0 else 1.2 + k * segmentSpacing * UNIT)
		var p := _sample(s)
		var tan := _sample(s + 0.25) - _sample(s - 0.5)
		if tan.length() < 0.001:
			tan = Vector3(heading.x, 0, heading.y)
		seg_h[k] = p.y
		var c: Card = cards[k]
		var bl := blobs[k]
		c.visible = p.y > -base[k].y * 0.4 and st != GONE
		var wp := _world(p)
		if sway != 0.0 and p.y > 0.0:
			wp += main.cam.global_basis.x * sway * (p.y / (eruptHeight * UNIT))
		if k == 0:
			var open := st in [DOLPHIN, ERUPT_RISE] and int(Time.get_ticks_msec() / 220) % 2 == 0
			c.frame("sandworm_head_open" if open or st == ERUPT_HOLD else "sandworm_head_closed", c.cur_flip)
		if c.visible:
			_place_card(c, wp, base[k], true, tan)
			c.sorting_offset = p.y * 0.05
		bl.visible = c.visible and p.y > 0.0
		if bl.visible:
			var w := base[k].x * 0.75 * clampf(1.0 - p.y / 14.0, 0.3, 1.0)
			bl.global_position = Vector3(p.x, _gy(p.x, p.z) + 0.04, p.z)
			bl.scale = Vector3(w, 1, w * 0.6)


## Lay a card flat to the camera at p, rolled along `tan` on screen, pixel-snapped.
func _place_card(c: Card, p: Vector3, size: Vector2, follow: bool, tan := Vector3.ZERO) -> void:
	var cam: Camera3D = main.cam
	var b := cam.global_basis
	var flip := false
	var roll := 0.0
	if follow and tan.length() > 0.01:
		var s := cam.unproject_position(p + tan.normalized()) - cam.unproject_position(p)
		if s.length() > 0.01:
			roll = atan2(-s.y, s.x)
			if s.x < 0.0:
				flip = true
				roll -= PI
	var texel := size.x / maxf(1.0, Data.rect("boss", c.cur).size.x)
	var lp := b.inverse() * p
	lp.x = snappedf(lp.x, texel)
	lp.y = snappedf(lp.y, texel)
	var rb := Basis(b.z, roll) * b
	c.frame(c.cur, flip)
	c.global_transform = Transform3D(Basis(rb.x * size.x, rb.y * size.y, rb.z), b * lp)


func _anchor(pp: Vector2) -> void:
	var best := -1
	var bd := 1e9
	for k in cards.size():
		if not cards[k].visible or seg_h[k] < -1.5 or seg_h[k] > 4.0:
			continue
		var p := cards[k].global_position
		var dd := pp.distance_to(Vector2(p.x, p.z))
		if dd < bd:
			bd = dd
			best = k
	targetable = best >= 0
	if targetable:
		var p := cards[best].global_position
		position = Vector3(p.x, _gy(p.x, p.z), p.z)
	else:
		position = Vector3(hpos.x, _gy(hpos.x, hpos.z), hpos.z)
