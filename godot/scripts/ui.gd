extends RefCounted

const CYAN := Color(0.49, 0.91, 0.88)
const PURPLE := Color(0.66, 0.58, 1.0)
const RED := Color(0.96, 0.43, 0.53)

var game: Node2D
var overlay: ColorRect
var panel: PanelContainer
var health_label: Label
var objective_label: Label
var alert_label: Label
var status_label: Label
var rewind_label: Label
var sonar_label: Label
var quantum_label: Label
var shop_return_screen := "menu"
var overlay_open := false


func setup(host: Node2D) -> void:
	game = host


func build() -> void:
	var layer := CanvasLayer.new()
	game.add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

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


func show_menu() -> void:
	shop_return_screen = "menu"
	var current_stage: int = int(game.get("current_stage"))
	var current_loop: int = int(game.get("current_loop"))
	var loop_text: String = " · 虚空轮回 %d" % current_loop if current_loop > 0 else ""
	_show_panel("ECHOES OF THE VOID", "第 %02d 区%s\\n总分 %d · 共鸣币 %d · 最佳 %.1f 秒" % [
		current_stage,
		loop_text,
		GameState.total_score,
		GameState.resonance_tokens,
		GameState.best_time_seconds,
	])
	_add_panel_button("进入第 %02d 区" % current_stage, Callable(game, "_start_mission"))
	_add_panel_button("共鸣工坊", Callable(self, "show_shop"))
	_add_panel_button("设置", Callable(self, "show_settings"))
	_add_panel_button("退出游戏", Callable(game, "_quit_game"))
	_add_small_note("WASD / 左摇杆移动 · 鼠标 / 右摇杆瞄准 · 按住左键射击")


func show_pause() -> void:
	_show_panel("时间暂存", "行动暂停。设置会在本机 user://echoes_save.cfg 中保存。")
	_add_panel_button("继续行动", Callable(game, "_resume_mission"))
	_add_panel_button("设置", Callable(self, "show_settings"))
	_add_panel_button("返回主菜单", Callable(game, "_leave_to_menu"))


func show_settings() -> void:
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
	_add_panel_button("返回", Callable(self, "_return_from_settings"))


func _return_from_settings() -> void:
	if game.get("paused"):
		show_pause()
	elif game.get("active"):
		close_overlay()
	else:
		show_menu()


func show_ending() -> void:
	shop_return_screen = "ending"
	var ending: String = game.get("ending")
	var current_stage: int = int(game.get("current_stage"))
	var stage_result: Dictionary = game.get("stage_result")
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
				game.get("run_kills"),
				game.get("run_echo_hits"),
			]
		)
		_add_panel_button(next_label, Callable(game, "_start_mission"))
		_add_panel_button("共鸣工坊", Callable(self, "show_shop"))
		_add_panel_button("返回主菜单", Callable(game, "_leave_to_menu"))
	else:
		_show_panel("虚空吞没", "本次得分 %d · 获得 %d 枚共鸣币\\n当前区域：%02d · 虚空轮回：%d+" % [
			stage_result.get("score", 0),
			stage_result.get("reward", 0),
			current_stage,
			game.get("current_loop"),
		])
		_add_panel_button("重新挑战第 %02d 区" % current_stage, Callable(game, "_start_mission"))
		_add_panel_button("共鸣工坊", Callable(self, "show_shop"))
		_add_panel_button("返回主菜单", Callable(game, "_leave_to_menu"))


func show_shop() -> void:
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
	_add_panel_button("返回结算" if shop_return_screen == "ending" else "返回主菜单", Callable(self, "_return_from_shop"))


func _buy_upgrade(upgrade_id: String) -> void:
	if GameState.purchase_upgrade(upgrade_id):
		game.call("_set_message", "升级已解锁：%s" % upgrade_id)
		AudioManager.play("collect")
	else:
		game.call("_set_message", "共鸣币不足或该升级已满级。")
	show_shop()


func _return_from_shop() -> void:
	if shop_return_screen == "ending":
		show_ending()
	else:
		show_menu()


func _show_panel(title: String, description: String) -> void:
	for child in overlay.get_children():
		child.free()
	panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 390)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-260, -195)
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
	overlay.add_child(panel)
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
	overlay_open = true


func _add_panel_button(text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 38)
	button.add_theme_font_size_override("font_size", 14)
	button.pressed.connect(action)
	panel.get_child(0).add_child(button)


func _add_small_note(text: String) -> void:
	var note := _new_label(text, 10, Color(0.52, 0.59, 0.69))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.get_child(0).add_child(note)


func open_overlay() -> void:
	overlay.visible = true
	overlay_open = true


func close_overlay() -> void:
	overlay.visible = false
	overlay_open = false


func update_hud() -> void:
	var player: Dictionary = game.get("player")
	var health := ""
	for index in range(player["max_hp"]):
		health += "◆ " if index < player["hp"] else "◇ "
	health_label.text = "SIGNAL  " + health
	objective_label.text = "第 %02d 区 · 回响  %d / %d" % [
		game.get("current_stage"),
		game.call("_collected_count"),
		(game.get("crystals") as Array).size(),
	]
	var alert_level: float = game.get("alert_level")
	alert_label.text = "猎手已警觉" if alert_level > 0.28 else "未被发现"
	alert_label.add_theme_color_override("font_color", RED if alert_level > 0.28 else CYAN)
	status_label.text = game.get("message") if game.get("message_time") > 0.0 else ""
	var rewind_frames: Array = game.get("rewind_frames")
	rewind_label.text = "%.1f 秒" % (rewind_frames.size() / 30.0) if not rewind_frames.is_empty() else "最多 %d 秒" % (5 + int(GameState.upgrades.get("temporal", 0)))
	sonar_label.text = "%.1f 秒" % game.get("sonar_cooldown") if game.get("sonar_cooldown") > 0.0 else "就绪"
	quantum_label.text = "叠加中" if game.get("quantum_active") else "%.1f 秒" % game.get("quantum_cooldown") if game.get("quantum_cooldown") > 0.0 else "就绪"
	rewind_label.add_theme_color_override("font_color", PURPLE if not rewind_frames.is_empty() else Color(0.65, 0.71, 0.79))
	sonar_label.add_theme_color_override("font_color", Color(0.5, 0.56, 0.64) if game.get("sonar_cooldown") > 0.0 else CYAN)
	quantum_label.add_theme_color_override("font_color", PURPLE if game.get("quantum_active") else CYAN)
