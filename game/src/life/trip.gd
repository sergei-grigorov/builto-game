class_name Trip
extends RefCounted
## Дорожка по точкам: в дверь, по лестнице, на леса и обратно. Идёт как жильцы деревни (Person._tread): без столкновений, потому что
## косяки и ступени в сетке движения слишком тесные. Наверху можно поработать, а потом спуститься той же дорогой.

const PIECE := 6.0  # двери ищут кусками дороги не длиннее этого
const LOOK := 240.0  # и не дальше этого: дома столько не проходят

var pts := PackedVector3Array()
var acts: Array = []  # что сделать на месте: {t, face, fn, undo, at}
var carry := ""  # что несёт
var hold := Transform3D()  # как держит крупное; единичное место - как обычную ношу
var first := Callable()  # как только пошёл
var after := Callable()  # когда всё кончено
var task := "build"
var pace := 1.5
var hurry := false  # бегом и с ношей
var tool := ""  # чем работает на месте
var haul := ""  # что несёт обратно
var _i := 0
var _t := -1.0
var _done := PackedVector3Array()  # пройденное: по нему и назад
var _back := false
var _doors: Array[int] = []
var _held := -1
var _pause := 0.0


## Просто пройти.
static func walk(way: PackedVector3Array) -> Trip:
	var q := Trip.new()
	q.pts = way
	q._back = true
	return q


## Дойти, сделать дела и вернуться.
static func work(way: PackedVector3Array, list: Array, what := "") -> Trip:
	var q := Trip.new()
	q.pts = way
	q.acts = list
	q.carry = what
	return q


## Бросить дело: чего не успел, вернуть, а самому спуститься. Возвращает дорогу вниз; пусто - уже на земле.
func drop(q: Person) -> Trip:
	for a: Dictionary in acts:
		if a.has("undo"):
			(a.undo as Callable).call()
	acts = []
	if after.is_valid():
		after.call()
		after = Callable()
	_shut()
	if _back:
		return Trip.walk(pts.slice(_i)) if _i < pts.size() else null
	var way := _done.duplicate()
	way.reverse()
	if way.is_empty() or way.size() == 1 and way[0].distance_to(q.global_position) < 0.3:
		return null
	return Trip.walk(way)


## Кадр пути. true - пришёл и всё сделал.
func go(q: Person, dt: float) -> bool:
	q.velocity = Vector3.ZERO
	q.led = Engine.get_physics_frames()  # стремянку, лестницу и леса под ним видно, а тела у них нет: см. Person._propped
	if _doors.is_empty():
		_sane()
		_doors = _find(q.global_position)
		if first.is_valid():
			first.call()
	if _i < pts.size():
		_step(q, dt)
		return false
	if not _back and not acts.is_empty():
		_act(q, dt)
		return false
	if not _back:
		_back = true
		pts = _done.duplicate()
		pts.reverse()
		_doors = _find(q.global_position)  # пока работал, дверь могли навесить: назад идёт уже через неё
		_i = 0
		carry = haul
		return false
	_shut()
	q.stroll = 0.0
	if after.is_valid():
		after.call()
	return true


## Точка без места (Vector3.INF) увела бы человека в никуда: такие выбрасывают.
func _sane() -> void:
	for i in range(pts.size() - 1, -1, -1):
		if not pts[i].is_finite():
			push_warning("дорожка с точкой без места: %s" % [pts])
			pts.remove_at(i)


func _step(q: Person, dt: float) -> void:
	if q.brain:
		q.brain.task = ""
		q.brain.tool = ""
	q.state = "walk"
	_bear(q)
	var to := pts[_i] - q.global_position
	var flat := G.flat(to)
	# Игрок на дороге: немного ждут, а потом протискиваются.
	var near := G.player.global_position - q.global_position
	_pause += dt
	if G.flat(near).length() < 0.85 and absf(near.y) < 1.5 and near.dot(to) > 0.0 and _pause < 5.0:
		q.stroll = 0.0
		return
	_swing(q.global_position)
	var steep := absf(to.y) > flat.length() * 1.2 and absf(to.y) > 0.1
	var sp := (0.95 if steep else 1.0 if carry != "" and not hurry else pace) * dt
	if flat.length() > 0.10:
		q._yaw = lerp_angle(q._yaw, atan2(-to.x, -to.z), 1.0 - exp(-dt * 9.0))
	q.stroll = sp / maxf(dt, 0.001)
	if to.length() > sp:
		q.global_position += to.normalized() * sp
		_skirt(q)
		if _pause < 6.0 or flat.length() > 0.8 or G.flat(pts[_i] - G.player.global_position).length() > 0.65:
			return
		# Игрок встал на самой точке: встаёт рядом, а не топчется.
		_i += 1
		_pause = 0.0
		return
	q.global_position = pts[_i]
	if not _back:
		_done.append(pts[_i])
	_i += 1
	_pause = 0.0


## Протискивается мимо игрока, а не сквозь его голову.
func _skirt(q: Person) -> void:
	var d := (q.global_position - G.player.global_position) * Vector3(1, 0, 1)
	if d.length() >= 0.62 or absf(q.global_position.y - G.player.global_position.y) > 1.5:
		return
	var out := d.normalized() if d.length() > 0.05 else q.global_basis.x
	var to := q.global_position + out * (0.62 - d.length())
	if G.ray(q.global_position + Vector3(0, 0.8, 0), to + out * 0.25 + Vector3(0, 0.8, 0), G.LAYER_BUILD | G.LAYER_VEHICLE).is_empty():
		q.global_position = to


## Мебель несут в полный размер: длинную над головой, остальную перед собой.
func _bear(q: Person) -> void:
	q._carry(carry)
	if carry == "" or hold == Transform3D():
		q.bearing = false
		return
	q._load.mesh = G.mesh(Items.get_def(carry).part.mesh)
	q._load.transform = hold
	q.bearing = hold.origin.y > 1.5


func _act(q: Person, dt: float) -> void:
	var a: Dictionary = acts[0]
	q.stroll = 0.0
	if a.has("at") and (a.at as Vector3).distance_to(q.global_position) > 0.12:
		# Подвинуться вдоль стены или по настилу.
		var to := (a.at as Vector3) - q.global_position
		q.state = "walk"
		_bear(q)
		q._yaw = lerp_angle(q._yaw, atan2(-to.x, -to.z), 1.0 - exp(-dt * 8.0))
		q.global_position += to.limit_length(1.1 * dt)
		q.stroll = 1.1
		return
	if _t < 0.0:
		_t = float(a.t)
		q._work = 0.0
	var f: Vector3 = (a.face as Vector3) - q.global_position
	q._yaw = lerp_angle(q._yaw, atan2(-f.x, -f.z), 1.0 - exp(-dt * 8.0))
	q.state = "work"
	q._carry("")
	q.bearing = false
	if q.brain:
		q.brain.task = task
		q.brain.tool = tool if tool != "" else Folk.arm(q.village, "hammer") if task == "build" else ""
	q._on = true
	_t -= dt * (Squad.zeal((q.brain as Mate).m) if q.brain is Mate else 1.0)
	if _t <= 0.0:
		_t = -1.0
		acts.pop_front()
		(a.fn as Callable).call()
		if acts.is_empty():
			q._on = false
			if q.brain:
				q.brain.task = ""


## Двери рядом с дорогой: открывает и закрывает за собой. Дорогу смотрят короткими кусками: поиск в ядре перебирает клетки шара, и на
## отрезке в сотни метров это миллионы пустых клеток - игра вставала намертво.
func _find(from: Vector3) -> Array[int]:
	var out: Array[int] = [-1]
	if not from.is_finite():
		return out
	var up := Vector3(0, 0.9, 0)
	var a := from
	var left := LOOK
	for p in pts:
		var n := maxi(1, ceili(a.distance_to(p) / PIECE))
		for i in n:
			if left <= 0.0:
				return out
			var c := a.lerp(p, float(i) / n)
			var e := a.lerp(p, float(i + 1) / n)
			left -= maxf(c.distance_to(e), 0.1)
			for id in G.build.structure.near((c + e) * 0.5 + up, c.distance_to(e) * 0.5 + 0.4):
				var q: Build.Piece = G.build.parts.get(id)
				if q and q.item == "door" and not id in out and Geometry3D.get_closest_point_to_segment(q.xf.origin, c + up, e + up).distance_to(q.xf.origin) < 0.75:
					out.append(id)
		a = p
	return out


func _swing(p: Vector3) -> void:
	if _held >= 0:
		var q: Build.Piece = G.build.parts.get(_held)
		if q == null or G.flat(q.xf.origin - p).length() > 1.35:
			_shut()
	for id in _doors:
		var q: Build.Piece = G.build.parts.get(id) if id >= 0 else null
		if q and _held < 0 and G.flat(q.xf.origin - p).length() < 1.2 and absf(q.xf.origin.y - p.y - 0.9) < 1.4 and Doorway.swing(id, true):
			_held = id


func _shut() -> void:
	if _held >= 0:
		Doorway.swing(_held, false)
	_held = -1
