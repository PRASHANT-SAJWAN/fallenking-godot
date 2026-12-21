class_name Ambience
extends Node3D
## View-only life: cloud shadows sweeping over the land, a few thin cloud wisps below the
## camera, and flocks of birds crossing the sky. None of it collides or can be hit.

const WIND := Vector2(1.6, 0.7)
const SHADOWS := 14
const WISPS := 7

var main
var cloud_tex: ImageTexture
var shadows: Array = []     # MeshInstance3D, shadow-only
var wisps: Array = []       # MeshInstance3D, visible
var flocks: Array = []      # {root, birds[], vel, t}
var flock_t := 1.0
# veil weather: "puffs" (soft fog banks, tinted per veil) plus one grain emitter per kind
var weather := {}            # name -> GPUParticles3D
var puff_mat: StandardMaterial3D
var veil_kind := "mist"
var veil := 0.0


func setup(m) -> void:
	main = m
	cloud_tex = _make_cloud_tex()
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	smat.alpha_scissor_threshold = 0.45
	smat.albedo_texture = cloud_tex
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for k in SHADOWS:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.orientation = PlaneMesh.FACE_Y
		q.size = Vector2(randf_range(26, 46), randf_range(18, 30))
		mi.mesh = q
		mi.material_override = smat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		add_child(mi)
		shadows.append(mi)
		_respawn(mi, 75.0, true, 32.0)
	var wmat := ShaderMaterial.new()
	wmat.shader = load("res://shaders/cloud.gdshader")
	wmat.set_shader_parameter("tex", cloud_tex)
	for k in WISPS:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.orientation = PlaneMesh.FACE_Y
		q.size = Vector2(randf_range(10, 18), randf_range(7, 12))
		mi.mesh = q
		mi.material_override = wmat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		wisps.append(mi)
		_respawn(mi, 45.0, true, randf_range(9.0, 13.0))
	_setup_weather()


# ---------------------------------------------------------------- veil weather
func _soft_tex() -> GradientTexture2D:
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.width = 64
	g.height = 64
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	g.gradient = gr
	return g


func _emitter(amount: int, life: float, ext: Vector3, size: Vector2, mat: Material, cfg: Callable) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 30, 80))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = ext
	pm.gravity = Vector3.ZERO
	cfg.call(pm)
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = size
	q.material = mat
	p.draw_pass_1 = q
	add_child(p)
	return p


func _grain_mat(col: Color, soft: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	if soft:
		m.albedo_texture = _soft_tex()
	m.disable_receive_shadows = true
	return m


func _setup_weather() -> void:
	puff_mat = _grain_mat(Color(1, 1, 1, 0.32), true)
	puff_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	# drifting fog banks, low over the ground
	weather["puffs"] = _emitter(90, 8.0, Vector3(26, 1.6, 26), Vector2(1, 1), puff_mat, func(pm: ParticleProcessMaterial):
		pm.direction = Vector3(WIND.x, 0, WIND.y).normalized()
		pm.spread = 40.0
		pm.initial_velocity_min = 0.4
		pm.initial_velocity_max = 1.4
		pm.scale_min = 6.0
		pm.scale_max = 11.0
		var c := Curve.new()
		c.add_point(Vector2(0, 0.2))
		c.add_point(Vector2(0.3, 1.0))
		c.add_point(Vector2(1, 0.6))
		var ct := CurveTexture.new()
		ct.curve = c
		pm.scale_curve = ct
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 0))
		ramp.add_point(0.25, Color(1, 1, 1, 1))
		ramp.add_point(0.75, Color(1, 1, 1, 1))
		ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
		var gt := GradientTexture1D.new()
		gt.gradient = ramp
		pm.color_ramp = gt)
	# snow-hail: fast slanted streaks and flakes
	weather["snow"] = _emitter(1400, 1.6, Vector3(24, 0.5, 24), Vector2(0.07, 0.07), _grain_mat(Color(0.95, 0.98, 1.0, 0.95), true), func(pm: ParticleProcessMaterial):
		pm.direction = Vector3(0.35, -1, 0.2)
		pm.spread = 8.0
		pm.initial_velocity_min = 10.0
		pm.initial_velocity_max = 16.0
		pm.scale_min = 1.0
		pm.scale_max = 2.6)
	# ash: slow grey flakes with the odd ember, tumbling
	weather["ash"] = _emitter(900, 5.0, Vector3(24, 4, 24), Vector2(0.09, 0.09), _grain_mat(Color(1, 1, 1, 0.9), true), func(pm: ParticleProcessMaterial):
		pm.direction = Vector3(WIND.x, -0.4, WIND.y).normalized()
		pm.spread = 50.0
		pm.initial_velocity_min = 0.5
		pm.initial_velocity_max = 2.0
		pm.gravity = Vector3(0, -0.5, 0)
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 1.5
		pm.scale_min = 0.8
		pm.scale_max = 2.0
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.25, 0.23, 0.23))
		ramp.add_point(0.85, Color(0.45, 0.42, 0.4))
		ramp.set_color(ramp.get_point_count() - 1, Color(1.0, 0.45, 0.12))
		var gt := GradientTexture1D.new()
		gt.gradient = ramp
		pm.color_initial_ramp = gt)
	# sand: grains blown hard and low along the wind
	weather["sand"] = _emitter(1300, 1.4, Vector3(24, 1.5, 24), Vector2(0.06, 0.06), _grain_mat(Color(0.9, 0.76, 0.52, 0.9), true), func(pm: ParticleProcessMaterial):
		pm.direction = Vector3(WIND.x, 0.05, WIND.y).normalized()
		pm.spread = 10.0
		pm.initial_velocity_min = 14.0
		pm.initial_velocity_max = 22.0
		pm.scale_min = 0.8
		pm.scale_max = 2.2)
	# forest: leaves drifting down out of the dense canopy
	weather["forest"] = _emitter(260, 6.0, Vector3(22, 3, 22), Vector2(0.14, 0.1), _grain_mat(Color(1, 1, 1, 0.95), false), func(pm: ParticleProcessMaterial):
		pm.direction = Vector3(WIND.x, -0.6, WIND.y).normalized()
		pm.spread = 45.0
		pm.initial_velocity_min = 0.6
		pm.initial_velocity_max = 1.6
		pm.gravity = Vector3(0, -0.4, 0)
		pm.turbulence_enabled = true
		pm.angle_min = 0.0
		pm.angle_max = 360.0
		pm.angular_velocity_min = -180.0
		pm.angular_velocity_max = 180.0
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.32, 0.52, 0.2))
		ramp.set_color(1, Color(0.62, 0.48, 0.2))
		var gt := GradientTexture1D.new()
		gt.gradient = ramp
		pm.color_initial_ramp = gt)


## Called every frame by main with the knight's veil kind and depth (0..1).
func set_veil(kind: String, v: float) -> void:
	veil_kind = kind
	veil = v


func _weather_tick() -> void:
	if weather.is_empty():
		return
	var p: Vector3 = main.player.position
	var c: Color = Data.VEIL_COL[veil_kind].lerp(Color(0.12, 0.14, 0.22), main.night * 0.7)
	puff_mat.albedo_color = Color(c.r, c.g, c.b, 0.34)
	for k in weather:
		var em: GPUParticles3D = weather[k]
		var on: float = veil if k == "puffs" else (veil if k == veil_kind else 0.0)
		if k == "puffs" and veil_kind == "forest":
			on *= 0.6
		em.emitting = on > 0.03
		em.amount_ratio = clampf(on * 1.15, 0.0, 1.0)
		match k:
			"snow":
				em.global_position = p + Vector3(-WIND.x * 3.0, 14.0, -WIND.y * 3.0)
			"sand":
				em.global_position = p + Vector3(-WIND.x * 6.0, 1.6, -WIND.y * 6.0)
			"ash", "forest":
				em.global_position = p + Vector3(0, 6.0, 0)
			_:
				em.global_position = p + Vector3(-WIND.x * 2.0, 1.8, -WIND.y * 2.0)


func _make_cloud_tex() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.035
	n.fractal_octaves = 4
	var S := 128
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	for y in S:
		for x in S:
			var d := Vector2((x - S / 2.0) / (S / 2.0), (y - S / 2.0) / (S / 2.0)).length()
			var v := (n.get_noise_2d(x, y) * 0.5 + 0.5) * 1.25 - d * 0.85
			var a := clampf((v - 0.12) * 2.6, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## Put a cloud somewhere around the knight: anywhere at start, upwind otherwise.
func _respawn(mi: MeshInstance3D, spread: float, anywhere: bool, h: float) -> void:
	var p: Vector3 = main.player.position
	var off := Vector2(randf_range(-spread, spread), randf_range(-spread, spread))
	if not anywhere:
		off = -WIND.normalized() * spread + Vector2(-WIND.y, WIND.x).normalized() * randf_range(-spread, spread) * 0.8
	mi.position = Vector3(p.x + off.x, h, p.z + off.y)
	mi.rotation.y = randf() * TAU


func tick(dt: float) -> void:
	var p: Vector3 = main.player.position
	var wind := Vector3(WIND.x, 0, WIND.y) * dt
	for mi in shadows:
		mi.position += wind
		if Vector2(mi.position.x - p.x, mi.position.z - p.z).length() > 95.0:
			_respawn(mi, 75.0, false, 32.0)
	for mi in wisps:
		mi.position += wind * 1.3
		if Vector2(mi.position.x - p.x, mi.position.z - p.z).length() > 60.0:
			_respawn(mi, 45.0, false, randf_range(9.0, 13.0))
	# wisps fade away at night so stars-less dark skies stay clean
	var fade: float = 1.0 - main.night * 0.7
	for mi in wisps:
		mi.set_instance_shader_parameter("fade", fade)
	_birds(dt, p)
	_weather_tick()


func _birds(dt: float, p: Vector3) -> void:
	flock_t -= dt
	if flock_t <= 0.0 and flocks.size() < 3 and veil < 0.35:
		flock_t = randf_range(6.0, 12.0)
		_spawn_flock(p)
	for f in flocks.duplicate():
		f["t"] += dt
		var root: Node3D = f["root"]
		root.position += f["vel"] * dt
		var tm: float = f["t"]
		for k in f["birds"].size():
			var b: Card = f["birds"][k]
			var ph: float = tm * 7.0 + k * 1.3
			var sc := b.scale
			b.frame("bird_%d" % (0 if sin(ph) > 0.0 else 1))
			b.scale = sc
			b.position.y = f["offs"][k].y + sin(tm * 1.5 + k) * 0.35
		if Vector2(root.position.x - p.x, root.position.z - p.z).length() > 85.0 and tm > 3.0:
			root.queue_free()
			flocks.erase(f)


func _spawn_flock(p: Vector3) -> void:
	var ang := randf() * TAU
	var start := Vector2(p.x, p.z) + Vector2.from_angle(ang) * 45.0
	var target := Vector2(p.x, p.z) + Vector2(randf_range(-8, 8), randf_range(-8, 8))
	var dir := (target - start).normalized()
	var root := Node3D.new()
	root.position = Vector3(start.x, randf_range(8.0, 12.0), start.y)
	add_child(root)
	var n := randi_range(3, 7)
	var birds: Array = []
	var offs: Array = []
	var side := Vector2(-dir.y, dir.x)
	for k in n:
		var b := Card.new("fx", true)
		root.add_child(b)
		b.frame("bird_0")
		b.scale *= 1.9
		b.set_instance_shader_parameter("billboard", 1.0)
		# loose V formation
		var row := (k + 1) / 2
		var sgn := 1.0 if k % 2 == 0 else -1.0
		var o2 := -dir * row * 1.4 + side * sgn * row * 1.1 + Vector2(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3))
		var o := Vector3(o2.x, randf_range(-0.4, 0.4), o2.y)
		b.position = o
		birds.append(b)
		offs.append(o)
	flocks.append({"root": root, "birds": birds, "offs": offs, "vel": Vector3(dir.x, 0, dir.y) * randf_range(6.0, 8.5), "t": 0.0})
