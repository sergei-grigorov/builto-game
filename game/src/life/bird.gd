class_name Bird
extends Node3D
## Птица в небе: кружит, машет крыльями, с неё можно добыть перо.

var kind := "crow"
var dead := false
var body := ""  # модели; рисует их Flock, всех птиц разом
var wing := ""
var flap := 0.0  # насколько подняты крылья
var _a := 0.0
var _r := 12.0
var _h := 12.0
var _c := Vector3.ZERO
var _s := 1.0
var _fall := Vector3.ZERO
var _off := 1.0  # 1 - ещё далеко в небе, 0 - кружит на месте
var _side := Vector3.ZERO  # откуда прилетела и куда улетит
var _gone := false

const LONG := 190.0


func setup(k: String, c: Vector3) -> void:
	kind = k
	_c = c
	var s := randf() * TAU
	_side = Vector3(cos(s), 0.25, sin(s)) * LONG
	_a = randf() * TAU
	_r = randf_range(8.0, 24.0)
	_h = randf_range(8.0, 22.0) + (16.0 if k == "eagle" else 0.0)
	_s = randf_range(0.7, 1.2) * (1.0 if randf() < 0.5 else -1.0)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	body = "a_%s_body" % k
	wing = "a_%s_wing" % k


func _process(dt: float) -> void:
	if dead:
		_fall.y -= 9.8 * dt
		global_position += _fall * dt
		rotation.x += dt * 5.0
		if global_position.y < G.world.top(global_position.x, global_position.z) + 0.1:
			G.loose.drop({"id": "feather", "n": 3}, global_position + Vector3(0, 0.3, 0))
			G.loose.drop({"id": "poultry", "n": 1}, global_position + Vector3(0, 0.3, 0))
			G.fauna.birds.erase(self)
			queue_free()
		return
	_a += dt * _s * 7.0 / _r
	_off = clampf(_off + (dt if _gone else -dt) / 17.0, 0.0, 1.0)
	if _gone and _off >= 1.0:
		G.fauna.birds.erase(self)
		queue_free()
		return
	var p := _side * _off + _c + Vector3(cos(_a) * _r, _h + sin(_a * 2.3) * 1.6, sin(_a) * _r)
	var v := p - global_position
	global_position = p
	if v.length() > 0.001 and absf(v.normalized().y) < 0.9:
		global_basis = Basis.looking_at(v.normalized()) * Basis(Vector3.BACK, 0.35 * signf(_s))
	var glide := kind == "eagle" or sin(_a * 3.0) > 0.4
	flap = sin(Time.get_ticks_msec() * (0.018 if kind != "eagle" else 0.006) + _r) * (0.12 if glide else 0.75)


## Пора на покой: улетает за край неба.
func leave() -> void:
	_gone = true


func hurt(_dmg: float, _from: Vector3, _who: Node3D) -> void:
	dead = true
