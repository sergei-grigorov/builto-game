class_name Cargo
## Груз: палеты и тюки, в которые складывают вещи, и крепление чего угодно верёвкой к палубе.

const KG: Dictionary = {"pallet": 420.0, "bale": 130.0}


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
		return "пусто"
	var names: Array[String] = []
	for q: Dictionary in a.slice(-3):
		names.append(Items.title(q.id).to_lower() + (" ×%d" % int(q.n) if int(q.n) > 1 else ""))
	return "%s%s, %d кг" % [", ".join(names), " и другое" if a.size() > 3 else "", int(weight(st))]


static func options(a: Acts, b: LooseItem) -> void:
	var st := b.st
	var id := a.hand_id()
	var bag := G.player.bag
	a.label = "%s: %s" % [Items.title(st.id), note(st)]
	var load: Array = st.get("load", [])
	if id != "" and id != "rope" and not is_cargo(id) and id != "boulder":
		a.list.append(Acts.act("Погрузить", id, "put", 0.4, func() -> void:
			var h := bag.hand()
			var all: Array = st.get("load", [])
			if weight(st) + Items.weight(h) > KG[st.id]:
				G.say("Больше %d кг сюда не положить" % int(KG[st.id]), "bad")
				return
			if all.size() >= 9:
				G.say("Места больше нет", "bad")
				return
			all.append(h.duplicate(true))
			st.load = all
			bag.slots[bag.sel] = {}
			bag.touch()
			G.snd.at("place_wood", b.global_position, -3.0)
			b.wake()
			dress(b), true))
	if not load.is_empty():
		a.list.append(Acts.act("Выгрузить", str(load[-1].id), "take", 0.4, func() -> void:
			var q: Dictionary = (st.load as Array).pop_back()
			bag.gain(q, b.global_position + Vector3(0, 0.6, 0))
			b.wake()
			dress(b), true))
	elif id == "":
		a.list.append(Acts.act("Поднять", "@hand", "take", 0.5, func() -> void: a._take(b)))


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
	if a.is_empty() or st.id == "bale":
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
		G.say("Привязать можно к палубе или полу", "bad")
		return
	var need := maxi(1, ceili(weight(b.st) / 90.0))
	if not G.player.bag.spend("rope", need):
		G.say("Нужно верёвок: %d" % need, "bad")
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
	var m := G.item_model(st, parent)
	if m.mesh and not str(Items.get_def(st.id).m).begins_with("p_"):
		var a := m.mesh.get_aabb()
		m.position = -(a.position + a.size * 0.5) * m.scale
	var h := p.size * 0.5
	if st.has("load"):
		show(st, parent, h.y)
		h.y += 0.40
	var s := Shaped.Soup.new()
	for x: float in [-h.x * 0.5, h.x * 0.5]:
		var q := [Vector3(x * 1.35, -h.y if not st.has("load") else -p.size.y * 0.5, -h.z - 0.22), Vector3(x, h.y + 0.02, -h.z * 0.8), Vector3(x, h.y + 0.02, h.z * 0.8), Vector3(x * 1.35, -p.size.y * 0.5, h.z + 0.22)]
		for i in 3:
			Props.bar(s, q[i], q[i + 1], 0.02, 0.02, Shaped.ROPE)
	var n := MeshInstance3D.new()
	n.mesh = Shaped.to_mesh(s)
	n.material_override = G.mat("solid")
	Shade.cast(n, true)
	parent.add_child(n)
