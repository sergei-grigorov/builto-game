class_name Person
extends CharacterBody3D
## Житель деревни: работает днём, сидит у огня вечером, спит ночью. Скелет двигается кодом.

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
var _sk: Limbs
var _goal := Vector3.ZERO
var _t := 0.0
var _walk := 0.0
var _yaw := 0.0
var _stuck := 0.0
var _work := 0.0
var _tool: MeshInstance3D
var _angry := 0.0
var _bite := 0.0
var _talk := 0.0
var _wave := 0.0
var _meet := 0.0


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
	_sk = Limbs.new()
	add_child(_sk)
	var look: Array = ["woman0", "woman1", "woman0"] if woman else ["man0", "man1", "man2"]
	var body: String = look[(seed_v / 23) % 3]
	if role == "farmer" and not woman:
		body = "man2"
	_sk.setup(body, G.meta.rig, G.meta.parent, "person")
	var pal: Array = Folk.STYLE[v.style].cloth
	var mi := _sk.mi
	mi.set_instance_shader_parameter("shirt", pal[(seed_v / 11) % pal.size()])
	mi.set_instance_shader_parameter("pants", (pal[(seed_v / 13 + 2) % pal.size()] as Color).lerp(Color("5a4638"), 0.45))
	mi.set_instance_shader_parameter("skin", Folk.STYLE[v.style].skin * lerpf(0.92, 1.0, float(seed_v % 100) / 100.0))
	var hair: Array = [Color("7a4a2a"), Color("3a2a24"), Color("c07838"), Color("e8b858"), Color("c9c4bc")]
	if (Folk.STYLE[v.style].skin as Color).r < 0.85:
		hair = [Color("3a2a24"), Color("2a1e1c"), Color("4a3226")]
	mi.set_instance_shader_parameter("hair", hair[(seed_v / 17) % hair.size()])
	scale = Vector3.ONE * lerpf(0.94, 1.04, float((seed_v / 19) % 100) / 100.0)
	var at := BoneAttachment3D.new()
	_sk.add_child(at)
	at.bone_name = "handR"
	_tool = MeshInstance3D.new()
	Shade.cast(_tool, true)
	_tool.material_override = G.mat("solid")
	_tool.position = Vector3(0, -0.02, -0.06)
	_tool.rotation = Vector3(deg_to_rad(-80), 0, 0)
	at.add_child(_tool)
	_yaw = float(seed_v % 628) / 100.0


func title() -> String:
	return "%s, %s" % [pname, {"farmer": "земледелец", "builder": "строитель", "trader": "торговец", "smith": "кузнец", "hunter": "охотник", "fisher": "рыбак", "weaver": "ткач"}.get(role, "житель") if not woman else {"farmer": "земледелица", "builder": "строитель", "trader": "торговка", "smith": "кузнец", "hunter": "охотница", "fisher": "рыбачка", "weaver": "ткачиха"}.get(role, "жительница")]


func _want_tool() -> String:
	if state != "work":
		return "torch" if G.sky.is_night() and state == "walk" else ""
	return {"farmer": "hoe_iron", "builder": "hammer_iron", "smith": "hammer_iron", "hunter": "axe_iron", "fisher": "rod"}.get(role, "")


var _acc := 0.0


func _physics_process(dt: float) -> void:
	var off := global_position.distance_squared_to(G.player.global_position) > Creature.FAR_OFF * Creature.FAR_OFF
	if off:
		_acc += dt
		if Creature.ration(self, _acc):
			return
		dt = _acc
		_acc = 0.0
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
	if off:
		_yaw = Creature.glide(self, dir.normalized(), sp, _yaw, dt)
		_animate(dt, sp, d)
		return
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
	_sk.pose(b, r, k)


func _animate(dt: float, sp: float, dist: float) -> void:
	_sk.near(dist < 11.0)
	if dist > 60.0:
		return
	var w := _want_tool()
	if w == "":
		_tool.mesh = null
	elif G.mesh(Items.get_def(w).get("m", w)) != _tool.mesh:
		_tool.mesh = G.mesh(Items.get_def(w).get("m", w))
	_work += dt
	var a := clampf(sp / 0.9, 0.0, 1.0)
	var run := clampf((sp - 2.2) / 2.2, 0.0, 1.0)
	var k := 1.0 - exp(-dt * 14.0)
	var tm := Time.get_ticks_msec() * 0.001 + float(seed_v % 50)
	var leg := 0.65
	var swing := lerpf(0.55, 0.95, run) * lerpf(0.6, 1.0, a)
	_walk = fmod(_walk + Limbs.turn(sp * dt, leg, swing), TAU)
	var s := sin(_walk)
	var look := sin(tm * 0.37) * 0.4
	if dist < 7.0:
		var to := G.player.global_position - global_position
		look = clampf(angle_difference(_yaw, atan2(-to.x, -to.z)), -1.1, 1.1)
	if state == "sit" and sp < 0.2:
		# Сидит у огня: ноги вперёд, руки на коленях.
		_sk.shift("hips", Vector3(0, -0.53, 0), k)
		_pose("hips", Vector3.ZERO, k)
		_pose("chest", Vector3(sin(tm * 1.1) * 0.015, 0, sin(tm * 0.5) * 0.02), k)
		for q: String in ["L", "R"]:
			var o := 1.0 if q == "R" else -1.0
			_pose("leg" + q, Vector3(1.50, -0.18 * o, 0), k)
			_pose("arm" + q, Vector3(0.85, 0, 0.05 * o), k)
		_pose("head", Vector3(-0.10 + sin(tm * 0.6) * 0.06, look * 0.8, 0), 1.0 - exp(-dt * 4.0))
		return
	# Ноги и руки - цельные бруски: качаются от бедра и плеча крест-накрест, тело подпрыгивает в такт.
	_sk.shift("hips", Vector3(0, -leg * (1.0 - cos(s * swing)) * a, 0), k)
	_pose("hips", Vector3(-run * 0.08, -s * 0.06 * a, 0), k)
	for q: String in ["L", "R"]:
		_pose("leg" + q, Vector3(s * swing * a * (-1.0 if q == "R" else 1.0), 0, 0), k)
	if state == "work" and sp < 0.2:
		_labour(dt, k, dist)
		return
	_pose("chest", Vector3(0, s * 0.09 * a, 0), k)
	var calm := sin(tm * 1.7)
	for q: String in ["L", "R"]:
		var o := 1.0 if q == "R" else -1.0
		if q == "R" and _wave > 0.0:
			_pose("armR", Vector3(0.15, 0, 2.60 + sin(tm * 10.0) * 0.28), k)
			continue
		_pose("arm" + q, Vector3(s * o * swing * 0.95 * a + calm * 0.03, 0, (0.05 + calm * 0.025 + 0.06 * run) * o), k)
	_pose("head", Vector3(sin(tm * 0.7) * 0.05 + run * 0.06, look - s * 0.06 * a, sin(tm * 0.43) * 0.03), 1.0 - exp(-dt * 5.0))


## Работа: замах медленный, удар быстрый, отдача короткая. У каждого ремесла свой ход.
func _labour(_dt: float, k: float, dist: float) -> void:
	var tm := Time.get_ticks_msec() * 0.001
	if role in ["fisher", "weaver", "trader"]:
		var sway := sin(tm * 1.9) * (0.05 if role == "fisher" else 0.25)
		_pose("chest", Vector3(-0.05, 0, 0), k)
		_pose("armR", Vector3(1.15 + sway, 0, -0.06), k)
		_pose("armL", Vector3(1.15 - (0.0 if role == "fisher" else sway), 0, 0.06), k)
		_pose("head", Vector3(-0.22, sin(tm * 0.6) * 0.15, 0), k)
		return
	var period := 1.5 if role == "farmer" else 1.15
	var was := _work - _dt
	var u := fmod(_work, period) / period
	var up := smoothstep(0.0, 0.52, u) * (1.0 - smoothstep(0.56, 0.68, u))
	var hit := smoothstep(0.60, 0.68, u) * (1.0 - smoothstep(0.72, 1.0, u))
	_pose("chest", Vector3(-0.10 + up * 0.20 - hit * 0.18, up * -0.20 + hit * 0.14, 0), k)
	_pose("armR", Vector3(1.0 + up * 1.55 - hit * 0.25, 0, 0.04), k)
	_pose("armL", Vector3(1.0 + (up * 1.45 - hit * 0.2 if role == "farmer" else 0.0), 0, 0.16), k)
	_pose("head", Vector3(-0.24 + up * 0.22, 0, 0), k)
	if fmod(was, period) / period < 0.64 and u >= 0.64 and dist < 26.0:
		G.snd.at({"farmer": "dig1", "builder": "nail", "smith": "anvil1", "hunter": "chop2"}.get(role, "step_grass1"), global_position, -9.0)
