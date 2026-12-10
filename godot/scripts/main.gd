extends Node2D

const WORLD_SIZE := Vector2(1200.0, 720.0)
const HISTORY_STEP := 1.0 / 30.0
const WALLS := [
	Rect2(275, 82, 30, 205),
	Rect2(275, 395, 30, 245),
	Rect2(420, 285, 175, 28),
	Rect2(590, 95, 28, 185),
	Rect2(590, 420, 28, 230),
	Rect2(755, 175, 205, 28),
	Rect2(810, 440, 28, 205),
	Rect2(925, 515, 175, 28),
	Rect2(1020, 85, 28, 155),
]
const CRYSTAL_STARTS := [Vector2(145, 145), Vector2(495, 575), Vector2(1080, 330)]
const PLAYER_COLOR := Color(0.72, 1.0, 0.96)
const CYAN := Color(0.49, 0.91, 0.88)
const PURPLE := Color(0.66, 0.58, 1.0)
const RED := Color(0.96, 0.43, 0.53)
const TAU := PI * 2.0
const QUANTUM_DECOY_DURATION := 2.5
const QUANTUM_BLAST_RADIUS := 175.0
const QUANTUM_BLAST_STUN_DURATION := 1.5
const REWIND_DURATION := 3.0
const REWIND_COOLDOWN_DURATION := 15.0
const REWIND_VOID_STUN_DURATION := 1.0
const REWIND_DECOY_DURATION := 2.5
const MAX_SOUND_RESPONDERS := 2
const ENEMY_ATTACK_WINDUP := 0.65
const ENEMY_ATTACK_RECOVERY := 1.0
const ENEMY_ATTACK_LUNGE_DISTANCE := 128.0
const ENEMY_ATTACK_HIT_RADIUS := 42.0
const EnemyLogic = preload("res://scripts/enemy.gd")
const PlayerLogic = preload("res://scripts/player.gd")
const UILogic = preload("res://scripts/ui.gd")

var player: Dictionary
var enemies: Array[Dictionary] = []
var crystals: Array[Dictionary] = []
var level_walls: Array[Rect2] = []
var alarm_nodes: Array[Dictionary] = []
var bullets: Array[Dictionary] = []
var pulses: Array[Dictionary] = []
var noises: Array[Dictionary] = []
var history: Array[Dictionary] = []
var rewind_frames: Array[Dictionary] = []
var echo: Dictionary = {}
var exit_position := Vector2(1110, 112)
var quantum_anchor := Vector2.ZERO
var quantum_active := false
var quantum_static := false
var quantum_lifetime := 0.0
var quantum_cooldown := 0.0
var sonar_cooldown := 0.0
var rewind_cooldown := 0.0
var history_clock := 0.0
var footsteps_clock := 0.0
var elapsed := 0.0
var alert_level := 0.0
var enemy_attack_owner_id := -1
var noise_sequence := 0
var run_echo_hits := 0
var run_kills := 0
var split_used := false
var current_stage := 1
var current_loop := 0
var equipped_skill := ""
var difficulty_scale := 1.0
var stage_result: Dictionary = {}
var shop_return_screen := "menu"
var last_shot := false
var active := false
var paused := false
var ending := ""
var message := ""
var message_time := 0.0
var shake_time := 0.0
var shake_strength := 0.0
var overlay: ColorRect
var panel: PanelContainer
var health_label: Label
var skill_ui_layer: CanvasLayer
var skill_select_panel: Control
var game_over_panel: Control
var skill_button_1: Button
var skill_button_2: Button
var skill_button_3: Button
var health_bar: ProgressBar
var state_label: Label
var objective_label: Label
var alert_label: Label
var status_label: Label
var rewind_label: Label
var sonar_label: Label
var quantum_label: Label
var enemy_logic: Object
var player_logic: Object
var ui_logic: Object
var _overlay_open := false
var skill_select_overlay_was_visible := false


func _ready() -> void:
	get_tree().paused = false
	if not GameState.equipped_skill.is_empty():
		equipped_skill = GameState.equipped_skill
	enemy_logic = EnemyLogic.new()
	enemy_logic.call("setup", self)
	player_logic = PlayerLogic.new()
	player_logic.call("setup", self)
	ui_logic = UILogic.new()
	ui_logic.call("setup", self)
	_setup_input()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_new_mission()
	_build_ui()
	_build_skill_select_panel()
	_build_game_over_panel()
	_show_menu()
	_update_player_status_ui()
	if GameState.launch_selected_stage:
		GameState.launch_selected_stage = false
		call_deferred("_start_mission")
	set_process(true)


func _physics_process(raw_delta: float) -> void:
	if not active or paused:
		return
	var delta: float = minf(raw_delta, 0.05)
	elapsed += delta
	message_time = maxf(0.0, message_time - delta)
	sonar_cooldown = maxf(0.0, sonar_cooldown - delta)
	quantum_cooldown = maxf(0.0, quantum_cooldown - delta)
	rewind_cooldown = maxf(0.0, rewind_cooldown - delta)
	player["shoot_cooldown"] = maxf(0.0, player["shoot_cooldown"] - delta)
	player["invulnerable"] = maxf(0.0, player["invulnerable"] - delta)
	player["stun"] = maxf(0.0, player["stun"] - delta)
	last_shot = false
	_tick_noises(delta)

	if _update_rewind(delta):
		queue_redraw()
		_update_hud()
		return

	_update_player(delta)
	_update_quantum(delta)
	_update_alarm_nodes(delta)
	_update_enemies(delta)
	_update_bullets(delta)
	_update_echo(delta)
	_update_pulses(delta)
	_update_objectives()
	_record_history(delta)
	queue_redraw()
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if game_over_panel != null and game_over_panel.visible:
		return
	if event.is_action_pressed("skill_select_test") and not event.is_echo():
		if skill_select_panel.visible:
			_close_skill_select_panel()
		else:
			_open_skill_select_panel()
		get_viewport().set_input_as_handled()
		return
	if not active:
		return
	if event.is_action_pressed("pause") and not event.is_echo():
		_toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ability_sonar") and not event.is_echo() and not paused:
		_start_sonar()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ability_quantum") and not event.is_echo() and not paused:
		_toggle_quantum()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if active and not paused:
		queue_redraw()
	if shake_time > 0.0 and bool(GameState.settings.get("screen_shake", true)):
		shake_time = maxf(0.0, shake_time - delta)
		position = Vector2(randf_range(-shake_strength, shake_strength), randf_range(-shake_strength, shake_strength))
	else:
		position = Vector2.ZERO


func _setup_input() -> void:
	_bind_key("move_up", KEY_W)
	_bind_key("move_up", KEY_UP)
	_bind_key("move_down", KEY_S)
	_bind_key("move_down", KEY_DOWN)
	_bind_key("move_left", KEY_A)
	_bind_key("move_left", KEY_LEFT)
	_bind_key("move_right", KEY_D)
	_bind_key("move_right", KEY_RIGHT)
	_bind_key("ability_rewind", KEY_R)
	_bind_key("skill_select_test", KEY_T)
	_bind_key("ability_sonar", KEY_E)
	_bind_key("ability_quantum", KEY_Q)
	_bind_key("pause", KEY_ESCAPE)
	_bind_mouse("shoot", MOUSE_BUTTON_LEFT)
	_bind_pad_button("shoot", JOY_BUTTON_RIGHT_SHOULDER)
	_bind_pad_button("ability_sonar", JOY_BUTTON_B)
	_bind_pad_button("ability_quantum", JOY_BUTTON_X)
	_bind_pad_button("ability_rewind", JOY_BUTTON_Y)
	_bind_pad_button("pause", JOY_BUTTON_START)
	_bind_pad_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_bind_pad_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_bind_pad_axis("move_up", JOY_AXIS_LEFT_Y, -1.0)
	_bind_pad_axis("move_down", JOY_AXIS_LEFT_Y, 1.0)


func _ensure_action(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)


func _bind_key(action: String, keycode: Key) -> void:
	_ensure_action(action)
	for existing in InputMap.action_get_events(action):
		if existing is InputEventKey and existing.physical_keycode == keycode:
			return
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	InputMap.action_add_event(action, event)


func _bind_mouse(action: String, button: MouseButton) -> void:
	_ensure_action(action)
	var event := InputEventMouseButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)


func _bind_pad_button(action: String, button: JoyButton) -> void:
	_ensure_action(action)
	var event := InputEventJoypadButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)


func _bind_pad_axis(action: String, axis: JoyAxis, value: float) -> void:
	_ensure_action(action)
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	InputMap.action_add_event(action, event)


func _new_mission() -> void:
	current_stage = int(GameState.current_stage)
	current_loop = int(GameState.loop_count)
	difficulty_scale = GameState.difficulty_multiplier(current_stage, current_loop)
	level_walls.clear()
	if current_stage == 1:
		level_walls.append_array(WALLS)
	elif current_stage == 2:
		level_walls.append_array([
			Rect2(250, 80, 24, 160),
			Rect2(250, 340, 24, 250),
			Rect2(350, 265, 190, 24),
			Rect2(350, 265, 24, 135),
			Rect2(560, 90, 24, 150),
			Rect2(620, 300, 200, 24),
			Rect2(790, 300, 24, 170),
			Rect2(900, 145, 24, 135),
			Rect2(900, 480, 180, 24),
			Rect2(1030, 80, 24, 145),
		])
	else:
		level_walls.append_array([
			Rect2(320, 90, 24, 185),
			Rect2(320, 390, 24, 235),
			Rect2(410, 180, 170, 24),
			Rect2(480, 180, 24, 160),
			Rect2(610, 360, 210, 24),
			Rect2(610, 80, 24, 155),
			Rect2(790, 145, 165, 24),
			Rect2(920, 145, 24, 205),
			Rect2(850, 420, 24, 170),
		])
	alarm_nodes.clear()
	if current_stage >= 2:
		alarm_nodes.append_array([
			{"id": 0, "pos": Vector2(465, 350), "radius": 120.0, "cooldown": 1.2, "phase": 0.0, "disabled": false, "pulse": 0.0},
			{"id": 1, "pos": Vector2(910, 325), "radius": 120.0, "cooldown": 3.5, "phase": 1.6, "disabled": false, "pulse": 0.0},
		])
	if current_stage >= 3:
		alarm_nodes.append(
			{"id": 2, "pos": Vector2(685, 545), "radius": 115.0, "cooldown": 5.0, "phase": 3.1, "disabled": false, "pulse": 0.0}
		)
	var max_health: int = 3 + int(GameState.upgrades.get("vitality", 0))
	player = {
		"pos": Vector2(95, 620),
		"radius": 13.0,
		"angle": -PI / 4.0,
		"hp": max_health,
		"max_hp": max_health,
		"stun": 0.0,
		"invulnerable": 0.0,
		"shoot_cooldown": 0.0,
		"equipped_skill": equipped_skill,
		"void_step_stationary_time": 0.0,
		"void_step_ready": false,
		"void_step_active_time": 0.0,
	}
	enemies.clear()
	enemies.append_array([
		_make_enemy(0, Vector2(395, 160), [Vector2(395, 160), Vector2(500, 160)]),
		_make_enemy(1, Vector2(690, 335), [Vector2(690, 335), Vector2(740, 365), Vector2(690, 395)]),
		_make_enemy(2, Vector2(945, 305), [Vector2(945, 305), Vector2(1080, 285), Vector2(1085, 395)]),
		_make_enemy(3, Vector2(465, 485), [Vector2(465, 485), Vector2(530, 530)]),
	])
	if current_stage >= 2:
		enemies.append_array([
			_make_enemy(4, Vector2(360, 515), [Vector2(360, 515), Vector2(390, 555)]),
			_make_enemy(5, Vector2(855, 355), [Vector2(855, 355), Vector2(915, 360)]),
		])
	if current_stage >= 3:
		enemies.append_array([
			_make_enemy(6, Vector2(675, 130), [Vector2(675, 130), Vector2(730, 145)]),
			_make_enemy(7, Vector2(1065, 460), [Vector2(1065, 460), Vector2(1090, 480)]),
		])
	crystals.clear()
	var crystal_positions: Array = CRYSTAL_STARTS.duplicate()
	if current_stage == 2:
		crystal_positions[0] = Vector2(180, 170)
		crystal_positions[1] = Vector2(505, 555)
	elif current_stage >= 3:
		crystal_positions[0] = Vector2(165, 135)
		crystal_positions[1] = Vector2(485, 535)
	for position in crystal_positions:
		crystals.append({"pos": position, "collected": false})
	bullets.clear()
	pulses.clear()
	noises.clear()
	history.clear()
	rewind_frames.clear()
	echo.clear()
	quantum_active = false
	quantum_static = false
	quantum_lifetime = 0.0
	quantum_anchor = player["pos"]
	quantum_cooldown = 0.0
	sonar_cooldown = 0.0
	rewind_cooldown = 0.0
	enemy_attack_owner_id = -1
	history_clock = 0.0
	footsteps_clock = 0.0
	elapsed = 0.0
	alert_level = 0.0
	noise_sequence = 0
	run_echo_hits = 0
	run_kills = 0
	split_used = false
	stage_result.clear()
	ending = ""
	message = "回收 3 枚回响碎片，找到出口。"
	message_time = 4.0
	history.append(_snapshot())


func _make_enemy(enemy_id: int, position: Vector2, patrol: Array) -> Dictionary:
	return {
		"id": enemy_id,
		"pos": position,
		"radius": 13.0,
		"angle": PI,
		"patrol": patrol.duplicate(),
		"patrol_index": 1,
		"state": "patrol",
		"target": position,
		"timer": 0.0,
		"stun": 0.0,
		"suspicion": 0.0,
		"decoy_focus": false,
		"decoy_grace": 0.0,
		"decoy_investigation_timer": -1.0,
		"decoy_ignored": false,
		"heard_noise_id": -1,
		"sound_response": false,
		"search_origin": position,
		"search_index": -1,
		"attack_timer": 0.0,
		"attack_target": position,
		"attack_target_is_decoy": false,
		"attack_cooldown": 0.0,
		"hp": 2,
		"reveal": 0.0,
		"flash": 0.0,
	}


func _update_player(delta: float) -> void:
	var movement := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var aim := _aim_position()
	var can_act: bool = player["stun"] <= 0.0
	player_logic.call("update_void_step", delta, movement if can_act else Vector2.ZERO, can_act)
	if player["stun"] <= 0.0:
		var speed: float = 225.0
		if player["void_step_active_time"] > 0.0:
			speed *= 1.2
		_move_actor(player, movement * speed * delta)
		if movement.length_squared() > 0.001:
			footsteps_clock -= delta
			if footsteps_clock <= 0.0:
				_add_noise(player["pos"], 126.0 * difficulty_scale, "step", 0.7)
				footsteps_clock = 0.48
		else:
			footsteps_clock = 0.0
		player["angle"] = (aim - player["pos"]).angle()
		if Input.is_action_pressed("shoot"):
			_fire_player(aim)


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
	return get_global_mouse_position()


func _fire_player(aim: Vector2) -> void:
	if quantum_active or player["shoot_cooldown"] > 0.0:
		return
	player_logic.call("activate_void_step")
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
	_add_noise(player["pos"], 355.0 * difficulty_scale, "shot", 0.7)
	AudioManager.play("shot")


func _update_quantum(delta: float) -> void:
	if not quantum_active:
		return
	quantum_lifetime -= delta
	if quantum_lifetime <= 0.0:
		_collapse_quantum_decoy()
		_set_message("量子诱饵的存在时间结束。")
		return
	if quantum_static:
		return
	var direction:Vector2 = player["pos"].direction_to(_aim_position())
	var candidate:Vector2 = player["pos"] - direction * 176.0
	if _can_occupy(candidate, 12.0):
		quantum_anchor = candidate


func _toggle_quantum() -> void:
	if quantum_cooldown > 0.0:
		_set_message("量子态仍在坍缩冷却中。")
		return
	if quantum_active:
		_collapse_quantum_decoy(false)
		_set_message("量子叠加已解除。")
	else:
		quantum_active = true
		quantum_static = false
		quantum_lifetime = QUANTUM_DECOY_DURATION
		for enemy in enemies:
			enemy["decoy_ignored"] = false
			enemy["decoy_investigation_timer"] = -1.0
		split_used = true
		_set_message("量子诱饵已建立：可吸引敌人 3 秒。")
		AudioManager.play("quantum")
	queue_redraw()


func _collapse_quantum_decoy(apply_cooldown := true) -> void:
	if not quantum_active:
		return
	var collapse_position: Vector2 = quantum_anchor
	quantum_active = false
	quantum_static = false
	quantum_lifetime = 0.0
	if apply_cooldown:
		quantum_cooldown = maxf(quantum_cooldown, 1.6)
	for enemy in enemies:
		if not enemy["decoy_focus"]:
			continue
		enemy["decoy_focus"] = false
		enemy["decoy_grace"] = 1.4
		enemy["state"] = "investigate"
		enemy["target"] = quantum_anchor
		enemy["search_origin"] = quantum_anchor
		enemy["search_index"] = -1
		enemy["timer"] = 2.0
		enemy["attack_target_is_decoy"] = false
	if _has_tactical_skill("quantum_blast"):
		_apply_quantum_blast(collapse_position)
	queue_redraw()


func _apply_quantum_blast(center: Vector2) -> void:
	var affected_enemy: bool = false
	for enemy in enemies:
		if enemy["hp"] <= 0 or enemy["pos"].distance_to(center) > QUANTUM_BLAST_RADIUS:
			continue
		affected_enemy = true
		enemy["stun"] = maxf(enemy["stun"], QUANTUM_BLAST_STUN_DURATION)
		enemy["state"] = "patrol"
		enemy["target"] = enemy["pos"]
		enemy["timer"] = 0.0
		enemy["suspicion"] = 0.0
		enemy["decoy_focus"] = false
		enemy["decoy_grace"] = 0.0
		enemy["decoy_investigation_timer"] = -1.0
		enemy["decoy_ignored"] = false
		enemy["heard_noise_id"] = -1
		enemy["sound_response"] = false
		enemy["attack_timer"] = 0.0
		enemy["attack_target_is_decoy"] = false
	if affected_enemy:
		alert_level = 0.0
		_set_message("量子坍缩爆震：附近猎手失明并失去目标。")


func _start_sonar() -> void:
	if sonar_cooldown > 0.0 or not active or paused:
		return
	sonar_cooldown = maxf(1.2, 2.4 - float(GameState.upgrades.get("sonar", 0)) * 0.3)
	var pulse_origin: Vector2 = player["pos"]
	var nearby_alarm := _nearest_alarm_node(135.0)
	if not nearby_alarm.is_empty():
		nearby_alarm["disabled"] = true
		nearby_alarm["pulse"] = 1.0
		pulse_origin = nearby_alarm["pos"]
		_add_noise(pulse_origin, 780.0 * difficulty_scale, "alarm", 2.8)
		_set_message("共振节点已过载：警报声源留在原地，猎手会搜查那里。")
	else:
		_add_noise(pulse_origin, 470.0 * difficulty_scale, "sonar", 1.4)
		_set_message("声波已发射：近距离震退敌人，回响会引来猎手。")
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
			if _line_of_sight(pulse_origin, enemy["pos"]):
				_damage_enemy(enemy, 1, "sonar")
				enemy["stun"] = maxf(enemy["stun"], 0.9)
	AudioManager.play("sonar")
	queue_redraw()


func _nearest_alarm_node(max_distance: float) -> Dictionary:
	var nearest: Dictionary = {}
	var nearest_distance := max_distance
	for node in alarm_nodes:
		if node["disabled"]:
			continue
		var distance: float = player["pos"].distance_to(node["pos"])
		if distance < nearest_distance:
			nearest = node
			nearest_distance = distance
	return nearest


func _update_alarm_nodes(delta: float) -> void:
	for node in alarm_nodes:
		node["phase"] += delta
		node["pulse"] = maxf(0.0, node["pulse"] - delta)
		node["cooldown"] = maxf(0.0, node["cooldown"] - delta)
		if node["disabled"] or node["cooldown"] > 0.0:
			continue
		if player["pos"].distance_to(node["pos"]) <= node["radius"] and _line_of_sight(node["pos"], player["pos"]):
			node["cooldown"] = 8.0
			node["pulse"] = 1.0
			alert_level = minf(1.0, alert_level + 0.32)
			_add_noise(node["pos"], 760.0 * difficulty_scale, "alarm", 2.8)
			_set_message("共振警报已触发：猎手正赶往警报节点搜寻。")


func _update_rewind(_delta: float) -> bool:
	if not Input.is_action_just_pressed("ability_rewind"):
		return false
	if rewind_cooldown > 0.0:
		_set_message("时间回溯仍在冷却中。")
		return false
	var rewind_frame_count: int = int(REWIND_DURATION / HISTORY_STEP)
	if history.size() <= rewind_frame_count:
		_set_message("可回溯的时间不足 3 秒。")
		return false

	var abandoned_position: Vector2 = player["pos"]
	if _has_tactical_skill("rewind_decoy"):
		quantum_active = true
		quantum_static = true
		quantum_anchor = abandoned_position
		quantum_lifetime = REWIND_DECOY_DURATION
		for enemy in enemies:
			enemy["decoy_ignored"] = false
			enemy["decoy_investigation_timer"] = -1.0
	rewind_frames.clear()
	for _frame_index in range(rewind_frame_count):
		rewind_frames.append(history.pop_back())
	var restored_frame: Dictionary = history.back()
	rewind_frames.reverse()
	player["pos"] = restored_frame["pos"]
	player["angle"] = restored_frame["angle"]
	player["hp"] = mini(player["max_hp"], maxi(player["hp"], int(restored_frame["hp"])))
	player["stun"] = REWIND_VOID_STUN_DURATION
	rewind_cooldown = REWIND_COOLDOWN_DURATION
	history_clock = 0.0
	echo = {
		"frames": rewind_frames.duplicate(true),
		"index": 0,
		"clock": 0.0,
		"pos": rewind_frames[0]["pos"],
		"angle": rewind_frames[0]["angle"],
	}
	alert_level = 0.0
	noises.clear()
	for enemy in enemies:
		if enemy["hp"] <= 0:
			continue
		enemy["state"] = "patrol"
		enemy["target"] = enemy["pos"]
		enemy["timer"] = 0.0
		enemy["suspicion"] = 0.0
		enemy["decoy_focus"] = false
		enemy["decoy_grace"] = 0.0
		enemy["decoy_investigation_timer"] = -1.0
		enemy["decoy_ignored"] = false
		enemy["heard_noise_id"] = -1
		enemy["sound_response"] = false
		enemy["attack_timer"] = 0.0
		enemy["attack_target_is_decoy"] = false
	rewind_frames.clear()
	_set_message("时间回溯 3 秒：恢复受损信号，敌人警戒已清除。")
	AudioManager.play("rewind")
	return true


func _record_history(delta: float) -> void:
	history_clock += delta
	while history_clock >= HISTORY_STEP:
		history_clock -= HISTORY_STEP
		history.append(_snapshot())
		var history_limit: int = 151 + int(GameState.upgrades.get("temporal", 0)) * 30
		if history.size() > history_limit:
			history.pop_front()


func _snapshot() -> Dictionary:
	return {"pos": player["pos"], "angle": player["angle"], "shot": last_shot, "hp": player["hp"]}


func _update_echo(delta: float) -> void:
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
			if _line_of_sight(frame["pos"], enemy["pos"]):
				_damage_enemy(enemy, 1, "echo")
				run_echo_hits += 1
				break


func _update_bullets(delta: float) -> void:
	for index in range(bullets.size() - 1, -1, -1):
		var bullet: Dictionary = bullets[index]
		bullet["pos"] += bullet["velocity"] * delta
		bullet["life"] -= delta
		var wall_hit := false
		for wall in level_walls:
			if _circle_hits_rect(bullet["pos"], 2.0, wall):
				wall_hit = true
				break
		var enemy_hit: Dictionary = {}
		for enemy in enemies:
			if enemy["hp"] > 0 and bullet["pos"].distance_to(enemy["pos"]) < enemy["radius"] + 3.0:
				enemy_hit = enemy
				break
		if not enemy_hit.is_empty():
			_damage_enemy(enemy_hit, 1, "bullet")
		if wall_hit or not enemy_hit.is_empty() or bullet["life"] <= 0.0:
			bullets.remove_at(index)


func _update_enemies(delta: float) -> void:
	for enemy in enemies:
		if enemy["hp"] <= 0:
			continue
		enemy["flash"] = maxf(0.0, enemy["flash"] - delta)
		enemy["reveal"] = maxf(0.0, enemy["reveal"] - delta)
		enemy["stun"] = maxf(0.0, enemy["stun"] - delta)
		enemy["decoy_grace"] = maxf(0.0, enemy["decoy_grace"] - delta)
		enemy["attack_cooldown"] = maxf(0.0, enemy["attack_cooldown"] - delta)
		if enemy["id"] == enemy_attack_owner_id and enemy["state"] != "windup" and enemy["stun"] <= 0.0:
			enemy_attack_owner_id = -1
		if enemy["stun"] > 0.0:
			continue
		if enemy["state"] == "windup":
			_update_enemy_attack(enemy, delta)
			continue

		var alert_boost: float = 1.0 + alert_level * 0.12
		var void_step_vision_scale: float = 0.8 if player["void_step_active_time"] > 0.0 else 1.0
		var vision_range: float = 315.0 * difficulty_scale * alert_boost * void_step_vision_scale
		var view_angle: float = minf(1.22, 0.86 * difficulty_scale * alert_boost)
		var player_visible: bool = _can_see(enemy, player["pos"], vision_range, view_angle)
		var decoy_visible: bool = quantum_active and not enemy["decoy_ignored"] and _can_see(enemy, quantum_anchor, vision_range, view_angle)
		if decoy_visible:
			enemy["decoy_focus"] = true
			enemy["state"] = "hunt"
			enemy["target"] = quantum_anchor
			enemy["timer"] = 2.2

		var decoy_search_finished: bool = false
		var decoy_investigating: bool = false
		if enemy["decoy_focus"] and quantum_active:
			if enemy["pos"].distance_to(quantum_anchor) <= 32.0:
				decoy_investigating = true
				if enemy["decoy_investigation_timer"] < 0.0:
					enemy["decoy_investigation_timer"] = 1.0
				else:
					enemy["decoy_investigation_timer"] -= delta
					if enemy["decoy_investigation_timer"] <= 0.0:
						enemy["decoy_focus"] = false
						enemy["decoy_ignored"] = true
						enemy["decoy_grace"] = 0.0
						enemy["state"] = "search"
						enemy["suspicion"] = 0.0
						enemy["search_origin"] = player["pos"]
						enemy["search_index"] = -1
						_advance_search_target(enemy)
						decoy_search_finished = true
			else:
				enemy["decoy_investigation_timer"] = -1.0

		if decoy_search_finished:
			pass
		elif decoy_investigating:
			enemy["state"] = "investigate"
			enemy["target"] = quantum_anchor
		elif enemy["decoy_focus"] and quantum_active:
			enemy["target"] = quantum_anchor
		elif player_visible and enemy["decoy_grace"] <= 0.0:
			enemy["decoy_focus"] = false
			enemy["suspicion"] = minf(1.0, enemy["suspicion"] + delta * 1.8 * difficulty_scale)
			if enemy["suspicion"] >= 0.72:
				enemy["state"] = "hunt"
				enemy["sound_response"] = false
				enemy["target"] = player["pos"]
				enemy["timer"] = 2.2
				alert_level = minf(1.0, alert_level + delta * 0.65)
			elif enemy["state"] not in ["hunt", "investigate"]:
				enemy["state"] = "investigate"
				enemy["target"] = player["pos"]
				enemy["timer"] = 0.8
		else:
			enemy["suspicion"] = maxf(0.0, enemy["suspicion"] - delta * 0.55)

		if decoy_investigating and not decoy_search_finished:
			continue

		if enemy["state"] != "hunt" and not enemy["decoy_focus"]:
			var sound: Dictionary = _nearest_sound(enemy["pos"])
			if not sound.is_empty() and sound["id"] != enemy["heard_noise_id"]:
				if enemy["sound_response"] or _sound_response_count() < MAX_SOUND_RESPONDERS:
					enemy["heard_noise_id"] = sound["id"]
					enemy["sound_response"] = true
					enemy["state"] = "investigate"
					enemy["target"] = sound["pos"]
					enemy["search_origin"] = sound["pos"]
					enemy["search_index"] = -1
					enemy["timer"] = 3.2 if sound["kind"] in ["sonar", "alarm"] else 1.8

		var target_visible: bool = bool(enemy["decoy_focus"]) and quantum_active
		target_visible = target_visible or (player_visible and enemy["suspicion"] >= 0.72 and enemy["decoy_grace"] <= 0.0)
		_update_enemy_state(enemy, delta, target_visible)

	alert_level = maxf(0.0, alert_level - delta * (0.025 if _any_hunter() else 0.09))


func _update_enemy_state(enemy: Dictionary, delta: float, player_visible: bool) -> void:
	var target: Vector2 = enemy["target"]
	var speed: float = 49.0 * difficulty_scale * (1.0 + alert_level * 0.12)
	match enemy["state"]:
		"hunt":
			enemy["timer"] -= delta
			if not player_visible and not (enemy["decoy_focus"] and quantum_active) and enemy["timer"] <= 0.0:
				enemy["state"] = "search"
				enemy["search_origin"] = enemy["target"]
				enemy["search_index"] = -1
				_advance_search_target(enemy)
			if enemy["decoy_focus"] and quantum_active:
				enemy["target"] = quantum_anchor
			target = enemy["target"]
			speed = 220.0 * difficulty_scale * (1.0 + alert_level * 0.16)
		"investigate":
			enemy["timer"] -= delta
			target = enemy["target"]
			speed = 78.0 * difficulty_scale
			if enemy["pos"].distance_to(target) < 20.0:
				enemy["state"] = "search"
				enemy["search_index"] = -1
				_advance_search_target(enemy)
				target = enemy["target"]
			elif enemy["timer"] <= 0.0:
				enemy["state"] = "patrol"
				enemy["sound_response"] = false
		"search":
			enemy["timer"] -= delta
			target = enemy["target"]
			speed = 60.0 * difficulty_scale
			if enemy["timer"] <= 0.0 or enemy["pos"].distance_to(target) < 15.0:
				_advance_search_target(enemy)
				target = enemy["target"]
		_:
			var patrol: Array = enemy["patrol"]
			target = patrol[enemy["patrol_index"]]
			if enemy["pos"].distance_to(target) < 12.0:
				enemy["patrol_index"] = (enemy["patrol_index"] + 1) % patrol.size()
				target = patrol[enemy["patrol_index"]]
	if enemy["state"] == "patrol":
		var patrol_path: Array = enemy["patrol"]
		target = patrol_path[enemy["patrol_index"]]
	var attack_target: Vector2 = quantum_anchor if enemy["decoy_focus"] and quantum_active else player["pos"]
	var waiting_for_attack_turn: bool = (
		enemy["state"] == "hunt"
		and enemy_attack_owner_id != -1
		and enemy_attack_owner_id != enemy["id"]
		and enemy["pos"].distance_to(attack_target) <= 78.0
	)
	if enemy["pos"].distance_to(target) > 4.0 and not waiting_for_attack_turn:
		enemy["angle"] = enemy["pos"].angle_to_point(target)
		_move_actor(enemy, Vector2.RIGHT.rotated(enemy["angle"]) * speed * delta)

	if (
		enemy_attack_owner_id == -1
		and enemy["state"] == "hunt"
		and enemy["attack_cooldown"] <= 0.0
		and enemy["id"] == _nearest_attack_candidate_id()
		and enemy["pos"].distance_to(attack_target) < 78.0
	):
		enemy["state"] = "windup"
		enemy["attack_timer"] = ENEMY_ATTACK_WINDUP
		enemy["attack_target"] = attack_target
		enemy["attack_target_is_decoy"] = enemy["decoy_focus"] and quantum_active
		enemy["angle"] = enemy["pos"].angle_to_point(attack_target)
		enemy_attack_owner_id = enemy["id"]


func _nearest_attack_candidate_id() -> int:
	var nearest_enemy_id := -1
	var nearest_distance := INF
	for candidate in enemies:
		if candidate["hp"] <= 0 or candidate["stun"] > 0.0 or candidate["state"] != "hunt" or candidate["attack_cooldown"] > 0.0:
			continue
		var target: Vector2 = quantum_anchor if candidate["decoy_focus"] and quantum_active else player["pos"]
		var distance: float = candidate["pos"].distance_to(target)
		if distance < 78.0 and distance < nearest_distance:
			nearest_distance = distance
			nearest_enemy_id = candidate["id"]
	return nearest_enemy_id


func _sound_response_count() -> int:
	var count := 0
	for responder in enemies:
		if responder["hp"] > 0 and responder["sound_response"]:
			count += 1
	return count


func _advance_search_target(enemy: Dictionary) -> void:
	enemy["search_index"] += 1
	if enemy["search_index"] >= 4:
		enemy["state"] = "patrol"
		enemy["sound_response"] = false
		return
	var phase: float = float(enemy["id"]) * 1.73 + float(enemy["search_index"]) * TAU / 4.0
	var radius: float = 30.0 + float((enemy["id"] + enemy["search_index"]) % 2) * 22.0
	var candidate: Vector2 = enemy["search_origin"] + Vector2.RIGHT.rotated(phase) * radius
	enemy["target"] = candidate if _can_occupy(candidate, enemy["radius"]) else enemy["search_origin"]
	enemy["timer"] = 1.05


func _update_enemy_attack(enemy: Dictionary, delta: float) -> void:
	enemy["attack_timer"] -= delta
	if enemy["attack_timer"] > 0.0:
		return
	var attack_target: Vector2 = enemy["attack_target"]
	var attack_is_decoy: bool = enemy["attack_target_is_decoy"]
	if attack_is_decoy:
		var decoy_offset: Vector2 = attack_target - enemy["pos"]
		if decoy_offset.length_squared() > 0.0:
			enemy["angle"] = decoy_offset.angle()
			_move_actor(enemy, decoy_offset.normalized() * minf(decoy_offset.length(), ENEMY_ATTACK_LUNGE_DISTANCE))
		var decoy_hit: bool = quantum_active and quantum_anchor.distance_to(attack_target) <= 35.0 and enemy["pos"].distance_to(attack_target) <= 92.0
		enemy["attack_cooldown"] = 1.65
		enemy["stun"] = maxf(enemy["stun"], ENEMY_ATTACK_RECOVERY)
		if decoy_hit:
			_collapse_quantum_decoy()
			_set_message("量子诱饵吸引了攻击并消散；本体未受伤。")
		else:
			enemy["state"] = "hunt"
			enemy["target"] = quantum_anchor
			enemy["decoy_focus"] = quantum_active
			enemy["timer"] = 2.2
		enemy["attack_target_is_decoy"] = false
		return
	var player_offset: Vector2 = player["pos"] - enemy["pos"]
	if player_offset.length_squared() > 0.0:
		enemy["angle"] = player_offset.angle()
		_move_actor(enemy, player_offset.normalized() * minf(player_offset.length(), ENEMY_ATTACK_LUNGE_DISTANCE))
	attack_target = player["pos"]
	var hit: bool = player["pos"].distance_to(enemy["pos"]) <= ENEMY_ATTACK_HIT_RADIUS
	enemy["attack_cooldown"] = 1.65
	enemy["sound_response"] = false
	enemy["search_origin"] = attack_target
	enemy["search_index"] = -1
	enemy["state"] = "search"
	_advance_search_target(enemy)
	enemy["stun"] = maxf(enemy["stun"], ENEMY_ATTACK_RECOVERY)
	if not hit or player["invulnerable"] > 0.0:
		_set_message("蓄力攻击落空，趁机拉开距离。")
		return
	player["hp"] -= 1
	player["invulnerable"] = 1.2
	player["stun"] = 0.18
	shake_time = 0.24
	shake_strength = 5.0
	var knockback: Vector2 = enemy["pos"].direction_to(player["pos"]) * 35.0
	_move_actor(player, knockback)
	AudioManager.play("hit")
	if player["hp"] <= 0:
		_finish_run(false)
	else:
		_set_message("信号受损！红色预警后及时闪避。")


func _nearest_sound(position: Vector2) -> Dictionary:
	var nearest: Dictionary = {}
	var nearest_distance: float = INF
	for sound in noises:
		var distance: float = position.distance_to(sound["pos"])
		if sound["life"] > 0.0 and distance < sound["radius"] and distance < nearest_distance:
			if _line_of_sight(position, sound["pos"]) or distance < sound["radius"] * 0.55:
				nearest = sound
				nearest_distance = distance
	return nearest


func _tick_noises(delta: float) -> void:
	for index in range(noises.size() - 1, -1, -1):
		noises[index]["life"] -= delta
		if noises[index]["life"] <= 0.0:
			noises.remove_at(index)


func _add_noise(position: Vector2, radius: float, kind: String, lifetime: float) -> int:
	noise_sequence += 1
	noises.append({"id": noise_sequence, "pos": position, "radius": radius, "kind": kind, "life": lifetime})
	return noise_sequence


func _update_pulses(delta: float) -> void:
	for pulse_index in range(pulses.size() - 1, -1, -1):
		var pulse: Dictionary = pulses[pulse_index]
		pulse["life"] -= delta
		pulse["previous_radius"] = pulse["radius"]
		pulse["radius"] = pulse["max_radius"] * (1.0 - pulse["life"] / 0.68)
		for enemy in enemies:
			var hit: Dictionary = pulse["hit"]
			if enemy["hp"] <= 0 or hit.has(enemy["id"]):
				continue
			var distance: float = pulse["pos"].distance_to(enemy["pos"])
			if distance <= pulse["radius"] and distance >= pulse["previous_radius"] - 16.0:
				hit[enemy["id"]] = true
				var reveal_time: float = maxf(0.5, 1.1 - 0.1 * (current_stage - 1) - 0.07 * current_loop)
				enemy["reveal"] = maxf(enemy["reveal"], reveal_time)
		if pulse["life"] <= 0.0:
			pulses.remove_at(pulse_index)


func _damage_enemy(enemy: Dictionary, amount: int, source: String) -> void:
	if enemy["hp"] <= 0:
		return
	enemy["hp"] -= amount
	enemy["flash"] = 0.16
	if enemy["hp"] <= 0:
		enemy["state"] = "down"
		if enemy["id"] == enemy_attack_owner_id:
			enemy_attack_owner_id = -1
		run_kills += 1
		if source == "echo":
			_set_message("回响击中了目标。")
	else:
		enemy["state"] = "investigate"
		enemy["timer"] = 1.4
		enemy["target"] = player["pos"]


func _update_objectives() -> void:
	for crystal in crystals:
		if not crystal["collected"] and player["pos"].distance_to(crystal["pos"]) < 24.0:
			crystal["collected"] = true
			AudioManager.play("collect")
			_set_message("回响碎片已回收。")
	if _collected_count() == crystals.size() and player["pos"].distance_to(exit_position) < 38.0:
		_finish_run(true)


func _finish_run(victory: bool) -> void:
	if not active:
		return
	active = false
	ending = "win" if victory else "lose"
	if victory:
		stage_result = GameState.record_stage(
			current_stage,
			current_loop,
			elapsed,
			player["hp"],
			player["max_hp"],
			run_kills,
			_collected_count(),
			run_echo_hits,
			alert_level,
			split_used
		)
	else:
		stage_result = GameState.record_failure(run_kills, _collected_count(), run_echo_hits)
	AudioManager.play("win" if victory else "lose")
	if victory:
		_show_ending()
	else:
		_show_game_over_panel()


func _move_actor(actor: Dictionary, motion: Vector2) -> void:
	var radius: float = actor["radius"]
	var current: Vector2 = actor["pos"]
	var next_x: Vector2 = Vector2(clampf(current.x + motion.x, 43.0 + radius, WORLD_SIZE.x - 43.0 - radius), current.y)
	if _can_occupy(next_x, radius):
		current.x = next_x.x
	var next_y: Vector2 = Vector2(current.x, clampf(current.y + motion.y, 43.0 + radius, WORLD_SIZE.y - 43.0 - radius))
	if _can_occupy(next_y, radius):
		current.y = next_y.y
	actor["pos"] = current


func _can_occupy(position: Vector2, radius: float) -> bool:
	if position.x < 43.0 + radius or position.x > WORLD_SIZE.x - 43.0 - radius:
		return false
	if position.y < 43.0 + radius or position.y > WORLD_SIZE.y - 43.0 - radius:
		return false
	for wall in level_walls:
		if _circle_hits_rect(position, radius, wall):
			return false
	return true


func _circle_hits_rect(position: Vector2, radius: float, rect: Rect2) -> bool:
	var closest: Vector2 = Vector2(
		clampf(position.x, rect.position.x, rect.end.x),
		clampf(position.y, rect.position.y, rect.end.y)
	)
	return position.distance_squared_to(closest) < radius * radius


func _line_of_sight(start: Vector2, finish: Vector2) -> bool:
	var distance: float = start.distance_to(finish)
	var steps: int = maxi(1, ceili(distance / 8.0))
	for step in range(1, steps):
		var position: Vector2 = start.lerp(finish, float(step) / float(steps))
		for wall in level_walls:
			if wall.has_point(position):
				return false
	return true


func _can_see(enemy: Dictionary, target: Vector2, distance_limit: float, view_angle := 0.86) -> bool:
	var offset: Vector2 = target - enemy["pos"]
	var distance: float = offset.length()
	if distance > distance_limit or not _line_of_sight(enemy["pos"], target):
		return false
	if distance < 58.0:
		return true
	return absf(wrapf(offset.angle() - enemy["angle"], -PI, PI)) < view_angle / 2.0


func _any_hunter() -> bool:
	for enemy in enemies:
		if enemy["state"] == "hunt" and enemy["hp"] > 0:
			return true
	return false


func _collected_count() -> int:
	var count: int = 0
	for crystal in crystals:
		if crystal["collected"]:
			count += 1
	return count


func _set_message(text: String) -> void:
	message = text
	message_time = 2.2


func _build_ui() -> void:
	skill_ui_layer = CanvasLayer.new()
	skill_ui_layer.layer = 2
	skill_ui_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(skill_ui_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_ui_layer.add_child(root)

	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 22.0
	top.offset_top = 16.0
	top.offset_right = -22.0
	top.offset_bottom = 58.0
	root.add_child(top)
	health_label = _new_label("SIGNAL  ◆ ◆ ◆", 13, CYAN)
	objective_label = _new_label("ECHOES  0 / 3", 13, Color(0.9, 0.94, 0.98))
	alert_label = _new_label("未被发现", 13, CYAN)
	top.add_child(health_label)
	health_bar = ProgressBar.new()
	health_bar.custom_minimum_size = Vector2(100, 14)
	health_bar.show_percentage = false
	health_bar.max_value = 100.0
	var health_background := StyleBoxFlat.new()
	health_background.bg_color = Color(0.1, 0.1, 0.1)
	health_bar.add_theme_stylebox_override("background", health_background)
	var health_fill := StyleBoxFlat.new()
	health_fill.bg_color = Color(1.0, 0.0, 0.0)
	health_bar.add_theme_stylebox_override("fill", health_fill)
	top.add_child(health_bar)
	state_label = _new_label("状态：潜行中", 11, Color(0.65, 0.68, 0.72))
	top.add_child(state_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	top.add_child(objective_label)
	var second_spacer := Control.new()
	second_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(second_spacer)
	top.add_child(alert_label)

	var bottom := HBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 22.0
	bottom.offset_top = -52.0
	bottom.offset_right = -22.0
	bottom.offset_bottom = -13.0
	bottom.add_child(_new_label("R  回溯", 11, PURPLE))
	bottom.add_child(_new_label("E  声波", 11, CYAN))
	bottom.add_child(_new_label("Q  量子态", 11, PURPLE))
	rewind_label = _new_label("最多 5 秒", 11, Color(0.65, 0.71, 0.79))
	sonar_label = _new_label("就绪", 11, CYAN)
	quantum_label = _new_label("就绪", 11, CYAN)
	bottom.add_child(rewind_label)
	bottom.add_child(sonar_label)
	bottom.add_child(quantum_label)
	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(bottom_spacer)
	status_label = _new_label("", 11, PURPLE)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bottom.add_child(status_label)
	root.add_child(bottom)

	overlay = ColorRect.new()
	overlay.color = Color(0.02, 0.035, 0.055, 0.82)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	root.add_child(overlay)


func _new_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _show_menu() -> void:
	shop_return_screen = "menu"
	var loop_text: String = " · 虚空轮回 %d" % current_loop if current_loop > 0 else ""
	_show_panel("ECHOES OF THE VOID", "第 %02d 区%s\n总分 %d · 共鸣币 %d · 最佳 %.1f 秒" % [
		current_stage,
		loop_text,
		GameState.total_score,
		GameState.resonance_tokens,
		GameState.best_time_seconds,
	])
	panel.custom_minimum_size = Vector2(520, 440)
	_add_panel_button("开始游戏 / 进入选关", _open_stage_select, 46)
	_add_panel_button("共鸣工坊", _show_shop, 46)
	_add_panel_button("设置", _show_settings, 46)
	_add_panel_button("退出游戏", _quit_game, 46)
	_add_small_note("WASD / 左摇杆移动 · 鼠标 / 右摇杆瞄准 · 按住左键射击")


func _select_stage(stage: int) -> void:
	if stage < 1 or stage > GameState.MAX_STAGE or stage > GameState.unlocked_stage:
		push_warning("Ignored selection of locked or invalid stage %d." % stage)
		return
	GameState.current_stage = stage
	GameState.save_progress()
	_start_mission()


func _open_stage_select() -> void:
	_show_panel("选择关卡", "选择已解锁的区域开始行动。")
	panel.custom_minimum_size = Vector2(600, 400)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 210)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.get_child(0).add_child(scroll)
	var stage_list := VBoxContainer.new()
	stage_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_list.add_theme_constant_override("separation", 6)
	scroll.add_child(stage_list)

	var stage_names: Array[String] = ["第一关", "第二关", "第三关"]
	for stage in range(1, GameState.MAX_STAGE + 1):
		var unlocked: bool = stage <= GameState.unlocked_stage
		var stage_name: String = stage_names[stage - 1] if stage <= stage_names.size() else "第 %02d 关" % stage
		var stage_button := Button.new()
		stage_button.text = stage_name + ("" if unlocked else " · 锁定")
		stage_button.custom_minimum_size = Vector2(0, 38)
		stage_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stage_button.disabled = not unlocked
		stage_button.pressed.connect(_select_stage.bind(stage))
		stage_list.add_child(stage_button)
	_add_panel_button("返回主菜单", _show_menu)


func _show_pause() -> void:
	_show_panel("时间暂存", "行动暂停。设置会在本机 user://echoes_save.cfg 中保存。")
	_add_panel_button("继续行动", _resume_mission)
	_add_panel_button("设置", _show_settings)
	_add_panel_button("返回主菜单", _leave_to_menu)


func _show_settings() -> void:
	_show_panel("设置", "音量、画面和手柄灵敏度会自动保存。")
	var volume_label: Label = _new_label("主音量  %d%%" % int(float(GameState.settings["master_volume"]) * 100.0), 13, Color(0.87, 0.91, 0.97))
	panel.get_child(0).add_child(volume_label)
	var volume_slider := HSlider.new()
	volume_slider.min_value = 0.0
	volume_slider.max_value = 1.0
	volume_slider.step = 0.01
	volume_slider.value = float(GameState.settings["master_volume"])
	volume_slider.value_changed.connect(func(value: float) -> void:
		GameState.settings["master_volume"] = value
		volume_label.text = "主音量  %d%%" % int(value * 100.0)
		GameState.save_progress()
	)
	panel.get_child(0).add_child(volume_slider)
	var shake_toggle := CheckButton.new()
	shake_toggle.text = "受击屏幕震动"
	shake_toggle.button_pressed = bool(GameState.settings["screen_shake"])
	shake_toggle.toggled.connect(func(enabled: bool) -> void:
		GameState.settings["screen_shake"] = enabled
		GameState.save_progress()
	)
	panel.get_child(0).add_child(shake_toggle)
	var sensitivity_label: Label = _new_label("手柄瞄准灵敏度  %.1fx" % float(GameState.settings["gamepad_sensitivity"]), 13, Color(0.87, 0.91, 0.97))
	panel.get_child(0).add_child(sensitivity_label)
	var sensitivity_slider := HSlider.new()
	sensitivity_slider.min_value = 0.5
	sensitivity_slider.max_value = 2.0
	sensitivity_slider.step = 0.05
	sensitivity_slider.value = float(GameState.settings["gamepad_sensitivity"])
	sensitivity_slider.value_changed.connect(func(value: float) -> void:
		GameState.settings["gamepad_sensitivity"] = value
		sensitivity_label.text = "手柄瞄准灵敏度  %.1fx" % value
		GameState.save_progress()
	)
	panel.get_child(0).add_child(sensitivity_slider)
	_add_panel_button("返回", _return_from_settings)


func _return_from_settings() -> void:
	if paused:
		_show_pause()
	elif active:
		overlay.visible = false
		_overlay_open = false
	else:
		_show_menu()


func _show_ending() -> void:
	shop_return_screen = "ending"
	if ending == "win":
		var next_stage: int = int(stage_result.get("next_stage", GameState.current_stage))
		var next_loop: int = int(stage_result.get("next_loop", GameState.loop_count))
		var next_label: String = "开启虚空轮回 %d+" % next_loop if current_stage == GameState.MAX_STAGE else "进入第 %02d 区" % next_stage
		_show_panel(
			"区域 %02d 清除 · %s 级" % [current_stage, stage_result.get("rank", "C")],
			"得分 %d · 获得 %d 枚共鸣币\\n总分 %d · 最佳时间 %.1f 秒\\n猎手击倒 %d · 回响命中 %d" % [
				stage_result.get("score", 0),
				stage_result.get("reward", 0),
				GameState.total_score,
				GameState.best_time_seconds,
				run_kills,
				run_echo_hits,
			]
		)
		_add_panel_button(next_label, _start_mission)
		_add_panel_button("共鸣工坊", _show_shop)
		_add_panel_button("返回主菜单", _leave_to_menu)
	else:
		_show_panel("虚空吞没", "本次得分 %d · 获得 %d 枚共鸣币\\n当前区域：%02d · 虚空轮回：%d+" % [
			stage_result.get("score", 0),
			stage_result.get("reward", 0),
			current_stage,
			current_loop,
		])
		_add_panel_button("重新挑战第 %02d 区" % current_stage, _start_mission)
		_add_panel_button("共鸣工坊", _show_shop)
		_add_panel_button("返回主菜单", _leave_to_menu)


func _show_shop() -> void:
	_show_panel("共鸣工坊", "共鸣币：%d · 每项升级最多两级" % GameState.resonance_tokens)
	var options: Array = [
		["vitality", "稳态外壳", "最大信号 +1", 2],
		["temporal", "记忆扩容", "回溯时长 +1 秒", 2],
		["sonar", "聚焦声纹", "声波冷却 -0.3 秒", 2],
	]
	for option in options:
		var upgrade_id: String = option[0]
		var level: int = int(GameState.upgrades.get(upgrade_id, 0))
		var row_label: Label = _new_label("%s  Lv.%d/%d  ·  %s" % [option[1], level, option[3], option[2]], 13, Color(0.87, 0.91, 0.97))
		panel.get_child(0).add_child(row_label)
		var cost := GameState.upgrade_cost(upgrade_id)
		var button_text: String = "已满级" if cost < 0 else "购买升级 · %d 共鸣币" % cost
		var button := Button.new()
		button.text = button_text
		button.custom_minimum_size = Vector2(0, 34)
		button.disabled = cost < 0 or GameState.resonance_tokens < cost
		button.pressed.connect(_buy_upgrade.bind(upgrade_id))
		panel.get_child(0).add_child(button)
	_add_panel_button("返回结算" if shop_return_screen == "ending" else "返回主菜单", _return_from_shop)


func _buy_upgrade(upgrade_id: String) -> void:
	if GameState.purchase_upgrade(upgrade_id):
		_set_message("升级已解锁：%s" % upgrade_id)
		AudioManager.play("collect")
	else:
		_set_message("共鸣币不足或该升级已满级。")
	_show_shop()


func _return_from_shop() -> void:
	if shop_return_screen == "ending":
		_show_ending()
	else:
		_show_menu()


func _show_panel(title: String, description: String) -> void:
	for child in overlay.get_children():
		child.queue_free()
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 390)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.075, 0.105, 0.98)
	style.border_color = Color(0.28, 0.42, 0.5, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	panel.add_child(layout)
	var heading := _new_label(title, 28, Color(0.91, 0.96, 0.98))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(heading)
	var body := _new_label(description, 13, Color(0.67, 0.74, 0.83))
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(body)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 4
	layout.add_child(spacer)
	overlay.visible = true
	_overlay_open = true


func _add_panel_button(text: String, action: Callable, button_height: float = 38.0) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, button_height)
	button.add_theme_font_size_override("font_size", 14)
	button.pressed.connect(action)
	panel.get_child(0).add_child(button)


func _add_small_note(text: String) -> void:
	var note := _new_label(text, 10, Color(0.52, 0.59, 0.69))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.get_child(0).add_child(note)


func _start_mission() -> void:
	_new_mission()
	active = true
	paused = false
	get_tree().paused = false
	overlay.visible = false
	_overlay_open = false
	game_over_panel.visible = false
	_update_player_status_ui()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	AudioManager.play("quantum")
	queue_redraw()


func _resume_mission() -> void:
	paused = false
	overlay.visible = false
	_overlay_open = false


func _open_skill_select_panel() -> void:
	if paused or skill_select_panel.visible:
		return
	_refresh_skill_select_button_labels()
	paused = true
	get_tree().paused = true
	skill_select_overlay_was_visible = overlay.visible
	if skill_select_overlay_was_visible:
		overlay.visible = false
	skill_select_panel.visible = true


func _build_skill_select_panel() -> void:
	skill_select_panel = Control.new()
	skill_select_panel.name = "SkillSelectPanel"
	skill_select_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	skill_ui_layer.add_child(skill_select_panel)

	var background := ColorRect.new()
	background.color = Color(0.02, 0.035, 0.055, 0.88)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	skill_select_panel.add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	skill_select_panel.add_child(center)
	var layout := VBoxContainer.new()
	layout.name = "VBoxContainer"
	layout.custom_minimum_size = Vector2(380, 0)
	layout.add_theme_constant_override("separation", 14)
	center.add_child(layout)

	var heading := _new_label("选择战术技能", 26, Color(0.91, 0.96, 0.98))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(heading)
	skill_button_1 = _new_modal_button("量子爆震")
	skill_button_1.pressed.connect(_on_skill_button_1_pressed)
	layout.add_child(skill_button_1)
	skill_button_2 = _new_modal_button("回溯诱饵")
	skill_button_2.pressed.connect(_on_skill_button_2_pressed)
	layout.add_child(skill_button_2)
	skill_button_3 = _new_modal_button("虚空步")
	skill_button_3.pressed.connect(_on_skill_button_3_pressed)
	layout.add_child(skill_button_3)
	_set_modal_ui_tree(skill_select_panel)
	skill_select_panel.visible = false


func _build_game_over_panel() -> void:
	game_over_panel = Control.new()
	game_over_panel.name = "GameOverPanel"
	game_over_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	skill_ui_layer.add_child(game_over_panel)

	var background := ColorRect.new()
	background.color = Color(0.02, 0.035, 0.055, 0.9)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game_over_panel.add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game_over_panel.add_child(center)
	var layout := VBoxContainer.new()
	layout.custom_minimum_size = Vector2(380, 0)
	layout.add_theme_constant_override("separation", 14)
	center.add_child(layout)
	var heading := _new_label("信号中断", 28, Color(0.96, 0.43, 0.53))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(heading)
	var description := _new_label("本次行动已结束。", 14, Color(0.78, 0.83, 0.9))
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(description)
	var restart_button := _new_modal_button("重新开始")
	restart_button.pressed.connect(_restart_current_scene)
	layout.add_child(restart_button)
	var stage_select_button := _new_modal_button("返回主菜单")
	stage_select_button.pressed.connect(_return_to_stage_select)
	layout.add_child(stage_select_button)
	_set_modal_ui_tree(game_over_panel)
	game_over_panel.visible = false


func _new_modal_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 46)
	return button


func _set_modal_ui_tree(node: Node) -> void:
	node.process_mode = Node.PROCESS_MODE_ALWAYS
	var control_node: Control = node as Control
	if control_node != null:
		if control_node is Button:
			control_node.mouse_filter = Control.MOUSE_FILTER_STOP
		else:
			control_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_set_modal_ui_tree(child)


func _close_skill_select_panel() -> void:
	skill_select_panel.visible = false
	if skill_select_overlay_was_visible:
		overlay.visible = true
		skill_select_overlay_was_visible = false
	paused = false
	get_tree().paused = false


func _show_game_over_panel() -> void:
	paused = true
	get_tree().paused = true
	overlay.visible = false
	_overlay_open = false
	game_over_panel.visible = true


func _restart_current_scene() -> void:
	paused = false
	get_tree().paused = false
	GameState.launch_selected_stage = true
	var error := get_tree().reload_current_scene()
	if error != OK:
		GameState.launch_selected_stage = false
		push_error("Could not restart the current scene (%s)." % error_string(error))


func _return_to_stage_select() -> void:
	paused = false
	get_tree().paused = false
	var error := get_tree().change_scene_to_file("res://scenes/stage_select.tscn")
	if error != OK:
		push_error("Could not open the stage selection screen (%s)." % error_string(error))


func _select_tactical_skill(skill_id: String) -> void:
	if not skill_select_panel.visible:
		return
	var skill_names: Dictionary = {
		"quantum_blast": "量子爆震",
		"rewind_decoy": "回溯诱饵",
		"void_step": "虚空步",
	}
	if GameState.select_tactical_skill(skill_id):
		equipped_skill = skill_id
		player["equipped_skill"] = equipped_skill
		_set_message("战术技能已解锁并装备：%s。" % skill_names[skill_id])
	else:
		_set_message("技能保存失败；解锁与装备状态未更改。")
	_close_skill_select_panel()
	if active:
		_update_hud()


func _refresh_skill_select_button_labels() -> void:
	skill_button_1.text = _skill_select_button_text("量子爆震", "quantum_blast")
	skill_button_2.text = _skill_select_button_text("回溯诱饵", "rewind_decoy")
	skill_button_3.text = _skill_select_button_text("虚空步", "void_step")


func _skill_select_button_text(skill_name: String, skill_id: String) -> String:
	return "%s (已装备)" % skill_name if GameState.equipped_skill == skill_id else skill_name


func _has_tactical_skill(skill_id: String) -> bool:
	return player.get("equipped_skill", "") == skill_id


func _on_skill_button_1_pressed() -> void:
	print("点击了技能1")
	_select_tactical_skill("quantum_blast")


func _on_skill_button_2_pressed() -> void:
	print("点击了技能2")
	_select_tactical_skill("rewind_decoy")


func _on_skill_button_3_pressed() -> void:
	print("点击了技能3")
	_select_tactical_skill("void_step")


func _toggle_pause() -> void:
	paused = not paused
	if paused:
		_show_pause()
	else:
		overlay.visible = false
		_overlay_open = false


func _leave_to_menu() -> void:
	active = false
	paused = false
	_show_menu()


func _quit_game() -> void:
	GameState.save_progress()
	get_tree().quit()


func _update_hud() -> void:
	var health: String = ""
	for index in range(player["max_hp"]):
		health += "◆ " if index < player["hp"] else "◇ "
	health_label.text = "SIGNAL  " + health
	objective_label.text = "第 %02d 区 · 回响  %d / %d" % [current_stage, _collected_count(), crystals.size()]
	alert_label.text = "猎手已警觉" if alert_level > 0.28 else "未被发现"
	alert_label.add_theme_color_override("font_color", RED if alert_level > 0.28 else CYAN)
	status_label.text = message if message_time > 0.0 else ""
	rewind_label.text = "%.1f 秒" % (rewind_frames.size() / 30.0) if not rewind_frames.is_empty() else "最多 %d 秒" % (5 + int(GameState.upgrades.get("temporal", 0)))
	sonar_label.text = "%.1f 秒" % sonar_cooldown if sonar_cooldown > 0.0 else "就绪"
	quantum_label.text = "叠加中" if quantum_active else "%.1f 秒" % quantum_cooldown if quantum_cooldown > 0.0 else "就绪"
	rewind_label.add_theme_color_override("font_color", PURPLE if not rewind_frames.is_empty() else Color(0.65, 0.71, 0.79))
	sonar_label.add_theme_color_override("font_color", Color(0.5, 0.56, 0.64) if sonar_cooldown > 0.0 else CYAN)
	quantum_label.add_theme_color_override("font_color", PURPLE if quantum_active else CYAN)
	_update_player_status_ui()


func _update_player_status_ui() -> void:
	health_bar.max_value = 100.0
	health_bar.value = 100.0 * float(player["hp"]) / float(maxi(1, int(player["max_hp"])))
	if quantum_active:
		state_label.text = "状态：量子态"
		state_label.add_theme_color_override("font_color", Color(0.35, 0.72, 1.0))
	elif alert_level > 0.28 or _any_hunter():
		state_label.text = "状态：已发现"
		state_label.add_theme_color_override("font_color", RED)
	else:
		state_label.text = "状态：潜行中"
		state_label.add_theme_color_override("font_color", Color(0.65, 0.68, 0.72))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), Color(0.035, 0.047, 0.07))
	for x in range(44, int(WORLD_SIZE.x) - 43, 40):
		draw_line(Vector2(x, 44), Vector2(x, WORLD_SIZE.y - 44), Color(0.19, 0.27, 0.34, 0.15), 1.0)
	for y in range(44, int(WORLD_SIZE.y) - 43, 40):
		draw_line(Vector2(44, y), Vector2(WORLD_SIZE.x - 44, y), Color(0.19, 0.27, 0.34, 0.15), 1.0)
	draw_rect(Rect2(43, 43, WORLD_SIZE.x - 86, WORLD_SIZE.y - 86), Color(0.49, 0.91, 0.88, 0.16), false, 1.0)

	for wall in level_walls:
		draw_rect(wall.grow(3.0), Color(0.0, 0.0, 0.0, 0.2))
		draw_rect(wall, Color(0.09, 0.14, 0.19))
		draw_rect(wall, Color(0.42, 0.58, 0.64, 0.34), false, 1.0)
		var marker: Rect2 = Rect2(wall.position + Vector2(6, 8), Vector2(2, maxf(6.0, wall.size.y - 16))) if wall.size.x < wall.size.y else Rect2(wall.position + Vector2(8, 6), Vector2(maxf(6.0, wall.size.x - 16), 2))
		draw_rect(marker, Color(0.49, 0.91, 0.88, 0.18))

	_draw_exit()
	for index in range(crystals.size()):
		_draw_crystal(crystals[index], index)
	for noise in noises:
		var fade: float = clampf(noise["life"] * 0.1, 0.0, 0.18)
		var color: Color = Color(0.49, 0.91, 0.88, fade) if noise["kind"] == "sonar" else Color(0.66, 0.58, 1.0, fade)
		draw_arc(noise["pos"], noise["radius"] * 0.12 + 15.0, 0.0, TAU, 48, color, 1.0)
	for pulse in pulses:
		var fade: float = maxf(0.0, pulse["life"] / 0.68)
		draw_arc(pulse["pos"], pulse["radius"], 0.0, TAU, 72, Color(CYAN, fade * 0.83), 2.0)
		draw_arc(pulse["pos"], pulse["radius"] * 0.92, 0.0, TAU, 72, Color(PURPLE, fade * 0.35), 1.0)
	_draw_quantum()
	for enemy in enemies:
		_draw_enemy(enemy)
	for bullet in bullets:
		draw_circle(bullet["pos"], 3.0, Color(1.0, 0.87, 0.58))
	_draw_echo()
	_draw_player()
	if not rewind_frames.is_empty():
		var trail := PackedVector2Array()
		trail.append(player["pos"])
		for index in range(0, rewind_frames.size(), 3):
			trail.append(rewind_frames[index]["pos"])
		if trail.size() > 1:
			draw_polyline(trail, Color(PURPLE, 0.4), 2.0)
	if active and not paused:
		var darkness := Color(0.008, 0.012, 0.02, 0.3)
		draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), darkness)
		if Input.is_action_pressed("ability_rewind"):
			draw_string(ThemeDB.fallback_font, Vector2(548, 100), "回溯中  %.1f s" % (rewind_frames.size() / 30.0), HORIZONTAL_ALIGNMENT_CENTER, -1, 15, PURPLE)


func _draw_crystal(crystal: Dictionary, index: int) -> void:
	if crystal["collected"]:
		return
	var position: Vector2 = crystal["pos"]
	var radius: float = 10.0 + sin(elapsed * 3.0 + index) * 1.0
	var points := PackedVector2Array([
		position + Vector2(0, -radius),
		position + Vector2(radius * 0.78, -2),
		position + Vector2(radius * 0.5, radius),
		position + Vector2(-radius * 0.5, radius),
		position + Vector2(-radius * 0.78, -2),
	])
	draw_colored_polygon(points, Color(0.34, 0.92, 0.85, 0.19))
	points.append(points[0])
	draw_polyline(points, Color(0.62, 1.0, 0.94), 2.0)
	draw_string(ThemeDB.fallback_font, position + Vector2(-25, 28), "ECHO 0%d" % (index + 1), HORIZONTAL_ALIGNMENT_CENTER, 50, 9, Color(0.62, 0.88, 0.84, 0.76))


func _draw_exit() -> void:
	var open: bool = _collected_count() == crystals.size()
	var color: Color = PURPLE if open else Color(0.4, 0.47, 0.57)
	var radius: float = 23.0 + sin(elapsed * 2.0) * 2.0
	draw_arc(exit_position, radius, 0.0, TAU, 48, color, 2.0)
	draw_arc(exit_position, 31.0, 0.0, TAU, 48, Color(color, 0.45), 1.0)
	draw_circle(exit_position, 11.0, Color(color, 0.2))
	draw_string(ThemeDB.fallback_font, exit_position + Vector2(-34, 49), "EXIT · OPEN" if open else "EXIT · SEALED", HORIZONTAL_ALIGNMENT_CENTER, 68, 9, color)


func _draw_enemy(enemy: Dictionary) -> void:
	if enemy["hp"] > 0 and enemy["reveal"] <= 0.0 and player["pos"].distance_to(enemy["pos"]) > 105.0:
		return
	var position: Vector2 = enemy["pos"]
	if enemy["hp"] <= 0:
		draw_arc(position, 12.0, 0.0, TAU * 0.7, 24, Color(0.48, 0.56, 0.65, 0.5), 1.5)
		return
	var preparing_attack: bool = enemy["state"] == "windup"
	var aware: bool = enemy["state"] in ["hunt", "investigate", "windup"]
	var color: Color = Color(1.0, 0.24, 0.28) if preparing_attack else Color(1.0, 0.44, 0.54) if aware else Color(0.7, 0.43, 0.56)
	var cone := PackedVector2Array([position])
	for index in range(13):
		var angle: float = enemy["angle"] - 0.36 + float(index) * 0.72 / 12.0
		cone.append(position + Vector2.RIGHT.rotated(angle) * (245.0 if aware else 205.0))
	cone.append(position)
	draw_colored_polygon(cone, Color(RED, 0.075 if aware else 0.035))
	_draw_ship(position, enemy["angle"], color, 1.0)
	if preparing_attack:
		var attack_target: Vector2 = enemy["attack_target"]
		var warning_alpha: float = 0.55 + sin(elapsed * 24.0) * 0.25
		draw_line(position, attack_target, Color(RED, warning_alpha), 2.0)
		draw_arc(attack_target, 35.0, 0.0, TAU, 36, Color(RED, warning_alpha), 2.0)
	if aware:
		var state_label: String = "蓄力攻击" if preparing_attack else "追踪中" if enemy["state"] == "hunt" else "调查中"
		draw_string(ThemeDB.fallback_font, position + Vector2(-29, -21), state_label, HORIZONTAL_ALIGNMENT_CENTER, 58, 9, Color(1.0, 0.62, 0.68))


func _draw_quantum() -> void:
	if not quantum_active:
		return
	draw_line(player["pos"], quantum_anchor, Color(PURPLE, 0.3), 1.0)
	draw_arc(quantum_anchor, 14.0, 0.0, TAU, 32, PURPLE, 2.0)
	draw_arc(quantum_anchor, 18.0, elapsed, elapsed + PI * 1.25, 24, Color(PURPLE, 0.65), 1.0)
	_draw_ship(quantum_anchor, player["angle"], Color(PURPLE, 0.48), 0.86)


func _draw_echo() -> void:
	if echo.is_empty():
		return
	var color: Color = Color(CYAN, 0.42 + sin(elapsed * 16.0) * 0.08)
	_draw_ship(echo["pos"], echo["angle"], color, 1.0)
	draw_arc(echo["pos"], 19.0, 0.0, TAU, 32, Color(CYAN, 0.32), 1.0)


func _draw_player() -> void:
	if player["invulnerable"] > 0.0 and int(elapsed * 15.0) % 2 == 0:
		return
	_draw_ship(player["pos"], player["angle"], Color(PURPLE, 0.9) if not rewind_frames.is_empty() else PLAYER_COLOR, 1.0)
	draw_arc(player["pos"], 20.0, elapsed * 0.4, elapsed * 0.4 + PI * 1.25, 28, Color(CYAN, 0.23), 1.0)


func _draw_ship(position: Vector2, angle: float, color: Color, scale: float) -> void:
	var offsets := PackedVector2Array([
		Vector2(16, 0),
		Vector2(-10, -10),
		Vector2(-6, 0),
		Vector2(-10, 10),
	])
	for index in range(offsets.size()):
		offsets[index] = position + offsets[index].rotated(angle) * scale
	draw_colored_polygon(offsets, color)
	offsets.append(offsets[0])
	draw_polyline(offsets, Color(color, 0.86), 1.2)
	draw_circle(position, 3.0, Color(0.1, 0.25, 0.29, 0.85))
