extends RefCounted
## Ванты на любом судне с мачтой: с палубы наверх, на рею, обратно на ванты и вниз на палубу; из воды по ним же на борт. Буквы: s - шлюп, k - кеч, l - баркас,
## a - у всех чертежей с мачтами: каждая снасть кончается на креплении.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "slk"
	var s: Vector3 = Y._sea()
	await t.put(s + Vector3(0, 6, 20))
	P.set_physics_process(false)
	for name: String in Shipwright.PLANS if only.contains("a") else {}:
		if (Shipwright.PLANS[name].masts as Array).is_empty():
			continue
		var v := Shipwright.spawn(name, Transform3D(Basis(Vector3.UP, 0.5), s - Vector3(0, float(Shipwright.PLANS[name].k) * 0.13, 0)))
		v.freeze = true
		await load("res://tests/run_ships.gd").ready(t, v)
		await t.sec(1.0)
		var bad := PackedStringArray()
		var all := 0
		for q in v.rig.lines:
			if q.data.role == "steer":
				continue  # штуртросы по праву идут сквозь корму к рулю
			for rope: Array in v.rig.path(q)[0]:
				all += 1
				for at: Vector3 in [rope[0][0], rope[0][-1]]:
					if not _clear(v, at):
						bad.append("%s %s" % [q.data.role, at.snappedf(0.01)])
		t.ok(all > 0 and bad.is_empty(), "%s: канатов %d, в доски уходит %d %s" % [name, all, bad.size(), ", ".join(bad.slice(0, 6))])
		v.lost = true
		v.queue_free()
		await t.sec(0.4)
	for name: String in ["sloop", "ketch"]:  # у баркаса мачта съёмная, её держат простые тросы
		if not only.contains(name[0]):
			continue
		var v := Shipwright.spawn(name, Transform3D(Basis(Vector3.UP, 0.5), s - Vector3(0, float(Shipwright.PLANS[name].k) * 0.13, 0)))
		await load("res://tests/run_ships.gd").ready(t, v)
		await t.sec(4.0)
		t.ok(v.climbs.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "net").size() == v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") == "keel").reduce(func(n: int, p: Build.Piece) -> int: return n + (4 if not Spars.parts(p).is_empty() and str(p.data.get("rig", "")) in Rigging.SQUARE else 2), 0), name + ": ванты с обоих бортов у каждой мачты")
		for q in v.rig.lines:
			var low: Vector3 = v.rig.path(q)[0][0][0][-1]
			if q.data.role in ["brace", "sheet"]:
				t.ok(_clear(v, low), "%s: %s кончается на креплении, а не в досках: %s" % [name, q.data.role, low.snappedf(0.01)])
		for side: float in [1.0, -1.0]:
			await _climb(t, v, name, side)
		P.set_physics_process(false)
		P.deck = null
		P.global_position = s + Vector3(0, 8, 24)
		v.lost = true
		v.queue_free()
		await t.sec(0.5)


func _climb(t: Node, v: Vehicle, name: String, side: float) -> void:
	var P := G.player
	var net := v.climbs.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "net" and float(p.data.side) == side)[0] as Build.Piece
	var tag := name + (", правый борт" if side > 0.0 else ", левый борт")
	var foot := func() -> Vector3: return v.global_transform * net.xf * ((G.vec(net.data.q[0]) + G.vec(net.data.q[1])) * 0.5)
	var lo: Vector3 = foot.call()
	var o := v.global_transform.affine_inverse() * lo
	var y := 0.0
	for p in v.parts:
		if p.data.get("form", "") == "deck" and absf(p.xf.origin.z - o.z) < 1.0:
			y = maxf(y, p.xf.origin.y)
	P.global_position = v.global_transform * Vector3(o.x - signf(o.x) * 0.85, y + 0.12, o.z)
	P.deck = v
	P._was_deck = v.global_transform
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	P.set_physics_process(true)
	await t.sec(0.5)
	var y0: float = _at(v).y
	_face(P, foot.call() - v.global_position)
	P.stick = Vector2(0, -1)
	var best := y0
	for i in 40:
		await t.sec(0.25)
		_face(P, foot.call() - v.global_position)
		best = maxf(best, _at(v).y)
		if P.climbing and P._held.get("net", false) and float(P._held.t) > 0.97:
			break
		if i == 9 and side > 0.0:
			await t.shot("sr_%s_up" % name)
	var top := float(P._held.get("t", 0.0)) if P.climbing else 0.0
	if top < 0.9:
		var c := P.global_position + Vector3(0, 0.9, 0)
		print("      стоит %s в осях судна, основание вант %s, на полу %s, держится %s, рядом %s, упёрся %s" % [_at(v).snappedf(0.01), o.snappedf(0.01), P.is_on_floor(), P._held, Climb._try(net, v.global_transform * net.xf, c, 3.0), range(P.get_slide_collision_count()).map(func(i: int) -> String: return "%s %s" % [P.get_slide_collision(i).get_collider(), P.get_slide_collision(i).get_normal().snappedf(0.1)])])
	t.ok(P.climbing and top > 0.9, "%s: долез до верха, доля пути %.2f, поднялся на %.1f м" % [tag, top, best - y0])
	# Спускаемся до реи и переходим на неё.
	var got := false
	# У шлюпа с косым парусом рей нет вовсе: переходить не на что, только спуститься.
	var yards := v.rig.spars.any(func(p: Build.Piece) -> bool: return p.fix == "yard" and not p.data.get("blind", false))
	P.stick = Vector2(0, 1)
	for i in 60 if yards else 0:
		await t.sec(0.1)
		if not Climb.yard(P.global_position + Vector3(0, 0.9, 0), Climb.STEP).is_empty():
			P.stick = Vector2(1, 0)
			await t.sec(0.3)
			got = P._held.has("along")
			await t.sec(0.9)  # отходит по рее, откуда до вант уже не дотянуться
			break
	t.ok(got or not yards, tag + (": перешёл с вант на рею" if yards else ": рей у него нет"))
	if side > 0.0:
		await t.shot("sr_%s_yard" % name)
	P.stick = Vector2.ZERO
	await t.sec(0.6)
	t.ok(P.climbing and (P._held.has("along") or not yards), tag + (": на рее держится и без движения" if yards else ": на вантах держится и без движения"))
	var far: float = (P.global_position - v.global_position).length()
	P.stick = Vector2(0, 1)
	for i in 80:
		await t.sec(0.1)
		if P.is_on_floor() or P.in_water or not P.climbing and i > 5:
			break
	P.stick = Vector2.ZERO
	await t.sec(1.2)
	print("      начал спуск в %.1f м от судна, теперь %s в осях судна, держится %s" % [far, _at(v).snappedf(0.01), P._held])
	t.ok(not P.in_water and P.deck == v and _at(v).y < y0 + 1.6, "%s: спустился на судно, высота %.1f над палубой" % [tag, _at(v).y - y0])
	# Из воды: подплыл к вантам, ухватился под русленем, поднялся и перелез внутрь.
	var out: Vector3 = v.global_basis.z * side
	P.deck = null
	P.global_position = foot.call() + out * 1.0
	P.global_position.y = G.water.level(P.global_position) - 1.45
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	await t.sec(1.0)
	var over: float = (foot.call() as Vector3).y - G.water.level(P.global_position)
	P.stick = Vector2(0, -1)
	var t0 := 0.0
	var way := []
	for i in 60:
		# Смотрит на борт: сами ванты у него над головой, и у пузатого судна их низ дальше от борта, чем пловец.
		_face(P, (foot.call() as Vector3) - v.global_basis.z * side * 2.5 - P.global_position)
		await t.sec(0.1)
		if P.climbing and P._held.get("net", false):
			t0 = maxf(t0, float(P._held.t))
		if i % 6 == 5:
			var c := P.global_position + Vector3(0, 0.9, 0)
			var near := Climb.find(c, false, true)
			way.append("%s %.2f%s силы %.0f, вода %s %.2f, до вант %.2f, медлит %.1f %.1f" % [_at(v).snappedf(0.01), float(P._held.get("t", -1.0)), " снаружи" if P._held.get("out", false) else "", P.energy, P.in_water, P._level - P.global_position.y - 1.45, float(near.get("d", -1.0)), P._ashore, P._let_go])
		if t0 > 0.5:
			break
	if over > 1.35:
		print("    %s: руслень в %.2f м над водой, рукой не достать - нужен трап; доля %.2f" % [tag, over, t0])
		P.stick = Vector2.ZERO
		return
	if t0 <= 0.5:
		print("      путь через 0,6 с, в осях судна: ", way)
	t.ok(t0 > 0.5, "%s: из воды поднялся по вантам, руслень в %.2f м над водой, доля пути %.2f" % [tag, over, t0])
	P.stick = Vector2(0, 1)
	for i in 80:
		await t.sec(0.1)
		if P.is_on_floor() or not P.climbing and i > 5:
			break
	P.stick = Vector2.ZERO
	await t.sec(1.2)
	t.ok(not P.in_water and P.deck == v, "%s: и сошёл на палубу, высота %.1f" % [tag, _at(v).y - y0])


func _at(v: Vehicle) -> Vector3:
	return v.global_transform.affine_inverse() * G.player.global_position


func _face(P: Player, d: Vector3) -> void:
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = 0.4


## Свободно ли место: до ближайшей доски борта и палубы не меньше пары сантиметров.
func _clear(v: Vehicle, at: Vector3) -> bool:
	for p in v.parts:
		if p.data.get("form", "") in ["skin", "deck", "rib"]:
			var q := p.xf.affine_inverse() * at
			var e := p.size * 0.5
			if p.data.form == "rib":
				continue
			if absf(q.x) < e.x and absf(q.y) < Shaped.THICK * 0.5 and absf(q.z) < e.z:
				return false
	return true
