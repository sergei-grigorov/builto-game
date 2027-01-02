class_name Terrain
extends Node3D
## Земля вокруг игрока: рядом - подробные куски, вдали - простые плитки. Считается в рабочих потоках.
## Кусок 16 м - одна сетка, пока в нём не копали. Потом он состоит из восьми частей по 8 м, и каждая
## правка перестраивает только те, до которых достала. Части одной правки встают в одном кадре.

const CHUNK := 16.0
const TURF := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT  # оттенок травы

var radius := 2
var _chunks: Dictionary = {}  # Vector3i -> {mi, body, parts}, части - {mi, body} по номеру 8-метровой клетки
var _flying: Dictionary = {}  # Vector3i -> сколько сборок куска целиком в работе
var _part_ver: Dictionary = {}
var _part_shown: Dictionary = {}  # часть -> какая её правка уже стоит на месте
var _grass_dirty: Dictionary = {}
var _grass_wait := 0.0
var _want: Dictionary = {}  # Vector3i -> версия, которую ждём
var _ver: Dictionary = {}
var _done: Array = []
var _ripe: Array = []  # куски, у которых готова и земля для столкновений
var _lock := Mutex.new()
var _running := 0
var _center := Vector3i(99999, 0, 0)
var _cols: Dictionary = {}  # Vector2i -> [минимум y, максимум y] кусков поверхности
var _tiles: Dictionary = {}  # [размер, x, z] -> узел
var _tile_wait: Dictionary = {}
var _tiles_got: Array = []  # готовые дальние плитки: на границе их приходит целый ряд, ставим по одной за кадр
var _near_rect := Vector4()
var _mid_rect := Vector4()
var _mat_mid: ShaderMaterial
var _mat_far: ShaderMaterial
var _tick := 0.0
var _again: Dictionary = {}  # куски, которым сменили одежду: перестроить, когда не до срочного
var _under := false
var _deep_done := false  # пещеры под загруженной землёй уже просмотрены
var _lava: Dictionary = {}
var _bare: Array = []  # куски, которым ещё не посчитан заслон, см. _shield: [кусок, место, сетка, ответ ядра]
var _shielding := false
var bumps := Bumps.new(self)
var magma: Magma
var horizon: Horizon
var far_range := 1


func _ready() -> void:
	magma = Magma.new()
	magma.visible = false
	add_child(magma)
	horizon = Horizon.new()
	add_child(horizon)
	_mat_mid = G.mat("terrain_far:mid")
	_mat_far = G.mat("terrain_far:far")


func key_at(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CHUNK), floori(p.y / CHUNK), floori(p.z / CHUNK))


func _column(c: Vector2i) -> Array:
	if not _cols.has(c):
		var lo := 1e9
		var hi := -1e9
		for i in 5:
			for j in 5:
				var h := G.world.height((c.x + i * 0.25) * CHUNK, (c.y + j * 0.25) * CHUNK)
				lo = minf(lo, h)
				hi = maxf(hi, h)
		_cols[c] = [floori((lo - 3.0) / CHUNK), floori((hi + 2.0) / CHUNK)]
	return _cols[c]


func _needed(c: Vector3i) -> Dictionary:
	var out := {}
	for dx in range(-radius, radius + 1):
		for dz in range(-radius, radius + 1):
			var r: Array = _column(Vector2i(c.x + dx, c.z + dz))
			var pr := maxi(absi(dx), absi(dz))
			for y in range(r[0], r[1] + 1):
				out[Vector3i(c.x + dx, y, c.z + dz)] = pr
	# Под землёй нужен запас шире: в пещере видно дальше соседнего куска.
	var w := 2 if G.player and G.player.deep > 4.0 else 1
	for dx in range(-w, w + 1):
		for dz in range(-w, w + 1):
			for dy in range(-1, 2):
				var k := Vector3i(c.x + dx, c.y + dy, c.z + dz)
				if not out.has(k):
					out[k] = maxi(maxi(absi(dx), absi(dz)), absi(dy)) * 2
	return out


func update_around(p: Vector3) -> void:
	var c := key_at(p)
	var under: bool = G.player and G.player.deep > 4.0
	if c == _center and under == _under:
		return
	_under = under
	_center = c
	var need := _needed(c)
	_deep_done = false
	for k: Vector3i in _chunks.keys():
		if not need.has(k) and (maxi(absi(k.x - c.x), absi(k.z - c.z)) > radius or absi(k.y - c.y) > 2):
			_drop(k)
	_want.clear()
	for k: Vector3i in need:
		if not _chunks.has(k):
			_want[k] = need[k]
	_tiles_around(p)
	_tick = 0.0
	_turn = 0  # сперва вырез в дальней земле: ушедшие куски уже спрятаны
	if _cols.size() > 900:
		_cols.clear()


func _drop(k: Vector3i) -> void:
	var q: Dictionary = _chunks[k]
	for e: Dictionary in [q] + q.parts.values():
		for n: Variant in [e.mi, e.body]:
			if n != null and G.player and G.player.active:
				(n as Node3D).visible = false
				_waste.append(n)
				if e.mi == n:
					e.mi = null
				else:
					e.body = null
		_free_piece(e)
	_chunks.erase(k)


func _free_piece(q: Dictionary) -> void:
	if q.mi:
		q.mi.queue_free()
	if q.body:
		q.body.queue_free()
	if q.get("cover") != null:
		(q.cover as Node).free()
	for k: String in ["cover", "form", "shut"]:
		q.erase(k)
	q.mi = null
	q.body = null


## Встала ли земля там, где точка. Выше рельефа кусков нет: на третьем этаже и на мачте отвечает верхний кусок столба.
func loaded(p: Vector3) -> bool:
	var k := key_at(p)
	if _chunks.has(k):
		return true
	var r: Array = _cols.get(Vector2i(k.x, k.z), [])
	return not r.is_empty() and k.y > int(r[1]) and _chunks.has(Vector3i(k.x, int(r[1]), k.z))


## Доля готового вокруг точки, для экрана загрузки.
func progress() -> float:
	if _center.x == 99999:
		return 0.0
	var need := _needed(_center)
	var n := 0
	for k: Vector3i in need:
		if _chunks.has(k):
			n += 1
	return float(n) / need.size()


## Земля изменилась: перестроить задетые части вне очереди. d - ответ ядра на правку.
func refresh(d: Dictionary) -> void:
	for p: Vector3i in d.parts:
		var c := Vector3i(p.x >> 1, p.y >> 1, p.z >> 1)
		if _chunks.has(c):
			_due[p] = true
			_due_cols[Vector2i(c.x, c.z)] = true
		elif _flying.has(c):
			_due_whole[c] = true
		elif maxi(absi(c.x - _center.x), absi(c.z - _center.z)) <= radius and absi(c.y - _center.y) <= 3:
			_dug_new[c] = true
			_start(c)  # докопались до куска, которого под землёй ещё не было: без него в дне ямы зияла бы пустота
	_dig_on()
	for k: Vector3i in d.chunks:
		_grass_dirty[k] = true
	if G.flora != null:
		G.flora.dug(d.chunks)
	_grass_wait = 0.4


var _due: Dictionary = {}  # части, которые копнули, а строить ещё не начали
var _due_cols: Dictionary = {}  # столбы кусков, в которых они лежат
var _due_whole: Dictionary = {}  # куски, которые копнули, пока их лепят впервые
var _dug_new: Dictionary = {}  # куски, до которых докопались, а их ещё ни разу не было
var _dig_runs := 0
const DIG_RUNS := 2  # столько правок земли строятся разом


## Начать строить накопанное. Удары чаще, чем строится земля, складываются в одну правку: раньше каждая новая отменяла все прежние, и пока
## копают, на экране и под ногами стояла старая земля, а рядом с ней кое-где новая - со щелью в пустоту.
func _dig_on() -> void:
	for c: Vector3i in _due_whole.keys():
		if not _flying.has(c):
			_due_whole.erase(c)
			if _chunks.has(c):
				_start(c)
	if _due.is_empty() or _dig_runs >= DIG_RUNS:
		return
	var items: Array = []
	for p: Vector3i in _due:
		if _chunks.has(Vector3i(p.x >> 1, p.y >> 1, p.z >> 1)):
			_part_ver[p] = int(_part_ver.get(p, 0)) + 1
			items.append([p, true, _part_ver[p]])
	_due.clear()
	_due_cols.clear()
	if not items.is_empty():
		_dig_runs += 1
		_build(items)


## Не ждёт ли правка соседа снизу, которого ещё ни разу не было: встают они в одном кадре.
func _alone(batch: Dictionary) -> bool:
	if batch.chunk != null:
		return false
	for g: Array in batch.got:
		for d: Vector3i in [Vector3i.DOWN, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
			var n: Vector3i = g[0] + d
			var c := Vector3i(n.x >> 1, n.y >> 1, n.z >> 1)
			if _dug_new.has(c):
				if _chunks.has(c) or not _flying.has(c):
					_dug_new.erase(c)
				else:
					return true
	return false


## Земля та же, а рисунок на ней другой (протоптали дорогу): перестроим кусок, как только разойдёмся со срочным.
func again(k: Vector3i) -> void:
	if _chunks.has(k) or _flying.has(k):
		_again[k] = true


func _start(k: Vector3i) -> void:
	_want.erase(k)
	_again.erase(k)
	_flying[k] = int(_flying.get(k, 0)) + 1
	_ver[k] = int(_ver.get(k, 0)) + 1
	var items: Array = []
	if G.world.split(k):
		for i in 8:
			var p := k * 2 + Vector3i(i & 1, i >> 2, (i >> 1) & 1)
			_part_ver[p] = int(_part_ver.get(p, 0)) + 1
			items.append([p, true, _part_ver[p]])
	else:
		items.append([k, false, _ver[k]])
	_build(items, k)


var _digs: Dictionary = {}  # столб кусков -> сколько правок земли ещё строится


## Копают ли сейчас в этой плитке или рядом: старая земля ещё не сменилась новой.
func digging(k: Vector2i) -> bool:
	if _digs.is_empty() and _due_cols.is_empty():
		return false
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if _digs.has(k + Vector2i(dx, dz)) or _due_cols.has(k + Vector2i(dx, dz)):
				return true
	return false


## Построить сетки в рабочих потоках; готовы все - отдать разом.
func _build(items: Array, chunk: Variant = null) -> void:
	_running += 1
	var w := G.world
	var batch := {"left": items.size(), "got": [], "chunk": chunk, "ver": _ver.get(chunk, 0) if chunk != null else 0}
	if chunk == null:
		# Копка: дёрн над этим местом сменится вместе с землёй, а не раньше неё, см. digging.
		batch.cols = {}
		for q: Array in items:
			batch.cols[Vector2i(q[0].x >> 1, q[0].z >> 1)] = true
		for c: Vector2i in batch.cols:
			_digs[c] = int(_digs.get(c, 0)) + 1
	var eye := G.player.global_position + Vector3(0, 1.2, 0) if G.player else Vector3.ZERO
	var rocks := Bumps.on()
	var feet := bumps.foot.list
	for q: Array in items:
		G.job(func() -> void:
			var a: Array = w.build_part(q[0]) if q[1] else w.build_chunk(q[0])
			var mesh: ArrayMesh = null
			var land := PackedVector3Array()
			var ore: ArrayMesh = null
			var stones: Array = []
			if not a.is_empty():
				var at := Vector3(q[0]) * CHUNK * (0.5 if q[1] else 1.0)
				mesh = _mesh(a)
				land = a[5]
				mesh.set_meta("form", hash(land))
				ore = Ores.build(w, at, a)
				if rocks:
					stones = Bumps.prepare(w, a, mesh, at, q[1], eye, feet)
			_lock.lock()
			batch.got.append([q[0], q[1], q[2], mesh, land, ore, stones, a])
			batch.left -= 1
			if batch.left == 0:
				_done.append(batch)
			_lock.unlock(), false, (Vector3(q[0]) + Vector3.ONE * 0.5) * CHUNK * (0.5 if q[1] else 1.0))


## Земля для столкновений: формы заводит главный поток, лепит рабочий, и только потом кусок встаёт на место, см. G.ripen.
func _knead(batch: Dictionary) -> void:
	var all := []
	for g: Array in batch.got:
		var shape: Array[ConcavePolygonShape3D] = []
		if not (g[4] as PackedVector3Array).is_empty():
			var s := ConcavePolygonShape3D.new()
			s.set_faces(g[4])
			shape.append(s)
			all.append(s)
		g[4] = shape
	if all.is_empty():
		_lock.lock()
		_ripe.append(batch)
		_lock.unlock()
		return
	G.job(func() -> void:
		G.ripen(all)
		_lock.lock()
		_ripe.append(batch)
		_lock.unlock(), false, (Vector3(batch.got[0][0]) + Vector3.ONE * 0.5) * CHUNK * (0.5 if batch.got[0][1] else 1.0))


## С какого расстояния видна прореженная сетка: метров на точку экрана, около 18 и 36 метров от глаз.
const THIN: Array[float] = [0.025, 0.05]


## Виды земли, у каждого свой шейдер: сплошная трава, голая земля и песок, край дёрна, скала и всё остальное. Порядок - как в ядре.
const KINDS: Array[String] = ["turf", "bare", "edge", "rock", "terrain"]
const PAINTED: Array[String] = ["turf", "bare", "edge", "rock", "terrain", "turf:fine", "bare:fine", "edge:fine", "rock:fine", "terrain:fine"]


## Складки у стены нет, точка на своём месте: у всей земли тот же склад вершин, что у мелкой сетки у ног (Bumps).
## На снимках с телефона мелкая трава была зелёной, а сплошная, с тем же шейдером, но другим складом, - чёрной.
static func _flat(n: int) -> PackedByteArray:
	var out := PackedInt32Array()
	out.resize(n)
	out.fill(0x8000)
	return out.to_byte_array()


## Из одной сетки ядра - по поверхности на каждый вид земли. Имена материалов лежат в метке.
static func _mesh(parts: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	var mats: Array[String] = []
	for i in mini(parts.size(), KINDS.size()):
		var a: Array = parts[i]
		if a.is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = a[0]
		arr[Mesh.ARRAY_NORMAL] = a[1]
		arr[Mesh.ARRAY_COLOR] = a[2]
		arr[Mesh.ARRAY_TEX_UV] = a[3]
		arr[Mesh.ARRAY_TEX_UV2] = a[5]
		arr[Mesh.ARRAY_CUSTOM0] = a[6]
		arr[Mesh.ARRAY_CUSTOM1] = _flat((a[0] as PackedVector3Array).size())
		arr[Mesh.ARRAY_INDEX] = a[8] if a.size() > 8 else a[4]  # те же треугольники, но соседние подряд: видеочип не считает общие вершины заново
		var far := {}
		if a.size() > 7:
			for k in (a[7] as Array).size():
				if (a[7][k] as PackedInt32Array).size() < (a[4] as PackedInt32Array).size():
					far[THIN[k]] = a[7][k]
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], far, TURF | Bumps.NEW)
		mats.append(KINDS[i])
	m.set_meta("mats", mats)
	return m


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"земля", since)


func _each_frame(dt: float) -> void:
	if G.world == null:
		return
	if not _after.is_empty():
		(_after.pop_front() as Callable).call()
	var limit := 12 if G.game != null and G.game.veiled else 4 if G.player == null or not G.player.active else 3  # за дощечкой кадры длинные, и куски ждали бы не потоков, а кадра
	while _running < limit and not _want.is_empty():
		var best: Vector3i
		var bp := 1000
		for k: Vector3i in _want:
			if _want[k] < bp:
				bp = _want[k]
				best = k
		_start(best)
	if _running == 0 and _want.is_empty() and not _deep_done:
		_reach()
	# Заслоны раньше новых красок: в городе тропы топчут без конца, и после всех перекрасок до заслонов не доходило бы никогда.
	if _want.is_empty() and _running < 2 and _dig_runs == 0 and not _shielding and not _bare.is_empty():
		_shield(_next_bare())
	if _running + int(_shielding) < 2 and _want.is_empty() and not _again.is_empty():
		var k := Vector3i.ZERO
		var near := 1 << 30
		for i: Vector3i in _again:
			var d := maxi(absi(i.x - _center.x), absi(i.z - _center.z)) * 4 + absi(i.y - _center.y)
			if d < near:
				near = d
				k = i
		if _chunks.has(k):
			_start(k)
		elif not _flying.has(k):  # кусок ещё лепят впервые: перекрасим, когда встанет
			_again.erase(k)
	_lock.lock()
	var raw := _done
	_done = []
	var got := _ripe
	_ripe = []
	var veil: bool = G.game != null and G.game.veiled  # за дощечкой загрузки: спешим, но кадр не занимаем целиком, иначе шкала стоит
	var land: Array = _tiles_got.slice(0, 1 if G.player and G.player.active else 2 if veil else 8)
	_tiles_got = _tiles_got.slice(land.size())
	_lock.unlock()
	for q: Array in land:
		_tile_done(q[0], q[1], q[2], q[3])
		if _tiles.has(q[0]):
			_tiles[q[0]].set_meta("land", q[4])
			_pack(_pack_of(q[0]))
	var play: bool = G.player and G.player.active
	var kneads := Time.get_ticks_usec()
	for i in raw.size():
		if i > 0 and (play and raw[i].chunk != null or veil and Time.get_ticks_usec() - kneads > 6000):
			_lock.lock()
			_done = raw.slice(i) + _done  # формы новых кусков - по куску за кадр
			_lock.unlock()
			break
		_knead(raw[i])
	for i in mini(3, _waste.size()):
		_waste.pop_back().queue_free()
	var n := 0
	var began := Time.get_ticks_usec()
	var most := G.us(1500 if got.size() + _want.size() < 7 else 3000)  # отстаём - берём больше
	var ours: bool = not play or not got.any(func(b: Dictionary) -> bool: return b.chunk != null) or G.turn(&"земля", 2.0 if got.size() + _want.size() < 7 else 4.0)
	for i in got.size():
		if not ours and got[i].chunk != null or _alone(got[i]):
			_lock.lock()
			_ripe.append(got[i])  # не наш кадр; копка не ждёт никого, кроме нового куска под собой
			_lock.unlock()
			continue
		var full := n > 0 and Time.get_ticks_usec() - began > most
		if veil:
			full = n > 0 and Time.get_ticks_usec() - began > 12000
		while play and not full and not _stage(got[i]):
			full = Time.get_ticks_usec() - began > most
		if full:
			_lock.lock()
			_ripe = got.slice(i) + _ripe
			_lock.unlock()
			break
		_running -= 1
		if got[i].chunk == null:
			_dig_runs -= 1
		n += 1 if _apply(got[i]) else 0
		Laps.made(&"кусок земли")
	_dig_on()
	G.spent(began)
	if not _grass_dirty.is_empty():
		_grass_wait -= dt
		if _grass_wait < 0.0:
			G.flora.refresh_grass(_grass_dirty.keys())
			_grass_dirty.clear()
	bumps.step()
	_tick -= dt
	if _tick < 0.0:
		# Три обхода, каждый раз в четверть секунды, но не в одном кадре.
		_turn = (_turn + 1) % 3
		_tick = 0.25 / 3.0
		var now: bool = G.player == null or not G.player.active
		if now or _turn == 0:
			bumps.tick(G.player.camera.global_position if G.player and G.player.camera else Vector3.ZERO)
		if now or _turn == 1:
			_update_rects()
		if now or _turn == 2:
			_show_tiles()


## Пещера уходит под куски, которые видны с поверхности: без её продолжения в устье зияла бы дыра в пустоту.
## Сетка упирается в грань куска - значит, за гранью есть что показать. Глубже двух кусков от поверхности уже темно.
func _reach() -> void:
	_deep_done = true
	for k: Vector3i in _chunks:
		var q: Dictionary = _chunks[k]
		var r: Array = _column(Vector2i(k.x, k.z))
		if k.y < r[0] - 1:
			continue
		var pieces: Array = [q]
		pieces.append_array(q.parts.values())
		for e: Dictionary in pieces:
			if e.mi == null:
				continue
			var box: AABB = e.mi.mesh.get_aabb()
			box.position += e.mi.position - Vector3(k) * CHUNK
			for i in 5:
				var d: Vector3i = [Vector3i.DOWN, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK][i]
				var gap: float = [box.position.y, box.position.x, CHUNK - box.end.x, box.position.z, CHUNK - box.end.z][i]
				var n := k + d
				if gap > 0.05 or _chunks.has(n) or _flying.has(n) or _want.has(n) or maxi(absi(n.x - _center.x), absi(n.z - _center.z)) > radius or absi(n.y - _center.y) > 2:
					continue
				var to: Array = _column(Vector2i(n.x, n.z))
				if n.y < to[0] and n.y >= to[0] - 2:
					_want[n] = 6
					_deep_done = false


var _turn := 0
var _waste: Array[Node] = []  # куски, от которых ушли: уже спрятаны, убираем понемногу


## Новый кусок собирается не на виду: за раз - одна его часть, её тело и сетка. Встаёт он весь сразу, см. _apply. На телефоне восемь тел
## с сетками за кадр были рывком на каждом шестнадцатом метре бега. Копка не ждёт. Правда - осталось только показать.
func _stage(batch: Dictionary) -> bool:
	if batch.chunk == null or batch.ver != _ver[batch.chunk]:
		return true
	var i := int(batch.get("set", 0))
	if i >= (batch.got as Array).size():
		return true
	batch.set = i + 1
	Laps.made(&"часть куска")
	var g: Array = batch.got[i]
	var q := {"mi": null, "body": null}
	_place(q, Vector3(g[0]) * CHUNK * (0.5 if g[1] else 1.0), g[3], g[4], g[5], g[6], g[7])
	if q.mi:
		(q.mi as Node3D).visible = false
	g.append(q)
	return i + 1 >= (batch.got as Array).size()


## Собранное не пригодилось.
func _scrap(batch: Dictionary) -> void:
	for g: Array in batch.got:
		if g.size() > 8:
			_free_piece(g[8])
			g.resize(8)


func _apply(batch: Dictionary) -> bool:
	for c: Vector2i in batch.get("cols", {}):
		_digs[c] -= 1
		if _digs[c] <= 0:
			_digs.erase(c)
	if batch.chunk != null:
		var k: Vector3i = batch.chunk
		_flying[k] -= 1
		if _flying[k] <= 0:
			_flying.erase(k)
		if batch.ver != _ver[k] or maxi(absi(k.x - _center.x), absi(k.z - _center.z)) > radius + 1:
			_scrap(batch)
			return false
		if not _chunks.has(k):
			_chunks[k] = {"mi": null, "body": null, "parts": {}}
			_lava_at(k)
	var any := false
	for g: Array in batch.got:
		var part: bool = g[1]
		var k: Vector3i = g[0]
		var c := Vector3i(k.x >> 1, k.y >> 1, k.z >> 1) if part else k
		if not _chunks.has(c) or part and int(_part_shown.get(k, 0)) > int(g[2]):
			if g.size() > 8:
				_free_piece(g[8])
			continue
		if part:
			_part_shown[k] = g[2]
		if g.size() > 8:
			var made: Dictionary = g[8]
			var was: Dictionary = _chunks[c].parts.get(k, {}) if part else _chunks[c]
			if not was.is_empty():
				_hand(was, made)
				_free_piece(was)
			if part:
				_chunks[c].parts[k] = made
			else:
				made.parts = was.parts
				_chunks[c] = made
			if made.mi:
				(made.mi as Node3D).visible = true
			any = any or g[3] != null
			continue
		var q: Dictionary = _chunks[c]
		if part:
			if not q.parts.has(k):
				q.parts[k] = {"mi": null, "body": null}
			q = q.parts[k]
		_place(q, Vector3(k) * CHUNK * (0.5 if part else 1.0), g[3], g[4], g[5], g[6], g[7])
		any = any or g[3] != null
	# Пока не готовы все восемь частей, видна прежняя целая сетка.
	for g: Array in batch.got:
		var k: Vector3i = g[0]
		var q: Dictionary = _chunks.get(Vector3i(k.x >> 1, k.y >> 1, k.z >> 1) if g[1] else k, {})
		if g[1] and not q.is_empty() and q.mi:
			var full: bool = q.parts.size() == 8
			for i: Vector3i in q.parts:
				if q.parts[i].mi:
					q.parts[i].mi.visible = full
			if full:
				_free_piece(q)
	return any


func _place(q: Dictionary, at: Vector3, mesh: ArrayMesh, shape: Array[ConcavePolygonShape3D], ore: ArrayMesh = null, stones: Array = [], raw: Array = []) -> void:
	if mesh == null:
		_free_piece(q)
		return
	if q.mi == null:
		q.mi = MeshInstance3D.new()
		q.mi.position = at
		Shade.cast(q.mi, false)
		add_child(q.mi)
	q.mi.mesh = mesh
	q.mi.lod_bias = [0.6, 0.8, 1.0][clampi(G.opt.get("quality", 1), 0, 2)]
	for n: Node in q.mi.get_children():
		q.mi.remove_child(n)
		n.queue_free()
	Bumps.lay(q.mi, stones)
	var form: int = mesh.get_meta("form")
	if q.get("form") != form or not q.get("shut", false):
		if q.get("cover") != null:
			(q.cover as Node).free()
		q.cover = null
		q.form = form
		q.shut = false
		_bare.append([q, at, mesh, raw])
	if ore:
		var o := MeshInstance3D.new()
		o.mesh = ore
		o.material_override = G.mat("solid")
		o.visibility_range_end = 46.0
		Shade.cast(o, false)
		q.mi.add_child(o)
	var mats: Array = mesh.get_meta("mats")
	for i in mats.size():
		q.mi.set_surface_override_material(i, G.mat(mats[i]))
	_body(q, at, shape)


## Кусок перекрасили, а форма та же: заслон остаётся на месте. Иначе после каждой новой тропы всё, что под землёй, рисовалось бы, пока его
## не посчитают заново.
static func _hand(was: Dictionary, made: Dictionary) -> void:
	if made.mi == null or not was.get("shut", false) or was.form != made.form:
		return
	made.cover = was.cover
	made.shut = true
	was.cover = null


## Ждёт ли ещё кусок заслона.
static func _open(e: Array) -> bool:
	return is_instance_valid(e[0].mi) and (e[0].mi as MeshInstance3D).mesh == e[2] and not e[0].shut


## Сколько кусков ещё без заслона.
func bare() -> int:
	return _bare.filter(_open).size() + int(_shielding)


var _bare_next: Array = []  # ближние из ждущих: выбирают их сразу восемь, а не перебирают сотни кусков каждый кадр
var _bare_at := 0  # мс: когда смотреть снова, если показанных среди ждущих не нашлось


## Кому заслон нужнее: ближний закрывает больше всех. Кусок, который ещё не показан, ждёт: под его заслоном пропала бы прежняя земля.
func _next_bare() -> Array:
	while not _bare_next.is_empty():
		var e: Array = _bare_next.pop_front()
		if _open(e) and (e[0].mi as MeshInstance3D).visible:
			return e
	if Time.get_ticks_msec() < _bare_at:
		return []
	_bare = _bare.filter(_open)
	var eye := G.player.global_position if G.player else Vector3.ZERO
	var seen := _bare.filter(func(e: Array) -> bool: return (e[0].mi as MeshInstance3D).visible)
	if seen.is_empty():
		_bare_at = Time.get_ticks_msec() + 250
		return []
	var rows := seen.map(func(e: Array) -> Array: return [eye.distance_squared_to((e[1] as Vector3) + Vector3.ONE * CHUNK * 0.5), e])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_bare_next = rows.slice(0, 8).map(func(r: Array) -> Array: return r[1])
	return _bare_next.pop_front()


## Заслон куска считается, когда со срочным разошлись: проверок породы в нём тысячи, и вместе с сеткой они задержали бы саму
## землю. Пока его нет, рисуется чуть больше. Кусок за это время перестроили - ответ уже не нужен.
func _shield(e: Array) -> void:
	if e.is_empty():
		return
	_shielding = true
	var w := G.world
	G.job(func() -> void:
		var got := Cover.land(w, e[1], e[3])
		(func() -> void:
			_shielding = false
			if not _open(e):
				return
			e[0].shut = true
			if not (got[1] as PackedInt32Array).is_empty():
				var since := Laps.open()
				e[0].cover = Cover.hang(self, Cover.form(got), Transform3D(Basis.IDENTITY, e[1]))
				Laps.shut(&"сдача: заслон земли", since)
		).call_deferred(), false, e[1])


## Поставить землю под ноги: формы уже вылеплены, см. G.ripen.
func _body(q: Dictionary, at: Vector3, shapes: Array[ConcavePolygonShape3D]) -> void:
	if q.body == null:
		q.body = StaticBody3D.new()
		q.body.collision_layer = G.LAYER_TERRAIN
		q.body.collision_mask = 0
		q.body.position = at
		add_child(q.body)
	# Без узлов CollisionShape3D: войдя в мир, такой узел заставляет лепить форму заново.
	var b: StaticBody3D = q.body
	for o in b.get_shape_owners():
		b.remove_shape_owner(o)
	for s in shapes:
		b.shape_owner_add_shape(b.create_shape_owner(b), s)


func _lava_at(k: Vector3i) -> void:
	var level := -44.0
	if k.y != floori(level / CHUNK):
		var c: Dictionary = G.world.column((k.x + 0.5) * CHUNK, (k.z + 0.5) * CHUNK)
		level = c.lava
		if level < -900 or floori(level / CHUNK) != k.y:
			return
	if _lava.has(k) and is_instance_valid(_lava[k]):
		return
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(CHUNK, CHUNK)
	pm.subdivide_width = 11
	pm.subdivide_depth = 11
	mi.mesh = pm
	mi.material_override = G.mat("lava")
	mi.position = Vector3((k.x + 0.5) * CHUNK, level, (k.z + 0.5) * CHUNK)
	Shade.cast(mi, false)
	add_child(mi)
	_lava[k] = mi


# --- дальние плитки


var _tiles_at := Vector3i(99999, 0, 0)


func _tiles_around(p: Vector3) -> void:
	var here := Vector3i(floori(p.x / 64.0), far_range, floori(p.z / 64.0))
	if here == _tiles_at:
		return  # дальние плитки меняются вчетверо реже ближних кусков
	_tiles_at = here
	var need := {}
	for q: Array in [[64.0, 2 + far_range, 16], [256.0, 2 + far_range, 16]]:
		var s: float = q[0]
		var cx := floori(p.x / s)
		var cz := floori(p.z / s)
		for i in range(-q[1], q[1] + 1):
			for j in range(-q[1], q[1] + 1):
				need["%d,%d,%d" % [int(s), cx + i, cz + j]] = [s, cx + i, cz + j, q[2]]
	for k: String in _tiles.keys():
		if not need.has(k):
			_unpack(_pack_of(k))
			_tiles[k].queue_free()
			_tiles.erase(k)
	for k: String in need:
		if not _tiles.has(k) and not _tile_wait.has(k):
			_tile_wait[k] = true
			var q: Array = need[k]
			var w := G.world
			G.job(func() -> void:
				var a: Array = w.build_far(q[1] * q[0], q[2] * q[0], q[0], q[3])
				var wet := Water.far_mesh(a, q[0])
				var m := _mesh([[], [], [], [], a])
				_lock.lock()
				_tiles_got.append([k, q, m, wet, a])
				_lock.unlock(), false, Vector3((float(q[1]) + 0.5) * float(q[0]), 0, (float(q[2]) + 0.5) * float(q[0])))


func _tile_done(k: String, q: Array, m: ArrayMesh, wet: Array) -> void:
	_tile_wait.erase(k)
	if G.world == null or _tiles.has(k):
		return
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = Vector3(q[1] * q[0], 0, q[2] * q[0])
	mi.material_override = _mat_mid if q[0] < 100.0 else _mat_far
	Shade.cast(mi, false)
	mi.custom_aabb = m.get_aabb().grow(2.0)
	add_child(mi)
	_tiles[k] = mi
	G.water.far_tile(mi, wet, q[0])


# --- дальние плитки вчетвером

var _packs: Dictionary = {}  # [размер, x, z] -> {node, keys}: четыре соседние плитки одной сеткой, в ней те же треугольники и на тех же местах


static func _pack_of(k: String) -> Vector3i:
	return Vector3i(int(k.get_slice(",", 0)), floori(int(k.get_slice(",", 1)) / 2.0), floori(int(k.get_slice(",", 2)) / 2.0))


## Плитка в полтысячи треугольников не стоит своего вызова отрисовки. Когда встали все четыре, рабочий поток складывает их вместе.
func _pack(g: Vector3i) -> void:
	if _packs.has(g):
		return
	var keys: Array[String] = []
	var lands := []
	for i in 4:
		var k := "%d,%d,%d" % [g.x, g.y * 2 + i % 2, g.z * 2 + i / 2]
		if not _tiles.has(k) or not (_tiles[k] as Node).has_meta("land"):
			return
		keys.append(k)
		lands.append((_tiles[k] as Node).get_meta("land"))
	var q := {"node": null, "keys": keys}
	_packs[g] = q
	var side := float(g.x)
	G.job(func() -> void:
		var m := _four(lands, side)
		(func() -> void:
			if not is_same(_packs.get(g), q):
				return  # одна из четырёх уже ушла
			var n := MeshInstance3D.new()
			n.mesh = m
			n.position = Vector3(g.y * 2.0 * side, 0, g.z * 2.0 * side)
			n.material_override = _mat_mid if side < 100.0 else _mat_far
			Shade.cast(n, false)
			n.custom_aabb = m.get_aabb().grow(2.0)
			n.visible = false
			add_child(n)
			q.node = n
			_show_pack(q)).call_deferred(), false, Vector3((g.y + 0.5) * 2.0 * side, 0, (g.z + 0.5) * 2.0 * side))


static func _four(lands: Array, side: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var out := [v, PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedInt32Array(), PackedVector2Array(), PackedByteArray(), [], PackedInt32Array()]
	var idx := PackedInt32Array()
	for i in 4:
		var a: Array = lands[i]
		if a.is_empty():
			continue
		var from := v.size()
		var by := Vector3(i % 2, 0, i / 2) * side
		for p: Vector3 in a[0]:
			v.append(p + by)
		for k: int in [1, 2, 3, 5, 6]:
			out[k].append_array(a[k])
		for e: int in a[8]:
			idx.append(e + from)
	out[0] = v
	out[4] = idx
	out[8] = idx
	return _mesh([[], [], [], [], out])


## Вчетвером рисуются, только когда видны все: спрятанную под подробной землёй общая сетка вытащила бы обратно. Плитки при этом прячутся
## слоем, а не целиком: на них висит вода.
func _show_pack(q: Dictionary) -> void:
	if q.node == null:
		return
	var whole: bool = (q.keys as Array).all(func(k: String) -> bool: return _tiles.has(k) and (_tiles[k] as Node3D).visible)
	var n: MeshInstance3D = q.node
	if n.visible == whole:
		return
	n.visible = whole
	for k: String in q.keys:
		if _tiles.has(k):
			(_tiles[k] as MeshInstance3D).layers = 0 if whole else 1


func _unpack(g: Vector3i) -> void:
	var q: Dictionary = _packs.get(g, {})
	if q.is_empty():
		return
	_packs.erase(g)
	if q.node == null:
		return
	(q.node as Node3D).visible = false
	(q.node as Node).queue_free()
	for k: String in q.keys:
		if _tiles.has(k):
			(_tiles[k] as MeshInstance3D).layers = 1


## Всё, чем нарисована даль: замерам.
func far_nodes() -> Array:
	return _tiles.values() + _packs.values().map(func(q: Dictionary) -> Node: return q.node).filter(func(n: Variant) -> bool: return n != null)


func _update_rects() -> void:
	if _center.x == 99999:
		return
	# Подробная область без недогруженных краёв: под ней дальние плитки прячутся.
	var lo := Vector2i(_center.x - radius, _center.z - radius)
	var hi := Vector2i(_center.x + radius, _center.z + radius)
	# Отрезаем по одной стороне - ту, где пустот больше: иначе из-за одной недогруженной полосы отступали бы сразу три.
	while lo.x <= hi.x and lo.y <= hi.y:
		var bad := [0, 0, 0, 0]
		var inner := false
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				if not _col_ready(Vector2i(x, z)):
					inner = true
					bad[0] += int(x == lo.x)
					bad[1] += int(x == hi.x)
					bad[2] += int(z == lo.y)
					bad[3] += int(z == hi.y)
		if not inner:
			break
		var most: int = bad.max()
		var side := bad.find(most)
		if most == 0:  # пустота в середине: сжимаемся к игроку
			side = 0 if _center.x - lo.x > hi.x - _center.x else 1
		match side:
			0: lo.x += 1
			1: hi.x -= 1
			2: lo.y += 1
			3: hi.y -= 1
	var r := Vector4(lo.x * CHUNK, lo.y * CHUNK, (hi.x + 1) * CHUNK, (hi.y + 1) * CHUNK)
	if r != _near_rect:
		_near_rect = r
		_mat_mid.set_shader_parameter("hole", r)
		G.water.set_hole("near", r)
	var p := Vector3(_center) * CHUNK
	var cx := floori(p.x / 64.0)
	var cz := floori(p.z / 64.0)
	var n := 2 + far_range
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			if not _tiles.has("64,%d,%d" % [cx + i, cz + j]):
				return
	_mid_rect = Vector4((cx - n) * 64.0 + 2.0, (cz - n) * 64.0 + 2.0, (cx + n + 1) * 64.0 - 2.0, (cz + n + 1) * 64.0 - 2.0)
	_mat_far.set_shader_parameter("hole", _mid_rect)
	G.water.set_hole("mid", _mid_rect)
	cx = floori(p.x / 256.0)
	cz = floori(p.z / 256.0)
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			if not _tiles.has("256,%d,%d" % [cx + i, cz + j]):
				return
	G.water.set_hole("far", Vector4((cx - n) * 256.0, (cz - n) * 256.0, (cx + n + 1) * 256.0, (cz + n + 1) * 256.0))


## Дальние плитки внутри подробной области не нужны, а глубоко под землёй не нужны вовсе. Но пещера в обрыве
## выходит наружу: пока вокруг есть земля ниже нас, даль в устье видна.
func _show_tiles() -> void:
	var under := false
	if G.player:
		var p := G.player.global_position
		under = p.y < G.world.height(p.x, p.z) - 6.0
		for i in 16:
			var q := G.flat(p) + Vector2.from_angle(i * TAU / 8.0) * (18.0 if i < 8 else 38.0)
			under = under and p.y < G.world.height(q.x, q.y) - 3.0
	horizon.visible = not under
	for k: String in _tiles:
		var mi: MeshInstance3D = _tiles[k]
		var s := float(k.get_slice(",", 0))
		var r := _near_rect if s < 100.0 else _mid_rect
		var x := mi.position.x
		var z := mi.position.z
		mi.visible = not under and (s < 100.0 or not (x > r.x + 6.0 and z > r.y + 6.0 and x + s < r.z - 6.0 and z + s < r.w - 6.0))
	for g: Vector3i in _packs:
		_show_pack(_packs[g])


func _col_ready(c: Vector2i) -> bool:
	var r: Array = _column(c)
	for y in range(r[0], r[1] + 1):
		if not _chunks.has(Vector3i(c.x, y, c.y)):
			return false
	return true


# --- копка и насыпь


func dig(p: Vector3, r: float, hard: float, squash := 1.0) -> Dictionary:
	var ores := Ores.around(G.world, p, r + 0.35)
	var d: Dictionary = G.world.dig(p, r, hard, squash)
	if not (d.chunks as Array).is_empty():
		# Кусок, вокруг которого не осталось породы, вываливается.
		for q in ores:
			if G.world.density(q.p) < -float(q.s) * 0.3:
				Ores.drop(q, G.player.eye() if G.player else p)
		refresh(d)
		G.build.ground_changed(p, r + 1.5)
		G.water.flood(p, r + 1.0)
		G.flora.ground_changed(p, r)
		G.loose.undercut(p, r + 0.6)
		if G.folk:
			G.folk.graves.ground_changed(p, r)
		if G.treasure:
			G.treasure.ground_changed(p, r)
	return d


var _after: Array[Callable] = []  # что осталось сделать после обвала: по одному делу за кадр
var _deeds: Dictionary = {}  # номер обвала -> кого позвать, когда землю вынут
var _deed := 0


## Отложить на следующие кадры, по одному делу в каждом.
func soon(fn: Callable) -> void:
	_after.append(fn)


## То же, что dig, но для обвала: ждать его в этом кадре некому. Куски руды кругом (это тысячи клеток), саму выемку и воду считает рабочий
## поток, а остальные узнают о новой земле по очереди. done получает, что вынуто.
func dig_soon(p: Vector3, r: float, hard: float, done: Callable) -> void:
	_deed += 1
	var no := _deed
	_deeds[no] = done
	var w := G.world
	var me := get_instance_id()
	Mill.add(func() -> void:
		var ores := Ores.around(w, p, r + 0.35)
		var d: Dictionary = w.dig(p, r, hard, 1.0)
		var loose: Array[Dictionary] = []
		var wet := []
		if not (d.chunks as Array).is_empty():
			for q in ores:
				if w.density(q.p) < -float(q.s) * 0.3:
					loose.append(q)
			wet = w.flood(p.x, p.z, r + 1.0)
			Ores.ready(loose)
		(func() -> void:
			var t: Variant = instance_from_id(me)
			if t != null and G.world == w:
				var since := Laps.open()
				(t as Terrain)._dug(no, p, r, d, loose, wet)
				Laps.shut(&"сдача: выемка обвала", since)).call_deferred(), Mill.RUSH, p, false)


func _dug(no: int, p: Vector3, r: float, d: Dictionary, ores: Array[Dictionary], wet: Array) -> void:
	var done: Callable = _deeds[no]
	_deeds.erase(no)
	if not (d.chunks as Array).is_empty():
		refresh(d)
		for q in ores:
			soon(func() -> void: Ores.drop(q, G.player.eye() if G.player else p))
		soon(func() -> void:
			G.build.ground_changed(p, r + 1.5)
			G.loose.undercut(p, r + 0.6))
		soon(func() -> void: G.water.wash(wet, p))
		soon(func() -> void: G.flora.ground_changed(p, r))
		soon(func() -> void:
			if G.folk:
				G.folk.graves.ground_changed(p, r)
			if G.treasure:
				G.treasure.ground_changed(p, r))
	if done.is_valid():
		done.call(d)


## Неглубокая ямка с голым дном, вокруг неё трава цела. См. Flora._dent.
func dent(p: Vector3, r: float, deep: float) -> void:
	var d: Dictionary = G.world.dent(p, r, deep)
	if not (d.chunks as Array).is_empty():
		refresh(d)
		G.build.ground_changed(p, r + 0.5)


func pour(p: Vector3, volume: float, m: int) -> void:
	var d: Dictionary = G.world.pour(p, volume, m)
	refresh(d)
	G.build.ground_changed(p, 2.5)


func pack(p: Vector3, r: float) -> void:
	refresh(G.world.pack(p, r))


func paint(p: Vector3, r: float, m: int) -> void:
	refresh(G.world.paint(p, r, m))


func normal(p: Vector3) -> Vector3:
	var e := 0.35
	return Vector3(G.world.density(p - Vector3(e, 0, 0)) - G.world.density(p + Vector3(e, 0, 0)), G.world.density(p - Vector3(0, e, 0)) - G.world.density(p + Vector3(0, e, 0)), G.world.density(p - Vector3(0, 0, e)) - G.world.density(p + Vector3(0, 0, e))).normalized()
