extends RefCounted
## Из чего складывается кадр: вызовы и треугольники по видам вещей. Буквы: p - набережная каменного города, c - суда по одному на глубокой воде,
## k - снимки. К ним: u - что нарисовано под сплошной землёй, m - площадь, улица и город с высоты, v - вызовы по видам, f - ещё и по частям, s - что можно слить. Город на средних: pmvfs. Время остановлено, вид прячем по одному и смотрим, насколько полегчал кадр, поэтому числа не зависят от скорости машины.

var T: Node
var _letters := ""


func run(t: Node, seed_v: int) -> void:
	T = t
	var D: RefCounted = load("res://tests/run_dockside.gd").new()
	if OS.get_cmdline_user_args().size() > 3 and OS.get_cmdline_user_args()[3].contains("i"):
		await _signs()
		return
	seed(seed_v)
	await t.begin(seed_v)
	seed(seed_v)
	D.T = t
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.36
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "p"
	_letters = only
	if only.contains("2"):
		G.opt.quality = 2
		Options.smooth(2)
		G.sky.apply_quality()
		Lens.share = 0.75
		Lens.fit()
	if only.contains("c"):
		await _alone()
	if only.contains("p"):
		var w: Dictionary = await D._city()
		if w.is_empty():
			return
		if not only.contains("m") or only.contains("t"):
			await _port(w)
		if only.contains("m"):
			await _town(w)


func _face(p: Vector3, to: Vector3) -> void:
	var P: Player = G.player
	P.set_physics_process(false)
	P.global_position = p
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	var d := to - p
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = -0.05


## Улица, рынок и город с высоты.
func _town(w: Dictionary) -> void:
	var c: Vector3 = w.fire
	for q: Array in [["площадь", Vector3(9, 1.6, 9), Vector3(0, 1.0, 0)], ["улица", Vector3(24, 1.6, 3), Vector3(60, 1.6, 10)], ["с высоты", Vector3(60, 38, 60), Vector3(0, 0, 0)]]:
		var p: Vector3 = c + q[1]
		p.y = maxf(p.y, G.world.top(p.x, p.z) + 1.6)
		var to: Vector3 = c + q[2]
		_face(p, to)
		G.player.pitch = asin((to - p).normalized().y) if q[1].y > 9.0 else -0.05
		await T.sec(20.0)
		await _covered()
		G.sky.time = floorf(G.sky.time) + 0.45
		await _still(q[0], true)


## Дождаться заслонов земли: пока их нет, рисуются пещеры под ногами, и два прогона с разной скоростью не сравнить.
func _covered() -> void:
	var was: int = G.terrain.bare()
	var since := Time.get_ticks_msec()
	while G.terrain.bare() > 0 and Time.get_ticks_msec() - since < 90000:
		await T.get_tree().process_frame
	print("   земля: без заслона было %d кусков, стало %d за %.1f с; на перекраску ждут %d" % [was, G.terrain.bare(), (Time.get_ticks_msec() - since) / 1000.0, G.terrain._again.size()])


## Скала и руда: сколько граней нарисовано и какая их доля под сплошной землёй. Под землёй - ниже верхней земли в той же точке на полметра,
## поэтому своды у входа в пещеру и под навесом скалы тоже попадают в счёт. Нарисованное узнаём, пряча куски по одному.
func _below() -> void:
	var sums := {}  # вид -> [кусков, нарисовано кусков, граней, из них под землёй]
	var deep := []
	for k: Vector3i in G.terrain._chunks:
		var c: Dictionary = G.terrain._chunks[k]
		for e: Dictionary in [c] + c.parts.values():
			var land := e.mi as MeshInstance3D
			if land == null or not land.is_visible_in_tree():
				continue
			var list := {}
			if (land.mesh.get_meta("mats") as Array).has("rock"):
				list["скала"] = land
			for n: Node in land.get_children():
				if n is MeshInstance3D and (n as MeshInstance3D).material_override == G.mat("solid"):
					list["руда"] = n
			for name: String in list:
				var g: MeshInstance3D = list[name]
				var row: Array = sums.get_or_add(name, [0, 0, 0, 0.0])
				row[0] += 1
				var a: Array = await _now()
				_see([g], false)
				var b: Array = await _now()
				_see([g], true)
				var drawn := maxi(0, a[1] - b[1])
				if a[0] - b[0] <= 0 or drawn == 0:
					continue
				var part := _sunk(g)
				row[1] += 1
				row[2] += drawn
				row[3] += drawn * part
				if part > 0.9:
					deep.append("%s %s, до глаз %.0f м, заслон %s: %.1f тыс" % [name, g.global_position.round(), (g.global_transform * g.get_aabb()).get_center().distance_to(G.player.global_position), e.get("cover") != null, drawn / 1000.0])
	for name: String in sums:
		var r: Array = sums[name]
		print("   под землёй, %s: кусков %d, нарисовано %d, %.1f тыс граней, из них под сплошной землёй %.1f тыс" % [name, r[0], r[1], r[2] / 1000.0, r[3] / 1000.0])
	for s: String in deep:
		print("      целиком внизу: ", s)


## Доля граней сетки, над которыми есть земля.
func _sunk(g: MeshInstance3D) -> float:
	var all := 0
	var low := 0
	for i in g.mesh.get_surface_count():
		var a := g.mesh.surface_get_arrays(i)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var t: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for j in range(0, t.size() - 2, 12):
			var p := g.global_transform * ((v[t[j]] + v[t[j + 1]] + v[t[j + 2]]) / 3.0)
			all += 1
			low += int(p.y < G.world.top(p.x, p.z) - 0.5)
	return float(low) / maxi(1, all)


func _port(w: Dictionary) -> void:
	var f := G.arr_xf(w.port.xf)
	var p := f * Vector3(0, 0, 4.0)
	p.y = maxf(G.world.top(p.x, p.z), G.world.water_level(p.x, p.z)) + 1.2
	_face(p, f * Vector3(0, 0, -30.0))
	for i in 3:
		await T.sec(15.0)
		G.sky.time = floorf(G.sky.time) + 0.45
		_face(p, f * Vector3(0, 0, -30.0))
		if i == 2:
			await _raw()
		await _still("порт %d с" % ((i + 1) * 15), i == 2)


## Что показал бы счётчик движка в случайный миг: снимок теней идёт не каждый кадр, и сумма скачет.
func _faces() -> void:
	var vp := T.get_viewport().get_viewport_rid()
	var n := func() -> int: return RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	for c: Node in G.hud.pad.get_children():
		if not c is CanvasItem or not c.visible:
			continue
		await _now()
		var a: int = n.call()
		c.visible = false
		await _now()
		print("   слой %s: %d вызовов" % [str(c.fn.get_method()) if "fn" in c else c.name, a - int(n.call())])
		c.visible = true


func _raw() -> void:
	var got := {}
	for i in 40:
		await RenderingServer.frame_post_draw
		var k := "%d / %d тыс" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000]
		got[k] = int(got.get(k, 0)) + 1
	print("   сорок кадров подряд, вызовы / треугольники: ", got)


func _alone() -> void:
	var D: RefCounted = load("res://tests/run_dockside.gd").new()
	var c := G.player.global_position
	var at := Vector3.INF
	for r: float in [300.0, 500.0, 800.0, 1200.0]:
		for i in 24:
			var p := c + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * r
			if at == Vector3.INF and Dockside._floats(p, 0.0, 60.0, 8.0) and Dockside._floats(p, PI * 0.5, 60.0, 8.0):
				at = Vector3(p.x, G.world.water_level(p.x, p.z), p.z)
	for k: String in ["brig", "galleon", "indiaman3", "liner74", "liner1"]:
		if not Shipwright.PLANS.has(k):
			continue
		var far := maxf(1.0, float(Shipwright.PLANS[k].l) / 24.0)
		_face(at + Vector3(20, 4, 14) * far, at)
		await T.sec(4.0)
		var s := Shipwright.spawn(k, Transform3D(Basis.IDENTITY, at + Vector3(0, float(Dockside.LINE.get(k, 0.5)), 0)), 3)
		s.freeze = true
		await T.sec(8.0)
		G.sky.time = floorf(G.sky.time) + 0.45
		await _still("судно %s" % k, true, s)
		var decks: Array = Shipwright.PLANS[k].decks
		print("   пушек %d, деталей %d" % [s.parts.filter(func(p: Build.Piece) -> bool: return p.item == "cannon").size(), s.parts.size()])
		for i: int in [decks.size() - 1, decks.size() / 2, 0]:
			_face(s.global_transform * Vector3(0.9, float(decks[i]) + 0.2, 3.0), s.global_transform * Vector3(0, float(decks[i]) + 1.6, -6.0))
			await T.sec(3.0)
			await _still("%s палуба %d" % [k, i], true, s)
		s.lost = true
		s.queue_free()


func _kind(n: Node) -> String:
	var way: Array[String] = []
	var q := n
	while q and q != T and q != T.get_tree().root:
		var s: Script = q.get_script()
		if s:
			var c := str(s.get_global_name())
			if c == "":
				c = s.resource_path.get_file().get_basename()
			if c == "":
				c = "внутр"
			way.push_front(c)
		q = q.get_parent()
	if way.has("Game"):
		way.erase("Game")
	return "/".join(way.slice(0, 2)) if not way.is_empty() else "?"


func _fine(n: GeometryInstance3D) -> String:
	for t: Quarter.Town in G.folk.quarter.towns.values():
		if t.yards.values().any(func(c: Dictionary) -> bool: return is_same(c.node, n)):
			return "дальние дома двора"
		if t.mm.values().has(n):
			for name: String in t.mm:
				if t.mm[name] == n and name.contains("#"):
					return "дома, куча %s" % {"1": "простых", "2": "огней", "3": "дальних", "4": "теней"}.get(name.get_slice("#", 1).left(1), "?")
	var m: Mesh = null
	if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
		m = (n as MultiMeshInstance3D).multimesh.mesh
	elif n is MeshInstance3D:
		m = (n as MeshInstance3D).mesh
	var name := ""
	if m:
		name = m.resource_name
		if name == "":
			for k: Variant in G._models:
				if G._models[k] == m:
					name = str(k)
					break
	var par := n.get_parent()
	if par is Vehicle:
		for k: String in par._mm:
			if par._mm[k] == n:
				return "деталь " + k.get_slice("@", 0)
		for k: int in par._forms:
			for g: float in par._forms[k].n:
				var i: int = (par._forms[k].n[g] as Array).find(n)
				if i >= 0:
					return "корпус %s %s" % ["борт" if g <= -99.0 else "палуба %.1f" % g, ["близко", "вдали", "", "средняя"][i]]
	if name == "":
		# Земля и общие сетки без имени: различаем по краске.
		var coat := n.material_override
		if coat == null and n is MeshInstance3D and m and m.get_surface_count() > 0:
			coat = (n as MeshInstance3D).get_active_material(0)
		for k: Variant in G._mats:
			if coat != null and G._mats[k] == coat:
				return "краска %s, частей %d" % [k, m.get_surface_count() if m else 0]
	return name if name != "" else str(n.name).get_slice("@", 1 if str(n.name).begins_with("@") else 0)


func _now() -> Array:
	# Снимок теней идёт не каждый кадр: делаем его каждый раз сами.
	G.sky._shade.fresh()
	await RenderingServer.frame_post_draw
	G.sky._shade.fresh()
	await RenderingServer.frame_post_draw
	var out := []
	for v: RID in [Lens.view().get_viewport_rid(), G.sky._shade.get_viewport_rid()]:  # мир рисует окно Lens, у корня трёхмерного нет
		for k in [RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME]:
			out.append(RenderingServer.viewport_get_render_info(v, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, k))
	for i in 2:  # снимок неподвижного - тоже тени
		out[2 + i] += RenderingServer.viewport_get_render_info(G.sky._shade._still.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, [RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME][i])
	return out


func _still(what: String, deep := false, only: Node = null) -> void:
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE  # иначе игра наследует от нас «всегда» и на паузе живёт дальше
	T.get_tree().paused = true
	Engine.time_scale = 0.0  # и вода с листвой тоже стоят
	for i in 3:
		await RenderingServer.frame_post_draw
	var all: Array = await _now()
	print("== %s: картинка %d вызовов %d тыс, тени %d вызовов %d тыс; людей %d" % [what, all[0], all[1] / 1000, all[2], all[3] / 1000, G.folk.people.size()])
	for v: Node in G.game.vehicles.get_children():
		if v is Vehicle:
			print("   судно %s: деталей %d, до глаз %.0f м, наклон %.2f, видно %s" % [v.name, v.parts.size(), v.global_position.distance_to(G.player.global_position), v.global_basis.y.y, v.visible])
	for q: Dictionary in G.folk.harbor.trips:
		if is_instance_valid(q.get("ship")):
			print("   рейс %s: %s %s, до глаз %.0f м" % [q.get("plan", "?"), q.get("leg", "?"), q.get("slot", "?"), (q.ship as Node3D).global_position.distance_to(G.player.global_position)])
	await T.shot("sp_%s_%s" % [OS.get_environment("TAG"), what.replace(" ", "_")])
	print("   из них плоского на экране: %d вызовов" % RenderingServer.viewport_get_render_info(T.get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
	var why := {}
	for q: Variant in G.build.parts.values():
		if q.node is Fitted and q.node.is_visible_in_tree():
			var k := "%s краска %s открыто %s углов %d поодаль %s подробность %d" % [q.item, q.data.has("paint"), q.data.get("open", false), q.data.poly.size(), not q.node.afar().is_empty(), G.build._regions[q.rk].lod]
			why[k] = int(why.get(k, 0)) + 1
	print("   окна и двери своими узлами: ", why)
	if deep and _letters.contains("h"):
		await _faces()
	if deep and _letters.contains("t"):
		await _twin(what)
	if deep and _letters.contains("l"):
		var one: Array = await _pic()
		var own := Lens.view().mesh_lod_threshold
		print("   порог ступеней сейчас %.2f" % own)
		for k: float in [1.0, 1.5, 2.0, 3.0]:
			Lens.view().mesh_lod_threshold = k  # у корня мира нет
			var q: Array = await _now()
			print("   порог ступеней %.1f: %d вызовов %d тыс, тени %d тыс" % [k, q[0], q[1] / 1000, q[3] / 1000])
			_diff("%s ступени %.1f" % [what, k], one[0], (await _pic())[0])
		Lens.view().mesh_lod_threshold = own
	if deep and _letters.contains("g"):
		await _ground(what)
	if deep and _letters.contains("u"):
		await _below()
	if deep and _letters.contains("q"):
		await _houses(what)
	if deep and _letters.contains("s"):
		_merge(only)
	if deep and _letters.contains("v"):
		var by := {}
		var part := {}
		for n: Node in T.get_tree().root.find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			if not g.is_visible_in_tree():
				continue
			var k := _kind(g)
			(by.get_or_add(k, []) as Array).append(g)
			if k.contains("Vehicle") or only == null:
				(part.get_or_add(k + " > " + _fine(g), []) as Array).append(g)
		await _table("виды", by, all, 0)
		if _letters.contains("f"):
			await _table("части", part, all, 3)
	Engine.time_scale = 1.0
	T.get_tree().paused = false


## Что из видимого можно рисовать меньшим числом вызовов. Одинаковое - та же сетка, краска и свои числа: такое кладётся в одно множество, и
## картинка та же до точки. Одной краски - разные сетки: их пришлось бы сращивать, а рисунок, что лежит по самой детали, при этом едет.
## Заслонённое здесь не вычтено, поэтому вызовов больше, чем в таблице видов.
func _merge(only: Node) -> void:
	var cam := T.get_viewport().get_camera_3d()
	var sides := cam.get_frustum()
	var rows := {}  # вид -> [узлов, вызовов, {одинаковое}, {краски}, узлов на одну вещь]
	var men := {}  # человек -> [вызовов, из них в тенях]
	for n: Node in T.get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		var many := (g as MultiMeshInstance3D).multimesh if g is MultiMeshInstance3D else null
		var m: Mesh = many.mesh if many else (g as MeshInstance3D).mesh if g is MeshInstance3D else null
		if m == null or not g.is_visible_in_tree() or many and many.instance_count == 0 or only != null and not only.is_ancestor_of(g):
			continue
		var calls := m.get_surface_count()
		var dark := (g.layers & (Shade.LAYER | Shade.LIVE)) != 0
		var lit := (g.layers & cam.cull_mask & ~(Shade.LAYER | Shade.LIVE)) != 0
		var box := g.global_transform * g.get_aabb()
		for s: Plane in sides:
			lit = lit and s.distance_to(box.get_support(-s.normal)) <= 0.0
		var far := cam.global_position.distance_to(g.global_position)
		lit = lit and (g.visibility_range_end <= 0.0 or far < g.visibility_range_end) and far >= g.visibility_range_begin
		var q: Node = g
		while q != null and not q is Person:
			q = q.get_parent()
		if q != null:
			var had: Array = men.get_or_add(q, [0, 0])
			had[0] += calls if lit else 0
			had[1] += calls if dark else 0
		if not lit:
			continue
		var coats := []
		for i in calls:
			var c: Material = g.material_override if g.material_override else (g as MeshInstance3D).get_active_material(i) if g is MeshInstance3D else m.surface_get_material(i)
			coats.append(c.get_instance_id() if c else 0)
		var own := []
		for p: Dictionary in g.get_property_list():
			if (p.name as String).begins_with("instance_shader_parameters/"):
				own.append([p.name, g.get(p.name)])
		var row: Array = rows.get_or_add(_kind(g), [0, 0, {}, {}, 0])
		row[0] += 1
		row[1] += calls
		row[2][hash([m.get_instance_id(), coats, own])] = calls
		row[4] += int(many != null and many.instance_count == 1)
		for c: int in coats:
			row[3][c] = true
	print("-- слить: вид, узлов, вызовов, останется, если одинаковое - одним множеством, красок, множеств из одной вещи")
	var keys := rows.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return rows[a][1] > rows[b][1])
	for k: String in keys:
		var r: Array = rows[k]
		if r[1] > 2:
			print("   | %s | %d | %d | %d | %d | %d" % [k, r[0], r[1], (r[2] as Dictionary).values().reduce(func(a: int, b: int) -> int: return a + b, 0), r[3].size(), r[4]])
	var seen := men.values().filter(func(a: Array) -> bool: return a[0] > 0)
	if not seen.is_empty():
		var sum := [0, 0]
		for a: Array in seen:
			sum[0] += a[0]
			sum[1] += a[1]
		print("   людей на виду %d: на человека %.1f вызова, в тенях ещё %.1f" % [seen.size(), 1.0 * sum[0] / seen.size(), 1.0 * sum[1] / seen.size()])


func _see(list: Array, on: bool) -> void:
	for g: Variant in list:
		if is_instance_valid(g):
			RenderingServer.instance_set_visible((g as GeometryInstance3D).get_instance(), on)


func _table(what: String, by: Dictionary, all: Array, least: int) -> void:
	var rows := []
	for k: String in by:
		# Мир и на паузе дышит (земля догружается, птицы), поэтому сверяем с кадром до и после.
		all = await _now()
		_see(by[k], false)
		var q: Array = await _now()
		_see(by[k], true)
		var two: Array = await _now()
		var d := range(4).map(func(i: int) -> int: return (all[i] + two[i]) / 2 - q[i])
		if absi(d[0]) + absi(d[2]) > least or d[1] + d[3] > 1500:
			rows.append([k, by[k].size(), d])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[2][1] + a[2][3] > b[2][1] + b[2][3])
	print("-- %s: узлов, вызовов, тыс треугольников, в тенях вызовов, тыс" % what)
	for r: Array in rows:
		print("   | %s | %d | %d | %.1f | %d | %.1f" % [r[0], r[1], r[2][0], r[2][1] / 1000.0, r[2][2], r[2][3] / 1000.0])


## Тот же застывший кадр двумя способами: тени построек по-новому, одной сеткой на участок, и по-старому, по сетке на вид детали.
func _twin(what: String) -> void:
	var B: Build = G.build
	var cam: Camera3D = G.sky._shade._cam
	var a := await _pic()
	var ca: Array = await _now()
	a = await _pic()
	var old: Array[Node] = []
	var hid: Array[Node3D] = []
	for k: Vector3i in B._regions:
		var r: Dictionary = B._regions[k]
		if r.get("cast"):
			hid.append(r.cast)
		if not r.live or not r.get("seen", false):
			continue
		var g := {}
		for id: int in r.ids:
			var p: Build.Piece = B.parts[id]
			for kind: int in p.looks:
				for q: Array in p.looks[kind]:
					if (q[0] as String).begins_with("~"):
						(g.get_or_add(q[0], []) as Array).append(q[1])
				break
		for m: String in g:
			var n := MultiMeshInstance3D.new()
			n.material_override = G.mat("caster")
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = G.mesh(m.trim_prefix("~"))
			var f := PackedFloat32Array()
			for x: PackedFloat32Array in g[m]:
				f.append_array(x)
			mm.instance_count = f.size() / 12
			mm.buffer = f
			n.multimesh = mm
			Shade.cast(n, true, true)
			B.add_child(n)
			old.append(n)
	var frames := []
	for k: Vector3i in B._regions:
		for id: int in B._regions[k].ids:
			var o: Variant = B.parts[id].node
			if o is Fitted and o._frame and o.is_visible_in_tree() and not o._frame.layers & Shade.LAYER:
				frames.append(o._frame)
				Shade.cast(o._frame, true)
	var homes := []
	for t: Variant in G.folk.quarter.towns.values():
		for m: String in t.mm:
			if m.begins_with("~"):
				homes.append([t.mm[m].multimesh, t.mm[m].multimesh.mesh])
				t.mm[m].multimesh.mesh = Quarter.model(m.trim_prefix("~").get_slice("#", 0))[1]
	for n in hid:
		n.set_meta("was", n.visible)
		n.visible = false
	var nf := Vector2(cam.near, cam.far)
	cam.near = 1.0
	cam.far = 260.0
	var cb: Array = await _now()
	var b := await _pic()
	print("   тени построек по-старому: %d вызовов %.1f тыс, по-новому: %d вызовов %.1f тыс" % [cb[2], cb[3] / 1000.0, ca[2], ca[3] / 1000.0])
	for i in 2:
		_diff("%s %s" % [what, ["кадр", "карта теней"][i]], a[i], b[i])
	cam.near = nf.x
	cam.far = nf.y
	for n in old:
		n.queue_free()
	for n: MeshInstance3D in frames:
		Shade.cast(n, false)
	for q: Array in homes:
		q[0].mesh = q[1]
	for n in hid:
		n.visible = n.get_meta("was")
	await _now()
	var c := await _pic()
	_diff(what + " сам с собой", a[0], c[0])


func _pic() -> Array:
	await _now()
	await RenderingServer.frame_post_draw
	return [T.get_viewport().get_texture().get_image(), G.sky._shade.get_texture().get_image()]


func _diff(what: String, a: Image, b: Image) -> void:
	a.convert(Image.FORMAT_RGB8)
	b.convert(Image.FORMAT_RGB8)
	var x := a.get_data()
	var y := b.get_data()
	var n := 0
	var big := 0
	var most := 0
	var out := PackedByteArray()
	out.resize(x.size())
	for i in x.size():
		var d := absi(x[i] - y[i])
		n += int(d > 4)
		big += int(d > 24)
		most = maxi(most, d)
		out[i] = mini(255, d * 6)
	print("   разница, %s: иных больше 4/255 - %.3f%%, больше 24 - %.3f%%, наибольшая %d" % [what, 100.0 * n / x.size(), 100.0 * big / x.size(), most])
	var t := "/tmp/shots/sp_%s_%s" % [OS.get_environment("TAG"), what.replace(" ", "_").replace(",", "")]
	a.save_jpg(t + "_a.jpg", 0.9)
	b.save_jpg(t + "_b.jpg", 0.9)
	Image.create_from_data(a.get_width(), a.get_height(), false, Image.FORMAT_RGB8, out).save_jpg(t + "_d.jpg", 0.9)


## Значок так, как его рисовали прежде: каждая черта и кружок - своим вызовом.
class Sheet extends Control:
	var pen := false

	func old_line(p: Vector2, s: float, pts: Array, w: float, col: Color) -> void:
		var a := PackedVector2Array()
		for q: Array in pts:
			a.append(p + Vector2(q[0], q[1]) * s)
		if a.size() == 2:
			draw_line(a[0], a[1], col, w * s, true)
		else:
			draw_polyline(a, col, w * s, true)
		for q in a:
			draw_circle(q, w * s * 0.5, col, true, -1.0, true)

	func _draw() -> void:
		draw_rect(Rect2(0, 0, 900, 700), Color("d9a765"))
		var y := 40.0
		for col: Color in [Kit.BROWN, Color(Kit.IV, 0.55), Color(Kit.BROWN, 0.55)]:
			var x := 40.0
			for s: float in [0.8, 0.95, 1.5, 2.2]:
				for j: Array in [
						["jump", [2, -17, 4.7], [[[1, -9], [-1, 3]], [[-1, 3], [7, 8], [4, 16]], [[-1, 3], [-7, 9], [-13, 8]], [[1, -8], [10, -12], [12, -19]], [[1, -8], [-7, -5], [-11, -11]]]],
						["crouch", [5, -17, 4.7], [[[2, -9], [-6, 3]], [[-6, 3], [6, 4], [4, 15], [9, 15]], [[-6, 3], [-4, 14], [-12, 14]], [[2, -8], [10, 0], [14, -3]]]],
						["up", [], [[[0, 11], [0, -10]], [[-8, -2], [0, -11], [8, -2]]]]]:
					var p := Vector2(x, y)
					if pen:
						Kit.glyph(self, j[0], p, s, col)
					else:
						if j[0] != "up":
							draw_circle(p + Vector2(j[1][0], j[1][1]) * s, 4.7 * s, col, true, -1.0, true)
						for q: Array in j[2]:
							old_line(p, s, q, 4.2 if j[0] == "up" else 4.6, col)
					x += 34.0 * s + 14.0
			y += 90.0


func _signs() -> void:
	var out := []
	for i in 2:
		var v := SubViewport.new()
		v.size = Vector2i(900, 280)
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var c := Sheet.new()
		c.pen = i == 1
		c.size = Vector2(900, 280)
		v.add_child(c)
		T.add_child(v)
		for k in 4:
			await RenderingServer.frame_post_draw
		print("   значки %s: %d вызовов" % [["прежние", "одной сеткой"][i], RenderingServer.viewport_get_render_info(v.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)])
		out.append(v.get_texture().get_image())
	_diff("значки", out[0], out[1])


## Модели домов города со ступенями и без них на одном застывшем кадре.
func _houses(what: String) -> void:
	var a: Array = await _pic()
	var ca: Array = await _now()
	var all := []
	for t: Variant in G.folk.quarter.towns.values():
		for n: MultiMeshInstance3D in t.mm.values() + t.fine.values() + t.far.values().map(func(q: Dictionary) -> Variant: return q.node).filter(func(q: Variant) -> bool: return is_instance_valid(q)):
			var m := n.multimesh.mesh
			if n.layers & 1 and m is ArrayMesh and m.get_surface_count() == 1:
				all.append([n.multimesh, m])
	var bare := {}
	for q: Array in all:
		if not bare.has(q[1]):
			bare[q[1]] = ArrayMesh.new()
			(bare[q[1]] as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, (q[1] as ArrayMesh).surface_get_arrays(0))
		q[0].mesh = bare[q[1]]
	var cb: Array = await _now()
	var b: Array = await _pic()
	print("   дома города без ступеней: %d вызовов %.1f тыс, со ступенями: %d вызовов %.1f тыс" % [cb[0], cb[1] / 1000.0, ca[0], ca[1] / 1000.0])
	_diff(what + " дома", a[0], b[0])
	for q: Array in all:
		q[0].mesh = q[1]
	await _now()


## Сколько стоит земля: куски под поверхностью (пещеры) и на виду, отдельно мелкие клетки под ногами и дальние плитки.
func _ground(what: String) -> void:
	var by := {}
	var L: Terrain = G.terrain
	for k: Vector3i in L._chunks:
		var c: Dictionary = L._chunks[k]
		for q: Dictionary in [c] + (c.get("parts", {}) as Dictionary).values():
			var n: Variant = q.get("mi")
			if not is_instance_valid(n) or not (n as Node3D).is_visible_in_tree():
				continue
			var box := (n as MeshInstance3D).global_transform * (n as MeshInstance3D).get_aabb()
			var low := INF
			for x in 5:
				for z in 5:
					low = minf(low, G.world.height(lerpf(box.position.x, box.end.x, x / 4.0), lerpf(box.position.z, box.end.z, z / 4.0)))
			(by.get_or_add("кусок под землёй" if box.end.y < low - 0.5 else "кусок на виду, видов земли %d" % (n as MeshInstance3D).mesh.get_surface_count(), []) as Array).append(n)
			for o: Node in n.get_children():
				if o is GeometryInstance3D:
					(by.get_or_add("мелочь куска " + str(o.name).rstrip("0123456789-_@").get_slice("@", 0), []) as Array).append(o)
	for t: Node in L._tiles.values():
		(by.get_or_add("дальние плитки", []) as Array).append(t)
	var a := await _pic()
	await _table("земля", by, [], 0)
	if by.has("кусок под землёй"):
		_see(by["кусок под землёй"], false)
		_diff(what + " без подземных кусков", a[0], (await _pic())[0])
		_see(by["кусок под землёй"], true)
