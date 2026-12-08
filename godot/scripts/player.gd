extends RefCounted

const HISTORY_STEP := 1.0 / 30.0
const VOID_STEP_CHARGE_DURATION := 3.0
const VOID_STEP_BOOST_DURATION := 3.0

var host: Node2D

var player: Dictionary:
	get:
		return host.get("player")
	set(value):
		host.set("player", value)

var enemies: Array[Dictionary]:
	get:
		return host.get("enemies")
	set(value):
		host.set("enemies", value)

var bullets: Array[Dictionary]:
	get:
		return host.get("bullets")
	set(value):
		host.set("bullets", value)

var pulses: Array[Dictionary]:
	get:
		return host.get("pulses")
	set(value):
		host.set("pulses", value)

var noises: Array[Dictionary]:
	get:
		return host.get("noises")
	set(value):
		host.set("noises", value)

var history: Array[Dictionary]:
	get:
		return host.get("history")
	set(value):
		host.set("history", value)

var rewind_frames: Array[Dictionary]:
	get:
		return host.get("rewind_frames")
	set(value):
		host.set("rewind_frames", value)

var echo: Dictionary:
	get:
		return host.get("echo")
	set(value):
		host.set("echo", value)

var quantum_active: bool:
	get:
		return host.get("quantum_active")
	set(value):
		host.set("quantum_active", value)

var quantum_anchor: Vector2:
	get:
		return host.get("quantum_anchor")
	set(value):
		host.set("quantum_anchor", value)

var quantum_cooldown: float:
	get:
		return host.get("quantum_cooldown")
	set(value):
		host.set("quantum_cooldown", value)

var sonar_cooldown: float:
	get:
		return host.get("sonar_cooldown")
	set(value):
		host.set("sonar_cooldown", value)

var history_clock: float:
	get:
		return host.get("history_clock")
	set(value):
		host.set("history_clock", value)

var rewind_clock: float:
	get:
		return host.get("rewind_clock")
	set(value):
		host.set("rewind_clock", value)

var footsteps_clock: float:
	get:
		return host.get("footsteps_clock")
	set(value):
		host.set("footsteps_clock", value)

var difficulty_scale: float:
	get:
		return host.get("difficulty_scale")
	set(value):
		host.set("difficulty_scale", value)

var last_shot: bool:
	get:
		return host.get("last_shot")
	set(value):
		host.set("last_shot", value)

var run_echo_hits: int:
	get:
		return host.get("run_echo_hits")
	set(value):
		host.set("run_echo_hits", value)


func setup(game: Node2D) -> void:
	host = game


func update_player(delta: float) -> void:
	var movement := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var aim := _aim_position()
	var can_act: bool = player["stun"] <= 0.0
	update_void_step(delta, movement if can_act else Vector2.ZERO, can_act)
	if player["stun"] <= 0.0:
		var speed := 225.0
		if player["void_step_active_time"] > 0.0:
			speed *= 1.2
		host.call("_move_actor", player, movement * speed * delta)
		if movement.length_squared() > 0.001:
			footsteps_clock -= delta
			if footsteps_clock <= 0.0:
				host.call("_add_noise", player["pos"], 126.0 * difficulty_scale, "step", 0.7)
				footsteps_clock = 0.48
		else:
			footsteps_clock = 0.0
		player["angle"] = (aim - player["pos"]).angle()
		if Input.is_action_pressed("shoot"):
			_fire_player(aim)


func update_void_step(delta: float, movement: Vector2, can_act: bool = true) -> void:
	if player.get("equipped_skill", "") != "void_step":
		player["void_step_stationary_time"] = 0.0
		player["void_step_ready"] = false
		player["void_step_active_time"] = 0.0
		return
	if player["void_step_active_time"] > 0.0:
		player["void_step_active_time"] = maxf(0.0, player["void_step_active_time"] - delta)
		return
	if not can_act:
		return

	var is_shooting: bool = Input.is_action_pressed("shoot")
	if movement.length_squared() <= 0.001 and not is_shooting:
		player["void_step_stationary_time"] += delta
		if player["void_step_stationary_time"] >= VOID_STEP_CHARGE_DURATION:
			player["void_step_ready"] = true
	elif movement.length_squared() > 0.001 and bool(player["void_step_ready"]):
		activate_void_step()
	elif is_shooting:
		if not bool(player["void_step_ready"]):
			player["void_step_stationary_time"] = 0.0
	else:
		player["void_step_stationary_time"] = 0.0
		player["void_step_ready"] = false


func activate_void_step() -> void:
	if player.get("equipped_skill", "") != "void_step" or not bool(player["void_step_ready"]):
		return
	player["void_step_active_time"] = VOID_STEP_BOOST_DURATION
	player["void_step_stationary_time"] = 0.0
	player["void_step_ready"] = false


func _aim_position() -> Vector2:
	var aim_stick := Vector2.ZERO
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var pad = pads[0]
		aim_stick = Vector2(
			Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X),
			Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y)
		)
	if aim_stick.length() > 0.23:
		var sensitivity: float = float(GameState.settings.get("gamepad_sensitivity", 1.0))
		return player["pos"] + aim_stick.normalized() * 360.0 * sensitivity
	return host.get_global_mouse_position()


func _fire_player(aim: Vector2) -> void:
	if player["shoot_cooldown"] > 0.0:
		return
	activate_void_step()
	var angle: float = player["pos"].angle_to_point(aim)
	player["angle"] = angle
	player["shoot_cooldown"] = 0.24
	last_shot = true
	var direction := Vector2.RIGHT.rotated(angle)
	bullets.append({
		"pos": player["pos"] + direction * 19.0,
		"velocity": direction * 650.0,
		"life": 0.68,
	})
	host.call("_add_noise", player["pos"], 355.0 * difficulty_scale, "shot", 0.7)
	AudioManager.play("shot")


func update_quantum() -> void:
	if not quantum_active:
		return
	var direction: Vector2 = player["pos"].direction_to(_aim_position())
	var candidate: Vector2 = player["pos"] - direction * 176.0
	if host.call("_can_occupy", candidate, 12.0):
		quantum_anchor = candidate


func toggle_quantum() -> void:
	if quantum_cooldown > 0.0:
		host.call("_set_message", "量子态仍在坍缩冷却中。")
		return
	quantum_active = not quantum_active
	if quantum_active:
		host.set("split_used", true)
		host.call("_set_message", "量子叠加已建立：分身位于准星另一侧。")
		AudioManager.play("quantum")
	else:
		host.call("_set_message", "量子叠加已解除。")
	host.queue_redraw()


func start_sonar() -> void:
	if sonar_cooldown > 0.0 or not host.get("active") or host.get("paused"):
		return
	sonar_cooldown = maxf(1.2, 2.4 - float(GameState.upgrades.get("sonar", 0)) * 0.3)
	var pulse_origin: Vector2 = player["pos"]
	var nearby_alarm: Dictionary = host.call("_nearest_alarm_node", 135.0)
	if not nearby_alarm.is_empty():
		nearby_alarm["disabled"] = true
		nearby_alarm["pulse"] = 1.0
		pulse_origin = nearby_alarm["pos"]
		host.call("_add_noise", pulse_origin, 780.0 * difficulty_scale, "alarm", 2.8)
		host.call("_set_message", "共振节点已过载：警报声源留在原地，猎手会搜查那里。")
	else:
		host.call("_add_noise", pulse_origin, 470.0 * difficulty_scale, "sonar", 1.4)
		host.call("_set_message", "声波已发射：近距离震退敌人，回响会引来猎手。")
	pulses.append({
		"pos": pulse_origin,
		"radius": 0.0,
		"previous_radius": 0.0,
		"max_radius": 455.0,
		"life": 0.68,
		"hit": {},
	})
	for enemy in enemies:
		if enemy["hp"] > 0 and pulse_origin.distance_to(enemy["pos"]) <= 145.0:
			if host.call("_line_of_sight", pulse_origin, enemy["pos"]):
				host.call("_damage_enemy", enemy, 1, "sonar")
				enemy["stun"] = maxf(enemy["stun"], 0.9)
	AudioManager.play("sonar")
	host.queue_redraw()


func update_rewind(delta: float) -> bool:
	if Input.is_action_pressed("ability_rewind"):
		rewind_clock += delta
		while rewind_clock >= HISTORY_STEP and history.size() > 1:
			rewind_clock -= HISTORY_STEP
			rewind_frames.append(history.pop_back())
			var previous: Dictionary = history.back()
			player["pos"] = previous["pos"]
			player["angle"] = previous["angle"]
		return true
	if rewind_frames.is_empty():
		rewind_clock = 0.0
		return false
	rewind_frames.reverse()
	if rewind_frames.size() > 3:
		echo = {
			"frames": rewind_frames.duplicate(true),
			"index": 0,
			"clock": 0.0,
			"pos": rewind_frames[0]["pos"],
			"angle": rewind_frames[0]["angle"],
		}
		host.call("_set_message", "回响已生成：重演 %.1f 秒。" % (rewind_frames.size() / 30.0))
	else:
		host.call("_set_message", "可回溯的时间不足。")
	rewind_frames.clear()
	rewind_clock = 0.0
	history_clock = 0.0
	AudioManager.play("rewind")
	return false


func record_history(delta: float) -> void:
	history_clock += delta
	while history_clock >= HISTORY_STEP:
		history_clock -= HISTORY_STEP
		history.append(_snapshot())
		var history_limit: int = 151 + int(GameState.upgrades.get("temporal", 0)) * 30
		if history.size() > history_limit:
			history.pop_front()


func _snapshot() -> Dictionary:
	return {"pos": player["pos"], "angle": player["angle"], "shot": last_shot}


func update_echo(delta: float) -> void:
	if echo.is_empty():
		return
	echo["clock"] += delta
	var frames: Array = echo["frames"]
	while echo["index"] < frames.size() - 1 and echo["clock"] >= HISTORY_STEP:
		echo["clock"] -= HISTORY_STEP
		echo["index"] += 1
		var frame: Dictionary = frames[echo["index"]]
		echo["pos"] = frame["pos"]
		echo["angle"] = frame["angle"]
		if frame["shot"]:
			_echo_shot(frame)
	if echo["index"] >= frames.size() - 1 and echo["clock"] > 0.12:
		echo.clear()


func _echo_shot(frame: Dictionary) -> void:
	var direction: Vector2 = Vector2.RIGHT.rotated(frame["angle"])
	for enemy in enemies:
		if enemy["hp"] <= 0:
			continue
		var offset: Vector2 = enemy["pos"] - frame["pos"]
		var along: float = offset.dot(direction)
		var across: float = absf(offset.cross(direction))
		if along > 0.0 and along < 440.0 and across < 23.0:
			if host.call("_line_of_sight", frame["pos"], enemy["pos"]):
				host.call("_damage_enemy", enemy, 1, "echo")
				run_echo_hits += 1
				break
