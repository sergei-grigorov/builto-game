class_name Hoist
extends RefCounted
## Грузоподъём из верёвки и блоков. Блок вешают на что угодно: на рею, балку, столб. От блока к блоку кликами
## натягивают канат, последний конец крепят у себя под рукой - за него и тянут. На блок подвешивают гак, на гак цепляют груз.
## Каждый блок в цепи добавляет сил. Висит на рее - рею можно поворачивать вместе с грузом.

const LIFT := 260.0  # кг на один блок
const FREE := 0.55  # короче канат не выбрать
const HEAVY: Array[String] = ["cannon", "barrel", "anvil", "chest"]  # что гак снимает прямо с пола

var rig: Rig
var pulleys: Array[Build.Piece] = []
var state: Dictionary = {}  # блок -> {at: где гак сейчас, load, nodes, was}


func _init(r: Rig) -> void:
	rig = r


func host() -> Node3D:
	return rig.get_parent() as Node3D


func refresh() -> void:
	for p in pulleys.duplicate():
		if not rig._by.has(int(p.data.on[0])):
			if state.has(p):
				release(p)
			pulleys.erase(p)
			G.loose.drop({"id": "pulley", "n": 1}, host().global_transform * p.xf.origin)
			if p.data.has("len"):
				G.loose.drop({"id": "hook", "n": 1}, host().global_transform * p.xf.origin)
			rig._remove(p)
	for p: Build.Piece in state.keys():
		if not p in pulleys:
			for n: Node in state[p].nodes:
				n.queue_free()
			state.erase(p)
	for p in pulleys:
		seat(p)
		if not state.has(p):
			var b := MeshInstance3D.new()
			b.mesh = Props.mesh("pulley")
			var h := MeshInstance3D.new()
			h.mesh = Props.mesh("hook")
			var l := G.model("", rig)
			l.mesh = Rig._mesh_of("tube")
			l.set_instance_shader_parameter("tint", Color("b99a63"))
			for n: MeshInstance3D in [b, h]:
				n.material_override = G.mat("solid")
				rig.add_child(n)
			for n: MeshInstance3D in [b, h, l]:
				Shade.cast(n, true)
			state[p] = {"at": drop_at(p), "load": null, "nodes": [b, h, l]}
	pose(0.0)


## Блок сидит на своей детали и ходит вместе с ней.
func seat(p: Build.Piece) -> void:
	var e: Array = p.data.on
	var q: Build.Piece = rig._by.get(int(e[0]))
	if q == null:
		return
	var t := Rig.now(q) if Rig.soft(q) else q.xf
	var fwd := t.basis.x * Vector3(1, 0, 1)
	fwd = fwd.normalized() if fwd.length() > 0.2 else Vector3.RIGHT
	p.xf = Transform3D(Basis(fwd, Vector3.UP, fwd.cross(Vector3.UP)), t * Vector3(e[1], e[2], e[3]) - Vector3(0, 0.17, 0))


## Куда гак свисает в мире.
func drop_at(p: Build.Piece) -> Vector3:
	return host().global_transform * p.xf.origin - Vector3(0, 0.15 + float(p.data.get("len", 1.2)), 0)


func pose(dt: float) -> void:
	var inv := host().global_transform.affine_inverse()
	for p in pulleys:
		if not state.has(p):
			continue
		seat(p)
		var s: Dictionary = state[p]
		var on := p.data.has("len")
		(s.nodes[0] as Node3D).transform = p.xf
		s.nodes[1].visible = on
		s.nodes[2].visible = on
		if not on:
			continue
		# Гак отстаёт от блока и покачивается.
		var goal := drop_at(p)
		s.at = goal if dt == 0.0 or (s.at as Vector3).distance_to(goal) > 6.0 else (s.at as Vector3).lerp(goal, 1.0 - exp(-dt * 5.0))
		var a := p.xf.origin - Vector3(0, 0.08, 0)
		var b: Vector3 = inv * (s.at as Vector3)
		(s.nodes[1] as Node3D).transform = Transform3D(p.xf.basis, b)
		Rig._stretch(s.nodes[2], a, b + Vector3(0, 0.16, 0), 0.03)


## Все блоки, связанные канатом с этим, и есть ли свободный конец, за который тянут.
func chain(p: Build.Piece) -> Dictionary:
	var got: Array[Build.Piece] = [p]
	var tail := false
	var i := 0
	while i < got.size():
		for l in rig.lines:
			var a: Build.Piece = rig._by.get(int(l.data.a[0]))
			var b: Build.Piece = rig._by.get(int(l.data.b[0]))
			if a != got[i] and b != got[i]:
				continue
			var o := b if a == got[i] else a
			if o and o.fix == "pulley":
				if not o in got:
					got.append(o)
			else:
				tail = true
		i += 1
	return {"all": got, "tail": tail, "force": LIFT * got.size()}


## Блок с гаком, которым управляет этот канат.
func master(l: Build.Piece) -> Build.Piece:
	for k: String in ["a", "b"]:
		var q: Build.Piece = rig._by.get(int(l.data[k][0]))
		if q and q.fix == "pulley":
			for p: Build.Piece in chain(q).all:
				if p.data.has("len"):
					return p
			return q
	return null


## Чей гак держит эту вещь.
static func holding(n: Node) -> Dictionary:
	for r in Rig.hosts:
		for p in r.crane.pulleys:
			if r.crane.held(p) == n:
				return {"c": r.crane, "p": p}
	return {}


## Рея или гик, на которых висит блок.
func spar(p: Build.Piece) -> Build.Piece:
	var q: Build.Piece = rig._by.get(int(p.data.on[0]))
	return q if q and q.fix in ["yard", "boom"] else null


static func load_weight(n: Node) -> float:
	return Cargo.weight((n as LooseItem).st) if n is LooseItem else (n as Vehicle).mass if n is Vehicle else 0.0


static func load_name(n: Node) -> String:
	return Lang.low(Items.title((n as LooseItem).st.id)) if n is LooseItem else Lang.t("лодка")


func held(p: Build.Piece) -> Node3D:
	var n: Variant = state[p].load if state.has(p) else null
	if n == null or not is_instance_valid(n) or (n as Node).is_queued_for_deletion():
		return null
	return n


func title(p: Build.Piece) -> String:
	if not p.data.has("len"):
		return Lang.t("Блок. Подвесь гак или натяни канат к другому блоку")
	var c := chain(p)
	if not c.tail:
		return Lang.t("Блок с гаком. Проведи канат от блока к палубе или столбу: за него и тянут")
	var n := held(p)
	var t := Lang.t("Подъём: %d %s, до %d кг") % [(c.all as Array).size(), G.plural((c.all as Array).size(), Lang.t("блок"), Lang.t("блока"), Lang.t("блоков")), int(c.force)]
	return t + (Lang.t("\nНа гаке: %s, %d кг. Канат %s м") % [load_name(n), int(load_weight(n)), G.fmt(p.data.len)] if n else Lang.t("\nКанат %s м") % G.fmt(p.data.len))


## Выбрать канат (k > 0) или потравить.
func haul(p: Build.Piece, k: float) -> void:
	var c := chain(p)
	if not c.tail:
		G.say(Lang.t("Некому тянуть: проведи канат от блока к палубе"), "bad")
		return
	var n := held(p)
	if n and k > 0.0:
		var w := load_weight(n)
		if w > float(c.force):
			G.say(Lang.t("Тяжело: %d кг, а блоки тянут %d. Добавь блок в цепь") % [int(w), int(c.force)], "bad")
			return
		k *= clampf(1.25 - w / float(c.force) * 0.75, 0.4, 1.0)
	var len := float(p.data.len) - k
	if k < 0.0:
		# Глубже опоры не травим: канат бы лёг кольцами.
		var from := host().global_transform * p.xf.origin
		var skip: Array[RID] = []
		if n:
			skip.append((n as CollisionObject3D).get_rid())
		var h := G.ray(from - Vector3(0, 0.3, 0), from - Vector3(0, len + 1.5, 0), G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_VEHICLE, skip)
		if not h.is_empty():
			len = minf(len, maxf(FREE, from.y - (h.position as Vector3).y - 0.25))
	p.data.len = snappedf(clampf(len, FREE, 24.0), 0.01)
	G.snd.any("creak", 3, host().global_transform * p.xf.origin, -8.0)


func swing(p: Build.Piece, k: float) -> void:
	var s := spar(p)
	if s == null:
		return
	var t := float(s.data.get("turn", 0.0)) + k
	# С парусом рею держат ванты, грузовая ходит по кругу.
	s.data.turn = clampf(t, -Rig.SWING, Rig.SWING) if s.data.has("sail") else wrapf(t, -PI, PI)
	G.snd.any("creak", 3, host().global_transform * p.xf.origin, -8.0)


## Что можно зацепить у гака.
func near(p: Build.Piece) -> Dictionary:
	var at: Vector3 = state[p].at
	var best := {}
	var bd := 1.5
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or b.is_queued_for_deletion() or b.st.id == "hook":
			continue
		var d := b.global_position.distance_to(at) - b.size().y * 0.5
		# Палета важнее мелочи рядом с ней.
		if Cargo.is_cargo(b.st.id) or b.st.id == "hatchnet":
			d -= 0.6
		if d < bd:
			bd = d
			best = {"n": b, "name": load_name(b)}
	for n: Node in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v == null or v == host() or v.lost or v.mass > 2600.0:
			continue
		var q := v.global_transform.affine_inverse() * at
		var d := maxf(absf(q.x) - v._wide * 0.5, maxf(absf(q.z) - v._len * 0.5, absf(q.y) - 0.8))
		if d < minf(bd, 0.9):
			bd = d
			best = {"n": v, "name": Lang.t("лодку")}
	var ps := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.9
	ps.shape = ball
	ps.transform = Transform3D(Basis.IDENTITY, at)
	ps.collision_mask = G.LAYER_BUILD | G.LAYER_VEHICLE
	for h: Dictionary in G.game.get_world_3d().direct_space_state.intersect_shape(ps, 24):
		var q := G.build.piece_at(h.collider, h.shape)
		if q == null or q.folk > 0 or not (q.fix in HEAVY or q.data.get("form", "") == "grate" or q.fix == "lashed"):
			continue
		var d := q.xf.origin.distance_to(at) - 0.8
		if d < bd:
			bd = d
			best = {"q": q, "name": Lang.t("сетку люка") if q.data.get("form", "") == "grate" else Lang.low(Items.title(q.data.st.id if q.fix == "lashed" else q.item))}
	return best


func hook(p: Build.Piece) -> void:
	var g := near(p)
	if g.is_empty():
		return
	var n: Node3D = g.get("n")
	if g.has("q"):
		var q: Build.Piece = g.q
		if q.fix == "lashed":
			n = Cargo.untie(q)
		else:
			var st := {"id": q.item, "n": 1}
			if q.data.get("form", "") == "grate":
				st.g = [q.size.x, q.size.z]
			if q.v:
				q.v.detach(q)
				Yard.touch()
			else:
				G.build.lifting = true
				G.build.remove(q.id)
				G.build.lifting = false
			n = G.loose.spawn(st, q.xf.translated(Vector3(0, 0.05, 0)), Vector3.ZERO)
	state[p].load = n
	if n is Vehicle:
		(n as Vehicle).moored = false
		(n as Vehicle).stow(null)
	G.snd.at("metal", state[p].at, -4.0)
	G.hud.tips.did("hoist")


func release(p: Build.Piece) -> void:
	var n := held(p)
	state[p].load = null
	if n is LooseItem:
		(n as LooseItem).wake()
		(n as LooseItem).linear_velocity *= 0.3
		if (n as LooseItem).st.id == "hatchnet":
			_shut(n)
	elif n is Vehicle:
		# Лодка на палубе остаётся стоять, как поставили.
		var h := G.ray(n.global_position, n.global_position - Vector3(0, 1.6, 0), G.LAYER_VEHICLE, [(n as Vehicle).get_rid()])
		if not h.is_empty() and h.collider is Vehicle:
			(n as Vehicle).stow(h.collider)


## Сетку опустили на люк - она ложится на место.
func _shut(n: LooseItem) -> void:
	for v: Node in G.game.vehicles.get_children():
		for q: Build.Piece in (v as Vehicle).parts:
			if q.data.get("form", "") != "deck" or ((v as Vehicle).global_transform * q.xf.origin).distance_to(n.global_position) > 1.6:
				continue
			var s := Yard.ship_of((v as Vehicle).piece_at((v as Vehicle).shape_owner_get_shape_index(q.owner_id, 0)))
			if s == null:
				return
			var r := Yard.plan_grate(s, s.xf.affine_inverse() * n.global_position)
			if r.has("data"):
				(v as Vehicle).attach("hatchnet", r.xf, r.size, r.data)
				G.snd.at("place_wood", n.global_position)
				n.queue_free()
			return


## Груз идёт за гаком: столкновения остаются, поэтому он может и зацепиться.
func pull(dt: float) -> void:
	for p in pulleys:
		var n := held(p) if state.has(p) else null
		if n == null:
			continue
		var b := n as RigidBody3D
		var half := (n as LooseItem).size().y * 0.5 if n is LooseItem else 0.9
		var goal: Vector3 = state[p].at - Vector3(0, half + 0.22, 0)
		var d := goal - b.global_position
		if d.length() > 7.0:
			release(p)
			continue
		if n is LooseItem:
			(n as LooseItem).wake()
		b.sleeping = false
		var base := (host() as Vehicle).linear_velocity if host() is Vehicle else Vector3.ZERO
		if d.y < -0.25 and absf(d.x) + absf(d.z) < 0.5:
			d.y = -0.25  # лежит на опоре: не вдавливаем
		b.linear_velocity = base + (d * 6.0).limit_length(5.0)
		b.angular_velocity = b.angular_velocity * 0.9 + b.global_basis.y.cross(Vector3.UP) * 1.2
		if host() is Vehicle and d.y > -0.2:
			var w := load_weight(n)
			(host() as Vehicle).apply_force(Vector3.DOWN * w * 9.8, host().global_transform * p.xf.origin - host().global_position)


## Кнопки: у каната, у блока и у гака одни и те же.
func options(a: Acts, p: Build.Piece) -> void:
	var b := G.player.bag
	var id := a.hand_id()
	a.label = title(p)
	if not p.data.has("len"):
		if id == "hook":
			a.list.append(Acts.act(Lang.t("Подвесить гак"), "hook", "put", 0.5, func() -> void:
				b.use_hand()
				p.data.len = 1.0
				rig.dirty = true
				G.snd.at("metal", host().global_transform * p.xf.origin, -6.0)))
		elif id == "":
			a.list.append(Acts.act(Lang.t("Снять блок"), "@hand", "take", 0.5, func() -> void:
				b.gain({"id": "pulley", "n": 1}, G.player.eye())
				rig._remove(p)
				rig.dirty = true))
		return
	var n := held(p)
	if n:
		a.list.append(Acts.act(Lang.t("Отцепить"), "hook", "take", 0.4, func() -> void: release(p)))
	else:
		var g := near(p)
		if not g.is_empty():
			a.list.append(Acts.act(Lang.t("Зацепить: ") + str(g.name), "hook", "take", 0.5, func() -> void: hook(p)))
	a.list.append(Acts.act(Lang.t("Поднять"), "rope", "take", 0.32, func() -> void:
		haul(p, 0.38)
		a._tire(0.6), true))
	a.list.append(Acts.act(Lang.t("Опустить"), "@down", "take", 0.25, func() -> void: haul(p, -0.42), true))
	if spar(p):
		a.list.append(Acts.act(Lang.t("Рею влево"), "@turn", "take", 0.25, func() -> void: swing(p, 0.13), true))
		a.list.append(Acts.act(Lang.t("Рею вправо"), "@turn", "take", 0.25, func() -> void: swing(p, -0.13), true))
	if id == "" and n == null:
		a.list.append(Acts.act(Lang.t("Снять гак"), "@hand", "take", 0.5, func() -> void:
			b.gain({"id": "hook", "n": 1}, G.player.eye())
			p.data.erase("len")
			rig.dirty = true))


## Повесить блок туда, куда смотрит игрок.
static func hang(a: Acts, from: Vector3, r: Dictionary) -> bool:
	var spot := {}
	if not r.is_empty() and (r.p as Build.Piece).fix in ["yard", "boom"]:
		spot = Rig.grab(r.p, r.rig, r.at)
	elif r.is_empty() and not a.hit.is_empty():
		var q := G.build.piece_at(a.hit.collider, a.hit.shape)
		if q and not q.data.has("poly") and q.folk == 0:
			var v := q.v
			var real: Build.Piece = v._real(q) if v else q
			var base: Node3D = v if v else G.build
			var n: Vector3 = a.hit.normal
			spot = Rig.grab(real, v.rig if v else G.build.rig, base.global_transform.affine_inverse() * ((a.hit.position as Vector3) + Vector3(n.x, 0, n.z) * 0.12))
	if spot.is_empty():
		a.label = Lang.t("Блок: наведись на рею, балку или столб")
		return false
	a.label = Lang.t("Блок на: ") + Lang.low(Items.title((spot.p as Build.Piece).item))
	a.list.append(Acts.act(Lang.t("Повесить блок"), "pulley", "put", 0.5, func() -> void:
		var e: Vector3 = spot.e
		var rg: Rig = spot.rig
		G.player.bag.use_hand()
		rg.put("pulley", Transform3D(Basis.IDENTITY, (Rig.now(spot.p) if Rig.soft(spot.p) else (spot.p as Build.Piece).xf) * e), Props.size("pulley"), {"on": [Rig.rid_of(spot.p), e.x, e.y, e.z], "rid": Rig.fresh()})
		G.snd.at("place_wood2", from)))
	return true
