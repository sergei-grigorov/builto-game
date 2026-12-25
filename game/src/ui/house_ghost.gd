class_name HouseGhost
extends Node3D
## Примерка дома на месте: призрак стоит там, куда смотрит игрок, зелёный - можно, красный - нельзя, и сказано почему. Кнопки те же, что
## у всякого дела: заложить, повернуть, передумать.

static var now: HouseGhost = null

var s: Squad
var o: Dictionary
var _plan: Dictionary = {}
var _yaw := 0.0
var _own := false  # игрок повернул сам: больше не доворачиваем
var _far := 16.0
var _at := Vector3.INF
var _row: Array = []  # места: см. Cabin.row
var _t := 0.0
var _boxes: Array[MeshInstance3D] = []
var _good: StandardMaterial3D
var _bad: StandardMaterial3D


static func begin(squad: Squad, order: Dictionary) -> void:
	stop()
	now = HouseGhost.new()
	now.s = squad
	now.o = order.duplicate()
	G.game.add_child(now)


static func stop() -> void:
	if is_instance_valid(now):
		now.queue_free()
	now = null


func _exit_tree() -> void:
	if now == self:
		now = null


func _ready() -> void:
	_plan = CabinPlan.make(o)
	_plan.erase("parts")
	_good = _ink(Color(0.72, 1.0, 0.62, 0.62))
	_bad = _ink(Color(1.0, 0.52, 0.42, 0.62))
	for i in int(o.n):
		var m := MeshInstance3D.new()
		Shade.cast(m, false)
		m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(m)
		_boxes.append(m)


static func _ink(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = c
	return m


func _process(dt: float) -> void:
	if G.player == null or G.player.dead or s.mates.is_empty():
		stop()
		return
	visible = not G.hud.is_open()
	if visible and _boxes[0].mesh == null:
		var got := HouseView.cook(o)
		if not got.is_empty():
			for m in _boxes:
				m.mesh = got[0]
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.12
	_look()


## Куда смотрит игрок: точка земли под взглядом, но не ближе самого дома.
func _look() -> void:
	var p := G.player
	var eye := p.eye()
	var dir := p.look()
	var flat := (dir * Vector3(1, 0, 1)).normalized()
	var r: Rect2 = _plan.foot
	var least := maxf(-r.position.y, r.size.length() * 0.4) + 1.6
	var hit := G.ray(eye, eye + dir * 60.0, G.LAYER_TERRAIN)
	var far := G.flat((hit.position as Vector3) - eye).length() if not hit.is_empty() else 22.0
	far = clampf(far, least, 34.0)
	var at := p.global_position + flat * snappedf(far, 0.25)
	if not _own:
		_yaw = _facing(at)
	if _at != Vector3.INF and _at.distance_to(at) < 0.12 and not _row.is_empty() and Engine.get_process_frames() % 12 != 0:
		return
	_at = at
	_place()


## Лицом к костру лагеря или к соседнему ряду, а без них - к игроку.
func _facing(at: Vector3) -> float:
	for h in s.cabins.houses:
		if h.o.get("kind", "") != "own" and G.flat((h.t as Transform3D).origin - at).length() < 26.0:
			return (h.t as Transform3D).basis.get_euler().y
	var to := G.player.global_position
	if not s.camp.is_empty() and G.flat((s.camp.at as Vector3) - at).length() < 32.0:
		to = s.camp.at
	return atan2(at.x - to.x, at.z - to.z)


func _place() -> void:
	_row = s.cabins.row(_plan, _at, _yaw, int(o.n))
	for i in _boxes.size():
		var q: Dictionary = _row[i]
		_boxes[i].global_transform = q.t
		_boxes[i].material_override = _good if q.bad == "" else _bad
	G.player.acts.dirty = true


func why() -> String:
	for q: Dictionary in _row:
		if q.bad != "":
			return q.bad
	return ""


func options(a: Acts) -> void:
	var bad := why()
	var trees := 0
	for q: Dictionary in _row:
		trees += int(q.trees)
	a.label = CabinPlan.title(o) + (" ×%d" % int(o.n) if int(o.n) > 1 else "")
	if bad != "":
		a.label += "\n" + bad
	elif trees > 0:
		a.label += "\n" + Lang.t("Деревьев и камней на месте: %d, отряд их уберёт") % trees
	else:
		a.label += "\n" + Lang.t("Место хорошее")
	a.list.append(Acts.act(Lang.t("Заложить здесь") if bad == "" else Lang.t("Здесь нельзя"), "@check" if bad == "" else "@more", "", 0.0, _lay))
	a.list.append(Acts.act(Lang.t("Повернуть"), "@turn", "", 0.0, turn, true))
	a.list.append(Acts.act(Lang.t("Не строить"), "@down", "", 0.0, func() -> void: stop()))
	a.list.append(Acts.act(Lang.t("Другой дом"), "@more", "", 0.0, func() -> void:
		var q := {"s": s, "o": o}
		stop()
		G.hud.open("house", q)))


func turn() -> void:
	_own = true
	_yaw = wrapf(_yaw + deg_to_rad(15.0), -PI, PI)
	if _at != Vector3.INF:
		_place()


func _lay() -> void:
	if _at == Vector3.INF:
		return
	_place()
	var bad := why()
	if bad != "":
		G.say(bad, "bad")
		return
	s.cabins.lay(o, _row.map(func(q: Dictionary) -> Transform3D: return q.t))
	s.order({}, "house", true)
	G.snd.ui("learn", -8.0)
	G.say(Lang.t("%s: закладываем. %s") % [s.word(), CabinPlan.title(o)], "ok")
	stop()
