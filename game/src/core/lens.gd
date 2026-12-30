class_name Lens
extends SubViewport
## Мир рисуется в своё окно, меньше экрана, а края сглаживаются и картинка растягивается уже вместе с надписями, в их проходе (sheet.gdshader):
## каждый лишний проход во весь экран видеочип телефона выгружает в память и читает обратно. Когда масштаб задан самому главному окну, движок не может закончить кадр внутри прохода сцены: пишет её в
## память, читает обратно, сглаживает и ещё одним проходом, во весь экран, растягивает. А у окна в свой размер цвет готов сразу.
## Камера, лучи и мышь остаются у главного окна: ему выключен только показ.

static var on := true  # прежний путь остался для сравнения в замере, см. Bench
static var share: float = ProjectSettings.get_setting("rendering/scaling_3d/scale", 1.0)  # чёткость: какая доля экрана рисуется
static var fine := 1.0  # во сколько раз грубее брать сетки
static var kind := 1  # сглаживание, см. Options.smooth


## Погрешность сеток в точках экрана. Грубее точки нельзя: круглые брёвна и камни сруба становились плоскими досками уже в пятнадцати
## метрах. Только на «Легко» скорость важнее.
static func even() -> float:
	return 2.0 if int(G.opt.quality) == 0 else 1.0


static var _one: Lens
static var _put := Vector2(-1.0, 0.0)  # что главному окну задано в прошлый раз: масштаб и показывает ли мир оно само

var _seen := RID()
var _back := G.sheet(-100)
var _sheet := TextureRect.new()
var _paint := ShaderMaterial.new()


## Окно, в котором сейчас рисуется мир: ему ставят заслоны, подробность сеток, у него спрашивают счёт.
static func view() -> Viewport:
	return _one if _one != null else G.tree.root


## Время видеочипа на весь кадр: мир, сглаживание и надписи - разные окна.
static func gpu() -> float:
	return _sum(RenderingServer.viewport_get_measured_render_time_gpu)


static func cpu() -> float:
	return _sum(RenderingServer.viewport_get_measured_render_time_cpu)


static func _sum(ask: Callable) -> float:
	var out: float = ask.call(G.tree.root.get_viewport_rid())
	if _one != null:
		out += ask.call(_one.get_viewport_rid())
	return out


## Привести окна к настройкам. Зовётся после каждой смены on, share, fine или kind.
static func fit() -> void:
	var root := G.tree.root
	var want := on and is_instance_valid(G.game)
	if want and _one == null:
		_one = Lens.new()
		G.game.add_child(_one)
	elif not want and _one != null:
		_one._leave()
	var put := Vector2(1.0 if want else share, float(want))
	if put != _put:
		_put = put
		root.scaling_3d_scale = put.x
	root.msaa_3d = Viewport.MSAA_2X if kind > 1 and not want else Viewport.MSAA_DISABLED
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if kind == 1 and not want else Viewport.SCREEN_SPACE_AA_DISABLED
	root.mesh_lod_threshold = fine
	if want:
		_one._size()
	Cover.apply()


func _init() -> void:
	name = "Lens"
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	gui_disable_input = true
	handle_input_locally = false
	process_priority = 1000  # после всех, кто мог сменить камеру
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	# Общие для игры чёткость и сглаживание движок ставит и этому окну: мир рисовался бы вдвое мельче и с теми же лишними проходами.
	RenderingServer.viewport_set_measure_render_time(get_viewport_rid(), true)
	RenderingServer.viewport_set_scaling_3d_scale(get_viewport_rid(), 1.0)
	RenderingServer.viewport_set_screen_space_aa(get_viewport_rid(), RenderingServer.VIEWPORT_SCREEN_SPACE_AA_DISABLED)
	RenderingServer.viewport_set_disable_2d(get_viewport_rid(), true)
	_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sheet.stretch_mode = TextureRect.STRETCH_SCALE
	_sheet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_paint.shader = load("res://shaders/sheet.gdshader")
	_sheet.material = _paint
	_sheet.texture = get_texture()
	_back.add_child(_sheet)
	add_sibling.call_deferred(_back)
	G.tree.root.disable_3d = true
	G.tree.root.size_changed.connect(_size)
	_process(0.0)


func _size() -> void:
	size = Vector2i((Vector2(G.tree.root.size) * share).round()).max(Vector2i(16, 16))
	msaa_3d = Viewport.MSAA_2X if kind > 1 else Viewport.MSAA_DISABLED
	# Порог движок делит на ширину окна: в окне поменьше сетки сами стали бы грубее.
	mesh_lod_threshold = fine * share
	# При масштабе движок сам берёт рисунок на долю уровня чётче, а у окна в свой размер - нет: рельеф камня бледнел бы.
	texture_mipmap_bias = log(minf(share, 1.0)) / log(2.0)
	_paint.set_shader_parameter("soft", 1.0 if kind == 1 else 0.0)


func _process(_dt: float) -> void:
	var cam := G.tree.root.get_camera_3d()
	var id := cam.get_camera_rid() if cam != null else RID()
	if id != _seen:
		_seen = id
		RenderingServer.viewport_attach_camera(get_viewport_rid(), id)


	_settle()


## Картинка мира лежит под надписями на их же полотне: каждое полотно движок рисует своим проходом, а он выгружает и загружает весь экран.
## Спрятали надписи - она переходит на своё.
func _settle() -> void:
	var hud := G.hud
	var into: Node = hud if is_instance_valid(hud) and hud.is_inside_tree() and not hud.is_queued_for_deletion() and hud.visible else _back
	if _sheet.get_parent() == into:
		return
	if into == hud and not hud.visibility_changed.is_connected(_settle):
		hud.visibility_changed.connect(_settle)
	_sheet.get_parent().remove_child(_sheet)
	into.add_child(_sheet, false, Node.INTERNAL_MODE_FRONT)


func _leave() -> void:
	_one = null
	G.tree.root.disable_3d = false
	G.tree.root.size_changed.disconnect(_size)
	_back.queue_free()
	_sheet.queue_free()
	queue_free()


func _exit_tree() -> void:
	if _one == self:
		_one = null
		G.tree.root.disable_3d = false
