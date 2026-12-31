extends RefCounted
## Crime Tycoon simulation core.
## Plain data and functions only. No UI code lives here.
## World state is a Dictionary that can be saved as JSON.
## All rules are driven by the JSON files in res://data/.

const DATA_DIR := "res://data/"
const LAYERS := ["city", "state", "national"]
const SKILLS := ["muscle", "brains", "charm", "nerve"]
const VERSION := "0.2.0"

static var _data_cache: Dictionary = {}

# ---------------------------------------------------------------------------
# Data loading
# ---------------------------------------------------------------------------

static func data() -> Dictionary:
	if not _data_cache.is_empty():
		return _data_cache
	var d := {}
	for key in ["city", "characters", "jobs", "traits", "events", "rules"]:
		var txt := FileAccess.get_file_as_string(DATA_DIR + key + ".json")
		var parsed: Variant = JSON.parse_string(txt)
		if typeof(parsed) != TYPE_DICTIONARY:
			push_error("Crime Tycoon: cannot parse data/%s.json" % key)
			parsed = {}
		d[key] = parsed
	var jobs_by_id := {}
	for j in d["jobs"].get("jobs", []):
		jobs_by_id[j["id"]] = j
	d["jobs_by_id"] = jobs_by_id
	var instant_by_id := {}
	for j in d["jobs"].get("instant", []):
		instant_by_id[j["id"]] = j
	d["instant_by_id"] = instant_by_id
	var chars_by_id := {}
	for c in d["characters"].get("characters", []):
		chars_by_id[c["id"]] = c
	d["chars_by_id"] = chars_by_id
	var events_by_id := {}
	for e in d["events"].get("events", []):
		events_by_id[e["id"]] = e
	d["events_by_id"] = events_by_id
	var districts_by_id := {}
	for dist in d["city"].get("districts", []):
		districts_by_id[dist["id"]] = dist
	d["districts_by_id"] = districts_by_id
	_data_cache = d
	return d

static func district_def(district_id: String) -> Dictionary:
	return data()["districts_by_id"].get(district_id, {})

static func district_name(district_id: String) -> String:
	return str(district_def(district_id).get("name", district_id))

static func base_price(district_id: String, product: String) -> float:
	var bp: Dictionary = district_def(district_id).get("base_prices", {})
	return float(bp.get(product, 100.0))

static func product_name(product: String) -> String:
	return str(data()["city"].get("product_names", {}).get(product, product))

static func family_name(faction: String) -> String:
	return str(data()["characters"].get("families", {}).get(faction, {}).get("name", faction))

static func family_color(faction: String) -> String:
	return str(data()["characters"].get("families", {}).get(faction, {}).get("color", "#cccccc"))

# ---------------------------------------------------------------------------
# New game
# ---------------------------------------------------------------------------

static func new_game(seed_value: int = 7) -> Dictionary:
	var d := data()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var districts := {}
	for def in d["city"]["districts"]:
		var prices := {}
		var supply := {}
		for p in d["city"]["products"]:
			prices[p] = base_price(def["id"], p)
			supply[p] = 0.0
		districts[def["id"]] = {
			"heat": {
				"city": float(12 + rng.randi_range(0, 12)),
				"state": float(rng.randi_range(0, 5)),
				"national": 0.0,
			},
			"price": prices,
			"supply": supply,
			"control": "",
		}
	# The Vaskos start with one district so the map has a rival from week one.
	districts["little_marrow"]["control"] = "rival"
	districts["little_marrow"]["heat"]["city"] = 24.0
	var characters := {}
	for c in d["characters"]["characters"]:
		var ch: Dictionary = c.duplicate(true)
		ch["status"] = "free"
		ch["busy_weeks"] = 0
		ch["opinion"] = int(c.get("opinion", 0))
		ch["memory"] = []
		characters[c["id"]] = ch
	return {
		"version": VERSION,
		"week": 1,
		"seed": seed_value,
		"rng_step": 0,
		"money": {"player": 5000, "rival": 4000},
		"districts": districts,
		"characters": characters,
		"jobs": [],
		"pending_event": null,
		"last_report": {},
		"policy": default_policy(),
		"flags": {"events_seen": [], "event_week": -99, "last_avg_price": {}},
	}

# ---------------------------------------------------------------------------
# Queries
# ---------------------------------------------------------------------------

static func busy_ids(state: Dictionary) -> Array:
	var ids := []
	for job in state["jobs"]:
		for cid in job["crew"]:
			if not ids.has(cid):
				ids.append(cid)
	return ids

static func is_available(state: Dictionary, cid: String) -> bool:
	if not state["characters"].has(cid):
		return false
	var ch: Dictionary = state["characters"][cid]
	if ch["faction"] != "player":
		return false
	return ch["status"] == "free" and not busy_ids(state).has(cid)

# ---------------------------------------------------------------------------
# Win / lose
# ---------------------------------------------------------------------------

const RESULT_PLAYING := "playing"
const RESULT_WIN := "win"
const RESULT_LOSE := "lose"

static func districts_held(state: Dictionary, faction: String = "player") -> int:
	var n := 0
	for did in state["districts"].keys():
		if str(state["districts"][did]["control"]) == faction:
			n += 1
	return n

static func crew_left(state: Dictionary) -> int:
	## Player characters that are not in jail. Injured crew will come back, so
	## only jail takes a character out of the family for good (in v0.2).
	var n := 0
	for cid in state["characters"].keys():
		var ch: Dictionary = state["characters"][cid]
		if ch["faction"] == "player" and ch["status"] != "jailed":
			n += 1
	return n

static func game_result(state: Dictionary) -> String:
	## Win when the family holds every district. Lose when the family has no
	## money and no crew left. Otherwise the game is still running.
	var total: int = state["districts"].size()
	if total > 0 and districts_held(state, "player") >= total:
		return RESULT_WIN
	if int(state["money"]["player"]) <= 0 and crew_left(state) == 0:
		return RESULT_LOSE
	return RESULT_PLAYING

static func status_of(state: Dictionary, cid: String) -> String:
	var ch: Dictionary = state["characters"][cid]
	if ch["status"] == "jailed":
		return "JAILED %dw" % int(ch["busy_weeks"])
	if ch["status"] == "injured":
		return "INJURED %dw" % int(ch["busy_weeks"])
	var w := weeks_busy(state, cid)
	if w > 0:
		return "BUSY %dw" % w
	return "FREE"

static func weeks_busy(state: Dictionary, cid: String) -> int:
	for job in state["jobs"]:
		if job["crew"].has(cid):
			return int(job["weeks_left"])
	return 0

static func heat_level(dist: Dictionary) -> float:
	var h: Dictionary = dist["heat"]
	return maxf(float(h["city"]), maxf(float(h["state"]) * 0.95, float(h["national"]) * 0.9))

static func hottest_district(state: Dictionary, faction: String = "") -> String:
	var best_id := ""
	var best := -1.0
	for did in state["districts"].keys():
		var dd: Dictionary = state["districts"][did]
		if faction != "" and dd["control"] != faction:
			continue
		var lvl := heat_level(dd)
		if lvl > best:
			best = lvl
			best_id = did
	if best_id == "" and faction != "":
		return hottest_district(state, "")
	return best_id

static func total_power(action: Dictionary, crew: Array, state: Dictionary) -> float:
	## Crew strength against a job: weighted skill score, trait bonuses, plus a
	## small bonus for each extra person on the crew.
	if crew.is_empty():
		return 0.0
	var d := data()
	var req: Dictionary = action.get("required", {})
	var tags: Array = action.get("tags", [])
	var total := 0.0
	for cid in crew:
		var ch: Dictionary = state["characters"][cid]
		var score := 0.0
		for k in req.keys():
			score += float(ch["skills"].get(k, 0)) * float(req[k])
		for t in ch["traits"]:
			var tr: Dictionary = d["traits"].get(t, {})
			score += float(tr.get("success", 0))
			var tagged: Dictionary = tr.get("tag_success", {})
			for tag in tags:
				score += float(tagged.get(tag, 0))
		total += score
	return total / float(crew.size()) + 4.0 * float(crew.size() - 1)

static func job_chance(state: Dictionary, action: Dictionary, crew: Array) -> float:
	if crew.is_empty():
		return 0.0
	var power := total_power(action, crew, state)
	return clampf(0.5 + (power - float(action.get("difficulty", 45))) * 0.012, 0.05, 0.95)

static func price_factor(state: Dictionary, district_id: String, product: Variant) -> float:
	if product == null:
		return 1.0
	return float(state["districts"][district_id]["price"].get(str(product), 100.0)) / 100.0

static func payout_preview(state: Dictionary, action: Dictionary, district_id: String) -> int:
	var base := float(action.get("base_payout", 0))
	if base <= 0.0:
		return 0
	return int(round(base * price_factor(state, district_id, action.get("product", null))))

static func racket_income(state: Dictionary, district_id: String) -> int:
	var def := district_def(district_id)
	return int(round(float(def.get("racket", 0)) * price_factor(state, district_id, "protection")))

static func can_start(state: Dictionary, action_id: String, district_id: String, crew: Array, faction: String = "player") -> Dictionary:
	## Check an action without changing state. Returns {ok, error}.
	var d := data()
	if d["instant_by_id"].has(action_id):
		return {"ok": true, "error": ""}
	if not d["jobs_by_id"].has(action_id):
		return {"ok": false, "error": "Unknown action."}
	var action: Dictionary = d["jobs_by_id"][action_id]
	if not state["districts"].has(district_id):
		return {"ok": false, "error": "Pick a district first."}
	if action.get("claim", false) and state["districts"][district_id]["control"] == faction:
		return {"ok": false, "error": "You already hold this district."}
	if crew.is_empty():
		return {"ok": false, "error": "Pick at least one family member."}
	var busy := busy_ids(state)
	for cid in crew:
		if not state["characters"].has(cid):
			return {"ok": false, "error": "Unknown character."}
		var ch: Dictionary = state["characters"][cid]
		if ch["faction"] != faction:
			return {"ok": false, "error": "%s is not in your family." % ch["name"]}
		if ch["status"] != "free":
			return {"ok": false, "error": "%s is not available." % ch["name"]}
		if busy.has(cid):
			return {"ok": false, "error": "%s is already on a job." % ch["name"]}
	if int(state["money"][faction]) < int(action.get("cost", 0)):
		return {"ok": false, "error": "Not enough money. Need $%d." % int(action.get("cost", 0))}
	return {"ok": true, "error": ""}

# ---------------------------------------------------------------------------
# Player (and AI) actions
# ---------------------------------------------------------------------------

static func start_action(state: Dictionary, action_id: String, district_id: String, crew: Array) -> Dictionary:
	var d := data()
	if d["instant_by_id"].has(action_id):
		if crew.is_empty():
			return {"ok": false, "error": "Pick at least one family member to lie low."}
		var chk := can_start(state, action_id, district_id, crew, "player")
		if not chk["ok"]:
			return chk
		_apply_lie_low(state, d["instant_by_id"][action_id], "player", crew)
		return {"ok": true, "error": ""}
	var check := can_start(state, action_id, district_id, crew, "player")
	if not check["ok"]:
		return check
	var action: Dictionary = d["jobs_by_id"][action_id]
	var cost := int(action.get("cost", 0))
	state["money"]["player"] = int(state["money"]["player"]) - cost
	state["jobs"].append({
		"faction": "player",
		"job": action_id,
		"district": district_id,
		"crew": crew.duplicate(),
		"weeks_left": int(action["duration"]),
		"started": int(state["week"]),
	})
	return {"ok": true, "error": ""}

static func _apply_lie_low(state: Dictionary, action: Dictionary, faction: String, crew: Array) -> void:
	var relief := float(action.get("heat_relief", 10)) + 2.0 * float(crew.size())
	var did := hottest_district(state, faction)
	if did == "":
		return
	var dd: Dictionary = state["districts"][did]
	dd["heat"]["city"] = clampf(float(dd["heat"]["city"]) - relief, 0.0, 100.0)
	dd["heat"]["state"] = clampf(float(dd["heat"]["state"]) - relief * 0.35, 0.0, 100.0)
	dd["heat"]["national"] = clampf(float(dd["heat"]["national"]) - relief * 0.15, 0.0, 100.0)

static func event_definition(event_id: String) -> Dictionary:
	return data()["events_by_id"].get(event_id, {})

static func resolve_event(state: Dictionary, choice_index: int) -> String:
	## Apply a choice on the pending event card. Returns a short outcome line.
	if state["pending_event"] == null:
		return ""
	var ev := event_definition(str(state["pending_event"].get("id", "")))
	state["pending_event"] = null
	if ev.is_empty():
		return ""
	var choices: Array = ev.get("choices", [])
	if choices.is_empty():
		return ""
	var choice: Dictionary = choices[clampi(choice_index, 0, choices.size() - 1)]
	var fx: Dictionary = choice.get("effects", {})
	var parts := []
	if fx.has("money"):
		var dm := int(fx["money"])
		state["money"]["player"] = int(state["money"]["player"]) + dm
		parts.append("%s$%d" % ["+" if dm >= 0 else "-", absi(dm)])
	if fx.has("rival_money"):
		state["money"]["rival"] = int(state["money"]["rival"]) + int(fx["rival_money"])
	if fx.has("heat_all"):
		for did in state["districts"].keys():
			_shift_heat(state["districts"][did], fx["heat_all"])
	if fx.has("heat_hot"):
		var hot := hottest_district(state, "")
		if hot != "":
			_shift_heat(state["districts"][hot], fx["heat_hot"])
	if fx.has("heat_own"):
		var own := hottest_district(state, "player")
		if own != "":
			_shift_heat(state["districts"][own], fx["heat_own"])
	if fx.has("opinion"):
		var o: Dictionary = fx["opinion"]
		var cid := str(o.get("character", ""))
		if state["characters"].has(cid):
			var ch: Dictionary = state["characters"][cid]
			ch["opinion"] = clampi(int(ch["opinion"]) + int(o["delta"]), -100, 100)
			ch["memory"].append(str(fx.get("memory", "Remembered the boss's answer.")))
			parts.append("%s: opinion %+d" % [ch["name"], int(o["delta"])])
	if fx.has("skill"):
		var s: Dictionary = fx["skill"]
		var scid := str(s.get("character", ""))
		if state["characters"].has(scid):
			var sch: Dictionary = state["characters"][scid]
			var sk := str(s.get("skill", "nerve"))
			sch["skills"][sk] = clampi(int(sch["skills"].get(sk, 0)) + int(s.get("delta", 0)), 0, 100)
	var line: String = "%s: %s" % [ev.get("title", "Event"), choice.get("label", "Done")]
	if not parts.is_empty():
		line += " (" + ", ".join(parts) + ")"
	if state["last_report"] is Dictionary and state["last_report"].has("headlines"):
		state["last_report"]["headlines"].append(line)
	return line

static func _shift_heat(dd: Dictionary, delta: Dictionary) -> void:
	for layer in LAYERS:
		dd["heat"][layer] = clampf(float(dd["heat"][layer]) + float(delta.get(layer, 0)), 0.0, 100.0)

# ---------------------------------------------------------------------------
# Weekly tick
# ---------------------------------------------------------------------------

static func tick(state: Dictionary) -> Dictionary:
	## Advance the world by one week. Returns the weekly report.
	if state["pending_event"] != null:
		resolve_event(state, 0)  # unanswered cards fall back to the first choice
	var d := data()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(state["seed"]) * 100003 + int(state["rng_step"]) * 7919
	state["rng_step"] = int(state["rng_step"]) + 1
	var report := {
		"week": int(state["week"]),
		"headlines": [],
		"rival": [],
		"notices": [],
		"market": [],
		"automation": [],
	}
	var before_money := int(state["money"]["player"])
	_resolve_jobs(state, rng, report)
	_collect_income(state, report)
	_update_prices(state, report)
	_update_districts(state)
	_update_characters(state, report)
	_rival_turn(state, rng, report)
	_roll_event(state, rng)
	apply_policy(state, report)
	report["money_delta"] = int(state["money"]["player"]) - before_money
	report["money"] = int(state["money"]["player"])
	report["heat"] = _heat_summary(state)
	report["result"] = game_result(state)
	state["last_report"] = report
	state["week"] = int(state["week"]) + 1
	return report

static func _add_line(report: Dictionary, key: String, line: String) -> void:
	report[key].append(line)

static func _add_heat(dd: Dictionary, amount: float) -> void:
	var h: Dictionary = dd["heat"]
	h["city"] = clampf(float(h["city"]) + amount, 0.0, 100.0)
	# Heat spills up a layer when a threshold is crossed.
	if float(h["city"]) > 60.0:
		h["state"] = clampf(float(h["state"]) + (float(h["city"]) - 60.0) * 0.30, 0.0, 100.0)
	if float(h["state"]) > 55.0:
		h["national"] = clampf(float(h["national"]) + (float(h["state"]) - 55.0) * 0.25, 0.0, 100.0)

static func _resolve_jobs(state: Dictionary, rng: RandomNumberGenerator, report: Dictionary) -> void:
	var remaining := []
	for job in state["jobs"]:
		var j: Dictionary = job.duplicate(true)
		j["weeks_left"] = int(j["weeks_left"]) - 1
		if int(j["weeks_left"]) > 0:
			remaining.append(j)
			continue
		_resolve_job(state, j, rng, report)
	state["jobs"] = remaining

static func _resolve_job(state: Dictionary, j: Dictionary, rng: RandomNumberGenerator, report: Dictionary) -> void:
	var d := data()
	var action: Dictionary = d["jobs_by_id"][j["job"]]
	var faction: String = str(j["faction"])
	var is_player := faction == "player"
	var did: String = str(j["district"])
	var dd: Dictionary = state["districts"][did]
	var dname := district_name(did)
	var crew := []
	for cid in j["crew"]:
		if state["characters"][cid]["status"] == "free":
			crew.append(cid)
	var prefix := "" if is_player else "Vaskos: "
	var key := "headlines" if is_player else "rival"
	if crew.is_empty():
		_add_line(report, "notices" if is_player else "rival", "%s%s in %s fell apart. The crew was gone." % [prefix, action["name"], dname])
		return
	var chance := job_chance(state, action, crew)
	var success := rng.randf() <= chance
	var payout_mult := 1.0
	var heat_mult := 1.0
	for cid in crew:
		for t in state["characters"][cid]["traits"]:
			var tr: Dictionary = d["traits"].get(t, {})
			payout_mult *= float(tr.get("payout", 1.0))
			heat_mult *= float(tr.get("heat", 1.0))
	var product: Variant = action.get("product", null)
	if success:
		var income := 0
		if product != null:
			var pf := price_factor(state, did, product)
			income = int(round(float(action.get("base_payout", 0)) * pf * payout_mult))
			dd["supply"][str(product)] = float(dd["supply"][str(product)]) + float(action.get("supply", 1.0))
		state["money"][faction] = int(state["money"][faction]) + income
		var extra := ""
		if action.get("claim", false):
			var old: String = str(dd["control"])
			dd["control"] = faction
			if old == "":
				extra = " The district is now %s." % ("yours" if is_player else "under Vasko control")
			elif old != faction:
				extra = " The district was taken from %s." % family_name(old)
		if action.has("heat_relief"):
			var rel: Dictionary = action["heat_relief"]
			for layer in LAYERS:
				dd["heat"][layer] = clampf(float(dd["heat"][layer]) - float(rel.get(layer, 0)), 0.0, 100.0)
			extra += " Heat falls."
		_add_heat(dd, float(action.get("heat", 0)) * heat_mult)
		var money_txt := (" for $%d" % income) if income > 0 else ""
		_add_line(report, key, "%s%s in %s paid off%s.%s" % [prefix, action["name"], dname, money_txt, extra])
		_hazards(state, action, crew, did, rng, 0.25, report, is_player)
	else:
		_add_heat(dd, float(action.get("heat", 0)) * heat_mult * 1.25)
		_add_line(report, key, "%s%s in %s went wrong. The crew came home empty." % [prefix, action["name"], dname])
		_hazards(state, action, crew, did, rng, 1.0, report, is_player)

static func _hazards(state: Dictionary, action: Dictionary, crew: Array, did: String, rng: RandomNumberGenerator, scale: float, report: Dictionary, is_player: bool) -> void:
	var d := data()
	var dd: Dictionary = state["districts"][did]
	var dname := district_name(did)
	var base := float(action.get("risk", 0.1)) * scale
	var week := int(state["week"])
	for cid in crew:
		var ch: Dictionary = state["characters"][cid]
		var arrest_mult := 1.0
		var injury_mult := 1.0
		for t in ch["traits"]:
			var tr: Dictionary = d["traits"].get(t, {})
			arrest_mult *= float(tr.get("arrest", 1.0))
			injury_mult *= float(tr.get("injury", 1.0))
		var arrest_p := clampf(base * arrest_mult * (0.55 + float(dd["heat"]["city"]) / 160.0), 0.0, 0.9)
		var injury_p := clampf(base * injury_mult * 0.6, 0.0, 0.9)
		if rng.randf() < arrest_p:
			ch["status"] = "jailed"
			ch["busy_weeks"] = rng.randi_range(3, 5)
			ch["memory"].append("Got arrested on a job in %s (week %d)." % [dname, week])
			if is_player:
				ch["opinion"] = clampi(int(ch["opinion"]) - 5, -100, 100)
			_add_line(report, "notices" if is_player else "rival", "%s%s was arrested in %s. Sentence: %d weeks." % ["" if is_player else "Vaskos: ", ch["name"], dname, int(ch["busy_weeks"])])
		elif rng.randf() < injury_p:
			ch["status"] = "injured"
			ch["busy_weeks"] = rng.randi_range(1, 2)
			ch["memory"].append("Got hurt on a job in %s (week %d)." % [dname, week])
			_add_line(report, "notices" if is_player else "rival", "%s%s was hurt in %s and rests for %d week(s)." % ["" if is_player else "Vaskos: ", ch["name"], dname, int(ch["busy_weeks"])])

static func _collect_income(state: Dictionary, report: Dictionary) -> void:
	for did in state["districts"].keys():
		var dd: Dictionary = state["districts"][did]
		var owner: String = str(dd["control"])
		if owner == "":
			continue
		var income := racket_income(state, did)
		state["money"][owner] = int(state["money"][owner]) + income
		if owner == "player":
			_add_line(report, "notices", "Rackets in %s paid $%d." % [district_name(did), income])
		else:
			_add_line(report, "rival", "The Vaskos collected $%d from rackets in %s." % [income, district_name(did)])

static func _update_prices(state: Dictionary, report: Dictionary) -> void:
	var d := data()
	var last_avg: Dictionary = state["flags"].get("last_avg_price", {})
	var new_avg := {}
	for p in d["city"]["products"]:
		var total := 0.0
		for did in state["districts"].keys():
			var dd: Dictionary = state["districts"][did]
			var sup := float(dd["supply"][p])
			var price := float(dd["price"][p])
			price = price + (base_price(did, p) - price) * 0.10 - sup * 5.0
			dd["supply"][p] = maxf(0.0, sup - 0.7)
			dd["price"][p] = snappedf(clampf(price, 35.0, 160.0), 0.1)
			total += float(dd["price"][p])
		var avg := total / float(state["districts"].size())
		new_avg[p] = avg
		var line := "%s: $%d" % [product_name(p), int(round(avg))]
		if last_avg.has(p):
			var change := int(round(avg)) - int(round(float(last_avg[p])))
			if change != 0:
				line += " (%+d)" % change
			else:
				line += " (steady)"
		_add_line(report, "market", line)
	state["flags"]["last_avg_price"] = new_avg

static func _update_districts(state: Dictionary) -> void:
	for did in state["districts"].keys():
		var h: Dictionary = state["districts"][did]["heat"]
		h["city"] = maxf(0.0, float(h["city"]) * 0.94 - 1.0)
		h["state"] = maxf(0.0, float(h["state"]) * 0.96 - 0.3)
		h["national"] = maxf(0.0, float(h["national"]) * 0.98 - 0.1)

static func _update_characters(state: Dictionary, report: Dictionary) -> void:
	for cid in state["characters"].keys():
		var ch: Dictionary = state["characters"][cid]
		if ch["status"] == "free":
			continue
		ch["busy_weeks"] = int(ch["busy_weeks"]) - 1
		if int(ch["busy_weeks"]) <= 0:
			ch["busy_weeks"] = 0
			var what: String = "out of prison" if ch["status"] == "jailed" else "back on his feet"
			ch["status"] = "free"
			if ch["faction"] == "player":
				_add_line(report, "notices", "%s is %s and ready for work." % [ch["name"], what])

static func _heat_summary(state: Dictionary) -> Array:
	var out := []
	var d := data()
	for def in d["city"]["districts"]:
		var did: String = def["id"]
		var dd: Dictionary = state["districts"][did]
		var lvl := heat_level(dd)
		if lvl < 22.0:
			continue
		var owner_txt := ""
		if dd["control"] == "player":
			owner_txt = " (yours)"
		elif dd["control"] == "rival":
			owner_txt = " (Vasko)"
		out.append("%s%s: city %d, state %d, national %d" % [
			district_name(did), owner_txt,
			int(round(float(dd["heat"]["city"]))),
			int(round(float(dd["heat"]["state"]))),
			int(round(float(dd["heat"]["national"]))),
		])
	return out

# ---------------------------------------------------------------------------
# Rival AI: acts every tick from the same action list as the player
# ---------------------------------------------------------------------------

static func _ai_pick_crew(state: Dictionary, action: Dictionary, free: Array, rng: RandomNumberGenerator) -> Array:
	var scored := []
	for cid in free:
		scored.append({"id": cid, "power": total_power(action, [cid], state)})
	scored.sort_custom(func(a, b): return a["power"] > b["power"])
	var n := 1
	if free.size() >= 2 and (int(action.get("difficulty", 45)) >= 46 or rng.randf() < 0.5):
		n = 2
	var crew := []
	for i in range(mini(n, scored.size())):
		crew.append(scored[i]["id"])
	return crew

static func _rival_turn(state: Dictionary, rng: RandomNumberGenerator, report: Dictionary) -> void:
	if not bool(state["flags"].get("ai_enabled", true)):
		return
	var d := data()
	var faction := "rival"
	var free := []
	var busy := busy_ids(state)
	for cid in state["characters"].keys():
		var ch: Dictionary = state["characters"][cid]
		if ch["faction"] == faction and ch["status"] == "free" and not busy.has(cid):
			free.append(cid)
	if free.is_empty():
		return
	var best := {}
	var best_score := -999.0
	var purse := int(state["money"][faction])
	for jid in d["jobs_by_id"].keys():
		var action: Dictionary = d["jobs_by_id"][jid]
		if purse < int(action.get("cost", 0)):
			continue
		# The Vaskos keep a reserve before they spend on a takeover.
		if action.get("claim", false) and action.get("product", null) == null and purse < 1400:
			continue
		for did in state["districts"].keys():
			var dd: Dictionary = state["districts"][did]
			if action.get("claim", false) and dd["control"] == faction:
				continue
			var crew := _ai_pick_crew(state, action, free, rng)
			var chance := job_chance(state, action, crew)
			var heat_now := heat_level(dd)
			var score := 0.0
			if action.get("product", null) == null:
				score = 0.9 - heat_now * 0.02
				if dd["control"] == "player":
					score += 0.25
			else:
				var payout := float(action.get("base_payout", 0)) * price_factor(state, did, action.get("product", null))
				score = chance * payout / 900.0 + float(action.get("ai_bonus", 0.0)) - heat_now * float(action.get("heat", 0)) / 400.0
				if str(action.get("product", "")) == "protection" and dd["control"] == "":
					score += 0.45
				if str(action.get("product", "")) == "favor" and heat_now > 35.0:
					score += 1.0
			score += rng.randf() * 0.9
			if score > best_score:
				best_score = score
				best = {"kind": "job", "action": jid, "district": did, "crew": crew}
	var instant: Dictionary = d["instant_by_id"]["lie_low"]
	var hot := hottest_district(state, "")
	if hot != "":
		var hl := heat_level(state["districts"][hot])
		if hl > 28.0:
			var score2 := (hl - 28.0) / 22.0 + rng.randf() * 0.5
			if score2 > best_score:
				best_score = score2
				best = {"kind": "instant", "action": "lie_low", "district": hot, "crew": []}
	if best.is_empty():
		return
	if best["kind"] == "instant":
		_apply_lie_low(state, instant, faction, [])
		_add_line(report, "rival", "The Vaskos lie low. Patrols thin out in %s." % district_name(best["district"]))
		return
	var chosen: Dictionary = d["jobs_by_id"][best["action"]]
	state["jobs"].append({
		"faction": faction,
		"job": best["action"],
		"district": best["district"],
		"crew": best["crew"],
		"weeks_left": int(chosen["duration"]),
		"started": int(state["week"]),
	})
	_add_line(report, "rival", "The Vaskos start a %s in %s." % [chosen["name"].to_lower(), district_name(best["district"])])

# ---------------------------------------------------------------------------
# Events
# ---------------------------------------------------------------------------

static func _roll_event(state: Dictionary, rng: RandomNumberGenerator) -> void:
	if state["pending_event"] != null:
		return
	if int(state["week"]) - int(state["flags"]["event_week"]) < 3:
		return
	if rng.randf() > 0.22:
		return
	var d := data()
	var pool := []
	for ev in d["events"].get("events", []):
		if int(state["week"]) >= int(ev.get("min_week", 1)) and not state["flags"]["events_seen"].has(ev["id"]):
			pool.append(ev)
	if pool.is_empty():
		state["flags"]["events_seen"] = []
		for ev in d["events"].get("events", []):
			if int(state["week"]) >= int(ev.get("min_week", 1)):
				pool.append(ev)
	if pool.is_empty():
		return
	var total := 0.0
	for ev in pool:
		total += float(ev.get("weight", 1))
	var pick := rng.randf() * total
	var chosen: Dictionary = pool[0]
	for ev in pool:
		pick -= float(ev.get("weight", 1))
		if pick <= 0.0:
			chosen = ev
			break
	state["pending_event"] = {"id": chosen["id"], "week": int(state["week"])}
	state["flags"]["event_week"] = int(state["week"])
	state["flags"]["events_seen"].append(chosen["id"])

# ---------------------------------------------------------------------------
# Rule-based automation (policy)
# ---------------------------------------------------------------------------

static func default_policy() -> Dictionary:
	## Start with every default rule from data/rules.json switched on.
	var rules := {}
	for def in data()["rules"].get("rules", []):
		var rid: String = str(def["id"])
		var vals := {"enabled": bool(def.get("enabled", true))}
		for f in def.get("fields", []):
			var key: String = str(f["key"])
			vals[key] = def.get(key, 0)
		rules[rid] = vals
	return {"enabled": true, "rules": rules}

static func ensure_policy(state: Dictionary) -> void:
	## Add the policy block to old saves and fill in any new rules or fields.
	if not state.has("policy") or typeof(state["policy"]) != TYPE_DICTIONARY:
		state["policy"] = default_policy()
		return
	var policy: Dictionary = state["policy"]
	if not policy.has("enabled"):
		policy["enabled"] = true
	if not policy.has("rules") or typeof(policy["rules"]) != TYPE_DICTIONARY:
		policy["rules"] = {}
	var defaults := default_policy()
	for rid in defaults["rules"].keys():
		if not policy["rules"].has(rid) or typeof(policy["rules"][rid]) != TYPE_DICTIONARY:
			policy["rules"][rid] = defaults["rules"][rid]
		else:
			for k in defaults["rules"][rid].keys():
				if not policy["rules"][rid].has(k):
					policy["rules"][rid][k] = defaults["rules"][rid][k]

static func rule_value(state: Dictionary, def: Dictionary, key: String) -> Variant:
	var rid: String = str(def["id"])
	var vals: Dictionary = state.get("policy", {}).get("rules", {}).get(rid, {})
	if vals.has(key):
		return vals[key]
	return def.get(key, 0)

static func rule_is_on(state: Dictionary, def: Dictionary) -> bool:
	var rid: String = str(def["id"])
	var vals: Dictionary = state.get("policy", {}).get("rules", {}).get(rid, {})
	return bool(vals.get("enabled", def.get("enabled", true)))

static func policy_is_on(state: Dictionary) -> bool:
	return bool(state.get("policy", {}).get("enabled", true))

static func active_rule_count(state: Dictionary) -> int:
	## Number of rules switched on (0 when the whole automation is off).
	if not policy_is_on(state):
		return 0
	var n := 0
	for def in data()["rules"].get("rules", []):
		if rule_is_on(state, def):
			n += 1
	return n

static func _first_name(state: Dictionary, cid: String) -> String:
	return str(state["characters"][cid]["name"]).split(" ")[0]

static func _names_short(state: Dictionary, ids: Array) -> String:
	var names := []
	for cid in ids:
		names.append(_first_name(state, cid))
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, names.size() - 1)) + " and " + names[names.size() - 1]

static func _policy_free(state: Dictionary, used: Array) -> Array:
	## Player characters that can still be given an order this week.
	var out := []
	var busy := busy_ids(state)
	for cid in state["characters"].keys():
		var ch: Dictionary = state["characters"][cid]
		if ch["faction"] != "player" or ch["status"] != "free":
			continue
		if busy.has(cid) or used.has(cid):
			continue
		out.append(cid)
	return out

static func _policy_best_crew(state: Dictionary, action: Dictionary, free: Array, max_n: int) -> Array:
	var scored := []
	for cid in free:
		scored.append({"id": cid, "power": total_power(action, [cid], state)})
	scored.sort_custom(func(a, b): return a["power"] > b["power"])
	var crew := []
	for i in range(mini(max_n, scored.size())):
		crew.append(scored[i]["id"])
	# A weak helper can lower the odds, so drop any that do not help.
	while crew.size() > 1 and job_chance(state, action, crew) < job_chance(state, action, [crew[0]]):
		crew.pop_back()
	return crew

static func _policy_open_district(state: Dictionary) -> String:
	## Coolest district that no family holds. Ties go to the richer racket.
	var best := ""
	var best_heat := 999.0
	var best_racket := -1
	for did in state["districts"].keys():
		var dd: Dictionary = state["districts"][did]
		if str(dd["control"]) != "":
			continue
		var lvl := heat_level(dd)
		var racket := int(racket_income(state, did))
		if lvl < best_heat or (lvl == best_heat and racket > best_racket):
			best = did
			best_heat = lvl
			best_racket = racket
	return best

static func apply_policy(state: Dictionary, report: Dictionary) -> void:
	## Run the player's rules for the coming week. Each rule acts only when its
	## condition is met and writes one short line into report["automation"].
	if not report.has("automation"):
		report["automation"] = []
	if game_result(state) != RESULT_PLAYING:
		return
	if not policy_is_on(state):
		return
	ensure_policy(state)
	var d := data()
	var defs: Array = d["rules"].get("rules", [])
	var used := []
	# Hold cash is a guard, so read it before any rule that can spend.
	var held_cash := false
	var hold_floor := 0
	var hold_name := "Hold cash"
	for def in defs:
		if str(def.get("kind", "")) == "hold_cash" and rule_is_on(state, def):
			hold_floor = int(rule_value(state, def, "floor"))
			held_cash = int(state["money"]["player"]) < hold_floor
			hold_name = str(def.get("name", "Hold cash"))
	var hold_blocked := false
	for def in defs:
		if not rule_is_on(state, def):
			continue
		var kind: String = str(def.get("kind", ""))
		var rname: String = str(def.get("name", def["id"]))
		match kind:
			"lie_low":
				var threshold := float(rule_value(state, def, "heat_threshold"))
				var did := hottest_district(state, "player")
				if did == "":
					continue
				var lvl := heat_level(state["districts"][did])
				if lvl < threshold:
					continue
				var free := _policy_free(state, used)
				if free.is_empty():
					continue
				var cid: String = str(free[0])
				var res := start_action(state, "lie_low", did, [cid])
				if not res["ok"]:
					continue
				used.append(cid)
				report["automation"].append("Rule: %s. Heat in %s is %d, so %s rested." % [rname, district_name(did), int(round(lvl)), _first_name(state, cid)])
			"expand":
				var min_money := int(rule_value(state, def, "min_money"))
				if held_cash:
					if int(state["money"]["player"]) >= min_money:
						hold_blocked = true
					continue
				if int(state["money"]["player"]) < min_money:
					continue
				var target := _policy_open_district(state)
				if target == "":
					continue
				var action_id := str(def.get("job", "expand"))
				if not d["jobs_by_id"].has(action_id):
					continue
				var action: Dictionary = d["jobs_by_id"][action_id]
				var free2 := _policy_free(state, used)
				if free2.is_empty():
					continue
				var crew := _policy_best_crew(state, action, free2, 2)
				var res2 := start_action(state, action_id, target, crew)
				if not res2["ok"]:
					continue
				used.append_array(crew)
				report["automation"].append("Rule: %s. Funds are $%d, above $%d, so %s moved on %s." % [rname, int(state["money"]["player"]), min_money, _names_short(state, crew), district_name(target)])
			"job":
				var min_payout := float(rule_value(state, def, "min_payout"))
				var min_chance := float(rule_value(state, def, "min_chance"))
				while true:
					var free3 := _policy_free(state, used)
					if free3.is_empty():
						break
					var cid2: String = str(free3[0])
					used.append(cid2)
					var best := {}
					var best_score := 0.0
					for jdef in d["jobs"]["jobs"]:
						if jdef.get("auto", true) == false:
							continue
						var job_id: String = str(jdef["id"])
						var cost := int(jdef.get("cost", 0))
						if cost > int(state["money"]["player"]):
							continue
						for did2 in state["districts"].keys():
							var dd: Dictionary = state["districts"][did2]
							# Leave taking a district from the Vaskos to the player.
							if jdef.get("claim", false) and dd["control"] == "rival":
								continue
							var chance := job_chance(state, jdef, [cid2])
							if chance < min_chance:
								continue
							var take := int(payout_preview(state, jdef, did2))
							var expected := float(take) * chance
							if expected < min_payout:
								continue
							if cost > 0 and held_cash:
								hold_blocked = true
								continue
							if expected > best_score:
								best_score = expected
								best = {"job": job_id, "district": did2, "chance": chance, "take": take}
					if best.is_empty():
						continue
					var res3 := start_action(state, str(best["job"]), str(best["district"]), [cid2])
					if not res3["ok"]:
						continue
					var jaction: Dictionary = d["jobs_by_id"][best["job"]]
					report["automation"].append("Rule: %s. %s took a %s in %s: %d%% chance of $%d." % [rname, _first_name(state, cid2), jaction["name"], district_name(str(best["district"])), int(round(float(best["chance"]) * 100.0)), int(best["take"])])
			_:
				pass
	if hold_blocked:
		report["automation"].append("Rule: %s. Funds are $%d, below the $%d floor, so the family kept its cash." % [hold_name, int(state["money"]["player"]), hold_floor])

# ---------------------------------------------------------------------------
# Save / load
# ---------------------------------------------------------------------------

static func to_json(state: Dictionary) -> String:
	return JSON.stringify(state)

static func from_json(text: String) -> Dictionary:
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return {}
	var parsed: Variant = parser.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var st: Dictionary = parsed
	if not st.has("districts") or not st.has("characters"):
		return {}
	ensure_policy(st)
	return st
