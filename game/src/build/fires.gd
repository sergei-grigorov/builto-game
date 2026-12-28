class_name Fires
extends Node3D
## Все огни мира, пожары и молнии.

var list: Array[Fire] = []
var burning: Dictionary = {}  # id детали -> {t, node}
var _tick := 0.0
## Горит не только постройка: детали судов, деревья, кусты и вещи на земле. Ключ - сама деталь, вещь или номер растения.
var wild: Dictionary = {}  # ключ -> {t, node, kind, ref, p}
const WILD := 26
const SOAK := 45.0  # столько секунд облитое не займётся снова
var _wet: Dictionary = {}  # облитые детали -> до каких пор
var _age := 0.0
var _soot := 0


## Огни на этом судне.
func aboard(v: Vehicle) -> Array[Fire]:
	var out: Array[Fire] = []
	for f in list:
		if f.host == v:
			out.append(f)
	return out


## Огни, стоящие на этих деталях постройки.
func standing(ids: Array[int]) -> Array[Fire]:
	var out: Array[Fire] = []
	for f in list:
		if f.host or f.folk or not f.hole.is_empty():
			continue
		var h := G.ray(f.global_position + Vector3(0, 0.1, 0), f.global_position - Vector3(0, 0.25, 0), G.LAYER_BUILD | G.LAYER_TERRAIN, [f.get_rid()])
		var q: Build.Piece = G.build.piece_at(h.collider, h.shape) if not h.is_empty() else null
		if q and ids.has(q.id):
			out.append(f)
	return out


func make(p: Vector3, kind: String, yaw := 0.0) -> Fire:
	var f := Fire.new()
	f.kind = kind
	add_child(f)
	f.global_position = p
	f.rotation.y = yaw
	f.rebuild()
	list.append(f)
	return f


func drop(f: Fire) -> void:
	list.erase(f)
	f.queue_free()


func near_lit(p: Vector3, r: float) -> Fire:
	var best: Fire = null
	var bd := r
	for f in list:
		if f.lit and f.global_position.distance_to(p) < bd:
			bd = f.global_position.distance_to(p)
			best = f
	return best


## Тепло от огней рядом, градусы.
func warmth(p: Vector3) -> float:
	var t := 0.0
	for f in list:
		if f.lit:
			t += clampf(1.0 - f.global_position.distance_to(p) / 6.5, 0.0, 1.0) * (f.temp / 620.0) * 26.0 * float(Oven.of(f.kind).get("warm", 1.0))
	return minf(t, 38.0)


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"огни", since)


func _each_frame(dt: float) -> void:
	_age += dt
	_tick -= dt
	if _tick > 0.0:
		# Секунду всех очагов проживаем по нескольку за кадр: в пожар их четыре десятка, и рушили они опоры все разом.
		var until := Time.get_ticks_usec() + G.us(4000)
		while not _due.is_empty():
			_smoulder(_due.pop_back())
			if Time.get_ticks_usec() > until:
				break
		return
	while not _due.is_empty():
		_smoulder(_due.pop_back())  # не успели за секунду - кадры длинные
	_tick = 1.0
	_soot -= 1
	_black = _soot <= 0
	var hot: Array[Vector3] = []
	for id: int in burning:
		hot.append((burning[id].node as Node3D).global_position)
	if not hot.is_empty() or not Plume.all.is_empty():
		Plume.tick(hot, 1.0)
	_due = burning.keys()
	if _soot <= 0:
		_soot = 3  # чернеют разом, раз в три секунды: стену каждый раз собирают заново
	for key: Variant in wild.keys():
		_wild_step(key)


var _due: Array = []  # чью секунду ещё не прожили
var _black := false


func _smoulder(id: int) -> void:
	for once in 1:
		if not burning.has(id):
			continue  # прогорела опора, и эта деталь рухнула вместе с ней
		var q: Dictionary = burning[id]
		var p: Build.Piece = G.build.parts.get(id)
		if p == null:
			part_gone(id)
			continue
		if G.sky.rain > 0.3 and _open_sky(p.xf.origin):
			q.t += 4.0
			if G.rng.randf() < 0.3:
				part_gone(id)
				continue
		q.t -= 1.0
		if _black and q.t < q.all * 0.75:
			Paint.scorch(p)
		if G.rng.randf() < 0.05:
			for nb in G.build.structure.neighbors(id):
				var np: Build.Piece = G.build.parts.get(nb)
				if np and Items.STUFF[np.stuff].burn and G.rng.randf() < 0.4:
					ignite_part(np, "от соседа")
			if G.rng.randf() < 0.25:
				_around(p.xf.origin, 1.6)
		if q.t <= 0.0:
			if G.player.active and int(q.get("wait", 0)) < 6 and G.build.unroll_over(id):
				q.wait = int(q.get("wait", 0)) + 1  # бывает, что листу лечь досками не на что: вечно не ждём
				continue  # догорит через секунду, когда настил над ней разойдётся на доски
			G.build.spill(p)
			G.build.remove(id, true)
			Fx.dust(p.xf.origin, 0.9, Color("4a4644"))


static func burns(id: String) -> bool:
	var d := Items.get_def(id)
	return d.has("fuel") or d.has("tinder") or d.has("part") and Items.STUFF[d.part.stuff].burn or id in ["pallet", "bale", "cloth", "rope", "sailcloth", "stick"]


func _flame(parent: Node3D, at: Array, k: float) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	for p: Vector3 in at:
		var f := G.model("flame", n, false)
		f.position = p
		f.scale = Vector3.ONE * k
	if wild.size() < 4:
		Glow.make(n, Color(1.0, 0.68, 0.40), 8.0, 2.4)
	return n


func ignite_vehicle(p: Build.Piece, v: Vehicle) -> void:
	if p == null or wild.has(p) or not Items.STUFF[p.stuff].burn or wild.size() >= WILD:
		return
	var at: Vector3 = v.global_transform * p.xf.origin
	if G.water.level(at) > at.y + 0.1 and not v.keeps_dry(at):
		return
	var pts := []
	var k := clampi(int(p.size.x / 0.9), 1, 3)
	for i in k:
		pts.append(p.xf * Vector3(((i + 0.5) / k - 0.5) * p.size.x, p.size.y * 0.3, 0))
	wild[p] = {"t": clampf(Shaped.volume(p.size, p.data) * 160.0 if Shaped.of(p.data) else p.size.x * p.size.y * p.size.z * 160.0, 16.0, 55.0), "node": _flame(v, pts, 1.2), "kind": "v", "ref": v}
	G.snd.at("ignite", at)
	if G.player.deck == v or G.player.vehicle == v:
		G.say(Lang.t("Судно горит! Заливай водой"), "bad")


func ignite_plant(it: Dictionary) -> void:
	var d: Dictionary = FloraDefs.LIST[it.k]
	if wild.has(it.id) or wild.size() >= WILD or G.sky.rain > 0.3 or d.t not in ["tree", "bush", "berry"]:
		return
	var p: Vector3 = it.p
	var s: float = it.get("s", 1.0)
	var pts := []
	if d.t == "tree":
		var h := float(d.h) * s
		pts = [Vector3(0.3, 0.3, 0), Vector3(-0.2, h * 0.5, 0.2), Vector3(0.7, h + 0.3, 0.3), Vector3(-0.6, h + 0.9, -0.4), Vector3(0.1, h + 1.6, 0.1)]
	else:
		pts = [Vector3(0.1, 0.1, 0), Vector3(-0.2, 0.3, 0.2)]
	var n := _flame(self, pts, 2.4 if d.t == "tree" else 1.4)
	n.global_position = p
	wild[it.id] = {"t": 26.0 if d.t == "tree" else 9.0, "node": n, "kind": "plant", "ref": it, "p": p}
	G.snd.at("ignite", p)


func ignite_loose(b: LooseItem) -> void:
	if wild.has(b) or wild.size() >= WILD or not burns(b.st.id):
		return
	var k := clampi(int(b.size().x / 0.9), 1, 3)
	var pts := []
	for i in k:
		pts.append(Vector3(((i + 0.5) / k - 0.5) * b.size().x, 0, 0))
	wild[b] = {"t": clampf(Items.weight(b.st) * 1.4, 6.0, 40.0), "node": _flame(b, pts, 1.0), "kind": "loose", "ref": b}
	G.snd.at("ignite", b.global_position)


func _wild_out(key: Variant) -> void:
	var q: Dictionary = wild[key]
	wild.erase(key)
	if is_instance_valid(q.node):
		q.node.queue_free()


## Секунда жизни одного очага: гаснет в дожде и воде, перекидывается на соседей, догорает.
func _wild_step(key: Variant) -> void:
	var q: Dictionary = wild[key]
	if not is_instance_valid(q.ref) and q.kind != "plant" or q.kind != "plant" and (q.ref as Node).is_queued_for_deletion() or not is_instance_valid(q.node):
		wild.erase(key)
		return
	q.t -= 1.0
	var rng := G.rng
	match str(q.kind):
		"v":
			var v: Vehicle = q.ref
			var p: Build.Piece = key
			if not p in v.parts:
				_wild_out(key)
				return
			var at: Vector3 = v.global_transform * p.xf.origin
			if G.water.level(at) > at.y and not v.keeps_dry(at) or G.sky.rain > 0.3 and rng.randf() < 0.25:
				_wild_out(key)
				G.snd.at("hiss", at)
				return
			if rng.randf() < 0.16:
				# Огонь лезет вверх и по ветру, поэтому паруса занимаются быстро.
				var near: Array[Build.Piece] = []
				for o in v.parts:
					if o != p and not wild.has(o) and not Rig.soft(o) and o.xf.origin.distance_to(p.xf.origin + Vector3(0, 0.3, 0)) < 1.3 + o.size.x * 0.2:
						near.append(o)
				if not near.is_empty():
					ignite_vehicle(near[rng.randi() % near.size()], v)
				for s in v.rig.spars + v.rig.lines:
					if s.data.has("sail") and s.xf.origin.distance_to(p.xf.origin) < 4.0 and rng.randf() < 0.5:
						s.data.erase("sail")
						v.rig.dirty = true
						Fx.burst(at + Vector3(0, 2, 0), Color("ffb347"), 26, 3.0, 0.09)
						G.snd.at("ignite", at, 3.0)
			if q.t <= 0.0:
				_wild_out(key)
				v._free_part(p)
				Fx.dust(at, 0.9, Color("4a4644"))
		"loose":
			var b: LooseItem = q.ref
			var at := b.global_position
			if b._wet or G.sky.rain > 0.3 and rng.randf() < 0.3:
				_wild_out(key)
				return
			if rng.randf() < 0.15:
				_around(at, 1.1)
			if q.t <= 0.0:
				_wild_out(key)
				Fx.dust(at, 0.7, Color("4a4644"))
				if Items.weight(b.st) > 6.0:
					G.loose.drop({"id": "charcoal", "n": 1 + rng.randi() % 3}, at)
				b.queue_free()
		"plant":
			var it: Dictionary = q.ref
			var at: Vector3 = q.p
			if G.sky.rain > 0.3 and rng.randf() < 0.3:
				_wild_out(key)
				return
			if rng.randf() < 0.035 * (1.0 + G.sky.wind):
				_around(at + Vector3(0, 0.5, 0), 3.4)
			if q.t <= 0.0:
				_wild_out(key)
				var tree: bool = FloraDefs.LIST[it.k].t == "tree"
				Fx.dust(at + Vector3(0, 1.5 if tree else 0.3, 0), 2.6 if tree else 0.9, Color("4a4644"))
				G.flora.remove(it, 8 if tree else 4)
				if tree:
					G.snd.at("crack", at, 2.0)
					for i in 2:
						G.loose.drop({"id": "charcoal", "n": 2}, at + Vector3(0, 1.0 + i, 0))


## Поджечь что-нибудь одно рядом.
func _around(at: Vector3, r: float, by := "искра рядом") -> void:
	var c := G.flora.cell(at)
	var may := []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for it: Dictionary in G.flora._near.get(c + Vector2i(dx, dz), {}).get("items", []):
				if FloraDefs.LIST[it.k].t in ["tree", "bush", "berry"] and not wild.has(it.id) and (it.p as Vector3).distance_to(at) < r:
					may.append(it)
	for id in G.build.structure.near(at, r):
		var p: Build.Piece = G.build.parts.get(id)
		if p and Items.STUFF[p.stuff].burn and not burning.has(id):
			may.append(p)
	for n: Node in G.loose.get_children():
		if n is LooseItem and not wild.has(n) and (n as LooseItem).global_position.distance_to(at) < r and burns((n as LooseItem).st.id):
			may.append(n)
	if may.is_empty():
		return
	var x: Variant = may[G.rng.randi() % may.size()]
	if x is Dictionary:
		ignite_plant(x)
	elif x is LooseItem:
		ignite_loose(x)
	else:
		ignite_part(x, by)


func _open_sky(p: Vector3) -> bool:
	return G.ray(p + Vector3(0, 0.4, 0), p + Vector3(0, 14, 0), G.LAYER_BUILD | G.LAYER_TERRAIN).is_empty()


var tales: Array = []  # что и от чего занялось: [что, где, отчего, когда]. Для проверок


## by - отчего занялось.
func ignite_part(p: Build.Piece, by := "неизвестно") -> void:
	if p.v:
		ignite_vehicle(p.v._real(p) if p.owner_id >= 0 else p, p.v)
		return
	if burning.has(p.id) or not Items.STUFF[p.stuff].burn or burning.size() > 40 or float(_wet.get(p.id, 0.0)) > _age:
		return
	if p.data.has("lot"):
		G.folk.quarter.show(p.data.lot, true)
	var n := Node3D.new()
	add_child(n)
	n.global_position = p.xf.origin
	var k := clampi(int(p.size.x / 0.8), 1, 4)
	for i in k:
		var f := G.model("flame", n, false)
		f.position = p.xf.basis.x * ((i + 0.5) / k - 0.5) * p.size.x
		f.scale = Vector3.ONE * 1.3
	if burning.size() < 4:
		Glow.make(n, Color(1.0, 0.68, 0.40), 8.0, 2.4)
	if tales.size() < 200:
		tales.append([p.item, p.xf.origin.snappedf(0.1), by, G.sky.time])
	var t := clampf(p.size.x * p.size.y * p.size.z * 160.0, 14.0, 60.0)
	burning[p.id] = {"t": t, "all": t, "node": n}
	G.snd.at("ignite", p.xf.origin)
	if burning.size() == 1:
		G.say(Lang.t("Горит постройка! Лей воду"), "bad")


func part_gone(id: int) -> void:
	if burning.has(id):
		burning[id].node.queue_free()
		burning.erase(id)


## Ведро воды: гасит два-три ближних очага, а облитое рядом какое-то время не займётся. Отдаёт, сколько погасло.
func splash(p: Vector3, r := 1.7, most := 3) -> int:
	var near := []
	for id: int in burning:
		var d := (burning[id].node as Node3D).global_position.distance_to(p)
		if d < r:
			near.append([d, id])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	Plume.soak(p)
	for e: Array in near.slice(0, most):
		_quench(e[1])
	if _wet.size() > 500:
		for id: int in _wet.keys():
			if float(_wet[id]) < _age:
				_wet.erase(id)
	for id in G.build.structure.near(p, r):
		if not burning.has(id):
			_wet[id] = _age + SOAK
	var n := mini(near.size(), most)
	for key: Variant in wild.keys():
		var q: Dictionary = wild[key]
		if n < most and is_instance_valid(q.node) and (q.node as Node3D).global_position.distance_to(p) < r + 0.6:
			_wild_out(key)
			n += 1
	return n


## Потушили водой: что успело погореть, остаётся чёрным.
func _quench(id: int) -> void:
	if burning.has(id) and float(burning[id].all) - float(burning[id].t) > 3.0:
		Paint.scorch(G.build.parts.get(id))
	part_gone(id)


func douse(p: Vector3, r: float) -> bool:
	var any := false
	Plume.soak(p)
	for id: int in burning.keys():
		if (burning[id].node as Node3D).global_position.distance_to(p) < r + 1.0:
			_quench(id)
			any = true
	for key: Variant in wild.keys():
		var q: Dictionary = wild[key]
		if is_instance_valid(q.node) and (q.node.get_child(0) as Node3D).global_position.distance_to(p) < r + 1.6:
			_wild_out(key)
			any = true
	for f in list:
		if f.lit and f.global_position.distance_to(p) < r:
			f.put_out()
			any = true
	if any:
		G.snd.at("hiss", p)
		Fx.dust(p, 1.2, Color("e6e6e6"))
	return any


func strike(p: Vector3) -> void:
	p.y = G.world.top(p.x, p.z)
	Fx.burst(p + Vector3(0, 1, 0), Color("fff3c0"), 24, 7.0, 0.08, 2.0)
	G.build.blast(p, 2.5, 60.0)
	for id in G.build.structure.near(p, 4.0):
		if G.build.parts.has(id):
			ignite_part(G.build.parts[id], "молния")
	if G.player.global_position.distance_to(p) < 3.0:
		G.player.hurt(45.0, Lang.t("ударило молнией"))


func save() -> Array:
	var out := []
	for f in list:
		if not f.lot:
			out.append(f.save())
	return out


func restore(a: Array) -> void:
	for q: Dictionary in a:
		var f := make(G.vec(q.p), q.kind, q.get("yaw", 0.0))
		f.restore(q)
		if not (q.get("on_v", []) as Array).is_empty():
			_seats.append([f, q.on_v])


var _seats := []


## Суда загружаются после огней: рассадить огни по своим местам.
func reseat() -> void:
	for s: Array in _seats:
		var f: Fire = s[0]
		var at := G.arr_xf(s[1][1])
		var v: Vehicle = G.game.host_of(int(s[1][0]), at.origin, f.global_position)
		if v:
			f.global_transform = v.global_transform * at
			f.ride(v)
	_seats.clear()
