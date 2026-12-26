class_name Rowing
extends Node3D
## Гребное судно: банки, уключины и вёсла. Узел живёт там, где лежит пара вёсел: в покое они уложены вдоль борта, на ходу машут.

const PACE := 2.5  # гребков в радианах за секунду, один такт на всех гребцов
const GAP := 0.85  # ближе банки не ставят

var piece: Build.Piece
var active := false
var _l: Node3D
var _r: Node3D
var _k := 0.0


static func phase() -> float:
	return Time.get_ticks_msec() * 0.001 * PACE


static func make(p: Build.Piece) -> Rowing:
	var o := Rowing.new()
	o.piece = p
	o.transform = p.xf
	o._build(float(p.data.half))
	return o


static var _oar := {}  # вёсла одной длины - одна сетка


static func _blade(half: float, e: float) -> ArrayMesh:
	var key := Vector2(snappedf(half, 0.01), e)
	if not _oar.has(key):
		var s := Shaped.Soup.new()
		var l := clampf(half * 2.6, 1.7, 3.4)
		# Весло: рукоять, веретено и лопасть. Начало - в уключине.
		var a := Vector3(0, 0, -half * 0.72 * e)
		var b := Vector3(0, 0, (l - half * 0.72) * e)
		var m := a.lerp(b, 0.72)
		Props.bar(s, a, a.lerp(b, 0.10), 0.018, 0.018, Shaped.DARK, 0.0)
		Props.bar(s, a.lerp(b, 0.10), m, 0.026, 0.026, Shaped.SAPWOOD, 12.0)
		Props.bar(s, m, b, 0.075, 0.016, Shaped.SAPWOOD * 1.05, 12.0)
		_oar[key] = Shaped.to_mesh(s)
	return _oar[key]


func _build(half: float) -> void:
	for e: float in [-1.0, 1.0]:
		var n := MeshInstance3D.new()
		n.mesh = _blade(half, e)
		n.visibility_range_end = 70.0
		n.material_override = G.mat("solid")
		Shade.cast(n, true)
		n.position = Vector3(0, 0.06, half * e)
		add_child(n)
		if e < 0.0:
			_l = n
		else:
			_r = n
	_pose(0.0)


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	var want := 1.0 if active else 0.0
	if _k == want and want == 0.0:
		return
	_k = move_toward(_k, want, dt * 1.6)
	_pose(_k)


## k 0 - уложены вдоль борта, 1 - гребут. Ось x лодки - к носу.
func _pose(k: float) -> void:
	var f := phase()
	for e: float in [-1.0, 1.0]:
		var n: Node3D = _l if e < 0.0 else _r
		# Лопасть уходит назад под водой и возвращается над ней.
		var sweep := cos(f) * 0.62 * k
		var dip := (0.16 + 0.20 * sin(f)) * k
		var rest := (1.0 - k) * (PI * 0.5 + 0.20)
		n.position.z = (float(piece.data.half) - 0.24 * (1.0 - k)) * e
		n.basis = Basis(Vector3.UP, (sweep + rest) * e) * Basis(Vector3.RIGHT, dip * e)


# --- примерка


static func small(s: Yard.Ship) -> bool:
	return s.len() < 9.6 and Yard.boat(s.keel.data, s.len())


## Ширина между бортами и высота планширя в этом месте.
static func spot(s: Yard.Ship, x: float) -> Dictionary:
	var i := Yard._segment(s, x)
	var a := s.stations[i]
	var b := s.stations[i + 1]
	if not a.has("p") and not b.has("p"):
		return {}
	var t := clampf((x - float(a.x)) / maxf(0.01, float(b.x) - float(a.x)), 0.0, 1.0)
	var top := minf(Yard._brim(s, i, 0, t), Yard._brim(s, i, 1, t))
	var w := func(y: float) -> float: return lerpf(Shaped.breadth(a, y), Shaped.breadth(b, y), t)
	return {"top": top, "seat": top - 0.20, "gun": w.call(top), "in": float(w.call(top - 0.20)) - 0.05}


static func of(s: Yard.Ship, form: String) -> Array:
	return s.other.filter(func(p: Build.Piece) -> bool: return p.data.form == form)


static func plan_thwart(s: Yard.Ship, q: Vector3) -> Dictionary:
	if not small(s):
		return Yard._no(s, Lang.t("Банки ставят на шлюпку. Обводы «шлюпка» выбирают на киле"))
	var x := snappedf(q.x, 0.05)
	for p: Build.Piece in of(s, "thwart"):
		if absf(float(p.data.x) - x) < GAP:
			var d := 1.0 if q.x >= float(p.data.x) else -1.0
			x = snappedf(float(p.data.x) + d * GAP, 0.05)
	for p: Build.Piece in of(s, "thwart"):
		if absf(float(p.data.x) - x) < GAP - 0.03:
			return Yard._no(s, Lang.t("Банки стоят тесно"))
	if absf(x) > s.len() * 0.5 - 0.5:
		return Yard._no(s, Lang.t("Здесь банке не поместиться"))
	var o := spot(s, x)
	if o.is_empty():
		return Yard._no(s, Lang.t("Банка опирается на шпангоуты: поставь их по обе стороны"))
	return {"xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(x, Shaped.KEEL.x * 0.5 + float(o.seat), 0)), "size": Vector3(0.24, 0.045, float(o["in"]) * 2.0), "data": {"form": "thwart", "keel": s.rid, "x": x, "half": snappedf(o["in"], 0.01)}, "cost": 1, "why": Lang.t("Банка: сиденье поперёк шлюпки, держит борта")}


## Ближняя банка, у которой этой детали ещё нет.
static func _bench(s: Yard.Ship, x: float, form: String) -> Build.Piece:
	var best: Build.Piece = null
	for p: Build.Piece in of(s, "thwart"):
		if of(s, form).any(func(o: Build.Piece) -> bool: return absf(float(o.data.at) - float(p.data.x)) < 0.1):
			continue
		if best == null or absf(float(p.data.x) - x) < absf(float(best.data.x) - x):
			best = p
	return best


static func plan_lock(s: Yard.Ship, q: Vector3) -> Dictionary:
	if not small(s):
		return Yard._no(s, Lang.t("Уключины ставят на шлюпку"))
	var b := _bench(s, q.x, "lock")
	if b == null:
		return Yard._no(s, Lang.t("Сначала банка для гребца") if of(s, "thwart").is_empty() else Lang.t("У каждой банки уключины уже есть"))
	var x := float(b.data.x) - 0.32
	var o := spot(s, x)
	if o.is_empty():
		return Yard._no(s, Lang.t("Уключинам нужен борт"))
	return {"xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(x, Shaped.KEEL.x * 0.5 + float(o.top), 0)), "size": Vector3(0.24, 0.16, float(o.gun) * 2.0), "data": {"form": "lock", "keel": s.rid, "at": b.data.x, "half": snappedf(float(o.gun) - 0.03, 0.01)}, "cost": 1, "why": Lang.t("Уключины на оба борта из короткого бревна")}


static func plan_oars(s: Yard.Ship, q: Vector3) -> Dictionary:
	var best: Build.Piece = null
	for p: Build.Piece in of(s, "lock"):
		if of(s, "oars").any(func(o: Build.Piece) -> bool: return absf(float(o.data.at) - float(p.data.at)) < 0.1):
			continue
		var x := (s.xf.affine_inverse() * (p.xf if s.host == null else s.host.global_transform * p.xf)).origin.x
		if best == null or absf(x - q.x) < absf((s.xf.affine_inverse() * (best.xf if s.host == null else s.host.global_transform * best.xf)).origin.x - q.x):
			best = p
	if best == null:
		return Yard._no(s, Lang.t("Вёсла вставляют в уключины") if of(s, "lock").is_empty() else Lang.t("Все уключины заняты"))
	return {"xf": best.xf if s.host == null else s.host.global_transform * best.xf, "size": Vector3(0.3, 0.12, float(best.data.half) * 2.0), "data": {"form": "oars", "keel": s.rid, "at": best.data.at, "half": best.data.half}, "cost": 1, "why": Lang.t("Пара вёсел")}


# --- вид


static func soup(s: Shaped.Soup, data: Dictionary) -> void:
	var half := float(data.half)
	match str(data.form):
		"thwart":
			for e: float in [-0.062, 0.062]:
				Props.bar(s, Vector3(e, 0, -half), Vector3(e, 0, half), 0.058, 0.022, Shaped.SAPWOOD * (0.96 + e), 12.0)
			for e: float in [-1.0, 1.0]:
				# Кница: держит банку у борта.
				Props.bar(s, Vector3(0, 0.02, half * e), Vector3(0, 0.15, (half + 0.05) * e), 0.03, 0.03, Shaped.DARK, 12.0)
				Props.bar(s, Vector3(0, 0.03, (half - 0.14) * e), Vector3(0, 0.12, (half + 0.03) * e), 0.022, 0.03, Shaped.DARK, 12.0)
		"lock":
			for e: float in [-1.0, 1.0]:
				Props.bar(s, Vector3(-0.13, 0.02, half * e), Vector3(0.13, 0.02, half * e), 0.035, 0.03, Shaped.DARK, 12.0)
				for x: float in [-0.055, 0.055]:
					Props.bar(s, Vector3(x, 0.03, half * e), Vector3(x * 1.35, 0.15, half * e), 0.022, 0.028, Shaped.DARK, 12.0)


# --- шлюпка с командой


## Осадка: сколько киля под водой.
static func draft(parts: Array) -> float:
	var h := 0.0
	for p: Build.Piece in parts:
		if p.data.get("form", "") == "rib" and p.data.has("h"):
			h = maxf(h, float(p.data.h))
	return clampf(h * 0.36, 0.16, 0.6) if h > 0.0 else 0.2


## Места по деталям лодки: сперва гребцы по двое на банку с вёслами, потом пассажиры. [точка, гребёт].
static func seats(parts: Array, turn: Transform3D) -> Array:
	var out := []
	var rest := []
	var len := 5.0
	var keel: Build.Piece = null
	for p: Build.Piece in parts:
		if p.data.get("form", "") == "keel":
			keel = p
			len = p.size.x
	for p: Build.Piece in parts:
		if p.data.get("form", "") != "thwart":
			continue
		var row := parts.any(func(o: Build.Piece) -> bool: return o.data.get("form", "") == "oars" and absf(float(o.data.at) - float(p.data.x)) < 0.1)
		for e: float in [-0.45, 0.45]:
			var at := turn * (p.xf * Vector3(0, 0.02, float(p.data.half) * e))
			if row:
				out.append([at, true])
			else:
				rest.append([at, false])
	# Без банок сидят на дне.
	if out.is_empty() and rest.is_empty() and keel:
		var n := clampi(int(len * 1.1), 2, 10)
		for i in n:
			var x := (0.5 - (i / 2 + 0.7) / (ceilf(n / 2.0) + 0.6)) * len * 0.8
			out.append([turn * (keel.xf * Vector3(x, 0.42, 0.28 if i % 2 else -0.28)), i < 4])
	return out + rest


## Лодка целиком: корпус одним куском и вёсла отдельно. Для базовой шлюпки и лодок, что стоят на палубе.
static func hull(parent: Node3D, parts: Array, turn: Transform3D) -> Array[Rowing]:
	var oars: Array[Rowing] = []
	for p: Build.Piece in parts:
		if p.data.get("form", "") == "oars":
			var o := make(p)
			o.transform = turn * p.xf
			parent.add_child(o)
			oars.append(o)
	return oars


static var _base: Array = []


static func base() -> Array:
	if _base.is_empty():
		_base = Shipwright.parts("dinghy", 3)
	return _base


## Свою лодку игрока показываем такой, какая она есть: те же куски, что нарисованы на ней самой.
static func copy(v: Vehicle, parent: Node3D) -> void:
	for n: Node in v.get_children():
		if n is Rowing or not n is Node3D:
			continue
		_dup(n as Node3D, parent, (n as Node3D).transform)
	for n: Node in v.rig.get_children() if v.rig else []:
		if n is Node3D:
			_dup(n as Node3D, parent, (n as Node3D).transform)


static func _dup(n: Node3D, parent: Node3D, t: Transform3D) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh and n.visible:
		var m := MeshInstance3D.new()
		m.mesh = (n as MeshInstance3D).mesh
		m.material_override = (n as MeshInstance3D).material_override
		m.transform = t
		Shade.cast(m, true)
		parent.add_child(m)
		var tint: Variant = (n as MeshInstance3D).get_instance_shader_parameter("tint")
		if tint != null:
			m.set_instance_shader_parameter("tint", tint)
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh and n.visible:
		var m := MultiMeshInstance3D.new()
		m.multimesh = (n as MultiMeshInstance3D).multimesh
		m.material_override = (n as MultiMeshInstance3D).material_override
		m.transform = t
		Shade.cast(m, true)
		parent.add_child(m)
