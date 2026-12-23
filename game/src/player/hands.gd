class_name Hands
extends Node3D
## Руки от первого лица. Вся сцена рук уменьшена и стоит у самого глаза - так инструмент не проходит сквозь стены.

const K := 0.34

var _r: Node3D
var _l: Node3D
var _ar: MeshInstance3D
var _al: MeshInstance3D
var _ri: Node3D
var _li: Node3D
var _rid := "-"
var _lid := "-"
var _kind := ""
var _t := 0.0
var _dur := 0.0
var _hit := false
var _fn := Callable()
var _bob := 0.0
var _sway := Vector2.ZERO
var _equip := 0.0
var _drawn := 0.0
var _light: OmniLight3D
var _glow: OmniLight3D
var pull := 0.0  # натяжение лука 0..1
var busy: bool:
	get: return _dur > 0.0

const REST_R := Vector3(0.40, -0.40, -0.62)
const REST_L := Vector3(-0.40, -0.44, -0.60)


func _ready() -> void:
	scale = Vector3.ONE * K
	_r = Node3D.new()
	_l = Node3D.new()
	add_child(_r)
	add_child(_l)
	_ar = _arm(_r)
	_al = _arm(_l)
	_light = OmniLight3D.new()
	_light.visible = false
	_light.light_cull_mask = 1
	add_child(_light)
	# Своим светом руки пересвечивает: для них отдельная слабая лампа.
	_glow = OmniLight3D.new()
	_glow.light_cull_mask = 2
	_glow.omni_range = 1.6
	_glow.light_energy = 0.5
	_glow.visible = false
	add_child(_glow)


func _arm(p: Node3D) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.material_override = G.mat("person")
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(m)
	return m


func shirt(c: Color) -> void:
	_ar.set_instance_shader_parameter("shirt", c)
	_al.set_instance_shader_parameter("shirt", c)


## Взять в руки то, что лежит в петле.
func refresh() -> void:
	var b := G.player.bag
	var c := Color("6b7849")
	if not b.wear.body.is_empty():
		c = {"coat_fur": Color("7a5a3e"), "coat_leather": Color("8a5a34"), "shirt": Color("c9b48a")}.get(b.wear.body.id, c)
	shirt(c)
	var r := b.hand()
	var id: String = "" if r.is_empty() else r.id
	if id != _rid:
		_rid = id
		_equip = 1.0
		if _ri:
			_ri.queue_free()
			_ri = null
		_ar.mesh = G.mesh("arm_r_grip" if id != "" else "arm_r_rest")
		if id != "":
			_ri = _hold(r, _r)
			G.snd.ui("equip", -18.0)
	id = "" if b.left.is_empty() else b.left.id
	if id != _lid:
		_lid = id
		if _li:
			_li.queue_free()
			_li = null
		_al.mesh = G.mesh("arm_l_grip" if id != "" else "arm_l_rest")
		if id != "":
			_li = _hold(b.left, _l)
	_lamp()


func _lamp() -> void:
	var on := false
	for s: Dictionary in [G.player.bag.left, G.player.bag.hand()]:
		if s.is_empty():
			continue
		var d := Items.get_def(s.id)
		if d.has("light") and s.get("lit", d.light.get("flame", false) == false and d.c == "raw"):
			_light.light_color = d.light.c
			_light.omni_range = d.light.r
			_light.light_energy = d.light.e
			on = true
			break
	_light.visible = on
	_glow.visible = on
	_glow.light_color = _light.light_color
	for m: Node in find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).layers = 2


func lit() -> bool:
	return _light.visible


func _hold(st: Dictionary, parent: Node3D) -> Node3D:
	var d := Items.get_def(st.id)
	var n := Node3D.new()
	parent.add_child(n)
	var m := G.item_model(st, n, false)
	var a := m.mesh.get_aabb()
	var s := m.scale
	var size := a.size * s
	var kind: String = d.get("tool", {}).get("kind", "")
	n.position = Vector3(0.0, -0.005, -0.085)
	if kind != "" and kind not in ["rock", "bucket", "water", "stick", "gun", "bow", "bellows"]:
		# Рукоять в кулаке, лезвие вперёд.
		n.rotation = Vector3(deg_to_rad(-16), 0, deg_to_rad(8))
		if kind in ["spear", "paddle", "rod"]:
			n.rotation = Vector3(deg_to_rad(-62), deg_to_rad(4), 0)
	elif kind == "gun":
		n.rotation = Vector3(0, deg_to_rad(2), 0)
	elif kind == "bow":
		n.rotation = Vector3(0, 0, deg_to_rad(12))
	else:
		var big := maxf(size.x, maxf(size.y, size.z))
		var k := 1.0
		if d.get("part", {}).get("real", false) or big > 0.62:
			k = clampf(0.55 / big, 0.12, 1.0)
		if d.has("part") and big > 1.0 and not d.part.get("real", false):
			# Длинномер держим поперёк, у плеча.
			k = 0.42
			n.rotation = Vector3(0.1, deg_to_rad(64), 0.05)
		m.scale = s * k
		m.position = -(a.position + a.size * 0.5) * s * k + Vector3(0, minf(size.y, 0.5) * k * 0.25, 0)
		n.position += Vector3(-0.02, 0.03, -0.03 - size.z * k * 0.25)
	if d.get("light", {}).get("flame", false) and st.get("lit", false):
		var f := G.model("flame_small", n, false)
		f.position = Vector3(0, a.end.y - 0.02, 0)
	return n


func redraw() -> void:
	_rid = "-"
	_lid = "-"
	refresh()


## Взмах: на середине движения вызывается fn.
func swing(kind: String, dur: float, fn: Callable) -> void:
	_kind = kind
	_dur = dur
	_t = 0.0
	_hit = false
	_fn = fn


func cancel() -> void:
	_dur = 0.0
	_fn = Callable()


static func _ease(a: float, b: float, t: float) -> float:
	return smoothstep(a, b, t)


func _process(dt: float) -> void:
	var p := G.player
	if p == null:
		return
	var sp := p.ground_speed()
	_bob += dt * sp * 2.1
	_sway = _sway.lerp(p.turn_rate * 0.012, 1.0 - exp(-dt * 9.0))
	_equip = move_toward(_equip, 0.0, dt * 4.5)
	var amp := clampf(sp / 5.0, 0.0, 1.0) * 0.022
	var b := Vector3(sin(_bob) * amp, -absf(cos(_bob)) * amp * 1.2 + sin(Time.get_ticks_msec() * 0.0014) * 0.003, 0)
	var rp := REST_R + b
	var lp := REST_L + Vector3(b.x, -b.y - amp * 1.2, 0)
	var rr := Vector3(0.20, 0.20, -0.05)
	var lr := Vector3(0.20, -0.20, 0.05)
	if _rid == "":
		rp += Vector3(0.02, -0.10, 0.06)
	if _lid == "":
		lp += Vector3(-0.02, -0.12, 0.06)
	rp.y -= _equip * 0.4
	if _dur > 0.0:
		_t += dt / _dur
		var t := minf(_t, 1.0)
		var up := _ease(0.0, 0.38, t) * (1.0 - _ease(0.40, 0.56, t))
		var down := _ease(0.42, 0.56, t) * (1.0 - _ease(0.62, 1.0, t))
		match _kind:
			"chop":
				rp += Vector3(0.08, 0.26, 0.14) * up + Vector3(-0.30, 0.02, -0.22) * down
				rr += Vector3(0.95, -0.25, -0.3) * up + Vector3(-0.85, 0.45, 0.45) * down
				lp += Vector3(0.24, 0.14, -0.1) * up + Vector3(0.2, 0.0, -0.2) * down
			"dig":
				rp += Vector3(-0.10, 0.10, 0.10) * up + Vector3(-0.16, -0.10, -0.34) * down
				rr += Vector3(-0.5, 0.15, 0) * up + Vector3(-1.05, 0.2, 0.2) * down
				lp += Vector3(0.36, 0.06, -0.12) * up + Vector3(0.34, -0.06, -0.36) * down
				lr += Vector3(-0.4, 0, 0) * down
			"scoop":
				rp += Vector3(-0.18, 0.04, -0.10) * up + Vector3(-0.22, -0.12, -0.30) * down
				lp += Vector3(0.20, 0.06, -0.10) * up + Vector3(0.24, -0.12, -0.30) * down
				rr += Vector3(-0.7, 0.3, 0.6) * down
				lr += Vector3(-0.7, -0.3, -0.6) * down
			"stab":
				rp += Vector3(0.02, 0.02, 0.20) * up + Vector3(-0.14, 0.12, -0.50) * down
			"take":
				rp += Vector3(-0.20, 0.10, -0.34) * sin(t * PI)
				rr += Vector3(-0.4, 0.2, 0.2) * sin(t * PI)
			"put":
				rp += Vector3(-0.16, 0.04, -0.36) * sin(t * PI)
			"rub":
				var w := sin(_t * TAU * 3.0)
				rp += Vector3(-0.28, 0.12, -0.12 + w * 0.09)
				lp += Vector3(0.28, 0.12, -0.12 - w * 0.09)
				rr += Vector3(-0.3, 0.7, 0.0)
				lr += Vector3(-0.3, -0.7, 0.0)
			"strike":
				rp += Vector3(-0.05, 0.16, 0.0) * up + Vector3(-0.30, 0.0, -0.12) * down
				lp += Vector3(0.28, 0.14, -0.14)
			"saw":
				var w := sin(_t * TAU * 2.0)
				rp += Vector3(-0.16, 0.06, -0.10 + w * 0.17)
				rr += Vector3(-0.5, 0.1, 0)
				lp += Vector3(0.10, 0.08, -0.14)
			"eat":
				rp = rp.lerp(Vector3(0.05, -0.17, -0.36), sin(minf(t * 1.6, 1.0) * PI * 0.5)) + Vector3(0, sin(_t * TAU * 3.0) * 0.012, 0)
			"cast":
				rr += Vector3(0.9, 0, 0) * up + Vector3(-0.6, 0, 0) * down
				rp += Vector3(0, 0.12, 0.08) * up
			"shoot":
				rp += Vector3(0, 0.03, 0.14) * (1.0 - _ease(0.0, 0.6, t))
				rr += Vector3(0.22, 0, 0) * (1.0 - _ease(0.0, 0.6, t))
			"paddle":
				var w := _t * TAU
				rp += Vector3(-0.18 + sin(w) * 0.1, 0.10 + cos(w) * 0.06, -0.1)
				lp += Vector3(0.12, 0.14, -0.1)
				rr += Vector3(sin(w) * 0.5, 0, 0.6)
		var at := 0.52 if _kind in ["chop", "dig", "scoop", "stab", "strike"] else 0.5
		if not _hit and _t >= at:
			_hit = true
			if _fn.is_valid():
				_fn.call()
		if _t >= 1.0:
			_dur = 0.0
	var bow := _rid == "bow"
	_drawn = lerpf(_drawn, pull, 1.0 - exp(-dt * 14.0))
	if bow or _rid == "musket":
		rp += Vector3(-0.24, 0.12, 0.0) * _drawn
		if bow:
			lp = lp.lerp(rp + Vector3(-0.10, 0.02, 0.10 + 0.22 * _drawn), _drawn)
		else:
			rp += Vector3(-0.10, 0.06, 0.0) * _drawn
	rp += Vector3(-_sway.x, _sway.y, 0)
	lp += Vector3(-_sway.x, _sway.y, 0)
	_r.position = rp
	_l.position = lp
	_r.rotation = rr
	_l.rotation = lr
	_light.position = lp + Vector3(0.1, 0.4, -0.3)
	_glow.position = lp + Vector3(0.3, 0.9, 0.2)
	if _light.visible:
		_light.light_energy *= 1.0 + sin(Time.get_ticks_msec() * 0.021) * 0.004
	visible = p.active and not p.asleep and (p.vehicle == null or p.acts.hand_kind() == "paddle" and p.vehicle._wing <= 0.0)
