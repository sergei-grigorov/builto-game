extends RefCounted
## Одежда: сетки всех нарядов, форма отряда по должностям, новичок, запись, игрок и жители. Арг: m - сетки, s - отряд, v - жители,
## r - все наряды рядами (кадры).


## Поставить человека в наряде: set_ из Dress.SETS, at - ноги, to - куда лицом. over - {top, legs, hat, hn}.
static func stand(set_: String, woman: bool, at: Vector3, to: Vector3, kid := false, over := {}) -> Limbs:
	var n := Dress.fit(Dress.suit_of(set_, over), woman)
	var k := absi(hash([set_, woman, at.x]))
	var face: String = ("girl" if woman else "boy") if kid else ["woman0", "woman1"][k % 2] if woman else ["man0", "man1", "man2", "sailor"][k % 4]
	var s := Limbs.new()
	G.game.add_child(s)
	s.setup(Dress.key(n.set, woman, face, "wig" if n.get("wig", false) else "braid" if kid and woman else "w" if woman else "m", n.hn, kid, n.get("cane", false)), G.meta.rig, G.meta.parent, "person")
	Dress.paint(s.mi, {"shirt": Color(str(n.top)), "pants": Color(str(n.legs)), "hat": Color(str(n.hat)), "hair": Color(Person.HAIR[k % 4]), "skin": Color(1.0, 0.97, 0.94)})
	var d := to - at
	s.global_transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)).scaled(Vector3.ONE * (0.62 if kid else 0.95 if woman else 1.0)), at)
	return s


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "msv"
	t.ok(Dress.ready(), "части нарядов на месте: %d" % Dress._parts.size())
	if only.contains("m"):
		_meshes(t)
	if only.contains("r"):
		await _rows(t, Y)
	if only.contains("s"):
		await _squad(t, Y)
	if only.contains("v"):
		await _folk(t)
	t.done()


func _meshes(t: Node) -> void:
	var most := 0
	var far := 0
	var bad: Array[String] = []
	for k: String in Dress.SETS:
		for w: bool in [false, true]:
			if w and Dress.MEN.has(k) or not w and Dress.LADIES.has(k):
				continue
			var n: String = Dress.key(k, w, "woman0" if w else "man0", "w" if w else "m", Dress.SETS[k][3])
			var m := G.people(n) as ArrayMesh
			var arr := m.surface_get_arrays(0)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var top := 0
			for i in idx:
				top = maxi(top, i)
			if m.get_surface_count() != 1 or top >= (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() or idx.size() < 9000:
				bad.append(n)
			most = maxi(most, idx.size() / 3)
			far = maxi(far, (G.people(n + "_far").surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
	t.ok(bad.is_empty(), "сетки нарядов целы, по одной поверхности: %s" % ", ".join(bad))
	print("    треугольников вблизи до %d, вдали до %d" % [most, far])
	t.ok(far < 1000, "вдали человек простой: %d" % far)
	var t0 := Time.get_ticks_usec()
	Dress._made.clear()
	G.people(Dress.key("officer", false, "man0", "wig", "laced"))
	print("    сложить сетку: %.1f мс" % ((Time.get_ticks_usec() - t0) / 1000.0))


## Все наряды рядами: спереди и сзади.
func _rows(t: Node, Y: RefCounted) -> void:
	var o: Vector3 = await Y._flat(t)
	var P := G.player
	await t.put(o + Vector3(0, 1.0, 6))
	await t.sec(3.0)
	P.set_physics_process(false)
	var all := []
	for k: String in Dress.SETS:
		if not Dress.LADIES.has(k):
			all.append([k, false, false])
		if not Dress.MEN.has(k):
			all.append([k, true, false])
	all += [["peasant", false, true], ["maid", true, true]]
	for r in ceili(all.size() / 6.0):
		for back: bool in [false, true]:
			var made: Array[Limbs] = []
			var part := all.slice(r * 6, r * 6 + 6)
			for i in part.size():
				var at := o + Vector3((i - 2.5) * 0.95, 0, 0)
				at.y = G.world.top(at.x, at.z)
				made.append(stand(part[i][0], part[i][1], at, at + Vector3(0.25, 0, -1.0 if back else 1.0), part[i][2]))
			await Y._look(t, o + Vector3(0, 0.95, 0), Vector3(0, 0.35, 4.6), "dr_row%d%s" % [r, "b" if back else "a"])
			for s in made:
				s.queue_free()
	P.set_physics_process(true)


func _squad(t: Node, _Y: RefCounted) -> void:
	var P := G.player
	var s := G.folk.squad
	var v: Dictionary = G.folk.around(P.global_position, 1)[0]
	await t.put(v.p + Vector3(9, 1.0, 12))
	await t.sec(8.0)
	v.rep = 40
	v.pop = 9
	G.folk._people(v)
	await t.sec(1.0)
	var men: Array[Person] = []
	for q in G.folk.people:
		if not q.kid and not q.guest and men.size() < 5:
			men.append(q)
	var late: Person = men.pop_back()
	for q in men:
		s.hire(q)
	await t.sec(1.5)
	var was := men[0].dressed
	G.hud.open("dress", {"s": s})
	await t.sec(0.5)
	var D := G.hud.screen as DressScreen
	t.ok(D != null and not D._doll.mi.mesh.get_surface_count() == 0, "экран одежды с предпросмотром")
	D.form("british")
	await t.sec(2.0)
	await t.shot("dr_screen")
	t.ok(men.all(func(q: Person) -> bool: return q._sk._name.begins_with("w:")) and men[0].dressed != was, "форма надета сразу")
	for i in men.size():
		s.mates[i].trade = ["cook", "guard", "build", "hunt"][i]
	await t.sec(2.0)
	for i in men.size():
		var want: String = [["cook"], ["marine"], ["craft"], ["hunter", "peasant"]][i][int(i == 3 and men[i].woman)]
		t.ok(men[i]._sk._name.begins_with("w:%s:" % want), "%s одет по должности: %s" % [Squad.TRADES[s.mates[i].trade], men[i]._sk._name])
	# Сменили должность - сменилась одежда.
	s.mates[0].trade = "guard"
	await t.sec(1.6)
	t.ok(men[0]._sk._name.begins_with("w:marine:"), "сменил должность - переоделся: " + men[0]._sk._name)
	# Свой цвет на одну должность.
	D._duty = "guard"
	D.put("top", Dress.DYES[9])
	await t.sec(1.6)
	t.ok((men[0]._sk.mi.get_instance_shader_parameter("shirt") as Color).is_equal_approx(Color(Dress.DYES[9])), "свой цвет куртки у стрелков")
	t.ok(men[2]._sk._name.begins_with("w:craft:"), "остальных выбор не тронул")
	G.hud.close()
	# Новичок.
	s.hire(late)
	s.mates[-1].trade = "guard"
	await t.sec(1.6)
	t.ok(late._sk._name.begins_with("w:marine:"), "новичок сразу в форме: " + late._sk._name)
	t.ok(str(Dress.mine().set) == "officer", "игрок одет старшим: %s" % Dress.mine().set)
	# Запись.
	var o := Squad.new()
	var d: Dictionary = JSON.parse_string(JSON.stringify({"form": s.save().form}))
	o.form = d.form
	t.ok(Dress.order(o.form, "guard").top == Dress.DYES[9] and Dress.order(o.form, "guard").set == "marine", "форма переживает запись")
	var line := s.mates.map(func(m: Dictionary) -> Person: return s.person(m)).filter(func(q: Person) -> bool: return q != null)
	t.ok(line.size() >= 4, "отряд на месте: %d" % line.size())
	# Спит без шляпы и встаёт в ней же.
	var q: Person = men[1]
	q._lying = true
	q._flat_out()
	t.ok(q._sk._name.ends_with("_bare"), "спит без шляпы")
	q._get_up()
	t.ok(not q._sk._name.ends_with("_bare"), "встал и надел")
	s.form = {}
	await t.sec(1.6)
	t.ok(men[1].dressed == Dress.of(men[1]).sign + Dress.of(men[1]).name and Dress.suit(s, s.mates[1]).is_empty(), "форму сняли - снова своё")


func _folk(t: Node) -> void:
	var P := G.player
	var v: Dictionary = G.folk.around(P.global_position, 1)[0]
	await t.put(v.p + Vector3(9, 1.0, 12))
	await t.sec(8.0)
	v.pop = 12
	G.folk._people(v)
	await t.sec(2.0)
	var seen := {}
	var n := 0
	for q in G.folk.people:
		if is_same(q.village, v) and not q.guest:
			seen[q.dressed] = true
			n += 1
	t.ok(n > 3 and seen.size() >= n - 1, "соседи одеты по-разному: %d из %d" % [seen.size(), n])
	var boss := Elder.chief(v)
	await t.sec(1.5)
	for q in G.folk.people:
		if is_same(q.village, v) and q.index == boss and not q.guest:
			t.ok(q._sk._name.contains("governor") and q._sk._name.contains("wig") or q._sk._name.contains("lady"), "староста в парике: " + q._sk._name)
	# Игрок стал старостой: парик и кафтан; снят - снова простое.
	var E := G.folk.elder
	E.me = {"v": v.id, "since": G.sky.time, "work": 0.0, "share": 0.0, "due": G.sky.time + 9.0, "slack": 0, "home": [], "own": false, "head": true, "post": G.sky.time}
	t.ok(Dress.mine().set == "governor", "игрок-староста: " + str(Dress.mine().set))
	await t.sec(1.5)
	t.ok(P.body._sk._name.begins_with("w:governor:"), "тело игрока в том же: " + P.body._sk._name)
	G.hud.open("dress", {"v": v})
	await t.sec(0.4)
	var D := G.hud.screen as DressScreen
	D._duty = "women"
	D.put("legs", "b03a30")
	await t.sec(1.6)
	var her: Array = G.folk.people.filter(func(q: Person) -> bool: return is_same(q.village, v) and q.woman and not q.kid and not q.guest)
	t.ok(her.all(func(q: Person) -> bool: return (q._sk.mi.get_instance_shader_parameter("pants") as Color).is_equal_approx(Color("b03a30"))), "староста выбрал женщинам юбки: %d" % her.size())
	G.hud.close()
	E.me.head = false
	t.ok(Dress.mine().set == "peasant", "снят - одет как житель")
	E.me = {}
	await t.sec(1.2)
	t.ok(P.body._sk._name.begins_with("w:peasant:"), "и на теле тоже: " + P.body._sk._name)
