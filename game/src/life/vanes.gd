class_name Vanes
## Что на общественных постройках движется само: крылья мельницы по ветру, водяное колесо от реки, стрелки часов по игровому времени.
## Одна сетка и один узел на вертушку; дом при этом может быть и моделью, и разложенным на детали.

const HANDS := 70.0  # дальше стрелок не разобрать

static var _mesh := {}


## Чего не хватает - поставить, у снесённого - убрать. Зовёт Quarter раз в обход.
static func tend(t: Quarter.Town, me: Vector3) -> void:
	var lots: Array = t.v.get("lots", [])
	for i in lots.size():
		var l: Array = lots[i]
		if not Publics.is_key(l[4]):
			continue
		var on := Ruins.stage(l[4]) < 0 and (int(l[6]) == 1 and Quarter._mesh.has(l[4]) or int(l[6]) == 2 and _whole(l))
		if on and not t.vanes.has(i):
			var list := []
			for q: Dictionary in Publics.vanes(l[4]):
				if not _made(q.what, q.r):
					list.clear()
					break
				list.append(q)
			for q: Dictionary in list:
				_hang(t, i, q, Quarter.xf(l) * (q.at as Transform3D))
			if list.is_empty() and Publics.vanes(l[4]).is_empty():
				t.vanes[i] = []
		elif not on and t.vanes.has(i):
			for q: Dictionary in t.vanes[i]:
				(q.node as Node).queue_free()
			t.vanes.erase(i)
		for q: Dictionary in t.vanes.get(i, []):
			if q.what in ["hour", "minute"]:
				(q.node as Node3D).visible = me.distance_to((q.at as Transform3D).origin) < HANDS
				(q.node as Node3D).transform = q.at * Transform3D(Basis(Vector3.BACK, _hour(q.what)), Vector3(0, 0, 0.0 if q.what == "hour" else -0.02))


## Стоит ли ещё вал: дом тронули, и крылья держатся, пока цел он.
static func _whole(l: Array) -> bool:
	var f := Quarter.xf(l)
	for q: Dictionary in Publics.vanes(l[4]):
		if q.what == "clock":
			continue
		var o := f * (q.at as Transform3D).origin
		for id: int in G.build.structure.near(o, 2.0):
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.data.has("hub"):
				return true
	return false


## Циферблат смотрит в -z: для того, кто глядит с улицы, по часовой стрелке - это в плюс вокруг z.
static func _hour(what: String) -> float:
	var h := G.sky.hour()
	return TAU * fposmod(h, 12.0) / 12.0 if what == "hour" else TAU * fposmod(h, 1.0)


static func _made(what: String, r: float) -> bool:
	for q: Array in _parts(what, r):
		if _mesh.has(q[0]):
			continue
		if not Quarter._ready_for(q[1]):
			return false
		_mesh[q[0]] = Quarter._painted(Quarter.bake(q[1], false, Vector2.ZERO, false, true))
	return true


## Из чего вертушка: [[имя сетки, детали]].
static func _parts(what: String, r: float) -> Array:
	match what:
		"sails":
			return [["sails%.2f" % r, Publics.sails(r)]]
		"wheel":
			return [["wheel%.2f" % r, Publics.wheel(r)]]
	return [["hour%.2f" % r, Publics.hand(r * 0.52, 0.09)], ["minute%.2f" % r, Publics.hand(r * 0.78, 0.06)]]


static func _hang(t: Quarter.Town, i: int, q: Dictionary, at: Transform3D) -> void:
	for p: Array in _parts(q.what, q.r):
		var n := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _mesh[p[0]]
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		n.multimesh = mm
		n.material_override = Quarter._coat(mm.mesh)
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.transform = at
		t.node.add_child(n)
		(t.vanes.get_or_add(i, []) as Array).append({"node": n, "what": (p[0] as String).rstrip("0123456789."), "at": at, "r": q.r, "a": float(i) * 1.3, "w": 0.0})


## Каждый кадр: крутим только то, что рядом с игроком видно.
static func spin(t: Quarter.Town, dt: float) -> void:
	for i: int in t.vanes:
		for q: Dictionary in t.vanes[i]:
			if q.what == "sails":
				# В бурю парусину снимают и крылья ставят на тормоз.
				q.w = move_toward(q.w, 0.0 if G.sky.wind > 1.5 else clampf(G.sky.wind * 1.7, 0.0, 1.6), dt * 0.15)
				q.a = fposmod(float(q.a) + float(q.w) * dt, TAU)
				(q.node as Node3D).transform = (q.at as Transform3D) * Transform3D(Basis(Vector3.BACK, q.a), Vector3.ZERO)
			elif q.what == "wheel":
				q.w = move_toward(q.w, 0.75 if _wet(q) else 0.0, dt * 0.2)
				q.a = fposmod(float(q.a) + float(q.w) * dt, TAU)
				(q.node as Node3D).transform = (q.at as Transform3D) * Transform3D(Basis(Vector3.RIGHT, q.a), Vector3.ZERO)


## Достаёт ли нижняя лопасть до воды: обмелело или осушили - колесо встаёт. Спрашиваем раз в пару секунд.
static func _wet(q: Dictionary) -> bool:
	if Engine.get_process_frames() % 120 == 0 or not q.has("wet"):
		var o := (q.at as Transform3D).origin
		q.wet = G.world.water_level(o.x, o.z) > o.y - float(q.r) + 0.05 and not G.water.is_sea(o)
	return q.wet
