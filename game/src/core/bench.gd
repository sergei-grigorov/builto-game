class_name Bench
extends Node
## Замер скорости на телефоне игрока: по очереди выключает части картинки и смотрит, насколько короче стал
## кадр. Частота не ограничена, иначе видеочип сбрасывает обороты и числа врут. Итог - на экране и в буфере обмена.

const SETTLE := 0.45
const PAINT := 1.4  # после смены краски: первое время видеочип рисует запасной, медленной
const LONG := 1.1
const STAY := 6.0  # с: подолгу стоим, прежде чем побежать
var _long: Dictionary = {}  # долгий замер -> кадры, мс: у них важны худшие, а не только средний
var _worst: Dictionary = {}  # долгий замер -> самые длинные кадры: [мс, физика, шагов, расчёты, ждали отрисовку, [части, вставленное]]
var _held := 0.0  # мс: сколько главный поток ждал отрисовки в прошлом кадре
var _last := 0
var _same := ""  # «как есть»: повторяется в начале, в середине и в конце, телефон греется, и кадр дорожает сам
var _empty := ""
const WALLS: Array[String] = ["house", "built", "clean", "lite", "multi:built"]
const GOODS: Array[String] = ["solid", "solid:skin"]
const LEAVES: Array[String] = ["leaf", "leaf_near", "leaf:0", "leaf:1", "leaf:2", "leaf:3", "leaf:4"]
const PLANTS: Array[String] = ["multi", "multi:plain", "multi:grass", "grass", "leaf", "leaf:0", "leaf:1", "leaf:2", "leaf:3", "leaf:4", "multi:0", "multi:1", "multi:2", "multi:3", "multi:4"]

var _steps: Array = []
var _i := -1
var _t := 0.0
var _n := 0
var _gpu := 0.0
var _dark := 0.0  # видеочип на картах теней: в счёт главного вида они не входят
var _rows: Array[Array] = []  # [название, кадр, видеочип, тени, расчёты, вывод, вызовов, тысяч треугольников, физика, шагов физики на кадр], мс
var _ready_at := SETTLE
var _label: Label
var _layer: CanvasLayer
var _undo := Callable()
var _was_scale := 1.0
var _at := 0
var _logic := 0.0  # расчёты игры
var _draw := 0.0  # подготовка картинки вместе с ожиданием видеочипа
var _step_at := 0  # когда начался первый шаг физики этого кадра
var _step_n := 0
var _phys := Vector2.ZERO  # шаги физики за замер: мс и сколько их; они идут до расчётов кадра
var _phys_now := Vector2.ZERO  # то же за этот кадр
var _apart := Options.apart()
var _done := 0  # когда закончились расчёты этого кадра
var _beat := 0
var _asked := 0  # сколько раз за замер спросили видеочип


static func run() -> void:
	G.hud.close()
	G.game.add_child(Bench.new())


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100000  # последним в кадре: после него расчётов нет
	_same = Lang.t("как есть, 75%")
	_empty = Lang.t("совсем пусто")
	_layer = G.sheet(20)
	add_child(_layer)
	_label = Kit.label(Lang.t("Замер..."), 17, Kit.IV, true)
	_label.position = Vector2(40, 200)
	_layer.add_child(_label)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# Кадр по частям: расчёты - до начала отрисовки, отрисовка - до отдачи кадра экрану.
	get_tree().physics_frame.connect(func() -> void:
		_step_n += 1
		if _step_n == 1:
			_step_at = Time.get_ticks_usec())
	get_tree().process_frame.connect(func() -> void:
		_at = Time.get_ticks_usec()
		_phys_now = Vector2((_at - _step_at - (Mill.lone - _lone if Mill.lone > 0 else 0)) / 1000.0 if _step_n > 0 else 0.0, _step_n)
		_step_n = 0)
	RenderingServer.frame_pre_draw.connect(_pre)
	RenderingServer.frame_post_draw.connect(_post)
	for v: Viewport in [get_viewport(), G.sky._shade, G.sky._shade._still]:
		RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(), true)
	Options._wait = 1e9
	G.player.spare(true)
	_was_scale = Lens.share
	Lens.share = 0.75
	Lens.fit()
	# [название, что сделать; возвращает, как вернуть; сколько ждать: новую краску видеочип сперва собирает]
	_steps = [
		[_same, func() -> Callable: return Callable(), 4.0],  # подгрузка после меню не должна попасть в счёт
		[Lang.t("чёткость 100%"), func() -> Callable: return _scale(1.0)],
		[Lang.t("чёткость 50%"), func() -> Callable: return _scale(0.5)],
		[Lang.t("без сглаживания"), func() -> Callable: return _smooth(0)],
		[Lang.t("прежнее сглаживание"), _direct, PAINT * 3.0],  # проход другого вида: все краски собираются заново
		[Lang.t("сглаживание: двойные точки"), func() -> Callable: return _smooth(2), PAINT * 3.0],
		[Lang.t("без теней"), func() -> Callable:
			G.sky._shade.setup(false, 512)
			return func() -> void: G.sky.apply_quality()],
		[Lang.t("без интерфейса"), func() -> Callable: return _hide([G.hud.pad])],
		[Lang.t("без заслонов"), _bared],
		[Lang.t("прежний порядок рисования"), _backwards],
		[Lang.t("сетки вчетверо грубее"), func() -> Callable:
			Lens.fine = 4.0
			Lens.fit()
			return func() -> void:
				Lens.fine = 1.0
				Lens.fit()],
		[Lang.t("без травы и растений"), func() -> Callable: return _hide(G.flora._grass.values() + _plants() + [G.flora.field.node])],
		[Lang.t("без построек"), func() -> Callable: return _hide([G.build, G.fires])],
		[Lang.t("без домов вдали"), func() -> Callable: return _hide(_homes())],
		[Lang.t("без мебели и вещей"), func() -> Callable: return _hide(_goods())],
		[Lang.t("без огней и дыма"), func() -> Callable: return _hide([G.fires])],
		[Lang.t("без окон и дверей"), func() -> Callable: return _hide(_sashes())],
		[Lang.t("без судов"), func() -> Callable: return _hide([G.game.vehicles])],
		[_same, func() -> Callable: return Callable()],
		[Lang.t("без людей и зверей"), func() -> Callable: return _hide(_living())],
		[Lang.t("без ближней земли"), func() -> Callable: return _hide(_chunks())],
		[Lang.t("без дальней земли"), _landless],
		[Lang.t("без воды"), func() -> Callable: return _hide(_water())],
		[Lang.t("без неба"), func() -> Callable: return _hide([G.sky._dome])],
		[Lang.t("земля одним цветом"), func() -> Callable: return _flat(Terrain.PAINTED + ["terrain_far:mid", "terrain_far:far"]), PAINT],
		[Lang.t("вода одним цветом"), func() -> Callable: return _bony(Water.PAINTS), PAINT],
		[Lang.t("дно под водой одним цветом"), func() -> Callable: return _recut(Terrain.PAINTED + ["terrain_far:mid", "terrain_far:far"], _bed), PAINT * 3.0],  # шесть тяжёлых красок разом
		[_same, func() -> Callable: return Callable(), PAINT],
		[Lang.t("постройки одним цветом"), func() -> Callable: return _flat(WALLS), PAINT],
		[Lang.t("постройки: только вершины"), func() -> Callable: return _bony(["house", "built", "clean", "lite"]), PAINT],
		[Lang.t("мебель и вещи одним цветом"), func() -> Callable: return _flat(GOODS), PAINT],
		[Lang.t("растения одним цветом"), func() -> Callable: return _flat(PLANTS), PAINT],
		[Lang.t("деревья и кусты: только вершины"), func() -> Callable: return _bony(LEAVES), PAINT],  # остальное - точки листвы и отброшенные у самых глаз
		[Lang.t("прежние краски"), _former, PAINT * 3.0],  # какими они были до 2.283: свет считала каждая точка
		[_same, func() -> Callable: return Callable(), PAINT],
		[Lang.t("все предметы одним цветом"), func() -> Callable: return _flat(WALLS + GOODS + PLANTS + ["person"]), PAINT],
		[_empty, func() -> Callable: return _hide(_all())],
		[_empty + Lang.t(", чёткость 50%"), func() -> Callable:
			var back := _hide(_all())
			var size := _scale(0.5)
			return func() -> void:
				back.call()
				size.call()],
		[_empty + Lang.t(", без сглаживания"), func() -> Callable:
			var back := _hide(_all())
			var soft := _smooth(0)
			return func() -> void:
				back.call()
				soft.call()],
		[_empty + Lang.t(", без окна мира"), func() -> Callable:
			var back := _hide(_all())
			var w := Lens.view() as SubViewport
			if w == null:
				return back
			w.render_target_update_mode = SubViewport.UPDATE_DISABLED
			return func() -> void:
				back.call()
				w.render_target_update_mode = SubViewport.UPDATE_ALWAYS],
		[Lang.t("со старым ожиданием экрана"), func() -> Callable: return _paced(DisplayServer.VSYNC_ENABLED)],
		[Lang.t("как в игре, не больше 60"), func() -> Callable: return _paced(DisplayServer.VSYNC_MAILBOX)],
		[Lang.t("без физики людей и зверей"), _still],
		[Lang.t("без физики игрока"), func() -> Callable: return _numb([G.player])],
		[Lang.t("без физики вещей"), func() -> Callable: return _numb(G.loose.get_children())],
		[Lang.t("без расчётов игры"), func() -> Callable:
			var list: Array = [G.folk, G.fauna, G.build, G.flora, G.terrain, G.water, G.fires, G.player, G.loose, G.hud, G.snd]
			for n: Node in list:
				n.process_mode = Node.PROCESS_MODE_DISABLED
			return func() -> void:
				for n: Node in list:
					n.process_mode = Node.PROCESS_MODE_INHERIT],
		[_same, func() -> Callable: return Callable()],
	]
	if Jog.can():
		_steps.append_array([
			[Lang.t("стоя, подолгу"), func() -> Callable: return Callable(), SETTLE, STAY],
			[Lang.t("на бегу, туда и обратно"), func() -> Callable: return Jog.start().stop, 1.0, Jog.LEG * 2.0]])
		for q: Array in _steps.slice(-2):
			_long[q[0]] = []


func _scale(v: float) -> Callable:
	Lens.share = v
	Lens.fit()
	return func() -> void:
		Lens.share = 0.75
		Lens.fit()


## Сколько теряет кадр, пока ждёт обновления экрана.
func _paced(mode: DisplayServer.VSyncMode) -> Callable:
	Engine.max_fps = 60
	DisplayServer.window_set_vsync_mode(mode)
	return func() -> void:
		Engine.max_fps = 0
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


func _smooth(kind: int) -> Callable:
	Options.smooth(kind)
	return func() -> void: Options.smooth(int(G.opt.quality))


## Мир рисует само главное окно: сглаживание и растяжка отдельными проходами, см. Lens.
func _direct() -> Callable:
	Lens.on = false
	Lens.fit()
	return func() -> void:
		Lens.on = true
		Lens.fit()


func _hide(list: Array) -> Callable:
	var off: Array = []
	for n: Variant in list:
		if n != null and is_instance_valid(n) and n.visible:
			n.visible = false
			off.append(n)
	return func() -> void:
		for n: Variant in off:
			if is_instance_valid(n):
				n.visible = true


func _flat(names: Array) -> Callable:
	var s := Shader.new()
	s.code = "shader_type spatial;\nrender_mode unshaded, fog_disabled;\nvoid fragment() { ALBEDO = vec3(0.2, 0.3, 0.1); }"
	var was := {}
	for n: String in names:
		was[n] = G.mat(n).shader
		G.mat(n).shader = s
	return func() -> void:
		for n: String in was:
			G.mat(n).shader = was[n]


## Те же вершины со всем их счётом, а точка берёт готовый цвет: разница с «одним цветом» - цена вершин, остальное - цена точек.
func _bony(names: Array) -> Callable:
	return _recut(names, func(code: String) -> String: return code.replace("render_mode", "#define BONY\nrender_mode"))


## Перекроить сами шейдеры: change берёт код и отдаёт новый.
func _recut(names: Array, change: Callable) -> Callable:
	var was := {}
	var made := {}  # у ближней и дальней воды шейдер один
	for n: String in names:
		var m := G.mat(n)
		was[n] = m.shader
		if not made.has(m.shader):
			var s := Shader.new()
			# У шейдера, собранного из строки, нет своей папки: куски зовём полным путём.
			s.code = str(change.call(m.shader.code)).replace("#include \"", "#include \"res://shaders/")
			made[m.shader] = s
		m.shader = made[m.shader]
	return func() -> void:
		for n: String in was:
			G.mat(n).shader = was[n]


## Краски, какими они были, пока свет считался в каждой точке: лежат рядом, пока телефон не подтвердит, что новые дешевле.
static func _former() -> Callable:
	const WAS := "res://shaders/was/"
	var own := {}
	for m: ShaderMaterial in G._mats.values():
		var f := m.shader.resource_path.get_file()
		if ResourceLoader.exists(WAS + f):
			own[m] = m.shader
			m.shader = load(WAS + f)
	return func() -> void:
		for m: ShaderMaterial in own:
			m.shader = own[m]


## Земля ниже моря - одним цветом, выше - как была.
static func _bed(code: String) -> String:
	return code.replace("void fragment() {", "void fragment() {\n\tif (place.y < -0.15) {\n\t\tALBEDO = vec3(0.2, 0.2, 0.1);\n\t} else {") + "\n}"


## Земля прячется слоем, а не целиком: на её плитках висит вода.
func _landless() -> Callable:
	var was := {}
	for n: MeshInstance3D in G.terrain.far_nodes():
		was[n] = n.layers
		n.layers = 0
	return func() -> void:
		for n: Variant in was:
			if is_instance_valid(n):
				n.layers = was[n]


## Люди и звери думают и рисуются, но шагов физики не делают.
func _still() -> Callable:
	var off: Array = []
	for top: Node in [G.folk, G.fauna]:
		for n: Node in [top] + top.find_children("*", "", true, false):
			if n.is_physics_processing():
				n.set_physics_process(false)
				off.append(n)
	return func() -> void:
		for n: Variant in off:
			if is_instance_valid(n):
				n.set_physics_process(true)


func _numb(list: Array) -> Callable:
	var off: Array = []
	for n: Node in list:
		if n.is_physics_processing():
			n.set_physics_process(false)
			off.append(n)
	return func() -> void:
		for n: Variant in off:
			if is_instance_valid(n):
				n.set_physics_process(true)


## Как рисовалось прежде: сперва даль, потом земля, вещи и руки. Закрытое при этом красится зря, если видеочип сам его не отсеет.
static func _backwards() -> Callable:
	var turn := func() -> void:
		for m: ShaderMaterial in G._mats.values():
			if absi(m.render_priority) >= 10 and absi(m.render_priority) <= 40:  # небо и плёнка на стекле - по краям, их не трогаем
				m.render_priority = -m.render_priority
	turn.call()
	return turn


## Что за стенами - тоже рисовать.
func _bared() -> Callable:
	Cover.on = false
	Cover.apply()
	return func() -> void:
		Cover.on = true
		Cover.apply()


## Дома города, пока они модели, а не детали.
func _homes() -> Array:
	return G.folk.quarter.towns.values().map(func(t: Quarter.Town) -> Node: return t.node)


## Люди и звери. Дома города висят на том же узле, что и люди, и прежде уходили вместе с ними.
func _living() -> Array:
	var homes := _homes()
	return [G.fauna] + G.folk.get_children().filter(func(n: Node) -> bool: return n is Node3D and not homes.has(n))


## Всё, что стоит и висит в домах. Очаги и дым - отдельно: вместе они прятали, что из них дороже.
func _goods() -> Array:
	var out: Array = [G.loose]
	for r: Dictionary in G.build._regions.values():
		out.append(r.get("room"))
		for m: String in r.mm:
			if not m.begins_with("p_") and not m.begins_with("fit_"):
				out.append(r.mm[m])
	for p: Build.Piece in G.build.parts.values():
		if p.node is Fixture:
			out.append(p.node)
	return out


func _sashes() -> Array:
	var out := []
	for r: Dictionary in G.build._regions.values():
		for m: String in r.mm:
			if m.begins_with("fit_"):
				out.append(r.mm[m])
	for p: Build.Piece in G.build.parts.values():
		if p.node is Fitted:
			out.append(p.node)
	return out


func _all() -> Array:
	return G.flora._grass.values() + _plants() + [G.flora.field.node] + _chunks() + G.terrain.far_nodes() + _water() + [G.sky._dome, G.player.hands, G.fauna, G.folk, G.build, G.loose, G.fires, G.game.vehicles, G.hud.pad]


func _plants() -> Array:
	var out: Array = []
	for k: Vector2i in G.flora._near:
		out.append_array(G.flora._near[k].nodes)
	return out + G.flora.views()


func _chunks() -> Array:
	var out: Array = []
	for k: Vector3i in G.terrain._chunks:
		var q: Dictionary = G.terrain._chunks[k]
		out.append(q.mi)
		for p: Vector3i in q.parts:
			out.append(q.parts[p].mi)
	return out


func _water() -> Array:
	var out: Array = [G.water._sea]
	out.append_array(G.water._tiles.values())
	for k: String in G.terrain._tiles:
		for c: Node in G.terrain._tiles[k].get_children():
			out.append(c)
	return out


## Перед отрисовкой прошлый кадр уже дорисован, и видеочип отвечает сразу. Спрашивать в расчётах нельзя: отдельный поток отрисовки
## занят, и замер сам ставил бы главный поток в очередь за ним.
func _pre() -> void:
	var now := Time.get_ticks_usec()
	if _t > _ready_at:
		# При отдельном потоке «вывод» - сколько главный ждал, пока тот дорисует прошлый кадр.
		_logic += (_done if _apart else now) - _at
		if _apart:
			_draw += now - _done
	_held = (now - _done) / 1000.0 if _apart else 0.0
	if _t > _ready_at:
		_beat += 1
		if _i >= 0 and (_asked == 0 or _beat % 5 == 0):
			_ask()
	_at = now


func _ask() -> void:
	_asked += 1
	_gpu += Lens.gpu()
	var s: Shade = G.sky._shade
	for v: SubViewport in ([s] if s.drawn else []) + ([s._still] if s.shot else []):
		_dark += RenderingServer.viewport_get_measured_render_time_gpu(v.get_viewport_rid())


func _post() -> void:
	if _t > _ready_at and not _apart:
		_draw += Time.get_ticks_usec() - _at


func _exit_tree() -> void:
	Laps.on = false
	if G.player:  # игру закрыли посреди замера - игрока уже нет
		G.player.spare(false)
	RenderingServer.frame_pre_draw.disconnect(_pre)
	RenderingServer.frame_post_draw.disconnect(_post)


func _process(dt: float) -> void:
	_t += dt
	var now := Time.get_ticks_usec()
	if _i >= 0 and _i < _steps.size() and _t > _ready_at:
		if _long.has(_steps[_i][0]):
			var parts := Laps.take()
			_painted(parts[1])
			# Без экрана главный поток делает и чужую работу, см. Mill._step: в счёт она не идёт, у телефона её делают рабочие.
			var ms := (now - _last - (Mill.lone - _lone)) / 1000.0
			if _n > 0:
				_long[_steps[_i][0]].append(ms)
				_keep_worst(_steps[_i][0], [ms, _phys_now.x, int(_phys_now.y), (now - _at) / 1000.0, _held, parts])
			_lone = Mill.lone
		_last = now
		_n += 1
		_phys += _phys_now
	_done = Time.get_ticks_usec()
	if _i >= 0 and _t < _ready_at + (float(_steps[_i][3]) if (_steps[_i] as Array).size() > 3 else LONG):
		return
	if _i >= 0:
		var k := float(maxi(1, _n))
		var a := float(maxi(1, _asked))
		_rows.append([_steps[_i][0], (_t - _ready_at) * 1000.0 / k, _gpu / a, _dark / a, _logic / k / 1000.0, _draw / k / 1000.0, _drawn(RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), _drawn(RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000, _phys.x / k, _phys.y / k])
		if _undo.is_valid():
			_undo.call()
	_i += 1
	_t = 0.0
	_n = 0
	_asked = 0
	_gpu = 0.0
	_dark = 0.0
	_logic = 0.0
	_draw = 0.0
	_phys = Vector2.ZERO
	if _i >= _steps.size():
		_finish()
		return
	_ready_at = _steps[_i][2] if (_steps[_i] as Array).size() > 2 else SETTLE
	Laps.on = _long.has(_steps[_i][0])  # чем занят главный поток, пишем только там, где ищем рывки
	_label.text = Lang.t("Замер %d из %d: %s. Не трогай экран") % [_i + 1, _steps.size(), _steps[_i][0]]
	_undo = _steps[_i][1].call()


var _lone := 0  # мкс чужой работы к прошлому кадру
var _pots: Array = [0.0, 0.0]


## Сколько красок видеочип собрал с прошлого кадра. Собирает он их при первом показе, и если не загодя, кадр стоит.
func _painted(made: Dictionary) -> void:
	var now := [Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)]
	if _n > 0 and now[0] > _pots[0]:
		made[&"краски при рисовании"] = int(now[0] - _pots[0])
	if _n > 0 and now[1] > _pots[1]:
		made[&"краски загодя"] = int(now[1] - _pots[1])
	_pots = now


## Счёт главного вида, без карт теней и надписей.
func _drawn(what: int) -> int:
	return RenderingServer.viewport_get_render_info(Lens.view().get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, what)


## Сколько стоил бы кадр «как есть» в ту самую минуту: между двумя ближайшими повторами - по прямой. col - какое число ряда.
func _level(i: int, col: int) -> float:
	var a := i
	while a > 0 and _rows[a][0] != _same:
		a -= 1
	var b := i
	while b < _rows.size() - 1 and _rows[b][0] != _same:
		b += 1
	return lerpf(_rows[a][col], _rows[b][col], float(i - a) / maxi(1, b - a))


## Ряды словами. Разница - с «как есть» на то же время, поэтому нагрев в неё не входит.
func _told() -> Array[String]:
	var out: Array[String] = []
	# Часы видеочипа у карт теней на Adreno стоят: он откладывает эти проходы, и начало с концом у них одно.
	var dark := _rows.any(func(r: Array) -> bool: return r[3] > 0.04)
	for i in _rows.size():
		var r: Array = _rows[i]
		if _long.has(r[0]):
			continue
		var more := "" if r[0] == _same else " (%+.1f)" % (r[1] - _level(i, 1))
		var chip := "" if r[0] == _same else " (%+.1f)" % (r[2] - _level(i, 2))
		out.append(Lang.t("%s: %.1f%s мс, видеочип %.1f%s, расчёты %.1f, вывод %.1f, вызовов %d, тыс. треугольников %d") % [r[0], r[1], more, r[2], chip, r[4], r[5], r[6], r[7]] + Lang.t(", физика %.1f, шагов на кадр %.1f") % [r[8], r[9]] + (Lang.t(", тени %.1f") % r[3] if dark else ""))
	if not dark:
		out.append(Lang.t("Время теней этот видеочип отдельно не измеряет: смотри строку «без теней»."))
	# Самое дорогое - первой строкой: ради неё замер и нужен.
	var worst := range(_rows.size()).filter(func(i: int) -> bool: return not str(_rows[i][0]).begins_with(_empty) and _rows[i][0] != _same and not _long.has(_rows[i][0]))
	worst.sort_custom(func(a: int, b: int) -> bool: return _rows[a][1] - _level(a, 1) < _rows[b][1] - _level(b, 1))
	out.push_front(_held_by())
	out.push_front(Lang.t("Дороже всего: ") + ", ".join(worst.slice(0, 4).map(func(i: int) -> String: return "%s %.1f" % [_rows[i][0], _rows[i][1] - _level(i, 1)])))
	for i in range(_rows.size() - 1, -1, -1):
		if _long.has(_rows[i][0]):
			out.push_front(_ran(_rows[i]))
	return out


## Чем держится видеочип. Точки - по замеру вполовину чёткости: их там меньше, а остальное то же. Вершины - по грубым сеткам: вызовы те же,
## треугольников меньше. Что осталось сверх пустого кадра - вызовы и смена красок. Это прикидка: части чипа работают разом.
func _held_by() -> String:
	var row := func(what: String) -> int:
		for i in _rows.size():
			if _rows[i][0] == what:
				return i
		return -1
	var half: int = row.call(Lang.t("чёткость 50%"))
	var rough: int = row.call(Lang.t("сетки вчетверо грубее"))
	var bare: int = row.call(_empty)
	if half < 0 or rough < 0 or bare < 0 or _level(half, 2) < 0.1:
		return Lang.t("Чем держится видеочип: он своё время не измеряет.")
	var all := _level(half, 2)
	var dots := maxf(0.0, (all - _rows[half][2]) / (1.0 - 0.25 / (0.75 * 0.75)))
	var less := 1.0 - float(_rows[rough][7]) / maxf(1.0, _level(rough, 7))
	var tips := maxf(0.0, (_level(rough, 2) - _rows[rough][2]) / less) if less > 0.05 else 0.0
	dots = minf(dots, all)
	tips = minf(tips, all - dots)
	var rest := all - dots - tips
	var parts := {Lang.t("точки"): dots, Lang.t("вершины"): tips, Lang.t("вызовы и прочее"): rest}
	var most: String = Lang.t("точки")
	for k: String in parts:
		if parts[k] > parts[most]:
			most = k
	return Lang.t("Видеочип держат %s: из %.1f мс точки около %.1f, вершины %.1f, вызовы и прочее %.1f (пустой кадр %.1f)") % [most, all, dots, tips, rest, _rows[bare][2]]


## Долгий замер словами: средний кадр ещё не бег, рывки видно по худшим.
func _ran(r: Array) -> String:
	var ms: Array = _long[r[0]].duplicate()
	ms.sort()
	while ms.size() < 3:
		ms.append(0.0)
	return Lang.t("%s: средний %.1f мс, девять из десяти %.1f, худшие %.1f, %.1f и %.1f; видеочип %.1f, расчёты %.1f, физика %.1f, шагов на кадр %.1f") % [r[0], r[1], ms[int(ms.size() * 0.9)], ms[-1], ms[-2], ms[-3], r[2], r[4], r[8], r[9]] + _blame(r[0])


## Три самых длинных кадра этого замера.
func _keep_worst(name: String, f: Array) -> void:
	var all: Array = _worst.get_or_add(name, [])
	if all.size() >= 3 and f[0] <= all[-1][0]:
		return
	all.append(f)
	all.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	all.resize(mini(all.size(), 3))


## Из чего сложился длинный кадр: на машине прогонов нет ни видеочипа, ни отдельного потока отрисовки, и такие кадры видны только здесь.
func _blame(name: String) -> String:
	var out := ""
	for f: Array in _worst.get(name, []):
		var parts: Dictionary = f[5][0]
		var made: Dictionary = f[5][1]
		var keys := parts.keys().filter(func(k: StringName) -> bool: return int(parts[k]) >= 1000)
		keys.sort_custom(func(a: StringName, b: StringName) -> bool: return parts[a] > parts[b])
		out += "\n   " + Lang.t("%.1f мс: физика %.1f (шагов %d), расчёты %.1f, ждали отрисовку %.1f") % [f[0], f[1], f[2], f[3], f[4]]
		for k: StringName in keys.slice(0, 9):
			out += ", %s %.1f" % [k, int(parts[k]) / 1000.0]
		for k: StringName in made:
			out += ", %s x%d" % [k, made[k]]
	return out


func _finish() -> void:
	set_process(false)
	Laps.on = false
	G.player.spare(false)
	var win := DisplayServer.window_get_size()
	var text := Lang.t("Замер Builto %s, %s, %dx%d, качество %d, вызовов %d, треугольников %d тыс.\n") % [ProjectSettings.get_setting("application/config/version"), RenderingServer.get_video_adapter_name(), win.x, win.y, int(G.opt.quality), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000]
	text += Lang.t("Поток отрисовки: отдельный\n") if _apart else Lang.t("Поток отрисовки: общий\n")
	text += "\n".join(_told())
	print(text)
	DisplayServer.clipboard_set(text)
	Lens.share = _was_scale
	Options._wait = 4.0
	Options.apply()
	var win_ := get_viewport().get_visible_rect().size
	var p := PanelContainer.new()
	p.theme = Kit.theme()
	p.position = Vector2(300, 16)
	p.size = Vector2(win_.x - 600.0, win_.y - 32.0)
	_layer.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	_label.visible = false
	# Рядов больше, чем помещается: список листается, а «Закрыть» всегда на виду.
	var roll := ScrollContainer.new()
	roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(roll)
	var l := Kit.label(text + Lang.t("\nИтог скопирован: вставь его в чат. Или пришли снимок экрана."), 13)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	roll.add_child(l)
	v.add_child(Kit.button(Lang.t("Закрыть"), queue_free, true))
