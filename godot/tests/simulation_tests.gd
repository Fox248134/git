extends SceneTree

const MainScript = preload("res://scripts/main.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var game = MainScript.new()
	root.add_child(game)
	await process_frame
	game.active = true

	var actor := {"pos": Vector2(250, 160), "radius": 13.0}
	game._move_actor(actor, Vector2(50, 0))
	_check(actor["pos"].x < 275.0, "wall collision stops the player before a bulkhead")
	_check(not game._line_of_sight(Vector2(230, 160), Vector2(340, 160)), "walls block enemy vision and sound")
	_check(game._line_of_sight(Vector2(230, 340), Vector2(340, 340)), "the route gap remains traversable")

	game.player["pos"] = Vector2(780, 335)
	game.enemies[1]["pos"] = Vector2(690, 335)
	game._start_sonar()
	_check(game.pulses.size() == 1, "sonar creates a pulse")
	_check(game.enemies[1]["state"] == "investigate", "sonar draws nearby hunters to its source")
	game._update_pulses(0.2)
	_check(game.enemies[1]["reveal"] > 0.0, "the wave briefly reveals enemies in darkness")

	game.quantum_active = true
	game.quantum_anchor = Vector2(400, 160)
	game.enemies[0]["pos"] = Vector2(500, 160)
	game.enemies[0]["angle"] = PI
	game._update_enemies(1.0 / 60.0)
	_check(not game.quantum_active, "observing either position collapses the quantum state")
	_check(game.quantum_cooldown > 0.0, "collapse applies a short recovery window")

	game.rewind_frames = [
		{"pos": Vector2(100, 100), "angle": 0.0, "shot": false},
		{"pos": Vector2(120, 100), "angle": 0.0, "shot": true},
		{"pos": Vector2(140, 100), "angle": 0.0, "shot": false},
		{"pos": Vector2(160, 100), "angle": 0.0, "shot": false},
	]
	game._update_rewind(1.0 / 60.0)
	_check(not game.echo.is_empty(), "releasing a sufficient rewind spawns an echo")
	_check(game.rewind_frames.is_empty(), "completed rewind data is cleared before the next rewind")

	game.free()
	if failures > 0:
		push_error("%d Godot simulation test(s) failed." % failures)
		quit(1)
	else:
		print("Godot simulation checks passed.")
		quit(0)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: %s" % description)
	else:
		failures += 1
		push_error("FAIL: %s" % description)
