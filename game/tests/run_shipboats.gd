extends RefCounted
## Шлюпки больших судов. Буквы: p - сколько их и где стоят, u - деталь становится лодкой и пишется в запись, a - команда идёт на берег и обратно.

var T: Node
var Y: RefCounted


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	var P := G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "pua"
	var s: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 14, 40)
	await t.sec(4.0)
	if only.contains("p"):
		for k: String in Shipwright.PLANS:
			_places(k)
	if only.contains("u"):
		await _unship(s)
	if only.contains("a"):
		await _ashore(s)


func _places(k: String) -> void:
	var c: Dictionary = Shipwright.PLANS[k]
	var want := Boats.order(c)
	var list := Shipwright.parts(k)
	var boats := list.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "boat")
	T.ok(boats.size() == want.size(), "%s: шлюпок %d, положено %d: %s" % [k, boats.size(), want.size(), boats.map(func(p: Build.Piece) -> Array: return [p.data.kind, p.data.how, p.xf.origin.snappedf(0.1)])])
	var masts := list.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow")
	for p: Build.Piece in boats:
		for m: Build.Piece in masts:
			if p.data.how == "boom":
				T.ok(absf(m.xf.origin.x - p.xf.origin.x) > p.size.x * 0.5 - 0.35 or absf(p.xf.origin.z) > p.size.z * 0.5 + 0.12, "%s: шлюпка на рострах не сквозь мачту: %.1f от неё" % [k, absf(m.xf.origin.x - p.xf.origin.x)])
	for p: Build.Piece in list:
		if p.data.get("form", "") == "skid":
			var deck := 0.0
			for d: Build.Piece in list:
				if d.data.get("form", "") == "deck" and float(d.data.at[0]) <= p.xf.origin.x and float(d.data.at[1]) >= p.xf.origin.x:
					deck = maxf(deck, float(d.data.y) + Shaped.KEEL.x * 0.5)
			T.ok(p.xf.origin.y + float(p.data.h) - 0.05 - deck > 2.0, "%s: под рострами ходят в рост: %.2f м" % [k, p.xf.origin.y + float(p.data.h) - deck])


func _unship(s: Vector3) -> void:
	var v := Shipwright.spawn("brig", Transform3D(Basis.IDENTITY, s + Vector3(0, -0.6, 0)))
	await load("res://tests/run_ships.gd").ready(T, v)
	await T.sec(5.0)
	var n := Boats.on(v).size()
	var wide := v._wide
	T.ok(n >= 2, "бриг: шлюпок деталями %d" % n)
	var p: Build.Piece = Boats.on(v)[-1]
	var was := v.global_transform * p.xf.origin
	var b := Boats.unship(v, p)
	# Ни на кадр не пропадает: ни сама лодка на палубе, ни её вид в руках гребцов, см. Lighter._dress.
	var body := Node3D.new()
	v.add_child(body)
	Rowing.copy(b, body)
	var least := [1000, 1000]
	var frames := 0
	while frames < 600 and (frames < 30 or not b.formed() or body.get_children().any(func(q: Node) -> bool: return q is Rowing.Later)):
		least[0] = mini(least[0], _seen(b) if b.visible else 0)
		least[1] = mini(least[1], _seen(body))
		frames += 1
		await T.get_tree().process_frame
	T.ok(least[0] > 0 and least[1] > 0, "корпус виден с первого кадра: на палубе сеток %d, у гребцов %d" % least)
	T.ok(b.formed() and b.guise == null and _seen(body) > 0, "свой корпус встал на место прежнего вида через %d кадров" % frames)
	body.queue_free()
	await T.sec(1.0)
	T.ok(Boats.on(v).size() == n - 1 and b.stowed == v and b.global_position.distance_to(was) < 0.6, "шлюпка стала лодкой на том же месте: %.2f м" % b.global_position.distance_to(was))
	T.ok(Dinghy.stock(b) == "dinghy" and b.rows.size() == 2, "она по образцу «%s», вёсел пар %d" % [Dinghy.stock(b), b.rows.size()])
	T.ok(absf(v._wide - wide) < 0.3 and v.global_basis.y.y > 0.95, "бриг ровно стоит, ширина %.2f, была %.2f, на плаву %s, наклон %.3f" % [v._wide, wide, v._afloat, v.global_basis.y.y])
	# Стрелы: шлюпку за кормой спускают на воду.
	var m: Machine = null
	for q in v.parts:
		if q.data.get("kind", "") == "davit":
			m = q.node as Machine
	var own := Boats.at_davit(v, m)
	T.ok(own != null, "у балок своя шлюпка")
	if own:
		var c := Boats.unship(v, own)
		m.hang_boat(c)
		m.piece.data.k = Boats.OUT
		m.lower(1.0)
		await T.sec(12.0)
		T.ok(c.stowed == null and c._afloat and c.water < 0.05, "спущена на воду: привязана %s, на плаву %s" % [c.stowed != null, c._afloat])
	v.lost = true
	v.queue_free()
	b.lost = true
	b.queue_free()
	await T.sec(1.0)


## Сколько сеток видно, вёсла не в счёт.
func _seen(n: Node) -> int:
	return n.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.mesh != null and m.is_visible_in_tree() and not m.is_queued_for_deletion() and not m.get_parent() is Rowing).size()


func _ashore(_s: Vector3) -> void:
	var F := G.folk
	var c := F.squad
	var home: Dictionary = {}
	for q: Dictionary in F.around(G.player.global_position, 6):
		if home.is_empty() and F._shore(q):
			home = q
	if home.is_empty():
		T.ok(false, "деревни у воды нет")
		return
	var w := Squad.bank_of((F._shore_xf(home) as Transform3D).origin, 40.0)
	var at := Vector3.INF
	for i in 48:
		var p := w + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * (24.0 + 6.0 * (i / 16))
		if at == Vector3.INF and G.world.height(p.x, p.z) < -3.2:
			at = Vector3(p.x, 0, p.z)
	T.ok(at != Vector3.INF, "место для судна у берега")
	if at == Vector3.INF:
		return
	G.player.global_position = at + Vector3(0, 12, 6)
	await T.sec(6.0)
	var v := Shipwright.spawn("brig", Transform3D(Basis.IDENTITY, at + Vector3(0, -0.6, 0)))
	await load("res://tests/run_ships.gd").ready(T, v)
	await T.sec(4.0)
	v.moored = true
	c.sea = true
	c.mates = []
	home.born = true
	for i in 10:
		var m := {"village": home.id, "index": 400 + i, "name": "Матрос %d" % i, "role": "", "job": "stay", "work": "hunter", "fed": G.sky.time, "tired": 0.0, "at": G.arr(G.player.global_position), "post": G.arr(G.player.global_position)}
		c.mates.append(m)
		c._bring(m)
		c.set_role(m, ["helm", "sail", "sail", "cook", "sail", "sail", "guard", "sail", "sail", "sail"][i], v)
	await T.sec(2.0)
	var had := Boats.on(v).size()
	print("    ", c._go_ashore())
	T.ok(not c.boats.is_empty() and Boats.on(v).size() < had and c.boats.all(func(l: Lighter) -> bool: return is_instance_valid(l._own)), "на берег идут на своих шлюпках: %d, на судне осталось %d" % [c.boats.size(), Boats.on(v).size()])
	await T.till(func() -> bool: return c.boats.all(func(l: Lighter) -> bool: return l._step == "land"), 90.0)
	T.ok(c.boats.all(func(l: Lighter) -> bool: return l._step == "land"), "дошли до берега")
	print("    ", c._go_aboard(false))
	await T.till(func() -> bool: return c.boats.is_empty(), 120.0)
	T.ok(c.boats.is_empty() and c._stowed().size() + Boats.on(v).size() >= had, "вернулись, шлюпки снова на судне: %d и %d" % [c._stowed().size(), Boats.on(v).size()])
