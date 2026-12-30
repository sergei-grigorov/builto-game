class_name Ruins
## Что бывает с домами кварталов со временем: брошенные ветшают и зарастают, недостроенные ждут плотников, бревенчатую середину
## города перекладывают в камень, а новосёлы разбирают развалины и ставят дома заново. Стадия записана прямо в виде дома:
## "l~2wood1" - бревенчатый дом wood1, вторая стадия. Стадии: 0 - стоит тёмный, 1 - без окон и части крыши, 2 - без крыши и
## с проломами, 3 - остатки стен в траве; 8 - стройка, сделанная наполовину.

const SITE := 8
const BLAST := 3
const RATE := 0.05  # какую долю домов большого города перекладывают в камень за сутки
const LOOSE: Array[String] = ["window", "door", "shutter", "lantern_wall", "lantern_post", "candle", "lamp", "lamp_street", "lamp_tin", "lamp_deck", "lamp_anchor", "lamp_dish", "candlestick", "sconce", "chandelier_wheel", "brazier", "cloth", "sailcloth", "rug", "chair", "table", "shelf", "barrel", "sign", "bed", "hammock", "chest", "stove", "bowl"]
const COVER: Array[String] = ["thatch", "shingle", "tiles", "sheet", "bough", "bough_fir", "hide"]
const STONY: Array[String] = ["ashlar", "plaster", "brick", "block", "adobe"]

static var _kept: Dictionary = {}  # вид -> детали


static func stage(key: String) -> int:
	var n := int(key[2]) if key.length() > 2 and key[1] == "~" else -1
	return n - BLAST if n > BLAST and n <= BLAST + 3 else n


## Разбит ядрами, а не временем: копоть вместо мха и больше обломков. В записи это та же стадия, только цифра на три больше.
static func shelled(key: String) -> bool:
	return key.length() > 2 and key[1] == "~" and int(key[2]) > BLAST and int(key[2]) <= BLAST + 3


static func plain(key: String) -> String:
	return key[0] + key.substr(3) if stage(key) >= 0 else key


static func with(key: String, n: int) -> String:
	return "%s~%d%s" % [key[0], n, plain(key).substr(1)]


## Сколько домов в этом месте стоит целыми.
static func alive(v: Dictionary) -> int:
	var n := 0
	for l: Array in v.get("lots", []):
		n += int(int(l[6]) != 0 and stage(l[4]) < 0 and (l[4] as String)[0] != "p")
	return n


# --- из чего сложен дом на этой стадии


static func pieces(key: String) -> Array:
	var had: Variant = G.peek(_kept, key)
	return had if had != null else G.keep(_kept, key, make(key))


static func make(key: String) -> Array:
	var n := stage(key)
	var list := Quarter.pieces(plain(key))
	return list if n == 0 else _begun(list) if n == SITE else _worn(list, plain(key), n, shelled(key))


## Стройка на полпути: детали идут в том порядке, в каком их кладут.
static func _begun(list: Array) -> Array:
	return list.slice(0, half(list))


static func half(list: Array) -> int:
	return int(list.size() * 0.55)


static func _worn(list: Array, key: String, n: int, blast := false) -> Array:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = hash(key + "worn")
	var size := Quarter.size_of(key)
	var tall := 1.0
	for q: Array in list:
		tall = maxf(tall, (q[1] as Transform3D).origin.y)
	# Проломы у каждого вида дома на своих местах, от стадии к стадии они только растут.
	var holes := []
	for i in 6:
		var side := i % 4
		var u := rnd.randf_range(-0.42, 0.42)
		holes.append([Vector3((u if side < 2 else (0.5 if side == 2 else -0.5)) * size.x, rnd.randf_range(0.35, 0.95) * tall, ((0.5 if side == 0 else -0.5) if side < 2 else u) * size.y), rnd.randf_range(0.7, 1.2)])
	var crest := func(p: Vector3) -> float:
		# Докуда ещё стоят стены в этом углу дома.
		return tall * (0.36 + 0.20 * sin(atan2(p.z, p.x) * 2.0 + float(rnd.seed % 7)) + 0.10 * sin(atan2(p.z, p.x) * 5.0))
	var out := []
	for i in list.size():
		var q: Array = list[i]
		var at: Vector3 = (q[1] as Transform3D).origin
		var luck := float(absi(hash([key, i])) % 1000) / 1000.0
		if LOOSE.has(q[0]):
			if n == 1 and luck < 0.4:
				out.append(q)
			continue
		if COVER.has(q[0]):
			if n == 3 or luck < (0.25 if n == 1 else 0.7) and (q[2] as Vector3).x * (q[2] as Vector3).z < 6.0:
				continue
			out.append_array(_bites(q, holes.slice(0, 2 if n == 1 else 5), 1.0 if n == 1 else 1.5, true) if (q[2] as Vector3).x * (q[2] as Vector3).z >= 6.0 else [q])
			continue
		if n == 1:
			out.append(q)
			continue
		var deck: bool = q[0] == "plank" and (q[2] as Vector3).x * (q[2] as Vector3).z > 2.5 and absf((q[1] as Transform3D).basis.y.normalized().y) > 0.9
		if deck and at.y > 0.6:
			# Перекрытия проваливаются следом за крышей.
			if n == 2:
				out.append_array(_bites(q, holes, 1.6, true))
			continue
		var wall: bool = STONY.has(q[0])
		if wall:
			if n == 3 and at.y - (q[2] as Vector3).y * 0.5 > crest.call(at):
				continue
			var left := _bites(q, holes, 0.8 if n == 2 else 1.25, false)
			if n == 3:
				var cut := []
				for w: Array in left:
					cut.append_array(_shear(w, crest))
				left = cut
			for w: Array in left:
				out.append(_mossy(w, key, n, blast))
		elif n == 2:
			if luck > 0.16 and (at.y < tall * 0.72 or luck > 0.55) and _far(at, holes, 0.8):
				out.append(q)
		elif at.y < float(crest.call(at)) and luck > 0.2 and _far(at, holes, 1.0) and at.y < tall * 0.6:
			out.append(q)
	out = _held(out)
	_scatter(out, key, n, size, rnd, blast)
	return out


static func _far(p: Vector3, holes: Array, k: float) -> bool:
	for h: Array in holes:
		if p.distance_to(h[0]) < float(h[1]) * k:
			return false
	return true


## Выкусить проломы из большой детали. flat - кровля: дыра насквозь, где бы ни была по высоте.
static func _bites(q: Array, holes: Array, k: float, flat: bool) -> Array:
	var left := [q]
	for h: Array in holes:
		var next := []
		for w: Array in left:
			next.append_array(_bite(w, h[0], float(h[1]) * k, flat))
		left = next
	return left


static func _bite(q: Array, at: Vector3, r: float, flat: bool) -> Array:
	var x: Transform3D = q[1]
	var half_v: Vector3 = (q[2] as Vector3) * 0.5
	var l := x.affine_inverse() * at
	if flat:
		l.y = 0.0
	if ((l - l.clamp(-half_v, half_v)) as Vector3).length() > r * 0.85:
		return [q]
	var a := -half_v
	var b := half_v
	var out := []
	for i in 3:
		if half_v[i] < 0.24:
			continue  # толщина: дыра насквозь
		var step := 0.3 if absf(x.basis[i].y) > 0.7 else 0.4
		var lo := maxf(-half_v[i], -half_v[i] + floorf((l[i] - r + half_v[i]) / step) * step)
		var hi := minf(half_v[i], -half_v[i] + ceilf((l[i] + r + half_v[i]) / step) * step)
		if lo - a[i] > 0.25:
			var e := b
			e[i] = lo
			out.append([a, e])
			a[i] = lo
		if b[i] - hi > 0.25:
			var s := a
			s[i] = hi
			out.append([s, b])
			b[i] = hi
	return out.map(func(c: Array) -> Array: return [q[0], x * Transform3D(Basis.IDENTITY, (c[0] + c[1]) * 0.5), c[1] - c[0], q[3]])


## Обрезать верх стены ступеньками по линии развалин.
static func _shear(q: Array, crest: Callable) -> Array:
	var x: Transform3D = q[1]
	var s: Vector3 = q[2]
	if absf(x.basis.y.normalized().y) < 0.9:
		return [q]
	var foot := x.origin.y - s.y * 0.5
	var n := maxi(1, roundi(s.x / 0.8))
	var out := []
	for i in n:
		var c := x * Vector3((float(i) + 0.5) / n * s.x - s.x * 0.5, 0, 0)
		var h := minf(s.y, snappedf(float(crest.call(c)) - foot, 0.3))
		if h > 0.25:
			out.append([q[0], Transform3D(x.basis, Vector3(c.x, foot + h * 0.5, c.z)), Vector3(s.x / n, h, s.z), q[3]])
	return out


## Мох на камнях: одни позеленели, другие потемнели.
static func _mossy(q: Array, key: String, n: int, blast := false) -> Array:
	var k := absi(hash([key, (q[1] as Transform3D).origin.snappedf(0.1)])) % 10
	var was := Color(str(q[3].paint)) if (q[3] as Dictionary).has("paint") else Color("c9c2b4")
	if k > (3 if n == 2 else 6) and not (q[3] as Dictionary).has("paint"):
		return q
	var d: Dictionary = (q[3] as Dictionary).duplicate()
	if blast:
		d.paint = was.lerp(Color("4a423c") if k % 3 == 0 else Color("8a7c6c"), 0.5 if k % 3 == 0 else 0.25).to_html(false)
	else:
		d.paint = was.lerp(Color("76855a") if k % 2 == 0 else Color("8c8778"), 0.35 if n == 2 else 0.6).to_html(false)
	return [q[0], q[1], q[2], d]


## Остаётся только то, что держится: от земли вверх по касаниям.
static func _held(list: Array) -> Array:
	var box := []
	for q: Array in list:
		box.append(((q[1] as Transform3D) * AABB(-(q[2] as Vector3) * 0.5, q[2])).grow(0.07))
	var ok := {}
	var front := []
	for i in box.size():
		if (box[i] as AABB).position.y < 0.16:
			ok[i] = true
			front.append(i)
	while not front.is_empty():
		var i: int = front.pop_back()
		for j in box.size():
			if not ok.has(j) and (box[i] as AABB).intersects(box[j]):
				ok[j] = true
				front.append(j)
	var out := []
	for i in list.size():
		if ok.has(i):
			out.append(list[i])
	return out


## Обвалившееся лежит внутри и у стен.
static func _scatter(out: Array, key: String, n: int, size: Vector2, rnd: RandomNumberGenerator, blast := false) -> void:
	if n < 2:
		return
	var stone := key[0] == "s" or key.contains("stone") or key.contains("adobe")
	var item := "ashlar" if key[0] == "s" else "block" if key.contains("stone") else "adobe" if key.contains("adobe") else "log"
	if key.contains("tent"):
		return
	var wide := 0.52 if blast else 0.38
	for i in (5 if n == 2 else 9) * (2 if blast else 1):
		var c := Vector3(rnd.randf_range(-wide, wide) * size.x, 0, rnd.randf_range(-wide, wide - 0.02) * size.y)
		var turn := Basis(Vector3.UP, rnd.randf() * TAU)
		if stone and i % 3 != 2:
			var s := Vector3(rnd.randf_range(0.4, 0.8), rnd.randf_range(0.26, 0.42), rnd.randf_range(0.3, 0.45))
			out.append(_mossy([item, Transform3D(turn * Basis(Vector3.RIGHT, rnd.randf_range(-0.22, 0.22)), c + Vector3(0, s.y * 0.5 + 0.1, 0)), s, {}], key + str(i), 3, blast))
		else:
			var s := Vector3(rnd.randf_range(1.4, 2.6), 0.2, 0.2)
			var lean := rnd.randf_range(0.0, 0.5) if i % 2 else 0.0
			out.append(["log" if not stone else "beam", Transform3D(turn * Basis(Vector3.BACK, lean), c + Vector3(0, 0.2 + sin(lean) * s.x * 0.5, 0)), s, {}])


# --- время


## На какой стадии должен быть дом номер i, если место пустует age суток. Одни дома держатся дольше других.
static func due(v: Dictionary, i: int, age: float) -> int:
	var j := float(absi(hash([v.id, i, "wear"])) % 1000) / 1000.0
	return int(age > 0.7 + 2.0 * j) + int(age > 4.0 + 5.0 * j) + int(age > 10.0 + 10.0 * j)


## Довести дома до их нынешнего вида. Раскрытые рядом с игроком не трогаем.
static func tend(q: Quarter, t: Quarter.Town) -> void:
	var v := t.v
	if v.has("empty"):
		if G.sky.time - t.aged < 0.2:
			return
		var me := G.flat(G.player.global_position)
		for i: int in t.real.keys():
			# Раскрытый дом тоже стареет, но не под самым носом: сворачиваем, и он встанет уже ветхим.
			var l: Array = v.lots[i]
			if t.real[i].done and stage(l[4]) < due(v, i, G.sky.time - float(v.empty)) and me.distance_to(Vector2(l[0], l[2])) > 20.0:
				q._fold(t, i)
		var wild := weather(v, G.sky.time - float(v.empty), t.real)
		t.dirty = t.dirty or wild >= 0
		t.aged = G.sky.time
		if wild == 3:
			G.flora.cleared(t.box)
		q.tread(v)
		return
	# Город перекладывают в камень и без игрока: вдали это просто случается.
	if v.get("city", false) and v.has("masonry") and not v.has("hist") and not G.folk._live.has(v.id) and int(v.masonry) > t.stony:
		var lots: Array = v.get("lots", [])
		for i in mini(int(v.masonry), lots.size()):
			if (lots[i][4] as String)[0] != "s" and int(lots[i][6]) == 1 and stage(lots[i][4]) < 0 and not t.real.has(i):
				lots[i][4] = stone(v, i)
				t.dirty = true
		t.stony = int(v.masonry)


## Все дома места стареют до age суток запустения. Возвращает самую позднюю из новых стадий, -1 - ничего не изменилось.
static func weather(v: Dictionary, age: float, skip := {}) -> int:
	var lots: Array = v.get("lots", [])
	var last := -1
	for i in lots.size():
		var l: Array = lots[i]
		if int(l[6]) != 1 or skip.has(i):
			continue
		var n := due(v, i, age)
		var was := stage(l[4])
		if was == SITE:
			n = maxi(n, 2)  # недостроенный без крыши и так развалина
		elif was >= n:
			continue
		last = maxi(last, n)
		l[4] = with(l[4], n)
	return last


static func stone(v: Dictionary, i: int) -> String:
	return "s%d" % (absi(hash([v.id, i])) % Quarter.STONE.size())


## Какая часть домов в большом городе со временем станет каменной: окраины остаются бревенчатыми.
static func share(v: Dictionary) -> float:
	return 0.55 + 0.25 * float(absi(hash(str(v.id) + "age")) % 100) / 100.0


## Что успели за сутки без игрока: новосёлы поднимают развалины, в большом городе перекладывают дома в камень.
static func pass_days(v: Dictionary, days: float) -> void:
	var left := mini(int(days * 1.6), Quarter.want(v) - alive(v))
	for l: Array in v.get("lots", []):
		if left > 0 and int(l[6]) == 1 and stage(l[4]) >= 0:
			_plain(v, l)
			left -= 1
	if v.get("city", false) and v.has("masonry"):
		var n := (v.get("lots", []) as Array).size()
		v.masonry = mini(int(n * share(v)), int(v.masonry) + int(days * RATE * n + 0.5))


## Набег: часть домов стоит без крыш. Раскрытые рядом с игроком ломают по-настоящему, их не трогаем.
static func sack(v: Dictionary, part: float) -> void:
	var t: Quarter.Town = G.folk.quarter.towns.get(v.id)
	var lots: Array = v.get("lots", [])
	for i in lots.size():
		if float(absi(hash([v.id, i, int(G.sky.time)])) % 1000) / 1000.0 < part and int(lots[i][6]) == 1 and not (t and t.real.has(i)) and stage(lots[i][4]) < 0:
			lots[i][4] = with(lots[i][4], 2)
	if t:
		t.dirty = true


## Дом бросили недостроенным.
static func halt(v: Dictionary) -> void:
	var i := int(v.lot)
	var was := float(v.get("moved", 0.0))
	G.folk.quarter.finished(v)
	v.moved = was
	v.lots[i][4] = with(v.lots[i][4], SITE)


# --- работа на глазах


## Артель берётся за дом квартала: доделать начатый, разобрать развалину или бревенчатый дом, чтобы поставить на его месте новый.
## true - взялись, строить другое пока некогда.
static func renew(q: Quarter, v: Dictionary) -> bool:
	var t: Quarter.Town = q.towns.get(v.id)
	if t == null or t.busy or v.has("empty") or v.has("ebb") or v.has("tear"):
		return false
	var lots: Array = v.get("lots", [])
	if v.has("cast"):
		var i := int(v.cast)
		if i >= lots.size() or int(lots[i][6]) != 1:
			v.erase("cast")
			return false
		return _take(q, t, i)
	if G.sky.time < float(v.get("lot_at", 0.0)):
		return false
	var pick := -1
	var short := alive(v) < Quarter.want(v)
	for i in lots.size():
		var n := stage(lots[i][4])
		if int(lots[i][6]) == 1 and (n == SITE or n >= 0 and (short and (lots[i][4] as String)[0] != "p" or not short and pick < 0)):  # сперва жильё, церковь и стены потом
			pick = i
			if n == SITE:
				break
	if pick < 0 and v.get("city", false) and not v.has("hist"):
		var most := int(lots.size() * share(v))
		for i in most:
			if int(lots[i][6]) == 1 and (lots[i][4] as String)[0] != "s":
				pick = i
				break
	if pick < 0:
		return false
	v.cast = pick
	return _take(q, t, pick)


## Каким дом поставят заново: каменный деревне не поднять.
static func _plain(v: Dictionary, l: Array) -> void:
	l[4] = plain(l[4])
	if (l[4] as String)[0] == "s" and not v.get("city", false) and not v.has("hist"):
		l[4] = "l%s%d" % [v.style, absi(hash([v.id, l[0]])) % 4]


static func _take(q: Quarter, t: Quarter.Town, i: int) -> bool:
	var v := t.v
	var l: Array = v.lots[i]
	var close := G.flat(G.player.global_position).distance_to(Vector2(l[0], l[2])) < 130.0
	if close and not t.real.has(i):
		q._open(t, i)
		return true
	if t.going.has(i) or t.real.has(i) and not t.real[i].done:
		return true
	v.erase("cast")
	v.lot_at = G.sky.time + 0.25
	var ids := []
	if t.real.has(i):
		if not t.real[i].get("seen", false):
			G.build.bare(t.real[i].ids)
		q.fill(t.real[i])  # обстановку могли ещё не внести, а дальше кладут с середины списка
		G.build.unpin(t.real[i].ids)
		for id: int in t.real[i].ids:
			if G.build.parts.has(id):
				(G.build.parts[id] as Build.Piece).data.erase("lot")
				ids.append(id)
		G.build.handed(ids)
		t.real.erase(i)
	var n := stage(l[4])
	t.dirty = true
	if n == SITE:
		# Дом уже начат: кладут дальше с того же места.
		l[4] = plain(l[4])
		l[6] = 0
		var f := Quarter.xf(l)
		var list := Quarter.pieces(l[4])
		v.lot = i
		v.queue = list.slice(half(list) if not ids.is_empty() else 0).map(func(p: Array) -> Array: return [p[0], f * (p[1] as Transform3D), p[2], p[3]])
		v.site = f.origin
		if v.get("crew"):
			(v.crew as Crew).begin("lot")
		return true
	if n >= 0:
		_plain(v, l)
		G.say(Lang.t("%s: разбирают развалину, на её месте поставят новый дом") % v.name, "ok")
	else:
		l[4] = stone(v, i)
		v.masonry = int(v.get("masonry", 0)) + 1
		G.say(Lang.t("%s: старый бревенчатый дом разбирают, на его месте будет каменный") % v.name, "ok")
	l[6] = 0
	ids.sort_custom(func(a: int, b: int) -> bool: return (G.build.parts[a] as Build.Piece).xf.origin.y > (G.build.parts[b] as Build.Piece).xf.origin.y)
	if not ids.is_empty():
		v.tear = ids
	v.next_lot = i
	return true
