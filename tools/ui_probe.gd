extends SceneTree
## Developer probe: builds the UI headless, prints control rectangles and
## synthesizes a mouse click on the START button.
## Run with: godot --headless --path . -s res://tools/ui_probe.gd

var main: Control
var step := 0

func _initialize() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(592, 1280)
	main = load("res://ui/main.tscn").instantiate()
	root.add_child(main)

func _find_button(node: Node, prefix: String) -> Button:
	if node is Button and (node as Button).text.begins_with(prefix):
		return node
	for c in node.get_children():
		var r := _find_button(c, prefix)
		if r != null:
			return r
	return null

func _process(_delta: float) -> bool:
	step += 1
	if step == 4:
		main._on_tab("actions")
		main._crew = ["c_dov", "c_mara"]
		main.refresh()
	elif step == 8:
		print("root size ", root.size, " visible rect ", root.get_visible_rect())
		print("content rect ", main._content.get_global_rect())
		print("scroll rect ", main._scroll.get_global_rect())
		var start := _find_button(main, "START")
		var crew := _find_button(main, "Dov")
		print("START rect ", start.get_global_rect(), " disabled=", start.disabled)
		print("CREW  rect ", crew.get_global_rect())
		var p := start.get_global_rect().get_center()
		print("click point (engine units): ", p, "  in CSS px at 0.659 scale: ", p * 0.659)
		# Synthesize motion + click.
		var mv := InputEventMouseMotion.new()
		mv.position = p
		mv.global_position = p
		Input.parse_input_event(mv)
		var down := InputEventMouseButton.new()
		down.button_index = MOUSE_BUTTON_LEFT
		down.pressed = true
		down.position = p
		down.global_position = p
		Input.parse_input_event(down)
		var up := InputEventMouseButton.new()
		up.button_index = MOUSE_BUTTON_LEFT
		up.pressed = false
		up.position = p
		up.global_position = p
		Input.parse_input_event(up)
	elif step == 12:
		print("jobs after click: ", main.state["jobs"].size(), " toast: '", main._toast, "'")
		quit(0)
	return false
