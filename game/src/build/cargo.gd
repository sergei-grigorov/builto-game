class_name Cargo
## Груз: палеты и тюки, в которые складывают вещи, и крепление чего угодно верёвкой к палубе.

const KG: Dictionary = {"pallet": 420.0, "bale": 130.0, "crate": 240.0, "trunk": 180.0, "keg": 160.0}
const OPEN: Array[String] = ["pallet"]  # груз лежит поверх, у остальных он внутри


static func is_cargo(id: String) -> bool:
	return KG.has(id)


## Настоящий вес вещи вместе с тем, что в ней.
static func weight(st: Dictionary) -> float:
	var w := Items.weight(st)
	for q: Dictionary in st.get("load", []):
		w += Items.weight(q)
	return w


static func note(st: Dictionary) -> String:
	var a: Array = st.get("load", [])
	if a.is_empty():
		return Lang.t("пусто")
	var names: Array[String] = []
	for q: Dictionary in a.slice(-3):
		names.append(Lang.low(Items.title(q.id)) + (" ×%d" % int(q.n) if int(q.n) > 1 else ""))
	return Lang.t("%s%s, %d кг") % [", ".join(names), Lang.t(" и другое") if a.size() > 3 else "", int(weight(st))]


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
	return {"crate": Vector3(0.82, 0.62, 0.62), "trunk": Vector3(0.92, 0.66, 0.54), "keg": Vector3(0.62, 0.84, 0.62)}.get(id, Props.size(id) if Props.has(id) else Vector3.ONE)


static var SORTS: Array = Lang.deep([["Еду", ["food"]], ["Материалы", ["raw", "build"]], ["Инструмент и снаряжение", ["tool", "gear", "wear", "home", "machine"]]])


## Уложить стопку в груз. Возвращает, сколько не влезло.
static func pack(st: Dictionary, q: Dictionary) -> int:
	var one := Items.weight({"id": q.id, "n": 1})
	var n := mini(int(q.get("n", 1)), int((KG[st.id] - weight(st)) / maxf(one, 0.01)))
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


## Сложить из рюкзака всё этого рода. Пояс с инструментом в руках не трогаем.
static func fill(st: Dictionary, sorts: Array) -> int:
	var b := G.player.bag
	var done := 0
	for i in range(Bag.BELT, Bag.SIZE):
		var q := b.slots[i]
		if q.is_empty() or not Items.get_def(q.id).c in sorts or is_cargo(q.id):
			continue
		var left := pack(st, q)
		done += int(q.get("n", 1)) - left
		if left <= 0:
			b.slots[i] = {}
		else:
			q.n = left
	b.touch()
	return done


## Кнопки груза: одинаковы для лежащего, привязанного и висящего на гаке.
static func pack_acts(a: Acts, st: Dictionary, at: Vector3, after: Callable) -> void:
	var bag := G.player.bag
	for q: Array in SORTS:
		var any := false
		for i in range(Bag.BELT, Bag.SIZE):
			var c := bag.slots[i]
			any = any or not c.is_empty() and Items.get_def(c.id).c in q[1] and not is_cargo(c.id)
		if any:
			a.list.append(Acts.act(Lang.t("Уложить: %s") % Lang.low(q[0]), st.id, "put", 0.8, func() -> void:
				var n := fill(st, q[1])
				G.say(Lang.t("Уложено: %d. %s") % [n, Lang.up(note(st))] if n > 0 else Lang.t("Больше не влезает: предел %d кг") % int(KG[st.id]), "ok" if n > 0 else "bad")
				G.snd.at("place_wood2", at, -5.0)
				after.call()))
	if not (st.get("load", []) as Array).is_empty():
		a.list.append(Acts.act(Lang.t("Забрать всё"), "@hand", "take", 0.8, func() -> void:
			var load: Array = st.load
			while not load.is_empty():
				var c: Dictionary = load[-1]
				var one := Items.weight({"id": c.id, "n": 1})
				var n := mini(int(c.get("n", 1)), mini(bag.room_for(c), int((Bag.LIMIT - bag.weight()) / maxf(one, 0.01))))
				if n <= 0:
					G.say(Lang.t("Рюкзак полон, остальное осталось в грузе"))
					break
				var g := c.duplicate(true)
				g.n = n
				bag.gain(g, at)
				c.n = int(c.get("n", 1)) - n
				if int(c.n) <= 0:
					load.pop_back()
			after.call()))


static func options(a: Acts, b: LooseItem) -> void:
	var st := b.st
	var id := a.hand_id()
	var bag := G.player.bag
	a.label = "%s: %s" % [Items.title(st.id), note(st)]
	var load: Array = st.get("load", [])
	if id != "" and id != "rope" and not is_cargo(id) and id != "boulder":
		a.list.append(Acts.act(Lang.t("Погрузить"), id, "put", 0.4, func() -> void:
			var h := bag.hand()
			var left := pack(st, h)
			if left == int(h.get("n", 1)):
				G.say(Lang.t("Не влезает: предел %d кг и %d видов вещей") % [int(KG[st.id]), PLACES], "bad")
				return
			if left <= 0:
				bag.slots[bag.sel] = {}
			else:
				h.n = left
			bag.touch()
			G.snd.at("place_wood", b.global_position, -3.0)
			b.wake()
			dress(b), true))
	if not load.is_empty():
		a.list.append(Acts.act(Lang.t("Выгрузить"), str(load[-1].id), "take", 0.4, func() -> void:
			var q: Dictionary = (st.load as Array).pop_back()
			bag.gain(q, b.global_position + Vector3(0, 0.6, 0))
			b.wake()
			dress(b), true))
	pack_acts(a, st, b.global_position, func() -> void:
		b.wake()
		dress(b))
	if load.is_empty() and id == "":
		a.list.append(Acts.act(Lang.t("Поднять"), "@hand", "take", 0.5, func() -> void: a._take(b)))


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
	if int(q.data.get("ropes", 1)) > 0:
		G.player.bag.gain({"id": "rope", "n": int(q.data.get("ropes", 1))}, q.xf.origin)
	if q.v:
		q.v.detach(q)
	else:
		G.build.lifting = true
		G.build.remove(q.id)
		G.build.lifting = false
	var b := G.loose.spawn(st, q.xf.translated(Vector3(0, 0.03, 0)), q.v.linear_velocity if q.v else Vector3.ZERO)
	b.wake()
	return b


## Вид привязанной вещи: она сама и две петли каната поверх.
static func lashed_view(p: Build.Piece, parent: Node3D) -> void:
	var st: Dictionary = p.data.st
	if int(p.data.get("ropes", 1)) == 0 and not p.data.has("camp_box") and not st.id in OPEN:
		Lay.show_heap(st, parent)
		return
	var m := G.item_model(st, parent)
	if m.mesh and not str(Items.get_def(st.id).m).begins_with("p_"):
		var a := m.mesh.get_aabb()
		m.position = -(a.position + a.size * 0.5) * m.scale
	var h := p.size * 0.5
	if st.id in OPEN and st.has("load"):
		show(st, parent, h.y)
		h.y += 0.40
	if int(p.data.get("ropes", 1)) == 0 and not p.data.has("camp_box"):
		return  # просто лежит в штабеле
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


## Груз в лодке: тара между банками, сверху два витка каната к бортам. Так возят все - команда, отряд и жители.
static func tied(parent: Node3D, load: Array, n: int) -> void:
	var u := Shaped.Soup.new()
	for i in n:
		var id := box_for(str(load[i % load.size()][0]), i)
		var m := G.item_model({"id": id, "n": 1}, parent)
		if m.mesh == null:
			continue
		var a := m.mesh.get_aabb()
		var k := 0.6
		m.scale = Vector3.ONE * k
		var at: Vector3 = [Vector3(0, 0.12, 0.42), Vector3(0, 0.12, -0.50), Vector3(0, 0.12, 1.34), Vector3(0, 0.12, -1.38), Vector3(0, 0.50, 0.42)][i]
		m.position = at - (a.position + a.size * Vector3(0.5, 0.0, 0.5)) * k
		if i < 4:
			var h := at.y + a.size.y * k + (0.38 if i == 0 and n > 4 else 0.0) + 0.015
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
