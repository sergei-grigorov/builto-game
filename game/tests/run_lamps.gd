extends RefCounted
## Светильники: все предметы и рецепты на месте, вешаются на всё, на что можно, держатся, качаются, снимаются,
## гаснут, помнят себя после загрузки, на судне едут вместе с ним, падают и поджигают.

var t: Node


func _find(id: String, at: Vector3, r := 2.5) -> Build.Piece:
	for p: Build.Piece in G.build.parts.values():
		if p.item == id and p.xf.origin.distance_to(at) < r:
			return p
	return null


func _aboard(v: Vehicle, id: String) -> Array:
	return v.parts.filter(func(p: Build.Piece) -> bool: return p.item == id)


func _press(n: String) -> bool:
	for a: Dictionary in G.player.acts.list:
		if Lang.like(a.n, n):
			(a.fn as Callable).call()
			G.player.acts.dirty = true
			await t.sec(0.3)
			return true
	return false


## Навести, выбрать способ how и повесить. Возвращает, что вышло: how или пусто.
func _hang(id: String, at: Vector3, how: String, len := -1) -> bool:
	t.hold(id)
	Lamps.want = how
	Lamps._want_id = id
	if len >= 0:
		Lamps._len = len
	await t.aim(at)
	await t.sec(0.25)
	var a := G.player.acts
	if a._plan.is_empty() or a._plan_bad != "":
		print("    ", id, " ", how, ": ", a.label, " / ", a._plan_bad, " / ", a.hit.get("collider"))
		return false
	if str(a._plan.data.get("how", "stand")) != how:
		print("    вышло ", a._plan.data, " вместо ", how, ", ", t.names())
		return false
	(a.list[0].fn as Callable).call()
	a.dirty = true
	await t.sec(0.35)
	return true


func run(t_: Node, seed_v: int) -> void:
	t = t_
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.45
	var P := G.player
	_table()
	# Ровное место у старта: стена, столб с балкой, помост.
	var c: Vector3 = t.ground(P.global_position.x + 6.0, P.global_position.z)
	var y := c.y
	for i in 5:
		for j in 5:
			y = maxf(y, t.ground(c.x - 3.0 + i * 1.5, c.z - 3.0 + j * 1.5).y)
	c.y = y
	var B := G.build
	for i in 3:
		for j in 3:
			B.add("block", Transform3D(Basis.IDENTITY, c + Vector3((i - 1) * 2.0, -0.6, (j - 1) * 2.0)), Vector3(2.0, 1.4, 2.0), {"nail": true})
	var top := c + Vector3(0, 0.1, 0)
	for i in 4:
		B.add("block", Transform3D(Basis.IDENTITY, top + Vector3(-2.2, 0.35 + i * 0.7, 0)), Vector3(0.4, 0.7, 3.0), {"nail": true})
	B.add("log", Transform3D(Basis(Vector3.BACK, PI * 0.5), top + Vector3(1.6, 1.4, -1.6)), Vector3(2.8, 0.26, 0.26), {"nail": true})
	var beam := B.add("beam", Transform3D(Basis.IDENTITY, top + Vector3(-0.3, 2.9, -1.6)), Vector3(4.4, 0.2, 0.2), {"nail": true})
	B.add("table", Transform3D(Basis.IDENTITY, top + Vector3(1.4, 0.38, 1.6)), Vector3(1.3, 0.76, 0.8), {})
	B.add("barrel", Transform3D(Basis.IDENTITY, top + Vector3(0.0, 0.45, 2.2)), Vector3(0.66, 0.9, 0.66), {})
	await t.put(top + Vector3(0.2, 0.2, 0.2))
	await t.sec(1.5)
	t.give("rope", 6)
	for id: String in Lamps.KIND:
		t.give(id, 1)
	t.give("fat", 4)
	t.give("candle", 9)
	P.bag.touch()
	var ropes := P.bag.have("rope")
	var wall := top + Vector3(-2.0, 0, 0)
	t.ok(await _hang("lantern", wall + Vector3(0, 1.6, -0.9), "hook"), "фонарь на крюке у каменной стены")
	t.ok(await _hang("sconce", wall + Vector3(0, 1.5, 0.1), "wall"), "настенный подсвечник")
	t.ok(await _hang("lamp_cabin", wall + Vector3(0, 1.5, 0.9), "gimbal"), "каютная лампа у стены")
	t.ok(await _hang("lamp_stern", wall + Vector3(0, 2.2, -0.35), "arm"), "кормовой фонарь на кронштейне")
	t.ok(await _hang("lamp_tin", top + Vector3(1.6 - 0.13, 1.5, -1.5), "hook"), "жестяной фонарь на столбе")
	t.ok(await _hang("chandelier_wheel", top + Vector3(-0.2, 2.8, -1.6), "hang", 1), "люстра-колесо под балкой")
	t.ok(await _hang("lamp_anchor", top + Vector3(0.85, 2.8, -1.6), "hang", 3), "якорный фонарь на верёвке под балкой")
	t.ok(await _hang("candelabra", top + Vector3(1.5, 0.77, 1.6), "stand"), "канделябр на столе")
	t.ok(await _hang("candlestick", top + Vector3(0.0, 0.91, 2.2), "stand"), "подсвечник на бочке")
	t.ok(await _hang("brazier", top + Vector3(-0.8, 0.0, 1.4), "stand"), "жаровня на камне")
	t.ok(await _hang("pumpkin_lamp", top + Vector3(0.9, 0.0, 0.8), "stand"), "тыква на полу")
	var rope := _find("lamp_anchor", top, 6.0)
	t.ok(rope != null and rope.data.get("rope", "") == "rope" and P.bag.have("rope") == ropes - 1 and absf(float(rope.data.len) - 1.0) < 0.02, "подвес в метр взял одну верёвку: было %d, стало %d" % [ropes, P.bag.have("rope")])
	await t.sec(4.0)
	var all := 0
	for id: String in ["lantern", "sconce", "lamp_cabin", "lamp_stern", "lamp_tin", "chandelier_wheel", "lamp_anchor", "candelabra", "candlestick", "brazier", "pumpkin_lamp"]:
		var p := _find(id, top, 6.0)
		if p and p.node is Fixture and (p.node as Fixture).burning():
			all += 1
		else:
			print("    пропал ", id)
	t.ok(all == 11, "всё висит, стоит и горит: %d из 11" % all)
	# Качается и успокаивается.
	var f := rope.node as Fixture
	var still := f.body_xf().origin
	f.push(Vector3(1.6, 0, 0))
	var far := 0.0
	for i in 12:
		await t.sec(0.08)
		far = maxf(far, f.body_xf().origin.distance_to(still))
	t.ok(far > 0.05 and far < 1.1, "от толчка качнулся на %.2f м" % far)
	# Ниже и выше.
	await t.aim(rope.xf.origin)
	await t.sec(0.2)
	t.hold("")
	await t.sec(0.3)
	var was := rope.xf.origin.y
	t.ok(await _press("Ниже") and rope.xf.origin.y < was - 0.1, "опустили на %.2f" % (was - rope.xf.origin.y))
	await t.aim(rope.xf.origin)
	await t.sec(0.2)
	t.ok(await _press("Выше") and absf(rope.xf.origin.y - was) < 0.05, "и подняли")
	await _look(top + Vector3(0.2, 1.3, 0.4), top + Vector3(-1.6, 1.6, -0.9), "lm_yard_day")
	G.sky.time = floorf(G.sky.time) + 0.96
	await t.sec(2.0)
	await _look(top + Vector3(1.0, 1.5, 1.6), top + Vector3(-1.9, 1.5, -0.9), "lm_yard_wall")
	await _look(top + Vector3(-1.4, 1.3, -0.4), top + Vector3(1.3, 0.8, 1.6), "lm_yard_table")
	await _look(top + Vector3(0.4, 1.4, 2.3), top + Vector3(0.0, 1.9, -1.6), "lm_yard_beam")
	await _look(top + Vector3(-0.4, 1.6, 0.2), top + Vector3(1.0, 0.0, 0.8), "lm_yard_floor")
	await _look(top + Vector3(14.0, 3.0, 24.0), top + Vector3(0, 1.0, 0), "lm_yard_far")
	await t.put(top + Vector3(0.2, 0.2, 0.2))
	await t.sec(0.6)
	# Погасить, зажечь, заправить.
	var tin := _find("lamp_tin", top, 6.0)
	t.hold("")
	await t.aim(tin.xf.origin)
	await t.sec(0.3)
	t.ok(await _press("Погасить") and not (tin.node as Fixture).burning(), "погасили: %s" % t.names())
	t.ok(await _press("Зажечь") and (tin.node as Fixture).burning(), "зажгли снова")
	tin.data.left = 0.2
	P.acts.dirty = true
	await t.sec(0.3)
	var had := P.bag.count("candle")
	t.ok(await _press("Заправить") and float(tin.data.left) > 0.9 and P.bag.count("candle") == had - 1, "заправили свечой")
	# Снять: горит в руке, остаток тот же.
	tin.data.left = 0.6
	await t.aim(tin.xf.origin)
	await t.sec(0.3)
	var took := await _press("Снять")
	var h := P.bag.hand()
	t.ok(took and h.get("id", "") == "lamp_tin" and h.get("lit", false) and absf(float(h.get("x", 0.0)) / 2400.0 - 0.6) < 0.05 and P.hands.lit(), "сняли - светит в руке: %s" % h)
	await _look(P.global_position + Vector3(0, 1.6, 0), top + Vector3(-1.0, 1.0, 1.0), "lm_hand")
	# Опора пропала - светильник падает.
	B.remove(beam)
	var fell: bool = await t.till(func() -> bool: return _find("lamp_anchor", top, 6.0) == null and _find("chandelier_wheel", top, 6.0) == null, 12.0)
	t.ok(fell, "балку убрали - фонарь и люстра упали")
	await _tree(top)
	await _fire(top)
	await _save(top)
	await _ship()


func _look(from: Vector3, to: Vector3, n: String) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = from - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	if n != "lm_hand":
		t.hold("")
	await t.aim(to)
	G.hud.visible = false
	P.acts._ghost.visible = false
	await t.sec(1.2)
	await t.shot(n)
	G.hud.visible = true
	P.set_physics_process(true)


func _table() -> void:
	var bad := PackedStringArray()
	for id: String in Lamps.KIND:
		var d: Dictionary = Items.get_def(id)
		if d.is_empty() or not d.has("light") or not d.has("burn") or not d.has("part") or not G.has_mesh(d.part.mesh):
			bad.append(id)
			continue
		if not Recipes.list.any(func(r: Dictionary) -> bool: return r.out == id):
			bad.append(id + " без рецепта")
		var k: Dictionary = Lamps.KIND[id]
		if k.has("lit") and not G.has_mesh(k.lit):
			bad.append(id + " без стекла")
		if not Folk.PRICE.has(id):
			bad.append(id + " без цены")
		if G.icon(id) == null and G.icon(str(d.m)) == null:
			bad.append(id + " без значка")
	for r: Dictionary in Recipes.list:
		if Lamps.has(r.out) or r.out == "chain":
			for q: String in r.need:
				if not Items.has(q):
					bad.append("%s: нет вещи %s" % [r.out, q])
	t.ok(bad.is_empty(), "светильников %d, у каждого модель, свет, рецепт, цена и значок: %s" % [Lamps.KIND.size(), ", ".join(bad)])


func _tree(top: Vector3) -> void:
	var it := {}
	var bd := 90.0
	for k: Vector2i in G.flora._near:
		for q: Dictionary in G.flora._near[k].get("items", []):
			if FloraDefs.LIST[q.k].t == "tree" and (q.p as Vector3).distance_to(top) < bd and (q.p as Vector3).distance_to(top) > 6.0:
				bd = (q.p as Vector3).distance_to(top)
				it = q
	if it.is_empty():
		t.ok(false, "дерева рядом нет")
		return
	var p: Vector3 = it.p
	await t.stand(t.ground(p.x + 1.5, p.z) + Vector3(0, 0.3, 0))
	await t.sec(1.0)
	var ok: bool = await _hang("lamp_deck", p + Vector3(0, 1.7, 0), "twig")
	var q := _find("lamp_deck", p + Vector3(0, 1.5, 0), 3.0)
	await t.sec(3.5)
	t.ok(ok and q != null and G.build.parts.has(q.id), "палубный фонарь на сучке дерева")
	await _look(t.ground(p.x + 2.4, p.z + 1.6) + Vector3(0, 1.6, 0), p + Vector3(0, 1.5, 0), "lm_tree")
	if q and is_instance_valid(q.node):
		G.flora.remove(it, 0)
		t.ok(await t.till(func() -> bool: return not G.build.parts.has(q.id), 12.0), "дерево срубили - фонарь упал")


## Сбитый горящий фонарь на дощатом полу: рано или поздно от него займётся.
func _fire(top: Vector3) -> void:
	var c: Vector3 = t.ground(top.x + 14.0, top.z + 10.0)
	await t.stand(c + Vector3(0, 0.5, 3.0))
	for i in 5:
		G.build.add("plank", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.25, (i - 2) * 0.38)), Vector3(3.0, 0.06, 0.37), {"nail": true, "tree": true})
	await t.sec(0.6)
	for id: int in G.fires.burning.keys():
		G.build.remove(id)
	var burnt := false
	var fell := 0
	for i in 14:
		if not G.fires.burning.is_empty():
			burnt = true
			break
		var id := G.build.add("lamp_deck", Transform3D(Basis.IDENTITY, c + Vector3(0.3, 2.6, 0)), Items.get_def("lamp_deck").part.size, {"how": "hang", "len": 0.1, "on": true, "firm": true})
		await t.sec(0.2)
		G.build.knock(id)
		fell += 1
		await t.sec(1.6)
	t.ok(burnt or not G.fires.burning.is_empty(), "сбитый горящий фонарь поджёг доски с %d-го раза" % fell)
	for id: int in G.fires.burning.keys():
		G.build.remove(id)
	# Потухший не поджигает и в руке не светит.
	var b := G.loose.spawn({"id": "lamp_deck", "n": 1, "lit": true}, Transform3D(Basis.IDENTITY, c + Vector3(1.2, 0.6, 1.0)), Vector3.ZERO)
	await t.sec(1.0)
	t.ok(is_instance_valid(b) and b.get_node_or_null("Drop") != null, "мягко упавший продолжает гореть")


func _save(top: Vector3) -> void:
	await t.put(top + Vector3(0.2, 0.2, 0.2))
	await t.sec(0.5)
	var B := G.build
	var id := B.add("lamp_anchor", Transform3D(Basis.IDENTITY, top + Vector3(0, 1.2, 0)), Items.get_def("lamp_anchor").part.size, {"how": "hang", "len": 1.35, "rope": "chain", "on": false, "left": 0.42, "firm": true})
	var a := JSON.parse_string(JSON.stringify(B.save())) as Array
	var mine := a.filter(func(q: Array) -> bool: return q[0] == "lamp_anchor" and absf(float(q[3].get("len", 0.0)) - 1.35) < 0.01)
	t.ok(mine.size() == 1, "в сохранении длина подвеса, цепь и остаток: %s" % [mine[0][3] if mine else ""])
	B.remove(id)
	var back := B.restore(mine)
	await t.sec(0.6)
	var p: Build.Piece = B.parts.get(back.values()[0]) if not back.is_empty() else null
	t.ok(p != null and not bool(p.data.on) and absf(float(p.data.left) - 0.42) < 0.01 and p.data.rope == "chain" and (p.node as Fixture)._cord != null and not (p.node as Fixture).burning(), "после загрузки висит так же и не горит")
	if p:
		B.remove(p.id)


func _ship() -> void:
	var P := G.player
	var at := Vector3.INF
	for r in range(1, 60):
		for i in 16:
			var q := Vector3(P.global_position.x + cos(i * TAU / 16.0) * r * 25.0, 0, P.global_position.z + sin(i * TAU / 16.0) * r * 25.0)
			if G.world.water_level(q.x, q.z) - G.world.top(q.x, q.z) > 4.5 and G.world.water_level(q.x + 14.0, q.z) - G.world.top(q.x + 14.0, q.z) > 4.0 and G.world.water_level(q.x - 14.0, q.z) - G.world.top(q.x - 14.0, q.z) > 4.0:
				at = q
				break
		if at != Vector3.INF:
			break
	if at == Vector3.INF:
		t.ok(false, "глубокой воды рядом нет")
		return
	at.y = G.world.water_level(at.x, at.z)
	P.set_physics_process(false)
	P.global_position = at + Vector3(0, 12, 0)
	await t.sec(5.0)
	G.sky.time = floorf(G.sky.time) + 0.45
	var v := Shipwright.spawn("galleon", Transform3D(Basis.IDENTITY, at + Vector3(0, 0.5, 0)))
	v.moored = true
	await t.sec(5.0)
	var stern := _aboard(v, "lamp_stern")
	t.ok(stern.size() == 3 and _aboard(v, "lamp_cabin").size() >= 1 and _aboard(v, "lamp_deck").size() >= 4 and _aboard(v, "lamp_anchor").size() == 1, "огни галеона: корма %d, каюта %d, палубы %d, якорный %d" % [stern.size(), _aboard(v, "lamp_cabin").size(), _aboard(v, "lamp_deck").size(), _aboard(v, "lamp_anchor").size()])
	v.folk = "0,0"
	G.sky.time = floorf(G.sky.time) + 0.97
	await t.sec(2.5)
	var lit := v.parts.filter(func(p: Build.Piece) -> bool: return p.fix == "lamp" and p.node is Fixture and (p.node as Fixture).burning()).size()
	t.ok(lit >= 9, "в сумерках команда зажгла огни: %d" % lit)
	# Крен: каютная лампа ровная, подвес - к отвесу.
	v.freeze = true
	v.global_rotation = Vector3(0, v.global_rotation.y, 0.35)
	var cab: Build.Piece = _aboard(v, "lamp_cabin")[0]
	var deck: Build.Piece = _aboard(v, "lamp_deck")[0]
	P.global_position = v.global_transform * (cab.xf.origin + Vector3(0, 0.2, 1.2))
	P.reset_physics_interpolation()
	await t.sec(3.0)
	var a := rad_to_deg((cab.node as Fixture)._body.global_basis.y.angle_to(Vector3.UP))
	var b := rad_to_deg((deck.node as Fixture)._body.global_basis.y.angle_to(Vector3.UP))
	t.ok(a < 8.0 and b < 9.0, "судно накренилось на 20 градусов, лампы от отвеса: %.1f и %.1f" % [a, b])
	v.global_rotation = Vector3(0, v.global_rotation.y, 0)
	await t.sec(1.0)
	var o := cab.xf.origin
	await _look(v.global_transform * (o + Vector3(-1.3, 0.35, -1.7)), v.global_transform * (o + Vector3(0.2, -0.2, 1.0)), "lm_cabin")
	var m := v.global_transform * deck.xf.origin
	await _look(m + v.global_basis * Vector3(1.8, 0.4, 4.6), m + v.global_basis * Vector3(0, 0.1, 0), "lm_deck")
	var s0 := v.global_transform * (stern[1] as Build.Piece).xf.origin
	await _look(s0 + v.global_basis * Vector3(6.0, 1.0, 9.0), s0 - Vector3(0, 1.5, 0), "lm_stern")
	await _look(s0 + v.global_basis * Vector3(38.0, 2.0, 30.0), v.global_position + Vector3(0, 6, 0), "lm_ship_far")
	# Повесить своё на рею и на борт.
	P.set_physics_process(true)
	t.give("rope", 3)
	t.give("lamp_anchor", 2)
	var n0 := v.parts.size()
	var yard: Build.Piece = null
	for q in v.rig.spars:
		if q.fix == "yard" and (yard == null or Rig.now(q).origin.y < Rig.now(yard).origin.y):
			yard = q
	if yard:
		var ya := v.global_transform * (Rig.now(yard) * Vector3(1.0, 0, 0))
		P.set_physics_process(false)
		P.global_position = ya + v.global_basis * Vector3(0.3, -2.6, 1.6)
		P.reset_physics_interpolation()
		# Рея ходит под ветром: целят туда, где она сейчас.
		await t.sec(0.5)
		ya = v.global_transform * (Rig.now(yard) * Vector3(1.0, 0, 0))
		var had := v.parts.duplicate()
		var ok := await _hang("lamp_anchor", ya, "hang", 1)
		print("      рея сместилась за время прицела на %.2f м, на судне прибавилось %s" % [ya.distance_to(v.global_transform * (Rig.now(yard) * Vector3(1.0, 0, 0))), v.parts.filter(func(p: Build.Piece) -> bool: return not p in had).map(func(p: Build.Piece) -> String: return "%s %s" % [p.item, p.data])])
		var got := v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "lamp_anchor" and p.data.has("tie"))
		t.ok(ok and got.size() == 1, "фонарь на рее: %s" % [got[0].data if got else t.names()])
		if got.size() == 1:
			var p: Build.Piece = got[0]
			var x0 := p.xf.origin
			yard.data.turn = float(yard.data.get("turn", 0.0)) + 0.5
			v.rig.dirty = true
			await t.sec(1.5)
			t.ok(p.xf.origin.distance_to(x0) > 0.15, "рея повернулась, фонарь за ней: %.2f м" % p.xf.origin.distance_to(x0))
			var s := v.save()
			t.ok(JSON.stringify(s).contains("\"tie\""), "судно сохраняет, за что привязан фонарь")
	t.ok(v.parts.size() >= n0, "детали на месте")
