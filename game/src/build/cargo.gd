class_name Cargo
## Груз: палеты и тюки, в которые складывают вещи, и крепление чего угодно верёвкой к палубе.

const KG: Dictionary = {"pallet": 420.0, "bale": 130.0, "crate": 240.0, "trunk": 180.0, "keg": 160.0, "shotbox": 260.0, "powderkeg": 60.0, "bulk": 240.0}
const OPEN: Array[String] = ["pallet", "bulk"]  # груз лежит поверх, у остальных он внутри


static func is_cargo(id: String) -> bool:
	return KG.has(id)


## Настоящий вес вещи вместе с тем, что в ней.
static func weight(st: Dictionary) -> float:
	return Items.weight(st)


static func note(st: Dictionary) -> String:
	if Stock.has(st.id):
		return Stock.note(st)
	var a: Array = st.get("load", [])
	if a.is_empty():
		return Lang.t("пусто")
	var names: Array[String] = []
	for q: Dictionary in a.slice(-3):
		names.append(Lang.low(Items.title(q.id)) + (" ×%d" % int(q.n) if int(q.n) > 1 else ""))
	return Lang.t("%s%s, %d кг") % [", ".join(names), Lang.t(" и другое") if a.size() > 3 else "", int(weight(st))]


static func food(id: String) -> bool:
	return Items.get_def(id).get("c", "") == "food" or id in ["meat", "grain", "salt", "water"] or id.begins_with("fish")


const SOFT: Array[String] = ["hide", "leather", "wool", "cloth", "rag", "feather", "fiber", "resin"]


## Не к месту ли эта вещь в такой таре: в бочонок с едой ничего другого не кладут, а шкуры с провизией не держат и в ящике.
static func foul(st: Dictionary, id: String) -> bool:
	if not st.id in ["keg", "crate", "trunk", "bale"]:
		return false
	var mine := food(id)
	return (st.get("load", []) as Array).any(func(q: Dictionary) -> bool: return food(q.id) != mine and (st.id == "keg" or id in SOFT or q.id in SOFT))


const PLACES := 14  # разных вещей в тюке

## Во что убирают такую вещь: еду в бочонок, мягкое в тюк, остальное в ящики и сундуки.
static func box_for(id: String, i := 0) -> String:
	var d := Items.get_def(id)
	if d.get("c", "") == "food" or id in ["meat", "grain", "salt", "water", "resin"] or id.begins_with("fish"):
		return "keg"
	if id in ["cloth", "sailcloth", "rope", "fiber", "hide", "leather", "wool", "cotton", "flax", "thread", "rag", "feather"]:
		return "bale"
	return "trunk" if d.get("c", "") in ["tool", "gear", "wear"] or i % 3 == 2 else "crate"


static func size(id: String) -> Vector3:
	return Stock.SIZE[id] if Stock.has(id) else {"crate": Vector3(0.82, 0.62, 0.62), "trunk": Vector3(0.92, 0.66, 0.54), "keg": Vector3(0.62, 0.84, 0.62)}.get(id, Props.size(id) if Props.has(id) else Vector3.ONE)


static var SORTS: Array = Lang.deep([["Еду", ["food"]], ["Материалы", ["raw", "build"]], ["Инструмент и снаряжение", ["tool", "gear", "wear", "home", "machine"]]])


## Уложить стопку в груз. Возвращает, сколько не влезло.
static func pack(st: Dictionary, q: Dictionary) -> int:
	if not Stock.takes(st.id, q.id):
		return int(q.get("n", 1))
	var one := Items.weight({"id": q.id, "n": 1})
	var n := mini(int(q.get("n", 1)), int((KG[st.id] - weight(st)) / maxf(one, 0.01)))
	if Stock.KIND.has(st.id):
		n = mini(n, Stock.space(st))
	var left := int(q.get("n", 1)) - maxi(n, 0)
	if n <= 0:
		return left
	var load: Array = st.get("load", [])
	st.load = load
	if q.size() == 2:
		for o: Dictionary in load:
			if o.id == q.id and o.size() == 2:
				o.n = int(o.n) + n
				return left
	if load.size() >= PLACES:
		return int(q.get("n", 1))
	var c := q.duplicate(true)
	c.n = n
	load.append(c)
	return left


## Кнопки вместилища, одинаковые для лежащего груза, привязанного к палубе и запаса отряда: положить то, что в руке, открыть,
## взвалить целиком, забрать всё. lift делает своё, когда груз подняли на плечо.
static func keep_acts(a: Acts, k: Keep, id: String, lift := Callable()) -> void:
	var bag := G.player.bag
	var held := bag.hand()
	if not held.is_empty() and k.refuse(held) == "" and held.id != "rope" and Items.get_def(held.id).get("c", "") != "tool":
		a.list.append(Acts.act(Lang.t("Положить: %s") % Lang.low(Items.title(held.id)), held.id, "put", 0.4, func() -> void:
			var h := bag.hand()
			if h.is_empty() or k.refuse(h) != "":
				return
			var left := k.put(h.duplicate(true))
			if left <= 0:
				bag.slots[bag.sel] = {}
			else:
				h.n = left
				G.say(Lang.t("Больше не влезает"), "bad")
			bag.touch()
			G.snd.at("place_wood", k.at(), -3.0), true))
		if Items.get_def(held.id).get("c", "") == "gear":
			Rank.low(a.list[-1])  # ведро и факел в ящик не просятся
	a.list.append(Acts.act(Lang.t("Открыть"), "chest", "take", 0.3, func() -> void:
		G.snd.at("chest", k.at(), -4.0)
		G.hud.open("chest", k)))
	if lift.is_valid() and not id in OPEN:
		# Тяжёлое не взваливают: бочонок выкатывают, остальное тянут на верёвке.
		var big := bag.weight() + k.weight() > Bag.LIMIT
		a.list.append(Acts.act(Lang.t("Унести чужое") if k.foreign() else Lang.t("Взвалить") if not big else Lang.t("Катить") if Haul.rolls(id) else Lang.t("Тащить волоком"), id if not big or Haul.rolls(id) else "rope", "take", 0.7, func() -> void: lift.call()))
		if k.foreign():
			Rank.small(a.list[-1])
	if not k.list().is_empty():
		a.list.append(Acts.act(Lang.t("Забрать всё") if not k.foreign() else Lang.t("Стащить всё"), "@hand", "take", 0.8, func() -> void:
			var some := false
			var i := 0
			while i < k.list().size():
				var c: Dictionary = k.list()[i]
				var one := Items.weight(c) / maxf(float(c.get("n", 1)), 1.0)
				var n := mini(int(c.get("n", 1)), mini(bag.room_for(c), int(maxf(0.0, Bag.LIMIT - bag.weight()) / maxf(one, 0.001))))
				if n < int(c.get("n", 1)):
					i += 1
				if n > 0:
					some = true
					bag.gain(k.take(i if n >= int(c.get("n", 1)) else i - 1, n), k.at())
			if i > 0:
				G.say(Lang.t("Рюкзак полон, остальное осталось на месте"), "ok" if some else "bad")
			G.snd.at("chest", k.at(), -4.0)))
		if k.foreign():
			Rank.small(a.list[-1])


static func options(a: Acts, b: LooseItem) -> void:
	var st := b.st
	var id := a.hand_id()
	var bag := G.player.bag
	a.label = "%s\n%s" % [Ration.title(st), note(st)]
	var after := func() -> void:
		if is_instance_valid(b):
			b.wake()
			dress(b)
	keep_acts(a, Keep.Load.new(st, b.global_position, after), st.id, Callable() if Haul.heavy(st) or b.towed else func() -> bool:
		if not is_instance_valid(b) or b.is_queued_for_deletion():
			return false
		Ration.share(st, Tare.under(b))
		if not a.shoulder(st):
			return false
		b.queue_free()
		return true)
	Haul.acts(a, b)
	Ration.owner_acts(a, st, b.global_position, after)


## Показать груз: каждая вещь своей моделью, рядами.
static func dress(b: LooseItem) -> void:
	b.refresh_mass()
	show(b.st, b, b.size().y * 0.5)


static func show(st: Dictionary, parent: Node3D, top: float) -> void:
	var old := parent.get_node_or_null("Load")
	if old:
		parent.remove_child(old)
		old.queue_free()
	var a: Array = st.get("load", [])
	if a.is_empty() or not st.id in OPEN:
		return
	var n := Node3D.new()
	n.name = "Load"
	parent.add_child(n)
	var per := 3 if a.size() > 2 else maxi(1, a.size())
	for i in a.size():
		var q: Dictionary = a[i]
		var m := G.item_model({"id": q.id, "n": 1}, n)
		if m.mesh == null:
			continue
		var box := m.mesh.get_aabb()
		var full := box.size * m.scale
		# Длинное кладём вдоль, крупное ужимаем до ячейки.
		var cell := Vector3(1.34, 0.42, 0.98) if per == 1 else Vector3(1.34 if full.x > 0.8 else 0.44, 0.36, 0.32 if full.x > 0.8 else 0.44)
		var k := minf(1.0, minf(cell.x / maxf(full.x, 0.01), minf(cell.y / maxf(full.y, 0.01), cell.z / maxf(full.z, 0.01))))
		m.scale *= k
		var long := full.x * k > 0.8
		var row := i / 3
		var at := Vector3(0.0 if long or per == 1 else (i % 3 - 1) * 0.46, top + row * 0.34 + full.y * k * 0.5, (i % 3 - 1) * 0.33 if long and per > 1 else 0.0)
		m.position = at - (box.position + box.size * 0.5) * m.scale


# --- крепление верёвкой


## На чём стоит вещь: судно или постройка под ней.
static func floor_of(b: LooseItem) -> Dictionary:
	var c := b.global_position
	var h := G.ray(c, c - Vector3(0, b.size().length() * 0.5 + 0.3, 0), G.LAYER_BUILD | G.LAYER_VEHICLE, [b.get_rid()])
	return {} if h.is_empty() else {"at": h.position, "host": h.collider}


static func lash(b: LooseItem) -> void:
	var f := floor_of(b)
	if f.is_empty():
		G.say(Lang.t("Привязать можно к палубе или полу"), "bad")
		return
	var need := maxi(1, ceili(weight(b.st) / 90.0))
	if not G.player.bag.spend("rope", need):
		G.say(Lang.t("Нужно верёвок: %d") % need, "bad")
		return
	var data := {"st": b.st.duplicate(true), "ropes": need}
	var xf := b.global_transform.orthonormalized()
	if f.host is Vehicle:
		(f.host as Vehicle).attach("lashed", xf, b.size(), data)
	else:
		G.build.add("lashed", xf, b.size(), data, true)
	G.snd.at("place_wood2", xf.origin)
	b.queue_free()


static func untie(q: Build.Piece) -> LooseItem:
	var st: Dictionary = q.data.st
	Ration.share(st, q.v)
	if int(q.data.get("ropes", 1)) > 0 and not q.data.has("made") and not q.data.has("camp"):  # чем вязал отряд, то у отряда и осталось
		G.player.bag.gain({"id": "rope", "n": int(q.data.get("ropes", 1))}, q.xf.origin)
	if q.v:
		q.v.detach(q)
	else:
		G.build.lifting = true
		G.build.remove(q.id)
		G.build.lifting = false
	var b := G.loose.spawn(st, q.xf.translated(Vector3(0, 0.03, 0)), q.v.linear_velocity if q.v else Vector3.ZERO)
	if b:
		b.wake()
	return b


## Вид привязанной вещи: она сама и две петли каната поверх.
static func lashed_view(p: Build.Piece, parent: Node3D) -> void:
	var st: Dictionary = p.data.st
	if Stock.has(st.id):
		Stock.view(p, parent)
		return
	if st.id == Burden.ID:
		Burden.show(st.get("load", []), parent, Burden.room_of(p), -p.size.y * 0.5)
		if not p.data.has("floor"):
			_ropes(p, p.size * 0.5, parent)
		return
	if int(p.data.get("ropes", 1)) == 0 and not p.data.has("camp_box") and not st.id in OPEN:
		Lay.show_heap(st, parent)
		return
	var m := G.item_model(st, parent)
	if m.mesh and not str(Items.get_def(st.id).m).begins_with("p_"):
		var a := m.mesh.get_aabb()
		m.position = -(a.position + a.size * 0.5) * m.scale
	if st.has("sail"):
		Refit.furl(st, parent)
	var h := p.size * 0.5
	if st.id in OPEN and st.has("load"):
		show(st, parent, h.y)
		h.y += 0.40
	if int(p.data.get("ropes", 1)) == 0:
		return  # просто стоит: на земле, в лагере, в штабеле
	_ropes(p, h, parent)


## Два витка каната поверх груза.
static func _ropes(p: Build.Piece, h: Vector3, parent: Node3D) -> void:
	var s := Shaped.Soup.new()
	for x: float in [-h.x * 0.5, h.x * 0.5]:
		var q := [Vector3(x * 1.35, -p.size.y * 0.5, -h.z - 0.22), Vector3(x, h.y + 0.02, -h.z * 0.8), Vector3(x, h.y + 0.02, h.z * 0.8), Vector3(x * 1.35, -p.size.y * 0.5, h.z + 0.22)]
		for i in 3:
			Props.bar(s, q[i], q[i + 1], 0.02, 0.02, Shaped.ROPE)
	var n := MeshInstance3D.new()
	n.mesh = Shaped.to_mesh(s)
	n.material_override = G.mat("solid")
	Shade.cast(n, true)
	parent.add_child(n)


const SPOTS: Array[Vector3] = [Vector3(0, 0.12, 0.42), Vector3(0, 0.12, -0.50), Vector3(0, 0.12, 1.34), Vector3(0, 0.12, -1.38), Vector3(0, 0.50, 0.42)]
## То же, когда в шлюпке сидят: гребцы на первой банке, старший на третьей, и под ноги им груз не кладут. Последнее - если мест нет.
const MANNED: Array[Vector3] = [Vector3(0, 0.12, 0.46), Vector3(0, 0.12, -1.42), Vector3(0, 0.12, 1.56), Vector3(0, 0.50, 0.46), Vector3(0, 0.12, -0.48)]
const RAFT: Array[Vector3] = [Vector3(0, 0.12, 0.62), Vector3(0, 0.12, 0.0), Vector3(0, 0.50, 0.62), Vector3(0, 0.50, 0.0)]  # между гребцами и рулевым


## Груз в лодке: тара между банками, сверху два витка каната к бортам. Так возят все - команда, отряд и жители.
static func tied(parent: Node3D, load: Array, n: int, spots: Array = SPOTS) -> void:
	var u := Shaped.Soup.new()
	n = mini(n, spots.size())
	for i in n:
		var id := str(load[i % load.size()][0])
		id = id if id == "cannon" else box_for(id, i)
		var m := G.item_model({"id": id, "n": 1}, parent)
		if m.mesh == null:
			continue
		var a := m.mesh.get_aabb()
		var k := 0.6
		m.scale = Vector3.ONE * k
		var at: Vector3 = spots[i]
		m.position = at - (a.position + a.size * Vector3(0.5, 0.0, 0.5)) * k
		if at.y < 0.3:
			var above := spots.slice(0, n).any(func(p: Vector3) -> bool: return p.y > 0.3 and absf(p.z - at.z) < 0.1)
			var h := at.y + a.size.y * k + (0.38 if above else 0.0) + 0.015
			var w := a.size.x * k * 0.5 + 0.02
			for z: float in [-0.11, 0.11]:
				var q := [Vector3(-0.66, 0.36, at.z + z * 1.6), Vector3(-w, h, at.z + z), Vector3(w, h, at.z + z), Vector3(0.66, 0.36, at.z + z * 1.6)]
				for j in 3:
					Props.bar(u, q[j], q[j + 1], 0.013, 0.013, Shaped.ROPE)
	var r := MeshInstance3D.new()
	r.mesh = Shaped.to_mesh(u)
	r.material_override = G.mat("solid")
	Shade.cast(r, false)
	parent.add_child(r)
