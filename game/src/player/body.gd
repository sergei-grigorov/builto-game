class_name Body
extends Node3D
## Тело игрока от первого лица: туловище и ноги того же вида, что у жителей. Голова и руки скрыты - руки рисует Hands.
## Видно, когда смотришь вниз, сидишь, лежишь или едешь верхом.

const BACK := 0.22  # на столько тело позади глаз, чтобы не заглядывать внутрь рубахи
const BOW := 0.20  # и ещё на столько, когда смотришь под ноги
const NECK := 1.44  # где вдоль тела глаза лежащего: ворот остаётся за краем взгляда

var _sk: Limbs
var _walk := 0.0
var _yaw := 0.0
var _pose_was := ""


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_sk = Limbs.new()
	add_child(_sk)
	_sk.setup("man1", G.meta.rig, G.meta.parent, "person")
	Shade.cast(_sk.mi, false)
	for b: String in ["head", "armL", "armR"]:
		_sk.set_bone_pose_scale(_sk._idx[b], Vector3.ONE * 0.001)
	_sk.mi.set_instance_shader_parameter("pants", Color("5d4a3a"))
	visible = false


## Наряд по должности: то же тело, что у людей, без головы.
func don(s: Dictionary) -> void:
	if not Dress.ready():
		return
	_sk.become(Dress.key(s.set, false, "-", "m"))
	_sk.mi.set_instance_shader_parameter("pants", Color(str(s.legs)))
	_sk.mi.set_instance_shader_parameter("hat", Color(str(s.hat)))
	_sk.mi.set_instance_shader_parameter("shirt", Color(str(s.top)))


func shirt(c: Color) -> void:
	_sk.mi.set_instance_shader_parameter("shirt", c)


## Повернуть тело вдоль лежанки сразу, без плавного разворота.
func face(yaw: float) -> void:
	_yaw = yaw


## o - где стоят ступни, look - куда смотрит игрок, eye - высота глаз.
func follow(p: Player, o: Vector3, eye: float, dt: float) -> void:
	var look := p.camera.global_basis.get_euler().y if p.vehicle else p.yaw  # на судне взгляд считают от палубы
	var how := "ride" if p.mount else "row" if p.vehicle and p.vehicle.at_oars() else p.rest if p.rest != "" else "stand"
	visible = p._zoom > 60.0 and not p.in_water and (how != "stand" or p.pitch < -0.45)
	if not visible:
		_yaw = look
		return
	var k := 1.0 - exp(-dt * 14.0) if how == _pose_was else 1.0
	_pose_was = how
	if how == "stand" or how == "ride":
		_yaw = look
	elif how == "sit" and absf(angle_difference(_yaw, look)) > 0.9:
		_yaw = lerp_angle(_yaw, look, 1.0 - exp(-dt * 5.0))  # оглянулся через плечо - сидит на месте, повернулся совсем - пересел
	if how in ["sit", "row"]:
		# Оглянуться можно вполоборота, дальше поворачивается и туловище: иначе видишь собственный ворот со стороны.
		var off := angle_difference(look, _yaw)
		if absf(off) > 0.45:
			_yaw = look + 0.45 * signf(off)
	var turn := Basis(Vector3.UP, _yaw)
	if how == "lie":
		_sk.shift("hips", Vector3.ZERO, 1.0)
		for q: String in ["hips", "chest", "legL", "legR"]:
			_sk.pose(q, Vector3.ZERO, 1.0)
		_sk.pose("legL", Vector3(0.0, 0, -0.04), 1.0)
		_sk.pose("legR", Vector3(0.0, 0, 0.04), 1.0)
		global_transform = Transform3D(turn * Basis(Vector3.RIGHT, PI * 0.5), o + turn * Vector3(0, 0.13, -NECK))
		return
	var sp := p.ground_speed()
	var a := clampf(sp / 0.9, 0.0, 1.0)
	var swing := lerpf(0.55, 0.95, clampf((sp - 2.2) / 2.2, 0.0, 1.0)) * lerpf(0.6, 1.0, a)
	_walk = fmod(_walk + Limbs.turn(sp * dt, 0.65, swing), TAU)
	var s := sin(_walk)
	var down := 0.0
	match how:
		"sit", "row":
			down = 1.63 - eye
			for q: String in ["L", "R"]:
				_sk.pose("leg" + q, Vector3(1.50, -0.18 * (1.0 if q == "R" else -1.0), 0), k)
			_sk.pose("chest", Vector3.ZERO, k)
		"ride":
			down = 1.63 - eye
			for q: String in ["L", "R"]:
				_sk.pose("leg" + q, Vector3(0.75, 0, 0.42 * (1.0 if q == "R" else -1.0)), k)
			_sk.pose("chest", Vector3.ZERO, k)
		_:
			down = clampf(1.62 - eye, 0.0, 0.9)
			# Присел: колен у бруска нет, поэтому ноги уходят вперёд, а туловище опускается.
			var bend := clampf(down / 0.72, 0.0, 1.0)
			for q: String in ["L", "R"]:
				_sk.pose("leg" + q, Vector3(s * swing * a * (-1.0 if q == "R" else 1.0) + bend * 0.9 + absf(p.lean) * (0.30 if q == "L" else -0.22), 0, 0), k)
			_sk.pose("chest", Vector3(-bend * 0.25 + p.lean * 0.20, s * 0.06 * a, 0), k)
	_sk.shift("hips", Vector3(0, -down, 0), k)
	# Глядя под ноги, человек вытягивает шею вперёд: туловище остаётся позади глаз, и видна грудь спереди, а не ворот изнутри.
	var bow := smoothstep(0.5, 1.4, -p.pitch)
	var back := BACK if how != "ride" else 0.12
	var lean := BOW + (0.14 if how in ["sit", "row"] else 0.0)
	global_transform = Transform3D(turn, o + Basis(Vector3.UP, look) * Vector3(0, -0.04 * bow, back + lean * bow))
