class_name Farewell
extends RefCounted
## Проводы. Погибший не исчезает: лежит, где упал, пока за ним не придут. Двое приносят носилки, кладут его, укрывают холстом и
## несут на кладбище; третий тем временем копает могилу, соседи идут следом. Опускают, засыпают, ставят крест, стоят молча.
## Чужого несут за околицу, к своим. Вдали от игрока всё это делает запись, см. Graves. Крови и страданий здесь нет.

const REST := 14.0  # с: столько лежит, прежде чем подойдут
const MOST := 8  # больше тел не держим: лишние убирают, когда их не видно
const GRIP := 1.45  # от середины носилок до рук носильщика
const HAND := 0.84  # высота рук
const PACE := 1.05
const TURNS := 3  # столько раз берутся, если помешали

var list: Array[Rite] = []
var _t := 0.0
var _kept := []  # холмики, что ждут, пока у кладбища появится общая сетка: [деревня, [узлы]]


## Снять шапку или надеть снова: у кого она снимается, как перед сном.
static func doff(q: Variant, on: bool) -> void:
	if not is_instance_valid(q) or (q as Person)._sk == null:
		return
	var sk := (q as Person)._sk
	if on and not sk._name.ends_with("_bare"):
		var bare := sk._name + "_bare"
		if sk._name.begins_with("w:") or G._people.has(bare):
			sk.become(bare)
	elif not on and sk._name.ends_with("_bare") and not (q as Person)._lying:
		sk.become(sk._name.trim_suffix("_bare"))


## Доска, на которой несут по палубе.
static func plank() -> ArrayMesh:
	if not _mesh.has("plank"):
		var s := Shaped.Soup.new()
		Props.bar(s, Vector3(0, 0, -1.08), Vector3(0, 0, 1.08), 0.62, 0.05, Color("a8835a"), 12.0)
		for z: float in [-0.75, 0.75]:
			Props.bar(s, Vector3(-0.29, -0.045, z), Vector3(0.29, -0.045, z), 0.09, 0.05, Color("93714f"), 12.0)
		_mesh["plank"] = Shaped.to_mesh(s)
	return _mesh["plank"]


## Человек упал. Тело остаётся лежать. e - его запись на кладбище, пусто - хоронить не здесь. quiet - умер во сне.
func fall(q: Person, e: Dictionary, quiet := false) -> void:
	if not q.is_inside_tree() or not G.player.active or G.flat(q.global_position).distance_to(G.flat(G.player.global_position)) > Rim.MAN + 40.0:
		return
	if q.brain is Mate and (q.brain as Mate).ours:
		(q.brain as Mate).s.burial.fell((q.brain as Mate).m, q, q._killer(q.slain))
		return  # своих хоронят свои
	var r: Rite = Shipmates.new() if Shipmates.serves(q) else Rite.new()
	r.host = self
	r.e = e
	r.own = q.village
	r.who = q.pname
	r.she = q.woman
	r.aged = quiet
	G.folk.add_child(r)
	r.take(q, quiet)
	list.append(r)


## Могилу этому уже копают люди: сама она не появится.
func holds(e: Dictionary) -> int:
	for r in list:
		if is_instance_valid(r) and r.slot >= 0 and is_same(r.e, e):
			return r.slot
	return -1


## О нём ещё позаботятся люди, места ему по часам не дают.
func cares(e: Dictionary) -> bool:
	return list.any(func(r: Variant) -> bool: return is_instance_valid(r) and is_same((r as Rite).e, e))


func tick(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.5
	for i in range(list.size() - 1, -1, -1):
		if not is_instance_valid(list[i]) or list[i].is_queued_for_deletion():
			list.remove_at(i)
	for i in range(_kept.size() - 1, -1, -1):
		if G.folk.graves.yards.has(_kept[i][0]) or not G.folk._live.has(_kept[i][0]):
			for n: Node in _kept[i][1]:
				if is_instance_valid(n):
					n.queue_free()
			_kept.remove_at(i)
	var busy := {}
	for r in list:
		if r.crew == null and not r.mine and not r.v.is_empty() and not r.stage in ["lie", "left", "home"]:  # носилки у стены новым проводам не помеха
			busy[r.v.id] = true
	for r in list.duplicate():
		if r.stage in ["lie", "broken"]:
			r.wait(0.5, busy, list.size() > MOST)


## Кому сейчас не до похорон: набег, пожар, зверь в деревне.
static func quiet(v: Dictionary) -> bool:
	var raid: Dictionary = G.folk.war.raid
	if not raid.is_empty() and (is_same(v, raid.a) or is_same(v, raid.b)):
		return false
	var h := G.sky.hour()
	if h < 5.8 or h > 20.6 or Folk.storm():
		return false
	return not G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and is_same((q as Person).village, v) and not (q as Person).alarm.is_empty())


static var _mesh := {}


## Носилки: две жерди и холст. rolled - свёрнуты, их несут на плече.
static func litter(rolled: bool) -> ArrayMesh:
	var key := "litter%d" % int(rolled)
	if not _mesh.has(key):
		var s := Shaped.Soup.new()
		var x := 0.09 if rolled else 0.31
		for e: float in [-1.0, 1.0]:
			Props.bar(s, Vector3(x * e, 0, -1.3), Vector3(x * e, 0, 1.3), 0.05, 0.05, Color("93714f"), 12.0)
		if rolled:
			Shaped.ball(s, Vector3(0, 0.02, 0), Vector3(0, 0, 0.95), Vector3(0.10, 0, 0), Vector3(0, 0.09, 0), Color("cfc3a2"), 0.0, 10)
		else:
			Props.bar(s, Vector3(0, -0.02, -0.98), Vector3(0, -0.02, 0.98), 0.60, 0.03, Color("cfc3a2"))
		_mesh[key] = Shaped.to_mesh(s)
	return _mesh[key]


## Холст, которым укрыли: мягкий бугор во весь рост.
static func shroud() -> ArrayMesh:
	if not _mesh.has("shroud"):
		var s := Shaped.Soup.new()
		var c := Color("e4dcc6")
		Shaped.ball(s, Vector3(0, 0.12, 0.05), Vector3(0, 0, 1.08), Vector3(0.52, 0, 0), Vector3(0, 0.40, 0), c, 0.0, 14)
		Shaped.ball(s, Vector3(0, 0.16, -0.72), Vector3(0, 0, 0.40), Vector3(0.40, 0, 0), Vector3(0, 0.42, 0), c.lightened(0.03), 0.0, 12)
		_mesh["shroud"] = Shaped.to_mesh(s)
	return _mesh["shroud"]


## Дно ямы, видное сверху.
static func pit() -> ArrayMesh:
	if not _mesh.has("pit"):
		var s := Shaped.Soup.new()
		Props.bar(s, Vector3(0, 0, -0.98), Vector3(0, 0, 0.98), 0.80, 0.03, Color("4b3323"))
		_mesh["pit"] = Shaped.to_mesh(s)
	return _mesh["pit"]


static var _dark: StandardMaterial3D


## Глубина ямы: свет до дна не достаёт, иначе она похожа на доску, что лежит на траве.
static func dark() -> StandardMaterial3D:
	if _dark == null:
		_dark = StandardMaterial3D.new()
		_dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dark.albedo_color = Color("241710")
	return _dark


static func _model(m: ArrayMesh, at: Node3D) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = m
	n.material_override = G.mat("solid")
	n.visibility_range_end = 120.0
	Shade.cast(n, true)
	at.add_child(n)
	return n


## Одни проводы. Сам узел - середина носилок: -z смотрит на переднего, туда же головой лежит покойный.
class Rite extends Node3D:
	var host: Farewell
	var crew: Squad = null  # хоронит отряд, а не деревня
	var rec := {}  # запись отряда, см. Burial
	var solo := false  # рук мало: могилу копают рядом и носилок не вяжут
	var mine := false  # хоронит сам игрок
	var own: Dictionary  # чей он был
	var v: Dictionary = {}  # кто хоронит
	var e: Dictionary  # запись на кладбище
	var who := ""
	var she := false
	var aged := false
	var stage := "lie"  # lie, call, lay, carry, lower, fill, cross, stand, home, left
	var slot := -1
	var hands := {}  # front, rear, spade, k0..k3 -> Person
	var _sk: Limbs
	var _body: Node3D
	var _bed: MeshInstance3D = null
	var _cloth: MeshInstance3D = null
	var _t := 0.0
	var _rest := 0.0
	var _drop := 0.0  # падение, 0..1
	var _was := {}  # поза, с которой упал
	var _tries := 0
	var _kit := Vector3.INF  # где лежат носилки
	var _got := false  # носилки взяты
	var _laid := false  # он уже на носилках
	var _deal := false  # вместо носилок доска с судна
	var _slow := 1.0  # без лопаты копают дольше
	var _spot := Transform3D()  # могила
	var _goal := Vector3.INF
	var _dug := 0.0
	var _nodes: Array[Node3D] = []  # яма, куча, холмик, крест
	var _from := Transform3D()
	var _deck: Vehicle = null
	var _wet := false
	var _gate := {}  # дом, где он умер
	var _out := 0
	var _best := 1e9  # ближе этого к могиле ещё не подходили
	var _stall := 0.0
	var _blind := 0.0  # сколько его никто не видит

	func take(q: Person, quiet: bool) -> void:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		process_physics_priority = 20
		q._tool.mesh = null
		q._blaze(false)
		q._bowl(false)
		q._shut_eyes(true)
		_sk = q._sk
		_body = Node3D.new()
		add_child(_body)
		var yaw := q._yaw if quiet else q._yaw + PI
		var back := Basis(Vector3.UP, yaw)
		global_transform = Transform3D(back, q.global_position - (Vector3.ZERO if quiet else back.z * 0.86))
		_body.scale = q.scale
		_solid()
		_sk.reparent(_body, false)
		visible = true
		if quiet:
			_drop = 1.0
			_gate = Doorway.of(q.village, q.home) if crew == null else {}
			if not _gate.is_empty() and not Doorway.inside(_gate, q.global_position):
				_gate = {}
		else:
			_sk.rotation = Vector3(0, PI, 0)
			_sk.position = Vector3(0, 0, 0.86 / q.scale.z)
			_deck = Leaver._deck(q)
			var p := global_position
			_wet = _deck == null and G.world.water_level(p.x, p.z) - G.world.top(p.x, p.z) > 0.9
			if _deck:
				reparent(_deck)
			for b: String in ["hips", "chest", "head", "armL", "armR", "legL", "legR"]:
				_was[b] = _sk.get_bone_pose_rotation(_sk._idx[b])
		reset_physics_interpolation()

	## Тело принесли с судна: оно уже на доске и под парусиной.
	func adopt(from: Rite, board: MeshInstance3D) -> void:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		process_physics_priority = 20
		global_transform = from.global_transform.orthonormalized()
		_sk = from._sk
		_body = from._body
		_cloth = from._cloth
		_bed = board
		for n: Node3D in [_body, _cloth, _bed]:
			if n:
				n.reparent(self)
		for n in _body.get_children():
			if n is Lying:
				(n as Lying).rite = self
		_drop = 1.0
		_laid = true
		_deal = true
		_rest = Farewell.REST - 3.0
		reset_physics_interpolation()

	## Падает навзничь: сперва подгибается, потом ложится. Дальше только лежит.
	func _fall(dt: float) -> void:
		_drop = minf(1.0, _drop + dt / 0.75)
		var k := _drop * _drop
		_sk.rotation = Vector3(PI * 0.5 * k, PI, 0)
		_sk.position.y = 0.12 * k
		for b: String in _was:
			var to := {"head": Vector3(0.05, 0.25, 0.08), "armL": Vector3(0.15, 0, -0.45), "armR": Vector3(0.25, 0, 0.35), "legL": Vector3(0, 0, -0.10), "legR": Vector3(0.06, 0, 0.12)}.get(b, Vector3.ZERO) as Vector3
			_sk.set_bone_pose_rotation(_sk._idx[b], (_was[b] as Quaternion).slerp(Quaternion.from_euler(to), k))
		if _drop < 1.0 or _deck or _wet:
			return
		_slope()
		G.snd.at("thud1", global_position, -10.0)

	## После загрузки: там же, так же укрыт.
	func settle_down(at: Vector3, sewn: bool) -> void:
		global_position = at
		if absf(G.world.top(at.x, at.z) - at.y) < 1.2:
			_slope()
		if sewn:
			_drape_over()
		reset_physics_interpolation()

	## Лежит по склону.
	func _slope() -> void:
		var a := global_transform * Vector3(0, 0, -0.8)
		var b_ := global_transform * Vector3(0, 0, 0.8)
		var ya := G.world.surface(a.x, a.z, global_position.y + 1.0)
		var yb := G.world.surface(b_.x, b_.z, global_position.y + 1.0)
		if absf(ya - yb) < 1.4:
			global_position.y = (ya + yb) * 0.5
			_body.rotation.x = atan2(ya - yb, 1.6)

	## Лежит и ждёт. Двоих и копателя зовут, когда вокруг спокойно.
	func wait(dt: float, busy: Dictionary, spare: bool) -> void:
		_rest += dt
		if crew:
			if stage == "broken":
				_resume()
			else:
				_muster()
			return
		if _wet:
			_body.position.y = -maxf(0.0, _rest - 3.0) * 0.12  # уходит под воду
			if _body.position.y < -2.2:
				queue_free()
			return
		var here := global_position
		var unseen := Rim.hidden(here)
		_blind = _blind + dt if unseen and here.distance_to(G.player.global_position) > 45.0 else 0.0
		if _blind > 15.0:
			queue_free()  # вдали похоронят по часам, см. Graves
			return
		var town := G.folk.at(here, 95.0, true)
		if town.is_empty() or not G.folk._live.has(town.id) or town.has("empty") or _deck or _tries >= Farewell.TURNS:
			if unseen and _rest > 20.0:
				queue_free()  # своих рядом нет: его унесли, пока никто не видел
			return
		if spare and unseen and not is_same(self, host.list[-1]):
			queue_free()
			return
		if _rest < Farewell.REST or busy.has(town.id) or not Farewell.quiet(town):
			return
		var free := Freight.idlers(town)
		if free.size() < 3 and _rest > Farewell.REST + 12.0:
			# Все при деле: ради этого работу бросают. Ношу каждый сперва вернёт на место.
			free = G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same((q as Person).village, town) and q.brain == null and not q.guest and not q.kid and not q.dead and q.state != "sleep" and q._angry <= 0.0 and q._scare <= 0.0 and not q._steps.any(func(s: Dictionary) -> bool: return s.has("ride")))
		if free.size() < 3:
			return
		var home := is_same(town, own) and not e.is_empty()
		if home:
			var g := Graves.book(town)
			if not g.has("p"):
				if G.folk.graves._hunt.is_empty() and _rest < 90.0:
					G.folk.graves._start(town)
				if _rest < 90.0:
					return
				home = false  # кладбищу места нет: берег или скалы
			else:
				slot = Graves.vacant(g)
				if slot < 0:
					home = false
				else:
					_spot = Graves.spot(town, g, slot)
					_spot.origin.y = G.world.top(_spot.origin.x, _spot.origin.z)
		v = town
		busy[town.id] = true
		free.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
		var part := ["front", "rear"] + (["spade"] if home else [])
		for i in 4:
			part.append("k%d" % i)
		for i in mini(part.size(), maxi(3, free.size() - 2)):
			var q: Person = free[i]
			q._drop_steps()
			q._get_up()
			var b := Hand.new()
			b.rite = self
			b.part = part[i]
			q.brain = b
			hands[part[i]] = q
		if home:
			_goal = _spot * Vector3(0, 0, -Farewell.GRIP)
		else:
			_goal = _away(here)
		_dug = 0.0
		_got = _laid
		_kit = _store(here)
		_tries += 1
		_go("call")

	## Взгляд и рука игрока достают до тела, а ходить оно не мешает.
	func _solid() -> void:
		var b := Lying.new()
		b.rite = self
		b.collision_layer = G.LAYER_LOOSE
		b.collision_mask = 0
		var c := CollisionShape3D.new()
		var x := BoxShape3D.new()
		x.size = Vector3(0.7, 0.45, 1.8)
		c.shape = x
		c.position.y = 0.22
		b.add_child(c)
		_body.add_child(b)

	## Он уже в могиле: в записи стоит крест, а не тело.
	func settled() -> bool:
		return stage in ["lower", "fill", "broken", "cross", "stand", "home", "left"]

	func note(r: Dictionary) -> void:
		r.at = G.arr(global_position)
		r.yaw = global_basis.get_euler().y

	var _back := []  # на чём прервали: [шаг, сколько прошло, откуда]

	## Прерванное докончить. Никого больше нет или игрок ушёл - дальше это дело записи.
	func _resume() -> void:
		if _rest < 5.0:
			return
		var here := global_position
		if _rest > 150.0 or not crew.burial.hands() or here.distance_to(G.player.global_position) > Burial.SHOW:
			_finish()
			return
		var free := _able(here)
		if free.is_empty() or _beasts(here):
			return
		solo = free.size() < 3
		_take(free, ["spade", "k0"] if solo else ["front", "rear", "spade", "k0", "k1", "k2", "k3"])
		_go(_back[0])
		_t = _back[1]
		_from = _back[2]

	func _beasts(here: Vector3) -> bool:
		return G.fauna.list.any(func(c: Variant) -> bool: return is_instance_valid(c) and not c.dead and c.state in ["hunt", "warn"] and c.global_position.distance_to(here) < 30.0)

	## Свободные люди отряда рядом, ближние первыми.
	func _able(here: Vector3) -> Array:
		var free := []
		for m: Dictionary in crew.mates:
			var q := crew.person(m)
			if q == null or not q.alarm.is_empty() or m.has("held") or m.has("foray") or crew._aboard(q) or q.global_position.distance_to(here) > 90.0:
				continue
			var b := q.brain as Mate
			if (b.free_ashore() or b.on_sand()) and b.mourn == null and q.state != "sleep" and not q._steps.any(func(e: Dictionary) -> bool: return e.has("ride")):
				free.append(q)
		free.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
		return free

	func _take(free: Array, part: Array) -> void:
		for i in mini(part.size(), free.size()):
			var q: Person = free[i]
			crew._free(q)
			q._get_up()
			var hand := Hand.new()
			hand.rite = self
			hand.part = part[i]
			(q.brain as Mate).mourn = hand
			hands[part[i]] = q

	## Отряд: ждут, пока станет спокойно, потом двое-трое берутся за лопаты. Мало рук - могилу копают рядом с телом.
	func _muster() -> void:
		if mine or _rest < Farewell.REST:
			return
		var here := global_position
		if not crew.burial.hands():
			if _rest > 60.0 and Rim.hidden(here) and here.distance_to(G.player.global_position) > 40.0:
				crew.burial.over(rec)
				queue_free()  # хоронить некому, а игрок ушёл
			return
		if here.distance_to(G.player.global_position) > Burial.SHOW + 25.0:
			queue_free()  # запись осталась: вдали похоронят по часам
			return
		var h := G.sky.hour()
		if h < 5.4 or h > 21.5 or Folk.storm() or crew.breaker.on() or crew.afloat:
			return
		if _beasts(here):
			return
		var free := _able(here)
		if free.is_empty():
			return
		if _gate.is_empty() and not _laid:
			# Погиб в чужом доме: выносят через дверь, а не сквозь стену.
			var town := G.folk.at(here, 95.0, true)
			for d: Vector3 in G.folk.dwellings(town) if not town.is_empty() else []:
				if d.distance_to(here) < 9.0:
					var g := Doorway.of(town, d + Vector3(0, 0.4, 0))
					if not g.is_empty() and Doorway.inside(g, here):
						_gate = g
		_spot = Burial.plot(here if _gate.is_empty() else (_gate.way as PackedVector3Array)[-1], crew)
		if _spot.origin == Vector3.INF:
			_spot = Transform3D(global_basis.orthonormalized(), here)
		solo = free.size() < 3
		slot = 0
		v = own
		var part := ["spade", "k0"] if solo else ["front", "rear", "spade", "k0", "k1", "k2", "k3"]
		if solo and G.flat(_spot.origin).distance_to(G.flat(here)) > 5.0:
			# Нести некому: копают тут же, где лежит.
			for r: float in [1.9, 2.6, 3.4]:
				for i in 8:
					var o := here + Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0)) * r
					if G.flat(_spot.origin).distance_to(G.flat(here)) > 5.0 and Burial._fine(o, global_basis.orthonormalized()):
						_spot = Transform3D(global_basis.orthonormalized(), Vector3(o.x, G.world.top(o.x, o.z), o.z))
		_take(free, part)
		_goal = _spot * Vector3(0, 0, -Farewell.GRIP)
		_dug = 0.0
		_got = _laid
		_slow = 1.0 if Burial.spade(crew) else 1.7
		_kit = here + (Vector3.ZERO if _deal else Vector3(cos(_rest), 0, sin(_rest)) * 4.5)
		_go("call")

	## Игрок один: могила выкопана рядом, и он хоронит сам.
	func hail(a: Acts) -> void:
		if stage != "lie":
			a.label = who
			return
		a.label = who
		if G.folk.squad.burial.hands() or crew and crew.burial.hands() or not G.folk.at(global_position, 95.0).is_empty() and _deck == null:
			return
		if _deck:
			if crew:
				a.list.append(Acts.act(Lang.t("Похоронить в море"), "@hand", "put", 1.2, func() -> void: (self as Object).call("bury_alone")))
			return
		var pit := _pit_near()
		if pit == Vector3.INF:
			a.label += "\n" + Lang.t("Выкопай рядом могилу лопатой, по колено и глубже")
			return
		a.list.append(Acts.act(Lang.t("Похоронить"), "@hand", "put", 1.4, func() -> void:
			mine = true
			slot = 0
			v = own
			solo = true
			_spot = Transform3D(global_basis.orthonormalized(), Vector3(pit.x, pit.y, pit.z))
			_pit_y = pit.y
			if e.is_empty():
				e = {"n": who, "w": she, "a": 30, "d": int(Ages.now()), "y": ""}
			_drape_over()
			_go("lower")))

	var _pit_y := INF  # дно ямы, которую выкопал игрок

	func _pit_near() -> Vector3:
		var best := Vector3.INF
		var deep := 0.45
		for r: float in [0.8, 1.4, 2.0, 2.6]:
			for i in 12:
				var o := global_position + Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0)) * r
				var y := G.world.top(o.x, o.z)
				var d := G.world.height(o.x, o.z) - y
				if d > deep:
					deep = d
					best = Vector3(o.x, y, o.z)
		return best

	func _drape_over() -> void:
		if _cloth == null:
			_cloth = Farewell._model(Farewell.shroud(), self)
			_cloth.position.y = 0.03
		_covered()

	## Укрыт весь: под холстом его уже не видно, и ни рука, ни сапог наружу не торчат.
	func _covered() -> void:
		if is_instance_valid(_sk):
			_sk.visible = _cloth == null or _cloth.scale.y < 0.97

	## Чужого несут прочь из деревни, в сторону его дома.
	func _away(from: Vector3) -> Vector3:
		var d := ((own.get("p", from) as Vector3) - (v.p as Vector3)) * Vector3(1, 0, 1)
		if d.length() < 60.0:
			d = (from - (v.p as Vector3)) * Vector3(1, 0, 1)
		d = d.normalized() if d.length() > 1.0 else Vector3.RIGHT
		for i in 13:
			var p: Vector3 = v.p + d.rotated(Vector3.UP, (i + 1) / 2 * 0.4 * (1 if i % 2 else -1)) * 150.0
			if not Ford.crosses(from, p) and G.world.water_level(p.x, p.z) < -900.0:
				return p
		return from + d * 60.0

	## Носилки стоят у стены ближайшего дома.
	func _store(from: Vector3) -> Vector3:
		var best := Vector3.INF
		for d: Vector3 in G.folk.dwellings(v):
			if best == Vector3.INF or d.distance_squared_to(from) < best.distance_squared_to(from):
				best = d
		if best == Vector3.INF:
			return v.fire + Vector3(2.5, 0, 1.0)
		var g := Doorway.of(v, best + Vector3(0, 0.4, 0))
		return (g.way as PackedVector3Array)[-1] + (g.f as Transform3D).basis.x * 1.1 if not g.is_empty() else best + ((v.fire as Vector3) - best).normalized() * 3.6

	func _go(to: String) -> void:
		stage = to
		_t = 0.0
		_from = global_transform

	func _man(part: String) -> Person:
		var q: Variant = hands.get(part)
		if is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Mate:
			var h := ((q as Person).brain as Mate).mourn
			return q if h and is_same(h.rite, self) else null
		return q if is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Hand and is_same(((q as Person).brain as Hand).rite, self) else null

	## Помешали: опускают на землю, где стоят, и расходятся. Потом придут снова.
	var broke := ""  # почему прервались в последний раз: видно в проверках

	func halt(why := "") -> void:
		broke = "%s: %s" % [stage, why]
		if why in ["долго несут", "не собрались", "долго копают"]:
			# Видно в проверках: кто где застрял и куда шёл.
			for part: String in ["front", "rear", "spade"]:
				var q := _man(part)
				if q:
					var to := _end(part == "front") if stage == "call" and part != "spade" else _goal if part == "front" else _spot.origin
					broke += "; %s %s в %.1f м, выше на %.1f, %s, путь %d, вода %s" % [part, q.pname, G.flat(q.global_position).distance_to(G.flat(to)), G.world.top(to.x, to.z) - q.global_position.y, q.state, q._way.size(), G.world.water_level(to.x, to.z) > -900.0]
			broke += "; вырыто %.1f" % _dug
		if stage in ["lie", "left", "broken"]:
			return
		if stage in ["stand", "home"]:
			if stage == "stand" and crew:
				_say()  # могила уже есть: запись закрывают и тогда, когда постоять не дали
			_put_down()
			return
		if stage in ["fill", "cross"] and crew and crew.burial.hands():
			# Отобьются - вернутся и докончат: ни холмик, ни крест сами не встанут.
			_back = [stage, _t, _from]
			_free_hands()
			_rest = 0.0
			stage = "broken"
			return
		if stage in ["fill", "cross", "broken"]:
			_finish()  # он уже в земле: досыплют без нас
			return
		if _laid and not _deck:
			global_position.y = G.world.surface(global_position.x, global_position.z, global_position.y) + 0.05
			rotation.x = 0.0
			rotation.z = 0.0
		elif _bed:
			_bed.visible = false
			_got = false
		_clear()
		_free_hands()
		_rest = 0.0
		stage = "lie"
		slot = -1

	func _clear() -> void:
		for n in _nodes:
			if is_instance_valid(n):
				n.queue_free()
		_nodes.clear()

	func _free_hands() -> void:
		for part: String in hands:
			if is_instance_valid(hands[part]):
				(hands[part] as Person).poles = 0  # и тот, кого уже позвали в бой, руки освободил
			var q := _man(part)
			if q:
				q.poles = 0
				q._carry("")
				Farewell.doff(q, false)
				if q.brain is Mate:
					(q.brain as Mate).mourn = null
				else:
					q.brain.done = true
		hands.clear()

	## Носилки больше не нужны: лежат, где положили, пока на них смотрят.
	func _put_down() -> void:
		_free_hands()
		if _bed:
			var p := _bed.global_position
			_from = _bed.global_transform
			_goal = Vector3(p.x, G.world.top(p.x, p.z) + 0.08, p.z)
		stage = "left"
		_t = 0.0

	func _notification(what: int) -> void:
		if what != NOTIFICATION_PREDELETE:
			return
		if stage != "lie" and G.folk and is_instance_valid(G.folk):
			_free_hands()
		if is_instance_valid(_bed):
			_bed.queue_free()
		for n in _nodes:
			if is_instance_valid(n):
				n.queue_free()

	func _physics_process(dt: float) -> void:
		if _drop < 1.0:
			_fall(dt)
			return
		if stage in ["lie", "broken"]:
			return
		_t += dt
		if stage == "left":
			if _bed and _t < 0.6:
				_bed.global_transform = _from.interpolate_with(Transform3D(Basis(Vector3.UP, _from.basis.get_euler().y), _goal), _t / 0.6)
			elif _bed == null or fmod(_t, 1.0) < dt and Rim.hidden(_goal):
				queue_free()
			return
		var f := _man("front")
		var r := _man("rear")
		var s := _man("spade")
		if mine:
			pass
		elif solo and s == null or not solo and (f == null or stage != "home" and (r == null or slot >= 0 and s == null)) or crew == null and not G.folk._live.has(v.id):
			halt("нет рук: %s %s %s" % [f != null, r != null, s != null])
			return
		match stage:
			"call":
				_dig(s, dt)
				if solo:
					if _dug >= 1.0 and _by(s, _spot * Vector3(0.95, 0, 0.2), 1.6):
						_drape_over()
						_go("lower")
					elif _t > 240.0:
						halt("долго копают")
					return
				if _got and not _laid:
					_shoulder(f)
				if _by(f, _end(true), 0.95) and _by(r, _end(false), 0.95) and (_got or _laid) or not _gate.is_empty() and _in(f) and _in(r):
					_go("carry" if _laid else "lay")
				elif _t > 150.0:
					halt("не собрались")
			"lay":
				_dig(s, dt)
				_lay()
			"carry":
				_dig(s, dt)
				_carry(f, r)
			"lower":
				_lower()
			"fill":
				_fill()
			"cross":
				_raise()
			"stand":
				if _t > 0.4 and _t - dt <= 0.4:
					for q: Variant in hands.values():
						Farewell.doff(q, true)  # шапки долой
				if _t > 9.0 and (solo or mine):
					_say()
					_put_down()  # доску или носилки уберут, когда отвернутся
				elif _t > 9.0:
					_say()
					hands.erase("front")
					_free_hands()
					hands["front"] = f
					_go("home")
			"home":
				if _by(f, _kit, 1.2) or _t > 200.0:
					_put_down()

	func _by(q: Person, p: Vector3, r: float) -> bool:
		return G.flat(q.global_position).distance_to(G.flat(p)) < r

	func _in(q: Person) -> bool:
		return Doorway.inside(_gate, q.global_position) and q._way.is_empty()

	## Где стоит передний или задний, пока тело на земле.
	func _end(front: bool) -> Vector3:
		return global_transform * Vector3(0, 0, -Farewell.GRIP if front else Farewell.GRIP)

	func _litter() -> void:
		if _bed == null:
			_bed = Farewell._model(Farewell.litter(true), G.folk)
		_bed.visible = true

	## Свёрнутые носилки на плече у переднего.
	func _shoulder(q: Person) -> void:
		_litter()
		if not _deal:
			_bed.mesh = Farewell.litter(true)
		_bed.global_transform = q.global_transform * Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0.27, 1.46, 0.0))

	## Расстелили рядом, вдвоём переложили, укрыли.
	func _lay() -> void:
		_litter()
		var side := _from * Transform3D(Basis.IDENTITY, Vector3(0.62, 0.05, 0))
		if not _gate.is_empty():
			var g := _gate.f as Transform3D
			side = Transform3D(g.basis.orthonormalized(), g * Vector3(float(_gate.get("mid", 0.0)), float(_gate.y) + 0.06, clampf(float(_gate.deep) * 0.5, 1.2, 2.2)))
		if _t < 1.0:
			_bed.global_transform = _bed.global_transform.interpolate_with(side, 0.12)
			return
		if _bed.get_parent() != self:
			_bed.mesh = Farewell.litter(false)
			# Узел переезжает на носилки, а тело пока там же, где лежало.
			var b := _body.global_transform
			global_transform = side
			reset_physics_interpolation()
			_body.global_transform = b
			_from = Transform3D(_body.transform)
			_bed.reparent(self, false)
			_bed.transform = Transform3D.IDENTITY
			G.snd.at("place_wood2", side.origin, -10.0)
		var k := smoothstep(1.2, 3.0, _t)
		var to := Transform3D(Basis.IDENTITY.scaled(_body.scale), Vector3(0, 0.03, 0))
		_body.transform = _from.interpolate_with(to, k)
		_body.position.y += sin(k * PI) * 0.22
		if _t > 3.4 and _cloth == null:
			_cloth = Farewell._model(Farewell.shroud(), self)
			_cloth.position.y = 0.03
			_cloth.scale = Vector3(1.0, 0.05, 1.0)
		if _cloth:
			_cloth.scale.y = clampf((_t - 3.4) / 0.9, 0.05, 1.0)
			_covered()
		if _t > 4.8:
			_laid = true
			_go("carry")

	## Носилки между двумя парами рук. Поднимают разом и опускают разом.
	func _between(f: Person, r: Person, k: float) -> void:
		var a := f.global_position
		var b := r.global_position
		var d := (a - b) * Vector3(1, 0, 1)
		if d.length() < 0.6:
			return
		var up := Vector3(0, Farewell.HAND, 0)
		var z := -(a - b).normalized()
		var x := Vector3.UP.cross(z).normalized()
		var to := Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5 + up)
		global_transform = global_transform.interpolate_with(to, k)

	func _carry(f: Person, r: Person) -> void:
		f.poles = 1
		r.poles = -1
		_between(f, r, clampf(0.05 + _t * 0.08, 0.0, 0.6))
		var left := G.flat(f.global_position).distance_to(G.flat(_goal))
		if _t < 0.1 or left < _best - 0.6:
			_best = left if _t >= 0.1 else 1e9
			_stall = 0.0
		elif f._way.is_empty() and r._way.is_empty():
			_stall += get_physics_process_delta_time()
			if _stall > 8.0 and left > 1.2:
				_stall = 0.0
				_best = 1e9
				_lead_out(f, r)
		if slot < 0:
			if _t > 20.0 and Rim.hidden(global_position) or _t > 400.0 and Rim.unseen(global_position):
				_free_hands()
				queue_free()  # унесли
			elif _by(f, _goal, 3.0):
				_goal = _goal + (_goal - (v.p as Vector3)).normalized() * 60.0
			return
		if _by(f, _goal, 0.8) and _by(r, _spot * Vector3(0, 0, Farewell.GRIP), 1.0) and _dug >= 1.0:
			_go("lower")
		elif _t > 420.0:
			halt("долго несут")

	## Встали: яма, канава, плетень. Дальше шаг за шагом прямо, по самой земле, задний за передним.
	func _lead_out(f: Person, r: Person) -> void:
		if not _gate.is_empty() and (Doorway.inside(_gate, f.global_position) or Doorway.inside(_gate, r.global_position)):
			return
		var a := f.global_position
		var d := (_goal - a) * Vector3(1, 0, 1)
		var far := minf(d.length(), 14.0)
		d = d.normalized()
		var row := PackedVector3Array()
		var back := PackedVector3Array()
		var o := a - d * Farewell.GRIP * 2.0
		for i in range(1, ceili(far / 0.7) + 1):
			var p := a + d * minf(far, i * 0.7)
			row.append(Vector3(p.x, G.world.top(p.x, p.z) + 0.05, p.z))
			var q := o + d * minf(far, i * 0.7)
			back.append(Vector3(q.x, G.world.top(q.x, q.z) + 0.05, q.z))
		for e: Array in [[f, row], [r, back]]:
			(e[0] as Person)._gate = {}
			(e[0] as Person)._way = e[1]
			(e[0] as Person)._exit = true

	## Копают загодя: земля растёт кучей рядом, посреди темнеет яма.
	func _dig(s: Person, dt: float) -> void:
		if s == null or slot < 0:
			return
		if _nodes.is_empty():
			if not _by(s, _spot * Vector3(0.95, 0, 0.2), 1.1):
				return
			_lay_out()
			G.snd.at("place_wood2", _nodes[3].global_position, -10.0)
		if _dug >= 1.0 or not _by(s, _spot * Vector3(0.95, 0, 0.2), 1.3):
			return
		_dug = minf(1.0, _dug + dt / 24.0 / _slow)
		var a := _spot * Vector3(0, 0, -0.9)
		var b := _spot * Vector3(0, 0, 0.9)
		var tilt := Basis(Vector3.RIGHT, atan2(G.world.top(a.x, a.z) - G.world.top(b.x, b.z), 1.8))
		_nodes[0].visible = _dug > 0.06
		_nodes[0].global_transform = _spot * Transform3D(tilt * Basis.from_scale(Vector3(lerpf(0.4, 1.0, _dug), 1.0, lerpf(0.4, 1.0, _dug))), Vector3(0, 0.012, 0))
		var h := _spot * Vector3(-1.05, 0, 0)
		h.y = G.world.top(h.x, h.z)
		_nodes[1].visible = _dug > 0.06
		_nodes[1].global_transform = Transform3D(_spot.basis * tilt * Basis.from_scale(Vector3(1.15, 1.5, 0.9) * lerpf(0.25, 1.0, sqrt(_dug))), h)

	func _lower() -> void:
		if mine:
			_into_pit()
			return
		var over := Transform3D(_spot.basis, _spot.origin + Vector3(0, 0.5, 0))
		if _t < 1.4:
			global_transform = _from.interpolate_with(over, smoothstep(0.0, 1.3, _t))
			return
		# Жерди остаются в руках, а его опускают на холсте.
		var y := -smoothstep(1.4, 4.6, _t) * 1.9
		_body.position.y = 0.03 + y
		_cloth.position.y = 0.03 + y
		if _t > 5.0:
			_body.visible = false
			_cloth.visible = false
			_go("fill")

	## Игрок опускает его в яму, которую выкопал сам; земля встаёт обратно, сверху холмик.
	func _into_pit() -> void:
		var bed := Transform3D(_spot.basis, Vector3(_spot.origin.x, _pit_y + 0.03, _spot.origin.z))
		var k := smoothstep(0.0, 2.2, _t)
		global_transform = _from.interpolate_with(bed, k)
		global_position.y += sin(k * PI) * 0.35
		if _t > 3.0:
			if _nodes.is_empty():
				_lay_out()
				_nodes[2].visible = true
				G.snd.at("dig", _spot.origin, -4.0)
			var grow := smoothstep(3.0, 6.0, _t)
			var top := G.world.height(_spot.origin.x, _spot.origin.z)
			_nodes[2].global_transform = Transform3D(_spot.basis * Basis.from_scale(Vector3(1.25, 1.0, 1.05)), Vector3(_spot.origin.x, lerpf(_pit_y, top, grow), _spot.origin.z))
		if _t > 6.2:
			_body.visible = false
			_cloth.visible = false
			_spot.origin.y = G.world.height(_spot.origin.x, _spot.origin.z)
			G.folk.graves.close_pit(_spot.origin)
			e.k = -1
			G.folk.graves.add_lone(e, _spot)
			_clear()
			_go("stand")

	## Яма, куча, холмик и крест: пока не видны, крест лежит рядом.
	func _lay_out() -> void:
		for m: ArrayMesh in [Farewell.pit(), Graves.mound(false), Graves.mound(false), Graves.cross(false)]:
			var n := Farewell._model(m, G.folk)
			n.visible = false
			if _nodes.is_empty():
				n.material_override = Farewell.dark()
				Shade.cast(n, false)
			_nodes.append(n)
		var c := _nodes[3]
		c.visible = true
		c.global_transform = Transform3D(_spot.basis * Basis(Vector3.RIGHT, PI * 0.5), _spot * Vector3(1.5, 0.06, -0.9))

	func _fill() -> void:
		var k := clampf((_t - 1.0) / 9.0, 0.0, 1.0)
		var side := _spot * Transform3D(Basis.IDENTITY, Vector3(1.75, 0, 0.6))
		side.origin.y = G.world.top(side.origin.x, side.origin.z) + 0.06
		global_transform = _from.interpolate_with(side, smoothstep(0.0, 0.9, _t))  # носилки кладут рядом
		_nodes[1].scale = Vector3(1.15, 1.5, 0.9) * maxf(0.02, 1.0 - k)
		_nodes[1].visible = k < 0.97
		_nodes[0].visible = k < 0.6
		_nodes[2].visible = k > 0.05
		_nodes[2].global_transform = _mound(maxf(0.05, k))
		if k >= 1.0:
			_go("cross")

	## Холмик там же и такой же, каким его потом нарисует кладбище.
	func _mound(k: float) -> Transform3D:
		var f := Graves.heap(v, e, _spot, slot)
		return f * Transform3D(Basis.from_scale(Vector3(lerpf(0.5, 1.0, k), k, lerpf(0.5, 1.0, k))), Vector3.ZERO)

	func _raise() -> void:
		var c := _nodes[3]
		if _t < 0.05:
			_from = c.global_transform
		if not c.is_in_group("bench"):
			c.add_to_group("bench")  # его и вколачивают, см. Toil.vain
		c.global_transform = _from.interpolate_with(Graves.post(v, e, _spot, slot), smoothstep(0.2, 1.6, _t))
		if _t > 4.0:
			_finish()

	## Могила готова: дальше она на общей сетке кладбища.
	func _finish() -> void:
		if _nodes.size() > 3 and _nodes[3].is_in_group("bench"):
			_nodes[3].remove_from_group("bench")
		if crew or mine:
			_spot.origin.y = G.world.top(_spot.origin.x, _spot.origin.z)
			G.folk.graves.add_lone(e, _spot)
			_clear()
			_go("stand")
			return
		e.k = slot
		var y: Graves.Rows = G.folk.graves.yards.get(v.id)
		if y:
			y.redo()
			_clear()
		else:
			for i in 2:
				_nodes[i].visible = false
			host._kept.append([v.id, _nodes.duplicate()])
			_nodes.clear()
		slot = -1
		e = {}
		_go("stand")

	func _say() -> void:
		if crew:
			rec.at = G.arr(_spot.origin)
			crew.burial.said(rec)
			crew.burial.over(rec)
			return
		if v.get("seen", false):
			if aged:
				G.say((Lang.t("%s: %s дожила свой век, её проводили всей деревней") if she else Lang.t("%s: %s дожил свой век, его проводили всей деревней")) % [v.name, who])
			else:
				G.say(Lang.t("%s: похоронили, %s") % [v.name, who])

	func _arm(kind: String) -> String:
		if kind == "shovel" and _slow > 1.0:
			return ""  # лопаты с собой нет: руками и чем придётся
		return Folk.arm(v, kind)

	## Куда идти этому человеку сейчас.
	func lead(part: String, b: Hand, q: Person, dt: float) -> Array:
		match part:
			"front":
				if stage == "call" and not _got:
					if not _by(q, _kit, 1.2):
						return b.walk(q, _kit, 1.8)
					b.task = "lift"
					b.t += dt
					if b.t > 1.4:
						_got = true
						G.snd.at("place_wood2", q.global_position, -10.0)
					return b.look(q, _kit)
				if stage in ["stand", "home"]:
					# Носилки сворачивают и относят, откуда взяли.
					q.poles = 0
					if b.t < 100.0:
						if not _by(q, global_position, 1.3):
							return b.walk(q, global_position, 1.3)
						b.task = "lift"
						b.t = 100.0 if b.t > 2.6 else b.t + dt
						return b.look(q, global_position)
					_shoulder(q)
					return b.walk(q, _kit, 1.4) if stage == "home" else b.look(q, _spot.origin)
				return _bearer(b, q, true)
			"rear":
				if stage in ["fill"]:
					b.task = "dig"
					b.tool = _arm("shovel")
					q.poles = 0
					return b.near(q, _spot * Vector3(-0.9, 0, 0.95), 0.6, _spot * Vector3(0, 0, 0.2))
				if stage in ["cross", "stand"]:
					return b.look(q, _spot.origin)
				return _bearer(b, q, false)
			"spade":
				if stage in ["call", "lay", "carry"]:
					if _nodes.is_empty():
						q._bear("stick")
						q._load.visible = true
						return b.walk(q, _spot * Vector3(0.95, 0, 0.2), 1.7)
					q._load.visible = false
					if _dug < 1.0:
						b.task = "dig"
						b.tool = _arm("shovel")
						return b.near(q, _spot * Vector3(0.95, 0, 0.2), 0.9, _spot.origin)
					return b.near(q, _spot * Vector3(1.8, 0, 1.2), 0.8, _spot.origin)
				if stage == "fill":
					b.task = "dig"
					b.tool = _arm("shovel")
					return b.near(q, _spot * Vector3(-1.7, 0, -0.4), 0.7, _spot * Vector3(-0.6, 0, 0))
				if stage == "cross":
					b.task = "build" if _t > 1.6 else "lift"
					b.tool = _arm("hammer") if _t > 1.6 else ""
					return b.near(q, _spot * Vector3(0.55, 0, -1.55), 0.7, _spot * Vector3(0, 0, -1.12))
				return b.look(q, _spot.origin)
		# Соседи: сперва собираются поодаль, потом идут следом и стоят вокруг.
		var i := int(part.substr(1))
		if stage in ["call", "lay"]:
			var p := _from.origin if _gate.is_empty() else (_gate.way as PackedVector3Array)[-1]
			var a := i * 1.1 + 0.5
			return b.near(q, p + Vector3(cos(a), 0, sin(a)) * 3.4, 1.2, p)
		if stage == "carry":
			if slot < 0:
				return b.look(q, global_position)
			var p := global_transform * Vector3((i % 2) * 1.3 - 0.65, 0, 3.0 + i / 2 * 1.3)
			return b.walk(q, p, 1.6 if G.flat(p - q.global_position).length() > 1.6 else Farewell.PACE) if G.flat(p - q.global_position).length() > 0.7 else b.look(q, global_position)
		return b.near(q, _spot * Vector3(1.9 - i * 1.25, 0, 2.3 + (i % 2) * 0.4), 0.8, _spot.origin)

	func _bearer(b: Hand, q: Person, front: bool) -> Array:
		if stage == "call":
			if not _gate.is_empty():
				# В доме: сперва задний, он пройдёт вглубь, за ним передний.
				if Doorway.inside(_gate, q.global_position):
					return b.look(q, global_position)
				if front and not _in(_man("rear")):
					return b.near(q, (_gate.way as PackedVector3Array)[-1], 1.0, global_position)
				var foot := (_gate.way as PackedVector3Array)[-1]
				if not _by(q, foot, 0.8):
					return b.walk(q, foot, 1.6)
				q._gate = _gate
				q._way = Doorway.back(_gate)
				q._way.append((_gate.f as Transform3D) * Vector3(float(_gate.get("mid", 0.0)) + (0.0 if front else 0.4), float(_gate.y) + 0.02, 1.0 if front else maxf(2.0, float(_gate.deep) - 0.6)))
				q._exit = true
				return [Vector3.ZERO, 0.0]
			return b.near(q, _end(front), 0.7, global_position)
		if stage == "lay":
			b.task = "lift"
			return b.look(q, global_position)
		if stage == "carry":
			if not _gate.is_empty() and Doorway.inside(_gate, q.global_position):
				if front or _out == 1 and G.flat(q.global_position).distance_to(G.flat(_man("front").global_position)) > 2.5:
					q._gate = _gate
					q._way = Doorway.out(_gate, q.global_position)
					q._exit = true
					_out = 1
				return b.look(q, global_position)
			if front:
				var r := _man("rear")
				if _t < 1.2 or G.flat(q.global_position).distance_to(G.flat(r.global_position)) > 3.7:
					return b.hold(q, r.global_position)
				if _by(q, _goal, 0.5):
					return b.hold(q, r.global_position)
				return b.walk(q, _goal, Farewell.PACE)
			var f := _man("front")
			var d := (q.global_position - f.global_position) * Vector3(1, 0, 1)
			var to := f.global_position + d.normalized() * Farewell.GRIP * 2.0
			if slot >= 0 and _by(f, _goal, 0.8):
				to = _spot * Vector3(0, 0, Farewell.GRIP)
			var gap := G.flat(to - q.global_position).length()
			return b.walk(q, to, clampf(gap * 2.0, 0.5, 1.7)) if gap > 0.18 else b.look(q, f.global_position)
		if stage == "lower":
			return b.hold(q, _spot.origin) if front else b.look(q, _spot.origin)
		q.poles = 0
		return b.look(q, _spot.origin)


## Тело под взглядом: имя, а для одинокого игрока - и дело.
class Lying extends StaticBody3D:
	var rite: Rite

	func hail(a: Acts) -> void:
		if is_instance_valid(rite):
			rite.hail(a)


## Один из провожающих.
class Hand extends Brain:
	var rite: Rite
	var part := ""
	var t := 0.0

	func _init() -> void:
		polite = true

	func label(q: Person) -> String:
		var s := Lang.t("провожает покойного")
		if is_instance_valid(rite) and part == "spade":
			s = Lang.t("копает могилу")
		elif part in ["front", "rear"]:
			s = Lang.t("несёт покойного")
		return "%s, %s" % [q.pname, s]

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func hurt(_q: Person, _who: Node3D) -> void:
		if is_instance_valid(rite):
			rite.halt("ударили")

	func drive(q: Person, dt: float) -> Array:
		task = ""
		tool = ""
		bound = Vector3.INF
		if not is_instance_valid(rite) or rite.is_queued_for_deletion() or rite.stage == "lie":
			q.poles = 0
			done = true
			return [Vector3.ZERO, 0.0]
		return rite.lead(part, self, q, dt)

	var _slow := 0.0  # с: место рядом, а не подойти

	func walk(q: Person, p: Vector3, sp: float) -> Array:
		var v := Brain.to(q, p)
		if v.length() < 3.5 and v.length() > 0.3:
			_slow += q.lived
			if _slow > 5.0:
				# Мешает соседний крест, куча земли, плетень: протискивается боком.
				_slow = 0.0
				q._gate = {}
				q._way = PackedVector3Array()
				var o := q.global_position
				if absf(G.world.top(o.x, o.z) - o.y) < 0.9:
					# По самой земле, шаг за шагом: на крутом берегу прямая ушла бы в склон, и оттуда выталкивало бы назад.
					var n := maxi(1, ceili(v.length() / 0.4))
					for i in range(1, n + 1):
						var c := o.lerp(p, float(i) / n)
						q._way.append(Vector3(c.x, G.world.top(c.x, c.z) + 0.04, c.z))
				else:
					q._way.append(Vector3(p.x, o.y, p.z))  # на полу или на мостках
				q._exit = true
				q._pause = 0.0
				return [Vector3.ZERO, 0.0]
		else:
			_slow = 0.0
		bound = p if v.length() > 8.0 else Vector3.INF
		return [v.normalized(), sp]

	func look(q: Person, p: Vector3) -> Array:
		var d := (p - q.global_position) * Vector3(1, 0, 1)
		if d.length() > 0.2:
			q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), q.lag(0.12))
		return [Vector3.ZERO, 0.0]

	## Спиной к ноше.
	func hold(q: Person, p: Vector3) -> Array:
		return look(q, q.global_position * 2.0 - p)

	func near(q: Person, p: Vector3, r: float, at: Vector3) -> Array:
		if G.flat(q.global_position).distance_to(G.flat(p)) > r:
			task = ""
			tool = ""
			return walk(q, p, 1.5)
		return look(q, at)
