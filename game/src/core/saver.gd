class_name Saver
extends RefCounted
## Сохранение мира в папку user://worlds/<имя>. Пишет во временный файл и заменяет - обрыв не портит мир.

const DIR := "user://worlds"

const NEW_WORLD := 6  # правила рельефа у новых миров: 1 - как в 1.0, 2 - пологие песчаные берега, 3 - материки, океаны и реки от моря до моря, 4 - пологие песчаные берега рек, 5 - прибрежные равнины и широкие долины, 6 - дно у речных берегов уходит полого

var path := ""


static func worlds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	DirAccess.make_dir_recursive_absolute(DIR)
	for d in DirAccess.get_directories_at(DIR):
		var f := "%s/%s/info.json" % [DIR, d]
		if FileAccess.file_exists(f):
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


static func erase(d: String) -> void:
	var p := "%s/%s" % [DIR, d]
	for f in DirAccess.get_files_at(p):
		DirAccess.remove_absolute(p + "/" + f)
	DirAccess.remove_absolute(p)


static func _text(p: String, s: String) -> bool:
	var f := FileAccess.open(p + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(s)
	f.close()
	return DirAccess.rename_absolute(p + ".tmp", p) == OK


func save() -> void:
	if path == "" or G.player == null:
		return
	var st := {
		"v": 1, "sky": G.sky.save(), "player": G.player.save(), "flora": G.flora.save(), "loose": G.loose.save(), "fires": G.fires.save(),
		"build": G.build.save(), "folk": G.folk.save(), "fauna": G.fauna.save(), "snares": G.snares.save(), "game": G.game.save(), "tips": G.hud.tips.save(), "trails": G.trails.save()}
	var chunks := {}
	for k: Vector3i in G.world.edited():
		chunks[k] = G.world.save_chunk(k)
	st.chunks = chunks
	st.ores = Ores.store()
	st.water = G.world.save_water()
	var f := FileAccess.open(path + "/world.tmp", FileAccess.WRITE)
	if f == null:
		G.say(Lang.t("Не получилось сохранить: нет места"), "bad")
		return
	var raw := var_to_bytes(st)
	f.store_32(raw.size())
	f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	f.close()
	if FileAccess.file_exists(path + "/world.bin"):
		DirAccess.rename_absolute(path + "/world.bin", path + "/world.old")
	DirAccess.rename_absolute(path + "/world.tmp", path + "/world.bin")
	_text(path + "/info.json", JSON.stringify({"name": G.world_name, "seed": G.seed_value, "at": Time.get_unix_time_from_system(), "day": G.sky.day() + 1, "v": G.rules}))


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
