class_name Choir
extends Node3D
## Песни отряда: за работой, в дороге, вечером у костра. Кто рядом - тянут одну песню на всех, запевала ведёт, остальные подхватывают;
## кто один - мурлычет под нос своё, у каждого свой напев. Записей нет: мелодии сложены здесь, а голоса лепит ядро (BuiltoVoice)
## в рабочем потоке. Поют, только когда это слышно игроку, и замолкают, едва станет не до песен.

const RATE := 22050
const EAR := 46.0  # дальше хора не слышно
const SHOUT := 11.0  # кто ближе друг к другу, поют вместе
const MOST := 5  # голосов в хоре: больше ухо не разберёт, а телефону лишнее
const GLUM := -0.35  # на душе хуже этого - не до песен
const HUMS := 3  # сколько одиночек мурлычет разом
const VOWEL: Dictionary = {"а": 0, "я": 0, "о": 1, "ё": 1, "у": 2, "ю": 2, "э": 3, "е": 3, "и": 4, "ы": 4, "м": 5}
const SOUND: Dictionary = {"л": 1, "н": 1, "м": 1, "р": 1, "в": 1, "д": 1, "г": 1, "б": 1, "й": 1, "х": 2, "т": 3, "к": 3, "п": 3, "с": 2}

## Песни: слог, нота в полутонах от основного тона, длительность в долях. «_» - пауза, «-» - тянут прежний слог. lead поёт запевала один.
const SONGS: Dictionary = {
	"work": [
		{"beat": 0.37, "scale": [0, 2, 3, 5, 7, 8, 10], "lines": [
			["lead", "эй0:1.5 да0:.5 на3:1 ле5:1 го7:2 ле5:1 _:1"],
			["all", "хо7:1 да7:1 ло5:1 ло3:1 го0:3 _:1"],
			["lead", "эй0:1.5 да0:.5 на3:1 ле5:1 го7:1 -8:1 ле7:1 _:1"],
			["all", "хо7:1 да7:1 ло5:1 ло3:1 го0:3 _:1"],
			["lead", "ай12:1.5 да10:.5 на8:1 ле7:1 го8:1 -7:1 ле5:1 _:1"],
			["all", "хо5:1 да3:1 ло2:1 ло3:1 го5:3 _:1"],
			["lead", "ай8:1.5 да8:.5 на7:1 ле5:1 го7:2 ле3:1 _:1"],
			["all", "хо5:1 да3:1 ло2:1 ло-2:1 го0:3 _:1"]]},
		{"beat": 0.34, "scale": [0, 2, 4, 5, 7, 9, 10], "lines": [
			["lead", "ты0:1 га4:1 да4:.5 ра5:.5 ла7:2 _:1"],
			["all", "ты7:1 ня5:1 на4:2 _:1 хэй7:1 _:1"],
			["lead", "ты0:1 га4:1 да4:.5 ра5:.5 ла9:1 -7:1 _:1"],
			["all", "ты7:1 ня5:1 на4:2 _:1 хэй0:1 _:1"],
			["lead", "ой9:1 да9:.5 да10:.5 ла9:1 ла7:1 ла5:1 _:1"],
			["all", "ты5:1 ня4:1 на2:2 _:1 хэй7:1 _:1"],
			["lead", "ой7:1 да7:.5 да9:.5 ла7:1 ла5:1 ла4:1 _:1"],
			["all", "ты4:1 ня2:1 на0:2 _:1 хэй0:1 _:1"]]}],
	"road": [
		{"beat": 0.31, "scale": [0, 2, 4, 5, 7, 9, 10], "lines": [
			["lead", "ла0:1 ла0:.5 ла2:.5 ла4:1 ла4:1 ра5:1 ра4:1 ра2:2"],
			["lead", "ла2:1 ла2:.5 ла4:.5 ла5:1 ла5:1 ра7:1 ра5:1 ра4:2"],
			["all", "хэй7:1.5 ла7:.5 ла9:1 ла7:1 ла5:1 ла4:1 ла2:2"],
			["all", "ла4:1 ла5:.5 ла4:.5 ла2:1 ла-2:1 ла0:3 _:1"],
			["all", "ла0:1 ла0:.5 ла2:.5 ла4:1 ла4:1 ра5:1 ра4:1 ра2:2"],
			["all", "ла2:1 ла2:.5 ла4:.5 ла5:1 ла5:1 ра7:1 ра5:1 ра4:2"],
			["all", "хэй12:1.5 ла10:.5 ла9:1 ла7:1 ла5:1 ла4:1 ла2:2"],
			["all", "ла4:1 ла5:.5 ла4:.5 ла2:1 ла-2:1 ла0:3 _:1"]]},
		{"beat": 0.33, "scale": [0, 2, 3, 5, 7, 9, 10], "lines": [
			["lead", "да7:1 да7:.5 да5:.5 да3:1 ды5:1 да7:1 -10:1 да7:1 _:1"],
			["all", "ты5:1 да5:.5 да3:.5 да2:1 да3:1 да0:3 _:1"],
			["lead", "да7:1 да7:.5 да5:.5 да3:1 ды5:1 да7:1 -12:1 да10:1 _:1"],
			["all", "ты9:1 да9:.5 да7:.5 да5:1 да3:1 да0:3 _:1"],
			["all", "ой12:2 да10:1 да9:1 да10:1 да7:1 да7:2"],
			["all", "ой9:1 да7:1 да5:1 да3:1 да5:3 _:1"],
			["all", "ой12:2 да10:1 да9:1 да10:1 да7:1 да7:2"],
			["all", "ты5:1 да5:.5 да3:.5 да2:1 да3:1 да0:3 _:1"]]}],
	"fire": [
		{"beat": 0.60, "scale": [0, 2, 3, 5, 7, 8, 10], "lines": [
			["lead", "о0:2 ле3:1 о7:3 на8:2 ле7:1 о5:3"],
			["lead", "о3:2 ле5:1 на7:1 ле5:1 о3:1 о2:3 _:3"],
			["all", "о0:2 ле3:1 о7:3 на8:2 ле7:1 о5:3"],
			["all", "о3:2 ле5:1 на3:1 ле2:1 о-2:1 о0:3 _:3"],
			["all", "ай12:2 да10:1 ле8:2 ле7:1 на8:1 ле7:1 о5:1 о7:3"],
			["all", "о5:2 ле3:1 на2:2 ле-2:1 о0:4 _:2"]]},
		{"beat": 0.55, "scale": [0, 2, 4, 5, 7, 9, 11], "lines": [
			["lead", "лю4:1.5 ля5:.5 лю7:2 лю9:1 ля7:1 лю4:2"],
			["lead", "лю2:1.5 ля4:.5 лю5:1 лю4:1 ля2:3 _:1"],
			["all", "лю4:1.5 ля5:.5 лю7:2 лю9:1 ля12:1 лю7:2"],
			["all", "лю5:1.5 ля4:.5 лю2:1 лю-1:1 ля0:3 _:1"],
			["all", "о9:2 -7:1 ле5:1 о7:2 -4:1 _:1"],
			["all", "о5:1 ле4:1 о2:1 ле4:1 о0:3 _:1"]]}],
	"sea": [
		{"beat": 0.25, "scale": [0, 2, 3, 5, 7, 9, 10], "lines": [
			["lead", "эй7:2 хо7:1 да5:2 да3:1 ло5:3 ло3:2 _:1"],
			["all", "хэй0:2 хо0:1 да3:2 да5:1 ло7:5 _:1"],
			["lead", "эй10:2 хо10:1 да9:2 да7:1 ло9:3 ло5:2 _:1"],
			["all", "хэй7:2 хо5:1 да3:2 да2:1 ло0:5 _:1"],
			["lead", "эй12:3 -10:3 да9:2 да7:1 ло9:2 _:1"],
			["all", "хэй7:2 хо7:1 да5:2 да3:1 ло5:5 _:1"],
			["lead", "эй12:3 -10:3 да9:2 да7:1 ло5:2 _:1"],
			["all", "хэй3:2 хо3:1 да2:2 да-2:1 ло0:5 _:1"]]}],
}

var chants: Array[Dictionary] = []  # {song, kind, t0, len, men: [{q, a, part}], want: {человек: part}}
var hums: Dictionary = {}  # человек -> {a - голос, t - когда смолкнет}
var made := 0  # сколько голосов слеплено: смотрят проверки
var _next := 12.0  # когда запоют в следующий раз, с
var _own: Dictionary = {}  # человек -> когда замурлычет снова
var _t := 0.0
var _clock := 0.0
var _last := ""


## Чем занят, если при этом поют: work, road, fire, sea. idle - просто стоит: начатое допоёт, нового не заведёт. Пусто - не до песен.
static func deed(s: Squad, q: Person, m: Dictionary) -> String:
	if q.dead or not q.alarm.is_empty() or q.tied or q._lying or q.state == "sleep" or q._angry > 0.0 or q._scare > 0.0 or q._talk > 0.0 or q._afloat or not q.is_inside_tree():
		return ""
	var do: String = q._steps[0].get("do", "") if not q._steps.is_empty() else ""
	if do in ["aim", "stalk", "fight", "eat"] or m.has("foray") or m.has("held"):
		return ""  # зверя песней не подманишь
	var h := G.sky.hour()
	if (h > 18.3 or h < 0.8) and q.state in ["sit", "idle"] and not do in Toil.HARD and G.fires.list.any(func(f: Fire) -> bool: return f.lit and f.global_position.distance_to(q.global_position) < 7.0):
		return "fire"
	if h < 5.0 or h > 23.0:
		return "idle"
	if s.sea and not (q.brain as Mate).shore or q.boarding != null:
		return "sea"
	if m.job == "follow":
		return "road" if q.state == "walk" or Vector2(q.velocity.x, q.velocity.z).length() > 0.5 else "idle"
	if do in Toil.HARD or q.bearing or not q._steps.is_empty() and (str(q._steps[0].get("carry", "")) != "" or q._steps[0].has("ride")):
		return "work"
	return "road" if q.state == "walk" and not q._steps.is_empty() else "idle"


func _process(dt: float) -> void:
	_clock += dt
	_t -= dt
	for c in chants:
		for e: Dictionary in c.men:
			if is_instance_valid(e.q) and is_instance_valid(e.a):
				(e.a as Node3D).global_position = (e.q as Person).global_position + Vector3(0, 1.5, 0)
	for q: Variant in hums:
		if is_instance_valid(q) and is_instance_valid(hums[q].a):
			(hums[q].a as Node3D).global_position = (q as Person).global_position + Vector3(0, 1.5, 0)
	if _t > 0.0:
		return
	_t = 0.6
	_round()


func _round() -> void:
	var s := G.folk.squad if G.folk else null
	if s == null or G.player == null or s.mates.is_empty() and chants.is_empty() and hums.is_empty():
		return
	var me := G.player.global_position
	var can := {}  # человек -> чем занят
	# Обиженный отряд, бунтовщики и те, вокруг кого гроза, не поют.
	var glad := s.court.outlaw <= G.sky.time and s.court.air() > GLUM and not Folk.storm()
	for m: Dictionary in s.mates if glad else []:
		var q := s.person(m)
		if q and q.brain is Mate and not Exodus.is_sore(m) and not m.get("weak", false) and q.global_position.distance_to(me) < EAR + 10.0:
			var k := deed(s, q, m)
			if k != "":
				can[q] = k
	_tend(can)
	var free := can.keys().filter(func(q: Person) -> bool: return can[q] != "idle" and not singing(q) and q.global_position.distance_to(me) < EAR)
	_join(free, can)
	if _clock > _next and chants.is_empty():
		var best := _flock(free.filter(func(q: Person) -> bool: return not singing(q)), can)
		if best.size() > 1:
			start(can[best[0]], best)
	_hum(free, can)


func singing(q: Person) -> bool:
	return hums.has(q) or chants.any(func(c: Dictionary) -> bool: return (c.want as Dictionary).has(q) or c.men.any(func(e: Dictionary) -> bool: return is_same(e.q, q)))


## Что он сейчас делает голосом: для подписи под взглядом.
func word(q: Person) -> String:
	if hums.has(q):
		return Lang.t("мурлычет под нос")
	return Lang.t("поёт") if singing(q) else ""


## Самая большая кучка занятых одним делом: от каждого до кого-то ещё из неё рукой подать.
func _flock(free: Array, can: Dictionary) -> Array:
	var best := []
	var left := free.duplicate()
	while not left.is_empty():
		var heap := [left.pop_back()]
		var i := 0
		while i < heap.size():
			for k in range(left.size() - 1, -1, -1):
				if can[left[k]] == can[heap[0]] and (left[k] as Person).global_position.distance_to((heap[i] as Person).global_position) < SHOUT:
					heap.append(left.pop_at(k))
			i += 1
		if heap.size() > best.size():
			best = heap
	best.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_squared_to(G.player.global_position) < b.global_position.distance_squared_to(G.player.global_position))
	return best


## Затянуть песню. Голоса лепятся в рабочем потоке, поют все с одного мига, когда готов последний.
func start(kind: String, men: Array) -> Dictionary:
	var list: Array = SONGS.get(kind, SONGS.road)
	var i := randi() % list.size()
	if list.size() > 1 and "%s%d" % [kind, i] == _last:
		i = (i + 1) % list.size()
	_last = "%s%d" % [kind, i]
	var c := {"song": list[i], "kind": kind, "key": randi() % 4, "t0": INF, "len": INF, "men": [], "want": {}}
	for k in mini(men.size(), MOST):
		c.want[men[k]] = k
	chants.append(c)
	for q: Person in c.want.keys():
		_cast(c, q, c.want[q])
	return c


func _cast(c: Dictionary, q: Person, part: int) -> void:
	var notes := score(c.song, part, q.woman)
	c.len = _long(notes)
	_make(notes, _voice(q, 98.0 * pow(2.0, int(c.key) / 12.0)), q.seed_v, func(w: AudioStreamWAV) -> void:
		if not (c.want as Dictionary).has(q) or not chants.has(c):
			return
		(c.want as Dictionary).erase(q)
		if not is_instance_valid(q):
			return
		var a := _mouth(w, -9.0 if part == 0 else -13.0, EAR)
		(c.men as Array).append({"q": q, "a": a, "part": part})
		if float(c.t0) < INF:
			a.play(maxf(0.0, _clock - float(c.t0)))  # подхватил на ходу
		elif (c.want as Dictionary).is_empty():
			c.t0 = _clock
			for e: Dictionary in c.men:
				(e.a as AudioStreamPlayer3D).play())


## Кто подошёл к поющим за тем же делом, подхватывает.
func _join(free: Array, can: Dictionary) -> void:
	for c in chants:
		if float(c.t0) == INF or _clock - float(c.t0) > float(c.len) - 5.0 or c.men.size() + c.want.size() >= MOST:
			continue
		for q: Person in free:
			if can[q] == c.kind and c.men.any(func(e: Dictionary) -> bool: return is_instance_valid(e.q) and (e.q as Person).global_position.distance_to(q.global_position) < SHOUT * 0.8):
				c.want[q] = 1 + (c.men.size() + c.want.size()) % 4
				_cast(c, q, c.want[q])
				return


## Допели, отвлеклись или разошлись - замолкают, не обрывая на полуслове.
func _tend(can: Dictionary) -> void:
	for i in range(chants.size() - 1, -1, -1):
		var c := chants[i]
		for q: Variant in (c.want as Dictionary).keys():
			if not is_instance_valid(q) or not can.has(q):
				c.want.erase(q)
		for k in range(c.men.size() - 1, -1, -1):
			var e: Dictionary = c.men[k]
			var near: bool = is_instance_valid(e.q) and (c.men.size() == 1 or c.men.any(func(o: Dictionary) -> bool: return not is_same(o, e) and is_instance_valid(o.q) and (o.q as Person).global_position.distance_to((e.q as Person).global_position) < SHOUT * 2.2))
			if not is_instance_valid(e.q) or not can.has(e.q) or not near:
				_hush(e.a)
				c.men.remove_at(k)
		var over: bool = float(c.t0) < INF and _clock - float(c.t0) > float(c.len)
		if over or c.men.is_empty() and c.want.is_empty():
			for e: Dictionary in c.men:
				_hush(e.a)
			chants.remove_at(i)
			# У костра поют вечер напролёт, за делом - время от времени.
			_next = _clock + (randf_range(12.0, 30.0) if c.kind == "fire" else randf_range(40.0, 95.0))
			for e: Dictionary in c.men:
				if is_instance_valid(e.q):
					_own[e.q] = _clock + randf_range(25.0, 60.0)
	for q: Variant in hums.keys():
		var h: Dictionary = hums[q]
		if not is_instance_valid(q) or not can.has(q) or _clock > float(h.t) or _mates_by(q, can) > 0 and not chants.is_empty():
			if is_instance_valid(h.a):
				_hush(h.a)
			hums.erase(q)
			if is_instance_valid(q):
				_own[q] = _clock + randf_range(25.0, 80.0)
	for q: Variant in _own.keys():
		if not is_instance_valid(q):
			_own.erase(q)


## Сколько своих за тем же делом рядом.
func _mates_by(q: Person, can: Dictionary) -> int:
	return can.keys().filter(func(o: Person) -> bool: return o != q and can[o] == can[q] and o.global_position.distance_to(q.global_position) < SHOUT).size()


## Кто один, мурлычет своё: слышно, только если подойти.
func _hum(free: Array, can: Dictionary) -> void:
	for q: Person in free:
		if hums.size() >= HUMS:
			return
		if singing(q) or _clock < float(_own.get_or_add(q, _clock + randf_range(4.0, 30.0))) or q.global_position.distance_to(G.player.global_position) > 26.0 or _mates_by(q, can) > 0:
			continue
		hums[q] = {"a": null, "t": INF}
		var notes := tune(q.seed_v)
		_make(notes, _voice(q, 110.0), q.seed_v, func(w: AudioStreamWAV) -> void:
			if not is_instance_valid(q) or not hums.has(q):
				return
			var a := _mouth(w, -20.0, 24.0)
			hums[q].a = a
			hums[q].t = _clock + _long(notes)
			a.play())


# --- голос


## Основной тон, рот, хрипотца, дрожание: у каждого свои. В хоре строй общий, женщины поют октавой выше.
static func _voice(q: Person, root: float) -> PackedFloat32Array:
	var r := RandomNumberGenerator.new()
	r.seed = q.seed_v
	return PackedFloat32Array([root * (2.0 if q.woman else 1.0), r.randf_range(1.12, 1.21) if q.woman else r.randf_range(0.93, 1.05), r.randf_range(0.08, 0.30) if q.woman else r.randf_range(0.15, 0.6), r.randf_range(0.15, 0.45)])


func _make(notes: PackedFloat32Array, who: PackedFloat32Array, seed_: int, done: Callable) -> void:
	G.job(func() -> void:
		var bytes := BuiltoVoice.sing(notes, who, seed_ + 1, RATE)
		(func() -> void:
			made += 1
			var w := AudioStreamWAV.new()
			w.format = AudioStreamWAV.FORMAT_16_BITS
			w.mix_rate = RATE
			w.data = bytes
			done.call(w)).call_deferred(), true)


func _mouth(w: AudioStream, db: float, far: float) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.stream = w
	a.volume_db = db
	a.unit_size = 6.0
	a.max_distance = far
	a.bus = "World"
	add_child(a)
	a.finished.connect(a.queue_free)
	return a


func _hush(a: Variant) -> void:
	if not is_instance_valid(a) or (a as Node).is_queued_for_deletion():
		return
	var w := create_tween()
	w.tween_property(a, "volume_db", -50.0, 0.7)
	w.tween_callback((a as Node).queue_free)


# --- ноты


## Партия в песне: 0 - запевала, дальше поют припев - своим голосом, терцией ниже, в октаву вниз.
static func score(song: Dictionary, part: int, _woman := false) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var beat := float(song.beat)
	for l: Array in song.lines:
		var rest: bool = l[0] == "lead" and part > 0
		var v := 0
		for w: String in (l[1] as String).split(" ", false):
			var two := w.split(":")
			var long := float(two[1]) * beat
			if two[0] == "_" or rest:
				out.append_array([999.0, long, 0.0, 0.0])
				continue
			var i := 0
			while i < two[0].length() and not (two[0][i].is_valid_int() or i > 0 and two[0][i] == "-"):
				i += 1
			var say := two[0].substr(0, i)
			var n := int(two[0].substr(i))
			if part % 4 == 2:
				n = _below(n, song.scale)
			elif part % 4 == 3 and n > 4:
				n -= 12
			if say == "-":
				out.append_array([float(n), long, float(v), 4.0])
				continue
			v = 0
			for c in say:
				if VOWEL.has(c):
					v = VOWEL[c]
					break
			out.append_array([float(n), long, float(v), float(SOUND.get(say[0], 0) if say.length() > 1 and not VOWEL.has(say[0]) else 0)])
	return out


## Терцией ниже в том же ладу.
static func _below(n: int, scale: Array) -> int:
	var oct := floori(n / 12.0)
	var k := scale.find(n - oct * 12)
	if k < 0:
		return n
	k -= 2
	return int(scale[k + scale.size() if k < 0 else k]) + (oct - 1 if k < 0 else oct) * 12


## Свой напев: короткая мысль, её повтор с другим концом, отступление и снова она. У каждого человека всегда одна и та же.
static func tune(seed_: int) -> PackedFloat32Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed_ * 31 + 7
	var scale: Array = [[0, 2, 4, 7, 9], [0, 3, 5, 7, 10], [0, 2, 3, 7, 8], [0, 2, 5, 7, 9]][r.randi() % 4]
	var beat := r.randf_range(0.34, 0.5)
	var base := r.randi_range(-3, 4)
	var phrase := func(at: int) -> Array:
		var out := []
		var left := 8.0
		while left > 0.01:
			var l: float = minf([0.5, 1.0, 1.0, 1.5, 2.0][r.randi() % 5], left)
			out.append([at, l])
			at = clampi(at + [-2, -1, -1, 1, 1, 2][r.randi() % 6], -1, 7)
			left -= l
		return out
	var a: Array = phrase.call(r.randi_range(0, 3))
	var b: Array = phrase.call(r.randi_range(3, 6))
	var notes := PackedFloat32Array()
	for line: Array in [[a, false], [a, true], [b, false], [a, true]]:
		var list: Array = line[0]
		for i in list.size():
			var k: int = 0 if line[1] and i == list.size() - 1 else list[i][0]
			var n: int = scale[posmod(k, 5)] + 12 * floori(k / 5.0) + base
			notes.append_array([float(n), float(list[i][1]) * beat * (1.0 if i < list.size() - 1 else 0.7), 5.0, 1.0 if r.randf() < 0.7 else 4.0])
		notes.append_array([999.0, beat * 1.5, 0.0, 0.0])
	return notes


static func _long(notes: PackedFloat32Array) -> float:
	var t := 0.25
	for i in range(1, notes.size(), 4):
		t += notes[i]
	return t
