class_name Card
extends MeshInstance3D
## An upright pixel-art sprite. Origin is bottom-centre (or centre when `centered`).

var atlas := "chars"
var cur := ""
var cur_flip := false
var centered := false


func _init(atlas_name := "chars", is_centered := false) -> void:
	atlas = atlas_name
	centered = is_centered
	mesh = Data.card_quad_center if centered else Data.card_quad
	material_override = Data.card_mat(atlas)


func frame(key: String, flip := false) -> void:
	if key != cur:
		cur = key
		var r := Data.rect(atlas, key)
		var sz := Data.atlas_size(atlas)
		set_instance_shader_parameter("region", Vector4(r.position.x / sz.x, r.position.y / sz.y, r.size.x / sz.x, r.size.y / sz.y))
		scale = Vector3(r.size.x / 16.0, r.size.y / 16.0, 1.0)
	if flip != cur_flip:
		cur_flip = flip
		set_instance_shader_parameter("flip", 1.0 if flip else 0.0)


func set_flash(v: float, col := Color.WHITE) -> void:
	set_instance_shader_parameter("flash", v)
	set_instance_shader_parameter("flash_color", col)


func set_tint(c: Color) -> void:
	set_instance_shader_parameter("tint", c)
