extends RefCounted
## Живой просмотр: игра стоит на месте и ждёт приказов из <папка>/cmd (LIVE_DIR или /tmp/live). Строка: shot имя x y z dx dy dz (от костра деревни) | shaders |
## time t | put x y z | sec t | quit. После каждого - <папка>/done.

const FROM := "/home/claude/n/game/shaders/"

var _dir := OS.get_environment("LIVE_DIR") if OS.has_environment("LIVE_DIR") else "/tmp/live"


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var w: Dictionary = {}
	for q in G.folk.around(G.player.global_position, 6):
		if w.is_empty() and not q.get("wild", false):
			w = q
	Ages.hurry(w)
	await t.put(w.p + Vector3(6, 1.0, 6))
	await t.sec(9.0)
	var f: Vector3 = w.fire
	DirAccess.make_dir_recursive_absolute(_dir)
	print("ГОТОВ")
	var out := FileAccess.open(_dir + "/done", FileAccess.WRITE)
	out.store_string("готов")
	out.close()
	while true:
		await t.get_tree().process_frame
		if not FileAccess.file_exists(_dir + "/cmd"):
			Engine.max_fps = 3  # ждём приказа - не жжём процессор
			continue
		Engine.max_fps = 0
		var s := FileAccess.get_file_as_string(_dir + "/cmd")
		DirAccess.remove_absolute(_dir + "/cmd")
		for l in s.split("\n", false):
			var a := l.split(" ", false)
			match a[0]:
				"quit":
					return
				"time":
					G.sky.time = float(a[1])
					await t.sec(1.0)
				"sec":
					await t.sec(float(a[1]))
				"shaders":
					_shaders()
					await t.sec(0.3)
				"run":
					var g := GDScript.new()
					g.source_code = FileAccess.get_file_as_string(a[1])
					if g.reload() == OK:
						await g.new().go(t, f, Y)
				"models":
					_models()
					await t.sec(1.0)
				"put":
					await t.put(f + Vector3(float(a[1]), float(a[2]), float(a[3])))
				"shot":
					await Y._look(t, f + Vector3(float(a[2]), float(a[3]), float(a[4])), Vector3(float(a[5]), float(a[6]), float(a[7])), a[1])
		out = FileAccess.open(_dir + "/done", FileAccess.WRITE)
		out.store_string("ок")
		out.close()


## Свежие модели вместо старых прямо в стоящем мире: сетки те же, начинка новая.
func _models() -> void:
	var lib: MeshLibrary = ResourceLoader.load("res://assets/models/models.res", "", ResourceLoader.CACHE_MODE_IGNORE)
	var n := 0
	for i in lib.get_item_list():
		var old: ArrayMesh = G._models.get(lib.get_item_name(i))
		var now: ArrayMesh = lib.get_item_mesh(i)
		if old == null:
			G._models[lib.get_item_name(i)] = now
			continue
		old.clear_surfaces()
		for s in now.get_surface_count():
			old.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, now.surface_get_arrays(s), [], {}, now.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		n += 1
	print("подменено моделей ", n)


func _shaders() -> void:
	for ext in [".gdshaderinc", ".gdshader"]:
		for n in DirAccess.get_files_at(FROM):
			if not n.ends_with(ext):
				continue
			var r := load("res://shaders/" + n)
			var code := FileAccess.get_file_as_string(FROM + n)
			if r.code != code:
				r.code = code
			elif ext == ".gdshader":
				r.code = code + "\n"
