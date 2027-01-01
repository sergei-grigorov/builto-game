class_name Lighter
extends Node3D
## Судовая шлюпка с командой: её спускают с борта на талях, гребут к берегу и оставляют на песке. Обратно - люди садятся,
## гребут к судну, шлюпку поднимают на борт. Нет шлюпки или нечем её поднимать - вяжут плот и потом бросают его на воде.

const SEATS := 6
const ROW := 2.7  # м/с на вёслах
const HANG := 3.2  # сколько спускают или поднимают, с

var s: Squad
var men: Array = []  # записи людей из команды
var me := false  # игрок тоже в шлюпке
var back := false
var land := Vector3.ZERO  # куда сходят люди
var errand: Dictionary = {}  # груз на другое судно: {to, id, n, fetch}
const LOAD := 420.0  # сколько груза берёт шлюпка, кг

var freight: Array = []  # груз лагеря для трюма: [[вещь, сколько], ...]
var boxes: Array = []  # бочонки и ящики вместе с тем, что в них: [{id, load, own, st}, ...]; st - сама запись, у тары игрока
var trip := false  # рейс с грузом: туда и обратно, без высадки команды
var crowd: Array = []  # рядовые в шлюпке, см. Passage
var oar: Array = []  # рядовые на вёслах, если старших в ней нет
var at_ship := true
var shuttle := false  # возит рядовых с берега, пока все не на борту
var _dolls: MeshInstance3D = null
var _all: Array = []  # кто закреплён за шлюпкой, пока гребёт часть людей
var _pile: Node3D = null
var slot := 0  # которая по счёту: чтобы не стояли друг на друге
var _t := 0.0
var _step := "lower"
var _way: Array = []
var raft: Dictionary = {}  # связка брёвен вместо шлюпки
var kedge: Kedge = null  # везёт верп, а не людей на берег
var _own: Vehicle = null  # настоящая шлюпка с палубы, пока ею пользуются, на палубе её нет
var _wake := 0.0


## own - настоящая шлюпка, null - базовая, словарь - связка брёвен.
static func launch(q: Squad, who: Array, at: Vector3, k: int, craft: Variant) -> Lighter:
	var b := Lighter.new()
	if craft is Build.Piece:
		craft = Boats.unship(q.vessel, craft)
	var own := craft as Vehicle if craft is Vehicle else null
	if craft is Dictionary:
		b.raft = craft
	b.s = q
	b.men = who
	b.land = at
	b.slot = k
	b._own = own
	b._dress(own)
	G.folk.add_child(b)
	b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if is_instance_valid(q.vessel):
		b._put(b._side(1.0), q.vessel.global_rotation.y)  # сразу у борта: люди садятся в неё в тот же миг
	if own:
		own.visible = false
		own.remove_meta("raw")  # спрятана нарочно: сама не откроется
	return b


## Вид, места и осадка: своя лодка игрока или базовая шлюпка.
func _dress(own: Vehicle) -> void:
	if not raft.is_empty():
		add_child(Rafting.craft(raft))
		_len = 4.0
		for z: float in [-1.2, 0.0, 1.1]:
			for x: float in [-0.48, 0.48]:
				_seats.append([Vector3(x, 0.40, z), z < -1.0])
		return
	var parts: Array = own.parts if own else Rowing.base()
	var turn := Transform3D.IDENTITY if own else Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	var low := 0.0
	for p: Build.Piece in parts:
		if p.data.get("form", "") == "keel":
			low = (turn * p.xf).origin.y - Shaped.KEEL.x * 0.5
	turn = Transform3D(Basis.IDENTITY, Vector3(0, 0.12 - Rowing.draft(parts) - low, 0)) * turn
	var body := Node3D.new()
	body.transform = turn
	add_child(body)
	if own:
		Rowing.copy(own, body)
	else:
		var m := Squad.boat_node()
		m.transform = turn.affine_inverse() * Transform3D(Basis.IDENTITY, turn.origin)
		body.add_child(m)
	_oars = Rowing.hull(self, parts, turn)
	_seats = Rowing.seats(parts, turn)
	_len = own._len if own else 5.6


var _late := 0.0
var _oars: Array[Rowing] = []
var _seats: Array = []
var _len := 5.6


## Сколько человек берёт такая шлюпка.
static func room(craft: Variant) -> int:
	if craft is Dictionary:
		return SEATS
	if craft is Build.Piece:
		return Boats.room((craft as Build.Piece).data.kind)
	var own := craft as Vehicle if craft is Vehicle else null
	return clampi(Rowing.seats(own.parts if own else Rowing.base(), Transform3D.IDENTITY).size(), 2, 16)


## У борта судна со стороны берега: k от 0 (у воды) до 1 (вровень с палубой).
func _side(k: float) -> Vector3:
	return _beside(s.vessel, land, k if raft.is_empty() else 0.0)


func _beside(v: Vehicle, from: Vector3, k: float) -> Vector3:
	var d := (from - v.global_position) * Vector3(1, 0, 1)
	var right := v.global_basis.x * Vector3(1, 0, 1)
	right = right.normalized() * (1.0 if right.dot(d) >= 0.0 else -1.0)
	var fw := (-v.global_basis.z * Vector3(1, 0, 1)).normalized()
	var p := v.global_position + right * (v._wide * 0.5 + 1.5) + fw * ((slot - 0.5) * 6.0)
	var l := G.water.level(p)
	p.y = (l if l > -900.0 else v.global_position.y) - 0.12 + k * clampf(v._len * 0.14, 1.0, 4.5)
	return p


const SHOAL := 0.55  # м: мельче этого шлюпка садится на песок
const NEAR := 4.5  # м: отсюда в неё уже лезут
const CALL := 14.0  # м: а отсюда к ней добираются вброд, когда ждать больше некого


## Подойти к месту у борта и развернуться вдоль него, а не оказаться там разом: вместе со шлюпкой переставляло и людей. true - уже там.
func _nestle(to: Vector3, yaw: float, dt: float) -> bool:
	var there := global_position.distance_to(to) < 0.25 and absf(angle_difference(global_rotation.y, yaw)) < 0.06
	if there or _t > 9.0:
		return true
	global_transform = Transform3D(Basis(Vector3.UP, rotate_toward(global_rotation.y, yaw, dt * 0.9)), global_position.move_toward(to, dt * 1.2))
	return false


func _shore() -> Vector3:
	var w := Squad.bank_of(land, 40.0)
	if w == Vector3.INF:
		w = land
	var d := ((land - s.vessel.global_position) * Vector3(1, 0, 1)).normalized()
	var p := w + d.cross(Vector3.UP) * (slot * 3.2 - 1.6)
	# Место рядом бывает и по грудь, и глубже: к песку подходят, пока под шлюпкой есть вода, иначе к ней пришлось бы плыть.
	var up := (land - p) * Vector3(1, 0, 1)
	for i in int(minf(up.length(), 14.0) / 0.5):
		var o := p + up.normalized() * 0.5
		if Seaway.depth(o) < SHOAL:
			break
		p = o
	return p


func recall() -> void:
	back = true
	_step = "board"
	_t = 0.0
	for m: Dictionary in men:
		var q := s.person(m)
		if q:
			s._free(q)
	_fetch()


var wet := 0  # бочонков с пресной водой в шлюпке


## Перед отходом двое-трое с бочонками идут за пресной водой, если на судне её мало, а на берегу она рядом.
func _fetch() -> void:
	if at_ship or trip or not errand.is_empty() or s.alert != "" or wet > 0:
		return
	var from := s.stock.spring_near(global_position)
	if from == Vector3.INF:
		return
	from.y = G.world.top(from.x, from.z)
	var n := 0
	for m: Dictionary in men:
		var q := s.person(m)
		if n >= 3 or q == null or m.has("held") or q.global_position.distance_to(from) > 120.0:
			continue
		n += 1
		q._get_up()
		var fill := Freight._step(from, "lift", 3.0, "keg", func() -> void: G.snd.at("splash1", from, -6.0))
		var put_ := Freight._step(global_position, "lift", 0.6, "keg", func() -> void:
			wet += 1
			_show_pile(), Callable(), 3.6)  # лодка на плаву у кромки: ближе с берега не подойти, бочонок подают с воды
		fill.wet = true
		put_.wet = true
		q._steps = [fill, put_]
		q._on = false
		q._left = 0.0


static func _wets(q: Person) -> bool:
	return not q._steps.is_empty() and q._steps[0].has("wet")


func weight() -> float:
	var w := 0.0
	for q: Array in freight:
		w += Items.weight({"id": q[0], "n": 1}) * int(q[1])
	for b: Dictionary in boxes:
		w += Tare.weight(b.id, b.load)
	return w


func laden() -> bool:
	return not freight.is_empty() or not boxes.is_empty()


## Всё, что в ней везут, россыпью: вещь -> сколько, и сама тара тоже. Тару самого игрока не считают: она не запас.
func all_in() -> Dictionary:
	var out := {}
	var ours := boxes.filter(func(b: Dictionary) -> bool: return not b.own)
	for q: Array in freight + ours.map(func(b: Dictionary) -> Array: return [b.id, 1]):
		out[q[0]] = int(out.get(q[0], 0)) + int(q[1])
	for b: Dictionary in ours:
		for id: String in b.load:
			out[id] = int(out.get(id, 0)) + int(b.load[id])
	return out


## Поставить тару вместе с тем, что в ней. st - её запись, если это тара самого игрока: в ней всё до последней царапины его.
func put_box(kind: String, load: Dictionary, st := {}) -> void:
	boxes.append({"id": kind, "load": load, "own": not st.is_empty(), "st": st})
	_show_pile()


## Положить в шлюпку. Возвращает, сколько не влезло.
func put(id: String, n: int) -> int:
	var one := maxf(0.05, Items.weight({"id": id, "n": 1}))
	var k := mini(n, maxi(0, int((LOAD - weight()) / one)))
	if k <= 0:
		return n
	var old := freight.filter(func(q: Array) -> bool: return q[0] == id)
	if old.is_empty():
		freight.append([id, k])
	else:
		old[0][1] = int(old[0][1]) + k
	_show_pile()
	return n - k


## Груз виден: бочонки и ящики из лагеря стоят между банками, остальное лежит само собой.
func _show_pile() -> void:
	if _pile:
		_pile.queue_free()
		_pile = null
	if not laden() and wet == 0:
		return
	_pile = Node3D.new()
	add_child(_pile)
	Burden.aboard(_pile, freight + boxes.map(func(b: Dictionary) -> Array: return [b.id, 1]) + ([["keg", wet]] if wet > 0 else []))


## Взять из шлюпки на берегу.
func pick(id: String, n: int) -> void:
	for q: Array in freight:
		if q[0] == id:
			q[1] = int(q[1]) - n
	freight = freight.filter(func(q: Array) -> bool: return int(q[1]) > 0)


var _bring := false  # идёт за грузом с судна, а не с грузом


## Набрать с судна в шлюпку, сколько поднимет.
func _draw() -> void:
	for e: Variant in Tare.aboard(s.vessel) + Tare.afoot(s.vessel):
		# Ящики, бочонки и тюки едут целиком, вместе с тем, что в них.
		var st := Tare.of(e)
		if weight() + Items.weight(st) > LOAD:
			continue
		put_box(st.id, Tare.inside(st), st if Ration.his(st) else {})
		Tare.unstow(s.vessel, e)
	var all := Stowage._apart(s.vessel)  # ящик, что не вошёл, ждёт следующей ходки
	for id: String in all:
		var n := mini(int(all[id]), int((LOAD - weight()) / maxf(0.05, Items.weight({"id": id, "n": 1}))))
		if n > 0 and Stowage._take(s.vessel, id, n):
			put(id, n)
	G.snd.at("place_wood2", global_position, -4.0)


## Отвезти груз на судно или, bring, привезти оттуда: гребут двое-трое, остальные продолжают носить.
func haul(who: Array, bring := false) -> void:
	_bring = bring
	_all = men
	men = who
	trip = true
	me = false
	recall()


var _calls := 0  # сколько раз ждали заново, когда у шлюпки не было никого
var _alone := false  # грести некому


## Гребцов не стало: лежит на песке, а с глаз долой - команда забрала её к себе.
func forsake() -> void:
	_alone = true
	_step = "land"
	men = []
	s.boats.erase(self)


func _physics_process(dt: float) -> void:
	if _alone and not Brain.seen(global_position + Vector3(0, 0.5, 0), 160.0):
		_drop()
		return
	if not is_instance_valid(s.vessel) or s.vessel.lost or s.vessel.sunk:
		_drop()
		return
	_t += dt
	for i in _oars.size():
		_oars[i].active = _step == "carry" and i < 2 or _step in ["row", "home"] and i * 2 < men.size() + crowd.size()
	var mate: Vehicle = null
	if not errand.is_empty():
		mate = (errand.to as Squad).vessel
		if mate == null or not is_instance_valid(mate):
			errand.to = s
			mate = s.vessel
		land = mate.global_position
	match _step:
		"wait":
			_put(_side(1.0), s.vessel.global_rotation.y)
			if s.vessel.linear_velocity.length() < 0.9 or _t > 25.0:
				_step = "lower"
				_t = 0.0
		"swap":
			if not _moored:
				_moored = _nestle(_beside(mate, s.vessel.global_position, 0.0), mate.global_rotation.y, dt)
				_t = _t if not _moored else 0.0
				return
			_put(_beside(mate, s.vessel.global_position, 0.0), mate.global_rotation.y)
			if _t > 3.5:
				if errand.fetch:
					errand.n = int(errand.n) - Hold.take_many(mate, errand.id, int(errand.n))
				else:
					_unload(errand.to)
				_go("home", _side(0.0))
		"lower":
			if _late < 14.0 and men.any(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m).boarding != null):
				_t = 0.0  # ждут, пока все перелезут в шлюпку
				_late += dt
			var k := 1.0 - smoothstep(0.0, HANG, _t)
			_put(_side(k), s.vessel.global_rotation.y)
			if _t > HANG:
				_go("row", _shore() if mate == null else _beside(mate, s.vessel.global_position, 0.0))
				G.snd.any("splash", 3, global_position, -4.0)
		"row":
			if mate:
				if _way.is_empty() or global_position.distance_to(_beside(mate, s.vessel.global_position, 0.0)) < 1.8:
					_step = "swap"
					_t = 0.0
					G.snd.at("place_wood2", global_position, -6.0)
					return
				_way[-1] = _beside(mate, s.vessel.global_position, 0.0)
			if _way.is_empty() and kedge:
				kedge.dropped(global_position)
				_go("home", _side(0.0))
				return
			if _way.is_empty() and shuttle:
				s.passage.fetched(self)
				return
			if _way.is_empty():
				_step = "land"
				_t = 0.0
				at_ship = false
				_out()
				return
			_move(_way[0], dt)
		"sit", "carry":
			s.passage.drive(self, dt)
		"land":
			pass  # лежит на песке и ждёт
		"board":
			# Ждём, пока все подойдут к шлюпке.
			var here := 0
			for m: Dictionary in men:
				var q := s.person(m)
				if q != null and _wets(q) and _t < 110.0:
					continue  # ещё несёт воду
				if q != null and q.boarding != null and _t < 60.0:
					continue  # ещё сходит на берег: пусть встанет на ноги, без него не отойдут
				if q == null or _t > (14.0 if m.has("held") or trip or not errand.is_empty() else 45.0) or q.global_position.distance_to(global_position) < 3.6:
					here += 1
			if here == men.size():
				if trip:
					# Гребут те, кто уже у шлюпки: отставший не бредёт за ней по воде, а носит дальше и гребёт в другой раз.
					var ready := men.filter(func(m: Dictionary) -> bool: return s.person(m) == null or m.has("held") or s.person(m).boarding == null and s.person(m).global_position.distance_to(global_position) < NEAR)
					if ready.is_empty() and _calls < 4 or ready.size() < mini(2, men.size()) and _t < 30.0:
						_calls += 1 if ready.is_empty() else 0
						_t = 0.0 if ready.is_empty() else _t
						return
					_calls = 0
					if not ready.is_empty():
						men = ready
				elif errand.is_empty():
					# Кто не дошёл, того возьмут следующей ходкой: по воздуху в шлюпку не попадают.
					var all := men.size()
					var by := func(far: float) -> Array: return men.filter(func(m: Dictionary) -> bool: return s.person(m) == null or m.has("held") or s.person(m).boarding == null and s.person(m).global_position.distance_to(global_position) < far)
					var here_: Array = by.call(NEAR)
					# Гребцы ушли бы к судну одни, а люди стоят в десяти шагах по грудь в воде: такие лезут в шлюпку оттуда, см. Boarding.join.
					if here_.size() < all:
						here_ = by.call(CALL)
					if here_.is_empty() and all > 0 and not me and _calls < 4:
						_calls += 1
						_t = 0.0  # пустой не уходит: на судне никого не прибавится, а гребцы останутся на берегу
						return
					_calls = 0
					men = here_
					s.passage.late = s.passage.late or men.size() < all
				if me and G.player.global_position.distance_to(global_position) < 25.0:
					_take_me()
				else:
					me = false
				_go("home", _side(0.0))
		"home":
			if _way.is_empty() or global_position.distance_to(_side(0.0)) < 1.6:
				_step = "raise"
				_t = 0.0
				return
			_way[-1] = _side(0.0)
			_move(_way[0], dt)
		"raise":
			if not _moored:
				_moored = _nestle(_side(0.0), s.vessel.global_rotation.y, dt)
				_t = _t if not _moored else 0.0
				return
			_put(_side(smoothstep(0.0, HANG, _t)), s.vessel.global_rotation.y)
			if _t > HANG:
				if trip:
					_step = "stow"
					_t = 0.0
					return
				_aboard()
				return
		"stow":
			# Подняли вместе с грузом: сносят в трюм.
			_put(_side(1.0), s.vessel.global_rotation.y)
			if _t > 5.0:
				if _bring:
					_draw()
				else:
					_stow_freight()
				_step = "lower"
				_t = 0.0
				back = false
	if me and G.player.dead:
		_free_me(G.player.global_position)  # умер в шлюпке: очнётся на берегу, а не на вёслах
	if me and _step != "land" and _step != "board":
		var p := G.player
		var to := Vector3(0, 0.30, _len * 0.34)
		_me_at = _me_at.move_toward(to, dt * maxf(2.0, _me_at.distance_to(to)))
		p.global_position = global_transform * _me_at
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()


var _moored := false  # уже стоит вдоль борта


func _go(step: String, to: Vector3) -> void:
	_step = step
	_t = 0.0
	_moored = false
	# По воде в обход мыса, а если рядом - напрямик.
	_way = Seaway.path(global_position, to, 0.5) if global_position.distance_to(to) > 14.0 else []
	if _way.is_empty() or (_way[-1] as Vector3).distance_to(to) > 1.0:
		_way.append(to)


func _move(to: Vector3, dt: float) -> void:
	to = Tender.skirt(global_position, to, s.vessel)
	var d := (to - global_position) * Vector3(1, 0, 1)
	if d.length() < (1.0 if _way.size() < 2 else 2.4):
		_way.pop_front()
		return
	var v := d.normalized() * (ROW if raft.is_empty() else 1.9) * (0.6 + 0.4 * absf(sin(_t * 2.2)))
	var p := global_position + v * dt
	var l := G.water.level(p)
	p.y = (l if l > -900.0 else G.world.top(p.x, p.z) + 0.25) - 0.12
	_put(p, lerp_angle(global_rotation.y, atan2(-v.x, -v.z), 1.0 - exp(-dt * 2.2)))
	_wake -= dt
	if _wake < 0.0:
		_wake = 1.45
		G.snd.any("splash", 3, p, -16.0)


var _launched := false


func _put(p: Vector3, yaw: float) -> void:
	if _launched and is_inside_tree():
		p = Tender.glide(global_position, p, get_physics_process_delta_time())
	_launched = true
	global_transform = Transform3D(Basis(Vector3.UP, yaw), p)


## Место в шлюпке; пусто - человек ходит сам.
func seat(m: Dictionary) -> Array:
	if _step in ["land", "board"]:
		return []
	var i := men.find(m)
	if i < 0 or _seats.is_empty():
		return []
	var a: Array = _seats[i % _seats.size()]
	var row: bool = a[1] and _step in ["row", "home", "carry"]
	return [global_transform * ((a[0] as Vector3) - Vector3(0, 0.10, 0)), global_rotation.y + Rowing.face(a), row]


## Рядовые в шлюпке: простые фигуры на свободных банках.
func doll() -> void:
	if is_instance_valid(_dolls):
		_dolls.queue_free()
	_dolls = null
	var n := oar.size() + crowd.size()
	if n == 0 or _seats.is_empty():
		return
	var u := Shaped.Soup.new()
	var from := men.size()
	for i in n:
		var a: Array = _seats[mini(from + i, _seats.size() - 1)]
		Skiff.figure(u, (a[0] as Vector3) - Vector3(0, 0.10, 0) + Vector3(0, 0, 0.35 * maxi(0, from + i - _seats.size() + 1)), Rowing.face(a), false, i + slot)
	_dolls = MeshInstance3D.new()
	_dolls.mesh = Shaped.to_mesh(u)
	_dolls.material_override = G.mat("solid")
	add_child(_dolls)


func _stow_freight() -> void:
	var names: Array[String] = []
	for b: Dictionary in boxes:
		# Тару из лагеря поднимают на борт целиком. Не встаёт в трюм - вещи из неё кладут в ту, что там есть.
		if Tare.board(s.vessel, b.st if b.own else {"id": b.id, "n": 1, "load": Tare.load_of(b.load)}):
			names.append(Lang.low(Items.title(b.id)))
			continue
		if b.own:
			# Ящик игрока не разбирают: не встал в трюм - стоит на палубе.
			G.loose.spawn(b.st, s.vessel.global_transform * Transform3D(Basis.IDENTITY, Mate.on_deck(s.vessel, Vector3(0.6, 0, s.vessel._len * 0.1)) + Vector3(0, Cargo.size(b.id).y * 0.5 + 0.05, 0)), s.vessel.linear_velocity)
			names.append(Lang.low(Items.title(b.id)))
			continue
		s.add(b.id, 1)
		for id: String in b.load:
			freight.append([id, int(b.load[id])])
	boxes.clear()
	if freight.is_empty():
		_show_pile()
		G.snd.at("place_wood2", global_position, -4.0)
		G.say(Lang.t("В трюм: ") + ", ".join(names), "ok")
		return
	var who := men.filter(func(m: Dictionary) -> bool: return s.person(m) != null and not m.has("tote"))
	if not who.is_empty() and s.vessel.global_position.distance_to(G.player.global_position) < 90.0:
		# На глазах каждый берёт свою долю и несёт в трюм, см. Mate._tote.
		for q: Array in freight:
			names.append("%s %d" % [Lang.low(Items.title(q[0])), int(q[1])])
		var each := maxi(1, who.size() / maxi(1, freight.size()))
		for i in freight.size():
			var team := who.slice(i * each, (i + 1) * each) if i < freight.size() - 1 else who.slice(i * each)
			var n := int(freight[i][1])
			for k in team.size():
				var part := ceili(float(n) / (team.size() - k))
				if part > 0:
					team[k].tote = [freight[i][0], part]
				n -= part
			freight[i][1] = n
		freight = freight.filter(func(q: Array) -> bool: return int(q[1]) > 0)
		if freight.is_empty():
			_show_pile()
			G.say(Lang.t("В трюм: ") + ", ".join(names), "ok")
			return
		names.clear()
	var kept := 0
	for q: Array in freight:
		var left := Hold.stow(s.vessel, q[0], int(q[1]))
		if left < int(q[1]):
			names.append("%s %d" % [Lang.low(Items.title(q[0])), int(q[1]) - left])
		if left > 0:
			s.add(q[0], left)
			kept += left
	freight.clear()
	_show_pile()
	G.snd.at("place_wood2", global_position, -4.0)
	if not names.is_empty():
		G.say(Lang.t("В трюм: ") + ", ".join(names), "ok")
	if kept > 0:
		s.hold_full = true
		G.say(Lang.t("Трюм полон, остальное осталось в лагере"), "bad")


func _out() -> void:
	var d := ((land - global_position) * Vector3(1, 0, 1)).normalized()
	# Сходят тут же, где шлюпка ткнулась в берег, а не за десять шагов от неё.
	var dry := land
	for k in int(G.flat(land - global_position).length()):
		if Seaway.depth(global_position + d * (k + 1.0)) < 0.35:
			dry = global_position + d * (k + 1.0)
			break
	for i in men.size():
		var q := s.person(men[i])
		if q == null:
			continue
		var p := dry + d.cross(Vector3.UP) * ((i % 3 - 1) * 1.3) + d * (i / 3) * 1.3
		p.y = G.world.top(p.x, p.z) + 0.1
		Boarding.send(q, p, null, null, Callable(), self)
	if me:
		var p := land
		for o: Vector3 in [d.cross(Vector3.UP) * -2.4, d.cross(Vector3.UP) * 2.4, d * 1.8, Vector3.ZERO]:
			if Seaway.depth(land + o) < 0.2:
				p = land + o  # на сушу, а не в воду за мысом
				break
		_free_me(Vector3(p.x, G.world.top(p.x, p.z) + 0.2, p.z))
	if trip:
		trip = false
		men = _all
	G.snd.at("thud", global_position, -8.0)


## Груз из шлюпки в трюм.
func _unload(to: Squad) -> void:
	var left := Hold.stow(to.vessel, errand.id, int(errand.n))
	if left > 0:
		to.add(errand.id, left)
	G.say(Lang.t("«%s»: приняли груз, %s, %d") % [G.folk.fleet.title(to), Lang.low(Items.title(errand.id)), int(errand.n)], "ok")
	errand.n = 0


func _aboard() -> void:
	if laden():
		_stow_freight()
	if not errand.is_empty() and int(errand.n) > 0:
		_unload(s)
	if wet > 0:
		s.stock.landed(wet, global_position)
		wet = 0
	elif men.all(func(m: Dictionary) -> bool: return s.person(m) == null):
		s.stock.ferried(land)
	s.passage.empty(self, false)
	for i in men.size():
		var q := s.person(men[i])
		if q and q.brain is Mate:
			var b := q.brain as Mate
			b.shore = false
			b._served = true  # постоял у борта - и на свой пост
			# Ступил на палубу у того борта, где подняли шлюпку, и дальше идёт сам.
			var o := s.vessel.global_transform.affine_inverse() * global_position
			var z := o.z + (i - (men.size() - 1) * 0.5) * 0.8  # через планширь лезут рядом, а не все в одном месте
			b.post = {"at": Mate.on_deck(s.vessel, Vector3(signf(o.x) * s.vessel._wide * 0.3, 0, clampf(z, -s.vessel._len * 0.35, s.vessel._len * 0.35))), "yaw": q._yaw - s.vessel.global_rotation.y}
			b.ship = s.vessel
			Boarding.send(q, s.vessel.global_transform * (b.post.at as Vector3), s.vessel, s.vessel)
	if me:
		_free_me(s.vessel.global_transform * (Mate.on_deck(s.vessel, Vector3(0.6, 0, s.vessel._len * 0.1)) + Vector3(0, 0.25, 0)), s.vessel)
	_drop()


func _take_me() -> void:
	var p := G.player
	if p.vehicle or p.mount or p.dead:
		me = false
		return
	me = true
	_me_at = global_transform.affine_inverse() * p.global_position
	p.carried()


var _me_at := Vector3.ZERO  # где в шлюпке игрок: садится, а не прыгает на место


func _free_me(at: Vector3, on: Vehicle = null) -> void:
	me = false
	Boarding.me(at, on, on)


func _drop() -> void:
	if not crowd.is_empty() or not oar.is_empty():
		s.passage.empty(self, not at_ship)
	var all := all_in()
	for id: String in all:
		s.add(id, int(all[id]))
	for b: Dictionary in boxes:
		if b.own:
			G.loose.spawn(b.st, Transform3D(Basis.IDENTITY, global_position + Vector3(0, 0.7, 0)), Vector3.ZERO)
	freight.clear()
	boxes.clear()
	if me:
		_free_me(global_position + Vector3(0, 0.8, 0))
	if is_instance_valid(_own):
		_own.visible = true
	if not raft.is_empty():
		Rafting.leave(raft, global_transform)
	s.boats.erase(self)
	queue_free()
