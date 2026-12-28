extends RefCounted
## Ни одно дерево не мигает на бегу: в каждом кадре каждое дерево, куст и камень ближе 60 м нарисованы хоть одной ступенью, а те, что
## рядом с глазами рисуются отдельно (Flora._veil), стоят на своём месте, а не летят к нему от соседа. И глаза в кроне не упираются в
## листву: крона вокруг них тает.

const NEAR := 60.0

var T: Node
var _lost := {}  # дерево -> сколько кадров его не было
var _flown := 0
var _looks := 0
var _worst := 0.0


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.time = floorf(G.sky.time) + 0.45
	await t.sec(6.0)
	var F := G.flora
	# Самая густая роща вокруг: на бегу через неё порядок ближних деревьев меняется чаще всего.
	var best := Vector3.INF
	var most := 0
	for k: Vector2i in F._near:
		for it: Dictionary in F._near[k].items:
			if FloraDefs.LIST[it.k].t != "tree" or G.world.water_level(it.p.x, it.p.z) > -900.0:
				continue
			var n := 0
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for o: Dictionary in F._near.get(k + Vector2i(dx, dz), {}).get("items", []):
						if FloraDefs.LIST[o.k].t == "tree" and G.flat(o.p - it.p).length() < 9.0:
							n += 1
			if n > most:
				most = n
				best = it.p
	t.ok(most > 3, "роща найдена, деревьев в 9 м: %d" % most)
	if most == 0:
		return
	for leg in 6:
		var a := leg * TAU / 6.0
		var from := best + Vector3(cos(a), 0, sin(a)) * 13.0
		var to := best - Vector3(cos(a), 0, sin(a)) * 13.0
		await t.stand(t.ground(from.x, from.z) + Vector3(0, 0.3, 0))
		await t.sec(1.0)
		await t.till(func() -> bool: return F.settled() and F._stale.is_empty(), 60.0)  # это перенос, а не бег: пусть место обживётся
		var was := Time.get_ticks_msec()
		while G.flat(G.player.global_position - to).length() > 2.0 and Time.get_ticks_msec() - was < 14000:
			var d: Vector3 = to - G.player.global_position
			# Упёрся в ствол - обойти: змейкой, как и бегают между деревьями.
			G.player.yaw = atan2(-d.x, -d.z) + sin((Time.get_ticks_msec() - was) * 0.0025) * 0.7
			G.player.stick = Vector2(0, -1)
			await RenderingServer.frame_pre_draw
			_look()
		G.player.stick = Vector2.ZERO
		if leg == 0:
			await t.shot("blink_run")
	t.ok(_looks > 300, "кадров осмотрено %d" % _looks)
	t.ok(_flown == 0, "кадров, где дерево у глаз нарисовано не на своём месте: %d, дальше всего %.2f м" % [_flown, _worst])
	t.ok(_lost.is_empty(), "растений ближе %d м, которых в каком-то кадре не рисовал никто: %d %s" % [int(NEAR), _lost.size(), str(_lost).left(200)])
	await _crown()


## Осмотр одного кадра: тот же выбор, что делает шейдер.
func _look() -> void:
	_looks += 1
	var F := G.flora
	var m := G.mat("leaf:0")
	var apart := []
	for s: String in ["near_a", "near_b"]:
		var v: Variant = m.get_shader_parameter(s)
		if v is Vector4:
			apart.append(Vector2(v.x, v.y))
			apart.append(Vector2(v.z, v.w))
	var shown := []
	for n: MeshInstance3D in F._veiled:
		if n.visible:
			var p := n.get_global_transform_interpolated().origin
			shown.append(Vector2(p.x, p.z))
			var off := p.distance_to(n.global_position)
			if off > 0.02:
				_flown += 1
				_worst = maxf(_worst, off)
	var eye := G.game.get_viewport().get_camera_3d().global_position
	var has := {}  # место -> ступени, где оно есть
	for q: Array in F.sets():
		if not (q[2] as Node3D).visible or (q[2] as Node).is_queued_for_deletion():
			continue
		for key: int in _keys(q[2]):
			has[key] = int(has.get(key, 0)) | 1 << int(q[0])
	var spans := {}
	for step: int in [0, 1, Flora.LOW, Flora.FADE]:
		spans[step] = G.mat("leaf:%d" % step).get_shader_parameter("span")
	var end: float = minf(NEAR, Flora._edge() - 0.5)  # дальше дерево рисует картинка
	for k: Vector2i in F._near:
		if F._gap(k, 1, eye).x > NEAR:
			continue
		var sets: Dictionary = F._near[k].sets
		for name: String in sets:
			if not Flora._stepped(name):
				continue
			var b: PackedFloat32Array = sets[name]
			for i in range(0, b.size(), 12):
				var at := Vector2(b[i + 3], b[i + 11])
				if at.distance_to(Vector2(eye.x, eye.z)) > NEAR:
					continue
				var e := Flora.reach_of(at.x, at.y, eye)
				if e >= end:
					continue
				var ok := false
				var hidden: bool = apart.any(func(o: Vector2) -> bool: return absf(o.x - at.x) + absf(o.y - at.y) < 0.02)
				if hidden and e < Flora.BODY and G.live_mat(name + "_l0", true) == G.mat("leaf"):
					ok = shown.any(func(o: Vector2) -> bool: return o.distance_to(at) < 0.05)
				else:
					var bits := int(has.get(_key(at.x, at.y), 0))
					for step: int in spans:
						var span: Vector3 = spans[step]
						if bits & 1 << step and e >= span.x and e < span.y:
							ok = true
				if not ok:
					var id := "%s %.1f %.1f" % [name, at.x, at.y]
					_lost[id] = int(_lost.get(id, 0)) + 1


static func _key(x: float, z: float) -> int:
	return roundi(x * 20.0) * 1000003 + roundi(z * 20.0)


var _read := {}  # узел -> [его места, ключи]: разбирать заново, только когда множество собрали снова

func _keys(n: Node) -> PackedInt64Array:
	var b: PackedFloat32Array = n.get_meta(&"places", PackedFloat32Array())
	var id := n.get_instance_id()
	if not _read.has(id) or not is_same(_read[id][0], b):
		var out := PackedInt64Array()
		for i in range(0, b.size(), 12):
			out.append(_key(b[i + 3], b[i + 11]))
		_read[id] = [b, out]
	return _read[id][1]


## Глаза в кроне яблони, берёзы, дуба: вокруг них листвы нет, сучья не ближе вытянутой руки, а отошёл - крона снова целая.
func _crown() -> void:
	var F := G.flora
	var seen := {}
	for k: Vector2i in F._near.keys():
		for it: Dictionary in F._near.get(k, {}).get("items", []):
			var d: Dictionary = FloraDefs.LIST[it.k]
			if d.t != "tree" or seen.has(d.m) or d.m in ["fir", "pine", "dead"] or F._hacked(it.id):
				continue
			var name: String = F._mesh_name(d, it, 0)
			if not G.live_mat(name, true) == G.mat("leaf"):
				continue
			var y := 0.0
			for i in 40:
				if Flora._skirt(name, i * 0.25) > Flora._skirt(name, y):
					y = i * 0.25
			if Flora._skirt(name, y) < 0.6:
				continue
			seen[d.m] = true
			var at := Flora.item_xf(it) * Vector3(Flora._skirt(name, y) * 0.5, y, 0)
			F.set_process(false)
			for i in 6:
				F._veil(at)
			var into := 0.0
			for n: MeshInstance3D in F._veiled:
				if n.visible and n.global_position.distance_to(it.p) < 0.1:
					into = float(n.get_instance_shader_parameter("into")) * float(n.get_instance_shader_parameter("melt"))
			F.set_process(true)
			T.ok(into > 1.5, "%s: глаза в кроне, вокруг них чисто на %.1f м" % [d.m, into])
	T.ok(not seen.is_empty(), "крон осмотрено: %s" % str(seen.keys()))
