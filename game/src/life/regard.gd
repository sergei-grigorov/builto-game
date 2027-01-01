class_name Regard
## С кем сейчас игрок и как к нему относятся: деревня вокруг, судно под ногами, свой или чужой отряд рядом. Для шкалы наверху.

const NEAR := 45.0  # свои люди ближе этого - игрок с отрядом

static var _was: Array = []
static var _till := 0


## [имя, отношение от -1 до 1]. Пусто - игрок один. У брошенной деревни отношения нет, там только имя.
static func here() -> Array:
	if Time.get_ticks_msec() < _till:
		return _was
	_till = Time.get_ticks_msec() + 400
	_was = _look()
	return _was


static func _look() -> Array:
	var F := G.folk
	var p := G.player
	if F == null or p == null:
		return []
	var v := F.at(p.global_position, 70.0, true)
	if not v.is_empty() and not v.has("empty"):
		return [str(v.name) + (Lang.t(", большой город") if v.get("city", false) else Lang.t(", город") if v.get("town", false) else "") + F.elder.tag(v), fame(v)]
	if p.deck != null:
		var crew := F.fleet.of(p.deck)
		if crew != null and not crew.mates.is_empty():
			return [crew.name if crew.name != "" else Lang.t("Команда"), spirit(crew)]
		for t: Dictionary in F.harbor.trips:
			if is_same(t.get("ship"), p.deck) and F.villages.has(t.from):
				var from: Dictionary = F.villages[t.from]
				return ["%s: %s" % [Lang.t("Команда"), from.name], clampf(fame(from) + 0.2 * float(from.get("bond", 0.0)), -1.0, 1.0)]
	for b: Gang.Band in F.gang.list:
		if b.me and G.flat(b.at).distance_to(G.flat(p.global_position)) < 90.0:
			var t := b.title()
			return [t.left(1).to_upper() + t.substr(1), clampf(b.trust * 0.16 - b.late * 0.2 - b.slack * 0.12, -1.0, 1.0)]
	if F.squad.mates.any(func(m: Dictionary) -> bool: return G.vec(m.at).distance_to(p.global_position) < NEAR):
		return [Lang.t("Отряд"), spirit(F.squad)]
	return [] if v.is_empty() else [str(v.name) + Lang.t(", брошено")]


## Доброе имя в деревне: сто очков - свой, минус сто - враг.
static func fame(v: Dictionary) -> float:
	return clampf(int(v.get("rep", 0)) / 100.0, -1.0, 1.0)


## Настроение своих: обиженные, засидевшиеся в лагере и голодные тянут вниз, а ещё помнят, по делу ли наказывали: см. Court.
static func spirit(s: Squad) -> float:
	var sum := 0.0
	for m: Dictionary in s.mates:
		sum += clampf(1.0 - 1.55 * float(m.get("stale", 0.0)) - (0.8 if Exodus.is_sore(m) else 0.0) - (0.4 if m.get("weak", false) else 0.0), -1.0, 1.0)
	return snappedf(clampf(sum / maxi(1, s.mates.size()) + s.court.air() + s.wages.cheer() - s.wages.gloom(), -1.0, 1.0), 0.01)
