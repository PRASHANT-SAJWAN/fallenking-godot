extends Node
## Top level: title / loading / play states, camera, lighting and day-night, spawning,
## combat resolution, interaction and structure placement.

enum { TITLE, LOADING, PLAY }
const DAY_LEN := 720.0
const CAM_MIN := 14.0
const CAM_MAX := 52.0
const SAFE_TOWN := 42.0

var state := TITLE
var world: World
var player: Player
var fx: Fx
var ambience: Ambience
var ui
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var root3d: Node3D
var enemies: Array = []
var animals: Array = []
var projs: Array = []
var pickups: Array = []
var mouse_world := Vector3.ZERO
var night := 0.0
var god := false
var shake_amt := 0.0
var hitstop := 0.0
var cam_pos := Vector3.ZERO
var cam_dist := 52.0
var cam_dist_target := 52.0
var aim_target: Variant = null    # creature whose hit box is under the crosshair
var cam_yaw_target := 0.0
var crosshair := Vector2.ZERO     # screen position of the aim crosshair (mouse is captured in play)
const LOOK_SENS := 0.0045
const PLACE_RANGE := 7.0
const GHOST_H := {"workbench": 0.9, "furnace": 1.5, "anvil": 0.8, "campfire": 0.5, "chest": 0.9, "torch": 1.3, "wood_wall": 1.6, "fence": 1.0, "hut": 2.6, "cottage": 3.2, "tower": 4.4, "waystone": 2.0}
var range_ring: MeshInstance3D
var place_ok_now := false
var ghost_edge: MeshInstance3D
var spawn_t := 0.0
var veil := 0.0                  # smoothed: 1 deep in a border veil, 0 inside a region
var veil_kind := "mist"
var cur_biome := -1
var biome_t := 0.0
var boss_e = null                # the boss currently awake, if any
var arena := false               # boss playtest arena (never saved)
var arena_t := 0.0
var veil_wall: MeshInstance3D
var veil_mat: ShaderMaterial
var veil_region := -1
var veil_region_t := 0.0
var veil_col := Color(0.8, 0.82, 0.86)
var autosave_t := 0.0
var gen_thread: Thread
var gen: WorldGen
var save_data := {}
var struct_hp := {}
var ghost: MeshInstance3D
var ghost_ok_mat: StandardMaterial3D
var ghost_bad_mat: StandardMaterial3D
var interact_target := {}
var _args := {}
var _test_t := 0.0


func _ready() -> void:
	Game.main = self
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_build_scene()
	ui = load("res://scripts/ui.gd").new()
	add_child(ui)
	ui.setup(self)
	Game.toast.connect(func(t, c): ui.message(t, c))
	if _args.has("continue"):
		continue_game()
	elif _args.has("arena"):
		start_arena()
	elif _args.has("autostart"):
		start_new(int(_args.get("seed", "1234")))


func _build_scene() -> void:
	root3d = Node3D.new()
	root3d.name = "World3D"
	add_child(root3d)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.1, 0.16)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.8)
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.35
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.62, 0.72, 0.86)
	env.fog_depth_begin = 55.0
	env.fog_depth_end = 95.0
	env.fog_density = 1.0
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_blur = 0.6
	sun.rotation_degrees = Vector3(-55, -35, 0)
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 30.0
	cam.near = 1.0
	cam.far = 160.0
	cam.rotation_degrees.x = -Data.PITCH
	RenderingServer.global_shader_parameter_set("card_stretch", Data.SV)
	var attr := CameraAttributesPractical.new()
	attr.dof_blur_far_enabled = true
	attr.dof_blur_far_transition = 12.0
	attr.dof_blur_near_enabled = true
	attr.dof_blur_near_transition = 6.0
	attr.dof_blur_amount = 0.045
	cam.attributes = attr
	cam.position = Vector3(512, 20, 530)
	add_child(cam)
	cam.make_current()
	ghost = MeshInstance3D.new()
	ghost.mesh = BoxMesh.new()
	ghost_ok_mat = StandardMaterial3D.new()
	ghost_ok_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost_ok_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_ok_mat.albedo_color = Color(0.4, 1.0, 0.5, 0.25)
	ghost_bad_mat = ghost_ok_mat.duplicate()
	ghost_bad_mat.albedo_color = Color(1.0, 0.3, 0.3, 0.25)
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.visible = false
	add_child(ghost)
	ghost_edge = MeshInstance3D.new()
	var eq := QuadMesh.new()
	eq.orientation = PlaneMesh.FACE_Y
	ghost_edge.mesh = eq
	var ei := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			if x == 0 or y == 0 or x == 15 or y == 15:
				ei.set_pixel(x, y, Color(1, 1, 1, 0.95))
			else:
				ei.set_pixel(x, y, Color(1, 1, 1, 0.18))
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	em.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	em.albedo_texture = ImageTexture.create_from_image(ei)
	em.uv1_triplanar = true
	em.uv1_world_triplanar = true
	em.uv1_scale = Vector3(1, 1, 1)
	em.vertex_color_use_as_albedo = false
	ghost_edge.material_override = em
	ghost_edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost_edge.visible = false
	add_child(ghost_edge)
	range_ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = PLACE_RANGE - 0.08
	tor.outer_radius = PLACE_RANGE + 0.08
	tor.rings = 96
	range_ring.mesh = tor
	range_ring.scale = Vector3(1, 0.05, 1)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(1, 1, 1, 0.35)
	range_ring.material_override = rm
	range_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	range_ring.visible = false
	add_child(range_ring)


# ---------------------------------------------------------------- game flow
## Boss playtest: an endless open desert in a standing sandstorm, the Dune Devourer
## waiting under the sand, and a fighting kit. Nothing here is saved.
func start_arena() -> void:
	_teardown()
	save_data = {}
	arena = true
	arena_t = 2.0
	gen = WorldGen.new()
	state = LOADING
	gen_thread = Thread.new()
	gen_thread.start(gen.generate_arena.bind(1))
	ui.show_loading()


func start_new(seed_v: int) -> void:
	_teardown()
	save_data = {}
	arena = false
	gen = WorldGen.new()
	state = LOADING
	gen_thread = Thread.new()
	gen_thread.start(gen.generate.bind(seed_v))
	ui.show_loading()


func continue_game() -> void:
	arena = false
	_teardown()
	save_data = Game.load_save()
	if save_data.is_empty():
		ui.message("Save could not be read", Color(1, 0.5, 0.5))
		return
	gen = WorldGen.new()
	state = LOADING
	gen_thread = Thread.new()
	gen_thread.start(gen.load_from.bind(save_data))
	ui.show_loading()


func _begin() -> void:
	gen_thread.wait_to_finish()
	world = World.new()
	world.name = "World"
	root3d.add_child(world)
	world.setup(gen, self)
	_setup_veil_wall()
	fx = Fx.new()
	root3d.add_child(fx)
	player = Player.new()
	root3d.add_child(player)
	player.setup(self)
	ambience = Ambience.new()
	root3d.add_child(ambience)
	if save_data.is_empty():
		Game.reset()
		Game.spawn_point = Vector2(gen.spawn.x + 0.5, gen.spawn.y + 0.5)
		player.position = Vector3(Game.spawn_point.x, 0, Game.spawn_point.y)
	else:
		Game.apply_save(save_data)
		var p: Array = save_data["player"]
		player.position = Vector3(p[0], 0, p[1])
		player.max_hp = Game.max_hp()
		player.hp = p[2]
		player.mana = p[3]
		for h in save_data.get("horses", []):
			var a := _spawn_animal("horse", Vector2(h[0], h[1]))
			a.tamed = true
	world.update_stream(player.position, 100000.0)
	cam_snap()
	ambience.setup(self)
	state = PLAY
	for k in (0 if arena else 8):
		_spawn_creature(false)
	if arena:
		_debug_kit()
		Game.level = maxi(Game.level, 8)
		player.max_hp = Game.max_hp()
		player.hp = player.max_hp
	ui.on_game_start()
	if not save_data.is_empty():
		ui.message("Welcome back. Day %d." % Game.day, Color(0.9, 0.9, 1))
	else:
		ui.message("Welcome to the realm. Press I for your pack and crafting, M for the map.", Color(1, 0.9, 0.6))
	_apply_test_args()


func _teardown() -> void:
	for c in root3d.get_children():
		c.queue_free()
	enemies.clear()
	animals.clear()
	projs.clear()
	pickups.clear()
	struct_hp.clear()
	world = null
	player = null


func quit_to_title() -> void:
	Game.save_game()
	_teardown()
	state = TITLE
	ui.show_title()


# ---------------------------------------------------------------- loop
func _process(dt: float) -> void:
	if state == LOADING:
		ui.set_loading(gen.status, gen.progress)
		if not gen_thread.is_alive():
			_begin()
		return
	if state == TITLE and _args.has("shot"):
		_test_t += dt
		if _test_t > 1.0:
			get_viewport().get_texture().get_image().save_png(_args["shot"])
			get_tree().quit()
	_update_mouse_mode()
	if state != PLAY or world == null:
		return
	_test_tick(dt)
	if ui.is_paused():
		return
	Game.time += dt / DAY_LEN
	if Game.time >= 1.0:
		Game.time -= 1.0
		Game.day += 1
	_update_veil(dt)
	_lighting()
	_update_mouse()
	world.update_stream(player.position)
	world.tick(dt)
	var sdt := dt
	if hitstop > 0:
		hitstop -= dt
		sdt = dt * 0.08
	player.tick(sdt)
	for e in enemies.duplicate():
		if is_instance_valid(e) and not e.dead:
			e.tick(sdt)
	for a in animals.duplicate():
		if is_instance_valid(a):
			a.tick(sdt)
	for p in projs.duplicate():
		if is_instance_valid(p):
			p.tick(sdt)
	for k in pickups.duplicate():
		if is_instance_valid(k):
			k.tick(sdt)
	_spawner(dt)
	ambience.tick(dt)
	_camera(dt)
	_update_reveal()
	_ambient_anim(dt)
	_placement_preview()
	interact_target = _find_interact()
	autosave_t += dt
	if autosave_t > 120.0 and not arena:
		autosave_t = 0
		Game.save_game()


## In play the pointer is captured and the mouse turns the camera. It comes back on the
## title, pause, inventory, map and skill screens. While aiming it drives the crosshair.
func _update_mouse_mode() -> void:
	var free: bool = state != PLAY or ui.any_panel_open() or ui.is_paused() or not DisplayServer.window_is_focused() or placing()
	var want := Input.MOUSE_MODE_VISIBLE if free else Input.MOUSE_MODE_CAPTURED
	if Input.mouse_mode != want:
		Input.mouse_mode = want
		if want == Input.MOUSE_MODE_VISIBLE:
			Input.warp_mouse(get_viewport().get_visible_rect().size / 2)


func mouse_captured() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _update_mouse() -> void:
	var mp := crosshair if mouse_captured() else get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(mp)
	var n := cam.project_ray_normal(mp)
	if absf(n.y) > 0.001:
		var t := -o.y / n.y
		mouse_world = o + n * t
	# a creature's 3D hit box under the crosshair wins over the ground behind it
	aim_target = null
	if player and player.aiming:
		var best := 1e9
		for e in hittables():
			if e.dead or e.p2().distance_to(player.p2()) > 30.0:
				continue
			var hit: Variant = e.hit_aabb().grow(0.05).intersects_ray(o, n)
			if hit != null:
				var dd: float = (hit as Vector3).distance_to(o)
				if dd < best:
					best = dd
					aim_target = e
		if aim_target != null:
			mouse_world = Vector3(aim_target.position.x, 0, aim_target.position.z)


func _camera(dt: float) -> void:
	Data.cam_yaw = lerp_angle(Data.cam_yaw, cam_yaw_target, minf(1.0, dt * 8.0))
	cam_dist = lerpf(cam_dist, cam_dist_target, minf(1.0, dt * 8.0))
	var ahead := Vector2.ZERO
	if player.aiming:
		ahead = (Vector2(mouse_world.x, mouse_world.z) - player.p2()).limit_length(8.0) * 0.3
	else:
		ahead = player.facing * (1.2 if player.moving else 0.4)
	var target := player.position + Vector3(ahead.x, 0.8, ahead.y)
	cam_pos = cam_pos.lerp(target, minf(1.0, dt * 5.0))
	var pr := deg_to_rad(Data.pitch)
	Data.SV = 1.0 / cos(pr)
	RenderingServer.global_shader_parameter_set("card_stretch", Data.SV)
	var off := Vector3(sin(Data.cam_yaw) * cos(pr), sin(pr), cos(Data.cam_yaw) * cos(pr)) * cam_dist
	var sh := Vector3.ZERO
	if shake_amt > 0:
		shake_amt = maxf(0.0, shake_amt - dt * 1.6)
		var a := shake_amt * shake_amt
		sh = (cam.global_basis.x * randf_range(-1, 1) + cam.global_basis.y * randf_range(-1, 1)) * a * 0.8
	cam.position = cam_pos + off + sh
	# never dip into a hill when the camera is low
	var ground := world.surface_y(cam.position.x, cam.position.z) + 1.5
	if cam.position.y < ground:
		cam.position.y = ground
	cam.rotation = Vector3(-pr, Data.cam_yaw, 0)
	var attr := cam.attributes as CameraAttributesPractical
	attr.dof_blur_far_distance = cam_dist + 10.0 + cam_dist * 0.25
	attr.dof_blur_near_distance = cam_dist * 0.55
	# veils between regions close the view in around the knight
	env.fog_depth_begin = lerpf(cam_dist + 30.0, cam_dist * 0.62, veil)
	env.fog_depth_end = lerpf(cam_dist + 75.0, cam_dist + 16.0, veil)
	if arena:
		# standing sandstorm: about 40% of the usual view distance
		env.fog_depth_begin = cam_dist - 8.0
		env.fog_depth_end = cam_dist + 20.0


## See-through circles (shaders/reveal.gdshaderinc): one always around the knight, and
## one around the crosshair while aiming, if nothing solid stands between knight and aim.
func _update_reveal() -> void:
	var vs := get_viewport().get_visible_rect().size
	RenderingServer.global_shader_parameter_set("reveal_aspect", vs.x / vs.y)
	var inv := cam.global_transform.affine_inverse()
	var a := Vector4.ZERO
	if not player.dead:
		var c := player.global_position + Vector3(0, 1.0, 0)
		a = _reveal_circle(c, 2.3, vs, inv)
	RenderingServer.global_shader_parameter_set("reveal_a", a)
	var b := Vector4.ZERO
	if player.aiming and not player.dead:
		var tgt := mouse_world
		var h := 0.6
		if aim_target != null:
			tgt = aim_target.global_position
			h = aim_target.hit_height() * 0.5
		if _shot_clear(player.p2(), Vector2(tgt.x, tgt.z)):
			b = _reveal_circle(Vector3(tgt.x, world.surface_y(tgt.x, tgt.z) + h, tgt.z), 1.5, vs, inv)
	RenderingServer.global_shader_parameter_set("reveal_b", b)


func _reveal_circle(p: Vector3, metres: float, vs: Vector2, inv: Transform3D) -> Vector4:
	var sp := cam.unproject_position(p)
	var edge := cam.unproject_position(p + cam.global_basis.x * metres)
	var depth := -(inv * p).z - 0.8
	return Vector4(sp.x / vs.x, sp.y / vs.y, sp.distance_to(edge) / vs.y, depth)


## True when a shot from a to b would not run into a tree, rock, wall or cliff.
func _shot_clear(a: Vector2, b: Vector2) -> bool:
	var d := a.distance_to(b)
	var steps := int(d / 0.35)
	for i in range(2, steps):
		var p := a.lerp(b, float(i) / steps)
		if world.blocked(p.x, p.y, 0.05):
			return false
	return true


func cam_snap() -> void:
	cam_pos = player.position + Vector3(0, 0.8, 0)


func shake(a: float) -> void:
	shake_amt = minf(1.0, maxf(shake_amt, a))


func sfx_recoil(a: float) -> void:
	shake(a)


func _lighting() -> void:
	var t := Game.time
	var sun_h := sin((t - 0.25) * TAU)
	night = clampf(0.3 - sun_h * 2.2, 0.0, 1.0)
	var dayf := 1.0 - night
	var golden := clampf(1.0 - absf(sun_h) * 3.0, 0.0, 1.0) * dayf
	var day_col := Color(1.0, 0.95, 0.86).lerp(Color(1.0, 0.68, 0.42), golden)
	sun.light_color = day_col.lerp(Color(0.55, 0.65, 1.0), night)
	sun.light_energy = lerpf(0.22, 1.45, dayf)
	sun.rotation_degrees = Vector3(-lerpf(32.0, 62.0, clampf(sun_h, 0.0, 1.0)), lerpf(-70.0, 70.0, fposmod(t + 0.25, 0.5) * 2.0), 0)
	env.ambient_light_color = Color(0.72, 0.74, 0.82).lerp(Color(0.28, 0.34, 0.62), night).lerp(Color(0.9, 0.72, 0.6), golden * 0.4)
	env.ambient_light_energy = lerpf(0.35, 0.7, dayf)
	env.fog_light_color = Color(0.62, 0.72, 0.86).lerp(Color(0.07, 0.09, 0.17), night).lerp(Color(0.95, 0.72, 0.55), golden * 0.5)
	var vc: Color = Data.VEIL_COL[veil_kind]
	vc = vc.lerp(Color(0.07, 0.09, 0.17), night * 0.8)
	env.fog_light_color = env.fog_light_color.lerp(vc, veil * 0.9)
	env.background_color = env.fog_light_color
	Data.window_mat.set_shader_parameter("emission_energy", night * 4.0)


func _ambient_anim(dt: float) -> void:
	var tm := Time.get_ticks_msec() / 1000.0
	for n in get_tree().get_nodes_in_group("spin"):
		n.rotation.y += dt * 1.6
		n.position.y = 2.0 + sin(tm * 2.0) * 0.12
	for n in get_tree().get_nodes_in_group("firelight"):
		if not n.has_meta("base"):
			n.set_meta("base", n.light_energy)
		n.light_energy = n.get_meta("base") * (0.85 + 0.15 * sin(tm * 13.0 + n.position.x) + randf() * 0.08)
	for n in get_tree().get_nodes_in_group("flicker"):
		n.scale.y = (14.0 / 16.0) * (0.9 + 0.12 * sin(tm * 17.0 + n.global_position.x * 3.0))


# ---------------------------------------------------------------- spawning
func _spawner(dt: float) -> void:
	spawn_t -= dt
	if spawn_t > 0:
		return
	spawn_t = 0.8
	if arena:
		_arena_tick()
		return
	_boss_check()
	var cap := 5 + int(night * 9)
	if enemies.size() < cap:
		_spawn_creature(true)
	if animals.size() < 12:
		_spawn_creature(false)


func _near_town(p: Vector2, r: float) -> bool:
	for t in gen.towns:
		if Vector2(t["x"], t["z"]).distance_to(p) < r:
			return true
	return false


func _spawn_creature(hostile: bool) -> void:
	for attempt in 6:
		var a := randf() * TAU
		var dist := randf_range(19.0, 30.0)
		var p := player.p2() + Vector2(cos(a), sin(a)) * dist
		var tx := floori(p.x)
		var tz := floori(p.y)
		if not world.walkable_tile(tx, tz):
			continue
		var ter := world.ter_at(tx, tz)
		if ter in [Data.T_SHALLOW, Data.T_BRIDGE, Data.T_COBBLE]:
			continue
		# the veils between regions are nearly empty of life
		if randf() < world.veil_at(p.x, p.y) * 1.25:
			continue
		var b := world.biome_at(p.x, p.y)
		if b == Data.B_OCEAN:
			continue
		var bd: Dictionary = Data.BIOMES[b]
		if hostile:
			if _near_town(p, SAFE_TOWN) or _near_lair(p, 22.0):
				continue
			var type := Data.pick_weighted(bd["night"] if night > 0.5 else bd["day"])
			if type == "":
				continue
			var lvl := randi_range(bd["lv"][0], bd["lv"][1])
			var e := Enemy.new()
			root3d.add_child(e)
			e.position = Vector3(tx + 0.5, 0, tz + 0.5)
			e.setup(self, type, lvl)
			enemies.append(e)
		else:
			var type := Data.pick_weighted(bd["animals"]) if ter != Data.T_SWAMP or randf() < 0.5 else ""
			if type == "":
				continue
			_spawn_animal(type, Vector2(tx + 0.5, tz + 0.5))
		return


func _near_lair(p: Vector2, r: float) -> bool:
	for lr in gen.lairs:
		if Vector2(lr["x"], lr["z"]).distance_to(p) < r:
			return true
	return false


func _arena_tick() -> void:
	if boss_e != null and (not is_instance_valid(boss_e) or boss_e.dead):
		boss_e = null
		arena_t = 8.0
		ui.message("A new Dune Devourer will rise in 8 seconds...", Color(1, 0.8, 0.5))
	if boss_e == null:
		arena_t -= 0.8
		if arena_t <= 0.0:
			var w := Sandworm.new()
			root3d.add_child(w)
			var at := player.p2() + Vector2.from_angle(randf() * TAU) * 22.0
			w.setup_worm(self, at)
			w.home = Vector2(gen.spawn)
			w.set_meta("lair", -1)
			enemies.append(w)
			boss_e = w
			ui.region_banner("Dune Devourer", "Boss playtest  ·  RMB forcefield  ·  watch the ground")


## Wake a region's boss when the knight comes near its lair (until it has been slain).
func _boss_check() -> void:
	if boss_e != null and (not is_instance_valid(boss_e) or boss_e.dead):
		boss_e = null
	if boss_e != null:
		return
	for lr in gen.lairs:
		if Game.bosses.has("%d" % lr["b"]):
			continue
		var c := Vector2(lr["x"] + 0.5, lr["z"] + 0.5)
		if player.p2().distance_to(c) > 40.0:
			continue
		var def: Dictionary = Data.BIOMES[lr["b"]]["boss"]
		var bd: Dictionary = Data.BIOMES[lr["b"]]
		var e := Enemy.new()
		root3d.add_child(e)
		e.position = Vector3(c.x, 0, c.y)
		e.setup(self, def["base"], bd["lv"][1] + 1)
		e.make_boss(def, c)
		e.set_meta("lair", lr["b"])
		enemies.append(e)
		boss_e = e
		ui.message("%s stirs in %s..." % [def["name"], lr["name"]], Color(1, 0.55, 0.4))
		return


func _setup_veil_wall() -> void:
	if veil_wall != null:
		veil_wall.queue_free()
	veil_mat = ShaderMaterial.new()
	veil_mat.shader = load("res://shaders/veil_wall.gdshader")
	var tex := ImageTexture.create_from_image(gen.veil_image())
	veil_mat.set_shader_parameter("veil_n", tex)
	veil_mat.set_shader_parameter("veil_l", tex)
	veil_mat.set_shader_parameter("world_size", Vector2(Data.W, Data.H))
	veil_mat.set_shader_parameter("band", gen.BAND)
	var nt := NoiseTexture2D.new()
	nt.seamless = true
	nt.width = 256
	nt.height = 256
	var fn := FastNoiseLite.new()
	fn.frequency = 0.012
	nt.noise = fn
	veil_mat.set_shader_parameter("wisp", nt)
	veil_wall = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	veil_wall.mesh = q
	veil_wall.material_override = veil_mat
	veil_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil_wall.extra_cull_margin = 16384.0
	veil_wall.sorting_offset = 1000.0
	cam.add_child(veil_wall)
	veil_wall.position = Vector3(0, 0, -1)


## Smoothly track how deep the knight is in a border veil and which region it belongs
## to; announce a new region once the knight is properly inside it.
func _update_veil(dt: float) -> void:
	var p := player.p2()
	var v := world.veil_at(p.x, p.y)
	veil = lerpf(veil, v, minf(1.0, dt * 2.5))
	var b := world.biome_at(p.x, p.y)
	if b != Data.B_OCEAN:
		veil_kind = Data.BIOMES[b]["veil"]
	if arena:
		# a standing sandstorm: roughly 40% visibility
		veil = lerpf(veil, 0.62, minf(1.0, dt * 2.0))
		veil_kind = "sand"
	ambience.set_veil(veil_kind, veil)
	# the veil wall hides every region but the knight's own; it swaps once the knight
	# has properly crossed (a short hold stops flicker right on the line)
	var vr := gen.veil_biome_at(p.x, p.y)
	if veil_region == -1:
		veil_region = vr
	if vr != veil_region:
		veil_region_t += dt
		if veil_region_t > 0.35:
			veil_region = vr
			veil_region_t = 0.0
	else:
		veil_region_t = 0.0
	var vk: String = Data.BIOMES[veil_region]["veil"]
	var target: Color = Data.VEIL_COL[vk].lerp(Color(0.07, 0.09, 0.17), night * 0.8)
	veil_col = veil_col.lerp(target, minf(1.0, dt * 3.0))
	veil_mat.set_shader_parameter("region", veil_region)
	veil_mat.set_shader_parameter("color", veil_col)
	veil_mat.set_shader_parameter("player", p)
	if b != cur_biome and b != Data.B_OCEAN:
		biome_t += dt
		if biome_t > 0.6:
			var first := cur_biome == -1
			cur_biome = b
			biome_t = 0.0
			var bd: Dictionary = Data.BIOMES[b]
			if not first:
				ui.region_banner(bd["name"], "Level %d-%d" % [bd["lv"][0], bd["lv"][1]])
	else:
		biome_t = 0.0


func _enemy_for(ter: int) -> String:
	var n := night > 0.5
	var r := randf()
	match ter:
		Data.T_GRASS, Data.T_PATH, Data.T_FARM:
			if n:
				return "zombie" if r < 0.55 else ("slime_blue" if r < 0.8 else "bat")
			return "slime_green" if r < 0.85 else "slime_blue"
		Data.T_FOREST:
			if n:
				return "zombie" if r < 0.4 else ("wolf" if r < 0.8 else "bat")
			return "slime_green" if r < 0.65 else "wolf"
		Data.T_SNOW, Data.T_ICE:
			if n and r < 0.4:
				return "skeleton"
			return "slime_ice" if r < 0.6 else "wolf"
		Data.T_DESERT, Data.T_SAND:
			if n or r < 0.25:
				return "skeleton" if r < 0.5 else "slime_sand"
			return "slime_sand"
		Data.T_SWAMP:
			return "slime_purple" if r < 0.6 else ("bat" if r < 0.85 else "zombie")
		Data.T_ASH:
			return "slime_lava" if r < 0.5 else ("bat" if r < 0.75 else "skeleton")
	return ""


func _animal_for(ter: int) -> String:
	var r := randf()
	match ter:
		Data.T_GRASS, Data.T_FARM, Data.T_PATH:
			return ["cow", "sheep", "pig", "chicken", "chicken", "horse"][int(r * 6)]
		Data.T_FOREST:
			return "pig" if r < 0.5 else ("chicken" if r < 0.8 else "horse")
		Data.T_SNOW:
			return "sheep" if r < 0.5 else ""
		Data.T_DESERT:
			return "horse" if r < 0.25 else ""
	return ""


func _spawn_animal(type: String, p: Vector2) -> Animal:
	var an := Animal.new()
	root3d.add_child(an)
	an.position = Vector3(p.x, 0, p.y)
	an.setup(self, type)
	animals.append(an)
	return an


func despawn(e) -> void:
	enemies.erase(e)
	animals.erase(e)
	e.queue_free()


# ---------------------------------------------------------------- combat
func hittables() -> Array:
	var out := enemies.duplicate()
	for a in animals:
		if not a.ridden:
			out.append(a)
	return out


func damage(e, dmg: float, kbv: Vector2, _src) -> void:
	if e.dead:
		return
	var crit := randf() < 0.06
	var d := maxf(1.0, dmg * randf_range(0.9, 1.1) * (2.0 if crit else 1.0))
	e.hp -= d
	e.kb = kbv
	e.flash(0.1)
	e.hp_bar_t = 3.0
	e.on_hurt()
	popup_world(e.global_position + Vector3(0, 1.5 + e.lift, 0), str(int(d)) + ("!" if crit else ""), Color(1, 0.55, 0.2) if crit else Color(1, 1, 1))
	var col: Color = e.d.get("col", Color(0.7, 0.1, 0.1)) if e is Enemy else Color(0.7, 0.1, 0.1)
	fx.burst(e.global_position + Vector3(0, 0.5 + e.lift, 0), col, 7, 3.5)
	hitstop = maxf(hitstop, 0.06 if crit else 0.035)
	shake(0.12 if crit else 0.07)
	if e.hp <= 0:
		_kill(e)


func _kill(e) -> void:
	e.dead = true
	var drops: Array = e.d["drops"]
	for dr in drops:
		if randf() <= dr[3]:
			var n := randi_range(dr[1], dr[2])
			if n > 0:
				drop_item(dr[0], n, e.global_position + Vector3(0, 0.5, 0))
	var xp: int = e.xp if e is Enemy else e.d["xp"]
	Game.add_xp(xp)
	popup_world(e.global_position + Vector3(0, 2.2, 0), "+%d xp" % xp, Color(0.7, 1, 0.5))
	if e is Enemy:
		Game.kills += 1
		if e.boss:
			Game.bosses["%d" % int(e.get_meta("lair", 0))] = true
			for dr in e.boss_def["drops"]:
				if randf() <= dr[3]:
					drop_item(dr[0], randi_range(dr[1], dr[2]), e.global_position + Vector3(randf() - 0.5, 0.5, randf() - 0.5))
			ui.region_banner("%s defeated" % e.boss_name, "The region grows quieter")
			shake(0.5)
			fx.ring(e.global_position, Color(1, 0.85, 0.4))
	var col: Color = e.d.get("col", Color(0.7, 0.1, 0.1)) if e is Enemy else Color(0.75, 0.12, 0.12)
	fx.burst(e.global_position + Vector3(0, 0.6 + e.lift, 0), col, 26, 5.0)
	if e is Animal and e.tamed and player.mount == e:
		player.dismount()
	enemies.erase(e)
	animals.erase(e)
	e.queue_free()


func drop_item(id: String, n: int, pos: Vector3) -> void:
	var p := Pickup.new()
	root3d.add_child(p)
	p.setup(self, id, n, pos)
	pickups.append(p)


func spawn_proj(kind: String, pos: Vector2, dir: Vector2, dmg: float, kbk: float, spd: float, opts := {}) -> Projectile:
	var p := Projectile.new()
	root3d.add_child(p)
	p.setup(self, kind, pos, dir, dmg, kbk, spd, opts)
	projs.append(p)
	return p


func popup_world(pos: Vector3, text: String, col: Color) -> void:
	ui.add_popup(pos, text, col)


func popup_text(text: String, col: Color) -> void:
	if player:
		ui.add_popup(player.global_position + Vector3(0, 2.4, 0), text, col)


func on_player_died() -> void:
	ui.message("You were slain. Respawning at your spawn point...", Color(1, 0.4, 0.4))


# ---------------------------------------------------------------- interaction
func _find_interact() -> Dictionary:
	if player.dead:
		return {}
	if player.mount:
		return {"kind": "dismount", "text": "Dismount"}
	var best := {}
	var bd := 2.6
	for a in animals:
		var dd: float = a.p2().distance_to(player.p2())
		if dd < bd and a.prompt() != "":
			bd = dd
			best = {"kind": "animal", "ref": a, "text": a.prompt()}
	for rec in world.structs_near(player.p2(), 2.4):
		var k: String = rec["k"]
		var text := ""
		match k:
			"chest": text = "Open chest"
			"hut", "cottage": text = "Rest (set spawn%s)" % (", sleep till dawn" if night > 0.5 else "")
			"waystone": text = "Waystone"
			"campfire", "workbench", "anvil", "furnace": text = "Craft (%s)" % Data.STRUCTS[k]["name"]
		if text != "" and best.is_empty():
			best = {"kind": k, "ref": rec, "text": text}
	if best.is_empty():
		for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var tx: int = floori(player.position.x) + d.x
			var tz: int = floori(player.position.z) + d.y
			var o := world.obj_at(tx, tz)
			if o == 20 or o == 28:
				best = {"kind": "harvest", "ref": Vector2i(tx, tz), "text": "Pick " + ("berries" if o == 20 else "mushrooms")}
				break
	return best


func interact() -> void:
	var t := interact_target
	if t.is_empty():
		return
	match t["kind"]:
		"dismount":
			player.dismount()
		"animal":
			var msg: String = t["ref"].interact(player)
			if msg != "":
				popup_text(msg, Color(1, 0.9, 0.7))
		"chest":
			var rec: Dictionary = t["ref"]
			var key := "%d,%d" % [rec["x"], rec["z"]]
			if not Game.chests.has(key):
				var box := []
				box.resize(Game.CHEST_SIZE)
				Game.chests[key] = box
			Game.open_chest = key
			ui.open_inventory(true)
		"hut", "cottage":
			Game.spawn_point = player.p2()
			if night > 0.5:
				Game.time = 0.26
				Game.day += 1
				player.hp = player.max_hp
				ui.message("You sleep until dawn. Spawn point set.", Color(0.8, 0.85, 1))
			else:
				ui.message("Spawn point set.", Color(0.8, 0.85, 1))
		"waystone":
			ui.message("Waystones are marked on the map (M). Fast travel between them comes later.", Color(0.6, 0.8, 1))
		"campfire", "workbench", "anvil", "furnace":
			ui.open_inventory(false)
		"harvest":
			var c: Vector2i = t["ref"]
			world.hit_object(c.x, c.y, 99, "any", 0)


## Holding a placeable item: the pointer shows and the build preview follows it.
func placing() -> bool:
	return state == PLAY and player != null and not player.dead and _placement_kind() != ""


func _placement_kind() -> String:
	var id := Game.selected_id()
	if id == "" or Data.ITEMS[id]["style"] != "place" or ui.any_panel_open():
		return ""
	return Data.ITEMS[id]["place"]


func _place_origin(k: String) -> Vector2i:
	var sz: Vector2i = Data.STRUCTS[k]["size"]
	var c := Vector2(mouse_world.x, mouse_world.z)
	if mouse_captured() and not player.aiming:
		c = player.p2() + player.facing * (maxf(sz.x, sz.y) / 2.0 + 1.0)
	# keep the footprint inside the build range, sliding it along the pointer's direction
	var rel := c - player.p2()
	var lim := PLACE_RANGE - maxf(sz.x, sz.y) / 2.0
	if rel.length() > lim:
		c = player.p2() + rel.normalized() * lim
	return Vector2i(floori(c.x - (sz.x - 1) / 2.0), floori(c.y - (sz.y - 1) / 2.0))


func _place_ok(k: String, o: Vector2i) -> bool:
	var sz: Vector2i = Data.STRUCTS[k]["size"]
	var c := Vector2(o.x + sz.x / 2.0, o.y + sz.y / 2.0)
	if c.distance_to(player.p2()) > PLACE_RANGE:
		return false
	var pr := Rect2(o.x - player.radius, o.y - player.radius, sz.x + player.radius * 2, sz.y + player.radius * 2)
	if pr.has_point(player.p2()):
		return false
	return world.can_place(k, o.x, o.y)


func _placement_preview() -> void:
	var k := _placement_kind()
	if k == "" or not placing():
		ghost.visible = false
		ghost_edge.visible = false
		range_ring.visible = false
		return
	var sz: Vector2i = Data.STRUCTS[k]["size"]
	var o := _place_origin(k)
	var ok := _place_ok(k, o)
	place_ok_now = ok
	var gy := world.surface_y(o.x + sz.x / 2.0, o.y + sz.y / 2.0)
	var h: float = GHOST_H.get(k, 1.0)
	# a see-through block the size of the building, plus its tile footprint on the ground
	ghost.visible = true
	(ghost.mesh as BoxMesh).size = Vector3(sz.x - 0.04, h, sz.y - 0.04)
	ghost.position = Vector3(o.x + sz.x / 2.0, gy + h / 2.0, o.y + sz.y / 2.0)
	ghost.material_override = ghost_ok_mat if ok else ghost_bad_mat
	ghost_edge.visible = true
	(ghost_edge.mesh as QuadMesh).size = Vector2(sz.x, sz.y)
	ghost_edge.position = Vector3(o.x + sz.x / 2.0, gy + 0.05, o.y + sz.y / 2.0)
	(ghost_edge.material_override as StandardMaterial3D).albedo_color = Color(0.5, 1, 0.6) if ok else Color(1, 0.4, 0.4)
	range_ring.visible = true
	range_ring.position = player.position + Vector3(0, 0.06, 0)


func try_place(id: String) -> void:
	var k: String = Data.ITEMS[id]["place"]
	var o := _place_origin(k)
	if not _place_ok(k, o):
		popup_text("Can't build there", Color(1, 0.6, 0.5))
		return
	world.place_struct(k, o.x, o.y)
	Game.consume_selected()
	var sz: Vector2i = Data.STRUCTS[k]["size"]
	fx.burst(Vector3(o.x + sz.x / 2.0, 0.4, o.y + sz.y / 2.0), Color(0.75, 0.62, 0.42), 14 + sz.x * 6, 4.0)
	shake(0.1)


func hit_struct(rec: Dictionary) -> void:
	var key := "%d,%d" % [rec["x"], rec["z"]]
	if rec["k"] == "chest" and Game.chests.has(key):
		for s in Game.chests[key]:
			if s != null:
				popup_text("Empty the chest first", Color(1, 0.7, 0.5))
				return
	var sz: Vector2i = Data.STRUCTS[rec["k"]]["size"]
	struct_hp[key] = struct_hp.get(key, 2 + sz.x) - 1
	var mid := Vector3(rec["x"] + sz.x / 2.0, 0.6, rec["z"] + sz.y / 2.0)
	fx.burst(mid, Color(0.6, 0.5, 0.4), 8, 3.0)
	if struct_hp[key] <= 0:
		struct_hp.erase(key)
		Game.chests.erase(key)
		world.remove_struct(rec)
		fx.burst(mid, Color(0.75, 0.62, 0.42), 18 + sz.x * 6, 4.0)
		var item: String = Data.STRUCTS[rec["k"]]["item"]
		if Game.can_fit(item):
			Game.add_item(item, 1)
		else:
			drop_item(item, 1, mid)


# ---------------------------------------------------------------- input
func pointer_on_ui() -> bool:
	if mouse_captured():
		return false
	return ui.pointer_on_ui()


func typing() -> bool:
	return ui.typing()


func _unhandled_input(ev: InputEvent) -> void:
	if state != PLAY or world == null:
		return
	if ev.is_action_pressed("pause"):
		ui.on_escape()
		return
	if ui.is_paused():
		return
	if ev.is_action_pressed("inventory"):
		ui.toggle_inventory()
	elif ev.is_action_pressed("map"):
		ui.toggle_map()
	elif ev.is_action_pressed("skills"):
		ui.toggle_skills()
	elif ev.is_action_pressed("interact"):
		interact()
	elif ev.is_action_pressed("heal"):
		_quick_heal()
	elif ev.is_action_pressed("debug_kit"):
		_debug_kit()
	elif ev.is_action_pressed("aim") and mouse_captured():
		# the crosshair starts a few steps in front of the knight
		var f: Vector2 = player.facing * 3.5
		crosshair = cam.unproject_position(player.position + Vector3(f.x, 0, f.y))
		_update_mouse()
	elif ev is InputEventMouseMotion and mouse_captured():
		if player.aiming:
			crosshair = (crosshair + ev.relative).clamp(Vector2(8, 8), get_viewport().get_visible_rect().size - Vector2(8, 8))
		else:
			cam_yaw_target -= ev.relative.x * LOOK_SENS
			Data.cam_yaw = cam_yaw_target
			Data.pitch = clampf(Data.pitch + rad_to_deg(ev.relative.y * LOOK_SENS), Data.PITCH_MIN, Data.PITCH_MAX)
	elif ev is InputEventMouseButton and not ui.map_open():
		if ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist_target = minf(CAM_MAX, cam_dist_target * 1.1)
		elif ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist_target = maxf(CAM_MIN, cam_dist_target / 1.1)

	else:
		for i in 10:
			if ev.is_action_pressed("slot%d" % i):
				Game.sel = i
				Game.inv_changed.emit()


func _quick_heal() -> void:
	var best := ""
	var bh := 0
	for s in Game.inv:
		if s and Data.ITEMS[s["id"]].get("heal", 0) > bh:
			if Data.ITEMS[s["id"]].get("potion", false) and player.potion_cd > 0:
				continue
			bh = Data.ITEMS[s["id"]]["heal"]
			best = s["id"]
	if best == "":
		popup_text("Nothing to heal with", Color(1, 0.7, 0.5))
		return
	var keep := Game.sel
	for i in Game.INV_SIZE:
		if Game.inv[i] and Game.inv[i]["id"] == best:
			Game.sel = i
			break
	player._consume(best, Data.ITEMS[best])
	Game.sel = keep


func _debug_kit() -> void:
	for id in ["iron_broadsword", "blood_blade", "iron_spear", "wood_yoyo", "gold_yoyo", "iron_bow", "boomerang", "ember_staff", "frost_staff", "arcane_staff", "gold_pick", "hut_kit", "cottage_kit", "tower_kit", "waystone_kit", "chest", "campfire", "anvil", "furnace"]:
		Game.add_item(id, 1, true)
	for id in ["wood", "stone", "iron_bar", "gold_bar", "gel", "arrow", "apple", "health_potion", "mana_potion"]:
		Game.add_item(id, 99, true)
	ui.message("Debug kit added (F1).", Color(0.7, 1, 0.7))


# ---------------------------------------------------------------- headless-ish test hooks
func _apply_test_args() -> void:
	if _args.has("time"):
		Game.time = float(_args["time"])
	if _args.has("kit"):
		_debug_kit()
	if _args.has("biome"):
		var want := int(_args["biome"])
		var best := Vector2i(-1, -1)
		var bd := 1e9
		var sp := Vector2(gen.spawn)
		for i in range(0, Data.W * Data.H, 97):
			if gen.ter[i] == want and gen.obj[i] == 0:
				var p := Vector2i(i % Data.W, i / Data.W)
				var dd := Vector2(p).distance_to(sp)
				if dd < bd and world.walkable_tile(p.x, p.y):
					bd = dd
					best = p
		if best.x >= 0:
			player.position = Vector3(best.x + 0.5, 0, best.y + 0.5)
			world.update_stream(player.position, 100000.0)
			cam_snap()
	if _args.has("mobs"):
		for k in 4:
			var e := Enemy.new()
			root3d.add_child(e)
			e.position = player.position + Vector3(3 + k, 0, -2 + k)
			e.setup(self, ["slime_green", "zombie", "skeleton", "wolf"][k], 1)
			enemies.append(e)
		for k in 5:
			_spawn_animal(["cow", "sheep", "pig", "chicken", "horse"][k], player.p2() + Vector2(-6 + k * 1.6, 3))
	if _args.has("sel"):
		var id: String = _args["sel"]
		Game.add_item(id, 1, true)
		for i in Game.INV_SIZE:
			if Game.inv[i] and Game.inv[i]["id"] == id:
				var tmp = Game.inv[0]
				Game.inv[0] = Game.inv[i]
				Game.inv[i] = tmp
				Game.sel = 0
				break
		Game.inv_changed.emit()
	if _args.has("flashtest"):
		for k in 3:
			var e := Enemy.new()
			root3d.add_child(e)
			e.position = player.position + Vector3(-3 + k * 3, 0, 2)
			e.setup(self, ["wolf", "zombie", "slime_green"][k], 1)
			enemies.append(e)
			e.flash(99.0, Color(1, 0.9, 0.5) if k != 1 else Color.WHITE)
	if _args.has("ride"):
		var h := _spawn_animal("horse", player.p2() + Vector2(1, 0))
		h.tamed = true
		player.mount_horse(h)
	if _args.has("build"):
		for b in [["cottage", Vector2i(3, -6)], ["tower", Vector2i(-5, -6)], ["hut", Vector2i(-4, 3)], ["campfire", Vector2i(2, 3)]]:
			var o: Vector2i = Vector2i(floori(player.position.x), floori(player.position.z)) + b[1]
			if world.can_place(b[0], o.x, o.y):
				world.place_struct(b[0], o.x, o.y)
	if _args.has("breaktest"):
		var o := Vector2i(floori(player.position.x) + 2, floori(player.position.z))
		world.place_struct("workbench", o.x, o.y)
		print("BREAKTEST placed=", world.struct_at(o.x, o.y) != null, " workbenches in pack=", Game.count("workbench"))
	if _args.has("pitch"):
		Data.pitch = float(_args["pitch"])
	if _args.has("occlude"):
		var o := Vector2i(floori(player.position.x) - 2, floori(player.position.z) + 1)
		print("OCCLUDE placed=", world.can_place("cottage", o.x, o.y))
		world.place_struct("cottage", o.x, o.y)
	if _args.has("mapdump"):
		gen.map_img.save_png(_args["mapdump"])
		var bi := Image.create(Data.W, Data.H, false, Image.FORMAT_RGB8)
		var pal := [Color(0.1, 0.2, 0.4), Color(0.4, 0.7, 0.3), Color(0.15, 0.4, 0.15), Color(0.4, 0.45, 0.25), Color(0.9, 0.75, 0.45), Color(0.95, 0.97, 1), Color(0.35, 0.3, 0.3), Color(0.3, 0.8, 0.6)]
		for z in Data.H:
			for x in Data.W:
				var c: Color = pal[gen.bio[z * Data.W + x]]
				bi.set_pixel(x, z, c.lerp(Color(1, 0, 1), gen.veil_at(x, z) * 0.6))
		bi.save_png(_args["mapdump"].replace(".png", "_bio.png"))
		print("MAPDUMP towns=", gen.towns.size(), " lairs=", gen.lairs.size())
	if _args.has("veil"):
		var want: String = _args["veil"]
		var bestp := Vector2(-1, -1)
		for z in range(20, Data.H - 20, 5):
			for x in range(20, Data.W - 20, 5):
				var b := gen.biome_at(x, z)
				if b == Data.B_OCEAN or Data.BIOMES[b]["veil"] != want or b == Data.B_TROPICAL:
					continue
				if gen.veil_at(x, z) > float(_args.get("depth", "0.8")) and world.walkable_tile(x, z) and world.ter_at(x, z) != Data.T_PATH:
					bestp = Vector2(x + 0.5, z + 0.5)
					break
			if bestp.x >= 0:
				break
		print("VEIL ", want, " at ", bestp)
		if bestp.x >= 0:
			player.position = Vector3(bestp.x, 0, bestp.y)
			world.update_stream(player.position, 100000.0)
			cam_snap()
	if _args.has("lair"):
		var lr: Dictionary = gen.lairs[int(_args["lair"]) % gen.lairs.size()]
		player.position = Vector3(lr["x"] + 0.5, 0, lr["z"] + 9.5)
		world.update_stream(player.position, 100000.0)
		cam_snap()
		print("LAIR ", lr)
	if _args.has("block"):
		for k in enemies.size():
			var e = enemies[k]
			e.position = player.position + Vector3(cos(k * 1.6) * 2.6, 0, sin(k * 1.6) * 2.6)
	if _args.has("yaw"):
		cam_yaw_target = deg_to_rad(float(_args["yaw"]))
		Data.cam_yaw = cam_yaw_target
	if _args.has("zoom"):
		cam_dist_target = float(_args["zoom"])
		cam_dist = cam_dist_target
	if _args.has("panel"):
		match _args["panel"]:
			"inv": ui.toggle_inventory()
			"map": ui.toggle_map()
			"skills": ui.toggle_skills()


func _test_tick(dt: float) -> void:
	if not _args.has("shot"):
		return
	_test_t += dt
	if _args.has("wormstate") and boss_e is Sandworm and _test_t > float(_args.get("wormafter", "0")) and boss_e.st == int(_args["wormstate"]) and boss_e.st_t < float(_args.get("wormt", "0.5")):
		get_viewport().get_texture().get_image().save_png(_args["shot"])
		print("WORMSHOT state=", boss_e.st, " hp=", int(player.hp))
		print("  head ", boss_e.cards[0].global_position, " vis=", boss_e.cards[0].visible, " in_tree=", boss_e.cards[0].is_visible_in_tree(), " player ", player.position, " seg5 ", boss_e.cards[5].global_position)
		get_tree().quit()
	if _args.has("wormflee") and player != null:
		var ft := float(_args["wormflee"])
		if _test_t > ft and not _args.has("fled"):
			_args["fled"] = "1"
			player.position += Vector3(70, 0, 0)
			print("FLEE out")
		elif _test_t > ft + 6.0 and not _args.has("back"):
			_args["back"] = "1"
			player.position = Vector3(gen.spawn.x, 0, gen.spawn.y)
			print("FLEE back")
	if _args.has("killboss") and boss_e != null and _test_t > float(_args["killboss"]):
		print("BOSS ", boss_e.boss_name, " hp=", int(boss_e.hp), " scale=", boss_e.vis_scale)
		_kill(boss_e)
		boss_e = null
		print("BOSSES ", Game.bosses, " pickups=", pickups.size())
	if _args.has("parrytest") and boss_e is Sandworm and boss_e.st == Sandworm.DOLPHIN and not _args.has("parried"):
		var c: Vector3 = boss_e.cards[0].global_position
		if Vector2(c.x, c.z).distance_to(player.p2()) < 6.0:
			_args["parried"] = "1"
			player.activate_shield()
			boss_e._contact(player)
			if boss_e.stun_t <= 0.0:
				for k in boss_e.cards.size():
					if boss_e.seg_h[k] > -0.5 and boss_e.seg_h[k] < 2.0:
						c = boss_e.cards[k].global_position
						break
				player.position = Vector3(c.x, 0, c.z)
				boss_e.hurt_cd = 0.0
				boss_e._contact(player)
			print("PARRY stun_t=", boss_e.stun_t)
	if _args.has("block") and _test_t > float(_args.get("fieldat", "1.0")) and not _args.has("fielddone"):
		_args["fielddone"] = "1"
		player.activate_shield()
	if _args.has("breaktest") and _test_t > 1.0 and player.use_t < 0:
		player.facing = Vector2(1, 0)
		player._try_use()
	if _args.has("swing") and _test_t > 1.5 and player.use_t < 0:
		player.facing = Vector2(1, 0.15).normalized()
		player.aim = player.facing
		player._try_use()
	if _args.has("aim"):
		Input.action_press("aim")
		if _test_t > 0.3:
			crosshair = cam.unproject_position(player.position + Vector3(4, 0, 2.5))
			if _args.has("aimbody") and not enemies.is_empty():
				var e = enemies[1] if enemies.size() > 1 else enemies[0]
				crosshair = cam.unproject_position(e.global_position + Vector3(0, e.hit_height() * 0.8, 0))
	if _args.has("pointat") and _test_t > 0.5:
		var v: PackedStringArray = _args["pointat"].split(",")
		Input.warp_mouse(cam.unproject_position(player.position + Vector3(float(v[0]), 0, float(v[1]))))
	if _args.has("walk"):
		Input.action_press("right")
	if _test_t > 0.5 and not _args.has("fpsdone"):
		_args["fpsdone"] = "1"
		_args["f0"] = str(Engine.get_frames_drawn())
		_args["t0"] = str(Time.get_ticks_msec())
	if _test_t > float(_args.get("delay", "3")):
		if _args.has("skytest"):
			for f in ambience.flocks:
				print("FLOCK at ", f["root"].position, " player ", player.position, " screen ", cam.unproject_position(f["root"].position), " behind ", cam.is_position_behind(f["root"].position))
			for w in ambience.wisps:
				print("WISP ", w.position, " screen ", cam.unproject_position(w.position))
		if _args.has("breaktest"):
			print("BREAKTEST workbenches in pack=", Game.count("workbench"))
		if _args.has("save"):
			Game.save_game()
		var img := get_viewport().get_texture().get_image()
		img.save_png(_args["shot"])
		var avg := (Engine.get_frames_drawn() - int(_args["f0"])) * 1000.0 / maxf(1.0, Time.get_ticks_msec() - int(_args["t0"]))
		print("SHOT saved ", _args["shot"], " avgfps=", snappedf(avg, 0.1), " enemies=", enemies.size(), " animals=", animals.size(), " chunks=", world.chunks.size())
		get_tree().quit()
