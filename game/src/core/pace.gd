class_name Pace
## Ход загрузки: какой этап сколько занял, какая доля работы уже сделана и какой кадр был самым долгим. Сколько весит этап, шкала
## помнит с прошлого раза на этом же телефоне: поэтому дощечки встают ровно, а не толпой в начале и по одной в конце.

const FILE := "user://pace.json"
const WORTH: Dictionary = {"модели": 2500.0, "сборка": 3000.0, "земля": 2500.0, "сетки": 2500.0, "краски": 4000.0, "лес": 800.0, "дома": 1200.0, "показ": 1200.0}  # мс, пока своих замеров нет

static var _book: Dictionary = {}
static var _key := ""
static var _plan: Array[String] = []  # этапы по порядку
static var _share: Dictionary = {}  # этап -> сделано, 0..1
static var _ends: Dictionary = {}  # этап -> на какой мс кончился
static var _from := 0
static var _last := 0
static var _long: Array = []  # [мс, на каком этапе]: кадры дольше LATE
static var _count := 0
static var on := false

const LATE := 60


static func begin(key: String, plan: Array[String]) -> void:
	if _book.is_empty() and FileAccess.file_exists(FILE):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		_book = d if d is Dictionary else {}
	_key = key
	_plan = plan
	_share = {}
	_ends = {}
	_long = []
	_steps = []
	_doing = ""
	_count = 0
	_from = Time.get_ticks_msec()
	_last = _from
	if not on:
		G.tree.process_frame.connect(_frame)
	on = true


static func _frame() -> void:
	var t := Time.get_ticks_msec()
	_count += 1
	if t - _last > LATE:
		_long.append([t - _last, stage() if _doing == "" else "%s, после дела: %s" % [stage(), _doing]])
	_last = t


## На каком этапе загрузка сейчас: первый, что не кончен.
static func stage() -> String:
	for k in _plan:
		if not _ends.has(k):
			return k
	return "показ"


## Сколько этого этапа сделано. Кончился один раз - кончился.
static func put(k: String, f: float) -> void:
	if not on or _ends.has(k) or not k in _plan:
		return
	_share[k] = maxf(float(_share.get(k, 0.0)), clampf(f, 0.0, 1.0))
	if f >= 1.0:
		_ends[k] = Time.get_ticks_msec() - _from


## Этап, который не посчитать: идёт по часам, но сам до конца не доходит.
static func guess(k: String) -> void:
	var since := 0
	for e: String in _ends:
		since = maxi(since, int(_ends[e]))
	put(k, minf(0.95, (Time.get_ticks_msec() - _from - since) / maxf(200.0, _worth(k))))


static var _steps: Array = []  # [мс, что делали]: дела загрузки дольше LATE, которые не разделить


static var _doing := ""  # последнее сделанное: по нему видно, отчего встал кадр, даже когда само дело коротко, а ждала отрисовка


static func step(what: String, ms: int) -> void:
	_doing = what
	if on and ms > LATE:
		_steps.append([ms, what])


static func _worth(k: String) -> float:
	return float((_book.get(_key, _book.get("last", {})) as Dictionary).get(k, WORTH.get(k, 1000.0)))


static func value() -> float:
	var all := 0.0
	var done := 0.0
	for k in _plan:
		var w := maxf(_worth(k), 50.0)
		all += w
		done += w * float(_share.get(k, 0.0))
	return done / maxf(all, 1.0)


## Мир показан: запомнить, сколько весил каждый этап, и сказать это в журнал.
static func finish() -> void:
	if not on:
		return
	on = false
	G.tree.process_frame.disconnect(_frame)
	var all := Time.get_ticks_msec() - _from
	var order := _ends.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return int(_ends[a]) < int(_ends[b]))
	var was := 0
	var mine := {}
	for k: String in order:
		mine[k] = int(_ends[k]) - was  # этапы идут и вместе: на счёт каждого - время, что ждали его одного
		was = _ends[k]
	if _book.size() > 20:
		_book.clear()
	for k: String in _book.get(_key, {}):
		if not mine.has(k):
			mine[k] = _book[_key][k]  # в этот раз этапа не было: его вес - с прошлого
	_book[_key] = mine
	if _key != "again":
		_book["last"] = mine
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_book))
	_long.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("ЗАГРУЗКА %s: %d мс, кадров %d; %s; самый долгий кадр %s, дольше %d мс %d: %s" % [_key, all, _count, ", ".join(order.map(func(k: String) -> String: return "%s %d" % [k, mine[k]])), ("%d мс (%s)" % _long[0]) if not _long.is_empty() else "короче %d мс" % LATE, LATE, _long.size(), _long.slice(0, 8)])
	if not _steps.is_empty():
		_steps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		print("ЗАГРУЗКА долгие дела: ", _steps.slice(0, 10).map(func(q: Array) -> String: return "%d мс %s" % q))
