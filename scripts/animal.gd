class_name Animal
extends Entity
## Livestock. Wander, flee when hurt. Cows give milk, sheep give wool, chickens lay eggs,
## and a wild horse can be tamed with an apple and then ridden (E).

var type := ""
var d: Dictionary
var think := 0.0
var dir := Vector2.ZERO
var anim := 0.0
var flip := false
var moving := false
var flee_t := 0.0
var tamed := false
var ridden := false
var milk_t := 0.0
var wool_t := 0.0
var egg_t := 0.0


func setup(m, t: String) -> void:
	type = t
	d = Data.ANIMALS[t]
	init_visual(m, "chars")
	max_hp = d["hp"]
	hp = max_hp
	radius = d["r"]
	egg_t = randf_range(40, 120)
	set_shadow_size(radius * 2.8)
	_frame()


func sprite_key() -> String:
	if type == "horse" and tamed:
		return "horsesaddle"
	if type == "sheep" and wool_t > 0:
		return "sheepsheared"
	return type


func _frame() -> void:
	body.frame("%s_%d" % [sprite_key(), int(anim) % 2 if moving else 0])


func tick(dt: float) -> void:
	tick_common(dt)
	milk_t -= dt
	wool_t -= dt
	if ridden:
		if moving:
			anim += dt * 10.0
		plane.scale.x = -1.0 if flip else 1.0
		_frame()
		return
	think -= dt
	flee_t -= dt
	if think <= 0:
		think = randf_range(2.0, 5.0)
		dir = Vector2.ZERO if randf() < 0.45 else Vector2.from_angle(randf() * TAU)
	var spd: float = d["speed"]
	var v := dir * spd * 0.5
	if flee_t > 0:
		var away: Vector2 = p2() - main.player.p2()
		v = away.normalized() * spd * 2.4
	if tamed and not ridden:
		var to: Vector2 = main.player.p2() - p2()
		if to.length() > 6:
			v = to.normalized() * spd * 1.6
		elif to.length() < 3 and flee_t <= 0:
			v = Vector2.ZERO
	moving = v.length() > 0.05
	if moving:
		if move_by(v * dt):
			dir = -dir
		anim += dt * (4.0 + v.length())
		var sv := Data.to_screen(v)
		if absf(sv.x) > 0.05:
			flip = sv.x < 0
	plane.scale.x = -1.0 if flip else 1.0
	_frame()
	if type == "chicken":
		egg_t -= dt
		if egg_t <= 0:
			egg_t = randf_range(80, 160)
			main.drop_item("egg", 1, global_position + Vector3(0, 0.3, 0))
	if not tamed and p2().distance_to(main.player.p2()) > 80:
		main.despawn(self)


func on_hurt() -> void:
	flee_t = 4.0


## Called when the player presses E nearby. Returns a short message.
func interact(p) -> String:
	match type:
		"cow":
			if milk_t > 0:
				return "The cow needs time to make more milk"
			milk_t = 120.0
			Game.add_item("milk", 1)
			return ""
		"sheep":
			if wool_t > 0:
				return "This sheep has been sheared"
			wool_t = 180.0
			Game.add_item("wool", randi_range(1, 3))
			_frame()
			return ""
		"chicken":
			return "Chickens lay eggs over time"
		"horse":
			if not tamed:
				if Game.count("apple") <= 0:
					return "Wild horses trust whoever brings apples"
				Game.remove_item("apple", 1)
				tamed = true
				flee_t = 0
				main.fx.burst(global_position + Vector3(0, 1.2, 0), Color(1, 0.5, 0.6), 18, 3.0)
				_frame()
				return "Tamed! Press E to ride"
			p.mount_horse(self)
			return ""
	return ""


func prompt() -> String:
	match type:
		"cow": return "Milk cow"
		"sheep": return "Shear sheep"
		"horse": return "Ride horse" if tamed else "Tame horse (apple)"
	return ""
