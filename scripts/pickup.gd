class_name Pickup
extends Entity
## An item lying in the world. Pops out, bobs, then flies to the player when close.

var id := ""
var n := 1
var t := 0.0
var vel := Vector3.ZERO
var delay := 0.5


func setup(m, item: String, count: int, pos: Vector3) -> void:
	init_visual(m, "items")
	id = item
	n = count
	body.frame(item)
	body.scale *= 0.5
	set_shadow_size(0.45)
	position = Vector3(pos.x, 0, pos.z)
	lift = maxf(0.3, pos.y)
	var a := randf() * TAU
	vel = Vector3(cos(a) * randf_range(1.0, 2.5), randf_range(3.0, 5.0), sin(a) * randf_range(1.0, 2.5))
	if Data.ITEMS[id]["rarity"] >= 2:
		body.set_instance_shader_parameter("glow", 0.6)


func tick(dt: float) -> void:
	t += dt
	delay -= dt
	if vel != Vector3.ZERO:
		move_by(Vector2(vel.x, vel.z) * dt)
		lift += vel.y * dt
		vel.y -= 18.0 * dt
		if lift <= 0.15:
			lift = 0.15
			vel = Vector3.ZERO
	else:
		lift = 0.18 + sin(t * 3.0) * 0.08
	tick_common(dt)
	var pl = main.player
	if delay > 0 or pl.dead:
		return
	var to: Vector2 = pl.p2() - p2()
	var dist := to.length()
	if dist < 2.6 and Game.can_fit(id):
		position += Vector3(to.x, 0, to.y).normalized() * minf(dist, (14.0 - dist * 3.0) * dt)
		if dist < 0.45:
			var left := Game.add_item(id, n)
			if left == 0:
				main.pickups.erase(self)
				queue_free()
			else:
				n = left
	if t > 600:
		main.pickups.erase(self)
		queue_free()
