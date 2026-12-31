extends SceneTree
## Balance helper: watches an idle world for a few seasons and prints how many
## districts the Vaskos hold. Run with:
##   godot --headless --path . -s res://tools/balance.gd

const Sim = preload("res://sim/sim.gd")

func _initialize() -> void:
	print("Idle-world balance check (player does nothing, events take choice one)")
	for weeks in [10, 20, 30]:
		var counts := []
		var money := []
		for s in [1, 5, 13, 21, 29, 41, 55, 77]:
			var st := Sim.new_game(s)
			for i in range(weeks):
				if st["pending_event"] != null:
					Sim.resolve_event(st, 0)
				Sim.tick(st)
			var held := 0
			for did in st["districts"].keys():
				if st["districts"][did]["control"] == "rival":
					held += 1
			counts.append(held)
			money.append(int(st["money"]["rival"]))
		print("  after %2d weeks: rival districts %s  rival money %s" % [weeks, str(counts), str(money)])
	quit(0)
