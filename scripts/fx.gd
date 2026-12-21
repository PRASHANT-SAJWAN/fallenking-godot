class_name Fx
extends Node3D
## One-shot visual effects: pixel particle bursts, dodge afterimages, falling trees,
## level-up rings, light flashes, footstep puffs.

var _pmat: StandardMaterial3D
var _pmesh: QuadMesh
var _fading: Array = []   # [node, t, total, kind]


func _ready() -> void:
	_pmat = StandardMaterial3D.new()
	_pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_pmat.billboard_keep_scale = true
	_pmat.vertex_color_use_as_albedo = true
	_pmesh = QuadMesh.new()
	_pmesh.size = Vector2(1, 1)
	_pmesh.material = _pmat


func burst(pos: Vector3, col: Color, n: int, spd: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = maxi(1, n)
	p.lifetime = 0.7
	p.mesh = _pmesh
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = spd * 0.4
	p.initial_velocity_max = spd
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_min = 0.07
	p.scale_amount_max = 0.14
	p.color = col
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(0.6, 0.6, 0.6))
	p.color_ramp = g
	p.position = pos
	add_child(p)
	p.emitting = true
	_fading.append([p, 1.0, 1.0, "free"])


func footstep(pos: Vector3, ter: int) -> void:
	var col := Color(0.62, 0.52, 0.38)
	match ter:
		Data.T_SNOW, Data.T_ICE: col = Color(0.92, 0.95, 1.0)
		Data.T_SAND, Data.T_DESERT: col = Color(0.9, 0.78, 0.55)
		Data.T_SHALLOW: col = Color(0.75, 0.9, 1.0)
		Data.T_GRASS, Data.T_FOREST: col = Color(0.45, 0.62, 0.32)
		Data.T_ASH: col = Color(0.35, 0.32, 0.33)
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 3
	p.lifetime = 0.45
	p.mesh = _pmesh
	p.direction = Vector3(0, 1, 0)
	p.spread = 60
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.2
	p.gravity = Vector3(0, -3, 0)
	p.scale_amount_min = 0.06
	p.scale_amount_max = 0.1
	p.color = col
	p.position = pos + Vector3(0, 0.05, 0)
	add_child(p)
	p.emitting = true
	_fading.append([p, 0.6, 0.6, "free"])


func ghost(card: Card, xf: Transform3D) -> void:
	var holder := Node3D.new()
	add_child(holder)
	holder.global_transform = xf
	var g := Card.new(card.atlas)
	holder.add_child(g)
	g.frame(card.cur, card.cur_flip)
	g.scale = card.scale
	g.position = card.position
	g.set_flash(1.0, Color(0.75, 0.08, 0.12))
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fading.append([holder, 0.16, 0.16, "free"])


func fell_tree(pos: Vector3, key: String) -> void:
	var holder := Node3D.new()
	add_child(holder)
	holder.position = Vector3(pos.x, 0, pos.z)
	var pl := Node3D.new()
	pl.scale = Vector3(1, Data.SV, 1)
	holder.rotation.y = Data.cam_yaw
	holder.add_child(pl)
	var c := Card.new("objects")
	pl.add_child(c)
	var k := key + "_0" if Data.has_sprite("objects", key + "_0") else key
	c.frame(k)
	var dirs := 1.0 if randf() < 0.5 else -1.0
	var tw := create_tween()
	tw.tween_property(pl, "rotation:z", -dirs * 1.45, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): burst(holder.position + Vector3(cos(Data.cam_yaw), 0, -sin(Data.cam_yaw)) * dirs * 2.0 + Vector3(0, 0.3, 0), Color(0.4, 0.62, 0.3), 24, 4.0))
	_fading.append([holder, 1.1, 1.1, "free"])


func ring(pos: Vector3, col: Color) -> void:
	var m := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.9
	t.outer_radius = 1.0
	m.mesh = t
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.0
	m.material_override = mat
	m.position = pos + Vector3(0, 0.1, 0)
	add_child(m)
	var tw := create_tween()
	tw.tween_property(m, "scale", Vector3(3.5, 1, 3.5), 0.6).from(Vector3(0.3, 1, 0.3))
	_fading.append([m, 0.6, 0.6, "free"])


func flash_light(pos: Vector3, col: Color, energy: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = 6
	l.position = pos + Vector3(0, 0.6, 0)
	add_child(l)
	_fading.append([l, 0.25, 0.25, "light"])


func _process(dt: float) -> void:
	for k in range(_fading.size() - 1, -1, -1):
		var f: Array = _fading[k]
		f[1] -= dt
		if f[3] == "light" and is_instance_valid(f[0]):
			f[0].light_energy *= 0.85
		if f[1] <= 0:
			if is_instance_valid(f[0]):
				f[0].queue_free()
			_fading.remove_at(k)
