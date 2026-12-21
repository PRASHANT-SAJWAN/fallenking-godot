class_name Enemy
extends Entity
## Hostile creature. kind "hop" (slimes), "walk" (zombie, skeleton, wolf) or "fly" (bats).

var type := ""
var d: Dictionary
var lvl := 1
var dmg := 5.0
var speed := 2.0
var xp := 1
var think := 0.0
var dir := Vector2.ZERO
var hop_t := 0.0
var hop := 0.0
var land_t := 0.0
var anim := 0.0
var shoot_t := 2.0
var lunge_t := 0.0
var lunge_cd := 0.0
var slow_t := 0.0
var stun_t := 0.0           # parried: frozen in place, harmless
var boss := false
var boss_name := ""
var boss_def: Dictionary
var home := Vector2.ZERO
var slam_t := 4.0
var slam_wind := 0.0
var flip := false
var sprite := ""
var aggro := false


func setup(m, t: String, level: int) -> void:
	type = t
	d = Data.ENEMIES[t]
	init_visual(m, "chars")
	lvl = level
	var k := 1.0 + 0.4 * (lvl - 1)
	max_hp = d["hp"] * k
	hp = max_hp
	dmg = d["dmg"] * (1.0 + 0.25 * (lvl - 1))
	speed = d["speed"]
	xp = int(d["xp"] * (1.0 + 0.5 * (lvl - 1)))
	radius = d["r"]
	sprite = t
	hop_t = randf_range(0.2, 1.2)
	think = randf()
	body.frame(sprite + "_0")
	set_shadow_size(radius * 2.6)
	if t == "slime_lava":
		body.set_instance_shader_parameter("glow", 0.8)


func tick(dt: float) -> void:
	tick_common(dt)
	if stun_t > 0.0:
		stun_t -= dt
		lift = 0.0
		body.rotation.z = sin(stun_t * 18.0) * 0.12
		if stun_t <= 0.0:
			body.rotation.z = 0.0
		return
	var pl = main.player
	var to: Vector2 = pl.p2() - p2()
	var dist := to.length()
	var spd := speed * (0.5 if slow_t > 0 else 1.0)
	slow_t -= dt
	var range_aggro := 13.0 * (1.5 if main.night > 0.5 else 1.0)
	if boss:
		range_aggro = 16.0 if pl.p2().distance_to(home) < 34.0 else 0.0
	aggro = not pl.dead and dist < range_aggro
	think -= dt
	if think <= 0:
		think = randf_range(1.5, 3.5)
		if not aggro:
			dir = Vector2.from_angle(randf() * TAU) * (0.0 if randf() < 0.4 else 0.45)
	if aggro:
		dir = to.normalized()
	match d["kind"]:
		"hop":
			hop_t -= dt
			if hop > 0:
				hop -= dt
				var hp_ := 1.0 - hop / 0.5
				lift = sin(hp_ * PI) * (0.75 if aggro else 0.35)
				var hit := move_by(dir * spd * 1.9 * dt)
				if hit:
					dir = -dir * 0.5
				if hop <= 0:
					lift = 0.0
					land_t = 0.16
			elif hop_t <= 0 and dir.length() > 0.1:
				hop = 0.5
				hop_t = randf_range(0.7, 1.4) if aggro else randf_range(1.5, 3.0)
			land_t -= dt
			body.frame(sprite + ("_1" if land_t > 0 or (hop <= 0 and hop_t < 0.15) else "_0"))
		"walk":
			var v := dir * spd
			if not aggro:
				v = dir * spd
			if d.get("lunge", false) and aggro:
				lunge_cd -= dt
				if lunge_t > 0:
					lunge_t -= dt
					v = dir * 10.0
				elif dist < 3.2 and lunge_cd <= 0:
					lunge_t = 0.22
					lunge_cd = 1.8
					flash(0.08, Color(1, 0.9, 0.5))
			if d.get("ranged", false) and aggro:
				shoot_t -= dt
				if dist < 6:
					v = -dir * spd * 0.5
				if shoot_t <= 0 and dist < 11:
					shoot_t = randf_range(1.8, 2.6)
					main.spawn_proj("bone", p2() + dir * 0.4, dir, dmg * 0.8, 3.0, 9.0, {"hostile": true})
			if move_by(v * dt) and not aggro:
				dir = -dir
			if v.length() > 0.1:
				anim += dt * 5.0
			body.frame("%s_%d" % [sprite, int(anim) % 2])
		"fly":
			anim += dt * 9.0
			var wob := Vector2(-dir.y, dir.x) * sin(anim * 0.4) * 0.8
			move_by((dir + wob) * spd * dt, true)
			lift = 1.3 + sin(anim * 0.5) * 0.25
			body.frame("%s_%d" % [sprite, int(anim) % 2])
	var sdir := Data.to_screen(dir)
	if absf(sdir.x) > 0.05:
		flip = sdir.x < 0
	plane.scale.x = (-1.0 if flip else 1.0) * vis_scale
	if not pl.dead and dist < radius + pl.radius + 0.2 and absf(lift) < 1.6 * vis_scale:
		pl.hurt(dmg, to.normalized())
	if boss:
		_boss_tick(dt, pl, to, dist)
	elif dist > 75:
		main.despawn(self)


## Turn this creature into its region's boss: bigger, tougher, tinted, and tied to its lair.
func make_boss(def: Dictionary, lair: Vector2) -> void:
	boss = true
	boss_def = def
	boss_name = def["name"]
	home = lair
	max_hp *= def["hp"]
	hp = max_hp
	dmg *= def["dmg"]
	xp = int(def["xp"])
	vis_scale = def["scale"]
	radius *= 1.0 + (vis_scale - 1.0) * 0.55
	speed *= 0.85
	set_shadow_size(radius * 2.6)
	body.set_tint(def["tint"])


# Bosses stay near their lair, and every few seconds wind up a ground slam that hits
# everything around them (the forcefield can block or parry it).
func _boss_tick(dt: float, pl, to: Vector2, dist: float) -> void:
	if p2().distance_to(home) > 26.0 and not aggro:
		dir = (home - p2()).normalized()
	if dist > 95.0:
		main.despawn(self)
		return
	if slam_wind > 0.0:
		slam_wind -= dt
		body.rotation.z = sin(slam_wind * 40.0) * 0.06
		if slam_wind <= 0.0:
			body.rotation.z = 0.0
			main.shake(0.35)
			main.fx.ring(global_position, Color(1, 0.6, 0.3))
			main.fx.burst(global_position + Vector3(0, 0.3, 0), Color(0.8, 0.7, 0.55), 24, 6.0)
			if not pl.dead and dist < 3.2 + radius:
				pl.hurt(dmg * 1.2, to.normalized())
		return
	slam_t -= dt
	if aggro and slam_t <= 0.0 and dist < 5.0 + radius:
		slam_t = randf_range(3.5, 5.0)
		slam_wind = 0.7
		flash(0.7, Color(1, 0.5, 0.3))
		main.popup_world(global_position + Vector3(0, hit_height() + 0.6, 0), "!", Color(1, 0.5, 0.3))


func on_hurt() -> void:
	hop_t = minf(hop_t, 0.3)
	think = 0.0
