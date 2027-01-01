extends RefCounted
## Ход одной командой, один расчёт без людей и судов: мир настоящий, а игры нет. Буквы: r - вниз и вверх по реке до конца, w - в море на
## восемь сторон, l - до земли, a - вдоль берега, p - до порта и до поселения, q - приказ из странного места, k - мимо валунов в русле, i - ещё и карты ходов в
## /tmp/course. Судно с осадкой 2 м и шлюпка, миры - сид из строки и ещё 11 и 23.

const CRAFT: Array = [["судно", 2.2, 4.0], ["шлюпка", 0.5, 1.5]]  # имя, сколько воды нужно, сколько места в стороны

var T: Node
var sid := 0
var slow := 0.0  # самый долгий ответ, мс
var slow_at := ""
var sum := 0.0
var asked := 0
var pics := false


func run(t: Node, seed_v: int) -> void:
	T = t
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "rwlapqk"
	pics = only.contains("i")
	for sd: int in [seed_v, 11, 23] if a.size() < 5 else [seed_v]:
		sid = sd
		G.world = BuiltoWorld.new()
		G.world.setup(sd, Saver.NEW_WORLD)
		G.world.set_soft(true)
		for c: String in only.replace("i", ""):
			print("--- сид ", sd, " ", c)
			call("_" + c)
	t.ok(slow < 150.0, "самый долгий ответ %.0f мс (%s), в среднем %.1f мс, ответов %d" % [slow, slow_at, sum / maxi(1, asked), asked])


# --- чем меряют


## Один вопрос расчёту, в рабочем потоке, как в игре.
func _ask(from: Vector3, what: Dictionary, need: float, wide: float) -> Dictionary:
	var th := Thread.new()
	var spent := [0.0]
	th.start(func() -> Dictionary:
		var u := Time.get_ticks_usec()
		var got := Course.leg(from, what, need, wide)
		spent[0] = (Time.get_ticks_usec() - u) / 1000.0
		return got)
	var out: Dictionary = th.wait_to_finish()
	asked += 1
	sum += spent[0]
	if spent[0] > 90.0:
		print("      долго: ", snappedf(spent[0], 0.1), " мс, ", what.k, " от ", from, " кусок ", what.get("lap", 0), " конец ", out.end, " точек ", out.way.size())
	if spent[0] > slow:
		slow = spent[0]
		slow_at = "сид %d, %s от %.0f %.0f, кусок %d" % [sid, what.k, from.x, from.z, int(what.get("lap", 0))]
	return out


## Идти по приказу кусок за куском. {way - весь путь с началом, end, id, legs - длины кусков, joints - номера стыков}.
func _walk(from: Vector3, what: Dictionary, boat: Array, most: int, far := 1e9) -> Dictionary:
	var out := {"way": [from], "end": "", "id": "", "legs": [], "void": false}
	var q := what.duplicate()
	q.keep = {}
	for lap in most:
		q.lap = lap
		var at: Vector3 = out.way[-1]
		var g := _ask(at, q, boat[1], boat[2])
		# Память хода пишут вместе с миром: она обязана пережить это.
		q.keep = JSON.parse_string(JSON.stringify(g.keep))
		out.end = g.end
		out.id = g.id
		if (g.way as Array).is_empty():
			out.void = true
			break
		out.way.append_array(g.way)
		out.legs.append(_long([at] + g.way))
		if g.end != "" or _long(out.way) > far:
			break
	return out


func _long(w: Array) -> float:
	var s := 0.0
	for i in range(1, w.size()):
		s += G.flat(w[i - 1]).distance_to(G.flat(w[i]))
	return s


func _deep(p: Vector2) -> float:
	var l := G.world.water_level(p.x, p.y)
	return l - G.world.height(p.x, p.y) if l > -900.0 else -1.0


## Точки пути через 4 м.
func _every(w: Array, step := 4.0) -> Array:
	var out := []
	for i in range(1, w.size()):
		var a := G.flat(w[i - 1])
		var b := G.flat(w[i])
		var n := maxi(1, ceili(a.distance_to(b) / step))
		for k in n:
			out.append(a.lerp(b, float(k) / n))
	out.append(G.flat(w[-1]))
	return out


## Что не так с дорогой: мель, разворот, топтание на одном месте. Пусто - всё хорошо.
func _faults(w: Array, need: float, loops := false) -> Array:
	var bad := []
	var all := _every(w)
	var low := INF
	var at := Vector2.ZERO
	for p: Vector2 in all.slice(1):
		var d := _deep(p)
		if d < low:
			low = d
			at = p
	if low < need - 0.01:
		bad.append("глубина %.2f у %.0f %.0f" % [low, at.x, at.y])
	var was := Vector2.ZERO
	for i in range(1, w.size()):
		var d := G.flat(w[i]) - G.flat(w[i - 1])
		if d.length() < 3.0:
			continue
		if was != Vector2.ZERO and rad_to_deg(absf(was.angle_to(d))) > 140.0:
			bad.append("разворот на %.0f° у %.0f %.0f" % [rad_to_deg(absf(was.angle_to(d))), w[i - 1].x, w[i - 1].z])
		was = d
	if bad.size() > 3:
		bad = bad.slice(0, 2) + ["и ещё %d" % (bad.size() - 2)]
	if not loops:
		for i in range(0, all.size(), 5):
			for j in range(i + 40, all.size(), 5):
				if (all[i] as Vector2).distance_to(all[j]) < 20.0:
					bad.append("второй раз у %.0f %.0f" % [all[i].x, all[i].y])
					return bad
	return bad


## Развилки по дороге: [сколько их, на скольких свернули, хотя прямее было другое русло, где].
func _forks(w: Array) -> Array:
	var all := _every(w, 5.0)
	var out := [0, 0, []]
	var from := -1
	for i in range(10, all.size() - 10):
		var arms := _arms(all[i])
		if arms.size() >= 4 and from < 0:
			from = i
		elif arms.size() < 4 and from >= 0:
			var c := (from + i) / 2
			from = -1
			var p: Vector2 = all[c]
			var on := (p - all[maxi(0, c - 9)] as Vector2).normalized()
			var off := (all[mini(all.size() - 1, c + 9)] - p as Vector2).normalized()
			arms = _arms(p)
			if arms.size() < 4:
				continue
			arms.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.dot(on) > b.dot(on))
			out[0] += 1
			if off.dot(arms[0]) < 0.8 and off.dot(arms[0]) < off.dot(arms[1]):
				out[1] += 1
				out[2].append(p.round())
	return out


## Куда от этого места расходятся русла.
func _arms(p: Vector2) -> Array:
	var wet := []
	for i in 48:
		var q := p + Vector2.from_angle(i * TAU / 48.0) * 45.0
		wet.append(float(G.world.column(q.x, q.y).river) > 0.5)
	var out := []
	var dry := wet.find(false)
	if dry < 0:
		return []
	var run := 0
	for i in range(dry, dry + 49):
		if wet[i % 48]:
			run += 1
		elif run > 0:
			out.append(Vector2.from_angle((i - 1 - (run - 1) * 0.5) * TAU / 48.0))
			run = 0
	return out


## Самый крутой поворот в пути, градусы.
func _bend(w: Array) -> float:
	var top := 0.0
	var was := Vector2.ZERO
	for i in range(1, w.size()):
		var d := G.flat(w[i]) - G.flat(w[i - 1])
		if d.length() < 3.0:
			continue
		if was != Vector2.ZERO:
			top = maxf(top, rad_to_deg(absf(was.angle_to(d))))
		was = d
	return top


## Что не так с местом рейда. Глубже, чем need + 4.6, стоят, только если рядом помельче негде: у проливов берег уходит вниз стеной.
func _berth(p3: Vector3, need: float, wide: float) -> String:
	var p := G.flat(p3)
	var d := _deep(p)
	if d < need + 0.49 or d > need + 4.6 and _shelf(p, need, wide):
		return "глубина %.2f" % d
	for i in 16:
		var q := p + Vector2.from_angle(i * TAU / 16.0) * wide * 2.0
		if _deep(q) < need - 0.1:
			return "рядом мелко: %.2f" % _deep(q)
		if float(G.world.column(q.x, q.y).river) > 0.5:
			return "поперёк прохода в реку"
	return ""


## Есть ли в 50 м место мельче, где встать можно.
func _shelf(p: Vector2, need: float, wide: float) -> bool:
	for x in range(-7, 8):
		for z in range(-7, 8):
			var q := p + Vector2(x, z) * 7.0
			var d := _deep(q)
			if d > need + 0.6 and d < need + 2.9 and range(12).all(func(i: int) -> bool:
				var o := q + Vector2.from_angle(i * TAU / 12.0) * maxf(wide * 2.2, 8.0)
				var c: Dictionary = G.world.column(o.x, o.y)
				return _deep(o) > need + 0.1 and c.salt and float(c.river) < 0.05):
				return true
	return false


## Сколько до берега. firm - до настоящей суши: песок, который едва выглядывает из воды, не в счёт.
func _shore(p3: Vector3, far := 400.0, firm := false) -> float:
	var p := G.flat(p3)
	var r := 4.0
	while r < far:
		for i in maxi(16, int(TAU * r / 8.0)):
			var q := p + Vector2.from_angle(i * TAU / maxi(16, int(TAU * r / 8.0))) * r
			if G.world.water_level(q.x, q.y) < -900.0 and (not firm or Exodus.land(q.x, q.y)):
				return r
		r += 4.0
	return far


## Места на реках вдали друг от друга, где судну есть вода. Сперва на длинных: до моря не меньше полукилометра.
func _rivers(n: int, need: float) -> Array:
	var long := _streams(n, need, 500.0)
	return long + _streams(n - long.size() + 1, need, 0.0)


func _streams(n: int, need: float, inland: float) -> Array:
	var out := []
	var r := RandomNumberGenerator.new()
	r.seed = sid
	for i in 60000:
		var p := Vector2(r.randf_range(-3500, 3500), r.randf_range(-3500, 3500))
		var c: Dictionary = G.world.column(p.x, p.y)
		if float(c.river) > 0.9 and not c.salt and _deep(p) > need and out.all(func(o: Vector3) -> bool: return G.flat(o).distance_to(p) > 900.0):
			if range(16).any(func(a: int) -> bool: return bool(G.world.column(p.x + cos(a * TAU / 16.0) * inland, p.y + sin(a * TAU / 16.0) * inland).salt)):
				continue
			if range(16).filter(func(a: int) -> bool: return _deep(p + Vector2.from_angle(a * TAU / 16.0) * 45.0) < 0.0).size() < 6:
				continue  # борозда в отмели посреди моря - не река
			out.append(Vector3(p.x, 0, p.y))
			if out.size() >= n:
				break
	return out


## Места в море: от берега не дальше far, но и не вплотную.
func _seas(n: int, lo: float, hi: float) -> Array:
	var out := []
	var r := RandomNumberGenerator.new()
	r.seed = sid + 1
	for i in 4000:
		var p := Vector3(r.randf_range(-3500, 3500), 0, r.randf_range(-3500, 3500))
		if _deep(G.flat(p)) < 6.0 or not G.world.column(p.x, p.z).salt or out.any(func(o: Vector3) -> bool: return o.distance_to(p) < 1200.0):
			continue
		var s := _shore(p, hi + 10.0)
		if s >= lo and s <= hi:
			out.append(p)
			if out.size() >= n:
				break
	return out


func _say(w: Dictionary) -> String:
	return "кусков %d, %.0f м, конец «%s»%s" % [w.legs.size(), _long(w.way), w.end, ", дальше не пройти" if w.void else ""]


func _pic(name: String, w: Array, marks := []) -> void:
	if not pics or w.size() < 2:
		return
	var lo := Vector2(INF, INF)
	var hi := -lo
	for p: Vector3 in w:
		lo = lo.min(G.flat(p))
		hi = hi.max(G.flat(p))
	_draw(name, w, marks, lo - Vector2.ONE * 130.0, hi + Vector2.ONE * 130.0)
	_draw(name + "_end", w, marks, G.flat(w[-1]) - Vector2.ONE * 150.0, G.flat(w[-1]) + Vector2.ONE * 150.0)


## Карта с путём: белое - точки, жёлтое - начало, чёрное - рейд.
func _draw(name: String, w: Array, marks: Array, lo: Vector2, hi: Vector2) -> void:
	var k := maxf(hi.x - lo.x, hi.y - lo.y) / 480.0
	var im := Image.create(int((hi.x - lo.x) / k) + 1, int((hi.y - lo.y) / k) + 1, false, Image.FORMAT_RGB8)
	for y in im.get_height():
		for x in im.get_width():
			var p := lo + Vector2(x, y) * k
			var d := _deep(p)
			im.set_pixel(x, y, Color(0.3, 0.55, 0.3) if d < 0.0 else Color(0.9, 0.75, 0.45) if d < 0.5 else Color(0.5, 0.8, 0.9) if d < 2.2 else Color(0.25, 0.5, 0.9) if d < 5.2 else Color(0.1, 0.15, 0.5))
	var all := Rect2i(Vector2i.ZERO, im.get_size())
	for p: Vector2 in _every(w, k):
		if all.has_point(Vector2i((p - lo) / k)):
			im.set_pixelv(Vector2i((p - lo) / k), Color.RED)
	for l: Array in [[w, Color.WHITE], [marks, Color.MAGENTA], [[w[0]], Color.YELLOW], [[w[-1]], Color.BLACK]]:
		for p: Vector3 in l[0]:
			im.fill_rect(Rect2i(Vector2i((G.flat(p) - lo) / k) - Vector2i.ONE * 2, Vector2i.ONE * 4).intersection(all), l[1])
	DirAccess.make_dir_recursive_absolute("/tmp/course")
	im.save_png("/tmp/course/%s.png" % name)


# --- проверки


func _r() -> void:
	for boat: Array in CRAFT:
		var n := 0
		for at: Vector3 in _rivers(4, boat[1]):
			n += 1
			var got := {}
			for k: String in ["down", "up"]:
				var w := _walk(at, {"k": k, "yaw": 0.0, "towns": []}, boat, 60)
				got[k] = w
				var bad := _faults(w.way, boat[1])
				var ends: String = w.end
				var who := "%s %s %d от %.0f %.0f: %s, круче всего %.0f°" % [boat[0], k, n, at.x, at.z, _say(w), _bend(w.way)]
				_pic("r%d_%s_%s%d" % [sid, boat[0], k, n], w.way)
				T.ok(bad.is_empty() and not w.void and (ends == "sea" or k == "up" and ends == "shoal"), "%s %s" % [who, bad])
				if ends == "sea":
					var b := _berth(w.way[-1], boat[1], boat[2])
					var s := _shore(w.way[-1])
					T.ok(b == "" and s < 260.0, "    рейд: глубина %.1f, до берега %.0f м %s" % [_deep(G.flat(w.way[-1])), s, b])
				var f := _forks(w.way)
				if f[0] > 0:
					T.ok(f[1] == 0, "    развилок %d, свернули с прямого русла на %d %s" % [f[0], f[1], f[2]])
					for o: Vector2 in f[2] if pics else []:
						_draw("fork%d_%.0f" % [sid, o.x], w.way, [], o - Vector2.ONE * 120.0, o + Vector2.ONE * 120.0)
				var legs: Array = w.legs.slice(0, -1)
				T.ok(legs.all(func(l: float) -> bool: return l > 140.0 and l < 620.0), "    куски от %.0f до %.0f м" % [legs.min() if not legs.is_empty() else 0.0, legs.max() if not legs.is_empty() else 0.0])
			var a := (G.flat(_along_way(got.down.way, 60.0)) - G.flat(at)).normalized()
			var b := (G.flat(_along_way(got.up.way, 60.0)) - G.flat(at)).normalized()
			T.ok(a.dot(b) < -0.2, "    вверх и вниз - в разные стороны: %.2f" % a.dot(b))
			if got.up.end == "sea":
				T.ok(_long(got.down.way) < _long(got.up.way) + 250.0, "    вниз ближе, чем вверх: %.0f и %.0f м" % [_long(got.down.way), _long(got.up.way)])


## Валуны и скалы в реке: до обхода дорога их задевает, после - нет, и на мель из-за них не уходит.
func _k() -> void:
	for boat: Array in CRAFT:
		var hits := [0, 0]
		var ms := 0.0
		var bad := []
		var seen := 0
		for at: Vector3 in _rivers(4, boat[1]):
			for k: String in ["down", "up"]:
				var w: Array = _walk(at, {"k": k, "yaw": 0.0, "towns": []}, boat, 60).way
				for i in range(1, w.size(), 12):
					var part := w.slice(i, i + 12)
					var u := Time.get_ticks_usec()
					var got := Course.skirt(w[i - 1], part, boat[1], boat[2], {})
					ms = maxf(ms, (Time.get_ticks_usec() - u) / 1000.0)
					var stones := Course._stones(w[i - 1], got, boat[1], boat[2] + 8.0, {})
					seen += stones.size()
					for j in 2:
						var all := _every([w[i - 1]] + [part, got][j], 1.0)
						for s: Array in stones:
							if all.slice(8).any(func(p: Vector2) -> bool: return p.distance_to(s[0]) < float(s[1]) + boat[2] - 1.0):
								hits[j] += 1
								if j == 1:
									bad.append((s[0] as Vector2).round())
					var low: Array = _every(got, 2.0).filter(func(p: Vector2) -> bool: return _deep(p) < boat[1] - 0.15)
					if not low.is_empty() and got != part:
						bad.append("мелко у %s" % low[0].round())
		# Судну в узком русле порой и не разойтись: там оно идёт впритирку.
		T.ok(hits[1] <= hits[0] * (0.1 if boat[0] == "шлюпка" else 0.4) and not bad.any(func(b: Variant) -> bool: return b is String), "%s: камней у дороги %d, задевали %d, теперь %d %s, дольше всего %.0f мс" % [boat[0], seen, hits[0], hits[1], bad.slice(0, 4), ms])


func _along_way(w: Array, r: float) -> Vector3:
	for i in range(1, w.size()):
		var l := (w[i] as Vector3).distance_to(w[i - 1])
		if l >= r:
			return (w[i - 1] as Vector3).lerp(w[i], r / l)
		r -= l
	return w[-1]


func _w() -> void:
	for at: Vector3 in _seas(2, 150.0, 500.0):
		_ways(at)


func _ways(at: Vector3) -> void:
	for boat: Array in CRAFT:
		for i in 8:
			var yaw := i * TAU / 8.0
			var dir := Vector2(-sin(yaw), -cos(yaw))
			var w := _walk(at, {"k": "way", "yaw": yaw}, boat, 12, 3500.0)
			var bad := _faults(w.way, boat[1])
			var gain := (G.flat(w.way[-1]) - G.flat(at)).dot(dir)
			var aside := 0.0
			for p: Vector2 in _every(w.way, 20.0):
				aside = maxf(aside, absf((p - G.flat(at)).cross(dir)))
			if _every(w.way, 20.0).any(func(p: Vector2) -> bool: return Course._sweet(p)):
				bad.append("зашло в реку")
			_pic("w%d_%s_%d" % [sid, boat[0], i], w.way)
			T.ok(bad.is_empty() and not w.void and w.end in ["", "wall"], "%s курс %d°: %s, по курсу %.0f, в сторону до %.0f %s" % [boat[0], i * 45, _say(w), gain, aside, bad])
			if w.end == "wall":
				var b := _berth(w.way[-1], boat[1], boat[2])
				T.ok(b == "", "    рейд у препятствия: глубина %.1f, до берега %.0f м %s" % [_deep(G.flat(w.way[-1])), _shore(w.way[-1]), b])


func _l() -> void:
	for boat: Array in CRAFT:
		for at: Vector3 in _seas(4, 200.0, 900.0):
			var w := _walk(at, {"k": "land", "yaw": 1.0}, boat, 14)
			var bad := _faults(w.way, boat[1])
			_pic("l%d_%s_%.0f" % [sid, boat[0], at.x], w.way)
			var b := _berth(w.way[-1], boat[1], boat[2])
			T.ok(bad.is_empty() and not w.void and w.end == "land" and b == "" and _long(w.way) < _shore(at, 2000.0, true) * 1.5 + 100.0, "%s до земли от %.0f %.0f (берег в %.0f м): %s; рейд: глубина %.1f, до берега %.0f м %s %s" % [boat[0], at.x, at.z, _shore(at, 2000.0, true), _say(w), _deep(G.flat(w.way[-1])), _shore(w.way[-1]), b, bad])


func _a() -> void:
	for boat: Array in CRAFT:
		for at: Vector3 in _seas(3, 60.0, 300.0):
			for yaw: float in [0.3, 0.3 + PI]:
				var w := _walk(at, {"k": "along", "yaw": yaw}, boat, 12, 2500.0)
				var bad := _faults(w.way, boat[1], true)
				_pic("a%d_%s_%.0f_%d" % [sid, boat[0], at.x, int(yaw)], w.way)
				# Берег сбоку: дальше 90 м он бывает, когда до него отмель или срезают бухту. Первые метры ещё только подходят.
				var near := INF
				var where := Vector2.ZERO
				var far := 0
				var tight := 0
				var all := _every(w.way, 20.0)
				var n := 0
				var side := 0
				for i in all.size() - 1:
					var p: Vector2 = all[i]
					var s := _shore(Vector3(p.x, 0, p.y), 200.0)
					if n == 0 and (i < 4 or s > 95.0):
						continue
					if s < near:
						near = s
						where = p
					n += 1
					far += 1 if s > 95.0 else 0
					tight += 1 if s < 38.0 else 0
					if s < 95.0:
						side += _hand(p, all[i + 1] - p, s + 12.0)
				T.ok(bad.is_empty() and not w.void and (w.end == "" and _long(w.way) > 1500.0) and near > 15.0 and tight <= n / 15, "%s вдоль берега от %.0f %.0f: %s, круче всего %.0f°, берег не ближе %.0f м (у %.0f %.0f), ближе 38 м %d, дальше 95 м %d из %d точек, %s %s" % [boat[0], at.x, at.z, _say(w), _bend(w.way), near, where.x, where.y, tight, far, n, "слева" if side < 0 else "справа", bad])
				T.ok(absi(side) > (n - far) * 0.8, "    берег всё время с одной стороны: %d из %d" % [absi(side), n - far])


## С какой стороны суша: 1 - справа по ходу.
func _hand(p: Vector2, d: Vector2, r: float) -> int:
	var s := 0.0
	for i in 24:
		var o := Vector2.from_angle(i * TAU / 24.0)
		if _deep(p + o * r) < 0.0:
			s += signf(d.cross(o))
	return int(signf(s))


## Выдуманные деревни: одни у моря, другие на реках, третьи посреди суши.
func _p() -> void:
	var towns := []
	for p: Vector3 in _seas(14, 20.0, 60.0):
		for i in 64:
			var q := p + Vector3(cos(i * TAU / 64.0), 0, sin(i * TAU / 64.0)) * (4.0 + _shore(p))
			if _deep(G.flat(q)) < 0.0:
				towns.append({"id": "s%d" % towns.size(), "name": "у моря", "at": q, "pier": towns.size() % 2 == 0})
				break
	for p: Vector3 in _rivers(8, 0.5):
		towns.append({"id": "r%d" % towns.size(), "name": "на реке", "at": p, "pier": towns.size() % 3 == 0})
	var dry := Vector3.ZERO
	while range(300).any(func(i: int) -> bool: return _deep(G.flat(dry) + Vector2.from_angle(i) * i) > 0.4):
		dry += Vector3(37, 0, 23)
	towns.append({"id": "dry", "name": "без воды", "at": dry, "pier": true})
	for boat: Array in CRAFT:
		for k: String in ["port", "town"]:
			for at: Vector3 in _seas(2, 300.0, 700.0) + _rivers(3, boat[1]).map(func(p: Vector3) -> Vector3: return _down_by(p, boat)):
				var w := _walk(at, {"k": k, "yaw": 0.0, "towns": towns}, boat, 30)
				var bad := _faults(w.way, boat[1])
				var who := "%s %s от %.0f %.0f: %s, %s" % [boat[0], k, at.x, at.z, _say(w), w.id]
				var t: Dictionary = towns.filter(func(o: Dictionary) -> bool: return o.id == w.id)[0] if str(w.id) != "" else {}
				_pic("p%d_%s_%s_%.0f" % [sid, boat[0], k, at.x], w.way, towns.map(func(o: Dictionary) -> Vector3: return o.at).filter(func(o: Vector3) -> bool: return w.way.any(func(u: Vector3) -> bool: return u.distance_to(o) < 120.0)))
				# Сверяют с фарватером, которым ходят суда деревень: он считает сам по себе.
				var near := INF
				for o: Dictionary in towns:
					if (k == "town" or o.pier) and o.id != "dry" and o.at.distance_to(at) < minf(1400.0, near) and o.at.distance_to(at) > 120.0:
						near = minf(near, _fairway(at, o.at, boat[1]))
				if t.is_empty():
					T.ok(w.void and w.end == k and near == INF, "%s - некуда, а фарватер до ближней: %.0f м" % [who, near])
					continue
				T.ok(_long(w.way) < near * 1.15 + 160.0, "    прошли %.0f м, по фарватеру до ближней %.0f м" % [_long(w.way), near])
				var off := G.flat(w.way[-1]).distance_to(G.flat(t.at))
				T.ok(bad.is_empty() and w.end == k and off < 300.0 and (k == "town" or t.pier), "%s; до деревни %.0f м %s" % [who, off, bad])
				if G.world.column(w.way[-1].x, w.way[-1].z).salt:
					var b := _berth(w.way[-1], boat[1], boat[2])
					T.ok(b == "", "    рейд: глубина %.1f %s" % [_deep(G.flat(w.way[-1])), b])
	var none := _ask(_seas(1, 300.0, 700.0)[0], {"k": "port", "yaw": 0.0, "towns": [towns[-1]]}, 2.2, 4.0)
	T.ok(none.way.is_empty() and none.end == "port", "порт посреди суши - пустой ответ")


func _fairway(a: Vector3, b: Vector3, need: float) -> float:
	var th := Thread.new()
	th.start(func() -> Array:
		var q := Course._water(G.flat(b), need + 0.3, 240.0)
		return Harbor.fairway(a, Vector3(q.x, 0, q.y), need) if q != Vector2.INF else [])
	var w: Array = th.wait_to_finish()
	# Он смотрит реже и порой ведёт через косу: такой не в счёт.
	return _long([a] + w) if not w.is_empty() and _faults([a] + w.slice(0, -1), need - 0.1, true).is_empty() else INF


## Место на той же реке, немного ниже: чтобы деревня не оказалась под самым бортом.
func _down_by(p: Vector3, boat: Array) -> Vector3:
	return _walk(p, {"k": "down", "yaw": 0.0}, boat, 1).way[-1]


func _q() -> void:
	var boat: Array = CRAFT[0]
	# С рейда у устья - обратно вверх.
	for at: Vector3 in _streams(3, boat[1], 500.0):
		var sea: Vector3 = _walk(at, {"k": "down", "yaw": 0.0}, boat, 60).way[-1]
		var w := _walk(sea, {"k": "up", "yaw": 0.0}, boat, 3)
		var c: Dictionary = G.world.column(w.way[-1].x, w.way[-1].z)
		_pic("q%d_back_%.0f" % [sid, at.x], w.way)
		T.ok(_faults(w.way, boat[1]).is_empty() and not w.void and (not c.salt and float(c.river) > 0.5 or w.end == "sea"), "вверх с рейда у %.0f %.0f: %s, вода %s %s" % [sea.x, sea.z, _say(w), "солёная" if c.salt else "речная", _faults(w.way, boat[1])])
		for i in 16:
			var off := sea + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * 260.0
			if Course._free(G.flat(sea), G.flat(off), 4.0) and not G.world.column(off.x, off.z).river > 0.1:
				w = _walk(off, {"k": "up", "yaw": 0.0}, boat, 4)
				c = G.world.column(w.way[-1].x, w.way[-1].z)
				_pic("q%d_off_%.0f" % [sid, off.x], w.way if w.way.size() > 1 else [off, off + Vector3(5, 0, 5)], [sea])
				T.ok(_faults(w.way, boat[1]).is_empty() and not w.void and (not c.salt and float(c.river) > 0.5 or w.end == "sea" and _long(w.way) > 500.0), "вверх с моря в 260 м от рейда: %s, вода %s %s" % [_say(w), "солёная" if c.salt else "речная", _faults(w.way, boat[1])])
				break
		var again := _ask(sea, {"k": "down", "yaw": 0.0}, boat[1], boat[2])
		T.ok(again.end == "sea" and again.way.size() > 0 and _long([sea] + again.way) < 60.0, "вниз, а река уже кончилась: стоят, сдвиг %.0f м" % _long([sea] + again.way))
		# Спрашивают не с последней точки, а с полдороги и в стороне от неё: сносит, правят руками.
		for k: String in ["down", "up", "town"]:
			var way := [at]
			var keep := {}
			var end := ""
			var what := {"k": k, "yaw": 0.0, "towns": [{"id": 5, "name": "у моря", "at": sea, "pier": true}]}
			for lap in 40:
				what.keep = keep
				var g := _ask(way[-1], what, boat[1], boat[2])
				keep = g.keep
				end = g.end
				if g.way.is_empty() or end != "":
					way.append_array(g.way)
					break
				var half := _along_way([way[-1]] + g.way, _long([way[-1]] + g.way) * 0.6)
				var side := half + Vector3(5 if lap % 2 else -5, 0, 4)
				way.append(half if _deep(G.flat(side)) < boat[1] else side)
			_pic("q%d_half_%s_%.0f" % [sid, k, at.x], way)
			var back := 0.0
			for i in range(2, way.size() - 1):
				back = maxf(back, rad_to_deg(absf((G.flat(way[i - 1]) - G.flat(way[i - 2])).angle_to(G.flat(way[i]) - G.flat(way[i - 1])))))
			T.ok(back < 100.0 and (end == ("town" if k == "town" else "sea") or k == "up" and end == "shoal"), "%s, спрашивают с полдороги: кусков %d, конец «%s», между кусками поворот до %.0f°" % [k, way.size() - 1, end, back])
		# Курс и берег, когда стоят в реке: сперва к морю.
		for k: String in ["way", "along"]:
			var o := _walk(at, {"k": k, "yaw": 2.0}, boat, 40, 3000.0)
			_pic("q%d_%s_%.0f" % [sid, k, at.x], o.way)
			T.ok(_faults(o.way, boat[1], true).is_empty() and not o.void and G.world.column(o.way[-1].x, o.way[-1].z).salt or _long(o.way) > 2900.0 and o.end == "", "%s из реки: %s %s" % [k, _say(o), _faults(o.way, boat[1], true)])
		var l := _ask(at, {"k": "land", "yaw": 0.0}, boat[1], boat[2])
		T.ok(l.end == "land" and not l.way.is_empty(), "до земли из реки: стоят тут же, сдвиг %.0f м" % _long([at] + l.way))
	# Глубокое судно: где река мельчает, кончают мелью, а не садятся на неё.
	var ends := {}
	for at: Vector3 in _streams(5, 4.3, 300.0):
		for k: String in ["down", "up"]:
			var w := _walk(at, {"k": k, "yaw": 0.0}, ["глубокое", 4.3, 5.0], 40)
			ends[w.end] = int(ends.get(w.end, 0)) + 1
			var bad := _faults(w.way, 4.3)
			T.ok(bad.is_empty() and w.end in ["sea", "shoal"], "осадка 4 м, %s от %.0f %.0f: %s %s" % [k, at.x, at.z, _say(w), bad])
	print("    глубокое судно кончает: ", ends)
	var dry := _ask(Vector3(40, 0, 40) if _deep(Vector2(40, 40)) < 0.0 else Vector3(90, 0, 90), {"k": "way", "yaw": 0.0}, 0.5, 1.5)
	T.ok(dry.way.is_empty() and dry.end != "", "с суши никуда: «%s»" % dry.end)
