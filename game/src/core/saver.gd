class_name Saver
extends RefCounted
## Сохранение мира в папку user://worlds/<имя>. Пишет во временный файл и заменяет - обрыв не портит мир.

const DIR := "user://worlds"

const NEW_WORLD := 8  # правила рельефа у новых миров: 1 - как в 1.0, 2 - пологие песчаные берега, 3 - материки, океаны и реки от моря до моря, 4 - пологие песчаные берега рек, 5 - прибрежные равнины и широкие долины, 6 - дно у речных берегов уходит полого, 7 - тонкая корка у входов в пещеры осыпалась, 8 - у соседних деревень разные имена

var path := ""


static func worlds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	DirAccess.make_dir_recursive_absolute(DIR)
	for d in DirAccess.get_directories_at(DIR):
		var f := "%s/%s/info.json" % [DIR, d]
		if d.ends_with(".gone"):
			G.job(func() -> void: _wipe("%s/%s" % [DIR, d]), false, Vector3.INF, false)  # в прошлый раз не успели
		elif FileAccess.file_exists(f):
			var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(f))
			if j is Dictionary:
				j.dir = d
				out.append(j)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.get("at", 0) > b.get("at", 0))
	return out


static func create(name: String, seed_v: int) -> String:
	var d := "w%d" % int(Time.get_unix_time_from_system() * 10.0)
	DirAccess.make_dir_recursive_absolute("%s/%s" % [DIR, d])
	_text("%s/%s/info.json" % [DIR, d], JSON.stringify({"name": name, "seed": seed_v, "at": Time.get_unix_time_from_system(), "day": 1, "v": NEW_WORLD}))
	return d


## Из списка мир пропадает сразу, а сами файлы рабочий поток удаляет следом: на телефоне десятки мегабайт уходят не мгновенно.
static func erase(d: String) -> void:
	var p := "%s/%s" % [DIR, d]
	var gone := "%s/%s.gone" % [DIR, d]
	if DirAccess.rename_absolute(p, gone) != OK:
		gone = p
	DirAccess.remove_absolute(gone + "/info.json")
	G.job(func() -> void: _wipe(gone), false, Vector3.INF, false)


static func _wipe(p: String) -> void:
	for f in DirAccess.get_files_at(p):
		DirAccess.remove_absolute(p + "/" + f)
	DirAccess.remove_absolute(p)


static func _text(p: String, s: String) -> bool:
	if not _put(p + ".tmp", s.to_utf8_buffer()):
		DirAccess.remove_absolute(p + ".tmp")
		return false
	return DirAccess.rename_absolute(p + ".tmp", p) == OK


## Записать мир сейчас же: выход, сон, кнопка в меню, игру свернули.
func save() -> void:
	if path == "" or G.player == null:
		return
	_soon = false
	_num += 1
	if not _write(path, "/world.tmp", _num, _take(), _info()):
		_failed()


## Записать мир, не задержав кадра: детали построек кодируются загодя понемногу, остальное - разом в одном кадре, чтобы ничего
## не пропало и не удвоилось, а сжатие и диск достаются рабочему потоку.
func soon() -> void:
	if path != "" and G.player != null:
		_soon = true


## Каждый кадр, пока запись готовится. Прошлая ещё ложится на диск - эта ждёт своей очереди.
func step() -> void:
	if not _soon or _busy:
		return
	var u := Time.get_ticks_usec()
	var ready_ := G.build.rows_step(G.spare(1000))
	G.spent(u)
	if not ready_:
		return
	_soon = false
	if path == "":
		return
	_num += 1
	_busy = true
	var to := path
	var num := _num
	var parts := _take()
	var info := _info()
	G.job(func() -> void: _done.call_deferred(_write(to, "/world.part", num, parts, info)), false, Vector3.INF, false)


static var _num := 0  # какая запись по счёту
static var _last: Dictionary = {}  # папка мира -> какая запись уже на диске: опоздавшая не ложится поверх свежей
static var _lock := Mutex.new()  # держат, только пока меняют имена файлов: главный поток не ждёт рабочего
static var _busy := false  # рабочий поток пишет
var _soon := false


static func _done(ok: bool) -> void:
	_busy = false
	if not ok:
		_failed()


static func _failed() -> void:
	if G.hud:
		G.say(Lang.t("Не получилось сохранить: нет места"), "bad")


static func _info() -> String:
	return JSON.stringify({"name": G.world_name, "seed": G.seed_value, "at": Time.get_unix_time_from_system(), "day": G.sky.day() + 1, "v": G.rules})


## Снимок мира: имя части -> её байты. Живых ссылок в нём нет, поэтому дальше с ним работает кто угодно.
## Постройки - готовыми кусками, см. Build.rows.
static func _take() -> Dictionary:
	var out := {"v": var_to_bytes(1), "folk": var_to_bytes(G.folk.save())}  # деревни первыми: перед записью они доделывают снос
	for q: Array in [["sky", G.sky], ["player", G.player], ["flora", G.flora], ["loose", G.loose], ["fires", G.fires], ["fauna", G.fauna], ["snares", G.snares], ["game", G.game], ["tips", G.hud.tips], ["trails", G.trails]]:
		out[q[0]] = var_to_bytes(q[1].save())
	var chunks := {}
	for k: Vector3i in G.world.edited():
		chunks[k] = G.world.save_chunk(k)
	out.chunks = var_to_bytes(chunks)
	out.ores = var_to_bytes(Ores.store())
	out.water = var_to_bytes(G.world.save_water())
	out.build = G.build.rows()
	return out


## Те же байты, что дал бы var_to_bytes от всего словаря: прежние записи и новые читаются одинаково.
static func pack(parts: Dictionary) -> PackedByteArray:
	var raw := var_to_bytes({})
	raw.encode_u32(4, parts.size())
	for k: String in parts:
		raw.append_array(var_to_bytes(k))
		if parts[k] is PackedByteArray:
			raw.append_array(parts[k])
			continue
		var head := var_to_bytes([])
		head.encode_u32(4, parts[k][0])
		raw.append_array(head)
		for i in range(1, (parts[k] as Array).size()):
			raw.append_array(parts[k][i])
	return raw


## Записать снимок в папку to через временный файл tmp: у главного потока и у рабочего они разные. Прежняя запись остаётся, пока
## новая не легла целиком. false - не вышло, на диске то, что было.
static func _write(to: String, tmp: String, num: int, parts: Dictionary, info: String) -> bool:
	var raw := pack(parts)
	var b := PackedByteArray([0, 0, 0, 0])
	b.encode_u32(0, raw.size())
	b.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	var ok := _put(to + tmp, b)
	_lock.lock()
	var late := num < int(_last.get(to, 0))
	if ok and not late:
		if FileAccess.file_exists(to + "/world.bin"):
			DirAccess.rename_absolute(to + "/world.bin", to + "/world.old")
		ok = DirAccess.rename_absolute(to + tmp, to + "/world.bin") == OK
		if ok:
			_last[to] = num
			_text(to + "/info.json", info)
	_lock.unlock()
	if late or not ok:
		DirAccess.remove_absolute(to + tmp)
	return ok or late


## Файл целиком. Нехватка места всплывает и при закрытии, поэтому длину сверяем с диска.
static func _put(p: String, b: PackedByteArray) -> bool:
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		return false
	var ok := f.store_buffer(b)
	f.close()
	return ok and FileAccess.get_size(p) == b.size()


func read() -> Dictionary:
	for n: String in ["/world.bin", "/world.old"]:
		if not FileAccess.file_exists(path + n):
			continue
		var b := FileAccess.get_file_as_bytes(path + n)
		if b.size() < 8:
			continue
		var raw := b.slice(4).decompress(b.decode_u32(0), FileAccess.COMPRESSION_ZSTD)
		var st: Variant = bytes_to_var(raw) if not raw.is_empty() else null
		if st is Dictionary and st.has("player"):
			return st
	return {}


func shot() -> void:
	if path == "":
		return
	var im := G.tree.root.get_texture().get_image()
	if im:
		im.resize(480, int(480.0 * im.get_height() / im.get_width()), Image.INTERPOLATE_BILINEAR)
		im.save_jpg(path + "/shot.jpg", 0.8)
