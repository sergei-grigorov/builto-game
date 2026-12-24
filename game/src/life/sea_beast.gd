class_name SeaBeast
extends Node3D
## Крупные морские звери из брусков, как и все звери: киты пускают фонтаны, дельфины и косатки идут стаей у борта и выпрыгивают,
## акула кружит возле судна, черепахи и скаты плывут своей дорогой.

const HP: Dictionary = {"whale": 900.0, "shark": 160.0, "dolphin": 60.0, "orca": 240.0, "turtle": 80.0, "ray": 70.0}
static var NAMES: Dictionary = Lang.deep({"whale": "Кит", "shark": "Большая акула", "dolphin": "Дельфин", "orca": "Косатка", "turtle": "Морская черепаха", "ray": "Скат"})
const MEAT: Dictionary = {"shark": 8, "dolphin": 4, "orca": 10, "turtle": 3, "ray": 3}
## Звенья от головы: модель, размер, шаг до следующего.
const BODY: Dictionary = {
	"whale": [["a_whale_head", 1.0, 3.0], ["a_whale_body", 1.0, 2.5], ["a_whale_mid", 1.0, 2.1], ["a_whale_tail", 1.0, 1.7]],
	"shark": [["a_seashark_body", 1.0, 2.0], ["a_seashark_tail", 1.0, 1.0]],
	"dolphin": [["a_dolphin_body", 1.1, 1.05], ["a_dolphin_tail", 1.1, 0.6]],
	"orca": [["a_orca_body", 2.3, 2.2], ["a_orca_tail", 2.3, 1.2]],
	"turtle": [["a_turtle_body", 1.15, 1.0]],
	"ray": [["a_ray_body", 1.5, 1.2]],
}
const REACH: Dictionary = {"whale": 1.5, "shark": 0.75, "dolphin": 0.45, "orca": 0.9, "turtle": 0.6, "ray": 0.9}

var kind := "whale"
var prey: Vehicle = null  # возле кого плывёт
var slot := 0  # место в стае
var hp := 100.0
var angry := false
var _parts: Array[Node3D] = []
var _step: Array[float] = []
var _at := PackedVector3Array()
var _fins: Array[Node3D] = []
var _t := 0.0
var _a := 0.0
var _spout := 6.0
var _hit := 4.0
var _dive := 0.0
var _said := false
var _was := Vector3.ZERO
var _fw := Vector3.FORWARD
var _leap := -1.0  # сколько летит из воды, с
var _next := 0.0
var _v0 := Vector3.ZERO
var _way := Vector3.FORWARD


func _ready() -> void:
	hp = HP[kind]
	_a = G.rng.randf() * TAU
	_t = G.rng.randf() * 9.0
	_next = 2.0 + slot * 0.55 + G.rng.randf() * 2.0
	_way = Vector3.FORWARD.rotated(Vector3.UP, _a)
	for q: Array in BODY[kind]:
		# Модель смотрит вдоль x, а в игре вперёд - это -z: оборачиваем.
		var m := Node3D.new()
		m.top_level = true
		add_child(m)
		var b := G.model(q[0], m, false)
		b.rotation.y = PI * 0.5
		b.scale = Vector3.ONE * float(q[1])
		_parts.append(m)
		_step.append(float(q[2]))
	var fin: String = {"whale": "a_whale_fin", "turtle": "a_turtle_fin", "ray": "a_ray_fin"}.get(kind, "")
	if fin != "":
		for e: float in [1.0, -1.0]:
			var f := Node3D.new()
			_parts[1 if kind == "whale" else 0].add_child(f)
			var k := float(BODY[kind][0][1])
			f.position = {"whale": Vector3(1.05 * e, -0.55, -0.7), "turtle": Vector3(0.36 * e, 0.0, -0.32) * k, "ray": Vector3(0.36 * e, 0.0, 0.0) * k}[kind]
			var b := G.model(fin, f, false)
			b.basis = Basis(Vector3.UP, PI * 0.5).scaled_local(Vector3(k, k, k * e))
			_fins.append(f)


func title() -> String:
	return NAMES[kind]


func gored(dmg: float) -> void:
	hp -= dmg
	angry = kind in ["whale", "shark"]
	_dive = maxf(_dive, 4.0)
	Fx.splash(global_position, 1.2)
	G.snd.any("splash", 3, global_position, 0.0)
	# Стая уходит от того, кто бьёт.
	if not angry:
		for o in G.folk.seas.beasts:
			if is_instance_valid(o) and o.kind == kind:
				o._dive = 60.0
				o.prey = null
	if hp <= 0.0:
		for i in ceili(int(MEAT.get(kind, 0)) / 4.0):
			G.loose.drop({"id": "meat", "n": mini(4, int(MEAT[kind]))}, Vector3(global_position.x, 0.4, global_position.z) + Vector3(i - 1, 0, 0))
		queue_free()


## Пересекает ли выстрел тело.
func crossed(a: Vector3, b: Vector3) -> bool:
	for m in _parts:
		if Geometry3D.get_closest_point_to_segment(m.global_position, a, b).distance_to(m.global_position) < float(REACH[kind]):
			return true
	return false


func _process(dt: float) -> void:
	_t += dt
	_dive = maxf(0.0, _dive - dt)
	var near := is_instance_valid(prey)
	var c := prey.global_position if near else G.player.global_position
	var l := G.water.level(global_position)
	var sea := l if l > -900.0 else 0.0
	match kind:
		"whale":
			_whale(c, sea, dt)
		"shark":
			_shark(c, sea, dt)
		"dolphin", "orca":
			_pod(c, sea, dt)
		_:
			_stroll(sea, dt)
	_pose(sea)


func _swim(goal: Vector3, sp: float, dt: float) -> void:
	var to := goal - global_position
	if to.length() > 0.05:
		global_position += to.normalized() * minf(sp * dt, to.length())


## Кружит вокруг места на своей глубине.
func _circle(c: Vector3, r: float, sp: float, y: float, dt: float) -> void:
	_a += sp / r * dt
	_swim(Vector3(c.x + cos(_a) * r, y - minf(_dive, 5.0), c.z + sin(_a) * r), sp * 1.5, dt)


func _whale(c: Vector3, sea: float, dt: float) -> void:
	if not _said and c.distance_to(global_position) < 55.0:
		_said = true
		G.say(Lang.t("Кит! Он мирный, если его не трогать"), "ok")
	var up := smoothstep(0.45, 0.9, sin(_t * 0.25))
	_circle(c, 32.0, 3.0, sea + lerpf(-4.8, 0.45, up), dt)
	_spout -= dt
	if _spout < 0.0 and up > 0.95:
		_spout = 8.0
		var p := _parts[0].global_transform * Vector3(0, 1.35, 0.2)
		Fx.burst(p, Color("e8f4f8"), 40, 6.5, 0.07, 1.2, Vector3.DOWN * 2.0)
		G.snd.any("splash", 3, p, 6.0)
	if angry and is_instance_valid(prey):
		_hit -= dt
		if _hit < 0.0 and global_position.distance_to(prey.global_position) < prey._len * 0.5 + 12.0:
			_hit = 12.0
			angry = hp < HP.whale * 0.6
			prey.apply_central_impulse((prey.global_position - global_position).normalized() * prey.mass * 1.2)
			G.say(Lang.t("Кит бьёт хвостом!"), "bad")
			G.snd.at("collapse", global_position, 2.0)


func _shark(c: Vector3, sea: float, dt: float) -> void:
	var p := G.player
	_hit -= dt
	if p.in_water and not p.dead and p.global_position.distance_to(global_position) < 34.0 and _dive <= 0.0:
		# В воде человек - бросается.
		if not _said:
			_said = true
			G.say(Lang.t("Акула! Из воды, быстро"), "bad")
		_swim(p.global_position + Vector3(0, 0.6, 0), 5.0 if _hit < 0.0 else 2.0, dt)
		if _hit < 0.0 and p.global_position.distance_to(global_position) < 2.4:
			_hit = 3.0
			_dive = 1.5
			p.hurt(26.0, Lang.t("растерзала акула"))
		return
	_circle(c, 9.0 + (prey._len * 0.5 if is_instance_valid(prey) else 0.0), 3.4, sea - 0.30, dt)


## Стая у борта: держатся за судно, по очереди выпрыгивают дугой.
func _pod(c: Vector3, sea: float, dt: float) -> void:
	if not _said and slot == 0 and c.distance_to(global_position) < 40.0:
		_said = true
		G.say(Lang.t("Дельфины! Идут рядом с судном") if kind == "dolphin" else Lang.t("Косатки! Любопытные, но не тронут"), "ok")
	var big := kind == "orca"
	if _leap >= 0.0:
		_leap += dt
		global_position += _v0 * dt
		_v0.y -= 9.8 * dt
		if global_position.y < sea - 0.5 and _v0.y < 0.0:
			_leap = -1.0
			_next = G.rng.randf_range(4.0, 11.0) * (1.6 if big else 1.0)
			Fx.splash(Vector3(global_position.x, sea, global_position.z), 1.6 if big else 0.8)
			G.snd.any("splash", 3, global_position, -4.0)
		return
	var fw := _way
	var v := Vector3.ZERO
	var side := 1.0 if slot % 2 == 0 else -1.0
	var goal := global_position + fw * 8.0
	if is_instance_valid(prey):
		v = prey.linear_velocity * Vector3(1, 0, 1)
		if v.length() > 1.0:
			fw = v.normalized()
			var out := (prey._wide * 0.5 + (5.0 if big else 2.6) + (slot / 2) * (3.6 if big else 1.8)) * side
			goal = prey.global_position + fw * (prey._len * 0.55 + 3.0 - (slot / 2) * 2.6 + sin(_t * 0.7 + slot) * 2.0) + fw.cross(Vector3.UP) * out
		else:
			# Судно стоит: ходят вокруг.
			_a += dt * 0.35
			var r := prey._len * 0.5 + 7.0 + (slot / 2) * 2.0
			goal = prey.global_position + Vector3(cos(_a + slot * 0.45), 0, sin(_a + slot * 0.45)) * r
	goal.y = sea - (1.0 if big else 0.55) + sin(_t * 1.6 + slot * 1.3) * (0.5 if big else 0.35) - minf(_dive, 6.0)
	var far := goal.distance_to(global_position)
	_swim(goal, v.length() + clampf(far * 0.9, 1.5, 7.0), dt)
	_next -= dt
	if _next < 0.0 and _dive <= 0.0 and far < 12.0 and _fw.length() > 0.5:
		_leap = 0.0
		var f := (_fw * Vector3(1, 0, 1)).normalized()
		_v0 = f * (maxf(v.length(), 3.0) + 2.4) + Vector3.UP * (6.4 if big else 5.4)
		Fx.splash(Vector3(global_position.x, sea, global_position.z), 0.8)


## Черепаха и скат: плывут по своим делам, за край не торопятся.
func _stroll(sea: float, dt: float) -> void:
	var sp := 0.9 if kind == "turtle" else 1.7
	_way = _way.rotated(Vector3.UP, sin(_t * 0.21 + _a) * 0.10 * dt)
	var y := sea - (0.35 + 0.35 * sin(_t * 0.4) if kind == "turtle" else 1.5 + 0.5 * sin(_t * 0.33)) - minf(_dive, 5.0)
	_swim(Vector3(global_position.x, y, global_position.z) + _way * 6.0, sp * (3.0 if _dive > 0.0 else 1.0), dt)


## Тело тянется следом за головой: каждое звено держится за предыдущее, поэтому щелей нет, как бы оно ни гнулось.
func _pose(_sea: float) -> void:
	var go := global_position - _was
	if go.length() > 0.002:
		_fw = _fw.lerp(go.normalized(), 0.16).normalized()
	_was = global_position
	if _at.is_empty():
		for i in _parts.size() + 1:
			_at.append(global_position - _fw * float(i))
	_at[0] = global_position
	var last := -_fw
	for i in _parts.size():
		var want := _at[i + 1]
		if kind in ["whale", "dolphin", "orca"]:
			want.y += sin(_t * {"whale": 1.7, "dolphin": 7.0, "orca": 4.2}[kind] - i * 0.9) * 0.05 * i * _step[i]  # машут хвостом вверх-вниз
		elif kind == "shark":
			want += _fw.cross(Vector3.UP) * sin(_t * 4.4 - i) * 0.05 * i
		var d := want - _at[i]
		d = d.normalized() if d.length() > 0.01 else -_fw
		var bend := last.angle_to(d)
		if bend > 0.36:
			d = last.slerp(d, 0.36 / bend).normalized()
		last = d
		_at[i + 1] = _at[i] + d * _step[i]
		_parts[i].global_transform = Transform3D(Basis.looking_at(-d, Vector3.UP if absf(d.y) < 0.97 else -_fw), (_at[i] + _at[i + 1]) * 0.5)
	for i in _fins.size():
		var e := 1.0 if i == 0 else -1.0
		match kind:
			"whale":
				_fins[i].rotation = Vector3(0, 0, -e * (0.30 + 0.25 * sin(_t * 1.6)))
			"turtle":
				_fins[i].rotation = Vector3(0, -e * 0.35 * cos(_t * 2.2), e * 0.55 * sin(_t * 2.2))
			"ray":
				_fins[i].rotation = Vector3(0, 0, e * 0.42 * sin(_t * 2.4))
