class_name Bird
extends Node3D
## Птица в небе: кружит, машет крыльями, с неё можно добыть перо.

var kind := "crow"
var dead := false
var _w: Array[Node3D] = []
var _a := 0.0
var _r := 12.0
var _h := 12.0
var _c := Vector3.ZERO
var _s := 1.0
var _fall := Vector3.ZERO


func setup(k: String, c: Vector3) -> void:
	kind = k
	_c = c
	_a = randf() * TAU
	_r = randf_range(8.0, 24.0)
	_h = randf_range(8.0, 22.0) + (16.0 if k == "eagle" else 0.0)
	_s = randf_range(0.7, 1.2) * (1.0 if randf() < 0.5 else -1.0)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	G.model("a_%s_body" % k, self, false)
	for s: float in [1.0, -1.0]:
		var n := Node3D.new()
		n.scale.x = s
		add_child(n)
		var m := G.model("a_%s_wing" % k, n, false)
		if s < 0.0:
			m.material_override = G.mat("solid:flip")
		_w.append(n)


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
	var p := _c + Vector3(cos(_a) * _r, _h + sin(_a * 2.3) * 1.6, sin(_a) * _r)
	var v := p - global_position
	global_position = p
	if v.length() > 0.001 and absf(v.normalized().y) < 0.9:
		global_basis = Basis.looking_at(v.normalized()) * Basis(Vector3.BACK, 0.35 * signf(_s))
	var glide := kind == "eagle" or sin(_a * 3.0) > 0.4
	var f := sin(Time.get_ticks_msec() * (0.018 if kind != "eagle" else 0.006) + _r) * (0.12 if glide else 0.75)
	_w[0].rotation.z = f
	_w[1].rotation.z = -f


func hurt(_dmg: float, _from: Vector3, _who: Node3D) -> void:
	dead = true
