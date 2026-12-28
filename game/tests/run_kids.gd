extends RefCounted
## Детей ранить и убить нельзя. Буквы: h - удар, стрела, ядро, дерево, лава, зверь, воин по ребёнку, o - кнопки и замах рядом,
## b - зверь выбирает добычу, d - смерть, могилы, запустение деревни и ватага, s - запись.

var T: Node
var P: Player
var vil: Dictionary


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 10.0 / 24.0
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "hobds"
	vil = load("res://tests/run_towns.gd").alive(9)
	_calm()
	var at: Vector3 = vil.fire
	at.y = G.world.top(at.x + 4.0, at.z)
	await T.stand(at + Vector3(4, 0.5, 0), 60.0)
	await T.sec(10.0)
	if (vil.get("kids", []) as Array).is_empty():
		Kin.bear(vil)
		await T.sec(3.0)
	T.ok(_kid() != null, "ребёнок в деревне есть, детей %d" % (vil.kids as Array).size())
	if _kid() == null:
		return
	if only.contains("h"):
		await _harm()
	if only.contains("o"):
		await _swing()
	if only.contains("b"):
		await _prey()
	if only.contains("s"):
		await _saved()
	if only.contains("d"):
		_death()


func _calm() -> void:
	for c in G.fauna.list.duplicate():
		c.queue_free()
	G.fauna.list.clear()
	G.fauna._t = 1e9


func _kid() -> Person:
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and (q as Person).kid and not (q as Person).dead and is_same((q as Person).village, vil):
			return q
	return null


func _grown(near: Vector3) -> Person:
	var best: Person = null
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and not (q as Person).kid and not (q as Person).guest and (q as Person).brain == null and not (q as Person).dead and is_same((q as Person).village, vil):
			if best == null or (q as Person).global_position.distance_to(near) < best.global_position.distance_to(near):
				best = q
	return best


## Ребёнок посреди деревни, здоров и спокоен.
func _ready_kid(off := Vector3(7, 0, 0)) -> Person:
	var q := _kid()
	var p := P.global_position + off
	p.y = G.world.top(p.x, p.z) + 0.2
	q.global_position = p
	q.reset_physics_interpolation()
	q._get_up()
	q._scare = 0.0
	q.alarm = {}
	q.state = "idle"
	return q


func _harm() -> void:
	print("  вред ребёнку")
	var foe := Person.new()
	var raider := War.Warrior.new()
	raider.own = vil
	raider.foe = vil
	raider.setup(vil, 0)
	foe.brain = raider
	var wolf: Creature = G.fauna.add("wolf", P.global_position + Vector3(60, 1, 0))
	var ways := {
		"удар": func(q: Person) -> void: q.hurt(400.0, P.global_position, P),
		"удар без хозяина": func(q: Person) -> void: q.hurt(400.0, P.global_position, null),
		"воин": func(q: Person) -> void: q.hurt(400.0, P.global_position, foe),
		"зверь": func(q: Person) -> void: q.hurt(400.0, P.global_position, wolf),
		"лава": func(q: Person) -> void:
			for i in 20:
				q.hurt(40.0, q.global_position, null),
		"стрела": func(q: Person) -> void: _shoot(q, "arrow"),
		"пуля": func(q: Person) -> void: _shoot(q, "bullet"),
		"ядро": func(q: Person) -> void: _shoot(q, "ball"),
		"взрыв": func(q: Person) -> void: G.build.blast(q.global_position, 2.5, 400.0),
		"дерево": func(q: Person) -> void: _tree(q),
	}
	for k: String in ways:
		var q := _ready_kid()
		var hp := q.hp
		var id := q.get_instance_id()
		await T.sec(0.1)
		var was := q.global_position
		(ways[k] as Callable).call(q)
		var ran := false
		for i in 20:  # стрела и ядро ещё летят, а мерили испуг в один миг
			await T.sec(0.1)
			ran = ran or is_instance_valid(q) and q._scare > 0.0
		var o := instance_from_id(id) as Person
		T.ok(o != null and not o.dead and is_equal_approx(o.hp, hp), "%s: ребёнок цел" % k)
		if o and k != "взрыв":
			T.ok(ran, "%s: испугался и убежал, прошёл %.1f м" % [k, G.flat(o.global_position - was).length()])
		await T.sec(1.0)
		P.health = 100.0
	foe.free()
	wolf.queue_free()
	G.fauna.list.erase(wolf)
	T.ok(not (vil.get("feuds", []) as Array).any(func(f: Dictionary) -> bool: return Kin.is_child(vil, int(f.i))), "дети обид не копят")


func _shoot(q: Person, kind: String) -> void:
	var to := q.global_position + Vector3(0, 0.55, 0)
	q._drop_steps()
	q._goal = q.global_position  # стоит на месте, иначе выстрел проверил бы только промах
	var from := to + Vector3(0, 0.2, 1.3)
	Shot.fire(from, (to - from).normalized() * 60.0, kind, 300.0, null)


func _tree(q: Person) -> void:
	var it := {}
	for k: Vector2i in G.flora._near:
		for o: Dictionary in G.flora._near[k].items:
			if FloraDefs.LIST[o.k].t == "tree" and float(FloraDefs.LIST[o.k].len) > 4.0:
				it = o
	T.ok(not it.is_empty(), "дерево нашлось")
	if it.is_empty():
		return
	var n := Node3D.new()
	G.flora.add_child(n)
	n.global_position = q.global_position - Vector3(3, 0, 0)
	G.flora._landed({"it": it, "n": n, "men": false, "own": false}, Vector3.RIGHT, 8.0)


func _swing() -> void:
	print("  кнопки и замах рядом")
	P.bag.slots[P.bag.sel] = {"id": _axe(), "n": 1}
	P.bag.touch()
	var acts := P.acts
	T.ok(float(acts.hand_tool().get("dmg", 0.0)) > 8.0, "топор в руках: %s" % acts.hand_id())
	var q := _ready_kid(Vector3(3, 0, 0))
	acts.list.clear()
	acts._o_person(q)
	T.ok(not acts.list.any(func(a: Dictionary) -> bool: return a.n == Lang.t("Ударить")), "«Ударить» на ребёнка не предлагают")
	var man := _grown(q.global_position)
	man.global_position = q.global_position + Vector3(2, 0.2, 2)
	await T.sec(0.3)
	acts.list.clear()
	acts._o_person(man)
	var hit := acts.list.filter(func(a: Dictionary) -> bool: return a.n == Lang.t("Ударить"))
	T.ok(hit.size() == 1, "на взрослого «Ударить» есть")
	if hit.is_empty():
		return
	q = _ready_kid(Vector3(3, 0, 0))
	for o in G.folk.people:
		o._angry = 0.0
	G.folk.trial.now = {}  # за прежние удары могли уже повести к старосте
	Person._scold = 0
	var rep := int(vil.rep)
	var act: Dictionary = (hit[0] as Dictionary).duplicate()
	act.fn = func() -> void: pass  # замахнулся и промахнулся
	acts._run(act)
	T.ok(q._scare > 0.0, "замах рядом: ребёнок побежал")
	T.ok(G.folk.people.any(func(o: Person) -> bool: return not o.kid and o._angry > 0.0), "взрослые злятся")
	T.ok(not G.folk.people.any(func(o: Person) -> bool: return o.kid and o._angry > 0.0), "дети в драку не идут")
	T.ok(int(vil.rep) == rep - 4, "репутация %d, была %d" % [int(vil.rep), rep])
	await T.sec(3.0)
	P.health = 100.0


func _axe() -> String:
	for id: String in Items.all:
		var t: Dictionary = Items.get_def(id).get("tool", {})
		if t.get("kind", "") == "axe" and float(t.get("dmg", 0.0)) > 8.0:
			return id
	return ""


func _prey() -> void:
	print("  зверь и дети")
	for kind: String in ["wolf", "bear", "boar"]:
		var q := _ready_kid(Vector3(12, 0, 0))
		var c: Creature = G.fauna.add(kind, q.global_position + Vector3(2, 0.2, 0))
		c.chase(q)
		var a := c._foe != q
		c._growl(q)
		T.ok(a and c._foe != q, "%s ребёнка добычей не берёт" % kind)
		var bad := false
		for i in 40:
			q.global_position = c.global_position + Vector3(2, 0.2, 0)
			q.alarm = {}
			G.folk.defend._prowl(c)
			bad = bad or c._foe == q
		T.ok(not bad, "%s рядом с ребёнком: цель %s" % [kind, (c._foe as Person).pname if c._foe is Person else "-"])
		c.queue_free()
		G.fauna.list.erase(c)
		await T.sec(0.5)


func _saved() -> void:
	print("  запись")
	var n := (vil.kids as Array).size()
	var id: String = vil.id
	var dir := Saver.create("Дети", 7)
	G.saver.path = "%s/%s" % [Saver.DIR, dir]
	G.saver.save()
	var rules := G.rules
	P = null
	T.P = null
	await T.game.dispose()
	await T.sec(0.3)
	await T.begin(7, dir, rules)
	P = G.player
	vil = G.folk.villages[id]
	T.ok((vil.kids as Array).size() == n, "после загрузки детей столько же: %d" % n)


func _death() -> void:
	print("  смерть, могилы, запустение")
	var r: Dictionary = vil.kids[0]
	var n := (vil.kids as Array).size()
	var g := Graves.count(vil)
	for why: String in ["raid", "beast:wolf", "tree", "age", "player", ""]:
		Kin.die(vil, int(r.i), why)
	T.ok((vil.kids as Array).size() == n and Graves.count(vil) == g, "ребёнок не умирает, могилы нет")
	T.ok(Graves.text({"n": "Имя", "w": false, "a": 12, "d": 3, "y": "raid"}).contains("18"), "детских лет на кресте не бывает")
	var old := {"list": []}
	G.folk.graves._first(vil, old)
	T.ok(not old.list.is_empty() and old.list.all(func(e: Dictionary) -> bool: return int(e.get("a", 99)) >= 18), "изначальные могилы без детей: %d" % old.list.size())
	var all := func() -> int:
		var k := 0
		for id: String in G.folk.villages:
			k += (G.folk.villages[id].get("kids", []) as Array).size()
		return k
	G.folk.around(vil.p, 4)
	var was: int = all.call()
	# Ватага без цели ставит новую деревню: дети с ней.
	var b := {}
	Kin.bring(vil, b)
	var men := Kin.crowd(vil, 2)
	b.merge({"id": 987654, "to": "", "led": false, "kind": "free", "men": men, "nap": "", "at": G.arr(vil.p + Vector3(700, 0, 700))})
	G.folk.exodus._arrive(b, G.vec(b.at))
	T.ok(all.call() == was, "ватага пришла, дети с ней: было %d, стало %d" % [was, all.call()])
	# Деревня опустела совсем.
	for v: Dictionary in G.folk.villages.values():
		if not (v.get("kids", []) as Array).is_empty() and v.id != vil.id:
			n = (v.kids as Array).size()
			was = all.call()
			Fate.desert(v, Ages.now())
			T.ok((v.kids as Array).is_empty() and all.call() == was, "%s опустела, %d детей взяли соседи: было %d, стало %d" % [v.name, n, was, all.call()])
			break
