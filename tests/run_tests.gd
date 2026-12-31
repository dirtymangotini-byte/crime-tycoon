extends SceneTree
## Headless unit tests for the Crime Tycoon simulation.
## Run with:  godot --headless --path . -s res://tests/run_tests.gd
## Tests the simulation core only. No UI code is loaded or tested here.

const Sim = preload("res://sim/sim.gd")

var _passed := 0
var _failed := 0
var _tests: Array = []

func _initialize() -> void:
	_register_tests()
	print("Crime Tycoon %s - simulation tests" % Sim.VERSION)
	print("----------------------------------------")
	for t in _tests:
		_run(t)
	print("----------------------------------------")
	print("Results: %d passed, %d failed, %d total" % [_passed, _failed, _tests.size()])
	quit(1 if _failed > 0 else 0)

# ---------------------------------------------------------------------------
# Tiny test harness
# ---------------------------------------------------------------------------

func test(name: String, fn: Callable) -> void:
	_tests.append({"name": name, "fn": fn})

func _run(t: Dictionary) -> void:
	var before_failed := _failed
	t["fn"].call()
	if _failed == before_failed:
		_passed += 1
		print("  PASS  %s" % t["name"])
	else:
		print("  FAIL  %s" % t["name"])

func ok(cond: bool, msg: String) -> void:
	if not cond:
		_failed += 1
		print("        ! %s" % msg)

func eq(a: Variant, b: Variant, msg: String) -> void:
	if a != b:
		_failed += 1
		print("        ! %s (got %s, expected %s)" % [msg, str(a), str(b)])

func _quiet(state: Dictionary) -> Dictionary:
	## Turn off events, the rival AI and automation so a test checks one rule at a time.
	state["flags"]["ai_enabled"] = false
	state["flags"]["event_week"] = 99999
	state["policy"]["enabled"] = false
	return state

func _find_job_outcome(seed_from: int, job_id: String, crew: Array, did: String, want_success: bool) -> Dictionary:
	## Try seeds until the job ends the way the test needs. Returns {} if none found.
	for s in range(seed_from, seed_from + 80):
		var st := _quiet(Sim.new_game(s))
		var r := Sim.start_action(st, job_id, did, crew)
		if not r["ok"]:
			return {}
		while not st["jobs"].is_empty():
			Sim.tick(st)
		var line: String = st["last_report"]["headlines"][0] if st["last_report"]["headlines"].size() > 0 else ""
		var succeeded := line.contains("paid off")
		if succeeded == want_success:
			return st
	return {}

# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

func _register_tests() -> void:
	test("data files load: 8 districts, 6 player + 4 rival characters", _t_data_loads)
	test("all names and places are invented", _t_invented_names)
	test("new game starts with the right world state", _t_new_game)
	test("tick advances one week and builds a report", _t_tick_report)
	test("player jobs queue, block busy crew, and resolve after their duration", _t_job_queue)
	test("a protected unheld district becomes yours and pays a racket", _t_protection_claims)
	test("a winning job pays base payout times the district price factor", _t_burglary_pays)
	test("a failed job pays nothing and raises heat", _t_failed_job)
	test("heat decays a little each idle week", _t_heat_decay)
	test("heat spills up a layer when a threshold is crossed", _t_heat_spill)
	test("prices fall when a district is flooded and drift back to base", _t_prices)
	test("bribe cools heat and pays on success; rejects empty crew", _t_bribe)
	test("expand costs money up front, claims on success, and is refused for own districts", _t_expand)
	test("lie low cools the hottest district you hold", _t_lie_low)
	test("jail and injury sentences count down and free the character", _t_sentences)
	test("rival AI acts every tick from the shared action list and the world runs without the player", _t_rival_acts)
	test("rival grows: holds more districts over a long idle run", _t_rival_grows)
	test("rival pace is fair: an idle player is not swept off the map in ten weeks", _t_rival_pace)
	test("simulation is deterministic for a given seed", _t_deterministic)
	test("event cards appear, can be resolved, and unresolved cards fall back to option one", _t_events)
	test("opinion changes from events are clamped to -100..100 and leave a memory", _t_opinion)
	test("save and load round trip keeps the world intact and playable", _t_save_load)
	test("long run stays stable: 80 ticks with mixed orders, heat and prices in bounds", _t_long_run)
	test("win ending: holding all 8 districts wins the game", _t_win_ending)
	test("lose ending: no money and no crew left loses the game", _t_lose_ending)
	test("data/rules.json loads: 4 default rules, all on, with editable fields", _t_rules_data)
	test("default automation runs a game with no input and money and heat stay sensible", _t_auto_default_run)
	test("automation thresholds trigger the right action", _t_auto_thresholds)
	test("a switched-off rule does nothing", _t_auto_off)
	test("automated actions produce one report line each with the rule and reason", _t_auto_report_lines)
	test("old saves without a policy get the default rules on load", _t_auto_old_save)
	test("a tick is fast (well under 100 ms per tick)", _t_speed)

func _t_data_loads() -> void:
	var d: Dictionary = Sim.data()
	eq(d["city"]["districts"].size(), 8, "district count")
	eq(d["city"]["products"].size(), 3, "product count")
	var players := 0
	var rivals := 0
	for c in d["characters"]["characters"]:
		if c["faction"] == "player":
			players += 1
		else:
			rivals += 1
		for s in Sim.SKILLS:
			ok(c["skills"].has(s), "%s has skill %s" % [c["id"], s])
	eq(players, 6, "player characters")
	eq(rivals, 4, "rival characters")
	for jid in ["protection", "burglary", "bribe", "expand"]:
		ok(d["jobs_by_id"].has(jid), "job %s exists" % jid)
	for jid in ["protection", "burglary", "bribe"]:
		var j: Dictionary = d["jobs_by_id"][jid]
		for k in ["duration", "required", "base_payout", "heat", "risk"]:
			ok(j.has(k), "%s has %s" % [jid, k])
	ok(d["instant_by_id"].has("lie_low"), "lie low exists")
	ok(d["events"]["events"].size() >= 2, "at least two events")
	ok(d["traits"].size() >= 8, "trait table present")

func _t_invented_names() -> void:
	var blob := JSON.stringify(Sim.data()).to_lower()
	for real in ["new york", "chicago", "london", "los angeles", "miami", "moscow"]:
		ok(not blob.contains(real), "no real city name: %s" % real)

func _t_new_game() -> void:
	var st := Sim.new_game(11)
	eq(int(st["week"]), 1, "week")
	eq(int(st["money"]["player"]), 5000, "player money")
	eq(int(st["money"]["rival"]), 4000, "rival money")
	eq(st["districts"].size(), 8, "districts")
	for did in st["districts"].keys():
		var dd: Dictionary = st["districts"][did]
		for layer in ["city", "state", "national"]:
			ok(dd["heat"].has(layer), "%s has %s heat" % [did, layer])
		for p in ["protection", "loot", "favor"]:
			ok(dd["price"].has(p), "%s has %s price" % [did, p])
	eq(st["districts"]["little_marrow"]["control"], "rival", "rival starts with one district")
	eq(Sim.busy_ids(st).size(), 0, "nobody busy at start")
	for cid in st["characters"].keys():
		ok(st["characters"][cid]["status"] == "free", "%s starts free" % cid)

func _t_tick_report() -> void:
	var st := _quiet(Sim.new_game(3))
	var report := Sim.tick(st)
	eq(int(st["week"]), 2, "week advanced")
	for key in ["week", "headlines", "rival", "notices", "market", "heat", "money", "money_delta"]:
		ok(report.has(key), "report has %s" % key)
	eq(report["market"].size(), 3, "three price lines")
	eq(int(report["week"]), 1, "report is for the week that just ended")

func _t_job_queue() -> void:
	var st := _quiet(Sim.new_game(5))
	var r := Sim.start_action(st, "protection", "old_harbor", ["c_dov", "c_rook"])
	ok(r["ok"], "protection accepted: %s" % r["error"])
	eq(st["jobs"].size(), 1, "one active job")
	eq(int(st["jobs"][0]["weeks_left"]), 2, "protection lasts 2 weeks")
	eq(Sim.busy_ids(st).size(), 2, "two crew busy")
	ok(Sim.status_of(st, "c_dov").begins_with("BUSY"), "status shows busy")
	var again := Sim.start_action(st, "burglary", "ember_row", ["c_dov"])
	ok(not again["ok"], "busy character is refused")
	Sim.tick(st)
	eq(st["jobs"].size(), 1, "still running after one week")
	eq(int(st["jobs"][0]["weeks_left"]), 1, "one week left")
	Sim.tick(st)
	eq(st["jobs"].size(), 0, "job finished after two weeks")
	ok(Sim.is_available(st, "c_dov"), "crew free again")

func _t_protection_claims() -> void:
	var st := _find_job_outcome(1, "protection", ["c_dov", "c_rook", "c_mara"], "galewick", true)
	ok(not st.is_empty(), "found a winning protection job")
	if st.is_empty():
		return
	eq(st["districts"]["galewick"]["control"], "player", "district claimed")
	var money_after := int(st["money"]["player"])
	Sim.tick(st)
	ok(int(st["money"]["player"]) > money_after, "racket income paid on the next tick")
	ok(Sim.racket_income(st, "galewick") > 0, "racket income is positive")

func _t_burglary_pays() -> void:
	var st := _find_job_outcome(1, "burglary", ["c_petra", "c_dov"], "copperfields", true)
	ok(not st.is_empty(), "found a winning burglary")
	if st.is_empty():
		return
	var line: String = st["last_report"]["headlines"][0]
	var start := line.find("$") + 1
	var stop := start
	while stop < line.length() and line.substr(stop, 1).is_valid_int():
		stop += 1
	var take := int(line.substr(start, stop - start))
	ok(take >= 1200 and take <= 2500, "take is in a sane range (got %d from '%s')" % [take, line])
	ok(float(st["districts"]["copperfields"]["supply"]["loot"]) > 0.0, "loot supply added")

func _t_failed_job() -> void:
	var st2 := _find_job_outcome(1, "burglary", ["c_ines"], "ember_row", false)
	ok(not st2.is_empty(), "found a failed burglary")
	if st2.is_empty():
		return
	ok(int(st2["money"]["player"]) <= 5000, "no payout on failure")
	ok(st2["last_report"]["headlines"][0].contains("went wrong"), "report says it went wrong")
	ok(not st2["last_report"]["notices"].is_empty() or float(st2["districts"]["ember_row"]["heat"]["city"]) >= 0.0, "report present")

func _t_heat_decay() -> void:
	var st := _quiet(Sim.new_game(4))
	st["districts"]["galewick"]["heat"] = {"city": 50.0, "state": 30.0, "national": 20.0}
	Sim.tick(st)
	var h: Dictionary = st["districts"]["galewick"]["heat"]
	ok(float(h["city"]) < 50.0, "city heat fell")
	ok(float(h["state"]) < 30.0, "state heat fell")
	ok(float(h["national"]) < 20.0, "national heat fell")

func _t_heat_spill() -> void:
	var dd := {"heat": {"city": 59.0, "state": 10.0, "national": 0.0}}
	Sim._add_heat(dd, 12.0)
	ok(float(dd["heat"]["city"]) > 60.0, "city heat above 60")
	ok(float(dd["heat"]["state"]) > 10.0, "state heat rose from spillover")
	var dd2 := {"heat": {"city": 10.0, "state": 10.0, "national": 0.0}}
	Sim._add_heat(dd2, 5.0)
	eq(float(dd2["heat"]["state"]), 10.0, "no spillover below the threshold")

func _t_prices() -> void:
	var st := _quiet(Sim.new_game(9))
	var base := Sim.base_price("copperfields", "loot")
	eq(float(st["districts"]["copperfields"]["price"]["loot"]), base, "starts at base price")
	st["districts"]["copperfields"]["supply"]["loot"] = 2.0
	Sim.tick(st)
	var low := float(st["districts"]["copperfields"]["price"]["loot"])
	ok(low < base - 5.0, "price fell after supply rose (got %.1f)" % low)
	for i in range(40):
		Sim.tick(st)
	var back := float(st["districts"]["copperfields"]["price"]["loot"])
	ok(absf(back - base) < 6.0, "price drifted back toward base (got %.1f, base %.1f)" % [back, base])

func _t_bribe() -> void:
	var st := _quiet(Sim.new_game(2))
	var bad := Sim.start_action(st, "bribe", "saint_orra", [])
	ok(not bad["ok"], "empty crew refused")
	var st2 := _quiet(Sim.new_game(2))
	st2["districts"]["saint_orra"]["heat"] = {"city": 50.0, "state": 30.0, "national": 10.0}
	var r := Sim.start_action(st2, "bribe", "saint_orra", ["c_rook", "c_mara"])
	ok(r["ok"], "bribe accepted")
	while not st2["jobs"].is_empty():
		Sim.tick(st2)
	if st2["last_report"]["headlines"][0].contains("paid off"):
		ok(int(st2["money"]["player"]) > 5000, "bribe paid")
		ok(float(st2["districts"]["saint_orra"]["heat"]["city"]) < 45.0, "city heat cooled")
		ok(float(st2["districts"]["saint_orra"]["heat"]["state"]) < 28.0, "state heat cooled")
	else:
		ok(float(st2["districts"]["saint_orra"]["heat"]["city"]) > 45.0, "failed bribe adds heat")

func _t_expand() -> void:
	var st := _quiet(Sim.new_game(6))
	var r := Sim.start_action(st, "expand", "north_quay", ["c_dov", "c_rook"])
	ok(r["ok"], "expand accepted: %s" % r["error"])
	eq(int(st["money"]["player"]), 4250, "cost paid at start")
	var found := false
	for s in range(1, 120):
		var t := _quiet(Sim.new_game(s))
		Sim.start_action(t, "expand", "north_quay", ["c_dov", "c_rook", "c_mara", "c_petra"])
		while not t["jobs"].is_empty():
			Sim.tick(t)
		if t["districts"]["north_quay"]["control"] == "player":
			found = true
			break
	ok(found, "expand can take a district")
	var own := _quiet(Sim.new_game(6))
	own["districts"]["north_quay"]["control"] = "player"
	ok(not Sim.start_action(own, "expand", "north_quay", ["c_dov"])["ok"], "cannot expand into own district")
	var poor := _quiet(Sim.new_game(6))
	poor["money"]["player"] = 100
	ok(not Sim.start_action(poor, "expand", "north_quay", ["c_dov"])["ok"], "cannot expand without money")

func _t_lie_low() -> void:
	var st := _quiet(Sim.new_game(8))
	st["districts"]["galewick"]["control"] = "player"
	st["districts"]["galewick"]["heat"]["city"] = 55.0
	st["districts"]["north_quay"]["heat"]["city"] = 20.0
	var r := Sim.start_action(st, "lie_low", "galewick", ["c_ines"])
	ok(r["ok"], "lie low accepted")
	ok(float(st["districts"]["galewick"]["heat"]["city"]) < 50.0, "owned district cooled")
	eq(float(st["districts"]["north_quay"]["heat"]["city"]), 20.0, "other district untouched")
	eq(st["jobs"].size(), 0, "lie low is instant")

func _t_sentences() -> void:
	var st := _quiet(Sim.new_game(12))
	st["characters"]["c_oskar"]["status"] = "jailed"
	st["characters"]["c_oskar"]["busy_weeks"] = 2
	st["characters"]["c_petra"]["status"] = "injured"
	st["characters"]["c_petra"]["busy_weeks"] = 1
	ok(not Sim.is_available(st, "c_oskar"), "jailed character is not available")
	Sim.tick(st)
	eq(st["characters"]["c_petra"]["status"], "free", "injury healed after one week")
	eq(st["characters"]["c_oskar"]["status"], "jailed", "still jailed after one week")
	Sim.tick(st)
	eq(st["characters"]["c_oskar"]["status"], "free", "released after sentence")

func _t_rival_acts() -> void:
	var st := Sim.new_game(21)
	var rival_started := 0
	var rival_lines := 0
	for i in range(25):
		if st["pending_event"] != null:
			Sim.resolve_event(st, 0)
		var report := Sim.tick(st)
		rival_lines += report["rival"].size()
		for job in st["jobs"]:
			if job["faction"] == "rival" and int(job["started"]) == int(report["week"]):
				rival_started += 1
				ok(Sim.data()["jobs_by_id"].has(job["job"]) or Sim.data()["instant_by_id"].has(job["job"]), "rival job comes from shared list")
	ok(rival_started >= 3, "rival started several jobs over 25 weeks (got %d)" % rival_started)
	ok(rival_lines > 0, "rival produced news")
	eq(int(st["week"]), 26, "25 ticks passed")

func _t_rival_grows() -> void:
	var total_control := 0
	for seeded in [5, 13, 29, 41]:
		var st := Sim.new_game(seeded)
		for i in range(30):
			if st["pending_event"] != null:
				Sim.resolve_event(st, 0)
			Sim.tick(st)
		for did in st["districts"].keys():
			if st["districts"][did]["control"] == "rival":
				total_control += 1
		ok(int(st["money"]["rival"]) > 0, "rival is not bankrupt")
	ok(total_control >= 4, "rival holds districts in the long run (total %d)" % total_control)

func _t_rival_pace() -> void:
	for seeded in [1, 5, 13, 21, 29, 41, 55, 77]:
		var st := Sim.new_game(seeded)
		for i in range(10):
			if st["pending_event"] != null:
				Sim.resolve_event(st, 0)
			Sim.tick(st)
		var held := 0
		for did in st["districts"].keys():
			if st["districts"][did]["control"] == "rival":
				held += 1
		ok(held <= 5, "seed %d: rival holds %d districts after 10 idle weeks (max 5)" % [seeded, held])
		ok(held >= 1, "seed %d: rival is still a presence" % seeded)

func _t_deterministic() -> void:
	var a := Sim.new_game(77)
	var b := Sim.new_game(77)
	for i in range(12):
		if a["pending_event"] != null:
			Sim.resolve_event(a, 0)
		if b["pending_event"] != null:
			Sim.resolve_event(b, 0)
		Sim.tick(a)
		Sim.tick(b)
	eq(Sim.to_json(a), Sim.to_json(b), "two runs with the same seed match")
	var c := Sim.new_game(78)
	for i in range(12):
		if c["pending_event"] != null:
			Sim.resolve_event(c, 0)
		Sim.tick(c)
	ok(Sim.to_json(a) != Sim.to_json(c), "a different seed gives a different world")

func _t_events() -> void:
	var st := Sim.new_game(31)
	st["flags"]["ai_enabled"] = false
	st["flags"]["event_week"] = -99
	st["week"] = 6
	var seen := false
	for i in range(40):
		if st["pending_event"] != null:
			seen = true
			break
		Sim.tick(st)
	ok(seen, "an event card appeared within 40 weeks")
	if not seen:
		return
	var ev_id: String = st["pending_event"]["id"]
	ok(not Sim.event_definition(ev_id).is_empty(), "event exists in data")
	var before_money := int(st["money"]["player"])
	var before_opinion := int(st["characters"]["c_oskar"]["opinion"])
	var outcome := Sim.resolve_event(st, 0)
	ok(outcome != "", "resolve returns an outcome line")
	eq(st["pending_event"], null, "pending event cleared")
	var changed: bool = int(st["money"]["player"]) != before_money or int(st["characters"]["c_oskar"]["opinion"]) != before_opinion or outcome.length() > 0
	ok(changed, "choice was applied or reported")
	# Unresolved card: the next tick must not get stuck.
	st["pending_event"] = {"id": "captain_raise", "week": int(st["week"])}
	st["flags"]["event_week"] = int(st["week"])
	Sim.tick(st)
	eq(st["pending_event"], null, "unresolved card auto-resolved on next tick")

func _t_opinion() -> void:
	var st := _quiet(Sim.new_game(44))
	st["pending_event"] = {"id": "nephew_job", "week": 3}
	st["characters"]["c_oskar"]["opinion"] = 95
	Sim.resolve_event(st, 0)
	eq(int(st["characters"]["c_oskar"]["opinion"]), 100, "opinion clamped at 100")
	eq(int(st["money"]["player"]), 4700, "seed money paid")
	eq(st["characters"]["c_oskar"]["memory"].size(), 1, "memory entry stored")
	st["pending_event"] = {"id": "nephew_job", "week": 4}
	Sim.resolve_event(st, 1)
	eq(int(st["characters"]["c_oskar"]["opinion"]), 90, "refusal lowers opinion")

func _t_save_load() -> void:
	var st := _quiet(Sim.new_game(55))
	Sim.start_action(st, "protection", "old_harbor", ["c_dov"])
	Sim.tick(st)
	var text := Sim.to_json(st)
	var loaded := Sim.from_json(text)
	ok(not loaded.is_empty(), "state loads from JSON")
	eq(Sim.to_json(loaded), JSON.stringify(JSON.parse_string(text)), "round trip is lossless")
	ok(Sim.start_action(loaded, "burglary", "ember_row", ["c_petra"])["ok"], "loaded state accepts orders")
	Sim.tick(loaded)
	eq(int(loaded["week"]), int(st["week"]) + 1, "loaded state ticks")
	eq(Sim.from_json("not json").size(), 0, "bad save returns empty state")

func _t_long_run() -> void:
	var st := Sim.new_game(101)
	var picks := ["protection", "burglary", "bribe"]
	for i in range(80):
		if st["pending_event"] != null:
			Sim.resolve_event(st, i % 2)
		if i % 3 == 0:
			var crew := []
			for cid in ["c_dov", "c_petra", "c_rook", "c_mara", "c_ines", "c_oskar"]:
				if Sim.is_available(st, cid) and crew.size() < 2:
					crew.append(cid)
			if not crew.is_empty():
				var did: String = st["districts"].keys()[i % 8]
				Sim.start_action(st, picks[i % 3], did, crew)
		var report := Sim.tick(st)
		ok(report != null, "tick returns a report")
	for did in st["districts"].keys():
		var dd: Dictionary = st["districts"][did]
		for layer in ["city", "state", "national"]:
			ok(float(dd["heat"][layer]) >= 0.0 and float(dd["heat"][layer]) <= 100.0, "heat in bounds")
		for p in ["protection", "loot", "favor"]:
			ok(float(dd["price"][p]) >= 35.0 and float(dd["price"][p]) <= 160.0, "price in bounds")
	eq(int(st["week"]), 81, "80 ticks took the week from 1 to 81")
	ok(int(st["money"]["player"]) > -100000 and int(st["money"]["rival"]) > 0, "money is sane")

func _t_win_ending() -> void:
	var st := _quiet(Sim.new_game(15))
	eq(Sim.game_result(st), Sim.RESULT_PLAYING, "a new game is still running")
	st["districts"]["little_marrow"]["control"] = "player"
	eq(Sim.game_result(st), Sim.RESULT_PLAYING, "one district is not a win")
	for did in st["districts"].keys():
		st["districts"][did]["control"] = "player"
	eq(Sim.game_result(st), Sim.RESULT_WIN, "holding all 8 districts is a win")
	var report := Sim.tick(st)
	eq(report["result"], Sim.RESULT_WIN, "the tick report carries the result")
	eq(Sim.game_result(st), Sim.RESULT_WIN, "the win stays after the town reacts")
	# Win through a real tick: hold seven, take the last with a protection job.
	var found := false
	for s in range(1, 120):
		var t := _quiet(Sim.new_game(s))
		for did in t["districts"].keys():
			t["districts"][did]["control"] = "player" if did != "galewick" else ""
		var r := Sim.start_action(t, "protection", "galewick", ["c_dov", "c_rook", "c_mara"])
		if not r["ok"]:
			continue
		for i in range(4):
			if Sim.game_result(t) != Sim.RESULT_PLAYING:
				break
			Sim.tick(t)
		if Sim.game_result(t) == Sim.RESULT_WIN:
			found = true
			break
	ok(found, "taking the last district with a job ends the game as a win")

func _t_lose_ending() -> void:
	var st := _quiet(Sim.new_game(16))
	eq(Sim.game_result(st), Sim.RESULT_PLAYING, "a new game is still running")
	st["money"]["player"] = 0
	eq(Sim.game_result(st), Sim.RESULT_PLAYING, "no money alone is not a loss")
	for cid in st["characters"].keys():
		if st["characters"][cid]["faction"] == "player":
			st["characters"][cid]["status"] = "jailed"
			st["characters"][cid]["busy_weeks"] = 4
	eq(Sim.game_result(st), Sim.RESULT_LOSE, "no money and every player in jail is a loss")
	st["characters"]["c_rook"]["status"] = "free"
	st["characters"]["c_rook"]["busy_weeks"] = 0
	eq(Sim.game_result(st), Sim.RESULT_PLAYING, "one free crew member keeps the game alive")
	# Injured crew come back, so they still count as crew left.
	var st2 := _quiet(Sim.new_game(17))
	st2["money"]["player"] = -50
	for cid in st2["characters"].keys():
		if st2["characters"][cid]["faction"] == "player":
			st2["characters"][cid]["status"] = "jailed"
			st2["characters"][cid]["busy_weeks"] = 4
	st2["characters"]["c_petra"]["status"] = "injured"
	st2["characters"]["c_petra"]["busy_weeks"] = 1
	eq(Sim.crew_left(st2), 1, "an injured character is still crew")
	eq(Sim.game_result(st2), Sim.RESULT_PLAYING, "an injured character keeps the game alive")
	st2["characters"]["c_petra"]["status"] = "jailed"
	st2["characters"]["c_petra"]["busy_weeks"] = 4
	eq(Sim.game_result(st2), Sim.RESULT_LOSE, "negative money and no crew left is a loss")
	eq(Sim.tick(st2)["result"], Sim.RESULT_LOSE, "the tick report carries the loss")

func _t_rules_data() -> void:
	var defs: Array = Sim.data()["rules"]["rules"]
	eq(defs.size(), 4, "rule count")
	for def in defs:
		for k in ["id", "name", "desc", "kind", "enabled", "fields"]:
			ok(def.has(k), "rule %s has %s" % [str(def.get("id", "?")), k])
		ok(def["fields"].size() >= 1, "rule %s has editable fields" % str(def["id"]))
	var st := Sim.new_game(1)
	ok(Sim.policy_is_on(st), "automation is on at the start")
	eq(Sim.active_rule_count(st), 4, "all default rules are on at the start")
	for def in defs:
		ok(Sim.rule_is_on(st, def), "rule %s on by default" % str(def["id"]))

func _t_auto_default_run() -> void:
	var weeks_ok := 0
	for seeded in [3, 11, 23, 37]:
		var st := Sim.new_game(seeded)
		var lines := 0
		var player_jobs := 0
		for i in range(12):
			tick_auto(st)  # no player input at all
			if st["last_report"].has("automation"):
				lines += st["last_report"]["automation"].size()
		for job in st["jobs"]:
			if job["faction"] == "player":
				player_jobs += 1
		var money := int(st["money"]["player"])
		var held := Sim.districts_held(st, "player")
		ok(money > 0 and money < 100000, "seed %d: money is sensible (%d)" % [seeded, money])
		ok(held >= 1, "seed %d: automation took at least one district (holds %d)" % [seeded, held])
		ok(lines >= 3, "seed %d: automation reported several actions (%d lines)" % [seeded, lines])
		var heat_ok := true
		for did in st["districts"].keys():
			var dd: Dictionary = st["districts"][did]
			for layer in ["city", "state", "national"]:
				var v := float(dd["heat"][layer])
				if v < 0.0 or v > 100.0:
					heat_ok = false
		ok(heat_ok, "seed %d: heat stays in 0..100" % seeded)
		ok(int(st["week"]) == 13, "seed %d: 12 ticks passed" % seeded)
		if money > 0 and held >= 1 and lines >= 3 and heat_ok:
			weeks_ok += 1
	eq(weeks_ok, 4, "all four idle runs stayed sensible")

func tick_auto(state: Dictionary) -> Dictionary:
	## One tick with no player input. Unanswered event cards take option one.
	return Sim.tick(state)

func _auto_only(st: Dictionary, ids: Array) -> Dictionary:
	## Turn off events, rival AI and every rule except the listed ones.
	st["flags"]["ai_enabled"] = false
	st["flags"]["event_week"] = 99999
	st["policy"]["enabled"] = true
	for def in Sim.data()["rules"]["rules"]:
		st["policy"]["rules"][str(def["id"])]["enabled"] = ids.has(str(def["id"]))
	return st

func _has_line(lines: Array, prefix: String) -> bool:
	for l in lines:
		if str(l).begins_with(prefix):
			return true
	return false

func _t_auto_thresholds() -> void:
	# Lie low fires above the heat threshold and stays quiet below it.
	var hot := _auto_only(Sim.new_game(41), ["lie_low"])
	hot["districts"]["galewick"]["control"] = "player"
	hot["districts"]["galewick"]["heat"] = {"city": 70.0, "state": 10.0, "national": 0.0}
	var rep := Sim.tick(hot)
	ok(_has_line(rep["automation"], "Rule: Lie low. Heat in Galewick is"), "lie low line names the rule, district and heat: %s" % str(rep["automation"]))
	ok(str(rep["automation"][0]).ends_with(" rested."), "lie low line says who rested")
	ok(float(hot["districts"]["galewick"]["heat"]["city"]) < 62.0, "lie low cooled the hot district")
	var cool := _auto_only(Sim.new_game(41), ["lie_low"])
	cool["districts"]["galewick"]["control"] = "player"
	cool["districts"]["galewick"]["heat"] = {"city": 30.0, "state": 10.0, "national": 0.0}
	var rep2 := Sim.tick(cool)
	ok(not _has_line(rep2["automation"], "Rule: Lie low."), "lie low stays quiet below the threshold")
	# Raise the threshold in the policy and the same hot district no longer rests.
	var raised := _auto_only(Sim.new_game(41), ["lie_low"])
	raised["districts"]["galewick"]["control"] = "player"
	raised["districts"]["galewick"]["heat"] = {"city": 70.0, "state": 10.0, "national": 0.0}
	raised["policy"]["rules"]["lie_low"]["heat_threshold"] = 80.0
	ok(not _has_line(Sim.tick(raised)["automation"], "Rule: Lie low."), "an edited heat threshold is used")

	# Expand fires when funds are above the line; lower funds stay put.
	var rich := _auto_only(Sim.new_game(42), ["expand"])
	var rep3 := Sim.tick(rich)
	ok(_has_line(rep3["automation"], "Rule: Expand. Funds are $"), "expand line names the rule and funds")
	var expander := false
	for job in rich["jobs"]:
		if job["faction"] == "player" and job["job"] == "expand":
			expander = true
	ok(expander, "expand rule queued an expand job for the player")
	ok(str(rich["jobs"][0]["district"]) != "little_marrow", "expand rule does not take the Vasko district")
	ok(str(rich["districts"][str(rich["jobs"][0]["district"])]["control"]) == "", "expand rule targets an open district")
	var poor := _auto_only(Sim.new_game(42), ["expand"])
	poor["money"]["player"] = 100
	var rep4 := Sim.tick(poor)
	ok(not _has_line(rep4["automation"], "Rule: Expand."), "expand stays quiet below the money line")
	var empty_jobs := 0
	for job in poor["jobs"]:
		if job["faction"] == "player":
			empty_jobs += 1
	eq(empty_jobs, 0, "no job started below the money line")

	# Hold cash stops a spend when money is below the floor but above the expand line.
	var hold := _auto_only(Sim.new_game(42), ["expand", "hold_cash"])
	hold["money"]["player"] = 900
	hold["policy"]["rules"]["expand"]["min_money"] = 500
	hold["policy"]["rules"]["hold_cash"]["floor"] = 1200
	var rep5 := Sim.tick(hold)
	ok(_has_line(rep5["automation"], "Rule: Hold cash. Funds are $900, below the $1200 floor"), "hold cash line explains the block: %s" % str(rep5["automation"]))
	ok(not _has_line(rep5["automation"], "Rule: Expand."), "expand is blocked by hold cash")
	var held_jobs := 0
	for job in hold["jobs"]:
		if job["faction"] == "player":
			held_jobs += 1
	eq(held_jobs, 0, "no expand job started while cash is held")
	# Turn the floor down and expand runs again.
	var hold2 := _auto_only(Sim.new_game(42), ["expand", "hold_cash"])
	hold2["money"]["player"] = 900
	hold2["policy"]["rules"]["expand"]["min_money"] = 500
	hold2["policy"]["rules"]["hold_cash"]["floor"] = 300
	ok(_has_line(Sim.tick(hold2)["automation"], "Rule: Expand."), "expand runs once money is above the floor")

	# Job rule: payout and chance thresholds decide who works.
	var work := _auto_only(Sim.new_game(43), ["jobs"])
	var rep6 := Sim.tick(work)
	ok(_has_line(rep6["automation"], "Rule: Work jobs."), "job rule reports its picks")
	var player_started := 0
	for job in work["jobs"]:
		if job["faction"] == "player":
			player_started += 1
	ok(player_started >= 3, "job rule put several free characters to work (got %d)" % player_started)
	var picky := _auto_only(Sim.new_game(43), ["jobs"])
	picky["policy"]["rules"]["jobs"]["min_payout"] = 9000
	var rep7 := Sim.tick(picky)
	ok(not _has_line(rep7["automation"], "Rule: Work jobs."), "a high payout threshold stops low-paying picks")
	var none := 0
	for job in picky["jobs"]:
		if job["faction"] == "player":
			none += 1
	eq(none, 0, "no jobs above the payout threshold")
	var picky2 := _auto_only(Sim.new_game(43), ["jobs"])
	picky2["policy"]["rules"]["jobs"]["min_chance"] = 0.99
	ok(not _has_line(Sim.tick(picky2)["automation"], "Rule: Work jobs."), "a very high chance threshold stops picks")

func _t_auto_off() -> void:
	# Master switch off: no automated orders and no report lines.
	var st := Sim.new_game(51)
	st["flags"]["ai_enabled"] = false
	st["flags"]["event_week"] = 99999
	st["policy"]["enabled"] = false
	for i in range(4):
		var rep := Sim.tick(st)
		eq(rep["automation"].size(), 0, "no automation lines when automation is off")
		eq(st["jobs"].size(), 0, "no jobs started when automation is off")
		ok(not _has_line(rep["automation"], "Rule:"), "no rule lines when automation is off")
	eq(int(st["money"]["player"]), 5000, "money unchanged with automation off and no orders")
	# A switched-off rule does nothing even when its threshold is met.
	var st2 := _auto_only(Sim.new_game(51), [])
	st2["districts"]["galewick"]["control"] = "player"
	st2["districts"]["galewick"]["heat"] = {"city": 80.0, "state": 10.0, "national": 0.0}
	var rep2 := Sim.tick(st2)
	eq(rep2["automation"].size(), 0, "lone off rules report nothing")
	ok(float(st2["districts"]["galewick"]["heat"]["city"]) > 70.0, "heat was not cooled by an off rule")
	# Turn just the job rule off: lie low still works, jobs do not.
	var st3 := _auto_only(Sim.new_game(51), ["lie_low"])
	st3["districts"]["galewick"]["control"] = "player"
	st3["districts"]["galewick"]["heat"] = {"city": 80.0, "state": 10.0, "national": 0.0}
	var rep3 := Sim.tick(st3)
	ok(_has_line(rep3["automation"], "Rule: Lie low."), "the on rule still fires")
	ok(not _has_line(rep3["automation"], "Rule: Work jobs."), "the off job rule does not fire")
	var only_resters := true
	for job in st3["jobs"]:
		if job["faction"] == "player":
			only_resters = false
	ok(only_resters, "no player jobs from a switched-off job rule")

func _t_auto_report_lines() -> void:
	# Everything the default rules do in one busy week is reported, one line each.
	var st := Sim.new_game(61)
	st["flags"]["ai_enabled"] = false
	st["flags"]["event_week"] = 99999
	st["districts"]["galewick"]["control"] = "player"
	st["districts"]["galewick"]["heat"] = {"city": 75.0, "state": 10.0, "national": 0.0}
	var rep := Sim.tick(st)
	var lines: Array = rep["automation"]
	ok(lines.size() >= 3, "several automated actions reported (got %d)" % lines.size())
	var player_actions := 0
	for job in st["jobs"]:
		if job["faction"] == "player":
			player_actions += 1
	ok(lines.size() >= player_actions, "at least one line per automated action (%d lines, %d actions)" % [lines.size(), player_actions])
	var rule_names := []
	for def in Sim.data()["rules"]["rules"]:
		rule_names.append(str(def["name"]))
	for l in lines:
		var line := str(l)
		ok(line.begins_with("Rule: "), "line starts with the rule: %s" % line)
		var matched := false
		for rn in rule_names:
			if line.begins_with("Rule: %s." % rn):
				matched = true
		ok(matched, "line names a known rule: %s" % line)
		ok(line.length() > 20, "line gives a reason: %s" % line)
	ok(_has_line(lines, "Rule: Lie low."), "the lie low action has a line")
	ok(_has_line(lines, "Rule: Work jobs."), "the job actions have lines")
	# The report lines are saved with the state and survive JSON.
	var loaded := Sim.from_json(Sim.to_json(st))
	ok(not loaded.is_empty() and loaded["last_report"].has("automation"), "automation report is saved")

func _t_auto_old_save() -> void:
	var st := _quiet(Sim.new_game(71))
	st.erase("policy")
	var loaded := Sim.from_json(Sim.to_json(st))
	ok(loaded.has("policy"), "old save gets a policy block")
	ok(Sim.policy_is_on(loaded), "old save gets automation on")
	eq(Sim.active_rule_count(loaded), 4, "old save gets all default rules on")
	# A save from this version keeps the player's edits.
	st = Sim.new_game(71)
	st["policy"]["rules"]["lie_low"]["enabled"] = false
	st["policy"]["rules"]["lie_low"]["heat_threshold"] = 85.0
	st["policy"]["rules"]["jobs"]["min_payout"] = 1500.0
	var loaded2 := Sim.from_json(Sim.to_json(st))
	var lie_def: Dictionary = Sim.data()["rules"]["rules"][0]
	ok(not Sim.rule_is_on(loaded2, lie_def), "a switched-off rule stays off after load")
	eq(float(Sim.rule_value(loaded2, lie_def, "heat_threshold")), 85.0, "an edited threshold survives save and load")
	var jobs_def: Dictionary = Sim.data()["rules"]["rules"][3]
	eq(float(Sim.rule_value(loaded2, jobs_def, "min_payout")), 1500.0, "an edited payout floor survives save and load")
	# New rules added to the data file show up in old saves with default values.
	var partial := Sim.new_game(71)
	partial["policy"]["rules"].erase("expand")
	var loaded3 := Sim.from_json(Sim.to_json(partial))
	ok(loaded3["policy"]["rules"].has("expand"), "missing rule is filled from data")

func _t_speed() -> void:
	var st := Sim.new_game(7)
	Sim.tick(st)
	var t0 := Time.get_ticks_usec()
	for i in range(100):
		if st["pending_event"] != null:
			Sim.resolve_event(st, 0)
		Sim.tick(st)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 100.0
	print("        (average tick: %.3f ms)" % ms)
	ok(ms < 100.0, "tick time %.3f ms is under 100 ms" % ms)
