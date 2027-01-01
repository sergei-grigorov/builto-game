extends RefCounted
## Груз из лагеря в шлюпку (Сергей 31.12): несут те бочонки и ящики, что стоят у склада, вместе с тем, что внутри, и ничего не достают
## из ниоткуда; чему тары не хватило, лежит в лодке само собой, и с каждой ношей её вид меняется. Буквы: k - тара туда и обратно,
## l - россыпь без тары, s - кадры (нужен экран).
const A := preload("res://tests/run_asked.gd")


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	var P := G.player
	P.spared = true
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.40
	await t.till(func() -> bool: return P._landing == 0.0, 20.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "kl"
	var by := A.new()
	var c: Array = by._coast(t, P)
	if c.is_empty():
		print("    берега рядом нет")
		return
	var dry: Vector3 = c[0]
	var out: Vector3 = c[2]
	await t.put(dry + Vector3(0, 0.4, 0) - out * 2.0)
	await t.sec(6.0)
	if only.contains("s"):
		await _shots(t, P, by, c)
	var s: Squad = await by._crew(t, dry - out * 4.0, 3)
	s.depot = dry - out * 7.0
	s.depot.y = G.world.top(s.depot.x, s.depot.z)
	if only.contains("k"):
		await _boxes(t, s, by._spawn_boat(c[1], out))
	if only.contains("l"):
		await _loose(t, s, by._spawn_boat(c[1], out))


## Тара по видам: в лагере, на борту и в руках.
func _count(s: Squad, v: Vehicle) -> Dictionary:
	var out := {}
	for p: Build.Piece in Tare.standing(s) + v.parts.filter(func(e: Build.Piece) -> bool: return e.fix == "lashed"):
		out[p.data.st.id] = int(out.get(p.data.st.id, 0)) + 1
	var held := s.in_hand()
	for id: String in ["keg", "crate", "trunk", "bale"]:
		if held.has(id):
			out[id] = int(out.get(id, 0)) + int(held[id])
	return out


## Как лодка выглядит сейчас: что на ней стоит и сколько в каждой куче.
func _look(v: Vehicle) -> int:
	return hash(v.parts.filter(func(e: Build.Piece) -> bool: return e.fix == "lashed").map(func(p: Build.Piece) -> Array: return [p.data.st.id, p.xf.origin.snappedf(0.01), p.size.snappedf(0.01), p.data.st.get("load", []) if p.data.st.id == Burden.ID else []]))


## Носят, пока не кончат. Возвращает {нош - сколько раз на борт что-то легло, видов - сколько раз она стала другой, лишнее, руки}.
func _carry(t: Node, s: Squad, v: Vehicle, most: Dictionary, secs: float) -> Dictionary:
	s.order({}, "stow", true)
	var r := {"loads": 0, "looks": 0, "over": {}, "hands": {}}
	var kg := 0.0
	var look := _look(v)
	var till := Time.get_ticks_msec() + int(secs * 1000.0 / Engine.time_scale)
	while not s.stowing.is_empty() and Time.get_ticks_msec() < till:
		await t.sec(0.2)
		var now := _count(s, v)
		for id: String in now:
			if id != Burden.ID and int(now[id]) > int(most.get(id, 0)):
				r.over[id] = int(now[id])
		var w: float = A.new()._kg(v)
		if absf(w - kg) > 0.01:
			r.loads += 1
			r.looks += 1 if _look(v) != look else 0
			kg = w
			look = _look(v)
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and q._load.visible and not q._steps.is_empty():
				r.hands[str(q._steps[0].get("carry", ""))] = true
	return r


func _boxes(t: Node, s: Squad, v: Vehicle) -> void:
	await t.sec(2.0)
	for id: String in ["keg", "keg", "crate"]:
		Tare.stand(s, id)
	t.ok(Tare.standing(s).size() == 3, "у склада стоят два бочонка и ящик: %d" % Tare.standing(s).size())
	s.store = {"bread": 40, "meat_cooked": 10, "nails": 60, "cloth": 6}
	var was := s.store.duplicate()
	var most := {"keg": 2, "crate": 1}
	var said := Stowage.lay(s, false)
	t.ok(said == "", "взялись грузить %s" % said)
	var r := await _carry(t, s, v, most, 240.0)
	var got := _count(s, v)
	t.ok(s.stowing.is_empty() and (r.over as Dictionary).is_empty(), "лишней тары не появилось: %s" % r.over)
	t.ok(int(got.get("keg", 0)) == 2 and int(got.get("crate", 0)) == 1 and Tare.standing(s).is_empty(), "в шлюпке те же два бочонка и ящик, у склада пусто: %s, у склада %d" % [got, Tare.standing(s).size()])
	var on := Stowage.things(v)
	t.ok(was.keys().all(func(k: String) -> bool: return int(on.get(k, 0)) == int(was[k])) and s.spare_all() == 0, "и весь запас: %s, в лагере %d" % [on, s.spare_all()])
	t.ok(int(r.looks) == int(r.loads) and int(r.loads) >= 2, "с каждой ношей лодка выглядит иначе: нош %d, видов %d" % [r.loads, r.looks])
	t.ok(not (r.hands as Dictionary).keys().any(func(k: String) -> bool: return k in ["sack", "bale", "trunk"]), "в руках только своё: %s" % str((r.hands as Dictionary).keys()))
	s.rowers.v = v
	t.ok(s.rowers.room() >= 2, "рядом с грузом сядут гребцы: %d" % s.rowers.room())
	# Записали посреди дела: ни бочонок, ни то, что в нём, не пропали.
	said = Stowage.lay(s, true)
	t.ok(said == "", "взялись выгружать %s" % said)
	s.order({}, "stow", true)
	var seen := false
	for i in 400:
		await t.sec(0.1)
		var held := s.in_hand()
		if held.has("keg"):
			seen = true
			var all := s.save()
			var d: Dictionary = all.store
			var there := Stowage.things(v)
			t.ok(int(all.tare.get("keg", 0)) == int(held.keg) and int(d.get("bread", 0)) + int(there.get("bread", 0)) == 40, "в записи бочонок и хлеб из рук: бочонков %d, хлеба %d и на борту %d" % [int(all.tare.get("keg", 0)), int(d.get("bread", 0)), int(there.get("bread", 0))])
			break
	t.ok(seen, "бочонок несли на руках")
	r = await _carry(t, s, v, most, 240.0)
	got = _count(s, v)
	t.ok(s.stowing.is_empty() and not Stowage.laden(v) and int(got.get("keg", 0)) == 2 and int(got.get("crate", 0)) == 1 and (r.over as Dictionary).is_empty(), "вся тара снова у склада: %s, лишнее %s" % [got, r.over])
	t.ok(s.count("bread") >= 37 and s.count("nails") == 60 and s.count("cloth") == 6, "и запас при ней: %s" % s.store)
	for p: Build.Piece in Tare.standing(s):
		Tare.lift(p.id)
	s._stand = {"keg": 1}
	await t.sec(3.0)
	t.ok(Tare.standing(s).size() == 1 and s._stand.is_empty(), "после загрузки бочонок, что был в руках, стоит у склада: %d" % Tare.standing(s).size())
	for p: Build.Piece in Tare.standing(s):
		Tare.lift(p.id)
	v.lost = true
	v.queue_free()
	await t.sec(0.5)


func _loose(t: Node, s: Squad, v: Vehicle) -> void:
	await t.sec(2.0)
	s.store = {"coal": 60, "plank": 12, "rope": 8}
	var was := s.store.duplicate()
	s.store.merge({"stone": 9, "log": 2})
	var said := Stowage.lay(s, false)
	t.ok(said == "", "взялись грузить россыпь %s" % said)
	var r := await _carry(t, s, v, {}, 300.0)
	var got := _count(s, v)
	t.ok(s.stowing.is_empty() and (r.over as Dictionary).is_empty() and got.keys() == [Burden.ID], "ни тюков, ни ящиков из ниоткуда: %s, лишнее %s" % [got, r.over])
	var on := Stowage.things(v)
	t.ok(was.keys().all(func(k: String) -> bool: return int(on.get(k, 0)) == int(was[k])) and s.spare_all() == 0, "всё на борту: %s, в лагере %d" % [on, s.spare_all()])
	t.ok(s.count("log") == 2 and s.count("stone") == 9 and not on.has("log") and not on.has("stone"), "а брёвна и камень остались в лагере: %s" % s.store)
	t.ok(int(r.looks) == int(r.loads) and int(r.loads) >= 4, "с каждой ношей лодка выглядит иначе: нош %d, видов %d" % [r.loads, r.looks])
	var up := 0.0
	for p in v.parts:
		if p.fix == "lashed" and p.data.has("floor"):
			up = maxf(up, p.xf.origin.y + p.size.y * 0.5)
	var seat := INF
	for p in v.parts:
		if p.data.get("form", "") == "thwart":
			seat = minf(seat, p.xf.origin.y - p.size.y * 0.5)
	t.ok(up > 0.0 and up < seat + 0.03, "длинное лежит на дне под банками: верх %.2f, банки с %.2f" % [up, seat])
	s.rowers.v = v
	t.ok(s.rowers.room() >= 2, "и гребцам есть где сесть: %d" % s.rowers.room())
	print("    в руках: ", (r.hands as Dictionary).keys())
	t.ok(Stowage.lay(s, true) == "", "взялись выгружать россыпь")
	r = await _carry(t, s, v, {}, 300.0)
	t.ok(s.stowing.is_empty() and not Stowage.laden(v) and not v.parts.any(func(p: Build.Piece) -> bool: return p.fix == "lashed"), "лодка пуста, и на дне ничего не осталось")
	t.ok(was.keys().all(func(k: String) -> bool: return s.count(k) >= int(was[k]) - (2 if k == "log" else 0)), "всё на берегу: %s" % s.store)
	v.lost = true
	v.queue_free()
	await t.sec(0.5)


# --- кадры


func _shots(t: Node, P: Player, by: RefCounted, c: Array) -> void:
	var out: Vector3 = c[2]
	var v: Vehicle = by._spawn_boat(c[1], out)
	await t.sec(2.0)
	G.hud.visible = false
	P.hands.visible = false
	var cam := Camera3D.new()
	cam.near = P.camera.near
	cam.far = 1200.0
	cam.cull_mask = P.camera.cull_mask
	cam.environment = P.camera.environment
	cam.attributes = P.camera.attributes
	G.game.add_child(cam)
	var i := 0
	for e: Array in [["", 0], ["plank", 12], ["log", 2], ["keg", 1], ["keg", 1], ["crate", 1], ["stone", 6], ["rope", 8], ["bread", 30], ["stone", 12]]:
		if e[0] in ["keg", "crate"]:
			print(e, " поставили ", Tare.put(v, e[0], [{"id": "bread", "n": 20}]))
		elif e[0] != "":
			print(e, " не влезло ", Hold.heap(v, e[0], e[1]))
		await t.sec(0.6)
		var o := v.global_position
		var b := v.global_basis
		cam.look_at_from_position(o + b.x * 2.7 + b.z * 1.9 + Vector3(0, 2.9, 0), o + Vector3(0, 0.2, 0))
		cam.make_current()
		cam.reset_physics_interpolation()
		await t.sec(0.2)
		await t.shot("burden_%d" % i)
		i += 1
	for p in v.parts:
		if p.fix == "lashed":
			print("  ", p.data.st.id, " ", p.xf.origin.snappedf(0.01), " ", p.size.snappedf(0.01), " ", p.data.st.get("load", []))
	P.camera.make_current()
	cam.queue_free()
	v.lost = true
	v.queue_free()
	G.hud.visible = true
	await t.sec(0.5)
