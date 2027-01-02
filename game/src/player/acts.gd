class_name Acts
extends Node3D
## Что можно сделать прямо сейчас: смотрит, на что наведён взгляд и что в руке, и собирает список действий.
## Порядок и места кнопок назначает Rank.

const REACH := 3.4
const EARTH: Dictionary = {
	1: ["dirt", 0.12], 2: ["dirt", 0.12], 3: ["sand", 0.12], 4: ["clay", 0.10], 5: ["gravel", 0.11], 6: ["stone", 0.10], 7: ["snow", 0.12],
	8: ["stone", 0.16], 9: ["stone", 0.16], 10: ["stone", 0.16], 11: ["stone", 0.16], 12: ["stone", 0.16], 13: ["stone", 0.16],
	14: ["stone", 0.16], 15: ["basalt", 0.11], 16: ["limestone", 0.10], 17: ["ice", 0.11], 18: ["dirt", 0.12], 19: ["mud", 0.12], 21: ["dirt", 0.12], 22: ["stone", 0.16]}
static var MAT_NAME: Array[String] = Lang.list(["", "Дёрн", "Земля", "Песок", "Глина", "Гравий", "Камень", "Снег", "Угольный пласт", "Медная жила", "Оловянная жила", "Железная жила", "Золотая жила", "Сера", "Селитра", "Базальт", "Известняк", "Лёд", "Пашня", "Ил", "Коренная порода", "Плотная земля", "Кристаллы"])

var list: Array[Dictionary] = []
var face: Array[int] = []  # что на каких кнопках, см. Rank: [главная, вторая, третья, плашки...] - номера в list, -1 - пусто
var label := ""
var bar := -1.0
var dirty := true
var target: Object = null
var hit: Dictionary = {}
var held := false
var turn := 0.0
var tilt := 0
var free := false
var pose := 0  # как повёрнута деталь, см. Mason
var assist := true
var angler: Angler
var tug: Hawser
var pole: Poling
var _tick := 0.0
var _down := ""
var _wait := 0.0
var _heap: Dictionary = {}
var _heap_more: Array[Dictionary] = []
var _lead: Dictionary = {}  # это на большой кнопке, что бы ни было в руке
var _late: Array[Dictionary] = []  # в самый конец списка: то, что не должно попасть под палец случайно
var _ghost: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _plan: Dictionary = {}
var _knot: Dictionary = {}  # куда привязан первый конец каната
var _plan_bad := ""
var _hole: Dictionary = {}
var _hole_t := 0.0
var _carry: Dictionary = {}  # недобранные доли вынутого
var _draw := -1.0
var _reload := 0.0
var _zoom_on := false
var _idle := 0.0


func _ready() -> void:
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.albedo_color = Color(0.6, 1.0, 0.5, 0.45)
	_ghost = MeshInstance3D.new()
	_ghost.top_level = true
	_ghost.material_override = _ghost_mat
	Shade.cast(_ghost, false)
	_ghost.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ghost.visible = false
	add_child(_ghost)
	angler = Angler.new()
	add_child(angler)
	tug = Hawser.new()
	add_child(tug)
	pole = Poling.new()
	add_child(pole)


func zoom(z: float) -> float:
	if _zoom_on:
		return 16.0
	if _draw > 0.1:
		return z - 14.0 * _draw
	return z


static func act(n: String, ic: String, kind: String, t: float, fn: Callable, rep := false) -> Dictionary:
	return {"n": n, "key": Lang.source(n), "ic": ic, "kind": kind, "t": t, "fn": fn, "rep": rep}


func hand_id() -> String:
	var h := G.player.bag.hand()
	return "" if h.is_empty() else h.id


func hand_tool() -> Dictionary:
	return Items.get_def(hand_id()).get("tool", {})


func hand_kind() -> String:
	return hand_tool().get("kind", "")


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"дела", since)


func _each_frame(dt: float) -> void:
	var p := G.player
	if not p.active or p.dead or p.asleep:
		_ghost.visible = false
		return
	if not _lent.is_empty():
		_give_back()
	Gunlaying.follow(dt)
	_reload = maxf(0.0, _reload - dt)
	_wait -= dt
	_tick -= dt
	_hole_t -= dt
	# Валун живёт только в руках: взялся за другое - положил.
	for i in Bag.SIZE:
		if i != p.bag.sel and p.bag.slots[i].get("id", "") in ["boulder", "carcass"]:
			var was := p.bag.slots[i]
			p.bag.slots[i] = {}
			p.bag.touch()
			var f := p.look() * Vector3(1, 0, 1)
			G.loose.drop(_stone_of(was) if was.id == "boulder" else was, p.eye() + f.normalized() * 0.9 + Vector3(0, -0.7, 0), Vector3.DOWN * 0.1)
	if _tick < 0.0 or dirty:
		_tick = 0.09
		var since := Laps.open()
		_look(dirty)
		Laps.shut(&"дела: взгляд", since)
	if _draw >= 0.0:
		_draw = minf(1.0, _draw + dt * 1.3)
		p.hands.pull = _draw
	else:
		p.hands.pull = 0.0
	if held and _wait <= 0.0 and not p.hands.busy:
		for a in list:
			if a.rep and a.n == _down and not a.has("off"):
				_run(a)
				break


var _from: Array = []  # при каких обстоятельствах и куда глядя собран нынешний набор
var _had := false  # была ли у него живая цель


## Взгляд, порядок кнопок и защита от мелькания: рука дрогнула, и прицел на миг соскочил с цели - прежние кнопки стоят ещё треть
## секунды. Повёл взгляд, шагнул, сменил вещь или что-то сделал - новые сразу.
func _look(now: bool) -> void:
	var p := G.player
	# Цель исчезла после прошлого пересчёта - держать прежние кнопки не к чему.
	var was := {} if now or list.is_empty() or _had != is_instance_valid(target) else {"list": list.duplicate(), "face": face.duplicate(), "label": label, "bar": bar, "target": target, "had": is_instance_valid(target), "hit": hit, "plan": _plan, "bad": _plan_bad,
		"ghost": [_ghost.visible, _ghost.mesh, _ghost.global_transform, _ghost_mat.albedo_color]}
	dirty = false
	var c := Laps.open()
	_scan()
	Laps.shut(&"дела: взгляд: цель", c)
	c = Laps.open()
	if not HouseGhost.now and not angler.busy() and G.player.deck and G.player.vehicle == null and not G.player.climbing:
		SideLadder.acts(self)
	_grips()
	Laps.shut(&"дела: взгляд: трап и хватка", c)
	c = Laps.open()
	Rank.order(self)
	Laps.shut(&"дела: взгляд: порядок кнопок", c)
	_had = is_instance_valid(target)
	_eyed()
	var here := [p.bag.sel, hand_id(), p.rest, p.deck, p.vehicle, p.mount, p.in_water, tug.busy(), Haul.busy()]
	var on := [hit.get("collider"), hit.get("shape", 0)]
	var same: bool = not was.is_empty() and _from.size() == 5 and here == _from[0] and _from[1].dot(p.look()) > cos(Rank.SHIVER) and _from[2].distance_to(p.global_position) < 0.12
	if same and on != _from[3] and _names(list) != _names(was.list) and Time.get_ticks_msec() < int(_from[4]) + int(Rank.HOLD * 1000.0) and was.had == is_instance_valid(was.target) and is_instance_valid(was.hit.get("collider")) == was.hit.has("collider"):
		list.assign(was.list)
		face.assign(was.face)
		label = was.label
		bar = was.bar
		target = was.target if was.had else null
		_had = was.had
		hit = was.hit
		_plan = was.plan
		_plan_bad = was.bad
		_ghost.visible = was.ghost[0]
		_ghost.mesh = was.ghost[1]
		_ghost.global_transform = was.ghost[2]
		_ghost_mat.albedo_color = was.ghost[3]
		return
	_from = [here, p.look(), p.global_position, on, Time.get_ticks_msec()]


static func _names(l: Array) -> Array:
	return l.map(func(a: Dictionary) -> String: return a.n)


# --- кнопка


## Нажали место на экране: 0 - главная, 1 и 2 - большие над ней, дальше малые.
func tap(i: int) -> void:
	if i < face.size() and face[i] >= 0:
		press(face[i])


func press(i := 0) -> void:
	if i >= list.size() or G.player.hands.busy and i > 0:
		return
	var a := list[i]
	if a.has("off"):
		G.say(a.off, "bad")  # погашенная кнопка только говорит, чего не хватает
		return
	if a.has("foe") and not _sure_of():
		return  # этот человек только что влез под прицел: целились не в него
	held = true
	_down = a.n
	if a.has("pull"):
		_draw = 0.0
		G.snd.ui("bow", -14.0, 0.0, 0.6)
		if is_instance_valid(target) and target is Person and (target as Person).kid:
			(target as Person).startle(G.player.global_position, G.player, false)  # целится в ребёнка
		return
	if not G.player.hands.busy:
		_run(a)


const STEADY := 600  # мс: столько человек уже под прицелом, раньше удар не проходит

var _who := 0  # на кого смотрят
var _who_at := 0  # и с какого мига


func _eyed() -> void:
	var id := target.get_instance_id() if is_instance_valid(target) else 0
	if id != _who:
		_who = id
		_who_at = Time.get_ticks_msec()


## Того ли бьют, в кого целились: мимо мог пройти другой, и кнопка сменилась под пальцем. С тем, кто сам дерётся, не ждут.
func _sure_of() -> bool:
	_eyed()
	return not is_instance_valid(target) or not target is Person or (target as Person)._angry > 0.0 or Time.get_ticks_msec() - _who_at > STEADY


func release() -> void:
	held = false
	tug.ease()
	if _draw >= 0.0:
		var k := _draw
		_draw = -1.0
		if k > 0.25:
			_loose_arrow(k)
	if angler.busy():
		angler.let_go()


func _run(a: Dictionary) -> void:
	_idle = 0.0
	if a.kind == "":
		_wait = 0.25
		a.fn.call()
		dirty = true
		return
	var slow := (1.0 if G.player.energy > 8.0 else 1.6) * G.player.slack()
	_wait = 0.05
	if a.has("foe"):
		Person.scatter(G.player.global_position)
	G.player.hands.swing(a.kind, float(a.t) * slow, func() -> void:
		(a.fn as Callable).call()
		dirty = true)


## Выбросить одну штуку того, что в руках или на плече, без прицела. Дальше материал живёт, как положенный: лежит, тонет,
## входит в кучу, его подбирают жители.
func toss_hand() -> void:
	var p := G.player
	var st := p.bag.hand()
	if st.is_empty() or p.hands.busy or angler.busy() or _draw >= 0.0:
		return
	var one := _stone_of(st) if st.id == "boulder" else st.duplicate()
	one.n = 1
	if int(st.get("n", 1)) > 1 and st.id != "boulder":
		st.n = int(st.n) - 1
	else:
		p.bag.slots[p.bag.sel] = {}
	toss(one)
	p.bag.touch()
	G.snd.ui("swing", -8.0)
	_idle = 0.0
	dirty = true


## Вещь летит перед игроком и падает. Длинное - поперёк, а в узком месте - вдоль взгляда; сквозь стену ничего не уходит.
static func toss(st: Dictionary) -> LooseItem:
	var p := G.player
	var f := (p.look() * Vector3(1, 0, 1)).normalized()
	var side := Vector3.UP.cross(f)  # ось X вещи поперёк взгляда
	var s := G.loose.size_of(st)
	var o := p.global_position
	var up := maxf(0.9, s.y * 0.5 + 0.2)
	var across := Basis(side, Vector3.UP, f)
	var along := Basis(f, Vector3.UP, -side)
	var xf := Transform3D(across, o + f * 0.45 + Vector3(0, up, 0))
	for q: Array in [[across, 0.95 + s.z * 0.5], [along, 0.55 + s.x * 0.5], [across, 0.5 + s.z * 0.5], [along, s.x * 0.5 - 0.3], [along, 0.0], [along, 0.5 - s.x * 0.5]]:
		var t := Transform3D(q[0], o + f * float(q[1]) + Vector3(0, up, 0))
		if _roomy(t, s):
			xf = t
			break
	var v := f * 1.6 + Vector3(0, 0.5, 0)
	if p.vehicle:
		v += p.vehicle.linear_velocity
	elif p.deck:
		v += p.deck.linear_velocity
	return G.loose.spawn(st, xf, v)


## Свободно ли место и нет ли до него стены.
static func _roomy(t: Transform3D, s: Vector3) -> bool:
	if not G.ray(G.player.eye(), t.origin, G.SOLID).is_empty():
		return false
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = (s * 0.94).max(Vector3.ONE * 0.04)
	q.shape = box
	q.transform = t
	q.collision_mask = G.SOLID
	return G.player.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _tire(v: float) -> void:
	G.player.energy = maxf(0.0, G.player.energy - v)


# --- что перед глазами


## Труба, карта и книга: в руке от них один толк, где бы ни сидел.
func _o_kit(h: Dictionary) -> void:
	var id: String = h.get("id", "")
	if id == "spyglass":
		list.append(act(Lang.t("Убрать") if _zoom_on else Lang.t("Смотреть"), "spyglass", "", 0.0, func() -> void: _zoom_on = not _zoom_on))
	else:
		_zoom_on = false
	if id == "map":
		list.append(act(Lang.t("Открыть карту"), "map", "", 0.0, func() -> void: G.hud.open("map")))
	if id == "book":
		list.append(act(Lang.t("Читать"), "book", "", 0.0, func() -> void: G.hud.open("book", h)))
	if id == "chart":
		list.append(act(Lang.t("Развернуть карту"), "chart", "", 0.0, func() -> void: G.hud.open("chart", h)))
	if id == "bottle":
		list.append(act(Lang.t("Достать записку"), "bottle", "take", 0.8, Treasure.uncork))


## Верёвка от груза и шест: их кнопки стоят поверх того, на что смотришь.
func _grips() -> void:
	if HouseGhost.now or angler.busy() or G.folk.culprit.tied():
		return
	tug.offer(self)
	pole.offer(self)
	if not list.is_empty() and list[0].has("off") and not label.contains(str(list[0].off)):
		label += ("\n" if label != "" else "") + str(list[0].off)


func _scan() -> void:
	var p := G.player
	_heap_more.clear()
	_late.clear()
	_lead = {}
	list.clear()
	label = ""
	bar = -1.0
	target = null
	_ghost.visible = false
	Lamps.hide_hint()
	if HouseGhost.now:
		HouseGhost.now.options(self)
		return
	G.folk.harbor.hail(self)
	Landfall.hail(self)
	G.folk.parcel.hail(self)
	for q in list:
		Rank.low(q)  # вопрос с борта или от старшего приходит сам: под палец, занятый делом, он не встаёт
	if G.folk.culprit.options(self) or G.folk.jail.options(self):
		return
	if p.vehicle:
		p.vehicle.options(self)
		_o_rower()
		return
	if p.rest != "":
		_o_rest()
		return
	if p.mount:
		list.append(Rank.low(act(Lang.t("Слезть"), "@down", "", 0.0, p.dismount)))
		label = p.mount.title()
		_o_kit(p.bag.hand())
		snack()
		return
	if Gunlaying.held():
		# Наводит взглядом: смотрит он за борт, а под рукой у него пушка.
		var gun: Build.Piece = Gunlaying.mine.g
		target = Gunlaying.mine.v
		label = Items.title(gun.item)
		_o_fixture((Gunlaying.mine.v as Vehicle).piece_at((Gunlaying.mine.v as Vehicle).shape_owner_get_shape_index(gun.owner_id, 0)))
		return
	var from := p.eye()
	var dir := p.look()
	var c0 := Laps.open()
	hit = see(from, dir)
	Laps.shut(&"дела: взгляд: луч", c0)
	var it: Dictionary = hit.get("plant", {})
	var leaf: Vector3 = hit.position if not it.is_empty() else Vector3.INF
	if not it.is_empty():
		hit = hit.back  # ставят и сажают на землю за кустом, а не на его листья
	if angler.busy():
		angler.options(self)
		return
	var h := p.bag.hand()
	var id := hand_id()
	var lit: bool = Lamps.has(id) and h.get("lit", false)
	if not lit and Lamps.at_rig(self, from, dir, REACH):
		Lamps.in_hand(self, h)
		return
	var def := Items.get_def(id)
	# С доской в руках у самой мачты строят, а не дёргают фал: снасть под взглядом уступает, если детали нашлось место.
	var built := def.has("part") and not hit.is_empty() and not id in ["rope", "pulley", "sailcloth", "stick", "stone"] and _knot.is_empty()
	var before := [list.duplicate(), label]
	if not built and _o_rig(from, dir, id):
		if lit:
			Lamps.at_rig(self, from, dir, REACH)
		return
	var kind := hand_kind()
	var on := hit.get("collider") as Vehicle
	var slope := Camp.look(id, from, dir, REACH, on if on else p.deck if is_instance_valid(p.deck) else null)
	if slope != Vector3.INF:
		hit = {"position": slope, "normal": Vector3.UP, "collider": Camp.host if Camp.host else G.build._regions[Camp.aimed.rk].body, "shape": 0}
		target = hit.collider
		_o_place(h, def)
		return
	if id == "boulder":
		_o_boulder()
		return
	if kind == "bow" or kind == "gun":
		_o_shoot(kind)
	if kind == "rod":
		list.append(act(Lang.t("Забросить"), "rod", "cast", 0.7, func() -> void: angler.cast()))
	_o_kit(h)
	# Вода ближе, чем твёрдое?
	var wet := _water_hit(from, dir)
	if wet != Vector3.INF and not hit.is_empty() and hit.collider is Vehicle and wet.distance_to(hit.position) < 0.5:
		wet = Vector3.INF  # волна захлестнула плот, но смотрят-то на него
	if leaf != Vector3.INF and wet.distance_to(from) > leaf.distance_to(from):
		wet = Vector3.INF
	if def.has("fit"):
		_o_fit(def)
	var at: Vector3 = hit.get("position", from + dir * 2.0)
	if it.is_empty() and (hit.is_empty() or hit.collider.collision_layer & (G.LAYER_TERRAIN | G.LAYER_TREE)):
		it = Sight.pick(at, 0.42)
	if not G.folk.seas.ships.is_empty() or not G.folk.seas.beasts.is_empty():
		_o_sea()
	if wet != Vector3.INF:
		# Камень или ракушка на мелком дне: сперва поднять, а напиться можно и рядом.
		if not hit.is_empty() and hit.collider is LooseItem:
			target = hit.collider
			_o_loose(hit.collider)
		elif not it.is_empty() and FloraDefs.LIST[it.k].t == "pick":
			_o_pick(it)
		var under := label if not list.is_empty() else ""
		_o_water(wet)
		label = under if under != "" else label
	elif hit.is_empty():
		if not it.is_empty():
			_o_pick(it)
	else:
		var c: Object = hit.collider
		target = c
		if leaf != Vector3.INF:
			_o_pick(it)
		elif c is LooseItem:
			_o_loose(c)
		elif c is Person:
			_o_person(c)
		elif c is Creature:
			_o_creature(c)
		elif c is Fire:
			_o_fire(c)
		elif c is Snares.Snare:
			(c as Snares.Snare).hail(self)
		elif c is Sack:
			label = Lang.t("Мешок с вещами")
			list.append(act(Lang.t("Забрать"), "@bag", "take", 0.35, (c as Sack).take))
		elif c is Beach.Stack:
			(c as Beach.Stack).hail(self)
		elif c is LogRaft:
			(c as LogRaft).hail(self)
		elif c is Wares:
			(c as Wares).hail(self)
		elif c is Joinery.Blanks:
			(c as Joinery.Blanks).hail(self)
		elif c is Parcel.Bundle:
			(c as Parcel.Bundle).hail(self)
		elif c is SitePile:
			label = (c as SitePile).label()
			if c is Stash.Pile:
				(c as Stash.Pile).options(self)
		elif c is Graves.Rows:
			(c as Graves.Rows).hail(self)
		elif c is Graves.Lone:
			(c as Graves.Lone).hail(self)
		elif c is Farewell.Lying:
			(c as Farewell.Lying).hail(self)
		elif c is Shops.Good:
			(c as Shops.Good).hail(self)
		elif c is Bespoke.Stand:
			(c as Bespoke.Stand).hail(self)
		elif c is Fare.Board:
			(c as Fare.Board).hail(self)
		elif c is Vehicle:
			_o_vehicle(c)
		elif c.collision_layer & G.LAYER_TREE:
			var q := G.flora.by_body(c, hit.shape)
			if not q.is_empty():
				_o_plant(q)
		elif c.collision_layer & G.LAYER_BUILD:
			var pc := G.build.piece_at(c, hit.shape)
			if pc:
				_o_piece(pc)
		elif not it.is_empty():
			_o_pick(it)
		elif c.collision_layer & G.LAYER_TERRAIN:
			_o_ground(at, hit.normal)
	# С плота и вплавь на дне не строят: под взглядом вода. И в огонь деталь не ставят, её туда подбрасывают.
	var afar: bool = wet != Vector3.INF and not (hit.get("collider") is Vehicle) and (p.deck != null or p.in_water and id in ["stick", "stone"])
	var put: bool = (def.has("part") or def.has("fire") or def.has("onfire")) and not hit.is_empty() and not (target is LooseItem or target is Creature or target is Person or target is Fire and not def.has("onfire")) and not afar
	if put:
		var c1 := Laps.open()
		_o_place(h, def)
		Laps.shut(&"дела: взгляд: место детали", c1)
	if built and not (put and _ghost.visible and _plan_bad == ""):
		# Места детали тут нет: тогда главная - снасть перед глазами.
		var place := [list.duplicate(), label, _ghost.visible]
		list.assign(before[0])
		label = before[1]
		if _o_rig(from, dir, id):
			_ghost.visible = false
			_plan = {}
			return
		list.assign(place[0])
		label = place[1]
		_ghost.visible = place[2]
	if not put and target is LooseItem and def.has("part") and can_lay(def) and Lay.long_(G.loose.size_of(h)) and Lay.long_((target as LooseItem).size()):
		# С бревном в руках смотришь на лежащее бревно: значит, складываешь штабель.
		_o_lay(h, def, false)
	if id in ["snare", "snare_big"] and not hit.is_empty() and hit.collider.collision_layer & G.LAYER_TERRAIN:
		G.snares.offer(self, at, hit.normal)
	if id == "carcass" and h.has("kind") and not hit.is_empty() and (hit.normal as Vector3).y > 0.5 and (target is StaticBody3D and not target is Fire):
		_o_carcass(h)
	if (Cargo.is_cargo(id) or Stock.has(id)) and not hit.is_empty() and (hit.normal as Vector3).y > 0.6 and (target is StaticBody3D and not target is Fire or target is Vehicle):
		_o_set(h)
	if not hit.is_empty() and hit.collider is Vehicle and not h.is_empty() and not Cargo.is_cargo(id) and (hit.normal as Vector3).y > 0.6:
		_o_load(h, def)
	list.append_array(_heap_more)
	_o_self(h, def)
	if target == null or target is Vehicle and (p.deck == null or target == p.deck) or target is StaticBody3D and target.collision_layer & G.LAYER_TERRAIN:
		_o_oars()  # и глядя просто вперёд, на воду и на берег
	_o_settle(id)
	list.append_array(_late)
	if Haul.busy() and target != Haul.now and Haul.now.rolled:
		list.push_front(act(Lang.t("Отпустить"), "keg", "take", 0.2, Haul.now.let_go))
	if not _lead.is_empty() and (not def.has("part") or id == "rope" and p.in_water):
		list.erase(_lead)
		list.push_front(_lead)


## Что перед глазами: столкновения, а поверх них сами видимые грани там, где они расходятся. Взгляд в тушу находит тушу, а не
## землю под ней, взгляд в колодец - ворот с ведром. Взялся за куст - в ответе он сам (plant), а место - на его листве.
func see(from: Vector3, dir: Vector3) -> Dictionary:
	var skip: Array[RID] = [G.player.get_rid()]
	var got := _see(from, dir, skip)
	var beside := {}
	for i in 3:
		var one: Variant = got.get("collider")
		if not one is Person or (one as Person).shows(from, from + dir * REACH):
			break
		if beside.is_empty():
			beside = got
		skip.append((one as Person).get_rid())
		got = _see(from, dir, skip)
	# Кто сидит в шлюпке, того луч не видит: ищем его самого, если перед ним ничего нет.
	var sits := Rowers.seen(from, dir, minf(REACH, from.distance_to(got.position) + 0.35) if got.has("position") else REACH)
	if sits:
		return {"collider": sits, "position": sits.global_position + Vector3(0, 0.6, 0), "normal": -dir, "shape": 0, "rid": sits.get_rid()}
	# Мимо человека смотрят на вещь за ним. А когда там одна земля или пусто - на него самого.
	if not beside.is_empty() and (got.is_empty() or got.get("collider") is CollisionObject3D and (got.collider as CollisionObject3D).collision_layer & G.LAYER_TERRAIN):
		return beside
	return got


func _see(from: Vector3, dir: Vector3, skip: Array[RID]) -> Dictionary:
	skip = skip.duplicate()
	var h := G.ray(from, from + dir * REACH, G.SOLID | G.LAYER_BODY | G.LAYER_LOOSE, skip)
	var lying := {}
	for i in 4:
		# Туша - это её видимые грани. Грубое тело вокруг неё годится, только когда за ним одна земля: так ловятся и рёбра остова.
		if h.is_empty() or not h.collider is Creature or not (h.collider as Creature).dead:
			break
		if lying.is_empty():
			lying = h
		skip.append(h.rid)
		h = G.ray(from, from + dir * REACH, G.SOLID | G.LAYER_BODY | G.LAYER_LOOSE, skip)
	if not h.is_empty() and h.collider is Vehicle:
		_flat_raft(h)
	if h.is_empty() or not h.collider is Creature:
		# Морда, круп и шея торчат из столбика столкновений: смотришь на зверя - значит, на него.
		var beast := G.fauna.aimed(from, dir, minf(REACH, from.distance_to(h.position) + 0.05) if not h.is_empty() else REACH, h.is_empty() or h.collider is LooseItem or h.collider.collision_layer & G.LAYER_TERRAIN)
		if beast != null:
			h = {"collider": beast, "position": beast.global_position + Vector3(0, beast.height(), 0), "normal": -dir, "shape": 0, "rid": beast.get_rid()}
	var far := REACH if h.is_empty() else from.distance_to(h.position) + (0.02 if h.collider.collision_layer & G.LAYER_TERRAIN else -0.01)
	var q := Sight.first(from, from + dir * far)
	if q.is_empty() and lying.is_empty() and (h.is_empty() or h.collider.collision_layer & G.LAYER_TERRAIN):
		q = Sight.fruit(from, from + dir * far)
	if q.is_empty():
		return lying if not lying.is_empty() and (h.is_empty() or h.collider.collision_layer & G.LAYER_TERRAIN) else h
	if q.has("beast"):
		return {"collider": q.beast, "position": q.position, "normal": q.normal, "shape": 0, "rid": (q.beast as Creature).get_rid()}
	if q.has("fire"):
		return {"collider": q.fire, "position": q.position, "normal": q.normal, "shape": 0, "rid": (q.fire as Fire).get_rid()}
	if q.has("thing"):
		return {"collider": q.thing, "position": q.position, "normal": q.normal, "shape": 0, "rid": (q.thing as LooseItem).get_rid()}
	if q.has("piece"):
		var p: Build.Piece = q.piece
		return {"collider": p.body, "position": q.position, "normal": q.normal, "shape": p.body.shape_owner_get_shape_index(p.owner_id, 0), "rid": p.body.get_rid()}
	if FloraDefs.LIST[q.plant.k].t == "rock":
		var stone: Variant = G.flora._near.get(Flora.cell(q.plant.p), {}).get("body")
		var i: int = (stone.get_meta("ids") as Array).find(q.plant.id) if stone else -1
		return {"collider": stone, "position": q.position, "normal": q.normal, "shape": i, "rid": (stone as StaticBody3D).get_rid()} if i >= 0 else h
	return {"plant": q.plant, "position": q.position, "normal": q.normal, "back": h}


## Верх связки считаем ровным полом: между круглыми брёвнами ничего не заваливается набок.
func _flat_raft(h: Dictionary) -> void:
	var v := h.collider as Vehicle
	var q := v.piece_at(h.shape)
	var up := v.global_basis.y
	if q == null or not q.data.has("raft") or (h.normal as Vector3).dot(up) < 0.35:
		return
	var at := v.global_transform.affine_inverse() * (h.position as Vector3)
	at.y = q.data.get("top", 0.16)
	h.position = v.global_transform * at
	h.normal = up


## На плече или в охапке то, с чем никуда не пролезть и не заберёшься.
func _burdened() -> bool:
	var h := G.player.bag.hand()
	return not h.is_empty() and (h.id in ["boulder", "carcass"] or Hands.on_shoulder(h))


## Пустой рукой на любую ровную поверхность рядом можно сесть или лечь.
func _o_settle(id: String) -> void:
	var p := G.player
	if id != "" and not Items.get_def(id).has("food") or hit.is_empty() or p.in_water or not target is CollisionObject3D or target is LooseItem and (target as LooseItem).size().x < 1.2 or target is Creature or target is Person or target is Fire and (target as Fire).kind != "oven_big":
		return
	var at: Vector3 = hit.position
	var n: Vector3 = hit.normal
	var q := G.build.piece_at(hit.collider, hit.shape)
	if q and q.fix in ["cannon", "pump", "wellhead", "trough", "beehive", "anvil", "helm"]:
		return
	if q and q.fix in ["sit", "bed"]:
		at = q.xf * Vector3(0, (0.46 if q.item in ["chair", "bench"] else q.size.y) - q.size.y * 0.5, 0)
	elif n.y < 0.6 and not (q and _round_top(q)) and not target is LooseItem:
		return
	elif q and _round_top(q) or target is LooseItem:
		# На бревно садятся сверху, куда бы ни смотрел.
		at -= Vector3(n.x, 0.0, n.z) * 0.15
		var h := G.ray(at + Vector3(0, 0.6, 0), at - Vector3(0, 0.6, 0), G.SOLID | G.LAYER_LOOSE)
		if h.is_empty() or (h.normal as Vector3).y < 0.6:
			return
		at = h.position
	if G.flat(at - p.global_position).length() > 2.6 or at.y - p.global_position.y > 1.3:
		return
	if not list.any(func(o: Dictionary) -> bool: return o.n == Lang.t("Сесть")):
		list.append(act(Lang.t("Сесть"), "chair", "", 0.0, func() -> void: p.settle("sit", at)))
	var along := _bunk(q) if q and q.fix in ["bed", "sling"] else []
	if along.is_empty() and (q or target is LooseItem or target is Vehicle):
		# На бочонке и на столбе не вытянешься: лечь можно, где тело поместится целиком.
		along = _stretch(at)
		if along.is_empty():
			return
	list.append(act(Lang.t("Лечь"), "bedroll", "", 0.0, func() -> void:
		if along.is_empty():
			p.settle("lie", at)
		else:
			p.settle("lie", along[0], along[1])))


## На кровати и в гамаке ложатся вдоль: голова у того края, что ближе. [где голова, куда ноги].
func _bunk(q: Build.Piece) -> Array:
	var b := q.xf.basis.orthonormalized()
	var long := b.z if q.fix == "sling" or q.size.z >= q.size.x else b.x
	var half := (0.95 if q.fix == "sling" else maxf(q.size.x, q.size.z) * 0.5) - 0.28
	if (G.player.global_position - q.xf.origin).dot(long) < 0.0:
		long = -long
	var top := q.xf.origin + Vector3(0, -0.10 if q.fix == "sling" else q.size.y * 0.5, 0)
	return [top + long * half, atan2(long.x, long.z)]


## Как лечь, чтобы под всем телом была опора: [где голова, куда ноги]. Пусто - негде.
func _stretch(at: Vector3) -> Array:
	for turn: float in [0.0, PI * 0.5, -PI * 0.5, PI]:
		var a := G.player.yaw + turn
		var f := Vector3(-sin(a), 0, -cos(a))
		var ok := true
		for r: float in [0.45, 0.95, 1.45]:
			var h := G.ray(at + f * r + Vector3(0, 0.45, 0), at + f * r - Vector3(0, 0.25, 0), G.SOLID | G.LAYER_LOOSE)
			if h.is_empty() or absf((h.position as Vector3).y - at.y) > 0.22:
				ok = false
				break
		if ok:
			return [at, a]
	return []


static func _round_top(q: Build.Piece) -> bool:
	return q.fix == "" and absf(q.xf.basis.x.y) < 0.5 and maxf(q.size.y, q.size.z) < 0.6


## Еда из руки, когда ничего другого нельзя: под замком.
func snack() -> void:
	var h := G.player.bag.hand()
	if h.is_empty():
		return
	var was := list.duplicate()
	list.clear()
	_o_self(h, Items.get_def(h.id))
	was.append_array(list.filter(func(a: Dictionary) -> bool: return a.kind == "eat"))
	list.assign(was)


func _o_rest() -> void:
	var p := G.player
	# Сидя у костра едят, жарят и снимают с вертела, подбирают мелочь под рукой: вставать ради этого не надо.
	var h := p.bag.hand()
	var from := p.eye()
	hit = see(from, p.look())
	target = hit.get("collider")
	if target is Fire:
		_o_fire(target)
	elif target is LooseItem and Items.weight((target as LooseItem).st) < 12.0 and (target as LooseItem).size().x < 1.0:
		_o_loose(target)
	elif target is Stash.Pile:
		label = (target as SitePile).label()
		(target as Stash.Pile).options(self)
	else:
		target = null
	var near := list.duplicate()
	list.clear()
	var def := Items.get_def(hand_id())
	if not h.is_empty():
		_o_self(h, def)
	var mine := list.duplicate()
	list.clear()
	# Готовая еда в руке - на большую кнопку; сырое у огня сперва жарят. «Встать» всегда вторая-третья.
	for a: Dictionary in mine.duplicate():
		if a.kind == "eat" and not (def.has("heat") and not near.is_empty()):
			mine.erase(a)
			list.append(a)
			break
	if not near.is_empty():
		list.append(near.pop_front())
	list.append(act(Lang.t("Встать"), "@up", "", 0.0, p.stand_up))
	list.append_array(near)
	list.append_array(mine)
	if p.rest == "sit":
		label = label if label != "" else Lang.t("Отдыхаешь")
		list.append(act(Lang.t("Лечь"), "bedroll", "", 0.0, func() -> void: p.settle("lie", p.global_position)))
	else:
		label = label if label != "" else Lang.t("Лежишь")
		list.append(act(Lang.t("Сесть"), "chair", "", 0.0, func() -> void: p.settle("sit", p.global_position)))
	list.append(act(Lang.t("Поспать"), "bed", "", 0.0, func() -> void:
		var bed: Build.Piece = null
		for id in G.build.structure.near(p.global_position, 1.2):
			var q: Build.Piece = G.build.parts.get(id)
			if q and q.fix in ["bed", "sling"]:
				bed = q
		if p.deck:
			for q in p.deck.parts:
				if q.fix in ["bed", "sling"] and (p.deck.global_transform * q.xf.origin).distance_to(p.global_position) < 1.2:
					bed = p.deck._world(q)
		G.game.sleep(bed)))


## Снасти: за канат тянем, на рею шнуруем парус. С верёвкой в руке - натягиваем новый канат.
func _o_rig(from: Vector3, dir: Vector3, id: String) -> bool:
	var near: float = REACH if hit.is_empty() else (hit.position as Vector3).distance_to(from) + 0.12
	var c := Laps.open()
	var r := Rig.look_at_rig(from, dir, minf(near, REACH))
	Laps.shut(&"дела: взгляд: снасти", c)
	if id == "pulley" and Hoist.hang(self, from, r):
		return true
	if id == "rope":
		var spot := {}
		if not r.is_empty() and (r.p as Build.Piece).fix != "line":
			spot = Rig.grab(r.p, r.rig, r.at)
		elif r.is_empty() and not hit.is_empty():
			var q := G.build.piece_at(hit.collider, hit.shape)
			if q and not q.data.has("poly"):
				var v := q.v
				var host: Node3D = v if v else G.build
				# Держимся за саму деталь, а не за её копию в мировых координатах.
				var real: Build.Piece = v._real(q) if v else q
				spot = Rig.grab(real, v.rig if v else G.build.rig, host.global_transform.affine_inverse() * (hit.position as Vector3))
		if not spot.is_empty():
			if _knot.is_empty() or not is_instance_valid(_knot.rig):
				(_late if (spot.p as Build.Piece).fix != "" and r.is_empty() else list).append(act(Lang.t("Привязать канат"), "rope", "put", 0.5, func() -> void:
					_knot = spot
					G.say(Lang.t("Теперь наведись на другой конец: борт, палубу или рею"))))
			else:
				list.append(act(Lang.t("Натянуть сюда"), "rope", "put", 0.6, func() -> void:
					var bad := Rig.tie(_knot, spot)
					_knot = {}
					if bad != "":
						G.say(bad, "bad")
						return
					G.snd.at("place_wood2", from)))
				list.append(act(Lang.t("Отвязать"), "@free", "", 0.0, func() -> void: _knot = {}))
			label = _named(spot.p)
			if not r.is_empty():
				return true
			return not _knot.is_empty()
	elif not _knot.is_empty():
		_knot = {}
	if r.is_empty():
		return false
	(r.rig as Rig).options(self, r)
	return true


func _water_hit(from: Vector3, dir: Vector3) -> Vector3:
	if G.player.underwater:
		return Vector3.INF  # вода вокруг: под взглядом дно и то, что на нём лежит
	if dir.y > -0.05 and not G.player.in_water:
		return Vector3.INF
	var probe := from + dir * 2.0
	var l := G.world.water_level(probe.x, probe.z)
	if l < -900.0:
		return Vector3.INF
	if G.player.in_water and dir.y > -0.3:
		return Vector3.INF
	var t := (l - from.y) / minf(dir.y, -0.02)
	if t < 0.0:
		t = 0.5
	if t > 3.6:
		return Vector3.INF
	var p := from + dir * t
	if G.world.water_level(p.x, p.z) < -900.0:
		return Vector3.INF
	if not hit.is_empty() and (hit.position as Vector3).distance_to(from) < t - 0.05:
		return Vector3.INF
	# До воды взгляд дотягивается дальше, чем до вещей: палуба и борт за пределами руки всё равно её загораживают.
	if not G.player.in_water and not G.ray(from, p, G.LAYER_VEHICLE | G.LAYER_BUILD | G.LAYER_TERRAIN).is_empty():
		return Vector3.INF
	# Внутри корпуса моря нет, на каком бы судне или в какой шлюпке ни стоял.
	for n: Node in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v and not v.lost and not v.sunk and v.global_position.distance_to(p) < v._len * 0.5 + 3.0 and v.keeps_dry(p):
			return Vector3.INF
	return p


# --- свои дела: еда, лампа, лекарство


func _o_self(h: Dictionary, def: Dictionary) -> void:
	var p := G.player
	if def.is_empty():
		return
	if h.id == "brush":
		list.append(act(Lang.t("Развести краску"), "brush", "", 0.0, func() -> void: G.hud.open("paint")))
		if label == "":
			label = Lang.t("Кисть: краска %s, хватит на %d") % [Paint.name_of(Color(str(h.c))), int(h.get("x", 0))] if h.has("c") else Lang.t("Кисть без краски")
	if def.has("food") and (def.food.fill > 0.0 or def.food.water > 0.0):
		var a := act(Lang.t("Выпить") if def.food.fill < 3.0 and def.food.water > 5.0 else Lang.t("Съесть"), h.id, "eat", 1.3, eat)
		var sow: bool = not list.is_empty() and Lang.like(str(list[0].n), "Пос")
		if list.is_empty() or not sow and target is StaticBody3D and (target as CollisionObject3D).collision_layer == G.LAYER_TERRAIN:
			list.push_front(a)
		else:
			list.append(a)
	if def.has("heal") and not def.has("food"):
		list.push_front(act(Lang.t("Перевязать") if h.id == "bandage" else Lang.t("Выпить"), h.id, "eat", 1.6, func() -> void:
			p.health = minf(100.0, p.health + float(def.heal))
			if def.get("cure", false):
				p.ill = 0.0
			p.bag.use_hand()))
	if Lamps.has(h.id) and not str(def.part.mesh).begins_with("f_"):
		Lamps.in_hand(self, h)
	elif def.has("light") and def.has("burn") and not def.has("part"):
		if h.get("lit", false):
			list.append(Rank.small(act(Lang.t("Погасить"), h.id, "", 0.0, func() -> void:
				h.lit = false
				if h.id == "brand":
					p.bag.slots[p.bag.sel] = {"id": "stick", "n": 1}
					p.bag.touch()
				p.hands.redraw())))
		elif def.light.get("flame", false) == false or has_spark():
			list.append(act(Lang.t("Зажечь"), h.id, "strike", 0.6, func() -> void:
				h.lit = true
				G.snd.ui("ignite", -6.0)
				p.hands.redraw()))
	if h.id == "waterskin":
		if float(h.get("x", 0.0)) > 0.0:
			var a := act(Lang.t("Попить"), "waterskin", "eat", 0.8, func() -> void:
				h.x = float(h.x) - 1.0
				p.drink(24.0))
			if target is StaticBody3D and (target as CollisionObject3D).collision_layer & (G.LAYER_TERRAIN | G.LAYER_TREE):
				list.push_front(a)
			else:
				list.append(a)
			label = label if label != "" else Lang.t("Бурдюк: %d из 4") % int(h.x)
	if def.has("wear"):
		list.push_front(act(Lang.t("Надеть"), h.id, "", 0.0, func() -> void:
			var slot: String = def.wear.slot
			var old: Dictionary = p.bag.wear[slot]
			p.bag.wear[slot] = h.duplicate()
			p.bag.slots[p.bag.sel] = old
			G.snd.ui("equip")
			p.bag.touch()))


func has_spark() -> bool:
	var b := G.player.bag
	return b.count("flint") > 0 and (b.count("pyrite") > 0 or not b.tool_of("knife").is_empty())


func eat() -> void:
	var p := G.player
	var h := p.bag.hand()
	if h.is_empty() or not Items.get_def(h.id).has("food"):
		return
	_eaten(h)
	p.bag.use_hand()
	if Items.get_def(h.id).has("back"):
		p.bag.gain({"id": Items.get_def(h.id).back, "n": 1})


## Съедено одно такое: сытость, вода, тепло и что бывает от сырого.
func _eaten(h: Dictionary) -> void:
	var p := G.player
	var d := Items.get_def(h.id)
	var fr := Food.fresh(h)
	var k := lerpf(0.55, 1.0, clampf(fr * 2.0, 0.0, 1.0))
	p.food = clampf(p.food + float(d.food.fill) * k, 0.0, 100.0)
	p.thirst = clampf(p.thirst + float(d.food.water), 0.0, 100.0)
	p.health = minf(100.0, p.health + float(d.get("heal", 0.0)))
	p.energy = minf(p.top_energy(), p.energy + float(d.get("energy", 0.0)))
	if d.has("warm"):
		p.fed_warm = 240.0
		p.warmth = minf(100.0, p.warmth + float(d.warm))
	G.snd.ui("eat" if d.food.fill >= 3.0 else "drink", -4.0)
	if d.get("raw", false) and G.rng.randf() < 0.45 or fr < 0.12 and G.rng.randf() < 0.6:
		p.ill = 90.0
		G.say(Lang.t("Живот скрутило: еда была сырая или испорченная"), "bad")


# --- вода


func _o_water(p: Vector3) -> void:
	var pl := G.player
	var id := hand_id()
	var sea := G.water.is_sea(p)
	label = Lang.t("Морская вода") if sea else Lang.t("Пресная вода")
	match id:
		"bucket":
			list.append(act(Lang.t("Зачерпнуть"), "bucket_water", "scoop", 0.6, func() -> void:
				pl.bag.use_hand()
				pl.bag.gain({"id": "bucket_water", "n": 1, "sea": true} if sea else {"id": "bucket_water", "n": 1})
				G.snd.at("splash1", p, -6.0)))
		"bowl":
			if not sea:
				list.append(act(Lang.t("Зачерпнуть"), "water_bowl", "scoop", 0.6, func() -> void:
					pl.bag.use_hand()
					pl.bag.gain({"id": "water_bowl", "n": 1})
					G.snd.at("splash1", p, -8.0)))
		"waterskin":
			if not sea:
				list.append(act(Lang.t("Набрать"), "waterskin", "scoop", 0.8, func() -> void:
					pl.bag.hand().x = 4.0
					pl.bag.touch()
					G.snd.at("bubble", p, -4.0)))
	# Рука занята делом - напиться можно, но не вместо него: главной «Попить» бывает только с пустой рукой и с посудой.
	if not sea:
		var sip := act(Lang.t("Попить"), "@drop", "scoop", 0.7, func() -> void:
			pl.drink(18.0)
			var b := G.world.biome(p.x, p.z)
			if b == 10 and G.rng.randf() < 0.25:
				pl.ill = 60.0
				G.say(Lang.t("Болотная вода плохая: лучше вскипятить"), "bad"), true)
		list.append(sip if id in ["", "bucket", "bowl", "waterskin"] else Rank.small(sip))
	elif id != "waterskin":
		list.append(Rank.small(act(Lang.t("Попить"), "@drop", "scoop", 0.7, func() -> void:
			pl.thirst = maxf(0.0, pl.thirst - 6.0)
			G.say(Lang.t("Солёная! От неё только хуже"), "bad"))))
	if hand_kind() == "shovel":
		_dig_option(p, Vector3.UP, 0)


# --- растения и мелочь


func _o_pick(it: Dictionary) -> void:
	var d: Dictionary = FloraDefs.LIST[it.k]
	label = d.n
	if d.t == "berry" and not G.flora.has_berries(it):
		_o_plant(it)
		return
	if d.t == "bush":
		_o_plant(it)
		return
	if d.t == "tree":
		list.append(act(Lang.t("Сорвать"), d.fruit, "take", 0.5, func() -> void: G.flora.take_fruit(it)))
		return
	var n := Lang.t("Собрать")
	if d.n in [Lang.t("Палка"), Lang.t("Кремень"), Lang.t("Галька"), Lang.t("Ракушка")]:
		n = Lang.t("Поднять")
	list.append(act(n, "@hand", "take", 0.4, func() -> void:
		_grab(func() -> void: G.flora.gather(it))
		G.snd.ui("take", -6.0), true))


func _o_plant(it: Dictionary) -> void:
	var p := G.player
	if it.has("stump"):
		label = Lang.t("Пень")
		var kk := hand_kind()
		if kk in ["axe", "shovel", "pick"]:
			list.append(act(Lang.t("Корчевать"), hand_id(), "chop" if kk != "shovel" else "dig", 0.9, func() -> void:
				_tire(1.8)
				p.bag.wear_hand()
				G.snd.any("chop" if kk == "axe" else "dig", 3, it.p)
				Fx.burst((it.p as Vector3) + Vector3(0, 0.4, 0), Color("a9794a"), 8, 1.8)
				_grub[it.stump] = float(_grub.get(it.stump, 0.0)) + 0.22 * maxf(0.5, float(hand_tool().get("power", 1.0)))
				if float(_grub[it.stump]) >= 1.0:
					_grub.erase(it.stump)
					G.flora.grub(it.stump)
					p.bag.gain({"id": "firewood", "n": 3}, it.p)
					G.snd.at("crack", it.p, -4.0), true))
			bar = _grub.get(it.stump, 0.0)
		return
	var d: Dictionary = FloraDefs.LIST[it.k]
	var k := hand_kind()
	var t := hand_tool()
	label = d.n
	if _torch() and d.t in ["tree", "bush", "berry"]:
		list.append(Rank.small(act(Lang.t("Поджечь"), hand_id(), "put", 0.9, func() -> void: G.fires.ignite_plant(it))))
	match str(d.t):
		"tree":
			if k == "axe" or k == "saw":
				list.append(act(Lang.t("Рубить") if k == "axe" else Lang.t("Пилить"), hand_id(), "chop" if k == "axe" else "saw", 0.82 if k == "axe" else 0.9, func() -> void: _chop(it, float(t.power) * (1.0 if k == "axe" else 0.8)), true))
			if G.flora.has_fruit(it):
				list.append(act(Lang.t("Сорвать"), d.fruit, "take", 0.5, func() -> void: G.flora.take_fruit(it)))
			elif Scrap.FORCE.has(k) and not k in ["axe", "saw"]:
				list.append(act(Lang.t("Рубить") if k == "pick" else Lang.t("Бить"), hand_id(), "chop" if k == "pick" else "strike", 0.85, func() -> void: _chop(it, maxf(0.22, float(t.get("power", 0.6)) * Scrap.force(k, true)), Scrap.wear(k, true)), true))
			if float(d.branch) > 0 and G.flora.gone.get("s" + str(it.id), -9) < G.sky.day() - 1:
				list.append(act(Lang.t("Отломить ветку"), "stick", "take", 0.8, func() -> void:
					G.flora.gone["s" + str(it.id)] = G.sky.day()
					G.snd.at("crack", it.p + Vector3(0, 1.5, 0), -6.0, 0.4)
					p.bag.gain({"id": "stick", "n": 1 + G.rng.randi() % 2}, it.p + Vector3(0, 1.2, 0))
					if float(d.resin) > 0.0 and G.rng.randf() < 0.5:
						p.bag.gain({"id": "resin", "n": 1})))
			if float(d.branch) > 0:
				_o_bough(it, d)
			if k == "knife":
				list.append(act(Lang.t("Снять кору"), "bark", "take", 0.9, func() -> void:
					p.bag.gain({"id": "bark", "n": 1})
					if float(d.resin) > 0.0 and G.rng.randf() < 0.6:
						p.bag.gain({"id": "resin", "n": 1})
					G.flora.gone["s" + str(it.id)] = G.sky.day()))
			if list.is_empty():
				label = d.n + Lang.t(": нужен топор")
		"rock":
			if k == "pick" or k == "hammer":
				list.append(act(Lang.t("Колоть"), hand_id(), "chop", 0.85, func() -> void: _split_rock(it, float(t.power) * (1.0 if k == "pick" else 0.45)), true))
			elif k in ["axe", "hoe", "shovel"]:
				list.append(act(Lang.t("Колоть"), hand_id(), "strike", 0.9, func() -> void:
					p.bag.wear_hand()
					_split_rock(it, float(t.power) * 0.5 * Scrap.force(k, false)), true))
			elif k == "rock" or hand_id() in ["stone", "flint"]:
				list.append(act(Lang.t("Отбить осколок"), "flint", "strike", 0.8, func() -> void:
					G.snd.any("pick", 3, it.p, -6.0)
					Fx.burst(hit.position, Color("9a9a98"), 5, 1.6)
					if G.rng.randf() < 0.34:
						p.bag.gain({"id": "flint", "n": 1}, hit.position)
					elif G.rng.randf() < 0.12:
						p.bag.gain({"id": "pyrite", "n": 1}, hit.position), true))
			else:
				label = d.n + Lang.t(": нужна кирка или другой валун")
			if d.m == "rock" and it.s < 1.05:
				list.append(act(Lang.t("Поднять"), "boulder", "take", 0.9, func() -> void: _lift(func() -> void: G.flora.remove(it, 0))))
				if k == "" and hand_id() not in ["stone", "flint"]:
					label = d.n
		"bush", "berry":
			if G.flora.has_berries(it):
				list.append(act(Lang.t("Собрать"), "berries", "take", 0.6, func() -> void: G.flora.gather(it)))
			if d.has("give") and d.t == "bush":
				var cactus: bool = d.m == "cactus"
				list.append(act(Lang.t("Срубить") if k in ["axe", "knife", "sickle"] else Lang.t("Обломать"), "stick" if not cactus else "fiber", "take" if k == "" else "chop", 0.7, func() -> void:
					if cactus and k not in ["axe", "knife", "sickle"]:
						p.hurt(6.0, Lang.t("искололся о кактус"))
					G.snd.at("step_leaves", it.p, -1.0)
					Fx.burst(it.p + Vector3(0, 0.6, 0), Color("7f9a4c"), 10, 1.8)
					G.flora.gather(it)))
			elif d.t == "berry" and k in ["axe", "sickle"]:
				list.append(act(Lang.t("Срубить"), hand_id(), "chop", 0.7, func() -> void:
					p.bag.gain({"id": "stick", "n": 1})
					G.flora.remove(it, 9)))


## Ветки с листвой и лапник: с дерева за день можно нарвать несколько.
func _o_bough(it: Dictionary, d: Dictionary) -> void:
	var fir: bool = d.m in ["fir", "pine"]
	if not fir and G.sky.season() == 3:
		return
	var key := "b" + str(it.id)
	var day: int = G.sky.day()
	var was := int(G.flora.gone.get(key, -1))
	var n := was % 10 if was >= 0 and was / 10 == day else 0
	if n >= 6:
		return
	list.append(act(Lang.t("Нарвать лапника") if fir else Lang.t("Нарвать веток"), "bough_fir" if fir else "bough", "take", 0.7, func() -> void:
		G.flora.gone[key] = day * 10 + n + 1
		G.snd.at("crack", it.p + Vector3(0, 1.5, 0), -9.0, 0.4)
		G.snd.at("step_leaves", it.p, -1.0)
		Fx.burst(it.p + Vector3(0, 1.6, 0), Color("4f8a5a") if fir else Color("86a63c"), 9, 1.6, 0.05)
		G.player.bag.gain({"id": "bough_fir" if fir else "bough", "n": 2}, it.p + Vector3(0, 1.2, 0)), true))


func _chop(it: Dictionary, power: float, wear := 1.0) -> void:
	var p := G.player
	_tire(1.6)
	p.bag.wear_hand(wear)
	var left := G.flora.chop(it, p.global_position, power)
	var at: Vector3 = it.p + Vector3(0, 1.0, 0) + (p.global_position - it.p).normalized() * 0.3
	G.snd.any("chop", 3, at, 0.0)
	Fx.burst(at, Color("e3b878"), 9, 2.4, 0.045)
	bar = clampf((1.0 - left) / 0.40, 0.0, 1.0)
	G.hud.tips.did("chop")


func _split_rock(it: Dictionary, power: float) -> void:
	_tire(1.8)
	G.player.bag.wear_hand()
	bar = 1.0 - G.flora.crack(it, power, hit.position)


# --- валун в руках


## Небольшой валун можно поднять обеими руками: унести, поставить, бросить, расколоть им другой.
func _lift(what: Callable, st := {}) -> void:
	var b := G.player.bag
	if b.weight() + Items.weight({"id": "boulder", "n": 1}) > Bag.LIMIT:
		G.say(Lang.t("Слишком тяжело: выложи что-нибудь"), "bad")
		return
	if not b.hand().is_empty():
		var empty := -1
		for i in Bag.BELT:
			if b.slots[i].is_empty():
				empty = i
				break
		if empty < 0:
			# Пояс полон: вещь из руки сама уходит в карман.
			for i in range(Bag.BELT, Bag.SIZE):
				if b.slots[i].is_empty():
					b.slots[i] = b.hand()
					b.slots[b.sel] = {}
					empty = b.sel
					break
		if empty < 0:
			G.say(Lang.t("Освободи ячейку в рюкзаке: валун несут в руках"), "bad")
			return
		b.sel = empty
	what.call()
	b.slots[b.sel] = _stone_of(st)
	b.touch()
	_tire(4.0)
	G.snd.ui("take", -2.0)
	G.game.learn_item("boulder")


## Глыба без следов ударов, но со своей рудой и размером.
static func _stone_of(st: Dictionary) -> Dictionary:
	var out := {"id": "boulder", "n": 1}
	for k: String in ["ore", "s"]:
		if st.has(k):
			out[k] = st[k]
	return out


func _o_boulder() -> void:
	var p := G.player
	label = Lang.t("Кусок в руках: ") + Lang.low(Items.title(p.bag.hand().ore)) if p.bag.hand().has("ore") else Lang.t("Валун в руках")
	var goal := Callable()
	var at: Vector3 = hit.get("position", p.eye())
	if not hit.is_empty():
		var c: Object = hit.collider
		target = c
		if c is LooseItem and Items.get_def((c as LooseItem).st.id).get("heavy", false):
			label = Lang.t("Валун")
			goal = func() -> void: (c as LooseItem).crack(1.3, at)
		elif c is CollisionObject3D and (c as CollisionObject3D).collision_layer & G.LAYER_TREE:
			var it := G.flora.by_body(c, hit.shape)
			if not it.is_empty() and FloraDefs.LIST[it.k].t == "rock":
				label = FloraDefs.LIST[it.k].n
				goal = func() -> void: bar = 1.0 - G.flora.crack(it, 1.5, at)
	if goal.is_valid():
		list.append(act(Lang.t("Расколоть"), "boulder", "smash", 1.0, func() -> void:
			_tire(3.2)
			p.shake(0.25)
			goal.call()
			# Свой валун тоже бьётся.
			var h := p.bag.hand()
			if h.get("id", "") == "boulder":
				h.k = float(h.get("k", 0.0)) + G.rng.randf_range(0.05, 0.14)
				if h.k >= 1.0:
					p.bag.use_hand()
					G.flora.rubble(at, {h.ore: Ores.worth(0.5)} if h.has("ore") else {"stone": 3})
					G.say(Lang.t("Твой валун тоже раскололся")), true))
	list.append(act(Lang.t("Бросить"), "boulder", "throw", 0.9, func() -> void: _hurl(7.5)))
	list.append(act(Lang.t("Положить"), "@down", "put", 0.6, func() -> void: _hurl(0.0)))


func _hurl(v: float) -> void:
	var p := G.player
	var h := p.bag.hand()
	if h.get("id", "") != "boulder":
		return
	p.bag.use_hand()
	var dir := p.look()
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	var at := p.eye() + (dir * 0.75 if v > 0.0 else flat * 0.95 + Vector3(0, -0.75, 0))
	var wall := G.ray(p.eye(), at + dir * 0.3, G.SOLID)
	if not wall.is_empty():
		at = (wall.position as Vector3) + (wall.normal as Vector3) * 0.4
	var b := G.loose.spawn(_stone_of(h), Transform3D(Basis(Vector3.UP, p.yaw), at), dir * v + Vector3(0, v * 0.22, 0) + p.velocity * 0.6)
	b.notch.w = float(h.get("k", 0.0)) * 4.0
	if v > 0.0:
		_tire(4.0)
		b.angular_velocity = flat.cross(Vector3.UP) * -3.0
		G.snd.at("swing", at, -4.0)


# --- вещи на земле


func _o_loose(b: LooseItem) -> void:
	var p := G.player
	var st := b.st
	var d := Items.get_def(st.id)
	var lift := Hoist.holding(b)
	if not lift.is_empty():
		(lift.c as Hoist).options(self, lift.p)
		return
	var n := int(st.get("n", 1))
	label = Items.title(st.id) + (" ×%d" % n if n > 1 else "")
	if d.has("food"):
		label += ", " + Food.note(st)
	var k := hand_kind()
	if d.get("heavy", false):
		if st.has("ore"):
			label = Lang.t("Крупный кусок: %s") % Lang.low(Items.title(st.ore))
		if k in ["pick", "hammer"]:
			list.append(act(Lang.t("Колоть"), hand_id(), "chop", 0.85, func() -> void:
				_tire(1.8)
				p.bag.wear_hand()
				b.wake()
				b.crack(float(hand_tool().power) * (0.9 if k == "pick" else 0.4), hit.position), true))
		if b.big() > 1.3:
			label = Lang.t("Глыба: расколи киркой")
			return
		list.append(act(Lang.t("Поднять"), "boulder", "take", 0.8, func() -> void: _lift(b.queue_free, b.st)))
		return
	if st.id == "lograft":
		_o_raft(b)
		return
	if Cargo.is_cargo(st.id):
		Cargo.options(self, b)
	if st.id == "waterbutt":
		Stock.acts(self, st, b.global_position, func() -> void:
			if is_instance_valid(b):
				b.look_again())
	if hand_id() == "rope" and b.st.id != "rope" and (Cargo.weight(b.st) > 5.0 or b.size().length() > 0.7) and not Cargo.floor_of(b).is_empty():
		list.append(act(Lang.t("Закрепить верёвкой"), "rope", "put", 0.8, func() -> void: Cargo.lash(b)))
	if Cargo.is_cargo(st.id):
		return
	if st.id == "hatchnet":
		if Cargo.weight(b.st) > 12.0:
			label += Lang.t(": поднимай краном")
	if _torch() and Fires.burns(st.id):
		list.append(Rank.small(act(Lang.t("Поджечь"), hand_id(), "put", 0.7, func() -> void: G.fires.ignite_loose(b))))
	if hand_id() == "rope" and Heap.kind_of(st.id) == "wood":
		var near := Rafting.near(b)
		if near.size() > 1:
			list.push_front(act(Lang.t("Связать брёвна: %d") % near.size(), "rope", "put", 1.0, func() -> void:
				if is_instance_valid(b) and p.bag.take("rope", 1):
					Rafting.tie(b)
					G.hud.tips.did("raft")))
	_o_heap(b)
	var long: bool = not d.get("shape", false) and d.has("part") and d.part.stuff == "wood" and not d.part.get("real", false) and b.size().x > 0.7 and d.part.size.y > 0.15
	if long:
		label += Lang.t(" %s м") % G.fmt(b.size().x)
		var take := act(Lang.t("Взвалить"), "@hand", "take", 0.6, func() -> void:
			b.st.erase("tips")
			if is_instance_valid(b) and not b.is_queued_for_deletion() and shoulder(b.st):
				b.queue_free())
		if k == "axe" or k == "saw":
			list.append(act(Lang.t("Перерубить") if k == "axe" else Lang.t("Распилить"), hand_id(), "chop" if k == "axe" else "saw", 0.8, func() -> void: _notch(b, float(hand_tool().power) * (0.24 if k == "axe" else 0.34)), true))
		var tip := b.tip_at(hit.get("position", b.global_position)) if k in ["axe", "saw", "knife"] else -1
		if tip >= 0:
			list.push_front(act(Lang.t("Подровнять торец"), hand_id(), "chop" if k == "axe" else "stab", 0.7, func() -> void: _dress(b, tip), true))
		if st.id == "log" and k in ["axe", "knife"]:
			list.append(act(Lang.t("Ошкурить"), "log_clean", "stab" if k == "knife" else "chop", 0.9, func() -> void: _peel(b), true))
		if hand_id() == "wedge" or k == "hammer" and p.bag.count("wedge") >= 2:
			list.push_front(act(Lang.t("Расколоть"), "plank", "strike", 0.9, func() -> void: _split(b), true))
		if st.id in ["log", "log_clean"] and k == "axe":
			list.append(act(Lang.t("Обтесать"), "beam", "chop", 0.9, func() -> void: _hew(b), true))
		list.append(take)
		var left := b.hacked(hit.get("position", b.global_position))
		if left > 0.0:
			bar = 1.0 - left
		return
	if st.id in ["keel", "rib"] and Scrap.FORCE.has(k):
		list.append(act(Lang.t("Разбить на доски"), hand_id(), "chop" if k == "axe" else "strike", 0.8, func() -> void:
			if _work(b, 0.34 * float(hand_tool().power) * maxf(0.6, Scrap.force(k, true)), "chop1" if k == "axe" else "nail", Color("e3b878")):
				_scrap(b.st, b.global_transform)
				b.queue_free(), true))
	elif Scrap.FORCE.has(k):
		var parts := Scrap.of(st)
		var soft := Scrap.woody(st)
		if not parts.is_empty():
			list.append(act(Lang.t("Разбить на части"), hand_id(), "chop" if k == "axe" else "strike", 0.8, func() -> void:
				p.bag.wear_hand(Scrap.wear(k, soft) - 1.0)
				if _work(b, 0.5 * float(hand_tool().power) * Scrap.force(k, soft), "chop1" if soft else "pick1", Color("e3b878") if soft else Color("b0a79a")):
					Scrap.spread(parts, b.global_transform, b.size())
					b.queue_free(), true))
	if st.id == "keel":
		label += Lang.t(", %s м") % G.fmt(b.size().x)
	elif st.id == "rib":
		label += Lang.t(": ширина %s, высота %s м") % [G.fmt(b.size().z), G.fmt(b.size().y)]
	elif st.id == "trestle":
		label += Lang.t(", высота %s м") % G.fmt(b.size().y)
	list.append(act(Lang.t("Поднять"), "@hand", "take", 0.35, func() -> void: _take(b), true))
	if G.loose.same_near(b, 2.6).size() > 1:
		list.append(act(Lang.t("Собрать все"), "@bag", "take", 0.6, func() -> void:
			_grab(func() -> void:
				for q in G.loose.same_near(b, 2.6):
					if p.bag.room_for(q.st) >= int(q.st.get("n", 1)):
						p.bag.gain(q.st, q.global_position)
						q.queue_free())
			G.snd.ui("take")))


## Из этой кучи уже можно что-то сделать.
var _grub: Dictionary = {}


func _o_heap(b: LooseItem) -> void:
	if Heap.kind_of(b.st.id) != "":
		_o_heap_at(b, b.st.id, b.global_position)


func _o_heap_at(b: Object, kind: String, at: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if _heap.get("b") != b or now > int(_heap.t):
		_heap = {"b": b, "t": now + 600, "o": Heap.options_at(kind, at)}
	var o: Array = _heap.o
	if o.is_empty():
		return
	if o.size() == 1 or hand_id() == "" and Heap.kind_of(kind) == "wood":
		for q: Dictionary in o:
			_heap_more.append(act(q.n, q.st.id, "take", 0.5, func() -> void: _make(q)))
	else:
		_heap_more.append(act(Lang.t("Сделать из кучи"), "hammer_stone", "", 0.0, func() -> void: G.hud.open("heap", o)))


func _make(o: Dictionary) -> void:
	_heap = {}
	Heap.build(o)


var _lent: Array = []  # [что переложено в левую руку, из какой петли]


## Ноши больше нет - инструмент снова в рабочей руке. Занял петлю или левую руку чем-то другим - пусть лежит, где лежит.
func _give_back() -> void:
	var b := G.player.bag
	if b.left.get("id", "") != _lent[0]:
		_lent = []
	elif b.slots[_lent[1]].is_empty() and not G.player.hands.busy:
		b.slots[_lent[1]] = b.left
		b.left = {}
		_lent = []
		b.touch()
	elif not Hands.on_shoulder(b.slots[_lent[1]]) and not b.slots[_lent[1]].is_empty():
		_lent = []


## Взвалить на плечо: длинное бревно, киль, туша. Несут в руках, поэтому нужна ячейка на поясе.
func shoulder(st: Dictionary) -> bool:
	var b := G.player.bag
	if b.weight() + Items.weight(st) > Bag.LIMIT:
		G.say(Lang.t("Слишком тяжело: выложи что-нибудь"), "bad")
		return false
	Ration.claim(st)
	var at := -1
	# Топор из рабочей руки не прячется, а перекладывается в левую: ношу держит рабочая. Положил ношу - топор вернулся.
	var h := b.hand()
	if not h.is_empty() and b.left.is_empty() and int(h.get("n", 1)) == 1 and (Items.get_def(h.id).has("tool") or Items.get_def(h.id).has("light")):
		b.left = h
		b.slots[b.sel] = {}
		_lent = [h.id, b.sel]
	if b.hand().is_empty():
		at = b.sel
	else:
		for i in Bag.BELT:
			if b.slots[i].is_empty():
				at = i
				break
	if at < 0:
		for i in range(Bag.BELT, Bag.SIZE):
			if b.slots[i].is_empty():
				# Пояс полон: то, что в руках, уходит в рюкзак.
				b.slots[i] = b.slots[b.sel]
				b.slots[b.sel] = {}
				at = b.sel
				break
	if at < 0:
		G.say(Lang.t("Рюкзак полон"), "bad")
		return false
	b.sel = at
	b.slots[at] = st.duplicate()
	b.touch()
	_tire(3.0)
	G.snd.ui("take", -4.0)
	G.game.learn_item(st.id)
	return true


func _take(b: LooseItem) -> void:
	if not is_instance_valid(b) or b.is_queued_for_deletion():
		return
	var p := G.player
	if p.bag.weight() + Items.weight(b.st) > Bag.LIMIT:
		G.say(Lang.t("Слишком тяжело: выложи что-нибудь"), "bad")
		return
	if p.bag.room_for(b.st) <= 0:
		G.say(Lang.t("Рюкзак полон"), "bad")
		return
	b.queue_free()
	b.st.erase("tips")
	_grab(func() -> void: p.bag.gain(b.st, b.global_position))
	G.snd.ui("take", -4.0)


## Подобранное сразу в руке: то, что в ней было, уходит на свободную петлю или в карман.
func _grab(take: Callable) -> void:
	var b := G.player.bag
	var was := b.slots.map(func(q: Dictionary) -> String: return "%s %d" % [q.get("id", ""), int(q.get("n", 0))])
	take.call()
	for fresh: bool in [true, false]:
		for i in Bag.SIZE:
			var q := b.slots[i]
			if not q.is_empty() and was[i] != "%s %d" % [q.id, int(q.get("n", 1))] and (was[i] == " 0") == fresh:
				b.draw_out(i)
				turn = 0.0
				tilt = 0
				pose = 0
				return


## Связка брёвен: тянуть за собой по воде, развязать.
func _o_raft(b: LooseItem) -> void:
	label = Lang.t("Связка: %d %s") % [(b.st.logs as Array).size(), G.plural((b.st.logs as Array).size(), Lang.t("бревно"), Lang.t("бревна"), Lang.t("брёвен"))]
	if b.towed:
		label += Lang.t(", на буксире")
	else:
		list.append(act(Lang.t("Тянуть за собой"), "rope", "take", 0.5, b.tow))
	if b._wet:
		list.push_front(act(Lang.t("Залезть на брёвна"), "paddle", "", 0.0, func() -> void:
			Rafting.board(b)
			if G.player.bag.count("paddle") == 0:
				G.say(Lang.t("Без весла только сидеть: сделай его или толкайся палкой"))))
	# Обустраивать можно и на берегу, и с берега, пока связка болтается на воде: шалаш, очаг, мачта, припасы.
	var fit := act(Lang.t("Сделать плотом"), "log", "put", 0.5, func() -> void: Rafting.board(b, false))
	var d := Items.get_def(hand_id())
	if hand_id() != "rope" and (d.has("part") or d.has("fire")):
		list.push_front(fit)
	else:
		list.append(fit)
	list.append(Rank.small(act(Lang.t("Развязать"), "@hand", "take", 0.8, func() -> void: Rafting.untie(b))))


func _notch(b: LooseItem, k: float) -> void:
	_tire(1.4)
	G.player.bag.wear_hand()
	b.wake()
	var at: Vector3 = hit.get("position", b.global_position)
	if hand_kind() == "saw":
		G.snd.at("saw", at, -3.0)
	else:
		G.snd.any("chop", 3, at)
	Fx.burst(at, Color("e3b878"), 8, 2.0)
	b.hew(at, hand_kind() == "saw", k)
	if b.notch.k >= 1.0:
		G.snd.at("crack", at, -4.0)
		b.split(at)


func _dress(b: LooseItem, end: int) -> void:
	_tire(0.9)
	G.player.bag.wear_hand()
	var at: Vector3 = hit.get("position", b.global_position)
	G.snd.any("chop", 3, at, -3.0)
	Fx.burst(at, Color("e3b878"), 8, 1.8)
	if b.dress(end, 0.34 * maxf(0.7, float(hand_tool().power))):
		G.hud.tips.did("cut")


func _work(b: LooseItem, k: float, snd: String, c: Color) -> bool:
	_tire(1.4)
	G.player.bag.wear_hand()
	b.notch.w = float(b.notch.get("w", 0.0)) + k
	var at: Vector3 = hit.get("position", b.global_position)
	G.snd.at(snd, at, -2.0)
	Fx.burst(at, c, 8, 1.8)
	return b.notch.w >= 1.0


func _swap(b: LooseItem, id: String) -> void:
	var s := {"id": id, "n": 1, "l": b.size().x}
	if absf(b.size().x - float(Items.get_def(id).part.size.x)) < 0.04:
		s.erase("l")
	G.loose.spawn(s, b.global_transform, Vector3.UP * 0.4)
	b.queue_free()


func _peel(b: LooseItem) -> void:
	if _work(b, 0.26 / maxf(0.5, b.size().x / 4.0), "chop2", Color("8a6a4c")):
		_swap(b, "log_clean")
		G.loose.drop({"id": "bark", "n": 2}, b.global_position + Vector3(0, 0.4, 0))


func _hew(b: LooseItem) -> void:
	if _work(b, 0.17 * float(hand_tool().power) / maxf(0.5, b.size().x / 4.0), "chop1", Color("e3b878")):
		_swap(b, "beam")
		G.loose.drop({"id": "firewood", "n": 2}, b.global_position + Vector3(0, 0.4, 0))


func _split(b: LooseItem) -> void:
	var p := G.player
	if p.bag.count("wedge") < 2:
		G.say(Lang.t("Нужно два клина"), "bad")
		return
	if p.bag.tool_of("hammer").is_empty() and p.bag.count("stone") == 0:
		G.say(Lang.t("Клинья нечем забивать: нужен молоток или камень"), "bad")
		return
	if _work(b, 0.25, "nail", Color("e3b878")):
		p.bag.take("wedge", 2)
		var n := maxi(1, int(6.0 * b.size().x / 4.0))
		G.snd.at("crack", b.global_position)
		for i in n:
			G.loose.spawn({"id": "plank", "n": 1}, b.global_transform.translated(Vector3(0, 0.1 + i * 0.07, 0)) * Transform3D(Basis.IDENTITY, Vector3((i % 2) * 1.6 - 0.8 if b.size().x > 3.0 else 0.0, 0, 0)), Vector3(G.rng.randf_range(-0.5, 0.5), 0.6, G.rng.randf_range(-0.5, 0.5)))
		b.queue_free()


# --- земля


func _o_ground(at: Vector3, n: Vector3) -> void:
	var p := G.player
	var id := hand_id()
	var d := Items.get_def(id)
	var k := hand_kind()
	var m := G.world.material(at - n * 0.18)
	label = MAT_NAME[clampi(m, 0, 22)]
	# На дороге и на гряде дёрн снят: травы там не нарвать, и называются они иначе.
	var bald := m == 1 and G.world.road(at.x, at.z) > 0.4 and absf(G.world.height(at.x, at.z) - at.y) < 0.5
	if bald:
		label = Lang.t("Грядка") if Acres.tilled(G.folk.at(at, 200.0), at) else Lang.t("Утоптанная земля")
	G.folk.graves.options(self, at)
	G.treasure.options(self, at)
	var crop := Sight.crop(at, 0.55)
	if crop != "":
		_o_crop(crop, at)
	if d.has("plant") and m == 18:
		list.append(act(Lang.t("Посеять"), id, "put", 0.5, func() -> void:
			if G.flora.sow(d.plant, at):
				p.bag.use_hand()
				G.snd.at("step_dirt1", at, -8.0)
				G.hud.tips.did("sow"), true))
	elif d.has("plant"):
		label += Lang.t(". Сеют во вспаханную мотыгой землю")
	if d.has("tree") and m in [1, 2, 18]:
		list.append(act(Lang.t("Посадить дерево"), id, "put", 0.6, func() -> void:
			G.flora.plant_tree(d.tree, at)
			p.bag.use_hand()
			G.snd.at("step_dirt1", at, -6.0)))
		if p.bag.count(id) >= 4:
			list.append(act(Lang.t("Посадить рощу"), id, "put", 1.6, func() -> void:
				var done := 0
				for i in 9:
					var q := at + Vector3((i % 3 - 1) * 4.2 + G.rng.randf_range(-0.7, 0.7), 0, (i / 3 - 1) * 4.2 + G.rng.randf_range(-0.7, 0.7))
					q.y = G.world.top(q.x, q.z)
					if p.bag.count(id) > 0 and absf(q.y - at.y) < 3.0 and Rafting.vacant(q, 2.8):
						G.flora.plant_tree(d.tree, q)
						p.bag.take(id, 1)
						done += 1
				G.snd.at("step_dirt1", at, -4.0)
				_tire(3.0)
				G.say(Lang.t("Посажено деревьев: %d. Вырастут за четыре дня") % done, "ok")))
	if k == "hoe":
		if BuiltoWorld.material_hardness(m) < 0.2 and n.y > 0.7:
			list.append(act(Lang.t("Вспахать"), id, "chop", 0.8, func() -> void:
				_tire(1.4)
				p.bag.wear_hand()
				G.terrain.paint(at, 0.75, 18)
				G.snd.any("dig", 3, at)
				Fx.burst(at, Color("6b4a31"), 9, 1.7, 0.05)
				if m == 1 and G.rng.randf() < 0.45:
					p.bag.gain({"id": ["seed_wheat", "seed_cabbage", "carrot", "potato", "seed_rice", "seed_melon", "seed_tea"][_seed_for(at)], "n": 1}, at), true))
	if id == "bucket_water":
		list.append(act(Lang.t("Вылить"), id, "scoop", 0.6, func() -> void: _spill(at)))
	if d.has("pour"):
		var one: float = 0.12
		list.append(act(Lang.t("Насыпать"), id, "put", 0.42, func() -> void:
			G.terrain.pour(at + n * 0.1, one, d.pour)
			G.snd.any("pour", 2, at, -4.0)
			Fx.burst(at + Vector3(0, 0.3, 0), BuiltoWorld.material_color(d.pour), 10, 1.2, 0.06, 0.0, Vector3.DOWN)
			p.bag.use_hand(), true))
	if id in ["firewood", "coal", "charcoal"] and n.y > 0.6:
		list.append(act(Lang.t("Сложить костёр"), "f_fire", "put", 0.5, func() -> void: _new_fire(at, "pile")))
	if k in ["shovel", "pick"] or id == "" or k == "hammer":
		_dig_option(at, n, m)
	if m == 1 and not bald and G.sky.snow_cover < 0.5 and n.y > 0.5 and (k in ["sickle", "knife"] or id == ""):
		var q: int = {"sickle": 3, "knife": 2}.get(k, 1)
		var a := act(Lang.t("Нарвать травы") if k == "" else Lang.t("Косить"), "fiber", "take" if k == "" else "stab", 0.6, func() -> void:
			_tire(0.5)
			p.bag.wear_hand(0.5)
			p.bag.gain({"id": "fiber", "n": q}, at)
			G.snd.any("step_grass", 2, at, -4.0)
			Fx.burst(at, Color("7f9a4c"), 6, 1.3, 0.04)
			if G.rng.randf() < 0.05:
				p.bag.gain({"id": ["seed_wheat", "flax", "seed_cabbage"][randi() % 3], "n": 1}, at), true)
		list.push_front(a)
	if m == 7 and id == "":
		pass


func _seed_for(at: Vector3) -> int:
	var b := G.world.biome(at.x, at.z)
	match b:
		8, 10:
			return [4, 6, 5][randi() % 3]
		6, 7:
			return [5, 0][randi() % 2]
	return [0, 1, 2, 3][randi() % 4]


func _spill(at: Vector3) -> void:
	var p := G.player
	p.bag.use_hand()
	p.bag.gain({"id": "bucket", "n": 1})
	G.snd.at("splash1", at, -5.0)
	Fx.burst(at + Vector3(0, 0.4, 0), Color("9fc4d4"), 16, 1.8)
	if G.fires.douse(at, 1.8):
		return
	var n := G.flora.water_crops(at, 1.9, 0.6)
	if n > 0:
		G.say(Lang.t("Полито: %d %s") % [n, G.plural(n, Lang.t("грядка"), Lang.t("грядки"), Lang.t("грядок"))], "ok")


func _dig_option(at: Vector3, n: Vector3, m: int) -> void:
	var k := hand_kind()
	var hard := BuiltoWorld.material_hardness(m)
	if Ores.is_ore(m) or hard > 0.3:  # кусок у края жилы торчит уже из камня
		var q := Ores.aimed(G.world, at)
		if not q.is_empty():
			label = Lang.t("%s в породе%s") % [Ores.KIND[q.m][3], Lang.t(", крупный кусок") if float(q.s) > 0.35 else ""]
			if k == "pick" and hand_tool().hard >= hard:
				list.append(act(Lang.t("Выбить"), hand_id(), "chop", clampf(0.55 + hard * 0.9 / float(hand_tool().power), 0.5, 1.1), func() -> void: _pry(q, at, n), true))
	var can: float = {"shovel": 0.30, "pick": 0.0, "hammer": 0.2}.get(k, 0.2)  # глину и утоптанную землю руки тоже берут, только долго
	if k == "pick":
		can = hand_tool().hard
	if hard > can:
		if hard > 1.0:
			label += Lang.t(": глубже не пройти")
		elif k == "pick":
			label += Lang.t(": кирка слишком мягкая")
		else:
			label += Lang.t(": нужна ") + (Lang.t("кирка") if hard > 0.3 else Lang.t("лопата"))
		return
	var pw: float = hand_tool().get("power", 0.6)
	var t := 0.72
	if k == "":
		t = 0.62 if hard < 0.12 else 1.15
	elif k == "pick":
		t = clampf(0.55 + hard * 0.9 / pw, 0.5, 1.1)
	elif k == "shovel":
		t = 0.80 / pow(pw, 0.25)
	var a := act(Lang.t("Копать") if k != "pick" or hard < 0.3 else Lang.t("Долбить"), hand_id() if k != "" else "@hand", {"pick": "chop", "": "scoop"}.get(k, "dig"), t, func() -> void: _dig(at, n, can, pw), true)
	list.append(Rank.low(a) if k == "hammer" else a)  # молотком землю роют, только если нечем больше


## Выбить кусок руды: мелкий выскакивает с удара, крупный - с третьего.
var _pried: Dictionary = {}


func _pry(q: Dictionary, at: Vector3, n: Vector3) -> void:
	_tire(1.8)
	G.player.bag.wear_hand()
	G.snd.any("pick", 3, at)
	Fx.burst(at, Ores.KIND[q.m][1], 7, 2.4, 0.04)
	_pried[q.c] = int(_pried.get(q.c, 0)) + 1
	var need := 3 if float(q.s) > 0.35 else 2 if float(q.s) > 0.2 else 1
	bar = 1.0 - float(_pried[q.c]) / need
	if _pried[q.c] < need:
		return
	_pried.erase(q.c)
	Ores.drop(q, at + n)
	G.terrain.dig(q.p, float(q.s) * 0.55, 1.0)


func _dig(at: Vector3, n: Vector3, hard: float, pw: float) -> void:
	var p := G.player
	var k := hand_kind()
	var r: float = {"shovel": 0.52, "pick": 0.46}.get(k, 0.36) * (1.0 + (pw - 1.0) * 0.10)
	var c := at - n * r * 0.42
	# Ровный пол удобнее рваного: вниз копаем чуть плоско.
	var home := G.folk.at(at, 60.0)
	if not home.is_empty() and Jail.by(home, at, 1.4):
		Ward.dug(home, at)
		G.folk.outcry.deed("dig", at)
	G.folk.graves.mine = true
	var d := G.terrain.dig(c, r, hard, 1.0 if n.y < 0.6 else 1.15)
	# Точки земли стоят через полметра: малая горсть между ними не снимала ничего, и яма дальше не углублялась.
	# Осыпавшиеся с краёв крошки не в счёт: из-за них яма стояла, а горсть за горстью сыпались в рюкзак.
	var rem: PackedFloat32Array = d.removed
	while float(d.cut) <= 0.02 and int(d.blocked) == 0 and r < 0.6:
		r += 0.09
		d = G.terrain.dig(at - n * r * 0.42, r, hard, 1.0 if n.y < 0.6 else 1.15)
		for m in rem.size():
			rem[m] += d.removed[m]
	G.folk.graves.mine = false
	_tire({"shovel": 1.1, "pick": 1.8}.get(k, 1.5))
	p.bag.wear_hand()
	var main := 0
	var top := 0.0
	for m in rem.size():
		if rem[m] > top:
			top = rem[m]
			main = m
	if top <= 0.0:
		G.snd.any("pick", 3, at, -2.0, 0.3)
		Fx.burst(at, Color("ffd37a"), 5, 2.6, 0.018, 1.5)
		return
	var stone := BuiltoWorld.material_hardness(main) > 0.3
	G.snd.any("pick" if stone else "dig", 3, at, 0.0 if stone else -2.0)
	Fx.burst(at + n * 0.1, BuiltoWorld.material_color(main), 12, 2.2, 0.055, 0.0, (n + Vector3.UP * 0.6).normalized())
	if main in [1, 2, 3, 5, 18] and n.y > 0.4:
		G.snd.at("pour1", at, -12.0, 0.0, 0.15)
	for m in rem.size():
		if rem[m] <= 0.0 or not EARTH.has(m):
			continue
		var q: Array = EARTH[m]
		var id: String = q[0]
		_carry[id] = float(_carry.get(id, 0.0)) + rem[m] / float(q[1])
		var cnt := int(_carry[id])
		if cnt > 0:
			_carry[id] -= cnt
			_store(id, cnt, at)
	if main == 1 and G.rng.randf() < 0.3:
		p.bag.gain({"id": "fiber", "n": 1}, at)
	if main == 5 and G.rng.randf() < 0.22:
		p.bag.gain({"id": "flint", "n": 1}, at)
	if main == 6 and G.rng.randf() < 0.06:
		p.bag.gain({"id": ["pyrite", "flint", "salt"][randi() % 3], "n": 1}, at)
	if p.deep > 1.0:
		p.check_roof(at + (p.eye() - at).normalized() * 0.8, 0.9)
	G.hud.tips.did("dig")
	_wake_loose(at, 2.0)


func _wake_loose(at: Vector3, r: float) -> void:
	for c: Node in G.loose.get_children():
		var b := c as LooseItem
		if b and b.freeze and b.global_position.distance_to(at) < r + b.size().x * 0.5:
			b.wake()


## Вынутое идёт в рюкзак, а когда тяжело - на кучу рядом.
func _store(id: String, n: int, at: Vector3) -> void:
	var p := G.player
	var st := {"id": id, "n": n}
	var soil: bool = id in ["dirt", "sand", "gravel", "clay", "mud", "snow"]
	if soil and (p.bag.weight() > Bag.COMFORT - 6.0 or p.bag.count(id) >= 40 or p.bag.room_for(st) < n):
		var side := Vector3(cos(p.yaw), 0, -sin(p.yaw)) * -1.7 + Vector3(sin(p.yaw), 0, cos(p.yaw)) * 0.5
		var q := p.global_position + side
		q.y = G.world.surface(q.x, q.z, p.global_position.y + 1.6) + 0.05
		G.terrain.pour(q, 0.12 * n, Items.get_def(id).pour)
		Fx.burst(q + Vector3(0, 0.7, 0), BuiltoWorld.material_color(Items.get_def(id).pour), 8, 0.8, 0.07, 0.0, Vector3.DOWN)
		G.snd.any("pour", 2, q, -7.0, 0.0)
	elif p.bag.weight() > Bag.LIMIT - 8.0:
		G.loose.drop(st, at + Vector3(0, 0.4, 0))
	else:
		p.bag.gain(st, at)


func trample(at: Vector3) -> void:
	var m := G.world.material(at - Vector3(0, 0.3, 0))
	if m in [2, 3, 5, 18] and G.player.deck == null:
		G.terrain.pack(at, 0.9)
		Fx.dust(at, 0.5, BuiltoWorld.material_color(m))


func _o_crop(k: String, at: Vector3) -> void:
	var q: Dictionary = G.flora.crops[k]
	var d: Dictionary = FloraDefs.CROPS[q.k]
	if q.g >= 1.0:
		label = str(d.n) + Lang.t(": созрело")
		list.append(act(Lang.t("Собрать урожай"), "@hand" if hand_kind() != "sickle" else hand_id(), "take", 0.5, func() -> void:
			if Gossip.theirs(at, "field"):
				G.folk.gossip.spoil(at, "steal", 3, {"things": (d.give as Dictionary).duplicate()} if d.get("give") is Dictionary else {"cost": 4.0})
			G.flora.harvest(k)
			G.snd.any("step_grass", 2, at, -3.0), true))
	else:
		label = Lang.t("%s: выросло на %d%%, %s") % [d.n, int(q.g * 100.0), Lang.t("земля сырая") if q.w > 0.35 else Lang.t("пора полить") if q.w > 0.05 else Lang.t("сохнет!")]
		if G.sky.temperature(at) <= float(d.cold):
			label += Lang.t(", холодно")


# --- огонь


func _new_fire(at: Vector3, kind: String) -> void:
	var p := G.player
	at.y = G.world.surface(at.x, at.z, at.y + 0.6) if hit.collider.collision_layer == G.LAYER_TERRAIN else at.y
	var f := G.fires.make(at, kind, p.yaw)
	f.made = p.bag.hand().get("of", "")
	f.set_meta("hand", true)  # чей огонь у чужих стен, видно всем: см. Outcry
	if hit.collider is Vehicle:
		f.ride(hit.collider)
	if kind == "pile":
		f.add_fuel(hand_id())
	p.bag.use_hand()
	G.snd.at("place_wood" if kind == "pile" else "place_stone", at)
	G.hud.tips.did("fire_made")


func _o_fire(f: Fire) -> void:
	var p := G.player
	var b := p.bag
	var id := hand_id()
	var d := Items.get_def(id)
	var kind := hand_kind()
	var name := Lang.t("Костёр")
	if f.kind == "hearth":
		name = Lang.t("Очаг")
	if f.closed >= 0.5:
		name = Lang.t("Печь")
	if Oven.built(f.kind):
		name = Oven.of(f.kind).n
	label = name
	if not f.lit and f.coals > 0.0:
		label += Lang.t(": угли, жар %d°, ещё %s") % [int(f.temp / 10.0) * 10, _span(f.coals)]
	if f.lit:
		label += Lang.t(": жар %d°, топлива на %s") % [int(f.temp / 10.0) * 10, _span(f.fuel)]
		if f.closed > 0.05:
			label += Lang.t(", закрыт на %d%%") % int(f.closed * 100.0)
	elif f.coals > 0.0:
		pass
	elif f.fuel > 0.0:
		label += Lang.t(": дрова сложены, осталось зажечь")
	else:
		label += Lang.t(": нет дров")
	for q in f.slots:
		var pr := f.progress(q)
		label += "\n%s%s" % [Items.title(q.st.id), " ×%d" % int(q.st.n) if int(q.st.n) > 1 else ""]
		if q.has("bad"):
			label += Lang.t(": готово, скоро сгорит!") if q.over < 12.0 and f.lit else Lang.t(": готово")
		elif pr < 1.0:
			label += ": %d%%" % int(pr * 100.0)
			var need: float = Items.get_def(q.st.id).heat[0].at
			if f.temp < need:
				label += Lang.t(", мало жара (нужно %d°)") % int(need)
			elif Items.get_def(q.st.id).heat[0].get("closed", false) and f.closed < 0.5:
				label += Lang.t(", обложи огонь камнем")
	if not f.pot.is_empty():
		label += Lang.t("\nКотёл: ")
		if f.pot.get("ready", false):
			label += Lang.t("%s, порций: %d") % [Lang.low(Items.title(f.pot.dish.id)), int(f.pot.dish.n)]
		elif not f.pot.get("water", false):
			label += Lang.t("пусто, налей воды")
		else:
			var names := PackedStringArray()
			for q: Dictionary in f.pot.ing:
				names.append(Lang.low(Items.title(q.id)))
			label += Lang.t("варится ") + (", ".join(names) if not names.is_empty() else Lang.t("вода")) + " %d%%" % int(clampf(f.pot.p / (26.0 + 5.0 * names.size()), 0, 1) * 100)
	if id == "carcass":
		var h := b.hand()
		if f.on != "spit":
			label += Lang.t("\nТушу жарят на вертеле: поставь его над огнём")
		elif not h.get("bare", false):
			label += Lang.t("\nСначала сними с туши шкуру или ощипай: положи её на землю")
		elif float(G.meta.animals[h.kind].len) > 2.1:
			label += Lang.t("\nВелика для вертела: разделай на куски")
		elif not f.slots.is_empty():
			label += Lang.t("\nВертел занят")
		else:
			list.push_front(act(Lang.t("Насадить на вертел"), "f_spit", "put", 0.6, func() -> void:
				if f.put(b.hand().duplicate()):
					b.use_hand()
					G.snd.at("hiss", f.global_position, -8.0)
					G.hud.tips.did("cook")))
		return
	if not f.slots.is_empty() and f.slots[0].st.has("kind"):
		var s: Dictionary = f.slots[0].st
		label += "\n%s%s" % [Lang.t("Готово, кусков: %d") % int(s.meat) if s.id == "roast" else Lang.t("Туша на вертеле"), ""]
		if s.id == "roast":
			var part := "poultry_cooked" if Species.ALL[s.kind].has("poultry") else "meat_cooked"
			var bite := func() -> void:
				s.meat = int(s.meat) - 1
				f._draw_slots()
			if int(s.meat) <= 0:
				# Остов сам не исчезнет: пока он на вертеле, новое не насадишь.
				label = label.split("\n")[0] + "\n" + Lang.t("На вертеле одни кости")
				list.append(act(Lang.t("Снять кости"), "bone", "take", 0.5, func() -> void:
					if not f.slots.is_empty() and f.slots[0].st.has("kind"):
						var n := maxi(1, int(Species.ALL[f.take(0).kind].get("bone", 1)))
						b.gain({"id": "bone", "n": n}, f.global_position + Vector3(0, 0.6, 0))))
				return
			list.append(act(Lang.t("Есть с вертела"), part, "eat", 1.2, func() -> void:
				_eaten({"id": part, "n": 1})
				bite.call(), true))
			list.append(act(Lang.t("Отрезать кусок"), part, "stab", 0.6, func() -> void:
				b.gain({"id": part, "n": 1}, f.global_position)
				bite.call(), true))
		else:
			list.append(act(Lang.t("Снять"), "carcass", "take", 0.5, func() -> void:
				if not f.slots.is_empty() and shoulder(f.slots[0].st):
					f.take(0)))
		return
	# Горячее важнее всего: снять готовое.
	var ready := -1
	for i in f.slots.size():
		var q := f.slots[i]
		if q.has("bad") or not Items.get_def(q.st.id).has("heat") or f.progress(q) >= 1.0:
			ready = i
			break
	if ready >= 0:
		var i := ready
		list.append(act(Lang.t("Снять"), f.slots[i].st.id, "take", 0.4, func() -> void:
			if i < f.slots.size():
				b.gain(f.take(i), f.global_position + Vector3(0, 0.6, 0)), true))
		if Items.get_def(f.slots[i].st.id).has("food") and not Items.get_def(f.slots[i].st.id).get("raw", false):
			list.append(act(Lang.t("Съесть прямо с огня"), f.slots[i].st.id, "eat", 1.2, func() -> void:
				if i < f.slots.size():
					var st: Dictionary = f.slots[i].st
					_eaten(st)
					st.n = int(st.n) - 1
					if int(st.n) <= 0:
						f.take(i), true))
	if not f.pot.is_empty() and f.pot.get("ready", false):
		if b.count("bowl") > 0:
			list.append(act(Lang.t("Налить в миску"), f.pot.dish.id, "scoop", 0.6, func() -> void:
				b.take("bowl", 1)
				b.gain({"id": f.pot.dish.id, "n": 1}, f.global_position)
				f.pot.dish.n -= 1
				if f.pot.dish.n <= 0:
					f.pot = {"water": false, "ing": [], "p": 0.0}, true))
		else:
			label += Lang.t(". Нужна миска")
	if f.on == "tripod" and not f.pot.get("water", false) and id in ["bucket_water", "water_bowl"]:
		list.append(act(Lang.t("Налить в котёл"), id, "scoop", 0.6, func() -> void:
			var back := "bucket" if id == "bucket_water" else "bowl"
			b.use_hand()
			b.gain({"id": back, "n": 1})
			f.pot = {"water": true, "ing": [], "p": 0.0}
			G.snd.at("pot", f.global_position)))
	elif f.on == "tripod" and f.pot.get("water", false) and not f.pot.get("ready", false) and Food.can_cook(id):
		list.append(act(Lang.t("В котёл"), id, "put", 0.4, func() -> void:
			for q: Dictionary in f.pot.ing:
				if q.id == id:
					q.n += 1
					b.use_hand()
					G.snd.at("pot", f.global_position, -6.0)
					return
			f.pot.ing.append({"id": id, "n": 1})
			f.pot.p = maxf(0.0, f.pot.p - 6.0)
			b.use_hand()
			G.snd.at("pot", f.global_position, -6.0), true))
	if id == "bucket_water":
		var a := act(Lang.t("Залить"), id, "scoop", 0.5, func() -> void: _spill(f.global_position))
		list.append(a if f.lit else Rank.small(a))
	if d.has("heat"):
		var hq: Dictionary = d.heat[0]
		var need: String = hq.get("need", "")
		var ok := need == "" or b.count(need) > 0
		if f.slots.size() < f.capacity() and ok:
			var food: bool = d.has("food")
			list.append(act(Lang.t("Жарить") if food else Lang.t("В огонь"), id, "put", 0.4, func() -> void:
				var h := b.hand()
				if h.is_empty():
					return
				var n := 1 if food else mini(int(h.n), 4)
				if f.put({"id": h.id, "n": n, "f": h.get("f", 1.0)}):
					b.use_hand(n)
					G.snd.at("hiss", f.global_position, -10.0)
					G.hud.tips.did("cook"), true))
		elif not ok:
			label += Lang.t("\nНужна ") + Lang.low(Items.title(need))
	if d.has("onfire") and f.on == "":
		list.append(act(Lang.t("Поставить"), id, "put", 0.5, func() -> void:
			f.on = d.onfire
			if f.on == "tripod":
				f.pot = {"water": false, "ing": [], "p": 0.0}
			f.rebuild()
			b.use_hand()
			G.snd.at("place_wood", f.global_position)))
	if not f.lit:
		if d.has("light") and b.hand().get("lit", false) and f.fuel > 0.0:
			list.push_front(act(Lang.t("Поджечь"), id, "put", 0.5, func() -> void: _lit(f)))
		elif not b.left.is_empty() and b.left.get("lit", false) and f.fuel > 0.0:
			list.push_front(act(Lang.t("Поджечь"), b.left.id, "put", 0.5, func() -> void: _lit(f)))
		elif f.fuel > 0.0:
			if id == "stick" or id == "" and b.count("stick") > 0:
				list.append(act(Lang.t("Тереть палки"), "stick", "rub", 0.7, func() -> void: _rub(f), true))
				bar = f.heat
			if id in ["flint", "pyrite"] and has_spark():
				list.push_front(act(Lang.t("Высечь искру"), "flint", "strike", 0.6, func() -> void: _spark(f), true))
	elif id == "stick":
		list.push_front(act(Lang.t("Поджечь палку"), "stick", "put", 0.6, func() -> void:
			var h := b.hand()
			var left := int(h.n) - 1
			b.slots[b.sel] = {"id": "brand", "n": 1, "lit": true}
			if left > 0:
				b.gain({"id": "stick", "n": left})
			b.touch()
			G.snd.at("ignite", f.global_position, -4.0)
			p.hands.redraw()))
	elif id == "torch" and not b.hand().get("lit", false):
		list.push_front(act(Lang.t("Зажечь факел"), "torch", "put", 0.5, func() -> void:
			b.hand().lit = true
			G.snd.at("ignite", f.global_position, -4.0)
			p.hands.redraw()))
	if d.has("fuel"):
		var a := act(Lang.t("Подбросить"), id, "put", 0.4, func() -> void:
			f.add_fuel(id)
			f.set_meta("hero", true)
			b.use_hand()
			G.snd.at("place_wood", f.global_position, -5.0), true)
		if d.has("heat") and (f.closed >= 0.5 or not d.heat[0].get("closed", false)) or id == "stick" and not f.lit:
			list.append(a)
		else:
			list.push_front(a)
	elif b.count("firewood") > 0 and f.fuel < 200.0:
		list.append(act(Lang.t("Подбросить дров"), "firewood", "put", 0.4, func() -> void:
			b.take("firewood", 1)
			f.add_fuel("firewood")
			f.set_meta("hero", true)
			G.snd.at("place_wood", f.global_position, -5.0), true))
	if kind == "bellows" and f.lit:
		list.push_front(act(Lang.t("Раздуть"), id, "put", 0.7, func() -> void:
			f.blow = 1.0
			G.snd.at("steam", f.global_position, -10.0)
			Fx.burst(f.global_position + Vector3(0, 0.4, 0), Color("ffb040"), 14, 2.2, 0.02, 2.0), true))
	if not f.slots.is_empty() and ready < 0:
		list.append(act(Lang.t("Снять"), f.slots[0].st.id, "take", 0.4, func() -> void:
			if not f.slots.is_empty():
				b.gain(f.take(0), f.global_position + Vector3(0, 0.6, 0))))
	if f.ash > 0 and not f.lit and f.coals <= 0.0:
		list.append(act(Lang.t("Выгрести золу"), "ash", "take", 0.6, func() -> void:
			b.gain({"id": "ash", "n": f.ash}, f.global_position + Vector3(0, 0.3, 0))
			f.ash = 0
			f._draw_wood()))
	if f.lit:
		list.append(Rank.low(act(Lang.t("Потушить"), "@drop", "", 0.0, f.put_out)))
	elif f.slots.is_empty():
		var parts := Scrap.of({"id": f.kind, "n": 1} if f.made == "" else {"id": f.kind, "n": 1, "of": f.made}) if f.kind != "pile" and Scrap.FORCE.has(kind) else {}
		if not parts.is_empty():
			list.append(Rank.small(act(Lang.t("Разбить на части"), hand_id(), "strike", 0.8, func() -> void:
				_tire(1.4)
				b.wear_hand(Scrap.wear(kind, false))
				G.snd.any("pick", 3, f.global_position)
				Fx.burst(hit.get("position", f.global_position), Color("b0a79a"), 9, 2.0)
				var left := 1.0 - float(f.get_meta("smash", 0.0)) - 0.36 * float(hand_tool().get("power", 0.6)) * Scrap.force(kind, false)
				f.set_meta("smash", 1.0 - left)
				bar = left
				if left > 0.0:
					return
				if f.on != "":
					b.gain({"id": f.on, "n": 1})
				Scrap.spread(parts, f.global_transform.translated(Vector3(0, 0.3, 0)), Vector3.ONE)
				G.fires.drop(f), true)))
		list.append(Rank.low(act(Lang.t("Разобрать"), "@hand", "take", 0.5, func() -> void:
			if f.ash > 0:
				b.gain({"id": "ash", "n": f.ash})
			if f.kind != "pile":
				b.gain({"id": f.kind, "n": 1} if f.made == "" else {"id": f.kind, "n": 1, "of": f.made})
			if f.on != "":
				b.gain({"id": f.on, "n": 1})
			if f.fuel > 60.0:
				b.gain({"id": "firewood", "n": clampi(int(f.fuel / 240.0), 1, 6)})
			G.fires.drop(f))))


static func _span(s: float) -> String:
	return Lang.t("%d мин") % int(ceilf(s / 60.0)) if s > 60.0 else Lang.t("%d с") % int(s)


func _lit(f: Fire) -> void:
	if f.ignite():
		f.set_meta("hero", true)
		G.say(Lang.t("Огонь горит"), "ok")
		G.hud.tips.did("fire")


func _rub(f: Fire) -> void:
	_tire(1.3)
	var wet := G.sky.rain > 0.3 and not G.sky.sheltered()
	f.heat += 0.115 * (0.62 if wet else 1.0)
	G.snd.at("rub", f.global_position, -4.0, f.heat * 0.3)
	if f.heat > 0.35:
		Fx.dust(f.global_position + Vector3(0, 0.35, 0), 0.4, Color("a5a3a0"))
	if f.heat >= 1.0:
		_lit(f)
	elif wet and G.rng.randf() < 0.2:
		G.say(Lang.t("Дрова сырые: тереть вдвое дольше"))


func _spark(f: Fire) -> void:
	_tire(0.6)
	G.snd.at("spark", f.global_position, -2.0)
	Fx.burst(f.global_position + Vector3(0, 0.45, 0), Color("ffd070"), 12, 2.4, 0.016, 3.0, Vector3.DOWN)
	var wet := G.sky.rain > 0.3 and not G.sky.sheltered()
	if G.rng.randf() < (0.30 + f.heat * 0.6) * (0.5 if wet else 1.0):
		_lit(f)
	else:
		f.heat = minf(0.9, f.heat + 0.12)


# --- детали построек


## Удар по кладке: камень в этом месте расшатывается и вылетает, в стене остаётся дыра по швам.
func _chip(q: Build.Piece, at: Vector3, force: float) -> void:
	var l := q.xf.affine_inverse() * at + q.size * 0.5
	var key := "%d,%d,%d" % [floori(l.x / 0.4), floori(l.y / 0.3), floori(l.z / 0.4)]
	var dent: Dictionary = q.data.get_or_add("dent", {})
	dent[key] = float(dent.get(key, 0.0)) + force * 0.36
	if float(dent[key]) < 1.0:
		return
	dent.erase(key)
	G.snd.at("crack", at, -4.0)
	G.build.breach(q, at, 0.15, G.player.look() * -1.4)


var _meant: Dictionary = {}  # чужая стена, которую рубят нарочно: где, до какого времени и когда на неё смотрели, мс


## Игрок уже бил в это место и не отворачивался.
func _meaning(at: Vector3) -> bool:
	if _meant.is_empty():
		return false
	var t := Time.get_ticks_msec()
	if t > int(_meant.till) or t > int(_meant.seen) + 1200 or at.distance_to(_meant.at) > 3.0:
		_meant = {}
		return false
	_meant.seen = t
	return true


func _o_piece(q: Build.Piece) -> void:
	var p := G.player
	var b := p.bag
	var id := hand_id()
	var k := hand_kind()
	var t := hand_tool()
	var at: Vector3 = hit.position
	label = _named(q)
	if q.data.has("shop"):
		label = Shops.NAME[q.data.shop]
	elif q.nailed:
		label += Lang.t(", прибито")
	if q.folk != 0 and q.v == null and not k in ["axe", "hammer", "pick", "saw"]:
		G.folk.shops.across(self, at)
	if id == "brush":
		Paint.options(self, q)
		return
	if id == "rag" and (q.data.has("paint") or q.data.has("back")):
		list.append(act(Lang.t("Смыть краску"), "rag", "scoop", 0.5, func() -> void:
			Paint.put(q, "")
			G.snd.at("splash1", at, -8.0), true))
	_o_ship_part(q)
	if q.v == null and q.folk == 0 and (q.data.has("keel") or q.data.get("form", "") in ["keel", "slipway"]) and G.folk.squad.mates.any(func(m: Dictionary) -> bool: return G.vec(m.at).distance_to(at) < 90.0):
		list.append(act(Lang.t("Поручить отряду"), "@talk", "", 0.0, func() -> void: G.hud.open("ship", G.folk.squad)))
	Fouling.options(self, q)
	var slip := Slip.hint(q)
	if slip != "":
		label = slip
		if k == "hammer" and Lang.like(slip, "Подпорка"):
			list.append(act(Lang.t("Выбить подпорку"), id, "strike", 0.7, func() -> void:
				G.snd.at("crack", at)
				G.build.knock(q.id, p.look() * 1.5)))
	if q.data.has("camp_box"):
		Squad.box_options(self, q)
		return
	if q.data.has("jail") and not G.folk.jail.on.is_empty():
		if G.folk.jail.wall_acts(self, q, at):
			return
	if q.fix == "lashed":
		if q.data.st.id == "waterbutt":
			Stock.acts(self, q.data.st, q.xf.origin, func() -> void: Stock.redraw(q.v, q.v._real(q) if q.v else q))
		if q.v and int(q.data.get("ropes", 1)) == 0 and (Stock.has(q.data.st.id) or Cargo.is_cargo(q.data.st.id) or Cargo.weight(q.data.st) > 25.0):
			list.append(act(Lang.t("Привязать"), "rope", "put", 0.9, func() -> void: Stock.tie(q)))
		if int(q.data.get("ropes", 1)) > 0:
			label = label + Lang.t(", привязана") if q.data.st.id == "waterbutt" else Lang.t("Привязано: %s, %d кг") % [Lang.low(Items.title(q.data.st.id)), int(Cargo.weight(q.data.st))]
			list.append(act(Lang.t("Отвязать"), "rope", "take", 0.6, func() -> void: Cargo.untie(q)))
		else:
			var held: Dictionary = q.data.st
			if held.id != "waterbutt":
				label = "%s%s" % [Items.title(held.id), " ×%d" % int(held.n) if int(held.get("n", 1)) > 1 else ""]
			list.append(act(Lang.t("Взять"), "@hand", "take", 0.4, func() -> void:
				if q.v == null:
					if G.build.parts.has(q.id):
						Cargo.untie(q)
					return
				if not q.v.parts.any(func(p: Build.Piece) -> bool: return is_same(p.data, q.data)):
					return
				if Cargo.is_cargo(held.id) or Stock.has(held.id):
					Cargo.untie(q)
				elif not Hands.on_shoulder(held) and not Lay.long_(G.loose.size_of(held)):
					q.v.detach(q)
					b.gain(held, q.xf.origin)
				elif shoulder(held):
					q.v.detach(q)))
		if Cargo.is_cargo(q.data.st.id):
			label = Ration.title(q.data.st) + "\n" + Cargo.note(q.data.st)
			var touch := func() -> void:
				q.data.ver = int(q.data.get("ver", 0)) + 1
				if q.v and Stock.has(q.data.st.id):
					Stock.redraw(q.v, q.v._real(q))
			var open := Keep.Load.new(q.data.st, q.xf.origin, touch)
			open.crew = G.folk.fleet.of(q.v) if q.v != null and not Ration.his(q.data.st) else null
			Cargo.keep_acts(self, open, q.data.st.id)
			Ration.owner_acts(self, q.data.st, q.v.global_transform * q.xf.origin if q.v else q.xf.origin, touch)
		return
	if Hatch.light(q.data, q.size):
		label = Lang.t("Рыбина: лёгкая решётка под ноги, снимается руками")
		list.append(act(Lang.t("Снять"), "@hand", "take", 0.5, func() -> void: _dismantle(q)))
		return
	if q.data.get("form", "") == "grate":
		label = Lang.t("Решётка над балластом: под ней вода в трюме") if q.data.has("sump") else Lang.t("Сетка люка: тяжёлая, снимается краном")
		return
	if q.data.get("form", "") == "coam" and q.data.get("crew", true):
		var up: bool = q.data.get("open", true)
		label = Lang.t("Люк с лестницей вниз")
		list.append(act(Lang.t("Закрыть крышку") if up else Lang.t("Открыть крышку"), "@hand", "take", 0.3, func() -> void:
			var real: Build.Piece = q.v._real(q) if q.v else q
			if real:
				Hatch.turn(real, q.v, not up)
				G.snd.at("door_close" if up else "door_open", q.xf.origin)))
		return
	var deep: bool = q.data.has("shaft")
	if (q.item == "block" or deep) and q.v == null:
		# Заглянул в колодец - до ворота рукой подать. Лестница в шахте - его часть, а не чья-то лестница.
		for i in G.build.structure.near(q.xf.origin + Vector3(0, 2.4 if deep else 0.9, 0), 3.4 if deep else 1.1):
			var h: Build.Piece = G.build.parts.get(i)
			if h and h.fix == "wellhead" and (not deep or G.flat(h.xf.origin - q.xf.origin).length() < 1.2):
				_o_fixture(h)
				return
	if not q.data.has("poly") and q.fix != "":
		_o_fixture(q)
	if q.fix in ["door", "shutter"]:
		var f: Node = q.node
		list.append(act(Lang.t("Закрыть") if q.data.get("open", false) else Lang.t("Открыть"), "@hand", "take", 0.3, func() -> void: (f as Fitted).toggle()))
	var plain := q.fix == "" or q.data.has("poly")
	var wood := q.stuff in ["wood", "thatch", "cloth"]
	# Ломать главной кнопкой можно только своё, своим инструментом и не то, на чём стоишь: иначе касание экрана рубит палубу под ногами.
	# Чужое сперва рубят малой кнопкой. Ударил нарочно - дальше это уже дело, и кнопка главная, пока смотришь на ту же стену.
	var alien := q.folk > 0 and q.v == null
	var meant := alien and _meaning(at)
	var rough := func(a: Dictionary) -> Dictionary:
		if alien:
			var fn: Callable = a.fn
			a.fn = func() -> void:
				_meant = {"at": at, "till": Time.get_ticks_msec() + 10000, "seen": Time.get_ticks_msec()}
				fn.call()
		if alien and not meant or q.v != null and (q.v == p.deck or q.v.folk != ""):
			return Rank.small(a)
		return a if k == "hammer" or k in (["axe", "saw"] if wood else ["pick"]) else Rank.low(a)
	if k in ["axe", "saw", "knife"] and q.data.has("tips"):
		# Остриё от топора: срезать, чтобы проём вышел ровным.
		var x := (q.xf.affine_inverse() * at).x
		var end := 0 if x < 0.0 else 1
		if float(q.data.tips[end]) > 0.0 and q.size.x * 0.5 - absf(x) < 0.7:
			list.append(act(Lang.t("Подровнять торец"), id, "chop" if k == "axe" else "stab", 0.6, func() -> void:
				_tire(0.8)
				b.wear_hand()
				G.snd.any("chop", 3, at, -3.0)
				Fx.burst(at, Color("e3b878"), 8, 1.8)
				G.build.trim(q, end), true))
	if k in ["axe", "saw"] and q.data.get("form", "") == "rib":
		var lv := Yard.trim_level(q, at)
		if not lv.is_empty():
			label += Lang.t("\nПодрубить на высоте %s м%s") % [G.fmt(lv.y), "" if lv.why == "" else ", " + str(lv.why)]
			list.append(act(Lang.t("Подрубить"), id, "chop" if k == "axe" else "saw", 0.7, func() -> void:
				_tire(1.2)
				b.wear_hand()
				G.snd.any("chop", 3, at)
				Fx.burst(at, Color("e3b878"), 10, 2.0)
				q.data.hack = float(q.data.get("hack", 0.0)) + float(t.power) * 0.4
				if q.data.hack >= 1.0:
					q.data.erase("hack")
					G.snd.at("crack", at)
					Yard.trim(q, lv), true))
	if k in ["axe", "saw"] and wood and plain and q.v == null and not q.data.has("camp"):
		var f := G.build.flush(q, at)
		# У чужого сруба концы и так выступают на ладонь: это не огрех, предлагать нечего.
		if not f.is_empty() and (q.folk == 0 or q.size.x * 0.5 - absf(float(f.x)) > 0.12):
			label += Lang.t("\nТорчит за соседей на %s см") % G.fmt(snappedf((q.size.x * 0.5 - absf(float(f.x))) * 100.0, 1.0))
			list.append(act(Lang.t("Подрезать вровень"), id, "chop" if k == "axe" else "saw", 0.8, func() -> void:
				_tire(1.4)
				b.wear_hand()
				G.snd.any("chop", 3, at)
				Fx.burst(at, Color("e3b878"), 12, 2.2)
				G.build.shorten(q, f)))
	if plain and q.v == null and not q.data.has("poly") and not Shaped.of(q.data) and id != "" and q.folk == 0:
		var hp: Dictionary = Items.get_def(id).get("part", {})
		var mine: Dictionary = Items.get_def(q.item).get("part", {})
		var hl := float(b.hand().get("l", (hp.get("size", Vector3.ZERO) as Vector3).x))
		if not hp.is_empty() and hp.get("fix", "") == "" and hp.stuff == mine.get("stuff", "") and absf((hp.size as Vector3).y - q.size.y) < 0.09 and absf((hp.size as Vector3).z - q.size.z) < 0.12 and hl >= q.size.x - 0.06 and (q.item != id or q.data.has("cuts") or q.data.has("tips") or q.data.has("sev") or q.hp < 90.0):
			list.append(act(Lang.t("Заменить"), id, "put", 0.9, func() -> void:
				b.use_hand()
				_tire(2.0)
				G.build.swap(q, {"id": id})
				G.snd.at("place_wood", at)))
	if Scrap.FORCE.has(k) and q.data.get("form", "") in ["keel", "rib"]:
		list.append(rough.call(act(Lang.t("Разбить на доски") if _sure(q) else Lang.t("Разбить на доски..."), id, "chop" if k == "axe" else "strike", 0.78, func() -> void: _smash(q, float(t.power) * maxf(0.6, Scrap.force(k, true))), true)))
	var parts := Scrap.of(G.build.stack_of(q)) if Scrap.FORCE.has(k) and not q.data.get("form", "") in ["keel", "rib"] and not q.data.has("poly") and q.folk == 0 else {}
	if not parts.is_empty():
		(_late if k == "hammer" else list).append(rough.call(act(Lang.t("Разбить на части"), id, "chop" if k == "axe" else "strike", 0.78, func() -> void: _smash(q, float(t.power) * 1.3 * Scrap.force(k, wood), Scrap.wear(k, wood)), true)))
	elif k in ["axe", "pick", "hoe", "shovel"] and wood and not q.data.get("form", "") in ["keel", "rib"]:
		var hard := Scrap.force(k, true)
		if plain and q.size.x > 0.3 and not q.data.has("poly"):
			list.append(rough.call(act(Lang.t("Прорубить"), id, "chop", 0.78, func() -> void:
				_wrong(q)
				_tire(1.3)
				b.wear_hand()
				G.snd.any("chop", 3, at)
				Fx.burst(at, Color("e3b878"), 8, 2.2)
				b.wear_hand(Scrap.wear(k, true) - 1.0)
				if G.build.chew(q, at, float(t.power) * 0.22 * hard):
					G.hud.tips.did("cut"), true)))
		else:
			list.append(rough.call(act(Lang.t("Сломать"), id, "chop", 0.78, func() -> void:
				_wrong(q)
				b.wear_hand()
				G.snd.any("chop", 3, at)
				G.build.hit_piece(q, 26.0 * float(t.power) * hard), true)))
	if k == "saw" and wood and plain and not q.data.has("poly"):
		list.append(rough.call(act(Lang.t("Пилить"), id, "saw", 0.8, func() -> void:
			_wrong(q)
			_tire(1.0)
			b.wear_hand()
			G.snd.at("saw", at, -3.0)
			Fx.burst(at, Color("e3b878"), 6, 0.8, 0.03, 0.0, Vector3.DOWN)
			G.build.chew(q, at, float(t.power) * 0.3, true), true)))
	elif Build.masonry(q) and (k in ["pick", "axe", "hoe", "shovel"] or k == "hammer" and q.folk > 0):
		# Крупная кладка сдаётся по камню: долбим одно место, пока камень не вылетит.
		list.append(rough.call(act(Lang.t("Выбить камень"), id, "strike" if k == "hammer" else "chop", 0.8, func() -> void:
			_wrong(q)
			_tire(1.4)
			b.wear_hand(Scrap.wear(k, false))
			G.snd.any("pick", 3, at)
			Fx.burst(at, Color("b0a79a"), 8, 2.0)
			_chip(q, at, float(t.power) * Scrap.force(k, false) * (0.7 if k == "hammer" else 1.0)), true)))
	elif k in ["pick", "axe", "hoe", "shovel"] and not wood:
		list.append(rough.call(act(Lang.t("Выбить"), id, "chop", 0.8, func() -> void:
			_wrong(q)
			_tire(1.4)
			b.wear_hand(Scrap.wear(k, false))
			G.snd.any("pick", 3, at)
			Fx.burst(at, Color("b0a79a"), 8, 2.0)
			G.build.hit_piece(q, 34.0 * float(t.power) * Scrap.force(k, false), p.look() * 1.6), true)))
	elif k == "hammer":
		var key: bool = q.data.get("form", "") in ["keel", "rib"]
		list.append(rough.call(act(Lang.t("Точно разобрать?") if key and _sure(q) else Lang.t("Разобрать"), id, "strike", 0.7, func() -> void:
			_wrong(q)
			G.snd.at("nail" if wood else "place_stone", at)
			if Hole.hull(q) and not _prised(q, float(t.power)):
				return
			_dismantle(q), not key or Hole.hull(q))))
	if id == "nails" and q.stuff in ["wood", "metal"] and not q.nailed and q.data.get("poly") == null:
		list.push_front(act(Lang.t("Прибить"), "nails", "strike", 0.6, func() -> void:
			if b.tool_of("hammer").is_empty() and b.count("stone") == 0:
				G.say(Lang.t("Гвозди нечем забивать"), "bad")
				return
			b.use_hand(2)
			G.build.nail(q)
			G.snd.at("nail", at)))
	if q.v and not q.v._wheels.is_empty():
		q.v._harness(self)
		if not q.v.team.is_empty() and q.fix != "helm" and id == "":
			list.append(act(Lang.t("Сесть и править"), "helm", "", 0.0, func() -> void: q.v.board(q)))
	if id == "resin" and q.v != null and q.data.get("tar", false) == false:
		list.push_front(act(Lang.t("Просмолить"), "resin", "put", 0.6, func() -> void:
			q.data.tar = true
			b.use_hand()
			G.snd.at("step_mud1", at, -6.0)))
	if id == "" and Hole.hull(q) and not q.data.get("open", false):
		label += "\n" + Lang.t("Обшивка прибита намертво: нужен молоток, топор или кайло")
	elif id == "" and (plain or q.fix in ["sit", "sling", "ladder", "lamp", "scarecrow", "sign", "wheel"] or _moves(q)) and q.data.get("how", "") != "in" and not q.nailed and Items.weight(G.build.stack_of(q)) < 30.0:
		# Голой рукой доску из своего дома снимают нарочно, а не касанием экрана; чужое и палубу под собой - тем более.
		var off := act(Lang.t("Точно снять?") if q.data.get("form", "") in ["keel", "rib"] and _sure(q) else Lang.t("Снять"), "@hand", "take", 0.5, func() -> void: _dismantle(q))
		var site: bool = q.v == null and (q.data.has("keel") or q.data.has("form") or q.data.has("scaf"))  # на стапеле и на лесах разбирают то и дело
		_late.append(Rank.low(off) if q.folk == 0 and q.v == null and (site or not plain) else Rank.small(off))
	if (q.data.has("camp") or q.item == "trestle") and not _burdened():
		var r := Camp.hut(q)
		if r != Vector3.INF:
			_lead = act(Lang.t("Забраться внутрь"), "bedroll", "", 0.0, func() -> void: p.settle("sit", r))
			list.push_front(_lead)
	if q.v == null and Heap.kind_of(q.item) != "" and Heap.laid(q):
		_o_heap_at(q, q.item, q.xf.origin)
	if _torch() and wood:
		list.append(Rank.small(act(Lang.t("Поджечь"), id, "put", 0.8, func() -> void:
			_wrong(q, "fire", 14)
			G.fires.ignite_part(q, "поджёг игрок"))))
	if id == "bucket_water":
		list.append(act(Lang.t("Залить"), id, "scoop", 0.6, func() -> void: _spill(at)))
	if q.v == null and q.folk == 0 and G.build.structure.neighbors(q.id).is_empty() == false and (k == "paddle" or id == "rope"):
		_o_launch(q)
	elif q.v == null and q.data.has("scaf"):
		_o_woods(q)
	if q.v == null and G.folk.squad.yard.asks() and int(q.data.get("keel", q.data.get("rid", 0))) == int(G.folk.squad.yard.o.get("rid", -1)):
		_o_yard()


## В руке открытый огонь.
func _torch() -> bool:
	return hand_id() in ["torch", "brand"] and G.player.bag.hand().get("lit", false)


## Части судна со своим делом: двери переборок, люки, мачта, у которой плетут ванты, штурвал без привода.
func _o_ship_part(q: Build.Piece) -> void:
	var b := G.player.bag
	var form: String = q.data.get("form", "")
	if form != "":
		label = {"skin": Lang.t("Обшивка"), "deck": Lang.t("Палуба"), "inner": Lang.t("Внутренняя обшивка"), "trim": Lang.t("Накладная доска"), "port": Lang.t("Пушечный люк"), "bulk": Lang.t("Переборка"), "net": Lang.t("Ванты"), "hang": Lang.t("Трап"), "ballast": Lang.t("Балласт"), "bag": Lang.t("Мешок с песком"), "scaf": Lang.t("Строительные леса"), "joinery": Builtin.title(str(q.data.get("kind", ""))), "stern": Lang.t("Резьба кормы")}.get(form, label)
	if form == "keel" and hand_id() == "" :
		var sh := Yard.ship_of(q)
		if sh and sh.skins.is_empty():
			var hull := int(q.data.get("hull", 0))
			var full: bool = q.data.get("bow", 0) == 1
			label += Lang.t("\nОбводы: %s") % Yard.HULLS[hull]
			list.append(act(Lang.t("Другие обводы"), "@turn", "", 0.0, func() -> void:
				q.data.hull = (hull + 1) % (Yard.HULLS.size() if q.size.x < 9.6 else 4)
				q.data.v = 3
				Yard.touch()
				G.say(Lang.t("Обводы: %s. %s") % [Yard.HULLS[q.data.hull], [Lang.t("Шлюпке - круглая скула, большому судну - плоское днище"), Lang.t("Больше груза, медленнее ход"), Lang.t("Быстрее ход, меньше места"), Lang.t("Борта заваливаются внутрь: пузатый трюм и узкая палуба"), Lang.t("Низкий борт, круглая скула, срезанная корма: под вёсла")][q.data.hull]], "ok")))
	if q.v and form in ["rib", "deck", "grate", "keel", "inner", "skin", "cap", "kit"]:
		_o_oars()  # у прочих деталей своё дело главное, вёсла - следом, см. _look
	if q.v and G.player.deck == q.v and form != "rudder":
		# И в румпель не целятся: он тонкий, а лодка качается. Смотришь на него или рядом - берись.
		var fin := _tiller_near(q.v)
		if fin:
			list.push_front(act(Lang.t("За румпель"), "rudder", "", 0.0, func() -> void: q.v.board(fin)))
	if form in ["thwart", "oars", "lock"]:
		label = {"thwart": Lang.t("Банка"), "oars": Lang.t("Вёсла"), "lock": Lang.t("Уключины")}[form]
		if q.v and form != "lock":
			if q.v.rows.is_empty():
				list.append(act(Lang.t("Сесть"), "chair", "", 0.0, func() -> void: G.player.settle("sit", q.xf * Vector3(0, 0.0, 0))))
			else:
				list.append(act(Lang.t("За вёсла"), "oars", "", 0.0, func() -> void: q.v.board(q)))
	if form == "rudder" and q.data.get("tiller", false):
		label = Lang.t("Руль с румпелем")
		if q.v:
			list.append(act(Lang.t("За румпель"), "rudder", "", 0.0, func() -> void: q.v.board(q)))
	if form == "mech":
		Machine.options(self, q)
		return
	if form == "galley":
		Galley.options(self, q)
		return
	if form == "balcony":
		Balcony.options(self, q)
		return
	if form == "turret":
		Turret.options(self, q)
		return
	if form == "leaf":
		label = Lang.t("Дверь бака")
	if form == "port" and q.v and not q.data.has("pane"):
		var real := q.v._real(q)
		var j := q.v.battery.slot_of(real)
		var up: bool = q.data.get("open", false)
		if not j.is_empty() and j.gun:
			label += Lang.t(": пушка выкачена") if Battery.is_out(j.gun) else Lang.t(": пушка закатана")
		list.append(act(Lang.t("Задраить люк") if up else Lang.t("Открыть люк"), "@hand", "take", 0.3, func() -> void: q.v.battery.by_hand(real, not up)))
		if up and not j.is_empty() and j.gun:
			_o_roll(q.v, j.gun)
		return
	if form == "port" and q.data.has("pane"):
		label = Lang.t("Окно каюты")
	elif form in ["port", "leaf"] or q.data.get("door", false):
		# В стене с несколькими входами открывают ту дверь, на которую смотрят.
		var doors := Shaped.doors_of(q.data)
		var i := 0
		if doors.size() > 1:
			var z := (q.xf.affine_inverse() * (hit.position as Vector3)).z
			for k in doors.size():
				if absf(float(doors[k]) - z) < absf(float(doors[i]) - z):
					i = k
		var open: bool = Shaped.ajar(q.data, i) if doors.size() > 1 else q.data.get("open", false)
		var real: Build.Piece = q.v._real(q) if q.v else q
		var bulk: bool = form == "bulk" and real != null
		if bulk and Knock.broke(q.data, i):
			label = Lang.t("Дверь выбита")
			list.append(act(Lang.t("Навесить дверь: досок %d из 2") % mini(2, b.have("plank")), "hammer_stone", "strike", 1.6, func() -> void:
				if b.have("plank") < 2:
					G.say(Lang.t("Нужно 2 доски"), "bad")
					return
				b.spend("plank", 2)
				Knock.fix(real, q.v, i)
				G.snd.at("nail", q.xf.origin)))
			return
		# Засов задвигают изнутри, и открыть его можно только с той же стороны.
		var side := 1 if (q.xf.affine_inverse() * G.player.global_position).x > 0.0 else -1
		var bolt := Knock.bolt(q.data, i) if bulk else 0
		if bolt != 0 and bolt != side:
			label = Lang.t("Дверь заперта изнутри")
			return
		if bolt != 0:
			list.append(act(Lang.t("Отодвинуть засов"), "@hand", "take", 0.3, func() -> void:
				Knock.lock(real, q.v, i, 0)
				G.snd.at("place_wood2", q.xf.origin)))
			return
		list.append(act(Lang.t("Закрыть") if open else Lang.t("Открыть"), "@hand", "take", 0.3, func() -> void:
			if real == null:
				return
			Knock.swing(real, q.v, i, not open)
			G.snd.at("door_close" if open else "door_open", q.xf.origin)))
		if bulk and not open and q.v:
			list.append(act(Lang.t("Запереть на засов"), "@hand", "take", 0.3, func() -> void:
				Knock.lock(real, q.v, i, side)
				G.snd.at("place_wood2", q.xf.origin)))
	if q.item == "mast" and q.data.has("keel") and q.data.get("step", "") != "bow":
		# Навалил у мачты парусину, верёвки и брёвна - выбирай, что делать.
		list.append(act(Lang.t("Оснастить мачту"), "rope", "", 0.0, func() -> void: G.hud.open("rig", q)))
		if hand_id() in ["rope", "sailcloth", "cloth"]:
			list.push_front(list.pop_back())
		label = Lang.t("Мачта\nРядом: брёвен %d, парусины %d, верёвок %d") % [b.have("log"), b.have("sailcloth"), b.have("rope")]
	if q.item == "helm" and q.v and q.v._keeled:
		var link := q.v.helm_link()
		if link != "":
			label += ": " + link
		if link == Lang.t("привод руля не проведён"):
			for iron: bool in [false, true]:
				var need: Dictionary = {"pipe": 3, "gear": 1} if iron else {"rope": 4}
				if need.keys().all(func(k: String) -> bool: return b.count(k) >= int(need[k])):
					list.append(act(Lang.t("Провести тяги к рулю") if iron else Lang.t("Провести канаты к рулю"), "pipe" if iron else "rope", "put", 1.4, func() -> void:
						for k: String in need:
							b.take(k, int(need[k]))
						q.v.link_rudder(q, iron)))
			label += Lang.t(". Нужно 4 верёвки или 3 трубы и шестерня")


var _ask := {"id": -1, "t": 0}


## Киль и шпангоут держат на себе остальное: снимаются со второго нажатия.
func _sure(q: Build.Piece) -> bool:
	if not q.data.get("form", "") in ["keel", "rib"]:
		return true
	return int(_ask.id) == q.data.get("rid", 0) * 1000 + roundi(float(q.data.get("x", 0.0)) * 20.0) and Time.get_ticks_msec() < int(_ask.t)


## Предупредить, сколько на детали держится. Голый шпангоут или киль разбирают сразу: тогда ответ - нет.
func _warn(q: Build.Piece) -> bool:
	_ask = {"id": q.data.get("rid", 0) * 1000 + roundi(float(q.data.get("x", 0.0)) * 20.0), "t": Time.get_ticks_msec() + 5000}
	var s := Yard.ship_of(q)
	var n := 0
	if s:
		n = s.ribs.size() + s.skins.size() + s.decks.size() + s.inner.size() if q.item == "keel" else s.skins.filter(func(p: Build.Piece) -> bool: return absf(p.data.at[0] - q.data.x) < 0.1 or absf(p.data.at[1] - q.data.x) < 0.1).size()
	if n == 0:
		return false
	G.say((Lang.t("На киле держится всё судно: деталей %d. Точно снять? Нажми ещё раз") if q.item == "keel" else Lang.t("На шпангоуте держится обшивка: досок %d. Точно снять? Нажми ещё раз")) % n, "bad")
	dirty = true
	return true


## Неподходящий киль или шпангоут разбивают прямо на месте: доски и палки ложатся рядом.
## Чужая постройка: при свидетелях это проступок, и о нём расскажут соседям.
func _wrong(q: Build.Piece, what := "break", k := 5) -> void:
	G.folk.hole.touch(q, hit.get("position", q.xf.origin))
	if q.v and q.v.folk != "":
		G.folk.culprit.broke(q.v, Hole.hull(q))
	Ruin.hit(q)
	if q.v == null and what == "break":
		G.folk.outcry.deed("hew", hit.get("position", q.xf.origin), q)
	elif q.v == null and what == "fire":
		G.folk.outcry.deed("fire", q.xf.origin, q)
	if q.folk > 0 and not q.data.has("trek") and not q.data.has("jail"):
		G.folk.gossip.spoil(q.xf.origin, what, k)


func _smash(q: Build.Piece, power: float, wear := 1.0) -> void:
	_wrong(q)
	if not _sure(q) and _warn(q):
		return
	_ask.t = Time.get_ticks_msec() + 5000
	_tire(1.4)
	G.player.bag.wear_hand(wear)
	var at: Vector3 = hit.get("position", q.xf.origin)
	G.snd.any("chop", 3, at)
	Fx.burst(at, Color("e3b878"), 10, 2.2)
	q.data.smash = float(q.data.get("smash", 0.0)) + (0.34 if not Hole.hull(q) else 0.14) * power  # обшивка держится крепче прочего
	bar = 1.0 - float(q.data.smash)
	if float(q.data.smash) < 1.0:
		return
	var st := G.build.stack_of(q)
	var xf := q.xf
	G.folk.culprit.wreck(q)
	G.build.spill(q)
	G.build.remove_piece(q)
	if q.v == null:
		Wall.check(q)
	if st.id in ["keel", "rib"]:
		_scrap(st, xf)
	else:
		Scrap.spread(Scrap.of(st), xf, q.size)


## Что остаётся от киля или шпангоута: с каждого бревна четыре доски и три палки, разложенные по длине.
static func _scrap(st: Dictionary, xf: Transform3D) -> void:
	var logs := maxi(1, int(st.get("k", 1)) if st.id == "rib" else roundi((float(st.get("l", 4.0)) - 4.0) / 3.0) + 1)
	var size := G.loose.size_of(st)
	var along := xf.basis.orthonormalized().x if st.id == "keel" else xf.basis.orthonormalized().z
	var span := (size.x if st.id == "keel" else size.z) * 0.8
	G.snd.at("crack", xf.origin)
	Heap.cloud(xf.origin, clampf(span * 0.3, 1.2, 3.4), "place_wood")
	for q: Array in [["plank", logs * 4, 12], ["stick", logs * 3, 6]]:
		var piles := mini(int(q[1]), int(q[2]))
		for i in piles:
			var n := (int(q[1]) + i) / piles
			var o := xf.origin + along * span * ((i + 0.5) / piles - 0.5) + Vector3(G.rng.randf_range(-0.4, 0.4), 0.25 + 0.05 * (i % 3), G.rng.randf_range(-0.4, 0.4))
			G.loose.spawn({"id": q[0], "n": n}, Transform3D(Basis(Vector3.UP, G.rng.randf() * TAU), o), Vector3(0, 0.6, 0))


## На палубе с креном вещь стоит на всём донце, а не отвесно к морю на одном углу.
func _on_deck(id: String) -> void:
	if _plan.has("yard") or not Items.get_def(id).get("part", {}).get("fix", "") in ["table", "bed", "chest", "barrel", "sit", "chair", "bench", "workbench"] or not hit.has("normal"):
		return
	var o: Transform3D = _plan.deck
	var t: Transform3D = o.affine_inverse() * (_plan.xf as Transform3D)
	if (hit.normal as Vector3).dot(o.basis.y) < 0.9 or t.basis.y.y < 0.9:
		return
	var q := o.affine_inverse() * (hit.position as Vector3)
	_plan.xf = o * Transform3D(Basis(Vector3.UP, atan2(-t.basis.x.z, t.basis.x.x)), Vector3(t.origin.x, q.y + float(_plan.size.y) * 0.5, t.origin.z))


## Мебель на своём судне переставляют руками: стол, кровать, пустой сундук, бочка и полка.
static func _moves(q: Build.Piece) -> bool:
	return q.v != null and q.v.folk == "" and (q.fix in ["table", "bed"] or q.fix in ["chest", "barrel"] and (q.data.get("items", []) as Array).is_empty())


## Доску обшивки отрывают не с одного удара: нагель за нагелем. true - отошла. Копится на самой доске, но не в её приметах: по ним
## каждый раз заново меряли бы весь корпус.
func _prised(q: Build.Piece, power: float) -> bool:
	_tire(1.2)
	G.player.bag.wear_hand()
	Fx.burst(hit.get("position", q.xf.origin), Color("e3b878"), 6, 1.4)
	var k := float(q.get_meta("pry", 0.0)) + 0.11 * clampf(power, 0.6, 1.6)
	q.set_meta("pry", k)
	bar = maxf(0.0, 1.0 - k)
	return k >= 1.0


## В лодке не выцеливают банку: стоишь в шаге от пары вёсел - садись, куда бы ни смотрел.
func _o_oars() -> void:
	var v := G.player.deck
	if v == null and target is Vehicle:
		# Качнуло, и под ногами на миг пусто: кто внутри бортов, тот всё равно в лодке.
		var o := (target as Vehicle).global_transform.affine_inverse() * G.player.global_position
		if absf(o.x) < (target as Vehicle)._wide * 0.5 and absf(o.z) < (target as Vehicle)._len * 0.45 and o.y > -0.3 and o.y < 1.6:
			v = target as Vehicle
	if not is_instance_valid(v) or v.rows.is_empty() or G.player.vehicle != null or list.any(func(o: Dictionary) -> bool: return o.n == Lang.t("За вёсла")):
		return
	var here := v.global_transform.affine_inverse() * G.player.global_position
	if not v.rows.any(func(r: Rowing) -> bool: return is_instance_valid(r) and absf(r.position.z - 0.32 - here.z) < (2.2 if v._len < 6.5 else 1.3)):
		return
	var p: Build.Piece = v.rows[v._pair_at(here.z)].piece
	var row := Build.Piece.new()
	row.data = p.data
	row.item = p.item
	row.size = p.size
	row.xf = v.global_transform * p.xf
	list.append(act(Lang.t("За вёсла"), "oars", "", 0.0, func() -> void: v.board(row)))


## Руль, румпель которого рядом со взглядом: копия в осях мира, как у детали под прицелом. null - смотрят не на него.
func _tiller_near(v: Vehicle) -> Build.Piece:
	var eye := G.player.camera.global_position
	var far := eye + G.player.look() * 2.6
	for p in v.sort("form:rudder"):
		if not p.data.get("tiller", false):
			continue
		var t := v.global_transform * p.xf
		var y := Shaped.tiller_at(p.size, p.data)
		var got := Geometry3D.get_closest_points_between_segments(eye, far, t * Vector3(0, y, 0), t * Vector3(float(p.data.get("arm", 0.95)), y, 0))
		if got[0].distance_to(got[1]) > 0.28:
			continue
		var out := Build.Piece.new()
		out.v = v
		out.item = p.item
		out.data = p.data
		out.size = p.size
		out.fix = p.fix
		out.xf = t
		return out
	return null


func _dismantle(q: Build.Piece) -> void:
	if not _sure(q) and _warn(q):
		return
	if q.fix == "lamp":
		Lamps.take(q)
		return
	G.folk.hole.touch(q, hit.get("position", q.xf.origin))
	if q.v == null and q.folk > 0 and hand_id() == "":
		G.folk.outcry.deed("hew", q.xf.origin, q)  # снял руками: чужое всё равно чужое
		if not q.data.has("trek") and not q.data.has("jail"):
			G.folk.gossip.spoil(q.xf.origin, "break", 5)
	Ruin.hit(q)
	var b := G.player.bag
	q = G.build.strip(q, hit.get("position", q.xf.origin))
	var st := G.build.stack_of(q)
	if q.data.has("poly") and q.item == "window" and G.rng.randf() < 0.0:
		st = {}
	G.folk.culprit.wreck(q)
	G.build.spill(q)
	G.build.remove_piece(q)
	if q.data.get("over", false):
		Yard.touch()
		Balcony.shut(q)
	if q.data.get("form", "") == "turret":
		Yard.touch()
		Turret.gone(q)
	if q.data.has("pegs"):
		b.gain({"id": "wedge", "n": int(q.data.pegs)}, q.xf.origin)
	if q.data.has("scaf"):
		Scaffold.touch(int(q.data.scaf))
		if q.data.has("tie"):
			b.gain({"id": "rope", "n": int(q.data.tie)}, q.xf.origin)
	if int(q.data.get("glass", 0)) > 0:
		b.gain({"id": "glass", "n": int(q.data.glass)}, q.xf.origin)
	if q.v == null:
		Wall.check(q)
	b.gain(st, q.xf.origin)


## Пушку у люка накатывают и откатывают руками.
func _o_roll(v: Vehicle, g: Build.Piece) -> void:
	if v.battery.moving(g):
		return
	var out := Battery.is_out(g)
	list.append(act(Lang.t("Откатить пушку") if out else Lang.t("Накатить пушку"), "cannon", "take", 0.8, func() -> void:
		var slot := v.battery.slot_of(g)
		if not slot.is_empty():
			v.battery.leave(slot)  # взялся сам: прежний приказ этой пушке больше не в счёт
		if out:
			g.data.hold = true  # откатил сам - команда без приказа не тронет
		else:
			g.data.erase("hold")
		v.battery.roll(g, not out, Battery.PUSH * 1.2)))


func _o_fixture(q: Build.Piece) -> void:
	var p := G.player
	var b := p.bag
	var id := hand_id()
	match q.fix:
		"table" when q.folk > 0 and Items.get_def(id).has("food"):
			list.append(act(Lang.t("Положить на стол"), id, "put", 0.5, func() -> void:
				var v := G.folk.at(q.xf.origin, 70.0)
				var good := float(Items.get_def(id).food.fill)
				b.use_hand()
				G.loose.drop({"id": id, "n": 1}, q.xf.origin + Vector3(G.rng.randf_range(-0.3, 0.3), q.size.y * 0.5 + 0.12, 0), Vector3.ZERO).set_meta("own", true)
				G.snd.at("place_wood", q.xf.origin, -6.0)
				if not v.is_empty():
					G.folk.warm(v, clampf(good / 45.0, 0.12, 0.8))
					G.folk.feed(v, id, 1)
					G.say(Lang.t("%s: хозяева рады угощению. Люди здесь охотнее пойдут с тобой") % v.name, "ok"), true))
		"table" when q.data.has("mess") and Feast.of(q) != null:
			var f := Feast.of(q)
			label = f.label()
			if f.left() > 0:
				list.append(act(Lang.t("Взять со стола"), "bowl", "take", 0.4, func() -> void:
					var m := f.take()
					if m != "":
						b.gain({"id": m, "n": 1}), true))
		"table" when q.v and Galley.of(q.v) != null and Galley.count(Galley.of(q.v)) > 0:
			var g := Galley.of(q.v)
			label = Lang.t("Стол в кубрике: обед на %d") % Galley.count(g)
			list.append(act(Lang.t("Взять обед"), "bowl", "take", 0.4, func() -> void:
				var m := Galley.serve(g)
				if m != "":
					b.gain({"id": m, "n": 1}), true))
		"chest", "barrel":
			list.append(act(Lang.t("Открыть"), "chest", "take", 0.3, func() -> void:
				if not q.data.has("items"):
					q.data.items = []
				G.snd.at("chest", q.xf.origin, -4.0)
				if q.data.has("klad"):
					Treasure.opened(q)
				G.hud.open("chest", q)))
		"workbench", "loom", "rack", "quern", "anvil":
			list.append(act(Lang.t("Работать"), q.item, "", 0.0, func() -> void: G.hud.open("craft", q.fix)))
		"bed", "sling":
			list.append(act(Lang.t("Лечь спать"), "bed", "", 0.0, func() -> void: G.game.sleep(q)))
		"sit":
			list.append(act(Lang.t("Сесть"), q.item, "", 0.0, func() -> void: p.settle("sit", q.xf * Vector3(0, 0.46 - q.size.y * 0.5, 0))))
		"lamp":
			Lamps.options(self, q)
		"sign":
			var text: String = q.data.get("text", "")
			label = text if text != "" else Lang.t("Пустая табличка")
			list.append(act(Lang.t("Написать"), "sign", "", 0.0, func() -> void: G.hud.open("sign", q)))
		"helm":
			if q.v == null:
				_o_launch(q)
			else:
				list.append(act(Lang.t("За штурвал"), "helm", "", 0.0, func() -> void: q.v.board(q)))
				if q.v.still():
					list.append(act(Lang.t("Поставить на якорь") if not q.v.moored else Lang.t("Поднять якорь"), "anchor", "", 0.0, func() -> void:
						var wait := G.folk.parcel.warn(q.v) if q.v.moored else ""
						if wait != "":
							G.say(wait, "bad")
							return
						if not G.folk.seize.stops(q.v):
							wait = Weigh.order(q.v, q.v.moored)
							if wait != "":
								G.say(wait)))
		"trough":
			if Items.get_def(id).has("food") or id == "fiber":
				list.append(act(Lang.t("Насыпать корм"), id, "put", 0.4, func() -> void:
					q.data.full = true
					q.data.feed = float(q.data.get("feed", 0.0)) + 1.0
					b.use_hand()
					G.build.touch_region(q), true))
			label += ": " + (Lang.t("есть корм") if q.data.get("full", false) else Lang.t("пусто, положи еду или траву"))
		"wellhead":
			label = Lang.t("Колодец")
			if q.item == "well":
				if not Well.wet(q.xf.origin - Vector3(0, 1.0, 0)):
					label = Lang.t("Колодец: под ним нет воды. Поставь его над ямой, вырытой до воды")
					return
			if id == "bucket":
				list.append(act(Lang.t("Набрать ведро"), "bucket_water", "take", 1.4, func() -> void:
					b.use_hand()
					b.gain({"id": "bucket_water", "n": 1})
					G.snd.any("creak", 3, q.xf.origin, -8.0)
					G.snd.at("splash1", q.xf.origin - Vector3(0, 1.5, 0), -4.0)))
			elif id == "bowl":
				list.append(act(Lang.t("Набрать миску"), "water_bowl", "take", 1.0, func() -> void:
					b.use_hand()
					b.gain({"id": "water_bowl", "n": 1})
					G.snd.at("splash1", q.xf.origin, -6.0)))
			list.append(act(Lang.t("Попить из ведра"), "@drop", "take", 1.1, func() -> void:
				p.drink(30.0)
				G.snd.any("creak", 3, q.xf.origin, -10.0), true))
		"pump":
			var l := G.world.column(q.xf.origin.x, q.xf.origin.z)
			var ok: bool = float(l.table) > q.xf.origin.y - 14.0
			if not ok:
				label += Lang.t(": вода слишком глубоко")
			elif id == "bucket":
				list.append(act(Lang.t("Набрать ведро"), "bucket_water", "take", 0.9, func() -> void:
					b.use_hand()
					b.gain({"id": "bucket_water", "n": 1})
					G.snd.at("splash1", q.xf.origin, -6.0)))
			else:
				list.append(act(Lang.t("Попить"), "@drop", "take", 0.8, func() -> void: p.drink(22.0), true))
		"beehive":
			var day: int = q.data.get("day", G.sky.day())
			q.data.day = day
			if G.sky.day() - day >= 2 and G.sky.season() != 3:
				list.append(act(Lang.t("Взять мёд"), "honey", "take", 0.8, func() -> void:
					b.gain({"id": "honey", "n": 2})
					b.gain({"id": "wax", "n": 1})
					q.data.day = G.sky.day()
					G.snd.at("bee", q.xf.origin)
					if not p.hands.lit():
						p.hurt(6.0, Lang.t("искусали пчёлы"))
						G.say(Lang.t("Пчёлы жалят: с факелом спокойнее"))))
			else:
				label += Lang.t(": мёд ещё копится")
		"cannon":
			var g: Build.Piece = q.v._real(q) if q.v else null
			var j := q.v.battery.slot_of(g) if g else {}
			var fit: bool = j.is_empty() or q.v.battery.ready(j)
			if not fit:
				label += Lang.t(": закатана, люк открыт") if j.port.data.get("open", false) else Lang.t(": закатана, люк задраен")
				if not j.port.data.get("open", false):
					list.append(act(Lang.t("Открыть люк"), "@hand", "take", 0.3, func() -> void: q.v.battery.by_hand(j.port, true)))
			if q.data.get("load", false):
				if fit: list.append(act(Lang.t("Выстрелить"), "cannon", "strike", 0.5, func() -> void:
					q.data.load = false
					var m := q.v.battery.lay.barrel(g) if g else Gunlaying.mouth(q.xf, Gunlaying.aim_of(q))
					G.snd.at("boom", m[0], 6.0)
					p.shake(0.8)
					G.folk.cannonade.muzzle(m[0], m[1])
					Shot.fire(m[0], m[1] * Gunlaying.SPEED, "ball", 260.0, null).mine = true
					if q.v:
						RaftGun.recoil(q.v, q.xf.origin, m[1])
					if g:
						q.v.battery.recoil(g)))
			elif b.count("gunpowder") >= 2 and b.count("stone") >= 1:
				list.append(act(Lang.t("Зарядить"), "gunpowder", "put", 1.0, func() -> void:
					b.take("gunpowder", 2)
					b.take("stone", 1)
					q.data.load = true
					G.snd.at("metal", q.xf.origin)))
			else:
				label += Lang.t(": нужны 2 пороха и камень")
			var held: bool = g != null and Gunlaying.mine.get("g") == g
			if g and fit and not held and q.v.battery.lay.room(g) != Vector3.ZERO:
				list.append(act(Lang.t("Навести"), "@hand", "take", 0.3, func() -> void: Gunlaying.take(q.v, g)))
			if held:
				label += Gunlaying.note()
				list.append(act(Lang.t("Хватит наводить"), "@down", "", 0.0, Gunlaying.leave))
			if not j.is_empty() and j.port.data.get("open", false):
				_o_roll(q.v, g)


## Стройка ждёт решения игрока: без лесов дальше никак.
func _o_yard() -> void:
	var y := G.folk.squad.yard
	label += "\n" + y.ask_text()
	list.append(act(Lang.t("Продолжить с лесами"), "hammer", "", 0.0, func() -> void: G.say(y.with_woods(), "ok")))
	list.append(act(Lang.t("Отменить стройку"), "hammer", "", 0.0, func() -> void: G.say(y.quit(), "ok")))


## Леса сами не разбирают: велеть это можно и у судна, и у самих лесов, хоть судно уже на воде.
func _o_woods(q: Build.Piece) -> void:
	if not q.data.has("scaf"):
		if not Scaffold.around(q):
			return
		if not Scaffold.blocking(Yard.ship_of(q)).is_empty():
			label += Lang.t("\nСпуску мешают леса: вели их разобрать")
	var sq := G.folk.squad
	if not sq.mates.is_empty() and not sq.mates.all(func(m: Dictionary) -> bool: return m.job == "unscaf"):
		list.append(act(Lang.t("Отряду: разобрать леса"), "hammer", "", 0.0, func() -> void:
			var bad := Scaffold.unlay(sq)
			if bad == "":
				sq.only = []
				sq.order({}, "unscaf", true)
			G.say(bad if bad != "" else "%s: %s" % [sq.word(), Squad.JOBS.unscaf], "bad" if bad != "" else "ok")))


func _o_launch(q: Build.Piece) -> void:
	var d := Slip.survey(q.id)
	if not d.is_empty() and not (d.rails as Array).is_empty() and not (d.props as Array).is_empty():
		label += Lang.t("\nСтоит на стапеле: выбей подпорки, их %d") % (d.props as Array).size()
		return
	_o_woods(q)
	if q.data.has("scaf"):
		return
	var go := act(Lang.t("Спустить"), "helm" if q.item == "helm" else hand_id(), "put", 0.8, func() -> void: Vehicle.launch(q))
	list.append(go if q.item == "helm" or _shore(q.xf.origin) else Rank.small(go))


## Есть ли рядом вода, куда спускать. Дом посреди деревни веслом на воду не столкнуть.
func _shore(at: Vector3) -> bool:
	for i in 24:
		var o := at + Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0)) * (4.0 + 5.0 * (i / 8))
		if G.world.water_level(o.x, o.z) > -900.0:
			return true
	return false


# --- примерка и установка


func _o_place(h: Dictionary, def: Dictionary) -> void:
	if Lamps.has(h.id):
		Lamps.place(self, h)
		return
	var p := G.player
	var at: Vector3 = hit.position
	var n: Vector3 = hit.normal
	if def.has("onfire"):
		if not target is Fire:
			label += Lang.t(". Ставится на костёр или очаг")
		return
	if def.has("fire") and hit.collider is Vehicle and not (hit.collider as Vehicle).is_raft():
		label = Lang.t("На палубе открытый огонь не разводят: поставь камбуз")
		return
	if def.has("fire"):
		if Oven.built(def.fire) and n.y > 0.7 and not target is Fire:
			list.append(act(Lang.t("Повернуть"), "@turn", "", 0.0, func() -> void: turn = fposmod(turn + 45.0, 360.0)))
			var o := Oven.plan(def.fire, at, p.yaw + deg_to_rad(turn))
			_show_ghost(def.m, o.xf, Vector3.ONE, o.bad == "")
			label = o.bad if o.bad != "" else o.why
			list.push_front(act(Lang.t("Поставить"), h.id, "put", 0.6, func() -> void:
				if o.bad != "":
					G.say(o.bad, "bad")
					return
				var f := G.fires.make((o.xf as Transform3D).origin, def.fire, (o.xf as Transform3D).basis.get_euler().y)
				f.made = h.get("of", "")
				if hit.get("collider") is Vehicle:
					f.ride(hit.collider)
				f.hole = o.hole
				f.rebuild()
				f._survey()
				p.bag.use_hand()
				Heap.cloud(f.global_position, 1.2, "place_stone")))
			return
		if n.y > 0.7 and not target is Fire:
			_show_ghost(def.m, Transform3D(Basis(Vector3.UP, p.yaw + deg_to_rad(turn)), at), Vector3.ONE, true)
			list.append(act(Lang.t("Повернуть"), "@turn", "", 0.0, func() -> void: turn = fposmod(turn + 45.0, 360.0)))
			list.push_front(act(Lang.t("Поставить"), h.id, "put", 0.5, func() -> void: _new_fire(at, def.fire)))
		return
	if target is Fire and h.id in ["stick", "stone"]:
		return
	var raw_use: bool = h.id in ["stick", "stone"] and not list.is_empty()
	var loose := can_lay(def)
	if loose and target is SitePile:
		_o_lay(h, def, raw_use)
		return
	_plan = G.build.plan(h, hit, p.yaw, turn, tilt, free, pose, assist)
	if _plan.get("target") and (_plan.target as Build.Piece).v:
		_plan.deck = (_plan.target as Build.Piece).v.global_transform  # где судно было, когда сюда смотрели
		_on_deck(h.id)
	if not _plan.has("yard") and def.part.get("ship", false):
		if h.id != "rope":
			label = Items.title(h.id) + Lang.t(": нужно судно на киле")
		return
	_plan_bad = G.build.check(h, _plan)
	var real: bool = def.part.get("real", false)
	var xf: Transform3D = _plan.xf
	var sz: Vector3 = _plan.size
	if _plan.has("yard") and not _plan.has("data"):
		_ghost.visible = false
	elif _plan.has("mesh"):
		_show_ghost("", xf, Vector3.ONE, _plan_bad == "")
		_ghost.mesh = _plan.mesh
	elif real:
		var off := Vector3.ZERO if def.part.mesh in Build.MID else Vector3(0, -sz.y * 0.5, 0)
		_show_ghost(def.part.mesh, xf * Transform3D(Basis.IDENTITY, off), Vector3.ONE, _plan_bad == "")
	else:
		var m: String = def.part.mesh + ("0" if def.part.has("vary") else "")
		_show_ghost(m, xf, sz, _plan_bad == "")
	var name := Lang.t("Строить") if not real else Lang.t("Поставить")
	if _plan.has("data"):
		name = {"skin": Lang.t("Обшить"), "inner": Lang.t("Обшить"), "deck": Lang.t("Настелить"), "trim": Lang.t("Прибить"), "port": Lang.t("Врезать люк"), "hang": Lang.t("Закинуть"), "bag": Lang.t("Заткнуть"), "ballast": Lang.t("Уложить"), "rudder": Lang.t("Навесить"), "balcony": Lang.t("Пристроить"), "turret": Lang.t("Пристроить"), "cap": Lang.t("Прибить")}.get(_plan.data.get("form", ""), Lang.t("Поставить"))
	var a := act(name, h.id, "put", 0.34, _place, true)
	if _plan_bad != "" and target is StaticBody3D and (target as StaticBody3D).collision_layer & G.LAYER_TREE:
		# В дерево и в валун деталь не воткнуть, сколько её ни крути: остаются дела с ними самими.
		_ghost.visible = false
		label = FloraDefs.LIST[G.flora.by_body(target, hit.shape).k].n if not G.flora.by_body(target, hit.shape).is_empty() else label
		if loose:
			list.append(_lay_act(h, def, "@down"))
		return
	if _plan_bad != "":
		a.off = _plan_bad
	if raw_use:
		list.append(a)
	else:
		list.push_front(a)
	if loose:
		list.insert(mini(list.find(a) + 1, list.size()), _lay_act(h, def, "@down"))
	if _plan.has("yard") and _plan.get("data", {}).get("form", "") in ["skin", "deck", "inner", "trim"] and _plan_bad == "":
		var skin: bool = _plan.data.form != "deck"
		if not (skin and int(_plan.data.side) == 0):
			list.append(act(Lang.t("Весь пояс") if skin else Lang.t("Весь пролёт"), h.id, "put", 0.8, _place_run))
		_o_mode()
		if _plan.has("beak"):
			list.append(act(Lang.t("Стена: %s") % (Lang.t("дугой") if Yard.beak_round else Lang.t("прямая")), "@tilt", "", 0.0, func() -> void: Yard.beak_round = not Yard.beak_round))
			list.append(act(Lang.t("Проём для двери: %s") % (Lang.t("да") if Yard.beak_door else Lang.t("нет")), "@tilt", "", 0.0, func() -> void: Yard.beak_door = not Yard.beak_door))
		label = Items.title(h.id) + "\n" + str(_plan.why) + Lang.t("\nУйдёт досок: %d, клиньев: %d") % [int(_plan.cost), int(_plan.cost)]
		return
	if h.id in Rig.SOFT:
		label = _plan_bad if _plan_bad != "" else Items.title(h.id)
		return
	list.append(act(Lang.t("Повернуть"), "@turn", "", 0.0, func() -> void: turn = fposmod(turn + (15.0 if free else 90.0 if _plan.target else 45.0), 360.0)))
	if _plan.has("yard"):
		if h.id in ["plank", "plank_dark", "beam", "log", "log_clean", "log_birch"]:
			_o_mode()
			if Yard.mode_now() in ["balcony", "rail"] and Yard.place != "beam":
				Balcony.modes(self, Yard.mode_now() == "rail")
			elif Yard.mode_now() == "turret" and Yard.place != "beam":
				Turret.modes(self)
		if h.id in ["rib", "mast"]:
			list.append(act(Lang.t("Ровно") if Yard.snap else Lang.t("Свободно"), "@free", "", 0.0, func() -> void: Yard.snap = not Yard.snap))
		label = _plan_bad if _plan_bad != "" else Items.title(h.id) + "\n" + str(_plan.get("why", ""))
		return
	if not real:
		list.append(act(Mason.POSE[pose], "@pose:%d" % pose, "", 0.0, func() -> void: pose = Mason.next_pose(pose, sz)))
		list.append(act(Lang.t("Наклон %d°") % int(Build.TILTS[tilt]) if tilt else Lang.t("Наклон"), "@tilt:%d" % int(Build.TILTS[tilt]), "", 0.0, func() -> void: tilt = (tilt + 1) % Build.TILTS.size()))
	list.append(act(Lang.t("Помощник") if assist and not free else Lang.t("По соседям") if not free else Lang.t("Свободно"), "@snap:%d" % (0 if assist and not free else 1 if not free else 2), "", 0.0, func() -> void:
		# По кругу: помощник, простое прилегание, свободно.
		if free:
			free = false
			assist = true
		elif assist:
			assist = false
		else:
			free = true))
	if _plan_bad != "":
		label = _plan_bad
	elif not raw_use:
		label = Items.title(h.id)
		if _plan.has("why"):
			label += "\n" + str(_plan.why)
		var pegs := pegs_for(h.id)
		if pegs > 0:
			var have := p.bag.have("wedge")
			label += "\n" + (Lang.t("Клиньев: %d, уйдёт %d") % [have, pegs] if have >= pegs else Lang.t("Клиньев нет, уйдёт гвоздей: %d") % pegs if p.bag.have("nails") >= pegs else Lang.t("Нужны клинья: %d") % pegs)


## Что можно класть свободно: сырьё и детали, но не мебель и не судовые части, у которых своё место.
static func can_lay(def: Dictionary) -> bool:
	return not def.part.get("real", false) and not def.get("shape", false) and not def.part.get("ship", false)


## Тушу кладут на землю или на пол бережно, там её и разделывают.
func _o_carcass(h: Dictionary) -> void:
	var at: Vector3 = hit.position
	var yaw := G.player.yaw + PI * 0.5 + deg_to_rad(turn)
	var size := Lay.heap_size(h)
	_show_ghost("p_beam", Transform3D(Basis(Vector3.UP, yaw + PI * 0.5), at + Vector3(0, size.y * 0.5, 0)), size, true)
	list.push_front(act(Lang.t("Положить"), "carcass", "put", 0.5, func() -> void:
		var bag := G.player.bag
		if bag.hand().get("id", "") != "carcass":
			return
		G.fauna.lay(bag.hand(), at + Vector3(0, 0.05, 0), yaw)
		bag.slots[bag.sel] = {}
		bag.touch()
		G.snd.at("thud", at, -8.0)))
	list.append(act(Lang.t("Повернуть"), "@turn", "", 0.0, func() -> void: turn = fposmod(turn + 45.0, 360.0)))


## На плот и на палубу ставят что угодно - руду, глину, бочонок, инструмент: стопка из руки ложится кучкой и едет вместе с судном.
func _o_load(h: Dictionary, def: Dictionary) -> void:
	if def.has("part") and can_lay(def) or h.id == "boulder":
		return
	var v := hit.collider as Vehicle
	var q := Lay.load_plan(h, hit, G.player.yaw, turn)
	var a := act(Lang.t("Положить"), h.id, "put", 0.4, func() -> void:
		var bag := G.player.bag
		if bag.hand().get("id", "") != h.id or not is_instance_valid(v) or v.lost:
			return
		v.attach("lashed", q.xf, q.size, {"st": bag.hand().duplicate(true), "ropes": 0})
		bag.slots[bag.sel] = {}
		bag.touch()
		_tire(0.3)
		G.snd.at("place_stone" if Items.weight({"id": h.id, "n": 1}) > 1.5 else "place_wood2", (q.xf as Transform3D).origin, -4.0))
	if def.has("tool") or def.has("part") or def.has("fire") or def.has("onfire") or h.id in ["rope", "paddle", "map", "book", "firewood", "coal", "charcoal"] or def.has("food") or list.size() > 0 and str(list[0].n) != Lang.t("Сесть") and not v.is_raft():
		list.append(Rank.low(a))
		return
	_show_ghost("p_beam", q.xf, q.size, true)
	list.push_front(a)
	label = "%s%s" % [Items.title(h.id), " ×%d" % int(h.n) if int(h.get("n", 1)) > 1 else ""]


## Положить свободно: призрак показывает место, вещь ляжет сама по себе и ни к чему не крепится.
func _o_lay(h: Dictionary, def: Dictionary, raw_use: bool) -> void:
	_plan = {}
	var one := h.duplicate()
	one.n = 1
	var q := Lay.plan(one, hit, G.player.yaw, turn)
	var on := hit.get("collider") as Vehicle
	var a := _lay_act(h, def, h.id)
	_show_ghost(str(def.part.mesh) + ("0" if def.part.has("vary") else ""), q.xf, q.size, not q.has("bad"))
	if raw_use:
		list.append(a)
	else:
		list.push_front(a)
	list.append(act(Lang.t("Повернуть"), "@turn", "", 0.0, func() -> void: turn = fposmod(turn + 45.0, 360.0)))
	label = Items.title(h.id) + "\n" + (str(q.bad) if q.has("bad") else Lang.t("В кучу деревни: пойдёт на новый дом") if q.has("heap") else Lang.t("Жители унесут это на стройку") if on == null and Gifts.wants(h.id, (q.xf as Transform3D).origin) else Lang.t("Ляжет свободно, без клиньев"))


## Бочонок, тюк, ящик с плеча: стоймя туда, куда смотришь, на землю или на палубу.
func _o_set(h: Dictionary) -> void:
	var q := Lay.plan(h, hit, G.player.yaw, turn)
	var m: Mesh = Props.mesh(h.id) if Props.has(h.id) else G.mesh(Items.get_def(h.id).get("m", h.id))
	var box := m.get_aabb()
	var k: Vector3 = (q.size as Vector3) / box.size
	_ghost.mesh = m
	_ghost.global_transform = Transform3D((q.xf as Transform3D).basis * Basis.from_scale(k * 1.004), q.xf * (-(box.position + box.size * 0.5) * k))
	_ghost_mat.albedo_color = Color(0.72, 1.0, 0.55, 0.42)
	_ghost.visible = true
	list.push_front(act(Lang.t("Поставить"), h.id, "put", 0.5, func() -> void:
		var bag := G.player.bag
		var st := bag.hand()
		if st.get("id", "") != h.id or hit.is_empty():
			return
		var on := hit.get("collider") as Vehicle
		var one := st.duplicate(true)
		one.n = 1
		var way := Lay.plan(one, hit, G.player.yaw, turn)
		if way.has("bad"):
			G.say(way.bad, "bad")
			return
		Lay.put(one, way, on)
		bag.use_hand()
		G.snd.at("place_wood2", G.player.global_position + G.player.look(), -3.0), true))
	list.append(act(Lang.t("Повернуть"), "@turn", "", 0.0, func() -> void: turn = fposmod(turn + 45.0, 360.0)))
	label = "%s\n%s" % [Ration.title(h) if Cargo.is_cargo(h.id) else Items.title(h.id), Cargo.note(h)]


## «Положить» действует сразу, даже когда на большой кнопке «Строить»: место считается в тот миг, когда рука опустилась.
func _lay_act(h: Dictionary, def: Dictionary, pic: String) -> Dictionary:
	return act(Lang.t("Положить"), pic, "put", 0.34, func() -> void:
		var bag := G.player.bag
		if bag.hand().get("id", "") != h.id or hit.is_empty():
			return
		var one := bag.hand().duplicate()
		one.n = 1
		var q := Lay.plan(one, hit, G.player.yaw, turn)
		if q.has("bad"):
			G.say(q.bad, "bad")
			return
		Lay.put(one, q, hit.get("collider") as Vehicle)
		bag.use_hand()
		_tire(0.2)
		G.snd.at("place_wood" if def.part.stuff == "wood" else "place_wood2" if def.part.stuff in ["thatch", "cloth"] else "place_stone", (q.xf as Transform3D).origin, -3.0)
		G.hud.tips.did("place"), true)


func _show_ghost(m: String, xf: Transform3D, s: Vector3, ok: bool) -> void:
	_ghost.mesh = G.mesh(m)
	_ghost.global_transform = Transform3D(xf.basis.orthonormalized() * Basis.from_scale(s * 1.004), xf.origin)
	_ghost_mat.albedo_color = Color(0.72, 1.0, 0.55, 0.42) if ok else Color(1.0, 0.35, 0.28, 0.42)
	_ghost.visible = true


func _place() -> void:
	var p := G.player
	var h := p.bag.hand()
	if h.is_empty() or _plan.is_empty():
		return
	if _plan_bad != "":
		G.say(_plan_bad, "bad")
		return
	var d := Items.get_def(h.id)
	var xf: Transform3D = _plan.xf
	var tg: Build.Piece = _plan.target
	if tg and tg.v and _plan.has("deck"):
		xf = tg.v.global_transform * (_plan.deck as Transform3D).affine_inverse() * xf  # пока махали рукой, палубу качнуло
	var data: Dictionary = (_plan.get("data", {}) as Dictionary).duplicate(true)
	var cost := int(_plan.get("cost", 1))
	var pegs := pegs_for(h.id)
	if pegs > 0:
		# Железные гвозди берём, только если клиньев нет: держат крепче, но дороже.
		if p.bag.spend("wedge", pegs):
			data.pegs = pegs
		elif p.bag.spend("nails", pegs):
			data.nail = true
		else:
			G.say(Lang.t("Нужны клинья: %d. Нож режет их из палки, по шесть") % pegs, "bad")
			return
		G.snd.at("nail", xf.origin, -4.0)
	if h.has("of"):
		data.of = h.of
	if h.id == "cannon" and tg and tg.v and tg.v.is_raft():
		data.kg = RaftGun.KG
	if h.has("x") and d.part.get("fix", "") == "lamp":
		data.left = clampf(float(h.x) / float(d.burn), 0.0, 1.0)
	if d.part.get("fix", "") == "lamp":
		data.on = true
	for id: String in _plan.get("extra", {}):
		p.bag.spend(id, int(_plan.extra[id]))
	for q: Build.Piece in _plan.get("swap", []):
		Yard.drop(q, tg.v if tg else null)
	if h.id in Rig.SOFT:
		var host: Rig = tg.v.rig if tg.v else G.build.rig
		data.mast = Rig.rid_of(tg.v._real(tg) if tg.v else tg)
		data.rid = Rig.fresh()
		host.put(h.id, (host.get_parent() as Node3D).global_transform.affine_inverse() * xf, _plan.size, data)
	elif tg and tg.v:
		tg.v.attach(h.id, xf, _plan.size, data)
	else:
		var got := G.build.add(h.id, xf, _plan.size, data)
		Camp.placed(got, data)
	if _plan.has("yard"):
		Yard.placed(h.id, data, tg)
	var stuff: String = d.part.stuff
	G.snd.at("place_wood" if stuff == "wood" else "metal" if stuff == "metal" else "place_wood2" if stuff in ["thatch", "cloth"] else "place_stone", xf.origin, -1.0)
	Fx.dust(xf.origin - Vector3(0, _plan.size.y * 0.4, 0), 0.3)
	_spend(h.id, cost)
	if _plan.has("yard"):
		_tire(0.3 * cost)
		if float(_plan.get("left", 0.0)) > 0.4:
			p.bag.gain({"id": h.id, "n": 1, "l": snappedf(float(_plan.left), 0.05)}, xf.origin)
		G.hud.tips.did("yard" if data.has("form") else "camp")
		_plan = {}
		G.game.taught("build", h.id, xf.origin)
		return
	# Лишний конец отпилен по месту: длинный обрезок ещё пригодится.
	var full: float = h.get("l", d.part.size.x)
	if d.part.stuff == "wood" and not d.part.get("real", false) and full - float(_plan.size.x) > 0.4:
		p.bag.gain({"id": h.id, "n": 1, "l": snappedf(full - float(_plan.size.x), 0.05)}, xf.origin)
	_tire(0.3)
	G.hud.tips.did("place")
	_plan = {}
	G.game.taught("build", h.id, xf.origin)


## Кнопка режима: что делаем из этих досок или балок.
func _o_mode() -> void:
	list.append(act(Lang.t("Режим: ") + str(Yard.MODE_NAME[Yard.mode_now()]).to_lower(), "@turn", "", 0.0, Yard.next_mode))


## Сначала из руки, потом из рюкзака.
func _spend(id: String, n: int) -> void:
	var b := G.player.bag
	var k := mini(n, int(b.hand().get("n", 0)))
	b.use_hand(k)
	if n > k:
		b.spend(id, n - k)


## Пояс от носа до кормы или весь пролёт палубы: сколько хватит досок и клиньев.
func _place_run() -> void:
	if _plan.is_empty() or _plan.get("target") == null:
		return
	var id := hand_id()
	var tg: Build.Piece = _plan.target
	var all := Yard.run(_plan, tg)
	var done := 0
	var bag := G.player.bag
	for q in all:
		var c := int(q.cost)
		if bag.have(id) < c:
			break
		var data: Dictionary = q.data
		if bag.spend("wedge", c):
			data.pegs = c
		elif bag.spend("nails", c):
			data.nail = true
		else:
			G.say(Lang.t("Кончились клинья: нож режет их из палки"), "bad")
			break
		if tg.v:
			tg.v.attach(id, q.xf, q.size, data)
		else:
			G.build.add(id, q.xf, q.size, data)
		_spend(id, c)
		done += 1
		var at: Vector3 = (q.xf as Transform3D).origin
		G.tree.create_timer(0.07 * done).timeout.connect(func() -> void:
			G.snd.at("nail", at, -4.0)
			Fx.dust(at, 0.4))
	Yard.touch()
	_plan = {}
	if done == 0:
		G.say(Lang.t("Не хватает досок"), "bad")
	else:
		_tire(0.5 * done)
		G.hud.tips.did("yard")


## Чем крепить: бревно на бревно - два клина, доска к чему угодно - один. На землю и на камень кладут так.
func pegs_for(id: String) -> int:
	if _plan.has("yard"):
		return int(_plan.get("cost", 1)) if _plan.get("data", {}).get("form", "") in ["skin", "deck", "inner", "trim", "port", "bulk", "balcony", "turret", "cap"] else 0
	var d := Items.get_def(id)
	var tg: Build.Piece = _plan.get("target")
	if tg == null or tg.stuff != "wood" or not d.has("part") or d.part.stuff != "wood" or d.part.get("real", false) or id in Rig.SOFT:
		return 0
	return 2 if d.part.get("round", false) or id == "beam" else 1


## Окно, ставни, дверь: ощупать проём и вставить точно по нему.
func _o_fit(def: Dictionary) -> void:
	var p := G.player
	if _hole_t < 0.0:
		_hole_t = 0.35
		_hole = G.build.probe_hole(p.eye(), p.look(), def.fit == "door")
	if _hole.has("bad"):
		label = _hole.bad
		return
	var s: Vector2 = _hole.hi - _hole.lo
	label = Lang.t("Проём %s × %s м") % [G.fmt(s.x), G.fmt(s.y)]
	list.append(act(Lang.t("Вставить"), def.id, "put", 0.7, func() -> void:
		if not _hole.has("poly"):
			return
		G.build.add_fit(def.id, _hole)
		p.bag.use_hand()
		G.snd.at("glass" if def.id == "window" else "place_wood", (_hole.xf as Transform3D).origin)
		_hole = {"bad": ""}
		G.hud.tips.did("fit")))


# --- звери и люди


func _o_creature(c: Creature) -> void:
	c.options(self)


## Игрок сидит в шлюпке и смотрит на своего гребца: приказ ему - следом за «Встать», но не на главной. Главную жмёт и короткое касание
## мира, а смотрят тут на спины гребцов всё время.
func _o_rower() -> void:
	var q := Rowers.seen(G.player.eye(), G.player.look(), REACH + 1.0)
	if q == null or angler.busy():
		return
	var b := q.brain as Mate
	label = b.label(q) + ("\n" + label if label != "" else "")
	var n := list.size()
	Rowers.offer(self, b.s, b.m)
	var own := list.slice(n)
	list.resize(n)
	var at := 0
	for i in n:
		if list[i].key == "Встать":
			at = i + 1
	for i in own.size():
		list.insert(at + i, Rank.low(own[i]))


func _o_person(q: Person) -> void:
	label = q.title()
	if q.brain:
		var own := q.brain.label(q)
		label = own if own != "" else label
		if q.brain.options(self, q):
			_o_blow(q)
			return
	G.folk.trial.options(self, q)
	Fare.offer(self, q)
	list.append(act(Lang.t("Поговорить"), "@talk", "", 0.0, func() -> void: G.hud.open("talk", q)))
	_o_blow(q)


## Ударить можно любого взрослого: жителя, моряка, стражника, своего. Нет в руке ничего острого - кулаком.
## Кнопка малая, чтобы не задеть вместо разговора; с тем, кто сам лезет в драку, - первая.
func _o_blow(q: Person) -> void:
	if q.kid or q.dead or list.any(func(o: Dictionary) -> bool: return o.get("foe", false)):
		return
	var armed: bool = hand_tool().get("dmg", 0.0) > 8.0 and hand_kind() in ["axe", "spear", "knife"]
	var a := act(Lang.t("Ударить") if armed else Lang.t("Ударить кулаком"), hand_id() if armed else "@hand", "chop" if armed else "strike", 0.7 if armed else 0.55, func() -> void: _blow(q, armed))
	a.foe = true
	if q._angry > 0.0:
		list.push_front(a)
	else:
		list.append(Rank.small(a))


const FIST := 6.0


## Пока рука летела, человек мог отойти: дальше вытянутой руки - мимо.
func _blow(q: Person, armed: bool) -> void:
	_tire(1.5)
	if not is_instance_valid(q) or q.dead:
		return
	var p := G.player
	var to := q.global_position - p.global_position
	if Vector2(to.x, to.z).length() > REACH + 0.6:
		G.snd.ui("swing", -9.0)
		return
	if armed:
		p.bag.wear_hand()
	q.hurt(float(hand_tool().get("dmg", FIST)) if armed else FIST, p.global_position, p)


const HEAD := 1.6  # во сколько раз сильнее удар в голову


## Удар по зверю. Пока топор летел, зверь мог сдвинуться, а под удар - встать другой: бьём того, кто перед нами.
func strike(c: Creature) -> void:
	var p := G.player
	var a := p.eye()
	var b := a + p.look() * (REACH + 0.5)
	_tire(2.0)
	var now := G.fauna.aimed(a, p.look(), REACH + 0.5, false)
	if now == null and is_instance_valid(c) and not c.dead and c.global_position.distance_to(p.global_position) < REACH + c.length() * 0.5:
		now = c
	if now == null:
		G.snd.ui("swing", -9.0)
		return
	p.bag.wear_hand()
	var on_head := now.at_head(a, b)
	var at := Vector3.INF
	if on_head:
		at = now.head()
	now.hurt(float(hand_tool().get("dmg", 5.0)) * (HEAD if on_head else 1.0), p.global_position, p, at)


## В открытом море: окликнуть торговца или метнуть копьё в морского зверя.
func _o_sea() -> void:
	var s := G.folk.seas.hail()
	if s and s.v != G.player.deck:
		label = Lang.t("Торговое судно")
		list.append(act(Lang.t("Окликнуть"), "@talk", "", 0.0, s.talk))
		if G.folk.fleet.of(G.player.deck) != null and not s.robbed:
			list.append(act(Lang.t("Напасть..."), "knife_iron", "", 0.0, PlunderPage.open.bind(s.v)))
	if hand_kind() == "spear":
		for b in G.folk.seas.beasts:
			if is_instance_valid(b):
				var to := b.global_position - G.player.eye()
				if to.length() < 22.0 and to.normalized().dot(G.player.look()) > 0.7:
					label = b.title()
					list.append(act(Lang.t("Метнуть копьё"), hand_id(), "stab", 1.0, func() -> void:
						var from := G.player.eye() + G.player.look() * 0.6
						Shot.fire(from, G.player.look() * 26.0, "arrow", 55.0, G.player)
						_tire(2.0)
						G.player.bag.wear_hand()))
					return


func _o_vehicle(v: Vehicle) -> void:
	var q := v.piece_at(hit.shape)
	if q:
		_o_piece(q)
	if label == "":
		label = Lang.t("Судно")
	_o_aboard(v)
	if v.water > 0.02:
		label += Lang.t(". Воды в трюме: %d %s") % [int(v.water * 80.0), G.plural(int(v.water * 80.0), Lang.t("ведро"), Lang.t("ведра"), Lang.t("вёдер"))]
		var tool: Dictionary = {"bucket": [0.06, Lang.t("Вычерпать")], "waterskin": [0.03, Lang.t("Вычерпать мехом")], "bowl": [0.015, Lang.t("Вычерпать миской")], "rag": [0.012, Lang.t("Собрать тряпкой")]}
		if tool.has(hand_id()):
			list.push_front(act(tool[hand_id()][1], hand_id(), "scoop", 0.6, func() -> void:
				v.bail(tool[hand_id()][0])
				_tire(0.8)
				G.snd.any("splash", 3, G.player.global_position, -5.0), true))
	if q and q.data.has("raft"):
		var logs := v.parts.reduce(func(s: int, a: Build.Piece) -> int: return s + int(a.data.has("raft")), 0) as int
		label = Lang.t("Плот из связки: %d %s") % [logs, G.plural(logs, Lang.t("бревно"), Lang.t("бревна"), Lang.t("брёвен"))]
		if hand_id() in ["firewood", "coal", "charcoal"] and (hit.normal as Vector3).y > 0.6:
			var spot: Vector3 = hit.position
			list.push_front(act(Lang.t("Сложить костёр"), "f_fire", "put", 0.5, func() -> void: _new_fire(spot, "pile")))
		var packs := Rafting.rects(v).size()
		if packs > 1:
			label = Lang.t("Плот из связок: %d") % packs
		var kg := Rafting.burden(v)
		label += "\n" + Lang.t("Груз: %d из %d кг") % [kg.x, kg.y]
		if packs > 1:
			_late.append(Rank.small(act(Lang.t("Развязать плоты"), "rope", "take", 0.8, func() -> void:
				var n := Rafting.split(v)
				G.player.bag.gain({"id": "rope", "n": (n - 1) * 2}, G.player.global_position))))
		elif not v.laden():
			_late.append(Rank.small(act(Lang.t("Снова связка"), "rope", "", 0.0, func() -> void: Rafting.loosen(v))))
	if hand_id() == "rope" and v.is_raft():
		var o := Rafting.mate(v)
		if o:
			list.push_front(act(Lang.t("Связать плоты"), "rope", "put", 1.2, func() -> void:
				if not is_instance_valid(o) or not is_instance_valid(v) or o.lost or v.lost:
					return
				if G.player.bag.spend("rope", 2):
					Rafting.join(v, o)
					G.hud.tips.did("raft")
				else:
					G.say(Lang.t("Нужно верёвок: %d") % 2, "bad")))
	if (hand_kind() == "paddle" or hand_id() == "stick" and q and q.data.has("raft")) and not v.lost and G.player.deck == v:
		list.push_front(act(Lang.t("Грести"), hand_id(), "paddle", 0.9, func() -> void: v.paddle(G.player.look()), true))
	if not v._afloat and not v.hauling and v._wheels.is_empty() and not v.lost and not v.sunk and v.stowed == null and list.size() < 5 and (v._len < Vehicle.BOAT + 1.5 or v.near_slip()):
		list.append(act(Lang.t("Столкнуть на воду"), "@hand", "put", 0.9, func() -> void: v.go_water(v.near_slip() != null)))
	if (v._afloat or G.water.level(v.global_position) > -900.0) and not v.hauling and not v.lost and not v.sunk and v.stowed == null and v._len < 6.7 and G.player.deck != v and list.size() < 5:
		list.append(act(Lang.t("Толкнуть"), "@hand", "put", 0.6, func() -> void:
			if is_instance_valid(v):
				v.moored = false
				v.heave(G.player.look()), true))
	if tug.body != v and Hawser.fits(v):
		var at: Vector3 = hit.position
		var go := act(Lang.t("Тянуть за собой"), "rope", "take", 0.5, func() -> void:
			if is_instance_valid(v) and Hawser.fits(v):
				tug.fasten(v, at))
		if hand_id() == "rope":
			list.push_front(go)
		else:
			list.append(go)
	if v.still() and hand_id() == "rope":
		if not v.is_raft() and v.folk == "":
			list.append(Rank.small(act(Lang.t("Разобрать в постройку"), "rope", "", 0.0, v.dock)))
	if hand_id() == "rope" and v.near_slip():
		list.push_front(act(Lang.t("Вытянуть на стапель"), "rope", "put", 1.2, v.haul_out))


## С воды и с берега - на борт. Через низкий борт перелезают сами, на высокий - только по тому, что с него спущено.
func _o_aboard(v: Vehicle) -> void:
	var p := G.player
	if p.deck == v or v.lost or v.sunk or v.stowed != null or not v._wheels.is_empty() or _burdened():
		return
	var up := Climb.rise(v, hit.position)
	if p.in_water and up > Climb.LOW:
		label += "\n" + (Lang.t("С борта спущен трап: плыви к нему") if Climb.let_down(v) else Lang.t("Борт высокий, и трап не спущен"))
	elif up <= Climb.LOW and (p.in_water or up > 0.45):
		var go := act(Lang.t("Забраться на борт"), "@up", "take", 0.5, func() -> void:
			if is_instance_valid(v) and not v.lost and not p.come_aboard(v):
				G.say(Lang.t("На борту некуда ступить"), "bad"))
		if v._afloat:
			_lead = go
			list.push_front(go)
		else:
			_late.append(go)  # на берегу лодку сперва сталкивают


# --- стрельба


func _o_shoot(kind: String) -> void:
	var b := G.player.bag
	if kind == "bow":
		if b.count("arrow") == 0:
			label = Lang.t("Нет стрел")
			return
		var a := act(Lang.t("Стрелять"), "bow", "", 0.0, func() -> void: pass)
		a.pull = true
		list.append(a)
		return
	if b.count("bullet") == 0 or b.count("gunpowder") == 0:
		label = Lang.t("Нужны порох и пули")
		return
	if _reload > 0.0:
		label = Lang.t("Заряжаю...")
		bar = 1.0 - _reload / 4.0
		return
	list.append(act(Lang.t("Выстрелить"), "musket", "", 0.0, func() -> void:
		var p := G.player
		b.take("bullet", 1)
		b.take("gunpowder", 1)
		_reload = 4.0
		b.wear_hand()
		p.shake(0.6)
		p.pitch += 0.05
		G.snd.ui("shot", 2.0)
		var from := p.eye() + p.look() * 0.9
		Fx.dust(from + p.look() * 0.5, 1.0, Color("dcd8d0"))
		Shot.fire(from, p.look() * 160.0, "bullet", 110.0, p)
		G.fauna.scare(p.global_position, 80.0)))


func _loose_arrow(k: float) -> void:
	var p := G.player
	if not p.bag.take("arrow", 1):
		return
	p.bag.wear_hand()
	_tire(2.0)
	G.snd.ui("bow", -2.0)
	Shot.fire(p.eye() + p.look() * 0.6 - Vector3(0, 0.06, 0), p.look() * lerpf(16.0, 46.0, k), "arrow", 34.0 * k, p)


## Как называется вещь под рукой: у домашней утвари имя своё, хоть она и сделана из доски.
static func _named(p: Build.Piece) -> String:
	return Nooks.title(p.data.nook) if p.data.has("nook") else MAT_NAME[1] if str(p.data.get("trim", "")).begins_with("sod") else Items.title(p.item)
