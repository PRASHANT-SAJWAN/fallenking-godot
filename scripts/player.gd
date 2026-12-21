class_name Player
extends Entity
## The Blood Knight. WASD moves relative to the camera, the left button attacks in the
## facing direction (auto-swing while held). Holding the right button aims at the mouse
## crosshair instead: the knight turns to it and the left button fires or swings there.
## Space dodge-rolls; tamed horses can be ridden.

const SPEED := 5.2
const MOUNT_SPEED := 11.0
const HAND := Vector3(0.12, 0.8, 0.06)

var mana := 40.0
var face := "down"
var flip := false
var anim_t := 0.0
var moving := false
var aim := Vector2.RIGHT
var facing := Vector2(0, 1)
var aiming := false
var blocking := false        # forcefield up
var block_t := 0.0           # time since the forcefield went up; early hits are parries
var sand_slow_t := 0.0       # quaking sand over a burrowing worm drags at the feet
var shield_t := 0.0          # forcefield time left
var shield_cd := 0.0         # recharge time left
var field_hit := 0.0
var field: MeshInstance3D
var field_mat: ShaderMaterial
const SHIELD_TIME := 2.0
const SHIELD_CD := 5.0
const PARRY_WINDOW := 0.4
var spread := 1.0            # aim error 0 (steady) .. 1 (wild); shown by the crosshair
const FOCUS_TIME := 1.1      # seconds to settle from fully open to steady while standing
var target := {}
var iframes := 0.0
var regen_wait := 0.0
var mana_wait := 0.0
var potion_cd := 0.0
var cooldown := 0.0

var use_t := -1.0
var use_dur := 0.0
var use_id := ""
var use_style := ""
var use_aim := Vector2.RIGHT
var use_hit := {}
var use_done := false
var swing_dir := 1.0

var dash_t := 0.0
var dash_cd := 0.0
var dash_dir := Vector2.ZERO
var ghost_t := 0.0
var step_t := 0.0

var mount: Variant = null
var yoyo: Variant = null
var boomer: Variant = null
var respawn_t := 0.0
var warn_t := 0.0

var pivot := Node3D.new()
var weapon: Card
var slash_root := Node3D.new()
var slash: Card
var lamp: OmniLight3D
var string_mesh := ImmediateMesh.new()
var string_inst := MeshInstance3D.new()
var marker := MeshInstance3D.new()
var target_box := MeshInstance3D.new()


func setup(m) -> void:
	init_visual(m, "chars")
	radius = 0.3
	max_hp = Game.max_hp()
	hp = max_hp
	mana = Game.max_mana()
	plane.add_child(pivot)
	pivot.position = HAND
	pivot.scale = Vector3.ONE * 0.78
	weapon = Card.new("items")
	pivot.add_child(weapon)
	weapon.position = Vector3(0.56, -0.2, 0.0)
	weapon.visible = false
	plane.add_child(slash_root)
	slash_root.position = HAND + Vector3(0, 0, 0.1)
	slash = Card.new("fx", true)
	slash_root.add_child(slash)
	slash.frame("slash")
	slash.scale *= 0.9
	slash.set_instance_shader_parameter("glow", 1.4)
	slash.visible = false
	lamp = OmniLight3D.new()
	lamp.position = Vector3(0, 1.6, 0.6)
	lamp.omni_range = 7.5
	lamp.light_color = Color(1.0, 0.78, 0.55)
	lamp.light_energy = 0.0
	add_child(lamp)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(0.95, 0.92, 0.85)
	string_inst.mesh = string_mesh
	string_inst.material_override = sm
	string_inst.top_level = true
	string_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(string_inst)
	_build_marker()
	body.frame("knight_down_0")


# Ground ring under the knight with a chevron showing the facing direction, plus the
# outline that marks whatever the held tool will hit.
func _build_marker() -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x + 0.5 - 32, y + 0.5 - 32)
			var r := d.length()
			var a := 0.0
			if r > 17 and r < 21:
				a = 0.85
			# chevron pointing to texture-up, sitting outside the ring
			var cy := -(y + 0.5 - 32)
			if cy > 22 and cy < 31 and absf(x + 0.5 - 32) < (31 - cy) * 0.9:
				a = 1.0
			if a > 0:
				img.set_pixel(x, y, Color(1, 0.22, 0.25, a))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.albedo_texture = ImageTexture.create_from_image(img)
	var q := QuadMesh.new()
	q.size = Vector2(1.7, 1.7)
	q.orientation = PlaneMesh.FACE_Y
	marker.mesh = q
	marker.material_override = m
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.position.y = 0.04
	add_child(marker)
	var bi := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var edge := x < 2 or y < 2 or x > 29 or y > 29
			var corner := (x < 9 or x > 22) and (y < 9 or y > 22)
			if edge and corner:
				bi.set_pixel(x, y, Color(1, 1, 0.85, 1))
	var bm := m.duplicate() as StandardMaterial3D
	bm.albedo_texture = ImageTexture.create_from_image(bi)
	bm.no_depth_test = true
	var bq := QuadMesh.new()
	bq.orientation = PlaneMesh.FACE_Y
	bq.size = Vector2(1.15, 1.15)
	target_box.mesh = bq
	target_box.material_override = bm
	target_box.top_level = true
	target_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	target_box.visible = false
	add_child(target_box)


func hand_world() -> Vector3:
	return pivot.global_position


func tick(dt: float) -> void:
	tick_common(dt)
	if dead:
		respawn_t -= dt
		if respawn_t <= 0:
			_respawn()
		return
	iframes = maxf(0.0, iframes - dt)
	dash_cd -= dt
	cooldown -= dt
	potion_cd -= dt
	warn_t -= dt
	regen_wait -= dt
	mana_wait -= dt
	if regen_wait <= 0:
		hp = minf(max_hp, hp + (1.2 + Game.acc_bonus("regen")) * dt)
	if mana_wait <= 0:
		mana = minf(Game.max_mana(), mana + 6.0 * dt)
	var inp := Vector2.ZERO
	if not main.typing():
		inp = Data.from_screen(Input.get_vector("left", "right", "up", "down"))
	var ui_free: bool = not main.pointer_on_ui() and not main.typing() and not main.ui.any_panel_open()
	var rmb: bool = Input.is_action_pressed("aim") and ui_free
	# right mouse aims ranged weapons; with anything else it raises the forcefield
	aiming = rmb and uses_crosshair()
	if Input.is_action_just_pressed("aim") and ui_free and not uses_crosshair() and not main.placing():
		activate_shield()
	_update_shield(dt)
	var mw: Vector3 = main.mouse_world
	var av := Vector2(mw.x - position.x, mw.z - position.z)
	if aiming and av.length() > 0.05:
		facing = av.normalized()
	elif inp.length() > 0.1 and (use_t < 0 or use_style in ["consume", "bow", "staff"]):
		facing = inp.normalized()
	aim = facing
	_update_spread(dt, inp)
	if Input.is_action_just_pressed("dodge") and dash_cd <= 0 and mount == null and not main.typing():
		dash_dir = inp.normalized() if inp.length() > 0.1 else aim
		dash_t = 0.17
		dash_cd = 0.55
		iframes = maxf(iframes, 0.2)
		main.fx.burst(global_position + Vector3(0, 0.2, 0), Color(0.75, 0.7, 0.62), 8, 2.5)
	var spd := SPEED * (1.0 + Game.acc_bonus("speed")) * world.speed_at(position.x, position.z)
	if mount:
		spd = MOUNT_SPEED * world.speed_at(position.x, position.z)
	if sand_slow_t > 0.0:
		sand_slow_t -= dt
		spd *= 0.5
	var vel := inp * spd
	if dash_t > 0:
		dash_t -= dt
		vel = dash_dir * 15.0
		ghost_t -= dt
		if ghost_t <= 0:
			ghost_t = 0.03
			main.fx.ghost(body, plane.global_transform)
	if use_t >= 0 and use_style in ["bow", "staff"]:
		vel *= 0.75
	if aiming and dash_t <= 0:
		vel *= 0.6
	move_by(vel * dt)
	moving = inp.length() > 0.1
	if moving and dash_t <= 0:
		step_t -= dt * (2.0 if mount else 1.0)
		if step_t <= 0:
			step_t = 0.32
			main.fx.footstep(global_position, world.ter_at(floori(position.x), floori(position.z)))
	_update_facing(inp)
	_update_anim(dt)
	_update_target()
	if Input.is_action_pressed("use") and not main.pointer_on_ui() and not main.typing():
		if use_t < 0 and cooldown <= 0:
			_try_use()
	_update_use(dt)
	_update_string()
	lamp.light_energy = main.night * 1.1


# Crosshair bloom: opens fully when aiming starts, settles in about a second while
# standing still, stays wider while walking and blows open on a dodge or a shot.
## Ranged weapons get the aim crosshair; everything else blocks with right mouse.
func uses_crosshair() -> bool:
	var id := Game.selected_id()
	return id != "" and Data.ITEMS[id]["style"] in ["bow", "staff", "boomerang", "yoyo"]


# ---------------------------------------------------------------- forcefield
## Right mouse with a melee weapon, tool or empty hand: a bubble for SHIELD_TIME seconds
## that stops attacks from every side. Hits in the first PARRY_WINDOW are parries.
func activate_shield() -> void:
	if dead or shield_t > 0.0:
		return
	if shield_cd > 0.0:
		_warn("Shield recharging: %.1fs" % shield_cd)
		return
	shield_t = SHIELD_TIME
	block_t = 0.0
	blocking = true
	if field == null:
		field = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 32
		sm.rings = 16
		field.mesh = sm
		field_mat = ShaderMaterial.new()
		field_mat.shader = load("res://shaders/forcefield.gdshader")
		field.material_override = field_mat
		field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		field.position = Vector3(0, 0.85, 0)
		add_child(field)
	field.visible = true
	field.scale = Vector3.ONE * 0.3
	main.fx.burst(global_position + Vector3(0, 0.9, 0), Color(0.6, 0.85, 1.0), 14, 3.5)
	main.fx.ring(global_position, Color(0.5, 0.8, 1.0))


func _update_shield(dt: float) -> void:
	if shield_t > 0.0:
		shield_t -= dt
		block_t += dt
		blocking = true
		if shield_t <= 0.0:
			blocking = false
			shield_cd = SHIELD_CD
	else:
		blocking = false
		shield_cd = maxf(0.0, shield_cd - dt)
	if field == null:
		return
	field.visible = blocking
	if not blocking:
		return
	field_hit = maxf(0.0, field_hit - dt * 4.0)
	# pop open, breathe, and fade over the last third of a second
	var grow := minf(1.0, block_t / 0.12)
	var size := lerpf(0.3, 1.35, grow) + sin(block_t * 9.0) * 0.03 + field_hit * 0.12
	field.scale = Vector3(size, size * 0.92, size)
	var parry := block_t < PARRY_WINDOW
	field_mat.set_shader_parameter("color", Color(1.0, 0.82, 0.35) if parry else Color(0.45, 0.7, 1.0))
	field_mat.set_shader_parameter("strength", clampf(shield_t / 0.3, 0.0, 1.0))
	field_mat.set_shader_parameter("hit", field_hit)


## Push every enemy near the bubble straight away from the knight.
func _repel(force: float, reach: float, stun: float) -> void:
	for e in main.enemies:
		if e.dead:
			continue
		var rel: Vector2 = e.p2() - p2()
		if rel.length() < reach:
			var away := rel.normalized() if rel.length() > 0.05 else Vector2.from_angle(randf() * TAU)
			e.kb = away * force
			e.flash(0.15, Color(0.7, 0.85, 1.0) if stun <= 0.0 else Color(1, 0.95, 0.6))
			if stun > 0.0:
				e.stun_t = maxf(e.stun_t, stun)


func _update_spread(dt: float, inp: Vector2) -> void:
	if not aiming:
		spread = 1.0
		return
	var floor_v := 0.0
	if inp.length() > 0.1:
		floor_v = 0.5
	if dash_t > 0 or mount:
		floor_v = 1.0 if dash_t > 0 else 0.65
	if spread > floor_v:
		spread = maxf(floor_v, spread - dt / FOCUS_TIME)
	else:
		spread = minf(floor_v, spread + dt * 3.0)


## Angle error (radians) a ranged shot may stray by right now.
func shot_error() -> float:
	return (0.02 + spread * 0.26) if aiming else 0.09


func _update_facing(_inp: Vector2) -> void:
	# pick the sprite view from the facing direction as seen through the camera
	var using := use_t >= 0 and use_style != "consume"
	var s := Data.to_screen(use_aim if using else facing)
	if using or mount:
		face = "side"
		if absf(s.x) > 0.05:
			flip = s.x < 0
	elif absf(s.x) >= absf(s.y) * 0.75:
		face = "side"
		flip = s.x < 0
	elif s.y < 0:
		face = "up"
	else:
		face = "down"
	plane.scale.x = -1.0 if flip else 1.0
	marker.rotation.y = atan2(-facing.x, -facing.y)


func _update_anim(dt: float) -> void:
	if moving:
		anim_t += dt * 9.0
	else:
		anim_t = 0.0
	if mount:
		body.frame("knight_ride")
		body.position.y = 0.62
		mount.flip = flip
		mount.moving = moving
		mount.position = position
		return
	body.position.y = 0.0
	var f := (int(anim_t) % 4) + 1 if moving else 0
	if dash_t > 0:
		f = 2
	body.frame("knight_%s_%d" % [face, f])
	# a tiny squash on landing frames reads as weight
	body.scale.y = (32.0 / 16.0) * (0.96 if f in [2, 4] else 1.0)


# ---------------------------------------------------------------- item use
func _try_use() -> void:
	var id := Game.selected_id()
	if id == "":
		return
	var it: Dictionary = Data.ITEMS[id]
	var st: String = it["style"]
	match st:
		"place":
			main.try_place(id)
			cooldown = 0.25
			return
		"consume":
			_consume(id, it)
			return
		"material", "ammo", "armor", "accessory":
			return
	if st == "bow" and Game.count("arrow") <= 0:
		_warn("No arrows")
		return
	if st == "staff" and mana < it["mana"]:
		_warn("Not enough mana")
		return
	if st == "yoyo" and yoyo != null:
		return
	if st == "boomerang" and boomer != null:
		return
	use_id = id
	use_style = st
	use_dur = it["use"]
	use_t = 0.0
	use_hit.clear()
	use_done = false
	use_aim = aim
	if st in ["swing", "tool"]:
		swing_dir = -swing_dir
	weapon.frame(id)
	weapon.visible = st not in ["yoyo", "boomerang"]
	var dmg: float = it["dmg"] * Game.dmg_mult()
	var hand := Vector2(position.x, position.z) + use_aim * 0.5
	var shot := use_aim
	if st in ["bow", "staff", "boomerang"]:
		shot = use_aim.rotated(randf_range(-1.0, 1.0) * shot_error())
		if aiming:
			spread = minf(1.0, spread + 0.28)
	match st:
		"bow":
			Game.remove_item("arrow", 1)
			main.spawn_proj("arrow", hand, shot, dmg, it["kb"], it["speed"])
			main.sfx_recoil(0.05)
		"staff":
			mana -= it["mana"]
			mana_wait = 1.0
			main.spawn_proj(it["shoot"], hand, shot, dmg, it["kb"], it["speed"])
		"yoyo":
			yoyo = main.spawn_proj("yoyo", hand, use_aim, dmg, it["kb"], it["speed"], {"range": it["reach"], "owner": self})
		"boomerang":
			boomer = main.spawn_proj("boomerang", hand, shot, dmg, it["kb"], it["speed"], {"range": it["reach"], "owner": self, "item": id})
		"swing":
			if it.has("shoot"):
				main.spawn_proj("blood", hand, use_aim, dmg * 0.7, it["kb"], 16.0)


func _consume(id: String, it: Dictionary) -> void:
	if it.get("potion", false) and potion_cd > 0:
		_warn("Potion sickness: %ds" % ceili(potion_cd))
		return
	if it.has("heal"):
		if hp >= max_hp and not it.has("mana"):
			_warn("Already at full health")
			return
		var h: float = minf(it["heal"], max_hp - hp)
		hp += h
		main.popup_world(global_position + Vector3(0, 2.2, 0), "+%d" % ceili(h), Color(0.4, 1, 0.45))
	if it.has("mana"):
		mana = minf(Game.max_mana(), mana + it["mana"])
		main.popup_world(global_position + Vector3(0, 2.2, 0), "+%d mana" % it["mana"], Color(0.45, 0.6, 1))
	if it.get("potion", false):
		potion_cd = 30.0
	Game.consume_selected()
	cooldown = 0.45
	use_id = id
	use_style = "consume"
	use_dur = 0.35
	use_t = 0.0
	weapon.frame(id)
	weapon.visible = true
	main.fx.burst(global_position + Vector3(0, 1.2, 0), Color(0.5, 1, 0.5), 8, 2.0)


func _warn(t: String) -> void:
	if warn_t <= 0:
		warn_t = 1.2
		main.popup_world(global_position + Vector3(0, 2.4, 0), t, Color(1, 0.8, 0.5))


func _local_angle(v: Vector2) -> float:
	# screen-space angle of a ground direction, mirrored into the facing side
	var s := Data.to_screen(v)
	return atan2(-s.y, absf(s.x))


## Where ranged weapons and the yoyo head for: the crosshair when aiming, else straight ahead.
func aim_point(reach: float) -> Vector2:
	if aiming:
		var mw: Vector3 = main.mouse_world
		var t := Vector2(mw.x, mw.z)
		return p2() + (t - p2()).limit_length(reach)
	return p2() + facing * reach * 0.8


# ---------------------------------------------------------------- tool targeting
## The thing the held tool would hit: the tile under the crosshair while aiming, otherwise
## the nearest breakable tree, rock, plant or structure in front of the knight.
func _find_target(it: Dictionary) -> Dictionary:
	var reach: float = it.get("reach", 1.6) + 1.2
	var tool: String = it.get("tool", "")
	if aiming:
		var mw: Vector3 = main.mouse_world
		var tx := floori(mw.x)
		var tz := floori(mw.z)
		if Vector2(tx + 0.5, tz + 0.5).distance_to(p2()) <= reach + 0.8:
			var o := world.obj_at(tx, tz)
			if o != 0 and o != Data.O_STRUCT:
				return {"kind": "obj", "x": tx, "z": tz}
			var rec: Variant = world.struct_at(tx, tz)
			if rec != null:
				return {"kind": "struct", "rec": rec, "x": tx, "z": tz}
		return {}
	var best := {}
	var bs := 1e9
	var px := floori(position.x)
	var pz := floori(position.z)
	var r := ceili(reach)
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var tx := px + dx
			var tz := pz + dz
			var o := world.obj_at(tx, tz)
			if o == 0:
				continue
			var rel := Vector2(tx + 0.5, tz + 0.5) - p2()
			var d := rel.length()
			if d > reach:
				continue
			var ang := absf(facing.angle_to(rel)) if d > 0.3 else 0.0
			if ang > 1.15:
				continue
			var sc := d + ang * 1.6
			if o == Data.O_STRUCT:
				var rec: Variant = world.struct_at(tx, tz)
				if rec != null:
					sc += 0.4
					if sc < bs:
						bs = sc
						best = {"kind": "struct", "rec": rec, "x": tx, "z": tz}
				continue
			var od: Array = Data.OBJ[o]
			# prefer things this tool can actually break
			if od[4] != tool and od[4] != "any":
				sc += 3.0
			if sc < bs:
				bs = sc
				best = {"kind": "obj", "x": tx, "z": tz}
	return best


func _update_target() -> void:
	var id := Game.selected_id()
	target = {}
	if id != "" and not dead and mount == null and Data.ITEMS[id]["style"] == "tool":
		target = _find_target(Data.ITEMS[id])
	target_box.visible = not target.is_empty()
	if target_box.visible:
		var x: int = target["x"]
		var z: int = target["z"]
		var sz := Vector2(1, 1)
		if target["kind"] == "struct":
			var rec: Dictionary = target["rec"]
			x = rec["x"]
			z = rec["z"]
			var s2: Vector2i = Data.STRUCTS[rec["k"]]["size"]
			sz = Vector2(s2)
		var pulse := 1.0 + 0.06 * sin(Time.get_ticks_msec() / 120.0)
		target_box.scale = Vector3(sz.x * pulse, 1, sz.y * pulse)
		target_box.global_position = Vector3(x + sz.x / 2.0, world.surface_y(x + 0.5, z + 0.5) + 0.06, z + sz.y / 2.0)


func _update_use(dt: float) -> void:
	slash.visible = false
	if use_t < 0:
		weapon.visible = false
		return
	use_t += dt
	var p := clampf(use_t / use_dur, 0.0, 1.0)
	var la := _local_angle(use_aim)
	var it: Dictionary = Data.ITEMS[use_id]
	pivot.position = HAND
	match use_style:
		"swing", "tool":
			var a0 := la + deg_to_rad(110)
			var a1 := la - deg_to_rad(75)
			if swing_dir < 0:
				var tmp := a0
				a0 = a1
				a1 = tmp
			var e := 1.0 - pow(1.0 - p, 2.2)
			var ang := lerpf(a0, a1, e)
			pivot.rotation.z = ang - PI / 4
			if p > 0.08 and p < 0.55 and use_style == "swing":
				slash.visible = true
				slash_root.rotation.z = la
				slash_root.scale = Vector3(1, -swing_dir, 1)
				var col := Color(1, 0.35, 0.35) if use_id == "blood_blade" else Color(1, 0.97, 0.9)
				slash.set_tint(col)
			if p > 0.12 and p < 0.8:
				_melee_hits(it, 1.75)
			if use_style == "tool" and not use_done and p >= 0.45:
				use_done = true
				_tool_hit(it)
		"thrust":
			pivot.rotation.z = la - PI / 4
			var ext := sin(p * PI)
			pivot.position = HAND + Vector3(cos(la), sin(la), 0) * (ext * 1.1 - 0.35)
			if p > 0.15 and p < 0.75:
				_melee_hits(it, 0.5)
		"bow", "staff":
			pivot.rotation.z = la - PI / 4
			var recoil := (1.0 - p) * 0.18 if p < 0.4 else 0.0
			pivot.position = HAND - Vector3(cos(la), sin(la), 0) * recoil
		"consume":
			pivot.rotation.z = PI / 4 * 0.2
			pivot.position = HAND + Vector3(0, 0.6 * sin(p * PI), 0)
		_:
			pass
	if p >= 1.0:
		# auto-swing keeps going while the button is held
		use_t = -1.0
		weapon.visible = false


func _melee_hits(it: Dictionary, arc: float) -> void:
	var reach: float = it.get("reach", 1.6)
	var dmg: float = it["dmg"] * Game.dmg_mult()
	for e in main.hittables():
		if use_hit.has(e) or e.dead:
			continue
		var rel: Vector2 = e.p2() - p2()
		var d := rel.length()
		if d > reach + e.hit_half():
			continue
		if d > 0.7 and absf(rel.angle_to(use_aim)) > arc:
			continue
		use_hit[e] = true
		main.damage(e, dmg, rel.normalized() * it["kb"], self)


func _tool_hit(it: Dictionary) -> void:
	var t := _find_target(it)
	if t.is_empty():
		return
	if t["kind"] == "struct":
		main.hit_struct(t["rec"])
		main.shake(0.06)
		return
	var dmg: float = it["dmg"] * 2.0 * Game.dmg_mult()
	var res := world.hit_object(t["x"], t["z"], dmg, it["tool"], it["power"])
	if res != "" and res != "none":
		_warn(res)
	else:
		main.shake(0.08)


func _update_string() -> void:
	string_mesh.clear_surfaces()
	if yoyo == null or not is_instance_valid(yoyo):
		yoyo = null
		return
	string_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	string_mesh.surface_add_vertex(global_position + Vector3(0, 1.1, 0.1))
	string_mesh.surface_add_vertex(yoyo.global_position + Vector3(0, yoyo.lift + 0.15, 0.05))
	string_mesh.surface_end()


# ---------------------------------------------------------------- damage
func hurt(dmg: float, dir: Vector2) -> void:
	if dead or iframes > 0 or dash_t > 0 or main.god:
		return
	var d := maxf(1.0, dmg - Game.defense() * 0.5)
	if blocking:
		if block_t < PARRY_WINDOW:
			_parry()
			return
		# the bubble stops the hit from any side and shoves attackers away
		iframes = 0.3
		field_hit = 1.0
		main.shake(0.12)
		main.popup_world(global_position + Vector3(0, 2.0, 0), "Blocked", Color(0.7, 0.85, 1))
		main.fx.burst(global_position + Vector3(0, 0.9, 0) - Vector3(dir.x, 0, dir.y) * 1.2, Color(0.6, 0.85, 1.0), 10, 3.0)
		_repel(8.0, 2.6, 0.0)
		return
	hp -= d
	iframes = 0.7
	regen_wait = 6.0
	kb = dir * 7.0
	flash(0.18, Color(1, 0.25, 0.25))
	main.shake(0.3)
	main.popup_world(global_position + Vector3(0, 2.0, 0), str(int(d)), Color(1, 0.35, 0.35))
	main.fx.burst(global_position + Vector3(0, 1.0, 0), Color(0.75, 0.05, 0.08), 10, 3.5)
	if hp <= 0:
		_die()


# Hit in the first moments of the forcefield: no damage, attackers on every side are
# thrown far back and stunned for a second.
func _parry() -> void:
	iframes = 0.5
	field_hit = 1.0
	main.hitstop = 0.09
	main.shake(0.22)
	main.popup_world(global_position + Vector3(0, 2.2, 0), "Parry!", Color(1, 0.9, 0.4))
	main.fx.burst(global_position + Vector3(0, 0.9, 0), Color(1, 0.9, 0.5), 22, 5.0)
	main.fx.ring(global_position, Color(1, 0.85, 0.4))
	_repel(15.0, 3.4, 1.0)


func _die() -> void:
	dead = true
	hp = 0
	respawn_t = 5.0
	dismount()
	body.visible = false
	weapon.visible = false
	main.fx.burst(global_position + Vector3(0, 1.0, 0), Color(0.6, 0.05, 0.08), 40, 6.0)
	main.on_player_died()


func _respawn() -> void:
	dead = false
	max_hp = Game.max_hp()
	hp = max_hp
	mana = Game.max_mana()
	position = Vector3(Game.spawn_point.x, 0, Game.spawn_point.y)
	body.visible = true
	iframes = 2.0
	main.cam_snap()


func on_level_up() -> void:
	max_hp = Game.max_hp()
	hp = max_hp
	mana = Game.max_mana()
	main.fx.burst(global_position + Vector3(0, 1.2, 0), Color(1, 0.85, 0.3), 36, 5.0)
	main.fx.ring(global_position, Color(1, 0.85, 0.3))


func mount_horse(h) -> void:
	mount = h
	h.ridden = true
	position = h.position
	set_shadow_size(1.6)


func dismount() -> void:
	if mount:
		mount.ridden = false
		mount.moving = false
		var side := Data.from_screen(Vector2(0.9 if not flip else -0.9, 0.4))
		mount = null
		if not world.blocked(position.x + side.x, position.z + side.y, radius):
			position += Vector3(side.x, 0, side.y)
		body.position.y = 0
		set_shadow_size(radius * 2.4)
