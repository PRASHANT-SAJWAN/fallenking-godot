class_name Structures
extends RefCounted
## Builds the 3D look of placeable structures: real boxes and roofs textured with
## pixel art (triplanar, 16 px per metre), plus sprite cards for small stations.


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m


## Gable roof with its ridge along X.
static func _roof(parent: Node3D, w: float, d: float, h: float, pos: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var p := PrismMesh.new()
	p.size = Vector3(d, h, w)
	m.mesh = p
	m.material_override = mat
	m.rotation_degrees.y = 90
	m.position = pos
	parent.add_child(m)


static func _quad(parent: Node3D, tex: String, size: Vector2, pos: Vector3, mat: Material = null) -> void:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	m.mesh = q
	if mat == null:
		mat = Data.quad_mat(tex)
	m.material_override = mat
	m.position = pos
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)


static func _card(parent: Node3D, key: String, pos: Vector3, glow := 0.0) -> Card:
	var plane := Node3D.new()
	plane.position = pos
	parent.add_child(plane)
	var c := Card.new("objects")
	plane.add_child(c)
	c.frame(key)
	c.set_instance_shader_parameter("billboard", 1.0)
	if glow > 0:
		c.set_instance_shader_parameter("glow", glow)
	return c


static func _fire(parent: Node3D, pos: Vector3, big: bool) -> void:
	var f := _card(parent, "flame", pos, 1.2)
	f.add_to_group("flicker")
	f.layers = 2
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.62, 0.3)
	l.omni_range = 9.0 if big else 6.0
	l.light_energy = 1.6 if big else 1.1
	l.shadow_enabled = big
	l.position = pos + Vector3(0, 0.7, 0.3)
	l.add_to_group("firelight")
	l.light_cull_mask = 1
	parent.add_child(l)
	var p := CPUParticles3D.new()
	p.amount = 14 if big else 6
	p.lifetime = 1.2
	p.position = pos + Vector3(0, 0.5, 0)
	p.direction = Vector3.UP
	p.spread = 25
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, 0.4, 0)
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.09
	p.color = Color(1.0, 0.6, 0.2)
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.billboard_keep_scale = true
	pm.vertex_color_use_as_albedo = true
	pm.emission_enabled = true
	pm.emission = Color(1, 0.5, 0.1)
	pm.emission_energy_multiplier = 3.0
	qm.material = pm
	p.mesh = qm
	parent.add_child(p)


static func _smoke(parent: Node3D, pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.amount = 10
	p.lifetime = 3.0
	p.position = pos
	p.direction = Vector3(0.3, 1, 0)
	p.spread = 12
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 0.8
	p.gravity = Vector3(0.15, 0.1, 0)
	p.scale_amount_min = 0.07
	p.scale_amount_max = 0.12
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.4))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(0.75, 0.75, 0.78, 0.7))
	grad.set_color(1, Color(0.75, 0.75, 0.78, 0.0))
	p.color_ramp = grad
	var qm := QuadMesh.new()
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.billboard_keep_scale = true
	pm.vertex_color_use_as_albedo = true
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.material = pm
	p.mesh = qm
	parent.add_child(p)


static func build(rec: Dictionary) -> Node3D:
	var k: String = rec["k"]
	var sz: Vector2i = Data.STRUCTS[k]["size"]
	var root := Node3D.new()
	root.position = Vector3(rec["x"], 0, rec["z"])
	var cx := sz.x / 2.0
	var cz := sz.y / 2.0
	match k:
		"workbench", "anvil", "chest":
			_card(root, k, Vector3(cx, 0, cz))
		"furnace":
			_card(root, k, Vector3(cx, 0, cz), 0.0)
			var l := OmniLight3D.new()
			l.light_color = Color(1, 0.55, 0.2)
			l.omni_range = 4.0
			l.light_energy = 0.9
			l.position = Vector3(cx, 0.6, cz + 0.6)
			root.add_child(l)
		"campfire":
			_card(root, "campfire", Vector3(cx, 0, cz))
			_fire(root, Vector3(cx, 0.1, cz + 0.05), true)
		"torch":
			_card(root, "torch", Vector3(cx, 0, cz))
			_fire(root, Vector3(cx, 1.6, cz + 0.02), false)
		"wood_wall":
			_box(root, Vector3(1, 1.5, 1), Vector3(cx, 0.75, cz), Data.build_mat("logs"))
		"fence":
			var m := Data.build_mat("planks")
			_box(root, Vector3(0.16, 0.9, 0.16), Vector3(0.15, 0.45, cz), m)
			_box(root, Vector3(0.16, 0.9, 0.16), Vector3(0.85, 0.45, cz), m)
			_box(root, Vector3(1.0, 0.12, 0.08), Vector3(cx, 0.65, cz), m)
			_box(root, Vector3(1.0, 0.12, 0.08), Vector3(cx, 0.32, cz), m)
		"hut":
			_box(root, Vector3(2.7, 1.7, 2.6), Vector3(cx, 0.85, cz), Data.build_mat("logs"))
			_roof(root, 3.3, 3.2, 1.5, Vector3(cx, 1.7 + 0.75, cz), Data.build_mat("thatch"))
			_quad(root, "door", Vector2(0.8, 1.4), Vector3(cx, 0.7, cz + 1.31))
			_quad(root, "", Vector2(0.6, 0.6), Vector3(cx + 0.85, 1.0, cz + 1.31), Data.window_mat)
		"cottage":
			_box(root, Vector3(3.8, 0.4, 2.8), Vector3(cx, 0.2, cz), Data.build_mat("stonewall"))
			_box(root, Vector3(3.7, 1.9, 2.7), Vector3(cx, 1.35, cz), Data.build_mat("timber"))
			_roof(root, 4.4, 3.4, 1.8, Vector3(cx, 2.3 + 0.9, cz), Data.build_mat("roof_red"))
			_box(root, Vector3(0.55, 1.4, 0.55), Vector3(cx + 1.2, 3.3, cz - 0.4), Data.build_mat("stonewall"))
			_smoke(root, Vector3(cx + 1.2, 4.1, cz - 0.4))
			_quad(root, "door", Vector2(0.85, 1.5), Vector3(cx - 0.6, 0.95, cz + 1.36))
			_quad(root, "", Vector2(0.65, 0.65), Vector3(cx + 0.6, 1.4, cz + 1.36), Data.window_mat)
			_quad(root, "", Vector2(0.65, 0.65), Vector3(cx + 1.4, 1.4, cz + 1.36), Data.window_mat)
		"tower":
			_box(root, Vector3(1.8, 3.4, 1.8), Vector3(cx, 1.7, cz), Data.build_mat("stonewall"))
			_box(root, Vector3(2.4, 0.3, 2.4), Vector3(cx, 3.55, cz), Data.build_mat("planks"))
			for px in [0.0, 1.0]:
				for pz in [0.0, 1.0]:
					_box(root, Vector3(0.18, 1.2, 0.18), Vector3(cx - 1.05 + px * 2.1, 4.3, cz - 1.05 + pz * 2.1), Data.build_mat("logs"))
			var pm := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.0
			cyl.bottom_radius = 1.85
			cyl.height = 1.3
			cyl.radial_segments = 4
			cyl.rings = 1
			pm.mesh = cyl
			pm.material_override = Data.build_mat("roof_blue")
			pm.rotation_degrees.y = 45
			pm.position = Vector3(cx, 5.55, cz)
			root.add_child(pm)
			_quad(root, "", Vector2(0.5, 0.7), Vector3(cx, 2.4, cz + 0.91), Data.window_mat)
			_fire(root, Vector3(cx + 0.8, 3.7, cz + 0.8), false)
		"stonehouse":
			_box(root, Vector3(3.7, 2.3, 2.7), Vector3(cx, 1.15, cz), Data.build_mat("stonewall"))
			_roof(root, 4.3, 3.3, 1.6, Vector3(cx, 2.3 + 0.8, cz), Data.build_mat("roof_blue"))
			_box(root, Vector3(0.5, 1.2, 0.5), Vector3(cx - 1.2, 3.2, cz + 0.3), Data.build_mat("brick"))
			_smoke(root, Vector3(cx - 1.2, 3.9, cz + 0.3))
			_quad(root, "door", Vector2(0.85, 1.5), Vector3(cx + 0.7, 0.75, cz + 1.36))
			_quad(root, "", Vector2(0.6, 0.6), Vector3(cx - 0.7, 1.35, cz + 1.36), Data.window_mat)
		"manor":
			_box(root, Vector3(5.8, 0.5, 3.8), Vector3(cx, 0.25, cz), Data.build_mat("stonewall"))
			_box(root, Vector3(5.6, 3.6, 3.6), Vector3(cx, 2.3, cz), Data.build_mat("timber"))
			_roof(root, 6.4, 4.4, 2.2, Vector3(cx, 4.1 + 1.1, cz), Data.build_mat("roof_green"))
			for chx in [-2.0, 2.0]:
				_box(root, Vector3(0.6, 1.8, 0.6), Vector3(cx + chx, 5.3, cz - 0.5), Data.build_mat("brick"))
			_smoke(root, Vector3(cx + 2.0, 6.3, cz - 0.5))
			_quad(root, "door", Vector2(1.0, 1.7), Vector3(cx, 1.35, cz + 1.81))
			for wx in [-2.0, -1.0, 1.0, 2.0]:
				_quad(root, "", Vector2(0.6, 0.6), Vector3(cx + wx, 1.6, cz + 1.81), Data.window_mat)
				_quad(root, "", Vector2(0.6, 0.6), Vector3(cx + wx, 3.2, cz + 1.81), Data.window_mat)
			_quad(root, "", Vector2(0.6, 0.6), Vector3(cx, 3.2, cz + 1.81), Data.window_mat)
		"well":
			var sw := Data.build_mat("stonewall")
			_box(root, Vector3(1.6, 0.7, 0.3), Vector3(cx, 0.35, cz - 0.65), sw)
			_box(root, Vector3(1.6, 0.7, 0.3), Vector3(cx, 0.35, cz + 0.65), sw)
			_box(root, Vector3(0.3, 0.7, 1.0), Vector3(cx - 0.65, 0.35, cz), sw)
			_box(root, Vector3(0.3, 0.7, 1.0), Vector3(cx + 0.65, 0.35, cz), sw)
			var wq := MeshInstance3D.new()
			var wpl := PlaneMesh.new()
			wpl.size = Vector2(1.0, 1.0)
			wq.mesh = wpl
			var wm := StandardMaterial3D.new()
			wm.albedo_color = Color(0.12, 0.3, 0.45)
			wm.roughness = 0.1
			wq.material_override = wm
			wq.position = Vector3(cx, 0.5, cz)
			root.add_child(wq)
			var lg := Data.build_mat("logs")
			_box(root, Vector3(0.14, 1.5, 0.14), Vector3(cx - 0.65, 1.45, cz), lg)
			_box(root, Vector3(0.14, 1.5, 0.14), Vector3(cx + 0.65, 1.45, cz), lg)
			_box(root, Vector3(1.5, 0.12, 0.12), Vector3(cx, 1.9, cz), lg)
			_roof(root, 1.9, 1.5, 0.6, Vector3(cx, 2.25, cz), Data.build_mat("roof_red"))
		"stall":
			var pk := Data.build_mat("planks")
			for px in [0.2, sz.x - 0.2]:
				for pz in [0.2, sz.y - 0.2]:
					_box(root, Vector3(0.14, 2.0, 0.14), Vector3(px, 1.0, pz), pk)
			_box(root, Vector3(2.6, 0.9, 0.7), Vector3(cx, 0.45, cz + 0.45), pk)
			_roof(root, 3.2, 2.4, 0.7, Vector3(cx, 2.35, cz), Data.build_mat("cloth"))
			var goods := ["apple", "health_potion", "wood", "iron_bar", "gel", "raw_meat"]
			for gi in 3:
				var crate := _box(root, Vector3(0.45, 0.4, 0.45), Vector3(0.5 + gi * 1.0, 0.2, cz - 0.4), pk)
				crate.rotation_degrees.y = 12.0 * gi
			var gp := Node3D.new()
			gp.position = Vector3(cx, 0.92, cz + 0.45)
			root.add_child(gp)
			for gi in 3:
				var id: String = goods[(rec["x"] * 7 + rec["z"] * 3 + gi) % goods.size()]
				if Data.has_sprite("items", id):
					var card := Card.new("items")
					gp.add_child(card)
					card.frame(id)
					card.scale *= 0.45
					card.position = Vector3(-0.8 + gi * 0.8, 0, 0)
					card.set_instance_shader_parameter("billboard", 1.0)
		"waystone":
			_box(root, Vector3(0.6, 0.25, 0.6), Vector3(cx, 0.12, cz), Data.build_mat("stonewall"))
			_box(root, Vector3(0.38, 1.3, 0.38), Vector3(cx, 0.9, cz), Data.build_mat("stonewall"))
			var gem := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(0.32, 0.32, 0.32)
			gem.mesh = b
			var gm := StandardMaterial3D.new()
			gm.albedo_color = Color(0.4, 0.75, 1.0)
			gm.emission_enabled = true
			gm.emission = Color(0.3, 0.7, 1.0)
			gm.emission_energy_multiplier = 3.0
			gem.material_override = gm
			gem.position = Vector3(cx, 2.0, cz)
			gem.rotation_degrees = Vector3(45, 0, 45)
			gem.add_to_group("spin")
			root.add_child(gem)
			var l := OmniLight3D.new()
			l.light_color = Color(0.4, 0.7, 1.0)
			l.omni_range = 6
			l.light_energy = 1.2
			l.position = Vector3(cx, 2.0, cz + 0.3)
			root.add_child(l)
	return root
