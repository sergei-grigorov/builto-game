class_name Lang
## Языки. Исходные надписи - русские, в lang/ru.txt по одной на строку; в lang/<код>.txt на той же строке перевод.
## Нет перевода - надпись останется русской. Язык берётся из настроек, а без них - с телефона.

const NAMES: Array = [["en", "English"], ["ru", "Русский"], ["uk", "Українська"], ["de", "Deutsch"], ["es", "Español"], ["fr", "Français"], ["it", "Italiano"], ["pt", "Português"], ["pl", "Polski"], ["tr", "Türkçe"], ["id", "Bahasa Indonesia"], ["nl", "Nederlands"], ["cs", "Čeština"], ["zh", "中文"], ["ja", "日本語"], ["ko", "한국어"]]
const DIR := "res://lang/"
const SAVED := "user://options.json"  # как в Options. Других классов здесь не звать: их таблицы переводятся, пока этот ещё грузится

static var code := ""
static var _tr: Dictionary = {}
static var _lock := Mutex.new()
static var _set := false
static var _made: Array[Array] = []  # [русская таблица, готовая]: при смене языка готовые переписываются на месте


## Языки, для которых есть перевод: [[код, название], ...].
static func all() -> Array:
	return NAMES.filter(func(q: Array) -> bool: return q[0] == "ru" or FileAccess.file_exists(DIR + str(q[0]) + ".txt"))


static func _has(k: String) -> bool:
	return all().any(func(q: Array) -> bool: return q[0] == k)


static func _start() -> void:
	code = "ru"
	_set = true
	if "--auto" in OS.get_cmdline_user_args() and not "--lang" in OS.get_cmdline_user_args():
		return  # прогоны ищут кнопки по русским названиям
	var want := OS.get_locale_language()
	var i := OS.get_cmdline_user_args().find("--lang")
	if i >= 0:
		want = OS.get_cmdline_user_args()[i + 1]
	elif FileAccess.file_exists(SAVED):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVED))
		if d is Dictionary and str((d as Dictionary).get("lang", "")) != "":
			want = d.lang
	if want in ["be", "kk", "ky", "uz", "tg", "hy", "az"] and not _has(want):
		want = "ru"
	_read(want if _has(want) else "en" if _has("en") else "ru")


## Сменить язык на ходу: и надписи, и готовые таблицы. Снаружи зовут Options.speak.
static func pick(k: String) -> void:
	if not _set:
		_start()
	if k == code or not _has(k):
		return
	# Таблицы со словами рабочие потоки читают без замка: пока их переписываем, пусть постоят.
	Mill.pause(func() -> void:
		_read(k)
		_again())


## То же, но не задержав кадра: словарь читает рабочий поток, а своей очереди переписать таблицы ждём, пока остальные доделают начатое.
## Судно в чертежах лепится секунду-другую, и столько же меню не слышало пальца. also - что ещё переписать за ту же остановку.
static func turn(k: String, also: Callable) -> void:
	if not _set:
		_start()
	if k == code or not _has(k):
		return
	var q := {}
	G.ask(q, "words", _parse.bind(k), false, false)
	while not q.has("words"):
		await G.tree.process_frame
	await Mill.lull(func() -> void:
		_adopt(k, q.words)
		_again()
		also.call())


static func _again() -> void:
	for q in _made:
		_renew(q[0], q[1])


static func _renew(from: Variant, to: Variant) -> void:
	var keys: Variant = (from as Dictionary).keys() if from is Dictionary else range((from as Array).size())
	if from is Array and (from as Array).size() != (to as Array).size():
		return
	for k: Variant in keys:
		if to is Dictionary and not (to as Dictionary).has(k):
			continue
		if from[k] is String:
			to[k] = t(from[k])
		elif from[k] is Dictionary or from[k] is Array:
			_renew(from[k], to[k])


## Чертежи и суда считают в рабочих потоках, и слова им нужны тоже. Поэтому новый словарь собираем в стороне и меняем разом под замком:
## иначе смена языка в меню выдёргивала таблицу из-под потока, который её читал, и игра падала.
static func _read(want: String) -> void:
	_adopt(want, _parse(want))


static func _parse(want: String) -> Dictionary:
	var fresh := {}
	if want != "ru":
		var a := FileAccess.get_file_as_string(DIR + "ru.txt").split("\n")
		var b := FileAccess.get_file_as_string(DIR + want + ".txt").split("\n")
		for k in mini(a.size(), b.size()):
			if a[k] != "" and b[k] != "":
				fresh[a[k].c_unescape()] = b[k].c_unescape()
	return fresh


static func _adopt(want: String, fresh: Dictionary) -> void:
	_lock.lock()
	var old := _tr  # прежний отпускаем уже без замка
	_tr = fresh
	code = want
	_lock.unlock()
	old = {}


static func t(s: String) -> String:
	if not _set:  # не code == "": строку читал бы поток, а главный в этот миг меняет её
		_start()
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		_lock.lock()
		var word: String = _tr.get(s, s)
		_lock.unlock()
		return word
	# Меняет словарь только главный поток: ему замок не нужен.
	_ru = s
	_to = _tr.get(s, s)
	return _to


static var _ru := ""  # что переводили последним и что вышло
static var _to := ""


## Русская строка, из которой только что вышла эта надпись. Разные слова в чужом языке порой совпадают, а русский ключ у каждого свой.
static func source(n: String) -> String:
	if n == _to or _to.contains("%") and _to.find("%") > 1 and n.begins_with(_to.left(_to.find("%"))):
		return _ru
	return n if code == "ru" else ""


## Перевести все надписи внутри таблицы. Ключи не трогаем.
static func deep(v: Variant) -> Variant:
	var out: Variant = _deep(v)
	if out is Dictionary or out is Array:
		_made.append([v, out])
	return out


static func _deep(v: Variant) -> Variant:
	if v is String:
		return t(v)
	if v is Dictionary:
		var d := {}
		for k: Variant in v:
			d[k] = _deep(v[k])
		return d
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return _deep(x))
	return v


static func list(v: Array) -> Array[String]:
	var out: Array[String] = []
	for s: String in v:
		out.append(t(s))
	_made.append([v, out])
	return out


static func rows(v: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.assign(v.map(func(x: Variant) -> Variant: return _deep(x)))
	_made.append([v, out])
	return out


static func table(v: Array) -> Array[Array]:
	var out: Array[Array] = []
	out.assign(v.map(func(x: Variant) -> Variant: return _deep(x)))
	_made.append([v, out])
	return out


## Начинается ли готовая надпись так же, как русская с этим началом. any - ищем в любом месте.
static func like(text: String, ru: String, any := false) -> bool:
	if text.contains(ru) if any else text.begins_with(ru):
		return true
	for k: String in _tr:
		if k.contains(ru) if any else k.begins_with(ru):
			var head := str(_tr[k]).get_slice("%", 0)
			if head.length() > 2 and text.begins_with(head):
				return true
	return false


## Название посреди фразы: со строчной, кроме немецкого, где существительные всегда с прописной.
static func low(s: String) -> String:
	return s if code == "de" else s.to_lower()


## С прописной только первая буква.
static func up(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)


static func plural(n: int, one: String, few: String, many: String) -> String:
	n = absi(n)
	match code:
		"ru", "uk":
			return one if n % 10 == 1 and n % 100 != 11 else few if n % 10 in [2, 3, 4] and not n % 100 in [12, 13, 14] else many
		"pl":
			return one if n == 1 else few if n % 10 in [2, 3, 4] and not n % 100 in [12, 13, 14] else many
		"cs":
			return one if n == 1 else few if n in [2, 3, 4] else many
		"fr", "pt":
			return one if n < 2 else many
	return one if n == 1 else many
