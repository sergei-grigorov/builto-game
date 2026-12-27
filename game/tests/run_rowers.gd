extends RefCounted
## Люди в лодке: у каждого своё место, ноги не упираются в соседа, на вёслах - кому они положены. Все виды лодок с банками (s), шлюпка у
## борта с тремя и с новосёлами (t). Борт шлюпки держит и человека, и взгляд (b). Кадры ro_*.

const APART := 0.30  # ближе туловища и ноги уже друг в друге

var T: Node
var P: Player


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 60.0)
	G.sky.time = 3.42
	P = G.player
	var a := OS.get_cmdline_user_args()
	for c: String in a[3] if a.size() > 3 else "stb":
		print("--- ", c)
		await call("_" + c)


## Сидящий - отрезок от спины до ступней. Насколько близко сошлись двое ближайших: [просвет, кто, с кем]. list - [точка, поворот].
static func tight(list: Array) -> Array:
	var out := [INF, -1, -1]
	for i in list.size():
		for k in i:
			if absf((list[i][0] as Vector3).y - (list[k][0] as Vector3).y) > 0.9:
				continue
			var s := []
			for e: Array in [list[i], list[k]]:
				var p := G.flat(e[0])
				s.append_array([p, p + Vector2(-sin(float(e[1])), -cos(float(e[1]))) * 0.55])
			var c := Geometry2D.get_closest_points_between_segments(s[0], s[1], s[2], s[3])
			var d := c[0].distance_to(c[1])
			if d < float(out[0]):
				out = [d, k, i]
	return out


func _s() -> void:
	for kind: String in ["dinghy", "longboat", "sloop", "cutter", "boat"]:
		var parts: Array = Shipwright.parts(kind, 3) if Shipwright.PLANS.has(kind) else Dinghy.sample(kind).map(func(q: Array) -> Build.Piece: return Dinghy._piece(q))
		var seats := Rowing.seats(parts, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO))
		var g := tight(seats.map(func(a: Array) -> Array: return [a[0], Rowing.face(a)]))
		T.ok(seats.size() >= 2 and float(g[0]) >= APART, "%s: мест %d, ближайшие двое в %.2f м (%d и %d)" % [kind, seats.size(), g[0], g[1], g[2]])


func _boat(o: Tender) -> void:
	G.folk.add_child(o)
	o.set_physics_process(false)
	o.dress()
	o.global_position = P.global_position + Vector3(2.6, 0.6, 0)


func _t() -> void:
	for n: int in [3, 7]:
		var o: Tender = Tender.new() if n == 3 else Settlers.new()
		_boat(o)
		o._step = "row"
		var list := range(n).map(func(i: int) -> Array: return o.seat(i))
		var g := tight(list)
		T.ok(float(g[0]) >= APART, "в шлюпке %d: ближайшие двое в %.2f м (%d и %d)" % [n, g[0], g[1], g[2]])
		T.ok(list.filter(func(s: Array) -> bool: return s[2]).size() == 2, "на вёслах двое")
		# Живые люди на этих местах, для снимка.
		var men: Array[Person] = []
		var v: Dictionary = G.folk.around(P.global_position, 3)[0]
		for i in n:
			var b := Sitter.new()
			b.at = list[i]
			men.append(Brain.spawn(v, 300 + i, "fisher", list[i][0], b, true))
		for r in o._oars.size():
			o._oars[r].active = r == 0
		await T.sec(2.5)
		for k: String in ["side", "bow"]:
			P.set_physics_process(false)
			P.global_position = o.global_position + (Vector3(-3.4, 0.6, 0.4) if k == "side" else Vector3(-1.2, 0.9, -4.0))
			P.reset_physics_interpolation()
			await T.aim(o.global_position + Vector3(0, 0.6, 0))
			await T.shot("ro_%d_%s" % [n, k])
		P.set_physics_process(true)
		for q in men:
			G.folk.people.erase(q)
			q.queue_free()
		o.queue_free()
		await T.sec(0.5)


func _b() -> void:
	var o := Tender.new()
	_boat(o)
	await T.sec(1.0)
	var c := o.global_position + Vector3(0, 0.30, 0.3)
	var n := 0
	for e: float in [-1.0, 1.0]:
		var h := G.ray(c + Vector3(e * 3.0, 0, 0), c + Vector3(e * 0.2, 0, 0), G.LAYER_VEHICLE)
		n += int(not h.is_empty())
	T.ok(n == 2, "борт шлюпки с обеих сторон твёрдый: %d из 2" % n)
	# Человек идёт в борт и остаётся снаружи.
	P.set_physics_process(true)
	P.velocity = Vector3.ZERO
	P.global_position = o.global_position + Vector3(-1.9, 0.05, 0.3)
	P.reset_physics_interpolation()
	o.global_position.y = G.world.top(o.global_position.x, o.global_position.z) + 0.25
	await T.sec(0.5)
	for i in 25:
		P.yaw = -PI * 0.5
		P.stick = Vector2(0, -1)
		await T.sec(0.1)
	P.stick = Vector2.ZERO
	var x := P.global_position.x - o.global_position.x
	T.ok(x < -0.6 or P.global_position.y > o.global_position.y + 0.3, "сквозь борт не прошёл: %.2f м от середины, выше дна на %.2f" % [x, P.global_position.y - o.global_position.y])
	P.global_position = o.global_position + Vector3(60, 5, 0)
	await T.sec(1.5)
	T.ok(o.find_children("*", "AnimatableBody3D", true, false).is_empty(), "вдали корпуса для столкновений нет")
	o.queue_free()


class Sitter extends Brain:
	var at: Array

	func drive(q: Person, _dt: float) -> Array:
		q.global_position = at[0]
		q._yaw = at[1]
		q.velocity = Vector3.ZERO
		q.collision_layer = 0
		q.state = "sit"
		task = "row" if at[2] else ""
		return [Vector3.INF, 0.0]
