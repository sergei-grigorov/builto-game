extends RefCounted
## Тридцать человек минуту ходят вокруг игрока: по ровному (f), по деревне (r), вброд (w), по набережной (p). На ровном не подпрыгивают,
## рывками не едут, а ноги переставляют ровно на столько, сколько прошли.

const MEN := 30
const HOP := 0.15  # выше этого над опорой - уже прыжок
const TIME := 60.0

var P: Player
var o: Vector3


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.42
	P = G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "frwp"
	for c: String in only:
		var spots := PackedVector3Array()
		match c:
			"f":
				o = await Y._flat(t)
				spots = _spots(func(p: Vector3) -> bool: return not _wet(p) and _slope(p) < 0.25)
			"r":
				var v: Dictionary = G.folk.around(P.global_position, 2)[0]
				o = v.fire
				await t.stand(t.ground(o.x + 3.0, o.z + 3.0) + Vector3(0, 0.5, 0))
				await t.sec(8.0)
				spots = _spots(func(p: Vector3) -> bool: return not _wet(p) and _slope(p) < 0.35)
			"w":
				o = _ford()
				if o != Vector3.INF:
					await t.stand(o + Vector3(0, 1.0, 0))
					spots = _spots(func(p: Vector3) -> bool: return G.world.water_level(p.x, p.z) - G.world.top(p.x, p.z) < 0.7 and _slope(p) < 0.35)
			"p":
				o = await _quay(t)
				if o != Vector3.INF:
					await t.stand(o + Vector3(0, 1.0, 0))
					await t.sec(12.0)
					spots = _spots(func(p: Vector3) -> bool: return Dockside.pave(p) > -900.0 and absf(Dockside.pave(p) - o.y) < 0.4)
		t.ok(spots.size() > 20, "%s: места хватает, точек %d" % [c, spots.size()])
		if spots.size() > 20:
			await _roam(t, c, spots)


## Куда ходить: всё не дальше тринадцати метров, иначе люди живут уже по дальним правилам.
func _spots(good: Callable) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 400:
		var a := i * 2.399963
		var r := sqrt((i + 0.5) / 400.0) * 13.0
		var p := o + Vector3(cos(a) * r, 0, sin(a) * r)
		p.y = G.world.top(p.x, p.z)
		if r > 2.0 and good.call(p):
			p.y = maxf(p.y, _under(Vector3(p.x, maxf(p.y, Dockside.pave(p)) + 1.0, p.z)))
			if Person.fits(p + Vector3(0, 0.03, 0)):
				out.append(p)
	return out


func _wet(p: Vector3) -> bool:
	return G.world.water_level(p.x, p.z) > p.y - 0.05


func _slope(p: Vector3) -> float:
	var s := 0.0
	for d: Vector3 in [Vector3(0.7, 0, 0), Vector3(-0.7, 0, 0), Vector3(0, 0, 0.7), Vector3(0, 0, -0.7)]:
		s = maxf(s, absf(G.world.top(p.x + d.x, p.z + d.z) - G.world.top(p.x, p.z)) / 0.7)
	return s


## Отмель: воды по колено, и много.
func _ford() -> Vector3:
	for r in range(2, 90):
		for i in 24:
			var a := i * TAU / 24.0
			var p := P.global_position + Vector3(cos(a), 0, sin(a)) * r * 8.0
			var n := 0
			for k in 12:
				var q := p + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * (4.0 if k % 2 else 9.0)
				var deep := G.world.water_level(q.x, q.z) - G.world.top(q.x, q.z)
				n += int(deep > 0.1 and deep < 0.7)
			if n >= 5:
				return Vector3(p.x, G.world.top(p.x, p.z), p.z)
	return Vector3.INF


## Город с портом: набережную строит тот же прогон, что смотрит за портом.
func _quay(t: Node) -> Vector3:
	var D: RefCounted = load("res://tests/run_dockside.gd").new()
	D.T = t
	var w: Dictionary = await D._city()
	if not w.has("port") or (w.port as Dictionary).is_empty():
		return Vector3.INF
	return G.arr_xf(w.port.xf) * Vector3(0, 0, Port.DEEP * 0.5)


func _under(p: Vector3) -> float:
	var g := G.ray(p, p - Vector3(0, 3.0, 0), G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_VEHICLE | G.LAYER_TREE)
	return (g.position as Vector3).y if not g.is_empty() else -1000.0


## Насколько человек над опорой. Рядом ступень, камень или край - не считается: -1.
func _air(q: Person) -> float:
	var p := q.global_position + Vector3(0, 0.7, 0)
	var top := _under(p)
	var low := top
	for k in 8:
		var y := _under(p + Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * (0.32 if k % 2 else 0.7))
		top = maxf(top, y)
		low = minf(low, y)
	return -1.0 if top - low > 0.45 else maxf(0.0, q.global_position.y - top)


func _size(c: CollisionObject3D, i: int) -> String:
	var o := c.shape_owner_get_owner(c.shape_find_owner(i)) as CollisionShape3D
	return "%s у %s" % [(o.shape as BoxShape3D).size.snappedf(0.1) if o and o.shape is BoxShape3D else "не коробка", (o.global_position if o else c.global_position).snappedf(0.1)]


## Какие тела касаются человека на этом месте и движутся ли они.
func _around(p: Vector3, q: Person) -> Array:
	var s := CapsuleShape3D.new()
	s.radius = 0.4
	s.height = 1.7
	var a := PhysicsShapeQueryParameters3D.new()
	a.shape = s
	a.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.95, 0))
	a.collision_mask = q.collision_mask
	a.exclude = [q.get_rid()]
	var out := []
	for h: Dictionary in q.get_world_3d().direct_space_state.intersect_shape(a, 6):
		var c := h.collider as CollisionObject3D
		var pc := G.build.piece_at(c, h.shape) if c.collision_layer & G.LAYER_BUILD else null
		var up: Script = c.get_parent().get_script() if c.get_parent() else null
		out.append("%s%s слой %d, скорость %s, над ним %s" % [c.get_class(), " " + pc.item if pc else "", c.collision_layer, PhysicsServer3D.body_get_state(c.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY).snappedf(0.1) if c is PhysicsBody3D else "-", (up.resource_path.get_file() if up else str(c.get_parent().name)) + ", сам %s у %s, коробка %s" % [(c.get_script() as Script).resource_path.get_file() if c.get_script() else c.name, c.global_position.snappedf(0.01), _size(c, h.shape)]])
	return out


func _roam(t: Node, name: String, spots: PackedVector3Array) -> void:
	var v: Dictionary = G.folk.around(o, 3)[0]
	var men: Array[Person] = []
	var to := {}
	for i in MEN:
		var q := Brain.spawn(v, 900 + i, "farmer", spots[i * 7 % spots.size()], Brain.new(), true)
		q.brain = null
		q.global_position = spots[i * 7 % spots.size()] + Vector3(0, 0.05, 0)
		men.append(q)
		to[q] = spots[(i * 13 + 5) % spots.size()]
	var n := {}  # человек -> [прошёл, ногами отмерил, выше всего, шагов в воздухе, самый длинный рывок, вверх и вниз]
	var was := {}
	var hops := 0
	var seen := 0
	var turn := 0
	var fr := Engine.get_physics_frames()
	var told := 0
	var stood := 0
	var mark := {}
	var leaps := []  # прыжки: [кто, откуда, на каком шаге, вышло ли]
	var up := {}
	while (Engine.get_physics_frames() - fr) / 60.0 < TIME:
		await t.get_tree().physics_frame
		turn += 1
		for a: Array in leaps:
			if not a[3] and turn - int(a[2]) < 180 and is_instance_valid(a[0]) and G.flat((a[0] as Person).global_position - (a[1] as Vector3)).length() > 0.8:
				a[3] = true
		var warm := (Engine.get_physics_frames() - fr) > 120
		for i in men.size():
			var q := men[i]
			if not is_instance_valid(q):
				continue
			if G.flat(q.global_position - (to[q] as Vector3)).length() < 1.6 or turn % 900 == i * 30:
				to[q] = spots[G.rng.randi() % spots.size()]
			q._goal = to[q]
			q.state = "walk"
			q._t = 200.0
			q._meet = 1000.0
			var p := q.global_position
			if warm and was.has(q):
				var e: Array = n.get_or_add(q, [0.0, 0.0, 0.0, 0, 0.0, 0.0])
				var d := G.flat(p - (was[q] as Vector3)).length()
				e[0] += d
				e[4] = maxf(e[4], d)
				if d > 0.15 and told < 12:
					told += 1
					print("      %s рывок %.2f м, %s -> %s, у стены %s, дорожка %d, углов %d" % [q.pname, d, (was[q] as Vector3).snappedf(0.01), p.snappedf(0.01), q.is_on_wall(), q._way.size(), q._path.size()])
					print("        ход %s, решал %.2f с назад, инерция %s, вплотную: %s" % [q.velocity.snappedf(0.1), q._acc, q._coast.snappedf(0.1), _around(was[q], q) + ["ПОСЛЕ"] + _around(p, q)])
				e[5] += absf(p.y - (was[q] as Vector3).y)
				var gait: Variant = q.get("_gait")
				e[1] += maxf(float(gait), 0.0) / 60.0 if gait != null else d
				# Топчется: ноги идут, а он почти на месте. Где и обо что.
				var idle: Array = mark.get_or_add(q, [0.0, 0.0, 0])
				idle[0] += maxf(float(gait), 0.0) / 60.0 if gait != null else d
				idle[1] += d
				idle[2] += 1
				if idle[2] >= 120:
					if idle[0] - idle[1] > 1.2 and stood < 14:
						stood += 1
						print("      ТОПЧЕТСЯ %s: ногами %.1f м, прошёл %.1f м, место %s, цель в %.1f, у стены %s, упирался %d, ждёт %.1f, проходит вплотную %.1f, углов %d, до поворота %.1f, до игрока %.1f, вдали %s, вплотную %s" % [q.pname, idle[0], idle[1], p.snappedf(0.1), G.flat(q._goal - p).length(), q.is_on_wall(), q._path_v, q._balk_t, q._press, q._path.size(), G.flat(q._path[0] - p).length() if not q._path.is_empty() else -1.0, p.distance_to(G.player.global_position), q.velocity == Vector3.ZERO, _around(p, q)])
					mark[q] = [0.0, 0.0, 0]
				if (turn + i) % 2 == 0 and not q._afloat:
					var h := _air(q)
					seen += int(h >= 0.0)
					e[2] = maxf(e[2], h)
					if h > HOP and not up.get(q, false):
						leaps.append([q, p, turn, false])
					up[q] = h > HOP
					if h > HOP:
						hops += 1
						e[3] += 1
						if told < 6:
							told += 1
							print("      %s в воздухе %.2f м, место %s, у стены %s, на полу %s, ход %s, упирался %d" % [q.pname, h, p.snappedf(0.01), q.is_on_wall(), q.is_on_floor(), q.velocity.snappedf(0.1), q._path_v])
			was[q] = p
	var high := 0.0
	var jerk := 0.0
	var gone := 0.0
	var feet := 0.0
	var vain := 0
	for a: Array in leaps:
		var q: Variant = a[0]
		vain += int(is_instance_valid(q) and not a[3])
	var slip := 0
	var shake := 0.0
	for q: Variant in n:
		var e: Array = n[q]
		high = maxf(high, e[2])
		jerk = maxf(jerk, e[4])
		gone += e[0]
		feet += e[1]
		shake += e[5]
		slip += int(absf(float(e[1]) - float(e[0])) > maxf(2.0, float(e[0]) * 0.15))
	t.ok(n.size() >= MEN - 2 and gone / maxf(1.0, n.size()) > 15.0, "%s: ходят %d, в среднем по %.0f м" % [name, n.size(), gone / maxf(1.0, n.size())])
	print("      прыжков %d, из них впустую %d; замеров выше %.2f м %d из %d" % [leaps.size(), vain, HOP, hops, seen])
	# На ступень или бревно запрыгнуть можно, скакать на месте - нет.
	t.ok(vain <= 1 and (hops == 0 or not name in ["f", "w"]), "%s: зря не прыгают: впустую %d из %d, выше всего %.2f м" % [name, vain, leaps.size(), high])
	t.ok(jerk < 0.15, "%s: без рывков: за шаг физики не больше %.3f м" % [name, jerk])
	t.ok(shake < gone * 0.35, "%s: вверх-вниз не трясёт: прошли %.0f м, вверх и вниз %.0f м" % [name, gone, shake])
	t.ok(slip <= 1, "%s: ноги не скользят: прошли %.0f м, отмерили ногами %.0f м, врозь у %d" % [name, gone, feet, slip])
	for q in men:
		if is_instance_valid(q):
			G.folk.people.erase(q)
			q.queue_free()
	await t.sec(0.3)
