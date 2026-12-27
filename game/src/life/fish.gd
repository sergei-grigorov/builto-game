class_name Fish
extends Node3D
## Рыба: плавает косяком за вожаком, шарахается, акула кусается.

var kind := "perch"
var shark := false
var dead := false
var _goal := Vector3.ZERO
var _t := 0.0
var _v := Vector3.ZERO
var _hp := 1.0
var _bite := 0.0
var model := ""  # рисует её Flock, всех рыб разом
var size := Basis.IDENTITY
var _acc := 0.0
var _lead: Fish  # за кем плывём; у вожака пусто
var _place := Vector3.ZERO  # своё место в косяке
var _check := 0.0
var _low := -999.0
var _top := 0.0
var _out := Vector3.ZERO  # прочь от борта: сквозь корпус не плавают


func setup(k: String, lead: Fish = null) -> void:
	kind = k
	_lead = lead
	_place = Vector3(G.rng.randf_range(-0.9, 0.9), G.rng.randf_range(-0.45, 0.45), G.rng.randf_range(-0.9, 0.9))
	_check = G.rng.randf() * 0.3
	shark = k == "shark"
	_hp = 90.0 if shark else 1.0
	model = "a_shark" if shark else "a_fish_" + k
	if not shark:
		size = Basis.from_scale(Vector3.ONE * G.rng.randf_range(1.25, 1.75))
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(dt: float) -> void:
	var p := G.player
	var d := global_position.distance_to(p.global_position)
	_acc += dt
	if d > 6.0 and not (shark and p.in_water) and (Engine.get_process_frames() + get_instance_id()) % 6 != 0 and _acc < 0.2 and Creature.unseen(self):
		return  # за спиной плывёт теми же путями, только шаги реже
	dt = _acc
	_acc = 0.0
	_t -= dt
	if _t < 0.0:
		_t = G.rng.randf_range(1.5, 4.0)
		var a := G.rng.randf() * TAU
		_goal = global_position + Vector3(cos(a), G.rng.randf_range(-0.25, 0.25), sin(a)) * G.rng.randf_range(2.0, 7.0)
	var sp := 0.9 if not shark else 2.2
	if _lead != null and is_instance_valid(_lead):
		_goal = _lead.global_position + _lead._v * 0.8 + _place
		sp = clampf(global_position.distance_to(_goal) * 1.4, 0.5, 2.4)
	if shark and p.in_water and d < 26.0 and not p.dead:
		_goal = p.global_position + Vector3(0, 0.7, 0)
		sp = 5.2
		_bite -= dt
		if d < 2.0 and _bite < 0.0:
			_bite = 1.6
			p.hurt(24.0, Lang.t("растерзала акула"))
	elif not shark and d < 3.0:
		_goal = global_position + (global_position - p.global_position)
		sp = 3.6
	# Дно и поверхность проверяем несколько раз в секунду, а не каждый кадр: рыб много.
	_check -= dt
	if _check < 0.0:
		_check = 0.25
		var to := _goal if _lead == null else global_position + _v * 0.6
		var l := G.water.level(to)
		var floor_y := G.world.surface(to.x, to.z, 6.0)
		if l < -900.0 or l - floor_y < 0.7:
			_v = -_v
			_goal = global_position + _v * 3.0
			_t = 1.5
			_low = -999.0
		else:
			_low = floor_y + 0.35
			_top = l - 0.35
		_out = _under(to)
	if _out != Vector3.ZERO:
		_goal = global_position + _out
		sp = 3.6
	if _low > -900.0:
		_goal.y = clampf(_goal.y, _low, maxf(_low, _top))
	var dir := (_goal - global_position)
	if dir.length() > 0.2:
		_v = _v.lerp(dir.normalized() * sp, 1.0 - exp(-dt * 2.4))
	global_position += _v * dt
	if _v.length() > 0.05:
		var b := Basis.looking_at(_v.normalized() if absf(_v.normalized().y) < 0.95 else Vector3.FORWARD)
		global_basis = b * Basis(Vector3.UP, sin(Time.get_ticks_msec() * 0.012 * (1.0 + _v.length()) + get_instance_id() % 9) * 0.16)


## Впереди корпус судна: куда от него свернуть, вбок и вниз под киль. Ноль - путь чист.
func _under(to: Vector3) -> Vector3:
	for n in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v == null or v.global_position.distance_squared_to(to) > v._len * v._len * 0.5:
			continue
		if v.keeps_dry(to) or v.keeps_dry(global_position):
			var side := v.to_local(global_position).x
			return v.global_basis.x * (3.0 if side >= 0.0 else -3.0) + Vector3(0, -2.0, 0)
	return Vector3.ZERO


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
