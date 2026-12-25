class_name Wherry
## Малые суда до десяти метров: шлюпка, шлюп, баркас, тендер. У каждого свои вёсла, своя оснастка и своя мелочь на палубе.
## Одни и те же правила и для готового судна, и для заказа на верфи.


## Банки с уключинами и парой вёсел на каждой. xs - места банок от середины киля.
static func oars(s: Yard.Ship, xs: Array) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	if s.len() > 10.5:
		s.keel.data.oared = true
	for x: float in xs:
		for q: Array in [["plank", Rowing.plan_thwart(s, Vector3(x, 0, 0))], ["log", Rowing.plan_lock(s, Vector3(x - 0.32, 0, 0))], ["oars", Rowing.plan_oars(s, Vector3(x - 0.32, 0, 0))]]:
			var r: Dictionary = q[1]
			if not r.has("data"):
				break
			r.data.n = 1
			var p := Shipwright._piece(q[0], r.xf, r.size, r.data)
			s.other.append(p)
			out.append(p)
	return out
