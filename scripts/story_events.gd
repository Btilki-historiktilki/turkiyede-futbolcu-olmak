class_name StoryEvents
extends RefCounted
## Hikâye olayları: kariyer boyunca her biri bir kez çıkan, seçimli olaylar.
## Maç sonrası (Career.finish_match) en az STORY_GAP maç arayla, koşulu tutan
## olaylardan biri zarla seçilir. Bazı olayların takip sonucu vardır (hocanın
## testi, şike teklifi). Kartlar CareerScreen._story_event içinde.
##
## Veriler Career.data içinde: story_done (çıkan olaylar), story_gap, ve
## olayların bayrakları (coach_test, captain, fixing, fatigue_risk, xi_guarantee...).

const STORY_GAP := 3
const STORY_CHANCE := 0.55

## Olaylar: tür → [en az oynanan maç, en düşük lig]
const EVENTS := {
	"st_father_video": [3, 1],
	"st_rival_injury": [8, 1],
	"st_coach_test": [4, 2],
	"st_captain": [6, 2],
	"st_fixing": [10, 2],
	"st_banner": [5, 2],
	"st_father_debt": [6, 2],
	"st_partner_family": [3, 1],
	"st_europe_rumor": [10, 4],
	"st_pitch": [10, 1],
	"st_doctor": [6, 1],
	"st_live_show": [6, 2],
}

const COACH_TEST_RATING := 7.0
const XI_GUARANTEE_GAMES := 5
const FIXING_CAUGHT := 0.6
const FIXING_DELAY := 4


static func d() -> Dictionary:
	return Career.data


static func ensure() -> void:
	var c := d()
	for k: String in ["story_gap", "xi_guarantee", "fatigue_risk", "fixing_timer"]:
		if not c.has(k):
			c[k] = 0
	if not c.has("story_done"):
		c.story_done = []
	for k: String in ["coach_test", "captain", "fixing", "fixing_refused"]:
		if not c.has(k):
			c[k] = false


## Bir sonraki maça moral (+/-) ekler (Career.prepare_match okur ve sıfırlar).
static func add_morale(x: float) -> void:
	d().rival_boost = float(d().get("rival_boost", 0.0)) + x


static func rel(key: String, delta: int) -> void:
	d()[key] = clampi(int(d().get(key, 50)) + delta, 0, 100)


## Maç bitti (oynandı). rating: maç puanı.
static func after_match(rating: float) -> void:
	ensure()
	var c := d()
	# Takip sonuçları
	if c.coach_test:
		c.coach_test = false
		Career._push_event({"type": "st_coach_test_result", "rating": rating, "ok": rating >= COACH_TEST_RATING})
		return
	if c.captain and int(c.tier) >= 2:
		# Kaptan: kötü maç takımı daha çok üzer, iyi maç daha çok sevindirir.
		if rating < 6.0:
			rel("team", -3)
		elif rating >= 7.5:
			rel("team", 2)
	if int(c.fixing_timer) > 0:
		c.fixing_timer = int(c.fixing_timer) - 1
		if int(c.fixing_timer) == 0:
			if c.fixing:
				var rng := RandomNumberGenerator.new()
				rng.randomize()
				Career._push_event({"type": "st_fixing_caught" if rng.randf() < FIXING_CAUGHT else "st_fixing_quiet"})
			elif c.fixing_refused:
				Career._push_event({"type": "st_fixing_reward"})
			return
	c.story_gap = int(c.story_gap) + 1
	if int(c.story_gap) < STORY_GAP:
		return
	var rng2 := RandomNumberGenerator.new()
	rng2.randomize()
	if rng2.randf() > STORY_CHANCE:
		return
	var pool := eligible()
	if pool.is_empty():
		return
	var t: String = pool[rng2.randi() % pool.size()]
	push(t)


static func push(t: String) -> void:
	ensure()
	d().story_gap = 0
	(d().story_done as Array).append(t)
	Career._push_event({"type": t})


static func eligible() -> Array:
	var c := d()
	var out := []
	var played := int(c.get("total_matches", 0))
	for t: String in EVENTS:
		if (c.story_done as Array).has(t):
			continue
		var req: Array = EVENTS[t]
		if played < int(req[0]) or int(c.tier) < int(req[1]):
			continue
		if not _condition(t):
			continue
		out.append(t)
	return out


static func _condition(t: String) -> bool:
	var c := d()
	match t:
		"st_coach_test":
			return int(c.coach) >= 45
		"st_captain":
			return int(c.team) >= 70
		"st_banner":
			return int(c.fans) >= 65
		"st_partner_family":
			return int(c.partner) >= 30
		"st_europe_rumor":
			return Career.season_avg() >= 7.3
		"st_doctor":
			return int(c.energy) <= 50 or Life.attr("kondisyon") < 45
		"st_live_show":
			return c.has("rival") and int(c.rival.tier) == int(c.tier)
	return true


## Kayıtlı bir olayı zorla tetikler (test menüsü).
static func debug(t: String) -> void:
	ensure()
	Career._push_event({"type": t})
