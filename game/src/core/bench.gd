class_name Bench
extends Node
## Замер скорости на телефоне игрока: по очереди выключает части картинки и смотрит, насколько короче стал
## кадр. Частота не ограничена, иначе видеочип сбрасывает обороты и числа врут. Итог - на экране и в буфере обмена.

const SETTLE := 0.45
const LONG := 1.1

var _steps: Array = []
var _i := -1
var _t := 0.0
var _n := 0
var _gpu := 0.0
var _dark := 0.0  # видеочип на картах теней: в счёт главного вида они не входят
var _rows: Array[String] = []
var _base := 0.0
var _label: Label
var _layer: CanvasLayer
var _undo := Callable()
var _was_scale := 1.0
var _at := 0
var _logic := 0.0  # расчёты игры
var _draw := 0.0  # подготовка картинки вместе с ожиданием видеочипа


static func run() -> void:
	G.hud.close()
	G.game.add_child(Bench.new())


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 20
	add_child(_layer)
	_label = Kit.label(Lang.t("Замер..."), 17, Kit.IV, true)
	_label.position = Vector2(40, 200)
	_layer.add_child(_label)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# Кадр по частям: расчёты - до начала отрисовки, отрисовка - до отдачи кадра экрану.
	get_tree().process_frame.connect(func() -> void: _at = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(_pre)
	RenderingServer.frame_post_draw.connect(_post)
	for v: Viewport in [get_viewport(), G.sky._shade, G.sky._shade._still]:
		RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(), true)
	Options._wait = 1e9
	_was_scale = get_viewport().scaling_3d_scale
	get_viewport().scaling_3d_scale = 0.75
	_steps = [
		[Lang.t("как есть, 75%"), func() -> Callable: return Callable()],
		[Lang.t("чёткость 100%"), func() -> Callable: return _scale(1.0)],
		[Lang.t("чёткость 50%"), func() -> Callable: return _scale(0.5)],
		[Lang.t("без сглаживания"), func() -> Callable: return _smooth(0)],
		[Lang.t("сглаживание прежнее"), func() -> Callable: return _smooth(2)],
		[Lang.t("без интерфейса"), func() -> Callable: return _hide([G.hud.pad])],
		[Lang.t("без теней"), func() -> Callable:
			G.sky._shade.setup(false, 512)
			return func() -> void: G.sky.apply_quality()],
		[Lang.t("без рук"), func() -> Callable: return _hide([G.player.hands])],
		[Lang.t("без травы"), func() -> Callable: return _hide(G.flora._grass.values())],
		[Lang.t("без ближних деревьев"), func() -> Callable: return _hide(_plants())],
		[Lang.t("без дальнего леса"), func() -> Callable: return _hide([G.flora.field.node])],
		[Lang.t("без бугров земли"), func() -> Callable: return _hide(_lumps())],
		[Lang.t("без построек"), func() -> Callable: return _hide([G.build, G.fires])],
		[Lang.t("без судов"), func() -> Callable: return _hide([G.game.vehicles])],
		[Lang.t("без людей и зверей"), func() -> Callable: return _hide([G.folk, G.fauna, G.loose])],
		[Lang.t("без ближней земли"), func() -> Callable: return _hide(_chunks())],
		[Lang.t("без дальней земли"), func() -> Callable: return _hide(G.terrain._tiles.values())],
		[Lang.t("без воды"), func() -> Callable: return _hide(_water())],
		[Lang.t("без неба"), func() -> Callable: return _hide([G.sky._dome])],
		[Lang.t("земля одним цветом"), func() -> Callable: return _flat(Terrain.PAINTED + ["terrain_far:mid", "terrain_far:far"])],
		[Lang.t("кромка дёрна как дорога"), func() -> Callable: return _swap({"edge": "bare", "edge:fine": "bare:fine"})],
		[Lang.t("предметы одним цветом"), func() -> Callable: return _flat(["multi", "multi:plain", "multi:grass", "multi:built", "built", "house", "leaf", "leaf:0", "leaf:1", "leaf:2", "leaf:3", "leaf:4", "multi:0", "multi:1", "multi:2", "multi:3", "multi:4", "solid", "solid:skin", "person"])],
		[Lang.t("совсем пусто"), func() -> Callable: return _hide(_all())],
		[Lang.t("пусто, чёткость 50%"), func() -> Callable:
			var back := _hide(_all())
			var size := _scale(0.5)
			return func() -> void:
				back.call()
				size.call()],
		[Lang.t("без расчётов игры"), func() -> Callable:
			var list: Array = [G.folk, G.fauna, G.build, G.flora, G.terrain, G.water, G.fires, G.player, G.loose, G.hud, G.snd]
			for n: Node in list:
				n.process_mode = Node.PROCESS_MODE_DISABLED
			return func() -> void:
				for n: Node in list:
					n.process_mode = Node.PROCESS_MODE_INHERIT],
		[Lang.t("снова как есть"), func() -> Callable: return Callable()],
	]


func _scale(v: float) -> Callable:
	get_viewport().scaling_3d_scale = v
	return func() -> void: get_viewport().scaling_3d_scale = 0.75


func _smooth(kind: int) -> Callable:
	Options.smooth(kind)
	return func() -> void: Options.smooth(int(G.opt.quality))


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


## Одни материалы рисуют тем, чем другие: видно, сколько стоит разница.
func _swap(pairs: Dictionary) -> Callable:
	var was := {}
	for n: String in pairs:
		was[n] = G.mat(n).shader
		G.mat(n).shader = G.mat(pairs[n]).shader
	return func() -> void:
		for n: String in was:
			G.mat(n).shader = was[n]


func _all() -> Array:
	return G.flora._grass.values() + _plants() + [G.flora.field.node] + _chunks() + G.terrain._tiles.values() + _water() + [G.sky._dome, G.player.hands, G.fauna, G.folk, G.build, G.loose, G.fires, G.game.vehicles, G.hud.pad]


## Мелкая сетка земли у ног, см. Bumps.
func _lumps() -> Array:
	var out: Array = []
	for m: Variant in _chunks():
		if m != null:
			out.append_array((m as Node).get_children())
	return out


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


func _pre() -> void:
	if _t > SETTLE:
		_logic += Time.get_ticks_usec() - _at
	_at = Time.get_ticks_usec()


func _post() -> void:
	if _t > SETTLE:
		_draw += Time.get_ticks_usec() - _at


func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_pre)
	RenderingServer.frame_post_draw.disconnect(_post)


func _process(dt: float) -> void:
	_t += dt
	if _i >= 0 and _i < _steps.size() and _t > SETTLE:
		_n += 1
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		var s: Shade = G.sky._shade
		for v: SubViewport in ([s] if s.drawn else []) + ([s._still] if s.shot else []):
			_dark += RenderingServer.viewport_get_measured_render_time_gpu(v.get_viewport_rid())
	if _i >= 0 and _t < SETTLE + LONG:
		return
	if _i >= 0:
		var ms := (_t - SETTLE) * 1000.0 / maxi(1, _n)
		if _i == 0:
			_base = ms
		_rows.append(Lang.t("%s: %.1f мс (%+.1f), видеочип %.1f, тени %.1f, расчёты %.1f, вывод %.1f") % [_steps[_i][0], ms, ms - _base, _gpu / maxi(1, _n), _dark / maxi(1, _n), _logic / maxi(1, _n) / 1000.0, _draw / maxi(1, _n) / 1000.0])
		if _undo.is_valid():
			_undo.call()
	_i += 1
	_t = 0.0
	_n = 0
	_gpu = 0.0
	_dark = 0.0
	_logic = 0.0
	_draw = 0.0
	if _i >= _steps.size():
		_finish()
		return
	_label.text = Lang.t("Замер %d из %d: %s. Не трогай экран") % [_i + 1, _steps.size(), _steps[_i][0]]
	_undo = _steps[_i][1].call()


func _finish() -> void:
	set_process(false)
	var win := DisplayServer.window_get_size()
	var text := Lang.t("Замер Builto %s, %s, %dx%d, качество %d, вызовов %d, треугольников %d тыс.\n") % [ProjectSettings.get_setting("application/config/version"), RenderingServer.get_video_adapter_name(), win.x, win.y, int(G.opt.quality), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000]
	text += "\n".join(_rows)
	print(text)
	DisplayServer.clipboard_set(text)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	get_viewport().scaling_3d_scale = _was_scale
	Options._wait = 4.0
	Options.apply()
	var p := PanelContainer.new()
	p.theme = Kit.theme()
	p.position = Vector2(300, 20)
	_layer.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	_label.visible = false
	var l := Kit.label(text + Lang.t("\nИтог скопирован: вставь его в чат. Или пришли снимок экрана."), 13)
	v.add_child(l)
	v.add_child(Kit.button(Lang.t("Закрыть"), queue_free, true))
