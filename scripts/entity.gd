class_name Entity
extends Node3D
## Base for everything that moves on the tile grid: circle collision against the world,
## an upright sprite plane (stretched so pixels read square through the tilted camera),
## hit flash, knockback and hop height.

var main: Variant = null
var world: World = null
var radius := 0.3
var hp := 10.0
var max_hp := 10.0
var kb := Vector2.ZERO
var plane := Node3D.new()
var body: Card
var flash_t := 0.0
var flash_col := Color.WHITE
var dead := false
var vis_scale := 1.0         # sprite size multiplier (bosses)
var lift := 0.0
var hp_bar_t := 0.0
var shadow: MeshInstance3D

static var _shadow_mesh: QuadMesh
static var _shadow_mat: StandardMaterial3D


func init_visual(m, atlas := "chars") -> void:
	main = m
	world = m.world
	plane.scale = Vector3(1, Data.SV, 1)
	add_child(plane)
	body = Card.new(atlas)
	plane.add_child(body)
	if _shadow_mesh == null:
		_shadow_mesh = QuadMesh.new()
		_shadow_mesh.orientation = PlaneMesh.FACE_Y
		_shadow_mat = StandardMaterial3D.new()
		_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var g := GradientTexture2D.new()
		g.fill = GradientTexture2D.FILL_RADIAL
		g.fill_from = Vector2(0.5, 0.5)
		g.fill_to = Vector2(1.0, 0.5)
		var gr := Gradient.new()
		gr.set_color(0, Color(0, 0, 0, 0.3))
		gr.set_color(1, Color(0, 0, 0, 0))
		g.gradient = gr
		_shadow_mat.albedo_texture = g
	shadow = MeshInstance3D.new()
	shadow.mesh = _shadow_mesh
	shadow.material_override = _shadow_mat
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.position.y = 0.03
	add_child(shadow)
	set_shadow_size(radius * 2.4)


func _process(_dt: float) -> void:
	# sprite planes always turn to face the orbiting camera
	plane.rotation.y = Data.cam_yaw
	plane.scale.y = Data.SV * vis_scale
	plane.scale.z = vis_scale


## Half-width of the 3D hit box on the ground: at least the collision circle, and wide
## enough to cover the sprite, so a hit that looks like it lands does land.
func hit_half() -> float:
	return maxf(radius, absf(body.scale.x) * 0.36 * vis_scale)


## Height of the hit box, from the feet (plus any hop or flight lift) to the top of the sprite.
func hit_height() -> float:
	return body.scale.y * Data.SV * 0.9 * vis_scale


func hit_aabb() -> AABB:
	var h := hit_half()
	return AABB(global_position + Vector3(-h, lift, -h), Vector3(h * 2.0, hit_height(), h * 2.0))


func set_shadow_size(w: float) -> void:
	shadow.scale = Vector3(w, 1, w * 0.6)


func p2() -> Vector2:
	return Vector2(position.x, position.z)


func move_by(d: Vector2, ignore_walls := false) -> bool:
	var hit := false
	if d.x != 0.0:
		var nx := position.x + d.x
		if ignore_walls or not world.blocked(nx, position.z, radius):
			position.x = nx
		else:
			hit = true
	if d.y != 0.0:
		var nz := position.z + d.y
		if ignore_walls or not world.blocked(position.x, nz, radius):
			position.z = nz
		else:
			hit = true
	return hit


func flash(t := 0.12, col := Color.WHITE) -> void:
	flash_t = t
	flash_col = col
	body.set_flash(1.0, col)


func tick_common(dt: float) -> void:
	if flash_t > 0.0:
		flash_t -= dt
		if flash_t <= 0.0:
			body.set_flash(0.0)
	if hp_bar_t > 0.0:
		hp_bar_t -= dt
	if kb.length_squared() > 0.0001:
		move_by(kb * dt)
		kb = kb.move_toward(Vector2.ZERO, dt * 30.0)
	var gy := world.surface_y(position.x, position.z)
	position.y = lerpf(position.y, gy, minf(1.0, dt * 12.0))
	plane.position.y = lift
