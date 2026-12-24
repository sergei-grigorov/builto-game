class_name SeaBeast
extends Node3D
## Морской гад из брусков, как и все звери: кит всплывает и пускает фонтан, акула кружит, змей обвивает судно, спрут хватает его
## щупальцами и ломает борт, пока не отобьёшься стрелами, копьём или ядром.

const HP: Dictionary = {"whale": 900.0, "shark": 160.0, "serpent": 420.0, "kraken": 620.0}
const NAMES: Dictionary = {"whale": "Кит", "shark": "Большая акула", "serpent": "Морской змей", "kraken": "Спрут"}

var kind := "whale"
var prey: Vehicle = null
var hp := 100.0
var angry := false
var _parts: Array[MeshInstance3D] = []  # звенья тела от головы
var _arms: Array = []  # щупальца: списки звеньев
var _trail: Array[Vector3] = []
var _t := 0.0
var _a := 0.0
var _spout := 6.0
var _hit := 6.0
var _dive := 0.0
var _said := false
var _hurt := 0.0


func _ready() -> void:
	hp = HP[kind]
	_a = G.rng.randf() * TAU
	match kind:
		"whale":
			_body([[1.5, 1.7, 1.5], [2.1, 2.3, 1.9], [2.4, 2.5, 2.0], [2.2, 2.2, 1.9], [1.7, 1.6, 1.8], [1.0, 0.95, 1.7], [0.55, 0.5, 1.3]], Color(0.30, 0.36, 0.45), Color(0.86, 0.86, 0.84), true)
		"shark":
			_body([[0.45, 0.42, 0.8], [0.72, 0.75, 0.9], [0.78, 0.82, 0.9], [0.62, 0.62, 0.9], [0.36, 0.38, 0.8], [0.18, 0.22, 0.7]], Color(0.42, 0.47, 0.53), Color(0.88, 0.88, 0.86), true)
		"serpent":
			var s := [[0.95, 0.75, 1.5]]
			for i in 15:
				var k := 1.0 - i / 16.0
				s.append([0.75 * k + 0.12, 0.80 * k + 0.12, 1.25])
			_body(s, Color(0.25, 0.46, 0.38), Color(0.80, 0.78, 0.55), false)
		"kraken":
			_body([[3.0, 3.2, 3.0], [2.1, 2.0, 1.9]], Color(0.56, 0.24, 0.26), Color(0.78, 0.46, 0.40), false)
			for i in 9:
				var arm: Array[MeshInstance3D] = []
				for j in 9:
					var k := 1.0 - j / 9.6
					arm.append(_box(Vector3(0.72 * k + 0.08, 0.72 * k + 0.08, 1.24), Color(0.56, 0.24, 0.26), Color(0.85, 0.55, 0.48)))
				_arms.append(arm)


func _box(size: Vector3, top: Color, low: Color) -> MeshInstance3D:
	var s := Shaped.Soup.new()
	Shaped._beam(s, PackedVector3Array([Vector3(0, 0, -size.z * 0.5), Vector3(0, 0, size.z * 0.5)]), [Vector3(size.x * 0.5, 0, 0), Vector3(size.x * 0.5, 0, 0)], [Vector3(0, size.y * 0.5, 0), Vector3(0, size.y * 0.5, 0)], top, 0.0)
	for i in s.v.size():
		if s.n[i].y < -0.5:
			s.c[i] = low
	var m := MeshInstance3D.new()
	m.mesh = Shaped.to_mesh(s)
	m.material_override = G.mat("solid")
	m.top_level = true
	Shade.cast(m, false)
	add_child(m)
	return m


func _body(list: Array, top: Color, low: Color, fins: bool) -> void:
	for i in list.size():
		var q: Array = list[i]
		var m := _box(Vector3(q[0], q[1], q[2]), top * (1.0 - 0.02 * i), low)
		_parts.append(m)
		if i == 0:
			for e: float in [-1.0, 1.0]:
				var eye := _box(Vector3(0.10, 0.16, 0.16) * maxf(0.7, float(q[0]) * 0.6), Color(0.96, 0.96, 0.92) if kind != "whale" else Color(0.1, 0.1, 0.12), Color(0.1, 0.1, 0.12))
				eye.top_level = false
				remove_child(eye)
				m.add_child(eye)
				eye.position = Vector3(float(q[0]) * 0.5 * e, float(q[1]) * 0.12, -float(q[2]) * 0.18)
		if fins and i == 2:
			for e: float in [-1.0, 1.0]:
				_fin(m, Vector3(float(q[0]) * 0.75 * e, -float(q[1]) * 0.25, 0.2), Vector3(float(q[0]) * 0.75, 0.10 * float(q[1]), float(q[2]) * 0.6), top)
			if kind == "shark":
				_fin(m, Vector3(0, float(q[1]) * 0.75, 0.1), Vector3(0.10, float(q[1]) * 0.8, 0.5), top)
		if fins and i == list.size() - 1:
			_fin(m, Vector3(0, 0, float(q[2]) * 0.6), Vector3(float(list[1][0]) * 1.3, 0.14, 0.9) if kind == "whale" else Vector3(0.10, 1.1, 0.5), top)
		if kind == "serpent" and i > 0 and i < 13:
			_fin(m, Vector3(0, float(q[1]) * 0.62, 0), Vector3(0.10, 0.42 * (1.0 - i / 16.0) + 0.08, 0.6), Color(0.72, 0.36, 0.22))


func _fin(on: Node3D, at: Vector3, size: Vector3, c: Color) -> void:
	var f := _box(size, c * 0.92, c)
	f.top_level = false
	remove_child(f)
	on.add_child(f)
	f.position = at


func title() -> String:
	return NAMES[kind]


func gored(dmg: float) -> void:
	hp -= dmg
	angry = true
	_hurt = 0.4
	_dive = maxf(_dive, 2.0)
	Fx.splash(global_position, 1.4)
	G.snd.any("splash", 3, global_position, 0.0)
	if hp <= 0.0:
		G.say("%s: побеждён" % title() if kind != "kraken" else "Спрут разжал щупальца и ушёл на дно", "ok")
		if kind != "whale":
			for i in 3:
				G.loose.drop({"id": "meat", "n": 4}, Vector3(global_position.x, 0.4, global_position.z) + Vector3(i - 1, 0, 0))
		queue_free()
	elif kind == "kraken" and hp < HP.kraken * 0.45:
		G.say("Спрут получил своё и уходит на глубину", "ok")
		queue_free()


## Пересекает ли выстрел тело.
func crossed(a: Vector3, b: Vector3) -> bool:
	for m: MeshInstance3D in _parts:
		if Geometry3D.get_closest_point_to_segment(m.global_position, a, b).distance_to(m.global_position) < maxf(0.6, m.get_aabb().size.x * 0.6):
			return true
	for arm: Array in _arms:
		for m: MeshInstance3D in arm:
			if Geometry3D.get_closest_point_to_segment(m.global_position, a, b).distance_to(m.global_position) < 0.6:
				return true
	return false


func _process(dt: float) -> void:
	_t += dt
	_hurt = maxf(0.0, _hurt - dt)
	_dive = maxf(0.0, _dive - dt)
	var c := prey.global_position if is_instance_valid(prey) else G.player.global_position
	match kind:
		"kraken":
			_kraken(c, dt)
			return
		"whale":
			_whale(c, dt)
		"shark":
			_circle(c, 9.0 + (prey._len * 0.5 if is_instance_valid(prey) else 0.0), 4.2, -0.35, dt)
			if G.player.in_water and G.player.global_position.distance_to(global_position) < 3.2 and _hit < 0.0:
				_hit = 2.0
				G.player.hurt(26.0, "растерзала акула")
			_hit -= dt
		"serpent":
			_serpent(c, dt)
	_follow()


func _whale(c: Vector3, dt: float) -> void:
	if not _said and c.distance_to(global_position) < 50.0:
		_said = true
		G.say("Кит! Он мирный, если его не трогать", "ok")
	var up := smoothstep(0.55, 0.95, sin(_t * 0.28))
	_circle(c, 30.0, 3.0, lerpf(-4.6, -0.35, up), dt)
	_spout -= dt
	if _spout < 0.0 and up > 0.9:
		_spout = 9.0
		var p := (_parts[0].global_position + _parts[1].global_position) * 0.5
		Fx.burst(p + Vector3(0, 1.3, 0), Color("e8f4f8"), 40, 6.5, 0.07, 1.2, Vector3.DOWN * 2.0)
		G.snd.any("splash", 3, p, 6.0)
	if angry and is_instance_valid(prey):
		_hit -= dt
		if _hit < 0.0 and global_position.distance_to(prey.global_position) < prey._len * 0.5 + 9.0:
			_hit = 9.0
			prey.apply_central_impulse((prey.global_position - global_position).normalized() * prey.mass * 1.6)
			G.say("Кит бьёт хвостом!", "bad")
			G.snd.at("collapse", global_position, 2.0)


## Кружит вокруг судна на своей глубине.
func _circle(c: Vector3, r: float, sp: float, y: float, dt: float) -> void:
	_a += sp / r * dt
	var l := G.water.level(c)
	var goal := Vector3(c.x + cos(_a) * r, (l if l > -900.0 else 0.0) + y - _dive, c.z + sin(_a) * r)
	global_position = global_position.lerp(goal, 1.0 - exp(-dt * 0.9))


func _serpent(c: Vector3, dt: float) -> void:
	if not _said and c.distance_to(global_position) < 45.0:
		_said = true
		G.say("Морской змей! Держись подальше или бей", "bad")
	var close := prey._wide * 0.5 + 4.0 if is_instance_valid(prey) else 7.0
	var hunt := fmod(_t, 26.0) > 12.0
	_circle(c, close + prey._len * 0.30 if hunt and is_instance_valid(prey) else 24.0, 5.0, 0.5 + 0.9 * sin(_t * 1.5) if hunt else -1.0, dt)
	_hit -= dt
	if hunt and _hit < 0.0 and is_instance_valid(prey) and global_position.distance_to(prey.global_position) < prey._len * 0.5 + 6.0:
		_hit = 6.5
		_bite()


## Удар по ближайшей доске борта.
func _bite() -> void:
	var best: Build.Piece = null
	for p in prey.parts:
		if p.data.get("form", "") == "skin" and p.owner_id >= 0 and (best == null or (prey.global_transform * p.xf.origin).distance_to(global_position) < (prey.global_transform * best.xf.origin).distance_to(global_position)):
			best = p
	if best == null:
		return
	var at := prey.global_transform * best.xf.origin
	Yard.breach(best, prey, at, 0.28 if kind == "serpent" else 0.36)
	Fx.dust(at, 1.4)
	G.snd.at("collapse", at, 0.0)
	prey.apply_impulse((at - global_position).normalized() * prey.mass * 0.4, at - prey.global_position)
	G.say("%s проломил борт!" % title(), "bad")


## Звенья тянутся следом за головой по её пути.
func _follow() -> void:
	if _trail.is_empty() or _trail[0].distance_to(global_position) > 0.18:
		_trail.push_front(global_position)
		if _trail.size() > 220:
			_trail.pop_back()
	var need := 0.0
	var at := 0
	var gone := 0.0
	var last := global_position
	for i in _parts.size():
		var L := _parts[i].get_aabb().size.z * 0.9
		var want := need
		while at < _trail.size() - 1 and gone + last.distance_to(_trail[at]) < want:
			gone += last.distance_to(_trail[at])
			last = _trail[at]
			at += 1
		var p := last.lerp(_trail[at], clampf((want - gone) / maxf(0.01, last.distance_to(_trail[at])), 0.0, 1.0)) if at < _trail.size() else last
		if kind == "serpent":
			p.y += sin(_t * 2.2 - i * 0.75) * 0.75
			p += global_basis.x * sin(_t * 1.6 - i * 0.6) * 0.3
		elif i > 2:
			p.y += sin(_t * 2.0 - i * 0.8) * 0.10 * i
		var ahead := _parts[i - 1].global_position if i > 0 else global_position + (global_position - (_trail[mini(3, _trail.size() - 1)] if _trail.size() > 1 else global_position - Vector3(0, 0, 0.1)))
		var d := ahead - p
		if d.length() > 0.05 and absf(d.normalized().y) < 0.98:
			_parts[i].global_transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), p)
		need += L


## Спрут под судном: щупальца встают из воды по бортам, раскачивают и ломают.
func _kraken(c: Vector3, dt: float) -> void:
	if not is_instance_valid(prey):
		queue_free()
		return
	if not _said:
		_said = true
		G.say("Из глубины поднимается спрут! Бей по щупальцам", "bad")
	var up := smoothstep(0.0, 5.0, _t) * (0.6 if _hurt > 0.0 else 1.0)
	var side := prey.global_basis.x * (prey._wide * 0.5 + 4.6)
	var goal := c + side + Vector3(0, 0.1 - 5.0 * (1.0 - up) - _dive, 0)
	global_position = global_position.lerp(goal, 1.0 - exp(-dt * 1.2))
	var face := (c - global_position) * Vector3(1, 0, 1)
	if face.length() > 0.2:
		_parts[0].global_transform = Transform3D(Basis.looking_at(face.normalized(), Vector3.UP), global_position)
		_parts[1].global_transform = Transform3D(_parts[0].global_basis, global_position + Vector3(0, 2.3, 0) + face.normalized() * -0.4)
	for i in _arms.size():
		var arm: Array = _arms[i]
		# Корни щупалец вокруг судна: четыре с ближнего борта, остальные с дальнего.
		var near := i < 5
		var z := (float(i % 5) - 2.0) * prey._len * 0.17
		var root := prey.global_transform * Vector3((prey._wide * 0.5 + 1.3) * (1.0 if near else -1.0), -1.2, z)
		var lean := (c - root) * Vector3(1, 0, 1)
		lean = lean.normalized()
		var p := root
		var slam := maxf(0.0, sin(_t * 0.9 + i * 1.7)) * up
		for j in arm.size():
			var k := float(j) / arm.size()
			var bend := k * (1.0 + 0.9 * slam)
			var d := (Vector3.UP * cos(bend * 1.9) + lean * sin(bend * 1.9) + prey.global_basis.z * sin(_t * 1.6 + i + j * 0.5) * 0.25 * k).normalized()
			var q := p + d * 1.12 * up
			var m := arm[j] as MeshInstance3D
			m.global_transform = Transform3D(Basis.looking_at(d, lean if absf(d.dot(lean)) < 0.95 else Vector3.UP), (p + q) * 0.5)
			p = q
	prey.apply_torque(prey.global_basis.z * sin(_t * 1.3) * prey.mass * 2.2 * up)
	prey.linear_velocity *= 1.0 - minf(0.5, dt * 1.6 * up)
	_hit -= dt
	if _hit < 0.0 and up > 0.9:
		_hit = 7.0
		_bite()
