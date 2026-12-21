class_name GlobeView
extends Control
## World map as a spinning planet. Drag to turn it, wheel to zoom; zooming in past the
## closest view hands over to the flat, tile-accurate map at the point under the mouse.
## The explored continent sits on the planet's front cap (see shaders/globe.gdshader).

signal zoom_into(tile: Vector2)

const CAP := 0.8
const D_MIN := 1.55
const D_MAX := 4.4

var ui
var vpc := SubViewportContainer.new()
var vp := SubViewport.new()
var cam := Camera3D.new()
var globe := Node3D.new()
var planet := MeshInstance3D.new()
var clouds := MeshInstance3D.new()
var overlay := Control.new()
var rot := Vector2.ZERO          # x = tilt, y = spin
var rot_target := Vector2.ZERO
var dist := 3.6
var dist_target := 3.6
var dragging := false
var stars: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	vpc.stretch = true
	vpc.set_anchors_preset(Control.PRESET_FULL_RECT)
	vpc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vpc)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vpc.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.4, 0.55)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	cam.fov = 34.0
	vp.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.96, 0.9)
	sun.rotation_degrees = Vector3(-28, -38, 0)
	cam.add_child(sun)     # the sun follows the view, so the side you look at is lit
	vp.add_child(globe)
	var sm := SphereMesh.new()
	sm.radial_segments = 128
	sm.rings = 64
	planet.mesh = sm
	sm.radius = 1.0
	sm.height = 2.0
	var pm := ShaderMaterial.new()
	pm.shader = load("res://shaders/globe.gdshader")
	pm.set_shader_parameter("cap", CAP)
	pm.set_shader_parameter("aspect", float(Data.H) / Data.W)
	planet.material_override = pm
	globe.add_child(planet)
	var cm := SphereMesh.new()
	cm.radius = 1.018
	cm.height = 2.036
	cm.radial_segments = 96
	cm.rings = 48
	clouds.mesh = cm
	var cmat := ShaderMaterial.new()
	cmat.shader = load("res://shaders/clouds.gdshader")
	clouds.material_override = cmat
	globe.add_child(clouds)
	var atm := MeshInstance3D.new()
	var am := SphereMesh.new()
	am.radius = 1.045
	am.height = 2.09
	atm.mesh = am
	var amat := ShaderMaterial.new()
	amat.shader = load("res://shaders/atmosphere.gdshader")
	atm.material_override = amat
	vp.add_child(atm)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 260:
		stars.append([Vector2(rng.randf(), rng.randf()), rng.randf_range(0.6, 1.8), rng.randf_range(0.25, 0.9)])


func set_map(tex: Texture2D) -> void:
	(planet.material_override as ShaderMaterial).set_shader_parameter("map_tex", tex)


## Unit-sphere point (in globe space) for a world tile position.
func tile_to_local(t: Vector2) -> Vector3:
	var x := (t.x / Data.W - 0.5) * 2.0 * CAP
	var y := -(t.y / Data.H - 0.5) * 2.0 * CAP * Data.H / Data.W
	return Vector3(x, y, sqrt(maxf(0.0, 1.0 - x * x - y * y)))


func local_to_tile(n: Vector3) -> Vector2:
	if n.z <= 0.0:
		return Vector2(-1, -1)
	return Vector2((n.x / (2.0 * CAP) + 0.5) * Data.W, (-n.y / (2.0 * CAP * Data.H / Data.W) + 0.5) * Data.H)


## Turn the globe so a world tile faces the camera.
func focus(t: Vector2, instant := false) -> void:
	var p := tile_to_local(t)
	rot_target = Vector2(atan2(p.y, sqrt(p.x * p.x + p.z * p.z)), -atan2(p.x, p.z))
	if instant:
		rot = rot_target


func open_at(t: Vector2) -> void:
	focus(t, true)
	dist = D_MAX - 0.2
	dist_target = dist


func _globe_basis(r: Vector2) -> Basis:
	return Basis(Vector3.RIGHT, r.x) * Basis(Vector3.UP, r.y)


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	rot = rot.lerp(rot_target, minf(1.0, dt * 10.0))
	dist = lerpf(dist, dist_target, minf(1.0, dt * 9.0))
	globe.basis = _globe_basis(rot)
	clouds.rotation.y += dt * 0.01
	cam.position = Vector3(0, 0, dist)
	overlay.queue_redraw()
	queue_redraw()


## Ray from the mouse onto the planet, in globe-local space (Vector3.ZERO when it misses).
func _pick(mp: Vector2) -> Vector3:
	var o := cam.project_ray_origin(mp)
	var d := cam.project_ray_normal(mp)
	var b := o.dot(d)
	var c := o.dot(o) - 1.0
	var disc := b * b - c
	if disc < 0.0:
		return Vector3.ZERO
	var hit := o + d * (-b - sqrt(disc))
	return globe.global_transform.affine_inverse() * hit


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		if ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			if dist_target <= D_MIN + 0.01:
				var n := _pick(ev.position)
				var t := local_to_tile(n) if n != Vector3.ZERO else local_to_tile(_pick(size / 2))
				if t.x >= 0 and t.x < Data.W and t.y >= 0 and t.y < Data.H:
					zoom_into.emit(t)
			else:
				# zoom towards the point under the mouse
				var n2 := _pick(ev.position)
				if n2 != Vector3.ZERO:
					var r := Vector2(atan2(n2.y, sqrt(n2.x * n2.x + n2.z * n2.z)), -atan2(n2.x, n2.z))
					rot_target = rot_target.lerp(r, 0.25)
				dist_target = maxf(D_MIN, dist_target - 0.3)
		elif ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist_target = minf(D_MAX, dist_target + 0.3)
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			dragging = ev.pressed
		accept_event()
	elif ev is InputEventMouseMotion and dragging:
		var k := 0.0045 * (dist - 0.9)
		rot_target.y += ev.relative.x * k
		rot_target.x = clampf(rot_target.x + ev.relative.y * k, -1.3, 1.3)
		rot = rot_target
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.02, 0.05))
	var tm := Time.get_ticks_msec() / 1000.0
	for s in stars:
		var a: float = s[2] * (0.75 + 0.25 * sin(tm * 1.7 + s[0].x * 40.0))
		draw_circle(s[0] * size, s[1], Color(0.85, 0.9, 1.0, a))


func _screen(t: Vector2) -> Array:
	var gp := globe.global_transform * tile_to_local(t)
	var facing := gp.normalized().dot((cam.global_position - gp).normalized())
	return [cam.unproject_position(gp), facing]


func _draw_overlay() -> void:
	var w = ui.main.world
	if w == null:
		return
	var font: Font = ui.font
	for t in w.gen.towns:
		var r := _screen(Vector2(t["x"], t["z"]))
		if r[1] < 0.15:
			continue
		var a := clampf((r[1] - 0.15) * 4.0, 0.0, 1.0)
		var p: Vector2 = r[0]
		overlay.draw_circle(p, 3.5, Color(1, 0.92, 0.7, a))
		overlay.draw_string_outline(font, p + Vector2(7, -5), t["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.85 * a))
		overlay.draw_string(font, p + Vector2(7, -5), t["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.92, 0.7, a))
	for lr in w.gen.lairs:
		var rl := _screen(Vector2(lr["x"], lr["z"]))
		if rl[1] > 0.15:
			var al := clampf((rl[1] - 0.15) * 4.0, 0.0, 1.0)
			var pl2: Vector2 = rl[0]
			var dead: bool = Game.bosses.has("%d" % lr["b"])
			ui.draw_boss_pin(overlay, pl2, lr["boss"], dead, al)
	for rec in w.gen.structs:
		if rec["k"] == "waystone":
			var r2 := _screen(Vector2(rec["x"] + 0.5, rec["z"] + 0.5))
			if r2[1] > 0.15:
				var p2: Vector2 = r2[0]
				overlay.draw_colored_polygon(PackedVector2Array([p2 + Vector2(0, -6), p2 + Vector2(4, 0), p2 + Vector2(0, 6), p2 + Vector2(-4, 0)]), Color(0.35, 0.75, 1.0))
	# you-are-here pin
	var pl = ui.main.player
	var rp := _screen(pl.p2())
	if rp[1] > 0.0:
		var pp: Vector2 = rp[0]
		var pulse := fmod(Time.get_ticks_msec() / 1000.0, 1.2) / 1.2
		overlay.draw_arc(pp, 6 + pulse * 22, 0, TAU, 32, Color(1, 0.25, 0.25, 1.0 - pulse), 2.5)
		# heading on the globe: project a point a little ahead of the knight
		var ahead: Vector2 = _screen(pl.p2() + pl.facing * 25.0)[0] - pp
		var look: Vector2 = _screen(pl.p2() + ui.view_dir() * 25.0)[0] - pp
		ui.draw_heading(overlay, pp, ahead, look, 1.0)
		var top := pp + Vector2(0, -30)
		overlay.draw_colored_polygon(PackedVector2Array([pp, top + Vector2(-8, 6), top + Vector2(8, 6)]), Color(0.85, 0.1, 0.15))
		overlay.draw_circle(top, 10, Color(0.85, 0.1, 0.15))
		overlay.draw_circle(top, 4, Color(1, 1, 1))
		overlay.draw_string_outline(font, top + Vector2(14, 5), "You", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0))
		overlay.draw_string(font, top + Vector2(14, 5), "You", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1))
	# hover readout
	var mp := get_local_mouse_position()
	var n := _pick(mp)
	if n != Vector3.ZERO:
		var t := local_to_tile(n)
		var info := "Uncharted lands"
		if t.x >= 0 and t.x < Data.W and t.y >= 0 and t.y < Data.H:
			info = "%s · %s  (%d, %d)" % [Data.BIOMES[w.biome_at(t.x, t.y)]["name"], Data.TER_NAMES[w.ter_at(int(t.x), int(t.y))], t.x, t.y]
		overlay.draw_string_outline(font, mp + Vector2(16, 24), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0))
		overlay.draw_string(font, mp + Vector2(16, 24), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1))
