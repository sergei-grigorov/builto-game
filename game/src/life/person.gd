class_name Person
extends CharacterBody3D
## Житель деревни: работает днём, сидит у огня вечером, спит ночью. Скелет двигается кодом.

const B: Dictionary = {"hips": 0, "spine": 1, "chest": 2, "head": 3, "armL": 4, "foreL": 5, "handL": 6, "armR": 7, "foreR": 8, "handR": 9, "legL": 10, "shinL": 11, "footL": 12, "legR": 13, "shinR": 14, "footR": 15}

var village: Dictionary
var pname := "Иван"
var role := "farmer"
var woman := false
var hp := 60.0
var dead := false
var home := Vector3.ZERO
var job := Vector3.ZERO
var state := "idle"
var seed_v := 0
var _sk: Skeleton3D
var _mi: MeshInstance3D
var _goal := Vector3.ZERO
var _t := 0.0
var _walk := 0.0
var _yaw := 0.0
var _stuck := 0.0
var _work := 0.0
var _far := false
var _tool: MeshInstance3D
var _angry := 0.0
var _bite := 0.0
var _talk := 0.0
var _wave := 0.0
var _meet := 0.0
var _joints: PackedVector3Array


func setup(v: Dictionary, i: int) -> void:
	village = v
	seed_v = hash([v.id, i])
	woman = seed_v % 2 == 0
	var names: Array = Folk.NAMES_F if woman else Folk.NAMES_M
	pname = names[(seed_v / 7) % names.size()]
	collision_layer = G.LAYER_BODY
	collision_mask = G.SOLID
	platform_floor_layers = 0
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(55)
	var cs := CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.26
	c.height = 1.7
	cs.shape = c
	cs.position.y = 0.85
	add_child(cs)
	_sk = Skeleton3D.new()
	add_child(_sk)
	var m := G.people("woman" if woman else "man")
	_joints = m.get_meta("joints")
	var rig: Array = G.meta.rig
	var par: Dictionary = G.meta.parent
	for b in rig.size():
		_sk.add_bone(rig[b])
	for b in rig.size():
		var q: int = B.get(par.get(rig[b]), -1)
		if q >= 0:
			_sk.set_bone_parent(b, q)
		_sk.set_bone_rest(b, Transform3D(Basis.IDENTITY, _joints[b] - (_joints[q] if q >= 0 else Vector3.ZERO)))
	_sk.reset_bone_poses()
	_mi = MeshInstance3D.new()
	_mi.mesh = m
	_mi.material_override = G.mat("person")
	_sk.add_child(_mi)
	_mi.skin = _sk.create_skin_from_rest_transforms()
	_mi.skeleton = _mi.get_path_to(_sk)
	var pal: Array = Folk.STYLE[v.style].cloth
	_mi.set_instance_shader_parameter("shirt", pal[(seed_v / 11) % pal.size()])
	_mi.set_instance_shader_parameter("pants", pal[(seed_v / 13 + 2) % pal.size()] * 0.7)
	_mi.set_instance_shader_parameter("skin", Folk.STYLE[v.style].skin * lerpf(0.9, 1.05, float(seed_v % 100) / 100.0))
	_mi.set_instance_shader_parameter("hair", [Color("3a2618"), Color("1d1512"), Color("7a5230"), Color("b98a4a"), Color("8d8d8d")][(seed_v / 17) % 5])
	scale = Vector3.ONE * lerpf(0.94, 1.04, float((seed_v / 19) % 100) / 100.0)
	var at := BoneAttachment3D.new()
	_sk.add_child(at)
	at.bone_name = "handR"
	_tool = MeshInstance3D.new()
	_tool.material_override = G.mat("solid")
	_tool.position = Vector3(0, -0.09, -0.02)
	_tool.rotation = Vector3(deg_to_rad(-78), 0, 0)
	at.add_child(_tool)
	_yaw = float(seed_v % 628) / 100.0


func title() -> String:
	return "%s, %s" % [pname, {"farmer": "земледелец", "builder": "строитель", "trader": "торговец", "smith": "кузнец", "hunter": "охотник", "fisher": "рыбак", "weaver": "ткач"}.get(role, "житель") if not woman else {"farmer": "земледелица", "builder": "строитель", "trader": "торговка", "smith": "кузнец", "hunter": "охотница", "fisher": "рыбачка", "weaver": "ткачиха"}.get(role, "жительница")]


func _want_tool() -> String:
	if state != "work":
		return "torch" if G.sky.is_night() and state == "walk" else ""
	return {"farmer": "hoe_iron", "builder": "hammer_iron", "smith": "hammer_iron", "hunter": "axe_iron", "fisher": "rod"}.get(role, "")


func _physics_process(dt: float) -> void:
	if not G.terrain.loaded(global_position):
		return
	_t -= dt
	Creature._unstick(self)
	_bite -= dt
	_angry = maxf(0.0, _angry - dt)
	_talk = maxf(0.0, _talk - dt)
	_wave = maxf(0.0, _wave - dt)
	_meet -= dt
	var dir := Vector3.ZERO
	var sp := 0.0
	var p := G.player
	var d := global_position.distance_to(p.global_position)
	if _talk > 0.0:
		dir = p.global_position - global_position
		_yaw = lerp_angle(_yaw, atan2(-dir.x, -dir.z), dt * 5.0)
		dir = Vector3.ZERO
	elif _angry > 0.0:
		dir = (p.global_position - global_position) * Vector3(1, 0, 1)
		sp = 5.0 if dir.length() > 1.5 else 0.0
		if role == "farmer" or woman:
			dir = -dir
			sp = 4.4
		elif d < 1.9 and _bite < 0.0:
			_bite = 1.2
			_work = 0.0
			p.hurt(10.0, "побили жители")
	else:
		_plan()
		dir = (_goal - global_position) * Vector3(1, 0, 1)
		if state == "walk" and dir.length() > 0.7:
			sp = 1.45
		elif state == "walk":
			_arrive()
		if d < 6.0 and _meet < 0.0 and int(village.rep) > -20 and state != "sleep":
			_meet = 60.0
			_wave = 1.6
			_yaw = atan2(-(p.global_position.x - global_position.x), -(p.global_position.z - global_position.z))
	if state == "sleep":
		if visible:
			visible = false
			collision_layer = 0
		return
	if not visible:
		visible = true
		collision_layer = G.LAYER_BODY
	if sp > 0.0:
		var q := dir.normalized()
		var c := global_position + Vector3(0, 0.6, 0)
		for a: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9]:
			var w := q.rotated(Vector3.UP, a)
			if G.ray(c, c + w * 1.1, G.SOLID, [get_rid()]).is_empty():
				q = w
				break
		_yaw = lerp_angle(_yaw, atan2(-q.x, -q.z), 1.0 - exp(-dt * 7.0))
	var f := Vector3(-sin(_yaw), 0, -cos(_yaw)) * sp
	velocity = Vector3(lerpf(velocity.x, f.x, dt * 8.0), velocity.y - 13.0 * dt, lerpf(velocity.z, f.z, dt * 8.0))
	var l := G.water.level(global_position)
	if l > -900.0 and global_position.y + 1.2 < l:
		velocity.y = 1.6
	rotation.y = _yaw
	var was := global_position
	move_and_slide()
	if is_on_wall() and sp > 0.0 and is_on_floor():
		velocity.y = 3.9
	if sp > 0.0 and was.distance_to(global_position) < sp * dt * 0.3:
		_stuck += dt
		if _stuck > 2.5:
			_stuck = 0.0
			# Застрял: выбирает другое место, а если далеко от чужих глаз - просто оказывается у цели.
			if _goal == home and global_position.distance_to(home) < 7.5:
				state = "sleep"  # дошёл до двери и вошёл
				global_position = home
			elif d > 25.0:
				global_position = _goal + Vector3(0, 0.5, 0)
			else:
				_goal = global_position + Vector3(G.rng.randf_range(-4, 4), 0, G.rng.randf_range(-4, 4))
	else:
		_stuck = maxf(0.0, _stuck - dt)
	_animate(dt, was.distance_to(global_position) / dt, d)


func _plan() -> void:
	if _t > 0.0:
		return
	_t = G.rng.randf_range(6.0, 14.0)
	var h := G.sky.hour() + float(seed_v % 10) * 0.08
	if h > 22.0 or h < 5.8:
		if global_position.distance_to(home) < 2.5 or global_position.distance_to(G.player.global_position) > 30.0:
			state = "sleep"
		else:
			_go(home)
		return
	if state == "sleep":
		state = "idle"
		global_position = home + Vector3(0, 0.3, 0)
		reset_physics_interpolation()
	if G.sky.rain > 0.45:
		if global_position.distance_to(home) > 2.0:
			_go(home)
		else:
			state = "idle"
		return
	if h > 18.6:
		var a := float(seed_v % 628) / 100.0
		var c: Vector3 = village.fire + Vector3(cos(a), 0, sin(a)) * 2.2
		if global_position.distance_to(c) > 1.6:
			_go(c)
		else:
			state = "sit"
			_yaw = atan2(-(village.fire.x - global_position.x), -(village.fire.z - global_position.z))
		return
	if G.rng.randf() < 0.22:
		var a := G.rng.randf() * TAU
		_go(village.fire + Vector3(cos(a), 0, sin(a)) * G.rng.randf_range(3.0, 10.0))
		return
	var site: Vector3 = village.get("site", Vector3.INF)
	var j := site if role == "builder" and site != Vector3.INF else job
	var r := 1.8 if role != "farmer" else 3.0
	_go(j + Vector3(G.rng.randf_range(-r, r), 0, G.rng.randf_range(-r, r)))


func _go(p: Vector3) -> void:
	_goal = p
	state = "walk"
	_t = 26.0


func _arrive() -> void:
	var h := G.sky.hour()
	var at_job := _goal.distance_to(job) < 5.0 or role == "builder"
	state = "work" if at_job and h > 5.8 and h < 18.6 and role != "trader" else "idle"
	_t = G.rng.randf_range(7.0, 16.0)


func hurt(dmg: float, _from: Vector3, who: Node3D) -> void:
	hp -= dmg
	G.snd.at("npc%d" % (1 + randi() % 3), global_position, 2.0, 0.4)
	Fx.burst(global_position + Vector3(0, 1.2, 0), Color("a8332a"), 6, 1.6, 0.03)
	if who == G.player:
		village.rep = int(village.rep) - 15
		_angry = 14.0
		for q in G.folk.people:
			if q.village == village and q.global_position.distance_to(global_position) < 18.0:
				q._angry = 12.0
		G.say("Жители это запомнят", "bad")
	if hp <= 0.0:
		dead = true
		village.pop = maxi(1, int(village.pop) - 1)
		village.rep = int(village.rep) - 30
		Fx.dust(global_position + Vector3(0, 0.8, 0), 1.6)
		G.folk.people.erase(self)
		queue_free()


func listen() -> void:
	_talk = 1.2


# --- движение тела


func _pose(b: String, r: Vector3, k: float) -> void:
	var i: int = B[b]
	var q := _sk.get_bone_pose_rotation(i)
	_sk.set_bone_pose_rotation(i, q.slerp(Quaternion.from_euler(r), k))


func _animate(dt: float, sp: float, dist: float) -> void:
	var far := dist > 8.0
	if far != _far:
		_far = far
		_mi.mesh = G.people(("woman" if woman else "man") + ("_far" if far else ""))
	if dist > 60.0:
		return
	var w := _want_tool()
	if w == "":
		_tool.mesh = null
	elif G.mesh(Items.get_def(w).get("m", w)) != _tool.mesh:
		_tool.mesh = G.mesh(Items.get_def(w).get("m", w))
	_walk += sp * dt * 3.6
	_work += dt
	var a := clampf(sp / 1.5, 0.0, 1.0)
	var k := 1.0 - exp(-dt * 12.0)
	var s := sin(_walk)
	var c := cos(_walk)
	var tm := Time.get_ticks_msec() * 0.001 + float(seed_v % 50)
	if state == "sit" and sp < 0.2:
		_sk.position.y = lerpf(_sk.position.y, -0.62, k)
		_pose("hips", Vector3(-0.15, 0, 0), k)
		for q: String in ["L", "R"]:
			_pose("leg" + q, Vector3(1.75, 0, 0), k)
			_pose("shin" + q, Vector3(-2.2, 0, 0), k)
			_pose("arm" + q, Vector3(0.7, 0, 0), k)
			_pose("fore" + q, Vector3(0.7, 0, 0), k)
		_pose("head", Vector3(sin(tm * 0.6) * 0.08, sin(tm * 0.4) * 0.35, 0), k)
		return
	_sk.position.y = lerpf(_sk.position.y, -absf(s) * 0.025 * a, k)
	var run := clampf((sp - 2.5) / 2.5, 0.0, 1.0)
	var L := lerpf(0.55, 0.95, run)
	_pose("legL", Vector3(s * L * a, 0, 0), k)
	_pose("legR", Vector3(-s * L * a, 0, 0), k)
	_pose("shinL", Vector3(-maxf(0.0, -c) * 1.0 * a - 0.03, 0, 0), k)
	_pose("shinR", Vector3(-maxf(0.0, c) * 1.0 * a - 0.03, 0, 0), k)
	_pose("spine", Vector3(-0.04 * a - run * 0.15, s * 0.06 * a, 0), k)
	if state == "work" and sp < 0.2:
		var u := fmod(_work, 1.3) / 1.3
		var up := smoothstep(0.0, 0.5, u) - smoothstep(0.5, 0.68, u)
		_pose("armR", Vector3(0.7 + up * 1.7, 0, 0.1), k)
		_pose("foreR", Vector3(0.5 + up * 0.5, 0, 0), k)
		_pose("armL", Vector3(0.7 + up * 1.2, 0, -0.1), k)
		_pose("foreL", Vector3(0.9, 0, 0), k)
		_pose("spine", Vector3(-0.35 + up * 0.35, 0, 0), k)
		_pose("head", Vector3(-0.2, 0, 0), k)
		if u < dt / 1.3 and dist < 26.0:
			G.snd.at({"farmer": "dig1", "builder": "nail", "smith": "anvil1", "hunter": "chop2"}.get(role, "step_grass1"), global_position, -9.0)
		return
	if _wave > 0.0:
		_pose("armR", Vector3(0.2, 0, 2.5), k)
		_pose("foreR", Vector3(0, 0, 0.35 + sin(tm * 11.0) * 0.35), k)
	else:
		_pose("armR", Vector3(-s * -0.45 * a, 0, 0.05), k)
		_pose("foreR", Vector3(0.18 + 0.3 * a + run * 0.9, 0, 0), k)
	_pose("armL", Vector3(-s * 0.45 * a, 0, -0.05), k)
	_pose("foreL", Vector3(0.18 + 0.3 * a + run * 0.9, 0, 0), k)
	_pose("hips", Vector3(0, s * 0.05 * a, 0), k)
	_pose("chest", Vector3(sin(tm * 1.6) * 0.015, -s * 0.07 * a, 0), k)
	var look := 0.0
	if dist < 7.0:
		var to := G.player.global_position - global_position
		look = clampf(angle_difference(_yaw, atan2(-to.x, -to.z)), -1.1, 1.1)
	_pose("head", Vector3(sin(tm * 0.7) * 0.05, look if dist < 7.0 else sin(tm * 0.37) * 0.4, 0), 1.0 - exp(-dt * 4.0))
