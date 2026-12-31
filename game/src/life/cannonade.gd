class_name Cannonade
extends RefCounted
## Обстрел издали. Пока ядро летит, проверяем не весь город, а только дома на его пути: их находят один раз, при выстреле. Рядом с игроком дом
## ломается по бревну, а дальше - готовыми моделями: та же изба без окон, потом без крыши, потом остатки стен (Ruins), и подплыв,
## увидишь на этом месте настоящую развалину. Избы деревни, сложенные из деталей, вдали теряют их понемногу за кадр, без расчёта обвала.
## Здесь же люди под огнём: бегут прочь от берега, а кончится - возвращаются. Ничего не летит и никто не бежит - ничего и не считаем.

const NEAR := 46.0  # ближе к игроку дом ломается по-настоящему
const TOUGH: Array = [[1, 2, 4], [1, 3, 6]]  # с какого попадания дом теряет окна, крышу, стены: дерево и камень
const LULL := 45000  # мс без попаданий: обстрел кончился, а пушки между залпами заряжают с полминуты
const AWAY := 62.0  # на столько отбегают от места, куда бьют
const RUN := 4.9
const SHED := 5  # деталей избы за кадр
const WAKE := 2  # людей за кадр поднимаем на бег
const PUFFS := 112  # клубов сразу: залп большого судна и дым над пожарищем
const REEK := 80.0  # с: столько над развалиной стоит дым
const CELL := 8.0

var under: Dictionary = {}  # деревня -> {v, until, at, from, n, down, dead, line - кого ещё поднять, bell}
var _turn: Array = []  # дома-модели, которым пора стать развалиной: [город, номер, стадия]
var _want: Array[String] = []  # какие развалины лепить
var _shed: Array = []  # детали изб на снос: [деревня, номер детали, участок]
var _marked: Dictionary = {}  # номера этих деталей
var _plots: Dictionary = {}  # изба под огнём -> сколько попаданий
var _dirty: Dictionary = {}  # город -> когда перерисовать
var _said := 0
var wreck := Wreckage.new()

# --- ядро в полёте

static var _crowd: Dictionary = {}  # клетка земли -> кто в ней: одна на все ядра
static var _crowd_at := -1


## Дома-модели на пути ядра, ближние первыми: [город, номер, место, обратно, коробка, откуда, докуда по дороге].
func track(from: Vector3, vel: Vector3) -> Array:
	var out := []
	var dir := G.flat(vel)
	if dir.length() < 1.0:
		return out
	dir = dir.normalized()
	var o := G.flat(from)
	for id: String in G.folk.quarter.towns:
		var t: Quarter.Town = G.folk.quarter.towns[id]
		if t.box.size == Vector3.ZERO or not _crosses(t.box, o, dir):
			continue
		var lots: Array = t.v.get("lots", [])
		for i in lots.size():
			var l: Array = lots[i]
			var x := float(l[0]) - o.x
			var z := float(l[2]) - o.y
			var on := x * dir.x + z * dir.y
			if on < -9.0 or on > 480.0 or absf(x * dir.y - z * dir.x) > 9.0 or int(l[6]) != 1:
				continue
			var s := Quarter.size_of(Ruins.plain(l[4]))
			var r := s.length() * 0.5
			if absf(x * dir.y - z * dir.x) > r:
				continue
			var f := Quarter.xf(l)
			var tall := Quarter.tall_of(Ruins.plain(l[4])) * float([1.0, 1.0, 0.7, 0.35][clampi(Ruins.stage(l[4]), 0, 3)])
			out.append([t, i, f, f.affine_inverse(), AABB(Vector3(-s.x * 0.5, -1.0, -s.y * 0.5), Vector3(s.x, tall + 1.0, s.y)), on - r, on + r])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[5] < b[5])
	return out


static func _crosses(box: AABB, o: Vector2, dir: Vector2) -> bool:
	var a := box.position
	var b := box.end
	var from := Vector3(o.x, 0, o.y)
	return AABB(Vector3(a.x - 3.0, -1.0, a.z - 3.0), Vector3(b.x - a.x + 6.0, 2.0, b.z - a.z + 6.0)).intersects_segment(from, from + Vector3(dir.x, 0, dir.y) * 480.0) != null


## До первого дома-модели на луче, в метрах; нет такого - бесконечность.
func first(a: Vector3, b: Vector3) -> float:
	var best := INF
	for e in track(a, b - a):
		var t: Quarter.Town = e[0]
		if e[5] > best or t.real.has(e[1]) and t.real[e[1]].done:
			continue
		var p: Variant = (e[4] as AABB).intersects_segment((e[3] as Transform3D) * a, (e[3] as Transform3D) * b)
		if p != null:
			best = minf(best, (p as Vector3).distance_to((e[3] as Transform3D) * a))
	return best


## Шаг ядра от a до b. true - попало, и всё, что надо, уже сделано.
func step(s: Shot, a: Vector3, b: Vector3) -> bool:
	if s.track.is_empty() and s.start == Vector3.INF:
		s.start = a
		s.track = track(a, s.vel)
	var gone := G.flat(b - s.start).length()
	while not s.track.is_empty() and float(s.track[0][6]) < gone - 3.0:
		s.track.pop_front()
	for e: Array in s.track:
		if float(e[5]) > gone + 1.0:
			break
		var t: Quarter.Town = e[0]
		var l: Array = t.v.lots[e[1]]
		if int(l[6]) != 1 or t.real.has(e[1]) and t.real[e[1]].done:
			continue  # этот уже из деталей: в него упрётся луч
		var p: Variant = (e[4] as AABB).intersects_segment((e[3] as Transform3D) * a, (e[3] as Transform3D) * b)
		if p == null:
			continue
		if t.real.has(e[1]):
			return false  # как раз раскладывают на детали: пусть летит дальше, до них
		batter(t, e[1], (e[2] as Transform3D) * (p as Vector3), s)
		return true
	# Изба или порт из деталей, а участок спит: тел у него нет, и луч прошёл бы насквозь.
	var r: Dictionary = G.build._regions.get(Build.region_of(b), {})
	if not r.is_empty() and not r.live:
		for id in G.build.structure.near(b, 1.5):
			var q: Build.Piece = G.build.parts.get(id)
			if q == null:
				continue
			var back := q.xf.affine_inverse()
			var h: Variant = AABB(q.size * -0.5, q.size).grow(0.05).intersects_segment(back * a, back * b)
			if h != null:
				crack(q, q.xf * (h as Vector3), s)
				return true
	return false


## Кто стоит у этого отрезка. Людей и зверей раскладываем по клеткам шесть раз в секунду, одним разом на все ядра.
static func crowd(a: Vector3, b: Vector3) -> Array:
	var now := Engine.get_physics_frames()
	if _crowd_at < 0 or now - _crowd_at > 10 or now < _crowd_at:
		_crowd_at = now
		_crowd.clear()
		for q in G.fauna.list:
			if is_instance_valid(q) and not q.dead and q.is_inside_tree():
				var p := q.global_position
				(_crowd.get_or_add(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), []) as Array).append(q)
	var out := []
	for x in range(floori((minf(a.x, b.x) - 2.0) / CELL), floori((maxf(a.x, b.x) + 2.0) / CELL) + 1):
		for z in range(floori((minf(a.z, b.z) - 2.0) / CELL), floori((maxf(a.z, b.z) + 2.0) / CELL) + 1):
			out.append_array(_crowd.get(Vector2i(x, z), []))
	return out


# --- попало


## В дом, который отсюда - модель.
func batter(t: Quarter.Town, i: int, at: Vector3, s: Shot) -> void:
	var v := t.v
	var l: Array = v.lots[i]
	var all: Dictionary = v.get_or_add("shelled", {})
	var had: Array = all.get(str(i), [0, -1])
	var was := Ruins.stage(l[4])
	was = 0 if was == Ruins.SITE else was
	if was < int(had[1]) and not _turn.any(func(e: Array) -> bool: return e[0] == t and e[1] == i):
		had = [0, was]  # с прошлого обстрела его поставили заново
	had[0] = int(had[0]) + 1
	var need: Array = TOUGH[int((l[4] as String)[0] in ["s", "p"])]
	var to := -1
	for k in 3:
		if int(had[0]) >= int(need[k]):
			to = k + 1
	all[str(i)] = [had[0], maxi(int(had[1]), to)]
	if to > maxi(was, int(had[1])):
		_turn = _turn.filter(func(e: Array) -> bool: return e[0] != t or e[1] != i)
		_turn.append([t, i, to])
	# Следующую развалину лепим заранее: пока её нет, дом стоит прежним.
	for k in [to, to + 1]:
		var key := Ruins.with(l[4], clampi(k, 1, 3) + Ruins.BLAST)
		if not Quarter.cooked(key) and not key in _want:
			_want.append(key)
	_boom(at, 2.4)
	alarm(v, at, s)


## В постройку из деталей. Рядом - по-настоящему, а вдали детали снимаем понемногу и без обвала.
func crack(p: Build.Piece, at: Vector3, s: Shot) -> void:
	_boom(at, 2.0)
	if p.folk <= 0:
		G.build.blast(at, 1.5, 320.0)
		return
	var v := whose(at, 120.0)
	if v.is_empty():
		G.build.blast(at, 1.5, 320.0)
		return
	alarm(v, at, s)
	var i := Trial._plot(v, at)
	var n := 0
	for id in G.build.structure.near(at, 1.7):
		n += int(_doom(v, id, i))
		if n >= 9:
			break
	if i < 0:
		# Причал, склад, стена: занимается то, что из дерева, но не от каждого ядра.
		if p.stuff == "wood" and G.rng.randf() < 0.3:
			wreck.kindle(Transform3D(Basis.IDENTITY, at - Vector3(0, 0.6, 0)), Vector2(3.0, 3.0), 1.4, 0.5)
			_embers.append([at, REEK * 0.6])
		return
	var key := "%s %d" % [v.id, i]
	_plots[key] = int(_plots.get(key, 0)) + 1
	if not int(_plots[key]) in [3, 6]:
		return
	# Третье ядро роняет крышу, шестое - стены до половины.
	var o := G.vec(v.plots[i])
	var ids := Fate._rest_of(o, v.done[i])
	var tall := 1.0
	for id: int in ids:
		tall = maxf(tall, (G.build.parts[id] as Build.Piece).xf.origin.y - o.y)
	ids.sort_custom(func(x: int, y: int) -> bool: return (G.build.parts[x] as Build.Piece).xf.origin.y > (G.build.parts[y] as Build.Piece).xf.origin.y)
	for id: int in ids:
		var q: Build.Piece = G.build.parts[id]
		if q.xf.origin.y - o.y > tall * (0.62 if int(_plots[key]) == 3 else 0.3) or Fate.ROOF.has(q.item):
			_doom(v, id, i)
	wreck.kindle(Transform3D(Basis.IDENTITY, o), Vector2(6, 6), tall * 0.7)
	_fallen(v, at)


## Чья это земля. Деревня просыпается, когда игрок в сотне метров от неё, а ядро долетает втрое дальше: ищем и среди спящих.
static func whose(at: Vector3, r: float) -> Dictionary:
	var best := {}
	var bd := r
	for v in G.folk.around(at, 1, true):
		var d := G.flat(v.p).distance_to(G.flat(at))
		if d < bd:
			bd = d
			best = v
	return best


func _doom(v: Dictionary, id: int, i: int) -> bool:
	var q: Build.Piece = G.build.parts.get(id)
	if q == null or q.folk <= 0 or q.v != null or _marked.has(id) or q.item in ["chest", "barrel"] or q.item in ["block", "ashlar"] and q.size.x > 3.0 and q.size.z > 3.0:
		return false  # основание остаётся
	_marked[id] = true
	_shed.append([v, id, i])
	return true


## Рядом с игроком: дом из деталей, луч попал в него, а до игрока далековато, чтобы считать обвал.
func far_off(at: Vector3) -> bool:
	return G.player.global_position.distance_to(at) > NEAR


func _fallen(v: Dictionary, at: Vector3) -> void:
	_boom(at, 4.0)
	_embers.append([at, REEK])
	if _embers.size() > 24:
		_embers.pop_front()
	G.snd.at("collapse", at, 6.0)
	var u: Dictionary = under.get(v.id, {})
	if u.is_empty():
		return
	u.down = int(u.down) + 1
	if u.mine:
		v.rep = maxi(int(v.rep) - 4, -100)
	if G.rng.randf() < 0.35 and int(u.dead) < maxi(1, int(v.pop) / 6):
		u.dead = int(u.dead) + Kin.lose(v, 1, War.FEW, "raid")


# --- люди под огнём


func alarm(v: Dictionary, at: Vector3, s: Shot) -> void:
	if v.has("empty"):
		return
	var now := Time.get_ticks_msec()
	var u: Dictionary = under.get(v.id, {})
	if u.is_empty():
		u = {"v": v, "until": 0, "at": at, "from": s.start if s.start != Vector3.INF else at + Vector3(0, 0, 60), "n": 0, "down": 0, "dead": 0, "line": [], "bell": 0, "mine": false, "roll": 0}
		under[v.id] = u
		G.say(Lang.t("%s: по домам бьют из пушек! Люди бегут прочь") % v.name, "bad")
	u.until = now + LULL
	u.at = at
	u.n = int(u.n) + 1
	if s.start != Vector3.INF:
		u.from = s.start
	if s.mine and not u.mine:
		u.mine = true
		v.wanted = G.sky.time
		G.folk.gossip.bad(v, "wreck", 30, false, {"at": at, "hard": true, "proof": 1.0, "afar": true})
	if now - int(u.roll) > 1500:
		u.roll = now  # новых ставим в очередь не на каждое ядро
		u.line = G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and _runs(q, v))
		G.folk.throng.scatter(v, u.from, LULL)
	if G.player.global_position.distance_to(at) < 130.0:
		for q: Variant in crowd(at, at):
			var o := q as Person
			if o and not o.dead and o.global_position.distance_to(at) < 2.4:
				o.hurt(lerpf(70.0, 15.0, o.global_position.distance_to(at) / 2.4), at, null)
				if o.dead and s.mine and o.brain == null:
					G.folk.gossip.bad(v, "kill", 25, false, {"at": at, "hard": true, "proof": 1.0})


## Кого обстрел гонит с места: своих людей деревни, но не отряд игрока, не связанных и не тех, кого уже ведёт другое дело.
static func _runs(q: Person, v: Dictionary) -> bool:
	return is_same(q.village, v) and not q.dead and not q.tied and q.alarm.is_empty() and q.is_inside_tree() and (q.brain == null or q.brain is Throng.Stroll) and q.boarding == null and not q._afloat


func _rouse(q: Person, u: Dictionary) -> void:
	if q.brain is Throng.Stroll:
		return  # прохожего ведёт толпа, см. Throng.scatter
	if q.state in ["sleep", "sit"] or q._lying:
		q._get_up()
	q._drop_steps()
	q.state = "idle"
	q._on = false
	q._left = 0.0
	q._load.visible = false
	var to := _refuge(q, u)
	q._goal = to
	q.alarm = {"id": 0, "do": "shell", "v": u.v.id, "tool": "", "task": "", "cry": G.rng.randf_range(0.0, 4.0), "to": to, "t": 0.0, "arms": q.seed_v % 3 == 0}


## Куда бежать: прочь от пушек и от места, куда бьют, но не в воду.
static func _refuge(q: Person, u: Dictionary) -> Vector3:
	var p := q.global_position
	var off := ((p - (u.from as Vector3)) * Vector3(1, 0, 1)).normalized() + ((p - (u.at as Vector3)) * Vector3(1, 0, 1)).normalized() * 0.6
	if off.length() < 0.1:
		off = Vector3(1, 0, 0)
	off = off.normalized()
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		var d := off.rotated(Vector3.UP, turn + G.rng.randf_range(-0.2, 0.2))
		var to := p + d * (AWAY * G.rng.randf_range(0.6, 1.0))
		if G.world.water_level(to.x, to.z) < -900.0 and G.world.water_level(p.x + d.x * 20.0, p.z + d.z * 20.0) < -900.0:
			to.y = G.world.top(to.x, to.z)
			return to
	return p


## Куда бежит человек: [направление, скорость]. Зовёт Defend.drive.
func flee(q: Person, dt: float) -> Array:
	var a := q.alarm
	var u: Dictionary = under.get(a.v, {})
	if u.is_empty():
		G.folk.defend.let_go(q)
		return [Vector3.ZERO, 0.0]
	a.t = float(a.t) + dt
	a.cry = float(a.cry) - dt
	if a.cry < 0.0:
		a.cry = G.rng.randf_range(4.0, 9.0)
		var ms := Time.get_ticks_msec()
		if ms > _said and q.global_position.distance_squared_to(G.player.global_position) < 3600.0:
			_said = ms + 500  # кричат, но не хором: за раз слышно двоих
			G.snd.say(q, "hurt", 4.0)
	var v := ((a.to as Vector3) - q.global_position) * Vector3(1, 0, 1)
	a.step = float(a.get("step", 0.0)) + dt
	if float(a.step) > 1.6:
		# Упёрся в дом или забор: берёт в сторону.
		if q.global_position.distance_to(a.get("was", Vector3.INF)) < 1.2 and v.length() > 3.0:
			a.to = q.global_position + v.normalized().rotated(Vector3.UP, 1.3 if q.seed_v % 2 else -1.3) * 16.0
		a.was = q.global_position
		a.step = 0.0
	if v.length() < 1.6 or float(a.t) > 26.0:
		# Отбежал: стоит, пригнувшись, и смотрит на город.
		q.state = "idle"
		var f := ((u.at as Vector3) - q.global_position) * Vector3(1, 0, 1)
		q._yaw = lerp_angle(q._yaw, atan2(-f.x, -f.z), 1.0 - exp(-dt * 5.0))
		return [Vector3.ZERO, 0.0]
	q.state = "walk"
	if a.arms:
		q._wave = 0.3  # бежит, вскинув руки
	return [v, RUN + 0.5 * sin(float(q.seed_v % 7))]


func _over(u: Dictionary) -> void:
	var v: Dictionary = u.v
	under.erase(v.id)
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and (q as Person).alarm.get("do", "") == "shell" and (q as Person).alarm.v == v.id:
			G.folk.defend.let_go(q)
	for key: String in _plots.keys():
		if key.begins_with(str(v.id) + " "):
			_plots.erase(key)
	if int(u.down) > 0:
		G.say(Lang.t("%s: обстрел кончился. Разрушено домов: %d, погибло: %d. Люди возвращаются") % [v.name, u.down, u.dead], "bad")
		var lots: Array = v.get("lots", [])
		if lots.size() > 4 and Ruins.alive(v) < lots.size() / 3 and not v.has("ebb"):
			Fate.wane(v, "ruin")


# --- каждый кадр


func tick(dt: float) -> void:
	wreck.tick(dt)
	if under.is_empty() and _shed.is_empty() and _turn.is_empty() and _clouds.is_empty() and _embers.is_empty():
		return
	_puff_t -= dt
	if _puff_t < 0.0 and not _embers.is_empty():
		# Над развалинами тянет дымом: клуб за раз, у каждой по очереди.
		_puff_t = maxf(0.16, 1.3 / _embers.size())
		_ember = (_ember + 1) % _embers.size()
		var e: Array = _embers[_ember]
		e[1] = float(e[1]) - _puff_t * _embers.size()
		if float(e[1]) < 0.0:
			_embers.remove_at(_ember)
		elif _clouds.size() < PUFFS - 40:
			var k := _afar(e[0])
			puff((e[0] as Vector3) + Vector3(G.rng.randf_range(-1.5, 1.5), 1.0, G.rng.randf_range(-1.5, 1.5)), lerpf(1.5, 3.4, k), Color("6b655e").lerp(Color("57514b"), k), lerpf(7.0, 17.0, k), G.rng.randf_range(4.0, 6.0) * lerpf(1.0, 2.1, k))
	var now := Time.get_ticks_msec()
	for id: String in under.keys():
		var u: Dictionary = under[id]
		if now > int(u.until):
			_over(u)
			continue
		for k in WAKE:
			if (u.line as Array).is_empty():
				break
			var q: Variant = (u.line as Array).pop_back()
			if is_instance_valid(q) and _runs(q, u.v):
				_rouse(q, u)
		if now > int(u.bell) and now < int(u.until) - LULL + 9000:
			u.bell = now + 1150
			G.snd.at("anvil1", (u.v.fire as Vector3) + Vector3(0, 6, 0), 7.0, -0.42)  # набат
	if not _want.is_empty():
		if Quarter.cook(_want[0]):
			_want.pop_front()
	for e: Array in _turn.duplicate():
		var t: Quarter.Town = e[0]
		var l: Array = t.v.lots[e[1]]
		var key := Ruins.with(l[4], int(e[2]) + Ruins.BLAST)
		if int(l[6]) != 1 or t.real.has(e[1]) or Ruins.stage(l[4]) == int(e[2]):
			_turn.erase(e)
		elif Quarter.cooked(key):
			_turn.erase(e)
			l[4] = key
			_dirty[t] = mini(int(_dirty.get(t, now + 350)), now + 350)
			var f := Quarter.xf(l)
			wreck.kindle(f, Quarter.size_of(Ruins.plain(l[4])), Quarter.tall_of(Ruins.plain(l[4])) * float([0.9, 0.7, 0.4][int(e[2]) - 1]), 0.5 if int(e[2]) == 1 else 1.0)
			if int(e[2]) >= 2:
				_fallen(t.v, f.origin + Vector3(0, 2.0, 0))
			break
	for t: Quarter.Town in _dirty.keys():
		if now > int(_dirty[t]):
			_dirty.erase(t)
			Quarter._upset(t)
	if not _shed.is_empty():
		G.build.lifting = true
		for k in mini(SHED, _shed.size()):
			var e: Array = _shed.pop_front()
			var p: Build.Piece = G.build.parts.get(int(e[1]))
			_marked.erase(int(e[1]))
			if p == null:
				continue
			if int(e[2]) >= 0:
				Fate._shed_piece(e[0], e, {})
			else:
				Outcry.lose(e[0], [p.item, p.xf, p.size, p.data.duplicate(true)], false, false)
				G.build.remove(p.id)
		G.build.lifting = false
	_drift(dt)


# --- дым вдали


var _embers: Array = []  # [где, сколько ещё дымит]
var _ember := 0
var _puff_t := 0.0
var _clouds: Array = []  # {at, r, t, life, rise}
var _smoke: MultiMeshInstance3D = null


## Клуб пыли или дыма: рядом - частицами, вдали - одним множеством на все клубы.
func _boom(at: Vector3, r: float) -> void:
	G.snd.at("crack", at, 4.0)
	if G.player.global_position.distance_to(at) < 55.0:
		Fx.dust(at, r)
		return
	puff(at, r * 1.5, Color("b9a68a"))


## Издали ли на это смотрят: 0 - рядом, 1 - за сотню метров.
func _afar(at: Vector3) -> float:
	return smoothstep(30.0, 130.0, G.player.global_position.distance_to(at))


## Выстрел: вспышка у дула и клуб порохового дыма, что виден и над бортом. Рядом он скоро редеет, чтобы целиться следующим, а издали залп
## узнают по дыму: клубы там больше, стоят дольше, и ветер сносит их целой грядой.
func muzzle(at: Vector3, dir: Vector3) -> void:
	var k := _afar(at)
	var long := lerpf(1.0, 3.0, k)
	puff(at + dir * 0.5, lerpf(0.8, 1.7, k), Color(1.0, 0.72, 0.30), 0.2, lerpf(0.16, 0.26, k))
	puff(at + dir * 1.8, lerpf(1.5, 3.8, k), Color("e4e0d8").lerp(Color("e0dacf"), k), lerpf(1.8, 4.0, k), G.rng.randf_range(2.6, 3.6) * long, dir * lerpf(1.2, 7.0, k))
	puff(at + dir * 3.0 + Vector3(0, 0.3, 0), lerpf(1.1, 3.0, k), Color("d6d2ca").lerp(Color("cdc6ba"), k), lerpf(1.4, 2.8, k), G.rng.randf_range(2.2, 3.2) * long, dir * lerpf(2.0, 12.0, k))


## push - на сколько клуб выносит вперёд, пока он не встанет в воздухе.
func puff(at: Vector3, r: float, c: Color, rise := 2.2, life := 0.0, push := Vector3.ZERO) -> void:
	if _clouds.size() >= PUFFS:
		_clouds.pop_front()
	_clouds.append({"at": at, "r": r, "t": 0.0, "life": life if life > 0.0 else G.rng.randf_range(2.4, 3.6) * (1.0 if rise < 3.0 else 1.7), "c": c, "rise": rise, "push": push, "turn": G.rng.randf() * TAU})


func _drift(dt: float) -> void:
	if _clouds.is_empty():
		if _smoke:
			_smoke.queue_free()
			_smoke = null
		return
	if _smoke == null or not is_instance_valid(_smoke):
		_smoke = G.many()
		_smoke.material_override = Fx.puff(Color.WHITE)
		Shade.cast(_smoke, false)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var m := QuadMesh.new()
		m.size = Vector2.ONE
		mm.mesh = m
		mm.instance_count = PUFFS
		_smoke.multimesh = mm
		_smoke.custom_aabb = AABB(Vector3(-600, -60, -600), Vector3(1200, 200, 1200))
		G.game.add_child(_smoke)
	var mm := _smoke.multimesh
	for c: Dictionary in _clouds.duplicate():
		c.t = float(c.t) + dt
		if c.t > c.life:
			_clouds.erase(c)
	mm.visible_instance_count = _clouds.size()
	_smoke.global_position = _clouds[0].at if not _clouds.is_empty() else Vector3.ZERO
	var blow := Vehicle.wind_dir() * (0.3 + G.sky.wind * 1.8)  # м/с: сносит по ветру
	for i in _clouds.size():
		var c: Dictionary = _clouds[i]
		var k: float = c.t / c.life
		var r: float = float(c.r) * (0.55 + 1.5 * sqrt(k))
		var at: Vector3 = (c.at as Vector3) + Vector3(0, float(c.rise) * k, 0) + blow * float(c.t) + (c.push as Vector3) * (1.0 - exp(-1.8 * float(c.t)))
		var eye := G.player.camera.global_position.distance_to(at)
		if eye < r * 2.0 + 2.0:
			r = 0.001  # вплотную к глазам клуб закрыл бы весь экран
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.BACK, c.turn).scaled(Vector3.ONE * r * 2.0), at - _smoke.global_position))
		mm.set_instance_color(i, Color(c.c, minf(1.0, (1.0 - k) * 1.5) * 0.85))


func clear() -> void:
	under.clear()
	_turn.clear()
	_want.clear()
	_shed.clear()
	_marked.clear()
	_plots.clear()
	_dirty.clear()
	_clouds.clear()
	_embers.clear()
	_crowd.clear()
	_crowd_at = -1
	wreck.clear()
	if _smoke and is_instance_valid(_smoke):
		_smoke.queue_free()
	_smoke = null
