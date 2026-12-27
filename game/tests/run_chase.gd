extends RefCounted
## Погоня: от медведя можно убежать, оленя можно загнать, вода, стена и факел спасают. Буквы: b медведь, d олень, r заяц, w вода, h стена, t факел.

var T: Node
var P: Player
var _o: Vector3


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.42
	_o = _field(P.global_position)
	await t.stand(_o + Vector3(0, 0.3, 0))
	await t.sec(3.0)
	print("  поле: %.0f м от начала" % G.flat(_o - G.game.spawn).length())
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "bdrwht"
	if only.contains("b"):
		await _bear()
	if only.contains("d"):
		await _deer()
	if only.contains("r"):
		await _hare()
	if only.contains("w"):
		await _water()
	if only.contains("h"):
		await _house()
	if only.contains("t"):
		await _torch()
	_clear()


## Ровное сухое место, где есть куда бежать.
func _field(from: Vector3) -> Vector3:
	var best := from
	var least := 1e9
	for r in range(40, 700, 30):
		for k in 10:
			var p := from + Vector3(cos(k * TAU / 10.0 + r), 0, sin(k * TAU / 10.0 + r)) * r
			if G.folk.inside(p, 120.0):
				continue
			var h := G.world.top(p.x, p.z)
			var bad := 0.0
			for i in 8:
				for far: float in [15.0, 40.0, 70.0]:
					var q := p + Vector3(cos(i * PI / 4), 0, sin(i * PI / 4)) * far
					bad += absf(G.world.top(q.x, q.z) - h) / far + (4.0 if G.world.water_level(q.x, q.z) > -900.0 else 0.0)
			if h > 1.0 and bad < least:
				least = bad
				best = Vector3(p.x, h, p.z)
	return best


func _clear() -> void:
	for c in G.fauna.list.duplicate():
		c.queue_free()
	G.fauna.list.clear()


func _place(k: String, off: Vector3) -> Creature:
	_clear()
	P.health = 100.0
	P.energy = 100.0
	P.food = 90.0
	P.thirst = 90.0
	P.fresh = 100.0
	P.stick = Vector2.ZERO
	P.want_run = false
	P.want_crouch = false
	await T.stand(_o + Vector3(0, 0.3, 0))
	await T.sec(0.4)
	var c := G.fauna.add(k, T.ground(P.global_position.x + off.x, P.global_position.z + off.z) + Vector3(0, 0.1, 0))
	c._t = 5.0
	await T.get_tree().physics_frame
	return c


var _side := 0.0
var _side_t := 0.0


## Бежать в эту сторону, обходя деревья: упёрся - берёт вбок.
func _steer(dir: Vector3, dt: float) -> void:
	P.yaw = atan2(-dir.x, -dir.z)
	_side_t -= dt
	if P.is_on_wall() and _side_t < 0.0:
		_side = -1.0 if _side > 0.0 else 1.0
		_side_t = 0.5
	P.stick = Vector2(_side if _side_t > 0.0 else 0.0, -1.0)


func _tick() -> float:
	await T.get_tree().physics_frame
	# Чужие звери не должны вмешаться.
	for i in range(G.fauna.list.size() - 1, -1, -1):
		if not G.fauna.list[i].has_meta("mine"):
			G.fauna.list[i].queue_free()
			G.fauna.list.remove_at(i)
	return 1.0 / Engine.physics_ticks_per_second


func _bear() -> void:
	for k: String in ["bear", "boar"]:
		var safe := 0
		var gone := 0
		for i in 5:
			var a := i * TAU / 5.0
			var c := await _place(k, Vector3(cos(a), 0, sin(a)) * 5.0)
			c.set_meta("mine", true)
			c._growl(P)
			await T.get_tree().physics_frame
			var said := c.state == "warn"
			var s := 0.0
			var top := 0.0
			var was := c.global_position
			while s < 25.0 and is_instance_valid(c) and c.state in ["warn", "hunt"] and not P.dead:
				var dt := await _tick()
				s += dt
				if not is_instance_valid(c):
					print("    %s пропал на бегу: был в %.0f м, у %s, построек рядом %d" % [k, was.distance_to(P.global_position), was.round(), G.build.structure.near(was + Vector3(0, 1.5, 0), 3.0).size()])
					break
				was = c.global_position
				P.want_run = true
				_steer(((P.global_position - c.global_position) * Vector3(1, 0, 1)).normalized(), dt)
				top = maxf(top, c.global_position.distance_to(P.global_position))
			P.stick = Vector2.ZERO
			if not is_instance_valid(c):
				gone += 1
				continue
			var fine := said and P.health >= 60.0 and not c.state in ["warn", "hunt"]
			safe += int(fine)
			print("    %s %d: за %.1f с, здоровья %.0f, сил %.0f, оторвался на %.0f м, теперь %s" % [k, i, s, P.health, P.energy, top, c.state])
		T.ok(gone == 0, "%s: зверь, что гонится, не пропадает: %d" % [k, gone])
		T.ok(safe >= 4, "%s: убежал в %d из 5" % [k, safe])
	var c := await _place("bear", Vector3(3.5, 0, 0))
	c.set_meta("mine", true)
	var s := 0.0
	var warned := 0.0
	while s < 9.0 and P.health > 99.0:
		s += await _tick()
		if c.state == "warn":
			warned += 1.0 / Engine.physics_ticks_per_second
	T.ok(warned > 0.8 and P.health < 85.0, "кто стоит на месте, тому достаётся: рычал %.1f с, через %.1f с здоровья %.0f" % [warned, s, P.health])


## Загнать: бегом, пока есть силы, дальше шагом.
func _run_down(c: Creature, most: float) -> float:
	var s := 0.0
	var far := 0.0
	var ran := 0.0
	var puffed := false
	while s < most:
		var dt := await _tick()
		s += dt
		var to := (c.global_position - P.global_position) * Vector3(1, 0, 1)
		far = maxf(far, to.length())
		puffed = puffed or c._puff > 0.5
		if to.length() < 2.2:
			break
		P.want_run = true
		ran += dt if P.ground_speed() > 4.5 else 0.0
		_steer(to.normalized(), dt)
	P.stick = Vector2.ZERO
	print("    %s: %.0f с, из них бегом %.0f, сил осталось %.0f, уходил на %.0f м, стоял запыхавшись: %s" % [c.kind, s, ran, P.energy, far, puffed])
	return s


func _deer() -> void:
	for k: String in ["deer", "doe"]:
		var n := 0
		for i in 3:
			var a := i * TAU / 3.0 + 0.4
			var c := await _place(k, Vector3(cos(a), 0, sin(a)) * 15.0)
			c.set_meta("mine", true)
			n += int(await _run_down(c, 60.0) < 60.0)
		T.ok(n >= 2, "%s: загнал в %d из 3, не дольше минуты" % [k, n])
	var h := await _place("deer", Vector3(0, 0, -15.0))
	h.set_meta("mine", true)
	h.hurt(30.0, P.global_position, null)
	var s := await _run_down(h, 40.0)
	T.ok(s < 40.0, "раненого - быстрее: %.0f с" % s)
	var c := await _place("deer", Vector3(0, 0, -13.5))
	c.set_meta("mine", true)
	c._t = 60.0
	P.want_crouch = true
	var least := 99.0
	s = 0.0
	while s < 9.0 and c.state != "flee":
		var dt := await _tick()
		s += dt
		var to := (c.global_position - P.global_position) * Vector3(1, 0, 1)
		least = minf(least, to.length())
		if to.length() < 6.4:
			break
		_steer(to.normalized(), dt)
	P.stick = Vector2.ZERO
	P.want_crouch = false
	T.ok(least < 7.0 and c.state != "flee", "пригнувшись, подошёл на %.1f м, олень не ушёл" % least)


func _hare() -> void:
	var c := await _place("rabbit", Vector3(0, 0, -8.0))
	c.set_meta("mine", true)
	var turns := 0
	var was := Vector3.ZERO
	var s := 0.0
	while s < 6.0:
		var dt := await _tick()
		s += dt
		_steer(((c.global_position - P.global_position) * Vector3(1, 0, 1)).normalized(), dt)
		P.want_run = true
		if c.state == "flee" and c._fear.angle_to(was) > 0.5:
			turns += 1
		was = c._fear
	P.stick = Vector2.ZERO
	T.ok(turns >= 4 and c.wind < 0.6, "заяц петляет: поворотов %d, дыхания %.0f%%" % [turns, c.wind * 100.0])


## Берег: игрок по шею в воде, медведь на суше. Дальше пояса он не идёт и скоро уходит.
func _water() -> void:
	var at := Vector3.INF
	var dry := Vector3.INF
	for i in 9000:
		# Точка в воде по шею, а от неё рядом - сухой берег, на котором медведю есть где стоять.
		var p := G.game.spawn as Vector3 + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 12.0
		var l := G.world.water_level(p.x, p.z)
		if l < -900.0 or l - G.world.top(p.x, p.z) < 1.3 or l - G.world.top(p.x, p.z) > 3.0 or G.folk.inside(p, 60.0):
			continue
		for k in 40:
			var q := p + Vector3(cos(k * PI / 4), 0, sin(k * PI / 4)) * (3.0 + (k / 8) * 1.2)
			var up := G.world.top(q.x, q.z) - l
			if up > 0.15 and up < 1.8 and G.world.water_level(q.x, q.z) < -900.0:
				at = Vector3(p.x, G.world.top(p.x, p.z), p.z)
				dry = Vector3(q.x, G.world.top(q.x, q.z), q.z)
				break
		if at != Vector3.INF:
			break
	T.ok(at != Vector3.INF, "берег нашёлся")
	if at == Vector3.INF:
		return
	var home := _o
	_o = at
	var c := await _place("bear", dry - at)
	await T.sec(2.0)
	c.global_position = T.ground(dry.x, dry.z) + Vector3(0, 0.2, 0)
	c.set_meta("mine", true)
	P.health = 100.0
	c.chase(P)
	var s := 0.0
	var deep := 0.0
	var log := PackedStringArray()
	while s < 14.0 and c.state == "hunt":
		s += await _tick()
		deep = maxf(deep, G.world.water_level(c.global_position.x, c.global_position.z) - c.global_position.y)
		log.append("%.1f с: вода %.2f, дно по миру %.2f, не пройти %s, скорость %.1f, до игрока %.1f, укус %.1f" % [s, G.world.water_level(c.global_position.x, c.global_position.z) - c.global_position.y, G.world.water_level(c.global_position.x, c.global_position.z) - G.world.surface(c.global_position.x, c.global_position.z, c.global_position.y + 1.5), c._bar, G.flat(c.velocity).length(), G.flat(c.global_position - P.global_position).length(), c._bite])
		P.energy = 100.0
	if deep >= 1.15:
		for l in log.slice(-30):
			print("      ", l)
	T.ok(P.health > 99.0 and deep < 1.15 and c.state != "hunt", "в воду глубже пояса медведь не полез: вода ему по %.2f м, ушёл через %.0f с" % [deep, s])
	_o = home


## Игрок за четырьмя стенами: сквозь доски не достать.
func _house() -> void:
	var c := await _place("bear", Vector3(4.2, 0, 0))
	c.set_meta("mine", true)
	var o: Vector3 = T.ground(P.global_position.x, P.global_position.z)
	var ids: Array[int] = []
	for i in 4:
		var b := Basis(Vector3.UP, i * PI * 0.5)
		ids.append(G.build.add("block", Transform3D(b, o + b * Vector3(0, 1.0, 1.1)), Vector3(2.4, 2.6, 0.2), {}, true))
	await T.sec(0.5)
	P.health = 100.0
	c.chase(P)
	var s := 0.0
	var near := 99.0
	while s < 14.0 and c.state == "hunt":
		s += await _tick()
		near = minf(near, c.global_position.distance_to(P.global_position))
	T.ok(P.health > 99.0 and c.state != "hunt" and near > 1.2, "за стеной не достал: подошёл на %.1f м, ушёл через %.0f с, здоровья %.0f, %s, не пройти %s, погоня %.1f с" % [near, s, P.health, c.state, c._bar, c._chase])
	for id in ids:
		G.build.remove(id)
	await T.sec(0.3)


func _torch() -> void:
	for k: String in ["bear", "wolf"]:
		var c := await _place(k, Vector3(7.0, 0, 0))
		c.set_meta("mine", true)
		P.bag.left = {"id": "torch", "n": 1, "lit": true, "x": 400.0}
		P.bag.touch()
		await T.sec(0.3)
		c.chase(P)
		var s := 0.0
		while s < 5.0 and c.state != "flee":
			s += await _tick()
		await T.sec(1.5)
		T.ok(P.health > 99.0 and c.global_position.distance_to(P.global_position) > 7.0, "%s: горящий факел отпугнул, теперь в %.0f м" % [Species.ALL[k].n, c.global_position.distance_to(P.global_position)])
		P.bag.left = {}
		P.bag.touch()
