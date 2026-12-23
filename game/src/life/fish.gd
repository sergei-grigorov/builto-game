class_name Fish
extends Node3D
## Рыба: плавает косяком, шарахается, акула кусается.

var kind := "perch"
var shark := false
var dead := false
var _goal := Vector3.ZERO
var _t := 0.0
var _v := Vector3.ZERO
var _hp := 1.0
var _bite := 0.0
var _m: Node3D


func setup(k: String) -> void:
	kind = k
	shark = k == "shark"
	_hp = 90.0 if shark else 1.0
	_m = G.model("a_shark" if shark else "a_fish_" + k, self, false)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(dt: float) -> void:
	_t -= dt
	var p := G.player
	var d := global_position.distance_to(p.global_position)
	if _t < 0.0:
		_t = G.rng.randf_range(1.5, 4.0)
		var a := G.rng.randf() * TAU
		_goal = global_position + Vector3(cos(a), G.rng.randf_range(-0.25, 0.25), sin(a)) * G.rng.randf_range(2.0, 7.0)
	var sp := 0.9 if not shark else 2.2
	if shark and p.in_water and d < 26.0 and not p.dead:
		_goal = p.global_position + Vector3(0, 0.7, 0)
		sp = 5.2
		_bite -= dt
		if d < 2.0 and _bite < 0.0:
			_bite = 1.6
			p.hurt(24.0, "растерзала акула")
	elif not shark and d < 3.0:
		_goal = global_position + (global_position - p.global_position)
		sp = 3.6
	var l := G.water.level(_goal)
	var floor_y := G.world.surface(_goal.x, _goal.z, 6.0)
	if l < -900.0 or l - floor_y < 0.7:
		_goal = global_position - _v
		_t = 1.5
	else:
		_goal.y = clampf(_goal.y, floor_y + 0.35, l - 0.35)
	var dir := (_goal - global_position)
	if dir.length() > 0.2:
		_v = _v.lerp(dir.normalized() * sp, 1.0 - exp(-dt * 2.4))
	global_position += _v * dt
	if _v.length() > 0.05:
		var b := Basis.looking_at(_v.normalized() if absf(_v.normalized().y) < 0.95 else Vector3.FORWARD)
		global_basis = b * Basis(Vector3.UP, sin(Time.get_ticks_msec() * 0.012 * (1.0 + _v.length()) + get_instance_id() % 9) * 0.16)


func hurt(dmg: float, _from: Vector3, _who: Node3D) -> void:
	_hp -= dmg
	if _hp <= 0.0:
		caught(G.player)


func caught(p: Player) -> void:
	if shark:
		_hp -= 34.0
		Fx.burst(global_position, Color("a8332a"), 10, 1.5)
		if _hp > 0.0:
			return
		p.bag.gain({"id": "meat", "n": 6}, global_position)
	else:
		p.bag.gain({"id": "fish_" + kind, "n": 1}, global_position)
	G.snd.at("splash2", global_position)
	G.fauna.fishes.erase(self)
	queue_free()
