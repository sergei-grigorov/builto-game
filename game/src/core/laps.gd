class_name Laps
## Кто сколько занял в кадре. Включают только прогоны: в игре от всего этого остаётся одна проверка on на часть. Время - самого главного
## потока. Часть с двоеточием в имени лежит внутри той, что до двоеточия, и в общий счёт не идёт.

const PHONE := 6.0  # во столько раз телефон (Realme 10 Pro) медленнее обычной машины прогонов: шаг физики 6.5-7.5 мс против 1.1
const WOOD := 1.1  # мс: средний кадр в лесу, стоя, на обычной машине
const NORM := 0.0  # мс: столько на ней идёт gauge(). Пока не вписано, скорость машины меряем по лесу

static var on := false
static var _slow := 0.0  # во сколько раз эта машина медленнее обычной


## Эталонная нагрузка: словари, числа и векторы, как в самой игре. Лучший из девяти заходов, мс.
static func gauge() -> float:
	var best := INF
	for turn in 9:
		var from := BuiltoStructure.cpu_time()
		var d := {}
		var p := Vector3.ZERO
		for i in 20000:
			var k := Vector2i(i % 61, i % 53)
			d[k] = int(d.get(k, 0)) + 1
			p += Vector3(i % 7, 1.0, i % 5).normalized() * 0.5
			if p.length_squared() > 1e4:
				p = Transform3D(Basis(Vector3.UP, 0.3), Vector3.ZERO) * p * 0.01
		best = minf(best, (BuiltoStructure.cpu_time() - from) / 1000.0)
	if NORM > 0.0:
		_slow = best / NORM
	return best


## Скорость машины по лесу: пока не вписан NORM.
static func by_wood(ms: float) -> void:
	if NORM <= 0.0 and _slow <= 0.0:
		_slow = ms / WOOD


## Сколько это заняло бы на телефоне, словами. Оценка: у телефона своя память и свои ядра.
static func phone(ms: float) -> String:
	return "%.0f" % (ms / _slow * PHONE) if _slow > 0.0 else "?"

static var _sum: Dictionary = {}  # часть -> мкс
static var _made: Dictionary = {}  # что вставлено -> сколько


static func open() -> int:
	return BuiltoStructure.cpu_time() if on else 0


static func shut(part: StringName, since: int) -> void:
	if on:
		_sum[part] = int(_sum.get(part, 0)) + BuiltoStructure.cpu_time() - since


## Закрыть одну часть и тут же открыть следующую: часы спрашивают один раз.
static func cut(part: StringName, since: int) -> int:
	if not on:
		return 0
	var now := BuiltoStructure.cpu_time()
	_sum[part] = int(_sum.get(part, 0)) + now - since
	return now


static func made(what: StringName, n := 1) -> void:
	if on:
		_made[what] = int(_made.get(what, 0)) + n


static var stalls := {}  # чего главный поток ждал от видеосервера уже в игре -> сколько раз: на телефоне это простой до конца кадра


## Сейчас спросим у видеосервера числа сетки. Рабочему потоку можно, а главный на телефоне стоит, пока тот не дорисует: без экрана этого не
## видно, поэтому считаем сами вопросы.
static func asked(what: StringName) -> void:
	if on and not Mill.lending and G.player != null and G.player.active and OS.get_thread_caller_id() == OS.get_main_thread_id():
		stalls[what] = int(stalls.get(what, 0)) + 1
		made(StringName("спросили видеосервер: " + what))


## Забрать накопленное за кадр: [части, вставленное].
static func take() -> Array:
	var out := [_sum, _made]
	_sum = {}
	_made = {}
	return out


## Самые долгие кадры словами. frames - [[мс, [части, вставленное], ещё слова]...].
static func told(name: String, frames: Array, most := 4) -> void:
	var order := frames.duplicate()
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for f: Array in order.slice(0, most):
		var parts: Dictionary = f[1][0]
		var left: float = f[0]
		for k: StringName in parts:
			left -= 0.0 if ":" in String(k) else parts[k] / 1000.0
		var keys := parts.keys().filter(func(k: StringName) -> bool: return parts[k] >= 100)
		keys.sort_custom(func(a: StringName, b: StringName) -> bool: return parts[a] > parts[b])
		var made_: Dictionary = f[1][1]
		print("ДОЛГИЙ %s: %.1f мс = %s; движок и отложенное %.1f; вставлено: %s%s" % [name, f[0], ", ".join(keys.map(func(k: StringName) -> String: return "%s %.1f" % [k, parts[k] / 1000.0])), left, ", ".join(made_.keys().map(func(k: StringName) -> String: return "%s %d" % [k, made_[k]])), f[2] if f.size() > 2 else ""])


## Сколько каждая часть занимает в среднем за кадр: по самым долгим кадрам не видно, что считается всегда. frames - как у told.
static func mean(name: String, frames: Array, most := 60) -> void:
	var sum := {}
	var top := {}
	var hits := {}
	for f: Array in frames:
		for k: StringName in f[1][0]:
			var us := int(f[1][0][k])
			sum[k] = int(sum.get(k, 0)) + us
			top[k] = maxi(int(top.get(k, 0)), us)
			hits[k] = int(hits.get(k, 0)) + 1
	var keys := sum.keys()
	keys.sort_custom(func(a: StringName, b: StringName) -> bool: return sum[a] > sum[b])
	print("СРЕДНЕЕ %s, мкс на кадр (худший; в скольких кадрах из %d): %s" % [name, frames.size(), ", ".join(keys.slice(0, most).map(func(k: StringName) -> String: return "%s %d (%d; %d)" % [k, sum[k] / maxi(1, frames.size()), top[k], hits[k]]))])
