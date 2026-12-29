extends RefCounted
## Борт каждого судна каталога: забортный трап весь снаружи обшивки, достаёт до воды, по нему влезают на палубу, а просто по борту - нет.
## Там же трюм: камни балласта под полом, а не сквозь него.
## Суда те же, что приходят в порт. Арг: разряды каталога (boats, one, two, early, south, trade, war, line) или сами виды через запятую.
## Пусто - все. m - не судно, а пересмотр записи: трап, прибитый прежней версией, снимается, камни уходят под пол.

const STEP := 0.12  # так часто смотрят вдоль трапа

var T: Node
var P: Player


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	P = G.player
	P.spared = true  # в открытом море акулы: загрызут - и дальше под окном «Ты погиб» никто никуда не плывёт
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.15
	var a := OS.get_cmdline_user_args()
	var list: Array = []
	for q: String in a[3].split(",", false) if a.size() > 3 else Kinds.GROUPS.map(func(g: Array) -> String: return g[0]):
		list.append_array([q] if Kinds.LIST.has(q) or q == "m" else Kinds.of(q))
	P.set_physics_process(false)
	var at := _deep()
	t.ok(at != Vector3.INF, "глубокая вода найдена")
	if at == Vector3.INF:
		return
	P.global_position = at + Vector3(30, 14, 0)
	await t.sec(4.0)
	var home: Dictionary = G.folk.around(at, 6, true)[0]
	var rep := int(home.rep)
	home.rep = 5
	for k: String in list:
		if k == "m":
			await _old(at)
		else:
			await _one(k, at, home)
	home.rep = rep


func _deep() -> Vector3:
	var c := G.player.global_position
	for r: float in [300.0, 500.0, 800.0, 1200.0, 1700.0]:
		for i in 24:
			var p := c + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * r
			if Dockside._floats(p, 0.0, 60.0, 8.0) and Dockside._floats(p, PI * 0.5, 60.0, 8.0):
				return Vector3(p.x, G.world.water_level(p.x, p.z), p.z)
	return Vector3.INF


func _one(k: String, at: Vector3, home: Dictionary) -> void:
	_away(at)
	var v := Traders.spawn(Traders.MARK + k, Transform3D(Basis.IDENTITY, at + Vector3(0, Traders.line(Traders.MARK + k) + 0.05, 0)))
	v.folk = str(home.id)
	v.moored = true
	home.sailed = G.sky.time  # иначе деревня пошлёт его в свой рейс
	await T.sec(5.0)
	T.ok(not v.parts.any(func(p: Build.Piece) -> bool: return p.item == "ropeladder"), "%s: лишнего трапа среди деталей нет" % k)
	await _hold(k, v)
	await T.till(func() -> bool: return v.side_ladder != null and v.side_ladder._side == 0.0 and (not v.side_ladder.pieces.is_empty() or v.side_ladder._calm < 0.0), 40.0)
	# Корпус лепит рабочий поток, а время здесь ускорено: пока он не готов, судна не видно целиком.
	await T.till(func() -> bool: return v.visible and v.formed(), 90.0)
	# Высокому борту и трап длинный: разматывается он не сразу.
	await T.till(func() -> bool: return v.side_ladder == null or v.side_ladder.pieces.all(func(p: Build.Piece) -> bool: return is_instance_valid(v.side_ladder._rolled.get(p)) and (v.side_ladder._rolled[p] as Node3D).scale.y > 0.98), 12.0)
	var rail := Freight.brim(v, 0.0) + v.global_position.y - G.water.level(v.global_position)
	var hung: Array = v.side_ladder.pieces.duplicate() if v.side_ladder else []
	print("      %s: длина %.0f, борт над водой %.2f, трапов %d" % [k, v._len, rail, hung.size()])
	if rail > Climb.LOW + 0.15:
		T.ok(hung.size() == 2 and Climb.let_down(v), "%s: трап спущен с обоих бортов" % k)
	elif rail < Climb.LOW - 0.3:
		T.ok(hung.is_empty(), "%s: борт низкий, трап ни к чему" % k)
	for p: Build.Piece in hung:
		await _look_at(k, v, p)
		await _go_up(k, v, p)
	if rail > Climb.LOW + 0.15:
		await _push(k, v)
	_away(at)
	v.lost = true
	v.queue_free()
	await T.sec(0.5)


func _away(at: Vector3) -> void:
	P.stick = Vector2.ZERO
	P.want_jump = false
	P.set_physics_process(false)
	P.deck = null
	P.velocity = Vector3.ZERO
	P.health = 100.0  # в открытом море бывают акулы, а смотрим мы борт
	P.global_position = at + Vector3(26, 12, 0)
	P.reset_physics_interpolation()


## Камни балласта лежат под полом трюма, а не торчат сквозь доски. Сверяем нарисованное: вершины камней с вершинами досок пола.
func _hold(k: String, v: Vehicle) -> void:
	var low := INF
	for p in v.parts:
		if p.data.get("form", "") == "deck":
			low = minf(low, float(p.data.y))
	var top := -INF
	var heaps: Array = []
	for p in v.parts:
		var form := str(p.data.get("form", ""))
		if form == "ballast":
			heaps.append(p)
		elif form == "deck" and absf(float(p.data.y) - low) < 0.02:
			top = maxf(top, _peak(p))
	if heaps.is_empty():
		T.ok(k in ["galley", "m"] or v._len < 12.0, "%s: балласта нет" % k)
		return
	var out := heaps.filter(func(p: Build.Piece) -> bool: return _peak(p) > top - 0.01)
	var most := -INF
	for p: Build.Piece in heaps:
		most = maxf(most, _peak(p))
	T.ok(out.is_empty(), "%s: камни под полом: груд %d, сквозь пол торчит %d, верхний камень от верха досок %+.2f м" % [k, heaps.size(), out.size(), most - top])
	if DisplayServer.get_name() != "headless":
		for e: float in [-1.0, 1.0]:
			P.global_position = v.global_transform * Vector3(0, top + 0.05, v._len * 0.12 * e)
			await T.aim(v.global_transform * Vector3(0, top + 0.2, v._len * 0.36 * e))
			await T.shot("sd_%s_hold_%s" % [k, "bow" if e < 0.0 else "stern"])
		_away(v.global_position)


## Верх нарисованной детали над началом координат судна.
static func _peak(p: Build.Piece) -> float:
	var y := -INF
	var m := Shaped.mesh(p.item, p.size, p.data)
	for i in m.get_surface_count():
		for q: Vector3 in m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			y = maxf(y, (p.xf * q).y)
	return y


## Весь ли трап снаружи: у каждой ступеньки и у обеих верёвок перед ним нет обшивки, а она - за ним. Смотрим лучом с моря, а не тем
## же расчётом обводов, по которому его вешали.
func _look_at(k: String, v: Vehicle, p: Build.Piece) -> void:
	var t := v.global_transform
	var side := float(p.data.side)
	var hid := 0  # точек, перед которыми обшивка
	var bare := 0  # точек над водой, за которыми борта нет
	var gap := 0.0
	var all := 0
	var y := -p.size.y * 0.5
	while y <= p.size.y * 0.5 - 0.1:
		for z: float in [-0.25, 0.0, 0.25]:
			var o := t * p.xf * Vector3(0, y, z)
			var out := t.basis.x.normalized() * side
			all += 1
			var near := G.ray(o + out * 4.0, o, G.LAYER_VEHICLE)
			if not near.is_empty() and near.collider == v or v.inside(o):
				hid += 1
			var back := G.ray(o, o - out * 3.0, G.LAYER_VEHICLE)
			if back.is_empty():
				bare += 1
			else:
				gap = maxf(gap, o.distance_to(back.position))
		y += STEP
	var low := t * p.xf * Vector3(0, -p.size.y * 0.5, 0)
	var top := t * p.xf * Vector3(0, p.size.y * 0.5, 0)
	var roll: Node3D = v.side_ladder._rolled.get(p)
	var name_ := "%s, борт %d" % [k, int(side)]
	T.ok(hid == 0 and bare <= 3, "%s: трап весь за бортом: под обшивкой %d точек из %d, без борта за ним %d, отстоит до %.2f м" % [name_, hid, all, bare, gap])
	T.ok(low.y < G.water.level(low) - 0.15 and top.y > G.water.level(top) + Climb.LOW, "%s: от %.2f м под водой до %.2f м над ней" % [name_, G.water.level(low) - low.y, top.y - G.water.level(top)])
	T.ok(is_instance_valid(roll) and roll.is_visible_in_tree() and roll.scale.y > 0.98 and roll.global_position.distance_to(top) < 0.05, "%s: и нарисован там же: размотан на %.2f, верх в %.2f м от места" % [name_, roll.scale.y if is_instance_valid(roll) else -1.0, roll.global_position.distance_to(top) if is_instance_valid(roll) else -1.0])
	if DisplayServer.get_name() != "headless":
		var eye := t * (p.xf.origin + Vector3(side * 5.5, 0.4, 3.0))
		P.global_position = eye - Vector3(0, P._eye, 0)
		await T.aim(t * p.xf.origin)
		await T.shot("sd_%s_%d" % [k, int(side)])


## Подплыть и влезть, как это делает игрок: кнопка вперёд, глаза на борт.
func _go_up(k: String, v: Vehicle, p: Build.Piece) -> void:
	var low := v.global_transform * p.xf * Vector3(1.4, -p.size.y * 0.5, 0)
	P.deck = null
	P.set_physics_process(true)
	await T.put(Vector3(low.x, G.water.level(low) - 1.35, low.z))
	var up := false
	var i := 0
	var pushed := 0
	while i < 250 and not up:
		var o := v.global_transform.affine_inverse() * P.global_position
		var d := v.global_transform * Vector3(0, o.y, p.xf.origin.z) - P.global_position
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = 0.2
		P.stick = Vector2.ZERO if P.deck == v and not P.climbing and not P.in_water and absf(o.x) < absf((p.xf * Vector3(0, p.size.y * 0.5, 0)).x) - 0.7 else Vector2(0, -1)
		await T.sec(0.1)
		pushed += int(P._hull != null)
		var in_ := absf((v.global_transform.affine_inverse() * P.global_position).x) < absf((p.xf * Vector3(0, p.size.y * 0.5, 0)).x) - 0.5  # уже не на планшире
		up = in_ and P.deck == v and P.is_on_floor() and not P.climbing and not P.in_water
		i += 1
	P.stick = Vector2.ZERO
	T.ok(pushed == 0, "%s: судно на якоре пловца от трапа не отодвигает: раз %d из %d" % [k, pushed, i])
	if not up:
		print("      судно толкает %s, его ход %s, погиб %s %s, окно %s" % [P._hull != null, v.linear_velocity.snappedf(0.01), P.dead, P.died_of, G.hud.name_open])
		print("      не влез: силы %.0f, в воде %s, осел на %.2f, держится %s, до опоры %s" % [P.energy, P.in_water, P._level - P.global_position.y - 1.45, P._held.get("t", -1.0), Climb.find(P.global_position + Vector3(0, 0.9, 0), false, true).get("d", -1.0)])
	await T.sec(1.0)
	var o := v.global_transform.affine_inverse() * P.global_position
	T.ok(up and P.deck == v and not P.in_water and v.inside(P.global_position + Vector3(0, 0.1, 0)), "%s, борт %d: влез за %.1f с и стоит на палубе %s" % [k, int(p.data.side), i * 0.1, o.snappedf(0.1)])
	_away(v.global_position)


## Плыть в гладкий борт с зажатой кнопкой «вверх»: не выбрасывает, не ходит по обшивке, на палубе не оказывается.
func _push(k: String, v: Vehicle) -> void:
	var z := _smooth(v)
	if z == INF:
		print("      %s: гладкого места у борта нет" % k)
		return
	var from := v.global_transform * Vector3(v._wide * 0.5 + 1.6, 0, z)
	P.deck = null
	P.set_physics_process(true)
	await T.put(Vector3(from.x, G.water.level(from) - 1.4, from.z))
	await T.sec(0.6)
	var dry := 0
	var high := -INF
	var on := false
	for i in 80:
		var d := v.global_transform * Vector3(0, 0, z) - P.global_position
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = 0.1
		P.stick = Vector2(0, -1)
		P.want_jump = true
		await T.sec(0.1)
		dry += 0 if P.in_water else 1
		on = on or P.deck == v or P.climbing
		high = maxf(high, P.global_position.y + 1.45 - G.water.level(P.global_position))
	T.ok(dry <= 2 and not on and high < 0.9, "%s: по гладкому борту не лезут: из 80 раз над водой %d, выше обычного на %.2f м, на судне %s" % [k, dry, high, on])


## Место правого борта вдали от вант и трапа. INF - нет такого.
static func _smooth(v: Vehicle) -> float:
	for i in 24:
		var z := v._len * 0.30 * (float(i / 2) / 11.0) * (1.0 if i % 2 == 0 else -1.0)
		if v.climbs.all(func(p: Build.Piece) -> bool:
			if p.data.get("form", "") == "net":
				return (p.data.q as Array).all(func(a: Array) -> bool: return absf((p.xf * G.vec(a)).z - z) > 2.6)
			return absf(p.xf.origin.z - z) > 1.6):
			return z
	return INF


## Запись прежней версии: трап прибит к борту отвесно и ушёл в трюм. Его больше нет, а настоящий своё судно спускает само.
func _old(at: Vector3) -> void:
	_away(at)
	var v := Traders.spawn(Traders.MARK + "hoy", Transform3D(Basis.IDENTITY, at + Vector3(0, Traders.line(Traders.MARK + "hoy") + 0.05, 0)))
	v.moored = true
	await T.sec(2.0)
	var top := Freight.brim(v, 0.6)
	v.attach("ropeladder", v.global_transform * Transform3D(Basis.IDENTITY, Vector3(v.side_ladder._half(0.6) if v.side_ladder else v._wide * 0.42, top - 1.6, 0.6)), Vector3(0.12, 3.3, 0.5), {"form": "hang", "x": 0.6, "side": 1, "steps": true})
	await T.sec(0.5)
	T.ok(not Climb.let_down(v), "трап, что ушёл под обшивку, спущенным не считают")
	var d: Dictionary = bytes_to_var(var_to_bytes(v.save()))
	for q: Array in d.parts:
		if q[3].get("form", "") == "ballast":  # и камни: о поле над собой они тогда не знали
			q[3].erase("lid")
			q[3].k = 5
	v.lost = true
	v.queue_free()
	await T.sec(0.5)
	Vehicle.restore(d)
	var w: Vehicle = G.game.vehicles.get_child(-1)
	await _hold("m", w)
	T.ok(not w.parts.any(func(p: Build.Piece) -> bool: return p.item == "ropeladder") and w.trap, "после загрузки его нет, а трап велено держать спущенным")
	await T.till(func() -> bool: return w.side_ladder != null and w.side_ladder.pieces.size() == 2, 40.0)
	T.ok(Climb.let_down(w) and w.side_ladder.pieces.size() == 2, "и он висит за бортом")
	for p: Build.Piece in w.side_ladder.pieces.duplicate():
		await _look_at("hoy из записи", w, p)
	w.lost = true
	w.queue_free()
	await T.sec(0.5)
