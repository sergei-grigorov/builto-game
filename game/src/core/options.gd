class_name Options
## Настройки игрока: хранение и применение. Чёткость «Сама» подстраивается под частоту кадров.

const PATH := "user://options.json"
const BASE: Dictionary = {"quality": 1, "scale": 0.0, "grass": 1, "fps": 60, "shadows": true, "tips": true, "tap": true, "sens": 1.0, "sound": 0.9, "music": 0.55, "invert": false}

static var _scale := 0.65
static var _acc := 0.0
static var _n := 0
static var _wait := 4.0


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
	vp.scaling_3d_scale = s if s > 0.0 else _scale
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


## Раз в пару секунд: не хватает кадров - картинка чуть мягче, есть запас - чётче.
static func tune(dt: float) -> void:
	if float(G.opt.get("scale", 0.0)) > 0.0:
		return
	_wait -= dt
	_acc += dt
	_n += 1
	if _wait > 0.0:
		return
	_wait = 2.5
	var fps := _n / maxf(_acc, 0.001)
	_acc = 0.0
	_n = 0
	var goal := float(G.opt.fps)
	var was := _scale
	if fps < goal * 0.86:
		_scale = maxf(0.42, _scale - 0.06)
	elif fps > goal * 0.97:
		_scale = minf(0.85, _scale + 0.03)
	if absf(was - _scale) > 0.001:
		G.tree.root.scaling_3d_scale = _scale
