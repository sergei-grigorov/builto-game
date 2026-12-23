class_name Options
## Настройки игрока: хранение и применение. Чёткость «Сама» подстраивается под частоту кадров.

const PATH := "user://options.json"
const BASE: Dictionary = {"quality": 1, "scale": 0.0, "grass": 1, "fps": 60, "shadows": true, "ink": false, "stats": false, "tips": true, "tap": true, "sens": 1.0, "sound": 0.9, "music": 0.55, "invert": false}

## Чем жертвовать, когда телефон не успевает: чёткость, доля травы, тени, контуры. Мутной картинка не бывает.
const LADDER: Array = [
	[1.00, 1.0, true, true], [0.90, 1.0, true, true], [0.82, 1.0, true, true], [0.82, 0.6, true, true],
	[0.76, 0.6, true, true], [0.76, 0.6, false, true], [0.75, 0.35, false, false],
]

static var shadows_fit := true
static var grass_fit := 1.0
static var _step := 1
static var _acc := 0.0
static var _n := 0
static var _wait := 4.0
static var _good := 0
static var _block := 0.0


static func load_all() -> void:
	G.opt = BASE.duplicate()
	if FileAccess.file_exists(PATH):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if d is Dictionary:
			for k: String in d:
				if BASE.has(k):
					G.opt[k] = int(d[k]) if BASE[k] is int else d[k]


static func save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(G.opt))


static func apply() -> void:
	Engine.max_fps = int(G.opt.fps)
	var vp := G.tree.root
	var s: float = G.opt.scale
	_fit(s <= 0.0)
	if s > 0.0:
		vp.scaling_3d_scale = s
	vp.msaa_3d = Viewport.MSAA_2X if int(G.opt.quality) > 0 else Viewport.MSAA_DISABLED
	vp.mesh_lod_threshold = 1.0
	if G.snd:
		G.snd.apply_volume()
	if G.sky:
		G.sky.apply_quality()
	if G.terrain:
		var r: int = [2, 2, 3][int(G.opt.quality)]
		if G.terrain.radius != r:
			G.terrain.radius = r
			G.game.refresh_all()
	if G.flora and G.flora.has_method("reset_grass") and G.world and G.player:
		G.flora.reset_grass()


## Применить ступень лестницы; при ручной чёткости всё остаётся полным.
static func _fit(auto: bool) -> void:
	var q: Array = LADDER[_step] if auto else LADDER[0]
	if auto:
		G.tree.root.scaling_3d_scale = q[0]
	var was := shadows_fit
	grass_fit = q[1]
	shadows_fit = q[2]
	G.ink(bool(G.opt.get("ink", false)) and bool(q[3]))
	if was != shadows_fit and G.sky:
		G.sky.apply_quality()


## Раз в пару секунд: не хватает кадров - шаг вниз, долго есть запас - шаг вверх.
static func tune(dt: float) -> void:
	if float(G.opt.get("scale", 0.0)) > 0.0:
		return
	_wait -= dt
	_block -= dt
	_acc += dt
	_n += 1
	if _wait > 0.0:
		return
	_wait = 2.5
	var fps := _n / maxf(_acc, 0.001)
	_acc = 0.0
	_n = 0
	var goal := float(G.opt.fps)
	if fps < goal * 0.86 and _step < LADDER.size() - 1:
		if _good < 0:
			_block = 90.0  # только что поднялись и не потянули - больше не дёргаемся
		_step += 1
		_good = 0
		_fit(true)
	elif fps > goal * 0.97 and _block <= 0.0 and _step > 0:
		_good += 1
		if _good >= 4:
			_step -= 1
			_good = -4
			_fit(true)
	else:
		_good = mini(_good + 1, 0) if _good < 0 else 0


## Строка показателей для настроек и отчётов.
static func stats() -> String:
	var tris := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var rid := G.tree.root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var draw := RenderingServer.viewport_get_measured_render_time_cpu(rid)
	var logic := (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	return "%d к/с · видеочип %.1f мс · процессор %.1f + %.1f мс · чёткость %d%% · %d тыс. треугольников · %d вызовов · %s" % [Engine.get_frames_per_second(), gpu, logic, draw, roundi(G.tree.root.scaling_3d_scale * 100.0), tris / 1000, calls, RenderingServer.get_video_adapter_name()]
