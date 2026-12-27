class_name Shade
extends SubViewport
## Тени: вид со стороны солнца на всё, что их бросает (слой 10). Один дешёвый кадр силуэтов вместо
## карты глубины движка; земля берёт из него одну выборку на точку.

const LAYER := 1 << 9
const SPAN := 84.0  # метров по стороне
const REACH := 33.0  # дальше тени не видно: она растаяла, см. shade_left в toon.gdshaderinc

var _cam: Camera3D
var _tick := 0
var _on := true
var _was := Vector3.INF  # где были глаза при прошлом снимке


func _init() -> void:
	size = Vector2i(1024, 1024)
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	msaa_3d = Viewport.MSAA_2X
	positional_shadow_atlas_size = 0
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = SPAN
	_cam.near = 1.0
	_cam.far = 260.0
	_cam.cull_mask = LAYER
	# Снимок делается в том же кадре, где сдвинута камера: со сглаживанием движения она отставала бы, и тени на ходу дрожали.
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	_cam.environment = env
	add_child(_cam)


func _ready() -> void:
	_cam.make_current()
	for m: String in Terrain.PAINTED + ["multi:built", "built"]:
		G.mat(m).set_shader_parameter("shade_map", get_texture())


func setup(on: bool, side: int) -> void:
	_on = on
	if size.x != side:
		size = Vector2i(side, side)
	_tick = 0
	if not on:
		# Пустая карта: тени нигде нет.
		RenderingServer.global_shader_parameter_set("shade_x", Vector4(0, 0, 0, -9.0))
		RenderingServer.global_shader_parameter_set("shade_y", Vector4(0, 0, 0, -9.0))
		_cam.cull_mask = 0
		render_target_update_mode = SubViewport.UPDATE_ONCE


## Снять силуэты заново. Карта привязана к месту, поэтому тени деревьев и домов не дрожат, сколько бы кадров
## она ни простояла: через кадр её снимаем, только пока рядом кто-то движется, а в покое - четырежды реже.
func follow(eye: Vector3, sun: Vector3) -> void:
	if not _on:
		return
	_tick -= 1
	if _tick > 0:
		return
	# Чем больше силуэтов, тем реже снимок: в городе тени людей идут шагом в четыре кадра, глаз этого не ловит.
	var load := RenderingServer.viewport_get_render_info(get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	_tick = (2 if load < 90000 else 4 if load < 220000 else 6) if _busy(eye) else 8 if load < 220000 else 14
	_was = eye
	_cam.cull_mask = LAYER
	var b := Basis.looking_at(-sun, Vector3.UP if absf(sun.y) < 0.99 else Vector3.RIGHT)
	# Середина держится за сетку точек карты, иначе края теней дрожат на ходу.
	var texel := SPAN / size.x
	var c := b.inverse() * eye
	c = b * Vector3(snappedf(c.x, texel), snappedf(c.y, texel), c.z)
	_cam.global_transform = Transform3D(b, c + sun * 130.0)
	# Вдоль луча берём только то, чья тень ещё не растаяла: при низком солнце в снимок попадала половина города.
	var flat := REACH * sqrt(maxf(0.0, 1.0 - sun.y * sun.y)) + 2.0
	_cam.near = maxf(1.0, 130.0 - flat - 60.0 * absf(sun.y))  # мачты и деревья выше 60 м не бывают
	_cam.far = 130.0 + flat + 40.0 * absf(sun.y)
	var bx := b.x / SPAN
	var by := -b.y / SPAN
	RenderingServer.global_shader_parameter_set("shade_x", Vector4(bx.x, bx.y, bx.z, 0.5 - bx.dot(c)))
	RenderingServer.global_shader_parameter_set("shade_y", Vector4(by.x, by.y, by.z, 0.5 - by.dot(c)))
	RenderingServer.global_shader_parameter_set("shade_y0", eye.y)
	render_target_update_mode = SubViewport.UPDATE_ONCE


func _busy(eye: Vector3) -> bool:
	if G.player == null or eye.distance_squared_to(_was) > 0.0009 or G.player.hands.busy or G.flora.falling():
		return true
	for list: Array in [G.fauna.list if G.fauna else [], G.folk.people if G.folk else [], G.loose.get_children() if G.loose else []]:
		for n: Variant in list:
			if not is_instance_valid(n):
				continue
			if n.global_position.distance_squared_to(eye) < 625.0 and not (n is RigidBody3D and ((n as RigidBody3D).sleeping or (n as RigidBody3D).freeze)):
				return true
	return false


## Бросает ли предмет тень. ONLY - сам не виден, видна только тень.
static func cast(n: GeometryInstance3D, on: bool, only := false) -> void:
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.layers = LAYER if only else 1 | (LAYER if on else 0)
