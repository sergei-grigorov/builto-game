extends SceneTree
## Печёт в game/assets/baked то, что на каждом телефоне вышло бы одинаковым, см. Baked. Запускает tools/bake.sh.
## Ключ --check только говорит, свежее ли запечённое.

const LONE: Array[String] = ["dinghy", "longboat", "boat", "sailboat", "sloop"]  # эти чертежи нужны и сами по себе, см. Shipwright.OWN

var _sizes := {}
var _bytes := {}  # вид -> сколько вышло
var _from := 0


func _initialize() -> void:
	G.tree = self
	if OS.get_cmdline_user_args().has("--check"):
		print("запечённое ", "свежее" if Baked.ok() else "устарело")
		quit(0 if Baked.ok() else 1)
		return
	Baked.live = true
	_from = Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(Baked.DIR)
	for f in DirAccess.get_files_at(Baked.DIR):
		DirAccess.remove_absolute(Baked.DIR + f)
	Items.setup()
	Recipes.setup()
	G.load_art()
	while not Quarter.warm(1000000):
		pass
	_ships()
	_boats()
	_houses()
	_store("index.bin", var_to_bytes({"key": Baked.key(), "version": Baked.version(), "sizes": _sizes}))
	var all := 0
	for k: String in _bytes:
		all += _bytes[k]
	print("запечено %d, %.1f МБ за %d с: %s" % [_sizes.size(), all / 1e6, (Time.get_ticks_msec() - _from) / 1000, _bytes])
	quit()


func _store(f: String, b: PackedByteArray) -> void:
	var out := FileAccess.open(Baked.DIR + f, FileAccess.WRITE)
	out.store_buffer(b)
	out.close()


func _put(name: String, v: Variant, drawn := false) -> void:
	var raw := var_to_bytes(Baked.pack(v))
	var b := raw.compress(FileAccess.COMPRESSION_ZSTD)
	_sizes[name] = [raw.size(), drawn, (v as Dictionary).keys() if name.begins_with("model/") else []]
	_bytes[name.get_slice("/", 0)] = int(_bytes.get(name.get_slice("/", 0), 0)) + b.size()
	_store(Baked.file(name), b)


func _ships() -> void:
	for k in LONE:
		_put("plan/" + k, Baked.fold_plan(Shipwright._draw(k, 3)))
	for k: String in Kinds.LIST:
		_put("plan/" + Traders.MARK + k, Baked.fold_plan(Whole.list(Kinds.order(k))))


func _boats() -> void:
	for k: String in Dinghy.KINDS + Dinghy.SHIPS:
		_put("boat/coat_" + k, Dinghy.coat(k), true)
	for k: String in Dinghy.KINDS + Dinghy.SHIPS:
		for near: bool in [true, false]:
			_put("boat/%s_%s" % [k, near], Boats.mesh(k, near), true)
	_put("boat/flipped", Dinghy.flipped(), true)
	_put("boat/whole", Squad.boat_mesh(), true)
	_put("boat/far", Squad.boat_far(), true)
	_put("boat/dolls", Skiff._figures(Skiff._benches()), true)
	_put("boat/mast", Skiff._mast(), true)
	_put("boat/floats", Skiff._floats(), true)


func _houses() -> void:
	# Четыре раскраски одного дома и пять укладов одной постройки лежат вместе: форма у них почти одна, и сжимается она один раз.
	var by := {}
	for id: String in Houses.BOOK:
		for i in 4:
			_kind(by, "h" + id, Houses.key_of(id, i))
	for k: String in Publics.T:
		for s: String in ["wood", "stone", "adobe", "tent"]:
			_kind(by, "p" + k, Publics.key_of(k, s))
	for g: String in by:
		var out := {}
		for key: String in by[g]:
			var list := Quarter.pieces(key)
			Quarter._ready_for(list)
			while not Quarter._ready_for(list):
				pass
			out[key] = [Quarter._make(key, list), Cover.of(list)]
		_put("model/" + g, out, true)


func _kind(by: Dictionary, g: String, key: String) -> void:
	var list: Array = by.get_or_add(g, [])
	if not key in list:
		list.append(key)
