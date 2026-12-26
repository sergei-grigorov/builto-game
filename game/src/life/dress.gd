class_name Dress
extends RefCounted
## Кто во что одет. Человек складывается из частей (наряд, лицо, волосы, шляпа) в одну сетку на тех же костях: сколько нарядов ни
## придумай, вызов отрисовки один. Имя такой сетки начинается с «w:», дальше она живёт как любое тело: у неё есть «_bare» (без
## шляпы, спит) и «_far» (издали). Форму отряда выбирает игрок, жители одеты по укладу, делу и достатку, игрок - по должности.

const FILE := "res://assets/models/dress.res"
const HEAD := Vector3(0, 1.254, 0)  # от чего растёт голова у детей

## Наряд: [верх, низ, шляпа, какая шляпа] - цвета и вид по умолчанию.
const SETS: Dictionary = {
	"sailor": ["6e4e38", "9aa3a8", "a8382e", "cap"], "british": ["2f4a74", "c9d3dc", "2b292b", "round"], "french": ["34598c", "f2ecdf", "b03a30", "stocking"],
	"dutch": ["6e4e38", "56603a", "5a4030", "fur"], "spanish": ["3a5f92", "f2ecdf", "2b292b", "cockade"], "marine": ["b03a30", "f2ecdf", "2b292b", "white"],
	"officer": ["2a3f66", "f2ecdf", "2b292b", "laced"], "bosun": ["2a3f66", "d8d2c4", "2b292b", "tar"], "cook": ["b9c4cc", "85827d", "f2ecdf", "bandana"],
	"corsair": ["3f6b5c", "a8382e", "b9502f", "bandana"], "gunner": ["55534f", "b8a98a", "35557f", "bandana"], "peasant": ["7a8045", "6e4e38", "8a7a66", "straw"],
	"craft": ["d9d0bc", "5c4a3c", "6b5a4a", "cap"], "hunter": ["56603a", "6e4e38", "45362c", "tar"], "coat": ["6e4636", "4a4038", "2b292b", "plain"],
	"governor": ["8c2f3a", "f2ecdf", "2b292b", "laced"], "priest": ["2b2a2e", "2b2a2e", "2b2a2e", "hood"], "maid": ["8a3626", "4f6b7a", "f2ecdf", "coif"],
	"gown": ["4f7a78", "e6d6b4", "f2ecdf", "coif"], "lady": ["8c2f3a", "f0e4c8", "f2ecdf", "coif"]}
static var NAMES: Dictionary = Lang.deep({"sailor": "Матрос", "british": "Британский флот", "french": "Французский флот", "dutch": "Голландский флот", "spanish": "Испанский флот", "marine": "Морская пехота", "officer": "Офицер", "bosun": "Боцман", "cook": "Кок", "corsair": "Корсар", "gunner": "Пушкарь", "peasant": "Крестьянин", "craft": "Мастеровой", "hunter": "Охотник", "coat": "Кафтан", "governor": "Губернатор", "priest": "Священник", "maid": "Крестьянка", "gown": "Горожанка", "lady": "Знатная дама"})
static var HATS: Dictionary = Lang.deep({"": "Без шляпы", "cap": "Вязаная шапка", "stocking": "Колпак", "tar": "Просмолённая", "round": "Круглая с лентой", "cockade": "С кокардой", "fur": "Меховая", "laced": "Треуголка с галуном", "white": "Треуголка с тесьмой", "plain": "Треуголка", "bandana": "Косынка", "straw": "Соломенная", "coif": "Чепец", "hood": "Широкополая"})
const MEN: Array[String] = ["coat", "governor", "priest", "hunter"]  # крой только мужской
const LADIES: Array[String] = ["maid", "gown", "lady"]
const SLEEVE: Dictionary = {"peasant": "f3eddf", "corsair": "f3eddf", "sailor": "f3ead8", "gunner": "f3ead8", "maid": "f3eddf"}  # рукав не от верха
const DYES: Array[String] = ["f2ecdf", "d9c49a", "b8a98a", "9aa3a8", "55534f", "2b292b", "2a3f66", "34598c", "5f86ad", "4f7a78", "56603a", "7a8045", "e6b84a", "b9502f", "b03a30", "8c2f3a", "6e4e38", "45362c"]

## Готовые формы и чем они заняты: чей флот, цвет пехоты, цвет штанов у офицеров.
const FORMS: Array[String] = ["", "plain", "british", "french", "dutch", "spanish", "corsair"]
static var FORM: Dictionary = Lang.deep({"": "Своя одежда", "plain": "Простая моряцкая", "british": "Британский флот", "french": "Французский флот", "dutch": "Голландский флот", "spanish": "Испанский флот", "corsair": "Корсары"})
const TROOP: Dictionary = {"british": ["b03a30", "f2ecdf"], "french": ["e6e0d2", "34598c"], "dutch": ["34598c", "f2ecdf"], "spanish": ["34598c", "b03a30"]}
const LORD: Dictionary = {"british": ["2a3f66", "f2ecdf"], "french": ["2a3f66", "b03a30"], "dutch": ["2a3f66", "2a3f66"], "spanish": ["2a3f66", "b03a30"]}
const LAND: Dictionary = {"wood": "british", "stone": "french", "adobe": "spanish", "stilt": "dutch", "tent": "dutch"}  # чей обычай у этого уклада

static var _parts: Dictionary = {}
static var _read := false
static var _made: Dictionary = {}
static var _near: Array[String] = []  # какие подробные сетки брали последними


# --- сетка


static func ready() -> bool:
	if not _read:
		_read = true
		if ResourceLoader.exists(FILE):
			_parts = (load(FILE) as Resource).get_meta("parts")
	return not _parts.is_empty()


## Складывает ли ещё что-нибудь рабочий поток: с миром не прощаются, пока он не закончит.
static func busy() -> bool:
	return not _busy.is_empty()


static func bye() -> void:
	for k: String in _busy:
		WorkerThreadPool.wait_for_task_completion(_busy[k])
	_busy.clear()
	_parts = {}
	_made.clear()
	_near.clear()
	_read = false


## Имя сетки: наряд, пол, лицо, волосы, шляпа, ребёнок ли, с тростью ли. Лицо «-» - одно тело, без головы: игрок от первого лица.
static func key(set_: String, woman: bool, face: String, hair: String, hat := "", kid := false, cane := false) -> String:
	return "w:%s:%s:%s:%s:%s:%s" % [set_, "w" if woman else "m", face, hair, hat, ("k" if kid else "") + ("c" if cane else "")]


## Сетка по имени. Складывают её один раз, подробных держат не больше сорока: старые отпускают.
static func mesh(name: String) -> Mesh:
	if _made.has(name):
		return _made[name]
	var out := _build(name)
	_made[name] = out
	_keep_few(name)
	return out


static var _busy: Dictionary = {}  # какие сетки складывают рабочие потоки: имя -> задача


## Готова ли сетка; если нет - её складывают в стороне, а человек пока простой. Без запинки кадра, когда подходишь к толпе.
static func soon(name: String) -> bool:
	if _made.has(name) or not name.begins_with("w:"):
		return true  # прежние тела готовы всегда
	if not _busy.has(name) and _busy.size() < 3:
		_busy[name] = WorkerThreadPool.add_task(func() -> void: _put.call_deferred(name, _build(name)))
	return false


static func _put(name: String, m: ArrayMesh) -> void:
	if not _busy.has(name):
		return
	WorkerThreadPool.wait_for_task_completion(_busy[name])
	_busy.erase(name)
	_made[name] = m
	_keep_few(name)


static func _keep_few(name: String) -> void:
	if name.ends_with("_far"):
		return
	_near.append(name)
	if _near.size() > 40:
		_made.erase(_near.pop_front())


static func _build(name: String) -> ArrayMesh:
	var far := "_far" if name.ends_with("_far") else ""
	var w := name.trim_suffix("_far")
	var bare := w.ends_with("_bare")
	var q := w.trim_suffix("_bare").split(":")
	var hat := "" if bare or q.size() < 6 else q[5]
	var list: Array[String] = []
	var sex := q[2]
	if not _parts.has("d_%s_%s" % [q[1], sex]):
		sex = "w" if sex == "m" else "m"
	list.append("d_%s_%s%s" % [q[1], sex, far])
	if q[3] != "-":
		list.append("f_%s%s" % [q[3], far])
		var hair := q[4]
		if hat != "":
			hair = {"m": "mhat", "w": "what", "braid": "what"}.get(hair, hair)
		list.append("r_%s%s" % [hair, far])
		if hat != "":
			list.append("t_%s%s" % [hat, far])
	if q[6].contains("c") and not bare:
		list.append("x_cane" + far)
	return _weld(list.filter(func(p: String) -> bool: return _parts.has(p)), q[6].contains("k"))


## Сложить части в одну поверхность вместе с их упрощёнными ступенями.
static func _weld(list: Array, kid: bool) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var bones := PackedInt32Array()
	var heft := PackedFloat32Array()
	var from: Array[int] = []
	var sizes := {}
	for p: String in list:
		var a: Array = _parts[p].a
		from.append(v.size())
		var body := p.begins_with("d_") or p.begins_with("x_")
		var o: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if kid:
			# Детям голова почти взрослая, а тело пошире: рост убавляет сама игра.
			o = Transform3D(Basis.from_scale(Vector3(1.10, 1.0, 1.10)), Vector3.ZERO) * o if body else Transform3D(Basis.from_scale(Vector3.ONE * 1.34), HEAD * (1.0 - 1.34)) * o
		v.append_array(o)
		n.append_array(a[Mesh.ARRAY_NORMAL])
		c.append_array(a[Mesh.ARRAY_COLOR])
		uv.append_array(a[Mesh.ARRAY_TEX_UV])
		uv2.append_array(a[Mesh.ARRAY_TEX_UV2])
		bones.append_array(a[Mesh.ARRAY_BONES])
		heft.append_array(a[Mesh.ARRAY_WEIGHTS])
		for k: float in _parts[p].steps:
			sizes[snappedf(k, 0.002)] = true
	var idx := PackedInt32Array()
	for i in list.size():
		_shift(idx, _parts[list[i]].a[Mesh.ARRAY_INDEX], from[i])
	var steps := {}
	var all := sizes.keys()
	all.sort()
	var was := idx.size()
	for k: float in all:
		var out := PackedInt32Array()
		for i in list.size():
			var best: PackedInt32Array = _parts[list[i]].a[Mesh.ARRAY_INDEX]
			var bk := 0.0
			for z: float in _parts[list[i]].steps:
				if z <= k + 0.001 and z > bk:
					bk = z
					best = _parts[list[i]].steps[z]
			_shift(out, best, from[i])
		if out.size() < was * 0.75:
			was = out.size()
			steps[k] = out
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = heft
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], steps)
	m.set_meta("joints", G._people["man1"].get_meta("joints"))
	return m


static func _shift(to: PackedInt32Array, part: PackedInt32Array, by: int) -> void:
	var o := to.size()
	to.append_array(part)
	if by > 0:
		for i in range(o, to.size()):
			to[i] += by


# --- наряд: {set, top, legs, hat - цвета, hn - какая шляпа, wig, cane}


static func suit_of(set_: String, over := {}) -> Dictionary:
	var d: Array = SETS[set_]
	var out := {"set": set_, "top": d[0], "legs": d[1], "hat": d[2], "hn": d[3]}
	if set_ == "governor":
		out.wig = true
		out.cane = true
	out.merge(over, true)
	return out


static func sign_of(s: Dictionary) -> String:
	return "" if s.is_empty() else "%s %s %s %s %s %s" % [s.set, s.top, s.legs, s.hat, s.hn, int(s.get("wig", false)) + 2 * int(s.get("cane", false))]


## Тот же наряд на женщину: где крой только мужской, берут женское платье того же достатка.
static func fit(s: Dictionary, woman: bool) -> Dictionary:
	if s.is_empty():
		return s
	var to := ""
	if woman and MEN.has(s.set):
		to = {"coat": "gown", "governor": "lady", "priest": "gown", "hunter": "peasant"}[s.set]
	elif not woman and LADIES.has(s.set):
		to = {"maid": "peasant", "gown": "coat", "lady": "governor"}[s.set]
	if to == "":
		return s
	var out := suit_of(to, {"top": s.top, "legs": s.legs})
	if to == "peasant" and woman:
		out.hn = "tar"
	return out


## Как одет житель: по укладу, делу, достатку, полу и возрасту. Пусто - прежнее тело (стража в кирасе).
static func civil(v: Dictionary, i: int, role: String, wear: String, woman: bool, kid := false) -> Dictionary:
	var s := absi(hash([v.get("id", ""), i, "dress"]))
	var land: String = LAND.get(v.get("style", "wood"), "british")
	var rich := 2 if v.get("city", false) else 1 if v.get("town", false) else 0
	var post := wear if wear != "" else "child" if kid else role
	if v.has("nation"):
		land = v.nation
	var out := {}
	match post:
		"guard":
			if rich < 1:
				return {}
			out = suit_of("marine", {"top": TROOP[land][0], "legs": TROOP[land][1]})
		"sailor":
			# В столичном порту - форма флота, прочие ходят в своём.
			out = suit_of("corsair", {"top": ["3f6b5c", "6e4e38", "55534f", "8c2f3a"][s % 4], "hat": ["b9502f", "2b292b", "b03a30"][s % 3]}) if land == "corsair" else suit_of(land) if rich == 2 else suit_of("sailor", {"top": ["6e4e38", "35557f", "55534f", "56603a"][s % 4], "hn": ["cap", "tar", "bandana"][s / 5 % 3], "hat": ["b03a30", "2b292b", "35557f"][s / 5 % 3]})
		"captain":
			out = suit_of("coat", {"top": "8c2f3a", "hn": "laced"}) if land == "corsair" else suit_of("officer", {"top": LORD[land][0], "legs": LORD[land][1]}) if rich == 2 else suit_of("coat", {"top": ["35557f", "6e4636", "45362c"][s % 3]})
		"child":
			out = suit_of("maid", {"hn": ["", "coif", ""][s % 3]}) if woman else suit_of("peasant", {"hn": ["", "straw", "cap"][s % 3], "hat": ["b03a30", "35557f"][s % 2]})
	if out.is_empty() and int(v.get("chief", -1)) == i and not kid and not G.folk.elder.heads(v):
		out = suit_of("lady" if woman else "governor", {"top": ["8c2f3a", "2a3f66", "3f6b5c", "5b3a5e"][s % 4]})
	var garb: Dictionary = v.get("garb", {})
	if not garb.is_empty() and wear == "":
		var o := order(garb, duty_of(role, woman, kid), out)
		if not o.is_empty():
			return fit(o, woman)
	if not out.is_empty():
		return _tint(out, v, s) if post == "child" else fit(out, woman) if wear == "" else out
	if woman:
		out = suit_of("gown" if rich + int(role in ["trader", "weaver"]) + s % 3 >= 3 else "maid", {"hn": "straw" if role == "farmer" and s % 2 == 0 else "" if s / 7 % 4 == 0 else "coif"})
		return _tint(out, v, s)
	match role:
		"smith", "builder", "wood", "miner":
			out = suit_of("craft", {"hn": ["cap", "", "bandana"][s % 3], "hat": ["6b5a4a", "35557f", "8a3626"][s / 3 % 3]})
		"fisher":
			out = suit_of("sailor", {"hn": ["cap", "stocking", "tar"][s % 3], "hat": ["35557f", "a8382e", "2b292b"][s % 3]})
		"hunter":
			out = suit_of("hunter", {"top": ["56603a", "6e4e38", "45503f"][s % 3], "hn": "fur" if v.get("style", "") == "tent" else "tar", "hat": ["45362c", "6e4e38"][s % 2]})
			return out
		"trader":
			out = suit_of("coat")
		_:
			if rich > 0 and i % 13 == 5:
				return suit_of("priest")
			out = suit_of("coat") if role == "weaver" or rich + s % 3 >= 3 else suit_of("peasant", {"hn": ["straw", "tar", "", "cap"][s % 4], "hat": ["8a7a66", "45362c", "8a7a66", "a8382e"][s % 4]})
	return _tint(out, v, s)


## Соседи не одинаковы: верх - из красок этого края, низ - немаркий.
static func _tint(out: Dictionary, v: Dictionary, s: int) -> Dictionary:
	var pal: Array = Folk.STYLE[v.get("style", "wood")].cloth
	if out.set != "craft":
		out.top = (pal[s / 11 % pal.size()] as Color).to_html(false)
	else:
		out.top = ["d9d0bc", "b8a98a", "9aa3a8", "c9b48a"][s / 11 % 4]
	out.legs = Person.SKIRTS[s / 13 % 4] if out.set == "maid" else ["e6d6b4", "c9b48a", "d9c0b0", "b8c4c0"][s / 13 % 4] if out.set == "gown" else Person.LEGS[s / 13 % 4]
	if out.top == out.legs:
		out.legs = "5c4a3c"
	return out


# --- форма: {f - какая, over: {должность: {set, top, legs, hat, hn}}}


static func duties(village: bool) -> Array:
	return [["farmer", Lang.t("Земледельцы")], ["fisher", Lang.t("Рыбаки")], ["craft", Lang.t("Мастера")], ["hunter", Lang.t("Охотники")], ["trader", Lang.t("Торговцы и ткачи")], ["women", Lang.t("Женщины")]] if village else [["chief", Lang.t("Капитан, старший")], ["helm", Lang.t("Рулевой, боцман")], ["sail", Lang.t("Матросы")], ["gun", Lang.t("Артиллеристы")], ["cook", Lang.t("Кок, повар")], ["craft", Lang.t("Плотник, мастера")], ["guard", Lang.t("Стрелки, охрана")], ["hunt", Lang.t("Добытчики")]]


static func duty_of(role: String, woman: bool, kid: bool) -> String:
	return "child" if kid else "women" if woman else {"smith": "craft", "builder": "craft", "wood": "craft", "miner": "craft", "weaver": "trader"}.get(role, role)


## Что велит форма на этой должности. base - во что одет без приказа.
static func order(form: Dictionary, duty: String, base := {}) -> Dictionary:
	var out := standard(str(form.get("f", "")), duty)
	if out.is_empty():
		out = base.duplicate()
	for k: String in ["all", duty]:
		var o: Dictionary = (form.get("over", {}) as Dictionary).get(k, {})
		if o.is_empty():
			continue
		if o.has("set"):
			out = suit_of(o.set)
		if out.is_empty():
			out = suit_of("sailor")
		out.merge(o, true)
	return out


static func standard(f: String, duty: String) -> Dictionary:
	if f == "":
		return {}
	match duty:
		"chief":
			return suit_of("coat", {"top": "8c2f3a", "hn": "laced"}) if f == "corsair" else suit_of("coat", {"top": "35557f"}) if f == "plain" else suit_of("officer", {"top": LORD[f][0], "legs": LORD[f][1]})
		"helm":
			return suit_of("bosun", {"top": "3f6b5c", "hn": "bandana", "hat": "2b292b"}) if f == "corsair" else suit_of("bosun", {"top": "6e4e38"}) if f == "plain" else suit_of("bosun")
		"cook":
			return suit_of("cook")
		"craft":
			return suit_of("craft", {"hn": "bandana" if f == "corsair" else "cap", "hat": SETS[f][2] if f in ["french", "corsair"] else "35557f"})
		"gun":
			return suit_of("gunner", {} if f in ["plain", "corsair"] else {"top": SETS[f][0], "hat": SETS[f][2]})
		"guard":
			return suit_of("hunter") if f == "plain" else suit_of("corsair", {"top": "2b292b"}) if f == "corsair" else suit_of("marine", {"top": TROOP[f][0], "legs": TROOP[f][1]})
		"hunt":
			return suit_of("hunter")
	return suit_of("sailor") if f == "plain" else suit_of(f)


## Должность человека в отряде.
static func duty(s: Squad, m: Dictionary) -> String:
	if m.get("chief", false) or m.get("cap", false):
		return "chief"
	if s.sea:
		return {"": "sail", "look": "sail", "carp": "craft"}.get(str(m.get("role", "")), str(m.get("role", "")))
	return {"build": "craft", "wood": "craft", "mine": "craft", "": "hunt"}.get(str(m.get("trade", "")), str(m.get("trade", "")))


## Что на человеке отряда. Пусто - одет как житель своей деревни.
static func suit(s: Squad, m: Dictionary) -> Dictionary:
	if s.host or s.form.is_empty() or str(s.form.get("f", "")) == "" and (s.form.get("over", {}) as Dictionary).is_empty():
		return {}
	var v: Dictionary = G.folk.villages.get(m.village, {})
	var woman := Squad.is_woman(m)
	return fit(order(s.form, duty(s, m), civil(v, int(m.index), str(m.get("work", "")), "", woman) if not v.is_empty() else {}), woman)


# --- надеть


## Чей вид: имя сеток и пять красок. suit пусто - по укладу и делу.
static func look(v: Dictionary, i: int, role: String, wear := "", suit_ := {}, kid := false) -> Dictionary:
	var s := Kin.seed_of(v, i)
	var woman := s % 2 == 0 and wear == ""
	var st: Dictionary = Folk.STYLE[v.style]
	var skin: Color = st.skin * lerpf(0.92, 1.0, float(s % 100) / 100.0)
	var hair := Color(Person.HAIR[-1]) if Kin.grey(v, i) and not kid else Person.mane(s, v, kid)
	var o := suit_ if not suit_.is_empty() else civil(v, i, role, wear, woman, kid) if ready() else {}
	if o.is_empty() or not ready():
		var body: String = "guard" if wear == "guard" else _old(s, role, wear, woman, kid)
		var u: Array = Person.UNIFORM.get(body, [])
		return {"name": body, "far": body + "_far", "skin": skin, "hair": hair, "hat": Color.WHITE,
			"shirt": Color(u[0]) if u else Person.top(s, "woman0" if kid and woman else body, st.cloth), "pants": Color(u[1]) if u else Person.legwear(s, woman), "sign": body}
	var face: String = "girl" if kid and woman else "boy" if kid else ["woman0", "woman1", "woman0"][s / 23 % 3] if woman else "smith" if role == "smith" and wear == "" else ["man0", "man1", "man2", "sailor"][s / 23 % 4]
	var locks := "wig" if o.get("wig", false) and not woman else "crown" if face == "smith" else "braid" if woman and s / 29 % 2 == 0 or kid and woman else "w" if woman else "m"
	return {"name": key(o.set, woman, face, locks, o.hn, kid, o.get("cane", false)), "far": key(o.set, woman, "boy" if kid else "woman0" if woman else "man0" if face in ["man0", "man2"] else "man1", "wig" if locks == "wig" else "w" if woman else "m", o.hn, kid) + "_far",
		"skin": skin, "hair": hair, "hat": Color(str(o.hat)), "shirt": Color(str(o.top)), "pants": Color(str(o.legs)), "sign": sign_of(o)}


## Прежнее тело: когда нарядов нет.
static func _old(s: int, role: String, wear: String, woman: bool, kid: bool) -> String:
	if kid:
		return "girl" if woman else "boy"
	if woman:
		return ["woman0", "woman1", "woman0"][s / 23 % 3]
	return wear if wear != "" else {"farmer": "man2", "smith": "smith", "fisher": "sailor"}.get(role, ["man0", "man1", "man2"][s / 23 % 3])


## Сетка издали по ключу из look.
static func far(k: String) -> Mesh:
	return G.people(k)


static func paint(mi: MeshInstance3D, l: Dictionary) -> void:
	for k: String in ["shirt", "pants", "skin", "hair", "hat"]:
		mi.set_instance_shader_parameter(k, l[k])


## Во что этот человек должен быть одет прямо сейчас.
static func of(q: Person) -> Dictionary:
	var mind := q.brain as Mate
	return look(q.village, q.index, q.role, q.wear, suit(mind.s, mind.m) if mind and mind.s else {}, q.kid)


## Сменилась должность, форма или деревня выбрала другую одежду - переодеть облачком.
static func keep(q: Person) -> void:
	if not is_instance_valid(q) or q.dead or q._sk == null:
		return
	var l := of(q)
	if q.dressed != l.sign + l.name:
		don(q, l, true)


static func don(q: Person, l: Dictionary, puff := false) -> void:
	q.dressed = l.sign + l.name
	if puff:
		await G.tree.create_timer(0.02 + 0.4 * G.rng.randf()).timeout  # отряд хлопает облачками вразнобой, а не одним кадром
		if G.game == null or not is_instance_valid(q):
			return
		# Сперва складывают сетку, потом облачко, и уже в нём человек меняется.
		if not q._sk._far:
			for i in 90:
				if soon(l.name) or not is_instance_valid(q):
					break
				await G.tree.process_frame
		if G.game == null or not is_instance_valid(q) or q.dressed != l.sign + l.name:
			return
		cloud(q.global_position)
		await G.tree.create_timer(0.22).timeout
		if G.game and is_instance_valid(q) and q._sk and q.dressed == l.sign + l.name:
			_wear(q, l)
	else:
		_wear(q, l)


static func _wear(q: Person, l: Dictionary) -> void:
	q._sk.become(l.name + ("_bare" if q._lying and (str(l.name).begins_with("w:") or G._people.has(l.name + "_bare")) else ""))
	paint(q._sk.mi, l)


## Облачко, в котором человек переодевается: от колен до головы.
static func cloud(p: Vector3, me := false) -> void:
	if me:
		Fx.dust(p, 0.35, Color("e6dcc6"))  # своё - у ног, чтобы не застить взгляд
	else:
		for i in 2 if p.distance_to(G.player.global_position) < 25.0 else 1:
			Fx.dust(p + Vector3(0, 0.55 + 0.7 * i, 0), 0.6, Color("e6dcc6"))
	G.snd.at("cloth%d" % (1 + G.rng.randi() % 3), p, -8.0)


static var _t := 0.0


## Раз в секунду: жители и люди отрядов, что сейчас на виду, и сам игрок.
static func tick(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or not ready():
		return
	_t = 1.0
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and not (q as Person).is_queued_for_deletion():
			keep(q)
	var me := sign_of(mine())
	if me != _me:
		var first := _me == "?"
		_me = me
		G.player.hands.refresh()
		if not first:
			cloud(G.player.global_position + G.player.look() * Vector3(0.6, 0, 0.6), true)


static var _me := "?"


static func reset() -> void:
	_me = "?"
	_t = 0.0


# --- игрок


## Одежда игрока - по тому, кто он сейчас: капитан на своём судне, староста у себя в деревне, старший отряда, матрос у чужих, житель.
static func mine() -> Dictionary:
	if G.folk == null or G.player == null:
		return suit_of("peasant")
	var E := G.folk.elder
	var home := E.village()
	var c := G.folk.culprit.crew()
	if c.has("trip") and c.trip.get("hired", false):
		return civil(c.v, 7, "fisher", "sailor", false)
	if c.has("band"):
		return suit_of("hunter")
	var lead := G.folk.fleet.lead()
	if lead and not lead.mates.is_empty() and is_instance_valid(lead.vessel) and G.player.deck == lead.vessel:
		return _chief(lead)
	if not home.is_empty() and E.near(home):
		if E.heads(home):
			return order(home.get("garb", {}), "me", suit_of("governor"))
		return order(home.get("garb", {}), "farmer", suit_of("peasant", {"top": "4f7a78", "hn": ""}))
	if not G.folk.squad.mates.is_empty():
		return _chief(G.folk.squad)
	if lead and not lead.mates.is_empty():
		return _chief(lead)
	if E.heads(home):
		return suit_of("governor")
	return suit_of("peasant", {"top": "7a8045", "hn": "straw"})


static func _chief(s: Squad) -> Dictionary:
	return order(s.form, "chief", suit_of("coat", {"top": "35557f"}) if s.sea else suit_of("hunter"))


## Цвет рукава для рук от первого лица.
static func sleeve(s: Dictionary) -> Color:
	return Color(str(SLEEVE.get(s.set, s.top)))
