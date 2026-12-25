extends RefCounted
## Брёвна на склоне: на пологом лежат, по крутому катятся и упираются в ноги, а не проходят насквозь. Буквы: p помост, n настоящий склон, c люди и звери.

var T: Node
var P: Player
var _o: Vector3
var _ramp: StaticBody3D


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "pcn"
	_o = P.global_position + Vector3(0, 14.0, 0)
	if only.contains("p"):
		await _gentle()
		await _steep()
	if only.contains("c"):
		await _crowd()
	if only.contains("n"):
		await _hills()


## Помост из земли в воздухе: наклон ровно такой, как сказано. Низ - к -Z.
func _tilt(deg: float) -> void:
	if _ramp:
		_ramp.queue_free()
	_ramp = StaticBody3D.new()
	_ramp.collision_layer = G.LAYER_TERRAIN
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(14, 1, 44)
	c.shape = b
	c.position.y = -0.5
	_ramp.add_child(c)
	T.add_child(_ramp)
	_ramp.global_transform = Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(deg)), _o)


## Место на помосте: z вниз по склону от середины, up над досками.
func _spot(x: float, z: float, up: float) -> Vector3:
	return _ramp.global_transform * Vector3(x, up, -z)


func _down(p: Vector3) -> float:
	return -(_ramp.global_transform.affine_inverse() * p).z


func _log(id: String, l: float, x: float, z: float, yaw := 0.0) -> LooseItem:
	return G.loose.spawn({"id": id, "n": 1, "l": l}, Transform3D(_ramp.global_basis * Basis(Vector3.UP, yaw), _spot(x, z, 0.35)), Vector3.ZERO)


func _wipe() -> void:
	for c: Node in G.loose.get_children():
		c.queue_free()
	for c in G.fauna.list.duplicate():
		c.queue_free()
	G.fauna.list.clear()
	await T.sec(0.1)


func _stand(x: float, z: float) -> void:
	P.health = 100.0
	P.stick = Vector2.ZERO
	P.rest = ""
	P.want_run = false
	await T.put(_spot(x, z, 0.1))
	P.yaw = PI
	await T.sec(0.5)


func _gentle() -> void:
	for deg: float in [6.0, 10.0, 12.5]:
		_tilt(deg)
		await _wipe()
		await _stand(5.0, -14.0)
		var all: Array[LooseItem] = [_log("log", 4.0, 0, -6), _log("log", 2.0, 0, -2, 0.3), _log("log_clean", 4.0, 0, 2), _log("log_birch", 3.0, 0, 6, -0.4), _log("bamboo", 3.0, 0, 10)]
		var from: Array[float] = []
		for q in all:
			from.append(_down(q.global_position))
		var s := 0.0
		while s < 10.0 and not all.all(func(q: LooseItem) -> bool: return q.freeze):
			await T.sec(0.25)
			s += 0.25
		var most := 0.0
		for i in all.size():
			most = maxf(most, absf(_down(all[i].global_position) - from[i]))
		T.ok(most < 1.0, "склон %.1f: лежат, сдвиг не больше %.2f м" % [deg, most])
		T.ok(all.all(func(q: LooseItem) -> bool: return q.freeze), "склон %.1f: успокоились за %.1f с" % [deg, s])


func _steep() -> void:
	_tilt(25.0)
	for q: Array in [["log", 4.0, 0.0, 9.0], ["log", 4.0, 1.7, 9.0], ["log", 2.0, 0.0, 6.0], ["bamboo", 3.0, 0.0, 8.0]]:
		await _wipe()
		await _stand(0.0, 0.0)
		var from := P.global_position
		var b := _log(q[0], q[1], q[2], -float(q[3]))
		var s := 0.0
		var top := 0.0
		var past := -99.0
		var least := 99.0
		var side := 0.0
		while s < 14.0 and not b.freeze:
			await T.get_tree().physics_frame
			s += 1.0 / Engine.physics_ticks_per_second
			top = maxf(top, b.linear_velocity.length())
			# Точка бревна прямо против ног: ниже человека её быть не должно.
			var x := b.global_basis.x.normalized()
			var h := x * b._size.x * 0.5
			var two := Geometry3D.get_closest_points_between_segments(b.global_position - h, b.global_position + h, P.global_position, P.global_position + Vector3(0, 1.5, 0))
			var gap := ((two[1] - two[0]) * Vector3(1, 0, 1)).length()
			least = minf(least, gap)
			if gap < 0.3:
				past = maxf(past, _down(two[0]) - _down(P.global_position))
		side = G.flat(P.global_position).distance_to(G.flat(from))
		var hurt := 100.0 - P.health
		var low := _down(P.global_position) - _down(from)
		var what := "%s %.0f м (%.0f кг), смещено на %.1f" % [q[0], q[1], b.mass, q[2]]
		T.ok(top > 1.2, "%s: по склону 25 катится, до %.1f м/с" % [what, top])
		if q[2] == 0.0:
			T.ok(_down(b.global_position) < _down(P.global_position) + 0.1, "%s: встало у ног, не прошло насквозь: %.2f м" % [what, _down(P.global_position) - _down(b.global_position)])
		T.ok(past < 0.0 and least > 0.2, "%s: сквозь ноги не прошло, ближе всего ось была в %.2f м" % [what, least])
		if q[2] == 0.0:  # задетое краем поворачивается вокруг ног и катится дальше
			T.ok(b.freeze and s < 12.0, "%s: успокоилось за %.1f с" % [what, s])
		T.ok(_spot(0, _down(P.global_position), 0).y - 0.15 < P.global_position.y and side < 2.5, "%s: в землю не вдавило, сдвинуло на %.1f м, вниз %.1f, ушиб %.0f, %s" % [what, side, low, hurt, P.rest])
		if q[0] == "bamboo":
			T.ok(hurt < 5.0 and P.rest == "", "лёгкое с ног не сбивает: %.1f" % hurt)
		elif q[2] == 0.0:
			T.ok(hurt > (3.0 if b.mass > 40.0 else 0.9) and hurt < 40.0, "ушибло по весу и скорости: %.0f" % hurt)
		# Уйти можно в любую сторону.
		for way: float in [PI, 0.0]:
			P.yaw = way
			var at := P.global_position
			P.stick = Vector2(0, -1)
			await T.sec(1.6)
			P.stick = Vector2.ZERO
			T.ok(G.flat(P.global_position).distance_to(G.flat(at)) > 1.5, "%s: отошёл свободно, %.1f м" % [what, G.flat(P.global_position).distance_to(G.flat(at))])
			await T.sec(0.4)


func _crowd() -> void:
	_tilt(25.0)
	await _wipe()
	await _stand(6.0, -18.0)
	var c := G.fauna.add("cow", _spot(-3.0, 0, 0.1))
	c.set_physics_process(false)  # живая после удара убежала бы
	var v: Dictionary = G.folk.around(P.global_position, 3)[0]
	var q := Person.new()
	q.setup(v, 5)
	G.folk.add_child(q)
	G.folk.people.append(q)
	q.global_position = _spot(3.0, 0, 0.1)
	q.set_physics_process(false)
	q.set_process(false)
	var a := _log("log", 3.0, -3.0, -7.0)
	var b := _log("log", 3.0, 3.0, -7.0)
	await T.sec(9.0)
	T.ok(_down(a.global_position) < _down(c.global_position) + 0.1, "у коровы бревно встало: %.2f м выше" % (_down(c.global_position) - _down(a.global_position)))
	T.ok(_down(b.global_position) < 0.1, "у жителя бревно встало: %.2f м выше, здоровья у него %.0f" % [-_down(b.global_position), q.hp])
	T.ok(q.hp > 0.0 and not q.dead, "жителя не задавило")
	G.folk.people.erase(q)
	q.queue_free()
	_ramp.queue_free()
	_ramp = null


## Настоящая земля с её кочками: ищем пологие и крутые места без деревьев.
func _hills() -> void:
	await _wipe()
	var soft: Array = []
	var hard: Array = []
	var o := G.game.spawn as Vector3
	for i in 4000:
		var p := o + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 9.0
		var h := G.world.top(p.x, p.z)
		if G.world.water_level(p.x, p.z) > -900.0 or h < 1.0 or G.folk.inside(p, 60.0):
			continue
		var g := Vector3(G.world.top(p.x + 1.5, p.z) - G.world.top(p.x - 1.5, p.z), 0, G.world.top(p.x, p.z + 1.5) - G.world.top(p.x, p.z - 1.5)) / 3.0
		var far := Vector3(G.world.top(p.x + 4.0, p.z) - G.world.top(p.x - 4.0, p.z), 0, G.world.top(p.x, p.z + 4.0) - G.world.top(p.x, p.z - 4.0)) / 8.0
		if g.distance_to(far) > 0.05:
			continue
		var deg := rad_to_deg(atan(g.length()))
		if deg > 7.0 and deg < 11.0 and soft.size() < 4:
			soft.append([Vector3(p.x, h, p.z), g.normalized(), deg])
		elif deg > 24.0 and deg < 32.0 and hard.size() < 3:
			hard.append([Vector3(p.x, h, p.z), g.normalized(), deg])
	print("    пологих мест %d, крутых %d" % [soft.size(), hard.size()])
	for q: Array in soft + hard:
		await T.stand(q[0] + (q[1] as Vector3) * 4.0 + Vector3(0, 1.2, 0))
		await T.sec(2.0)
		var x := (q[1] as Vector3).cross(Vector3.UP)
		var b := G.loose.spawn({"id": "log", "n": 1, "l": 3.0}, Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), (q[0] as Vector3) + Vector3(0, 0.55, 0)), Vector3.ZERO)
		var from := b.global_position
		var s := 0.0
		while s < 30.0 and not b.freeze:
			await T.sec(0.25)
			s += 0.25
		var way := G.flat(b.global_position).distance_to(G.flat(from))
		if float(q[2]) < 12.0:
			T.ok(way < 1.0 and b.freeze and s <= 10.0, "земля, склон %.0f: сдвиг %.2f м, легло за %.1f с" % [q[2], way, s])
		else:
			T.ok(b.freeze, "земля, склон %.0f: укатилось на %.1f м и легло за %.1f с" % [q[2], way, s])
