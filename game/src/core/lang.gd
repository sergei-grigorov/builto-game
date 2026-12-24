class_name Lang
## Языки. Исходные надписи - русские, в lang/ru.txt по одной на строку; в lang/<код>.txt на той же строке перевод.
## Нет перевода - надпись останется русской. Язык берётся из настроек, а без них - с телефона.

const NAMES: Array = [["en", "English"], ["ru", "Русский"], ["uk", "Українська"], ["de", "Deutsch"], ["es", "Español"], ["fr", "Français"], ["it", "Italiano"], ["pt", "Português"], ["pl", "Polski"], ["tr", "Türkçe"], ["id", "Bahasa Indonesia"], ["nl", "Nederlands"], ["cs", "Čeština"], ["zh", "中文"], ["ja", "日本語"], ["ko", "한국어"]]
const DIR := "res://lang/"

static var code := ""
static var _tr: Dictionary = {}


## Языки, для которых есть перевод: [[код, название], ...].
static func all() -> Array:
	return NAMES.filter(func(q: Array) -> bool: return q[0] == "ru" or FileAccess.file_exists(DIR + str(q[0]) + ".txt"))


static func _has(k: String) -> bool:
	return all().any(func(q: Array) -> bool: return q[0] == k)


static func _start() -> void:
	code = "ru"
	if "--auto" in OS.get_cmdline_user_args() and not "--lang" in OS.get_cmdline_user_args():
		return  # прогоны ищут кнопки по русским названиям
	var want := OS.get_locale_language()
	var i := OS.get_cmdline_user_args().find("--lang")
	if i >= 0:
		want = OS.get_cmdline_user_args()[i + 1]
	elif FileAccess.file_exists(Options.PATH):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(Options.PATH))
		if d is Dictionary and str((d as Dictionary).get("lang", "")) != "":
			want = d.lang
	if want in ["be", "kk", "ky", "uz", "tg", "hy", "az"] and not _has(want):
		want = "ru"
	code = want if _has(want) else "en" if _has("en") else "ru"
	if code == "ru":
		return
	var a := FileAccess.get_file_as_string(DIR + "ru.txt").split("\n")
	var b := FileAccess.get_file_as_string(DIR + code + ".txt").split("\n")
	for k in mini(a.size(), b.size()):
		if a[k] != "" and b[k] != "":
			_tr[a[k].c_unescape()] = b[k].c_unescape()


static func t(s: String) -> String:
	if code == "":
		_start()
	return _tr.get(s, s)


## Перевести все надписи внутри таблицы. Ключи не трогаем.
static func deep(v: Variant) -> Variant:
	if v is String:
		return t(v)
	if v is Dictionary:
		var d := {}
		for k: Variant in v:
			d[k] = deep(v[k])
		return d
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return deep(x))
	return v


static func list(v: Array) -> Array[String]:
	var out: Array[String] = []
	for s: String in v:
		out.append(t(s))
	return out


static func rows(v: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.assign(v.map(func(x: Variant) -> Variant: return deep(x)))
	return out


static func table(v: Array) -> Array[Array]:
	var out: Array[Array] = []
	out.assign(v.map(func(x: Variant) -> Variant: return deep(x)))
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
