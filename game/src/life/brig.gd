class_name Brig
## Вход со стороны: своя, чужая или бывшая своя команда берёт игрока под стражу. Всё остальное - в Culprit (разбор, губа, побег),
## Penance (миска и работы) и Convoy (кто ведёт и стережёт).


## why: steal, fight, sleep, idle, break, mutiny. what - sit, cast, jail или пусто (по тяжести), days - сколько сидеть, 0 - по тяжести.
## fn(чем кончилось: free, part, jail, gone, beaten) зовётся один раз. Отряд должен тикать: конвой ходит из Squad.tick -> Court.tick.
## with - кого запирают вместе с ним (запись человека: village, index, name), blame - чья вина в бунте: "me" игрока, "own" этого человека.
static func take_player(s: Squad, why: String, what := "", days := 0, fn := Callable(), with := {}, blame := "me") -> bool:
	if not G.folk.culprit.take_player(s, why, what, days, fn):
		return false
	if not (with as Dictionary).is_empty():
		s.mates.erase(with)
		G.folk.culprit.pal = Cellmate.make(with, blame)
	return true


## После загрузки: этот отряд держал игрока. fn - как выше, в запись она не попадает.
static func resume(s: Squad, fn := Callable()) -> void:
	if G.folk.culprit.at == "own":
		G.folk.culprit.jailer = s
		G.folk.culprit.done = fn


## Под стражей ли игрок. s - именно у этих людей.
static func holds(s: Squad = null) -> bool:
	return not G.folk.culprit.me.is_empty() and (s == null or G.folk.culprit.squad() == s)
