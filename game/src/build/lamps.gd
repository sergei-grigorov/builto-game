class_name Lamps
## Светильники: какие бывают, куда их вешают и ставят, чем заправляют и что с ними бывает, когда они падают.
## Сам светильник в постройке рисует и качает Fixture, здесь - таблица, примерка и кнопки.

## how - как можно устроить, от привычного к редкому:
##   stand - стоит; hang - висит на верёвке или цепи; hook - на крюке у стены; twig - на сучке дерева;
##   arm - на кронштейне; gimbal - качается в кольце у стены, foot - в кольце на ножке; wall - прибит к стене.
## ring - где у модели кольцо, над её низом; glow - где горит; wicks - фитили; lit - светящаяся накладка;
## fuel - чем заправляют и сколько; wall - на сколько модель отстоит от стены; chain - к лицу ли цепь.
const KIND: Dictionary = {
	"candle": {"how": ["stand"], "glow": 0.14, "wicks": [Vector3(0.004, 0.116, 0.0)], "fuel": ["fat", 1]},
	"lamp": {"how": ["stand"], "glow": 0.10, "wicks": [Vector3(0.121, 0.060, 0.0)], "fuel": ["fat", 1]},
	"lantern": {"how": ["hook", "twig", "hang", "stand"], "ring": 0.253, "glow": 0.095, "lit": "lantern_lit", "fuel": ["fat", 1]},
	"lantern_wall": {"how": ["wall"], "wall": 0.045, "glow": -0.05, "lit": "f_lantern_wall_lit", "fuel": ["fat", 1]},
	"lantern_post": {"how": ["stand"], "glow": 1.88, "lit": "f_lantern_post_lit", "fuel": ["fat", 1]},
	"lamp_stern": {"how": ["arm", "stand"], "wall": 0.340, "glow": 0.30, "lit": "lamp_stern_lit", "fuel": ["fat", 2]},
	"lamp_anchor": {"how": ["hook", "twig", "hang", "stand"], "ring": 0.400, "glow": 0.145, "lit": "lamp_anchor_lit", "fuel": ["fat", 1]},
	"lamp_deck": {"how": ["hook", "twig", "hang", "stand"], "ring": 0.404, "glow": 0.135, "lit": "lamp_deck_lit", "fuel": ["fat", 1]},
	"lamp_cabin": {"how": ["gimbal", "hang", "foot"], "wall": 0.216, "ring": 0.445, "axis": 0.070, "glow": 0.20, "lit": "lamp_cabin_lit", "fuel": ["fat", 1]},
	"lamp_tin": {"how": ["hook", "twig", "hang", "stand"], "ring": 0.392, "glow": 0.125, "lit": "lamp_tin_lit", "fuel": ["candle", 1]},
	"lamp_dish": {"how": ["stand"], "glow": 0.09, "wicks": [Vector3(0.106, 0.060, 0.0)], "fuel": ["fat", 1]},
	"candlestick": {"how": ["stand"], "glow": 0.23, "wicks": [Vector3(0.0, 0.203, 0.0)], "fuel": ["candle", 1]},
	"candelabra": {"how": ["stand"], "glow": 0.40, "wicks": [Vector3(0.0, 0.376, 0.0), Vector3(-0.130, 0.358, 0.0), Vector3(0.130, 0.358, 0.0)], "fuel": ["candle", 3]},
	"sconce": {"how": ["wall"], "wall": 0.121, "glow": 0.13, "wicks": [Vector3(-0.098, 0.106, -0.035), Vector3(0.098, 0.106, -0.035)], "fuel": ["candle", 2]},
	"chandelier_wheel": {"how": ["hang"], "ring": 0.560, "glow": 0.21, "round": [6, 0.40, 0.184], "fuel": ["candle", 6]},
	"chandelier": {"how": ["hang"], "ring": 0.420, "glow": 0.34, "round": [6, 0.270, 0.312], "fuel": ["candle", 6], "chain": true},
	"lamp_street": {"how": ["stand"], "glow": 2.24, "lit": "lamp_street_lit", "fuel": ["fat", 2]},
	"brazier": {"how": ["stand"], "glow": 0.62, "lit": "brazier_lit", "wicks": [Vector3(0.0, 0.55, 0.0)], "tongue": "flame_small", "fuel": ["charcoal", 3]},
	"pumpkin_lamp": {"how": ["stand"], "glow": 0.11, "lit": "pumpkin_lamp_lit", "fuel": ["candle", 1]},
}
const LENS: Array[float] = [0.05, 0.3, 0.6, 1.0, 1.5, 2.0, 3.0]
const SHORT := 0.35  # до такой длины хватает петли, дальше нужна верёвка или цепь
const REST := 0.004  # на столько светильник утоплен в то, на чём стоит: иначе расчёт прочности не увидит опоры

static var want := ""  # как игрок вешал в прошлый раз: ту же вещь - так же
static var _want_id := ""
static var _len := 1
static var _hint: MeshInstance3D = null  # призрак верёвки, крюка или кронштейна


static func has(id: String) -> bool:
	return KIND.has(id)


## Записать предметы. Зовётся из Items.
static func define() -> void:
	var warm := Color(1.0, 0.80, 0.50)
	var wax := Color(1.0, 0.80, 0.52)
	# вес, из чего, размер, свет: докуда, сила, цвет; сколько горит, раздел, сколько в стопке
	for q: Array in [
		["lamp_stern", Lang.t("Кормовой фонарь"), 7.0, "metal", Vector3(0.41, 0.745, 0.41), 17.0, 3.1, warm, 12000.0, "gear", 2],
		["lamp_anchor", Lang.t("Якорный фонарь"), 2.2, "metal", Vector3(0.24, 0.407, 0.24), 14.0, 2.7, warm, 6000.0, "gear", 3],
		["lamp_deck", Lang.t("Палубный фонарь"), 1.6, "metal", Vector3(0.215, 0.414, 0.215), 11.0, 2.1, Color(1.0, 0.76, 0.44), 4000.0, "gear", 3],
		["lamp_cabin", Lang.t("Каютная лампа"), 1.4, "metal", Vector3(0.196, 0.322, 0.196), 10.0, 2.1, warm, 4000.0, "gear", 3],
		["lamp_tin", Lang.t("Жестяной фонарь"), 1.0, "metal", Vector3(0.196, 0.401, 0.196), 7.5, 1.5, Color(1.0, 0.74, 0.42), 2400.0, "gear", 3],
		["lamp_dish", Lang.t("Плошка"), 0.4, "brick", Vector3(0.18, 0.064, 0.176), 6.0, 1.2, Color(1.0, 0.74, 0.42), 1500.0, "gear", 5],
		["candlestick", Lang.t("Подсвечник"), 0.6, "metal", Vector3(0.18, 0.19, 0.168), 6.0, 1.0, wax, 1500.0, "home", 5],
		["candelabra", Lang.t("Канделябр"), 1.6, "metal", Vector3(0.332, 0.36, 0.172), 8.5, 1.9, wax, 1800.0, "home", 3],
		["sconce", Lang.t("Настенный подсвечник"), 1.2, "metal", Vector3(0.268, 0.24, 0.192), 7.5, 1.6, wax, 1800.0, "home", 4],
		["chandelier_wheel", Lang.t("Люстра-колесо"), 9.0, "wood", Vector3(0.894, 0.30, 0.894), 12.0, 2.6, wax, 1800.0, "home", 1],
		["chandelier", Lang.t("Люстра"), 6.0, "metal", Vector3(0.61, 0.40, 0.56), 13.0, 2.9, wax, 1800.0, "home", 1],
		["lamp_street", Lang.t("Уличный фонарь"), 26.0, "wood", Vector3(0.16, 2.60, 0.16), 15.0, 2.9, warm, 9000.0, "home", 2],
		["brazier", Lang.t("Жаровня"), 9.0, "metal", Vector3(0.49, 0.62, 0.48), 12.0, 2.5, Color(1.0, 0.62, 0.32), 1500.0, "home", 1],
		["pumpkin_lamp", Lang.t("Фонарь из тыквы"), 1.8, "thatch", Vector3(0.334, 0.258, 0.323), 6.5, 1.5, Color(1.0, 0.68, 0.32), 1500.0, "home", 3],
	]:
		var size: Vector3 = q[4]
		Items._add(q[0], q[1], q[2], q[9], {"st": q[10], "burn": q[8], "light": {"r": q[5], "e": q[6], "c": q[7]},
			"part": {"stuff": q[3], "size": size, "mesh": q[0], "fix": "lamp", "real": true}})
	Items._add("chain", Lang.t("Цепь"), 1.4, "raw", {"m": "lamp_chain", "st": 10})
	# Прежний фонарь теперь тоже вешают и ставят.
	Items.all["lantern"].part = {"stuff": "metal", "size": Vector3(0.140, 0.260, 0.140), "mesh": "lantern", "fix": "lamp", "real": true}


## Рецепты. Зовётся из Recipes.
static func recipes() -> void:
	var smith := {"tool": "hammer"}
	Recipes._r("chain", 3, {"ingot_iron": 1}, "anvil", 4.0, smith)
	Recipes._r("lamp_dish", 1, {"clay": 1, "fat": 1, "fiber": 1}, "", 2.0)
	Recipes._r("pumpkin_lamp", 1, {"pumpkin": 1, "candle": 1}, "", 3.0, {"tool": "knife"})
	Recipes._r("lamp_deck", 1, {"plank": 1, "bone": 2, "fat": 1, "rope": 1}, "workbench", 4.0, {"tool": "knife"})
	Recipes._r("chandelier_wheel", 1, {"wheel": 1, "candle": 6, "rope": 1}, "workbench", 4.0)
	Recipes._r("lamp_street", 1, {"log": 1, "ingot_iron": 1, "glass": 2, "fat": 2}, "workbench", 6.0)
	Recipes._r("lamp_tin", 1, {"sheet": 1, "candle": 1}, "anvil", 4.0, smith)
	Recipes._r("lamp_anchor", 1, {"ingot_copper": 1, "glass": 1, "fat": 1}, "anvil", 5.0, smith)
	Recipes._r("lamp_stern", 1, {"ingot_copper": 3, "glass": 3, "fat": 2}, "anvil", 8.0, smith)
	Recipes._r("lamp_cabin", 1, {"ingot_bronze": 1, "glass": 1, "fat": 1}, "anvil", 5.0, smith)
	Recipes._r("candlestick", 2, {"ingot_copper": 1, "candle": 2}, "anvil", 3.0, smith)
	Recipes._r("candelabra", 1, {"ingot_bronze": 1, "candle": 3}, "anvil", 5.0, smith)
	Recipes._r("sconce", 2, {"ingot_iron": 1, "candle": 4}, "anvil", 4.0, smith)
	Recipes._r("chandelier", 1, {"ingot_bronze": 2, "candle": 6, "chain": 1}, "anvil", 8.0, smith)
	Recipes._r("brazier", 1, {"ingot_iron": 2, "charcoal": 3}, "anvil", 6.0, smith)


## Модель стоит на нуле, а у прибитых к стене ноль в середине.
static func low(id: String) -> float:
	var p: Dictionary = Items.get_def(id).part
	return 0.0 if p.mesh in Build.MID else (p.size as Vector3).y * 0.5


static func wicks(id: String) -> Array:
	var k: Dictionary = KIND.get(id, {})
	if k.has("round"):
		var out := []
		for i in int(k.round[0]):
			var a := i * TAU / float(k.round[0])
			out.append(Vector3(cos(a) * float(k.round[1]), k.round[2], sin(a) * float(k.round[1])))
		return out
	return k.get("wicks", [])


# --- примерка


## Лицом от стены: у моделей лицо смотрит в -z, стена за ними в +z.
static func facing(out: Vector3, up: Vector3) -> Basis:
	var z := -out
	return Basis(up.cross(z), up, z)


static func _mask() -> int:
	return G.LAYER_BUILD | G.LAYER_VEHICLE | G.LAYER_TREE | G.LAYER_TERRAIN


## Куда можно пристроить светильник там, куда смотрит игрок. Каждое место: how, xf - середина в покое, up - верх хозяина,
## hold - точка опоры и куда она (в мире), len - длина подвеса, tie - за что в снастях держится.
static func spots(id: String, hit: Dictionary, r: Dictionary, yaw: float) -> Array:
	var k: Dictionary = KIND[id]
	var may: Array = k.how
	var out := []
	if not r.is_empty():
		if not "hang" in may:
			return []
		var p: Build.Piece = r.p
		var rig: Rig = r.rig
		var host := rig.get_parent() as Node3D
		var e := (Rig.now(p) if Rig.soft(p) else p.xf).affine_inverse() * (r.at as Vector3)
		var tie := [Rig.rid_of(p), snappedf(e.x, 0.001), 0.0, 0.0]
		if p.fix == "line":
			var a := rig.end(p, "a")
			var b := rig.end(p, "b")
			tie = [Rig.rid_of(p), snappedf(clampf(((r.at as Vector3) - a).dot(b - a) / maxf((b - a).length_squared(), 0.001), 0.02, 0.98), 0.001)]
		return [_hang(id, host.global_transform * (r.at as Vector3), host.global_basis.y.normalized(), yaw, {"tie": tie, "v": host as Vehicle, "thick": 0.12})]
	if hit.is_empty():
		return []
	var v := hit.collider as Vehicle
	var up := v.global_basis.y.normalized() if v else Vector3.UP
	var at: Vector3 = hit.position
	var n: Vector3 = hit.normal
	var c := n.dot(up)
	var q := G.build.piece_at(hit.collider, hit.shape)
	var tree := false
	if hit.collider is CollisionObject3D and (hit.collider as CollisionObject3D).collision_layer & G.LAYER_TREE:
		var it := G.flora.by_body(hit.collider, hit.shape)
		tree = not it.is_empty() and not it.has("stump") and FloraDefs.LIST[it.k].t == "tree"
	var h: float = (Items.get_def(id).part.size as Vector3).y
	var base := {"v": v}
	if q and q.data.get("form", "") == "net":
		return [_hang(id, at + n * 0.05, up, yaw, {"v": v, "hold": [at, -n]})] if "hang" in may else []
	if c > 0.55:
		for w: String in ["stand", "foot"]:
			if w in may:
				var raise := 0.075 if w == "foot" else 0.0
				var o := at + up * (low(id) + raise - REST)
				out.append(base.merged({"how": w, "xf": Transform3D(Basis(up, 0.0) * _yawed(up, yaw + PI), o), "hold": [at + up * 0.03, -up], "ground": q != null and v == null or q == null and hit.collider is CollisionObject3D and (hit.collider as CollisionObject3D).collision_layer & G.LAYER_TERRAIN}))
	elif c < -0.45:
		if "hang" in may:
			out.append(_hang(id, at, up, yaw, base.merged({"hold": [at + n * 0.03, -n]})))
	else:
		var o := (n - up * c).normalized()
		var b := facing(o, up)
		if tree and "twig" in may:
			out.append(base.merged({"how": "twig", "xf": Transform3D(b, at + o * 0.45 - up * (float(k.ring) - h * 0.5)), "hold": [at + o * 0.06, -o]}))
		if not tree and "hook" in may:
			out.append(base.merged({"how": "hook", "xf": Transform3D(b, at + o * 0.24 - up * (float(k.ring) - h * 0.5)), "hold": [at + o * 0.05, -o]}))
		if "arm" in may:
			out.append(base.merged({"how": "arm", "xf": Transform3D(b, at + o * float(k.wall) + up * h * 0.5), "hold": [at + o * 0.05, -o]}))
		if "gimbal" in may:
			out.append(base.merged({"how": "gimbal", "xf": Transform3D(b, at + o * float(k.wall) + up * (h * 0.5 - float(k.axis))), "hold": [at + o * 0.05, -o]}))
		if "wall" in may:
			out.append(base.merged({"how": "wall", "xf": Transform3D(b, at + o * float(k.wall)), "hold": [at + o * 0.05, -o], "probe": o * 0.09}))
		if "hang" in may and not tree:
			var bottom := _under(at, o, up)
			if bottom != Vector3.INF:
				out.append(_hang(id, bottom, up, yaw, base.merged({"hold": [bottom - up * 0.03, up]})))
	return out


static func _yawed(up: Vector3, yaw: float) -> Basis:
	var b := Basis(Vector3.UP, yaw)
	return Basis(Quaternion(Vector3.UP, up)) * b if up.y < 0.99999 else b


## Низ балки, на бок которой смотрят, если под ней пусто: туда можно подвесить.
static func _under(at: Vector3, out: Vector3, up: Vector3) -> Vector3:
	var x := at - out * 0.07
	for d: float in [0.12, 0.24, 0.36, 0.48]:
		# Сбоку на этой высоте уже пусто - значит, балка кончилась выше.
		var y := x - up * d
		if G.ray(y + out * 0.22, y - out * 0.06, _mask()).is_empty():
			var q := G.ray(y, x + up * 0.05, _mask())
			return q.position if not q.is_empty() and (q.normal as Vector3).dot(up) < -0.4 else Vector3.INF
	return Vector3.INF


static func _hang(id: String, at: Vector3, up: Vector3, yaw: float, x: Dictionary) -> Dictionary:
	var ring: float = KIND[id].ring
	var h: float = (Items.get_def(id).part.size as Vector3).y
	var len := LENS[_len]
	var with := rope_for(id)
	if len > SHORT and with == "":
		len = 0.3
	len = maxf(len, float(x.get("thick", 0.0)))
	var out := {"how": "hang", "len": len, "rope": with if len > SHORT else ""}
	# Ниже пола не повиснет.
	var from := at - up * (0.03 + float(x.get("thick", 0.0)))
	var g := G.ray(from, at - up * (len + ring + 0.06), _mask())
	if not g.is_empty():
		var room := (g.position as Vector3).distance_to(at)
		out.len = maxf(0.05, room - ring - 0.05)
		if room < ring + 0.05:
			out.bad = Lang.t("Здесь низко: не повиснет")
	out.xf = Transform3D(_yawed(up, yaw), at - up * (float(out.len) + ring - h * 0.5))
	return x.merged(out, true)


## На чём висеть: что есть у игрока. Цепь - раз уж её сковали.
static func rope_for(id: String) -> String:
	var b := G.player.bag
	var order := ["chain", "rope"] if KIND[id].get("chain", false) or b.count("chain") > 0 else ["rope", "chain"]
	for q: String in order:
		if b.have(q) > 0:
			return q
	return ""


static func _busy(id: String, s: Dictionary) -> String:
	var sp := PhysicsShapeQueryParameters3D.new()
	var b := BoxShape3D.new()
	b.size = (Items.get_def(id).part.size as Vector3) * 0.72
	sp.shape = b
	sp.transform = Transform3D((s.xf as Transform3D).basis, (s.xf as Transform3D).origin + (s.get("probe", Vector3.ZERO) as Vector3))
	sp.collision_mask = G.LAYER_BUILD | G.LAYER_BODY | G.LAYER_TREE | G.LAYER_VEHICLE
	for h: Dictionary in G.game.get_world_3d().direct_space_state.intersect_shape(sp, 2):
		return Lang.t("Отойди чуть дальше") if h.collider is Player else Lang.t("Здесь занято")
	return ""


## Смотрит ли игрок со светильником на рею или канат: туда его тоже вешают.
static func at_rig(a: Acts, from: Vector3, dir: Vector3, reach: float) -> bool:
	var h := G.player.bag.hand()
	if h.is_empty() or not "hang" in (KIND.get(h.id, {}).get("how", []) as Array):
		return false
	var near: float = reach if a.hit.is_empty() else (a.hit.position as Vector3).distance_to(from) + 0.12
	var r := Rig.look_at_rig(from, dir, minf(near, reach))
	if r.is_empty() or (r.p as Build.Piece).fix == "pulley":
		return false
	place(a, h, r)
	return true


static var VERB: Dictionary = Lang.deep({"stand": "Поставить", "foot": "Поставить", "hang": "Подвесить", "hook": "Повесить на крюк", "twig": "Повесить на сучок", "arm": "Закрепить", "gimbal": "Прибить к стене", "wall": "Прибить к стене"})


## С горящим фонарём ходят и светят: тогда повесить его - дело последнее, и призрак не мешает смотреть.
static func place(a: Acts, h: Dictionary, r := {}) -> void:
	var id: String = h.id
	var lit: bool = h.get("lit", false)
	if _want_id != id:
		_want_id = id
		want = ""
	var all := spots(id, a.hit, r, G.player.yaw + deg_to_rad(a.turn))
	if all.is_empty():
		a._plan = {}
		if lit:
			return
		a.label = Items.title(id) + "\n" + (Lang.t("Вешается под потолок, балку или рею") if KIND[id].how == ["hang"] else Lang.t("Крепится к стене или борту") if KIND[id].how[0] in ["wall", "arm"] and KIND[id].how.size() < 2 else Lang.t("Ставится на ровное"))
		return
	var i := 0
	for j in all.size():
		if all[j].how == want:
			i = j
	var s: Dictionary = all[i]
	var bad: String = s.get("bad", "")
	if bad == "":
		bad = _busy(id, s)
	a._plan = _planned(id, s)
	a._plan_bad = bad
	var go := Acts.act(VERB[s.how], id, "put", 0.34, func() -> void: _put(a, s))
	if lit:
		if bad == "":
			a.list.append(go)
		return
	var def := Items.get_def(id)
	var xf: Transform3D = s.xf
	a._show_ghost(def.part.mesh, xf * Transform3D(Basis.IDENTITY, Vector3(0, -low(id), 0)), Vector3.ONE, bad == "")
	_show_hint(a, id, s)
	a.list.push_front(go)
	if all.size() > 1:
		var next: String = all[(i + 1) % all.size()].how
		a.list.append(Acts.act(Lang.t("Иначе: ") + Lang.low(VERB[next]), "@free", "", 0.0, func() -> void: want = next))
	if s.how == "hang":
		a.list.append(Acts.act(Lang.t("Подвес: %s м") % G.fmt(float(s.len)), "@down", "", 0.0, func() -> void: _len = (_len + 1) % LENS.size()))
	if s.how in ["stand", "foot", "hang"]:
		a.list.append(Acts.act(Lang.t("Повернуть"), "@turn", "", 0.0, func() -> void: a.turn = fposmod(a.turn + 45.0, 360.0)))
	a.label = bad if bad != "" else Items.title(id)
	if bad == "" and s.how == "hang" and LENS[_len] > SHORT and rope_for(id) == "":
		a.label += "\n" + Lang.t("Чтобы повесить ниже, нужна верёвка или цепь")


## Место в том виде, в каком его ставит Acts._place.
static func _planned(id: String, s: Dictionary) -> Dictionary:
	var data := {}
	var v: Vehicle = s.get("v")
	if s.how != "stand":
		data.how = s.how
	if s.how == "hang":
		data.len = snappedf(s.len, 0.001)
		if s.rope != "":
			data.rope = s.rope
	if s.has("tie"):
		data.tie = s.tie
	elif not s.get("ground", false) or s.how != "stand":
		var inv := v.global_transform.affine_inverse() if v else Transform3D.IDENTITY
		data.hold = G.arr(inv * (s.hold[0] as Vector3)) + G.arr(inv.basis * (s.hold[1] as Vector3))
	var tg: Build.Piece = null
	if v:
		tg = Build.Piece.new()
		tg.v = v
	return {"xf": s.xf, "size": Items.get_def(id).part.size, "target": tg, "data": data}


static func _put(a: Acts, s: Dictionary) -> void:
	if a._plan_bad == "" and s.get("rope", "") != "" and not G.player.bag.spend(s.rope, 1):
		G.say(Lang.t("Чтобы повесить ниже, нужна верёвка или цепь"), "bad")
		return
	var was := a._plan
	a._place()
	if a._plan.is_empty() and not was.is_empty() and s.how in ["hang", "hook", "twig"]:
		G.snd.any("creak", 3, (s.xf as Transform3D).origin, -14.0)


## Призрак крепежа рядом с призраком светильника.
static func _show_hint(a: Acts, id: String, s: Dictionary) -> void:
	if not is_instance_valid(_hint):
		_hint = MeshInstance3D.new()
		_hint.top_level = true
		Shade.cast(_hint, false)
		a._ghost.add_child(_hint)
	_hint.material_override = a._ghost.material_override
	var h: float = (Items.get_def(id).part.size as Vector3).y
	var f := mount(id, s.how)
	if s.how == "hang":
		_hint.mesh = G.mesh("lamp_rope")
		_hint.global_transform = (s.xf as Transform3D) * Transform3D(Basis.from_scale(Vector3(1.6, float(s.len) / 0.5, 1.6)), Vector3(0, float(KIND[id].ring) - h * 0.5 + float(s.len), 0))
	elif not f.is_empty():
		_hint.mesh = G.mesh(f[0])
		_hint.global_transform = (s.xf as Transform3D) * Transform3D(Basis.IDENTITY, f[1])
	_hint.visible = s.how == "hang" or not f.is_empty()


static func hide_hint() -> void:
	if is_instance_valid(_hint):
		_hint.visible = false


## Чем держится: [модель, где её ноль в осях детали].
static func mount(id: String, how: String) -> Array:
	var h := low(id)
	match how:
		"hook":
			return ["lamp_hook", Vector3(0, float(KIND[id].ring) - h, 0)]
		"twig":
			return ["lamp_twig", Vector3(0, float(KIND[id].ring) - h, 0)]
		"arm":
			return ["lamp_arm", Vector3(0, -h, 0)]
		"gimbal":
			return ["lamp_cabin_wall", Vector3(0, -h, 0)]
		"foot":
			return ["lamp_cabin_foot", Vector3(0, -h, 0)]
	return []


# --- у жителей и на судах


## Светильник для чертежа: [предмет, место, размер, данные]. at - точка на стене, потолке или полу, out - куда лицом.
static func seat(id: String, how: String, at: Vector3, out := Vector3.FORWARD, len := 0.0, x := {}) -> Array:
	var k: Dictionary = KIND[id]
	var size: Vector3 = Items.get_def(id).part.size
	var data := x.duplicate()
	var o := at
	if how != "stand":
		data.how = how
	match how:
		"stand":
			o.y += low(id) - REST
		"foot":
			o.y += low(id) + 0.075 - REST
		"hang":
			data.len = len
			o.y -= len + float(k.ring) - size.y * 0.5
		"hook":
			o += out * 0.24 - Vector3(0, float(k.ring) - size.y * 0.5, 0)
		"arm":
			o += out * float(k.wall) + Vector3(0, size.y * 0.5, 0)
		"gimbal":
			o += out * float(k.wall) + Vector3(0, size.y * 0.5 - float(k.axis), 0)
		"wall":
			o += out * float(k.wall)
	return [id, Transform3D(facing(out, Vector3.UP), o), size, data]


## Огни судна: кормовой фонарь, на мачтах палубные и якорный, под палубами - по одному. В осях чертежа: +x - нос.
static func fit_out(out: Array, s: Yard.Ship, c: Dictionary, deck: Callable) -> void:
	var L := s.len()
	if s.masts.is_empty() or L < 6.5:
		return
	var put := func(q: Array, x := {}) -> void:
		(q[3] as Dictionary).merge({"on": false, "watch": true, "firm": true})
		(q[3] as Dictionary).merge(x)
		out.append(Shipwright._piece(q[0], q[1], q[2], q[3]))
	var st := s.stations[0]
	var up := Shaped.KEEL.x * 0.5
	if L > 16.0:
		# Три фонаря венца (Shaped._crest) - настоящие: здесь их огонь.
		var y := float(c.zones[0][1]) if c.has("zones") else minf(float(st.top[0]), float(st.top[1]))
		var w := Shaped.breadth(st, y) * 0.96
		var big := clampf(w / 2.4, 0.45, 1.2)
		var at := Vector3(float(st.x) + Shaped.fore(st, y) - 0.22, y + up + 0.12, 0)
		for i: int in [1, 7, 13]:
			var q := lerpf(-1.0, 1.0, i / 14.0)
			var h := (0.30 + w * 0.26) * (1.0 - q * q)
			var x := {"how": "in", "big": snappedf(big * 1.37, 0.01)}
			if i != 7:
				x.dim = true
			put.call(["lamp_stern", Transform3D(Basis(Vector3.UP, PI * 0.5), at + Vector3(-0.2 * h - 0.42 * big, h + 0.62 * big, q * w)), Vector3(0.3, 0.5, 0.3) * big, x])
	elif L > 8.0:
		var y := minf(float(st.top[0]), float(st.top[1])) - 0.42
		put.call(seat("lamp_stern", "arm", Vector3(float(st.x) + Shaped.fore(st, y) - Shaped.RIB.x * 0.5 - 0.03, y + up, Shaped.breadth(st, y) * 0.5), Vector3.LEFT))
	for i in s.masts.size():
		var m: Build.Piece = s.masts[i]
		var r := m.size.y * 0.5
		var x := m.xf.origin.x
		var y: float = deck.call(x)
		if i == 0:
			put.call(seat("lamp_anchor", "hook", Vector3(x + r, y + (2.3 if L > 9.0 else 1.6), 0), Vector3.RIGHT))
		if L > 8.0 and (i == 0 or L > 16.0):
			put.call(seat("lamp_deck", "hook", Vector3(x - r, y + 2.0, 0), Vector3.LEFT))
	if L > 16.0:
		var m: Build.Piece = s.masts[mini(1, s.masts.size() - 1)]
		for i in (c.decks as Array).size() - 1:
			if float(c.decks[i + 1]) - float(c.decks[i]) > 1.7 and float(c.decks[i + 1]) + up < (deck.call(m.xf.origin.x) as float) + 0.1:
				var y := float(c.decks[i]) + up + 1.62
				var x := m.xf.origin.x + m.size.y * 0.5
				# Перед мачтой бывает трап из люка: фонарь висел бы на высоте лица у первой ступени и не пускал наверх. Тогда он сбоку мачты.
				var stairs := out.any(func(q: Build.Piece) -> bool: return q.item == "ladder" and absf(q.xf.origin.z) < 0.8 and q.xf.origin.x > x and q.xf.origin.x - x < 2.2 and absf(q.xf.origin.y - y) < q.size.y * 0.5 + 0.3)
				put.call(seat("lamp_deck", "hook", Vector3(m.xf.origin.x, y, m.size.y * 0.5), Vector3.BACK) if stairs else seat("lamp_deck", "hook", Vector3(x, y, 0), Vector3.RIGHT), {"inner": true})


## Кто следит за огнями судна: 0 - никто, 1 - своя команда (зажигает и гасит, а масло тратится), 2 - хозяева.
static func keeper(v: Vehicle) -> int:
	if v == null or v.folk != "":
		return 2
	var o := G.folk.fleet.of(v)
	if o:
		return 2 if o.host != null else 1 if not o.mates.is_empty() and not o.ashore else 0
	for q in G.folk.seas.ships:
		if q.v == v:
			return 2
	return 0


# --- уже висит или стоит


static func _host(p: Build.Piece) -> Node3D:
	return p.v if p.v else G.build


## Настоящая деталь, а не копия в мировых координатах, что видят кнопки.
static func real(q: Build.Piece) -> Build.Piece:
	return q.v._real(q) if q.v and q.owner_id >= 0 and not q in q.v.parts else q


static func options(a: Acts, q: Build.Piece) -> void:
	var b := G.player.bag
	var d := q.data
	var f: Array = KIND.get(q.item, {}).get("fuel", ["fat", 1])
	var left: float = d.get("left", 1.0)
	var lit: bool = d.get("on", true) and left > 0.0
	if left <= 0.0:
		a.label += Lang.t(": масло кончилось") if f[0] == "fat" else Lang.t(": прогорело")
	if left < 0.5 and b.count(f[0]) >= int(f[1]):
		a.list.append(Acts.act(Lang.t("Заправить"), f[0], "put", 0.5, func() -> void:
			if b.spend(f[0], int(f[1])):
				d.left = 1.0
				d.on = true
				d.erase("watch")))
	a.list.append(Acts.act(Lang.t("Погасить") if lit else Lang.t("Зажечь"), q.item, "put", 0.3, func() -> void:
		d.on = not lit
		d.erase("watch")
		nudge(q, 0.5)
		if not lit and float(d.get("left", 1.0)) <= 0.0:
			G.say(Lang.t("Нечему гореть: сперва заправь"), "bad")
		G.snd.at("ignite" if d.on else "hiss", q.xf.origin, -10.0)))
	if d.get("how", "") == "hang":
		var len := float(d.get("len", 0.3))
		a.list.append(Acts.act(Lang.t("Ниже"), "@down", "take", 0.25, func() -> void: _lower(q, 0.2), true))
		if len > 0.06:
			a.list.append(Acts.act(Lang.t("Выше"), "rope", "take", 0.25, func() -> void: _lower(q, -0.2), true))
	if d.get("how", "in") != "in" and a.hand_id() == "":
		a.list.append(Acts.act(Lang.t("Качнуть"), "@hand", "take", 0.2, func() -> void: nudge(q, 2.2)))


static func nudge(q: Build.Piece, k: float) -> void:
	var p := real(q)
	if p and is_instance_valid(p.node) and p.node is Fixture:
		(p.node as Fixture).push(G.player.look() * k)


## Отпустить или подтянуть подвес.
static func _lower(q: Build.Piece, dl: float) -> void:
	var p := real(q)
	if p == null:
		return
	var len := float(p.data.get("len", 0.3))
	var now := clampf(len + dl, 0.05, 3.0)
	if now > SHORT and not p.data.has("rope"):
		var with := rope_for(p.item)
		if with == "" or not G.player.bag.spend(with, 1):
			G.say(Lang.t("Чтобы повесить ниже, нужна верёвка или цепь"), "bad")
			return
		p.data.rope = with
	var host := _host(p)
	var up := p.xf.basis.y
	if dl > 0.0:
		var foot := host.global_transform * (p.xf.origin - up * (p.size.y * 0.5 + 0.02))
		var g := G.ray(foot, foot - host.global_basis * up * (now - len + 0.05), _mask())
		if not g.is_empty():
			now = len + maxf(0.0, (g.position as Vector3).distance_to(foot) - 0.05)
	p.data.len = snappedf(now, 0.001)
	move(p, Transform3D(p.xf.basis, p.xf.origin - up * (now - len)))
	if is_instance_valid(p.node) and p.node is Fixture:
		(p.node as Fixture).rig_up()
	G.snd.any("creak", 3, q.xf.origin, -12.0)


## Передвинуть деталь вместе с её формой, никого не тревожа.
static func move(p: Build.Piece, xf: Transform3D) -> void:
	p.xf = xf
	if p.v:
		if p.owner_id >= 0:
			p.v.shape_owner_set_transform(p.owner_id, xf)
	else:
		if p.owner_id >= 0 and is_instance_valid(p.body):
			p.body.shape_owner_set_transform(p.owner_id, xf)
		G.build.structure.remove(p.id)
		G.build._weigh(p)
	if is_instance_valid(p.node):
		p.node.transform = xf


## Что падает или идёт в руки: сколько осталось и горит ли.
static func stack(p: Build.Piece) -> Dictionary:
	var st := {"id": p.item, "n": 1}
	var left := float(p.data.get("left", 1.0))
	if left < 0.995:
		st.x = maxf(0.0, left) * float(Items.get_def(p.item).get("burn", 3000.0))
	if p.data.get("on", true) and left > 0.0:
		st.lit = true
	return st


## Снял - светильник в руке и горит, как горел. Верёвка возвращается.
static func take(q: Build.Piece) -> void:
	var b := G.player.bag
	var st := stack(q)
	var rope: String = q.data.get("rope", "")
	G.build.remove_piece(q)
	if b.slots[b.sel].is_empty():
		b.slots[b.sel] = st
		G.hud.got(st.id, 1)
		G.game.learn_item(st.id)
		b.touch()
		G.player.hands.redraw()
	else:
		st.erase("lit")
		b.gain(st, q.xf.origin)
	if rope != "":
		b.gain({"id": rope, "n": 1}, q.xf.origin)


## Опоры не стало или светильник сбили.
static func fall(p: Build.Piece) -> void:
	var host := _host(p)
	var xf := host.global_transform * p.xf
	if is_instance_valid(p.node) and p.node is Fixture:
		xf = (p.node as Fixture).body_xf()
	var vel := (host as Vehicle).linear_velocity if host is Vehicle else Vector3.ZERO
	var st := stack(p)
	var rope: String = p.data.get("rope", "")
	if p.v:
		p.v._free_part(p)
	else:
		G.build.remove(p.id)
	G.loose.spawn(st, xf, vel)
	if rope != "":
		G.loose.spawn({"id": rope, "n": 1}, xf.translated(Vector3(0, 0.3, 0)), vel)


## Огонь пролился: занимается то, на что упало, или что-то рядом. Правила те же, что у факела, - горит только горючее и не в дождь.
static func spill(at: Vector3, r := 1.0) -> bool:
	if G.sky.rain > 0.3 and G.fires._open_sky(at) or G.water.level(at) > at.y:
		return false
	var h := G.ray(at + Vector3(0, 0.15, 0), at - Vector3(0, 0.45, 0), G.LAYER_BUILD | G.LAYER_VEHICLE)
	if not h.is_empty():
		var q := G.build.piece_at(h.collider, h.shape)
		if q and Items.STUFF[q.stuff].burn:
			G.fires.ignite_part(q, "упавший светильник")
			return true
	G.fires._around(at, r, "упавший светильник")
	return true


# --- в руке и на земле


## Кнопки для светильника в руке: зажечь, погасить, заправить.
static func in_hand(a: Acts, h: Dictionary) -> void:
	var p := G.player
	var d := Items.get_def(h.id)
	var f: Array = KIND[h.id].fuel
	var x := float(h.get("x", d.burn))
	if x < float(d.burn) * 0.5 and p.bag.count(f[0]) >= int(f[1]):
		a.list.append(Acts.act(Lang.t("Заправить"), f[0], "put", 0.5, func() -> void:
			if p.bag.spend(f[0], int(f[1])):
				h.erase("x")
				p.bag.touch()))
	if h.get("lit", false):
		a.list.append(Rank.small(Acts.act(Lang.t("Погасить"), h.id, "", 0.0, func() -> void:
			h.lit = false
			p.hands.redraw())))
	elif x > 0.0:
		a.list.append(Acts.act(Lang.t("Зажечь"), h.id, "strike", 0.6, func() -> void:
			_single(h)
			h.lit = true
			G.snd.ui("ignite", -6.0)
			p.hands.redraw()))


## Горит один, а не вся стопка: остальные уходят в рюкзак.
static func _single(h: Dictionary) -> void:
	var n := int(h.get("n", 1))
	if n > 1:
		h.n = 1
		h.lit = true
		h.x = float(h.get("x", Items.get_def(h.id).burn))
		G.player.bag.gain({"id": h.id, "n": n - 1})


## Огонь на модели: язычки на фитилях и светящееся стекло. m - модель светильника, ноль - как у неё самой.
static func flames(id: String, m: Node3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var k: Dictionary = KIND.get(id, {})
	if k.has("lit") and G.has_mesh(k.lit):
		out.append(G.model(k.lit, m, false))
	var w := wicks(id)
	if w.size() > 2:
		# Свечи люстры - одним вызовом.
		var n := G.many()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = G.mesh("flame_drop")
		mm.instance_count = w.size()
		for i in w.size():
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, i * 1.7), w[i]))
		n.multimesh = mm
		n.material_override = G.mat("solid")
		Shade.cast(n, false)
		m.add_child(n)
		out.append(n)
	else:
		for at: Vector3 in w:
			var t := G.model(k.get("tongue", "flame_drop"), m, false)
			t.position = at
			out.append(t)
	return out


## Горящий светильник, что лежит или летит: светит, пока не догорит, а от сильного удара проливает огонь или гаснет.
class Drop extends Node3D:
	var item: LooseItem
	var _glow: Glow
	var _vel := Vector3.ZERO
	var _t := 0.3

	static func on(b: LooseItem) -> Drop:
		var d := Drop.new()
		d.item = b
		d.name = "Drop"
		b.add_child(d)
		var l: Dictionary = Items.get_def(b.st.id).light
		if G.loose:
			G.loose.litter.out(b)
		Lamps.flames(b.st.id, b._mi)
		d._glow = Glow.make(d, l.c, l.r, float(l.e) * 0.8, Vector3(0, 0.1, 0))
		d.set_physics_process.call_deferred(true)
		return d

	func _physics_process(dt: float) -> void:
		var v := item.linear_velocity
		var hit := (_vel - v).length()
		_vel = v
		_t -= dt
		if _t > 0.0:
			return
		if item.freeze:
			_t = 0.25
		item.st.x = float(item.st.get("x", Items.get_def(item.st.id).burn)) - maxf(dt, 0.25 if item.freeze else dt)
		_glow.power = float(Items.get_def(item.st.id).light.e) * lerpf(0.35, 0.8, G.sky.night) * randf_range(0.92, 1.04)
		if item._wet or float(item.st.x) <= 0.0:
			out()
		elif hit > 3.4:
			knocked(hit)

	func knocked(hit: float) -> void:
		var at := item.global_position
		if randf() < clampf((hit - 2.0) / 5.0, 0.0, 0.85):
			G.snd.at("glass_break" if Lamps.KIND[item.st.id].fuel[0] == "fat" else "thud", at, -6.0)
			if Lamps.spill(at):
				Fx.burst(at, Color("ffb347"), 12, 2.0, 0.07)
			item.st.x = float(item.st.x) * 0.3
			out()

	func out() -> void:
		item.st.erase("lit")
		G.snd.at("hiss", item.global_position, -12.0)
		for c in item._mi.get_children():
			c.queue_free()
		queue_free()
