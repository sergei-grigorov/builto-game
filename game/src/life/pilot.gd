class_name Pilot
extends RefCounted
## Вывод из гавани. Причал, сваи, соседние борта и мель меряют не точкой, а всем корпусом: ищут дорогу для судна такой длины и ширины
## вместе с поворотами, до моря или широкой воды. Ведут по ней медленно, как в жизни: шестами, а большое судно - за верп. Коснулись
## сваи - отводят борт и идут дальше той же дорогой. Паруса до простора не ставят.

const CELL := 3.0  # клетка карты воды, м
const HALF := 44  # клеток от судна до края карты
const SIDE := HALF * 2 + 1
const HEADS := 8  # направлений корпуса на пол-оборота: нос и корма равноценны
const KEEL: Array[float] = [-0.47, 0.0, 0.47, -0.27, 0.27]  # где под корпусом меряют глубину: между носом и миделем тоже бывает бугор
const STILL := G.LAYER_BUILD | G.LAYER_TREE  # свая, настил, валун и ствол в воде: судно упирается и в те, и в другие
const SPARE := 700  # мкс на поиск за шаг физики
const MOVES: Array[Vector2i] = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(1, -1), Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-1, 1)]

var v: Vehicle
var stage := ""  # fend - прижало к стенке, отпихиваются от неё, wide - ищут широкую воду, back - меряют до неё, path - дорогу корпуса, go - ведут
var lane: Array = []  # [место, куда смотрит корпус, важно ли, где нос]
var shove := Vector3.ZERO  # куда сейчас ведут
var tries := 0
var _still := 0.0
var _seen := -10000  # когда рулевой правил в последний раз
var _rest := 0.0  # не вышло: столько ждём, прежде чем искать снова
var _at := Vector3.ZERO  # где и как стоит, пока ищут
var _yaw := 0.0
var _from := Vector3.ZERO  # начало отрезка
var _best := 1e9
var _vain := 0.0
var _drag := 0.0  # сколько уже стаскивают с грунта, а оно ни с места, с
var _boats: Array[Vehicle] = []  # отвязанные с дороги
var _log := OS.has_environment("BUILTO_HELM")


func _init(ship: Vehicle) -> void:
	v = ship


## Паруса ещё рано ставить.
func held() -> bool:
	return not stage in ["", "fend"] and Time.get_ticks_msec() - _seen < 1500  # отпихиваются - паруса не убирают, а травят


## Ведут ли судно сейчас.
func leads() -> bool:
	return stage in ["go", "fend"] and Time.get_ticks_msec() - _seen < 1500


var _asked := false  # рулевой просит провести: под парусами дороги нет
var _begs := 0  # сколько раз уже просил, у этого места
var _beg_at := Vector3.INF


## Под парусами по дороге капитана не пройти: дальше ведут шестами и верпом. false - просили уже не раз, и всё без толку.
func beg() -> bool:
	if _rest > 0.0 or stage != "" or _asked:
		return true
	if G.flat(v.global_position - _beg_at).length() > 50.0:
		_begs = 0  # прошли дальше, и это уже другой поворот: река длинная
	if _begs >= 4:
		return false
	_begs += 1
	_beg_at = v.global_position
	_asked = true
	return true


## Впереди по ходу стена, и под парусами от неё уже не отвернуть: дальше ведут люди, сколько бы лоцман ни отдыхал.
func seize() -> void:
	if stage == "":
		_rest = 0.0
		_asked = true


const TRAIL := 30.0  # м: столько своего следа помнят

var _trail: Array[Array] = []  # откуда пришли: [место, куда смотрел нос], через метр


func _track() -> void:
	if _back:
		return  # отход назад - не дорога вперёд: след укорачивают, а не пишут поверх
	var p := v.global_position
	var far := G.flat(p - (_trail[-1][0] as Vector3)).length() if not _trail.is_empty() else 0.0
	if far > 6.0:
		_trail.clear()  # судно переставили
	if _trail.is_empty() or far >= 1.0:
		_trail.append([p, v.global_rotation.y])
		if _trail.size() > TRAIL:
			_trail.pop_front()


## Корпусу никуда не пройти, а сюда он как-то вошёл: тем же следом и выходят, кормой вперёд. false - следа нет.
## far - на сколько метров: остальной след пригодится, если и оттуда не пройти.
func _retrace(b: Mate, far := TRAIL) -> bool:
	if _trail.size() < 6 or v._len >= 24.0 or G.flat(v.global_position - (_trail[0][0] as Vector3)).length() < 4.0:
		return false
	lane = []
	var gone := 0.0
	var was := v.global_position
	while not _trail.is_empty() and gone < far:
		var q: Array = _trail.pop_back()
		gone += G.flat((q[0] as Vector3) - was).length()
		was = q[0]
		if (_trail.size() % 3 == 0 or gone >= far) and G.flat(was - v.global_position).length() > 0.8:
			lane.append([q[0], q[1], false])
	if lane.is_empty():
		return false
	if _log:
		print("      РУЛЬ назад своим следом, точек %d, место %s" % [lane.size(), v.global_position.snappedf(0.1)])
	stage = "go"
	_back = true
	_aim = 0
	_from = v.global_position
	_best = 1e9
	_vain = 0.0
	shove = _dir(lane[0][0])
	G.say(Lang.t("%s: дальше не пролезть, отходим назад, как вошли") % b.m.name)
	return true


var _back := false  # идут назад своим следом
var _jams := 0  # сколько раз застряли на одном и том же месте
var _jam_at := Vector3.INF


## Застряли снова. Отдаёт, который раз здесь же: отошли на пару корпусов и вернулись туда же - место то же самое.
func _jam() -> int:
	var p := v.global_position
	_jams = _jams + 1 if _jam_at != Vector3.INF and G.flat(p - _jam_at).length() < 12.0 else 1
	_jam_at = p
	return _jams


var _snag := false  # начали мерить дорогу вплотную к чужому судну


## Рулевой на вахте, велено идти. true - судном занят лоцман, а не паруса.
func steer(b: Mate, dt: float) -> bool:
	var now := Time.get_ticks_msec()
	var fresh := now - _seen > 1500
	_seen = now
	_rest -= dt
	if fresh:
		stage = ""
		_still = 0.0
		_rest = 0.0
		tries = 0
		_back = false
		_jams = 0
		_asked = false
		_begs = 0
		_pin = 0.0
		_away = Vector3.ZERO
	_away_t = maxf(0.0, _away_t - dt)
	_track()
	if G.flat(v.linear_velocity).length() > 0.8:
		_came = (v.linear_velocity * Vector3(1, 0, 1)).normalized()
	if stage == "fend":
		_fend(b, dt)
		return true
	if _pinned(dt):
		_push_off(b)
		return true
	if stage == "":
		if _rest > 0.0:
			return false
		_still = _still + dt if G.flat(v.linear_velocity).length() < 0.35 else maxf(0.0, _still - dt * 2.0)
		_due = _due + dt if _rigging(b) else 0.0
		if _due > 0.0 and _due < (240.0 if v.water > 0.12 else 45.0):
			_still = minf(_still, 3.0)
		_route = _way_of(b)
		if not (_asked or fresh and _barred() or _still > (3.0 if v.stuck else 7.0) or _circles(dt)):
			return false
		_asked = false
		_still = 0.0
		_slack = 0.0
		if _route.is_empty() and _roomy():
			return false
		_begin()
	match stage:
		"wide":
			_keep(dt)
			_flood(b)
		"back":
			_keep(dt)
			_measure()
		"path":
			_keep(dt)
			var tight := _snag
			_snag = false
			if tight and _jam() < 4 and _retrace(b, 12.0):
				pass  # вплотную к чужому борту не развернуться и дороги не промерить: сперва отходят от него
			elif _search():
				_set_off(b)
			elif stage == "" and _rest > 40.0:
				if _retrace(b):
					_rest = 0.0
				elif v._len < 24.0:
					G.folk.elder.voyage.bar(b.s)  # и отойти некуда или уже отходили: этим местом корпусу не пройти
		"go":
			_lead(b, dt)
	return stage != ""


# --- прижало к стенке


const HOLD := 2.5  # с: столько стоят в касании, прежде чем отпихиваться
const LED_HOLD := 12.0  # а когда ведут шестами по найденной дороге, борт и так трётся о соседа: из-за касания дорогу не бросают

var _pin := 0.0  # сколько уже прижато и ни с места
var _away := Vector3.ZERO  # куда от стенки
var _away_t := 0.0  # и сколько ещё помнят, что она там
var _pushed := 0.0
var _came := Vector3.ZERO  # куда шли, пока не упёрлись
var _tired := 0.0
var _was_led := false  # отпихиваются посреди дороги, по которой вели: потом её ищут снова, а не ставят паруса в тесноте


## Куда от того неподвижного, чего касается борт. Дно не в счёт, люди в воде - тоже. Ничего не касается - ноль.
func _side_of_wall() -> Vector3:
	var out := Vector3.ZERO
	var body := PhysicsServer3D.body_get_direct_state(v.get_rid())
	if body == null:
		return out  # судна сейчас нет в пространстве
	for i in body.get_contact_count():
		var o := body.get_contact_collider_object(i) as CollisionObject3D
		if o == null or not (o is StaticBody3D and o.collision_layer & STILL != 0 or o is Vehicle and (o as Vehicle).moored):
			continue
		var n := body.get_contact_local_normal(i) * Vector3(1, 0, 1)
		if n.length() > 0.6:
			out += n.normalized()
	return out.normalized() if out.length() > 0.2 else Vector3.ZERO


## Судно стоит, а к боку что-то прижато: паруса или ветер давят его в стенку, и сколько ни жди, само оно не отойдёт.
func _pinned(dt: float) -> bool:
	_tired = maxf(0.0, _tired - dt)
	if _tired > 0.0:
		return false
	if v.is_inside_tree() and G.flat(v.linear_velocity).length() < 0.35:
		var w := _side_of_wall()
		if w != Vector3.ZERO:
			_away = w
			_pin += dt
			return _pin > (LED_HOLD if stage == "go" else HOLD)
	_pin = maxf(0.0, _pin - dt * 0.5)
	return false


func _push_off(b: Mate) -> void:
	_was_led = stage in ["go", "path"]
	_back = false
	stage = "fend"
	if _came != Vector3.ZERO and _came.dot(_away) < 0.5:
		_away = (_away - _came * 1.2).normalized()  # откуда пришли, там точно чисто: под мостки и меж свай дальше не лезут
	_came = Vector3.ZERO
	lane = []
	_free()
	_pin = 0.0
	_pushed = 0.0
	_at = v.global_position
	_yaw = v.global_rotation.y
	_drag = 0.0
	if _log:
		print("      РУЛЬ прижало к: ", ", ".join(touched(v)), ", отпихиваются в ", _away.snappedf(0.1))
	if G.player.deck == v and _away_t <= 0.0:
		G.say(Lang.t("%s: прижало бортом! Шкоты потравить, отпихиваемся") % b.m.name)


## Шестами от стенки, пока не отойдут на корпус. Паруса полощут и в неё не толкают.
func _fend(b: Mate, dt: float) -> void:
	_pushed += dt
	v.rig.slack()
	var w := _side_of_wall()
	if w != Vector3.ZERO:
		_away = (_away * 3.0 + w).normalized()
	shove = _away
	if DeckLine.able(v) > 0:
		var l := DeckLine.hold(v, "pole", shove)
		l.draw()
		if l.count() == 0 and Time.get_ticks_msec() - l.since < 8000:
			return  # ещё бегут за шестами
	_move(_away * 0.7, _yaw, dt)
	var gone := ((v.global_position - _at) * Vector3(1, 0, 1)).dot(_away)
	if gone < maxf(v._wide, 2.5) and _pushed < 25.0:
		return
	stage = ""
	shove = Vector3.ZERO
	_still = 0.0
	_away_t = 25.0
	_rest = 6.0 if gone > 1.0 else 0.0  # ставят паруса; а не пустило - дорогу ищут всем корпусом, см. _begin
	if _was_led:
		_rest = 0.0
		_asked = true
	if gone <= 1.0 and _retrace(b):
		_rest = 0.0
		_away_t = 0.0
		return  # вбок не пускает - назад, как вошли
	if gone <= 1.0:
		_asked = true
		_tired = 60.0  # так не выйти: дают поискать дорогу, а не хватаются за шесты снова


## Курс, которым от стенки уходят, а не наваливаются на неё снова: пока она рядом, правят вдоль неё и чуть прочь.
func clear_of(yaw: float) -> float:
	if _away_t <= 0.0 or _away == Vector3.ZERO:
		return yaw
	var d := Vector3(-sin(yaw), 0, -cos(yaw))
	if d.dot(_away) > 0.25:
		return yaw
	var along := d - _away * d.dot(_away)
	along = along.normalized() if along.length() > 0.1 else _away.cross(Vector3.UP)
	d = (along + _away * 0.6).normalized()
	return atan2(-d.x, -d.z)


## Чего касается судно, словами: причал, бревно, валун, сосед. Для журнала и проверок.
static func touched(s: Vehicle) -> Array[String]:
	var out: Array[String] = []
	var body := PhysicsServer3D.body_get_direct_state(s.get_rid())
	if body == null:
		return out  # судна сейчас нет в пространстве
	for i in body.get_contact_count():
		var o := body.get_contact_collider_object(i) as CollisionObject3D
		var at := body.get_contact_collider_position(i)
		var what := "?"
		if o and o.collision_layer & s.collision_mask == 0:
			continue  # люди и звери в касаниях числятся, но судна не держат и не толкают
		if o is Vehicle:
			what = "судно %.0f м, чьё «%s»" % [(o as Vehicle)._len, (o as Vehicle).folk]
		elif o is Person:
			what = "человек %s" % (o as Person).pname
		elif o is CharacterBody3D:
			what = "живое тело"
		elif o is LooseItem:
			what = "вещь %s" % (o as LooseItem).st.id
		elif o and o.collision_layer & G.LAYER_TERRAIN:
			what = "земля"
		elif o and o.collision_layer & G.LAYER_BUILD:
			var best := 1e9
			what = "постройка"
			for id in G.build.structure.near(at, 1.5):
				var p: Build.Piece = G.build.parts.get(id)
				if p == null:
					continue
				var c := p.xf.affine_inverse() * at
				var h := p.size * 0.5
				var far := (c - c.clamp(-h, h)).length()
				if far < best:
					best = far
					what = "постройка: %s %s%s" % [p.item, p.data.get("form", p.fix), ", деревенская" if p.folk > 0 else ""]
		elif o and o.collision_layer & G.LAYER_TREE:
			var best := 1e9
			what = "ствол или камень"
			for it: Dictionary in G.flora.items_of(Flora.cell(at)):
				var far := G.flat(it.p).distance_to(G.flat(at))
				if far < best:
					best = far
					what = "растёт или лежит: %s" % it.k
		what += " у %s" % (s.global_transform.affine_inverse() * at).snappedf(0.5)
		if not what in out:
			out.append(what)
	return out


var _due := 0.0  # сколько уже стоят из-за своих же дел


## Стоят не потому, что некуда: ещё откачивают воду или только поднимают паруса. За шесты тогда не берутся, иначе паруса так и не встанут.
func _rigging(b: Mate) -> bool:
	if v.rig.spars.is_empty() or not v.rows.is_empty() or b.s.canvas < 0.05:
		return false
	return v.water > 0.12 or v.rig.spars.all(func(p: Build.Piece) -> bool: return not p.data.has("sail") or float(p.data.get("up", 0.0)) < 0.4)


var _route: Array = []  # капитан ведёт в порт или к берегу: по каким точкам
var _aim := -1  # клетка, куда вывести по этой дороге, -1 - просто на простор
var _near := 1e9  # как близко уже подходили к концу дороги
var _peg := Vector3.INF  # без дороги капитана: вокруг какого места топчутся
var _slack := 0.0  # и сколько с тех пор топчутся


## Точки, по которым капитан ведёт судно к месту. Пусто - идут, куда велел игрок. См. Voyage._steer.
static func _way_of(b: Mate) -> Array:
	if b.s.cruise.on():
		return b.s.cruise.way
	var p: Dictionary = G.folk.elder.voyage.pilot
	return p.way if not p.is_empty() and is_same(p.crew, b.s) else []


## Дорогу продолжили: до её конца стало дальше, и это не значит, что судно кружит.
func longer() -> void:
	_near = 1e9
	_slack = 0.0


## Идёт к месту, а ближе не становится: в узком месте под парусами кружит от берега к берегу.
func _circles(dt: float) -> bool:
	if _route.is_empty():
		# Идут, куда велел игрок, на мелком месте: галсами туда и обратно, а с него ни шагу. Простора вокруг нет - выводят людьми.
		_near = 1e9
		if G.flat(v.global_position - _peg).length() > maxf(12.0, v._len):
			_peg = v.global_position
			_slack = 0.0
		_slack += dt
		if _slack < 30.0:
			return false
		_peg = v.global_position
		_slack = 0.0
		return depth(_peg) < v.draft() + 1.5
	var left := G.flat((_route[0] as Vector3) - v.global_position).length()
	for i in _route.size() - 1:
		left += G.flat((_route[i + 1] as Vector3) - (_route[i] as Vector3)).length()
	if left < _near - 6.0 or left > _near + 200.0:
		_near = left
		_slack = 0.0
	else:
		_slack += dt
	return _slack > 60.0 and depth(v.global_position) < 8.0


func _fail(why: String, wait := 30.0) -> void:
	if _log:
		print("      РУЛЬ ", why, ", место ", v.global_position.snappedf(0.1))
	stage = ""
	_back = false
	shove = Vector3.ZERO
	lane = []
	_rest = wait
	_free()
	_moor(true)


## С этой воды никуда не уйти: говорит об этом и не мучает судно шестами.
func _shut(b: Mate) -> void:
	_fail("кругом берег", 1e6)
	b.s.go = false
	v.moored = true
	G.say(Lang.t("%s: кругом берег, на большую воду отсюда не выйти. Стоим") % b.m.name, "bad")


# --- карта


var _need := 1.0  # сколько воды нужно
var _y := 0.0
var _o := Vector3.ZERO
var _wet := PackedByteArray()  # 0 - не смотрели, 1 - проход есть, 2 - нет
var _far := PackedInt32Array()  # шагов: сперва от судна, потом от широкой воды
var _turn := PackedInt32Array()
var _i := 0
var _wide: Array[int] = [-1, -1, -1]
var _edge := false
var _goal := Vector3.ZERO  # середина широкой воды
var _spars := []  # мачты с запасом: ими меряют и путь между позами
var _box := []  # корпус и бушприт с запасом
var _dot: PhysicsShapeQueryParameters3D
var _disc: PhysicsShapeQueryParameters3D
var _space: PhysicsDirectSpaceState3D


static func depth(p: Vector3) -> float:
	var l := G.world.water_level(p.x, p.z)
	return l - G.world.top(p.x, p.z) if l > -900.0 else -1.0


func _begin() -> void:
	stage = "wide"
	_back = false
	lane = []
	_at = v.global_position
	_yaw = v.global_rotation.y
	_o = _at
	_y = G.water.level(_at)
	_need = clampf(depth(_at) + 0.05, 0.05, v.draft() + 0.1)  # серединой ещё на берегу - ведут всё равно к воде, а не по суше
	_space = v.get_world_3d().direct_space_state
	_wet.resize(SIDE * SIDE)
	_wet.fill(0)
	_far.resize(SIDE * SIDE)
	_far.fill(-1)
	_turn = PackedInt32Array([HALF * SIDE + HALF])
	_far[_turn[0]] = 0
	_wet[_turn[0]] = 1
	_i = 0
	_wide = [-1, -1, -1]
	_edge = false
	_dot = _query(Vector3(1.15, 0.8, 1.15), STILL)
	_disc = PhysicsShapeQueryParameters3D.new()
	_disc.collision_mask = STILL
	# Ведут туда, куда идёт судно, а не обратно в море: по дороге капитана за ближнее узкое место, дальше опять под парусами.
	_aim = -1 if _route.is_empty() else _index(_ahead(LEG + v._len))


## Дошли ли до той клетки или вплотную к ней: сама точка бывает у сваи.
func _there(k: int) -> bool:
	return absi(k % SIDE - _aim % SIDE) <= 1 and absi(k / SIDE - _aim / SIDE) <= 1


const LEG := 40.0  # на столько выводят по дороге капитана за раз, м, и ещё на длину судна


## Место на дороге капитана в стольких метрах впереди.
func _ahead(far: float) -> Vector3:
	var from := _o
	for p: Vector3 in _route:
		var d := G.flat(p - from).length()
		if d >= far:
			return from.lerp(p, far / d)
		far -= d
		from = p
	return from


## Самая дальняя точка этого куска дороги, до которой вода дошла.
func _farthest() -> int:
	var far := LEG + v._len
	while far > v._len:
		var k := _index(_ahead(far))
		if k >= 0 and _far[k] * CELL > v._len * 0.7:
			return k
		far -= CELL
	return -1


func _query(half: Vector3, mask: int) -> PhysicsShapeQueryParameters3D:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := BoxShape3D.new()
	s.size = half * 2.0
	q.shape = s
	q.collision_mask = mask
	q.exclude = [v.get_rid()]
	return q


const HEAVE := 0.6  # на столько судно поднимает волной: под стрелой, что едва выше мачты, оно не пройдёт


## До какой высоты над местом меры достаёт борт: на бак ложится груз под стрелой, хоть у воды и чисто.
func _rail_top(m: float) -> float:
	var y := 0.0
	for e: float in [-0.4, 0.0, 0.4]:
		y = maxf(y, Freight.brim(v, v._len * e))
	return clampf(y + v.global_position.y - _y - 0.55 + (HEAVE * 0.5 if m > -0.2 else 0.0), 0.9, 12.0)


## Корпус в плане: посередине во всю ширину, к носу и корме сужается. m - запас со всех сторон.
func _hull(m: float) -> PhysicsShapeQueryParameters3D:
	var q := _query(Vector3.ONE, STILL | G.LAYER_VEHICLE)
	var s := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for y: float in [-0.9, _rail_top(m)]:
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				pts.append(Vector3(x * (v._wide * 0.5 + m), y, z * v._len * 0.24))
				pts.append(Vector3(x * (v._wide * 0.24 + m), y, z * (v._len * 0.5 + m)))
	s.points = pts
	q.shape = s
	return q


## Бушприт торчит далеко за форштевень, над настилом: на его высоте тоже должно быть свободно. Нет бушприта - null.
func _prow(m: float) -> PhysicsShapeQueryParameters3D:
	var pts := PackedVector3Array()
	var up := v.global_position.y - _y - 0.55
	for q in v.parts:
		if q.item != "mast" or q.data.get("step", "") != "bow":
			continue
		var r := maxf(0.08, maxf(q.size.y, q.size.z) * 0.5 + m)
		for e: float in [-0.5, 0.5]:
			var a := q.xf * Vector3(q.size.x * e, 0, 0)
			if absf(a.z) < v._len * 0.3:  # шпор лежит в корпусе
				a = q.xf * Vector3(q.size.x * -e, 0, 0)
				a = a.lerp(q.xf * Vector3(q.size.x * e, 0, 0), clampf((absf(a.z) - v._len * 0.3) / maxf(0.1, absf(a.z - (q.xf * Vector3(q.size.x * e, 0, 0)).z)), 0.0, 1.0))
			for x: float in [-r, r]:
				for y: float in [-r, r]:
					pts.append(a + Vector3(x, y + up, m * signf(a.z)))
	if pts.is_empty():
		return null
	var s := ConvexPolygonShape3D.new()
	s.points = pts
	var out := _query(Vector3.ONE, STILL | G.LAYER_VEHICLE)
	out.shape = s
	return out


## Всё, чего судно касается в этой позе.
func _hits(shapes: Array, p: Vector3, yaw: float) -> Array:
	var out := []
	for q: PhysicsShapeQueryParameters3D in shapes:
		q.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, _y + 0.55, p.z))
		out.append_array(_space.intersect_shape(q, 16))
	return out


## Мачты: корпус пройдёт и под стрелой крана, а они нет.
func _masts(m: float) -> Array:
	var out := []
	for q in v.parts:
		if q.item != "mast" or q.data.get("step", "") == "bow" or absf(q.xf.basis.x.normalized().y) < 0.8:
			continue
		var c := q.xf.origin
		var top := c.y + q.size.x * 0.5 + v.global_position.y - _y - 0.55
		if top < 2.0:
			continue
		top += HEAVE if m > -0.2 else 0.0
		var r := maxf(0.08, maxf(q.size.y, q.size.z) * 0.5 + m)
		var pts := PackedVector3Array()
		for y: float in [1.2, top]:
			for x: float in [-r, r]:
				for z: float in [-r, r]:
					pts.append(Vector3(c.x + x, y, c.z + z))
		var s := ConvexPolygonShape3D.new()
		s.points = pts
		var o := _query(Vector3.ONE, STILL)
		o.shape = s
		out.append(o)
	return out


## Киль: корпус меряют у воды, а валун на дне задевают тем, что ниже.
func _keel(m: float) -> PhysicsShapeQueryParameters3D:
	var deep := maxf(0.7, v.draft())
	var q := _query(Vector3(maxf(0.1, v._wide * 0.14 + m), (deep - 0.3) * 0.5, v._len * 0.42), STILL)
	var s := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	var h := (q.shape as BoxShape3D).size * 0.5
	for x: float in [-h.x, h.x]:
		for y: float in [-0.55 - deep, -0.85]:
			for z: float in [-h.z, h.z]:
				pts.append(Vector3(x, y, z))
	s.points = pts
	q.shape = s
	return q


func _shapes(m: float) -> Array:
	return ([_hull(m), _prow(m), _keel(m)] + _masts(m)).filter(func(q: Variant) -> bool: return q != null)


static func _name(c: Dictionary) -> Vector2i:
	return Vector2i(int((c.rid as RID).get_id()), int(c.shape))


func _cell(k: int) -> Vector3:
	return Vector3(_o.x + (k % SIDE - HALF) * CELL, _y, _o.z + (k / SIDE - HALF) * CELL)


func _index(p: Vector3) -> int:
	var x := roundi((p.x - _o.x) / CELL) + HALF
	var z := roundi((p.z - _o.z) / CELL) + HALF
	return z * SIDE + x if x >= 0 and z >= 0 and x < SIDE and z < SIDE else -1


## Свободна ли клетка: хватает воды, нет ни свай, ни настила.
func _clear(k: int) -> bool:
	if _wet[k] == 0:
		var p := _cell(k)
		_wet[k] = 2
		if depth(p) >= _need or _need < 0.1 and G.flat(p - _o).length() < v._len * 0.6:
			_dot.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, _y + 0.5, p.z))
			if _space.intersect_shape(_dot, 1).is_empty():
				_wet[k] = 1
	return _wet[k] == 1


## Насколько здесь просторно: 0 - широкая вода, 1 - есть где разойтись, 2 - хватит развернуться, 3 - тесно.
func _room(p: Vector3) -> int:
	for t in 3:
		var r: float = v._len * 0.5 + [26.0, 14.0, 5.0][t]
		var ok := true
		for i in 12:
			var a := i * TAU / 12.0
			if depth(p + Vector3(cos(a), 0, sin(a)) * r) < v.draft() + 0.6 or depth(p + Vector3(cos(a), 0, sin(a)) * r * 0.5) < v.draft() + 0.5:
				ok = false
				break
		if not ok:
			continue
		var c := CylinderShape3D.new()
		c.radius = r
		c.height = 1.6
		_disc.shape = c
		_disc.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, _y + 0.5, p.z))
		if _space.intersect_shape(_disc, 1).is_empty():
			return t
	return 3


## Вода от судна во все стороны, клетка за клеткой, до ближайшего широкого места.
func _flood(b: Mate) -> void:
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < SPARE:
		var there := _aim >= 0 and _i > 0 and _there(_turn[_i - 1])
		if there or _i >= _turn.size() or _wide[0] >= 0 and _aim < 0:
			var goal := _turn[_i - 1] if there else -1
			if _aim >= 0 and not there:
				goal = _farthest()
				if goal < 0:
					# Ни к одной точке по воде не пройти: хотя бы на простор.
					_route = []
					_begin()
					return
			for w in _wide:
				if goal < 0:
					goal = w
			if _aim < 0 and _wide[0] < 0 and _wide[1] < 0 and not _edge:
				# Вода кругом замкнута: пруд или озерцо.
				if _log:
					print("      РУЛЬ воды клеток ", _turn.size(), ", выхода нет, место ", _at.snappedf(0.1))
				_shut(b)
				return
			if goal < 0:
				# Простора нет нигде: ведут туда, докуда хватает воды.
				goal = _turn[-1]
				if _far[goal] * CELL < v._len * 1.5:
					_fail("выхода нет, клеток %d" % _turn.size(), 45.0)
					return
			if _log and OS.get_environment("BUILTO_HELM") == "map":
				_chart(goal)
			if _log:
				print("      РУЛЬ широкая вода в ", (_cell(goal) - _o).snappedf(1.0), ", простор ", _wide.map(func(w: int) -> bool: return w >= 0), ", клеток ", _turn.size())
			_far.fill(-1)
			_goal = _cell(goal)
			_far[goal] = 0
			_turn = PackedInt32Array([goal])
			_i = 0
			stage = "back"
			return
		var k := _turn[_i]
		_i += 1
		if _aim < 0 and _i > 1 and (k % SIDE + k / SIDE) % 2 == 0:
			var r := _room(_cell(k))
			for t in range(r, 3):
				# В реке просторнее не станет: берут место подальше от причала, где уже можно ставить паруса.
				if _wide[t] < 0 or t == 2 and _far[_wide[t]] * CELL < 42.0 and _far[k] * CELL >= 42.0:
					_wide[t] = k
		_spread(k, false)


## Карта для разбора: . - пройти можно, # - свая или настил, ~ - мелко, суша пробелом, S - судно, G - цель.
func _chart(goal: int) -> void:
	for z in SIDE:
		var row := ""
		for x in SIDE:
			var k := z * SIDE + x
			var p := _cell(k)
			var d := depth(p)
			_dot.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, _y + 0.5, p.z))
			row += "S" if x == HALF and z == HALF else "G" if k == goal else " " if d <= 0.0 else "~" if d < _need else "#" if not _space.intersect_shape(_dot, 1).is_empty() else ":" if _far[k] < 0 else "."
		print("      КАРТА ", row)


## То же вблизи и по метру, в осях судна: нос вверх.
func _near_chart() -> void:
	if OS.get_environment("BUILTO_HELM") != "map":
		return
	var q := _query(Vector3(0.45, 0.9, 0.45), STILL | G.LAYER_VEHICLE)
	for z in range(-20, 21):
		var row := ""
		for x in range(-20, 21):
			var p := _at + Basis(Vector3.UP, _yaw) * Vector3(x, 0, z)
			q.transform = Transform3D(Basis(Vector3.UP, _yaw), Vector3(p.x, _y + 0.55, p.z))
			var hit := _space.intersect_shape(q, 1)
			row += "v" if not hit.is_empty() and hit[0].collider is Vehicle else "#" if not hit.is_empty() else "S" if absf(x) < v._wide * 0.5 and absf(z) < v._len * 0.5 else str(clampi(floori(depth(p)), 0, 9)) if depth(p) > 0.0 else " "
		print("      БЛИЗКО ", row)


func _spread(k: int, known: bool) -> void:
	var x := k % SIDE
	var z := k / SIDE
	for d in MOVES:
		var a := x + d.x
		var b := z + d.y
		if a < 0 or b < 0 or a >= SIDE or b >= SIDE:
			_edge = true  # вода уходит за край карты
			continue
		var n := b * SIDE + a
		if _far[n] >= 0 or (_wet[n] != 1 if known else not _clear(n)):
			continue
		_far[n] = _far[k] + 1
		_turn.append(n)


## Сколько шагов от каждой клетки до выбранного места.
func _measure() -> void:
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < SPARE:
		if _i >= _turn.size():
			_open_path(0.35 if v._len < 24.0 else 0.55)
			return
		_i += 1
		_spread(_turn[_i - 1], true)


# --- дорога корпуса


var _step := 2.0
var _margin := 0.35
var _heap: Array = []  # [цена с остатком, номер]
var _node: Array = []  # [x, z, направление, откуда, пройдено]
var _done := {}
var _fit := {}
var _tight := []  # у самого причала корпус касается свай и кранцев: первые шаги меряют без запаса
var _own := {}  # во что он упирается, стоя у причала
var _core := []  # то же ещё уже: сквозь сваю не ходят и на первых шагах
var _deep := {}  # что зашло и в него
var _low := 0.0  # сколько воды нужно под носом и кормой на первых шагах: стоит на мели - и меньшему рады
var _well := 0.0  # а дальше - сколько нужно на ходу, иначе с одной мели ведут через другую


func _open_path(margin: float) -> void:
	stage = "path"
	_margin = margin
	_step = clampf(v._len * 0.14, 1.6, 4.0)
	_low = v.draft() + (0.10 if margin > 0.15 else -0.15)  # сперва ищут, где под килем есть вода, а нет такой дороги - ведут и впритирку ко дну
	_well = _low
	for e: float in KEEL:
		_low = minf(_low, depth(_at + Vector3(sin(_yaw), 0, cos(_yaw)) * v._len * e) - 0.05)
	_box = _shapes(margin)
	_spars = _masts(margin)
	_tight = _shapes(-0.1)
	_core = _shapes(-0.35)
	_own = {}
	_deep = {}
	_snag = false
	for c: Dictionary in _hits(_tight, _at, _yaw):
		_own[_name(c)] = true
		var o := c.collider as Vehicle
		_snag = _snag or o != null and o.stowed != v and not _light(o)
	for c: Dictionary in _hits(_core, _at, _yaw):
		_deep[_name(c)] = true
	_node = [[0, 0, 0, -1, 0.0]]
	_heap = [[0.0, 0]]
	_done = {}
	_fit = {}


func _spot(n: Array) -> Vector3:
	return _at + Basis(Vector3.UP, _yaw) * Vector3(int(n[0]) * _step, 0, int(n[1]) * _step)


## Лодку, что стоит на дороге, можно отвязать и отвести, а судно вровень со своим - нет.
func _light(o: Vehicle) -> bool:
	return o._len < 10.0 and o._len < v._len * 0.95 and o.mass < v.mass * 0.9 and not o.freeze and not o.hauling and o != G.player.vehicle and o != G.player.deck


## Встанет ли корпус здесь: 0 - нет, 1 - свободно, больше - придётся отвести чужую лодку.
func _fits(x: int, z: int, h: int, half := 0.0) -> int:
	var key := Vector4i(x, z, h, int(half > 0.0))
	if _fit.has(key):
		return _fit[key]
	var p := _spot([x, z])
	var yaw := _yaw + (h + half) * PI / HEADS
	var ok := 1
	var d := Vector3(sin(yaw), 0, cos(yaw))
	var near := maxi(absi(x), absi(z)) <= 2
	for e: float in KEEL:
		if depth(p + d * v._len * e) < (_low if near else _well):
			ok = 0
			break
	if ok == 1:
		var core := {}
		if near and not _own.is_empty():
			for c: Dictionary in _hits(_core, p, yaw):
				core[_name(c)] = true
		for c: Dictionary in _hits(_tight if near else _box, p, yaw):
			var o := c.collider as Vehicle
			if near and _own.has(_name(c)) and (_deep.has(_name(c)) or not core.has(_name(c))):
				continue
			if o == null:
				ok = 0
				break
			if o.stowed == v:
				continue
			if _light(o):
				ok = maxi(ok, 2)
			else:
				ok = 0
				break
	_fit[key] = ok
	return ok


## Не заденут ли мачты и бушприт того, что тоньше шага: стрела крана лежит между двумя позами, и ни в одной из них её не видно.
func _swept(a: Vector3, b: Vector3, yaw: float) -> bool:
	for q: PhysicsShapeQueryParameters3D in _spars:
		q.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(a.x, _y + 0.55, a.z))
		if not _space.intersect_shape(q, 1).is_empty():
			continue  # уже касается: как раз уходит
		q.motion = (b - a) * Vector3(1, 0, 1)
		var free: bool = _space.cast_motion(q)[1] >= 1.0
		q.motion = Vector3.ZERO
		if not free:
			return false
	return true


func _left(p: Vector3) -> float:
	var k := _index(p)
	if k < 0:
		return 1e6
	if _far[k] >= 0:
		return _far[k] * CELL
	var best := 1e6
	for d in MOVES:
		var n := _index(p + Vector3(d.x, 0, d.y) * CELL)
		if n >= 0 and _far[n] >= 0:
			best = minf(best, _far[n] * CELL + CELL * 2.0)
	return best


func _push(cost: float, n: int) -> void:
	_heap.append([cost, n])
	var i := _heap.size() - 1
	while i > 0:
		var up := (i - 1) >> 1
		if float(_heap[up][0]) <= float(_heap[i][0]):
			break
		var t: Array = _heap[up]
		_heap[up] = _heap[i]
		_heap[i] = t
		i = up


func _pop() -> int:
	var out := int(_heap[0][1])
	var last: Array = _heap.pop_back()
	if _heap.is_empty():
		return out
	_heap[0] = last
	var i := 0
	while true:
		var c := i * 2 + 1
		if c >= _heap.size():
			break
		if c + 1 < _heap.size() and float(_heap[c + 1][0]) < float(_heap[c][0]):
			c += 1
		if float(_heap[i][0]) <= float(_heap[c][0]):
			break
		var t: Array = _heap[c]
		_heap[c] = _heap[i]
		_heap[i] = t
		i = c
	return out


## Шаг поиска. true - дорога найдена.
func _search() -> bool:
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < SPARE:
		if _heap.is_empty() or _node.size() > 40000:
			if _margin > 0.15:
				_open_path(0.1)  # в обрез, но пройдёт
			else:
				if _log:
					_near_chart()
					var free := []
					for d in MOVES:
						free.append(_fits(d.x, d.y, 0))
					var own := []
					for e: float in [-0.47, 0.0, 0.47]:
						own.append(snappedf(depth(_at + Vector3(sin(_yaw), 0, cos(_yaw)) * v._len * e), 0.1))
					var hit := []
					for m: float in [0.1, -0.15, -0.4]:
						hit.append(_hits(_shapes(m), _at, _yaw).size())
					print("      РУЛЬ стеснён: ходы ", free, ", под корпусом ", own, ", надо ", _low, ", задевает ", hit)
				_fail("корпусу не пройти, поз %d" % _node.size(), 45.0)
			return false
		var i := _pop()
		var n: Array = _node[i]
		var key := Vector3i(n[0], n[1], n[2])
		if _done.has(key):
			continue
		_done[key] = true
		var p := _spot(n)
		if _left(p) <= CELL * 2.0:
			_trace(i)
			return true
		for d in MOVES:
			var x := int(n[0]) + d.x
			var z := int(n[1]) + d.y
			if _done.has(Vector3i(x, z, n[2])):
				continue
			var ok := _fits(x, z, n[2])
			if ok == 0 or not _swept(p, _spot([x, z]), _yaw + int(n[2]) * PI / HEADS):
				continue
			# Вдоль корпуса судно идёт легче, чем боком.
			var a := absf(Vector2(d).normalized().dot(Vector2(0, 1).rotated(-float(n[2]) * PI / HEADS)))
			var g := float(n[4]) + _step * Vector2(d).length() * (1.7 - 0.7 * a) + (6.0 if ok > 1 else 0.0)
			_node.append([x, z, n[2], i, g])
			_push(g + _left(_spot(_node[-1])) * 1.4, _node.size() - 1)
		for e: int in [-1, 1]:
			var h := posmod(int(n[2]) + e, HEADS)
			if _done.has(Vector3i(n[0], n[1], h)) or _fits(n[0], n[1], h) == 0 or _fits(n[0], n[1], int(n[2]) if e > 0 else h, 0.5) == 0:
				continue
			var g := float(n[4]) + v._len * 0.28
			if _low < _well and maxi(absi(int(n[0])), absi(int(n[1]))) <= 2:
				g += v._len  # на мели не разворачивают: сперва сходят с неё
			_node.append([n[0], n[1], h, i, g])
			_push(g + _left(p) * 1.4, _node.size() - 1)
	return false


## Прямые куски одним отрезком: остаются только повороты.
func _trace(i: int) -> void:
	var all := []
	while i >= 0:
		all.push_front(_node[i])
		i = int(_node[i][3])
	lane = []
	for k in range(1, all.size()):
		var a: Array = all[k - 1]
		var b: Array = all[k]
		if k + 1 < all.size():
			var c: Array = all[k + 1]
			if int(c[2]) == int(b[2]) and int(b[2]) == int(a[2]) and int(c[0]) - int(b[0]) == int(b[0]) - int(a[0]) and int(c[1]) - int(b[1]) == int(b[1]) - int(a[1]):
				continue
		lane.append([_spot(b), _yaw + int(b[2]) * PI / HEADS, false])
	if _log:
		print("      РУЛЬ дорога: ", lane.size(), " отрезков, поз ", _node.size(), ", запас ", _margin, ": ", lane.map(func(q: Array) -> String: return "%s %d°" % [(q[0] - _at).snappedf(0.1), int(rad_to_deg(float(q[1]) - _yaw))]))
	_node = []
	_heap = []
	_done = {}
	_fit = {}


## Сколько метров чистой воды по этому курсу от места, где поставят паруса.
func _reach(yaw: float) -> float:
	for n in 16:
		for side: float in [0.0, -0.2, 0.2]:
			var p := _goal + Vector3(-sin(yaw + side), 0, -cos(yaw + side)) * (v._len * 0.5 + n * 6.0)
			_dot.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, _y + 0.5, p.z))
			if depth(p) < v.draft() + 0.7 or not _space.intersect_shape(_dot, 1).is_empty():
				return n * 6.0
	return 96.0


## Куда смотреть носом, чтобы сразу поставить паруса: на заданный курс, а ведёт он обратно в берег или на сваи - туда, где дальше
## всего чисто и куда пускает ветер.
func _outward(b: Mate) -> float:
	if _reach(b.s.course) > 90.0 and b._sails_to(b.s.course):
		return b.s.course
	var best: float = b.s.course
	var most := -1e9
	var home := (_at - _goal) * Vector3(1, 0, 1)  # откуда только что вывели: туда, меж причалов, под парусами не возвращаются
	home = home.normalized() if home.length() > v._len else Vector3.ZERO
	for i in 24:
		var a: float = b.s.course + i * TAU / 24.0
		var score := _reach(a) - absf(angle_difference(b.s.course, a)) * 4.0 - (0.0 if b._sails_to(a) else 90.0)  # носом к ветру на канате оставить - паруса не возьмут
		score -= maxf(0.0, Vector3(-sin(a), 0, -cos(a)).dot(home) - 0.2) * 150.0
		if score > most:
			most = score
			best = a
	return best


# --- ведут


func _set_off(b: Mate) -> void:
	if lane.is_empty():
		_fail("дорога пуста", 5.0)
		return
	# На просторе разворачивают носом в открытую воду: оттуда уходят уже под парусами.
	if _aim < 0:
		lane.append([_goal, _outward(b), true])
	stage = "go"
	_from = _at
	_best = 1e9
	_vain = 0.0
	shove = _dir(lane[0][0])
	if v._len >= 24.0 and not b._kedge_out():
		_fail("верп не завезти", 45.0)
		return
	if tries == 0 and G.player.deck == v and not (is_instance_valid(v.kedge) and v.kedge.fast):
		G.say((Lang.t("%s: отталкиваемся шестами, выводим на чистую воду") if v._len < 24.0 else Lang.t("%s: завозим верп, вытягиваемся на чистую воду")) % b.m.name)


func _dir(p: Vector3) -> Vector3:
	var d := (p - v.global_position) * Vector3(1, 0, 1)
	return d.normalized() if d.length() > 0.3 else shove


## Пока ищут дорогу или идут к шестам, судно стоит на швартовах.
func _keep(dt: float) -> void:
	_move((_at - v.global_position) * Vector3(1, 0, 1) * 0.5, _yaw, dt)


func _move(want: Vector3, yaw: float, dt: float) -> void:
	v.sleeping = false
	var a := (want.limit_length(0.8) - v.linear_velocity * Vector3(1, 0, 1)) * 4.0
	# Сидит на дне и не поддаётся: наваливаются разом, чем дальше, тем крепче, и вывешивают корпус шестами и плечом.
	var sits: bool = stage == "go" and v._touch()
	var off := angle_difference(v.global_rotation.y, yaw)
	var slow := v.linear_velocity.dot(want.normalized()) < want.length() * 0.5
	if sits and want.length() < 0.3 and absf(off) > 0.1:
		slow = absf(v.angular_velocity.y) < 0.05  # на месте только доворачивают
	_drag = minf(4.0, _drag + dt) if sits and slow else maxf(0.0, _drag - dt * 2.0)
	var push := 2.8 + _drag * 1.7
	v.apply_central_force((a.normalized() * push if sits and _drag > 0.5 and slow else a.limit_length(push)) * v.mass + Vector3(0, v.mass * _drag, 0))
	v.apply_torque(Vector3.UP * v.mass * v._len * v._len / 12.0 * clampf((clampf(off * 0.8, -0.16, 0.16) - v.angular_velocity.y) * (3.0 + _drag * 3.0), -0.6 - _drag * 0.6, 0.6 + _drag * 0.6))


## Уже на глубокой воде, впереди чисто, а ветер не в лоб: дальше быстрее под парусами, чем на шестах.
func _sails_now(b: Mate) -> bool:
	if _route.is_empty() or b.s.canvas < 0.05 or not v.rig.spars.any(func(p: Build.Piece) -> bool: return p.data.has("sail")):
		return false
	var fw := (-v.global_basis.z * Vector3(1, 0, 1)).normalized()
	var to := Vector3(-sin(b.s.course), 0, -cos(b.s.course))
	return depth(v.global_position) > v.draft() + 1.0 and fw.dot(to) > 0.85 and Vehicle.wind_dir().dot(to) > -0.2 and not _barred()


var _ripe := 0.0


func _lead(b: Mate, dt: float) -> void:
	var c := v.global_position
	_ripe -= dt
	if _ripe <= 0.0:
		_ripe = 1.0
		if not _back and _sails_now(b):
			_fail("дальше под парусами", 20.0)
			tries = 0
			return
	var to: Vector3 = lane[0][0]
	# Нос и корма равноценны: поворачивают в ближнюю сторону.
	var yaw := float(lane[0][1])
	if not lane[0][2] and absf(angle_difference(v.global_rotation.y, yaw)) > PI * 0.5:
		yaw += PI
	var gap := G.flat(to - c).length()
	var bend := absf(angle_difference(v.global_rotation.y, yaw))
	if gap < (0.7 if lane.size() > 1 else 2.0) and bend < 0.14:
		_from = to
		if lane[0][2]:
			b.s.course = wrapf(yaw, -PI, PI)
		var turned: bool = lane[0][2] or _back
		lane.pop_front()
		_best = 1e9
		_vain = 0.0
		_moor(false)
		if lane.is_empty() and not turned and not _route.is_empty() and v._len < 24.0 and absf(angle_difference(v.global_rotation.y, b.s.course)) > 0.3:
			lane.append([c, b.s.course, true])  # в протоке паруса ставят, когда нос уже по дороге: разворот на ходу кончается на другом берегу
			return
		if lane.is_empty():
			if _log:
				print("      РУЛЬ вышли, место ", c.snappedf(0.1), ", курс %d°, чисто %.0f м" % [int(rad_to_deg(b.s.course)), _reach(b.s.course)])
			stage = ""
			shove = Vector3.ZERO
			tries = 0
			_rest = 8.0
			if _back:
				_rest = 0.0  # вышли назад: отсюда дорогу ищут заново
				_asked = true
				_back = false
			_free()
			_moor(true)
		return
	shove = _dir(to)
	if not b._hauled(dt):
		_at = c
		_yaw = v.global_rotation.y
		v.linear_velocity *= Vector3(1.0 - minf(1.0, dt * 4.0), 1.0, 1.0 - minf(1.0, dt * 4.0))
		return
	if v._len >= 24.0 and not is_instance_valid(v.kedge):
		return
	# По прямой от прошлой точки к этой: в сторону от неё не сносит.
	var pull := 0.8 if v._len < 24.0 else 0.6
	var line := (to - _from) * Vector3(1, 0, 1)
	var want := shove * minf(pull, 0.12 + gap * 0.6)
	if line.length() > 0.5:
		var u := line.normalized()
		var side := (_from - c) * Vector3(1, 0, 1)
		side -= u * side.dot(u)
		want += (side * 0.9).limit_length(0.5)
	want += _off_wall()
	_shun()
	_move(want, yaw, dt)
	var rest := gap + bend * v._len * 0.5
	if rest < _best - 0.15:
		_best = rest
		_vain = 0.0
	else:
		_vain += dt
	if _vain > 9.0:
		# Не идёт: дорогу меряют заново с того места, где стоит.
		tries += 1
		if _log:
			print("      РУЛЬ встали, раз ", tries, ", место ", c.snappedf(0.1), ", до точки %.1f м и %d°" % [gap, int(rad_to_deg(bend))])
			_touch()
		var same := _jam()
		if same == 2 and _retrace(b, 15.0):
			return  # второй раз на том же месте: в третий пойдут уже не отсюда
		if same > 3 and not _route.is_empty() and v._len < 24.0:
			_jams = 0
			tries = 0
			_fail("тем же местом не пройти", 20.0)
			G.folk.elder.voyage.bar(b.s)
		elif tries > 6:
			tries = 0
			_fail("не выйти", 60.0)
		else:
			_begin()


## Борт коснулся сваи или причала: отводят от неё ровно в этом месте.
func _off_wall() -> Vector3:
	var out := Vector3.ZERO
	var body := PhysicsServer3D.body_get_direct_state(v.get_rid())
	if body == null:
		return out  # судна сейчас нет в пространстве
	for i in body.get_contact_count():
		if body.get_contact_collider_object(i) is CharacterBody3D:
			continue
		var n := body.get_contact_local_normal(i) * Vector3(1, 0, 1)
		if n.length() < 0.25:
			continue
		n = n.normalized()
		out += n
		v.apply_force(n * v.mass * 0.8, body.get_contact_local_position(i) - v.global_position)
	return out.limit_length(1.0) * 0.35


## Журнал: чем и обо что держит.
func _touch() -> void:
	var body := PhysicsServer3D.body_get_direct_state(v.get_rid())
	print("        сон ", v.sleeping, " заморожено ", v.freeze, " масса ", int(v.mass), " якорь ", v.moored, " верп ", v.kedge, " сила ", v.constant_force)
	for i in mini(8, body.get_contact_count()):
		var o := body.get_contact_collider_object(i)
		var at := body.get_contact_collider_position(i)
		var what := ""
		if o is CollisionObject3D:
			var own: Object = (o as CollisionObject3D).shape_owner_get_owner((o as CollisionObject3D).shape_find_owner(body.get_contact_collider_shape(i)))
			if own is CollisionShape3D and (own as CollisionShape3D).shape:
				what = "%s %s @%s" % [(own as CollisionShape3D).shape.get_class(), (own as CollisionShape3D).shape.get("size"), (own as CollisionShape3D).global_position.snappedf(0.1)]
		print("        касание: у судна ", (v.global_transform.affine_inverse() * at).snappedf(0.1), " мир ", at.snappedf(0.1), " нормаль ", body.get_contact_local_normal(i).snappedf(0.01), " импульс ", body.get_contact_impulse(i).snappedf(1.0), " ", what)
	_near_chart()


## Чужую лодку на дороге отвязывают и отводят вбок, а прошли - чалят снова.
func _shun() -> void:
	var c := G.flat(v.global_position)
	var half := G.flat(v.global_basis.z) * v._len * 0.5
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o == null or o == v or not o._afloat or o.stowed != null or not _light(o) or o.global_position.distance_to(v.global_position) > (o._len + v._len) * 0.5 + 4.0:
			continue
		var at := G.flat(o.global_position)
		var arm := G.flat(o.global_basis.z) * o._len * 0.5
		var two := Geometry2D.get_closest_points_between_segments(c - half, c + half, at - arm, at + arm)
		if (two[0] - two[1]).length() - (v._wide + o._wide) * 0.5 > 1.2:
			continue
		if o.moored:
			o.moored = false
			_boats.append(o)
		o.sleeping = false
		var side := Vector3.UP.cross(shove)
		if side.dot(o.global_position - v.global_position) < 0.0:
			side = -side
		o.apply_central_force((side * 0.8 + shove * 0.4) * o.mass * clampf(0.9 - o.linear_velocity.dot(side), 0.0, 0.9) * 2.5)


func _moor(all: bool) -> void:
	for i in range(_boats.size() - 1, -1, -1):
		var o := _boats[i]
		if not is_instance_valid(o) or o.driven:
			_boats.remove_at(i)
		elif all or o.global_position.distance_to(v.global_position) > (o._len + v._len) * 0.5 + 5.0:
			o.moored = true
			_boats.remove_at(i)


func _free() -> void:
	_wet = PackedByteArray()
	_far = PackedInt32Array()
	_turn = PackedInt32Array()
	_node = []
	_heap = []
	_done = {}
	_fit = {}


# --- когда звать


## Впереди по носу путь закрыт: под парусами с этого места не уйти.
func _barred() -> bool:
	var fw := (-v.global_basis.z * Vector3(1, 0, 1)).normalized()
	var far := v._len * 0.5 + 25.0
	for k: float in [0.4, 0.7, 1.0]:
		if depth(v.global_position + fw * far * k) < v.draft() + 0.4:
			return true
	var q := _query(Vector3(v._wide * 0.5 + 0.6, 0.9, 12.5), STILL | G.LAYER_VEHICLE)
	q.transform = Transform3D(Basis(Vector3.UP, atan2(-fw.x, -fw.z)), v.global_position * Vector3(1, 0, 1) + fw * (v._len * 0.5 + 12.5) + Vector3(0, G.water.level(v.global_position) + 0.55, 0))
	return v.get_world_3d().direct_space_state.intersect_shape(q, 8).any(func(c: Dictionary) -> bool: return not (c.collider is Vehicle and (c.collider as Vehicle).stowed == v))


## Есть ли где развернуться на месте: вокруг глубоко и пусто.
func _roomy() -> bool:
	_space = v.get_world_3d().direct_space_state
	_y = G.water.level(v.global_position)
	_disc = PhysicsShapeQueryParameters3D.new()
	_disc.collision_mask = STILL
	return _room(v.global_position) < 3
