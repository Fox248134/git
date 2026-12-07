extends Control

signal stage_selected(stage: int)

const STAGE_NAMES := ["第一关", "第二关", "第三关"]
const PURPLE := Color(0.66, 0.58, 1.0)

var selected_stage := 0
var status_label: Label


func _ready() -> void:
	stage_selected.connect(_on_stage_selected)
	var background := ColorRect.new()
	background.color = Color(0.025, 0.035, 0.055)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 390)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.055, 0.075, 0.105, 0.98)
	panel_style.border_color = Color(0.28, 0.42, 0.5, 0.85)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 30
	panel_style.content_margin_right = 30
	panel_style.content_margin_top = 26
	panel_style.content_margin_bottom = 26
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	panel.add_child(layout)

	var heading := _new_label("选择关卡  /  SELECT STAGE", 25, Color(0.91, 0.96, 0.98))
	layout.add_child(heading)
	var description := _new_label("仅可进入已解锁的区域", 13, Color(0.67, 0.74, 0.83))
	layout.add_child(description)

	for stage in range(1, GameState.MAX_STAGE + 1):
		var unlocked: bool = stage <= GameState.unlocked_stage
		var button := Button.new()
		button.text = STAGE_NAMES[stage - 1] + ("  ·  已解锁" if unlocked else "  ·  锁定")
		button.custom_minimum_size = Vector2(0, 44)
		button.disabled = not unlocked
		button.pressed.connect(_select_stage.bind(stage))
		layout.add_child(button)

	status_label = _new_label("请选择一个已解锁的区域", 12, PURPLE)
	layout.add_child(status_label)

	var back_button := Button.new()
	back_button.text = "返回主菜单"
	back_button.custom_minimum_size = Vector2(0, 40)
	back_button.pressed.connect(_return_to_main_menu)
	layout.add_child(back_button)


func _new_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _select_stage(stage: int) -> void:
	if stage < 1 or stage > GameState.MAX_STAGE or stage > GameState.unlocked_stage:
		push_warning("Ignored selection of locked or invalid stage %d." % stage)
		return
	selected_stage = stage
	status_label.text = "%s 已选择" % STAGE_NAMES[stage - 1]
	stage_selected.emit(stage)


func _on_stage_selected(stage: int) -> void:
	if stage < 1 or stage > GameState.MAX_STAGE or stage > GameState.unlocked_stage:
		push_warning("Ignored signal for locked or invalid stage %d." % stage)
		return
	GameState.current_stage = stage
	GameState.save_progress()
	var error := get_tree().change_scene_to_file("res://scenes/main.tscn")
	if error != OK:
		push_error("Could not load the main game scene (%s)." % error_string(error))
		return
	GameState.launch_selected_stage = true


func _return_to_main_menu() -> void:
	var error := get_tree().change_scene_to_file("res://scenes/main.tscn")
	if error != OK:
		push_error("Could not return to the main menu (%s)." % error_string(error))
