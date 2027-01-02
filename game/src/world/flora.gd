class_name Flora
extends Node3D
## Растения, валуны и то, что лежит на земле. Рядом - живые предметы, вдали - лёгкие силуэты.

const CELL := 16.0
const FAR := 48.0

var gone: Dictionary = {}  # id -> день, когда отрастёт (0 - никогда)
var planted: Dictionary = {}  # id -> {k, p, day}
var crops: Dictionary = {}  # "x,z" -> {k, p, g рост, w вода}
var _rock_hp: Dictionary = {}  # id -> сколько ударов осталось
var chops: Dictionary = {}  # id -> {cut: PackedFloat32Array, node}
var _near: Dictionary = {}  # Vector2i -> {items, sets, nodes, body}, sets - что где стоит: имя -> числа для MultiMesh
var _far: Dictionary = {}  # Vector2i -> числа картинок, рисует их все field
var field := Scape.Field.new("trees", FAR)
var _far_wait: Dictionary = {}
var _grass: Dictionary = {}
var _grass_wait: Dictionary = {}
var _lawn: Lawn = null
var _rims: Dictionary = {}  # валики дёрна над ямами: плитка -> узел или null
var _stones: Dictionary = {}  # камни на дорогах: плитка -> узел (null - дорог тут нет)
var _center := Vector2i(99999, 0)
var _falling: Array[Dictionary] = []
var _crop_nodes: Dictionary = {}
var _crop_dirty := true  # пересмотреть все грядки
var _beds: Dictionary = {}  # клетка -> её посевы: {ключ: true}
var _bed_due: Dictionary = {}  # клетки, где посевы сменили вид
var _rows: Array = []  # до каких посевов в этом обходе рост ещё не дошёл
var _tick := 0.0
var _look := 0.0
var _queue: Array[Vector2i] = []


static func cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


## Клетки держим кругом, а не квадратом: столько же их и нужно, зато модели стоят на одно и то же расстояние во все стороны.
## Что из них видно вблизи, а что вдали, решает само растение, см. reach.gdshaderinc.
func update_around(p: Vector3) -> void:
	var c := cell(p)
	if c == _center and G.flat(p - _chose).length_squared() < 4.0:
		if _groups.has(BY) and G.flat(p - _by_at).length_squared() > 1.5:
			_at.x = p.x  # см. _closest: список ближних - вокруг нынешнего места
			_at.z = p.z
			if G.flat(p - _by_at).length_squared() > 4.4:
				_stale[BY] = true  # рабочий поток не поспел, а ждать дольше запаса нельзя
			elif not _by_busy:
				_ask_closest()
		return
	_at = p
	_chose = p
	var r := domain()
	if r != _domain:
		_domain = r
		_spans()
	for k: Vector2i in _near.keys():
		if _gap(k, 1, p).x > r + 5.0:
			_free_cell(k)
	var n := ceili(r / CELL)
	for dx in range(-n, n + 1):
		for dz in range(-n, n + 1):
			var k := c + Vector2i(dx, dz)
			if not _near.has(k) and not _queue.has(k) and _half.get("k") != k and not _plans.has(k) and _gap(k, 1, p).x < r:
				_queue.append(k)
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - c).length_squared() < (b - c).length_squared())
	_choose(p)
	if c == _center:
		return
	_center = c
	if _lawn == null:
		_lawn = Lawn.new()
	# В игре - по шагу за кадр: всё сразу было бы рывком на каждой новой клетке.
	_steps = [_far_around.bind(p), _stones_around.bind(c), _grass_around.bind(c), _lawn.around.bind(c)]
	if G.player == null or not G.player.active and not G.game.veiled:
		while not _steps.is_empty():
			(_steps.pop_back() as Callable).call()


var _at := Vector3(1e6, 0, 1e6)  # где был игрок, когда смотрели в прошлый раз
var _domain := 0.0
var _chose := Vector3(1e6, 0, 1e6)  # где он был, когда выбирали клетки и ступени: _at уходит за ним чаще, и по нему их не выбирали бы до самой новой клетки


## До скольких метров растут настоящие растения; дальше деревья, кусты и скалы - картинками.
static func domain() -> float:
	return G.terrain.radius * CELL + 4.0


## Ближний и дальний край плитки от игрока. side - сколько клеток в её стороне.
static func _gap(k: Vector2i, side: int, p: Vector3) -> Vector2:
	var half := CELL * 0.5 * side
	var d := Vector2(absf(p.x - k.x * CELL * side - half), absf(p.z - k.y * CELL * side - half))
	return Vector2(Vector2(maxf(d.x - half, 0.0), maxf(d.y - half, 0.0)).length(), (d + Vector2(half, half)).length())


var _steps: Array[Callable] = []


## Всё ли вокруг посажено: дощечка загрузки ждёт этого.
func settled() -> bool:
	return _queue.is_empty() and _steps.is_empty() and _half.is_empty() and _plans.is_empty() and _far_due.is_empty() and _far_wait.is_empty()


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"лес", since)


func _each_frame(dt: float) -> void:
	var began := Time.get_ticks_usec()
	var since := Laps.open()
	if _lawn != null:
		_lawn.flush()
	since = Laps.cut(&"лес: карта дёрна", since)
	var held := _held
	_held = []
	for f: Callable in held:
		f.call()
	if not _swaps.is_empty():
		_step_swaps(dt)
	since = Laps.cut(&"лес: ждало ямы", since)
	var quota := 1 if G.player and G.player.active else 6
	var play: bool = G.player != null and G.player.active
	var some: bool = not _steps.is_empty() or not _grown.is_empty() or not _stale.is_empty()
	var ours: bool = some and (not play or _hot or G.turn(&"лес", 1.5))
	var did := false  # за раз - одно: или шаг обхода, или клетка, или ступень
	if not _half.is_empty():
		var q := _half
		_half = {}
		if _gap(q.k, 1, _at).x < _domain + 5.0:
			_plant_cell(q)
			_hot = true  # дерево на глазах сменилось пнём: его ступени ждать не могут
		quota = 0
		did = true
	elif ours and not _steps.is_empty():
		(_steps.pop_back() as Callable).call()
		quota = 0
		did = true
	elif not _grown.is_empty() and (ours or play and _gap(_grown[0].k, 1, G.player.global_position).x < domain()):
		_sow()
		did = true
	while quota > 0 and not _queue.is_empty():
		var k: Vector2i = _queue.pop_front()
		if _gap(k, 1, _at).x < _domain + 5.0:
			if not (G.player and G.player.active):
				_build_cell(k)
				if G.game.veiled and Time.get_ticks_usec() - began > 8000:
					break  # за дощечкой тоже по кадру: клетки, что не успели, посадим в следующем
			elif _pressing.has(k):
				_half = _plan_cell(k)
			elif _plans.size() < PLANS:
				_ask_plan(k)
			else:
				_queue.push_front(k)
			quota -= 1
		_pressing.erase(k)
	_show(ours and (_hot or not did or not play))
	Laps.shut(&"лес: клетки и ступени", since)
	since = Laps.open()
	_far_step()
	field.flush(_far, self, _at, dt, G.player == null or not G.player.active)
	Laps.shut(&"лес: даль", since)
	since = Laps.open()
	_fall(dt)
	since = Laps.cut(&"лес: падает дерево", since)
	_veil_t -= dt
	if _veil_t < 0.0 and G.player != null:
		_veil_t = 0.12
		_veil(G.player.eye())
	since = Laps.cut(&"лес: деревья у глаз", since)
	if not _fresh.is_empty():
		_fresh_t -= dt
		if _fresh_t < 0.0:
			var k: Vector2i = _fresh.keys()[0]
			_fresh.erase(k)
			if _near.has(k) and not k in _queue:
				_queue.append(k)
			if _grass.has(k):
				_ask_grass(k)
	_look -= dt
	if _look < 0.0:
		_look = 0.12
		_regrass()
	since = Laps.cut(&"лес: трава", since)
	_tick -= dt
	if _tick < 0.0:
		_tick = 2.0
		_grow_rows(INF)  # прошлый обход обычно давно кончен
		_rows = crops.keys()
	_grow_rows(Time.get_ticks_usec() + G.us(250))
	_draw_crops()
	Laps.shut(&"лес: грядки", since)
	G.spent(began)


func _season_ok(d: Dictionary) -> bool:
	return not d.has("season") or (d.season as Array).has(G.sky.season())


func items_of(k: Vector2i) -> Array:
	var raw := G.world.scatter(k.x, k.y, CELL)
	var ids := _ids(raw)
	return _items(raw, ids, _lost(ids)[0]) + _sown(k)


## Имена всего, что само выросло в клетке, по порядку.
static func _ids(raw: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	for i in raw.size() / 8:
		out.append("%d" % int(raw[i * 8 + 7]))
	return out


## Чего из этого сейчас нет и на каких кустах обобраны ягоды: [{имя: true}, {имя: true}].
func _lost(ids: PackedStringArray) -> Array:
	var no := {}
	var bare := {}
	for id in ids:
		if gone.has(id):
			if gone[id] == 0 or G.sky.day() < gone[id]:
				no[id] = true
			else:
				gone.erase(id)
		if gone.has("b" + id) or G.sky.day() < int(gone.get("f" + id, 0)):
			bare[id] = true
	return [no, bare]


static func _items(raw: Variant, ids: PackedStringArray, no: Dictionary) -> Array:
	var out := []
	for i in ids.size():
		if no.has(ids[i]):
			continue
		var o := i * 8
		out.append({"k": int(raw[o + 6]), "id": ids[i], "p": Vector3(raw[o], raw[o + 1], raw[o + 2]), "s": raw[o + 3], "a": raw[o + 4], "t": raw[o + 5]})
	return out


## Посаженное в этой клетке руками.
func _sown(k: Vector2i) -> Array:
	var out := []
	for id: String in planted:
		var q: Dictionary = planted[id]
		var p: Vector3 = q.p
		if cell(p) == k:
			var age: float = G.sky.time - float(q.day)
			out.append({"k": q.k, "id": id, "p": p, "s": clampf(0.12 + age / 4.0, 0.12, 1.0), "a": p.x * 7.0, "t": 0.5, "young": age < 3.0})
	return out


func _mesh_name(d: Dictionary, it: Dictionary, lod: int) -> String:
	var n := _kin(d, it)
	return "%s_l%d" % [n, lod] if G.has_mesh("%s_l%d" % [n, lod]) else n


## Что это за растение: имя модели без ступени подробности.
func _kin(d: Dictionary, it: Dictionary) -> String:
	return _kin_of(d, it, d.t == "berry" and (not _season_ok(d) or gone.has("b" + str(it.id))) or d.m == "apple" and G.sky.day() < int(gone.get("f" + str(it.id), 0)))


static func _kin_of(d: Dictionary, it: Dictionary, bare: bool) -> String:
	var v := int(it.t * 0.999 * int(d.get("v", 1)))
	match str(d.t):
		"tree", "rock", "bush", "berry":
			if bare:
				return "bush0" if d.t == "berry" else "%s_bare%d" % [d.m, v]
			return "%s%d" % [d.m, v]
		"deco":
			return "%s%d" % [d.m, v]
		"pick":
			if d.has("v"):
				return "%s%d" % [d.m, v]
	return "mushroom2" if d.m == "mushroom" and it.t > 0.5 else d.m


static func item_xf(it: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, it.a).scaled(Vector3.ONE * float(it.s)), it.p)


func _free_cell(k: Vector2i) -> void:
	for n: Node in _near[k].nodes:
		n.queue_free()
	if _near[k].body:
		_near[k].body.queue_free()
	_near.erase(k)
	_touch(k)


# --- ступени подробности
# Растения одного вида, стоящие рядом, рисует один MultiMesh. Средняя ступень собрана по клетке, дальние и мелочь - по четыре
# клетки разом: вызовов отрисовки меньше, чем было по одной. Самых подробных у игрока единицы, они в одном множестве, см. _closest.
# Где ступени встречаются, стоят обе, и каждое дерево само выбирает свою: сменяются они по одному, а не целым рядом клеток.

const BODY := 7.0  # до скольких метров дерево самое подробное
const FORM := 19.0  # а до скольких - среднее
const OWN := 0.16  # у каждого растения своя поправка к расстоянию, см. reach_of в reach.gdshaderinc
const MELT := 1.5  # за сколько метров картинка проступает: коротко, чтобы, стоя на месте, не видеть вокруг деревьев в ряби
const LOW := 2  # ступень простых моделей, поверх которых проступает картинка
const FADE := 3  # простые, у которых картинки нет: к краю уменьшаются до нуля
const SMALL := 4  # цветы, палки, камешки: одна модель, к краю уменьшаются
const TILE := 2  # клеток в стороне плитки у трёх последних
const BARE: Array[String] = ["pebble", "stick", "fern", "flint", "agave", "seagrass0", "seagrass1", "starfish0", "starfish1", "pondweed", "lily0", "lily1", "flower0", "flower1", "flower2", "flower3"]  # лежит плашмя, тень не видна

var _groups: Dictionary = {}  # Vector3i(x, ступень, z) -> {имя сетки: узел}
var _stale: Dictionary = {}  # какие из них собрать заново
var _casters: Dictionary = {}  # имя сетки -> узел, который рисует только тени: их видно сразу все, делить незачем
var _dim := false  # тени пора пересобрать
var _dim_t := 0.0


static func _side(step: int) -> int:
	return TILE if step >= LOW else 1


## Где кончается последняя модель: картинка к этому месту проступила вся.
static func _edge() -> float:
	return domain() * (1.0 - OWN)


func _spans() -> void:
	var e := _edge()
	var all := [Vector3(0, BODY, 0), Vector3(BODY, FORM, 0), Vector3(FORM, e + 0.4, 0), Vector3(FORM, e, 7.0), Vector3(0.0, e, 6.0)]
	for i in all.size():
		for m: String in ["leaf", "multi", "ink"]:
			G.mat("%s:%d" % [m, i]).set_shader_parameter("span", Vector4(all[i].x, all[i].y, all[i].z, 1.0 / all[i].z if all[i].z > 0.0 else 0.0))
	Scape.mat("trees").set_shader_parameter("melt", Vector2(e - MELT, e))


## Какие ступени нужны вокруг игрока. Чуть с запасом, а убираем позже, чем ставим: на границе ничего не мигает.
func _choose(p: Vector3) -> void:
	var need := {}
	for step: int in [1, LOW, FADE, SMALL]:
		var t := _side(step)
		var from: float = [0.0, BODY, FORM, FORM, 0.0][step]
		var to: float = [BODY / (1.0 - OWN), FORM / (1.0 - OWN), _domain, _domain, _domain][step]
		var lo := cell((p - Vector3.ONE * (to + 5.0)) / t)
		var hi := cell((p + Vector3.ONE * (to + 5.0)) / t)
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				var g := Vector3i(x, step, z)
				var slack := 6.5 if _groups.has(g) else 4.5  # место игрока здесь отстаёт до двух метров, см. update_around
				var d := _gap(Vector2i(x, z), t, p)
				if d.y > from - slack and d.x < to + slack:
					need[g] = true
	need[BY] = true
	for g: Vector3i in _groups.keys():
		if not need.has(g):
			for n: Node in _groups[g].values():
				n.queue_free()
			_groups.erase(g)
			_stale.erase(g)
			_blank.erase(g)
			if _few.has(g):
				var names: Array = _few[g].keys()
				_rare(g, {})
				_scatter(g.y, names)
	for g: Vector3i in need:
		if not _groups.has(g):
			_groups[g] = {}
			_stale[g] = true
			_blank[g] = [[Vector2i(g.x, g.z), _side(g.y)]]
	_dim = true


## В клетке что-то сменилось: пересобрать всё, во что она входит. fresh - прежде её не было вовсе, и её растений не рисует пока никто.
func _touch(k: Vector2i, fresh := false) -> void:
	for step: int in [1, LOW, FADE, SMALL]:
		var t := _side(step)
		var g := Vector3i(floori(float(k.x) / t), step, floori(float(k.y) / t))
		if _groups.has(g):
			_stale[g] = true
			if fresh:
				(_blank.get_or_add(g, []) as Array).append([k, 1])
	if _groups.has(BY) and _gap(k, 1, _at).x < BODY + 5.0:
		_stale[BY] = true
	_dim = true


var _blank: Dictionary = {}  # ступень на плитке -> [[клетка, сколько клеток в стороне]]: чего на ней ещё ни разу не рисовали


## Пора ли рисовать то, чего на этой ступени ещё нет: игрок подошёл так, что прежняя ступень эти растения уже отпустила.
func _due(g: Vector3i, p: Vector3) -> bool:
	if g == BY:
		return false  # у самых ближних своя очередь
	var from: float = [0.0, BODY, FORM, FORM, 0.0][g.y]
	var to: float = (FORM if g.y == 1 else _edge()) / (1.0 - OWN)
	for q: Array in _blank[g]:
		var d := _gap(q[0], q[1], p)
		if d.y > from - 0.5 and d.x < to + 0.5:
			return true
	return false


## Очередные ступени: в игре по одной-две за кадр, ближние первыми.
func _show(ours: bool) -> void:
	if G.player != null and G.player.active and not _blank.is_empty():
		# Обычно ступень собрана загодя. А если очередь не поспела, ждать её нельзя: дерево на бегу пропадало на секунду.
		var p := G.player.global_position
		var most := 2
		for g: Vector3i in _blank.keys():
			if most > 0 and _due(g, p):
				_assemble(g)
				most -= 1
	var play := G.player != null and G.player.active
	var quota := 999 if not play else 2 if _hot else 1 if ours else 0
	if play and _stale.has(BY) and quota == 0:
		_assemble(BY)  # самые ближние стоят у самых глаз
	while quota > 0 and not _stale.is_empty():
		var best: Vector3i
		var bd := INF
		for g: Vector3i in _stale:
			var d := _gap(Vector2i(g.x, g.z), _side(g.y), _at).x + g.y if g != BY else -1.0
			if d < bd:
				bd = d
				best = g
		_assemble(best)
		quota -= 1
	_hot = _hot and not _stale.is_empty()
	_dim_t -= get_process_delta_time()
	if not _cast_due.is_empty():
		_cast_some(6)
	elif _dim and (_dim_t < 0.0 or not play):
		_dim = false
		_dim_t = 0.25
		_shadows()


func _assemble(g: Vector3i) -> void:
	Laps.made(&"ступень леса")
	_stale.erase(g)
	_blank.erase(g)
	var t := _side(g.y)
	var all := {}
	if g == BY:
		_by_no += 1  # что считают в стороне, уже не нужно
		_by_busy = false
		_by_at = _at
		all = _closest(_rows_near(), _at)
	for x in t if g != BY else 0:
		for z in t:
			var sets: Dictionary = _near.get(Vector2i(g.x * t + x, g.z * t + z), {}).get("sets", {})
			for n: String in sets:
				if (g.y == SMALL) == _stepped(n) or g.y >= LOW and g.y < SMALL and (g.y == LOW) != Scape.has(picture(n)):
					continue
				var m := "%s_l%d" % [n, mini(g.y, 2)] if g.y != SMALL else "%s_l0" % n if G.has_mesh(n + "_l0") else n
				if all.has(m):
					all[m].append_array(sets[n])
				else:
					all[m] = (sets[n] as PackedFloat32Array).duplicate()
	_dress(g, all)


## Надеть на ступень эти множества: {имя сетки: места}.
## Кого на плитке единицы, тех рисует одно множество на всю ступень: каждое второе множество держало одно растение.
func _dress(g: Vector3i, all: Dictionary) -> void:
	if g != BY:
		var few := {}
		for m: String in all.keys():
			if (all[m] as PackedFloat32Array).size() <= FEW * 12:
				few[m] = all[m]
				all.erase(m)
		if few != _few.get(g, {}):
			var names: Array = few.keys() + (_few.get(g, {}) as Dictionary).keys()
			_rare(g, few)
			_scatter(g.y, names)
	_wear(g, all)


const FEW := 3
var _few: Dictionary = {}  # ступень на плитке -> {имя сетки: места} тех, кого там не больше FEW
var _spread: Dictionary = {}  # ступень -> {имя сетки: узел}


var _places: Dictionary = {}  # ступень -> {имя сетки: {плитка: места}}: то же, что _few, но с другого конца


func _rare(g: Vector3i, few: Dictionary) -> void:
	var by: Dictionary = _places.get_or_add(g.y, {})
	for m: String in _few.get(g, {}):
		(by[m] as Dictionary).erase(g)
	for m: String in few:
		(by.get_or_add(m, {}) as Dictionary)[g] = few[m]
	if few.is_empty():
		_few.erase(g)
	else:
		_few[g] = few


## Пересобрать общие множества ступени: только эти сетки.
func _scatter(step: int, names: Array) -> void:
	var on: Dictionary = _spread.get_or_add(step, {})
	var done := {}
	for m: String in names:
		if done.has(m):
			continue
		done[m] = true
		var f := PackedFloat32Array()
		for b: PackedFloat32Array in _places[step].get(m, {}).values():
			f.append_array(b)
		if f.is_empty():
			if on.has(m):
				(on[m] as Node).queue_free()
				on.erase(m)
			continue
		if not on.has(m):
			on[m] = _crowd(m, G.live_mat(m, true, step))
			Shade.cast(on[m], false)
		_fill(on[m], f)


func _wear(g: Vector3i, all: Dictionary) -> void:
	var was: Dictionary = _groups[g]
	for m: String in was.keys():
		if not all.has(m):
			was[m].queue_free()
			was.erase(m)
	for m: String in all:
		if not was.has(m):
			was[m] = _crowd(m, G.live_mat(m, true, g.y))
			Shade.cast(was[m], false)
		_fill(was[m], all[m])


const BY := Vector3i(0, 0, 0)  # самая подробная ступень одна на всех, а не по клеткам


## Кто стоит так близко, что рисуется самым подробным. С запасом на полтора шага: дальше список собирается заново.
static func _closest(rows: Array, at: Vector3) -> Dictionary:
	var out := {}
	for q: Array in rows:
		var b: PackedFloat32Array = q[1]
		var m: String = q[0] + "_l0"
		for i in range(0, b.size(), 12):
			if reach_of(b[i + 3], b[i + 11], at) < BODY + 2.5:
				if not out.has(m):
					out[m] = PackedFloat32Array()
				out[m].append_array(b.slice(i, i + 12))
	return out


## Все растения клеток, которых касается самая подробная ступень: [[имя, места]].
func _rows_near() -> Array:
	var out := []
	for k: Vector2i in _near:
		if _gap(k, 1, _at).x > (BODY + 2.5) / (1.0 - OWN):
			continue
		var sets: Dictionary = _near[k].sets
		for n: String in sets:
			if _stepped(n):
				out.append([n, sets[n]])
	return out


var _by_no := 0
var _by_busy := false


## На ходу ближних перебирает рабочий поток: каждые полтора метра это сотни растений.
func _ask_closest() -> void:
	_by_no += 1
	_by_busy = true
	var no := _by_no
	var at := _at
	var rows := _rows_near()
	var me := get_instance_id()
	Mill.add(func() -> void:
		var all := _closest(rows, at)
		(func() -> void:
			var f := instance_from_id(me) as Flora
			if f != null and f._by_no == no and f._groups.has(BY):
				f._by_busy = false
				f._by_at = at
				f._dress(BY, all)).call_deferred(), Mill.RUSH, at, false)


var _by_at := Vector3(1e6, 0, 1e6)


## То же, что reach_of в reach.gdshaderinc.
static func reach_of(x: float, z: float, p: Vector3) -> float:
	var own := x * 1.0015 + z * 1.4108
	return Vector2(x - p.x, z - p.z).length() * (1.0 - OWN * (own - floorf(own)))


## Какая картинка заменяет растение вдали: ягод на кусте оттуда не видно, морские скалы похожи.
static func picture(n: String) -> String:
	return "bush0" if n == "berry0" else "stack0" if n == "stack1" else n


## Есть ли у растения ступени подробности. Валун и кактус и так простые.
static func _stepped(n: String) -> bool:
	return G.has_mesh(n + "_l2") and not n.begins_with("rock0") and not n.begins_with("rock1") and not n.begins_with("cactus")


func _crowd(mesh_name: String, m: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = G.mesh(mesh_name)
	var n := G.many()
	n.multimesh = mm
	n.material_override = m
	add_child(n)
	return n


static func _fill(n: MultiMeshInstance3D, f: PackedFloat32Array) -> void:
	if n.multimesh.instance_count != f.size() / 12:
		n.multimesh.instance_count = f.size() / 12
	n.multimesh.buffer = f
	n.set_meta(&"places", f)  # проверкам: спрашивать места у отрисовки - ждать её поток


## Тень рисует модель попроще: силуэт тот же, а граней втрое меньше. К краю карты теней она тает сама, см. caster.gdshader.
func _shadows() -> void:
	var all := {}
	for k: Vector2i in _near:
		var d := _gap(k, 1, _at).x
		if d > Shade.REACH:
			continue
		var sets: Dictionary = _near[k].sets
		for n: String in sets:
			if n in BARE:
				continue
			var m := n + ("_l1" if d < 4.0 else "_l2") if _stepped(n) else n + "_l1" if G.has_mesh(n + "_l1") else n
			if all.has(m):
				all[m].append_array(sets[n])
			else:
				all[m] = (sets[n] as PackedFloat32Array).duplicate()
	for m: String in _casters.keys():
		if not all.has(m):
			_casters[m].queue_free()
			_casters.erase(m)
	_cast_due = all
	if G.player == null or not G.player.active:
		_cast_some(999)


var _cast_due: Dictionary = {}  # тени, которым ещё отдать новые места


## Видов вокруг три десятка: по нескольку за кадр.
func _cast_some(most: int) -> void:
	for m: String in _cast_due.keys().slice(0, most):
		if not _casters.has(m):
			_casters[m] = _crowd(m, G.mat("caster"))
			Shade.cast(_casters[m], true, true)
		_fill(_casters[m], _cast_due[m])
		_cast_due.erase(m)


## Всё, чем нарисованы растения, с именами: [[ступень, имя сетки, узел]]. Замерам и проверкам.
func sets() -> Array:
	var out := []
	for g: Vector3i in _groups:
		for m: String in _groups[g]:
			out.append([g.y, m, _groups[g][m]])
	for s: int in _spread:
		for m: String in _spread[s]:
			out.append([s, m, _spread[s][m]])
	return out


## Всё, чем нарисованы растения: замерам и проверкам.
func views(step := -1) -> Array:
	var out := []
	for g: Vector3i in _groups:
		if step < 0 or g.y == step:
			out.append_array(_groups[g].values())
	for s: int in _spread:
		if step < 0 or s == step:
			out.append_array(_spread[s].values())
	return out


var _veiled: Array[MeshInstance3D] = []  # деревья рядом с игроком: стоят отдельно от своей клетки
var _veil_t := 0.0


static var _skirts: Dictionary = {}  # модель -> радиус хвои по высоте, через SKIRT метров
const SKIRT := 0.25

## Как далеко от ствола достаёт хвоя на этой высоте, в мерках модели.
static func _skirt(name: String, y: float) -> float:
	if not _skirts.has(name):
		# Обычно уже посчитано за дощечкой загрузки, см. Sight.warm: перебор граней и ожидание видеосервера в кадре - это рывок.
		Laps.asked(&"хвоя")
		_skirts[name] = skirt_of(G.mesh(name).surface_get_arrays(0))
	var k := floori(y / SKIRT)
	return _skirts[name][k] if k >= 0 and k < 80 else 0.0


## a - списки точек модели. Считает и рабочий поток.
static func skirt_of(a: Array) -> PackedFloat32Array:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var kind: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var out := PackedFloat32Array()
	out.resize(80)
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	for t in range(0, idx.size(), 3):
		if roundi(kind[idx[t]].x) < 1 or roundi(kind[idx[t]].x) > 3:
			continue
		var p := [v[idx[t]], v[idx[t + 1]], v[idx[t + 2]]]
		var far := maxf(Vector2(p[0].x, p[0].z).length(), maxf(Vector2(p[1].x, p[1].z).length(), Vector2(p[2].x, p[2].z).length()))
		for k in range(clampi(floori(minf(p[0].y, minf(p[1].y, p[2].y)) / SKIRT), 0, 79), clampi(floori(maxf(p[0].y, maxf(p[1].y, p[2].y)) / SKIRT), 0, 79) + 1):
			out[k] = maxf(out[k], far)
	return out


const BOUGH := 8.0  # дальше этого от глаз ни одна крона до них не достаёт

## Деревья клетки. Растений в ней сотня, деревьев - единицы, а меняются они, только когда клетку сажают заново.
static func _trees_of(cell_: Dictionary) -> Array:
	if not cell_.has("trees"):
		cell_.trees = (cell_.items as Array).filter(func(it: Dictionary) -> bool: return FloraDefs.LIST[it.k].t == "tree")
	return cell_.trees


## Деревья, до кроны которых рукой подать, рисует свой материал: у него листва вплотную к глазам тает, и в ель можно зайти.
## Из общего множества такое дерево на это время пропадает - по месту, см. near_a в leaf.gdshaderinc.
func _veil(eye: Vector3) -> void:
	var near := []
	var c := cell(eye)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k := c + Vector2i(dx, dz)
			if not _near.has(k) or _gap(k, 1, eye).x > BOUGH:
				continue
			for it: Dictionary in _trees_of(_near[k]):
				var d: Dictionary = FloraDefs.LIST[it.k]
				if _hacked(it.id):
					continue
				var far := G.flat(it.p - eye).length() - float(CROWN.get(d.m, 1.5)) * float(it.s)
				if far < 1.6 and absf(it.p.y - eye.y) < 12.0:
					near.append([far, _mesh_name(d, it, 0), item_xf(it), d.m in ["fir", "pine"], it.id])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	near = near.slice(0, 4)
	# У каждого дерева свой узел, пока оно рядом: порядок по близости меняется на каждом шагу, и деревья менялись бы узлами.
	var seat: Array = [null, null, null, null]
	for i in mini(4, _veiled.size()):
		for q: Array in near:
			if _veiled[i].visible and str(_veiled[i].get_meta("tree", "")) == str(q[4]):
				seat[i] = q
	for q: Array in near:
		if not seat.any(func(o: Variant) -> bool: return is_same(o, q)):
			seat[seat.find(null)] = q
	near = seat
	var at := PackedVector2Array()
	for i in 4:
		if near[i] == null or not G.live_mat(near[i][1], true) == G.mat("leaf"):
			at.append(Vector2(1e9, 1e9))
			if i < _veiled.size():
				_veiled[i].visible = false
				_veiled[i].set_meta("into", 0.0)
			continue
		while i >= _veiled.size():
			var n := MeshInstance3D.new()
			# Узел переставляют от дерева к дереву. Сглаживай его движок, он пару кадров летел бы через поляну, а на месте дерева
			# зияла бы ямка от комля: из общего множества оно уже убрано.
			n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			n.visible = false
			n.material_override = G.mat("leaf_near")
			Shade.cast(n, false)
			add_child(n)
			_veiled.append(n)
		if str(_veiled[i].get_meta("tree", "")) != str(near[i][4]):
			_veiled[i].set_meta("tree", str(near[i][4]))
			_veiled[i].set_meta("into", 0.0)
		_veiled[i].mesh = G.mesh(near[i][1])
		_veiled[i].transform = near[i][2]
		_veiled[i].visible = true
		# Снаружи хвоя сплошная. А когда глаза внутри конуса, ярусы проходят у самого лица: ветви рядом тают, ствол стоит.
		var o := (near[i][2] as Transform3D).affine_inverse() * eye
		# В шапку лиственного голова входит сразу вся: изнутри это клочья изнанки, обрубки сучьев и яблоки с голову. Она тает целиком, а из дерева только то, что у самого лица.
		var deep := _skirt(near[i][1], o.y) - Vector2(o.x, o.z).length()
		var into := smoothstep(-0.05, 0.30, deep) if near[i][3] else smoothstep(-0.30, 0.05, deep)
		into = move_toward(float(_veiled[i].get_meta("into", 0.0)), into, 0.25 if near[i][3] else 0.5)
		_veiled[i].set_instance_shader_parameter("melt", 0.66 if near[i][3] else 2.0 * (near[i][2] as Transform3D).basis.y.length() + 1.0)
		_veiled[i].set_meta("into", into)
		_veiled[i].set_instance_shader_parameter("into", into)
		at.append(G.flat((near[i][2] as Transform3D).origin))
	var m := G.mat("leaf:0")
	m.set_shader_parameter("near_a", Vector4(at[0].x, at[0].y, at[1].x, at[1].y))
	m.set_shader_parameter("near_b", Vector4(at[2].x, at[2].y, at[3].x, at[3].y))


var _hot := false
var _half: Dictionary = {}  # клетка, в которой растения уже посчитаны, но ещё не расставлены: {k, ...}


func _build_cell(k: Vector2i) -> void:
	_plant_cell(_plan_cell(k))
	if _stale.has(BY):
		_assemble(BY)
	for step: int in [1, LOW, FADE, SMALL]:
		var t := _side(step)
		var g := Vector3i(floori(float(k.x) / t), step, floori(float(k.y) / t))
		if _stale.has(g):
			_assemble(g)


## Что и где растёт в клетке, сразу. Половина работы: вторая, _plant_cell, в игре идёт следующим кадром. Так - только там, где дерево на глазах
## меняется на пень; на ходу клетки считает рабочий поток, см. _ask_plan.
func _plan_cell(k: Vector2i) -> Dictionary:
	if _half.get("k") == k:
		_half = {}
	_plans.erase(k)
	var raw := G.world.scatter(k.x, k.y, CELL)
	var ids := _ids(raw)
	return _reckon(G.world, k, raw, ids, _asides(k, ids))


## Всё, что счёту клетки надо знать от игры: чего нет, что обобрано, что посажено, у кого зарубка, где полы и какое время года.
func _asides(k: Vector2i, ids: PackedStringArray) -> Dictionary:
	var lost := _lost(ids)
	var cut := {}
	for id: Variant in chops:
		if _hacked(id):
			cut[id] = true
	# Дерево с зарубкой стоит, даже если рядом уже строят дом: иначе ствол виден, а топор проходит сквозь него в дёрн.
	return {"no": lost[0], "bare": lost[1], "sown": _sown(k), "cut": cut, "held": _held_ids(), "floors": _floors(k), "season": G.sky.season()}


func _held_ids() -> Dictionary:
	var out := {}
	for id: Variant in chops:
		out[id] = true
	return out


static func _reckon(w: BuiltoWorld, k: Vector2i, raw: Variant, ids: PackedStringArray, by: Dictionary) -> Dictionary:
	var sets := {}
	var solids := []  # [шар ли, радиус, высота, место, имя]: тело из них собирает главный поток
	var keep := []
	for it: Dictionary in _items(raw, ids, by.no) + by.sown:
		var d: Dictionary = FloraDefs.LIST[it.k]
		var now: bool = not d.has("season") or (d.season as Array).has(by.season)
		if d.t != "tree" and d.t != "berry" and not now:
			continue
		# Земля под предметом могла измениться.
		if d.has("float"):
			it.p.y = w.water_level(it.p.x, it.p.z) + 0.02
			if it.p.y < -900.0:
				continue
		elif d.t != "tree":
			it.p.y = _ground(w, it.p)
			if it.p.y < -900:
				continue
		if not by.held.has(it.id) and _covered(Vector2(it.p.x, it.p.z), by.floors, float(WIDE.get(d.t, 0.0)) * float(it.s), float(CROWN.get(d.m, 1.5)) * float(it.s) if d.t == "tree" else 0.0):
			continue  # на полу дома, на фундаменте и вплотную к стене ничего не растёт
		keep.append(it)
		if not by.cut.has(it.id):
			var n := _kin_of(d, it, d.t == "berry" and (not now or by.bare.has(it.id)) or d.m == "apple" and by.bare.has(it.id))
			if not sets.has(n):
				sets[n] = PackedFloat32Array()
			var a := cos(it.a) * float(it.s)
			var b := sin(it.a) * float(it.s)
			sets[n].append_array(PackedFloat32Array([a, 0, b, it.p.x, 0, it.s, 0, it.p.y, -b, 0, a, it.p.z]))
		if d.has("r"):
			if d.t == "rock" and not d.has("h"):
				var r: float = d.r * it.s * (0.9 if d.r < 1.0 else 0.85)
				solids.append([true, r, 0.0, it.p + Vector3(0, r * 0.35, 0), it.id])
			else:
				var h: float = float(d.h) * it.s + 0.6
				solids.append([false, d.r * it.s * 1.1, h, it.p + Vector3(0, h * 0.5 - 0.3, 0), it.id])
	return {"k": k, "sets": sets, "solids": solids, "keep": keep}


var _plans: Dictionary = {}  # клетка -> номер просьбы: её считает рабочий поток
var _plan_no := 0
var _grown: Array[Dictionary] = []  # посчитанные клетки: растут по одной за кадр
var _pressing: Dictionary = {}  # клетки, которые ждать не могут: дерево падает, встаёт пень
const PLANS := 3  # столько клеток считаем сразу


## Посчитать клетку в стороне от кадра. Сперва узнаём имена, потом спрашиваем у игры, чего из них нет, потом считаем.
func _ask_plan(k: Vector2i) -> void:
	_plan_no += 1
	var no := _plan_no
	_plans[k] = no
	var w := G.world
	var me := get_instance_id()
	var mid := Vector3((k.x + 0.5) * CELL, 0, (k.y + 0.5) * CELL)
	Mill.add(func() -> void:
		var raw: Variant = w.scatter(k.x, k.y, CELL)
		var ids := _ids(raw)
		(func() -> void:
			var f: Variant = instance_from_id(me)
			if f == null or G.world != w or (f as Flora)._plans.get(k, 0) != no:
				return
			var by: Dictionary = (f as Flora)._asides(k, ids)
			Mill.add(func() -> void:
				var q := _reckon(w, k, raw, ids, by)
				q.no = no
				(func() -> void:
					var o: Variant = instance_from_id(me)
					if o != null and G.world == w and (o as Flora)._plans.get(k, 0) == no:
						(o as Flora)._grown.append(q)).call_deferred(), Mill.PLAIN, mid, false)).call_deferred(), Mill.PLAIN, mid, false)


## Посадить одну посчитанную клетку.
func _sow() -> void:
	var q: Dictionary = _grown.pop_front()
	var k: Vector2i = q.k
	if _plans.get(k, 0) != q.no:
		return
	_plans.erase(k)
	if _gap(k, 1, _at).x >= _domain + 5.0:
		return
	for it: Dictionary in q.keep:
		if gone.has(it.id) and (gone[it.id] == 0 or G.sky.day() < gone[it.id]):
			_queue.push_front(k)  # пока считали, что-то срубили
			return
	_plant_cell(q)


func _exit_tree() -> void:
	_half = {}
	_plans.clear()


func _plant_cell(q: Dictionary) -> void:
	Laps.made(&"клетка леса")
	var k: Vector2i = q.k
	var body: StaticBody3D = null
	for e: Array in q.solids:
		if body == null:
			body = _stand()
		if e[0]:
			var sp := SphereShape3D.new()
			sp.radius = e[1]
			_solid(body, sp, e[3])
		else:
			var cy := CylinderShape3D.new()
			cy.radius = e[1]
			cy.height = e[2]
			_solid(body, cy, e[3])
		(body.get_meta("ids") as Array).append(e[4])
	var fresh := not _near.has(k)
	if not fresh:
		_free_cell(k)
	var nodes := []
	for id: String in _stump_cells.get(k, []):
		var s: Dictionary = stumps[id]
		var n := MeshInstance3D.new()
		if not s.has("mesh"):
			if G.player != null and G.player.active:
				_carve(id)  # срез лепит рабочий поток, пень встанет, как только он готов
				n.free()
				continue
			s.mesh = _hewn(s.it, s.cut, s.y, false)
		n.mesh = s.mesh
		n.material_override = G.mat("solid")
		n.transform = item_xf(s.it)
		Shade.cast(n, true)
		n.visibility_range_end = 60.0
		add_child(n)
		nodes.append(n)
		if body == null:
			body = _stand()
		var cy := CylinderShape3D.new()
		cy.radius = float(FloraDefs.LIST[s.it.k].r) * float(s.it.s) * 1.05
		cy.height = float(s.y) * float(s.it.s) * 0.94 + 0.3
		_solid(body, cy, (s.it.p as Vector3) + Vector3(0, cy.height * 0.5 - 0.3, 0))
		(body.get_meta("ids") as Array).append("stump:" + id)
	if body:
		add_child(body)  # только когда собраны все формы: иначе тело пересчитывается на каждой
	_near[k] = {"items": q.keep, "sets": q.sets, "nodes": nodes, "body": body}
	_touch(k, fresh)


static func _stand() -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = G.LAYER_TREE
	b.collision_mask = 0
	b.set_meta("ids", [])
	return b


## Форма прямо в теле: узел на каждое дерево вышел бы в несколько раз дороже.
static func _solid(body: StaticBody3D, s: Shape3D, at: Vector3) -> void:
	var o := body.create_shape_owner(body)
	body.shape_owner_set_transform(o, Transform3D(Basis.IDENTITY, at))
	body.shape_owner_add_shape(o, s)


static func _solid_at(body: Node, shape: int) -> Vector3:
	var b := body as CollisionObject3D
	return b.shape_owner_get_transform(b.shape_find_owner(shape)).origin


static func _ground(w: BuiltoWorld, p: Vector3) -> float:
	var y := w.surface(p.x, p.z, p.y + 1.2)
	return y if absf(y - p.y) < 0.9 else -1000.0


func _multi(mesh_name: String, list: Array, m: Material, shadow: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = G.mesh(mesh_name)
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
	var n := G.many()
	n.multimesh = mm
	n.material_override = m
	Shade.cast(n, false)
	add_child(n)
	if shadow:
		# Тень рисует модель попроще и без контура: силуэт тот же, а граней втрое меньше.
		var low := mesh_name.replace("_l0", "_l1")
		var s := G.many()
		s.multimesh = mm
		if low != mesh_name and G.has_mesh(low):
			var sm := MultiMesh.new()
			sm.transform_format = MultiMesh.TRANSFORM_3D
			sm.mesh = G.mesh(low)
			sm.instance_count = list.size()
			for i in list.size():
				sm.set_instance_transform(i, list[i])
			s.multimesh = sm
		s.material_override = G.mat("caster")
		Shade.cast(s, true, true)
		n.add_child(s)
	return n


## Переставить растения клетки, но не в этом кадре: сперва счёт, потом узлы, потом множества, по кадру на каждое.
func _ask_cell(k: Vector2i) -> void:
	if not _near.has(k):
		return
	if G.player == null or not G.player.active:
		_build_cell(k)
		return
	if _half.get("k") == k:
		_half = {}  # посчитана ещё по-старому
	_plans.erase(k)
	_pressing[k] = true
	_queue.erase(k)
	_queue.push_front(k)


func rebuild_at(p: Vector3) -> void:
	var k := cell(p)
	if _near.has(k):
		_build_cell(k)


func refresh_season() -> void:
	for k: Vector2i in _near:
		if not _queue.has(k):
			_queue.append(k)


# --- трава


func _grass_around(c: Vector2i) -> void:
	var q: int = G.opt.get("grass", 1)
	var r := 1 if q == 1 else 2 if q > 1 else 0
	for k: Vector2i in _grass.keys():
		if maxi(absi(k.x - c.x), absi(k.y - c.y)) > r or q == 0:
			_grass[k].queue_free()
			_grass.erase(k)
	if q == 0:
		return
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var k := Vector2i(c.x + dx, c.y + dz)
			if not _grass.has(k):
				_ask_grass(k)


## Камни на разбитых дорогах: настоящие, вдавленные в землю.
func _stones_around(c: Vector2i) -> void:
	for k: Vector2i in _stones.keys():
		if maxi(absi(k.x - c.x), absi(k.y - c.y)) > 3:
			if _stones[k] != null:
				_stones[k].queue_free()
			if _rims.get(k) != null:
				_rims[k].queue_free()
			_stones.erase(k)
			_rims.erase(k)
			_rims_ver.erase(k)
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var k := Vector2i(c.x + dx, c.y + dz)
			if not _stones.has(k):
				_stones[k] = null
				_rims[k] = null
				_ask_stones(k)
				_ask_rims(k)


## Дёрн свисает над краем ямы круглым валиком. Строится сразу после каждой копки.
func _ask_rims(k: Vector2i) -> void:
	if _again.has(k):
		_again[k] = true  # прежний ещё считают: спросим заново, как придёт. Копают чаще, и очередь из устаревших держала саму землю
		return
	_again[k] = false
	_rims_ver[k] = int(_rims_ver.get(k, 0)) + 1
	var ver: int = _rims_ver[k]
	var w := G.world
	G.job(func() -> void:
		var a: Array = w.rims(k.x, k.y)
		var m: ArrayMesh = null
		if not a.is_empty():
			m = Terrain._mesh([a])
		G.post.call_deferred(_rims_got.bind(k, ver, m)), false, Vector3((k.x + 0.5) * CELL, 0, (k.y + 0.5) * CELL))


var _rims_ver: Dictionary = {}
var _again: Dictionary = {}  # плитка, валик которой считают -> копнули ли её с тех пор
var _again_stones: Dictionary = {}  # то же для комьев


func _rims_got(k: Vector2i, ver: int, m: ArrayMesh) -> void:
	var more: bool = _again.get(k, false)
	_again.erase(k)
	if more and _rims.has(k):
		_ask_rims(k)
	else:
		_rims_done(k, ver, m)


var _held: Array[Callable] = []


func _rims_done(k: Vector2i, ver: int, m: ArrayMesh) -> void:
	if G.world == null or not _rims.has(k) or _rims_ver.get(k, 0) != ver:
		return
	if G.terrain.digging(k):
		_held.append(_rims_done.bind(k, ver, m))  # раньше самой ямы валику взяться неоткуда: внутри была бы трава
		return
	if m == null:
		if _rims[k] != null:
			_rims[k].queue_free()
			_rims[k] = null
		return
	if _rims[k] == null:
		var n := MeshInstance3D.new()
		n.position = Vector3(k.x * CELL, 0, k.y * CELL)
		n.material_override = G.mat("turf")
		n.visibility_range_end = 70.0
		add_child(n)
		_rims[k] = n
	_rims[k].mesh = m
	Shade.cast(_rims[k], false)


## Земля изменилась: край дёрна должен поспеть за лопатой, а трава и камни подождут.
func dug(chunks: Array) -> void:
	# Сперва плитки, где копали, потом соседние: край ямы заходит на них. Соседнюю, на которой валика ещё нет, раньше пропускали и больше
	# к ней не возвращались, даже если копали и на ней самой: у ямы на стыке плиток полкольца края не было вовсе.
	var own := {}
	for q: Vector3i in chunks:
		own[Vector2i(q.x, q.z)] = true
	var near := {}
	for c: Vector2i in own:
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var k := c + Vector2i(dx, dz)
				if not own.has(k) and _rims.get(k) != null:
					near[k] = true
	for k: Vector2i in own.keys() + near.keys():
		if not _rims.has(k):
			continue
		_ask_rims(k)
		if _lawn != null and _lawn.has(k):
			_lawn.ask(k)
		if own.has(k) and _stones.has(k):
			_ask_stones(k)


func _ask_stones(k: Vector2i) -> void:
	if _again_stones.has(k):
		_again_stones[k] = true
		return
	_again_stones[k] = false
	var w := G.world
	var floors := _floors(k)
	G.job(func() -> void:
		var b := w.cobbles(k.x, k.y)
		if not floors.is_empty():
			var out := PackedFloat32Array()
			for i in range(0, b.size(), 16):
				if not _covered(Vector2(b[i + 3], b[i + 11]), floors):
					out.append_array(b.slice(i, i + 16))
			b = out
		G.post.call_deferred(_stones_got.bind(k, b)), false, Vector3((k.x + 0.5) * CELL, 0, (k.y + 0.5) * CELL))


func _stones_got(k: Vector2i, b: PackedFloat32Array) -> void:
	var more: bool = _again_stones.get(k, false)
	_again_stones.erase(k)
	if more and _stones.has(k):
		_ask_stones(k)
	else:
		_stones_done(k, b)


func _stones_done(k: Vector2i, b: PackedFloat32Array) -> void:
	if G.world == null or not _stones.has(k):
		return
	if G.terrain.digging(k):
		_held.append(_stones_done.bind(k, b))  # комья на дне ямы - вместе с ямой
		return
	if _stones[k] != null:
		_stones[k].queue_free()
		_stones[k] = null
	if b.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _cobble()
	mm.instance_count = b.size() / 16
	mm.buffer = b
	var n := G.many()
	n.multimesh = mm
	n.material_override = G.mat("multi:%d" % SMALL)
	Shade.cast(n, false)
	n.lod_bias = PEBBLE  # ступень движок выбирает, будто галька метровая, а она с ладонь
	add_child(n)
	_stones[k] = n


static var _pebble: ArrayMesh = null
const PEBBLE := 0.32  # полуширина самого крупного камешка


## Галька: верх приплюснутого шара с мягкими вмятинами. Низ в земле, его нет; у земли - тень.
static func _cobble() -> ArrayMesh:
	if _pebble != null:
		return _pebble
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	const S := 11
	const R := 5
	for i in R:
		var t := lerpf(-0.38, PI * 0.5, float(i) / (R - 1))
		for j in S + 1:
			var q := TAU * (j % S) / S
			var d := Vector3(cos(q) * cos(t), sin(t), sin(q) * cos(t))
			var k := 1.0 + 0.07 * sin(q * 2.0 + 0.7) + 0.05 * sin(q * 3.0 + 2.0)
			# Бока круче, верх плоский, как у обкатанного камня.
			v.append(Vector3(d.x * k, signf(d.y) * pow(absf(d.y), 0.8), d.z * k))
			n.append(Vector3(d.x, d.y * 1.25, d.z).normalized())
			c.append(Color(0.70, 0.67, 0.64, lerpf(0.30, 1.0, clampf(d.y * 1.6 + 0.3, 0.0, 1.0))))
			uv.append(Vector2(13.0, 0.0))
	for i in R - 1:
		for j in S:
			var p := i * (S + 1) + j
			idx.append_array([p, p + 1, p + S + 1, p + 1, p + S + 2, p + S + 1])
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv
	a[Mesh.ARRAY_INDEX] = idx
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	_pebble = Shaped.steps(im)
	return _pebble


func _ask_grass(k: Vector2i) -> void:
	if _grass_wait.has(k):
		_grass_wait[k] = 2
		return
	_grass_wait[k] = 1
	var w := G.world
	var n: int = [0, 360, 560, 900][clampi(G.opt.get("grass", 1), 0, 3)]
	var floors := _floors(k)
	G.job(func() -> void:
		var b := w.grass(k.x, k.y, n)
		if not floors.is_empty():
			var out := PackedFloat32Array()
			for i in range(0, b.size(), 16):
				if not _covered(Vector2(b[i + 3], b[i + 11]), floors):
					out.append_array(b.slice(i, i + 16))
			b = out
		G.post.call_deferred(_grass_done.bind(k, b)), false, Vector3((k.x + 0.5) * CELL, 0, (k.y + 0.5) * CELL))


func _grass_done(k: Vector2i, b: PackedFloat32Array) -> void:
	if G.world != null and G.terrain.digging(k):
		_held.append(_grass_done.bind(k, b))  # трава уходит вместе с дёрном, а не раньше и не позже
		return
	var again: bool = _grass_wait.get(k, 1) == 2
	_grass_wait.erase(k)
	if G.world == null:
		return
	if _grass.has(k):
		_grass[k].queue_free()
		_grass.erase(k)
	if again:
		_ask_grass(k)
	if maxi(absi(k.x - _center.x), absi(k.y - _center.y)) > 2 or b.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = G.mesh(_tuft(k))
	mm.instance_count = b.size() / 16
	mm.set_instance_transform(0, Transform3D())  # движок заводит копию у себя: без неё смена сетки читает видеопамять
	mm.buffer = b
	var n := G.many()
	n.multimesh = mm
	n.material_override = G.mat("grass")
	Shade.cast(n, false)
	add_child(n)
	_grass[k] = n


## На сколько куст, ствол и валун шире своей середины: ближе к стене они лезли бы сквозь брёвна.
const WIDE: Dictionary = {"bush": 0.75, "berry": 0.75, "tree": 0.45, "rock": 0.6}
## Полуширина кроны: у деревенских домов деревья стоят так, чтобы ветки не лежали на крыше.
const CROWN: Dictionary = {"oak": 1.9, "birch": 1.1, "fir": 1.5, "pine": 1.5, "palm": 2.8, "jungle": 2.8, "acacia": 2.5, "willow": 1.9, "dead": 1.3, "apple": 1.3}


## Полы и фундаменты у земли на этой плитке: [обратное место, половина длины, половина ширины].
func _floors(k: Vector2i) -> Array:
	var out: Array = []
	if G.build == null:
		return out
	var c := Vector3((k.x + 0.5) * CELL, 0, (k.y + 0.5) * CELL)
	c.y = G.world.height(c.x, c.z)
	out.append_array(G.build.low_rows(c, CELL * 0.85))
	if G.folk:
		out.append_array(G.folk.quarter.floors(c, CELL * 0.75 + 3.0))
		out.append_array(G.folk.graves.floors(c, CELL * 0.75 + 3.0))
		out.append_array(_homes(c))
		# В остроге пол земляной, деталью он не лежит: траву и камешки внутри вытоптали и вымели.
		for id: String in G.folk._live:
			var at: Array = G.folk.villages.get(id, {}).get("prison", [])
			if at.size() > 1 and absf(float(at[0][0]) - c.x) < CELL * 0.5 + 4.0 and absf(float(at[0][2]) - c.z) < CELL * 0.5 + 4.0:
				out.append([Transform3D(Basis(Vector3.UP, float(at[1])), G.vec(at[0])).affine_inverse(), Jail.HALF + 0.1, Jail.HALF + 0.1, 0.0])
	return out


## Дома ближних деревень: пол у них уже есть среди деталей, здесь - где не место кронам.
func _homes(c: Vector3) -> Array:
	var out := []
	for id: String in G.folk._live:
		var v: Dictionary = G.folk.villages.get(id, {})
		if v.is_empty() or G.flat(v.p).distance_to(G.flat(c)) > 110.0:
			continue
		for i in mini((v.plots as Array).size(), (v.done as Array).size() + 1):
			var k: String = v.done[i] if i < (v.done as Array).size() else "house"
			if k in ["wall", "field", "pen", "pier", "port", "well"] or Folk.FLEET.has(k):
				continue
			var p: Array = v.plots[i]
			if absf(p[0] - c.x) < CELL * 0.5 + 8.0 and absf(p[2] - c.z) < CELL * 0.5 + 8.0:
				var half := 4.3 if k in ["hall", "barrack", "tall", "tower3", "manor", "stone2", "stone3", "pub", "store"] else 2.9
				out.append([Transform3D(Basis.IDENTITY, -G.vec(p)), half, half, 0.0, true])
	return out


## Под застройку расчистили большое место: лес и трава пересобираются.
func cleared(box: AABB) -> void:
	if box.size.x <= 0.0:
		return
	if _lawn != null:
		_lawn.redo(box)
	for k: Vector2i in _near.keys():
		var c := Vector3((k.x + 0.5) * CELL, box.position.y + 1.0, (k.y + 0.5) * CELL)
		if box.grow(CELL).has_point(c):
			_fresh[k] = true
	for k: Vector2i in _far.keys():
		var c := Vector3((k.x + 0.5) * FAR, box.position.y + 1.0, (k.y + 0.5) * FAR)
		if box.grow(FAR).has_point(c):
			_far_due[k] = true  # прежняя картинка стоит, пока не готова новая: лес не мигает
	for k: Vector2i in _far_wait:
		var c := Vector3((k.x + 0.5) * FAR, box.position.y + 1.0, (k.y + 0.5) * FAR)
		if box.grow(FAR).has_point(c):
			_far_late[k] = true


## Лежит ли деталь полом у самой земли.
static func low(p: Build.Piece) -> bool:
	return p.fix == "" and p.size.x * p.size.z > 0.2 and p.xf.basis.y.y > 0.9 and p.xf.origin.y - p.size.y * 0.5 < G.world.height(p.xf.origin.x, p.xf.origin.z) + 0.7


static func _covered(p: Vector2, floors: Array, wide := 0.0, crown := 0.0) -> bool:
	for f: Array in floors:
		var q: Vector3 = (f[0] as Transform3D) * Vector3(p.x, f[3], p.y)
		var w := maxf(crown, wide) if f.size() > 4 else wide  # пятое поле - деревенский дом: считаем по кроне
		if absf(q.x) < float(f[1]) + w and absf(q.z) < float(f[2]) + w:
			return true
	return false


var _fresh: Dictionary = {}  # плитки, где только что постелили пол
var _fresh_t := 0.0


func floor_laid(p: Vector3) -> void:
	_fresh[cell(p)] = true
	_fresh_t = 0.6


## Какая сетка у пучков на этой плитке: чем дальше ближний её край, тем проще травинка.
func _tuft(k: Vector2i) -> String:
	var p := G.player.global_position if G.player else Vector3.ZERO
	var d := Vector2(maxf(absf(p.x - (k.x + 0.5) * CELL) - CELL * 0.5, 0.0), maxf(absf(p.z - (k.y + 0.5) * CELL) - CELL * 0.5, 0.0)).length()
	return "tuft0" if d < 4.0 else "tuft0_1" if d < 11.0 else "tuft0_2"


## Одна плитка за раз: идём - дальние пучки постепенно становятся подробнее.
func _regrass() -> void:
	# Плитка целиком за кругом травы: все её пучки шейдер всё равно сжал бы в точку.
	var p := G.player.global_position if G.player else Vector3.ZERO
	var r: float = G.sky._wide.x + 1.5 if G.sky else INF
	for k: Vector2i in _grass:
		var o := Vector2(maxf(absf(p.x - (k.x + 0.5) * CELL) - CELL * 0.5, 0.0), maxf(absf(p.z - (k.y + 0.5) * CELL) - CELL * 0.5, 0.0))
		_grass[k].layers = 1 if o.length() < r else 0  # не visible: его выключает замер, см. Bench
	for k: Vector2i in _grass:
		var mm: MultiMesh = _grass[k].multimesh
		var m := G.mesh(_tuft(k))
		if mm.mesh != m:
			mm.mesh = m
			return


func refresh_grass(keys: Array) -> void:
	var seen := {}
	for q: Vector3i in keys:
		var k := Vector2i(q.x, q.z)
		if _grass.has(k) and not seen.has(k):
			seen[k] = true
			_ask_grass(k)
		if _lawn != null and _lawn.has(k) and not seen.has(q):
			seen[q] = true
			_lawn.ask(k)
		if _stones.has(k) and not seen.has(Vector2(k)):
			seen[Vector2(k)] = true
			_ask_stones(k)


func reset_grass() -> void:
	_crop_dirty = true
	if _center.x == 99999:
		return
	for k: Vector2i in _grass:
		_grass[k].queue_free()
	_grass.clear()
	_grass_around(_center)


# --- дальний лес


func _far_around(p: Vector3) -> void:
	var c := Vector2i(floori(p.x / FAR), floori(p.z / FAR))
	var r := far_rings()
	for k: Vector2i in _far.keys():
		if maxi(absi(k.x - c.x), absi(k.y - c.y)) > r:
			_far.erase(k)
			field.touch()
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var k := Vector2i(c.x + dx, c.y + dz)
			if not _far.has(k) and not _far_wait.has(k):
				_far_due[k] = true


var _far_due: Dictionary = {}  # плитки, которые пора пересчитать


## Собрать для потока, что вырублено вокруг плитки, у города стоит полмиллисекунды, а плиток полсотни: по одной-две за кадр, чего нет -
## вперёд, ближние раньше.
func _far_step() -> void:
	if _far_due.is_empty():
		return
	var began := Time.get_ticks_usec()
	var all: bool = G.player == null or not G.player.active
	var c := Vector2.ZERO if G.player == null else G.flat(G.player.global_position) / FAR
	while not _far_due.is_empty():
		var best: Vector2i = _far_due.keys()[0]
		var bs := INF
		for k: Vector2i in _far_due:
			var s := (Vector2(k) + Vector2.ONE * 0.5).distance_to(c) + (100.0 if _far.has(k) else 0.0)
			if s < bs:
				bs = s
				best = k
		_far_due.erase(best)
		if not _far_wait.has(best) and bs < 100.0 + far_rings() * 2.0 + 2.0:
			_ask_far(best)
		if not all and Time.get_ticks_usec() - began > 500:
			return


func _ask_far(k: Vector2i) -> void:
	_far_wait[k] = true
	var w := G.world
	var g := gone.duplicate()
	var glades: Array = G.folk.quarter.glades(Vector3((k.x + 0.5) * FAR, 0, (k.y + 0.5) * FAR), FAR * 0.75) if G.folk else []
	if G.folk:
		glades.append_array(G.folk.graves.glades(Vector3((k.x + 0.5) * FAR, 0, (k.y + 0.5) * FAR), FAR * 0.75))
	var more := []  # посаженное руками
	for id: String in planted:
		var q: Dictionary = planted[id]
		if floori(q.p.x / FAR) == k.x and floori(q.p.z / FAR) == k.y:
			more.append([q.k, q.p, clampf(0.12 + (G.sky.time - float(q.day)) / 4.0, 0.12, 1.0)])
	Scape._load()
	G.job(func() -> void: _far_done.call_deferred(k, _far_make(w, k, g, glades, more)), false, Vector3((k.x + 0.5) * FAR, 0, (k.y + 0.5) * FAR))


## Срубили или посадили: картинку вдали тоже надо убрать или поставить, иначе с сорока шагов срубленное дерево опять стоит.
func _far_redo(p: Vector3) -> void:
	var k := Vector2i(floori(p.x / FAR), floori(p.z / FAR))
	if _far.has(k) and not _far_wait.has(k):
		_ask_far(k)
	elif _far_wait.has(k):
		_far_late[k] = true


var _far_late: Dictionary = {}  # пока плитка считалась, на ней опять что-то сменилось


## На сколько плиток вокруг стоят отдельные деревья; дальше - рощи (Horizon).
static func far_rings() -> int:
	return [2, 3, 3][clampi(G.opt.get("quality", 1), 0, 2)]


## Считается в стороннем потоке: ничего, кроме переданного, не трогает.
static func _far_make(w: BuiltoWorld, k: Vector2i, skip: Dictionary, glades: Array = [], more: Array = []) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n := int(FAR / CELL)
	for i in n:
		for j in n:
			var raw := w.scatter(k.x * n + i, k.y * n + j, CELL)
			for q in raw.size() / 8:
				var o := q * 8
				var d: Dictionary = FloraDefs.LIST[int(raw[o + 6])]
				if d.t in ["pick", "deco"] or skip.has("%d" % int(raw[o + 7])):
					continue
				var cut := false
				for g: Vector2 in glades:
					cut = cut or absf(g.x - raw[o]) < 6.0 and absf(g.y - raw[o + 2]) < 6.0
				if cut:
					continue
				_far_put(out, d, Vector3(raw[o], raw[o + 1], raw[o + 2]), raw[o + 3], raw[o + 5])
	for q: Array in more:
		_far_put(out, FloraDefs.LIST[q[0]], q[1], q[2], 0.5)
	return out


static func _far_put(out: PackedFloat32Array, d: Dictionary, p: Vector3, s: float, t: float) -> void:
	var mn := picture("%s%d" % [d.m, int(t * 0.999 * int(d.get("v", 1)))])
	if Scape.has(mn):
		var kind := Scape.CONIFER if d.t == "rock" or d.m in ["fir", "pine", "palm", "banana", "bamboo", "dead", "jungle"] else Scape.LEAF
		Scape.push(out, mn, p - Vector3(0, 0.1, 0), s, t, kind + (Scape.LOW if d.t in ["bush", "berry"] or d.m == "rock_big" else 0.0))


func _far_done(k: Vector2i, b: PackedFloat32Array) -> void:
	_far_wait.erase(k)
	if G.world == null:
		return
	if _far_late.has(k):
		_far_late.erase(k)
		_ask_far(k)
	_far[k] = b
	field.touch()


# --- поиск и сбор


## Ближайшая мелочь, до которой дотягивается рука.
func pick_near(p: Vector3, r: float) -> Dictionary:
	var best := {}
	var bd := r
	var c := cell(p)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k := Vector2i(c.x + dx, c.y + dz)
			if not _near.has(k):
				continue
			for it: Dictionary in _near[k].items:
				var d: Dictionary = FloraDefs.LIST[it.k]
				if d.t in ["pick", "bush", "berry"]:
					var h := 0.45 if d.t != "pick" else 0.12
					var dist: float = p.distance_to(it.p + Vector3(0, h, 0)) - (0.55 if d.t != "pick" else 0.0)
					if d.t == "berry" and gone.has("b" + str(it.id)):
						dist += 0.15
					if dist < bd:
						bd = dist
						best = it
	return best


## Удар по валуну или скале: копится, пока камень не расколется. Возвращает, сколько осталось 0..1.
func crack(it: Dictionary, power: float, at: Vector3) -> float:
	var d: Dictionary = FloraDefs.LIST[it.k]
	var full: float = float(d.hp) * 7.0 * it.s
	var hp: float = float(_rock_hp.get(it.id, full)) - power
	_rock_hp[it.id] = hp
	G.snd.any("pick", 3, it.p)
	Fx.burst(at, Color("a5a09c"), 9, 2.4, 0.05)
	if hp > 0.0:
		if G.rng.randf() < 0.4:
			G.loose.drop({"id": "stone", "n": 1}, at + Vector3(0, 0.2, 0))
		return hp / full
	_rock_hp.erase(it.id)
	rubble(it.p, d.give)
	remove(it, 0)
	return 0.0


## Камень рассыпался на куски.
func rubble(p: Vector3, give: Dictionary) -> void:
	G.snd.at("rumble", p, -4.0)
	Fx.dust(p + Vector3(0, 0.5, 0), 1.6)
	for id: String in give:
		for i in int(give[id]):
			G.loose.later({"id": id, "n": 1}, p + Vector3(G.rng.randf_range(-0.6, 0.6), 0.5 + i * 0.15, G.rng.randf_range(-0.6, 0.6)), Vector3.ZERO, false, true)


## Пни остаются там, где рубили: id дерева -> {it, cut, y}.
var stumps: Dictionary = {}
var _stump_cells: Dictionary = {}


func _stump(it: Dictionary, cut: PackedFloat32Array, y: float) -> void:
	if stumps.has(it.id):
		return
	stumps[it.id] = {"it": {"k": it.k, "id": it.id, "p": it.p, "s": it.s, "a": it.a, "t": it.t}, "cut": cut, "y": y}
	var k := cell(it.p)
	if not _stump_cells.has(k):
		_stump_cells[k] = []
	_stump_cells[k].append(it.id)


## Срез пня - в рабочем потоке; готов - клетка переставляется.
func _carve(id: String) -> void:
	var s: Dictionary = stumps[id]
	if s.get("asked", false):
		return
	s.asked = true
	var it: Dictionary = (s.it as Dictionary).duplicate()
	var cut: PackedFloat32Array = s.cut
	var y: float = s.y
	var me := get_instance_id()
	G.rush(func() -> void:
		var m := Flora._hewn(it, cut, y, false)
		(func() -> void:
			var f: Variant = instance_from_id(me)
			if f != null and (f as Flora).stumps.has(id):
				(f as Flora).stumps[id].mesh = m
				(f as Flora)._ask_cell(Flora.cell(it.p))).call_deferred())


func grub(id: String) -> void:
	if not stumps.has(id):
		return
	var p: Vector3 = stumps[id].it.p
	var r := float(trunk_of(stumps[id].it).r) * 1.72 * float(stumps[id].it.s)
	(_stump_cells[cell(p)] as Array).erase(id)
	stumps.erase(id)
	_dent(p, r)
	_swap(p, "stump:" + id)


## То же под стройкой: яму тут же ровняют вместе с полом, см. Jail.smooth.
func uproot(id: String) -> void:
	if not stumps.has(id):
		return
	var p: Vector3 = stumps[id].it.p
	(_stump_cells[cell(p)] as Array).erase(id)
	stumps.erase(id)
	rebuild_at(p)


## Что крупное торчит из земли не дальше far от точки: деревья, валуны, кусты и пни. Каждое - {id, p, r, t}, у пня t - "stump".
## seen - память на много вопросов подряд: клетку, которой ещё нет рядом с игроком, ядро считает заново.
func standing(p: Vector3, far: float, seen := {}) -> Array:
	var out := []
	var a := cell(p - Vector3(far, 0, far))
	var b := cell(p + Vector3(far, 0, far))
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			var k := Vector2i(x, z)
			if not seen.has(k):
				seen[k] = _near[k].items if _near.has(k) else items_of(k)
			for it: Dictionary in seen[k]:
				var d: Dictionary = FloraDefs.LIST[it.k]
				if d.t in ["tree", "rock", "bush", "berry"] and G.flat((it.p as Vector3) - p).length() < far and not (gone.has(it.id) and (gone[it.id] == 0 or G.sky.day() < gone[it.id])):
					out.append({"id": it.id, "p": it.p, "r": float(d.get("r", 0.3)) * float(it.s), "t": d.t, "it": it})
			for id: String in _stump_cells.get(k, []):
				var it: Dictionary = stumps[id].it
				if G.flat((it.p as Vector3) - p).length() < far:
					out.append({"id": id, "p": it.p, "r": float(trunk_of(it).r) * float(it.s), "t": "stump", "it": it})
	return out


## Валун выворотили, пень выкорчевали - в земле остаётся неглубокая ямка с голым дном. r - насколько широко он сидел.
func _dent(p: Vector3, r: float) -> void:
	G.terrain.bumps.foot.forget(p)  # иначе новая земля легла бы ещё вокруг того, чего уже нет: с валиком и тёмной дырой посередине
	G.terrain.bumps._wait = 0.0
	G.loose.undercut(p, r + 1.0)
	if r < 0.3 or not G.terrain.loaded(p) or G.water.level(p) > p.y - 0.4 or absf(G.world.surface(p.x, p.z, p.y + 1.0) - p.y) > 0.6:
		return
	G.terrain.dent(p, minf(r, 2.2), clampf(r * 0.45, 0.22, 0.45))
	# Что росло на вывороченном дёрне, ушло вместе с ним.
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for it: Dictionary in _near.get(cell(p) + Vector2i(dx, dz), {}).get("items", []):
				if not it.has("pit") and FloraDefs.LIST[it.k].t in ["pick", "deco"] and G.flat(it.p).distance_to(G.flat(p)) < maxf(r, 0.45) + 0.2 and not planted.has(it.id):
					gone[it.id] = 0


var _swaps: Array = []  # [место, сколько ещё ждать]: растения сменятся в тот же кадр, что и земля под ними


## Пень или валун убрали, а яма ещё лепится. Прежняя картинка постоит до неё, чтобы на миг не открылась дыра, но упереться в неё уже нельзя.
func _swap(p: Vector3, id: String) -> void:
	var q: Dictionary = _near.get(cell(p), {})
	if q.is_empty() or not G.terrain.digging(cell(p)):
		rebuild_at(p)
		return
	var b: StaticBody3D = q.body
	if b != null:
		var i := (b.get_meta("ids") as Array).find(id)
		if i >= 0:
			b.shape_owner_set_disabled(b.shape_find_owner(i), true)
	_swaps.append([p, 3.0])
	if _grass.has(cell(p)):
		_ask_grass(cell(p))


func _step_swaps(dt: float) -> void:
	for i in range(_swaps.size() - 1, -1, -1):
		_swaps[i][1] = float(_swaps[i][1]) - dt
		if not G.terrain.digging(cell(_swaps[i][0])) or float(_swaps[i][1]) < 0.0:
			var p: Vector3 = _swaps[i][0]
			_swaps.remove_at(i)
			rebuild_at(p)


func by_body(body: Node, shape: int) -> Dictionary:
	if not body.has_meta("ids"):
		return {}
	var id: String = (body.get_meta("ids") as Array)[shape]
	if id.begins_with("stump:"):
		if not stumps.has(id.trim_prefix("stump:")):
			return {}  # уже выкорчеван, см. _swap
		return {"stump": id.trim_prefix("stump:"), "k": stumps[id.trim_prefix("stump:")].it.k, "id": id, "p": stumps[id.trim_prefix("stump:")].it.p}
	for it: Dictionary in _near.get(cell(_solid_at(body, shape)), {}).get("items", []):
		if it.id == id:
			return it
	return {}


## Живые деревья дальше тех, что нарисованы: по нескольку клеток за вызов, чтобы не запинаться. s - память поиска:
## {c - откуда ищем, i - сколько клеток прошли, best}. Готово, когда s.done.
func scout(s: Dictionary, taken: Dictionary, steps := 60, far := 170.0, test := Callable()) -> void:
	var c: Vector3 = s.c
	var rings := int(far / CELL)
	var n := (rings * 2 + 1) * (rings * 2 + 1)
	var until := Time.get_ticks_usec() + G.us(2000)
	if not s.has("ask"):
		if int(s.i) == 0:
			_scout_sown(s, taken, test)
		_scout_on(s, steps, n, test)
		return
	var got: Variant = s.ask[0]
	if got == null:
		return
	while int(s.ask[1]) < (got as Array).size():
		var r := _ring(s.i)
		if r > int(s.get("stop", 9999)):
			s.erase("ask")
			s.done = true
			return
		if int(s.ask[1]) > 0 and Time.get_ticks_usec() > until:
			return
		for it: Dictionary in got[s.ask[1]]:
			if gone.has(it.id) and (gone[it.id] == 0 or G.sky.day() < gone[it.id]):
				continue
			_scout_one(s, it, r, taken, test)
		s.i = int(s.i) + 1
		s.ask[1] = int(s.ask[1]) + 1
	s.erase("ask")
	_scout_on(s, steps, n, test)  # следующие заказывают сразу: зовут раз в несколько секунд, и поиск шёл бы вдвое дольше


func _scout_on(s: Dictionary, steps: int, n: int, test: Callable) -> void:
	if int(s.i) >= n or _ring(s.i) > int(s.get("stop", 9999)):
		s.done = true
	else:
		_ask(s, mini(steps, n - int(s.i)), not test.is_valid())


## На каком кольце спирали стоит клетка с этим номером.
static func _ring(i: int) -> int:
	return ceili((sqrt(float(i) + 1.0) - 1.0) * 0.5)


## Что растёт в следующих клетках спирали: считает рабочий поток. В кадре каждая клетка стоила до миллисекунды, а отряд брал их по
## шестьдесят за раз.
func _ask(s: Dictionary, count: int, trees: bool) -> void:
	var box := [null, 0]
	s.ask = box
	var w := G.world
	var k0 := cell(s.c)
	var from := int(s.i)
	G.job(func() -> void:
		var out: Array[Array] = []
		for i in range(from, from + count):
			# Клетки по спирали: сперва ближние.
			var r := _ring(i)
			var o := i - (2 * r - 1) * (2 * r - 1) if r > 0 else 0
			var e := maxi(1, 2 * r)
			var a := o % e
			var k: Vector2i = k0 + ([Vector2i(-r + a, -r), Vector2i(r, -r + a), Vector2i(r - a, r), Vector2i(-r, r - a)][(o / e) % 4] if r > 0 else Vector2i.ZERO)
			var raw: Variant = w.scatter(k.x, k.y, CELL)
			var here := _items(raw, _ids(raw), {})
			out.append(here.filter(func(it: Dictionary) -> bool: return _timber(FloraDefs.LIST[it.k])) if trees else here)
		(func() -> void: box[0] = out).call_deferred(), false, s.c, false)


static func _timber(d: Dictionary) -> bool:
	return d.t == "tree" and float(d.len) > 0.0 and d.log != ""


func _scout_one(s: Dictionary, it: Dictionary, r: int, taken: Dictionary, test: Callable) -> void:
	var c: Vector3 = s.c
	var d: Dictionary = FloraDefs.LIST[it.k]
	if (not test.call(d, it) if test.is_valid() else not _timber(d)) or taken.has(it.id) or it.get("young", false) or absf((it.p as Vector3).y - c.y) > 24.0:
		return
	var l := (it.p as Vector3).distance_to(c)
	if (s.best as Dictionary).is_empty() or l < (s.best.p as Vector3).distance_to(c):
		s.best = it
		s.stop = r + 1


## Посаженное руками клетки не знают: его смотрят один раз, до них.
func _scout_sown(s: Dictionary, taken: Dictionary, test: Callable) -> void:
	var k0 := cell(s.c)
	for id: String in planted:
		var q: Dictionary = planted[id]
		var k := cell(q.p)
		var age: float = G.sky.time - float(q.day)
		_scout_one(s, {"k": q.k, "id": id, "p": q.p, "s": clampf(0.12 + age / 4.0, 0.12, 1.0), "a": (q.p as Vector3).x * 7.0, "t": 0.5, "young": age < 3.0}, maxi(absi(k.x - k0.x), absi(k.y - k0.y)), taken, test)


## Дерево далеко от игрока, его клетка не нарисована: рубят без зарубок, оно просто пропадёт.
func fell_far(it: Dictionary) -> void:
	if not _near.has(cell(it.p)):
		var cut := PackedFloat32Array()
		for i in 20:
			cut.append(maxf(0.0, 1.05 * cos(i * TAU / 20.0)))
		_stump(it, cut, 0.8)
		remove(it, 0)


func remove(it: Dictionary, days: int) -> void:
	if planted.has(it.id):
		planted.erase(it.id)
	else:
		gone[it.id] = 0 if days == 0 else G.sky.day() + days
	var d: Dictionary = FloraDefs.LIST[it.k]
	if d.t == "rock" and days < 900:  # на 900 дней убирают под стройку: там землю ровняют
		_dent(it.p, float(d.r) * float(it.s) * 0.9)
		_swap(it.p, str(it.id))
	else:
		rebuild_at(it.p)
		if d.t == "tree":
			G.loose.undercut(it.p, 1.0)
	if not d.t in ["pick", "deco"]:
		_far_redo(it.p)


func give(it: Dictionary, at: Vector3) -> void:
	var d: Dictionary = FloraDefs.LIST[it.k]
	if d.m == "flower":
		G.player.bag.gain({"id": "flower_" + ["white", "yellow", "violet", "pink"][int(it.t * 0.999 * 4)], "n": 2}, at)
	for q: String in d.get("give", {}):
		G.player.bag.gain({"id": q, "n": int(d.give[q])}, at)
	if d.has("drink") and G.player.thirst < 90.0:
		G.player.drink(d.drink * 0.5)


func gather(it: Dictionary) -> void:
	var d: Dictionary = FloraDefs.LIST[it.k]
	if d.t == "berry":
		if gone.has("b" + str(it.id)) or not _season_ok(d):
			return
		give(it, it.p)
		gone["b" + str(it.id)] = G.sky.day() + 3
		rebuild_at(it.p)
	else:
		give(it, it.p)
		var days := int(d.get("grow", 4))
		if d.m in TIDE and G.world.material(it.p - Vector3(0, 0.25, 0)) == 3:
			# На пляже собранное скоро наносит заново.
			days = 1 + G.rng.randi() % 2
			_tide[it.id] = it.p
		remove(it, days)


const TIDE: Array[String] = ["shell", "pebble", "flint", "stick"]
var _tide: Dictionary = {}  # собранное на пляже: что -> где


## Шторм прошёл: берег снова усыпан всем, что принесло море.
func tide_in() -> void:
	for id: Variant in _tide:
		if gone.has(id):
			gone.erase(id)
			rebuild_at(_tide[id])
	if not _tide.is_empty():
		G.say(Lang.t("Шторм нанёс на берег ракушек, камней и палок"))
	_tide.clear()
	G.treasure.next = minf(G.treasure.next, G.sky.time)  # шторм мог вынести и бутылку


func has_berries(it: Dictionary) -> bool:
	return FloraDefs.LIST[it.k].t == "berry" and _season_ok(FloraDefs.LIST[it.k]) and not gone.has("b" + str(it.id))


func ground_changed(p: Vector3, r: float) -> void:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k := cell(p) + Vector2i(dx, dz)
			if not _near.has(k):
				continue
			for it: Dictionary in (_near[k].items as Array).duplicate():
				if G.flat(it.p).distance_to(G.flat(p)) > r + 0.4:
					continue
				var d: Dictionary = FloraDefs.LIST[it.k]
				var y := G.world.surface(it.p.x, it.p.z, it.p.y + 1.5)
				if y > it.p.y - 0.7:
					continue
				if d.t == "tree" and float(d.len) > 0.0:
					fell(it, (it.p - p) * Vector3(1, 0, 1), true)
				elif d.t != "rock":
					if d.has("give"):
						gather(it)
					else:
						remove(it, 0)
	for key: String in crops.keys():
		if G.flat(crops[key].p).distance_to(G.flat(p)) < r:
			_unbed(key)


# --- рубка


## Удар топором: dir - откуда бьют (к дереву), power - сила. Возвращает, сколько осталось 0..1.
func chop(it: Dictionary, from: Vector3, power: float, folk := false) -> float:
	var d: Dictionary = FloraDefs.LIST[it.k]
	var q: Dictionary = chops.get(it.id, {})
	if q.is_empty():
		if _falling.any(func(f: Dictionary) -> bool: return f.it.id == it.id):
			return 0.0  # уже валится
		var cut := PackedFloat32Array()
		cut.resize(20)
		q = {"cut": cut, "it": it, "node": null, "y": 0.92 / maxf(it.s, 0.5)}
		chops[it.id] = q
	var dir := G.flat(from - it.p).normalized()
	var a: float = atan2(dir.y, dir.x) - it.a * -1.0
	var bite := 0.17 * power / float(d.hp) / maxf(0.35, it.s)
	for i in 20:
		var da := absf(angle_difference(a, i * TAU / 20.0))
		q.cut[i] = minf(1.35, q.cut[i] + bite * maxf(0.0, cos(minf(da, PI) * 0.95)) * G.rng.randf_range(0.8, 1.2))
	var left := 0.0
	for i in 20:
		var r := maxf(0.0, 1.0 - q.cut[i])
		left += r * r / 20.0
	if left >= 0.60:
		_notch(it, q)
	else:
		# Падает от того, кто рубит: так можно выбрать сторону и не попасть под ствол.
		var away: Vector3 = (it.p - from) * Vector3(1, 0, 1)
		away = away.rotated(Vector3.UP, G.rng.randf_range(-0.3, 0.3))
		var own := from.distance_squared_to(G.player.global_position) > 0.01
		if own:
			away = _aim_fall(it, away, from)  # игрок выбирает сторону сам
			if away == Vector3.ZERO:
				# На пути люди: крикнул и ждёт, пока отойдут. Долго не ждут: в полосе всё равно уже предупреждены.
				q.wait = int(q.get("wait", 0)) + 1
				if int(q.wait) < 8:
					for i in 20:
						q.cut[i] = minf(float(q.cut[i]), 1.0 - 0.25)
					return 0.61
				away = q.get("lane", (it.p - from) * Vector3(1, 0, 1))
			_call_out(from)
		fell(it, away, false, folk, own)
		return 0.0
	return left


## Рисует ли дерево свой узел с зарубкой, а не общее множество.
func _hacked(id: Variant) -> bool:
	return chops.has(id) and chops[id].node != null


## Ствол с новой зарубкой лепит рабочий поток. После первого удара дерево стоит в общем множестве, пока не готов свой узел.
func _notch(it: Dictionary, q: Dictionary) -> void:
	if q.get("busy", false):
		q.again = true
		return
	q.busy = true
	q.again = false
	var mine: Dictionary = it.duplicate()
	var how := {"cut": (q.cut as PackedFloat32Array).duplicate(), "y": q.y}
	var me := get_instance_id()
	Mill.add(func() -> void:
		var m := Flora._trunk_mesh(mine, how)
		(func() -> void:
			var f: Variant = instance_from_id(me)
			if f != null:
				(f as Flora)._notched(mine, m)).call_deferred(), Mill.RUSH)


func _notched(it: Dictionary, m: ArrayMesh) -> void:
	var q: Dictionary = chops.get(it.id, {})
	if q.is_empty():
		return  # уже упало
	q.busy = false
	if q.node == null:
		q.node = _live_tree(it, m)
		_ask_cell(cell(it.p))
	else:
		(q.node.get_child(0) as MeshInstance3D).mesh = m
	if q.again:
		_notch(it, q)


## Лесоруб валит туда, где ничего не построено и никто не стоит и не идёт: ни на дом, ни на остов судна, ни на себя. Кругом
## стройка - как получится. На пути люди - ноль: сперва крикнуть и подождать.
func _aim_fall(it: Dictionary, away: Vector3, from: Vector3) -> Vector3:
	var d: Dictionary = FloraDefs.LIST[it.k]
	var l: float = maxf(float(d.len), float(d.h)) * it.s
	var a: Vector3 = it.p + Vector3(0, 0.92, 0)
	var best := Vector3.ZERO
	var most := -1.0
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]:
		if absf(turn) > 2.0 and best != Vector3.ZERO:
			break  # через себя валят, только если больше некуда
		var u := away.normalized().rotated(Vector3.UP, turn)
		var clear := true
		for side: float in [-0.25, 0.0, 0.25]:
			for up: float in [0.12, 0.5, 1.0]:
				clear = clear and G.ray(a, a + (u.rotated(Vector3.UP, side) * cos(up) + Vector3.UP * sin(up)) * l * 0.95, G.LAYER_BUILD).is_empty()
		if not clear:
			continue
		var gap := _lane(it.p, u, l, from)
		if gap > 2.0:
			return u
		if gap > most:
			most = gap
			best = u
	if best == Vector3.ZERO:
		return away.normalized() if _lane(it.p, away.normalized(), l, from) > 2.0 else Vector3.ZERO
	_beware(it.p, best, l)
	(chops[it.id] as Dictionary).lane = best
	return Vector3.ZERO


## Насколько близко к полосе падения есть люди: и те, кто стоит, и те, кто через полторы секунды войдёт. Сам рубщик не в счёт.
func _lane(at: Vector3, u: Vector3, L: float, from := Vector3.INF) -> float:
	var gap := 9.0
	var all: Array = [G.player]
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and (q as Person).global_position.distance_to(at) < L + 6.0:
			all.append(q)
	for q: CharacterBody3D in all:
		var p := q.global_position
		if from != Vector3.INF and p.distance_to(from) < 0.3:
			continue
		p.y = at.y
		var to := p + q.velocity * Vector3(1, 0, 1) * 1.5
		gap = minf(gap, minf(_seg(p, at, at + u * (L + 1.0)), _seg(to, at, at + u * (L + 1.0))))
	return gap


var _called := 0


## «Берегись!» - голосом того, кто рубил.
func _call_out(from: Vector3) -> void:
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and (q as Person).global_position.distance_to(from) < 0.3:
			G.snd.say(q, "hi", 5.0)
			var ms := Time.get_ticks_msec()
			if ms > _called and from.distance_to(G.player.global_position) < 16.0:
				_called = ms + 15000
				G.say(Lang.t("%s: берегись, дерево!") % (q as Person).pname, "bad")
			return


func _live_tree(it: Dictionary, trunk: ArrayMesh) -> Node3D:
	var d: Dictionary = FloraDefs.LIST[it.k]
	var n := Node3D.new()
	n.transform = item_xf(it)
	add_child(n)
	var tr := MeshInstance3D.new()
	tr.material_override = G.mat("solid")
	tr.mesh = trunk
	Shade.cast(tr, true, false, true)
	n.add_child(tr)
	var cn := "%s%d_crown" % [d.m, int(it.t * 0.999 * int(d.get("v", 1)))]
	if G.has_mesh(cn):
		var crown := G.model(cn, n)
		if G.live_mat(cn, true) == G.mat("leaf"):
			crown.material_override = G.mat("leaf_near")
	return n


const CUT := 20  # долек вокруг ствола у зарубки


## Радиус ствола; та же формула - в tools/art/flora.py: зарубленное дерево не отличается от целого.
static func trunk_radius(t: Dictionary, a: float, y: float) -> float:
	var r: float = t.r
	var root := exp(-maxf(y, 0.0) / maxf(r * 1.25, 0.12))
	return r * (1.0 - 0.40 * clampf(y / float(t.h), 0.0, 1.0)) + r * 0.72 * root * (1.0 + 0.26 * cos(a * 5.0 + 1.0))


static func trunk_of(it: Dictionary) -> Dictionary:
	var d: Dictionary = FloraDefs.LIST[it.k]
	var n := "%s%d" % [d.m, int(it.t * 0.999 * int(d.get("v", 1)))]
	return G.meta.trunks.get(n, {"r": d.r, "h": d.h, "lean": [0.0, 0.0], "kind": 10, "col": [0.60, 0.42, 0.26]})


## Ствол с зарубкой: в каждой дольке своя глубина, поэтому видно, откуда рубили.
## Кора и срез - разные вершины, граница между ними чёткая.
static func _trunk_mesh(it: Dictionary, q: Dictionary, y0 := -0.30, y1 := -1.0) -> ArrayMesh:
	var t := trunk_of(it)
	var top: float = t.h if y1 < 0.0 else y1
	var hc: float = q.y
	# Ряды: обычные ниже и выше зарубки, а в ней пять своих у каждой дольки - край реза ровный.
	var lo := clampf(hc - 0.46, y0, top)
	var hi := clampf(hc + 0.42, y0, top)
	var rows: Array[float] = []
	var y := y0
	while y < lo - 0.03:
		rows.append(y)
		y += clampf((lo - y) * 0.5, 0.08, 0.6)
	var notch := rows.size()
	for q5 in 7:
		rows.append(lerpf(lo, hi, q5 / 6.0))
	y = hi + 0.2
	while y < top - 0.05:
		rows.append(y)
		y += 0.6
	if top > hi + 0.02:
		rows.append(top)
	var bark := Color(t.col[0], t.col[1], t.col[2])
	var wood := Color(1.0, 0.82, 0.46)
	var lean := Vector2(t.lean[0], t.lean[1])
	var ys := rows
	var pts: Array[PackedVector3Array] = []
	for j in rows.size():
		var ring := PackedVector3Array()
		for i in CUT + 1:
			var an := i * TAU / CUT
			var c: float = maxf(q.cut[i % CUT], 0.0)
			var yy := rows[j]
			var r := trunk_radius(t, an, yy)
			if j > notch and j < notch + 6:
				var rc := trunk_radius(t, an, hc)
				var down := maxf(rc * c / 0.80, 0.004)
				var over := maxf(rc * c / 1.15, 0.004)
				yy = clampf([hc - down, hc - down * 0.5, hc, hc + over * 0.5, hc + over][j - notch - 1], lo, hi)
				r = trunk_radius(t, an, yy)
				if j > notch + 1 and j < notch + 5:
					r = minf(r, maxf(rc * (1.0 - c) + absf(yy - hc) * (1.15 if yy > hc else 0.80), -rc * 0.4))
			var k := maxf(0.0, yy / float(t.h))
			ring.append(Vector3(cos(an) * r + lean.x * k * k, yy, sin(an) * r + lean.y * k * k))
		pts.append(ring)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var cs := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var add := func(p: Vector3, nn: Vector3, wooden: bool) -> void:
		v.append(p)
		n.append(nn)
		cs.append(wood if wooden else bark)
		uv.append(Vector2(12 if wooden else int(t.kind), 0))
		uv2.append(octa(nn))
	for j in ys.size() - 1:
		for i in CUT:
			var a := pts[j][i]
			var b := pts[j][i + 1]
			var c := pts[j + 1][i + 1]
			var e := pts[j + 1][i]
			var cut: bool = j > notch and j < notch + 5 and maxf(q.cut[i], q.cut[(i + 1) % CUT]) > 0.02
			# Обход и нормаль - наружу: вывернутая грань пропадает.
			var flat := (e - a).cross(b - a).normalized()
			for p: Vector3 in [a, b, c, a, c, e]:
				var out := Vector3(p.x - lean.x * pow(maxf(p.y, 0.0) / float(t.h), 2.0), 0, p.z - lean.y * pow(maxf(p.y, 0.0) / float(t.h), 2.0)).normalized()
				add.call(p, flat if cut else (out + flat * 0.25).normalized(), cut)
	for e: int in [0, ys.size() - 1]:
		var up := 1.0 if e > 0 else -1.0
		var k := maxf(0.0, ys[e] / float(t.h))
		var mid := Vector3(lean.x * k * k, ys[e], lean.y * k * k)
		for i in CUT:
			var tri := [mid, pts[e][i], pts[e][i + 1]] if up > 0.0 else [mid, pts[e][i + 1], pts[e][i]]
			for p: Vector3 in tri:
				add.call(p, Vector3(0, up, 0), true)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


const BARK := 0.075  # толщина коры, долей радиуса


## Срубленный ствол у самого среза: пень (up - ложь) или комель падающего дерева. Срез один: кольца сверху, со стороны топора - скос с
## волокном, кора доходит до кромки. Раньше сетку зарубленного дерева просто обрезали поперёк, и на вырубленном месте оставался целый
## кружок шире того, что под ним.
static func _hewn(it: Dictionary, cut: PackedFloat32Array, hc: float, up: bool) -> ArrayMesh:
	const N := 32
	var t := trunk_of(it)
	var lean := Vector2(t.lean[0], t.lean[1])
	var on := func(p: Vector2, y: float) -> Vector3:
		var k := maxf(0.0, y / float(t.h))
		return Vector3(p.x + lean.x * k * k, y, p.y + lean.y * k * k)
	# Удары ложатся неровно, но край у среза гладкий.
	var deep := PackedFloat32Array()
	var ways := PackedVector2Array()
	var radii := PackedFloat32Array()
	var mean := 0.0
	var m := cut.size()
	for i in N:
		var at := float(i) * m / N
		var c := 0.0
		for q in 5:
			var x := at + q - 2.0
			var a := int(floorf(x))
			c += lerpf(cut[posmod(a, m)], cut[posmod(a + 1, m)], x - a) * [0.08, 0.24, 0.36, 0.24, 0.08][q]
		deep.append(maxf(0.0, c))
		ways.append(Vector2.from_angle(i * TAU / N))
		radii.append(trunk_radius(t, i * TAU / N, hc))
		mean += radii[i] / N
	# Что осталось поперёк ствола: круг, срезанный с каждой стороны на глубину её зарубки. Середина - где до краёв дальше всего.
	var mid := Vector2.ZERO
	var edge := PackedFloat32Array()
	edge.resize(N)
	for pass_ in 14:
		for i in N:
			edge[i] = radii[i] * (1.0 - deep[i])
		var best := -INF
		for r in 5:
			for i in range(0, N, 2) if r > 0 else [0]:
				var p := ways[i] * mean * 0.18 * r
				var gap := INF
				for j in N:
					gap = minf(gap, edge[j] - p.dot(ways[j]))
				if gap > best:
					best = gap
					mid = p
		if best > mean * 0.30:
			break
		for i in N:
			deep[i] *= 0.88  # перерублено почти целиком: последнее дерево доламывается само
	var side := 1.0 if up else -1.0
	var bark := Color(t.col[0], t.col[1], t.col[2])
	var top := Color(0.925, 0.776, 0.549)  # как торец бревна
	var chip := top.lerp(Notch.WOOD, 0.45)
	# Кольца точек от коры к середине: край коры, её толщина, скос посередине, край среза.
	var rings: Array[PackedVector3Array] = []
	for k in 4:
		rings.append(PackedVector3Array())
	for i in N:
		var out := ways[i] * radii[i]
		var d := out - mid
		var far := 1.0
		for j in N:
			var den := d.dot(ways[j])
			if den > 1e-5:
				far = minf(far, (edge[j] - mid.dot(ways[j])) / den)
		var skin := mean * BARK
		var gone_ := (1.0 - far) * d.length()
		var most := mean * 1.25
		var down := maxf(skin * 0.35, most * tanh(gone_ / (0.80 if not up else 1.15) / most))
		var y := hc + side * down
		var from := ways[i] * trunk_radius(t, i * TAU / N, y)
		var to := mid + d * minf(far, 1.0 - skin / d.length())
		var span := from.distance_to(to)
		var f := clampf(skin / maxf(span, 1e-4), 0.0, 1.0)
		rings[0].append(on.call(from, y))
		rings[1].append(on.call(from.lerp(to, f), lerpf(y, hc, f)))
		# След топора: скос чуть выбран, а не выстроган.
		var dip := 0.05 * down * (0.6 + 0.4 * sin(i * 2.4 + it.a * 7.0)) if f < 0.5 else 0.0
		rings[2].append(on.call(from.lerp(to, lerpf(f, 1.0, 0.5)), lerpf(y, hc, lerpf(f, 1.0, 0.5)) + side * dip))
		rings[3].append(on.call(to, hc))
	var ys: Array[float] = []
	if up:
		var y := 0.35
		while hc + y < float(t.h) - 0.3:
			ys.append(hc + y)
			y += 0.7
		ys.append(t.h)
	else:
		ys.assign([-0.30, 0.0, 0.10, 0.26])
	# Кольца коры не заходят за скос.
	var trunk: Array[PackedVector3Array] = []
	for j in ys.size():
		var ring := PackedVector3Array()
		for i in N:
			var e := rings[0][i].y
			var y := maxf(ys[j], e + 0.02 * (j + 1)) if up else minf(ys[j], e - 0.02 * (ys.size() - j))
			y = minf(y, t.h)
			ring.append(on.call(ways[i] * trunk_radius(t, i * TAU / N, y), y))
		trunk.append(ring)
	# Снизу вверх: у пня кора, толщина коры, скос, срез; у комля наоборот.
	var line: Array = []  # [нижнее кольцо, верхнее, краска, вид, гладко ли по стволу]
	var tag := int(t.kind)
	for j in trunk.size() - 1:
		line.append([trunk[j], trunk[j + 1], bark, tag, true])
	var skins := [[rings[0], rings[1], bark.darkened(0.30), 0, false], [rings[1], rings[2], chip, 18, false], [rings[2], rings[3], chip, 18, false]]
	if up:
		line.append([rings[0], trunk[0], bark, tag, true])
		for q: Array in skins:
			line.append([q[1], q[0], q[2], q[3], q[4]])
	else:
		line.append([trunk[-1], rings[0], bark, tag, true])
		line.append_array(skins)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var cs := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var add := func(p: Vector3, nn: Vector3, col: Color, kind: int) -> void:
		v.append(p)
		n.append(nn)
		cs.append(col)
		uv.append(Vector2(kind, 0))
		uv2.append(octa(nn))
	for q: Array in line:
		var lo: PackedVector3Array = q[0]
		var hi: PackedVector3Array = q[1]
		var faces := PackedVector3Array()
		for i in N:
			var i2 := (i + 1) % N
			faces.append((lo[i] - hi[i2]).cross(hi[i] - lo[i2]))
		for i in N:
			var i2 := (i + 1) % N
			var na := faces[(i + N - 1) % N] + faces[i]
			var nb := faces[i] + faces[i2]
			if q[4]:
				na = Vector3(ways[i].x, 0.0, ways[i].y) + na.normalized() * 0.3
				nb = Vector3(ways[i2].x, 0.0, ways[i2].y) + nb.normalized() * 0.3
			na = na.normalized() if na.length_squared() > 1e-14 else Vector3(0, -side, 0)
			nb = nb.normalized() if nb.length_squared() > 1e-14 else Vector3(0, -side, 0)
			for tri: Array in [[lo[i], na, lo[i2], nb, hi[i2], nb], [lo[i], na, hi[i2], nb, hi[i], na]]:
				if ((tri[2] as Vector3) - tri[0]).cross((tri[4] as Vector3) - tri[0]).length_squared() < 1e-12:
					continue
				for k in 3:
					add.call(tri[k * 2], tri[k * 2 + 1], q[2], q[3])
	var caps: Array = [[rings[3], on.call(mid, hc), -side]]
	if up:
		caps.append([trunk[-1], on.call(Vector2.ZERO, t.h), 1.0])
	for q: Array in caps:
		for i in N:
			var a: Vector3 = q[0][i]
			var b: Vector3 = q[0][(i + 1) % N]
			for p: Vector3 in [q[1], a, b] if q[2] > 0.0 else [q[1], b, a]:
				add.call(p, Vector3(0, q[2], 0), top, 32)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	var out_ := ArrayMesh.new()
	out_.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out_


## Направление двумя числами 0..1 - в таком виде контур ждёт нормаль.
static func octa(n: Vector3) -> Vector2:
	var q := n / (absf(n.x) + absf(n.y) + absf(n.z) + 1e-9)
	var a := Vector2(q.x, q.z)
	if q.y < 0.0:
		a = Vector2((1.0 - absf(q.z)) * (1.0 if q.x >= 0.0 else -1.0), (1.0 - absf(q.x)) * (1.0 if q.z >= 0.0 else -1.0))
	return a * 0.5 + Vector2(0.5, 0.5)


## Дерево падает: шарнир у зарубки, дальше решает тяжесть. folk - свалили жители: всё, что с него, деревенское.
func fell(it: Dictionary, dir: Vector3, uproot: bool, folk := false, men := false) -> void:
	var d: Dictionary = FloraDefs.LIST[it.k]
	var q: Dictionary = chops.get(it.id, {})
	if q.is_empty():
		var cut := PackedFloat32Array()
		cut.resize(20)
		q = {"cut": cut, "it": it, "node": null, "y": 0.92}
	chops.erase(it.id)
	if dir.length() < 0.05:
		dir = Vector3.FORWARD.rotated(Vector3.UP, G.rng.randf() * TAU)
	dir = dir.normalized()
	var long: float = maxf(float(d.len), float(d.h)) * float(it.s)
	_beware(it.p, dir, long)
	var hy: float = 0.0 if uproot else q.y
	var root: bool = not uproot and float(d.len) > 0.0
	if root:
		_stump(it, q.cut, q.y)
		if stumps.has(it.id):
			stumps[it.id].asked = true  # срез пня придёт вместе с комлем
	if planted.has(it.id):
		planted.erase(it.id)
	else:
		gone[it.id] = 0
	G.loose.undercut(it.p, 1.0)
	_far_redo(it.p)
	_falling.append({"it": it, "old": q.node, "dir": dir, "w": 0.12, "a": 0.0, "hy": hy, "t": 0.0, "own": folk, "men": men, "warn": 0.3, "L": long})
	G.snd.at("crack", it.p, 4.0)
	G.snd.at("treefall", it.p, 4.0, 0.0, 0.5)
	# Комель и пень лепит рабочий поток. Дерево трогается с места, когда они готовы, а до тех пор стоит как стояло.
	var mine: Dictionary = it.duplicate()
	var how := {"cut": (q.cut as PackedFloat32Array).duplicate(), "y": q.y}
	var me := get_instance_id()
	Mill.add(func() -> void:
		var butt := Flora._trunk_mesh(mine, how, -0.30) if uproot else Flora._hewn(mine, how.cut, how.y, true)
		var foot := Flora._hewn(mine, how.cut, how.y, false) if root else null
		(func() -> void:
			var f: Variant = instance_from_id(me)
			if f != null:
				(f as Flora)._let_go(mine.id, butt, foot)).call_deferred(), Mill.RUSH)


## Всё слеплено: дерево пошло.
func _let_go(id: Variant, butt: ArrayMesh, foot: ArrayMesh) -> void:
	var at := _falling.find_custom(func(f: Dictionary) -> bool: return f.it.id == id and not f.has("n"))
	if at < 0:
		return
	var f := _falling[at]
	var it: Dictionary = f.it
	var d: Dictionary = FloraDefs.LIST[it.k]
	var hy: float = f.hy
	if is_instance_valid(f.old):
		(f.old as Node).queue_free()
	f.erase("old")
	var piv := Node3D.new()
	piv.position = it.p + Vector3(0, hy * it.s, 0)
	add_child(piv)
	var inner := Node3D.new()
	inner.basis = Basis(Vector3.UP, it.a).scaled(Vector3.ONE * float(it.s))
	inner.position = Vector3(0, -hy * it.s, 0)
	piv.add_child(inner)
	var tr := MeshInstance3D.new()
	tr.material_override = G.mat("solid")
	tr.mesh = butt
	Shade.cast(tr, true, false, true)
	inner.add_child(tr)
	var cn := "%s%d_crown" % [d.m, int(it.t * 0.999 * int(d.get("v", 1)))]
	if G.has_mesh(cn):
		Shade.cast(G.model(cn, inner), true, false, true)  # тень кроны падает вместе с ней, и неподвижное ради неё не переснимают
	f.n = piv
	var k := cell(it.p)
	if foot != null and stumps.has(id):
		stumps[id].mesh = foot
		if _near.has(k):
			# Пень виден сразу; клетка переставится через пару кадров и заменит его своим, этот уйдёт с прежними её узлами.
			var s := MeshInstance3D.new()
			s.mesh = foot
			s.material_override = G.mat("solid")
			s.transform = item_xf(it)
			Shade.cast(s, true)
			add_child(s)
			(_near[k].nodes as Array).append(s)
	_ask_cell(k)


## «Берегись!»: дерево валится пару секунд, и кто стоит на его пути, успевает отбежать вбок.
func _beware(at: Vector3, dir: Vector3, L: float) -> void:
	var side := dir.cross(Vector3.UP).normalized()
	for q: Variant in G.folk.people:
		if not is_instance_valid(q) or (q as Person).global_position.distance_to(at) > L + 2.0:
			continue
		var p := (q as Person).global_position
		p.y = at.y
		if _seg(p, at, at + dir * L) < 2.4:
			# У самого пня - назад, дальше - вбок.
			(q as Person).leap(((p - at).normalized() - dir).normalized() if (p - at).length() < 1.6 and (p - at).dot(dir) < 0.3 else side if (p - at).dot(side) >= 0.0 else -side)


func falling() -> bool:
	return not _falling.is_empty()


## Только что тронулось рядом: стоячая тень ещё на земле, и неподвижное пора переснять. Дальше падает уже живая тень.
func parting(eye: Vector3) -> bool:
	return _falling.any(func(f: Dictionary) -> bool: return f.t < 1.0 and (f.it.p as Vector3).distance_squared_to(eye) < 3600.0)


func _fall(dt: float) -> void:
	for f: Dictionary in _falling.duplicate():
		if not f.has("n"):
			continue  # ещё лепят
		var it: Dictionary = f.it
		var d: Dictionary = FloraDefs.LIST[it.k]
		var L: float = maxf(float(d.len), float(d.h)) * it.s
		f.t += dt
		if f.a < 0.9 and f.t > float(f.warn):
			f.warn = f.t + 0.3
			_beware(it.p, f.dir, float(f.L))  # кто вошёл в полосу, пока оно падает
		f.w += (14.7 / maxf(L, 2.0)) * sin(maxf(f.a, 0.05)) * dt
		f.w *= 1.0 - 0.10 * dt
		f.a += f.w * dt
		var axis: Vector3 = Vector3.UP.cross(f.dir).normalized()
		(f.n as Node3D).basis = Basis(axis, f.a)
		var hit: bool = f.a > PI * 0.62 or f.t > 7.0
		var line: Vector3 = (f.n as Node3D).basis * Vector3.UP
		for k: float in [0.45, 0.7, 0.95]:
			var p: Vector3 = f.n.position + line * L * k
			if p.y < G.world.surface(p.x, p.z, p.y + 3.0) + 0.12:
				hit = hit or f.a > 0.5
		if f.a > 0.7 and not hit:
			var r := G.ray(f.n.position + line * 0.6, f.n.position + line * L * 0.9, G.LAYER_BUILD)
			if not r.is_empty():
				G.build.hit_at(r.collider, r.shape, 900.0)
				hit = true
		if hit:
			_landed(f, line, L)
			_falling.erase(f)


func _landed(f: Dictionary, line: Vector3, L: float) -> void:
	var it: Dictionary = f.it
	var d: Dictionary = FloraDefs.LIST[it.k]
	var base: Vector3 = f.n.position
	f.n.queue_free()
	var mid := base + line * L * 0.5
	G.snd.at("thud", mid, 5.0)
	G.player.shake(clampf(9.0 / maxf(3.0, G.player.global_position.distance_to(mid)), 0.0, 1.0))
	Fx.burst(mid, Color("7f9a4c"), 26, 2.6)
	Fx.dust(base + line * L * 0.8, 1.6)
	G.fauna.scare(mid, 26.0)
	for q: Node3D in G.fauna.near(mid, L):
		if _seg(q.global_position, base, base + line * L) < 0.8:
			if q is Person:
				q.set_meta("fate", "tree")
				# Своё дерево заденет ветвями, но насмерть не давит.
				q.hurt(clampf((q as Person).hp - 8.0, 0.0, 45.0) if f.men else 70.0, base, null)
				q.remove_meta("fate")
				continue
			q.hurt(70.0, base, null)
	if _seg(G.player.global_position, base + line * 1.2, base + line * L) < 0.8:
		G.player.hurt(38.0, Lang.t("придавило деревом"))
	if float(d.len) > 0.0:
		var ln: float = snappedf(float(d.len) * it.s, 0.1)
		# Бревно ложится по склону: оба конца над землёй.
		var p0 := base + line * 0.2
		var p1 := base + line * (ln + 0.2)
		p0.y = maxf(p0.y, G.world.surface(p0.x, p0.z, p0.y + 2.0) + 0.3)
		p1.y = maxf(p1.y, G.world.surface(p1.x, p1.z, p1.y + 3.0) + 0.3)
		var ax := (p1 - p0).normalized()
		var side := ax.cross(Vector3.UP).normalized()
		var st := {"id": d.log, "n": 1, "l": ln}
		var log_ := G.loose.spawn(st, Loose.clear_of(st, Transform3D(Basis(ax, side.cross(ax), side).orthonormalized(), (p0 + p1) * 0.5), base), Vector3.ZERO)
		if f.own:
			log_.set_meta("own", true)
	# Бревно сменяет ствол тут же, а мелочь ложится следом, по вещи за кадр.
	for i in int(d.branch):
		var p := base + line * L * G.rng.randf_range(0.45, 1.0) + Vector3(G.rng.randf_range(-1.2, 1.2), 0.7, G.rng.randf_range(-1.2, 1.2))
		G.loose.later({"id": "stick" if i % 2 == 0 else "firewood", "n": 1 + int(i % 3 == 0)}, p, Vector3.ZERO, f.own)
	if d.has("give"):
		for q: String in d.give:
			G.loose.later({"id": q, "n": int(d.give[q])}, mid + Vector3(0, 0.6, 0), Vector3.ZERO, f.own)
	if d.log != "":
		G.loose.later({"id": "bark", "n": 2}, base + line, Vector3.ZERO, f.own)
	if G.rng.randf() < float(d.resin):
		G.loose.later({"id": "resin", "n": 1 + G.rng.randi() % 2}, base + line * 1.4 + Vector3(0, 0.5, 0), Vector3.ZERO, f.own)
	if d.sap != "" and G.rng.randf() < 0.75:
		G.loose.later({"id": d.sap, "n": 1 + G.rng.randi() % 2}, mid + Vector3(0.4, 0.5, 0.2), Vector3.ZERO, f.own)
	if d.has("fruit") and not gone.has("f" + str(it.id)):
		G.loose.later({"id": d.fruit, "n": int(d.fruit_n)}, base + line * L * 0.8 + Vector3(0, 0.6, 0), Vector3.ZERO, f.own)


static func _seg(p: Vector3, a: Vector3, b: Vector3) -> float:
	return Geometry3D.get_closest_point_to_segment(p, a, b).distance_to(p)


func has_fruit(it: Dictionary) -> bool:
	var d: Dictionary = FloraDefs.LIST[it.k]
	return d.has("fruit") and _season_ok(d) and not it.get("young", false) and (not gone.has("f" + str(it.id)) or G.sky.day() >= gone["f" + str(it.id)])


func take_fruit(it: Dictionary) -> void:
	var d: Dictionary = FloraDefs.LIST[it.k]
	gone["f" + str(it.id)] = G.sky.day() + 4
	G.player.bag.gain({"id": d.fruit, "n": int(d.fruit_n)}, it.p)
	if d.m == "apple":
		rebuild_at(it.p)  # сняли - на ветках их больше нет


func plant_tree(kind: String, p: Vector3) -> void:
	planted["p%d" % (Time.get_ticks_usec() % 1000000000)] = {"k": FloraDefs.TREE_KIND[kind], "p": p, "day": G.sky.time}
	rebuild_at(p)
	_far_redo(p)


# --- огород


## Чьей кучкой рисуется грядка: по TILE клеток в стороне, как и прочая мелочь. Каждый вид посевов - вызов в картинке и ещё один в тенях, а граней
## в них сотня-другая.
static func bed(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL / TILE), floori(p.z / CELL / TILE))


static func crop_key(p: Vector3) -> String:
	return "%d,%d" % [roundi(p.x / 0.8), roundi(p.z / 0.8)]


func sow(kind: String, p: Vector3) -> bool:
	var k := crop_key(p)
	if crops.has(k):
		return false
	var q := Vector3(roundf(p.x / 0.8) * 0.8, p.y, roundf(p.z / 0.8) * 0.8)
	q.y = G.world.surface(q.x, q.z, p.y + 1.0)
	crops[k] = {"k": kind, "p": q, "g": 0.0, "w": 0.35}
	var c := bed(q)
	_beds.get_or_add(c, {})[k] = true
	_bed_due[c] = true
	return true


func water_crops(p: Vector3, r: float, amount: float) -> int:
	var n := 0
	for k: String in crops:
		if (crops[k].p as Vector3).distance_to(p) < r:
			crops[k].w = minf(1.2, crops[k].w + amount)
			n += 1
	return n


func crop_near(p: Vector3, r: float) -> String:
	var best := ""
	var bd := r
	for k: String in crops:
		var q := (crops[k].p as Vector3).distance_to(p)
		if q < bd:
			bd = q
			best = k
	return best


func harvest(k: String) -> void:
	var q: Dictionary = crops[k]
	var d: Dictionary = FloraDefs.CROPS[q.k]
	if q.g >= 1.0:
		for id: String in d.give:
			G.player.bag.gain({"id": id, "n": int(d.give[id])}, q.p)
	_unbed(k)


func _unbed(k: String) -> void:
	var c := bed(crops[k].p)
	crops.erase(k)
	(_beds.get(c, {}) as Dictionary).erase(k)
	_bed_due[c] = true


func _grow(dt: float) -> void:
	for k: String in crops:
		_sprout(k, dt)


## Обход посевов понемногу за кадр: весь огород деревни разом - рывок каждые две секунды.
func _grow_rows(until: float) -> void:
	while not _rows.is_empty():
		for i in mini(8, _rows.size()):
			var k: String = _rows.pop_back()
			if crops.has(k):
				_sprout(k, 2.0)
		if Time.get_ticks_usec() > until:
			return


func _sprout(k: String, dt: float) -> void:
	var days: float = dt / Sky3D.DAY * G.sky.speed
	var q: Dictionary = crops[k]
	var d: Dictionary = FloraDefs.CROPS[q.k]
	var t := G.sky.temperature(q.p)
	if G.sky.rain > 0.2:
		q.w = minf(1.2, q.w + days * 6.0)
	q.w = maxf(0.0, q.w - days * 0.55)
	var st := mini(3, int(q.g * 3.0001))
	if t < float(d.cold) - 6.0 and q.g < 1.0:
		q.g = maxf(0.0, q.g - days * 0.2)
	elif q.w > 0.02 and t > float(d.cold):
		q.g = minf(1.0, q.g + days / float(d.days))
	if mini(3, int(q.g * 3.0001)) != st:
		_bed_due[bed(q.p)] = true


## Прошло время без игрока: сон или отъезд.
func skip(days: float) -> void:
	for i in 24:
		_grow(days / 24.0 * Sky3D.DAY / G.sky.speed)
	_crop_dirty = true


## Перерисовать только те клетки, где что-то выросло, посажено или сжато. По клеткам и множества: одно на все огороды мира рисовалось
## целиком, где бы ни стоял игрок.
func _draw_crops() -> void:
	var all := _crop_dirty or G.player == null or not G.player.active
	if _crop_dirty:
		_crop_dirty = false
		for c: Vector2i in _beds:
			_bed_due[c] = true
		for c: Vector2i in _crop_nodes:
			for m: String in _crop_nodes[c]:
				(_crop_nodes[c][m][0] as Node).queue_free()
		_crop_nodes.clear()
		_beds.clear()
		for k: String in crops:
			var c := bed(crops[k].p)
			_beds.get_or_add(c, {})[k] = true
			_bed_due[c] = true
	var until := Time.get_ticks_usec() + 400
	while not _bed_due.is_empty():
		var c: Vector2i = _bed_due.keys()[0]
		_bed_due.erase(c)
		_draw_bed(c)
		if not all and Time.get_ticks_usec() > until:
			return


func _draw_bed(c: Vector2i) -> void:
	var groups := {}
	for k: String in _beds.get(c, {}):
		var q: Dictionary = crops[k]
		var m := "crop_%s%d" % [q.k, mini(3, int(q.g * 3.0001))]
		if not groups.has(m):
			groups[m] = [] as Array[String]
		groups[m].append(k)
	var had: Dictionary = _crop_nodes.get_or_add(c, {})
	for m: String in had.keys():
		if not groups.has(m) or hash(groups[m]) != had[m][1]:
			(had[m][0] as Node).queue_free()
			had.erase(m)
	for m: String in groups:
		if had.has(m):
			continue
		var list := []
		for k: String in groups[m]:
			var p: Vector3 = crops[k].p
			list.append(Transform3D(Basis(Vector3.UP, p.x * 13.0 + p.z * 7.0), p))
		var n := _multi(m, list, G.live_mat(m, true), true)
		if G.only(m, [4]):
			# Колосья к краю травы уменьшаются до нуля сами (см. leaf.gdshaderinc), дальше их и не рисуем.
			n.visibility_range_end = ([20.0, 20.0, 30.0, 38.0][clampi(G.opt.get("grass", 1), 0, 3)] as float) + CELL * TILE * 0.75
		had[m] = [n, hash(groups[m])]
	if had.is_empty():
		_crop_nodes.erase(c)
	if (_beds.get(c, {}) as Dictionary).is_empty():
		_beds.erase(c)


func save() -> Dictionary:
	var pl := []
	for id: String in planted:
		pl.append([id, planted[id].k, G.arr(planted[id].p), planted[id].day])
	var cr := []
	for k: String in crops:
		cr.append([crops[k].k, G.arr(crops[k].p), crops[k].g, crops[k].w])
	var st := []
	for id: String in stumps:
		var s: Dictionary = stumps[id]
		var c := []
		for v: float in s.cut:
			c.append(snappedf(v, 0.05))
		st.append([id, s.it.k, G.arr(s.it.p), snappedf(s.it.s, 0.001), snappedf(s.it.a, 0.001), snappedf(s.it.t, 0.001), c, snappedf(s.y, 0.01)])
	return {"gone": gone, "planted": pl, "crops": cr, "stumps": st}


func restore(d: Dictionary) -> void:
	gone = d.get("gone", {})
	for q: Array in d.get("stumps", []):
		_stump({"k": int(q[1]), "id": q[0], "p": G.vec(q[2]), "s": q[3], "a": q[4], "t": q[5]}, PackedFloat32Array(q[6]), q[7])
	for q: Array in d.get("planted", []):
		planted[q[0]] = {"k": int(q[1]), "p": G.vec(q[2]), "day": q[3]}
	for q: Array in d.get("crops", []):
		crops[crop_key(G.vec(q[1]))] = {"k": q[0], "p": G.vec(q[1]), "g": q[2], "w": q[3]}
	_crop_dirty = true
