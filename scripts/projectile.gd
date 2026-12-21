class_name Projectile
extends Entity
## Arrows, magic bolts, blood crescents, boomerangs, yoyos and enemy bones.

var kind := ""
var dir := Vector2.RIGHT
var speed := 10.0
var dmg := 5.0
var knock := 3.0
var life := 2.0
var hostile := false
var pierce := 1
var hits := {}
var owner_p: Variant = null
var rng := 6.0
var returning := false
var travelled := 0.0
var spin := 0.0
var item := ""
var hit_cd := {}
var light: OmniLight3D


func setup(m, k: String, pos: Vector2, d: Vector2, damage: float, kbk: float, spd: float, opts: Dictionary) -> void:
	main = m
	world = m.world
	kind = k
	dir = d.normalized()
	dmg = damage
	knock = kbk
	speed = spd
	hostile = opts.get("hostile", false)
	owner_p = opts.get("owner")
	rng = opts.get("range", 6.0)
	item = opts.get("item", "")
	position = Vector3(pos.x, 0, pos.y)
	plane.scale = Vector3(1, Data.SV, 1)
	add_child(plane)
	var atlas := "items" if k in ["boomerang", "yoyo"] else "fx"
	body = Card.new(atlas, true)
	plane.add_child(body)
	lift = 0.9
	radius = 0.25
	var glow := 0.0
	var lc := Color.BLACK
	match k:
		"arrow":
			body.frame("arrow")
			life = 1.4
		"fire":
			body.frame("bolt_fire")
			glow = 2.5
			lc = Color(1, 0.5, 0.2)
		"ice":
			body.frame("bolt_ice")
			glow = 2.0
			lc = Color(0.5, 0.8, 1)
			pierce = 3
		"arcane":
			body.frame("bolt_arcane")
			glow = 2.2
			lc = Color(0.7, 0.4, 1)
			life = 2.5
		"blood":
			body.frame("slash")
			body.set_tint(Color(1, 0.25, 0.25))
			glow = 1.8
			lc = Color(1, 0.2, 0.2)
			pierce = 6
			life = 0.45
			radius = 0.7
		"bone":
			body.frame("bone")
			life = 2.0
		"boomerang":
			body.frame(item)
			body.scale *= 0.7
			life = 6.0
			pierce = 99
		"yoyo":
			body.frame(Game.selected_id() if Game.selected_id() != "" else "wood_yoyo")
			body.scale *= 0.55
			life = 999.0
			pierce = 999
			radius = 0.45
	if glow > 0:
		body.set_instance_shader_parameter("glow", glow)
		light = OmniLight3D.new()
		light.light_color = lc
		light.omni_range = 3.5
		light.light_energy = 1.5
		light.position.y = 0.9
		add_child(light)
	var la := Data.screen_angle(dir)
	body.rotation.z = la
	body.position.y = 0.0


func tick(dt: float) -> void:
	life -= dt
	if life <= 0:
		_end()
		return
	plane.position.y = lift
	var la := Data.screen_angle(dir)
	match kind:
		"boomerang":
			spin += dt * 22.0
			body.rotation.z = spin
			if not returning:
				travelled += speed * dt
				if travelled >= rng:
					returning = true
			if returning:
				var to: Vector2 = owner_p.p2() - p2()
				if to.length() < 0.7:
					owner_p.boomer = null
					queue_free()
					main.projs.erase(self)
					return
				dir = to.normalized()
				hits.clear()
			var nxt := p2() + dir * speed * dt
			if not returning and world.blocked(nxt.x, nxt.y, 0.15):
				returning = true
			position = Vector3(nxt.x, position.y, nxt.y)
		"yoyo":
			spin += dt * 30.0
			body.rotation.z = spin
			var holding: bool = Input.is_action_pressed("use") and Data.ITEMS.get(Game.selected_id(), {}).get("style", "") == "yoyo" and not owner_p.dead
			var target: Vector2
			if holding and not returning:
				target = owner_p.aim_point(rng)
			else:
				returning = true
				target = owner_p.p2()
				if p2().distance_to(target) < 0.8:
					owner_p.yoyo = null
					queue_free()
					main.projs.erase(self)
					return
			var to: Vector2 = target - p2()
			var vel := to.normalized() * minf(to.length() * 9.0, speed * (1.6 if returning else 1.0))
			position += Vector3(vel.x, 0, vel.y) * dt
			for k in hit_cd.keys():
				hit_cd[k] -= dt
				if hit_cd[k] <= 0:
					hit_cd.erase(k)
		"arcane":
			var best: Variant = null
			var bd := 9.0
			for e in main.enemies:
				var dd: float = e.p2().distance_to(p2())
				if dd < bd:
					bd = dd
					best = e
			if best:
				dir = dir.lerp((best.p2() - p2()).normalized(), minf(1.0, dt * 4.0)).normalized()
			body.rotation.z = la
			_fly(dt)
		"bone":
			body.rotation.z += dt * 12.0
			_fly(dt)
		_:
			body.rotation.z = la
			_fly(dt)
	if not is_inside_tree():
		return
	_collide()


func _fly(dt: float) -> void:
	var nxt := p2() + dir * speed * dt
	if kind != "blood" and world.blocked(nxt.x, nxt.y, 0.08):
		_end()
		return
	position = Vector3(nxt.x, position.y, nxt.y)
	if kind == "blood":
		body.set_tint(Color(1, 0.25, 0.25, clampf(life / 0.2, 0.0, 1.0)))


func _collide() -> void:
	if hostile:
		var pl = main.player
		if not pl.dead and pl.p2().distance_to(p2()) < pl.radius + radius:
			pl.hurt(dmg, dir)
			_end()
		return
	for e in main.hittables():
		if e.dead or hits.has(e) or hit_cd.has(e):
			continue
		if e.p2().distance_to(p2()) < e.hit_half() + radius:
			main.damage(e, dmg, dir * knock, owner_p if owner_p else main.player)
			if kind == "yoyo":
				hit_cd[e] = 0.28
			else:
				hits[e] = true
			if kind == "ice":
				e.set("slow_t", 2.0)
			pierce -= 1
			if pierce <= 0:
				_end()
				return


func _end() -> void:
	if not is_inside_tree():
		return
	var pos := global_position + Vector3(0, lift, 0)
	match kind:
		"fire":
			main.fx.burst(pos, Color(1, 0.5, 0.15), 22, 5.0)
			main.fx.flash_light(pos, Color(1, 0.5, 0.2), 3.0)
			for e in main.hittables():
				if not hits.has(e) and e.p2().distance_to(p2()) < 1.8:
					main.damage(e, dmg * 0.6, (e.p2() - p2()).normalized() * knock, main.player)
			main.shake(0.12)
		"ice":
			main.fx.burst(pos, Color(0.6, 0.9, 1), 10, 3.0)
		"arcane":
			main.fx.burst(pos, Color(0.7, 0.4, 1), 12, 3.5)
		"arrow", "bone":
			main.fx.burst(pos, Color(0.7, 0.6, 0.45), 4, 2.0)
		"boomerang":
			if owner_p:
				owner_p.boomer = null
		"yoyo":
			if owner_p:
				owner_p.yoyo = null
	main.projs.erase(self)
	queue_free()
