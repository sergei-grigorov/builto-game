class_name Machine
extends Node3D
## Механизмы на верёвках и блоках: подъёмная платформа, решётка ворот, подъёмный мост, канатная дорога, ворот и шлюпбалки.
## Стоячая часть - обычная деталь постройки, а ходит этот узел: платформа, решётка, настил, люлька или шлюпка на талях.

static var KINDS: Dictionary = Lang.deep({
	"mech_lift": {"name": "Подъёмная платформа", "size": Vector3(2.8, 0.3, 2.8), "h": 4.0, "most": 16.0, "step": 2.0, "need": {"log": 2, "rope": 1}, "speed": 1.1},
	"mech_gate": {"name": "Решётка ворот", "size": Vector3(3.6, 0.3, 0.5), "h": 3.0, "most": 3.0, "step": 0.0, "need": {}, "speed": 0.8},
	"mech_bridge": {"name": "Подъёмный мост", "size": Vector3(3.0, 0.3, 0.6), "h": 4.0, "most": 10.0, "step": 1.0, "need": {"plank": 3, "rope": 1}, "speed": 0.35},
	"mech_rope": {"name": "Опора канатной дороги", "size": Vector3(1.8, 0.3, 1.8), "h": 4.6, "most": 4.6, "step": 0.0, "need": {}, "speed": 5.0},
	"mech_winch": {"name": "Ворот", "size": Vector3(1.0, 0.3, 1.0), "h": 1.0, "most": 1.0, "step": 0.0, "need": {}, "speed": 1.0},
	"anchor_stone": {"name": "Каменный якорь", "size": Vector3(1.2, 0.3, 0.3), "h": 1.0, "most": 1.0, "step": 0.0, "need": {}, "speed": 3.0, "hold": 14000.0},
	"anchor_wood": {"name": "Деревянный якорь", "size": Vector3(1.2, 0.3, 0.3), "h": 1.0, "most": 1.0, "step": 0.0, "need": {}, "speed": 3.0, "hold": 24000.0},
	"anchor": {"name": "Железный якорь", "size": Vector3(1.2, 0.3, 0.3), "h": 1.0, "most": 1.0, "step": 0.0, "need": {}, "speed": 3.0, "hold": 90000.0},
	"davit": {"name": "Подъёмник для шлюпки", "size": Vector3(3.4, 0.3, 0.3), "h": 2.7, "most": 2.7, "step": 0.0, "need": {}, "speed": 0.5},
})
const WOOD := Color(0.66, 0.47, 0.29)
const FAR := 160.0  # самый длинный пролёт канатной дороги

var piece: Build.Piece
var want := -1.0  # куда идём: 0..1; -1 - стоим
var _body: AnimatableBody3D
var _ropes: MeshInstance3D
var _arms: Node3D
var _load: Node3D = null  # что тянет ворот
var _boat: Vehicle = null
var _boat_at := Transform3D.IDENTITY
var _sag: PackedVector3Array = []
var _snd := 0.0
var _drawn := -9.0


static func make(p: Build.Piece) -> Machine:
	var m := Machine.new()
	m.piece = p
	m.transform = p.xf
	return m


static func is_kind(id: String) -> bool:
	return KINDS.has(id)


## Высота, длина пролёта или вылет: сколько надстроено.
func h() -> float:
	return float(piece.data.h)


func k() -> float:
	return float(piece.data.get("k", 0.0))


# --- примерка


static func plan(st: Dictionary, hit: Dictionary, t: Build.Piece, yaw: float) -> Dictionary:
	var q: Dictionary = KINDS[st.id]
	if st.id == "davit" or KINDS[st.id].has("hold"):
		return _plan_davit(hit, t, st.id)
	var at: Vector3 = hit.position
	var s := Yard.ship_of(t)
	var bad := ""
	if (hit.normal as Vector3).y < 0.7:
		bad = Lang.t("Ставят на ровное место")
	elif s and st.id != "mech_winch":
		bad = Lang.t("Это для берега, на судне для груза есть рея с блоками")
	var why: String = {"mech_lift": Lang.t("Поднимает людей и груз. Потом можно надстроить выше"), "mech_gate": Lang.t("Поставь в проём стены: решётка ходит вверх и вниз"), "mech_bridge": Lang.t("Настил ложится туда, куда смотришь. Можно удлинить"), "mech_rope": Lang.t("Поставь две опоры и протяни канат от одной к другой"), "mech_winch": Lang.t("Подтащит канатом бревно, валун или лодку")}[st.id]
	return {"yard": true, "xf": Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, 0.15, 0)), "size": q.size, "data": {"form": "mech", "keel": s.rid if s else 0, "kind": st.id, "h": q.h, "k": 0.0}, "bad": bad, "target": t, "cost": 1, "why": why}


## Шлюпбалки встают на верх борта: две стойки, между ними висит шлюпка.
static func _plan_davit(hit: Dictionary, t: Build.Piece, id := "davit") -> Dictionary:
	var s := Yard.ship_of(t)
	var out := {"yard": true, "xf": Transform3D(Basis.IDENTITY, hit.position), "size": KINDS[id].size, "data": {"form": "mech", "keel": s.rid if s else 0, "kind": id, "h": KINDS[id].h, "k": 0.0}, "bad": "", "target": t, "cost": 1, "why": Lang.t("Стоит на палубе у борта: поднимает шлюпку из воды и, задирая стрелы, ставит на палубу") if id == "davit" else Lang.t("Висит на балке у борта, лучше ближе к носу. По приказу уходит на дно на канате")}
	if s == null or s.ribs.size() < 3:
		out.bad = Lang.t("%s: место на борту судна") % KINDS[id].name
		return out
	var o: Vector3 = s.xf.affine_inverse() * (hit.position as Vector3)
	var side := 1.0 if o.z >= 0.0 else -1.0
	var top := edge(s.host.parts if s.host else Balcony._all(s), s, o.x, side)
	if top.y == -INF:
		out.bad = Lang.t("Сначала обшей борт")
		return out
	if id == "davit":
		# Ставят на палубу у борта: стойки достают до настила.
		var deck := top.y - 1.1
		var bd := 1e9
		for p: Build.Piece in s.host.parts if s.host else Balcony._all(s):
			if p.data.get("form", "") != "deck" or int(p.data.get("keel", 0)) != s.rid:
				continue
			var w: Vector3 = s.xf.affine_inverse() * ((p.xf if s.host == null else s.host.global_transform * p.xf) * Vector3.ZERO)
			var d := absf(w.x - o.x) + absf(w.y - (top.y - 0.9)) * 1.5
			if d < bd and w.y < top.y + 0.1:
				bd = d
				deck = w.y + 0.05
		if bd > 90.0:
			out.bad = Lang.t("Сначала настели палубу")
			return out
		out.data.foot = snappedf(clampf(top.y - deck, 0.15, 2.4), 0.01)
	else:
		out.data.big = snappedf(clampf(s.len() / 15.0, 0.7, 1.9), 0.05)
	# Ось поворота вдоль судна, наружу - z балки.
	var b := s.xf.basis * Basis(Vector3(side, 0, 0), Vector3.UP, Vector3(0, 0, side))
	out.xf = Transform3D(b.orthonormalized(), s.xf * Vector3(o.x, top.y + 0.02, top.z))
	return out


## Верх борта у этого места, в осях киля.
static func edge(all: Array, s: Yard.Ship, x: float, side: float) -> Vector3:
	var top := Vector3(0, -INF, 0)
	for p: Build.Piece in all:
		if not p.data.get("form", "") in ["skin", "cap", "port"] or int(p.data.get("keel", 0)) != s.rid:
			continue
		var e: Array = p.data.get("e", [])
		var m := p.xf if s.host == null else s.host.global_transform * p.xf
		for i in e.size() / 3:
			var w: Vector3 = s.xf.affine_inverse() * (m * Vector3(e[i * 3], e[i * 3 + 1], e[i * 3 + 2]))
			if absf(w.x - x) < 1.1 and w.z * side > 0.3 and w.y > top.y:
				top = w
	return top


# --- вид стоячей части


static func soup(s: Shaped.Soup, data: Dictionary) -> void:
	var H := float(data.h)
	match str(data.kind):
		"mech_lift":
			var top := H + 2.5
			for x: float in [-1.28, 1.28]:
				for z: float in [-1.28, 1.28]:
					Props.bar(s, Vector3(x, -1.0, z), Vector3(x, top, z), 0.10, 0.10, WOOD, 12.0)
			for y: float in [top - 0.1, 2.3 if H > 3.0 else -9.0]:
				if y < 0.0:
					continue
				for e: float in [-1.28, 1.28]:
					Props.bar(s, Vector3(-1.45, y, e), Vector3(1.45, y, e), 0.08, 0.09, WOOD * 0.9, 12.0)
					if y > 2.4:
						Props.bar(s, Vector3(e, y - 0.02, -1.45), Vector3(e, y - 0.02, 1.45), 0.08, 0.09, WOOD * 0.94, 12.0)
			# Раскосы, чтобы вышка не шаталась.
			for e: float in [-1.33, 1.33]:
				Props.bar(s, Vector3(e, 0.1, -1.2), Vector3(e, minf(top - 0.4, 3.4), 1.2), 0.045, 0.06, WOOD * 0.82, 12.0)
			Props.bar(s, Vector3(0, top - 0.02, -1.45), Vector3(0, top - 0.02, 1.45), 0.10, 0.11, WOOD * 0.85, 12.0)
			_wheel(s, Vector3(1.55, 1.1, 0), Vector3.RIGHT, 0.55)
		"mech_gate":
			for x: float in [-1.65, 1.65]:
				Props.bar(s, Vector3(x, -0.8, 0), Vector3(x, H * 2.0 + 0.3, 0), 0.15, 0.17, WOOD, 12.0)
			for y: float in [H + 0.25, H * 2.0 + 0.2]:
				Props.bar(s, Vector3(-1.95, y, 0.24), Vector3(1.95, y, 0.24), 0.07, 0.13, WOOD * 0.88, 12.0)
				Props.bar(s, Vector3(-1.95, y, -0.24), Vector3(1.95, y, -0.24), 0.07, 0.13, WOOD * 0.88, 12.0)
			_wheel(s, Vector3(1.98, 1.1, 0), Vector3.RIGHT, 0.42)
		"mech_bridge":
			for x: float in [-1.3, 1.3]:
				Props.bar(s, Vector3(x, -1.0, 0.1), Vector3(x, 3.5, 0.1), 0.15, 0.15, WOOD, 12.0)
				Props.bar(s, Vector3(x, 0.1, 1.5), Vector3(x, 2.3, 0.2), 0.08, 0.08, WOOD * 0.85, 12.0)
			Props.bar(s, Vector3(-1.6, 3.4, 0.1), Vector3(1.6, 3.4, 0.1), 0.13, 0.13, WOOD * 0.9, 12.0)
			Props.bar(s, Vector3(-1.45, -0.03, 0.1), Vector3(1.45, -0.03, 0.1), 0.14, 0.12, WOOD * 0.8, 12.0)
			_wheel(s, Vector3(1.6, 1.1, 0.1), Vector3.RIGHT, 0.45)
		"mech_rope":
			for x: float in [-0.75, 0.75]:
				for z: float in [-0.75, 0.75]:
					Props.bar(s, Vector3(x * 1.1, -1.0, z * 1.1), Vector3(x * 0.3, H, z * 0.3), 0.09, 0.09, WOOD, 12.0)
				Props.bar(s, Vector3(x * 0.8, 1.6, -0.62), Vector3(x * 0.8, 1.6, 0.62), 0.05, 0.07, WOOD * 0.86, 12.0)
				Props.bar(s, Vector3(-0.62, 1.75, x * 0.8), Vector3(0.62, 1.75, x * 0.8), 0.05, 0.07, WOOD * 0.86, 12.0)
			Props.bar(s, Vector3(-1.5, H, 0), Vector3(1.5, H, 0), 0.10, 0.11, WOOD * 0.9, 12.0)
			for x: float in [-1.25, 1.25]:
				_wheel(s, Vector3(x, H + 0.28, 0), Vector3.RIGHT, 0.24)
			_wheel(s, Vector3(0.95, 1.1, 0), Vector3.RIGHT, 0.42)
		"mech_winch":
			for e: float in [-0.42, 0.42]:
				Props.bar(s, Vector3(e, -0.6, -0.35), Vector3(e, 0.95, 0), 0.07, 0.07, WOOD, 12.0)
				Props.bar(s, Vector3(e, -0.6, 0.35), Vector3(e, 0.95, 0), 0.07, 0.07, WOOD, 12.0)
			Shaped.lathe(s, Vector3(0, 0.86, 0), Vector3.RIGHT, [[0.13, -0.41], [0.165, -0.38], [0.165, 0.38], [0.13, 0.41]], Color(WOOD * 0.8, 1.0), 12.0, 14)
			for i in 7:
				Props.hoop(s, Vector3(-0.27 + i * 0.09, 0.86, 0), Vector3.RIGHT, 0.165, 0.044, Color(0.78, 0.66, 0.42) * (0.95 + 0.05 * (i % 2)), 22.0, 16)
			_wheel(s, Vector3(0.60, 0.86, 0), Vector3.RIGHT, 0.46)
		"anchor", "anchor_wood", "anchor_stone":
			# Крамбол: короткая балка наружу с блоком на конце и вьюшка с канатом у борта.
			var g := float(data.get("big", 1.0))
			Props.bar(s, Vector3(0, 0.06, -0.75), Vector3(0, 0.22, 0.75), 0.10 * g, 0.10 * g, WOOD * 0.9, 12.0)
			Props.bar(s, Vector3(0, 0.0, 0.05), Vector3(0, -0.62, -0.02), 0.07 * g, 0.06, WOOD * 0.78, 12.0)
			Props.bar(s, Vector3(-0.07 * g, 0.20, 0.72), Vector3(0.07 * g, 0.20, 0.72), 0.10 * g, 0.10 * g, Props.IRON)
			for i in 6:
				var x := -0.30 + i * 0.12
				Props.bar(s, Vector3(x, -0.35, -0.55), Vector3(x + 0.09, -0.35, -0.55), 0.17, 0.17, Color(0.78, 0.66, 0.42))
			Props.bar(s, Vector3(-0.42, -0.35, -0.55), Vector3(0.50, -0.35, -0.55), 0.05, 0.05, WOOD * 0.7, 12.0)
		"davit":
			# Стойки от палубы до планширя, на них качаются стрелы.
			var foot := float(data.get("foot", 1.0))
			for x: float in [-1.3, 1.3]:
				Props.bar(s, Vector3(x, -foot, -0.22), Vector3(x, 0.08, -0.12), 0.09, 0.09, WOOD * 0.8, 12.0)
				Props.bar(s, Vector3(x, -foot + 0.05, -0.95), Vector3(x, -0.05, -0.18), 0.055, 0.055, WOOD * 0.72, 12.0)
				Props.bar(s, Vector3(x - 0.17, 0.05, -0.05), Vector3(x + 0.17, 0.05, -0.05), 0.10, 0.06, Color(0.78, 0.66, 0.42))
			Props.bar(s, Vector3(-1.4, -foot + 0.04, -0.60), Vector3(1.4, -foot + 0.04, -0.60), 0.06, 0.05, WOOD * 0.75, 12.0)


## Колесо с ручками, которое крутят, чтобы выбрать канат.
static func _wheel(s: Shaped.Soup, c: Vector3, axis: Vector3, r: float) -> void:
	var u := axis.cross(Vector3.UP).normalized()
	var v := u.cross(axis).normalized()
	Props.hoop(s, c, axis, r, 0.040, WOOD * 0.75, 12.0)
	for i in 4:
		var a := i * TAU / 4.0
		Props.bar(s, c, c + (u * cos(a) + v * sin(a)) * r * 1.24, 0.030, 0.030, WOOD * 0.95, 12.0)
	Props.bar(s, c - axis * 0.12, c + axis * 0.05, 0.06, 0.06, Props.IRON)


static func shapes(data: Dictionary) -> Array[Shape3D]:
	var H := float(data.h)
	var out: Array[Shape3D] = []
	var post := func(x: float, z: float, y0: float, y1: float, w: float) -> void:
		out.append(Shaped._hull_of(Vector3(x, y0, z), Vector3(x, y1, z), Vector3(w, 0, 0), Vector3(0, 0, w)))
	match str(data.kind):
		"mech_lift":
			for x: float in [-1.28, 1.28]:
				for z: float in [-1.28, 1.28]:
					post.call(x, z, -0.2, H + 2.5, 0.10)
			post.call(1.55, 0.0, 0.5, 1.7, 0.10)
		"mech_gate":
			for x: float in [-1.65, 1.65]:
				post.call(x, 0.0, -0.2, H * 2.0 + 0.3, 0.17)
			out.append(Shaped._hull_of(Vector3(-1.9, H + 0.25, 0), Vector3(1.9, H + 0.25, 0), Vector3(0, 0.13, 0), Vector3(0, 0, 0.30)))
			post.call(1.98, 0.0, 0.6, 1.6, 0.10)
		"mech_bridge":
			for x: float in [-1.3, 1.3]:
				post.call(x, 0.1, -0.2, 3.5, 0.15)
			out.append(Shaped._hull_of(Vector3(-1.4, -0.05, 0.1), Vector3(1.4, -0.05, 0.1), Vector3(0, 0.12, 0), Vector3(0, 0, 0.15)))
			post.call(1.6, 0.1, 0.6, 1.6, 0.10)
		"mech_rope":
			for x: float in [-0.75, 0.75]:
				for z: float in [-0.75, 0.75]:
					out.append(Shaped._hull_of(Vector3(x * 1.1, -0.2, z * 1.1), Vector3(x * 0.3, H, z * 0.3), Vector3(0.09, 0, 0), Vector3(0, 0, 0.09)))
			post.call(0.95, 0.0, 0.7, 1.5, 0.08)
		"mech_winch":
			out.append(Shaped._hull_of(Vector3(0, -0.15, 0), Vector3(0, 1.1, 0), Vector3(0.55, 0, 0), Vector3(0, 0, 0.32)))
		"anchor", "anchor_wood", "anchor_stone":
			out.append(Shaped._hull_of(Vector3(0, 0.12, -0.7), Vector3(0, 0.22, 0.7), Vector3(0.10, 0, 0), Vector3(0, 0.10, 0)))
		"davit":
			for x: float in [-1.3, 1.3]:
				post.call(x, -0.18, -minf(1.6, float(data.get("foot", 1.0))), 0.1, 0.10)
	return out


# --- ходячая часть


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ropes = MeshInstance3D.new()
	_ropes.material_override = G.mat("solid")
	Shade.cast(_ropes, false)
	add_child(_ropes)
	var s := Shaped.Soup.new()
	var kind: String = piece.data.kind
	if kind == "davit":
		_arms = Node3D.new()
		add_child(_arms)
		_davits(s)
		_show(s, _arms)
		_find_boat.call_deferred()
		return
	if KINDS[kind].has("hold"):
		_arms = Node3D.new()
		add_child(_arms)
		_anchor(s, kind, float(piece.data.get("big", 1.0)))
		_show(s, _arms)
		_low = float(piece.data.get("low", 0.0))
		_drawn = -9.0
		return
	if kind == "mech_winch":
		return
	_body = AnimatableBody3D.new()
	_body.sync_to_physics = false
	_body.collision_layer = G.LAYER_BUILD
	_body.collision_mask = 0
	_body.set_meta("pid", piece.id)
	add_child(_body)
	var box := func(c: Vector3, e: Vector3) -> void:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = e * 2.0
		cs.shape = b
		cs.position = c
		_body.add_child(cs)
	match kind:
		"mech_lift":
			for i in 8:
				var x := -1.02 + i * 0.29
				Props.bar(s, Vector3(x, 0, -1.15), Vector3(x, 0, 1.15), 0.14, 0.03, WOOD * (0.95 + 0.07 * (i % 3)), 12.0)
			for z: float in [-0.95, 0.95]:
				Props.bar(s, Vector3(-1.15, -0.08, z), Vector3(1.15, -0.08, z), 0.07, 0.06, WOOD * 0.8, 12.0)
			box.call(Vector3(0, -0.04, 0), Vector3(1.16, 0.075, 1.16))
		"mech_gate":
			for i in 8:
				var x := -1.33 + i * 0.38
				Props.bar(s, Vector3(x, 0.16, 0), Vector3(x, h() + 0.05, 0), 0.045, 0.045, WOOD * 0.72, 12.0)
				Shaped._beam(s, PackedVector3Array([Vector3(x, 0.17, 0), Vector3(x, 0.0, 0)]), [Vector3(0.045, 0, 0), Vector3(0.004, 0, 0)], [Vector3(0, 0, 0.045), Vector3(0, 0, 0.004)], Props.IRON, 0.0)
			for i in 6:
				var y := 0.42 + i * 0.5
				Props.bar(s, Vector3(-1.48, y, 0), Vector3(1.48, y, 0), 0.055, 0.04, WOOD * 0.8, 12.0)
			box.call(Vector3(0, h() * 0.5 + 0.05, 0), Vector3(1.48, h() * 0.5 - 0.03, 0.05))
		"mech_bridge":
			var L := h()
			for i in int(L / 0.3):
				Props.bar(s, Vector3(-1.15, 0, -0.15 - i * 0.3), Vector3(1.15, 0, -0.15 - i * 0.3), 0.14, 0.04, WOOD * (0.92 + 0.09 * (i % 3)), 12.0)
			for x: float in [-0.95, 0.95]:
				Props.bar(s, Vector3(x, -0.10, 0), Vector3(x, -0.10, -L + 0.05), 0.08, 0.07, WOOD * 0.78, 12.0)
			box.call(Vector3(0, -0.04, -L * 0.5), Vector3(1.16, 0.08, L * 0.5))
			_body.position = Vector3(0, 0.02, -0.05)
		"mech_rope":
			for i in 5:
				Props.bar(s, Vector3(-0.48 + i * 0.24, 0, -0.75), Vector3(-0.48 + i * 0.24, 0, 0.75), 0.115, 0.03, WOOD * (0.95 + 0.06 * (i % 3)), 12.0)
			for x: float in [-0.60, 0.60]:
				for z: float in [-0.75, 0.75]:
					Props.bar(s, Vector3(x, -0.05, z), Vector3(x, 0.95, z), 0.04, 0.04, WOOD * 0.8, 12.0)
					Props.bar(s, Vector3(x, 0.93, z), Vector3(0, 2.15, 0), 0.016, 0.016, Color(0.76, 0.64, 0.42))
			for y: float in [0.5, 0.9]:
				for x: float in [-0.60, 0.60]:
					Props.bar(s, Vector3(x, y, -0.78), Vector3(x, y, 0.78), 0.03, 0.04, WOOD * 0.9, 12.0)
				Props.bar(s, Vector3(-0.62, y, 0.75), Vector3(0.62, y, 0.75), 0.03, 0.04, WOOD * 0.9, 12.0)
			Props.bar(s, Vector3(-0.18, 2.2, 0), Vector3(0.18, 2.2, 0), 0.05, 0.10, Props.IRON)
			box.call(Vector3(0, -0.03, 0), Vector3(0.62, 0.06, 0.78))
			box.call(Vector3(-0.60, 0.5, 0), Vector3(0.04, 0.46, 0.76))
			box.call(Vector3(0.60, 0.5, 0), Vector3(0.04, 0.46, 0.76))
			box.call(Vector3(0, 0.5, 0.75), Vector3(0.60, 0.46, 0.04))
			_body.visible = false
	_show(s, _body)
	_place(true)


## Перекрасили: ходячая часть собирается заново.
func repaint() -> void:
	for n in get_children():
		n.queue_free()
	_body = null
	_arms = null
	_ready()


func _show(s: Shaped.Soup, on: Node3D) -> void:
	if piece.data.has("paint"):
		for i in s.c.size():
			Shaped._coat(s, i, Color(str(piece.data.paint)))
	var m := MeshInstance3D.new()
	m.mesh = Shaped.to_mesh(s)
	m.material_override = G.mat("solid")
	Shade.cast(m, true)
	on.add_child(m)


var _low := 0.0  # сколько каната вытравлено, м
var _lies := 0.0  # насколько лёг на дно
var _bed := Transform3D()  # где лежит, в мире: рым и куда смотрит веретено


## Место якоря на дне: в стороне от борта, веретено к судну и чуть приподнято канатом, шток плашмя, нижний рог в грунте.
func _lay(top: Vector3, g: float) -> Transform3D:
	var out := (global_basis.z * Vector3(1, 0, 1)).normalized()
	var at := top + out * clampf(_low * 0.7, 1.2, 7.0)
	at.y = (G.world.surface(at.x, at.z, top.y) if G.terrain.loaded(at) else G.world.height(at.x, at.z)) + 0.30 * g
	var y := (-out + Vector3(0, 0.12, 0)).normalized()
	var z := Vector3.UP.cross(out).normalized()
	return Transform3D(Basis(y.cross(z).normalized(), y, z), at)


## Сам якорь: рым вверху в нуле, лапы внизу.
static func _anchor(s: Shaped.Soup, kind: String, g: float) -> void:
	var from := s.v.size()
	match kind:
		"anchor_stone":
			# Плоский камень с кольцом и двумя деревянными лапами крест-накрест.
			Shaped._beam(s, PackedVector3Array([Vector3(0, -0.12, 0), Vector3(0, -0.40, 0), Vector3(0, -0.86, 0), Vector3(0, -0.98, 0)]), [Vector3(0.14, 0, 0), Vector3(0.24, 0, 0), Vector3(0.33, 0, 0), Vector3(0.28, 0, 0)], [Vector3(0, 0, 0.09), Vector3(0, 0, 0.13), Vector3(0, 0, 0.15), Vector3(0, 0, 0.11)], Color(0.55, 0.55, 0.57), 13.0)
			Props.bar(s, Vector3(-0.62, -0.80, 0), Vector3(0.62, -0.80, 0), 0.045, 0.045, WOOD * 0.8, 12.0)
			Props.bar(s, Vector3(0, -0.66, -0.55), Vector3(0, -0.66, 0.55), 0.045, 0.045, WOOD * 0.85, 12.0)
			Props.bar(s, Vector3(0, 0.02, 0), Vector3(0, -0.20, 0), 0.05, 0.05, Color(0.76, 0.64, 0.42))
		"anchor_wood":
			# Дубовый якорь с каменным штоком.
			Props.bar(s, Vector3(0, 0.0, 0), Vector3(0, -1.25, 0), 0.075, 0.075, WOOD * 0.9, 12.0)
			for e: float in [-1.0, 1.0]:
				Props.bar(s, Vector3(0, -1.22, 0), Vector3(0.52 * e, -0.80, 0), 0.07, 0.065, WOOD * 0.82, 12.0)
				Props.bar(s, Vector3(0.44 * e, -0.86, 0), Vector3(0.62 * e, -0.66, 0), 0.05, 0.04, Props.IRON)
			Props.bar(s, Vector3(0, -0.24, -0.62), Vector3(0, -0.24, 0.62), 0.11, 0.10, Color(0.56, 0.56, 0.58), 13.0)
			for z: float in [-0.10, 0.10]:
				Props.bar(s, Vector3(0, -0.24, z - 0.02), Vector3(0, -0.24, z + 0.02), 0.13, 0.12, Color(0.76, 0.64, 0.42))
		_:
			# Адмиралтейский: веретено, рога с лапами, деревянный шток поперёк.
			Props.bar(s, Vector3(0, -0.05, 0), Vector3(0, -1.35, 0), 0.055, 0.055, Props.IRON)
			for e: float in [-1.0, 1.0]:
				var p := PackedVector3Array([Vector3(0, -1.36, 0), Vector3(0.26 * e, -1.28, 0), Vector3(0.46 * e, -1.08, 0), Vector3(0.56 * e, -0.80, 0)])
				Shaped._beam(s, p, [Vector3(0, 0.06, 0), Vector3(-0.03 * e, 0.05, 0), Vector3(-0.045 * e, 0.03, 0), Vector3(-0.02 * e, 0.0, 0)], [Vector3(0, 0, 0.055), Vector3(0, 0, 0.05), Vector3(0, 0, 0.04), Vector3(0, 0, 0.02)], Props.IRON, 0.0)
				Shaped._beam(s, PackedVector3Array([Vector3(0.42 * e, -1.10, 0), Vector3(0.50 * e, -0.80, 0)]), [Vector3(0, 0, 0.15), Vector3(0, 0, 0.03)], [Vector3(0.02, 0, 0), Vector3(0.012, 0, 0)], Props.IRON * 1.1, 0.0)
			Shaped._beam(s, PackedVector3Array([Vector3(0, -0.22, -0.66), Vector3(0, -0.22, 0), Vector3(0, -0.22, 0.66)]), [Vector3(0.045, 0, 0), Vector3(0.085, 0, 0), Vector3(0.045, 0, 0)], [Vector3(0, 0.045, 0), Vector3(0, 0.085, 0), Vector3(0, 0.045, 0)], WOOD * 0.7, 12.0)
			Props.hoop(s, Vector3(0, 0.02, 0), Vector3.BACK, 0.10, 0.022, Props.IRON, 0.0, 14)
	for i in range(from, s.v.size()):
		s.v[i] *= g


## Удержат ли судно его якоря: доля от нужного. Шлюпку привязывают, встречные суда со своими якорями.
static func grip(v: Vehicle) -> float:
	if v._len < 7.0 or v.folk != "" or not v._wheels.is_empty() or v.tow_slip >= 0 and not v.tow.is_empty():
		return 1.0
	var h := 0.0
	for p in v.sort("form:mech") + v.sort("item:anchor").filter(func(q: Build.Piece) -> bool: return q.data.get("form", "") != "mech"):
		if p.item == "anchor" or p.data.has("kind") and KINDS.get(str(p.data.kind), {}).has("hold"):
			h += float(KINDS.get(str(p.data.get("kind", "anchor")), KINDS.anchor).hold)
	return clampf(h / maxf(v.mass, 1.0), 0.0, 1.0)


## Якорь уходит на дно и возвращается к балке вместе с приказом стоять.
func _drop_anchor(dt: float) -> void:
	var v := ship()
	var g := float(piece.data.get("big", 1.0))
	var hang := 0.30
	if v and v.moored and v._afloat and v.tow.is_empty():
		var tip := global_transform * Vector3(0, 0.1, 0.72)
		var bed := G.world.surface(tip.x, tip.z, tip.y) if G.terrain.loaded(tip) else G.world.height(tip.x, tip.z)
		hang = clampf(tip.y - bed - 1.0 * g, 0.3, 60.0)
		if not v.weigh.is_empty() and v.weigh.up:
			hang = lerpf(hang, 0.30, float(v.weigh.k))  # канат идёт вместе с руками
	var to := move_toward(_low, hang, dt * (float(KINDS[piece.data.kind].speed) if hang > _low else 4.0))
	if absf(to - _low) > 0.0001 or _drawn < 0.0:
		if _low < 1.4 and to >= 1.4:
			Fx.splash(global_transform * Vector3(0, -1.6, 0.72), 1.0)
			G.snd.any("splash", 3, global_position, 0.0)
		_snd -= dt
		if _snd < 0.0 and absf(to - hang) > 0.3:
			_snd = 0.8
			G.snd.any("creak", 3, global_position, -10.0)
		_low = to
		piece.data.low = snappedf(_low, 0.1)
		_drawn = 1.0
	# Канат висит отвесно, даже когда судно кренится.
	var tip := Vector3(0, 0.10, 0.72)
	var inv := global_transform.affine_inverse()
	var down := inv.basis * Vector3.DOWN
	_arms.position = tip + down * _low
	_arms.basis = inv.basis * Basis(Vector3.UP, global_rotation.y) if _low > 0.6 else Basis.IDENTITY
	# Дошёл до дна - ложится на бок в стороне от борта, рогом в грунт, а канат тянется к нему наискось. Стоймя под килем он не висит.
	_lies = move_toward(_lies, 1.0 if v and v.moored and _low > 1.4 and absf(_low - hang) < 0.15 and v.weigh.is_empty() else 0.0, dt * 0.5)
	if _lies <= 0.0:
		_bed = Transform3D()
	else:
		var top := global_transform * tip
		if _bed == Transform3D() or G.flat(_bed.origin - top).length() > _low * 0.9 + 6.0:
			_bed = _lay(top, g)
		var to_ := inv * _bed
		var q := smoothstep(0.0, 1.0, _lies)
		_arms.position = _arms.position.lerp(to_.origin, q)
		_arms.basis = _arms.basis.orthonormalized().slerp(to_.basis.orthonormalized(), q)
	if _ropes.mesh == null:
		_ropes.mesh = Rig._mesh_of("tube")
		G.dye(_ropes, "tint", Color("b99a63"))
	Rig._stretch(_ropes, tip, _arms.position, 0.045 * g)


## Пара гнутых балок с блоками на концах.
func _davits(s: Shaped.Soup) -> void:
	for x: float in [-1.3, 1.3]:
		# Каждая стрела - две жерди, связанные верёвкой, с загнутым концом.
		for e: float in [-0.055, 0.055]:
			var p := PackedVector3Array()
			var side := []
			var up := []
			for i in 7:
				var a := i / 6.0
				p.append(Vector3(x + e * (1.0 - a * 0.5), 0.02 + 2.52 * sin(minf(a * 1.2, 1.0) * PI * 0.5), 0.62 * a * a * a))
				var w := lerpf(0.055, 0.042, a)
				side.append(Vector3(w, 0, 0))
				up.append(Vector3(0, 0, w) if i < 4 else Vector3(0, w * 0.8, -w * 0.6))
			Shaped._beam(s, p, side, up, WOOD * (1.05 if e > 0.0 else 0.92), 12.0)
		for y: float in [0.35, 0.95, 1.55]:
			Props.bar(s, Vector3(x - 0.13, y, 0.02), Vector3(x + 0.13, y, 0.02), 0.075, 0.045, Color(0.78, 0.66, 0.42))
		Props.bar(s, Vector3(x, 2.50, 0.55), Vector3(x, 2.28, 0.55), 0.055, 0.09, WOOD * 0.6, 12.0)
	Props.bar(s, Vector3(-1.3, 1.25, 0.02), Vector3(1.3, 1.25, 0.02), 0.04, 0.04, WOOD * 0.85, 12.0)


## Где висит тело механизма при таком ходе.
func pose(t: float) -> Transform3D:
	match str(piece.data.kind):
		"mech_lift":
			return Transform3D(Basis.IDENTITY, Vector3(0, 0.02 + t * h(), 0))
		"mech_gate":
			return Transform3D(Basis.IDENTITY, Vector3(0, -0.12 + t * (h() - 0.1), 0))
		"mech_bridge":
			return Transform3D(Basis(Vector3.RIGHT, lerpf(_rest(), 1.42, t)), Vector3(0, 0.02, -0.05))
		"mech_rope":
			if _sag.is_empty():
				return Transform3D.IDENTITY
			var f := t * (_sag.size() - 1)
			var i := clampi(int(f), 0, _sag.size() - 2)
			var way := (_sag[-1] - _sag[0]) * Vector3(1, 0, 1)
			var b := Basis.looking_at(way.normalized(), Vector3.UP)
			return global_transform.affine_inverse() * Transform3D(b, _sag[i].lerp(_sag[i + 1], f - i) - Vector3(0, 2.26, 0))
	return Transform3D.IDENTITY


## Угол, при котором конец настила ложится на другой берег.
func _rest() -> float:
	var y := -9.0
	var tip := global_transform * Vector3(0, 0, -h())
	var skip: Array[RID] = []
	if _body:
		skip.append(_body.get_rid())
	var hit := G.ray(tip + Vector3(0, 1.6, 0), tip - Vector3(0, 1.6, 0), G.LAYER_TERRAIN | G.LAYER_BUILD, skip)
	if not hit.is_empty():
		y = (hit.position as Vector3).y - tip.y
	return atan2(clampf(y, -1.2, 1.2), h()) if y > -8.0 else 0.0


func _place(first := false) -> void:
	if _body == null:
		return
	if piece.data.kind == "mech_rope":
		_line()
		_body.visible = not _sag.is_empty()
		_body.collision_layer = G.LAYER_BUILD if _body.visible else 0
		if _sag.is_empty():
			return
	_body.transform = pose(k())
	if first or absf(k() - _drawn) > 0.01:
		_drawn = k()
		_strings()


func other() -> Build.Piece:
	var o: Build.Piece = G.build.parts.get(int(piece.data.get("to", -1)))
	return o if o and o.data.get("kind", "") == "mech_rope" else null


## Провисший канат между опорами.
func _line() -> void:
	var o := other()
	if o == null:
		_sag = []
		return
	if not _sag.is_empty():
		return
	var a := global_transform * Vector3(1.25, h() + 0.5, 0)
	var ends := [o.xf * Vector3(1.25, float(o.data.h) + 0.5, 0), o.xf * Vector3(-1.25, float(o.data.h) + 0.5, 0)]
	var b: Vector3 = ends[0] if (ends[0] as Vector3).distance_to(a) < (ends[1] as Vector3).distance_to(a) else ends[1]
	_sag = curve(a, b)


static func curve(a: Vector3, b: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 25:
		var t := i / 24.0
		out.append(a.lerp(b, t) - Vector3(0, a.distance_to(b) * 0.10 * t * (1.0 - t), 0))
	return out


func _strings() -> void:
	var s := Shaped.Soup.new()
	var col := Color(0.76, 0.64, 0.42)
	var cord := func(a: Vector3, b: Vector3, w: float) -> void: Props.bar(s, a, b, w, w, col)
	match str(piece.data.kind):
		"mech_lift":
			var y := pose(k()).origin.y
			for x: float in [-1.1, 1.1]:
				for z: float in [-1.1, 1.1]:
					cord.call(Vector3(x, y, z), Vector3(x * 0.9, h() + 2.35, z), 0.018)
			cord.call(Vector3(1.55, 1.1, 0), Vector3(1.3, h() + 2.4, 0), 0.018)
		"mech_gate":
			for x: float in [-0.9, 0.9]:
				cord.call(Vector3(x, pose(k()).origin.y + h(), 0), Vector3(x, h() * 2.0 + 0.2, 0), 0.02)
			cord.call(Vector3(1.98, 1.1, 0), Vector3(1.75, h() * 2.0 + 0.2, 0), 0.018)
		"mech_bridge":
			var t := pose(k())
			for x: float in [-1.1, 1.1]:
				cord.call(t * Vector3(x, 0.02, -h() * 0.85), Vector3(x * 1.15, 3.45, 0.0), 0.024)
			cord.call(Vector3(1.6, 1.1, 0.1), Vector3(1.4, 3.45, 0.1), 0.018)
		"mech_rope":
			var inv := global_transform.affine_inverse()
			for i in _sag.size() - 1:
				cord.call(inv * _sag[i], inv * _sag[i + 1], 0.028)
				cord.call(inv * _sag[i] + Vector3(0, -0.45, 0), inv * _sag[i + 1] + Vector3(0, -0.45, 0), 0.012)
		"mech_winch":
			if is_instance_valid(_load):
				cord.call(Vector3(0, 0.80, 0), to_local(_load.global_position + Vector3(0, 0.2, 0)), 0.018)
		"davit":
			var up := _arms.transform
			var inv := global_transform.affine_inverse()
			for x: float in [-1.3, 1.3]:
				var tip := up * (TIP + Vector3(x, 0, 0))
				# Топенант держит стрелу с палубы.
				cord.call(tip, Vector3(x, 0.1 - float(piece.data.get("foot", 1.0)) * 0.6, -1.15), 0.016)
				if _boat:
					var s2 := signf((inv.basis * _boat.global_basis.z).x + 0.001)
					for e: float in [-0.10, 0.10]:
						cord.call(tip + Vector3(e, 0, 0), inv * (_boat.global_transform * Vector3(0, 0.42, x * _boat._len * 0.26 * s2)), 0.014)
				else:
					cord.call(tip, tip + global_basis.inverse() * Vector3(0, -0.7, 0), 0.016)
	_ropes.mesh = Shaped.to_mesh(s) if not s.v.is_empty() else null


func _physics_process(dt: float) -> void:
	var kind: String = piece.data.kind
	if kind == "davit":
		_davit(dt)
		return
	if KINDS[kind].has("hold"):
		_drop_anchor(dt)
		return
	if kind == "mech_winch":
		if is_instance_valid(_load):
			_strings()
			if _load.global_position.distance_to(global_position) > 45.0:
				_load = null
				_strings()
		elif _ropes.mesh:
			_ropes.mesh = null
		return
	if want < 0.0:
		if kind == "mech_rope" and _body.visible != (other() != null):
			_sag = []
			_place(true)
		return
	var sp: float = KINDS[kind].speed
	var run := h() if kind in ["mech_lift", "mech_gate"] else 1.0 if kind == "mech_bridge" else maxf(4.0, _sag[0].distance_to(_sag[-1])) if not _sag.is_empty() else 1.0
	var t := k()
	# У концов канатной дороги люлька тормозит.
	if kind == "mech_rope":
		sp *= clampf(minf(t, 1.0 - t) * run / 5.0, 0.12, 1.0)
	var to := move_toward(t, want, sp * dt / run)
	var was := _body.global_transform
	if kind == "mech_gate" and to < t and _blocked():
		want = -1.0
		G.say(Lang.t("Под решёткой кто-то стоит"), "bad")
		return
	piece.data.k = to
	_place()
	_carry(was)
	_snd -= dt
	if _snd < 0.0:
		_snd = 0.7
		G.snd.any("creak", 3, _body.global_position, -12.0)
	if to == want:
		want = -1.0
		G.snd.at("place_wood2", _body.global_position, -4.0)
		_strings()


## Всё, что стоит на платформе, едет вместе с ней.
func _carry(was: Transform3D) -> void:
	if piece.data.kind == "mech_gate":
		return
	var now := _body.global_transform
	var q := PhysicsShapeQueryParameters3D.new()
	var b := BoxShape3D.new()
	var L := h()
	b.size = {"mech_lift": Vector3(2.3, 1.6, 2.3), "mech_bridge": Vector3(2.3, 1.6, L), "mech_rope": Vector3(1.2, 1.6, 1.5)}[piece.data.kind]
	q.shape = b
	q.transform = was * Transform3D(Basis.IDENTITY, Vector3(0, 0.86, -L * 0.5 if piece.data.kind == "mech_bridge" else 0.0))
	q.collision_mask = G.LAYER_BODY | G.LAYER_LOOSE
	for r: Dictionary in get_world_3d().direct_space_state.intersect_shape(q, 24):
		var n := r.collider as Node3D
		if n == null or n is LooseItem and (n as LooseItem).freeze:
			continue
		var at := now * (was.affine_inverse() * n.global_position)
		n.global_position += at - n.global_position
		if n is RigidBody3D:
			(n as RigidBody3D).sleeping = false


func _blocked() -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(2.8, 0.3, 0.3)
	q.shape = b
	q.transform = global_transform * Transform3D(Basis.IDENTITY, pose(k()).origin + Vector3(0, -0.1, 0))
	q.collision_mask = G.LAYER_BODY
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# --- шлюпбалки


func ship() -> Vehicle:
	return get_parent() as Vehicle


func _find_boat() -> void:
	if ship() == null or not piece.data.get("hung", false):
		return
	for n in G.game.vehicles.get_children():
		var b := n as Vehicle
		if b and b.stowed == ship() and b.global_position.distance_to(global_position) < 9.0:
			_boat = b
			_boat_at = b._berth
			return


## Весь ход подъёма: 1 - шлюпка на воде и стрелы опущены за борт; тали выбирают, стрелы сами задираются, проходят стоймя и
## заваливаются внутрь; 0 - шлюпка стоит на палубе.
func _davit_angle(t: float) -> float:
	return lerpf(-0.66, 1.18, smoothstep(0.10, 0.78, t))


func _davit_rope(t: float) -> float:
	var tip := piece.xf * (Basis(Vector3.RIGHT, _davit_angle(t)) * TIP)
	var short := 0.35
	if t < 0.10:
		# На палубу: осталось потравить до настила.
		return lerpf(maxf(short, tip.y - (piece.xf.origin.y - float(piece.data.get("foot", 1.0))) - 0.95), short, t / 0.10)
	if t > 0.55:
		var w := ship().global_transform * tip
		var l := G.water.level(w)
		return lerpf(short, maxf(short, w.y - (l if l > -900.0 else w.y - 3.0) - 0.50), smoothstep(0.55, 1.0, t))
	return short


const TIP := Vector3(0, 2.45, 0.55)


## Куда должна встать шлюпка: под концами стрел, вдоль судна.
func _berth_now() -> Transform3D:
	var tip := piece.xf * (_arms.transform * TIP)
	# У кормовых балок шлюпка висит поперёк судна, у бортовых - вдоль.
	return Transform3D(Basis(Vector3.UP, -PI * 0.5) if absf(piece.xf.basis.z.z) > 0.7 else Basis.IDENTITY, tip - Vector3(0, _davit_rope(k()) + 0.55, 0))


func _davit(dt: float) -> void:
	var t := k()
	if want >= 0.0:
		piece.data.k = move_toward(t, want, dt * 0.16)
		if piece.data.k == want:
			want = -1.0
	_arms.transform = Transform3D(Basis(Vector3.RIGHT, _davit_angle(k())), Vector3.ZERO)
	if _boat and (not is_instance_valid(_boat) or _boat.stowed != ship()):
		_boat = null
		piece.data.hung = false
		_strings()
	if _boat == null:
		if want >= 0.0 or absf(t - _drawn) > 0.005:
			_drawn = t
			_strings()
		return
	_boat_at = _boat_at.interpolate_with(_berth_now(), 1.0 - exp(-dt * 3.0))
	_boat._berth = _boat_at
	_strings()
	if k() >= 0.999 and want < 0.0 and _boat_at.origin.distance_to(_berth_now().origin) < 0.3:
		_let_go()


## Коснулась воды - отцепляется.
func _let_go() -> void:
	var b := _boat
	var l := G.water.level(b.global_position)
	if l < -900.0:
		return
	_boat = null
	piece.data.hung = false
	b.global_position.y = l + 0.1
	b.stow(null)
	b.moored = true
	b.linear_velocity = ship().linear_velocity
	_strings()
	G.say(Lang.t("Шлюпка на воде. Трап спустит тебя к ней"), "ok")


## Ближайшая шлюпка под балками.
func _near_boat() -> Vehicle:
	var best: Vehicle = null
	for n in G.game.vehicles.get_children():
		var b := n as Vehicle
		if b and b != ship() and not b.lost and not b.sunk and b.stowed == null and b._len < 7.0 and b._wheels.is_empty():
			var d := b.global_position.distance_to(global_position)
			if d < 10.0 and (best == null or d < best.global_position.distance_to(global_position)):
				best = b
	return best


func hang_boat(b: Vehicle) -> void:
	_boat = b
	piece.data.hung = true
	b.stow(ship(), true)
	_boat_at = b._berth
	want = -1.0
	piece.data.k = 0.97


## Выбирать или травить тали: k прибавляют за одно усилие.
func lower(m: float) -> void:
	want = clampf((want if want >= 0.0 else k()) + m, 0.0, 1.0)
	G.snd.any("creak", 3, global_position, -10.0)


# --- кнопки


static func node_of(q: Build.Piece) -> Machine:
	var p: Build.Piece = q.v._real(q) if q.v else q
	return p.node as Machine


static func options(a: Acts, q: Build.Piece) -> void:
	var m := node_of(q)
	if m == null:
		return
	var kind: String = q.data.kind
	a.label = KINDS[kind].name
	match kind:
		"mech_lift":
			a.label += Lang.t("\nВысота %d м") % int(m.h())
			m._go(a, Lang.t("Вверх"), Lang.t("Вниз"))
			m._extend(a, Lang.t("Надстроить на 2 м"))
		"mech_gate":
			m._go(a, Lang.t("Поднять решётку"), Lang.t("Опустить решётку"))
		"mech_bridge":
			a.label += Lang.t("\nДлина %d м") % int(m.h())
			m._go(a, Lang.t("Поднять мост"), Lang.t("Опустить мост"))
			m._extend(a, Lang.t("Удлинить на метр"))
		"mech_rope":
			m._o_rope(a)
		"mech_winch":
			m._o_winch(a)
		"davit":
			m._o_davit(a)
		"anchor", "anchor_wood", "anchor_stone":
			var v := m.ship()
			if v:
				a.label += Lang.t("\nКанат вытравлен на %d м") % int(m._low) if m._low > 1.0 else (Lang.t("\nДержит судно") if grip(v) >= 1.0 else Lang.t("\nСудну тяжёл: в ветер поползёт, нужен ещё якорь"))
				Weigh.acts(a, v)


func _go(a: Acts, up: String, down: String) -> void:
	if want >= 0.0:
		a.list.append(Acts.act(Lang.t("Стой"), "@wait", "", 0.0, func() -> void: want = -1.0))
		return
	if k() < 0.999:
		a.list.append(Acts.act(up, "@up", "", 0.0, func() -> void: want = 1.0))
	if k() > 0.001:
		a.list.append(Acts.act(down, "@down", "", 0.0, func() -> void: want = 0.0))


func _extend(a: Acts, n: String) -> void:
	var d: Dictionary = KINDS[piece.data.kind]
	if h() + float(d.step) > float(d.most) + 0.01 or want >= 0.0:
		return
	var need: Dictionary = d.need
	var bag := G.player.bag
	var bad := need.keys().filter(func(id: String) -> bool: return bag.have(id) < int(need[id]))
	if a.hand_id() in need:
		a.list.append(Acts.act(n, a.hand_id(), "put", 1.0, func() -> void:
			if not bad.is_empty():
				G.say(Lang.t("Нужно: ") + ", ".join(need.keys().map(func(id: String) -> String: return "%s %d" % [Lang.low(Items.title(id)), int(need[id])])), "bad")
				return
			for id: String in need:
				bag.spend(id, int(need[id]))
			var data := piece.data.duplicate(true)
			data.h = h() + float(d.step)
			data.k = 0.0
			G.snd.at("place_wood2", global_position)
			Yard.replace(piece, null, data)))


func _towers() -> Build.Piece:
	var best: Build.Piece = null
	for id: int in G.build.parts:
		var p: Build.Piece = G.build.parts[id]
		if p != piece and p.data.get("kind", "") == "mech_rope" and not p.data.has("to") and p.xf.origin.distance_to(global_position) < FAR and p.xf.origin.distance_to(global_position) > 6.0:
			if best == null or p.xf.origin.distance_to(global_position) < best.xf.origin.distance_to(global_position):
				best = p
	return best


func _o_rope(a: Acts) -> void:
	var o := other()
	var main := self
	if o == null and piece.data.get("from", -1) >= 0:
		var f: Build.Piece = G.build.parts.get(int(piece.data.from))
		if f and int(f.data.get("to", -1)) == piece.id:
			main = f.node as Machine
			o = piece
	if o == null:
		var t := _towers()
		if t == null:
			a.label += Lang.t("\nПоставь вторую опору не дальше %d м") % int(FAR)
			return
		var far := t.xf.origin.distance_to(global_position)
		var need := ceili(far / 6.0)
		a.label += Lang.t("\nДругая опора в %d м") % int(far)
		a.list.append(Acts.act(Lang.t("Протянуть канат"), "rope", "put", 2.0, func() -> void:
			var c := curve(global_transform * Vector3(1.25, h() + 0.5, 0), t.xf * Vector3(1.25, float(t.data.h) + 0.5, 0))
			for p in c:
				if G.world.top(p.x, p.z) > p.y - 2.5:
					G.say(Lang.t("Канат пройдёт сквозь холм: поставь опоры выше"), "bad")
					return
			if not G.player.bag.spend("rope", need):
				G.say(Lang.t("Нужно верёвок: %d") % need, "bad")
				return
			piece.data.to = t.id
			t.data.from = piece.id
			piece.data.k = 0.0
			_sag = []
			_place(true)
			G.say(Lang.t("Дорога готова. Садись в люльку или клади в неё груз"), "ok")))
		return
	if main.want >= 0.0:
		a.list.append(Acts.act(Lang.t("Стой"), "@wait", "", 0.0, func() -> void: main.want = -1.0))
		return
	# В люльке - ехать, у опоры - ехать или подозвать.
	var riding := main._body.to_local(G.player.global_position).length() < 1.3
	var here := 0.0 if main == self else 1.0
	if riding or absf(main.k() - here) < 0.02:
		a.list.append(Acts.act(Lang.t("Поехали") if riding else Lang.t("Отправить люльку"), "@forward" if riding else "rope", "", 0.0, func() -> void: main.want = 0.0 if main.k() > 0.5 else 1.0))
	else:
		a.list.append(Acts.act(Lang.t("Подозвать люльку"), "rope", "", 0.0, func() -> void: main.want = here))


func _o_winch(a: Acts) -> void:
	if is_instance_valid(_load):
		var far := _load.global_position.distance_to(global_position)
		a.label += Lang.t("\nКанат заведён, до груза %d м") % int(far)
		if far > 2.2:
			a.list.append(Acts.act(Lang.t("Крутить ворот"), "rope", "saw", 0.5, _reel, true))
		a.list.append(Acts.act(Lang.t("Отцепить"), "@away", "", 0.0, func() -> void:
			_load = null
			_strings()))
		return
	var seen: Array = []
	for n in G.loose.get_children():
		var l := n as LooseItem
		if l and l.mass > 9.0 and l.global_position.distance_to(global_position) < 32.0:
			seen.append(l)
	for n in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v and v != get_parent() and not v.lost and v.stowed == null and v.global_position.distance_to(global_position) < 40.0:
			seen.append(v)
	seen.sort_custom(func(x: Node3D, y: Node3D) -> bool: return x.global_position.distance_to(global_position) < y.global_position.distance_to(global_position))
	if seen.is_empty():
		a.label += Lang.t("\nВ 30 метрах нечего тянуть")
	for n: Node3D in seen.slice(0, 3):
		var what: String = Lang.t("Судно") if n is Vehicle else Items.title(str((n as LooseItem).st.id))
		a.list.append(Acts.act(Lang.t("Завести на: %s, %d м") % [Lang.low(what), int(n.global_position.distance_to(global_position))], "rope", "put", 0.6, func() -> void:
			_load = n
			_strings()))


func _reel() -> void:
	if not is_instance_valid(_load):
		return
	var to := (global_position - _load.global_position) * Vector3(1, 0, 1)
	if to.length() < 2.2:
		return
	var r := _load as RigidBody3D
	if r is Vehicle and (r as Vehicle).hauling:
		if is_instance_valid((r as Vehicle).hands_on):
			(r as Vehicle).hands_on.pulse(4.0, 1.2)  # ворот тянет за четверых
			G.player.acts._tire(1.0)
			G.snd.any("rope", 2, global_position, -8.0)
		return
	if r is Vehicle and (r as Vehicle).near_slip() and (r as Vehicle)._afloat:
		(r as Vehicle).haul_out()
		return
	if r is LooseItem:
		(r as LooseItem).wake()
		(r as LooseItem).drawn = 0.7
	r.freeze = false
	r.sleeping = false
	r.linear_velocity = to.normalized() * 1.9 + Vector3(0, 0.9 if r is LooseItem else 0.25, 0)
	G.player.acts._tire(1.0)
	G.snd.any("rope", 2, global_position, -8.0)


func _o_davit(a: Acts) -> void:
	if _boat == null:
		var own := Boats.at_davit(ship(), self)
		if own:
			a.label += "\n" + Lang.t("Шлюпка висит за бортом, готова к спуску")
			a.list.append(Acts.act(Lang.t("Спускать на воду"), "@down", "saw", 0.6, func() -> void:
				if own in ship().parts:
					hang_boat(Boats.unship(ship(), own))
					piece.data.k = Boats.OUT
					lower(0.12)))
			return
		var b := _near_boat()
		if b == null:
			a.label += Lang.t("\nПодведи шлюпку к борту и подвесь её на тали")
			return
		a.list.append(Acts.act(Lang.t("Подвесить шлюпку"), "rope", "put", 1.0, func() -> void: hang_boat(b)))
		return
	var t := k()
	a.label += "\n" + (Lang.t("Шлюпка на палубе") if t < 0.02 else Lang.t("Шлюпка на талях: поднята на %d%%") % int((1.0 - t) * 100.0))
	if t > 0.02:
		a.list.append(Acts.act(Lang.t("Поднимать на борт"), "@up", "saw", 0.4, func() -> void:
			G.player.acts._tire(0.6)
			lower(-0.09), true))
	a.list.append(Acts.act(Lang.t("Спускать на воду"), "@down", "saw", 0.35, func() -> void: lower(0.12), true))


## Маленькая модель для рук и значка.
static func small(s: Shaped.Soup, id: String) -> void:
	soup(s, {"kind": id, "h": KINDS[id].h})
	match id:
		"anchor", "anchor_wood", "anchor_stone":
			s.clear()
			_anchor(s, id, 1.6)
			for i in s.v.size():
				s.v[i].y += 1.1
		"davit":
			for x: float in [-1.3, 1.3]:
				Props.bar(s, Vector3(x, 0, 0), Vector3(x, 1.9, 0.1), 0.09, 0.09, WOOD * 0.9, 12.0)
				Props.bar(s, Vector3(x, 1.85, 0.05), Vector3(x, 2.4, 0.75), 0.07, 0.07, WOOD * 0.9, 12.0)
		"mech_lift":
			Props.bar(s, Vector3(-1.1, 1.6, 0), Vector3(1.1, 1.6, 0), 1.1, 0.06, WOOD * 1.05, 12.0)
		"mech_gate":
			for i in 7:
				Props.bar(s, Vector3(-1.2 + i * 0.4, 1.0, 0), Vector3(-1.2 + i * 0.4, 3.9, 0), 0.05, 0.05, WOOD * 0.7, 12.0)
			for i in 5:
				Props.bar(s, Vector3(-1.4, 1.2 + i * 0.6, 0), Vector3(1.4, 1.2 + i * 0.6, 0), 0.05, 0.05, WOOD * 0.75, 12.0)
		"mech_bridge":
			Props.bar(s, Vector3(0, 0.1, -0.1), Vector3(0, 1.4, -2.6), 1.1, 0.06, WOOD, 12.0)
	for i in s.v.size():
		s.v[i] *= 0.25
