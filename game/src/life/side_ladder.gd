class_name SideLadder
extends Node3D
## Верёвочный трап. Чужая команда держит его спущенным с обоих бортов, пока судно стоит - у причала, на рейде, на якоре, в дрейфе, - и
## поднимает на ходу. На своём судне сам он не шевелится: спускают и поднимают по приказу или своими руками у борта.
## Деталью судна он не считается: его нет ни в весе, ни в обшивке, а в сохранении только метка. Лезут по нему, как по любому.

const NEAR := 75.0  # дальше трап никто не разглядит
const EVERY := 0.5
const STILL := 0.6  # м/с: медленнее судно уже стоит
const GOES := 1.0  # быстрее - пошло, на волне и канатах столько не набрать
const CALM := 3.0  # столько секунд простоит, прежде чем спустят: за это время видно, где борт в среднем, без волны
const DEEP := 0.6  # на столько нижняя ступенька под водой
const LEAN := 0.62  # у флейтов и галеонов борт завален внутрь: положе этого уже не трап, а сходни
const STEP := 0.2  # так часто вдоль борта ищут место
const PER := 2000  # мкс на поиск места за кадр: у большого судна тысячи деталей, разом кадр бы дёрнулся
const GAP := 0.12  # на столько верх трапа отстоит от края борта
const CLEAR := 0.07  # а ниже - не ближе этого к обшивке: на ней ещё накладные пояса
const RUNG := 0.34  # шаг ступенек, см. Shaped._hang
const INWARD := 0.62  # на столько от края борта встают на палубу

static var _t := 0.0
static var _rolls: Dictionary = {}  # сетки по числу ступенек: у всех судов одни и те же

var _rolled: Dictionary = {}  # трап -> его сетка: раскатывается вниз и сматывается обратно
var v: Vehicle
var pieces: Array[Build.Piece] = []  # то, по чему лезут: в осях судна, но не среди его деталей
var _was := Vector3.INF
var _way := Vector2.ZERO  # куда уносит в среднем, м/с
var _calm := 0.0
var _high := -1.0  # борт у середины над водой, в среднем: на волне он то выше, то ниже
var _side := 0.0  # с какого борта ищем место
var _seen := 0  # сколько деталей уже перебрали
var _guns: Array[Vector3] = []
var _spots: Array[float] = []  # какие места вдоль него ещё не смотрели


## Обойти суда рядом с игроком: кому спустить, кому поднять.
static func tick(dt: float) -> void:
	_t += dt
	if _t < EVERY:
		return
	var sec := _t
	_t = 0.0
	for n: Node in G.game.vehicles.get_children():
		var s := n as Vehicle
		if s == null:
			continue
		if s.folk == "" and not s.lost:
			if s.side_ladder or s.trap:
				of(s)._own(sec)
		elif s.folk != "" and not s.lost and s.global_position.distance_to(G.player.global_position) < NEAR + s._len * 0.5:
			of(s)._look(sec)
		elif s.side_ladder:
			s.side_ladder.furl()
			s.side_ladder.queue_free()
			s.side_ladder = null


static func of(s: Vehicle) -> SideLadder:
	if s.side_ladder == null:
		s.side_ladder = SideLadder.new()
		s.side_ladder.v = s
		s.add_child(s.side_ladder)
	return s.side_ladder


func _look(sec: float) -> void:
	_feel(sec)
	_age += sec
	var off := Harbor.under_way(v)  # отходят: хоть и ползком, на шестах, а трап за бортом уже ни к чему
	if not _sound():
		furl()  # тонет, на стапеле или на колёсах: трапа уже нет
	elif _side != 0.0:
		if _calm == 0.0 or not _fit() or off:
			_side = 0.0
			_lines.clear()
			set_process(false)
	elif _job != "":
		if _job == "down" and (_calm == 0.0 or not _fit() or off):
			_quit()
		elif _job == "up" and _calm >= 1.0 and _fit() and v.folk != "" and not off:
			_leave()  # пошли было и снова встали: трап оставляют, а не тянут наверх, чтобы тут же спускать
	elif pieces.is_empty():
		if _calm >= CALM and not off and _fit() and not v._cols.is_empty() and not Climb.let_down(v):
			_seek()
	elif not _fit() or (_calm == 0.0 or off) and not _held():
		_job = "up"  # поднимет матрос; некому - так и висит за бортом


## Своё судно: спускают, только если приказали, а поднимать без приказа некому и незачем.
func _own(sec: float) -> void:
	_feel(sec)
	_age += sec
	if not _sound():
		furl()
		v.trap = false
	elif _side != 0.0 or not v._cols.size():
		return
	elif v.trap:
		if pieces.is_empty() and _calm > 1.0 and _high >= 0.0 and _high <= Climb.LOW:
			v.trap = false  # борт низкий: влезут и так
			return
		if _job == "up":
			_quit()
		if _job == "" and pieces.is_empty() and _calm >= CALM:
			_seek()
	elif not pieces.is_empty():
		_job = "up"
	elif _job == "down":
		_quit()


func _seek() -> void:
	_side = 1.0
	_seen = 0
	_guns.clear()
	set_process(true)


## Стоит ли судно и высоко ли борт над водой.
func _feel(sec: float) -> void:
	var at := v.global_position
	# Волна водит судно взад и вперёд на одном месте: это не ход. Считают, куда его уносит в среднем.
	var step := Vector2.ZERO if _was == Vector3.INF else (G.flat(at) - G.flat(_was)) / sec
	_was = at
	_way = _way.lerp(step, 1.0 - exp(-sec / 3.0))
	var sp := _way.length()
	# Место у судов в рейсе меняют напрямую, скорости у тела при этом нет: ход виден только по пройденному.
	_calm = _calm + sec if sp < (STILL if pieces.is_empty() else GOES) else 0.0
	if _calm < 1.0:
		_high = -1.0
	elif not v._cols.is_empty():
		var h := (v.global_transform * Vector3(0, _top(0.0), 0)).y - G.water.level(at)
		_high = h if _high < 0.0 else lerpf(_high, h, 0.3)


## Кто поднимется, того не стряхивают: трап вытянут, когда он перелезет через борт.
func _held() -> bool:
	var p := G.player
	return p.climbing and pieces.any(func(q: Build.Piece) -> bool: return G.flat(v.global_transform * q.xf.origin).distance_to(G.flat(p.global_position)) < 1.2)


func _fit() -> bool:
	return v._afloat and _sound() and not _foe()


func _sound() -> bool:
	return not v.sunk and not v.hauling and v.stowed == null and v._wheels.is_empty() and v.bilge.keel_piece != null


# --- матрос у трапа


const HAUL := 2.6  # столько секунд скатывают или спускают с одного борта

var _job := ""  # down - спустить найденное, up - поднять
var _lines: Array = []  # найденные места: [верх, низ, борт]
var _man: Object = null  # кто этим занят
var _work := 0.0
var _stand := Vector3.INF
var _age := 0.0


func _quit() -> void:
	_job = ""
	_man = null
	_work = 0.0
	_lines.clear()


## Бросить подъём на полпути: трап снова висит до воды.
func _leave() -> void:
	var roll: Variant = _rolled.get(pieces[0]) if not pieces.is_empty() else null
	if is_instance_valid(roll):
		(roll as Node3D).scale.y = 1.0
	_quit()


var first := false  # судно только что спустили: трап сбрасывают сразу, не дожидаясь матроса


## Трап, что прежние версии прибивали к судну отвесно от планширя: борт ниже шире, и он висел в трюме, а игра считала его спущенным.
## Такого судно с собой не берёт: вместо него спускают настоящий, за бортом.
static func stale(item: String, data: Dictionary) -> bool:
	return item == "ropeladder" and data.get("steps", false) and not data.has("lean")


## Издали и у только что показавшегося судна трап уже висит: при ком спускали, того здесь не было.
func _unseen() -> bool:
	return _age < 8.0 or v.global_position.distance_to(G.player.global_position) > 48.0 + v._len * 0.5


## Чужой матрос спускает или поднимает трап: подошёл к борту и работает руками. true - занят этим.
func hand(b: Harbor.Hand, q: Person, dt: float) -> bool:
	if b.helm or not _call(b):
		return false
	if b.go(q, {"at": _stand, "yaw": _yaw()}, dt):
		q.state = "work"
		b.task = "haul"
		_haul(q.global_position, dt)
	return true


## Матрос купца или пирата: команда у них своя, а трап тот же.
func deckhand(b: Skipper.Deckhand, q: Person, dt: float) -> bool:
	if b.helm or not _call(b):
		return false
	if b.go(q, _stand, dt):
		q._yaw = lerp_angle(q._yaw, v.global_rotation.y + _yaw(), 1.0 - exp(-dt * 8.0))
		q.state = "work"
		b.task = "haul"
		_haul(q.global_position, dt)
	return true


## То же свой матрос по приказу.
func mate(b: Mate, q: Person, dt: float) -> bool:
	if v.folk != "" or not Weigh._able(b.m) or b.m.role == "helm" and Weigh.crew(v).size() > 1 or not _call(b):
		return false
	b.weighing = true  # как и от якоря, на свой пост вернётся сам
	if b._walk(q, {"at": _stand, "yaw": _yaw()}, dt):
		q.state = "work"
		b.task = "haul"
		_haul(q.global_position, dt)
	return true


## Есть ли этому человеку работа у трапа: берётся первый и доводит до конца.
func _call(b: Object) -> bool:
	if _job == "":
		return false
	if _man == null or not is_instance_valid(_man):
		_man = b
		_work = 0.0
		_stand = Vector3.INF
	if _man != b:
		return false
	var top := _where()
	if top == Vector3.INF:
		_quit()
		return false
	if _job == "up" and _held():
		return false  # на нём человек
	if _stand == Vector3.INF:
		_stand = Mate.on_deck(v, Vector3(top.x - signf(top.x) * 0.6, 0, top.z))  # один раз: на волне замер каждый раз чуть другой, и путь начинался бы заново
	return true


## Верх трапа, которым сейчас заняты, в осях судна.
func _where() -> Vector3:
	if _job == "down" and not _lines.is_empty():
		return _lines[0][0]
	if _job == "up" and not pieces.is_empty():
		return pieces[0].xf * Vector3(0, pieces[0].size.y * 0.5, 0)
	return Vector3.INF


func _yaw() -> float:
	return -signf(_where().x) * PI * 0.5


## Работа руками: трап раскатывается вниз или сматывается, конец - за HAUL секунд.
func _haul(at: Vector3, dt: float) -> void:
	if _work == 0.0:
		G.snd.any("creak", 3, at, -12.0)
		if _job == "down":
			_hang(_lines[0][0], _lines[0][1], _lines[0][2])
			v.climbs.append(pieces[-1])
	_work += dt
	var roll: Variant = _rolled.get(pieces[-1] if _job == "down" else pieces[0])
	if is_instance_valid(roll):
		var k := clampf(_work / HAUL, 0.02, 1.0)
		(roll as Node3D).scale.y = k if _job == "down" else maxf(0.02, 1.0 - k)
	if _work < HAUL:
		return
	_work = 0.0
	_stand = Vector3.INF
	if _job == "down":
		_lines.pop_front()
	else:
		_take(pieces[0])


# --- своё судно: приказ и свои руки


## Приказ: спустить или поднять. Возвращает ответ команды.
static func order(v: Vehicle, down: bool) -> String:
	if not down and (v.side_ladder == null or v.side_ladder.pieces.is_empty()):
		v.trap = false
		return Lang.t("Трап и так на борту")
	if Weigh.crew(v).is_empty():
		return Lang.t("К трапу послать некого: подойди к борту и сделай сам")
	if down:
		var no := of(v)._refuse()
		if no != "":
			return no
	of(v)._age = maxf(of(v)._age, 60.0)
	of(v).first = false
	v.trap = down
	return Lang.t("Есть спустить трап!") if down else Lang.t("Есть поднять трап!")


## Почему сейчас трап не спустить. Пусто - можно.
func _refuse() -> String:
	if not v._afloat or not _sound():
		return Lang.t("Трап спускают на воде")
	if v.linear_velocity.length() > GOES:
		return Lang.t("На ходу трап не спускают: сперва в дрейф или на якорь")
	if _rail() <= Climb.LOW:
		return Lang.t("Борт низкий, влезут и без трапа")
	return ""


func _rail() -> float:
	return (v.global_transform * Vector3(0, _top(0.0), 0)).y - G.water.level(v.global_position)


## Сам у борта: спустить трап здесь или вытянуть висящий.
static func acts(a: Acts) -> void:
	var v := G.player.deck
	if v == null or v.folk != "" or v._len < 6.5 or v._cols.is_empty():
		return
	var me := v.to_local(G.player.global_position)
	var l := of(v)
	for p in l.pieces:
		var top := p.xf * Vector3(0, p.size.y * 0.5, 0)
		if Vector2(top.x - me.x, top.z - me.z).length() < 1.5:
			a.list.append(Acts.act(Lang.t("Поднять трап"), "@lift", "saw", HAUL, func() -> void:
				if is_instance_valid(v) and l.pieces.has(p) and not l._held():
					l._take(p)
					v.trap = not l.pieces.is_empty()
					l._quit()))
			return
	if absf(me.x) < l._half(me.z) - 1.3 or l._refuse() != "":
		return
	a.list.append(Acts.act(Lang.t("Спустить трап"), "ropeladder", "saw", HAUL, func() -> void:
		if not is_instance_valid(v) or l._refuse() != "":
			return
		if not l._drop(me.z, signf(me.x)):
			G.say(Lang.t("Здесь трап не повесить: мешают пушка, ванты или мель"), "bad")))


## Полуширина судна по верху борта в этом месте.
func _half(z: float) -> float:
	var w := 0.0
	for i in v._cols.size() / 5:
		if absf(v._cols[i * 5 + 1] - z) < 0.8:
			w = maxf(w, absf(v._cols[i * 5]))
	return w


## Повесить своими руками у места z с борта side. false - некуда.
func _drop(z: float, side: float) -> bool:
	_high = _rail()
	_guns.clear()
	for p in v.parts:
		if p.item == "cannon":
			_guns.append(p.xf.origin)
	var near := _free(side).filter(func(o: float) -> bool: return absf(o - z) < 1.0)
	near.sort_custom(func(a: float, b: float) -> bool: return absf(a - z) < absf(b - z))
	for o: float in near:
		var line := _try(o, side)
		if not line.is_empty():
			_quit()
			_hang(line[0], line[1], side)
			v.climbs.append(pieces[-1])
			_unroll(pieces[-1])
			G.snd.any("creak", 3, v.global_transform * (line[0] as Vector3), -12.0)
			v.trap = true
			return true
	return false


func _unroll(p: Build.Piece) -> void:
	var roll: Node3D = _rolled[p]
	roll.create_tween().tween_property(roll, "scale:y", 1.0, 0.7).set_ease(Tween.EASE_OUT)


func _take(p: Build.Piece) -> void:
	pieces.erase(p)
	v.climbs.erase(p)
	var roll: Variant = _rolled.get(p)
	_rolled.erase(p)
	if is_instance_valid(roll):
		(roll as Node).queue_free()


## Пираты и те, кто с игроком на ножах, трапа ему не спустят.
func _foe() -> bool:
	if v.folk == "":
		return false
	if v.folk == "sea":
		return not G.folk.seas.ships.any(func(s: Variant) -> bool: return is_instance_valid(s) and is_same(s.v, v) and s.kind != "pirate" and int(s.village.rep) >= 0)
	var b: Dictionary = G.folk.villages.get(v.folk, {})
	return b.is_empty() or int(b.rep) < Harbor.DREGS or G.folk.harbor.trips.any(func(t: Dictionary) -> bool: return is_same(t.ship, v) and t.get("foe", false))


func _ready() -> void:
	set_process(false)


## Сперва перебирают пушки, потом места правого борта, потом левого - понемногу каждый кадр.
func _process(_dt: float) -> void:
	var till := Time.get_ticks_usec() + PER
	while _side != 0.0 and Time.get_ticks_usec() < till:
		_step()


func _step() -> void:
	if _seen < v.parts.size():
		for i in range(_seen, mini(_seen + 100, v.parts.size())):
			if v.parts[i].item == "cannon":
				_guns.append(v.parts[i].xf.origin)
		_seen += 100
		if _seen >= v.parts.size():
			_spots = _free(_side)
		return
	if not _spots.is_empty():
		var line := _try(_spots.pop_front(), _side)
		if line.is_empty():
			return
		_lines.append([line[0], line[1], _side])
	if _side > 0.0:
		_side = -1.0
		_spots = _free(_side)
		return
	_side = 0.0
	set_process(false)
	if not _lines.is_empty():
		if first:
			first = false
			for l: Array in _lines:
				_hang(l[0], l[1], l[2])
				v.climbs.append(pieces[-1])
				_unroll(pieces[-1])
			_lines.clear()
		elif _unseen():
			for l: Array in _lines:
				_hang(l[0], l[1], l[2])
				v.climbs.append(pieces[-1])
				(_rolled[pieces[-1]] as Node3D).scale.y = 1.0
			_lines.clear()
		else:
			_job = "down"
	elif pieces.is_empty():
		_calm = -8.0  # повесить некуда: борт низкий или мешает причал, переспросим попозже


func furl() -> void:
	for p in pieces:
		v.climbs.erase(p)
	pieces.clear()
	_rolled.clear()
	_quit()
	_side = 0.0
	set_process(false)
	for m: Node in get_children():
		if m.has_meta("up"):
			continue
		m.set_meta("up", true)
		var w := create_tween()
		w.tween_property(m, "scale:y", 0.02, 0.9).set_ease(Tween.EASE_IN)
		w.tween_callback(m.queue_free)


## Верх борта у этого места в осях судна. -INF - здесь борта нет.
func _top(z: float) -> float:
	var y := -INF
	var gap := 0.8
	for i in v._cols.size() / 5:
		if absf(v._cols[i * 5 + 1] - z) < gap:
			gap = absf(v._cols[i * 5 + 1] - z)
			y = v._cols[i * 5 + 3]
	return y


## Места вдоль борта, где нет ни пушек, ни вант: сперва ближние к середине. Через низкую середину перелезут и так, трап ни к чему.
func _free(side: float) -> Array[float]:
	if _high <= Climb.LOW:
		return []
	var shut: Array[Vector2] = []  # занято: от и до
	for o in _guns:
		if o.x * side > 0.0:
			shut.append(Vector2(o.z - 0.45, o.z + 0.45))
	for p in v.climbs:
		if p.data.get("form", "") == "net":
			var lo := INF
			var hi := -INF
			for a: Array in p.data.q:
				var o := p.xf * G.vec(a)
				if o.x * side > 0.0:
					lo = minf(lo, o.z)
					hi = maxf(hi, o.z)
			if lo < hi:
				shut.append(Vector2(lo - 0.6, hi + 0.6))
	var out: Array[float] = []
	var n := int(v._len * 0.36 / STEP)
	for i in range(-n, n + 1):
		if not shut.any(func(r: Vector2) -> bool: return i * STEP > r.x and i * STEP < r.y):
			out.append(i * STEP)
	out.sort_custom(func(a: float, b: float) -> bool: return absf(a - 0.6) < absf(b - 0.6))
	return out


## Можно ли повесить трап в этом месте борта: [верх, низ] в осях судна. Внизу должно быть глубоко, наверху - куда ступить. Пусто -
## нельзя.
func _try(z: float, side: float) -> Array:
	var t := v.global_transform
	var top := Vector3(0, _top(z), z)
	if top.y == -INF:
		return []
	var foot := t * Vector3((v._wide * 0.5 + 0.6) * side, 0, z)
	var level := G.water.level(foot)
	if level < -900.0 or top.y - _top(0.0) + _high <= Climb.LOW or Seaway.depth(foot) < 1.0:
		return []
	var line := _line(top, (t.affine_inverse() * Vector3(foot.x, level - DEEP, foot.z)).y, side)
	return line if not line.is_empty() and _clear(line, side) else []


## Трап лежит на борту: сверху зацеплен за край, ниже отходит настолько, чтобы не уйти в обшивку. Борт ощупывают через каждую ступеньку:
## между редкими пробами остались бы пояса и выпуклая скула.
func _line(top: Vector3, low: float, side: float) -> Array:
	var x := -INF
	var lean := 0.0
	var n_ := maxi(6, ceili((top.y - low) / RUNG))
	for i in n_ + 1:
		var y := lerpf(top.y - 0.12, low, float(i) / n_)
		var skip: Array[RID] = []
		var h := {}
		for n in 4:  # у борта бывает шлюпка: луч идёт сквозь неё до самой обшивки
			h = G.ray(v.global_transform * Vector3(side * (v._wide * 0.5 + 3.0), y, top.z), v.global_transform * Vector3(0, y, top.z), G.LAYER_VEHICLE, skip)
			if h.is_empty() or h.collider == v:
				break
			skip.append((h.collider as CollisionObject3D).get_rid())
		if h.is_empty() or h.collider != v:
			continue
		var at := (v.global_transform.affine_inverse() * (h.position as Vector3)).x * side
		if i == 0:
			x = at
		elif x > -INF:
			lean = maxf(lean, (at + CLEAR - x - GAP) / (top.y + 0.06 - y))
	if x == -INF or lean > LEAN:
		return []
	var a := Vector3((x + GAP) * side, top.y + 0.06, top.z)
	var b := Vector3((x + GAP + lean * (top.y + 0.06 - low)) * side, low, top.z)
	return [a, a + (b - a).normalized() * ceilf(a.distance_to(b) / RUNG) * RUNG]


## Свободно ли за бортом, над краем и на палубе, куда человек переступит.
func _clear(line: Array, side: float) -> bool:
	var t := v.global_transform
	var a: Vector3 = line[0]
	var b: Vector3 = line[1]
	var on := a - Vector3(INWARD * side, 0, 0)
	var h := G.ray(t * (on + Vector3(0, 0.3, 0)), t * (on - Vector3(0, 2.6, 0)), G.LAYER_VEHICLE)
	if h.is_empty() or h.collider != v or (h.normal as Vector3).y < 0.7:
		return false
	var deck: Vector3 = t.affine_inverse() * (h.position as Vector3)
	# Путь ног: повис у верха, перевалился через край, спрыгнул на палубу.
	for feet: Vector3 in [a + Vector3(0.34 * side, 0.1, 0), a + Vector3(-0.1 * side, 0.1, 0), a + Vector3(-0.35 * side, 0.1, 0), on + Vector3(0, 0.1, 0), (on + deck) * 0.5 + Vector3(0, 0.1, 0), deck + Vector3(0, 0.1, 0)]:
		if not _empty(t * feet, 0.29, 1.7):
			return false
	# За бортом: столб воды и воздуха, где висит тот, кто лезет.
	return _empty(t * Vector3((maxf(absf(a.x), absf(b.x)) + 0.42) * side, b.y, a.z), 0.24, maxf(1.0, a.y - b.y))


func _empty(feet: Vector3, r: float, tall: float) -> bool:
	var sh := CapsuleShape3D.new()
	sh.radius = r
	sh.height = tall
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = G.SOLID
	q.exclude = [G.player.get_rid()]
	q.transform = Transform3D(Basis.IDENTITY, feet + Vector3(0, tall * 0.5, 0))
	return v.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _hang(top: Vector3, low: Vector3, side: float) -> void:
	var up := (top - low).normalized()
	var out := (Vector3(side, 0, 0) - up * up.x * side).normalized()
	var p := Build.Piece.new()
	p.item = "ropeladder"
	p.xf = Transform3D(Basis(out, up, out.cross(up)), (top + low) * 0.5)
	p.size = Vector3(0.12, top.distance_to(low), 0.5)
	p.data = {"form": "hang", "side": int(side), "steps": true}
	p.v = v
	pieces.append(p)
	# Сетка подвешена за верх: раскатывается вниз и сматывается обратно.
	var m := MeshInstance3D.new()
	var roll := Node3D.new()
	roll.transform = Transform3D(p.xf.basis, top)
	var n := roundi(p.size.y / RUNG)
	if not _rolls.has(n):
		_rolls[n] = Shaped.mesh(p.item, p.size, p.data)
	m.mesh = _rolls[n]
	m.material_override = G.mat("solid")
	m.position.y = -p.size.y * 0.5
	roll.add_child(m)
	add_child(roll)
	roll.scale.y = 0.02
	_rolled[p] = roll
