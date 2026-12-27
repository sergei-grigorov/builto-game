class_name Baked
## Что на каждом телефоне вышло бы одинаковым - чертежи судов и домов, сетки лодок и модели домов, - считает сборка, а игра берёт готовым.
## Печёт bake/bake.gd. Нет запечённого или оно от другого кода - игра считает сама, как и без него.

const DIR := "res://assets/baked/"
const SRC: Array[String] = ["res://src/build", "res://src/defs", "res://src/life"]

static var live := false  # считать самим: так просят выпечка и проверки
static var _sizes: Variant = null  # имя -> [сколько байт без сжатия, сетки ли это, что в связке], пусто - запечённого нет
static var _lock := Mutex.new()


## Готовое по имени, null - нет такого. part - только это из связки. Можно из рабочего потока.
static func take(name: String, part := "") -> Variant:
	return read(name, find(name, part), part)


## Прочесть то, что нашёл find. Рабочему потоку отдают уже найденное: пока до него дойдёт очередь, в настройках могут включить контуры.
static func read(name: String, q: Array, part := "") -> Variant:
	if q.is_empty():
		return null
	var raw := FileAccess.get_file_as_bytes(DIR + file(name)).decompress(q[0], FileAccess.COMPRESSION_ZSTD)
	if raw.size() != q[0]:
		push_error("запечённое не читается: " + name)
		return null
	var got: Variant = bytes_to_var(raw)
	if part != "" and got.get(part) == null:
		push_error("в связке нет вещи: %s, %s" % [name, part])
	return unpack(got if part == "" else got.get(part))


## Есть ли готовое: пусто - нет. Ответ годится для read.
static func find(name: String, part := "") -> Array:
	if live:
		return []
	_lock.lock()
	if _sizes == null:
		_sizes = _index()
	var q: Array = _sizes.get(name, [])
	_lock.unlock()
	if q.is_empty() or part != "" and not part in q[2] or q[1] and G.opt.get("ink", false):
		return []  # контуру нужны свои нормали, в готовых сетках их нет
	return q


## Сетка, которую в сборке уже слепили; нет - лепим на месте.
static func mesh(name: String, make: Callable) -> ArrayMesh:
	var got: Variant = take(name)
	return got if got != null else make.call()


## Детали чертежа, пусто - нет такого.
static func plan(name: String) -> Array:
	var got: Variant = take("plan/" + name)
	return open_plan(got) if got != null else []


static func ok() -> bool:
	_lock.lock()
	if _sizes == null:
		_sizes = _index()
	var n: int = _sizes.size()
	_lock.unlock()
	return n > 0


static func file(name: String) -> String:
	return name.replace("/", "_") + ".bin"


## Перечень запечённого. В папке проекта сверяем с исходниками, в пакете их уже нет - сверяем номер сборки.
static func _index() -> Dictionary:
	if not FileAccess.file_exists(DIR + "index.bin"):
		return {}
	var q: Dictionary = bytes_to_var(FileAccess.get_file_as_bytes(DIR + "index.bin"))
	return q.sizes if q.key == (key() if OS.has_feature("editor") else str(q.key)) and q.version == version() else {}


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## Отпечаток всего, от чего зависит запечённое.
static func key() -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	for d in SRC:
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gd"):
				h.update(f.to_utf8_buffer())
				h.update(FileAccess.get_file_as_bytes(d + "/" + f))
	for f: String in ["res://src/core/g.gd", "res://src/core/baked.gd", "res://bake/bake.gd", "res://assets/models/models.res"]:
		h.update(FileAccess.get_md5(f).to_utf8_buffer())
	return h.finish().hex_encode()


# --- укладка


## Сетки внутри словарей и списков - их поверхностями, как они лежат у движка.
static func pack(v: Variant) -> Variant:
	if v is ArrayMesh:
		return {"~mesh": v.get("_surfaces"), "tone": v.get_meta("tone") if v.has_meta("tone") else null}
	if v is Array:
		return (v as Array).map(pack)
	if v is Dictionary:
		var out := {}
		for k: Variant in v:
			out[k] = pack(v[k])
		return out
	return v


static func unpack(v: Variant) -> Variant:
	if v is Dictionary and v.has("~mesh"):
		var m := ArrayMesh.new()
		m.set("_surfaces", v["~mesh"])
		if v.tone != null:
			m.set_meta("tone", v.tone)
		return m
	if v is Array:
		for i in v.size():
			if v[i] is Array or v[i] is Dictionary:
				v[i] = unpack(v[i])
	elif v is Dictionary:
		for k: Variant in v:
			if v[k] is Array or v[k] is Dictionary:
				v[k] = unpack(v[k])
	return v


## Чертёж столбцами: слова один раз, числа подряд - так он втрое меньше.
static func fold_plan(list: Array) -> Array:
	var words := []
	var at := {}
	var item := PackedInt32Array()
	var xf: Array[Transform3D] = []
	var size := PackedVector3Array()
	var data := {}  # поле -> [у каких деталей, что там]
	for p: Build.Piece in list:
		if not at.has(p.item):
			at[p.item] = words.size()
			words.append(p.item)
		for k: Variant in p.data:
			if not data.has(k):
				data[k] = [PackedInt32Array(), []]
			data[k][0].append(item.size())
			data[k][1].append(p.data[k])
		item.append(at[p.item])
		xf.append(p.xf)
		size.append(p.size)
	return [words, item, xf, size, data]


static func open_plan(q: Array) -> Array:
	var out := []
	for i in (q[1] as PackedInt32Array).size():
		out.append(Shipwright._piece(q[0][q[1][i]], q[2][i], q[3][i], {}))
	for k: Variant in q[4]:
		var who: PackedInt32Array = q[4][k][0]
		var what: Array = q[4][k][1]
		for i in who.size():
			(out[who[i]] as Build.Piece).data[k] = what[i]
	return out
